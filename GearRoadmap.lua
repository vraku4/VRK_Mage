local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================================
-- GearRoadmap.lua — Professional Level 1–60 Mage Gear Roadmap & BiS Browser
-- Recommends 1st BiS, 2nd BiS, 3rd BiS & AH/BoE options at EVERY level bracket
-- with exact drop sources (boss / dungeon / quest / tailoring / AH),
-- live equipped/owned status, real tooltips, and 1-click AH search!
-- ============================================================================
local RM = {}
NS.GearRoadmap = RM

local BRACKETS = {
    { key = 1, minLv = 1,  maxLv = 14, label = "Lv 1–14",  sub = "Starter / Questing",     tip = "Prioritize Intellect + Stamina + any DPS Wand asap (huge leveling boost!)." },
    { key = 2, minLv = 15, maxLv = 22, label = "Lv 15–22", sub = "DM / WC / SFK",          tip = "Big spike: Greater Magic Wand (Lv13) & Cookie's/Arugal's robes + SFK caster drops." },
    { key = 3, minLv = 23, maxLv = 30, label = "Lv 23–30", sub = "BFD / Stock / RFK",      tip = "Start stacking Intellect + Spell Damage. Grab Dreamweave/Azure Silk & BFD Rod." },
    { key = 4, minLv = 31, maxLv = 38, label = "Lv 31–38", sub = "SM Lib / Arm / Cath",    tip = "Prime mage bracket! Farm Illusionary Rod (SM Lib) & Hypnotic Blade (SM Cath)." },
    { key = 5, minLv = 39, maxLv = 46, label = "Lv 39–46", sub = "ZF / Uldaman / Mara",    tip = "Transition into pure Spell Damage gear (Dreamweave set, Mageweave, Maraudon)." },
    { key = 6, minLv = 47, maxLv = 53, label = "Lv 47–53", sub = "ST / Early BRD",         tip = "Stack Hit % + Spell Power. Target Spire of Hakkar (ST) & early BRD boss drops." },
    { key = 7, minLv = 54, maxLv = 59, label = "Lv 54–59", sub = "BRD / Scholo / Strat",   tip = "Full Pre-BiS farm! Push toward the WoW Forever 17% Raid Boss Hit cap." },
    { key = 8, minLv = 60, maxLv = 60, label = "Lv 60",    sub = "Pre-BiS / Raid Entry",   tip = "Cap Hit (17% w/ talents), then max Spell Power > Spec priority (Int/Crit/Haste)." },
}

