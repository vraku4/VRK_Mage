local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local CB = {}
NS.ChannelBar = CB

-- ============================================================
-- 1. Anti-Clip Channel Bar (AM / Evocation / Blizzard) + Pushback + Tick Flash (#11, #23, #24, #29)
-- 2. Multi-Bar Burst Window Trackers (#26, #27)
-- 3. Optional Mini Player Castbar + Latency Safe-Zone + Pre-Queue Marker (#28)
-- ============================================================
local chanActive = false
local chanStart = 0
local chanEnd = 0
local chanName = ""
local chanTicks = 5
local chanLastTickIdx = 0
local tickFlashFade = 0
local tickMarks = {}

local castActive = false
local castStart = 0
local castEnd = 0
local castName = ""

local BURST_DEFS = {
    { key = "arcane power",     label = "ARCANE POWER",   color = { 0.85, 0.42, 1.00 } },
    { key = "combustion",       label = "COMBUSTION",     color = { 1.00, 0.48, 0.14 } },
    { key = "icy veins",        label = "ICY VEINS",      color = { 0.35, 0.90, 1.00 } },
    { key = "presence of mind", label = "PoM",            color = { 0.55, 0.95, 1.00 } },
    { key = "power infusion",   label = "POWER INFUSION", color = { 1.00, 0.88, 0.25 } },
    { key = "bloodlust",        label = "BLOODLUST",      color = { 1.00, 0.32, 0.25 } },
    { key = "heroism",          label = "HEROISM",        color = { 0.25, 0.65, 1.00 } },
    { key = "arcane wrath",     label = "ARCANE WRATH",   color = { 0.72, 0.52, 1.00 } },
    { key = "ephemeral power",  label = "TOEP TRINKET",   color = { 1.00, 0.75, 0.22 } },
    { key = "arcane potency",   label = "ZHC TRINKET",    color = { 1.00, 0.68, 0.25 } },
    { key = "mind quickening",  label = "MQG HASTE",      color = { 0.45, 1.00, 0.75 } },
    { key = "burst of knowledge", label = "BURST OF KNOW",color = { 0.85, 0.65, 1.00 } },
}

local MAX_BURST_BARS = 4
local burstBars = {}
local activeBursts = {}

local function LayoutTickMarks(bar, count)
    local w = bar:GetWidth()
    for i = 1, 8 do
        local m = tickMarks[i]
        if i < count then
            local x = (w / count) * i
            m:ClearAllPoints()
            m:SetPoint("TOP", bar, "TOPLEFT", x, 0)
            m:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, 0)
            m:Show()
        else
            m:Hide()
        end
    end
end

local function DetectAMTickCount(dur)
    -- Classic / Forever Arcane Missiles: R1=3 ticks (3s), R2=4 ticks (4s), R3+=5 ticks (5s or faster with MB)
    local rank = NS.GetSpellRankSafe("Arcane Missiles")
    if rank == 1 then return 3 end
    if rank == 2 then return 4 end
    if rank >= 3 then return 5 end
    if dur <= 3.15 then return 3 end
    if dur <= 4.15 then return 4 end
    return 5
end

local function SizeSafeZone(tex, barWidth, dur, isChannel)
    local latencySec = 0.12
    if GetNetStats then
        local okN, _, _, _, worldMS = pcall(GetNetStats)
        worldMS = okN and NS.Readable(worldMS) or nil
        if type(worldMS) == "number" and worldMS > 0 then
            latencySec = math.max(0.08, math.min(0.45, (worldMS / 1000) + 0.05))
        end
    end
    local safeFrac = math.min(0.35, latencySec / math.max(0.5, dur))
    tex:SetWidth(math.max(8, barWidth * safeFrac))
    tex:ClearAllPoints()
    if isChannel then
        tex:SetPoint("TOPLEFT", tex:GetParent(), "TOPLEFT", 2, -2)
        tex:SetPoint("BOTTOMLEFT", tex:GetParent(), "BOTTOMLEFT", 2, 2)
    else
        tex:SetPoint("TOPRIGHT", tex:GetParent(), "TOPRIGHT", -2, -2)
        tex:SetPoint("BOTTOMRIGHT", tex:GetParent(), "BOTTOMRIGHT", -2, 2)
    end
end

function CB:IsActive()
    return chanActive or castActive or (#activeBursts > 0) or (tickFlashFade > 0)
end

function CB:Init()
    if self.chanFrame then return end

    -- Anti-Clip Channel Bar
    local f = CreateFrame("StatusBar", "VRKMageChannelBar", UIParent, "BackdropTemplate")
    f:SetSize(200, 18)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -182)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    f:SetStatusBarColor(0.75, 0.42, 1.00, 0.95)
    f:SetMinMaxValues(0, 1)
    f:SetValue(0)
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropColor(0.05, 0.04, 0.10, 0.88)
    f:SetBackdropBorderColor(0.65, 0.42, 0.98, 0.92)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "chanPos") end
    end)

    local safeZone = f:CreateTexture(nil, "OVERLAY")
    safeZone:SetColorTexture(0.20, 1.00, 0.45, 0.42)
    self.safeZone = safeZone

    -- #24 Tick flash overlay
    local flash = f:CreateTexture(nil, "OVERLAY")
    flash:SetAllPoints()
    flash:SetColorTexture(1, 1, 1, 0)
    self.tickFlash = flash

    for i = 1, 8 do
        local m = f:CreateTexture(nil, "OVERLAY")
        m:SetWidth(2)
        m:SetColorTexture(1, 1, 1, 0.65)
        m:Hide()
        tickMarks[i] = m
    end

    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", f, "LEFT", 6, 0)
    txt:SetShadowOffset(1, -1)
    self.chanText = txt

    local timerTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timerTxt:SetPoint("RIGHT", f, "RIGHT", -6, 0)
    timerTxt:SetShadowOffset(1, -1)
    self.chanTimer = timerTxt

    f:Hide()
    self.chanFrame = f

    -- #26 & #27 Independently movable Multi-Bar Burst Window Container
    local bHolder = CreateFrame("Frame", "VRKMageBurstBar", UIParent, "BackdropTemplate")
    bHolder:SetSize(200, 18)
    bHolder:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
    bHolder:SetFrameStrata("MEDIUM")
    bHolder:SetClampedToScreen(true)
    bHolder:SetMovable(true)
    bHolder:EnableMouse(false)
    bHolder:RegisterForDrag("LeftButton")
    bHolder:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 6,
        insets   = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    bHolder:SetBackdropColor(0, 0, 0, 0)
    bHolder:SetBackdropBorderColor(0, 0, 0, 0)
    bHolder:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    bHolder:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "burstPos") end
    end)

    for i = 1, MAX_BURST_BARS do
        local b = CreateFrame("StatusBar", nil, bHolder, "BackdropTemplate")
        b:SetSize(200, 15)
        b:SetPoint("BOTTOM", bHolder, "BOTTOM", 0, (i - 1) * 17)
        b:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        b:SetMinMaxValues(0, 1)
        b:SetValue(0)
        b:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 6,
            insets   = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        b:SetBackdropColor(0.08, 0.05, 0.02, 0.88)
        local bTxt = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        bTxt:SetPoint("LEFT", b, "LEFT", 5, 0)
        bTxt:SetShadowOffset(1, -1)
        b.label = bTxt
        local bTim = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bTim:SetPoint("RIGHT", b, "RIGHT", -5, 0)
        bTim:SetShadowOffset(1, -1)
        b.timer = bTim
        b:Hide()
        burstBars[i] = b
    end
    bHolder:Hide()
    self.burstFrame = bHolder

    -- #28 Optional Mini Player Castbar + Pre-Queue Latency Safe-Zone
    local cb = CreateFrame("StatusBar", "VRKMageCastBar", UIParent, "BackdropTemplate")
    cb:SetSize(200, 16)
    cb:SetPoint("CENTER", UIParent, "CENTER", 0, -205)
    cb:SetFrameStrata("MEDIUM")
    cb:SetClampedToScreen(true)
    cb:SetMovable(true)
    cb:EnableMouse(false)
    cb:RegisterForDrag("LeftButton")
    cb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    cb:SetStatusBarColor(0.45, 0.72, 1.00, 0.95)
    cb:SetMinMaxValues(0, 1)
    cb:SetValue(0)
    cb:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    cb:SetBackdropColor(0.04, 0.05, 0.10, 0.88)
    cb:SetBackdropBorderColor(0.42, 0.70, 1.00, 0.90)
    cb:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    cb:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "castPos") end
    end)

    local cSafe = cb:CreateTexture(nil, "OVERLAY")
    cSafe:SetColorTexture(0.20, 1.00, 0.45, 0.45)
    self.castSafeZone = cSafe

    local cTxt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cTxt:SetPoint("LEFT", cb, "LEFT", 5, 0)
    cTxt:SetShadowOffset(1, -1)
    self.castText = cTxt

    local cTim = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cTim:SetPoint("RIGHT", cb, "RIGHT", -5, 0)
    cTim:SetShadowOffset(1, -1)
    self.castTimer = cTim
    cb:Hide()
    self.castFrame = cb

    self:ApplySettings()
