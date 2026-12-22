-- SpermaHub: Баритон — бот, который сам идёт к игрокам и убивает их.
-- В мозге: ESP, триггер-бот, аимбот, WASD. Цель высоко — ставит блоки под себя.
-- За стеной — ломает стену инструментом. Камера крутится через Scriptable.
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
local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end
local function atan2(y, x)
    if math.atan2 then return math.atan2(y, x) end
    return math.atan(y, x)
end

local Conns = {}
local function Bind(sig, fn)
    if not sig then return end
    local ok, c = pcall(function() return sig:Connect(fn) end)
    if ok and c then table.insert(Conns, c) end
    return c
end

local function spawn(fn)
    if type(task) == "table" and type(task.spawn) == "function" then task.spawn(fn); return end
    if type(coroutine) == "table" and type(coroutine.create) == "function" then
        local co = coroutine.create(fn)
        local ok, err = coroutine.resume(co)
        if not ok then print("[SpermaHub] " .. tostring(err)) end
        return
    end
    pcall(fn)
end

local C = {}
local DEFAULTS = {
    baritone = false,
    esp_on = true,
    trigger_on = true,
    aim_on = true,
    wasd_on = true,
    pillar_on = true,
    break_on = true,
    hud_on = true,
    hunt_range = 300,
    aim_smooth = 35,
    trigger_range = 25,
    trigger_fov = 120,
    trigger_delay = 80,
    place_delay = 150,
    break_delay = 150,
    block_name = "",
    break_name = "",
}
for k, v in pairs(DEFAULTS) do C[k] = v end

local function num(key, def, lo, hi)
    local v = tonumber(C[key])
    if not v then v = def end
    if lo and v < lo then v = lo end
    if hi and v > hi then v = hi end
    return v
end

local STATUS = "Готово"
local function setStatus(text)
    text = tostring(text)
    if text == STATUS then return end
    STATUS = text
    if type(notify) == "function" then pcall(notify, STATUS, "SpermaHub", 4) else print("[SpermaHub] " .. STATUS) end
end

local COL = {
    green = Color3.new(0.45, 1, 0.55),
    yellow = Color3.new(1, 0.85, 0.35),
    orange = Color3.new(1, 0.6, 0.25),
    red = Color3.new(1, 0.45, 0.45),
    white = Color3.new(0.95, 0.95, 0.95),
    gray = Color3.new(0.7, 0.75, 0.8),
}

-- ========== персонажи и игроки ==========
local function myChar() return LocalPlayer and LocalPlayer.Character end
local function myRoot()
    local ch = myChar()
    return ch and ch:FindFirstChild("HumanoidRootPart")
end
local function myHum()
    local ch = myChar()
    return ch and ch:FindFirstChildOfClass("Humanoid")
end
local function playerAlive(plr)
    if not plr or plr == LocalPlayer then return false end
    local ch = plr.Character
    if not ch then return false end
    local root = ch:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    local hum = ch:FindFirstChildOfClass("Humanoid")
    if hum and (tonumber(hum.Health) or 0) <= 0 then return false end
    return true
end
local function targetPart(plr)
    local ch = plr and plr.Character
    if not ch then return nil end
    return ch:FindFirstChild("Head")
        or ch:FindFirstChild("UpperTorso")
        or ch:FindFirstChild("Torso")
        or ch:FindFirstChild("HumanoidRootPart")
end

-- ========== камера и аим ==========
local AIM = {}
function AIM.wrapDeg(v) return ((v + 180) % 360) - 180 end
function AIM.camAngles(cf)
    local look = cf and cf.LookVector
    if not look then return 0, 0 end
    return atan2(-look.X, -look.Z), math.asin(clamp(look.Y, -1, 1))
end
function AIM.dir(from, to)
    local d = to - from
    local m = d.Magnitude
    if m < 1e-4 then return nil end
    return Vector3.new(d.X / m, d.Y / m, d.Z / m)
end
function AIM.anglesTo(from, to)
    local dir = AIM.dir(from, to)
    if not dir then return nil end
    return atan2(-dir.X, -dir.Z), math.asin(clamp(dir.Y, -1, 1))
end
function AIM.anglesToDir(yaw, pitch)
    local cp = math.cos(pitch)
    return Vector3.new(-math.sin(yaw) * cp, math.sin(pitch), -math.cos(yaw) * cp)
end

local CAM = { scriptable = false, saved = nil }

local function ensureScriptable(on)
    local cam = workspace.CurrentCamera
    if not cam then CAM.scriptable = false; return end
    if on then
        if not CAM.scriptable then
            CAM.saved = cam.CameraType
            CAM.scriptable = true
        end
        if cam.CameraType ~= Enum.CameraType.Scriptable then
            pcall(function() cam.CameraType = Enum.CameraType.Scriptable end)
        end
    elseif CAM.scriptable then
        CAM.scriptable = false
        local t = CAM.saved or Enum.CameraType.Custom
        CAM.saved = nil
        pcall(function() cam.CameraType = t end)
    end
end

local function aimCamera(cam, pos, lookPoint, dt, smooth)
    if not cam or not pos or not lookPoint then return false end
    local curYaw, curPitch = AIM.camAngles(cam.CFrame)
    local desYaw, desPitch = AIM.anglesTo(pos, lookPoint)
    if not desYaw then return false end
    local s = clamp(smooth, 0.02, 1)
    local f = 1 - (1 - s) ^ ((dt or 0.016) * 60)
    local dyaw = AIM.wrapDeg(math.deg(desYaw - curYaw)) * f
    local dpitch = math.deg(desPitch - curPitch) * f
    local ny = curYaw + math.rad(dyaw)
    local np = clamp(curPitch + math.rad(dpitch), -math.rad(89), math.rad(89))
    local dir = AIM.anglesToDir(ny, np)
    pcall(function() cam.CFrame = CFrame.lookAt(pos, pos + dir) end)
    return true