-- Each slot entry: { slotID, slotName, bis1={name,id,src}, bis2={...}, bis3={...}, ah={name,src} }
local ROADMAP_DB = {
    [1] = { -- Lv 1–14
        { slot = 18, name = "Wand",
          bis1 = { name = "Greater Magic Wand", id = 11288, src = "Enchanting (Lv13) — HUGE!" },
          bis2 = { name = "Lesser Magic Wand",  id = 11287, src = "Enchanting (Lv5)" },
          bis3 = { name = "Apprentice's Wand",  id = 5074,  src = "Vendor / Starter" },
          ah   = { name = "Greater Magic Wand", src = "AH ~10-20s (Best Lv13 buy!)" } },
        { slot = 16, name = "Weapon",
          bis1 = { name = "Gnarled Staff",      id = 2030,  src = "Quest / Early Dungeon" },
          bis2 = { name = "Dusk Wand / Staff",  id = 3357,  src = "Vendor / Early Drop" },
          bis3 = { name = "Walking Stick",      id = 15444, src = "Quest Reward" },
          ah   = { name = "Sturdy Staff of the Owl", src = "AH BoE (Int/Spi)" } },
        { slot = 5,  name = "Chest",
          bis1 = { name = "Robes of the Lich",  id = 2292,  src = "Early Rare / Quest" },
          bis2 = { name = "Linen Robe",         id = 2568,  src = "Tailoring" },
          bis3 = { name = "Brown Linen Robe",   id = 6238,  src = "Tailoring" },
          ah   = { name = "Silk/Woolen Robe of Eagle", src = "AH BoE (Int/Sta)" } },
        { slot = 10, name = "Hands",
          bis1 = { name = "Woolen Gloves",      id = 2582,  src = "Tailoring" },
          bis2 = { name = "Linen Gloves",       id = 2569,  src = "Tailoring" },
          bis3 = { name = "Heavy Woolen Gloves",id = 4318,  src = "Tailoring" },
          ah   = { name = "Gloves of the Eagle",src = "AH BoE (Int/Sta)" } },
        { slot = 7,  name = "Legs",
          bis1 = { name = "Woolen Pants",       id = 2583,  src = "Tailoring" },
          bis2 = { name = "Pants of the Eagle", id = 14104, src = "World Drop" },
          bis3 = { name = "Simple Kilt",        id = 10045, src = "Vendor" },
          ah   = { name = "Pants of the Owl/Eagle", src = "AH BoE" } },
        { slot = 8,  name = "Feet",
          bis1 = { name = "Soft-soled Linen Boots", id = 2571, src = "Tailoring" },
          bis2 = { name = "Woolen Boots",       id = 2585,  src = "Tailoring" },
          bis3 = { name = "Boots of the Eagle", id = 14111, src = "World Drop" },
          ah   = { name = "Boots of the Eagle", src = "AH BoE (Minor Speed!)" } },
    },
    [2] = { -- Lv 15–22 (DM / WC / SFK)
        { slot = 16, name = "Weapon",
          bis1 = { name = "Emberstone Staff",   id = 5201,  src = "Deadmines (Edwin VanCleef)" },
          bis2 = { name = "Staff of Westfall",  id = 2042,  src = "Quest: The Defias Brotherhood (DM)" },
          bis3 = { name = "Crescent Staff",     id = 6505,  src = "Quest: Leaders of the Fang (WC)" },
          ah   = { name = "Staff of the Eagle", src = "AH BoE (Int/Sta)" } },
        { slot = 18, name = "Wand",
          bis1 = { name = "Cookie's Stirring Rod", id = 5198, src = "Deadmines (Cookie)" },
          bis2 = { name = "Gravestone Scepter", id = 7001,  src = "Quest: Blackfathom Villainy (BFD)" },
          bis3 = { name = "Greater Magic Wand", id = 11288, src = "Enchanting" },
          ah   = { name = "Greater Mystic Wand",src = "AH (Lv20+ Enchanting)" } },
        { slot = 5,  name = "Chest",
          bis1 = { name = "Robes of Arugal",    id = 6324,  src = "SFK (Archmage Arugal)" },
          bis2 = { name = "Robe of the Moccasin", id = 6415, src = "WC (Lord Cobrahn)" },
          bis3 = { name = "Lesser Wizard's Robe", id = 2955, src = "Tailoring" },
          ah   = { name = "Azure Silk Vest",    src = "AH BoE / Tailoring" } },
        { slot = 6,  name = "Waist",
          bis1 = { name = "Belt of Arugal",     id = 6392,  src = "SFK (Archmage Arugal)" },
          bis2 = { name = "Cord of the Eagle",  id = 14114, src = "World Drop" },
          bis3 = { name = "Ghamoo-ra's Bind",   id = 6908,  src = "BFD (Ghamoo-ra)" },
          ah   = { name = "Azure Silk Belt",    src = "AH BoE / Tailoring" } },
        { slot = 15, name = "Cloak",
          bis1 = { name = "Cape of the Brotherhood", id = 5200, src = "Deadmines (VanCleef)" },
          bis2 = { name = "Spidersilk Drape",   id = 4327,  src = "Tailoring" },
          bis3 = { name = "Feline Mantle",      id = 6323,  src = "SFK (Rethilgore)" },
          ah   = { name = "Cloak of the Eagle", src = "AH BoE (Int/Sta)" } },
        { slot = 11, name = "Ring",
          bis1 = { name = "Seal of Wrynn",      id = 2933,  src = "Alliance Quest: Unsent Letter (DM)" },
          bis2 = { name = "Lavishly Jeweled Ring", id = 1156, src = "Deadmines (Gilnid)" },
          bis3 = { name = "Clay Ring of Eagle", id = 11970, src = "World Drop" },
          ah   = { name = "Ring of the Eagle",  src = "AH BoE (Lv18+)" } },
    },
    [3] = { -- Lv 23–30 (BFD / Stock / RFK / Gnomer)
        { slot = 16, name = "Weapon",
          bis1 = { name = "Rod of the Sleepwalker", id = 6905, src = "BFD (Aku'mai)" },
          bis2 = { name = "Staff of the Blessed Seer", id = 6631, src = "RFK (Charlga Razorflank)" },
          bis3 = { name = "Emberstone Staff",   id = 5201,  src = "Deadmines (VanCleef)" },
          ah   = { name = "Staff of Sorcery",   src = "AH BoE (Spell Power!)" } },
        { slot = 18, name = "Wand",
          bis1 = { name = "Gravestone Scepter", id = 7001,  src = "Quest: Blackfathom Villainy (BFD)" },
          bis2 = { name = "Banshee Finger",     id = 10704, src = "Quest (Horde) / Rare" },
          bis3 = { name = "Dancing Flame",      id = 5246,  src = "World Drop" },
          ah   = { name = "Greater Mystic Wand",src = "AH (Huge DPS upgrade!)" } },
        { slot = 3,  name = "Shoulder",
          bis1 = { name = "Berylline Pads",     id = 4197,  src = "World Drop / Rare" },
          bis2 = { name = "Magician's Mantle",  id = 12998, src = "World Drop" },
          bis3 = { name = "Double-stitched Woolen", id = 4314, src = "Tailoring" },
          ah   = { name = "Mantle of the Eagle",src = "AH BoE" } },
        { slot = 5,  name = "Chest",
          bis1 = { name = "Robes of Arugal",    id = 6324,  src = "SFK (Arugal)" },
          bis2 = { name = "Robe of the Magi",   id = 9434,  src = "Tailoring / Rare" },
          bis3 = { name = "Azure Silk Vest",    id = 7058,  src = "Tailoring" },
          ah   = { name = "Robe of Power (Lv33)", src = "AH / Prep Tailoring" } },
        { slot = 7,  name = "Legs",
          bis1 = { name = "Gaze Dreamer Pants", id = 6909,  src = "BFD (Twilight Lord Kelris)" },
          bis2 = { name = "Azure Silk Pants",   id = 7059,  src = "Tailoring" },
          bis3 = { name = "Darkweave Breeches", id = 6742,  src = "Quest / World" },
          ah   = { name = "Pants of the Eagle / Wrath", src = "AH BoE" } },
        { slot = 10, name = "Hands",
          bis1 = { name = "Gold-flecked Gloves",id = 4331,  src = "RFK / World Drop" },
          bis2 = { name = "Phoenix Gloves",     id = 4319,  src = "Tailoring (Fire!)" },
          bis3 = { name = "Hands of Darkness",  id = 4328,  src = "Tailoring" },
          ah   = { name = "Gloves of Arcane/Fire/Frost", src = "AH BoE (+Spell Dmg)" } },
    },
    [4] = { -- Lv 31–38 (SM Library / Armory / Cathedral)
        { slot = 16, name = "Weapon (2H)",
          bis1 = { name = "Illusionary Rod",    id = 7713,  src = "SM Library (Arcanist Doan)" },
          bis2 = { name = "Hypnotic Blade (1H)",id = 7714,  src = "SM Cathedral (Whitemane)" },
          bis3 = { name = "Zum'rah's Vexing Cane", id = 18082, src = "ZF (next bracket)" },
          ah   = { name = "Staff of Jordan (BoE)", src = "AH Epic (Lv35 BiS!)" } },
        { slot = 17, name = "Off-Hand",
          bis1 = { name = "Orb of the Forgotten Seer", id = 7685, src = "SM Library (Doan)" },
          bis2 = { name = "Prophetic Cane",     id = 7555,  src = "World Drop" },
          bis3 = { name = "Umbral Crystal",     id = 6898,  src = "Quest / Rare" },
          ah   = { name = "Orb of Arcane/Fire/Frost", src = "AH BoE (+Spell Dmg)" } },
        { slot = 1,  name = "Head",
          bis1 = { name = "Whitemane's Chapeau",id = 7720,  src = "SM Cathedral (Whitemane)" },
          bis2 = { name = "Robe/Hood of Power", id = 7050,  src = "Tailoring" },
          bis3 = { name = "Azure Silk Hood",    id = 7048,  src = "Tailoring" },
          ah   = { name = "Green Lens of Sorcery", src = "AH / Engi (Huge!)" } },
        { slot = 2,  name = "Neck",
          bis1 = { name = "Triune Amulet",      id = 7722,  src = "SM Cathedral (Whitemane)" },
          bis2 = { name = "Gazlowe's Charm",    id = 10711, src = "Quest" },
          bis3 = { name = "Pulsating Crystalline", id = 13084, src = "World Drop" },
          ah   = { name = "Pendant of the Eagle", src = "AH BoE" } },
        { slot = 5,  name = "Chest",
          bis1 = { name = "Robe of Doan",       id = 7711,  src = "SM Library (Doan)" },
          bis2 = { name = "Robe of Power",      id = 7054,  src = "Tailoring (Lv33)" },
          bis3 = { name = "Dreamweave Vest",    id = 10021, src = "Tailoring (Lv40 soon)" },
          ah   = { name = "Robe of Power",      src = "AH / Tailoring" } },
        { slot = 10, name = "Hands",
          bis1 = { name = "Black Mageweave Gloves", id = 10003, src = "Tailoring" },
          bis2 = { name = "Gloves of the Greatfather", id = 10099, src = "World Drop" },
          bis3 = { name = "Dreamweave Gloves",  id = 10019, src = "Tailoring (Lv40)" },
          ah   = { name = "Gloves of Arcane/Fire/Frost", src = "AH BoE" } },
        { slot = 18, name = "Wand",
          bis1 = { name = "Bonefinger",         id = 13062, src = "World Drop" },
          bis2 = { name = "Rod of the Void",    id = 13063, src = "World Drop" },
          bis3 = { name = "Gravestone Scepter", id = 7001,  src = "BFD Quest" },
          ah   = { name = "Fire/Frost/Arcane Wand", src = "AH (DPS + Int!)" } },
    },
    [5] = { -- Lv 39–46 (ZF / Uldaman / Maraudon)
        { slot = 16, name = "Weapon",
          bis1 = { name = "Charstone Dirk (1H)",id = 17710, src = "Maraudon (Princess)" },
          bis2 = { name = "Zum'rah's Vexing Cane", id = 18082, src = "Zul'Farrak (Witch Doctor)" },
          bis3 = { name = "Illusionary Rod",    id = 7713,  src = "SM Library (Doan)" },
          ah   = { name = "Staff of Jordan / BoE", src = "AH BoE" } },
        { slot = 1,  name = "Head",
          bis1 = { name = "Dreamweave Circlet", id = 10041, src = "Tailoring (Lv45 — Huge!)" },
          bis2 = { name = "Whitemane's Chapeau",id = 7720,  src = "SM Cathedral" },
          bis3 = { name = "Bad Mojo Mask",      id = 9470,  src = "Zul'Farrak" },
          ah   = { name = "Dreamweave Circlet", src = "AH / Tailoring" } },
        { slot = 5,  name = "Chest",
          bis1 = { name = "Dreamweave Vest",    id = 10021, src = "Tailoring (Lv40 — SP!)" },
          bis2 = { name = "Robe of Winter Night", id = 14136, src = "Tailoring (Frost/Shadow)" },
          bis3 = { name = "Robe of Doan",       id = 7711,  src = "SM Library" },
          ah   = { name = "Dreamweave Vest",    src = "AH / Tailoring" } },
        { slot = 10, name = "Hands",
          bis1 = { name = "Dreamweave Gloves",  id = 10019, src = "Tailoring (Lv40 — SP!)" },
          bis2 = { name = "Hands of Power",     id = 13253, src = "LBRS (later)" },
          bis3 = { name = "Mageweave Gloves",   id = 10003, src = "Tailoring" },
          ah   = { name = "Dreamweave Gloves",  src = "AH / Tailoring" } },
        { slot = 11, name = "Ring",
          bis1 = { name = "Eye of Orgrimmar / Songstone", id = 12545, src = "Quest (later)" },
          bis2 = { name = "Underworld Band",    id = 1980,  src = "World Drop" },
          bis3 = { name = "Ring of the Eagle",  id = 11970, src = "World Drop" },
          ah   = { name = "Freezing Band (Lv47)", src = "AH Epic (BiS Frost!)" } },
        { slot = 13, name = "Trinket",
          bis1 = { name = "Nifty Stopwatch",    id = 2820,  src = "Quest: Badlands (Run speed!)" },
          bis2 = { name = "Gnomish Death Ray",  id = 10645, src = "Engineering" },
          bis3 = { name = "Arena Grand Master", id = 19024, src = "STV Arena" },
          ah   = { name = "Rune of the Guard Captain", src = "Quest (Hinterlands)" } },
    },
    [6] = { -- Lv 47–53 (Sunken Temple / Early BRD)
        { slot = 16, name = "Weapon",
          bis1 = { name = "Spire of Hakkar",    id = 10844, src = "Sunken Temple (Jammal'an)" },
          bis2 = { name = "Charstone Dirk",     id = 17710, src = "Maraudon (Princess)" },
          bis3 = { name = "Kindling Stave",     id = 11750, src = "BRD (Pyromancer)" },
          ah   = { name = "Staff of Sorcery / BoE", src = "AH BoE" } },
        { slot = 1,  name = "Head",
          bis1 = { name = "Dreamweave Circlet", id = 10041, src = "Tailoring" },
          bis2 = { name = "Jammal'an's Hood",   id = 10845, src = "Sunken Temple" },
          bis3 = { name = "Magister's Crown",   id = 16686, src = "UBRS (later)" },
          ah   = { name = "Lens of the Eagle / Sorcery", src = "AH / Engi" } },
        { slot = 3,  name = "Shoulder",
          bis1 = { name = "Boreal Mantle",      id = 11782, src = "BRD (Bael'Gar — Frost!)" },
          bis2 = { name = "Kentic Amice",       id = 11624, src = "BRD (Ambassador)" },
          bis3 = { name = "Elder Wizard's Mantle", id = 14122, src = "World Drop" },
          ah   = { name = "Mantle of Spell Power", src = "AH BoE (+SP)" } },
        { slot = 8,  name = "Feet",
          bis1 = { name = "Omnicast Boots",     id = 11822, src = "BRD (Fineous)" },
          bis2 = { name = "Greaves of Withering Despair", id = 22240, src = "BRD" },
          bis3 = { name = "Boots of the Eagle", id = 14111, src = "World Drop" },
          ah   = { name = "Shadoweave Boots",   src = "AH / Tailoring" } },
        { slot = 13, name = "Trinket",
          bis1 = { name = "Burst of Knowledge", id = 11832, src = "BRD (Emperor — Arcane!)" },
          bis2 = { name = "Briarwood Reed",     id = 12930, src = "UBRS (Jed — next)" },
          bis3 = { name = "Second Wind",        id = 11819, src = "BRD (Golem Lord)" },
          ah   = { name = "Eye of the Beast (Quest)", src = "LBRS/UBRS Chain!" } },
        { slot = 18, name = "Wand",
          bis1 = { name = "Pyric Caduceus",     id = 11748, src = "BRD (Incendius)" },
          bis2 = { name = "Banshee Finger",     id = 10704, src = "World / Rare" },
          bis3 = { name = "Bonecreeper Stylus", id = 13938, src = "Scholo (next)" },
          ah   = { name = "Wand of Arcane/Fire/Frost", src = "AH BoE (+Spell Dmg)" } },
    },
    [7] = { -- Lv 54–59 (BRD / LBRS / Scholo / Strat / DM)
        { slot = 16, name = "Weapon",
          bis1 = { name = "Rod of the Ogre Magi", id = 18534, src = "DM:N Tribute Chest" },
          bis2 = { name = "Witchblade (1H)",    id = 13964, src = "Scholomance (Quest)" },
          bis3 = { name = "Blade of the New Moon", id = 18372, src = "DM:W (Illyanna)" },
          ah   = { name = "Staff of Hale Magefire", src = "AH BoE (Rare)" } },
        { slot = 1,  name = "Head",
          bis1 = { name = "Spellweaver's Turban", id = 22267, src = "UBRS (Rend Blackhand)" },
          bis2 = { name = "Crown of the Ogre King", id = 18526, src = "DM:N Tribute" },
          bis3 = { name = "Magister's Crown",   id = 16686, src = "UBRS (Beast)" },
          ah   = { name = "Crimson Felt Hat",   id = 18727, src = "Strat Live (Magistrate)" } },
        { slot = 5,  name = "Chest",
          bis1 = { name = "Robe of Everlasting Night", id = 18385, src = "DM:W (Tendris)" },
          bis2 = { name = "Robe of the Archmage", id = 14152, src = "Tailoring (BoP Bis!)" },
          bis3 = { name = "Bloodvine Vest",     id = 19682, src = "Tailoring (ZG Mats)" },
          ah   = { name = "Bloodvine Vest",     src = "AH (Huge Hit% + Crit!)" } },
        { slot = 6,  name = "Waist",
          bis1 = { name = "Thuzadin Sash",      id = 18740, src = "Strat UD (Baroness)" },
          bis2 = { name = "Ban'thok Sash",      id = 11662, src = "BRD (Ok'thor)" },
          bis3 = { name = "Belt of the Archmage", id = 18405, src = "Tailoring" },
          ah   = { name = "Belt of Untapped Power", src = "AH BoE" } },
        { slot = 15, name = "Cloak",
          bis1 = { name = "Archivist Cape",     id = 13386, src = "Strat Live (Archivist)" },
          bis2 = { name = "Phantasmal Cloak",   id = 18689, src = "Scholo (Gandling)" },
          bis3 = { name = "Spritecaster Cape",  id = 11623, src = "BRD (Houndmaster)" },
          ah   = { name = "Cloak of the Necropolis", src = "Later Raid" } },
        { slot = 13, name = "Trinket",
          bis1 = { name = "Briarwood Reed",     id = 12930, src = "UBRS (Jed Runewatcher)" },
          bis2 = { name = "Burst of Knowledge", id = 11832, src = "BRD (Emperor)" },
          bis3 = { name = "Eye of the Beast",   id = 13968, src = "Quest: General Drakkisath" },
          ah   = { name = "Darkmoon Card: Blue Dragon", src = "AH / Darkmoon" } },
        { slot = 18, name = "Wand",
          bis1 = { name = "Skul's Ghastly Touch", id = 13396, src = "Strat Live (Skul)" },
          bis2 = { name = "Bonecreeper Stylus", id = 13938, src = "Scholomance" },
          bis3 = { name = "Stormrager",         id = 18483, src = "Quest (DM)" },
          ah   = { name = "Touch of Chaos (ZG)",src = "ZG Raid" } },
    },
    [8] = { -- Lv 60 (Pre-BiS & Raid Entry — WoW Forever 17% Hit Cap!)
        { slot = 16, name = "Weapon",
          bis1 = { name = "Azuresong Mageblade", id = 17103, src = "MC (Golemagg)" },
          bis2 = { name = "Claw of Chromaggus", id = 19347, src = "BWL (Chromaggus)" },
          bis3 = { name = "Rod of the Ogre Magi", id = 18534, src = "DM:N Tribute" },
          ah   = { name = "Enchant: +30 SP / Spellblasting", src = "AH Enchant Scroll" } },
        { slot = 17, name = "Off-Hand",
          bis1 = { name = "Scepter of the Unholy", id = 13349, src = "Strat UD (Baron)" },
          bis2 = { name = "Sapphiron's Left Eye", id = 23049, src = "Naxx (Sapphiron)" },
          bis3 = { name = "Tome of Fiery Arcana", id = 19311, src = "AV Exalted (Fire)" },
          ah   = { name = "Tome of Arcane/Frost", src = "AH / Rep" } },
        { slot = 1,  name = "Head",
          bis1 = { name = "Spellweaver's Turban", id = 22267, src = "UBRS (Rend — +2% Hit!)" },
          bis2 = { name = "Mish'undare",        id = 19375, src = "BWL (Nefarian)" },
          bis3 = { name = "Crown of the Ogre King", id = 18526, src = "DM:N Tribute" },
          ah   = { name = "Arcanum of Focus (+8 SP)", src = "Head Enchant!" } },
        { slot = 5,  name = "Chest",
          bis1 = { name = "Bloodvine Vest",     id = 19682, src = "Tailoring / AH (+2% Hit!)" },
          bis2 = { name = "Robe of the Archmage", id = 14152, src = "Tailoring (BoP)" },
          bis3 = { name = "Robe of Volatile Power", id = 19145, src = "MC (Magmadar)" },
          ah   = { name = "Bloodvine Vest",     src = "AH (Best Gold Buy!)" } },
        { slot = 7,  name = "Legs",
          bis1 = { name = "Bloodvine Leggings", id = 19683, src = "Tailoring / AH (+1% Hit!)" },
          bis2 = { name = "Netherwind Pants",   id = 16915, src = "MC (Ragnaros)" },
          bis3 = { name = "Skyshroud Leggings", id = 13170, src = "LBRS (Omokk)" },
          ah   = { name = "Bloodvine Leggings", src = "AH (Core Hit Piece)" } },
        { slot = 8,  name = "Feet",
          bis1 = { name = "Bloodvine Boots",    id = 19684, src = "Tailoring / AH (+1% Hit!)" },
          bis2 = { name = "Omnicast Boots",     id = 11822, src = "BRD (Fineous)" },
          bis3 = { name = "Snowblind Shoes",    id = 19131, src = "Azuregos" },
          ah   = { name = "Bloodvine Boots",    src = "AH (3pc Set Bonus!)" } },
        { slot = 11, name = "Ring",
          bis1 = { name = "Band of Dark Dominion", id = 21179, src = "AQ40 (C'Thun)" },
          bis2 = { name = "Rosewine Circle",    id = 13178, src = "UBRS (Drakkisath)" },
          bis3 = { name = "Ring of Spell Power",id = 19147, src = "MC" },
          ah   = { name = "Freezing Band",      src = "AH Epic" } },
        { slot = 13, name = "Trinket",
          bis1 = { name = "Neltharion's Tear",  id = 19379, src = "BWL (Nefarian — +2% Hit!)" },
          bis2 = { name = "Talisman of Ephemeral Power", id = 18820, src = "MC (ToEP)" },
          bis3 = { name = "Mind Quickening Gem",id = 19339, src = "BWL (Arcane!)" },
          ah   = { name = "Zandalarian Hero Charm", src = "ZG (Heart quest)" } },
    },
}

