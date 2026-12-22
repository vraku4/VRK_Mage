local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- DevDoctorAndScheduler.lua — VRK_Mage v7.1.0 (#1321–#1330)
-- Stability, Unified Tick Scheduler, Profiling, Reload Recovery & Doctor
-- #1321 /vrkmage doctor (Auto-Repair Tool)
-- #1322 Lazy UI Initialization Helper (NS.EnsureLazyFrame)
-- #1323 External Headless Test Suite (tools/test_vrk_mage.py)
-- #1324 Unified Tiered Core Tick Scheduler (NS.RegisterTick)
-- #1325 Schema Versioning & Safe Migration (schemaVer = 7)
-- #1326 Per-Module CPU Profiler (debugprofilestop + /vrkmage profiler)
-- #1327 External Duplicate/Dead Code Audit (tools/audit_code.py)
-- #1328 External docs/API.md Auto-Generator (tools/generate_docs.py)
-- #1329 Safe /reload State Recovery (120s TTL)
-- #1330 External Backup Script (tools/backup_vrk_mage.ps1)
-- ============================================================
local DEV = {}
NS.DevDoctorAndScheduler = DEV

local SCHEMA_TARGET = 7
local ticks = {}       -- list of { name, interval, accum, fn, totalMS, calls, maxMS }
local lazyFrames = {}

-- #1322 Lazy UI Initialization Helper
function NS.EnsureLazyFrame(key, builder)
    if lazyFrames[key] then return lazyFrames[key] end
    if type(builder) ~= "function" then return nil end
    local ok, f = pcall(builder)
    if ok and f then lazyFrames[key] = f; return f end
    return nil
end

-- #1324 Unified Tiered Core Tick Scheduler + #1326 CPU Profiler
function NS.RegisterTick(name, interval, fn)
    if type(name) ~= "string" or type(fn) ~= "function" then return end
    interval = math.max(0.05, tonumber(interval) or 0.20)
    for i = 1, #ticks do
        if ticks[i].name == name then
            ticks[i].interval = interval
            ticks[i].fn = fn
            return
        end
    end
    ticks[#ticks + 1] = {
        name = name, interval = interval, accum = 0, fn = fn,
        totalMS = 0, calls = 0, maxMS = 0,
    }
end

function DEV:RunScheduler(elapsed, ...)
    local prof = debugprofilestop
    for i = 1, #ticks do
        local t = ticks[i]
        t.accum = t.accum + elapsed
        if t.accum >= t.interval then
            t.accum = 0
            local t0 = prof and prof() or 0
            local ok, err = pcall(t.fn, ...)
            local dt = prof and (prof() - t0) or 0
            t.calls = t.calls + 1
            t.totalMS = t.totalMS + dt
            if dt > t.maxMS then t.maxMS = dt end
            if not ok and NS.Engine and NS.Engine.SafeCall then
                NS.Engine:SafeCall("Tick:" .. t.name, function() error(err) end)
            end
        end
    end
end

-- #1326 Per-Module CPU Profiler Report
function DEV:PrintProfiler()
    local rows = {}
    for i = 1, #ticks do
        local t = ticks[i]
        local avg = (t.calls > 0) and (t.totalMS / t.calls) or 0
        rows[#rows + 1] = { name = t.name, total = t.totalMS, avg = avg, max = t.maxMS, calls = t.calls, iv = t.interval }
    end
    table.sort(rows, function(a, b) return a.total > b.total end)
    NS.Print(string.format("|cffc084ff=== Module CPU Profiler (#1326, %d tasks) ===|r", #rows))
    for i = 1, math.min(12, #rows) do
        local r = rows[i]
        NS.Print(string.format("  %-18s iv=%.2fs | avg=%.3fms | max=%.2fms | calls=%d", r.name, r.iv, r.avg, r.max, r.calls))
    end
end

-- #1325 Schema Versioning & Safe Migration
function DEV:RunSchemaMigration()
    if type(VRKMageDB) ~= "table" then return end
    local cur = tonumber(VRKMageDB.schemaVer) or 6
    if cur >= SCHEMA_TARGET then return end
    VRKMageDB.schemaBackups = VRKMageDB.schemaBackups or {}
    table.insert(VRKMageDB.schemaBackups, 1, {
        fromVer = cur,
        t = date and date("%Y-%m-%d %H:%M") or "",
        lang = VRKMageDB.lang,
        scale = VRKMageDB.scale,
    })
    while #VRKMageDB.schemaBackups > 3 do table.remove(VRKMageDB.schemaBackups, 4) end
    -- v6 -> v7 migrations
    if VRKMageDB.lang == nil then VRKMageDB.lang = "en" end
    if VRKMageDB.autoAskWisdom == nil then VRKMageDB.autoAskWisdom = false end
    if VRKMageDB.askWisdomChannel == nil then VRKMageDB.askWisdomChannel = "WHISPER" end
    if type(VRKMageDB.bowIgnoreList) ~= "table" then VRKMageDB.bowIgnoreList = {} end
    if type(VRKMageDB.reqTemplates) ~= "table" then VRKMageDB.reqTemplates = {} end
    VRKMageDB.schemaVer = SCHEMA_TARGET
    NS.Print("|cff33ff99[Schema #1325]|r Migrated VRKMageDB v" .. cur .. " -> v" .. SCHEMA_TARGET .. " (backup saved).")
end

-- #1321 /vrkmage doctor Auto-Repair Tool
function DEV:RunDoctor()
    local fixes = 0
    if type(VRKMageDB) == "table" and NS.DEFAULTS then
        for k, dv in pairs(NS.DEFAULTS) do
            if VRKMageDB[k] == nil or type(VRKMageDB[k]) ~= type(dv) then
                VRKMageDB[k] = (type(dv) == "table") and NS.DeepCopy(dv) or dv
                fixes = fixes + 1
            end
        end
    end
    if NS.ConfigAndEnginePlus and NS.ConfigAndEnginePlus.FixOffScreenPositions then
        NS.ConfigAndEnginePlus:FixOffScreenPositions()
    end
    if NS.UXPolishAndDevSuite and NS.UXPolishAndDevSuite.AuditPositions then
        NS.UXPolishAndDevSuite:AuditPositions()
    end
    if NS.Core and NS.Core.ApplyAllSettings then NS.Core:ApplyAllSettings() end
    NS.Print(string.format("|cff33ff99[Doctor #1321]|r Repaired %d DB key(s), validated frame positions & re-applied settings.", fixes))
end

-- #1329 Safe /reload State Recovery
function DEV:SaveReloadState()
    if type(VRKMageDB) ~= "table" then return end
    local now = time and time() or 0
    VRKMageDB.reloadState = {
        savedAt = now,
        zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "",
        aoe = VRKMageDB.rotAoE == true,
        specOverride = VRKMageDB.specOverride or "AUTO",
    }
end

function DEV:RestoreReloadState()
    if type(VRKMageDB) ~= "table" or type(VRKMageDB.reloadState) ~= "table" then return end
    local rs = VRKMageDB.reloadState
    VRKMageDB.reloadState = nil
    local now = time and time() or 0
    if type(rs.savedAt) == "number" and (now - rs.savedAt) <= 120 and rs.zone ~= "" then
        local curZ = NS.Readable(GetRealZoneText and GetRealZoneText()) or ""
        if curZ == rs.zone then
            VRKMageDB.rotAoE = (rs.aoe == true)
            NS.Print("|cff69ccf0[Reload Recovery #1329]|r Restored session state for " .. curZ .. " (AoE=" .. tostring(VRKMageDB.rotAoE) .. ").")
        end
    end
end

function DEV:Init()
    self:RunSchemaMigration()
    self:RestoreReloadState()
end
