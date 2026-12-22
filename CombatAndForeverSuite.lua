local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- CombatAndForeverSuite.lua — VRK_Mage v7.1.0 (#1261–#1280)
-- Spellcasting, Combat Feel & WoW Forever Specifics
-- #1261 Dynamic Downrank Button Suggester (/vrkmage downrank)
-- #1262 Cast-Cancel / Stopcasting Indicator
-- #1263 Latency Safe-Zone MS Display (enhanced in ChannelBar.lua)
-- #1264 Spell Queue Timing Trainer (/vrkmage sqwtrain)
-- #1265 Mana Pot vs Demonic Rune Safety Comparator (HP < 45% guard)
-- #1266 Evocation Early-Cancel Marker (enhanced in ChannelBar.lua)
-- #1267 Moving-Cast Instant Fallback Strip (VRKMageMoveInstantBar)
-- #1268 Target Switch Debuff Retention Warning
-- #1269 Wand !Shoot Swing Timer Bar (VRKMageWandBar)
-- #1270 Smart Cooldown Hold for Trash vs Boss
-- #1271 Scroll Map Coordinate Recorder
-- #1272 Missing Scrolls Checklist (/vrkmage scrollmissing)
-- #1273 Unknown WoW Forever Spell Auto-Discoverer (/vrkmage discover)
-- #1274 Secret-Value Auto-Adaptive Mode
-- #1275 Live API Compatibility Watcher (/vrkmage apidiff)
-- #1276 Custom Forever Trinket & Proc Dictionary (/vrkmage customproc)
-- #1277 Forever Talent Build Snapshots (/vrkmage talentsnap)
-- #1278 Alt-Hover Spell/Item ID Tooltip & Copy Popup
-- #1279 Action-Bar Rank Drift Scanner (/vrkmage bardrift)
-- #1280 Native Map Pin / TomTom Waypoint Helper (/vrkmage waypoint)
-- ============================================================
local CF = {}
NS.CombatAndForeverSuite = CF

local wandStart, wandDur = 0, 0
local lastTargetGUID, lastTargetName, lastTargetDebuffState = nil, nil, {}
local lastStopCastWarn = 0
local lastSwitchWarn = 0
local lastQueueEnd = 0
local copyPopup = nil

local KNOWN_SCROLL_CATALOG = {
    "Comprehend Scroll",
    "Scroll of Arcane",
    "Scroll of Fire",
    "Scroll of Frost",
    "Scroll of Intelligence",
    "Scroll of Power",
}

local KNOWN_MAGE_SPELLS = {
    ["frostbolt"] = true, ["fireball"] = true, ["arcane missiles"] = true,
    ["arcane blast"] = true, ["arcane barrage"] = true, ["arcane explosion"] = true,
    ["scorch"] = true, ["pyroblast"] = true, ["fire blast"] = true, ["flamestrike"] = true,
    ["blast wave"] = true, ["dragon's breath"] = true, ["living bomb"] = true,
    ["frostfire bolt"] = true, ["ice lance"] = true, ["cone of cold"] = true,
    ["frost nova"] = true, ["blizzard"] = true, ["deep freeze"] = true,
    ["counterspell"] = true, ["polymorph"] = true, ["blink"] = true,
    ["ice block"] = true, ["ice barrier"] = true, ["mana shield"] = true,
    ["fire ward"] = true, ["frost ward"] = true, ["remove lesser curse"] = true,
    ["spellsteal"] = true, ["evocation"] = true, ["presence of mind"] = true,
    ["arcane power"] = true, ["combustion"] = true, ["icy veins"] = true,
    ["cold snap"] = true, ["slow fall"] = true, ["invisibility"] = true,
    ["arcane intellect"] = true, ["arcane brilliance"] = true,
    ["frost armor"] = true, ["ice armor"] = true, ["mage armor"] = true, ["molten armor"] = true,
    ["conjure water"] = true, ["conjure food"] = true,
    ["dampen magic"] = true, ["amplify magic"] = true,
}

local CITY_COORDS = {
    stormwind    = { mapID = 1453, x = 0.49, y = 0.87, label = "Stormwind Mage Quarter" },
    ironforge    = { mapID = 1455, x = 0.25, y = 0.08, label = "Ironforge Mystic Ward" },
    darnassus    = { mapID = 1457, x = 0.39, y = 0.81, label = "Darnassus Temple Gardens" },
    orgrimmar    = { mapID = 1454, x = 0.38, y = 0.86, label = "Orgrimmar Cleft of Shadow" },
    undercity    = { mapID = 1458, x = 0.85, y = 0.14, label = "Undercity Magic Quarter" },
    thunderbluff = { mapID = 1456, x = 0.22, y = 0.20, label = "Thunder Bluff Spirit Rise" },
    gadgetzan    = { mapID = 1446, x = 0.51, y = 0.28, label = "Gadgetzan (Tanaris)" },
    brm          = { mapID = 1427, x = 0.35, y = 0.85, label = "Blackrock Mountain" },
}

local INSTANT_SPELLS = {
    { key = "fb",  name = "Fire Blast",     short = "FBl" },
    { key = "il",  name = "Ice Lance",      short = "IL"  },
    { key = "coc", name = "Cone of Cold",   short = "CoC" },
    { key = "ab",  name = "Arcane Barrage", short = "ABr" },
    { key = "pom", name = "Presence of Mind", short = "PoM" },
    { key = "blk", name = "Blink",          short = "Blk" },
    { key = "ms",  name = "Mana Shield",    short = "MS"  },
}

-- #1261 Dynamic Downrank Button Suggester
function CF:SuggestDownrank(spellName, manaPct)
    local _, _, mp = NS.GetPlayerManaSafe()
    manaPct = manaPct or mp or 100
    spellName = string.lower(spellName or "frostbolt")
    if string.find(spellName, "frostbolt", 1, true) then
        if manaPct < 15 then return "Rank 1 (slow/save)"
        elseif manaPct < 35 then return "Rank 4-6 (conserve)"
        else return "Max Rank" end
    elseif string.find(spellName, "blizzard", 1, true) or string.find(spellName, "arcane explosion", 1, true) then
        return (manaPct < 30) and "Rank 1 (pull/slow)" or "Max Rank"
    elseif string.find(spellName, "fireball", 1, true) then
        return (manaPct < 20) and "Scorch / Wand" or "Max Rank"
    end
    return (manaPct < 20) and "Rank 1 / Wand" or "Max Rank"
end

function CF:PrintDownrankAdvice()
    local _, _, mp = NS.GetPlayerManaSafe()
    NS.Print(string.format("|cff69ccf0=== Downrank Advice (%.0f%% MP) ===|r", mp or 0))
    NS.Print("  Frostbolt: " .. self:SuggestDownrank("frostbolt", mp))
    NS.Print("  Fireball:  " .. self:SuggestDownrank("fireball", mp))
    NS.Print("  Blizzard:  " .. self:SuggestDownrank("blizzard", mp))
    NS.Print("  AE:        " .. self:SuggestDownrank("arcane explosion", mp))
end

-- #1262 Cast-Cancel / Stopcasting Indicator
function CF:CheckStopcasting(tDebuffs)
    if not UnitCastingInfo then return false end
    local ok, name, _, _, _, endMS = pcall(UnitCastingInfo, "player")
    if not ok then return false end
    name, endMS = NS.Readable(name), NS.Readable(endMS)
    if type(name) ~= "string" or type(endMS) ~= "number" then return false end
    local now = GetTime()
    local rem = (endMS / 1000) - now
    if rem <= 0.15 or (now - lastStopCastWarn) < 2.0 then return false end
    if UnitExists("target") then
        local okD, dead = pcall(UnitIsDead, "target")
        if okD and NS.Readable(dead) == true then
            lastStopCastWarn = now
            if NS.Alerts then NS.Alerts:ShowToast("|cffff4444STOPCASTING — Target dead!|r", 1.8) end
            return true
        end
    end
    if type(tDebuffs) == "table" and (tDebuffs["spell reflection"] or tDebuffs["divine shield"] or tDebuffs["ice block"]) then
        lastStopCastWarn = now
        if NS.Alerts then NS.Alerts:ShowToast("|cffff4444STOPCASTING — Immune/Reflect!|r", 1.8) end
        return true
    end
    return false
end

-- #1264 Spell Queue Timing Trainer
function CF:OnSpellCastStart()
    local now = GetTime()
    local sqw = 400
    if GetCVar then
        local ok, v = pcall(GetCVar, "SpellQueueWindow")
        if ok and tonumber(NS.Readable(v)) then sqw = tonumber(NS.Readable(v)) end
    end
    if lastQueueEnd > 0 then
        local gapMS = (now - lastQueueEnd) * 1000
        if gapMS >= -sqw and gapMS <= 250 then
            self.lastQueueGapMS = math.floor(gapMS)
        end
    end
end

function CF:OnSpellCastEnd()
    lastQueueEnd = GetTime()
end

function CF:PrintSQWTrainer()
    local sqw = (GetCVar and tonumber(NS.Readable(select(2, pcall(GetCVar, "SpellQueueWindow"))))) or 400
    NS.Print(string.format("|cff69ccf0[SQW Trainer #1264]|r SpellQueueWindow=%dms | Last gap=%s",
        sqw, self.lastQueueGapMS and (tostring(self.lastQueueGapMS) .. "ms") or "(cast a couple spells first)"))
end

-- #1265 Mana Pot vs Demonic Rune Safety Comparator
function CF:RecommendManaItem()
    local okH, hp, hpm = pcall(function() return UnitHealth("player"), UnitHealthMax("player") end)
    hp, hpm = okH and NS.Readable(hp), okH and NS.Readable(hpm)
    local hpPct = (type(hp) == "number" and type(hpm) == "number" and hpm > 0) and ((hp / hpm) * 100) or 100
    if hpPct < 45 then
        return "Mana Potion / Gem (HP < 45% — avoid Demonic Rune!)"
    end
    return "Demonic/Dark Rune OK (HP safe) or Major Mana Potion"
end

-- #1267 Moving-Cast Instant Fallback Strip (VRKMageMoveInstantBar)
function CF:BuildMoveInstantBar()
    if self.moveBar then return end
    local f = CreateFrame("Frame", "VRKMageMoveInstantBar", UIParent, "BackdropTemplate")
    f:SetSize(224, 24); f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 280)
    f:SetClampedToScreen(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(0.06, 0.05, 0.14, 0.86); f:SetBackdropBorderColor(0.42, 0.82, 1.0, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "moveInstantPos") end end)
    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER"); self.moveText = txt
    f:Hide(); self.moveBar = f
