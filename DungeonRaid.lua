local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local DR = {}
NS.DungeonRaid = DR

local PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }
local RAID_SLOTS = 8 -- #105 Compact Raid Decurse bar displays up to 8 cursed/priority units!
local pullEndTime = 0
local pullDuration = 10
local playedPrecastSound = false
local lastThreatSound = 0
local manualHealers = {}
local waterRequests = {} -- #118 recent water request queue
local decurseTotal = 0

local function GetCurseInfo(unit)
    if not UnitExists(unit) or UnitIsDeadOrGhost(unit) then return false, nil, false end
    local cfg = VRKMageDB or {}
    local ignore = cfg.decurseIgnoreList or {}
    local prio = cfg.decursePriorityList or {}

    local function CheckAura(name, dispel)
        if dispel ~= "Curse" then return nil end
        local low = type(name) == "string" and string.lower(name) or ""
        if low ~= "" and ignore[low] then return nil end
        local isPrio = (low ~= "" and prio[low] == true)
            or string.find(low, "lucifron", 1, true)
            or string.find(low, "doom", 1, true)
            or string.find(low, "tongues", 1, true)
            or string.find(low, "living bomb", 1, true)
        return true, name or "Curse", isPrio
    end

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
            if not ok or not aura then break end
            local hit, nm, pr = CheckAura(NS.Readable(aura.name), NS.Readable(aura.dispelName))
            if hit then return true, nm, pr end
        end
    elseif UnitDebuff then
        for i = 1, 40 do
            local ok, name, _, _, dispel = pcall(UnitDebuff, unit, i)
            if not ok or not name then break end
            local hit, nm, pr = CheckAura(NS.Readable(name), NS.Readable(dispel))
            if hit then return true, nm, pr end
        end
    end
    return false, nil, false
end

-- #109 Improved Healer detection (LFG role + manual mark + Priest/Paladin/Shaman/Druid heuristic!)
local function IsHealerUnit(unit)
    if not UnitExists(unit) or UnitIsDeadOrGhost(unit) then return false end
    local nm = NS.Readable(UnitName(unit))
    if nm and manualHealers[nm] then return true end
    if UnitGroupRolesAssigned then
        local ok, role = pcall(UnitGroupRolesAssigned, unit)
        if ok and NS.Readable(role) == "HEALER" then return true end
    end
    local okC, _, cls = pcall(UnitClass, unit)
    cls = okC and NS.Readable(cls) or nil
    if cls == "PRIEST" or cls == "SHAMAN" or cls == "PALADIN" or cls == "DRUID" then
        local okP, pt = pcall(UnitPowerType, unit)
        if okP and NS.Readable(pt) == 0 then
            if cls == "PRIEST" then return true end
            local c = UnitCastingInfo and NS.Readable(UnitCastingInfo(unit))
            if type(c) == "string" then
                local lc = string.lower(c)
                if string.find(lc, "heal", 1, true) or string.find(lc, "holy light", 1, true) or string.find(lc, "regrowth", 1, true) then
                    if nm then manualHealers[nm] = true end
                    return true
                end
            end
        end
    end
    return false
end

local function GetTargetRangeInfo()
    if not UnitExists("target") or not UnitCanAttack("player", "target") or UnitIsDead("target") then return nil end
    local isFrost = (NS.GetActiveSpec() == "FROST")
    if CheckInteractDistance then
        local ok3, c10 = pcall(CheckInteractDistance, "target", 3)
        if ok3 and NS.Readable(c10) == true then
            return isFrost and "DANGER!" or "<=10y", isFrost and 1.0 or 0.25, isFrost and 0.25 or 1.0, isFrost and 0.20 or 0.50
        end
    end
    if NS.IsSpellKnownByName("Fire Blast") and NS.IsSpellInRangeSafe("Fire Blast", "target") then
        return isFrost and "NOVA 20y" or "10-20y", 1.00, 0.80, 0.25
    end
    if NS.IsSpellKnownByName("Counterspell") and NS.IsSpellInRangeSafe("Counterspell", "target") then
        return isFrost and "KITE OK" or "20-30y", isFrost and 0.30 or 0.40, isFrost and 0.95 or 0.85, isFrost and 0.65 or 1.00
    end
    local longSpell = (NS.IsSpellKnownByName("Arcane Blast") and "Arcane Blast")
                   or (NS.IsSpellKnownByName("Frostbolt") and "Frostbolt")
                   or (NS.IsSpellKnownByName("Fireball") and "Fireball")
    if longSpell and NS.IsSpellInRangeSafe(longSpell, "target") then
        return "30-36y", 0.78, 0.52, 1.00
    end
    return "OOR!", 1.00, 0.28, 0.25
end

-- #108 Decurse stats
function DR:RecordDecurse()
    decurseTotal = decurseTotal + 1
    if VRKMageDB then
        VRKMageDB.decurseCount = (VRKMageDB.decurseCount or 0) + 1
    end
