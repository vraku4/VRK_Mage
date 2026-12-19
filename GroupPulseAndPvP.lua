local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- GroupPulseAndPvP.lua — VRK_Mage v6.6.0
-- Combined Group Pulse Strip (#672/#827/#836), Party AI Expiry Sort (#680/#829),
-- Water Distribution Log (#676/#828), External Kick Heuristic (#678/#833),
-- Multi-Target Poly DR Tracker (#677/#865), Escape Kit Readiness (#875),
-- Online Mage Friends (#854), Best Dungeon Runs (#847) & Raid Marker (#852)
-- ============================================================
local GP = {}
NS.GroupPulseAndPvP = GP

local polyDRs = {}       -- [guid] = { count, resetAt, name }
local waterGiven = {}    -- [playerName] = stacks
local lastTargetCast = { name = nil, endAt = 0, guid = nil }
local lastPlayerCSAt = 0

local MARK_IDS = {
    star = 1, circle = 2, diamond = 3, triangle = 4,
    moon = 5, square = 6, cross = 7, skull = 8,
}

-- #672 / #827 / #836 Combined Group Pulse Strip (Tank HP + Healer Mana + Ready)
function GP:InitGroupPulse()
    if self.pulse then return end
    local f = CreateFrame("Frame", "VRKMageGroupPulse", UIParent, "BackdropTemplate")
    f:SetSize(218, 22)
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -240)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.05, 0.06, 0.11, 0.86)
    f:SetBackdropBorderColor(0.35, 0.72, 1.0, 0.82)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "groupPulsePos") end end)

    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", 0, 0)
    txt:SetText("Group Pulse")
    f.text = txt
    f:Hide()
    self.pulse = f
end

function GP:ApplySettings()
    if not self.pulse then return end
    local locked = not (VRKMageDB and VRKMageDB.locked == false)
    self.pulse:EnableMouse(not locked)
    self.pulse:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
    if VRKMageDB and VRKMageDB.groupPulsePos and VRKMageDB.groupPulsePos.point then
        local p = VRKMageDB.groupPulsePos
        self.pulse:ClearAllPoints()
        self.pulse:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 16, p.y or -240)
    end
    local show = (VRKMageDB and VRKMageDB.showGroupPulse == true) and ((not locked) or (IsInGroup and IsInGroup()))
    self.pulse:SetShown(show)
end

local function UnitPctSafe(fnCur, fnMax, unit, pType)
    if not (fnCur and fnMax and UnitExists(unit)) then return nil end
    local ok1, c = (pType ~= nil) and pcall(fnCur, unit, pType) or pcall(fnCur, unit)
    local ok2, m = (pType ~= nil) and pcall(fnMax, unit, pType) or pcall(fnMax, unit)
    c = ok1 and NS.Readable(c) or nil
    m = ok2 and NS.Readable(m) or nil
    if type(c) == "number" and type(m) == "number" and m > 0 then
        return math.floor((c / m) * 100)
    end
    return nil
end

function GP:UpdateGroupPulse()
    if not self.pulse or not (VRKMageDB and VRKMageDB.showGroupPulse == true) then return end
    local inGrp = IsInGroup and IsInGroup()
    local locked = not (VRKMageDB and VRKMageDB.locked == false)
    if not inGrp and locked then self.pulse:Hide(); return end
    self.pulse:Show()
    if not inGrp then
        self.pulse.text:SetText("|cff88ccffGroup Pulse (drag when unlocked)|r")
        return
    end
    local tankHP, healMP = nil, nil
    local maxU = (IsInRaid and IsInRaid()) and 40 or 4
    local prefix = (IsInRaid and IsInRaid()) and "raid" or "party"
    for i = 1, maxU do
        local u = prefix .. i
        if UnitExists(u) and not UnitIsDeadOrGhost(u) then
            local role = UnitGroupRolesAssigned and NS.Readable(UnitGroupRolesAssigned(u)) or nil
            if role == "TANK" and not tankHP then
                tankHP = UnitPctSafe(UnitHealth, UnitHealthMax, u)
            elseif role == "HEALER" and not healMP then
                healMP = UnitPctSafe(UnitPower, UnitPowerMax, u, 0)
            end
        end
    end
    local _, _, myMP = NS.GetPlayerManaSafe()
    local ready = ((not healMP) or healMP >= 70) and (myMP >= 70)
    local rTag = ready and "|cff33ff99READY|r" or "|cffffaa33WAIT|r"
    self.pulse.text:SetText(string.format("T:%s H:%s M:%.0f%% %s",
        tankHP and (tankHP .. "%") or "-", healMP and (healMP .. "%") or "-", myMP or 0, rTag))
