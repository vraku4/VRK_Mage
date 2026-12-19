local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local PvP = {}
NS.PvP = PvP

local BLINKABLE_CC = {
    "hammer of justice", "kidney shot", "cheap shot", "bash", "pounce",
    "charge stun", "intercept stun", "concussion blow", "blackout", "impact",
    "war stomp", "intimidation", "entangling roots", "frost nova", "freeze",
    "frostbite", "web", "net", "entrapment", "immobilize",
}

local STEALTH_OPENERS = { "cheap shot", "sap", "pounce", "ambush", "garrote" }

-- #124 & #125 Extended Classic / Forever immune & high-value buffs!
local ENEMY_IMMUNE_BUFFS = {
    ["divine shield"]                = "DIVINE SHIELD (IMMUNE!)",
    ["ice block"]                    = "ICE BLOCK (IMMUNE!)",
    ["blessing of protection"]       = "BoP (IMMUNE PHYS)",
    ["cloak of shadows"]             = "CLOAK OF SHADOWS (SPELL IMMUNE!)",
    ["anti-magic shell"]             = "ANTI-MAGIC SHELL!",
    ["limited invulnerability potion"] = "LIP (PHYS IMMUNE!)",
    ["spell reflection"]             = "SPELL REFLECTION — STOP CAST!",
    ["deterrence"]                   = "DETERRENCE (DEFLECT!)",
    ["evasion"]                      = "EVASION (MELEE DODGE)",
    ["grounding totem"]              = "GROUNDING TOTEM — WAND/R1 FIRST!",
}

local HIGH_VALUE_ENEMY_BUFFS = {
    ["power infusion"]          = "Power Infusion",
    ["innervate"]               = "Innervate",
    ["blessing of freedom"]     = "Blessing of Freedom",
    ["blessing of protection"]  = "Blessing of Protection",
    ["blessing of sacrifice"]   = "Blessing of Sacrifice",
    ["free action potion"]      = "Free Action Potion",
    ["living action potion"]    = "Living Action Potion",
    ["will of the forsaken"]    = "Will of the Forsaken",
    ["shadow ward"]             = "Shadow Ward",
    ["ice barrier"]             = "Ice Barrier",
    ["arcane power"]            = "Arcane Power",
    ["heroism"]                 = "Heroism",
    ["bloodlust"]               = "Bloodlust",
    ["combustion"]              = "Combustion",
    ["icy veins"]               = "Icy Veins",
    ["avenging wrath"]          = "Avenging Wrath",
}

local HEAL_CASTS = { "greater heal", "flash heal", "healing touch", "regrowth", "holy light", "flash of light", "healing wave", "chain heal", "penance", "tranquility" }
local PVP_CC_CASTS = { "fear", "psychic scream", "polymorph", "cyclone", "mind control", "seduction", "hex", "hibernate", "sleep" }

local spottedHealers = {}
local lastCCAlarm = 0
local lastStealthWarn = 0
local sessionStartHK = nil
local sessionStartHonor = nil
local duelStartTime = 0
local duelOpponentClass = nil

-- #121 Accurate Polymorph DR (18s after aura ENDS!)
local polyDR = {}
local DR_LABELS = { [1] = "50% (Next Sheep)", [2] = "25% (Next Sheep)", [3] = "IMMUNE!" }

-- #122 Counterspell Lockout Bar
local csLockEnd = 0
local csLockDur = 6
local csLockText = ""

-- #123 Independent Frost Nova Bar
local novaEndTime = 0
local NOVA_DURATION = 8.0

local function MatchesList(low, list)
    for i = 1, #list do
        if string.find(low, list[i], 1, true) then return true end
    end
    return false
end

local function GetClassColoredName(unit)
    local nm = NS.Readable(UnitName(unit)) or "Player"
    local okC, _, cls = pcall(UnitClass, unit)
    cls = okC and NS.Readable(cls) or nil
    if cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls] then
        local c = RAID_CLASS_COLORS[cls]
        return string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, nm)
    end
    return nm
end

