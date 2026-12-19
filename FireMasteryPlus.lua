local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- FireMasteryPlus.lua — VRK_Mage v6.9.0 (#1111–#1130)
-- #1111 Improved Scorch (5/5) Live Timer Bar (VRKMageScorchBar)
-- #1112 Scorch-Refresh Safe-Cast Predictor (1.5s vs rem)
-- #1113 Multi-Mage Scorch Role Assigner (VRKM SCORCH:<name>)
-- #1114 Ignite Live 4s Refresh Window Tracker
-- #1115 Rolling-Ignite Threat Warning (group/raid)
-- #1116 Hot Streak / Heating Up State Tracker (<3s expiry alert)
-- #1117 Hot Streak Reaction-Time Tracker (ms samples)
-- #1118 Double-Proc CC + Hot Streak Resolver ("PYRO FIRST!")
-- #1119 Hardcast-Pyroblast Warning (no Hot Streak / PoM)
-- #1120 Combustion Charge & Stack Counter
-- #1121 Combustion Cycle Scorecard (on fade)
-- #1122 Combustion + Trinket + PoM Alignment ETA
-- #1123 Combustion Hold-for-5/5-Scorch Gate
-- #1124 Fireball vs Frostfire Bolt Live Chooser
-- #1125 Fireball DoT Uptime Tracker
-- #1126 Living Bomb Duration Tracker (WoW Forever)
-- #1127 Fire Blast Execute / Weave Window Helper
-- #1128 Compact Movable Fire Mode Pill (VRKMageFireModePill)
-- #1129 Scorch vs Fireball TTK Break-Even Cap (<18s skip ramp)
-- #1130 Fire Crit-Streak & Hot-Hand Alert
-- ============================================================
local FM = {}
NS.FireMasteryPlus = FM

local hsAppearedAt = 0
local lastHSActive = false
local hsReactions = {}
FM.hsReactions = hsReactions

local scorchLeader = nil
local combustCycle = { active = false, startT = 0, fb = 0, pyro = 0, scorch = 0, blast = 0 }
local lastIgniteWarn = 0
local lastHardPyroWarn = 0
local lastCCPyroWarn = 0
local lastHSExpiryWarn = 0
local lastCritNotice = 0
local fireCritStreak = 0

local FIRE_MODES = { "boss", "aoe", "pyro", "save" }
local FIRE_MODE_COLORS = {
    boss = "|cffff7a29BOSS|r",
    aoe  = "|cffffaa22AOE|r",
    pyro = "|cffff4422PYRO|r",
    save = "|cffffcc55SAVE|r",
}

local function GetSpellCastSec(spellName, fallback)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellName)
        if ok and type(info) == "table" then
            local ct = NS.Readable(info.castTime)
            if type(ct) == "number" and ct > 0 then return ct / 1000 end
        end
    end
    return fallback or 1.5
end

-- #1111 Scorch debuff helper
local function GetScorchInfo(targetDebuffs)
    if type(targetDebuffs) ~= "table" then return 0, 0 end
    local a = targetDebuffs["fire vulnerability"] or targetDebuffs["improved scorch"]
    if not a then return 0, 0 end
    local stacks = (type(a.stacks) == "number") and a.stacks or 1
    local rem = (type(a.expire) == "number" and a.expire > 0) and math.max(0, a.expire - GetTime()) or 0
    return stacks, rem
end

-- #1112 Scorch-Refresh Safe-Cast Predictor
function FM:ShouldRefreshScorch(targetDebuffs)
    local stacks, rem = GetScorchInfo(targetDebuffs)
    local castS = GetSpellCastSec("Scorch", 1.5)
    if stacks < 5 then return true, string.format("Stack %d/5", stacks + 1) end
    if rem > 0 and rem <= (castS + 2.8) then
        return true, string.format("Refresh now (%.1fs left)", rem)
    end
    return false, string.format("5/5 safe (%.1fs)", rem)
end

-- #1113 Multi-Mage Scorch Role Assigner
function FM:SetScorchLeader(name, broadcast)
    if not name or name == "" then
        scorchLeader = NS.Readable(UnitName and UnitName("player")) or "Me"
    else
        scorchLeader = name
    end
    if NS.SpecMastery then NS.SpecMastery.scorchAssignee = scorchLeader end
    if broadcast and C_ChatInfo and C_ChatInfo.SendAddonMessage and IsInGroup and IsInGroup() then
        local chan = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
        pcall(C_ChatInfo.SendAddonMessage, "VRKM", "SCORCH:" .. scorchLeader, chan)
    end
    NS.Print("|cffff7a29[Scorch Role]|r Assigned to: |cffffffff" .. tostring(scorchLeader) .. "|r")
