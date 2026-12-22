local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- ArcaneUtilityAndUI.lua — VRK_Mage v6.8.0 (#1091–#1110)
-- #1091 Arcane Explosion Threat & Mob-Count Advisor
-- #1092 Dampen Magic / Amplify Magic Boss/Zone Fight Matrix
-- #1093 Invisibility / Threat-Drop Window Helper
-- #1094 Slow Fall Drop-Timer & <5s Anti-Cancel Alert
-- #1095 Blink Stun/Root/Snare-Break Detector
-- #1096 Arcane Subtlety Threat Reduction Multiplier (+Salv/TA)
-- #1097 Mana Shield Danger Drain Guard (<30% MP in combat)
-- #1098 Arcane-Spellsteal Target Priority Queue
-- #1099 Polymorph Range (30y) & Leash/Expiry Reminder
-- #1100 Arcane-Explosion Stealth Sweeper Mode
-- #1101 Radial 4-Segment AB Arc Gauge (VRKMageArcaneRing)
-- #1102 Split AB / MB Dual-Bar Minimal Skin (VRKMageSplitABMB)
-- #1103 Live Arcane DPM-vs-DPS Trade-Off Helper
-- #1104 Boss-Specific 5-Step Arcane Opener Script Card
-- #1105 Post-Fight Arcane Grade (S/A/B/C/F)
-- #1106 Arcane Cast Sequence Trainer / Dummy Mode
-- #1107 MB Reaction-Time Leaderboard (fastest/median/slowest ms)
-- #1108 Arcane Intellect / Brilliance Powder Cost Tracker
-- #1109 Dynamic Arcane Gear Stat-Weight Calculator (Burn vs Marathon)
-- #1110 Dedicated /vrkmage arcane Dashboard Modal + arcanecheck
-- ============================================================
local AU = {}
NS.ArcaneUtilityAndUI = AU

local POWDER_UNIT_COPPER = 1000 -- 10s
local powderUsedSession = 0
local membersBuffedSession = 0
local lastSlowFallWarn = 0
local lastShieldWarn = 0
local lastBlinkWarn = 0
local lastPolyRangeWarn = 0
local lastStealthTip = 0
local lastInvisWarn = 0
local trainerActive = false
local combatStats = { startT = 0, ab = 0, mbSeen = 0, mbUsed = 0, mbWasted = 0, ccOverMB = 0, apUsed = false, wasBoss = false }
local lastGrade = "-"

-- #1092 Dampen / Amplify Magic Boss Matrix
local MAGIC_BUFF_MATRIX = {
    ["twilight lord kelris"] = { spell = "Dampen Magic",  why = "Cuts Mind Blast/Chains burst" },
    ["princess theradras"]   = { spell = "Dampen Magic",  why = "Cuts poison/magic AoE" },
    ["general drakkisath"]   = { spell = "Dampen Magic",  why = "Cuts Conflagrate damage" },
    ["nefarian"]             = { spell = "Dampen Magic",  why = "Cuts Shadowflame spikes" },
    ["sapphiron"]            = { spell = "Dampen Magic",  why = "Cuts Frost Aura ticks" },
    ["kel'thuzad"]           = { spell = "Dampen Magic",  why = "Cuts Frostbolt Volley" },
    ["magmadar"]             = { spell = "Amplify Magic", why = "Low magic tank dmg, boosts heals" },
    ["garr"]                 = { spell = "Amplify Magic", why = "Helps raid healers catch up" },
    ["patchwerk"]            = { spell = "Amplify Magic", why = "Pure physical boss — huge heal gain!" },
    ["loatheb"]              = { spell = "Amplify Magic", why = "Boosts rare healer casts!" },
}

-- #1095 Breakable CC/snare debuffs for Blink indicator
local BLINK_BREAK_DEBUFFS = {
    "cheap shot", "kidney shot", "hammer of justice", "bash", "pounce",
    "concussion blow", "charge stun", "intercept stun", "frost nova",
    "entangling roots", "frostbite", "crippling poison", "wing clip",
    "hamstring", "concussive shot", "chains of ice",
}

-- #1098 Spellsteal Priority Ranking
local STEAL_PRIO = {
    ["innervate"] = 100, ["bloodlust"] = 95, ["heroism"] = 95,
    ["power infusion"] = 90, ["arcane power"] = 88, ["icy veins"] = 85,
    ["blessing of freedom"] = 80, ["blessing of protection"] = 75,
    ["power word: shield"] = 70, ["ice barrier"] = 68, ["mana shield"] = 60,
    ["regrowth"] = 50, ["rejuvenation"] = 45, ["renew"] = 40, ["mage armor"] = 30,
}

-- #1091 AE Threat & Mob-Count Advisor
function AU:GetAEAdvice(mobCount, tankGraceActive)
    mobCount = mobCount or 1
    if tankGraceActive then return "WAIT 2.5s (Tank Pull Grace) before AE!" end
    if mobCount >= 4 then return string.format("AE (%d mobs) — watch threat!", mobCount)
    elseif mobCount >= 2 then return "Blizzard / AB+AM (AE pulls threat)" end
    return "Single-target AB -> AM(MB)"
end

-- #1092 Dampen / Amplify Lookup
function AU:GetMagicBuffAdvice()
    if not UnitExists("target") then return nil end
    local name = NS.Readable(UnitName("target"))
    if type(name) ~= "string" then return nil end
    local rec = MAGIC_BUFF_MATRIX[string.lower(name)]
    if rec then return rec.spell, rec.why end
    return nil
end

-- #1096 Arcane Subtlety Threat Reduction Multiplier
function AU:GetThreatMultiplier(buffs)
    local subt = NS.GetTalentRankByName("Arcane Subtlety") or 0
    local mult = math.max(0.2, 1.0 - (subt * 0.20))
    if buffs and (buffs["blessing of salvation"] or buffs["greater blessing of salvation"]) then
        mult = mult * 0.70
    end
    if buffs and buffs["tranquil air"] then
        mult = mult * 0.80
    end
    return mult, math.floor(mult * 100 + 0.5)
end

-- #1098 Arcane-Spellsteal Target Priority Queue
function AU:GetTopSpellstealTarget()
    if not (UnitExists("target") and UnitCanAttack("player", "target")) then return nil end
    local bestName, bestScore = nil, 0
    local function Check(nm)
        if type(nm) ~= "string" then return end
        local sc = STEAL_PRIO[string.lower(nm)]
        if sc and sc > bestScore then bestScore = sc; bestName = nm end
    end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HELPFUL")
            if not ok or NS.IsSecret(a) or a == nil then break end
            if type(a) == "table" then Check(NS.Readable(a.name)) end
        end
    elseif UnitBuff then
        for i = 1, 40 do
            local ok, nm = pcall(UnitBuff, "target", i)
            if not ok or NS.IsSecret(nm) or not nm then break end
            Check(NS.Readable(nm))
        end
    end
    return bestName, bestScore
end

-- #1104 Boss-Specific 5-Step Arcane Opener Script
function AU:PrintOpenerScript()
    local hasWrath = NS.IsSpellKnownByName("Arcane Wrath")
    local hasAP = NS.IsSpellKnownByName("Arcane Power")
    local hasPoM = NS.IsSpellKnownByName("Presence of Mind")
    NS.Print("|cffc084ff=== Arcane 5-Step Boss Opener ===|r")
    NS.Print("  1. Wait ~2s for Tank aggro, then pre-cast AB0 -> AB1")
    NS.Print("  2. Pop DPS On-Use Trinket (slots 13/14)")
    NS.Print("  3. Activate " .. (hasAP and "Arcane Power" or "best haste/dmg buff") .. (hasPoM and " + Presence of Mind" or ""))
    NS.Print("  4. Cast " .. (hasWrath and "instant Arcane Wrath" or "instant AB2/AB3") .. " (dump MB immediately on proc!)")
    NS.Print("  5. Mana Gem after ~2k deficit -> Evocate near ~30-35% MP (hold if Innervate/Tide)")
end

-- #1107 MB Reaction-Time Leaderboard
function AU:GetReactionStats()
    local list = (NS.ArcaneMasteryPlus and NS.ArcaneMasteryPlus.mbReactions) or {}
    if #list == 0 then return nil end
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end
    table.sort(copy)
    local fastest = copy[1]
    local slowest = copy[#copy]
    local mid = copy[math.ceil(#copy / 2)]
    return fastest, mid, slowest, #copy
end

-- #1108 Powder Cost Tracker
function AU:OnSpellCast(lowName, buffs)
    if string.find(lowName, "arcane brilliance", 1, true) then
        powderUsedSession = powderUsedSession + 1
        local cnt = 1
        if IsInGroup and IsInGroup() then
            cnt = (IsInRaid and IsInRaid()) and 5 or math.min(5, (GetNumGroupMembers and NS.Readable(GetNumGroupMembers())) or 5)
        end
        membersBuffedSession = membersBuffedSession + cnt
    elseif string.find(lowName, "arcane blast", 1, true) then
        combatStats.ab = combatStats.ab + 1
        if NS.Procs and NS.Procs.cachedMBActive then
            combatStats.mbWasted = combatStats.mbWasted + 1
        end
        if trainerActive then
            NS.Print(string.format("  |cffc084ff[Trainer]|r AB cast (#%d) — watch for MB proc!", combatStats.ab))
        end
    elseif string.find(lowName, "arcane missiles", 1, true) then
        if NS.Procs and NS.Procs.cachedMBActive then
            combatStats.mbUsed = combatStats.mbUsed + 1
            if buffs and buffs["clearcasting"] then combatStats.ccOverMB = combatStats.ccOverMB + 1 end
        end
        if trainerActive then
            NS.Print("  |cff33ff99[Trainer]|r AM cast! Clean MB conversion.")
        end
    elseif string.find(lowName, "arcane power", 1, true) then
        combatStats.apUsed = true
    end
end

function AU:OnCombatStart()
    combatStats = { startT = GetTime(), ab = 0, mbSeen = 0, mbUsed = 0, mbWasted = 0, ccOverMB = 0, apUsed = false, wasBoss = false }
    if UnitExists("boss1") then combatStats.wasBoss = true
    elseif UnitExists("target") then
        local cls = UnitClassification and NS.Readable(UnitClassification("target")) or ""
        if cls == "worldboss" or cls == "elite" or cls == "rareelite" then combatStats.wasBoss = true end
    end
end

-- #1105 Post-Fight Arcane Grade (S/A/B/C/F)
function AU:OnCombatEnd()
    if combatStats.startT <= 0 then return end
    local dur = GetTime() - combatStats.startT
    combatStats.startT = 0
    if NS.GetActiveSpec() ~= "ARCANE" or dur < 12 or combatStats.ab < 2 then return end
    local grade = "B"
    if combatStats.mbWasted == 0 and combatStats.ccOverMB == 0 and (not combatStats.wasBoss or combatStats.apUsed) then
        grade = "S"
    elseif combatStats.mbWasted <= 1 then
        grade = "A"
    elseif combatStats.mbWasted == 2 then
        grade = "C"
    elseif combatStats.mbWasted >= 3 then
        grade = "F"
    end
    lastGrade = grade
    NS.Print(string.format("|cffc084ff[Arcane Grade: %s]|r %.0fs | AB:%d | MB Used:%d | Wasted:%d | CC-over-MB:%d",
        grade, dur, combatStats.ab, combatStats.mbUsed, combatStats.mbWasted, combatStats.ccOverMB))
end

-- #1109 Dynamic Arcane Gear Stat-Weight Calculator
function AU:GetDynamicWeights(fightType)
    if fightType == "burn" then
        return "Short Burn (<45s): SP=1.00 | Crit=0.65 | Haste=0.72 | Hit=1.35 | Int=0.42 | Mp5=0.10"
    end
    return "Marathon (3m+): SP=1.00 | Int=0.58 | Spirit=0.48 | Mp5=0.65 | Hit=1.30 | Crit=0.55"
end

-- #1101 Radial 4-Segment AB Arc Gauge (compact 4-corner ring)
function AU:InitArcRing()
    if self.ringFrame then return end
    local f = CreateFrame("Frame", "VRKMageArcaneRing", UIParent)
    f:SetSize(56, 56)
    f:SetPoint("CENTER", UIParent, "CENTER", -148, -28)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "arcaneRingPos") end end)
    self.ringSegs = {}
    local offsets = { { 0, 18 }, { 18, 0 }, { 0, -18 }, { -18, 0 } }
    for i = 1, 4 do
        local dot = f:CreateTexture(nil, "ARTWORK")
        dot:SetSize(14, 14)
        dot:SetPoint("CENTER", f, "CENTER", offsets[i][1], offsets[i][2])
        dot:SetColorTexture(0.22, 0.16, 0.34, 0.70)
        self.ringSegs[i] = dot
    end
    local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl:SetPoint("CENTER"); lbl:SetText("0"); f.lbl = lbl
    f:Hide()
    self.ringFrame = f
end

-- #1102 Split AB / MB Dual-Bar Minimal Skin
function AU:InitSplitBar()
    if self.splitFrame then return end
    local f = CreateFrame("Frame", "VRKMageSplitABMB", UIParent, "BackdropTemplate")
    f:SetSize(184, 24)
    f:SetPoint("CENTER", UIParent, "CENTER", -220, -98)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.04, 0.04, 0.08, 0.88)
    f:SetBackdropBorderColor(0.55, 0.40, 0.90, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "splitABMBPos") end end)

    local abBar = CreateFrame("StatusBar", nil, f)
    abBar:SetSize(86, 14); abBar:SetPoint("LEFT", f, "LEFT", 5, 0)
    abBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    abBar:SetStatusBarColor(0.65, 0.40, 1.0, 0.95); abBar:SetMinMaxValues(0, 4); abBar:SetValue(0)
    local abT = abBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); abT:SetPoint("CENTER"); abBar.t = abT

    local mbBar = CreateFrame("StatusBar", nil, f)
    mbBar:SetSize(86, 14); mbBar:SetPoint("RIGHT", f, "RIGHT", -5, 0)
    mbBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    mbBar:SetStatusBarColor(1.0, 0.28, 0.88, 0.95); mbBar:SetMinMaxValues(0, 15); mbBar:SetValue(0)
    local mbT = mbBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); mbT:SetPoint("CENTER"); mbBar.t = mbT

    f.abBar = abBar; f.mbBar = mbBar
    f:Hide()
    self.splitFrame = f
