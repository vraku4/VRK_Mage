local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================================
-- UITheme.lua — Shared Modern Dark-Arcane Flat Design System for VRK_Mage
-- Gives Options, Codex, CharGearPlanner, GearRoadmap, Zygor Tracker & AH Panel
-- the exact same sleek 1px flat glass look + live spec accent theming!
-- ============================================================================
local UI = {}
NS.UITheme = UI

UI.SPEC_ACCENTS = {
    ARCANE = { 0.65, 0.42, 1.00 },
    FIRE   = { 1.00, 0.44, 0.22 },
    FROST  = { 0.30, 0.80, 1.00 },
}

UI.themedFrames = {}

function UI.GetAccent()
    local spec = (NS.GetActiveSpec and NS.GetActiveSpec()) or "ARCANE"
    local c = UI.SPEC_ACCENTS[spec] or UI.SPEC_ACCENTS.ARCANE
    return c[1], c[2], c[3]
end

-- Ensures overlapping floating windows never interleave child frame levels
-- and always rise cleanly above sibling windows on show or click.
function UI.BringToFront(frame)
    if frame and frame.Raise then
        frame:Raise()
    end
end

function UI.EnableWindowStacking(frame)
    if not frame or frame._vrkStackingHooked then return end
    frame._vrkStackingHooked = true
    if frame.SetToplevel then
        frame:SetToplevel(true)
    end
    if frame.HookScript then
        frame:HookScript("OnShow", function(self)
            UI.BringToFront(self)
        end)
        frame:HookScript("OnMouseDown", function(self)
            UI.BringToFront(self)
        end)
    end
end

function UI.SetFlatBorder(frame, br, bg, bb, ba, er, eg, eb, ea)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    frame:SetBackdropColor(br or 0.045, bg or 0.045, bb or 0.085, ba or 0.97)
    frame:SetBackdropBorderColor(er or 0.30, eg or 0.27, eb or 0.50, ea or 0.85)
end

-- Modern flat button (replaces clunky red Blizzard UIPanelButtonTemplate!)
function UI.CreateFlatButton(parent, width, height, text, onClick, isAccent)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width or 100, height or 22)
    local r, g, b = UI.GetAccent()
    if isAccent then
        UI.SetFlatBorder(btn, r * 0.22, g * 0.20, b * 0.26, 0.96, r, g, b, 0.88)
    else
        UI.SetFlatBorder(btn, 0.11, 0.10, 0.19, 0.95, 0.32, 0.29, 0.52, 0.82)
    end
    btn.isAccent = isAccent and true or false
    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER")
    lbl:SetText(text or "")
    lbl:SetWordWrap(false)
    btn.label = lbl

    btn.SetText = function(selfBtn, t)
        if selfBtn.label then selfBtn.label:SetText(t or "") end
    end
    btn.SetActive = function(selfBtn, active)
        selfBtn.isActive = active and true or false
        local ar, ag, ab = UI.GetAccent()
        if selfBtn.isActive then
            selfBtn:SetBackdropColor(ar * 0.30, ag * 0.26, ab * 0.34, 0.98)
            selfBtn:SetBackdropBorderColor(ar, ag, ab, 1.0)
            selfBtn.label:SetTextColor(1, 1, 1)
        elseif selfBtn.isAccent then
            selfBtn:SetBackdropColor(ar * 0.22, ag * 0.20, ab * 0.26, 0.96)
            selfBtn:SetBackdropBorderColor(ar, ag, ab, 0.85)
            selfBtn.label:SetTextColor(1, 0.98, 1)
        else
            selfBtn:SetBackdropColor(0.11, 0.10, 0.19, 0.95)
            selfBtn:SetBackdropBorderColor(0.32, 0.29, 0.52, 0.82)
            selfBtn.label:SetTextColor(0.84, 0.86, 0.94)
        end
    end

    btn:SetScript("OnEnter", function(sb)
        local ar, ag, ab = UI.GetAccent()
        sb:SetBackdropColor(0.18, 0.16, 0.30, 0.98)
        sb:SetBackdropBorderColor(ar, ag, ab, 0.98)
    end)
    btn:SetScript("OnLeave", function(sb)
        sb:SetActive(sb.isActive)
    end)
    if onClick then btn:SetScript("OnClick", onClick) end
    return btn