end

function FM:OnAddonMessage(prefix, msg)
    if NS.Readable(prefix) ~= "VRKM" then return end
    msg = NS.Readable(msg)
    if type(msg) ~= "string" then return end
    local who = string.match(msg, "^SCORCH:(.+)$")
    if who and who ~= "" then
        scorchLeader = who
        if NS.SpecMastery then NS.SpecMastery.scorchAssignee = who end
        NS.Print("|cffff7a29[Scorch Sync]|r Lead is now: |cffffffff" .. who .. "|r")
    end
end

function FM:GetScorchLeader()
    return scorchLeader
end

-- #1114 Ignite Window, #1125 Fireball DoT, #1126 Living Bomb
function FM:GetFireDoTs(targetDebuffs)
    if type(targetDebuffs) ~= "table" then return 0, 0, 0 end
    local now = GetTime()
    local function RemOf(key)
        local a = targetDebuffs[key]
        if a and type(a.expire) == "number" and a.expire > 0 then
            return math.max(0, a.expire - now)
        end
        return 0
    end
    return RemOf("ignite"), RemOf("fireball"), RemOf("living bomb")
end

-- #1122 Combustion + Trinket + PoM Alignment ETA
function FM:GetAlignmentETA()
    local maxWait, parts = 0, {}
    local function Check(lbl, ready, rem)
        if not ready and rem > maxWait then maxWait = rem end
        if not ready and rem > 0.5 then parts[#parts + 1] = string.format("%s(%.0fs)", lbl, rem) end
    end
    if NS.IsSpellKnownByName("Combustion") then
        local r, rem = NS.IsSpellReady("Combustion")
        Check("Combust", r, rem)
    end
    if NS.IsSpellKnownByName("Presence of Mind") then
        local r, rem = NS.IsSpellReady("Presence of Mind")
        Check("PoM", r, rem)
    end
    if GetInventoryItemCooldown then
        for _, slot in ipairs({ 13, 14 }) do
            local ok, s, d, e = pcall(GetInventoryItemCooldown, "player", slot)
            if ok and NS.Readable(e) ~= 0 then
                s, d = NS.Readable(s) or 0, NS.Readable(d) or 0
                if d > 1.5 then Check("T" .. slot, false, math.max(0, (s + d) - GetTime())) end
            end
        end
    end
    return maxWait, parts
end

-- #1123 Combustion Hold-for-5/5-Scorch Gate
function FM:CanCombustCleanly(targetDebuffs)
    local stacks = GetScorchInfo(targetDebuffs)
    if stacks >= 5 then return true, "5/5 Scorch READY — POP COMBUSTION!" end
    return false, string.format("Need %d more Scorch stack(s) first!", 5 - stacks)
end

-- #1124 Fireball vs Frostfire Bolt Live Chooser
function FM:GetBestMainNuke()
    local hasFFB = NS.IsSpellKnownByName("Frostfire Bolt")
    if hasFFB and not NS.IsTargetImmuneToSchool("FROST") and not NS.IsTargetImmuneToSchool("FIRE") then
        return "Frostfire Bolt", "Double-school scaling"
    elseif NS.IsTargetImmuneToSchool("FIRE") then
        return "Frostbolt", "Target FIRE IMMUNE!"
    end
    return "Fireball", "Core Fire nuke"
end

-- #1127 Fire Blast Weave/Execute Check
function FM:ShouldFireBlast(targetHpPct)
    if not (NS.IsSpellKnownByName("Fire Blast") and NS.IsSpellReady("Fire Blast")) then return false, nil end
    if not NS.IsSpellInRangeSafe("Fire Blast", "target") then return false, nil end
    if targetHpPct and targetHpPct <= 15 then return true, "Execute (<15% HP)" end
    local spd = GetUnitSpeed and NS.Readable(GetUnitSpeed("player")) or 0
    if type(spd) == "number" and spd > 0.1 then return true, "Moving instant weave" end
    return false, nil
end

-- #1129 Scorch vs Fireball TTK Break-Even Cap
function FM:ShouldSkipScorchForTTK(ttk)
    return (ttk and ttk > 0 and ttk < 18)
end

-- #1111 Scorch Bar UI
function FM:InitScorchBar()
    if self.scorchBar then return end
    local sb = CreateFrame("StatusBar", "VRKMageScorchBar", UIParent, "BackdropTemplate")
    sb:SetSize(176, 14)
    sb:SetPoint("CENTER", UIParent, "CENTER", 220, 60)
    sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    sb:SetStatusBarColor(1.0, 0.48, 0.14, 0.95)
    sb:SetMinMaxValues(0, 30)
    sb:SetValue(0)
    sb:SetMovable(true); sb:EnableMouse(false); sb:SetClampedToScreen(true)
    sb:RegisterForDrag("LeftButton")
    sb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 5, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    sb:SetBackdropColor(0.08, 0.03, 0.02, 0.86)
    sb:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    sb:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "scorchBarPos") end end)
    local txt = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER"); txt:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    sb.text = txt
    sb:Hide()
    self.scorchBar = sb