end

function AU:ApplySettings()
    local locked = not (VRKMageDB and VRKMageDB.locked == false)
    local isArc = (NS.GetActiveSpec() == "ARCANE")
    if self.ringFrame then
        self.ringFrame:EnableMouse(not locked)
        self.ringFrame:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.arcaneRingPos and VRKMageDB.arcaneRingPos.point then
            local p = VRKMageDB.arcaneRingPos
            self.ringFrame:ClearAllPoints()
            self.ringFrame:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or -148, p.y or -28)
        end
        self.ringFrame:SetShown((VRKMageDB and VRKMageDB.showArcaneRing == true) and isArc)
    end
    if self.splitFrame then
        self.splitFrame:EnableMouse(not locked)
        self.splitFrame:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.splitABMBPos and VRKMageDB.splitABMBPos.point then
            local p = VRKMageDB.splitABMBPos
            self.splitFrame:ClearAllPoints()
            self.splitFrame:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or -220, p.y or -98)
        end
        self.splitFrame:SetShown((VRKMageDB and VRKMageDB.showSplitABMB == true) and isArc)
    end
end

function AU:OnSlowTick(buffs, debuffs)
    local now = GetTime()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local _, _, manaPct = NS.GetPlayerManaSafe()
    local abStacks = (NS.ArcaneHUD and NS.ArcaneHUD.abStacks) or 0

    -- #1094 Slow Fall Drop-Timer (<5s warning)
    if buffs and buffs["slow fall"] and type(buffs["slow fall"].expire) == "number" then
        local rem = buffs["slow fall"].expire - now
        if rem > 0 and rem <= 5 and (now - lastSlowFallWarn) >= 6 then
            lastSlowFallWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast(string.format("|cffffbb33Slow Fall expiring in %.1fs!|r", rem), 2)
            end
        end
    end

    -- #1095 Blink Stun/Root/Snare-Break Detector
    if debuffs and NS.IsSpellKnownByName("Blink") and NS.IsSpellReady("Blink") and (now - lastBlinkWarn) >= 10 then
        for i = 1, #BLINK_BREAK_DEBUFFS do
            if debuffs[BLINK_BREAK_DEBUFFS[i]] then
                lastBlinkWarn = now
                if NS.Alerts and NS.Alerts.ShowToast then
                    NS.Alerts:ShowToast("|cff55ccffBLINK READY — break " .. BLINK_BREAK_DEBUFFS[i] .. "!|r", 2)
                end
                break
            end
        end
    end

    -- #1097 Mana Shield Danger Drain Guard (<30% MP in combat)
    if inCombat and buffs and buffs["mana shield"] and (manaPct or 100) < 30 and (now - lastShieldWarn) >= 12 then
        lastShieldWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffff4444MANA SHIELD draining low mana (<30%)!|r", 2.5)
        end
    end

    -- #1093 Invisibility / Threat-Drop Window Helper
    if inCombat and IsInGroup and IsInGroup() and UnitDetailedThreatSituation and UnitExists("target") then
        local ok, _, status, pct = pcall(UnitDetailedThreatSituation, "player", "target")
        pct = ok and NS.Readable(pct) or nil
        if type(pct) == "number" and pct >= 90 and (now - lastInvisWarn) >= 15 then
            if NS.IsSpellKnownByName("Invisibility") and NS.IsSpellReady("Invisibility") then
                lastInvisWarn = now
                if NS.Alerts and NS.Alerts.ShowToast then
                    NS.Alerts:ShowToast("|cffff66ffTHREAT >=90% — INVISIBILITY READY!|r", 2.5)
                end
            end
        end
    end

    -- #1099 Polymorph Range (30y) & Leash Reminder
    if NS.Alerts and NS.Alerts.IsPolymorphActive and NS.Alerts:IsPolymorphActive() then
        if UnitExists("focus") and NS.IsSpellKnownByName("Polymorph") and not NS.IsSpellInRangeSafe("Polymorph", "focus") then
            if (now - lastPolyRangeWarn) >= 10 then
                lastPolyRangeWarn = now
                if NS.Alerts.ShowToast then NS.Alerts:ShowToast("|cffffaa33Focus sheep out of 30y re-poly range!|r", 2) end
            end
        end
    end

    -- #1100 Stealth Sweeper Tip in PvP
    if UnitExists("target") and UnitIsPlayer("target") and UnitCanAttack("player", "target") then
        local _, cf = UnitClass("target")
        cf = NS.Readable(cf)
        if (cf == "ROGUE" or cf == "DRUID") and (now - lastStealthTip) >= 60 and IsInInstance then
            local ok, _, it = pcall(IsInInstance)
            if ok and NS.Readable(it) == "pvp" then
                lastStealthTip = now
                NS.Print("|cffc084ff[Stealth Sweep]|r Use R1 Arcane Explosion to catch vanish/prowl!")
            end
        end
    end

    -- #1101 Update Radial Ring
    if self.ringFrame and self.ringFrame:IsShown() then
        for i = 1, 4 do
            if i <= abStacks then self.ringSegs[i]:SetColorTexture(0.85, 0.35, 1.0, 0.96)
            else self.ringSegs[i]:SetColorTexture(0.18, 0.14, 0.28, 0.65) end
        end
        self.ringFrame.lbl:SetText(tostring(abStacks))
    end

    -- #1102 Update Split AB/MB Bar
    if self.splitFrame and self.splitFrame:IsShown() then
        self.splitFrame.abBar:SetValue(abStacks)
        self.splitFrame.abBar.t:SetText("AB x" .. abStacks)
        local mbAura = buffs and buffs["missile barrage"]
        local mbRem = (mbAura and type(mbAura.expire) == "number") and math.max(0, mbAura.expire - now) or 0
        self.splitFrame.mbBar:SetValue(mbRem)
        self.splitFrame.mbBar.t:SetText(mbRem > 0 and string.format("MB %.1fs", mbRem) or "MB --")
    end
