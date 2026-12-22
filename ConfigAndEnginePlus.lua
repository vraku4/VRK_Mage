local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- ConfigAndEnginePlus.lua — VRK_Mage v6.6.0
-- Quick Tools Launcher Modal (/vrkmage tools), ScanAuras Micro-Benchmark,
-- Event Frequency Counter, SavedVariables Size & Compactor, SanitizeDB,
-- Copyable Diagnostic Bundle Modal, Off-Screen Frame Fixer,
-- Item Comparator (/vrkmage cmp), Pre-Raid Gear Summary,
-- Pre-Dungeon Repair Reminder, Low-FPS Adaptive Tip, Daily Auto-Backup
-- & Simple Checksum Helper for VRKMAGE3 exports
-- ============================================================
local CEP = {}
NS.ConfigAndEnginePlus = CEP

local evCounts = {}
local lastFPSWarn = 0

function CEP:CountEvent(ev)
    evCounts[ev] = (evCounts[ev] or 0) + 1
end

function CEP:GetEventCounts()
    return evCounts
end

-- #950 Simple deterministic checksum for profile export strings
function NS.SimpleChecksum(str)
    if type(str) ~= "string" then return "0000" end
    local sum = 5381
    for i = 1, #str do
        sum = ((sum * 33) + string.byte(str, i)) % 65536
    end
    return string.format("%04X", sum)
end

-- #923 SanitizeDB (fixes mismatched scalar types against NS.DEFAULTS)
function CEP:SanitizeDB()
    if type(VRKMageDB) ~= "table" or type(NS.DEFAULTS) ~= "table" then return 0 end
    local fixed = 0
    for k, def in pairs(NS.DEFAULTS) do
        local cur = VRKMageDB[k]
        if cur ~= nil and type(cur) ~= type(def) then
            VRKMageDB[k] = NS.DeepCopy(def)
            fixed = fixed + 1
        end
    end
    return fixed
end

-- #922 Daily Auto-Backup (keeps last 5 dated snapshots)
function CEP:RunDailyBackup()
    if type(VRKMageDB) ~= "table" then return end
    local today = date and date("%Y-%m-%d") or "today"
    VRKMageDB.dailyBackups = type(VRKMageDB.dailyBackups) == "table" and VRKMageDB.dailyBackups or {}
    if #VRKMageDB.dailyBackups > 0 and VRKMageDB.dailyBackups[1].day == today then return end
    table.insert(VRKMageDB.dailyBackups, 1, {
        day = today,
        scale = VRKMageDB.scale,
        specOverride = VRKMageDB.specOverride,
        hudTheme = VRKMageDB.hudTheme,
        locked = VRKMageDB.locked,
    })
    while #VRKMageDB.dailyBackups > 5 do table.remove(VRKMageDB.dailyBackups, 6) end
end

