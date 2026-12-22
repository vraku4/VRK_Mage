local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- FireUtilityAndUI.lua — VRK_Mage v6.9.0 (#1151–#1170)
-- #1151 Minimal Split Scorch / Pyro Dual-Bar Skin (VRKMageSplitFire)
-- #1152 Fire Threat & Ignite-Aggro Safety Meter (Burning Soul)
-- #1153 Burning Soul Pushback Protection Display
-- #1154 Fire PvP Shatter/Burst Opener Card
-- #1155 Last-Ditch Fire Survival / Ice Block Alert (<22% HP)
-- #1156 Fire Boss-Specific 5-Step Opener Script (/vrkmage fireopener)
-- #1157 Post-Fight Fire Grade (S/A/B/C/F)
-- #1158 Fire Target-Dummy Trainer Mode (/vrkmage firetrainer)
-- #1159 Hot Streak / Pyro Reaction-Time Leaderboard
-- #1160 Dynamic Fire Gear Stat-Weight Calculator (Burn vs Marathon)
-- #1161 Fire Crit-Cap & Effective Hit-Cap Checker
-- #1162 Fireball Cast-Time & Improved Fireball Breakpoint
-- #1163 AoE Pack Sync & Best Pack Size Display
-- #1164 Fire Consumable Quick Audit
-- #1165 Combustion Wasted-Time Warning (>60s ready on boss)
-- #1166 Fire Spell-Cast Breakdown Snapshot
-- #1167 Instant-Pyro-to-Hardcast Ratio Metric
-- #1168 Fire School Lockout Rescue Advisor
-- #1169 Fire Quick Toggle Helpers (AoE / Scorch / Trainer)
-- #1170 Dedicated /vrkmage fire Dashboard Modal + firecheck
-- ============================================================
local FU = {}
NS.FireUtilityAndUI = FU

local trainerActive = false
local lastGrade = "-"
local lastEmergencyWarn = 0
local combustReadyAt = 0
local combustWarned = false

local sessionCasts = {
    fireball = 0, ffb = 0, scorch = 0, pyroInstant = 0,
    pyroHard = 0, fireblast = 0, blastwave = 0, flamestrike = 0, livingbomb = 0,
}

local combatStats = { startT = 0, casts = 0, usedCombust = false, immuneMistakes = 0, scorchHigh = false, wasBoss = false }

-- #1152 Fire Threat Multiplier (Burning Soul -10/-20% + Salv/TA)
function FU:GetFireThreatMultiplier(buffs)
    local bs = NS.GetTalentRankByName("Burning Soul") or 0
    local mult = math.max(0.2, 1.0 - (bs * 0.10))
    if buffs and (buffs["blessing of salvation"] or buffs["greater blessing of salvation"]) then
        mult = mult * 0.70
    end
    if buffs and buffs["tranquil air"] then
        mult = mult * 0.80
    end
    return mult, math.floor(mult * 100 + 0.5)
end

-- #1153 Burning Soul Pushback Protection %
function FU:GetPushbackResistPct()
    local bs = NS.GetTalentRankByName("Burning Soul") or 0
    return bs * 35 -- 35% per rank (Classic)
end

-- #1154 Fire PvP Burst Card
function FU:PrintPvPBurstCard()
    NS.Print("|cffff7a29=== Fire PvP Burst Card ===|r")
    NS.Print("  • Control: Scorch / Frost Nova / Dragon's Breath (if known)")
    NS.Print("  • Shatter/Burst: Fire Blast + instant Pyroblast / Blast Wave")
    NS.Print("  • Reset: Blink stun, Fire Ward casters, Ice Block under 22% HP")
end

-- #1156 5-Step Fire Boss Opener Script
function FU:PrintOpenerScript()
    local hasComb = NS.IsSpellKnownByName("Combustion")
    local hasFFB = NS.IsSpellKnownByName("Frostfire Bolt")
    local leader = (NS.FireMasteryPlus and NS.FireMasteryPlus.GetScorchLeader and NS.FireMasteryPlus:GetScorchLeader()) or nil
    NS.Print("|cffff7a29=== Fire 5-Step Boss Opener ===|r")
    NS.Print("  1. Wait ~2s tank grace -> " .. (leader and ("Scorch lead: " .. leader) or "Apply Scorch 5/5 (skip if TTK <18s)"))
    NS.Print("  2. Pop DPS On-Use Trinket (slots 13/14)")
    NS.Print("  3. Activate " .. (hasComb and "Combustion (after 5/5 Scorch!)" or "best haste/SP cooldown"))
    NS.Print("  4. Spam " .. (hasFFB and "Frostfire Bolt" or "Fireball") .. " + instant Pyroblast on Hot Streak")
    NS.Print("  5. Refresh Scorch at ~4s left; watch Rolling Ignite threat (>85%)!")
end

-- #1159 Hot Streak Reaction-Time Leaderboard
function FU:GetReactionStats()
    local list = (NS.FireMasteryPlus and NS.FireMasteryPlus.hsReactions) or {}
    if #list == 0 then return nil end
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end
    table.sort(copy)
    return copy[1], copy[math.ceil(#copy / 2)], copy[#copy], #copy
end

-- #1160 Dynamic Fire Stat Weights
function FU:GetDynamicWeights(mode)
    if mode == "marathon" then
        return "Marathon (3m+): SP=1.00 | Hit=1.32 | Crit=0.78 | Int=0.45 | Mp5=0.48 | Spirit=0.32"
    end
    return "Short Burn (<45s): SP=1.00 | Hit=1.38 | Crit=0.88 | Haste=0.75 | Int=0.30 | Mp5=0.05"
end

-- #1161 Fire Hit-Cap & Crit Summary
function FU:GetFireHitSummary()
    local ep = NS.GetTalentRankByName("Elemental Precision") or 0
    local talentHit = ep * 2
    return string.format("EP Talent Hit: %d%% | Raid Lv63 need: %d%% | Dungeon Lv62 need: %d%%",
        talentHit, math.max(0, 16 - talentHit), math.max(0, 6 - talentHit))
end

-- #1162 Fireball Cast-Time Breakpoint
function FU:GetFireballCastTime()
    local imp = NS.GetTalentRankByName("Improved Fireball") or 0
    return math.max(1.5, 3.5 - (imp * 0.1)), imp
end

-- #1167 Instant Pyro Ratio
function FU:GetInstantPyroRatio()
    local tot = sessionCasts.pyroInstant + sessionCasts.pyroHard
    if tot == 0 then return 0, 0, 0 end
    return (sessionCasts.pyroInstant / tot) * 100, sessionCasts.pyroInstant, sessionCasts.pyroHard
end

-- #1168 Fire Lockout Rescue Advisor
function FU:GetLockoutRescue()
    local school, rem = NS.GetPlayerSchoolLockout()
    if school ~= "Fire" then return nil end
    if NS.IsSpellKnownByName("Frostbolt") then return "Frostbolt", rem end
    return "Arcane Missiles", rem
end

-- #1166 Record Fire Casts & #1158 Trainer feedback
function FU:OnSpellCast(lowName, buffs)
    if string.find(lowName, "frostfire bolt", 1, true) then
        sessionCasts.ffb = sessionCasts.ffb + 1
        combatStats.casts = combatStats.casts + 1
    elseif string.find(lowName, "fireball", 1, true) then
        sessionCasts.fireball = sessionCasts.fireball + 1
        combatStats.casts = combatStats.casts + 1
    elseif string.find(lowName, "scorch", 1, true) then
        sessionCasts.scorch = sessionCasts.scorch + 1
        combatStats.casts = combatStats.casts + 1
        if trainerActive then NS.Print("  |cffffaa22[Fire Trainer]|r Scorch woven — keep 5/5 up!") end
    elseif string.find(lowName, "pyroblast", 1, true) then
        if buffs and (buffs["hot streak"] or buffs["instant pyroblast"] or buffs["presence of mind"]) then
            sessionCasts.pyroInstant = sessionCasts.pyroInstant + 1
            if trainerActive then NS.Print("  |cff33ff99[Fire Trainer]|r Clean instant Pyroblast!") end
        else
            sessionCasts.pyroHard = sessionCasts.pyroHard + 1
            if trainerActive then NS.Print("  |cffff5544[Fire Trainer]|r Hardcast Pyro — prefer Hot Streak/PoM.") end
        end
        combatStats.casts = combatStats.casts + 1
    elseif string.find(lowName, "fire blast", 1, true) then
        sessionCasts.fireblast = sessionCasts.fireblast + 1
    elseif string.find(lowName, "blast wave", 1, true) then
        sessionCasts.blastwave = sessionCasts.blastwave + 1
    elseif string.find(lowName, "flamestrike", 1, true) then
        sessionCasts.flamestrike = sessionCasts.flamestrike + 1
    elseif string.find(lowName, "living bomb", 1, true) then
        sessionCasts.livingbomb = sessionCasts.livingbomb + 1
    elseif string.find(lowName, "combustion", 1, true) then
        combatStats.usedCombust = true
    end
    if NS.FireAoEAndEconomy and NS.FireAoEAndEconomy:IsTargetFireImmune() then
        if string.find(lowName, "fire", 1, true) or string.find(lowName, "scorch", 1, true) or string.find(lowName, "pyro", 1, true) then
            combatStats.immuneMistakes = combatStats.immuneMistakes + 1
        end
    end
end

function FU:OnCombatStart()
    combatStats = { startT = GetTime(), casts = 0, usedCombust = false, immuneMistakes = 0, scorchHigh = false, wasBoss = false }
    if UnitExists("boss1") then combatStats.wasBoss = true
    elseif UnitExists("target") then
        local cls = UnitClassification and NS.Readable(UnitClassification("target")) or ""
        if cls == "worldboss" or cls == "elite" or cls == "rareelite" then combatStats.wasBoss = true end
    end
    if NS.IsSpellKnownByName("Combustion") and NS.IsSpellReady("Combustion") then
        combustReadyAt = GetTime()
    else
        combustReadyAt = 0
    end
    combustWarned = false
end

-- #1157 Post-Fight Fire Grade (S/A/B/C/F)
function FU:OnCombatEnd()
    if combatStats.startT <= 0 then return end
    local dur = GetTime() - combatStats.startT
    combatStats.startT = 0
    if NS.GetActiveSpec() ~= "FIRE" or dur < 12 or combatStats.casts < 2 then return end
    local grade = "B"
    if combatStats.immuneMistakes == 0 and combatStats.scorchHigh and (not combatStats.wasBoss or combatStats.usedCombust) then
        grade = "S"
    elseif combatStats.immuneMistakes == 0 and combatStats.casts >= 3 then
        grade = "A"
    elseif combatStats.immuneMistakes >= 2 then
        grade = "F"
    elseif combatStats.immuneMistakes == 1 then
        grade = "C"
    end
    lastGrade = grade
    NS.Print(string.format("|cffff7a29[Fire Grade: %s]|r %.0fs | Casts:%d | Combust:%s | ImmuneErr:%d",
        grade, dur, combatStats.casts, combatStats.usedCombust and "YES" or "no", combatStats.immuneMistakes))
end

-- #1151 Minimal Split Scorch / Pyro Dual-Bar Skin
function FU:InitSplitBar()
    if self.splitFrame then return end
    local f = CreateFrame("Frame", "VRKMageSplitFire", UIParent, "BackdropTemplate")
    f:SetSize(184, 24)
    f:SetPoint("CENTER", UIParent, "CENTER", -220, -128)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.10, 0.04, 0.02, 0.88)
    f:SetBackdropBorderColor(1.0, 0.48, 0.14, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "splitFirePos") end end)

    local scBar = CreateFrame("StatusBar", nil, f)
    scBar:SetSize(86, 14); scBar:SetPoint("LEFT", f, "LEFT", 5, 0)
    scBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    scBar:SetStatusBarColor(1.0, 0.56, 0.14, 0.95); scBar:SetMinMaxValues(0, 5); scBar:SetValue(0)
    local scT = scBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); scT:SetPoint("CENTER"); scBar.t = scT

    local pyBar = CreateFrame("StatusBar", nil, f)
    pyBar:SetSize(86, 14); pyBar:SetPoint("RIGHT", f, "RIGHT", -5, 0)
    pyBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    pyBar:SetStatusBarColor(1.0, 0.25, 0.15, 0.95); pyBar:SetMinMaxValues(0, 15); pyBar:SetValue(0)
    local pyT = pyBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); pyT:SetPoint("CENTER"); pyBar.t = pyT

    f.scBar = scBar; f.pyBar = pyBar
    f:Hide()
    self.splitFrame = f