end

-- #1128 Fire Mode Pill (BOSS | AOE | PYRO | SAVE)
function FM:InitModePill()
    if self.modePill then return end
    local f = CreateFrame("Button", "VRKMageFireModePill", UIParent, "BackdropTemplate")
    f:SetSize(74, 20)
    f:SetPoint("CENTER", UIParent, "CENTER", 152, -20)
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.12, 0.04, 0.02, 0.90)
    f:SetBackdropBorderColor(1.0, 0.50, 0.16, 0.92)
    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER"); f.text = txt
    f:SetScript("OnClick", function(_, btn)
        if not NS.SpecMastery then return end
        local cur = NS.SpecMastery.fireMode or "boss"
        local idx = 1
        for i = 1, #FIRE_MODES do if FIRE_MODES[i] == cur then idx = i; break end end
        local step = (btn == "RightButton") and -1 or 1
        local nxt = ((idx - 1 + step) % #FIRE_MODES) + 1
        NS.SpecMastery.fireMode = FIRE_MODES[nxt]
        FM:RefreshModePill()
        NS.Print("Fire Mode: " .. (FIRE_MODE_COLORS[FIRE_MODES[nxt]] or FIRE_MODES[nxt]))
    end)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "fireModePillPos") end end)
    f:Hide()
    self.modePill = f
    self:RefreshModePill()
end

function FM:RefreshModePill()
    if not self.modePill then return end
    local m = (NS.SpecMastery and NS.SpecMastery.fireMode) or "boss"
    local streak = fireCritStreak > 1 and (" x" .. fireCritStreak) or ""
    self.modePill.text:SetText((FIRE_MODE_COLORS[m] or "BOSS") .. streak)
end

function FM:ApplySettings()
    local locked = not (VRKMageDB and VRKMageDB.locked == false)
    local isFire = (NS.GetActiveSpec() == "FIRE")
    if self.scorchBar then
        self.scorchBar:EnableMouse(not locked)
        self.scorchBar:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.scorchBarPos and VRKMageDB.scorchBarPos.point then
            local p = VRKMageDB.scorchBarPos
            self.scorchBar:ClearAllPoints()
            self.scorchBar:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 220, p.y or 60)
        end
        self.scorchBar:SetShown((VRKMageDB and VRKMageDB.showScorchBar == true) and isFire)
    end
    if self.modePill then
        self.modePill:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.fireModePillPos and VRKMageDB.fireModePillPos.point then
            local p = VRKMageDB.fireModePillPos
            self.modePill:ClearAllPoints()
            self.modePill:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 152, p.y or -20)
        end
        self.modePill:SetShown((VRKMageDB and VRKMageDB.showFireModePill == true) and isFire)
    end
end

-- Aura & proc hooks
function FM:OnAuraState(buffs, targetDebuffs)
    local now = GetTime()
    local hsAura = buffs and (buffs["hot streak"] or buffs["instant pyroblast"])
    local hsOn = hsAura ~= nil
    if hsOn and not lastHSActive then
        hsAppearedAt = now
        fireCritStreak = fireCritStreak + 1
        -- #1130 Hot-Hand Crit Streak alert
        if fireCritStreak >= 3 and (now - lastCritNotice) >= 12 and (VRKMageDB and VRKMageDB.alertFireTips ~= false) then
            lastCritNotice = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff6622HOT HAND x" .. fireCritStreak .. "! Keep rolling Ignite!|r", 2)
            end
        end
    elseif not hsOn and lastHSActive then
        hsAppearedAt = 0
    end
    lastHSActive = hsOn

    -- #1118 Double-Proc CC + Hot Streak Resolver
    if hsOn and buffs and buffs["clearcasting"] and (now - lastCCPyroWarn) >= 6 then
        lastCCPyroWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffff7733CC + HOT STREAK! Order: PYRO FIRST -> FREE NUKE!|r", 2.5)
        end
    end

    -- #1116 Hot Streak <3s expiry alert
    if hsOn and type(hsAura.expire) == "number" then
        local rem = hsAura.expire - now
        if rem > 0 and rem < 3.0 and (now - lastHSExpiryWarn) >= 4 then
            lastHSExpiryWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast(string.format("|cffff3322PYRO EXPIRING (%.1fs)! CAST NOW!|r", rem), 2)
            end
        end
    end

    -- #1120 & #1121 Combustion Cycle Scorecard
    local comb = buffs and buffs["combustion"]
    if comb and not combustCycle.active then
        combustCycle = { active = true, startT = now, fb = 0, pyro = 0, scorch = 0, blast = 0 }
    elseif not comb and combustCycle.active then
        combustCycle.active = false
        NS.Print(string.format("|cffff7a29[Combustion Cycle]|r %.0fs | FB:%d Pyro:%d Scorch:%d FBlast:%d",
            now - combustCycle.startT, combustCycle.fb, combustCycle.pyro, combustCycle.scorch, combustCycle.blast))
    end
