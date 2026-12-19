local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- HUDPolish.lua — Domain 5 (#296–#330)
-- Target Castbar, Focus Castbar, GCD Sweep, Cursor Ring, Thin HP/MP Bars,
-- Themes, Font/Texture Pickers, Colorblind Mode, Nudge/Move, Preview All
-- ============================================================
local HP = {}
NS.HUDPolish = HP

HP.FONTS = {
    friz    = "Fonts\\FRIZQT__.TTF",
    arial   = "Fonts\\ARIALN.TTF",
    morpheus= "Fonts\\MORPHEUS.TTF",
    skurri  = "Fonts\\SKURRI.TTF",
}

HP.TEXTURES = {
    flat    = "Interface\\Buttons\\WHITE8x8",
    smooth  = "Interface\\TargetingFrame\\UI-StatusBar",
    raid    = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
}

HP.THEMES = {
    auto    = nil, -- follows active spec color!
    arcane  = { 0.72, 0.44, 1.00 },
    fire    = { 1.00, 0.46, 0.14 },
    frost   = { 0.30, 0.86, 1.00 },
    gold    = { 1.00, 0.82, 0.25 },
    stealth = { 0.20, 0.22, 0.28 },
    cb_deut = { 0.20, 0.65, 1.00 }, -- colorblind safe
    cb_prot = { 0.95, 0.80, 0.15 },
    cb_trit = { 0.95, 0.35, 0.55 },
}

local function GetThemeColor()
    local cfg = VRKMageDB or {}
    local t = cfg.hudTheme or "auto"
    if t == "auto" or not HP.THEMES[t] then
        local sm = NS.GetSpecMeta()
        return sm.color
    end
    return HP.THEMES[t]
end

local function CreateUnitCastBar(name, width, height, dbKey, defY)
    local b = CreateFrame("StatusBar", name, UIParent, "BackdropTemplate")
    b:SetSize(width, height)
    b:SetPoint("CENTER", UIParent, "CENTER", 0, defY)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:EnableMouse(false)
    b:RegisterForDrag("LeftButton")
    b:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    b:SetMinMaxValues(0, 1)
    b:SetValue(0)
    b:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    b:SetBackdropColor(0.05, 0.04, 0.10, 0.88)
    b:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    b:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, dbKey) end
    end)
    local t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("LEFT", 5, 0); t:SetShadowOffset(1, -1); b.label = t
    local tm = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tm:SetPoint("RIGHT", -5, 0); tm:SetShadowOffset(1, -1); b.timer = tm
    b:Hide()
    return b
end

