local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================================
-- CharGearPlanner.lua — Character-Sheet Style Interactive Gear Planner
-- Looks like your Character Sheet (slots left/right/bottom + 3D model!).
-- Click ANY slot -> Right panel shows:
--   * Currently equipped item & Recommended Enchant (level-aware + Lv60)
--   * 4–8 Ranked Upgrades (6–8 for Rings & Trinkets!)
--   * Drop source (Dungeon/Boss/Quest) OR Crafting + Recipe source!
--   * Live AH scanned price (from VRKMageDB.ahPriceHistory) & 1-click AH button
--   * [EQ] / [OWN] detection + real GameTooltip on hover!
-- ============================================================================
local CP = {}
NS.CharGearPlanner = CP

local SLOT_ENCHANT_TIP = {
    [1]  = { lvl = "None (Lv60: Arcanum of Focus +8 SP)", max = "Arcanum of Focus (+8 SP)" },
    [2]  = { lvl = "None (Lv60: Enchant Necklace +6 SP)", max = "Enchant Necklace - Spell Power (+6 SP)" },
    [3]  = { lvl = "None (Lv60: Zandalar Signet of Mojo)", max = "Zandalar Signet of Mojo" },
    [15] = { lvl = "+5 All Resist / +3 Agility", max = "Subtlety (-2% Threat — MUST for Arcane/Fire!)" },
    [5]  = { lvl = "+50 Mana / +3 Stats", max = "Mystic Rugged Armor Kit (+6 SP, +40 Armor)" },
    [9]  = { lvl = "+5 Intellect", max = "Greater Spellpower (+16 SP) / +7 Int" },
    [10] = { lvl = "+10 SP / Riding / +5 Int", max = "Arcane Power / +20 Fire / +20 Frost" },
    [6]  = { lvl = "Armor Kit (no classic enchant)", max = "None (check Forever belt tinker)" },
    [7]  = { lvl = "None (Lv60: Arcanum of Focus +8 SP)", max = "Arcanum of Focus (+8 SP)" },
    [8]  = { lvl = "Minor Speed (HUGE leveling QoL!)", max = "Mystic Rugged Armor Kit (+6 SP) / Minor Speed" },
    [11] = { lvl = "No classic ring enchant", max = "Check Forever Enchanting" },
    [12] = { lvl = "No classic ring enchant", max = "Check Forever Enchanting" },
    [13] = { lvl = "No trinket enchant", max = "On-use SP/Haste trinket window" },
    [14] = { lvl = "No trinket enchant", max = "On-use SP/Haste trinket window" },
    [16] = { lvl = "+22 Intellect / Lesser SP", max = "1H: +30 SP / Revelation | 2H: Spellblasting" },
    [17] = { lvl = "No off-hand enchant", max = "Pair w/ 1H +30 SP" },
    [18] = { lvl = "No wand enchant", max = "Highest DPS + Int/SP wand" },
}