end

function FM:OnSpellStart(spellName, buffs)
    if type(spellName) ~= "string" then return end
    local low = string.lower(spellName)
    -- #1119 Hardcast-Pyroblast Warning
    if string.find(low, "pyroblast", 1, true) then
        local instant = buffs and (buffs["hot streak"] or buffs["instant pyroblast"] or buffs["presence of mind"])
        if not instant and (GetTime() - lastHardPyroWarn) >= 10 and (VRKMageDB and VRKMageDB.alertFireTips ~= false) then
            lastHardPyroWarn = GetTime()
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffffaa22Hardcasting Pyroblast (no Hot Streak / PoM)!|r", 2)
            end
        end
    end
end

function FM:OnSpellCast(lowName, buffs)
    local now = GetTime()
    if string.find(lowName, "pyroblast", 1, true) then
        if hsAppearedAt > 0 then
            local ms = math.floor((now - hsAppearedAt) * 1000 + 0.5)
            if ms >= 50 and ms <= 15000 then
                table.insert(hsReactions, 1, ms)
                while #hsReactions > 30 do table.remove(hsReactions, 31) end
            end
            hsAppearedAt = 0
        end
        if combustCycle.active then combustCycle.pyro = combustCycle.pyro + 1 end
    elseif string.find(lowName, "fireball", 1, true) or string.find(lowName, "frostfire bolt", 1, true) then
        if combustCycle.active then combustCycle.fb = combustCycle.fb + 1 end
    elseif string.find(lowName, "scorch", 1, true) then
        if combustCycle.active then combustCycle.scorch = combustCycle.scorch + 1 end
    elseif string.find(lowName, "fire blast", 1, true) then
        if combustCycle.active then combustCycle.blast = combustCycle.blast + 1 end
    end
end

function FM:OnSlowTick(buffs, targetDebuffs)
    self:RefreshModePill()
    if self.scorchBar and self.scorchBar:IsShown() then
        local st, rem = GetScorchInfo(targetDebuffs)
        local ign = self:GetFireDoTs(targetDebuffs)
        self.scorchBar:SetValue(rem)
        if st >= 5 and rem > 10 then
            self.scorchBar:SetStatusBarColor(0.25, 0.95, 0.45, 0.95)
        elseif rem > 4 then
            self.scorchBar:SetStatusBarColor(1.0, 0.72, 0.18, 0.95)
        else
            self.scorchBar:SetStatusBarColor(1.0, 0.25, 0.20, 0.95)
        end
        local ignTag = ign > 0 and string.format(" | Ign:%.1fs", ign) or ""
        self.scorchBar.text:SetText(string.format("Scorch %d/5 (%.1fs)%s", st, rem, ignTag))
    end

    -- #1115 Rolling-Ignite Threat Warning
    local now = GetTime()
    if InCombatLockdown and InCombatLockdown() and IsInGroup and IsInGroup() then
        local ign = self:GetFireDoTs(targetDebuffs)
        if ign > 0 and UnitDetailedThreatSituation and UnitExists("target") and (now - lastIgniteWarn) >= 12 then
            local ok, _, _, pct = pcall(UnitDetailedThreatSituation, "player", "target")
            pct = ok and NS.Readable(pct) or nil
            if type(pct) == "number" and pct >= 85 then
                lastIgniteWarn = now
                if NS.Alerts and NS.Alerts.ShowToast then
                    NS.Alerts:ShowToast("|cffff3322ROLLING IGNITE AGGRO (" .. math.floor(pct) .. "%) — STOP/IB!|r", 2.5)
                end
            end
        end
    end
end

function FM:OnCombatEnd()
    fireCritStreak = 0
end

function FM:Init()
    self:InitScorchBar()
    self:InitModePill()
    self:ApplySettings()
end