end

function DR:PrintDecurseStats()
    local life = (VRKMageDB and VRKMageDB.decurseCount) or 0
    NS.Print(string.format("|cffbb66ffDecurse Stats:|r %d this session | %d lifetime.", decurseTotal, life))
end

function DR:RecordWaterRequest(sender)
    if not sender then return end
    waterRequests[#waterRequests + 1] = { name = sender, t = GetTime() }
    if #waterRequests > 6 then table.remove(waterRequests, 1) end
end

function DR:Init()
    if self.decurseFrame then return end

    -- #105 Party / Raid Compact Decurse Bar (8 static secure buttons!)
    local df = CreateFrame("Frame", "VRKMageDecurseFrame", UIParent, "BackdropTemplate")
    df:SetSize(230, 34)
    df:SetPoint("CENTER", UIParent, "CENTER", 0, -264)
    df:SetFrameStrata("MEDIUM")
    df:SetClampedToScreen(true)
    df:SetMovable(true)
    df:EnableMouse(false)
    df:RegisterForDrag("LeftButton")
    df:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    df:SetBackdropColor(0.05, 0.04, 0.10, 0.72)
    df:SetBackdropBorderColor(0.68, 0.35, 0.95, 0.80)
    df:SetScript("OnDragStart", function(sf)
        if InCombatLockdown and InCombatLockdown() then return end
        if VRKMageDB and VRKMageDB.locked then return end
        sf:StartMoving()
    end)
    df:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "decursePos") end
    end)

    self.decurseBtns = {}
    for i = 1, RAID_SLOTS do
        local unit = PARTY_UNITS[i] or ("raid" .. i)
        local b = CreateFrame("Button", "VRKMageDecurseBtn" .. i, df, "SecureActionButtonTemplate")
        b:SetSize(42, 24)
        b:SetPoint("LEFT", df, "LEFT", 5 + (i - 1) * 45, 0)
        b:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", "Remove Lesser Curse")
        b:SetAttribute("unit", unit)
        b:SetAttribute("macrotext", nil)

        local bg = CreateFrame("Frame", nil, b, "BackdropTemplate")
        bg:SetAllPoints(b)
        bg:SetFrameLevel(math.max(0, b:GetFrameLevel()))
        bg:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 6,
            insets   = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        bg:SetBackdropColor(0.08, 0.07, 0.14, 0.85)
        bg:SetBackdropBorderColor(0.35, 0.30, 0.48, 0.70)
        b.bg = bg

        local content = CreateFrame("Frame", nil, b)
        content:SetAllPoints(b)
        content:SetFrameLevel(bg:GetFrameLevel() + 1)

        local lbl = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("CENTER")
        lbl:SetWidth(38)
        lbl:SetWordWrap(false)
        lbl:SetText(unit == "player" and "You" or ("P" .. (i - 1)))
        b.label = lbl
        b.unit = unit
        -- #593 Mouseover Curse Debuff Tooltip on Decurse Bar
        b:SetScript("OnEnter", function(selfBtn)
            if not selfBtn.unit or not UnitExists(selfBtn.unit) then return end
            GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
            local nm = NS.Readable(UnitName(selfBtn.unit)) or selfBtn.unit
            GameTooltip:AddLine(nm, 0.45, 0.85, 1.0)
            local cursed, cName, isPrio = GetCurseInfo(selfBtn.unit)
            if cursed then
                GameTooltip:AddLine((isPrio and "PRIORITY CURSE: " or "Curse: ") .. tostring(cName), 1.0, isPrio and 0.25 or 0.45, isPrio and 0.25 or 1.0)
                GameTooltip:AddLine("Left-Click to cast Remove Lesser Curse", 0.3, 1.0, 0.55)
            else
                GameTooltip:AddLine("No removable Curse active.", 0.7, 0.7, 0.8)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        if i > 5 then b:Hide() end
        self.decurseBtns[i] = b
    end
    df:Hide()
    self.decurseFrame = df

    -- #51 Pull Timer (independently movable with pullPos!)
    local pb = CreateFrame("StatusBar", "VRKMagePullBar", UIParent, "BackdropTemplate")
    pb:SetSize(220, 20)
    pb:SetPoint("CENTER", UIParent, "CENTER", 0, 175)
    pb:SetFrameStrata("HIGH")
    pb:SetMovable(true)
    pb:EnableMouse(false)
    pb:RegisterForDrag("LeftButton")
    pb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    pb:SetStatusBarColor(1.00, 0.72, 0.20, 0.95)
    pb:SetMinMaxValues(0, 1)
    pb:SetValue(0)
    pb:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    pb:SetBackdropColor(0.08, 0.05, 0.02, 0.92)
    pb:SetBackdropBorderColor(1.00, 0.78, 0.25, 0.95)
    pb:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    pb:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "pullPos") end
    end)

    local pTxt = pb:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pTxt:SetPoint("CENTER")
    pTxt:SetShadowOffset(1, -1)
    self.pullText = pTxt
    pb:Hide()
    self.pullBar = pb

    -- Live Range Badge
    local rb = CreateFrame("Frame", "VRKMageRangeBadge", UIParent, "BackdropTemplate")
    rb:SetSize(60, 15)
    if NS.Rotation and NS.Rotation.frame then
        rb:SetPoint("TOP", NS.Rotation.frame, "BOTTOM", 0, -2)
    else
        rb:SetPoint("CENTER", UIParent, "CENTER", 0, -72)
    end
    rb:SetFrameStrata("MEDIUM")
    rb:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 6,
        insets   = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    rb:SetBackdropColor(0.05, 0.05, 0.10, 0.82)
    rb:SetBackdropBorderColor(0.40, 0.75, 1.00, 0.80)

    local rTxt = rb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rTxt:SetPoint("CENTER")
    self.rangeText = rTxt
    rb:Hide()
    self.rangeBadge = rb

    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, "D4")
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, "BigWigs")
    end

    self:ApplySettings()
