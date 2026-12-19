local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local Gear = {}
NS.GearAdvisor = Gear

local EQUIP_LOC_SLOTS = {
    INVTYPE_HEAD           = { 1 },
    INVTYPE_NECK           = { 2 },
    INVTYPE_SHOULDER       = { 3 },
    INVTYPE_CLOAK          = { 15 },
    INVTYPE_CHEST          = { 5 },
    INVTYPE_ROBE           = { 5 },
    INVTYPE_WRIST          = { 9 },
    INVTYPE_HAND           = { 10 },
    INVTYPE_WAIST          = { 6 },
    INVTYPE_LEGS           = { 7 },
    INVTYPE_FEET           = { 8 },
    INVTYPE_FINGER         = { 11, 12 },
    INVTYPE_TRINKET        = { 13, 14 },
    INVTYPE_WEAPON         = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_2HWEAPON       = { 16, 17, is2H = true },
    INVTYPE_HOLDABLE       = { 17 },
    INVTYPE_RANGEDRIGHT    = { 18 },
}

local MAGE_WEAPON_SUBCLASSES = { [7] = true, [10] = true, [15] = true, [19] = true }
local MAGE_ARMOR_SUBCLASSES  = { [0] = true, [1] = true }

local SPEC_WEIGHTS = {
    ARCANE = {
        lvl = { spellPower = 1.00, arcanePower = 0.98, firePower = 0, frostPower = 0, intellect = 0.90, spellHitPct = 11.0, spellHitRating = 0.90, spellCritPct = 9.0, spellCritRating = 0.70, spellHastePct = 9.5, spellHasteRating = 0.75, spellPen = 0.15, mp5 = 0.70, spirit = 0.35, stamina = 0.25, wandDPS = 0.45 },
        endgame = { spellPower = 1.00, arcanePower = 0.98, firePower = 0, frostPower = 0, intellect = 0.95, spellHitPct = 16.0, spellHitRating = 1.35, spellCritPct = 10.5, spellCritRating = 0.80, spellHastePct = 11.0, spellHasteRating = 0.85, spellPen = 0.25, mp5 = 0.55, spirit = 0.18, stamina = 0.10, wandDPS = 0.12 },
    },
    FIRE = {
        lvl = { spellPower = 1.00, arcanePower = 0, firePower = 0.98, frostPower = 0, intellect = 0.62, spellHitPct = 11.0, spellHitRating = 0.90, spellCritPct = 12.0, spellCritRating = 1.00, spellHastePct = 9.0, spellHasteRating = 0.70, spellPen = 0.15, mp5 = 0.45, spirit = 0.28, stamina = 0.25, wandDPS = 0.40 },
        endgame = { spellPower = 1.00, arcanePower = 0, firePower = 0.98, frostPower = 0, intellect = 0.65, spellHitPct = 16.0, spellHitRating = 1.35, spellCritPct = 14.0, spellCritRating = 1.20, spellHastePct = 10.0, spellHasteRating = 0.80, spellPen = 0.30, mp5 = 0.35, spirit = 0.15, stamina = 0.10, wandDPS = 0.10 },
    },
    FROST = {
        lvl = { spellPower = 1.00, arcanePower = 0, firePower = 0, frostPower = 0.98, intellect = 0.68, spellHitPct = 11.0, spellHitRating = 0.90, spellCritPct = 7.5, spellCritRating = 0.60, spellHastePct = 10.5, spellHasteRating = 0.80, spellPen = 0.15, mp5 = 0.50, spirit = 0.30, stamina = 0.28, wandDPS = 0.40 },
        endgame = { spellPower = 1.00, arcanePower = 0, firePower = 0, frostPower = 0.98, intellect = 0.72, spellHitPct = 15.0, spellHitRating = 1.28, spellCritPct = 8.5, spellCritRating = 0.68, spellHastePct = 12.0, spellHasteRating = 0.95, spellPen = 0.30, mp5 = 0.40, spirit = 0.16, stamina = 0.10, wandDPS = 0.10 },
    },
}

-- #91 Talent Hit helper (Arcane Focus / Elemental Precision)
local function GetTalentSpellHitPct(spec)
    local bonus = 0
    if spec == "ARCANE" then
        bonus = NS.GetTalentRankByName("Arcane Focus") * 2
    else
        bonus = NS.GetTalentRankByName("Elemental Precision") * 2
    end
    return bonus
end

-- #93 Merge custom stat weights from VRKMageDB.customWeights[spec]
local function GetWeights(specKey)
    local spec = specKey or NS.GetActiveSpec()
    local tbl = SPEC_WEIGHTS[spec] or SPEC_WEIGHTS.ARCANE
    local lvl = NS.Readable(UnitLevel and UnitLevel("player"))
    local is60 = (type(lvl) == "number" and lvl >= 60)
    local base = is60 and tbl.endgame or tbl.lvl
    local custom = VRKMageDB and VRKMageDB.customWeights and VRKMageDB.customWeights[spec]
    if type(custom) == "table" and next(custom) then
        local merged = {}
        for k, v in pairs(base) do merged[k] = (type(custom[k]) == "number") and custom[k] or v end
        return merged, is60 and "Lv60*" or "Lvl*", spec
    end
    return base, is60 and "Lv60" or "Lvl", spec
end

local function GetItemInfoSafe(itemLink)
    local link = NS.Readable(itemLink)
    if type(link) ~= "string" or link == "" then return nil end
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not fn then return nil end
    local ok, name, realLink, quality, iLevel, reqLevel, _, _, _, equipLoc, icon, sellPrice, classID, subClassID, bindType = pcall(fn, link)
    if not ok then return nil end
    name, realLink, quality, iLevel, reqLevel = NS.Readable(name), NS.Readable(realLink) or link, NS.Readable(quality), NS.Readable(iLevel), NS.Readable(reqLevel) or 0
    equipLoc, icon, sellPrice = NS.Readable(equipLoc), NS.Readable(icon), NS.Readable(sellPrice) or 0
    classID, subClassID, bindType = NS.Readable(classID), NS.Readable(subClassID), NS.Readable(bindType) or 0
    if not name or not equipLoc or equipLoc == "" then return nil end
    return {
        name = name, link = realLink, quality = quality or 1, iLevel = iLevel or 0,
        reqLevel = type(reqLevel) == "number" and reqLevel or 0,
        equipLoc = equipLoc, icon = icon, sellPrice = type(sellPrice) == "number" and sellPrice or 0,
        classID = classID, subClassID = subClassID, bindType = type(bindType) == "number" and bindType or 0,
    }
end

-- #88 Extended Tooltip Scanner (Spell Pen, Haste%, School Crit/Hit, Set Bonuses, Resistances, Unique!)
local function ScanTooltipStats(itemLink)
    local t = {
        spellPower = 0, arcanePower = 0, firePower = 0, frostPower = 0,
        nonMageSchoolPower = 0, healingOnly = 0,
        spellHitPct = 0, spellCritPct = 0, spellHastePct = 0, spellPen = 0,
        mp5 = 0, wandDPS = 0, hasSpecialProc = false, isUnique = false,
        resist = { FR = 0, FrR = 0, NR = 0, SR = 0, AR = 0 },
        hasSetBonus = false,
    }
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return t end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, itemLink)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return t end

    local ignoreEnch = VRKMageDB and VRKMageDB.gearIgnoreEnchants == true
    for i = 1, #data.lines do
        local line = data.lines[i]
        local txt = line and NS.Readable(line.leftText)
        if type(txt) == "string" and txt ~= "" then
            local low = string.lower(txt)
            local isEnchantLine = false
            if ignoreEnch and type(line.leftColor) == "table" then
                local r, g, b = NS.Readable(line.leftColor.r) or 1, NS.Readable(line.leftColor.g) or 1, NS.Readable(line.leftColor.b) or 1
                if r < 0.15 and g > 0.85 and b < 0.15 and not string.find(low, "equip:", 1, true) and not string.find(low, "use:", 1, true) then
                    isEnchantLine = true
                end
            end
            if not isEnchantLine then
                local sp = string.match(low, "increases damage and healing done by magical spells and effects by up to (%d+)")
                        or string.match(low, "increases spell power by (%d+)")
                        or string.match(low, "%+(%d+) spell damage and healing")
                        or string.match(low, "%+(%d+) spell power")
                if sp then t.spellPower = t.spellPower + (tonumber(sp) or 0) end

                local ap = string.match(low, "increases damage done by arcane spells and effects by up to (%d+)") or string.match(low, "%+(%d+) arcane spell damage")
                if ap then t.arcanePower = t.arcanePower + (tonumber(ap) or 0) end
                local fp = string.match(low, "increases damage done by fire spells and effects by up to (%d+)") or string.match(low, "%+(%d+) fire spell damage")
                if fp then t.firePower = t.firePower + (tonumber(fp) or 0) end
                local frp = string.match(low, "increases damage done by frost spells and effects by up to (%d+)") or string.match(low, "%+(%d+) frost spell damage")
                if frp then t.frostPower = t.frostPower + (tonumber(frp) or 0) end

                if string.find(low, "increases healing done by spells", 1, true) and not string.find(low, "damage and healing", 1, true) then
                    local h = string.match(low, "by up to (%d+)")
                    t.healingOnly = t.healingOnly + (tonumber(h) or 1)
                end
                local other = string.match(low, "increases damage done by shadow spells and effects by up to (%d+)")
                           or string.match(low, "increases damage done by nature spells and effects by up to (%d+)")
                           or string.match(low, "increases damage done by holy spells and effects by up to (%d+)")
                if other then t.nonMageSchoolPower = t.nonMageSchoolPower + (tonumber(other) or 0) end

                local hit = string.match(low, "improves your chance to hit with spells by (%d+)%%") or string.match(low, "increases your spell hit chance by (%d+)%%")
                if hit then t.spellHitPct = t.spellHitPct + (tonumber(hit) or 0) end
                local crit = string.match(low, "improves your chance to get a critical strike with spells by (%d+)%%") or string.match(low, "increases your spell critical strike chance by (%d+)%%")
                if crit then t.spellCritPct = t.spellCritPct + (tonumber(crit) or 0) end
                local haste = string.match(low, "increases your spell casting speed by (%d+)%%") or string.match(low, "spell haste by (%d+)%%")
                if haste then t.spellHastePct = t.spellHastePct + (tonumber(haste) or 0) end
                local pen = string.match(low, "decreases the magical resistances of your spell targets by (%d+)") or string.match(low, "%+(%d+) spell penetration")
                if pen then t.spellPen = t.spellPen + (tonumber(pen) or 0) end

                local mp5 = string.match(low, "restores (%d+) mana per 5 sec")
                if mp5 then t.mp5 = t.mp5 + (tonumber(mp5) or 0) end
                local dps = string.match(low, "%((%d+%.?%d*) damage per second%)")
                if dps then t.wandDPS = math.max(t.wandDPS, tonumber(dps) or 0) end

                -- #97 Resistances
                local fr = string.match(low, "%+(%d+) fire resistance"); if fr then t.resist.FR = t.resist.FR + tonumber(fr) end
                local frr = string.match(low, "%+(%d+) frost resistance"); if frr then t.resist.FrR = t.resist.FrR + tonumber(frr) end
                local nr = string.match(low, "%+(%d+) nature resistance"); if nr then t.resist.NR = t.resist.NR + tonumber(nr) end
                local sr = string.match(low, "%+(%d+) shadow resistance"); if sr then t.resist.SR = t.resist.SR + tonumber(sr) end
                local ar = string.match(low, "%+(%d+) arcane resistance"); if ar then t.resist.AR = t.resist.AR + tonumber(ar) end

                if string.find(low, "unique", 1, true) then t.isUnique = true end
                if string.find(low, "set:", 1, true) then t.hasSetBonus = true end
                if (string.find(low, "use:", 1, true) or string.find(low, "chance on spell", 1, true))
                    and (string.find(low, "spell", 1, true) or string.find(low, "mana", 1, true) or string.find(low, "arcane", 1, true) or string.find(low, "intellect", 1, true)) then
                    t.hasSpecialProc = true
                end
            end
        end
    end
    return t