end

function CB:ApplySettings()
    if not self.chanFrame or not VRKMageDB then return end
    local cfg = VRKMageDB
    local sc = cfg.scale or 1.0

    self.chanFrame:SetScale(sc)
    self.chanFrame:EnableMouse(not cfg.locked)
    if cfg.chanPos and cfg.chanPos.point then
        self.chanFrame:ClearAllPoints()
        self.chanFrame:SetPoint(cfg.chanPos.point, UIParent, cfg.chanPos.relPoint or cfg.chanPos.point, cfg.chanPos.x or 0, cfg.chanPos.y or -182)
    end

    if self.burstFrame then
        self.burstFrame:SetScale(sc)
        self.burstFrame:EnableMouse(not cfg.locked)
        if cfg.burstPos and cfg.burstPos.point then
            self.burstFrame:ClearAllPoints()
            self.burstFrame:SetPoint(cfg.burstPos.point, UIParent, cfg.burstPos.relPoint or cfg.burstPos.point, cfg.burstPos.x or 0, cfg.burstPos.y or -160)
        end
    end

    if self.castFrame then
        self.castFrame:SetScale(sc)
        self.castFrame:EnableMouse(not cfg.locked)
        if cfg.castPos and cfg.castPos.point then
            self.castFrame:ClearAllPoints()
            self.castFrame:SetPoint(cfg.castPos.point, UIParent, cfg.castPos.relPoint or cfg.castPos.point, cfg.castPos.x or 0, cfg.castPos.y or -205)
        end
    end

    if not cfg.locked then
        LayoutTickMarks(self.chanFrame, 5)
        self.chanFrame:SetValue(0.65)
        self.chanText:SetText("Anti-Clip Bar (Drag)")
        self.chanTimer:SetText("1.6s")
        self.chanFrame:Show()

        burstBars[1]:SetStatusBarColor(0.85, 0.42, 1.00, 0.95)
        burstBars[1]:SetBackdropBorderColor(0.85, 0.42, 1.00, 1.0)
        burstBars[1].label:SetText("Burst Bars (Drag)")
        burstBars[1].timer:SetText("12.0s")
        burstBars[1]:SetValue(0.8)
        burstBars[1]:Show()
        self.burstFrame:Show()

        if cfg.showCastBar then
            self.castFrame:SetValue(0.6)
            self.castText:SetText("Castbar (Drag)")
            self.castTimer:SetText("0.8s")
            self.castFrame:Show()
        else
            self.castFrame:Hide()
        end
    else
        if not chanActive then self.chanFrame:Hide() end
        if #activeBursts == 0 then self.burstFrame:Hide(); burstBars[1]:Hide() end
        if not castActive then self.castFrame:Hide() end
    end
