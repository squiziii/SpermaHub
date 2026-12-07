if _G.__SKEET_MM2_LOADED then pcall(function() _G.__SKEET_MM2_CLEANUP() end) end
_G.__SKEET_MM2_LOADED = true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
local Mouse = LocalPlayer:GetMouse()

-- звук хитмаркера (можно заменить на любой rbxassetid)
local HITSOUND = "rbxassetid://160432334"

local Conns = {}
local function Bind(sig, fn)
    local c = sig:Connect(fn)
    table.insert(Conns, c)
    return c
end

local function safe(fn, ...) local ok, r = pcall(fn, ...); return ok and r end

local function getHui()
    return safe(function() return gethui and gethui() end)
        or safe(function() return game:GetService("CoreGui") end)
        or LocalPlayer:WaitForChild("PlayerGui")
end

local DrawingNew = safe(function() return Drawing and Drawing.new end)
local HAS_DRAWING = DrawingNew ~= nil

-- возможности экзекьютора (sUNC: 100% по всем группам)
-- Cache, Cryptography, Signals, Filesystem, Drawing, Metatable, Instances,
-- Scripts, Closures, Debug, Misc, WebSocket — всё работает, поэтому хуки
-- (hookmetamethod/hookfunction), Drawing, файлы и request можно использовать напрямую.
pcall(function()
    print(("[1337] executor: %s | hooks: %s | Drawing: %s | files: %s"):format(
        tostring(safe(function() return identifyexecutor and identifyexecutor() end) or "?"),
        tostring(type(hookmetamethod) == "function" and type(hookfunction) == "function"),
        tostring(HAS_DRAWING),
        tostring(type(readfile) == "function" and type(writefile) == "function")))
end)

-- состояние (объявлено заранее)
local Stage = "login"      -- login / loader / menu
local Busy, MenuOpen, LoaderOpen = false, false, true
local HookAlive = true
local lastShot = 0

local function getChar(p) return p and p.Character end
local function getRoot(c) return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum(c) return c and c:FindFirstChildOfClass("Humanoid") end
local function isAlive(p)
    local c = getChar(p); local h = getHum(c)
    return c and h and h.Health > 0 and getRoot(c) ~= nil
end

local RoleCache = {}
local function getRoleRaw(p)
    if not isAlive(p) then return "Innocent" end
    local c = p.Character
    local tool = c:FindFirstChildOfClass("Tool")
    if tool then
        local n = tool.Name:lower()
        if n:find("knife") then return "Murderer" end
        if n:find("gun") or n:find("revolver") then return "Sheriff" end
    end
    local bp = p:FindFirstChild("Backpack")
    if bp then
        for _, v in pairs(bp:GetChildren()) do
            local n = v.Name:lower()
            if n:find("knife") then return "Murderer" end
            if n:find("gun") or n:find("revolver") then return "Sheriff" end
        end
    end
    return "Innocent"
end
local function getRole(p)
    local now = tick(); local c = RoleCache[p]
    if c and (now - c.t) < 1 then return c.r end
    local r = getRoleRaw(p); RoleCache[p] = {r = r, t = now}; return r
end
local function roleColor(r)
    if r == "Murderer" then return Color3.new(1,0,0) end
    if r == "Sheriff" then return Color3.new(0,1,1) end
    return Color3.new(1,1,1)
end
local function col(t) return Color3.fromRGB(t.R, t.G, t.B) end

-- ВСЁ ВЫКЛЮЧЕНО ПО УМОЛЧАНИЮ
local S = {
    ESP = { Enabled=false, Box=false, BoxColor={R=255,G=0,B=255}, BoxThickness=1, BoxFilled=false, FillTrans=0.5,
            Box3D=false, Box3DColor={R=255,G=0,B=255}, Box3DThick=1,
            Rainbow=false, RoleColor=false,
            Name=false, NameColor={R=255,G=255,B=255}, NameSize=14,
            Dist=false, DistColor={R=255,G=255,B=255}, DistSize=13,
            HealthBar=false, HealthText=false,
            Skeleton=false, SkelColor={R=255,G=0,B=255}, SkelThick=1,
            Tracers=false, TraceColor={R=255,G=0,B=255}, TraceThick=1, TraceOrigin="Bottom",
            Chams=false, ChamColor={R=255,G=0,B=255}, ChamTrans=0.3,
            MaxDist=2000, ShowRoles=false },
    Aim = { Enabled=false, Key="MouseButton2", FOV=120, Smooth=3, Pred=0.165,
            WallCheck=false, Part="Head", ShowFOV=false, FOVColor={R=255,G=0,B=255}, Role="Any", TeamCheck=true },
    Assist = { Enabled=false, FOV=200, Smooth=4, Pred=0.165, AutoAttack=true, AttackDelay=150,
               WallCheck=false, Part="Head", ShowFOV=false, FOVColor={R=255,G=170,B=0}, Role="Any", TeamCheck=true, _atk=0 },
    Killaura = { Enabled=false, Range=25, Delay=100, Pred=0.1, WallCheck=false, Part="HumanoidRootPart",
                 Role="Any", TeamCheck=true, _atk=0 },
    Silent = { Enabled=false, FOV=150, Pred=0.1, HitChance=100, WallCheck=false, Part="Head",
               Role="Any", ShowFOV=false, FOVColor={R=0,G=200,B=255}, TeamCheck=true },
    Trigger = { Enabled=false, Delay=0.05, Role="Any", TeamCheck=true },
    Prison = { Mark=false },
    Hitbox = { Enabled=false, Size=8, Trans=0.7, Part="HumanoidRootPart", Show=true, Role="Any" },
    Hit = { Enabled=false, Marker=true, Sound=true, Effect=true, Particles=true, Damage=false,
            Color={R=255,G=255,B=255}, Size=10, Time=0.5 },
    FX = { Bloom=false, BloomI=1, Color=false, Sat=0.25, Contrast=0.15, Tint={R=255,G=255,B=255}, Rays=false },
    Player = { WS=16, JP=50, Noclip=false, Fly=false, FlySpeed=60, BHop=false, InfJump=false, NoFall=false, Invis=false },
    World = { Fullbright=false, NoFog=false, NoShadows=false, CustomFOV=false, FOV=70, CustomTime=false, Time=14 },
    -- НОВОЕ: свечение игроков + растяг экрана
    Glow = { Enabled=false,
             OutlineOn=true, Outline={R=30,G=120,B=255},
             FillOn=true, Fill={R=90,G=140,B=170}, Trans=0.55,
             Pulse=true, Rainbow=false, Through=true,
             Stretch=false, StretchY=0.7 },
}

local function New(className, properties, parent)
    local obj = Instance.new(className)
    if properties then
        for property, value in pairs(properties) do
            obj[property] = value
        end
    end
    if parent then obj.Parent = parent end
    return obj
end

local function roleOk(p, want)
    if not want or want == "Any" then return true end
    return getRole(p) == want
end

-- тим чек: тот же Team, что и у меня = свой
local function isTeammate(p)
    return LocalPlayer.Team ~= nil and p.Team == LocalPlayer.Team
end

local function pickColor(base, p)
    if S.ESP.Rainbow then return Color3.fromHSV((tick() * 0.25) % 1, 0.9, 1) end
    if S.ESP.RoleColor and p then
        local r = getRole(p)
        if r ~= "Innocent" then return roleColor(r) end
    end
    return col(base)
end

-- общий поиск цели (аимбот / сайлент)
local function getTarget(cfg, origin2D)
    local bestPos, bestPart, bestD = nil, nil, cfg.FOV
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and isAlive(p) and roleOk(p, cfg.Role)
            and not (cfg.TeamCheck and isTeammate(p)) then
            local part = p.Character:FindFirstChild(cfg.Part) or getRoot(p.Character)
            if part then
                local pos = part.Position + part.AssemblyLinearVelocity * cfg.Pred
                local sp = Camera:WorldToViewportPoint(pos)
                if sp.Z > 0 then
                    local d = (Vector2.new(sp.X, sp.Y) - origin2D).Magnitude
                    if d < bestD then
                        local visible = true
                        if cfg.WallCheck then
                            local ignore = {p.Character}
                            if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
                            local params = RaycastParams.new()
                            params.FilterType = Enum.RaycastFilterType.Exclude
                            params.FilterDescendantsInstances = ignore
                            local origin = Camera.CFrame.Position
                            if workspace:Raycast(origin, pos - origin, params) then visible = false end
                        end
                        if visible then bestPos, bestPart, bestD = pos, part, d end
                    end
                end
            end
        end
    end
    return bestPos, bestPart
end

-- ========== РАСТЯГ ЭКРАНА ==========
-- Идёт ПЕРВЫМ среди RenderStepped, чтобы ESP и прочее считались уже по растянутой камере
Bind(RunService.RenderStepped, function()
    Camera = workspace.CurrentCamera or Camera
    if S.Glow.Stretch then
        local k = S.Glow.StretchY
        Camera.CFrame = Camera.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, k, 0, 0, 0, 1)
    end
end)

-- ========== DRAWING ESP ==========
local Drawings = {}
local function newD(t, p)
    if not HAS_DRAWING then return {Visible=false, Remove=function() end, __fake=true} end
    local ok, d = pcall(DrawingNew, t)
    if not ok or not d then return {Visible=false, Remove=function() end, __fake=true} end
    for k, v in pairs(p) do d[k] = v end
    return d
end