function PvP:IsActive()
    return (self.novaBar and self.novaBar:IsShown()) or (self.csBar and self.csBar:IsShown())
end

function PvP:ResetSpottedHealers()
    wipe(spottedHealers) -- #126
end

function PvP:OnBattlefieldUpdate()
    -- Placeholder hook for BG tracking / honor delta
end

function PvP:SeedPvPSession()
    if GetPVPLifetimeStats then
        local ok, hk = pcall(GetPVPLifetimeStats)
        sessionStartHK = ok and NS.Readable(hk) or 0
    end
    if GetPVPSessionStats then
        local ok, _, honor = pcall(GetPVPSessionStats)
        sessionStartHonor = ok and NS.Readable(honor) or 0
    end
end

function PvP:OnDuelRequested(challenger)
    challenger = NS.Readable(challenger) or "Opponent"
    duelStartTime = GetTime()
    duelOpponentClass = nil
    if UnitExists("target") and UnitClass then
        local okC, _, cls = pcall(UnitClass, "target")
        if okC then duelOpponentClass = NS.Readable(cls) end
    end
    NS.Print("|cffffcc33Duel vs " .. challenger .. ":|r Check Armor, Intellect, Ice Barrier, Mana Gem!")
end

-- #129 Duel Stats v2 (fled from + per-class win rate + reset!)
function PvP:OnSystemMessage(msg)
    msg = NS.Readable(msg)
    if type(msg) ~= "string" or not VRKMageDB then return end
    local myName = NS.Readable(UnitName and UnitName("player"))
    if not myName then return end
    local winner, loser = string.match(msg, "^(.-) has defeated (.-) in a duel")
    if not winner then
        loser, winner = string.match(msg, "^(.-) has fled from (.-) in a duel")
    end
    if not winner or not loser then return end
    local dur = duelStartTime > 0 and (GetTime() - duelStartTime) or 0
    duelStartTime = 0

    VRKMageDB.duelStats = VRKMageDB.duelStats or {}
    local opp = (winner == myName) and loser or ((loser == myName) and winner or nil)
    if not opp then return end
    VRKMageDB.duelStats[opp] = VRKMageDB.duelStats[opp] or { w = 0, l = 0, totalDur = 0, cls = duelOpponentClass }
    local s = VRKMageDB.duelStats[opp]
    s.totalDur = (s.totalDur or 0) + dur
    if winner == myName then
        s.w = s.w + 1
        NS.Print(string.format("|cff33ff99Duel Victory vs %s!|r Record: %dW - %dL (%.0fs)", opp, s.w, s.l, dur))
    else
        s.l = s.l + 1
        NS.Print(string.format("|cffff5555Duel Defeat vs %s.|r Record: %dW - %dL (%.0fs)", opp, s.w, s.l, dur))
    end
end

function PvP:PrintDuelStats(doReset)
    if doReset then
        if VRKMageDB then VRKMageDB.duelStats = {} end
        NS.Print("Duel stats reset.")
        return
    end
    local ds = VRKMageDB and VRKMageDB.duelStats
    if not ds or not next(ds) then NS.Print("No duels recorded yet."); return end
    NS.Print("|cffffcc33=== VRK Mage Duel Records ===|r")
    local tw, tl, td, cnt = 0, 0, 0, 0
    for opp, s in pairs(ds) do
        tw, tl = tw + (s.w or 0), tl + (s.l or 0)
        td = td + (s.totalDur or 0)
        cnt = cnt + (s.w or 0) + (s.l or 0)
        NS.Print(string.format("  vs |cff69ccf0%s|r: |cff33ff99%dW|r - |cffff5555%dL|r", opp, s.w or 0, s.l or 0))
    end
    local avg = cnt > 0 and (td / cnt) or 0
    local wr = cnt > 0 and (tw / cnt * 100) or 0
    NS.Print(string.format("  Total: %dW-%dL (%.0f%% WR, avg %.0fs)", tw, tl, wr, avg))
end

