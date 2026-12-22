local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- FrostUtilityAndUI.lua — VRK_Mage v7.0.0 (#1211–#1230)
-- #1211 Minimal Split WC / FoF Dual-Bar Skin (VRKMageSplitFrost)
-- #1212 Frost Threat Multiplier Display (+Salv / Tranquil Air)
-- #1213 Frost PvP Shatter Combo Card (/vrkmage frostpvp)
-- #1214 Melee-Close Kiting Alert (<10y + Nova/CoC ready)
-- #1215 Frost Boss-Specific 5-Step Opener (/vrkmage frostopener)
-- #1216 Post-Fight Frost Grade (S/A/B/C/F)
-- #1217 Frost Target-Dummy Trainer Mode (/vrkmage frosttrainer)
-- #1218 FoF & Brain Freeze Reaction-Time Leaderboard
-- #1219 Dynamic Frost Gear Stat-Weight Calculator
-- #1220 Frost Hit-Cap & Shatter Crit-Cap Planner
-- #1221 Improved Frostbolt Cast-Time Breakpoint
-- #1222 Session Frost Cast Breakdown Snapshot
-- #1223 Shattered vs Unshattered Ice Lance Ratio %
-- #1224 Frost School Lockout Rescue Advisor
-- #1225 Cold Snap Defensive Emergency Alert
-- #1226 Blizzard Pushback Safety Tip
-- #1227 Frost Travel / Slow-Kite Utility Tip
-- #1228 Frost Mode & Quick Toggle Helpers
-- #1229 Full 3-Spec Trilogy Check (/vrkmage trilogy)
-- #1230 Dedicated /vrkmage frost Dashboard Modal + frostcheck
-- ============================================================
local FU = {}
NS.FrostUtilityAndUI = FU

local trainerActive = false
local lastGrade = "-"
local lastKiteWarn = 0
local lastCSnapWarn = 0
local lastBlizzHitWarn = 0

local sessionCasts = {
    frostbolt = 0, icelance = 0, coc = 0, nova = 0,
    blizzard = 0, ffb = 0, deepfreeze = 0, coldsnap = 0,
}
local lanceShattered, lanceUnshattered = 0, 0
local combatStats = { startT = 0, casts = 0, usedIV = false, immuneMistakes = 0, wcHigh = false, wasBoss = false }

-- #1212 Frost Threat Multiplier
function FU:GetFrostThreatMultiplier(buffs)
    local mult = 1.0
    if buffs and (buffs["blessing of salvation"] or buffs["greater blessing of salvation"]) then
        mult = mult * 0.70
    end
    if buffs and buffs["tranquil air"] then
        mult = mult * 0.80
    end
    return mult, math.floor(mult * 100 + 0.5)
end

-- #1213 Frost PvP Shatter Card
function FU:PrintPvPCard()
    NS.Print("|cff59e0ff=== Frost PvP Shatter Card ===|r")
    NS.Print("  • Opener: Ice Barrier + Water Elemental (if known) -> Frostbolt")
    NS.Print("  • Shatter: Frost Nova / Pet Freeze -> Frostbolt + instant Ice Lance / CoC")
    NS.Print("  • Reset: Ice Block -> Cold Snap (resets IB + Barrier + IV + Nova + CoC!)")
end

-- #1215 5-Step Frost Boss Opener Script
function FU:PrintOpenerScript()
    local hasIV = NS.IsSpellKnownByName("Icy Veins")
    local hasPet = NS.IsSpellKnownByName("Summon Water Elemental")
    local leader = (NS.FrostMasteryPlus and NS.FrostMasteryPlus.GetWCLeader and NS.FrostMasteryPlus:GetWCLeader()) or nil
    NS.Print("|cff59e0ff=== Frost 5-Step Boss Opener ===|r")
    NS.Print("  1. Pre-pull Ice Barrier" .. (hasPet and " + Summon Water Elemental" or ""))
    NS.Print("  2. Tank grace ~2s -> " .. (leader and ("WC lead: " .. leader) or "Apply Frostbolt (ramp Winter's Chill 5/5)"))
    NS.Print("  3. Pop DPS On-Use Trinket (slots 13/14)" .. (hasIV and " + Icy Veins" or ""))
    NS.Print("  4. Spend Brain Freeze immediately & shatter FoF (FB -> Ice Lance on FoF=1!)")
    NS.Print("  5. Cold Snap to reset Icy Veins if fight >3m (save if raid dmg is high!)")
end

-- #1218 Reaction Stats helper
local function Summarize(list)
    if not list or #list == 0 then return nil end
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end
    table.sort(copy)
    return copy[1], copy[math.ceil(#copy / 2)], copy[#copy], #copy
end

function FU:GetReactionStats()
    local fm = NS.FrostMasteryPlus
    return Summarize(fm and fm.fofReactions), Summarize(fm and fm.bfReactions)
end

-- #1219 Dynamic Frost Stat Weights
function FU:GetDynamicWeights(mode)
    if mode == "aoefarm" then
        return "AoE Farm: Int=1.00 | Stam=0.90 | Spirit=0.55 | SP=0.45 | Crit=0.20"
    elseif mode == "burn" then
        return "Short Burn (<45s): SP=1.00 | Hit=1.35 | Haste=0.80 | Crit=0.72 | Int=0.35"
    end
    return "Raid (3m+): SP=1.00 | Hit=1.32 | Crit=0.68 | Haste=0.75 | Int=0.45 | Mp5=0.40"
end

-- #1220 Frost Hit-Cap Planner
function FU:GetFrostHitSummary()
    local ep = NS.GetTalentRankByName("Elemental Precision") or 0
    local talentHit = ep * 2
    return string.format("EP Talent Hit: %d%% | Raid Lv63 need: %d%% | Dungeon Lv62 need: %d%%",
        talentHit, math.max(0, 16 - talentHit), math.max(0, 6 - talentHit))
end

-- #1221 Improved Frostbolt Cast-Time
function FU:GetFrostboltCastTime()
    local imp = NS.GetTalentRankByName("Improved Frostbolt") or 0
    return math.max(1.5, 3.0 - (imp * 0.1)), imp
end

-- #1223 Shatter Ratio %
function FU:GetShatterRatio()
    local tot = lanceShattered + lanceUnshattered
    if tot == 0 then return 0, 0, 0 end
    return (lanceShattered / tot) * 100, lanceShattered, lanceUnshattered
end

-- #1224 Frost Lockout Rescue
function FU:GetLockoutRescue()
    local school, rem = NS.GetPlayerSchoolLockout()
    if school ~= "Frost" then return nil end
    if NS.IsSpellKnownByName("Fireball") then return "Fireball", rem end
    return "Arcane Missiles", rem
end

-- #1227 Travel / Slow-Kite Utility Tip
function FU:GetKiteUtilitySummary()
    local hasIA = NS.IsSpellKnownByName("Ice Armor")
    local hasBlink = NS.IsSpellKnownByName("Blink")
    local hasSF = NS.IsSpellKnownByName("Slow Fall")
    return string.format("Kite Kit: IceArmor:%s | Blink:%s | SlowFall:%s",
        hasIA and "OK" or "-", hasBlink and "OK" or "-", hasSF and "OK" or "-")
end

-- #1222 Cast Tracking & #1217 Trainer Feedback
function FU:OnSpellCast(lowName, buffs, targetDebuffs)
    if string.find(lowName, "frostbolt", 1, true) then
        sessionCasts.frostbolt = sessionCasts.frostbolt + 1
        combatStats.casts = combatStats.casts + 1
    elseif string.find(lowName, "ice lance", 1, true) then
        sessionCasts.icelance = sessionCasts.icelance + 1
        combatStats.casts = combatStats.casts + 1
        local frozen = (buffs and buffs["fingers of frost"])
            or (targetDebuffs and (targetDebuffs["frost nova"] or targetDebuffs["freeze"] or targetDebuffs["frostbite"] or targetDebuffs["frozen"] or targetDebuffs["deep freeze"]))
        if frozen then
            lanceShattered = lanceShattered + 1
            if trainerActive then NS.Print("  |cff33ff99[Frost Trainer]|r Shattered Ice Lance!") end
        else
            lanceUnshattered = lanceUnshattered + 1
            if trainerActive then NS.Print("  |cffffaa33[Frost Trainer]|r Unshattered Lance — wait for FoF/Freeze.") end
        end
    elseif string.find(lowName, "cone of cold", 1, true) then sessionCasts.coc = sessionCasts.coc + 1
    elseif string.find(lowName, "frost nova", 1, true) then sessionCasts.nova = sessionCasts.nova + 1
    elseif string.find(lowName, "blizzard", 1, true) then sessionCasts.blizzard = sessionCasts.blizzard + 1
    elseif string.find(lowName, "frostfire bolt", 1, true) then sessionCasts.ffb = sessionCasts.ffb + 1
    elseif string.find(lowName, "deep freeze", 1, true) then sessionCasts.deepfreeze = sessionCasts.deepfreeze + 1
    elseif string.find(lowName, "cold snap", 1, true) then sessionCasts.coldsnap = sessionCasts.coldsnap + 1
    elseif string.find(lowName, "icy veins", 1, true) then combatStats.usedIV = true end

    if NS.FrostAoEAndEconomy and NS.FrostAoEAndEconomy:IsTargetFrostImmune() then
        if string.find(lowName, "frost", 1, true) or string.find(lowName, "ice lance", 1, true) or string.find(lowName, "blizzard", 1, true) then
            combatStats.immuneMistakes = combatStats.immuneMistakes + 1
        end
    end
end

function FU:OnCombatStart()
    combatStats = { startT = GetTime(), casts = 0, usedIV = false, immuneMistakes = 0, wcHigh = false, wasBoss = false }
    if UnitExists("boss1") then combatStats.wasBoss = true
    elseif UnitExists("target") then
        local cls = UnitClassification and NS.Readable(UnitClassification("target")) or ""
        if cls == "worldboss" or cls == "elite" or cls == "rareelite" then combatStats.wasBoss = true end
    end
end

-- #1216 Post-Fight Frost Grade
function FU:OnCombatEnd()
    if combatStats.startT <= 0 then return end
    local dur = GetTime() - combatStats.startT
    combatStats.startT = 0
    if NS.GetActiveSpec() ~= "FROST" or dur < 12 or combatStats.casts < 2 then return end
    local grade = "B"
    if combatStats.immuneMistakes == 0 and combatStats.wcHigh and (not combatStats.wasBoss or combatStats.usedIV) then
        grade = "S"
    elseif combatStats.immuneMistakes == 0 and combatStats.casts >= 3 then
        grade = "A"
    elseif combatStats.immuneMistakes >= 2 then
        grade = "F"
    elseif combatStats.immuneMistakes == 1 then
        grade = "C"
    end
    lastGrade = grade
    NS.Print(string.format("|cff59e0ff[Frost Grade: %s]|r %.0fs | Casts:%d | IV:%s | ImmuneErr:%d",
        grade, dur, combatStats.casts, combatStats.usedIV and "YES" or "no", combatStats.immuneMistakes))
end

-- #1226 Blizzard Pushback Warning
function FU:OnIncomingHit()
    local now = GetTime()
    if NS.GetActiveSpec() == "FROST" and (now - lastBlizzHitWarn) >= 8 then
        local chName = NS.GetUnitCastSafe and NS.GetUnitCastSafe("player")
        if type(chName) == "string" and string.find(string.lower(chName), "blizzard", 1, true) then
            lastBlizzHitWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffffaa33Taking hits during Blizzard — Nova/Blink out!|r", 2)
            end
        end
    end
end

-- #1211 Minimal Split WC / FoF Dual-Bar Skin
function FU:InitSplitBar()
    if self.splitFrame then return end
    local f = CreateFrame("Frame", "VRKMageSplitFrost", UIParent, "BackdropTemplate")
    f:SetSize(184, 24)
    f:SetPoint("CENTER", UIParent, "CENTER", -220, -158)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.02, 0.06, 0.12, 0.88)
    f:SetBackdropBorderColor(0.35, 0.88, 1.0, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "splitFrostPos") end end)

    local wcBar = CreateFrame("StatusBar", nil, f)
    wcBar:SetSize(86, 14); wcBar:SetPoint("LEFT", f, "LEFT", 5, 0)
    wcBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    wcBar:SetStatusBarColor(0.35, 0.85, 1.0, 0.95); wcBar:SetMinMaxValues(0, 5); wcBar:SetValue(0)
    local wcT = wcBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); wcT:SetPoint("CENTER"); wcBar.t = wcT

    local fofBar = CreateFrame("StatusBar", nil, f)
    fofBar:SetSize(86, 14); fofBar:SetPoint("RIGHT", f, "RIGHT", -5, 0)
    fofBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    fofBar:SetStatusBarColor(0.25, 1.0, 0.95, 0.95); fofBar:SetMinMaxValues(0, 15); fofBar:SetValue(0)
    local fofT = fofBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); fofT:SetPoint("CENTER"); fofBar.t = fofT

    f.wcBar = wcBar; f.fofBar = fofBar
    f:Hide()
    self.splitFrame = f
