-- доларов пр
if _G.__SPERMAHUB_LOADED then pcall(function() _G.__SPERMAHUB_CLEANUP() end) end
_G.__SPERMAHUB_LOADED = true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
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
    esp_on = false,
    mace_on = false,
    mace_range = 20,
    wc_delay = 250,
    wc_vk = 0x47,
    wc_name = "Wind Charge",
    mace_name = "Mace",
}
for k, v in pairs(DEFAULTS) do C[k] = v end

local STATUS = "Готово"
local function setStatus(text)
    text = tostring(text)
    if text == STATUS then return end
    STATUS = text
    if type(notify) == "function" then pcall(notify, STATUS, "SpermaHub", 4) else print("[SpermaHub] " .. STATUS) end
end

-- ========== клавиши и бинд ==========
local KEYNAMES = {
    [0x01] = "ЛКМ", [0x02] = "ПКМ", [0x04] = "СКМ", [0x05] = "Мышь 4", [0x06] = "Мышь 5",
    [0x20] = "Пробел", [0x0D] = "Enter", [0x09] = "Tab", [0x1B] = "Esc",
    [0x10] = "Shift", [0x11] = "Ctrl", [0x12] = "Alt",
    [0x25] = "Стрелка влево", [0x26] = "Стрелка вверх", [0x27] = "Стрелка вправо", [0x28] = "Стрелка вниз",
}
for c = 0x41, 0x5A do KEYNAMES[c] = string.char(c) end
for f = 1, 12 do KEYNAMES[0x6F + f] = "F" .. f end
for d = 0, 9 do KEYNAMES[0x30 + d] = tostring(d) end

local SCAN = { 0x01, 0x02, 0x04, 0x05, 0x20, 0x0D, 0x09, 0x10, 0x11, 0x12, 0x25, 0x26, 0x27, 0x28 }
for c = 0x41, 0x5A do table.insert(SCAN, c) end
for f = 1, 12 do table.insert(SCAN, 0x6F + f) end

local function keyName(vk)
    return KEYNAMES[vk] or ("VK " .. tostring(vk))
end

local function isDown(vk)
    if vk == 0x01 then return safe(ismouse1pressed) == true end
    if vk == 0x02 and type(ismouse2pressed) == "function" then return safe(ismouse2pressed) == true end
    if type(iskeypressed) ~= "function" then return false end
    return safe(iskeypressed, vk) == true
end

local function clickMouse()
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
    return false
end

-- ========== предметы: заряд ветра и мейс ==========
local WIND_KEYS = { "wind charge", "windcharge", "wind_charge", "ветрян", "заряд ветра", "ветер" }
local MACE_KEYS = { "mace", "булав", "мейс", "палиц" }

local function nameMatch(itemName, custom, keys)
    local n = tostring(itemName or ""):lower()
    if custom and custom ~= "" and n:find(custom:lower(), 1, true) then return true end
    for i = 1, #keys do
        if n:find(keys[i], 1, true) then return true end
    end
    return false
end

local function findTool(keys, custom)
    local char = LocalPlayer and LocalPlayer.Character
    if char then
        local d = char:GetDescendants()
        for i = 1, #d do
            local v = d[i]
            if v:IsA("Tool") and nameMatch(v.Name, custom, keys) then return v end
        end
    end
    local bp = LocalPlayer and LocalPlayer:FindFirstChildOfClass("Backpack")
    if not bp then bp = LocalPlayer and LocalPlayer:FindFirstChild("Backpack") end
    if bp then
        local d = bp:GetDescendants()
        for i = 1, #d do
            local v = d[i]
            if v:IsA("Tool") and nameMatch(v.Name, custom, keys) then return v end
        end
    end
    return nil
end

local function equipTool(tool)
    local char = LocalPlayer and LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hum or not tool then return false end
    pcall(function() hum:EquipTool(tool) end)
    if tool.Parent == char then return true end
    pcall(function() tool.Parent = char end)
    return tool.Parent == char
end

local function nearestEnemy(pos, range)
    local best, bestD = nil, tonumber(range) or 20
    local list = safe(function() return Players:GetPlayers() end) or {}
    for i = 1, #list do
        local plr = list[i]
        if plr ~= LocalPlayer then
            local ch = plr.Character
            local root = ch and ch:FindFirstChild("HumanoidRootPart")
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            if root and (not hum or hum.Health > 0) then
                local d = (root.Position - pos).Magnitude
                if d <= bestD then best, bestD = plr, d end
            end
        end
    end
    return best, bestD
end

-- ========== авто мейс ==========
local MaceUntil = 0
local lastMaceAt = 0

