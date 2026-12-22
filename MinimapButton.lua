local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local MM = {}
NS.MinimapButton = MM

local DEFAULT_ANGLE = 215

-- #148 Round + Square Minimap positioning support
local function UpdatePosition(btn, angleDeg)
    local rad = math.rad(angleDeg or DEFAULT_ANGLE)
    local half = ((Minimap and Minimap:GetWidth() or 140) * 0.5) + 8
    local x, y = math.cos(rad) * half, math.sin(rad) * half
    if VRKMageDB and VRKMageDB.minimapSquare then
        local c, s = math.cos(rad), math.sin(rad)
        local m = math.max(math.abs(c), math.abs(s))
        if m > 0 then x, y = (c / m) * half, (s / m) * half end
    end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function MM:Init()
    if self.button or not Minimap then return end

    local btn = CreateFrame("Button", "VRKMageMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(Minimap:GetFrameLevel() + 12)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(22, 22); bg:SetPoint("CENTER"); bg:SetColorTexture(0.08, 0.05, 0.16, 0.95)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20); icon:SetPoint("CENTER"); icon:SetTexture("Interface\\Icons\\Spell_Nature_StarFall")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if icon.SetMask then pcall(icon.SetMask, icon, "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask") end
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54); border:SetPoint("TOPLEFT"); border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local isDragging = false
    btn:SetScript("OnDragStart", function(selfBtn)
        isDragging = true
        selfBtn:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            local deg = math.deg(math.atan2(cy - my, cx - mx))
            if VRKMageDB then VRKMageDB.minimapAngle = deg end
            UpdatePosition(selfBtn, deg)
        end)
    end)

    btn:SetScript("OnDragStop", function(selfBtn)
        selfBtn:SetScript("OnUpdate", nil)
        if C_Timer and C_Timer.After then C_Timer.After(0.05, function() isDragging = false end)
        else isDragging = false end
    end)

    btn:SetScript("OnClick", function(_, mouseBtn)
        if isDragging then return end
        if mouseBtn == "LeftButton" then
            if IsControlKeyDown and IsControlKeyDown() then
                if NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex() end
            elseif IsShiftKeyDown and IsShiftKeyDown() then
                if NS.Procs then NS.Procs.testEndTime = GetTime() + 6; if NS.Core then NS.Core:ScanAuras() end end
            else
                if NS.Options then NS.Options:Toggle() end
            end
        elseif mouseBtn == "RightButton" and VRKMageDB then
            if IsControlKeyDown and IsControlKeyDown() then
                if NS.ForeverGuideSuite then NS.ForeverGuideSuite:ToggleStatusPill() end
                return
            end
            if IsShiftKeyDown and IsShiftKeyDown() and NS.SocialUXAndAccessV2 and NS.SocialUXAndAccessV2.ToggleMinimapFlyout then
                NS.SocialUXAndAccessV2:ToggleMinimapFlyout(selfBtn)
                return
            end
            VRKMageDB.locked = not VRKMageDB.locked
            if NS.Procs then NS.Procs.testEndTime = (not VRKMageDB.locked) and (GetTime() + 20) or 0 end
            if NS.Core then NS.Core:ApplyAllSettings(); NS.Core:ScanAuras() end
            if NS.Options and NS.Options.frame and NS.Options.frame:IsShown() then NS.Options:Refresh() end
            NS.Print(VRKMageDB.locked and "All frames |cffff6644locked|r." or "All frames |cff33ff99unlocked|r — drag to move, Right-Click minimap to lock.")
        end
    end)

    -- #7 Dynamic version string from TOC metadata!
    btn:SetScript("OnEnter", function(selfBtn)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff69ccf0VRK|r |cffff80ffMage|r |cff888888v" .. NS.GetAddonVersion() .. "|r")
        if NS.GetSpecMeta then
            local sm = NS.GetSpecMeta()
            GameTooltip:AddDoubleLine("Active Spec:", sm.hex .. sm.name .. "|r", 0.8, 0.8, 0.8, 1, 1, 1)
        end
        local lockStr = (VRKMageDB and VRKMageDB.locked) and "|cffff6644Locked|r" or "|cff33ff99Unlocked|r"
        GameTooltip:AddDoubleLine("Frames:", lockStr, 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff69ccf0Left-Click:|r Open / Close GUI", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cff69ccf0Right-Click:|r Lock / Unlock HUD Frames", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cff69ccf0Ctrl + Left-Click:|r Open Forever Codex (7 Tabs)", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cff69ccf0Ctrl + Right-Click:|r Toggle Status Pill", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cff69ccf0Shift + Left-Click:|r Test Proc Flash", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cff69ccf0Shift + Right-Click:|r Quick Flyout Menu (#1510)", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cffaaaaaaDrag:|r Move around Minimap", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.button = btn
    self:ApplySettings()
end

function MM:ApplySettings()
    if not self.button or not VRKMageDB then return end
    UpdatePosition(self.button, VRKMageDB.minimapAngle or DEFAULT_ANGLE)
    local hideCombat = (VRKMageDB.minimapHideCombat == true) and (InCombatLockdown and InCombatLockdown())
    if VRKMageDB.showMinimapBtn == false or hideCombat then self.button:Hide()
    else self.button:Show() end
end
