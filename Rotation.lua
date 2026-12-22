local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local Rotation = {}
NS.Rotation = Rotation

local FALLBACK_ICONS = {
    ["Arcane Blast"]     = "Interface\\Icons\\Spell_Arcane_Blast",
    ["Arcane Missiles"]  = "Interface\\Icons\\Spell_Nature_StarFall",
    ["Arcane Wrath"]     = "Interface\\Icons\\Spell_Arcane_Arcane04",
    ["Arcane Barrage"]   = "Interface\\Icons\\Ability_Mage_ArcaneBarrage",
    ["Arcane Power"]     = "Interface\\Icons\\Spell_Nature_Lightning",
    ["Presence of Mind"] = "Interface\\Icons\\Spell_Nature_EnchantArmor",
    ["Arcane Explosion"] = "Interface\\Icons\\Spell_Nature_WispSplode",
    ["Fireball"]         = "Interface\\Icons\\Spell_Fire_FlameBolt",
    ["Frostfire Bolt"]   = "Interface\\Icons\\Ability_Mage_FrostFireBolt",
    ["Pyroblast"]        = "Interface\\Icons\\Spell_Fire_Fireball02",
    ["Fire Blast"]       = "Interface\\Icons\\Spell_Fire_Fireball",
    ["Scorch"]           = "Interface\\Icons\\Spell_Fire_SoulBurn",
    ["Combustion"]       = "Interface\\Icons\\Spell_Fire_SealOfFire",
    ["Blast Wave"]       = "Interface\\Icons\\Spell_Holy_Excorcism_02",
    ["Flamestrike"]      = "Interface\\Icons\\Spell_Fire_SelfDestruct",
    ["Frostbolt"]        = "Interface\\Icons\\Spell_Frost_FrostBolt02",
    ["Ice Lance"]        = "Interface\\Icons\\Spell_Frost_FrostBlast",
    ["Cone of Cold"]     = "Interface\\Icons\\Spell_Frost_Glacier",
    ["Ice Barrier"]      = "Interface\\Icons\\Spell_Ice_Lament",
    ["Icy Veins"]        = "Interface\\Icons\\Spell_Frost_ColdHearted",
    ["Cold Snap"]        = "Interface\\Icons\\Spell_Frost_WizardMark",
    ["Blizzard"]         = "Interface\\Icons\\Spell_Frost_IceStorm",
    ["Frost Nova"]       = "Interface\\Icons\\Spell_Frost_FrostNova",
    ["Evocation"]        = "Interface\\Icons\\Spell_Nature_Purge",
    ["Shoot"]            = "Interface\\Icons\\Ability_ShootWand",
    ["Mana Gem"]         = "Interface\\Icons\\INV_Misc_Gem_Ruby_01",
    ["Blink"]            = "Interface\\Icons\\Spell_Arcane_Blink",
    ["Arcane Intellect"] = "Interface\\Icons\\Spell_Holy_MagicalSentry",
}

local COLORS = {
    proc  = { 0.90, 0.42, 1.00 },
    fire  = { 1.00, 0.46, 0.14 },
    frost = { 0.35, 0.88, 1.00 },
    free  = { 0.30, 0.92, 1.00 },
    burst = { 1.00, 0.78, 0.25 },
    cd    = { 0.72, 0.55, 1.00 },
    build = { 0.65, 0.45, 1.00 },
    weave = { 0.45, 0.78, 1.00 },
    mana  = { 0.25, 0.95, 0.58 },
    wand  = { 1.00, 0.84, 0.35 },
    chan  = { 0.55, 0.85, 1.00 },
    hold  = { 1.00, 0.32, 0.32 },
}

Rotation.known = {}
Rotation.keybinds = {}
Rotation.currentNow = nil
Rotation.currentNext = nil
Rotation.currentThen = nil
Rotation.phaseLabel = "ARCANE"
Rotation.phaseColor = { 0.72, 0.55, 1.00 }
Rotation.lastTTK = 999
local animTime = 0

-- ============================================================
-- #33 Rolling 6-10s TTK Estimator (Ring Buffer — Immune to heals/phases/mid-pull swap!)
-- ============================================================
local ttkTarget = nil
local ttkSamples = {}

