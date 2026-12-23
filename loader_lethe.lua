-- Отдельный лоадер: только Lethe (порт для Matcha LuaVM).
-- Запуск в Matcha:
--   local f = loadstring(httpget("https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/loader_lethe.lua?v=" .. os.time()))
--   if type(f) == "function" then f() end
local BASE = "https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/"
local FILE = "lethe_matcha.lua"

local function fetch(u)
    if type(httpget) == "function" then
        local ok, src = pcall(httpget, u)
        if ok and type(src) == "string" and src ~= "" then return src end
    end
    if game ~= nil then
        local ok, src = pcall(function() return game:HttpGet(u) end)
        if ok and type(src) == "string" and src ~= "" then return src end
    end
    return nil
end

local src = fetch(BASE .. FILE .. "?v=" .. tostring(os.time()))
if type(src) ~= "string" or src == "" then
    if type(notify) == "function" then pcall(notify, "Lethe: пустой ответ", "Loader", 6) end
    return
end

local ok, err = pcall(function()
    local fn = loadstring(src, "=" .. FILE)
    assert(type(fn) == "function", "compile failed")
    fn()
end)

if not ok then
    local msg = "Lethe: " .. tostring(err)
    pcall(function() print("[Loader] " .. msg) end)
    if type(notify) == "function" then pcall(notify, msg, "Loader", 8)
    elseif type(warn) == "function" then pcall(warn, "[Loader] " .. msg) end
elseif type(notify) == "function" then
    pcall(notify, "Lethe загружен", "Loader", 4)
end