end

function FU:ApplySettings()
    if self.splitFrame then
        local locked = not (VRKMageDB and VRKMageDB.locked == false)
        local isFrost = (NS.GetActiveSpec() == "FROST")
        self.splitFrame:EnableMouse(not locked)
        self.splitFrame:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.splitFrostPos and VRKMageDB.splitFrostPos.point then
            local p = VRKMageDB.splitFrostPos
            self.splitFrame:ClearAllPoints()
            self.splitFrame:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or -220, p.y or -158)
        end
        self.splitFrame:SetShown((VRKMageDB and VRKMageDB.showSplitFrost == true) and isFrost)
    end
end

function FU:OnSlowTick(buffs, targetDebuffs)
    local now = GetTime()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local isFrost = (NS.GetActiveSpec() == "FROST")

    if targetDebuffs then
        local wc = targetDebuffs["winter's chill"]
        if wc and (wc.stacks or 0) >= 5 then combatStats.wcHigh = true end
    end

    -- #1214 Melee-Close Solo Kiting Alert
    if isFrost and inCombat and not (IsInGroup and IsInGroup()) and UnitExists("target") and UnitCanAttack("player", "target") then
        local close = NS.CheckCloseRangeSafe and NS.CheckCloseRangeSafe("target") or false
        if close and (now - lastKiteWarn) >= 12 then
            local nR = NS.IsSpellKnownByName("Frost Nova") and NS.IsSpellReady("Frost Nova")
            local cR = NS.IsSpellKnownByName("Cone of Cold") and NS.IsSpellReady("Cone of Cold")
            if nR or cR then
                lastKiteWarn = now
                if NS.Alerts and NS.Alerts.ShowToast then
                    NS.Alerts:ShowToast("|cff59e0ffMOB <10y — " .. (nR and "NOVA + BLINK!" or "CONE OF COLD!") .. "|r", 2)
                end
            end
        end
    end

    -- #1225 Cold Snap Defensive Emergency Alert
    if isFrost and inCombat and (now - lastCSnapWarn) >= 20 then
        local hp = NS.Readable(UnitHealth and UnitHealth("player"))
        local hpm = NS.Readable(UnitHealthMax and UnitHealthMax("player"))
        if type(hp) == "number" and type(hpm) == "number" and hpm > 0 and (hp / hpm * 100) < 30 then
            if NS.IsSpellKnownByName("Cold Snap") and NS.IsSpellReady("Cold Snap")
                and not NS.IsSpellReady("Ice Block") and not NS.IsSpellReady("Ice Barrier") then
                lastCSnapWarn = now
                if NS.Alerts and NS.Alerts.ShowToast then
                    NS.Alerts:ShowToast("|cff33ffffEMERGENCY COLD SNAP (Resets IB + Barrier)!|r", 2.5)
                end
            end
        end
    end

    -- #1211 Update Split Frost Bar
    if self.splitFrame and self.splitFrame:IsShown() then
        local wc = targetDebuffs and targetDebuffs["winter's chill"]
        local st = wc and (wc.stacks or 1) or 0
        self.splitFrame.wcBar:SetValue(st)
        self.splitFrame.wcBar.t:SetText("WC " .. st .. "/5")
        local fof = buffs and buffs["fingers of frost"]
        local fRem = (fof and type(fof.expire) == "number") and math.max(0, fof.expire - now) or 0
        self.splitFrame.fofBar:SetValue(fRem)
        self.splitFrame.fofBar.t:SetText(fRem > 0 and string.format("FoF %.1fs", fRem) or "FoF --")
    end
