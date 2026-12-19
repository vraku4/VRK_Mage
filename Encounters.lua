local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- Encounters.lua — Domains 6 & 7 (#331–#410)
-- Dungeon & Raid Boss Tips, Nefarian/Geddon/Vael/Chromaggus/Sapphiron/KT Alerts,
-- Multi-Mage Sync Comms (VRKM), Break Timer, World Buffs, Chronoboon,
-- Instance Lockout (5/hr), Portal Queue, Readiness Score, Raid Evening Log
-- ============================================================
local ENC = {}
NS.Encounters = ENC

-- #331–356 Boss Tip Cards
local BOSS_TIPS = {
    ["arcanist doan"]             = "Kick Arcane Explosion! LoS Detonation behind pillars!",
    ["high inquisitor whitemane"] = "Kick Deep Sleep & Heal immediately! Watch for Mograine rez!",
    ["twilight lord kelris"]      = "Kick Mind Blast! Use Dampen Magic!",
    ["arugal"]                    = "LoS Voidbolts around corners! Sheep MC'd ally!",
    ["edwin vancleef"]            = "Sheep adds on spawn! Stay at max range!",
    ["archaedas"]                 = "AoE awakened earthern adds, save Blink for stun!",
    ["mekgineer thermaplugg"]     = "Hit buttons / Fire Blast bombs, save mana!",
    ["shade of eranikus"]         = "Watch Deep Slumber on tank — keep distance & Ice Barrier!",
    ["princess theradras"]        = "Kite fear/farts at 30y, Dampen Magic helps!",
    ["darkmaster gandling"]       = "If teleported to room: Frost Nova -> AE / clear skeletons!",
    ["baron rivendare"]           = "AoE skeletons fast (Blizzard/CoC/AE)! Keep Ice Barrier up!",
    ["baron geddon"]              = "LIVING BOMB -> RUN AWAY FROM RAID! Decurse Ignite Mana!",
    ["lucifron"]                  = "DECURSE PRIORITY! Tank & Healers FIRST!",
    ["shazzrah"]                  = "Blink out of Arcane Explosion! Decurse Shazzrah's Curse!",
    ["ragnaros"]                  = "Boss FIRE IMMUNE! Swap Frost/Arcane + Fire Resist gear!",
    ["vaelastrasz the corrupt"]   = "Burning Adrenaline -> instant casts! Run out before explode!",
    ["chromaggus"]                = "Decurse Brood Affliction: Bronze/Black/etc.! LoS Time Lapse!",
    ["nefarian"]                  = "WATCH MAGE CLASS CALL (random Polymorphs — move away/IB)!",
    ["hakkar"]                    = "Watch Corrupted Blood & Mind Control (Sheep MC target!)",
    ["sapphiron"]                 = "FROST IMMUNE! Use Ice Block / Frost Ward / Frost Resist!",
    ["kel'thuzad"]                = "Kick Frostbolt Volley! Spread 10y for Detonate Mana!",
    ["emperor thaurissan"]        = "Focus/Kick Moira's Heal! Sheep guards if needed!",
    ["highlord omokk"]            = "Max range vs knockback!",
    ["general drakkisath"]        = "Use Dampen Magic! Conflagrate -> kite/IB!",
    ["imol'thar"]                 = "Stay spread vs mana burn & portals!",
}

local SHEEP_PRIO_MOBS = {
    "chaplain", "priest", "acolyte", "necromancer", "pyromancer", "magus",
    "sorcerer", "witch doctor", "conjurer", "oracle", "mystic", "mender",
}

local WORLD_BUFFS = {
    { key = "rallying cry of the dragonslayer", short = "ONY/NEF" },
    { key = "songflower serenade",              short = "SF" },
    { key = "warchief's blessing",              short = "WCB" },
    { key = "spirit of zandalar",               short = "ZG" },
    { key = "fengus' ferocity",                 short = "DMT" },
    { key = "slip'kik's savvy",                 short = "DMT-C" },
    { key = "mol'dar's moxie",                  short = "DMT-S" },
}

local lastTipGUID = nil
local lastMilestoneGUID = nil
local lastMilestoneStep = 100
local lastClassCallWarn = 0
local breakEndTime = 0
local stratTimerEnd = 0
local portalQueue = {}
local mageRoster = {}
local raidStats = { fights = 0, wipes = 0, kicks = 0, decurses = 0, startTime = 0 }
local lastBossPullStart = 0
local lastBossName = nil
local buffUpSamples = { total = 0, armor = 0, ai = 0, barrier = 0 }
local sessionStartAt = GetTime()
local bioWarned = false

function ENC:Init()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, "VRKM")
    end
    raidStats.startTime = GetTime()

    -- #396 Break Timer Bar
    if not self.breakBar then
        local bb = CreateFrame("StatusBar", "VRKMageBreakBar", UIParent, "BackdropTemplate")
        bb:SetSize(200, 18)
        bb:SetPoint("CENTER", UIParent, "CENTER", 0, 238)
        bb:SetFrameStrata("HIGH")
        bb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        bb:SetStatusBarColor(1.0, 0.85, 0.25, 0.95)
        bb:SetMinMaxValues(0, 1)
        bb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        bb:SetBackdropColor(0.08, 0.06, 0.02, 0.92)
        local t = bb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t:SetPoint("CENTER"); bb.text = t
        bb:Hide()
        self.breakBar = bb
    end

    -- #347 Live Stratholme 45m Timed Run Mini-Bar
    if not self.stratBar then
        local sb = CreateFrame("StatusBar", "VRKMageStratBar", UIParent, "BackdropTemplate")
        sb:SetSize(180, 15)
        sb:SetPoint("TOP", UIParent, "TOP", 0, -68)
        sb:SetFrameStrata("MEDIUM")
        sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        sb:SetStatusBarColor(0.35, 0.80, 1.0, 0.92)
        sb:SetMinMaxValues(0, 45 * 60)
        sb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        sb:SetBackdropColor(0.04, 0.06, 0.12, 0.88)
        local st = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        st:SetPoint("CENTER"); st:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE"); sb.text = st
        sb:Hide()
        self.stratBar = sb
    end

    -- #363 Compact Party Mana Users Overview Mini-Bar
    if not self.partyManaFrame then
        local pf = CreateFrame("Frame", "VRKMagePartyManaBar", UIParent, "BackdropTemplate")
        pf:SetSize(150, 74)
        pf:SetPoint("LEFT", UIParent, "LEFT", 16, 40)
        pf:SetFrameStrata("MEDIUM")
        pf:SetMovable(true); pf:EnableMouse(false); pf:RegisterForDrag("LeftButton"); pf:SetClampedToScreen(true)
        pf:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        pf:SetBackdropColor(0.04, 0.05, 0.11, 0.80)
        pf:SetBackdropBorderColor(0.32, 0.65, 1.0, 0.78)
        pf:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
        pf:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "partyManaPos") end end)
        self.pmBars = {}
        for i = 1, 4 do
            local sb = CreateFrame("StatusBar", nil, pf)
            sb:SetSize(138, 13)
            sb:SetPoint("TOPLEFT", 6, -7 - (i - 1) * 16)
            sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
            sb:SetStatusBarColor(0.28, 0.68, 1.0, 0.90)
            sb:SetMinMaxValues(0, 1)
            local lbl = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("LEFT", 4, 0); lbl:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
            local pct = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            pct:SetPoint("RIGHT", -4, 0); pct:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
            sb.lbl, sb.pct = lbl, pct
            sb:Hide()
            self.pmBars[i] = sb
        end
        pf:Hide()
        self.partyManaFrame = pf
    end
