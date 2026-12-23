-- Lethe -> Matcha LuaVM. Без Instance.new: меню на UI.AddTab, HUD/ESP/частицы на Drawing.
if _G.__LETHE_LOADED then pcall(function() _G.__LETHE_CLEANUP() end) end
_G.__LETHE_LOADED = true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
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
local function atan2(y, x)
    if math.atan2 then return math.atan2(y, x) end
    return math.atan(y, x)
end
local ZERO = Vector3.new(0, 0, 0)

local function now() return tick() end

local function say(msg, dur)
    if type(notify) == "function" then pcall(notify, "Lethe", tostring(msg), dur or 5)
    else print("[Lethe] " .. tostring(msg)) end
end

-- mousemoverel есть не во всех экзекьюторах; ищем в getgenv() и в _G.
local function execFn(name)
    local f = safe(function() return getgenv()[name] end)
    if type(f) ~= "function" then f = safe(function() return _G[name] end) end
    if type(f) == "function" then return f end
    return nil
end
local mouseRel = execFn("mousemoverel")

-- ========== настройки ==========
local C = {
    speed_on = false, speed_value = 32,
    noslow_on = false,
    velocity_on = false,
    fly_on = false,
    camview_on = false, cam_dist = 9,
    strafe_on = false, strafe_radius = 3,
    freecam_on = false,
    esp_on = false, esp_range = 150,
    fog_on = false, fog_dist = 350,
    particles_on = false, particle_count = 120,
    hitpart_on = false,
    tracers_on = false,
    aura_on = false, aura_range = 35, aura_hit_range = 6, aura_delay = 600, aura_sens = 150, aura_mouse = true,
    watermark_on = true, arraylist_on = true, targethud_on = true,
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
-- Без Drawing.new (или если он падает) dnew вернёт nil, dset/dremove молча пропустят.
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

-- ========== мир и игроки ==========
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

local function getAllEnemies()
    local enemies = {}
    local entities = workspace:FindFirstChild("Entities")
    if not entities then return enemies end
    local list = safe(function() return entities:GetChildren() end) or {}
    for i = 1, #list do
        local entity = list[i]
        if entity.Name == "PlayerHitbox" then
            local pos = getPartPosition(entity)
            if pos then
                local cleanName = entityName(entity)
                if cleanName ~= localPlayer.Name and cleanName ~= localPlayer.DisplayName then
                    enemies[#enemies + 1] = {
                        entity = entity,
                        name = cleanName ~= "" and cleanName or "Player",
                        position = pos,
                    }
                end
            end
        end
    end
    return enemies
end

local function getEntityHumanoid(entity)
    local player = findPlayerByName(entityName(entity))
    local character = player and player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid then return humanoid end
    return entity:FindFirstChildWhichIsA("Humanoid", true)
end

local function getLiveEnemyPos(enemy)
    if enemy and enemy.entity and enemy.entity.Parent then
        local livePos = getPartPosition(enemy.entity)
        if livePos then enemy.position = livePos; return livePos end
    end
    return enemy and enemy.position or nil
end

local function applyHorizontalVelocity(part, hum, vx, vz)
    if not part then return end
    local curVel = part.AssemblyLinearVelocity or ZERO
    local newVel = Vector3.new(vx, curVel.Y or 0, vz)
    pcall(function() part.AssemblyLinearVelocity = newVel; part.Velocity = newVel end)
    if hum and type(hum.Move) == "function" then
        pcall(function() hum:Move(Vector3.new(vx, 0, vz), false) end)
    end
end

-- ========== камера ==========
local CAM = { active = false, savedType = nil, savedSubject = nil }
local function setScriptable(want)
    local cam = workspace.CurrentCamera
    if not cam then CAM.active = false; return end
    if want then
        if not CAM.active then
            CAM.savedType = cam.CameraType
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

local savedMinZoom, savedMaxZoom = nil, nil
local FC = { pos = Vector3.new(0, 0, 0), yaw = 0, pitch = 0, rotating = false, speed = 50 }

local function enterFreeCam()
    local cam = workspace.CurrentCamera
    if not cam then return end
    FC.pos = cam.CFrame.Position
    local look = cam.CFrame.LookVector
    FC.yaw = atan2(-look.X, -look.Z)
    FC.pitch = math.asin(clamp(look.Y, -1, 1))
    FC.rotating = false
end

local function leaveFreeCam()
    FC.rotating = false
    pcall(function() UserInputService.MouseBehavior = Enum.MouseBehavior.Default end)
end

local function keyDown(code)
    if type(UserInputService.IsKeyDown) ~= "function" then return false end
    return safe(function() return UserInputService:IsKeyDown(code) end) == true
end

-- ========== туман ==========
local origFogStart = safe(function() return Lighting.FogStart end)
local origFogEnd = safe(function() return Lighting.FogEnd end)
local origFogColor = safe(function() return Lighting.FogColor end)

local function restoreFog()
    pcall(function() Lighting.FogStart = origFogStart or 0 end)
    pcall(function() Lighting.FogEnd = origFogEnd or 1000 end)
    if origFogColor ~= nil then pcall(function() Lighting.FogColor = origFogColor end) end
end

local function applyCustomFog()
    if C.fog_on == true then
        local d = num("fog_dist", 350, 50, 2000)
        pcall(function()
            Lighting.FogStart = math.max(0, d * 0.35)
            Lighting.FogEnd = d
            Lighting.FogColor = Color3.fromRGB(28, 28, 38)
        end)
    else
        restoreFog()
    end
end

-- ========== ESP / трассеры / частицы ==========
-- Пулы слотов: в Matcha обёртки инстансов нестабильны (не годятся как ключи таблиц),
-- поэтому ESP/трассеры привязаны к номеру слота, а не к объекту врага.
local espPool, tracerPool = {}, {}

local ESP_ACCENT = Color3.fromRGB(232, 232, 232)
local ESP_MUTED = Color3.fromRGB(151, 151, 154)
local ESP_BAR_BG = Color3.fromRGB(38, 38, 48)

-- ESP как в LUCID: бокс, имя, дистанция, HP-бар (5 Drawing-объектов на слот).
local function espSlot(i)
    local slot = espPool[i]
    if not slot then
        slot = { box = dnew("Square"), name = dnew("Text"), dist = dnew("Text"), hpBg = dnew("Square"), hpFill = dnew("Square") }
        if not slot.box then return nil end
        dset(slot.box, { Thickness = 1.5, Color = ESP_ACCENT, Filled = false, Transparency = 1, Visible = false })
        dset(slot.name, { Size = 13, Outline = true, Color = ESP_ACCENT, Center = true, Visible = false })
        dset(slot.dist, { Size = 12, Outline = false, Color = ESP_MUTED, Center = true, Visible = false })
        dset(slot.hpBg, { Filled = true, Color = ESP_BAR_BG, Visible = false })
        dset(slot.hpFill, { Filled = true, Color = ESP_ACCENT, Visible = false })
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

local function updateESP(enemies, myPart)
    if C.esp_on ~= true then clearESP(); return end
    local maxRange = num("esp_range", 150, 10, 1000)
    local cam = workspace.CurrentCamera
    local refPos = (myPart and myPart.Position) or (cam and cam.CFrame.Position)
    if not refPos then clearESP(); return end
    local n = 0
    for i = 1, #enemies do
        local e = enemies[i]
        local pos = getLiveEnemyPos(e) or e.position
        if pos then
            local dist = (pos - refPos).Magnitude
            if dist <= maxRange then
                local sp, on = w2vp(pos)
                if sp and on then
                    local topP = w2vp(pos + Vector3.new(0, 3, 0))
                    local botP = w2vp(pos - Vector3.new(0, 3, 0))
                    local topY = (topP and topP.Y) or (sp.Y - 20)
                    local botY = (botP and botP.Y) or (sp.Y + 20)
                    local height = math.max(12, math.abs(botY - topY))
                    local width = height * 0.6
                    local x, y = sp.X - width / 2, math.min(topY, botY)
                    n = n + 1
                    local slot = espSlot(n)
                    if not slot then break end
                    local hum = e.humanoid
                    if not hum and e.entity then hum = safe(function() return getEntityHumanoid(e.entity) end) end
                    local maxHp, hp = 100, 100
                    if hum then
                        maxHp = math.max(1, tonumber(safe(function() return hum.MaxHealth end)) or 100)
                        hp = clamp(tonumber(safe(function() return hum.Health end)) or 0, 0, maxHp)
                    end
                    local ratio = clamp(hp / maxHp, 0, 1)
                    dset(slot.box, { Position = Vector2.new(x, y), Size = Vector2.new(width, height), Visible = true })
                    dset(slot.name, { Text = tostring(e.name or "Player"), Position = Vector2.new(x + width / 2, y - 17), Visible = true })
                    dset(slot.dist, { Text = string.format("%.0fm", dist), Position = Vector2.new(x + width / 2, y + height + 3), Visible = true })
                    dset(slot.hpBg, { Position = Vector2.new(x - 6, y), Size = Vector2.new(3, height), Visible = true })
                    dset(slot.hpFill, { Position = Vector2.new(x - 6, y + height * (1 - ratio)), Size = Vector2.new(3, height * ratio), Visible = true })
                end
            end
        end
    end
    for i = n + 1, #espPool do setESPSlotVisible(espPool[i], false) end
end

local function tracerSlot(i)
    local line = tracerPool[i]
    if not line then
        line = dnew("Line")
        if not line then return nil end
        dset(line, { Thickness = 1.5, Color = Color3.fromRGB(70, 110, 220), Transparency = 1, Visible = false })
        tracerPool[i] = line
    end
    return line
end

local function clearTracers()
    for i = 1, #tracerPool do dset(tracerPool[i], { Visible = false }) end
end

local function destroyTracers()
    for i = 1, #tracerPool do dremove(tracerPool[i]) end
    tracerPool = {}
end

local function updateTracers(enemies)
    if C.tracers_on ~= true then clearTracers(); return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize or Vector2.new(1920, 1080)
    local origin = Vector2.new(vp.X / 2, vp.Y)
    local n = 0
    for i = 1, #enemies do
        local screenPos, onScreen = w2vp(enemies[i].position)
        if onScreen and screenPos then
            n = n + 1
            local line = tracerSlot(n)
            if not line then break end
            dset(line, { From = origin, To = Vector2.new(screenPos.X, screenPos.Y), Visible = true })
        end
    end
    for i = n + 1, #tracerPool do dset(tracerPool[i], { Visible = false }) end
end

-- WorldParticles: в Matcha нет Instance.new, поэтому это экранные точки вокруг центра
local WP = { nodes = {} }
local function clearParticles()
    for i = 1, #WP.nodes do dremove(WP.nodes[i].d) end
    WP.nodes = {}
end

local function buildParticles()
    clearParticles()
    if C.particles_on ~= true then return end
    local count = num("particle_count", 120, 20, 250)
    for i = 1, count do
        local d = dnew("Circle") or dnew("Square")
        if not d then break end
        dset(d, { Filled = true, Color = Color3.fromRGB(115, 155, 255), Transparency = 0.35, Radius = 2 })
        WP.nodes[#WP.nodes + 1] = {
            d = d,
            x = math.random(-320, 320),
            y = math.random(-180, 180),
            phase = math.random() * math.pi * 2,
            speed = 0.8 + math.random() * 1.2,
        }
    end
end

local function updateParticles(dt)
    if C.particles_on ~= true then return end
    if #WP.nodes ~= num("particle_count", 120, 20, 250) then buildParticles(); return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize or Vector2.new(1920, 1080)
    local cx, cy = vp.X / 2, vp.Y / 2
    local t = now()
    for i = 1, #WP.nodes do
        local n = WP.nodes[i]
        n.phase = n.phase + dt * n.speed
        n.x = n.x + math.cos(n.phase * 0.7) * 14 * dt
        n.y = n.y + (math.sin(n.phase) * 12 - 6) * dt
        if n.y < -200 then n.y = 190 elseif n.y > 220 then n.y = -190 end
        if n.x < -340 then n.x = 330 elseif n.x > 340 then n.x = -330 end
        dset(n.d, { Position = Vector2.new(cx + n.x, cy + n.y + math.sin(t + n.phase) * 2), Visible = true })
    end
end

local previousHealth = {}
local hitBursts = {}

local function clearBursts()
    for i = 1, #hitBursts do dremove(hitBursts[i].d) end
    hitBursts = {}
end

local function emitHitParticle(entity)
    local part = entity:IsA("BasePart") and entity or entity:FindFirstChildWhichIsA("BasePart", true)
    if not part then return end
    local sp, on = w2vp(part.Position)
    if not sp or not on then return end
    for i = 1, 8 do
        local d = dnew("Circle") or dnew("Square")
        if not d then break end
        local ang = math.random() * math.pi * 2
        dset(d, { Filled = true, Color = Color3.fromRGB(125, 160, 255), Transparency = 0.1, Radius = 2, Visible = true })
        hitBursts[#hitBursts + 1] = {
            d = d, x = sp.X, y = sp.Y,
            vx = math.cos(ang) * (40 + math.random() * 60),
            vy = math.sin(ang) * (40 + math.random() * 60),
            life = 0.45,
        }
    end
end

local function updateHitParticles(enemies)
    if C.hitpart_on ~= true then
        if next(previousHealth) ~= nil then previousHealth = {} end
        return
    end
    local seen = {}
    for i = 1, #enemies do
        local enemy = enemies[i]
        local humanoid = getEntityHumanoid(enemy.entity)
        if humanoid and (tonumber(humanoid.Health) or 0) > 0 then
            local key = enemy.name
            seen[key] = true
            local oldHealth = previousHealth[key]
            if oldHealth and humanoid.Health < oldHealth - 0.01 then
                emitHitParticle(enemy.entity)
            end
            previousHealth[key] = humanoid.Health
        end
    end
    for key in pairs(previousHealth) do
        if not seen[key] then previousHealth[key] = nil end
    end
end

local function updateHitBursts(dt)
    for i = #hitBursts, 1, -1 do
        local b = hitBursts[i]
        b.life = b.life - dt
        if b.life <= 0 then
            dremove(b.d)
            table.remove(hitBursts, i)
        else
            b.x = b.x + b.vx * dt
            b.y = b.y + b.vy * dt
            dset(b.d, { Position = Vector2.new(b.x, b.y), Transparency = clamp(b.life / 0.45, 0, 1), Visible = true })
        end
    end
end

-- ========== Aura ==========
local auraTarget, lastAuraHit = nil, 0
local savedAutoRotate = nil
local strafeAngle = 0

local function clearAura()
    auraTarget = nil
    local ch = localPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum and savedAutoRotate ~= nil then pcall(function() hum.AutoRotate = savedAutoRotate end) end
    savedAutoRotate = nil
end

local function steerMouse(aimPos)
    local cam = workspace.CurrentCamera
    if not cam or not mouseRel then return end
    local look = cam.CFrame.LookVector
    local toT = aimPos - cam.CFrame.Position
    if toT.Magnitude < 0.1 then return end
    toT = toT.Unit
    local yawErr = (atan2(-toT.X, -toT.Z) - atan2(-look.X, -look.Z) + math.pi) % (math.pi * 2) - math.pi
    local pitchErr = math.asin(clamp(toT.Y, -1, 1)) - math.asin(clamp(look.Y, -1, 1))
    local sens = num("aura_sens", 150, 20, 1000)
    local dx = clamp(-yawErr * sens * 0.5, -250, 250)
    local dy = clamp(-pitchErr * sens * 0.5, -250, 250)
    if math.abs(dx) >= 1 or math.abs(dy) >= 1 then pcall(mouseRel, dx, dy) end
end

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

local function selectAuraTarget(enemies, myPart)
    local cam = workspace.CurrentCamera
    local refPos = myPart and myPart.Position or (cam and cam.CFrame.Position)
    if not refPos then return end
    local range = num("aura_range", 35, 5, 80)
    local bestDist, bestEnemy = math.huge, nil
    for i = 1, #enemies do
        local enemy = enemies[i]
        local pos = getLiveEnemyPos(enemy)
        if pos then
            local dist = (pos - refPos).Magnitude
            if dist <= range and dist < bestDist then bestDist, bestEnemy = dist, enemy end
        end
    end
    auraTarget = bestEnemy
end

local function applyCharacterAuraRotation(myPart, myHum)
    if C.aura_on ~= true or not auraTarget or not myPart then return end
    local aimPos = getLiveEnemyPos(auraTarget)
    if not aimPos then return end
    aimPos = aimPos + Vector3.new(0, 1.2, 0)
    if myHum then
        if savedAutoRotate == nil then savedAutoRotate = myHum.AutoRotate end
        pcall(function() myHum.AutoRotate = false end)
    end
    local flatTarget = Vector3.new(aimPos.X, myPart.Position.Y, aimPos.Z)
    if (flatTarget - myPart.Position).Magnitude > 0.02 then
        pcall(function() myPart.CFrame = CFrame.lookAt(myPart.Position, flatTarget) end)
    end
end

local function auraAttack(myPart)
    if C.aura_on ~= true or not auraTarget then return end
    local t = now()
    if t - lastAuraHit < num("aura_delay", 600, 100, 1500) / 1000 then return end
    local cam = workspace.CurrentCamera
    local pos = getLiveEnemyPos(auraTarget)
    if not cam or not pos then return end
    local refPos = myPart and myPart.Position or cam.CFrame.Position
    if (pos - refPos).Magnitude > num("aura_hit_range", 6, 2, 12) then return end
    local dir = pos - cam.CFrame.Position
    if dir.Magnitude < 0.1 then return end
    dir = dir.Unit
    local lv = cam.CFrame.LookVector
    if lv.X * dir.X + lv.Y * dir.Y + lv.Z * dir.Z < 0.97 then return end
    lastAuraHit = t
    clickAttack()
end

-- ========== HUD (Drawing) ==========
local MODULE_LIST = {
    { "speed_on", "Speed" }, { "noslow_on", "NoSlow" }, { "velocity_on", "Velocity" }, { "fly_on", "Fly" },
    { "camview_on", "CameraView" }, { "strafe_on", "TargetStrafe" }, { "freecam_on", "FreeCamera" },
    { "esp_on", "ESP" }, { "fog_on", "CustomFog" }, { "particles_on", "WorldParticles" },
    { "hitpart_on", "HitParticle" }, { "tracers_on", "Tracers" }, { "aura_on", "Aura" },
}

local WM = { bg = dnew("Square"), bar = dnew("Square"), txt = dnew("Text") }
dset(WM.bg, { Filled = true, Color = Color3.fromRGB(22, 22, 28), Transparency = 0.15 })
dset(WM.bar, { Filled = true, Color = Color3.fromRGB(70, 110, 220) })
dset(WM.txt, { Center = true, Outline = false, Color = Color3.fromRGB(240, 240, 245), Size = 13 })
local startClock = now()

local function updateWatermark()
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
    if C.watermark_on ~= true then
        dset(WM.bg, { Visible = false }); dset(WM.bar, { Visible = false }); dset(WM.txt, { Visible = false })
        return
    end
    local ping = 0
    pcall(function() ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5) end)
    local elapsed = math.floor(now() - startClock)
    local hh = math.floor(elapsed / 3600)
    local mm = math.floor((elapsed % 3600) / 60)
    local ss = elapsed % 60
    local w, h, y = 210, 28, 12
    local x = vp.X / 2 - w / 2
    dset(WM.bg, { Position = Vector2.new(x, y), Size = Vector2.new(w, h), Visible = true })
    dset(WM.bar, { Position = Vector2.new(x, y), Size = Vector2.new(w, 2), Visible = true })
    dset(WM.txt, {
        Text = string.format("Lethe | %dms | %02d:%02d:%02d", ping, hh, mm, ss),
        Position = Vector2.new(vp.X / 2, y + 6), Visible = true,
    })
