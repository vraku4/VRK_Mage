local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- GearPvPEcoSuite.lua — VRK_Mage v7.1.0 (#1281–#1300)
-- Gear, Economy, AH, Crafting & PvP/Survival
-- #1281 Context Gear Set Auto-Suggester OOC (City/Dungeon/Raid/BG)
-- #1282 Trinket Rotation Swapper OOC Helper
-- #1283 Enchant ROI Calculator (/vrkmage enchantroi)
-- #1284 Local AH Price Memory (VRKMageDB.ahPrices)
-- #1285 Tailoring Craft-Profit Advisor (/vrkmage craftprofit)
-- #1286 Disenchant vs Vendor Tooltip Line
-- #1287 BoE Equip Safety Guard
-- #1288 Reagent Auto-Buy Profiles (LEVELING/DUNGEON/RAID/PVP + minGold)
-- #1289 Cross-Char Gold & Inventory Snapshot (VRKMageDB.crossChar)
-- #1290 Safe Container Opener Queue (/vrkmage containers)
-- #1291 Enemy Healer Marker / Session Alert
-- #1292 Ice Block Cancel-Safety Countdown Ring (VRKMageIBRing)
-- #1293 Blink Facing / Rooted Wall-Check Warning
-- #1294 Live Diminishing Returns (DR) Bar (VRKMageDRBar)
-- #1295 WSG Flag Carrier Helper Reminders
-- #1296 Anti-Fake-Cast Interrupt Indicator (optimal kick >65%)
-- #1297 PvP Consumable Quick Bar (VRKMagePvPBar)
-- #1298 Duelist Quick-Card Modal (VRKMageDuelCard)
-- #1299 Auto-Suppress Social Automation in BG/Arena
-- #1300 BG Graveyard Spirit-Wave Timer
-- ============================================================
local GP = {}
NS.GearPvPEcoSuite = GP

local enemyHealers = {}
local drState = { poly = 0, root = 0 } -- expiration time of 15s DR reset
local drStacks = { poly = 0, root = 0 }
local lastContextSuggest = ""
local bgDeathWaveStart = 0
local lastBlinkWarn = 0
local lastKickWindow = 0

local BUY_PROFILES = {
    LEVELING = { [17031] = 10, [17032] = 0,  [17020] = 0,  [17056] = 10 },
    DUNGEON  = { [17031] = 10, [17032] = 10, [17020] = 20, [17056] = 10 },
    RAID     = { [17031] = 20, [17032] = 15, [17020] = 40, [17056] = 20 },
    PVP      = { [17031] = 10, [17032] = 5,  [17020] = 10, [17056] = 20 },
}

local PVP_ITEMS = {
    { id = 5634,  label = "FAP" },
    { id = 3387,  label = "LIP" },
    { id = 4390,  label = "Gren" },
    { id = 14530, label = "Band" },
    { id = 5510,  label = "HS" },
}

local ENCHANT_ROI_LIST = {
    { slot = "Weapon",  name = "+30 Spell Power",        sp = 30, estGold = 350 },
    { slot = "Head/Leg", name = "Presence of Sight",     sp = 18, hit = 1, estGold = 250 },
    { slot = "Bracer",  name = "+7 Intellect",           sp = 2,  estGold = 45 },
    { slot = "Gloves",  name = "+20 Fire/Frost Power",   sp = 20, estGold = 180 },
    { slot = "Boots",   name = "Minor Speed",            sp = 0,  estGold = 40 },
    { slot = "Chest",   name = "+4 All Stats / +100 MP", sp = 2,  estGold = 90 },
}

local HEAL_SPELLS = {
    ["holy light"] = true, ["flash of light"] = true, ["heal"] = true, ["greater heal"] = true,
    ["flash heal"] = true, ["healing wave"] = true, ["lesser healing wave"] = true,
    ["chain heal"] = true, ["healing touch"] = true, ["regrowth"] = true,
}

local CONTAINER_IDS = {
    [5523] = "Small Barnacled Clam", [5524] = "Thick-shelled Clam", [7973] = "Big-mouth Clam",
    [15874] = "Soft-shelled Clam", [4632] = "Ornate Bronze Lockbox", [6354] = "Small Locked Chest",
    [16882] = "Battered Junkbox", [16883] = "Worn Junkbox", [16884] = "Sturdy Junkbox",
    [21113] = "Watertight Trunk",
}

local function IterBags(fn)
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    for bag = 0, maxBag do
        local slots = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(slots) == "number" then
            for s = 1, slots do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, s))
                if type(link) == "string" then fn(bag, s, link) end
            end
        end
    end
