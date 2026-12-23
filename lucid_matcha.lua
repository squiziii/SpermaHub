-- LUCID 9.32 -> Matcha LuaVM (порт боевой части).
-- Оригинал строит всё меню через Instance.new и читает внутренние модули игры
-- (require(ModuleScript): CombatController_5, Entities, Movement и т.д.).
-- В Matcha нет Instance.new и нет require у ModuleScript, поэтому:
--   меню — UI.AddTab, ESP/HUD — Drawing, цели — workspace.Entities и Players.
-- Перенесено: Aim, Trigger, AirStuck, Target ESP, Target HUD, Watermark, ArrayList, бинды.
if _G.__LUCID_LOADED then pcall(function() _G.__LUCID_CLEANUP() end) end
_G.__LUCID_LOADED = true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local localPlayer = Players.LocalPlayer

local function svc(name)
    local ok, s = pcall(function() return game:GetService(name) end)
    return ok and s or nil
end
local Stats = svc("Stats")
local VIM = svc("VirtualInputManager")

local function safe(fn, ...) local ok, r = pcall(fn, ...); return ok and r end
local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end
local ZERO = Vector3.new(0, 0, 0)
local function now() return tick() end
local function say(msg, dur)
    if type(notify) == "function" then pcall(notify, "LUCID", tostring(msg), dur or 5)
    else print("[LUCID] " .. tostring(msg)) end
end

-- ========== настройки ==========
local C = {
    aim_on = false, aim_range = 60, aim_smooth = 35, aim_fov = 180,
    trigger_on = false, trigger_range = 4.5, trigger_fov = 60, trigger_delay = 60,
    airstuck_on = false, air_range = 10,
    esp_on = false, esp_range = 150,
    targethud_on = true, watermark_on = true, arraylist_on = true,
}

local function num(key, def, lo, hi)
    local v = tonumber(C[key])
    if not v then v = def end
    if lo and v < lo then v = lo end
    if hi and v > hi then v = hi end
    return v
end

-- UI может быть таблицей или userdata; без UI скрипт работает на значениях по умолчанию.
local UI_OK = safe(function()
    return type(UI.AddTab) == "function" and type(UI.GetValue) == "function"
end) == true

local SETTABLE, SEEN = {}, {}
local function reg(id)
    if not SEEN[id] then SEEN[id] = true; table.insert(SETTABLE, id) end
    return id
end
local function pull()
    if not UI_OK then return end
    for i = 1, #SETTABLE do
        local id = SETTABLE[i]
        local ok, v = pcall(UI.GetValue, id)
        if ok and v ~= nil then C[id] = v end
    end
end

-- ========== Drawing-обёртки ==========
local function dnew(class)
    local ok, d = pcall(function() return Drawing.new(class) end)
    return ok and d or nil
end
local function dset(obj, props)
    if not obj then return end
    for k, v in pairs(props) do pcall(function() obj[k] = v end) end
end
local function dremove(obj)
    if obj then pcall(function() obj:Remove() end) end
end

local function w2vp(pos)
    local cam = workspace.CurrentCamera
    if cam then
        local ok, a, b, c = pcall(function() return cam:WorldToViewportPoint(pos) end)
        if ok and a ~= nil then
            local ax, ay = nil, nil
            pcall(function() ax, ay = a.X, a.Y end)
            if type(ax) == "number" and type(ay) == "number" then
                local on = true
                if type(b) == "boolean" then on = b elseif type(c) == "boolean" then on = c end
                return Vector2.new(ax, ay), on
            end
        end
    end
    -- В Matcha у камеры нет WorldToViewportPoint: берём глобальный WorldToScreen.
    if type(WorldToScreen) == "function" then
        local ok, sp, on = pcall(WorldToScreen, pos)
        if ok and sp ~= nil then
            local x, y, z = nil, nil, nil
            pcall(function() x, y, z = sp.X, sp.Y, sp.Z end)
            if type(x) ~= "number" or type(y) ~= "number" then
                pcall(function() x, y = sp[1], sp[2] end)
            end
            if type(x) == "number" and type(y) == "number" then
                local vis = true
                if type(on) == "boolean" then vis = on
                elseif type(z) == "number" then vis = z > 0 end
                return Vector2.new(x, y), vis
            end
        end
    end
    return nil, false
end