end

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
            dset(item.txt, { Outline = true, Color = Color3.fromRGB(240, 240, 245), Size = 13 })
            dset(item.bg, { Filled = true, Color = Color3.fromRGB(22, 22, 28), Transparency = 0.2 })
            dset(item.bar, { Filled = true, Color = Color3.fromRGB(70, 110, 220) })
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
                dset(item.txt, { Visible = false })
                dset(item.bg, { Visible = false })
                dset(item.bar, { Visible = false })
            end
        end
    end
end

local TH = { bg = dnew("Square"), name = dnew("Text"), hp = dnew("Text"), barBg = dnew("Square"), barFill = dnew("Square") }
dset(TH.bg, { Filled = true, Color = Color3.fromRGB(22, 22, 28), Transparency = 0.1 })
dset(TH.name, { Outline = true, Color = Color3.fromRGB(245, 245, 250), Size = 14 })
dset(TH.hp, { Outline = true, Color = Color3.fromRGB(185, 190, 205), Size = 12 })
dset(TH.barBg, { Filled = true, Color = Color3.fromRGB(38, 38, 48) })
dset(TH.barFill, { Filled = true, Color = Color3.fromRGB(70, 110, 220) })

local function hideTargetHUD()
    dset(TH.bg, { Visible = false }); dset(TH.name, { Visible = false }); dset(TH.hp, { Visible = false })
    dset(TH.barBg, { Visible = false }); dset(TH.barFill, { Visible = false })