end

function DR:RefreshClickTypes()
    if InCombatLockdown and InCombatLockdown() then self.needsApply = true; return end
    for i = 1, #(self.decurseBtns or {}) do
        self.decurseBtns[i]:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
        self.decurseBtns[i]:SetAttribute("useOnKeyDown", false)
    end
end

function DR:ApplySettings()
    if not self.decurseFrame or not VRKMageDB then return end
    if InCombatLockdown and InCombatLockdown() then self.needsApply = true; return end
    self.needsApply = false

    local cfg = VRKMageDB
    self.decurseFrame:SetScale(cfg.scale or 1.0)
    self.decurseFrame:EnableMouse(not cfg.locked)
    if cfg.decursePos and cfg.decursePos.point then
        self.decurseFrame:ClearAllPoints()
        self.decurseFrame:SetPoint(cfg.decursePos.point, UIParent, cfg.decursePos.relPoint or cfg.decursePos.point, cfg.decursePos.x or 0, cfg.decursePos.y or -264)
    end

    local inRaid = IsInRaid and IsInRaid() and (cfg.decurseRaidMode ~= false)
    local visibleSlots = inRaid and RAID_SLOTS or 5
    self.decurseFrame:SetSize(visibleSlots * 45 + 5, 34)
    for i = 1, RAID_SLOTS do
        local b = self.decurseBtns[i]
        local u = inRaid and ("raid" .. i) or PARTY_UNITS[i]
        if i <= visibleSlots and u then
            b.unit = u
            b:SetAttribute("type", "spell")
            b:SetAttribute("spell", "Remove Lesser Curse")
            b:SetAttribute("unit", u)
            b:SetAttribute("macrotext", nil)
            b:Show()
        else
            b:Hide()
        end
    end

    local showDecurse = (cfg.showDecurseBar ~= false) and NS.IsSpellKnownByName("Remove Lesser Curse")
    if RegisterStateDriver then
        if not cfg.locked then RegisterStateDriver(self.decurseFrame, "visibility", "show")
        elseif showDecurse then RegisterStateDriver(self.decurseFrame, "visibility", "[group] show; hide")
        else RegisterStateDriver(self.decurseFrame, "visibility", "hide") end
    else
        self.decurseFrame:SetShown((not cfg.locked) or (showDecurse and IsInGroup and IsInGroup()))
    end

    if self.pullBar then
        self.pullBar:SetScale(cfg.scale or 1.0)
        self.pullBar:EnableMouse(not cfg.locked)
        if cfg.pullPos and cfg.pullPos.point then
            self.pullBar:ClearAllPoints()
            self.pullBar:SetPoint(cfg.pullPos.point, UIParent, cfg.pullPos.relPoint or cfg.pullPos.point, cfg.pullPos.x or 0, cfg.pullPos.y or 175)
        end
        if not cfg.locked then
            self.pullBar:SetValue(0.7)
            self.pullText:SetText("Pull Bar (Drag)")
            self.pullBar:Show()
        elseif pullEndTime <= GetTime() then
            self.pullBar:Hide()
        end
    end

    if self.rangeBadge then
        self.rangeBadge:SetScale(cfg.scale or 1.0)
    end
end