-- ========== мир, игроки, цели ==========
local function stripTags(str)
    if not str then return "" end
    local cleaned = tostring(str):gsub("<[^>]->", "")
    cleaned = cleaned:gsub("^%s+", ""):gsub("%s+$", "")
    return cleaned
end

local function getPartPosition(obj)
    if not obj then return nil end
    if obj:IsA("BasePart") then return obj.Position end
    if obj:IsA("Model") then
        if obj.PrimaryPart then return obj.PrimaryPart.Position end
        local part = obj:FindFirstChildWhichIsA("BasePart", true)
        if part then return part.Position end
    end
    return nil
end

local function findPlayerByName(cleanName)
    if cleanName == nil or cleanName == "" then return nil end
    local list = safe(function() return Players:GetPlayers() end) or {}
    for i = 1, #list do
        local plr = list[i]
        if plr.DisplayName == cleanName or plr.Name == cleanName then return plr end
    end
    return nil
end

local function entityName(entity)
    local nametag = entity:FindFirstChild("nametag")
    local template = nametag and nametag:FindFirstChild("NametagTemplate")
    local mainLabel = template and template:FindFirstChild("main")
    return stripTags(mainLabel and mainLabel.Text or "")
end

local function getMyHitbox()
    local char = localPlayer.Character
    if char then
        local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
        if hrp then return hrp, char:FindFirstChildOfClass("Humanoid") end
    end
    local entities = workspace:FindFirstChild("Entities")
    if entities then
        local cam = workspace.CurrentCamera
        local camPos = cam and cam.CFrame.Position or ZERO
        local closest, bestDist = nil, 8
        local list = safe(function() return entities:GetChildren() end) or {}
        for i = 1, #list do
            local ent = list[i]
            if ent.Name == "PlayerHitbox" then
                local part = ent:IsA("BasePart") and ent or ent:FindFirstChildWhichIsA("BasePart", true)
                if part then
                    local d = (part.Position - camPos).Magnitude
                    if d < bestDist then bestDist = d; closest = part end
                end
            end
        end
        if closest then return closest, nil end
    end
    return nil, nil
end

-- Цели: сущности игры (workspace.Entities -> PlayerHitbox с неймтегом) + персонажи игроков.
local function getEnemies()
    local list, seen = {}, {}
    local function push(name, part, head, hum)
        if not part or not part.Position then return end
        local key = tostring(name)
        if key == "" then key = tostring(part) end
        if seen[key] then return end
        seen[key] = true
        list[#list + 1] = {
            name = (key ~= "" and key or "Player"),
            part = part, head = head or part, humanoid = hum, position = part.Position,
        }
    end

    local entities = workspace:FindFirstChild("Entities")
    if entities then
        local kids = safe(function() return entities:GetChildren() end) or {}
        for i = 1, #kids do
            local ent = kids[i]
            if ent.Name == "PlayerHitbox" then
                local clean = entityName(ent)
                if clean ~= "" and clean ~= localPlayer.Name and clean ~= localPlayer.DisplayName and not seen[clean] then
                    local part = ent:IsA("BasePart") and ent or safe(function() return ent:FindFirstChildWhichIsA("BasePart", true) end)
                    local head = safe(function() return ent:FindFirstChild("Head", true) end) or safe(function() return ent:FindFirstChild("head", true) end)
                    local plr = findPlayerByName(clean)
                    local hum = nil
                    if plr and plr.Character then hum = safe(function() return plr.Character:FindFirstChildOfClass("Humanoid") end) end
                    if not hum then hum = safe(function() return ent:FindFirstChildWhichIsA("Humanoid", true) end) end
                    if part then
                        push(clean, part, head, hum)
                    end
                end
            end
        end
    end

    local plist = safe(function() return Players:GetPlayers() end) or {}
    for i = 1, #plist do
        local plr = plist[i]
        if plr ~= localPlayer then
            local ch = plr.Character
            if ch then
                local hum = safe(function() return ch:FindFirstChildOfClass("Humanoid") end)
                local hrp = safe(function() return ch:FindFirstChild("HumanoidRootPart") end) or ch.PrimaryPart or safe(function() return ch:FindFirstChildWhichIsA("BasePart", true) end)
                local head = safe(function() return ch:FindFirstChild("Head") end) or hrp
                if hrp and hum and (tonumber(hum.Health) or 0) > 0 then
                    local disp = tostring(plr.DisplayName or "")
                    if disp == "" then disp = tostring(plr.Name or "Player") end
                    local nm = tostring(plr.Name or "Player")
                    if not seen[disp] and not seen[nm] then
                        seen[disp] = true; seen[nm] = true
                        push(disp, hrp, head, hum)
                    end
                end
            end
        end
    end
    return list