end

local function updateTargetHUD()
    if C.targethud_on ~= true or not auraTarget then hideTargetHUD(); return end
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
    local w, h = 220, 64
    local x, y = vp.X / 2 - w / 2, vp.Y * 0.7
    local hum = safe(function() return getEntityHumanoid(auraTarget.entity) end)
    local maxHp = hum and math.max(1, tonumber(hum.MaxHealth) or 100) or 100
    local hp = hum and clamp(tonumber(hum.Health) or 0, 0, maxHp) or 100
    local ratio = clamp(hp / maxHp, 0, 1)
    dset(TH.bg, { Position = Vector2.new(x, y), Size = Vector2.new(w, h), Visible = true })
    dset(TH.name, { Text = tostring(auraTarget.name), Position = Vector2.new(x + 12, y + 8), Visible = true })
    dset(TH.hp, {
        Text = string.format("HP: %d / %d", math.floor(hp + 0.5), math.floor(maxHp + 0.5)),
        Position = Vector2.new(x + 12, y + 28), Visible = true,
    })
    dset(TH.barBg, { Position = Vector2.new(x + 12, y + 48), Size = Vector2.new(w - 24, 8), Visible = true })
    dset(TH.barFill, { Position = Vector2.new(x + 12, y + 48), Size = Vector2.new((w - 24) * ratio, 8), Visible = true })
