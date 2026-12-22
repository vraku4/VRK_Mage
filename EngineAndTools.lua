local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- EngineAndTools.lua — Domain 12 (#556–#600)
-- Action-Bar Glow Bridge, Custom Triggers, Schema Migration, Backups,
-- Safe Error Boundary, Memory/CPU Profiler, Secret Telemetry, Spellbook Dump,
-- Localization (EN/RO), TTS Optional, Mini Dock, Config Diff, Build Detector,
-- Compatibility Bridges (VRK_QoL / VRK_Hub / DBM / BigWigs)
-- ============================================================
local ENG = {}
NS.Engine = ENG

-- #574 Localization base (EN/RO)
NS.L = {
    en = { loaded = "Loaded", locked = "Locked", unlocked = "Unlocked" },
    ro = { loaded = "Incarcat", locked = "Blocat", unlocked = "Deblocat" },
}

-- #580 Once-per-version changelog
local CURRENT_DB_VER = 6
local CHANGELOG = {
    ["6.0.0"] = "v6.0.0: Added SpecMastery, ManaEconomy, HUDPolish, Encounters, PvPPlaybooks, EconomyAndTravel, EngineAndTools & Bindings.xml.",
    ["6.1.0"] = "v6.1.0: Hardened secret-value calls, added ExtrasUI, AH/Mail arrows, Hit Cap bar, Saved-Set guard, ElvUI/Bagnon arrows, Decurse tooltips, Multi-bar glow & Base64 export.",
    ["6.2.0"] = "v6.2.0: Party Mana mini-bar, interactive Portal Shop rows (Inv/W), 1-click Backup Rollback, Reset Single Tab, MultiBar5-7 glow, GuildBank/BetterBags/ArkInventory/Modern AH compat, Font Picker & DISPLAY_SIZE_CHANGED.",
    ["6.3.0"] = "v6.3.0: Live Strat 45m bar, Shared Potion CD check, Hardcore-Safe mode, Wand & Trainer/Mount guides, Swap history, Taxi/WorldMap auto-hide & docs/API.md.",
    ["6.4.0"] = "v6.4.0: ScrollAndDiag Wave 1 (#601-#620, #699-#700): Scroll Codex, Sheep-backfire & Library Study 1h timer, Comprehension Tier bar, Bag scroll highlights, Taint detector, /vrkmage auras/errors/diag/testalert, Buff TTL & Restricted badge.",
    ["6.5.0"] = "v6.5.0: Added LevelingSuite, CombatTelemetry (timeline + grade + simrot), GearAndEcoSuite (altLedger, cloth/portal profit, vrkcheck) & UXAndGroupSuite (presets, res, clean, snooze, wizard, gc, version) (#701-#950).",
    ["6.6.0"] = "v6.6.0: Added GroupPulseAndPvP (Group Pulse strip, AI expiry sort, Poly DR, Escape Kit, Mage friends, Raid Mark) & ConfigAndEnginePlus (Quick Tools Launcher, Bench, Compact, FixPos, Cmp, GearSum, DiagBundle, Daily Backups).",
    ["6.7.0"] = "v6.7.0: Added 100 upgrades (#951-#1050) across CombatIntelPlus, SessionAnalytics, MacroAndPrepSuite, SocialAndWorldSuite & UXPolishAndDevSuite! Type /vrkmage changelog or /vrkmage v67.",
    ["6.8.0"] = "v6.8.0: Added 60 Arcane Mage upgrades (#1051-#1110) across ArcaneMasteryPlus, ArcaneEconomyAndSpells & ArcaneUtilityAndUI! Type /vrkmage arcane or /vrkmage arcanecheck.",
    ["6.9.0"] = "v6.9.0: Added 60 Fire Mage upgrades (#1111-#1170) across FireMasteryPlus, FireAoEAndEconomy & FireUtilityAndUI! Type /vrkmage fire or /vrkmage firecheck.",
    ["7.0.0"] = "v7.0.0: Added 60 Frost Mage upgrades (#1171-#1230) — Full 3-Spec Trilogy COMPLETE! Type /vrkmage frost, /vrkmage frostcheck or /vrkmage trilogy.",
    ["7.0.1"] = "v7.0.1: Audit pass — eliminated default HUD overlaps, hardened secret-safe combat checks (NS.CheckCloseRangeSafe, UnitIsUnit pcall) & expanded /vrkmage auditpos.",
    ["7.1.0"] = "v7.1.0: Added 100 upgrades (#1231-#1330) across GroupAndBuffSuite, CombatAndForeverSuite, GearPvPEcoSuite, UXLocaleAndEcoSuite, DevDoctorAndScheduler, 10-tab Options GUI, VRK_Paladin silent handshake & external tools/!",
    ["7.2.0"] = "v7.2.0: Added 200 upgrades (#1331-#1530) across RaidEncountersV2, SpecDeepMasteryV2, LevelingAndEcoV2, GearAndPvPV2, SocialUXAndAccessV2, ArchAndDevOpsV2, NS.COMMANDS hash router, Minimap flyout & CI/release scripts!",
}

-- #568 Safe Error Boundary with rate limit & #615 ring-buffer (last 10 errors)
local errCounts = {}
local errLog = {}
function ENG:SafeCall(tag, fn, ...)
    local ok, res = pcall(fn, ...)
    if not ok then
        local now = GetTime()
        table.insert(errLog, 1, { t = date and date("%H:%M:%S") or "", tag = tostring(tag), msg = tostring(res) })
        if #errLog > 10 then table.remove(errLog, 11) end
        local last = errCounts[tag] or 0
        if (now - last) >= 30 then
            errCounts[tag] = now
            NS.Print("|cffff4444[SafeCall " .. tostring(tag) .. "]|r " .. tostring(res))
        end
    end
    return ok, res
end

function ENG:GetErrorCount()
    return #errLog
end

function ENG:PrintErrors(clear)
    if clear then
        wipe(errLog)
        NS.Print("SafeCall error log cleared.")
        return
    end
    if #errLog == 0 then
        NS.Print("|cff33ff99SafeCall Error Log: 0 errors!|r")
        return
    end
    NS.Print(string.format("|cffff6655=== SafeCall Errors (last %d) ===|r", #errLog))
    for i = 1, #errLog do
        local e = errLog[i]
        NS.Print(string.format("  [%s] %s: %s", e.t, e.tag, e.msg))
    end
end

-- #564 Schema Migration & #566 Auto-Backup last 3 profiles
function ENG:RunMigrations()
    if type(VRKMageDB) ~= "table" then return end
    local oldVer = VRKMageDB.dbVersion or 4
    if oldVer < CURRENT_DB_VER then
        VRKMageDB.profileBackups = VRKMageDB.profileBackups or {}
        table.insert(VRKMageDB.profileBackups, 1, {
            ver = oldVer,
            t = date and date("%Y-%m-%d %H:%M") or "",
            scale = VRKMageDB.scale,
            specOverride = VRKMageDB.specOverride,
        })
        if #VRKMageDB.profileBackups > 3 then table.remove(VRKMageDB.profileBackups, 4) end
        VRKMageDB.dbVersion = CURRENT_DB_VER
    end

    -- #584 Duplicate-feature harmony with VRK_QoL
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "VRK_QoL")
        if ok and NS.Readable(loaded) == true then
            self.hasVRKQoL = true
            if VRKMageDB.autoRepair then
                NS.Print("|cffffcc33Note:|r VRK_QoL is also loaded — disable duplicate Auto-Repair in one addon if desired.")
            end
        end
    end

    -- #599 WoW Forever build detector
    if GetBuildInfo then
        local ok, ver, build = pcall(GetBuildInfo)
        if ok then
            local bStr = tostring(NS.Readable(ver) or "") .. "." .. tostring(NS.Readable(build) or "")
            if VRKMageDB.lastClientBuild and VRKMageDB.lastClientBuild ~= bStr then
                NS.Print("|cffffcc33New WoW Forever build detected (" .. bStr .. ")!|r Run |cff69ccf0/vrkmage selftest|r.")
            end
            VRKMageDB.lastClientBuild = bStr
        end
    end

    -- #580 Once-per-version changelog
    local curVer = NS.GetAddonVersion()
    if VRKMageDB.lastSeenVersion ~= curVer then
        VRKMageDB.lastSeenVersion = curVer
        if CHANGELOG[curVer] then
            NS.Print("|cff33ff99" .. CHANGELOG[curVer] .. "|r")
        end
    end
end

-- #575 Optional Text-to-Speech alert
function ENG:Speak(text)
    if VRKMageDB and VRKMageDB.enableTTS and C_VoiceChat and C_VoiceChat.SpeakText and type(text) == "string" then
        pcall(C_VoiceChat.SpeakText, 0, text, 1, 1, 100)
    end
end

-- #569 CPU/Memory Micro-Profiler (/vrkmage perf)
function ENG:PrintPerf()
    local memKB = 0
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
        local ok, m = pcall(GetAddOnMemoryUsage, NS.ADDON_NAME or "VRK_Mage")
        memKB = ok and (NS.Readable(m) or 0) or 0
    end
    local fps = GetFramerate and NS.Readable(GetFramerate()) or 0
    local _, _, homeMS, worldMS = 0, 0, 0, 0
    if GetNetStats then
        local ok, h, w
        ok, _, _, h, w = pcall(GetNetStats)
        if ok then homeMS, worldMS = NS.Readable(h) or 0, NS.Readable(w) or 0 end
    end
    NS.Print(string.format("|cff69ccf0=== VRK Mage Perf ===|r Mem: |cff33ff99%.1f KB|r | FPS: %.0f | Ping: %d/%dms", memKB, fps, homeMS, worldMS))
end

-- #572 Secret-Value Telemetry (/vrkmage secrets)
function ENG:PrintSecretAudit()
    local function Check(label, fn, ...)
        if not fn then return { label, false } end
        local ok, val = pcall(fn, ...)
        if not ok then return { label, true } end
        return { label, NS.IsSecret(val) }
    end
    local hasTarget = UnitExists("target")
    local checks = {
        Check("UnitPower(player)",   UnitPower, "player", 0),
        Check("UnitHealth(player)",  UnitHealth, "player"),
        hasTarget and Check("UnitHealth(target)",  UnitHealth, "target") or { "UnitHealth(target)", false },
        hasTarget and Check("UnitName(target)",    UnitName, "target") or { "UnitName(target)", false },
        hasTarget and Check("UnitCasting(target)", UnitCastingInfo, "target") or { "UnitCasting(target)", false },
    }
    NS.Print("|cffc084ff=== Secret-Value Telemetry ===|r")
    for i = 1, #checks do
        NS.Print(string.format("  %-22s: %s", checks[i][1], checks[i][2] and "|cffff5555SECRET|r" or "|cff33ff99READABLE|r"))
    end
    if NS.Core and NS.Core.GetCachedAuras then
        local bf = NS.Core:GetCachedAuras()
        local cnt = 0
        for _ in pairs(bf or {}) do cnt = cnt + 1 end
        NS.Print(string.format("  PlayerBuffs=%d (kept=%d) | idxRestr=%s | dirRestr=%s | frostArmor=%s | ai=%s | combat=%s",
            cnt, NS.Core.buffsPreserved or 0,
            tostring(NS.Core.auraIndexRestricted == true), tostring(NS.Core.buffsRestricted == true),
            tostring(bf and bf["frost armor"] ~= nil), tostring(bf and bf["arcane intellect"] ~= nil),
            tostring((InCombatLockdown and InCombatLockdown()) and true or false)))
    end
end

-- #573 Spellbook Auto-Dump (/vrkmage dump)
function ENG:DumpMageSpells()
    local count = 0
    NS.Print("|cff69ccf0=== Known Spellbook Snapshot ===|r")
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local ok, numLines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
        if ok and type(NS.Readable(numLines)) == "number" then
            for i = 1, NS.Readable(numLines) do
                local okI, info = pcall(C_SpellBook.GetSpellBookSkillLineInfo, i)
                if okI and info and info.numSpellBookItems then
                    for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                        local okB, item = pcall(C_SpellBook.GetSpellBookItemInfo, slot, Enum.SpellBookSpellBank.Player)
                        if okB and item and item.spellID then
                            count = count + 1
                            if count <= 15 then
                                NS.Print(string.format("  [%d] %s", NS.Readable(item.spellID) or 0, tostring(NS.Readable(item.name) or "?")))
                            end
                        end
                    end
                end
            end
        end
    end
    NS.Print(string.format("  Total player spells detected: %d (showing first 15)", count))
end

-- #594 Live Config Diff Viewer (/vrkmage diff)
function ENG:PrintConfigDiff()
    if not VRKMageDB or not NS.DEFAULTS then return end
    local diffs = {}
    for k, dv in pairs(NS.DEFAULTS) do
        if type(dv) ~= "table" and VRKMageDB[k] ~= nil and VRKMageDB[k] ~= dv then
            diffs[#diffs + 1] = string.format("%s=%s (def %s)", k, tostring(VRKMageDB[k]), tostring(dv))
        end
    end
    table.sort(diffs)
    NS.Print(string.format("|cff69ccf0=== Config Diff (%d changed) ===|r", #diffs))
    for i = 1, math.min(20, #diffs) do NS.Print("  " .. diffs[i]) end
end

-- #581 Bug Snapshot Generator (/vrkmage bug)
function ENG:PrintBugSnapshot()
    local ver = NS.GetAddonVersion()
    local bVer, bNum = "?", "?"
    if GetBuildInfo then
        local ok, a, b = pcall(GetBuildInfo)
        if ok then bVer, bNum = tostring(NS.Readable(a)), tostring(NS.Readable(b)) end
    end
    NS.Print(string.format("[BUG SNAPSHOT] VRK_Mage v%s | Build %s.%s | Spec=%s | SecretPower=%s | VRK_QoL=%s",
        ver, bVer, bNum, NS.GetActiveSpec(), tostring(NS.IsSecret(UnitPower("player", 0))), tostring(self.hasVRKQoL == true)))
end

-- #561 Custom WeakAuras-Free Trigger Engine (/vrkmage trigger add <buffname>)
function ENG:ManageTriggers(sub, arg)
    if not VRKMageDB then return end
    VRKMageDB.customTriggers = VRKMageDB.customTriggers or {}
    sub = string.lower(sub or "")
    if sub == "add" and arg and arg ~= "" then
        VRKMageDB.customTriggers[string.lower(arg)] = arg
        NS.Print("|cff33ff99Added custom missing-buff trigger:|r " .. arg)
    elseif sub == "remove" and arg and arg ~= "" then
        VRKMageDB.customTriggers[string.lower(arg)] = nil
        NS.Print("Removed trigger: " .. arg)
    else
        local list = {}
        for _, v in pairs(VRKMageDB.customTriggers) do list[#list + 1] = v end
        NS.Print("Custom missing-buff triggers: " .. (#list > 0 and table.concat(list, ", ") or "(none) — use /vrkmage trigger add <Buff Name>"))
    end
end

function ENG:EvaluateCustomTriggers(buffs)
    if not VRKMageDB or not VRKMageDB.customTriggers or not (InCombatLockdown and InCombatLockdown()) then return nil end
    for low, nice in pairs(VRKMageDB.customTriggers) do
        if not (buffs and buffs[low]) then
            return "|cffffaa33MISSING TRIGGER: " .. nice .. "!|r", 1.0, 0.70, 0.20
        end
    end
    return nil
end

-- #559 Action-Button Native Highlight Glow matching Rotation.currentNow!
local activeGlowBtn = nil
function ENG:UpdateActionBarGlow()
    if not VRKMageDB or not VRKMageDB.rotNativeGlow then
        if activeGlowBtn and ActionButton_HideOverlayGlow then pcall(ActionButton_HideOverlayGlow, activeGlowBtn); activeGlowBtn = nil end
        return
    end
    local act = NS.Rotation and NS.Rotation.currentNow
    local wantSpell = act and act.spell or nil
    if not wantSpell or not ActionButton_ShowOverlayGlow or not GetActionInfo then return end

    local foundBtn = nil
    local barPrefixes = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }
    for b = 1, #barPrefixes do
        for i = 1, 12 do
            local btn = _G[barPrefixes[b] .. i]
            if btn and btn.action then
                local ok, aType, id = pcall(GetActionInfo, btn.action)
                if ok and NS.Readable(aType) == "spell" and NS.Readable(id) then
                    if NS.GetSpellInfoSafe(id) == wantSpell then foundBtn = btn; break end
                end
            end
        end
        if foundBtn then break end
    end
    if foundBtn ~= activeGlowBtn then
        if activeGlowBtn and ActionButton_HideOverlayGlow then pcall(ActionButton_HideOverlayGlow, activeGlowBtn) end
        if foundBtn then pcall(ActionButton_ShowOverlayGlow, foundBtn) end
        activeGlowBtn = foundBtn
    end
end

-- #591 VRK Mini Dock (4 quick buttons!)
function ENG:InitMiniDock()
    if self.dock then return end
    local d = CreateFrame("Frame", "VRKMageMiniDock", UIParent, "BackdropTemplate")
    d:SetSize(134, 24)
    d:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -16, 16)
    d:SetMovable(true); d:EnableMouse(true); d:RegisterForDrag("LeftButton"); d:SetClampedToScreen(true)
    d:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    d:SetBackdropColor(0.06, 0.05, 0.12, 0.85); d:SetBackdropBorderColor(0.55, 0.42, 0.92, 0.80)
    d:SetScript("OnDragStart", function(sf) sf:StartMoving() end)
    d:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing() end)
    local btns = {
        { lbl = "GUI", fn = function() if NS.Options then NS.Options:Toggle() end end },
        { lbl = "Lck", fn = function() VRKMageDB.locked = not VRKMageDB.locked; if NS.Core then NS.Core:ApplyAllSettings() end end },
        { lbl = "AoE", fn = function() VRKMageDB.rotAoE = not VRKMageDB.rotAoE; if NS.Rotation then NS.Rotation:UpdateAoEButton() end end },
        { lbl = "BiS", fn = function() if NS.GearAdvisor then NS.GearAdvisor:PrintGearAudit() end end },
    }
    for i, b in ipairs(btns) do
        local bt = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
        bt:SetSize(30, 18); bt:SetPoint("LEFT", d, "LEFT", 3 + (i - 1) * 32, 0)
        bt:SetText(b.lbl); bt:SetScript("OnClick", b.fn)
    end
    d:SetShown(VRKMageDB and VRKMageDB.showMiniDock == true)
    self.dock = d
end

-- #558 Blizzard Options Settings Registration
function ENG:RegisterBlizzardSettings()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    if self.blizzPanel then return end
    local panel = CreateFrame("Frame", "VRKMageBlizzPanel")
    local t = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16); t:SetText("|cff69ccf0VRK|r |cffff80ffMage|r v" .. NS.GetAddonVersion())
    local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sub:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -10); sub:SetText("Click below or type /vrkmage to open the full 7-tab VRK Mage configuration GUI.")
    local btn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btn:SetSize(180, 26); btn:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -14); btn:SetText("Open VRK Mage Options")
    btn:SetScript("OnClick", function() if NS.Options then NS.Options:Toggle() end end)
    local cat = Settings.RegisterCanvasLayoutCategory(panel, "VRK Mage")
    Settings.RegisterAddOnCategory(cat)
    self.blizzPanel = panel
end

-- #556 Context-aware Slash Help
function ENG:PrintHelp(topic)
    topic = string.lower(topic or "")
    if topic == "gear" then
        NS.Print("Gear Cmds: gear | bis [add/remove ID] | eqstats | weights <preset> | bankgear | vault | buildres <FR|FrR|NR|SR> | lootlog | cons | junk")
    elseif topic == "pvp" then
        NS.Print("PvP Cmds: pvp | duels [reset] | matchup <class> | kos [add/remove name]")
    elseif topic == "raid" then
        NS.Print("Raid Cmds: pull [s] | break [m] | raidlog | raidcheck | innervate | wisdom [on|off|whisper|party] | decurses | runs | shoplist | keys | attune | spots | grind | tips")
    else
        NS.Print("Topics: /vrkmage help gear | pvp | raid | Tools: tools | diag | diagbundle | bench | compact | fixpos | gearsum | cmp | grouppulse | aicheck | polydr | escapekit | magefriends | mark | level | telemetry | eco | preset | clean")
    end
end

-- #598 Public Addon API Registry
NS.API = {
    GetVersion = NS.GetAddonVersion,
    GetActiveSpec = NS.GetActiveSpec,
    GetManaSafe = NS.GetPlayerManaSafe,
    IsSecret = NS.IsSecret,
    Readable = NS.Readable,
}

function ENG:Init()
    self:RunMigrations()
    self:InitMiniDock()
    self:RegisterBlizzardSettings()
end
