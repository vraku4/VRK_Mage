local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================================
-- ForeverExpansion.lua — VRK_Mage WoW Forever Codex (Interactive UI)
-- Real clickable item rows with icons, live tooltips, [EQ]/[OWN] badges,
-- 1-click AH search, and direct link to the Lv 1–60 Gear Roadmap!
-- ============================================================================
local FE = {}
NS.ForeverExpansion = FE

local CODEX_TABS = {
    { key = "SPECS", label = "Specs" },
    { key = "BIS",   label = "BiS" },
    { key = "ENCH",  label = "Enchants" },
    { key = "BOSS",  label = "Bosses" },
    { key = "MACRO", label = "Macros" },
    { key = "PVP",   label = "PvP" },
    { key = "LVL",   label = "Leveling" },
}

-- Structured interactive BiS items (real IDs -> real icons, live tooltips, [EQ]/[OWN], AH search)
local INTERACTIVE_BIS = {
    { slot = "Head",     id = 22267, name = "Spellweaver's Turban",      src = "UBRS — Rend Blackhand",      eqSlot = 1,  alt = "Crown of Ogre King (DM:N)" },
    { slot = "Neck",     id = 12103, name = "Star of Mystaria",          src = "Strat Live — Balnazzar",     eqSlot = 2,  alt = "Choker of Fire Lord (MC)" },
    { slot = "Shoulder", id = 11782, name = "Boreal Mantle",             src = "BRD — Bael'Gar",             eqSlot = 3,  alt = "Necropile Mantle (Scholo)" },
    { slot = "Cloak",    id = 13386, name = "Archivist Cape",            src = "Strat Live — Archivist",     eqSlot = 15, alt = "Phantasmal Cloak (Scholo)" },
    { slot = "Chest",    id = 19682, name = "Bloodvine Vest",            src = "Tailoring / AH (+2% Hit!)",  eqSlot = 5,  alt = "Robe of Archmage / DM:W" },
    { slot = "Bracers",  id = 18497, name = "Sublime Wristguards",       src = "DM:N — Guard Slip'kik",      eqSlot = 9,  alt = "Bracers of Arcane Acc (BWL)" },
    { slot = "Gloves",   id = 13253, name = "Hands of Power",            src = "LBRS — Quartermaster",       eqSlot = 10, alt = "Hands of Exalted Herald" },
    { slot = "Waist",    id = 18740, name = "Thuzadin Sash",             src = "Strat UD — Baroness",        eqSlot = 6,  alt = "Sash of Whispered Secrets (MC)" },
    { slot = "Legs",     id = 19683, name = "Bloodvine Leggings",        src = "Tailoring / AH (+1% Hit!)",  eqSlot = 7,  alt = "Skyshroud Leggings (LBRS)" },
    { slot = "Boots",    id = 19684, name = "Bloodvine Boots",           src = "Tailoring / AH (+1% Hit!)",  eqSlot = 8,  alt = "Omnicast Boots (BRD)" },
    { slot = "Ring",     id = 13178, name = "Rosewine Circle",           src = "UBRS — Drakkisath",          eqSlot = 11, alt = "Freezing Band / Band of Dark Dom." },
    { slot = "Trinket",  id = 12930, name = "Briarwood Reed",            src = "UBRS — Jed Runewatcher",     eqSlot = 13, alt = "Burst of Knowl. / ToEP / Tear" },
    { slot = "1H / 2H",  id = 18534, name = "Rod of the Ogre Magi",      src = "DM:N — Tribute Chest",       eqSlot = 16, alt = "Witchblade / Azuresong (MC)" },
    { slot = "Off-Hand", id = 13349, name = "Scepter of the Unholy",     src = "Strat UD — Baron",           eqSlot = 17, alt = "Sapphiron's Left Eye (Naxx)" },
    { slot = "Wand",     id = 13396, name = "Skul's Ghastly Touch",      src = "Strat Live — Skul",          eqSlot = 18, alt = "Bonecreeper Stylus (Scholo)" },
}