end

-- #1299 Auto-Suppress Social Automation in BG/Arena
function GP:IsPvPInstance()
    if not IsInInstance then return false end
    local ok, _, it = pcall(IsInInstance)
    it = ok and NS.Readable(it) or ""
    return (it == "pvp" or it == "arena")
end

-- #1281 Context Gear Set Auto-Suggester OOC
function GP:CheckContextGearSet()
    if InCombatLockdown and InCombatLockdown() then return end
    local ctx = "SOLO"
    if IsResting and NS.Readable(IsResting()) == true then ctx = "CITY"
    elseif self:IsPvPInstance() then ctx = "PVP"
    elseif IsInRaid and IsInRaid() then ctx = "RAID"
    elseif IsInGroup and IsInGroup() then ctx = "PARTY" end
    if ctx == lastContextSuggest then return end
    lastContextSuggest = ctx
    if VRKMageDB and VRKMageDB.gearSets and VRKMageDB.gearSets[ctx] then
        NS.Print("|cff69ccf0[Gear Hint #1281]|r Entered " .. ctx .. " — consider `/vrkmage loadset " .. ctx .. "`.")
    end
end

-- #1282 Trinket Rotation Swapper OOC Helper
function GP:CheckTrinketSwapOOC()
    if InCombatLockdown and InCombatLockdown() then return end
    for _, slot in ipairs({ 13, 14 }) do
        local id = GetInventoryItemID and NS.Readable(GetInventoryItemID("player", slot))
        if type(id) == "number" then
            local s, d = NS.GetItemCooldownSafe(id)
            local rem = (d > 1.5) and ((s + d) - GetTime()) or 0
            if rem > 60 then
                NS.Print(string.format("|cffffcc33[Trinket Swap #1282]|r Slot %d on %.0fs CD — swap to a passive trinket OOC!", slot, rem))
                return
            end
        end
    end
end

-- #1283 Enchant ROI Calculator
function GP:PrintEnchantROI()
    NS.Print("|cff69ccf0=== Enchant ROI (#1283, Gold per +1 SP eq) ===|r")
    for i = 1, #ENCHANT_ROI_LIST do
        local e = ENCHANT_ROI_LIST[i]
        local eq = (e.sp or 0) + (e.hit or 0) * 14
        local roi = (eq > 0) and string.format("%.1fg/SP", e.estGold / eq) or "Utility"
        NS.Print(string.format("  %-8s %-24s ~%dg -> %s", e.slot, e.name, e.estGold, roi))
    end
end

-- #1284 Local AH Price Memory
function GP:OnAuctionHouseShow()
    if not VRKMageDB then return end
    VRKMageDB.ahPrices = VRKMageDB.ahPrices or {}
    VRKMageDB.ahLastVisit = date and date("%Y-%m-%d %H:%M") or ""
    -- Capture owned/visible item sell prices safely
    if C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions then
        local ok, n = pcall(C_AuctionHouse.GetNumOwnedAuctions)
        n = ok and NS.Readable(n) or 0
        for i = 1, math.min(50, (type(n) == "number" and n or 0)) do
            local okA, info = pcall(C_AuctionHouse.GetOwnedAuctionInfo, i)
            if okA and type(info) == "table" and info.itemKey and info.buyoutAmount then
                local iid = NS.Readable(info.itemKey.itemID)
                local amt = NS.Readable(info.buyoutAmount)
                if type(iid) == "number" and type(amt) == "number" and amt > 0 then
                    VRKMageDB.ahPrices[iid] = amt
                end
            end
        end
    end
end