local function UpdateTargetTTK(hpPct)
    local guid = (UnitGUID and NS.Readable(UnitGUID("target"))) or NS.Readable(UnitName("target"))
    local now = GetTime()
    if not guid or guid ~= ttkTarget then
        ttkTarget = guid
        wipe(ttkSamples)
        ttkSamples[1] = { t = now, pct = hpPct }
        Rotation.lastTTK = 999
        return 999
    end

    local last = ttkSamples[#ttkSamples]
    if not last or (now - last.t) >= 0.4 then
        ttkSamples[#ttkSamples + 1] = { t = now, pct = hpPct }
    end
    -- Keep last 10 seconds of samples
    while #ttkSamples > 2 and (now - ttkSamples[1].t) > 10.0 do
        table.remove(ttkSamples, 1)
    end
    -- Ignore heal spikes by comparing against highest sample in window vs current
    if #ttkSamples >= 2 then
        local oldest = ttkSamples[1]
        local dt = now - oldest.t
        local lost = oldest.pct - hpPct
        if dt >= 2.0 and lost >= 1.5 then
            local rate = lost / dt
            Rotation.lastTTK = math.max(1, hpPct / rate)
            return Rotation.lastTTK
        end
    end
    Rotation.lastTTK = 999
    return 999
end

-- ============================================================
-- #48 Extended Action-Bar Keybind Scanner (MultiBar5-7, ElvUI/Bartender/Dominos, mod:shift & item:)
-- ============================================================
local function ShortenKeybind(key)
    if type(key) ~= "string" or key == "" then return "" end
    key = string.gsub(key, "SHIFT%-", "S")
    key = string.gsub(key, "CTRL%-", "C")
    key = string.gsub(key, "ALT%-", "A")
    key = string.gsub(key, "NUMPAD", "N")
    key = string.gsub(key, "BUTTON", "M")
    key = string.gsub(key, "MOUSEWHEELUP", "WU")
    key = string.gsub(key, "MOUSEWHEELDOWN", "WD")
    key = string.gsub(key, "SPACE", "SP")
    if #key > 4 then key = string.sub(key, 1, 4) end
    return key
end

local BAR_PREFIXES = {
    { frame = "ActionButton",              bind = "ACTIONBUTTON" },
    { frame = "MultiBarBottomLeftButton",  bind = "MULTIACTIONBAR1BUTTON" },
    { frame = "MultiBarBottomRightButton", bind = "MULTIACTIONBAR2BUTTON" },
    { frame = "MultiBarRightButton",       bind = "MULTIACTIONBAR3BUTTON" },
    { frame = "MultiBarLeftButton",        bind = "MULTIACTIONBAR4BUTTON" },
    { frame = "MultiBar5Button",           bind = "MULTIACTIONBAR5BUTTON" },
    { frame = "MultiBar6Button",           bind = "MULTIACTIONBAR6BUTTON" },
    { frame = "MultiBar7Button",           bind = "MULTIACTIONBAR7BUTTON" },
}

local function ScanSlotIntoKeybinds(slot, bindKey)
    if type(slot) ~= "number" or slot <= 0 or type(bindKey) ~= "string" or bindKey == "" then return end
    local ok, aType, id = pcall(GetActionInfo, slot)
    aType = ok and NS.Readable(aType) or nil
    id = ok and NS.Readable(id) or nil
    local short = ShortenKeybind(bindKey)
    if aType == "spell" and id then
        local sName = NS.GetSpellInfoSafe(id)
        if sName and not Rotation.keybinds[sName] then
            Rotation.keybinds[sName] = short
        end
    elseif aType == "macro" and id and GetMacroSpell then
        local okM, mSpell = pcall(GetMacroSpell, id)
        mSpell = okM and NS.Readable(mSpell) or nil
        if mSpell then
            local sName = NS.GetSpellInfoSafe(mSpell) or (type(mSpell) == "string" and mSpell or nil)
            if sName and not Rotation.keybinds[sName] then
                Rotation.keybinds[sName] = short
            end
        end
        if GetMacroBody then
            local okB, body = pcall(GetMacroBody, id)
            body = okB and NS.Readable(body) or nil
            if type(body) == "string" then
                for itemID in string.gmatch(body, "item:(%d+)") do
                    if not Rotation.keybinds["item:" .. itemID] then
                        Rotation.keybinds["item:" .. itemID] = short
                    end
                end
            end
        end
    elseif aType == "item" and id then
        if not Rotation.keybinds["item:" .. tostring(id)] then
            Rotation.keybinds["item:" .. tostring(id)] = short
        end
    end
end

function Rotation:RefreshKeybinds()
    wipe(self.keybinds)
    if not GetActionInfo or not GetBindingKey then return end
    for b = 1, #BAR_PREFIXES do
        local p = BAR_PREFIXES[b]
        for i = 1, 12 do
            local btn = _G[p.frame .. i]
            local slot = btn and btn.action
            local bindKey = GetBindingKey(p.bind .. i)
            if slot and bindKey then
                ScanSlotIntoKeybinds(slot, bindKey)
            end
        end
    end
    -- Bartender4 / Dominos / ElvUI generic fallback
    for i = 1, 12 do
        local bt = _G["BT4Button" .. i]
        if bt and bt.action then
            ScanSlotIntoKeybinds(bt.action, GetBindingKey("CLICK BT4Button" .. i .. ":LeftButton") or GetBindingKey("ACTIONBUTTON" .. i))
        end
        local elv = _G["ElvUI_Bar1Button" .. i]
        if elv and elv._state_action then
            ScanSlotIntoKeybinds(elv._state_action, GetBindingKey("ACTIONBUTTON" .. i))
        end
    end
end

-- ============================================================
-- #36 Smart On-Use Trinket Classifier (skips PvP/defensive/utility trinkets!)
-- ============================================================
local NON_DPS_TRINKET_PATTERNS = {
    "insignia", "medallion", "removes all", "movement impairing", "charm", "fear",
    "armor", "health", "absorb", "reflect", "teleport", "hearth", "parachute",
    "slow fall", "swim", "breathing", "detect", "stealth", "track", "dodge", "block",
}

local function IsDPSOnUseTrinket(itemID, spName)
    if VRKMageDB and VRKMageDB.trinketBlacklist and VRKMageDB.trinketBlacklist[itemID] then
        return false
    end
    local low = string.lower(spName or "")
    for i = 1, #NON_DPS_TRINKET_PATTERNS do
        if string.find(low, NON_DPS_TRINKET_PATTERNS[i], 1, true) then
            return false
        end
    end
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
        if ok and data and data.lines then
            for i = 1, #data.lines do
                local txt = NS.Readable(data.lines[i].leftText)
                if type(txt) == "string" then
                    local lt = string.lower(txt)
                    if string.find(lt, "use:", 1, true) then
                        for p = 1, #NON_DPS_TRINKET_PATTERNS do
                            if string.find(lt, NON_DPS_TRINKET_PATTERNS[p], 1, true) then
                                return false
                            end
                        end
                        if string.find(lt, "spell", 1, true) or string.find(lt, "damage", 1, true)
                            or string.find(lt, "haste", 1, true) or string.find(lt, "crit", 1, true)
                            or string.find(lt, "casting speed", 1, true) or string.find(lt, "mana", 1, true) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return true
end

local function GetReadyOnUseTrinket(now)
    if not GetInventoryItemID or not GetItemSpell or not GetInventoryItemCooldown then return nil end
    for slot = 13, 14 do
        local okI, itemID = pcall(GetInventoryItemID, "player", slot)
        itemID = okI and NS.Readable(itemID) or nil
        if type(itemID) == "number" and itemID > 0 then
            local okS, spName = pcall(GetItemSpell, itemID)
            spName = okS and NS.Readable(spName) or nil
            if type(spName) == "string" and spName ~= "" and IsDPSOnUseTrinket(itemID, spName) then
                local okC, s, d, en = pcall(GetInventoryItemCooldown, "player", slot)
                s = okC and NS.Readable(s) or 0
                d = okC and NS.Readable(d) or 0
                en = okC and NS.Readable(en) or 0
                if en ~= 0 and (d <= 1.5 or (s + d - now) <= 0.1) then
                    return { id = itemID, name = spName, slot = slot }
                end
            end
        end
    end
    return nil
end

-- ============================================================
-- #49 & #50 Enhanced Post-Combat Rotation Coach + Last 10 Fights History
-- ============================================================
local coach = {
    startTime = 0,
    procsSeen = 0,
    procsUsed = 0,
    clippedAM = 0,
    ccOvercap = 0,
    kicksDone = 0,
    oomTime   = 0,
    lastTick  = 0,
    hadProc   = false,
    hadCC     = false,
}

function Rotation:OnCombatStart()
    coach.startTime = GetTime()
    coach.lastTick = coach.startTime
    coach.procsSeen = 0
    coach.procsUsed = 0
    coach.clippedAM = 0
    coach.ccOvercap = 0
    coach.kicksDone = 0
    coach.oomTime = 0
    coach.hadProc = false
    coach.hadCC = false
end

function Rotation:RecordClippedChannel()
    if coach.startTime > 0 then coach.clippedAM = coach.clippedAM + 1 end
end

function Rotation:RecordSuccessfulKick()
    if coach.startTime > 0 then coach.kicksDone = coach.kicksDone + 1 end
end

function Rotation:RecordProcCast(spellLow)
    if coach.startTime <= 0 then return end
    if coach.hadProc and (
        string.find(spellLow, "arcane missiles", 1, true)
        or string.find(spellLow, "pyroblast", 1, true)
        or string.find(spellLow, "ice lance", 1, true)
    ) then
        coach.procsUsed = coach.procsUsed + 1
        coach.hadProc = false
    end
end

function Rotation:OnCombatEnd()
    if coach.startTime <= 0 then return end
    local dur = GetTime() - coach.startTime
    coach.startTime = 0
    if not VRKMageDB or VRKMageDB.rotCoach == false or dur < 15 then return end

    local oomPct = math.floor((coach.oomTime / math.max(1, dur)) * 100)
    local summary = string.format(
        "Fight %.0fs | Procs %d/%d | %s | Kicks %d | OOM %ds (%d%%)",
        dur,
        math.min(coach.procsUsed, coach.procsSeen), coach.procsSeen,
        coach.clippedAM > 0 and ("Clips " .. coach.clippedAM) or "0 clips",
        coach.kicksDone,
        math.floor(coach.oomTime),
        oomPct
    )
    VRKMageDB.coachHistory = VRKMageDB.coachHistory or {}
    table.insert(VRKMageDB.coachHistory, 1, { text = summary, spec = NS.GetActiveSpec() })
    if #VRKMageDB.coachHistory > 10 then table.remove(VRKMageDB.coachHistory, 11) end
    NS.Print("|cffc084ffCoach:|r " .. summary)
end

function Rotation:PrintCoachHistory(shareToChat)
    local hist = VRKMageDB and VRKMageDB.coachHistory
    if not hist or #hist == 0 then
        NS.Print("No combat Coach summaries recorded yet (fight > 15s).")
        return
    end
    if shareToChat then
        local msg = "[VRK Coach] " .. hist[1].text
        if IsInRaid and IsInRaid() then pcall(SendChatMessage, msg, "RAID")
        elseif IsInGroup and IsInGroup() then pcall(SendChatMessage, msg, "PARTY")
        else NS.Print(msg) end
        return
    end
    NS.Print("|cffc084ff=== VRK Mage Last 10 Coach Summaries ===|r")
    for i = 1, #hist do
        NS.Print(string.format("  %d. [%s] %s", i, hist[i].spec or "?", hist[i].text or ""))
    end
end

local TRACKED_SPELLS = {
    "Arcane Blast", "Arcane Missiles", "Arcane Wrath", "Arcane Barrage",
    "Arcane Power", "Presence of Mind", "Arcane Explosion",
    "Fireball", "Frostfire Bolt", "Pyroblast", "Fire Blast", "Scorch",
    "Combustion", "Blast Wave", "Flamestrike",
    "Frostbolt", "Ice Lance", "Cone of Cold", "Ice Barrier",
    "Icy Veins", "Cold Snap", "Blizzard", "Frost Nova",
    "Evocation", "Shoot", "Blink", "Arcane Intellect",
}

function Rotation:RefreshKnownSpells()
    wipe(self.known)
    for i = 1, #TRACKED_SPELLS do
        local name = TRACKED_SPELLS[i]
        self.known[name] = NS.IsSpellKnownByName(name) and true or false
    end
end

local function GetSpellIcon(spellName, itemID)
    if itemID then
        return NS.GetItemIconSafe(itemID) or FALLBACK_ICONS["Mana Gem"]
    end
    local _, icon = NS.GetSpellInfoSafe(spellName)
    return icon or FALLBACK_ICONS[spellName] or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function HasWandEquipped()
    if not GetInventoryItemID then return false end
    local ok, itemID = pcall(GetInventoryItemID, "player", 18)
    itemID = ok and NS.Readable(itemID) or nil
    return type(itemID) == "number" and itemID > 0
end

local function GetReadyManaGem(now)
    for i = 1, #NS.MANA_GEMS do
        local g = NS.MANA_GEMS[i]
        if NS.GetItemCountSafe(g.id) > 0 then
            local s, d = NS.GetItemCooldownSafe(g.id)
            if d <= 1.5 or (s + d - now) <= 0.1 then
                return g
            end
            return nil
        end
    end
    return nil
end

local function IsTargetEliteOrBoss()
    if not UnitExists("target") then return false end
    local okC, cls = pcall(UnitClassification, "target")
    cls = okC and NS.Readable(cls) or nil
    if cls == "worldboss" or cls == "rareelite" or cls == "elite" then return true end
    local okL, lvl = pcall(UnitLevel, "target")
    lvl = okL and NS.Readable(lvl) or 0
    return type(lvl) == "number" and lvl < 0
end

local function GetTargetHealthPct()
    if not UnitExists("target") then return 100 end
    local ok1, hp = pcall(UnitHealth, "target")
    local ok2, hpMax = pcall(UnitHealthMax, "target")
    hp = ok1 and NS.Readable(hp) or nil
    hpMax = ok2 and NS.Readable(hpMax) or nil
    if type(hp) == "number" and type(hpMax) == "number" and hpMax > 0 then
        return (hp / hpMax) * 100
    end
    return 100
end

local function IsTargetCloseRange()
    return NS.CheckCloseRangeSafe and NS.CheckCloseRangeSafe("target") or false
end

local function IsPlayerChannelingSpell(substr)
    if not UnitChannelInfo then return false end
    local ok, name = pcall(UnitChannelInfo, "player")
    name = ok and NS.Readable(name) or nil
    return type(name) == "string" and string.find(string.lower(name), substr, 1, true) ~= nil
end

-- #34 Smart enemy counter: excludes CC'd targets & out-of-range units!
local function CountNearbyCombatEnemies()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return 0 end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return 0 end
    local cnt = 0
    for i = 1, #plates do
        local p = plates[i]
        local u = p and p.UnitFrame and p.UnitFrame.unit
        if type(u) == "string" and UnitExists(u) and UnitCanAttack("player", u) and not UnitIsDead(u) then
            local inC = UnitAffectingCombat and NS.Readable(UnitAffectingCombat(u))
            if inC == true and not NS.UnitHasCCDebuff(u) then
                if NS.IsSpellInRangeSafe("Counterspell", u) or NS.IsSpellInRangeSafe("Fire Blast", u) then
                    cnt = cnt + 1
                end
            end
        end
    end
    return cnt
end

-- ============================================================
-- UI Frame Setup (NOW + NEXT + optional 3rd THEN slot!) (#51)
-- ============================================================
function Rotation:Init()
    if self.frame then return end

    local f = CreateFrame("Frame", "VRKMageRotationFrame", UIParent, "BackdropTemplate")
    f:SetSize(142, 82)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -28)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropColor(0.05, 0.04, 0.10, 0.84)
    f:SetBackdropBorderColor(0.55, 0.35, 0.90, 0.85)
    f:SetScript("OnDragStart", function(sf)
        if not (VRKMageDB and VRKMageDB.rotLocked == true) then
            sf:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "rotPos") end
    end)
    f:SetScript("OnMouseUp", function(_, btn)
        if btn == "RightButton" and VRKMageDB and VRKMageDB.rotUnlocked then
            Rotation:SetUnlocked(false)
        end
    end)
    f:SetScript("OnEnter", function(sf)
        if not (VRKMageDB and VRKMageDB.rotLocked == true) then
            GameTooltip:SetOwner(sf, "ANCHOR_TOP")
            GameTooltip:SetText("Rotation HUD", 0.41, 0.80, 0.94)
            GameTooltip:AddLine("Left-Drag anywhere (incl. AoE/ST) to move", 1, 1, 1)
            GameTooltip:AddLine("Click X to hide (Options -> Rotation or /vrkmage rot)", 0.70, 0.70, 0.80)
            GameTooltip:Show()
        end
        if sf._closeBtn then sf._closeBtn:SetAlpha(1.0) end
    end)
    f:SetScript("OnLeave", function(sf)
        GameTooltip:Hide()
        if sf._closeBtn and not (VRKMageDB and (VRKMageDB.rotUnlocked or not VRKMageDB.locked)) then
            sf._closeBtn:SetAlpha(0.55)
        end
    end)

    local closeBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    closeBtn:SetSize(16, 16)
    closeBtn:SetPoint("TOPLEFT", f, "TOPRIGHT", 2, 0)
    closeBtn:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    closeBtn:SetBackdropColor(0.28, 0.08, 0.10, 0.95)
    closeBtn:SetBackdropBorderColor(0.95, 0.35, 0.35, 0.95)
    local closeLbl = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    closeLbl:SetPoint("CENTER", 0, 0)
    closeLbl:SetText("X")
    closeLbl:SetTextColor(1, 0.85, 0.85)
    closeBtn:SetScript("OnClick", function()
        if VRKMageDB then
            VRKMageDB.showRotation = false
            VRKMageDB.rotUnlocked = false
        end
        Rotation:ApplySettings()
        if NS.Options and NS.Options.Refresh then NS.Options:Refresh() end
        if NS.Core then NS.Core:ScanAuras() end
        NS.Print("Rotation helper: |cffff6644OFF|r (type |cff69ccf0/vrkmage rot|r to show again)")
    end)
    closeBtn:SetScript("OnEnter", function(sb)
        GameTooltip:SetOwner(sb, "ANCHOR_RIGHT")
        GameTooltip:SetText("Hide Rotation Helper", 1, 0.5, 0.5)
        GameTooltip:AddLine("Toggle back on in Options -> Rotation or /vrkmage rot", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    closeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    closeBtn:Hide()
    f._closeBtn = closeBtn
    self.closeBtn = closeBtn

    local phaseText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    phaseText:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -4)
    phaseText:SetText("ARCANE")
    self.phaseText = phaseText

    local aoeBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    aoeBtn:SetSize(34, 14)
    aoeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -3)
    aoeBtn:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 6,
        insets   = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    local aoeText = aoeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    aoeText:SetPoint("CENTER", aoeBtn, "CENTER", 0, 0)
    aoeBtn.label = aoeText
    aoeBtn:RegisterForDrag("LeftButton")
    aoeBtn:SetScript("OnMouseDown", function(selfBtn)
        selfBtn.wasDragged = false
    end)
    aoeBtn:SetScript("OnDragStart", function(selfBtn)
        if not (VRKMageDB and VRKMageDB.rotLocked == true) then
            selfBtn.wasDragged = true
            f:StartMoving()
        end
    end)
    aoeBtn:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(f, "rotPos") end
    end)
    aoeBtn:SetScript("OnClick", function(selfBtn)
        if selfBtn.wasDragged then selfBtn.wasDragged = false; return end
        if not VRKMageDB then return end
        VRKMageDB.rotAoE = not VRKMageDB.rotAoE
        Rotation:UpdateAoEButton()
        if NS.Core then NS.Core:ScanAuras() end
    end)
    aoeBtn:SetScript("OnEnter", function(selfBtn)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        GameTooltip:SetText("Click: toggle ST / AoE | Drag: move", 1, 1, 1)
        GameTooltip:Show()
    end)
    aoeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.aoeBtn = aoeBtn

    local nowSlot = CreateFrame("Frame", nil, f)
    nowSlot:SetSize(46, 46)
    nowSlot:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -19)

    local nowGlow = nowSlot:CreateTexture(nil, "BACKGROUND")
    nowGlow:SetSize(64, 64)
    nowGlow:SetPoint("CENTER", nowSlot, "CENTER", 0, 0)
    nowGlow:SetTexture("Interface\\GLUES\\MODELS\\UI_Draenei\\GenericGlow64")
    nowGlow:SetBlendMode("ADD")
    nowGlow:SetAlpha(0.55)
    self.nowGlow = nowGlow

    local nowIcon = nowSlot:CreateTexture(nil, "ARTWORK")
    nowIcon:SetAllPoints(nowSlot)
    nowIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    self.nowIcon = nowIcon

    local nowBorder = nowSlot:CreateTexture(nil, "OVERLAY")
    nowBorder:SetSize(56, 56)
    nowBorder:SetPoint("CENTER", nowSlot, "CENTER", 0, 0)
    nowBorder:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    nowBorder:SetBlendMode("ADD")
    self.nowBorder = nowBorder

    local nowRange = nowSlot:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nowRange:SetPoint("CENTER", nowSlot, "CENTER", 0, 0)
    nowRange:SetTextColor(1.0, 0.25, 0.20)
    nowRange:SetShadowOffset(1, -1)
    nowRange:SetShadowColor(0, 0, 0, 1)
    self.nowRange = nowRange

    local nowKey = nowSlot:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    nowKey:SetPoint("TOPRIGHT", nowSlot, "TOPRIGHT", -2, -2)
    nowKey:SetTextColor(1, 1, 1)
    nowKey:SetShadowOffset(1, -1)
    nowKey:SetShadowColor(0, 0, 0, 1)
    self.nowKey = nowKey

    local nowTag = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nowTag:SetPoint("TOP", nowSlot, "BOTTOM", 0, -2)
    nowTag:SetShadowOffset(1, -1)
    nowTag:SetShadowColor(0, 0, 0, 1)
    self.nowTag = nowTag

    local arrow = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrow:SetPoint("LEFT", nowSlot, "RIGHT", 6, 0)
    arrow:SetText("|cff8888aa>|r")
    self.arrow = arrow

    local nextSlot = CreateFrame("Frame", nil, f)
    nextSlot:SetSize(32, 32)
    nextSlot:SetPoint("LEFT", arrow, "RIGHT", 6, 0)

    local nextIcon = nextSlot:CreateTexture(nil, "ARTWORK")
    nextIcon:SetAllPoints(nextSlot)
    nextIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    nextIcon:SetAlpha(0.85)
    self.nextIcon = nextIcon

    local nextBorder = nextSlot:CreateTexture(nil, "OVERLAY")
    nextBorder:SetSize(40, 40)
    nextBorder:SetPoint("CENTER", nextSlot, "CENTER", 0, 0)
    nextBorder:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    nextBorder:SetBlendMode("ADD")
    nextBorder:SetAlpha(0.55)
    self.nextBorder = nextBorder

    local nextKey = nextSlot:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    nextKey:SetPoint("TOPRIGHT", nextSlot, "TOPRIGHT", -1, -1)
    nextKey:SetTextColor(0.90, 0.90, 0.95)
    nextKey:SetShadowOffset(1, -1)
    nextKey:SetShadowColor(0, 0, 0, 1)
    self.nextKey = nextKey

    local nextLabel = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    nextLabel:SetPoint("TOP", nextSlot, "BOTTOM", 0, -4)
    nextLabel:SetText("NEXT")
    self.nextLabel = nextLabel

    -- #51 Optional 3rd THEN slot
    local arrow2 = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrow2:SetPoint("LEFT", nextSlot, "RIGHT", 5, 0)
    arrow2:SetText("|cff666688>|r")
    arrow2:Hide()
    self.arrow2 = arrow2

    local thenSlot = CreateFrame("Frame", nil, f)
    thenSlot:SetSize(24, 24)
    thenSlot:SetPoint("LEFT", arrow2, "RIGHT", 5, 0)
    local thenIcon = thenSlot:CreateTexture(nil, "ARTWORK")
    thenIcon:SetAllPoints(thenSlot)
    thenIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    thenIcon:SetAlpha(0.70)
    thenSlot:Hide()
    self.thenSlot = thenSlot
    self.thenIcon = thenIcon

    f:Hide()
    self.frame = f
    self:RefreshKnownSpells()
    self:ApplySettings()
