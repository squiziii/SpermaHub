-- ============================================================
-- SpermaHub | база автофармов (Matcha LuaVM)
-- Без аимбота, сайлента, триггера, хитбоксов, ESP и визуалов.
-- Меню — UI.AddTab. Логина нет.
-- Новый фарм = функция в FARMS[placeId] (см. setFarm).
-- ============================================================
if _G.__SPERMAHUB_LOADED then pcall(function() _G.__SPERMAHUB_CLEANUP() end) end
_G.__SPERMAHUB_LOADED = true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    for _ = 1, 100 do wait(0.1); LocalPlayer = Players.LocalPlayer; if LocalPlayer then break end end
end

local function later(t, fn) task.spawn(function() wait(t); pcall(fn) end) end
local function now() return tick() end
local function clamp(v, a, b) if v < a then return a end; if v > b then return b end; return v end
local function safe(fn, ...) local ok, r = pcall(fn, ...); return ok and r end

local Conns = {}
local function Bind(sig, fn)
    if not sig then return end
    local ok, c = pcall(function() return sig:Connect(fn) end)
    if ok and c then table.insert(Conns, c) end
    return c
end

-- ========== настройки ==========
local C = {}
local DEFAULTS = {
    farm_on = false, farm_delay = 100, farm_module = 0,
    reload_on = false, reload_cd = 800,
    ws = 16, noclip = false, invis = false, tp_nearest = false,
    cfg_name = "sperma_config",
    lua_code = "",
}
for k, v in pairs(DEFAULTS) do C[k] = v end

local STATUS = "Фарм не выбран"
local function setStatus(text)
    text = tostring(text)
    if text == STATUS then return end
    STATUS = text
    if type(notify) == "function" then pcall(notify, STATUS, "SpermaHub", 4) else print("[SpermaHub] " .. STATUS) end
end

-- ========== базовые хелперы ==========
local function getChar(p) return p and p.Character end
local function getRoot(p) local c = getChar(p); return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum(p) local c = getChar(p); return c and c:FindFirstChildOfClass("Humanoid") end
local function isAlive(p)
    local c, h, r = getChar(p), getHum(p), getRoot(p)
    return c ~= nil and h ~= nil and r ~= nil and h.Health > 0
end
local function myRoot() return getRoot(LocalPlayer) end

local function nearestPlayer(maxDist)
    local mine = myRoot()
    if not mine then return nil end
    local best, bestD = nil, maxDist or math.huge
    local list = Players:GetPlayers()
    for i = 1, #list do
        local p = list[i]
        if p ~= LocalPlayer and isAlive(p) then
            local r = getRoot(p)
            if r then
                local d = (r.Position - mine.Position).Magnitude
                if d < bestD then best, bestD = p, d end
            end
        end
    end
    return best, bestD
end

local function tpTo(pos)
    local root = myRoot()
    if not root or not pos then return end
    pcall(function() root.CFrame = CFrame.new(pos) end)
end

local function walkTo(pos)
    local root = myRoot()
    local hum = getHum(LocalPlayer)
    if not root or not hum or not pos then return end
    local dir = (pos - root.Position)
    if dir.Magnitude < 1 then return end
    pcall(function() root.CFrame = root.CFrame + dir.Unit * math.min(dir.Magnitude, 2) end)
end

local function doClick()
    if type(mouse1click) == "function" then pcall(mouse1click) end
end

-- ========== реестр фармов ==========
-- FARMS[placeId] = { name = "...", run = function(ctx) ... end }
-- ctx = { delay = секунды, alive = function(p), root = function(p), hum = function(p),
--         nearest = function(maxDist), tp = function(pos), walk = function(pos), click = doClick,
--         status = setStatus, now = now, stop = function() return C.farm_on end }
local FARMS = {}

local function setFarm(placeId, name, run)
    FARMS[tostring(placeId)] = { name = name, run = run }
end