end

function ENC:ApplySettings()
    if not self.partyManaFrame or not VRKMageDB then return end
    self.partyManaFrame:SetScale(VRKMageDB.scale or 1.0)
    self.partyManaFrame:EnableMouse(not VRKMageDB.locked)
    if VRKMageDB.partyManaPos and VRKMageDB.partyManaPos.point then
        local p = VRKMageDB.partyManaPos
        self.partyManaFrame:ClearAllPoints()
        self.partyManaFrame:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 16, p.y or 40)
    end
    if not VRKMageDB.locked then
        self.partyManaFrame:Show()
        self.pmBars[1]:SetValue(0.8); self.pmBars[1].lbl:SetText("Party Mana (Drag)"); self.pmBars[1].pct:SetText("80%"); self.pmBars[1]:Show()
    elseif not VRKMageDB.showPartyMana then
        self.partyManaFrame:Hide()
    end
end

-- #377/#380 Broadcast raid Mage assignment via VRKM comms + chat
function ENC:BroadcastAssignment(text)
    if not text or text == "" then NS.Print("Usage: /vrkmage assign <e.g. G1-2 Decurse | Moon=Vraku>"); return end
    if IsInGroup and IsInGroup() then
        local ch = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
        pcall(SendChatMessage, "[VRK Mage Assign] " .. text, ch)
        if C_ChatInfo and C_ChatInfo.SendAddonMessage then
            pcall(C_ChatInfo.SendAddonMessage, "VRKM", "ASG:" .. text, ch)
        end
    else
        NS.Print("[Assign] " .. text)
    end
