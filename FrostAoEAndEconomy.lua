local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- FrostAoEAndEconomy.lua — VRK_Mage v7.0.0 (#1191–#1210)
-- #1191 Blizzard 8-Wave Channel Counter Bar (VRKMageBlizzBar)
-- #1192 AoE Farming Pull Phase Advisor
-- #1193 R1 Frostbolt / R1 Blizzard Kite-Saver Tip
-- #1194 Ice Barrier Refresh & Pre-Pull Reminder
-- #1195 Frost Ward Boss-Mechanic Helper
-- #1196 Ice Block / Hypothermia Guard
-- #1197 Cold Snap Optimal-Value Score (resets count)
-- #1198 Ice Armor vs Mage Armor Advisor
-- #1199 Frost Talent Scanner & Multiplier Summary
-- #1200 Frost Channeling Mana-Savings Calc
-- #1201 Permafrost Slow Duration Calculator
-- #1202 Arctic Reach True Range Calculator (30/33/36y)
-- #1203 Effective Frost Crit & Shatter Crit %
-- #1204 Frost Mana-Burn & Seconds-to-OOM Predictor
-- #1205 Frost-Immune Boss/Mob Matrix
-- #1206 Frost Consumable Stock Check
-- #1207 Curse of Elements + Winter's Chill Synergy Check
-- #1208 PI / Bloodlust / Heroism MEGA-VEINS Detector
-- #1209 Best AoE Farm Pack & Total Blizzard Waves Logger
-- #1210 Live Frost DPM-vs-Burst Bias Helper
-- ============================================================
local FAE = {}
NS.FrostAoEAndEconomy = FAE

local cachedTalents = {}
local blizzActive = false
local blizzStartT = 0
local blizzEndT = 0
local totalBlizzWaves = 0
local bestBlizzPack = 0
local lastWardWarn = 0
local lastMegaWarn = 0
local lastBarrierWarn = 0
local lastHypoWarn = 0

local FROST_TALENTS = {
    "Improved Frostbolt", "Elemental Precision", "Ice Shards",
    "Frostbite", "Permafrost", "Piercing Ice", "Cold Snap",
    "Arctic Reach", "Frost Channeling", "Shatter", "Ice Block",
    "Winter's Chill", "Ice Barrier", "Icy Veins",
}

local FROST_WARD_BOSSES = {
    ["sapphiron"] = "Frost Breath / Aura",
    ["azuregos"] = "Frost Breath",
    ["kel'thuzad"] = "Frostbolt Volley",
    ["hydrospawn"] = "Water/Frost bolts",
    ["shade of eranikus"] = "Frost/Acid spikes",
}

local FROST_IMMUNE_MOBS = {
    "sapphiron", "azuregos", "hydrospawn", "frost elemental",
    "water elemental", "ice elemental", "ahune",
}

local FROST_CONSUMABLES = {
    { id = 13456, name = "Greater Frost Protection Potion" },
    { id = 17708, name = "Elixir of Frost Power" },
    { id = 13454, name = "Greater Arcane Elixir" },
    { id = 13512, name = "Flask of Supreme Power" },
}

local function GetBias()
    local v = VRKMageDB and tonumber(VRKMageDB.frostBurstBias) or 50
    return math.max(0, math.min(100, v))
end

-- #1199 Frost Talent Scanner
function FAE:ScanFrostTalents()
    wipe(cachedTalents)
    for i = 1, #FROST_TALENTS do
        cachedTalents[FROST_TALENTS[i]] = NS.GetTalentRankByName(FROST_TALENTS[i]) or 0
    end
    return cachedTalents
end

function FAE:GetTalentSummary()
    if next(cachedTalents) == nil then self:ScanFrostTalents() end
    local parts = {}
    for _, nm in ipairs(FROST_TALENTS) do
        local r = cachedTalents[nm] or 0
        if r > 0 then parts[#parts + 1] = string.format("%s(%d)", nm, r) end
    end
    return #parts > 0 and table.concat(parts, ", ") or "(none scanned)"
end

-- #1200 Frost Channeling Mana-Savings Calc
function FAE:GetFrostChannelingSavingsPct()
    local fc = cachedTalents["Frost Channeling"] or NS.GetTalentRankByName("Frost Channeling") or 0
    return fc * 5 -- 5% per rank
end

-- #1201 Permafrost Slow Duration
function FAE:GetPermafrostSlowSec()
    local pf = cachedTalents["Permafrost"] or NS.GetTalentRankByName("Permafrost") or 0
    return 9 + pf
end

-- #1202 Arctic Reach True Range (Frostbolt & Nova radius)
function FAE:GetFrostRanges()
    local ar = cachedTalents["Arctic Reach"] or NS.GetTalentRankByName("Arctic Reach") or 0
    return 30 + (ar * 3), 10 + ar
end

-- #1203 Effective Frost Crit & Shatter Crit %
function FAE:GetEffectiveFrostCrit()
    local base = 5.0
    if GetSpellCritChance then
        local ok, c = pcall(GetSpellCritChance, 5) -- Frost = 5
        c = ok and NS.Readable(c) or nil
        if type(c) == "number" and c > 0 then base = c end
    end
    local sh = (cachedTalents["Shatter"] or NS.GetTalentRankByName("Shatter") or 0) * 10
    return base, base + sh
end

-- #1197 Cold Snap Optimal-Value Score
function FAE:GetColdSnapScore()
    local spells = { "Ice Barrier", "Ice Block", "Icy Veins", "Frost Nova", "Cone of Cold", "Frost Ward" }
    local onCD = 0
    for i = 1, #spells do
        if NS.IsSpellKnownByName(spells[i]) then
            local rdy, rem = NS.IsSpellReady(spells[i])
            if not rdy and rem > 2 then onCD = onCD + 1 end
        end
    end
    local label = onCD >= 3 and "HIGH VALUE" or (onCD == 2 and "GOOD" or (onCD == 1 and "LOW" or "NOTHING ON CD"))
    return onCD, label
end

-- #1198 Ice Armor vs Mage Armor Advisor
function FAE:GetArmorAdvice(isRaid, isMagicHeavy)
    if isMagicHeavy and NS.IsSpellKnownByName("Mage Armor") then return "Mage Armor", "Magic resist + regen" end
    if isRaid and NS.IsSpellKnownByName("Mage Armor") then return "Mage Armor", "Sustained raid mana regen" end
    if NS.IsSpellKnownByName("Ice Armor") then return "Ice Armor", "AoE farm / solo chill + armor" end
    return "Frost Armor", "Leveling armor"
end

-- #1192 AoE Farming Pull Phase Advisor
function FAE:GetAoEPullPhase(targetDebuffs)
    local frozen = targetDebuffs and (targetDebuffs["frost nova"] or targetDebuffs["frostbite"] or targetDebuffs["freeze"])
    if blizzActive then return "BLIZZARD (watch pushback -> CoC)" end
    if frozen then return "BLINK AWAY -> BLIZZARD!" end
    if NS.IsSpellReady("Frost Nova") then return "GATHER -> FROST NOVA!" end
    return "KITE (R1 Blizzard / Cone of Cold)"
end

-- #1193 R1 Kite-Saver Tip
function FAE:GetRankTip(manaPct)
    if (manaPct or 100) < 25 or GetBias() <= 30 then
        return "Use R1 Frostbolt / R1 Blizzard for cheap slow!"
    end
    return "Max rank Frostbolt / Blizzard"
end

-- #1204 Seconds-to-OOM Predictor
function FAE:GetSecondsToOOM()
    local curM = NS.GetPlayerManaSafe()
    local cost = NS.GetSpellManaCost("Frostbolt") or 260
    local imp = cachedTalents["Improved Frostbolt"] or 0
    local ct = math.max(1.5, 3.0 - (imp * 0.1))
    local mps = cost / ct
    if not curM or mps <= 1 then return nil end
    return curM / mps
end

-- #1205 Frost-Immune Boss / Mob check
function FAE:IsTargetFrostImmune()
    if not UnitExists("target") then return false end
    local nm = NS.Readable(UnitName("target"))
    if type(nm) ~= "string" then return false end
    local low = string.lower(nm)
    for i = 1, #FROST_IMMUNE_MOBS do
        if string.find(low, FROST_IMMUNE_MOBS[i], 1, true) then return true, nm end
    end
    return false
end

-- #1206 Consumable Stock Check
function FAE:GetFrostConsumableCounts()
    local rows = {}
    for i = 1, #FROST_CONSUMABLES do
        local c = FROST_CONSUMABLES[i]
        local cnt = NS.GetItemCountSafe(c.id)
        if cnt > 0 then rows[#rows + 1] = string.format("%s:%d", c.name, cnt) end
    end
    return rows
end

-- #1207 CoE + Winter's Chill Synergy Check
function FAE:HasCoESynergy(targetDebuffs)
    if type(targetDebuffs) ~= "table" then return false, false end
    return targetDebuffs["curse of the elements"] ~= nil, targetDebuffs["winter's chill"] ~= nil
end

-- #1209 Best AoE Pack / Waves getters
function FAE:GetFarmStats()
    return totalBlizzWaves, bestBlizzPack
end

-- #1191 Blizzard 8-Wave Channel Counter Bar
function FAE:InitBlizzBar()
    if self.blizzBar then return end
    local sb = CreateFrame("StatusBar", "VRKMageBlizzBar", UIParent, "BackdropTemplate")
    sb:SetSize(176, 12)
    sb:SetPoint("CENTER", UIParent, "CENTER", 220, 0)
    sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    sb:SetStatusBarColor(0.28, 0.78, 1.0, 0.95)
    sb:SetMinMaxValues(0, 1)
    sb:SetValue(0)
    sb:SetMovable(true); sb:EnableMouse(false); sb:SetClampedToScreen(true)
    sb:RegisterForDrag("LeftButton")
    sb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 5, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    sb:SetBackdropColor(0.02, 0.05, 0.12, 0.85)
    sb:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    sb:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "blizzBarPos") end end)
    local t = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); t:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE"); sb.text = t
    sb:Hide()
    self.blizzBar = sb