end

-- ========== меню (Matcha UI) ==========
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
-- Клавишу читаем ещё и напрямую (IsKeyDown), чтобы бинд работал и в движении, не только когда виджет обновился.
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
    local code = kc
    if type(kc) == "number" then
        local name = VK_NAMES[kc]
        if not name and kc >= 0x41 and kc <= 0x5A then name = string.char(kc) end
        if not name and kc >= 0x30 and kc <= 0x39 then name = VK_DIGITS[kc - 0x30 + 1] end
        if not name and kc >= 0x70 and kc <= 0x7B then name = "F" .. tostring(kc - 0x70 + 1) end
        code = name and safe(function() return Enum.KeyCode[name] end) or nil
        if code == nil then code = safe(function() return Enum.KeyCode:FromValue(kc) end) end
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

-- Тоггл + его бинд сразу под ним.
local function toggle(sec, id, label, def)
    sec:Toggle(reg(id), label, def)
    addBind(sec, id, label)
end

local bootErr = nil

local function buildMenu(tab)
    local u = tab:Section("LETHE — UTILS", "Left")
    toggle(u, "speed_on", "Speed", false)
    u:SliderInt(reg("speed_value"), "Speed Value", 16, 100, 32)
    toggle(u, "noslow_on", "NoSlow", false)
    toggle(u, "velocity_on", "Velocity", false)
    toggle(u, "fly_on", "Fly", false)
    toggle(u, "camview_on", "CameraView", false)
    u:SliderInt(reg("cam_dist"), "Camera Distance", 4, 24, 9)
    toggle(u, "strafe_on", "TargetStrafe", false)
    u:SliderInt(reg("strafe_radius"), "Strafe Radius", 1, 20, 3)
    toggle(u, "freecam_on", "FreeCamera (ПКМ — вращать; WASD/Space/Ctrl/C; Shift — быстрее)", false)
    toggle(u, "esp_on", "ESP", false)
    u:SliderInt(reg("esp_range"), "ESP Range", 10, 1000, 150)
    toggle(u, "fog_on", "CustomFog", false)
    u:SliderInt(reg("fog_dist"), "Fog Distance", 50, 2000, 350)
    toggle(u, "particles_on", "WorldParticles", false)
    u:SliderInt(reg("particle_count"), "Particle Count", 20, 250, 120)
    toggle(u, "hitpart_on", "HitParticle", false)
    toggle(u, "tracers_on", "Tracers", false)
    u:Text("WorldParticles и HitParticle нарисованы через Drawing (экранные точки у центра) — Instance.new в Matcha нет.")

    local a = tab:Section("LETHE — AURA", "Right")
    toggle(a, "aura_on", "Aura", false)
    a:SliderInt(reg("aura_range"), "Aura Range", 5, 80, 35)
    a:SliderInt(reg("aura_hit_range"), "Aura Hit Range", 2, 12, 6)
    a:SliderInt(reg("aura_delay"), "Aura Delay ms", 100, 1500, 600)
    a:SliderInt(reg("aura_sens"), "Aim Sensitivity", 20, 1000, 150)
    toggle(a, "aura_mouse", "Aura MouseAim (мышь; выкл — камера)", true)
    a:Text("Aura ведёт камеру (Scriptable) и поворачивает персонажа к цели. MouseAim работает только если в экзекьюторе есть mousemoverel; иначе камера. Удар: VirtualInputManager или mouse1click.")

    local h = tab:Section("LETHE — HUD", "Right")
    toggle(h, "watermark_on", "Watermark", true)
    toggle(h, "arraylist_on", "ArrayList", true)
    toggle(h, "targethud_on", "TargetHUD", true)
    h:Button("Выгрузить", function() pcall(function() _G.__LETHE_CLEANUP() end) end)
