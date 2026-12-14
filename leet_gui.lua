-- доларов пр
if _G.__SPERMAHUB_LOADED then pcall(function() _G.__SPERMAHUB_CLEANUP() end) end
_G.__SPERMAHUB_LOADED = true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    for _ = 1, 100 do wait(0.1); LocalPlayer = Players.LocalPlayer; if LocalPlayer then break end end
end

local function now() return tick() end
local function safe(fn, ...) local ok, r = pcall(fn, ...); return ok and r end

local Conns = {}
local function Bind(sig, fn)
    if not sig then return end
    local ok, c = pcall(function() return sig:Connect(fn) end)
    if ok and c then table.insert(Conns, c) end
    return c
end

local C = {}
local DEFAULTS = {
    fast_reload = false, reload_cd = 50, reload_at = 0,
    rapid_on = false, rapid_delay = 40, rapid_hold = true,
    cfg_name = "sperma_config",
    lua_code = "",
    ai_prompt = "",
    ai_url = "https://openrouter.ai/api/v1/chat/completions",
    ai_model = "openai/gpt-4o-mini",
}

local DAHOOD_PLACE = "2788229376"
local placeId = tostring(safe(function() return game.PlaceId end) or "0")
for k, v in pairs(DEFAULTS) do C[k] = v end

local STATUS = "Готово"
local function setStatus(text)
    text = tostring(text)
    if text == STATUS then return end
    STATUS = text
    if type(notify) == "function" then pcall(notify, STATUS, "SpermaHub", 4) else print("[SpermaHub] " .. STATUS) end
end

local RELOAD_VK = 0x52
local AMMO_ATTRS = { "Ammo", "CurrentAmmo", "Clip", "Magazine", "AmmoInMag", "AmmoCount", "Bullets" }

local AmmoCache = { tool = nil, list = nil, at = 0 }

local function ammoNameOk(name)
    local n = name:lower()
    if n:find("max", 1, true) then return false end
    if n:find("ammo", 1, true) or n == "clip" or n == "magazine" or n == "bullets" or n == "bulletcount" then
        return true
    end
    return false
end

local function ammoSnapshot(tool)
    local list = {}
    for i = 1, #AMMO_ATTRS do
        local a = AMMO_ATTRS[i]
        local ok, v = pcall(function() return tool:GetAttribute(a) end)
        if ok and type(v) == "number" then table.insert(list, { holder = tool, attr = a }) end
    end
    local d = tool:GetDescendants()
    for i = 1, #d do
        local v = d[i]
        if v:IsA("IntValue") or v:IsA("NumberValue") then
            if ammoNameOk(v.Name) then table.insert(list, { inst = v }) end
        end
        for j = 1, #AMMO_ATTRS do
            local a = AMMO_ATTRS[j]
            local ok, n = pcall(function() return v:GetAttribute(a) end)
            if ok and type(n) == "number" then table.insert(list, { holder = v, attr = a }) end
        end
    end
    return list
end

local function readAmmo()
    local c = LocalPlayer and LocalPlayer.Character
    local tool = c and c:FindFirstChildOfClass("Tool")
    if not tool then
        AmmoCache.tool, AmmoCache.list = nil, nil
        return nil
    end
    if AmmoCache.tool ~= tool or AmmoCache.list == nil or now() - AmmoCache.at > 0.5 then
        AmmoCache.tool, AmmoCache.at, AmmoCache.list = tool, now(), ammoSnapshot(tool)
    end
    local list = AmmoCache.list
    local best = nil
    for i = 1, #list do
        local e = list[i]
        local ok, v
        if e.inst then
            ok, v = pcall(function() return e.inst.Value end)
        else
            ok, v = pcall(function() return e.holder:GetAttribute(e.attr) end)
        end
        if ok and type(v) == "number" and (best == nil or v < best) then best = v end
    end
    return best
end

local function pressReload()
    local key = RELOAD_VK
    if type(keypress) == "function" then
        pcall(keypress, key)
        task.spawn(function() wait(0.05); pcall(function() keyrelease(key) end) end)
    elseif type(keyclick) == "function" then
        pcall(keyclick, key)
    else
        setStatus("Нет функции нажатия клавиш — перезарядка не работает")
    end