function PvP:PrintPvPStats()
    local curHK, sessHonor = 0, 0
    if GetPVPLifetimeStats then
        local ok, hk = pcall(GetPVPLifetimeStats)
        curHK = ok and NS.Readable(hk) or 0
    end
    if GetPVPSessionStats then
        local ok, _, h = pcall(GetPVPSessionStats)
        sessHonor = ok and NS.Readable(h) or 0
    end
    local delta = math.max(0, (tonumber(curHK) or 0) - (tonumber(sessionStartHK) or 0))
    NS.Print(string.format("|cffff6655PvP Session:|r +%d HK | Honor: %d (Lifetime HK: %d)", delta, tonumber(sessHonor) or 0, tonumber(curHK) or 0))
end

function PvP:Init()
    if self.novaBar then return end

    -- #123 Independently movable Frost Nova Root Bar
    local nb = CreateFrame("StatusBar", "VRKMageNovaBar", UIParent, "BackdropTemplate")
    nb:SetSize(210, 16)
    nb:SetPoint("CENTER", UIParent, "CENTER", 0, 155)
    nb:SetFrameStrata("MEDIUM")
    nb:SetMovable(true)
    nb:EnableMouse(false)
    nb:RegisterForDrag("LeftButton")
    nb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    nb:SetStatusBarColor(0.35, 0.85, 1.00, 0.95)
    nb:SetMinMaxValues(0, NOVA_DURATION)
    nb:SetValue(0)
    nb:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    nb:SetBackdropColor(0.04, 0.08, 0.14, 0.88)
    nb:SetBackdropBorderColor(0.35, 0.85, 1.00, 0.92)
    nb:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    nb:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "novaPos") end
    end)
    local nTxt = nb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nTxt:SetPoint("CENTER")
    nTxt:SetShadowOffset(1, -1)
    self.novaText = nTxt
    nb:Hide()
    self.novaBar = nb

    -- #122 Counterspell Lockout Bar
    local cb = CreateFrame("StatusBar", "VRKMageCSLockBar", UIParent, "BackdropTemplate")
    cb:SetSize(210, 15)
    cb:SetPoint("TOP", nb, "BOTTOM", 0, -3)
    cb:SetFrameStrata("MEDIUM")
    cb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    cb:SetStatusBarColor(0.92, 0.32, 0.95, 0.95)
    cb:SetMinMaxValues(0, 6)
    cb:SetValue(0)
    cb:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 6,
        insets   = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    cb:SetBackdropColor(0.10, 0.04, 0.12, 0.88)
    cb:SetBackdropBorderColor(0.95, 0.35, 1.00, 0.90)
    local cTxt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cTxt:SetPoint("CENTER")
    cTxt:SetShadowOffset(1, -1)
    self.csText = cTxt
    cb:Hide()
    self.csBar = cb

    self:ApplySettings()
end

function PvP:ApplySettings()
    if not self.novaBar or not VRKMageDB then return end
    local cfg = VRKMageDB
    self.novaBar:SetScale(cfg.scale or 1.0)
    self.novaBar:EnableMouse(not cfg.locked)
    if cfg.novaPos and cfg.novaPos.point then
        self.novaBar:ClearAllPoints()
        self.novaBar:SetPoint(cfg.novaPos.point, UIParent, cfg.novaPos.relPoint or cfg.novaPos.point, cfg.novaPos.x or 0, cfg.novaPos.y or 155)
    end
    if not cfg.locked then
        self.novaBar:SetValue(5)
        self.novaText:SetText("Frost Nova Bar (Drag)")
        self.novaBar:Show()
    elseif novaEndTime <= GetTime() then
        self.novaBar:Hide()
    end
end

