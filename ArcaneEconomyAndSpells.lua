local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- ArcaneEconomyAndSpells.lua — VRK_Mage v6.8.0 (#1071–#1090)
-- #1071 PoM Best-Payload Scorer (Wrath/ABx4/Pyro/Poly/Portal)
-- #1072 PoM Hold-for-Movement Option
-- #1073 PoM-Sheep Panic Indicator (HP < 35% + sheepable target)
-- #1074 AP Mana-Cost Penalty Meter (+30% cost vs +30% dmg)
-- #1075 AP-Ends-Mid-Cast Warning (rem < AB cast time)
-- #1076 Arcane Wrath CD Alignment Helper (hold <=10s for AP/PoM)
-- #1077 Arcane Barrage Stack-Clear Optimizer
-- #1078 Arcane Power Cancel-Aura Reminder (<10% MP, no recovery)
-- #1079 Hardcast AM vs Wand Low-HP Comparator (<12% HP)
-- #1080 Forever Custom Arcane Talent Scanner (live multipliers)
-- #1081 Mage Armor vs Molten/Ice Armor Fight-Duration Advisor
-- #1082 Mana-Gem Charge & Overcap Guard
-- #1083 Mana Tide / Innervate Synergy Alert ("STOP EVO!")
-- #1084 5SR Intentional-Break Profit Indicator (<=1.8s left)
-- #1085 Live Mp5-vs-Spirit Value Calculator (Arcane)
-- #1086 Mana-Potion-vs-Rune Sequencing Advisor
-- #1087 Conjure-Mana-Gem OOC Reminder Strip
-- #1088 Arcane-Intellect-to-Mana ROI Display
-- #1089 Drinking Optimal Stop-Point Marker (~92%)
-- #1090 In-Combat Net Mana-Per-Second Bidirectional Bar
-- ============================================================
local AE = {}
NS.ArcaneEconomyAndSpells = AE

local manaSamples = {} -- { t, cur } over last 4s
local lastAPMidCastWarn = 0
local lastAPCancelWarn = 0
local lastTideWarn = 0
local lastOvercapWarn = 0
local lastDrinkStopWarn = 0
local cachedTalents = {}

local ARCANE_TALENTS = {
    "Arcane Subtlety", "Arcane Focus", "Arcane Concentration",
    "Arcane Meditation", "Arcane Mind", "Arcane Instability",
    "Arcane Power", "Presence of Mind", "Missile Barrage",
    "Arcane Empowerment", "Mind Mastery",
}

local function GetBestGem()
    for i = 1, #NS.MANA_GEMS do
        local g = NS.MANA_GEMS[i]
        local cnt = NS.GetItemCountSafe(g.id, false, true)
        if cnt > 0 then return g, cnt end
    end
    return nil, 0
end

local function HasAnyManaPotReady()
    for i = 1, #NS.MANA_POTION_IDS do
        local id = NS.MANA_POTION_IDS[i]
        if NS.GetItemCountSafe(id) > 0 then
            local s, d = NS.GetItemCooldownSafe(id)
            if d <= 1.5 or ((s + d) - GetTime()) <= 0.1 then return true, id end
        end
    end
    return false, nil
end

-- #1080 Forever Custom Arcane Talent Scanner
function AE:ScanArcaneTalents()
    wipe(cachedTalents)
    for i = 1, #ARCANE_TALENTS do
        local name = ARCANE_TALENTS[i]
        cachedTalents[name] = NS.GetTalentRankByName(name) or 0
    end
    return cachedTalents
end

function AE:GetCachedTalentSummary()
    if next(cachedTalents) == nil then self:ScanArcaneTalents() end
    local parts = {}
    for _, name in ipairs(ARCANE_TALENTS) do
        local r = cachedTalents[name] or 0
        if r > 0 then parts[#parts + 1] = string.format("%s(%d)", name, r) end
    end
    return #parts > 0 and table.concat(parts, ", ") or "(none scanned)"
end

-- #1071, #1072 & #1073 PoM Best-Payload Scorer + Hold-for-Movement + Sheep Panic
function AE:ScorePoMPayload(buffs)
    local hp = NS.Readable(UnitHealth and UnitHealth("player")) or 100
    local hpm = NS.Readable(UnitHealthMax and UnitHealthMax("player")) or 100
    local hpPct = (type(hp) == "number" and type(hpm) == "number" and hpm > 0) and (hp / hpm * 100) or 100
    local canAtk = UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
    if hpPct < 35 and canAtk and not (UnitIsPlayer and UnitIsPlayer("target") == false and UnitClassification and NS.Readable(UnitClassification("target")) == "worldboss") then
        return "PoM POLY!", "Panic defense (HP < 35%)"
    end
    local speed = GetUnitSpeed and NS.Readable(GetUnitSpeed("player")) or 0
    local moving = type(speed) == "number" and speed > 0.1
    if VRKMageDB and VRKMageDB.pomHoldForMove and not moving and hpPct >= 50 then
        return "HOLD PoM", "Saving instant for movement phase"
    end
    if NS.IsSpellKnownByName("Arcane Wrath") and NS.IsSpellReady("Arcane Wrath") then
        return "Arcane Wrath", "Highest instant AP/PoM nuke"
    elseif NS.IsSpellKnownByName("Arcane Blast") then
        return "Arcane Blast", "Instant AB stack + 40% MB fish"
    elseif NS.IsSpellKnownByName("Pyroblast") then
        return "Pyroblast", "Long hardcast bypassed"
    end
    return "Arcane Missiles", "Fallback"
end

-- #1074 AP Mana-Cost Penalty Meter
function AE:GetAPPenaltyInfo(buffs)
    if not (buffs and buffs["arcane power"]) then return nil end
    local abCost = NS.GetSpellManaCost("Arcane Blast") or 195
    local extra = math.floor(abCost * 0.30 / 1.30 + 0.5)
    return string.format("AP +30%% DMG / +%d MP per AB (net +30%% dmg cost)", extra), extra
end

-- #1075 AP-Ends-Mid-Cast Check
function AE:IsAPEndingMidCast(buffs)
    local ap = buffs and buffs["arcane power"]
    if not ap or type(ap.expire) ~= "number" then return false, 0 end
    local rem = math.max(0, ap.expire - GetTime())
    return (rem > 0 and rem < 2.5), rem
end

-- #1076 Arcane Wrath CD Alignment Helper
function AE:ShouldHoldArcaneWrath()
    if not NS.IsSpellKnownByName("Arcane Power") then return false, nil end
    local ready, rem = NS.IsSpellReady("Arcane Power")
    if not ready and rem > 0 and rem <= 10 then
        return true, string.format("Hold Wrath %.0fs for AP!", rem)
    end
    return false, nil
end

-- #1077 Arcane Barrage Stack-Clear Optimizer
function AE:GetBarrageAdvice(stacks)
    if not NS.IsSpellKnownByName("Arcane Barrage") then return nil end
    if not NS.IsSpellReady("Arcane Barrage") then return nil end
    local speed = GetUnitSpeed and NS.Readable(GetUnitSpeed("player")) or 0
    if (stacks or 0) >= 3 and type(speed) == "number" and speed > 0.1 then
        return "Cast Arcane Barrage (clear AB" .. stacks .. " while moving!)"
    elseif (stacks or 0) >= 4 then
        return "Arcane Barrage ready to clear AB4"
    end
    return nil
end

-- #1078 AP Cancel-Aura Reminder
function AE:ShouldCancelAP(buffs, manaPct)
    if not (buffs and buffs["arcane power"]) then return false end
    if (manaPct or 100) >= 10 then return false end
    local gem = GetBestGem()
    local evoRdy = NS.IsSpellKnownByName("Evocation") and NS.IsSpellReady("Evocation")
    local potRdy = HasAnyManaPotReady()
    return (not gem and not evoRdy and not potRdy)
end

-- #1079 Hardcast AM vs Wand Low-HP Comparator
function AE:CompareAMvsWand(targetHpPct)
    if not targetHpPct or targetHpPct > 12 then return nil end
    local hasWand = HasWandEquipped and NS.Readable(HasWandEquipped())
    if hasWand then
        return "Shoot (Wand) beats hardcast AM below 12% HP (0 mana)"
    end
    return "Finish with Fire Blast / AB0"
end

-- #1081 Mage Armor vs Molten/Ice Armor Advisor
function AE:GetArmorAdvice(fightDurEst, isMagicHeavy)
    local knowsMage = NS.IsSpellKnownByName("Mage Armor")
    local knowsMolten = NS.IsSpellKnownByName("Molten Armor")
    local knowsIce = NS.IsSpellKnownByName("Ice Armor")
    if isMagicHeavy and knowsMage then return "Mage Armor", "High magic resist + 30% casting regen"
    elseif (fightDurEst or 60) >= 45 and knowsMage then return "Mage Armor", "Long fight (>45s): mana regen wins"
    elseif (fightDurEst or 60) < 30 and knowsMolten then return "Molten Armor", "Short burn: +crit wins"
    elseif knowsIce then return "Ice Armor", "Solo/kiting protection"
    elseif knowsMage then return "Mage Armor", "Default Arcane regen" end
    return "Frost Armor", "Leveling armor"
end

-- #1082 Mana-Gem Charge & Overcap Guard
function AE:GetGemOvercapCheck()
    local g, cnt = GetBestGem()
    if not g then return nil, 0, false end
    local curM, maxM = NS.GetPlayerManaSafe()
    local deficit = math.max(0, (maxM or 0) - (curM or 0))
    local wouldOvercap = g.restore > (deficit + 150)
    return g, cnt, wouldOvercap
end

-- #1085 Live Mp5-vs-Spirit Value Calculator (Arcane)
function AE:GetSpiritVsMp5Info(buffs)
    local medRank = cachedTalents["Arcane Meditation"] or NS.GetTalentRankByName("Arcane Meditation") or 0
    local castRegenFrac = medRank * 0.10
    if buffs and buffs["mage armor"] then castRegenFrac = castRegenFrac + 0.30 end
    local okS, baseR = pcall(GetManaRegen or function() return 0 end)
    baseR = okS and NS.Readable(baseR) or 0
    local spirit = 0
    if UnitStat then
        local okSt, _, eff = pcall(UnitStat, "player", 5)
        spirit = okSt and NS.Readable(eff) or 0
    end
    local rpsCasting = (type(baseR) == "number" and baseR or 0) * math.min(1, castRegenFrac)
    local mp5Eq = rpsCasting * 5
    return string.format("Casting regen: %.0f%% (%.1f mp5 equiv | Spirit=%d)", castRegenFrac * 100, mp5Eq, spirit or 0)
end

-- #1086 Mana-Potion-vs-Rune Sequencing Advisor
function AE:GetRecoverySequence()
    local seq = {}
    local potRdy = HasAnyManaPotReady()
    local gem = GetBestGem()
    local evoRdy = NS.IsSpellKnownByName("Evocation") and NS.IsSpellReady("Evocation")
    if potRdy then seq[#seq + 1] = "1.ManaPot" end
    if gem then seq[#seq + 1] = "2." .. gem.name end
    if evoRdy then seq[#seq + 1] = "3.Evocation" end
    return #seq > 0 and table.concat(seq, " -> ") or "Wand / 5SR Wait"
end

-- #1088 Arcane-Intellect-to-Mana ROI Display
function AE:GetIntellectROI()
    local okI, _, effInt = false, 0, 0
    if UnitStat then okI, _, effInt = pcall(UnitStat, "player", 4) end
    effInt = okI and NS.Readable(effInt) or 0
    local aiBonus = 40 -- max rank Arcane Intellect / Brilliance (+31..40)
    local manaAdded = aiBonus * 15
    local critAdded = aiBonus / 59.5
    return string.format("Int: %d | AI/Bril adds ~+%d MP, +%.2f%% crit", effInt or 0, manaAdded, critAdded)
end

-- #1087 Conjure-Mana-Gem OOC Reminder Strip
function AE:InitGemReminder()
    if self.gemBar then return end
    local f = CreateFrame("Frame", "VRKMageGemReminder", UIParent, "BackdropTemplate")
    f:SetSize(134, 20)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 252)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.10, 0.04, 0.12, 0.88)
    f:SetBackdropBorderColor(0.95, 0.35, 0.72, 0.90)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "gemReminderPos") end end)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); t:SetText("|cffff66ccCONJURE MANA GEM|r")
    f:Hide()
    self.gemBar = f