-- #1285 Tailoring Craft-Profit Advisor
function GP:PrintCraftProfit()
    local prices = (VRKMageDB and VRKMageDB.ahPrices) or {}
    local rune = prices[14047] or 1800 -- Runecloth fallback 18s
    local boltCost = rune * 5
    NS.Print(string.format("|cff69ccf0=== Tailoring Craft-Profit (#1285) ===|r Runecloth est: %ds | Bolt: %ds",
        math.floor(rune / 100), math.floor(boltCost / 100)))
    NS.Print("  Tip: Open AH once to refresh local price memory (last: " .. tostring((VRKMageDB and VRKMageDB.ahLastVisit) or "never") .. ").")
end

-- #1286 Disenchant vs Vendor Tooltip Line
function GP:HookDETooltip()
    if self.deHooked then return end
    self.deHooked = true
    local function AddDELine(tt, data)
        if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
        if not (VRKMageDB and VRKMageDB.showDETooltip ~= false) then return end
        local link = nil
        if tt.GetItem then
            local ok, _, l = pcall(tt.GetItem, tt)
            if ok then link = NS.Readable(l) end
        end
        if not link and data and data.hyperlink then link = NS.Readable(data.hyperlink) end
        if type(link) ~= "string" then return end
        local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if not infoFn then return end
        local okI, _, _, qual, ilvl, _, _, _, _, _, _, vendor = pcall(infoFn, link)
        qual, ilvl, vendor = okI and NS.Readable(qual), okI and NS.Readable(ilvl), okI and NS.Readable(vendor)
        if type(qual) == "number" and (qual == 2 or qual == 3) and type(ilvl) == "number" and type(vendor) == "number" then
            local matHint = (ilvl >= 50) and "Illusion Dust / Large Brilliant" or (ilvl >= 35) and "Vision Dust / Radiant" or "Soul/Strange Dust"
            tt:AddLine(string.format("DE Hint: %s (Vendor: %ds)", matHint, math.floor(vendor / 100)), 0.72, 0.55, 1.0)
        end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AddDELine)
    elseif GameTooltip and GameTooltip.HookScript and (not GameTooltip.HasScript or GameTooltip:HasScript("OnTooltipSetItem")) then
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tt) AddDELine(tt) end)
    end
end

-- #1287 BoE Equip Safety Guard
function GP:CheckBoEEquipSafety(link)
    if type(link) ~= "string" then return true end
    local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not infoFn then return true end
    local ok, name, _, qual, _, _, _, _, _, _, _, _, _, _, bindType = pcall(infoFn, link)
    qual = ok and NS.Readable(qual) or 0
    bindType = ok and NS.Readable(bindType) or 0
    if bindType == 2 and type(qual) == "number" and qual >= 3 then
        NS.Print("|cffff4444[BoE Guard #1287]|r Warning: equipping valuable BoE item " .. tostring(NS.Readable(name) or link) .. "!")
        return false
    end
    return true
end

-- #1288 Reagent Auto-Buy Profiles
function GP:ApplyBuyProfile(mode, minGold)
    mode = string.upper(mode or "DUNGEON")
    local p = BUY_PROFILES[mode]
    if not p then NS.Print("Usage: /vrkmage buyprof leveling|dungeon|raid|pvp [minGold]"); return end
    if VRKMageDB then
        VRKMageDB.reagentBuyProfile = mode
        VRKMageDB.reagentTargets = NS.DeepCopy(p)
        if tonumber(minGold) then VRKMageDB.minGoldReserve = tonumber(minGold) end
    end
    NS.Print("|cff33ff99[Auto-Buy Profile #1288]|r " .. mode .. " | MinGoldReserve: " .. tostring((VRKMageDB and VRKMageDB.minGoldReserve) or 0) .. "g")
end

-- #1289 Cross-Char Gold & Inventory Snapshot
function GP:SaveCrossCharSnapshot()
    if not VRKMageDB then return end
    VRKMageDB.crossChar = VRKMageDB.crossChar or {}
    local nm = NS.Readable(UnitName("player")) or "Mage"
    local realm = NS.Readable(GetRealmName and GetRealmName()) or "Realm"
    local key = nm .. "-" .. realm
    local gold = math.floor((NS.Readable(GetMoney and GetMoney()) or 0) / 10000)
    VRKMageDB.crossChar[key] = {
        cls = "MAGE",
        lvl = NS.Readable(UnitLevel("player")) or 60,
        gold = gold,
        tp = NS.GetItemCountSafe(17031),
        port = NS.GetItemCountSafe(17032),
        powder = NS.GetItemCountSafe(17020),
        cloth = NS.GetItemCountSafe(14047),
        t = date and date("%Y-%m-%d %H:%M") or "",
    }