local function maceTick()
    local combo = now() < MaceUntil
    if not C.mace_on and not combo then return end
    if now() - lastMaceAt < 0.15 then return end
    local char = LocalPlayer and LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or (hum and hum.Health <= 0) then return end
    local v = safe(function() return root.AssemblyLinearVelocity end)
    if v == nil then v = safe(function() return root.Velocity end) end
    local vy = 0
    if v ~= nil then
        local ok, y = pcall(function() return v.Y end)
        if ok and type(y) == "number" then vy = y end
    end
    if vy > -1 then return end
    local target = nearestEnemy(root.Position, C.mace_range)
    if not target then return end
    local heldMace = false
    local d = char:GetDescendants()
    for i = 1, #d do
        local t = d[i]
        if t:IsA("Tool") and t.Parent == char and nameMatch(t.Name, C.mace_name, MACE_KEYS) then
            heldMace = true
            break
        end
    end
    if not heldMace then
        local mace = findTool(MACE_KEYS, C.mace_name)
        if mace then
            equipTool(mace)
            lastMaceAt = now()
            return
        end
        if not combo then return end
    end
    if clickMouse() then lastMaceAt = now() end
end

-- ========== бинд: заряд ветра → мейс ==========
local ComboBusy = false

local function windCombo()
    if ComboBusy then return end
    if type(task) ~= "table" or type(task.spawn) ~= "function" then
        setStatus("Нет task.spawn — бинд не работает")
        return
    end
    ComboBusy = true
    task.spawn(function()
        local char = LocalPlayer and LocalPlayer.Character
        if not char then ComboBusy = false; return end
        local wc = findTool(WIND_KEYS, C.wc_name)
        if wc then
            equipTool(wc)
            wait(0.12)
            local used = false
            local okA, act = pcall(function() return wc.Activate end)
            if okA and type(act) == "function" then
                used = pcall(function() wc:Activate() end)
            end
            if not used then clickMouse() end
            setStatus("Заряд ветра → мейс")
        else
            setStatus("Заряд ветра не найден (ищу «" .. tostring(C.wc_name) .. "»)")
        end
        wait(math.max(C.wc_delay, 50) / 1000)
        local mace = findTool(MACE_KEYS, C.mace_name)
        if mace and char == LocalPlayer.Character then
            equipTool(mace)
            wait(0.08)
        end
        MaceUntil = now() + 3
        ComboBusy = false
    end)
end

local Capturing, CapturePhase = false, nil
local BindDown = {}

local function startBind()
    Capturing, CapturePhase = true, "up"
    for i = 1, #SCAN do BindDown[SCAN[i]] = nil end
    BindDown[0x1B] = nil
    setStatus("Нажми новую клавишу для бинда (Esc — отмена)")
end

local function bindTick()
    if Capturing then
        if CapturePhase == "up" then
            local busy = false
            for i = 1, #SCAN do if isDown(SCAN[i]) then busy = true; break end end
            if not busy then CapturePhase = "down" end
            return
        end
        local esc = isDown(0x1B)
        if esc and not BindDown[0x1B] then
            Capturing = false
            BindDown[0x1B] = true
            setStatus("Бинд отменён")
            return
        end
        BindDown[0x1B] = esc
        for i = 1, #SCAN do
            local vk = SCAN[i]
            local d = isDown(vk)
            local prev = BindDown[vk]
            BindDown[vk] = d
            if d and not prev then
                C.wc_vk = vk
                Capturing = false
                setStatus("Бинд: заряд ветра + авто мейс → " .. keyName(vk))
                return
            end
        end
        return
    end
    local vk = C.wc_vk
    if type(vk) == "number" and vk > 0 then
        local d = isDown(vk)
        if d and not BindDown[vk] then windCombo() end
        BindDown[vk] = d
    end
end

-- ========== ESP на игроков (как в Minecraft) ==========
local ESP = { frames = {} }

local function hideFrame(fr)
    pcall(function()
        fr.boxOut.Visible = false
        fr.boxIn.Visible = false
        fr.nameT.Visible = false
        fr.hpBg.Visible = false
        fr.hpFg.Visible = false
    end)
end

local function removeFrame(plr)
    local fr = ESP.frames[plr]
    if not fr then return end
    pcall(function()
        for _, d in pairs(fr) do d:Remove() end
    end)
    ESP.frames[plr] = nil
end

local function mkFrame(plr)
    local ok, fr = pcall(function()
        local boxOut = Drawing.new("Square")
        boxOut.Filled = false
        boxOut.Thickness = 3
        boxOut.Color = Color3.new(0, 0, 0)
        boxOut.ZIndex = 2
        boxOut.Visible = false
        local boxIn = Drawing.new("Square")
        boxIn.Filled = false
        boxIn.Thickness = 1
        boxIn.Color = Color3.new(1, 1, 1)
        boxIn.Transparency = 0.85
        boxIn.ZIndex = 2
        boxIn.Visible = false
        local nameT = Drawing.new("Text")
        nameT.Center = true
        nameT.Outline = true
        nameT.Color = Color3.new(1, 1, 1)
        nameT.Size = 14
        nameT.ZIndex = 3
        nameT.Visible = false
        local hpBg = Drawing.new("Square")
        hpBg.Filled = true
        hpBg.Color = Color3.new(0.08, 0.08, 0.08)
        hpBg.ZIndex = 2
        hpBg.Visible = false
        local hpFg = Drawing.new("Square")
        hpFg.Filled = true
        hpFg.Color = Color3.new(0.3, 0.95, 0.35)
        hpFg.ZIndex = 3
        hpFg.Visible = false
        return { boxOut = boxOut, boxIn = boxIn, nameT = nameT, hpBg = hpBg, hpFg = hpFg }
    end)
    if ok and fr then ESP.frames[plr] = fr end