end

local function w2vp(cam, pos)
    local ok, a, b, c = pcall(function() return cam:WorldToViewportPoint(pos) end)
    if not ok or a == nil then return nil, false end
    local on = true
    if type(b) == "boolean" then on = b elseif type(c) == "boolean" then on = c end
    return a, on
end

-- ========== инструменты (блоки и ломка) ==========
local BLOCK_KEYS = {
    "block", "блок", "Блок", "brick", "кирпич", "Кирпич", "place", "Постав", "постав",
    "build", "строй", "plate", "плит", "stud", "scaffold", "tower", "tile", "тайл",
    "cube", "куб", "Куб", "construct", "конструкт", "размест", "Размест",
}
local BREAK_KEYS = {
    "pickaxe", "pick", "кирк", "Кирк", "drill", "дрель", "breaker", "break", "лома", "Лома",
    "ломк", "mine", "mining", "коп", "Коп", "hammer", "молот", "Молот", "axe", "топор", "Топор",
    "shovel", "лопат", "Лопат", "destroy", "разруш", "dig", "excav", "бур", "Бур",
    "jackhammer", "отбойник", "долб", "дроб", "chop", "руб",
}
local WEAPON_KEYS = {
    "sword", "меч", "Меч", "knife", "нож", "Нож", "gun", "пистолет", "автомат", "rifle",
    "shotgun", "оружие", "Оружие", "blade", "blaster", "wand", "spear", "копь", "Копь",
    "scythe", "коса", "Коса", "fists", "кулак", "revolver", "smg", "sniper", "crossbow",
    "арбалет", "лук", "bow", "grenade", "гранат", "bomb", "бомб", "explosion", "взрыв",
    "staff", "жезл", "club", "дубин", "бита", "mace", "булав", "damage", "урон", "attack",
    "атак", "swing", "slash", "strike", "shoot", "fire", "выстрел", "projectile", "bullet",
    "пуля", "muzzle", "дуло", "barrel", "ствол", "ammo", "патрон", "клинок", "катан",
    "сабл", "рапир", "пушк", "пулемет", "пулемёт", "дробовик", "винтовк",
}
local TOOL_KEYWORDS = { block = BLOCK_KEYS, ["break"] = BREAK_KEYS, weapon = WEAPON_KEYS }