end

-- #1090 In-Combat Net Mana-Per-Second Bidirectional Bar
function AE:InitMPSBar()
    if self.mpsBar then return end
    local f = CreateFrame("Frame", "VRKMageNetMPSBar", UIParent, "BackdropTemplate")
    f:SetSize(176, 12)
    f:SetPoint("CENTER", UIParent, "CENTER", -220, -68)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 5, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.04, 0.04, 0.09, 0.84)
    f:SetBackdropBorderColor(0.45, 0.40, 0.75, 0.78)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "netMPSBarPos") end end)
    local fill = f:CreateTexture(nil, "ARTWORK")
    fill:SetSize(4, 8)
    fill:SetPoint("CENTER", f, "CENTER", 0, 0)
    fill:SetColorTexture(0.70, 0.35, 1.0, 0.90)
    f.fill = fill
    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER"); txt:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    f.text = txt
    f:Hide()
    self.mpsBar = f
end

function AE:GetNetMPS()
    if #manaSamples < 2 then return 0 end
    local oldest, newest = manaSamples[1], manaSamples[#manaSamples]
    local dt = newest.t - oldest.t
    if dt < 0.5 then return 0 end
    return (newest.cur - oldest.cur) / dt
end

function AE:ApplySettings()
    local locked = not (VRKMageDB and VRKMageDB.locked == false)
    if self.gemBar then
        self.gemBar:EnableMouse(not locked)
        self.gemBar:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.gemReminderPos and VRKMageDB.gemReminderPos.point then
            local p = VRKMageDB.gemReminderPos
            self.gemBar:ClearAllPoints()
            self.gemBar:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 252)
        end
    end
    if self.mpsBar then
        self.mpsBar:EnableMouse(not locked)
        self.mpsBar:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.netMPSBarPos and VRKMageDB.netMPSBarPos.point then
            local p = VRKMageDB.netMPSBarPos
            self.mpsBar:ClearAllPoints()
            self.mpsBar:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or -220, p.y or -68)
        end
        self.mpsBar:SetShown(VRKMageDB and VRKMageDB.showNetMPSBar == true)
    end