end

local lastReloadAt = 0
local function fastReloadTick()
    if not C.fast_reload then return end
    local ammo = readAmmo()
    if ammo == nil then return end
    if ammo > C.reload_at then return end
    if now() - lastReloadAt < math.max(C.reload_cd, 10) / 1000 then return end
    lastReloadAt = now()
    pressReload()
end

-- ========== рапид фаер ==========
local function doClick()
    if type(mouse1click) == "function" then
        pcall(mouse1click)
        return true
    end
    if type(mouse1press) == "function" and type(mouse1release) == "function" then
        pcall(mouse1press)
        pcall(mouse1release)
        return true
    end
    if type(keypress) == "function" then
        pcall(keypress, 0x01)
        pcall(keyrelease, 0x01)
        return true
    end
    setStatus("Нет функции клика — рапид фаер не работает")
    return false
end

local lastShotAt = 0
local function rapidTick()
    if not C.rapid_on then return end
    if C.rapid_hold and type(ismouse1pressed) == "function" and not ismouse1pressed() then
        lastShotAt = now()
        return
    end
    local t = now()
    local gap = math.max(C.rapid_delay, 10) / 1000
    if lastShotAt > t or t - lastShotAt > 0.5 then lastShotAt = t end
    local shots = 0
    while t - lastShotAt >= gap and shots < 5 do
        lastShotAt = lastShotAt + gap
        if not doClick() then
            lastShotAt = t
            return
        end
        shots = shots + 1
    end
end

-- ========== меню ==========
local SETTABLE = {}
local SEEN = {}
local function reg(id) if not SEEN[id] then SEEN[id] = true; table.insert(SETTABLE, id) end; return id end

local function pull()
    for i = 1, #SETTABLE do
        local id = SETTABLE[i]
        local ok, v = pcall(UI.GetValue, id)
        if ok and v ~= nil then C[id] = v end
    end
end

local function push()
    for i = 1, #SETTABLE do
        local id = SETTABLE[i]
        local v = C[id]
        if type(v) == "boolean" or type(v) == "number" or type(v) == "string" then
            pcall(UI.SetValue, id, v)
        end
    end
end

