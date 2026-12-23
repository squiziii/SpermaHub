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

-- ========== NoFall: нет урона при падении ==========
-- Если персонаж падает быстрее NOFALL_MAX, вертикальная скорость режется до NOFALL_MAX.
-- Скорость удара о землю всегда ниже порога урона; ходьба и прыжки не трогаются.
local NOFALL_MAX = 35
local function startNoFall()
    if type(_G.__SPERMA_NOFALL_CLEANUP) == "function" then pcall(_G.__SPERMA_NOFALL_CLEANUP) end
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local lp = Players and Players.LocalPlayer
    if not lp or not RunService then return end
    local function step()
        local ch = lp.Character
        local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum then return end
        local okH, hp = pcall(function() return hum.Health end)
        if okH and type(hp) == "number" and hp <= 0 then return end
        local vel = nil
        local okV, v1 = pcall(function() return hrp.AssemblyLinearVelocity end)
        if okV and v1 ~= nil then vel = v1 end
        if vel == nil then
            local okV2, v2 = pcall(function() return hrp.Velocity end)
            if okV2 then vel = v2 end
        end
        if vel == nil or type(vel.Y) ~= "number" then return end
        if vel.Y < -NOFALL_MAX then
            local nv = Vector3.new(vel.X, -NOFALL_MAX, vel.Z)
            pcall(function() hrp.AssemblyLinearVelocity = nv end)
            pcall(function() hrp.Velocity = nv end)
        end
    end
    local conn = RunService.Heartbeat:Connect(function() pcall(step) end)
    _G.__SPERMA_NOFALL_CLEANUP = function()
        if conn then pcall(function() conn:Disconnect() end) end
        conn = nil
    end
end
local okNF, errNF = pcall(startNoFall)
if not okNF then pcall(function() print("[Loader] NoFall: " .. tostring(errNF)) end) end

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