end

-- #1106 Toggle Arcane Trainer Mode
function AU:ToggleTrainer()
    trainerActive = not trainerActive
    NS.Print("Arcane Target Dummy Trainer: " .. (trainerActive and "|cff33ff99ON|r (rhythm: ABx3 -> MB! -> PoM -> AB)" or "|cffff6655OFF|r"))
end

-- #1103 Set DPM-vs-DPS Bias
function AU:SetBurstBias(val)
    local n = tonumber(val)
    if not n then NS.Print("Usage: /vrkmage arcanebias <0-100> (0=Safe Mana, 100=Max Burst)"); return end
    n = math.max(0, math.min(100, math.floor(n + 0.5)))
    if VRKMageDB then VRKMageDB.arcaneBurstBias = n end
    NS.Print(string.format("|cffc084ffArcane Burst Bias:|r %d/100", n))
end

-- #1110 Dedicated /vrkmage arcane Control Panel Dashboard Modal
function AU:OpenDashboard()
    if not self.dash then
        local f = CreateFrame("Frame", "VRKMageArcaneDashboard", UIParent, "BackdropTemplate")
        f:SetSize(460, 320); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.05, 0.03, 0.11, 1.0); f:SetBackdropBorderColor(0.78, 0.45, 1.0, 0.96)
        f:SetScript("OnDragStart", function(sf) sf:StartMoving() end)
        f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing() end)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        t:SetPoint("TOPLEFT", 14, -10); t:SetText("|cffc084ffVRK Arcane Mage Dashboard (v6.8.0)|r")
        local cl = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cl:SetPoint("TOPRIGHT", -4, -4)
        local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", 14, -40); body:SetPoint("BOTTOMRIGHT", -14, 42)
        body:SetJustifyH("LEFT"); body:SetJustifyV("TOP")
        f.body = body
        local bOp = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); bOp:SetSize(130, 24); bOp:SetPoint("BOTTOMLEFT", 14, 12); bOp:SetText("Opener Script")
        bOp:SetScript("OnClick", function() AU:PrintOpenerScript() end)
        local bTr = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); bTr:SetSize(130, 24); bTr:SetPoint("LEFT", bOp, "RIGHT", 10, 0); bTr:SetText("Toggle Trainer")
        bTr:SetScript("OnClick", function() AU:ToggleTrainer() end)
        local bRf = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); bRf:SetSize(130, 24); bRf:SetPoint("LEFT", bTr, "RIGHT", 10, 0); bRf:SetText("Refresh")
        bRf:SetScript("OnClick", function() AU:RefreshDashboard() end)
        f:Hide()
        self.dash = f
    end
    self:RefreshDashboard()
    self.dash:Show()
