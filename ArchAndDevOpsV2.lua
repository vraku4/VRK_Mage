local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- ArchAndDevOpsV2.lua — VRK_Mage v7.2.0 (#1511–#1530)
-- Memory Watcher, GC Smoother, Event Recorder, Plugin API, Router & DevOps
-- #1511 Lua Memory Leak Watcher (/vrkmage memwatch)
-- #1512 Incremental GC Smoother (OOC/City only)
-- #1513 Compact Snapshot Encoding Helper (RLE-lite)
-- #1514 Automated In-Game Regression Runner (/vrkmage regression)
-- #1515 Event Recorder & Replayer (/vrkmage eventrec)
-- #1516 Per-Module Enable/Disable Flags
-- #1517 Frame Strata Conflict Inspector (/vrkmage stratacheck)
-- #1518 Secret-Value Simulation Toggle (/vrkmage simsecret)
-- #1519 Safe Rollback Stack (last 5 schema backups, /vrkmage dbrollback)
-- #1520 Public Plugin API (VRK_Mage_API global)
-- #1521 Unified CI Runner (tools/run_all_checks.ps1)
-- #1522 Unused DEFAULTS Detector (tools/audit_defaults_events.py)
-- #1523 Unregistered Event Detector (tools/audit_defaults_events.py)
-- #1524 Localization Missing-Key Checker (tools/audit_defaults_events.py)
-- #1525 Colorblind Screenshot Test Checklist (/vrkmage cbcheck)
-- #1526 Modular Hash Slash-Command Router Table (NS.COMMANDS)
-- #1527 AddOn Dependency Health Check (/vrkmage deps)
-- #1528 Zero-Alloc Hot-Path Audit (tools/audit_defaults_events.py)
-- #1529 Changelog Version Filter (/vrkmage cl <ver>)
-- #1530 Release Packaging Script (tools/package_release.ps1)
-- ============================================================
local AD = {}
NS.ArchAndDevOpsV2 = AD

local memBaselineKB = 0
local lastMemCheck = 0
local lastGCSmooth = 0
local eventBuf = {}
local recordingEvents = false
local plugins = {}
local simSecretActive = false

-- #1526 Modular Slash-Command Hash Router Table
NS.COMMANDS = NS.COMMANDS or {}
function NS.RegisterCommand(name, fn)
    if type(name) == "string" and type(fn) == "function" then
        NS.COMMANDS[string.lower(name)] = fn
    end
end

-- #1511 Lua Memory Leak Watcher
function AD:CheckMemoryUsage(forcePrint)
    if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return end
    local okU = pcall(UpdateAddOnMemoryUsage)
    local okM, kb = pcall(GetAddOnMemoryUsage, ADDON_NAME)
    kb = (okU and okM and type(NS.Readable(kb)) == "number") and NS.Readable(kb) or 0
    if memBaselineKB == 0 then memBaselineKB = kb end
    local growthMB = (kb - memBaselineKB) / 1024
    if forcePrint then
        NS.Print(string.format("|cff69ccf0[Mem Watch #1511]|r %.2f MB (baseline %.2f MB, delta %+.2f MB)", kb / 1024, memBaselineKB / 1024, growthMB))
    elseif growthMB >= 5.0 then
        memBaselineKB = kb
        NS.Print(string.format("|cffffaa33[Mem Leak Warn #1511]|r +%.1f MB growth detected!", growthMB))
    end
end

-- #1512 Incremental GC Smoother (OOC/City only)
function AD:MaybeSmoothGC()
    if InCombatLockdown and InCombatLockdown() then return end
    if not (IsResting and NS.Readable(IsResting()) == true) then return end
    local now = GetTime()
    if (now - lastGCSmooth) < 300 then return end
    lastGCSmooth = now
    if collectgarbage then pcall(collectgarbage, "step", 200) end
end

-- #1513 Compact Snapshot Encoding Helper
function AD:CompactEncode(str)
    if type(str) ~= "string" then return "" end
    local out = string.gsub(str, "(%s)%1+", "%1")
    return out
end

-- #1514 Automated In-Game Regression Runner
function AD:RunRegression()
    local checks = {
        { "GetBestWaterForLevel(60)", function() return NS.GroupAndBuffSuite and NS.GroupAndBuffSuite:GetBestWaterForLevel(60).id == 8079 end },
        { "SuggestDownrank(10%)",     function() return NS.CombatAndForeverSuite and string.find(NS.CombatAndForeverSuite:SuggestDownrank("frostbolt", 10), "Rank 1", 1, true) ~= nil end },
        { "NS.T('loaded')",           function() return type(NS.T and NS.T("loaded")) == "string" end },
        { "GetHubSnapshot()",         function() return NS.UXLocaleAndEcoSuite and NS.UXLocaleAndEcoSuite:GetHubSnapshot().addon == "VRK_Mage" end },
        { "CalcAB4BeforeOOM()",       function() return NS.SpecDeepMasteryV2 and type(NS.SpecDeepMasteryV2:CalcAB4BeforeOOM()) == "number" end },
    }
    local pass = 0
    for i = 1, #checks do
        local ok, res = pcall(checks[i][2])
        local good = ok and res == true
        if good then pass = pass + 1 end
        NS.Print(string.format("  [%s] %s", good and "|cff33ff99PASS|r" or "|cffff4444FAIL|r", checks[i][1]))
    end
    NS.Print(string.format("|cff69ccf0[Regression #1514]|r %d / %d checks passed.", pass, #checks))
end

-- #1515 Event Recorder & Replayer
function AD:RecordEvent(ev, a1)
    if not recordingEvents then return end
    table.insert(eventBuf, 1, { t = GetTime(), ev = tostring(ev), a1 = tostring(NS.Readable(a1) or "") })
    while #eventBuf > 100 do table.remove(eventBuf, 101) end
end

function AD:HandleEventRec(arg)
    arg = string.lower(arg or "status")
    if arg == "start" then recordingEvents = true; wipe(eventBuf); NS.Print("|cff33ff99[EventRec #1515]|r Recording started (last 100).")
    elseif arg == "stop" then recordingEvents = false; NS.Print("|cffffaa33[EventRec #1515]|r Stopped (" .. #eventBuf .. " captured).")
    else
        NS.Print(string.format("|cff69ccf0[EventRec #1515]|r Recording=%s | Count=%d", tostring(recordingEvents), #eventBuf))
        for i = 1, math.min(8, #eventBuf) do
            NS.Print(string.format("  %s (%s)", eventBuf[i].ev, eventBuf[i].a1))
        end
    end
end

-- #1516 Per-Module Enable/Disable Check Helper
function AD:IsModuleEnabled(modKey)
    local m = VRKMageDB and VRKMageDB.disabledModules
    if type(m) ~= "table" then return true end
    return m[modKey] ~= true
end

-- #1517 Frame Strata Conflict Inspector
function AD:CheckStrataConflicts()
    local bad = {}
    local checks = { "VRKMageRotFrame", "VRKMageABFrame", "VRKMageCDFrame", "VRKMageBuffReqBar", "VRKMagePullCheckBar", "VRKMagePvPBar" }
    for i = 1, #checks do
        local f = _G[checks[i]]
        if f and f.GetFrameStrata then
            local st = f:GetFrameStrata()
            if st == "TOOLTIP" or st == "FULLSCREEN_DIALOG" then
                bad[#bad + 1] = checks[i] .. "=" .. st
            end
        end
    end
    if #bad == 0 then NS.Print("|cff33ff99[Strata Check #1517]|r No frame strata conflicts found.")
    else NS.Print("|cffffaa33[Strata Check]|r High-strata conflicts: " .. table.concat(bad, ", ")) end
end

-- #1518 Secret-Value Simulation Toggle (Dev)
function AD:ToggleSimSecret()
    simSecretActive = not simSecretActive
    if NS.Core then
        NS.Core.buffsRestricted = simSecretActive
        NS.Core.auraIndexRestricted = simSecretActive
    end
    NS.Print("|cffffcc33[SimSecret #1518]|r Simulated secret restriction: " .. (simSecretActive and "|cffff5555ON|r" or "|cff33ff99OFF|r"))
end

-- #1519 Safe Rollback Stack (last 5)
function AD:RollbackSchema(idx)
    idx = tonumber(idx) or 1
    local bks = VRKMageDB and VRKMageDB.schemaBackups
    if type(bks) ~= "table" or not bks[idx] then
        NS.Print("|cffffaa33[Rollback #1519]|r No schema backup at index " .. idx .. ".")
        return
    end
    local b = bks[idx]
    if b.lang then VRKMageDB.lang = b.lang end
    if b.scale then VRKMageDB.scale = b.scale end
    if NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print("|cff33ff99[Rollback #1519]|r Restored backup #" .. idx .. " (from v" .. tostring(b.fromVer) .. ").")
end

-- #1525 Colorblind Screenshot Test Checklist
function AD:PrintColorblindChecklist()
    NS.Print("|cff69ccf0=== Colorblind Verification (#1525) ===|r Test themes cb_deut/cb_prot/cb_trit on: Day Outdoor | Night | Dungeon | BG.")
end

-- #1527 AddOn Dependency Health Check
function AD:CheckDependencies()
    local peers = { "VRK_QoL", "VRK_Paladin", "VRK_Hub", "DBM-Core", "BigWigs", "ElvUI" }
    local found = {}
    for i = 1, #peers do
        if C_AddOns and C_AddOns.IsAddOnLoaded then
            local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, peers[i])
            if ok and NS.Readable(loaded) == true then found[#found + 1] = peers[i] end
        end
    end
    NS.Print("|cff69ccf0[Deps #1527]|r Co-loaded companions: " .. (#found > 0 and table.concat(found, ", ") or "(none)"))
end

-- #1529 Changelog Version Filter
function AD:PrintChangelogFilter(ver)
    ver = ver and ver ~= "" and ver or "7.2.0"
    local notes = {
        ["6.7.0"] = "v6.7.0: CombatIntelPlus, SessionAnalytics, MacroAndPrepSuite, SocialAndWorldSuite, UXPolishAndDevSuite (#951-#1050)",
        ["6.8.0"] = "v6.8.0: Arcane Mastery Trilogy (#1051-#1110)",
        ["6.9.0"] = "v6.9.0: Fire Mastery Trilogy (#1111-#1170)",
        ["7.0.0"] = "v7.0.0: Frost Mastery Trilogy (#1171-#1230)",
        ["7.1.0"] = "v7.1.0: Group/Buff/Water/Dungeon v2, Combat/Forever, Gear/PvP/Eco, UX/EN-RO/VRK_Paladin Link, Scheduler & Doctor (#1231-#1330)",
        ["7.2.0"] = "v7.2.0: 200 upgrades — RaidEncountersV2, SpecDeepMasteryV2, LevelingAndEcoV2, GearAndPvPV2, SocialUXAndAccessV2, ArchAndDevOpsV2 (#1331-#1530)",
    }
    NS.Print("|cff33ff99[Changelog #1529]|r " .. (notes[ver] or ("Unknown version: " .. ver)))
end

-- #1520 Public Plugin API
local function ExposePluginAPI()
    _G.VRK_Mage_API = {
        GetVersion = NS.GetAddonVersion,
        GetActiveSpec = NS.GetActiveSpec,
        GetManaState = NS.GetPlayerManaSafe,
        T = NS.T,
        RegisterPlugin = function(name, tbl)
            if type(name) == "string" and type(tbl) == "table" then plugins[name] = tbl; return true end
            return false
        end,
        ListPlugins = function()
            local out = {}
            for k in pairs(plugins) do out[#out + 1] = k end
            return out
        end,
    }
end

function AD:OnSlowTick()
    local now = GetTime()
    if (now - lastMemCheck) >= 60 then
        lastMemCheck = now
        self:CheckMemoryUsage(false)
    end
    self:MaybeSmoothGC()
end

function AD:Init()
    ExposePluginAPI()
    -- Register v7.2.0 commands cleanly via hash router (#1526)
    NS.RegisterCommand("mctimer",    function(a) if NS.RaidEncountersV2 then NS.RaidEncountersV2:StartMCDecurseTimer(a) end end)
    NS.RegisterCommand("chroma",     function() if NS.RaidEncountersV2 then NS.RaidEncountersV2:OpenChromaggusTracker() end end)
    NS.RegisterCommand("viscidus",   function() if NS.RaidEncountersV2 then NS.RaidEncountersV2:ResetViscidus() end end)
    NS.RegisterCommand("loatheb",    function(a) if NS.RaidEncountersV2 then NS.RaidEncountersV2:StartLoathebSync(a) end end)
    NS.RegisterCommand("stratsplits",function() if NS.RaidEncountersV2 then NS.RaidEncountersV2:PrintStratSplits() end end)
    NS.RegisterCommand("dmtribute",  function() if NS.RaidEncountersV2 then NS.RaidEncountersV2:PrintDMTribute() end end)
    NS.RegisterCommand("wipes",      function() if NS.RaidEncountersV2 then NS.RaidEncountersV2:PrintWipeStats() end end)
    NS.RegisterCommand("raidreset",  function() if NS.RaidEncountersV2 then NS.RaidEncountersV2:PrintRaidResets() end end)
    NS.RegisterCommand("lootnote",   function(a) if NS.RaidEncountersV2 then NS.RaidEncountersV2:AddLootNote(a) end end)
    NS.RegisterCommand("arcanedeep", function() if NS.SpecDeepMasteryV2 then NS.SpecDeepMasteryV2:GetArcaneDeepReport() end end)
    NS.RegisterCommand("pi",         function() if NS.SpecDeepMasteryV2 then NS.SpecDeepMasteryV2:RequestPI() end end)
    NS.RegisterCommand("firedeep",   function() if NS.SpecDeepMasteryV2 then NS.SpecDeepMasteryV2:GetFireDeepReport() end end)
    NS.RegisterCommand("frostdeep",  function() if NS.SpecDeepMasteryV2 then NS.SpecDeepMasteryV2:GetFrostDeepReport() end end)
    NS.RegisterCommand("zftimer",    function() if NS.SpecDeepMasteryV2 then NS.SpecDeepMasteryV2:ToggleZFTimer() end end)
    NS.RegisterCommand("boats",      function() if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:PrintBoatSchedules() end end)
    NS.RegisterCommand("hearthbind", function() if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:PrintHearthAdvisor() end end)
    NS.RegisterCommand("xpstatus",   function() if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:PrintXPStatus() end end)
    NS.RegisterCommand("dquests",    function() if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:PrintDungeonQuests() end end)
    NS.RegisterCommand("goldgoal",   function(a) if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:SetGoldGoal(a) end end)
    NS.RegisterCommand("portprices", function() if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:PrintPortalPrices() end end)
    NS.RegisterCommand("clothflip",  function() if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:PrintClothFlip() end end)
    NS.RegisterCommand("profit",     function() if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:PrintSessionProfit() end end)
    NS.RegisterCommand("profcds",    function() if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:CheckProfCDs() end end)
    NS.RegisterCommand("weakslots",  function() if NS.GearAndPvPV2 then NS.GearAndPvPV2:PrintWeakestSlots() end end)
    NS.RegisterCommand("geardeep",   function() if NS.GearAndPvPV2 then NS.GearAndPvPV2:PrintGearDeepReport() end end)
    NS.RegisterCommand("bosscons",   function(a) if NS.GearAndPvPV2 then NS.GearAndPvPV2:PrintBossConsPlan(a) end end)
    NS.RegisterCommand("bgbar",      function() if NS.GearAndPvPV2 then NS.GearAndPvPV2:ToggleBGCalloutBar() end end)
    NS.RegisterCommand("gadgets",    function() if NS.GearAndPvPV2 then NS.GearAndPvPV2:PrintGadgetsAndPvP() end end)
    NS.RegisterCommand("kosnote",    function(a) local n, t = string.match(a or "", "^(%S+)%s*(.*)$"); if NS.GearAndPvPV2 then NS.GearAndPvPV2:AddKoSNote(n, t) end end)
    NS.RegisterCommand("inbox",      function() if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:OpenInbox() end end)
    NS.RegisterCommand("rollstats",  function() if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:PrintRollStats() end end)
    NS.RegisterCommand("keysheet",   function() if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:ToggleKeySheet() end end)
    NS.RegisterCommand("access",     function(a) if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:ApplyAccessPreset(a) end end)
    NS.RegisterCommand("copylog",    function() if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:OpenCopyLog() end end)
    NS.RegisterCommand("note",       function(a) if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:ManagePlayerNote(a) end end)
    NS.RegisterCommand("buildcard",  function() if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:PrintBuildCard() end end)
    NS.RegisterCommand("setup",      function() if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:OpenSetupWizard() end end)
    NS.RegisterCommand("memwatch",   function() AD:CheckMemoryUsage(true) end)
    NS.RegisterCommand("regression", function() AD:RunRegression() end)
    NS.RegisterCommand("eventrec",   function(a) AD:HandleEventRec(a) end)
    NS.RegisterCommand("stratacheck",function() AD:CheckStrataConflicts() end)
    NS.RegisterCommand("simsecret",  function() AD:ToggleSimSecret() end)
    NS.RegisterCommand("dbrollback", function(a) AD:RollbackSchema(a) end)
    NS.RegisterCommand("cbcheck",    function() AD:PrintColorblindChecklist() end)
    NS.RegisterCommand("deps",       function() AD:CheckDependencies() end)
    NS.RegisterCommand("cl",         function(a) AD:PrintChangelogFilter(a) end)
    NS.RegisterCommand("lootrules",  function() if SlashCmdList and SlashCmdList["VRKLOOT"] then SlashCmdList["VRKLOOT"]("") else NS.Print("VRK_LootRememberer not loaded — enable it or type /vrkloot.") end end)
end