function PvP:OnFrostNovaCast()
    if VRKMageDB and (VRKMageDB.alertDefensives == false or VRKMageDB.showNovaBar == false) then return end
    -- Slight delay to confirm debuff wasn't resisted when targeting an enemy
    C_Timer.After(0.15, function()
        local applied = true
        if UnitExists("target") and UnitCanAttack("player", "target") and CheckInteractDistance then
            local ok, close = pcall(CheckInteractDistance, "target", 3)
            if ok and NS.Readable(close) == true then
                local debuff = false
                if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                    for i = 1, 40 do
                        local okA, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
                        if not okA or not a then break end
                        local n = NS.Readable(a.name)
                        if type(n) == "string" and string.find(string.lower(n), "frost nova", 1, true) then debuff = true; break end
                    end
                end
                applied = debuff
            end
        end
        if applied and self.novaBar then
            novaEndTime = GetTime() + NOVA_DURATION
            self.novaBar:SetMinMaxValues(0, NOVA_DURATION)
            self.novaBar:SetValue(NOVA_DURATION)
            self.novaBar:Show()
        end
    end)
end

function PvP:OnCounterspellSuccess(victim, spellName, duration)
    csLockDur = duration or 6
    csLockEnd = GetTime() + csLockDur
    csLockText = string.format("KICKED %s (%s)", victim or "Target", spellName or "Spell")
    if self.csBar then
        self.csBar:SetMinMaxValues(0, csLockDur)
        self.csBar:SetValue(csLockDur)
        self.csBar:Show()
    end
end

function PvP:OnTargetCastUpdate()
    -- Trigger quick re-evaluation when hostile player starts casting
end

function PvP:OnPolymorphPlayerTarget(unit)
    unit = unit or "target"
    if not UnitExists(unit) or not UnitIsPlayer(unit) or not UnitCanAttack("player", unit) then return end
    local key = (UnitGUID and NS.Readable(UnitGUID(unit))) or NS.Readable(UnitName(unit))
    if not key then return end
    local now = GetTime()
    local rec = polyDR[key]
    if not rec or (rec.resetAt > 0 and now >= rec.resetAt) then
        polyDR[key] = { stage = 1, resetAt = now + 28 } -- updated cleanly on aura end!
    else
        rec.stage = math.min(3, (rec.stage or 1) + 1)
        rec.resetAt = now + 28
    end
end

function PvP:OnPolymorphEnded(guid)
    local rec = guid and polyDR[guid]
    if rec then
        rec.resetAt = GetTime() + 18.0 -- standard 18s DR reset after aura ends!
    end
end

function PvP:GetTargetPolyDRAlert()
    if not UnitExists("target") or not UnitIsPlayer("target") or not UnitCanAttack("player", "target") then return nil end
    local key = (UnitGUID and NS.Readable(UnitGUID("target"))) or NS.Readable(UnitName("target"))
    local rec = key and polyDR[key]
    if not rec then return nil end
    local rem = rec.resetAt - GetTime()
    if rem <= 0 then polyDR[key] = nil; return nil end
    local lbl = DR_LABELS[rec.stage] or "IMMUNE!"
    if rec.stage >= 3 then
        return string.format("|cffff4444POLY DR: IMMUNE! (Reset %.0fs)|r", rem), 1.0, 0.25, 0.25
    end
    return string.format("|cffffcc44POLY DR: %s (Reset %.0fs)|r", lbl, rem), 1.0, 0.80, 0.25
end