-- Comprehensive ranked database: 4+ per armor/weapon slot, 6–8 for Rings & Trinkets!
-- Fields: id, name, req, src, recipe (optional)
local SLOT_DB = {
    [1] = { -- HEAD (5 ranked)
        { id = 7720,  name = "Whitemane's Chapeau",   req = 39, src = "SM Cathedral — High Inquisitor Whitemane" },
        { id = 10041, name = "Dreamweave Circlet",    req = 45, src = "Tailoring (245) — Crafted", recipe = "Pattern: World Drop / AH (Lv45)" },
        { id = 10504, name = "Green Lens",            req = 45, src = "Engineering (245) — Crafted", recipe = "Schematic: Engineer Trainer" },
        { id = 22267, name = "Spellweaver's Turban",  req = 60, src = "UBRS — Warchief Rend Blackhand (+2% Hit!)" },
        { id = 18526, name = "Crown of the Ogre King",req = 58, src = "DM:North — Tribute Chest" },
        { id = 19375, name = "Mish'undare",           req = 60, src = "BWL — Nefarian (Raid BiS)" },
    },
    [2] = { -- NECK (4 ranked)
        { id = 7722,  name = "Triune Amulet",         req = 39, src = "SM Cathedral — High Inquisitor Whitemane" },
        { id = 13084, name = "Pulsating Crystalline", req = 44, src = "World Drop / AH (BoE)" },
        { id = 12103, name = "Star of Mystaria",      req = 58, src = "Strat Live — Balnazzar (+1% Hit!)" },
        { id = 18814, name = "Choker of the Fire Lord",req= 60, src = "Molten Core — Ragnaros (Raid BiS)" },
    },
    [3] = { -- SHOULDER (5 ranked)
        { id = 4197,  name = "Berylline Pads",        req = 25, src = "World Drop / AH (BoE)" },
        { id = 12998, name = "Magician's Mantle",     req = 27, src = "World Drop / AH (BoE)" },
        { id = 11782, name = "Boreal Mantle",         req = 52, src = "BRD — Bael'Gar (Frost/SP)" },
        { id = 14633, name = "Necropile Mantle",      req = 56, src = "Scholomance — Gandling" },
        { id = 19370, name = "Mantle of Blackwing Cabal", req = 60, src = "BWL — Razorgore (Raid BiS)" },
    },
    [15] = { -- CLOAK (5 ranked)
        { id = 5200,  name = "Cape of the Brotherhood",req= 17, src = "Deadmines — Edwin VanCleef" },
        { id = 4327,  name = "Spidersilk Drape",      req = 22, src = "Tailoring (125) — Crafted", recipe = "Pattern: Tailoring Trainer" },
        { id = 11623, name = "Spritecaster Cape",     req = 49, src = "BRD — Houndmaster Grebmar" },
        { id = 13386, name = "Archivist Cape",        req = 56, src = "Strat Live — Archivist Galford" },
        { id = 18689, name = "Phantasmal Cloak",      req = 57, src = "Scholomance — Darkmaster Gandling" },
    },
    [5] = { -- CHEST (6 ranked)
        { id = 6324,  name = "Robes of Arugal",       req = 24, src = "SFK — Archmage Arugal" },
        { id = 7711,  name = "Robe of Doan",          req = 34, src = "SM Library — Arcanist Doan" },
        { id = 7054,  name = "Robe of Power",         req = 33, src = "Tailoring (190) — Crafted", recipe = "Pattern: World Drop / AH" },
        { id = 10021, name = "Dreamweave Vest",       req = 40, src = "Tailoring (225) — Crafted", recipe = "Pattern: Tailoring Trainer" },
        { id = 19682, name = "Bloodvine Vest",        req = 60, src = "Tailoring (300) / AH (+2% Hit!)", recipe = "Pattern: ZG Rep (Zandalar Honored)" },
        { id = 14152, name = "Robe of the Archmage",  req = 57, src = "Tailoring (300) — BoP", recipe = "Pattern: LBRS — Firebrand Pyromancer" },
    },
    [9] = { -- WRIST (4 ranked)
        { id = 11766, name = "Flameweave Cuffs",      req = 52, src = "BRD — Lord Incendius" },
        { id = 18497, name = "Sublime Wristguards",   req = 56, src = "DM:North — Guard Slip'kik" },
        { id = 16683, name = "Magister's Bindings",   req = 55, src = "UBRS / Strat Trash (BoE/AH)" },
        { id = 19374, name = "Bracers of Arcane Acc.",req = 60, src = "BWL — Broodlord Lashlayer (+1% Hit!)" },
    },
    [10] = { -- HANDS (5 ranked)
        { id = 4331,  name = "Gold-flecked Gloves",   req = 27, src = "RFK / World Drop / AH" },
        { id = 10003, name = "Black Mageweave Gloves",req = 35, src = "Tailoring (215) — Crafted", recipe = "Pattern: Tailoring Trainer" },
        { id = 10019, name = "Dreamweave Gloves",     req = 40, src = "Tailoring (225) — Crafted", recipe = "Pattern: Tailoring Trainer" },
        { id = 13253, name = "Hands of Power",        req = 55, src = "LBRS — Quartermaster Zigris (+26 SP)" },
        { id = 12554, name = "Hands of Exalted Herald",req= 55, src = "BRD — Princess Moira" },
    },
    [6] = { -- WAIST (5 ranked)
        { id = 6392,  name = "Belt of Arugal",        req = 24, src = "SFK — Archmage Arugal" },
        { id = 7052,  name = "Azure Silk Belt",       req = 30, src = "Tailoring (160) — Crafted", recipe = "Pattern: Tailoring Trainer" },
        { id = 11662, name = "Ban'thok Sash",         req = 49, src = "BRD — Ok'thor the Breaker (+1% Hit!)" },
        { id = 18740, name = "Thuzadin Sash",         req = 56, src = "Strat UD — Baroness Anastari" },
        { id = 18809, name = "Sash of Whispered Secrets",req=60, src = "Molten Core — Baron Geddon" },
    },
    [7] = { -- LEGS (5 ranked)
        { id = 6909,  name = "Gaze Dreamer Pants",    req = 26, src = "BFD — Twilight Lord Kelris" },
        { id = 7059,  name = "Azure Silk Pants",      req = 28, src = "Tailoring (150) — Crafted", recipe = "Pattern: Tailoring Trainer" },
        { id = 13170, name = "Skyshroud Leggings",    req = 55, src = "LBRS — Highlord Omokk" },
        { id = 19683, name = "Bloodvine Leggings",    req = 60, src = "Tailoring (300) / AH (+1% Hit!)", recipe = "Pattern: ZG Rep (Zandalar Friendly)" },
        { id = 16915, name = "Netherwind Pants",      req = 60, src = "Molten Core — Ragnaros (T2)" },
    },
    [8] = { -- FEET (5 ranked)
        { id = 4320,  name = "Spidersilk Boots",      req = 20, src = "Tailoring (125) — Crafted", recipe = "Pattern: Tailoring Trainer" },
        { id = 10044, name = "Shadoweave Boots",      req = 43, src = "Tailoring (235) — Crafted", recipe = "Pattern: Vendor (Darkshire/Undercity)" },
        { id = 11822, name = "Omnicast Boots",        req = 54, src = "BRD — Fineous Darkvire" },
        { id = 19684, name = "Bloodvine Boots",       req = 60, src = "Tailoring (300) / AH (+1% Hit!)", recipe = "Pattern: ZG Rep (Zandalar Friendly)" },
        { id = 19131, name = "Snowblind Shoes",       req = 60, src = "World Boss — Azuregos" },
    },
    [11] = { -- RING 1 & 2 (7 ranked!)
        { id = 2933,  name = "Seal of Wrynn",         req = 18, src = "Alliance Quest: Unsent Letter (DM)" },
        { id = 1156,  name = "Lavishly Jeweled Ring", req = 17, src = "Deadmines — Gilnid" },
        { id = 11970, name = "Clay Ring of the Eagle",req = 26, src = "World Drop / AH (BoE)" },
        { id = 1980,  name = "Underworld Band",       req = 38, src = "World Drop / AH (BoE)" },
        { id = 942,   name = "Freezing Band",         req = 47, src = "World Drop / AH Epic (Frost BiS!)" },
        { id = 13178, name = "Rosewine Circle",       req = 56, src = "UBRS — General Drakkisath" },
        { id = 19147, name = "Ring of Spell Power",   req = 60, src = "Molten Core — Bosses" },
        { id = 21179, name = "Band of Dark Dominion", req = 60, src = "AQ40 — C'Thun (Raid BiS)" },
    },
    [13] = { -- TRINKET 1 & 2 (8 ranked!)
        { id = 2820,  name = "Nifty Stopwatch",       req = 35, src = "Quest: This Is Going to Be Hard (Badlands)" },
        { id = 10645, name = "Gnomish Death Ray",     req = 40, src = "Engineering (240) — Crafted", recipe = "Schematic: Gnomish Engi Trainer" },
        { id = 19024, name = "Arena Grand Master",    req = 1,  src = "STV Gurubashi Arena Chest (12×)" },
        { id = 11832, name = "Burst of Knowledge",    req = 53, src = "BRD — Emperor Thaurissan (Arcane!)" },
        { id = 12930, name = "Briarwood Reed",        req = 55, src = "UBRS — Jed Runewatcher (Pre-BiS!)" },
        { id = 13968, name = "Eye of the Beast",      req = 58, src = "Quest: General Drakkisath's Demise" },
        { id = 18820, name = "Talisman of Ephemeral Power", req = 60, src = "Molten Core — Multiple (ToEP)" },
        { id = 19379, name = "Neltharion's Tear",     req = 60, src = "BWL — Nefarian (+2% Hit BiS!)" },
    },
    [16] = { -- WEAPON (6 ranked)
        { id = 5201,  name = "Emberstone Staff",      req = 18, src = "Deadmines — Edwin VanCleef" },
        { id = 6905,  name = "Rod of the Sleepwalker",req = 24, src = "BFD — Aku'mai" },
        { id = 7713,  name = "Illusionary Rod",       req = 34, src = "SM Library — Arcanist Doan (Lv34 BiS!)" },
        { id = 7714,  name = "Hypnotic Blade (1H)",   req = 34, src = "SM Cathedral — Whitemane (w/ OH!)" },
        { id = 17710, name = "Charstone Dirk (1H)",   req = 48, src = "Maraudon — Princess Theradras" },
        { id = 10844, name = "Spire of Hakkar",       req = 49, src = "Sunken Temple — Jammal'an" },
        { id = 18534, name = "Rod of the Ogre Magi",  req = 58, src = "DM:North — Tribute Chest" },
        { id = 17103, name = "Azuresong Mageblade",   req = 60, src = "Molten Core — Golemagg (Raid BiS)" },
    },
    [17] = { -- OFF-HAND (4 ranked)
        { id = 7685,  name = "Orb of the Forgotten Seer", req = 34, src = "SM Library — Arcanist Doan" },
        { id = 7555,  name = "Prophetic Cane",        req = 38, src = "World Drop / AH (BoE)" },
        { id = 13349, name = "Scepter of the Unholy", req = 58, src = "Strat UD — Baron Rivendare" },
        { id = 23049, name = "Sapphiron's Left Eye",  req = 60, src = "Naxxramas — Sapphiron (BiS)" },
    },
    [18] = { -- WAND (6 ranked)
        { id = 11288, name = "Greater Magic Wand",    req = 13, src = "Enchanting (70) — Crafted / AH", recipe = "Trainer (Enchanting 70)" },
        { id = 5198,  name = "Cookie's Stirring Rod", req = 17, src = "Deadmines — Cookie" },
        { id = 7001,  name = "Gravestone Scepter",    req = 18, src = "Quest: Blackfathom Villainy (BFD)" },
        { id = 13062, name = "Bonefinger",            req = 34, src = "World Drop / AH (BoE)" },
        { id = 11748, name = "Pyric Caduceus",        req = 52, src = "BRD — Lord Incendius" },
        { id = 13396, name = "Skul's Ghastly Touch",  req = 56, src = "Strat Live — Skul" },
    },
}
SLOT_DB[12] = SLOT_DB[11]
SLOT_DB[14] = SLOT_DB[13]