local BONES15 = {
    {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
    {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},{"LeftLowerArm","LeftHand"},
    {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},{"RightLowerArm","RightHand"},
    {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftLowerLeg"},{"LeftLowerLeg","LeftFoot"},
    {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},{"RightLowerLeg","RightFoot"}
}
local BONES6 = {
    {"Head","Torso"},{"Torso","Left Arm"},{"Torso","Right Arm"},{"Torso","Left Leg"},
}

-- углы и рёбра 3D-бокса
local CORNER_SIGNS = {}
for xi = 0, 1 do for yi = 0, 1 do for zi = 0, 1 do
    table.insert(CORNER_SIGNS, Vector3.new(xi*2-1, yi*2-1, zi*2-1))
end end end
local EDGES = {}
for i = 0, 7 do
    for _, bit in ipairs({1, 2, 4}) do
        if math.floor(i / bit) % 2 == 0 then table.insert(EDGES, {i + 1, i + bit + 1}) end
    end
end

local function ensureESP(p)
    if Drawings[p] then return end
    local d = {}
    d.Fill = newD("Square", {Visible=false, Filled=true, Color=col(S.ESP.BoxColor), Transparency=S.ESP.FillTrans})
    d.Box = newD("Square", {Visible=false, Thickness=S.ESP.BoxThickness, Color=col(S.ESP.BoxColor), Filled=false, Transparency=1})
    d.Box3D = {}
    for i = 1, #EDGES do
        d.Box3D[i] = newD("Line", {Visible=false, Thickness=S.ESP.Box3DThick, Color=col(S.ESP.Box3DColor), Transparency=1})
    end
    d.Name = newD("Text", {Visible=false, Size=S.ESP.NameSize, Color=col(S.ESP.NameColor), Center=true, Outline=true, Font=2})
    d.Dist = newD("Text", {Visible=false, Size=S.ESP.DistSize, Color=col(S.ESP.DistColor), Center=true, Outline=true, Font=2})
    d.HBar = newD("Square", {Visible=false, Filled=true, Color=Color3.new(0,1,0), Transparency=1})
    d.HBarO = newD("Square", {Visible=false, Filled=false, Color=Color3.new(0,0,0), Thickness=1})
    d.HTxt = newD("Text", {Visible=false, Size=12, Color=Color3.new(1,1,1), Center=true, Outline=true, Font=2})
    d.Trace = newD("Line", {Visible=false, Thickness=S.ESP.TraceThick, Color=col(S.ESP.TraceColor), Transparency=1})
    d.Skel = {}
    for _, list in ipairs({BONES15, BONES6}) do
        for _, b in ipairs(list) do
            d.Skel[b[1]..b[2]] = newD("Line", {Visible=false, Thickness=S.ESP.SkelThick, Color=col(S.ESP.SkelColor), Transparency=1})
        end
    end
    d.Role = newD("Text", {Visible=false, Size=13, Color=Color3.new(1,1,1), Center=true, Outline=true, Font=2})
    Drawings[p] = d
end
local function hideESP(d)
    for _, v in pairs(d) do
        if type(v)=="table" and v.Remove == nil then
            for _, l in pairs(v) do if l then l.Visible=false end end
        elseif v then v.Visible=false end
    end
end
local function removeESP(p)
    local d = Drawings[p]
    if d then
        for _, v in pairs(d) do
            if type(v)=="table" and v.Remove == nil then
                for _, l in pairs(v) do if l and l.Remove then pcall(function() l:Remove() end) end end
            elseif v and v.Remove then pcall(function() v:Remove() end) end
        end
        Drawings[p] = nil
    end
end

local ESP_INIT_QUEUE = {}
Bind(RunService.Heartbeat, function()
    if not S.ESP.Enabled then return end
    for i=1,5 do local p = table.remove(ESP_INIT_QUEUE, 1); if p then ensureESP(p) else break end end
end)
Bind(Players.PlayerAdded, function(p) if p~=LocalPlayer then table.insert(ESP_INIT_QUEUE, p) end end)
Bind(Players.PlayerRemoving, function(p) removeESP(p); RoleCache[p]=nil end)

local function renderPlayer(p, d, lpRoot, vp)
    if not isAlive(p) then return false end
    local c = p.Character
    local root = getRoot(c); local hum = getHum(c)
    if not root or not hum then return false end

    local dist = lpRoot and (root.Position - lpRoot.Position).Magnitude or 0
    if dist > S.ESP.MaxDist then return false end

    -- габариты модели (при расширенных хитбоксах берём фиксированный размер,
    -- иначе бокс раздувается вместе с хитбоксом)
    local cf, sz
    if S.Hitbox.Enabled then
        cf, sz = root.CFrame, Vector3.new(4, 5.5, 2)
    else
        local okBB, bcf, bsz = pcall(function() return c:GetBoundingBox() end)
        if not okBB or not bcf or not bsz then return false end
        cf, sz = bcf, bsz
    end
    local half = sz / 2

    local pts = {}
    local anyFront, allFront = false, true
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    for i, sg in ipairs(CORNER_SIGNS) do
        local scr = Camera:WorldToViewportPoint(cf * (sg * half))
        pts[i] = scr
        if scr.Z > 0 then
            anyFront = true
            if scr.X < minX then minX = scr.X end
            if scr.Y < minY then minY = scr.Y end
            if scr.X > maxX then maxX = scr.X end
            if scr.Y > maxY then maxY = scr.Y end
        else
            allFront = false
        end
    end
    if not anyFront then return false end
    if maxX < 0 or minX > vp.X or maxY < 0 or minY > vp.Y then return false end

    local w, h, x, y = maxX-minX, maxY-minY, minX, minY
    local ok2d = allFront and w >= 1 and h >= 1

    -- 3D бокс (по всей модели, тонкие линии)
    if S.ESP.Box3D then
        local colr = pickColor(S.ESP.Box3DColor, p)
        for i, e in ipairs(EDGES) do
            local a, b = pts[e[1]], pts[e[2]]
            local l = d.Box3D[i]
            if a.Z > 0 and b.Z > 0 then
                l.From = Vector2.new(a.X, a.Y); l.To = Vector2.new(b.X, b.Y)
                l.Color = colr; l.Thickness = S.ESP.Box3DThick; l.Visible = true
            else l.Visible = false end
        end
    else for _, l in pairs(d.Box3D) do l.Visible = false end end

    -- 2D бокс и заливка
    if S.ESP.Box and ok2d then
        d.Box.Size=Vector2.new(w,h); d.Box.Position=Vector2.new(x,y)
        d.Box.Color=pickColor(S.ESP.BoxColor, p); d.Box.Thickness=S.ESP.BoxThickness; d.Box.Visible=true
    else d.Box.Visible=false end
    if S.ESP.BoxFilled and ok2d then
        d.Fill.Size=Vector2.new(w,h); d.Fill.Position=Vector2.new(x,y)
        d.Fill.Color=pickColor(S.ESP.BoxColor, p); d.Fill.Transparency=S.ESP.FillTrans; d.Fill.Visible=true
    else d.Fill.Visible=false end

    if S.ESP.Name and ok2d then
        d.Name.Text=p.Name
        d.Name.Position=Vector2.new(x+w/2,y-18)
        d.Name.Color=col(S.ESP.NameColor); d.Name.Size=S.ESP.NameSize; d.Name.Visible=true
    else d.Name.Visible=false end

    if S.ESP.Dist and ok2d then
        d.Dist.Text=math.floor(dist).."m"; d.Dist.Position=Vector2.new(x+w/2,y+h+4)
        d.Dist.Color=col(S.ESP.DistColor); d.Dist.Size=S.ESP.DistSize; d.Dist.Visible=true
    else d.Dist.Visible=false end

    local hp = math.clamp(hum.Health/math.max(hum.MaxHealth,1),0,1)
    if S.ESP.HealthBar and ok2d then
        local bh=h*hp
        d.HBar.Size=Vector2.new(2,bh); d.HBar.Position=Vector2.new(x-5,y+h-bh)
        d.HBar.Color=Color3.new(1-hp,hp,0); d.HBar.Visible=true
        d.HBarO.Size=Vector2.new(2,h); d.HBarO.Position=Vector2.new(x-5,y); d.HBarO.Visible=true
    else d.HBar.Visible=false; d.HBarO.Visible=false end

    if S.ESP.HealthText and ok2d then
        d.HTxt.Text=tostring(math.floor(hum.Health))
        d.HTxt.Position=Vector2.new(x-14,y+h-(h*hp)-8); d.HTxt.Visible=true
    else d.HTxt.Visible=false end

    if S.ESP.Tracers and ok2d then
        local o
        if S.ESP.TraceOrigin=="Top" then o=Vector2.new(vp.X/2,0)
        elseif S.ESP.TraceOrigin=="Center" then o=Vector2.new(vp.X/2,vp.Y/2)
        else o=Vector2.new(vp.X/2,vp.Y) end
        d.Trace.From=o; d.Trace.To=Vector2.new(x+w/2,y+h)
        d.Trace.Color=pickColor(S.ESP.TraceColor, p); d.Trace.Thickness=S.ESP.TraceThick; d.Trace.Visible=true
    else d.Trace.Visible=false end

    -- скелет (R15 и R6)
    for _, l in pairs(d.Skel) do l.Visible = false end
    if S.ESP.Skeleton then
        local bones = c:FindFirstChild("UpperTorso") and BONES15 or BONES6
        local colr = pickColor(S.ESP.SkelColor, p)
        for _, b in ipairs(bones) do
            local p1 = c:FindFirstChild(b[1]); local p2 = c:FindFirstChild(b[2]); local l = d.Skel[b[1]..b[2]]
            if l and p1 and p2 then
                local s1 = Camera:WorldToViewportPoint(p1.Position)
                local s2 = Camera:WorldToViewportPoint(p2.Position)
                if s1.Z > 0 and s2.Z > 0 then
                    l.From = Vector2.new(s1.X, s1.Y); l.To = Vector2.new(s2.X, s2.Y)
                    l.Color = colr; l.Thickness = S.ESP.SkelThick; l.Visible = true
                end
            end
        end
    end

    if S.ESP.ShowRoles and ok2d then
        local r=getRole(p); d.Role.Text=r; d.Role.Position=Vector2.new(x+w/2,y-32)
        d.Role.Color=roleColor(r); d.Role.Visible=true
    else d.Role.Visible=false end

    return true
end

Bind(RunService.RenderStepped, function()
    Camera = workspace.CurrentCamera or Camera
    if not S.ESP.Enabled or not HAS_DRAWING then
        for _,d in pairs(Drawings) do hideESP(d) end
        return
    end
    local vp = Camera.ViewportSize
    local lpRoot = getRoot(LocalPlayer.Character)
    for p, d in pairs(Drawings) do
        local ok, shown = pcall(renderPlayer, p, d, lpRoot, vp)
        if not ok or not shown then hideESP(d) end
    end
end)

-- ========== CHAMS ==========
-- снимает подсветку со всех моделей, включая старые/зависшие копии персонажа
local function purgeHighlights(name)
    for _, o in ipairs(workspace:GetDescendants()) do
        if o:IsA("Highlight") and o.Name == name then pcall(function() o:Destroy() end) end
    end
end

local function applyChams(p)
    if not S.ESP.Chams or not isAlive(p) then return end
    local c = p.Character
    local hl = c:FindFirstChild("SkeetHL")
    if not hl then hl = Instance.new("Highlight"); hl.Name="SkeetHL"; hl.Parent=c end
    hl.FillColor=pickColor(S.ESP.ChamColor, p); hl.OutlineColor=Color3.new(1,1,1)
    hl.FillTransparency=S.ESP.ChamTrans; hl.OutlineTransparency=0
    hl.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop
end
local function removeChams(p)
    if not p.Character then return end
    local hl = p.Character:FindFirstChild("SkeetHL"); if hl then hl:Destroy() end
end
local chamsWas = false
Bind(RunService.Heartbeat, function()
    local on = S.ESP.Enabled and S.ESP.Chams
    if chamsWas and not on then purgeHighlights("SkeetHL") end
    chamsWas = on
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=LocalPlayer then
            if on and isAlive(p) then applyChams(p) else removeChams(p) end
        end
    end
end)

-- ========== СВЕЧЕНИЕ ИГРОКОВ (голубая обводка + полупрозрачная заливка) ==========
local function removeGlow(p)
    local c = p.Character
    local h = c and c:FindFirstChild("SkeetGlow")
    if h then h:Destroy() end
end

local glowWas = false
Bind(RunService.Heartbeat, function()
    local G = S.Glow
    local t = tick()
    if glowWas and not G.Enabled then purgeHighlights("SkeetGlow") end
    glowWas = G.Enabled
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            if G.Enabled and isAlive(p) then
                local c = p.Character
                local hl = c:FindFirstChild("SkeetGlow")
                if not hl then
                    hl = Instance.new("Highlight")
                    hl.Name = "SkeetGlow"; hl.Adornee = c; hl.Parent = c
                end
                hl.DepthMode = G.Through and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded

                -- заливка
                hl.FillColor = col(G.Fill)
                hl.FillTransparency = G.FillOn and G.Trans or 1

                -- обводка
                if G.Rainbow then
                    hl.OutlineColor = Color3.fromHSV((t * 0.25) % 1, 0.85, 1)
                else
                    hl.OutlineColor = col(G.Outline)
                end
                if G.OutlineOn then
                    hl.OutlineTransparency = G.Pulse and ((0.5 + 0.5 * math.sin(t * 3)) * 0.6) or 0
                else
                    hl.OutlineTransparency = 1
                end
            else
                removeGlow(p)
            end
        end
    end
end)

-- ========== FOV КРУГИ + АИМБОТ ==========
local FOVCircle = HAS_DRAWING and newD("Circle", {Visible=false, Radius=S.Aim.FOV, Color=col(S.Aim.FOVColor), Thickness=1, Filled=false, Transparency=1}) or nil
local SilentCircle = HAS_DRAWING and newD("Circle", {Visible=false, Radius=S.Silent.FOV, Color=col(S.Silent.FOVColor), Thickness=1, Filled=false, Transparency=1}) or nil
local AssistCircle = HAS_DRAWING and newD("Circle", {Visible=false, Radius=S.Assist.FOV, Color=col(S.Assist.FOVColor), Thickness=1, Filled=false, Transparency=1}) or nil

Bind(RunService.RenderStepped, function()
    if FOVCircle and not FOVCircle.__fake then
        if S.Aim.Enabled and S.Aim.ShowFOV then
            FOVCircle.Position=Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
            FOVCircle.Radius=S.Aim.FOV; FOVCircle.Color=col(S.Aim.FOVColor); FOVCircle.Visible=true
        else FOVCircle.Visible=false end
    end
end)

Bind(RunService.RenderStepped, function()
    if not S.Aim.Enabled or MenuOpen or UIS:GetFocusedTextBox() then return end
    local utype = Enum.UserInputType[S.Aim.Key]
    if not utype or utype.Name:sub(1, 11) ~= "MouseButton" then return end
    if not UIS:IsMouseButtonPressed(utype) then return end
    local vp = Camera.ViewportSize
    local pos = getTarget(S.Aim, Vector2.new(vp.X/2, vp.Y/2))
    if pos then
        local goal = CFrame.new(Camera.CFrame.Position, pos)
        Camera.CFrame = Camera.CFrame:Lerp(goal, 1 / math.max(S.Aim.Smooth, 1))
    end
end)

-- ========== SILENT AIM / КИЛЛАУРА ==========
local SilentPos, SilentPart, KillPos, KillPart = nil, nil, nil, nil
Bind(RunService.RenderStepped, function()
    if S.Silent.Enabled then
        local mp = UIS:GetMouseLocation()
        SilentPos, SilentPart = getTarget(S.Silent, mp)
        if SilentCircle and not SilentCircle.__fake then
            if S.Silent.ShowFOV then
                SilentCircle.Position = mp; SilentCircle.Radius = S.Silent.FOV
                SilentCircle.Color = col(S.Silent.FOVColor); SilentCircle.Visible = true
            else SilentCircle.Visible = false end
        end
    else
        SilentPos, SilentPart = nil, nil
        if SilentCircle and not SilentCircle.__fake then SilentCircle.Visible = false end
    end
end)

local function silentRoll() return math.random(1, 100) <= S.Silent.HitChance end

do
    local nc = newcclosure or function(f) return f end
    local ok = pcall(function()
        assert(hookmetamethod and getnamecallmethod and checkcaller)

        local oldIndex
        oldIndex = hookmetamethod(game, "__index", nc(function(self, key)
            if HookAlive and self == Mouse and not checkcaller() then
                local tp, tpart
                if S.Silent.Enabled and SilentPos and silentRoll() then tp, tpart = SilentPos, SilentPart
                elseif S.Killaura.Enabled and KillPos then tp, tpart = KillPos, KillPart end
                if tp then
                    if key == "Hit" then return CFrame.new(tp) end
                    if key == "Target" then return tpart end
                    if key == "UnitRay" then
                        local o = Camera.CFrame.Position
                        return Ray.new(o, (tp - o).Unit)
                    end
                end
            end
            return oldIndex(self, key)
        end))
    end)
    -- хуки ставим раздельно: если один не встал, второй всё равно работает
    if not ok then warn("[1337] silent aim: хук __index не встал") end

    ok = pcall(function()
        assert(hookmetamethod and getnamecallmethod and checkcaller)

        local oldNamecall
        oldNamecall = hookmetamethod(game, "__namecall", nc(function(self, ...)
            local method = getnamecallmethod()
            local tp
            if HookAlive and self == workspace and not checkcaller() then
                if S.Silent.Enabled and SilentPos and silentRoll() then tp = SilentPos
                elseif S.Killaura.Enabled and KillPos then tp = KillPos end
            end
            if tp then
                local n = select("#", ...)
                local args = {...}
                if method == "Raycast" then
                    local origin, dir = args[1], args[2]
                    if typeof(origin) == "Vector3" and typeof(dir) == "Vector3" then
                        args[2] = (tp - origin).Unit * dir.Magnitude
                        return oldNamecall(self, table.unpack(args, 1, n))
                    end
                elseif method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList"
                    or method == "FindPartOnRayWithWhitelist" then
                    local ray = args[1]
                    if typeof(ray) == "Ray" then
                        args[1] = Ray.new(ray.Origin, (tp - ray.Origin).Unit * ray.Direction.Magnitude)
                        return oldNamecall(self, table.unpack(args, 1, n))
                    end
                end
            end
            return oldNamecall(self, ...)
        end))
    end)
    if not ok then warn("[1337] silent aim: хук __namecall не встал") end
end

-- ========== ТРИГГЕР БОТ ==========
local function doClick()
    if mouse1click then
        pcall(mouse1click)
    else
        pcall(function()
            local vim = game:GetService("VirtualInputManager")
            local mp = UIS:GetMouseLocation()
            vim:SendMouseButtonEvent(mp.X, mp.Y, 0, true, game, 0)
            vim:SendMouseButtonEvent(mp.X, mp.Y, 0, false, game, 0)
        end)
    end
end

local lastTrig = 0
Bind(RunService.RenderStepped, function()
    if not S.Trigger.Enabled or MenuOpen or UIS:GetFocusedTextBox() then return end
    local now = tick()
    if now - lastTrig < S.Trigger.Delay then return end
    local mp = UIS:GetMouseLocation()
    local ray = Camera:ViewportPointToRay(mp.X, mp.Y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {LocalPlayer.Character}
    local res = workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
    if res and res.Instance then
        local model = res.Instance:FindFirstAncestorOfClass("Model")
        local pl = model and Players:GetPlayerFromCharacter(model)
        if pl and pl ~= LocalPlayer and isAlive(pl) and roleOk(pl, S.Trigger.Role)
            and not (S.Trigger.TeamCheck and isTeammate(pl)) then
            lastTrig = now; lastShot = now
            doClick()
        end
    end
end)

-- ========== АИМ-АССИСТ (сам наводится и сам бьёт) ==========
Bind(RunService.RenderStepped, function()
    local A = S.Assist
    if AssistCircle and not AssistCircle.__fake then
        if A.Enabled and A.ShowFOV then
            AssistCircle.Position = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
            AssistCircle.Radius = A.FOV; AssistCircle.Color = col(A.FOVColor); AssistCircle.Visible = true
        else AssistCircle.Visible = false end
    end
    if not A.Enabled or MenuOpen or UIS:GetFocusedTextBox() then return end
    local vp = Camera.ViewportSize
    local pos = getTarget(A, Vector2.new(vp.X/2, vp.Y/2))
    if not pos then return end
    local goal = CFrame.new(Camera.CFrame.Position, pos)
    Camera.CFrame = Camera.CFrame:Lerp(goal, 1 / math.max(A.Smooth, 1))
    if A.AutoAttack then
        local now = tick()
        if now - (A._atk or 0) >= math.max(A.AttackDelay, 30) / 1000 then
            A._atk = now; lastShot = now
            doClick()
        end
    end
end)

-- ========== КИЛЛАУРА (камера не двигается, бьёт по ближайшему) ==========
local function getTargetRange(cfg)
    local myRoot = getRoot(LocalPlayer.Character)
    if not myRoot then return nil end
    local bestPos, bestPart, bestD = nil, nil, cfg.Range
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and isAlive(p) and roleOk(p, cfg.Role)
            and not (cfg.TeamCheck and isTeammate(p)) then
            local part = p.Character:FindFirstChild(cfg.Part) or getRoot(p.Character)
            if part then
                local d = (part.Position - myRoot.Position).Magnitude
                if d <= bestD then
                    local visible = true
                    if cfg.WallCheck then
                        local ignore = {p.Character}
                        if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
                        local params = RaycastParams.new()
                        params.FilterType = Enum.RaycastFilterType.Exclude
                        params.FilterDescendantsInstances = ignore
                        local o = myRoot.Position
                        if workspace:Raycast(o, part.Position - o, params) then visible = false end
                    end
                    if visible then
                        bestPos = part.Position + part.AssemblyLinearVelocity * cfg.Pred
                        bestPart, bestD = part, d
                    end
                end
            end
        end
    end
    return bestPos, bestPart
end

Bind(RunService.RenderStepped, function()
    local K = S.Killaura
    if not K.Enabled or MenuOpen or UIS:GetFocusedTextBox() then KillPos, KillPart = nil, nil; return end
    KillPos, KillPart = getTargetRange(K)
    if not KillPos then return end
    local now = tick()
    if now - (K._atk or 0) >= math.max(K.Delay, 50) / 1000 then
        K._atk = now; lastShot = now
        doClick()
    end
end)

-- ========== РАСШИРЕНИЕ ХИТБОКСОВ ==========
local HB = {}
local function hbRestore(part)
    local o = HB[part]
    if o and part.Parent then
        part.Size = o.Size; part.Transparency = o.Transparency; part.CanCollide = o.CanCollide
        part.Material = o.Material; part.Color = o.Color
    end
    HB[part] = nil
end
local function hbRestoreAll() for part in pairs(HB) do hbRestore(part) end end

Bind(RunService.Heartbeat, function()
    if not S.Hitbox.Enabled then
        if next(HB) then hbRestoreAll() end
        return
    end
    for part in pairs(HB) do
        if not part.Parent or part.Name ~= S.Hitbox.Part then hbRestore(part) end
    end
    local s = S.Hitbox.Size
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and isAlive(p) and roleOk(p, S.Hitbox.Role) then
            local part = p.Character:FindFirstChild(S.Hitbox.Part)
            if part then
                if not HB[part] then
                    HB[part] = {Size=part.Size, Transparency=part.Transparency, CanCollide=part.CanCollide,
                        Material=part.Material, Color=part.Color}
                end
                local o = HB[part]
                part.Size = Vector3.new(s, s, s)
                part.CanCollide = false
                if S.Hitbox.Show then
                    part.Transparency = S.Hitbox.Trans
                    part.Material = Enum.Material.Neon
                    part.Color = Color3.fromRGB(255, 40, 80)
                else
                    part.Transparency = o.Transparency
                    part.Material = o.Material
                    part.Color = o.Color
                end
            end
        elseif p ~= LocalPlayer and p.Character then
            local part = p.Character:FindFirstChild(S.Hitbox.Part)
            if part and HB[part] then hbRestore(part) end
        end
    end
end)

-- ========== ХИТМАРКЕРЫ ==========
-- клики по меню/полю ввода не считаем выстрелом
Bind(UIS.InputBegan, function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1
        and not MenuOpen and not UIS:GetFocusedTextBox() then
        lastShot = tick()
    end
end)
-- автоогонь: пока ЛКМ зажата, отметка обновляется, иначе маркеры гаснут через 0.9с
Bind(RunService.RenderStepped, function()
    if MenuOpen or UIS:GetFocusedTextBox() then return end
    if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then lastShot = tick() end
end)

local HM = {lines = {}, t0 = -100, kill = false}
local HitFX = {}
local function dropHitFX()
    for i = #HitFX, 1, -1 do
        pcall(function() HitFX[i]:Destroy() end)
        table.remove(HitFX, i)
    end
end
for i = 1, 4 do
    HM.lines[i] = newD("Line", {Visible=false, Thickness=1.5, Color=Color3.new(1,1,1), Transparency=1})
end
local DmgList = {}
local MARK_DIRS = {Vector2.new(-1,-1), Vector2.new(1,-1), Vector2.new(-1,1), Vector2.new(1,1)}

local function onHit(p, dmg, killed)
    if not S.Hit.Enabled then return end
    HM.t0 = tick(); HM.kill = killed
    local char = p.Character

    if S.Hit.Sound then
        pcall(function()
            local snd = Instance.new("Sound")
            snd.SoundId = HITSOUND; snd.Volume = 1.5; snd.Parent = SoundService
            snd:Play()
            task.delay(2, function() snd:Destroy() end)
        end)
    end

    if char and S.Hit.Effect then
        pcall(function()
            local old = char:FindFirstChild("SkeetHit"); if old then old:Destroy() end
            local hl = Instance.new("Highlight")
            hl.Name = "SkeetHit"
            hl.FillColor = killed and Color3.new(1, 0.1, 0.1) or col(S.Hit.Color)
            hl.OutlineColor = Color3.new(1, 1, 1)
            hl.FillTransparency = 0.15; hl.OutlineTransparency = 0
            hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            hl.Parent = char
            table.insert(HitFX, hl)
            TweenService:Create(hl, TweenInfo.new(S.Hit.Time + 0.2), {FillTransparency = 1, OutlineTransparency = 1}):Play()
            task.delay(S.Hit.Time + 0.3, function()
                for i = #HitFX, 1, -1 do if HitFX[i] == hl then table.remove(HitFX, i) end end
                hl:Destroy()
            end)
        end)
    end

    local root = getRoot(char)
    if root and S.Hit.Particles then
        pcall(function()
            local pt = Instance.new("Part")
            pt.Anchored = true; pt.CanCollide = false; pt.Transparency = 1; pt.Size = Vector3.one
            pt.CFrame = root.CFrame; pt.Parent = workspace
            local pe = Instance.new("ParticleEmitter")
            pe.Color = ColorSequence.new(killed and Color3.new(1, 0.1, 0.1) or col(S.Hit.Color))
            pe.LightEmission = 1; pe.Size = NumberSequence.new(0.35, 0)
            pe.Lifetime = NumberRange.new(0.3, 0.6); pe.Speed = NumberRange.new(8, 16)
            pe.SpreadAngle = Vector2.new(180, 180); pe.Rate = 0
            pe.Parent = pt; pe:Emit(18)
            task.delay(1, function() pt:Destroy() end)
        end)
    end

    if S.Hit.Damage and root and HAS_DRAWING then
        local t = newD("Text", {Visible=true, Size=16, Center=true, Outline=true, Font=2,
            Color = killed and Color3.new(1, 0.15, 0.15) or col(S.Hit.Color),
            Text = killed and "KILL" or ("-" .. math.floor(dmg))})
        table.insert(DmgList, {d = t, pos = root.Position + Vector3.new(0, 2.5, 0), t0 = tick()})
    end
end

Bind(RunService.RenderStepped, function()
    local now = tick()
    local age = now - HM.t0
    local dur = S.Hit.Time
    if #HitFX > 0 and (not S.Hit.Enabled or not S.Hit.Effect) then dropHitFX() end
    if S.Hit.Enabled and S.Hit.Marker and age < dur then
        local a = math.clamp(age / dur, 0, 1)
        local mp = UIS:GetMouseLocation()
        local gap = 4 + age * 10
        local len = S.Hit.Size * (HM.kill and 1.5 or 1)
        local colr = HM.kill and Color3.new(1, 0.15, 0.15) or col(S.Hit.Color)
        for i, dv in ipairs(MARK_DIRS) do
            local l = HM.lines[i]
            l.From = mp + dv * gap; l.To = mp + dv * (gap + len)
            l.Color = colr; l.Transparency = a; l.Visible = true
        end
    else
        for _, l in ipairs(HM.lines) do l.Visible = false end
    end

    for i = #DmgList, 1, -1 do
        local e = DmgList[i]
        local ag = now - e.t0
        if ag >= 0.9 or not S.Hit.Enabled then
            pcall(function() e.d:Remove() end)
            table.remove(DmgList, i)
        else
            local sp = Camera:WorldToViewportPoint(e.pos + Vector3.new(0, ag * 2, 0))
            if sp.Z > 0 then
                e.d.Position = Vector2.new(sp.X, sp.Y); e.d.Transparency = 1 - ag / 0.9; e.d.Visible = true
            else e.d.Visible = false end
        end
    end
end)

local HealthConns = {}
local function hookChar(p, char)
    local hum = char:WaitForChild("Humanoid", 5)
    if not hum then return end
    if HealthConns[p] then pcall(function() HealthConns[p]:Disconnect() end) end
    local last = hum.Health
    HealthConns[p] = hum.HealthChanged:Connect(function(h)
        if S.Hit.Enabled and h < last and (tick() - lastShot) < 0.9 then
            onHit(p, last - h, h <= 0)
        end
        last = h
    end)
end
local function watchPlayer(p)
    if p == LocalPlayer then return end
    if p.Character then task.spawn(hookChar, p, p.Character) end
    Bind(p.CharacterAdded, function(ch) task.spawn(hookChar, p, ch) end)
end
for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
Bind(Players.PlayerAdded, watchPlayer)

-- ========== PRISON LIFE ==========
local function isCriminal(p) return p.Team ~= nil and p.Team.Name == "Criminals" end

-- красный ник над головой сбежавших
Bind(RunService.Heartbeat, function()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            local head = p.Character and p.Character:FindFirstChild("Head")
            local mark = head and head:FindFirstChild("SkeetMark")
            if S.Prison.Mark and head and isCriminal(p) and isAlive(p) then
                if not mark then
                    mark = Instance.new("BillboardGui")
                    mark.Name = "SkeetMark"; mark.Adornee = head; mark.AlwaysOnTop = true
                    mark.Size = UDim2.fromOffset(140, 22); mark.StudsOffset = Vector3.new(0, 2.6, 0)
                    local t = Instance.new("TextLabel", mark)
                    t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1; t.Text = p.Name
                    t.TextColor3 = Color3.fromRGB(255, 40, 40); t.TextStrokeTransparency = 0
                    t.Font = Enum.Font.GothamBold; t.TextSize = 15
                    mark.Parent = head
                end
            elseif mark then
                mark:Destroy()
            end
        end
    end
end)

local ArrestRunning = false
local ArrestFail = {}

local function equipCuffs()
    local char = LocalPlayer.Character; local hum = getHum(char)
    if not char or not hum then return end
    if char:FindFirstChild("Handcuffs") then return end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    local tool = bp and bp:FindFirstChild("Handcuffs")
    if tool then hum:EquipTool(tool) end
end

local function arrestTarget(t)
    local head = t.Character and t.Character:FindFirstChild("Head")
    if not head then return end
    local r = workspace:FindFirstChild("Remote")
    local ar = r and r:FindFirstChild("arrest")
    if ar and ar:IsA("RemoteFunction") then
        task.spawn(function() pcall(function() ar:InvokeServer(head) end) end)
    elseif ar and ar:IsA("RemoteEvent") then
        pcall(function() ar:FireServer(head) end)
    else
        -- запасной вариант: навестись и кликнуть наручниками
        Camera.CFrame = CFrame.new(Camera.CFrame.Position, head.Position)
        lastShot = tick(); doClick()
    end
end

local function nextCriminal()
    local myRoot = getRoot(LocalPlayer.Character)
    if not myRoot then return nil end
    local best, bd
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and isCriminal(p) and isAlive(p)
            and not (ArrestFail[p] and tick() - ArrestFail[p] < 10) then
            local d = (getRoot(p.Character).Position - myRoot.Position).Magnitude
            if not bd or d < bd then best, bd = p, d end
        end
    end
    return best
end

local function toggleArrest(setText)
    if ArrestRunning then ArrestRunning = false; return end
    if not LocalPlayer.Team or LocalPlayer.Team.Name ~= "Guards" then
        setText("NOT GUARD")
        task.delay(1.5, function() setText("ARREST") end)
        return
    end
    ArrestRunning = true
    setText("STOP")
    task.spawn(function()
        while ArrestRunning and HookAlive do
            local t = nextCriminal()
            if not t then break end
            local t0 = tick()
            while ArrestRunning and HookAlive and isAlive(t) and isCriminal(t) and tick() - t0 < 4 do
                local myRoot = getRoot(LocalPlayer.Character); local tRoot = getRoot(t.Character)
                if not myRoot or not tRoot then break end
                local pos = (tRoot.CFrame * CFrame.new(0, 0, 2.5)).Position
                myRoot.CFrame = CFrame.new(pos, tRoot.Position)
                myRoot.AssemblyLinearVelocity = Vector3.zero
                equipCuffs()
                arrestTarget(t)
                task.wait(0.2)
            end
            if isCriminal(t) then ArrestFail[t] = tick() end
            task.wait(0.2)
        end
        ArrestRunning = false
        setText("ARREST")
    end)
end

-- ========== ДВИЖЕНИЕ ==========
local function setupNoFall(char)
    local hum = getHum(char); if not hum then return end
    hum.StateChanged:Connect(function(_, n)
        if S.Player.NoFall and n == Enum.HumanoidStateType.Freefall then hum:ChangeState(Enum.HumanoidStateType.Landed) end
    end)
end
Bind(LocalPlayer.CharacterAdded, function(char)
    task.wait(0.5); setupNoFall(char)
end)
if LocalPlayer.Character then setupNoFall(LocalPlayer.Character) end

local wsOn, jpOn = false, false
local HumBase = setmetatable({}, {__mode = "k"})
local function humBase(hum)
    local b = HumBase[hum]
    if not b then
        b = {WS = hum.WalkSpeed, JP = hum.JumpPower, UseJP = hum.UseJumpPower}
        HumBase[hum] = b
    end
    return b
end
local function restoreMotion(hum)
    if not hum then return end
    local b = HumBase[hum]
    if b then
        if wsOn then hum.WalkSpeed = b.WS end
        if jpOn then hum.JumpPower = b.JP; hum.UseJumpPower = b.UseJP end
    end
    wsOn, jpOn = false, false
end
Bind(RunService.Stepped, function()
    if S.Player.Noclip and LocalPlayer.Character then
        for _, v in pairs(LocalPlayer.Character:GetDescendants()) do if v:IsA("BasePart") then v.CanCollide=false end end
    end
end)

-- ========== НЕВИДИМОСТЬ ==========
-- Слои:
--  1) Transparency + LocalTransparencyModifier на самих партах (реплицируется);
--  2) десинк репликации позы через fflag WorldStepMax: сервер и твой клиент
--     остаются в синхроне, а другим клиентам твоя поза больше не рассылается
--     (тот самый инвиз-десинк, который работает с осени 2025).
-- Никакого локального визуального обмана.
local InvisSaved = setmetatable({}, {__mode = "k"})
local InvisScan = 0
local InvisSt = { prev = nil, wasOn = false, flagOk = false }
local function invisApply()
    local char = LocalPlayer.Character
    if not char then return end
    for _, v in ipairs(char:GetDescendants()) do
        if v:IsA("BasePart") or v:IsA("Decal") or v:IsA("Texture") then
            if InvisSaved[v] == nil then InvisSaved[v] = v.Transparency end
            -- перебиваем каждый раз: игра/античит может сбросить Transparency
            if v.Transparency ~= 1 then v.Transparency = 1 end
            pcall(function() v.LocalTransparencyModifier = 1 end)
        elseif v:IsA("ParticleEmitter") or v:IsA("Trail") or v:IsA("Beam") or v:IsA("BillboardGui") then
            if InvisSaved[v] == nil then InvisSaved[v] = v.Enabled end
            if v.Enabled then v.Enabled = false end
        end
    end
end
local function invisRestore()
    for inst, val in pairs(InvisSaved) do
        if inst.Parent then
            if type(val) == "boolean" then
                inst.Enabled = val
            else
                pcall(function() inst.Transparency = val end)
                pcall(function() inst.LocalTransparencyModifier = 0 end)
            end
        end
    end
    table.clear(InvisSaved)
end
-- fflag-хелперы: через getgenv, потом через _G (у разных экзекьюторов по-разному)
local function fflagFn(name)
    local f
    pcall(function() if type(getgenv) == "function" then local g = getgenv(); f = g and g[name] end end)
    if type(f) ~= "function" then pcall(function() f = _G[name] end) end
    return type(f) == "function" and f or nil
end
local function invisDesync(on)
    local setf, getf = fflagFn("setfflag"), fflagFn("getfflag")
    if on then
        if not setf then InvisSt.flagOk = false; return end
        if getf then pcall(function() InvisSt.prev = getf("WorldStepMax") end) end
        InvisSt.flagOk = pcall(setf, "WorldStepMax", "-99999999999999")
        task.delay(1, function()
            if S.Player.Invis then pcall(setf, "WorldStepMax", tostring(InvisSt.prev or -1)) end
        end)
    else
        if setf then pcall(setf, "WorldStepMax", tostring(InvisSt.prev or -1)) end
        InvisSt.prev = nil; InvisSt.flagOk = false
    end
end
Bind(RunService.Stepped, function()
    if S.Player.Invis then
        if not InvisSt.wasOn then InvisSt.wasOn = true; task.spawn(invisDesync, true) end
        -- 0.2с: успевают прогрузиться новые аксессуары/парты, и перебиваем ресеты
        if tick() - InvisScan > 0.2 then InvisScan = tick(); invisApply() end
    else
        if InvisSt.wasOn then InvisSt.wasOn = false; invisDesync(false) end
        if next(InvisSaved) ~= nil then invisRestore() end
    end
end)
Bind(LocalPlayer.CharacterAdded, function() InvisSaved = setmetatable({}, {__mode = "k"}) end)
Bind(RunService.RenderStepped, function()
    local hum = getHum(LocalPlayer.Character)
    if not hum then return end
    if S.Player.WS ~= 16 then
        humBase(hum)
        hum.WalkSpeed = S.Player.WS
        wsOn = true
    elseif wsOn then
        -- возвращаем то, что было у этого гуманоида, а не жёсткие 16
        local b = HumBase[hum]
        if b then hum.WalkSpeed = b.WS end
        wsOn = false
    end
    if S.Player.JP ~= 50 then
        humBase(hum)
        hum.UseJumpPower = true; hum.JumpPower = S.Player.JP
        jpOn = true
    elseif jpOn then
        local b = HumBase[hum]
        if b then hum.JumpPower = b.JP; hum.UseJumpPower = b.UseJP end
        jpOn = false
    end
end)

-- ОБЫЧНЫЙ FLY (BodyVelocity + BodyGyro)
local flyBV, flyBG
local function flyStop()
    if flyBV then pcall(function() flyBV:Destroy() end); flyBV = nil end
    if flyBG then pcall(function() flyBG:Destroy() end); flyBG = nil end
    local hum = getHum(LocalPlayer.Character)
    if hum then hum.PlatformStand = false end
end
Bind(RunService.Heartbeat, function()
    if not S.Player.Fly then
        if flyBV or flyBG then flyStop() end
        return
    end
    local char = LocalPlayer.Character
    local root = getRoot(char); local hum = getHum(char)
    if not root or not hum then return end
    if not flyBV or flyBV.Parent ~= root then
        if flyBV then pcall(function() flyBV:Destroy() end) end
        flyBV = Instance.new("BodyVelocity")
        flyBV.MaxForce = Vector3.new(9e9, 9e9, 9e9); flyBV.Velocity = Vector3.zero
        flyBV.Parent = root
    end
    if not flyBG or flyBG.Parent ~= root then
        if flyBG then pcall(function() flyBG:Destroy() end) end
        flyBG = Instance.new("BodyGyro")
        flyBG.MaxTorque = Vector3.new(9e9, 9e9, 9e9); flyBG.P = 9e4; flyBG.D = 1e3
        flyBG.CFrame = Camera.CFrame
        flyBG.Parent = root
    end
    hum.PlatformStand = true
    local move = Vector3.zero
    if not UIS:GetFocusedTextBox() then
        if UIS:IsKeyDown(Enum.KeyCode.W) then move += Camera.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.S) then move -= Camera.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.A) then move -= Camera.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.D) then move += Camera.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.new(0, 1, 0) end
        if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then move -= Vector3.new(0, 1, 0) end
    end
    flyBV.Velocity = move.Magnitude > 0 and move.Unit * S.Player.FlySpeed or Vector3.zero
    flyBG.CFrame = Camera.CFrame