end

function GP:PrintCrossChar()
    self:SaveCrossCharSnapshot()
    local cc = (VRKMageDB and VRKMageDB.crossChar) or {}
    NS.Print("|cff69ccf0=== Cross-Char Snapshot (#1289) ===|r")
    local total = 0
    for k, d in pairs(cc) do
        total = total + (d.gold or 0)
        NS.Print(string.format("  %-18s Lv%s | %dg | TP:%d P:%d Pdr:%d Cloth:%d (%s)",
            k, tostring(d.lvl), d.gold or 0, d.tp or 0, d.port or 0, d.powder or 0, d.cloth or 0, d.t or ""))
    end
    NS.Print("  Total tracked gold: |cffffd700" .. total .. "g|r (incl. altmail target: Vraku Pala)")
end

-- #1290 Safe Container Opener Queue
function GP:PrintContainers()
    local found = {}
    IterBags(function(bag, slot, link)
        local id = tonumber(string.match(link, "item:(%d+)"))
        if id and CONTAINER_IDS[id] then
            found[#found + 1] = string.format("Bag%d:%d %s", bag, slot, CONTAINER_IDS[id])
        end
    end)
    NS.Print(string.format("|cff69ccf0=== Openable Containers (#1290): %d ===|r", #found))
    for i = 1, math.min(10, #found) do NS.Print("  " .. found[i]) end
end

-- #1291 Enemy Healer Marker
function GP:RecordEnemySpell(unit, spellName)
    if not (unit and UnitExists(unit) and UnitIsPlayer(unit) and UnitCanAttack("player", unit)) then return end
    if type(spellName) ~= "string" then return end
    if HEAL_SPELLS[string.lower(spellName)] then
        local nm = NS.Readable(UnitName(unit))
        if nm and not enemyHealers[nm] then
            enemyHealers[nm] = true
            if NS.Alerts then NS.Alerts:ShowToast("|cffff55aaENEMY HEALER SPOTTED: " .. nm .. "!|r", 3.5) end
        end
    end
end

function GP:CheckTargetHealerMark()
    if UnitExists("target") and UnitIsPlayer("target") and UnitCanAttack("player", "target") then
        local nm = NS.Readable(UnitName("target"))
        if nm and enemyHealers[nm] and NS.Alerts then
            NS.Alerts:ShowToast("|cffff55aa[HEALER] " .. nm .. " — CS heals!|r", 2.0)
        end
    end
end

-- #1292 Ice Block Cancel-Safety Countdown Ring (VRKMageIBRing)
function GP:BuildIBRing()
    if self.ibRing then return end
    local f = CreateFrame("Frame", "VRKMageIBRing", UIParent, "BackdropTemplate")
    f:SetSize(56, 56); f:SetPoint("CENTER", UIParent, "CENTER", 0, 48)
    f:SetClampedToScreen(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.05, 0.14, 0.25, 0.85); f:SetBackdropBorderColor(0.30, 0.85, 1.0, 0.95)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "ibRingPos") end end)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("CENTER"); self.ibText = t
    f:Hide(); self.ibRing = f
end

function GP:UpdateIBRing(buffs)
    if not self.ibRing then self:BuildIBRing() end
    local ib = buffs and buffs["ice block"]
    if ib and type(ib.expire) == "number" and ib.expire > GetTime() then
        local rem = ib.expire - GetTime()
        local elapsed = 10 - rem
        if elapsed < 2.0 then
            self.ibRing:SetBackdropBorderColor(1.0, 0.25, 0.25, 1.0)
            self.ibText:SetText(string.format("|cffff4444%.1f|r", rem))
        else
            local safe = NS.IsSpellReady("Blink") or NS.IsSpellReady("Frost Nova")
            self.ibRing:SetBackdropBorderColor(safe and 0.2 or 1.0, safe and 1.0 or 0.8, 0.3, 1.0)
            self.ibText:SetText(string.format("%s%.1f|r", safe and "|cff33ff99" or "|cffffcc33", rem))
        end
        self.ibRing:Show()
    elseif VRKMageDB and not VRKMageDB.locked then
        self.ibText:SetText("IB"); self.ibRing:Show()
    else
        self.ibRing:Hide()
    end
end

-- #1293 Blink Facing / Rooted Warning
function GP:CheckRootedBlinkHint(debuffs)
    if type(debuffs) ~= "table" then return end
    local rooted = debuffs["frost nova"] or debuffs["entangling roots"] or debuffs["hamstring"] or debuffs["cheap shot"] or debuffs["kidney shot"]
    local now = GetTime()
    if rooted and NS.IsSpellReady("Blink") and (now - lastBlinkWarn) >= 8 then
        lastBlinkWarn = now
        if NS.Alerts then NS.Alerts:ShowToast("|cff33ddffROOT/STUN — Check facing & BLINK!|r", 2.0) end
    end
end

-- #1294 Live DR Bar (VRKMageDRBar)
function GP:RecordDR(kind)
    local now = GetTime()
    if (drState[kind] or 0) < now then drStacks[kind] = 0 end
    drStacks[kind] = math.min(3, (drStacks[kind] or 0) + 1)
    drState[kind] = now + 15
end

function GP:BuildDRBar()
    if self.drBar then return end
    local f = CreateFrame("Frame", "VRKMageDRBar", UIParent, "BackdropTemplate")
    f:SetSize(160, 20); f:SetPoint("RIGHT", UIParent, "RIGHT", -16, 40)
    f:SetClampedToScreen(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(0.08, 0.04, 0.12, 0.85); f:SetBackdropBorderColor(0.82, 0.40, 1.0, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "drBarPos") end end)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); self.drText = t
    f:Hide(); self.drBar = f
end

function GP:UpdateDRBar()
    if not self.drBar then self:BuildDRBar() end
    local now = GetTime()
    local pr = math.max(0, (drState.poly or 0) - now)
    local rr = math.max(0, (drState.root or 0) - now)
    if pr > 0 or rr > 0 then
        self.drText:SetText(string.format("DR Poly:%d(%.0fs) Root:%d(%.0fs)", drStacks.poly or 0, pr, drStacks.root or 0, rr))
        self.drBar:Show()
    elseif VRKMageDB and not VRKMageDB.locked then
        self.drText:SetText("DR Tracker (Drag)"); self.drBar:Show()
    else
        self.drBar:Hide()
    end
end

-- #1295 WSG Flag Carrier Helper
function GP:CheckWSGFlagHint()
    if not self:IsPvPInstance() then return end
    local zone = string.lower(NS.Readable(GetRealZoneText and GetRealZoneText()) or "")
    if not string.find(zone, "warsong", 1, true) then return end
    if UnitExists("target") and UnitCanAttack("player", "target") then
        local hasFAP = NS.GetItemCountSafe(5634) > 0
        if hasFAP and NS.Alerts and (GetTime() - lastKickWindow) > 60 then
            lastKickWindow = GetTime()
            NS.Print("|cff69ccf0[WSG #1295]|r FAP ready (" .. NS.GetItemCountSafe(5634) .. ") — save for EFC push!")
        end
    end
end

-- #1296 Anti-Fake-Cast Interrupt Indicator (>65% cast progress)
function GP:CheckOptimalKickWindow()
    if not (UnitExists("target") and UnitCanAttack("player", "target") and UnitCastingInfo) then return end
    local ok, nm, _, _, sMS, eMS, _, _, notInt = pcall(UnitCastingInfo, "target")
    if not ok or NS.Readable(notInt) == true then return end
    nm, sMS, eMS = NS.Readable(nm), NS.Readable(sMS), NS.Readable(eMS)
    if type(nm) ~= "string" or type(sMS) ~= "number" or type(eMS) ~= "number" or eMS <= sMS then return end
    local pct = ((GetTime() * 1000) - sMS) / (eMS - sMS)
    if pct >= 0.65 and pct <= 0.95 and NS.IsSpellReady("Counterspell") and (GetTime() - lastKickWindow) >= 2.5 then
        lastKickWindow = GetTime()
        if NS.Alerts then NS.Alerts:ShowToast("|cffff22ffKICK NOW (" .. math.floor(pct * 100) .. "%) " .. nm .. "!|r", 1.2) end
    end
end

-- #1297 PvP Consumable Quick Bar (VRKMagePvPBar)
function GP:BuildPvPBar()
    if self.pvpBar then return end
    local f = CreateFrame("Frame", "VRKMagePvPBar", UIParent, "BackdropTemplate")
    f:SetSize(230, 22); f:SetPoint("RIGHT", UIParent, "RIGHT", -16, 12)
    f:SetClampedToScreen(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(0.10, 0.05, 0.06, 0.85); f:SetBackdropBorderColor(0.95, 0.35, 0.35, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "pvpBarPos") end end)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); self.pvpText = t
    f:Hide(); self.pvpBar = f
