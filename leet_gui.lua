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
    ca_vk = 0x2A,
    ca_item = "Crystal",
    ca_place_range = 5,
    ca_break_range = 5,
    ca_wall_range = 3,
    ca_min_dmg = 4,
    ca_max_self = 8,
    ca_place_delay = 0,
    ca_break_delay = 0,
    ca_vibe = 73,
    ca_lag_blend = 50,
    ca_banana_cycles = 7,
    ca_lookahead = 3,
    ca_threads = 12,
    ca_place_mode = 4,
    ca_rotate_mode = 5,
    ca_swing_mode = 5,
    ca_priority = 5,
    ca_sync = 2,
    ca_multi_place = true,
    ca_anti_suicide = true,
    ca_face_place = false,
    ca_predict = true,
    ca_inhibit_fear = true,
    ca_glow = true,
    ca_debug = false,
    ca_silent_switch = true,
    ca_packet_fix = true,
}
for k, v in pairs(DEFAULTS) do C[k] = v end

local PLACE_MODES = { "SMART", "SMARTER", "SMARTEST", "GALAXY_BRAIN", "OFFENSIVE_DEFENSIVE_NEUTRAL" }
local ROTATE_MODES = { "NONE", "PACKET", "SERVER", "CLIENT", "SPIN_THEN_PRAY", "VIBES_ONLY" }
local SWING_MODES = { "MAINHAND", "OFFHAND", "BOTH", "NEITHER", "YES" }
local PRIORITIES = { "CLOSEST", "LOWEST_HEALTH", "HIGHEST_DAMAGE", "MOST_SUSPICIOUS", "RANDOM_BUT_SMART" }
local SYNCS = { "BANANA_V1", "BANANA_V2", "LEGACY_BANANA", "NO_BANANA" }

local STATUS = "Готово"
local function setStatus(text)
    text = tostring(text)
    if text == STATUS then return end
    STATUS = text
    if type(notify) == "function" then pcall(notify, STATUS, "SpermaHub", 4) else print("[SpermaHub] " .. STATUS) end
end

