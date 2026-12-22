local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- MacroAndPrepSuite.lua — VRK_Mage v6.7.0 (#991–#1010)
-- #991 Spec-Aware Macro Pack Auditor (slot usage & presence)
-- #992 Smart Macro Generator v2 (combat-safe, Water/Food + utility)
-- #993 Duplicate & Broken Macro Detector
-- #994 Pre-Raid Readiness Score (0-100%)
-- #995 Reagent Restock Gold Estimator
-- #996 Conjure Tier & Inventory Matrix
-- #997 Mana Gem Upgrade Reminder
-- #998 Gear Enchant & Missing-Slot Auditor
-- #999 Hit-Cap & Talent-Adjusted Planner (Lv60 Dungeon/Raid)
-- #1000 Resistance Gear Readiness Checker (FR/FrR/NR/SR/AR)
-- #1001 Bank/Bag Duplicate Equipment Finder
-- #1002 Hearthstone / Crucial Reagent Protection Check
-- #1003 Weapon Oil Remaining-Time Alert (<5m warning)
-- #1004 Profession Material & Bag Stock Checker
-- #1005 Consumable Quick-Restock Shopping List
-- #1006 Group Buff-Sync Coverage Check (Fort/MotW/BoW/AI/SP)
-- #1007 Empty Bag Space Warning + Vendor Junk Estimate
-- #1008 Auto-Equip Spec Gear Set Reminder (OOC, non-forced)
-- #1009 Alt Mail Prep Helper (incl. slow 2H upgrades for Vraku Pala)
-- #1010 /vrkmage prep, enchants, hitcap, rescheck, macrocheck, altmail
-- ============================================================
local MP = {}
NS.MacroAndPrepSuite = MP

local REAGENT_COSTS = {
    [17031] = 1000, -- Rune of Teleportation (10s)
    [17032] = 2000, -- Rune of Portals (20s)
    [17020] = 1000, -- Arcane Powder (10s)
    [17056] = 7,    -- Light Feather (7c)
}

local ENCHANT_SLOTS = {
    { slot = 1,  name = "Head" },
    { slot = 3,  name = "Shoulder" },
    { slot = 5,  name = "Chest" },
    { slot = 7,  name = "Legs" },
    { slot = 8,  name = "Feet" },
    { slot = 9,  name = "Wrist" },
    { slot = 10, name = "Hands" },
    { slot = 15, name = "Back" },
    { slot = 16, name = "MainHand" },
}

local lastOilWarn = 0
local lastBagWarn = 0

local function FormatGold(c)
    c = math.floor(math.max(0, c or 0))
    local g = math.floor(c / 10000)
    local s = math.floor((c % 10000) / 100)
    if g > 0 then return string.format("%dg %ds", g, s) end
    return string.format("%ds", s)
end

local function IterBags(fn)
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    for bag = 0, maxBag do
        local slots = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(slots) == "number" then
            for s = 1, slots do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, s))
                if type(link) == "string" then
                    fn(bag, s, link)
                end
            end
        end
    end
end

