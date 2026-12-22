local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================================
-- AHSuitePro.lua — Advanced AH Intelligence Suite for VRK_Mage (#1–#70)
-- Provides:
--   * Tabbed flat dark-arcane Pro window (Budget Cart, Flip & DE, Mats & ROI,
--     Ignored & Pins, My Auctions) matching NS.UITheme!
--   * Bloodvine 3pc awareness, Reagent NPC-price guard, -% vs Avg / SPIKE!
--   * External Auctionator / TSM lookup helper, CSV Export, Guild Deal Share
--   * Auto-compact price stats, freshness badge, Alt 2H watch (Vraku Pala)
-- Secret-value safe (NS.Readable), zero COMBAT_LOG_EVENT_UNFILTERED.
-- ============================================================================
local AHP = {}
NS.AHSuitePro = AHP

local REAGENT_NPC_COPPER = {
    [17031] = 1000, -- Rune of Teleportation (10s)
    [17032] = 2000, -- Rune of Portals (20s)
    [17020] = 1000, -- Arcane Powder (10s)
    [17056] = 10,   -- Light Feather (approx)
}

local BLOODVINE_SET = { [19682] = true, [19683] = true, [19684] = true }

local RAID_MATS = {
    { id = 19726, name = "Bloodvine",               note = "Bloodvine 3pc BiS set" },
    { id = 14342, name = "Mooncloth",               note = "Robe/Bag Tailoring CD" },
    { id = 13468, name = "Black Lotus",             note = "Flask of Supreme Power" },
    { id = 14047, name = "Runecloth",               note = "Bolts / Rep" },
    { id = 16203, name = "Greater Eternal Essence", note = "Enchants (+30 SP)" },
    { id = 14344, name = "Large Brilliant Shard",   note = "Enchants / Oils" },
    { id = 11176, name = "Dream Dust",              note = "Wizard Oils / Enchants" },
    { id = 13466, name = "Plaguebloom",             note = "Elixirs" },
    { id = 13465, name = "Mountain Silversage",     note = "Flask / Greater Arcane" },
    { id = 13463, name = "Dreamfoil",               note = "Flask / Fire Prot" },
}

local function Fmt(c)
    if NS.GearAdvisor and NS.GearAdvisor.FormatPrice then return NS.GearAdvisor:FormatPrice(c) end
    local g, s = math.floor((c or 0) / 10000), math.floor(((c or 0) % 10000) / 100)
    return g > 0 and (g .. "g " .. s .. "s") or (s .. "s")
end

-- #61 Optional external Auctionator / TSM price lookup
function AHP:GetExternalPrice(itemID)
    if not itemID then return nil end
    if Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.GetAuctionPriceByItemID then
        local ok, p = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, ADDON_NAME, itemID)
        if ok and type(NS.Readable(p)) == "number" and p > 0 then return p, "Atr" end
    end
    if TSM_API and TSM_API.GetCustomPriceValue and TSM_API.ToItemString then
        local okS, str = pcall(TSM_API.ToItemString, "item:" .. itemID)
        if okS and str then
            local okP, p = pcall(TSM_API.GetCustomPriceValue, "dbmarket", str)
            if okP and type(NS.Readable(p)) == "number" and p > 0 then return p, "TSM" end
        end
    end
    return nil
end