end

function Rotation:UpdateAoEButton(suggestAoE)
    if not self.aoeBtn then return end
    local isAoE = VRKMageDB and VRKMageDB.rotAoE == true
    if isAoE then
        self.aoeBtn.label:SetText("|cffffcc33AoE|r")
        self.aoeBtn:SetBackdropColor(0.28, 0.14, 0.04, 0.95)
        self.aoeBtn:SetBackdropBorderColor(1.0, 0.72, 0.20, 0.95)
    elseif suggestAoE then
        self.aoeBtn.label:SetText("|cffffaa22AoE?|r")
        self.aoeBtn:SetBackdropColor(0.32, 0.16, 0.04, 0.96)
        self.aoeBtn:SetBackdropBorderColor(1.0, 0.65, 0.15, 1.00)
    else
        self.aoeBtn.label:SetText("|cff99bbddST|r")
        self.aoeBtn:SetBackdropColor(0.08, 0.10, 0.18, 0.90)
        self.aoeBtn:SetBackdropBorderColor(0.40, 0.55, 0.80, 0.80)
    end
end

function Rotation:SetUnlocked(unlocked)
    if not VRKMageDB then return end
    if unlocked then
        VRKMageDB.showRotation = true
        VRKMageDB.rotLocked = false
        VRKMageDB.rotUnlocked = true
        NS.Print("Rotation frame |cff33ff99UNLOCKED|r — drag anywhere (incl. AoE/ST) to move, Right-Click to lock (or |cff69ccf0/vrkmage rot lock|r).")
    else
        VRKMageDB.rotUnlocked = false
        VRKMageDB.rotLocked = true
        NS.Print("Rotation frame |cffff6644LOCKED|r.")
    end
    self:ApplySettings()
    if NS.Options and NS.Options.Refresh then NS.Options:Refresh() end
    if NS.Core then NS.Core:ScanAuras() end