local FARM_CONTEXT = {
    delay = 0.1,
    alive = isAlive,
    root = getRoot,
    hum = getHum,
    nearest = nearestPlayer,
    tp = tpTo,
    walk = walkTo,
    click = doClick,
    status = setStatus,
    now = now,
    stop = function() return not C.farm_on end,
}

local placeId = tostring(safe(function() return game.PlaceId end) or "0")
local placeName = tostring(safe(function() return getgamename() end) or safe(function() return game.Name end) or "?")

local nextFarmAt = 0

local function farmTick()
    if not C.farm_on then return end
    local farm = FARMS[placeId]
    if not farm then return end
    local t = now()
    if t < nextFarmAt then return end
    nextFarmAt = t + math.max(C.farm_delay, 10) / 1000
    FARM_CONTEXT.delay = math.max(C.farm_delay, 10) / 1000
    local ok, err = pcall(farm.run, FARM_CONTEXT)
    if not ok then
        C.farm_on = false
        setStatus("Фарм остановлен: " .. tostring(err))
    end
end

-- ========== авто-перезарядка ==========
-- R по умолчанию — стандартная кнопка перезарядки в Roblox.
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

-- собирает все числовые поля с патронами у оружия в руках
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

-- возвращает число патронов в руках или nil, если оружия с патронами нет
local function readAmmo()
    local c = getChar(LocalPlayer)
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
local function autoreloadTick()
    if not C.reload_on then return end
    local ammo = readAmmo()
    if ammo == nil then return end
    if ammo <= 0 and now() - lastReloadAt >= math.max(C.reload_cd, 100) / 1000 then
        lastReloadAt = now()
        pressReload()
    end
end

-- ========== инструменты ==========
local wsOn = false
local toolsTimer = 0
local HumBase = setmetatable({}, { __mode = "k" })
local InvisSaved = setmetatable({}, { __mode = "k" })

local function invisApply()
    local c = getChar(LocalPlayer)
    if not c then return end
    local parts = c:GetDescendants()
    for i = 1, #parts do
        local v = parts[i]
        if v.Transparency ~= nil then
            if InvisSaved[v] == nil then InvisSaved[v] = v.Transparency end
            if v.Transparency ~= 1 then pcall(function() v.Transparency = 1 end) end
            pcall(function() v.LocalTransparencyModifier = 1 end)
        end
    end
end

local function invisRestore()
    for inst, val in pairs(InvisSaved) do
        if inst.Parent then pcall(function() inst.Transparency = val; inst.LocalTransparencyModifier = 0 end) end
    end
    InvisSaved = setmetatable({}, { __mode = "k" })
end

local function updateTools()
    local hum = getHum(LocalPlayer)
    if hum then
        local b = HumBase[hum]
        if not b then b = { WS = hum.WalkSpeed }; HumBase[hum] = b end
        if C.ws ~= 16 then
            pcall(function() hum.WalkSpeed = C.ws end)
            wsOn = true
        elseif wsOn then
            pcall(function() hum.WalkSpeed = b.WS end)
            wsOn = false
        end
    end

    local c = getChar(LocalPlayer)
    if C.noclip and c then
        local parts = c:GetDescendants()
        for i = 1, #parts do
            local v = parts[i]
            if v:IsA("BasePart") then pcall(function() v.CanCollide = false end) end
        end
    end

    if C.invis then
        if now() - toolsTimer > 0.2 then toolsTimer = now(); invisApply() end
    elseif next(InvisSaved) ~= nil then
        invisRestore()
    end

    if C.tp_nearest then
        C.tp_nearest = false
        local p = nearestPlayer(math.huge)
        local r = p and getRoot(p)
        if r then tpTo(r.Position); setStatus("Телепорт к " .. p.Name) else setStatus("Игроки не найдены") end
        pcall(UI.SetValue, "tp_nearest", false)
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

