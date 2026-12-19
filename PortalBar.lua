local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local PortalBar = {}
NS.PortalBar = PortalBar

PortalBar.buttons = {}
PortalBar.expanded = false
PortalBar.needsRebuild = false

function PortalBar:OnPortalCast(spellName)
    if VRKMageDB and VRKMageDB.announcePortal then
        local msg = "[VRK Mage] Opening " .. tostring(spellName) .. "!"
        if IsInRaid and IsInRaid() then pcall(SendChatMessage, msg, "RAID")
        elseif IsInGroup and IsInGroup() then pcall(SendChatMessage, msg, "PARTY") end
    end
end

function PortalBar:Init()
    if self.frame then return end

    local f = CreateFrame("Frame", "VRKMagePortalAnchor", UIParent, "BackdropTemplate")
    f:SetSize(74, 24)
    f:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", 0, -6)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropColor(0.08, 0.07, 0.16, 0.88)
    f:SetBackdropBorderColor(0.45, 0.75, 1.0, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "portalPos") end
    end)

    local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl:SetPoint("CENTER")
    lbl:SetText("|cff69ccf0Portals ▾|r")
    self.label = lbl

    local fly = CreateFrame("Frame", "VRKMagePortalFlyout", f, "BackdropTemplate")
    fly:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -3)
    fly:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    fly:SetBackdropColor(0.06, 0.06, 0.12, 0.94)
    fly:SetBackdropBorderColor(0.45, 0.75, 1.0, 0.85)
    fly:Hide()
    self.flyout = fly

    f:SetScript("OnMouseUp", function(_, btn)
        if btn == "RightButton" then
            if NS.Options then NS.Options:Toggle() end
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            NS.Print("Cannot toggle Portal bar during combat.")
            return
        end
        PortalBar.expanded = not PortalBar.expanded
        if PortalBar.expanded then
            PortalBar:Rebuild()
            PortalBar.flyout:Show()
            PortalBar.label:SetText("|cff69ccf0Portals ▴|r")
        else
            PortalBar.flyout:Hide()
            PortalBar.label:SetText("|cff69ccf0Portals ▾|r")
        end
    end)

    -- #133 Tooltip with Rune counts on anchor hover
    f:SetScript("OnEnter", function(sf)
        local tpRunes = NS.GetItemCountSafe(17031)
        local pRunes  = NS.GetItemCountSafe(17032)
        GameTooltip:SetOwner(sf, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff69ccf0VRK Mage Portals|r")
        GameTooltip:AddDoubleLine("Runes of Teleportation:", tostring(tpRunes), 0.7, 0.9, 1, tpRunes > 0 and 0.2 or 1, tpRunes > 0 and 1 or 0.25, tpRunes > 0 and 0.4 or 0.25)
        GameTooltip:AddDoubleLine("Runes of Portals:", tostring(pRunes), 0.85, 0.65, 1, pRunes > 0 and 0.2 or 1, pRunes > 0 and 1 or 0.25, pRunes > 0 and 0.4 or 0.25)
        GameTooltip:AddLine("|cff888899Left-Click: Toggle | Right-Click: Options|r")
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.frame = f
    self:Rebuild()
    self:ApplySettings()
end

function PortalBar:Rebuild()
    if not self.flyout then return end
    if InCombatLockdown and InCombatLockdown() then self.needsRebuild = true; return end
    self.needsRebuild = false

    for i = 1, #self.buttons do self.buttons[i]:Hide() end

    local tpRunes = NS.GetItemCountSafe(17031)
    local pRunes  = NS.GetItemCountSafe(17032)
    local known = {}

    for i = 1, #NS.PORTAL_SPELLS do
        local p = NS.PORTAL_SPELLS[i]
        if NS.IsSpellKnownSafe(p.id) then
            local sName, sIcon = NS.GetSpellInfoSafe(p.id)
            if sName then
                known[#known + 1] = { kind = p.kind, attrType = "spell", attrVal = sName, short = p.short, icon = sIcon, runes = (p.kind == "portal") and pRunes or tpRunes }
            end
        end
    end

    -- #134 Add Hearthstone (6948) with CD check!
    if NS.GetItemCountSafe(6948) > 0 then
        local s, d = NS.GetItemCooldownSafe(6948)
        local rem = (d > 1.5) and math.max(0, math.ceil((s + d) - GetTime())) or 0
        local lbl = rem > 0 and string.format("HS (%dm)", math.ceil(rem / 60)) or "Hearth"
        known[#known + 1] = { kind = "hs", attrType = "item", attrVal = "item:6948", short = lbl, icon = NS.GetItemIconSafe(6948) or "Interface\\Icons\\INV_Misc_Rune_01", runes = 1 }
    end

    if #known == 0 then self.hasPortals = false; self.frame:Hide(); return end
    self.hasPortals = true

    local cfg = VRKMageDB or {}
    local layout = cfg.portalLayout or "vertical"
    local btnW, btnH, pad = 112, 22, 2
    local cols = (layout == "horizontal") and #known or ((layout == "grid") and math.min(#known, 2) or 1)
    local rows = math.ceil(#known / cols)
    self.flyout:SetSize(cols * (btnW + pad) + 8, rows * (btnH + pad) + 8)

    for i, entry in ipairs(known) do
        local b = self.buttons[i]
        if not b then
            b = CreateFrame("Button", "VRKMagePortalBtn" .. i, self.flyout, "SecureActionButtonTemplate")
            b:SetSize(btnW, btnH)
            b:RegisterForClicks("AnyUp")
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(); hl:SetColorTexture(0.35, 0.65, 1.0, 0.25)
            local ic = b:CreateTexture(nil, "ARTWORK")
            ic:SetSize(18, 18); ic:SetPoint("LEFT", b, "LEFT", 2, 0); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); b.ic = ic
            local tx = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            tx:SetPoint("LEFT", ic, "RIGHT", 5, 0); b.tx = tx
            local cnt = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            cnt:SetPoint("RIGHT", b, "RIGHT", -3, 0); b.cnt = cnt

            b:HookScript("PostClick", function()
                if VRKMageDB and VRKMageDB.portalAutoCollapse ~= false and not (InCombatLockdown and InCombatLockdown()) then
                    PortalBar.expanded = false
                    PortalBar.flyout:Hide()
                    PortalBar.label:SetText("|cff69ccf0Portals ▾|r")
                end
            end)
            self.buttons[i] = b
        end

        local c = (i - 1) % cols
        local r = math.floor((i - 1) / cols)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.flyout, "TOPLEFT", 5 + c * (btnW + pad), -4 - r * (btnH + pad))
        b:SetAttribute("type", entry.attrType)
        b:SetAttribute(entry.attrType == "item" and "item" or "spell", entry.attrVal)
        b.ic:SetTexture(entry.icon or "Interface\\Icons\\Spell_Arcane_PortalStormWind")
        b.tx:SetText(entry.short)

        if entry.kind == "hs" then
            b.tx:SetTextColor(1.0, 0.85, 0.40)
            b.cnt:SetText("")
            b:SetAlpha(1.0)
        else
            if entry.kind == "portal" then b.tx:SetTextColor(0.85, 0.55, 1.0) else b.tx:SetTextColor(0.45, 0.85, 1.0) end
            b.cnt:SetText(entry.runes > 0 and tostring(entry.runes) or "|cffff44440|r")
            b:SetAlpha(entry.runes > 0 and 1.0 or 0.45) -- #133 Dim if 0 runes!
        end
        b:Show()
    end

    self:ApplySettings()
end

function PortalBar:ApplySettings()
    if not self.frame or not VRKMageDB then return end
    if InCombatLockdown and InCombatLockdown() then return end

    local cfg = VRKMageDB
    -- #18 Fix missing SetScale!
    self.frame:SetScale(cfg.scale or 1.0)
    self.flyout:SetScale(1.0) -- inherits parent scale cleanly
    if cfg.portalPos and cfg.portalPos.point then
        self.frame:ClearAllPoints()
        self.frame:SetPoint(cfg.portalPos.point, UIParent, cfg.portalPos.relPoint or cfg.portalPos.point, cfg.portalPos.x or 0, cfg.portalPos.y or 0)
    end

    if cfg.showPortalBar == false or not self.hasPortals then
        self.frame:Hide(); self.flyout:Hide(); self.expanded = false
    else
        self.frame:Show()
    end
end