local function DetectBracketForPlayer()
    local lv = NS.Readable(UnitLevel and UnitLevel("player")) or 60
    for i = 1, #BRACKETS do
        if lv >= BRACKETS[i].minLv and lv <= BRACKETS[i].maxLv then
            return BRACKETS[i].key
        end
    end
    return 8
end

local function IsItemOwnedOrEquipped(itemID)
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

local function SearchAHForName(name)
    if not name or name == "" then return end
    if C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
        local sorts = (Enum and Enum.AuctionHouseSortOrder) and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}
        pcall(C_AuctionHouse.SendBrowseQuery, { searchString = name, sorts = sorts, filters = {} })
        NS.Print("|cff69ccf0[Gear Roadmap]|r Searching AH for: |cffffd233" .. name .. "|r")
    else
        NS.Print("|cff69ccf0[Gear Roadmap]|r Open the AH first to search |cffffd233" .. name .. "|r!")
    end
end

function RM:SelectBracket(idx)
    self.selectedBracket = idx or DetectBracketForPlayer()
    if not self.frame then return end
    local br = BRACKETS[self.selectedBracket] or BRACKETS[1]
    local playerLv = NS.Readable(UnitLevel and UnitLevel("player")) or 60
    local sm = NS.GetSpecMeta and NS.GetSpecMeta() or { hex = "|cff69ccf0", name = "Mage" }

    self.title:SetText(string.format("%sVRK Gear Roadmap|r  |cffffd233%s|r  |cff88bbff(%s)|r", sm.hex, br.label, br.sub))
    self.tipTxt:SetText("|cffffcc33Tip:|r " .. br.tip)

    for i = 1, #self.bracketBtns do
        local b = self.bracketBtns[i]
        local isSel = (i == self.selectedBracket)
        local isCur = (playerLv >= BRACKETS[i].minLv and playerLv <= BRACKETS[i].maxLv)
        b:SetBackdropColor(isSel and 0.28 or 0.10, isSel and 0.18 or 0.08, isSel and 0.52 or 0.16, 0.95)
        if isSel then b:SetBackdropBorderColor(0.35, 1.00, 0.55, 1.0)
        elseif isCur then b:SetBackdropBorderColor(0.45, 0.78, 1.00, 0.95)
        else b:SetBackdropBorderColor(0.30, 0.25, 0.45, 0.75) end
    end

    local entries = ROADMAP_DB[self.selectedBracket] or {}
    for i = 1, #self.rows do
        local r = self.rows[i]
        local e = entries[i]
        if e then
            r.entry = e
            local eqTex = GetInventoryItemTexture and NS.Readable(GetInventoryItemTexture("player", e.slot))
            r.slotIcon:SetTexture(eqTex or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
            r.slotName:SetText(e.name)

            local owned1, eq1 = IsItemOwnedOrEquipped(e.bis1.id)
            local tag1 = eq1 and " |cff22ff66[EQ]|r" or (owned1 and " |cff69ccf0[OWN]|r" or "")
            r.bis1Name:SetText("|cffffd233★ " .. e.bis1.name .. "|r" .. tag1)
            r.bis1Src:SetText(e.bis1.src)

            local s2 = e.bis2 and ("2. " .. e.bis2.name .. " |cff888899(" .. e.bis2.src .. ")|r") or ""
            local s3 = e.bis3 and ("3. " .. e.bis3.name .. " |cff888899(" .. e.bis3.src .. ")|r") or ""
            r.altText:SetText(s2 .. (s3 ~= "" and ("\n" .. s3) or ""))

            r.ahName:SetText("|cff69ccf0" .. (e.ah and e.ah.name or "-") .. "|r")
            r.ahSrc:SetText(e.ah and e.ah.src or "")
            r:Show()
        else
            r.entry = nil
            r:Hide()
        end
    end
end

function RM:Init()
    if self.frame then return end
    local f = CreateFrame("Frame", "VRKMageGearRoadmap", UIParent, "BackdropTemplate")
    f:SetSize(780, 520); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    f:SetBackdropColor(0.04, 0.04, 0.09, 0.98); f:SetBackdropBorderColor(0.50, 0.38, 0.92, 1.0)
    if UISpecialFrames then
        local exists = false
        for i = 1, #UISpecialFrames do if UISpecialFrames[i] == "VRKMageGearRoadmap" then exists = true end end
        if not exists then table.insert(UISpecialFrames, "VRKMageGearRoadmap") end
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    self.title = title

    local myLvBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    myLvBtn:SetSize(82, 22); myLvBtn:SetPoint("TOPRIGHT", -34, -10); myLvBtn:SetText("My Level")
    myLvBtn:SetScript("OnClick", function() RM:SelectBracket(DetectBracketForPlayer()) end)

    local miniBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    miniBtn:SetSize(92, 22); miniBtn:SetPoint("RIGHT", myLvBtn, "LEFT", -6, 0); miniBtn:SetText("Zygor Tracker")
    miniBtn:SetScript("OnClick", function() RM:ToggleZygorTracker() end)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24); closeBtn:SetPoint("TOPRIGHT", -5, -6)

    local tipTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tipTxt:SetPoint("TOPLEFT", 16, -34); tipTxt:SetWidth(730); tipTxt:SetJustifyH("LEFT")
    self.tipTxt = tipTxt

    -- Left Sidebar: 8 Level Brackets
    self.bracketBtns = {}
    for i = 1, #BRACKETS do
        local br = BRACKETS[i]
        local b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b:SetSize(124, 48)
        b:SetPoint("TOPLEFT", 14, -58 - (i - 1) * 53)
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        local l1 = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        l1:SetPoint("TOPLEFT", 8, -8); l1:SetText(br.label)
        local l2 = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        l2:SetPoint("BOTTOMLEFT", 8, 8); l2:SetText(br.sub)
        b:SetScript("OnClick", function() RM:SelectBracket(i) end)
        self.bracketBtns[i] = b
    end

    -- Column Header Bar
    local hdr = CreateFrame("Frame", nil, f, "BackdropTemplate")
    hdr:SetSize(618, 20); hdr:SetPoint("TOPLEFT", 146, -58)
    hdr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    hdr:SetBackdropColor(0.14, 0.12, 0.28, 0.95)
    local function AddH(txt, x)
        local fs = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", x, 0); fs:SetText(txt)
    end
    AddH("Slot", 8)
    AddH("1st BiS (Where it drops)", 90)
    AddH("2nd / 3rd BiS Alternatives", 268)
    AddH("AH / BoE Option", 458)

    -- 8 Slot Rows
    self.rows = {}
    for i = 1, 8 do
        local r = CreateFrame("Frame", nil, f, "BackdropTemplate")
        r:SetSize(618, 50)
        r:SetPoint("TOPLEFT", 146, -80 - (i - 1) * 53)
        r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        r:SetBackdropColor(0.08, 0.08, 0.15, (i % 2 == 0) and 0.92 or 0.72)
        r:SetBackdropBorderColor(0.24, 0.22, 0.40, 0.65)

        local sIcon = r:CreateTexture(nil, "ARTWORK"); sIcon:SetSize(28, 28); sIcon:SetPoint("LEFT", 6, 0); sIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92); r.slotIcon = sIcon
        local sName = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        sName:SetPoint("LEFT", sIcon, "RIGHT", 5, 0); sName:SetWidth(48); sName:SetJustifyH("LEFT"); r.slotName = sName

        local b1 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b1:SetPoint("TOPLEFT", 90, -8); b1:SetWidth(174); b1:SetJustifyH("LEFT"); b1:SetWordWrap(false); r.bis1Name = b1
        local b1s = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        b1s:SetPoint("TOPLEFT", b1, "BOTTOMLEFT", 0, -4); b1s:SetWidth(174); b1s:SetJustifyH("LEFT"); b1s:SetWordWrap(false); r.bis1Src = b1s

        local alt = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        alt:SetPoint("TOPLEFT", 268, -7); alt:SetWidth(186); alt:SetJustifyH("LEFT"); alt:SetSpacing(3); r.altText = alt

        local ahN = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        ahN:SetPoint("TOPLEFT", 458, -8); ahN:SetWidth(104); ahN:SetJustifyH("LEFT"); ahN:SetWordWrap(false); r.ahName = ahN
        local ahS = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        ahS:SetPoint("TOPLEFT", ahN, "BOTTOMLEFT", 0, -4); ahS:SetWidth(104); ahS:SetJustifyH("LEFT"); ahS:SetWordWrap(false); r.ahSrc = ahS

        local ahBtn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        ahBtn:SetSize(48, 22); ahBtn:SetPoint("RIGHT", -6, 0); ahBtn:SetText("AH")
        ahBtn:SetScript("OnClick", function()
            if r.entry and r.entry.ah then SearchAHForName(r.entry.ah.name)
            elseif r.entry and r.entry.bis1 then SearchAHForName(r.entry.bis1.name) end
        end)

        r:EnableMouse(true)
        r:SetScript("OnEnter", function(selfR)
            selfR:SetBackdropBorderColor(0.55, 0.45, 0.95, 1.0)
            local e = selfR.entry
            if e and e.bis1 and e.bis1.id then
                GameTooltip:SetOwner(selfR, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. e.bis1.id)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("|cffffd2331st BiS Source:|r " .. e.bis1.src)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(selfR)
            selfR:SetBackdropBorderColor(0.24, 0.22, 0.40, 0.65)
            GameTooltip:Hide()
        end)
        r:Hide()
        self.rows[i] = r
    end

    local footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOMLEFT", 16, 10)
    footer:SetText("Hover any row for live 1st BiS tooltip  |  Click 'AH' button to search Auction House directly  |  [EQ] = Equipped, [OWN] = In Bags")

    f:Hide()
    self.frame = f
