#!/usr/bin/env python3
"""Проверка ИИ-помощника: локальные фразы и облачный режим (мок httppost).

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
local ids = {}
local uid = 0
local function widget(label) uid = uid + 1 ids[label] = "id" .. uid return "id" .. uid, label end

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
    SetValue = function(id, v) values[id] = v end,
}

-- облачный мок: проверяем заголовок и отдаём JSON модели
local lastReq, lastModel = nil, nil
local CONTENT = '{"say":"ok","set":{"rapid_on":true,"rapid_delay":25,"reload_at":999}}'
E.httppost = function(url, body, ctype, headers)
    lastReq = { url = url, body = body, ctype = ctype, auth = headers and headers["Authorization"] }
    return "RESP"
end
local HS = E.game:GetService("HttpService")
HS.JSONEncode = function(_, t)
    lastModel = tostring(t.model)
    return '{"model":"' .. lastModel .. '"}'
end
HS.JSONDecode = function(_, s)
    if s == "RESP" then
        return { choices = { { message = { content = CONTENT } } } }
    end
    return { say = "ok", set = { rapid_on = true, rapid_delay = 25, reload_at = 999 } }
end
E.writefile = function(path, data) E.__keyfile = { path = path, data = data } end
E.readfile = function() return "" end

local chunk, cerr = load(SCRIPT_SRC, "@target", "t", E)
if not chunk then print("COMPILE-FAIL: " .. tostring(cerr)) return false end
local ok, err = pcall(chunk)
if not ok then print("BOOT-FAIL: " .. tostring(err)) return false end

local function press(text)
    inputs["ai_prompt"](text)
    LOG = {}
    buttons["Применить запрос"]()
    return LOG[1] or "<нет ответа>"
end

print("== без ключа (локальные правила) ==")
print(string.format("%-32s -> %s", "рапид 25", press("рапид 25")))
print(string.format("%-32s -> %s", "выключи всё", press("выключи всё")))

print("== с ключом (облако) ==")
inputs["ai_key"]("  sk-test-key  ")
print("keyfile: " .. tostring(E.__keyfile and (E.__keyfile.path .. " = " .. E.__keyfile.data)))
press("сделай рапид 25")
M.resumeAll()
print("reply: " .. tostring(LOG[#LOG]))
print("request url: " .. tostring(lastReq and lastReq.url))
print("auth header: " .. tostring(lastReq and lastReq.auth))
print("model sent: " .. tostring(lastModel))
print("UI rapid_delay: " .. tostring(values["rapid_delay"] or "?"))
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