end

local scoreCache = {}
local companionCache = { valid = false } -- #87 O(N) companion cache per BAG_UPDATE_DELAYED!

function Gear:ClearCache()
    wipe(scoreCache)
    companionCache.valid = false
end

local function GetEquippedLinkSafe(slotID)
    local ok, link = pcall(GetInventoryItemLink, "player", slotID)
    return ok and NS.Readable(link) or nil
end

function Gear:ScoreItem(itemLink, specOverride)
    local link = NS.Readable(itemLink)
    if type(link) ~= "string" or link == "" then return nil end

    local weights, profileTag, spec = GetWeights(specOverride)
    local ignKey = (VRKMageDB and VRKMageDB.gearIgnoreEnchants) and "1" or "0"
    local cacheKey = spec .. "|" .. profileTag .. "|" .. ignKey .. "|" .. link
    if scoreCache[cacheKey] then return scoreCache[cacheKey] end

    local info = GetItemInfoSafe(link)
    if not info then return nil end
    local slotDef = EQUIP_LOC_SLOTS[info.equipLoc]
    if not slotDef then return nil end

    local usable, unusableReason = true, nil
    if info.classID == 4 and not MAGE_ARMOR_SUBCLASSES[info.subClassID] then usable, unusableReason = false, "NOT CLOTH"
    elseif info.classID == 2 and not MAGE_WEAPON_SUBCLASSES[info.subClassID] then usable, unusableReason = false, "CANNOT USE" end

    local apiStats = {}
    local statFn = (C_Item and C_Item.GetItemStats) or GetItemStats
    if statFn then
        local ok, res = pcall(statFn, link)
        if ok and type(res) == "table" then
            for k, v in pairs(res) do
                local rk, rv = NS.Readable(k), NS.Readable(v)
                if type(rk) == "string" and type(rv) == "number" then apiStats[rk] = rv end
            end
        end
    end

    local tt = ScanTooltipStats(link)
    local s = {
        intellect = apiStats["ITEM_MOD_INTELLECT_SHORT"] or 0,
        stamina   = apiStats["ITEM_MOD_STAMINA_SHORT"] or 0,
        spirit    = apiStats["ITEM_MOD_SPIRIT_SHORT"] or 0,
        strength  = apiStats["ITEM_MOD_STRENGTH_SHORT"] or 0,
        agility   = apiStats["ITEM_MOD_AGILITY_SHORT"] or 0,
        spellPower = math.max(apiStats["ITEM_MOD_SPELL_POWER_SHORT"] or 0, apiStats["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"] or 0, tt.spellPower),
        arcanePower = tt.arcanePower, firePower = tt.firePower, frostPower = tt.frostPower,
        spellHitPct = tt.spellHitPct,
        spellHitRating = (apiStats["ITEM_MOD_HIT_SPELL_RATING_SHORT"] or 0) + (apiStats["ITEM_MOD_HIT_RATING_SHORT"] or 0),
        spellCritPct = tt.spellCritPct,
        spellCritRating = (apiStats["ITEM_MOD_CRIT_SPELL_RATING_SHORT"] or 0) + (apiStats["ITEM_MOD_CRIT_RATING_SHORT"] or 0),
        spellHastePct = tt.spellHastePct,
        spellHasteRating = (apiStats["ITEM_MOD_HASTE_SPELL_RATING_SHORT"] or 0) + (apiStats["ITEM_MOD_HASTE_RATING_SHORT"] or 0),
        spellPen = tt.spellPen,
        mp5 = math.max(apiStats["ITEM_MOD_POWER_REGEN0_SHORT"] or 0, tt.mp5),
        wandDPS = (info.equipLoc == "INVTYPE_RANGEDRIGHT") and math.max(apiStats["ITEM_MOD_DAMAGE_PER_SECOND_SHORT"] or 0, tt.wandDPS) or 0,
        nonMageSchoolPower = tt.nonMageSchoolPower, healingOnly = tt.healingOnly,
        hasSpecialProc = tt.hasSpecialProc, isUnique = tt.isUnique, resist = tt.resist, hasSetBonus = tt.hasSetBonus,
    }

    local activeSchoolPower = (spec == "ARCANE" and s.arcanePower) or (spec == "FIRE" and s.firePower) or (spec == "FROST" and s.frostPower) or 0
    local otherMageSchool   = (s.arcanePower + s.firePower + s.frostPower) - activeSchoolPower
    local casterCore = s.spellPower + activeSchoolPower + s.intellect + s.spellHitPct + s.spellHitRating + s.spellCritPct + s.spellCritRating + s.spellHastePct + s.spellHasteRating + s.spellPen + s.mp5 + s.spirit + s.wandDPS

    -- #90 Dynamic Hit Cap check: soften hit weight slightly when already at 16% total hit
    local hitWeight = weights.spellHitPct
    local curLvl = NS.Readable(UnitLevel("player")) or 60
    if curLvl >= 60 and GetTalentSpellHitPct(spec) >= 10 then
        hitWeight = hitWeight * 0.85
    end

    local score = 0
    if usable then
        score =
            s.spellPower * weights.spellPower +
            s.arcanePower * weights.arcanePower +
            s.firePower * weights.firePower +
            s.frostPower * weights.frostPower +
            s.intellect * weights.intellect +
            s.spellHitPct * hitWeight +
            s.spellHitRating * weights.spellHitRating +
            s.spellCritPct * weights.spellCritPct +
            s.spellCritRating * weights.spellCritRating +
            s.spellHastePct * (weights.spellHastePct or 9.0) +
            s.spellHasteRating * weights.spellHasteRating +
            s.spellPen * (weights.spellPen or 0.2) +
            s.mp5 * weights.mp5 +
            s.spirit * weights.spirit +
            s.stamina * weights.stamina +
            s.wandDPS * weights.wandDPS

        if casterCore == 0 and not s.hasSpecialProc then
            if s.strength > 0 or s.agility > 0 or s.healingOnly > 0 or s.nonMageSchoolPower > 0 or otherMageSchool > 0 then
                score, usable = 0, false
                unusableReason = (s.healingOnly > 0 and "HEALER GEAR")
                    or (otherMageSchool > 0 and "OFF-SPEC SCHOOL")
                    or (s.nonMageSchoolPower > 0 and "WRONG SCHOOL")
                    or "MELEE GEAR"
            end
        end
    end

    local result = { info = info, stats = s, score = score, usable = usable, unusableReason = unusableReason, profileTag = profileTag, spec = spec, slotDef = slotDef, hasSpecialProc = s.hasSpecialProc, weights = weights }
    scoreCache[cacheKey] = result
    return result
end

local function GetEquippedScore(slotID, specOverride)
    local link = GetEquippedLinkSafe(slotID)
    if not link then return 0, nil, nil end
    local res = Gear:ScoreItem(link, specOverride)
    return (res and res.score or 0), link, res
end

function Gear:RefreshCompanionCache()
    wipe(companionCache)
    companionCache.valid = true
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    for _, sp in ipairs({ "ARCANE", "FIRE", "FROST" }) do
        companionCache[sp] = { OH = { score = 0, link = nil }, MH = { score = 0, link = nil } }
    end
    for bag = 0, maxBag do
        local numSlots = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
                if link then
                    local info = GetItemInfoSafe(link)
                    if info and (info.equipLoc == "INVTYPE_HOLDABLE" or info.equipLoc == "INVTYPE_WEAPON" or info.equipLoc == "INVTYPE_WEAPONMAINHAND") then
                        for _, sp in ipairs({ "ARCANE", "FIRE", "FROST" }) do
                            local res = self:ScoreItem(link, sp)
                            if res and res.usable then
                                local bucket = (info.equipLoc == "INVTYPE_HOLDABLE") and companionCache[sp].OH or companionCache[sp].MH
                                if res.score > bucket.score then bucket.score = res.score; bucket.link = link end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function GetBestBagCompanion(kind, specOverride)
    if not companionCache.valid then Gear:RefreshCompanionCache() end
    local sp = specOverride or NS.GetActiveSpec()
    local b = companionCache[sp] and companionCache[sp][kind]
    return b and b.score or 0, b and b.link or nil