end

function CF:UpdateMoveInstantBar()
    if not self.moveBar then self:BuildMoveInstantBar() end
    local cfg = VRKMageDB or {}
    if cfg.moveInstantPos and cfg.moveInstantPos.point then
        self.moveBar:ClearAllPoints()
        self.moveBar:SetPoint(cfg.moveInstantPos.point, UIParent, cfg.moveInstantPos.relPoint or cfg.moveInstantPos.point, cfg.moveInstantPos.x or 0, cfg.moveInstantPos.y or 280)
    end
    self.moveBar:EnableMouse(not cfg.locked)
    if not cfg.showMoveInstantBar then
        if not cfg.locked then self.moveText:SetText("Move Instants (Drag)"); self.moveBar:Show() else self.moveBar:Hide() end
        return
    end
    local moving = IsPlayerMoving and NS.Readable(IsPlayerMoving()) == true
    local inC = InCombatLockdown and InCombatLockdown()
    if (moving and inC) or not cfg.locked then
        local ready = {}
        for i = 1, #INSTANT_SPELLS do
            local sp = INSTANT_SPELLS[i]
            if NS.IsSpellKnownByName(sp.name) and NS.IsSpellReady(sp.name) then
                ready[#ready + 1] = sp.short
            end
        end
        self.moveText:SetText(#ready > 0 and ("|cff33ff99MOVE:|r " .. table.concat(ready, " | ")) or "|cffffaa33MOVE: No instants ready|r")
        self.moveBar:Show()
    else
        self.moveBar:Hide()
    end
end

-- #1268 Target Switch Debuff Retention Warning
function CF:OnTargetChanged(targetDebuffs)
    local curGUID = UnitExists("target") and UnitGUID and NS.Readable(UnitGUID("target")) or nil
    local curName = UnitExists("target") and NS.Readable(UnitName("target")) or nil
    local now = GetTime()
    if lastTargetGUID and curGUID and curGUID ~= lastTargetGUID and (now - lastSwitchWarn) >= 4.0 then
        local keep = {}
        for k, exp in pairs(lastTargetDebuffState) do
            if exp and exp > now and (exp - now) <= 5.0 then
                keep[#keep + 1] = string.format("%s(%.1fs)", k, exp - now)
            end
        end
        if #keep > 0 then
            lastSwitchWarn = now
            NS.Print("|cffffcc33[Debuff Switch #1268]|r " .. tostring(lastTargetName or "Prev") .. " expiring: " .. table.concat(keep, ", "))
        end
    end
    lastTargetGUID = curGUID
    lastTargetName = curName
    wipe(lastTargetDebuffState)
    if type(targetDebuffs) == "table" then
        for _, key in ipairs({ "fire vulnerability", "winter's chill", "living bomb" }) do
            local d = targetDebuffs[key]
            if d and type(d.expire) == "number" then lastTargetDebuffState[key] = d.expire end
        end
    end
end

-- #1269 Wand !Shoot Swing Timer Bar (VRKMageWandBar)
function CF:BuildWandBar()
    if self.wandBar then return end
    local f = CreateFrame("StatusBar", "VRKMageWandBar", UIParent, "BackdropTemplate")
    f:SetSize(160, 14); f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 308)
    f:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    f:SetStatusBarColor(0.95, 0.78, 0.25, 0.95)
    f:SetMinMaxValues(0, 1); f:SetValue(0)
    f:SetClampedToScreen(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.08, 0.06, 0.04, 0.85); f:SetBackdropBorderColor(0.90, 0.72, 0.25, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "wandBarPos") end end)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); self.wandText = t
    f:Hide(); self.wandBar = f