-- Structured interactive card lines for the other tabs
local CODEX_CARDS = {
    SPECS = {
        { hdr = "|cffc084ffARCANE MAGE  (32/16/3 or 38/10/3)|r", body = "Stats: Spell Hit (11% gear + 6% Precision = 17%) > SP > Intellect > Crit > MP5\nRotation: Mage Armor -> AP + Trinkets + PoM | Dump Missile Barrage -> Arcane Missiles & Heating Up(3) -> Pyro | Manage AB stacks (cost doubles!) + Arcane Wrath." },
        { hdr = "|cffff6633FIRE MAGE  (16/32/3 or 0/29/22 Frostfire)|r", body = "Stats: Spell Hit (17% cap) > SP/Fire Dmg > Crit (Ignite/Heating Up) > Int\nForever: DoTs can CRIT! Pre-cast Pyro -> 5x Improved Scorch -> Fireball filler + Fire Blast weave + instant Pyro. Combustion on 5/5 Scorch + trinkets." },
        { hdr = "|cff69ccf0FROST MAGE  (18/0/33 or 0/6/45 Ice Barrier)|r", body = "Stats: Spell Hit (17% cap) > SP/Frost Dmg > Crit (Shatter) > Haste > Int\nRotation: Frostbolt filler -> Ice Lance on Fingers of Frost / freeze | CoC on Winter's Chill | Ice Barrier up | Cold Snap resets IB + Nova + CoC." },
        { hdr = "|cff33ff99WOW FOREVER CORE RULE|r", body = "Baseline 1% absolute spell miss is REMOVED -> clean 17% boss hit cap across all 3 specs!" },
    },
    ENCH = {
        { hdr = "|cffcc88ffHEAD / LEGS / NECK / CLOAK|r", body = "Head & Legs: Arcanum of Focus (+8 SP)\nNeck: Enchant Necklace - Spell Power (+6 SP)  |  Cloak: Subtlety (-2% Threat — MUST!)" },
        { hdr = "|cffcc88ffCHEST / WRISTS / GLOVES / FEET|r", body = "Chest & Feet: Mystic Rugged Armor Kit (+6 SP, +40 Armor) or +4 Stats / Minor Speed\nWrists: Greater Spellpower (+16 SP) | Gloves: Arcane Power / +20 Fire / +20 Frost" },
        { hdr = "|cffcc88ffWEAPONS (1H & 2H)|r", body = "1H: +30 Spell Power or Revelation  |  2H: Enchant 2H Weapon - Spellblasting" },
        { hdr = "|cff88bbffCONSUMABLES (RAID & DUNGEON)|r", body = "Flask: Supreme Power (+150 SP) / Distilled Wisdom\nElixirs: Greater Arcane | Fire: Greater Firepower | Frost: Frost Power\nOils: Superior Wizard Oil (+42 SP) / Brilliant Wizard / Brilliant Mana Oil\nPots/Food: Major Mana Pot, Destruction Pot, Dark Rune, Smoked Desert Sage / Nightfin Soup" },
    },
    BOSS = {
        { hdr = "|cffff6633MOLTEN CORE & ONYXIA'S LAIR|r", body = "MC: Greater Fire Prot! Decurse Lucifron/Shazzrah. Blink out of Shazz AE. Frost/Arcane on Rag.\nOnyxia: Fire Prot for Deep Breath. Phase 2: wands + instants, watch threat." },
        { hdr = "|cffff9933BLACKWING LAIR (BWL)|r", body = "Razorgore: Sheep/Nova adds. Vael: infinite mana -> max Arcane/Fire burn!\nChromaggus: Decurse Bronze ASAP. Nefarian: save Ice Block for Mage Call!" },
        { hdr = "|cff33ff99ZUL'GURUB & AQ20 / AQ40|r", body = "ZG: Kill Jin'do Shades/Totems fast, Sheep MC on Hakkar.\nAQ: Greater Nature Prot (Huhuran/Viscidus). Frost wand/bolts for Viscidus shatter!" },
        { hdr = "|cff69ccf0NAXXRAMAS|r", body = "Frost/Shadow Prot! Loatheb: zero heal -> Dark Rune / Bandage / Ice Block.\nSapphiron: Frost Resist gear + Ice Block breath. KT: CS Frostbolts & spread." },
    },
    MACRO = {
        { hdr = "|cffffd233ARCANE BURST  (AP + Trinkets + PoM)|r", body = "#showtooltip Arcane Power\n/use 13\n/use 14\n/cast Arcane Power\n/cast Presence of Mind" },
        { hdr = "|cffffd233STOPCAST COUNTERSPELL  (Focus / Target)|r", body = "#showtooltip Counterspell\n/stopcasting\n/cast [@focus,harm,nodead][] Counterspell" },
        { hdr = "|cffffd233MOUSEOVER DECURSE  (1-Click Raid/Party)|r", body = "#showtooltip Remove Lesser Curse\n/cast [@mouseover,help,nodead][] Remove Lesser Curse" },
        { hdr = "|cffffd233EMERGENCY ICE BLOCK  (Stop + Toggle)|r", body = "#showtooltip Ice Block\n/stopcasting\n/cancelaura Ice Block\n/cast Ice Block" },
    },
    PVP = {
        { hdr = "|cffc79c6eWARRIOR|r  /  |cfffff569ROGUE|r", body = "Warrior: Blink Charge/Intercept, Nova deadzone (5-8yd), kite w/ CoC.\nRogue: R1 Arcane Explosion catches Stealth! Ice Block Kidney burst." },
        { hdr = "|cff8787edWARLOCK|r  /  |cffffffffPRIEST|r", body = "Warlock: CS Fear/Shadowbolt, Remove Curse, watch Felhunter lock.\nPriest: Spellsteal PW:Shield / Renew, CS Mana Burn, watch Scream." },
        { hdr = "|cfff58cbaPALADIN|r  /  |cffabd473HUNTER|r", body = "Paladin: Spellsteal Freedom/BoP! Fake-cast vs Rebuke/HoJ, kite hard.\nHunter: Stay inside deadzone/melee range, Blink Scatter/Trap." },
        { hdr = "|cff0070deSHAMAN|r  /  |cffff7d0aDRUID|r  /  |cff69ccf0MAGE|r", body = "Shaman: Wand Grounding Totem! CS heals. Druid: no Sheep in forms!\nMage Mirror: Bait opponent CS first, Ice Block PoM/AB burst." },
    },
    LVL = {
        { hdr = "|cffffd233Lv 1–20  (STARTER & MOBILITY)|r", body = "Get Greater Magic Wand (Lv13 Enchanting) ASAP! Lv20: Blink + Evocation + Teleport." },
        { hdr = "|cffffd233Lv 21–38  (BFD -> SCARLET MONASTERY)|r", body = "Gravestone Scepter (BFD quest) -> Illusionary Rod (SM Lib) & Hypnotic Blade (SM Cath)!" },
        { hdr = "|cffffd233Lv 39–53  (ZF / MARA / ST / EARLY BRD)|r", body = "Dreamweave set (Lv40-45 SP!), Charstone Dirk (Mara), Spire of Hakkar (ST), Omnicast Boots." },
        { hdr = "|cffffd233Lv 54–60  (PRE-BIS & 17% HIT CAP)|r", body = "Farm Rod of Ogre Magi (DM:N), Spellweaver's Turban (UBRS), Briarwood Reed, Bloodvine 3pc." },
    },
}