end

-- #1228 Helpers
function FU:ToggleTrainer()
    trainerActive = not trainerActive
    NS.Print("Frost Target Dummy Trainer: " .. (trainerActive and "|cff33ff99ON|r" or "|cffff6655OFF|r"))
end

function FU:SetBurstBias(val)
    local n = tonumber(val)
    if not n then NS.Print("Usage: /vrkmage frostbias <0-100> (0=Safe Mana, 100=Max Burst)"); return end
    n = math.max(0, math.min(100, math.floor(n + 0.5)))
    if VRKMageDB then VRKMageDB.frostBurstBias = n end
    NS.Print(string.format("|cff59e0ffFrost Burst Bias:|r %d/100", n))
end

-- #1229 Full 3-Spec Trilogy Check (/vrkmage trilogy)
function FU:RunTrilogyCheck()
    local suites = {
        { tag = "v6.7 Core",   mods = { "CombatIntelPlus", "SessionAnalytics", "MacroAndPrepSuite", "SocialAndWorldSuite", "UXPolishAndDevSuite" } },
        { tag = "v6.8 Arcane", mods = { "ArcaneMasteryPlus", "ArcaneEconomyAndSpells", "ArcaneUtilityAndUI" } },
        { tag = "v6.9 Fire",   mods = { "FireMasteryPlus", "FireAoEAndEconomy", "FireUtilityAndUI" } },
        { tag = "v7.0 Frost",  mods = { "FrostMasteryPlus", "FrostAoEAndEconomy", "FrostUtilityAndUI" } },
    }
    NS.Print("|cffc084ff=== VRK_Mage v7.0.0 3-Spec Trilogy (#1-#1230) ===|r")
    local grandOK, grandTot = 0, 0
    for _, s in ipairs(suites) do
        local ok = 0
        for _, m in ipairs(s.mods) do
            grandTot = grandTot + 1
            if NS[m] then ok = ok + 1; grandOK = grandOK + 1 end
        end
        NS.Print(string.format("  %-12s: %s (%d/%d)", s.tag, ok == #s.mods and "|cff33ff99READY|r" or "|cffff5555PARTIAL|r", ok, #s.mods))
    end
    NS.Print(string.format("|cff33ff99Total Suite Modules Ready: %d/%d!|r", grandOK, grandTot))
end

-- #1230 Dedicated /vrkmage frost Dashboard Modal
function FU:OpenDashboard()
    if not self.dash then
        local f = CreateFrame("Frame", "VRKMageFrostDashboard", UIParent, "BackdropTemplate")
        f:SetSize(460, 344); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.02, 0.06, 0.12, 1.0); f:SetBackdropBorderColor(0.35, 0.88, 1.0, 0.96)
        f:SetScript("OnDragStart", function(sf) sf:StartMoving() end)
        f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing() end)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        t:SetPoint("TOPLEFT", 14, -10); t:SetText("|cff59e0ffVRK Frost Mage Dashboard (v7.0.0)|r")
        local cl = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cl:SetPoint("TOPRIGHT", -4, -4)
        local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", 14, -40); body:SetPoint("BOTTOMRIGHT", -14, 42)
        body:SetJustifyH("LEFT"); body:SetJustifyV("TOP")
        f.body = body
        local bOp = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); bOp:SetSize(130, 24); bOp:SetPoint("BOTTOMLEFT", 14, 12); bOp:SetText("Opener Script")
        bOp:SetScript("OnClick", function() FU:PrintOpenerScript() end)
        local bTr = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); bTr:SetSize(130, 24); bTr:SetPoint("LEFT", bOp, "RIGHT", 10, 0); bTr:SetText("Toggle Trainer")
        bTr:SetScript("OnClick", function() FU:ToggleTrainer() end)
        local bRf = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); bRf:SetSize(130, 24); bRf:SetPoint("LEFT", bTr, "RIGHT", 10, 0); bRf:SetText("Refresh")
        bRf:SetScript("OnClick", function() FU:RefreshDashboard() end)
        f:Hide()
        self.dash = f
    end
    self:RefreshDashboard()
    self.dash:Show()
