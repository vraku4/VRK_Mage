local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- UXAndGroupSuite.lua — VRK_Mage v6.5.0 (#826-#950 + #633-#640, #671-#680, #691-#699)
-- Post-Dungeon Summary Card, Group Pulse Strip (Tank HP + Healer Mana),
-- Party Water Counter, Auto-Polite Broken Sheep Whisper, Screenshot Clean Mode,
-- 4 Config Presets (Minimal/Leveling/Dungeon/PvP), Resolution Layout Presets,
-- 10-min Alert Snooze, Settings Undo Snapshot, Setup Wizard,
-- Discord Snippet Exporter, AlertBus, Auto-Dim & Memory GC Command
-- ============================================================
local UX = {}
NS.UXAndGroupSuite = UX

local snoozeUntil = {}
local optUndoStack = {}
local cleanHidden = false
local cleanSavedShown = {}
local lastSheepWhisper = 0
local partyWaterGiven = {}

local DUNGEON_STATE = { active = false, startT = 0, name = "", kills = 0, wipes = 0, startGold = 0 }

-- #911 AlertBus anti-spam / snooze gate
function UX:CanPostAlert(key)
    key = string.lower(tostring(key or "general"))
    local untilT = snoozeUntil[key]
    if untilT and GetTime() < untilT then return false end
    return true
end

-- #904 10-minute Alert Snooze (/vrkmage snooze <key>)
function UX:SnoozeAlert(key, mins)
    key = string.lower(key or "")
    if key == "" then
        NS.Print("Usage: /vrkmage snooze <armor|int|mana|oil|scroll|water> [mins]")
        return
    end
    mins = math.max(1, tonumber(mins) or 10)
    snoozeUntil[key] = GetTime() + (mins * 60)
    NS.Print(string.format("|cffffcc33Snoozed|r '%s' alert for %d min(s).", key, mins))
end

-- #905 Settings Undo Stack (/vrkmage undoopt)
function UX:PushSettingsSnapshot()
    if not VRKMageDB then return end
    local snap = {}
    for k, v in pairs(VRKMageDB) do
        if type(v) ~= "table" then snap[k] = v end
    end
    table.insert(optUndoStack, 1, snap)
    if #optUndoStack > 5 then table.remove(optUndoStack, 6) end
end

function UX:UndoSettings()
    local snap = table.remove(optUndoStack, 1)
    if not snap or not VRKMageDB then
        NS.Print("No settings snapshot to undo.")
        return
    end
    for k, v in pairs(snap) do VRKMageDB[k] = v end
    if NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print("|cff33ff99Restored previous scalar settings snapshot!|r")
end

-- #902 4 One-Click Config Presets
function UX:ApplyPreset(name)
    if not VRKMageDB then return end
    name = string.lower(name or "")
    self:PushSettingsSnapshot()
    if name == "minimal" then
        VRKMageDB.showArcaneBlast = true; VRKMageDB.showChannelBar = true; VRKMageDB.showBurstBar = false
        VRKMageDB.showCooldownStrip = false; VRKMageDB.showHistoryStrip = false; VRKMageDB.showCastTimeline = false
        VRKMageDB.combatOnlyRot = true; VRKMageDB.alertOOC = false
    elseif name == "leveling" then
        VRKMageDB.showArcaneBlast = true; VRKMageDB.showChannelBar = true; VRKMageDB.showCooldownStrip = true
        VRKMageDB.showRangeBadge = true; VRKMageDB.showScrollBtn = true; VRKMageDB.alertOOC = true
        VRKMageDB.combatOnlyRot = false; VRKMageDB.showCastTimeline = false
    elseif name == "dungeon" or name == "raid" then
        VRKMageDB.showArcaneBlast = true; VRKMageDB.showChannelBar = true; VRKMageDB.showBurstBar = true
        VRKMageDB.showCooldownStrip = true; VRKMageDB.showDecurseBar = true; VRKMageDB.showPullBar = true
        VRKMageDB.showPartyMana = true; VRKMageDB.alertReadyAudit = true; VRKMageDB.combatOnlyRot = false
    elseif name == "pvp" then
        VRKMageDB.showArcaneBlast = false; VRKMageDB.showCooldownStrip = true; VRKMageDB.showNovaBar = true
        VRKMageDB.showTargetCastBar = true; VRKMageDB.showFocusCastBar = true; VRKMageDB.alertOOC = false
        VRKMageDB.alertInterrupt = true; VRKMageDB.alertDefensives = true
    else
        NS.Print("Usage: /vrkmage preset minimal | leveling | dungeon | pvp")
        return
    end
    if NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print(string.format("|cff33ff99Applied preset:|r %s (use |cff69ccf0/vrkmage undoopt|r to revert)", name))
end

-- #903 Resolution Layout Presets
function UX:ApplyResolution(res)
    if not VRKMageDB then return end
    res = string.lower(res or "")
    self:PushSettingsSnapshot()
    if res == "1080p" then VRKMageDB.scale = 1.0
    elseif res == "1440p" then VRKMageDB.scale = 1.1
    elseif res == "ultrawide" then VRKMageDB.scale = 1.05
    elseif res == "laptop" then VRKMageDB.scale = 0.85
    else
        NS.Print("Usage: /vrkmage res 1080p | 1440p | ultrawide | laptop")
        return
    end
    if NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print(string.format("|cff33ff99Resolution scale preset applied:|r %s (scale=%.2f)", res, VRKMageDB.scale))
end

-- #901 Screenshot Clean Mode (/vrkmage clean)
local CLEAN_FRAMES = {
    "VRKMageProcFrame", "VRKMageABFrame", "VRKMageCDFrame", "VRKMageChannelBar",
    "VRKMageBurstBar", "VRKMageRotFrame", "VRKMageAlertFrame", "VRKMageGearPopup",
    "VRKMagePortalAnchor", "VRKMageScrollBtn", "VRKMageDecurseFrame", "VRKMageNovaBar",
    "VRKMagePullBar", "VRKMageCastTimeline", "VRKMageMiniDock", "VRKMageManaGraph",
    "VRKMageGroupPulse", "VRKMageCombatIntelBar",
    "VRKMageArcaneModePill", "VRKMageAMVolleyBar", "VRKMageGemReminder", "VRKMageNetMPSBar",
    "VRKMageArcaneRing", "VRKMageSplitABMB",
    "VRKMageScorchBar", "VRKMageFireModePill", "VRKMageFlamestrikeBar", "VRKMageSplitFire",
    "VRKMageWCBar", "VRKMageFrostModePill", "VRKMageBlizzBar", "VRKMageSplitFrost",
}

function UX:ToggleCleanMode()
    cleanHidden = not cleanHidden
    if cleanHidden then
        wipe(cleanSavedShown)
        for i = 1, #CLEAN_FRAMES do
            local f = _G[CLEAN_FRAMES[i]]
            if f and f.IsShown and f:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
                cleanSavedShown[CLEAN_FRAMES[i]] = true
                f:SetAlpha(0)
            end
        end
        NS.Print("|cffc084ffScreenshot Clean Mode ON|r — type |cff69ccf0/vrkmage clean|r to restore HUD.")
    else
        for i = 1, #CLEAN_FRAMES do
            local f = _G[CLEAN_FRAMES[i]]
            if f and cleanSavedShown[CLEAN_FRAMES[i]] then
                f:SetAlpha(1)
            end
        end
        NS.Print("|cff33ff99Screenshot Clean Mode OFF|r — HUD restored.")
    end
end

-- #906 Compact 4-Step Setup Wizard (/vrkmage wizard)
function UX:PrintWizard()
    NS.Print("|cffc084ff=== VRK_Mage Quick Setup Wizard ===|r")
    NS.Print("  Step 1: Choose preset -> |cff69ccf0/vrkmage preset leveling|r (or minimal / dungeon / pvp)")
    NS.Print("  Step 2: Screen scale  -> |cff69ccf0/vrkmage res 1080p|r (or 1440p / laptop / ultrawide)")
    NS.Print("  Step 3: Build macros  -> |cff69ccf0/vrkmage macros|r")
    NS.Print("  Step 4: Health check  -> |cff69ccf0/vrkmage diag|r  |  GUI: |cff69ccf0/vrkmage|r")
end

-- #907 Single-Rule Discord Snippet Exporter
function UX:ExportTriggerSnippet()
    local list = (VRKMageDB and VRKMageDB.customTriggers) or {}
    local w = (VRKMageDB and VRKMageDB.customWeights) or {}
    local wParts = {}
    for k, v in pairs(w) do wParts[#wParts + 1] = tostring(k) .. "=" .. tostring(v) end
    NS.Print("|cff69ccf0[Discord Share]|r Triggers: " .. (#list > 0 and table.concat(list, ", ") or "(none)"))
    NS.Print("|cff69ccf0[Discord Share]|r Weights: " .. (#wParts > 0 and table.concat(wParts, ", ") or "(default)"))
end

-- #826 Post-Dungeon Summary Card & #835 Wipe Check
function UX:OnEnterInstance(name)
    DUNGEON_STATE.active = true
    DUNGEON_STATE.startT = GetTime()
    DUNGEON_STATE.name = name or "Instance"
    DUNGEON_STATE.kills = 0
    DUNGEON_STATE.wipes = 0
    DUNGEON_STATE.startGold = NS.Readable(GetMoney and GetMoney()) or 0
end

function UX:OnLeaveInstance()
    if not DUNGEON_STATE.active then return end
    local durM = math.max(1, (GetTime() - DUNGEON_STATE.startT) / 60)
    local curG = NS.Readable(GetMoney and GetMoney()) or DUNGEON_STATE.startGold
    local gGain = math.floor(math.max(0, curG - DUNGEON_STATE.startGold) / 100)
    DUNGEON_STATE.active = false
    if NS.GroupPulseAndPvP and NS.GroupPulseAndPvP.RecordDungeonRun then
        NS.GroupPulseAndPvP:RecordDungeonRun(DUNGEON_STATE.name, durM)
    end
    NS.Print(string.format("|cff33ff99[Dungeon Summary — %s]|r %.0fm | Kills: %d | Wipes: %d | Silver gained: %ds",
        DUNGEON_STATE.name, durM, DUNGEON_STATE.kills, DUNGEON_STATE.wipes, gGain))
end

-- #828 Party Water Counter & #831 Reagent Request Generator
function UX:RecordWaterGiven(playerName)
    if type(playerName) ~= "string" or playerName == "" then return end
    partyWaterGiven[playerName] = (partyWaterGiven[playerName] or 0) + 1
end

function UX:PrintReagentRequest()
    local need = {}
    local pdr = NS.GetItemCountSafe(17020)
    local rtp = NS.GetItemCountSafe(17031)
    local rpt = NS.GetItemCountSafe(17032)
    if pdr < 10 then need[#need + 1] = (10 - pdr) .. "x Arcane Powder" end
    if rtp < 5 then need[#need + 1] = (5 - rtp) .. "x Rune of Teleportation" end
    if rpt < 5 then need[#need + 1] = (5 - rpt) .. "x Rune of Portals" end
    if #need == 0 then
        NS.Print("|cff33ff99Reagents OK!|r Powder/Runes stocked.")
    else
        NS.Print("|cffffcc33Reagent Request:|r Need " .. table.concat(need, ", "))
    end
end

-- #830 Polite Broken Sheep Whisper (opt-in, cooldown gated)
function UX:OnSheepBroken()
    if not (VRKMageDB and VRKMageDB.autoSheepWhisper) then return end
    if not (IsInGroup and IsInGroup()) then return end
    local now = GetTime()
    if (now - lastSheepWhisper) < 15 then return end
    lastSheepWhisper = now
    local chan = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
    if SendChatMessage then pcall(SendChatMessage, "Sheep broke early — careful with AoE/DoTs!", chan) end
end

-- #942 Memory GC Command (/vrkmage gc)
function UX:RunGC()
    local before = 0
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
        local ok, m = pcall(GetAddOnMemoryUsage, NS.ADDON_NAME or "VRK_Mage")
        before = ok and (NS.Readable(m) or 0) or 0
    end
    collectgarbage("collect")
    local after = before
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
        local ok, m = pcall(GetAddOnMemoryUsage, NS.ADDON_NAME or "VRK_Mage")
        after = ok and (NS.Readable(m) or 0) or before
    end
    NS.Print(string.format("|cff69ccf0[VRK GC]|r Memory: %.1f KB -> %.1f KB (freed %.1f KB)", before, after, math.max(0, before - after)))
end

-- #946 Unified Version Banner (/vrkmage version)
function UX:PrintVersions()
    local b = "?"
    if GetBuildInfo then
        local ok, v, bl = pcall(GetBuildInfo)
        if ok then b = tostring(NS.Readable(v) or "") .. "." .. tostring(NS.Readable(bl) or "") end
    end
    NS.Print(string.format("|cffc084ffVRK_Mage v%s|r | WoW Forever Build: %s", NS.GetAddonVersion(), b))
    if NS.GearAndEcoSuite then NS.GearAndEcoSuite:PrintVRKEcosystemCheck() end
end

-- #947 SafeCall Fault Simulator (/vrkmage testfault)
function UX:TestFault()
    if NS.Engine and NS.Engine.SafeCall then
        NS.Engine:SafeCall("TestFault", function() error("Simulated SafeCall fault check") end)
        NS.Print("Check |cff69ccf0/vrkmage errors|r to inspect the captured ring-buffer entry.")
    end
end

function UX:Init()
    -- Lightweight init; UI/events hook through Core.lua
end