end

local function espTick()
    if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then return end
    local cam = safe(function() return workspace.CurrentCamera end)
    local list = safe(function() return Players:GetPlayers() end) or {}
    for i = 1, #list do
        local plr = list[i]
        if plr ~= LocalPlayer then
            local fr = ESP.frames[plr]
            if not fr then mkFrame(plr); fr = ESP.frames[plr] end
            if fr then
                local ch = plr.Character
                local root = ch and ch:FindFirstChild("HumanoidRootPart")
                local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                local shown = false
                if C.esp_on and cam and root and (not hum or hum.Health > 0) then
                    local okP, top, visTop, bot = pcall(function()
                        local t, vt = cam:WorldToViewportPoint(root.Position + Vector3.new(0, 3, 0))
                        local b = cam:WorldToViewportPoint(root.Position + Vector3.new(0, -3.5, 0))
                        return t, vt, b
                    end)
                    if okP and top and bot and visTop then
                        local h = math.abs(bot.Y - top.Y)
                        if h >= 6 then
                            local w = h * 0.62
                            local x = top.X - w / 2
                            local y = top.Y
                            local cx = top.X
                            local hp = hum and hum.Health or 100
                            local maxhp = hum and math.max(hum.MaxHealth, 1) or 100
                            local k = hp / maxhp
                            if k < 0 then k = 0 elseif k > 1 then k = 1 end
                            pcall(function()
                                fr.boxOut.Position = Vector2.new(x, y)
                                fr.boxOut.Size = Vector2.new(w, h)
                                fr.boxOut.Visible = true
                                fr.boxIn.Position = Vector2.new(x, y)
                                fr.boxIn.Size = Vector2.new(w, h)
                                fr.boxIn.Visible = true
                                fr.nameT.Text = tostring(plr.Name)
                                fr.nameT.Position = Vector2.new(cx, y - 18)
                                fr.nameT.Visible = true
                                fr.hpBg.Position = Vector2.new(x - 7, y)
                                fr.hpBg.Size = Vector2.new(3, h)
                                fr.hpBg.Visible = true
                                fr.hpFg.Position = Vector2.new(x - 7, y + h * (1 - k))
                                fr.hpFg.Size = Vector2.new(3, h * k)
                                fr.hpFg.Color = Color3.new(1 - k * 0.85, k * 0.9, 0.2)
                                fr.hpFg.Visible = true
                            end)
                            shown = true
                        end
                    end
                end
                if not shown then hideFrame(fr) end
            end
        end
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

        main:Toggle(reg("esp_on"), "ESP на игроков (как в Minecraft)", false)
        main:Toggle(reg("mace_on"), "Авто мейс (падение на игрока)", false)
        main:SliderInt(reg("mace_range"), "Дистанция мейса, студов", 3, 60, 20)
        main:SliderInt(reg("wc_delay"), "Пауза после заряда ветра, мс", 50, 1500, 250)

        main:Text("Предметы и бинд: заряд ветра → мейс")
        main:InputText("wc_name", "Предмет: заряд ветра", "Wind Charge", function(v) C.wc_name = v end)
        main:InputText("mace_name", "Предмет: мейс", "Mace", function(v) C.mace_name = v end)
        main:Button("Назначить бинд (сейчас: " .. keyName(C.wc_vk) .. ")", startBind)
        main:Button("Выгрузить", function() pcall(function() _G.__SPERMAHUB_CLEANUP() end) end)

        main:Text("Экзекьютор: " .. tostring(safe(function() return identifyexecutor() end) or "?"))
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
        hudSet("SpermaHub загружен. Бинд заряд ветра + мейс: " .. keyName(C.wc_vk), true)
    end
end

Bind(Players.PlayerRemoving, function(plr) removeFrame(plr) end)

Bind(RunService.RenderStepped, function()
    if HUD then
        pcall(function()
            HUD.Visible = (not GUI_OK) or now() < HUD_UNTIL
            if GUI_ERR then HUD.Color = Color3.new(1, 0.45, 0.45) end
        end)
    end
    pull()
    bindTick()
    espTick()
end)

Bind(RunService.Heartbeat, function()
    maceTick()
end)

_G.__SPERMAHUB_CLEANUP = function()
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    table.clear(Conns)
    for plr in pairs(ESP.frames) do removeFrame(plr) end
    pcall(function() if HUD then HUD.Visible = false; HUD:Remove() end end)
    pcall(function() UI.RemoveTab("SpermaHub") end)
    _G.__SPERMAHUB_LOADED = nil
end

if type(notify) ~= "function" then
    notify = function(msg) print("[SpermaHub] " .. tostring(msg)) end
end
pcall(notify, "Загружен. Вкладка SpermaHub. Бинд заряд ветра + мейс: " .. keyName(C.wc_vk), "SpermaHub", 5)
