local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- GroupAndBuffSuite.lua — VRK_Mage v7.1.0 (#1231–#1260)
-- Group Buffs, Water/Portal Business 2.0 & Dungeon Tactics
-- #1231 Blessing Priority Optimizer (1/2/3+ Paladins)
-- #1232 Group Buff-Sync Extension (wired in MacroAndPrepSuite.lua)
-- #1233 One-Click Buff Request Bar (VRKMageBuffReqBar)
-- #1234 Salvation High-Threat Quick Whisper Helper
-- #1235 Emergency BoP / Freedom 1-Click Whisper Helper
-- #1236 Auto-Thank for External Buffs (opt-in, once/sender/session)
-- #1237 Expiring External Buff Tracker (BoW/BoK/Fort/MotW)
-- #1238 Auto-Ask BoW Ignore/Blacklist (/vrkmage bow ignore|unignore|list)
-- #1239 Custom Request Message Templates ({name} placeholder)
-- #1240 Cross-Buff Tracker (AI <-> BoW Paladin check)
-- #1241 Auto-Conjure Queue Hint Strip (VRKMageConjureStrip)
-- #1242 Water & Food Stock Matrix per Party Member (/vrkmage watermatrix)
-- #1243 Smart Trade Amount by Target Level
-- #1244 Portal Tip Etiquette / Repeat Customer Card (/vrkmage customers)
-- #1245 Portal Queue Timeout (3m) & Party Badge
-- #1246 Reagent Reserve Profiles (SOLO / RAID targets)
-- #1247 Auto-Decline Unsolicited Invites/Duels while Vending
-- #1248 Return-Customer Follow-Up Helper (/vrkmage followup <name>)
-- #1249 Conjured Item Idle/Logout Expiry Warning (>12m)
-- #1250 Guild/Friend Free-Water vs Tip Tagging
-- #1251 Dungeon Trash CC Priority Database (badge/toast on target)
-- #1252 Pre-Pull Boss Checklist Overlay (VRKMagePullCheckBar)
-- #1253 Multi-Mage Polymorph Assignment Broadcaster (/vrkmage polyassign)
-- #1254 Safe Sheep Distance / Melee Cleave Proximity Hint
-- #1255 Post-Wipe Recovery Checklist
-- #1256 Raid Lead Critical Status Whisper (/vrkmage rlstatus)
-- #1257 Group Mana Break Estimator (/vrkmage manabreak)
-- #1258 Focus-Target Auto-Helper (suggest /focus on healer/caster or Moon)
-- #1259 Safe Instance Reset Coordinator (/vrkmage resetinst)
-- #1260 Low-Level Dungeon Aggro / Skull Warning
-- ============================================================
local GB = {}
NS.GroupAndBuffSuite = GB

local thankedThisSession = {}
local prevExternalBuffs = {}
local lastExternalWarn = {}
local lastCrossBuffWarn = 0
local lastIdleWaterWarn = 0
local lastCleavedWarn = 0
local lastFocusHint = 0
local lastDungeonBadge = ""
local resetPendingUntil = 0
local idleSince = 0
local customers = {}        -- [shortName] = { count = n, lastAt = time, isFriend = bool, lastCity = "" }
local portalQueueV2 = {}    -- [shortName] = { city = "", addedAt = GetTime(), inParty = bool }
local reqBarButtons = {}
local pullPips = {}

local BUFF_REQ_DEFS = {
    { key = "bow",     label = "BoW",    cls = "PALADIN", buffKeys = { "blessing of wisdom", "greater blessing of wisdom" },         tplKey = "bow",    defMsg = "Hey {name}, could I get Blessing of Wisdom please? Thanks!" },
    { key = "bok",     label = "Kings",  cls = "PALADIN", buffKeys = { "blessing of kings", "greater blessing of kings" },           tplKey = "bok",    defMsg = "Hey {name}, could I get Blessing of Kings please? Thanks!" },
    { key = "salv",    label = "Salv",   cls = "PALADIN", buffKeys = { "blessing of salvation", "greater blessing of salvation" },   tplKey = "salv",   defMsg = "Hey {name}, could I get Blessing of Salvation please? Thanks!" },
    { key = "fort",    label = "Fort",   cls = "PRIEST",  buffKeys = { "power word: fortitude", "prayer of fortitude" },             tplKey = "fort",   defMsg = "Hey {name}, could I get Fortitude please? Thanks!" },
    { key = "spirit",  label = "Spirit", cls = "PRIEST",  buffKeys = { "divine spirit", "prayer of spirit" },                        tplKey = "spirit", defMsg = "Hey {name}, could I get Divine Spirit please? Thanks!" },
    { key = "motw",    label = "MotW",   cls = "DRUID",   buffKeys = { "mark of the wild", "gift of the wild" },                     tplKey = "motw",   defMsg = "Hey {name}, could I get Mark of the Wild please? Thanks!" },
    { key = "shadowp", label = "ShadP",  cls = "PRIEST",  buffKeys = { "shadow protection", "prayer of shadow protection" },         tplKey = "shadp",  defMsg = "Hey {name}, could I get Shadow Protection please? Thanks!" },
}

local EXTERNAL_WARN_RULES = {
    { key = "blessing of wisdom",         label = "BoW",    sec = 60  },
    { key = "greater blessing of wisdom", label = "GBoW",   sec = 90  },
    { key = "blessing of kings",          label = "Kings",  sec = 120 },
    { key = "greater blessing of kings",  label = "GKings", sec = 120 },
    { key = "power word: fortitude",      label = "Fort",   sec = 180 },
    { key = "prayer of fortitude",        label = "Fort",   sec = 180 },
    { key = "mark of the wild",           label = "MotW",   sec = 180 },
    { key = "gift of the wild",           label = "GotW",   sec = 180 },
}

local THANKABLE_BUFFS = {
    ["innervate"] = "Innervate",
    ["power infusion"] = "Power Infusion",
    ["blessing of wisdom"] = "BoW",
    ["greater blessing of wisdom"] = "BoW",
    ["blessing of kings"] = "Kings",
    ["power word: fortitude"] = "Fort",
    ["mark of the wild"] = "MotW",
}

local WATER_TIERS = {
    { lvl = 55, id = 8079, name = "Conjured Crystal Water" },
    { lvl = 45, id = 8078, name = "Conjured Sparkling Water" },
    { lvl = 35, id = 8077, name = "Conjured Mineral Water" },
    { lvl = 25, id = 3772, name = "Conjured Spring Water" },
    { lvl = 15, id = 2136, name = "Conjured Purified Water" },
    { lvl = 5,  id = 2288, name = "Conjured Fresh Water" },
    { lvl = 1,  id = 5350, name = "Conjured Water" },
}

local REAGENT_PROFILES = {
    SOLO = { [17031] = 10, [17032] = 5,  [17020] = 10, [17056] = 10 },
    RAID = { [17031] = 20, [17032] = 15, [17020] = 40, [17056] = 20 },
}

-- #1251 Dungeon Trash CC Priority Database
local TRASH_CC_DB = {
    ["thuzadin shadowcaster"] = "CS / SHEEP",
    ["crimson priest"]        = "CS / SHEEP",
    ["crimson battle mage"]   = "SHEEP / STEAL",
    ["crimson monk"]          = "SHEEP",
    ["spectral teacher"]      = "DECURSE / CS",
    ["dark summoner"]         = "CS / NUKE",
    ["scholomance necromancer"] = "CS / SHEEP",
    ["scholomance adept"]     = "SHEEP / STEAL",
    ["fireguard destroyer"]   = "SHEEP? NO — KITE",
    ["twilight emissary"]     = "CS / DECURSE",
    ["shadowforge senator"]   = "CS / SHEEP",
    ["anvilrage medic"]       = "CS / SHEEP",
    ["anvilrage reservist"]   = "SHEEP",
    ["blackhand summoner"]    = "CS / NUKE",
    ["blackhand dreadweaver"] = "SHEEP / CS",
    ["eldreth sorcerer"]      = "STEAL / CS",
    ["warpwood tangler"]      = "DECURSE / NUKE",
    ["ancient core hound"]    = "NUKE / SYNC KILL",
    ["lava annihilator"]      = "DECURSE / KITE",
    ["flamewaker priest"]     = "SHEEP / CS",
    ["flamewaker healer"]     = "SHEEP / CS",
}

local function ShortName(n)
    if type(n) ~= "string" then return "" end
    return string.match(n, "^([^%-]+)") or n
end

local function SafeUnitExists(u)
    if not UnitExists then return false end
    local ok, r = pcall(UnitExists, u)
    return ok and NS.Readable(r) == true
end

local function SafeUnitIsPlayer(u)
    if not UnitIsUnit then return false end
    local ok, r = pcall(UnitIsUnit, u, "player")
    return ok and NS.Readable(r) == true
end

local function SafeUnitAliveConnected(u)
    if not SafeUnitExists(u) then return false end
    local okD, d = pcall(UnitIsDeadOrGhost, u)
    if okD and NS.Readable(d) == true then return false end
    if UnitIsConnected then
        local okC, c = pcall(UnitIsConnected, u)
        if okC and NS.Readable(c) == false then return false end
    end
    return true
end

local function SafeUnitClass(u)
    if not UnitClass then return nil end
    local ok, _, cf = pcall(UnitClass, u)
    return ok and NS.Readable(cf) or nil
end

local function SafeUnitName(u)
    if not UnitName then return nil, nil end
    local ok, nm, realm = pcall(UnitName, u)
    if not ok then return nil, nil end
    nm, realm = NS.Readable(nm), NS.Readable(realm)
    if type(nm) ~= "string" or nm == "" then return nil, nil end
    local full = (type(realm) == "string" and realm ~= "") and (nm .. "-" .. realm) or nm
    return full, nm
end

local function IterGroupUnits(includeSelf, fn)
    if includeSelf then fn("player") end
    if not (IsInGroup and IsInGroup()) then return end
    local isR = (IsInRaid and IsInRaid()) and true or false
    local pfx = isR and "raid" or "party"
    local maxU = isR and 40 or 4
    for i = 1, maxU do
        local u = pfx .. i
        if SafeUnitExists(u) and not SafeUnitIsPlayer(u) then
            fn(u)
        end
    end
end

local function HasAnyBuffKey(buffs, keys)
    if type(buffs) ~= "table" then return false end
    for i = 1, #keys do
        if buffs[keys[i]] ~= nil then return true end
    end
    return false
end

-- #1250 Guild/Friend Tagging
function GB:IsGuildOrFriend(name)
    local short = ShortName(name)
    if short == "" then return false end
    if C_FriendList and C_FriendList.IsFriend then
        local ok, r = pcall(C_FriendList.IsFriend, short)
        if ok and NS.Readable(r) == true then return true end
    end
    if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        local okN, n = pcall(GetNumGuildMembers)
        n = okN and NS.Readable(n) or 0
        if type(n) == "number" then
            for i = 1, n do
                local okG, gn = pcall(GetGuildRosterInfo, i)
                gn = okG and NS.Readable(gn) or nil
                if type(gn) == "string" and ShortName(gn) == short then return true end
            end
        end
    end
    return false
end

-- #1238 Auto-Ask BoW Ignore/Blacklist
function GB:IsBoWIgnored(name)
    local list = VRKMageDB and VRKMageDB.bowIgnoreList
    if type(list) ~= "table" then return false end
    return list[string.lower(ShortName(name or ""))] == true
end

function GB:ManageBoWIgnore(action, name)
    if not VRKMageDB then return end
    VRKMageDB.bowIgnoreList = VRKMageDB.bowIgnoreList or {}
    action = string.lower(action or "list")
    local key = string.lower(ShortName(name or ""))
    if action == "ignore" or action == "add" then
        if key == "" then NS.Print("Usage: /vrkmage bow ignore <name>"); return end
        VRKMageDB.bowIgnoreList[key] = true
        NS.Print("|cffffaa33[BoW Ignore]|r Added " .. key .. " to auto-ask blacklist.")
    elseif action == "unignore" or action == "del" or action == "remove" then
        VRKMageDB.bowIgnoreList[key] = nil
        NS.Print("|cff33ff99[BoW Ignore]|r Removed " .. key .. " from auto-ask blacklist.")
    else
        local out = {}
        for k in pairs(VRKMageDB.bowIgnoreList) do out[#out + 1] = k end
        table.sort(out)
        NS.Print("|cff69ccf0[BoW Ignore List]|r " .. (#out > 0 and table.concat(out, ", ") or "(empty)"))
    end
end

-- #1239 Custom Request Message Templates ({name} placeholder)
function GB:FormatTemplate(tplKey, targetName, fallback)
    local tpls = VRKMageDB and VRKMageDB.reqTemplates
    local raw = (type(tpls) == "table" and type(tpls[tplKey]) == "string" and tpls[tplKey] ~= "") and tpls[tplKey] or fallback
    return (string.gsub(raw or "", "{name}", tostring(targetName or "there")))
end

function GB:SetTemplate(tplKey, text)
    if not VRKMageDB then return end
    VRKMageDB.reqTemplates = VRKMageDB.reqTemplates or {}
    if not tplKey or tplKey == "" then
        NS.Print("Usage: /vrkmage tpl <bow|bok|salv|fort|spirit|motw|shadp|innervate|bop|freedom|water> <text with {name}>")
        return
    end
    VRKMageDB.reqTemplates[string.lower(tplKey)] = text
    NS.Print("|cff33ff99[Template Saved]|r " .. string.lower(tplKey) .. " -> " .. tostring(text))
end

-- #1231 Blessing Priority Optimizer
function GB:GetPaladinList()
    local list = {}
    IterGroupUnits(false, function(u)
        if SafeUnitAliveConnected(u) and SafeUnitClass(u) == "PALADIN" then
            local full, short = SafeUnitName(u)
            if full then list[#list + 1] = { unit = u, full = full, short = short } end
        end
    end)
    return list
end

function GB:GetBlessingPlan()
    local palas = self:GetPaladinList()
    local n = #palas
    if n == 0 then return {}, "No alive Paladins in group." end
    if n == 1 then return { "BoW" }, "1 Paladin -> Request BoW (mana sustain)" end
    if n == 2 then return { "BoW", "Kings" }, "2 Paladins -> BoW + Blessing of Kings" end
    return { "BoW", "Kings", "Salv" }, n .. " Paladins -> BoW + Kings + Salvation"
end

function GB:PrintBlessingPlan()
    local _, summary = self:GetBlessingPlan()
    NS.Print("|cff69ccf0[Blessing Plan #1231]|r " .. summary)
end

-- Helper: find first alive connected member of class
function GB:FindUnitByClass(cls)
    local foundFull, foundShort, foundUnit
    IterGroupUnits(false, function(u)
        if not foundFull and SafeUnitAliveConnected(u) and SafeUnitClass(u) == cls then
            local full, short = SafeUnitName(u)
            if full then foundFull, foundShort, foundUnit = full, short, u end
        end
    end)
    return foundFull, foundShort, foundUnit
end

function GB:SendBuffWhisper(defKey)
    local def
    for i = 1, #BUFF_REQ_DEFS do
        if BUFF_REQ_DEFS[i].key == defKey then def = BUFF_REQ_DEFS[i]; break end
    end
    if not def then return false end
    local full, short = self:FindUnitByClass(def.cls)
    if not full then
        NS.Print("|cffffaa33[BuffReq]|r No alive " .. def.cls .. " in group.")
        return false
    end
    local msg = self:FormatTemplate(def.tplKey, short, def.defMsg)
    if NS.SocialAndWorldSuite and NS.SocialAndWorldSuite.SafeWhisper then
        if NS.SocialAndWorldSuite:SafeWhisper(full, msg) then
            NS.Print("|cff33ff99[BuffReq]|r Whispered " .. short .. " for " .. def.label .. ".")
            return true
        end
    end
    return false
end

-- #1234 Salvation High-Threat Quick Helper
function GB:RequestSalvation()
    local full, short = self:FindUnitByClass("PALADIN")
    if not full then NS.Print("|cffffaa33[Salv]|r No alive Paladin in group."); return false end
    local msg = self:FormatTemplate("salv", short, "Hey {name}, high threat — could I get Blessing of Salvation please?")
    if NS.SocialAndWorldSuite and NS.SocialAndWorldSuite:SafeWhisper(full, msg) then
        NS.Print("|cff33ff99[Salv]|r Whispered " .. short .. " for Salvation!")
        return true
    end
    return false
end

-- #1235 Emergency BoP / Freedom Whisper Helper
function GB:RequestPaladinSave(kind)
    kind = string.lower(kind or "bop")
    local full, short = self:FindUnitByClass("PALADIN")
    if not full then NS.Print("|cffffaa33[Save]|r No alive Paladin in group."); return false end
    local label = (kind == "freedom") and "Blessing of Freedom" or "Blessing of Protection"
    local defMsg = "HELP {name}! " .. label .. " pls!"
    local msg = self:FormatTemplate(kind, short, defMsg)
    if NS.SocialAndWorldSuite and NS.SocialAndWorldSuite:SafeWhisper(full, msg) then
        NS.Print("|cffff6644[" .. label .. "]|r Whispered " .. short .. "!")
        return true
    end
    return false
end

-- #1236 Auto-Thank External Buffs (opt-in)
function GB:CheckAutoThank(buffs)
    if not (VRKMageDB and VRKMageDB.autoThankBuffs) or type(buffs) ~= "table" then return end
    for k, label in pairs(THANKABLE_BUFFS) do
        local wasUp = prevExternalBuffs[k] == true
        local isUp = buffs[k] ~= nil
        if isUp and not wasUp and not thankedThisSession[k] then
            local cls = (k == "innervate" or k == "mark of the wild") and "DRUID"
                     or (k == "power infusion" or k == "power word: fortitude") and "PRIEST"
                     or "PALADIN"
            local full, short = self:FindUnitByClass(cls)
            if full and not thankedThisSession[full .. ":" .. label] then
                thankedThisSession[full .. ":" .. label] = true
                thankedThisSession[k] = true
                if NS.SocialAndWorldSuite then
                    NS.SocialAndWorldSuite:SafeWhisper(full, "Thanks for " .. label .. "!")
                end
            end
        end
        prevExternalBuffs[k] = isUp
    end
end

-- #1237 Expiring External Buff Tracker
function GB:CheckExpiringExternalBuffs(buffs)
    if type(buffs) ~= "table" or (InCombatLockdown and InCombatLockdown()) then return end
    if not (IsInGroup and IsInGroup()) then return end
    local now = GetTime()
    for i = 1, #EXTERNAL_WARN_RULES do
        local r = EXTERNAL_WARN_RULES[i]
        local b = buffs[r.key]
        if b and type(b.expire) == "number" and b.expire > now then
            local rem = b.expire - now
            if rem <= r.sec and (now - (lastExternalWarn[r.key] or 0)) >= 90 then
                lastExternalWarn[r.key] = now
                if NS.Alerts and NS.Alerts.ShowToast then
                    NS.Alerts:ShowToast(string.format("|cffffcc33%s expiring in %.0fs — refresh before pull!|r", r.label, rem), 4)
                end
            end
        end
    end
end

-- #1240 Cross-Buff Tracker (AI <-> BoW)
function GB:CheckPaladinNeedsAI()
    if not (IsInGroup and IsInGroup()) or (InCombatLockdown and InCombatLockdown()) then return end
    local now = GetTime()
    if (now - lastCrossBuffWarn) < 120 then return end
    local palas = self:GetPaladinList()
    for i = 1, #palas do
        local p = palas[i]
        if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
            local ok1, a1 = pcall(C_UnitAuras.GetAuraDataBySpellName, p.unit, "Arcane Intellect", "HELPFUL")
            local ok2, a2 = pcall(C_UnitAuras.GetAuraDataBySpellName, p.unit, "Arcane Brilliance", "HELPFUL")
            if ok1 and ok2 and a1 == nil and a2 == nil then
                lastCrossBuffWarn = now
                NS.Print("|cff69ccf0[Cross-Buff #1240]|r Paladin " .. p.short .. " is missing Arcane Intellect — buff them too!")
                return
            end
        end
    end
end

-- #1242 Water & Food Stock Matrix per Party Member
function GB:PrintWaterMatrix()
    local totalWater = 0
    for i = 1, #NS.CONJURED_WATER_IDS do totalWater = totalWater + NS.GetItemCountSafe(NS.CONJURED_WATER_IDS[i]) end
    local totalFood = 0
    for i = 1, #NS.CONJURED_FOOD_IDS do totalFood = totalFood + NS.GetItemCountSafe(NS.CONJURED_FOOD_IDS[i]) end
    local manaUsers = 0
    local rows = {}
    IterGroupUnits(false, function(u)
        local _, short = SafeUnitName(u)
        local cls = SafeUnitClass(u) or "?"
        local needsW = (cls ~= "WARRIOR" and cls ~= "ROGUE")
        if needsW then manaUsers = manaUsers + 1 end
        local lvl = UnitLevel and NS.Readable(UnitLevel(u)) or 60
        local best = self:GetBestWaterForLevel(type(lvl) == "number" and lvl or 60)
        rows[#rows + 1] = string.format("  %-12s %-8s Lv%-2s | %s", short or u, cls, tostring(lvl or "?"), needsW and ("Water (" .. best.name .. ")") or "Food only")
    end)
    NS.Print(string.format("|cff55ccff=== Water Matrix (#1242) ===|r Have W:%d / F:%d | Mana users: %d", totalWater, totalFood, manaUsers))
    for i = 1, #rows do NS.Print(rows[i]) end
end

-- #1243 Smart Trade Amount by Target Level
function GB:GetBestWaterForLevel(targetLevel)
    local lvl = (type(targetLevel) == "number" and targetLevel > 0) and targetLevel or 60
    for i = 1, #WATER_TIERS do
        if lvl >= WATER_TIERS[i].lvl then return WATER_TIERS[i] end
    end
    return WATER_TIERS[#WATER_TIERS]
end

-- #1244, #1245, #1248 Customer & Portal Queue v2
function GB:RecordCustomer(name, city)
    local short = ShortName(name)
    if short == "" then return end
    local rec = customers[short] or { count = 0, isFriend = self:IsGuildOrFriend(short) }
    rec.count = rec.count + 1
    rec.lastAt = date and date("%H:%M") or ""
    rec.lastCity = city or rec.lastCity or "Portal"
    customers[short] = rec
    portalQueueV2[short] = { city = city or "Portal", addedAt = GetTime(), inParty = (UnitInParty and NS.Readable(UnitInParty(short)) == true) or false }
end

function GB:PrunePortalQueue()
    local now = GetTime()
    for who, entry in pairs(portalQueueV2) do
        if (now - entry.addedAt) > 180 then portalQueueV2[who] = nil end
    end
end

function GB:PrintCustomers()
    self:PrunePortalQueue()
    local list = {}
    for who, c in pairs(customers) do
        local tag = c.isFriend and "|cff33ff99[FREE/G]|r" or "|cffffcc33[TIP]|r"
        list[#list + 1] = string.format("  %s %-14s x%d (last: %s @ %s)", tag, who, c.count, c.lastCity, c.lastAt)
    end
    table.sort(list)
    NS.Print(string.format("|cffc084ff=== Portal/Water Customers (%d) ===|r", #list))
    if #list == 0 then NS.Print("  None recorded yet this session.")
    else for i = 1, #list do NS.Print(list[i]) end end
end

function GB:FollowUpCustomer(name)
    local short = ShortName(name or "")
    if short == "" then NS.Print("Usage: /vrkmage followup <name>"); return end
    if NS.SocialAndWorldSuite then
        NS.SocialAndWorldSuite:SafeWhisper(short, "Hey " .. short .. ", still need a portal or conjured water?")
        NS.Print("|cff33ff99[FollowUp]|r Whispered " .. short .. ".")
    end
end

-- #1246 Reagent Reserve Profiles (SOLO / RAID)
function GB:ApplyReagentProfile(mode)
    mode = string.upper(mode or "SOLO")
    local prof = REAGENT_PROFILES[mode]
    if not prof then NS.Print("Usage: /vrkmage reagentprof solo | raid"); return end
    if VRKMageDB then
        VRKMageDB.reagentProfile = mode
        VRKMageDB.reagentTargets = NS.DeepCopy(prof)
    end
    NS.Print("|cff33ff99[Reagent Profile]|r Set to " .. mode .. " (TP:" .. prof[17031] .. " Port:" .. prof[17032] .. " Pdr:" .. prof[17020] .. " Fth:" .. prof[17056] .. ")")
end

-- #1247 Vending Mode (auto-decline uninvited duels/invites)
function GB:ToggleVendMode(on)
    if not VRKMageDB then return end
    if on == nil then VRKMageDB.vendingMode = not VRKMageDB.vendingMode
    else VRKMageDB.vendingMode = on and true or false end
    NS.Print("Vending Mode (#1247): " .. (VRKMageDB.vendingMode and "|cff33ff99ON (auto-decline spam duels)|r" or "|cffff6655OFF|r"))
end

function GB:ShouldDeclineDuelInVendMode()
    return (VRKMageDB and VRKMageDB.vendingMode == true) and true or false
end

-- #1249 Conjured Item Idle/Logout Warning (>12m idle)
function GB:CheckIdleWaterWarning()
    local now = GetTime()
    if IsPlayerMoving and NS.Readable(IsPlayerMoving()) == true then idleSince = now; return end
    if idleSince == 0 then idleSince = now; return end
    if (now - idleSince) >= 720 and (now - lastIdleWaterWarn) >= 600 then
        lastIdleWaterWarn = now
        NS.Print("|cffffcc33[Water Expiry #1249]|r Idle >12m — skip extra conjuring if logging out soon!")
    end
end

-- #1251 Dungeon Trash CC Priority Badge
function GB:CheckTargetTrashCC()
    if not SafeUnitExists("target") then return end
    local okA, att = pcall(UnitCanAttack, "player", "target")
    if not (okA and NS.Readable(att) == true) then return end
    local _, nm = SafeUnitName("target")
    if not nm then return end
    local tag = TRASH_CC_DB[string.lower(nm)]
    if tag and tag ~= lastDungeonBadge then
        lastDungeonBadge = tag .. ":" .. nm
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffffcc33[" .. tag .. "]|r " .. nm, 3.5)
        end
    end
end

-- #1253 Multi-Mage Polymorph Assignment Broadcaster
function GB:BroadcastPolyAssign()
    local mages = { ShortName(NS.Readable(UnitName("player")) or "Me") }
    IterGroupUnits(false, function(u)
        if SafeUnitClass(u) == "MAGE" then
            local _, s = SafeUnitName(u)
            if s then mages[#mages + 1] = s end
        end
    end)
    table.sort(mages)
    local marks = { "Moon", "Square", "Triangle", "Diamond", "Star" }
    local parts = {}
    for i = 1, #mages do
        parts[#parts + 1] = mages[i] .. "=" .. (marks[i] or ("M" .. i))
    end
    local msg = "[VRK Sheep] " .. table.concat(parts, " | ")
    if IsInRaid and IsInRaid() and SendChatMessage then pcall(SendChatMessage, msg, "RAID")
    elseif IsInGroup and IsInGroup() and SendChatMessage then pcall(SendChatMessage, msg, "PARTY") end
    NS.Print("|cff69ccf0" .. msg .. "|r")
end

-- #1254 Safe Sheep Distance / Cleave Proximity Hint
function GB:CheckSheepCleaveRisk()
    if not (NS.Alerts and NS.Alerts.IsPolymorphActive and NS.Alerts:IsPolymorphActive()) then return end
    local now = GetTime()
    if (now - lastCleavedWarn) < 12 then return end
    if SafeUnitExists("focus") and CheckInteractDistance then
        local ok, close = pcall(CheckInteractDistance, "focus", 3)
        if ok and NS.Readable(close) == true then
            lastCleavedWarn = now
            NS.Alerts:ShowToast("|cffff7744Sheep close to melee/you — watch cleave!|r", 2.5)
        end
    end
end

-- #1255 Post-Wipe Recovery Checklist
function GB:OnWipeRecover()
    local okI, inI = pcall(IsInInstance)
    if not (okI and NS.Readable(inI) == true) then return end
    NS.Print("|cffffcc33=== Wipe Recovery Checklist (#1255) ===|r Conjure Gem | Re-AI | Re-Armor | Ask BoW/Fort/MotW | Drink | Check Reagents")
end

-- #1256 Raid Lead Critical Status Whisper
function GB:SendRaidLeadStatus()
    if not (IsInGroup and IsInGroup()) then NS.Print("Not in a group."); return end
    local missing = {}
    if NS.GetItemCountSafe(17020) < 3 then missing[#missing + 1] = "Low Powder" end
    local hasGem = false
    for i = 1, #NS.MANA_GEMS do if NS.GetItemCountSafe(NS.MANA_GEMS[i].id) > 0 then hasGem = true; break end end
    if not hasGem then missing[#missing + 1] = "0 Mana Gem" end
    local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    if not (buffs["arcane intellect"] or buffs["arcane brilliance"]) then missing[#missing + 1] = "No AI" end
    if #missing == 0 then
        NS.Print("|cff33ff99[RL Status]|r All critical checks OK — no whisper sent.")
        return
    end
    local leader = nil
    IterGroupUnits(false, function(u)
        if not leader and UnitIsGroupLeader and NS.Readable(UnitIsGroupLeader(u)) == true then
            leader = SafeUnitName(u)
        end
    end)
    local msg = "[VRK Mage Ready Issue] " .. table.concat(missing, ", ")
    if leader and NS.SocialAndWorldSuite then
        NS.SocialAndWorldSuite:SafeWhisper(leader, msg)
        NS.Print("|cffffaa33[RL Status]|r Whispered " .. leader .. ": " .. msg)
    else
        NS.Print(msg)
    end
end

-- #1257 Group Mana Break Estimator
function GB:PrintManaBreakETA()
    local maxWait = 0
    local lowestWho = nil
    IterGroupUnits(true, function(u)
        if SafeUnitAliveConnected(u) then
            local okP, mp, mpm = pcall(function() return UnitPower(u, 0), UnitPowerMax(u, 0) end)
            mp, mpm = okP and NS.Readable(mp), okP and NS.Readable(mpm)
            if type(mp) == "number" and type(mpm) == "number" and mpm > 0 then
                local pct = (mp / mpm) * 100
                if pct < 90 then
                    local eta = math.ceil(((90 - pct) / 100) * 30) -- ~30s full drink baseline
                    if eta > maxWait then
                        maxWait = eta
                        local _, s = SafeUnitName(u)
                        lowestWho = string.format("%s (%.0f%%)", s or u, pct)
                    end
                end
            end
        end
    end)
    if maxWait == 0 then NS.Print("|cff33ff99[Mana Break]|r Group mana >=90% — Ready to pull!")
    else NS.Print(string.format("|cff55ccff[Mana Break]|r Hold pull ~%ds (lowest: %s)", maxWait, tostring(lowestWho))) end
end

-- #1258 Focus-Target Auto-Helper
function GB:CheckFocusSuggestion()
    if SafeUnitExists("focus") or not SafeUnitExists("target") then return end
    local okA, att = pcall(UnitCanAttack, "player", "target")
    if not (okA and NS.Readable(att) == true) then return end
    local mark = GetRaidTargetIndex and NS.Readable(GetRaidTargetIndex("target"))
    local now = GetTime()
    if mark == 5 and (now - lastFocusHint) >= 30 then
        lastFocusHint = now
        NS.Print("|cff69ccf0[Focus Hint #1258]|r Moon-marked target! Consider /focus for quick re-sheep.")
    end
end

-- #1259 Safe Instance Reset Coordinator
function GB:SafeResetInstances()
    if not (UnitIsGroupLeader and NS.Readable(UnitIsGroupLeader("player")) == true) and (IsInGroup and IsInGroup()) then
        NS.Print("|cffff6644[Reset]|r Only party leader can reset instances.")
        return
    end
    local okI, inI = pcall(IsInInstance)
    if okI and NS.Readable(inI) == true then
        NS.Print("|cffff6644[Reset]|r You are still INSIDE an instance — zone out first!")
        return
    end
    local myZone = NS.Readable(GetRealZoneText and GetRealZoneText()) or ""
    local sameZoneCount = 0
    if IsInRaid and IsInRaid() and GetRaidRosterInfo then
        for i = 1, 40 do
            local okR, _, _, _, _, _, _, zone = pcall(GetRaidRosterInfo, i)
            zone = okR and NS.Readable(zone) or nil
            if type(zone) == "string" and zone ~= "" and zone == myZone then
                sameZoneCount = sameZoneCount + 1
            end
        end
    end
    local now = GetTime()
    if now > resetPendingUntil then
        resetPendingUntil = now + 10
        NS.Print("|cffffcc33[Safe Reset #1259]|r Verify all party members zoned out" .. (sameZoneCount > 1 and (" (raid members in your zone: " .. sameZoneCount .. ")") or "") .. ", then run |cff69ccf0/vrkmage resetinst|r again within 10s.")
        return
    end
    resetPendingUntil = 0
    if ResetInstances then
        pcall(ResetInstances)
        NS.Print("|cff33ff99[Safe Reset]|r Instances reset.")
    end
end

-- #1260 Low-Level Dungeon / Skull Aggro Warning
function GB:CheckSkullTargetWarning()
    if not SafeUnitExists("target") then return end
    local okA, att = pcall(UnitCanAttack, "player", "target")
    if not (okA and NS.Readable(att) == true) then return end
    local tLvl = UnitLevel and NS.Readable(UnitLevel("target"))
    local pLvl = UnitLevel and NS.Readable(UnitLevel("player"))
    if type(tLvl) == "number" and type(pLvl) == "number" and (tLvl == -1 or (tLvl - pLvl) >= 5) then
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffff4444High-Level Enemy (wider aggro radius!)|r", 2.5)
        end
    end
end

-- #1233 One-Click Buff Request Bar (VRKMageBuffReqBar)
function GB:BuildBuffReqBar()
    if self.reqBar then return end
    local f = CreateFrame("Frame", "VRKMageBuffReqBar", UIParent, "BackdropTemplate")
    f:SetSize(252, 30); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -280)
    f:SetClampedToScreen(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(0.05, 0.06, 0.12, 0.88); f:SetBackdropBorderColor(0.45, 0.72, 1.0, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "buffReqBarPos") end end)
    for i = 1, #BUFF_REQ_DEFS do
        local d = BUFF_REQ_DEFS[i]
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(46, 20); b:SetText(d.label)
        b:SetScript("OnClick", function() GB:SendBuffWhisper(d.key) end)
        b:Hide()
        reqBarButtons[i] = b
    end
    f:Hide()
    self.reqBar = f
end

function GB:RefreshBuffReqBar(buffs)
    if not self.reqBar then self:BuildBuffReqBar() end
    local cfg = VRKMageDB or {}
    if cfg.buffReqBarPos and cfg.buffReqBarPos.point then
        self.reqBar:ClearAllPoints()
        self.reqBar:SetPoint(cfg.buffReqBarPos.point, UIParent, cfg.buffReqBarPos.relPoint or cfg.buffReqBarPos.point, cfg.buffReqBarPos.x or 16, cfg.buffReqBarPos.y or -280)
    end
    self.reqBar:EnableMouse(true)
    if not cfg.showBuffReqBar then
        if not cfg.locked then self.reqBar:Show() else self.reqBar:Hide() end
        return
    end
    if InCombatLockdown and InCombatLockdown() then self.reqBar:Hide(); return end
    if not (IsInGroup and IsInGroup()) then
        if not cfg.locked then self.reqBar:Show() else self.reqBar:Hide() end
        return
    end
    buffs = buffs or (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    local shown = 0
    for i = 1, #BUFF_REQ_DEFS do
        local d = BUFF_REQ_DEFS[i]
        local b = reqBarButtons[i]
        local hasCls = self:FindUnitByClass(d.cls) ~= nil
        local missing = not HasAnyBuffKey(buffs, d.buffKeys)
        if hasCls and missing then
            b:ClearAllPoints()
            b:SetPoint("LEFT", self.reqBar, "LEFT", 5 + shown * 48, 0)
            b:Show()
            shown = shown + 1
        else
            b:Hide()
        end
    end
    if shown > 0 then
        self.reqBar:SetWidth(math.max(58, shown * 48 + 8))
        self.reqBar:Show()
    elseif not cfg.locked then
        self.reqBar:Show()
    else
        self.reqBar:Hide()
    end
end

-- #1241 Auto-Conjure Queue Hint Strip (VRKMageConjureStrip)
function GB:BuildConjureStrip()
    if self.conjureStrip then return end
    local f = CreateFrame("Frame", "VRKMageConjureStrip", UIParent, "BackdropTemplate")
    f:SetSize(210, 22); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 16, 178)
    f:SetClampedToScreen(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(0.05, 0.08, 0.14, 0.85); f:SetBackdropBorderColor(0.30, 0.78, 1.0, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "conjureStripPos") end end)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); self.conjureText = t
    f:Hide(); self.conjureStrip = f
end

-- #1252 Pre-Pull Boss Checklist Overlay (VRKMagePullCheckBar)
function GB:BuildPullCheckBar()
    if self.pullCheck then return end
    local f = CreateFrame("Frame", "VRKMagePullCheckBar", UIParent, "BackdropTemplate")
    f:SetSize(268, 22); f:SetPoint("TOP", UIParent, "TOP", 0, -18)
    f:SetClampedToScreen(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(0.05, 0.05, 0.10, 0.88); f:SetBackdropBorderColor(0.55, 0.45, 0.95, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "pullCheckPos") end end)
    local labels = { "AI", "Arm", "Oil", "Gem", "BoW", "Wtr", "Pdr", "MP" }
    for i = 1, #labels do
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", f, "LEFT", 6 + (i - 1) * 32, 0)
        fs:SetText(labels[i])
        pullPips[i] = fs
    end
    f:Hide(); self.pullCheck = f
end

function GB:UpdatePullCheck(buffs)
    if not self.pullCheck then self:BuildPullCheckBar() end
    local cfg = VRKMageDB or {}
    if cfg.pullCheckPos and cfg.pullCheckPos.point then
        self.pullCheck:ClearAllPoints()
        self.pullCheck:SetPoint(cfg.pullCheckPos.point, UIParent, cfg.pullCheckPos.relPoint or cfg.pullCheckPos.point, cfg.pullCheckPos.x or 0, cfg.pullCheckPos.y or -18)
    end
    if not cfg.showPullCheckBar or (InCombatLockdown and InCombatLockdown()) then
        if not cfg.locked then self.pullCheck:Show() else self.pullCheck:Hide() end
        return
    end
    buffs = buffs or {}
    local hasGem = false
    for i = 1, #NS.MANA_GEMS do if NS.GetItemCountSafe(NS.MANA_GEMS[i].id) > 0 then hasGem = true; break end end
    local wtr = 0
    for i = 1, #NS.CONJURED_WATER_IDS do wtr = wtr + NS.GetItemCountSafe(NS.CONJURED_WATER_IDS[i]) end
    local _, _, mp = NS.GetPlayerManaSafe()
    local hasOil = false
    if GetWeaponEnchantInfo then
        local okO, mh = pcall(GetWeaponEnchantInfo)
        hasOil = okO and NS.Readable(mh) == true
    end
    local ok = {
        (buffs["arcane intellect"] or buffs["arcane brilliance"]) ~= nil,
        (buffs["mage armor"] or buffs["ice armor"] or buffs["frost armor"] or buffs["molten armor"]) ~= nil,
        hasOil,
        hasGem,
        (buffs["blessing of wisdom"] or buffs["greater blessing of wisdom"]) ~= nil,
        wtr >= 6,
        NS.GetItemCountSafe(17020) >= 3,
        (mp or 0) >= 90,
    }
    local labels = { "AI", "Arm", "Oil", "Gem", "BoW", "Wtr", "Pdr", "MP" }
    for i = 1, #labels do
        pullPips[i]:SetText((ok[i] and "|cff33ff99" or "|cffff5555") .. labels[i] .. "|r")
    end
    self.pullCheck:Show()
end

function GB:ApplySettings()
    local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    self:RefreshBuffReqBar(buffs)
    self:UpdatePullCheck(buffs)
    if self.conjureStrip then
        local cfg = VRKMageDB or {}
        if cfg.conjureStripPos and cfg.conjureStripPos.point then
            self.conjureStrip:ClearAllPoints()
            self.conjureStrip:SetPoint(cfg.conjureStripPos.point, UIParent, cfg.conjureStripPos.relPoint or cfg.conjureStripPos.point, cfg.conjureStripPos.x or 16, cfg.conjureStripPos.y or 178)
        end
        self.conjureStrip:EnableMouse(not cfg.locked)
        if not cfg.showConjureStrip then self.conjureStrip:Hide() end
    end
end

function GB:OnSlowTick(buffs)
    buffs = buffs or (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    self:CheckAutoThank(buffs)
    self:CheckExpiringExternalBuffs(buffs)
    self:CheckIdleWaterWarning()
    self:CheckSheepCleaveRisk()
    self:PrunePortalQueue()
    if VRKMageDB and VRKMageDB.showBuffReqBar then self:RefreshBuffReqBar(buffs) end
    if VRKMageDB and VRKMageDB.showPullCheckBar then self:UpdatePullCheck(buffs) end
    if VRKMageDB and VRKMageDB.showConjureStrip and self.conjureStrip then
        if InCombatLockdown and InCombatLockdown() then self.conjureStrip:Hide()
        else
            local w = 0
            for i = 1, #NS.CONJURED_WATER_IDS do w = w + NS.GetItemCountSafe(NS.CONJURED_WATER_IDS[i]) end
            local f = 0
            for i = 1, #NS.CONJURED_FOOD_IDS do f = f + NS.GetItemCountSafe(NS.CONJURED_FOOD_IDS[i]) end
            local g = 0
            for i = 1, #NS.MANA_GEMS do g = g + NS.GetItemCountSafe(NS.MANA_GEMS[i].id) end
            if w < 10 or f < 10 or g == 0 then
                self.conjureText:SetText(string.format("Conjure: W:%d/10 F:%d/10 Gem:%d", w, f, g))
                self.conjureStrip:Show()
            elseif VRKMageDB.locked then
                self.conjureStrip:Hide()
            end
        end
    end
    if IsInGroup and IsInGroup() and not (InCombatLockdown and InCombatLockdown()) then
        self:CheckPaladinNeedsAI()
    end
end

function GB:Init()
    self:BuildBuffReqBar()
    self:BuildConjureStrip()
    self:BuildPullCheckBar()
    self:ApplySettings()
end