end

function FU:RefreshDashboard()
    if not self.dash then return end
    local buffs, _, tDebuffs = {}, {}, {}
    if NS.Core and NS.Core.GetCachedAuras then buffs, _, tDebuffs = NS.Core:GetCachedAuras() end
    local fm = NS.FrostMasteryPlus
    local fe = NS.FrostAoEAndEconomy
    local baseC, shatC = 5, 5
    if fe then baseC, shatC = fe:GetEffectiveFrostCrit() end
    local fbR, nvR = 30, 10
    if fe then fbR, nvR = fe:GetFrostRanges() end
    local csCnt, csLbl = 0, "LOW"
    if fe then csCnt, csLbl = fe:GetColdSnapScore() end
    local waves, bestPack = 0, 0
    if fe then waves, bestPack = fe:GetFarmStats() end
    local shPct, sHit, sMiss = self:GetShatterRatio()
    local fbCT = self:GetFrostboltCastTime()
    local _, tPct = self:GetFrostThreatMultiplier(buffs)
    local cons = fe and fe:GetFrostConsumableCounts() or {}
    local coe, wc = false, false
    if fe then coe, wc = fe:HasCoESynergy(tDebuffs) end
    local lines = {
        string.format("Mode: %s | Bias: %d/100 | Last Grade: |cff33ff99%s|r | Blizz Waves: %d (Best: %d)",
            (NS.SpecMastery and NS.SpecMastery.frostMode or "st"), (VRKMageDB and VRKMageDB.frostBurstBias or 50), lastGrade, waves, bestPack),
        string.format("Frostbolt CT: %.1fs | Range: %dy (Nova %dy) | Crit: %.1f%% (Shatter %.1f%%)", fbCT, fbR, nvR, baseC, shatC),
        string.format("Shatter Lances: %.0f%% (%d/%d) | Cold Snap: %d on CD (%s) | Threat: %d%%",
            shPct, sHit, sHit + sMiss, csCnt, csLbl, tPct),
        string.format("Channeling Save: %d%% | Permafrost Slow: %ds | CoE:%s WC:%s",
            (fe and fe:GetFrostChannelingSavingsPct() or 0), (fe and fe:GetPermafrostSlowSec() or 9), coe and "YES" or "no", wc and "YES" or "no"),
        "WC Lead: " .. ((fm and fm:GetWCLeader()) or "unassigned (/vrkmage wclead <name>)"),
        "Armor Rec: " .. (fe and fe:GetArmorAdvice(IsInRaid and IsInRaid(), false) or "Ice Armor"),
        "AoE Phase: " .. (fe and fe:GetAoEPullPhase(tDebuffs) or "-"),
        "Hit: " .. self:GetFrostHitSummary(),
        self:GetKiteUtilitySummary(),
        string.format("Casts: FB:%d Lance:%d CoC:%d Nova:%d Blizz:%d FFB:%d DF:%d CSnap:%d",
            sessionCasts.frostbolt, sessionCasts.icelance, sessionCasts.coc, sessionCasts.nova, sessionCasts.blizzard, sessionCasts.ffb, sessionCasts.deepfreeze, sessionCasts.coldsnap),
        "Cons: " .. (#cons > 0 and table.concat(cons, ", ") or "(none in bags)"),
        "Talents: " .. (fe and fe:GetTalentSummary() or "-"),
        "Weights: " .. self:GetDynamicWeights("raid"),
    }
    self.dash.body:SetText(table.concat(lines, "\n"))
end

function FU:RunFrostCheck()
    local list = {
        { "#1171-#1190", "FrostMasteryPlus" },
        { "#1191-#1210", "FrostAoEAndEconomy" },
        { "#1211-#1230", "FrostUtilityAndUI" },
    }
    local ok = 0
    NS.Print("|cff59e0ff=== VRK_Mage Frost v7.0.0 Self-Test ===|r")
    for i = 1, #list do
        local loaded = NS[list[i][2]] ~= nil
        if loaded then ok = ok + 1 end
        NS.Print(string.format("  %s %-22s %s", list[i][1], list[i][2], loaded and "|cff33ff99OK|r" or "|cffff5555MISSING|r"))
    end
    NS.Print(string.format("|cff33ff99Frost v7.0.0 Ready: %d/3 modules (60 Frost upgrades active)!|r", ok))
end

function FU:Init()
    self:InitSplitBar()
    self:ApplySettings()
end