local PVP_LOOKUP = {
    warrior = "Blink Charge/Intercept, Nova deadzone (5-8yd), kite w/ CoC & Frostbolt.",
    rogue   = "R1 Arcane Explosion vs Stealth, Ice Block Kidney burst, Blink away from Blind/Sprint.",
    warlock = "CS Fear/Shadowbolt, Remove Curse, watch Felhunter Spell Lock.",
    priest  = "Spellsteal PW:Shield/Renew, CS Mana Burn, keep range vs Psychic Scream.",
    paladin = "Spellsteal Freedom & BoP! Kite hard, Ice Block HoJ burst.",
    hunter  = "Hug deadzone/melee, Blink Scatter/Trap, wand Viper/pet carefully.",
    shaman  = "Wreck Grounding Totem w/ instant/wand, CS heals, fake-cast Earth Shock.",
    druid   = "Cannot Sheep in forms! Slow human form, CS heals, kite Bear/Cat.",
    mage    = "Bait opponent CS first, Ice Block PoM/AB burst, Spellsteal Ice Barrier.",
}

function FE:PrintPvPCard(cls)
    local key = string.lower(cls or "")
    if PVP_LOOKUP[key] then
        NS.Print("|cffff66cc[PvP vs " .. string.upper(key) .. "]|r " .. PVP_LOOKUP[key])
    else
        NS.Print("Usage: /vrkmage pvpcard <warrior|rogue|warlock|priest|paladin|hunter|shaman|druid|mage>")
    end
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

local function GetIconSafe(itemID)
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if fn and itemID then
        local ok, tex = pcall(fn, itemID)
        if ok and NS.Readable(tex) then return tex end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