local SLOT_NAMES = {
    [1]="Head",[2]="Neck",[3]="Shoulder",[15]="Cloak",[5]="Chest",[9]="Wrist",
    [10]="Hands",[6]="Waist",[7]="Legs",[8]="Feet",[11]="Ring 1",[12]="Ring 2",
    [13]="Trinket 1",[14]="Trinket 2",[16]="MH / 2H",[17]="Off-Hand",[18]="Wand",
}

local function GetIcon(itemID)
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if fn and itemID then
        local ok, tex = pcall(fn, itemID)
        if ok and NS.Readable(tex) then return tex end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function CheckOwned(itemID)
    if not itemID then return false, false end
    for slot = 1, 18 do
        local ok, link = pcall(GetInventoryItemLink, "player", slot)
        if ok and NS.Readable(link) and NS.GetItemIDFromLink(link) == itemID then
            return true, true
        end
    end
    if NS.GetItemCountSafe and NS.GetItemCountSafe(itemID, true) > 0 then
        return true, false
    end
    return false, false
end

local function FmtPrice(copper)
    if NS.GearAdvisor and NS.GearAdvisor.FormatPrice then return NS.GearAdvisor:FormatPrice(copper) end
    local g = math.floor(copper / 10000); local s = math.floor((copper % 10000) / 100)
    return g > 0 and (g .. "g " .. s .. "s") or (s .. "s")