local function collectTools()
    local out = {}
    local function addContainer(inst, held)
        if not inst then return end
        local ok, d = pcall(function() return inst:GetDescendants() end)
        if not ok or type(d) ~= "table" then return end
        for i = 1, #d do
            local v = d[i]
            if safe(function() return v:IsA("Tool") end) then
                out[#out + 1] = { tool = v, held = held }
            end
        end
    end
    addContainer(myChar(), true)
    local bp = safe(function() return LocalPlayer:FindFirstChildOfClass("Backpack") end)
    if not bp then bp = safe(function() return LocalPlayer:FindFirstChild("Backpack") end) end
    addContainer(bp, false)
    return out
end

local function trim(s)
    s = tostring(s or "")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    return s
end

local RU_LOWER = {
    ["А"] = "а", ["Б"] = "б", ["В"] = "в", ["Г"] = "г", ["Д"] = "д", ["Е"] = "е", ["Ё"] = "ё", ["Ж"] = "ж",
    ["З"] = "з", ["И"] = "и", ["Й"] = "й", ["К"] = "к", ["Л"] = "л", ["М"] = "м", ["Н"] = "н", ["О"] = "о",
    ["П"] = "п", ["Р"] = "р", ["С"] = "с", ["Т"] = "т", ["У"] = "у", ["Ф"] = "ф", ["Х"] = "х", ["Ц"] = "ц",
    ["Ч"] = "ч", ["Ш"] = "ш", ["Щ"] = "щ", ["Ъ"] = "ъ", ["Ы"] = "ы", ["Ь"] = "ь", ["Э"] = "э", ["Ю"] = "ю", ["Я"] = "я",
}

-- string.lower в Roblox не опускает кириллицу, поэтому доводим её вручную
local FOLD_CACHE = {}
local function fold(s)
    local raw = tostring(s or "")
    local cached = FOLD_CACHE[raw]
    if cached then return cached end
    local out = raw:lower()
    for k, v in pairs(RU_LOWER) do
        if out:find(k, 1, true) then out = out:gsub(k, v) end
    end
    FOLD_CACHE[raw] = out
    return out
end

local function nameHasAny(nm, patterns)
    local n = fold(nm)
    for i = 1, #patterns do
        if n:find(fold(patterns[i]), 1, true) then return true end
    end
    return false
end

local TYPE_ATTRS = {
    "tooltype", "type", "category", "class", "kind", "action", "role", "itemtype", "toolclass",
}
local CLASS_CACHE = {}

local function isWordChar(ch)
    return ch ~= "" and ch:match("[%w]") ~= nil
end

-- короткие латинские слова (gun, bat, dig, smg...) ищем только целиком,
-- чтобы не ловить их внутри других слов (combat, white)
local function textHasKeyword(low, kw)
    if kw == "" then return false end
    if #kw <= 3 then
        local start = 1
        while true do
            local a, b = low:find(kw, start, true)
            if not a then return false end
            local before = a > 1 and low:sub(a - 1, a - 1) or ""
            local after = b < #low and low:sub(b + 1, b + 1) or ""
            if not isWordChar(before) and not isWordChar(after) then return true end
            start = a + 1
        end
    end
    return low:find(kw, 1, true) ~= nil
end

-- Тип инструмента: имя, ToolTip, атрибуты, CollectionService-теги,
-- дети/скрипты (PlaceEvent, MineEvent, Blade, Muzzle, Damage...) и StringValue.
-- Возвращает "block" / "break" / "weapon" / nil (если признаки спорят или их нет).
local function classifyTool(tool)
    if not tool then return nil end
    local nmNow = safe(function() return tool.Name end)
    local cache = CLASS_CACHE[tool]
    if cache and cache.nm == nmNow and now() - cache.at < 1.5 then return cache.cls end

    local score = { block = 0, ["break"] = 0, weapon = 0 }
    local function addText(text, weight)
        if type(text) ~= "string" or text == "" then return end
        local low = fold(text)
        for cls, keys in pairs(TOOL_KEYWORDS) do
            for i = 1, #keys do
                if textHasKeyword(low, fold(keys[i])) then
                    score[cls] = score[cls] + (weight or 1)
                end
            end
        end
    end
    local function addExplicit(text)
        if type(text) ~= "string" or text == "" then return end
        local low = fold(text)
        for cls, keys in pairs(TOOL_KEYWORDS) do
            for i = 1, #keys do
                if textHasKeyword(low, fold(keys[i])) then
                    score[cls] = score[cls] + 8
                end
            end
        end
    end

    addText(nmNow, 3)
    addText(safe(function() return tool.ToolTip end), 2)

    local attrs = safe(function() return tool:GetAttributes() end)
    if type(attrs) == "table" then
        for k, v in pairs(attrs) do
            local ks = tostring(k)
            local kf = fold(ks)
            local explicit = false
            for i = 1, #TYPE_ATTRS do
                if kf == TYPE_ATTRS[i] then explicit = true; break end
            end
            addText(ks, 2)
            if type(v) == "string" then
                if explicit then addExplicit(v) else addText(v, 2) end
            end
        end
    end

    local tags = safe(function() return tool:GetTags() end)
    if type(tags) ~= "table" then
        tags = safe(function() return game:GetService("CollectionService"):GetTags(tool) end)
    end
    if type(tags) == "table" then
        for i = 1, #tags do addText(tostring(tags[i]), 3) end
    end

    local okD, desc = pcall(function() return tool:GetDescendants() end)
    if okD and type(desc) == "table" then
        for i = 1, #desc do
            local d = desc[i]
            local nm = safe(function() return d.Name end)
            if type(nm) == "string" and nm ~= "Handle" then addText(nm, 1) end
            local dcls = safe(function() return d.ClassName end)
            if dcls == "Script" or dcls == "LocalScript" or dcls == "ModuleScript" then
                local src = safe(function() return d.Source end)
                if type(src) == "string" and #src > 0 then
                    if #src > 4096 then src = string.sub(src, 1, 4096) end
                    addText(src, 1)
                end
            elseif dcls == "StringValue" then
                addText(safe(function() return d.Value end), 1)
            end
        end
    end

    local best, bestScore, second = nil, 0, 0
    for cls, v in pairs(score) do
        if v > bestScore then
            second = bestScore
            best, bestScore = cls, v
        elseif v > second then
            second = v
        end
    end
    local cls = nil
    if best and bestScore >= 1 and bestScore > second then cls = best end
    CLASS_CACHE[tool] = { at = now(), nm = nmNow, cls = cls }
    return cls
end

-- kind: "block" | "break" | "weapon".
-- Сначала имя, потом тип/действие (атрибуты, теги, ToolTip, дети, скрипты).
local function findTool(custom, kind)
    local list = collectTools()
    local c = fold(trim(custom))
    if c ~= "" then
        -- имя задано вручную: ищем только его, без авто-подбора
        for i = 1, #list do
            local nm = tostring(safe(function() return list[i].tool.Name end) or "")
            if fold(nm):find(c, 1, true) then return list[i].tool, list[i].held end
        end
        return nil, false
    end
    local keys = TOOL_KEYWORDS[kind]
    if not keys then return nil, false end
    for i = 1, #list do
        local nm = safe(function() return list[i].tool.Name end)
        if nameHasAny(nm, keys) then return list[i].tool, list[i].held end
    end
    for i = 1, #list do
        local t = list[i].tool
        if classifyTool(t) == kind then return t, list[i].held end
    end
    return nil, false
end

local HELD = nil
local function equipTool(tool)
    local char = myChar()
    local hum = myHum()
    if not char or not hum or not tool then return false end
    if tool.Parent == char then HELD = tool; return true end
    pcall(function() hum:EquipTool(tool) end)
    if tool.Parent ~= char then pcall(function() tool.Parent = char end) end
    if tool.Parent == char then HELD = tool; return true end
    return false
end

local function heldTool()
    local ch = myChar()
    local t = ch and ch:FindFirstChildOfClass("Tool")
    if t then return t end
    if HELD and HELD.Parent == ch then return HELD end
    return nil
end

-- после кирки/блока в руках триггер должен бить оружием, а не инструментом
local function equipWeaponForAttack()
    local cur = heldTool()
    if not cur then return end
    local cls = classifyTool(cur)
    if cls ~= "block" and cls ~= "break" then return end
    local w = findTool("", "weapon")
    if w and w ~= cur then equipTool(w) end
end

local function clickMouse()
    if type(mouse1click) == "function" then pcall(mouse1click); return true end
    if type(mouse1press) == "function" and type(mouse1release) == "function" then
        pcall(mouse1press); pcall(mouse1release); return true
    end
    if type(keypress) == "function" and type(keyrelease) == "function" then
        pcall(keypress, 0x01); pcall(keyrelease, 0x01); return true
    end
    return false
end

local function activateTool(tool)
    if not tool then return false end
    return pcall(function() tool:Activate() end)
end

local function placeFire(tool)
    if tool and activateTool(tool) then return true end
    return clickMouse()
end

local function attackFire(tool)
    if clickMouse() then return true end
    return activateTool(tool)
end

-- ========== состояние и статистика ==========
local ST = {
    target = nil, targetDist = nil, targetPart = nil, targetAt = 0,
    mode = "idle", breakPoint = nil, placePoint = nil,
    moveDir = nil, stuck = 0, lastJump = -10,
    lastAttack = -10, lastPlace = -10, lastBreak = -10,
    noBreakWarn = -10, noBlockWarn = -10, err = nil,
}
local STATS = { placed = 0, wallHits = 0, hits = 0 }

-- ========== путь (PathfindingService, если есть) ==========
local PF = { svc = nil, waypoints = {}, idx = 1, at = -1000, busy = false, goal = nil }
pcall(function() PF.svc = game:GetService("PathfindingService") end)

local function pathReady()
    if not PF.svc then return false end
    return type(safe(function() return PF.svc.CreatePath end)) == "function"
end

local function requestPath(fromPos, goalPos)
    if not pathReady() or PF.busy then return end
    PF.busy = true
    PF.goal = goalPos
    spawn(function()
        local ok, wps = pcall(function()
            local params = {}
            pcall(function()
                params.AgentRadius = 2
                params.AgentHeight = 5
                params.AgentCanJump = true
                params.AgentCanClimb = true
                params.AgentCanSwim = true
            end)
            local path = PF.svc:CreatePath(params)
            path:ComputeAsync(fromPos, goalPos)
            local st = safe(function() return path.Status end)
            if st ~= Enum.PathStatus.Success then return nil end
            return path:GetWaypoints()
        end)
        PF.busy = false
        PF.at = now()
        if ok and type(wps) == "table" and #wps > 0 then
            PF.waypoints = wps
            PF.idx = 1
        else
            PF.waypoints = {}
            PF.idx = 1
        end
    end)
end

local function ensurePath(root, goalPos)
    if not pathReady() then return end
    local goal = PF.goal
    local moved = goal and (goal - goalPos).Magnitude or math.huge
    if (not PF.busy) and now() - (PF.at or -1000) >= 0.6 and moved > 8 then
        requestPath(root.Position, goalPos)
    end
end

local function pathPoint(root)
    local wps = PF.waypoints
    if #wps == 0 then return nil, false end
    local i = PF.idx or 1
    while i <= #wps do
        local wp = wps[i]
        local pos = safe(function() return wp.Position end)
        if not pos then
            i = i + 1
        else
            local d = (pos - root.Position).Magnitude
            if d < 3 then
                i = i + 1
            else
                PF.idx = i
                local act = safe(function() return wp.Action end)
                return pos, act == Enum.PathWaypointAction.Jump
            end
        end
    end
    PF.idx = i
    PF.waypoints = {}
    return nil, false
end

local function stopMove(hum)
    if hum and type(hum.Move) == "function" then
        pcall(function() hum:Move(Vector3.new(0, 0, 0), false) end)
    end
end

-- ========== движение WASD (Humanoid:Move) ==========
local function moveStep(root, hum, pos)
    local d = pos - root.Position
    local m = math.sqrt(d.X * d.X + d.Z * d.Z)
    if m < 0.05 then ST.moveDir = nil; return false end
    local dir = Vector3.new(d.X / m, 0, d.Z / m)
    ST.moveDir = dir
    local ok = false
    if type(hum.Move) == "function" then
        ok = pcall(function() hum:Move(dir, false) end)
    end
    if not ok and type(hum.MoveTo) == "function" then
        ok = pcall(function() hum:MoveTo(root.Position + dir * 8) end)
    end
    return ok
end

-- ========== поиск цели ==========
local function pickTarget(range)
    local root = myRoot()
    if not root then return nil, nil, nil end
    local rp = root.Position
    local cur, curD, curPart = nil, nil, nil
    if ST.target and playerAlive(ST.target) then
        local cp = targetPart(ST.target)
        if cp then
            local cd = (cp.Position - rp).Magnitude
            if cd <= range then cur, curD, curPart = ST.target, cd, cp end
        end
    end
    local best, bestD, bestPart = nil, nil, nil
    local list = safe(function() return Players:GetPlayers() end) or {}
    for i = 1, #list do
        local plr = list[i]
        if playerAlive(plr) then
            local part = targetPart(plr)
            if part then
                local d = (part.Position - rp).Magnitude
                if d <= range and (bestD == nil or d < bestD) then
                    best, bestD, bestPart = plr, d, part
                end
            end
        end
    end
    if cur and (bestD == nil or curD <= bestD * 1.2) then
        return cur, curD, curPart
    end
    return best, bestD, bestPart
end

-- ========== стена между нами и целью ==========
local function castWall(origin, dest, targetChar)
    local ok, hit = pcall(function()
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local ign = {}
        local ch = myChar()
        if ch then table.insert(ign, ch) end
        if targetChar then table.insert(ign, targetChar) end
        params.FilterDescendantsInstances = ign
        return workspace:Raycast(origin, dest - origin, params)
    end)
    if not ok or not hit then return nil, nil end
    local hp = safe(function() return hit.Position end)
    if not hp then return nil, nil end
    local total = (dest - origin).Magnitude
    local hd = (hp - origin).Magnitude
    if total < 1e-3 or hd >= total - 2 then return nil, nil end
    local n = safe(function() return hit.Normal end)
    local ny = n and safe(function() return n.Y end)
    if type(ny) == "number" and ny > 0.7 then return nil, nil end -- пол/ступенька, не стена
    return hit, hp
end

local function groundBelow(root)
    local p = root.Position
    local ok, hit = pcall(function()
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local ign = {}
        local ch = myChar()
        if ch then table.insert(ign, ch) end
        params.FilterDescendantsInstances = ign
        return workspace:Raycast(p, Vector3.new(0, -10, 0), params)
    end)
    if ok and hit then
        local hp = safe(function() return hit.Position end)
        if hp then return hp end
    end
    return Vector3.new(p.X, p.Y - 3, p.Z)
end

local function resetPath()
    PF.waypoints = {}
    PF.idx = 1
    PF.goal = nil
end

-- камера уже смотрит в точку? Инструмент ставит блок/бьёт по стене туда, куда смотрит камера
local function camAimsAt(point, maxDeg)
    local cam = workspace.CurrentCamera
    if not cam or not cam.CFrame or not point then return false end
    local lv = cam.CFrame.LookVector
    local d = AIM.dir(cam.CFrame.Position, point)
    if not lv or not d then return false end
    local dot = lv.X * d.X + lv.Y * d.Y + lv.Z * d.Z
    return dot >= math.cos(math.rad(maxDeg or 10))
end

-- ========== мозг ==========
local function brainTick(dt)
    local root = myRoot()
    local hum = myHum()
    if not root or not hum then
        ST.mode, ST.target, ST.targetPart, ST.moveDir, ST.breakPoint, ST.placePoint = "idle", nil, nil, nil, nil, nil
        resetPath()
        return
    end
    if C.baritone ~= true then
        ST.mode, ST.target, ST.targetPart, ST.moveDir, ST.breakPoint, ST.placePoint = "idle", nil, nil, nil, nil, nil
        resetPath()
        return
    end
    if (tonumber(hum.Health) or 0) <= 0 then
        ST.mode, ST.moveDir = "idle", nil
        return
    end

    local range = num("hunt_range", 300, 10, 1000)
    local target, dist, part = pickTarget(range)
    if target ~= ST.target then resetPath() end
    ST.target, ST.targetDist, ST.targetPart = target, dist, part
    if target then ST.targetAt = now() end
    if not target or not part then
        ST.mode, ST.breakPoint, ST.placePoint, ST.moveDir = "idle", nil, nil, nil
        resetPath()
        return
    end

    local rp = root.Position
    local tpos = part.Position
    local delta = tpos - rp
    local flatDist = math.sqrt(delta.X * delta.X + delta.Z * delta.Z)
    local troot = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
    local dy = ((troot and troot.Position.Y) or (tpos.Y - 1.5)) - rp.Y

    -- 1) стена между нами и целью: ломаем инструментом
    if C.break_on == true then
        local hit, hitPos = castWall(Vector3.new(rp.X, rp.Y + 2, rp.Z), tpos, target.Character)
        if hit and hitPos then
            local tool = findTool(C.break_name, "break")
            ST.breakPoint = hitPos
            ST.placePoint = nil
            ST.moveDir = nil
            if tool then
                if ST.mode ~= "break" then resetPath() end
                ST.mode = "break"
                ST.noBreakWarn = 0
                equipTool(tool)
                stopMove(hum)
                local delay = num("break_delay", 150, 50, 1000) / 1000
                if now() - (ST.lastBreak or -10) >= delay and camAimsAt(hitPos, 12) then
                    ST.lastBreak = now()
                    if placeFire(tool) then
                        STATS.wallHits = STATS.wallHits + 1
                    end
                end
                return
            end
            -- инструмента нет: идём дальше (в обход / в упор), предупреждение в HUD
            ST.noBreakWarn = now()
        else
            ST.breakPoint = nil
        end
    else
        ST.breakPoint = nil
    end

    -- 2) цель высоко: ставим блоки под себя, пока не доберёмся
    if C.pillar_on == true and dy > 4 then
        local tool = findTool(C.block_name, "block")
        if tool then
            if ST.mode ~= "tower" then resetPath() end
            ST.placePoint = groundBelow(root)
            ST.breakPoint = nil
            ST.mode = "tower"
            ST.moveDir = nil
            ST.noBlockWarn = 0
            equipTool(tool)
            stopMove(hum)
            local delay = num("place_delay", 150, 50, 1000) / 1000
            if now() - (ST.lastPlace or -10) >= delay and camAimsAt(ST.placePoint, 12) then
                ST.lastPlace = now()
                if placeFire(tool) then
                    STATS.placed = STATS.placed + 1
                end
                pcall(function() hum.Jump = true end)
            end
        else
            -- блока нет: прыгаем и идём вперёд, камера смотрит на цель (аим/триггер живы)
            ST.placePoint = nil
            ST.noBlockWarn = now()
            if C.wasd_on == true then
                ST.mode = "walk"
                if now() - (ST.lastJump or -10) >= 0.4 then
                    ST.lastJump = now()
                    pcall(function() hum.Jump = true end)
                end
                moveStep(root, hum, tpos)
            else
                ST.mode = "wait"
                ST.moveDir = nil
            end
        end
        return
    end
    ST.placePoint = nil

    -- 3) WASD: идём к цели
    if C.wasd_on == true then
        ST.mode = "walk"
        ensurePath(root, tpos)
        local wp, wpJump = pathPoint(root)
        moveStep(root, hum, wp or tpos)
        if wpJump then pcall(function() hum.Jump = true end) end

        local v = safe(function() return root.AssemblyLinearVelocity end)
        if v == nil then v = safe(function() return root.Velocity end) end
        local hs = 0
        if v then
            local okS, s = pcall(function() return math.sqrt(v.X * v.X + v.Z * v.Z) end)
            if okS and type(s) == "number" then hs = s end
        end
        if hs < 1.5 then ST.stuck = (ST.stuck or 0) + (dt or 0.016) else ST.stuck = 0 end
        local wantJump = (dy > 1.5 and flatDist < 16) or ((ST.stuck or 0) > 0.35)
        if wantJump and now() - (ST.lastJump or -10) >= 0.35 then
            ST.lastJump = now()
            ST.stuck = 0
            pcall(function() hum.Jump = true end)
        end
    else
        ST.mode = "wait"
        ST.moveDir = nil
    end
