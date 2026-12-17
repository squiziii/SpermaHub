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
    ac_auto = true,
    ac_interval = 5,
    ac_hud = true,
    ac_mode = 0,
    spoof_phys = true,
    spoof_scripts = true,
    spoof_parts = true,
    spoof_vel = 50,
    noclip = false,
}
for k, v in pairs(DEFAULTS) do C[k] = v end

local MODE_NAMES = { "ВЫКЛ", "ПОЛОВИНА", "ФУЛЛ" }

local STATUS = "Готово"
local function setStatus(text)
    text = tostring(text)
    if text == STATUS then return end
    STATUS = text
    if type(notify) == "function" then pcall(notify, STATUS, "SpermaHub", 4) else print("[SpermaHub] " .. STATUS) end
end

-- ========== виджеты ==========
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

-- ========== чекер античита ==========
local SIGS = {
    { pat = "anticheat", name = "AntiCheat", risk = 3, strong = true },
    { pat = "anti cheat", name = "AntiCheat", risk = 3, strong = true },
    { pat = "anti_cheat", name = "AntiCheat", risk = 3, strong = true },
    { pat = "anti-cheat", name = "AntiCheat", risk = 3, strong = true },
    { pat = "sentinel", name = "Sentinel AC", risk = 3, strong = true },
    { pat = "krypton", name = "Krypton AC", risk = 3, strong = false },
    { pat = "aegis", name = "Aegis AC", risk = 3, strong = false },
    { pat = "sentry", name = "Sentry AC", risk = 3, strong = true },
    { pat = "kronos", name = "Kronos AC", risk = 3, strong = true },
    { pat = "cubic", name = "Cubic AC", risk = 3, strong = true },
    { pat = "vanguard", name = "Vanguard AC", risk = 3, strong = true },
    { pat = "battleye", name = "BattlEye", risk = 3, strong = true },
    { pat = "easyanticheat", name = "Easy Anti-Cheat", risk = 3, strong = true },
    { pat = "hyperion", name = "Hyperion / Byfron", risk = 4, strong = true },
    { pat = "byfron", name = "Hyperion / Byfron", risk = 4, strong = true },
    { pat = "watchdog", name = "Watchdog", risk = 3, strong = true },
    { pat = "honeypot", name = "Honeypot", risk = 3, strong = true },
    { pat = "canary", name = "Canary", risk = 3, strong = true },
    { pat = "guardian", name = "Guardian AC", risk = 2, strong = true },
    { pat = "antitamper", name = "AntiTamper", risk = 3, strong = true },
    { pat = "anti_tamper", name = "AntiTamper", risk = 3, strong = true },
    { pat = "antiexploit", name = "AntiExploit", risk = 3, strong = true },
    { pat = "anti_exploit", name = "AntiExploit", risk = 3, strong = true },
    { pat = "cheatdetect", name = "CheatDetector", risk = 3, strong = false },
    { pat = "cheat_detect", name = "CheatDetector", risk = 3, strong = false },
    { pat = "cheat detect", name = "CheatDetector", risk = 3, strong = false },
    { pat = "exploitdetect", name = "ExploitDetector", risk = 3, strong = false },
    { pat = "exploit_detect", name = "ExploitDetector", risk = 3, strong = false },
    { pat = "speeddetect", name = "SpeedDetector", risk = 3, strong = false },
    { pat = "flydetect", name = "FlyDetector", risk = 3, strong = false },
    { pat = "detector", name = "Detector", risk = 2, strong = false },
    { pat = "detection", name = "Detection", risk = 2, strong = false },
    { pat = "cheat", name = "Cheat-модуль", risk = 2, strong = false },
    { pat = "suspicious", name = "Suspicious-модуль", risk = 2, strong = false },
    { pat = "moderation", name = "Модерация", risk = 2, strong = false },
    { pat = "firewall", name = "Firewall", risk = 2, strong = false },
}