-- #12 Cancel support (0s stops!) + #113 Broadcast Pull Timer
function DR:StartPullTimer(seconds, broadcast)
    if VRKMageDB and VRKMageDB.showPullBar == false then return end
    seconds = tonumber(seconds)
    if not seconds then return end
    if seconds <= 0 then
        pullEndTime = 0
        if self.pullBar then self.pullBar:Hide() end
        NS.Print("Pull timer |cffff6644cancelled|r.")
        return
    end
    if seconds > 60 then return end
    pullDuration = seconds
    pullEndTime = GetTime() + seconds
    playedPrecastSound = false
    if self.pullBar then
        self.pullBar:SetMinMaxValues(0, 1)
        self.pullBar:SetValue(1)
        self.pullBar:Show()
    end
    NS.Print(string.format("Pull timer started: |cffffcc33%.0fs|r (Pre-cast cue at 2.5s!)", seconds))
    if broadcast then
        local msg = string.format("Pull in %.0f", seconds)
        if IsInRaid and IsInRaid() then
            pcall(SendChatMessage, msg, "RAID")
            if C_ChatInfo and C_ChatInfo.SendAddonMessage then pcall(C_ChatInfo.SendAddonMessage, "D4", "PT\t" .. tostring(math.floor(seconds)) .. "\t0", "RAID") end
        elseif IsInGroup and IsInGroup() then
            pcall(SendChatMessage, msg, "PARTY")
            if C_ChatInfo and C_ChatInfo.SendAddonMessage then pcall(C_ChatInfo.SendAddonMessage, "D4", "PT\t" .. tostring(math.floor(seconds)) .. "\t0", "PARTY") end
        end
    end
end

function DR:OnChatPullCheck(msg)
    msg = NS.Readable(msg)
    if type(msg) ~= "string" then return end
    local low = string.lower(msg)
    if string.find(low, "pull cancel", 1, true) or string.find(low, "abort pull", 1, true) then
        self:StartPullTimer(0, false)
        return
    end
    local sec = string.match(low, "pull%s+in%s+(%d+)") or string.match(low, "^pull%s+(%d+)")
    if sec then self:StartPullTimer(tonumber(sec), false) end
end

function DR:OnAddonMessage(prefix, msg)
    prefix, msg = NS.Readable(prefix), NS.Readable(msg)
    if type(prefix) ~= "string" or type(msg) ~= "string" then return end
    if prefix == "D4" then
        local sec = string.match(msg, "^PT\t(%d+)")
        if sec then self:StartPullTimer(tonumber(sec), false) end
    elseif prefix == "BigWigs" then
        local sec = string.match(msg, "Pull:(%d+)")
        if sec then self:StartPullTimer(tonumber(sec), false) end
    end
end