-- #991 & #993 Macro Auditor + Broken/Duplicate Macro Detector
function MP:AuditMacros()
    if not (GetNumMacros and GetMacroInfo) then
        NS.Print("Macro API unavailable.")
        return
    end
    local okN, numAcc, numChar = pcall(GetNumMacros)
    if not okN then return end
    numAcc, numChar = NS.Readable(numAcc) or 0, NS.Readable(numChar) or 0
    local seenBodies, dups, empty, recommended = {}, {}, 0, {
        ["VRK_CS"] = false, ["VRK_Poly"] = false, ["VRK_Decurse"] = false,
        ["VRK_Block"] = false, ["VRK_Drink"] = false,
    }
    local function CheckIdx(idx)
        local ok, name, _, body = pcall(GetMacroInfo, idx)
        if not ok then return end
        name, body = NS.Readable(name), NS.Readable(body)
        if type(name) ~= "string" then return end
        if recommended[name] ~= nil then recommended[name] = true end
        local trimmed = string.gsub(body or "", "^%s*(.-)%s*$", "%1")
        if trimmed == "" then
            empty = empty + 1
        elseif seenBodies[trimmed] then
            dups[#dups + 1] = name .. "=" .. seenBodies[trimmed]
        else
            seenBodies[trimmed] = name
        end
    end
    for i = 1, numAcc do CheckIdx(i) end
    for i = 121, 120 + numChar do CheckIdx(i) end
    local missing = {}
    for k, ok in pairs(recommended) do if not ok then missing[#missing + 1] = k end end
    table.sort(missing)
    NS.Print(string.format("|cff69ccf0=== Macro Audit ===|r Global: %d/120 | Char: %d/18 | Empty: %d | Dupes: %d",
        numAcc, numChar, empty, #dups))
    if #dups > 0 then NS.Print("  Duplicates: " .. table.concat(dups, ", ")) end
    if #missing > 0 then NS.Print("  Missing VRK pack: " .. table.concat(missing, ", ") .. " (run |cff69ccf0/vrkmage macv2|r)") end
end

-- #992 Smart Macro Generator v2 (combat-safe, opt-in)
function MP:CreateUtilityMacros()
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("|cffff5555Cannot create macros during combat!|r")
        return
    end
    if not (CreateMacro and GetMacroIndexByName) then return end
    local defs = {
        { "VRK_CS",      "INV_MISC_QUESTIONMARK", "#showtooltip Counterspell\n/stopcasting\n/cast [@focus,harm,nodead][] Counterspell" },
        { "VRK_Poly",    "INV_MISC_QUESTIONMARK", "#showtooltip Polymorph\n/cast [@mouseover,harm,nodead][] Polymorph" },
        { "VRK_Decurse", "INV_MISC_QUESTIONMARK", "#showtooltip Remove Lesser Curse\n/cast [@mouseover,help,nodead][@player] Remove Lesser Curse" },
        { "VRK_Block",   "INV_MISC_QUESTIONMARK", "#showtooltip Ice Block\n/stopcasting\n/cast Ice Block" },
        { "VRK_Drink",   "INV_MISC_QUESTIONMARK", "#showtooltip\n/use [mod:shift] item:22895; [mod:shift] item:8076; [mod:shift] item:8075; [nomod] item:8079; [nomod] item:8078; [nomod] item:8077" },
    }
    local created, skipped = 0, 0
    for i = 1, #defs do
        local name, icon, body = defs[i][1], defs[i][2], defs[i][3]
        local okI, idx = pcall(GetMacroIndexByName, name)
        if okI and (NS.Readable(idx) or 0) == 0 then
            local okC = pcall(CreateMacro, name, icon, body, true)
            if okC then created = created + 1 else skipped = skipped + 1 end
        else
            skipped = skipped + 1
        end
    end
    NS.Print(string.format("|cff33ff99[MacroPack v2]|r Created %d, skipped %d (existing/full).", created, skipped))
end

-- #995 Reagent Restock Gold Estimator
function MP:GetReagentRestockCost()
    local targets = (VRKMageDB and VRKMageDB.reagentTargets) or { [17031] = 10, [17032] = 10, [17020] = 20, [17056] = 10 }
    local totalCopper, items = 0, {}
    for i = 1, #NS.REAGENTS do
        local r = NS.REAGENTS[i]
        local want = targets[r.id] or r.defaultBuy
        local have = NS.GetItemCountSafe(r.id)
        local need = math.max(0, want - have)
        if need > 0 then
            local c = need * (REAGENT_COSTS[r.id] or 0)
            totalCopper = totalCopper + c
            items[#items + 1] = string.format("%dx %s (%s)", need, r.name, FormatGold(c))
        end
    end
    return totalCopper, items
end

-- #996 Conjure Tier & #997 Mana Gem Upgrade Reminder
function MP:GetConjureStatus()
    local water, food, gems = 0, 0, 0
    for i = 1, #NS.CONJURED_WATER_IDS do water = water + NS.GetItemCountSafe(NS.CONJURED_WATER_IDS[i]) end
    for i = 1, #NS.CONJURED_FOOD_IDS do food = food + NS.GetItemCountSafe(NS.CONJURED_FOOD_IDS[i]) end
    local bestBagGemIdx = 99
    for i = 1, #NS.MANA_GEMS do
        local cnt = NS.GetItemCountSafe(NS.MANA_GEMS[i].id)
        gems = gems + cnt
        if cnt > 0 and i < bestBagGemIdx then bestBagGemIdx = i end
    end
    local knownUpgrade = nil
    local gemSpells = {
        { idx = 1, spell = "Conjure Mana Emerald" },
        { idx = 2, spell = "Conjure Mana Ruby" },
        { idx = 3, spell = "Conjure Mana Citrine" },
        { idx = 4, spell = "Conjure Mana Jade" },
        { idx = 5, spell = "Conjure Mana Agate" },
    }
    for i = 1, #gemSpells do
        if NS.IsSpellKnownByName(gemSpells[i].spell) then
            if gemSpells[i].idx < bestBagGemIdx then
                knownUpgrade = gemSpells[i].spell
            end
            break
        end
    end
    return water, food, gems, knownUpgrade
end

-- #994 Pre-Raid Readiness Score (0-100%)
function MP:PrintPrepScore()
    local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    local checks, pass, total = {}, 0, 0
    local function Check(label, ok)
        total = total + 1
        if ok then pass = pass + 1 end
        checks[#checks + 1] = (ok and "|cff33ff99OK|r " or "|cffff5555NO|r ") .. label
    end
    Check("Armor Buff", buffs["mage armor"] or buffs["ice armor"] or buffs["frost armor"] or buffs["molten armor"])
    Check("Arcane Int/Bril", buffs["arcane intellect"] or buffs["arcane brilliance"])
    local water, food, gems, gemUp = self:GetConjureStatus()
    Check("Water (>=20)", water >= 20)
    Check("Food (>=10)", food >= 10)
    Check("Mana Gem", gems > 0)
    local pots = 0
    for i = 1, #NS.MANA_POTION_IDS do pots = pots + NS.GetItemCountSafe(NS.MANA_POTION_IDS[i]) end
    Check("Mana Pots (>=2)", pots >= 2)
    local minDur = 100
    if GetInventoryItemDurability then
        for slot = 1, 18 do
            local ok, c, m = pcall(GetInventoryItemDurability, slot)
            c, m = ok and NS.Readable(c), ok and NS.Readable(m)
            if type(c) == "number" and type(m) == "number" and m > 0 then
                minDur = math.min(minDur, (c / m) * 100)
            end
        end
    end
    Check(string.format("Durability (%.0f%%)", minDur), minDur >= 85)
    local hasOil = false
    if GetWeaponEnchantInfo then
        local okOil, mh = pcall(GetWeaponEnchantInfo)
        hasOil = okOil and (NS.Readable(mh) == true)
    end
    Check("Weapon Oil", hasOil)
    local freeSlots = (NS.QoL and NS.QoL.GetFreeBagSlots and NS.QoL:GetFreeBagSlots()) or 0
    Check("Free Slots (" .. freeSlots .. ")", freeSlots >= 4)
    local rCost, rItems = self:GetReagentRestockCost()
    Check("Reagents", rCost == 0)

    local pct = math.floor((pass / math.max(1, total)) * 100)
    NS.Print(string.format("|cffc084ff=== Pre-Raid Readiness: %d%% (%d/%d) ===|r", pct, pass, total))
    NS.Print("  " .. table.concat(checks, " | "))
    if gemUp then NS.Print("  |cffffcc33Tip:|r Conjure a better gem: " .. gemUp) end
    if #rItems > 0 then NS.Print("  Restock (" .. FormatGold(rCost) .. "): " .. table.concat(rItems, ", ")) end
end

-- #998 Gear Enchant & Missing-Slot Auditor
function MP:PrintEnchantAudit()
    local missing, enchanted = {}, 0
    for i = 1, #ENCHANT_SLOTS do
        local info = ENCHANT_SLOTS[i]
        local ok, link = pcall(GetInventoryItemLink, "player", info.slot)
        link = ok and NS.Readable(link) or nil
        if type(link) == "string" then
            if NS.GetItemEnchantID(link) > 0 then enchanted = enchanted + 1
            else missing[#missing + 1] = info.name end
        end
    end
    NS.Print(string.format("|cff69ccf0=== Enchant Audit ===|r Enchanted: %d/%d", enchanted, #ENCHANT_SLOTS))
    if #missing > 0 then
        NS.Print("  Missing enchants: |cffffaa33" .. table.concat(missing, ", ") .. "|r")
    else
        NS.Print("  |cff33ff99All checked slots enchanted!|r")
    end
end

-- #999 Hit-Cap & Talent-Adjusted Planner (WoW Forever: 17% boss cap, no 1% baseline miss)
function MP:PrintHitCapPlan()
    local ep = NS.GetTalentRankByName("Elemental Precision") -- 2% per rank (Frost/Fire)
    local af = NS.GetTalentRankByName("Arcane Focus")        -- 2% per rank (Arcane)
    local pr = NS.GetTalentRankByName("Precision")           -- 2% per rank (WoW Forever)
    local spec = NS.GetActiveSpec()
    local talentHit = (pr > 0) and (pr * 2) or ((spec == "ARCANE") and (af * 2) or (ep * 2))
    local raidNeed = math.max(0, 17 - talentHit)
    local dungNeed = math.max(0, 6 - talentHit)
    NS.Print(string.format("|cffc084ff=== Hit-Cap Planner (%s — WoW Forever) ===|r Talent Hit: %d%% (Prec:%d, EP:%d, AF:%d)", spec, talentHit, pr, ep, af))
    NS.Print(string.format("  Raid Boss (Lv63, 17%% cap): need |cff33ff99%d%%|r from gear", raidNeed))
    NS.Print(string.format("  Dungeon Boss (Lv62, 6%% cap): need |cff33ff99%d%%|r from gear", dungNeed))
end

-- #1000 Resistance Gear Readiness Checker
function MP:PrintResistanceCheck()
    local schools = {
        { key = "Fire",   pattern = "fire resistance" },
        { key = "Frost",  pattern = "frost resistance" },
        { key = "Nature", pattern = "nature resistance" },
        { key = "Shadow", pattern = "shadow resistance" },
        { key = "Arcane", pattern = "arcane resistance" },
    }
    local counts = { Fire = 0, Frost = 0, Nature = 0, Shadow = 0, Arcane = 0 }
    local function ScanLink(link)
        if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return end
        local ok, tip = pcall(C_TooltipInfo.GetHyperlink, link)
        if not ok or type(tip) ~= "table" or type(tip.lines) ~= "table" then return end
        for i = 1, #tip.lines do
            local txt = NS.Readable(tip.lines[i].leftText)
            if type(txt) == "string" then
                local low = string.lower(txt)
                for j = 1, #schools do
                    local num = tonumber(string.match(low, "%+(%d+)%s+" .. schools[j].pattern))
                    if num then counts[schools[j].key] = counts[schools[j].key] + num end
                end
            end
        end
    end
    for slot = 1, 18 do
        local ok, link = pcall(GetInventoryItemLink, "player", slot)
        link = ok and NS.Readable(link) or nil
        if type(link) == "string" then ScanLink(link) end
    end
    IterBags(function(_, _, link) ScanLink(link) end)
    NS.Print(string.format("|cff69ccf0=== Resistance Pool (Equipped+Bags) ===|r FR:%d | FrR:%d | NR:%d | SR:%d | AR:%d",
        counts.Fire, counts.Frost, counts.Nature, counts.Shadow, counts.Arcane))
end

-- #1001 Duplicate Equipment Finder & #1002 Protected Check
function MP:FindDuplicateGear()
    local seen, dups = {}, {}
    local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    IterBags(function(_, _, link)
        local key = NS.GetItemKeyNoEnchant(link)
        if key and infoFn then
            local ok, name, _, _, _, _, _, _, equipLoc = pcall(infoFn, link)
            name, equipLoc = ok and NS.Readable(name), ok and NS.Readable(equipLoc)
            if type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_FINGER" and equipLoc ~= "INVTYPE_TRINKET" then
                if seen[key] then dups[#dups + 1] = name or key else seen[key] = true end
            end
        end
    end)
    local hasHS = NS.GetItemCountSafe(6948) > 0
    if not hasHS then NS.Print("|cffff5555[Guard]|r Hearthstone not found in bags!") end
    if #dups > 0 then NS.Print("|cffffcc33Duplicate Gear in Bags:|r " .. table.concat(dups, ", ")) end
    return dups
end

-- #1004 Profession Material Summary
function MP:PrintProfStock()
    local mats = {
        { 2589, "Linen" }, { 2592, "Wool" }, { 4306, "Silk" },
        { 4338, "Mageweave" }, { 14047, "Runecloth" }, { 14342, "Mooncloth" },
        { 11176, "Dream Dust" }, { 16203, "Illusion Dust" },
        { 14530, "Heavy Runecloth Bandage" },
    }
    local parts = {}
    for i = 1, #mats do
        local c = NS.GetItemCountSafe(mats[i][1])
        if c > 0 then parts[#parts + 1] = mats[i][2] .. ":" .. c end
    end
    NS.Print("|cff69ccf0Profession Stock:|r " .. (#parts > 0 and table.concat(parts, " | ") or "(empty)"))
end

-- #1006 / #1232 Group Buff-Sync Coverage Check (AI/Fort/MotW/ShadowP/BoW/BoK/Salv/Spirit/PI)
function MP:PrintGroupBuffSync()
    local tracked = {
        { name = "AI/Bril", keys = { "Arcane Brilliance", "Arcane Intellect" } },
        { name = "Fort",    keys = { "Prayer of Fortitude", "Power Word: Fortitude" } },
        { name = "MotW",    keys = { "Gift of the Wild", "Mark of the Wild" } },
        { name = "ShadowP", keys = { "Prayer of Shadow Protection", "Shadow Protection" } },
        { name = "BoW",     keys = { "Greater Blessing of Wisdom", "Blessing of Wisdom" } },
        { name = "BoK",     keys = { "Greater Blessing of Kings", "Blessing of Kings" } },
        { name = "Salv",    keys = { "Greater Blessing of Salvation", "Blessing of Salvation" } },
        { name = "Spirit",  keys = { "Prayer of Spirit", "Divine Spirit" } },
        { name = "PI",      keys = { "Power Infusion" } },
    }
    local units = { "player" }
    if IsInGroup and IsInGroup() then
        local isR = IsInRaid and IsInRaid()
        local pfx = isR and "raid" or "party"
        local maxU = isR and 40 or 4
        for i = 1, maxU do
            local u = pfx .. i
            local okE, ex = pcall(UnitExists, u)
            local okD, dead = pcall(UnitIsDeadOrGhost, u)
            if okE and NS.Readable(ex) == true and not (okD and NS.Readable(dead) == true) then
                units[#units + 1] = u
            end
        end
    end
    local parts = {}
    for _, tr in ipairs(tracked) do
        local have = 0
        for _, u in ipairs(units) do
            if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
                for _, sp in ipairs(tr.keys) do
                    local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, u, sp, "HELPFUL")
                    if ok and a ~= nil then have = have + 1; break end
                end
            elseif UnitBuff then
                for idx = 1, 40 do
                    local ok, bn = pcall(UnitBuff, u, idx)
                    bn = ok and NS.Readable(bn) or nil
                    if type(bn) ~= "string" then break end
                    local low = string.lower(bn)
                    local hit = false
                    for _, sp in ipairs(tr.keys) do
                        if low == string.lower(sp) then hit = true; break end
                    end
                    if hit then have = have + 1; break end
                end
            end
        end
        parts[#parts + 1] = string.format("%s %d/%d", tr.name, have, #units)
    end
    NS.Print("|cff69ccf0Group Buff Sync (#1232):|r " .. table.concat(parts, " | "))
end

-- #1009 Mail Prep Helper (incl. slow 2H STR/STA Paladin candidates for Vraku Pala!)
function MP:PrintAltMailPrep()
    local palaWeapons, clothTotal, boes = {}, 0, 0
    local clothIDs = { [2589] = true, [2592] = true, [4306] = true, [4338] = true, [14047] = true }
    local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    IterBags(function(_, _, link)
        local id = NS.GetItemIDFromLink(link)
        if id and clothIDs[id] then
            clothTotal = clothTotal + 1
        elseif infoFn then
            local ok, name, _, q, _, _, iType, _, _, equipLoc = pcall(infoFn, link)
            name, q, iType, equipLoc = ok and NS.Readable(name), ok and NS.Readable(q), ok and NS.Readable(iType), ok and NS.Readable(equipLoc)
            if type(q) == "number" and q >= 2 and equipLoc == "INVTYPE_2HWEAPON" then
                palaWeapons[#palaWeapons + 1] = name or "2H Weapon"
            elseif type(q) == "number" and q == 2 and type(equipLoc) == "string" and equipLoc ~= "" then
                boes = boes + 1
            end
        end
    end)
    NS.Print(string.format("|cffc084ff=== Alt Mail Prep ===|r Cloth stacks: %d | Uncommon gear: %d", clothTotal, boes))
    if #palaWeapons > 0 then
        NS.Print("  |cffffcc33Vraku Pala 2H candidates:|r " .. table.concat(palaWeapons, ", "))
    end
end

-- #1008 Spec Change Set Reminder (OOC, non-forced)
function MP:OnSpecChanged(newSpec)
    if InCombatLockdown and InCombatLockdown() then return end
    if VRKMageDB and VRKMageDB.gearSets and VRKMageDB.gearSets[newSpec] then
        NS.Print(string.format("|cff69ccf0[Gear Set Tip]|r Saved set found for %s — type |cff33ff99/vrkmage loadset %s|r to equip.", newSpec, newSpec))
    end
end

-- #1003 Weapon Oil <5m & #1007 Free Bag Slot Warning
function MP:OnSlowTick()
    local now = GetTime()
    if (now - lastOilWarn) >= 180 and GetWeaponEnchantInfo then
        local ok, hasMH, mhExp = pcall(GetWeaponEnchantInfo)
        hasMH = ok and NS.Readable(hasMH)
        mhExp = ok and NS.Readable(mhExp)
        if hasMH == true and type(mhExp) == "number" then
            local mins = mhExp / 60000
            if mins > 0 and mins < 5 then
                lastOilWarn = now
                if NS.Alerts and NS.Alerts.ShowToast then
                    NS.Alerts:ShowToast(string.format("|cffffcc33Weapon Oil expiring in %.1fm!|r", mins), 3)
                end
            end
        end
    end
    if (now - lastBagWarn) >= 240 and NS.QoL and NS.QoL.GetFreeBagSlots then
        local free = NS.QoL:GetFreeBagSlots()
        if type(free) == "number" and free <= 2 then
            lastBagWarn = now
            NS.Print(string.format("|cffffaa33[Bags Low]|r Only %d free slot(s) left across bags!", free))
        end
    end
end

function MP:Init()
    -- Event hooks wired cleanly through Core.lua
end
