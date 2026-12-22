local ADDON_NAME, NS = ...

-- Only activate on Mage
local _, playerClass = UnitClass("player")
NS.IS_MAGE = (playerClass == "MAGE")
if not NS.IS_MAGE then return end

NS.ADDON_NAME = ADDON_NAME

-- ============================================================
-- WoW Forever (12.0+ retail base) Secret-Value Guards
-- ============================================================
function NS.IsSecret(v)
    return v ~= nil and issecretvalue ~= nil and issecretvalue(v) and true or false
end

function NS.Readable(v)
    if NS.IsSecret(v) then return nil end
    return v
end

function NS.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0[VRK Mage]|r " .. tostring(msg))
end

function NS.GetAddonVersion()
    local ver = nil
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local ok, v = pcall(C_AddOns.GetAddOnMetadata, ADDON_NAME, "Version")
        if ok then ver = NS.Readable(v) end
    elseif GetAddOnMetadata then
        local ok, v = pcall(GetAddOnMetadata, ADDON_NAME, "Version")
        if ok then ver = NS.Readable(v) end
    end
    return (type(ver) == "string" and ver ~= "") and ver or "5.0.0"
end

function NS.UTF8Sub(str, maxChars)
    if type(str) ~= "string" or maxChars <= 0 then return "" end
    local len = #str
    if len <= maxChars then return str end
    local i = 1
    local chars = 0
    while i <= len and chars < maxChars do
        local c = string.byte(str, i)
        if c >= 240 then i = i + 4
        elseif c >= 224 then i = i + 3
        elseif c >= 192 then i = i + 2
        else i = i + 1 end
        chars = chars + 1
    end
    return string.sub(str, 1, i - 1)
end

function NS.DeepCopy(src)
    if type(src) ~= "table" then return src end
    local dst = {}
    for k, v in pairs(src) do
        dst[k] = NS.DeepCopy(v)
    end
    return dst
end

function NS.GetItemIDFromLink(link)
    link = NS.Readable(link)
    if type(link) ~= "string" then return nil end
    return tonumber(string.match(link, "item:(%d+)"))
end

function NS.GetItemEnchantID(link)
    link = NS.Readable(link)
    if type(link) ~= "string" then return 0 end
    local id = string.match(link, "item:%d+:(%d+)")
    return tonumber(id) or 0
end

-- Item identity ignoring enchant/gem/reforge: "itemID:randomSuffix"
function NS.GetItemKeyNoEnchant(link)
    link = NS.Readable(link)
    if type(link) ~= "string" then return nil end
    local id, _, _, _, _, _, suffix = string.match(link, "item:(%d*):(%d*):(%d*):(%d*):(%d*):(%d*):(-?%d*)")
    if id and id ~= "" then
        return id .. ":" .. ((suffix and suffix ~= "") and suffix or "0")
    end
    local simple = tonumber(string.match(link, "item:(%d+)"))
    return simple and (tostring(simple) .. ":0") or nil
end

-- ============================================================
-- Safe Spell, Item & Talent API Helpers
-- ============================================================
function NS.GetSpellInfoSafe(spellIDOrName)
    local key = NS.Readable(spellIDOrName)
    if not key then return nil, nil, nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, key)
        if ok and info then
            return NS.Readable(info.name), NS.Readable(info.iconID), NS.Readable(info.spellID)
        end
    end
    if GetSpellInfo then
        local ok, name, _, icon, _, _, _, sid = pcall(GetSpellInfo, key)
        if ok then
            return NS.Readable(name), NS.Readable(icon), NS.Readable(sid)
        end
    end
    return nil, nil, nil
end

function NS.GetSpellCooldownSafe(spellIDOrName)
    local key = NS.Readable(spellIDOrName)
    if not key then return 0, 0, true end
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, cd = pcall(C_Spell.GetSpellCooldown, key)
        if ok and cd then
            local s = NS.Readable(cd.startTime) or 0
            local d = NS.Readable(cd.duration) or 0
            local e = NS.Readable(cd.isEnabled)
            if type(s) ~= "number" then s = 0 end
            if type(d) ~= "number" then d = 0 end
            return s, d, (e ~= false)
        end
    end
    if GetSpellCooldown then
        local ok, s, d, e = pcall(GetSpellCooldown, key)
        if ok then
            s = NS.Readable(s) or 0
            d = NS.Readable(d) or 0
            if type(s) ~= "number" then s = 0 end
            if type(d) ~= "number" then d = 0 end
            return s, d, (e ~= 0)
        end
    end
    return 0, 0, true
end

function NS.IsSpellReady(spellIDOrName)
    local s, d = NS.GetSpellCooldownSafe(spellIDOrName)
    if d <= 1.5 then return true, 0 end
    local rem = (s + d) - GetTime()
    return rem <= 0.05, math.max(0, rem)
