#!/usr/bin/env python3
"""Мок-проверка leet_gui.lua и leet_obf.lua: загрузка, меню, пара кадров.

Запуск: /tmp/venv/bin/python tools/bootcheck.py leet_obf.lua
Печатает список виджетов меню. Exit code 1 при падении.
"""
import os
import sys

import lupa

HERE = os.path.dirname(os.path.abspath(__file__))

RUNNER = r"""
local M = MOCK
local E = M.env
E._G = E
if not E.notify then E.notify = function(msg) print("[NOTIFY] " .. tostring(msg)) end end

-- UI-мок: запоминаем вкладку, секции и виджеты
local REC = { widgets = {}, sections = 0, tabs = {} }
local values = {}
local uid = 0
local function newId()
    uid = uid + 1
    return "id" .. uid
end
local function widget(kind, label)
    local id = newId()
    table.insert(REC.widgets, kind .. ":" .. tostring(label))
    values[id] = label
    return id
end
local section = {}
function section:Toggle(id, label, def) widget("Toggle", label); if values[id] == nil then values[id] = def end end
function section:SliderInt(id, label, a, b, def) widget("SliderInt", label) end
function section:Button(label) widget("Button", label) end
function section:InputText(id, label, def) widget("InputText", label) end
function section:Text(text) widget("Text", text) end
function section:Combo(id, label) widget("Combo", label) end
function section:Keybind(id, label) widget("Keybind", label) end
function section:ColorPicker(id, label) widget("ColorPicker", label) end

local tab = {}
function tab:Section(name, side)
    REC.sections = REC.sections + 1
    table.insert(REC.widgets, "Section:" .. tostring(name) .. "/" .. tostring(side))
    return section
end
E.UI = {
    AddTab = function(name, fn)
        table.insert(REC.tabs, name)
        fn(tab)
    end,
    RemoveTab = function(name)
        for i, n in ipairs(REC.tabs) do if n == name then table.remove(REC.tabs, i) break end end
    end,
    GetValue = function(id) return values[id] end,
    SetValue = function(id, v) values[id] = v end,
}

local chunk, cerr = load(SCRIPT_SRC, "@target", "t", E)
if not chunk then print("COMPILE-FAIL: " .. tostring(cerr)) return false end
local ok, err = pcall(chunk)
if not ok then print("BOOT-FAIL: " .. tostring(err)) return false end

local RS = E.game:GetService("RunService")
for _ = 1, 3 do
    pcall(function() RS.Heartbeat:Fire(0.016) end)
    pcall(function() RS.RenderStepped:Fire(0.016) end)
    M.resumeAll()
end

print("TABS: " .. table.concat(REC.tabs, ","))
print("SECTIONS: " .. REC.sections)
print("WIDGETS (" .. #REC.widgets .. "):")
for _, w in ipairs(REC.widgets) do print("  " .. w) end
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