end

if UI_OK then
    pcall(function() UI.RemoveTab("Lethe") end)
    local ok, err = pcall(function()
        UI.AddTab("Lethe", function(tab)
            local okMenu, eMenu = pcall(buildMenu, tab)
            if not okMenu then bootErr = "Меню упало: " .. tostring(eMenu) end
        end)
    end)
    if not ok then bootErr = "Вкладка не создана: " .. tostring(err) end
else
    bootErr = "Нет UI.AddTab/UI.GetValue — меню не создано (это не Matcha?)"
end
if bootErr then say(bootErr, 8) end

-- ========== ввод FreeCamera ==========
Bind(UserInputService.InputBegan, function(input)
    if C.freecam_on == true and input.UserInputType == Enum.UserInputType.MouseButton2 then
        FC.rotating = true
        pcall(function() UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition end)
    end
end)
Bind(UserInputService.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        FC.rotating = false
        pcall(function() UserInputService.MouseBehavior = Enum.MouseBehavior.Default end)
    end
end)
Bind(UserInputService.InputChanged, function(input)
    if C.freecam_on == true and FC.rotating and input.UserInputType == Enum.UserInputType.MouseMovement then
        FC.yaw = FC.yaw - input.Delta.X * 0.005
        FC.pitch = clamp(FC.pitch - input.Delta.Y * 0.005, -math.rad(89), math.rad(89))
    end
end)

