local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- FrostMasteryPlus.lua — VRK_Mage v7.0.0 (#1171–#1190)
-- #1171 Winter's Chill (5/5) Live Timer Bar (VRKMageWCBar)
-- #1172 Winter's Chill Refresh Safe-Cast Predictor
-- #1173 Multi-Mage Winter's Chill Role Assigner (VRKM WC:<name>)
-- #1174 Fingers of Frost Stack & <3s Expiry Alert
-- #1175 FoF Reaction-Time Tracker (ms samples)
-- #1176 Brain Freeze / Fireball! Proc Expiry Alert
-- #1177 Brain Freeze Reaction-Time Tracker (ms samples)
-- #1178 Unshattered Ice Lance Warning
-- #1179 Double-Proc CC + BF/FoF Order Resolver
-- #1180 Icy Veins Cycle Scorecard (on fade)
-- #1181 Icy Veins + Trinket + Cold Snap Alignment ETA
-- #1182 Icy Veins Unused >60s Boss Warning
-- #1183 Shatter Combo Helper (FB -> LANCE on FoF=1)
-- #1184 Frost Nova / Frostbite Root Countdown Tracker
-- #1185 Cone of Cold Shatter Window Check (<10y + frozen)
-- #1186 Deep Freeze Burst Window Alert (WoW Forever)
-- #1187 Water Elemental Status & Freeze Pet Reminder
-- #1188 Compact Movable Frost Mode Pill (VRKMageFrostModePill)
-- #1189 Frostbolt vs Frostfire Bolt Live Chooser
-- #1190 Frostbite / Root-Immune Boss Detector
-- ============================================================
local FRM = {}
NS.FrostMasteryPlus = FRM

local wcLeader = nil
local lastFoFActive = false
local fofAppearedAt = 0
local lastBFActive = false
local bfAppearedAt = 0
local fofReactions, bfReactions = {}, {}
FRM.fofReactions = fofReactions
FRM.bfReactions = bfReactions

local ivCycle = { active = false, startT = 0, fb = 0, lance = 0, bf = 0, wasted = 0 }
local ivReadyAt = 0
local ivWarned = false
local lastFoFExpWarn = 0
local lastBFExpWarn = 0
local lastCCWarn = 0
local lastUnshatWarn = 0
local lastDFGUID = nil
local lastCoCWarn = 0
local lastPetWarn = 0

local FROST_MODES = { "st", "aoefarm", "pvp", "save" }
local FROST_MODE_COLORS = {
    st      = "|cff59e0ffST|r",
    aoefarm = "|cff33ffbbFARM|r",
    pvp     = "|cff99bbffPVP|r",
    save    = "|cff88ddffSAVE|r",
}

local function GetWCInfo(targetDebuffs)
    if type(targetDebuffs) ~= "table" then return 0, 0 end
    local a = targetDebuffs["winter's chill"]
    if not a then return 0, 0 end
    local st = (type(a.stacks) == "number") and a.stacks or 1
    local rem = (type(a.expire) == "number" and a.expire > 0) and math.max(0, a.expire - GetTime()) or 0
    return st, rem
end

local function IsTargetFrozen(targetDebuffs)
    if type(targetDebuffs) ~= "table" then return false, 0 end
    local now = GetTime()
    for _, k in ipairs({ "frost nova", "freeze", "frostbite", "frozen", "deep freeze" }) do
        local a = targetDebuffs[k]
        if a then
            local rem = (type(a.expire) == "number" and a.expire > 0) and math.max(0, a.expire - now) or 0
            return true, rem, k
        end
    end
    return false, 0, nil
end

-- #1172 Winter's Chill Refresh Safe-Cast Predictor
function FRM:ShouldRefreshWC(targetDebuffs)
    local st, rem = GetWCInfo(targetDebuffs)
    local imp = NS.GetTalentRankByName("Improved Frostbolt") or 0
    local ct = math.max(1.5, 3.0 - (imp * 0.1))
    if st < 5 then return true, string.format("Stack %d/5", st + 1) end
    if rem > 0 and rem <= (ct + 1.5) then return true, string.format("Refresh now (%.1fs)", rem) end
    return false, string.format("5/5 safe (%.1fs)", rem)
end

-- #1173 Multi-Mage Winter's Chill Role Assigner
function FRM:SetWCLeader(name, broadcast)
    if not name or name == "" then
        wcLeader = NS.Readable(UnitName and UnitName("player")) or "Me"
    else
        wcLeader = name
    end
    if broadcast and C_ChatInfo and C_ChatInfo.SendAddonMessage and IsInGroup and IsInGroup() then
        local chan = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
        pcall(C_ChatInfo.SendAddonMessage, "VRKM", "WC:" .. wcLeader, chan)
    end
    NS.Print("|cff59e0ff[WC Role]|r Assigned to: |cffffffff" .. tostring(wcLeader) .. "|r")
end

function FRM:OnAddonMessage(prefix, msg)
    if NS.Readable(prefix) ~= "VRKM" then return end
    msg = NS.Readable(msg)
    if type(msg) ~= "string" then return end
    local who = string.match(msg, "^WC:(.+)$")
    if who and who ~= "" then
        wcLeader = who
        NS.Print("|cff59e0ff[WC Sync]|r Lead is now: |cffffffff" .. who .. "|r")
    end
end

function FRM:GetWCLeader() return wcLeader end

-- #1181 Icy Veins + Trinket + Cold Snap Alignment ETA
function FRM:GetAlignmentETA()
    local maxWait, parts = 0, {}
    local function Check(lbl, ready, rem)
        if not ready and rem > maxWait then maxWait = rem end
        if not ready and rem > 0.5 then parts[#parts + 1] = string.format("%s(%.0fs)", lbl, rem) end
    end
    if NS.IsSpellKnownByName("Icy Veins") then
        local r, rem = NS.IsSpellReady("Icy Veins"); Check("IV", r, rem)
    end
    if NS.IsSpellKnownByName("Cold Snap") then
        local r, rem = NS.IsSpellReady("Cold Snap"); Check("CSnap", r, rem)
    end
    if GetInventoryItemCooldown then
        for _, slot in ipairs({ 13, 14 }) do
            local ok, s, d, e = pcall(GetInventoryItemCooldown, "player", slot)
            if ok and NS.Readable(e) ~= 0 then
                s, d = NS.Readable(s) or 0, NS.Readable(d) or 0
                if d > 1.5 then Check("T" .. slot, false, math.max(0, (s + d) - GetTime())) end
            end
        end
    end
    return maxWait, parts
end

-- #1189 Frostbolt vs Frostfire Bolt Live Chooser
function FRM:GetBestMainNuke()
    if NS.IsTargetImmuneToSchool("FROST") then
        if NS.IsSpellKnownByName("Fireball") then return "Fireball", "Target FROST IMMUNE!" end
        return "Arcane Missiles", "Target FROST IMMUNE!"
    end
    if NS.IsSpellKnownByName("Frostfire Bolt") and not NS.IsTargetImmuneToSchool("FIRE") then
        return "Frostfire Bolt", "Dual-school option"
    end
    return "Frostbolt", "Core Frost nuke"
end

-- #1190 Root-Immune Boss Detector
function FRM:IsTargetRootImmune()
    if not UnitExists("target") then return false end
    local cls = UnitClassification and NS.Readable(UnitClassification("target")) or ""
    return (cls == "worldboss")
end

-- #1171 Winter's Chill 5/5 Live Timer Bar
function FRM:InitWCBar()
    if self.wcBar then return end
    local sb = CreateFrame("StatusBar", "VRKMageWCBar", UIParent, "BackdropTemplate")
    sb:SetSize(176, 14)
    sb:SetPoint("CENTER", UIParent, "CENTER", 0, 16)
    sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    sb:SetStatusBarColor(0.35, 0.88, 1.0, 0.95)
    sb:SetMinMaxValues(0, 15)
    sb:SetValue(0)
    sb:SetMovable(true); sb:EnableMouse(false); sb:SetClampedToScreen(true)
    sb:RegisterForDrag("LeftButton")
    sb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 5, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    sb:SetBackdropColor(0.02, 0.06, 0.10, 0.86)
    sb:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    sb:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "wcBarPos") end end)
    local t = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); t:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    sb.text = t
    sb:Hide()
    self.wcBar = sb