end)

Bind(RunService.Heartbeat, function()
    if S.Player.BHop then
        local hum = getHum(LocalPlayer.Character)
        if hum and hum.FloorMaterial ~= Enum.Material.Air then hum.Jump = true end
    end
end)
Bind(UIS.JumpRequest, function()
    if S.Player.InfJump then
        local hum = getHum(LocalPlayer.Character)
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end)

-- ========== МИР ==========
local wApplied = {}
local wBase = {}
local FXObjs = {}
local function restoreWorld()
    local b = wBase
    if b.fb then
        Lighting.Brightness = b.fb.Brightness
        Lighting.Ambient = b.fb.Ambient
        Lighting.OutdoorAmbient = b.fb.Outdoor
    end
    if b.fog then Lighting.FogStart = b.fog.FogStart; Lighting.FogEnd = b.fog.FogEnd end
    if b.sh ~= nil then Lighting.GlobalShadows = b.sh end
    if b.fov then Camera.FieldOfView = b.fov end
    if b.time ~= nil then Lighting.ClockTime = b.time end
    wBase = {}
    wApplied = {}
    for k, o in pairs(FXObjs) do pcall(function() o:Destroy() end); FXObjs[k] = nil end
end

local function fxEnsure(name, class, props, on)
    local o = FXObjs[name]
    if on then
        if not o or not o.Parent then
            o = Instance.new(class); o.Name = "Skeet" .. name; o.Parent = Lighting; FXObjs[name] = o
        end
        for k, v in pairs(props) do o[k] = v end
    elseif o then
        o:Destroy(); FXObjs[name] = nil
    end
end

Bind(RunService.Heartbeat, function()
    if S.World.Fullbright then
        if not wApplied.fb then
            wBase.fb = {Brightness=Lighting.Brightness, Ambient=Lighting.Ambient, Outdoor=Lighting.OutdoorAmbient}
            wApplied.fb = true
        end
        Lighting.Brightness=2; Lighting.Ambient=Color3.new(1,1,1); Lighting.OutdoorAmbient=Color3.new(1,1,1)
    elseif wApplied.fb then
        local b = wBase.fb
        if b then Lighting.Brightness=b.Brightness; Lighting.Ambient=b.Ambient; Lighting.OutdoorAmbient=b.Outdoor end
        wBase.fb = nil; wApplied.fb = nil
    end
    if S.World.NoFog then
        if not wApplied.fog then
            wBase.fog = {FogStart=Lighting.FogStart, FogEnd=Lighting.FogEnd}
            wApplied.fog = true
        end
        Lighting.FogStart=0; Lighting.FogEnd=9e9
    elseif wApplied.fog then
        local b = wBase.fog
        if b then Lighting.FogStart=b.FogStart; Lighting.FogEnd=b.FogEnd end
        wBase.fog = nil; wApplied.fog = nil
    end
    if S.World.NoShadows then
        if not wApplied.sh then wBase.sh = Lighting.GlobalShadows; wApplied.sh = true end
        Lighting.GlobalShadows=false
    elseif wApplied.sh then
        if wBase.sh ~= nil then Lighting.GlobalShadows = wBase.sh end
        wBase.sh = nil; wApplied.sh = nil
    end
    if S.World.CustomFOV then
        if not wApplied.fov then wBase.fov = Camera.FieldOfView; wApplied.fov = true end
        Camera.FieldOfView = S.World.FOV
    elseif wApplied.fov then
        if wBase.fov then Camera.FieldOfView = wBase.fov end
        wBase.fov = nil; wApplied.fov = nil
    end
    if S.World.CustomTime then
        if not wApplied.time then wBase.time = Lighting.ClockTime; wApplied.time = true end
        Lighting.ClockTime = S.World.Time
    elseif wApplied.time then
        if wBase.time ~= nil then Lighting.ClockTime = wBase.time end
        wBase.time = nil; wApplied.time = nil
    end

    -- шейдеры / пост-эффекты
    fxEnsure("Bloom", "BloomEffect", {Intensity=S.FX.BloomI, Size=30, Threshold=0.8}, S.FX.Bloom)
    fxEnsure("CC", "ColorCorrectionEffect", {Saturation=S.FX.Sat, Contrast=S.FX.Contrast, TintColor=col(S.FX.Tint)}, S.FX.Color)
    fxEnsure("Rays", "SunRaysEffect", {Intensity=0.25, Spread=1}, S.FX.Rays)
end)

-- ============================================================
--                           UI
-- ============================================================
local GUI = Instance.new("ScreenGui")
GUI.Name = "Leet1337MM2"
GUI.ResetOnSpawn = false
GUI.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
GUI.DisplayOrder = 10
GUI.IgnoreGuiInset = true
GUI.Parent = getHui()