end

function RM:Toggle()
    if not self.frame then self:Init() end
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:SelectBracket(DetectBracketForPlayer())
        self.frame:Show()
    end
end

-- ============================================================================
-- ZYGOR-STYLE INTERACTIVE STEP-BY-STEP TRACKER (VRKMageZygorTracker)
-- Shows 1 actionable gear goal at a time with progress bar, < > nav,
-- auto-detection of [EQ]/[OWN], Done checkbox, live tooltip & AH button!
-- ============================================================================
function RM:GetZygorSteps(bracketIdx)
    return ROADMAP_DB[bracketIdx] or ROADMAP_DB[DetectBracketForPlayer()] or {}
end

function RM:UpdateZygorTracker()
    if not self.zygorFrame then return end
    local bIdx = self.zygorBracket or DetectBracketForPlayer()
    local br = BRACKETS[bIdx] or BRACKETS[1]
    local steps = self:GetZygorSteps(bIdx)
    local total = #steps
    if total == 0 then return end

    VRKMageDB = VRKMageDB or {}
    VRKMageDB.roadmapDone = VRKMageDB.roadmapDone or {}

    local doneCount = 0
    for i = 1, total do
        local st = steps[i]
        local owned = IsItemOwnedOrEquipped(st.bis1.id)
        if owned or VRKMageDB.roadmapDone[st.bis1.id or st.name] then
            doneCount = doneCount + 1
        end
    end

    self.zygorStep = math.max(1, math.min(total, self.zygorStep or 1))
    local cur = steps[self.zygorStep]
    local owned, eq = IsItemOwnedOrEquipped(cur.bis1.id)
    local manualDone = VRKMageDB.roadmapDone[cur.bis1.id or cur.name] == true
    local isDone = owned or manualDone

    self.zTitle:SetText(string.format("|cff69ccf0VRK Guide|r |cffffd233%s|r  |cffaaaaaa(%d/%d)|r", br.label, self.zygorStep, total))
    self.zBar:SetMinMaxValues(0, total)
    self.zBar:SetValue(doneCount)
    self.zBarTxt:SetText(string.format("%d/%d Done (%.0f%%)", doneCount, total, (doneCount / total) * 100))

    local iconFn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    local tex = "Interface\\Icons\\INV_Misc_QuestionMark"
    if iconFn and cur.bis1.id then
        local okI, t = pcall(iconFn, cur.bis1.id)
        if okI and NS.Readable(t) then tex = t end
    end
    self.zIcon:SetTexture(tex)
    self.zCurEntry = cur

    local tag = eq and " |cff22ff66[EQ]|r" or (owned and " |cff69ccf0[OWN]|r" or (manualDone and " |cff33ff99[✓]|r" or ""))
    self.zStepTitle:SetText(string.format("%s: |cffffd233%s|r%s", cur.name, cur.bis1.name, tag))
    self.zStepSrc:SetText("|cff88bbffDrop/Src:|r " .. cur.bis1.src)
    self.zStepAlt:SetText("|cff9999aaAH:|r " .. (cur.ah and cur.ah.name or "-") .. "  |cff777788(Alt: " .. (cur.bis2 and cur.bis2.name or "-") .. ")|r")
    self.zDoneBtn:SetText(isDone and "✓ Done" or "Mark Done")
    self.zBar:SetStatusBarColor(isDone and 0.20 or 0.45, isDone and 0.95 or 0.65, isDone and 0.45 or 1.00, 0.95)
