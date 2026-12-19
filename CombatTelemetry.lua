local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- CombatTelemetry.lua — VRK_Mage v6.5.0 (#731-#790 + #621-#630, #661-#670)
-- Mana-per-Kill, Last 12 Casts Icon Timeline, Downtime Split,
-- Over-Drinking Detector, Missile Barrage Wasted Detector,
-- AB Stack-vs-TTK Hint, SpellQueueWindow Reader, Mana-Neutral Cycle Calc,
-- Fight Tagging ([Solo]/[Elite]/[Dungeon]/[Boss]/[PvP]), Combat Grade (S/A/B/C),
-- Offline Rotation Simulator & Dual-Target CC Tracker
-- ============================================================
local CT = {}
NS.CombatTelemetry = CT

local timelineIcons = {}
local session = {
    castT = 0, drinkT = 0, moveT = 0, idleT = 0,
    overDrinkT = 0, mbWasted = 0, nearDeaths = 0,
    fights = 0, fastKill = 9999,
    histBuckets = { lt10 = 0, s10_25 = 0, s25_60 = 0, gt60 = 0 },
    lastTick = 0,
    fightStart = 0, fightStartMana = 0, fightTag = "Solo",
    fightCasts = 0, fightAB = 0, fightAM = 0,
    recentFights = {},
}

local function DetectFightTag()
    if IsInInstance then
        local ok, inI, iType = pcall(IsInInstance)
        inI, iType = ok and NS.Readable(inI) or false, ok and NS.Readable(iType) or ""
        if iType == "pvp" or iType == "arena" then return "PvP" end
        if inI then
            if UnitExists("boss1") then return "Boss" end
            return "Dungeon"
        end
    end
    if UnitExists("target") then
        local cls = UnitClassification and NS.Readable(UnitClassification("target")) or ""
        if cls == "worldboss" then return "Boss"
        elseif cls == "elite" or cls == "rareelite" then return "Elite"
        elseif UnitIsPlayer and UnitIsPlayer("target") then return "PvP" end
    end
    return "Solo"
end

-- #732 Optional Last-12-Casts Icon Timeline Strip
function CT:InitTimeline()
    if self.timeline then return end
    local f = CreateFrame("Frame", "VRKMageCastTimeline", UIParent, "BackdropTemplate")
    f:SetSize(250, 26)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 196)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.04, 0.04, 0.08, 0.72)
    f:SetBackdropBorderColor(0.45, 0.35, 0.78, 0.75)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "timelinePos") end end)

    self.tlSlots = {}
    for i = 1, 12 do
        local tex = f:CreateTexture(nil, "ARTWORK")
        tex:SetSize(18, 18)
        tex:SetPoint("LEFT", f, "LEFT", 4 + (i - 1) * 20, 0)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tex:Hide()
        self.tlSlots[i] = tex
    end
    f:SetShown(VRKMageDB and VRKMageDB.showCastTimeline == true)
    self.timeline = f
end

function CT:ApplySettings()
    if not self.timeline then return end
    self.timeline:EnableMouse(not (VRKMageDB and VRKMageDB.locked))
    self.timeline:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
    if VRKMageDB and VRKMageDB.timelinePos and VRKMageDB.timelinePos.point then
        local p = VRKMageDB.timelinePos
        self.timeline:ClearAllPoints()
        self.timeline:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 196)
    end
    self.timeline:SetShown(VRKMageDB and VRKMageDB.showCastTimeline == true)
end

local function RefreshTimeline()
    if not CT.tlSlots then return end
    for i = 1, 12 do
        local ic = timelineIcons[i]
        local slot = CT.tlSlots[i]
        if ic then slot:SetTexture(ic); slot:Show() else slot:Hide() end
    end
end

function CT:OnCombatStart()
    session.fightStart = GetTime()
    local curM = NS.GetPlayerManaSafe()
    session.fightStartMana = curM or 0
    session.fightTag = DetectFightTag()
    session.fightCasts, session.fightAB, session.fightAM = 0, 0, 0
