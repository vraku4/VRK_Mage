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

-- #91 Talent Hit helper (WoW Forever: Precision / Arcane Focus / Elemental Precision)
local function GetTalentSpellHitPct(spec)
    local pr = NS.GetTalentRankByName("Precision") or 0
    if pr > 0 then return pr * 2 end
    if spec == "ARCANE" then
        return (NS.GetTalentRankByName("Arcane Focus") or 0) * 2
    else
        return (NS.GetTalentRankByName("Elemental Precision") or 0) * 2
    end
end

local function GetEquippedTotalHitPct(spec)
    local total = 0
    for slot = 1, 18 do
        if slot ~= 4 then
            local ok, link = pcall(GetInventoryItemLink, "player", slot)
            link = ok and NS.Readable(link) or nil
            if link then
                local tt = C_TooltipInfo and C_TooltipInfo.GetHyperlink and select(2, pcall(C_TooltipInfo.GetHyperlink, link))
                if type(tt) == "table" and type(tt.lines) == "table" then
                    for i = 1, #tt.lines do
                        local txt = tt.lines[i] and NS.Readable(tt.lines[i].leftText)
                        if type(txt) == "string" then
                            local low = string.lower(txt)
                            local h = string.match(low, "improves your chance to hit with spells by (%d+)%%")
                                   or string.match(low, "increases your spell hit chance by (%d+)%%")
                            if h then total = total + (tonumber(h) or 0) end
                        end
                    end
                end
            end
        end
    end
    return total + GetTalentSpellHitPct(spec)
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

    -- #90 Fixed Dynamic Hit Cap check (WoW Forever 17% boss cap using real gear + talent hit!)
    local hitWeight = weights.spellHitPct
    local curLvl = NS.Readable(UnitLevel("player")) or 60
    if curLvl >= 60 then
        local totalHit = GetEquippedTotalHitPct(spec)
        if totalHit >= 17 then hitWeight = 0
        elseif totalHit >= 14 then hitWeight = hitWeight * 0.70 end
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
    [7714]  = { src = "SM Cathedral (Whitemane) - Hypnotic Blade", spec = "ALL" },
    [7713]  = { src = "SM Library (Doan) - Illusionary Rod", spec = "ALL" },
    [17710] = { src = "Maraudon (Princess) - Charstone Dirk", spec = "ALL" },
    [10844] = { src = "Sunken Temple (Jammal'an) - Spire of Hakkar", spec = "ALL" },
    -- Pre-BiS Dungeons
    [11832] = { src = "BRD (Emperor) - Burst of Knowledge", spec = "ARCANE" },
    [11822] = { src = "BRD (Fineous) - Omnicast Boots", spec = "ALL" },
    [11782] = { src = "BRD (Bael'Gar) - Boreal Mantle", spec = "FROST" },
    [22240] = { src = "BRD (Ambassador) - Greaves of Withering Despair", spec = "ALL" },
    [18526] = { src = "DM North (Tribute) - Crown of the Ogre King", spec = "ALL" },
    [18385] = { src = "DM West (Tendris) - Robe of Everlasting Night", spec = "ALL" },
    [18372] = { src = "DM West (Illyanna) - Blade of the New Moon", spec = "ALL" },
    [18534] = { src = "DM North (Tribute) - Rod of the Ogre Magi", spec = "ALL" },
    [13964] = { src = "Scholomance (Quest) - Witchblade", spec = "ALL" },
    [14633] = { src = "Scholomance (Gandling) - Necropile Mantle", spec = "ALL" },
    [18689] = { src = "Scholomance (Gandling) - Phantasmal Cloak", spec = "ALL" },
    [13938] = { src = "Scholomance (Rattlegore) - Headmaster's Charge", spec = "ALL" },
    [13396] = { src = "Strat Live (Archivist) - Skul's Ghastly Touch", spec = "ALL" },
    [13386] = { src = "Strat UD (Baron) - Archivist Cape", spec = "ALL" },
    [18740] = { src = "Strat UD (Baroness) - Thuzadin Sash", spec = "ALL" },
    [13349] = { src = "Strat UD (Baron) - Scepter of the Unholy", spec = "ALL" },
    [12930] = { src = "UBRS (Jed) - Briarwood Reed", spec = "ALL" },
    [13178] = { src = "UBRS (Drakkisath) - Rosewine Circle", spec = "ALL" },
    [12554] = { src = "LBRS (Omokk) - Hands of the Exalted Herald", spec = "ALL" },
    [22267] = { src = "UBRS (Rend) - Spellweaver's Turban", spec = "ALL" },
    [16686] = { src = "UBRS (Beast) - Magister's Crown", spec = "ALL" },
    -- Classic Raids (MC / BWL / ZG / AQ / Naxx)
    [18820] = { src = "MC (Ragnaros/etc.) - Talisman of Ephemeral Power", spec = "ALL" },
    [17103] = { src = "MC (Golemagg) - Azuresong Mageblade", spec = "ALL" },
    [18809] = { src = "MC (Baron Geddon) - Sash of Whispered Secrets", spec = "ALL" },
    [19379] = { src = "BWL (Nefarian) - Neltharion's Tear", spec = "ALL" },
    [19339] = { src = "BWL (Razorgore) - Mind Quickening Gem", spec = "ARCANE" },
    [19347] = { src = "BWL (Chromaggus) - Claw of Chromaggus", spec = "ALL" },
    [19950] = { src = "ZG (Zandalari) - Zandalarian Hero Charm", spec = "ALL" },
    [19682] = { src = "Tailoring (ZG) - Bloodvine Vest", spec = "FIRE" },
    [21179] = { src = "AQ40 (C'Thun) - Band of Dark Dominion", spec = "ALL" },
    [23049] = { src = "Naxx (Sapphiron) - Sapphiron's Left Eye", spec = "ALL" },
    [22589] = { src = "Naxx (Atiesh) - Greatstaff of the Guardian", spec = "ALL" },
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
        tooltip:AddLine("  |cffffd233[Wishlist Item] - Don't vendor or DE!|r")
    end
    if VRKMageDB and VRKMageDB.specSets then
        local itemKey = NS.GetItemKeyNoEnchant(itemLink)
        if itemKey then
            for sName, setTbl in pairs(VRKMageDB.specSets) do
                if type(setTbl) == "table" then
                    for _, savedKey in pairs(setTbl) do
                        local sk = (type(savedKey) == "number") and (tostring(savedKey) .. ":0") or savedKey
                        if sk == itemKey then
                            tooltip:AddLine("  |cff55ccff[Saved Set: " .. tostring(sName) .. "] - Don't vendor!|r")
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
            tooltip:AddLine("  |cffffcc33BoE - Check Auction House before vendoring!|r")
        elseif q >= 3 then
            tooltip:AddLine("  |cffbb88ffBoP Rare/Epic - Consider Disenchanting|r")
        end
    end

    local wishSrc = Gear:GetWishlistSource(itemLink)
    if wishSrc then tooltip:AddLine("  |cffffd233* MAGE WISHLIST:|r " .. wishSrc) end

    -- #102 Leveling vs Raid Lv60 Enchants (WoW Forever updated)
    local is60 = (NS.Readable(UnitLevel("player")) or 1) >= 60
    local ENCH_REC = is60 and {
        INVTYPE_HEAD = "Arcanum of Focus (+8 SP)", INVTYPE_NECK = "Enchant Necklace - Spell Power (+6 SP)",
        INVTYPE_SHOULDER = "Zandalar Signet of Mojo",
        INVTYPE_LEGS = "Arcanum of Focus (+8 SP)", INVTYPE_CHEST = "Mystic Rugged Armor Kit (+6 SP) / +4 Stats",
        INVTYPE_ROBE = "Mystic Rugged Armor Kit (+6 SP) / +4 Stats", INVTYPE_WRIST = "Greater Spellpower (+16 SP) / +7 Int",
        INVTYPE_HAND = (activeSpec == "FIRE" and "+20 Fire Power / Greater Spellpower") or (activeSpec == "FROST" and "+20 Frost Power / Greater Spellpower") or "Arcane Power / Mystic Rugged (+6 SP)",
        INVTYPE_FEET = "Mystic Rugged Armor Kit (+6 SP) / Minor Speed", INVTYPE_CLOAK = "Subtlety (-2% Threat)",
        INVTYPE_WEAPON = "+30 Spell Power / Revelation", INVTYPE_WEAPONMAINHAND = "+30 Spell Power / Revelation", INVTYPE_2HWEAPON = "Spellblasting / +30 Spell Power",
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

local ENCHANTABLE_SLOTS = {
    { id = 1, name = "Head" }, { id = 2, name = "Neck" }, { id = 5, name = "Chest" },
    { id = 7, name = "Legs" }, { id = 8, name = "Boots" }, { id = 9, name = "Bracers" },
    { id = 10, name = "Gloves" }, { id = 15, name = "Cloak" }, { id = 16, name = "Weapon" },
}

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
    NS.Print(string.format("%s%s Gear Audit:|r Score: |cff33ff99%.1f|r | Hit: |cff69ccf0+%d%% gear + %d%% talent = %d%%|r (Need +%d%% Boss 17%% cap)",
        sm.hex, sm.name, totalScore, totalHitPct, talentHit, effHit, math.max(0, 17 - effHit)))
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
        NS.Print(string.format("  %d. %s |cff33ff99+%.1f%%|r (%s - %s)", i, e.link or "?", e.pct or 0, e.spec or "ARCANE", e.zone or ""))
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

-- #101 Extended Consumables Audit (WoW Forever 3-Spec Updated)
function Gear:PrintConsumablesAudit()
    local spec = NS.GetActiveSpec()
    local sm = NS.GetSpecMeta(spec)
    local checks = {
        { label = "Mana Potions",      ids = NS.MANA_POTION_IDS },
        { label = "Dark/Demonic Rune", ids = { 20520, 12662 } },
        { label = "Destruction Pot",   ids = { 22839 } },
        { label = "Spec Elixir",       ids = (spec == "FIRE" and { 21546, 6373, 13454 }) or (spec == "FROST" and { 17708, 13454 }) or { 13454, 9155, 13447 } },
        { label = "Flask",             ids = { 13512, 13511 } },
        { label = "Wizard Oil (Sup/B)",ids = { 22522, 20749, 20750 } },
        { label = "Brilliant Mana Oil",ids = { 20748 } },
        { label = "SP/MP5 Food",       ids = { 20452, 13931 } },
        { label = "LIP / FAP",         ids = { 3387, 5634 } },
        { label = "Prot Pot (Fire/Fr)",ids = { 13457, 13456 } },
        { label = "Mana Gem",          ids = { 22044, 8008, 8007, 5513, 5514 } },
        { label = "Conjured Water",    ids = NS.CONJURED_WATER_IDS },
        { label = "Arcane Powder",     ids = { 17020 } },
        { label = "Rune of Portals",   ids = { 17032 } },
        { label = "Rune of Teleport",  ids = { 17031 } },
        { label = "Light Feathers",    ids = { 17056 } },
    }
    NS.Print(string.format("%s=== Pre-Dungeon / Raid Consumables Audit (%s - WoW Forever) ===|r", sm.hex, sm.name))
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
        -- #94 / #464 Classic + Modern AH browse row upgrade arrows (color-coded by budget!)
        local maxBudget = self:GetAHMaxPriceCopper()
        local num = GetNumAuctionItems and NS.Readable(GetNumAuctionItems("list")) or 0
        if type(num) == "number" and num > 0 and GetAuctionItemLink then
            for i = 1, math.min(50, num) do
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
                    if cmp and cmp.verdict == "UPGRADE" then
                        local buyout = 0
                        if GetAuctionItemInfo then
                            local okI, _, _, _, _, _, _, _, _, _, bOut = pcall(GetAuctionItemInfo, "list", i)
                            buyout = okI and (NS.Readable(bOut) or 0) or 0
                        end
                        local inBudget = (buyout > 0 and buyout <= maxBudget) and not cmp.reqLevelTooHigh
                        if inBudget then btn.vrkAHArrow:SetVertexColor(0.20, 1.00, 0.40, 1.0)
                        else btn.vrkAHArrow:SetVertexColor(1.00, 0.82, 0.20, 0.95) end
                        btn.vrkAHArrow:Show()
                    else
                        btn.vrkAHArrow:Hide()
                    end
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
                    local minPrice = data and NS.Readable(data.minPrice) or 0
                    local link = itemID and self:BuildItemLinkFromKey(data.itemKey) or nil
                    local cmp = link and self:Compare(link) or nil
                    if cmp and cmp.verdict == "UPGRADE" then
                        local inBudget = (minPrice > 0 and minPrice <= maxBudget) and not cmp.reqLevelTooHigh
                        if inBudget then row.vrkAHArrow:SetVertexColor(0.20, 1.00, 0.40, 1.0)
                        else row.vrkAHArrow:SetVertexColor(1.00, 0.82, 0.20, 0.95) end
                        row.vrkAHArrow:Show()
                    else
                        row.vrkAHArrow:Hide()
                    end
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
    -- #459 Hit Cap Visualizer Bar on Character Sheet (WoW Forever 17% cap + #31 Overcap + #39 Scan Weakest)
    if not self.hitCapBar then
        local hb = CreateFrame("StatusBar", "VRKMageHitCapBar", PaperDollFrame, "BackdropTemplate")
        hb:SetSize(130, 10)
        hb:SetPoint("TOP", self.charScoreLabel, "BOTTOM", 0, -2)
        hb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        hb:SetMinMaxValues(0, 17)
        hb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        hb:SetBackdropColor(0.05, 0.05, 0.12, 0.85)
        local hTxt = hb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hTxt:SetPoint("CENTER"); hTxt:SetFont("Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
        hb.txt = hTxt
        self.hitCapBar = hb

        local wb = CreateFrame("Button", "VRKMageScanWeakestBtn", PaperDollFrame, "UIPanelButtonTemplate")
        wb:SetSize(82, 16); wb:SetPoint("LEFT", hb, "RIGHT", 4, 0); wb:SetText("Weakest")
        wb:SetScript("OnClick", function()
            local def, sc = Gear:GetWeakestSlot()
            if def then
                NS.Print(string.format("|cff69ccf0[Gear]|r Weakest slot: |cffffd233%s|r (score %.1f)", def.label, sc or 0))
                if ahOpen then Gear:TriggerAHBrowse("SLOT:" .. def.slot) end
            end
        end)
        self.pdWeakestBtn = wb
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
    self.hitCapBar:SetValue(math.min(17, effHit))
    if effHit > 17 then
        self.hitCapBar:SetStatusBarColor(1.00, 0.55, 0.15, 0.95)
        self.hitCapBar.txt:SetText(string.format("Hit %d/17%% (OVER!)", effHit))
    elseif effHit == 17 then
        self.hitCapBar:SetStatusBarColor(0.20, 0.95, 0.45, 0.95)
        self.hitCapBar.txt:SetText(string.format("Hit %d/17%% (CAP)", effHit))
    elseif effHit >= 11 then
        self.hitCapBar:SetStatusBarColor(1.00, 0.80, 0.25, 0.95)
        self.hitCapBar.txt:SetText(string.format("Hit %d/17%%", effHit))
    else
        self.hitCapBar:SetStatusBarColor(0.95, 0.35, 0.30, 0.95)
        self.hitCapBar.txt:SetText(string.format("Hit %d/17%%", effHit))
    end
    self.hitCapBar:Show()
    if self.pdWeakestBtn then self.pdWeakestBtn:Show() end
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
                    ov.banner.text:SetText("|cffff4444DUPLICATE UNIQUE! ALREADY OWNED - PASS!|r")
                    ov.banner:SetBackdropBorderColor(1.0, 0.25, 0.25, 1.0); ov.banner:SetBackdropColor(0.20, 0.04, 0.04, 0.95)
                    ov.banner:Show(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
                elseif cmp then
                    local specNameUpper = NS.GetSpecMeta().name:upper()
                    local wishSrc = self:GetWishlistSource(link)
                    if wishSrc then
                        ov.banner.text:SetText("|cffffd233* MAGE WISHLIST DROP - ROLL NEED! *|r")
                        ov.banner:SetBackdropBorderColor(1.00, 0.82, 0.18, 1.0); ov.banner:SetBackdropColor(0.20, 0.14, 0.02, 0.96)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Show() end
                        if playSoundOnNew and not ov.activeUpgrade then NS.PlaySoundKey("ready") end
                        ov.activeUpgrade = true
                    elseif cmp.verdict == "UPGRADE" then
                        local lvlStr = cmp.reqLevelTooHigh and (" (Lv" .. cmp.cand.info.reqLevel .. ")") or ""
                        ov.banner.text:SetText(string.format("|cff22ff66* %s UPGRADE +%.0f%% - ROLL NEED! *|r%s", specNameUpper, cmp.pct, lvlStr))
                        ov.banner:SetBackdropBorderColor(0.15, 1.00, 0.45, 1.0); ov.banner:SetBackdropColor(0.03, 0.16, 0.08, 0.95)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Show() end
                        if playSoundOnNew and not ov.activeUpgrade then NS.PlaySoundKey("ready") end
                        ov.activeUpgrade = true
                    elseif cmp.verdict == "SPECIAL" then
                        ov.banner.text:SetText("|cffffcc33* CASTER PROC TRINKET - CHECK / NEED!|r")
                        ov.banner:SetBackdropBorderColor(1.0, 0.82, 0.25, 1.0); ov.banner:SetBackdropColor(0.16, 0.12, 0.03, 0.92)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Show() end; ov.activeUpgrade = true
                    elseif cmp.verdict == "SIDEGRADE" then
                        ov.banner.text:SetText(string.format("|cffffdd55SIDEGRADE (%+.0f%%) - Check Stats|r", cmp.pct))
                        ov.banner:SetBackdropBorderColor(0.95, 0.80, 0.25, 0.85); ov.banner:SetBackdropColor(0.10, 0.09, 0.04, 0.90)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
                    elseif cmp.verdict == "UNUSABLE" then
                        ov.banner.text:SetText("|cffbb5555" .. (cmp.reason or "NOT MAGE") .. " - PASS / GREED|r")
                        ov.banner:SetBackdropBorderColor(0.55, 0.22, 0.22, 0.80); ov.banner:SetBackdropColor(0.10, 0.04, 0.04, 0.88)
                        ov.banner:Show(); if ov.needGlow then ov.needGlow:Hide() end; ov.activeUpgrade = false
                    else
                        ov.banner.text:SetText(string.format("|cff9999aaDOWNGRADE (%.0f%%) - GREED|r", cmp.pct))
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
        NS.Print("Cannot equip during combat - try again right after combat!")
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
    header:SetPoint("TOPLEFT", iconBtn, "TOPRIGHT", 8, 2); header:SetText("|cff22ff66* UPGRADE!|r"); self.popHeader = header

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
    self.popHeader:SetText(string.format("|cff22ff66* %s UPGRADE +%.1f%%!|r", specMeta.name:upper(), cmp.pct))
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
    self.popHeader:SetText(string.format("|cff22ff66* %s UPGRADE +18.5%%! (TEST)|r", specMeta.name:upper()))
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
                badge:SetText(string.format("|cff22ff66* BEST +%.0f%%|r", results[i].pct)); badge:Show()
                btn.vrkQuestGlow:SetVertexColor(0.20, 1.00, 0.45, 0.95); btn.vrkQuestGlow:Show()
            elseif not bestIdx and i == bestGoldIdx and bestGoldVal > 0 then
                badge:SetText("|cffffd233* GOLD (" .. Fmt(bestGoldVal) .. ")|r"); badge:Show()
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

-- ============================================================================
-- AH UPGRADE ADVISOR & SLOT SCANNER (Configurable Budget, Default 50s)
-- ============================================================================
local ahResults = {}        -- last filtered recommendations
local ahFilterMode = "ALL"  -- "ALL", "SLOT:<id>", "POTS", "ENCHANTS", "PORTS"
local ahPendingRescan = false
local ahRetryCount = 0
local ahPagesPulled = 0
local ahMaxAutoPages = 6
local ahOpen = false

local AH_SLOT_DEFS = {
    { slot = 1,  label = "Head",     loc = { INVTYPE_HEAD = true },           invType = 1  },
    { slot = 2,  label = "Neck",     loc = { INVTYPE_NECK = true },           invType = 2  },
    { slot = 3,  label = "Shoulder", loc = { INVTYPE_SHOULDER = true },       invType = 3  },
    { slot = 15, label = "Cloak",    loc = { INVTYPE_CLOAK = true },          invType = 16 },
    { slot = 5,  label = "Chest",    loc = { INVTYPE_CHEST = true, INVTYPE_ROBE = true }, invType = 5 },
    { slot = 9,  label = "Wrist",    loc = { INVTYPE_WRIST = true },          invType = 9  },
    { slot = 10, label = "Hands",    loc = { INVTYPE_HAND = true },           invType = 10 },
    { slot = 6,  label = "Waist",    loc = { INVTYPE_WAIST = true },          invType = 6  },
    { slot = 7,  label = "Legs",     loc = { INVTYPE_LEGS = true },           invType = 7  },
    { slot = 8,  label = "Feet",     loc = { INVTYPE_FEET = true },           invType = 8  },
    { slot = 11, label = "Ring 1",   loc = { INVTYPE_FINGER = true },         invType = 11 },
    { slot = 12, label = "Ring 2",   loc = { INVTYPE_FINGER = true },         invType = 11 },
    { slot = 13, label = "Trinket1", loc = { INVTYPE_TRINKET = true },        invType = 12 },
    { slot = 14, label = "Trinket2", loc = { INVTYPE_TRINKET = true },        invType = 12 },
    { slot = 16, label = "MH / 2H",  loc = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_2HWEAPON = true }, isWeapon = true },
    { slot = 17, label = "Off-Hand", loc = { INVTYPE_HOLDABLE = true },       invType = 23 },
    { slot = 18, label = "Wand",     loc = { INVTYPE_RANGEDRIGHT = true },    invType = 26, isWand = true },
}

local AH_SLOT_BY_ID = {}
for i = 1, #AH_SLOT_DEFS do AH_SLOT_BY_ID[AH_SLOT_DEFS[i].slot] = AH_SLOT_DEFS[i] end

local AH_SLOT_SHORT = {
    INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shld",
    INVTYPE_CLOAK = "Back", INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Robe",
    INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hand", INVTYPE_WAIST = "Waist",
    INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_FINGER = "Ring",
    INVTYPE_TRINKET = "Trink", INVTYPE_WEAPON = "MH", INVTYPE_WEAPONMAINHAND = "MH",
    INVTYPE_2HWEAPON = "2H", INVTYPE_HOLDABLE = "OH", INVTYPE_RANGEDRIGHT = "Wand",
}

local MAGE_PORT_REAGENT_IDS = {
    [17031] = "Rune of Teleportation",
    [17032] = "Rune of Portals",
    [17020] = "Arcane Powder",
    [17056] = "Light Feather",
}

local SPEC_AH_GUIDE = {
    ARCANE = {
        statsTip = "Arcane: SP/Arc > Int > Haste > Hit(17%) > Crit > MP5",
        pots = {
            [13454] = "BEST",  -- Greater Arcane Elixir
            [9155]  = "ELIX",  -- Arcane Elixir
            [13512] = "FLASK", -- Flask of Supreme Power
            [13511] = "FLASK", -- Flask of Distilled Wisdom
            [13444] = "MANA",  -- Major Mana Potion
            [13443] = "MANA",  -- Superior Mana Potion
            [6149]  = "MANA",  -- Greater Mana Potion
            [3827]  = "MANA",  -- Mana Potion
            [3385]  = "MANA",  -- Lesser Mana Potion
            [2455]  = "MANA",  -- Minor Mana Potion
            [20007] = "MP5",   -- Mageblood Potion
            [13447] = "INT",   -- Elixir of the Sages
            [13931] = "FOOD",  -- Nightfin Soup
            [20520] = "RUNE",  -- Dark Rune
            [12662] = "RUNE",  -- Demonic Rune
        },
        enchants = {
            [20749] = "OIL*",  -- Brilliant Wizard Oil
            [20748] = "OIL*",  -- Brilliant Mana Oil
            [20750] = "OIL",   -- Wizard Oil
            [20746] = "OIL",   -- Lesser Wizard Oil
            [20747] = "OIL",   -- Lesser Mana Oil
            [20745] = "OIL",   -- Minor Mana Oil
            [20744] = "OIL",   -- Minor Wizard Oil
        },
        enchKeywords = { "spell power", "spellpower", "spellblasting", "revelation", "arcane power", "intellect", "mana", "mp5", "arcanum of focus", "mystic rugged", "wizard oil", "mana oil" },
        enchSummary = "Head/Legs: Arcanum of Focus (+8 SP) | Neck: +6 SP | Cloak: Subtlety | Wrist: Greater Spellpower (+16 SP) | Chest/Feet: Mystic Rugged Armor Kit (+6 SP) | Gloves: Arcane Power | 1H: +30 SP/Revelation | 2H: Spellblasting",
        potSummary  = "Flask of Supreme Power, Greater Arcane Elixir, Major Mana Potions, Dark/Demonic Runes, Brilliant Wizard/Mana Oil, Smoked Desert Sage",
    },
    FIRE = {
        statsTip = "Fire: SP/Fire > Crit > Hit(17%) > Haste > Int",
        pots = {
            [21546] = "BEST",  -- Elixir of Greater Firepower
            [6373]  = "FIRE",  -- Elixir of Firepower
            [13454] = "BEST",  -- Greater Arcane Elixir
            [9155]  = "ELIX",  -- Arcane Elixir
            [13512] = "FLASK", -- Flask of Supreme Power
            [13457] = "PROT",  -- Greater Fire Protection Potion
            [13444] = "MANA",  -- Major Mana Potion
            [13443] = "MANA",  -- Superior Mana Potion
            [6149]  = "MANA",  -- Greater Mana Potion
            [3827]  = "MANA",  -- Mana Potion
            [3385]  = "MANA",  -- Lesser Mana Potion
            [2455]  = "MANA",  -- Minor Mana Potion
            [13931] = "FOOD",  -- Nightfin Soup
            [20520] = "RUNE",  -- Dark Rune
        },
        enchants = {
            [22522] = "OIL*",  -- Superior Wizard Oil
            [20749] = "OIL*",  -- Brilliant Wizard Oil
            [20750] = "OIL",   -- Wizard Oil
            [20746] = "OIL",   -- Lesser Wizard Oil
            [20744] = "OIL",   -- Minor Wizard Oil
        },
        enchKeywords = { "fire power", "spell power", "spellpower", "spellblasting", "revelation", "mystic rugged", "crit", "arcanum of focus", "wizard oil" },
        enchSummary = "Head/Legs: Arcanum of Focus (+8 SP) | Neck: +6 SP | Cloak: Subtlety | Wrist: Greater Spellpower (+16 SP) | Chest/Feet: Mystic Rugged (+6 SP) | Gloves: Fire Power | 1H: +30 SP/Revelation | 2H: Spellblasting",
        potSummary  = "Flask of Supreme Power, Elixir of Greater Firepower, Greater Arcane Elixir, Superior/Brilliant Wizard Oil, Greater Fire Prot, Major Mana Potion",
    },
    FROST = {
        statsTip = "Frost: SP/Frost > Hit(17%) > Haste > Crit > Int",
        pots = {
            [17708] = "BEST",  -- Elixir of Frost Power
            [13454] = "BEST",  -- Greater Arcane Elixir
            [9155]  = "ELIX",  -- Arcane Elixir
            [13512] = "FLASK", -- Flask of Supreme Power
            [13456] = "PROT",  -- Greater Frost Protection Potion
            [13444] = "MANA",  -- Major Mana Potion
            [13443] = "MANA",  -- Superior Mana Potion
            [6149]  = "MANA",  -- Greater Mana Potion
            [3827]  = "MANA",  -- Mana Potion
            [3385]  = "MANA",  -- Lesser Mana Potion
            [2455]  = "MANA",  -- Minor Mana Potion
            [13931] = "FOOD",  -- Nightfin Soup
            [20520] = "RUNE",  -- Dark Rune
        },
        enchants = {
            [22522] = "OIL*",  -- Superior Wizard Oil
            [20749] = "OIL*",  -- Brilliant Wizard Oil
            [20748] = "OIL*",  -- Brilliant Mana Oil
            [20750] = "OIL",   -- Wizard Oil
            [20746] = "OIL",   -- Lesser Wizard Oil
            [20747] = "OIL",   -- Lesser Mana Oil
        },
        enchKeywords = { "frost power", "spell power", "spellpower", "spellblasting", "revelation", "mystic rugged", "intellect", "arcanum of focus", "wizard oil", "mana oil" },
        enchSummary = "Head/Legs: Arcanum of Focus (+8 SP) | Neck: +6 SP | Cloak: Subtlety | Wrist: Greater Spellpower/+7 Int | Chest/Feet: Mystic Rugged/Minor Speed | Gloves: Frost Power | 1H: +30 SP/Revelation | 2H: Spellblasting",
        potSummary  = "Flask of Supreme Power, Elixir of Frost Power, Greater Arcane Elixir, Superior/Brilliant Wizard Oil, Greater Frost Prot, Major Mana Potion, Nightfin Soup",
    },
}

local function GetActiveAHGuide()
    local spec = NS.GetActiveSpec and NS.GetActiveSpec() or "ARCANE"
    return SPEC_AH_GUIDE[spec] or SPEC_AH_GUIDE.ARCANE, spec
end

function Gear:GetAHMaxPriceCopper()
    if VRKMageDB and type(VRKMageDB.gearAHMaxPrice) == "number" and VRKMageDB.gearAHMaxPrice > 0 then
        return VRKMageDB.gearAHMaxPrice
    end
    if VRKMageDB and type(VRKMageDB.gearAHMaxSilver) == "number" and VRKMageDB.gearAHMaxSilver > 0 then
        return VRKMageDB.gearAHMaxSilver * 100
    end
    return 5000 -- 50s default
end

function Gear:FormatPrice(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then return "0c" end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "|cffffd233g|r" end
    if s > 0 then parts[#parts + 1] = s .. "|cffccccccs|r" end
    if c > 0 and g == 0 then parts[#parts + 1] = c .. "|cffcc7744c|r" end
    return table.concat(parts, " ")
end

function Gear:ParsePriceCopper(text)
    if type(text) ~= "string" then return nil end
    local s = string.lower((string.gsub(text, "%s+", "")))
    if s == "" then return nil end
    -- Bare number -> treat as silver for quick typing (e.g. "50" = 50s)
    local bare = tonumber(s)
    if bare and bare > 0 then
        return math.floor(bare * 100)
    end
    local g = tonumber(string.match(s, "(%d+%.?%d*)g")) or 0
    local sv = tonumber(string.match(s, "(%d+%.?%d*)s")) or 0
    local c = tonumber(string.match(s, "(%d+)c")) or 0
    local total = math.floor(g * 10000 + sv * 100 + c)
    if total > 0 then return total end
    return nil
end

function Gear:SetAHMaxPriceCopper(copper, silent)
    copper = math.max(100, math.floor(tonumber(copper) or 5000))
    if VRKMageDB then
        VRKMageDB.gearAHMaxPrice = copper
        VRKMageDB.gearAHMaxSilver = math.max(10, math.floor(copper / 100 + 0.5))
    end
    if self.ahBudgetBox and not self.ahBudgetBox:HasFocus() then
        self.ahBudgetBox:SetText(self:FormatPricePlain(copper))
    end
    if not silent then
        NS.Print("AH Upgrade max budget set to: |cffffd233" .. self:FormatPrice(copper) .. "|r")
    end
    self:RefreshAHUI()
    if ahOpen then self:ScanAuctionHouse(false) end
end

function Gear:FormatPricePlain(copper)
    copper = math.floor(tonumber(copper) or 0)
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 and s > 0 then return string.format("%dg%ds", g, s)
    elseif g > 0 then return string.format("%dg", g)
    elseif c > 0 then return string.format("%ds%dc", s, c)
    else return string.format("%ds", s) end
end

function Gear:SetAHMaxPriceFromText(text)
    local copper = self:ParsePriceCopper(text)
    if not copper then
        NS.Print("|cffff5555Invalid price!|r Examples: 50s, 1g, 1g50s, 75 (silver)")
        return false
    end
    self:SetAHMaxPriceCopper(copper, false)
    return true
end

function Gear:BuildItemLinkFromKey(itemKey)
    if not itemKey then return nil end
    local itemID = NS.Readable(itemKey.itemID)
    if type(itemID) ~= "number" or itemID <= 0 then return nil end
    local suffix = NS.Readable(itemKey.itemSuffix) or 0
    local iLvl = NS.Readable(itemKey.itemLevel) or 0
    if type(suffix) == "number" and suffix ~= 0 then
        return string.format("item:%d::::::%d::%d", itemID, suffix, iLvl)
    end
    return "item:" .. itemID
end

local usableCache = {}
local usableCacheLvl = -1

local function IsColorRed(col)
    if type(col) ~= "table" then return false end
    local r = NS.Readable(col.r)
    local g = NS.Readable(col.g)
    local b = NS.Readable(col.b)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return false end
    return r >= 0.80 and g <= 0.32 and b <= 0.32
end

-- True "Usable Only" check (matches Blizzard's red tooltip requirements:
-- Level, Profession/Skill e.g. Blacksmithing, Class, Race, Rep, Armor/Weapon type!)
local function IsItemTrulyUsableByPlayer(link, itemID, pLvl)
    if not link then return true end
    if usableCacheLvl ~= pLvl then
        usableCache = {}
        usableCacheLvl = pLvl
    end
    if itemID and usableCache[itemID] ~= nil then
        return usableCache[itemID]
    end
    local usable = true
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for i = 1, math.min(24, #data.lines) do
                local ln = data.lines[i]
                if ln then
                    local lt = NS.Readable(ln.leftText)
                    local rt = NS.Readable(ln.rightText)
                    -- Any red armor/weapon proficiency on right side (e.g. Plate, Mail, Leather, Axe)
                    if type(rt) == "string" and rt ~= "" and IsColorRed(ln.rightColor) then
                        usable = false
                        break
                    end
                    -- Any red requirement line (Requires Level X, Requires Blacksmithing (215), Classes:, Races:, etc.)
                    if type(lt) == "string" and lt ~= "" and IsColorRed(ln.leftColor) then
                        local lowL = string.lower(lt)
                        if string.find(lowL, "requires ", 1, true)
                            or string.find(lowL, "classes:", 1, true)
                            or string.find(lowL, "races:", 1, true)
                            or string.find(lowL, "only", 1, true)
                            or string.find(lowL, "must have", 1, true)
                            or string.find(lowL, "reputation", 1, true)
                            or string.find(lowL, "rank ", 1, true) then
                            usable = false
                            break
                        end
                    end
                end
            end
        end
    end
    if itemID then usableCache[itemID] = usable end
    return usable
end

local function MatchesCategory(itemID, classID, subClassID, name, mode)
    local low = type(name) == "string" and string.lower(name) or ""
    -- Exclude non-usable writs, recipes & formulas that share potion/enchant keywords
    if string.find(low, "craftsman's writ", 1, true)
        or string.find(low, "recipe:", 1, true)
        or string.find(low, "formula:", 1, true)
        or string.find(low, "pattern:", 1, true)
        or string.find(low, "plans:", 1, true)
        or string.find(low, "schematic:", 1, true) then
        return false
    end
    local guide = GetActiveAHGuide()
    if mode == "PORTS" then
        if MAGE_PORT_REAGENT_IDS[itemID] then return true, "PORT*", 100 end
        if string.find(low, "rune of teleportation", 1, true)
            or string.find(low, "rune of portals", 1, true)
            or string.find(low, "arcane powder", 1, true)
            or string.find(low, "light feather", 1, true) then
            return true, "PORT", 80
        end
        return false
    elseif mode == "POTS" then
        if classID ~= nil and classID ~= 0 then return false end
        local specTag = guide.pots and guide.pots[itemID]
        if specTag then
            local prio = (specTag == "BEST" and 100) or (specTag == "FLASK" and 95) or (specTag == "FIRE" and 92) or (specTag == "MANA" and 85) or 75
            return true, specTag .. "*", prio
        end
        -- classID 0 = Consumable (Potion=1, Elixir=2, Flask=3, Food&Drink=5)
        if classID == 0 and (subClassID == 1 or subClassID == 2 or subClassID == 3 or subClassID == 5) then
            local tag = (subClassID == 1 and "POT") or (subClassID == 2 and "ELIX") or (subClassID == 3 and "FLASK") or "FOOD"
            return true, tag, 30
        end
        if string.find(low, "mana potion", 1, true)
            or string.find(low, "arcane elixir", 1, true)
            or string.find(low, "firepower", 1, true)
            or string.find(low, "frost power", 1, true)
            or string.find(low, "mageblood", 1, true)
            or string.find(low, "elixir", 1, true)
            or string.find(low, "healing potion", 1, true) then
            return true, "POT", 40
        end
        return false
    elseif mode == "ENCHANTS" then
        if classID ~= nil and classID ~= 0 and classID ~= 8 then return false end
        -- Exclude drinking potions/elixirs/flasks/mana wells from Enchants tab
        if string.find(low, "potion", 1, true)
            or string.find(low, "elixir", 1, true)
            or string.find(low, "flask", 1, true)
            or string.find(low, "mana well", 1, true) then
            return false
        end
        local specTag = guide.enchants and guide.enchants[itemID]
        if specTag then return true, specTag, 100 end
        local isEnhType = (classID == 8) or (classID == 0 and subClassID == 6)
            or string.find(low, "enchant", 1, true)
            or string.find(low, "wizard oil", 1, true)
            or string.find(low, "mana oil", 1, true)
            or string.find(low, "armor kit", 1, true)
            or string.find(low, "arcanum of", 1, true)
            or string.find(low, "spurs", 1, true)
        if not isEnhType then return false end
        if guide.enchKeywords then
            for i = 1, #guide.enchKeywords do
                if string.find(low, guide.enchKeywords[i], 1, true) then
                    return true, "ENCH*", 90
                end
            end
        end
        if classID == 8 or (classID == 0 and subClassID == 6) then return true, "ENCH", 40 end
        if string.find(low, "enchant ", 1, true)
            or string.find(low, "scroll of enchant", 1, true)
            or string.find(low, "wizard oil", 1, true)
            or string.find(low, "mana oil", 1, true)
            or string.find(low, "arcanum of", 1, true) then
            return true, "ENCH", 50
        end
        return false
    end
    return false
end

local function GetSlotClassFilters(slotDef)
    if not (Enum and Enum.ItemClass) then return nil end
    if not slotDef then return nil end
    if slotDef.isWand then
        return { { classID = Enum.ItemClass.Weapon, subClassID = 19 } }
    elseif slotDef.isWeapon then
        return {
            { classID = Enum.ItemClass.Weapon, subClassID = 10 }, -- Staff
            { classID = Enum.ItemClass.Weapon, subClassID = 15 }, -- Dagger
            { classID = Enum.ItemClass.Weapon, subClassID = 7 },  -- 1H Sword
        }
    elseif slotDef.slot == 2 or slotDef.slot == 11 or slotDef.slot == 12 or slotDef.slot == 13 or slotDef.slot == 14 or slotDef.slot == 17 then
        return { { classID = Enum.ItemClass.Armor, subClassID = 0 } } -- Misc (Neck/Ring/Trinket/OH)
    else
        return { { classID = Enum.ItemClass.Armor, subClassID = 1 } } -- Cloth
    end
end

function Gear:TriggerAHBrowse(mode)
    ahFilterMode = mode or "ALL"
    ahRetryCount = 0
    ahPagesPulled = 0
    self._wishAlertedThisScan = false
    self._triedUnfilteredBrowse = false
    self._lastBrowseUsedClassFilter = false
    self:UpdateAHFilterHighlight()
    if not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then
        self:ScanAuctionHouse(true)
        return
    end
    local searchStr = ""
    local classFilters = nil
    local sorts = {}
    -- IMPORTANT: Do NOT pass UsableOnly or maxLevel to SendBrowseQuery on WoW Forever —
    -- Forever's AH server returns "No items found" when those filters combine with classFilters.
    -- Our client-side ScanAuctionHouse() already enforces level, usability, slot & budget!
    local filters = {}

    if Enum and Enum.AuctionHouseSortOrder then
        sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    end

    if string.sub(ahFilterMode, 1, 5) == "SLOT:" then
        local slotID = tonumber(string.sub(ahFilterMode, 6))
        local slotDef = slotID and AH_SLOT_BY_ID[slotID]
        classFilters = GetSlotClassFilters(slotDef)
        if slotDef then
            NS.Print("|cff69ccf0[AH Advisor]|r Scanning AH for |cffffd233" .. slotDef.label .. "|r upgrades <= " .. self:FormatPrice(self:GetAHMaxPriceCopper()) .. "...")
        end
    elseif ahFilterMode == "POTS" then
        searchStr = ""
        if Enum and Enum.ItemClass then
            classFilters = { { classID = Enum.ItemClass.Consumable } }
        end
        local _, specName = GetActiveAHGuide()
        NS.Print("|cff69ccf0[AH Advisor - " .. specName .. "]|r Scanning AH for |cffffd233Potions / Elixirs / Flasks|r <= " .. self:FormatPrice(self:GetAHMaxPriceCopper()) .. "...")
    elseif ahFilterMode == "ENCHANTS" then
        searchStr = ""
        if Enum and Enum.ItemClass then
            classFilters = { { classID = Enum.ItemClass.Consumable } }
            if Enum.ItemClass.ItemEnhancement then
                classFilters[#classFilters + 1] = { classID = Enum.ItemClass.ItemEnhancement }
            end
        end
        local _, specName = GetActiveAHGuide()
        NS.Print("|cff69ccf0[AH Advisor - " .. specName .. "]|r Scanning AH for |cffffd233Enchants / Oils|r <= " .. self:FormatPrice(self:GetAHMaxPriceCopper()) .. "...")
    elseif ahFilterMode == "PORTS" then
        searchStr = "rune of"
        NS.Print("|cff69ccf0[AH Advisor]|r Scanning AH for |cffffd233Portal & Mage Reagents|r <= " .. self:FormatPrice(self:GetAHMaxPriceCopper()) .. "...")
    else
        -- Include Cloth + Misc Armor (Neck/Ring/Trinket/Off-Hand) + all Mage weapons!
        if Enum and Enum.ItemClass then
            classFilters = {
                { classID = Enum.ItemClass.Armor, subClassID = 1 },
                { classID = Enum.ItemClass.Armor, subClassID = 0 },
                { classID = Enum.ItemClass.Weapon, subClassID = 10 },
                { classID = Enum.ItemClass.Weapon, subClassID = 15 },
                { classID = Enum.ItemClass.Weapon, subClassID = 7 },
                { classID = Enum.ItemClass.Weapon, subClassID = 19 },
            }
        end
        NS.Print("|cff69ccf0[AH Advisor]|r Scanning AH for |cffffd233All Mage Upgrades (Cloth + Jewelry + Weapons)|r <= " .. self:FormatPrice(self:GetAHMaxPriceCopper()) .. "...")
    end
    local query = {
        searchString = searchStr,
        sorts = sorts,
        filters = filters,
    }
    if classFilters and #classFilters > 0 then
        query.itemClassFilters = classFilters
        self._lastBrowseUsedClassFilter = true
    end
    local ok = pcall(C_AuctionHouse.SendBrowseQuery, query)
    if not ok then
        self._lastBrowseUsedClassFilter = false
        self:ScanAuctionHouse(true)
    end
end

function Gear:ScanAuctionHouse(printSummary)
    local maxBudget = self:GetAHMaxPriceCopper()
    local onlyCurLv = (not VRKMageDB) or (VRKMageDB.gearAHOnlyUsableLevel ~= false)
    local pLvl = NS.Readable(UnitLevel and UnitLevel("player")) or 60
    local isCategory = (ahFilterMode == "POTS" or ahFilterMode == "ENCHANTS" or ahFilterMode == "PORTS")
    local targetSlotDef = nil
    if string.sub(ahFilterMode, 1, 5) == "SLOT:" then
        targetSlotDef = AH_SLOT_BY_ID[tonumber(string.sub(ahFilterMode, 6))]
    end

    local found = {}
    local dedup = {}
    local scanned = 0
    local totalSeen = 0
    local uncached = 0

    local function Consider(itemID, link, price, qty, keyName)
        if type(price) ~= "number" or price <= 0 then return end
        totalSeen = totalSeen + 1
        -- ALWAYS record historical lowest + min/max/avg AH price stats!
        if VRKMageDB and itemID then
            VRKMageDB.ahPriceHistory = VRKMageDB.ahPriceHistory or {}
            local prev = VRKMageDB.ahPriceHistory[itemID]
            if not prev or price < prev then VRKMageDB.ahPriceHistory[itemID] = price end
            VRKMageDB.ahPriceStats = VRKMageDB.ahPriceStats or {}
            local ps = VRKMageDB.ahPriceStats[itemID]
            if not ps then
                VRKMageDB.ahPriceStats[itemID] = { min = price, max = price, sum = price, cnt = 1 }
            else
                if price < ps.min then ps.min = price end
                if price > ps.max then ps.max = price end
                ps.sum = ps.sum + price
                ps.cnt = ps.cnt + 1
            end
        end
        if price > maxBudget then return end
        -- #4 Ignore list check
        if VRKMageDB and VRKMageDB.ahIgnoreList and itemID and VRKMageDB.ahIgnoreList[itemID] then return end
        scanned = scanned + 1
        local info = GetItemInfoSafe(link)
        if NS.AHMarketTools and info and info.name then
            NS.AHMarketTools:CheckWatchlist(itemID, info.name, price)
        end
        local minQual = (VRKMageDB and tonumber(VRKMageDB.ahMinQuality)) or 0
        if not info then
            if C_Item and C_Item.RequestLoadItemDataByID and type(itemID) == "number" then
                pcall(C_Item.RequestLoadItemDataByID, itemID)
            end
            -- Fallback info for consumables/reagents only when All Lv is enabled; otherwise wait for full cache so reqLevel is enforced!
            if isCategory and keyName and not onlyCurLv then
                local okM, matchTag, prio = MatchesCategory(itemID, nil, nil, keyName, ahFilterMode)
                if okM then
                    local dk = tostring(itemID)
                    if not dedup[dk] or price < dedup[dk].price then
                        dedup[dk] = {
                            kind = "ITEM", tag = matchTag, prio = prio or 0, link = link, name = keyName,
                            icon = "Interface\\Icons\\INV_Misc_QuestionMark",
                            price = price, qty = qty or 1, pct = 0, diff = 0, itemID = itemID,
                        }
                    end
                end
            else
                uncached = uncached + 1
            end
            return
        end

        if isCategory then
            if onlyCurLv and ((info.reqLevel and info.reqLevel > pLvl) or not IsItemTrulyUsableByPlayer(info.link, itemID, pLvl)) then return end
            local okM, matchTag, prio = MatchesCategory(itemID, info.classID, info.subClassID, info.name, ahFilterMode)
            if okM then
                local dk = tostring(itemID)
                if not dedup[dk] or price < dedup[dk].price then
                    dedup[dk] = {
                        kind = "ITEM", tag = matchTag, prio = prio or 0, link = info.link, name = info.name,
                        icon = info.icon, price = price, qty = qty or 1, pct = 0, diff = 0, itemID = itemID,
                    }
                end
            end
            return
        end

        -- Gear upgrade evaluation (#6 Min Quality filter)
        if minQual > 0 and (info.quality or 1) < minQual then return end
        if targetSlotDef and not targetSlotDef.loc[info.equipLoc] then return end
        if onlyCurLv and ((info.reqLevel and info.reqLevel > pLvl) or not IsItemTrulyUsableByPlayer(info.link, itemID, pLvl)) then return end
        local cmp = self:Compare(info.link)
        if cmp and cmp.verdict == "UPGRADE" then
            local dk = NS.GetItemKeyNoEnchant(info.link) or tostring(itemID)
            if not dedup[dk] or price < dedup[dk].price then
                -- #10 Exact stat delta vs replaced slot
                local eqLink = cmp.replaceSlot and GetEquippedLinkSafe(cmp.replaceSlot) or nil
                local eqScoreRes = eqLink and self:ScoreItem(eqLink) or nil
                local eqSt = eqScoreRes and eqScoreRes.stats or {}
                local cSt = cmp.cand and cmp.cand.stats or {}
                local deltaParts = {}
                local function AddD(lbl, cVal, eVal)
                    local d = (cVal or 0) - (eVal or 0)
                    if d ~= 0 then deltaParts[#deltaParts + 1] = string.format("%s %+d", lbl, d) end
                end
                local spec = NS.GetActiveSpec()
                AddD("SP", cSt.spellPower, eqSt.spellPower)
                if spec == "ARCANE" then AddD("Arc", cSt.arcanePower, eqSt.arcanePower)
                elseif spec == "FIRE" then AddD("Fire", cSt.firePower, eqSt.firePower)
                elseif spec == "FROST" then AddD("Frost", cSt.frostPower, eqSt.frostPower) end
                AddD("Int", cSt.intellect, eqSt.intellect)
                AddD("Hit%", cSt.spellHitPct, eqSt.spellHitPct)
                AddD("Crit%", cSt.spellCritPct, eqSt.spellCritPct)
                AddD("Haste%", cSt.spellHastePct, eqSt.spellHastePct)
                AddD("MP5", cSt.mp5, eqSt.mp5)
                -- #9 Duplicate Unique detection
                local ownedCnt = itemID and NS.GetItemCountSafe(itemID, true) or 0
                local dupUnique = (cSt.isUnique == true and ownedCnt > 0)
                -- #2 Steal flag: >=10% upgrade under 25s
                local isSteal = (cmp.pct >= 10.0 and price <= 2500 and not dupUnique)
                -- #1 Value-for-gold (% per 10s)
                local valPer10s = (price > 0) and (cmp.pct / (price / 1000)) or 0
                -- #7 Enchant cost warning on small upgrade for enchantable slot
                local enchWarn = (cmp.pct < 5.0 and (cmp.replaceSlot == 1 or cmp.replaceSlot == 5 or cmp.replaceSlot == 7 or cmp.replaceSlot == 9 or cmp.replaceSlot == 10 or cmp.replaceSlot == 16))
                -- #7 Wishlist Alert in AH & #3 Vendor Shuffle (cheaper than vendor sellPrice!)
                local isWish = (self:GetWishlistSource(info.link) ~= nil)
                local vendorFlip = (info.sellPrice and info.sellPrice > 0 and price < info.sellPrice)
                local ps = VRKMageDB and VRKMageDB.ahPriceStats and VRKMageDB.ahPriceStats[itemID]
                local histAvg = ps and ps.cnt > 0 and math.floor(ps.sum / ps.cnt) or price
                -- #5 In Bags vs AH check
                local bagBetter = false
                if cmp.replaceSlot then
                    local kind = (cmp.replaceSlot == 17 and "OH") or (cmp.replaceSlot == 16 and "MH") or nil
                    if kind then
                        local bSc = GetBestBagCompanion(kind, spec)
                        if bSc and bSc > (cmp.candScore or 0) then bagBetter = true end
                    end
                end
                dedup[dk] = {
                    kind = "GEAR",
                    tag = AH_SLOT_SHORT[info.equipLoc] or "Gear",
                    link = info.link, name = info.name, icon = info.icon,
                    price = price, qty = qty or 1,
                    pct = cmp.pct, diff = cmp.diff, reqLevel = info.reqLevel,
                    reqTooHigh = cmp.reqLevelTooHigh, itemID = itemID,
                    deltaText = table.concat(deltaParts, ", "),
                    dupUnique = dupUnique,
                    isSteal = isSteal,
                    isWish = isWish,
                    vendorFlip = vendorFlip,
                    bagBetter = bagBetter,
                    valPer10s = valPer10s,
                    enchWarn = enchWarn,
                    histLow = (VRKMageDB and VRKMageDB.ahPriceHistory and VRKMageDB.ahPriceHistory[itemID]) or price,
                    histAvg = histAvg,
                    sellPrice = info.sellPrice or 0,
                }
                if isWish and not self._wishAlertedThisScan then
                    self._wishAlertedThisScan = true
                    NS.Print("|cffff66ff[AH Wishlist!]|r Found " .. info.link .. " for |cffffd233" .. self:FormatPrice(price) .. "|r!")
                    if NS.PlaySoundKey then NS.PlaySoundKey("ready") end
                end
            end
        end
    end

    -- 1. Modern 12.0+ C_AuctionHouse BrowseResults
    if C_AuctionHouse and C_AuctionHouse.GetBrowseResults then
        local okR, results = pcall(C_AuctionHouse.GetBrowseResults)
        if okR and type(results) == "table" then
            for i = 1, #results do
                local r = results[i]
                local key = r and r.itemKey
                local itemID = key and NS.Readable(key.itemID)
                local minPrice = r and NS.Readable(r.minPrice)
                local qty = r and NS.Readable(r.totalQuantity) or 1
                if itemID and type(minPrice) == "number" and minPrice > 0 then
                    local link = self:BuildItemLinkFromKey(key)
                    local keyName = nil
                    if isCategory and C_AuctionHouse.GetItemKeyInfo then
                        local okK, ki = pcall(C_AuctionHouse.GetItemKeyInfo, key)
                        if okK and type(ki) == "table" then keyName = NS.Readable(ki.itemName) end
                    end
                    if link then Consider(itemID, link, minPrice, qty, keyName) end
                end
            end
        end
    end

    -- 2. Classic Auction API fallback (only if modern API returned zero items)
    if totalSeen == 0 and GetNumAuctionItems and GetAuctionItemLink and GetAuctionItemInfo then
        local num = NS.Readable(GetNumAuctionItems("list")) or 0
        if type(num) == "number" and num > 0 then
            for i = 1, num do
                local okL, link = pcall(GetAuctionItemLink, "list", i)
                link = okL and NS.Readable(link) or nil
                if link then
                    local okI, name, _, count, _, _, _, _, _, _, buyout = pcall(GetAuctionItemInfo, "list", i)
                    if okI then
                        buyout = NS.Readable(buyout) or 0
                        count = NS.Readable(count) or 1
                        local itemID = NS.GetItemIDFromLink(link)
                        if itemID and buyout > 0 then
                            local unitPrice = (count > 1) and math.floor(buyout / count) or buyout
                            Consider(itemID, link, isCategory and unitPrice or buyout, count, NS.Readable(name))
                        end
                    end
                end
            end
        end
    end

    local sortByValue = VRKMageDB and VRKMageDB.ahSortMode == "VALUE"
    for _, entry in pairs(dedup) do found[#found + 1] = entry end
    table.sort(found, function(a, b)
        if a.kind == "GEAR" and b.kind == "GEAR" then
            if sortByValue then
                if math.abs((a.valPer10s or 0) - (b.valPer10s or 0)) > 0.05 then return (a.valPer10s or 0) > (b.valPer10s or 0) end
            elseif math.abs(a.pct - b.pct) > 0.1 then
                return a.pct > b.pct
            end
        elseif (a.prio or 0) ~= (b.prio or 0) then
            return (a.prio or 0) > (b.prio or 0)
        end
        return a.price < b.price
    end)

    ahResults = found
    if VRKMageDB then
        VRKMageDB.ahUpgradeCache = {}
        for i = 1, math.min(15, #found) do
            local e = found[i]
            VRKMageDB.ahUpgradeCache[i] = {
                link = e.link, name = e.name, price = e.price, pct = e.pct,
                tag = e.tag, kind = e.kind, itemID = e.itemID, icon = e.icon,
                deltaText = e.deltaText, isSteal = e.isSteal, dupUnique = e.dupUnique,
                valPer10s = e.valPer10s, histLow = e.histLow, enchWarn = e.enchWarn,
            }
        end
        VRKMageDB.ahUpgradeMeta = {
            time = date and date("%H:%M") or "",
            scanned = scanned,
            totalSeen = totalSeen,
            budget = maxBudget,
            mode = ahFilterMode,
            pages = ahPagesPulled + 1,
            uncached = uncached,
        }
    end

    -- Auto-fallback: if a filtered class browse returned 0 items, retry cleanly without classFilters!
    if totalSeen == 0 and ahOpen and self._lastBrowseUsedClassFilter and not self._triedUnfilteredBrowse and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
        self._triedUnfilteredBrowse = true
        self._lastBrowseUsedClassFilter = false
        local sorts = (Enum and Enum.AuctionHouseSortOrder) and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}
        if C_Timer and C_Timer.After then
            C_Timer.After(0.25, function()
                if ahOpen then
                    pcall(C_AuctionHouse.SendBrowseQuery, { searchString = "", sorts = sorts, filters = {} })
                end
            end)
        end
        return
    end

    -- Multi-page auto-fetch on modern C_AuctionHouse (pulls up to ahMaxAutoPages safely!)
    if ahOpen and C_AuctionHouse and C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.RequestMoreBrowseResults and ahPagesPulled < ahMaxAutoPages then
        local okH, hasFull = pcall(C_AuctionHouse.HasFullBrowseResults)
        if okH and NS.Readable(hasFull) == false then
            ahPagesPulled = ahPagesPulled + 1
            if C_Timer and C_Timer.After then
                C_Timer.After(0.35, function()
                    if ahOpen then pcall(C_AuctionHouse.RequestMoreBrowseResults) end
                end)
            end
        end
    end

    -- Multi-pass cache retry (up to 3 passes) so random-suffix greens load properly!
    if uncached > 0 and ahRetryCount < 3 and not ahPendingRescan and C_Timer and C_Timer.After then
        ahPendingRescan = true
        ahRetryCount = ahRetryCount + 1
        C_Timer.After(0.85, function()
            ahPendingRescan = false
            if ahOpen then self:ScanAuctionHouse(false) end
        end)
    end

    self:UpdateAHPanel()
    if printSummary then self:PrintAHUpgrades() end
end

function Gear:PrintAHUpgrades()
    local meta = VRKMageDB and VRKMageDB.ahUpgradeMeta
    local list = (#ahResults > 0) and ahResults or (VRKMageDB and VRKMageDB.ahUpgradeCache) or {}
    local budget = self:GetAHMaxPriceCopper()
    NS.Print(string.format("|cff69ccf0=== VRK AH Upgrades (<= %s) ===|r %s",
        self:FormatPrice(budget),
        meta and ("|cff888899[" .. tostring(meta.mode or "ALL") .. " @ " .. tostring(meta.time or "") .. "]|r") or ""))
    if #list == 0 then
        NS.Print("  No matching items found under budget. Open the AH and click a slot or category, or run |cffffd233/vrkmage ahscan|r.")
        return
    end
    for i = 1, math.min(12, #list) do
        local e = list[i]
        if e.kind == "GEAR" then
            NS.Print(string.format("  %d. %s |cff22ff66+%.1f%%|r [%s] - |cffffd233%s|r", i, e.link or e.name or "?", e.pct or 0, e.tag or "Gear", self:FormatPrice(e.price or 0)))
        else
            NS.Print(string.format("  %d. %s |cff88bbff[%s]|r - |cffffd233%s|r", i, e.link or e.name or "?", e.tag or "Item", self:FormatPrice(e.price or 0)))
        end
    end
end

function Gear:PrintAHSpecGuide()
    local guide, spec = GetActiveAHGuide()
    local sm = NS.GetSpecMeta and NS.GetSpecMeta(spec) or { hex = "|cff69ccf0", name = spec }
    NS.Print(string.format("%s=== VRK %s Mage AH Priority Guide ===|r", sm.hex, sm.name))
    NS.Print("  |cffffd233Stats:|r " .. guide.statsTip)
    NS.Print("  |cff88bbffPots/Elixirs:|r " .. guide.potSummary)
    NS.Print("  |cffcc88ffEnchants/Oils:|r " .. guide.enchSummary)
    NS.Print("  |cff33ff99Ports/Reagents:|r Rune of Teleportation, Rune of Portals, Arcane Powder, Light Feather")
    NS.Print("  |cff888899Current AH Budget:|r " .. self:FormatPrice(self:GetAHMaxPriceCopper()) .. " (change with /vrkmage ahmax 50s)")
end

function Gear:RefreshAHUI()
    local guide, spec = GetActiveAHGuide()
    local sm = NS.GetSpecMeta and NS.GetSpecMeta(spec) or { hex = "|cff69ccf0", name = spec }
    if self.ahTitle then
        self.ahTitle:SetText(string.format("%sVRK %s AH|r |cffffd233(<= %s)|r", sm.hex, sm.name, self:FormatPrice(self:GetAHMaxPriceCopper())))
    end
    if self.ahSpecTip then
        self.ahSpecTip:SetText(guide.statsTip)
    end
    if self.ahBudgetBox and not self.ahBudgetBox:HasFocus() then
        self.ahBudgetBox:SetText(self:FormatPricePlain(self:GetAHMaxPriceCopper()))
    end
    if self.ahLvBtn then
        local onlyCur = (not VRKMageDB) or (VRKMageDB.gearAHOnlyUsableLevel ~= false)
        self.ahLvBtn:SetText(onlyCur and "Usable" or "All Lv")
        if self.ahLvBtn.SetActive then self.ahLvBtn:SetActive(onlyCur) end
    end
    if self.ahToggleBtn then
        self.ahToggleBtn:SetShown(ahOpen and (not VRKMageDB or VRKMageDB.gearAHScanEnabled ~= false))
    end
    if self.ahPanel and VRKMageDB and VRKMageDB.gearAHScanEnabled == false then
        self.ahPanel:Hide()
    end
    if ahOpen and self._lastRefreshSpec ~= spec then
        self._lastRefreshSpec = spec
        self:ScanAuctionHouse(false)
    end
    self._lastRefreshSpec = spec
    self:UpdateExtraWindowArrows("AUCTION_HOUSE_SHOW")
end

function Gear:UpdateAHFilterHighlight()
    if not self.ahSlotButtons then return end
    local ar, ag, ab = 0.25, 1.0, 0.50
    for i = 1, #self.ahSlotButtons do
        local b = self.ahSlotButtons[i]
        local active = (ahFilterMode == ("SLOT:" .. b.slotID))
        if b.SetBackdropColor and b.SetBackdropBorderColor then
            if active then
                b:SetBackdropColor(0.09, 0.24, 0.17, 0.99)
                b:SetBackdropBorderColor(ar, ag, ab, 1.0)
                if b.label then b.label:SetTextColor(1, 1, 1) end
            else
                b:SetBackdropColor((i % 2 == 0) and 0.085 or 0.068, (i % 2 == 0) and 0.085 or 0.068, (i % 2 == 0) and 0.145 or 0.122, 0.98)
                b:SetBackdropBorderColor(0.22, 0.20, 0.36, 0.72)
                if b.label then b.label:SetTextColor(0.84, 0.87, 0.95) end
            end
        elseif b.selBorder then
            b.selBorder:SetShown(active)
        end
    end
    if self.ahCatButtons then
        for mode, btn in pairs(self.ahCatButtons) do
            if btn.SetActive then btn:SetActive(ahFilterMode == mode)
            else btn:SetEnabled(ahFilterMode ~= mode) end
        end
    end
end

function Gear:UpdateAHSlotIcons()
    if not self.ahSlotButtons then return end
    for i = 1, #self.ahSlotButtons do
        local b = self.ahSlotButtons[i]
        local tex = GetInventoryItemTexture and NS.Readable(GetInventoryItemTexture("player", b.slotID))
        b.icon:SetTexture(tex or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
        b.icon:SetDesaturated(tex == nil)
    end
end

function Gear:UpdateAHPanel()
    if not self.ahPanel then return end
    self:RefreshAHUI()
    self:UpdateAHSlotIcons()
    self:UpdateAHFilterHighlight()
    if not self.ahRows then return end

    local count = #ahResults
    local playerMoney = (GetMoney and NS.Readable(GetMoney())) or 0
    if self.ahCashLbl then
        if VRKMageDB and VRKMageDB.streamerMode then
            self.ahCashLbl:SetText("|cff888899Bag: hidden|r")
        else
            self.ahCashLbl:SetText("Bag: " .. self:FormatPrice(playerMoney))
        end
    end
    if self.ahStatus then
        local label = (ahFilterMode == "ALL" and "All Gear") or (ahFilterMode == "POTS" and "Pots/Elixirs")
            or (ahFilterMode == "ENCHANTS" and "Enchants/Oils") or (ahFilterMode == "PORTS" and "Ports/Reagents")
            or ((AH_SLOT_BY_ID[tonumber(string.sub(ahFilterMode, 6))] or {}).label) or ahFilterMode
        local ignCnt = 0
        if VRKMageDB and VRKMageDB.ahIgnoreList then
            for _ in pairs(VRKMageDB.ahIgnoreList) do ignCnt = ignCnt + 1 end
        end
        local ignStr = ignCnt > 0 and (" |cff888899(Ign:" .. ignCnt .. ")|r") or ""
        local meta = VRKMageDB and VRKMageDB.ahUpgradeMeta
        local seenStr = (meta and meta.totalSeen and meta.totalSeen > 0) and (" |cff777788[" .. meta.totalSeen .. " seen" .. ((meta.uncached and meta.uncached > 0) and (", " .. meta.uncached .. " loading") or "") .. "]|r") or ""
        if count > 0 then
            self.ahStatus:SetText(string.format("|cff33ff99%d|r hit(s) |cffffd233%s|r <= %s%s%s", count, label, self:FormatPrice(self:GetAHMaxPriceCopper()), seenStr, ignStr))
        else
            self.ahStatus:SetText(string.format("|cff9999aa0 hits for %s <= %s%s|r%s", label, self:FormatPrice(self:GetAHMaxPriceCopper()), seenStr, ignStr))
        end
    end

    local compact = VRKMageDB and VRKMageDB.ahCompactMode == true
    local maxRows = self._ahVisibleRows or (compact and 10 or #self.ahRows)
    for i = 1, #self.ahRows do
        local row = self.ahRows[i]
        local e = (i <= maxRows) and ahResults[i] or nil
        if e then
            row.entry = e
            row.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.name:SetText(e.link or e.name or "?")
            if e.kind == "GEAR" then
                if e.dupUnique then
                    row.badge:SetText("|cffff4444UNIQ!|r")
                elseif e.vendorFlip then
                    row.badge:SetText("|cff33ff99FREE$|r")
                elseif e.isWish then
                    row.badge:SetText("|cffffd233*BiS|r")
                elseif e.isSteal then
                    row.badge:SetText(string.format("|cffff66ff*+%.0f%%|r", e.pct or 0))
                elseif VRKMageDB and VRKMageDB.ahSortMode == "VALUE" then
                    row.badge:SetText(string.format("|cff33ff99%.1f/s|r", (e.valPer10s or 0) / 10))
                else
                    row.badge:SetText(string.format("|cff22ff66+%.0f%%|r", e.pct or 0))
                end
            else
                row.badge:SetText("|cff88bbff" .. (e.tag or "") .. "|r")
            end
            if e.price and playerMoney > 0 and e.price > playerMoney then
                row.price:SetText("|cffff6666" .. self:FormatPricePlain(e.price) .. "|r")
            else
                row.price:SetText(self:FormatPrice(e.price or 0))
            end
            if e.isSteal then row:SetBackdropColor(0.22, 0.10, 0.28, 0.98)
            elseif e.dupUnique then row:SetBackdropColor(0.25, 0.08, 0.08, 0.98)
            else row:SetBackdropColor((i % 2 == 0) and 0.095 or 0.072, (i % 2 == 0) and 0.095 or 0.072, (i % 2 == 0) and 0.165 or 0.132, 0.98) end
            row:Show()
        else
            row.entry = nil
            row:Hide()
        end
    end
end

function Gear:ShowAHShareWindow()
    if not self.ahShareFrame then
        local sf = CreateFrame("Frame", "VRKMageAHShareFrame", UIParent, "BackdropTemplate")
        sf:SetSize(380, 170); sf:SetPoint("CENTER"); sf:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(sf) end
        sf:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        sf:SetBackdropColor(0.05, 0.05, 0.12, 1.0); sf:SetBackdropBorderColor(0.55, 0.45, 0.95, 1)
        local t = sf:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOPLEFT", 10, -8); t:SetText("VRK AH Upgrades - Copy / Share (Ctrl+C)")
        local cb = CreateFrame("Button", nil, sf, "UIPanelCloseButton"); cb:SetSize(22, 22); cb:SetPoint("TOPRIGHT", -2, -2)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true); eb:SetAutoFocus(true); eb:SetFontObject("ChatFontNormal")
        eb:SetPoint("TOPLEFT", 12, -30); eb:SetPoint("BOTTOMRIGHT", -12, 12)
        eb:SetScript("OnEscapePressed", function() sf:Hide() end)
        sf.box = eb; self.ahShareFrame = sf
    end
    local lines = {}
    for i = 1, math.min(10, #ahResults) do
        local e = ahResults[i]
        lines[#lines + 1] = string.format("%d. %s %s - %s", i, e.name or "?", e.kind == "GEAR" and string.format("(+%.0f%%)", e.pct or 0) or ("[" .. (e.tag or "") .. "]"), self:FormatPricePlain(e.price or 0))
    end
    self.ahShareFrame.box:SetText(#lines > 0 and table.concat(lines, "\n") or "No AH upgrades scanned yet.")
    self.ahShareFrame:Show(); self.ahShareFrame.box:HighlightText()
end

function Gear:ReflowAHPanel()
    if not self.ahPanel then return end
    local p = self.ahPanel
    local w = p:GetWidth() or 512
    local h = p:GetHeight() or 568
    local compact = VRKMageDB and VRKMageDB.ahCompactMode == true

    local rightX = compact and 10 or 142
    local rightW = math.max(220, w - rightX - 10)
    local statusY = compact and -112 or -136
    local colHdrY = compact and -128 or -152
    local rowStartY = compact and -149 or -173

    if self.ahStatus then
        self.ahStatus:ClearAllPoints()
        self.ahStatus:SetPoint("TOPLEFT", rightX, statusY)
        self.ahStatus:SetWidth(math.max(120, rightW - 104))
    end
    if self.ahCashLbl then
        self.ahCashLbl:ClearAllPoints()
        self.ahCashLbl:SetPoint("TOPRIGHT", -10, statusY)
    end
    if self.ahColHdr then
        self.ahColHdr:ClearAllPoints()
        self.ahColHdr:SetPoint("TOPLEFT", rightX, colHdrY)
        self.ahColHdr:SetWidth(rightW)
    end

    -- Auto-fit left vertical slot list heights so all 17 slots fit at any panel height
    if not compact and self.ahSlotButtons and #self.ahSlotButtons > 0 then
        local slotAreaH = math.max(220, h - 152 - 52)
        local step = math.max(15, math.min(23, math.floor(slotAreaH / #self.ahSlotButtons)))
        local btnH = math.max(14, step - 1)
        for i = 1, #self.ahSlotButtons do
            local b = self.ahSlotButtons[i]
            b:SetSize(118, btnH)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 10, -152 - (i - 1) * step)
            if b.icon then
                local icSz = math.max(12, math.min(16, btnH - 4))
                b.icon:SetSize(icSz, icSz)
            end
        end
    end

    local availH = math.max(130, h - math.abs(rowStartY) - 52)
    local visRows = math.max(4, math.min(#self.ahRows, math.floor(availH / 26)))
    self._ahVisibleRows = visRows
    if self.ahRows then
        local nameW = math.max(80, rightW - 160)
        for i = 1, #self.ahRows do
            local r = self.ahRows[i]
            r:SetWidth(rightW)
            if r.name then r.name:SetWidth(nameW) end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", rightX, rowStartY - (i - 1) * 26)
        end
    end
    if self.ahSpecTip then
        self.ahSpecTip:SetWidth(math.max(220, w - 20))
    end
end

function Gear:ApplyAHCompactMode()
    if not self.ahPanel then return end
    local compact = VRKMageDB and VRKMageDB.ahCompactMode == true

    if self.ahSlotButtons then
        for i = 1, #self.ahSlotButtons do self.ahSlotButtons[i]:SetShown(not compact) end
    end
    if self.ahSlotLbl then self.ahSlotLbl:SetShown(not compact) end
    if self.ahVDivider then self.ahVDivider:SetShown(not compact) end
    if self.ahPresetRow then self.ahPresetRow:SetShown(not compact) end

    local catY = compact and -82 or -106
    if self.ahCatButtons then
        for _, btn in pairs(self.ahCatButtons) do
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", btn.baseX or 10, catY)
        end
    end

    local hDivY = compact and -106 or -131
    if self.ahHDivider then
        self.ahHDivider:ClearAllPoints()
        self.ahHDivider:SetPoint("TOPLEFT", 10, hDivY)
        self.ahHDivider:SetPoint("TOPRIGHT", -10, hDivY)
    end

    if compact then
        if self.ahPanel.SetResizeBounds then self.ahPanel:SetResizeBounds(360, 320, 760, 820) end
        local cw = (VRKMageDB and tonumber(VRKMageDB.ahCompactW)) or 380
        local ch = (VRKMageDB and tonumber(VRKMageDB.ahCompactH)) or 456
        self.ahPanel:SetSize(cw, ch)
    else
        if self.ahPanel.SetResizeBounds then self.ahPanel:SetResizeBounds(460, 440, 920, 900) end
        local fw = (VRKMageDB and tonumber(VRKMageDB.ahPanelW)) or 512
        local fh = (VRKMageDB and tonumber(VRKMageDB.ahPanelH)) or 568
        self.ahPanel:SetSize(fw, fh)
    end
    if self.ahCompactBtn then self.ahCompactBtn:SetText(compact and "Full" or "Compact") end
    self:ReflowAHPanel()
    self:UpdateAHPanel()
end

function Gear:PrintMissingEnchantsAndScan()
    local missing = {}
    for i = 1, #ENCHANTABLE_SLOTS do
        local es = ENCHANTABLE_SLOTS[i]
        local link = GetEquippedLinkSafe(es.id)
        if link and NS.GetItemEnchantID(link) == 0 then
            local info = GetItemInfoSafe(link)
            if info and (info.quality or 0) >= 2 then
                missing[#missing + 1] = es.name
            end
        end
    end
    if #missing > 0 then
        NS.Print("|cffffcc33[Enchant Gaps]|r Unenchanted: " .. table.concat(missing, ", ") .. " - scanning AH enchants!")
        self:TriggerAHBrowse("ENCHANTS")
    else
        NS.Print("|cff33ff99[Enchant Gaps]|r All equipped green/blue/epic slots are enchanted!")
    end
end

function Gear:CheckLoginReagentStock()
    local pots = 0
    for i = 1, #NS.MANA_POTION_IDS do pots = pots + NS.GetItemCountSafe(NS.MANA_POTION_IDS[i]) end
    local rPort = NS.GetItemCountSafe(17032)
    local powder = NS.GetItemCountSafe(17020)
    local low = {}
    if pots < 5 then low[#low + 1] = "Mana Pots (" .. pots .. ")" end
    if rPort < 5 then low[#low + 1] = "Rune of Portals (" .. rPort .. ")" end
    if powder < 5 then low[#low + 1] = "Arcane Powder (" .. powder .. ")" end
    if #low > 0 then
        NS.Print("|cffffaa33[Low Stock Warning]|r " .. table.concat(low, ", ") .. " - restock before dungeon/raid!")
    end
end

function Gear:InitAHPanel()
    if self.ahPanel then
        local anchor = AuctionHouseFrame or AuctionFrame
        if anchor then
            self.ahPanel:ClearAllPoints()
            if VRKMageDB and VRKMageDB.ahDockLeft then
                self.ahPanel:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -6, 0)
            else
                self.ahPanel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
            end
            if self.ahToggleBtn then
                self.ahToggleBtn:ClearAllPoints()
                self.ahToggleBtn:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", -24, 2)
            end
        end
        self:ApplyAHCompactMode()
        self:UpdateAHPanel()
        return
    end

    local anchor = AuctionHouseFrame or AuctionFrame or UIParent
    local p = CreateFrame("Frame", "VRKMageAHUpgradePanel", UIParent, "BackdropTemplate")
    p:SetSize(512, 568)
    p:SetFrameStrata("HIGH")
    p:SetClampedToScreen(true)
    p:SetMovable(true); p:EnableMouse(true); p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", p.StartMoving); p:SetScript("OnDragStop", p.StopMovingOrSizing)
    p:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    p:SetBackdropColor(0.035, 0.035, 0.068, 1.0); p:SetBackdropBorderColor(0.60, 0.42, 0.98, 0.95)
    if anchor ~= UIParent then p:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
    else p:SetPoint("CENTER", UIParent, "CENTER", 220, 0) end

    local UI = NS.UITheme
    local ahTop = p:CreateTexture(nil, "OVERLAY")
    ahTop:SetHeight(2); ahTop:SetPoint("TOPLEFT", 1, -1); ahTop:SetPoint("TOPRIGHT", -1, -1)
    local ar, ag, ab = UI.GetAccent(); ahTop:SetColorTexture(ar, ag, ab, 1.0)

    -- Row 0: Solid Header Bar (title completely unobstructed!)
    local hdrBg = p:CreateTexture(nil, "BACKGROUND")
    hdrBg:SetPoint("TOPLEFT", 1, -3); hdrBg:SetPoint("TOPRIGHT", -1, -3); hdrBg:SetHeight(26)
    hdrBg:SetColorTexture(0.065, 0.060, 0.125, 1.0)
    local hdrLine = p:CreateTexture(nil, "ARTWORK")
    hdrLine:SetPoint("TOPLEFT", 1, -29); hdrLine:SetPoint("TOPRIGHT", -1, -29); hdrLine:SetHeight(1)
    hdrLine:SetColorTexture(0.28, 0.25, 0.48, 0.78)

    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -9)
    title:SetPoint("RIGHT", p, "TOPRIGHT", -32, -9)
    title:SetJustifyH("LEFT"); title:SetWordWrap(false)
    self.ahTitle = title

    local closeBtn = CreateFrame("Button", nil, p, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22); closeBtn:SetPoint("TOPRIGHT", -3, -4)
    closeBtn:SetScript("OnClick", function() p:Hide() end)

    -- Toggle tab button docked on AuctionHouseFrame
    local tabBtn = UI.CreateFlatButton(UIParent, 114, 22, "VRK Upgrades", function()
        if p:IsShown() then p:Hide()
        else
            if NS.AHQuickSell and NS.AHQuickSell.frame then NS.AHQuickSell.frame:Hide() end
            Gear:UpdateAHPanel(); p:Show()
        end
    end, true)
    tabBtn:SetFrameStrata("HIGH")
    if anchor ~= UIParent then tabBtn:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", -24, 2)
    else tabBtn:SetPoint("TOP", p, "TOP", 0, 24) end
    self.ahToggleBtn = tabBtn

    -- Row 1: Quick Tools Bar (clean row below header, zero overlap)
    local proBtn = UI.CreateFlatButton(p, 44, 20, "Pro", function()
        if NS.AHSuitePro then NS.AHSuitePro:Toggle() end
    end, false)
    proBtn:SetPoint("TOPLEFT", 10, -34)

    local rmBtn = UI.CreateFlatButton(p, 62, 20, "Planner", function()
        if NS.CharGearPlanner then NS.CharGearPlanner:Toggle() end
    end, true)
    rmBtn:SetPoint("LEFT", proBtn, "RIGHT", 4, 0)
    self.ahRoadmapBtn = rmBtn

    local codexBtn = UI.CreateFlatButton(p, 54, 20, "Codex", function()
        if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex() end
    end, false)
    codexBtn:SetPoint("LEFT", rmBtn, "RIGHT", 4, 0)
    self.ahCodexBtn = codexBtn

    local marketBtn = UI.CreateFlatButton(p, 58, 20, "Market", function()
        if NS.AHMarketTools then NS.AHMarketTools:Toggle() end
    end, false)
    marketBtn:SetPoint("LEFT", codexBtn, "RIGHT", 4, 0)

    local compactBtn = UI.CreateFlatButton(p, 64, 20, "Compact", function()
        if VRKMageDB then VRKMageDB.ahCompactMode = not VRKMageDB.ahCompactMode end
        Gear:ApplyAHCompactMode()
    end, false)
    compactBtn:SetPoint("LEFT", marketBtn, "RIGHT", 4, 0)
    self.ahCompactBtn = compactBtn

    -- Row 2: Max Budget EditBox + Set + Cur Lv + Scan + Share
    local maxLbl = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    maxLbl:SetPoint("TOPLEFT", 10, -61); maxLbl:SetText("Max:")
    local eb = CreateFrame("EditBox", nil, p, "BackdropTemplate")
    eb:SetSize(64, 20); eb:SetPoint("LEFT", maxLbl, "RIGHT", 6, 0); eb:SetAutoFocus(false)
    eb:SetFontObject(GameFontHighlightSmall); eb:SetTextInsets(5, 5, 2, 2)
    UI.SetFlatBorder(eb, 0.03, 0.03, 0.06, 1.0, 0.35, 0.30, 0.58, 0.90)
    eb:SetText(self:FormatPricePlain(self:GetAHMaxPriceCopper()))
    eb:SetScript("OnEnterPressed", function(selfBox)
        selfBox:ClearFocus(); Gear:SetAHMaxPriceFromText(selfBox:GetText())
    end)
    eb:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus(); selfBox:SetText(Gear:FormatPricePlain(Gear:GetAHMaxPriceCopper())) end)
    self.ahBudgetBox = eb

    local setBtn = UI.CreateFlatButton(p, 38, 20, "Set", function() eb:ClearFocus(); Gear:SetAHMaxPriceFromText(eb:GetText()) end, false)
    setBtn:SetPoint("LEFT", eb, "RIGHT", 4, 0)

    local lvBtn = UI.CreateFlatButton(p, 58, 20, "Usable", function()
        usableCache = {}
        if VRKMageDB then VRKMageDB.gearAHOnlyUsableLevel = (VRKMageDB.gearAHOnlyUsableLevel == false) end
        Gear:RefreshAHUI(); Gear:ScanAuctionHouse(false)
    end, false)
    lvBtn:SetScript("OnEnter", function(sb)
        GameTooltip:SetOwner(sb, "ANCHOR_RIGHT")
        GameTooltip:SetText("Usable Items Only (Everywhere)")
        GameTooltip:AddLine("Reads tooltip red requirements to hide items you cannot use right now: level, profession (e.g. Blacksmithing), class, race, rep, armor/weapon type, Writs & Recipes across Gear, Pots, Enchants & Ports.", 0.9, 0.9, 0.95, true)
        GameTooltip:Show()
    end)
    lvBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    lvBtn:SetPoint("LEFT", setBtn, "RIGHT", 4, 0)
    self.ahLvBtn = lvBtn

    local scanBtn = UI.CreateFlatButton(p, 50, 20, "Scan", function() Gear:TriggerAHBrowse(ahFilterMode) end, true)
    scanBtn:SetPoint("LEFT", lvBtn, "RIGHT", 4, 0)

    local shareBtn = UI.CreateFlatButton(p, 50, 20, "Share", function() Gear:ShowAHShareWindow() end, false)
    shareBtn:SetPoint("LEFT", scanBtn, "RIGHT", 4, 0)

    -- Row 3: Presets (Solo/Dung/Raid) + Deep + Sort Toggle + Min Quality Filter
    local presetRow = CreateFrame("Frame", nil, p)
    presetRow:SetSize(360, 20); presetRow:SetPoint("TOPLEFT", 10, -82)
    self.ahPresetRow = presetRow
    local presets = { { "30s", 3000 }, { "1g", 10000 }, { "5g", 50000 }, { "25g", 250000 } }
    local px = 0
    for i = 1, #presets do
        local pr = presets[i]
        local pb = UI.CreateFlatButton(presetRow, 38, 20, pr[1], function() Gear:SetAHMaxPriceCopper(pr[2], false) end, false)
        pb:SetPoint("TOPLEFT", px, 0)
        px = px + 42
    end
    local deepBtn = UI.CreateFlatButton(presetRow, 46, 20, "Deep", function()
        ahMaxAutoPages = (ahMaxAutoPages == 6) and 20 or 6
        NS.Print("|cff69ccf0[AH Scan]|r Auto-page depth: |cffffd233" .. ahMaxAutoPages .. " pages|r")
        Gear:TriggerAHBrowse(ahFilterMode)
    end, true)
    deepBtn:SetPoint("TOPLEFT", px, 0)
    px = px + 50
    local sortBtn = UI.CreateFlatButton(presetRow, 74, 20, "Sort: +%", nil, false)
    sortBtn:SetPoint("TOPLEFT", px, 0)
    local function RefreshSortLbl() sortBtn:SetText((VRKMageDB and VRKMageDB.ahSortMode == "VALUE") and "Sort: %/s" or "Sort: +%") end
    RefreshSortLbl()
    sortBtn:SetScript("OnClick", function()
        if VRKMageDB then VRKMageDB.ahSortMode = (VRKMageDB.ahSortMode == "VALUE") and "PCT" or "VALUE" end
        RefreshSortLbl(); Gear:ScanAuctionHouse(false)
    end)
    px = px + 78
    local qNames = { [0] = "Q:All", [2] = "Q:Grn+", [3] = "Q:Blu+", [4] = "Q:Epic" }
    local qBtn = UI.CreateFlatButton(presetRow, 64, 20, "Q:All", nil, false)
    qBtn:SetPoint("TOPLEFT", px, 0)
    local function RefreshQLbl() qBtn:SetText(qNames[(VRKMageDB and VRKMageDB.ahMinQuality) or 0] or "Q:All") end
    RefreshQLbl()
    qBtn:SetScript("OnClick", function()
        if VRKMageDB then
            local cur = VRKMageDB.ahMinQuality or 0
            VRKMageDB.ahMinQuality = (cur == 0 and 2) or (cur == 2 and 3) or (cur == 3 and 4) or 0
        end
        RefreshQLbl(); Gear:ScanAuctionHouse(false)
    end)

    -- Row 4: Quick Category Buttons
    self.ahCatButtons = {}
    local cats = {
        { mode = "ALL",      text = "All",      w = 44 },
        { mode = "WEAKEST",  text = "Weak",     w = 52 },
        { mode = "ENCHGAPS", text = "EnchGap",  w = 66 },
        { mode = "POTS",     text = "Pots",     w = 52 },
        { mode = "ENCHANTS", text = "Enchants", w = 70 },
        { mode = "PORTS",    text = "Ports",    w = 56 },
    }
    local cx = 10
    for i = 1, #cats do
        local c = cats[i]
        local cb = UI.CreateFlatButton(p, c.w, 20, c.text, nil, false)
        cb.baseX = cx
        cb:SetPoint("TOPLEFT", cx, -106)
        if c.mode == "WEAKEST" then
            cb:SetScript("OnClick", function()
                local slotDef, score = Gear:GetWeakestSlot()
                if slotDef then
                    NS.Print(string.format("|cff69ccf0[AH Advisor]|r Weakest slot: |cffffd233%s|r (score %.1f) - scanning AH!", slotDef.label, score or 0))
                    Gear:TriggerAHBrowse("SLOT:" .. slotDef.slot)
                else Gear:TriggerAHBrowse("ALL") end
            end)
        elseif c.mode == "ENCHGAPS" then
            cb:SetScript("OnClick", function() Gear:PrintMissingEnchantsAndScan() end)
        else
            cb:SetScript("OnClick", function() Gear:TriggerAHBrowse(c.mode) end)
        end
        self.ahCatButtons[c.mode] = cb
        cx = cx + c.w + 4
    end

    -- Horizontal divider separating toolbar from main list area
    local hDiv = p:CreateTexture(nil, "ARTWORK")
    hDiv:SetHeight(1); hDiv:SetPoint("TOPLEFT", 10, -131); hDiv:SetPoint("TOPRIGHT", -10, -131)
    hDiv:SetColorTexture(0.28, 0.25, 0.48, 0.72)
    self.ahHDivider = hDiv

    -- LEFT COLUMN: Vertical Slot LIST (clean icon + label rows!)
    local slotLbl = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    slotLbl:SetPoint("TOPLEFT", 12, -136); slotLbl:SetText("SLOTS (CLICK)")
    self.ahSlotLbl = slotLbl
    self.ahSlotButtons = {}
    for i = 1, #AH_SLOT_DEFS do
        local def = AH_SLOT_DEFS[i]
        local b = CreateFrame("Button", nil, p, "BackdropTemplate")
        b:SetSize(118, 20)
        b:SetPoint("TOPLEFT", 10, -152 - (i - 1) * 21)
        b.slotID = def.slot
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        b:SetBackdropColor((i % 2 == 0) and 0.085 or 0.068, (i % 2 == 0) and 0.085 or 0.068, (i % 2 == 0) and 0.145 or 0.122, 0.98)
        b:SetBackdropBorderColor(0.22, 0.20, 0.36, 0.72)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16); icon:SetPoint("LEFT", 3, 0); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon = icon
        local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", icon, "RIGHT", 5, 0); lbl:SetPoint("RIGHT", -4, 0)
        lbl:SetJustifyH("LEFT"); lbl:SetWordWrap(false); lbl:SetText(def.label)
        b.label = lbl
        b:SetScript("OnClick", function() Gear:TriggerAHBrowse("SLOT:" .. def.slot) end)
        b:SetScript("OnEnter", function(selfB)
            selfB:SetBackdropColor(0.18, 0.16, 0.30, 1.0)
            selfB:SetBackdropBorderColor(0.65, 0.48, 1.0, 0.98)
            GameTooltip:SetOwner(selfB, "ANCHOR_RIGHT")
            local eqLink = GetEquippedLinkSafe(def.slot)
            if eqLink then pcall(GameTooltip.SetHyperlink, GameTooltip, eqLink)
            else GameTooltip:SetText(def.label .. " (Empty)") end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cff22ff66Click to scan AH for " .. def.label .. " upgrades|r")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function()
            Gear:UpdateAHFilterHighlight()
            GameTooltip:Hide()
        end)
        self.ahSlotButtons[i] = b
    end

    -- Vertical divider between Slot List and Results Table
    local vDiv = p:CreateTexture(nil, "ARTWORK")
    vDiv:SetWidth(1)
    vDiv:SetPoint("TOPLEFT", 134, -131); vDiv:SetPoint("BOTTOMLEFT", 134, 46)
    vDiv:SetColorTexture(0.28, 0.25, 0.48, 0.72)
    self.ahVDivider = vDiv

    -- RIGHT COLUMN: Status line + live player gold
    local status = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 142, -136); status:SetWidth(256); status:SetJustifyH("LEFT"); status:SetWordWrap(false)
    self.ahStatus = status
    local cashLbl = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cashLbl:SetPoint("TOPRIGHT", -10, -136); cashLbl:SetJustifyH("RIGHT")
    self.ahCashLbl = cashLbl

    -- Column header bar for the recommendation table
    local colHdr = CreateFrame("Frame", nil, p, "BackdropTemplate")
    colHdr:SetSize(360, 18); colHdr:SetPoint("TOPLEFT", 142, -152)
    colHdr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    colHdr:SetBackdropColor(0.12, 0.10, 0.22, 1.0)
    local hItem = colHdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hItem:SetPoint("LEFT", 26, 0); hItem:SetText("Item")
    local hGain = colHdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hGain:SetPoint("RIGHT", -76, 0); hGain:SetText("Gain/Tag")
    local hPrice = colHdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hPrice:SetPoint("RIGHT", -6, 0); hPrice:SetText("Price")
    self.ahColHdr = colHdr

    -- 26 Recommendation Rows (auto-sized dynamically when panel is resized!)
    self.ahRows = {}
    for i = 1, 26 do
        local r = CreateFrame("Button", nil, p, "BackdropTemplate")
        r:SetSize(360, 24)
        r:SetPoint("TOPLEFT", 142, -173 - (i - 1) * 26)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        r:SetBackdropColor((i % 2 == 0) and 0.095 or 0.072, (i % 2 == 0) and 0.095 or 0.072, (i % 2 == 0) and 0.165 or 0.132, 0.98)
        local icon = r:CreateTexture(nil, "ARTWORK"); icon:SetSize(20, 20); icon:SetPoint("LEFT", 3, 0); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); r.icon = icon
        local nm = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nm:SetPoint("LEFT", icon, "RIGHT", 5, 0); nm:SetWidth(200); nm:SetJustifyH("LEFT"); nm:SetWordWrap(false); r.name = nm
        local bgTxt = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        bgTxt:SetPoint("LEFT", nm, "RIGHT", 2, 0); bgTxt:SetWidth(58); bgTxt:SetJustifyH("RIGHT"); r.badge = bgTxt
        local pr = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pr:SetPoint("RIGHT", -6, 0); pr:SetWidth(68); pr:SetJustifyH("RIGHT"); r.price = pr
        r:SetScript("OnEnter", function(selfR)
            selfR:SetBackdropColor(0.20, 0.22, 0.38, 1.0)
            local e = selfR.entry
            if e and e.link then
                GameTooltip:SetOwner(selfR, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, e.link)
                GameTooltip:AddLine(" ")
                if e.deltaText and e.deltaText ~= "" then
                    GameTooltip:AddLine("|cff69ccf0Stat Delta:|r " .. e.deltaText)
                end
                if e.histLow and e.histLow > 0 then
                    GameTooltip:AddLine(string.format("|cffffd233Low:|r %s  |  |cff88bbffAvg:|r %s  |  |cff33ff99Now:|r %s",
                        Gear:FormatPrice(e.histLow), Gear:FormatPrice(e.histAvg or e.histLow), Gear:FormatPrice(e.price or 0)))
                end
                if e.vendorFlip then
                    GameTooltip:AddLine("|cff33ff99FREE GOLD! Buyout < Vendor price (" .. Gear:FormatPrice(e.sellPrice or 0) .. ")!|r")
                end
                if e.bagBetter then
                    GameTooltip:AddLine("|cffffaa33Note: You already have a stronger item in your bags!|r")
                end
                if e.isWish then
                    GameTooltip:AddLine("|cffffd233* WISHLIST ITEM!|r")
                end
                if e.enchWarn then
                    GameTooltip:AddLine("|cffffaa33Note:|r Small upgrade (<5%) - consider re-enchant cost!")
                end
                if e.dupUnique then
                    GameTooltip:AddLine("|cffff4444WARNING: Duplicate Unique item already owned!|r")
                end
                if e.isSteal then
                    GameTooltip:AddLine("|cffff66ff* STEAL! >=10% upgrade under 25s!|r")
                end
                if NS.AHSuitePro and e.itemID then
                    local ins = NS.AHSuitePro:GetTooltipInsights(e.itemID, e.price)
                    for k = 1, #ins do GameTooltip:AddLine(ins[k]) end
                end
                GameTooltip:AddLine("|cff888899Alt: Cart | Ctrl: Pin | Shift: Link | RClick: Ignore|r")
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(selfR)
            local e = selfR.entry
            if e and e.isSteal then selfR:SetBackdropColor(0.22, 0.10, 0.28, 0.98)
            elseif e and e.dupUnique then selfR:SetBackdropColor(0.25, 0.08, 0.08, 0.98)
            else selfR:SetBackdropColor((i % 2 == 0) and 0.095 or 0.072, (i % 2 == 0) and 0.095 or 0.072, (i % 2 == 0) and 0.165 or 0.132, 0.98) end
            GameTooltip:Hide()
        end)
        r:SetScript("OnClick", function(selfR, btn)
            local e = selfR.entry
            if not e then return end
            if btn == "RightButton" then
                if e.itemID and VRKMageDB then
                    VRKMageDB.ahIgnoreList = VRKMageDB.ahIgnoreList or {}
                    VRKMageDB.ahIgnoreList[e.itemID] = true
                    NS.Print("|cff888899[AH Ignore]|r Hidden " .. (e.link or e.name or "item") .. " (clear: /vrkmage ahignore reset)")
                    Gear:ScanAuctionHouse(false)
                end
            elseif IsAltKeyDown and IsAltKeyDown() and NS.AHSuitePro then
                NS.AHSuitePro:AddToCart(e)
            elseif IsControlKeyDown and IsControlKeyDown() and NS.AHSuitePro then
                NS.AHSuitePro:TogglePin(e)
            elseif IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink and e.link then
                ChatEdit_InsertLink(e.link)
            elseif C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and e.name then
                local sorts = (Enum and Enum.AuctionHouseSortOrder) and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}
                pcall(C_AuctionHouse.SendBrowseQuery, { searchString = e.name, sorts = sorts, filters = {} })
            end
        end)
        r:Hide()
        self.ahRows[i] = r
    end

    local ftrDiv = p:CreateTexture(nil, "ARTWORK")
    ftrDiv:SetHeight(1); ftrDiv:SetPoint("BOTTOMLEFT", 10, 44); ftrDiv:SetPoint("BOTTOMRIGHT", -10, 44)
    ftrDiv:SetColorTexture(0.28, 0.25, 0.48, 0.72)

    local specTip = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    specTip:SetPoint("BOTTOMLEFT", 10, 26); specTip:SetWidth(492); specTip:SetJustifyH("LEFT"); specTip:SetTextColor(0.65, 0.85, 1.0)
    self.ahSpecTip = specTip
    local hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 10, 10); hint:SetText("LClick: Search | Alt: Cart | Ctrl: Pin | Shift: Link | RClick: Ignore")

    p:SetScript("OnSizeChanged", function()
        Gear:ReflowAHPanel()
        Gear:UpdateAHPanel()
    end)
    UI.AddResizeGrip(p, 460, 440, 920, 900, function()
        if VRKMageDB then
            if VRKMageDB.ahCompactMode then
                VRKMageDB.ahCompactW = math.floor(p:GetWidth() + 0.5)
                VRKMageDB.ahCompactH = math.floor(p:GetHeight() + 0.5)
            else
                VRKMageDB.ahPanelW = math.floor(p:GetWidth() + 0.5)
                VRKMageDB.ahPanelH = math.floor(p:GetHeight() + 0.5)
            end
        end
        Gear:ReflowAHPanel()
        Gear:UpdateAHPanel()
    end)

    p:Hide()
    self.ahPanel = p
    self:ApplyAHCompactMode()
    self:UpdateAHPanel()
end

function Gear:OnAuctionHouseEvent(event)
    if VRKMageDB and VRKMageDB.gearAHScanEnabled == false then
        if self.ahPanel then self.ahPanel:Hide() end
        if self.ahToggleBtn then self.ahToggleBtn:Hide() end
        return
    end
    if event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        -- Restore last cached results immediately so the table isn't blank on reopen
        if #ahResults == 0 and VRKMageDB and type(VRKMageDB.ahUpgradeCache) == "table" and #VRKMageDB.ahUpgradeCache > 0 then
            for i = 1, #VRKMageDB.ahUpgradeCache do ahResults[i] = VRKMageDB.ahUpgradeCache[i] end
        end
        self:InitAHPanel()
        if self.ahToggleBtn then self.ahToggleBtn:Show() end
        if self.ahPanel then self.ahPanel:Show() end
        self:UpdateAHSlotIcons()
        self:ScanAuctionHouse(false)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        if self.ahPanel then self.ahPanel:Hide() end
        if self.ahToggleBtn then self.ahToggleBtn:Hide() end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" or event == "AUCTION_ITEM_LIST_UPDATE" then
        if ahOpen then
            C_Timer.After(0.15, function()
                if ahOpen then
                    self:UpdateExtraWindowArrows("AUCTION_HOUSE_SHOW")
                    self:ScanAuctionHouse(false)
                end
            end)
        end
    end
end

function Gear:GetWeakestSlot()
    local spec = NS.GetActiveSpec()
    local mhRes = select(3, GetEquippedScore(16, spec))
    local using2H = mhRes and mhRes.info and mhRes.info.equipLoc == "INVTYPE_2HWEAPON"
    local bestDef, bestScore = nil, 999999
    for i = 1, #AH_SLOT_DEFS do
        local def = AH_SLOT_DEFS[i]
        if not (using2H and def.slot == 17) then
            local sc = GetEquippedScore(def.slot, spec) or 0
            if sc < bestScore then
                bestScore = sc
                bestDef = def
            end
        end
    end
    return bestDef, bestScore
end

-- #3 Pre-Pull Weapon Oil & Spec Elixir/Flask Check (runs on READY_CHECK & /vrkmage prepbuffs)
function Gear:CheckPullBuffs(buffs, forcePrint)
    local spec = NS.GetActiveSpec()
    local sm = NS.GetSpecMeta(spec)
    local missing = {}

    -- Check Weapon Oil (main-hand temporary enchant) + #34 <10 min expiration warning
    local hasMH, mhExp = false, 0
    if GetWeaponEnchantInfo then
        local okW, hm, expMs = pcall(GetWeaponEnchantInfo)
        hasMH = okW and (NS.Readable(hm) == true) or false
        mhExp = okW and (tonumber(NS.Readable(expMs)) or 0) or 0
    end
    if not hasMH then
        missing[#missing + 1] = "Weapon Oil (Superior/Brilliant Wizard or Mana Oil)"
    elseif mhExp > 0 and mhExp < 600000 then
        missing[#missing + 1] = string.format("Weapon Oil (%dm left!)", math.ceil(mhExp / 60000))
    end

    -- Check Spec Elixir / Flask in active player buffs table or via C_UnitAuras
    local hasFlaskOrElixir = false
    local wantedNames = (spec == "FIRE" and { "supreme power", "greater firepower", "firepower", "arcane elixir" })
        or (spec == "FROST" and { "supreme power", "frost power", "arcane elixir" })
        or { "supreme power", "distilled wisdom", "arcane elixir", "mageblood", "sages" }
    if type(buffs) == "table" then
        for bName in pairs(buffs) do
            if type(bName) == "string" then
                local low = string.lower(bName)
                for i = 1, #wantedNames do
                    if string.find(low, wantedNames[i], 1, true) then
                        hasFlaskOrElixir = true
                        break
                    end
                end
            end
            if hasFlaskOrElixir then break end
        end
    end
    if not hasFlaskOrElixir then
        local rec = (spec == "FIRE" and "Elixir of Greater Firepower / Flask")
            or (spec == "FROST" and "Elixir of Frost Power / Flask")
            or "Greater Arcane Elixir / Flask"
        missing[#missing + 1] = rec
    end

    if #missing > 0 then
        NS.Print(string.format("%s[Pre-Pull %s]|r Missing: |cffffaa33%s|r", sm.hex, sm.name, table.concat(missing, " + ")))
    elseif forcePrint then
        NS.Print(string.format("%s[Pre-Pull %s]|r |cff33ff99Weapon Oil & Spec Elixir/Flask active!|r", sm.hex, sm.name))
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