-- #931 ScanAuras Micro-Benchmark & #932 Event Frequency (/vrkmage bench)
function CEP:RunBenchmark()
    local ms = 0
    if NS.Core and NS.Core.ScanAuras then
        local t0 = debugprofilestop and debugprofilestop() or (GetTime() * 1000)
        for _ = 1, 25 do NS.Core:ScanAuras() end
        local t1 = debugprofilestop and debugprofilestop() or (GetTime() * 1000)
        ms = (t1 - t0) / 25
    end
    NS.Print(string.format("|cffc084ff=== VRK_Mage Benchmark ===|r ScanAuras avg: |cff33ff99%.3f ms|r (25 runs)", ms))
    local parts = {}
    for k, v in pairs(evCounts) do parts[#parts + 1] = k .. ":" .. v end
    table.sort(parts)
    NS.Print("  Events: " .. (#parts > 0 and table.concat(parts, " | ") or "(none)"))
end

-- #937 / #938 SavedVariables Size Estimator & History Compactor
local function EstimateSize(val, depth)
    depth = depth or 0
    if depth > 4 then return 4 end
    local t = type(val)
    if t == "string" then return #val + 2
    elseif t == "number" or t == "boolean" then return 8
    elseif t == "table" then
        local s = 4
        for k, v in pairs(val) do s = s + EstimateSize(k, depth + 1) + EstimateSize(v, depth + 1) end
        return s
    end
    return 0
end

function CEP:CompactDB()
    if type(VRKMageDB) ~= "table" then return end
    local before = EstimateSize(VRKMageDB)
    local fixed = self:SanitizeDB()
    if type(VRKMageDB.coachHistory) == "table" then
        while #VRKMageDB.coachHistory > 10 do table.remove(VRKMageDB.coachHistory) end
    end
    if type(VRKMageDB.upgradeLog) == "table" then
        while #VRKMageDB.upgradeLog > 20 do table.remove(VRKMageDB.upgradeLog) end
    end
    if type(VRKMageDB.swapHistory) == "table" then
        while #VRKMageDB.swapHistory > 20 do table.remove(VRKMageDB.swapHistory) end
    end
    local after = EstimateSize(VRKMageDB)
    NS.Print(string.format("|cff33ff99[DB Compact]|r Est. size: %.1f KB -> %.1f KB | Sanitized keys: %d",
        before / 1024, after / 1024, fixed))
end

-- #944 Off-Screen Frame Position Validator (/vrkmage fixpos)
function CEP:FixOffScreenPositions()
    if type(VRKMageDB) ~= "table" then return end
    local w = UIParent and UIParent:GetWidth() or 1920
    local h = UIParent and UIParent:GetHeight() or 1080
    local maxX, maxY = w * 0.65, h * 0.65
    local fixed = 0
    for k, v in pairs(VRKMageDB) do
        if type(v) == "table" and v.point and type(v.x) == "number" and type(v.y) == "number" then
            if math.abs(v.x) > maxX or math.abs(v.y) > maxY then
                v.x, v.y = 0, 0
                v.point, v.relPoint = "CENTER", "CENTER"
                fixed = fixed + 1
            end
        end
    end
    if fixed > 0 and NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print(string.format("|cff69ccf0[Pos Fix]|r Checked saved frame anchors — reset %d off-screen position(s).", fixed))
end

-- #821 Quick Item Comparator (/vrkmage cmp <link1> <link2>)
function CEP:CompareTwoItems(args)
    if not (NS.GearAdvisor and NS.GearAdvisor.ScoreItem) then return end
    local l1, l2 = string.match(args or "", "(|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r).-(|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r)")
    if not l1 or not l2 then
        NS.Print("Usage: /vrkmage cmp [Shift-Click Item A] [Shift-Click Item B]")
        return
    end
    local s1 = NS.GearAdvisor:ScoreItem(l1) or 0
    local s2 = NS.GearAdvisor:ScoreItem(l2) or 0
    local diff = s1 - s2
    local winner = diff >= 0 and l1 or l2
    NS.Print(string.format("|cff69ccf0[Item Cmp]|r A=%.1f | B=%.1f | Winner: %s (+%.1f)", s1, s2, winner, math.abs(diff)))
end

-- #809 Pre-Raid Equipped Gear Summary (/vrkmage gearsum)
function CEP:PrintGearSummary()
    local empty, epics, blues, greens, ench, totalScore = 0, 0, 0, 0, 0, 0
    local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    for slot = 1, 18 do
        if slot ~= 4 then -- ignore shirt
            local ok, link = pcall(GetInventoryItemLink, "player", slot)
            link = ok and NS.Readable(link) or nil
            if type(link) ~= "string" then
                empty = empty + 1
            else
                if infoFn then
                    local okQ, _, _, q = pcall(infoFn, link)
                    q = okQ and NS.Readable(q) or 0
                    if q == 4 then epics = epics + 1 elseif q == 3 then blues = blues + 1 elseif q == 2 then greens = greens + 1 end
                end
                if NS.GetItemEnchantID and NS.GetItemEnchantID(link) > 0 then ench = ench + 1 end
                if NS.GearAdvisor and NS.GearAdvisor.ScoreItem then
                    local okS, sc = pcall(NS.GearAdvisor.ScoreItem, NS.GearAdvisor, link)
                    if okS and type(sc) == "number" then totalScore = totalScore + sc end
                end
            end
        end
    end
    NS.Print(string.format("|cffc084ff=== Gear Summary ===|r Score: |cff33ff99%.0f|r | Epic:%d Blue:%d Green:%d Empty:%d | Enchanted:%d",
        totalScore, epics, blues, greens, empty, ench))
end

-- #720 Pre-Dungeon Repair Reminder
function CEP:CheckPreDungeonRepair()
    if not GetInventoryItemDurability then return end
    local minPct = 100
    for slot = 1, 18 do
        local ok, cur, mx = pcall(GetInventoryItemDurability, slot)
        cur, mx = ok and NS.Readable(cur) or nil, ok and NS.Readable(mx) or nil
        if type(cur) == "number" and type(mx) == "number" and mx > 0 then
            local p = (cur / mx) * 100
            if p < minPct then minPct = p end
        end
    end
    if minPct < 65 then
        NS.Print(string.format("|cffffbb33[Dungeon Prep]|r Lowest durability is %.0f%% — consider repairing!", minPct))
    end
end

-- #945 Low-FPS Adaptive Tip (once per 120s)
function CEP:CheckLowFPS()
    if not GetFramerate then return end
    local now = GetTime()
    if (now - lastFPSWarn) < 120 then return end
    local fps = NS.Readable(GetFramerate())
    if type(fps) == "number" and fps > 0 and fps < 20 then
        lastFPSWarn = now
        NS.Print("|cffffaa33[Perf Tip]|r Low FPS detected (" .. math.floor(fps) .. ") — consider turning off Action-Bar Glow or Mana Graph.")
    end
end

-- #941 Copyable Diagnostic Bundle Modal (/vrkmage diagbundle)
function CEP:OpenDiagBundle()
    if not self.bundleFrame then
        local f = CreateFrame("Frame", "VRKMageDiagBundle", UIParent, "BackdropTemplate")
        f:SetSize(440, 220); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.05, 0.05, 0.10, 1.0); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.95)
        f:SetScript("OnDragStart", function(sf) sf:StartMoving() end)
        f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing() end)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", 12, -10); t:SetText("|cffc084ffVRK_Mage Diagnostic Bundle (Ctrl+C)|r")
        local cl = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cl:SetPoint("TOPRIGHT", -4, -4)
        local eb = CreateFrame("EditBox", nil, f, "BackdropTemplate")
        eb:SetMultiLine(true); eb:SetFontObject("ChatFontNormal"); eb:SetSize(412, 165)
        eb:SetPoint("TOPLEFT", 14, -36); eb:SetAutoFocus(false)
        eb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6 })
        eb:SetBackdropColor(0.02, 0.02, 0.05, 0.95); eb:SetBackdropBorderColor(0.35, 0.35, 0.55, 0.8)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        f.eb = eb
        self.bundleFrame = f
    end
    local bStr = "?"
    if GetBuildInfo then
        local ok, v, b = pcall(GetBuildInfo)
        if ok then bStr = tostring(NS.Readable(v) or "") .. "." .. tostring(NS.Readable(b) or "") end
    end
    local tnt = (NS.ScrollAndDiag and NS.ScrollAndDiag.ScanTaint and #NS.ScrollAndDiag:ScanTaint()) or 0
    local errs = (NS.Engine and NS.Engine.GetErrorCount and NS.Engine:GetErrorCount()) or 0
    local restr = (NS.ScrollAndDiag and NS.ScrollAndDiag.GetRestrictionState and table.concat(NS.ScrollAndDiag:GetRestrictionState(), ",")) or ""
    local lines = {
        "VRK_Mage v" .. NS.GetAddonVersion() .. " | Build: " .. bStr,
        "Spec: " .. tostring(NS.GetActiveSpec()) .. " | Tainted APIs: " .. tnt .. " | SafeCall Errors: " .. errs,
        "Restrictions: " .. (restr ~= "" and restr or "none"),
        "idxRestr=" .. tostring(NS.Core and NS.Core.auraIndexRestricted == true) .. " dirRestr=" .. tostring(NS.Core and NS.Core.buffsRestricted == true),
    }
    self.bundleFrame.eb:SetText(table.concat(lines, "\n"))
    self.bundleFrame.eb:HighlightText()
    self.bundleFrame:Show()
end

-- #692 Quick Tools Launcher Modal (/vrkmage tools)
function CEP:OpenToolsLauncher()
    if not self.toolsFrame then
        local f = CreateFrame("Frame", "VRKMageToolsLauncher", UIParent, "BackdropTemplate")
        f:SetSize(410, 396); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.05, 0.05, 0.11, 1.0); f:SetBackdropBorderColor(0.45, 0.78, 1.0, 0.95)
        f:SetScript("OnDragStart", function(sf) sf:StartMoving() end)
        f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing() end)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", 12, -10); t:SetText("|cff69ccf0VRK_Mage v" .. NS.GetAddonVersion() .. " — Quick Tools|r")
        local cl = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cl:SetPoint("TOPRIGHT", -4, -4)
        local cmds = {
            { "Diag", "diag" }, { "Auras", "auras" }, { "Errors", "errors" }, { "VRKCheck", "vrkcheck" },
            { "Level", "level" }, { "Travel", "travel" }, { "Zone", "zone" }, { "Telemetry", "telemetry" },
            { "Timeline", "timeline" }, { "Eco", "eco" }, { "Cloth", "cloth" }, { "GearSum", "gearsum" },
            { "ScrollCodex", "scroll codex" }, { "AICheck", "aicheck" }, { "PolyDR", "polydr" }, { "EscapeKit", "escapekit" },
            { "Mages", "magefriends" }, { "Wizard", "wizard" }, { "Clean", "clean" }, { "Bench", "bench" },
            { "Compact", "compact" }, { "FixPos", "fixpos" }, { "DiagBox", "diagbundle" }, { "GC", "gc" },
            { "Intel", "intel" }, { "Stats", "stats" }, { "Prep", "prep" }, { "Cmds", "cmds" },
            { "Arcane", "arcane" }, { "Opener", "arcaneopener" }, { "Trainer", "arcanetrainer" }, { "ArcChk", "arcanecheck" },
            { "Fire", "fire" }, { "FOpener", "fireopener" }, { "FTrain", "firetrainer" }, { "FireChk", "firecheck" },
            { "Frost", "frost" }, { "FrOpen", "frostopener" }, { "FrChk", "frostcheck" }, { "Trilogy", "trilogy" },
        }
        for i = 1, #cmds do
            local col = (i - 1) % 4
            local row = math.floor((i - 1) / 4)
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(92, 26)
            b:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + col * 97, -38 - row * 33)
            b:SetText(cmds[i][1])
            local cmdStr = cmds[i][2]
            b:SetScript("OnClick", function()
                if SlashCmdList and SlashCmdList["VRKMAGE"] then SlashCmdList["VRKMAGE"](cmdStr) end
            end)
        end
        self.toolsFrame = f
    end
    self.toolsFrame:SetShown(not self.toolsFrame:IsShown())
end

function CEP:Init()
    self:SanitizeDB()
    self:RunDailyBackup()
end