end

function Gear:Compare(itemLink, specOverride)
    local cand = self:ScoreItem(itemLink, specOverride)
    if not cand then return nil end
    if not cand.usable then
        return { verdict = "UNUSABLE", reason = cand.unusableReason or "NOT MAGE", diff = 0, pct = 0, candScore = 0, eqScore = 0, vsText = "", cand = cand }
    end

    local pLvl = NS.Readable(UnitLevel and UnitLevel("player")) or 60
    local reqTooHigh = type(pLvl) == "number" and cand.info.reqLevel > pLvl
    local loc, slots = cand.info.equipLoc, cand.slotDef
    local eqScore, vsText, compareScore, replaceSlot = 0, "Empty Slot", cand.score, slots[1]

    if loc == "INVTYPE_2HWEAPON" then
        local mhScore, mhLink = GetEquippedScore(16, specOverride)
        local ohScore, ohLink = GetEquippedScore(17, specOverride)
        eqScore = mhScore + ohScore
        vsText = (mhLink and ohLink) and "MH + OH" or (mhLink or "Empty Weapon")
    elseif loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONMAINHAND" then
        local mhScore, mhLink, mhRes = GetEquippedScore(16, specOverride)
        if mhRes and mhRes.info.equipLoc == "INVTYPE_2HWEAPON" then
            eqScore = mhScore
            local ohSc, ohLn = GetBestBagCompanion("OH", specOverride)
            compareScore = cand.score + ohSc
            vsText = ohLn and ("2H Staff (w/ " .. ohLn .. ")") or "2H Staff"
        else
            eqScore, vsText = mhScore, mhLink or "Empty Main-Hand"
        end
    elseif loc == "INVTYPE_HOLDABLE" then
        local mhScore, _, mhRes = GetEquippedScore(16, specOverride)
        if mhRes and mhRes.info.equipLoc == "INVTYPE_2HWEAPON" then
            eqScore = mhScore
            local mhSc, mhLn = GetBestBagCompanion("MH", specOverride)
            compareScore = cand.score + mhSc
            vsText = mhLn and ("2H Staff (w/ " .. mhLn .. ")") or "2H Staff"
        else
            local ohScore, ohLink = GetEquippedScore(17, specOverride)
            eqScore, vsText, replaceSlot = ohScore, ohLink or "Empty Off-Hand", 17
        end
    elseif #slots == 2 then
        local s1, l1 = GetEquippedScore(slots[1], specOverride)
        local s2, l2 = GetEquippedScore(slots[2], specOverride)
        if not l1 then eqScore, vsText, replaceSlot = 0, "Empty Slot", slots[1]
        elseif not l2 then eqScore, vsText, replaceSlot = 0, "Empty Slot", slots[2]
        elseif s1 <= s2 then eqScore, vsText, replaceSlot = s1, l1, slots[1]
        else eqScore, vsText, replaceSlot = s2, l2, slots[2] end
    else
        local s1, l1 = GetEquippedScore(slots[1], specOverride)
        eqScore, vsText, replaceSlot = s1, l1 or "Empty Slot", slots[1]
    end

    -- #14 Fix EQUIPPED comparison: match itemID:suffix instead of full enchanted link!
    local candKey = NS.GetItemKeyNoEnchant(cand.info.link)
    for i = 1, #slots do
        local eqLink = GetEquippedLinkSafe(slots[i])
        if eqLink and candKey and NS.GetItemKeyNoEnchant(eqLink) == candKey then
            return { verdict = "EQUIPPED", diff = 0, pct = 0, candScore = compareScore, eqScore = eqScore, vsText = "Equipped", cand = cand, reqLevelTooHigh = reqTooHigh, replaceSlot = slots[i] }
        end
    end

    if loc == "INVTYPE_TRINKET" and cand.hasSpecialProc and compareScore <= eqScore then
        return { verdict = "SPECIAL", diff = compareScore - eqScore, pct = 0, candScore = compareScore, eqScore = eqScore, vsText = vsText, cand = cand, reqLevelTooHigh = reqTooHigh, replaceSlot = replaceSlot }
    end

    local diff = compareScore - eqScore
    local pct = (eqScore <= 0.1) and (compareScore > 0.1 and 100 or 0) or ((diff / eqScore) * 100)
    local verdict = (diff > 0.5 and pct >= 2.0) and "UPGRADE" or ((math.abs(pct) < 2.0 or math.abs(diff) <= 0.5) and "SIDEGRADE" or "DOWNGRADE")
    return { verdict = verdict, diff = diff, pct = pct, candScore = compareScore, eqScore = eqScore, vsText = vsText, cand = cand, reqLevelTooHigh = reqTooHigh, replaceSlot = replaceSlot }
end

