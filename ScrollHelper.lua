local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local SH = {}
NS.ScrollHelper = SH

local SPELL_NAME = "Comprehend Scroll"
local FALLBACK_ICON = "Interface\\Icons\\INV_Scroll_03"

SH.scrolls = {}
SH.lockedScrolls = {}
SH.needsRefresh = false

local function IsTargetScrollName(name)
    if type(name) ~= "string" or name == "" then return false end
    return string.find(string.lower(name), "scroll:", 1, true) ~= nil
end

local function GetScrollRequirement(bag, slot, link)
    local reqSkill, tooHigh = 0, false
    if not C_TooltipInfo then return reqSkill, tooHigh end
    local ok, data
    if C_TooltipInfo.GetBagItem then ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot) end
    if (not ok or type(data) ~= "table" or type(data.lines) ~= "table") and C_TooltipInfo.GetHyperlink and link then
        ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    end
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return reqSkill, tooHigh end

    for i = 1, #data.lines do
        local line = data.lines[i]
        local txt = line and NS.Readable(line.leftText)
        if type(txt) == "string" and txt ~= "" then
            local req = string.match(string.lower(txt), "requires comprehension%s*%((%d+)%)")
            if req then
                reqSkill = tonumber(req) or 0
                local col = line.leftColor
                if type(col) == "table" then
                    local r, g, b = NS.Readable(col.r) or 1, NS.Readable(col.g) or 1, NS.Readable(col.b) or 1
                    if type(r) == "number" and type(g) == "number" and r > 0.80 and g < 0.28 and b < 0.28 then
                        tooHigh = true
                    end
                end
                break
            end
        end
    end
    return reqSkill, tooHigh
end

-- #139 Deciphered counter, codex & chime
function SH:OnDecipherSuccess()
    if VRKMageDB then
        VRKMageDB.scrollsDeciphered = (VRKMageDB.scrollsDeciphered or 0) + 1
    end
    if NS.ScrollAndDiag and NS.ScrollAndDiag.OnDecipherSuccess then
        NS.ScrollAndDiag:OnDecipherSuccess(self.currentName)
    end
    NS.PlaySoundKey("coin")
end

