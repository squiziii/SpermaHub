-- ============================================================
-- SpermaHub | главный лоадер
-- По умолчанию грузит новую GUI (leet_gui.lua), логин leet / 1337.
-- Старый хаб: getgenv().SpermaHubOld = true перед запуском.
-- ============================================================
local BASE = "https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/"
local old = getgenv().SpermaHubOld == true
local file = old and "neverlose_gui.lua" or "leet_gui.lua"
-- ?v= обходит кэш raw.githubusercontent, иначе после обновлений грузится старая версия
local url = BASE .. file .. "?v=" .. tostring(os.time())

local ok, err = pcall(function()
    local src = game:HttpGet(url)
    local fn, compileErr = loadstring(src, "=" .. file)
    if not fn then error(compileErr, 0) end
    fn()
end)
if not ok then
    warn("[SpermaHub] " .. file .. ": " .. tostring(err))
end