end

function FAE:ApplySettings()
    if self.blizzBar then
        local locked = not (VRKMageDB and VRKMageDB.locked == false)
        self.blizzBar:EnableMouse(not locked)
        self.blizzBar:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.blizzBarPos and VRKMageDB.blizzBarPos.point then
            local p = VRKMageDB.blizzBarPos
            self.blizzBar:ClearAllPoints()
            self.blizzBar:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 220, p.y or 0)
        end
    end
end

function FAE:OnChannelStart(spellName, startMS, endMS)
    if type(spellName) ~= "string" then return end
    if string.find(string.lower(spellName), "blizzard", 1, true) then
        blizzActive = true
        blizzStartT = (type(startMS) == "number") and (startMS / 1000) or GetTime()
        blizzEndT = (type(endMS) == "number") and (endMS / 1000) or (blizzStartT + 8.0)
        totalBlizzWaves = totalBlizzWaves + 1
        local plates = (NS.CombatIntelPlus and NS.CombatIntelPlus.CountHostilePlates and NS.CombatIntelPlus:CountHostilePlates()) or 1
        if plates > bestBlizzPack then bestBlizzPack = plates end
        if self.blizzBar then self.blizzBar:Show() end
    end
end

function FAE:OnChannelStop()
    if blizzActive then
        blizzActive = false
        if self.blizzBar then self.blizzBar:Hide() end
    end
