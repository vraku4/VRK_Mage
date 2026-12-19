local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- LevelingSuite.lua — VRK_Mage v6.5.0 (#701-#730 + Wave 2 #641-#649)
-- Trainer Spell Matrix, Next-2-Level Gold Estimator, Dungeon Quest Hints,
-- Travel ETA Comparator, Rested Exit Alert, Bag-Full Countdown,
-- Conjure Batch Calculator, Skull/Elite Warning, Mobs-to-Level,
-- Rolling 15m XP/hr Trend, Zone Debuff Log, Wand & Mount Readiness,
-- Level-Up Summary, Repair Pre-Dungeon Alert & Class Quest Guide
-- ============================================================
local LVL = {}
NS.LevelingSuite = LVL

local TRAINER_MATRIX = {
    { lvl = 1,  spell = "Frost Armor",            cost = 0,     req = true },
    { lvl = 1,  spell = "Arcane Intellect",       cost = 0,     req = true },
    { lvl = 4,  spell = "Conjure Water",          cost = 100,   req = true },
    { lvl = 6,  spell = "Conjure Food",           cost = 100,   req = true },
    { lvl = 10, spell = "Frost Nova",             cost = 400,   req = true },
    { lvl = 12, spell = "Slow Fall",              cost = 600,   req = false },
    { lvl = 14, spell = "Arcane Explosion",       cost = 1000,  req = true },
    { lvl = 16, spell = "Polymorph",              cost = 1200,  req = true },
    { lvl = 20, spell = "Blink",                  cost = 2000,  req = true },
    { lvl = 20, spell = "Evocation",              cost = 2000,  req = true },
    { lvl = 20, spell = "Blizzard",               cost = 2200,  req = true },
    { lvl = 22, spell = "Mana Shield",            cost = 2500,  req = false },
    { lvl = 24, spell = "Counterspell",           cost = 3500,  req = true },
    { lvl = 26, spell = "Cone of Cold",           cost = 4000,  req = true },
    { lvl = 28, spell = "Conjure Mana Agate",     cost = 4500,  req = true },
    { lvl = 30, spell = "Ice Armor",              cost = 7000,  req = true },
    { lvl = 30, spell = "Ice Block",              cost = 7000,  req = true },
    { lvl = 34, spell = "Mage Armor",             cost = 12000, req = true },
    { lvl = 38, spell = "Conjure Mana Jade",      cost = 15000, req = true },
    { lvl = 40, spell = "Portal: Stormwind",      cost = 20000, req = false },
    { lvl = 42, spell = "Remove Lesser Curse",    cost = 18000, req = true },
    { lvl = 48, spell = "Conjure Mana Citrine",   cost = 28000, req = true },
    { lvl = 56, spell = "Arcane Brilliance",      cost = 45000, req = true },
    { lvl = 58, spell = "Conjure Mana Ruby",      cost = 50000, req = true },
}

local ZONE_DUNGEONS = {
    ["westfall"] = "Deadmines (17-26)",
    ["duskwood"] = "Stockades (22-30) / Mor'Ladim (35+ Elite!)",
    ["wetlands"] = "Stockades / Scarlet Monastery soon",
    ["tirisfal glades"] = "Scarlet Monastery (28-44)",
    ["hillsbrad foothills"] = "Scarlet Monastery (28-44) / RFK",
    ["stranglethorn vale"] = "Zul'Farrak soon (42-48)",
    ["tanaris"] = "Zul'Farrak (42-48)",
    ["desolace"] = "Maraudon (46-55)",
    ["searing gorge"] = "Blackrock Depths (52-60)",
    ["burning steppes"] = "BRD / LBRS / UBRS (55-60)",
    ["eastern plaguelands"] = "Stratholme (58-60)",
    ["western plaguelands"] = "Scholomance (58-60)",
    ["dun morogh"] = "Gnomeregan (29-38)",
}

local CLASS_QUESTS = {
    { lvl = 10, note = "Lv10 Mage Class Quest (City Trainer)" },
    { lvl = 15, note = "Lv15 Mage Robe / Dust Quest" },
    { lvl = 26, note = "Lv26 Ur's Treatise / Library Quest" },
    { lvl = 30, note = "Lv30 Tabetha's Task / Mage Wand" },
    { lvl = 40, note = "Lv40 Celestial Orb / Portal Quest" },
    { lvl = 50, note = "Lv50 Arcane Shard (Sunken Temple)" },
    { lvl = 60, note = "Lv60 Polymorph / Endgame Prep" },
}

local HEARTH_SUGGESTIONS = {
    { max = 20, bind = "Westfall / Goldshire / Loch Modan" },
    { max = 32, bind = "Darkshire / Menethil / Southshore" },
    { max = 45, bind = "Booty Bay / Theramore / Southshore" },
    { max = 55, bind = "Gadgetzan / Everlook / Chillwind" },
    { max = 60, bind = "Ironforge / Stormwind / Light's Hope" },
}

local xpSamples = {}      -- { t, xp }
local killXPLog = {}      -- last 10 kill XP gains
local zoneDebuffs = {}    -- [zone] = { [debuff] = count }
local zoneGold = {}       -- [zone] = { startT, startG, gained }
local lastXP = nil
local lastBagFree = nil
local lootEvents = {}     -- { t, delta }
local wasResting = false
local skullWarnedGUID = nil

LVL.records = { fastestKill = 9999, bestStreak = 0, kills = 0, eliteRareKills = {} }

local function PlayerLevel()
    local ok, l = pcall(UnitLevel, "player")
    l = ok and NS.Readable(l) or nil
    return type(l) == "number" and l or 1
end

local function FormatGold(copper)
    copper = math.floor(math.max(0, copper or 0))
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    if g > 0 then return string.format("%dg %ds", g, s) end
    return string.format("%ds", s)
end

-- #701 Trainer Matrix + #702 Gold Estimator
function LVL:PrintTrainerPlan()
    local lvl = PlayerLevel()
    local missingReq, missingOpt, nextCost = {}, {}, 0
    for i = 1, #TRAINER_MATRIX do
        local e = TRAINER_MATRIX[i]
        if e.lvl <= lvl then
            if not NS.IsSpellKnownByName(e.spell) then
                if e.req then missingReq[#missingReq + 1] = string.format("%s (Lv%d)", e.spell, e.lvl)
                else missingOpt[#missingOpt + 1] = string.format("%s (Lv%d)", e.spell, e.lvl) end
                nextCost = nextCost + e.cost
            end
        elseif e.lvl <= lvl + 2 then
            nextCost = nextCost + e.cost
        end
    end
    NS.Print(string.format("|cff69ccf0=== Trainer Matrix (Lv%d) ===|r Est. cost (missing + next 2 lvls): |cffffd24d%s|r", lvl, FormatGold(nextCost)))
    NS.Print("  Missing Mandatory: " .. (#missingReq > 0 and table.concat(missingReq, ", ") or "|cff33ff99NONE|r"))
    if #missingOpt > 0 then
        NS.Print("  Optional Unlearned: " .. table.concat(missingOpt, ", "))
    end
    for i = 1, #HEARTH_SUGGESTIONS do
        if lvl <= HEARTH_SUGGESTIONS[i].max then
            NS.Print("  Suggested Hearth Bind: |cff33ff99" .. HEARTH_SUGGESTIONS[i].bind .. "|r")
            break
        end
    end
end

-- #704 Travel ETA Comparator
function LVL:PrintTravelETA()
    local hsReady = true
    local hsRem = 0
    local s, d = NS.GetItemCooldownSafe(6948)
    if d > 1.5 then
        hsRem = math.max(0, (s + d) - GetTime())
        hsReady = hsRem <= 0.1
    end
    local teleRunes = NS.GetItemCountSafe(17031)
    local bind = NS.Readable(GetBindLocation and GetBindLocation()) or "Unknown"
    NS.Print("|cff69ccf0=== Travel ETA Comparator ===|r")
    NS.Print(string.format("  Hearthstone (%s): %s", bind, hsReady and "|cff33ff99READY (~10s)|r" or string.format("|cffffaa33CD %.0fm|r", math.ceil(hsRem / 60))))
    NS.Print(string.format("  Teleport (10s cast): %s (%d Rune(s) of Teleportation)", teleRunes > 0 and "|cff33ff99READY|r" or "|cffff5555NO RUNES|r", teleRunes))
    NS.Print("  Flight Path: ~2-5m | Running: ~8-15m across zones")
end

-- #707 Conjured Batch Crafting Calculator
function LVL:PrintConjureBatch(waterStacks, foodStacks)
    waterStacks = math.max(1, tonumber(waterStacks) or 3)
    foodStacks = math.max(0, tonumber(foodStacks) or 2)
    local wPerCast = 4
    local lvl = PlayerLevel()
    if lvl >= 50 then wPerCast = 10 elseif lvl >= 30 then wPerCast = 6 end
    local wCasts = math.ceil((waterStacks * 20) / wPerCast)
    local fCasts = math.ceil((foodStacks * 20) / wPerCast)
    local sec = (wCasts + fCasts) * 3.0
    NS.Print(string.format("|cff55ccffConjure Batch:|r %d stack(s) Water + %d stack(s) Food = ~%d casts (~%.0fs total)",
        waterStacks, foodStacks, wCasts + fCasts, sec))
end

-- #703 / #728 Zone Dungeon & Class Quest Guide
function LVL:PrintZoneGuide()
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "Unknown"
    local lowZ = string.lower(zone)
    local lvl = PlayerLevel()
    NS.Print(string.format("|cff69ccf0=== Zone Guide: %s (Lv%d) ===|r", zone, lvl))
    NS.Print("  Nearby Dungeon/Threat: " .. (ZONE_DUNGEONS[lowZ] or "Open world / check LFGForever"))
    local cq = {}
    for i = 1, #CLASS_QUESTS do
        if math.abs(CLASS_QUESTS[i].lvl - lvl) <= 6 then cq[#cq + 1] = CLASS_QUESTS[i].note end
    end
    if #cq > 0 then NS.Print("  Class Quest Window: " .. table.concat(cq, " | ")) end
    local zd = zoneDebuffs[zone]
    if zd then
        local rows = {}
        for nm, c in pairs(zd) do rows[#rows + 1] = string.format("%s (%dx)", nm, c) end
        NS.Print("  Debuffs seen here: " .. table.concat(rows, ", "))
    end
    local zg = zoneGold[zone]
    if zg and (zg.gained or 0) > 0 then
        local hrs = math.max(0.05, (GetTime() - zg.startT) / 3600)
        NS.Print(string.format("  Zone Gold/hr: |cffffd24d%s/hr|r", FormatGold(zg.gained / hrs)))
    end
end

-- #710 Mobs-to-Level & #711 Rolling 15m XP/hr
function LVL:OnXPUpdate()
    local cur = NS.Readable(UnitXP and UnitXP("player"))
    local mx = NS.Readable(UnitXPMax and UnitXPMax("player"))
    if type(cur) ~= "number" or type(mx) ~= "number" or mx <= 0 then return end
    local now = GetTime()
    if lastXP ~= nil and cur > lastXP then
        local gain = cur - lastXP
        table.insert(killXPLog, 1, gain)
        if #killXPLog > 10 then table.remove(killXPLog, 11) end
        table.insert(xpSamples, { t = now, xp = gain })
        LVL.records.kills = LVL.records.kills + 1
    end
    lastXP = cur
    while #xpSamples > 0 and (now - xpSamples[1].t) > 900 do
        table.remove(xpSamples, 1)
    end
end

function LVL:GetMobsToLevel()
    if #killXPLog == 0 then return nil, 0 end
    local sum = 0
    for i = 1, #killXPLog do sum = sum + killXPLog[i] end
    local avg = sum / #killXPLog
    local cur = NS.Readable(UnitXP and UnitXP("player")) or 0
    local mx = NS.Readable(UnitXPMax and UnitXPMax("player")) or 0
    if type(cur) ~= "number" or type(mx) ~= "number" or avg <= 0 or mx <= cur then return nil, avg end
    return math.ceil((mx - cur) / avg), avg
end

function LVL:GetRolling15mXPPerHour()
    if #xpSamples == 0 then return 0 end
    local now = GetTime()
    local sum = 0
    for i = 1, #xpSamples do sum = sum + xpSamples[i].xp end
    local span = math.max(60, math.min(900, now - xpSamples[1].t))
    return (sum / span) * 3600
end

-- #706 Bag-Full ETA
function LVL:OnBagUpdate()
    if not (NS.QoL and NS.QoL.GetFreeBagSlots) then return end
    local free = NS.QoL:GetFreeBagSlots()
    local now = GetTime()
    if lastBagFree ~= nil and free < lastBagFree then
        table.insert(lootEvents, { t = now, d = lastBagFree - free })
    end
    lastBagFree = free
    while #lootEvents > 0 and (now - lootEvents[1].t) > 600 do
        table.remove(lootEvents, 1)
    end
end

function LVL:GetBagFullETAMins()
    if #lootEvents < 2 or not (NS.QoL and NS.QoL.GetFreeBagSlots) then return nil end
    local free = NS.QoL:GetFreeBagSlots()
    if free <= 0 then return 0 end
    local used = 0
    for i = 1, #lootEvents do used = used + lootEvents[i].d end
    local mins = math.max(1, (GetTime() - lootEvents[1].t) / 60)
    local rate = used / mins
    if rate <= 0.01 then return nil end
    return math.ceil(free / rate)
end

-- #717 Record zone debuffs seen on player (UNIT_AURA only, no CLEU)
function LVL:RecordPlayerDebuffs(debuffs)
    if not debuffs then return end
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "Unknown"
    for k, v in pairs(debuffs) do
        if type(v) == "table" and v.dispel then
            zoneDebuffs[zone] = zoneDebuffs[zone] or {}
            zoneDebuffs[zone][k] = (zoneDebuffs[zone][k] or 0) + 1
        end
    end
end

-- #715 Zone Gold/hr tracking
function LVL:OnMoneyChanged()
    local money = NS.Readable(GetMoney and GetMoney()) or 0
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "Unknown"
    local zg = zoneGold[zone]
    if not zg then
        zoneGold[zone] = { startT = GetTime(), lastM = money, gained = 0 }
        return
    end
    if money > (zg.lastM or money) then
        zg.gained = (zg.gained or 0) + (money - zg.lastM)
    end
    zg.lastM = money
end

-- #708 Skull / Dangerous Elite Target Alert
function LVL:CheckTargetDanger()
    if PlayerLevel() >= 60 then return end
    if not UnitExists("target") or not UnitCanAttack("player", "target") or UnitIsDead("target") then return end
    local guid = UnitGUID and NS.Readable(UnitGUID("target")) or nil
    if guid and guid == skullWarnedGUID then return end
    local okT, tLvl = pcall(UnitLevel, "target")
    tLvl = okT and NS.Readable(tLvl) or nil
    local pLvl = PlayerLevel()
    if type(tLvl) == "number" and (tLvl == -1 or (tLvl - pLvl) >= 4) then
        skullWarnedGUID = guid
        local nm = NS.Readable(UnitName("target")) or "Enemy"
        local cls = UnitClassification and NS.Readable(UnitClassification("target")) or ""
        local tag = (tLvl == -1) and "SKULL" or ("Lv" .. tLvl)
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast(string.format("|cffff3333DANGER: %s (%s%s)!|r", nm, tag, (cls == "elite" or cls == "rareelite") and " ELITE" or ""), 4)
        end
    end
end

-- #705 Rested Inn Edge Exit Alert & #712 Mount Progress
function LVL:OnSlowTick()
    if PlayerLevel() >= 60 and VRKMageDB and VRKMageDB.hideLevelingAt60 ~= false then return end
    local rest = (IsResting and IsResting()) and true or false
    if wasResting and not rest then
        local rxp = NS.Readable(GetXPExhaustion and GetXPExhaustion()) or 0
        local mx = NS.Readable(UnitXPMax and UnitXPMax("player")) or 1
        if type(rxp) == "number" and type(mx) == "number" and mx > 0 and rxp >= mx * 1.45 then
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cff33aaffLeaving town with ~150% Rested XP cap!|r", 4)
            end
        end
    end
    wasResting = rest
end

-- #724 Level-Up Summary Snapshot
function LVL:OnLevelUp(newLvl)
    newLvl = tonumber(NS.Readable(newLvl)) or PlayerLevel()
    NS.Print(string.format("|cff33ff99=== LEVEL %d REACHED! ===|r Check |cff69ccf0/vrkmage level|r for newly unlocked trainer spells!", newLvl))
    if NS.GearAndEcoSuite and NS.GearAndEcoSuite.SnapshotGearScoreForLevel then
        NS.GearAndEcoSuite:SnapshotGearScoreForLevel(newLvl)
    end
    if newLvl == 40 then NS.Print("|cffffd24dMilestone:|r Mount Riding unlocked! (Check gold for Riding + Mount)") end
    if newLvl == 60 then NS.Print("|cffffd24dMilestone:|r Max Level! Endgame Raids & Pre-BiS unlocked.") end
end

function LVL:PrintLevelStatus()
    local lvl = PlayerLevel()
    local mobsLeft, avgXP = self:GetMobsToLevel()
    local xph15 = self:GetRolling15mXPPerHour()
    local bagETA = self:GetBagFullETAMins()
    local curG = NS.Readable(GetMoney and GetMoney()) or 0
    NS.Print(string.format("|cff69ccf0=== Leveling Status (Lv%d) ===|r 15m XP/h: |cff33ff99%.1fk|r | Kills: %d", lvl, xph15 / 1000, LVL.records.kills))
    if mobsLeft then
        NS.Print(string.format("  Mobs to Lv%d: ~%d (avg %.0f XP/kill)", lvl + 1, mobsLeft, avgXP))
    end
    if bagETA then
        NS.Print(string.format("  Bag Full ETA: ~%d min", bagETA))
    end
    if lvl < 40 then
        NS.Print(string.format("  Lv40 Mount Goal: %s / 100g (%d%%)", FormatGold(curG), math.min(100, math.floor(curG / 10000))))
    elseif lvl < 60 then
        NS.Print(string.format("  Lv60 Epic Mount Goal: %s / 1000g (%d%%)", FormatGold(curG), math.min(100, math.floor(curG / 100000))))
    end
    self:PrintTrainerPlan()
    self:PrintZoneGuide()
end

function LVL:Init()
    lastXP = NS.Readable(UnitXP and UnitXP("player"))
    lastBagFree = (NS.QoL and NS.QoL.GetFreeBagSlots) and NS.QoL:GetFreeBagSlots() or nil
    wasResting = (IsResting and IsResting()) and true or false
end
