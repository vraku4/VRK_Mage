local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================================
-- AHQuickSell.lua — Zygor-Style Quick Sell Tab for WoW Forever AH
-- Features:
--   * Scans bags (0..NUM_TOTAL_EQUIPPED_BAG_SLOTS) for sellable (non-soulbound) items
--   * Protects Wishlist, Conjured & Soulbound items automatically
--   * Throttled live AH price scan (C_AuctionHouse.SendSearchQuery)
--   * Shows Icon, Link, Qty, Vendor, AH Min, Suggested Undercut & Profit Badge
--   * 1-Click Post per row (PostCommodity / PostItem, hardware-click safe!)
--   * Duration toggle (12h/24h/48h) & Undercut toggle (Match / -1c / -1s / -5%)
--   * Matches NS.UITheme flat dark-arcane design system!
-- ============================================================================
local QS = {}
NS.AHQuickSell = QS

local bagItems = {}
local scanQueue = {}
local scanning = false
local scanTotal = 0
local scanDone = 0
local ahOpen = false
local scrollOffset = 0
local searchQuery = ""
local recentlyPosted = {} -- [itemID] = GetTime() when successfully posted (prevents Post All stalling on same item!)

local DURATION_LABELS = { [1] = "12h", [2] = "24h", [3] = "48h" }
local UNDERCUT_MODES = { "MATCH", "1C", "1S", "5PCT" }
local UNDERCUT_LABELS = { MATCH = "Match", ["1C"] = "-1c", ["1S"] = "-1s", ["5PCT"] = "-5%" }
local PRICE_RANK_MODES = { "SECOND", "THIRD", "FIRST" }
local PRICE_RANK_LABELS = { SECOND = "2nd", THIRD = "3rd", FIRST = "1st" }

local function Fmt(c)
    if NS.GearAdvisor and NS.GearAdvisor.FormatPrice then return NS.GearAdvisor:FormatPrice(c) end
    local g, s = math.floor((c or 0) / 10000), math.floor(((c or 0) % 10000) / 100)
    return g > 0 and (g .. "g " .. s .. "s") or (s .. "s")
end

