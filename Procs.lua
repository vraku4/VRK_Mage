local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local Procs = {}
NS.Procs = Procs

-- Strict proc definitions (#6: removed duplicate "barage" and overly broad "missile")
local PROC_DEFS = {
    {
        key         = "missilebarrage",
        label       = ">>> ARCANE MISSILES! <<<",
        subLabel    = "FREE + 2x FAST (MISSILE BARRAGE)",
        subColor    = { 1.00, 0.90, 0.35 },
        exactNames  = { ["missile barrage"] = true },
        matchNames  = { "missile barrage" },
        spellCheck  = "Arcane Missiles",
        icon        = "Interface\\Icons\\Spell_Nature_StarFall",
        color       = { 1.00, 0.22, 0.88 },
        flashColor  = { 0.95, 0.15, 0.80 },
        iconSize    = 74,
        glowSize    = 176,
        pulseSpeed  = 14.0,
        forceArcs   = true,
        screenFlash = true,
        cfgKey      = "procMissileBarrage",
    },
    {
        key         = "clearcasting",
        label       = "CLEARCASTING",
        subLabel    = "Next spell costs 0 mana",
        subColor    = { 0.72, 1.00, 0.90 },
        exactNames  = { ["clearcasting"] = true },
        matchNames  = { "clearcasting" },
        icon        = "Interface\\Icons\\Spell_Shadow_ManaBurn",
        color       = { 0.15, 1.00, 0.62 },
        flashColor  = { 0.10, 0.85, 0.55 },
        iconSize    = 48,
        glowSize    = 114,
        pulseSpeed  = 4.5,
        forceArcs   = false,
        screenFlash = false,
        soundKey    = "ping",
        cfgKey      = "procClearcasting",
    },
    {
        key        = "pom",
        label      = "PRESENCE OF MIND!",
        exactNames = { ["presence of mind"] = true },
        matchNames = { "presence of mind" },
        icon       = "Interface\\Icons\\Spell_Nature_EnchantArmor",
        color      = { 0.55, 0.95, 1.00 },
        flashColor = { 0.35, 0.75, 1.00 },
        cfgKey     = "procPoM",
    },
    {
        key        = "hotstreak",
        label      = "PYROBLAST!",
        exactNames = { ["hot streak"] = true, ["instant pyroblast"] = true },
        matchNames = { "hot streak", "instant pyroblast" },
        spellCheck = "Pyroblast",
        icon       = "Interface\\Icons\\Ability_Mage_HotStreak",
        color      = { 1.00, 0.52, 0.14 },
        flashColor = { 1.00, 0.35, 0.10 },
        cfgKey     = "procFireFrost",
    },
    {
        key        = "heatingup3",
        label      = "PYROBLAST! (x3)",
        exactNames = { ["heating up"] = true },
        matchNames = { "heating up" },
        minStacks  = 3,
        spellCheck = "Pyroblast",
        icon       = "Interface\\Icons\\Spell_Fire_Fireball02",
        color      = { 1.00, 0.45, 0.12 },
        flashColor = { 1.00, 0.30, 0.08 },
        cfgKey     = "procFireFrost",
    },
    {
        key        = "fof",
        label      = "FINGERS OF FROST!",
        exactNames = { ["fingers of frost"] = true },
        matchNames = { "fingers of frost" },
        icon       = "Interface\\Icons\\Ability_Mage_WintersGrasp",
        color      = { 0.35, 0.92, 1.00 },
        flashColor = { 0.25, 0.75, 1.00 },
        cfgKey     = "procFireFrost",
    },
    {
        key        = "brainfreeze",
        label      = "BRAIN FREEZE!",
        exactNames = { ["brain freeze"] = true, ["fireball!"] = true },
        matchNames = { "brain freeze", "fireball!" },
        icon       = "Interface\\Icons\\Ability_Mage_BrainFreeze",
        color      = { 0.50, 0.88, 1.00 },
        flashColor = { 0.30, 0.70, 1.00 },
        cfgKey     = "procFireFrost",
    },
}

Procs.PROC_DEFS = PROC_DEFS
Procs.glowFallbackActive = false
Procs.overlayGlows = {}
Procs.testEndTime = 0
Procs.activeProc = nil
Procs.activeExpire = nil
Procs.activeStacks = 0
Procs.hasFlashFade = false
Procs.cachedMBActive = false
local animTime = 0
local popTime = 0
local flashFade = 0
local lastMBState = false
local secondarySlots = {}

local function GetProcColor(def)
    local custom = VRKMageDB and VRKMageDB.procColors and VRKMageDB.procColors[def.key]
    if type(custom) == "table" and custom[1] and custom[2] and custom[3] then
        return custom
    end
    return def.color
end

local function GetProcSound(def)
    local cfg = VRKMageDB or {}
    if cfg.soundKey == "none" then return "none" end
    local custom = cfg.procSounds and cfg.procSounds[def.key]
    if type(custom) == "string" and custom ~= "" then
        return custom
    end
    return def.soundKey or cfg.soundKey or "arcane"
end

function Procs:Init()
    if self.frame then return end

    local f = CreateFrame("Frame", "VRKMageAlertFrame", UIParent)
    f:SetSize(230, 126)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 135)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:Hide()

    f:SetScript("OnDragStart", function(selfFrame)
        if VRKMageDB and VRKMageDB.locked then return end
        selfFrame:StartMoving()
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        if NS.Core and NS.Core.SnapFramePos then
            NS.Core:SnapFramePos(selfFrame, "pos")
        end
    end)

    -- Left & Right Spell-Alert Arcs (#21 animated scaling + pulsing)
    local arcL = f:CreateTexture(nil, "BACKGROUND")
    arcL:SetSize(64, 128)
    arcL:SetPoint("RIGHT", f, "CENTER", -42, 10)
    arcL:SetTexture("Interface\\SpellActivationOverlay\\Arcane_Missiles")
    arcL:SetBlendMode("ADD")
    arcL:Hide()
    self.arcL = arcL

    local arcR = f:CreateTexture(nil, "BACKGROUND")
    arcR:SetSize(64, 128)
    arcR:SetPoint("LEFT", f, "CENTER", 42, 10)
    arcR:SetTexture("Interface\\SpellActivationOverlay\\Arcane_Missiles")
    arcR:SetTexCoord(1, 0, 0, 1)
    arcR:SetBlendMode("ADD")
    arcR:Hide()
    self.arcR = arcR

    local glow = f:CreateTexture(nil, "BACKGROUND")
    glow:SetSize(156, 156)
    glow:SetPoint("CENTER", f, "CENTER", 0, 10)
    glow:SetTexture("Interface\\GLUES\\MODELS\\UI_Draenei\\GenericGlow64")
    glow:SetBlendMode("ADD")
    self.glow = glow

    local ring = f:CreateTexture(nil, "BORDER")
    ring:SetSize(86, 86)
    ring:SetPoint("CENTER", f, "CENTER", 0, 10)
    ring:SetTexture("Interface\\Minimap\\Ping\\ping2")
    ring:SetBlendMode("ADD")
    self.ring = ring

    local iconHolder = CreateFrame("Frame", nil, f)
    iconHolder:SetSize(64, 64)
    iconHolder:SetPoint("CENTER", f, "CENTER", 0, 10)
    self.iconHolder = iconHolder

    local icon = iconHolder:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(iconHolder)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    self.icon = icon

    -- #32 Circular/radial cooldown swipe on proc icon
    local swipe = CreateFrame("Cooldown", nil, iconHolder, "CooldownFrameTemplate")
    swipe:SetAllPoints(iconHolder)
    swipe:SetDrawEdge(false)
    swipe:SetHideCountdownNumbers(true)
    swipe:Hide()
    self.swipe = swipe

    local border = iconHolder:CreateTexture(nil, "OVERLAY")
    border:SetSize(74, 74)
    border:SetPoint("CENTER", iconHolder, "CENTER", 0, 0)
    border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    border:SetBlendMode("ADD")
    self.border = border

    -- #19 Up to 2 secondary mini-proc icons (shown when Clearcasting + MB overlap!)
    for i = 1, 2 do
        local s = CreateFrame("Frame", nil, f, "BackdropTemplate")
        s:SetSize(30, 30)
        s:SetPoint(i == 1 and "RIGHT" or "LEFT", iconHolder, i == 1 and "LEFT" or "RIGHT", i == 1 and -14 or 14, 0)
        s:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 6,
            insets   = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        s:SetBackdropColor(0.05, 0.04, 0.10, 0.85)
        local tex = s:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("TOPLEFT", 2, -2)
        tex:SetPoint("BOTTOMRIGHT", -2, 2)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        s.tex = tex
        local tag = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tag:SetPoint("TOP", s, "BOTTOM", 0, -1)
        tag:SetShadowOffset(1, -1)
        s.tag = tag
        s:Hide()
        secondarySlots[i] = s
    end

    local label = f:CreateFontString(nil, "OVERLAY")
    label:SetFont("Fonts\\FRIZQT__.TTF", 28, "THICKOUTLINE")
    label:SetPoint("TOP", iconHolder, "BOTTOM", 0, -8)
    label:SetShadowOffset(2, -2)
    label:SetShadowColor(0, 0, 0, 1)
    self.label = label

    local timerText = iconHolder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    timerText:SetPoint("CENTER", iconHolder, "CENTER", 0, 0)
    timerText:SetShadowOffset(1, -1)
    timerText:SetShadowColor(0, 0, 0, 1)
    self.timerText = timerText

    local stackText = iconHolder:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    stackText:SetPoint("BOTTOMRIGHT", iconHolder, "BOTTOMRIGHT", -2, 2)
    stackText:SetShadowOffset(1, -1)
    stackText:SetShadowColor(0, 0, 0, 1)
    self.stackText = stackText

    local subLabel = f:CreateFontString(nil, "OVERLAY")
    subLabel:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    subLabel:SetPoint("TOP", label, "BOTTOM", 0, -3)
    subLabel:SetShadowOffset(1, -1)
    subLabel:SetShadowColor(0, 0, 0, 1)
    subLabel:SetText("")
    self.subLabel = subLabel

    local rangeText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rangeText:SetPoint("TOP", subLabel, "BOTTOM", 0, -2)
    rangeText:SetTextColor(1.0, 0.25, 0.20)
    rangeText:SetText("")
    self.rangeText = rangeText

    local sf = CreateFrame("Frame", nil, UIParent)
    sf:SetAllPoints(UIParent)
    sf:SetFrameStrata("BACKGROUND")
    sf:EnableMouse(false)
    sf:Hide()

    local sfTex = sf:CreateTexture(nil, "BACKGROUND")
    sfTex:SetAllPoints(sf)
    sfTex:SetTexture("Interface\\FullScreenTextures\\LowHealth")
    sfTex:SetBlendMode("ADD")
    self.screenFlash = sf
    self.flashTex = sfTex

    self.frame = f
    self:ApplySettings()
end

function Procs:ApplySettings()
    if not self.frame or not VRKMageDB then return end
    local cfg = VRKMageDB

    self.frame:SetScale(cfg.scale or 1.0)
    if cfg.pos and cfg.pos.point then
        self.frame:ClearAllPoints()
        self.frame:SetPoint(cfg.pos.point, UIParent, cfg.pos.relPoint or cfg.pos.point, cfg.pos.x or 0, cfg.pos.y or 135)
    end
    self.frame:EnableMouse(not cfg.locked)

    local style = cfg.flashStyle or "icon"
    if style == "minimal" then
        self.arcL:Hide()
        self.arcR:Hide()
        self.label:Hide()
        self.subLabel:Hide()
    elseif style == "arcs" then
        self.label:Show()
    else
        self.arcL:Hide()
        self.arcR:Hide()
        self.label:Show()
    end
end

function Procs:TriggerScreenFlash(procDef)
    local cfg = VRKMageDB or {}
    local inCombat = InCombatLockdown and InCombatLockdown()
    local flashAllowed = (cfg.screenPulse ~= false) and (procDef.screenFlash ~= false)
        and (not cfg.screenFlashCombatOnly or inCombat)
    if flashAllowed then
        local fc = procDef.flashColor or { 0.65, 0.30, 1.0 }
        self.flashTex:SetVertexColor(fc[1], fc[2], fc[3], 0.52)
        flashFade = 0.50
        self.hasFlashFade = true
        self.screenFlash:SetAlpha(1)
        self.screenFlash:Show()
    end
    NS.PlaySoundKey(GetProcSound(procDef))
end

local function GetOtherSpellManaCost()
    local checkSpells = { "Arcane Blast", "Frostbolt", "Fireball", "Arcane Intellect" }
    for i = 1, #checkSpells do
        if NS.IsSpellKnownByName(checkSpells[i]) then
            local c = NS.GetSpellManaCost(checkSpells[i])
            if type(c) == "number" then return c end
        end
    end
    return nil
end

local function IsArcaneMissilesGlowingOrFree(buffs)
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, 44401)
        if ok and aura ~= nil then
            return true, NS.Readable(aura.expirationTime), NS.Readable(aura.duration), NS.Readable(aura.icon)
        end
    end

    local _, _, amID = NS.GetSpellInfoSafe("Arcane Missiles")
    local amIDs = { amID, 5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345 }
    local checkOverlay = (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) or IsSpellOverlayed
    if checkOverlay then
        for i = 1, #amIDs do
            local id = amIDs[i]
            if id then
                local ok, lit = pcall(checkOverlay, id)
                if ok and NS.Readable(lit) == true then
                    return true, nil, nil, nil
                end
            end
        end
    end

    if not (buffs and buffs["clearcasting"]) and NS.IsSpellKnownByName("Arcane Missiles") then
        local amCost = NS.GetSpellManaCost("Arcane Missiles")
        if amCost == 0 then
            local otherCost = GetOtherSpellManaCost()
            if type(otherCost) == "number" and otherCost > 0 then
                return true, nil, nil, nil
            end
        end
    end

    return false, nil, nil, nil