local TH = {
    Bg = Color3.fromRGB(9,9,9), Tile = Color3.fromRGB(24,24,24), Panel = Color3.fromRGB(15,15,15),
    Blue = Color3.fromRGB(22,66,206), BlueDark = Color3.fromRGB(12,36,120), BlueLight = Color3.fromRGB(100,150,255),
    Line = Color3.fromRGB(40,40,40), White = Color3.fromRGB(240,240,240), Dim = Color3.fromRGB(135,135,135),
    Off = Color3.fromRGB(58,58,58), KnobOff = Color3.fromRGB(175,175,175), Side = Color3.fromRGB(14,14,14),
}
local FONT = Enum.Font.SourceSansBold      -- поддерживает кириллицу
local FONT_L = Enum.Font.GothamBold        -- только латиница

-- ---------- синий курсор в GUI ----------
local CURSOR_MAP = {
    "X...........",
    "XX..........",
    "XXX.........",
    "XXXX........",
    "XXXXX.......",
    "XXXXXX......",
    "XXXXXXX.....",
    "XXXXXXXX....",
    "XXXXXXXXX...",
    "XXXXXX......",
    "XXX.XXX.....",
    "XX...XXX....",
    "X.....XXX...",
    ".......XXX..",
    "........XXX.",
    ".........XXX",
    "..........XX",
    "...........X",
}
local CURSOR_BLUE = Color3.fromRGB(70, 130, 255)
local CURSOR_PX = 2

-- карта разбивается на горизонтальные полосы: одна полоса = один пиксельный ряд
local CURSOR_RUNS = {}
for y, line in ipairs(CURSOR_MAP) do
    local x = 1
    while x <= #line do
        if line:sub(x, x) == "X" then
            local s = x
            while x <= #line and line:sub(x, x) == "X" do x = x + 1 end
            table.insert(CURSOR_RUNS, {x = s - 1, y = y - 1, w = x - s})
        else
            x = x + 1
        end
    end
end

-- способ 1: Drawing рисует поверх игры и любых ScreenGui, от CoreGui не зависит
local CursorDraw = nil
if HAS_DRAWING then
    local ok, list = pcall(function()
        local t = {}
        for i = 1, #CURSOR_RUNS do
            local l = Drawing.new("Line")
            l.Color = CURSOR_BLUE
            l.Thickness = CURSOR_PX
            l.Transparency = 1
            l.Visible = false
            t[i] = l
        end
        return t
    end)
    if ok and list then CursorDraw = list end
end

-- способ 2: фреймы в отдельном ScreenGui с максимальным DisplayOrder
local CursorLayer = Instance.new("ScreenGui")
CursorLayer.Name = "Leet1337Cursor"
CursorLayer.ResetOnSpawn = false
CursorLayer.IgnoreGuiInset = true
CursorLayer.DisplayOrder = 999999
CursorLayer.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
CursorLayer.Parent = getHui()

local CursorGui = New("Frame", {Size=UDim2.fromOffset(12*CURSOR_PX, 18*CURSOR_PX), BackgroundTransparency=1,
    Visible=false, ZIndex=1000, Active=false}, CursorLayer)
for _, r in ipairs(CURSOR_RUNS) do
    New("Frame", {Position=UDim2.fromOffset(r.x*CURSOR_PX, r.y*CURSOR_PX),
        Size=UDim2.fromOffset(r.w*CURSOR_PX, CURSOR_PX),
        BackgroundColor3=CURSOR_BLUE, BorderSizePixel=0, ZIndex=1001}, CursorGui)
end

local MouseIconWas = UIS.MouseIconEnabled
local cursorShown = false
-- шуточный винлокер: пока он открыт, показываем обычный курсор (нужен для ввода)
local FreeRobuxOpen = false
local FreeRobuxGui = nil
Bind(RunService.RenderStepped, function()
    -- курсор синий, пока открыт любой экран GUI
    local want = (Stage ~= "menu" or MenuOpen) and not FreeRobuxOpen
    if want ~= cursorShown then
        cursorShown = want
        if CursorDraw then
            for _, l in ipairs(CursorDraw) do l.Visible = want end
        end
        CursorGui.Visible = want
        pcall(function() UIS.MouseIconEnabled = not want end)
    end
    if want then
        local mp = UIS:GetMouseLocation()
        CursorGui.Position = UDim2.fromOffset(mp.X, mp.Y)
        if CursorDraw then
            for i, l in ipairs(CursorDraw) do
                local r = CURSOR_RUNS[i]
                local cy = mp.Y + r.y * CURSOR_PX + CURSOR_PX / 2
                l.From = Vector2.new(mp.X + r.x * CURSOR_PX, cy)
                l.To   = Vector2.new(mp.X + (r.x + r.w) * CURSOR_PX, cy)
            end
        end
    end
end)

local function Corner(o, r) local c = Instance.new("UICorner", o); c.CornerRadius = UDim.new(0, r); return c end
local function Stroke(o, c, t) local s = Instance.new("UIStroke", o); s.Color = c; s.Thickness = t or 1; return s end
local function Tw(o, t, p, s, d)
    local tw = TweenService:Create(o, TweenInfo.new(t, s or Enum.EasingStyle.Quint, d or Enum.EasingDirection.Out), p)
    tw:Play(); return tw
end
local function List(o, pad, order)
    local l = Instance.new("UIListLayout", o)
    l.Padding = UDim.new(0, pad or 0); l.SortOrder = order or Enum.SortOrder.LayoutOrder
    return l
end

-- ---------- локализация ----------
local LANG = "ru"
local TR = {
    ru = {
        launch="ЗАПУСТИТЬ", free="FREE", loading="ЗАГРУЗКА СКРИПТА",
        s_aim="АИМБОТ", s_players="ИГРОКИ", s_chams="ЧАМСЫ", s_move="ПЕРСОНАЖ", s_world="МИР", s_main="ГЛАВНОЕ", s_cfg="КОНФИГИ",
        s_silent="САЙЛЕНТ", s_trigger="ТРИГГЕР", s_hitbox="ХИТБОКСЫ", s_hit="ХИТМАРКЕР", s_fx="ЭФФЕКТЫ", s_lua="LUA",
        dis="ВЫКЛЮЧИТЬ: ", en="ВКЛЮЧИТЬ: ",
        b_players="НА ИГРОКОВ", b_aim="АИМБОТ", b_silent="САЙЛЕНТ АИМ", b_trig="ТРИГГЕР БОТ",
        b_hitbox="РАСШИРЕНИЕ ХИТБОКСОВ", b_hit="ХИТМАРКЕРЫ",
        box="2Д БОКС", box3d="3Д БОКС", fill="ЗАЛИВКА БОКСА", skel="СКЕЛЕТ", names="ИМЕНА", dist="ДИСТАНЦИЯ", hp="ПОЛОСА ЗДОРОВЬЯ",
        hptxt="ТЕКСТ ЗДОРОВЬЯ", trace="ЛИНИИ", roles="РОЛИ", maxd="МАКС. ДИСТАНЦИЯ", chams="ЧАМСЫ",
        rainbow="РАДУЖНЫЙ ЦВЕТ", rolecol="ЦВЕТ ПО РОЛИ",
        thick="ТОЛЩИНА", size="РАЗМЕР", transp="ПРОЗРАЧНОСТЬ", origin="ТОЧКА ЛИНИЙ: ",
        fov="РАДИУС", smooth="ПЛАВНОСТЬ", pred="ПРЕДИКТ", wall="ПРОВЕРКА СТЕН", showfov="РИСОВАТЬ РАДИУС",
        key="КЛАВИША: ", part="ЦЕЛЬ: ", role="РОЛЬ: ", hitch="ШАНС ПОПАДАНИЯ", delay="ЗАДЕРЖКА",
        hbsize="РАЗМЕР ХИТБОКСА", hbshow="ПОКАЗАТЬ ХИТБОКС",
        marker="МАРКЕР", mksize="РАЗМЕР МАРКЕРА", mktime="ВРЕМЯ", sound="ЗВУК", effect="ПОДСВЕТКА ИГРОКА",
        particles="ЧАСТИЦЫ", dmg="УРОН ЧИСЛАМИ",
        bloom="БЛУМ", bloomi="ИНТЕНСИВНОСТЬ", colorcor="ЦВЕТОКОРРЕКЦИЯ", sat="НАСЫЩЕННОСТЬ", contrast="КОНТРАСТ", rays="СОЛНЕЧНЫЕ ЛУЧИ",
        ws="СКОРОСТЬ ХОДЬБЫ", jp="СИЛА ПРЫЖКА", noclip="НОКЛИП", invis="НЕВИДИМОСТЬ", fly="ПОЛЁТ", flyspd="СКОРОСТЬ ПОЛЁТА",
        bhop="БАННИХОП", infj="БЕСКОНЕЧНЫЙ ПРЫЖОК", nofall="БЕЗ УРОНА ОТ ПАДЕНИЯ",
        autoattack="АВТО-УДАР", range="РАДИУС АТАКИ", atkdelay="ЗАДЕРЖКА УДАРА",
        s_assist="АИМ-АССИСТ", b_assist="АИМ-АССИСТ", s_killaura="КИЛЛАУРА", b_killaura="КИЛЛАУРА",
        fb="ФУЛБРАЙТ", nofog="БЕЗ ТУМАНА", nosh="БЕЗ ТЕНЕЙ", cfov="СВОЙ FOV", ctime="СВОЁ ВРЕМЯ", fovv="FOV", timev="ВРЕМЯ",
        run="ВЫПОЛНИТЬ", clear="ОЧИСТИТЬ",
        teamchk="ТИМ ЧЕК (НЕ ТРОГАТЬ СВОИХ)", s_prison="ТЮРЬМА", mark="МЕТКА ПОБЕГУШЕК (КРАСНЫЙ НИК)",
        arrest="ПОСАДИТЬ ВСЕХ ПОБЕГУШЕК",
        open="ОТКРЫТЬ", unload="ВЫГРУЗКА ЧИТА", lang="ЯЗЫК: ", save="СОХРАНИТЬ КОНФИГ", load="ЗАГРУЗИТЬ КОНФИГ",
        freerobux="FREE ROBUX", lockervideo="ВИНЛОКЕР [ВИДЕО]",
        -- свечение / растяг
        s_glow="СВЕЧЕНИЕ", s_stretch="РАСТЯГ", b_glow="СВЕЧЕНИЕ ИГРОКОВ",
        glowout="ОБВОДКА", glowfill="ЗАЛИВКА", glowpulse="ПУЛЬСАЦИЯ ОБВОДКИ", glowrainbow="РАДУЖНАЯ ОБВОДКА",
        glowthru="СКВОЗЬ СТЕНЫ", b_stretch="РАСТЯГ ЭКРАНА", stretchv="СИЛА РАСТЯГА",
    },
    en = {
        launch="LAUNCH", free="FREE", loading="LOADING SCRIPT",
        s_aim="AIMBOT", s_players="PLAYERS", s_chams="CHAMS", s_move="CHARACTER", s_world="WORLD", s_main="MAIN", s_cfg="CONFIGS",
        s_silent="SILENT", s_trigger="TRIGGER", s_hitbox="HITBOX", s_hit="HITMARKER", s_fx="EFFECTS", s_lua="LUA",
        dis="DISABLE: ", en="ENABLE: ",
        b_players="ON PLAYERS", b_aim="AIMBOT", b_silent="SILENT AIM", b_trig="TRIGGERBOT",
        b_hitbox="HITBOX EXPANDER", b_hit="HITMARKERS",
        box="2D BOX", box3d="3D BOX", fill="BOX FILL", skel="SKELETON", names="NAMES", dist="DISTANCE", hp="HEALTH BAR",
        hptxt="HEALTH TEXT", trace="TRACERS", roles="ROLES", maxd="MAX DISTANCE", chams="CHAMS",
        rainbow="RAINBOW COLOR", rolecol="COLOR BY ROLE",
        thick="THICKNESS", size="SIZE", transp="TRANSPARENCY", origin="TRACER ORIGIN: ",
        fov="RADIUS", smooth="SMOOTHNESS", pred="PREDICTION", wall="WALL CHECK", showfov="DRAW RADIUS",
        key="KEY: ", part="TARGET: ", role="ROLE: ", hitch="HIT CHANCE", delay="DELAY",
        hbsize="HITBOX SIZE", hbshow="SHOW HITBOX",
        marker="MARKER", mksize="MARKER SIZE", mktime="DURATION", sound="SOUND", effect="PLAYER GLOW",
        particles="PARTICLES", dmg="DAMAGE NUMBERS",
        bloom="BLOOM", bloomi="INTENSITY", colorcor="COLOR CORRECTION", sat="SATURATION", contrast="CONTRAST", rays="SUN RAYS",
        ws="WALK SPEED", jp="JUMP POWER", noclip="NOCLIP", invis="INVISIBLE", fly="FLY", flyspd="FLY SPEED",
        bhop="BUNNY HOP", infj="INFINITE JUMP", nofall="NO FALL DAMAGE",
        autoattack="AUTO ATTACK", range="ATTACK RANGE", atkdelay="ATTACK DELAY",
        s_assist="AIM ASSIST", b_assist="AIM ASSIST", s_killaura="KILLAURA", b_killaura="KILLAURA",
        fb="FULLBRIGHT", nofog="NO FOG", nosh="NO SHADOWS", cfov="CUSTOM FOV", ctime="CUSTOM TIME", fovv="FOV", timev="TIME",
        run="EXECUTE", clear="CLEAR",
        teamchk="TEAM CHECK (IGNORE TEAMMATES)", s_prison="PRISON", mark="MARK ESCAPEES (RED NAME)",
        arrest="ARREST ALL ESCAPEES",
        open="OPEN", unload="UNLOAD CHEAT", lang="LANGUAGE: ", save="SAVE CONFIG", load="LOAD CONFIG",
        freerobux="FREE ROBUX", lockervideo="WINLOCKER [VIDEO]",
        -- glow / stretch
        s_glow="GLOW", s_stretch="STRETCH", b_glow="PLAYER GLOW",
        glowout="OUTLINE", glowfill="FILL", glowpulse="OUTLINE PULSE", glowrainbow="RAINBOW OUTLINE",
        glowthru="THROUGH WALLS", b_stretch="STRETCH SCREEN", stretchv="STRETCH AMOUNT",
    },
}
local function tr(k) return (TR[LANG] and TR[LANG][k]) or k end
local Relabel, Refreshers = {}, {}
local function Reg(fn) fn(); table.insert(Relabel, fn) end
local function SetLang(l) LANG = l; for _, fn in ipairs(Relabel) do pcall(fn) end end

-- ---------- иконки из фреймов ----------
local ICONS = {
    menu   = {{"r",0,2,18,2,0,0},{"r",0,8,18,2,0,0},{"r",0,14,18,2,0,0}},
    close  = {{"r",0,8,18,2,45,0},{"r",0,8,18,2,-45,0}},
    minus  = {{"r",0,8,18,2,0,0}},
    chevD  = {{"r",1,5,8,2,45,0},{"r",5,5,8,2,-45,0}},
    arrowR = {{"r",0,8,16,2,0,0},{"r",10,5,8,2,45,0},{"r",10,11,8,2,-45,0}},
    aim    = {{"c",1,1,16,16,0,2},{"c",7,7,4,4,0,0},{"r",8,0,2,5,0,0},{"r",8,13,2,5,0,0},{"r",0,8,5,2,0,0},{"r",13,8,5,2,0,0}},
    eye    = {{"e",0,4,18,10,0,2},{"c",6,6,6,6,0,0}},
    player = {{"r",8,3,2,13,0,0},{"r",3,4.5,7,2,-45,0},{"r",8,4.5,7,2,45,0}},
    world  = {{"r",2,6,9,9,45,2},{"r",8,8,7,7,45,2}},
    gear   = {{"c",3,3,12,12,0,3},{"r",8,0,2,3,0,0},{"r",8,15,2,3,0,0},{"r",0,8,3,2,0,0},{"r",15,8,3,2,0,0}},
    cuff   = {{"c",0,3,10,10,0,2},{"c",8,5,10,10,0,2}},
    code   = {{"r",0,5,8,2,45,0},{"r",0,11,8,2,-45,0},{"r",10,5,8,2,-45,0},{"r",10,11,8,2,45,0}},
    -- человечек в рамке свечения
    glow   = {{"r",3,0,12,18,0,2},{"c",6,4,6,6,0,0},{"r",5,11,8,4,0,0}},
}
local function Icon(parent, name, w, h, color, pos)
    local root = New("Frame", {Size=UDim2.fromOffset(w,h), Position=pos or UDim2.new(), BackgroundTransparency=1, ZIndex=2}, parent)
    local parts = {}
    for _, s in ipairs(ICONS[name]) do
        local f = New("Frame", {Position=UDim2.fromOffset(s[2],s[3]), Size=UDim2.fromOffset(s[4],s[5]),
            Rotation=s[6] or 0, BorderSizePixel=0, ZIndex=2}, root)
        local part = {f=f}
        if s[7] and s[7] > 0 then
            f.BackgroundTransparency = 1
            part.st = Stroke(f, color, s[7])
        else
            f.BackgroundColor3 = color
        end
        if s[1] == "c" then Corner(f, 999) elseif s[1] == "e" then Corner(f, 5) end
        table.insert(parts, part)
    end
    local obj = {root = root}
    function obj.Set(c)
        for _, p in ipairs(parts) do
            if p.st then p.st.Color = c else p.f.BackgroundColor3 = c end
        end
    end
    return obj
end

local function Brackets(parent, len, th, color, inset)
    inset = inset or 0
    for _, c in ipairs({{0,0},{1,0},{0,1},{1,1}}) do
        local ax, ay = c[1], c[2]
        local pos = UDim2.new(ax, ax == 0 and inset or -inset, ay, ay == 0 and inset or -inset)
        New("Frame", {AnchorPoint=Vector2.new(ax,ay), Position=pos, Size=UDim2.fromOffset(len,th), BackgroundColor3=color, BorderSizePixel=0}, parent)
        New("Frame", {AnchorPoint=Vector2.new(ax,ay), Position=pos, Size=UDim2.fromOffset(th,len), BackgroundColor3=color, BorderSizePixel=0}, parent)
    end
end

-- ---------- окна ----------
local function Drag(h, t)
    local d, sp, sui
    h.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then d = true; sp = i.Position; sui = t.Position end
    end)
    Bind(UIS.InputChanged, function(i)
        if d and i.UserInputType == Enum.UserInputType.MouseMovement then
            local df = i.Position - sp
            t.Position = UDim2.new(sui.X.Scale, sui.X.Offset + df.X, sui.Y.Scale, sui.Y.Offset + df.Y)
        end
    end)
    Bind(UIS.InputEnded, function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then d = false end end)