end

function Rotation:ToggleEnabled(forceState)
    if not VRKMageDB then return end
    if forceState ~= nil then
        VRKMageDB.showRotation = forceState and true or false
    else
        VRKMageDB.showRotation = (VRKMageDB.showRotation == false)
    end
    if not VRKMageDB.showRotation then VRKMageDB.rotUnlocked = false end
    self:ApplySettings()
    if NS.Options and NS.Options.Refresh then NS.Options:Refresh() end
    if NS.Core then NS.Core:ScanAuras() end
    NS.Print("Rotation helper: " .. (VRKMageDB.showRotation and "|cff33ff99ON|r" or "|cffff6644OFF|r"))
end

function Rotation:ResetPos()
    if not VRKMageDB then return end
    VRKMageDB.rotPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -28 }
    self:ApplySettings()
    NS.Print("Rotation position reset to center.")
end

function Rotation:ApplySettings()
    if not self.frame or not VRKMageDB then return end
    local cfg = VRKMageDB
    local preview = (not cfg.locked) or (cfg.rotUnlocked == true)
    local draggable = not (cfg.rotLocked == true)
    self.frame:SetScale(cfg.scale or 1.0)
    self.frame:SetSize(cfg.rotShowThird and 180 or 142, 82)
    self.frame:EnableMouse(draggable)
    if self.closeBtn then
        self.closeBtn:SetShown(draggable)
        self.closeBtn:SetAlpha(preview and 1.0 or 0.55)
    end
    if preview then
        self.frame:SetBackdropBorderColor(0.30, 0.90, 1.00, 0.98)
    else
        self.frame:SetBackdropBorderColor(0.55, 0.35, 0.90, 0.85)
    end
    if cfg.rotPos and cfg.rotPos.point then
        self.frame:ClearAllPoints()
        self.frame:SetPoint(cfg.rotPos.point, UIParent, cfg.rotPos.relPoint or cfg.rotPos.point, cfg.rotPos.x or 0, cfg.rotPos.y or -28)
    end
    if cfg.showRotation == false then
        self.frame:Hide()
    end
    self:UpdateAoEButton()
end

-- Shared Mana & Recovery helpers
local function CanAfford(s, spellName, isFree)
    if isFree then return true end
    if s.isLiveStep and s.noMana and s.noMana[spellName] then return false end
    local cost = s.costs[spellName] or 0
    return not (cost > 0 and s.curMana < cost)
end

local function SpendMana(st, spellName, isFree)
    if isFree then return end
    local cost = st.costs[spellName] or 0
    if cost > 0 then
        st.curMana = math.max(0, st.curMana - cost)
        st.manaPct = st.maxMana > 0 and (st.curMana / st.maxMana * 100) or 100
    end
end

local function CheckManaRecovery(s, canAffordMain, blockEvo)
    -- #37 Skip Evo/Gem suggestion if Innervate or Mana Tide is actively restoring mana!
    if s.hasExternalManaRegen then return nil end

    if s.inCombat and s.manaGem and (
        s.manaPct <= s.lowManaPct
        or not canAffordMain
        or (s.isEliteOrBoss and (s.maxMana - s.curMana) >= (s.manaGem.restore + 150))
    ) then
        return {
            spell = s.manaGem.name, itemID = s.manaGem.id, tag = "GEM!", cat = "mana", pulse = true, noRangeCheck = true,
            apply = function(st)
                st.curMana = math.min(st.maxMana, st.curMana + st.manaGem.restore)
                st.manaPct = st.maxMana > 0 and (st.curMana / st.maxMana * 100) or 100
                st.manaGem = nil
            end,
        }
    end

    -- #40 Safe Evocation guard: don't suggest Evo if target is casting interruptible spell!
    if s.inCombat and s.k["Evocation"] and s.ready["Evocation"] and not blockEvo and s.targetHpPct > 15 and not s.targetIsCasting and (
        s.manaPct <= math.max(22, s.lowManaPct) or not canAffordMain
    ) then
        return {
            spell = "Evocation", tag = "EVO!", cat = "mana", pulse = true, noRangeCheck = true,
            apply = function(st)
                st.ready["Evocation"] = false
                st.manaPct = 85
                st.curMana = st.maxMana * 0.85
                st.abStacks = 0
            end,
        }
    end
    return nil
end

local function PickOOMFallback(s)
    if s.hasWand then
        return { spell = "Shoot", tag = "OOM", cat = "wand", apply = function() end }
    end
    return { spell = "Evocation", tag = "OOM!", cat = "mana", noRangeCheck = true, apply = function() end }
end

-- #41 Execute instant finish (<10% HP even on elites if cheap/ready!)
local function PickExecuteInstant(s)
    if not s.inCombat or s.targetHpPct <= 0 or s.targetHpPct > 10 then return nil end
    if s.k["Fire Blast"] and s.ready["Fire Blast"] and s.fbInRange and CanAfford(s, "Fire Blast", s.hasCC) then
        return { spell = "Fire Blast", tag = "EXEC!", cat = "cd", apply = function(st) st.ready["Fire Blast"] = false; SpendMana(st, "Fire Blast", st.hasCC); st.hasCC = false end }
    elseif s.k["Ice Lance"] and CanAfford(s, "Ice Lance", s.hasCC) then
        return { spell = "Ice Lance", tag = "EXEC!", cat = "frost", apply = function(st) SpendMana(st, "Ice Lance", st.hasCC); st.hasCC = false end }
    elseif s.k["Arcane Barrage"] and s.ready["Arcane Barrage"] and CanAfford(s, "Arcane Barrage", s.hasCC) then
        return { spell = "Arcane Barrage", tag = "EXEC!", cat = "weave", apply = function(st) st.ready["Arcane Barrage"] = false; SpendMana(st, "Arcane Barrage", st.hasCC); st.hasCC = false end }
    end
    return nil
end