-- ========== ии-помощник по функциям ==========
local AI = {}
do
    local TARGETS = {
        { keys = { "патрон", "ammo", "bullets" }, num = "reload_at", lo = 0, hi = 100, label = "порог патронов для R" },
        { keys = { "рапид", "rapid", "скорострел", "фаст", "быстр" }, toggle = "rapid_on", num = "rapid_delay", lo = 10, hi = 500, label = "рапид фаер", unit = " мс" },
        { keys = { "перезар", "reload" }, toggle = "fast_reload", num = "reload_cd", lo = 10, hi = 1000, label = "быстрая перезарядка", unit = " мс" },
        { keys = { "зажат", "удерж", "hold" }, toggle = "rapid_hold", label = "рапид только при зажатой ЛКМ" },
    }
    local OFF = { "выкл", "отключ", "убери", "стоп", "не надо", "off", "disable", "false" }
    local ON = { "вкл", "вруб", "включ", "запуст", "врубай", "on", "enable", "true" }

    local function hasAny(s, list)
        for i = 1, #list do if s:find(list[i], 1, true) then return true end end
        return false
    end

    local function pickTarget(s)
        local best, bestLen = nil, 0
        for i = 1, #TARGETS do
            for j = 1, #TARGETS[i].keys do
                local k = TARGETS[i].keys[j]
                if s:find(k, 1, true) and #k > bestLen then best, bestLen = TARGETS[i], #k end
            end
        end
        return best
    end

    local function clamp(v, lo, hi)
        if v < lo then return lo end
        if v > hi then return hi end
        return v
    end

    local KEYFILE = "sperma_ai.txt"
    local KEY = ""
    local AI_STATUS = "ключ не задан"

    local function trim(s)
        return (tostring(s):gsub("^%s+", ""):gsub("%s+$", ""))
    end

    if type(readfile) == "function" then
        local ok, v = pcall(readfile, KEYFILE)
        if ok and type(v) == "string" then KEY = trim(v) end
        if KEY ~= "" then AI_STATUS = "ключ загружен из " .. KEYFILE end
    end

    function AI.hasKey() return KEY ~= "" end
    function AI.status() return AI_STATUS end

    function AI.setKey(k)
        KEY = trim(k or "")
        if KEY == "" then AI_STATUS = "ключ пустой"; return end
        local ok, err = pcall(function() writefile(KEYFILE, KEY) end)
        AI_STATUS = ok and ("ключ сохранён в " .. KEYFILE) or ("ключ не сохранён: " .. tostring(err))
        setStatus("ИИ: " .. AI_STATUS)
    end

    local RULES = "Функции меню и диапазоны: fast_reload (true/false) быстрая перезарядка; " ..
        "reload_at (0..100) при каком числе патронов жать R; reload_cd (10..1000 мс) задержка R; " ..
        "rapid_on (true/false) рапид фаер; rapid_delay (10..500 мс) интервал выстрела; " ..
        "rapid_hold (true/false) рапид только при зажатой ЛКМ."

    local SYSTEM = "Ты помощник меню SpermaHub в Roblox Da Hood. " .. RULES ..
        " Отвечай только JSON без пояснений: {\"say\":\"короткий ответ по-русски\",\"set\":{\"имя\":значение}}. " ..
        "В set клади только то, что просил пользователь. Если менять нечего, set пустой."

    local function applySet(set)
        local changed = {}
        if type(set) ~= "table" then return changed end
        for k, v in pairs(set) do
            if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) and k ~= "ai_url" and k ~= "ai_model" then
                if type(v) == "number" then
                    if k == "reload_at" then v = clamp(v, 0, 100)
                    elseif k == "reload_cd" then v = clamp(v, 10, 1000)
                    elseif k == "rapid_delay" then v = clamp(v, 10, 500) end
                end
                C[k] = v
                table.insert(changed, k .. "=" .. tostring(v))
            end
        end
        if #changed > 0 then push() end
        return changed
    end

    local function stripFence(s)
        s = tostring(s)
        local a, b = s:find("```")
        if a then
            local rest = s:sub(b + 1):gsub("^%w*\n", "")
            local c = rest:find("```")
            if c then rest = rest:sub(1, c - 1) end
            return trim(rest)
        end
        return trim(s)
    end

    local function cloudAsk(text)
        AI_STATUS = "думаю..."
        if KEY == "" then AI_STATUS = "ключ не задан"; return "Нет ключа API. Вставь его в поле «AI: ключ API»." end
        if type(httppost) ~= "function" then AI_STATUS = "нет httppost"; return "Этот экзекьютор не умеет httppost." end

        local body = HttpService:JSONEncode({
            model = C.ai_model,
            temperature = 0.2,
            messages = {
                { role = "system", content = SYSTEM },
                { role = "user", content = text },
            },
        })
        local headers = { ["Authorization"] = "Bearer " .. KEY, ["X-Title"] = "SpermaHub" }
        local ok, resp = pcall(httppost, C.ai_url, body, "application/json", headers)
        if not ok or type(resp) ~= "string" or resp == "" then
            AI_STATUS = "нет ответа от API"
            return "API не ответил (" .. tostring(ok and "пусто" or resp) .. ")"
        end
        local okDec, data = pcall(function() return HttpService:JSONDecode(resp) end)
        if not okDec or type(data) ~= "table" then AI_STATUS = "плохой JSON"; return "API вернул не JSON." end
        if data.error then
            AI_STATUS = "ошибка API"
            return "Ошибка API: " .. tostring(data.error.message or data.error)
        end
        local content = data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content
        if type(content) ~= "string" then AI_STATUS = "пустой ответ"; return "API вернул пустой ответ." end

        local raw = stripFence(content)
        local okParse, obj = pcall(function() return HttpService:JSONDecode(raw) end)
        if not okParse or type(obj) ~= "table" then
            AI_STATUS = "ответ без JSON"
            return raw
        end
        local changed = applySet(obj.set)
        AI_STATUS = #changed > 0 and ("применил: " .. table.concat(changed, ", ")) or "ответил без изменений"
        local say = tostring(obj.say or "Готово")
        if #changed > 0 then say = say .. " (" .. table.concat(changed, ", ") .. ")" end
        return say
    end

    function AI.cloudAsk(text) return cloudAsk(text) end

    function AI.help()
        local msg = "Примеры: «включи рапид», «выключи перезарядку», «рапид 25», «перезарядка 30 мс», «перезарядка при 5 патронах», «выключи всё»"
        setStatus(msg)
    end

    function AI.ask(text)
        local s = tostring(text or ""):lower()
        if s == "" then return "Напиши запрос: например «включи рапид 25»" end

        local on = hasAny(s, ON)
        local off = hasAny(s, OFF)
        if off then on = false elseif not on then on = true end

        local num = tonumber(s:match("%-?%d+%.?%d*"))

        if num and s:find("патрон", 1, true) and not s:find("рапид", 1, true) then
            C.reload_at = clamp(num, 0, 100)
            push()
            return "Порог патронов для R: " .. tostring(C.reload_at)
        end

        if s:find("всё", 1, true) or s:find("все", 1, true) then
            C.fast_reload, C.rapid_on = on, on
            push()
            return on and "Включил все функции" or "Выключил все функции"
        end

        local t = pickTarget(s)
        if not t then
            return "Не понял. Напиши «помощь» или нажми «Что умеет ИИ»"
        end

        local parts = {}
        if t.toggle then
            C[t.toggle] = on
            table.insert(parts, t.label .. ": " .. (on and "вкл" or "выкл"))
        end
        if t.num and num then
            C[t.num] = clamp(num, t.lo, t.hi)
            table.insert(parts, t.label .. ": " .. tostring(C[t.num]) .. (t.unit or ""))
        end
        if #parts == 0 then
            return "Для «" .. t.label .. "» нужно слово вкл/выкл или число"
        end
        push()
        return table.concat(parts, "; ")
    end