end

local function enemyAimPos(e)
    local h = e.head
    if h and h ~= e.part and h.Position then return h.Position end
    local p = e.position
    return Vector3.new(p.X, p.Y + 2.5, p.Z)
end

-- Ближайшая цель в радиусе и в круге FOV (пиксели от центра экрана).
local function pickTarget(enemies, refPos, maxRange, maxFov)
    local cam = workspace.CurrentCamera
    if not cam or not refPos then return nil end
    local vp = cam.ViewportSize or Vector2.new(1920, 1080)
    local cx, cy = vp.X / 2, vp.Y / 2
    local best, bestDist = nil, math.huge
    for i = 1, #enemies do
        local e = enemies[i]
        local aim = enemyAimPos(e)
        local dist = (aim - refPos).Magnitude
        if dist > 0.1 and dist <= maxRange then
            local sp, on = w2vp(aim)
            if sp and on then
                local dx, dy = sp.X - cx, sp.Y - cy
                local pd = math.sqrt(dx * dx + dy * dy)
                if pd <= maxFov and dist < bestDist then best, bestDist = e, dist end
            end
        end
    end
    return best
end

-- ========== камера ==========
local CAM = { active = false, savedType = nil, savedSubject = nil }
local function setScriptable(want)
    local cam = workspace.CurrentCamera
    if not cam then CAM.active = false; return end
    if want then
        if not CAM.active then
            CAM.savedType = safe(function() return cam.CameraType end)
            CAM.savedSubject = safe(function() return cam.CameraSubject end)
            CAM.active = true
        end
        if cam.CameraType ~= Enum.CameraType.Scriptable then
            pcall(function() cam.CameraType = Enum.CameraType.Scriptable end)
        end
    elseif CAM.active then
        CAM.active = false
        local t, s = CAM.savedType or Enum.CameraType.Custom, CAM.savedSubject
        CAM.savedType, CAM.savedSubject = nil, nil
        pcall(function() cam.CameraType = t end)
        if s ~= nil then pcall(function() cam.CameraSubject = s end) end
    end
end

local function keyDown(code)
    if type(UserInputService.IsKeyDown) ~= "function" then return false end
    return safe(function() return UserInputService:IsKeyDown(code) end) == true
end

-- ========== удар (Trigger) ==========
local function clickAttack()
    if type(mouse1click) == "function" then pcall(mouse1click); return true end
    if type(mouse1press) == "function" and type(mouse1release) == "function" then
        pcall(mouse1press); pcall(mouse1release); return true
    end
    local mp = safe(function() return UserInputService:GetMouseLocation() end) or Vector2.new(0, 0)
    if VIM and type(VIM.SendMouseButtonEvent) == "function" then
        local ok = pcall(function()
            VIM:SendMouseButtonEvent(mp.X, mp.Y, 0, true, game, 0)
            VIM:SendMouseButtonEvent(mp.X, mp.Y, 0, false, game, 0)
        end)
        if ok then return true end
    end
    return false
end

-- ========== ESP (Drawing) ==========
local ACCENT = Color3.fromRGB(232, 232, 232)
local MUTED = Color3.fromRGB(151, 151, 154)
local BG = Color3.fromRGB(15, 15, 16)
local BAR_BG = Color3.fromRGB(38, 38, 48)

local espPool = {}
local function espSlot(i)
    local slot = espPool[i]
    if not slot then
        slot = { box = dnew("Square"), name = dnew("Text"), dist = dnew("Text"), hpBg = dnew("Square"), hpFill = dnew("Square") }
        if not slot.box then return nil end
        dset(slot.box, { Thickness = 1.5, Color = ACCENT, Filled = false, Transparency = 1, Visible = false })
        dset(slot.name, { Size = 13, Outline = true, Color = ACCENT, Center = true, Visible = false })
        dset(slot.dist, { Size = 12, Outline = false, Color = MUTED, Center = true, Visible = false })
        dset(slot.hpBg, { Filled = true, Color = BAR_BG, Visible = false })
        dset(slot.hpFill, { Filled = true, Color = ACCENT, Visible = false })
        espPool[i] = slot
    end
    return slot