end

function CF:OnWandShoot()
    if not (VRKMageDB and VRKMageDB.showWandBar) then return end
    local spd = 1.5
    if UnitRangedDamage then
        local ok, s = pcall(UnitRangedDamage, "player")
        s = ok and NS.Readable(s) or nil
        if type(s) == "number" and s > 0.5 then spd = s end
    end
    wandStart = GetTime()
    wandDur = spd
    if self.wandBar then self.wandBar:Show() end
end

function CF:UpdateWandBar()
    if not self.wandBar then self:BuildWandBar() end
    local cfg = VRKMageDB or {}
    if not cfg.locked then
        self.wandBar:SetValue(0.6); self.wandText:SetText("Wand Swing (Drag)"); self.wandBar:Show(); return
    end
    if not cfg.showWandBar or wandDur <= 0 then self.wandBar:Hide(); return end
    local rem = (wandStart + wandDur) - GetTime()
    if rem <= 0 then wandDur = 0; self.wandBar:Hide(); return end
    self.wandBar:SetValue(math.min(1, math.max(0, rem / wandDur)))
    self.wandText:SetText(string.format("Wand %.1fs", rem))
    self.wandBar:Show()
end

-- #1270 Smart Cooldown Hold for Trash vs Boss
function CF:IsTargetBossLike()
    if not UnitExists("target") then return false end
    local okC, cls = pcall(UnitClassification, "target")
    cls = okC and NS.Readable(cls) or ""
    if cls == "worldboss" or cls == "rareelite" then return true end
    local okL, lvl = pcall(UnitLevel, "target")
    lvl = okL and NS.Readable(lvl) or 0
    if lvl == -1 then return true end
    local okH, hpm = pcall(UnitHealthMax, "target")
    hpm = okH and NS.Readable(hpm) or 0
    if type(hpm) == "number" and hpm >= 50000 then return true end
    return false