-- ========== состояния и переходы тогглов ==========
local lastSafePos, lastSafeVel = nil, nil
local prevState = {}

local function edge(id)
    local nowOn = C[id] == true
    local wasOn = prevState[id] == true
    prevState[id] = nowOn
    if nowOn == wasOn then return nil end
    return nowOn and "on" or "off"
end

local function syncEdges()
    local e
    e = edge("velocity_on"); if e then lastSafePos, lastSafeVel = nil, nil end
    e = edge("fly_on")
    if e == "off" then
        local mp = select(1, getMyHitbox())
        if mp then pcall(function() mp.AssemblyLinearVelocity = ZERO; mp.Velocity = ZERO end) end
    end
    e = edge("camview_on")
    if e == "on" then
        savedMinZoom = safe(function() return localPlayer.CameraMinZoomDistance end)
        savedMaxZoom = safe(function() return localPlayer.CameraMaxZoomDistance end)
    elseif e == "off" then
        if savedMinZoom ~= nil then pcall(function() localPlayer.CameraMinZoomDistance = savedMinZoom end) end
        if savedMaxZoom ~= nil then pcall(function() localPlayer.CameraMaxZoomDistance = savedMaxZoom end) end
    end
    e = edge("freecam_on")
    if e == "on" then enterFreeCam() elseif e == "off" then leaveFreeCam() end
    e = edge("esp_on"); if e == "off" then clearESP() end
    e = edge("fog_on"); if e then applyCustomFog() end
    e = edge("particles_on")
    if e == "on" then buildParticles() elseif e == "off" then clearParticles() end
    e = edge("hitpart_on"); if e == "off" then previousHealth = {}; clearBursts() end
    e = edge("tracers_on"); if e == "off" then clearTracers() end
    e = edge("aura_on"); if e == "off" then clearAura() end