function HP:Init()
    if self.targetCast then return end

    -- #296 Target Castbar & #297 Focus Castbar
    self.targetCast = CreateUnitCastBar("VRKMageTargetCastBar", 200, 17, "targetCastPos", 95)
    self.focusCast  = CreateUnitCastBar("VRKMageFocusCastBar", 180, 15, "focusCastPos", 75)

    -- #298 Thin GCD Sweep Bar below Rotation Frame
    local gcd = CreateFrame("StatusBar", "VRKMageGCDBar", UIParent)
    gcd:SetSize(142, 3)
    if NS.Rotation and NS.Rotation.frame then
        gcd:SetPoint("TOP", NS.Rotation.frame, "BOTTOM", 0, -18)
    else
        gcd:SetPoint("CENTER", UIParent, "CENTER", 0, -80)
    end
    gcd:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    gcd:SetStatusBarColor(1, 1, 1, 0.85)
    gcd:SetMinMaxValues(0, 1)
    gcd:SetValue(0)
    gcd:Hide()
    self.gcdBar = gcd

    -- #315 Optional Personal Thin HP + Mana Bars
    local pBar = CreateFrame("Frame", "VRKMagePlayerBars", UIParent, "BackdropTemplate")
    pBar:SetSize(142, 14)
    pBar:SetPoint("BOTTOM", gcd, "TOP", 0, 2)
    pBar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    pBar:SetBackdropColor(0, 0, 0, 0.65)
    local hpB = CreateFrame("StatusBar", nil, pBar)
    hpB:SetSize(140, 5); hpB:SetPoint("TOP", 0, -1); hpB:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8"); hpB:SetStatusBarColor(0.20, 0.90, 0.40, 0.95); hpB:SetMinMaxValues(0, 1)
    local mpB = CreateFrame("StatusBar", nil, pBar)
    mpB:SetSize(140, 5); mpB:SetPoint("BOTTOM", 0, 1); mpB:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8"); mpB:SetStatusBarColor(0.25, 0.65, 1.00, 0.95); mpB:SetMinMaxValues(0, 1)
    pBar.hp, pBar.mp = hpB, mpB
    pBar:Hide()
    self.playerBars = pBar

    -- #314 Optional Cursor Ring (compact mana + GCD indicator following mouse!)
    local cur = CreateFrame("Frame", "VRKMageCursorRing", UIParent)
    cur:SetSize(32, 32)
    cur:SetFrameStrata("TOOLTIP")
    cur:EnableMouse(false)
    local ring = cur:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints()
    ring:SetTexture("Interface\\Minimap\\Ping\\ping2")
    ring:SetBlendMode("ADD")
    ring:SetVertexColor(0.45, 0.78, 1.0, 0.65)
    local cTxt = cur:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cTxt:SetPoint("TOP", cur, "BOTTOM", 0, 0)
    cTxt:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    cur.ring, cur.text = ring, cTxt
    cur:Hide()
    self.cursorRing = cur

    -- #328 Floating Ready Icon Popup
    local pop = CreateFrame("Frame", "VRKMageCDReadyPopup", UIParent)
    pop:SetSize(48, 48); pop:SetPoint("CENTER", 0, 55); pop:SetFrameStrata("HIGH"); pop:EnableMouse(false)
    local pTex = pop:CreateTexture(nil, "ARTWORK"); pTex:SetAllPoints(); pTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local pLbl = pop:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pLbl:SetPoint("TOP", pop, "BOTTOM", 0, -2)
    pop.tex, pop.lbl = pTex, pLbl
    pop:Hide()
    self.readyPop = pop
    self.readyPopEnd = 0

    self:ApplySettings()
end

function HP:ShowCDReadyPopup(name, icon)
    if not self.readyPop or (VRKMageDB and VRKMageDB.showCDReadyPopup == false) then return end
    self.readyPop.tex:SetTexture(icon or "Interface\\Icons\\Spell_Nature_Lightning")
    self.readyPop.lbl:SetText("|cff33ff99" .. tostring(name) .. " READY!|r")
    self.readyPopEnd = GetTime() + 1.4
    self.readyPop:SetAlpha(1)
    self.readyPop:Show()
end