end

function CB:OnCastStart()
    if not self.castFrame or not (VRKMageDB and VRKMageDB.showCastBar) or not UnitCastingInfo then return end
    local ok, name, _, _, startMS, endMS = pcall(UnitCastingInfo, "player")
    if not ok then return end
    name, startMS, endMS = NS.Readable(name), NS.Readable(startMS), NS.Readable(endMS)
    if type(name) ~= "string" or type(startMS) ~= "number" or type(endMS) ~= "number" or endMS <= startMS then return end
    castActive = true
    castName = name
    castStart = startMS / 1000
    castEnd = endMS / 1000
    SizeSafeZone(self.castSafeZone, self.castFrame:GetWidth(), castEnd - castStart, false)
    self.castText:SetText(name)
    self.castFrame:Show()
end

function CB:OnCastStop()
    castActive = false
    if self.castFrame and (not VRKMageDB or VRKMageDB.locked) then
        self.castFrame:Hide()
    end
end

local function SyncChannelTimes()
    if not UnitChannelInfo then return false end
    local ok, name, _, _, startMS, endMS = pcall(UnitChannelInfo, "player")
    if not ok then return false end
    name, startMS, endMS = NS.Readable(name), NS.Readable(startMS), NS.Readable(endMS)
    if type(name) ~= "string" or type(startMS) ~= "number" or type(endMS) ~= "number" or endMS <= startMS then
        return false
    end
    chanName = name
    chanStart = startMS / 1000
    chanEnd = endMS / 1000
    return true