end

-- ========== главный цикл ==========
local LOOP_NAME = "LetheMain"
local loopBound = false

local function mainTick(dt)
    pcall(pull)
    pcall(pullBinds)
    pcall(syncEdges)

    local cam = workspace.CurrentCamera
    local okEn, enemies = pcall(getAllEnemies)
    if not okEn then enemies = {} end
    local okMe, mePart, meHum = pcall(getMyHitbox)
    local myPart, myHum = (okMe and mePart) or nil, (okMe and meHum) or nil

    if C.aura_on == true then
        pcall(selectAuraTarget, enemies, myPart)
    elseif auraTarget ~= nil or savedAutoRotate ~= nil then
        clearAura()
    end

    -- Камера: FreeCamera / Aura (камера или мышь)
    local auraAim = C.aura_on == true and auraTarget ~= nil and C.freecam_on ~= true
    local mouseAim = auraAim and C.aura_mouse == true and mouseRel ~= nil
    setScriptable(C.freecam_on == true or (auraAim and not mouseAim))

    if C.freecam_on == true and cam then
        local camCF = CFrame.new(FC.pos) * CFrame.fromEulerAnglesYXZ(FC.pitch, FC.yaw, 0)
        local mv = Vector3.new(0, 0, 0)
        if keyDown(Enum.KeyCode.W) then mv = mv + camCF.LookVector end
        if keyDown(Enum.KeyCode.S) then mv = mv - camCF.LookVector end
        if keyDown(Enum.KeyCode.D) then mv = mv + camCF.RightVector end
        if keyDown(Enum.KeyCode.A) then mv = mv - camCF.RightVector end
        if keyDown(Enum.KeyCode.Space) then mv = mv + Vector3.new(0, 1, 0) end
        if keyDown(Enum.KeyCode.LeftControl) or keyDown(Enum.KeyCode.C) then mv = mv - Vector3.new(0, 1, 0) end
        local mult = keyDown(Enum.KeyCode.LeftShift) and 2 or 1
        if mv.Magnitude > 0 then FC.pos = FC.pos + mv.Unit * FC.speed * mult * dt end
        pcall(function() cam.CFrame = CFrame.new(FC.pos) * CFrame.fromEulerAnglesYXZ(FC.pitch, FC.yaw, 0) end)
    elseif auraAim and not mouseAim and cam then
        local aimPos = getLiveEnemyPos(auraTarget)
        if aimPos then
            local ch = localPlayer.Character
            local head = ch and ch:FindFirstChild("Head")
            local base = myPart and myPart.Position or (cam.CFrame and cam.CFrame.Position) or ZERO
            local camPos = head and head.Position or Vector3.new(base.X, base.Y + 1.5, base.Z)
            pcall(function() cam.CFrame = CFrame.lookAt(camPos, aimPos) end)
        end
    elseif mouseAim and cam then
        local aimPos = getLiveEnemyPos(auraTarget)
        if aimPos then pcall(steerMouse, aimPos) end
    end

    -- Движение и боевые функции
    if myPart then
        local moveDir = Vector3.new(0, 0, 0)
        local md = myHum and myHum.MoveDirection
        if md and md.Magnitude > 0 then moveDir = md.Unit end

        if C.fly_on == true then
            local camCF = cam and cam.CFrame or CFrame.new()
            local flyDir = Vector3.new(0, 0, 0)
            if keyDown(Enum.KeyCode.W) then flyDir = flyDir + camCF.LookVector end
            if keyDown(Enum.KeyCode.S) then flyDir = flyDir - camCF.LookVector end
            if keyDown(Enum.KeyCode.D) then flyDir = flyDir + camCF.RightVector end
            if keyDown(Enum.KeyCode.A) then flyDir = flyDir - camCF.RightVector end
            if keyDown(Enum.KeyCode.Space) then flyDir = flyDir + Vector3.new(0, 1, 0) end
            if keyDown(Enum.KeyCode.LeftControl) or keyDown(Enum.KeyCode.C) then flyDir = flyDir - Vector3.new(0, 1, 0) end
            local v = ZERO
            if flyDir.Magnitude > 0 then v = flyDir.Unit * 40 end
            pcall(function() myPart.AssemblyLinearVelocity = v; myPart.Velocity = v end)
        elseif C.strafe_on == true and auraTarget then
            local centerTarget = getLiveEnemyPos(auraTarget)
            if centerTarget then
                strafeAngle = strafeAngle + 5.5 * dt
                local radius = num("strafe_radius", 3, 1, 20)
                local orbitPos = Vector3.new(
                    centerTarget.X + math.cos(strafeAngle) * radius,
                    myPart.Position.Y,
                    centerTarget.Z + math.sin(strafeAngle) * radius
                )
                local delta = orbitPos - myPart.Position
                local flatDelta = Vector3.new(delta.X, 0, delta.Z)
                local moveSpd = (C.speed_on == true) and num("speed_value", 32, 16, 100) or 28
                if flatDelta.Magnitude > 0.05 then
                    local dir = flatDelta.Unit
                    local stepSpeed = math.min(moveSpd, flatDelta.Magnitude / math.max(dt, 0.001))
                    applyHorizontalVelocity(myPart, myHum, dir.X * stepSpeed, dir.Z * stepSpeed)
                else
                    applyHorizontalVelocity(myPart, myHum, 0, 0)
                end
            end
        elseif C.speed_on == true and moveDir.Magnitude > 0 then
            local sv = num("speed_value", 32, 16, 100)
            applyHorizontalVelocity(myPart, myHum, moveDir.X * sv, moveDir.Z * sv)
        end

        if C.aura_on == true then
            pcall(applyCharacterAuraRotation, myPart, myHum)
            pcall(auraAttack, myPart)
        end

        if C.velocity_on == true then
            local curPos = myPart.Position
            local curVel = myPart.AssemblyLinearVelocity or ZERO
            if lastSafePos then
                local deltaVel = (curVel - lastSafeVel).Magnitude
                local horizontalDelta = Vector3.new(curVel.X - lastSafeVel.X, 0, curVel.Z - lastSafeVel.Z).Magnitude
                if horizontalDelta > 14 or deltaVel > 24 then
                    local safeV = Vector3.new(lastSafeVel.X, curVel.Y, lastSafeVel.Z)
                    pcall(function() myPart.AssemblyLinearVelocity = safeV; myPart.Velocity = safeV end)
                    if (curPos - lastSafePos).Magnitude < 4 then
                        pcall(function() myPart.CFrame = CFrame.new(lastSafePos, lastSafePos + myPart.CFrame.LookVector) end)
                    end
                end
            end
            lastSafePos = myPart.Position
            lastSafeVel = curVel
        end

        if C.noslow_on == true and myHum then
            local ws = tonumber(safe(function() return myHum.WalkSpeed end) or 16)
            if ws < 16 then
                local nw = (C.speed_on == true) and num("speed_value", 32, 16, 100) or 16
                pcall(function() myHum.WalkSpeed = nw end)
            end
        end
    end

    -- CameraView
    if C.camview_on == true and C.freecam_on ~= true then
        local d = num("cam_dist", 9, 4, 24)
        pcall(function()
            localPlayer.CameraMinZoomDistance = d
            localPlayer.CameraMaxZoomDistance = d
        end)
    end

    -- Визуал
    pcall(updateESP, enemies, myPart)
    pcall(updateTracers, enemies)
    pcall(updateHitParticles, enemies)
    pcall(updateHitBursts, dt)
    pcall(updateParticles, dt)
    pcall(updateWatermark)
    pcall(updateArrayList)
    pcall(updateTargetHUD)