local function matchSig(name, strongOnly)
    local n = tostring(name or ""):lower()
    if n == "" then return nil end
    local best = nil
    for i = 1, #SIGS do
        local s = SIGS[i]
        if (not strongOnly or s.strong) and n:find(s.pat, 1, true) then
            if not best or s.risk > best.risk then best = s end
        end
    end
    if not best and not strongOnly then
        if n == "ac" or n:find("^ac[_-]") or n:find("[_%-]ac$") or n:find("[_%-]ac[_-]") then
            best = { name = "AC-объект", risk = 2 }
        end
    end
    return best
end

local COL = {
    green = Color3.new(0.45, 1, 0.55),
    yellow = Color3.new(1, 0.85, 0.35),
    orange = Color3.new(1, 0.6, 0.25),
    red = Color3.new(1, 0.45, 0.45),
    white = Color3.new(0.95, 0.95, 0.95),
    gray = Color3.new(0.75, 0.8, 0.85),
}

local SCAN = {
    at = -1000, count = 0, score = 0, level = 0,
    verdict = "ждёт скан", findings = {}, detectors = {},
    localScripts = {}, scripts = {}, remotes = {}, traps = {}, execFound = {}, lines = {}, text = "",
}

local SPOOF = { scripts = 0, parts = 0, flags = 0, restore = {}, disabled = {}, detached = {}, humSaved = nil }
local DUMP = { at = 0, count = 0, okCount = 0, failCount = 0, bytes = 0, file = "", text = "" }

-- глобалы и функции, по которым клиентские античиты Roblox палят экзекьютор
local EXEC_NAMES = {
    "identifyexecutor", "getexecutorname", "getgenv", "getrenv", "getsenv",
    "getrawmetatable", "setreadonly", "isreadonly", "hookfunction", "hookmetamethod",
    "newcclosure", "checkcaller", "getnamecallmethod", "getconnections", "firesignal",
    "firetouchinterest", "saveinstance", "decompile", "getscriptbytecode", "setclipboard",
    "getclipboard", "request", "syn", "securecall", "setfpscap", "gethui",
    "getnilinstances", "getloadedmodules", "getinstances", "getscripts", "getcallingscript",
    "getthreadidentity", "setthreadidentity", "is_sirhurt_closure", "KRNL_LOADED",
    "getcustomasset", "gethiddenproperty", "sethiddenproperty",
}

local function getExec(name)
    local genv = nil
    if type(getgenv) == "function" then genv = safe(getgenv) end
    if type(genv) == "table" then
        local v = safe(function() return genv[name] end)
        if v ~= nil then return v end
    end
    if type(loadstring) == "function" then
        local fn = safe(loadstring, "return " .. tostring(name))
        if type(fn) == "function" then
            local ok, v = pcall(fn)
            if ok then return v end
        end
    end
    return nil
end

local function probeExecutor()
    local found = {}
    for i = 1, #EXEC_NAMES do
        if getExec(EXEC_NAMES[i]) ~= nil then table.insert(found, EXEC_NAMES[i]) end
    end
    return found
end

local function collectDetectors()
    local out = {}
    local ch = LocalPlayer and LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local root = ch and ch:FindFirstChild("HumanoidRootPart")
    if hum then
        local ws = safe(function() return hum.WalkSpeed end)
        if type(ws) == "number" and math.abs(ws - 16) > 0.01 then
            table.insert(out, string.format("WalkSpeed = %.1f (норма 16)", ws))
        end
        local jp = safe(function() return hum.JumpPower end)
        if type(jp) == "number" and math.abs(jp - 50) > 0.01 then
            table.insert(out, string.format("JumpPower = %.1f (норма 50)", jp))
        end
        local hp = safe(function() return hum.Health end)
        local mx = safe(function() return hum.MaxHealth end)
        if type(hp) == "number" and type(mx) == "number" and (hp > mx + 0.01 or hp <= 0) then
            table.insert(out, string.format("HP = %.0f / %.0f", hp, mx))
        end
    end
    local g = safe(function() return workspace.Gravity end)
    if type(g) == "number" and math.abs(g - 196.2) > 1 then
        table.insert(out, string.format("Гравитация = %.0f (норма 196.2)", g))
    end
    if root then
        local v = safe(function() return root.AssemblyLinearVelocity end)
        if v == nil then v = safe(function() return root.Velocity end) end
        if v ~= nil then
            local okM, sp = pcall(function() return v.Magnitude end)
            if okM and type(sp) == "number" and sp > 60 then
                table.insert(out, string.format("Скорость = %.0f студ/с (норма до 60)", sp))
            end
        end
    end
    return out