end

local function setESPSlotVisible(slot, visible)
    dset(slot.box, { Visible = visible }); dset(slot.name, { Visible = visible }); dset(slot.dist, { Visible = visible })
    dset(slot.hpBg, { Visible = visible }); dset(slot.hpFill, { Visible = visible })
end

local function clearESP()
    for i = 1, #espPool do setESPSlotVisible(espPool[i], false) end
end

local function destroyESP()
    for i = 1, #espPool do
        local slot = espPool[i]
        dremove(slot.box); dremove(slot.name); dremove(slot.dist); dremove(slot.hpBg); dremove(slot.hpFill)
    end
    espPool = {}
end

local function updateESP(enemies, refPos)
    if C.esp_on ~= true then clearESP(); return end
    local maxRange = num("esp_range", 150, 10, 1000)
    local n = 0
    for i = 1, #enemies do
        local e = enemies[i]
        local dist = (e.position - refPos).Magnitude
        if dist <= maxRange then
            local sp, on = w2vp(e.position)
            if sp and on then
                local topP = w2vp(e.position + Vector3.new(0, 3, 0))
                local botP = w2vp(e.position - Vector3.new(0, 3, 0))
                local topY = (topP and topP.Y) or (sp.Y - 20)
                local botY = (botP and botP.Y) or (sp.Y + 20)
                local height = math.max(12, math.abs(botY - topY))
                local width = height * 0.6
                local x, y = sp.X - width / 2, math.min(topY, botY)
                n = n + 1
                local slot = espSlot(n)
                if not slot then break end
                local hum = e.humanoid
                local maxHp = 100
                local hp = 100
                if hum then
                    maxHp = math.max(1, tonumber(safe(function() return hum.MaxHealth end)) or 100)
                    hp = clamp(tonumber(safe(function() return hum.Health end)) or 0, 0, maxHp)
                end
                local ratio = clamp(hp / maxHp, 0, 1)
                dset(slot.box, { Position = Vector2.new(x, y), Size = Vector2.new(width, height), Visible = true })
                dset(slot.name, { Text = tostring(e.name), Position = Vector2.new(x + width / 2, y - 17), Visible = true })
                dset(slot.dist, { Text = string.format("%.0fm", dist), Position = Vector2.new(x + width / 2, y + height + 3), Visible = true })
                dset(slot.hpBg, { Position = Vector2.new(x - 6, y), Size = Vector2.new(3, height), Visible = true })
                dset(slot.hpFill, { Position = Vector2.new(x - 6, y + height * (1 - ratio)), Size = Vector2.new(3, height * ratio), Visible = true })
            end
        end
    end
    for i = n + 1, #espPool do setESPSlotVisible(espPool[i], false) end
end

-- ========== HUD (Drawing): Watermark / ArrayList / TargetHUD ==========
local WM = { bg = dnew("Square"), bar = dnew("Square"), txt = dnew("Text") }
dset(WM.bg, { Filled = true, Color = BG, Transparency = 0.15 })
dset(WM.bar, { Filled = true, Color = ACCENT })
dset(WM.txt, { Center = true, Outline = false, Color = Color3.fromRGB(243, 243, 243), Size = 13 })
local fpsAvg = 60

local function readPing()
    if type(GetPingValue) == "function" then
        local p = safe(GetPingValue)
        if type(p) == "number" then return math.floor(p + 0.5) end
    end
    local p = 0
    if Stats then
        pcall(function() p = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5) end)
    end
    return p
end

local function updateWatermark()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
    if C.watermark_on ~= true then
        dset(WM.bg, { Visible = false }); dset(WM.bar, { Visible = false }); dset(WM.txt, { Visible = false })
        return
    end
    local w, h, y = 210, 28, 12
    local x = vp.X / 2 - w / 2
    dset(WM.bg, { Position = Vector2.new(x, y), Size = Vector2.new(w, h), Visible = true })
    dset(WM.bar, { Position = Vector2.new(x, y), Size = Vector2.new(w, 2), Visible = true })
    dset(WM.txt, {
        Text = string.format("LUCID | %d FPS / %d ms", math.floor(fpsAvg + 0.5), readPing()),
        Position = Vector2.new(vp.X / 2, y + 6), Visible = true,
    })
end

