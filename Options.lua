local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local Options = {}
NS.Options = Options

-- Modern Dark-Arcane RESIZABLE Sidebar Control Center
-- Drag bottom-right corner to resize (660x440 .. 1180x820).
-- Layout auto-reflows dynamically (2->3 checkbox cols, 2->3->4 button cols,
-- live slider & header widths, exact scroll heights, saved in VRKMageDB!).

local SPEC_ACCENTS = {
    ARCANE = { 0.65, 0.42, 1.00 },
    FIRE   = { 1.00, 0.44, 0.22 },
    FROST  = { 0.30, 0.80, 1.00 },
}

local function GetAccent()
    local spec = (NS.GetActiveSpec and NS.GetActiveSpec()) or "ARCANE"
    local c = SPEC_ACCENTS[spec] or SPEC_ACCENTS.ARCANE
    return c[1], c[2], c[3]
end

local function ApplyAll()
    if NS.Core then NS.Core:ApplyAllSettings() end
end

local function SetFlatBorder(frame, br, bg, bb, ba, er, eg, eb, ea)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    frame:SetBackdropColor(br or 0.06, bg or 0.06, bb or 0.10, ba or 0.96)
    frame:SetBackdropBorderColor(er or 0.25, eg or 0.23, eb or 0.38, ea or 0.85)
end

local function CreateSectionHeader(parent, text)
    local h = CreateFrame("Frame", nil, parent)
    h:SetSize(536, 20)
    local lbl = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl:SetPoint("LEFT", 0, 1)
    lbl:SetText(text)
    lbl:SetTextColor(0.76, 0.82, 1.00)
    local line = h:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    line:SetColorTexture(0.35, 0.32, 0.58, 0.55)
    return h
end

local function CreateCheckbox(parent, label, tip, key, postFn)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetWidth(220)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    text:SetText(label)
    cb.labelText = text
    cb.cfgKey = key
    cb.searchText = string.lower((label or "") .. " " .. (tip or ""))
    cb:SetScript("OnClick", function(selfBtn)
        if not VRKMageDB or not key then return end
        VRKMageDB[key] = selfBtn:GetChecked() and true or false
        if postFn then postFn(VRKMageDB[key]) end
    end)
    if tip and tip ~= "" then
        cb:SetScript("OnEnter", function(selfBtn)
            GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
            GameTooltip:AddLine(label, 1, 0.85, 0.25)
            GameTooltip:AddLine(tip, 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return cb
end

local function CreateCleanSlider(parent, label, minVal, maxVal, step, formatFn, key, postFn)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(534, 38)
    holder.cfgKey = key
    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(label)
    local valText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    slider:SetPoint("TOPRIGHT", valText, "BOTTOMRIGHT", 0, -6)
    slider:SetHeight(12)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    SetFlatBorder(slider, 0.10, 0.09, 0.18, 0.95, 0.35, 0.30, 0.58, 0.85)
    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(14, 16)
    thumb:SetColorTexture(0.65, 0.45, 1.0, 1)
    slider:SetThumbTexture(thumb)
    holder.thumb = thumb
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / step + 0.5) * step
        valText:SetText(formatFn(value))
        if VRKMageDB and key and not holder.suppress then
            VRKMageDB[key] = value
            if postFn then postFn(value) end
        end
    end)
    holder.SetValueSafe = function(_, v)
        holder.suppress = true
        slider:SetValue(v)
        valText:SetText(formatFn(v))
        holder.suppress = false
    end
    return holder
end

local function CreateCycleButton(parent, getter, cycler, formatter, postFn)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(140, 24)
    btn:SetScript("OnClick", function()
        local nxt = cycler(getter())
        if postFn then postFn(nxt) end
        Options:Refresh()
    end)
    btn.RefreshLabel = function(selfBtn)
        selfBtn:SetText(formatter(getter()))
    end
    return btn
end

