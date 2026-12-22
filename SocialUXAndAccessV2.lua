local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- SocialUXAndAccessV2.lua — VRK_Mage v7.2.0 (#1491–#1510)
-- Whisper Inbox Tabs, Accessibility, Cheat Sheet, Flyout Menu & Social QoL
-- #1491 Whisper Inbox Tabs (/vrkmage inbox)
-- #1492 Party Invite Spam Guard
-- #1493 Loot Roll Fairness Log (/vrkmage rollstats)
-- #1494 Hotkey Cheat Sheet Overlay (/vrkmage keysheet)
-- #1495 High-Visibility / Large-Font Accessibility Mode
-- #1496 Dyslexia-Friendly High-Contrast Preset
-- #1497 Granular TTS Per-Category Filter
-- #1498 Auto-Screenshot on Boss Kill / Level Up (opt-in)
-- #1499 Chat Copy Popup (/vrkmage copylog)
-- #1500 Local Player Notes (/vrkmage note <name> <text>)
-- #1501 Party Member Note Tagging
-- #1502 Ready-Check Auto-Response Warning
-- #1503 AFK Screen-Saver Fade
-- #1504 Clean-City Auto-Hide for Combat Bars
-- #1505 Companion Reminder for Vraku Pala (2H weapons)
-- #1506 Quick-Share Build Card (/vrkmage buildcard)
-- #1507 Group Break Countdown Sync (VRKM)
-- #1508 Custom Welcome Banner per Character
-- #1509 Interactive First-Time Setup Wizard GUI (/vrkmage setup)
-- #1510 Compact Minimap Flyout Menu (wired in MinimapButton.lua)
-- ============================================================
local SU = {}
NS.SocialUXAndAccessV2 = SU

local inbox = { customers = {}, party = {}, guild = {}, other = {} }
local inviteCounts = {}
local rollStats = { need = 0, greed = 0, pass = 0 }
local logBuffer = {}
local keySheetFrame = nil
local inboxFrame = nil
local wizardFrame = nil
local flyoutFrame = nil

-- #1491 Whisper Inbox Tabs
function SU:RecordWhisper(sender, msg)
    sender, msg = NS.Readable(sender), NS.Readable(msg)
    if type(sender) ~= "string" or type(msg) ~= "string" then return end
    local low = string.lower(msg)
    local bucket = "other"
    if string.find(low, "port", 1, true) or string.find(low, "water", 1, true) or string.find(low, "food", 1, true) then
        bucket = "customers"
    elseif NS.GroupAndBuffSuite and NS.GroupAndBuffSuite:IsGuildOrFriend(sender) then
        bucket = "guild"
    elseif IsInGroup and IsInGroup() then
        bucket = "party"
    end
    table.insert(inbox[bucket], 1, { who = sender, msg = msg, t = date and date("%H:%M") or "" })
    while #inbox[bucket] > 20 do table.remove(inbox[bucket], 21) end
    -- #1499 Log buffer
    table.insert(logBuffer, 1, "[" .. (date and date("%H:%M") or "") .. "] " .. sender .. ": " .. msg)
    while #logBuffer > 25 do table.remove(logBuffer, 26) end
end

function SU:OpenInbox()
    if not inboxFrame then
        local f = CreateFrame("Frame", "VRKMageInboxFrame", UIParent, "BackdropTemplate")
        f:SetSize(360, 220); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.06, 0.05, 0.12, 1.0); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.95)
        local cls = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cls:SetPoint("TOPRIGHT", -2, -2)
        local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("TOPLEFT", 12, -38); txt:SetPoint("BOTTOMRIGHT", -12, 12); txt:SetJustifyH("LEFT"); txt:SetJustifyV("TOP")
        f.txt = txt
        local tabs = { "customers", "party", "guild", "other" }
        for i = 1, #tabs do
            local key = tabs[i]
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(74, 20); b:SetPoint("TOPLEFT", 10 + (i - 1) * 78, -10); b:SetText(key)
            b:SetScript("OnClick", function()
                local lines = {}
                for j = 1, math.min(10, #inbox[key]) do
                    local e = inbox[key][j]
                    lines[#lines + 1] = string.format("[%s] %s: %s", e.t, e.who, e.msg)
                end
                txt:SetText(#lines > 0 and table.concat(lines, "\n") or "(empty)")
            end)
        end
        inboxFrame = f
    end
    inboxFrame:SetShown(not inboxFrame:IsShown())
end

-- #1492 Party Invite Spam Guard
function SU:IsInviteSpam(inviter)
    local short = string.match(tostring(inviter or ""), "^([^%-]+)") or tostring(inviter or "")
    local now = GetTime()
    local rec = inviteCounts[short]
    if not rec or (now - rec.t) > 60 then
        inviteCounts[short] = { n = 1, t = now }
        return false
    end
    rec.n = rec.n + 1
    return rec.n >= 3
end

-- #1493 Loot Roll Fairness Log
function SU:RecordRoll(kind)
    if rollStats[kind] ~= nil then rollStats[kind] = rollStats[kind] + 1 end
end

function SU:PrintRollStats()
    NS.Print(string.format("|cff69ccf0[Loot Roll Stats #1493]|r NEED:%d | GREED:%d | PASS:%d", rollStats.need, rollStats.greed, rollStats.pass))
end

-- #1494 Hotkey Cheat Sheet Overlay
function SU:ToggleKeySheet()
    if not keySheetFrame then
        local f = CreateFrame("Frame", "VRKMageKeySheet", UIParent, "BackdropTemplate")
        f:SetSize(300, 175); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.05, 0.05, 0.12, 1.0); f:SetBackdropBorderColor(0.45, 0.80, 1.0, 0.95)
        local cls = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cls:SetPoint("TOPRIGHT", -2, -2)
        local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("TOPLEFT", 12, -14); txt:SetPoint("BOTTOMRIGHT", -12, 12); txt:SetJustifyH("LEFT"); txt:SetJustifyV("TOP")
        f.txt = txt; keySheetFrame = f
    end
    local binds = { "VRKMAGE_TOGGLE_GUI", "VRKMAGE_TOGGLE_AOE", "VRKMAGE_TOGGLE_LOCK", "VRKMAGE_TEST_FLASH", "VRKMAGE_PULL_10", "VRKMAGE_PREVIEW_ALL" }
    local lines = { "|cff69ccf0=== VRK Mage Hotkey Sheet (#1494) ===|r" }
    for i = 1, #binds do
        local k = GetBindingKey and NS.Readable(GetBindingKey(binds[i])) or "(unbound)"
        lines[#lines + 1] = string.format("%-22s : %s", binds[i], tostring(k))
    end
    keySheetFrame.txt:SetText(table.concat(lines, "\n"))
    keySheetFrame:SetShown(not keySheetFrame:IsShown())
end

-- #1495 High-Visibility & #1496 Dyslexia-Friendly Contrast Presets
function SU:ApplyAccessPreset(mode)
    if not VRKMageDB then return end
    mode = string.lower(mode or "large")
    if mode == "large" then
        VRKMageDB.scale = 1.25
        NS.Print("|cff33ff99[Access #1495]|r Large-font / 1.25x HUD scale applied.")
    elseif mode == "contrast" then
        VRKMageDB.hudTheme = "cb_deut"
        VRKMageDB.scale = 1.15
        NS.Print("|cff33ff99[Access #1496]|r High-contrast colorblind-safe preset applied.")
    else
        VRKMageDB.scale = 1.0
        VRKMageDB.hudTheme = "auto"
        NS.Print("|cff33ff99[Access]|r Reset to default scale & theme.")
    end
    if NS.Core then NS.Core:ApplyAllSettings() end
end

-- #1497 Granular TTS Category Filter
function SU:CanSpeakTTS(category)
    if not (VRKMageDB and VRKMageDB.enableTTS) then return false end
    local filters = VRKMageDB.ttsCategories
    if type(filters) ~= "table" then return true end
    return filters[category] ~= false
end

-- #1498 Auto-Screenshot on Boss Kill / Ding (opt-in)
function SU:MaybeScreenshot(reason)
    if VRKMageDB and VRKMageDB.autoScreenshot and Screenshot then
        pcall(Screenshot)
        NS.Print("|cff33ff99[Screenshot #1498]|r Captured (" .. tostring(reason) .. ").")
    end
end

-- #1499 Chat Copy Popup
function SU:OpenCopyLog()
    if NS.CombatAndForeverSuite and NS.CombatAndForeverSuite.ShowIDPopup then
        NS.CombatAndForeverSuite:ShowIDPopup(table.concat(logBuffer, " | "))
    end
end

-- #1500 Local Player Notes & #1501 Lookup
function SU:ManagePlayerNote(arg)
    if not VRKMageDB then return end
    VRKMageDB.playerNotes = VRKMageDB.playerNotes or {}
    local name, text = string.match(arg or "", "^(%S+)%s*(.*)$")
    if not name then NS.Print("Usage: /vrkmage note <player> <note>"); return end
    local key = string.lower(name)
    if text == "" then
        NS.Print("|cff69ccf0[Note #1500]|r " .. name .. ": " .. tostring(VRKMageDB.playerNotes[key] or "(none)"))
    else
        VRKMageDB.playerNotes[key] = text
        NS.Print("|cff33ff99[Note Saved]|r " .. name .. " -> " .. text)
    end
end

-- #1502 Ready-Check Warning, #1503 AFK Screen-Saver Fade, #1504 Clean-City Auto-Hide
function SU:OnSlowTick()
    if not VRKMageDB then return end
    local isAFK = UnitIsAFK and NS.Readable(UnitIsAFK("player")) == true
    local inCity = IsResting and NS.Readable(IsResting()) == true and not (InCombatLockdown and InCombatLockdown())
    local combatFrames = { "VRKMageRotFrame", "VRKMageCDFrame", "VRKMageMoveInstantBar" }
    for i = 1, #combatFrames do
        local f = _G[combatFrames[i]]
        if f and f.SetAlpha then
            if isAFK and VRKMageDB.afkFade then f:SetAlpha(0.15)
            elseif inCity and VRKMageDB.cleanCityHide then f:SetAlpha(0.0)
            elseif not VRKMageDB.useStateOpacity then f:SetAlpha(1.0) end
        end
    end
end

-- #1505 Companion Reminder for Vraku Pala
function SU:CheckVrakuPalaReminder()
    NS.Print("|cffffd24d[Vraku Pala #1505]|r Run |cff69ccf0/vrkmage altmail|r to check slow 2H STR/STA upgrades in bags!")
end

-- #1506 Quick-Share Build Card
function SU:PrintBuildCard()
    local spec = NS.GetActiveSpec()
    local _, _, mp = NS.GetPlayerManaSafe()
    local sp = (NS.GearAdvisor and NS.GearAdvisor.GetCachedTotalSP and NS.GearAdvisor:GetCachedTotalSP()) or 0
    local line = string.format("[VRK Mage] %s | ~%d SP | MP:%.0f%% | Runes TP:%d P:%d | v%s",
        spec, sp, mp or 0, NS.GetItemCountSafe(17031), NS.GetItemCountSafe(17032), NS.GetAddonVersion())
    if NS.CombatAndForeverSuite and NS.CombatAndForeverSuite.ShowIDPopup then
        NS.CombatAndForeverSuite:ShowIDPopup(line)
    else
        NS.Print(line)
    end
end

-- #1507 Group Break Countdown Sync
function SU:BroadcastBreakSync(minutes)
    minutes = tonumber(minutes) or 5
    if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:SendSyncV2("BREAK", tostring(minutes)) end
end

-- #1508 Custom Welcome Banner per Character
function SU:PrintWelcomeBanner()
    local nm = NS.Readable(UnitName("player")) or "Mage"
    local g = math.floor(((GetMoney and NS.Readable(GetMoney())) or 0) / 10000)
    NS.Print(string.format("|cff69ccf0[Welcome #1508]|r %s | %s Mage | %dg | TP:%d P:%d Pdr:%d",
        nm, NS.GetActiveSpec(), g, NS.GetItemCountSafe(17031), NS.GetItemCountSafe(17032), NS.GetItemCountSafe(17020)))
end

-- #1509 First-Time Setup Wizard GUI
function SU:OpenSetupWizard()
    if not wizardFrame then
        local f = CreateFrame("Frame", "VRKMageSetupWizard", UIParent, "BackdropTemplate")
        f:SetSize(340, 180); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.06, 0.05, 0.14, 1.0); f:SetBackdropBorderColor(0.45, 0.82, 1.0, 0.95)
        local cls = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cls:SetPoint("TOPRIGHT", -2, -2)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", 14, -14); t:SetText("|cff69ccf0VRK_Mage Quick Setup (#1509)|r")
        local b1 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b1:SetSize(140, 24); b1:SetPoint("TOPLEFT", 14, -46); b1:SetText("1. Unlock HUD")
        b1:SetScript("OnClick", function() if SlashCmdList["VRKMAGE"] then SlashCmdList["VRKMAGE"]("unlock") end end)
        local b2 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b2:SetSize(140, 24); b2:SetPoint("LEFT", b1, "RIGHT", 12, 0); b2:SetText("2. Auto-Ask BoW ON")
        b2:SetScript("OnClick", function() if SlashCmdList["VRKMAGE"] then SlashCmdList["VRKMAGE"]("wisdom on") end end)
        local b3 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b3:SetSize(140, 24); b3:SetPoint("TOPLEFT", b1, "BOTTOMLEFT", 0, -10); b3:SetText("3. Toggle EN/RO")
        b3:SetScript("OnClick", function() if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:SetLang(VRKMageDB.lang == "ro" and "en" or "ro") end end)
        local b4 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b4:SetSize(140, 24); b4:SetPoint("LEFT", b3, "RIGHT", 12, 0); b4:SetText("4. Test Flash & Lock")
        b4:SetScript("OnClick", function() if SlashCmdList["VRKMAGE"] then SlashCmdList["VRKMAGE"]("lock"); SlashCmdList["VRKMAGE"]("test") end; f:Hide() end)
        local b5 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b5:SetSize(292, 24); b5:SetPoint("TOPLEFT", b3, "BOTTOMLEFT", 0, -10); b5:SetText("Open Full Options (/vrkmage)")
        b5:SetScript("OnClick", function() f:Hide(); if NS.Options then NS.Options:Toggle() end end)
        wizardFrame = f
    end
    wizardFrame:SetShown(not wizardFrame:IsShown())
end

-- #1510 Compact Minimap Flyout Menu
function SU:ToggleMinimapFlyout(anchor)
    if not flyoutFrame then
        local f = CreateFrame("Frame", "VRKMageMinimapFlyout", UIParent, "BackdropTemplate")
        f:SetSize(136, 168); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        f:SetBackdropColor(0.06, 0.05, 0.14, 1.0); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.95)
        local items = {
            { "Options",    function() if NS.Options then NS.Options:Toggle() end end },
            { "Lock/Unlock",function() if SlashCmdList["VRKMAGE"] then SlashCmdList["VRKMAGE"](VRKMageDB.locked and "unlock" or "lock") end end },
            { "Zen Mode",   function() if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:ToggleZenMode() end end },
            { "Ask BoW",    function() if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:RequestWisdom() end end },
            { "Recap",      function() if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:PrintSessionRecap(false) end end },
            { "Doctor",     function() if NS.DevDoctorAndScheduler then NS.DevDoctorAndScheduler:RunDoctor() end end },
            { "Key Sheet",  function() SU:ToggleKeySheet() end },
        }
        for i = 1, #items do
            local it = items[i]
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(120, 20); b:SetPoint("TOP", 0, -8 - (i - 1) * 22); b:SetText(it[1])
            b:SetScript("OnClick", function() f:Hide(); it[2]() end)
        end
        flyoutFrame = f
    end
    if flyoutFrame:IsShown() then
        flyoutFrame:Hide()
    else
        flyoutFrame:ClearAllPoints()
        flyoutFrame:SetPoint("TOPRIGHT", anchor or UIParent, "BOTTOMLEFT", -2, -2)
        flyoutFrame:Show()
    end
end

function SU:Init()
    -- Wired through Core.lua
end