-- #114 Party Ready Audit (names missing AI + reagents + recent water requests)
function DR:OnReadyCheck(buffs)
    if VRKMageDB and VRKMageDB.alertReadyAudit == false then return end
    NS.PlaySoundKey("ready")
    local missing = {}
    local bestArmor = NS.GetBestKnownArmorLabel(NS.GetActiveSpec())
    if bestArmor and not (buffs and (buffs["mage armor"] or buffs["ice armor"] or buffs["frost armor"] or buffs["molten armor"])) then missing[#missing + 1] = "Armor" end
    if not (buffs and (buffs["arcane intellect"] or buffs["arcane brilliance"])) and NS.KnowsSpellAtLevel("Arcane Intellect", 1) then missing[#missing + 1] = "Intellect" end
    local knowsGem = NS.KnowsSpellAtLevel("Conjure Mana Emerald", 58) or NS.KnowsSpellAtLevel("Conjure Mana Ruby", 58)
        or NS.KnowsSpellAtLevel("Conjure Mana Citrine", 48) or NS.KnowsSpellAtLevel("Conjure Mana Jade", 38) or NS.KnowsSpellAtLevel("Conjure Mana Agate", 28)
    if knowsGem then
        local hasGem = false
        for i = 1, #NS.MANA_GEMS do if NS.GetItemCountSafe(NS.MANA_GEMS[i].id) > 0 then hasGem = true; break end end
        if not hasGem then missing[#missing + 1] = "Mana Gem" end
    end
    local _, _, manaPct = NS.GetPlayerManaSafe()
    if manaPct < 80 then missing[#missing + 1] = string.format("Mana (%.0f%%)", manaPct) end
    local reagentNeeds = {
        [17031] = NS.KnowsSpellAtLevel("Teleport: Stormwind", 20) or NS.KnowsSpellAtLevel("Teleport: Ironforge", 20) or NS.KnowsSpellAtLevel("Teleport: Darnassus", 30) or NS.KnowsSpellAtLevel("Teleport: Orgrimmar", 20) or NS.KnowsSpellAtLevel("Teleport: Undercity", 20) or NS.KnowsSpellAtLevel("Teleport: Thunder Bluff", 30),
        [17032] = NS.KnowsSpellAtLevel("Portal: Stormwind", 40) or NS.KnowsSpellAtLevel("Portal: Ironforge", 40) or NS.KnowsSpellAtLevel("Portal: Darnassus", 50) or NS.KnowsSpellAtLevel("Portal: Orgrimmar", 40) or NS.KnowsSpellAtLevel("Portal: Undercity", 40) or NS.KnowsSpellAtLevel("Portal: Thunder Bluff", 50),
        [17020] = NS.KnowsSpellAtLevel("Arcane Brilliance", 56),
        [17056] = NS.KnowsSpellAtLevel("Slow Fall", 12),
    }
    for i = 1, #NS.REAGENTS do
        local r = NS.REAGENTS[i]
        if reagentNeeds[r.id] and NS.GetItemCountSafe(r.id) < 3 then missing[#missing + 1] = "Low " .. r.name end
    end

    if #missing == 0 then
        NS.Print("|cff33ff99READY CHECK AUDIT: ALL GOOD!|r")
    else
        NS.Print("|cffff6644READY CHECK MISSING:|r " .. table.concat(missing, ", "))
        NS.PlaySoundKey("bell")
    end

    local missNames = self:GetMissingPartyIntellectNames()
    if #missNames > 0 then
        NS.Print("|cff66aaffMissing Arcane Intellect:|r " .. table.concat(missNames, ", "))
    end
    local now = GetTime()
    local req = {}
    for i = 1, #waterRequests do
        if (now - waterRequests[i].t) <= 90 then req[#req + 1] = waterRequests[i].name end
    end
    if #req > 0 then
        NS.Print("|cff55ccffRecent Water Requests:|r " .. table.concat(req, ", "))
    end
end

-- #120 Summon chime + optional non-combat auto-accept
function DR:OnConfirmSummon()
    NS.PlaySoundKey("ready")
    if NS.Alerts then NS.Alerts:ShowToast("|cffc084ffSUMMON INCOMING!|r", 8) end
    if VRKMageDB and VRKMageDB.autoAcceptSummon and not (InCombatLockdown and InCombatLockdown()) and ConfirmSummon then
        pcall(ConfirmSummon)
    end
end

-- #110 Auto-Mark Sheep on target/mouseover/focus + optional party announce
function DR:TryMarkSheepTarget(unit)
    unit = unit or "target"
    if not UnitExists(unit) or not UnitCanAttack("player", unit) then return end
    local mark = (VRKMageDB and VRKMageDB.sheepMarkIcon) or 5
    local canMark = (not IsInGroup or not IsInGroup())
                 or (UnitIsGroupLeader and UnitIsGroupLeader("player"))
                 or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))
    if canMark and SetRaidTarget then
        local existing = GetRaidTargetIndex and NS.Readable(GetRaidTargetIndex(unit))
        if not existing then pcall(SetRaidTarget, unit, mark) end
    end
    if VRKMageDB and VRKMageDB.announceSheep then
        local nm = NS.Readable(UnitName(unit)) or "Target"
        local iconTag = ({ [1] = "{star}", [2] = "{circle}", [3] = "{diamond}", [4] = "{triangle}", [5] = "{moon}", [6] = "{square}" })[mark] or "{moon}"
        local msg = "[VRK Mage] Sheeping " .. iconTag .. " " .. nm .. " — DON'T BREAK!"
        if IsInRaid and IsInRaid() then pcall(SendChatMessage, msg, "RAID")
        elseif IsInGroup and IsInGroup() then pcall(SendChatMessage, msg, "PARTY") end
    end
end

-- #116 Extended Amplify/Dampen Magic Dungeon + Raid Tips
local DUNGEON_MAGIC_HINTS = {
    ["scarlet monastery"]    = "|cff33ff99Amplify Magic|r safe on most pulls (watch Doan/Whitemane!).",
    ["the deadmines"]        = "|cff33ff99Amplify Magic|r great here (mostly physical damage).",
    ["blackfathom deeps"]    = "|cff55ccffDampen Magic|r recommended (heavy Frost/Shadow casters).",
    ["sunken temple"]        = "|cff55ccffDampen Magic|r recommended (Dragon breaths & Shadow/Nature).",
    ["scholomance"]          = "|cff55ccffDampen Magic|r strongly recommended (Shadow/Frost/Necro spells).",
    ["stratholme"]           = "|cff55ccffDampen Magic|r recommended (Undead casters & Baron Frost/Shadow).",
    ["blackrock depths"]     = "|cff55ccffDampen Magic|r on Fire/Shadow bosses; |cff33ff99Amplify|r on physical trash.",
    ["blackrock spire"]      = "|cff33ff99Amplify Magic|r good on physical bosses; swap to |cff55ccffDampen|r on Drakkisath!",
    ["dire maul"]            = "|cff55ccffDampen Magic|r recommended on West/East caster bosses.",
    ["zul'farrak"]           = "|cff55ccffDampen Magic|r helps vs Witch Doctor & Hydromancer.",
    ["maraudon"]             = "|cff55ccffDampen Magic|r helps vs Nature/Poison damage.",
    ["molten core"]          = "|cff55ccffDampen Magic|r on Geddon/Ragnaros/Magmadar; |cff33ff99Amplify|r on physical adds.",
    ["onyxia's lair"]        = "|cff55ccffDampen Magic|r helps on Fire Breath & Deep Breath.",
    ["blackwing lair"]       = "|cff55ccffDampen Magic|r on Firemaw/Flamegor/Chromaggus/Nefarian.",
    ["zul'gurub"]            = "|cff33ff99Amplify Magic|r strong on physical bosses; |cff55ccffDampen|r on Hakkar/Jindo.",
    ["ruins of ahn'qiraj"]   = "|cff55ccffDampen Magic|r recommended on Ossirian/Moam.",
    ["temple of ahn'qiraj"]  = "|cff55ccffDampen Magic|r on Huhuran/Twin Emps/C'Thun.",
    ["naxxramas"]            = "|cff55ccffDampen Magic|r on Sapphiron/Kel'Thuzad/Heigan/Loatheb.",
}

local lastAdvisedDungeon = nil
local runStartTime, runStartGold, runStartXP, runDeaths = 0, 0, 0, 0
local runZoneName = nil
local combatStartTime = 0

function DR:OnCombatStart()
    combatStartTime = GetTime()
end

function DR:RecordDeath()
    if runStartTime > 0 then runDeaths = runDeaths + 1 end
end

function DR:OnEnterZoneAdvisor()
    if not IsInInstance then return end
    local ok, inInst, instType = pcall(IsInInstance)
    inInst = ok and NS.Readable(inInst) == true
    instType = ok and NS.Readable(instType) or ""

    -- #115 Save Run Stats v2 (Duration, Gold/hr, XP/hr, Deaths, last 20 runs!)
    if not inInst then
        if runStartTime > 0 and runZoneName then
            local dur = GetTime() - runStartTime
            if dur >= 60 then
                local curG = NS.Readable(GetMoney and GetMoney()) or runStartGold
                local gDelta = curG - runStartGold
                local gSign = gDelta >= 0 and "+" or "-"
                local gAbs = math.abs(gDelta)
                local gPerHr = math.floor((gDelta / (dur / 3600)) / 10000)
                local gStr = string.format("%s%dg %ds (%dg/hr)", gSign, math.floor(gAbs / 10000), math.floor((gAbs % 10000) / 100), gPerHr)
                local summary = string.format("%s | %dm%02ds | %s | Deaths: %d", runZoneName, math.floor(dur / 60), math.floor(dur % 60), gStr, runDeaths)
                if VRKMageDB then
                    VRKMageDB.runHistory = VRKMageDB.runHistory or {}
                    table.insert(VRKMageDB.runHistory, 1, summary)
                    if #VRKMageDB.runHistory > 20 then table.remove(VRKMageDB.runHistory, 21) end
                end
                NS.Print("|cff33ff99Dungeon Summary:|r " .. summary)
            end
        end
        runStartTime, runZoneName, lastAdvisedDungeon, runDeaths = 0, nil, nil, 0
        return
    end

    local zone = NS.Readable(GetRealZoneText and GetRealZoneText())
    if type(zone) ~= "string" or zone == "" or zone == lastAdvisedDungeon then return end
    lastAdvisedDungeon = zone

    if instType == "party" or instType == "raid" then
        runStartTime = GetTime()
        runStartGold = NS.Readable(GetMoney and GetMoney()) or 0
        runStartXP = NS.Readable(UnitXP and UnitXP("player")) or 0
        runDeaths = 0
        runZoneName = zone
    end

    local hint = DUNGEON_MAGIC_HINTS[string.lower(zone)]
    if hint and (NS.IsSpellKnownByName("Amplify Magic") or NS.IsSpellKnownByName("Dampen Magic")) then
        NS.Print("|cff69ccf0Dungeon Tip (" .. zone .. "):|r " .. hint)
    end
end

function DR:PrintRunHistory()
    local rh = VRKMageDB and VRKMageDB.runHistory
    if not rh or #rh == 0 then NS.Print("No completed dungeon/raid runs logged yet."); return end
    NS.Print("|cff33ff99=== VRK Mage Run History ===|r")
    for i = 1, math.min(10, #rh) do NS.Print("  " .. i .. ". " .. rh[i]) end
end

function DR:GetMissingPartyIntellectNames()
    local missing = {}
    if not (IsInGroup and IsInGroup()) or (InCombatLockdown and InCombatLockdown()) then return missing end
    if not NS.IsSpellKnownByName("Arcane Intellect") then return missing end
    for i = 2, #PARTY_UNITS do
        local u = PARTY_UNITS[i]
        if UnitExists(u) and not UnitIsDeadOrGhost(u) and UnitIsConnected(u) then
            local okP, pt = pcall(UnitPowerType, u)
            if okP and NS.Readable(pt) == 0 then
                local hasInt = false
                if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                    for a = 1, 40 do
                        local okA, aura = pcall(C_UnitAuras.GetAuraDataByIndex, u, a, "HELPFUL")
                        if not okA or not aura then break end
                        local n = NS.Readable(aura.name)
                        if type(n) == "string" then
                            local ln = string.lower(n)
                            if ln == "arcane intellect" or ln == "arcane brilliance" then hasInt = true; break end
                        end
                    end
                end
                if not hasInt then missing[#missing + 1] = NS.Readable(UnitName(u)) or u end
            end
        end
    end
    return missing
end

function DR:GetMissingPartyIntellectCount()
    return #self:GetMissingPartyIntellectNames()
end

-- #112 Smart Tank Pull Grace: stops waiting once player or tank has established threat!
function DR:ShouldWaitForTank()
    if not (InCombatLockdown and InCombatLockdown()) or not (IsInGroup and IsInGroup()) then return false end
    if not (VRKMageDB and VRKMageDB.rotAoE == true) then return false end
    if combatStartTime <= 0 or (GetTime() - combatStartTime) > 2.5 then return false end
    if UnitExists("target") and UnitCanAttack("player", "target") and UnitDetailedThreatSituation then
        for i = 2, #PARTY_UNITS do
            local u = PARTY_UNITS[i]
            if UnitExists(u) and not UnitIsDeadOrGhost(u) then
                local ok, isTanking = pcall(UnitDetailedThreatSituation, u, "target")
                if ok and NS.Readable(isTanking) == true then return false end
            end
        end
    end
    return true
end

function DR:OnPlayerResurrected()
    if not IsInInstance then return end
    local ok, inInst = pcall(IsInInstance)
    if ok and NS.Readable(inInst) == true then
        NS.Print("|cffffcc33Wipe Recovery:|r Armor -> Arcane Intellect -> Mana Gem -> Drink -> Ice Barrier!")
    end
end

local finalBurnAnnouncedGUID = nil
function DR:CheckBossFinalBurn()
    if VRKMageDB and VRKMageDB.alertBossFinalBurn == false then return nil end
    if not (InCombatLockdown and InCombatLockdown()) then return nil end
    if not UnitExists("target") or not UnitCanAttack("player", "target") or UnitIsDead("target") then return nil end
    local okC, cls = pcall(UnitClassification, "target")
    cls = okC and NS.Readable(cls) or nil
    if cls ~= "worldboss" and cls ~= "rareelite" and cls ~= "elite" then return nil end
    local hp = NS.Readable(UnitHealth("target"))
    local hpMax = NS.Readable(UnitHealthMax("target"))
    if type(hp) == "number" and type(hpMax) == "number" and hpMax > 0 then
        local pct = (hp / hpMax) * 100
        if pct > 0 and pct <= 20 then
            local g = (UnitGUID and NS.Readable(UnitGUID("target"))) or NS.Readable(UnitName("target"))
            if g and g ~= finalBurnAnnouncedGUID then
                finalBurnAnnouncedGUID = g
                NS.PlaySoundKey("ready")
                if NS.Alerts then NS.Alerts:ShowToast("|cffffcc22FINAL BURN (<20% HP) — SPEND ALL CDs!|r", 4.0) end
            end
        end
    end
end

function DR:GetPriorityAlert()
    local cfg = VRKMageDB or {}
    local inCombat = InCombatLockdown and InCombatLockdown()
    local inGroup = IsInGroup and IsInGroup()

    if cfg.alertThreat ~= false and inCombat and inGroup and UnitExists("target") and UnitCanAttack("player", "target") and UnitDetailedThreatSituation then
        local ok, isTanking, status, threatPct = pcall(UnitDetailedThreatSituation, "player", "target")
        if ok then
            isTanking, status, threatPct = NS.Readable(isTanking), NS.Readable(status), NS.Readable(threatPct)
            if isTanking == true or (type(status) == "number" and status >= 2) or (type(threatPct) == "number" and threatPct >= 85) then
                local now = GetTime()
                if (now - lastThreatSound) >= 4.0 then
                    lastThreatSound = now
                    NS.PlaySoundKey("bell")
                end
                local pctTxt = type(threatPct) == "number" and string.format("%.0f%%", threatPct) or "HIGH"
                return "|cffff3333HIGH AGGRO (" .. pctTxt .. ") — STOP DPS / ICE BLOCK!|r", 1.0, 0.20, 0.20
            end
        end
    end

    if cfg.alertInterrupt ~= false and UnitExists("focus") and UnitCanAttack("player", "focus") and not UnitIsDead("focus") then
        if NS.IsSpellKnownByName("Counterspell") and NS.IsSpellReady("Counterspell") and NS.IsSpellInRangeSafe("Counterspell", "focus") then
            local castName, _, _, _, notInt = NS.GetUnitCastSafe("focus")
            if type(castName) == "string" and castName ~= "" and notInt ~= true then
                return "|cffff44ffFOCUS INTERRUPT: " .. castName .. " (Counterspell!)|r", 1.0, 0.25, 0.85
            end
        end
    end

    if cfg.alertHealerMana ~= false and inGroup then
        for i = 2, #PARTY_UNITS do
            local u = PARTY_UNITS[i]
            if IsHealerUnit(u) then
                local cur = NS.Readable(UnitPower(u, 0))
                local max = NS.Readable(UnitPowerMax(u, 0))
                if type(cur) == "number" and type(max) == "number" and max > 0 then
                    local pct = (cur / max) * 100
                    if pct <= 22 then
                        local hName = NS.Readable(UnitName(u)) or "Healer"
                        return string.format("|cff44aaffHEALER LOW MANA (%s: %.0f%%)!|r", hName, pct), 0.30, 0.65, 1.0
                    end
                end
            end
        end
    end
    return nil
end

function DR:OnSlowTick()
    local cfg = VRKMageDB or {}

    if self.decurseFrame and self.decurseFrame:IsShown() then
        local anyCursed = false
        for i = 1, #self.decurseBtns do
            local b = self.decurseBtns[i]
            if b:IsShown() then
                local u = b.unit
                if UnitExists(u) then
                    local nm = NS.Readable(UnitName(u)) or u
                    -- #15 Safe UTF-8 name truncation!
                    local short = NS.UTF8Sub(nm, 5)
                    local isDead = UnitIsDeadOrGhost(u)
                    local inRange = true
                    if u ~= "player" and UnitInRange then
                        local okR, r = pcall(UnitInRange, u)
                        if okR and NS.Readable(r) == false then inRange = false end
                    end
                    local cursed, _, isPrio = GetCurseInfo(u)
                    if cursed and not isDead then
                        anyCursed = true
                        b:SetAlpha(inRange and 1.0 or 0.45) -- #106 Range dim!
                        if isPrio then
                            b.bg:SetBackdropColor(0.75, 0.08, 0.25, 0.98)
                            b.bg:SetBackdropBorderColor(1.00, 0.25, 0.25, 1.00)
                        else
                            b.bg:SetBackdropColor(0.55, 0.12, 0.78, 0.98)
                            b.bg:SetBackdropBorderColor(1.00, 0.35, 1.00, 1.00)
                        end
                        b.label:SetText("|cffffddff" .. short .. "!|r")
                    else
                        b:SetAlpha((cfg.locked and (isDead and 0.10 or 0.28)) or 0.90)
                        b.bg:SetBackdropColor(0.08, 0.07, 0.14, 0.85)
                        b.bg:SetBackdropBorderColor(0.32, 0.28, 0.45, 0.65)
                        b.label:SetText("|cff888899" .. short .. "|r")
                    end
                else
                    b:SetAlpha(cfg.locked and 0.08 or 0.55)
                    b.label:SetText(cfg.locked and "" or ("P" .. (i - 1)))
                end
            end
        end
        self.decurseFrame:SetBackdropBorderColor(anyCursed and 1.0 or 0.45, anyCursed and 0.30 or 0.35, anyCursed and 1.0 or 0.65, anyCursed and 1.0 or 0.45)
    end

    if self.rangeBadge then
        if cfg.showRangeBadge == false then
            self.rangeBadge:Hide()
        else
            local txt, r, g, b = GetTargetRangeInfo()
            if txt then
                self.rangeText:SetText(txt)
                self.rangeText:SetTextColor(r, g, b)
                self.rangeBadge:SetBackdropBorderColor(r, g, b, 0.85)
                self.rangeBadge:Show()
            else
                self.rangeBadge:Hide()
            end
        end
    end
end

function DR:OnUpdate()
    if not self.pullBar or not self.pullBar:IsShown() then return end
    if VRKMageDB and not VRKMageDB.locked and pullEndTime <= GetTime() then return end
    local rem = pullEndTime - GetTime()
    if rem <= 0 then
        self.pullBar:Hide()
        pullEndTime = 0
        return
    end
    self.pullBar:SetValue(math.min(1, rem / math.max(1, pullDuration)))
    -- #117 Pre-cast spell advisor in last 3.0s!
    if rem <= 3.0 then
        local sp = NS.GetActiveSpec()
        local pre = (sp == "FIRE" and "Pyroblast/Fireball") or (sp == "FROST" and "Frostbolt") or "Arcane Blast"
        self.pullBar:SetStatusBarColor(0.20, 1.00, 0.45, 0.98)
        self.pullBar:SetBackdropBorderColor(0.25, 1.00, 0.50, 1.0)
        self.pullText:SetText(string.format("|cffffffffPRE-CAST %s! (%.1fs)|r", pre, rem))
        if not playedPrecastSound then
            playedPrecastSound = true
            NS.PlaySoundKey("ready")
        end
    else
        self.pullBar:SetStatusBarColor(1.00, 0.72, 0.20, 0.95)
        self.pullBar:SetBackdropBorderColor(1.00, 0.78, 0.25, 0.95)
        self.pullText:SetText(string.format("PULL IN %.1fs", rem))
    end
end