end

local function cameraTick(dt)
    local cam = workspace.CurrentCamera
    if not cam then return end
    if C.baritone ~= true then ensureScriptable(false); return end
    local mode = ST.mode or "idle"
    local need = (C.aim_on == true) or mode == "tower" or mode == "break"
    if not need then ensureScriptable(false); return end
    local root = myRoot()
    if not root then ensureScriptable(false); return end
    ensureScriptable(true)
    local ch = myChar()
    local head = ch and ch:FindFirstChild("Head")
    local pos = (head and head.Position) or Vector3.new(root.Position.X, root.Position.Y + 1.5, root.Position.Z)
    local lookPoint = nil
    if mode == "tower" and ST.placePoint then
        lookPoint = ST.placePoint
    elseif mode == "break" and ST.breakPoint then
        lookPoint = ST.breakPoint
    else
        local tpart = nil
        if ST.target and playerAlive(ST.target) then tpart = targetPart(ST.target) end
        if C.aim_on == true and tpart then lookPoint = tpart.Position end
    end
    if lookPoint then
        local smooth = num("aim_smooth", 35, 5, 100) / 100
        if mode == "tower" or mode == "break" then smooth = math.max(smooth, 0.6) end
        aimCamera(cam, pos, lookPoint, dt, smooth)
    else
        local curYaw, curPitch = AIM.camAngles(cam.CFrame)
        local dir = AIM.anglesToDir(curYaw, curPitch)
        pcall(function() cam.CFrame = CFrame.lookAt(pos, pos + dir) end)
    end