end

function NS.IsSpellKnownSafe(spellID)
    if not spellID then return false end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID)
        if ok and NS.Readable(known) == true then return true end
    end
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, spellID)
        if ok and NS.Readable(known) == true then return true end
    end
    if IsSpellKnown then
        local ok, known = pcall(IsSpellKnown, spellID)
        if ok and NS.Readable(known) == true then return true end
    end
    return false
end

function NS.IsSpellKnownByName(spellName)
    local name, _, sid = NS.GetSpellInfoSafe(spellName)
    if sid and NS.IsSpellKnownSafe(sid) then return true, sid end
    if name and GetSpellBookItemInfo then
        local ok, sType = pcall(GetSpellBookItemInfo, name)
        if ok and NS.Readable(sType) == "SPELL" then return true, sid end
    end
    return false, nil
end

function NS.KnowsSpellAtLevel(spellName, minLevel)
    if minLevel and UnitLevel then
        local ok, lvl = pcall(UnitLevel, "player")
        lvl = ok and NS.Readable(lvl) or nil
        if type(lvl) == "number" and lvl < minLevel then return false end
    end
    return NS.IsSpellKnownByName(spellName) and true or false
end

function NS.GetBestKnownArmorLabel(spec)
    local knowsMage   = NS.KnowsSpellAtLevel("Mage Armor", 34)
    local knowsMolten = NS.KnowsSpellAtLevel("Molten Armor", 60)
    local knowsIce    = NS.KnowsSpellAtLevel("Ice Armor", 30)
    local knowsFrost  = NS.KnowsSpellAtLevel("Frost Armor", 1)
    if spec == "ARCANE" then
        return (knowsMage and "MAGE ARMOR") or (knowsIce and "ICE ARMOR") or (knowsFrost and "FROST ARMOR") or (knowsMolten and "MOLTEN ARMOR") or nil
    elseif spec == "FIRE" then
        return (knowsMolten and "MOLTEN ARMOR") or (knowsMage and "MAGE ARMOR") or (knowsIce and "ICE ARMOR") or (knowsFrost and "FROST ARMOR") or nil
    end
    return (knowsIce and "ICE ARMOR") or (knowsFrost and "FROST ARMOR") or (knowsMage and "MAGE ARMOR") or (knowsMolten and "MOLTEN ARMOR") or nil
end

function NS.GetSpellRankSafe(spellName)
    if not spellName then return 0 end
    if GetSpellSubtext then
        local ok, sub = pcall(GetSpellSubtext, spellName)
        sub = ok and NS.Readable(sub) or nil
        if type(sub) == "string" then
            local r = tonumber(string.match(sub, "(%d+)"))
            if r then return r end
        end
    end
    return 0
end

function NS.GetTalentRankByName(targetName)
    if type(targetName) ~= "string" or not GetNumTalentTabs or not GetNumTalents or not GetTalentInfo then
        return 0
    end
    local want = string.lower(targetName)
    local okT, numTabs = pcall(GetNumTalentTabs)
    numTabs = okT and NS.Readable(numTabs) or 0
    if type(numTabs) ~= "number" then return 0 end
    for tab = 1, numTabs do
        local okN, numTalents = pcall(GetNumTalents, tab)
        numTalents = okN and NS.Readable(numTalents) or 0
        if type(numTalents) == "number" then
            for idx = 1, numTalents do
                local ok, name, _, _, _, rank = pcall(GetTalentInfo, tab, idx)
                if ok then
                    name = NS.Readable(name)
                    rank = NS.Readable(rank)
                    if type(name) == "string" and string.lower(name) == want and type(rank) == "number" then
                        return rank
                    end
                end
            end
        end
    end
    return 0
end

function NS.GetItemCountSafe(itemID, includeBank, includeCharges)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn or not itemID then return 0 end
    local ok, cnt = pcall(fn, itemID, includeBank and true or false, includeCharges and true or false)
    cnt = ok and NS.Readable(cnt) or 0
    return type(cnt) == "number" and cnt or 0
end

function NS.GetItemCooldownSafe(itemID)
    if not itemID then return 0, 0 end
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not fn then return 0, 0 end
    local ok, s, d = pcall(fn, itemID)
    if not ok then return 0, 0 end
    s = NS.Readable(s) or 0
    d = NS.Readable(d) or 0
    if type(s) ~= "number" then s = 0 end
    if type(d) ~= "number" then d = 0 end
    return s, d
end

function NS.GetItemIconSafe(itemID)
    if not itemID then return nil end
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if not fn then return nil end
    local ok, icon = pcall(fn, itemID)
    return ok and NS.Readable(icon) or nil