end

local HUD, HUD_UNTIL, GUI_OK, GUI_ERR = nil, now() + 8, false, nil
pcall(function()
    if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then return end
    local t = Drawing.new("Text")
    t.Text = "SpermaHub: загрузка..."
    pcall(function() t.Color = Color3.new(0.45, 1, 0.55) end)
    t.Outline = true
    t.Center = false
    t.Transparency = 1
    t.Visible = true
    pcall(function() t.Position = Vector2.new(12, 12) end)
    pcall(function() t.Size = 16 end)
    pcall(function() t.FontSize = 16 end)
    HUD = t
end)

local function hudSet(text, good)
    if not HUD then return end
    pcall(function()
        HUD.Text = tostring(text)
        HUD.Color = good and Color3.new(0.45, 1, 0.55) or Color3.new(1, 0.45, 0.45)
        HUD.Visible = true
    end)
end

local function buildMenu(tab)
        local main = tab:Section("ФУНКЦИИ", "Left")

        main:Text(placeId == DAHOOD_PLACE and "Игра: Da Hood" or ("Игра: другая (PlaceId " .. placeId .. ")"))
        main:Toggle(reg("fast_reload"), "Быстрая перезарядка", false)
        main:Toggle(reg("rapid_on"), "Рапид фаер", false)
        main:SliderInt(reg("reload_at"), "Перезарядка при патронах ≤", 0, 100, 0)
        main:SliderInt(reg("reload_cd"), "Задержка R, мс", 10, 1000, 50)
        main:SliderInt(reg("rapid_delay"), "Интервал выстрела, мс", 10, 500, 40)
        main:Toggle(reg("rapid_hold"), "Рапид только при зажатой ЛКМ", true)
        main:Button("Перезарядить сейчас", pressReload)

        main:Text("ИИ-помощник: напиши словами, что настроить")
        main:InputText(reg("ai_prompt"), "Запрос", "", function(v) C.ai_prompt = v end)
        main:Button("Применить запрос", function()
            local text = C.ai_prompt or ""
            if AI.hasKey() and type(task.spawn) == "function" then
                setStatus("ИИ: думаю...")
                task.spawn(function() setStatus(AI.cloudAsk(text)) end)
            else
                setStatus(AI.ask(text))
            end
        end)
        main:Button("Что умеет ИИ", AI.help)

        main:Text("Свой ключ API (OpenRouter или любой OpenAI-совместимый)")
        main:InputText("ai_key", "AI: ключ API", "", function(v) AI.setKey(v) end)
        main:InputText(reg("ai_model"), "AI: модель", "openai/gpt-4o-mini", function(v) C.ai_model = v end)
        main:InputText(reg("ai_url"), "AI: URL API", "https://openrouter.ai/api/v1/chat/completions", function(v) C.ai_url = v end)

        main:Text("Экзекьютор: " .. tostring(safe(function() return identifyexecutor() end) or "?"))

        main:InputText(reg("lua_code"), "Код", "", function(v) C.lua_code = v end)
        main:Button("Выполнить", function()
            if C.lua_code == "" then return end
            local chunk = loadstring(C.lua_code)
            if not chunk then setStatus("Ошибка компиляции"); return end
            local ok, err = pcall(chunk)
            setStatus(ok and "Код выполнен" or ("Ошибка: " .. tostring(err)))
        end)

        main:InputText(reg("cfg_name"), "Имя файла", "sperma_config", function(v) C.cfg_name = v end)
        main:Button("Сохранить", function()
            local data = {}
            for k, v in pairs(C) do
                local tv = type(v)
                if tv == "boolean" or tv == "number" or tv == "string" then data[k] = v end
            end
            local ok, err = pcall(function() writefile(C.cfg_name .. ".json", HttpService:JSONEncode(data)) end)
            setStatus(ok and "Конфиг сохранён" or ("Ошибка: " .. tostring(err)))
        end)
        main:Button("Загрузить", function()
            local ok, err = pcall(function()
                local file = C.cfg_name .. ".json"
                if type(isfile) == "function" and not isfile(file) then error("файл не найден") end
                local data = HttpService:JSONDecode(readfile(file))
                for k, v in pairs(data) do
                    if DEFAULTS[k] ~= nil and type(v) == type(DEFAULTS[k]) then C[k] = v end
                end
            end)
            if ok then push() end
            setStatus(ok and "Конфиг загружен" or ("Ошибка: " .. tostring(err)))
        end)

        main:Button("Выгрузить", function() pcall(function() _G.__SPERMAHUB_CLEANUP() end) end)
