-- ============================================================
-- SpermaHub | главный лоадер
-- По умолчанию грузит новую GUI (leet_gui.lua), логин leet / 1337.
-- Старый хаб: getgenv().SpermaHubOld = true перед запуском.
-- ============================================================
local BASE = "https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/"
local old = getgenv().SpermaHubOld == true
local file = old and "neverlose_gui.lua" or "leet_gui.lua"

local ok, err = pcall(function()
    local src = game:HttpGet(BASE .. file)
    local fn, compileErr = loadstring(src, "=" .. file)
    if not fn then error(compileErr, 0) end
    fn()
end)
if not ok then
    warn("[SpermaHub] " .. file .. ": " .. tostring(err))
end