end

local function collectRoots()
    local roots = {}
    local function add(inst, label)
        if inst then roots[#roots + 1] = { inst = inst, label = label } end
    end
    add(workspace, "workspace")
    add(safe(function() return game:GetService("ReplicatedStorage") end), "ReplicatedStorage")
    add(safe(function() return game:GetService("ReplicatedFirst") end), "ReplicatedFirst")
    if LocalPlayer then
        add(safe(function() return LocalPlayer:FindFirstChild("PlayerScripts") end), "PlayerScripts")
        add(safe(function() return LocalPlayer:FindFirstChild("PlayerGui") end), "PlayerGui")
    end
    return roots
end

local function composeLines()
    local lines, text = {}, {}
    local function add(s, color)
        lines[#lines + 1] = { s, color }
        text[#text + 1] = s
    end
    local mode = math.floor(tonumber(C.ac_mode) or 0)
    if mode < 0 or mode > 2 then mode = 0 end
    local lvl = SCAN.level or 0
    local vcol = lvl == 0 and COL.green or (lvl == 1 and COL.yellow or COL.red)
    local placeId = safe(function() return game.PlaceId end)
    add(string.format("АЧ-ЧЕКЕР | плейс %s | %s (риск %d)",
        tostring(placeId or "?"), tostring(SCAN.verdict), tonumber(SCAN.score) or 0), vcol)
    add(string.format("Спуфер: %s | скриптов: %d | объектов: %d | флагов: %d%s",
        MODE_NAMES[mode + 1] or "?", SPOOF.scripts, SPOOF.parts, SPOOF.flags,
        C.noclip and " | ноуклип: ВКЛ" or ""), COL.white)
    local ex = safe(function() return identifyexecutor() end)
    if type(ex) ~= "string" or ex == "" then ex = "не виден" end
    local clock = safe(function() return os.date("%H:%M:%S") end) or "--:--:--"
    add(string.format("Hyperion/Byfron: платформа | экзекьютор: %s | следов: %d | скан #%d в %s",
        ex, #(SCAN.execFound or {}), SCAN.count or 0, clock), COL.gray)
    local shown = 0
    for i = 1, #SCAN.findings do
        if shown >= 7 then break end
        local f = SCAN.findings[i]
        add(string.format("• %s ×%d — %s", f.name, f.count, f.sample), COL.yellow)
        shown = shown + 1
    end
    if shown == 0 then add("• АЧ-объекты не найдены", COL.green) end
    if DUMP.at > 0 then
        add(string.format("Код АЧ: %d из %d, %d байт → %s", DUMP.okCount, DUMP.count, DUMP.bytes,
            DUMP.file ~= "" and DUMP.file or "файл не записан (смотри буфер)"), COL.white)
    end
    local dshown = 0
    for i = 1, #SCAN.detectors do
        if dshown >= 4 then break end
        add("! " .. SCAN.detectors[i], COL.orange)
        dshown = dshown + 1
    end
    if dshown == 0 then add("! Детекторных аномалий нет", COL.green) end
    SCAN.lines = lines
    SCAN.text = table.concat(text, "\n")
end

local function scanNow()
    SCAN.findings = {}
    SCAN.localScripts, SCAN.scripts, SCAN.remotes, SCAN.traps = {}, {}, {}, {}
    local map = {}
    local seen = {}
    local roots = collectRoots()
    local function addFinding(sig, inst, container, nm, cls)
        local e = map[sig.name]
        if not e then
            local full = safe(function() return inst:GetFullName() end)
            if type(full) ~= "string" or full == "" then full = container .. "." .. nm end
            if #full > 64 then full = string.sub(full, 1, 61) .. "..." end
            e = { name = sig.name, risk = sig.risk, count = 0, sample = full .. " (" .. cls .. ")" }
            map[sig.name] = e
            table.insert(SCAN.findings, e)
        end
        e.count = e.count + 1
    end
    for r = 1, #roots do
        local root = roots[r]
        local ok, d = pcall(function() return root.inst:GetDescendants() end)
        if ok and type(d) == "table" then
            for i = 1, #d do
                local v = d[i]
                if not seen[v] then
                    seen[v] = true
                    local cls = safe(function() return v.ClassName end)
                    local nm = safe(function() return v.Name end)
                    if type(cls) == "string" and type(nm) == "string" then
                        if cls == "LocalScript" or cls == "Script" or cls == "ModuleScript" then
                            local sig = matchSig(nm, false)
                            if sig then
                                addFinding(sig, v, root.label, nm, cls)
                                table.insert(SCAN.scripts, v)
                                if cls == "LocalScript" then table.insert(SCAN.localScripts, v) end
                            end
                        elseif cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent" then
                            local sig = matchSig(nm, false)
                            if sig then
                                addFinding(sig, v, root.label, nm, cls)
                                table.insert(SCAN.remotes, v)
                            end
                        elseif cls == "Part" or cls == "Model" or cls == "MeshPart" or cls == "WedgePart" or cls == "SpawnLocation" then
                            local sig = matchSig(nm, true)
                            if sig then
                                addFinding(sig, v, root.label, nm, cls)
                                table.insert(SCAN.traps, v)
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(SCAN.findings, function(a, b)
        if a.risk ~= b.risk then return a.risk > b.risk end
        if a.count ~= b.count then return a.count > b.count end
        return tostring(a.name) < tostring(b.name)
    end)
    local score = 0
    for i = 1, #SCAN.findings do score = score + SCAN.findings[i].risk end
    SCAN.score = score
    if score == 0 then
        SCAN.verdict, SCAN.level = "АЧ не найден", 0
    elseif score <= 3 then
        SCAN.verdict, SCAN.level = "слабые признаки АЧ", 1
    elseif score <= 7 then
        SCAN.verdict, SCAN.level = "АЧ найден (средний риск)", 2
    else
        SCAN.verdict, SCAN.level = "АЧ найден (высокий риск)", 3
    end
    SCAN.execFound = probeExecutor()
    SCAN.detectors = collectDetectors()
    if #SCAN.execFound > 0 then
        local names = {}
        for i = 1, math.min(3, #SCAN.execFound) do table.insert(names, SCAN.execFound[i]) end
        table.insert(SCAN.detectors, 1, string.format("Экзекьютор виден проверкам: %d функц. (%s)",
            #SCAN.execFound, table.concat(names, ", ")))
    end
    SCAN.at = now()
    SCAN.count = (SCAN.count or 0) + 1
    composeLines()
end

-- ========== дамп кода античита ==========

local function scriptSource(inst)
    local ok, src = pcall(function() return inst.Source end)
    if ok and type(src) == "string" and #src > 0 then return src, "Source" end
    local tries = { "decompile", "getscriptsource", "dumpstring", "getscriptbytecode" }
    for i = 1, #tries do
        local fn = getExec(tries[i])
        if type(fn) == "function" then
            local ok2, res = pcall(fn, inst)
            if ok2 and type(res) == "string" and #res > 0 then return res, tries[i] end
        end
    end
    local gsenv = getExec("getsenv")
    if type(gsenv) == "function" then
        local ok3, env = pcall(gsenv, inst)
        if ok3 and type(env) == "table" then
            local keys = {}
            for k, v in pairs(env) do
                table.insert(keys, tostring(k) .. " (" .. type(v) .. ")")
            end
            table.sort(keys)
            if #keys > 0 then
                return "-- исходник недоступен, окружение скрипта:\n" .. table.concat(keys, "\n"), "getsenv"
            end
        end
    end
    return nil, nil
end

local function dumpAcCode()
    pcall(scanNow)
    local scripts = SCAN.scripts or {}
    local out = {}
    local placeId = safe(function() return game.PlaceId end)
    table.insert(out, "SpermaHub AC dump | place " .. tostring(placeId or "?") .. " | scripts: " .. #scripts)
    local okCount, failCount, totalBytes = 0, 0, 0
    for i = 1, #scripts do
        local inst = scripts[i]
        local nm = safe(function() return inst.Name end) or "?"
        local full = safe(function() return inst:GetFullName() end) or nm
        local cls = safe(function() return inst.ClassName end) or "?"
        local src, via = scriptSource(inst)
        if src then
            okCount = okCount + 1
            totalBytes = totalBytes + #src
            table.insert(out, "===== [" .. cls .. "] " .. full .. " (" .. tostring(via) .. ", " .. #src .. " bytes) =====")
            table.insert(out, src)
        else
            failCount = failCount + 1
            table.insert(out, "===== [" .. cls .. "] " .. full .. " - код недоступен =====")
        end
    end
    local text = table.concat(out, "\n")
    local savedPath = ""
    if type(writefile) == "function" then
        local path = "sperma_ac_dump.txt"
        if pcall(writefile, path, text) then savedPath = path end
    end
    DUMP.at = now()
    DUMP.count = #scripts
    DUMP.okCount = okCount
    DUMP.failCount = failCount
    DUMP.bytes = totalBytes
    DUMP.file = savedPath
    DUMP.text = text
    composeLines()
    return savedPath, okCount, failCount, #scripts
end

-- ========== спуфер / бупас ==========
local function restoreDisabled()
    for i = #SPOOF.restore, 1, -1 do
        local r = SPOOF.restore[i]
        if r.kind == "disabled" then
            pcall(function() r.inst.Disabled = false end)
            SPOOF.disabled[r.inst] = nil
            table.remove(SPOOF.restore, i)
        end
    end
    SPOOF.scripts = 0
end

local function restoreDetached()
    for i = #SPOOF.restore, 1, -1 do
        local r = SPOOF.restore[i]
        if r.kind == "parent" then
            pcall(function() if r.inst.Parent == nil then r.inst.Parent = r.old end end)
            SPOOF.detached[r.inst] = nil
            table.remove(SPOOF.restore, i)
        end
    end
    SPOOF.parts = 0
end

local function restoreHum()
    local s = SPOOF.humSaved
    if s and s.hum then
        pcall(function()
            local h = s.hum
            if type(s.orig.WalkSpeed) == "number" then h.WalkSpeed = s.orig.WalkSpeed end
            if type(s.orig.JumpPower) == "number" then h.JumpPower = s.orig.JumpPower end
            if type(s.orig.UseJumpPower) == "boolean" then h.UseJumpPower = s.orig.UseJumpPower end
        end)
    end
    SPOOF.humSaved = nil
end

local function applyScriptDisable()
    for i = 1, #SCAN.localScripts do
        local s = SCAN.localScripts[i]
        if not SPOOF.disabled[s] then
            local par = safe(function() return s.Parent end)
            if par ~= nil then
                local old = safe(function() return s.Disabled end)
                if old == false then
                    local ok = pcall(function() s.Disabled = true end)
                    if ok then
                        SPOOF.disabled[s] = true
                        table.insert(SPOOF.restore, { inst = s, kind = "disabled" })
                    end
                end
            end
        end
    end
    local count = 0
    for _ in pairs(SPOOF.disabled) do count = count + 1 end
    SPOOF.scripts = count
end

local function applyDetach()
    local function detach(inst)
        if SPOOF.detached[inst] then return end
        local par = safe(function() return inst.Parent end)
        if par then
            local ok = pcall(function() inst.Parent = nil end)
            if ok and safe(function() return inst.Parent end) == nil then
                SPOOF.detached[inst] = par
                table.insert(SPOOF.restore, { inst = inst, kind = "parent", old = par })
            end
        end
    end
    for i = 1, #SCAN.remotes do detach(SCAN.remotes[i]) end
    for i = 1, #SCAN.traps do detach(SCAN.traps[i]) end
    local count = 0
    for _ in pairs(SPOOF.detached) do count = count + 1 end
    SPOOF.parts = count
end

local function applyPhys(mode)
    local ch = LocalPlayer and LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if not SPOOF.humSaved or SPOOF.humSaved.hum ~= hum then
        SPOOF.humSaved = { hum = hum, orig = {
            WalkSpeed = safe(function() return hum.WalkSpeed end),
            JumpPower = safe(function() return hum.JumpPower end),
            UseJumpPower = safe(function() return hum.UseJumpPower end),
        } }
    end
    local changed = 0
    pcall(function()
        if type(hum.WalkSpeed) == "number" and math.abs(hum.WalkSpeed - 16) > 0.01 then
            hum.WalkSpeed = 16
            changed = changed + 1
        end
        if type(hum.JumpPower) == "number" and math.abs(hum.JumpPower - 50) > 0.01 then
            hum.JumpPower = 50
            changed = changed + 1
        end
        if hum.UseJumpPower == false then hum.UseJumpPower = true end
    end)
    if mode >= 2 then
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        if root then
            local v = safe(function() return root.AssemblyLinearVelocity end)
            if v == nil then v = safe(function() return root.Velocity end) end
            local limit = math.max(1, tonumber(C.spoof_vel) or 50)
            if v ~= nil then
                local okM, m = pcall(function() return v.Magnitude end)
                if okM and type(m) == "number" and m > limit then
                    local scaled = v * (limit / m)
                    pcall(function() root.AssemblyLinearVelocity = scaled end)
                    pcall(function() root.Velocity = scaled end)
                    changed = changed + 1
                end
            end
        end
    end
    SPOOF.flags = changed
end

local function applySpoof()
    local mode = math.floor(tonumber(C.ac_mode) or 0)
    if mode < 0 or mode > 2 then mode = 0 end
    SPOOF.flags = 0
    if mode <= 0 then
        if #SPOOF.restore > 0 then restoreDisabled(); restoreDetached() end
        if SPOOF.humSaved then restoreHum() end
        return
    end
    if C.spoof_scripts then applyScriptDisable() else restoreDisabled() end
    if mode >= 2 and C.spoof_parts then applyDetach() else restoreDetached() end
    if C.spoof_phys then applyPhys(mode) else restoreHum() end
end

local function setMode(m)
    m = math.floor(tonumber(m) or 0)
    if m < 0 or m > 2 then m = 0 end
    C.ac_mode = m
    applySpoof()
    setStatus("Спуфер: " .. MODE_NAMES[m + 1])
    composeLines()
end

-- ========== ноуклип ==========
local NOCLIP = { on = false, hud = false, saved = {} }

local function applyNoclip()
    if C.noclip == true then
        NOCLIP.on = true
        local ch = LocalPlayer and LocalPlayer.Character
        if not ch then return end
        local ok, d = pcall(function() return ch:GetDescendants() end)
        if not ok or type(d) ~= "table" then return end
        for i = 1, #d do
            local p = d[i]
            if safe(function() return p:IsA("BasePart") end) then
                if NOCLIP.saved[p] == nil then
                    local orig = safe(function() return p.CanCollide end)
                    NOCLIP.saved[p] = orig == true
                end
                pcall(function() if p.CanCollide ~= false then p.CanCollide = false end end)
            end
        end
    elseif NOCLIP.on then
        NOCLIP.on = false
        for p, orig in pairs(NOCLIP.saved) do
            pcall(function() p.CanCollide = orig end)
        end
        NOCLIP.saved = {}
    end
end

-- ========== панель отчёта на экране ==========
local HUD = { lines = {}, ready = false }

local function ensureHud()
    if HUD.ready then return true end
    if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then return false end
    local ok = pcall(function()
        for i = 1, 16 do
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

local function hudTick()
    if not ensureHud() then return end
    local show = C.ac_hud == true
    local lines = SCAN.lines or {}
    for i = 1, 16 do
        local t = HUD.lines[i]
        local entry = show and lines[i] or nil
        pcall(function()
            if entry then
                t.Text = entry[1]
                t.Color = entry[2]
                t.Visible = true
            else
                t.Visible = false
            end
        end)
    end
end

-- ========== меню ==========
-- Отчёт для буфера: только ASCII, чтобы в консоли/блокноте не было кракозябр.
-- Пары [нижняя, ВЕРХНЯЯ, латиница]; строки в Lua байтовые, поэтому меняем целые буквы.
local TRANSLIT = {
    { "а", "А", "a" }, { "б", "Б", "b" }, { "в", "В", "v" }, { "г", "Г", "g" },
    { "д", "Д", "d" }, { "е", "Е", "e" }, { "ё", "Ё", "e" }, { "ж", "Ж", "zh" },
    { "з", "З", "z" }, { "и", "И", "i" }, { "й", "Й", "y" }, { "к", "К", "k" },
    { "л", "Л", "l" }, { "м", "М", "m" }, { "н", "Н", "n" }, { "о", "О", "o" },
    { "п", "П", "p" }, { "р", "Р", "r" }, { "с", "С", "s" }, { "т", "Т", "t" },
    { "у", "У", "u" }, { "ф", "Ф", "f" }, { "х", "Х", "h" }, { "ц", "Ц", "ts" },
    { "ч", "Ч", "ch" }, { "ш", "Ш", "sh" }, { "щ", "Щ", "sch" }, { "ъ", "Ъ", "" },
    { "ы", "Ы", "y" }, { "ь", "Ь", "" }, { "э", "Э", "e" }, { "ю", "Ю", "yu" },
    { "я", "Я", "ya" },
}
local ASCII_MAP = { ["×"] = "x", ["•"] = "-", ["—"] = "-", ["–"] = "-", ["…"] = "...", ["«"] = "'", ["»"] = "'" }

local function toAscii(s)
    s = tostring(s or "")
    for i = 1, #TRANSLIT do
        local t = TRANSLIT[i]
        local lat = t[3]
        local cap = #lat > 0 and lat:upper() or ""
        s = s:gsub(t[1], lat)
        s = s:gsub(t[2], cap)
    end
    for k, v in pairs(ASCII_MAP) do s = s:gsub(k, v) end
    return s
end

local GUI_OK, GUI_ERR = false, nil

local function buildMenu(tab)
    local main = tab:Section("ЧЕКЕР АНТИЧИТА", "Left")
    main:Toggle(reg("ac_auto"), "Авто-скан античита", true)
    main:SliderInt(reg("ac_interval"), "Интервал скана, сек", 2, 30, 5)
    main:Button("Сканировать сейчас", function()
        local ok, err = pcall(scanNow)
        if not ok then setStatus("Скан упал: " .. tostring(err)); return end
        setStatus("Скан: " .. SCAN.verdict .. " (риск " .. tostring(SCAN.score) .. ")")
    end)
    main:Button("Отчёт в уведомление", function()
        setStatus("АЧ: " .. SCAN.verdict .. " | риск " .. tostring(SCAN.score)
            .. " | скриптов: " .. tostring(#SCAN.localScripts)
            .. " | ремоутов: " .. tostring(#SCAN.remotes)
            .. " | ловушек: " .. tostring(#SCAN.traps))
    end)
    main:Button("Скопировать отчёт (латиницей)", function()
        if type(setclipboard) ~= "function" then setStatus("Нет setclipboard"); return end
        local flat = toAscii(SCAN.text or "")
        local ok = pcall(setclipboard, flat)
        setStatus(ok and "Отчёт скопирован (ASCII, без кракозябр)" or "Не удалось скопировать")
    end)
    main:Button("Слить код АЧ в файл (sperma_ac_dump.txt)", function()
        local ok, path, dumped, failed, total = pcall(dumpAcCode)
        if not ok then setStatus("Дамп упал: " .. tostring(path)); return end
        setStatus("Код АЧ: " .. tostring(dumped) .. " из " .. tostring(total)
            .. ", недоступно: " .. tostring(failed)
            .. (path ~= "" and (", файл: " .. tostring(path)) or ", файл не записан"))
    end)
    main:Button("Код АЧ в буфер обмена", function()
        if type(setclipboard) ~= "function" then setStatus("Нет setclipboard"); return end
        local ok, path, dumped, failed, total = pcall(dumpAcCode)
        if not ok then setStatus("Дамп упал: " .. tostring(path)); return end
        local okC = pcall(setclipboard, DUMP.text or "")
        setStatus(okC and ("Код АЧ в буфере: " .. tostring(dumped) .. " из " .. tostring(total))
            or "Не удалось скопировать код")
    end)
    main:Toggle(reg("ac_hud"), "Панель отчёта на экране", true)
    main:Text("Ищет игровые АЧ Roblox (Sentinel, Krypton, Aegis, AntiCheat и др.), их ремоуты и ловушки.")
    main:Text("Hyperion/Byfron — анти-тампер самого Roblox, скриптом из Lua не проверяется и не отключается.")
    main:Text("Серверные Script, обфускацию и серверные проверки клиент не видит.")
    main:Text("Код АЧ берётся через Source / decompile / getscriptbytecode / getsenv — что доступно в твоём экзекьюторе.")

    local sp = tab:Section("СПУФЕР / БУПАС", "Right")
    sp:Button("Спуфер: ВЫКЛ", function() setMode(0) end)
    sp:Button("Попробовать выключить наполовину (HALF)", function() setMode(1) end)
    sp:Button("Попробовать фулл бупас (FULL)", function() setMode(2) end)
    sp:Toggle(reg("spoof_phys"), "Спуфить физику персонажа в норму", true)
    sp:Toggle(reg("spoof_scripts"), "Гасить найденные LocalScript АЧ", true)
    sp:Toggle(reg("spoof_parts"), "Обезвреживать ремоуты и ловушки (FULL)", true)
    sp:SliderInt(reg("spoof_vel"), "Лимит скорости, студ/с (FULL)", 16, 200, 50)
    sp:Toggle(reg("noclip"), "Ноуклип (проходить сквозь стены)", false)
    sp:Text("HALF: ходьба 16 и прыжок 50 в норму + Disabled найденным LocalScript АЧ.")
    sp:Text("FULL: то же + ремоуты и ловушки убираются локально + лимит скорости.")
    sp:Text("Следы экзекьютора (getgenv, hookfunction и т.п.) из Lua не скрываются.")
    sp:Text("Осторожно: SERVER-ватчдог (как у Krypton/Sentinel) может заметить, что клиентские проверки замолчали.")
    sp:Text("Ноуклип: CanCollide = false у частей своего персонажа; при выключении всё возвращается.")
    sp:Text("Выкл — спуфер возвращает все изменённые значения и объекты.")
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

composeLines()
pcall(scanNow)

Bind(RunService.RenderStepped, function()
    pull()
    hudTick()
end)

Bind(RunService.Heartbeat, function()
    if C.ac_auto and (now() - (SCAN.at or -1000)) >= math.max(1, tonumber(C.ac_interval) or 5) then
        pcall(scanNow)
    end
    applySpoof()
    applyNoclip()
    if math.floor(tonumber(C.ac_mode) or 0) > 0 or NOCLIP.on ~= NOCLIP.hud then
        NOCLIP.hud = NOCLIP.on
        composeLines()
    end
end)

_G.__SPERMAHUB_CLEANUP = function()
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    for i = #Conns, 1, -1 do Conns[i] = nil end
    pcall(restoreDisabled)
    pcall(restoreDetached)
    pcall(restoreHum)
    C.noclip = false
    pcall(applyNoclip)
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
    pcall(notify, "Загружен. Вкладка SpermaHub: чекер АЧ и спуфер (ВЫКЛ / ПОЛОВИНА / ФУЛЛ).", "SpermaHub", 5)
end