end

-- #1188 Frost Mode Pill (ST | FARM | PVP | SAVE)
function FRM:InitModePill()
    if self.modePill then return end
    local f = CreateFrame("Button", "VRKMageFrostModePill", UIParent, "BackdropTemplate")
    f:SetSize(74, 20)
    f:SetPoint("CENTER", UIParent, "CENTER", 132, -138)
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.02, 0.08, 0.14, 0.90)
    f:SetBackdropBorderColor(0.35, 0.88, 1.0, 0.92)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); f.text = t
    f:SetScript("OnClick", function(_, btn)
        if not NS.SpecMastery then return end
        local cur = NS.SpecMastery.frostMode or "st"
        local idx = 1
        for i = 1, #FROST_MODES do if FROST_MODES[i] == cur then idx = i; break end end
        local step = (btn == "RightButton") and -1 or 1
        local nxt = ((idx - 1 + step) % #FROST_MODES) + 1
        NS.SpecMastery.frostMode = FROST_MODES[nxt]
        FRM:RefreshModePill()
        NS.Print("Frost Mode: " .. (FROST_MODE_COLORS[FROST_MODES[nxt]] or FROST_MODES[nxt]))
    end)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "frostModePillPos") end end)
    f:Hide()
    self.modePill = f
    self:RefreshModePill()
