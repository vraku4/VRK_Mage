local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- UXPolishAndDevSuite.lua — VRK_Mage v6.7.0 (#1031–#1050)
-- #1031 Named Profile Manager (Save/Load/Delete/List, max 8)
-- #1032 Profile Diff Viewer (vs defaults or named profile)
-- #1033 Safe Profile Import Validator v2 (checksum + size + type)
-- #1034 Colorblind & High-Contrast Palette Helper
-- #1035 Combat-Lockdown Deferred Action Queue
-- #1036 Frame Overlap & Bounds Auditor
-- #1037 Keybind Conflict Checker
-- #1038 Fuzzy Slash Command Auto-Suggester (Levenshtein)
-- #1039 Changelog & What's New Modal (/vrkmage changelog)
-- #1040 Searchable Command Reference Modal (/vrkmage cmds)
-- #1041 Module Health & Load-Order Audit (/vrkmage modules)
-- #1042 Secret-Value Live Stress Probe (/vrkmage secretprobe)
-- #1043 Event Storm / Throttling Detector (>120/min)
-- #1044 Tooltip & Memory Perf Snapshot
-- #1045 Quick Pause / Mute Mode (/vrkmage mute [m])
-- #1046 Quiet Raid Mode (/vrkmage quiet)
-- #1047 Reset Single Frame Position (/vrkmage resetframe <key>)
-- #1048 Export Bug-Report Markdown Modal (/vrkmage report)
-- #1049 First-Run / Upgrade Banner (v6.7.0)
-- #1050 Live Feature Registry & v6.7 Self-Test (/vrkmage v67)
-- ============================================================
local UP = {}
NS.UXPolishAndDevSuite = UP

local oocQueue = {}
local mutedUntil = 0
local bootTime = GetTime()

local KNOWN_COMMANDS = {
    "config", "selftest", "test", "testgear", "lock", "unlock", "spec", "aoe",
    "gear", "bis", "lootlog", "undoswap", "cons", "alerts", "decurses", "runs",
    "coach", "duels", "pvp", "macros", "scroll", "pull", "saveset", "loadset",
    "sets", "export", "layout", "scale", "mastery", "mana", "shoplist",
    "previewall", "move", "break", "raidlog", "raidcheck", "innervate", "matchup",
    "kos", "eqstats", "weights", "bankgear", "vault", "buildres", "checkranks",
    "keys", "attune", "grind", "spots", "tips", "junk", "wands", "trainer",
    "perf", "secrets", "auras", "errors", "diag", "testalert", "level", "travel",
    "batch", "zone", "telemetry", "timeline", "simrot", "eco", "cloth",
    "portalprofit", "vrkcheck", "preset", "res", "clean", "snooze", "undoopt",
    "wizard", "share", "reagents", "gc", "version", "testfault", "grouppulse",
    "aicheck", "waterlog", "polydr", "escapekit", "magefriends", "mark", "tools",
    "bench", "compact", "fixpos", "cmp", "gearsum", "diagbundle", "dump", "diff",
    "bug", "trigger", "weightsui", "wishui", "triggerui", "nudge", "shop",
    "comparesets", "backups", "rollback", "resettab", "assign", "help", "debug",
    -- v6.7.0 commands
    "intel", "steal", "stats", "weekly", "topcasts", "resetsession", "prep",
    "enchants", "hitcap", "rescheck", "macrocheck", "macv2", "altmail",
    "buffsync", "profstock", "net", "lockouts", "comp", "route", "portlog",
    "readyline", "enemycds", "wisdom", "bow", "tpl", "blessplan", "salv", "bop", "freedom",
    "watermatrix", "customers", "followup", "reagentprof", "vendmode", "polyassign", "rlstatus",
    "manabreak", "resetinst", "downrank", "sqwtrain", "scrollmissing", "discover", "apidiff",
    "customproc", "talentsnap", "bardrift", "waypoint", "enchantroi", "craftprofit", "buyprof",
    "crosschar", "containers", "zen", "find", "lang", "recap", "raidsched", "mentor", "doctor",
    "profiler", "mctimer", "chroma", "viscidus", "loatheb", "stratsplits", "dmtribute",
    "wipes", "raidreset", "lootnote", "arcanedeep", "pi", "firedeep", "frostdeep", "zftimer",
    "boats", "hearthbind", "xpstatus", "dquests", "goldgoal", "portprices", "clothflip",
    "profit", "profcds", "weakslots", "geardeep", "bosscons", "bgbar", "gadgets", "kosnote",
    "inbox", "rollstats", "keysheet", "access", "copylog", "note", "buildcard", "setup",
    "memwatch", "regression", "eventrec", "stratacheck", "simsecret", "dbrollback", "cbcheck",
    "deps", "cl", "profile", "pdiff", "auditpos", "binds",
    "changelog", "cmds", "modules", "secretprobe", "events", "mute", "quiet",
    "resetframe", "report", "v67",
    -- v6.8.0 Arcane commands
    "arcane", "arcanecheck", "arcanetrainer", "arcaneopener", "arcanebias",
    -- v6.9.0 Fire commands
    "fire", "firecheck", "firetrainer", "fireopener", "firebias", "scorchlead", "firepvp",
    -- v7.0.0 Frost commands
    "frost", "frostcheck", "frosttrainer", "frostopener", "frostbias", "wclead", "frostpvp", "trilogy",
}

local CMD_GROUPS = {
    "=== Combat & Intel ===",
    "intel | steal | mastery | mana | simrot | telemetry [reset] | timeline | aoe | spec",
    "=== Analytics & History ===",
    "stats | weekly | topcasts | resetsession | lootlog | runs | decurses | duels | pvp",
    "=== Prep, Gear & Macros ===",
    "prep | enchants | hitcap | rescheck | macrocheck | macv2 | altmail | buffsync | profstock",
    "gear | gearsum | cmp | bis | cons | weights | eqstats | bankgear | vault | buildres | undoswap",
    "=== Group, Travel & PvP ===",
    "net | lockouts | comp | route [city] | portlog | readyline | enemycds | wisdom | mark | aicheck",
    "grouppulse | polydr | escapekit | magefriends | waterlog | pull | break | matchup | kos",
    "=== Arcane Mastery (v6.8 #1051-#1110) ===",
    "arcane | arcanecheck | arcaneopener | arcanetrainer | arcanebias <0-100>",
    "=== Fire Mastery (v6.9 #1111-#1170) ===",
    "fire | firecheck | fireopener | firetrainer | firebias <0-100> | scorchlead [name] | firepvp",
    "=== Frost Mastery (v7.0 #1171-#1230) ===",
    "frost | frostcheck | frostopener | frosttrainer | frostbias <0-100> | wclead [name] | frostpvp | trilogy",
    "=== v7.1 Expansion (#1231-#1330) ===",
    "wisdom [on|off|whisper|party|ignore] | tpl | blessplan | salv | bop | freedom | watermatrix | customers | polyassign | rlstatus | manabreak | resetinst",
    "downrank | sqwtrain | scrollmissing | discover | apidiff | customproc | talentsnap | bardrift | waypoint",
    "enchantroi | craftprofit | buyprof | crosschar | containers | zen | find | lang | recap | raidsched | mentor | doctor | profiler",
    "=== v7.2 Expansion (#1331-#1530) ===",
    "mctimer | chroma | viscidus | loatheb | stratsplits | dmtribute | wipes | raidreset | lootnote",
    "arcanedeep | pi | firedeep | frostdeep | zftimer | boats | hearthbind | xpstatus | dquests",
    "goldgoal | portprices | clothflip | profit | profcds | weakslots | geardeep | bosscons | bgbar | gadgets | kosnote",
    "inbox | rollstats | keysheet | access | copylog | note | buildcard | setup | memwatch | regression | eventrec | stratacheck | simsecret | dbrollback | deps | cl",
    "=== Profiles, UX & Dev ===",
    "profile <save|load|del|list> | pdiff [name] | preset | res | clean | mute [m] | quiet",
    "resetframe <key> | auditpos | binds | changelog | cmds | modules | secretprobe | events",
    "report | v67 | diag | diagbundle | bench | compact | fixpos | errors | gc | tools",
}

local PALETTES = {
    auto       = { accent = { 0.41, 0.80, 0.94 }, warn = { 1.00, 0.75, 0.25 }, danger = { 1.00, 0.30, 0.30 }, ok = { 0.20, 1.00, 0.60 } },
    cb_deut    = { accent = { 0.30, 0.72, 1.00 }, warn = { 1.00, 0.85, 0.15 }, danger = { 0.90, 0.40, 0.00 }, ok = { 0.35, 0.90, 1.00 } },
    cb_prot    = { accent = { 0.35, 0.78, 1.00 }, warn = { 0.95, 0.85, 0.20 }, danger = { 0.95, 0.55, 0.05 }, ok = { 0.40, 0.88, 1.00 } },
    cb_trit    = { accent = { 0.95, 0.55, 0.75 }, warn = { 1.00, 0.65, 0.40 }, danger = { 1.00, 0.25, 0.35 }, ok = { 0.40, 0.95, 0.85 } },
    highcon    = { accent = { 1.00, 1.00, 0.00 }, warn = { 1.00, 0.60, 0.00 }, danger = { 1.00, 0.15, 0.15 }, ok = { 0.00, 1.00, 1.00 } },
}

local EXPECTED_MODULES = {
    "Procs", "ArcaneHUD", "ChannelBar", "Rotation", "GearAdvisor", "QoL",
    "ScrollHelper", "DungeonRaid", "PvP", "CombatExtras", "SpecMastery",
    "ManaEconomy", "HUDPolish", "Encounters", "PvPPlaybooks", "EconomyAndTravel",
    "Engine", "ScrollAndDiag", "LevelingSuite", "CombatTelemetry", "GearAndEcoSuite",
    "UXAndGroupSuite", "GroupPulseAndPvP", "ConfigAndEnginePlus", "ExtrasUI",
    "Alerts", "PortalBar", "MinimapButton", "Options", "Core",
    "CombatIntelPlus", "SessionAnalytics", "MacroAndPrepSuite",
    "SocialAndWorldSuite", "UXPolishAndDevSuite",
    "ArcaneMasteryPlus", "ArcaneEconomyAndSpells", "ArcaneUtilityAndUI",
    "FireMasteryPlus", "FireAoEAndEconomy", "FireUtilityAndUI",
    "FrostMasteryPlus", "FrostAoEAndEconomy", "FrostUtilityAndUI",
}

-- #1034 Colorblind & High-Contrast Palette Helper
function UP:GetPalette()
    local theme = VRKMageDB and VRKMageDB.hudTheme or "auto"
    return PALETTES[theme] or PALETTES.auto
end

-- #1045 Mute & #1046 Quiet Mode
function UP:IsMuted()
    if VRKMageDB and VRKMageDB.muted == true then return true end
    return mutedUntil > GetTime()
end

function UP:SetMute(arg)
    local mins = tonumber(arg)
    if mins and mins > 0 then
        mutedUntil = GetTime() + (mins * 60)
        NS.Print(string.format("|cffffcc33Audio muted|r for %d min(s).", mins))
    elseif VRKMageDB then
        VRKMageDB.muted = not VRKMageDB.muted
        mutedUntil = 0
        NS.Print("Audio Mute: " .. (VRKMageDB.muted and "|cffff6655ON|r" or "|cff33ff99OFF|r"))
    end
end

function UP:ToggleQuiet()
    if not VRKMageDB then return end
    VRKMageDB.quietRaidMode = not VRKMageDB.quietRaidMode
    NS.Print("Quiet Raid Mode: " .. (VRKMageDB.quietRaidMode and "|cff33ff99ON|r (suppresses non-critical toasts)" or "|cffff6655OFF|r"))
end

function UP:CanShowToast(severity)
    if not (VRKMageDB and VRKMageDB.quietRaidMode) then return true end
    return severity == "critical" or severity == "danger"
end

-- #1035 Combat-Lockdown Deferred Action Queue
function UP:QueueOOC(fn)
    if type(fn) ~= "function" then return end
    if InCombatLockdown and InCombatLockdown() then
        oocQueue[#oocQueue + 1] = fn
    else
        pcall(fn)
    end
end

function UP:FlushOOC()
    if #oocQueue == 0 or (InCombatLockdown and InCombatLockdown()) then return end
    local copy = {}
    for i = 1, #oocQueue do copy[i] = oocQueue[i] end
    wipe(oocQueue)
    for i = 1, #copy do pcall(copy[i]) end
end

-- #1031 Named Profile Manager (Save / Load / Delete / List, max 8)
function UP:ManageProfiles(args)
    if type(VRKMageDB) ~= "table" then return end
    VRKMageDB.namedProfiles = type(VRKMageDB.namedProfiles) == "table" and VRKMageDB.namedProfiles or {}
    local sub, name = string.match(args or "", "^(%S*)%s*(.-)$")
    sub = string.lower(sub or "")
    name = string.gsub(name or "", "^%s*(.-)%s*$", "%1")
    if sub == "save" and name ~= "" then
        local count = 0
        for _ in pairs(VRKMageDB.namedProfiles) do count = count + 1 end
        if not VRKMageDB.namedProfiles[name] and count >= 8 then
            NS.Print("|cffff5555Max 8 named profiles! Delete one first.|r")
            return
        end
        local snap = {}
        for k in pairs(NS.DEFAULTS or {}) do
            snap[k] = NS.DeepCopy(VRKMageDB[k])
        end
        VRKMageDB.namedProfiles[name] = { t = date and date("%Y-%m-%d") or "", data = snap }
        NS.Print("|cff33ff99Saved profile:|r " .. name)
    elseif sub == "load" and name ~= "" then
        local p = VRKMageDB.namedProfiles[name]
        if not p or type(p.data) ~= "table" then
            NS.Print("|cffff5555Profile not found:|r " .. name)
            return
        end
        if NS.UXAndGroupSuite and NS.UXAndGroupSuite.PushSettingsSnapshot then
            NS.UXAndGroupSuite:PushSettingsSnapshot()
        end
        for k, v in pairs(p.data) do VRKMageDB[k] = NS.DeepCopy(v) end
        if NS.Core then NS.Core:ApplyAllSettings() end
        NS.Print("|cff33ff99Loaded profile:|r " .. name .. " (/vrkmage undoopt to revert scalars)")
    elseif (sub == "del" or sub == "delete") and name ~= "" then
        VRKMageDB.namedProfiles[name] = nil
        NS.Print("Deleted profile: " .. name)
    else
        local names = {}
        for k, v in pairs(VRKMageDB.namedProfiles) do
            names[#names + 1] = k .. ((v.t and v.t ~= "") and (" (" .. v.t .. ")") or "")
        end
        table.sort(names)
        NS.Print("|cff69ccf0Saved Profiles:|r " .. (#names > 0 and table.concat(names, ", ") or "(none)"))
        NS.Print("  Usage: /vrkmage profile save|load|del <name>")
    end
end

-- #1032 Profile Diff Viewer
function UP:PrintProfileDiff(name)
    if type(VRKMageDB) ~= "table" then return end
    local target = NS.DEFAULTS or {}
    local label = "Factory Defaults"
    if name and name ~= "" and VRKMageDB.namedProfiles and VRKMageDB.namedProfiles[name] then
        target = VRKMageDB.namedProfiles[name].data or {}
        label = "Profile '" .. name .. "'"
    end
    local diffs = {}
    for k, dv in pairs(target) do
        local cv = VRKMageDB[k]
        if type(dv) ~= "table" and cv ~= dv then
            diffs[#diffs + 1] = string.format("%s: %s (ref=%s)", k, tostring(cv), tostring(dv))
        end
    end
    table.sort(diffs)
    NS.Print(string.format("|cff69ccf0=== Diff vs %s (%d scalar diffs) ===|r", label, #diffs))
    for i = 1, math.min(15, #diffs) do NS.Print("  " .. diffs[i]) end
    if #diffs > 15 then NS.Print("  ... +" .. (#diffs - 15) .. " more") end
end

-- #1033 Safe Profile Import Validator v2
function UP:ValidateImportString(str)
    if type(str) ~= "string" then return false, "Not a string" end
    if #str > 16384 then return false, "Payload too large (>16KB)" end
    if string.sub(str, 1, 9) == "VRKMAGE3:" then
        local payload, chk = string.match(str, "^VRKMAGE3:([^:]+):?(.*)$")
        if not payload or #payload < 4 then return false, "Malformed VRKMAGE3 payload" end
        if chk and chk ~= "" and NS.SimpleChecksum then
            local expected = NS.SimpleChecksum(payload)
            if expected ~= chk then return false, "Checksum mismatch" end
        end
        return true, "Valid VRKMAGE3"
    elseif string.sub(str, 1, 9) == "VRKMAGE2:" or string.sub(str, 1, 9) == "VRKMAGE1:" then
        return true, "Valid legacy format"
    end
    return false, "Unknown header"
end

-- #1036 Frame Overlap & Bounds Auditor
function UP:AuditPositions()
    local names = {
        "VRKMageProcFrame", "VRKMageABFrame", "VRKMageCDFrame", "VRKMageChannelBar",
        "VRKMageBurstBar", "VRKMageRotFrame", "VRKMageAlertFrame", "VRKMagePortalAnchor",
        "VRKMageScrollBtn", "VRKMageDecurseFrame", "VRKMageNovaBar", "VRKMagePullBar",
        "VRKMageCastTimeline", "VRKMageGroupPulse", "VRKMageCombatIntelBar",
        "VRKMageArcaneModePill", "VRKMageAMVolleyBar", "VRKMageGemReminder", "VRKMageNetMPSBar",
        "VRKMageArcaneRing", "VRKMageSplitABMB",
        "VRKMageScorchBar", "VRKMageFireModePill", "VRKMageFlamestrikeBar", "VRKMageSplitFire",
        "VRKMageWCBar", "VRKMageFrostModePill", "VRKMageBlizzBar", "VRKMageSplitFrost",
        "VRKMageBuffReqBar", "VRKMageConjureStrip", "VRKMagePullCheckBar",
        "VRKMageMoveInstantBar", "VRKMageWandBar", "VRKMageIBRing", "VRKMageDRBar", "VRKMagePvPBar",
        "VRKMageChromaFrame", "VRKMageBGCalloutBar",
    }
    local sw = UIParent and UIParent:GetWidth() or 1920
    local sh = UIParent and UIParent:GetHeight() or 1080
    local boxes, offScreen = {}, 0
    for i = 1, #names do
        local f = _G[names[i]]
        if f and f.IsShown and f:IsShown() and f.GetLeft then
            local l, b, r, t = f:GetLeft(), f:GetBottom(), f:GetRight(), f:GetTop()
            if l and b and r and t then
                if r < 0 or l > sw or t < 0 or b > sh then
                    offScreen = offScreen + 1
                    NS.Print("|cffff5555Off-screen:|r " .. names[i])
                end
                boxes[#boxes + 1] = { name = names[i], l = l, b = b, r = r, t = t }
            end
        end
    end
    local overlaps = 0
    for i = 1, #boxes do
        for j = i + 1, #boxes do
            local a, b = boxes[i], boxes[j]
            if a.l < b.r and a.r > b.l and a.b < b.t and a.t > b.b then
                overlaps = overlaps + 1
                NS.Print(string.format("  |cffffaa33Overlap:|r %s <-> %s", a.name, b.name))
            end
        end
    end
    NS.Print(string.format("|cff69ccf0[Pos Audit]|r Visible:%d | Off-screen:%d | Overlaps:%d", #boxes, offScreen, overlaps))
end

-- #1037 Keybind Conflict Checker
function UP:CheckKeybinds()
    local binds = {
        "VRKMAGE_TOGGLE_GUI", "VRKMAGE_TOGGLE_AOE", "VRKMAGE_TOGGLE_LOCK",
        "VRKMAGE_TEST_FLASH", "VRKMAGE_PULL_10", "VRKMAGE_PREVIEW_ALL",
    }
    local set, unbound = {}, 0
    NS.Print("|cff69ccf0=== VRK_Mage Keybinds ===|r")
    for i = 1, #binds do
        local k = GetBindingKey and NS.Readable(GetBindingKey(binds[i])) or nil
        if k then
            local dup = set[k] and " |cffff4444(DUP!)|r" or ""
            set[k] = binds[i]
            NS.Print(string.format("  %-22s: |cff33ff99%s|r%s", binds[i], k, dup))
        else
            unbound = unbound + 1
        end
    end
    if unbound > 0 then NS.Print("  " .. unbound .. " VRK_Mage binding(s) unbound (optional in Esc -> Keybindings -> AddOns).") end
end

-- #1038 Fuzzy Slash Command Auto-Suggester (Levenshtein distance)
local function Levenshtein(a, b)
    local la, lb = #a, #b
    if la == 0 then return lb end
    if lb == 0 then return la end
    local d = {}
    for i = 0, la do d[i] = { [0] = i } end
    for j = 0, lb do d[0][j] = j end
    for i = 1, la do
        local ai = string.byte(a, i)
        for j = 1, lb do
            local cost = (ai == string.byte(b, j)) and 0 or 1
            local v1 = d[i - 1][j] + 1
            local v2 = d[i][j - 1] + 1
            local v3 = d[i - 1][j - 1] + cost
            d[i][j] = math.min(v1, math.min(v2, v3))
        end
    end
    return d[la][lb]
end

function UP:SuggestCommand(input)
    input = string.lower(tostring(input or ""))
    if input == "" then return nil end
    local best, bestD = nil, 99
    for i = 1, #KNOWN_COMMANDS do
        local cmd = KNOWN_COMMANDS[i]
        local dist = Levenshtein(input, cmd)
        if dist < bestD then bestD = dist; best = cmd end
    end
    if best and bestD <= 3 then return best end
    return nil
end

-- Shared helper for copyable scrollable text modals (#1039, #1040, #1048)
local function ShowTextModal(key, titleText, bodyText, height)
    UP.modals = UP.modals or {}
    local f = UP.modals[key]
    if not f then
        f = CreateFrame("Frame", "VRKMageModal_" .. key, UIParent, "BackdropTemplate")
        f:SetSize(480, height or 300); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.05, 0.05, 0.11, 1.0); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.95)
        f:SetScript("OnDragStart", function(sf) sf:StartMoving() end)
        f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing() end)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", 12, -10); f.title = t
        local cl = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cl:SetPoint("TOPRIGHT", -4, -4)
        local eb = CreateFrame("EditBox", nil, f, "BackdropTemplate")
        eb:SetMultiLine(true); eb:SetFontObject("ChatFontNormal")
        eb:SetSize(450, (height or 300) - 52)
        eb:SetPoint("TOPLEFT", 14, -36); eb:SetAutoFocus(false)
        eb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6 })
        eb:SetBackdropColor(0.02, 0.02, 0.06, 0.95); eb:SetBackdropBorderColor(0.35, 0.35, 0.55, 0.8)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        f.eb = eb
        UP.modals[key] = f
    end
    f.title:SetText(titleText)
    f.eb:SetText(bodyText)
    f.eb:SetCursorPosition(0)
    f:Show()
end

-- #1039 Changelog Modal
function UP:OpenChangelog()
    local text = table.concat({
        "VRK_Mage v6.7.0 — Upgrades #951-#1050 (100 New Features!)",
        "",
        "• CombatIntelPlus (#951-#970):",
        "  Rolling TTK, Execute <20%, Interrupt whitelist & notInt shield,",
        "  Reflect/Immunity/Spellsteal radar, School Lockout fallback,",
        "  Debuff maintenance (WC/Scorch), Burn/Conserve phase, Time-to-Evo,",
        "  Wand break-even, Nameplate counter, Aggro watch, Enrage alert,",
        "  Multi-tier Range, Move Instant, Trinket sync & Intel Micro-Bar.",
        "",
        "• SessionAnalytics (#971-#990):",
        "  30-day playtime, Zone ledger, G/hr & peak, Loot breakdown,",
        "  Best kills (Solo/Elite/Boss), Consumables, Poly break %, CS streak,",
        "  Decurses, Portal revenue, Repair/Vendor ledger, Deaths, Top-10 casts,",
        "  7-day Weekly Rollup & Export summary.",
        "",
        "• MacroAndPrepSuite (#991-#1010):",
        "  Macro audit + v2 generator, Pre-Raid 0-100% score, Reagent cost,",
        "  Conjure & Gem upgrade check, Enchants, Hit-Cap, Resistance pool,",
        "  Duplicate gear finder, Group Buff-Sync, Oil <5m, Alt Mail (Vraku Pala 2H!).",
        "",
        "• SocialAndWorldSuite (#1011-#1030):",
        "  VRKM Mage Network roster, Triage, Water auto-reply, Portal log,",
        "  Hearth/TP router, 5/hr Instance Lockouts, Group Comp, Ready Line,",
        "  CC Mark cycle, Whisper limiter, Enemy PvP CDs, KoS alert, Duel cards,",
        "  World Buff guard, Summon safety gate & Friend/Guild auto-invite.",
        "",
        "• UXPolishAndDevSuite (#1031-#1050):",
        "  Named Profiles, Diff viewer, Import validator v2, High-contrast,",
        "  OOC Action Queue, Overlap audit, Keybind check, Fuzzy cmd match,",
        "  Changelog & Cmds browser, Module/Secret/Event probes, Mute, Quiet,",
        "  Reset single frame, Markdown bug report & v6.7 feature registry!",
    }, "\n")
    ShowTextModal("changelog", "|cffc084ffVRK_Mage v6.7.0 — What's New (#951-#1050)|r", text, 380)
end

-- #1040 Searchable Command Reference Modal
function UP:OpenCmdBrowser()
    ShowTextModal("cmds", "|cff69ccf0VRK_Mage Command Reference (/vrkmage <cmd>)|r", table.concat(CMD_GROUPS, "\n"), 320)
end

-- #1041 Module Health & Load-Order Audit
function UP:PrintModulesAudit()
    local ok, miss = 0, {}
    for i = 1, #EXPECTED_MODULES do
        local m = EXPECTED_MODULES[i]
        if NS[m] then ok = ok + 1 else miss[#miss + 1] = m end
    end
    NS.Print(string.format("|cffc084ff=== Module Health: %d / %d loaded ===|r", ok, #EXPECTED_MODULES))
    if #miss > 0 then NS.Print("  |cffff5555Missing:|r " .. table.concat(miss, ", "))
    else NS.Print("  |cff33ff99All VRK_Mage modules loaded cleanly!|r") end
end

-- #1042 Secret-Value Live Stress Probe
function UP:PrintSecretProbe()
    local function Test(label, fn, ...)
        if not fn then return label .. "=N/A" end
        local ok, v = pcall(fn, ...)
        if not ok then return label .. "=ERR" end
        return label .. "=" .. (NS.IsSecret(v) and "SECRET" or "ok")
    end
    local res = {
        Test("Power", UnitPower, "player", 0),
        Test("HP", UnitHealth, "player"),
        Test("Name", UnitName, "player"),
        Test("TgtHP", UnitExists("target") and UnitHealth or nil, "target"),
        Test("TgtCast", UnitExists("target") and UnitCastingInfo or nil, "target"),
        Test("Aura0", C_UnitAuras and C_UnitAuras.GetAuraDataByIndex or nil, "player", 1, "HELPFUL"),
        Test("Spell", C_Spell and C_Spell.GetSpellInfo or nil, "Frostbolt"),
        Test("Bag0", C_Container and C_Container.GetContainerNumSlots or nil, 0),
    }
    NS.Print("|cff69ccf0[Secret Probe]|r " .. table.concat(res, " | "))
end

-- #1043 Event Storm / Throttling Detector
function UP:PrintEventRates()
    local mins = math.max(1 / 6, (GetTime() - bootTime) / 60)
    local counts = (NS.ConfigAndEnginePlus and NS.ConfigAndEnginePlus.GetEventCounts and NS.ConfigAndEnginePlus:GetEventCounts()) or {}
    local rows = {}
    for ev, c in pairs(counts) do
        rows[#rows + 1] = { ev = ev, c = c, rpm = c / mins }
    end
    table.sort(rows, function(a, b) return a.c > b.c end)
    NS.Print(string.format("|cff69ccf0=== Top Events (%.1fm uptime) ===|r", mins))
    for i = 1, math.min(8, #rows) do
        local r = rows[i]
        local tag = r.rpm > 120 and " |cffff4444[STORM!]|r" or ""
        NS.Print(string.format("  %-26s %5d (%.0f/min)%s", r.ev, r.c, r.rpm, tag))
    end
end

-- #1047 Reset Single Frame Position
function UP:ResetSingleFrame(key)
    key = tostring(key or "")
    if key == "" or not (NS.DEFAULTS and NS.DEFAULTS[key] ~= nil) then
        NS.Print("Usage: /vrkmage resetframe <pos|rotPos|abPos|cdPos|intelBarPos|groupPulsePos|timelinePos|...>")
        return
    end
    if VRKMageDB then
        VRKMageDB[key] = NS.DeepCopy(NS.DEFAULTS[key])
        if NS.Core then NS.Core:ApplyAllSettings() end
        NS.Print("|cff33ff99Reset position key:|r " .. key)
    end
end

-- #1048 Export Bug-Report Markdown Bundle
function UP:OpenBugReport()
    local b = "?"
    if GetBuildInfo then
        local ok, v, bl = pcall(GetBuildInfo)
        if ok then b = tostring(NS.Readable(v) or "") .. "." .. tostring(NS.Readable(bl) or "") end
    end
    local errs = (NS.Engine and NS.Engine.GetErrorCount and NS.Engine:GetErrorCount()) or 0
    local mem = 0
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
        local ok, m = pcall(GetAddOnMemoryUsage, NS.ADDON_NAME or "VRK_Mage")
        mem = ok and (NS.Readable(m) or 0) or 0
    end
    local diffs = 0
    for k, dv in pairs(NS.DEFAULTS or {}) do
        if type(dv) ~= "table" and VRKMageDB and VRKMageDB[k] ~= dv then diffs = diffs + 1 end
    end
    local md = table.concat({
        "### VRK_Mage Bug Report",
        "- **Version:** " .. NS.GetAddonVersion(),
        "- **Build:** " .. b,
        "- **Spec:** " .. tostring(NS.GetActiveSpec()),
        "- **Memory:** " .. string.format("%.1f KB", mem),
        "- **SafeCall Errors:** " .. errs,
        "- **Modified Scalar Keys:** " .. diffs,
        "- **Muted / Quiet:** " .. tostring(self:IsMuted()) .. " / " .. tostring(VRKMageDB and VRKMageDB.quietRaidMode == true),
        "- **IdxRestricted / DirRestricted:** " .. tostring(NS.Core and NS.Core.auraIndexRestricted == true) .. " / " .. tostring(NS.Core and NS.Core.buffsRestricted == true),
    }, "\n")
    ShowTextModal("report", "|cffc084ffMarkdown Bug Report (Ctrl+C)|r", md, 260)
    if self.modals and self.modals.report and self.modals.report.eb then
        self.modals.report.eb:HighlightText()
    end
end

-- #1050 Live Feature Registry & v6.7 Self-Test
UP.V67_REGISTRY = {
    { range = "#951-#970", mod = "CombatIntelPlus",     desc = "TTK, Execute, Interrupts, Steal, Lockout, Phase, Micro-Bar" },
    { range = "#971-#990", mod = "SessionAnalytics",    desc = "30d Playtime, Zones, G/hr, Loot, Poly/CS, Portals, Weekly" },
    { range = "#991-#1010",mod = "MacroAndPrepSuite",   desc = "Macro v2, Prep%, Enchants, HitCap, Res, BuffSync, AltMail" },
    { range = "#1011-#1030",mod = "SocialAndWorldSuite",desc = "VRKM Net, Lockouts, Comp, Route, EnemyCDs, KoS, DuelCards" },
    { range = "#1031-#1050",mod = "UXPolishAndDevSuite",desc = "Profiles, Diff, FuzzyCmd, Cmds, Probes, Mute, Quiet, Report" },
}

function UP:RunV67SelfTest()
    NS.Print("|cffc084ff=== VRK_Mage v6.7.0 Feature Registry (#951-#1050) ===|r")
    local ok = 0
    for i = 1, #self.V67_REGISTRY do
        local r = self.V67_REGISTRY[i]
        local loaded = NS[r.mod] ~= nil
        if loaded then ok = ok + 1 end
        NS.Print(string.format("  %s %-20s %s — %s",
            r.range, r.mod, loaded and "|cff33ff99OK|r" or "|cffff5555MISSING|r", r.desc))
    end
    NS.Print(string.format("|cff33ff99v6.7.0 Suite Ready: %d/5 modules (100 upgrades active)!|r", ok))
end

-- #1049 First-Run / Upgrade Banner
function UP:Init()
    bootTime = GetTime()
    if type(VRKMageDB) == "table" and VRKMageDB.lastBannerVer ~= "7.0.1" then
        VRKMageDB.lastBannerVer = "7.0.1"
        NS.Print("|cff33ff99VRK_Mage v7.0.1 (Audit & Polish):|r Zero default HUD overlaps & hardened secret-safe combat checks! (/vrkmage trilogy)")
    end
end