function FE:SelectTab(key)
    self.activeTab = key
    if not self.codexFrame then return end
    for k, btn in pairs(self.tabBtns) do
        btn:SetEnabled(k ~= key)
    end

    local isBiS = (key == "BIS")
    if self.bisContainer then self.bisContainer:SetShown(isBiS) end
    if self.cardContainer then self.cardContainer:SetShown(not isBiS) end

    if isBiS then
        for i = 1, #self.bisRows do
            local r = self.bisRows[i]
            local e = INTERACTIVE_BIS[i]
            if e then
                r.entry = e
                r.icon:SetTexture(GetIconSafe(e.id))
                local owned, eq = CheckOwned(e.id)
                local badge = eq and " |cff22ff66[EQ]|r" or (owned and " |cff69ccf0[OWN]|r" or "")
                r.slot:SetText(e.slot)
                r.name:SetText("|cffffd233" .. e.name .. "|r" .. badge)
                r.src:SetText("|cff88bbff" .. e.src .. "|r  |cff777788(alt: " .. e.alt .. ")|r")
                r:Show()
            else
                r:Hide()
            end
        end
    else
        local list = CODEX_CARDS[key] or CODEX_CARDS.SPECS
        for i = 1, #self.cards do
            local c = self.cards[i]
            local d = list[i]
            if d then
                c.hdr:SetText(d.hdr)
                c.body:SetText(d.body)
                c:Show()
            else
                c:Hide()
            end
        end
    end
end