end

function NS.GetSpellManaCost(spellName)
    if C_Spell and C_Spell.GetSpellPowerCost then
        local ok, costs = pcall(C_Spell.GetSpellPowerCost, spellName)
        if ok and type(costs) == "table" and costs[1] then
            local c = NS.Readable(costs[1].cost)
            if type(c) == "number" then return c end
        end
    elseif GetSpellPowerCost then
        local ok, costs = pcall(GetSpellPowerCost, spellName)
        if ok and type(costs) == "table" and costs[1] then
            local c = NS.Readable(costs[1].cost)
            if type(c) == "number" then return c end
        end
    end
    return nil
end

function NS.IsSpellUsableSafe(spellIDOrName)
    local key = NS.Readable(spellIDOrName)
    if not key then return true, false end
    local fn = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
    if not fn then return true, false end
    local ok, usable, noMana = pcall(fn, key)
    if not ok then return true, false end
    usable = NS.Readable(usable)
    noMana = NS.Readable(noMana)
    return (usable ~= false), (noMana == true)
end

function NS.IsSpellInRangeSafe(spellName, unit)
    unit = unit or "target"
    if not UnitExists(unit) then return true end
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, res = pcall(C_Spell.IsSpellInRange, spellName, unit)
        res = ok and NS.Readable(res) or nil
        if res == false or res == 0 then return false end
        return true
    elseif IsSpellInRange then
        local ok, res = pcall(IsSpellInRange, spellName, unit)
        res = ok and NS.Readable(res) or nil
        if res == 0 or res == false then return false end
        return true
    end
    return true
end

function NS.CheckCloseRangeSafe(unit)
    unit = unit or "target"
    -- CheckInteractDistance is restricted in combat / instances on WoW 12.0+ / Forever
    -- and fires [ADDON_ACTION_BLOCKED] even when wrapped in pcall().
    if InCombatLockdown and InCombatLockdown() then return false end
    if IsInInstance then
        local okI, inInst = pcall(IsInInstance)
        if okI and NS.Readable(inInst) == true then return false end
    end
    if not (CheckInteractDistance and UnitExists(unit)) then return false end
    local ok, res = pcall(CheckInteractDistance, unit, 3)
    return ok and NS.Readable(res) == true
end

function NS.GetActionButtonClickType()
    local useDown = GetCVarBool and NS.Readable(GetCVarBool("ActionButtonUseKeyDown"))
    return useDown and "LeftButtonDown" or "LeftButtonUp"
end

-- Secret-safe cast / channel query (avoids boolean test on secret return values!)
function NS.GetUnitCastSafe(unit)
    if not unit or not UnitExists(unit) then return nil, nil, nil, nil, true end
    if UnitCastingInfo then
        local ok, name, _, _, startMS, endMS, _, _, notInt = pcall(UnitCastingInfo, unit)
        if ok then
            name = NS.Readable(name)
            startMS = NS.Readable(startMS)
            endMS = NS.Readable(endMS)
            notInt = NS.Readable(notInt)
            if type(name) == "string" and name ~= "" then
                return name, startMS, endMS, "cast", (notInt == true)
            end
        end
    end
    if UnitChannelInfo then
        local ok, name, _, _, startMS, endMS, _, notInt = pcall(UnitChannelInfo, unit)
        if ok then
            name = NS.Readable(name)
            startMS = NS.Readable(startMS)
            endMS = NS.Readable(endMS)
            notInt = NS.Readable(notInt)
            if type(name) == "string" and name ~= "" then
                return name, startMS, endMS, "channel", (notInt == true)
            end
        end
    end
    return nil, nil, nil, nil, true
end

-- ============================================================
-- Safe Unit Aura Helpers & CC Detection
-- ============================================================
local CC_DEBUFF_PATTERNS = {
    "polymorph", "sap", "blind", "banish", "freezing trap", "repentance",
    "hibernate", "gouge", "scatter shot", "seduction", "shackle undead",
    "wyvern sting", "cyclone", "hex",
}

function NS.IsCCDebuffName(lowName)
    if type(lowName) ~= "string" then return false end
    for i = 1, #CC_DEBUFF_PATTERNS do
        if string.find(lowName, CC_DEBUFF_PATTERNS[i], 1, true) then
            return true
        end
    end
    return false
end

function NS.UnitHasCCDebuff(unit)
    if not UnitExists(unit) then return false, nil end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
            if not ok or not aura then break end
            local name = NS.Readable(aura.name)
            if type(name) == "string" and NS.IsCCDebuffName(string.lower(name)) then
                return true, name
            end
        end
    elseif UnitDebuff then
        for i = 1, 40 do
            local ok, name = pcall(UnitDebuff, unit, i)
            if not ok or not name then break end
            name = NS.Readable(name)
            if type(name) == "string" and NS.IsCCDebuffName(string.lower(name)) then
                return true, name
            end
        end
    end
    return false, nil