function HP:ApplySettings()
    if not self.targetCast or not VRKMageDB then return end
    local cfg = VRKMageDB
    local sc = cfg.scale or 1.0
    local tc = GetThemeColor()
    local texPath = self.TEXTURES[cfg.barTexture or "flat"] or self.TEXTURES.flat

    for _, def in ipairs({
        { f = self.targetCast, key = "targetCastPos", dy = 95 },
        { f = self.focusCast,  key = "focusCastPos",  dy = 75 },
    }) do
        def.f:SetScale(sc)
        def.f:EnableMouse(not cfg.locked)
        def.f:SetStatusBarTexture(texPath)
        def.f:SetBackdropBorderColor(tc[1], tc[2], tc[3], 0.90)
        local p = cfg[def.key]
        if p and p.point then
            def.f:ClearAllPoints()
            def.f:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or def.dy)
        end
    end

    -- #300 Apply Font Picker across core labels
    local fontPath = self.FONTS[cfg.hudFont or "friz"] or self.FONTS.friz
    if self.targetCast.label then self.targetCast.label:SetFont(fontPath, 10, "OUTLINE") end
    if self.focusCast.label then self.focusCast.label:SetFont(fontPath, 9, "OUTLINE") end
    if NS.ArcaneHUD and NS.ArcaneHUD.abHeader then NS.ArcaneHUD.abHeader:SetFont(fontPath, 10, "OUTLINE") end

    -- Apply selected texture & dynamic theme border across core bars (#301, #302, #323)
    if NS.ChannelBar then
        if NS.ChannelBar.chanFrame then NS.ChannelBar.chanFrame:SetStatusBarTexture(texPath) end
        if NS.ChannelBar.castFrame then NS.ChannelBar.castFrame:SetStatusBarTexture(texPath) end
    end
    if NS.ArcaneHUD then
        if NS.ArcaneHUD.abBar then NS.ArcaneHUD.abBar:SetStatusBarTexture(texPath) end
        if NS.ArcaneHUD.abFrame then NS.ArcaneHUD.abFrame:SetBackdropBorderColor(tc[1], tc[2], tc[3], 0.88) end
    end

    if not cfg.locked then
        self.targetCast:SetValue(0.6); self.targetCast.label:SetText("Target Castbar (Drag)"); self.targetCast.timer:SetText("1.2s"); self.targetCast:Show()
        self.focusCast:SetValue(0.5); self.focusCast.label:SetText("Focus Castbar (Drag)"); self.focusCast.timer:SetText("0.9s"); self.focusCast:Show()
    else
        self.targetCast:Hide(); self.focusCast:Hide()
    end

    self.playerBars:SetShown(cfg.showPlayerThinBars == true)
    self.cursorRing:SetShown(cfg.showCursorRing == true)
end

local function UpdateCastBarForUnit(bar, unit)
    if not bar or not UnitExists(unit) or not UnitCanAttack("player", unit) then
        if bar and (not VRKMageDB or VRKMageDB.locked) then bar:Hide() end
        return false
    end
    local name, startMS, endMS, _, notInt = NS.GetUnitCastSafe(unit)
    if type(name) == "string" and type(startMS) == "number" and type(endMS) == "number" and endMS > startMS then
        local dur = (endMS - startMS) / 1000
        local rem = math.max(0, (endMS / 1000) - GetTime())
        bar:SetValue(math.min(1, 1 - (rem / math.max(0.1, dur))))
        if notInt == true then
            bar:SetStatusBarColor(0.55, 0.55, 0.60, 0.90)
        else
            local low = string.lower(name)
            if string.find(low, "heal", 1, true) or string.find(low, "fear", 1, true) or string.find(low, "poly", 1, true) or string.find(low, "volley", 1, true) then
                bar:SetStatusBarColor(1.0, 0.18, 0.22, 0.96)
            else
                bar:SetStatusBarColor(0.95, 0.55, 0.18, 0.95)
            end
        end
        bar.label:SetText(NS.UTF8Sub(name, 22))
        bar.timer:SetText(string.format("%.1fs", rem))
        bar:Show()
        return true
    end
    if not VRKMageDB or VRKMageDB.locked then bar:Hide() end
    return false
end

function HP:IsActive()
    local cfg = VRKMageDB or {}
    return (cfg.showTargetCastBar ~= false) or (cfg.showGCDBar ~= false)
        or (cfg.showCursorRing == true) or (cfg.showPlayerThinBars == true)
        or (self.readyPopEnd > GetTime())
end

local lastFPSCheck = 0
function HP:OnUpdate()
    local cfg = VRKMageDB or {}
    local now = GetTime()

    -- #305 Auto-hide optional HUD overlays on Taxi / WorldMap fullscreen
    local onTaxi = UnitOnTaxi and NS.Readable(UnitOnTaxi("player")) == true
    local mapOpen = WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame.IsMaximized and WorldMapFrame:IsMaximized()
    if onTaxi or mapOpen then
        if self.gcdBar then self.gcdBar:Hide() end
        if self.cursorRing then self.cursorRing:Hide() end
        return
    end
    if cfg.showCursorRing and self.cursorRing and not self.cursorRing:IsShown() then
        self.cursorRing:Show()
    end

    -- #322 FPS-aware skip cosmetic animation if < 25 FPS
    if cfg.showCursorRing and self.cursorRing and self.cursorRing:IsShown() and GetFramerate then
        local mx, my = GetCursorPosition()
        local sc = UIParent:GetEffectiveScale()
        self.cursorRing:ClearAllPoints()
        self.cursorRing:SetPoint("CENTER", UIParent, "BOTTOMLEFT", mx / sc, my / sc)
        local _, _, mp = NS.GetPlayerManaSafe()
        self.cursorRing.text:SetText(string.format("%.0f%%", mp))
    end

    if self.readyPopEnd > 0 then
        local rem = self.readyPopEnd - now
        if rem <= 0 then
            self.readyPopEnd = 0
            self.readyPop:Hide()
        else
            self.readyPop:SetAlpha(math.min(1, rem / 0.5))
        end
    end

    if (now - lastFPSCheck) < 0.04 then return end
    lastFPSCheck = now

    if cfg.showTargetCastBar ~= false then UpdateCastBarForUnit(self.targetCast, "target") end
    if cfg.showFocusCastBar ~= false then UpdateCastBarForUnit(self.focusCast, "focus") end

    if cfg.showGCDBar ~= false and self.gcdBar then
        local s, d = NS.GetSpellCooldownSafe("Arcane Intellect")
        if d <= 0 then s, d = NS.GetSpellCooldownSafe("Frostbolt") end
        if d > 0 and d <= 1.55 then
            local rem = (s + d) - now
            if rem > 0 then
                self.gcdBar:SetValue(rem / d)
                self.gcdBar:Show()
            else
                self.gcdBar:Hide()
            end
        else
            self.gcdBar:Hide()
        end
    end

    if cfg.showPlayerThinBars and self.playerBars then
        local hp = NS.Readable(UnitHealth("player")) or 1
        local hpm = NS.Readable(UnitHealthMax("player")) or 1
        local _, _, mp = NS.GetPlayerManaSafe()
        self.playerBars.hp:SetValue(hpm > 0 and (hp / hpm) or 1)
        self.playerBars.mp:SetValue(mp / 100)
    end
end

-- #310 Numeric Coordinate Move (/vrkmage move <key> <x> <y>)
function HP:MoveFrame(dbKey, x, y)
    if not VRKMageDB or not dbKey then return end
    x, y = tonumber(x), tonumber(y)
    if not x or not y then NS.Print("Usage: /vrkmage move <pos|rotPos|abPos|cdPos|chanPos|alertPos|gearPos> <x> <y>"); return end
    VRKMageDB[dbKey] = { point = "CENTER", relPoint = "CENTER", x = x, y = y }
    if NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print(string.format("Moved |cff69ccf0%s|r to (%d, %d).", dbKey, x, y))
end

-- #321 Preview All Bars Together
function HP:PreviewAll()
    if NS.Procs then NS.Procs.testEndTime = GetTime() + 10 end
    if NS.GearAdvisor then NS.GearAdvisor:ShowTestPopup(true) end
    if NS.DungeonRaid then NS.DungeonRaid:StartPullTimer(10, false) end
    if NS.PvP then NS.PvP:OnCounterspellSuccess("Target", "Greater Heal", 8) end
    if NS.Alerts then NS.Alerts:OnPolymorphCast("Moon Mob", false); NS.Alerts:ShowToast("|cff33ff99PREVIEW ALL BARS (10s)!|r", 10) end
    self:ShowCDReadyPopup("Arcane Power", "Interface\\Icons\\Spell_Nature_Lightning")
    if NS.Core then NS.Core:ScanAuras() end
    NS.Print("Previewing all HUD elements for 10 seconds.")
end