end

function FU:ApplySettings()
    if self.splitFrame then
        local locked = not (VRKMageDB and VRKMageDB.locked == false)
        local isFire = (NS.GetActiveSpec() == "FIRE")
        self.splitFrame:EnableMouse(not locked)
        self.splitFrame:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.splitFirePos and VRKMageDB.splitFirePos.point then
            local p = VRKMageDB.splitFirePos
            self.splitFrame:ClearAllPoints()
            self.splitFrame:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or -220, p.y or -128)
        end
        self.splitFrame:SetShown((VRKMageDB and VRKMageDB.showSplitFire == true) and isFire)
    end
end

function FU:OnSlowTick(buffs, targetDebuffs)
    local now = GetTime()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local isFire = (NS.GetActiveSpec() == "FIRE")

    if targetDebuffs then
        local sc = targetDebuffs["fire vulnerability"] or targetDebuffs["improved scorch"]
        if sc and (sc.stacks or 0) >= 5 then combatStats.scorchHigh = true end
    end

    -- #1155 Last-Ditch Survival Alert (<22% HP)
    if isFire and inCombat and (now - lastEmergencyWarn) >= 18 then
        local hp = NS.Readable(UnitHealth and UnitHealth("player"))
        local hpm = NS.Readable(UnitHealthMax and UnitHealthMax("player"))
        if type(hp) == "number" and type(hpm) == "number" and hpm > 0 and (hp / hpm * 100) < 22 then
            lastEmergencyWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff2222HP <22%! ICE BLOCK / HEALTHSTONE / LIP!|r", 2.5)
            end
        end
    end

    -- #1165 Combustion unused >60s on boss/elite
    if isFire and inCombat and combustReadyAt > 0 and not combustWarned and (now - combustReadyAt) >= 60 then
        local cls = UnitExists("target") and UnitClassification and NS.Readable(UnitClassification("target")) or ""
        if cls == "worldboss" or cls == "elite" or cls == "rareelite" then
            combustWarned = true
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff7a29Combustion READY >60s — pop on 5/5 Scorch!|r", 2.5)
            end
        end
    end

    -- #1151 Update Split Fire Bar
    if self.splitFrame and self.splitFrame:IsShown() then
        local sc = targetDebuffs and (targetDebuffs["fire vulnerability"] or targetDebuffs["improved scorch"])
        local st = sc and (sc.stacks or 1) or 0
        self.splitFrame.scBar:SetValue(st)
        self.splitFrame.scBar.t:SetText("SC " .. st .. "/5")
        local hs = buffs and (buffs["hot streak"] or buffs["instant pyroblast"])
        local hsRem = (hs and type(hs.expire) == "number") and math.max(0, hs.expire - now) or 0
        self.splitFrame.pyBar:SetValue(hsRem)
        self.splitFrame.pyBar.t:SetText(hsRem > 0 and string.format("PY %.1fs", hsRem) or "PY --")
    end