-- Spec Rotation Engines
local function PickArcane(s)
    if s.isAoE then
        if s.hasMB and s.k["Arcane Missiles"] then
            return { spell = "Arcane Missiles", tag = "PROC!", cat = "proc", pulse = true, apply = function(st) st.hasMB = false end }
        end
        local canMain = (s.k["Arcane Explosion"] and CanAfford(s, "Arcane Explosion", s.hasCC))
                     or (s.k["Blizzard"] and CanAfford(s, "Blizzard", s.hasCC))
        local rec = CheckManaRecovery(s, canMain, s.hasAP)
        if rec then return rec end
        if s.k["Arcane Explosion"] and s.targetClose and CanAfford(s, "Arcane Explosion", s.hasCC) then
            return { spell = "Arcane Explosion", tag = s.hasCC and "FREE!" or (s.downrankTips and s.manaPct < 25 and "R1 AE" or "AoE"), cat = s.hasCC and "free" or "build", noRangeCheck = true, apply = function(st) SpendMana(st, "Arcane Explosion", st.hasCC); st.hasCC = false end }
        end
        if s.k["Blizzard"] and CanAfford(s, "Blizzard", s.hasCC) then
            return { spell = "Blizzard", tag = s.hasCC and "FREE!" or (s.downrankTips and s.manaPct < 30 and "R1 BLIZ" or "AoE"), cat = s.hasCC and "free" or "weave", noRangeCheck = true, apply = function(st) SpendMana(st, "Blizzard", st.hasCC); st.hasCC = false end }
        end
        if s.k["Arcane Explosion"] and CanAfford(s, "Arcane Explosion", s.hasCC) then
            return { spell = "Arcane Explosion", tag = "CLOSE!", cat = "build", noRangeCheck = true, apply = function(st) SpendMana(st, "Arcane Explosion", st.hasCC); st.hasCC = false end }
        end
        return PickOOMFallback(s)
    end

    if s.hasMB and s.k["Arcane Missiles"] then
        return { spell = "Arcane Missiles", tag = "PROC!", cat = "proc", pulse = true, apply = function(st) st.hasMB = false end }
    end

    if s.hasPoM then
        if s.k["Arcane Wrath"] and s.ready["Arcane Wrath"] and CanAfford(s, "Arcane Wrath", s.hasCC) then
            return { spell = "Arcane Wrath", tag = "PoM!", cat = "burst", pulse = true, apply = function(st) st.hasPoM = false; st.ready["Arcane Wrath"] = false; SpendMana(st, "Arcane Wrath", st.hasCC); st.hasCC = false end }
        elseif s.k["Arcane Blast"] and CanAfford(s, "Arcane Blast", s.hasCC) then
            return { spell = "Arcane Blast", tag = "PoM!", cat = "burst", pulse = true, apply = function(st) st.hasPoM = false; st.abStacks = math.min(4, st.abStacks + 1); SpendMana(st, "Arcane Blast", st.hasCC); st.hasCC = false end }
        elseif s.k["Fireball"] and CanAfford(s, "Fireball", s.hasCC) then
            return { spell = "Fireball", tag = "PoM!", cat = "burst", pulse = true, apply = function(st) st.hasPoM = false; SpendMana(st, "Fireball", st.hasCC); st.hasCC = false end }
        end
    end

    local exec = PickExecuteInstant(s)
    if exec then return exec end

    local canMain = (s.k["Arcane Blast"] and CanAfford(s, "Arcane Blast", s.hasCC))
                 or (not s.k["Arcane Blast"] and s.k["Arcane Missiles"] and CanAfford(s, "Arcane Missiles", s.hasCC))
    local rec = CheckManaRecovery(s, canMain, s.hasAP)
    if rec then return rec end

    -- #52 Smarter moving fallback
    if s.isMoving and s.isLiveStep then
        if s.hasPoM and s.k["Arcane Blast"] and CanAfford(s, "Arcane Blast", s.hasCC) then
            return { spell = "Arcane Blast", tag = "MOVE!", cat = "burst", pulse = true, apply = function(st) st.hasPoM = false; SpendMana(st, "Arcane Blast", st.hasCC); st.hasCC = false end }
        elseif s.k["Arcane Barrage"] and s.ready["Arcane Barrage"] and CanAfford(s, "Arcane Barrage", s.hasCC) then
            return { spell = "Arcane Barrage", tag = "MOVE!", cat = "weave", apply = function(st) st.ready["Arcane Barrage"] = false; SpendMana(st, "Arcane Barrage", st.hasCC); st.hasCC = false end }
        elseif s.k["Fire Blast"] and s.ready["Fire Blast"] and s.fbInRange and CanAfford(s, "Fire Blast", s.hasCC) then
            return { spell = "Fire Blast", tag = "MOVE!", cat = "cd", apply = function(st) st.ready["Fire Blast"] = false; SpendMana(st, "Fire Blast", st.hasCC); st.hasCC = false end }
        elseif s.k["Arcane Explosion"] and s.targetClose and CanAfford(s, "Arcane Explosion", s.hasCC) then
            return { spell = "Arcane Explosion", tag = "MOVE!", cat = "build", noRangeCheck = true, apply = function(st) SpendMana(st, "Arcane Explosion", st.hasCC); st.hasCC = false end }
        elseif s.k["Ice Barrier"] and s.ready["Ice Barrier"] and not s.hasIceBarrier and CanAfford(s, "Ice Barrier", s.hasCC) then
            return { spell = "Ice Barrier", tag = "MOVE!", cat = "frost", noRangeCheck = true, apply = function(st) st.ready["Ice Barrier"] = false; st.hasIceBarrier = true end }
        end
    end

    -- #42 Sync trinket with Arcane Power (hold trinket if AP is <= 15s from ready!)
    if s.isEliteOrBoss and s.inCombat and s.manaPct >= 40 and s.targetHpPct > 20 and s.ttk > 8 and canMain then
        if s.k["Arcane Power"] and s.ready["Arcane Power"] and not s.hasAP then
            return { spell = "Arcane Power", tag = "BURST", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.ready["Arcane Power"] = false; st.hasAP = true end }
        end
        local holdTrinketForAP = s.k["Arcane Power"] and not s.hasAP and not s.ready["Arcane Power"] and s.apCDRem > 0 and s.apCDRem <= 15
        if s.readyTrinket and not holdTrinketForAP and (s.hasAP or not s.k["Arcane Power"]) then
            local tr = s.readyTrinket
            return { spell = tr.name, itemID = tr.id, tag = "TRINKET", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.readyTrinket = nil end }
        end
        if s.k["Presence of Mind"] and s.ready["Presence of Mind"] and not s.hasPoM and (s.hasAP or not s.k["Arcane Power"]) then
            return { spell = "Presence of Mind", tag = "BURST", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.ready["Presence of Mind"] = false; st.hasPoM = true end }
        end
    end

    if s.hasCC then
        if s.k["Arcane Wrath"] and s.ready["Arcane Wrath"] then
            return { spell = "Arcane Wrath", tag = "FREE!", cat = "free", pulse = true, apply = function(st) st.hasCC = false; st.ready["Arcane Wrath"] = false end }
        elseif s.k["Arcane Blast"] then
            return { spell = "Arcane Blast", tag = "FREE!", cat = "free", pulse = true, apply = function(st) st.hasCC = false; st.abStacks = math.min(4, st.abStacks + 1) end }
        elseif s.k["Arcane Missiles"] then
            return { spell = "Arcane Missiles", tag = "FREE!", cat = "free", pulse = true, apply = function(st) st.hasCC = false end }
        end
    end

    if s.k["Arcane Wrath"] and s.ready["Arcane Wrath"] and CanAfford(s, "Arcane Wrath", false) then
        return { spell = "Arcane Wrath", tag = "CD!", cat = "cd", apply = function(st) st.ready["Arcane Wrath"] = false; SpendMana(st, "Arcane Wrath", false) end }
    end

    if s.inCombat and not s.isEliteOrBoss and s.targetHpPct > 0 and s.targetHpPct <= (s.inGroup and 12 or 18) and s.manaPct < 78 and s.hasWand then
        return { spell = "Shoot", tag = "WAND", cat = "wand", apply = function() end }
    end

    if s.k["Arcane Blast"] then
        local abAff = CanAfford(s, "Arcane Blast", false)
        local isBurn = s.hasAP or s.manaPct >= 65 or (s.manaPct >= 45 and (s.ready["Evocation"] or s.manaGem ~= nil)) or (s.ttk <= 16 and s.isEliteOrBoss)
        local maxStacks = isBurn and 4 or (s.manaPct < 20 and 1 or (s.manaPct < 35 and math.min(2, s.conserveMax) or s.conserveMax))

        if abAff and s.abStacks < maxStacks then
            local nxt = s.abStacks + 1
            return { spell = "Arcane Blast", tag = s.hasAP and ("AP x" .. nxt) or ("AB x" .. nxt), cat = s.hasAP and "burst" or "build", apply = function(st) st.abStacks = math.min(4, st.abStacks + 1); SpendMana(st, "Arcane Blast", false) end }
        end
        if s.k["Arcane Barrage"] and s.ready["Arcane Barrage"] and CanAfford(s, "Arcane Barrage", false) then
            return { spell = "Arcane Barrage", tag = "DUMP", cat = "weave", apply = function(st) st.ready["Arcane Barrage"] = false; st.abStacks = 0; SpendMana(st, "Arcane Barrage", false) end }
        elseif s.k["Arcane Missiles"] and s.manaPct >= 20 and CanAfford(s, "Arcane Missiles", false) then
            return { spell = "Arcane Missiles", tag = "WEAVE", cat = "weave", apply = function(st) SpendMana(st, "Arcane Missiles", false) end }
        elseif s.k["Fire Blast"] and s.ready["Fire Blast"] and s.fbInRange and CanAfford(s, "Fire Blast", false) then
            return { spell = "Fire Blast", tag = "WEAVE", cat = "weave", apply = function(st) st.ready["Fire Blast"] = false; SpendMana(st, "Fire Blast", false) end }
        elseif s.k["Frostbolt"] and CanAfford(s, "Frostbolt", false) and (s.manaPct >= 15 or not s.hasWand) then
            return { spell = "Frostbolt", tag = (s.downrankTips and s.manaPct < 25) and "R1 FB" or "SAVE", cat = "weave", apply = function(st) SpendMana(st, "Frostbolt", false) end }
        elseif abAff and s.manaPct >= 18 then
            return { spell = "Arcane Blast", tag = "AB x" .. s.abStacks, cat = "build", apply = function(st) SpendMana(st, "Arcane Blast", false) end }
        elseif s.hasWand then
            return { spell = "Shoot", tag = abAff and "SAVE" or "OOM", cat = "wand", apply = function() end }
        end
        return PickOOMFallback(s)
    end

    if s.k["Arcane Missiles"] and s.manaPct >= 15 and CanAfford(s, "Arcane Missiles", false) then
        return { spell = "Arcane Missiles", tag = "CAST", cat = "build", apply = function(st) SpendMana(st, "Arcane Missiles", false) end }
    elseif s.k["Fire Blast"] and s.ready["Fire Blast"] and s.fbInRange and CanAfford(s, "Fire Blast", false) then
        return { spell = "Fire Blast", tag = "CD!", cat = "cd", apply = function(st) st.ready["Fire Blast"] = false; SpendMana(st, "Fire Blast", false) end }
    elseif s.k["Frostbolt"] and CanAfford(s, "Frostbolt", false) and (s.manaPct >= 12 or not s.hasWand) then
        return { spell = "Frostbolt", tag = "CAST", cat = "weave", apply = function(st) SpendMana(st, "Frostbolt", false) end }
    elseif s.k["Fireball"] and CanAfford(s, "Fireball", false) and (s.manaPct >= 12 or not s.hasWand) then
        return { spell = "Fireball", tag = "CAST", cat = "build", apply = function(st) SpendMana(st, "Fireball", false) end }
    end
    return PickOOMFallback(s)
end