end

-- ============================================================
-- School Immunity & Personal Spell Lockout Tracking (#43, #78)
-- ============================================================
local SCHOOL_IMMUNE_NAMES = {
    FIRE = {
        "fire elemental", "flame elemental", "ragnaros", "baron geddon", "garr",
        "firelord", "lava spawn", "blazing elemental", "molten giant",
        "pyromancer", "living bomb", "flamewaker",
    },
    FROST = {
        "frost elemental", "water elemental", "ice elemental", "hydrospawn",
        "azuregos", "sapphiron",
    },
    ARCANE = {
        "arcane elemental", "mana fiend",
    },
}

function NS.IsTargetImmuneToSchool(schoolKey)
    if not UnitExists("target") then return false end
    local name = NS.Readable(UnitName("target"))
    if type(name) ~= "string" then return false end
    local low = string.lower(name)
    local list = SCHOOL_IMMUNE_NAMES[schoolKey]
    if list then
        for i = 1, #list do
            if string.find(low, list[i], 1, true) then
                return true
            end
        end
    end
    return false
end

local lockoutState = { school = nil, expire = 0 }

function NS.RecordPlayerSchoolLockout(school, duration)
    if not school or type(duration) ~= "number" or duration <= 0 then return end
    lockoutState.school = school
    lockoutState.expire = GetTime() + duration
end

function NS.GetPlayerSchoolLockout()
    if lockoutState.expire > GetTime() then
        return lockoutState.school, lockoutState.expire - GetTime()
    end
    lockoutState.school = nil
    lockoutState.expire = 0
    return nil, 0
end

-- ============================================================
-- Secret-Safe Player Mana Tracker + 5SR + 2s Mana Ticker (#56, #57, #71)
-- ============================================================
local manaState = {
    cur          = 1000,
    max          = 1000,
    lastTick     = 0,
    lastSpend    = 0,
    lastRegenAt  = 0,
    prevReadable = nil,
    estimated    = false,
    initialized  = false,
    activeBuffs  = nil,
}

function NS.SetPlayerBuffsRef(buffs)
    manaState.activeBuffs = buffs
end

function NS.GetFiveSecondRuleRemaining()
    if manaState.lastSpend <= 0 then return 0 end
    local rem = (manaState.lastSpend + 5.0) - GetTime()
    return rem > 0 and rem or 0
end

function NS.GetManaTickProgress()
    local now = GetTime()
    if manaState.lastRegenAt <= 0 then
        manaState.lastRegenAt = now
    end
    local elapsed = now - manaState.lastRegenAt
    if elapsed >= 2.0 then
        manaState.lastRegenAt = now - (elapsed % 2.0)
        elapsed = elapsed % 2.0
    end
    return elapsed / 2.0
end

function NS.GetPlayerManaSafe()
    local now = GetTime()
    local rawCur = UnitPower and NS.Readable(UnitPower("player", 0)) or nil
    local rawMax = UnitPowerMax and NS.Readable(UnitPowerMax("player", 0)) or nil

    if type(rawCur) == "number" and type(rawMax) == "number" and rawMax > 0 then
        if manaState.prevReadable ~= nil then
            if rawCur < manaState.prevReadable then
                manaState.lastSpend = now
            elseif rawCur > manaState.prevReadable and (rawCur - manaState.prevReadable) > 5 then
                manaState.lastRegenAt = now
            end
        end
        manaState.prevReadable = rawCur
        manaState.cur = rawCur
        manaState.max = rawMax
        manaState.lastTick = now
        manaState.estimated = false
        manaState.initialized = true
        return rawCur, rawMax, (rawCur / rawMax) * 100, false
    end

    -- Fallback if UnitPower is secret in combat: advance tracked mana with buffs/5SR/Evocation
    if type(rawMax) == "number" and rawMax > 0 then
        manaState.max = rawMax
    end
    if manaState.lastTick > 0 and manaState.initialized then
        local dt = math.max(0, math.min(2.0, now - manaState.lastTick))
        if dt > 0 then
            local in5SR = (now - manaState.lastSpend) < 5.0
            local buffs = manaState.activeBuffs or {}
            local regenPerSec = manaState.max * (in5SR and 0.008 or 0.025)

            if GetManaRegen then
                local ok, baseR, castR = pcall(GetManaRegen)
                if ok then
                    castR = NS.Readable(castR)
                    baseR = NS.Readable(baseR)
                    if in5SR and type(castR) == "number" and castR > 0 then
                        regenPerSec = castR
                    elseif not in5SR and type(baseR) == "number" and baseR > 0 then
                        regenPerSec = baseR
                    end
                end
            end

            -- Mage Armor grants 30% regen while casting
            if in5SR and buffs["mage armor"] and GetManaRegen then
                local ok, baseR = pcall(GetManaRegen)
                baseR = ok and NS.Readable(baseR) or nil
                if type(baseR) == "number" and baseR > 0 then
                    regenPerSec = math.max(regenPerSec, baseR * 0.30)
                end
            end
            -- Blessing of Wisdom / Mana Spring / Mana Tide
            if buffs["greater blessing of wisdom"] or buffs["blessing of wisdom"] then
                regenPerSec = regenPerSec + 6.6
            end
            if buffs["mana tide"] or buffs["mana tide totem"] then
                regenPerSec = regenPerSec + (manaState.max * 0.06)
            end
            -- Innervate (400% regen)
            if buffs["innervate"] then
                regenPerSec = regenPerSec + (manaState.max * 0.07)
            end
            -- Evocation restores ~15% max mana per second
            if UnitChannelInfo then
                local ok, chName = pcall(UnitChannelInfo, "player")
                chName = ok and NS.Readable(chName) or nil
                if type(chName) == "string" and string.find(string.lower(chName), "evocation", 1, true) then
                    regenPerSec = manaState.max * 0.15
                end
            end
            manaState.cur = math.min(manaState.max, manaState.cur + regenPerSec * dt)
        end
    end
    manaState.lastTick = now
    manaState.estimated = true

    local pct = manaState.max > 0 and ((manaState.cur / manaState.max) * 100) or 100
    return manaState.cur, manaState.max, pct, true
end

function NS.OnPlayerSpellCastMana(spellName, wasFree)
    if not spellName or not manaState.initialized then return end
    local now = GetTime()
    local rawCur = UnitPower and NS.Readable(UnitPower("player", 0)) or nil
    local rawMax = UnitPowerMax and NS.Readable(UnitPowerMax("player", 0)) or nil
    if type(rawCur) == "number" and type(rawMax) == "number" and rawMax > 0 then
        if not wasFree and (NS.GetSpellManaCost(spellName) or 0) > 0 then
            manaState.lastSpend = now
        end
        manaState.prevReadable = rawCur
        manaState.cur = rawCur
        manaState.max = rawMax
        manaState.lastTick = now
        manaState.estimated = false
        return
    end

    local low = string.lower(spellName)
    -- Mana Gem restore detection
    for i = 1, #NS.MANA_GEMS do
        local g = NS.MANA_GEMS[i]
        if string.find(low, string.lower(g.name), 1, true) or string.find(low, "replenish mana", 1, true) then
            manaState.cur = math.min(manaState.max, manaState.cur + g.restore)
            manaState.lastTick = now
            return
        end
    end
    -- Mana Potion / Dark Rune / Demonic Rune restore detection
    if string.find(low, "restore mana", 1, true) or string.find(low, "mana potion", 1, true) then
        manaState.cur = math.min(manaState.max, manaState.cur + 1800)
        manaState.lastTick = now
        return
    end
    if string.find(low, "dark rune", 1, true) or string.find(low, "demonic rune", 1, true) then
        manaState.cur = math.min(manaState.max, manaState.cur + 1200)
        manaState.lastTick = now
        return
    end

    if wasFree then return end
    local cost = NS.GetSpellManaCost(spellName)
    if type(cost) == "number" and cost > 0 then
        manaState.lastSpend = now
        manaState.cur = math.max(0, manaState.cur - cost)
        manaState.lastTick = now
    end
end

function NS.ClampTrackedManaBySpell(spellName, cost)
    if not manaState.estimated or type(cost) ~= "number" or cost <= 0 then return end
    local _, noMana = NS.IsSpellUsableSafe(spellName)
    if noMana and manaState.cur >= cost then
        manaState.cur = math.max(0, cost - 1)
    elseif not noMana and manaState.cur < cost then
        manaState.cur = math.min(manaState.max, cost)
    end
end

-- ============================================================
-- Sound Presets
-- ============================================================
NS.SOUNDS = {
    { key = "arcane", label = "Arcane Chime", id = (SOUNDKIT and SOUNDKIT.UI_POWER_AURA_GENERIC) or 23287 },
    { key = "ready",  label = "Ready Check",  id = (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960 },
    { key = "bell",   label = "Alarm Bell",   id = (SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3) or 8959 },
    { key = "ping",   label = "Map Ping",     id = (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175 },
    { key = "coin",   label = "Gold Coin",    id = (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856 },
    { key = "none",   label = "Muted",        id = nil },
}

function NS.PlaySoundKey(key)
    if not key or key == "none" or not PlaySound then return end
    if NS.UXPolishAndDevSuite and NS.UXPolishAndDevSuite:IsMuted() then return end
    for i = 1, #NS.SOUNDS do
        if NS.SOUNDS[i].key == key and NS.SOUNDS[i].id then
            pcall(PlaySound, NS.SOUNDS[i].id)
            return
        end
    end
end

-- ============================================================
-- Mage Data Tables (WoW Forever / Classic)
-- ============================================================
NS.MANA_GEMS = {
    { id = 22044, name = "Mana Emerald", restore = 2400 },
    { id = 8008,  name = "Mana Ruby",    restore = 1100 },
    { id = 8007,  name = "Mana Citrine", restore = 850 },
    { id = 5513,  name = "Mana Jade",    restore = 600 },
    { id = 5514,  name = "Mana Agate",   restore = 400 },
}

NS.CONJURED_WATER_IDS = { 8079, 8078, 8077, 3772, 2136, 2288, 5350 }
NS.CONJURED_FOOD_IDS  = { 22895, 8076, 8075, 1487, 1114, 1113, 5349 }

NS.CONJURED_WATER_SPELLS = {
    { rank = 7, name = "Conjure Water", itemID = 8079 },
    { rank = 6, name = "Conjure Water", itemID = 8078 },
    { rank = 5, name = "Conjure Water", itemID = 8077 },
    { rank = 4, name = "Conjure Water", itemID = 3772 },
    { rank = 3, name = "Conjure Water", itemID = 2136 },
    { rank = 2, name = "Conjure Water", itemID = 2288 },
    { rank = 1, name = "Conjure Water", itemID = 5350 },
}

NS.MANA_POTION_IDS = { 13444, 13443, 6149, 3827, 3385, 2455 }
NS.HEALTHSTONE_IDS = { 19013, 19012, 9421, 5510, 5511 }
NS.HEALTH_POTION_IDS = { 13446, 3928, 1710, 929, 858, 118 }
NS.WIZARD_OIL_IDS = { 20749, 20750, 20748, 20747, 20746, 20745, 20744 }
NS.MANA_OIL_IDS = { 20748, 20747, 20745 }

NS.REAGENTS = {
    { id = 17031, name = "Rune of Teleportation", defaultBuy = 10 },
    { id = 17032, name = "Rune of Portals",       defaultBuy = 10 },
    { id = 17020, name = "Arcane Powder",         defaultBuy = 20 },
    { id = 17056, name = "Light Feather",         defaultBuy = 10 },
}

-- Known Mage Teleports & Portals (Alliance + Horde)
NS.PORTAL_SPELLS = {
    -- Alliance Teleports
    { id = 3561,  short = "TP: SW",   dest = "Stormwind", kind = "tp" },
    { id = 3562,  short = "TP: IF",   dest = "Ironforge", kind = "tp" },
    { id = 3565,  short = "TP: Darn", dest = "Darnassus", kind = "tp" },
    -- Horde Teleports
    { id = 3567,  short = "TP: Org",  dest = "Orgrimmar", kind = "tp" },
    { id = 3563,  short = "TP: UC",   dest = "Undercity", kind = "tp" },
    { id = 3566,  short = "TP: TB",   dest = "Thunder Bluff", kind = "tp" },
    -- Alliance Portals
    { id = 10059, short = "P: SW",    dest = "Stormwind", kind = "portal" },
    { id = 11416, short = "P: IF",    dest = "Ironforge", kind = "portal" },
    { id = 11419, short = "P: Darn",  dest = "Darnassus", kind = "portal" },
    -- Horde Portals
    { id = 11417, short = "P: Org",   dest = "Orgrimmar", kind = "portal" },
    { id = 11418, short = "P: UC",    dest = "Undercity", kind = "portal" },
    { id = 11420, short = "P: TB",    dest = "Thunder Bluff", kind = "portal" },
}

-- ============================================================
-- Auto-Spec Detection (Arcane / Fire / Frost)
-- ============================================================
NS.SPEC_META = {
    ARCANE = { key = "ARCANE", name = "Arcane", color = { 0.78, 0.48, 1.00 }, hex = "|cffc084ff" },
    FIRE   = { key = "FIRE",   name = "Fire",   color = { 1.00, 0.48, 0.16 }, hex = "|cffff7a29" },
    FROST  = { key = "FROST",  name = "Frost",  color = { 0.35, 0.88, 1.00 }, hex = "|cff59e0ff" },
}

NS.detectedSpec = "ARCANE"

local function ReadTabPoints(tabIndex)
    if not GetTalentTabInfo then return 0 end
    local ok, a, b, c, d, e = pcall(GetTalentTabInfo, tabIndex)
    if not ok then return 0 end
    local p3 = NS.Readable(c)
    local p5 = NS.Readable(e)
    if type(p5) == "number" then return p5 end
    if type(p3) == "number" then return p3 end
    return 0
end

function NS.DetectSpec()
    local pArc = ReadTabPoints(1)
    local pFir = ReadTabPoints(2)
    local pFro = ReadTabPoints(3)
    if (pArc + pFir + pFro) > 0 then
        if pFir > pArc and pFir >= pFro then
            NS.detectedSpec = "FIRE"
            return "FIRE"
        elseif pFro > pArc and pFro > pFir then
            NS.detectedSpec = "FROST"
            return "FROST"
        else
            NS.detectedSpec = "ARCANE"
            return "ARCANE"
        end
    end

    local specFn = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
    if specFn then
        local ok, idx = pcall(specFn)
        idx = ok and NS.Readable(idx) or nil
        if idx == 1 then NS.detectedSpec = "ARCANE"; return "ARCANE"
        elseif idx == 2 then NS.detectedSpec = "FIRE"; return "FIRE"
        elseif idx == 3 then NS.detectedSpec = "FROST"; return "FROST" end
    end

    if NS.IsSpellKnownByName("Arcane Power") or NS.IsSpellKnownByName("Presence of Mind") or NS.IsSpellKnownByName("Arcane Wrath") or NS.IsSpellKnownByName("Arcane Blast") then
        NS.detectedSpec = "ARCANE"
    elseif NS.IsSpellKnownByName("Combustion") or NS.IsSpellKnownByName("Blast Wave") or NS.IsSpellKnownByName("Pyroblast") then
        NS.detectedSpec = "FIRE"
    elseif NS.IsSpellKnownByName("Ice Barrier") or NS.IsSpellKnownByName("Cold Snap") or NS.IsSpellKnownByName("Icy Veins") or NS.IsSpellKnownByName("Ice Lance") then
        NS.detectedSpec = "FROST"
    else
        NS.detectedSpec = "ARCANE"
    end
    return NS.detectedSpec
end

function NS.GetActiveSpec()
    local ov = VRKMageDB and VRKMageDB.specOverride
    if ov == "ARCANE" or ov == "FIRE" or ov == "FROST" then
        return ov
    end
    return NS.detectedSpec or "ARCANE"
end

function NS.GetSpecMeta(specKey)
    local k = specKey or NS.GetActiveSpec()
    return NS.SPEC_META[k] or NS.SPEC_META.ARCANE
end

-- Core + Optional Mage cooldowns for the Cooldown Strip
NS.CORE_COOLDOWNS = {
    { name = "Arcane Power",     fallbackIcon = "Interface\\Icons\\Spell_Nature_Lightning",      color = { 0.85, 0.45, 1.00 }, major = true },
    { name = "Presence of Mind", fallbackIcon = "Interface\\Icons\\Spell_Nature_EnchantArmor",   color = { 0.50, 0.85, 1.00 }, major = true },
    { name = "Arcane Wrath",     fallbackIcon = "Interface\\Icons\\Spell_Arcane_Arcane04",       color = { 0.72, 0.52, 1.00 }, major = true },
    { name = "Evocation",        fallbackIcon = "Interface\\Icons\\Spell_Nature_Purge",          color = { 0.35, 0.70, 1.00 }, major = true },
    { name = "Icy Veins",        fallbackIcon = "Interface\\Icons\\Spell_Frost_ColdHearted",     color = { 0.40, 0.90, 1.00 }, major = true },
    { name = "Combustion",       fallbackIcon = "Interface\\Icons\\Spell_Fire_SealOfFire",       color = { 1.00, 0.50, 0.15 }, major = true },
    { name = "Blast Wave",       fallbackIcon = "Interface\\Icons\\Spell_Holy_Excorcism_02",     color = { 1.00, 0.42, 0.12 }, major = false },
    { name = "Cold Snap",        fallbackIcon = "Interface\\Icons\\Spell_Frost_WizardMark",      color = { 0.55, 0.92, 1.00 }, major = true },
    { name = "Ice Barrier",      fallbackIcon = "Interface\\Icons\\Spell_Ice_Lament",            color = { 0.30, 0.85, 1.00 }, major = false },
    { name = "Ice Block",        fallbackIcon = "Interface\\Icons\\Spell_Frost_Frost",           color = { 0.60, 0.95, 1.00 }, major = true },
    { name = "Counterspell",     fallbackIcon = "Interface\\Icons\\Spell_Frost_IceShock",        color = { 0.90, 0.40, 0.90 }, major = true },
    { name = "Blink",            fallbackIcon = "Interface\\Icons\\Spell_Arcane_Blink",          color = { 0.65, 0.75, 1.00 }, major = false },
    -- Optional minor/utility spells (toggled via cdShowExtra)
    { name = "Frost Nova",       fallbackIcon = "Interface\\Icons\\Spell_Frost_FrostNova",       color = { 0.35, 0.85, 1.00 }, optional = true },
    { name = "Cone of Cold",     fallbackIcon = "Interface\\Icons\\Spell_Frost_Glacier",         color = { 0.35, 0.82, 1.00 }, optional = true },
    { name = "Fire Blast",       fallbackIcon = "Interface\\Icons\\Spell_Fire_Fireball",         color = { 1.00, 0.50, 0.18 }, optional = true },
    { name = "Fire Ward",        fallbackIcon = "Interface\\Icons\\Spell_Fire_FireArmor",        color = { 1.00, 0.45, 0.15 }, optional = true },
    { name = "Frost Ward",       fallbackIcon = "Interface\\Icons\\Spell_Frost_FrostWard",       color = { 0.35, 0.88, 1.00 }, optional = true },
    { name = "Mana Shield",      fallbackIcon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { 0.45, 0.75, 1.00 }, optional = true },
    { name = "Spellsteal",       fallbackIcon = "Interface\\Icons\\Spell_Arcane_Arcane02",       color = { 0.85, 0.45, 1.00 }, optional = true },
}

-- Racial cooldowns auto-detected if known (#59)
NS.RACIAL_COOLDOWNS = {
    { name = "Berserking",          fallbackIcon = "Interface\\Icons\\Racial_Troll_Berserk",    color = { 1.00, 0.55, 0.25 } },
    { name = "Blood Fury",          fallbackIcon = "Interface\\Icons\\Racial_Orc_BerserkerStrength", color = { 1.00, 0.35, 0.25 } },
    { name = "Will of the Forsaken",fallbackIcon = "Interface\\Icons\\Spell_Shadow_RaiseDead",  color = { 0.75, 0.55, 1.00 } },
    { name = "Escape Artist",       fallbackIcon = "Interface\\Icons\\Ability_Rogue_Trip",      color = { 0.45, 0.90, 1.00 } },
    { name = "Stoneform",           fallbackIcon = "Interface\\Icons\\Spell_Shadow_UnholyStrength", color = { 0.85, 0.75, 0.55 } },
    { name = "Perception",          fallbackIcon = "Interface\\Icons\\Spell_Nature_Sleep",      color = { 0.90, 0.85, 0.45 } },
    { name = "Arcane Torrent",      fallbackIcon = "Interface\\Icons\\Spell_Shadow_Teleport",   color = { 0.85, 0.45, 1.00 } },
}

-- Key consumable / engineering item cooldown IDs (#58)
NS.TRACKED_ITEM_COOLDOWNS = {
    { label = "Gem",     ids = { 22044, 8008, 8007, 5513, 5514 }, fallbackIcon = "Interface\\Icons\\INV_Misc_Gem_Ruby_01" },
    { label = "ManaPot", ids = { 13444, 13443, 6149, 3827, 3385, 2455 }, fallbackIcon = "Interface\\Icons\\INV_Potion_76" },
    { label = "HS",      ids = { 19013, 19012, 9421, 5510, 5511 }, fallbackIcon = "Interface\\Icons\\INV_Stone_04" },
    { label = "Sapper",  ids = { 10646, 15993, 4390 }, fallbackIcon = "Interface\\Icons\\INV_Misc_Bomb_08" },
    { label = "LIP",     ids = { 3387 }, fallbackIcon = "Interface\\Icons\\INV_Potion_62" },
}

-- API Health Check for /vrkmage selftest (#150)
function NS.CheckAPIAvailability()
    return {
        { name = "issecretvalue",     ok = (issecretvalue ~= nil) },
        { name = "C_UnitAuras",       ok = (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex ~= nil) },
        { name = "C_Spell",           ok = (C_Spell and C_Spell.GetSpellInfo ~= nil) },
        { name = "C_SpellBook",       ok = (C_SpellBook and C_SpellBook.IsSpellKnown ~= nil) },
        { name = "C_TooltipInfo",     ok = (C_TooltipInfo and C_TooltipInfo.GetHyperlink ~= nil) },
        { name = "C_Container",       ok = (C_Container and C_Container.GetContainerNumSlots ~= nil) },
        { name = "C_NamePlate",       ok = (C_NamePlate and C_NamePlate.GetNamePlates ~= nil) },
        { name = "C_ChatInfo",        ok = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix ~= nil) },
        { name = "UnitDetailedThreat",ok = (UnitDetailedThreatSituation ~= nil) },
        { name = "OverlayAPI",        ok = ((C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) or IsSpellOverlayed) ~= nil },
    }
end