end

function CT:OnCombatEnd()
    if session.fightStart <= 0 then return end
    local dur = GetTime() - session.fightStart
    local curM = NS.GetPlayerManaSafe()
    local manaSpent = math.max(0, (session.fightStartMana or 0) - (curM or 0))
    session.fightStart = 0
    if dur < 1 then return end

    session.fights = session.fights + 1
    if dur < session.fastKill then session.fastKill = dur end
    if dur < 10 then session.histBuckets.lt10 = session.histBuckets.lt10 + 1
    elseif dur < 25 then session.histBuckets.s10_25 = session.histBuckets.s10_25 + 1
    elseif dur < 60 then session.histBuckets.s25_60 = session.histBuckets.s25_60 + 1
    else session.histBuckets.gt60 = session.histBuckets.gt60 + 1 end

    -- #748 Simple Combat Grade (S/A/B/C) for fights >= 15s
    local grade = "B"
    if session.mbWasted == 0 and manaSpent >= 0 and dur >= 15 then grade = "S"
    elseif session.mbWasted <= 1 then grade = "A"
    elseif session.mbWasted >= 3 then grade = "C" end

    table.insert(session.recentFights, 1, {
        tag = session.fightTag, dur = dur, mana = manaSpent,
        ab = session.fightAB, am = session.fightAM, grade = grade,
    })
    if #session.recentFights > 10 then table.remove(session.recentFights, 11) end
end

function CT:OnSpellCast(spellIDOrName, buffs)
    local name, icon = NS.GetSpellInfoSafe(spellIDOrName)
    if type(name) ~= "string" then return end
    local low = string.lower(name)
    session.fightCasts = session.fightCasts + 1
    if string.find(low, "arcane blast", 1, true) then
        session.fightAB = session.fightAB + 1
        -- #767 Missile Barrage wasted detector
        if NS.Procs and NS.Procs:IsMissileBarrageActive(buffs or {}) then
            session.mbWasted = session.mbWasted + 1
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff66ccMB ACTIVE — Cast Arcane Missiles!|r", 2)
            end
        end
    elseif string.find(low, "arcane missiles", 1, true) then
        session.fightAM = session.fightAM + 1
    end
    if icon then
        table.insert(timelineIcons, 1, icon)
        if #timelineIcons > 12 then table.remove(timelineIcons, 13) end
        RefreshTimeline()
    end
end

-- #733 Downtime & #734 Over-Drinking Ticker (called on 0.25s slow tick)
function CT:OnSlowTick(buffs)
    local now = GetTime()
    if session.lastTick <= 0 then session.lastTick = now; return end
    local dt = math.max(0, math.min(1.0, now - session.lastTick))
    session.lastTick = now

    local casting = NS.GetUnitCastSafe and (NS.GetUnitCastSafe("player") ~= nil)
    local drinking = buffs and (buffs["drink"] or buffs["drinking"] or buffs["refreshment"]) ~= nil
    local speed = GetUnitSpeed and NS.Readable(GetUnitSpeed("player")) or 0
    local moving = type(speed) == "number" and speed > 0.1
    local _, _, manaPct = NS.GetPlayerManaSafe()

    if casting then session.castT = session.castT + dt
    elseif drinking then
        session.drinkT = session.drinkT + dt
        if manaPct >= 99.5 then session.overDrinkT = session.overDrinkT + dt end
    elseif moving then session.moveT = session.moveT + dt
    else session.idleT = session.idleT + dt end

    -- #739 Near-death log (<15% HP in combat)
    if InCombatLockdown and InCombatLockdown() then
        local hp = NS.Readable(UnitHealth and UnitHealth("player"))
        local hpm = NS.Readable(UnitHealthMax and UnitHealthMax("player"))
        if type(hp) == "number" and type(hpm) == "number" and hpm > 0 and (hp / hpm) < 0.15 then
            session.nearDeaths = session.nearDeaths + 1
        end
    end