function FE:ToggleCodex(initialTab)
    if not self.codexFrame then
        local f = CreateFrame("Frame", "VRKMageForeverCodex", UIParent, "BackdropTemplate")
        f:SetSize(640, 468); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        f:SetBackdropColor(0.04, 0.04, 0.09, 0.98); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 1.0)
        if UISpecialFrames then
            local found = false
            for i = 1, #UISpecialFrames do if UISpecialFrames[i] == "VRKMageForeverCodex" then found = true end end
            if not found then table.insert(UISpecialFrames, "VRKMageForeverCodex") end
        end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -12); title:SetText("|cff69ccf0VRK Mage|r |cffff80ffWoW Forever Codex|r")

        local rmTop = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        rmTop:SetSize(148, 22); rmTop:SetPoint("TOPRIGHT", -34, -10); rmTop:SetText("Char Gear Planner")
        rmTop:SetScript("OnClick", function() if NS.CharGearPlanner then NS.CharGearPlanner:Toggle() end end)

        local cb = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        cb:SetSize(24, 24); cb:SetPoint("TOPRIGHT", -4, -6)

        self.tabBtns = {}
        local tx = 14
        for i = 1, #CODEX_TABS do
            local td = CODEX_TABS[i]
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(84, 22); b:SetPoint("TOPLEFT", tx, -40); b:SetText(td.label)
            b:SetScript("OnClick", function() FE:SelectTab(td.key) end)
            self.tabBtns[td.key] = b
            tx = tx + 88
        end

        -- 1. Interactive BiS Container (icons + hover tooltips + [EQ]/[OWN] + AH button!)
        local bisC = CreateFrame("Frame", nil, f)
        bisC:SetPoint("TOPLEFT", 14, -68); bisC:SetPoint("BOTTOMRIGHT", -14, 44)
        self.bisContainer = bisC
        self.bisRows = {}
        for i = 1, #INTERACTIVE_BIS do
            local r = CreateFrame("Button", nil, bisC, "BackdropTemplate")
            r:SetSize(612, 22)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * 23)
            r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
            r:SetBackdropColor(0.09, 0.09, 0.17, (i % 2 == 0) and 0.90 or 0.62)

            local icon = r:CreateTexture(nil, "ARTWORK"); icon:SetSize(18, 18); icon:SetPoint("LEFT", 4, 0); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); r.icon = icon
            local sl = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            sl:SetPoint("LEFT", icon, "RIGHT", 6, 0); sl:SetWidth(58); sl:SetJustifyH("LEFT"); r.slot = sl
            local nm = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nm:SetPoint("LEFT", sl, "RIGHT", 4, 0); nm:SetWidth(185); nm:SetJustifyH("LEFT"); nm:SetWordWrap(false); r.name = nm
            local sr = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            sr:SetPoint("LEFT", nm, "RIGHT", 4, 0); sr:SetWidth(280); sr:SetJustifyH("LEFT"); sr:SetWordWrap(false); r.src = sr

            local ahB = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
            ahB:SetSize(40, 18); ahB:SetPoint("RIGHT", -4, 0); ahB:SetText("AH")
            ahB:SetScript("OnClick", function()
                local e = r.entry
                if e and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
                    local sorts = (Enum and Enum.AuctionHouseSortOrder) and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}
                    pcall(C_AuctionHouse.SendBrowseQuery, { searchString = e.name, sorts = sorts, filters = {} })
                elseif e then
                    NS.Print("|cff69ccf0[Codex BiS]|r Open AH to search |cffffd233" .. e.name .. "|r (" .. e.src .. ")")
                end
            end)

            r:SetScript("OnEnter", function(selfR)
                selfR:SetBackdropColor(0.20, 0.22, 0.38, 0.98)
                local e = selfR.entry
                if e and e.id then
                    GameTooltip:SetOwner(selfR, "ANCHOR_RIGHT")
                    pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. e.id)
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("|cff69ccf0Source:|r " .. e.src)
                    GameTooltip:AddLine("|cff888899Shift+Click to link in chat|r")
                    GameTooltip:Show()
                end
            end)
            r:SetScript("OnLeave", function(selfR)
                selfR:SetBackdropColor(0.09, 0.09, 0.17, (i % 2 == 0) and 0.90 or 0.62)
                GameTooltip:Hide()
            end)
            r:SetScript("OnClick", function(selfR)
                local e = selfR.entry
                if e and e.id and IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
                    local _, link = pcall((C_Item and C_Item.GetItemInfo) or GetItemInfo, e.id)
                    if link then ChatEdit_InsertLink(link) end
                end
            end)
            self.bisRows[i] = r
        end

        -- 2. Styled Cards Container for Specs / Enchants / Bosses / Macros / PvP / Leveling
        local cardC = CreateFrame("Frame", nil, f)
        cardC:SetPoint("TOPLEFT", 14, -70); cardC:SetPoint("BOTTOMRIGHT", -14, 44)
        self.cardContainer = cardC
        self.cards = {}
        for i = 1, 4 do
            local c = CreateFrame("Frame", nil, cardC, "BackdropTemplate")
            c:SetSize(612, 82)
            c:SetPoint("TOPLEFT", 0, -(i - 1) * 88)
            c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            c:SetBackdropColor(0.08, 0.08, 0.16, 0.92); c:SetBackdropBorderColor(0.35, 0.30, 0.62, 0.85)
            local h = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            h:SetPoint("TOPLEFT", 12, -10); c.hdr = h
            local b = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b:SetPoint("TOPLEFT", 12, -28); b:SetPoint("BOTTOMRIGHT", -12, 8)
            b:SetJustifyH("LEFT"); b:SetJustifyV("TOP"); b:SetSpacing(4); c.body = b
            self.cards[i] = c
        end

        -- Bottom 1-Click Action Hub Bar
        local hubDefs = {
            { "Zygor Guide",  function() if NS.GearRoadmap then NS.GearRoadmap:ToggleZygorTracker() end end },
            { "Roadmap 1-60", function() if NS.GearRoadmap then NS.GearRoadmap:Toggle() end end },
            { "Options",      function() if NS.Options then NS.Options:Toggle() end end },
            { "Status Pill",  function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:ToggleStatusPill() end end },
            { "Pre-Pull",     function() if NS.GearAdvisor then NS.GearAdvisor:CheckPullBuffs(nil, true) end end },
            { "Boss Prot",    function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:CheckBossProtForZone(true) end end },
        }
        local hx = 14
        for i = 1, #hubDefs do
            local hd = hubDefs[i]
            local hb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            hb:SetSize(98, 22); hb:SetPoint("BOTTOMLEFT", hx, 12); hb:SetText(hd[1])
            hb:SetScript("OnClick", hd[2])
            hx = hx + 102
        end

        self.codexFrame = f
        f:Hide()
    end

    if initialTab and (initialTab == "BIS" or CODEX_CARDS[string.upper(initialTab)]) then
        self:SelectTab(string.upper(initialTab))
        self.codexFrame:Show()
    elseif self.codexFrame:IsShown() then
        self.codexFrame:Hide()
    else
        self:SelectTab(self.activeTab or "BIS")
        self.codexFrame:Show()
    end
end

function FE:Init()
    if self.initialized then return end
    self.initialized = true
end