local MODULE_LIST = {
    { "aim_on", "Aim" }, { "trigger_on", "Trigger" }, { "airstuck_on", "AirStuck" },
    { "esp_on", "ESP" }, { "targethud_on", "TargetHUD" },
}

local AL = { items = {} }
local function updateArrayList()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
    local list = {}
    if C.arraylist_on == true then
        for i = 1, #MODULE_LIST do
            local m = MODULE_LIST[i]
            if C[m[1]] == true then list[#list + 1] = m[2] end
        end
        table.sort(list, function(a, b) return #a > #b end)
    end
    local right, top = vp.X - 10, 12
    for i = 1, math.max(#list, #AL.items) do
        local item = AL.items[i]
        if not item and i <= #list then
            item = { bg = dnew("Square"), bar = dnew("Square"), txt = dnew("Text") }
            dset(item.txt, { Outline = true, Color = Color3.fromRGB(243, 243, 243), Size = 13 })
            dset(item.bg, { Filled = true, Color = BG, Transparency = 0.2 })
            dset(item.bar, { Filled = true, Color = ACCENT })
            AL.items[i] = item
        end
        if item then
            if i <= #list then
                local name = list[i]
                local y = top + (i - 1) * 20
                local w = math.max(64, 24 + #name * 7)
                dset(item.txt, { Text = name, Position = Vector2.new(right - w + 6, y + 2), Visible = true })
                dset(item.bg, { Position = Vector2.new(right - w, y), Size = Vector2.new(w, 18), Visible = true })
                dset(item.bar, { Position = Vector2.new(right - 3, y), Size = Vector2.new(3, 18), Visible = true })
            else
                dset(item.txt, { Visible = false }); dset(item.bg, { Visible = false }); dset(item.bar, { Visible = false })
            end
        end
    end
end

local TH = { bg = dnew("Square"), accent = dnew("Square"), name = dnew("Text"), hp = dnew("Text"), barBg = dnew("Square"), barFill = dnew("Square") }
dset(TH.bg, { Filled = true, Color = BG, Transparency = 0.12 })
dset(TH.accent, { Filled = true, Color = ACCENT })
dset(TH.name, { Outline = true, Color = Color3.fromRGB(243, 243, 243), Size = 14 })
dset(TH.hp, { Outline = true, Color = MUTED, Size = 12 })
dset(TH.barBg, { Filled = true, Color = BAR_BG })
dset(TH.barFill, { Filled = true, Color = ACCENT })

local function hideTargetHUD()
    dset(TH.bg, { Visible = false }); dset(TH.accent, { Visible = false }); dset(TH.name, { Visible = false })
    dset(TH.hp, { Visible = false }); dset(TH.barBg, { Visible = false }); dset(TH.barFill, { Visible = false })
end

local function updateTargetHUD(target, refPos)
    if C.targethud_on ~= true or not target then hideTargetHUD(); return end
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
    local w, h = 220, 64
    local x, y = vp.X / 2 - w / 2, vp.Y * 0.7
    local hum = target.humanoid
    local maxHp = 100
    local hp = 100
    if hum then
        maxHp = math.max(1, tonumber(safe(function() return hum.MaxHealth end)) or 100)
        hp = clamp(tonumber(safe(function() return hum.Health end)) or 0, 0, maxHp)
    end
    local ratio = clamp(hp / maxHp, 0, 1)
    local dist = (target.position - refPos).Magnitude
    dset(TH.bg, { Position = Vector2.new(x, y), Size = Vector2.new(w, h), Visible = true })
    dset(TH.accent, { Position = Vector2.new(x, y), Size = Vector2.new(3, h), Visible = true })
    dset(TH.name, { Text = tostring(target.name) .. string.format("  |  %.0fm", dist), Position = Vector2.new(x + 12, y + 8), Visible = true })
    dset(TH.hp, {
        Text = string.format("HP: %d / %d", math.floor(hp + 0.5), math.floor(maxHp + 0.5)),
        Position = Vector2.new(x + 12, y + 30), Visible = true,
    })
    dset(TH.barBg, { Position = Vector2.new(x + 12, y + 50), Size = Vector2.new(w - 24, 6), Visible = true })
    dset(TH.barFill, { Position = Vector2.new(x + 12, y + 50), Size = Vector2.new((w - 24) * ratio, 6), Visible = true })
end

-- ========== меню (Matcha UI) + бинды ==========
local Conns = {}
local function Bind(sig, fn)
    if not sig then return end
    local ok, c = pcall(function() return sig:Connect(fn) end)
    if ok and c then table.insert(Conns, c) end
    return c
end

local Keybinds = {}
local BindState = {}
local function addBind(sec, targetId, label)
    local kbId = targetId .. "_kb"
    -- key = 0 (unbound), а не nil: nil Matcha может не принять, и бинд не создастся.
    local ok, kb = pcall(function() return sec:Keybind(kbId, 0, "toggle") end)
    if ok and kb ~= nil then
        Keybinds[#Keybinds + 1] = kb
        pcall(function() kb:AddToHotkey(label, targetId) end)
        BindState[#BindState + 1] = { id = targetId, kbId = kbId, w = kb, prevW = nil, prevP = nil, tprev = nil, vk = 0 }
    end
end

-- Бинд — отдельный виджет: AddToHotkey только показывает его в списке и сам тоггл не меняет.
-- Клавишу читаем ещё и напрямую (iskeypressed), чтобы бинд работал и в движении.
local VK_NAMES = {
    [0x01] = "MouseButton1", [0x02] = "MouseButton2", [0x04] = "MouseButton3", [0x05] = "MouseButton4", [0x06] = "MouseButton5",
    [0x09] = "Tab", [0x0D] = "Return", [0x10] = "LeftShift", [0x11] = "LeftControl", [0x12] = "LeftAlt", [0x1B] = "Escape",
    [0x20] = "Space", [0x25] = "Left", [0x26] = "Up", [0x27] = "Right", [0x28] = "Down",
}
local VK_DIGITS = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }

local function bindKeyDown(kc)
    if kc == nil or kc == 0 then return false end
    local vk = nil
    if type(kc) == "number" then vk = kc else vk = safe(function() return kc.Value end) end
    if type(vk) == "number" and vk > 0 and type(iskeypressed) == "function" then
        local ok, down = pcall(iskeypressed, vk)
        if ok and type(down) == "boolean" then return down end
    end
    local code = nil
    if type(kc) == "number" then
        local name = VK_NAMES[kc]
        if not name and kc >= 0x41 and kc <= 0x5A then name = string.char(kc) end
        if not name and kc >= 0x30 and kc <= 0x39 then name = VK_DIGITS[kc - 0x30 + 1] end
        if not name and kc >= 0x70 and kc <= 0x7B then name = "F" .. tostring(kc - 0x70 + 1) end
        code = name and safe(function() return Enum.KeyCode[name] end) or nil
        if code == nil then code = safe(function() return Enum.KeyCode:FromValue(kc) end) end
    else
        local n = safe(function() return kc.Name end)
        if n ~= nil then
            code = kc
            if safe(function() return code.Name end) == nil then code = safe(function() return Enum.KeyCode[n] end) end
        end
    end
    if code == nil then return false end
    if keyDown(code) then return true end
    local n = safe(function() return code.Name end)
    if type(n) == "string" and n:sub(1, 11) == "MouseButton" then
        return safe(function() return UserInputService:IsMouseButtonPressed(Enum.UserInputType[n]) end) == true
    end
    return false
end

local function readBind(rec)
    local ok, v = pcall(UI.GetValue, rec.kbId)
    if ok and type(v) == "boolean" then return v end
    local en = safe(function() return rec.w:IsEnabled() end)
    if type(en) == "boolean" then return en end
    local vv = safe(function() return rec.w.value end)
    return vv == true
end

local function readKeyPress(rec)
    local ok, kc = pcall(function() return rec.w:GetKey() end)
    if not ok then kc = rec.vk end
    rec.vk = kc
    return bindKeyDown(kc)
end

local function pullBinds()
    if not UI_OK then return end
    for i = 1, #BindState do
        local rec = BindState[i]
        local wActive = readBind(rec)
        local pActive = readKeyPress(rec)
        local target = safe(function() return UI.GetValue(rec.id) end) == true
        if rec.prevW == nil then
            rec.prevW, rec.prevP, rec.tprev = wActive, pActive, target
        else
            local press = (wActive and not rec.prevW) or (pActive and not rec.prevP)
            if press and target == rec.tprev then
                if type(UI.SetValue) == "function" then
                    if pcall(UI.SetValue, rec.id, not target) then
                        target = not target
                        C[rec.id] = target
                    end
                end
            end
            rec.prevW, rec.prevP, rec.tprev = wActive, pActive, target
        end
    end
end

local function toggle(sec, id, label, def)
    sec:Toggle(reg(id), label, def)
    addBind(sec, id, label)
end

local bootErr = nil

local function buildMenu(tab)
    local a = tab:Section("LUCID — AIM", "Left")
    toggle(a, "aim_on", "Aim", false)
    a:SliderInt(reg("aim_range"), "Aim Range (studs)", 5, 500, 60)
    a:SliderInt(reg("aim_smooth"), "Aim Smooth %", 1, 100, 35)
    a:SliderInt(reg("aim_fov"), "Aim FOV (px от центра)", 10, 1000, 180)
    a:Text("Aim ведёт камеру (Scriptable) к ближайшей цели в FOV. Цели: workspace.Entities/PlayerHitbox и персонажи игроков.")

    local t = tab:Section("LUCID — TRIGGER", "Left")
    toggle(t, "trigger_on", "Trigger", false)
    t:SliderFloat(reg("trigger_range"), "Trigger Range", 1, 20, 4.5, "%.1f")
    t:SliderInt(reg("trigger_fov"), "Trigger FOV (px)", 5, 500, 60)
    t:SliderInt(reg("trigger_delay"), "Trigger Delay ms", 0, 1000, 60)
    t:Text("Trigger жмёт ЛКМ, когда цель в радиусе и у прицела.")

    local u = tab:Section("LUCID — UTILS", "Right")
    toggle(u, "airstuck_on", "AirStuck (в прыжке у цели)", false)
    u:SliderInt(reg("air_range"), "AirStuck Range", 2, 50, 10)
    u:Text("AirStuck держит позицию в воздухе до 3 с, пока цель рядом. Нужно прыгнуть (вертикальная скорость не 0).")

    local h = tab:Section("LUCID — HUD", "Right")
    toggle(h, "esp_on", "ESP", false)
    h:SliderInt(reg("esp_range"), "ESP Range", 10, 1000, 150)
    toggle(h, "targethud_on", "TargetHUD", true)
    toggle(h, "watermark_on", "Watermark (FPS / Ping)", true)
    toggle(h, "arraylist_on", "ArrayList", true)
    h:Button("Выгрузить", function() pcall(function() _G.__LUCID_CLEANUP() end) end)
end

if UI_OK then
    pcall(function() UI.RemoveTab("LUCID") end)
    local ok, err = pcall(function()
        UI.AddTab("LUCID", function(tab)
            local okMenu, eMenu = pcall(buildMenu, tab)
            if not okMenu then bootErr = "Меню упало: " .. tostring(eMenu) end
        end)
    end)
    if not ok then bootErr = "Вкладка не создана: " .. tostring(err) end
else
    bootErr = "Нет UI.AddTab/UI.GetValue — меню не создано (это не Matcha?)"
end
if bootErr then say(bootErr, 8) end

-- ========== главный цикл ==========
local LOOP_NAME = "LucidMatchaMain"
local loopBound = false
local lastTrigger = 0
local AIR = { anchor = nil, untilTime = 0, cframe = nil }
local function releaseAir()
    AIR.anchor, AIR.untilTime, AIR.cframe = nil, 0, nil
end

local function mainTick(dt)
    dt = tonumber(dt) or 0.016
    if dt > 0.001 and dt < 1 then fpsAvg = fpsAvg * 0.9 + (1 / dt) * 0.1 end
    pcall(pull)
    pcall(pullBinds)

    local cam = workspace.CurrentCamera
    local okEn, enemies = pcall(getEnemies)
    if not okEn then enemies = {} end
    local okMe, mePart, meHum = pcall(getMyHitbox)
    local myPart, myHum = (okMe and mePart) or nil, (okMe and meHum) or nil
    local refPos = myPart and myPart.Position or (cam and cam.CFrame.Position) or ZERO

    local aimTarget = nil
    if C.aim_on == true then
        aimTarget = pickTarget(enemies, refPos, num("aim_range", 60, 5, 500), num("aim_fov", 180, 10, 1000))
    end
    local trigTarget = nil
    if C.trigger_on == true then
        trigTarget = pickTarget(enemies, refPos, num("trigger_range", 4.5, 1, 20), num("trigger_fov", 60, 5, 500))
    end

    -- AIM: Scriptable-камера смотрит на цель, плавно (aim_smooth)
    local wantAimCam = C.aim_on == true and aimTarget ~= nil
    setScriptable(wantAimCam)
    if wantAimCam and cam then
        local aimPos = enemyAimPos(aimTarget)
        local ch = localPlayer.Character
        local head = ch and safe(function() return ch:FindFirstChild("Head") end)
        local camPos = (head and head.Position) or (myPart and Vector3.new(myPart.Position.X, myPart.Position.Y + 1.5, myPart.Position.Z)) or cam.CFrame.Position
        local goal = safe(function() return CFrame.lookAt(camPos, aimPos) end)
        if goal then
            local smooth = num("aim_smooth", 35, 1, 100)
            local alpha = clamp((smooth / 100) * dt * 25, 0.02, 1)
            pcall(function() cam.CFrame = cam.CFrame:Lerp(goal, alpha) end)
        end
    end

    -- AIRSTUCK: держит позицию в воздухе, пока цель рядом (до 3 с)
    if C.airstuck_on == true then
        local grounded = true
        if myHum then
            local fm = safe(function() return myHum.FloorMaterial end)
            grounded = fm ~= Enum.Material.Air
        end
        local near = false
        local airRange = num("air_range", 10, 2, 50)
        for i = 1, #enemies do
            if (enemies[i].position - refPos).Magnitude <= airRange then near = true; break end
        end
        local root = myPart
        if AIR.anchor then
            if root and not grounded and near and now() < AIR.untilTime then
                pcall(function() root.AssemblyLinearVelocity = ZERO; root.Velocity = ZERO end)
                if (root.Position - AIR.anchor).Magnitude > 0.5 then pcall(function() root.CFrame = AIR.cframe end) end
            else
                releaseAir()
            end
        elseif root and not grounded and near then
            local vel = safe(function() return root.AssemblyLinearVelocity end) or ZERO
            if math.abs(vel.Y) > 0.003 then
                AIR.anchor = root.Position
                AIR.cframe = root.CFrame
                AIR.untilTime = now() + 3
                pcall(function() root.AssemblyLinearVelocity = ZERO; root.Velocity = ZERO end)
            end
        end
    elseif AIR.anchor then
        releaseAir()
    end

    -- TRIGGER: ЛКМ по цели у прицела с задержкой
    if C.trigger_on == true and trigTarget ~= nil then
        local delay = num("trigger_delay", 60, 0, 1000) / 1000
        local t = now()
        if t - lastTrigger >= delay then
            local pos = enemyAimPos(trigTarget)
            if (pos - refPos).Magnitude <= num("trigger_range", 4.5, 1, 20) then
                lastTrigger = t
                clickAttack()
            end
        end
    end

    -- Визуал
    pcall(updateESP, enemies, refPos)
    local hudTarget = aimTarget or trigTarget
    if not hudTarget and C.targethud_on == true then
        hudTarget = pickTarget(enemies, refPos, 100, 1e9)
    end
    pcall(updateTargetHUD, hudTarget, refPos)
    pcall(updateWatermark)
    pcall(updateArrayList)
end

local prio = safe(function() return Enum.RenderPriority.Character.Value + 1 end) or 301
loopBound = pcall(function() RunService:BindToRenderStep(LOOP_NAME, prio, mainTick) end)
if not loopBound then Bind(RunService.RenderStepped, mainTick) end

-- ========== выгрузка ==========
_G.__LUCID_CLEANUP = function()
    _G.__LUCID_LOADED = nil
    if loopBound then pcall(function() RunService:UnbindFromRenderStep(LOOP_NAME) end); loopBound = false end
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    Conns = {}
    for i = 1, #Keybinds do pcall(function() Keybinds[i]:RemoveFromHotkey() end) end
    Keybinds = {}
    BindState = {}
    releaseAir()
    setScriptable(false)

    destroyESP()
    for i = 1, #AL.items do
        dremove(AL.items[i].bg); dremove(AL.items[i].bar); dremove(AL.items[i].txt)
    end
    AL.items = {}
    dremove(WM.bg); dremove(WM.bar); dremove(WM.txt)
    dremove(TH.bg); dremove(TH.accent); dremove(TH.name); dremove(TH.hp); dremove(TH.barBg); dremove(TH.barFill)

    pcall(function() UI.RemoveTab("LUCID") end)
end

if not bootErr then say("LUCID загружен (Matcha): Aim, Trigger, AirStuck, ESP, HUD.", 5) end