end

function CP:SelectSlot(slotID)
    self.selectedSlot = slotID or 1
    if not self.frame then return end

    -- Highlight selected slot button + real item quality borders!
    for sid, btn in pairs(self.slotBtns) do
        btn.sel:SetShown(sid == self.selectedSlot)
        local tex = GetInventoryItemTexture and NS.Readable(GetInventoryItemTexture("player", sid))
        btn.icon:SetTexture(tex or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
        btn.icon:SetDesaturated(tex == nil)
        local q = GetInventoryItemQuality and NS.Readable(GetInventoryItemQuality("player", sid))
        if q and GetItemQualityColor then
            local okQ, r, g, b = pcall(GetItemQualityColor, q)
            if okQ and r then btn.qBorder:SetColorTexture(r, g, b, 0.90) end
        else
            btn.qBorder:SetColorTexture(0.22, 0.20, 0.34, 0.90)
        end
    end

    local pLv = NS.Readable(UnitLevel and UnitLevel("player")) or 60
    local sm = NS.GetSpecMeta and NS.GetSpecMeta() or { hex = "|cff69ccf0", name = "Mage" }
    local eqLink = GetInventoryItemLink and NS.Readable(GetInventoryItemLink("player", self.selectedSlot))
    local enchInfo = SLOT_ENCHANT_TIP[self.selectedSlot] or { lvl = "None", max = "None" }
    local enchText = (pLv >= 60) and enchInfo.max or (enchInfo.lvl .. "  |cff777788(Lv60: " .. enchInfo.max .. ")|r")

    self.rightHeader:SetText(string.format("%s%s|r  |cffffd233%s Upgrades|r  |cff88bbff(Lv %d)|r", sm.hex, sm.name, SLOT_NAMES[self.selectedSlot] or "Slot", pLv))
    self.eqLine:SetText("Equipped: " .. (eqLink or "|cff888899Empty Slot|r"))
    self.enchLine:SetText("|cffcc88ffEnchant:|r " .. enchText)

    local nearOnly = self.nearLvOnly == true
    if self.filterBtn then
        self.filterBtn:SetText(nearOnly and "Near My Lv" or "All Levels")
    end

    local rawList = SLOT_DB[self.selectedSlot] or {}
    local srcFilter = self.srcFilter or "ALL"
    local list = {}
    for i = 1, #rawList do
        local e = rawList[i]
        local okLv = (not nearOnly) or (e.req <= (pLv + 10) and e.req >= math.max(1, pLv - 14))
        local lowSrc = string.lower(e.src or "")
        local okSrc = (srcFilter == "ALL")
            or (srcFilter == "CRAFT" and (e.recipe ~= nil or string.find(lowSrc, "tailoring", 1, true) or string.find(lowSrc, "engineering", 1, true) or string.find(lowSrc, "enchanting", 1, true)))
            or (srcFilter == "QUEST" and string.find(lowSrc, "quest", 1, true))
            or (srcFilter == "AH" and (string.find(lowSrc, "ah", 1, true) or string.find(lowSrc, "boe", 1, true)))
            or (srcFilter == "DUNG" and not string.find(lowSrc, "quest", 1, true) and not e.recipe and not string.find(lowSrc, "world drop", 1, true))
        if okLv and okSrc then list[#list + 1] = e end
    end
    if #list == 0 then list = rawList end
    if self.srcFilterBtn then self.srcFilterBtn:SetText("Src:" .. srcFilter) end
    -- Compute BiS completeness across all slots
    local totalSlots, ownedSlots = 0, 0
    for _, slist in pairs(SLOT_DB) do
        if type(slist) == "table" and slist[1] then
            totalSlots = totalSlots + 1
            for k = 1, #slist do
                if CheckOwned(slist[k].id) then ownedSlots = ownedSlots + 1; break end
            end
        end
    end
    if self.compLbl then
        self.compLbl:SetText(string.format("|cff33ff99BiS Coverage: %d/%d (%.0f%%)|r", ownedSlots, totalSlots, (ownedSlots / math.max(1, totalSlots)) * 100))
    end

    local ahHist = (VRKMageDB and VRKMageDB.ahPriceHistory) or {}
    for i = 1, #self.rows do
        local r = self.rows[i]
        local e = list[i]
        if e then
            r.entry = e
            r.icon:SetTexture(GetIcon(e.id))
            local owned, eq = CheckOwned(e.id)
            local tag = eq and " |cff22ff66[EQ]|r" or (owned and " |cff69ccf0[OWN]|r" or "")
            local lvColor = (e.req <= pLv) and "|cff33ff99" or "|cffff9944"
            r.name:SetText(string.format("|cffffd233#%d|r %s %s(Lv%d)|r%s", i, e.name, lvColor, e.req, tag))
            local srcTxt = e.src
            if e.recipe then srcTxt = srcTxt .. "  |cffbb88ff[Recipe: " .. e.recipe .. "]|r" end
            r.src:SetText(srcTxt)
            local ahPrice = ahHist[e.id]
            if ahPrice and ahPrice > 0 then
                r.ahPrice:SetText("|cff22ff66AH: " .. FmtPrice(ahPrice) .. "|r")
            else
                r.ahPrice:SetText("|cff777788No AH data|r")
            end
            if eq then r:SetBackdropBorderColor(0.20, 0.95, 0.45, 0.95)
            elseif i == 1 then r:SetBackdropBorderColor(0.95, 0.78, 0.25, 0.90)
            else r:SetBackdropBorderColor(0.28, 0.25, 0.45, 0.70) end
            r:Show()
        else
            r.entry = nil
            r:Hide()
        end
    end
end

function CP:ApplyTheme()
    if self.filterBtn then self.filterBtn:SetActive(self.nearLvOnly == true) end
    if self.charBtn then self.charBtn:SetActive(true) end
end

function CP:ReflowLayout()
    if not self.frame then return end
    local rpW = math.max(360, (self.frame:GetWidth() or 840) - 276 - 38)
    local rowW = rpW - 20
    if self.eqLine then self.eqLine:SetWidth(rowW) end
    if self.enchLine then self.enchLine:SetWidth(rowW) end
    if self.divLine then self.divLine:SetWidth(rowW) end
    for i = 1, #self.rows do
        local r = self.rows[i]
        r:SetWidth(rowW)
        r.name:SetWidth(math.max(160, rowW - 180))
        r.src:SetWidth(math.max(180, rowW - 130))
    end
end

function CP:Init()
    if self.frame then return end
    local UI = NS.UITheme

    local f = CreateFrame("Frame", "VRKMageCharPlanner", UIParent, "BackdropTemplate")
    f:SetSize(840, 520); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if UISpecialFrames then
        local ok = false
        for i = 1, #UISpecialFrames do if UISpecialFrames[i] == "VRKMageCharPlanner" then ok = true end end
        if not ok then table.insert(UISpecialFrames, "VRKMageCharPlanner") end
    end

    local hdr = UI.SkinWindow(f, "|cff69ccf0VRK Mage|r |cffffd233Character Gear Planner|r", "Click any equipped slot to inspect ranked upgrades, recipes, enchants & AH prices", { headerH = 44 })
    local codexBtn = UI.CreateFlatButton(hdr, 62, 22, "Codex", function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex() end end, false)
    codexBtn:SetPoint("RIGHT", f.vrkClose, "LEFT", -6, 0)
    local snapBtn = UI.CreateFlatButton(hdr, 74, 22, "Snapshot", function()
        VRKMageDB = VRKMageDB or {}
        VRKMageDB.gearSnapshots = VRKMageDB.gearSnapshots or {}
        local lv = NS.Readable(UnitLevel and UnitLevel("player")) or 60
        local sp = (NS.GearAdvisor and NS.GearAdvisor.GetCachedTotalSP and NS.GearAdvisor:GetCachedTotalSP()) or 0
        VRKMageDB.gearSnapshots[#VRKMageDB.gearSnapshots + 1] = { lv = lv, sp = sp, time = date and date("%Y-%m-%d %H:%M") or "" }
        NS.Print(string.format("|cff33ff99[Gear Snapshot]|r Saved Lv %d | SP: %d (#%d total)", lv, sp, #VRKMageDB.gearSnapshots))
    end, false)
    snapBtn:SetPoint("RIGHT", codexBtn, "LEFT", -6, 0)
    local zygBtn = UI.CreateFlatButton(hdr, 80, 22, "Zygor Guide", function() if NS.GearRoadmap then NS.GearRoadmap:ToggleZygorTracker() end end, true)
    zygBtn:SetPoint("RIGHT", snapBtn, "LEFT", -6, 0)

    -- LEFT: Real Character-Sheet Style PaperDoll Frame with 3D Player Model!
    local pd = CreateFrame("Frame", nil, f, "BackdropTemplate")
    pd:SetWidth(276); pd:SetPoint("TOPLEFT", 14, -56); pd:SetPoint("BOTTOMLEFT", 14, 14)
    UI.SetFlatBorder(pd, 0.065, 0.060, 0.12, 0.96, 0.30, 0.27, 0.52, 0.85)

    local model = CreateFrame("PlayerModel", nil, pd)
    model:SetSize(166, 290); model:SetPoint("CENTER", 0, 18)
    pcall(model.SetUnit, model, "player")
    self.modelFacing = 0
    self.model = model

    -- Model rotate buttons (< >)
    local rotL = UI.CreateFlatButton(pd, 24, 18, "<", function()
        CP.modelFacing = (CP.modelFacing or 0) - 0.45
        pcall(model.SetFacing, model, CP.modelFacing)
    end, false)
    rotL:SetPoint("BOTTOMLEFT", 68, 56)
    local rotR = UI.CreateFlatButton(pd, 24, 18, ">", function()
        CP.modelFacing = (CP.modelFacing or 0) + 0.45
        pcall(model.SetFacing, model, CP.modelFacing)
    end, false)
    rotR:SetPoint("BOTTOMLEFT", 182, 56)

    self.slotBtns = {}
    local function MakeSlot(slotID, point, relX, relY)
        local b = CreateFrame("Button", nil, pd)
        b:SetSize(38, 38); b:SetPoint(point, pd, point, relX, relY)
        local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.22, 0.20, 0.34, 0.95)
        b.qBorder = bg
        local icon = b:CreateTexture(nil, "ARTWORK"); icon:SetPoint("TOPLEFT", 2, -2); icon:SetPoint("BOTTOMRIGHT", -2, 2); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local sel = b:CreateTexture(nil, "OVERLAY"); sel:SetAllPoints(); sel:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); sel:SetBlendMode("ADD"); sel:SetVertexColor(0.25, 1.0, 0.5, 1.0); sel:Hide()
        b.icon = icon; b.sel = sel; b.slotID = slotID
        b:SetScript("OnClick", function() CP:SelectSlot(slotID) end)
        b:SetScript("OnEnter", function(selfB)
            GameTooltip:SetOwner(selfB, "ANCHOR_RIGHT")
            local l = GetInventoryItemLink and NS.Readable(GetInventoryItemLink("player", slotID))
            if l then pcall(GameTooltip.SetHyperlink, GameTooltip, l)
            else GameTooltip:SetText(SLOT_NAMES[slotID] or "Slot") end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cff22ff66Click to view ranked upgrades & recipes!|r")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.slotBtns[slotID] = b
    end

    -- Left column (Head, Neck, Shoulder, Cloak, Chest, Wrist)
    local leftSlots = { 1, 2, 3, 15, 5, 9 }
    for i = 1, #leftSlots do MakeSlot(leftSlots[i], "TOPLEFT", 12, -18 - (i - 1) * 58) end
    -- Right column (Hands, Waist, Legs, Feet, Ring1, Ring2, Trinket1, Trinket2)
    local rightSlots = { 10, 6, 7, 8, 11, 12, 13, 14 }
    for i = 1, #rightSlots do MakeSlot(rightSlots[i], "TOPRIGHT", -12, -14 - (i - 1) * 46) end
    -- Bottom weapons (MH/2H, Off-Hand, Wand)
    MakeSlot(16, "BOTTOMLEFT", 68, 12)
    MakeSlot(17, "BOTTOMLEFT", 118, 12)
    MakeSlot(18, "BOTTOMLEFT", 168, 12)

    -- RIGHT: Ranked Upgrade Panel for clicked slot
    local rp = CreateFrame("Frame", nil, f, "BackdropTemplate")
    rp:SetPoint("TOPLEFT", pd, "TOPRIGHT", 10, 0); rp:SetPoint("BOTTOMRIGHT", -14, 14)
    rp:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    rp:SetBackdropColor(0.06, 0.055, 0.11, 0.96); rp:SetBackdropBorderColor(0.32, 0.28, 0.56, 0.85)

    local rHdr = rp:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    rHdr:SetPoint("TOPLEFT", 12, -10); self.rightHeader = rHdr

    local filterBtn = UI.CreateFlatButton(rp, 90, 20, "All Levels", function()
        CP.nearLvOnly = not CP.nearLvOnly
        CP:SelectSlot(CP.selectedSlot)
        CP:ApplyTheme()
    end, false)
    filterBtn:SetPoint("TOPRIGHT", -10, -9)
    self.filterBtn = filterBtn

    local srcOrder = { "ALL", "DUNG", "QUEST", "CRAFT", "AH" }
    local srcFilterBtn = UI.CreateFlatButton(rp, 76, 20, "Src:ALL", function()
        local cur = CP.srcFilter or "ALL"
        local nxt = "ALL"
        for i = 1, #srcOrder do if srcOrder[i] == cur then nxt = srcOrder[(i % #srcOrder) + 1]; break end end
        CP.srcFilter = nxt
        CP:SelectSlot(CP.selectedSlot)
    end, false)
    srcFilterBtn:SetPoint("RIGHT", filterBtn, "LEFT", -4, 0)
    self.srcFilterBtn = srcFilterBtn

    local compLbl = pd:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    compLbl:SetPoint("BOTTOM", pd, "BOTTOM", 0, 56)
    self.compLbl = compLbl

    local eqL = rp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    eqL:SetPoint("TOPLEFT", rHdr, "BOTTOMLEFT", 0, -4); eqL:SetWidth(480); eqL:SetJustifyH("LEFT"); eqL:SetWordWrap(false); self.eqLine = eqL
    local enL = rp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    enL:SetPoint("TOPLEFT", eqL, "BOTTOMLEFT", 0, -3); enL:SetWidth(480); enL:SetJustifyH("LEFT"); enL:SetWordWrap(false); self.enchLine = enL

    local div = rp:CreateTexture(nil, "ARTWORK")
    div:SetSize(486, 1); div:SetPoint("TOPLEFT", 10, -63); div:SetColorTexture(0.45, 0.38, 0.78, 0.55)
    self.divLine = div

    self.rows = {}
    for i = 1, 8 do
        local r = CreateFrame("Button", nil, rp, "BackdropTemplate")
        r:SetSize(486, 42); r:SetPoint("TOPLEFT", 10, -68 - (i - 1) * 46)
        r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        r:SetBackdropColor(0.095, 0.092, 0.17, (i % 2 == 0) and 0.94 or 0.76)
        r:SetBackdropBorderColor(0.28, 0.25, 0.45, 0.70)

        local ic = r:CreateTexture(nil, "ARTWORK"); ic:SetSize(30, 30); ic:SetPoint("LEFT", 6, 0); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); r.icon = ic
        local nm = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nm:SetPoint("TOPLEFT", ic, "TOPRIGHT", 8, 2); nm:SetWidth(300); nm:SetJustifyH("LEFT"); nm:SetWordWrap(false); r.name = nm
        local sr = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        sr:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 0, -3); sr:SetWidth(335); sr:SetJustifyH("LEFT"); sr:SetWordWrap(false); r.src = sr
        local ap = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ap:SetPoint("TOPRIGHT", -60, -7); ap:SetJustifyH("RIGHT"); r.ahPrice = ap

        local ahB = UI.CreateFlatButton(r, 46, 22, "AH", function()
            local e = r.entry
            if e and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
                local sorts = (Enum and Enum.AuctionHouseSortOrder) and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}
                pcall(C_AuctionHouse.SendBrowseQuery, { searchString = e.name, sorts = sorts, filters = {} })
            elseif e then
                NS.Print("|cff69ccf0[Gear Planner]|r Open AH to search |cffffd233" .. e.name .. "|r (" .. e.src .. ")")
            end
        end, true)
        ahB:SetPoint("RIGHT", -6, 0)

        r:SetScript("OnEnter", function(selfR)
            selfR:SetBackdropBorderColor(0.60, 0.48, 1.0, 1.0)
            local e = selfR.entry
            if e and e.id then
                GameTooltip:SetOwner(selfR, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. e.id)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("|cff69ccf0Source:|r " .. e.src)
                if e.recipe then GameTooltip:AddLine("|cffbb88ffRecipe:|r " .. e.recipe) end
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(selfR)
            selfR:SetBackdropBorderColor(0.28, 0.25, 0.45, 0.70)
            GameTooltip:Hide()
        end)
        r:Hide()
        self.rows[i] = r
    end

    UI.AddResizeGrip(f, 760, 490, 1140, 740, function() CP:ReflowLayout() end)
    f:SetScript("OnSizeChanged", function() CP:ReflowLayout() end)
    self.frame = f
    self:ReflowLayout()
    f:Hide()
end

-- Attach a sleek flat "VRK Gear" button directly on Blizzard's Character Sheet!
function CP:AttachToCharacterFrame()
    if self.charBtn or not PaperDollFrame then return end
    local b = NS.UITheme.CreateFlatButton(PaperDollFrame, 84, 18, "VRK Gear", function() CP:Toggle() end, true)
    b:SetPoint("BOTTOMLEFT", PaperDollFrame, "BOTTOMLEFT", 14, 80)
    self.charBtn = b
end

function CP:Toggle(slotID)
    if not self.frame then self:Init() end
    if self.frame:IsShown() and not slotID then
        self.frame:Hide()
    else
        pcall(self.model.SetUnit, self.model, "player")
        self:SelectSlot(slotID or self.selectedSlot or 1)
        self.frame:Show()
    end
end