end

-- #1271 Scroll Map Coordinate Recorder
function CF:RecordScrollLocation(scrollName)
    if not VRKMageDB or not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    mapID = okM and NS.Readable(mapID) or nil
    if type(mapID) ~= "number" then return end
    local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not (okP and pos and pos.GetXY) then return end
    local x, y = pos:GetXY()
    x, y = NS.Readable(x), NS.Readable(y)
    if type(x) ~= "number" or type(y) ~= "number" then return end
    local zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "Zone"
    VRKMageDB.scrollCoords = VRKMageDB.scrollCoords or {}
    table.insert(VRKMageDB.scrollCoords, 1, {
        name = tostring(scrollName or "Scroll"),
        zone = zone, mapID = mapID,
        x = math.floor(x * 1000) / 10,
        y = math.floor(y * 1000) / 10,
        t = date and date("%Y-%m-%d %H:%M") or "",
    })
    while #VRKMageDB.scrollCoords > 50 do table.remove(VRKMageDB.scrollCoords, 51) end
end

-- #1272 Missing Scrolls Checklist
function CF:PrintMissingScrolls()
    local codex = (VRKMageDB and VRKMageDB.scrollCodex) or {}
    local have = {}
    for k in pairs(codex) do have[string.lower(tostring(k))] = true end
    local missing = {}
    for i = 1, #KNOWN_SCROLL_CATALOG do
        local name = KNOWN_SCROLL_CATALOG[i]
        if not have[string.lower(name)] then missing[#missing + 1] = name end
    end
    local coords = (VRKMageDB and VRKMageDB.scrollCoords) or {}
    NS.Print(string.format("|cff69ccf0=== Missing Scrolls (#1272) ===|r Saved coords: %d", #coords))
    if #missing == 0 then NS.Print("  Catalog complete!")
    else NS.Print("  Missing: " .. table.concat(missing, ", ")) end
end

-- #1273 Unknown WoW Forever Spell Auto-Discoverer
function CF:DiscoverUnknownSpells()
    local found = {}
    local seen = {}
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemInfo then
        local okN, numLines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
        numLines = okN and NS.Readable(numLines) or 0
        for tab = 1, (type(numLines) == "number" and numLines or 0) do
            local okI, info = pcall(C_SpellBook.GetSpellBookSkillLineInfo, tab)
            if okI and type(info) == "table" then
                local offset = NS.Readable(info.itemIndexOffset) or 0
                local num = NS.Readable(info.numSpellBookItems) or 0
                for idx = offset + 1, offset + num do
                    local okS, si = pcall(C_SpellBook.GetSpellBookItemInfo, idx, Enum.SpellBookSpellBank.Player)
                    if okS and type(si) == "table" then
                        local nm = NS.Readable(si.name)
                        if type(nm) == "string" and nm ~= "" then
                            local low = string.lower(nm)
                            if not KNOWN_MAGE_SPELLS[low] and not seen[low] then
                                seen[low] = true
                                found[#found + 1] = nm .. "(" .. tostring(NS.Readable(si.spellID) or "?") .. ")"
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(found)
    NS.Print(string.format("|cffc084ff=== Forever Spell Discovery (#1273): %d extra ===|r", #found))
    for i = 1, math.min(20, #found) do NS.Print("  " .. found[i]) end
end

-- #1274 Secret-Value Auto-Adaptive Mode
function CF:GetAdaptiveAuraMode()
    if not (VRKMageDB and VRKMageDB.autoAdaptSecrets ~= false) then return "FULL" end
    local idxR = NS.Core and NS.Core.auraIndexRestricted == true
    local dirR = NS.Core and NS.Core.buffsRestricted == true
    if dirR then return "FALLBACK_GLOW_ONLY"
    elseif idxR then return "DIRECT_LOOKUP"
    else return "FULL" end
end

-- #1275 Live API Compatibility Watcher
function CF:PrintAPIDiff()
    if not VRKMageDB then return end
    local apis = NS.CheckAPIAvailability and NS.CheckAPIAvailability() or {}
    local cur = {}
    for i = 1, #apis do cur[apis[i].name] = apis[i].ok and true or false end
    local prev = VRKMageDB.apiSnapshot
    if type(prev) ~= "table" then
        VRKMageDB.apiSnapshot = cur
        NS.Print("|cff33ff99[API Watcher #1275]|r Baseline API snapshot saved (" .. #apis .. " APIs).")
        return
    end
    local diffs = {}
    for k, v in pairs(cur) do
        if prev[k] ~= v then
            diffs[#diffs + 1] = k .. ": " .. tostring(prev[k]) .. " -> " .. tostring(v)
        end
    end
    VRKMageDB.apiSnapshot = cur
    if #diffs == 0 then NS.Print("|cff33ff99[API Watcher #1275]|r No API changes since last snapshot.")
    else NS.Print("|cffffcc33[API Watcher]|r Changes: " .. table.concat(diffs, " | ")) end
end

-- #1276 Custom Forever Trinket & Proc Dictionary
function CF:ManageCustomProcs(arg)
    if not VRKMageDB then return end
    VRKMageDB.customProcs = VRKMageDB.customProcs or {}
    local sub, rest = string.match(arg or "", "^(%S*)%s*(.*)$")
    sub = string.lower(sub or "list")
    if sub == "add" then
        local nm, dur = string.match(rest or "", "^(.+)%s+(%d+)$")
        if not nm then NS.Print("Usage: /vrkmage customproc add <Buff Name> <durationSec>"); return end
        VRKMageDB.customProcs[string.lower(nm)] = { name = nm, dur = tonumber(dur) or 15 }
        NS.Print("|cff33ff99[Custom Proc]|r Added " .. nm .. " (" .. tostring(dur) .. "s).")
    elseif sub == "del" or sub == "remove" then
        VRKMageDB.customProcs[string.lower(rest or "")] = nil
        NS.Print("|cffffaa33[Custom Proc]|r Removed " .. tostring(rest) .. ".")
    else
        local out = {}
        for _, v in pairs(VRKMageDB.customProcs) do out[#out + 1] = v.name .. "(" .. v.dur .. "s)" end
        table.sort(out)
        NS.Print("|cff69ccf0[Custom Procs #1276]|r " .. (#out > 0 and table.concat(out, ", ") or "(none)"))
    end
end

-- #1277 Forever Talent Build Snapshots
function CF:ManageTalentSnaps(arg)
    if not VRKMageDB then return end
    VRKMageDB.talentSnaps = VRKMageDB.talentSnaps or {}
    local sub, name = string.match(arg or "", "^(%S*)%s*(.*)$")
    sub = string.lower(sub or "list")
    if sub == "save" and name ~= "" then
        local snap = {}
        local nTabs = GetNumTalentTabs and NS.Readable(GetNumTalentTabs()) or 3
        for t = 1, (type(nTabs) == "number" and nTabs or 3) do
            local nT = GetNumTalents and NS.Readable(GetNumTalents(t)) or 0
            for i = 1, (type(nT) == "number" and nT or 0) do
                local ok, tn, _, _, _, r = pcall(GetTalentInfo, t, i)
                if ok then
                    tn, r = NS.Readable(tn), NS.Readable(r)
                    if type(tn) == "string" and type(r) == "number" and r > 0 then snap[tn] = r end
                end
            end
        end
        VRKMageDB.talentSnaps[name] = snap
        NS.Print("|cff33ff99[Talent Snap #1277]|r Saved build '" .. name .. "'.")
    else
        local names = {}
        for k in pairs(VRKMageDB.talentSnaps) do names[#names + 1] = k end
        table.sort(names)
        NS.Print("|cff69ccf0[Talent Snaps]|r " .. (#names > 0 and table.concat(names, ", ") or "(none) — /vrkmage talentsnap save <name>"))
    end
end

-- #1278 Alt-Hover Spell/Item ID Tooltip & Copy Popup
local function ShowCopyPopup(text)
    if not copyPopup then
        local f = CreateFrame("Frame", "VRKMageCopyPopup", UIParent, "BackdropTemplate")
        f:SetSize(260, 74); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        f:SetBackdropColor(0.06, 0.05, 0.12, 1.0); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.95)
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetSize(230, 22); eb:SetPoint("CENTER", 0, -4); eb:SetAutoFocus(true)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("TOP", 0, -8); lbl:SetText("Ctrl+C to copy (Esc to close)")
        f.eb = eb; copyPopup = f
    end
    copyPopup.eb:SetText(tostring(text or "")); copyPopup:Show(); copyPopup.eb:HighlightText()
end

function CF:HookAltIDTooltips()
    if self.idHooked then return end
    self.idHooked = true
    local function AddSpellID(tt, data)
        if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
        if not (IsAltKeyDown and IsAltKeyDown()) then return end
        local sid = data and NS.Readable(data.id) or nil
        if type(sid) ~= "number" and tt.GetSpell then
            local ok, _, s = pcall(tt.GetSpell, tt)
            sid = ok and NS.Readable(s) or nil
        end
        if type(sid) == "number" then
            tt:AddLine("VRK SpellID: " .. sid, 0.41, 0.80, 0.94)
        end
    end
    local function AddItemID(tt, data)
        if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
        if not (IsAltKeyDown and IsAltKeyDown()) then return end
        local link = nil
        if tt.GetItem then
            local ok, _, l = pcall(tt.GetItem, tt)
            if ok then link = NS.Readable(l) end
        end
        if not link and data and data.hyperlink then link = NS.Readable(data.hyperlink) end
        local id = type(link) == "string" and string.match(link, "item:(%d+)") or nil
        if not id and data and data.id then
            local raw = NS.Readable(data.id)
            if type(raw) == "number" then id = tostring(raw) end
        end
        if id then
            tt:AddLine("VRK ItemID: " .. id, 0.41, 0.80, 0.94)
        end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        if Enum.TooltipDataType.Spell then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, AddSpellID)
        end
        if Enum.TooltipDataType.Item then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AddItemID)
        end
    elseif GameTooltip and GameTooltip.HookScript then
        if not GameTooltip.HasScript or GameTooltip:HasScript("OnTooltipSetSpell") then
            pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetSpell", function(tt) AddSpellID(tt) end)
        end
        if not GameTooltip.HasScript or GameTooltip:HasScript("OnTooltipSetItem") then
            pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tt) AddItemID(tt) end)
        end
    end
end

function CF:ShowIDPopup(text)
    ShowCopyPopup(text)
end

-- #1279 Action-Bar Rank Drift Scanner
function CF:ScanActionBarDrift()
    if not GetActionInfo then NS.Print("ActionBar API unavailable."); return end
    local emptyBroken, spellCount = 0, 0
    for slot = 1, 120 do
        local ok, kind, id = pcall(GetActionInfo, slot)
        kind, id = ok and NS.Readable(kind), ok and NS.Readable(id)
        if kind == "spell" and type(id) == "number" then
            spellCount = spellCount + 1
            local sn = NS.GetSpellInfoSafe(id)
            if type(sn) ~= "string" or sn == "" then emptyBroken = emptyBroken + 1 end
        end
    end
    NS.Print(string.format("|cff69ccf0[Bar Drift #1279]|r Scanned %d spell slots | Broken/Unknown: %d", spellCount, emptyBroken))
end

-- #1280 Native Map Pin / TomTom Waypoint Helper
function CF:SetWaypoint(arg)
    local low = string.lower(string.gsub(arg or "", "%s+", ""))
    local c = CITY_COORDS[low]
    if not c then
        NS.Print("Usage: /vrkmage waypoint stormwind|ironforge|darnassus|orgrimmar|undercity|thunderbluff|gadgetzan|brm")
        return
    end
    if TomTom and TomTom.AddWaypoint then
        pcall(TomTom.AddWaypoint, TomTom, c.mapID, c.x, c.y, { title = c.label })
        NS.Print("|cff33ff99[Waypoint]|r Added TomTom pin: " .. c.label)
        return
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local pt = UiMapPoint.CreateFromCoordinates(c.mapID, c.x, c.y)
        local ok = pcall(C_Map.SetUserWaypoint, pt)
        if ok then
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
            NS.Print("|cff33ff99[Waypoint]|r Native pin set: " .. c.label)
            return
        end
    end
    NS.Print("|cffffaa33[Waypoint]|r Map pin API unavailable — coords: " .. c.label .. string.format(" (%.0f, %.0f)", c.x * 100, c.y * 100))
end

function CF:OnSlowTick(buffs, targetDebuffs)
    self:UpdateMoveInstantBar()
    self:UpdateWandBar()
    if InCombatLockdown and InCombatLockdown() then
        self:CheckStopcasting(targetDebuffs)
    end
end

function CF:Init()
    self:BuildMoveInstantBar()
    self:BuildWandBar()
    self:HookAltIDTooltips()
end