end

function GP:UpdatePvPBar()
    if not self.pvpBar then self:BuildPvPBar() end
    local cfg = VRKMageDB or {}
    if not cfg.showPvPBar and cfg.locked then self.pvpBar:Hide(); return end
    local parts = {}
    for i = 1, #PVP_ITEMS do
        local it = PVP_ITEMS[i]
        local c = NS.GetItemCountSafe(it.id)
        local s, d = NS.GetItemCooldownSafe(it.id)
        local rem = (d > 1.5) and math.ceil((s + d) - GetTime()) or 0
        parts[#parts + 1] = string.format("%s:%d%s", it.label, c, rem > 0 and ("(" .. rem .. ")") or "")
    end
    self.pvpText:SetText(table.concat(parts, " "))
    if cfg.showPvPBar or not cfg.locked then self.pvpBar:Show() else self.pvpBar:Hide() end
end

-- #1298 Duelist Quick-Card Modal
function GP:ShowDuelCard(challenger)
    if not self.duelCard then
        local f = CreateFrame("Frame", "VRKMageDuelCard", UIParent, "BackdropTemplate")
        f:SetSize(250, 82); f:SetPoint("TOP", UIParent, "TOP", 0, -110)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        f:SetBackdropColor(0.10, 0.04, 0.08, 0.94); f:SetBackdropBorderColor(1.0, 0.45, 0.25, 0.95)
        local cls = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cls:SetPoint("TOPRIGHT", -2, -2)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t:SetPoint("TOPLEFT", 10, -10); t:SetPoint("BOTTOMRIGHT", -10, 10); t:SetJustifyH("LEFT"); t:SetJustifyV("TOP")
        f.txt = t; f:Hide(); self.duelCard = f
    end
    local cf, lvl = "?", "?"
    if UnitExists("target") and UnitIsPlayer("target") then
        local _, c = UnitClass("target"); cf = NS.Readable(c) or "?"
        lvl = tostring(NS.Readable(UnitLevel("target")) or "?")
    end
    self.duelCard.txt:SetText(string.format("|cffff8844Duel: %s|r\nClass: %s | Lv: %s\nTip: Fake cast vs CS, Blink CC!", tostring(challenger), cf, lvl))
    self.duelCard:Show()
    C_Timer.After(12, function() if self.duelCard then self.duelCard:Hide() end end)
end

-- #1300 BG Graveyard Spirit-Wave Timer
function GP:OnPlayerDeadInBG()
    if self:IsPvPInstance() then
        bgDeathWaveStart = GetTime()
        NS.Print("|cffffcc33[BG Rez Wave #1300]|r Next ~30s graveyard spirit wave countdown started.")
    end
end

function GP:GetBGWaveRemaining()
    if bgDeathWaveStart <= 0 or not self:IsPvPInstance() then return 0 end
    local elapsed = (GetTime() - bgDeathWaveStart) % 30
    return math.ceil(30 - elapsed)
end

function GP:OnSlowTick(buffs, debuffs)
    self:CheckContextGearSet()
    self:UpdateIBRing(buffs)
    self:CheckRootedBlinkHint(debuffs)
    self:UpdateDRBar()
    self:UpdatePvPBar()
    self:CheckOptimalKickWindow()
end

function GP:Init()
    self:BuildIBRing()
    self:BuildDRBar()
    self:BuildPvPBar()
    self:HookDETooltip()
    self:SaveCrossCharSnapshot()
end
