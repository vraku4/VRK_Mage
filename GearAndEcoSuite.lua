local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- GearAndEcoSuite.lua — VRK_Mage v6.5.0 (#791-#825 + #651-#660, #681-#690)
-- Cross-Alt Ledger, AH Gold Mail Daily Income, Gear-Score-Per-Level Snapshots,
-- Set-Bonus Break Warning, Upgrade Confidence Tag, Enchanting Mat Helper,
-- Tailoring Cloth-From-Bags Planner, Portal Net Profit, Wand Comparison,
-- VRK_* Ecosystem Health Check (/vrkmage vrkcheck) & Mailbox Alt Hints
-- ============================================================
local GE = {}
NS.GearAndEcoSuite = GE

local CLOTH_PLAN = {
    { id = 2589, name = "Linen Cloth",     perBolt = 2, bolt = "Bolt of Linen Cloth",     skill = "1-75" },
    { id = 2592, name = "Wool Cloth",      perBolt = 3, bolt = "Bolt of Woolen Cloth",    skill = "75-125" },
    { id = 4306, name = "Silk Cloth",      perBolt = 4, bolt = "Bolt of Silk Cloth",      skill = "125-205" },
    { id = 4338, name = "Mageweave Cloth", perBolt = 5, bolt = "Bolt of Mageweave",       skill = "175-250" },
    { id = 14047, name = "Runecloth",      perBolt = 5, bolt = "Bolt of Runecloth",       skill = "250-300" },
}

local SET_PREFIXES = { "Arcanist", "Netherwind", "Bloodvine", "Magister's", "Sorcerer's", "Frostfire" }
local PROTECTED_SHARED = { [7005] = "Skinning Knife", [6948] = "Hearthstone", [6256] = "Fishing Pole" }
local RUNE_PORTAL_COST = 2000 -- 20s standard Classic price

local mailStartGold = nil

local function FormatGold(c)
    c = math.floor(math.max(0, c or 0))
    local g = math.floor(c / 10000)
    local s = math.floor((c % 10000) / 100)
    if g > 0 then return string.format("%dg %ds", g, s) end
    return string.format("%ds", s)
end

-- #806 Cross-Alt Ledger snapshot
function GE:UpdateAltLedger()
    if not VRKMageDB then return end
    VRKMageDB.altLedger = type(VRKMageDB.altLedger) == "table" and VRKMageDB.altLedger or {}
    local nm = NS.Readable(UnitName and UnitName("player")) or "Mage"
    local realm = NS.Readable(GetRealmName and GetRealmName()) or "Forever"
    local key = nm .. "-" .. realm
    local okL, lvl = pcall(UnitLevel, "player")
    lvl = okL and NS.Readable(lvl) or 1
    local money = NS.Readable(GetMoney and GetMoney()) or 0
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or ""
    VRKMageDB.altLedger[key] = {
        name = nm, realm = realm, level = lvl, gold = money, zone = zone,
        cloth = {
            linen = NS.GetItemCountSafe(2589, true),
            wool = NS.GetItemCountSafe(2592, true),
            silk = NS.GetItemCountSafe(4306, true),
            mageweave = NS.GetItemCountSafe(4338, true),
            runecloth = NS.GetItemCountSafe(14047, true),
        },
        runesTP = NS.GetItemCountSafe(17031, true),
        runesPortal = NS.GetItemCountSafe(17032, true),
    }
end

-- #796 Gear Score Snapshot per Level
function GE:SnapshotGearScoreForLevel(lvl)
    if not VRKMageDB then return end
    VRKMageDB.gearByLevel = type(VRKMageDB.gearByLevel) == "table" and VRKMageDB.gearByLevel or {}
    local okL, pl = pcall(UnitLevel, "player")
    lvl = lvl or (okL and NS.Readable(pl)) or 1
    local score = 0
    if NS.GearAdvisor and NS.GearAdvisor.ScoreItem and GetInventoryItemLink then
        for slot = 1, 18 do
            local okL, link = pcall(GetInventoryItemLink, "player", slot)
            link = okL and NS.Readable(link) or nil
            if type(link) == "string" then
                local okS, s = pcall(NS.GearAdvisor.ScoreItem, NS.GearAdvisor, link)
                if okS and type(s) == "number" then score = score + s end
            end
        end
    end
    VRKMageDB.gearByLevel[lvl] = math.floor(score + 0.5)
end

-- #799 AH Gold Mail Daily Income Logger
function GE:OnMailShow()
    mailStartGold = NS.Readable(GetMoney and GetMoney()) or 0
    self:PrintMailboxAltHints()
end

function GE:OnMailClosed()
    if mailStartGold == nil or not VRKMageDB then return end
    local nowG = NS.Readable(GetMoney and GetMoney()) or mailStartGold
    local gain = nowG - mailStartGold
    mailStartGold = nil
    if gain > 0 then
        local day = date and date("%Y-%m-%d") or "today"
        VRKMageDB.dailyMailGold = type(VRKMageDB.dailyMailGold) == "table" and VRKMageDB.dailyMailGold or {}
        VRKMageDB.dailyMailGold[day] = (VRKMageDB.dailyMailGold[day] or 0) + gain
        NS.Print(string.format("|cff33ff99[Mail Income]|r +%s recorded (%s)", FormatGold(gain), day))
    end
end

-- #795 Set-Bonus Break Warning
function GE:GetActiveSetCounts()
    local counts = {}
    for slot = 1, 18 do
        if GetInventoryItemLink then
            local ok, link = pcall(GetInventoryItemLink, "player", slot)
            link = ok and NS.Readable(link) or nil
            if type(link) == "string" then
                for i = 1, #SET_PREFIXES do
                    local sp = SET_PREFIXES[i]
                    if string.find(link, sp, 1, true) then
                        counts[sp] = (counts[sp] or 0) + 1
                    end
                end
            end
        end
    end
    return counts
end

-- #792 Upgrade Confidence Tag
function GE:GetUpgradeTag(delta)
    if type(delta) ~= "number" then return "Sidegrade" end
    if delta >= 15 then return "|cff33ff99Sure Upgrade|r"
    elseif delta >= 5 then return "|cff88ff88Moderate Upgrade|r"
    elseif delta >= 0 then return "|cffffcc33Sidegrade|r"
    end
    return "|cffff6655Downgrade|r"
end

-- #797 Tailoring Cloth Planner
function GE:PrintClothPlan()
    NS.Print("|cff69ccf0=== Tailoring Cloth Planner (Bags) ===|r")
    local any = false
    for i = 1, #CLOTH_PLAN do
        local c = CLOTH_PLAN[i]
        local cnt = NS.GetItemCountSafe(c.id)
        if cnt > 0 then
            any = true
            local bolts = math.floor(cnt / c.perBolt)
            NS.Print(string.format("  %s: %d -> |cff33ff99%d %s|r (Skill %s)", c.name, cnt, bolts, c.bolt, c.skill))
        end
    end
    if not any then NS.Print("  No tailoring cloth in bags.") end
end

-- #798 Portal Net Profit Calculator
function GE:PrintPortalProfit(avgTipCopper)
    avgTipCopper = tonumber(avgTipCopper) or 10000 -- 1g default estimate
    local net = avgTipCopper - RUNE_PORTAL_COST
    local runes = NS.GetItemCountSafe(17032)
    NS.Print(string.format("|cffc084ffPortal Profit:|r Tip %s - Rune 20s = |cff33ff99%s net|r | Stock: %d runes (pot. %s)",
        FormatGold(avgTipCopper), FormatGold(net), runes, FormatGold(math.max(0, net * runes))))
end

-- #808 Bag Vendor Value Estimator
function GE:GetBagVendorValue()
    local total, greens, grays = 0, 0, 0
    local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) do
        local slots = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(slots) == "number" then
            for s = 1, slots do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, s))
                if type(link) == "string" and infoFn then
                    local ok, _, _, q, _, _, _, _, _, _, _, price = pcall(infoFn, link)
                    if ok then
                        q, price = NS.Readable(q), NS.Readable(price)
                        if type(price) == "number" and price > 0 then
                            local cnt = 1
                            if C_Container.GetContainerItemInfo then
                                local okI, inf = pcall(C_Container.GetContainerItemInfo, bag, s)
                                inf = okI and NS.Readable(inf) or nil
                                local sc = type(inf) == "table" and NS.Readable(inf.stackCount) or nil
                                if type(sc) == "number" and sc > 0 then cnt = sc end
                            end
                            total = total + (price * cnt)
                            if q == 0 then grays = grays + cnt elseif q == 2 then greens = greens + cnt end
                        end
                    end
                end
            end
        end
    end
    return total, grays, greens