local function PickFire(s)
    -- #43 School immunity fallback
    if NS.IsTargetImmuneToSchool("FIRE") then
        if s.k["Frostbolt"] and CanAfford(s, "Frostbolt", s.hasCC) then
            return { spell = "Frostbolt", tag = "IMMUNE!", cat = "frost", apply = function(st) SpendMana(st, "Frostbolt", st.hasCC); st.hasCC = false end }
        elseif s.k["Arcane Missiles"] and CanAfford(s, "Arcane Missiles", s.hasCC) then
            return { spell = "Arcane Missiles", tag = "IMMUNE!", cat = "proc", apply = function(st) SpendMana(st, "Arcane Missiles", st.hasCC); st.hasCC = false end }
        end
    end

    local mainNuke = s.k["Frostfire Bolt"] and "Frostfire Bolt" or "Fireball"
    local canMain = s.k[mainNuke] and CanAfford(s, mainNuke, s.hasCC)

    if s.k["Pyroblast"] and (s.hasHotStreak or s.heatingUp >= 3) and CanAfford(s, "Pyroblast", s.hasCC or s.hasHotStreak) then
        return { spell = "Pyroblast", tag = "PYRO!", cat = "fire", pulse = true, apply = function(st) st.hasHotStreak = false; st.heatingUp = 0; SpendMana(st, "Pyroblast", st.hasCC); st.hasCC = false end }
    end

    local exec = PickExecuteInstant(s)
    if exec then return exec end

    local rec = CheckManaRecovery(s, canMain, s.hasCombustion)
    if rec then return rec end

    if s.isAoE then
        if s.k["Blast Wave"] and s.ready["Blast Wave"] and s.targetClose and CanAfford(s, "Blast Wave", s.hasCC) then
            return { spell = "Blast Wave", tag = "AoE!", cat = "fire", pulse = true, noRangeCheck = true, apply = function(st) st.ready["Blast Wave"] = false; SpendMana(st, "Blast Wave", st.hasCC); st.hasCC = false end }
        end
        if s.k["Flamestrike"] and CanAfford(s, "Flamestrike", s.hasCC) then
            return { spell = "Flamestrike", tag = s.hasCC and "FREE!" or "AoE", cat = s.hasCC and "free" or "fire", noRangeCheck = true, apply = function(st) SpendMana(st, "Flamestrike", st.hasCC); st.hasCC = false end }
        end
        if s.k["Arcane Explosion"] and s.targetClose and CanAfford(s, "Arcane Explosion", s.hasCC) then
            return { spell = "Arcane Explosion", tag = "AoE", cat = "weave", noRangeCheck = true, apply = function(st) SpendMana(st, "Arcane Explosion", st.hasCC); st.hasCC = false end }
        end
        if s.k["Blizzard"] and CanAfford(s, "Blizzard", s.hasCC) then
            return { spell = "Blizzard", tag = "AoE", cat = "weave", noRangeCheck = true, apply = function(st) SpendMana(st, "Blizzard", st.hasCC); st.hasCC = false end }
        end
        return PickOOMFallback(s)
    end

    if s.isMoving and s.isLiveStep then
        if s.k["Fire Blast"] and s.ready["Fire Blast"] and s.fbInRange and CanAfford(s, "Fire Blast", s.hasCC) then
            return { spell = "Fire Blast", tag = "MOVE!", cat = "cd", apply = function(st) st.ready["Fire Blast"] = false; SpendMana(st, "Fire Blast", st.hasCC); st.hasCC = false end }
        elseif s.k["Blast Wave"] and s.ready["Blast Wave"] and s.targetClose and CanAfford(s, "Blast Wave", s.hasCC) then
            return { spell = "Blast Wave", tag = "MOVE!", cat = "fire", noRangeCheck = true, apply = function(st) st.ready["Blast Wave"] = false; SpendMana(st, "Blast Wave", st.hasCC); st.hasCC = false end }
        end
    end

    if s.isEliteOrBoss and s.inCombat and s.manaPct >= 30 and s.targetHpPct > 20 and s.ttk > 8 then
        if s.k["Combustion"] and s.ready["Combustion"] and not s.hasCombustion then
            return { spell = "Combustion", tag = "BURST", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.ready["Combustion"] = false; st.hasCombustion = true end }
        end
        local holdTr = s.k["Combustion"] and not s.hasCombustion and not s.ready["Combustion"] and s.combCDRem > 0 and s.combCDRem <= 15
        if s.readyTrinket and not holdTr then
            local tr = s.readyTrinket
            return { spell = tr.name, itemID = tr.id, tag = "TRINKET", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.readyTrinket = nil end }
        end
    end

    if s.inCombat and not s.isEliteOrBoss and s.targetHpPct > 0 and s.targetHpPct <= (s.inGroup and 12 or 18) and s.manaPct < 78 and s.hasWand then
        return { spell = "Shoot", tag = "WAND", cat = "wand", apply = function() end }
    end

    if s.hasCC and s.k[mainNuke] then
        return { spell = mainNuke, tag = "FREE!", cat = "free", pulse = true, apply = function(st) st.hasCC = false end }
    end

    -- #47 Scorch 5-stack weaving on Boss/Elite (TTK > 20s)
    if s.isEliteOrBoss and s.inCombat and s.k["Scorch"] and s.targetHpPct > 25 and s.ttk > 20 and CanAfford(s, "Scorch", false) then
        if s.scorchStacks < 5 or (s.scorchRem > 0 and s.scorchRem <= 4.5) then
            local tag = (s.scorchStacks >= 5) and "REFR!" or ("SC " .. (s.scorchStacks + 1) .. "/5")
            return { spell = "Scorch", tag = tag, cat = "fire", apply = function(st) st.scorchStacks = math.min(5, st.scorchStacks + 1); st.scorchRem = 30; SpendMana(st, "Scorch", false) end }
        end
    end

    if s.k["Fire Blast"] and s.ready["Fire Blast"] and s.fbInRange and CanAfford(s, "Fire Blast", false) then
        return { spell = "Fire Blast", tag = "CD!", cat = "cd", apply = function(st) st.ready["Fire Blast"] = false; SpendMana(st, "Fire Blast", false) end }
    end
    if s.k[mainNuke] and CanAfford(s, mainNuke, false) then
        return { spell = mainNuke, tag = s.hasCombustion and "COMB!" or "CAST", cat = s.hasCombustion and "burst" or "fire", apply = function(st) SpendMana(st, mainNuke, false) end }
    end
    if s.k["Scorch"] and CanAfford(s, "Scorch", false) and (s.manaPct >= 12 or not s.hasWand) then
        return { spell = "Scorch", tag = (s.downrankTips and s.manaPct < 22) and "R1 SC" or "SAVE", cat = "fire", apply = function(st) SpendMana(st, "Scorch", false) end }
    end
    return PickOOMFallback(s)
end

local function PickFrost(s)
    if NS.IsTargetImmuneToSchool("FROST") then
        if s.k["Fireball"] and CanAfford(s, "Fireball", s.hasCC) then
            return { spell = "Fireball", tag = "IMMUNE!", cat = "fire", apply = function(st) SpendMana(st, "Fireball", st.hasCC); st.hasCC = false end }
        elseif s.k["Arcane Missiles"] and CanAfford(s, "Arcane Missiles", s.hasCC) then
            return { spell = "Arcane Missiles", tag = "IMMUNE!", cat = "proc", apply = function(st) SpendMana(st, "Arcane Missiles", st.hasCC); st.hasCC = false end }
        end
    end

    local canMain = s.k["Frostbolt"] and CanAfford(s, "Frostbolt", s.hasCC)

    if s.inCombat and s.k["Ice Barrier"] and s.ready["Ice Barrier"] and not s.hasIceBarrier and CanAfford(s, "Ice Barrier", s.hasCC) then
        return { spell = "Ice Barrier", tag = "+DMG!", cat = "frost", pulse = true, noRangeCheck = true, apply = function(st) st.ready["Ice Barrier"] = false; st.hasIceBarrier = true; SpendMana(st, "Ice Barrier", st.hasCC); st.hasCC = false end }
    end

    if s.hasBrainFreeze then
        local bfSpell = s.k["Frostfire Bolt"] and "Frostfire Bolt" or "Fireball"
        if s.k[bfSpell] then
            return { spell = bfSpell, tag = "BRAIN!", cat = "free", pulse = true, apply = function(st) st.hasBrainFreeze = false end }
        end
    end

    local exec = PickExecuteInstant(s)
    if exec then return exec end

    local rec = CheckManaRecovery(s, canMain, s.hasIcyVeins)
    if rec then return rec end

    if s.isAoE then
        if s.k["Cone of Cold"] and s.ready["Cone of Cold"] and s.targetClose and CanAfford(s, "Cone of Cold", s.hasCC) then
            return { spell = "Cone of Cold", tag = s.wcStacks >= 5 and "MAX WC!" or "AoE!", cat = "frost", pulse = (s.wcStacks >= 5), noRangeCheck = true, apply = function(st) st.ready["Cone of Cold"] = false; st.wcStacks = 0; SpendMana(st, "Cone of Cold", st.hasCC); st.hasCC = false end }
        end
        if s.k["Blizzard"] and CanAfford(s, "Blizzard", s.hasCC) then
            return { spell = "Blizzard", tag = s.hasCC and "FREE!" or (s.downrankTips and s.manaPct < 30 and "R1 BLIZ" or "AoE"), cat = s.hasCC and "free" or "frost", noRangeCheck = true, apply = function(st) SpendMana(st, "Blizzard", st.hasCC); st.hasCC = false end }
        end
        if not s.inGroup and s.k["Frost Nova"] and s.ready["Frost Nova"] and s.targetClose and not s.targetFrozen and CanAfford(s, "Frost Nova", s.hasCC) then
            return { spell = "Frost Nova", tag = "ROOT!", cat = "frost", noRangeCheck = true, apply = function(st) st.ready["Frost Nova"] = false; st.targetFrozen = true; SpendMana(st, "Frost Nova", st.hasCC); st.hasCC = false end }
        end
        if s.k["Arcane Explosion"] and s.targetClose and CanAfford(s, "Arcane Explosion", s.hasCC) then
            return { spell = "Arcane Explosion", tag = "AoE", cat = "weave", noRangeCheck = true, apply = function(st) SpendMana(st, "Arcane Explosion", st.hasCC); st.hasCC = false end }
        end
        return PickOOMFallback(s)
    end

    if s.isMoving and s.isLiveStep then
        if s.k["Ice Lance"] and CanAfford(s, "Ice Lance", s.hasCC) then
            return { spell = "Ice Lance", tag = "MOVE!", cat = "frost", apply = function(st) SpendMana(st, "Ice Lance", st.hasCC); st.hasCC = false end }
        elseif s.k["Cone of Cold"] and s.ready["Cone of Cold"] and s.targetClose and CanAfford(s, "Cone of Cold", s.hasCC) then
            return { spell = "Cone of Cold", tag = "MOVE!", cat = "frost", noRangeCheck = true, apply = function(st) st.ready["Cone of Cold"] = false; SpendMana(st, "Cone of Cold", st.hasCC); st.hasCC = false end }
        elseif s.k["Fire Blast"] and s.ready["Fire Blast"] and s.fbInRange and CanAfford(s, "Fire Blast", s.hasCC) then
            return { spell = "Fire Blast", tag = "MOVE!", cat = "cd", apply = function(st) st.ready["Fire Blast"] = false; SpendMana(st, "Fire Blast", st.hasCC); st.hasCC = false end }
        end
    end

    -- #45 Solo kiting Frost Nova when mob is melee range!
    if not s.inGroup and s.inCombat and s.targetClose and not s.targetFrozen and s.k["Frost Nova"] and s.ready["Frost Nova"] and CanAfford(s, "Frost Nova", false) then
        return { spell = "Frost Nova", tag = "KITE!", cat = "frost", noRangeCheck = true, apply = function(st) st.ready["Frost Nova"] = false; st.targetFrozen = true end }
    end

    if s.isEliteOrBoss and s.inCombat and s.manaPct >= 35 and s.targetHpPct > 20 and s.ttk > 8 then
        if s.k["Icy Veins"] and s.ready["Icy Veins"] and not s.hasIcyVeins then
            return { spell = "Icy Veins", tag = "BURST", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.ready["Icy Veins"] = false; st.hasIcyVeins = true end }
        end
        local holdTr = s.k["Icy Veins"] and not s.hasIcyVeins and not s.ready["Icy Veins"] and s.ivCDRem > 0 and s.ivCDRem <= 15
        if s.readyTrinket and not holdTr then
            local tr = s.readyTrinket
            return { spell = tr.name, itemID = tr.id, tag = "TRINKET", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.readyTrinket = nil end }
        end
        if s.k["Cold Snap"] and s.ready["Cold Snap"] and s.k["Icy Veins"] and not s.ready["Icy Veins"] and not s.hasIcyVeins then
            return { spell = "Cold Snap", tag = "RESET", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.ready["Cold Snap"] = false; st.ready["Icy Veins"] = true; st.ready["Ice Barrier"] = true end }
        end
    end

    if s.k["Cone of Cold"] and s.ready["Cone of Cold"] and s.wcStacks >= 5 and s.targetClose and CanAfford(s, "Cone of Cold", s.hasCC) then
        return { spell = "Cone of Cold", tag = "MAX WC!", cat = "burst", pulse = true, noRangeCheck = true, apply = function(st) st.ready["Cone of Cold"] = false; st.wcStacks = 0; SpendMana(st, "Cone of Cold", st.hasCC); st.hasCC = false end }
    end

    if s.fofStacks == 1 and s.isLiveStep and s.k["Frostbolt"] and s.k["Ice Lance"] and CanAfford(s, "Frostbolt", s.hasCC) then
        return { spell = "Frostbolt", tag = "FB->LANCE!", cat = "frost", pulse = true, apply = function(st) st.forceShatterLance = true; SpendMana(st, "Frostbolt", st.hasCC); st.hasCC = false end }
    end
    if s.k["Ice Lance"] and (s.forceShatterLance or s.fofStacks == 1 or s.targetFrozen) and CanAfford(s, "Ice Lance", s.hasCC) then
        return { spell = "Ice Lance", tag = "SHATTER!", cat = "frost", pulse = true, apply = function(st) st.forceShatterLance = false; if st.fofStacks > 0 then st.fofStacks = st.fofStacks - 1 end; st.targetFrozen = false; SpendMana(st, "Ice Lance", st.hasCC); st.hasCC = false end }
    end
    if s.fofStacks >= 2 and s.k["Frostbolt"] and CanAfford(s, "Frostbolt", s.hasCC) then
        return { spell = "Frostbolt", tag = "FoF x2", cat = "frost", pulse = true, apply = function(st) st.fofStacks = st.fofStacks - 1; SpendMana(st, "Frostbolt", st.hasCC); st.hasCC = false end }
    end

    if s.inCombat and not s.isEliteOrBoss and s.targetHpPct > 0 and s.targetHpPct <= (s.inGroup and 12 or 18) and s.manaPct < 78 and s.hasWand then
        return { spell = "Shoot", tag = "WAND", cat = "wand", apply = function() end }
    end
    if s.hasCC and s.k["Frostbolt"] then
        return { spell = "Frostbolt", tag = "FREE!", cat = "free", pulse = true, apply = function(st) st.hasCC = false end }
    end
    if s.k["Frostbolt"] and CanAfford(s, "Frostbolt", false) then
        return { spell = "Frostbolt", tag = s.hasIcyVeins and "VEINS!" or ((s.downrankTips and s.manaPct < 22) and "R1 FB" or "CAST"), cat = s.hasIcyVeins and "burst" or "frost", apply = function(st) SpendMana(st, "Frostbolt", false) end }
    end
    if s.k["Ice Lance"] and CanAfford(s, "Ice Lance", false) and (s.manaPct >= 10 or not s.hasWand) then
        return { spell = "Ice Lance", tag = "SAVE", cat = "frost", apply = function(st) SpendMana(st, "Ice Lance", false) end }
    end
    return PickOOMFallback(s)