end

local function triggerTick()
    if C.baritone ~= true or C.trigger_on ~= true then return end
    if ST.mode == "tower" or ST.mode == "break" or ST.breakPoint then return end
    local target = ST.target
    if not target or not playerAlive(target) then return end
    local cam = workspace.CurrentCamera
    local root = myRoot()
    local part = targetPart(target)
    if not cam or not root or not part then return end
    local dist = (part.Position - root.Position).Magnitude
    if dist > num("trigger_range", 25, 3, 100) then return end
    local sp, on = w2vp(cam, part.Position)
    if not sp or not on then return end
    local vp = safe(function() return cam.ViewportSize end) or Vector2.new(1920, 1080)
    local cx, cy = (vp.X or 1920) / 2, (vp.Y or 1080) / 2
    local px = math.sqrt((sp.X - cx) ^ 2 + (sp.Y - cy) ^ 2)
    if px > num("trigger_fov", 120, 10, 500) then return end
    local delay = num("trigger_delay", 80, 0, 1000) / 1000
    if now() - (ST.lastAttack or -10) < delay then return end
    ST.lastAttack = now()
    equipWeaponForAttack()
    if attackFire(heldTool()) then
        STATS.hits = STATS.hits + 1
    end
end

-- ========== ESP (как в Minecraft): бокс, имя, HP ==========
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
        for _, d in pairs(fr) do pcall(function() d:Remove() end) end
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
    local myR = myRoot()
    for i = 1, #list do
        local plr = list[i]
        if plr ~= LocalPlayer then
            local fr = ESP.frames[plr]
            if not fr then mkFrame(plr); fr = ESP.frames[plr] end
            if fr then
                local shown = false
                if C.esp_on == true and cam and playerAlive(plr) then
                    local ch = plr.Character
                    local root = ch and ch:FindFirstChild("HumanoidRootPart")
                    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                    if root then
                        local rp = root.Position
                        local top, onT = w2vp(cam, Vector3.new(rp.X, rp.Y + 3, rp.Z))
                        local bot = w2vp(cam, Vector3.new(rp.X, rp.Y - 3.5, rp.Z))
                        if top and bot and onT then
                            local h = math.abs(bot.Y - top.Y)
                            local y = math.min(top.Y, bot.Y)
                            if h >= 6 then
                                local w = h * 0.62
                                local x = top.X - w / 2
                                local hp = tonumber(hum and hum.Health) or 100
                                local maxhp = math.max(tonumber(hum and hum.MaxHealth) or 100, 1)
                                local k = clamp(hp / maxhp, 0, 1)
                                local dist = myR and math.floor((rp - myR.Position).Magnitude + 0.5) or 0
                                pcall(function()
                                    fr.boxOut.Position = Vector2.new(x, y)
                                    fr.boxOut.Size = Vector2.new(w, h)
                                    fr.boxOut.Visible = true
                                    fr.boxIn.Position = Vector2.new(x, y)
                                    fr.boxIn.Size = Vector2.new(w, h)
                                    fr.boxIn.Visible = true
                                    fr.nameT.Text = tostring(plr.Name) .. " [" .. tostring(dist) .. " студ]"
                                    fr.nameT.Position = Vector2.new(top.X, y - 18)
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
                end
                if not shown then hideFrame(fr) end
            end
        end
    end
end

-- ========== HUD ==========
local HUD = { lines = {}, ready = false }
local MODE_TEXT = {
    idle = "ждёт цель",
    walk = "идёт (WASD)",
    ["break"] = "ломает стену",
    tower = "ставит блоки",
    wait = "стоит (WASD выкл)",
}

local function flag(v) return v == true and "ВКЛ" or "выкл" end

local function ensureHud()
    if HUD.ready then return true end
    if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then return false end
    local ok = pcall(function()
        for i = 1, 5 do
            local t = Drawing.new("Text")
            t.Outline = true
            pcall(function() t.Size = 14 end)
            pcall(function() t.Position = Vector2.new(12, 12 + (i - 1) * 17) end)
            t.Visible = false
            HUD.lines[i] = t
        end
    end)
    HUD.ready = ok
    return ok
end

local function hudLines()
    local out = {}
    local on = C.baritone == true
    local mode = MODE_TEXT[ST.mode or "idle"] or tostring(ST.mode or "?")
    local tgt = "нет"
    if ST.target and playerAlive(ST.target) then
        tgt = tostring(ST.target.Name) .. " (" .. string.format("%.0f", tonumber(ST.targetDist) or 0) .. " студ)"
    end
    if on then
        out[#out + 1] = { "БАРИТОН: ВКЛ | цель: " .. tgt .. " | режим: " .. mode, COL.green }
    else
        out[#out + 1] = { "БАРИТОН: выкл — включи «Баритон» в меню", COL.gray }
    end
    out[#out + 1] = { string.format("Мозг: ESP %s | Триггер %s | Аим %s | WASD %s",
        flag(C.esp_on), flag(C.trigger_on), flag(C.aim_on), flag(C.wasd_on)), COL.white }
    local bt = findTool(C.block_name, "block")
    local kt = findTool(C.break_name, "break")
    local bnm = bt and tostring(safe(function() return bt.Name end) or "?") or "нет"
    local knm = kt and tostring(safe(function() return kt.Name end) or "?") or "нет"
    out[#out + 1] = { string.format("Стройка: Блоки %s (%s) | Стена %s (%s)",
        flag(C.pillar_on), bnm, flag(C.break_on), knm), COL.white }
    out[#out + 1] = { string.format("Счёт: блоков %d | ударов по стене %d | ударов по цели %d",
        STATS.placed, STATS.wallHits, STATS.hits), COL.white }
    local camStr = CAM.scriptable and "Scriptable (бот крутит)" or "обычная"
    local hint = ""
    if on then
        if ST.mode == "tower" and not bt then hint = " | нет инструмента-блока — прыгаю" end
        if ST.breakPoint and ST.mode ~= "tower" and not kt then hint = " | нет инструмента для ломки" end
    end
    local errStr = ST.err and (" | ошибка: " .. tostring(ST.err)) or ""
    local col = COL.gray
    if ST.err then col = COL.red elseif hint ~= "" then col = COL.yellow end
    out[#out + 1] = { "Камера: " .. camStr .. hint .. errStr, col }
    return out
end

local function hudTick()
    if not ensureHud() then return end
    local show = C.hud_on == true
    local lines = show and hudLines() or {}
    for i = 1, #HUD.lines do
        local t = HUD.lines[i]
        local e = lines[i]
        pcall(function()
            if e then
                t.Text = e[1]
                t.Color = e[2]
                t.Visible = true
            else
                t.Visible = false
            end
        end)
    end
end

-- ========== виджеты и меню ==========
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

local GUI_OK, GUI_ERR = false, nil

local function buildMenu(tab)
    local main = tab:Section("БАРИТОН", "Left")
    main:Toggle(reg("baritone"), "Баритон: охота и убийство игроков", false)
    main:Toggle(reg("esp_on"), "Мозг: ESP (боксы, имена, HP)", true)
    main:Toggle(reg("trigger_on"), "Мозг: Триггер-бот (бить, когда прицел на цели)", true)
    main:Toggle(reg("aim_on"), "Мозг: Аимбот (крутит камеру на цель)", true)
    main:Toggle(reg("wasd_on"), "Мозг: WASD (сам идёт к цели)", true)
    main:Toggle(reg("pillar_on"), "Цель высоко: ставить блоки под себя", true)
    main:Toggle(reg("break_on"), "Цель за стеной: ломать стену", true)
    main:Toggle(reg("hud_on"), "HUD на экране", true)
    main:Button("Выгрузить", function() pcall(function() _G.__SPERMAHUB_CLEANUP() end) end)
    main:Text("Включи «Баритон»: бот ищет ближайшего игрока, идёт к нему (WASD), наводит камеру (аим), бьёт (триггер).")
    main:Text("Цель выше на 4+ студа — ставит блоки под себя и прыгает. Стена на линии огня — ломает её инструментом.")
    main:Text("Аим крутит камеру через CameraType.Scriptable. Блоки/ломка работают инструментами из Backpack.")
    main:Text("Предметы ищутся по имени, а если имя нестандартное — по типу/действию: атрибуты (ToolType/BlockType/Damage...), теги, ToolTip, события и детали внутри (PlaceEvent, MineEvent, Blade, Muzzle...).")

    local cfg = tab:Section("НАСТРОЙКИ БАРИТОНА", "Right")
    cfg:SliderInt(reg("hunt_range"), "Дистанция охоты, студов", 10, 1000, 300)
    cfg:SliderInt(reg("aim_smooth"), "Плавность аима, %", 5, 100, 35)
    cfg:SliderInt(reg("trigger_range"), "Дистанция удара, студов", 3, 100, 25)
    cfg:SliderInt(reg("trigger_fov"), "Точность триггера, px", 10, 500, 120)
    cfg:SliderInt(reg("trigger_delay"), "Задержка удара, мс", 0, 1000, 80)
    cfg:SliderInt(reg("place_delay"), "Задержка блока, мс", 50, 1000, 150)
    cfg:SliderInt(reg("break_delay"), "Задержка ломки, мс", 50, 1000, 150)
    cfg:InputText(reg("block_name"), "Блок: имя инструмента (пусто = авто)", "", function(v) C.block_name = v end)
    cfg:InputText(reg("break_name"), "Ломать: имя инструмента (пусто = авто)", "", function(v) C.break_name = v end)
    cfg:Text("Аимбот целится в голову. Триггер бьёт, когда голова в радиусе «Точность» от центра экрана и в «Дистанции удара».")
    cfg:Text("Блоки: инструмент ставит блок в точку под ногами, затем бот прыгает. Ломка: инструмент бьёт в точку стены.")
    cfg:Text("Если инструмент не найден — блоки: прыжки; стена: идёт в обход через PathfindingService.")
end

if type(UI) ~= "table" or type(UI.AddTab) ~= "function" then
    GUI_ERR = "нет библиотеки UI — это не Matcha?"
else
    pcall(function() UI.RemoveTab("SpermaHub") end)
    local okAdd, addErr = pcall(function() UI.AddTab("SpermaHub", function(tab)
        local ok, err = pcall(buildMenu, tab)
        if not ok and not GUI_ERR then
            GUI_ERR = tostring(err)
            pcall(notify, "Меню упало: " .. GUI_ERR, "SpermaHub", 8)
        end
    end) end)
    GUI_OK = okAdd
    if not okAdd then
        GUI_ERR = tostring(addErr)
        pcall(notify, "Вкладка не создана: " .. GUI_ERR, "SpermaHub", 8)
    end
end

Bind(Players.PlayerRemoving, function(plr) removeFrame(plr) end)

local LOOP_NAME = "SpermaHubBaritone"
local loopBound = false

local function loopTick(dt)
    dt = tonumber(dt) or 0.016
    if type(UI) == "table" and type(UI.GetValue) == "function" then pcall(pull) end
    local okB, errB = pcall(brainTick, dt)
    ST.err = (not okB) and tostring(errB) or nil
    pcall(cameraTick, dt)
    pcall(triggerTick)
    pcall(espTick)
    pcall(hudTick)
end

-- Character+1: после штатных камеры и контроллера, иначе Humanoid:Move и Camera.CFrame перебиваются
if type(RunService.BindToRenderStep) == "function" then
    local prio = 301
    pcall(function()
        local p = Enum.RenderPriority.Character.Value + 1
        if type(p) == "number" then prio = p end
    end)
    loopBound = pcall(function() RunService:BindToRenderStep(LOOP_NAME, prio, loopTick) end)
end
if not loopBound then Bind(RunService.RenderStepped, loopTick) end

_G.__SPERMAHUB_CLEANUP = function()
    if loopBound then pcall(function() RunService:UnbindFromRenderStep(LOOP_NAME) end); loopBound = false end
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    for i = #Conns, 1, -1 do Conns[i] = nil end
    pcall(ensureScriptable, false)
    ST.mode, ST.target, ST.targetPart, ST.moveDir, ST.breakPoint, ST.placePoint = "idle", nil, nil, nil, nil, nil
    PF.waypoints = {}
    HELD = nil
    for plr in pairs(ESP.frames) do removeFrame(plr) end
    for i = 1, #HUD.lines do
        pcall(function()
            HUD.lines[i].Visible = false
            HUD.lines[i]:Remove()
        end)
    end
    for i = #HUD.lines, 1, -1 do HUD.lines[i] = nil end
    HUD.ready = false
    pcall(function() UI.RemoveTab("SpermaHub") end)
    _G.__SPERMAHUB_LOADED = nil
end

if type(notify) ~= "function" then
    notify = function(msg) print("[SpermaHub] " .. tostring(msg)) end
end
if GUI_ERR then
    pcall(notify, "SpermaHub: " .. GUI_ERR, "SpermaHub", 6)
else
    pcall(notify, "Загружен. Вкладка SpermaHub: Баритон (ESP, триггер, аим, WASD, блоки, ломка).", "SpermaHub", 5)
end
