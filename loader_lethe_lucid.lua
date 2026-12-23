-- Отдельный лоадер: Lethe + LUCID (оба порта для Matcha LuaVM).
-- Запуск в Matcha:
--   loadstring(httpget("https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/loader_lethe_lucid.lua"))()
local BASE = "https://raw.githubusercontent.com/squiziii/SpermaHub/freebuff/92be46abb5d8f119bdfdcd1f/"
local FILES = { "lethe_matcha.lua", "lucid_matcha.lua" }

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

local function loadOne(file)
    local url = BASE .. file .. "?v=" .. tostring(os.time())
    local src = fetch(url)
    if type(src) ~= "string" or src == "" then return false, "empty response" end
    local ok, err = pcall(function()
        local fn = loadstring(src, "=" .. file)
        assert(type(fn) == "function", "compile failed")
        fn()
    end)
    if not ok then return false, tostring(err) end
    return true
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
        if (hum.Health or 0) <= 0 then return end
        local vel = hrp.AssemblyLinearVelocity or hrp.Velocity
        if not vel then return end
        if vel.Y < -NOFALL_MAX then
            local nv = Vector3.new(vel.X, -NOFALL_MAX, vel.Z)
            hrp.AssemblyLinearVelocity = nv
            hrp.Velocity = nv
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

local failures = {}
for i = 1, #FILES do
    local of, err = loadOne(FILES[i])
    if not of then
        local msg = FILES[i] .. ": " .. tostring(err)
        failures[#failures + 1] = msg
        pcall(function() print("[Loader] " .. msg) end)
    end
end

if #failures > 0 then
    local msg = table.concat(failures, " | ")
    if type(notify) == "function" then pcall(notify, "Loader", msg, 8)
    elseif type(warn) == "function" then pcall(warn, "[Loader] " .. msg) end
elseif type(notify) == "function" then
    pcall(notify, "Lethe + LUCID загружены", "Loader", 4)
end