end

local function PickForSpec(s)
    if s.spec == "FIRE" then return PickFire(s)
    elseif s.spec == "FROST" then return PickFrost(s)
    else return PickArcane(s) end
end

local function LookupKeybind(act)
    if not act then return "" end
    if act.itemID and Rotation.keybinds["item:" .. tostring(act.itemID)] then
        return Rotation.keybinds["item:" .. tostring(act.itemID)]
    end
    return Rotation.keybinds[act.spell] or ""
end

local function ApplySlotVisuals(nowAct, nextAct, thenAct, phaseLabel, phaseCol)
    Rotation.currentNow = nowAct
    Rotation.currentNext = nextAct
    Rotation.currentThen = thenAct
    Rotation.phaseLabel = phaseLabel
    Rotation.phaseColor = phaseCol

    Rotation.phaseText:SetText(phaseLabel)
    Rotation.phaseText:SetTextColor(phaseCol[1], phaseCol[2], phaseCol[3])

    if nowAct then
        local c = COLORS[nowAct.cat] or COLORS.build
        Rotation.nowIcon:SetTexture(GetSpellIcon(nowAct.spell, nowAct.itemID))
        Rotation.nowBorder:SetVertexColor(c[1], c[2], c[3], 1.0)
        Rotation.nowGlow:SetVertexColor(c[1], c[2], c[3], nowAct.pulse and 0.85 or 0.35)
        Rotation.nowTag:SetText(nowAct.tag or "")
        Rotation.nowTag:SetTextColor(c[1], c[2], c[3])
        Rotation.nowKey:SetText(LookupKeybind(nowAct))
        Rotation.frame:SetBackdropBorderColor(c[1], c[2], c[3], 0.90)
    end

    if nextAct then
        local nc = COLORS[nextAct.cat] or COLORS.build
        Rotation.nextIcon:SetTexture(GetSpellIcon(nextAct.spell, nextAct.itemID))
        Rotation.nextBorder:SetVertexColor(nc[1], nc[2], nc[3], 0.70)
        Rotation.nextKey:SetText(LookupKeybind(nextAct))
        Rotation.nextIcon:Show(); Rotation.nextBorder:Show(); Rotation.nextKey:Show()
        Rotation.arrow:Show(); Rotation.nextLabel:Show()
    else
        Rotation.nextIcon:Hide(); Rotation.nextBorder:Hide(); Rotation.nextKey:Hide()
        Rotation.arrow:Hide(); Rotation.nextLabel:Hide()
    end

    if VRKMageDB and VRKMageDB.rotShowThird and thenAct then
        Rotation.thenIcon:SetTexture(GetSpellIcon(thenAct.spell, thenAct.itemID))
        Rotation.arrow2:Show(); Rotation.thenSlot:Show()
    else
        Rotation.arrow2:Hide(); Rotation.thenSlot:Hide()
    end
end

local CHECK_LIST = {
    "Arcane Blast", "Arcane Missiles", "Arcane Wrath", "Arcane Barrage", "Arcane Explosion",
    "Fireball", "Frostfire Bolt", "Pyroblast", "Fire Blast", "Scorch", "Blast Wave", "Flamestrike",
    "Frostbolt", "Ice Lance", "Cone of Cold", "Ice Barrier", "Blizzard", "Frost Nova",
    "Arcane Power", "Presence of Mind", "Combustion", "Icy Veins", "Cold Snap", "Evocation",
}

