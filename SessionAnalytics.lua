local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- SessionAnalytics.lua — VRK_Mage v6.7.0 (#971–#990)
-- #971 Daily Playtime & Combat Time Tracker (30-day rolling)
-- #972 Per-Zone Kill & Time Ledger
-- #973 Gold-Per-Hour Rolling Tracker & Peak G/hr
-- #974 Loot Quality Breakdown Counter (Poor..Epic)
-- #975 Personal Best Kill Time by Classification (Solo/Elite/Boss)
-- #976 Consumable Burn Rate Tracker
-- #977 Polymorph Break Rate & Reason Stat
-- #978 Counterspell Hit/Streak Tracker
-- #979 Decurse Response Counter & Dungeon Peak
-- #980 Scroll Decipher Efficiency Stats
-- #981 Portal Service Revenue Ledger
-- #982 Repair Cost Lifetime & Session Ledger
-- #983 Death Cause Breakdown by Zone & Level
-- #984 XP-Per-Level Duration History
-- #985 Spell Cast Frequency Top-10
-- #986 Proc Utilization Rate Tracker
-- #987 Vendor Junk Revenue Logger
-- #988 Weekly Rollup Summary (last 7 days)
-- #989 Analytics Snapshot Pruner & Compact Text Export
-- #990 /vrkmage stats, weekly, topcasts, resetsession + report modal
-- ============================================================
local SA = {}
NS.SessionAnalytics = SA

local sessionStartT = GetTime()
local lastTickT = 0
local lastMoney = nil
local merchantOpen = false
local merchantStartMoney = 0
local lastPortalAt = 0
local fightStartT = 0
local fightClass = "Solo"
local levelStartT = GetTime()
local levelDeaths = 0
local curRunDecurses = 0
local lastCSAttemptAt = 0

local session = {
    kills = 0, deaths = 0, decurses = 0,
    polyCasts = 0, polyBreaks = 0, polyClean = 0,
    csCasts = 0, csHits = 0, csStreak = 0, csBestStreak = 0,
    portals = 0, portalTips = 0, repairSpent = 0, vendorGained = 0,
    goldStart = 0, goldPeakGPH = 0,
    loot = { poor = 0, common = 0, uncommon = 0, rare = 0, epic = 0 },
    consumables = { gem = 0, pot = 0, hs = 0, drink = 0, oil = 0, flask = 0 },
    casts = {},
    procsSeen = {},
    procsUsed = {},
}

local function TodayKey()
    return (date and date("%Y-%m-%d")) or "today"
end

local function EnsureDB()
    if type(VRKMageDB) ~= "table" then return nil end
    VRKMageDB.analytics = type(VRKMageDB.analytics) == "table" and VRKMageDB.analytics or {}
    local db = VRKMageDB.analytics
    db.daily = type(db.daily) == "table" and db.daily or {}
    db.zones = type(db.zones) == "table" and db.zones or {}
    db.bestKills = type(db.bestKills) == "table" and db.bestKills or {}
    db.deaths = type(db.deaths) == "table" and db.deaths or {}
    db.levelTimes = type(db.levelTimes) == "table" and db.levelTimes or {}
    db.lifetime = type(db.lifetime) == "table" and db.lifetime or {
        repairCopper = 0, vendorCopper = 0, portals = 0, portalTipsCopper = 0,
        decurses = 0, peakRunDecurses = 0,
    }
    local tk = TodayKey()
    db.daily[tk] = type(db.daily[tk]) == "table" and db.daily[tk] or {
        playSec = 0, combatSec = 0, kills = 0, deaths = 0, netCopper = 0, portals = 0,
    }
    return db
end

local function FormatGold(c)
    local neg = c < 0
    c = math.floor(math.abs(c or 0))
    local g = math.floor(c / 10000)
    local s = math.floor((c % 10000) / 100)
    local out = g > 0 and string.format("%dg %ds", g, s) or string.format("%ds", s)
    return neg and ("-" .. out) or out
end

-- #971 & #972 Daily Playtime, Combat Time & Per-Zone Time
function SA:OnSlowTick()
    local now = GetTime()
    if lastTickT <= 0 then lastTickT = now; return end
    local dt = math.max(0, math.min(2.0, now - lastTickT))
    lastTickT = now
    local db = EnsureDB()
    if not db then return end
    local d = db.daily[TodayKey()]
    d.playSec = d.playSec + dt
    local inC = InCombatLockdown and InCombatLockdown()
    if inC then d.combatSec = d.combatSec + dt end
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or ""
    if zone ~= "" then
        local z = db.zones[zone]
        if not z then z = { timeSec = 0, kills = 0, deaths = 0 }; db.zones[zone] = z end
        z.timeSec = z.timeSec + dt
    end
end

-- #973 Gold-Per-Hour & #982 Repair / #987 Vendor tracking
function SA:OnMoneyChanged()
    local cur = NS.Readable(GetMoney and GetMoney())
    if type(cur) ~= "number" then return end
    if lastMoney == nil then
        lastMoney = cur
        if session.goldStart == 0 then session.goldStart = cur end
        return
    end
    local delta = cur - lastMoney
    lastMoney = cur
    local db = EnsureDB()
    if db then
        db.daily[TodayKey()].netCopper = db.daily[TodayKey()].netCopper + delta
    end
    local elapsedH = math.max(1 / 60, (GetTime() - sessionStartT) / 3600)
    local gph = ((cur - session.goldStart) / 10000) / elapsedH
    if gph > session.goldPeakGPH then session.goldPeakGPH = gph end
end

function SA:OnMerchantShow()
    merchantOpen = true
    merchantStartMoney = NS.Readable(GetMoney and GetMoney()) or 0
end

function SA:OnMerchantClosed()
    if not merchantOpen then return end
    merchantOpen = false
    local nowG = NS.Readable(GetMoney and GetMoney()) or merchantStartMoney
    local diff = nowG - merchantStartMoney
    local db = EnsureDB()
    if diff < 0 then
        local spent = -diff
        session.repairSpent = session.repairSpent + spent
        if db then db.lifetime.repairCopper = db.lifetime.repairCopper + spent end
    elseif diff > 0 then
        session.vendorGained = session.vendorGained + diff
        if db then db.lifetime.vendorCopper = db.lifetime.vendorCopper + diff end
    end
end

-- #974 Loot Quality Breakdown
function SA:OnLootMessage(msg)
    msg = NS.Readable(msg)
    if type(msg) ~= "string" then return end
    local link = string.match(msg, "(|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r)")
    if not link then return end
    if not string.find(msg, "You receive loot", 1, true) and not string.find(msg, "You won", 1, true) then return end
    local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not infoFn then return end
    local ok, _, _, q = pcall(infoFn, link)
    q = ok and NS.Readable(q) or nil
    if q == 0 then session.loot.poor = session.loot.poor + 1
    elseif q == 1 then session.loot.common = session.loot.common + 1
    elseif q == 2 then session.loot.uncommon = session.loot.uncommon + 1
    elseif q == 3 then session.loot.rare = session.loot.rare + 1
    elseif q == 4 then session.loot.epic = session.loot.epic + 1 end
end

-- #975 Personal Best Kill Time by Classification
function SA:OnCombatStart()
    fightStartT = GetTime()
    fightClass = "Solo"
    if UnitExists("boss1") then
        fightClass = "Boss"
    elseif UnitExists("target") then
        local cls = UnitClassification and NS.Readable(UnitClassification("target")) or ""
        if cls == "worldboss" then fightClass = "Boss"
        elseif cls == "elite" or cls == "rareelite" then fightClass = "Elite" end
    end
end

function SA:OnCombatEnd()
    if fightStartT <= 0 then return end
    local dur = GetTime() - fightStartT
    fightStartT = 0
    if dur < 1.2 then return end
    local db = EnsureDB()
    if db then
        local cur = db.bestKills[fightClass]
        if not cur or dur < cur then
            db.bestKills[fightClass] = math.floor(dur * 10 + 0.5) / 10
        end
    end
end

function SA:OnKill()
    session.kills = session.kills + 1
    local db = EnsureDB()
    if not db then return end
    db.daily[TodayKey()].kills = db.daily[TodayKey()].kills + 1
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or ""
    if zone ~= "" then
        db.zones[zone] = db.zones[zone] or { timeSec = 0, kills = 0, deaths = 0 }
        db.zones[zone].kills = db.zones[zone].kills + 1
    end
end

-- #976 Consumables, #977 Poly, #978 CS, #979 Decurse, #981 Portals, #985 Casts
function SA:OnSpellCast(spellName, buffs)
    if type(spellName) ~= "string" or spellName == "" then return end
    session.casts[spellName] = (session.casts[spellName] or 0) + 1
    local low = string.lower(spellName)
    if string.find(low, "polymorph", 1, true) then
        session.polyCasts = session.polyCasts + 1
    elseif string.find(low, "counterspell", 1, true) then
        session.csCasts = session.csCasts + 1
        lastCSAttemptAt = GetTime()
    elseif string.find(low, "remove lesser curse", 1, true) then
        session.decurses = session.decurses + 1
        curRunDecurses = curRunDecurses + 1
        local db = EnsureDB()
        if db then
            db.lifetime.decurses = db.lifetime.decurses + 1
            if curRunDecurses > db.lifetime.peakRunDecurses then
                db.lifetime.peakRunDecurses = curRunDecurses
            end
        end
    elseif string.find(low, "portal:", 1, true) then
        session.portals = session.portals + 1
        lastPortalAt = GetTime()
        local db = EnsureDB()
        if db then
            db.lifetime.portals = db.lifetime.portals + 1
            db.daily[TodayKey()].portals = db.daily[TodayKey()].portals + 1
        end
    elseif string.find(low, "replenish mana", 1, true) or string.find(low, "mana emerald", 1, true)
        or string.find(low, "mana ruby", 1, true) or string.find(low, "mana citrine", 1, true)
        or string.find(low, "mana jade", 1, true) or string.find(low, "mana agate", 1, true) then
        session.consumables.gem = session.consumables.gem + 1
    elseif string.find(low, "mana potion", 1, true) or string.find(low, "restore mana", 1, true) then
        session.consumables.pot = session.consumables.pot + 1
    elseif string.find(low, "healthstone", 1, true) then
        session.consumables.hs = session.consumables.hs + 1
    elseif string.find(low, "drink", 1, true) or string.find(low, "refreshment", 1, true) then
        session.consumables.drink = session.consumables.drink + 1
    elseif string.find(low, "wizard oil", 1, true) or string.find(low, "mana oil", 1, true) then
        session.consumables.oil = session.consumables.oil + 1
    elseif string.find(low, "flask of", 1, true) then
        session.consumables.flask = session.consumables.flask + 1
    end

    -- #986 Proc utilization consumption
    if buffs then
        if string.find(low, "arcane missiles", 1, true) and buffs["missile barrage"] then
            session.procsUsed["Missile Barrage"] = (session.procsUsed["Missile Barrage"] or 0) + 1
        elseif string.find(low, "pyroblast", 1, true) and (buffs["hot streak"] or buffs["instant pyroblast"]) then
            session.procsUsed["Hot Streak"] = (session.procsUsed["Hot Streak"] or 0) + 1
        elseif string.find(low, "ice lance", 1, true) and buffs["fingers of frost"] then
            session.procsUsed["Fingers of Frost"] = (session.procsUsed["Fingers of Frost"] or 0) + 1
        elseif (string.find(low, "fireball", 1, true) or string.find(low, "frostfire bolt", 1, true)) and buffs["brain freeze"] then
            session.procsUsed["Brain Freeze"] = (session.procsUsed["Brain Freeze"] or 0) + 1
        elseif buffs["clearcasting"] then
            session.procsUsed["Clearcasting"] = (session.procsUsed["Clearcasting"] or 0) + 1
        end
    end
end

function SA:OnProcSeen(procName)
    if type(procName) ~= "string" then return end
    session.procsSeen[procName] = (session.procsSeen[procName] or 0) + 1
end

function SA:OnPolymorphEnded(brokeEarly)
    if brokeEarly then session.polyBreaks = session.polyBreaks + 1
    else session.polyClean = session.polyClean + 1 end
end

function SA:OnCounterspellHit()
    session.csHits = session.csHits + 1
    session.csStreak = session.csStreak + 1
    if session.csStreak > session.csBestStreak then session.csBestStreak = session.csStreak end
end

function SA:OnEnterInstance()
    curRunDecurses = 0
end

function SA:OnPortalTip(copper)
    if type(copper) ~= "number" or copper <= 0 then return end
    if (GetTime() - lastPortalAt) <= 180 then
        session.portalTips = session.portalTips + copper
        local db = EnsureDB()
        if db then db.lifetime.portalTipsCopper = db.lifetime.portalTipsCopper + copper end
    end
end

-- #983 Death Cause Breakdown & #984 XP-Per-Level Duration
function SA:OnDeath()
    session.deaths = session.deaths + 1
    levelDeaths = levelDeaths + 1
    local db = EnsureDB()
    if not db then return end
    db.daily[TodayKey()].deaths = db.daily[TodayKey()].deaths + 1
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "Unknown"
    db.zones[zone] = db.zones[zone] or { timeSec = 0, kills = 0, deaths = 0 }
    db.zones[zone].deaths = db.zones[zone].deaths + 1
    local lvl = NS.Readable(UnitLevel and UnitLevel("player")) or 1
    local src = (UnitExists("target") and UnitCanAttack("player", "target") and NS.Readable(UnitName("target"))) or "Unknown"
    table.insert(db.deaths, 1, { t = TodayKey(), zone = zone, level = lvl, src = src })
    while #db.deaths > 20 do table.remove(db.deaths, 21) end
end

function SA:OnLevelUp(newLvl)
    local db = EnsureDB()
    if not db then return end
    local durM = math.max(1, math.floor((GetTime() - levelStartT) / 60 + 0.5))
    newLvl = tonumber(NS.Readable(newLvl)) or (NS.Readable(UnitLevel and UnitLevel("player")) or 1)
    db.levelTimes[newLvl] = { mins = durM, deaths = levelDeaths, day = TodayKey() }
    levelStartT = GetTime()
    levelDeaths = 0
end

-- #989 Pruner (keeps daily to 30 days, zones to 40)
function SA:Prune()
    local db = EnsureDB()
    if not db then return end
    local keys = {}
    for k in pairs(db.daily) do keys[#keys + 1] = k end
    table.sort(keys)
    while #keys > 30 do
        local old = table.remove(keys, 1)
        db.daily[old] = nil
    end
    local zCount = 0
    for _ in pairs(db.zones) do zCount = zCount + 1 end
    if zCount > 40 then
        local zList = {}
        for k, v in pairs(db.zones) do zList[#zList + 1] = { k = k, t = v.timeSec or 0 } end
        table.sort(zList, function(a, b) return a.t < b.t end)
        for i = 1, (zCount - 40) do db.zones[zList[i].k] = nil end
    end
end

-- #980 Scroll Efficiency Helper (reads VRKMageDB.scrollStats)
local function GetScrollSummary()
    local st = VRKMageDB and VRKMageDB.scrollStats
    if type(st) ~= "table" then return "0 ok / 0 sheep" end
    local ok, sh = st.ok or 0, st.sheep or 0
    local tot = ok + sh
    local pct = tot > 0 and (ok / tot * 100) or 0
    return string.format("%d/%d ok (%.0f%%) streak:%d", ok, tot, pct, st.bestStreak or 0)
end

-- #988 Weekly Rollup (last 7 entries)
function SA:PrintWeekly()
    local db = EnsureDB()
    if not db then return end
    local keys = {}
    for k in pairs(db.daily) do keys[#keys + 1] = k end
    table.sort(keys)
    local startIdx = math.max(1, #keys - 6)
    local playS, combatS, kills, deaths, netC, ports = 0, 0, 0, 0, 0, 0
    for i = startIdx, #keys do
        local d = db.daily[keys[i]]
        if d then
            playS = playS + (d.playSec or 0)
            combatS = combatS + (d.combatSec or 0)
            kills = kills + (d.kills or 0)
            deaths = deaths + (d.deaths or 0)
            netC = netC + (d.netCopper or 0)
            ports = ports + (d.portals or 0)
        end
    end
    NS.Print(string.format("|cffc084ff=== 7-Day Rollup (%d day(s)) ===|r Play: %.1fh (Combat: %.1fh) | Kills: %d | Deaths: %d | Net: %s | Portals: %d",
        (#keys - startIdx + 1), playS / 3600, combatS / 3600, kills, deaths, FormatGold(netC), ports))
end

-- #985 Top-10 Casts
function SA:PrintTopCasts()
    local rows, tot = {}, 0
    for k, v in pairs(session.casts) do
        tot = tot + v
        rows[#rows + 1] = { name = k, cnt = v }
    end
    table.sort(rows, function(a, b) return a.cnt > b.cnt end)
    NS.Print(string.format("|cff69ccf0=== Top Casts (Session: %d) ===|r", tot))
    if #rows == 0 then NS.Print("  No casts recorded yet."); return end
    for i = 1, math.min(10, #rows) do
        local r = rows[i]
        NS.Print(string.format("  %2d. %-22s %4d (%.0f%%)", i, r.name, r.cnt, (r.cnt / math.max(1, tot)) * 100))
    end
end

-- #989 Export String
function SA:BuildExportSummary()
    local db = EnsureDB()
    local curM = NS.Readable(GetMoney and GetMoney()) or session.goldStart
    local elapsedH = math.max(1 / 60, (GetTime() - sessionStartT) / 3600)
    local gph = ((curM - session.goldStart) / 10000) / elapsedH
    local lines = {
        "VRK_Mage Session Analytics v" .. NS.GetAddonVersion(),
        string.format("Kills: %d | Deaths: %d | Decurses: %d | Portals: %d (Tips: %s)", session.kills, session.deaths, session.decurses, session.portals, FormatGold(session.portalTips)),
        string.format("Poly: %d casts, %d breaks | CS: %d/%d hits (best streak %d)", session.polyCasts, session.polyBreaks, session.csHits, session.csCasts, session.csBestStreak),
        string.format("Gold/hr: %.1fg (peak %.1fg) | Repair: %s | Vendor: %s", gph, session.goldPeakGPH, FormatGold(session.repairSpent), FormatGold(session.vendorGained)),
        string.format("Loot: Gray:%d W:%d G:%d B:%d E:%d", session.loot.poor, session.loot.common, session.loot.uncommon, session.loot.rare, session.loot.epic),
        "Scrolls: " .. GetScrollSummary(),
    }
    if db and db.bestKills then
        lines[#lines + 1] = string.format("Best Kills — Solo:%s Elite:%s Boss:%s",
            tostring(db.bestKills.Solo or "-"), tostring(db.bestKills.Elite or "-"), tostring(db.bestKills.Boss or "-"))
    end
    return table.concat(lines, "\n")
end

-- #990 Commands & Reset
function SA:PrintStats()
    local curM = NS.Readable(GetMoney and GetMoney()) or session.goldStart
    local elapsedH = math.max(1 / 60, (GetTime() - sessionStartT) / 3600)
    local gph = ((curM - session.goldStart) / 10000) / elapsedH
    local polyTot = session.polyBreaks + session.polyClean
    local polyPct = polyTot > 0 and (session.polyBreaks / polyTot * 100) or 0
    local csPct = session.csCasts > 0 and (session.csHits / session.csCasts * 100) or 0
    NS.Print(string.format("|cffc084ff=== Session Analytics (%.0fm) ===|r Kills:%d | Deaths:%d | G/hr:%.1fg (Peak %.1fg)",
        elapsedH * 60, session.kills, session.deaths, gph, session.goldPeakGPH))
    NS.Print(string.format("  Poly: %d (%.0f%% broke) | CS: %d/%d (%.0f%%, streak %d) | Decurses: %d",
        session.polyCasts, polyPct, session.csHits, session.csCasts, csPct, session.csBestStreak, session.decurses))
    NS.Print(string.format("  Loot: G:%d B:%d E:%d | Repair:%s | Vendor:%s | Portals:%d (%s tips)",
        session.loot.uncommon, session.loot.rare, session.loot.epic,
        FormatGold(session.repairSpent), FormatGold(session.vendorGained), session.portals, FormatGold(session.portalTips)))
    NS.Print("  Consumables: Gem:" .. session.consumables.gem .. " Pot:" .. session.consumables.pot .. " HS:" .. session.consumables.hs .. " Oil:" .. session.consumables.oil)
    NS.Print("  Scrolls: " .. GetScrollSummary())
    local db = EnsureDB()
    if db and (db.bestKills.Solo or db.bestKills.Elite or db.bestKills.Boss) then
        NS.Print(string.format("  Best Kills: Solo:%ss | Elite:%ss | Boss:%ss",
            tostring(db.bestKills.Solo or "-"), tostring(db.bestKills.Elite or "-"), tostring(db.bestKills.Boss or "-")))
    end
end

function SA:ResetSession()
    sessionStartT = GetTime()
    session.kills, session.deaths, session.decurses = 0, 0, 0
    session.polyCasts, session.polyBreaks, session.polyClean = 0, 0, 0
    session.csCasts, session.csHits, session.csStreak, session.csBestStreak = 0, 0, 0, 0
    session.portals, session.portalTips, session.repairSpent, session.vendorGained = 0, 0, 0, 0
    session.goldStart = NS.Readable(GetMoney and GetMoney()) or 0
    session.goldPeakGPH = 0
    session.loot = { poor = 0, common = 0, uncommon = 0, rare = 0, epic = 0 }
    session.consumables = { gem = 0, pot = 0, hs = 0, drink = 0, oil = 0, flask = 0 }
    wipe(session.casts); wipe(session.procsSeen); wipe(session.procsUsed)
    NS.Print("|cff33ff99Session analytics reset.|r")
end

function SA:Init()
    EnsureDB()
    self:Prune()
    sessionStartT = GetTime()
    lastTickT = sessionStartT
    local m = NS.Readable(GetMoney and GetMoney()) or 0
    lastMoney = m
    session.goldStart = m
    levelStartT = sessionStartT
end