-- экранный ярлык: видно, что скрипт жив, даже если вкладки нет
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
        local reload = tab:Section("АВТОРЕЛОАД", "Left")
        reload:Toggle(reg("reload_on"), "Перезаряжать при 0 патронов", false)
        reload:SliderInt(reg("reload_cd"), "Пауза между нажатиями, мс", 100, 5000, 800)
        reload:Text("Жмёт R, когда в оружии 0 патронов")
        reload:Button("Перезарядить сейчас", pressReload)

        local farm = tab:Section("АВТОФАРМ", "Left")
        farm:Text("Игра: " .. placeName .. "  (PlaceId " .. placeId .. ")")
        farm:Toggle(reg("farm_on"), "Автофарм включён", false)
        farm:SliderInt(reg("farm_delay"), "Задержка шага, мс", 10, 5000, 100)
        farm:Button("Что за игра?", function()
            local farmInfo = FARMS[placeId]
            if farmInfo then setStatus("Модуль: " .. farmInfo.name) else setStatus("Модуля нет: " .. placeName) end
        end)
        farm:Text("Фармы добавляются под PlaceId")

        local tools = tab:Section("ИНСТРУМЕНТЫ", "Right")
        tools:SliderInt(reg("ws"), "Скорость ходьбы", 16, 200, 16)
        tools:Toggle(reg("noclip"), "Ноклип", false)
        tools:Toggle(reg("invis"), "Невидимость", false)
        tools:Button("Телепорт к ближайшему", function()
            C.tp_nearest = true
        end)

        local luaSec = tab:Section("LUA", "Right")
        luaSec:InputText(reg("lua_code"), "Код", "", function(v) C.lua_code = v end)
        luaSec:Button("Выполнить", function()
            if C.lua_code == "" then return end
            local chunk = loadstring(C.lua_code)
            if not chunk then setStatus("Ошибка компиляции"); return end
            local ok, err = pcall(chunk)
            setStatus(ok and "Код выполнен" or ("Ошибка: " .. tostring(err)))
        end)

        local cfg = tab:Section("КОНФИГИ", "Right")
        cfg:InputText(reg("cfg_name"), "Имя файла", "sperma_config", function(v) C.cfg_name = v end)
        cfg:Button("Сохранить", function()
            local data = {}
            for k, v in pairs(C) do
                local tv = type(v)
                if tv == "boolean" or tv == "number" or tv == "string" then data[k] = v end
            end
            local ok, err = pcall(function() writefile(C.cfg_name .. ".json", HttpService:JSONEncode(data)) end)
            setStatus(ok and "Конфиг сохранён" or ("Ошибка: " .. tostring(err)))
        end)
        cfg:Button("Загрузить", function()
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

        local info = tab:Section("ИНФО", "Left")
        info:Text("Экзекьютор: " .. tostring(safe(function() return identifyexecutor() end) or "?"))
        info:Text("Статус: " .. STATUS)
        info:Button("Выгрузить", function() pcall(function() _G.__SPERMAHUB_CLEANUP() end) end)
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

-- ========== циклы ==========
Bind(RunService.RenderStepped, function()
    if HUD then
        pcall(function()
            HUD.Visible = (not GUI_OK) or now() < HUD_UNTIL
            if GUI_ERR then HUD.Color = Color3.new(1, 0.45, 0.45) end
        end)
    end
    Camera = workspace.CurrentCamera or Camera
    pull()
    farmTick()
end)

Bind(RunService.Heartbeat, function()
    updateTools()
    autoreloadTick()
end)

Bind(Players.PlayerRemoving, function(p)
    HumBase[p] = nil
end)

-- ========== cleanup ==========
_G.__SPERMAHUB_CLEANUP = function()
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    table.clear(Conns)
    pcall(invisRestore)
    pcall(function()
        local hum = getHum(LocalPlayer)
        if hum then
            local b = HumBase[hum]
            hum.WalkSpeed = b and b.WS or 16
        end
    end)
    pcall(function() UI.RemoveTab("SpermaHub") end)
    pcall(function() if HUD then HUD.Visible = false; HUD:Remove() end end)
    _G.__SPERMAHUB_LOADED = nil
end

if type(notify) ~= "function" then
    notify = function(msg) print("[SpermaHub] " .. tostring(msg)) end
end
pcall(notify, "Загружен. Вкладка SpermaHub.", "SpermaHub", 5)
