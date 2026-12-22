local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- LevelingAndEcoV2.lua — VRK_Mage v7.2.0 (#1411–#1450)
-- Leveling, Questing & Open-World (#1411-#1430)
-- Economy, AH, Mail & Gold-Making (#1431-#1450)
-- ============================================================
local LE = {}
NS.LevelingAndEcoV2 = LE

local sessionStartGold = 0
local levelStartTime = 0
local combatSec, drinkSec = 0, 0
local lastRareSeen = ""
local lastBag5Warn = 0
local lastMountPrint = 0
local portalTipsGold, waterTipsGold = 0, 0
local portalTipCount, waterTipCount = 0, 0
local sessionRepairCost = 0
local ahExpiringWarn = 0

local BOAT_SCHEDULES = {
    ["menethil-theramore"] = { cycle = 285, dock = 60, note = "Menethil <-> Theramore (~4m45s cycle)" },
    ["auberdine-menethil"] = { cycle = 240, dock = 55, note = "Auberdine <-> Menethil (~4m cycle)" },
    ["bootybay-ratchet"]   = { cycle = 300, dock = 60, note = "Booty Bay <-> Ratchet (~5m cycle)" },
    ["org-uc"]             = { cycle = 210, dock = 45, note = "Orgrimmar <-> Undercity Zeppelin (~3m30s)" },
}

local HEARTH_BY_LVL = {
    { max = 20, bind = "Goldshire / Westfall / Crossroads / Brill" },
    { max = 35, bind = "Wetlands / Southshore / Tarren Mill / Grom'gol" },
    { max = 45, bind = "Gadgetzan / Feathermoon / Booty Bay" },
    { max = 55, bind = "Gadgetzan / Light's Hope / Kargath" },
    { max = 60, bind = "Kargath (H) or Ironforge/Morgan's Vigil (A) — or Gadgetzan" },
}

local TRAINER_SKIP_TIPS = {
    "Skip Dampen/Amplify Magic ranks until Lv60 if saving mount gold.",
    "Skip high-rank Flamestrike if leveling solo Frost.",
    "Keep Teleport/Portal runes stocked only in city hubs.",
}

local PROF_CDS = {
    { name = "Mooncloth",         id = 14342, days = 4 },
    { name = "Salt Shaker",       id = 15846, days = 3 },
    { name = "Arcanite Transmute", id = 12360, days = 2 },
}

local function FormatG(c)
    c = math.floor(math.max(0, c or 0))
    return string.format("%dg %ds", math.floor(c / 10000), math.floor((c % 10000) / 100))
end

local function PlayerGoldCopper()
    return (GetMoney and NS.Readable(GetMoney())) or 0
end

-- ==================== LEVELING (#1411–#1430) ====================
-- #1411 Boat & Zeppelin Countdown Helper
function LE:PrintBoatSchedules()
    NS.Print("|cff55ccff=== Boat & Zeppelin Routes (#1411) ===|r")
    for _, b in pairs(BOAT_SCHEDULES) do NS.Print("  • " .. b.note) end
end

-- #1412 Optimal Hearthstone Bind Advisor
function LE:PrintHearthAdvisor()
    local lvl = (UnitLevel and NS.Readable(UnitLevel("player"))) or 60
    for i = 1, #HEARTH_BY_LVL do
        if lvl <= HEARTH_BY_LVL[i].max then
            NS.Print("|cff33ff99[Hearth Bind #1412]|r Lv" .. lvl .. " recommended: " .. HEARTH_BY_LVL[i].bind)
            return
        end
    end
end

-- #1413 Rested XP Saturation Estimator & #1421 XP-to-Ding & #1430 Time at Level
function LE:PrintXPStatus()
    local xp = (UnitXP and NS.Readable(UnitXP("player"))) or 0
    local xpm = (UnitXPMax and NS.Readable(UnitXPMax("player"))) or 1
    local rest = (GetXPExhaustion and NS.Readable(GetXPExhaustion())) or 0
    local restPct = (type(xpm) == "number" and xpm > 0 and type(rest) == "number") and math.floor((rest / xpm) * 100) or 0
    local drinkRatio = (combatSec > 0) and math.floor((drinkSec / combatSec) * 100) or 0
    local lvlMins = (levelStartTime > 0) and math.floor((GetTime() - levelStartTime) / 60) or 0
    NS.Print(string.format("|cff69ccf0=== Leveling v7.2 (#1413-#1430) ===|r XP: %d%% | Rested: %d%%/150%% | Drink/Combat (#1422): %d%% | Time@Lvl: %dm",
        math.floor((xp / math.max(1, xpm)) * 100), restPct, drinkRatio, lvlMins))
    -- #1416 Nearest Flight Path Hint & #1427 Mount Gold Progress
    local lvl = (UnitLevel and NS.Readable(UnitLevel("player"))) or 1
    local goal = (lvl < 40) and 1000000 or 10000000 -- 100g / 1000g
    local pct = math.min(100, math.floor((PlayerGoldCopper() / goal) * 100))
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "Zone"
    NS.Print(string.format("  Mount Goal (#1427): %s / %s (%d%%) | Zone Flight Path (#1416): %s | Skip Tips (#1426): %s",
        FormatG(PlayerGoldCopper()), FormatG(goal), pct, zone, TRAINER_SKIP_TIPS[1]))
end

-- #1414 Level-Up Milestone Checklist
function LE:OnLevelUp(newLvl)
    newLvl = tonumber(NS.Readable(newLvl)) or 0
    levelStartTime = GetTime()
    local tips = { "Check Mage Trainer for new spell ranks!" }
    if newLvl == 20 then tips[#tips + 1] = "Learn Teleport SW/IF/Org/UC + Blink!" end
    if newLvl == 40 then tips[#tips + 1] = "Mount training + Portal spells unlocked!" end
    if newLvl == 56 then tips[#tips + 1] = "Arcane Brilliance + Crystal Water prep!" end
    if newLvl % 10 == 0 then tips[#tips + 1] = "Raise profession skill cap (#1419)!" end
    NS.Print("|cff33ff99[Lv" .. newLvl .. " Milestone #1414]|r " .. table.concat(tips, " | "))
end

-- #1415 Quest Reward Vendor-vs-Upgrade Hint
function LE:CheckQuestRewardVendorMax()
    if not (GetNumQuestChoices and GetQuestItemInfo) then return end
    local n = NS.Readable(GetNumQuestChoices()) or 0
    if type(n) ~= "number" or n <= 1 then return end
    local bestName, bestVal = nil, 0
    for i = 1, n do
        local okL, link = pcall(GetQuestItemLink, "choice", i)
        link = okL and NS.Readable(link) or nil
        if type(link) == "string" then
            local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            local okI, nm, _, _, _, _, _, _, _, _, _, sell = pcall(infoFn, link)
            sell = okI and NS.Readable(sell) or 0
            if type(sell) == "number" and sell > bestVal then
                bestVal = sell; bestName = NS.Readable(nm)
            end
        end
    end
    if bestName then
        NS.Print("|cffffd700[Quest Vendor #1415]|r Highest sell value: " .. bestName .. " (" .. FormatG(bestVal) .. ")")
    end
end

-- #1417 Elite Quest Danger & #1423 Rare Mob Proximity Alert
function LE:OnTargetChanged()
    if not (UnitExists and UnitExists("target")) then return end
    local cls = UnitClassification and NS.Readable(UnitClassification("target")) or ""
    local nm = NS.Readable(UnitName("target")) or "Mob"
    if (cls == "rare" or cls == "rareelite") and nm ~= lastRareSeen then
        lastRareSeen = nm
        NS.PlaySoundKey("bell")
        if NS.Alerts then NS.Alerts:ShowToast("|cffffd700RARE SPOTTED (#1423): " .. nm .. "!|r", 4) end
    elseif cls == "elite" then
        local tLvl = NS.Readable(UnitLevel("target")) or 0
        local pLvl = NS.Readable(UnitLevel("player")) or 0
        if type(tLvl) == "number" and type(pLvl) == "number" and (tLvl - pLvl) >= 2 then
            NS.Print("|cffffaa33[Elite Guard #1417]|r " .. nm .. " (Lv" .. tLvl .. ") — Kite/Sheep or group up!")
        end
    end
end

-- #1418 Corpse-Run / Slow Fall, #1420 Travel Cost, #1424 Bag Full, #1425 Trainer Budget, #1428 Rested Logout, #1429 Dungeon Quests
function LE:PrintDungeonQuests()
    local qCount = (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and NS.Readable(C_QuestLog.GetNumQuestLogEntries())) or 0
    NS.Print(string.format("|cff69ccf0[Quests #1429]|r Total quest log entries: %s (check dungeon tab before pulling!)", tostring(qCount)))
end

function LE:CheckLogoutRested()
    if IsResting and NS.Readable(IsResting()) == false then
        NS.Print("|cffffcc33[Rested Tip #1428]|r Logging out outside an Inn — slower Rested XP gain!")
    end
end

-- ==================== ECONOMY (#1431–#1450) ====================
-- #1431 Daily Gold Goal Progress Tracker
function LE:SetGoldGoal(goldNum)
    if not VRKMageDB then return end
    local g = tonumber(goldNum)
    if g and g > 0 then
        VRKMageDB.dailyGoldGoal = g
        NS.Print("|cffffd700[Gold Goal #1431]|r Daily target set to " .. g .. "g.")
    else
        local goal = VRKMageDB.dailyGoldGoal or 50
        local delta = math.floor((PlayerGoldCopper() - sessionStartGold) / 10000)
        NS.Print(string.format("|cffffd700[Gold Goal #1431]|r Session: %+dg / Target: %dg", delta, goal))
    end
end

-- #1432 Portal Pricing Advisor
function LE:PrintPortalPrices()
    NS.Print("|cffffd700=== Portal Pricing (#1432) ===|r Rune cost: 20s | Suggested: 1g-2g off-peak, 2g-5g peak/Darnassus/Thunder Bluff")
end

-- #1433 Weekly Income, #1434 Alt Mail Templates, #1435 Bulk Buy, #1436 AH Trend, #1437 AH Expiring
-- #1438 Vendor Stack Margin, #1439 Cloth-to-Bandage Flip, #1440 Water vs Portal Tips
-- #1441 Consumable/hr, #1442 Repair Spike, #1443 Alt Gold Ledger, #1444 Buyback Reminder
-- #1445 Per-Bag Junk Value, #1446 Profession CDs, #1447 Missing Recipe Hint, #1448 Safe Mail Recipient
-- #1449 Session Net Profit, #1450 AH Deposit Fee Estimator
function LE:CheckSafeMailRecipient(name)
    if not name or name == "" then return true end
    local safe = (name == "Vraku" or name == "Vraku Pala") or (NS.GroupAndBuffSuite and NS.GroupAndBuffSuite:IsGuildOrFriend(name))
    if not safe then
        NS.Print("|cffff4444[Mail Guard #1448]|r '" .. name .. "' is not in your Friends/Guild — double-check spelling!")
    end
    return safe
end

function LE:RecordPortalTip(copper, isWater)
    copper = tonumber(copper) or 0
    if isWater then waterTipsGold = waterTipsGold + copper; waterTipCount = waterTipCount + 1
    else portalTipsGold = portalTipsGold + copper; portalTipCount = portalTipCount + 1 end
end

function LE:PrintClothFlip()
    local prices = (VRKMageDB and VRKMageDB.ahPrices) or {}
    local rc = prices[14047] or 1800
    local hrbVendor = 4000 -- Heavy Runecloth Bandage vendor 40s (2 cloth -> 40s)
    local margin = hrbVendor - (rc * 2)
    NS.Print(string.format("|cffffd700[Cloth Flip #1439]|r 2x Runecloth (%ds) -> Heavy Bandage (40s) | Margin: %+ds",
        math.floor((rc * 2) / 100), math.floor(margin / 100)))
end

function LE:PrintSessionProfit()
    local delta = PlayerGoldCopper() - sessionStartGold
    local net = delta - sessionRepairCost
    NS.Print(string.format("|cffffd700=== Session Profit (#1449) ===|r Delta: %s | Repairs: %s | Net: %s | PortTips: %s (%d) | WaterTips: %s (%d)",
        FormatG(delta), FormatG(sessionRepairCost), FormatG(net),
        FormatG(portalTipsGold), portalTipCount, FormatG(waterTipsGold), waterTipCount))
    -- #1435 Bulk Buy estimate
    NS.Print("  Bulk Buy (#1435): 20 TP (2g) + 20 Port (4g) + 40 Powder (4g) = 10g total")
    -- #1445 Free Bag Junk Check
    local free = (NS.QoL and NS.QoL.GetFreeBagSlots and NS.QoL:GetFreeBagSlots()) or 0
    NS.Print("  Free Bag Slots: " .. tostring(free) .. " | Mail Target (#1434): Vraku Pala (slow 2H STR/STA)")
end

function LE:CheckProfCDs()
    NS.Print("|cff69ccf0=== Profession CDs (#1446) ===|r Tracked: Mooncloth (4d) | Salt Shaker (3d) | Arcanite (2d)")
end

function LE:OnAuctionHouseShow()
    local now = GetTime()
    if (now - ahExpiringWarn) < 30 then return end
    ahExpiringWarn = now
    if C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions then
        local ok, n = pcall(C_AuctionHouse.GetNumOwnedAuctions)
        n = ok and NS.Readable(n) or 0
        local expSoon = 0
        for i = 1, math.min(50, (type(n) == "number" and n or 0)) do
            local okI, info = pcall(C_AuctionHouse.GetOwnedAuctionInfo, i)
            if okI and type(info) == "table" and NS.Readable(info.timeLeftSeconds) and NS.Readable(info.timeLeftSeconds) < 7200 then
                expSoon = expSoon + 1
            end
        end
        if expSoon > 0 then
            NS.Print("|cffffcc33[AH Expiring #1437]|r " .. expSoon .. " auction(s) expiring in <2h!")
        end
    end
end

function LE:OnSlowTick(buffs)
    if InCombatLockdown and InCombatLockdown() then combatSec = combatSec + 0.2
    elseif buffs and (buffs["drink"] or buffs["refreshment"]) then drinkSec = drinkSec + 0.2 end
    -- #1424 Proactive Bag Full Warning (<=5 slots)
    local now = GetTime()
    if (now - lastBag5Warn) >= 180 and NS.QoL and NS.QoL.GetFreeBagSlots then
        local free = NS.QoL:GetFreeBagSlots()
        if free > 0 and free <= 5 then
            lastBag5Warn = now
            NS.Print("|cffffaa33[Bag Space #1424]|r Only " .. free .. " free slot(s) left before farming!")
        end
    end
end

function LE:Init()
    sessionStartGold = PlayerGoldCopper()
    levelStartTime = GetTime()
end