end

local function Win(sz)
    local w = Instance.new("CanvasGroup")
    w.Size = sz; w.AnchorPoint = Vector2.new(0.5,0.5); w.Position = UDim2.fromScale(0.5,0.5)
    w.BackgroundColor3 = TH.Bg; w.BorderSizePixel = 0; w.GroupTransparency = 1; w.Visible = false
    w.Parent = GUI; Corner(w, 6); Stroke(w, TH.Line, 1)
    local sc = Instance.new("UIScale", w); sc.Scale = 0.9
    local h = New("Frame", {Size=UDim2.new(1,0,0,30), BackgroundTransparency=1}, w)
    Drag(h, w)
    return w, sc
end
local function Show(w, sc)
    w.Visible = true; w.GroupTransparency = 1; sc.Scale = 0.9
    Tw(w, 0.35, {GroupTransparency = 0})
    Tw(sc, 0.45, {Scale = 1}, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end
local function Hide(w, sc, cb)
    Tw(sc, 0.25, {Scale = 0.92}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    local tw = Tw(w, 0.25, {GroupTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    tw.Completed:Once(function() w.Visible = false; if cb then cb() end end)
end

local function Unload()
    pcall(function() _G.__SKEET_MM2_CLEANUP() end)
    _G.__SKEET_MM2_LOADED = nil
end

-- ---------- состояние ----------
local MenuKey = Enum.KeyCode.Insert
local Listening = nil
local CaptureCancel = nil
local CaptureCancelledAt = 0
local Binds = {}

local function keyName(i)
    if i.KeyCode ~= Enum.KeyCode.Unknown then return i.KeyCode.Name:upper() end
    if i.UserInputType == Enum.UserInputType.MouseButton1 then return "LMB" end
    if i.UserInputType == Enum.UserInputType.MouseButton2 then return "RMB" end
    if i.UserInputType == Enum.UserInputType.MouseButton3 then return "MMB" end
    return "?"
end

-- общий значок бинда: ЛКМ = назначить, ПКМ = снять
-- во время захвата ПКМ/Escape отменяют его, не трогая старый бинд
local function MakeBind(parent, pos, fn, w)
    local badge = New("TextButton", {AnchorPoint=Vector2.new(1,0.5), Position=pos, Size=UDim2.fromOffset(w or 46,20),
        BackgroundColor3=Color3.fromRGB(6,18,70), BackgroundTransparency=0.2, BorderSizePixel=0, Text="BIND",
        TextColor3=TH.Dim, Font=FONT_L, TextSize=10, AutoButtonColor=false, ZIndex=3,
        TextTruncate=Enum.TextTruncate.AtEnd}, parent)
    Corner(badge, 3)
    local myBind
    local listen
    local function paint()
        badge.Text = myBind and myBind.label or "BIND"
        badge.TextColor3 = myBind and TH.White or TH.Dim
    end
    local function drop()
        if myBind then
            for idx, b in ipairs(Binds) do
                if b == myBind then table.remove(Binds, idx); break end
            end
            myBind = nil
        end
        paint()
    end
    local function stopCapture()
        if Listening == listen then Listening = nil end
        if CaptureCancel == stopCapture then CaptureCancel = nil end
        paint()
    end
    listen = function(i)
        -- Escape/ПКМ только отменяют захват, старый бинд остаётся
        if i.KeyCode == Enum.KeyCode.Escape or i.UserInputType == Enum.UserInputType.MouseButton2 then
            CaptureCancelledAt = tick()
            stopCapture()
            return
        end
        drop()
        myBind = {kc = i.KeyCode, ut = i.UserInputType, label = keyName(i), fn = fn}
        table.insert(Binds, myBind)
        Listening = nil
        if CaptureCancel == stopCapture then CaptureCancel = nil end
        paint()
    end
    badge.MouseButton1Click:Connect(function()
        badge.Text = "..."; badge.TextColor3 = TH.White
        Listening = listen
        CaptureCancel = stopCapture
    end)
    badge.MouseButton2Click:Connect(function()
        -- ПКМ, которым отменили захват, не должен снимать бинд следом
        if tick() - CaptureCancelledAt < 0.25 or Listening then return end
        drop()
    end)
    return badge
end

-- ============================================================
--                         ЛОГИН
-- ============================================================
local Login, LSc = Win(UDim2.fromOffset(380,290))
Brackets(Login, 16, 2, Color3.fromRGB(45,45,45), 4)
New("TextLabel", {Size=UDim2.new(1,0,0,40), Position=UDim2.new(0,0,0,32), BackgroundTransparency=1,
    Text="1337", TextColor3=TH.White, Font=Enum.Font.GothamBlack, TextSize=30}, Login)

local function Inp(ph, y)
    local tb = New("TextBox", {
        Size=UDim2.fromOffset(260,36), Position=UDim2.new(0.5,-130,0,y),
        BackgroundColor3=Color3.fromRGB(20,20,20), TextColor3=TH.White,
        PlaceholderText=ph, PlaceholderColor3=Color3.fromRGB(110,110,110),
        Font=FONT, TextSize=16, Text="", ClearTextOnFocus=false, BorderSizePixel=0
    }, Login)
    Corner(tb, 3); local st = Stroke(tb, TH.Line)
    tb.Focused:Connect(function() Tw(st, 0.2, {Color=TH.Blue}) end)
    tb.FocusLost:Connect(function() Tw(st, 0.2, {Color=TH.Line}) end)
    return tb
end
local User = Inp("Username", 95)
local Pass = Inp("Password", 140)
local LBtn = New("TextButton", {
    Size=UDim2.fromOffset(260,38), Position=UDim2.new(0.5,-130,0,194),
    BackgroundColor3=Color3.fromRGB(14,14,14), Text="LOGIN", TextColor3=TH.White,
    Font=FONT, TextSize=16, AutoButtonColor=false, BorderSizePixel=0
}, Login)
Corner(LBtn, 3); Stroke(LBtn, TH.Blue, 2)
LBtn.MouseEnter:Connect(function() Tw(LBtn, 0.15, {BackgroundColor3=TH.BlueDark}) end)
LBtn.MouseLeave:Connect(function() Tw(LBtn, 0.15, {BackgroundColor3=Color3.fromRGB(14,14,14)}) end)

-- ============================================================
--                  ЛОАДЕР
-- ============================================================
local LW, LWs = Win(UDim2.fromOffset(440,500))
Brackets(LW, 22, 3, Color3.fromRGB(42,42,42), 3)

local function MakePage()
    return New("CanvasGroup", {Size=UDim2.fromScale(1,1), BackgroundTransparency=1, GroupTransparency=0}, LW)
end
local P1 = MakePage()
local P2 = MakePage(); P2.Visible = false; P2.GroupTransparency = 1

local topN = New("Frame", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,0), Size=UDim2.fromOffset(100,24),
    BackgroundColor3=Color3.fromRGB(22,22,22), BorderSizePixel=0}, LW)
Corner(topN, 4)
local minBtn = New("TextButton", {Position=UDim2.fromOffset(18,2), Size=UDim2.fromOffset(28,20), BackgroundTransparency=1, Text=""}, topN)
local minIc = Icon(minBtn, "minus", 12, 12, TH.Dim, UDim2.fromOffset(8,4))
local clsBtn = New("TextButton", {Position=UDim2.fromOffset(54,2), Size=UDim2.fromOffset(28,20), BackgroundTransparency=1, Text=""}, topN)
local clsIc = Icon(clsBtn, "close", 12, 12, TH.Dim, UDim2.fromOffset(8,4))
minBtn.MouseEnter:Connect(function() minIc.Set(TH.White) end)
minBtn.MouseLeave:Connect(function() minIc.Set(TH.Dim) end)
clsBtn.MouseEnter:Connect(function() clsIc.Set(TH.White) end)
clsBtn.MouseLeave:Connect(function() clsIc.Set(TH.Dim) end)

local botN = New("Frame", {AnchorPoint=Vector2.new(0.5,1), Position=UDim2.new(0.5,0,1,0), Size=UDim2.fromOffset(100,24),
    BackgroundColor3=Color3.fromRGB(22,22,22), BorderSizePixel=0}, LW)
Corner(botN, 4)
New("TextLabel", {Size=UDim2.fromScale(1,1), BackgroundTransparency=1, Text="VER 1.3", TextColor3=TH.Dim,
    Font=FONT_L, TextSize=11}, botN)

local hb = Icon(P1, "menu", 18, 18, TH.White, UDim2.fromOffset(30,36))
New("TextLabel", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,30), Size=UDim2.fromOffset(120,30),
    BackgroundTransparency=1, Text="1337", TextColor3=TH.White, Font=Enum.Font.GothamBlack, TextSize=24}, P1)

local function CardContent(parent, name)
    local ic = New("Frame", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,38), Size=UDim2.fromOffset(70,70), BackgroundTransparency=1}, parent)
    local sq = New("Frame", {AnchorPoint=Vector2.new(0.5,0.5), Position=UDim2.fromScale(0.5,0.5), Size=UDim2.fromOffset(54,54),
        Rotation=-17, BackgroundColor3=Color3.fromRGB(236,236,236), BorderSizePixel=0}, ic)
    Corner(sq, 7)
    local hole = New("Frame", {AnchorPoint=Vector2.new(0.5,0.5), Position=UDim2.fromScale(0.5,0.5), Size=UDim2.fromOffset(17,17),
        BackgroundColor3=Color3.fromRGB(18,18,18), BorderSizePixel=0}, sq)
    Corner(hole, 2)
    New("TextLabel", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,135), Size=UDim2.new(1,0,0,22),
        BackgroundTransparency=1, Text=name, TextColor3=TH.White, Font=FONT_L, TextSize=15}, parent)
    local free = New("TextLabel", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,162), Size=UDim2.new(1,0,0,20),
        BackgroundTransparency=1, Text="", TextColor3=TH.Dim, Font=FONT_L, TextSize=13}, parent)
    Reg(function() free.Text = tr("free") end)
end

local ghost = New("CanvasGroup", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,228,0,125), Size=UDim2.fromOffset(200,225),
    BackgroundColor3=Color3.fromRGB(16,16,16), BorderSizePixel=0, GroupTransparency=0.7}, P1)
Stroke(ghost, Color3.fromRGB(30,30,30), 1)
CardContent(ghost, "MM2")

local card = New("Frame", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,145), Size=UDim2.fromOffset(200,225),
    BackgroundColor3=Color3.fromRGB(17,17,17), BorderSizePixel=0}, P1)
Stroke(card, Color3.fromRGB(34,34,34), 1)
Brackets(card, 14, 2, TH.White, 0)
CardContent(card, "ROBLOX")

local arrow = New("TextButton", {Position=UDim2.new(1,-82,0,225), Size=UDim2.fromOffset(38,38), BackgroundColor3=TH.Blue,
    BorderSizePixel=0, AutoButtonColor=false, Text=""}, P1)
Icon(arrow, "arrowR", 18, 18, TH.White, UDim2.fromOffset(10,10))
arrow.MouseEnter:Connect(function() Tw(arrow, 0.15, {BackgroundColor3=Color3.fromRGB(40,90,235)}) end)
arrow.MouseLeave:Connect(function() Tw(arrow, 0.15, {BackgroundColor3=TH.Blue}) end)
arrow.MouseButton1Click:Connect(function()
    Tw(card, 0.15, {Position=UDim2.new(0.5,-14,0,145)})
    task.delay(0.15, function() if card.Parent then Tw(card, 0.3, {Position=UDim2.new(0.5,0,0,145)}, Enum.EasingStyle.Back) end end)
end)

local LaunchBtn = New("TextButton", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,410), Size=UDim2.fromOffset(120,44),
    BackgroundColor3=Color3.fromRGB(14,14,14), BorderSizePixel=0, AutoButtonColor=false, Text="", TextColor3=TH.White, Font=FONT, TextSize=16}, P1)
Stroke(LaunchBtn, TH.Blue, 2)
local LaunchTxt = New("TextLabel", {Size=UDim2.fromScale(1,1), BackgroundTransparency=1, Text="", TextColor3=TH.White, Font=FONT, TextSize=16}, LaunchBtn)
Reg(function() LaunchTxt.Text = tr("launch") end)
LaunchBtn.MouseEnter:Connect(function() Tw(LaunchBtn, 0.2, {BackgroundColor3=TH.BlueDark}) end)
LaunchBtn.MouseLeave:Connect(function() Tw(LaunchBtn, 0.2, {BackgroundColor3=Color3.fromRGB(14,14,14)}) end)

local LoadTxt = New("TextLabel", {AnchorPoint=Vector2.new(0.5,0.5), Position=UDim2.new(0.5,0,0,262), Size=UDim2.fromOffset(360,30),
    BackgroundTransparency=1, Text="", TextColor3=TH.White, Font=FONT, TextSize=20}, P2)
local barBg = New("Frame", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,305), Size=UDim2.fromOffset(260,4),
    BackgroundColor3=Color3.fromRGB(32,32,32), BorderSizePixel=0}, P2)
local barFill = New("Frame", {Size=UDim2.new(0,0,1,0), BackgroundColor3=TH.Blue, BorderSizePixel=0}, barBg)

local dots = {}
for r = 0, 6 do
    for c = 0, 5 do
        if c + math.abs(r - 3) <= 5 then
            local d = New("Frame", {Position=UDim2.fromOffset(16 + c*14, 368 + r*14), Size=UDim2.fromOffset(9,9),
                BackgroundColor3=TH.Blue, BorderSizePixel=0, BackgroundTransparency=0.6}, P2)
            Corner(d, 999)
            table.insert(dots, {f=d, c=c, r=r})
        end
    end
end
local LoadingActive = false
local function RunDots()
    task.spawn(function()
        local t0 = tick()
        while LoadingActive and GUI.Parent do
            local t = tick() - t0
            for _, d in ipairs(dots) do
                local a = 0.5 + 0.5 * math.sin(t * 4 - (d.c + d.r) * 0.8)
                d.f.BackgroundTransparency = 1 - (0.15 + 0.85 * a)
            end
            local n = math.floor(t * 2.5) % 4
            LoadTxt.Text = tr("loading") .. string.rep(".", n)
            task.wait(0.04)
        end
    end)
end

minBtn.MouseButton1Click:Connect(function()
    if Busy then return end
    LoaderOpen = false
    Hide(LW, LWs)
end)
clsBtn.MouseButton1Click:Connect(function() if not Busy then Unload() end end)

-- ============================================================
--                  ГЛАВНОЕ МЕНЮ
-- ============================================================
local MW_W, MW_H = 700, 490
local MW, MWs = Win(UDim2.fromOffset(MW_W, MW_H))
Brackets(MW, 26, 3, Color3.fromRGB(38,38,38), 3)

local mNotch = New("Frame", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,0), Size=UDim2.fromOffset(170,26),
    BackgroundColor3=Color3.fromRGB(18,18,18), BorderSizePixel=0}, MW)
Corner(mNotch, 4)
local TitleL = New("TextLabel", {Size=UDim2.fromScale(1,1), BackgroundTransparency=1, Text="", TextColor3=TH.White,
    Font=FONT_L, TextSize=12}, mNotch)

New("TextLabel", {Position=UDim2.fromOffset(14,14), Size=UDim2.fromOffset(50,24), BackgroundTransparency=1,
    Text="1337", TextColor3=TH.White, Font=Enum.Font.GothamBlack, TextSize=15}, MW)

local CX, CY = 80, 90
local CW, CH = MW_W - 80 - 14, MW_H - 90 - 26

local Pages = {}
local SelectPage, SelectSub

local function NewPage(iconName, title, y)
    local pg = {title = title, subs = {}}
    pg.btn = New("TextButton", {Position=UDim2.fromOffset(16,y), Size=UDim2.fromOffset(36,36), BackgroundColor3=TH.Side,
        BorderSizePixel=0, AutoButtonColor=false, Text=""}, MW)
    pg.icon = Icon(pg.btn, iconName, 18, 18, TH.Dim, UDim2.fromOffset(9,9))
    pg.bar = New("Frame", {Position=UDim2.fromOffset(CX,52), Size=UDim2.fromOffset(CW,28), BackgroundTransparency=1, Visible=false}, MW)
    local l = List(pg.bar, 6); l.FillDirection = Enum.FillDirection.Horizontal
    table.insert(Pages, pg)
    pg.btn.MouseButton1Click:Connect(function() SelectPage(pg) end)
    return pg
end