end

-- #375 Instance Lockout Counter (max 5/hour!)
function ENC:RecordInstanceEnter(zoneName)
    if not VRKMageDB or not zoneName then return end
    VRKMageDB.instanceLog = VRKMageDB.instanceLog or {}
    local now = time and time() or 0
    -- Prune > 3600s
    local keep = {}
    for i = 1, #VRKMageDB.instanceLog do
        local e = VRKMageDB.instanceLog[i]
        if type(e) == "table" and (now - (e.t or 0)) < 3600 then
            keep[#keep + 1] = e
        end
    end
    keep[#keep + 1] = { z = zoneName, t = now }
    VRKMageDB.instanceLog = keep
    if #keep >= 4 then
        NS.Print(string.format("|cffffaa33Instance Lockout Warning:|r %d / 5 instances entered in the last hour!", #keep))
    end
    if string.find(string.lower(zoneName), "stratholme", 1, true) and stratTimerEnd <= GetTime() then
        stratTimerEnd = GetTime() + (45 * 60)
        NS.Print("|cff55ccffStratholme 45m Baron Timer started!|r")
    end
end

-- #396 Break timer
function ENC:StartBreakTimer(minutes, broadcast)
    minutes = tonumber(minutes) or 5
    if minutes <= 0 then breakEndTime = 0; if self.breakBar then self.breakBar:Hide() end; return end
    self.breakDur = minutes * 60
    breakEndTime = GetTime() + self.breakDur
    if self.breakBar then self.breakBar:Show() end
    NS.Print(string.format("Break timer started: |cffffcc33%.0fm|r", minutes))
    if broadcast and IsInGroup and IsInGroup() then
        local ch = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
        pcall(SendChatMessage, string.format("[VRK Mage] Break timer: %.0f minutes!", minutes), ch)
        if C_ChatInfo and C_ChatInfo.SendAddonMessage then
            pcall(C_ChatInfo.SendAddonMessage, "VRKM", "BRK:" .. tostring(math.floor(self.breakDur)), ch)
        end
    end
end

-- #372, #373, #376 Multi-Mage Sync Comms (VRKM:v1)
function ENC:SendMageHello()
    if not (IsInGroup and IsInGroup()) or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local ch = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
    local _, _, mp = NS.GetPlayerManaSafe()
    local payload = string.format("HELLO:%s:%.0f:%s", NS.GetActiveSpec(), mp, NS.GetAddonVersion())
    pcall(C_ChatInfo.SendAddonMessage, "VRKM", payload, ch)
end

function ENC:OnAddonMessage(prefix, msg, sender)
    prefix, msg, sender = NS.Readable(prefix), NS.Readable(msg), NS.Readable(sender)
    if prefix ~= "VRKM" or type(msg) ~= "string" then return end
    local short = sender and (string.match(sender, "^([^%-]+)") or sender) or "Mage"
    local kind, rest = string.match(msg, "^(%u+):(.*)$")
    if kind == "HELLO" then
        local sp, mp = string.match(rest, "^(%u+):(%d+)")
        mageRoster[short] = { spec = sp or "?", mana = tonumber(mp) or 0, t = GetTime() }
    elseif kind == "BRK" and tonumber(rest) then
        self:StartBreakTimer(tonumber(rest) / 60, false)
    elseif kind == "SHEEP" then
        if NS.Alerts then NS.Alerts:ShowToast("|cffc084ff[" .. short .. "] Sheeping: " .. rest .. "|r", 3) end
    elseif kind == "ASG" then
        NS.Print("|cffc084ff[VRK Assign from " .. short .. "]:|r " .. rest)
    end
end

-- #390 Portal Queue tracker from raid chat
function ENC:OnChatMessage(msg, sender)
    msg, sender = NS.Readable(msg), NS.Readable(sender)
    if type(msg) ~= "string" then return end
    local low = string.lower(msg)
    local cities = { "stormwind", "ironforge", "darnassus", "orgrimmar", "undercity", "thunder bluff" }
    if string.find(low, "port", 1, true) then
        for i = 1, #cities do
            if string.find(low, cities[i], 1, true) then
                portalQueue[cities[i]] = (portalQueue[cities[i]] or 0) + 1
                break
            end
        end
    end
end

-- #393 Raid Loot Wishlist Matcher from loot chat
function ENC:OnLootMessage(msg)
    msg = NS.Readable(msg)
    if type(msg) ~= "string" or not NS.GearAdvisor then return end
    for link in string.gmatch(msg, "(|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r)") do
        local src = NS.GearAdvisor:GetWishlistSource(link)
        if src then
            NS.Print("|cffffd233★ WISHLIST LOOTED:|r " .. link .. " (" .. src .. ")")
            NS.PlaySoundKey("ready")
        end
    end
end

-- #382 Boss Pull Readiness Score (0–100%)
function ENC:GetReadinessScore(buffs)
    local score = 0
    if buffs and (buffs["mage armor"] or buffs["ice armor"] or buffs["frost armor"] or buffs["molten armor"]) then score = score + 25 end
    if buffs and (buffs["arcane intellect"] or buffs["arcane brilliance"]) then score = score + 20 end
    local _, _, mp = NS.GetPlayerManaSafe()
    if mp >= 90 then score = score + 20 elseif mp >= 70 then score = score + 10 end
    for i = 1, #NS.MANA_GEMS do if NS.GetItemCountSafe(NS.MANA_GEMS[i].id) > 0 then score = score + 15; break end end
    if NS.GetItemCountSafe(17020) >= 5 then score = score + 10 end
    if NS.GetItemCountSafe(17056) >= 3 then score = score + 10 end
    return score
end

-- #388 World Buffs Summary
function ENC:GetActiveWorldBuffs(buffs)
    local found = {}
    if not buffs then return found end
    for i = 1, #WORLD_BUFFS do
        if buffs[WORLD_BUFFS[i].key] then found[#found + 1] = WORLD_BUFFS[i].short end
    end
    return found
end

function ENC:OnTargetChanged()
    if not UnitExists("target") or not UnitCanAttack("player", "target") then return end
    local guid = UnitGUID and NS.Readable(UnitGUID("target")) or nil
    local nm = NS.Readable(UnitName("target"))
    if type(nm) ~= "string" then return end
    local low = string.lower(nm)

    -- #331 Boss Tip Card once per target
    local tip = BOSS_TIPS[low]
    if tip and (not guid or guid ~= lastTipGUID) then
        lastTipGUID = guid
        NS.Print("|cffffcc33Boss Tip (" .. nm .. "):|r " .. tip)
    end

    -- #332 Polymorph Priority cue on humanoid caster trash
    if IsInGroup and IsInGroup() and not tip then
        for i = 1, #SHEEP_PRIO_MOBS do
            if string.find(low, SHEEP_PRIO_MOBS[i], 1, true) then
                if NS.Alerts then NS.Alerts:ShowToast("|cff88ccffSheep Prio Target: " .. nm .. "|r", 2.5) end
                break
            end
        end
    end
end

function ENC:OnSlowTick(buffs, debuffs)
    local now = GetTime()
    local inCombat = InCombatLockdown and InCombatLockdown()

    -- #406 Buff Uptime Tracking
    if inCombat and buffs then
        buffUpSamples.total = buffUpSamples.total + 1
        if buffs["mage armor"] or buffs["ice armor"] or buffs["frost armor"] or buffs["molten armor"] then buffUpSamples.armor = buffUpSamples.armor + 1 end
        if buffs["arcane intellect"] or buffs["arcane brilliance"] then buffUpSamples.ai = buffUpSamples.ai + 1 end
        if buffs["ice barrier"] then buffUpSamples.barrier = buffUpSamples.barrier + 1 end
    end

    -- #336–#344 High-priority Raid Boss player debuff alerts
    if debuffs and (now - lastClassCallWarn) >= 4.0 then
        if debuffs["living bomb"] then
            lastClassCallWarn = now
            NS.PlaySoundKey("bell")
            if NS.Alerts then NS.Alerts:ShowToast("|cffff2222LIVING BOMB ON YOU — RUN OUT NOW!|r", 4) end
        elseif debuffs["burning adrenaline"] then
            lastClassCallWarn = now
            NS.PlaySoundKey("bell")
            if NS.Alerts then NS.Alerts:ShowToast("|cffff2222BURNING ADRENALINE — RUN OUT & BURST!|r", 4) end
        elseif debuffs["corrupted blood"] then
            lastClassCallWarn = now
            if NS.Alerts then NS.Alerts:ShowToast("|cffff4444CORRUPTED BLOOD — SPREAD AWAY!|r", 4) end
        elseif debuffs["detonate mana"] then
            lastClassCallWarn = now
            NS.PlaySoundKey("bell")
            if NS.Alerts then NS.Alerts:ShowToast("|cffff33ffDETONATE MANA — SPREAD 10y!|r", 4) end
        elseif debuffs["brood affliction: bronze"] then
            lastClassCallWarn = now
            if NS.Alerts then NS.Alerts:ShowToast("|cffffcc33CHROMAGGUS BRONZE — SANDS / BLINK!|r", 3) end
        end
    end

    -- #359 Runner mob alert & #361 Boss HP Milestones
    if inCombat and UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") then
        local hp = NS.Readable(UnitHealth("target"))
        local mx = NS.Readable(UnitHealthMax("target"))
        if type(hp) == "number" and type(mx) == "number" and mx > 0 then
            local pct = (hp / mx) * 100
            local okC, cls = pcall(UnitClassification, "target")
            cls = okC and NS.Readable(cls) or ""
            local guid = UnitGUID and NS.Readable(UnitGUID("target")) or "t"
            if (cls == "worldboss" or cls == "rareelite") then
                if guid ~= lastMilestoneGUID then lastMilestoneGUID = guid; lastMilestoneStep = 100 end
                for _, m in ipairs({ 75, 50, 25, 10 }) do
                    if pct <= m and lastMilestoneStep > m then
                        lastMilestoneStep = m
                        NS.Print(string.format("|cffffcc33Boss Milestone:|r %s at |cff33ff99%d%%|r!", NS.Readable(UnitName("target")) or "Boss", m))
                        break
                    end
                end
            elseif pct > 0 and pct <= 22 and IsInGroup and IsInGroup() and UnitCreatureType and NS.Readable(UnitCreatureType("target")) == "Humanoid" then
                if NS.Alerts then NS.Alerts:ShowToast("|cff55ccffRUNNER (<22% HP) -> FROSTBOLT / NOVA!|r", 2) end
            end
        end
    end

    -- #396 Break Timer display
    if self.breakBar and self.breakBar:IsShown() then
        local rem = breakEndTime - now
        if rem <= 0 then
            self.breakBar:Hide()
            NS.PlaySoundKey("ready")
            NS.Print("|cff33ff99Break finished! Ready up!|r")
        else
            self.breakBar:SetValue(math.min(1, rem / math.max(1, self.breakDur or 300)))
            self.breakBar.text:SetText(string.format("BREAK: %d:%02d", math.floor(rem / 60), math.floor(rem % 60)))
        end
    end

    -- #347 Live Stratholme 45m Baron Timer Bar update
    if self.stratBar then
        local rem = stratTimerEnd - now
        if rem > 0 then
            self.stratBar:SetValue(rem)
            self.stratBar:SetStatusBarColor(rem < 600 and 1.0 or 0.35, rem < 600 and 0.35 or 0.80, rem < 600 and 0.25 or 1.0, 0.92)
            self.stratBar.text:SetText(string.format("STRAT 45m: %d:%02d", math.floor(rem / 60), math.floor(rem % 60)))
            self.stratBar:Show()
        else
            self.stratBar:Hide()
        end
    end

    -- #363 Update Party Mana mini-bar
    if self.partyManaFrame and VRKMageDB and VRKMageDB.showPartyMana and VRKMageDB.locked then
        if IsInGroup and IsInGroup() then
            local shown = 0
            for i = 1, 4 do
                local u = "party" .. i
                if UnitExists(u) and NS.Readable(UnitPowerType(u)) == 0 then
                    local cur = NS.Readable(UnitPower(u, 0)) or 0
                    local mx = NS.Readable(UnitPowerMax(u, 0)) or 1
                    local pct = mx > 0 and (cur / mx) or 0
                    shown = shown + 1
                    local b = self.pmBars[shown]
                    b:SetValue(pct)
                    b:SetStatusBarColor(pct < 0.25 and 1.0 or 0.25, pct < 0.25 and 0.30 or 0.68, pct < 0.25 and 0.25 or 1.0, 0.90)
                    b.lbl:SetText(NS.UTF8Sub(NS.Readable(UnitName(u)) or u, 8))
                    b.pct:SetText(string.format("%.0f%%", pct * 100))
                    b:Show()
                end
            end
            for i = shown + 1, 4 do self.pmBars[i]:Hide() end
            self.partyManaFrame:SetShown(shown > 0)
        else
            self.partyManaFrame:Hide()
        end
    end

    -- #408 Gentle 3-hour Bio/AFK reminder
    if not bioWarned and (now - sessionStartAt) >= (3 * 3600) then
        bioWarned = true
        NS.Print("|cff69ccf0Tip:|r 3 hours in session — quick stretch / water break!")
    end
end

function ENC:PrintRaidLog(buffs)
    local ready = self:GetReadinessScore(buffs)
    local wb = self:GetActiveWorldBuffs(buffs)
    local instCnt = (VRKMageDB and VRKMageDB.instanceLog and #VRKMageDB.instanceLog) or 0
    local tot = math.max(1, buffUpSamples.total)
    NS.Print("|cffffcc33=== VRK Mage Raid & Encounter Log ===|r")
    NS.Print(string.format("  Readiness Score: |cff33ff99%d%%|r | Instances (last 1h): %d/5", ready, instCnt))
    NS.Print(string.format("  Buff Uptime: Armor %.0f%% | AI %.0f%% | Ice Barrier %.0f%%",
        buffUpSamples.armor / tot * 100, buffUpSamples.ai / tot * 100, buffUpSamples.barrier / tot * 100))
    if #wb > 0 then NS.Print("  World Buffs: " .. table.concat(wb, ", ")) end
    if stratTimerEnd > GetTime() then
        local r = stratTimerEnd - GetTime()
        NS.Print(string.format("  Stratholme 45m left: %dm %02ds", math.floor(r / 60), math.floor(r % 60)))
    end
    if next(portalQueue) then
        local pq = {}
        for city, c in pairs(portalQueue) do pq[#pq + 1] = city .. " x" .. c end
        NS.Print("  Portal Queue: " .. table.concat(pq, ", "))
    end
    if next(mageRoster) then
        local mr = {}
        for name, d in pairs(mageRoster) do mr[#mr + 1] = name .. "(" .. d.spec .. ")" end
        NS.Print("  VRK Mages in group: " .. table.concat(mr, ", "))
    end
end

-- #392 Quick Innervate whisper helper
function ENC:RequestInnervate()
    if not (IsInGroup and IsInGroup()) then NS.Print("Not in a group."); return end
    for i = 1, 40 do
        local u = (IsInRaid and IsInRaid()) and ("raid" .. i) or ("party" .. i)
        if UnitExists(u) and not UnitIsDeadOrGhost(u) then
            local _, cls = UnitClass(u)
            if NS.Readable(cls) == "DRUID" then
                local nm = NS.Readable(UnitName(u))
                if nm then
                    pcall(SendChatMessage, "Innervate please! (OOM)", "WHISPER", nil, nm)
                    NS.Print("Whispered Innervate request to " .. nm)
                    return
                end
            end
        end
    end
    NS.Print("No alive Druid found in group.")
end

-- #398 Copyable 1-line raid check string
function ENC:PrintRaidCheckLine()
    local sm = NS.GetSpecMeta()
    local sp = (NS.GearAdvisor and NS.GearAdvisor.GetCachedTotalSP and NS.GearAdvisor:GetCachedTotalSP()) or 0
    local msg = string.format("VRK Mage: %s | ~%d SP | Runes TP:%d P:%d | Powder:%d",
        sm.name, sp, NS.GetItemCountSafe(17031), NS.GetItemCountSafe(17032), NS.GetItemCountSafe(17020))
    NS.Print(msg)
end