end

-- #807 Mailbox Alt Hints (incl. Vraku Pala 2H weapons!)
function GE:PrintMailboxAltHints()
    local val, grays, greens = self:GetBagVendorValue()
    local clothTotal = 0
    for i = 1, #CLOTH_PLAN do clothTotal = clothTotal + NS.GetItemCountSafe(CLOTH_PLAN[i].id) end
    if clothTotal >= 20 or greens >= 2 then
        NS.Print(string.format("|cff69ccf0[Mailbox Hint]|r %d cloth & %d green(s) in bags (total vendor %s) — consider mailing to crafter/alt!", clothTotal, greens, FormatGold(val)))
    end
end

-- #910 Shared Protected Item Helper
function GE:IsSharedProtectedItem(itemID)
    return itemID and PROTECTED_SHARED[itemID] ~= nil
end

-- #909 Cross-Addon VRK_* Health Check (/vrkmage vrkcheck)
function GE:PrintVRKEcosystemCheck()
    local addons = { "VRK_Mage", "VRK_QoL", "VRK_Paladin", "VRK_Hub", "VRK_LootRememberer", "vrk_destory", "VRK_quest_marker" }
    NS.Print("|cffc084ff=== VRK_* Ecosystem Check ===|r")
    for i = 1, #addons do
        local name = addons[i]
        local loaded = false
        if C_AddOns and C_AddOns.IsAddOnLoaded then
            local ok, l = pcall(C_AddOns.IsAddOnLoaded, name)
            loaded = ok and NS.Readable(l) == true
        end
        local ver = ""
        if C_AddOns and C_AddOns.GetAddOnMetadata then
            local okV, v = pcall(C_AddOns.GetAddOnMetadata, name, "Version")
            v = okV and NS.Readable(v) or nil
            if type(v) == "string" and v ~= "" then ver = " v" .. v end
        end
        NS.Print(string.format("  %-20s: %s%s", name, loaded and "|cff33ff99LOADED|r" or "|cff888899not loaded|r", ver))
    end
    if NS.ScrollAndDiag and NS.ScrollAndDiag.ScanTaint then
        local tainted = NS.ScrollAndDiag:ScanTaint()
        NS.Print(string.format("  Protected API Taint : %s", #tainted == 0 and "|cff33ff99CLEAN|r" or ("|cffff4444" .. #tainted .. " TAINTED!|r")))
    end
end

function GE:PrintEcoSummary()
    self:UpdateAltLedger()
    local val, grays, greens = self:GetBagVendorValue()
    NS.Print(string.format("|cff69ccf0=== Economy & Ecosystem ===|r Bag Vendor Value: |cffffd24d%s|r (%d gray, %d green)", FormatGold(val), grays, greens))
    local sets = self:GetActiveSetCounts()
    local sParts = {}
    for k, v in pairs(sets) do sParts[#sParts + 1] = k .. ":" .. v end
    if #sParts > 0 then NS.Print("  Active Sets: " .. table.concat(sParts, ", ")) end
    local day = date and date("%Y-%m-%d") or "today"
    local mailG = VRKMageDB and VRKMageDB.dailyMailGold and VRKMageDB.dailyMailGold[day] or 0
    if mailG > 0 then NS.Print("  Today's Mail Gold: |cff33ff99" .. FormatGold(mailG) .. "|r") end
    self:PrintClothPlan()
    self:PrintPortalProfit()
end

function GE:Init()
    self:UpdateAltLedger()
    self:SnapshotGearScoreForLevel()
end