function Rotation:Evaluate(buffs, debuffs, targetDebuffs)
    if not self.frame then return end
    local cfg = VRKMageDB or {}
    if cfg.showRotation == false then self.frame:Hide(); return end

    local now = GetTime()
    local testActive = NS.Procs and NS.Procs.testEndTime and NS.Procs.testEndTime > now
    local unlocked = (not cfg.locked) or (cfg.rotUnlocked == true)
    local spec = NS.GetActiveSpec()
    local specMeta = NS.GetSpecMeta(spec)

    if testActive or unlocked then
        local pNow, pNext, pThen
        if spec == "FIRE" then
            pNow, pNext, pThen = { spell = "Pyroblast", tag = "PYRO!", cat = "fire", pulse = true, noRangeCheck = true }, { spell = "Fireball", tag = "CAST", cat = "fire" }, { spell = "Fire Blast", tag = "CD!", cat = "cd" }
        elseif spec == "FROST" then
            pNow, pNext, pThen = { spell = "Ice Lance", tag = "SHATTER!", cat = "frost", pulse = true, noRangeCheck = true }, { spell = "Frostbolt", tag = "CAST", cat = "frost" }, { spell = "Ice Barrier", tag = "+DMG", cat = "frost" }
        else
            pNow, pNext, pThen = { spell = "Arcane Missiles", tag = "PROC!", cat = "proc", pulse = true, noRangeCheck = true }, { spell = "Arcane Blast", tag = "AB x1", cat = "build" }, { spell = "Arcane Blast", tag = "AB x2", cat = "build" }
        end
        ApplySlotVisuals(pNow, pNext, pThen, unlocked and "DRAG ME" or (specMeta.name:upper() .. " 100%"), specMeta.color)
        self.nowRange:SetText(""); self.nowIcon:SetVertexColor(1, 1, 1); self.frame:Show()
        return
    end

    local inCombat = InCombatLockdown and InCombatLockdown()
    if cfg.combatOnlyRot and not inCombat then self.frame:Hide(); return end

    local hasTarget = UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
    if not hasTarget then self.frame:Hide(); return end

    -- #44 Hold DPS if target is CC'd!
    if cfg.rotHoldOnCC ~= false then
        local isCC, ccName = NS.UnitHasCCDebuff("target")
        if isCC then
            ApplySlotVisuals({ spell = "Arcane Intellect", tag = "HOLD CC!", cat = "hold", pulse = true, noRangeCheck = true }, nil, nil, "CC: " .. (ccName or "HOLD"), COLORS.hold)
            self.nowRange:SetText(""); self.frame:Show()
            return
        end
    end

    local k = self.known
    local costs, noMana, ready, cdRem = {}, {}, {}, {}
    for i = 1, #CHECK_LIST do
        local name = CHECK_LIST[i]
        if k[name] then
            local c = NS.GetSpellManaCost(name) or 0
            costs[name] = c
            local _, oom = NS.IsSpellUsableSafe(name)
            noMana[name] = oom
            if c > 0 then NS.ClampTrackedManaBySpell(name, c) end
            local r, rem = NS.IsSpellReady(name)
            ready[name] = r
            cdRem[name] = rem
        end
    end

    local curMana, maxMana, manaPct, isEstimatedMana = NS.GetPlayerManaSafe()
    if inCombat and coach.startTime > 0 then
        local dt = math.max(0, math.min(1.0, now - coach.lastTick))
        coach.lastTick = now
        if manaPct <= 5 then coach.oomTime = coach.oomTime + dt end
    end

    local abAura = (debuffs and debuffs["arcane blast"]) or (buffs and buffs["arcane blast"])
    local heatAura = buffs and buffs["heating up"]
    local fofAura = buffs and buffs["fingers of frost"]
    local wcAura = targetDebuffs and targetDebuffs["winter's chill"]
    local scAura = targetDebuffs and (targetDebuffs["fire vulnerability"] or targetDebuffs["improved scorch"])

    local targetFrozen = targetDebuffs and (targetDebuffs["frost nova"] or targetDebuffs["freeze"] or targetDebuffs["frostbite"] or targetDebuffs["frozen"]) or false
    local targetIsCasting = false
    if UnitCastingInfo then
        local okC, cName, _, _, _, _, _, _, notInt = pcall(UnitCastingInfo, "target")
        if okC then
            cName, notInt = NS.Readable(cName), NS.Readable(notInt)
            if type(cName) == "string" and cName ~= "" and notInt ~= true then
                targetIsCasting = true
            end
        end
    end
    if not targetIsCasting and UnitChannelInfo then
        local okCh, chName, _, _, _, _, _, notInt = pcall(UnitChannelInfo, "target")
        if okCh then
            chName, notInt = NS.Readable(chName), NS.Readable(notInt)
            if type(chName) == "string" and chName ~= "" and notInt ~= true then
                targetIsCasting = true
            end
        end
    end

    local targetHpPct = GetTargetHealthPct()
    local ttk = UpdateTargetTTK(targetHpPct)
    local speed = GetUnitSpeed and NS.Readable(GetUnitSpeed("player")) or 0
    local isMoving = type(speed) == "number" and speed > 0.1

    -- #34 & #35 Smart AoE auto-suggestion & optional Auto-AoE mode
    local enemyCnt = inCombat and CountNearbyCombatEnemies() or 0
    local aoeThresh = cfg.rotAoEThreshold or 3
    local isAoE = (cfg.rotAoE == true) or (cfg.rotAutoAoE == true and enemyCnt >= aoeThresh)

    -- #53 Reuse cached Missile Barrage state from Procs!
    local hasMBNow = NS.Procs and NS.Procs:IsMissileBarrageActive(buffs or {}) or false
    local hasHotNow = buffs and ((buffs["hot streak"] ~= nil) or (buffs["instant pyroblast"] ~= nil)) or false
    local heatStacksNow = heatAura and math.max(1, heatAura.stacks or 1) or 0
    local hasProcAny = hasMBNow or hasHotNow or (heatStacksNow >= 3) or (fofAura ~= nil)
    if inCombat and coach.startTime > 0 then
        if hasProcAny and not coach.hadProc then coach.procsSeen = coach.procsSeen + 1; coach.hadProc = true
        elseif not hasProcAny then coach.hadProc = false end
    end

    -- #37 Check external mana regen buffs
    local hasExternalRegen = buffs and (buffs["innervate"] ~= nil or buffs["mana tide"] ~= nil or buffs["mana tide totem"] ~= nil) or false

    local state = {
        spec = spec, isAoE = isAoE, inGroup = (IsInGroup and IsInGroup()) and true or false,
        isLiveStep = true, isMoving = isMoving, ttk = ttk,
        readyTrinket = GetReadyOnUseTrinket(now),
        k = k, costs = costs, noMana = noMana, ready = ready,
        apCDRem = cdRem["Arcane Power"] or 0,
        combCDRem = cdRem["Combustion"] or 0,
        ivCDRem = cdRem["Icy Veins"] or 0,
        inCombat = inCombat and true or false,
        curMana = curMana, maxMana = maxMana, manaPct = manaPct,
        lowManaPct = cfg.lowManaPct or 25,
        conserveMax = cfg.rotConserveStacks or 3,
        downrankTips = cfg.rotDownrankTips ~= false,
        targetHpPct = targetHpPct,
        targetIsCasting = targetIsCasting,
        isEliteOrBoss = IsTargetEliteOrBoss(),
        targetClose = IsTargetCloseRange(),
        fbInRange = k["Fire Blast"] and NS.IsSpellInRangeSafe("Fire Blast", "target") or false,
        hasWand = (k["Shoot"] and HasWandEquipped()) or false,
        manaGem = GetReadyManaGem(now),
        hasExternalManaRegen = hasExternalRegen,
        abStacks = abAura and math.max(1, abAura.stacks or 1) or 0,
        hasMB = hasMBNow,
        hasCC = buffs and (buffs["clearcasting"] ~= nil) or false,
        hasAP = buffs and (buffs["arcane power"] ~= nil) or false,
        hasPoM = buffs and (buffs["presence of mind"] ~= nil) or false,
        heatingUp = heatStacksNow,
        hasHotStreak = hasHotNow,
        hasCombustion = buffs and (buffs["combustion"] ~= nil) or false,
        scorchStacks = scAura and math.max(1, scAura.stacks or 1) or 0,
        scorchRem = (scAura and type(scAura.expire) == "number") and math.max(0, scAura.expire - now) or 0,
        fofStacks = fofAura and math.max(1, fofAura.stacks or 1) or 0,
        hasBrainFreeze = buffs and ((buffs["brain freeze"] ~= nil) or (buffs["fireball!"] ~= nil)) or false,
        hasIceBarrier = buffs and (buffs["ice barrier"] ~= nil) or false,
        hasIcyVeins = buffs and (buffs["icy veins"] ~= nil) or false,
        wcStacks = wcAura and math.max(1, wcAura.stacks or 1) or 0,
        targetFrozen = targetFrozen,
    }

    -- #39 Mana-to-OOM vs TTK header indicator
    local pctStr = (isEstimatedMana and "~" or "") .. math.floor(manaPct + 0.5) .. "%"
    local ttkStr = (inCombat and ttk < 120) and string.format(" %.0fs", ttk) or ""
    local phaseLabel, phaseCol
    if not state.inCombat and state.isEliteOrBoss then
        phaseLabel, phaseCol = "OPENER " .. pctStr, COLORS.burst
    elseif state.hasAP or state.hasPoM or state.hasCombustion or state.hasIcyVeins then
        phaseLabel, phaseCol = "BURST " .. pctStr .. ttkStr, COLORS.burst
    elseif manaPct <= 10 then
        phaseLabel, phaseCol = "OOM " .. pctStr .. ttkStr, COLORS.wand
    elseif manaPct <= state.lowManaPct then
        phaseLabel, phaseCol = "LOW " .. pctStr .. ttkStr, COLORS.mana
    elseif spec == "ARCANE" then
        if manaPct >= 65 or (manaPct >= 45 and (ready["Evocation"] or state.manaGem ~= nil)) then
            phaseLabel, phaseCol = "BURN " .. pctStr .. ttkStr, COLORS.build
        else
            phaseLabel, phaseCol = "CONS " .. pctStr .. ttkStr, COLORS.weave
        end
    else
        phaseLabel, phaseCol = specMeta.name:upper() .. " " .. pctStr .. ttkStr, specMeta.color
    end

    -- #25 Protect Blizzard channeling alongside Arcane Missiles and Evocation!
    local nowAct, nextAct, thenAct
    if IsPlayerChannelingSpell("arcane missiles") then
        nowAct = { spell = "Arcane Missiles", tag = "FINISH", cat = "chan", pulse = false }
        state.hasMB = false; state.isLiveStep = false
        nextAct = PickForSpec(state)
    elseif IsPlayerChannelingSpell("evocation") then
        nowAct = { spell = "Evocation", tag = "CHANNEL", cat = "mana", pulse = false, noRangeCheck = true }
        state.manaPct = 85; state.curMana = state.maxMana * 0.85; state.isLiveStep = false
        nextAct = PickForSpec(state)
    elseif IsPlayerChannelingSpell("blizzard") then
        nowAct = { spell = "Blizzard", tag = "CHANNEL", cat = "frost", pulse = false, noRangeCheck = true }
        state.isLiveStep = false
        nextAct = PickForSpec(state)
    else
        nowAct = PickForSpec(state)
        if nowAct then
            if nowAct.apply then nowAct.apply(state) end
            state.isLiveStep = false
            nextAct = PickForSpec(state)
            if cfg.rotShowThird and nextAct then
                if nextAct.apply then nextAct.apply(state) end
                thenAct = PickForSpec(state)
            end
        end
    end

    if not nowAct then self.frame:Hide(); return end

    self:UpdateAoEButton(inCombat and not state.isAoE and enemyCnt >= aoeThresh)
    ApplySlotVisuals(nowAct, nextAct, thenAct, phaseLabel, phaseCol)
    self.frame:Show()
end

function Rotation:OnUpdate(elapsed)
    if not self.frame or not self.frame:IsShown() then return end

    animTime = animTime + elapsed
    local act = self.currentNow
    if act and act.pulse then
        local wave = 0.5 + 0.5 * math.sin(animTime * 9.0)
        self.nowGlow:SetAlpha(0.35 + 0.60 * wave)
        local sz = 60 + 10 * wave
        self.nowGlow:SetSize(sz, sz)
    else
        self.nowGlow:SetAlpha(0.28)
        self.nowGlow:SetSize(60, 60)
    end

    if act and not act.noRangeCheck and not act.itemID and UnitExists("target") and UnitCanAttack("player", "target") then
        if not NS.IsSpellInRangeSafe(act.spell, "target") then
            self.nowRange:SetText("OOR")
            self.nowIcon:SetVertexColor(1.0, 0.35, 0.35)
        else
            self.nowRange:SetText("")
            self.nowIcon:SetVertexColor(1, 1, 1)
        end
    else
        self.nowRange:SetText("")
        self.nowIcon:SetVertexColor(1, 1, 1)
    end
end
