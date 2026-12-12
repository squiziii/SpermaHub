-- ============================================================
-- SpermaHub | главный лоадер (Matcha LuaVM)
-- Грузит leet_gui.lua, логин leet / 1337.
-- Matcha: game:HttpGet не работает, поэтому httpget().
-- ============================================================
local BASE = "https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/"
local file = "leet_gui.lua"
-- ?v= обходит кэш raw.githubusercontent, иначе после обновлений грузится старая версия
local url = BASE .. file .. "?v=" .. tostring(os.time())

local function fetch(u)
    if type(httpget) == "function" then return httpget(u) end
    if game and game.HttpGet then return game:HttpGet(u) end
    error("no HTTP method")
end

local ok, err = pcall(function()
    local src = fetch(url)
    if type(src) ~= "string" or src == "" then error("empty response") end
    local fn = loadstring(src, "=" .. file)
    if not fn then error("compile failed") end
    fn()
end)
if not ok then
    if type(notify) == "function" then pcall(notify, file .. ": " .. tostring(err), "SpermaHub", 6) end
    pcall(function() print("[SpermaHub] " .. file .. ": " .. tostring(err)) end)
end
