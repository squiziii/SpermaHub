#!/usr/bin/env python3
"""Проверка ИИ-помощника: нажать «Применить запрос» с разными фразами.

Запуск: /tmp/venv/bin/python tools/aitest.py
"""
import os
import sys

import lupa

HERE = os.path.dirname(os.path.abspath(__file__))

RUNNER = r"""
local M = MOCK
local E = M.env
E._G = E
local LOG = {}
E.notify = function(msg) table.insert(LOG, tostring(msg)) end

local values = {}
local inputs = {}
local buttons = {}
local labels = {}
local uid = 0
local function widget(label) uid = uid + 1 return "id" .. uid, label end

local section = {}
function section:Toggle(id, label, def) widget(label); if values[id] == nil then values[id] = def end end
function section:SliderInt(id, label) widget(label) end
function section:Button(label, fn) widget(label); buttons[label] = fn end
function section:InputText(id, label, def, cb) widget(label); inputs[id] = cb end
function section:Text(text) widget(text) end

local tab = {}
function tab:Section() return section end

E.UI = {
    AddTab = function(name, fn) fn(tab) end,
    RemoveTab = function() end,
    GetValue = function(id) return values[id] end,
    SetValue = function(id, v) values[id] = v; labels[id] = v end,
}

local chunk, cerr = load(SCRIPT_SRC, "@target", "t", E)
if not chunk then print("COMPILE-FAIL: " .. tostring(cerr)) return false end
local ok, err = pcall(chunk)
if not ok then print("BOOT-FAIL: " .. tostring(err)) return false end

local function say(text)
    for id, cb in pairs(inputs) do cb(text) end
    LOG = {}
    buttons["Применить запрос"]()
    return LOG[1] or "<нет ответа>"
end

local CASES = {
    "включи рапид",
    "рапид 25",
    "выключи рапид",
    "перезарядка 30 мс",
    "перезарядка при 5 патронах",
    "включи всё",
    "выключи всё",
    "что умеет",
}

for _, text in ipairs(CASES) do
    print(string.format("%-32s -> %s", text, say(text)))
end
print("STATE: rapid=" .. tostring(values["id? rapid"]))
return true
"""


def run(path: str) -> int:
    src = open(path, encoding="utf-8").read()
    rt = lupa.LuaRuntime(unpack_returned_tuples=True)
    load = rt.eval("load")
    mock = load(open(os.path.join(HERE, "rbxmock.lua"), encoding="utf-8").read(), "@rbxmock")()
    g = rt.globals()
    g["MOCK"] = mock
    g["SCRIPT_SRC"] = src
    runner = load(RUNNER, "@runner")
    if runner is None:
        print("RUNNER COMPILE FAIL")
        return 1
    res = runner()
    return 0 if res is True else 1


if __name__ == "__main__":
    sys.exit(run(sys.argv[1] if len(sys.argv) > 1 else "leet_gui.lua"))