end

if type(UI) ~= "table" or type(UI.AddTab) ~= "function" then
    GUI_ERR = "нет библиотеки UI — это не Matcha?"
    hudSet("SpermaHub: " .. GUI_ERR, false)
else
    pcall(function() UI.RemoveTab("SpermaHub") end)
    local okAdd, addErr = pcall(function() UI.AddTab("SpermaHub", function(tab)
        local ok, err = pcall(buildMenu, tab)
        if not ok and not GUI_ERR then
            GUI_ERR = tostring(err)
            hudSet("Меню упало: " .. GUI_ERR, false)
            pcall(notify, "Меню упало: " .. GUI_ERR, "SpermaHub", 8)
        end
    end) end)
    GUI_OK = okAdd
    if not okAdd then
        GUI_ERR = tostring(addErr)
        hudSet("Вкладка не создана: " .. GUI_ERR, false)
        pcall(notify, "Вкладка не создана: " .. GUI_ERR, "SpermaHub", 8)
    else
        hudSet("SpermaHub загружен. Открой меню Matcha (Insert) → вкладка SpermaHub", true)
    end
end

Bind(RunService.RenderStepped, function()
    if HUD then
        pcall(function()
            HUD.Visible = (not GUI_OK) or now() < HUD_UNTIL
            if GUI_ERR then HUD.Color = Color3.new(1, 0.45, 0.45) end
        end)
    end
    pull()
end)

Bind(RunService.Heartbeat, function()
    fastReloadTick()
    rapidTick()
end)

_G.__SPERMAHUB_CLEANUP = function()
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    table.clear(Conns)
    pcall(function() UI.RemoveTab("SpermaHub") end)
    pcall(function() if HUD then HUD.Visible = false; HUD:Remove() end end)
    _G.__SPERMAHUB_LOADED = nil
end

if type(notify) ~= "function" then
    notify = function(msg) print("[SpermaHub] " .. tostring(msg)) end
end
pcall(notify, "Загружен. Вкладка SpermaHub.", "SpermaHub", 5)