local function FormatStatSummary(stats)
    local parts = {}
    if stats.spellPower > 0 then parts[#parts + 1] = "+" .. stats.spellPower .. " SP" end
    if stats.arcanePower > 0 then parts[#parts + 1] = "+" .. stats.arcanePower .. " Arc" end
    if stats.firePower > 0 then parts[#parts + 1] = "+" .. stats.firePower .. " Fire" end
    if stats.frostPower > 0 then parts[#parts + 1] = "+" .. stats.frostPower .. " Frost" end
    if stats.intellect > 0 then parts[#parts + 1] = "+" .. stats.intellect .. " Int" end
    if stats.spellHitPct > 0 then parts[#parts + 1] = "+" .. stats.spellHitPct .. "% Hit" end
    if stats.spellCritPct > 0 then parts[#parts + 1] = "+" .. stats.spellCritPct .. "% Crit" end
    if stats.spellHastePct > 0 then parts[#parts + 1] = "+" .. stats.spellHastePct .. "% Haste" end
    if stats.mp5 > 0 then parts[#parts + 1] = "+" .. stats.mp5 .. " MP5" end
    if stats.wandDPS > 0 and #parts < 3 then parts[#parts + 1] = string.format("%.1f DPS", stats.wandDPS) end
    return table.concat(parts, ", ")
end

local function FormatResistBadge(resist)
    local out = {}
    if resist.FR >= 10 then out[#out + 1] = "FR+" .. resist.FR end
    if resist.FrR >= 10 then out[#out + 1] = "FrR+" .. resist.FrR end
    if resist.NR >= 10 then out[#out + 1] = "NR+" .. resist.NR end
    if resist.SR >= 10 then out[#out + 1] = "SR+" .. resist.SR end
    if resist.AR >= 10 then out[#out + 1] = "AR+" .. resist.AR end
    return #out > 0 and table.concat(out, " ") or nil
end

-- #13 & #92 FIXED & Spec-Aware Pre-BiS + Raid Wishlist (removed 7721 Hand of Righteousness, fixed Illusionary Rod 7713!)
local MAGE_WISHLIST = {
    -- Leveling / Mid Dungeon
    [7714]  = { src = "SM Cathedral (Whitemane) — Hypnotic Blade", spec = "ALL" },
    [7713]  = { src = "SM Library (Doan) — Illusionary Rod", spec = "ALL" },
    [17710] = { src = "Maraudon (Princess) — Charstone Dirk", spec = "ALL" },
    [10844] = { src = "Sunken Temple (Jammal'an) — Spire of Hakkar", spec = "ALL" },
    -- Pre-BiS Dungeons
    [11832] = { src = "BRD (Emperor) — Burst of Knowledge", spec = "ARCANE" },
    [11822] = { src = "BRD (Fineous) — Omnicast Boots", spec = "ALL" },
    [11782] = { src = "BRD (Bael'Gar) — Boreal Mantle", spec = "FROST" },
    [22240] = { src = "BRD (Ambassador) — Greaves of Withering Despair", spec = "ALL" },
    [18526] = { src = "DM North (Tribute) — Crown of the Ogre King", spec = "ALL" },
    [18385] = { src = "DM West (Tendris) — Robe of Everlasting Night", spec = "ALL" },
    [18372] = { src = "DM West (Illyanna) — Blade of the New Moon", spec = "ALL" },
    [18534] = { src = "DM North (Tribute) — Rod of the Ogre Magi", spec = "ALL" },
    [13964] = { src = "Scholomance (Quest) — Witchblade", spec = "ALL" },
    [14633] = { src = "Scholomance (Gandling) — Necropile Mantle", spec = "ALL" },
    [18689] = { src = "Scholomance (Gandling) — Phantasmal Cloak", spec = "ALL" },
    [13938] = { src = "Scholomance (Rattlegore) — Headmaster's Charge", spec = "ALL" },
    [13396] = { src = "Strat Live (Archivist) — Skul's Ghastly Touch", spec = "ALL" },
    [13386] = { src = "Strat UD (Baron) — Archivist Cape", spec = "ALL" },
    [18740] = { src = "Strat UD (Baroness) — Thuzadin Sash", spec = "ALL" },
    [13349] = { src = "Strat UD (Baron) — Scepter of the Unholy", spec = "ALL" },
    [12930] = { src = "UBRS (Jed) — Briarwood Reed", spec = "ALL" },
    [13178] = { src = "UBRS (Drakkisath) — Rosewine Circle", spec = "ALL" },
    [12554] = { src = "LBRS (Omokk) — Hands of the Exalted Herald", spec = "ALL" },
    [22267] = { src = "UBRS (Rend) — Spellweaver's Turban", spec = "ALL" },
    [16686] = { src = "UBRS (Beast) — Magister's Crown", spec = "ALL" },
    -- Classic Raids (MC / BWL / ZG / AQ / Naxx)
    [18820] = { src = "MC (Ragnaros/etc.) — Talisman of Ephemeral Power", spec = "ALL" },
    [17103] = { src = "MC (Golemagg) — Azuresong Mageblade", spec = "ALL" },
    [18809] = { src = "MC (Baron Geddon) — Sash of Whispered Secrets", spec = "ALL" },
    [19379] = { src = "BWL (Nefarian) — Neltharion's Tear", spec = "ALL" },
    [19339] = { src = "BWL (Razorgore) — Mind Quickening Gem", spec = "ARCANE" },
    [19347] = { src = "BWL (Chromaggus) — Claw of Chromaggus", spec = "ALL" },
    [19950] = { src = "ZG (Zandalari) — Zandalarian Hero Charm", spec = "ALL" },
    [19682] = { src = "Tailoring (ZG) — Bloodvine Vest", spec = "FIRE" },
    [21179] = { src = "AQ40 (C'Thun) — Band of Dark Dominion", spec = "ALL" },
    [23049] = { src = "Naxx (Sapphiron) — Sapphiron's Left Eye", spec = "ALL" },
    [22589] = { src = "Naxx (Atiesh) — Greatstaff of the Guardian", spec = "ALL" },
}

function Gear:GetWishlistSource(itemLink)
    local id = NS.GetItemIDFromLink(itemLink)
    if not id then return nil end
    if VRKMageDB and VRKMageDB.gearCustomWishlist and VRKMageDB.gearCustomWishlist[id] then
        return VRKMageDB.gearCustomWishlist[id]
    end
    local entry = MAGE_WISHLIST[id]
    if entry then
        if entry.spec == "ALL" or entry.spec == NS.GetActiveSpec() then
            return entry.src
        end
    end
    return nil
end

function Gear:ValidateWishlist()
    local bad = 0
    for id in pairs(MAGE_WISHLIST) do
        if type(id) ~= "number" or id <= 0 then bad = bad + 1 end
    end
    NS.Print(string.format("  Wishlist integrity     : %d items (%d invalid)", 36, bad))
end

function Gear:PrintWishlist()
    NS.Print("|cffffcc33=== VRK Mage Pre-BiS / Raid / Custom Wishlist ===|r")
    NS.Print("  |cff69ccf0SM/Mara/ST:|r Hypnotic Blade, Illusionary Rod (7713), Charstone Dirk, Spire of Hakkar")
    NS.Print("  |cff69ccf0Pre-BiS:|r Briarwood Reed, Burst of Knowledge, Rod of Ogre Magi, Witchblade, Spellweaver's Turban")
    NS.Print("  |cff69ccf0Raids:|r ToEP, Azuresong Mageblade, Neltharion's Tear, MQG, ZHC, Bloodvine Vest")
    if VRKMageDB and VRKMageDB.gearCustomWishlist and next(VRKMageDB.gearCustomWishlist) then
        local c = {}
        for id in pairs(VRKMageDB.gearCustomWishlist) do c[#c + 1] = tostring(id) end
        NS.Print("  |cff33ff99Custom IDs:|r " .. table.concat(c, ", "))
    end
    NS.Print("|cff888899Use /vrkmage bis add <itemID> or /vrkmage bis remove <itemID> to customize.|r")
end

-- Tooltip Annotation (#97 resist, #98 DE/AH/Vendor, #99 Shift breakdown, #102 Lvl vs 60 enchants)
local ALL_SPECS = { "ARCANE", "FIRE", "FROST" }

local function AnnotateTooltip(tooltip, itemLink)
    if not tooltip or not itemLink then return end
    if VRKMageDB and VRKMageDB.gearTooltips == false then return end

    local activeSpec = NS.GetActiveSpec()
    local specMeta = NS.GetSpecMeta(activeSpec)
    local cmp = Gear:Compare(itemLink, activeSpec)
    if not cmp or cmp.verdict == "EQUIPPED" then return end

    tooltip:AddLine(" ")
    local prof = cmp.cand.profileTag or "Lvl"
    local prefix = specMeta.hex .. "VRK " .. specMeta.name .. " (" .. prof .. ")|r"

    if cmp.verdict == "UNUSABLE" then
        tooltip:AddDoubleLine(prefix, "|cffcc4444" .. (cmp.reason or "NOT MAGE") .. " (PASS)|r")
    elseif cmp.verdict == "UPGRADE" then
        local lvlNote = cmp.reqLevelTooHigh and (" |cffff9944(Req Lv" .. cmp.cand.info.reqLevel .. ")|r") or ""
        tooltip:AddDoubleLine(string.format("%s: %.1f", prefix, cmp.candScore), string.format("|cff22ff66UPGRADE +%.1f%% (+%.1f)|r%s", cmp.pct, cmp.diff, lvlNote))
        if cmp.vsText and cmp.vsText ~= "" then tooltip:AddLine("  |cff9999bbvs.|r " .. cmp.vsText, 0.75, 0.75, 0.85) end
    elseif cmp.verdict == "SPECIAL" then
        tooltip:AddDoubleLine(prefix, "|cffffcc33CASTER PROC TRINKET (CHECK!)|r")
    elseif cmp.verdict == "SIDEGRADE" then
        tooltip:AddDoubleLine(string.format("%s: %.1f", prefix, cmp.candScore), string.format("|cffffdd44SIDEGRADE (%+.1f%%)|r", cmp.pct))
    else
        tooltip:AddDoubleLine(string.format("%s: %.1f", prefix, cmp.candScore), string.format("|cff999999DOWNGRADE (%.1f%% / %.1f)|r", cmp.pct, cmp.diff))
    end

    -- #99 Hold SHIFT for numeric stat weight breakdown
    if IsShiftKeyDown and IsShiftKeyDown() and cmp.cand.usable and cmp.cand.weights then
        local st, w = cmp.cand.stats, cmp.cand.weights
        local br = {}
        if st.spellPower > 0 then br[#br + 1] = string.format("SP: +%.1f", st.spellPower * w.spellPower) end
        if st.intellect > 0 then br[#br + 1] = string.format("Int: +%.1f", st.intellect * w.intellect) end
        if st.spellHitPct > 0 then br[#br + 1] = string.format("Hit: +%.1f", st.spellHitPct * w.spellHitPct) end
        if st.spellCritPct > 0 then br[#br + 1] = string.format("Crit: +%.1f", st.spellCritPct * w.spellCritPct) end
        if st.spellHastePct > 0 then br[#br + 1] = string.format("Haste: +%.1f", st.spellHastePct * (w.spellHastePct or 9)) end
        if #br > 0 then tooltip:AddLine("  |cff88bbffBreakdown:|r " .. table.concat(br, " | ")) end
    end

    -- Off-Spec upgrade hint
    if (not VRKMageDB or VRKMageDB.gearOffSpec ~= false) and cmp.verdict ~= "UPGRADE" then
        local offParts = {}
        for i = 1, #ALL_SPECS do
            local sp = ALL_SPECS[i]
            if sp ~= activeSpec then
                local oc = Gear:Compare(itemLink, sp)
                if oc and oc.verdict == "UPGRADE" and oc.pct >= 5.0 then
                    local om = NS.GetSpecMeta(sp)
                    offParts[#offParts + 1] = string.format("%s%s +%.0f%%|r", om.hex, om.name, oc.pct)
                end
            end
        end
        if #offParts > 0 then tooltip:AddLine("  |cffaaaaaaOff-Spec Upgrade:|r " .. table.concat(offParts, " | ")) end
    end

    -- #475 Saved-Set & Wishlist vendor safety notice in tooltip!
    local wishPre = Gear:GetWishlistSource(itemLink)
    if wishPre then
        tooltip:AddLine("  |cffffd233[Wishlist Item] — Don't vendor or DE!|r")
    end
    if VRKMageDB and VRKMageDB.specSets then
        local itemKey = NS.GetItemKeyNoEnchant(itemLink)
        if itemKey then
            for sName, setTbl in pairs(VRKMageDB.specSets) do
                if type(setTbl) == "table" then
                    for _, savedKey in pairs(setTbl) do
                        local sk = (type(savedKey) == "number") and (tostring(savedKey) .. ":0") or savedKey
                        if sk == itemKey then
                            tooltip:AddLine("  |cff55ccff[Saved Set: " .. tostring(sName) .. "] — Don't vendor!|r")
                            break
                        end
                    end
                end
            end
        end
    end

    -- #97 Resist badge warning
    local resBadge = FormatResistBadge(cmp.cand.stats.resist)
    if resBadge then
        tooltip:AddLine("  |cffff9933Resist Set Piece:|r " .. resBadge .. " (Keep for raids!)")
    end

    -- #98 DE / AH / Vendor recommendation on non-upgrades
    if cmp.verdict ~= "UPGRADE" and not resBadge then
        local q = cmp.cand.info.quality or 1
        if cmp.cand.info.bindType == 2 and q >= 2 then
            tooltip:AddLine("  |cffffcc33BoE — Check Auction House before vendoring!|r")
        elseif q >= 3 then
            tooltip:AddLine("  |cffbb88ffBoP Rare/Epic — Consider Disenchanting|r")
        end
    end

    local wishSrc = Gear:GetWishlistSource(itemLink)
    if wishSrc then tooltip:AddLine("  |cffffd233★ MAGE WISHLIST:|r " .. wishSrc) end

    -- #102 Leveling vs Raid Lv60 Enchants
    local is60 = (NS.Readable(UnitLevel("player")) or 1) >= 60
    local ENCH_REC = is60 and {
        INVTYPE_HEAD = "Arcanum of Focus (+8 SP) / ZG Enchant", INVTYPE_SHOULDER = "Zandalar Signet of Mojo",
        INVTYPE_LEGS = "Arcanum of Focus (+8 SP) / ZG Enchant", INVTYPE_CHEST = "+4 All Stats / +100 Mana",
        INVTYPE_ROBE = "+4 All Stats / +100 Mana", INVTYPE_WRIST = "+7 Intellect / +4 MP5",
        INVTYPE_HAND = (activeSpec == "FIRE" and "+20 Fire Power") or (activeSpec == "FROST" and "+20 Frost Power") or "+20 Spell Power",
        INVTYPE_FEET = "Minor Speed / +7 Stamina", INVTYPE_CLOAK = "Subtlety (-2% Threat)",
        INVTYPE_WEAPON = "+30 Spell Power", INVTYPE_WEAPONMAINHAND = "+30 Spell Power", INVTYPE_2HWEAPON = "+30 Spell Power",
    } or {
        INVTYPE_CHEST = "+50 Mana / +3 Stats", INVTYPE_ROBE = "+50 Mana / +3 Stats",
        INVTYPE_WRIST = "+5 Intellect", INVTYPE_FEET = "Minor Speed (huge leveling QoL!)",
        INVTYPE_WEAPON = "+22 Intellect / Lesser SP", INVTYPE_2HWEAPON = "+22 Intellect / Lesser SP",
    }
    local recEnch = ENCH_REC[cmp.cand.info.equipLoc]
    if recEnch and (cmp.verdict == "UPGRADE" or (cmp.cand.info.quality or 0) >= 3) then
        tooltip:AddLine("  |cff99bbffBest Enchant:|r " .. recEnch)
    end
end

local ENCHANTABLE_SLOTS = { { id = 5, name = "Chest" }, { id = 8, name = "Boots" }, { id = 9, name = "Bracers" }, { id = 10, name = "Gloves" }, { id = 15, name = "Cloak" }, { id = 16, name = "Weapon" } }

-- #100 Weakest 3 Slots + #91 Effective Hit (gear + talents!)
function Gear:PrintGearAudit()
    local spec = NS.GetActiveSpec()
    local sm = NS.GetSpecMeta(spec)
    local totalScore, totalHitPct = 0, 0
    local unenchanted, slotScores = {}, {}
    local slotNames = { [1]="Head",[2]="Neck",[3]="Shoulder",[5]="Chest",[6]="Waist",[7]="Legs",[8]="Boots",[9]="Bracers",[10]="Gloves",[11]="Ring1",[12]="Ring2",[13]="Trinket1",[14]="Trinket2",[15]="Cloak",[16]="MH/2H",[17]="OH",[18]="Wand" }

    for slot = 1, 18 do
        if slot ~= 4 then
            local link = GetEquippedLinkSafe(slot)
            if link then
                local res = self:ScoreItem(link, spec)
                if res then
                    totalScore = totalScore + (res.score or 0)
                    totalHitPct = totalHitPct + (res.stats.spellHitPct or 0)
                    slotScores[#slotScores + 1] = { name = slotNames[slot] or ("S" .. slot), score = res.score or 0 }
                end
            else
                slotScores[#slotScores + 1] = { name = slotNames[slot] or ("S" .. slot), score = 0 }
            end
        end
    end

    for i = 1, #ENCHANTABLE_SLOTS do
        local es = ENCHANTABLE_SLOTS[i]
        local link = GetEquippedLinkSafe(es.id)
        if link then
            local info = GetItemInfoSafe(link)
            if info and (info.quality or 0) >= 3 and NS.GetItemEnchantID(link) == 0 then
                unenchanted[#unenchanted + 1] = es.name
            end
        end
    end

    table.sort(slotScores, function(a, b) return a.score < b.score end)
    local weak = {}
    for i = 1, math.min(3, #slotScores) do weak[#weak + 1] = string.format("%s (%.0f)", slotScores[i].name, slotScores[i].score) end

    local talentHit = GetTalentSpellHitPct(spec)
    local effHit = totalHitPct + talentHit
    NS.Print(string.format("%s%s Gear Audit:|r Score: |cff33ff99%.1f|r | Hit: |cff69ccf0+%d%% gear + %d%% talent = %d%%|r (Need +%d%% Boss)",
        sm.hex, sm.name, totalScore, totalHitPct, talentHit, effHit, math.max(0, 16 - effHit)))
    NS.Print("|cffffcc33Weakest 3 slots:|r " .. table.concat(weak, ", "))
    if #unenchanted > 0 then NS.Print("|cffffbb33Missing Enchants (Rare/Epic):|r " .. table.concat(unenchanted, ", "))
    else NS.Print("|cff33ff99All Rare/Epic enchantable slots are enchanted!|r") end
end

function Gear:RecordUpgrade(link, pct)
    if not VRKMageDB or not link then return end
    VRKMageDB.upgradeLog = VRKMageDB.upgradeLog or {}
    table.insert(VRKMageDB.upgradeLog, 1, { link = link, pct = pct or 0, zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "", spec = NS.GetActiveSpec() })
    if #VRKMageDB.upgradeLog > 25 then table.remove(VRKMageDB.upgradeLog, 26) end
end

function Gear:PrintUpgradeLog()
    local log = VRKMageDB and VRKMageDB.upgradeLog
    if not log or #log == 0 then NS.Print("No recorded gear upgrades yet."); return end
    NS.Print("|cff33ff99=== VRK Mage Recent Upgrades ===|r")
    for i = 1, math.min(10, #log) do
        local e = log[i]
        NS.Print(string.format("  %d. %s |cff33ff99+%.1f%%|r (%s — %s)", i, e.link or "?", e.pct or 0, e.spec or "ARCANE", e.zone or ""))
    end
end

-- #488 Undo last equipment swap recorded from Upgrade Popup (/vrkmage undoswap)
function Gear:UndoLastSwap()
    if InCombatLockdown and InCombatLockdown() then NS.Print("Cannot swap gear in combat!"); return end
    local hist = VRKMageDB and VRKMageDB.swapHistory
    if not hist or #hist == 0 then NS.Print("No recent upgrade swap to undo."); return end
    local entry = table.remove(hist, 1)
    if not entry or not entry.old then return end
    local equipFn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if equipFn then
        pcall(equipFn, entry.old, entry.slot)
        self:ClearCache()
        NS.Print("Reverted swap back to: " .. tostring(entry.old))
    end
end

-- #101 Extended Consumables Audit
function Gear:PrintConsumablesAudit()
    local checks = {
        { label = "Mana Potions",      ids = NS.MANA_POTION_IDS },
        { label = "Dark/Demonic Rune", ids = { 20520, 12662 } },
        { label = "Spell Elixir",      ids = { 13454, 9155, 21546, 17708 } },
        { label = "Flask",             ids = { 13512, 13511 } },
        { label = "Brilliant Wiz Oil", ids = { 20749 } },
        { label = "Brilliant Mana Oil",ids = { 20748 } },
        { label = "LIP / FAP",         ids = { 3387, 5634 } },
        { label = "Whipper Root",      ids = { 11951 } },
        { label = "Swiftness / Noggen",ids = { 2459, 8529 } },
        { label = "Mana Gem",          ids = { 22044, 8008, 8007, 5513, 5514 } },
        { label = "Conjured Water",    ids = NS.CONJURED_WATER_IDS },
        { label = "Arcane Powder",     ids = { 17020 } },
        { label = "Rune of Portals",   ids = { 17032 } },
        { label = "Light Feathers",    ids = { 17056 } },
    }
    NS.Print("|cffc084ff=== Pre-Dungeon / Raid Consumables Audit ===|r")
    for i = 1, #checks do
        local tot = 0
        for j = 1, #checks[i].ids do tot = tot + NS.GetItemCountSafe(checks[i].ids[j]) end
        NS.Print(string.format("  %-20s: %s%d|r", checks[i].label, tot > 0 and "|cff33ff99" or "|cffff5555", tot))
    end
end

function Gear:UpdateMerchantUpgrades()
    if VRKMageDB and (VRKMageDB.gearTooltips == false or VRKMageDB.gearMerchantArrows == false) then return end
    if not MerchantFrame or not MerchantFrame:IsShown() then return end
    local perPage = MERCHANT_ITEMS_PER_PAGE or 10
    local page = MerchantFrame.page or 1
    for i = 1, perPage do
        local btn = _G["MerchantItem" .. i .. "ItemButton"]
        if btn then
            if not btn.vrkVendorArrow then
                local a = btn:CreateTexture(nil, "OVERLAY", nil, 7)
                a:SetSize(16, 16); a:SetPoint("TOPLEFT", 1, -1)
                a:SetTexture("Interface\\Buttons\\UI-MicroStream-Green"); a:SetTexCoord(0, 1, 1, 0); a:Hide()
                btn.vrkVendorArrow = a
            end
            local idx = (page - 1) * perPage + i
            local link = GetMerchantItemLink and NS.Readable(GetMerchantItemLink(idx))
            local cmp = link and self:Compare(link) or nil
            if cmp and cmp.verdict == "UPGRADE" then
                btn.vrkVendorArrow:SetVertexColor(0.20, 1.00, 0.45, 1.0)
                btn.vrkVendorArrow:Show()
            else
                btn.vrkVendorArrow:Hide()
            end
        end
    end
end

function Gear:UpdateExtraWindowArrows(event)
    if event == "BANKFRAME_OPENED" then
        self:UpdateBagArrows()
    elseif event == "MAIL_SHOW" and InboxFrame then
        -- #94 / #465 Mail attachment upgrade arrows on inbox buttons
        for i = 1, 7 do
            local btn = _G["MailItem" .. i .. "Button"]
            if btn then
                if not btn.vrkMailArrow then
                    local a = btn:CreateTexture(nil, "OVERLAY", nil, 7)
                    a:SetSize(14, 14); a:SetPoint("TOPLEFT", 1, -1)
                    a:SetTexture("Interface\\Buttons\\UI-MicroStream-Green"); a:SetTexCoord(0, 1, 1, 0); a:Hide()
                    btn.vrkMailArrow = a
                end
                local show = false
                if GetInboxItemLink then
                    for att = 1, 12 do
                        local ok, link = pcall(GetInboxItemLink, i, att)
                        link = ok and NS.Readable(link) or nil
                        if link then
                            local cmp = self:Compare(link)
                            if cmp and cmp.verdict == "UPGRADE" then show = true; break end
                        end
                    end
                end
                btn.vrkMailArrow:SetShown(show)
            end
        end
    elseif event == "AUCTION_HOUSE_SHOW" then
        -- #94 / #464 Classic Auction House browse row upgrade arrows
        local num = GetNumAuctionItems and NS.Readable(GetNumAuctionItems("list")) or 0
        if type(num) == "number" and num > 0 and GetAuctionItemLink then
            for i = 1, math.min(8, num) do
                local btn = _G["BrowseButton" .. i .. "Item"]
                if btn then
                    if not btn.vrkAHArrow then
                        local a = btn:CreateTexture(nil, "OVERLAY", nil, 7)
                        a:SetSize(14, 14); a:SetPoint("TOPLEFT", 1, -1)
                        a:SetTexture("Interface\\Buttons\\UI-MicroStream-Green"); a:SetTexCoord(0, 1, 1, 0); a:Hide()
                        btn.vrkAHArrow = a
                    end
                    local ok, link = pcall(GetAuctionItemLink, "list", i)
                    link = ok and NS.Readable(link) or nil
                    local cmp = link and self:Compare(link) or nil
                    btn.vrkAHArrow:SetShown(cmp ~= nil and cmp.verdict == "UPGRADE")
                end
            end
        end
        -- #464 Modern 12.0+ AuctionHouseFrame scrollbox compatibility
        if AuctionHouseFrame and AuctionHouseFrame.BrowseResultsFrame and AuctionHouseFrame.BrowseResultsFrame.ItemList then
            local box = AuctionHouseFrame.BrowseResultsFrame.ItemList.ScrollBox
            if box and box.ForEachFrame then
                pcall(box.ForEachFrame, box, function(row)
                    if not row.vrkAHArrow then
                        local a = row:CreateTexture(nil, "OVERLAY", nil, 7)
                        a:SetSize(12, 12); a:SetPoint("LEFT", row, "LEFT", 2, 0)
                        a:SetTexture("Interface\\Buttons\\UI-MicroStream-Green"); a:SetTexCoord(0, 1, 1, 0); a:Hide()
                        row.vrkAHArrow = a
                    end
                    local data = row.rowData
                    local itemID = data and data.itemKey and NS.Readable(data.itemKey.itemID)
                    local cmp = itemID and self:Compare("item:" .. itemID) or nil
                    row.vrkAHArrow:SetShown(cmp ~= nil and cmp.verdict == "UPGRADE")
                end)
            end
        end
    elseif event == "GUILDBANKFRAME_OPENED" and GuildBankFrame then
        for col = 1, 7 do
            for row = 1, 14 do
                local btn = _G["GuildBankColumn" .. col .. "Button" .. row]
                if btn and GetGuildBankItemLink and GetCurrentGuildBankTab then
                    if not btn.vrkGBArrow then
                        local a = btn:CreateTexture(nil, "OVERLAY", nil, 7)
                        a:SetSize(14, 14); a:SetPoint("TOPLEFT", 1, -1)
                        a:SetTexture("Interface\\Buttons\\UI-MicroStream-Green"); a:SetTexCoord(0, 1, 1, 0); a:Hide()
                        btn.vrkGBArrow = a
                    end
                    local slot = (col - 1) * 14 + row
                    local ok, link = pcall(GetGuildBankItemLink, GetCurrentGuildBankTab(), slot)
                    link = ok and NS.Readable(link) or nil
                    local cmp = link and self:Compare(link) or nil
                    btn.vrkGBArrow:SetShown(cmp ~= nil and cmp.verdict == "UPGRADE")
                end
            end
        end
    end
end

function Gear:UpdateBagAddonCompat()
    -- #103 / #582 Generic fallback compatibility for ElvUI / Bagnon / BetterBags / ArkInventory
    if ElvUI_ContainerFrame and ElvUI_ContainerFrame:IsShown() then
        for bag = 0, 5 do
            for slot = 1, 36 do
                local btn = _G["ElvUI_ContainerFrameBag" .. bag .. "Slot" .. slot]
                if btn and btn:IsShown() then UpdateSingleBagButton(btn, bag, slot) end
            end
        end
    end
    for bag = 0, 5 do
        for slot = 1, 36 do
            local bBtn = _G["BagnonContainerItem" .. (bag * 36 + slot)]
            if bBtn and bBtn:IsShown() and bBtn.GetBag and bBtn.GetID then
                UpdateSingleBagButton(bBtn, bBtn:GetBag(), bBtn:GetID())
            end
            local arkBtn = _G["ARKINV_Frame1ScrollContainerBag" .. (bag + 1) .. "Item" .. slot]
            if arkBtn and arkBtn:IsShown() then UpdateSingleBagButton(arkBtn, bag, slot) end
        end
    end
    if BetterBags_BagsFrame and BetterBags_BagsFrame:IsShown() and BetterBags_BagsFrame.GetChildren then
        for _, child in ipairs({ BetterBags_BagsFrame:GetChildren() }) do
            if child.GetBagID and child.GetSlotID then
                UpdateSingleBagButton(child, child:GetBagID(), child:GetSlotID())
            end
        end
    end
end

function Gear:UpdateCharacterSheetScore()
    if not PaperDollFrame then return end
    if VRKMageDB and VRKMageDB.gearCharScore == false then
        if self.charScoreLabel then self.charScoreLabel:Hide() end
        if self.hitCapBar then self.hitCapBar:Hide() end
        return
    end
    if not self.charScoreLabel then
        local txt = PaperDollFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        txt:SetPoint("TOP", PaperDollFrame, "TOP", 0, -40)
        txt:SetShadowOffset(1, -1)
        self.charScoreLabel = txt
    end
    -- #459 Hit Cap Visualizer Bar on Character Sheet
    if not self.hitCapBar then
        local hb = CreateFrame("StatusBar", "VRKMageHitCapBar", PaperDollFrame, "BackdropTemplate")
        hb:SetSize(130, 10)
        hb:SetPoint("TOP", self.charScoreLabel, "BOTTOM", 0, -2)
        hb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        hb:SetMinMaxValues(0, 16)
        hb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        hb:SetBackdropColor(0.05, 0.05, 0.12, 0.85)
        local hTxt = hb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hTxt:SetPoint("CENTER"); hTxt:SetFont("Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
        hb.txt = hTxt
        self.hitCapBar = hb
    end
    local spec = NS.GetActiveSpec()
    local sm = NS.GetSpecMeta(spec)
    local total, gearHit = 0, 0
    for slot = 1, 18 do
        if slot ~= 4 then
            local link = GetEquippedLinkSafe(slot)
            if link then
                local res = self:ScoreItem(link, spec)
                if res then
                    total = total + (res.score or 0)
                    gearHit = gearHit + (res.stats.spellHitPct or 0)
                end
            end
        end
    end
    local effHit = gearHit + GetTalentSpellHitPct(spec)
    self.charScoreLabel:SetText(string.format("%sVRK %s Score: %.1f|r", sm.hex, sm.name, total))
    self.charScoreLabel:Show()
    self.hitCapBar:SetValue(math.min(16, effHit))
    if effHit >= 16 then self.hitCapBar:SetStatusBarColor(0.20, 0.95, 0.45, 0.95)
    elseif effHit >= 10 then self.hitCapBar:SetStatusBarColor(1.00, 0.80, 0.25, 0.95)
    else self.hitCapBar:SetStatusBarColor(0.95, 0.35, 0.30, 0.95) end
    self.hitCapBar.txt:SetText(string.format("Hit %d/16%%", effHit))
    self.hitCapBar:Show()
end

function Gear:GetCachedTotalSP()
    local total = 0
    local spec = NS.GetActiveSpec()
    for slot = 1, 18 do
        if slot ~= 4 then
            local link = GetEquippedLinkSafe(slot)
            if link then
                local res = self:ScoreItem(link, spec)
                if res and res.stats then
                    total = total + (res.stats.spellPower or 0)
                        + (spec == "ARCANE" and (res.stats.arcanePower or 0) or 0)
                        + (spec == "FIRE" and (res.stats.firePower or 0) or 0)
                        + (spec == "FROST" and (res.stats.frostPower or 0) or 0)
                end
            end
        end
    end
    return total
end

local function InitTooltipHook()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
            local link = nil
            if tooltip.GetItem then
                local ok, _, itemLink = pcall(tooltip.GetItem, tooltip)
                if ok then link = NS.Readable(itemLink) end
            end
            if not link and data and data.hyperlink then link = NS.Readable(data.hyperlink) end
            if link then AnnotateTooltip(tooltip, link) end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
            local ok, _, itemLink = pcall(tooltip.GetItem, tooltip)
            local link = ok and NS.Readable(itemLink) or nil
            if link then AnnotateTooltip(tooltip, link) end
        end)
    end
end

-- Loot Roll Overlay (#96 Duplicate Unique Safeguard!)
local rollOverlays = {}

local function EnsureRollOverlay(frame)
    if rollOverlays[frame] then return rollOverlays[frame] end
    local banner = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    banner:SetSize(268, 22); banner:SetPoint("BOTTOM", frame, "TOP", 0, 2); banner:SetFrameStrata("HIGH")
    banner:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    banner:SetBackdropColor(0.05, 0.04, 0.10, 0.92)
    local txt = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    txt:SetPoint("CENTER"); txt:SetShadowOffset(1, -1); banner.text = txt
    local needGlow = nil
    if frame.NeedButton then
        needGlow = frame.NeedButton:CreateTexture(nil, "OVERLAY")
        needGlow:SetSize(44, 44); needGlow:SetPoint("CENTER", frame.NeedButton, "CENTER", 0, 0)
        needGlow:SetTexture("Interface\\GLUES\\MODELS\\UI_Draenei\\GenericGlow64"); needGlow:SetBlendMode("ADD")
        needGlow:SetVertexColor(0.15, 1.00, 0.40, 0.95); needGlow:Hide()
    end
    frame:HookScript("OnHide", function() banner:Hide(); if needGlow then needGlow:Hide() end end)
    rollOverlays[frame] = { banner = banner, needGlow = needGlow, activeUpgrade = false }
    return rollOverlays[frame]
end

function Gear:UpdateLootRollFrames(playSoundOnNew)
    if VRKMageDB and VRKMageDB.gearLootRoll == false then
        for _, ov in pairs(rollOverlays) do ov.banner:Hide(); if ov.needGlow then ov.needGlow:Hide() end end
        return
    end
    local maxFrames = NUM_GROUP_LOOT_FRAMES or 4
    for i = 1, maxFrames do
        local frame = _G["GroupLootFrame" .. i]
        if frame and frame:IsShown() and frame.rollID then
            local ok, link = pcall(GetLootRollItemLink, frame.rollID)
            link = ok and NS.Readable(link) or nil
            local ov = EnsureRollOverlay(frame)
            if link then
                local cmp = self:Compare(link)
                local itemID = NS.GetItemIDFromLink(link)
                local ownedCnt = itemID and NS.GetItemCountSafe(itemID, true) or 0
                if cmp and cmp.cand.stats.isUnique and ownedCnt > 0 then
                    ov.banner.text:SetText("|cffff4444DUPLICATE UNIQUE! ALREADY OWNED — PASS!|r")
                    ov.banner:SetBackdropBorderColor(1.0, 0.25, 0.25, 1.0); ov.banner:SetBackdropColor(0.20, 0.04, 0.04, 0.95)
                    ov.banner:Show(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
                elseif cmp then
                    local specNameUpper = NS.GetSpecMeta().name:upper()
                    local wishSrc = self:GetWishlistSource(link)
                    if wishSrc then
                        ov.banner.text:SetText("|cffffd233★ MAGE WISHLIST DROP — ROLL NEED! ★|r")
                        ov.banner:SetBackdropBorderColor(1.00, 0.82, 0.18, 1.0); ov.banner:SetBackdropColor(0.20, 0.14, 0.02, 0.96)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Show() end
                        if playSoundOnNew and not ov.activeUpgrade then NS.PlaySoundKey("ready") end
                        ov.activeUpgrade = true
                    elseif cmp.verdict == "UPGRADE" then
                        local lvlStr = cmp.reqLevelTooHigh and (" (Lv" .. cmp.cand.info.reqLevel .. ")") or ""
                        ov.banner.text:SetText(string.format("|cff22ff66★ %s UPGRADE +%.0f%% — ROLL NEED! ★|r%s", specNameUpper, cmp.pct, lvlStr))
                        ov.banner:SetBackdropBorderColor(0.15, 1.00, 0.45, 1.0); ov.banner:SetBackdropColor(0.03, 0.16, 0.08, 0.95)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Show() end
                        if playSoundOnNew and not ov.activeUpgrade then NS.PlaySoundKey("ready") end
                        ov.activeUpgrade = true
                    elseif cmp.verdict == "SPECIAL" then
                        ov.banner.text:SetText("|cffffcc33★ CASTER PROC TRINKET — CHECK / NEED!|r")
                        ov.banner:SetBackdropBorderColor(1.0, 0.82, 0.25, 1.0); ov.banner:SetBackdropColor(0.16, 0.12, 0.03, 0.92)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Show() end; ov.activeUpgrade = true
                    elseif cmp.verdict == "SIDEGRADE" then
                        ov.banner.text:SetText(string.format("|cffffdd55SIDEGRADE (%+.0f%%) — Check Stats|r", cmp.pct))
                        ov.banner:SetBackdropBorderColor(0.95, 0.80, 0.25, 0.85); ov.banner:SetBackdropColor(0.10, 0.09, 0.04, 0.90)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
                    elseif cmp.verdict == "UNUSABLE" then
                        ov.banner.text:SetText("|cffbb5555" .. (cmp.reason or "NOT MAGE") .. " — PASS / GREED|r")
                        ov.banner:SetBackdropBorderColor(0.55, 0.22, 0.22, 0.80); ov.banner:SetBackdropColor(0.10, 0.04, 0.04, 0.88)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
                    else
                        ov.banner.text:SetText(string.format("|cff9999aaDOWNGRADE (%.0f%%) — GREED|r", cmp.pct))
                        ov.banner:SetBackdropBorderColor(0.40, 0.40, 0.48, 0.75); ov.banner:SetBackdropColor(0.06, 0.06, 0.09, 0.88)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
                    end
                else
                    ov.banner:Hide(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
                end
            else
                ov.banner:Hide(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
            end
        end
    end
end

-- Upgrade Popup (#17 FIXED: EquipCursorItem into weaker ring/trinket slot explicitly!)
local popupExpire, popupItem, knownBagLinks, bagsSeeded = 0, nil, {}, false

local function EquipBagItem(bag, slot, itemLink, targetSlot)
    if InCombatLockdown and InCombatLockdown() then
        NS.Print("Cannot equip during combat — try again right after combat!")
        return false
    end
    if C_Container and C_Container.PickupContainerItem and EquipCursorItem then
        local curLink = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
        if curLink == itemLink then
            C_Container.PickupContainerItem(bag, slot)
            if targetSlot and (targetSlot == 11 or targetSlot == 12 or targetSlot == 13 or targetSlot == 14 or targetSlot == 17) then
                EquipCursorItem(targetSlot)
                return true
            elseif AutoEquipCursorItem then
                AutoEquipCursorItem()
                return true
            end
        end
    end
    local equipFn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if equipFn and itemLink then pcall(equipFn, itemLink, targetSlot); return true end
    return false
end

function Gear:InitPopup()
    if self.popup then return end
    local f = CreateFrame("Frame", "VRKMageUpgradePopup", UIParent, "BackdropTemplate")
    f:SetSize(296, 68); f:SetPoint("CENTER", UIParent, "CENTER", 0, 265); f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.04, 0.11, 0.07, 0.95); f:SetBackdropBorderColor(0.20, 1.00, 0.50, 0.98)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "gearPos") end end)

    local iconBtn = CreateFrame("Frame", nil, f)
    iconBtn:SetSize(44, 44); iconBtn:SetPoint("LEFT", f, "LEFT", 10, 0); iconBtn:EnableMouse(true)
    iconBtn:SetScript("OnEnter", function(selfIcon) if popupItem and popupItem.link then GameTooltip:SetOwner(selfIcon, "ANCHOR_RIGHT"); pcall(GameTooltip.SetHyperlink, GameTooltip, popupItem.link); GameTooltip:Show() end end)
    iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local iconTex = iconBtn:CreateTexture(nil, "ARTWORK"); iconTex:SetAllPoints(); iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92); self.popIcon = iconTex

    local header = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header:SetPoint("TOPLEFT", iconBtn, "TOPRIGHT", 8, 2); header:SetText("|cff22ff66★ UPGRADE!|r"); self.popHeader = header

    local itemText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    itemText:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2); itemText:SetWidth(155); itemText:SetJustifyH("LEFT"); itemText:SetWordWrap(false); self.popItemText = itemText

    local statText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statText:SetPoint("TOPLEFT", itemText, "BOTTOMLEFT", 0, -2); statText:SetWidth(155); statText:SetJustifyH("LEFT"); statText:SetWordWrap(false); statText:SetTextColor(0.65, 0.92, 0.80); self.popStatText = statText

    local equipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    equipBtn:SetSize(64, 24); equipBtn:SetPoint("RIGHT", f, "RIGHT", -10, -6); equipBtn:SetText("Equip")
    equipBtn:SetScript("OnClick", function()
        if not popupItem or popupItem.isTest then f:Hide(); popupExpire = 0; return end
        if EquipBagItem(popupItem.bag, popupItem.slot, popupItem.link, popupItem.replaceSlot) then
            NS.Print("Equipped upgrade: " .. popupItem.link)
            if NS.GearAdvisor then
        local prevLink = GetEquippedLinkSafe(popupItem.replaceSlot or 16)
        if prevLink then
            VRKMageDB.swapHistory = VRKMageDB.swapHistory or {}
            table.insert(VRKMageDB.swapHistory, 1, { old = prevLink, new = popupItem.link, slot = popupItem.replaceSlot or 16 })
            if #VRKMageDB.swapHistory > 10 then table.remove(VRKMageDB.swapHistory, 11) end
        end
    end
    Gear:RecordUpgrade(popupItem.link, popupItem.pct)
            f:Hide(); popupExpire = 0; Gear:ClearCache()
            C_Timer.After(0.4, function() Gear:UpdateBagArrows() end)
        end
    end)
    self.popEquipBtn = equipBtn

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(20, 20); closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide(); popupExpire = 0 end)
    f:Hide(); self.popup = f; self:ApplySettings()
end

function Gear:ShowUpgradePopup(bag, slot, cmp)
    if not self.popup or (VRKMageDB and VRKMageDB.gearPopup == false) then return end
    popupItem = { bag = bag, slot = slot, link = cmp.cand.info.link, pct = cmp.pct, replaceSlot = cmp.replaceSlot }
    local specMeta = NS.GetSpecMeta()
    self.popIcon:SetTexture(cmp.cand.info.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    self.popHeader:SetText(string.format("|cff22ff66★ %s UPGRADE +%.1f%%!|r", specMeta.name:upper(), cmp.pct))
    self.popItemText:SetText(cmp.cand.info.link)
    local summary = FormatStatSummary(cmp.cand.stats)
    self.popStatText:SetText(summary ~= "" and summary or string.format("+%.1f %s pts", cmp.diff, specMeta.name))
    if cmp.reqLevelTooHigh then self.popEquipBtn:SetText("Lv" .. cmp.cand.info.reqLevel); self.popEquipBtn:Disable()
    elseif InCombatLockdown and InCombatLockdown() then self.popEquipBtn:SetText("Combat"); self.popEquipBtn:Disable()
    else self.popEquipBtn:SetText("Equip"); self.popEquipBtn:Enable() end
    popupExpire = GetTime() + 10; self.popup:Show(); NS.PlaySoundKey("ready")
end

function Gear:ShowTestPopup(silent)
    if not self.popup then self:InitPopup() end
    local specMeta = NS.GetSpecMeta()
    popupItem = { isTest = true, link = nil }
    self.popIcon:SetTexture("Interface\\Icons\\INV_Staff_30")
    self.popHeader:SetText(string.format("|cff22ff66★ %s UPGRADE +18.5%%! (TEST)|r", specMeta.name:upper()))
    self.popItemText:SetText("|cffa335ee[Staff of the Archmage]|r")
    self.popStatText:SetText("+18 Int, +34 SP, +1% Hit")
    self.popEquipBtn:SetText("Equip"); self.popEquipBtn:Enable()
    popupExpire = GetTime() + 8; self.popup:Show()
    if not silent then NS.PlaySoundKey("ready") end
end

function Gear:ScanBagsForNewUpgrades()
    local current, bestNew = {}, nil
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    for bag = 0, maxBag do
        local numSlots = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
                if link then
                    current[link] = (current[link] or 0) + 1
                    if bagsSeeded and (not knownBagLinks[link] or current[link] > knownBagLinks[link]) then
                        local cmp = self:Compare(link)
                        if cmp and cmp.verdict == "UPGRADE" and (not bestNew or cmp.pct > bestNew.cmp.pct) then
                            bestNew = { bag = bag, slot = slot, cmp = cmp }
                        end
                    end
                end
            end
        end
    end
    knownBagLinks = current
    if not bagsSeeded then bagsSeeded = true; return end
    if bestNew then self:ShowUpgradePopup(bestNew.bag, bestNew.slot, bestNew.cmp) end
end

-- Bag Arrows (#94 Bank support + #95 Distinct Off-Spec Arrow!)
local function EnsureBagArrow(button)
    if button.vrkUpgradeArrow then return button.vrkUpgradeArrow end
    local arrow = button:CreateTexture(nil, "OVERLAY", nil, 7)
    arrow:SetSize(16, 16); arrow:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    arrow:SetTexture("Interface\\Buttons\\UI-MicroStream-Green"); arrow:SetTexCoord(0, 1, 1, 0); arrow:Hide()
    button.vrkUpgradeArrow = arrow
    return arrow
end

local function UpdateSingleBagButton(button, bag, slot)
    if not button then return end
    local arrow = EnsureBagArrow(button)
    if VRKMageDB and VRKMageDB.gearTooltips == false then arrow:Hide(); return end
    local link = C_Container and C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
    if not link then arrow:Hide(); return end
    local activeSpec = NS.GetActiveSpec()
    local cmp = Gear:Compare(link, activeSpec)
    if cmp and cmp.verdict == "UPGRADE" then
        arrow:SetVertexColor(cmp.reqLevelTooHigh and 1.0 or 0.20, cmp.reqLevelTooHigh and 0.85 or 1.00, cmp.reqLevelTooHigh and 0.25 or 0.40, 1.0)
        arrow:Show()
    elseif (not VRKMageDB or VRKMageDB.gearOffSpec ~= false) and cmp and cmp.verdict ~= "EQUIPPED" and cmp.verdict ~= "UNUSABLE" then
        -- #95 Distinct cyan/purple arrow if it's an off-spec upgrade!
        local foundOff = false
        for i = 1, #ALL_SPECS do
            if ALL_SPECS[i] ~= activeSpec then
                local oc = Gear:Compare(link, ALL_SPECS[i])
                if oc and oc.verdict == "UPGRADE" and oc.pct >= 5.0 then
                    arrow:SetVertexColor(0.60, 0.45, 1.0, 0.92); arrow:Show(); foundOff = true; break
                end
            end
        end
        if not foundOff then arrow:Hide() end
    else
        arrow:Hide()
    end
end

function Gear:UpdateBagArrows()
    if not companionCache.valid then self:RefreshCompanionCache() end
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() and ContainerFrameCombinedBags.EnumerateValidItems then
        for _, itemButton in ContainerFrameCombinedBags:EnumerateValidItems() do
            local bag = itemButton.GetBagID and itemButton:GetBagID()
            local slot = itemButton.GetID and itemButton:GetID()
            if bag and slot then UpdateSingleBagButton(itemButton, bag, slot) end
        end
    end
    for i = 1, 6 do
        local cf = _G["ContainerFrame" .. i]
        if cf and cf:IsShown() then
            if cf.EnumerateValidItems then
                for _, itemButton in cf:EnumerateValidItems() do
                    local bag = itemButton.GetBagID and itemButton:GetBagID()
                    local slot = itemButton.GetID and itemButton:GetID()
                    if bag and slot then UpdateSingleBagButton(itemButton, bag, slot) end
                end
            else
                local bag = cf:GetID()
                for j = 1, (cf.size or 0) do
                    local btn = _G["ContainerFrame" .. i .. "Item" .. j]
                    if btn then UpdateSingleBagButton(btn, bag, btn:GetID()) end
                end
            end
        end
    end
    -- #94 Classic Bank slot arrows
    if BankFrame and BankFrame:IsShown() then
        for i = 1, 28 do
            local btn = _G["BankFrameItem" .. i]
            if btn then UpdateSingleBagButton(btn, -1, i) end
        end
    end
    self:UpdateBagAddonCompat()
end

local function EnsureQuestBadge(btn)
    if btn.vrkQuestBadge then return btn.vrkQuestBadge end
    local badge = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge:SetPoint("TOP", btn, "TOP", 0, 11); badge:SetShadowOffset(1, -1); badge:SetShadowColor(0, 0, 0, 1); badge:Hide()
    btn.vrkQuestBadge = badge
    local glow = btn:CreateTexture(nil, "OVERLAY")
    glow:SetPoint("TOPLEFT", -2, 2); glow:SetPoint("BOTTOMRIGHT", 2, -2)
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); glow:SetBlendMode("ADD"); glow:Hide()
    btn.vrkQuestGlow = glow
    return badge
end

function Gear:UpdateQuestRewards()
    if VRKMageDB and VRKMageDB.gearTooltips == false then return end
    local numChoices = GetNumQuestChoices and NS.Readable(GetNumQuestChoices()) or 0
    if type(numChoices) ~= "number" or numChoices <= 0 then return end
    local bestIdx, bestPct, bestGoldIdx, bestGoldVal, results = nil, -999, nil, 0, {}
    for i = 1, numChoices do
        local ok, link = pcall(GetQuestItemLink, "choice", i)
        link = ok and NS.Readable(link) or nil
        if link then
            local cmp = self:Compare(link); results[i] = cmp
            if cmp and cmp.verdict == "UPGRADE" and cmp.pct > bestPct then bestPct, bestIdx = cmp.pct, i end
            local info = GetItemInfoSafe(link)
            if info and info.sellPrice > bestGoldVal then bestGoldVal, bestGoldIdx = info.sellPrice, i end
        end
    end
    local function Fmt(c) local g, s = math.floor(c/10000), math.floor((c%10000)/100); return g>0 and string.format("%dg%ds",g,s) or string.format("%ds",s) end
    for i = 1, numChoices do
        local btn = (QuestInfoRewardsFrame and QuestInfoRewardsFrame.RewardButtons and QuestInfoRewardsFrame.RewardButtons[i]) or _G["QuestInfoRewardsFrameQuestInfoItem" .. i] or _G["QuestInfoItem" .. i]
        if btn then
            local badge = EnsureQuestBadge(btn)
            if i == bestIdx and results[i] then
                badge:SetText(string.format("|cff22ff66★ BEST +%.0f%%|r", results[i].pct)); badge:Show()
                btn.vrkQuestGlow:SetVertexColor(0.20, 1.00, 0.45, 0.95); btn.vrkQuestGlow:Show()
            elseif not bestIdx and i == bestGoldIdx and bestGoldVal > 0 then
                badge:SetText("|cffffd233★ GOLD (" .. Fmt(bestGoldVal) .. ")|r"); badge:Show()
                btn.vrkQuestGlow:SetVertexColor(1.00, 0.82, 0.20, 0.90); btn.vrkQuestGlow:Show()
            else
                badge:Hide(); btn.vrkQuestGlow:Hide()
            end
        end
    end
end

function Gear:IsActive()
    if self.popup and self.popup:IsShown() then return true end
    for frame, ov in pairs(rollOverlays) do
        if frame:IsShown() and ov.activeUpgrade then return true end
    end
    return false
end

function Gear:ApplySettings()
    if not self.popup or not VRKMageDB then return end
    local cfg = VRKMageDB
    self.popup:SetScale(cfg.scale or 1.0)
    if cfg.gearPos and cfg.gearPos.point then
        self.popup:ClearAllPoints()
        self.popup:SetPoint(cfg.gearPos.point, UIParent, cfg.gearPos.relPoint or cfg.gearPos.point, cfg.gearPos.x or 0, cfg.gearPos.y or 265)
    end
    if not cfg.locked then self:ShowTestPopup(true); popupExpire = GetTime() + 60
    elseif popupItem and popupItem.isTest then self.popup:Hide(); popupExpire = 0 end
end

function Gear:OnUpdate()
    local now = GetTime()
    if self.popup and self.popup:IsShown() then
        if VRKMageDB and VRKMageDB.locked and popupExpire > 0 and now >= popupExpire then
            self.popup:Hide(); popupExpire = 0
        elseif popupItem and not popupItem.isTest and not (InCombatLockdown and InCombatLockdown()) and self.popEquipBtn:GetText() == "Combat" then
            self.popEquipBtn:SetText("Equip"); self.popEquipBtn:Enable()
        end
    end
    local pulse = 0.55 + 0.45 * math.sin(now * 8.0)
    for frame, ov in pairs(rollOverlays) do
        if frame:IsShown() and ov.activeUpgrade and ov.needGlow and ov.needGlow:IsShown() then
            ov.needGlow:SetAlpha(pulse)
        end
    end
end

function Gear:Init()
    if self.initialized then return end
    self.initialized = true
    self:InitPopup(); InitTooltipHook()
    if hooksecurefunc then
        if GroupLootFrame_OpenNewFrame then hooksecurefunc("GroupLootFrame_OpenNewFrame", function() C_Timer.After(0.15, function() Gear:UpdateLootRollFrames(true) end) end) end
        if ContainerFrame_Update then hooksecurefunc("ContainerFrame_Update", function() Gear:UpdateBagArrows() end) end
        if ContainerFrameCombinedBags and ContainerFrameCombinedBags.UpdateItems then hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", function() Gear:UpdateBagArrows() end) end
        if QuestInfo_Display then hooksecurefunc("QuestInfo_Display", function() C_Timer.After(0.1, function() Gear:UpdateQuestRewards() end) end) end
        if MerchantFrame_Update then hooksecurefunc("MerchantFrame_Update", function() Gear:UpdateMerchantUpgrades() end) end
        if PaperDollFrame then PaperDollFrame:HookScript("OnShow", function() Gear:UpdateCharacterSheetScore() end) end
    end
end