end

-- Creates a sleek themed window shell with 2px top accent bar, header, close btn, optional footer
function UI.SkinWindow(frame, titleText, subText, opts)
    opts = opts or {}
    UI.EnableWindowStacking(frame)
    local r, g, b = UI.GetAccent()
    UI.SetFlatBorder(frame, 0.045, 0.045, 0.085, 1.0, r, g, b, 0.92)

    local topAccent = frame:CreateTexture(nil, "OVERLAY")
    topAccent:SetHeight(2)
    topAccent:SetPoint("TOPLEFT", 1, -1)
    topAccent:SetPoint("TOPRIGHT", -1, -1)
    topAccent:SetColorTexture(r, g, b, 0.98)
    frame.vrkTopAccent = topAccent

    local hdr = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    hdr:SetHeight(opts.headerH or 44)
    hdr:SetPoint("TOPLEFT", 1, -3)
    hdr:SetPoint("TOPRIGHT", -1, -3)
    hdr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    hdr:SetBackdropColor(0.07, 0.065, 0.13, 1.0)
    local hLine = hdr:CreateTexture(nil, "ARTWORK")
    hLine:SetHeight(1); hLine:SetPoint("BOTTOMLEFT"); hLine:SetPoint("BOTTOMRIGHT")
    hLine:SetColorTexture(0.28, 0.25, 0.48, 0.72)

    local t = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("LEFT", 14, subText and 5 or 0)
    t:SetText(titleText or "")
    frame.vrkTitle = t

    if subText then
        local s = hdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -1)
        s:SetText(subText)
        frame.vrkSubtitle = s
    end

    local close = CreateFrame("Button", nil, hdr, "UIPanelCloseButton")
    close:SetSize(24, 24); close:SetPoint("RIGHT", -6, 0)
    close:SetScript("OnClick", function() frame:Hide() end)
    frame:HookScript("OnShow", function()
        if frame.vrkHeader then frame.vrkHeader:Show() end
    end)
    frame.vrkClose = close
    frame.vrkHeader = hdr

    if opts.footerH then
        local ftr = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        ftr:SetHeight(opts.footerH)
        ftr:SetPoint("BOTTOMLEFT", 1, 1)
        ftr:SetPoint("BOTTOMRIGHT", -1, 1)
        ftr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        ftr:SetBackdropColor(0.06, 0.055, 0.11, 1.0)
        local fLine = ftr:CreateTexture(nil, "ARTWORK")
        fLine:SetHeight(1); fLine:SetPoint("TOPLEFT"); fLine:SetPoint("TOPRIGHT")
        fLine:SetColorTexture(0.28, 0.25, 0.48, 0.72)
        frame.vrkFooter = ftr
    end

    UI.themedFrames[#UI.themedFrames + 1] = frame
    return hdr, frame.vrkFooter
end

-- Adds a modern bottom-right resize grip with min/max bounds + callback
function UI.AddResizeGrip(frame, minW, minH, maxW, maxH, onResizeDone)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(minW, minH, maxW, maxH)
    elseif frame.SetMinResize and frame.SetMaxResize then
        frame:SetMinResize(minW, minH); frame:SetMaxResize(maxW, maxH)
    end
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16); grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        if onResizeDone then onResizeDone() end
    end)
    return grip
end

function UI.RefreshAll()
    local r, g, b = UI.GetAccent()
    for i = 1, #UI.themedFrames do
        local f = UI.themedFrames[i]
        if f and f.SetBackdropBorderColor then
            f:SetBackdropBorderColor(r, g, b, 0.85)
        end
        if f and f.vrkTopAccent then
            f.vrkTopAccent:SetColorTexture(r, g, b, 0.98)
        end
    end
    if NS.ForeverExpansion and NS.ForeverExpansion.ApplyTheme then NS.ForeverExpansion:ApplyTheme() end
    if NS.CharGearPlanner and NS.CharGearPlanner.ApplyTheme then NS.CharGearPlanner:ApplyTheme() end
    if NS.GearRoadmap and NS.GearRoadmap.ApplyTheme then NS.GearRoadmap:ApplyTheme() end
end