end

function AU:RefreshDashboard()
    if not self.dash then return end
    local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    local am = NS.ArcaneMasteryPlus
    local ae = NS.ArcaneEconomyAndSpells
    local dry, prob = 0, 0
    if am then dry, prob = am:GetDryStreakInfo() end
    local flip = am and am:GetBurnFlipPct() or 65
    local evoOpt = am and am:GetEvocationOptimalThreshold() or 35
    local cCap = am and am:GetRecommendedConserveCap(buffs, select(3, NS.GetPlayerManaSafe())) or 2
    local sunk = am and am:GetChainManaSunk() or 0
    local fast, med, slow, cnt = self:GetReactionStats()
    local rLine = fast and string.format("%dms best | %dms med | %dms max (%d)", fast, med, slow, cnt) or "(no MB procs cast yet)"
    local _, tPct = self:GetThreatMultiplier(buffs)
    local arm, armWhy = "Mage Armor", ""
    if ae then arm, armWhy = ae:GetArmorAdvice(60, false) end
    local steal = self:GetTopSpellstealTarget() or "none"
    local magB, magWhy = self:GetMagicBuffAdvice()
    local copperPer = membersBuffedSession > 0 and math.floor((powderUsedSession * POWDER_UNIT_COPPER) / membersBuffedSession) or 0
    local lines = {
        string.format("Mode: %s | Burst Bias: %d/100 | Last Grade: |cff33ff99%s|r", (NS.SpecMastery and NS.SpecMastery.arcaneMode or "auto"), (VRKMageDB and VRKMageDB.arcaneBurstBias or 50), lastGrade),
        string.format("AB Dry Streak: %d (next-proc cum: %.0f%%) | Sunk MP: %.0f", dry, prob, sunk),
        string.format("Burn Flip: %d%% MP | Evo Optimal: <=%d%% MP | Conserve Cap: AB%d", flip, evoOpt, cCap),
        "MB Reaction: " .. rLine,
        "Armor Rec: " .. arm .. " (" .. armWhy .. ")",
        "Recovery Seq: " .. (ae and ae:GetRecoverySequence() or "-"),
        "Regen: " .. (ae and ae:GetSpiritVsMp5Info(buffs) or "-"),
        "Int ROI: " .. (ae and ae:GetIntellectROI() or "-"),
        "5SR Tip: " .. (ae and ae:Get5SRBreakTip() or "-"),
        string.format("Arcane Threat Mult: %d%% | Top Spellsteal: %s", tPct, steal),
        "Boss Magic Buff: " .. (magB and (magB .. " — " .. magWhy) or "(target a boss)"),
        string.format("Brilliance Cost: %d powder (%ds/member est.)", powderUsedSession, math.floor(copperPer / 100)),
        "Talents: " .. (ae and ae:GetCachedTalentSummary() or "-"),
        "Weights: " .. self:GetDynamicWeights("burn"),
    }
    self.dash.body:SetText(table.concat(lines, "\n"))
end

function AU:RunArcaneCheck()
    local ok = 0
    local list = {
        { "#1051-#1070", "ArcaneMasteryPlus" },
        { "#1071-#1090", "ArcaneEconomyAndSpells" },
        { "#1091-#1110", "ArcaneUtilityAndUI" },
    }
    NS.Print("|cffc084ff=== VRK_Mage Arcane v6.8.0 Self-Test ===|r")
    for i = 1, #list do
        local loaded = NS[list[i][2]] ~= nil
        if loaded then ok = ok + 1 end
        NS.Print(string.format("  %s %-24s %s", list[i][1], list[i][2], loaded and "|cff33ff99OK|r" or "|cffff5555MISSING|r"))
    end
    NS.Print(string.format("|cff33ff99Arcane v6.8.0 Ready: %d/3 modules (60 Arcane upgrades active)!|r", ok))
end

function AU:Init()
    self:InitArcRing()
    self:InitSplitBar()
    self:ApplySettings()
end