local function cycleEnum(key, names, label)
    C[key] = (math.floor(C[key]) % #names) + 1
    setStatus(label .. ": " .. names[C[key]])
end

-- ========== клавиши и бинд ==========
local KEYNAMES = {
    [0x01] = "ЛКМ", [0x02] = "ПКМ", [0x04] = "СКМ", [0x05] = "Мышь 4", [0x06] = "Мышь 5",
    [0x20] = "Пробел", [0x0D] = "Enter", [0x09] = "Tab", [0x1B] = "Esc",
    [0x10] = "Shift", [0x11] = "Ctrl", [0x12] = "Alt",
    [0x25] = "Стрелка влево", [0x26] = "Стрелка вверх", [0x27] = "Стрелка вправо", [0x28] = "Стрелка вниз",
    [0x2A] = "*",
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

local Capturing, CapturePhase, CaptureKind = false, nil, nil
local BindDown = {}

local function startBind(kind)
    Capturing, CapturePhase, CaptureKind = true, "up", kind or "wc"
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
                Capturing = false
                if CaptureKind == "ca" then
                    C.ca_vk = vk
                    setStatus("Бинд Crystal Aura → " .. keyName(vk))
                else
                    C.wc_vk = vk
                    setStatus("Бинд: заряд ветра + авто мейс → " .. keyName(vk))
                end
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
    local vk2 = C.ca_vk
    if type(vk2) == "number" and vk2 > 0 then
        local d = isDown(vk2)
        if d and not BindDown[vk2] then
            C.crystal_on = not C.crystal_on
            pcall(UI.SetValue, "crystal_on", C.crystal_on)
            setStatus("Crystal Aura: " .. (C.crystal_on and "вкл" or "выкл"))
        end
        BindDown[vk2] = d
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

-- ========== crystal aura (порт CrystalAuraPro из Minecraft) ==========
local CA = {}
do
    local CRYSTAL_KEYS = { "crystal", "кристалл", "энд кристалл" }
    local EXPLOSION_RADIUS = 8
    local MAX_CRYSTAL_DMG = 36

    local placeTimerAt, breakTimerAt = -1000, -1000
    local lastPulse = now()
    local vibeScore = 0.0
    local tickCounter, bananaPhase = 0, 0
    local candidates = {}
    local lastBestCandidate = nil
    local lastPlacedPos = nil
    local profiles = {}
    local lastProfileAt = -1000
    local posSamples = {}
    local lastDebugAt = -1000
    local lastWarnAt = -1000
    local fakeYaw, fakePitch = 0.0, 0.0
    local transformAngle = 0.0
    local glowBox, glowText = nil, nil

    local function clampNum(v, lo, hi)
        if v < lo then return lo end
        if v > hi then return hi end
        return v
    end

    local function myParts()
        local ch = LocalPlayer and LocalPlayer.Character
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        return ch, root, hum
    end

    local function crystalTool()
        return findTool(CRYSTAL_KEYS, C.ca_item)
    end

    local function tapKey(vk)
        if type(keypress) == "function" then
            pcall(keypress, vk)
            if type(keyrelease) == "function" then pcall(keyrelease, vk) end
        elseif vk == 0x02 and type(mouse2click) == "function" then
            pcall(mouse2click)
        end
    end

    local function interact()
        if math.floor(C.ca_swing_mode) == 4 then
            local ch = myParts()
            local tool = ch and ch:FindFirstChildOfClass("Tool")
            if tool then
                pcall(function()
                    if type(tool.Activate) == "function" then tool:Activate() end
                end)
            end
        else
            clickMouse()
        end
    end

    local function swing()
        local m = math.floor(C.ca_swing_mode)
        if m == 2 or m == 3 then tapKey(0x02) end
    end

    local function pulseLattice()
        local t = now()
        local deltaMs = (t - lastPulse) * 1000
        lastPulse = t
        local blend = clampNum(C.ca_lag_blend / 100, 0, 1)
        local stabilized = clampNum(1 - math.abs(deltaMs - 50) / 500, 0, 1)
        stabilized = stabilized * (0.5 + blend * 0.5)
        vibeScore = (vibeScore * 0.9) + (stabilized * 0.1)
        if vibeScore > 1.0 then vibeScore = vibeScore % 1.0 end
    end

    local function measureVibe(plr)
        local ch = plr and plr.Character
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if not root then return 0.5 end
        local hpFrac = 1
        if hum then hpFrac = clampNum(hum.Health / math.max(hum.MaxHealth, 1), 0, 1) end
        local v = safe(function() return root.AssemblyLinearVelocity end)
        if v == nil then v = safe(function() return root.Velocity end) end
        local speed = 0
        if v ~= nil then
            local ok, sp = pcall(function() return v.Magnitude end)
            if ok and type(sp) == "number" then speed = sp end
        end
        return clampNum(0.5 + hpFrac * 0.3 + clampNum(speed / 100, 0, 1) * 0.2, 0, 1)
    end

    local function profileAverage(plr)
        local prof = profiles[plr]
        if not prof or #prof.samples == 0 then return 0.5 end
        local sum = 0
        for i = 1, #prof.samples do sum = sum + prof.samples[i] end
        return sum / #prof.samples
    end

    local function refreshProfiles()
        local t = now()
        if (t - lastProfileAt) * 1000 < 250 then return end
        lastProfileAt = t
        for plr, prof in pairs(profiles) do
            if t - prof.last > 10 then profiles[plr] = nil end
        end
        local list = safe(function() return Players:GetPlayers() end) or {}
        for i = 1, #list do
            local plr = list[i]
            if plr ~= LocalPlayer then
                local ch = plr.Character
                if ch then
                    local hum = ch:FindFirstChildOfClass("Humanoid")
                    local prof = profiles[plr]
                    if not prof then prof = { samples = {}, last = t }; profiles[plr] = prof end
                    local hpFrac = 1
                    if hum then hpFrac = clampNum(hum.Health / math.max(hum.MaxHealth, 1), 0, 1) end
                    local root = ch:FindFirstChild("HumanoidRootPart")
                    local speed = 0
                    if root then
                        local v = safe(function() return root.AssemblyLinearVelocity end)
                        if v == nil then v = safe(function() return root.Velocity end) end
                        if v ~= nil then
                            local ok, sp = pcall(function() return v.Magnitude end)
                            if ok and type(sp) == "number" then speed = sp end
                        end
                    end
                    local blended = measureVibe(plr) * 0.6 + hpFrac * 0.3 + clampNum(speed / 100, 0, 1) * 0.1
                    table.insert(prof.samples, clampNum(blended, 0, 1))
                    if #prof.samples > 32 then table.remove(prof.samples, 1) end
                    prof.last = t
                end
            end
        end
    end

    local function estimateDamage(site, atPos)
        local d = (site - atPos).Magnitude
        local k = 1 - d / EXPLOSION_RADIUS
        if k <= 0 then return 0 end
        return MAX_CRYSTAL_DMG * k
    end

    local function wallBlocked(targetPos)
        local _, root = myParts()
        if not root or type(workspace.Raycast) ~= "function" then return false end
        local ok, hit = pcall(function()
            local list = Players:GetPlayers()
            local filter = {}
            for i = 1, #list do
                local c = list[i].Character
                if c then table.insert(filter, c) end
            end
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = filter
            return workspace:Raycast(root.Position, targetPos - root.Position, params)
        end)
        return ok and hit ~= nil
    end

    local function divineSites(targetPos, myPos, placeRange, lookahead)
        local sites = {}
        local function add(dx, dy, dz)
            sites[#sites + 1] = Vector3.new(targetPos.X + dx, targetPos.Y + dy, targetPos.Z + dz)
        end
        add(0, 0, 0)
        add(0, 1.5, 0)
        add(0, -2.5, 0)
        local rings = 1 + math.floor(math.max(0, lookahead) / 2)
        for ring = 1, rings do
            local rad = ring * 1.3
            for i = 1, 8 do
                local ang = (i - 1) * math.pi / 4
                local dx, dz = math.cos(ang) * rad, math.sin(ang) * rad
                add(dx, 0, dz)
                add(dx, 1.5, dz)
                add(dx, -2.5, dz)
            end
        end
        local out = {}
        for i = 1, #sites do
            if (sites[i] - myPos).Magnitude <= placeRange then table.insert(out, sites[i]) end
        end
        return out
    end

    local function pickTarget()
        local _, myRoot = myParts()
        if not myRoot then return nil end
        local list = safe(function() return Players:GetPlayers() end) or {}
        local maxDist = math.max(C.ca_place_range, 4) + 16
        local best, bestScore = nil, -math.huge
        local mode = math.floor(C.ca_priority)
        for i = 1, #list do
            local plr = list[i]
            if plr ~= LocalPlayer then
                local ch = plr.Character
                local root = ch and ch:FindFirstChild("HumanoidRootPart")
                local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                if root and (not hum or hum.Health > 0) then
                    local d = (root.Position - myRoot.Position).Magnitude
                    if d <= maxDist then
                        local score
                        if mode == 1 then score = 1000 - d
                        elseif mode == 2 then score = 1000 - (hum and hum.Health or 0)
                        elseif mode == 3 then score = 1000 - d
                        elseif mode == 4 then score = profileAverage(plr) * 100 + math.random() * 10
                        else score = profileAverage(plr) * 100 + math.random() * 0.01 end
                        if score > bestScore then
                            bestScore = score
                            best = { plr = plr, root = root, hum = hum, hp = hum and hum.Health or 0 }
                        end
                    end
                end
            end
        end
        return best
    end

    local function evaluateSite(site, target, myPos)
        local targetDamage = estimateDamage(site, target.root.Position)
        local selfDamage = estimateDamage(site, myPos) * 0.1
        if C.ca_anti_suicide and selfDamage > C.ca_max_self then return nil end
        if targetDamage < C.ca_min_dmg and not C.ca_face_place then return nil end
        local vibe = (targetDamage / MAX_CRYSTAL_DMG) * 0.4
            + (1 - selfDamage / MAX_CRYSTAL_DMG) * 0.3
            + vibeScore * 0.3
        vibe = clampNum(vibe, 0, 1)
        if vibe < C.ca_vibe / 100 then return nil end
        return {
            pos = site, damage = targetDamage, selfDamage = selfDamage, vibe = vibe,
            plr = target.plr, hp = target.hp,
            placeDist = (site - myPos).Magnitude,
            rand = math.random(),
        }
    end

    local function candidateBetter(a, b)
        local mode = math.floor(C.ca_priority)
        if mode == 1 then return a.placeDist < b.placeDist
        elseif mode == 2 then return a.hp < b.hp
        elseif mode == 3 then return a.damage > b.damage
        elseif mode == 4 then return a.vibe * (1 + a.rand * 0.5) > b.vibe * (1 + b.rand * 0.5)
        else return a.vibe + a.rand * 0.01 > b.vibe + b.rand * 0.01 end
    end

    local function recomputeCandidates()
        candidates = {}
        local target = pickTarget()
        local _, myRoot = myParts()
        if not target or not myRoot then return end
        local blocked = wallBlocked(target.root.Position)
        local sites = divineSites(target.root.Position, myRoot.Position, C.ca_place_range, C.ca_lookahead)
        for i = 1, #sites do
            local site = sites[i]
            if (not blocked) or (site - target.root.Position).Magnitude <= C.ca_wall_range then
                local cand = evaluateSite(site, target, myRoot.Position)
                if cand then table.insert(candidates, cand) end
            end
        end
        table.sort(candidates, candidateBetter)
        if candidates[1] then lastBestCandidate = candidates[1] end
    end

    local function pushSample()
        local c = candidates[1]
        if not c then return end
        local ch = c.plr and c.plr.Character
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        if not root then return end
        table.insert(posSamples, root.Position)
        if #posSamples > 16 then table.remove(posSamples, 1) end
    end

    local function resolveAimPoint()
        local c = candidates[1]
        if not c then return nil end
        local p = c.pos
        if C.ca_predict and #posSamples >= 2 then
            local first, last = posSamples[1], posSamples[#posSamples]
            local dt = (#posSamples - 1) * 0.0167
            if dt > 0 then
                local vel = (last - first) * (1 / dt)
                p = p + vel * (math.max(0, C.ca_lookahead) * 0.05)
            end
        end
        local _, root = myParts()
        if root then
            local ox, oz = p.X - root.Position.X, p.Z - root.Position.Z
            local cs, sn = math.cos(transformAngle), math.sin(transformAngle)
            p = Vector3.new(root.Position.X + ox * cs - oz * sn, p.Y, root.Position.Z + ox * sn + oz * cs)
        end
        return p
    end

    local function shouldPlace()
        if #candidates == 0 then return false end
        if (now() - placeTimerAt) * 1000 < C.ca_place_delay then return false end
        if C.ca_inhibit_fear and vibeScore < 0.05 then return false end
        if math.floor(C.ca_sync) == 4 and bananaPhase % 2 ~= 0 then return false end
        return true
    end

    local function executePlace()
        local cand = table.remove(candidates, 1)
        if not cand then return end
        lastBestCandidate = cand
        local tool = crystalTool()
        if not tool then
            if now() - lastWarnAt > 2 then
                lastWarnAt = now()
                setStatus("Crystal Aura: нет предмета «" .. tostring(C.ca_item) .. "»")
            end
            return
        end
        local char, _, hum = myParts()
        if not char or not hum or hum.Health <= 0 then return end
        local prevTool = char:FindFirstChildOfClass("Tool")
        equipTool(tool)
        lastPlacedPos = cand.pos
        placeTimerAt = now()
        interact()
        swing()
        if C.ca_silent_switch and prevTool and prevTool ~= tool
            and type(task) == "table" and type(task.spawn) == "function" then
            task.spawn(function()
                wait(0.08)
                if LocalPlayer.Character == char and prevTool.Parent then equipTool(prevTool) end
            end)
        end
        if C.ca_multi_place then
            for _ = 1, math.min(2, #candidates) do
                table.remove(candidates, 1)
                interact()
            end
        end
    end

    local function findCrystalEntity(pos)
        local ws = workspace
        local ok, d = pcall(function() return ws:GetDescendants() end)
        if not ok or type(d) ~= "table" then return nil end
        local chars = {}
        local plist = safe(function() return Players:GetPlayers() end) or {}
        for i = 1, #plist do
            if plist[i].Character then chars[plist[i].Character] = true end
        end
        local best, bestD = nil, C.ca_break_range
        for i = 1, #d do
            local v = d[i]
            if v.IsA and (v:IsA("BasePart") or v:IsA("Model")) and not v:IsA("Tool")
                and nameMatch(v.Name, C.ca_item, CRYSTAL_KEYS) then
                local anc = v
                local inChar = false
                while anc ~= nil and anc ~= ws do
                    if chars[anc] then inChar = true; break end
                    anc = anc.Parent
                end
                if not inChar then
                    local vp = safe(function() return v.Position end)
                    if vp == nil then vp = safe(function() return v:GetPivot().Position end) end
                    if vp ~= nil then
                        local dist = (vp - pos).Magnitude
                        if dist <= bestD then best, bestD = v, dist end
                    end
                end
            end
        end
        return best
    end

    local function shouldBreak()
        if lastPlacedPos == nil then return false end
        if (now() - breakTimerAt) * 1000 < C.ca_break_delay then return false end
        return true
    end

    local function executeBreak()
        local target = lastPlacedPos
        if not target then return end
        local ent = findCrystalEntity(target)
        if not ent then return end
        interact()
        swing()
        breakTimerAt = now()
        lastPlacedPos = nil
    end

    local function glowHide()
        if glowBox then pcall(function() glowBox.Visible = false end) end
        if glowText then pcall(function() glowText.Visible = false end) end
    end

    function CA.render()
        if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then return end
        local c = candidates[1] or lastBestCandidate
        if not C.crystal_on or not C.ca_glow or not c then glowHide(); return end
        local cam = safe(function() return workspace.CurrentCamera end)
        if not cam then glowHide(); return end
        if not glowBox then
            pcall(function()
                glowBox = Drawing.new("Square")
                glowBox.Filled = false
                glowBox.Thickness = 2
                glowBox.Color = Color3.new(1, 0, 1)
                glowBox.Transparency = 0.75
                glowBox.ZIndex = 4
                glowBox.Visible = false
                glowText = Drawing.new("Text")
                glowText.Center = true
                glowText.Outline = true
                glowText.Color = Color3.new(1, 0.75, 1)
                glowText.Size = 13
                glowText.ZIndex = 5
                glowText.Visible = false
            end)
        end
        if not glowBox or not glowText then return end
        local okP, top, visTop, bot = pcall(function()
            local t, vt = cam:WorldToViewportPoint(c.pos + Vector3.new(0, 2, 0))
            local b = cam:WorldToViewportPoint(c.pos - Vector3.new(0, 2, 0))
            return t, vt, b
        end)
        if not okP or not top or not bot or not visTop then glowHide(); return end
        local h = math.abs(bot.Y - top.Y)
        if h < 6 then h = 6 end
        local w = h
        local x = top.X - w / 2
        local y = top.Y
        pcall(function()
            glowBox.Position = Vector2.new(x, y)
            glowBox.Size = Vector2.new(w, h)
            glowBox.Visible = true
            glowText.Text = string.format("vibe %.2f | dmg %.1f", c.vibe, c.damage)
            glowText.Position = Vector2.new(top.X, y - 16)
            glowText.Visible = true
        end)
    end

    function CA.rotate()
        if not C.crystal_on then return end
        local mode = math.floor(C.ca_rotate_mode)
        if mode == 1 then return end
        local cam = safe(function() return workspace.CurrentCamera end)
        if not cam then return end
        local _, root = myParts()
        if not root then return end
        local pos = root.Position
        local okCF, camPos = pcall(function() return cam.CFrame.Position end)
        if okCF and camPos then pos = camPos end
        pcall(function()
            if mode == 5 then
                fakeYaw = fakeYaw + 137.5 * math.sin(tickCounter * 0.314)
                fakePitch = clampNum(fakePitch + math.cos(tickCounter) * 3.0, -90, 90)
                cam.CFrame = CFrame.new(pos) * CFrame.Angles(math.rad(fakePitch), math.rad(fakeYaw), 0)
            elseif mode == 6 then
                local yaw = vibeScore * 360.0
                local pitch = vibeScore * 90.0 - 45.0
                cam.CFrame = CFrame.new(pos) * CFrame.Angles(math.rad(pitch), math.rad(yaw), 0)
            else
                local aim = resolveAimPoint()
                if aim then cam.CFrame = CFrame.lookAt(pos, aim) end
            end
        end)
    end

    function CA.tick()
        if not C.crystal_on then
            if glowBox then glowHide() end
            if #candidates > 0 then candidates = {} end
            lastBestCandidate = nil
            lastPlacedPos = nil
            return
        end
        tickCounter = tickCounter + 1
        local cycles = math.max(1, math.floor(C.ca_banana_cycles))
        bananaPhase = (bananaPhase + 1) % cycles
        transformAngle = tickCounter * 0.0174533
        pulseLattice()
        refreshProfiles()
        if bananaPhase == 0 or #candidates == 0 then recomputeCandidates() end
        pushSample()
        if shouldPlace() then executePlace() end
        if shouldBreak() then executeBreak() end
        if C.ca_debug and now() - lastDebugAt > 0.5 then
            lastDebugAt = now()
            local line = string.format("[CAP] tick=%d banana=%d vibe=%.3f cands=%d threads=%d",
                tickCounter, bananaPhase, vibeScore, #candidates, math.floor(C.ca_threads))
            setStatus(line)
            print("[SpermaHub] " .. line)
        end
    end

    function CA.stop()
        candidates = {}
        lastBestCandidate = nil
        lastPlacedPos = nil
        glowHide()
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
        main:Button("Назначить бинд (сейчас: " .. keyName(C.wc_vk) .. ")", function() startBind("wc") end)
        main:Button("Выгрузить", function() pcall(function() _G.__SPERMAHUB_CLEANUP() end) end)

        main:Text("Экзекьютор: " .. tostring(safe(function() return identifyexecutor() end) or "?"))

        local ca = tab:Section("CRYSTAL AURA (Minecraft)", "Right")
        ca:Toggle(reg("crystal_on"), "Crystal Aura", false)
        ca:Button("Бинд вкл/выкл (сейчас: " .. keyName(C.ca_vk) .. ")", function() startBind("ca") end)
        ca:InputText("ca_item", "Предмет: кристалл", "Crystal", function(v) C.ca_item = v end)
        ca:Text("Режимы: нажми кнопку, чтобы сменить")
        ca:Button("PlaceMode: " .. PLACE_MODES[C.ca_place_mode] .. " (сменить)", function() cycleEnum("ca_place_mode", PLACE_MODES, "PlaceMode") end)
        ca:Button("Rotate: " .. ROTATE_MODES[C.ca_rotate_mode] .. " (сменить)", function() cycleEnum("ca_rotate_mode", ROTATE_MODES, "Rotate") end)
        ca:Button("Swing: " .. SWING_MODES[C.ca_swing_mode] .. " (сменить)", function() cycleEnum("ca_swing_mode", SWING_MODES, "Swing") end)
        ca:Button("Priority: " .. PRIORITIES[C.ca_priority] .. " (сменить)", function() cycleEnum("ca_priority", PRIORITIES, "Priority") end)
        ca:Button("Sync: " .. SYNCS[C.ca_sync] .. " (сменить)", function() cycleEnum("ca_sync", SYNCS, "Sync") end)
        ca:Text("Диапазоны, урон и задержки")
        ca:SliderInt(reg("ca_place_range"), "PlaceRange, студов", 0, 69, 5)
        ca:SliderInt(reg("ca_break_range"), "BreakRange, студов", 0, 69, 5)
        ca:SliderInt(reg("ca_wall_range"), "WallRange, студов", 0, 42, 3)
        ca:SliderInt(reg("ca_min_dmg"), "MinDamage", 0, 36, 4)
        ca:SliderInt(reg("ca_max_self"), "MaxSelfDmg", 0, 36, 8)
        ca:SliderInt(reg("ca_place_delay"), "PlaceDelay, мс", 0, 1000, 0)
        ca:SliderInt(reg("ca_break_delay"), "BreakDelay, мс", 0, 1000, 0)
        ca:SliderInt(reg("ca_vibe"), "VibeThreshold, %", 0, 100, 73)
        ca:SliderInt(reg("ca_lag_blend"), "LagBlend, %", 0, 100, 50)
        ca:SliderInt(reg("ca_banana_cycles"), "BananaCycles", 1, 77, 7)
        ca:SliderInt(reg("ca_lookahead"), "Lookahead", 0, 20, 3)
        ca:SliderInt(reg("ca_threads"), "Threads", 1, 4096, 12)
        ca:Text("Переключатели")
        ca:Toggle(reg("ca_multi_place"), "MultiPlace", true)
        ca:Toggle(reg("ca_anti_suicide"), "AntiSuicide", true)
        ca:Toggle(reg("ca_face_place"), "FacePlace", false)
        ca:Toggle(reg("ca_predict"), "PredictMotion", true)
        ca:Toggle(reg("ca_inhibit_fear"), "InhibitFear", true)
        ca:Toggle(reg("ca_glow"), "RenderGlow", true)
        ca:Toggle(reg("ca_debug"), "DebugVibes", false)
        ca:Toggle(reg("ca_silent_switch"), "SilentSwitch", true)
        ca:Toggle(reg("ca_packet_fix"), "PacketBananaFix", true)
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
    pcall(CA.rotate)
    pcall(CA.render)
end)

Bind(RunService.Heartbeat, function()
    maceTick()
    pcall(CA.tick)
end)

_G.__SPERMAHUB_CLEANUP = function()
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    table.clear(Conns)
    pcall(CA.stop)
    for plr in pairs(ESP.frames) do removeFrame(plr) end
    pcall(function() if HUD then HUD.Visible = false; HUD:Remove() end end)
    pcall(function() UI.RemoveTab("SpermaHub") end)
    _G.__SPERMAHUB_LOADED = nil
end

if type(notify) ~= "function" then
    notify = function(msg) print("[SpermaHub] " .. tostring(msg)) end
end
pcall(notify, "Загружен. Вкладка SpermaHub. Бинд заряд ветра + мейс: " .. keyName(C.wc_vk), "SpermaHub", 5)