function SH:ScanBags()
    wipe(self.scrolls)
    wipe(self.lockedScrolls)
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    local itemInfoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo

    for bag = 0, maxBag do
        local numSlots = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(numSlots) == "number" and numSlots > 0 then
            for slot = 1, numSlots do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
                if type(link) == "string" and link ~= "" then
                    local itemName = string.match(link, "%[(.-)%]")
                    local itemIcon = nil
                    if itemInfoFn then
                        local ok, n, _, _, _, _, _, _, _, _, ic = pcall(itemInfoFn, link)
                        if ok then
                            n, ic = NS.Readable(n), NS.Readable(ic)
                            if type(n) == "string" and n ~= "" then itemName = n end
                            if ic then itemIcon = ic end
                        end
                    end
                    if IsTargetScrollName(itemName) then
                        local cnt = 1
                        if C_Container.GetContainerItemInfo then
                            local okInfo, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                            info = okInfo and NS.Readable(info) or nil
                            if type(info) == "table" then
                                local sc = NS.Readable(info.stackCount)
                                if type(sc) == "number" and sc > 0 then cnt = sc end
                                local ic = NS.Readable(info.iconFileID)
                                if not itemIcon and ic then itemIcon = ic end
                            end
                        end
                        local reqSkill, tooHigh = GetScrollRequirement(bag, slot, link)
                        local entry = { bag = bag, slot = slot, name = itemName, link = link, icon = itemIcon or FALLBACK_ICON, count = cnt, reqSkill = reqSkill }
                        if tooHigh then self.lockedScrolls[#self.lockedScrolls + 1] = entry
                        else self.scrolls[#self.scrolls + 1] = entry end
                    end
                end
            end
        end
    end

    local curSkill = (NS.ScrollAndDiag and NS.ScrollAndDiag.GetComprehensionSkill and select(1, NS.ScrollAndDiag:GetComprehensionSkill())) or 0
    table.sort(self.scrolls, function(a, b)
        -- #609 Prioritize likely skill-up scrolls (reqSkill closest to current skill) first
        local ra, rb = a.reqSkill or 0, b.reqSkill or 0
        if ra ~= rb then
            if curSkill > 0 and ra <= curSkill and rb <= curSkill then return ra > rb end
            return ra < rb
        end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    if NS.ScrollAndDiag and NS.ScrollAndDiag.UpdateBagScrollHighlights then
        NS.ScrollAndDiag:UpdateBagScrollHighlights()
    end
    return self.scrolls
end

function SH:GetTotalCount()
    local total = 0
    for i = 1, #self.scrolls do total = total + (self.scrolls[i].count or 1) end
    return total
end

function SH:PrintFound()
    self:ScanBags()
    local total = self:GetTotalCount()
    local life = (VRKMageDB and VRKMageDB.scrollsDeciphered) or 0
    local useDown = GetCVarBool and NS.Readable(GetCVarBool("ActionButtonUseKeyDown"))
    local known = (NS.IsSpellKnownByName(SPELL_NAME) or NS.GetSpellInfoSafe(SPELL_NAME) ~= nil) and true or false
    local tgt = (self.currentBag ~= nil and self.currentSlot ~= nil) and string.format("%d:%d", self.currentBag, self.currentSlot) or "none"
    NS.Print(string.format("|cff888899[Scroll Debug]|r type=%s spell=%s known=%s target=%s useKeyDown=%s",
        tostring(self.btn and self.btn:GetAttribute("type") or "nil"),
        tostring(self.btn and self.btn:GetAttribute("spell") or "nil"),
        tostring(known), tgt, tostring(useDown)))
    if total == 0 and #self.lockedScrolls == 0 then
        NS.Print(string.format("No unidentified |cffffcc33Scroll:|r items found (Total deciphered: %d).", life))
        return
    end
    if total > 0 then
        local names = {}
        for i = 1, math.min(6, #self.scrolls) do names[#names + 1] = self.scrolls[i].link or self.scrolls[i].name end
        NS.Print(string.format("Found |cff33ff99%d|r ready scroll(s): %s | Total deciphered: %d", total, table.concat(names, ", "), life))
    end
    if #self.lockedScrolls > 0 then
        local lk = {}
        for i = 1, math.min(4, #self.lockedScrolls) do
            lk[#lk + 1] = string.format("%s (Req %d)", self.lockedScrolls[i].name, self.lockedScrolls[i].reqSkill or 0)
        end
        NS.Print("|cffff5555Locked (skill too low):|r " .. table.concat(lk, ", "))
    end
end

function SH:RefreshClickTypes()
    if InCombatLockdown and InCombatLockdown() then self.needsRefresh = true; return end
    if self.btn then
        self.btn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
        self.btn:SetAttribute("useOnKeyDown", false)
    end
end

function SH:Init()
    if self.btn then return end

    -- Pure SecureActionButtonTemplate (no BackdropTemplate mixin on the secure button itself)
    local btn = CreateFrame("Button", "VRKMageScrollBtn", UIParent, "SecureActionButtonTemplate")
    btn:SetSize(186, 40)
    btn:SetPoint("CENTER", UIParent, "CENTER", 0, -222)
    btn:SetFrameStrata("MEDIUM")
    btn:SetClampedToScreen(true)
    btn:SetMovable(true)
    btn:EnableMouse(true)
    btn:RegisterForDrag("RightButton")
    btn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    btn:SetAttribute("useOnKeyDown", false)

    local bg = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    bg:SetAllPoints(btn)
    bg:SetFrameLevel(math.max(0, btn:GetFrameLevel()))
    bg:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    bg:SetBackdropColor(0.07, 0.05, 0.14, 0.92)
    bg:SetBackdropBorderColor(0.75, 0.48, 1.00, 0.95)
    self.bg = bg

    local content = CreateFrame("Frame", nil, btn)
    content:SetAllPoints(btn)
    content:SetFrameLevel(bg:GetFrameLevel() + 1)

    -- #604 Thin Comprehension Tier progress bar
    local tierBar = CreateFrame("StatusBar", nil, content)
    tierBar:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 4, 3)
    tierBar:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -4, 3)
    tierBar:SetHeight(3)
    tierBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    tierBar:SetStatusBarColor(0.72, 0.42, 1.0, 0.90)
    tierBar:SetMinMaxValues(0, 300)
    tierBar:SetValue(0)
    self.tierBar = tierBar

    btn:SetScript("OnDragStart", function(sb) if not (InCombatLockdown and InCombatLockdown()) and not (VRKMageDB and VRKMageDB.locked) then sb:StartMoving() end end)
    btn:SetScript("OnDragStop", function(sb) sb:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sb, "scrollPos") end end)
    btn:SetScript("PreClick", function()
        if InCombatLockdown and InCombatLockdown() then return end
        local curLink = (SH.currentBag ~= nil and SH.currentSlot ~= nil and C_Container and C_Container.GetContainerItemLink)
            and NS.Readable(C_Container.GetContainerItemLink(SH.currentBag, SH.currentSlot))
            or nil
        if curLink ~= SH.currentLink then
            SH:Refresh()
        end
    end)

    local icon = content:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30); icon:SetPoint("LEFT", content, "LEFT", 6, 0); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); icon:SetTexture(FALLBACK_ICON)
    self.icon = icon

    local countBadge = content:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    countBadge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1); countBadge:SetTextColor(0.30, 1.00, 0.55); self.countBadge = countBadge

    local title = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -1); title:SetPoint("RIGHT", content, "RIGHT", -6, 0); title:SetJustifyH("LEFT"); title:SetText("|cffc084ffComprehend Scroll|r"); self.title = title

    local sub = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, 1); sub:SetPoint("RIGHT", content, "RIGHT", -6, 0); sub:SetJustifyH("LEFT"); sub:SetWordWrap(false); self.sub = sub

    btn:SetScript("OnEnter", function(sb)
        local life = (VRKMageDB and VRKMageDB.scrollsDeciphered) or 0
        GameTooltip:SetOwner(sb, "ANCHOR_TOP")
        GameTooltip:AddDoubleLine("|cffc084ffVRK Comprehend Scroll|r", "Total: " .. life, 1, 1, 1, 0.7, 0.9, 1)
        if NS.ScrollAndDiag then
            local cur, cap, tierIdx, nextTier = NS.ScrollAndDiag:GetComprehensionSkill()
            if cur > 0 or cap > 0 then
                GameTooltip:AddLine(string.format("Comprehension: %d/%d (Tier %d -> %d)", cur, cap, tierIdx, nextTier), 0.75, 0.65, 1.0)
            end
            local st = VRKMageDB and VRKMageDB.scrollStats
            if st and ((st.ok or 0) + (st.sheep or 0)) > 0 then
                local tot = (st.ok or 0) + (st.sheep or 0)
                GameTooltip:AddLine(string.format("Success: %d | Sheep: %d (%d%%) | Best streak: %d", st.ok or 0, st.sheep or 0, math.floor((st.ok or 0) / tot * 100), st.bestStreak or 0), 0.85, 0.85, 0.92)
            end
            local sReady, sRem, feathers = NS.ScrollAndDiag:GetStudyStatus()
            GameTooltip:AddLine(string.format("Library Study: %s | Feathers: %d",
                sReady and "|cff33ff99READY|r" or string.format("|cffffcc33%.0fm|r", math.ceil(sRem / 60)), feathers), 0.80, 0.85, 0.95)
            if not (IsResting and IsResting()) then
                GameTooltip:AddLine("! Outside city — Sheep backfire risk (8s)!", 1.0, 0.72, 0.20)
            end
        end
        if #SH.scrolls > 0 then
            GameTooltip:AddLine("Left-Click to decipher next (" .. SH:GetTotalCount() .. " ready):", 0.3, 1.0, 0.55)
            for i = 1, math.min(8, #SH.scrolls) do
                local sc = SH.scrolls[i]
                local reqTxt = (sc.reqSkill and sc.reqSkill > 0) and (" |cff88ccff(Req " .. sc.reqSkill .. ")|r") or ""
                GameTooltip:AddLine("  " .. (sc.link or sc.name) .. ((sc.count or 1) > 1 and (" x" .. sc.count) or "") .. reqTxt)
            end
        else
            GameTooltip:AddLine("No decipherable 'Scroll:' items in bags.", 0.7, 0.7, 0.8)
        end
        if #SH.lockedScrolls > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Locked (skill too low):", 1.0, 0.40, 0.35)
            for i = 1, math.min(4, #SH.lockedScrolls) do
                local sc = SH.lockedScrolls[i]
                GameTooltip:AddLine("  " .. (sc.link or sc.name) .. " |cffff5555(Req " .. (sc.reqSkill or "?") .. ")|r")
            end
        end
        GameTooltip:AddLine("|cff888899Macro: /click VRKMageScrollBtn | Right-Drag unlocked|r")
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    btn:Hide(); self.btn = btn
    self:ApplySettings(); self:Refresh()
end

function SH:ApplySettings()
    if not self.btn or not VRKMageDB then return end
    if InCombatLockdown and InCombatLockdown() then self.needsRefresh = true; return end
    self.btn:SetScale(VRKMageDB.scale or 1.0)
    if VRKMageDB.scrollPos and VRKMageDB.scrollPos.point then
        self.btn:ClearAllPoints()
        self.btn:SetPoint(VRKMageDB.scrollPos.point, UIParent, VRKMageDB.scrollPos.relPoint or VRKMageDB.scrollPos.point, VRKMageDB.scrollPos.x or 0, VRKMageDB.scrollPos.y or -222)
    end
    self:Refresh()
end

function SH:Refresh()
    if not self.btn then return end
    if InCombatLockdown and InCombatLockdown() then self.needsRefresh = true; return end
    self.needsRefresh = false

    local cfg = VRKMageDB or {}
    local unlocked = not cfg.locked
    self:ScanBags()
    local total = self:GetTotalCount()
    local first = self.scrolls[1]
    local resolvedSpell = NS.GetSpellInfoSafe(SPELL_NAME) or SPELL_NAME

    if first then
        -- Use native SecureActionButton spell + target-bag/target-slot (no RunMacroText / macro chaining)
        self.currentBag = first.bag
        self.currentSlot = first.slot
        self.currentLink = first.link
        self.currentName = first.name
        self.btn:SetAttribute("type", "spell")
        self.btn:SetAttribute("spell", resolvedSpell)
        self.btn:SetAttribute("target-bag", first.bag)
        self.btn:SetAttribute("target-slot", first.slot)
        self.btn:SetAttribute("target-item", nil)
        self.btn:SetAttribute("macrotext", nil)
        self.icon:SetTexture(first.icon or FALLBACK_ICON)
        self.countBadge:SetText(tostring(total))
        self.title:SetText("|cffc084ffComprehend (" .. total .. ")|r")
        self.sub:SetText(first.name)
        if self.bg then
            if not (IsResting and IsResting()) then
                self.bg:SetBackdropBorderColor(1.00, 0.72, 0.22, 0.95)
            else
                self.bg:SetBackdropBorderColor(0.75, 0.48, 1.00, 0.95)
            end
        end
    else
        self.currentBag = nil
        self.currentSlot = nil
        self.currentLink = nil
        self.currentName = nil
        self.btn:SetAttribute("type", nil)
        self.btn:SetAttribute("spell", nil)
        self.btn:SetAttribute("target-bag", nil)
        self.btn:SetAttribute("target-slot", nil)
        self.btn:SetAttribute("target-item", nil)
        self.btn:SetAttribute("macrotext", nil)
        self.icon:SetTexture(FALLBACK_ICON); self.countBadge:SetText("")
        self.title:SetText("|cffc084ffScroll Helper|r")
        self.sub:SetText(unlocked and "Right-Drag to move" or "0 scrolls")
        if self.bg then self.bg:SetBackdropBorderColor(0.75, 0.48, 1.00, 0.95) end
    end
    if self.tierBar and NS.ScrollAndDiag then
        local cur, cap = NS.ScrollAndDiag:GetComprehensionSkill()
        self.tierBar:SetMinMaxValues(0, math.max(1, cap > 0 and cap or 300))
        self.tierBar:SetValue(cur)
        self.tierBar:SetShown(cur > 0)
    end

    local mode = cfg.scrollShowMode or "scrolls"
    local knowsSpell = (NS.IsSpellKnownByName(SPELL_NAME) or NS.GetSpellInfoSafe(SPELL_NAME) ~= nil)
    local shouldShow = unlocked or (
        cfg.showScrollBtn ~= false and knowsSpell and (
            mode == "always"
            or (mode == "cities" and IsResting and IsResting())
            or (mode == "scrolls" and first ~= nil)
        )
    )

    if RegisterStateDriver then
        local driver = shouldShow and (unlocked and "show" or "[combat] hide; show") or "hide"
        if self._lastVisDriver ~= driver then
            self._lastVisDriver = driver
            RegisterStateDriver(self.btn, "visibility", driver)
        end
    else
        self.btn:SetShown(shouldShow)
    end
end