end

function CB:OnChannelStart()
    if not self.chanFrame then return end
    if VRKMageDB and VRKMageDB.showChannelBar == false then return end
    if not SyncChannelTimes() then return end

    local low = string.lower(chanName)
    local isAM = string.find(low, "arcane missiles", 1, true) ~= nil
    local isEvo = string.find(low, "evocation", 1, true) ~= nil
    local isBlizz = string.find(low, "blizzard", 1, true) ~= nil
    if not (isAM or isEvo or isBlizz) then return end

    chanActive = true
    chanLastTickIdx = 0
    local dur = chanEnd - chanStart

    if isAM then
        chanTicks = DetectAMTickCount(dur)
        self.chanFrame:SetStatusBarColor(0.82, 0.42, 1.00, 0.95)
        self.chanFrame:SetBackdropBorderColor(0.85, 0.45, 1.00, 0.95)
    elseif isEvo then
        chanTicks = 4
        self.chanFrame:SetStatusBarColor(0.25, 0.85, 1.00, 0.95)
        self.chanFrame:SetBackdropBorderColor(0.30, 0.85, 1.00, 0.95)
    else
        chanTicks = 8
        self.chanFrame:SetStatusBarColor(0.35, 0.78, 1.00, 0.95)
        self.chanFrame:SetBackdropBorderColor(0.35, 0.80, 1.00, 0.95)
    end

    LayoutTickMarks(self.chanFrame, chanTicks)
    SizeSafeZone(self.safeZone, self.chanFrame:GetWidth(), dur, true)
    local mbHold = isAM and NS.Procs and NS.Procs:IsMissileBarrageActive()
    self.chanText:SetText(mbHold and (chanName .. " (HOLD!)") or chanName)
    self.chanFrame:Show()
end

-- #23 Spell pushback updates channel timing cleanly
function CB:OnChannelUpdate()
    if not chanActive then return end
    if SyncChannelTimes() then
        SizeSafeZone(self.safeZone, self.chanFrame:GetWidth(), math.max(0.5, chanEnd - chanStart), true)
    end
end

function CB:OnChannelStop()
    if chanActive and chanEnd > 0 then
        local rem = chanEnd - GetTime()
        if rem > 0.35 and string.find(string.lower(chanName), "arcane missiles", 1, true) then
            if NS.Rotation and NS.Rotation.RecordClippedChannel then
                NS.Rotation:RecordClippedChannel()
            end
        end
    end
    chanActive = false
    if self.chanFrame and (not VRKMageDB or VRKMageDB.locked) then
        self.chanFrame:Hide()
    end
end

