local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- SocialAndWorldSuite.lua — VRK_Mage v6.7.0 (#1011–#1030)
-- #1011 Enhanced VRKM Mage Network Roster (spec/mana/ver/seen)
-- #1012 Group Mana/Health Triage Summary
-- #1013 Smart Water/Food Whisper Auto-Reply (opt-in, rate-limited)
-- #1014 Portal Tip Etiquette & Delivery Log (/vrkmage portlog)
-- #1015 Hearthstone & Teleport Cooldown Router (/vrkmage route)
-- #1016 Zone-Aware Travel & Dungeon Hub Hints
-- #1017 Rolling 5-Instances-Per-Hour Lockout Tracker (/vrkmage lockouts)
-- #1018 AFK / Break Return Chime & Reminder
-- #1019 Party Composition Synergy Analyzer (/vrkmage comp)
-- #1020 Ready-Check 1-Line Summary (/vrkmage readyline)
-- #1021 Auto-Mark Priority Cycle Helper (Moon/Square/Star/Tri/Diamond)
-- #1022 Safe Whisper Queue / Anti-Flood Rate Limiter (3s per target)
-- #1023 Enemy Player Cooldown Memory (PvP, /vrkmage enemycds)
-- #1024 BG Objective Helper Reminders (WSG/AB/AV)
-- #1025 KoS Proximity Alert Toast & Sound (45s cd)
-- #1026 Duel Matchup Quick-Card on DUEL_REQUESTED
-- #1027 World Buff Preservation Guard
-- #1028 Summon Acceptance Safety Gate
-- #1029 Auto-Accept Group Invite from Friends/Guild (opt-in, OOC)
-- #1030 /vrkmage net, lockouts, comp, route, portlog, readyline, enemycds
-- + Auto-Ask & Manual Request for Blessing of Wisdom (/vrkmage wisdom | bow)
-- ============================================================
local SW = {}
NS.SocialAndWorldSuite = SW

local mageNet = {}        -- [sender] = { spec, mana, ver, seenAt }
local portLog = {}        -- recent portal customers
local instanceEnters = {} -- timestamps (unix time) of last 60m instance enters
local whisperSentAt = {}  -- [target] = GetTime()
local enemyCDs = {}       -- [name] = { [spell] = expireAt }
local lastKoSAlert = {}   -- [name] = GetTime()
local lastPortCustomer = nil
local lastPortTime = 0
local markCursor = 1
local MARK_CYCLE = { 5, 6, 1, 4, 3 } -- Moon, Square, Star, Triangle, Diamond

local WISDOM_MIN_LEVEL = 14
local WISDOM_GRACE_SEC = 6.0
local WISDOM_GLOBAL_CD_SEC = 180.0
local WISDOM_RETRY_NO_BUFF_SEC = 600.0
local WISDOM_REBUFF_MIN_SEC = 60.0
local WISDOM_MSG_WHISPER = "Hey, could I get Blessing of Wisdom please? Thanks!"
local WISDOM_MSG_PARTY = "Could I get Blessing of Wisdom please? Thanks!"
local wisdomState = {
    pendingAt = 0,
    hadWisdom = false,
    lastGlobalAutoAsk = 0,
    lastPartyChatAsk = 0,
    lastAskedAt = {},
    askedNoResponse = {},
}

local ENEMY_CD_DUR = {
    ["ice block"] = 300, ["blink"] = 15, ["counterspell"] = 24,
    ["cold snap"] = 600, ["divine shield"] = 300, ["blessing of protection"] = 300,
    ["vanish"] = 300, ["blind"] = 180, ["evasion"] = 300, ["cloak of shadows"] = 60,
    ["will of the forsaken"] = 120, ["psychic scream"] = 30, ["fear"] = 0,
    ["death coil"] = 120, ["nature's swiftness"] = 180, ["barkskin"] = 60,
    ["deterrence"] = 300, ["intimidation"] = 60, ["recklessness"] = 1800,
    ["retaliation"] = 1800, ["shield wall"] = 1800,
}

local DUEL_CARDS = {
    ROGUE   = { "Open: Ice Barrier + keep max range (R1 AE for stealth)", "Counter: Blink Kidney/Cheap Shot, save Ice Block for Blind", "Kill: Nova + shatter combo" },
    WARRIOR = { "Open: 15-25y deadzone vs Charge/Intercept", "Counter: Blink stun, fake vs Spell Reflect", "Kill: Slow kite + Nova shatter" },
    WARLOCK = { "Open: CS Shadow Bolt / Fear early", "Counter: Decurse Tongues, sheep pet if active", "Kill: Line Death Coil, burn fast" },
    PRIEST  = { "Open: Stay >8y vs Psychic Scream", "Counter: CS heals/MC, watch Dispel", "Kill: Burst through PW:Shield" },
    HUNTER  = { "Open: Close into 5-8y deadzone!", "Counter: Blink trap/concussive, IB Bestial Wrath", "Kill: Nova pet & pressure hunter" },
    PALADIN = { "Open: Keep distance, watch Freedom", "Counter: Blink HoJ, CS Holy Light, stop on Bubble", "Kill: Reset vs Bubble, burst after" },
    SHAMAN  = { "Open: Kill Grounding Totem with Wand/R1", "Counter: Fake-cast vs Earth Shock, watch NS", "Kill: Poly healer setup / shatter" },
    DRUID   = { "Open: Save Blink for Roots/Bash", "Counter: CS Healing Touch/Cyclone", "Kill: Punish caster form swaps" },
    MAGE    = { "Open: Bait enemy CS with fake cast", "Counter: Spellsteal Ice Barrier, save Blink for Nova", "Kill: AP/PoM/Cold Snap advantage" },
}

local ZONE_HUBS = {
    ["elwynn forest"] = "Stormwind (Portal/TP)", ["westfall"] = "Stormwind (~4m)",
    ["redridge mountains"] = "Stormwind (~5m)", ["duskwood"] = "Stormwind (~5m)",
    ["dun morogh"] = "Ironforge (Portal/TP)", ["loch modan"] = "Ironforge (~4m)",
    ["wetlands"] = "Menethil Boat -> Theramore/Auberdine", ["teldrassil"] = "Darnassus (Portal/TP)",
    ["darkshore"] = "Auberdine Boat -> Menethil/Darnassus", ["ashenvale"] = "Astranaar / Darnassus",
    ["stranglethorn vale"] = "Booty Bay Boat -> Ratchet", ["tanaris"] = "Gadgetzan (ZF Lv42-54)",
    ["western plaguelands"] = "Scholomance (Lv58-60)", ["eastern plaguelands"] = "Stratholme (Lv58-60)",
    ["burning steppes"] = "BRD/UBRS/MC/BWL Hub", ["searing gorge"] = "Blackrock Mountain",
}

local WORLD_BUFF_KEYS = {
    "rallying cry of the dragonslayer", "songflower serenade", "warchief's blessing",
    "spirit of zandalar", "fengus' ferocity", "slip'kik's savvy", "mol'dar's moxie",
}

-- #1022 Safe Whisper Queue / Anti-Flood Rate Limiter
function SW:SafeWhisper(target, msg)
    if type(target) ~= "string" or target == "" or type(msg) ~= "string" or msg == "" then return false end
    local now = GetTime()
    if (now - (whisperSentAt[target] or 0)) < 3.0 then return false end
    whisperSentAt[target] = now
    if SendChatMessage then
        local ok = pcall(SendChatMessage, msg, "WHISPER", nil, target)
        return ok == true
    end
    return false
end

-- #1011 Enhanced VRKM Mage Network Roster
function SW:OnAddonMessage(prefix, msg, sender)
    prefix = NS.Readable(prefix)
    msg = NS.Readable(msg)
    sender = NS.Readable(sender)
    if prefix ~= "VRKM" or type(msg) ~= "string" or type(sender) ~= "string" then return end
    local spec, mana, ver = string.match(msg, "^HELLO:([^:]+):([^:]+):?(.*)$")
    if spec then
        local short = string.match(sender, "^([^%-]+)") or sender
        mageNet[short] = {
            spec = spec,
            mana = tonumber(mana) or 0,
            ver = (ver and ver ~= "") and ver or "?",
            seenAt = GetTime(),
        }
    end
end

function SW:PrintMageNetwork()
    local rows, now = {}, GetTime()
    for name, info in pairs(mageNet) do
        local age = math.floor(now - info.seenAt)
        rows[#rows + 1] = string.format("  %-14s | %-6s | MP:%d%% | v%s | %ds ago", name, info.spec, info.mana, info.ver, age)
    end
    table.sort(rows)
    NS.Print(string.format("|cffc084ff=== VRKM Mage Network (%d seen) ===|r", #rows))
    if #rows == 0 then NS.Print("  No other VRK_Mage peers heard yet this session.")
    else for i = 1, #rows do NS.Print(rows[i]) end end
end

-- #1012 Group Mana/Health Triage Summary
function SW:GetGroupTriage()
    if not (IsInGroup and IsInGroup()) then return nil end
    local isR = IsInRaid and IsInRaid()
    local pfx = isR and "raid" or "party"
    local maxU = isR and 40 or 4
    local lowHP, lowHealMP, oomDPS = nil, nil, 0
    for i = 1, maxU do
        local u = pfx .. i
        if UnitExists(u) and not UnitIsDeadOrGhost(u) then
            local nm = NS.Readable(UnitName(u)) or u
            local okH, hp, hpm = pcall(function() return UnitHealth(u), UnitHealthMax(u) end)
            hp, hpm = okH and NS.Readable(hp), okH and NS.Readable(hpm)
            if type(hp) == "number" and type(hpm) == "number" and hpm > 0 then
                local pct = (hp / hpm) * 100
                if not lowHP or pct < lowHP.pct then lowHP = { name = nm, pct = pct } end
            end
            local role = UnitGroupRolesAssigned and NS.Readable(UnitGroupRolesAssigned(u)) or ""
            local okP, mp, mpm = pcall(function() return UnitPower(u, 0), UnitPowerMax(u, 0) end)
            mp, mpm = okP and NS.Readable(mp), okP and NS.Readable(mpm)
            if type(mp) == "number" and type(mpm) == "number" and mpm > 0 then
                local mpct = (mp / mpm) * 100
                if role == "HEALER" and (not lowHealMP or mpct < lowHealMP.pct) then
                    lowHealMP = { name = nm, pct = mpct }
                elseif role ~= "HEALER" and mpct < 15 then
                    oomDPS = oomDPS + 1
                end
            end
        end
    end
    return lowHP, lowHealMP, oomDPS
end

-- #1013 Smart Water/Food Whisper Auto-Reply (opt-in)
function SW:OnWhisper(sender, msg)
    sender = NS.Readable(sender)
    msg = NS.Readable(msg)
    if type(sender) ~= "string" or type(msg) ~= "string" then return end
    local short = string.match(sender, "^([^%-]+)") or sender
    local low = string.lower(msg)
    if string.find(low, "port", 1, true) then
        lastPortCustomer = short
        lastPortTime = GetTime()
    end
    if VRKMageDB and VRKMageDB.autoWaterReply then
        if string.find(low, "water", 1, true) or string.find(low, "food", 1, true) then
            local inC = InCombatLockdown and InCombatLockdown()
            local reply = inC and "In combat right now — I'll trade you water/food right after!" or "Sure! Come trade me for conjured water/food."
            self:SafeWhisper(sender, reply)
        end
    end
end

-- #1014 Portal Delivery Log
function SW:OnPortalCast(spellName)
    local dest = string.match(tostring(spellName or ""), "Portal:%s*(.+)") or tostring(spellName or "Portal")
    local cust = (lastPortCustomer and (GetTime() - lastPortTime) <= 180) and lastPortCustomer or "(party/walk-in)"
    table.insert(portLog, 1, { t = date and date("%H:%M") or "", dest = dest, who = cust })
    while #portLog > 15 do table.remove(portLog, 16) end
    lastPortCustomer = nil
end

function SW:PrintPortLog()
    NS.Print(string.format("|cffc084ff=== Portal Log (last %d) ===|r", #portLog))
    if #portLog == 0 then NS.Print("  No portals cast this session."); return end
    for i = 1, math.min(10, #portLog) do
        local p = portLog[i]
        NS.Print(string.format("  [%s] %s -> %s", p.t, p.dest, p.who))
    end
end

-- #1015 Hearthstone & Teleport Cooldown Router & #1016 Zone Hub Hint
function SW:PrintRoute(cityArg)
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "Unknown"
    local hub = ZONE_HUBS[string.lower(zone)] or "Use nearest flight master / Teleport"
    local hsReady, hsRem = false, 0
    local hsS, hsD = NS.GetItemCooldownSafe(6948)
    if hsD <= 1.5 then hsReady = true else hsRem = math.max(0, (hsS + hsD) - GetTime()) end
    local rTP = NS.GetItemCountSafe(17031)
    local rP = NS.GetItemCountSafe(17032)
    NS.Print(string.format("|cff69ccf0=== Travel Router (%s) ===|r Hub: %s", zone, hub))
    NS.Print(string.format("  Hearth: %s | Runes TP:%d Portal:%d",
        hsReady and "|cff33ff99READY|r" or string.format("%.0fm CD", hsRem / 60), rTP, rP))
    if cityArg and cityArg ~= "" then
        local target = string.lower(cityArg)
        for i = 1, #NS.PORTAL_SPELLS do
            local ps = NS.PORTAL_SPELLS[i]
            if ps.kind == "tp" and string.find(string.lower(ps.dest), target, 1, true) and NS.IsSpellKnownSafe(ps.id) then
                NS.Print(string.format("  Fastest to %s: |cff33ff99Cast %s|r (%s)", ps.dest, ps.short, rTP > 0 and "rune ready" or "|cffff5555NO RUNE|r"))
                return
            end
        end
    end
    NS.Print("  Tip: /vrkmage route stormwind | ironforge | darnassus | orgrimmar | undercity | thunder")
end

-- #1017 Rolling 5-Instances-Per-Hour Lockout Tracker
function SW:RecordInstanceEnter(name)
    local now = time and time() or math.floor(GetTime())
    table.insert(instanceEnters, 1, { t = now, name = name or "Instance" })
    -- Keep last 20 entries; prune >1h on query
    while #instanceEnters > 20 do table.remove(instanceEnters, 21) end
    local cnt = self:GetHourlyInstanceCount()
    if cnt >= 4 then
        NS.Print(string.format("|cffff7744[Lockout Warning]|r %d/5 instances entered in the last 60 min!", cnt))
    end
end

function SW:GetHourlyInstanceCount()
    local now = time and time() or math.floor(GetTime())
    local cnt = 0
    for i = 1, #instanceEnters do
        if (now - instanceEnters[i].t) < 3600 then cnt = cnt + 1 end
    end
    return cnt
end

function SW:PrintLockouts()
    local now = time and time() or math.floor(GetTime())
    local cnt = self:GetHourlyInstanceCount()
    NS.Print(string.format("|cffc084ff=== Instance Lockouts: %d / 5 (60m window) ===|r", cnt))
    for i = 1, #instanceEnters do
        local age = now - instanceEnters[i].t
        if age < 3600 then
            NS.Print(string.format("  %s — %.0fm ago (frees in %.0fm)", instanceEnters[i].name, age / 60, (3600 - age) / 60))
        end
    end
end

-- #1019 Party Composition Synergy Analyzer
function SW:PrintGroupComp()
    local classes = {}
    local total = 0
    local function Add(u)
        if not UnitExists(u) then return end
        local _, cf = UnitClass(u)
        cf = NS.Readable(cf)
        if type(cf) == "string" then
            classes[cf] = (classes[cf] or 0) + 1
            total = total + 1
        end
    end
    Add("player")
    if IsInGroup and IsInGroup() then
        local isR = IsInRaid and IsInRaid()
        local pfx = isR and "raid" or "party"
        local maxU = isR and 40 or 4
        for i = 1, maxU do Add(pfx .. i) end
    end
    local parts = {}
    for k, v in pairs(classes) do parts[#parts + 1] = k .. ":" .. v end
    table.sort(parts)
    NS.Print(string.format("|cff69ccf0=== Group Comp (%d) ===|r %s", total, table.concat(parts, " | ")))
    local tips = {}
    if (classes.WARLOCK or 0) > 0 then tips[#tips + 1] = "Curse of Elements synergy!" end
    if (classes.PALADIN or 0) > 0 then tips[#tips + 1] = "Ask for BoW/Kings/Salv!" end
    if (classes.SHAMAN or 0) > 0 then tips[#tips + 1] = "Mana Tide / Tranquil Air totem!" end
    if (classes.PRIEST or 0) > 0 then tips[#tips + 1] = "Power Infusion / Fortitude!" end
    if (classes.DRUID or 0) > 0 then tips[#tips + 1] = "Innervate / MotW!" end
    if #tips > 0 then NS.Print("  Synergy: " .. table.concat(tips, " | ")) end
end

-- #1020 Ready-Check 1-Line Summary
function SW:PrintReadyLine()
    local spec = NS.GetActiveSpec()
    local _, _, mp = NS.GetPlayerManaSafe()
    local rP = NS.GetItemCountSafe(17020)
    local water = 0
    for i = 1, #NS.CONJURED_WATER_IDS do water = water + NS.GetItemCountSafe(NS.CONJURED_WATER_IDS[i]) end
    local hasGem = false
    for i = 1, #NS.MANA_GEMS do if NS.GetItemCountSafe(NS.MANA_GEMS[i].id) > 0 then hasGem = true; break end end
    local line = string.format("[%s Mage] MP:%.0f%% | Water:%d | Powder:%d | Gem:%s",
        spec, mp or 0, water, rP, hasGem and "OK" or "NO")
    NS.Print("|cff33ff99Ready Line:|r " .. line)
end

-- #1021 Auto-Mark Priority Cycle Helper
function SW:MarkNextCC()
    if not (UnitExists("target") and SetRaidTarget) then return end
    local icon = MARK_CYCLE[markCursor]
    markCursor = (markCursor % #MARK_CYCLE) + 1
    pcall(SetRaidTarget, "target", icon)
end

-- #1023 Enemy Player Cooldown Memory (PvP)
function SW:RecordEnemyCast(unit, spellName)
    if not (unit and UnitExists(unit) and UnitIsPlayer(unit) and UnitCanAttack("player", unit)) then return end
    if type(spellName) ~= "string" then return end
    local low = string.lower(spellName)
    local dur = ENEMY_CD_DUR[low]
    if not dur or dur <= 0 then return end
    local nm = NS.Readable(UnitName(unit)) or "Enemy"
    enemyCDs[nm] = enemyCDs[nm] or {}
    enemyCDs[nm][spellName] = GetTime() + dur
end

function SW:PrintEnemyCDs()
    local now, found = GetTime(), false
    NS.Print("|cffff6655=== Enemy PvP Cooldowns ===|r")
    for who, tbl in pairs(enemyCDs) do
        local parts = {}
        for sp, exp in pairs(tbl) do
            local rem = exp - now
            if rem > 0 then parts[#parts + 1] = string.format("%s(%.0fs)", sp, rem) else tbl[sp] = nil end
        end
        if #parts > 0 then
            found = true
            NS.Print("  " .. who .. ": " .. table.concat(parts, ", "))
        else
            enemyCDs[who] = nil
        end
    end
    if not found then NS.Print("  No active enemy cooldowns tracked.") end
end

-- #1025 KoS Proximity Alert Toast & Sound
function SW:CheckKoSTarget(unit)
    unit = unit or "target"
    if not (VRKMageDB and VRKMageDB.kosList and UnitExists(unit) and UnitIsPlayer(unit)) then return end
    local nm = NS.Readable(UnitName(unit))
    if type(nm) ~= "string" then return end
    local low = string.lower(nm)
    if VRKMageDB.kosList[low] then
        local now = GetTime()
        if (now - (lastKoSAlert[low] or 0)) >= 45 then
            lastKoSAlert[low] = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff2222KoS TARGET SPOTTED: " .. nm .. "!|r", 4)
            end
            if not (NS.UXPolishAndDevSuite and NS.UXPolishAndDevSuite:IsMuted()) then
                NS.PlaySoundKey("bell")
            end
        end
    end
end

-- #1026 Duel Matchup Quick-Card
function SW:OnDuelRequested(challenger)
    challenger = NS.Readable(challenger) or "Opponent"
    local card = nil
    if UnitExists("target") and UnitIsPlayer("target") then
        local _, cf = UnitClass("target")
        cf = NS.Readable(cf)
        if cf and DUEL_CARDS[cf] then card = DUEL_CARDS[cf] end
    end
    if card then
        NS.Print("|cffff8844[Duel Card vs " .. challenger .. "]|r")
        for i = 1, #card do NS.Print("  • " .. card[i]) end
    end
end

-- #1027 World Buff Preservation Guard
function SW:HasWorldBuffs()
    local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    local found = {}
    for i = 1, #WORLD_BUFF_KEYS do
        if buffs[WORLD_BUFF_KEYS[i]] then found[#found + 1] = WORLD_BUFF_KEYS[i] end
    end
    return found
end

function SW:CheckWorldBuffRisk(context)
    local wb = self:HasWorldBuffs()
    if #wb > 0 then
        NS.Print(string.format("|cffffcc33[World Buff Guard]|r %d active world buff(s) during %s — play safe!", #wb, context or "risky action"))
    end
end

-- #1028 Summon Acceptance Safety Gate
function SW:CanAutoAcceptSummon()
    if InCombatLockdown and InCombatLockdown() then return false, "in combat" end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false, "dead/ghost" end
    if GetBattlefieldStatus then
        for i = 1, 3 do
            local ok, st = pcall(GetBattlefieldStatus, i)
            if ok and NS.Readable(st) == "confirm" then return false, "BG queue pop" end
        end
    end
    return true
end

-- #1029 Auto-Accept Group Invite from Friends/Guild (opt-in, OOC)
function SW:OnPartyInvite(inviter)
    if not (VRKMageDB and VRKMageDB.autoAcceptFriendInvite) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    inviter = NS.Readable(inviter)
    if type(inviter) ~= "string" then return end
    local short = string.match(inviter, "^([^%-]+)") or inviter
    local trusted = false
    if C_FriendList and C_FriendList.IsFriend then
        local ok, f = pcall(C_FriendList.IsFriend, short)
        if ok and NS.Readable(f) == true then trusted = true end
    end
    if not trusted and IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        local okN, n = pcall(GetNumGuildMembers)
        n = okN and NS.Readable(n) or 0
        if type(n) == "number" then
            for i = 1, n do
                local ok, name = pcall(GetGuildRosterInfo, i)
                name = ok and NS.Readable(name) or nil
                if type(name) == "string" and (string.match(name, "^([^%-]+)") or name) == short then
                    trusted = true; break
                end
            end
        end
    end
    if trusted and AcceptGroup then
        pcall(AcceptGroup)
        NS.Print("|cff33ff99[Auto-Invite]|r Accepted group invite from " .. short .. ".")
    end
end

-- #1024 BG Objective Hints on Zone Entry
function SW:OnZoneChanged()
    if not IsInInstance then return end
    local ok, _, iType = pcall(IsInInstance)
    if not ok or NS.Readable(iType) ~= "pvp" then return end
    local zone = string.lower(NS.Readable(GetRealZoneText and GetRealZoneText()) or "")
    if string.find(zone, "warsong", 1, true) then
        NS.Print("|cffffcc33[WSG Tip]|r Keep Slow/Nova ready on EFC; call inc tunnels/roof!")
    elseif string.find(zone, "arathi", 1, true) then
        NS.Print("|cffffcc33[AB Tip]|r Sheep capper, R1 AE stealthers on flags!")
    elseif string.find(zone, "alterac", 1, true) then
        NS.Print("|cffffcc33[AV Tip]|r Call bunkers/towers & kite guards with Nova/CoC!")
    end
end

-- #1018 Break / AFK Return Alert Helper
function SW:NotifyBreakDone()
    if NS.Alerts and NS.Alerts.ShowToast then
        NS.Alerts:ShowToast("|cff33ff99Break ended — ready up!|r", 4)
    end
    if not (NS.UXPolishAndDevSuite and NS.UXPolishAndDevSuite:IsMuted()) then
        NS.PlaySoundKey("ready")
    end
end

-- Auto-Ask / Manual Request for Blessing of Wisdom (party Paladin helper)
local function HasWisdomBuff(buffs)
    if type(buffs) ~= "table" then return false end
    return (buffs["blessing of wisdom"] ~= nil) or (buffs["greater blessing of wisdom"] ~= nil)
end

local function IsUnitPlayerSafe(u)
    if not UnitIsUnit then return false end
    local ok, res = pcall(UnitIsUnit, u, "player")
    return ok and NS.Readable(res) == true
end

function SW:FindPartyPaladin(allowRaid)
    if not (IsInGroup and IsInGroup()) then return nil end
    local isRaid = (IsInRaid and IsInRaid()) and true or false
    if isRaid and not allowRaid then return nil end
    local pfx = isRaid and "raid" or "party"
    local maxU = isRaid and 40 or 4
    for i = 1, maxU do
        local u = pfx .. i
        local okE, exists = pcall(UnitExists, u)
        if okE and NS.Readable(exists) == true and not IsUnitPlayerSafe(u) then
            local okD, dead = pcall(UnitIsDeadOrGhost, u)
            local alive = not (okD and NS.Readable(dead) == true)
            local conn = true
            if UnitIsConnected then
                local okC, c = pcall(UnitIsConnected, u)
                if okC and NS.Readable(c) == false then conn = false end
            end
            if alive and conn then
                local okCl, _, cls = pcall(UnitClass, u)
                if okCl and NS.Readable(cls) == "PALADIN" then
                    local lvl = nil
                    if UnitLevel then
                        local okL, l = pcall(UnitLevel, u)
                        lvl = okL and NS.Readable(l) or nil
                    end
                    if not (type(lvl) == "number" and lvl > 0 and lvl < WISDOM_MIN_LEVEL) then
                        local okN, nm, realm = pcall(UnitName, u)
                        nm = okN and NS.Readable(nm) or nil
                        realm = okN and NS.Readable(realm) or nil
                        if type(nm) == "string" and nm ~= "" then
                            local full = (type(realm) == "string" and realm ~= "") and (nm .. "-" .. realm) or nm
                            return full, nm, u
                        end
                    end
                end
            end
        end
    end
    return nil
end

function SW:SendWisdomRequest(chan, targetFull, targetShort, isAuto)
    local now = GetTime()
    local isRaid = (IsInRaid and IsInRaid()) and true or false
    local effChan = (chan == "PARTY" and not isRaid) and "PARTY" or "WHISPER"
    local key = (effChan == "PARTY") and "__PARTY__" or targetFull
    local sent = false

    if effChan == "PARTY" then
        if (now - (wisdomState.lastPartyChatAsk or 0)) < 3.0 then return false end
        local pMsg = (NS.GroupAndBuffSuite and NS.GroupAndBuffSuite:FormatTemplate("bow", "party", WISDOM_MSG_PARTY)) or WISDOM_MSG_PARTY
        if SendChatMessage then
            local ok = pcall(SendChatMessage, pMsg, "PARTY")
            if ok then
                wisdomState.lastPartyChatAsk = now
                sent = true
            end
        end
        if sent then
            if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:SendPaladinBlessRequest("bow") end
            NS.Print("|cff33ff99[BoW]|r Asked party chat for Blessing of Wisdom" .. (isAuto and " (auto)." or "."))
        end
    else
        local wMsg = (NS.GroupAndBuffSuite and NS.GroupAndBuffSuite:FormatTemplate("bow", targetShort or targetFull, WISDOM_MSG_WHISPER)) or WISDOM_MSG_WHISPER
        sent = self:SafeWhisper(targetFull, wMsg)
        if sent then
            if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:SendPaladinBlessRequest("bow") end
            local raidNote = (chan == "PARTY" and isRaid) and " (raid: whispered)" or ""
            NS.Print("|cff33ff99[BoW]|r Whispered Blessing of Wisdom request to " .. tostring(targetShort or targetFull) .. (isAuto and " (auto)." or ".") .. raidNote)
        end
    end

    if sent then
        wisdomState.lastGlobalAutoAsk = now
        wisdomState.lastAskedAt[key] = now
        wisdomState.askedNoResponse[key] = true
        wisdomState.hadWisdom = false
    elseif not isAuto then
        NS.Print("|cffffaa33[BoW]|r Request rate-limited or chat unavailable — try again in a few seconds.")
    end
    return sent
end

function SW:RequestWisdom()
    if not (IsInGroup and IsInGroup()) then
        NS.Print("|cffffaa33[BoW]|r Not in a party or raid.")
        return false
    end
    local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    local buffsBlocked = NS.Core and (NS.Core.buffsRestricted or NS.Core.auraIndexRestricted)
    if not buffsBlocked and HasWisdomBuff(buffs) then
        NS.Print("|cff33ff99[BoW]|r You already have Blessing of Wisdom!")
        return false
    elseif buffsBlocked then
        NS.Print("|cffffcc33[BoW]|r Aura scan restricted — sending manual Wisdom request anyway.")
    end
    local full, short = self:FindPartyPaladin(true)
    if not full then
        NS.Print("|cffffaa33[BoW]|r No alive, connected Paladin (Lv" .. WISDOM_MIN_LEVEL .. "+) found in group.")
        return false
    end
    local chan = (VRKMageDB and VRKMageDB.askWisdomChannel == "PARTY") and "PARTY" or "WHISPER"
    return self:SendWisdomRequest(chan, full, short, false)
end

function SW:HandleWisdomCommand(arg)
    local sub, rest = string.match(arg or "", "^(%S*)%s*(.*)$")
    sub = string.lower(sub or "")
    if sub == "ignore" or sub == "unignore" or sub == "list" then
        if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:ManageBoWIgnore(sub, rest) end
    elseif sub == "on" or sub == "off" then
        if VRKMageDB then
            VRKMageDB.autoAskWisdom = (sub == "on")
            if NS.Options and NS.Options.Refresh then NS.Options:Refresh() end
        end
        wisdomState.pendingAt = 0
        NS.Print("Auto-Ask Blessing of Wisdom: " .. (sub == "on" and "|cff33ff99ON|r" or "|cffff6655OFF|r"))
    elseif sub == "whisper" or sub == "party" then
        if VRKMageDB then
            VRKMageDB.askWisdomChannel = string.upper(sub)
            if NS.Options and NS.Options.Refresh then NS.Options:Refresh() end
        end
        wisdomState.pendingAt = 0
        NS.Print("Blessing of Wisdom request channel: |cff69ccf0" .. string.upper(sub) .. "|r")
    else
        self:RequestWisdom()
    end
end

function SW:OnGroupRosterUpdate()
    if not (IsInGroup and IsInGroup()) then
        wisdomState.pendingAt = 0
        wisdomState.hadWisdom = false
        wisdomState.askedNoResponse = {}
    end
end

function SW:OnSlowTick(buffs)
    if not (VRKMageDB and VRKMageDB.autoAskWisdom) then
        wisdomState.pendingAt = 0
        return
    end
    if NS.Core and (NS.Core.buffsRestricted or NS.Core.auraIndexRestricted) then
        wisdomState.pendingAt = 0
        return
    end
    buffs = buffs or (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    if HasWisdomBuff(buffs) then
        wisdomState.hadWisdom = true
        wisdomState.pendingAt = 0
        if next(wisdomState.askedNoResponse) then
            wisdomState.askedNoResponse = {}
        end
        return
    end
    if not (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then
        wisdomState.pendingAt = 0
        return
    end
    if NS.GearPvPEcoSuite and NS.GearPvPEcoSuite:IsPvPInstance() then
        wisdomState.pendingAt = 0
        return
    end
    if (InCombatLockdown and InCombatLockdown()) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
        wisdomState.pendingAt = 0
        return
    end
    local full, short = self:FindPartyPaladin(false)
    if not full or (NS.GroupAndBuffSuite and NS.GroupAndBuffSuite:IsBoWIgnored(short or full)) then
        wisdomState.pendingAt = 0
        return
    end
    local chan = (VRKMageDB.askWisdomChannel == "PARTY") and "PARTY" or "WHISPER"
    local key = (chan == "PARTY") and "__PARTY__" or full
    local now = GetTime()
    local lastForKey = wisdomState.lastAskedAt[key] or 0
    if wisdomState.askedNoResponse[key] and (now - lastForKey) < WISDOM_RETRY_NO_BUFF_SEC then
        wisdomState.pendingAt = 0
        return
    end
    if lastForKey > 0 and (now - lastForKey) < WISDOM_REBUFF_MIN_SEC then
        wisdomState.pendingAt = 0
        return
    end
    local globalCD = wisdomState.hadWisdom and WISDOM_REBUFF_MIN_SEC or WISDOM_GLOBAL_CD_SEC
    if wisdomState.lastGlobalAutoAsk > 0 and (now - wisdomState.lastGlobalAutoAsk) < globalCD then
        wisdomState.pendingAt = 0
        return
    end
    if wisdomState.pendingAt == 0 then
        wisdomState.pendingAt = now + WISDOM_GRACE_SEC
        return
    end
    if now < wisdomState.pendingAt then return end
    wisdomState.pendingAt = 0
    self:SendWisdomRequest(chan, full, short, true)
end

function SW:Init()
    -- Wired through Core.lua
end
