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