local function CreateFlatActionBtn(parent, width, height, text, onClick, accent)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    SetFlatBorder(btn, 0.12, 0.11, 0.21, 0.95, 0.34, 0.30, 0.55, 0.85)
    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER")
    lbl:SetText(text)
    btn.label = lbl
    btn:SetScript("OnEnter", function(sb)
        local r, g, b = GetAccent()
        sb:SetBackdropColor(0.18, 0.16, 0.30, 0.98)
        sb:SetBackdropBorderColor(r, g, b, 0.95)
    end)
    btn:SetScript("OnLeave", function(sb)
        if accent then
            local r, g, b = GetAccent()
            sb:SetBackdropColor(r * 0.22, g * 0.22, b * 0.26, 0.95)
            sb:SetBackdropBorderColor(r, g, b, 0.85)
        else
            sb:SetBackdropColor(0.12, 0.11, 0.21, 0.95)
            sb:SetBackdropBorderColor(0.34, 0.30, 0.55, 0.85)
        end
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

-- Responsive block builders (registered in self.pageBlocks[tabIdx])
function Options:AddHeader(tabIdx, text)
    local content = self.scrollContents[tabIdx]
    local h = CreateSectionHeader(content, text)
    self.pageBlocks[tabIdx][#self.pageBlocks[tabIdx] + 1] = { kind = "header", frame = h }
end

function Options:AddChecks(tabIdx, defs)
    local content = self.scrollContents[tabIdx]
    local items = {}
    for i = 1, #defs do
        local d = defs[i]
        local cb = CreateCheckbox(content, d[1], d[2], d[3], d[4])
        cb.tabKey = tabIdx
        items[#items + 1] = cb
        self.allCheckboxes[#self.allCheckboxes + 1] = cb
    end
    self.pageBlocks[tabIdx][#self.pageBlocks[tabIdx] + 1] = { kind = "checks", items = items }
end

function Options:AddSlider(tabIdx, label, minVal, maxVal, step, formatFn, key, postFn)
    local content = self.scrollContents[tabIdx]
    local sl = CreateCleanSlider(content, label, minVal, maxVal, step, formatFn, key, postFn)
    self.allSliders[#self.allSliders + 1] = sl
    self.pageBlocks[tabIdx][#self.pageBlocks[tabIdx] + 1] = { kind = "slider", frame = sl }
end

function Options:AddButtons(tabIdx, defs, btnH)
    local content = self.scrollContents[tabIdx]
    local items = {}
    for i = 1, #defs do
        local d = defs[i]
        local b
        if d.isCycle then
            b = CreateCycleButton(content, d.getter, d.cycler, d.formatter, d.postFn)
            self.cycleButtons[#self.cycleButtons + 1] = b
        else
            b = CreateFlatActionBtn(content, 160, btnH or 24, d[1], d[2], d[3])
        end
        items[#items + 1] = b
    end
    self.pageBlocks[tabIdx][#self.pageBlocks[tabIdx] + 1] = { kind = "buttons", items = items, h = btnH or 24 }
end

-- Auto-reflow a single page to match live content width `cw`!
function Options:ReflowPage(tabIdx, cw)
    local content = self.scrollContents[tabIdx]
    local blocks = self.pageBlocks[tabIdx]
    if not content or not blocks then return end

    local padX = 12
    local innerW = math.max(360, cw - padX * 2)
    content:SetWidth(cw)

    local y = -8
    local checkCols = (innerW >= 740) and 3 or 2
    local checkColW = math.floor(innerW / checkCols)

    for bIdx = 1, #blocks do
        local blk = blocks[bIdx]
        if blk.kind == "header" then
            if bIdx > 1 then y = y - 6 end
            blk.frame:SetWidth(innerW)
            blk.frame:ClearAllPoints()
            blk.frame:SetPoint("TOPLEFT", content, "TOPLEFT", padX, y)
            y = y - 26
        elseif blk.kind == "checks" then
            local items = blk.items
            for i = 1, #items do
                local cb = items[i]
                local col = (i - 1) % checkCols
                local row = math.floor((i - 1) / checkCols)
                cb:ClearAllPoints()
                cb:SetPoint("TOPLEFT", content, "TOPLEFT", padX + col * checkColW, y - row * 24)
                cb.labelText:SetWidth(math.max(100, checkColW - 32))
            end
            y = y - (math.ceil(#items / checkCols) * 24) - 8
        elseif blk.kind == "slider" then
            blk.frame:SetWidth(innerW)
            blk.frame:ClearAllPoints()
            blk.frame:SetPoint("TOPLEFT", content, "TOPLEFT", padX, y - 2)
            y = y - 46
        elseif blk.kind == "buttons" then
            local items = blk.items
            local gapX, gapY = 8, 6
            local btnCols = (innerW >= 740) and 4 or ((innerW >= 460) and 3 or 2)
            -- Don't stretch a 2-button row awkwardly into 4 tiny columns
            if #items < btnCols then btnCols = math.max(1, #items) end
            local btnW = math.floor((innerW - (btnCols - 1) * gapX) / btnCols)
            local btnH = blk.h or 24
            for i = 1, #items do
                local btn = items[i]
                local col = (i - 1) % btnCols
                local row = math.floor((i - 1) / btnCols)
                btn:SetSize(btnW, btnH)
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", content, "TOPLEFT", padX + col * (btnW + gapX), y - 2 - row * (btnH + gapY))
            end
            y = y - (math.ceil(#items / btnCols) * (btnH + gapY)) - 6
        end
    end

    content:SetHeight(math.max(120, math.abs(y) + 20))
end

function Options:ReflowLayout()
    if not self.frame then return end
    local fw = self.frame:GetWidth() or 780
    -- Dynamic header search box scaling when narrow
    if self.searchBox then
        local sw = math.max(110, math.min(220, fw - 520))
        self.searchBox:SetWidth(sw)
    end
    -- Content area width inside scrollframe: frame - sidebar(162) - margins(22) - scrollbar(32)
    local cw = math.max(400, fw - 162 - 22 - 34)
    for i = 1, 10 do
        self:ReflowPage(i, cw)
    end
    -- Footer buttons evenly distributed
    if self.footerButtons and self.footer then
        local footW = (self.footer:GetWidth() or fw) - 28
        local gap = 10
        local count = #self.footerButtons
        local bw = math.max(96, math.min(180, math.floor((footW - (count - 1) * gap) / count)))
        for i = 1, count do
            local fb = self.footerButtons[i]
            fb:SetWidth(bw)
            fb:ClearAllPoints()
            if i == count then
                fb:SetPoint("RIGHT", self.footer, "RIGHT", -14, 0)
            else
                fb:SetPoint("LEFT", self.footer, "LEFT", 14 + (i - 1) * (bw + gap), 0)
            end
        end
    end
end

function Options:SelectTab(idx)
    self.activeTab = idx
    local r, g, b = GetAccent()
    for i = 1, #self.pages do
        local active = (i == idx)
        self.pages[i]:SetShown(active)
        local tb = self.tabButtons[i]
        if active then
            tb:SetBackdropColor(r * 0.24, g * 0.22, b * 0.28, 0.96)
            tb:SetBackdropBorderColor(r, g, b, 0.90)
            tb.label:SetTextColor(1.0, 0.98, 1.0)
            tb.accentBar:SetColorTexture(r, g, b, 1.0)
            tb.accentBar:Show()
        else
            tb:SetBackdropColor(0.08, 0.08, 0.14, 0.65)
            tb:SetBackdropBorderColor(0.20, 0.19, 0.30, 0.45)
            tb.label:SetTextColor(0.74, 0.76, 0.86)
            tb.accentBar:Hide()
        end
    end
end

function Options:ApplySpecTheme()
    if not self.frame then return end
    local r, g, b = GetAccent()
    self.frame:SetBackdropBorderColor(r, g, b, 0.85)
    if self.topAccent then self.topAccent:SetColorTexture(r, g, b, 0.95) end
    for i = 1, #self.allSliders do
        if self.allSliders[i].thumb then self.allSliders[i].thumb:SetColorTexture(r, g, b, 1) end
    end
    if self.specPills then
        local cur = (VRKMageDB and VRKMageDB.specOverride) or "AUTO"
        for mode, btn in pairs(self.specPills) do
            local active = (cur == mode)
            if active then
                btn:SetBackdropColor(r * 0.32, g * 0.28, b * 0.36, 0.98)
                btn:SetBackdropBorderColor(r, g, b, 1.0)
                btn.label:SetTextColor(1, 1, 1)
            else
                btn:SetBackdropColor(0.09, 0.09, 0.15, 0.90)
                btn:SetBackdropBorderColor(0.26, 0.24, 0.40, 0.70)
                btn.label:SetTextColor(0.72, 0.74, 0.84)
            end
        end
    end
    if self.activeTab then self:SelectTab(self.activeTab) end
end

function Options:Init()
    if self.frame then return end

    local initW = (VRKMageDB and tonumber(VRKMageDB.optionsW)) or 780
    local initH = (VRKMageDB and tonumber(VRKMageDB.optionsH)) or 560
    initW = math.max(660, math.min(1180, initW))
    initH = math.max(440, math.min(820, initH))

    local f = CreateFrame("Frame", "VRKMageOptionsFrame", UIParent, "BackdropTemplate")
    f:SetSize(initW, initH)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    if NS.UITheme and NS.UITheme.EnableWindowStacking then
        NS.UITheme.EnableWindowStacking(f)
    elseif f.SetToplevel then
        f:SetToplevel(true)
    end
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(660, 440, 1180, 820)
    elseif f.SetMinResize and f.SetMaxResize then
        f:SetMinResize(660, 440); f:SetMaxResize(1180, 820)
    end
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    SetFlatBorder(f, 0.045, 0.045, 0.085, 1.0, 0.55, 0.42, 0.95, 0.92)
    if UISpecialFrames then
        local exists = false
        for i = 1, #UISpecialFrames do if UISpecialFrames[i] == "VRKMageOptionsFrame" then exists = true; break end end
        if not exists then table.insert(UISpecialFrames, "VRKMageOptionsFrame") end
    end

    -- Top Spec Accent Line
    local topAccent = f:CreateTexture(nil, "OVERLAY")
    topAccent:SetHeight(2); topAccent:SetPoint("TOPLEFT", 1, -1); topAccent:SetPoint("TOPRIGHT", -1, -1)
    topAccent:SetColorTexture(0.65, 0.42, 1.00, 0.95)
    self.topAccent = topAccent

    -- Header Bar
    local hdr = CreateFrame("Frame", nil, f, "BackdropTemplate")
    hdr:SetHeight(48); hdr:SetPoint("TOPLEFT", 1, -3); hdr:SetPoint("TOPRIGHT", -1, -3)
    hdr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    hdr:SetBackdropColor(0.07, 0.065, 0.13, 1.0)
    local hdrLine = hdr:CreateTexture(nil, "ARTWORK")
    hdrLine:SetHeight(1); hdrLine:SetPoint("BOTTOMLEFT"); hdrLine:SetPoint("BOTTOMRIGHT"); hdrLine:SetColorTexture(0.28, 0.25, 0.48, 0.70)

    local title = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", 16, 4); title:SetText("|cff69ccf0VRK|r |cffff80ffMage|r")
    local sub = hdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -1); sub:SetText("WoW Forever Suite v" .. NS.GetAddonVersion())
    self.memLbl = sub

    local close = CreateFrame("Button", nil, hdr, "UIPanelCloseButton")
    close:SetSize(26, 26); close:SetPoint("RIGHT", -6, 0)
    close:SetScript("OnClick", function() f:Hide() end)
    f:HookScript("OnShow", function() if hdr then hdr:Show() end end)

    -- Segmented 4-Pill Spec Switcher
    self.specPills = {}
    local specModes = { { "AUTO", "Auto", 46 }, { "ARCANE", "Arcane", 58 }, { "FIRE", "Fire", 44 }, { "FROST", "Frost", 48 } }
    local sx = 165
    for i = 1, #specModes do
        local sm = specModes[i]
        local b = CreateFrame("Button", nil, hdr, "BackdropTemplate")
        b:SetSize(sm[3], 24); b:SetPoint("LEFT", sx, 0)
        SetFlatBorder(b, 0.09, 0.09, 0.15, 0.90, 0.26, 0.24, 0.40, 0.70)
        local l = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        l:SetPoint("CENTER"); l:SetText(sm[2]); b.label = l
        b:SetScript("OnClick", function()
            if VRKMageDB then VRKMageDB.specOverride = sm[1] end
            if NS.Core then NS.Core:OnSpecChanged(false) end
            Options:Refresh()
        end)
        self.specPills[sm[1]] = b
        sx = sx + sm[3] + 4
    end

    -- Global Search Box + Match Count Badge
    local search = CreateFrame("EditBox", nil, hdr, "BackdropTemplate")
    search:SetSize(190, 24); search:SetPoint("RIGHT", close, "LEFT", -8, 0); search:SetAutoFocus(false)
    search:SetFontObject(GameFontHighlightSmall); search:SetTextInsets(8, 36, 2, 2)
    SetFlatBorder(search, 0.04, 0.04, 0.08, 0.95, 0.35, 0.30, 0.58, 0.85)
    local sHint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sHint:SetPoint("LEFT", 8, 0); sHint:SetText("Search...")
    local sBadge = search:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sBadge:SetPoint("RIGHT", -6, 0); sBadge:SetText("")
    search:SetScript("OnEscapePressed", function(sb) sb:ClearFocus() end)
    self.searchBox = search

    self.allCheckboxes, self.allSliders, self.cycleButtons, self.pageBlocks = {}, {}, {}, {}

    search:SetScript("OnTextChanged", function(sb)
        local q = string.lower(sb:GetText() or "")
        sHint:SetShown(q == "")
        local hits, firstHitTab = 0, nil
        for i = 1, #self.allCheckboxes do
            local cb = self.allCheckboxes[i]
            local match = (q == "") or (string.find(cb.searchText, q, 1, true) ~= nil)
            cb:SetAlpha(match and 1.0 or 0.20)
            if q ~= "" and match then
                hits = hits + 1
                if not firstHitTab and cb.tabKey then firstHitTab = cb.tabKey end
            end
        end
        if q == "" then
            sBadge:SetText("")
        else
            sBadge:SetText(hits > 0 and ("|cff33ff99" .. hits .. "|r") or "|cffff55550|r")
            if firstHitTab and firstHitTab ~= self.activeTab then self:SelectTab(firstHitTab) end
        end
    end)

    -- LEFT SIDEBAR (162px)
    local side = CreateFrame("Frame", nil, f, "BackdropTemplate")
    side:SetWidth(162); side:SetPoint("TOPLEFT", 1, -51); side:SetPoint("BOTTOMLEFT", 1, 41)
    side:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    side:SetBackdropColor(0.055, 0.052, 0.10, 1.0)
    local sideLine = side:CreateTexture(nil, "ARTWORK")
    sideLine:SetWidth(1); sideLine:SetPoint("TOPRIGHT"); sideLine:SetPoint("BOTTOMRIGHT"); sideLine:SetColorTexture(0.26, 0.24, 0.44, 0.65)

    local navLayout = {
        { header = "GEAR & GUIDES" },
        { idx = 5,  label = "Gear & AH" },
        { header = "COMBAT" },
        { idx = 1,  label = "Procs" },
        { idx = 2,  label = "Rotation" },
        { idx = 3,  label = "HUD & Bars" },
        { idx = 4,  label = "Alerts" },
        { idx = 6,  label = "Group & PvP" },
        { header = "SPEC PROFILES" },
        { idx = 7,  label = "Arcane" },
        { idx = 8,  label = "Fire" },
        { idx = 9,  label = "Frost" },
        { header = "SYSTEM" },
        { idx = 10, label = "Dev & Theme" },
    }

    self.tabButtons, self.pages, self.scrollContents = {}, {}, {}
    for i = 1, 10 do
        local page = CreateFrame("Frame", nil, f, "BackdropTemplate")
        page:SetPoint("TOPLEFT", side, "TOPRIGHT", 10, -10)
        page:SetPoint("BOTTOMRIGHT", -12, 48)
        SetFlatBorder(page, 0.065, 0.060, 0.12, 0.80, 0.26, 0.23, 0.46, 0.65)

        local sf = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 6, -8); sf:SetPoint("BOTTOMRIGHT", -24, 8)
        local content = CreateFrame("Frame", nil, sf)
        content:SetSize(560, 800)
        sf:SetScrollChild(content)

        page:Hide()
        self.pages[i] = page
        self.scrollContents[i] = content
        self.pageBlocks[i] = {}
    end

    local ny = -10
    for i = 1, #navLayout do
        local item = navLayout[i]
        if item.header then
            local h = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            h:SetPoint("TOPLEFT", 12, ny); h:SetText(item.header)
            ny = ny - 15
        else
            local tb = CreateFrame("Button", nil, side, "BackdropTemplate")
            tb:SetSize(142, 22); tb:SetPoint("TOPLEFT", 10, ny)
            SetFlatBorder(tb, 0.08, 0.08, 0.14, 0.65, 0.20, 0.19, 0.30, 0.45)
            local accent = tb:CreateTexture(nil, "OVERLAY")
            accent:SetSize(3, 20); accent:SetPoint("LEFT", 1, 0); accent:Hide()
            tb.accentBar = accent
            local lbl = tb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("LEFT", 10, 0); lbl:SetText(item.label); tb.label = lbl
            local pIdx = item.idx
            tb:SetScript("OnClick", function() Options:SelectTab(pIdx) end)
            self.tabButtons[pIdx] = tb
            ny = ny - 24
        end
    end

    -- Pinned Quick-Launch Dock
    local dockLine = side:CreateTexture(nil, "ARTWORK")
    dockLine:SetHeight(1); dockLine:SetPoint("BOTTOMLEFT", 10, 114); dockLine:SetPoint("BOTTOMRIGHT", -10, 114); dockLine:SetColorTexture(0.32, 0.28, 0.55, 0.65)
    local dockHdr = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dockHdr:SetPoint("BOTTOMLEFT", 12, 99); dockHdr:SetText("QUICK LAUNCH")
    local dockItems = {
        { "Gear Planner (3D)", function() if NS.CharGearPlanner then NS.CharGearPlanner:Toggle() end end, true },
        { "Forever Codex",     function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex() end end, false },
        { "Zygor Tracker",     function() if NS.GearRoadmap then NS.GearRoadmap:ToggleZygorTracker() end end, false },
        { "Status Pill",       function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:ToggleStatusPill() end end, false },
    }
    for i = 1, #dockItems do
        local d = dockItems[i]
        local db = CreateFlatActionBtn(side, 142, 20, d[1], d[2], d[3])
        db:SetPoint("BOTTOMLEFT", 10, 74 - (i - 1) * 22)
    end

    -- ========================================================================
    -- TAB 1: Procs
    -- ========================================================================
    self:AddHeader(1, "PROC ALERTS & FLASHES")
    self:AddChecks(1, {
        { "Missile Barrage (AM!)",  "Urgent flash when AM is free & fast",       "procMissileBarrage" },
        { "Clearcasting Flash",     "Emerald calm glow on Clearcasting",         "procClearcasting" },
        { "Presence of Mind",       "Flash when PoM is active",                  "procPoM" },
        { "Fire / Frost Procs",     "Hot Streak, Heating Up, FoF, Brain Freeze", "procFireFrost" },
        { "Multi-Proc Side Icons",  "Show secondary overlapping procs",          "procMultiShow" },
        { "Screen-edge pulse",      "Vignette edge flash on major procs",        "screenPulse" },
        { "Screen flash combat only","Avoid screen flash when testing/OOC",      "screenFlashCombatOnly" },
    })
    self:AddHeader(1, "STYLE & AUDIO")
    self:AddButtons(1, {
        { isCycle = true,
          getter = function() return VRKMageDB.flashStyle or "icon" end,
          cycler = function(v) return (v == "icon" and "arcs") or (v == "arcs" and "minimal") or "icon" end,
          formatter = function(v) return "Style: " .. ({ icon = "Icon + Text", arcs = "Spell Arcs", minimal = "Minimal (No Text)" })[v] end,
          postFn = function(v) VRKMageDB.flashStyle = v; ApplyAll() end },
        { isCycle = true,
          getter = function() return VRKMageDB.soundKey or "arcane" end,
          cycler = function(cur)
              for i = 1, #NS.SOUNDS do if NS.SOUNDS[i].key == cur then return NS.SOUNDS[(i % #NS.SOUNDS) + 1].key end end
              return "arcane"
          end,
          formatter = function(cur)
              for i = 1, #NS.SOUNDS do if NS.SOUNDS[i].key == cur then return "Sound: " .. NS.SOUNDS[i].label end end
              return "Sound: Arcane"
          end,
          postFn = function(v) VRKMageDB.soundKey = v; NS.PlaySoundKey(v) end },
    }, 24)

    -- ========================================================================
    -- TAB 2: Rotation
    -- ========================================================================
    self:AddHeader(2, "ROTATION ENGINE")
    self:AddButtons(2, {
        { isCycle = true,
          getter = function() return (VRKMageDB and VRKMageDB.showRotation ~= false) and true or false end,
          cycler = function(v) return not v end,
          formatter = function(v) return v and "Rotation: |cff33ff99ON|r" or "Rotation: |cffff6644OFF|r" end,
          postFn = function(v)
              if VRKMageDB then VRKMageDB.showRotation = v end
              if NS.Rotation then NS.Rotation:ApplySettings() end
              ApplyAll()
              NS.Print("Rotation helper: " .. (v and "|cff33ff99ON|r" or "|cffff6644OFF|r"))
          end },
        { isCycle = true,
          getter = function() return not (VRKMageDB and VRKMageDB.rotLocked == true) end,
          cycler = function(v) return not v end,
          formatter = function(v) return v and "Lock Rotation" or "Unlock Rotation" end,
          postFn = function(v)
              if NS.Rotation and NS.Rotation.SetUnlocked then
                  NS.Rotation:SetUnlocked(v)
              elseif VRKMageDB then
                  VRKMageDB.rotLocked = not v
                  VRKMageDB.rotUnlocked = v
                  ApplyAll()
              end
          end },
        { "Reset Rot Pos", function()
              if NS.Rotation and NS.Rotation.ResetPos then NS.Rotation:ResetPos() end
          end },
    }, 24)
    self:AddChecks(2, {
        { "Rotation (NOW + NEXT)",  "Enable smart rotation advisor",             "showRotation", ApplyAll },
        { "Rotation combat-only",   "Hide rotation out of combat",               "combatOnlyRot", ApplyAll },
        { "Auto-AoE Mode",          "Auto switch ST->AoE on pack size",          "rotAutoAoE", ApplyAll },
        { "3-Icon Queue (+THEN)",   "Show 3rd predicted GCD icon",               "rotShowThird", ApplyAll },
        { "Downrank Tips (R1)",     "Suggest R1 Blizzard/AE/FB when low mana",   "rotDownrankTips" },
        { "Hold DPS on CC Target",  "Stop suggesting casts on sheep/sap target", "rotHoldOnCC" },
        { "Post-Combat Coach",      "Log fight summary & proc usage",            "rotCoach" },
        { "Spell History Strip",    "Last 4 casts strip",                        "showHistoryStrip", ApplyAll },
    })
    self:AddHeader(2, "THRESHOLDS")
    self:AddSlider(2, "Conserve Max Arcane Blast Stacks", 1, 4, 1, function(v) return string.format("%d stacks", v) end, "rotConserveStacks", ApplyAll)
    self:AddSlider(2, "Auto-AoE Enemy Threshold", 2, 6, 1, function(v) return string.format("%d+ mobs", v) end, "rotAoEThreshold")

    -- ========================================================================
    -- TAB 3: HUD & Bars
    -- ========================================================================
    self:AddHeader(3, "HUD MODULES & BARS")
    self:AddChecks(3, {
        { "Spec Resource HUD",      "AB stacks / Heating Up / FoF pips",         "showArcaneBlast", ApplyAll },
        { "5SR & 2s Mana Ticker",   "Five-Second Rule + regen spark bar",        "show5SRBar", ApplyAll },
        { "Anti-Clip Channel Bar",  "AM / Evocation / Blizzard safe-zone",       "showChannelBar", ApplyAll },
        { "Multi-Bar Burst Trackers","AP / Combust / IV / PI / Lust / Trinkets", "showBurstBar", ApplyAll },
        { "Mini Player Castbar",    "Compact castbar with pre-queue safe zone",  "showCastBar", ApplyAll },
        { "Core Cooldown Strip",    "Major Mage cooldown icons",                 "showCooldownStrip", ApplyAll },
        { "CD strip combat-only",   "Hide CD strip OOC",                         "combatOnlyCD", ApplyAll },
        { "Extra Utility CDs",      "Add Nova, CoC, Fire Blast, Wards, Spellsteal","cdShowExtra", ApplyAll },
        { "Item & Trinket CDs",     "Gem, Mana Pot, HS, Sapper, LIP, T13/T14",   "cdShowItems", ApplyAll },
        { "Racial Cooldowns",       "Auto-track racial CDs if known",            "cdShowRacials", ApplyAll },
        { "Ready Flash + Chime",    "Flash border when major CDs return",        "cdReadyFlash" },
        { "CD Icon-Only Mode",      "Hide CD strip border & background",         "cdIconOnly", ApplyAll },
        { "Sort Ready CDs First",   "Put ready abilities on the left",           "cdSortReadyFirst" },
        { "Teleport & Portal Bar",  "Collapsible portal bar + runes + Hearth",   "showPortalBar", ApplyAll },
        { "Portal Auto-Collapse",   "Collapse flyout after clicking",            "portalAutoCollapse" },
        { "Live Range Badge",       "Shows target distance tier below rotation", "showRangeBadge", ApplyAll },
        { "Pull Timer Bar",         "DBM / BigWigs / /vrkmage pull countdown",   "showPullBar", ApplyAll },
        { "Frost Nova Root Bar",    "Independent Nova root duration tracker",    "showNovaBar", ApplyAll },
        { "Comprehend Scroll Btn",  "WoW Forever scroll deciphering button",     "showScrollBtn", ApplyAll },
        { "OOC Auto-Fade (35%)",    "Smoothly fade HUD when out of combat",      "oocFade", ApplyAll },
    })
    self:AddHeader(3, "BAR LAYOUTS")
    self:AddButtons(3, {
        { isCycle = true,
          getter = function() return VRKMageDB.cdLayout or "horizontal" end,
          cycler = function(v) return (v == "horizontal" and "vertical") or (v == "vertical" and "grid") or "horizontal" end,
          formatter = function(v) return "CD Layout: " .. v end,
          postFn = function(v) VRKMageDB.cdLayout = v; ApplyAll() end },
        { isCycle = true,
          getter = function() return VRKMageDB.portalLayout or "vertical" end,
          cycler = function(v) return (v == "vertical" and "horizontal") or (v == "horizontal" and "grid") or "vertical" end,
          formatter = function(v) return "Portals: " .. v end,
          postFn = function(v) VRKMageDB.portalLayout = v; if NS.PortalBar then NS.PortalBar:Rebuild() end end },
        { isCycle = true,
          getter = function() return VRKMageDB.scrollShowMode or "scrolls" end,
          cycler = function(v) return (v == "scrolls" and "cities") or (v == "cities" and "always") or "scrolls" end,
          formatter = function(v) return "Scrolls: " .. v end,
          postFn = function(v) VRKMageDB.scrollShowMode = v; if NS.ScrollHelper then NS.ScrollHelper:Refresh() end end },
    }, 24)

    -- ========================================================================
    -- TAB 4: Alerts
    -- ========================================================================
    self:AddHeader(4, "COMBAT & SURVIVAL ALERTS")
    self:AddChecks(4, {
        { "Missing Armor / Int",    "Buff checks & <3m expiring alerts",         "alertBuffs" },
        { "Low Mana / Gem / Evo",   "Alert on low mana threshold in combat",     "alertMana" },
        { "Counterspell Interrupt", "Kick alert for target & focus casts",       "alertInterrupt" },
        { "Ice Block / Slow Fall",  "Survival defensives & Cold Snap combo",     "alertDefensives" },
        { "Polymorph Timer/Break",  "Sheep bar + early break warning",           "alertPoly" },
        { "Decurse Alert",          "Warn when you have a Curse",                "alertDecurse" },
        { "Wand Finish (<15%)",     "Save mana on dying trash",                  "alertWand" },
        { "Full Mana Drink Chime",  "Ping when mana reaches 98% drinking",       "alertDrinkDone" },
        { "OOC Gem/Water/Reagent",  "Durability, wand, gem, water, reagent tips","alertOOC" },
        { "Party 'water' Toast",    "Filtered water/food request notifications", "alertPartyWater" },
        { "Threat / Aggro Danger",  "Warn at high aggro in party/raid",          "alertThreat" },
        { "Healer Low Mana",        "Warn when group healer is <22% mana",       "alertHealerMana" },
        { "Tank Pull Grace",        "Wait 2.5s before AoE until tank aggro",     "alertTankPullGrace" },
        { "Boss Final Burn (<20%)", "Spend all CDs once-per-boss alert",         "alertBossFinalBurn" },
        { "Weapon Oil Reminder",    "Wizard/Mana oil OOC in group",              "alertOilReminder" },
        { "Underwater Drown Guard", "Warn below 20% breath remaining",           "alertDrown" },
        { "Dazed Alert",            "Remind Blink/Frost Nova when dazed",        "alertDazed" },
        { "Low HP Heartbeat",       "Audio warning under 25% HP",                "alertHeartbeat" },
    })
    self:AddHeader(4, "MANA THRESHOLD")
    self:AddSlider(4, "Low Mana Alert Threshold", 10, 60, 5, function(v) return string.format("%d%%", v) end, "lowManaPct")

    -- ========================================================================
    -- TAB 5: Gear & AH (DEFAULT TAB!)
    -- ========================================================================
    self:AddHeader(5, "GEAR ADVISOR & AUCTION HOUSE")
    self:AddChecks(5, {
        { "Gear Tooltips & Arrows", "Upgrade scores & bag arrows",               "gearTooltips", ApplyAll },
        { "Dungeon NEED Banner",    "Loot roll upgrade & unique guard",          "gearLootRoll", ApplyAll },
        { "Upgrade Loot Popup",     "1-click Equip popup on upgrade drop",       "gearPopup" },
        { "Off-Spec Hints & Arrows","Purple arrow & tooltip for other specs",    "gearOffSpec", ApplyAll },
        { "Merchant Upgrade Arrows","Green arrow on vendor gear upgrades",       "gearMerchantArrows" },
        { "Character Sheet Score",  "Total VRK score on PaperDoll frame",        "gearCharScore" },
        { "Ignore Enchants Compare","Skip enchant green line when scoring",      "gearIgnoreEnchants", ApplyAll },
        { "AH Upgrade Advisor",     "Highlight & list AH upgrades within budget","gearAHScanEnabled", function() if NS.GearAdvisor then NS.GearAdvisor:RefreshAHUI() end end },
        { "AH: Only Current Level", "Only suggest AH items you can equip now",   "gearAHOnlyUsableLevel", function() if NS.GearAdvisor then NS.GearAdvisor:ScanAuctionHouse(false) end end },
    })
    self:AddSlider(5, "AH Max Upgrade Budget (Silver)", 10, 1000, 10, function(v)
        if v >= 100 then
            local g, s = math.floor(v / 100), v % 100
            return s > 0 and string.format("%dg %ds", g, s) or string.format("%dg", g)
        end
        return string.format("%ds", v)
    end, "gearAHMaxSilver", function(v)
        if VRKMageDB then VRKMageDB.gearAHMaxPrice = v * 100 end
        if NS.GearAdvisor then NS.GearAdvisor:RefreshAHUI() end
    end)

    self:AddHeader(5, "INTERACTIVE WINDOWS (1-CLICK)")
    self:AddButtons(5, {
        { "Character Gear Planner", function() if NS.CharGearPlanner then NS.CharGearPlanner:Toggle() end end, true },
        { "AH Pro Suite (5 Tabs)",  function() if NS.AHSuitePro then NS.AHSuitePro:Toggle() end end, true },
        { "AH Quick Sell (Zygor)",  function() if NS.AHQuickSell then NS.AHQuickSell:Toggle() end end, true },
        { "AH Market Tools (ROI)",  function() if NS.AHMarketTools then NS.AHMarketTools:Toggle() end end, true },
        { "AH Dock: Left / Right",  function()
            if VRKMageDB then
                VRKMageDB.ahDockLeft = not VRKMageDB.ahDockLeft
                NS.Print("AH panels docked on: |cffffd233" .. (VRKMageDB.ahDockLeft and "LEFT" or "RIGHT") .. "|r")
                if NS.GearAdvisor and NS.GearAdvisor.ahPanel then NS.GearAdvisor:InitAHPanel() end
                if NS.AHQuickSell and NS.AHQuickSell.frame then NS.AHQuickSell:OnAuctionHouseEvent("AUCTION_HOUSE_SHOW") end
            end
        end },
        { "Zygor Step Tracker",     function() if NS.GearRoadmap then NS.GearRoadmap:ToggleZygorTracker() end end, true },
        { "Gear Roadmap (1-60)",    function() if NS.GearRoadmap then NS.GearRoadmap:Toggle() end end },
        { "Forever Codex (7 Tabs)", function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex() end end },
        { "Toggle Status Pill",     function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:ToggleStatusPill() end end },
        { "Test Upgrade Popup",     function() if NS.GearAdvisor then NS.GearAdvisor:ShowTestPopup() end end },
    }, 26)

    self:AddHeader(5, "AUDITS & QUICK GUIDES")
    self:AddButtons(5, {
        { "Codex: BiS List",     function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex("BIS") end end },
        { "Codex: Enchants",     function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex("ENCH") end end },
        { "Codex: Raid Bosses",  function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex("BOSS") end end },
        { "Codex: Macros",       function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex("MACRO") end end },
        { "Codex: PvP Cards",    function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex("PVP") end end },
        { "Codex: Leveling",     function() if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex("LVL") end end },
        { "Gear & Hit Audit",    function() if NS.GearAdvisor then NS.GearAdvisor:PrintGearAudit() end end },
        { "Consumables Audit",   function() if NS.GearAdvisor then NS.GearAdvisor:PrintConsumablesAudit() end end },
        { "Pre-Pull Oil/Elixir", function() if NS.GearAdvisor then NS.GearAdvisor:CheckPullBuffs(nil, true) end end },
        { "Boss Prot Check",     function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:CheckBossProtForZone(true) end end },
        { "Show AH Upgrades",    function() if NS.GearAdvisor then NS.GearAdvisor:PrintAHUpgrades() end end },
        { "Rescan Open AH",      function() if NS.GearAdvisor then NS.GearAdvisor:ScanAuctionHouse(true) end end },
        { "AH Spec Guide",       function() if NS.GearAdvisor then NS.GearAdvisor:PrintAHSpecGuide() end end },
        { "Print Wishlist / BiS",function() if NS.GearAdvisor then NS.GearAdvisor:PrintWishlist() end end },
        { "Arcane Stack Math",   function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:PrintArcaneMath() end end },
        { "Burst Macro Check",   function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:CheckBurstMacro() end end },
        { "Rune vs Mana Pot",    function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:PrintRuneVsPotAdvisor() end end },
        { "Consumable Cost",     function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:PrintConsumableCost(false) end end },
    }, 23)

    -- ========================================================================
    -- TAB 6: Group & PvP
    -- ========================================================================
    self:AddHeader(6, "GROUP, AUTOMATION & MINIMAP")
    self:AddChecks(6, {
        { "Party/Raid Decurse Bar", "1-click Remove Lesser Curse bar",           "showDecurseBar", ApplyAll },
        { "Raid Mode (8 slots)",    "Expand decurse bar to 8 slots in raid",     "decurseRaidMode", ApplyAll },
        { "Announce Interrupts",    "Chat announce real Counterspell kicks",     "announceKick" },
        { "Announce Sheep Target",  "Chat announce sheep mark on pull",          "announceSheep" },
        { "Announce Portals",       "Chat announce when opening a portal",       "announcePortal" },
        { "Enemy Buff/Spellsteal",  "Immune/Reflect/Ground & Spellsteal alerts", "alertEnemyBuffs" },
        { "Ready Check Audit",      "Audit buffs, gem, mana, reagents, party AI","alertReadyAudit" },
        { "Auto-Accept Summon",     "Accept summon OOC automatically",           "autoAcceptSummon" },
        { "Filter Error Spam",      "Hide 'spell not ready yet' spam",           "filterErrors" },
        { "Auto-Quest (Shift off)", "Fast accept & single-reward turn-in",       "autoQuest" },
        { "Auto-Buy Reagents",      "Refill runes/powder/feathers at vendor",    "autoBuyReagents" },
        { "Auto-Repair at Vendor",  "Auto-repair gear (guild fallback)",         "autoRepair" },
        { "Per-Spec HUD Profiles",  "Separate frame positions per spec",         "useSpecProfiles" },
        { "Show Minimap Button",    "Toggle minimap launcher icon",              "showMinimapBtn", ApplyAll },
        { "Square Minimap Mode",    "Clamp icon to square minimap edge",         "minimapSquare", ApplyAll },
        { "Hide Minimap in Combat", "Hide icon while in combat",                 "minimapHideCombat", ApplyAll },
        { "Auto-Ask Blessing of Wisdom", "Auto-request BoW OOC in party if a Paladin (Lv14+) is present", "autoAskWisdom" },
        { "Buff Request Bar (#1233)", "1-click OOC buff whisper bar in group",   "showBuffReqBar", ApplyAll },
        { "Conjure Hint Strip (#1241)","Show water/food/gem target counts OOC",  "showConjureStrip", ApplyAll },
        { "Pre-Pull Checklist (#1252)","AI/Arm/Oil/Gem/BoW/Wtr/Pdr/MP pips",     "showPullCheckBar", ApplyAll },
        { "Auto-Thank Buffs (#1236)", "Thank sender once/session on external buffs", "autoThankBuffs" },
        { "Vending Mode (#1247)",     "Auto-decline uninvited duels while vending", "vendingMode" },
    })
    self:AddSlider(6, "Global UI Scale", 0.6, 2.0, 0.1, function(v) return string.format("%.1fx", v) end, "scale", ApplyAll)
    self:AddButtons(6, {
        { "Center HUD",      function() if NS.QoL then NS.QoL:ApplyLayoutPreset("center") end end },
        { "Compact HUD",     function() if NS.QoL then NS.QoL:ApplyLayoutPreset("compact") end end },
        { "High HUD",        function() if NS.QoL then NS.QoL:ApplyLayoutPreset("high") end end },
        { "Create Macros",   function() if NS.QoL then NS.QoL:GenerateRecommendedMacros(false) end end, true },
        { "Overwrite Macros",function() if NS.QoL then NS.QoL:GenerateRecommendedMacros(true) end end },
        { "Save Spec Set",   function() if NS.QoL then NS.QoL:SaveSpecGearSet() end end },
        { "Export / Import", function() if NS.QoL then NS.QoL:OpenProfileExportModal() end end },
        { "Ask Wisdom Now",  function() if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:RequestWisdom() end end },
        { isCycle = true,
          getter = function() return (VRKMageDB.askWisdomChannel == "PARTY") and "PARTY" or "WHISPER" end,
          cycler = function(v) return (v == "PARTY") and "WHISPER" or "PARTY" end,
          formatter = function(v) return "BoW: " .. ((v == "PARTY") and "Party" or "Whisper") end,
          postFn = function(v) VRKMageDB.askWisdomChannel = v end },
    }, 24)

    -- ========================================================================
    -- TAB 7: Arcane
    -- ========================================================================
    self:AddHeader(7, "ARCANE MASTERY (v6.8+)")
    self:AddChecks(7, {
        { "Arcane Mode Pill (v6.8)","AUTO/BURN/CONS/TRASH clickable pill",      "showArcaneModePill", ApplyAll },
        { "Arcane Tips & Warnings", "Hardcast-AM / queue / double-proc hints",   "alertArcaneTips" },
        { "PoM Hold for Movement",  "Suggest banking PoM for run phases",        "pomHoldForMove" },
        { "OOC Conjure Gem Strip",  "Show reminder when you have 0 Mana Gems",   "showGemReminder", ApplyAll },
        { "Net Mana/sec Bar (v6.8)","Bidirectional gain/drain MPS spark bar",    "showNetMPSBar", ApplyAll },
        { "Radial AB Ring (v6.8)",  "4-segment Arcane Blast radial indicator",   "showArcaneRing", ApplyAll },
        { "Split AB/MB Dual Bar",   "Minimal side-by-side AB/MB bar (v6.8)",     "showSplitABMB", ApplyAll },
    })
    self:AddButtons(7, {
        { "Arcane Dashboard", function() if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:OpenDashboard() end end },
        { "Arcane Opener",    function() if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:PrintOpenerScript() end end },
        { "Arcane v6.8 Test", function() if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:RunArcaneCheck() end end },
        { "Create Arcane Macros", function() if NS.QoL then NS.QoL:GenerateRecommendedMacros(false) end end, true },
    }, 24)
    self:AddSlider(7, "Arcane DPM <-> Burst Bias", 0, 100, 5, function(v) return string.format("%d/100", v) end, "arcaneBurstBias")

    -- ========================================================================
    -- TAB 8: Fire
    -- ========================================================================
    self:AddHeader(8, "FIRE MASTERY (v6.9+)")
    self:AddChecks(8, {
        { "Scorch 5/5 Bar (v6.9)",  "Improved Scorch & Ignite timer bar",        "showScorchBar", ApplyAll },
        { "Fire Mode Pill (v6.9)",  "BOSS/AOE/PYRO/SAVE clickable pill",         "showFireModePill", ApplyAll },
        { "Split Scorch/Pyro Bar",  "Minimal side-by-side Scorch/Pyro bar",      "showSplitFire", ApplyAll },
        { "Fire Tips & Warnings",   "Hardcast-Pyro / Hot-Hand / Scorch save",    "alertFireTips" },
    })
    self:AddButtons(8, {
        { "Fire Dashboard", function() if NS.FireUtilityAndUI then NS.FireUtilityAndUI:OpenDashboard() end end },
        { "Fire Opener",    function() if NS.FireUtilityAndUI then NS.FireUtilityAndUI:PrintOpenerScript() end end },
        { "Fire v6.9 Test", function() if NS.FireUtilityAndUI then NS.FireUtilityAndUI:RunFireCheck() end end },
        { "Create Fire Macros", function() if NS.QoL then NS.QoL:GenerateRecommendedMacros(false) end end, true },
    }, 24)
    self:AddSlider(8, "Fire DPM <-> Burst Bias", 0, 100, 5, function(v) return string.format("%d/100", v) end, "fireBurstBias")

    -- ========================================================================
    -- TAB 9: Frost
    -- ========================================================================
    self:AddHeader(9, "FROST MASTERY (v7.0+)")
    self:AddChecks(9, {
        { "WC 5/5 Bar (v7.0)",      "Winter's Chill & Root timer bar",           "showWCBar", ApplyAll },
        { "Frost Mode Pill (v7.0)", "ST/FARM/PVP/SAVE clickable pill",           "showFrostModePill", ApplyAll },
        { "Split WC/FoF Dual Bar",  "Minimal side-by-side WC/FoF bar",           "showSplitFrost", ApplyAll },
        { "Frost Tips & Warnings",  "Unshattered Lance / Ice Barrier alerts",    "alertFrostTips" },
    })
    self:AddButtons(9, {
        { "Frost Dashboard", function() if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:OpenDashboard() end end },
        { "Frost Opener",    function() if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:PrintOpenerScript() end end },
        { "Trilogy Check",   function() if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:RunTrilogyCheck() end end },
        { "Create Frost Macros", function() if NS.QoL then NS.QoL:GenerateRecommendedMacros(false) end end, true },
    }, 24)
    self:AddSlider(9, "Frost DPM <-> Burst Bias", 0, 100, 5, function(v) return string.format("%d/100", v) end, "frostBurstBias")

    -- ========================================================================
    -- TAB 10: Dev & Theme
    -- ========================================================================
    self:AddHeader(10, "ADVANCED HUD, AUDIO & SYSTEM")
    self:AddChecks(10, {
        { "Mana Sparkline Graph",   "30s live mana% & regen/sec bar",          "showManaGraph", ApplyAll },
        { "Target Castbar",         "Interruptible/critical color castbar",      "showTargetCastBar", ApplyAll },
        { "Focus Castbar",          "Compact focus target castbar",              "showFocusCastBar", ApplyAll },
        { "GCD Sweep Bar",          "Thin GCD timer below Rotation frame",       "showGCDBar", ApplyAll },
        { "Cursor Ring",            "Mana% ring following mouse cursor",         "showCursorRing", ApplyAll },
        { "Thin Player HP/MP Bars", "Compact bars under Rotation frame",         "showPlayerThinBars", ApplyAll },
        { "CD Ready Popup",         "Floating icon flash when major CD returns", "showCDReadyPopup" },
        { "XP/hr Mini Widget",      "Live leveling XP/hour counter",             "showXPWidget" },
        { "VRK Mini Dock",          "Floating 4-button quick bar",               "showMiniDock", ApplyAll },
        { "Native Action Bar Glow", "Highlight Blizzard button for NOW spell",   "rotNativeGlow" },
        { "TTS Critical Alerts",    "Spoken alerts via C_VoiceChat",             "enableTTS" },
        { "Auto-Thank Trade Tips",  "Whisper thanks after gold tip trade",       "autoThankTip" },
        { "Shop Auto-Reply 'port?'","Reply to portal whispers automatically",    "autoReplyPort" },
        { "Shop Auto-Invite",       "Invite players whispering 'inv port' OOC",  "autoInvitePort" },
        { "Party Mana Mini-Bar",    "Compact bar showing party mana users",      "showPartyMana", ApplyAll },
        { "Hardcore-Safe Mode",     "Conservative HP < 45% defensive warnings",  "hardcoreSafeMode" },
        { "Combat Intel Micro-Bar", "TTK/Phase/Plates/Range/Kick bar (v6.7)",    "showCombatIntelBar", ApplyAll },
        { "Intel Execute Alerts",   "Execute <20% and debuff refresh toasts",    "alertIntel" },
        { "Quiet Raid Mode",        "Suppress non-critical toasts (v6.7)",       "quietRaidMode" },
        { "Mute Audio Alerts",      "Silence VRK_Mage sound effects (v6.7)",     "muted" },
        { "Auto Water Whisper",     "Polite reply to water/food whispers",       "autoWaterReply" },
        { "Friend/Guild Auto-Inv",  "Accept group invites OOC from friends",     "autoAcceptFriendInvite" },
        { "Move Instant Bar (#1267)","Show ready instants when moving in combat", "showMoveInstantBar", ApplyAll },
        { "Wand Swing Bar (#1269)", "Wand !Shoot swing timer bar",               "showWandBar", ApplyAll },
        { "PvP Quick Bar (#1297)",  "FAP/LIP/Grenade/Bandage/HS quick bar",      "showPvPBar", ApplyAll },
        { "DE vs Vendor Line (#1286)","Show DE mat hint on green/blue tooltips", "showDETooltip" },
        { "Auto-Adapt Secrets (#1274)","Auto fallback when aura APIs restricted", "autoAdaptSecrets" },
        { "Click-Through Bars (#1305)","Decorative bars ignore mouse clicks",     "clickThroughDecorative", ApplyAll },
        { "State Opacity (#1309)",  "Fade HUD by City/Group/Combat/Dead state",  "useStateOpacity", ApplyAll },
        { "Mentor Hints (#1320)",   "Explain why recommended spell is suggested","mentorHints" },
        { "AFK Fade (#1503)",       "Fade combat frames to 15% when AFK",        "afkFade" },
        { "Clean-City Hide (#1504)","Hide combat frames OOC in capital cities",  "cleanCityHide" },
        { "Auto-Screenshot (#1498)","Capture screenshot on level up / boss kill","autoScreenshot" },
        { "Auto BG Bar (#1471)",    "Show BG callout buttons automatically",     "autoShowBGBar" },
        { "Streamer Mode (Hide Gold)","Hide bag gold amount in AH panel",        "streamerMode", function() if NS.GearAdvisor then NS.GearAdvisor:UpdateAHPanel() end end },
    })
    self:AddSlider(10, "Control Center Opacity", 0.65, 1.0, 0.05, function(v) return string.format("%.0f%%", v * 100) end, "optionsAlpha", function(v)
        if Options.frame then Options.frame:SetAlpha(v) end
    end)
    self:AddHeader(10, "APPEARANCE & LANGUAGE")
    self:AddButtons(10, {
        { isCycle = true,
          getter = function() return VRKMageDB.hudTheme or "auto" end,
          cycler = function(v)
              local order = { "auto", "arcane", "fire", "frost", "gold", "stealth", "cb_deut", "cb_prot", "cb_trit" }
              for i = 1, #order do if order[i] == v then return order[(i % #order) + 1] end end
              return "auto"
          end,
          formatter = function(v) return "Theme: " .. v end,
          postFn = function(v) VRKMageDB.hudTheme = v; ApplyAll() end },
        { isCycle = true,
          getter = function() return VRKMageDB.barTexture or "flat" end,
          cycler = function(v) return (v == "flat" and "smooth") or (v == "smooth" and "raid") or "flat" end,
          formatter = function(v) return "Tex: " .. v end,
          postFn = function(v) VRKMageDB.barTexture = v; ApplyAll() end },
        { isCycle = true,
          getter = function() return VRKMageDB.hudFont or "friz" end,
          cycler = function(v) return (v == "friz" and "arial") or (v == "arial" and "morpheus") or (v == "morpheus" and "skurri") or "friz" end,
          formatter = function(v) return "Font: " .. v end,
          postFn = function(v) VRKMageDB.hudFont = v; ApplyAll() end },
        { isCycle = true,
          getter = function() return VRKMageDB.lang or "en" end,
          cycler = function(v) return (v == "ro") and "en" or "ro" end,
          formatter = function(v) return "Lang: " .. string.upper(v) end,
          postFn = function(v) if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:SetLang(v) else VRKMageDB.lang = v end end },
    }, 24)
    self:AddHeader(10, "DIAGNOSTICS, EDITORS & UTILITIES")
    self:AddButtons(10, {
        { "Toggle Zen Mode",    function() if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:ToggleZenMode() end end },
        { "Command Palette",    function() if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:OpenCommandPalette("") end end },
        { "Preview All Bars",   function() if NS.HUDPolish then NS.HUDPolish:PreviewAll() end end },
        { "Spec Mastery",       function() if NS.SpecMastery then NS.SpecMastery:PrintReport() end end },
        { "Raid Shoplist",      function() if NS.ManaEconomy then NS.ManaEconomy:PrintShoppingList() end end },
        { "Perf & Secret Audit",function() if NS.Engine then NS.Engine:PrintPerf(); NS.Engine:PrintSecretAudit() end end },
        { "Keys & Attune",      function() if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintKeys(); NS.EconomyAndTravel:PrintAttunements() end end },
        { "Run Self-Test",      function() if NS.Core then NS.Core:RunSelfTest() end end },
        { "Weights Editor",     function() if NS.ExtrasUI then NS.ExtrasUI:OpenWeightsEditor() end end },
        { "Wishlist Editor",    function() if NS.ExtrasUI then NS.ExtrasUI:OpenWishlistEditor() end end },
        { "Triggers Editor",    function() if NS.ExtrasUI then NS.ExtrasUI:OpenTriggerEditor() end end },
        { "Nudge Pad (±1px)",   function() if NS.ExtrasUI then NS.ExtrasUI:OpenNudgePad() end end },
        { "Portal Shop Queue",  function() if NS.ExtrasUI then NS.ExtrasUI:OpenPortalShop() end end },
        { "Profile Backups",    function() if NS.ExtrasUI then NS.ExtrasUI:PrintBackups() end end },
        { "Combat Intel",       function() if NS.CombatIntelPlus then NS.CombatIntelPlus:PrintIntel() end end },
        { "Pre-Raid Prep %",    function() if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintPrepScore() end end },
        { "Session Stats",      function() if NS.SessionAnalytics then NS.SessionAnalytics:PrintStats() end end },
        { "Changelog",          function() if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:OpenChangelog() end end },
        { "All Commands",       function() if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:OpenCmdBrowser() end end },
        { "v6.7 Self-Test",     function() if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:RunV67SelfTest() end end },
        { "Run Doctor (#1321)", function() if NS.DevDoctorAndScheduler then NS.DevDoctorAndScheduler:RunDoctor() end end },
        { "CPU Profiler",       function() if NS.DevDoctorAndScheduler then NS.DevDoctorAndScheduler:PrintProfiler() end end },
        { "Test Sound (#1310)", function() if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:PlayCustomSound() end end },
        { "Regression (#1514)", function() if NS.ArchAndDevOpsV2 then NS.ArchAndDevOpsV2:RunRegression() end end },
        { "Setup Wizard",       function() if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:OpenSetupWizard() end end },
        { "Key Sheet (#1494)",  function() if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:ToggleKeySheet() end end },
        { "40-Feature Status",  function() if NS.ForeverGuideSuite then NS.ForeverGuideSuite:PrintGuideStatus() end end },
    }, 23)

    -- ========================================================================
    -- MODERN FOOTER BAR (auto-reflowing buttons!)
    -- ========================================================================
    local ftr = CreateFrame("Frame", nil, f, "BackdropTemplate")
    ftr:SetHeight(40); ftr:SetPoint("BOTTOMLEFT", 1, 1); ftr:SetPoint("BOTTOMRIGHT", -1, 1)
    ftr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    ftr:SetBackdropColor(0.06, 0.055, 0.11, 1.0)
    local ftrLine = ftr:CreateTexture(nil, "ARTWORK")
    ftrLine:SetHeight(1); ftrLine:SetPoint("TOPLEFT"); ftrLine:SetPoint("TOPRIGHT"); ftrLine:SetColorTexture(0.28, 0.25, 0.48, 0.70)
    self.footer = ftr

    local btnTest = CreateFlatActionBtn(ftr, 160, 24, "Test Flash & Rotation", function()
        NS.Procs.testEndTime = GetTime() + 6
        if NS.Core then NS.Core:ScanAuras() end
    end)
    local btnLock = CreateFlatActionBtn(ftr, 160, 24, "Unlock Frames", function()
        VRKMageDB.locked = not VRKMageDB.locked
        NS.Procs.testEndTime = (not VRKMageDB.locked) and (GetTime() + 20) or 0
        ApplyAll(); if NS.Core then NS.Core:ScanAuras() end; Options:Refresh()
    end)
    self.btnLock = btnLock
    local btnReset = CreateFlatActionBtn(ftr, 160, 24, "Reset All Positions", function()
        for k, v in pairs(NS.DEFAULTS or {}) do
            if (type(k) == "string" and string.match(k, "Pos$")) or k == "pos" then
                VRKMageDB[k] = NS.DeepCopy(v)
            end
        end
        VRKMageDB.portalPos = nil
        VRKMageDB.minimapAngle = 215
        ApplyAll()
        NS.Print("All frame positions reset (including Nova, Pull, Burst, Castbar).")
    end)
    local btnReload = CreateFlatActionBtn(ftr, 118, 24, "Reload UI", function()
        if ReloadUI then ReloadUI() end
    end, true)
    self.footerButtons = { btnTest, btnLock, btnReset, btnReload }

    -- ========================================================================
    -- BOTTOM-RIGHT RESIZE GRIP (live auto-reflow!)
    -- ========================================================================
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16); grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        if VRKMageDB then
            VRKMageDB.optionsW = math.floor(f:GetWidth() + 0.5)
            VRKMageDB.optionsH = math.floor(f:GetHeight() + 0.5)
        end
        Options:ReflowLayout()
    end)
    grip:SetScript("OnEnter", function(sg)
        GameTooltip:SetOwner(sg, "ANCHOR_LEFT")
        GameTooltip:AddLine("Drag to Resize", 1, 0.85, 0.25)
        GameTooltip:AddLine("Layout auto-reflows (2/3/4 columns)!", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local lastW = initW
    f:SetScript("OnSizeChanged", function(_, w)
        if math.abs((w or 0) - lastW) >= 8 then
            lastW = w
            Options:ReflowLayout()
        end
    end)

    self.frame = f
    self:ReflowLayout()
    self:SelectTab(5)
    self:ApplySpecTheme()
    f:Hide()
end

function Options:Refresh()
    if not self.frame or not VRKMageDB then return end
    local cfg = VRKMageDB
    for i = 1, #self.allCheckboxes do
        local cb = self.allCheckboxes[i]
        if cb.cfgKey then cb:SetChecked(cfg[cb.cfgKey] == true) end
    end
    for i = 1, #self.allSliders do
        local sl = self.allSliders[i]
        if sl.cfgKey and cfg[sl.cfgKey] ~= nil then sl:SetValueSafe(cfg[sl.cfgKey]) end
    end
    for i = 1, #self.cycleButtons do
        self.cycleButtons[i]:RefreshLabel()
    end
    self.btnLock.label:SetText(cfg.locked and "Unlock Frames" or "Lock Frames")
    if self.frame and cfg.optionsAlpha then self.frame:SetAlpha(cfg.optionsAlpha) end
    if self.memLbl and GetAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
        local okM, mem = pcall(GetAddOnMemoryUsage, ADDON_NAME)
        if okM and type(mem) == "number" and mem > 0 then
            self.memLbl:SetText(string.format("v%s  |  %.1f MB RAM", NS.GetAddonVersion(), mem / 1024))
        end
    end
    self:ApplySpecTheme()
end

function Options:Toggle()
    if not self.frame then self:Init() end
    if self.frame:IsShown() then self.frame:Hide()
    else
        self:Refresh(); self:ReflowLayout(); self.frame:Show()
        if NS.UITheme and NS.UITheme.BringToFront then NS.UITheme.BringToFront(self.frame) end
    end
end