end

local function IsClearcastingFree()
    local otherCost = GetOtherSpellManaCost()
    return (otherCost == 0)
end

-- #53 Cached per Evaluate tick (Rotation.lua reuses cachedMBActive!)
function Procs:IsMissileBarrageActive(buffs)
    if self.cachedMBActive ~= nil then
        return self.cachedMBActive
    end
    if self.glowFallbackActive or self.overlayGlows["missilebarrage"] then return true end
    if buffs and buffs["missile barrage"] then return true end
    local active = IsArcaneMissilesGlowingOrFree(buffs or {})
    return active and true or false
end

local function MatchProcDef(def, buffs)
    for buffName, bData in pairs(buffs) do
        local stacksOk = (not def.minStacks) or ((bData and bData.stacks or 0) >= def.minStacks)
        if stacksOk then
            if def.exactNames and def.exactNames[buffName] then
                return bData
            end
            for j = 1, #def.matchNames do
                if string.find(buffName, def.matchNames[j], 1, true) then
                    return bData
                end
            end
        end
    end
    return nil
end

function Procs:Evaluate(buffs)
    local cfg = VRKMageDB or {}
    buffs = buffs or {}
    local activeList = {}
    local seenKeys = {}

    local function PushMatch(def, data)
        if not seenKeys[def.key] then
            seenKeys[def.key] = true
            activeList[#activeList + 1] = { def = def, data = data }
        end
    end

    for i = 1, #PROC_DEFS do
        local def = PROC_DEFS[i]
        if cfg[def.cfgKey] ~= false then
            local bData = MatchProcDef(def, buffs)
            if bData then
                PushMatch(def, bData)
            elseif self.overlayGlows[def.key] then
                PushMatch(def, { icon = def.icon, expire = nil, duration = 0, stacks = 0 })
            end
        end
    end

    -- Fallback checks for Missile Barrage & Clearcasting
    local mbFallback, mbExp, mbDur, mbIcon = IsArcaneMissilesGlowingOrFree(buffs)
    if cfg.procMissileBarrage ~= false and (self.glowFallbackActive or mbFallback) then
        PushMatch(PROC_DEFS[1], { icon = mbIcon or PROC_DEFS[1].icon, expire = mbExp, duration = mbDur or 0, stacks = 0 })
    end
    self.cachedMBActive = seenKeys["missilebarrage"] and true or false

    if cfg.procClearcasting ~= false and not seenKeys["clearcasting"] and IsClearcastingFree() then
        PushMatch(PROC_DEFS[2], { icon = PROC_DEFS[2].icon, expire = nil, duration = 0, stacks = 0 })
    end

    if #activeList == 0 and self.testEndTime > GetTime() then
        PushMatch(PROC_DEFS[1], { icon = PROC_DEFS[1].icon, expire = self.testEndTime, duration = 6, stacks = 0 })
        if cfg.procMultiShow ~= false then
            PushMatch(PROC_DEFS[2], { icon = PROC_DEFS[2].icon, expire = self.testEndTime, duration = 6, stacks = 0 })
        end
    end

    local hasMB = seenKeys["missilebarrage"] == true
    local hasCC = seenKeys["clearcasting"] == true

    if #activeList > 0 then
        local primary = activeList[1]
        local matchedDef = primary.def
        local matchedData = primary.data
        local prevKey = self.activeProc and self.activeProc.key or nil

        self.activeProc = matchedDef
        self.activeExpire = matchedData and matchedData.expire or nil
        self.activeDuration = matchedData and matchedData.duration or 0
        self.activeStacks = matchedData and matchedData.stacks or 0

        local c = GetProcColor(matchedDef)
        local iSize = matchedDef.iconSize or 64
        self.iconHolder:SetSize(iSize, iSize)
        self.border:SetSize(iSize + 10, iSize + 10)
        self.ring:SetSize(iSize + 22, iSize + 22)
        self.icon:SetTexture((matchedData and matchedData.icon) or matchedDef.icon)
        self.glow:SetVertexColor(c[1], c[2], c[3], 0.90)
        self.ring:SetVertexColor(c[1], c[2], c[3], 0.95)
        self.border:SetVertexColor(c[1], c[2], c[3], 1.00)
        self.arcL:SetVertexColor(c[1], c[2], c[3], 0.95)
        self.arcR:SetVertexColor(c[1], c[2], c[3], 0.95)

        -- #32 Circular swipe timer
        if type(self.activeExpire) == "number" and type(self.activeDuration) == "number" and self.activeDuration > 0 and self.activeExpire > GetTime() then
            self.swipe:SetCooldown(self.activeExpire - self.activeDuration, self.activeDuration)
            self.swipe:Show()
        else
            self.swipe:Hide()
        end

        -- #5 Respect flashStyle == "minimal" properly!
        local style = cfg.flashStyle or "icon"
        if style == "arcs" or (matchedDef.forceArcs == true and style ~= "minimal") then
            self.arcL:Show()
            self.arcR:Show()
        else
            self.arcL:Hide()
            self.arcR:Hide()
        end

        if style == "minimal" then
            self.label:Hide()
            self.subLabel:Hide()
        else
            self.label:SetFont("Fonts\\FRIZQT__.TTF", (matchedDef.key == "missilebarrage") and 30 or 24, "THICKOUTLINE")
            self.label:SetText(matchedDef.label)
            self.label:SetTextColor(c[1], c[2], c[3])
            self.label:Show()

            -- #20 Distinct overlap callout when Missile Barrage + Clearcasting are both active
            local subText = matchedDef.subLabel
            local subCol = matchedDef.subColor or { 0.9, 0.9, 0.9 }
            if hasMB and hasCC and matchedDef.key == "missilebarrage" then
                subText = "MB + CLEARCAST! (Save CC for big cast!)"
                subCol = { 0.25, 1.00, 0.72 }
            end
            if subText then
                self.subLabel:SetText(subText)
                self.subLabel:SetTextColor(subCol[1], subCol[2], subCol[3])
                self.subLabel:Show()
            else
                self.subLabel:SetText("")
                self.subLabel:Hide()
            end
        end

        self.stackText:SetText(self.activeStacks > 1 and tostring(self.activeStacks) or "")

        -- #19 Secondary mini-proc slots
        for idx = 1, 2 do
            local slot = secondarySlots[idx]
            local extra = (cfg.procMultiShow ~= false) and activeList[idx + 1] or nil
            if extra then
                local ec = GetProcColor(extra.def)
                slot.tex:SetTexture((extra.data and extra.data.icon) or extra.def.icon)
                slot:SetBackdropBorderColor(ec[1], ec[2], ec[3], 0.95)
                slot.tag:SetText(extra.def.key == "clearcasting" and "CC" or (extra.def.key == "pom" and "PoM" or ""))
                slot.tag:SetTextColor(ec[1], ec[2], ec[3])
                slot:Show()
            else
                slot:Hide()
            end
        end

        if prevKey ~= matchedDef.key or (matchedDef.key == "missilebarrage" and not lastMBState) then
            animTime = 0
            popTime = 0.22
            self.frame:Show()
            self:TriggerScreenFlash(matchedDef)
            if NS.SpecMastery and NS.SpecMastery.OnProcSeen then NS.SpecMastery:OnProcSeen(matchedDef.key) end
        elseif not self.frame:IsShown() then
            self.frame:Show()
        end
    else
        if self.activeProc then
            self.activeProc = nil
            self.activeExpire = nil
            self.activeDuration = 0
            self.activeStacks = 0
            self.swipe:Hide()
            for idx = 1, 2 do secondarySlots[idx]:Hide() end
            self.frame:Hide()
        end
    end
    lastMBState = hasMB
end

function Procs:OnUpdate(elapsed)
    if flashFade > 0 then
        flashFade = flashFade - elapsed
        if flashFade <= 0 then
            flashFade = 0
            self.hasFlashFade = false
            self.screenFlash:Hide()
        else
            self.screenFlash:SetAlpha(flashFade / 0.50)
        end
    end

    if self.testEndTime > 0 and GetTime() >= self.testEndTime then
        self.testEndTime = 0
        if NS.Core then NS.Core:ScanAuras() end
    end

    if not self.activeProc then return end

    animTime = animTime + elapsed
    local speed = self.activeProc.pulseSpeed or 11.0
    local rem = (type(self.activeExpire) == "number" and self.activeExpire > 0) and (self.activeExpire - GetTime()) or 99
    if rem > 0 and rem <= 2.5 then
        speed = speed * 1.45 -- faster urgent pulse before expiry
    end

    local baseGlow = self.activeProc.glowSize or 156
    local wave = 0.5 + 0.5 * math.sin(animTime * speed)
    if self.activeProc.key == "clearcasting" then
        self.frame:SetAlpha(0.76 + 0.24 * wave)
    else
        self.frame:SetAlpha(0.50 + 0.50 * wave)
    end

    -- #21 Elastic pop-in scale + pulsing arcs
    local baseScale = (VRKMageDB and VRKMageDB.scale) or 1.0
    if popTime > 0 then
        popTime = math.max(0, popTime - elapsed)
        local p = popTime / 0.22
        self.frame:SetScale(baseScale * (1.0 + 0.16 * math.sin(p * math.pi)))
    else
        self.frame:SetScale(baseScale)
    end

    local gs = 0.92 + 0.18 * wave
    self.glow:SetSize(baseGlow * gs, baseGlow * gs)
    self.glow:SetAlpha(0.45 + 0.55 * wave)
    self.ring:SetAlpha(0.35 + 0.65 * (1 - wave))

    if self.arcL:IsShown() then
        local aH = 120 + 18 * wave
        local aW = 58 + 10 * wave
        self.arcL:SetSize(aW, aH)
        self.arcR:SetSize(aW, aH)
        self.arcL:SetAlpha(0.60 + 0.40 * wave)
        self.arcR:SetAlpha(0.60 + 0.40 * wave)
    end

    if self.activeProc.spellCheck and UnitExists("target") and UnitCanAttack("player", "target") then
        if not NS.IsSpellInRangeSafe(self.activeProc.spellCheck, "target") then
            self.rangeText:SetText("OUT OF RANGE!")
            self.icon:SetVertexColor(1.0, 0.35, 0.35)
        else
            self.rangeText:SetText("")
            self.icon:SetVertexColor(1, 1, 1)
        end
    else
        self.rangeText:SetText("")
        self.icon:SetVertexColor(1, 1, 1)
    end

    if type(self.activeExpire) == "number" and self.activeExpire > 0 and rem > 0 then
        self.timerText:SetText(string.format("%.1f", rem))
    else
        self.timerText:SetText("")
    end
end