-- #26 Multi-bar Burst Trackers (up to 4 simultaneous active buffs!)
function CB:UpdateBurstBar(buffs)
    if not self.burstFrame then return end
    if VRKMageDB and VRKMageDB.showBurstBar == false then
        wipe(activeBursts)
        self.burstFrame:Hide()
        return
    end
    wipe(activeBursts)
    local now = GetTime()
    if buffs then
        for i = 1, #BURST_DEFS do
            if #activeBursts >= MAX_BURST_BARS then break end
            local def = BURST_DEFS[i]
            local b = buffs[def.key]
            if b and type(b.expire) == "number" and b.expire > now then
                activeBursts[#activeBursts + 1] = {
                    label  = def.label,
                    color  = def.color,
                    expire = b.expire,
                    dur    = (type(b.duration) == "number" and b.duration > 0) and b.duration or 15,
                }
            end
        end
    end
    if #activeBursts == 0 then
        for i = 1, MAX_BURST_BARS do burstBars[i]:Hide() end
        if not VRKMageDB or VRKMageDB.locked then
            self.burstFrame:Hide()
        end
    else
        for i = 1, MAX_BURST_BARS do
            local bar = burstBars[i]
            local d = activeBursts[i]
            if d then
                local c = d.color
                bar:SetStatusBarColor(c[1], c[2], c[3], 0.95)
                bar:SetBackdropBorderColor(c[1], c[2], c[3], 1.0)
                bar.label:SetText(d.label)
                bar:Show()
            else
                bar:Hide()
            end
        end
        self.burstFrame:Show()
    end
end

function CB:OnUpdate()
    local now = GetTime()

    if tickFlashFade > 0 then
        tickFlashFade = math.max(0, tickFlashFade - 0.03)
        self.tickFlash:SetColorTexture(1, 1, 1, tickFlashFade)
    end

    if chanActive and self.chanFrame and self.chanFrame:IsShown() then
        local dur = math.max(0.1, chanEnd - chanStart)
        local rem = math.max(0, chanEnd - now)
        local elapsed = dur - rem
        local frac = rem / dur
        self.chanFrame:SetValue(frac)

        -- #24 Tick counter & flash
        local curTick = math.min(chanTicks, math.floor((elapsed / dur) * chanTicks))
        if curTick > chanLastTickIdx then
            chanLastTickIdx = curTick
            tickFlashFade = 0.28
        end

        -- #1266 Evocation Early-Cancel Marker (>=92% mana)
        local isEvo = string.find(string.lower(chanName or ""), "evocation", 1, true) ~= nil
        local _, _, evoMP = NS.GetPlayerManaSafe()
        if isEvo and (evoMP or 0) >= 92 then
            self.chanTimer:SetText("|cff33ff99CANCEL! " .. math.floor(evoMP) .. "%|r")
        elseif rem <= 0.25 then
            self.chanTimer:SetText("|cff22ff66CAST!|r")
        else
            self.chanTimer:SetText(string.format("%d/%d %.1fs", curTick, chanTicks, rem))
        end
        if rem <= 0 then
            self:OnChannelStop()
        end
    end

    if castActive and self.castFrame and self.castFrame:IsShown() then
        local dur = math.max(0.1, castEnd - castStart)
        local rem = math.max(0, castEnd - now)
        self.castFrame:SetValue(math.min(1, 1 - (rem / dur)))
        -- #1263 Latency Safe-Zone MS display
        local msTag = ""
        if GetNetStats then
            local okN, _, _, _, wms = pcall(GetNetStats)
            wms = okN and NS.Readable(wms) or nil
            if type(wms) == "number" and wms > 0 then msTag = string.format(" [%dms]", wms) end
        end
        if rem <= 0.25 then
            self.castTimer:SetText("|cff22ff66QUEUE!|r" .. msTag)
        else
            self.castTimer:SetText(string.format("%.1fs%s", rem, msTag))
        end
        if rem <= 0 then
            self:OnCastStop()
        end
    end

    if #activeBursts > 0 and self.burstFrame and self.burstFrame:IsShown() then
        local alive = 0
        for i = 1, #activeBursts do
            local d = activeBursts[i]
            local rem = d.expire - now
            if rem > 0 then
                alive = alive + 1
                burstBars[i]:SetValue(math.min(1, rem / d.dur))
                burstBars[i].timer:SetText(string.format("%.1fs", rem))
            else
                burstBars[i]:Hide()
            end
        end
        if alive == 0 then
            wipe(activeBursts)
            if not VRKMageDB or VRKMageDB.locked then
                self.burstFrame:Hide()
            end
        end
    end
end