end

function FAE:OnSlowTick(buffs, debuffs)
    local now = GetTime()
    local inCombat = InCombatLockdown and InCombatLockdown()

    -- #1191 Update Blizzard wave bar
    if blizzActive and self.blizzBar and self.blizzBar:IsShown() and blizzEndT > blizzStartT then
        local prog = math.max(0, math.min(1, (now - blizzStartT) / (blizzEndT - blizzStartT)))
        local wave = math.min(8, math.floor(prog * 8) + 1)
        self.blizzBar:SetValue(prog)
        self.blizzBar.text:SetText(string.format("Blizzard Wave %d/8", wave))
    end

    if NS.GetActiveSpec() ~= "FROST" then return end

    -- #1194 Ice Barrier Pre-Pull / Missing Alert
    if not inCombat and NS.IsSpellKnownByName("Ice Barrier") and not (buffs and buffs["ice barrier"]) then
        if (now - lastBarrierWarn) >= 45 and (VRKMageDB and VRKMageDB.alertFrostTips ~= false) then
            lastBarrierWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cff44ddffIce Barrier missing — refresh before pulling!|r", 2)
            end
        end
    end

    -- #1195 Frost Ward Boss Helper
    if inCombat and UnitExists("target") and NS.IsSpellKnownByName("Frost Ward") and NS.IsSpellReady("Frost Ward") and (now - lastWardWarn) >= 25 then
        local tName = string.lower(NS.Readable(UnitName("target")) or "")
        if FROST_WARD_BOSSES[tName] then
            lastWardWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cff44eeffFROST WARD READY (" .. FROST_WARD_BOSSES[tName] .. ")!|r", 2.5)
            end
        end
    end

    -- #1196 Hypothermia guard
    if debuffs and debuffs["hypothermia"] and (now - lastHypoWarn) >= 15 then
        lastHypoWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cff88ccffHYPOTHERMIA active — Ice Block unavailable!|r", 2)
        end
    end

    -- #1208 MEGA-VEINS Alert
    if inCombat and buffs and buffs["icy veins"] and (buffs["bloodlust"] or buffs["heroism"] or buffs["power infusion"]) then
        if (now - lastMegaWarn) >= 15 then
            lastMegaWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cff33ffffMEGA-VEINS (Lust/PI active)!|r", 2.5)
            end
        end
    end
end

function FAE:Init()
    self:ScanFrostTalents()
    self:InitBlizzBar()
    self:ApplySettings()
end