local function IsSoulboundOrConjured(bag, slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return false end
    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return false end
    for i = 1, math.min(6, #data.lines) do
        local txt = data.lines[i] and NS.Readable(data.lines[i].leftText)
        if type(txt) == "string" then
            local low = string.lower(txt)
            if string.find(low, "soulbound", 1, true)
                or string.find(low, "conjured", 1, true)
                or string.find(low, "quest item", 1, true)
                or string.find(low, "account bound", 1, true) then
                return true
            end
        end
    end
    return false
end

local function ComputePostPrice(ahMin, sellPrice, ahSecond, ahThird)
    local rank = (VRKMageDB and VRKMageDB.qsPriceRank) or "SECOND"
    local refPrice = ahMin
    if rank == "THIRD" then
        refPrice = ahThird or ahSecond or ahMin
    elseif rank ~= "FIRST" then
        refPrice = ahSecond or ahMin
    end
    if not refPrice or refPrice <= 0 then
        return nil
    end
    local mode = (VRKMageDB and VRKMageDB.qsUndercut) or "MATCH"
    local post = refPrice
    if mode == "1C" then post = math.max(1, refPrice - 1)
    elseif mode == "1S" then post = math.max(1, refPrice - 100)
    elseif mode == "5PCT" then post = math.max(1, math.floor(refPrice * 0.95)) end
    return math.max(sellPrice or 1, math.floor(post))
end

local function LookupCachedMarketPrice(itemID)
    if VRKMageDB and VRKMageDB.ahPriceHistory and VRKMageDB.ahPriceHistory[itemID] then
        return VRKMageDB.ahPriceHistory[itemID]
    end
    if NS.AHSuitePro and NS.AHSuitePro.GetExternalPrice then
        local ext = NS.AHSuitePro:GetExternalPrice(itemID)
        if ext and ext > 0 then return ext end
    end
    return nil
end

local function LookupCachedSecondPrice(itemID)
    if VRKMageDB and VRKMageDB.ahPriceSecond and VRKMageDB.ahPriceSecond[itemID] then
        return VRKMageDB.ahPriceSecond[itemID]
    end
    return nil
end

local function LookupCachedThirdPrice(itemID)
    if VRKMageDB and VRKMageDB.ahPriceThird and VRKMageDB.ahPriceThird[itemID] then
        return VRKMageDB.ahPriceThird[itemID]
    end
    return nil
end

-- #2 Disenchant Expected-Value (EV) estimator by item level, quality & class
local function EstimateDisenchantValue(quality, iLevel, classID)
    if (classID ~= 2 and classID ~= 4) or (quality ~= 2 and quality ~= 3) then return 0, nil end
    local lv = tonumber(iLevel) or 1
    local function P(id, def) return LookupCachedMarketPrice(id) or def end
    if quality == 3 then
        if lv >= 51 then return P(14344, 35000), "LBS"
        elseif lv >= 41 then return P(11178, 12000), "LGS"
        elseif lv >= 31 then return P(11139, 8000), "LRS"
        elseif lv >= 21 then return P(11084, 5000), "LGS"
        else return P(10978, 2500), "SmG" end
    end
    -- Green (quality 2) armor/weapon expected dust+essence blend
    if lv >= 51 then
        return math.floor(0.75 * P(16204, 1500) * 2.5 + 0.25 * P(16203, 25000)), "Illusion/GEE"
    elseif lv >= 41 then
        return math.floor(0.75 * P(11176, 1200) * 2.2 + 0.25 * P(16202, 12000)), "Dream/LEE"
    elseif lv >= 31 then
        return math.floor(0.75 * P(11137, 900) * 2.0 + 0.25 * P(11135, 7000)), "Vision/Myst"
    elseif lv >= 21 then
        return math.floor(0.75 * P(11083, 500) * 2.0 + 0.25 * P(11082, 4000)), "Soul/Astr"
    else
        return math.floor(0.80 * P(10940, 200) * 2.0 + 0.20 * P(10939, 1500)), "Strange/Mag"
    end
end

function QS:ScanBags()
    wipe(bagItems)
    local byKey = {}
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    local hideGrey = (not VRKMageDB) or (VRKMageDB.qsHideGrey ~= false)
    local fnInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

    for bag = 0, maxBag do
        local numSlots = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
                if link then
                    local itemID = NS.GetItemIDFromLink(link)
                    local okCI, cInfo = pcall(C_Container.GetContainerItemInfo, bag, slot)
                    local count = (okCI and type(cInfo) == "table" and NS.Readable(cInfo.stackCount)) or 1
                    local isBound = (okCI and type(cInfo) == "table" and NS.Readable(cInfo.isBound) == true) or false

                    if itemID and not isBound and not IsSoulboundOrConjured(bag, slot) then
                        local isSkipped = VRKMageDB and VRKMageDB.qsSkipped and VRKMageDB.qsSkipped[itemID] ~= nil
                        -- Protect Wishlist items & user-skipped items!
                        local isWish = NS.GearAdvisor and NS.GearAdvisor.GetWishlistSource and (NS.GearAdvisor:GetWishlistSource(link) ~= nil)
                        if not isWish and (self.showSkipped or not isSkipped) then
                            local okI, name, _, quality, iLevel, _, _, _, _, _, icon, sellPrice, classID = false, nil
                            if fnInfo then okI, name, _, quality, iLevel, _, _, _, _, _, icon, sellPrice, classID = pcall(fnInfo, link) end
                            name = okI and NS.Readable(name) or nil
                            quality = okI and (NS.Readable(quality) or 1) or 1
                            iLevel = okI and (NS.Readable(iLevel) or 1) or 1
                            icon = okI and NS.Readable(icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
                            sellPrice = okI and (NS.Readable(sellPrice) or 0) or 0
                            classID = okI and NS.Readable(classID) or 0

                            if name and (not hideGrey or quality > 0) then
                                local dk = tostring(itemID)
                                local isComm = false
                                local gotServerComm = false
                                if C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo then
                                    local okK, ki = pcall(C_AuctionHouse.GetItemKeyInfo, { itemID = itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 })
                                    if okK and type(ki) == "table" and ki.isCommodity ~= nil then
                                        isComm = (NS.Readable(ki.isCommodity) == true)
                                        gotServerComm = true
                                    end
                                end
                                -- Fallback commodity heuristic ONLY when GetItemKeyInfo had no answer
                                if not gotServerComm and (classID == 7 or classID == 0 or classID == 5) then isComm = true end

                                if not byKey[dk] then
                                    local deVal, deMat = EstimateDisenchantValue(quality, iLevel, classID)
                                    byKey[dk] = {
                                        itemID = itemID, link = link, name = name, icon = icon,
                                        quality = quality, iLevel = iLevel, sellPrice = sellPrice, qty = count,
                                        bag = bag, slot = slot, isCommodity = isComm,
                                        ahMin = LookupCachedMarketPrice(itemID),
                                        ahSecond = LookupCachedSecondPrice(itemID),
                                        ahThird = LookupCachedThirdPrice(itemID),
                                        scannedLive = false,
                                        skipped = isSkipped and true or false,
                                        deVal = deVal, deMat = deMat,
                                    }
                                else
                                    byKey[dk].qty = byKey[dk].qty + count
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local sortMode = (VRKMageDB and VRKMageDB.qsSort) or "VALUE"
    for _, entry in pairs(byKey) do bagItems[#bagItems + 1] = entry end
    table.sort(bagItems, function(a, b)
        if sortMode == "NAME" then
            return (a.name or "") < (b.name or "")
        elseif sortMode == "QTY" then
            if a.qty ~= b.qty then return a.qty > b.qty end
        end
        local ap = (a.ahMin or (a.sellPrice * 2)) * a.qty
        local bp = (b.ahMin or (b.sellPrice * 2)) * b.qty
        return ap > bp
    end)
    self:UpdateUI()
end

-- Live throttled AH price scan for every item in your backpack
function QS:StartLiveAHScan()
    if not (C_AuctionHouse and C_AuctionHouse.SendSearchQuery) then
        NS.Print("|cffffaa33[Quick Sell]|r Open the modern Auction House to scan live prices.")
        return
    end
    if #bagItems == 0 then self:ScanBags() end
    if #bagItems == 0 then return end
    wipe(scanQueue)
    for i = 1, #bagItems do scanQueue[#scanQueue + 1] = bagItems[i] end
    scanTotal = #scanQueue
    scanDone = 0
    scanning = true
    self:UpdateUI()
    self:ProcessNextScanItem()
end

local function MakeItemKeySafe(itemID)
    if C_AuctionHouse and C_AuctionHouse.MakeItemKey then
        local ok, k = pcall(C_AuctionHouse.MakeItemKey, itemID)
        if ok and type(k) == "table" then return k end
    end
    return { itemID = itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
end

function QS:ProcessNextScanItem()
    if not scanning or #scanQueue == 0 or not ahOpen then
        scanning = false
        self:UpdateUI()
        if scanDone > 0 then
            NS.Print("|cff33ff99[Quick Sell]|r Finished live AH scan of " .. scanDone .. " bag item(s)!")
        end
        return
    end
    local entry = table.remove(scanQueue, 1)
    scanDone = scanDone + 1
    self.pendingItem = entry
    local key = entry.realItemKey or MakeItemKeySafe(entry.itemID)
    local sorts = {}
    if Enum and Enum.AuctionHouseSortOrder then
        sorts = { { sortOrder = entry.isCommodity and Enum.AuctionHouseSortOrder.Price or Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }
    end
    local ok = pcall(C_AuctionHouse.SendSearchQuery, key, sorts, false)
    if not ok then
        self.pendingItem = nil
    end
    self:UpdateUI()
    if C_Timer and C_Timer.After then
        C_Timer.After(0.65, function()
            if scanning then self:ProcessNextScanItem() end
        end)
    end
end

local function ScanPricePair(itemID, eventKey)
    local uniq = {}
    local seen = {}
    local foundKind = nil
    local function Record(p)
        if type(p) ~= "number" or p <= 0 then return end
        if not seen[p] then
            seen[p] = true
            uniq[#uniq + 1] = p
        end
    end

    -- 1. Try Commodity results
    if itemID and C_AuctionHouse and C_AuctionHouse.GetCommoditySearchResultInfo then
        local numRes = (C_AuctionHouse.GetNumCommoditySearchResults and NS.Readable(C_AuctionHouse.GetNumCommoditySearchResults(itemID))) or 0
        if type(numRes) == "number" and numRes > 0 then
            local maxCheck = math.min(30, numRes)
            for idx = 1, maxCheck do
                local okR, info = pcall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, idx)
                local p = okR and type(info) == "table" and NS.Readable(info.unitPrice) or nil
                Record(p)
            end
            if #uniq > 0 then foundKind = true end
        end
    end

    -- 2. Try Item (non-commodity) results using exact eventKey if available!
    if #uniq == 0 and C_AuctionHouse and C_AuctionHouse.GetItemSearchResultInfo then
        local key = (type(eventKey) == "table" and eventKey) or (itemID and MakeItemKeySafe(itemID))
        if key then
            local numRes = (C_AuctionHouse.GetNumItemSearchResults and NS.Readable(C_AuctionHouse.GetNumItemSearchResults(key))) or 0
            if type(numRes) == "number" and numRes > 0 then
                local maxCheck = math.min(30, numRes)
                for idx = 1, maxCheck do
                    local okR, info = pcall(C_AuctionHouse.GetItemSearchResultInfo, key, idx)
                    local p = okR and type(info) == "table" and NS.Readable(info.buyoutAmount) or nil
                    Record(p)
                end
                if #uniq > 0 then foundKind = false end
            end
        end
    end

    table.sort(uniq)
    return uniq[1], uniq[2] or uniq[1], uniq[3] or uniq[2] or uniq[1], foundKind
end

-- Live single-item AH scan (tries SendSearchQuery first, then auto-falls back to SendBrowseQuery by exact name!)
function QS:ScanSingleItem(entry)
    if not entry or not entry.itemID then return end
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
        NS.Print("|cffffaa33[Quick Sell]|r Open the Auction House first to scan prices!")
        return
    end
    entry.scanningNow = true
    entry._triedBrowseFallback = false
    self.pendingItem = entry
    local key = entry.realItemKey or MakeItemKeySafe(entry.itemID)
    local sorts = {}
    if Enum and Enum.AuctionHouseSortOrder then
        sorts = { { sortOrder = entry.isCommodity and Enum.AuctionHouseSortOrder.Price or Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }
    end
    local sentSearch = false
    if C_AuctionHouse and C_AuctionHouse.SendSearchQuery then
        sentSearch = pcall(C_AuctionHouse.SendSearchQuery, key, sorts, false)
    end
    if not sentSearch and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and entry.name then
        entry._triedBrowseFallback = true
        local bSorts = (Enum and Enum.AuctionHouseSortOrder) and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}
        pcall(C_AuctionHouse.SendBrowseQuery, { searchString = entry.name, sorts = bSorts, filters = {} })
    end
    NS.Print("|cff69ccf0[Quick Sell]|r Scanning " .. (entry.link or entry.name or "item") .. "...")
    self:UpdateUI()
    if C_Timer and C_Timer.After then
        -- 1.1s fallback: if SendSearchQuery didn't answer (e.g. Pattern / Trade Good itemKey mismatch), run BrowseQuery by name!
        C_Timer.After(1.1, function()
            if entry.scanningNow and not entry._triedBrowseFallback and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and entry.name then
                entry._triedBrowseFallback = true
                local bSorts = (Enum and Enum.AuctionHouseSortOrder) and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}
                pcall(C_AuctionHouse.SendBrowseQuery, { searchString = entry.name, sorts = bSorts, filters = {} })
            end
        end)
        C_Timer.After(2.8, function()
            if entry.scanningNow then
                entry.scanningNow = false
                if QS.pendingItem == entry then QS.pendingItem = nil end
                if not entry.ahMin then
                    NS.Print("|cff888899[Quick Sell]|r No AH result for " .. (entry.link or entry.name or "item") .. " (0 listings or AH cooldown — click again).")
                end
                QS:UpdateUI()
            end
        end)
    end
end

function QS:OnBrowseResultsUpdated()
    if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
    local okR, results = pcall(C_AuctionHouse.GetBrowseResults)
    if not okR or type(results) ~= "table" or #results == 0 then return end

    local byID = {}
    for i = 1, #bagItems do
        local e = bagItems[i]
        if e.itemID then byID[e.itemID] = e end
    end

    local updatedAny = false
    for i = 1, #results do
        local r = results[i]
        local key = r and r.itemKey
        local iid = key and NS.Readable(key.itemID)
        local minP = r and NS.Readable(r.minPrice)
        local e = iid and byID[iid]
        if e and key then
            e.realItemKey = key
            if type(minP) == "number" and minP > 0 and (not e.scannedLive or minP < (e.ahMin or 999999999)) then
                e.ahMin = minP
                if not e.ahSecond or e.ahSecond < minP then e.ahSecond = minP end
                if VRKMageDB then
                    VRKMageDB.ahPriceHistory = VRKMageDB.ahPriceHistory or {}
                    VRKMageDB.ahPriceHistory[iid] = minP
                end
                updatedAny = true
            end
            -- If this matches the item the user clicked to scan, immediately fetch exact 1st + 2nd tier using the REAL server itemKey!
            if self.pendingItem == e and e.scanningNow and C_AuctionHouse.SendSearchQuery then
                local sorts = (Enum and Enum.AuctionHouseSortOrder) and { { sortOrder = e.isCommodity and Enum.AuctionHouseSortOrder.Price or Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } } or {}
                pcall(C_AuctionHouse.SendSearchQuery, key, sorts, false)
            end
        end
    end
    if updatedAny then self:UpdateUI() end
end

function QS:OnSearchResultsUpdated(itemID, eventKey)
    local target = nil
    -- Always prefer exact itemID match first (captures manual searches on Blizzard AH too!)
    if itemID then
        for i = 1, #bagItems do
            if bagItems[i].itemID == itemID then target = bagItems[i]; break end
        end
    end
    if not target then target = self.pendingItem end
    if not target then return end
    if type(eventKey) == "table" then target.realItemKey = eventKey end

    local firstPrice, secondPrice, thirdPrice, foundIsComm = ScanPricePair(target.itemID, eventKey or target.realItemKey)
    if type(firstPrice) == "number" and firstPrice > 0 then
        target.scanningNow = false
        target.ahMin = firstPrice
        target.ahSecond = secondPrice or firstPrice
        target.ahThird = thirdPrice or secondPrice or firstPrice
        target.scannedLive = true
        if foundIsComm ~= nil then target.isCommodity = foundIsComm end
        if VRKMageDB then
            VRKMageDB.ahPriceHistory = VRKMageDB.ahPriceHistory or {}
            VRKMageDB.ahPriceSecond = VRKMageDB.ahPriceSecond or {}
            VRKMageDB.ahPriceThird = VRKMageDB.ahPriceThird or {}
            VRKMageDB.ahPriceHistory[target.itemID] = firstPrice
            VRKMageDB.ahPriceSecond[target.itemID] = secondPrice or firstPrice
            VRKMageDB.ahPriceThird[target.itemID] = thirdPrice or secondPrice or firstPrice
        end
    elseif self.pendingItem == target then
        target.scanningNow = false
    end
    self:UpdateUI()
end

-- 1-Click Safe Hardware-Event Post for one row!
function QS:PostRow(entry)
    if not entry then return end
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
        NS.Print("|cffffaa33[Quick Sell]|r Open the Auction House first to post items!")
        return
    end
    if not (ItemLocation and ItemLocation.CreateFromBagAndSlot) then
        NS.Print("|cffff5555[Quick Sell]|r ItemLocation API unavailable on this client.")
        return
    end
    local unitPrice = ComputePostPrice(entry.ahMin, entry.sellPrice, entry.ahSecond, entry.ahThird)
    if not unitPrice then
        self:ScanSingleItem(entry)
        return
    end
    local duration = (VRKMageDB and tonumber(VRKMageDB.qsDuration)) or 1 -- 1 = shortest (12h on modern C_AuctionHouse)
    local rkMode = (VRKMageDB and VRKMageDB.qsPriceRank) or "SECOND"
    local rankTag = PRICE_RANK_LABELS[rkMode] or "2nd"
    local loc = ItemLocation:CreateFromBagAndSlot(entry.bag, entry.slot)
    if not loc or (C_Item and C_Item.DoesItemExist and not C_Item.DoesItemExist(loc)) then
        entry.postedNow = true
        if entry.itemID then recentlyPosted[entry.itemID] = (GetTime and GetTime()) or 0 end
        self:UpdateUI()
        self:ScanBags()
        return false
    end

    local ok = false
    local retVal = nil
    local okC, cInfo = pcall(C_Container.GetContainerItemInfo, entry.bag, entry.slot)
    local stackQty = (okC and type(cInfo) == "table" and NS.Readable(cInfo.stackCount)) or 1
    self._lastPostTime = (GetTime and GetTime()) or 0
    self._lastPostItem = entry.name or "item"
    self._lastPostError = nil
    if entry.isCommodity and C_AuctionHouse and C_AuctionHouse.PostCommodity then
        ok, retVal = pcall(C_AuctionHouse.PostCommodity, loc, duration, stackQty, unitPrice)
        if ok then
            NS.Print(string.format("|cff33ff99[Quick Sell]|r Posted %s x%d @ |cffffd233%s|r each [%s, %s]%s",
                entry.link, stackQty, Fmt(unitPrice), rankTag, DURATION_LABELS[duration] or "12h",
                (retVal == true) and " |cffffaa33(confirm required!)|r" or ""))
        elseif retVal then
            NS.Print("|cffff6666[Quick Sell]|r PostCommodity error: " .. tostring(retVal))
        end
    elseif C_AuctionHouse and C_AuctionHouse.PostItem then
        -- Modern 12.0+ C_AuctionHouse.PostItem takes 5 args: (itemLocation, duration, quantity, bid, buyout)
        -- Pass bid = nil for buyout-only listings (matches Blizzard AH buyout-only table!).
        ok, retVal = pcall(C_AuctionHouse.PostItem, loc, duration, stackQty, nil, unitPrice)
        if ok then
            NS.Print(string.format("|cff33ff99[Quick Sell]|r Posted %s x%d @ |cffffd233%s|r [%s, %s]%s",
                entry.link, stackQty, Fmt(unitPrice), rankTag, DURATION_LABELS[duration] or "12h",
                (retVal == true) and " |cffffaa33(confirm required!)|r" or ""))
        elseif retVal then
            NS.Print("|cffff6666[Quick Sell]|r PostItem error: " .. tostring(retVal))
        end
    end

    if ok then
        -- Temporarily mark as "Posted" so the next rapid click advances straight to the NEXT item!
        local checkBag, checkSlot, checkID = entry.bag, entry.slot, entry.itemID
        local postComm = entry.isCommodity and true or false
        entry.postedNow = true
        if checkID then recentlyPosted[checkID] = (GetTime and GetTime()) or 0 end
        self:UpdateUI()
        if C_Timer and C_Timer.After then
            C_Timer.After(1.6, function()
                -- If the item is STILL in the exact same bag slot after 1.6s, the server rejected/didn't post it!
                if ItemLocation and ItemLocation.CreateFromBagAndSlot and C_Item and C_Item.DoesItemExist then
                    local stillLoc = ItemLocation:CreateFromBagAndSlot(checkBag, checkSlot)
                    if stillLoc and C_Item.DoesItemExist(stillLoc) then
                        local curLink = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(checkBag, checkSlot))
                        local curID = curLink and NS.GetItemIDFromLink(curLink)
                        if curID == checkID then
                            if checkID then recentlyPosted[checkID] = nil end
                            entry.postedNow = false
                            local why = QS._lastPostError and (" — Blizzard: |cffff6666" .. QS._lastPostError .. "|r") or ""
                            NS.Print(string.format("|cffffaa33[Quick Sell]|r %s still in bag (comm=%s, qty=%d, price=%s, dur=%d)%s",
                                entry.link or entry.name or "Item", tostring(postComm), stackQty, Fmt(unitPrice), duration, why))
                        end
                    end
                end
                self:ScanBags()
            end)
        end
        return true
    else
        NS.Print("|cffffaa33[Quick Sell]|r Post skipped (confirm item is still in bags / AH ready).")
        return false
    end
end

function QS:ToggleSkip(entry)
    if not entry or not entry.itemID then return end
    VRKMageDB = VRKMageDB or {}
    VRKMageDB.qsSkipped = VRKMageDB.qsSkipped or {}
    if VRKMageDB.qsSkipped[entry.itemID] then
        VRKMageDB.qsSkipped[entry.itemID] = nil
        NS.Print("|cff33ff99[Quick Sell]|r Restored " .. (entry.link or entry.name or "item") .. " to sell list.")
    else
        VRKMageDB.qsSkipped[entry.itemID] = entry.name or true
        NS.Print("|cff888899[Quick Sell]|r Skipped " .. (entry.link or entry.name or "item") .. " (won't show in Quick Sell).")
    end
    self:ScanBags()
end

local function IsRecentlyPosted(entry)
    if not entry then return false end
    if entry.postedNow then return true end
    local t = entry.itemID and recentlyPosted[entry.itemID]
    if t and GetTime and (GetTime() - t) < 2.5 then return true end
    return false
end

-- Rapid-fire "Post All" queue (1 click = 1 item posted, Blizzard hardware-event safe!)
-- Immediately advances past just-posted items so spamming never stalls on an empty bag slot.
function QS:PostAllStep()
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
        NS.Print("|cffffaa33[Quick Sell]|r Open the Auction House first!")
        return
    end
    local unscanned = nil
    for i = 1, #bagItems do
        local e = bagItems[i]
        local matchSearch = (searchQuery == "" or string.find(string.lower(e.name or ""), searchQuery, 1, true))
        if matchSearch and not e.skipped and not IsRecentlyPosted(e) then
            -- Verify the item still exists in its bag slot before attempting to post!
            local exists = true
            if ItemLocation and ItemLocation.CreateFromBagAndSlot and C_Item and C_Item.DoesItemExist then
                local loc = ItemLocation:CreateFromBagAndSlot(e.bag, e.slot)
                if not loc or not C_Item.DoesItemExist(loc) then
                    e.postedNow = true
                    exists = false
                end
            end
            if exists then
                local pp = ComputePostPrice(e.ahMin, e.sellPrice, e.ahSecond, e.ahThird)
                if pp and pp > (e.sellPrice or 0) then
                    self:PostRow(e)
                    return
                elseif not pp and not unscanned then
                    unscanned = e
                end
            end
        end
    end
    if unscanned then
        NS.Print("|cff69ccf0[Post All]|r Scanning next unscanned item: " .. (unscanned.link or unscanned.name or "item") .. " (click Post All again after price loads!).")
        self:ScanSingleItem(unscanned)
    else
        NS.Print("|cff33ff99[Post All]|r Nothing left to post in this tab!")
    end
end

function QS:UpdateUI()
    if not self.frame then return end
    local dur = (VRKMageDB and tonumber(VRKMageDB.qsDuration)) or 1
    local uc = (VRKMageDB and VRKMageDB.qsUndercut) or "MATCH"
    local rk = (VRKMageDB and VRKMageDB.qsPriceRank) or "SECOND"
    if self.durBtn then self.durBtn:SetText("Dur: " .. (DURATION_LABELS[dur] or "12h")) end
    if self.ucBtn then self.ucBtn:SetText("Cut: " .. (UNDERCUT_LABELS[uc] or "Match")) end
    if self.rankBtn then self.rankBtn:SetText("Ref: " .. (PRICE_RANK_LABELS[rk] or "2nd")) end
    if self.postAllBtn then
        local readyCnt, unscCnt = 0, 0
        for i = 1, #bagItems do
            local e = bagItems[i]
            local matchSearch = (searchQuery == "" or string.find(string.lower(e.name or ""), searchQuery, 1, true))
            if matchSearch and not e.skipped and not IsRecentlyPosted(e) then
                local pp = ComputePostPrice(e.ahMin, e.sellPrice, e.ahSecond, e.ahThird)
                if pp and pp > (e.sellPrice or 0) then readyCnt = readyCnt + 1
                elseif not pp then unscCnt = unscCnt + 1 end
            end
        end
        if readyCnt > 0 then
            self.postAllBtn:SetText("Post All(" .. readyCnt .. ")")
        elseif unscCnt > 0 then
            self.postAllBtn:SetText("Scan+All")
        else
            self.postAllBtn:SetText("Post All")
        end
    end

    local skipCnt = 0
    if VRKMageDB and VRKMageDB.qsSkipped then
        for _ in pairs(VRKMageDB.qsSkipped) do skipCnt = skipCnt + 1 end
    end
    if self.skipViewBtn then
        self.skipViewBtn:SetText(self.showSkipped and "Hide Skip" or ("Skips:" .. skipCnt))
    end

    if self.statusLbl then
        if scanning then
            self.statusLbl:SetText(string.format("|cff69ccf0Scanning AH live... %d / %d|r", scanDone, scanTotal))
        else
            local estTotal, vendTotal = 0, 0
            for i = 1, #bagItems do
                local e = bagItems[i]
                if not e.skipped then
                    local pp = ComputePostPrice(e.ahMin, e.sellPrice, e.ahSecond, e.ahThird)
                    if pp and e.ahMin and e.ahMin > 0 and pp > (e.sellPrice or 0) then
                        estTotal = estTotal + math.floor(pp * 0.95) * e.qty
                        vendTotal = vendTotal + (e.sellPrice or 0) * e.qty
                    end
                end
            end
            local bonus = math.max(0, estTotal - vendTotal)
            local skStr = skipCnt > 0 and (" |cff888899(Skip:" .. skipCnt .. ")|r") or ""
            self.statusLbl:SetText(string.format("|cff33ff99%d|r items | Net: |cffffd233%s|r |cff22ff66(+%s vs vend)|r%s", #bagItems, Fmt(estTotal), Fmt(bonus), skStr))
        end
    end

    local filtered = {}
    for i = 1, #bagItems do
        local e = bagItems[i]
        if searchQuery == "" or string.find(string.lower(e.name or ""), searchQuery, 1, true) then
            filtered[#filtered + 1] = e
        end
    end
    local visRows = self.visibleRows or #self.rows
    local maxOffset = math.max(0, #filtered - visRows)
    if scrollOffset > maxOffset then scrollOffset = maxOffset end
    if scrollOffset < 0 then scrollOffset = 0 end
    if self.pageLbl then
        if #filtered > visRows then
            self.pageLbl:SetText(string.format("%d-%d/%d", scrollOffset + 1, math.min(#filtered, scrollOffset + visRows), #filtered))
        else
            self.pageLbl:SetText("")
        end
    end

    for i = 1, #self.rows do
        local r = self.rows[i]
        local e = (i <= visRows) and filtered[scrollOffset + i] or nil
        if e then
            r.entry = e
            r.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            r.icon:SetDesaturated(e.skipped == true)
            local prefix = e.skipped and "|cff888899[SKIP]|r " or ""
            r.name:SetText(prefix .. e.link .. (e.qty > 1 and (" |cffaaaaaa x" .. e.qty .. "|r") or ""))
            local postP = ComputePostPrice(e.ahMin, e.sellPrice, e.ahSecond, e.ahThird)
            local netPost = postP and math.floor(postP * 0.95) or 0
            local hasPrice = (postP ~= nil and e.ahMin ~= nil and e.ahMin > 0)
            local isDone = IsRecentlyPosted(e)
            if e.skipped then
                r.ahTxt:SetText("|cff888899Skipped|r")
            elseif isDone then
                r.ahTxt:SetText("|cff33ff99Posted|r")
            elseif e.scanningNow then
                r.ahTxt:SetText("|cff69ccf0Scan...|r")
            elseif e.deVal and e.deVal > netPost and e.deVal > (e.sellPrice or 0) then
                r.ahTxt:SetText("|cffcc66ffDE ~" .. Fmt(e.deVal) .. "|r")
            elseif hasPrice then
                if e.sellPrice and e.sellPrice >= postP then
                    r.ahTxt:SetText("|cffffaa33VEND|r")
                else
                    r.ahTxt:SetText((e.scannedLive and "|cff22ff66" or "|cff88bbff") .. Fmt(postP) .. "|r")
                end
            else
                r.ahTxt:SetText("|cff888899No price|r")
            end
            if r.skipBtn then
                r.skipBtn:SetText(e.skipped and "↺" or "×")
            end
            if r.postBtn then
                r.postBtn:SetShown(not e.skipped)
                if e.scanningNow then
                    r.postBtn:SetText("...")
                    r.postBtn.isAccent = false
                elseif hasPrice then
                    r.postBtn:SetText("Post")
                    r.postBtn.isAccent = true
                else
                    r.postBtn:SetText("Scan")
                    r.postBtn.isAccent = false
                end
                if r.postBtn.SetActive then r.postBtn:SetActive(false) end
            end
            -- Subtle profit tint on row background
            if e.skipped then
                r:SetBackdropColor(0.08, 0.08, 0.10, 0.55)
            elseif e.ahMin and e.ahMin > 0 and e.sellPrice and e.sellPrice >= e.ahMin then
                r:SetBackdropColor(0.22, 0.15, 0.06, 0.85)
            elseif e.ahMin and e.ahMin > 0 and e.sellPrice and e.ahMin >= e.sellPrice * 2 then
                r:SetBackdropColor(0.07, 0.18, 0.11, 0.88)
            else
                r:SetBackdropColor(0.08, 0.08, 0.15, (i % 2 == 0) and 0.94 or 0.72)
            end
            r:Show()
        else
            r.entry = nil
            r:Hide()
        end
    end
end

function QS:Init()
    if self.frame then return end
    if VRKMageDB and not VRKMageDB.vrkQSDefaultsV745Done then
        VRKMageDB.qsDuration = 1        -- shortest allowed duration (12h on modern C_AuctionHouse)
        VRKMageDB.qsPriceRank = "SECOND" -- 2nd cheapest distinct price tier
        VRKMageDB.qsUndercut = "MATCH"   -- match the 2nd cheapest price cleanly
        VRKMageDB.vrkQSDefaultsV745Done = true
    end
    local UI = NS.UITheme
    local anchor = AuctionHouseFrame or AuctionFrame or UIParent

    local f = CreateFrame("Frame", "VRKMageAHQuickSell", UIParent, "BackdropTemplate")
    local initW = (VRKMageDB and tonumber(VRKMageDB.qsW)) or 366
    local initH = (VRKMageDB and tonumber(VRKMageDB.qsH)) or 482
    f:SetSize(initW, initH); f:SetFrameStrata("HIGH"); f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if anchor ~= UIParent then f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", 200, 0) end

    local hdr = UI.SkinWindow(f, "|cff33ff99VRK Quick Sell|r |cffffd233(Zygor-Style)|r", "Backpack items -> live AH scan -> 1-click Post", { headerH = 42, footerH = 26 })
    f.vrkClose:SetScript("OnClick", function() f:Hide() end)
    local mktBtn = UI.CreateFlatButton(hdr, 54, 18, "Market", function()
        if NS.AHMarketTools then NS.AHMarketTools:Toggle() end
    end, false)
    mktBtn:SetPoint("RIGHT", f.vrkClose, "LEFT", -4, 0)

    -- Docked toggle button right next to "VRK Upgrades" on AuctionHouseFrame!
    local tabBtn = UI.CreateFlatButton(UIParent, 90, 22, "Quick Sell", function()
        if f:IsShown() then f:Hide()
        else
            if NS.GearAdvisor and NS.GearAdvisor.ahPanel then NS.GearAdvisor.ahPanel:Hide() end
            QS:ScanBags(); f:Show()
        end
    end, false)
    tabBtn:SetFrameStrata("HIGH")
    if anchor ~= UIParent then tabBtn:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", -142, 2)
    else tabBtn:SetPoint("TOP", f, "TOP", 0, 24) end
    tabBtn:Hide()
    self.toggleBtn = tabBtn

    -- Controls Row (Refresh | Scan Bag | Post Next | Dur | Cut)
    local refBtn = UI.CreateFlatButton(f, 44, 22, "Refr", function()
        recentlyPosted = {}
        QS:ScanBags()
    end, false)
    refBtn:SetPoint("TOPLEFT", 12, -50)
    local scanBtn = UI.CreateFlatButton(f, 68, 22, "Scan AH", function() QS:StartLiveAHScan() end, true)
    scanBtn:SetPoint("LEFT", refBtn, "RIGHT", 4, 0)
    local nextBtn = UI.CreateFlatButton(f, 78, 22, "Post All", function() QS:PostAllStep() end, true)
    nextBtn:SetBackdropColor(0.08, 0.30, 0.18, 0.98)
    nextBtn:SetBackdropBorderColor(0.25, 0.95, 0.55, 1.0)
    nextBtn:SetScript("OnLeave", function(sb)
        sb:SetBackdropColor(0.08, 0.30, 0.18, 0.98)
        sb:SetBackdropBorderColor(0.25, 0.95, 0.55, 1.0)
        GameTooltip:Hide()
    end)
    nextBtn:SetScript("OnEnter", function(sb)
        GameTooltip:SetOwner(sb, "ANCHOR_RIGHT")
        GameTooltip:SetText("Post All (Rapid-Fire Queue)")
        GameTooltip:AddLine("Posts each unskipped item in this tab using shortest duration (12h on modern AH) & your Ref tier (2nd/3rd/1st). Skips VENDOR & already-posted items.", 0.9, 0.9, 0.95, true)
        GameTooltip:AddLine("|cff888899Note: Blizzard's 12.0+ client blocks multi-post loops from 1 click ([ADDON_ACTION_FORBIDDEN]). Click rapidly to drain the queue!|r", 0.78, 0.78, 0.88, true)
        GameTooltip:Show()
    end)
    nextBtn:SetPoint("LEFT", scanBtn, "RIGHT", 4, 0)
    self.postAllBtn = nextBtn
    local durBtn = UI.CreateFlatButton(f, 66, 22, "Dur: 12h", function()
        VRKMageDB = VRKMageDB or {}
        VRKMageDB.qsDuration = ((VRKMageDB.qsDuration or 1) % 3) + 1
        QS:UpdateUI()
    end, false)
    durBtn:SetScript("OnEnter", function(sb)
        GameTooltip:SetOwner(sb, "ANCHOR_RIGHT")
        GameTooltip:SetText("Auction Duration")
        GameTooltip:AddLine("Modern C_AuctionHouse API supports: 12h (shortest), 24h, 48h.", 0.85, 0.85, 0.92, true)
        GameTooltip:Show()
    end)
    durBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    durBtn:SetPoint("LEFT", nextBtn, "RIGHT", 4, 0); self.durBtn = durBtn
    local ucBtn = UI.CreateFlatButton(f, 68, 22, "Cut: Match", function()
        VRKMageDB = VRKMageDB or {}
        local cur = VRKMageDB.qsUndercut or "MATCH"
        local nxt = "MATCH"
        for i = 1, #UNDERCUT_MODES do if UNDERCUT_MODES[i] == cur then nxt = UNDERCUT_MODES[(i % #UNDERCUT_MODES) + 1]; break end end
        VRKMageDB.qsUndercut = nxt
        QS:UpdateUI()
    end, false)
    ucBtn:SetPoint("LEFT", durBtn, "RIGHT", 4, 0); self.ucBtn = ucBtn

    -- Search Box + Scroll hint right between Controls and Status
    local sb = CreateFrame("EditBox", nil, f, "BackdropTemplate")
    sb:SetSize(188, 18); sb:SetPoint("TOPLEFT", 12, -75); sb:SetAutoFocus(false)
    self.searchBox = sb
    sb:SetFontObject(GameFontHighlightSmall); sb:SetTextInsets(6, 6, 1, 1)
    UI.SetFlatBorder(sb, 0.04, 0.04, 0.08, 0.95, 0.32, 0.28, 0.55, 0.85)
    local sHint = sb:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sHint:SetPoint("LEFT", 6, 0); sHint:SetText("Filter backpack...")
    sb:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    sb:SetScript("OnTextChanged", function(box)
        searchQuery = string.lower(box:GetText() or "")
        sHint:SetShown(searchQuery == "")
        scrollOffset = 0
        QS:UpdateUI()
    end)

    local pageLbl = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    pageLbl:SetPoint("TOPRIGHT", -14, -78)
    self.pageLbl = pageLbl

    local sortBtn = UI.CreateFlatButton(f, 60, 18, "Sort:Val", function()
        VRKMageDB = VRKMageDB or {}
        local cur = VRKMageDB.qsSort or "VALUE"
        VRKMageDB.qsSort = (cur == "VALUE" and "QTY") or (cur == "QTY" and "NAME") or "VALUE"
        local lbl = (VRKMageDB.qsSort == "VALUE" and "Sort:Val") or (VRKMageDB.qsSort == "QTY" and "Sort:Qty") or "Sort:A-Z"
        QS.sortBtn:SetText(lbl)
        QS:ScanBags()
    end, false)
    sortBtn:SetPoint("LEFT", sb, "RIGHT", 4, 0)
    self.sortBtn = sortBtn

    local rankBtn = UI.CreateFlatButton(f, 56, 18, "Ref: 2nd", function()
        VRKMageDB = VRKMageDB or {}
        local cur = VRKMageDB.qsPriceRank or "SECOND"
        local nxt = "SECOND"
        for i = 1, #PRICE_RANK_MODES do
            if PRICE_RANK_MODES[i] == cur then nxt = PRICE_RANK_MODES[(i % #PRICE_RANK_MODES) + 1]; break end
        end
        VRKMageDB.qsPriceRank = nxt
        QS:UpdateUI()
    end, true)
    rankBtn:SetScript("OnEnter", function(sb)
        GameTooltip:SetOwner(sb, "ANCHOR_RIGHT")
        GameTooltip:SetText("Reference AH Price Tier")
        GameTooltip:AddLine("Example listings: 2s | 2s10c | 2s20c", 1.0, 0.85, 0.25, true)
        GameTooltip:AddLine("|cff33ff992nd (default):|r Picks 2s 10c (skips single cheapest dump).", 0.9, 0.9, 0.95, true)
        GameTooltip:AddLine("|cffcc88ff3rd:|r Picks 2s 20c (skips the 2 cheapest listings).", 0.9, 0.9, 0.95, true)
        GameTooltip:AddLine("|cff88bbff1st:|r Picks 2s (absolute cheapest).", 0.9, 0.9, 0.95, true)
        GameTooltip:Show()
    end)
    rankBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rankBtn:SetPoint("LEFT", sortBtn, "RIGHT", 4, 0)
    self.rankBtn = rankBtn

    -- Mouse-wheel scrolling over the whole Quick Sell frame!
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        scrollOffset = scrollOffset - (delta > 0 and 1 or -1)
        QS:UpdateUI()
    end)

    -- Status line + Table Header
    local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 12, -96); status:SetWidth(342); status:SetJustifyH("LEFT")
    self.statusLbl = status

    local colHdr = CreateFrame("Frame", nil, f, "BackdropTemplate")
    colHdr:SetSize(342, 16); colHdr:SetPoint("TOPLEFT", 12, -112)
    colHdr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    colHdr:SetBackdropColor(0.14, 0.12, 0.28, 0.94)
    local c1 = colHdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); c1:SetPoint("LEFT", 26, 0); c1:SetText("Backpack Item")
    local c2 = colHdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); c2:SetPoint("RIGHT", -62, 0); c2:SetText("Post Price")
    local c3 = colHdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); c3:SetPoint("RIGHT", -10, 0); c3:SetText("Sell")
    self.colHdr = colHdr

    -- 26 Item Rows (dynamically revealed based on panel height!)
    self.rows = {}
    for i = 1, 26 do
        local r = CreateFrame("Button", nil, f, "BackdropTemplate")
        r:SetSize(342, 24); r:SetPoint("TOPLEFT", 12, -130 - (i - 1) * 26)
        UI.SetFlatBorder(r, 0.08, 0.08, 0.15, (i % 2 == 0) and 0.94 or 0.72, 0.22, 0.20, 0.36, 0.55)
        local ic = r:CreateTexture(nil, "ARTWORK"); ic:SetSize(19, 19); ic:SetPoint("LEFT", 3, 0); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); r.icon = ic
        local nm = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nm:SetPoint("LEFT", ic, "RIGHT", 5, 0); nm:SetWidth(160); nm:SetJustifyH("LEFT"); nm:SetWordWrap(false); r.name = nm
        local ahT = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ahT:SetPoint("RIGHT", -78, 0); ahT:SetWidth(74); ahT:SetJustifyH("RIGHT"); r.ahTxt = ahT
        local sBtn = UI.CreateFlatButton(r, 20, 18, "×", function() QS:ToggleSkip(r.entry) end, false)
        sBtn:SetPoint("RIGHT", -52, 0)
        sBtn:SetScript("OnEnter", function(sb)
            GameTooltip:SetOwner(sb, "ANCHOR_RIGHT")
            GameTooltip:SetText((r.entry and r.entry.skipped) and "Restore item to sell list" or "Skip item (hide from Quick Sell)")
            GameTooltip:Show()
        end)
        sBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.skipBtn = sBtn
        local pBtn = UI.CreateFlatButton(r, 46, 18, "Post", function()
            if not r.entry then return end
            local pp = ComputePostPrice(r.entry.ahMin, r.entry.sellPrice, r.entry.ahSecond, r.entry.ahThird)
            if not pp then QS:ScanSingleItem(r.entry) else QS:PostRow(r.entry) end
        end, true)
        pBtn:SetPoint("RIGHT", -3, 0)
        r.postBtn = pBtn

        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(_, mBtn)
            if mBtn == "RightButton" then
                QS:ToggleSkip(r.entry)
            elseif mBtn == "LeftButton" and r.entry then
                QS:ScanSingleItem(r.entry)
            end
        end)

        r:SetScript("OnEnter", function(selfR)
            local e = selfR.entry
            if e and e.link then
                GameTooltip:SetOwner(selfR, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, e.link)
                GameTooltip:AddLine(" ")
                local unitPost = ComputePostPrice(e.ahMin, e.sellPrice, e.ahSecond, e.ahThird)
                if e.ahMin and e.ahMin > 0 then
                    local secondTxt = (e.ahSecond and e.ahSecond > 0) and Fmt(e.ahSecond) or Fmt(e.ahMin)
                    local thirdTxt = (e.ahThird and e.ahThird > 0) and Fmt(e.ahThird) or secondTxt
                    GameTooltip:AddLine("|cff88bbff1st:|r " .. Fmt(e.ahMin) .. "  |  |cff33ff992nd:|r " .. secondTxt .. "  |  |cffcc88ff3rd:|r " .. thirdTxt)
                else
                    GameTooltip:AddLine("|cffffaa33Not scanned yet — Left-Click this row (or its 'Scan' button) to scan live!|r")
                end
                if unitPost then
                    local gross = unitPost * (e.qty or 1)
                    local net = math.floor(gross * 0.95)
                    GameTooltip:AddLine("|cff88bbffVendor:|r " .. Fmt((e.sellPrice or 0) * (e.qty or 1)) .. "  |  |cffffd233Post:|r " .. Fmt(unitPost) .. " ea")
                    GameTooltip:AddLine("|cff33ff99Est. Net (-5% AH cut):|r " .. Fmt(net) .. (e.skipped and "  |cffff6666(SKIPPED)|r" or ""))
                else
                    GameTooltip:AddLine("|cff88bbffVendor:|r " .. Fmt((e.sellPrice or 0) * (e.qty or 1)))
                end
                if e.deVal and e.deVal > 0 then
                    GameTooltip:AddLine("|cffcc66ffEst. DE EV:|r " .. Fmt(e.deVal) .. " |cff888899(" .. tostring(e.deMat or "") .. ")|r")
                end
                GameTooltip:AddLine("|cff888899LClick: Scan this item | × / RClick: Skip|r")
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:Hide()
        self.rows[i] = r
    end

    local footTxt = f.vrkFooter:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footTxt:SetPoint("LEFT", 10, 0)
    footTxt:SetText("LClick: Scan | RClick: Skip")

    local greyBtn = UI.CreateFlatButton(f.vrkFooter, 58, 18, "NoGrey", function()
        VRKMageDB = VRKMageDB or {}
        VRKMageDB.qsHideGrey = (VRKMageDB.qsHideGrey == false)
        QS.greyBtn:SetText(VRKMageDB.qsHideGrey and "NoGrey" or "Greys+")
        QS:ScanBags()
    end, false)
    greyBtn:SetPoint("RIGHT", -160, 0)
    self.greyBtn = greyBtn

    local skipViewBtn = UI.CreateFlatButton(f.vrkFooter, 68, 18, "Skips:0", function()
        QS.showSkipped = not QS.showSkipped
        QS:ScanBags()
    end, false)
    skipViewBtn:SetPoint("RIGHT", -88, 0)
    self.skipViewBtn = skipViewBtn

    local clrSkipBtn = UI.CreateFlatButton(f.vrkFooter, 66, 18, "Clear Skip", function()
        if VRKMageDB then VRKMageDB.qsSkipped = {} end
        QS.showSkipped = false
        NS.Print("|cff33ff99[Quick Sell]|r Cleared all skipped items.")
        QS:ScanBags()
    end, false)
    clrSkipBtn:SetPoint("RIGHT", -18, 0)

    function QS:Reflow()
        if not self.frame then return end
        local w = self.frame:GetWidth() or 366
        local h = self.frame:GetHeight() or 482
        local contentW = math.max(342, w - 24)
        if self.statusLbl then self.statusLbl:SetWidth(contentW) end
        if self.colHdr then self.colHdr:SetWidth(contentW) end
        if self.searchBox then self.searchBox:SetWidth(math.max(130, contentW - 188)) end
        local availH = math.max(104, h - 130 - 34)
        self.visibleRows = math.max(4, math.min(#self.rows, math.floor(availH / 26)))
        local nameW = math.max(100, contentW - 182)
        for i = 1, #self.rows do
            local r = self.rows[i]
            r:SetWidth(contentW)
            if r.name then r.name:SetWidth(nameW) end
        end
    end

    f:SetScript("OnSizeChanged", function()
        QS:Reflow()
        QS:UpdateUI()
    end)
    UI.AddResizeGrip(f, 366, 300, 860, 900, function()
        if VRKMageDB then
            VRKMageDB.qsW = math.floor(f:GetWidth() + 0.5)
            VRKMageDB.qsH = math.floor(f:GetHeight() + 0.5)
        end
        QS:Reflow()
        QS:UpdateUI()
    end)

    f:Hide()
    self.frame = f
    self:Reflow()

    -- Dedicated lightweight AH error listener (captures modern C_AuctionHouse errors too!)
    local errF = CreateFrame("Frame")
    errF:RegisterEvent("UI_ERROR_MESSAGE")
    pcall(errF.RegisterEvent, errF, "AUCTION_HOUSE_SHOW_ERROR")
    pcall(errF.RegisterEvent, errF, "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    pcall(errF.RegisterEvent, errF, "AUCTION_HOUSE_AUCTION_CREATED")
    errF:SetScript("OnEvent", function(_, ev, a1, a2)
        if not ahOpen then return end
        if ev == "AUCTION_HOUSE_SHOW_ERROR" then
            local code = NS.Readable(a1)
            local name = tostring(code)
            if Enum and Enum.AuctionHouseError then
                for k, v in pairs(Enum.AuctionHouseError) do
                    if v == code then name = k .. " (" .. tostring(code) .. ")"; break end
                end
            end
            QS._lastPostError = "AH_ERROR: " .. name
            NS.Print("|cffff5555[Quick Sell AH Error]|r " .. name)
        elseif ev == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
            QS._lastPostError = "THROTTLED_MESSAGE_DROPPED"
            NS.Print("|cffffaa33[Quick Sell]|r AH throttled/dropped the post request — wait 1-2s.")
        elseif ev == "AUCTION_HOUSE_AUCTION_CREATED" then
            QS._lastPostError = nil
        elseif ev == "UI_ERROR_MESSAGE" then
            if not QS._lastPostTime or not GetTime or (GetTime() - QS._lastPostTime) > 2.0 then return end
            local msg = NS.Readable(a2) or (type(NS.Readable(a1)) == "string" and NS.Readable(a1)) or nil
            if type(msg) == "string" and msg ~= "" then
                QS._lastPostError = msg
            end
        end
    end)
end

function QS:OnAuctionHouseEvent(event, arg1)
    if event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        recentlyPosted = {}
        self:Init()
        local anchor = AuctionHouseFrame or AuctionFrame
        if anchor and self.toggleBtn then
            self.toggleBtn:ClearAllPoints()
            self.toggleBtn:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", -142, 2)
            self.toggleBtn:Show()
        end
        if anchor and self.frame then
            self.frame:ClearAllPoints()
            if VRKMageDB and VRKMageDB.ahDockLeft then
                self.frame:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -6, 0)
            else
                self.frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
            end
        end
        self:ScanBags()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        scanning = false
        if self.frame then self.frame:Hide() end
        if self.toggleBtn then self.toggleBtn:Hide() end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        self:OnBrowseResultsUpdated()
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        self:OnSearchResultsUpdated(NS.Readable(arg1), nil)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        local key = NS.Readable(arg1)
        local iid = type(key) == "table" and NS.Readable(key.itemID) or nil
        self:OnSearchResultsUpdated(iid, key)
    elseif event == "BAG_UPDATE_DELAYED" and ahOpen and self.frame and self.frame:IsShown() then
        self:ScanBags()
    elseif event == "UI_ERROR_MESSAGE" and ahOpen then
        local msg = NS.Readable(arg1)
        if type(msg) == "string" and self._lastPostTime and GetTime and (GetTime() - self._lastPostTime) < 2.0 then
            self._lastPostError = msg
        end
    end
end

function QS:Toggle()
    if not self.frame then self:Init() end
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:ScanBags()
        self.frame:Show()
    end
end