end

local prio = safe(function() return Enum.RenderPriority.Character.Value + 1 end) or 301
loopBound = pcall(function() RunService:BindToRenderStep(LOOP_NAME, prio, mainTick) end)
if not loopBound then Bind(RunService.RenderStepped, mainTick) end

-- ========== выгрузка ==========
_G.__LETHE_CLEANUP = function()
    _G.__LETHE_LOADED = nil
    if loopBound then pcall(function() RunService:UnbindFromRenderStep(LOOP_NAME) end); loopBound = false end
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    Conns = {}
    for i = 1, #Keybinds do pcall(function() Keybinds[i]:RemoveFromHotkey() end) end
    Keybinds = {}
    BindState = {}

    setScriptable(false)
    pcall(function() UserInputService.MouseBehavior = Enum.MouseBehavior.Default end)
    restoreFog()
    if savedMinZoom ~= nil then pcall(function() localPlayer.CameraMinZoomDistance = savedMinZoom end) end
    if savedMaxZoom ~= nil then pcall(function() localPlayer.CameraMaxZoomDistance = savedMaxZoom end) end
    savedMinZoom, savedMaxZoom = nil, nil
    local ch = localPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum and savedAutoRotate ~= nil then pcall(function() hum.AutoRotate = savedAutoRotate end) end
    savedAutoRotate = nil

    destroyESP()
    destroyTracers()
    clearParticles()
    clearBursts()
    for i = 1, #AL.items do
        dremove(AL.items[i].bg); dremove(AL.items[i].bar); dremove(AL.items[i].txt)
    end
    AL.items = {}
    dremove(WM.bg); dremove(WM.bar); dremove(WM.txt)
    dremove(TH.bg); dremove(TH.name); dremove(TH.hp); dremove(TH.barBg); dremove(TH.barFill)

    pcall(function() UI.RemoveTab("Lethe") end)
end

if not bootErr then say("Lethe загружен (Matcha): Utils, Aura, HUD.", 5) end
