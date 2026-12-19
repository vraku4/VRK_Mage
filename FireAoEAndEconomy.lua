local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- FireAoEAndEconomy.lua — VRK_Mage v6.9.0 (#1131–#1150)
-- #1131 Flamestrike 8s Ground DoT Bar (VRKMageFlamestrikeBar)
-- #1132 Blast Wave 10y & Multi-Mob Readiness Alert
-- #1133 Dragon's Breath Cone Control Helper (WoW Forever)
-- #1134 Impact Stun Proc Detector
-- #1135 Fire Ward Absorb & Boss-Mechanic Helper
-- #1136 Molten Armor vs Mage Armor Advisor
-- #1137 Fire Mana-Burn & Seconds-to-OOM Predictor
-- #1138 Scorch Mana-Save Reminder (<25% MP)
-- #1139 R1 Flamestrike / R1 AE Mana-Saver Tip
-- #1140 Fire Resistance / Immunity Boss & Mob Matrix
-- #1141 Curse of Elements + Scorch Synergy Check
-- #1142 Fire Talent Scanner & Multiplier Summary
-- #1143 Master of Elements Mana-Return Estimator
-- #1144 Effective Fire Crit % (Critical Mass + Molten)
-- #1145 Flame Throwing True Range Calculator (35/38/41y)
-- #1146 Fire Mana Recovery Sequencer (Combust vs Normal)
-- #1147 Blazing Speed Escape Sprint Detector
-- #1148 PI / Bloodlust / Heroism MEGA-COMBUSTION Alert
-- #1149 GFPP & Firepower Consumable Inventory Check
-- #1150 Fire DPM-vs-Burst Trade-Off Helper
-- ============================================================
local FE = {}
NS.FireAoEAndEconomy = FE

local cachedTalents = {}
local flameEndAt = 0
local lastWardWarn = 0
local lastMegaWarn = 0
local lastImpactGUID = nil
local lastBlazeWarn = 0
local lastBWAlert = 0
local lastSaveTip = 0
local bestAoEPack = 0

local FIRE_TALENTS = {
    "Improved Fireball", "Impact", "Ignite", "Flame Throwing",
    "Improved Fire Blast", "Incinerate", "Improved Flamestrike",
    "Pyroblast", "Burning Soul", "Improved Scorch",
    "Master of Elements", "Critical Mass", "Blast Wave",
    "Fire Power", "Combustion", "Pyromaniac",
}

local FIRE_WARD_BOSSES = {
    ["baron geddon"] = "Inferno / Living Bomb",
    ["ragnaros"] = "Wrath / Lava",
    ["firemaw"] = "Flame Buffet",
    ["ebonroc"] = "Shadowflame",
    ["flamegor"] = "Flame Buffet",
    ["nefarian"] = "Shadowflame",
    ["vaelastrasz the corrupt"] = "Flame Breath",
    ["pyromancer loregrain"] = "Fire spells",
}

local FIRE_IMMUNE_MOBS = {
    "ragnaros", "baron geddon", "garr", "firelord", "lava spawn",
    "fire elemental", "flame elemental", "molten giant", "fireguard",
    "blazing elemental", "flamewaker", "vaelastrasz",
}

-- #1149 Key Fire consumables
local FIRE_CONSUMABLES = {
    { id = 13457, name = "Greater Fire Protection Potion" },
    { id = 21546, name = "Elixir of Greater Firepower" },
    { id = 6373,  name = "Elixir of Firepower" },
    { id = 13454, name = "Greater Arcane Elixir" },
    { id = 13512, name = "Flask of Supreme Power" },
}

local function GetBias()
    local v = VRKMageDB and tonumber(VRKMageDB.fireBurstBias) or 50
    return math.max(0, math.min(100, v))
end

-- #1142 Fire Talent Scanner
function FE:ScanFireTalents()
    wipe(cachedTalents)
    for i = 1, #FIRE_TALENTS do
        cachedTalents[FIRE_TALENTS[i]] = NS.GetTalentRankByName(FIRE_TALENTS[i]) or 0
    end
    return cachedTalents
end

function FE:GetTalentSummary()
    if next(cachedTalents) == nil then self:ScanFireTalents() end
    local parts = {}
    for _, nm in ipairs(FIRE_TALENTS) do
        local r = cachedTalents[nm] or 0
        if r > 0 then parts[#parts + 1] = string.format("%s(%d)", nm, r) end
    end
    return #parts > 0 and table.concat(parts, ", ") or "(none scanned)"
end

-- #1143 Master of Elements Mana-Return Estimator
function FE:GetMoERefundPerCrit(spellName)
    local rank = cachedTalents["Master of Elements"] or NS.GetTalentRankByName("Master of Elements") or 0
    local cost = NS.GetSpellManaCost(spellName or "Fireball") or 300
    local pct = rank * 0.10
    return math.floor(cost * pct + 0.5), pct * 100
end

-- #1144 Effective Fire Crit %
function FE:GetEffectiveFireCrit(buffs)
    local base = 5.0
    if GetSpellCritChance then
        local ok, c = pcall(GetSpellCritChance, 3) -- Fire school = 3
        c = ok and NS.Readable(c) or nil
        if type(c) == "number" and c > 0 then base = c end
    end
    local cm = (cachedTalents["Critical Mass"] or 0) * 2
    local pyro = (cachedTalents["Pyromaniac"] or 0) * 1
    local bonus = 0
    if buffs and buffs["molten armor"] then bonus = bonus + 3 end
    if buffs and buffs["combustion"] then bonus = bonus + 10 end
    return base, base + cm + pyro + bonus
end

-- #1145 Flame Throwing True Range
function FE:GetFireRangeYards()
    local ft = cachedTalents["Flame Throwing"] or NS.GetTalentRankByName("Flame Throwing") or 0
    return 35 + (ft * 3)
end

-- #1136 Molten Armor vs Mage Armor Advisor
function FE:GetArmorAdvice(fightDurEst, magicHeavy)
    local hasMolten = NS.IsSpellKnownByName("Molten Armor")
    local hasMage = NS.IsSpellKnownByName("Mage Armor")
    if magicHeavy and hasMage then return "Mage Armor", "Magic resist + mana regen" end
    if (fightDurEst or 60) >= 75 and hasMage then return "Mage Armor", "Long fight mana sustain" end
    if hasMolten then return "Molten Armor", "+Crit for Ignite/Hot Streak!" end
    if hasMage then return "Mage Armor", "Casting regen fallback" end
    return "Ice/Frost Armor", "Leveling default"
end

-- #1137 Fire Mana-Burn & Seconds-to-OOM Predictor
function FE:GetSecondsToOOM()
    local curM = NS.GetPlayerManaSafe()
    local cost = NS.GetSpellManaCost("Fireball") or 300
    local impFB = cachedTalents["Improved Fireball"] or 0
    local ct = math.max(1.5, 3.5 - (impFB * 0.1))
    local mps = cost / ct
    if not curM or mps <= 1 then return nil end
    return curM / mps
end

-- #1140 Fire-Immune Boss / Mob check
function FE:IsTargetFireImmune()
    if not UnitExists("target") then return false end
    local nm = NS.Readable(UnitName("target"))
    if type(nm) ~= "string" then return false end
    local low = string.lower(nm)
    for i = 1, #FIRE_IMMUNE_MOBS do
        if string.find(low, FIRE_IMMUNE_MOBS[i], 1, true) then return true, nm end
    end
    return false
end

-- #1141 Curse of Elements + Scorch Synergy Check
function FE:HasCoESynergy(targetDebuffs)
    if type(targetDebuffs) ~= "table" then return false, false end
    local coe = targetDebuffs["curse of the elements"] ~= nil
    local sc = (targetDebuffs["fire vulnerability"] or targetDebuffs["improved scorch"]) ~= nil
    return coe, sc
end

-- #1146 Recovery Sequencer
function FE:GetRecoverySequence(buffs)
    local parts = {}
    if buffs and buffs["combustion"] then parts[#parts + 1] = "KEEP CASTING (Gem if <15%)" end
    parts[#parts + 1] = "ManaPot -> ManaGem -> Evocation"
    if GetBias() <= 35 then parts[#parts + 1] = "or Scorch save" end
    return table.concat(parts, " | ")
end

-- #1149 Consumables Stock Check
function FE:GetFireConsumableCounts()
    local rows = {}
    for i = 1, #FIRE_CONSUMABLES do
        local c = FIRE_CONSUMABLES[i]
        local cnt = NS.GetItemCountSafe(c.id)
        if cnt > 0 then rows[#rows + 1] = string.format("%s:%d", c.name, cnt) end
    end
    return rows
end

-- #1139 R1 Flamestrike / R1 AE tip
function FE:GetAoERankTip(manaPct)
    if (manaPct or 100) < 25 then return "Use R1 Flamestrike / R1 AE to conserve mana!" end
    return "Full rank Flamestrike -> Blast Wave weave"
end

-- #1131 Flamestrike 8s Ground DoT Bar
function FE:InitFlamestrikeBar()
    if self.fsBar then return end
    local sb = CreateFrame("StatusBar", "VRKMageFlamestrikeBar", UIParent, "BackdropTemplate")
    sb:SetSize(176, 12)
    sb:SetPoint("CENTER", UIParent, "CENTER", 0, 34)
    sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    sb:SetStatusBarColor(1.0, 0.42, 0.10, 0.95)
    sb:SetMinMaxValues(0, 8)
    sb:SetValue(0)
    sb:SetMovable(true); sb:EnableMouse(false); sb:SetClampedToScreen(true)
    sb:RegisterForDrag("LeftButton")
    sb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 5, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    sb:SetBackdropColor(0.10, 0.03, 0.01, 0.85)
    sb:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    sb:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "flamestrikeBarPos") end end)
    local t = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); t:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE"); sb.text = t
    sb:Hide()
    self.fsBar = sb
end

function FE:ApplySettings()
    if self.fsBar then
        local locked = not (VRKMageDB and VRKMageDB.locked == false)
        self.fsBar:EnableMouse(not locked)
        self.fsBar:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.flamestrikeBarPos and VRKMageDB.flamestrikeBarPos.point then
            local p = VRKMageDB.flamestrikeBarPos
            self.fsBar:ClearAllPoints()
            self.fsBar:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 34)
        end
    end
end

function FE:OnSpellCast(lowName)
    if string.find(lowName, "flamestrike", 1, true) then
        flameEndAt = GetTime() + 8.0
        if self.fsBar then self.fsBar:Show() end
        local plates = (NS.CombatIntelPlus and NS.CombatIntelPlus.CountHostilePlates and NS.CombatIntelPlus:CountHostilePlates()) or 1
        if plates > bestAoEPack then bestAoEPack = plates end
    end
end

function FE:GetBestAoEPack()
    return bestAoEPack
end

function FE:OnSlowTick(buffs, targetDebuffs)
    local now = GetTime()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local _, _, manaPct = NS.GetPlayerManaSafe()

    -- #1131 Update Flamestrike bar
    if self.fsBar then
        local rem = flameEndAt - now
        if rem > 0 then
            self.fsBar:SetValue(rem)
            local bwReady = NS.IsSpellKnownByName("Blast Wave") and NS.IsSpellReady("Blast Wave")
            self.fsBar.text:SetText(string.format("Flamestrike %.1fs%s", rem, bwReady and " | BW RDY!" or ""))
            self.fsBar:Show()
        else
            self.fsBar:Hide()
        end
    end

    if NS.GetActiveSpec() ~= "FIRE" then return end

    -- #1132 Blast Wave 10y & #1133 Dragon's Breath readiness
    if inCombat and UnitExists("target") and UnitCanAttack("player", "target") and (now - lastBWAlert) >= 12 then
        local close = CheckInteractDistance and NS.Readable(CheckInteractDistance("target", 3)) == true
        local plates = (NS.CombatIntelPlus and NS.CombatIntelPlus.CountHostilePlates and NS.CombatIntelPlus:CountHostilePlates()) or 0
        if close and plates >= 3 and NS.IsSpellKnownByName("Blast Wave") and NS.IsSpellReady("Blast Wave") then
            lastBWAlert = now
            if NS.Alerts and NS.Alerts.ShowToast then
                local dbTip = (NS.IsSpellKnownByName("Dragon's Breath") and NS.IsSpellReady("Dragon's Breath")) and " / DB!" or ""
                NS.Alerts:ShowToast("|cffff7722BLAST WAVE" .. dbTip .. " (" .. plates .. " mobs close)!|r", 2)
            end
        end
    end

    -- #1134 Impact Stun Detector
    if targetDebuffs and targetDebuffs["impact"] and UnitExists("target") then
        local guid = UnitGUID and NS.Readable(UnitGUID("target")) or nil
        if guid and guid ~= lastImpactGUID then
            lastImpactGUID = guid
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff9933IMPACT STUN — free nuke / reposition!|r", 1.8)
            end
        end
    end

    -- #1135 Fire Ward Boss Helper
    if inCombat and UnitExists("target") and NS.IsSpellKnownByName("Fire Ward") and NS.IsSpellReady("Fire Ward") and (now - lastWardWarn) >= 25 then
        local tName = string.lower(NS.Readable(UnitName("target")) or "")
        if FIRE_WARD_BOSSES[tName] then
            lastWardWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff5522FIRE WARD READY (" .. FIRE_WARD_BOSSES[tName] .. ")!|r", 2.5)
            end
        end
    end

    -- #1138 Scorch Mana-Save Reminder
    if inCombat and (manaPct or 100) < 25 and (now - lastSaveTip) >= 20 and (VRKMageDB and VRKMageDB.alertFireTips ~= false) then
        lastSaveTip = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffffcc33<25% MP — weave Scorch to conserve mana!|r", 2)
        end
    end

    -- #1147 Blazing Speed Alert
    if buffs and buffs["blazing speed"] and (now - lastBlazeWarn) >= 10 then
        lastBlazeWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffffaa33BLAZING SPEED active — kite / reposition!|r", 2)
        end
    end

    -- #1148 MEGA-COMBUSTION Alert
    if inCombat and buffs and buffs["combustion"] and (buffs["bloodlust"] or buffs["heroism"] or buffs["power infusion"]) then
        if (now - lastMegaWarn) >= 15 then
            lastMegaWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff4422MEGA-COMBUSTION (Lust/PI active)!|r", 2.5)
            end
        end
    end
end

function FE:Init()
    self:ScanFireTalents()
    self:InitFlamestrikeBar()
    self:ApplySettings()
end