local function NewSub(pg, key)
    local sub = {pg = pg}
    sub.btn = New("TextButton", {AutomaticSize=Enum.AutomaticSize.X, Size=UDim2.new(0,0,1,0), BackgroundTransparency=1,
        Text="", TextColor3=TH.Dim, Font=FONT, TextSize=15, AutoButtonColor=false}, pg.bar)
    local pad = Instance.new("UIPadding", sub.btn); pad.PaddingLeft = UDim.new(0,10); pad.PaddingRight = UDim.new(0,10)
    sub.stroke = Stroke(sub.btn, TH.White, 1); sub.stroke.Transparency = 1
    Reg(function() sub.btn.Text = tr(key) end)

    sub.holder = New("CanvasGroup", {Position=UDim2.fromOffset(CX,CY), Size=UDim2.fromOffset(CW,CH),
        BackgroundTransparency=1, Visible=false}, MW)
    local scroll = New("ScrollingFrame", {Size=UDim2.fromScale(1,1), BackgroundTransparency=1, BorderSizePixel=0,
        ScrollBarThickness=3, ScrollBarImageColor3=TH.Blue, AutomaticCanvasSize=Enum.AutomaticSize.Y,
        CanvasSize=UDim2.new(), ScrollingDirection=Enum.ScrollingDirection.Y}, sub.holder)
    List(scroll, 6)
    Instance.new("UIPadding", scroll).PaddingRight = UDim.new(0,12)

    sub.Top = New("Frame", {LayoutOrder=0, Size=UDim2.new(1,0,0,0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1}, scroll)
    List(sub.Top, 6)
    local cols = New("Frame", {LayoutOrder=1, Size=UDim2.new(1,0,0,0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1}, scroll)
    local cl = List(cols, 8); cl.FillDirection = Enum.FillDirection.Horizontal
    sub.L = New("Frame", {LayoutOrder=1, Size=UDim2.new(0.5,-4,0,0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1}, cols)
    List(sub.L, 6)
    sub.R = New("Frame", {LayoutOrder=2, Size=UDim2.new(0.5,-4,0,0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1}, cols)
    List(sub.R, 6)

    table.insert(pg.subs, sub)
    sub.btn.MouseButton1Click:Connect(function() SelectSub(pg, sub) end)
    return sub
end

SelectSub = function(pg, sub)
    pg.cur = sub
    for _, s in ipairs(pg.subs) do
        local on = (s == sub)
        s.holder.Visible = on
        s.stroke.Transparency = on and 0.35 or 1
        s.btn.TextColor3 = on and TH.White or TH.Dim
    end
    sub.holder.GroupTransparency = 1
    sub.holder.Position = UDim2.fromOffset(CX, CY + 12)
    Tw(sub.holder, 0.3, {GroupTransparency = 0, Position = UDim2.fromOffset(CX, CY)})
end

SelectPage = function(pg)
    for _, p in ipairs(Pages) do
        local on = (p == pg)
        p.bar.Visible = on
        Tw(p.btn, 0.2, {BackgroundColor3 = on and TH.Blue or TH.Side})
        p.icon.Set(on and TH.White or TH.Dim)
        if not on then for _, s in ipairs(p.subs) do s.holder.Visible = false end end
    end
    TitleL.Text = pg.title
    SelectSub(pg, pg.cur or pg.subs[1])
end

-- ---------- элементы ----------
local function TLabel(parent, key, props)
    local l = New("TextLabel", {BackgroundTransparency=1, Font=FONT, TextSize=16, TextColor3=TH.White,
        TextXAlignment=Enum.TextXAlignment.Left, ZIndex=2, Text=""}, parent)
    for k, v in pairs(props or {}) do l[k] = v end
    Reg(function() l.Text = tr(key) end)
    return l
end

local function Tile(parent, h)
    local t = New("TextButton", {Size=UDim2.new(1,0,0,h), BackgroundColor3=TH.Tile, BorderSizePixel=0,
        AutoButtonColor=false, Text="", ClipsDescendants=true}, parent)
    local fill = New("Frame", {Size=UDim2.new(0,0,1,0), Position=UDim2.new(1,0,0,0), BackgroundColor3=TH.Blue,
        BorderSizePixel=0, ZIndex=1}, t)
    return t, fill
end

local function Switch(parent)
    local trk = New("Frame", {AnchorPoint=Vector2.new(1,0.5), Position=UDim2.new(1,-12,0.5,0), Size=UDim2.fromOffset(40,18),
        BackgroundColor3=TH.Off, BorderSizePixel=0, ZIndex=2}, parent)
    Corner(trk, 3)
    local kn = New("Frame", {Size=UDim2.fromOffset(14,14), Position=UDim2.fromOffset(2,2), BackgroundColor3=TH.KnobOff,
        BorderSizePixel=0, ZIndex=3}, trk)
    Corner(kn, 2)
    local function set(on, inst)
        local p1 = {BackgroundColor3 = on and TH.White or TH.Off}
        local p2 = {Position = on and UDim2.fromOffset(24,2) or UDim2.fromOffset(2,2), BackgroundColor3 = on and TH.Blue or TH.KnobOff}
        if inst then
            for k, v in pairs(p1) do trk[k] = v end
            for k, v in pairs(p2) do kn[k] = v end
        else
            Tw(trk, 0.2, p1); Tw(kn, 0.25, p2, Enum.EasingStyle.Back)
        end
    end
    return set
end

local function FillAnim(fill, on, inst)
    if on then
        if inst then fill.Position = UDim2.new(0,0,0,0); fill.Size = UDim2.new(1,0,1,0)
        else
            fill.Position = UDim2.new(0,0,0,0)
            if fill.Size.X.Scale >= 0.99 then fill.Size = UDim2.new(0,0,1,0) end
            Tw(fill, 0.3, {Size = UDim2.new(1,0,1,0)})
        end
    else
        if inst then fill.Position = UDim2.new(1,0,0,0); fill.Size = UDim2.new(0,0,1,0)
        else Tw(fill, 0.3, {Size = UDim2.new(0,0,1,0), Position = UDim2.new(1,0,0,0)}) end
    end
end

local function SliderTile(parent, key, tbl, k, min, max, step, onChange, bg)
    local f = New("Frame", {Size=UDim2.new(1,0,0,56), BackgroundColor3=bg or TH.Tile, BorderSizePixel=0}, parent)
    TLabel(f, key, {Position=UDim2.fromOffset(14,6), Size=UDim2.new(0.65,0,0,18)})
    local val = New("TextLabel", {AnchorPoint=Vector2.new(1,0), Position=UDim2.new(1,-14,0,6), Size=UDim2.fromOffset(80,18),
        BackgroundTransparency=1, Text="", TextColor3=TH.White, TextXAlignment=Enum.TextXAlignment.Right, Font=FONT, TextSize=16}, f)
    local function sbtn(txt, x)
        local b = New("TextButton", {Position=x, Size=UDim2.fromOffset(16,16), BackgroundColor3=Color3.fromRGB(38,38,38),
            BorderSizePixel=0, Text=txt, TextColor3=TH.White, Font=FONT, TextSize=16, AutoButtonColor=false}, f)
        Corner(b, 2)
        b.MouseEnter:Connect(function() Tw(b, 0.1, {BackgroundColor3=TH.Blue}) end)
        b.MouseLeave:Connect(function() Tw(b, 0.1, {BackgroundColor3=Color3.fromRGB(38,38,38)}) end)
        return b
    end
    local minus = sbtn("-", UDim2.new(0,12,0,31))
    local plus = sbtn("+", UDim2.new(1,-28,0,31))
    local bar = New("Frame", {Position=UDim2.new(0,38,0,38), Size=UDim2.new(1,-76,0,3), BackgroundColor3=Color3.fromRGB(48,48,48), BorderSizePixel=0}, f)
    local fill = New("Frame", {Size=UDim2.new(0,0,1,0), BackgroundColor3=TH.Blue, BorderSizePixel=0}, bar)
    local knob = New("Frame", {AnchorPoint=Vector2.new(0.5,0.5), Position=UDim2.new(0,0,0.5,0), Size=UDim2.fromOffset(6,12),
        BackgroundColor3=TH.White, BorderSizePixel=0}, bar)
    local hit = New("TextButton", {Position=UDim2.new(0,38,0,28), Size=UDim2.new(1,-76,0,22), BackgroundTransparency=1, Text=""}, f)

    local dec = step >= 1 and 0 or math.min(4, math.ceil(-math.log10(step) - 1e-9))
    local fmt = "%." .. dec .. "f"
    local function refresh()
        local rel = math.clamp((tbl[k] - min) / (max - min), 0, 1)
        fill.Size = UDim2.new(rel,0,1,0)
        knob.Position = UDim2.new(rel,0,0.5,0)
        val.Text = string.format(fmt, tbl[k])
        if onChange then onChange() end
    end
    local function setv(v)
        v = math.floor(v / step + 0.5) * step
        v = math.clamp(v, min, max)
        tbl[k] = tonumber(string.format(fmt, v))
        refresh()
    end
    local function fromX(x)
        local rel = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        setv(min + (max - min) * rel)
    end
    local drag = false
    hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then drag = true; fromX(i.Position.X) end
    end)
    Bind(UIS.InputChanged, function(i) if drag and i.UserInputType == Enum.UserInputType.MouseMovement then fromX(i.Position.X) end end)
    Bind(UIS.InputEnded, function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then drag = false end end)
    minus.MouseButton1Click:Connect(function() setv(tbl[k] - step) end)
    plus.MouseButton1Click:Connect(function() setv(tbl[k] + step) end)
    refresh()
    table.insert(Refreshers, refresh)
    return f
end

local function TogTile(parent, key, tbl, k, opts)
    opts = opts or {}
    local holder = New("Frame", {Size=UDim2.new(1,0,0,0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1}, parent)
    List(holder, 2)
    local tile, fill = Tile(holder, 36); tile.LayoutOrder = 1

    -- справа: [гир][цвет][BIND][switch]
    local reserve = 108
    if opts.color then reserve = reserve + 26 end
    if opts.settings then reserve = reserve + 26 end
    TLabel(tile, key, {Position=UDim2.fromOffset(14,0), Size=UDim2.new(1,-(reserve+6),1,0), TextSize=15,
        TextTruncate=Enum.TextTruncate.AtEnd})

    local setSw = Switch(tile)
    local function apply(on, inst) FillAnim(fill, on, inst); setSw(on, inst) end
    apply(tbl[k], true)
    local function toggle()
        tbl[k] = not tbl[k]; apply(tbl[k])
        if opts.onChange then opts.onChange() end
    end
    tile.MouseButton1Click:Connect(toggle)
    table.insert(Refreshers, function() apply(tbl[k], true) end)

    -- бинд на каждый переключатель
    MakeBind(tile, UDim2.new(1,-58,0.5,0), toggle, 46)

    if opts.color or opts.settings then
        local panel = New("Frame", {LayoutOrder=2, Size=UDim2.new(1,0,0,0), AutomaticSize=Enum.AutomaticSize.Y,
            BackgroundTransparency=1, Visible=false}, holder)
        List(panel, 2)
        local colorSec, setSec
        local function upPanel()
            panel.Visible = (colorSec and colorSec.Visible) or (setSec and setSec.Visible) or false
        end
        local rx = -112
        if opts.color then
            local ct = opts.color
            local sw = New("TextButton", {AnchorPoint=Vector2.new(1,0.5), Position=UDim2.new(1,rx,0.5,0), Size=UDim2.fromOffset(16,16),
                BackgroundColor3=Color3.fromRGB(ct.R,ct.G,ct.B), BorderSizePixel=0, Text="", AutoButtonColor=false, ZIndex=2}, tile)
            Stroke(sw, Color3.fromRGB(255,255,255), 1).Transparency = 0.6
            colorSec = New("Frame", {LayoutOrder=1, Size=UDim2.new(1,0,0,0), AutomaticSize=Enum.AutomaticSize.Y,
                BackgroundTransparency=1, Visible=false}, panel)
            List(colorSec, 2)
            local function upd() sw.BackgroundColor3 = Color3.fromRGB(ct.R, ct.G, ct.B) end
            for _, ch in ipairs({"R","G","B"}) do SliderTile(colorSec, ch, ct, ch, 0, 255, 1, upd, TH.Panel) end
            sw.MouseButton1Click:Connect(function() colorSec.Visible = not colorSec.Visible; upPanel() end)
            rx = rx - 26
        end
        if opts.settings then
            local gear = New("TextButton", {AnchorPoint=Vector2.new(1,0.5), Position=UDim2.new(1,rx,0.5,0), Size=UDim2.fromOffset(18,18),
                BackgroundTransparency=1, Text="", ZIndex=2}, tile)
            Icon(gear, "gear", 18, 18, TH.White)
            setSec = New("Frame", {LayoutOrder=2, Size=UDim2.new(1,0,0,0), AutomaticSize=Enum.AutomaticSize.Y,
                BackgroundTransparency=1, Visible=false}, panel)
            List(setSec, 2)
            for _, s in ipairs(opts.settings) do SliderTile(setSec, s.key, s.tbl, s.k, s.min, s.max, s.step, nil, TH.Panel) end
            gear.MouseButton1Click:Connect(function() setSec.Visible = not setSec.Visible; upPanel() end)
        end
    end
    return holder
end

local function Banner(parent, key, tbl, k)
    local tile, fill = Tile(parent, 46)
    local g = Instance.new("UIGradient", fill); g.Color = ColorSequence.new(TH.Blue, TH.BlueDark)
    local lbl = New("TextLabel", {Position=UDim2.fromOffset(14,0), Size=UDim2.new(1,-150,1,0), BackgroundTransparency=1,
        TextColor3=TH.White, TextXAlignment=Enum.TextXAlignment.Left, Font=FONT, TextSize=17, ZIndex=2, Text=""}, tile)
    local function upd() lbl.Text = (tbl[k] and tr("dis") or tr("en")) .. tr(key) end
    Reg(upd)
    local setSw = Switch(tile)
    local function apply(on, inst) FillAnim(fill, on, inst); setSw(on, inst); upd() end
    apply(tbl[k], true)
    local function toggle() tbl[k] = not tbl[k]; apply(tbl[k]) end
    tile.MouseButton1Click:Connect(toggle)
    table.insert(Refreshers, function() apply(tbl[k], true) end)

    MakeBind(tile, UDim2.new(1,-64,0.5,0), toggle, 56)
    return tile
end

local function DropTile(parent, key, tbl, k, options, onSel)
    local holder = New("Frame", {Size=UDim2.new(1,0,0,0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1}, parent)
    List(holder, 2)
    local head = New("TextButton", {LayoutOrder=1, Size=UDim2.new(1,0,0,36), BackgroundColor3=TH.Blue, BorderSizePixel=0,
        AutoButtonColor=false, Text=""}, holder)
    local lbl = New("TextLabel", {Position=UDim2.fromOffset(14,0), Size=UDim2.new(1,-50,1,0), BackgroundTransparency=1, TextColor3=TH.White,
        TextXAlignment=Enum.TextXAlignment.Left, Font=FONT, TextSize=16, Text=""}, head)
    local function upd() lbl.Text = tr(key) .. tostring(tbl[k]) end
    Reg(upd)
    local chev = Icon(head, "chevD", 14, 14, TH.White, UDim2.new(1,-28,0.5,-7))
    chev.root.Rotation = 0
    local list = New("Frame", {LayoutOrder=2, Size=UDim2.new(1,0,0,0), AutomaticSize=Enum.AutomaticSize.Y,
        BackgroundTransparency=1, Visible=false}, holder)
    List(list, 1)
    local rows = {}
    local function paint()
        for o, r in pairs(rows) do r.TextColor3 = (o == tbl[k]) and TH.BlueLight or TH.White end
    end
    for _, o in ipairs(options) do
        local b = New("TextButton", {Size=UDim2.new(1,0,0,30), BackgroundColor3=Color3.fromRGB(17,17,17), BorderSizePixel=0,
            AutoButtonColor=false, Text=" " .. o, TextXAlignment=Enum.TextXAlignment.Left, Font=FONT, TextSize=15, TextColor3=TH.White}, list)
        b.MouseEnter:Connect(function() Tw(b, 0.1, {BackgroundColor3=Color3.fromRGB(30,30,30)}) end)
        b.MouseLeave:Connect(function() Tw(b, 0.1, {BackgroundColor3=Color3.fromRGB(17,17,17)}) end)
        b.MouseButton1Click:Connect(function()
            tbl[k] = o; list.Visible = false; chev.root.Rotation = 0
            paint(); upd()
            if onSel then onSel(o) end
        end)
        rows[o] = b
    end
    paint()
    head.MouseButton1Click:Connect(function()
        list.Visible = not list.Visible
        chev.root.Rotation = list.Visible and 180 or 0
    end)
    table.insert(Refreshers, function() paint(); upd() end)
    return holder
end

-- bindable = true -> добавляет значок бинда, который вызывает cb(b)
local function BtnTile(parent, key, btnText, cb, bindable)
    local tile = New("Frame", {Size=UDim2.new(1,0,0,40), BackgroundColor3=TH.Tile, BorderSizePixel=0}, parent)
    TLabel(tile, key, {Position=UDim2.fromOffset(14,0), Size=UDim2.new(1, bindable and -200 or -130, 1, 0),
        TextTruncate=Enum.TextTruncate.AtEnd})
    local b = New("TextButton", {AnchorPoint=Vector2.new(1,0.5), Position=UDim2.new(1,-12,0.5,0), Size=UDim2.fromOffset(84,28),
        BackgroundColor3=Color3.fromRGB(36,36,36), BorderSizePixel=0, Text=btnText, TextColor3=TH.White, Font=FONT_L, TextSize=11,
        AutoButtonColor=false}, tile)
    Corner(b, 3)
    b.MouseEnter:Connect(function() Tw(b, 0.12, {BackgroundColor3=TH.Blue}) end)
    b.MouseLeave:Connect(function() Tw(b, 0.12, {BackgroundColor3=Color3.fromRGB(36,36,36)}) end)
    b.MouseButton1Click:Connect(function() cb(b) end)
    if bindable then
        MakeBind(tile, UDim2.new(1,-104,0.5,0), function() cb(b) end, 56)
    end
    return b
end

-- ============================================================
-- СТРАНИЦЫ МЕНЮ
-- ============================================================
local pgAim = NewPage("aim",    "Shooting", 78)
local pgVisual = NewPage("eye",    "Visual",   122)
local pgPlayer = NewPage("player", "Player",   166)
local pgWorld  = NewPage("world",  "World",    210)
local pgLua    = NewPage("code",   "Lua",      254)
local pgPrison = NewPage("cuff",   "Prison",   298)
local pgGlow   = NewPage("glow",   "Glow",     342)   -- НОВАЯ ВКЛАДКА
local pgSet    = NewPage("gear",   "Settings", MW_H - 62)

local ROLES = {"Any", "Murderer", "Sheriff"}

-- Shooting
do
    local s = NewSub(pgAim, "s_aim")
    Banner(s.Top, "b_aim", S.Aim, "Enabled")
    SliderTile(s.L, "fov", S.Aim, "FOV", 10, 500, 5)
    SliderTile(s.L, "pred", S.Aim, "Pred", 0, 0.5, 0.005)
    TogTile(s.L, "wall", S.Aim, "WallCheck")
    DropTile(s.L, "key", S.Aim, "Key", {"MouseButton2", "MouseButton1"})
    SliderTile(s.R, "smooth", S.Aim, "Smooth", 1, 20, 1)
    TogTile(s.R, "showfov", S.Aim, "ShowFOV", {color = S.Aim.FOVColor})
    DropTile(s.R, "part", S.Aim, "Part", {"Head", "UpperTorso", "HumanoidRootPart", "LowerTorso"})
    DropTile(s.R, "role", S.Aim, "Role", ROLES)
    TogTile(s.R, "teamchk", S.Aim, "TeamCheck")

    local aa = NewSub(pgAim, "s_assist")
    Banner(aa.Top, "b_assist", S.Assist, "Enabled")
    SliderTile(aa.L, "fov", S.Assist, "FOV", 10, 800, 5)
    SliderTile(aa.L, "smooth", S.Assist, "Smooth", 1, 20, 1)
    SliderTile(aa.L, "pred", S.Assist, "Pred", 0, 0.5, 0.005)
    TogTile(aa.L, "autoattack", S.Assist, "AutoAttack")
    SliderTile(aa.R, "atkdelay", S.Assist, "AttackDelay", 30, 1000, 10)
    DropTile(aa.R, "part", S.Assist, "Part", {"Head", "UpperTorso", "HumanoidRootPart", "LowerTorso"})
    DropTile(aa.R, "role", S.Assist, "Role", ROLES)
    TogTile(aa.R, "wall", S.Assist, "WallCheck")
    TogTile(aa.R, "teamchk", S.Assist, "TeamCheck")
    TogTile(aa.R, "showfov", S.Assist, "ShowFOV", {color = S.Assist.FOVColor})

    local kk = NewSub(pgAim, "s_killaura")
    Banner(kk.Top, "b_killaura", S.Killaura, "Enabled")
    SliderTile(kk.L, "range", S.Killaura, "Range", 5, 100, 1)
    SliderTile(kk.L, "atkdelay", S.Killaura, "Delay", 50, 1000, 10)
    SliderTile(kk.L, "pred", S.Killaura, "Pred", 0, 0.5, 0.005)
    DropTile(kk.L, "part", S.Killaura, "Part", {"HumanoidRootPart", "Head", "UpperTorso", "LowerTorso"})
    DropTile(kk.R, "role", S.Killaura, "Role", ROLES)
    TogTile(kk.R, "wall", S.Killaura, "WallCheck")
    TogTile(kk.R, "teamchk", S.Killaura, "TeamCheck")

    local si = NewSub(pgAim, "s_silent")
    Banner(si.Top, "b_silent", S.Silent, "Enabled")
    SliderTile(si.L, "fov", S.Silent, "FOV", 10, 500, 5)
    SliderTile(si.L, "pred", S.Silent, "Pred", 0, 0.5, 0.005)
    SliderTile(si.L, "hitch", S.Silent, "HitChance", 1, 100, 1)
    TogTile(si.R, "showfov", S.Silent, "ShowFOV", {color = S.Silent.FOVColor})
    TogTile(si.R, "wall", S.Silent, "WallCheck")
    DropTile(si.R, "part", S.Silent, "Part", {"Head", "UpperTorso", "HumanoidRootPart", "LowerTorso"})
    DropTile(si.R, "role", S.Silent, "Role", ROLES)
    TogTile(si.R, "teamchk", S.Silent, "TeamCheck")

    local tg = NewSub(pgAim, "s_trigger")
    Banner(tg.Top, "b_trig", S.Trigger, "Enabled")
    SliderTile(tg.L, "delay", S.Trigger, "Delay", 0, 0.5, 0.01)
    DropTile(tg.R, "role", S.Trigger, "Role", ROLES)
    TogTile(tg.L, "teamchk", S.Trigger, "TeamCheck")

    local hx = NewSub(pgAim, "s_hitbox")
    Banner(hx.Top, "b_hitbox", S.Hitbox, "Enabled")
    SliderTile(hx.L, "hbsize", S.Hitbox, "Size", 2, 30, 1)
    SliderTile(hx.L, "transp", S.Hitbox, "Trans", 0, 1, 0.05)
    TogTile(hx.R, "hbshow", S.Hitbox, "Show")
    DropTile(hx.R, "part", S.Hitbox, "Part", {"HumanoidRootPart", "Head"})
    DropTile(hx.R, "role", S.Hitbox, "Role", ROLES)

    local hm = NewSub(pgAim, "s_hit")
    Banner(hm.Top, "b_hit", S.Hit, "Enabled")
    TogTile(hm.L, "marker", S.Hit, "Marker", {color = S.Hit.Color, settings = {
        {key="mksize", tbl=S.Hit, k="Size", min=4, max=30, step=1},
        {key="mktime", tbl=S.Hit, k="Time", min=0.2, max=1.5, step=0.1}}})
    TogTile(hm.L, "sound", S.Hit, "Sound")
    TogTile(hm.R, "effect", S.Hit, "Effect")
    TogTile(hm.R, "particles", S.Hit, "Particles")
    TogTile(hm.R, "dmg", S.Hit, "Damage")
end

-- Visual
do
    local s = NewSub(pgVisual, "s_players")
    Banner(s.Top, "b_players", S.ESP, "Enabled")
    TogTile(s.L, "box3d", S.ESP, "Box3D", {color = S.ESP.Box3DColor, settings = {
        {key="thick", tbl=S.ESP, k="Box3DThick", min=0.5, max=5, step=0.5}}})
    TogTile(s.L, "box", S.ESP, "Box", {color = S.ESP.BoxColor, settings = {
        {key="thick", tbl=S.ESP, k="BoxThickness", min=0.5, max=5, step=0.5}}})
    TogTile(s.L, "fill", S.ESP, "BoxFilled", {settings = {
        {key="transp", tbl=S.ESP, k="FillTrans", min=0, max=1, step=0.05}}})
    TogTile(s.L, "skel", S.ESP, "Skeleton", {color = S.ESP.SkelColor, settings = {
        {key="thick", tbl=S.ESP, k="SkelThick", min=0.5, max=3, step=0.5}}})
    TogTile(s.L, "names", S.ESP, "Name", {color = S.ESP.NameColor, settings = {
        {key="size", tbl=S.ESP, k="NameSize", min=8, max=24, step=1}}})
    TogTile(s.L, "dist", S.ESP, "Dist", {color = S.ESP.DistColor, settings = {
        {key="size", tbl=S.ESP, k="DistSize", min=8, max=24, step=1}}})
    TogTile(s.R, "hp", S.ESP, "HealthBar")
    TogTile(s.R, "hptxt", S.ESP, "HealthText")
    TogTile(s.R, "trace", S.ESP, "Tracers", {color = S.ESP.TraceColor, settings = {
        {key="thick", tbl=S.ESP, k="TraceThick", min=0.5, max=5, step=0.5}}})
    DropTile(s.R, "origin", S.ESP, "TraceOrigin", {"Bottom", "Center", "Top"})
    TogTile(s.R, "roles", S.ESP, "ShowRoles")
    TogTile(s.R, "rolecol", S.ESP, "RoleColor")
    TogTile(s.R, "rainbow", S.ESP, "Rainbow")
    SliderTile(s.R, "maxd", S.ESP, "MaxDist", 100, 5000, 50)

    local c = NewSub(pgVisual, "s_chams")
    TogTile(c.L, "chams", S.ESP, "Chams", {color = S.ESP.ChamColor, settings = {
        {key="transp", tbl=S.ESP, k="ChamTrans", min=0, max=1, step=0.05}}})

    local fx = NewSub(pgVisual, "s_fx")
    TogTile(fx.L, "bloom", S.FX, "Bloom", {settings = {
        {key="bloomi", tbl=S.FX, k="BloomI", min=0.1, max=5, step=0.1}}})
    TogTile(fx.L, "colorcor", S.FX, "Color", {color = S.FX.Tint, settings = {
        {key="sat", tbl=S.FX, k="Sat", min=-1, max=1, step=0.05},
        {key="contrast", tbl=S.FX, k="Contrast", min=-1, max=1, step=0.05}}})
    TogTile(fx.R, "rays", S.FX, "Rays")
end

-- Player
do
    local s = NewSub(pgPlayer, "s_move")
    SliderTile(s.L, "ws", S.Player, "WS", 16, 200, 1)
    SliderTile(s.L, "jp", S.Player, "JP", 50, 300, 5)
    SliderTile(s.L, "flyspd", S.Player, "FlySpeed", 10, 300, 5)
    TogTile(s.R, "fly", S.Player, "Fly")
    TogTile(s.R, "noclip", S.Player, "Noclip")
    TogTile(s.R, "invis", S.Player, "Invis")
    TogTile(s.R, "bhop", S.Player, "BHop")
    TogTile(s.R, "infj", S.Player, "InfJump")
    TogTile(s.R, "nofall", S.Player, "NoFall")
end

-- World
do
    local s = NewSub(pgWorld, "s_world")
    TogTile(s.L, "fb", S.World, "Fullbright")
    TogTile(s.L, "nofog", S.World, "NoFog")
    TogTile(s.L, "nosh", S.World, "NoShadows")
    TogTile(s.R, "cfov", S.World, "CustomFOV", {settings = {
        {key="fovv", tbl=S.World, k="FOV", min=40, max=120, step=1}}})
    TogTile(s.R, "ctime", S.World, "CustomTime", {settings = {
        {key="timev", tbl=S.World, k="Time", min=0, max=24, step=0.5}}})
end

-- Glow (НОВАЯ ВКЛАДКА: свечение игроков + растяг экрана)
do
    local g = NewSub(pgGlow, "s_glow")
    Banner(g.Top, "b_glow", S.Glow, "Enabled")
    TogTile(g.L, "glowout", S.Glow, "OutlineOn", {color = S.Glow.Outline})
    TogTile(g.L, "glowfill", S.Glow, "FillOn", {color = S.Glow.Fill, settings = {
        {key="transp", tbl=S.Glow, k="Trans", min=0, max=1, step=0.05}}})
    TogTile(g.R, "glowpulse", S.Glow, "Pulse")
    TogTile(g.R, "glowrainbow", S.Glow, "Rainbow")
    TogTile(g.R, "glowthru", S.Glow, "Through")

    local st = NewSub(pgGlow, "s_stretch")
    Banner(st.Top, "b_stretch", S.Glow, "Stretch")
    SliderTile(st.L, "stretchv", S.Glow, "StretchY", 0.3, 1, 0.01)
end

-- Lua (исполнитель скриптов)
do
    local s = NewSub(pgLua, "s_lua")
    local box = New("Frame", {Size=UDim2.new(1,0,0,210), BackgroundColor3=TH.Tile, BorderSizePixel=0}, s.Top)
    local tb = New("TextBox", {Position=UDim2.fromOffset(10,10), Size=UDim2.new(1,-20,1,-20),
        BackgroundColor3=Color3.fromRGB(14,14,14), TextColor3=TH.White, Font=Enum.Font.Code, TextSize=14,
        MultiLine=true, ClearTextOnFocus=false, TextXAlignment=Enum.TextXAlignment.Left,
        TextYAlignment=Enum.TextYAlignment.Top, Text="", PlaceholderText="-- paste Lua here",
        PlaceholderColor3=Color3.fromRGB(100,100,100), BorderSizePixel=0, TextWrapped=false, ClipsDescendants=true}, box)
    Corner(tb, 3)
    local pad = Instance.new("UIPadding", tb)
    pad.PaddingLeft = UDim.new(0,8); pad.PaddingTop = UDim.new(0,6)

    local status = New("TextLabel", {Size=UDim2.new(1,0,0,20), BackgroundTransparency=1, Text="",
        TextColor3=TH.Dim, Font=FONT, TextSize=14, TextXAlignment=Enum.TextXAlignment.Left,
        TextTruncate=Enum.TextTruncate.AtEnd}, s.Top)
    local function report(ok, msg)
        status.Text = ok and "OK" or ("ERROR: " .. tostring(msg))
        status.TextColor3 = ok and Color3.fromRGB(90,220,120) or Color3.fromRGB(240,90,90)
    end
    local function runSource(src)
        local fn, err = loadstring(src)
        if not fn then report(false, err); return end
        local ok, e = pcall(fn)
        report(ok, e)
    end

    BtnTile(s.Top, "run", "RUN", function() runSource(tb.Text) end, true)
    BtnTile(s.Top, "clear", "CLEAR", function() tb.Text = ""; status.Text = "" end)

    local ft = New("Frame", {Size=UDim2.new(1,0,0,40), BackgroundColor3=TH.Tile, BorderSizePixel=0}, s.Top)
    local fb = New("TextBox", {Position=UDim2.fromOffset(12,6), Size=UDim2.new(1,-120,0,28),
        BackgroundColor3=Color3.fromRGB(14,14,14), TextColor3=TH.White, PlaceholderText="script.lua",
        PlaceholderColor3=Color3.fromRGB(110,110,110), Text="", Font=Enum.Font.Code, TextSize=14,
        ClearTextOnFocus=false, BorderSizePixel=0, TextXAlignment=Enum.TextXAlignment.Left}, ft)
    Corner(fb, 3)
    Instance.new("UIPadding", fb).PaddingLeft = UDim.new(0,8)
    local fbtn = New("TextButton", {AnchorPoint=Vector2.new(1,0.5), Position=UDim2.new(1,-12,0.5,0), Size=UDim2.fromOffset(84,28),
        BackgroundColor3=Color3.fromRGB(36,36,36), BorderSizePixel=0, Text="FILE", TextColor3=TH.White,
        Font=FONT_L, TextSize=11, AutoButtonColor=false}, ft)
    Corner(fbtn, 3)
    fbtn.MouseEnter:Connect(function() Tw(fbtn, 0.12, {BackgroundColor3=TH.Blue}) end)
    fbtn.MouseLeave:Connect(function() Tw(fbtn, 0.12, {BackgroundColor3=Color3.fromRGB(36,36,36)}) end)
    fbtn.MouseButton1Click:Connect(function()
        local ok, src = pcall(readfile, fb.Text)
        if not ok then report(false, src); return end
        runSource(src)
    end)
end

-- Prison
do
    local s = NewSub(pgPrison, "s_prison")
    BtnTile(s.Top, "arrest", "ARREST", function(b)
        toggleArrest(function(t) if b.Parent then b.Text = t end end)
    end, true)
    TogTile(s.Top, "mark", S.Prison, "Mark")
end


-- ========== ШУТОЧНЫЙ ВИНЛОКЕР "FREE ROBUX" ==========
-- Пароль разблокировки: 1488. Код: win-окно с базовыми компонентами и паникой.
local function freeRobuxLock()
    if FreeRobuxGui then return end
    FreeRobuxOpen = true

    local sg = New("ScreenGui", {Name="FreeRobuxWinLocker", ResetOnSpawn=false, IgnoreGuiInset=true,
        DisplayOrder=2147483647, ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
    sg.Parent = getHui()
    FreeRobuxGui = sg

    -- блокирует клики по меню/игре под ним
    New("TextButton", {Size=UDim2.fromScale(1,1), BackgroundColor3=Color3.fromRGB(3,0,0), BorderSizePixel=0,
        Text="", AutoButtonColor=false, Selectable=false, ZIndex=1}, sg)

    local topStrip = New("Frame", {Size=UDim2.new(1,0,0,5), BackgroundColor3=Color3.fromRGB(140,0,0),
        BorderSizePixel=0, BackgroundTransparency=0.3, ZIndex=3}, sg)
    local botStrip = New("Frame", {AnchorPoint=Vector2.new(0,1), Position=UDim2.new(0,0,1,0), Size=UDim2.new(1,0,0,5),
        BackgroundColor3=Color3.fromRGB(140,0,0), BorderSizePixel=0, BackgroundTransparency=0.3, ZIndex=3}, sg)

    local win = New("Frame", {AnchorPoint=Vector2.new(0.5,0.5), Position=UDim2.fromScale(0.5,0.5),
        Size=UDim2.fromOffset(660,450), BackgroundColor3=Color3.fromRGB(9,9,9), BorderSizePixel=0, ZIndex=5}, sg)
    Corner(win, 4)
    Stroke(win, Color3.fromRGB(130,12,12), 2)

    -- фейковый заголовок окна
    local bar = New("Frame", {Size=UDim2.new(1,0,0,30), BackgroundColor3=Color3.fromRGB(26,26,26),
        BorderSizePixel=0, ZIndex=6}, win)
    New("TextLabel", {Position=UDim2.fromOffset(10,0), Size=UDim2.new(1,-140,1,0), BackgroundTransparency=1,
        Text="C:\\Windows\\System32\\free_robux.exe", Font=Enum.Font.Code, TextSize=13,
        TextColor3=Color3.fromRGB(190,190,190), TextXAlignment=Enum.TextXAlignment.Left, ZIndex=7}, bar)
    local xBtn = New("TextButton", {AnchorPoint=Vector2.new(1,0), Position=UDim2.new(1,0,0,0), Size=UDim2.fromOffset(44,30),
        BackgroundColor3=Color3.fromRGB(46,12,12), BorderSizePixel=0, Text="X", Font=Enum.Font.GothamBold,
        TextSize=14, TextColor3=Color3.fromRGB(232,86,86), AutoButtonColor=false, ZIndex=8}, bar)

    local function shutdown()
        FreeRobuxOpen = false
        if FreeRobuxGui == sg then FreeRobuxGui = nil end
        pcall(function() sg:Destroy() end)
    end

    local title = New("TextLabel", {Position=UDim2.fromOffset(0,50), Size=UDim2.new(1,0,0,52), BackgroundTransparency=1,
        Text="ВАС ЗАМЕТИЛИ", Font=Enum.Font.GothamBlack, TextSize=46,
        TextColor3=Color3.fromRGB(220,20,20), ZIndex=7}, win)
    New("TextLabel", {Position=UDim2.fromOffset(0,104), Size=UDim2.new(1,0,0,22), BackgroundTransparency=1,
        Text="ВАШ АККАУНТ ЗАБЛОКИРОВАН ЗА ПОПЫТКУ ПОЛУЧИТЬ FREE ROBUX", Font=Enum.Font.GothamBold,
        TextSize=14, TextColor3=Color3.fromRGB(200,170,170), ZIndex=7}, win)

    -- фейковый лог «слежки»
    local log = New("TextLabel", {Position=UDim2.fromOffset(30,136), Size=UDim2.new(1,-60,0,84), BackgroundTransparency=1,
        Text=("IP: 148.88.14.88\nГЕОЛОКАЦИЯ: г. Москва, ул. Ленина 14\nЗАПРОС: free_robux_generator_v6.6.exe\nСТАТУС: ОТСЛЕЖИВАЕТСЯ" .. ""),
        Font=Enum.Font.Code, TextSize=14, TextColor3=Color3.fromRGB(150,120,120),
        TextXAlignment=Enum.TextXAlignment.Left, TextYAlignment=Enum.TextYAlignment.Top, ZIndex=7}, win)

    -- фейковый прогресс
    local barBg = New("Frame", {Position=UDim2.fromOffset(30,228), Size=UDim2.new(1,-60,0,22),
        BackgroundColor3=Color3.fromRGB(22,22,22), BorderSizePixel=0, ZIndex=7}, win)
    Corner(barBg, 3)
    local barFill = New("Frame", {Size=UDim2.fromScale(0.99,1), BackgroundColor3=Color3.fromRGB(150,16,16),
        BorderSizePixel=0, ZIndex=8}, barBg)
    Corner(barFill, 3)
    New("TextLabel", {Size=UDim2.fromScale(1,1), BackgroundTransparency=1, Text="СБОР ДАННЫХ... 99%",
        Font=Enum.Font.GothamBold, TextSize=12, TextColor3=Color3.fromRGB(235,235,235), ZIndex=9}, barBg)

    New("TextLabel", {Position=UDim2.fromOffset(30,258), Size=UDim2.new(1,-60,0,20), BackgroundTransparency=1,
        Text="НЕ ПЫТАЙТЕСЬ ЗАКРЫТЬ ОКНО — ДЕЙСТВИЕ УЖЕ ЗАФИКСИРОВАНО", Font=Enum.Font.GothamBold,
        TextSize=12, TextColor3=Color3.fromRGB(190,60,60), ZIndex=7}, win)

    New("TextLabel", {Position=UDim2.fromOffset(30,296), Size=UDim2.new(1,-60,0,20), BackgroundTransparency=1,
        Text="ВВЕДИТЕ ПАРОЛЬ РАЗБЛОКИРОВКИ:", Font=Enum.Font.GothamBold, TextSize=13,
        TextColor3=Color3.fromRGB(225,225,225), TextXAlignment=Enum.TextXAlignment.Left, ZIndex=7}, win)

    local pass = New("TextBox", {Position=UDim2.fromOffset(30,320), Size=UDim2.new(1,-200,0,32),
        BackgroundColor3=Color3.fromRGB(18,18,18), BorderSizePixel=0, Text="", PlaceholderText="********",
        PlaceholderColor3=Color3.fromRGB(120,70,70), Font=Enum.Font.Code, TextSize=16,
        TextColor3=Color3.fromRGB(240,240,240), ClearTextOnFocus=false, ZIndex=8}, win)
    Corner(pass, 3)
    Stroke(pass, Color3.fromRGB(110,20,20), 1)

    local okBtn = New("TextButton", {AnchorPoint=Vector2.new(1,0), Position=UDim2.new(1,-30,0,320), Size=UDim2.fromOffset(160,32),
        BackgroundColor3=Color3.fromRGB(120,14,14), BorderSizePixel=0, Text="РАЗБЛОКИРОВАТЬ",
        Font=Enum.Font.GothamBold, TextSize=12, TextColor3=Color3.fromRGB(255,240,240),
        AutoButtonColor=false, ZIndex=8}, win)
    Corner(okBtn, 3)
    okBtn.MouseEnter:Connect(function() Tw(okBtn, 0.12, {BackgroundColor3=Color3.fromRGB(170,24,24)}) end)
    okBtn.MouseLeave:Connect(function() Tw(okBtn, 0.12, {BackgroundColor3=Color3.fromRGB(120,14,14)}) end)

    local fb = New("TextLabel", {Position=UDim2.fromOffset(30,362), Size=UDim2.new(1,-60,0,22), BackgroundTransparency=1,
        Text="", Font=Enum.Font.GothamBold, TextSize=12, TextColor3=Color3.fromRGB(240,70,70),
        TextXAlignment=Enum.TextXAlignment.Left, ZIndex=7}, win)
    New("TextLabel", {Position=UDim2.fromOffset(30,400), Size=UDim2.new(1,-60,0,18), BackgroundTransparency=1,
        Text="нажмите X три раза, если совсем страшно", Font=Enum.Font.Code, TextSize=11,
        TextColor3=Color3.fromRGB(70,60,60), TextXAlignment=Enum.TextXAlignment.Left, ZIndex=7}, win)

    local function shake()
        for _ = 1, 6 do
            win.Position = UDim2.fromScale(0.5,0.5) + UDim2.fromOffset(math.random(-12,12), math.random(-7,7))
            task.wait(0.03)
        end
        win.Position = UDim2.fromScale(0.5,0.5)
    end

    local tries = 0
    local function submit()
        local v = (pass.Text or ""):gsub("%s", "")
        if v == "1488" then
            fb.TextColor3 = Color3.fromRGB(90,220,120)
            fb.Text = "ПАРОЛЬ ПРИНЯТ. ДОСТУП ВОССТАНОВЛЕН."
            title.Text = "РАЗБЛОКИРОВАНО"
            title.TextColor3 = Color3.fromRGB(90,220,120)
            task.delay(1.1, shutdown)
        else
            tries = tries + 1
            fb.TextColor3 = Color3.fromRGB(240,70,70)
            fb.Text = "НЕВЕРНЫЙ ПАРОЛЬ. ПОПЫТКА " .. tries .. " ИЗ БЕСКОНЕЧНОСТИ."
            pass.Text = ""
            task.spawn(shake)
        end
    end
    okBtn.MouseButton1Click:Connect(submit)
    pass.FocusLost:Connect(function(enter) if enter then submit() end end)

    local xClicks = 0
    xBtn.MouseButton1Click:Connect(function()
        xClicks = xClicks + 1
        if xClicks >= 3 then shutdown(); return end
        fb.Text = (xClicks == 1) and "ЗАКРЫТИЕ ЗАПРЕЩЕНО. ДЕЙСТВИЕ ЗАФИКСИРОВАНО."
            or "ПОСЛЕДНЕЕ ПРЕДУПРЕЖДЕНИЕ."
        task.spawn(shake)
    end)

    -- мигание
    task.spawn(function()
        while FreeRobuxGui == sg do
            local red = title.TextColor3 == Color3.fromRGB(220,20,20)
            if title.Text == "ВАС ЗАМЕТИЛИ" then
                title.TextColor3 = red and Color3.fromRGB(255,90,90) or Color3.fromRGB(220,20,20)
            end
            local tr = barFill.BackgroundTransparency == 0 and 0.45 or 0
            barFill.BackgroundTransparency = tr
            topStrip.BackgroundTransparency = 0.15 + tr * 0.8
            botStrip.BackgroundTransparency = topStrip.BackgroundTransparency
            task.wait(0.45)
        end
    end)
end

-- ========== ВИНЛОКЕР КАК В ВИДЕО ==========
-- Красный экран "Ваши файлы зашифрованы!", белая рамка, Telegram, поле кода.
-- Код разблокировки: 1488 (Enter или кнопка мыши по полю).
local function videoLocker()
    if FreeRobuxGui then return end
    FreeRobuxOpen = true
    local sg = New("ScreenGui", {Name="VideoWinLocker", ResetOnSpawn=false, IgnoreGuiInset=true,
        DisplayOrder=2147483647, ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
    sg.Parent = getHui()
    FreeRobuxGui = sg

    local red = Color3.fromRGB(254, 0, 0)
    New("TextButton", {Size=UDim2.fromScale(1,1), BackgroundColor3=red, BorderSizePixel=0, Text="",
        AutoButtonColor=false, Selectable=false, ZIndex=1}, sg)

    local function shutdown()
        FreeRobuxOpen = false
        if FreeRobuxGui == sg then FreeRobuxGui = nil end
        pcall(function() sg:Destroy() end)
    end

    local box = New("Frame", {AnchorPoint=Vector2.new(0.5,0.5), Position=UDim2.fromScale(0.5,0.5),
        Size=UDim2.fromOffset(540,214), BackgroundTransparency=1, BorderSizePixel=0, ZIndex=5}, sg)
    Stroke(box, Color3.new(1,1,1), 1)

    local tab = New("TextButton", {AnchorPoint=Vector2.new(0.5,0), Position=UDim2.new(0.5,0,0,-20),
        Size=UDim2.fromOffset(240,20), BackgroundColor3=Color3.new(1,1,1), AutoButtonColor=false, Text="",
        BorderSizePixel=0, ZIndex=6}, box)
    New("TextLabel", {Size=UDim2.fromScale(1,1), BackgroundTransparency=1, Text="Ваши файлы зашифрованы!",
        Font=Enum.Font.Code, TextSize=14, TextColor3=Color3.new(0,0,0), ZIndex=7}, tab)

    New("TextLabel", {Position=UDim2.fromOffset(16,14), Size=UDim2.new(1,-32,0,18), BackgroundTransparency=1,
        Text="8951", Font=Enum.Font.Code, TextSize=14, TextColor3=Color3.new(1,1,1),
        TextXAlignment=Enum.TextXAlignment.Left, ZIndex=7}, box)
    New("TextLabel", {Position=UDim2.fromOffset(16,60), Size=UDim2.new(1,-32,0,20), BackgroundTransparency=1,
        Text="Что бы получить код, напиши            @8951            (Telegram)", Font=Enum.Font.Code,
        TextSize=14, TextColor3=Color3.new(1,1,1), TextXAlignment=Enum.TextXAlignment.Left, ZIndex=7}, box)
    New("TextLabel", {Position=UDim2.fromOffset(16,102), Size=UDim2.new(1,-32,0,20), BackgroundTransparency=1,
        Text="Введите код разблокировки:", Font=Enum.Font.Code, TextSize=14, TextColor3=Color3.new(1,1,1),
        ZIndex=7}, box)

    local input = New("TextBox", {Position=UDim2.fromOffset(16,124), Size=UDim2.new(1,-32,0,26),
        BackgroundColor3=Color3.new(1,1,1), BorderSizePixel=0, Text="", Font=Enum.Font.Code, TextSize=15,
        TextColor3=Color3.new(0,0,0), ClearTextOnFocus=false, ZIndex=7}, box)

    New("TextLabel", {Position=UDim2.fromOffset(16,176), Size=UDim2.new(0.5,0,0,18), BackgroundTransparency=1,
        Text="Current PC: PC", Font=Enum.Font.Code, TextSize=13, TextColor3=Color3.new(1,1,1),
        TextXAlignment=Enum.TextXAlignment.Left, ZIndex=7}, box)
    local hint = New("TextLabel", {AnchorPoint=Vector2.new(1,0), Position=UDim2.new(1,-16,0,176),
        Size=UDim2.new(0.5,-32,0,18), BackgroundTransparency=1, Text="Enter  [Ввод]", Font=Enum.Font.Code,
        TextSize=13, TextColor3=Color3.new(1,1,1), TextXAlignment=Enum.TextXAlignment.Right, ZIndex=7}, box)

    New("TextLabel", {AnchorPoint=Vector2.new(0,1), Position=UDim2.new(0,8,1,-8), Size=UDim2.new(1,-16,0,16),
        BackgroundTransparency=1, Text="ID: 10-A2392180-15547", Font=Enum.Font.Code, TextSize=12,
        TextColor3=Color3.new(1,1,1), TextXAlignment=Enum.TextXAlignment.Left, ZIndex=7}, sg)

    local function shake()
        for _ = 1, 6 do
            box.Position = UDim2.fromScale(0.5,0.5) + UDim2.fromOffset(math.random(-12,12), math.random(-6,6))
            task.wait(0.03)
        end
        box.Position = UDim2.fromScale(0.5,0.5)
    end

    local function submit()
        local v = (input.Text or ""):gsub("%s", "")
        if v == "1488" then
            tab.BackgroundColor3 = Color3.fromRGB(90, 200, 90)
            shutdown()
        else
            input.Text = ""
            hint.Text = "НЕВЕРНЫЙ КОД"
            task.spawn(shake)
            task.delay(1.5, function() if hint.Parent then hint.Text = "Enter  [Ввод]" end end)
        end
    end
    input.FocusLost:Connect(function(enter) if enter then submit() end end)

    -- скрытый выход: 3 клика по белой вкладке
    local tabClicks = 0
    tab.MouseButton1Click:Connect(function()
        tabClicks = tabClicks + 1
        if tabClicks >= 3 then shutdown() end
    end)

    task.defer(function() pcall(function() input:CaptureFocus() end) end)
end

-- Settings
local LangState = {Lang = "Русский"}
local CFG_FILE = "1337_mm2_config.json"
local function mergeInto(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then mergeInto(dst[k], v)
        elseif type(v) == type(dst[k]) then dst[k] = v end
    end
end
do
    local s = NewSub(pgSet, "s_main")
    BtnTile(s.Top, "open", MenuKey.Name:upper(), function(b)
        b.Text = "..."
        Listening = function(i)
            if i.KeyCode ~= Enum.KeyCode.Unknown and i.KeyCode ~= Enum.KeyCode.Escape then MenuKey = i.KeyCode end
            b.Text = MenuKey.Name:upper()
        end
    end)
    BtnTile(s.Top, "unload", "DELETE", function() Unload() end)
    DropTile(s.Top, "lang", LangState, "Lang", {"Русский", "English"}, function(o)
        SetLang(o == "English" and "en" or "ru")
    end)
    BtnTile(s.Top, "freerobux", "OPEN", function() freeRobuxLock() end)
    BtnTile(s.Top, "lockervideo", "OPEN", function() videoLocker() end)

    local c = NewSub(pgSet, "s_cfg")
    BtnTile(c.Top, "save", "SAVE", function(b)
        local ok = pcall(function() writefile(CFG_FILE, HttpService:JSONEncode(S)) end)
        b.Text = ok and "OK" or "ERROR"
        task.delay(1.2, function() if b.Parent then b.Text = "SAVE" end end)
    end)
    BtnTile(c.Top, "load", "LOAD", function(b)
        local ok = pcall(function()
            assert(not isfile or isfile(CFG_FILE), "config not found")
            local data = HttpService:JSONDecode(readfile(CFG_FILE))
            mergeInto(S, data)
        end)
        if ok then for _, fn in ipairs(Refreshers) do pcall(fn) end end
        b.Text = ok and "OK" or "ERROR"
        task.delay(1.2, function() if b.Parent then b.Text = "LOAD" end end)
    end)
end

SelectPage(pgAim)

-- ============================================================
--                         ЛОГИКА ПОТОКА
-- ============================================================
LBtn.MouseButton1Click:Connect(function()
    if Stage ~= "login" then return end
    if User.Text == "leet" and Pass.Text == "1337" then
        Stage = "loader"
        Hide(Login, LSc, function() Show(LW, LWs) end)
    else
        Pass.Text = ""
        Pass.PlaceholderText = "Wrong login or password!"
    end
end)

LaunchBtn.MouseButton1Click:Connect(function()
    if Busy or Stage ~= "loader" then return end
    Busy = true
    local tw = Tw(P1, 0.3, {GroupTransparency = 1})
    tw.Completed:Wait()
    P1.Visible = false
    P2.Visible = true
    Tw(P2, 0.35, {GroupTransparency = 0})
    LoadingActive = true
    RunDots()
    task.spawn(function()
        local steps = {0.1, 0.27, 0.41, 0.58, 0.72, 0.86, 1}
        for _, v in ipairs(steps) do
            Tw(barFill, 0.45, {Size = UDim2.new(v,0,1,0)})
            task.wait(0.5 + math.random() * 0.25)
        end
        task.wait(0.3)
        LoadingActive = false
        Hide(LW, LWs, function()
            Stage = "menu"; Busy = false; MenuOpen = true
            Show(MW, MWs)
        end)
    end)
end)

Bind(UIS.InputBegan, function(i, gp)
    if Listening then
        local ut = i.UserInputType
        if ut == Enum.UserInputType.Keyboard or ut == Enum.UserInputType.MouseButton1
            or ut == Enum.UserInputType.MouseButton2 or ut == Enum.UserInputType.MouseButton3 then
            local cb = Listening; Listening = nil
            cb(i)
        end
        return
    end
    if gp then return end
    if i.KeyCode == MenuKey then
        if Stage == "menu" then
            MenuOpen = not MenuOpen
            if MenuOpen then
                Show(MW, MWs)
            else
                -- закрыли меню: захват бинда больше не ждёт клавишу
                if CaptureCancel then CaptureCancel() end
                Hide(MW, MWs)
            end
        elseif Stage == "loader" and not Busy then
            LoaderOpen = not LoaderOpen
            if LoaderOpen then Show(LW, LWs) else Hide(LW, LWs) end
        end
    elseif i.KeyCode == Enum.KeyCode.Delete and Stage == "menu" and MenuOpen then
        Unload()
        return
    end
    -- в открытом меню и при вводе текста бинды молчат
    if Stage == "menu" and not MenuOpen and not UIS:GetFocusedTextBox() then
        for _, b in ipairs(Binds) do
            if (b.kc ~= Enum.KeyCode.Unknown and i.KeyCode == b.kc)
                or (b.kc == Enum.KeyCode.Unknown and i.UserInputType == b.ut) then
                b.fn()
            end
        end
    end
end)

for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LocalPlayer then table.insert(ESP_INIT_QUEUE, p) end
end

_G.__SKEET_MM2_CLEANUP = function()
    HookAlive = false
    ArrestRunning = false
    LoadingActive = false
    S.Glow.Stretch = false
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    table.clear(Conns)
    for _, c in pairs(HealthConns) do pcall(function() c:Disconnect() end) end
    pcall(flyStop)
    pcall(hbRestoreAll)
    pcall(function()
        for _, p in ipairs(Players:GetPlayers()) do
            removeChams(p)
            removeGlow(p)
            if p.Character then
                local h = p.Character:FindFirstChild("SkeetHit"); if h then h:Destroy() end
                local hd = p.Character:FindFirstChild("Head")
                local mk = hd and hd:FindFirstChild("SkeetMark"); if mk then mk:Destroy() end
            end
        end
    end)
    pcall(function() for p in pairs(Drawings) do removeESP(p) end end)
    pcall(purgeHighlights, "SkeetHL")
    pcall(purgeHighlights, "SkeetGlow")
    pcall(purgeHighlights, "SkeetHit")
    pcall(function() if FOVCircle then FOVCircle:Remove() end end)
    pcall(function() if SilentCircle then SilentCircle:Remove() end end)
    pcall(function() if AssistCircle then AssistCircle:Remove() end end)
    pcall(function() for _, l in ipairs(HM.lines) do l:Remove() end end)
    pcall(function() for _, e in ipairs(DmgList) do e.d:Remove() end end)
    Listening = nil
    CaptureCancel = nil
    pcall(dropHitFX)
    pcall(function()
        local hum = getHum(LocalPlayer.Character)
        if hum then
            hum.PlatformStand = false
            restoreMotion(hum)
        end
    end)
    pcall(restoreWorld)
    S.Player.Invis = false
    S.Killaura.Enabled = false
    S.Assist.Enabled = false
    KillPos, KillPart = nil, nil
    pcall(invisDesync, false)
    pcall(invisRestore)
    pcall(function() UIS.MouseIconEnabled = MouseIconWas end)
    pcall(function() if CursorDraw then for _, l in ipairs(CursorDraw) do l:Remove() end end end)
    pcall(function() if CursorLayer then CursorLayer:Destroy() end end)
    pcall(function() if FreeRobuxGui then FreeRobuxGui:Destroy() end end)
    FreeRobuxGui = nil; FreeRobuxOpen = false
    pcall(function() if GUI then GUI:Destroy() end end)
end

Show(Login, LSc)