end

-- #680 / #829 Party Arcane Intellect Expiry Sorted Countdown
function GP:PrintAICountdown()
    local rows = {}
    local function CheckUnit(u)
        if not UnitExists(u) or UnitIsDeadOrGhost(u) then return end
        local nm = NS.Readable(UnitName(u)) or u
        local rem = -1
        if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
            for _, buffName in ipairs({ "Arcane Brilliance", "Arcane Intellect" }) do
                local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, u, buffName, "HELPFUL")
                if ok and a ~= nil then
                    local okE, exp = pcall(function() return a.expirationTime end)
                    exp = okE and NS.Readable(exp) or nil
                    if type(exp) == "number" and exp > 0 then
                        rem = math.max(0, exp - GetTime())
                    else
                        rem = 9999
                    end
                    break
                end
            end
        end
        rows[#rows + 1] = { name = nm, rem = rem }
    end
    CheckUnit("player")
    if IsInGroup and IsInGroup() then
        local isR = IsInRaid and IsInRaid()
        local pfx = isR and "raid" or "party"
        local maxU = isR and 40 or 4
        for i = 1, maxU do CheckUnit(pfx .. i) end
    end
    table.sort(rows, function(a, b) return a.rem < b.rem end)
    NS.Print(string.format("|cff66aaff=== Arcane Intellect Expiry (%d) ===|r", #rows))
    for i = 1, math.min(10, #rows) do
        local r = rows[i]
        local st = (r.rem < 0) and "|cffff5555MISSING|r" or (r.rem >= 9999 and "|cff33ff99ACTIVE|r" or string.format("|cff88ddff%.0fm|r", math.ceil(r.rem / 60)))
        NS.Print(string.format("  %-14s: %s", r.name, st))
    end
end

-- #676 / #828 Party Water Distribution Log
function GP:RecordWaterTrade(targetName)
    if type(targetName) ~= "string" or targetName == "" then return end
    waterGiven[targetName] = (waterGiven[targetName] or 0) + 1
end

function GP:PrintWaterLog()
    local rows = {}
    for k, v in pairs(waterGiven) do rows[#rows + 1] = string.format("%s (%d)", k, v) end
    NS.Print("|cff55ccffWater Given (session):|r " .. (#rows > 0 and table.concat(rows, ", ") or "(none yet)"))
end

-- #678 / #833 External Kick Heuristic Detector
function GP:OnPlayerCounterspell()
    lastPlayerCSAt = GetTime()
end

function GP:OnSlowTick()
    self:UpdateGroupPulse()
    local now = GetTime()
    if UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") then
        local cName, _, endMS = NS.GetUnitCastSafe("target")
        local guid = UnitGUID and NS.Readable(UnitGUID("target")) or nil
        if cName and type(endMS) == "number" then
            lastTargetCast.name = cName
            lastTargetCast.endAt = endMS / 1000
            lastTargetCast.guid = guid
        elseif lastTargetCast.name and lastTargetCast.guid == guid then
            if (lastTargetCast.endAt - now) > 0.35 and (now - lastPlayerCSAt) > 1.5 then
                if NS.Alerts and NS.Alerts.ShowToast then
                    NS.Alerts:ShowToast("|cff33ff99Target cast stopped (external kick?)|r", 2)
                end
            end
            lastTargetCast.name = nil
        end
    else
        lastTargetCast.name = nil
    end
end

-- #677 / #865 Multi-Target Polymorph DR Tracker (3 recent targets, 18s window)
function GP:OnPolymorphApplied(guid, targetName)
    if type(guid) ~= "string" then return end
    local now = GetTime()
    local rec = polyDRs[guid]
    if not rec or now >= rec.resetAt then
        polyDRs[guid] = { count = 1, resetAt = now + 18, name = targetName or "Target" }
    else
        rec.count = math.min(3, rec.count + 1)
        rec.resetAt = now + 18
        rec.name = targetName or rec.name
    end
end

function GP:PrintPolyDR()
    local now = GetTime()
    local found = false
    NS.Print("|cffc084ff=== Polymorph DR Tracker ===|r")
    for guid, rec in pairs(polyDRs) do
        local rem = rec.resetAt - now
        if rem > 0 then
            found = true
            local lbl = rec.count == 1 and "1/2 next" or (rec.count == 2 and "1/4 next" or "|cffff4444IMMUNE|r")
            NS.Print(string.format("  %-16s: %s (reset in %.0fs)", rec.name, lbl, rem))
        else
            polyDRs[guid] = nil
        end
    end
    if not found then NS.Print("  All targets reset (Full Poly available).") end
end

-- #875 Escape Kit Readiness Score
function GP:PrintEscapeKit()
    local spells = { "Blink", "Frost Nova", "Ice Block", "Mana Shield", "Ice Barrier", "Cold Snap" }
    local readyCnt, totalCnt = 0, 0
    local parts = {}
    for i = 1, #spells do
        if NS.IsSpellKnownByName(spells[i]) then
            totalCnt = totalCnt + 1
            local rdy, rem = NS.IsSpellReady(spells[i])
            if rdy then readyCnt = readyCnt + 1; parts[#parts + 1] = "|cff33ff99" .. spells[i] .. "|r"
            else parts[#parts + 1] = string.format("|cffff7755%s(%.0fs)|r", spells[i], rem) end
        end
    end
    local hasGem = false
    for i = 1, #NS.MANA_GEMS do if NS.GetItemCountSafe(NS.MANA_GEMS[i].id) > 0 then hasGem = true; break end end
    totalCnt = totalCnt + 1
    if hasGem then readyCnt = readyCnt + 1; parts[#parts + 1] = "|cff33ff99ManaGem|r"
    else parts[#parts + 1] = "|cffff7755NoGem|r" end
    NS.Print(string.format("|cff69ccf0Escape Kit (%d/%d ready):|r %s", readyCnt, totalCnt, table.concat(parts, " | ")))
end

-- #854 Online Mage Friends Lookup
function GP:PrintMageFriends()
    local mages = {}
    if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        local okN, n = pcall(GetNumGuildMembers)
        n = okN and NS.Readable(n) or 0
        if type(n) == "number" then
            for i = 1, n do
                local ok, name, _, _, lvl, _, _, _, _, online, _, classFile = pcall(GetGuildRosterInfo, i)
                if ok and NS.Readable(online) == true and NS.Readable(classFile) == "MAGE" then
                    mages[#mages + 1] = string.format("%s(Lv%s)", NS.Readable(name) or "?", tostring(NS.Readable(lvl) or "?"))
                end
            end
        end
    end
    NS.Print("|cff69ccf0Online Guild Mages:|r " .. (#mages > 0 and table.concat(mages, ", ") or "(none found)"))
end

-- #847 Best Dungeon Run Recorder
function GP:RecordDungeonRun(instName, durationMins)
    if not VRKMageDB or type(instName) ~= "string" or type(durationMins) ~= "number" or durationMins < 1 then return end
    VRKMageDB.bestRuns = type(VRKMageDB.bestRuns) == "table" and VRKMageDB.bestRuns or {}
    local cur = VRKMageDB.bestRuns[instName]
    if not cur or durationMins < cur then
        VRKMageDB.bestRuns[instName] = math.floor(durationMins * 10 + 0.5) / 10
        NS.Print(string.format("|cff33ff99[New Best Run]|r %s: %.1fm!", instName, VRKMageDB.bestRuns[instName]))
    end
end

-- #852 Quick Raid Target Marker
function GP:SetTargetMark(label)
    local id = MARK_IDS[string.lower(label or "")]
    if not id then
        NS.Print("Usage: /vrkmage mark star | circle | diamond | triangle | moon | square | cross | skull")
        return
    end
    if UnitExists("target") and SetRaidTarget then
        pcall(SetRaidTarget, "target", id)
    else
        NS.Print("No target selected.")
    end
end

function GP:Init()
    self:InitGroupPulse()
    self:ApplySettings()
end