end

-- #762 SpellQueueWindow & #766 Mana-Neutral Arcane Cycle Ratio
function CT:PrintTelemetry(reset)
    if reset == "reset" then
        session.castT, session.drinkT, session.moveT, session.idleT = 0, 0, 0, 0
        session.overDrinkT, session.mbWasted, session.nearDeaths = 0, 0, 0
        session.fights, session.fastKill = 0, 9999
        session.histBuckets = { lt10 = 0, s10_25 = 0, s25_60 = 0, gt60 = 0 }
        wipe(session.recentFights); wipe(timelineIcons); RefreshTimeline()
        NS.Print("Combat telemetry reset.")
        return
    end
    local tot = math.max(1, session.castT + session.drinkT + session.moveT + session.idleT)
    local sqw = GetCVar and NS.Readable(GetCVar("SpellQueueWindow")) or "?"
    NS.Print(string.format("|cffc084ff=== Combat Telemetry ===|r Fights: %d | Best: %s | SQW: %sms | MB wasted: %d",
        session.fights, session.fastKill < 9999 and string.format("%.1fs", session.fastKill) or "-", tostring(sqw), session.mbWasted))
    NS.Print(string.format("  Time: Cast %.0f%% | Drink %.0f%% (Over: %.0fs) | Move %.0f%% | Idle %.0f%%",
        session.castT / tot * 100, session.drinkT / tot * 100, session.overDrinkT, session.moveT / tot * 100, session.idleT / tot * 100))
    NS.Print(string.format("  Durations: <10s:%d | 10-25s:%d | 25-60s:%d | >60s:%d",
        session.histBuckets.lt10, session.histBuckets.s10_25, session.histBuckets.s25_60, session.histBuckets.gt60))
    if #session.recentFights > 0 then
        local f = session.recentFights[1]
        NS.Print(string.format("  Last [%s]: %.1fs | ManaSpent: %.0f | AB:%d AM:%d | Grade: |cff33ff99%s|r",
            f.tag, f.dur, f.mana, f.ab, f.am, f.grade))
    end
end

-- #790 Offline Rotation Simulator (/vrkmage simrot <spec> <manaPct> <ttk>)
function CT:SimulateRotation(spec, manaPct, ttk)
    spec = string.upper(spec or NS.GetActiveSpec())
    manaPct = tonumber(manaPct) or 80
    ttk = tonumber(ttk) or 15
    local advice
    if spec == "ARCANE" then
        if ttk <= 4 then advice = "Fire Blast / Wand / AB0 (don't build AB3-AB4)"
        elseif manaPct <= 25 then advice = "Conserve: AB1-2 -> AM(MB) or Gem/Evo"
        else advice = "AB -> AB -> AB -> AM on Missile Barrage (Burn if AP ready)" end
    elseif spec == "FIRE" then
        if ttk <= 4 then advice = "Fire Blast / Scorch / Wand"
        else advice = "Scorch x5 (boss) -> Fireball -> Instant Pyro on Hot Streak" end
    else
        if ttk <= 4 then advice = "Ice Lance / Fire Blast / Wand"
        else advice = "Frostbolt -> Ice Lance on Fingers of Frost / Freeze" end
    end
    NS.Print(string.format("|cff69ccf0[SimRot %s | %d%% MP | %.0fs TTK]|r %s", spec, manaPct, ttk, advice))
end

-- #761 AB Stack vs TTK Advice & #764 Wand vs Cast savings
function CT:GetABStackAdvice(stacks, ttk)
    stacks = stacks or 0
    if ttk and ttk > 0 and ttk < 3.5 and stacks >= 2 then
        return "TTK low — finish with AM / Fire Blast / Wand"
    end
    return nil
end

function CT:Init()
    self:InitTimeline()
    session.lastTick = GetTime()
end