end

function FRM:RefreshModePill()
    if not self.modePill then return end
    local m = (NS.SpecMastery and NS.SpecMastery.frostMode) or "st"
    self.modePill.text:SetText(FROST_MODE_COLORS[m] or "ST")
end

function FRM:ApplySettings()
    local locked = not (VRKMageDB and VRKMageDB.locked == false)
    local isFrost = (NS.GetActiveSpec() == "FROST")
    if self.wcBar then
        self.wcBar:EnableMouse(not locked)
        self.wcBar:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.wcBarPos and VRKMageDB.wcBarPos.point then
            local p = VRKMageDB.wcBarPos
            self.wcBar:ClearAllPoints()
            self.wcBar:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 16)
        end
        self.wcBar:SetShown((VRKMageDB and VRKMageDB.showWCBar == true) and isFrost)
    end
    if self.modePill then
        self.modePill:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.frostModePillPos and VRKMageDB.frostModePillPos.point then
            local p = VRKMageDB.frostModePillPos
            self.modePill:ClearAllPoints()
            self.modePill:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 132, p.y or -138)
        end
        self.modePill:SetShown((VRKMageDB and VRKMageDB.showFrostModePill == true) and isFrost)
    end
end

function FRM:OnAuraState(buffs, targetDebuffs)
    local now = GetTime()
    local fof = buffs and buffs["fingers of frost"]
    local fofOn = fof ~= nil
    if fofOn and not lastFoFActive then fofAppearedAt = now
    elseif not fofOn and lastFoFActive then fofAppearedAt = 0 end
    lastFoFActive = fofOn

    local bf = buffs and (buffs["brain freeze"] or buffs["fireball!"])
    local bfOn = bf ~= nil
    if bfOn and not lastBFActive then bfAppearedAt = now
    elseif not bfOn and lastBFActive then bfAppearedAt = 0 end
    lastBFActive = bfOn

    -- #1174 FoF <3s expiry alert
    if fofOn and type(fof.expire) == "number" then
        local rem = fof.expire - now
        if rem > 0 and rem < 3.0 and (now - lastFoFExpWarn) >= 4 then
            lastFoFExpWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast(string.format("|cff33ffffFoF EXPIRING (%.1fs) — LANCE NOW!|r", rem), 2)
            end
        end
    end

    -- #1176 Brain Freeze <3s expiry alert
    if bfOn and type(bf.expire) == "number" then
        local rem = bf.expire - now
        if rem > 0 and rem < 3.0 and (now - lastBFExpWarn) >= 4 then
            lastBFExpWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast(string.format("|cff55ccffBRAIN FREEZE EXPIRING (%.1fs)!|r", rem), 2)
            end
        end
    end

    -- #1179 Double-Proc CC + BF/FoF Resolver
    if buffs and buffs["clearcasting"] and (bfOn or fofOn) and (now - lastCCWarn) >= 6 then
        lastCCWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cff44ddffCC + PROC! Order: BF/LANCE FIRST -> FREE FB!|r", 2.5)
        end
    end

    -- #1180 Icy Veins Cycle Scorecard
    local ivOn = buffs and buffs["icy veins"] ~= nil
    if ivOn and not ivCycle.active then
        ivCycle = { active = true, startT = now, fb = 0, lance = 0, bf = 0, wasted = 0 }
    elseif not ivOn and ivCycle.active then
        ivCycle.active = false
        NS.Print(string.format("|cff59e0ff[Icy Veins Cycle]|r %.0fs | FB:%d Lance:%d BF:%d",
            now - ivCycle.startT, ivCycle.fb, ivCycle.lance, ivCycle.bf))
    end
end