function PvP:GetPriorityAlert(buffs, debuffs)
    local cfg = VRKMageDB or {}
    local inCombat = InCombatLockdown and InCombatLockdown()
    local now = GetTime()

    -- #128 Stealth opener instant warning
    if cfg.alertDefensives ~= false and debuffs then
        for dName in pairs(debuffs) do
            if MatchesList(dName, STEALTH_OPENERS) and (now - lastStealthWarn) >= 4.0 then
                lastStealthWarn = now
                NS.PlaySoundKey("bell")
                return "|cffff2244STEALTH OPENER (" .. dName:upper() .. ") -> BLINK / ICE BLOCK!|r", 1.0, 0.15, 0.25
            end
        end
    end

    if cfg.alertDefensives ~= false and debuffs and NS.IsSpellKnownByName("Blink") and NS.IsSpellReady("Blink") then
        for dName in pairs(debuffs) do
            if MatchesList(dName, BLINKABLE_CC) then
                return "|cff55eeffSTUNNED / ROOTED -> BLINK READY!|r", 0.30, 0.90, 1.0
            end
        end
    end

    if cfg.alertDefensives ~= false and inCombat and buffs and buffs["mana shield"] then
        local _, _, manaPct = NS.GetPlayerManaSafe()
        if manaPct <= 30 then
            return "|cffff5544CANCEL MANA SHIELD! (Low Mana " .. math.floor(manaPct) .. "%)|r", 1.0, 0.30, 0.25
        end
    end

    if UnitExists("target") and UnitIsPlayer("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") then
        local cName = NS.GetUnitCastSafe("target")
        if type(cName) == "string" and cName ~= "" then
            local lowC = string.lower(cName)
            if MatchesList(lowC, PVP_CC_CASTS) then
                if (now - lastCCAlarm) >= 2.5 then
                    lastCCAlarm = now
                    NS.PlaySoundKey("bell")
                end
                return "|cffff2244INCOMING PvP CC: " .. cName .. " -> KICK / BLINK!|r", 1.0, 0.15, 0.25
            elseif MatchesList(lowC, HEAL_CASTS) then
                local colored = GetClassColoredName("target")
                local rawName = NS.Readable(UnitName("target")) or "Player"
                if not spottedHealers[rawName] then
                    spottedHealers[rawName] = true
                    NS.Print("|cff33ff99[PvP Healer Spotted]:|r " .. colored .. " (" .. cName .. ")")
                end
                return "|cff33ff99ENEMY HEALER:|r " .. colored .. " (" .. cName .. ")!", 0.25, 0.95, 0.55
            end
        end
    end

    -- #132 Stop-cast alert if immune/reflect pops while player is casting!
    if cfg.alertEnemyBuffs ~= false and UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") then
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local playerCasting = (UnitCastingInfo and NS.Readable(UnitCastingInfo("player")) ~= nil)
            for i = 1, 40 do
                local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HELPFUL")
                if not ok or not aura then break end
                local bName = NS.Readable(aura.name)
                if type(bName) == "string" then
                    local lowB = string.lower(bName)
                    if ENEMY_IMMUNE_BUFFS[lowB] then
                        local prefix = playerCasting and "|cffff1122STOP CAST! " or "|cffff4444"
                        return prefix .. ENEMY_IMMUNE_BUFFS[lowB] .. "|r", 1.0, 0.20, 0.20
                    end
                    local nice = HIGH_VALUE_ENEMY_BUFFS[lowB]
                    if nice then
                        if NS.IsSpellKnownByName("Spellsteal") and NS.IsSpellInRangeSafe("Spellsteal", "target") then
                            return "|cffff66ffSPELLSTEAL: " .. nice .. "!|r", 0.95, 0.40, 1.0
                        else
                            return "|cffffaa33ENEMY BUFF: " .. nice .. "!|r", 1.0, 0.68, 0.20
                        end
                    end
                end
            end
        end
    end

    if cfg.alertPoly ~= false then
        local drMsg, r, g, b = self:GetTargetPolyDRAlert()
        if drMsg then return drMsg, r, g, b end
    end
    return nil
end

function PvP:OnUpdate()
    local now = GetTime()
    if self.novaBar and self.novaBar:IsShown() and (not VRKMageDB or VRKMageDB.locked) then
        local rem = novaEndTime - now
        if rem <= 0 then
            self.novaBar:Hide()
            novaEndTime = 0
        else
            self.novaBar:SetValue(rem)
            if rem <= 2.0 then
                self.novaBar:SetStatusBarColor(1.00, 0.78, 0.20, 0.98)
                self.novaText:SetText(string.format("|cffffdd44NOVA ENDING! (%.1fs)|r", rem))
            else
                self.novaBar:SetStatusBarColor(0.35, 0.85, 1.00, 0.95)
                self.novaText:SetText(string.format("Frost Nova Root: %.1fs", rem))
            end
        end
    end

    if self.csBar and self.csBar:IsShown() then
        local rem = csLockEnd - now
        if rem <= 0 then
            self.csBar:Hide()
            csLockEnd = 0
        else
            self.csBar:SetValue(rem)
            self.csText:SetText(string.format("%s — %.1fs", csLockText, rem))
        end
    end
end