end

function RM:ToggleZygorTracker()
    if not self.zygorFrame then
        local f = CreateFrame("Frame", "VRKMageZygorTracker", UIParent, "BackdropTemplate")
        f:SetSize(306, 134); f:SetPoint("RIGHT", UIParent, "RIGHT", -24, 100); f:SetFrameStrata("MEDIUM")
        f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.04, 0.10, 0.95); f:SetBackdropBorderColor(0.45, 0.85, 0.55, 0.95)

        local zTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        zTitle:SetPoint("TOPLEFT", 10, -8); self.zTitle = zTitle

        local closeB = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeB:SetSize(18, 18); closeB:SetPoint("TOPRIGHT", -2, -2)
        closeB:SetScript("OnClick", function() f:Hide() end)

        local expandB = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        expandB:SetSize(44, 16); expandB:SetPoint("RIGHT", closeB, "LEFT", -2, 0); expandB:SetText("Full")
        expandB:SetScript("OnClick", function() RM:Toggle() end)

        -- Zygor-style Progress Bar
        local bar = CreateFrame("StatusBar", nil, f, "BackdropTemplate")
        bar:SetSize(286, 12); bar:SetPoint("TOPLEFT", 10, -24)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" }); bar:SetBackdropColor(0.12, 0.12, 0.22, 0.95)
        local bTxt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bTxt:SetPoint("CENTER"); bTxt:SetFont("Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
        self.zBar = bar; self.zBarTxt = bTxt

        -- Active Step Item Icon (live tooltip on hover!)
        local iconFrame = CreateFrame("Frame", nil, f)
        iconFrame:SetSize(38, 38); iconFrame:SetPoint("TOPLEFT", 10, -44); iconFrame:EnableMouse(true)
        local iconTex = iconFrame:CreateTexture(nil, "ARTWORK"); iconTex:SetAllPoints(); iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        iconFrame:SetScript("OnEnter", function(sf)
            if self.zCurEntry and self.zCurEntry.bis1 and self.zCurEntry.bis1.id then
                GameTooltip:SetOwner(sf, "ANCHOR_LEFT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.zCurEntry.bis1.id)
                GameTooltip:Show()
            end
        end)
        iconFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.zIcon = iconTex

        local sTitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sTitle:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 8, -1); sTitle:SetWidth(238); sTitle:SetJustifyH("LEFT"); sTitle:SetWordWrap(false)
        self.zStepTitle = sTitle

        local sSrc = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        sSrc:SetPoint("TOPLEFT", sTitle, "BOTTOMLEFT", 0, -3); sSrc:SetWidth(238); sSrc:SetJustifyH("LEFT"); sSrc:SetWordWrap(false)
        self.zStepSrc = sSrc

        local sAlt = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        sAlt:SetPoint("TOPLEFT", sSrc, "BOTTOMLEFT", 0, -3); sAlt:SetWidth(238); sAlt:SetJustifyH("LEFT"); sAlt:SetWordWrap(false)
        self.zStepAlt = sAlt

        -- Bottom Action Row (< | > | AH | Info | Mark Done)
        local prevB = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        prevB:SetSize(28, 22); prevB:SetPoint("BOTTOMLEFT", 10, 8); prevB:SetText("<")
        prevB:SetScript("OnClick", function()
            RM.zygorStep = math.max(1, (RM.zygorStep or 1) - 1)
            RM:UpdateZygorTracker()
        end)

        local nextB = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        nextB:SetSize(28, 22); nextB:SetPoint("LEFT", prevB, "RIGHT", 4, 0); nextB:SetText(">")
        nextB:SetScript("OnClick", function()
            local steps = RM:GetZygorSteps(RM.zygorBracket or DetectBracketForPlayer())
            RM.zygorStep = math.min(#steps, (RM.zygorStep or 1) + 1)
            RM:UpdateZygorTracker()
        end)

        local ahB = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        ahB:SetSize(52, 22); ahB:SetPoint("LEFT", nextB, "RIGHT", 6, 0); ahB:SetText("AH")
        ahB:SetScript("OnClick", function()
            if RM.zCurEntry and RM.zCurEntry.ah then SearchAHForName(RM.zCurEntry.ah.name)
            elseif RM.zCurEntry then SearchAHForName(RM.zCurEntry.bis1.name) end
        end)

        local srcB = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        srcB:SetSize(64, 22); srcB:SetPoint("LEFT", ahB, "RIGHT", 4, 0); srcB:SetText("Source")
        srcB:SetScript("OnClick", function()
            if RM.zCurEntry then
                NS.Print(string.format("|cff69ccf0[VRK Guide]|r |cffffd233%s|r -> %s  |  Alt: %s  |  AH: %s",
                    RM.zCurEntry.bis1.name, RM.zCurEntry.bis1.src,
                    (RM.zCurEntry.bis2 and RM.zCurEntry.bis2.name or "-"),
                    (RM.zCurEntry.ah and RM.zCurEntry.ah.name or "-")))
            end
        end)

        local doneB = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        doneB:SetSize(96, 22); doneB:SetPoint("BOTTOMRIGHT", -10, 8); doneB:SetText("Mark Done")
        doneB:SetScript("OnClick", function()
            if not RM.zCurEntry then return end
            VRKMageDB = VRKMageDB or {}
            VRKMageDB.roadmapDone = VRKMageDB.roadmapDone or {}
            local key = RM.zCurEntry.bis1.id or RM.zCurEntry.name
            local nowDone = not VRKMageDB.roadmapDone[key]
            VRKMageDB.roadmapDone[key] = nowDone or nil
            if nowDone then
                local steps = RM:GetZygorSteps(RM.zygorBracket or DetectBracketForPlayer())
                if (RM.zygorStep or 1) < #steps then RM.zygorStep = (RM.zygorStep or 1) + 1 end
            end
            RM:UpdateZygorTracker()
        end)
        self.zDoneBtn = doneB

        f:Hide()
        self.zygorFrame = f
    end

    if self.zygorFrame:IsShown() then
        self.zygorFrame:Hide()
    else
        self.zygorBracket = DetectBracketForPlayer()
        self:UpdateZygorTracker()
        self.zygorFrame:Show()
    end
end