function FRM:OnSpellCast(lowName, buffs, targetDebuffs)
    local now = GetTime()
    if string.find(lowName, "ice lance", 1, true) then
        local frozen = IsTargetFrozen(targetDebuffs)
        local fofOn = buffs and buffs["fingers of frost"] ~= nil
        if fofAppearedAt > 0 then
            local ms = math.floor((now - fofAppearedAt) * 1000 + 0.5)
            if ms >= 50 and ms <= 15000 then
                table.insert(fofReactions, 1, ms)
                while #fofReactions > 30 do table.remove(fofReactions, 31) end
            end
            fofAppearedAt = 0
        end
        -- #1178 Unshattered Ice Lance warning
        if not frozen and not fofOn and (now - lastUnshatWarn) >= 6 and (VRKMageDB and VRKMageDB.alertFrostTips ~= false) then
            lastUnshatWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffffaa33Unshattered Ice Lance — save for FoF/Freeze!|r", 1.8)
            end
        end
        if ivCycle.active then ivCycle.lance = ivCycle.lance + 1 end
    elseif string.find(lowName, "frostfire bolt", 1, true) or string.find(lowName, "fireball", 1, true) then
        if bfAppearedAt > 0 then
            local ms = math.floor((now - bfAppearedAt) * 1000 + 0.5)
            if ms >= 50 and ms <= 15000 then
                table.insert(bfReactions, 1, ms)
                while #bfReactions > 30 do table.remove(bfReactions, 31) end
            end
            bfAppearedAt = 0
            if ivCycle.active then ivCycle.bf = ivCycle.bf + 1 end
        end
    elseif string.find(lowName, "frostbolt", 1, true) then
        if ivCycle.active then ivCycle.fb = ivCycle.fb + 1 end
    end
end

function FRM:OnCombatStart()
    if NS.IsSpellKnownByName("Icy Veins") and NS.IsSpellReady("Icy Veins") then
        ivReadyAt = GetTime()
    else
        ivReadyAt = 0
    end
    ivWarned = false
end

function FRM:OnSlowTick(buffs, targetDebuffs)
    self:RefreshModePill()
    local now = GetTime()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local isFrost = (NS.GetActiveSpec() == "FROST")

    -- #1171 Update WC bar + #1184 Root timer
    if self.wcBar and self.wcBar:IsShown() then
        local st, rem = GetWCInfo(targetDebuffs)
        local frozen, fRem = IsTargetFrozen(targetDebuffs)
        self.wcBar:SetValue(rem)
        if st >= 5 and rem > 6 then
            self.wcBar:SetStatusBarColor(0.25, 0.95, 0.55, 0.95)
        elseif rem > 3 then
            self.wcBar:SetStatusBarColor(0.35, 0.85, 1.0, 0.95)
        else
            self.wcBar:SetStatusBarColor(1.0, 0.45, 0.25, 0.95)
        end
        local rTag = frozen and string.format(" | Root:%.1fs", fRem) or ""
        self.wcBar.text:SetText(string.format("WC %d/5 (%.1fs)%s", st, rem, rTag))
    end

    if not isFrost then return end

    -- #1182 Icy Veins unused >60s on boss/elite
    if inCombat and ivReadyAt > 0 and not ivWarned and (now - ivReadyAt) >= 60 then
        local cls = UnitExists("target") and UnitClassification and NS.Readable(UnitClassification("target")) or ""
        if cls == "worldboss" or cls == "elite" or cls == "rareelite" then
            ivWarned = true
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cff59e0ffIcy Veins READY >60s — pop with trinkets!|r", 2.5)
            end
        end
    end

    -- #1185 Cone of Cold shatter window (<10y + frozen)
    if inCombat and NS.IsSpellKnownByName("Cone of Cold") and NS.IsSpellReady("Cone of Cold") and (now - lastCoCWarn) >= 10 then
        local frozen = IsTargetFrozen(targetDebuffs)
        local close = UnitExists("target") and CheckInteractDistance and NS.Readable(CheckInteractDistance("target", 3)) == true
        if frozen and close then
            lastCoCWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cff33ffffCONE OF COLD SHATTER READY!|r", 2)
            end
        end
    end

    -- #1186 Deep Freeze burst window
    if targetDebuffs and targetDebuffs["deep freeze"] and UnitExists("target") then
        local guid = UnitGUID and NS.Readable(UnitGUID("target")) or nil
        if guid and guid ~= lastDFGUID then
            lastDFGUID = guid
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cff44eeffDEEP FREEZE STUN — BURST NOW!|r", 2)
            end
        end
    end

    -- #1187 Water Elemental reminder (if known & absent)
    if inCombat and NS.IsSpellKnownByName("Summon Water Elemental") and NS.IsSpellReady("Summon Water Elemental")
        and not (UnitExists and UnitExists("pet")) and (now - lastPetWarn) >= 30 then
        lastPetWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cff55ddffWater Elemental ready — summon for Freeze shatter!|r", 2)
        end
    end

    -- #1183 Shatter combo hint (FoF=1 -> FB->Lance)
    local fof = buffs and buffs["fingers of frost"]
    if fof and (fof.stacks or 1) == 1 and (VRKMageDB and VRKMageDB.alertFrostTips ~= false) then
        -- Consumed passively by Rotation / Dashboard
    end
end

function FRM:Init()
    self:InitWCBar()
    self:InitModePill()
    self:ApplySettings()
end