-- #36 Reagent NPC cheaper check + #21/#22 vs Avg delta + #18 Bloodvine set check
function AHP:GetTooltipInsights(itemID, price)
    local out = {}
    if not itemID then return out end
    if BLOODVINE_SET[itemID] then
        out[#out + 1] = "|cffffd233[Bloodvine 3pc Set]|r +2% Spell Crit w/ 3 pieces!"
    end
    local npc = REAGENT_NPC_COPPER[itemID]
    if npc and price and price > npc then
        out[#out + 1] = "|cffff4444NPC CHEAPER!|r Reagent vendor sells for " .. Fmt(npc)
    end
    local ps = VRKMageDB and VRKMageDB.ahPriceStats and VRKMageDB.ahPriceStats[itemID]
    if ps and ps.cnt and ps.cnt >= 2 and price and price > 0 then
        local avg = ps.sum / ps.cnt
        local pctDiff = ((price - avg) / math.max(1, avg)) * 100
        if pctDiff <= -25 then
            out[#out + 1] = string.format("|cff22ff66DEAL: %.0f%% below avg!|r", math.abs(pctDiff))
        elseif pctDiff >= 60 then
            out[#out + 1] = string.format("|cffff5555PRICE SPIKE: +%.0f%% above avg — avoid!|r", pctDiff)
        end
    end
    local extP, extSrc = self:GetExternalPrice(itemID)
    if extP then
        out[#out + 1] = string.format("|cff88bbff%s Market:|r %s", extSrc, Fmt(extP))
    end
    return out
end

-- #30 Budget Cart helpers (Alt+Click any AH row!)
function AHP:AddToCart(entry)
    if not entry or not entry.itemID then return end
    VRKMageDB = VRKMageDB or {}
    VRKMageDB.ahCart = VRKMageDB.ahCart or {}
    VRKMageDB.ahCart[entry.itemID] = { id = entry.itemID, name = entry.name or "?", price = entry.price or 0, link = entry.link }
    NS.Print("|cff69ccf0[AH Cart]|r Added " .. (entry.link or entry.name or "item") .. " (" .. Fmt(entry.price or 0) .. ")")
    if self.frame and self.frame:IsShown() then self:SelectTab(self.activeTab or "CART") end
end

-- #45 Pin / Star Favorite helper (Ctrl+Click any AH row!)
function AHP:TogglePin(entry)
    if not entry or not entry.itemID then return end
    VRKMageDB = VRKMageDB or {}
    VRKMageDB.ahPins = VRKMageDB.ahPins or {}
    if VRKMageDB.ahPins[entry.itemID] then
        VRKMageDB.ahPins[entry.itemID] = nil
        NS.Print("|cff888899[AH Pin]|r Unpinned " .. (entry.link or entry.name or "item"))
    else
        VRKMageDB.ahPins[entry.itemID] = { id = entry.itemID, name = entry.name or "?", price = entry.price or 0 }
        NS.Print("|cffffd233[AH Pin]|r Starred " .. (entry.link or entry.name or "item"))
    end
    if self.frame and self.frame:IsShown() then self:SelectTab(self.activeTab or "PINS") end
end

-- #70 Scan Freshness String
function AHP:GetFreshnessText()
    local meta = VRKMageDB and VRKMageDB.ahUpgradeMeta
    if not meta or not meta.time or meta.time == "" then return "|cff888899Never scanned|r" end
    return "|cff33ff99Last: " .. tostring(meta.time) .. " (" .. tostring(meta.totalSeen or meta.scanned or 0) .. " seen)|r"
end

-- #68 Compact oversized ahPriceStats safely
function AHP:CompactPriceStats()
    if not (VRKMageDB and VRKMageDB.ahPriceStats) then return end
    local cnt = 0
    for _ in pairs(VRKMageDB.ahPriceStats) do cnt = cnt + 1 end
    if cnt > 600 then
        local trimmed = 0
        for id, ps in pairs(VRKMageDB.ahPriceStats) do
            if ps.cnt and ps.cnt <= 1 then
                VRKMageDB.ahPriceStats[id] = nil
                trimmed = trimmed + 1
                if (cnt - trimmed) <= 450 then break end
            end
        end
    end
end

-- #66 CSV Export Modal
function AHP:OpenCSVExport()
    if not self.csvFrame then
        local UI = NS.UITheme
        local f = CreateFrame("Frame", "VRKMageAHCSVFrame", UIParent, "BackdropTemplate")
        f:SetSize(460, 220); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        UI.SkinWindow(f, "AH Price History — CSV Export", "Press Ctrl+C to copy for Excel / Google Sheets", { headerH = 40 })
        local eb = CreateFrame("EditBox", nil, f)
        eb:SetMultiLine(true); eb:SetAutoFocus(true); eb:SetFontObject("ChatFontSmall")
        eb:SetPoint("TOPLEFT", 14, -50); eb:SetPoint("BOTTOMRIGHT", -14, 14)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        UI.AddResizeGrip(f, 360, 160, 920, 700)
        f.box = eb; self.csvFrame = f
    end
    local lines = { "ItemID,MinCopper,AvgCopper,MaxCopper,Samples" }
    local stats = (VRKMageDB and VRKMageDB.ahPriceStats) or {}
    local n = 0
    for id, ps in pairs(stats) do
        n = n + 1
        if n > 80 then break end
        lines[#lines + 1] = string.format("%d,%d,%d,%d,%d", id, ps.min or 0, math.floor((ps.sum or 0) / math.max(1, ps.cnt or 1)), ps.max or 0, ps.cnt or 0)
    end
    self.csvFrame.box:SetText(table.concat(lines, "\n"))
    self.csvFrame:Show(); self.csvFrame.box:HighlightText()
end

-- #52 Manual Guild Share of Best Deal
function AHP:ShareBestDealToGuild()
    local cache = VRKMageDB and VRKMageDB.ahUpgradeCache
    if not cache or #cache == 0 then
        NS.Print("|cffffaa33[AH Share]|r Scan AH first to find a best deal!")
        return
    end
    local best = cache[1]
    local msg = string.format("[VRK_Mage AH] Best %s: %s (%s) — %s",
        NS.GetActiveSpec(), best.link or best.name or "?",
        best.kind == "GEAR" and string.format("+%.0f%%", best.pct or 0) or (best.tag or ""),
        Fmt(best.price or 0))
    if IsInGuild and IsInGuild() and SendChatMessage then
        pcall(SendChatMessage, msg, "GUILD")
    else
        NS.Print(msg)
    end
end

function AHP:SelectTab(key)
    self.activeTab = key
    if not self.frame then return end
    for k, btn in pairs(self.tabBtns) do btn:SetActive(k == key) end

    local lines = {}
    local totalCart = 0
    local restoreList = {}

    if key == "CART" then
        lines[#lines + 1] = "|cffffd233=== Budget Cart (Alt+Click any AH row to add) ===|r"
        local cart = (VRKMageDB and VRKMageDB.ahCart) or {}
        for id, item in pairs(cart) do
            totalCart = totalCart + (item.price or 0)
            lines[#lines + 1] = string.format("  • %s — |cffffd233%s|r", item.link or item.name or ("item:" .. id), Fmt(item.price or 0))
            restoreList[#restoreList + 1] = { id = id, name = item.name, kind = "CART" }
        end
        if totalCart == 0 then lines[#lines + 1] = "  |cff888899Cart is empty. Alt+Click any recommendation row in VRK Upgrades!|r" end
        local bag = (GetMoney and NS.Readable(GetMoney())) or 0
        local color = (totalCart > bag) and "|cffff5555" or "|cff33ff99"
        lines[#lines + 1] = " "
        lines[#lines + 1] = string.format("  Total Cart: %s%s|r  |  Bag Gold: |cffffd233%s|r", color, Fmt(totalCart), Fmt(bag))

    elseif key == "FLIP" then
        lines[#lines + 1] = "|cff33ff99=== Flips, Deals & Price Memory (#25/#26) ===|r"
        local stats = (VRKMageDB and VRKMageDB.ahPriceStats) or {}
        local hist = (VRKMageDB and VRKMageDB.ahPriceHistory) or {}
        local shown = 0
        for id, ps in pairs(stats) do
            if ps.cnt and ps.cnt >= 2 then
                local avg = ps.sum / ps.cnt
                local low = hist[id] or ps.min
                if low and low <= avg * 0.72 then
                    local nm = (C_Item and C_Item.GetItemInfo and select(1, pcall(C_Item.GetItemInfo, id))) or ("Item #" .. id)
                    lines[#lines + 1] = string.format("  |cff22ff66-%.0f%%|r %s  |  Low: %s  (Avg: %s)",
                        ((avg - low) / avg) * 100, tostring(nm), Fmt(low), Fmt(avg))
                    shown = shown + 1
                    if shown >= 10 then break end
                end
            end
        end
        if shown == 0 then lines[#lines + 1] = "  |cff888899Scan AH a few times to build min/avg flip history!|r" end
        lines[#lines + 1] = " "
        lines[#lines + 1] = "|cff88bbffTip:|r Rows marked |cff33ff99FREE$|r in VRK Upgrades are cheaper than vendor sell price!"

    elseif key == "MATS" then
        lines[#lines + 1] = "|cffffd233=== Raid Mats & Bulk Reagents (#34/#35/#37/#38) ===|r"
        local hist = (VRKMageDB and VRKMageDB.ahPriceHistory) or {}
        for i = 1, #RAID_MATS do
            local m = RAID_MATS[i]
            local p = hist[m.id] or self:GetExternalPrice(m.id)
            lines[#lines + 1] = string.format("  • %-24s %s  |cff888899(%s)|r",
                m.name, p and ("|cff33ff99" .. Fmt(p) .. "|r") or "|cff777788-|r", m.note)
        end
        lines[#lines + 1] = " "
        lines[#lines + 1] = "|cff69ccf0Bulk Port Buy (NPC):|r 20 TP (2g) + 20 Port (4g) + 40 Powder (4g) = |cffffd23310g|r"
        lines[#lines + 1] = "|cffcc88ffROI Tip:|r Major Mana Pot > Superior > Greater (MP/s). Superior/Brilliant Oil > Lesser."

    elseif key == "PINS" then
        lines[#lines + 1] = "|cffffd233=== Starred Favorites & Ignored Manager (#45/#46) ===|r"
        local pins = (VRKMageDB and VRKMageDB.ahPins) or {}
        local pCnt = 0
        for id, p in pairs(pins) do
            pCnt = pCnt + 1
            lines[#lines + 1] = string.format("  |cffffd233★|r %s (%s)", p.name or ("#" .. id), Fmt(p.price or 0))
            restoreList[#restoreList + 1] = { id = id, name = p.name, kind = "PIN" }
        end
        if pCnt == 0 then lines[#lines + 1] = "  |cff888899No starred items yet (Ctrl+Click any AH row to pin).|r" end
        lines[#lines + 1] = " "
        local ign = (VRKMageDB and VRKMageDB.ahIgnoreList) or {}
        local iCnt = 0
        for id in pairs(ign) do
            iCnt = iCnt + 1
            lines[#lines + 1] = string.format("  |cffff6666[IGN]|r Item ID: %s", tostring(id))
            restoreList[#restoreList + 1] = { id = id, name = "#" .. id, kind = "IGN" }
        end
        if iCnt == 0 then lines[#lines + 1] = "  |cff888899No ignored items (Right-Click any AH row to hide).|r" end

    elseif key == "OWNED" then
        lines[#lines + 1] = "|cff69ccf0=== My Auctions & Alt Watch (#52–#59) ===|r"
        if C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions then
            local ok, n = pcall(C_AuctionHouse.GetNumOwnedAuctions)
            n = ok and NS.Readable(n) or 0
            local pending, expSoon = 0, 0
            for i = 1, math.min(50, (type(n) == "number" and n or 0)) do
                local okI, info = pcall(C_AuctionHouse.GetOwnedAuctionInfo, i)
                if okI and type(info) == "table" then
                    local bo = NS.Readable(info.buyoutAmount) or 0
                    local tl = NS.Readable(info.timeLeftSeconds) or 99999
                    pending = pending + bo
                    if tl < 7200 then expSoon = expSoon + 1 end
                end
            end
            lines[#lines + 1] = string.format("  Active Auctions: |cffffd233%d|r  |  Pending Gold: |cff33ff99%s|r  |  Expiring <2h: %s%d|r",
                n, Fmt(pending), expSoon > 0 and "|cffffaa33" or "|cff33ff99", expSoon)
        else
            lines[#lines + 1] = "  |cff888899Open the Auction House to inspect your active auctions.|r"
        end
        lines[#lines + 1] = " "
        lines[#lines + 1] = "|cffffcc33Alt Watch (Vraku Pala):|r Slow 2H Weapons w/ STR/STA/INT — mail candidates!"
    end

    self.bodyText:SetText(table.concat(lines, "\n"))
    if self.freshLbl then self.freshLbl:SetText(self:GetFreshnessText()) end
    -- Show clear/restore buttons for first 4 entries
    for i = 1, #self.actBtns do
        local b = self.actBtns[i]
        local entry = restoreList[i]
        if entry then
            b.entry = entry
            b:SetText((entry.kind == "IGN" and "Restore " or "Remove ") .. tostring(entry.name or entry.id))
            b:Show()
        else
            b.entry = nil
            b:Hide()
        end
    end
end

function AHP:Toggle()
    if not self.frame then
        local UI = NS.UITheme
        local f = CreateFrame("Frame", "VRKMageAHProFrame", UIParent, "BackdropTemplate")
        local initW = (VRKMageDB and tonumber(VRKMageDB.ahProW)) or 560
        local initH = (VRKMageDB and tonumber(VRKMageDB.ahProH)) or 420
        f:SetSize(initW, initH); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if UISpecialFrames then
            local ok = false
            for i = 1, #UISpecialFrames do if UISpecialFrames[i] == "VRKMageAHProFrame" then ok = true end end
            if not ok then table.insert(UISpecialFrames, "VRKMageAHProFrame") end
        end

        UI.SkinWindow(f, "|cff69ccf0VRK AH Pro|r |cffffd233Intelligence Suite|r", "Budget Cart • Flips & DE • Raid Mats • Pins/Ignore • My Auctions", { headerH = 44, footerH = 38 })

        self.tabBtns = {}
        local tabList = {}
        local tabs = {
            { "CART",  "Cart" },
            { "FLIP",  "Flip & DE" },
            { "MATS",  "Mats & ROI" },
            { "PINS",  "Pins / Ign" },
            { "OWNED", "My Auctions" },
        }
        local tx = 14
        for i = 1, #tabs do
            local td = tabs[i]
            local b = UI.CreateFlatButton(f, 102, 24, td[2], function() AHP:SelectTab(td[1]) end, false)
            b:SetPoint("TOPLEFT", tx, -52)
            self.tabBtns[td[1]] = b
            tabList[i] = b
            tx = tx + 107
        end

        local card = CreateFrame("Frame", nil, f, "BackdropTemplate")
        card:SetPoint("TOPLEFT", 14, -84); card:SetPoint("BOTTOMRIGHT", -14, 72)
        UI.SetFlatBorder(card, 0.07, 0.065, 0.13, 0.94, 0.28, 0.25, 0.48, 0.80)
        local txt = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("TOPLEFT", 12, -10); txt:SetPoint("BOTTOMRIGHT", -12, 10)
        txt:SetJustifyH("LEFT"); txt:SetJustifyV("TOP"); txt:SetSpacing(4)
        self.bodyText = txt

        -- Inline restore/remove action buttons
        self.actBtns = {}
        for i = 1, 4 do
            local ab = UI.CreateFlatButton(f, 128, 20, "", function(sb)
                local e = sb.entry; if not e or not VRKMageDB then return end
                if e.kind == "IGN" and VRKMageDB.ahIgnoreList then VRKMageDB.ahIgnoreList[e.id] = nil
                elseif e.kind == "PIN" and VRKMageDB.ahPins then VRKMageDB.ahPins[e.id] = nil
                elseif e.kind == "CART" and VRKMageDB.ahCart then VRKMageDB.ahCart[e.id] = nil end
                AHP:SelectTab(AHP.activeTab)
            end, false)
            ab:SetPoint("BOTTOMLEFT", 14 + (i - 1) * 134, 46)
            ab:Hide()
            self.actBtns[i] = ab
        end

        -- Footer buttons
        local csvB = UI.CreateFlatButton(f.vrkFooter, 98, 22, "CSV Export", function() AHP:OpenCSVExport() end, false)
        csvB:SetPoint("LEFT", 14, 0)
        local guildB = UI.CreateFlatButton(f.vrkFooter, 118, 22, "Share to Guild", function() AHP:ShareBestDealToGuild() end, true)
        guildB:SetPoint("LEFT", csvB, "RIGHT", 6, 0)
        local clrB = UI.CreateFlatButton(f.vrkFooter, 92, 22, "Clear Cart", function()
            if VRKMageDB then VRKMageDB.ahCart = {} end
            AHP:SelectTab("CART")
        end, false)
        clrB:SetPoint("LEFT", guildB, "RIGHT", 6, 0)
        local fresh = f.vrkFooter:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fresh:SetPoint("RIGHT", -22, 0); self.freshLbl = fresh

        local function ReflowPro()
            local w = f:GetWidth() or 560
            local usable = math.max(460, w - 28)
            local gap = 5
            local bw = math.floor((usable - gap * (#tabList - 1)) / #tabList)
            for i = 1, #tabList do
                tabList[i]:SetWidth(bw)
                tabList[i]:ClearAllPoints()
                tabList[i]:SetPoint("TOPLEFT", 14 + (i - 1) * (bw + gap), -52)
            end
        end
        f:SetScript("OnSizeChanged", ReflowPro)
        UI.AddResizeGrip(f, 520, 320, 1040, 820, function()
            if VRKMageDB then
                VRKMageDB.ahProW = math.floor(f:GetWidth() + 0.5)
                VRKMageDB.ahProH = math.floor(f:GetHeight() + 0.5)
            end
            ReflowPro()
        end)
        ReflowPro()

        self.frame = f
        f:Hide()
    end

    if self.frame:IsShown() then self.frame:Hide()
    else self:SelectTab(self.activeTab or "CART"); self.frame:Show() end
end

function AHP:Init()
    if self.initialized then return end
    self.initialized = true
    self:CompactPriceStats()
end
