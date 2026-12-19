local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- PvPPlaybooks.lua — Domain 8 (#411–#455)
-- All 9 Class Matchup Guides, Enemy Trinket/WotF CD Tracker, Hunter Deadzone,
-- Fear Range (<8y), BG Callout Mini-Bar, Kill Streak, Enemy Drinking,
-- KoS/Nemesis List, Auto-PvP Profile Switch, BG Queue Pop Chime
-- ============================================================
local PP = {}
NS.PvPPlaybooks = PP

-- #411–420 Class Matchup Cheat Sheets
local MATCHUPS = {
    ROGUE   = "Keep Ice Barrier up! R1 AE finds stealth! Blink Kidney/Cheap Shot! Save Ice Block for Blind+sap reset.",
    WARRIOR = "Stay 10-20y (out of melee, bait Charge). Blink stun, CS? No — Nova + FB + Ice Lance shatter. Watch Spell Reflect!",
    WARLOCK = "CS Shadow Bolt / Fear! Watch Felhunter Spell Lock & Death Coil! Decurse Tongues/Exhaustion! Sheep pet if possible.",
    PRIEST  = "Stay >8y vs Psychic Scream! CS heals/Mind Control! AI/Dampen buffer vs Dispel Magic! Don't let SW:Death break Poly.",
    HUNTER  = "HUG 5-8y DEADZONE! Blink Freezing Trap or Concussion! Watch Bestial Wrath (kite/IB) & Viper Sting (drain mana)!",
    PALADIN = "Blink Hammer of Justice! Steal/avoid Blessing of Freedom (don't Nova!). Stop casting vs Divine Shield! CS Holy Light!",
    SHAMAN  = "Wand/R1 kill Grounding Totem FIRST! Fake-cast vs Earth Shock! Watch Purge & Nature's Swiftness!",
    DRUID   = "Root? Blink! Don't spam Nova on Powershift! CS Healing Touch/Cyclone/Hibernate! Watch Innervate!",
    MAGE    = "Fake-cast CS! Save Blink for Nova/Deep Freeze! Watch enemy PoM/AP/Ice Block/Cold Snap! Spellsteal Ice Barrier!",
}

local ENEMY_CD_BUFFS = {
    ["will of the forsaken"] = 120,
    ["berserker rage"]       = 30,
    ["recklessness"]         = 1800,
    ["vanish"]               = 300,
    ["bestial wrath"]        = 120,
    ["divine shield"]        = 300,
    ["ice block"]            = 300,
    ["cold snap"]            = 600,
    ["nature's swiftness"]   = 180,
    ["barkskin"]             = 60,
}

local killStreak = 0
local lastEnemyCDWarn = {}
local recordedBGHealers = {}
local lastQueueState = {}

function PP:Init()
    -- #428 Compact BG Quick Callout Bar (shown only inside Battlegrounds!)
    if not self.bgBar then
        local f = CreateFrame("Frame", "VRKMageBGCallouts", UIParent, "BackdropTemplate")
        f:SetSize(252, 24)
        f:SetPoint("TOP", UIParent, "TOP", 0, -40)
        f:SetFrameStrata("MEDIUM")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        f:SetBackdropColor(0.06, 0.04, 0.12, 0.85)
        f:SetBackdropBorderColor(0.95, 0.45, 0.35, 0.85)
        local calls = {
            { lbl = "Inc Farm", msg = "INC FARM!" },
            { lbl = "Inc LM",   msg = "INC LM!" },
            { lbl = "Inc BS",   msg = "INC BS!" },
            { lbl = "EFC!",     msg = "ENEMY FC SPOTTED!" },
            { lbl = "Safe",     msg = "ALL CLEAR." },
        }
        for i, c in ipairs(calls) do
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(48, 18)
            b:SetPoint("LEFT", f, "LEFT", 3 + (i - 1) * 49.5, 0)
            b:SetText(c.lbl)
            b:SetScript("OnClick", function()
                local instType = nil
                if IsInInstance then
                    local okI, _, t = pcall(IsInInstance)
                    if okI then instType = NS.Readable(t) end
                end
                if instType == "pvp" then
                    pcall(SendChatMessage, c.msg, "INSTANCE_CHAT")
                elseif IsInRaid and IsInRaid() then
                    pcall(SendChatMessage, c.msg, "RAID")
                else
                    NS.Print("[BG Callout] " .. c.msg)
                end
            end)
        end
        f:Hide()
        self.bgBar = f
    end
end

function PP:PrintMatchup(cls)
    cls = string.upper(cls or "")
    if cls == "" and UnitExists("target") and UnitIsPlayer("target") then
        local _, c = UnitClass("target")
        cls = NS.Readable(c) or ""
    end
    local tip = MATCHUPS[cls]
    if not tip then
        NS.Print("Usage: /vrkmage matchup rogue|warrior|warlock|priest|hunter|paladin|shaman|druid|mage")
        return
    end
    NS.Print("|cffff6655[Matchup vs " .. cls .. "]|r " .. tip)
end

-- #452 KoS / Nemesis manager
function PP:ManageKoS(sub, name)
    if not VRKMageDB then return end
    VRKMageDB.kosList = VRKMageDB.kosList or {}
    sub = string.lower(sub or "")
    if sub == "add" and name and name ~= "" then
        VRKMageDB.kosList[string.lower(name)] = name
        NS.Print("|cffff4444Added to KoS list:|r " .. name)
    elseif sub == "remove" and name and name ~= "" then
        VRKMageDB.kosList[string.lower(name)] = nil
        NS.Print("Removed from KoS list: " .. name)
    else
        local list = {}
        for _, v in pairs(VRKMageDB.kosList) do list[#list + 1] = v end
        NS.Print("KoS List: " .. (#list > 0 and table.concat(list, ", ") or "(empty)"))
    end
end

-- #453 BG Queue pop chime
function PP:OnBattlefieldUpdate()
    if not GetBattlefieldStatus then return end
    local maxQ = GetMaxBattlefieldID and GetMaxBattlefieldID() or 3
    for i = 1, maxQ do
        local ok, status, mapName = pcall(GetBattlefieldStatus, i)
        if ok then
            status = NS.Readable(status)
            mapName = NS.Readable(mapName) or "Battleground"
            if status == "confirm" and lastQueueState[i] ~= "confirm" then
                NS.PlaySoundKey("ready")
                if NS.Alerts then NS.Alerts:ShowToast("|cffffcc33BG QUEUE POP: " .. mapName .. "!|r", 10) end
                NS.Print("|cffffcc33BG Queue Ready:|r " .. mapName)
            end
            lastQueueState[i] = status
        end
    end

    if self.bgBar and IsInInstance then
        local okI, _, instType = pcall(IsInInstance)
        self.bgBar:SetShown(okI and NS.Readable(instType) == "pvp")
    end
end

-- #430 Kill streak tracker
function PP:OnKill()
    killStreak = killStreak + 1
    if killStreak == 2 then
        NS.PlaySoundKey("ready")
        if NS.Alerts then NS.Alerts:ShowToast("|cffffcc33DOUBLE KILL!|r", 3) end
    elseif killStreak >= 3 then
        NS.PlaySoundKey("ready")
        if NS.Alerts then NS.Alerts:ShowToast(string.format("|cffff4444KILL STREAK x%d!|r", killStreak), 3) end
    end
end

function PP:OnDeath()
    killStreak = 0
end

function PP:OnTargetChanged()
    if not UnitExists("target") or not UnitIsPlayer("target") or not UnitCanAttack("player", "target") then return end
    local nm = NS.Readable(UnitName("target")) or ""
    -- #452 KoS alert
    if VRKMageDB and VRKMageDB.kosList and VRKMageDB.kosList[string.lower(nm)] then
        NS.PlaySoundKey("bell")
        if NS.Alerts then NS.Alerts:ShowToast("|cffff2222★ KoS / NEMESIS: " .. nm .. "!|r", 4) end
    end
    -- #432 Missing PvP Trinket check in BG
    local instType = nil
    if IsInInstance then
        local okI, _, t = pcall(IsInInstance)
        if okI then instType = NS.Readable(t) end
    end
    if instType == "pvp" and GetInventoryItemID then
        local t1 = NS.Readable(GetInventoryItemID("player", 13))
        local t2 = NS.Readable(GetInventoryItemID("player", 14))
        if not t1 or not t2 then
            NS.Print("|cffffcc33PvP Reminder:|r Check that your PvP Trinket (Insignia) is equipped!")
        end
    end
end

function PP:EvaluatePvPAlerts(buffs, debuffs)
    local now = GetTime()
    -- #448 Mana Drain Warning
    if debuffs and (debuffs["viper sting"] or debuffs["drain mana"]) then
        return "|cffff33ffMANA DRAIN ACTIVE — REMOVE / KITE / IB!|r", 1.0, 0.25, 0.95
    end
    -- #438 High priority Curse of Tongues / Exhaustion in PvP
    if debuffs and (debuffs["curse of tongues"] or debuffs["curse of exhaustion"]) then
        return "|cffff44ffPvP CURSE! SELF-DECURSE NOW!|r", 1.0, 0.30, 1.0
    end

    if not UnitExists("target") or not UnitIsPlayer("target") or not UnitCanAttack("player", "target") or UnitIsDead("target") then
        return nil
    end

    local _, cls = UnitClass("target")
    cls = NS.Readable(cls) or ""
    local close10 = CheckInteractDistance and NS.Readable(CheckInteractDistance("target", 3)) == true

    -- #423 Hunter Deadzone & #424 Priest/Warrior Fear Range
    if cls == "HUNTER" and close10 then
        return "|cff33ff99HUNTER DEADZONE (<=10y) — STAY CLOSE!|r", 0.25, 1.0, 0.55
    elseif (cls == "PRIEST" or cls == "WARRIOR") and close10 then
        return "|cffff7722FEAR RANGE (<10y) — BLINK / KITE!|r", 1.0, 0.45, 0.15
    end

    -- #441 Enemy Drinking alert & #421 Enemy CD Buffs
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HELPFUL")
            if not ok or not a then break end
            local n = NS.Readable(a.name)
            if type(n) == "string" then
                local low = string.lower(n)
                if low == "drink" or low == "refreshment" then
                    return "|cff33ddffENEMY DRINKING — INTERRUPT!|r", 0.20, 0.88, 1.0
                end
                local cd = ENEMY_CD_BUFFS[low]
                if cd then
                    local tName = NS.Readable(UnitName("target")) or "Enemy"
                    local key = tName .. ":" .. low
                    if not lastEnemyCDWarn[key] or (now - lastEnemyCDWarn[key]) >= 15 then
                        lastEnemyCDWarn[key] = now
                        NS.Print(string.format("|cffffaa33[PvP CD]|r %s used |cffffffff%s|r (~%dm CD)", tName, n, math.floor(cd / 60)))
                    end
                end
            end
        end
    end
    return nil
end

-- #451 Auto-switch PvP notice when entering BG
function PP:OnZoneChanged()
    if IsInInstance then
        local ok, inInst, instType = pcall(IsInInstance)
        if ok and NS.Readable(inInst) == true and NS.Readable(instType) == "pvp" then
            if self.bgBar then self.bgBar:Show() end
            NS.Print("|cffff6655[PvP Mode]|r Entered Battleground — check Ice Barrier, Mana Gem & PvP Trinket!")
        else
            if self.bgBar then self.bgBar:Hide() end
        end
    end
end