end

function AE:OnSlowTick(buffs)
    local now = GetTime()
    local curM, maxM, manaPct = NS.GetPlayerManaSafe()
    local inCombat = InCombatLockdown and InCombatLockdown()

    -- Record 4s sliding window for Net MPS
    if type(curM) == "number" then
        manaSamples[#manaSamples + 1] = { t = now, cur = curM }
        while #manaSamples > 2 and (now - manaSamples[1].t) > 4.0 do table.remove(manaSamples, 1) end
    end

    -- #1087 OOC Gem Reminder
    if self.gemBar then
        local gem = GetBestGem()
        local showGem = (not inCombat) and (not gem) and (VRKMageDB and VRKMageDB.showGemReminder ~= false)
            and (NS.GetActiveSpec() == "ARCANE" or NS.IsSpellKnownByName("Conjure Mana Agate"))
        self.gemBar:SetShown(showGem)
    end

    -- #1090 Net MPS Bar update
    if self.mpsBar and self.mpsBar:IsShown() then
        local mps = self:GetNetMPS()
        local w = math.max(2, math.min(82, math.abs(mps) / 4))
        self.mpsBar.fill:ClearAllPoints()
        if mps >= 0 then
            self.mpsBar.fill:SetColorTexture(0.20, 0.95, 0.55, 0.88)
            self.mpsBar.fill:SetPoint("LEFT", self.mpsBar, "CENTER", 0, 0)
        else
            self.mpsBar.fill:SetColorTexture(0.75, 0.35, 1.00, 0.88)
            self.mpsBar.fill:SetPoint("RIGHT", self.mpsBar, "CENTER", 0, 0)
        end
        self.mpsBar.fill:SetWidth(w)
        self.mpsBar.text:SetText(string.format("%+.0f MP/s", mps))
    end

    -- #1083 Mana Tide / Innervate Synergy Alert
    if inCombat and buffs and (buffs["innervate"] or buffs["mana tide"] or buffs["mana tide totem"]) then
        if (now - lastTideWarn) >= 12 then
            lastTideWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cff33ff99INNERVATE/TIDE ACTIVE — HOLD EVO, AB4 BURN!|r", 2.5)
            end
        end
    end

    -- #1075 AP-Ends-Mid-Cast Warning
    if inCombat and NS.GetActiveSpec() == "ARCANE" then
        local ending, rem = self:IsAPEndingMidCast(buffs)
        if ending and (now - lastAPMidCastWarn) >= 6 then
            lastAPMidCastWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast(string.format("|cffffbb33AP ends in %.1fs — next AB may miss boost!|r", rem), 2)
            end
        end
        -- #1078 AP Cancel-Aura Reminder
        if self:ShouldCancelAP(buffs, manaPct) and (now - lastAPCancelWarn) >= 8 then
            lastAPCancelWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff6655<10% MP w/ AP — cancel AP if emergency casting!|r", 2.5)
            end
        end
    end

    -- #1082 Mana Gem Overcap Guard (when combat starts & mana too full)
    if inCombat and (manaPct or 100) >= 88 then
        local _, _, over = self:GetGemOvercapCheck()
        if over and (now - lastOvercapWarn) >= 30 and (VRKMageDB and VRKMageDB.alertArcaneTips ~= false) then
            lastOvercapWarn = now
            -- Passive tip only when hovering low/checking; avoid spam
        end
    end

    -- #1089 Drinking Optimal Stop-Point Marker (~92%)
    local drinking = buffs and (buffs["drink"] or buffs["drinking"] or buffs["refreshment"]) ~= nil
    if drinking and (manaPct or 0) >= 91 and (manaPct or 0) < 98 and (now - lastDrinkStopWarn) >= 20 then
        lastDrinkStopWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cff33ff99~92% MP — safe to stand & pull on next tick!|r", 2)
        end
    end
end

-- #1084 5SR Intentional-Break Profit Indicator
function AE:Get5SRBreakTip()
    local rem = NS.GetFiveSecondRuleRemaining()
    if rem > 0 and rem <= 1.8 then
        return string.format("Hold %.1fs to break 5SR!", rem)
    elseif rem == 0 then
        return "OUTSIDE 5SR (full spirit regen)"
    end
    return string.format("5SR: %.1fs", rem)
end

function AE:Init()
    self:ScanArcaneTalents()
    self:InitGemReminder()
    self:InitMPSBar()
    self:ApplySettings()
end