end

-- #1169 Quick toggle helpers
function FU:ToggleTrainer()
    trainerActive = not trainerActive
    NS.Print("Fire Target Dummy Trainer: " .. (trainerActive and "|cff33ff99ON|r" or "|cffff6655OFF|r"))
end

function FU:SetBurstBias(val)
    local n = tonumber(val)
    if not n then NS.Print("Usage: /vrkmage firebias <0-100> (0=Safe Mana, 100=Max Burst)"); return end
    n = math.max(0, math.min(100, math.floor(n + 0.5)))
    if VRKMageDB then VRKMageDB.fireBurstBias = n end
    NS.Print(string.format("|cffff7a29Fire Burst Bias:|r %d/100", n))
end

-- #1170 Dedicated /vrkmage fire Dashboard Modal
function FU:OpenDashboard()
    if not self.dash then
        local f = CreateFrame("Frame", "VRKMageFireDashboard", UIParent, "BackdropTemplate")
        f:SetSize(460, 336); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.10, 0.04, 0.02, 1.0); f:SetBackdropBorderColor(1.0, 0.50, 0.16, 0.96)
        f:SetScript("OnDragStart", function(sf) sf:StartMoving() end)
        f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing() end)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        t:SetPoint("TOPLEFT", 14, -10); t:SetText("|cffff7a29VRK Fire Mage Dashboard (v6.9.0)|r")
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
    local fm = NS.FireMasteryPlus
    local fe = NS.FireAoEAndEconomy
    local baseC, effC = 5, 5
    if fe then baseC, effC = fe:GetEffectiveFireCrit(buffs) end
    local fbCT = self:GetFireballCastTime()
    local _, tPct = self:GetFireThreatMultiplier(buffs)
    local pRatio, pInst, pHard = self:GetInstantPyroRatio()
    local fast, med, slow, cnt = self:GetReactionStats()
    local rLine = fast and string.format("%dms best | %dms med | %dms max (%d)", fast, med, slow, cnt) or "(no Pyro procs cast yet)"
    local coe, sc = false, false
    if fe then coe, sc = fe:HasCoESynergy(tDebuffs) end
    local cons = fe and fe:GetFireConsumableCounts() or {}
    local refund, refundPct = 0, 0
    if fe then refund, refundPct = fe:GetMoERefundPerCrit("Fireball") end
    local lines = {
        string.format("Mode: %s | Bias: %d/100 | Last Grade: |cff33ff99%s|r | Best AoE Pack: %d",
            (NS.SpecMastery and NS.SpecMastery.fireMode or "boss"), (VRKMageDB and VRKMageDB.fireBurstBias or 50), lastGrade, (fe and fe:GetBestAoEPack() or 0)),
        string.format("Fireball CT: %.1fs | Range: %dy | Crit: %.1f%% (eff %.1f%%)", fbCT, (fe and fe:GetFireRangeYards() or 35), baseC, effC),
        string.format("Instant Pyro: %.0f%% (%d inst / %d hard) | Threat Mult: %d%% | Pushback Res: %d%%",
            pRatio, pInst, pHard, tPct, self:GetPushbackResistPct()),
        "Pyro Reaction: " .. rLine,
        string.format("MoE Refund: ~%d MP/crit (%.0f%%) | CoE:%s Scorch:%s", refund, refundPct, coe and "YES" or "no", sc and "YES" or "no"),
        "Scorch Lead: " .. ((fm and fm:GetScorchLeader()) or "unassigned (/vrkmage scorchlead <name>)"),
        "Armor Rec: " .. (fe and fe:GetArmorAdvice(60, false) or "Molten Armor"),
        "OOM Est: " .. ((fe and fe:GetSecondsToOOM() and string.format("%.0fs", fe:GetSecondsToOOM())) or "-") .. " | " .. (fe and fe:GetRecoverySequence(buffs) or ""),
        "Hit: " .. self:GetFireHitSummary(),
        string.format("Casts: FB:%d FFB:%d Sc:%d FBlast:%d BW:%d FS:%d LB:%d",
            sessionCasts.fireball, sessionCasts.ffb, sessionCasts.scorch, sessionCasts.fireblast, sessionCasts.blastwave, sessionCasts.flamestrike, sessionCasts.livingbomb),
        "Cons: " .. (#cons > 0 and table.concat(cons, ", ") or "(none in bags)"),
        "Talents: " .. (fe and fe:GetTalentSummary() or "-"),
        "Weights: " .. self:GetDynamicWeights("burn"),
    }
    self.dash.body:SetText(table.concat(lines, "\n"))
end

function FU:RunFireCheck()
    local list = {
        { "#1111-#1130", "FireMasteryPlus" },
        { "#1131-#1150", "FireAoEAndEconomy" },
        { "#1151-#1170", "FireUtilityAndUI" },
    }
    local ok = 0
    NS.Print("|cffff7a29=== VRK_Mage Fire v6.9.0 Self-Test ===|r")
    for i = 1, #list do
        local loaded = NS[list[i][2]] ~= nil
        if loaded then ok = ok + 1 end
        NS.Print(string.format("  %s %-22s %s", list[i][1], list[i][2], loaded and "|cff33ff99OK|r" or "|cffff5555MISSING|r"))
    end
    NS.Print(string.format("|cff33ff99Fire v6.9.0 Ready: %d/3 modules (60 Fire upgrades active)!|r", ok))
end

function FU:Init()
    self:InitSplitBar()
    self:ApplySettings()
end
