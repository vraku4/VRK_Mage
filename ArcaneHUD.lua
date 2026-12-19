local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local HUD = {}
NS.ArcaneHUD = HUD

local MAX_PIPS = 4
HUD.abStacks = 0
HUD.abExpire = 0
HUD.abDuration = 8
HUD.barStaticVal = nil
HUD.cdButtons = {}
HUD.cdPool = {} -- #16 Frame pool — zero leaks on RebuildCooldowns!
local cdWasReady = {}
local cdFlashEnd = {}

function HUD:Init()
    if self.abFrame then return end

    -- ========================================================
    -- 1. Spec Resource HUD (Arcane Blast / Heating Up / FoF) + 5SR & 2s Mana Ticker
    -- ========================================================
    local ab = CreateFrame("Frame", "VRKMageArcaneBlastFrame", UIParent, "BackdropTemplate")
    ab:SetSize(176, 52)
    ab:SetPoint("CENTER", UIParent, "CENTER", 0, -90)
    ab:SetFrameStrata("MEDIUM")
    ab:SetClampedToScreen(true)
    ab:SetMovable(true)
    ab:EnableMouse(false)
    ab:RegisterForDrag("LeftButton")
    ab:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    ab:SetBackdropColor(0.06, 0.05, 0.11, 0.84)
    ab:SetBackdropBorderColor(0.55, 0.35, 0.90, 0.85)
    ab:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    ab:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "abPos") end
    end)

    local header = ab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header:SetPoint("TOPLEFT", ab, "TOPLEFT", 6, -4)
    header:SetText("|cffc084ffArcane Blast|r")
    self.abHeader = header

    local costText = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    costText:SetPoint("TOPRIGHT", ab, "TOPRIGHT", -6, -4)
    costText:SetTextColor(0.45, 0.82, 1.0)
    self.abCostText = costText

    self.pips = {}
    for i = 1, MAX_PIPS do
        local pip = ab:CreateTexture(nil, "ARTWORK")
        pip:SetSize(36, 10)
        pip:SetPoint("TOPLEFT", ab, "TOPLEFT", 7 + (i - 1) * 41, -18)
        pip:SetTexture("Interface\\Buttons\\WHITE8x8")
        pip:SetVertexColor(0.18, 0.16, 0.25, 0.85)
        self.pips[i] = pip
    end

    -- Spec decay bar with numeric timer (#66, #67)
    local bar = CreateFrame("StatusBar", nil, ab)
    bar:SetSize(162, 7)
    bar:SetPoint("TOP", ab, "TOP", 0, -31)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    bar:SetStatusBarColor(0.75, 0.40, 1.0, 1.0)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    self.abBar = bar

    local barBg = bar:CreateTexture(nil, "BACKGROUND")
    barBg:SetAllPoints()
    barBg:SetColorTexture(0.12, 0.10, 0.18, 0.9)

    local barTim = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    barTim:SetPoint("CENTER", bar, "CENTER", 0, 0)
    barTim:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    self.abBarTimer = barTim

    -- #56 & #57 5-Second Rule + 2s Mana Ticker Spark Bar
    local fsr = CreateFrame("StatusBar", nil, ab)
    fsr:SetSize(162, 5)
    fsr:SetPoint("BOTTOM", ab, "BOTTOM", 0, 5)
    fsr:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    fsr:SetStatusBarColor(0.28, 0.68, 1.0, 0.95)
    fsr:SetMinMaxValues(0, 1)
    fsr:SetValue(0)
    self.fsrBar = fsr

    local fsrBg = fsr:CreateTexture(nil, "BACKGROUND")
    fsrBg:SetAllPoints()
    fsrBg:SetColorTexture(0.08, 0.08, 0.14, 0.92)

    local spark = fsr:CreateTexture(nil, "OVERLAY")
    spark:SetSize(4, 7)
    spark:SetColorTexture(1, 1, 1, 0.95)
    self.fsrSpark = spark

    ab:Hide()
    self.abFrame = ab

    -- ========================================================
    -- 2. Extended Cooldown Strip (Spells + Optional + Items + Racials)
    -- ========================================================
    local cd = CreateFrame("Frame", "VRKMageCooldownStrip", UIParent, "BackdropTemplate")
    cd:SetSize(220, 38)
    cd:SetPoint("CENTER", UIParent, "CENTER", 0, -138)
    cd:SetFrameStrata("MEDIUM")
    cd:SetClampedToScreen(true)
    cd:SetMovable(true)
    cd:EnableMouse(false)
    cd:RegisterForDrag("LeftButton")
    cd:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    cd:SetBackdropColor(0.05, 0.06, 0.10, 0.72)
    cd:SetBackdropBorderColor(0.30, 0.55, 0.85, 0.70)
    cd:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    cd:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "cdPos") end
    end)

    self.cdFrame = cd
    self:RebuildCooldowns()
    self:ApplySettings()
end

local function AcquireCDSlot(parent, idx)
    local slot = HUD.cdPool[idx]
    if not slot then
        slot = CreateFrame("Button", nil, parent)
        slot:SetSize(28, 28)
        slot:RegisterForClicks("LeftButtonUp")

        local tex = slot:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints()
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        slot.tex = tex

        local flash = slot:CreateTexture(nil, "OVERLAY")
        flash:SetPoint("TOPLEFT", -3, 3)
        flash:SetPoint("BOTTOMRIGHT", 3, -3)
        flash:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        flash:SetBlendMode("ADD")
        flash:SetVertexColor(0.3, 1.0, 0.7, 0)
        slot.flash = flash

        local cdText = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cdText:SetPoint("CENTER", slot, "CENTER", 0, 0)
        cdText:SetShadowOffset(1, -1)
        cdText:SetShadowColor(0, 0, 0, 1)
        slot.cdText = cdText

        -- #70 Click-to-announce cooldown in party/raid
        slot:SetScript("OnClick", function(s)
            if not s.entryName then return end
            local ready, rem = true, 0
            if s.kind == "item" and s.activeItemID then
                local st, dur = NS.GetItemCooldownSafe(s.activeItemID)
                if dur > 1.5 then
                    rem = math.max(0, (st + dur) - GetTime())
                    ready = rem <= 0.05
                end
            elseif s.kind == "trinket" then
                local st, dur = 0, 0
                if GetInventoryItemCooldown then
                    local ok, a, b = pcall(GetInventoryItemCooldown, "player", s.invSlot)
                    st = ok and NS.Readable(a) or 0
                    dur = ok and NS.Readable(b) or 0
                end
                if dur > 1.5 then
                    rem = math.max(0, (st + dur) - GetTime())
                    ready = rem <= 0.05
                end
            else
                ready, rem = NS.IsSpellReady(s.entryName)
            end
            local msg = ready
                and string.format("[VRK Mage] %s is READY!", s.entryName)
                or string.format("[VRK Mage] %s ready in %ds.", s.entryName, math.ceil(rem))
            if IsInRaid and IsInRaid() then pcall(SendChatMessage, msg, "RAID")
            elseif IsInGroup and IsInGroup() then pcall(SendChatMessage, msg, "PARTY")
            else NS.Print(msg) end
        end)

        HUD.cdPool[idx] = slot
    end
    return slot
end

local function LayoutCDSlots(slots)
    local cfg = VRKMageDB or {}
    local iconSize = 28
    local pad = 5
    local layout = cfg.cdLayout or "horizontal"
    local count = #slots
    if count == 0 then return end

    local cols = count
    local rows = 1
    if layout == "vertical" then
        cols = 1
        rows = count
    elseif layout == "grid" then
        cols = math.min(count, math.max(3, math.ceil(count / 2)))
        rows = math.ceil(count / cols)
    end

    HUD.cdFrame:SetSize(cols * iconSize + (cols + 1) * pad, rows * iconSize + (rows + 1) * pad)
    for i = 1, count do
        local c = (i - 1) % cols
        local r = math.floor((i - 1) / cols)
        local s = slots[i]
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", HUD.cdFrame, "TOPLEFT", pad + c * (iconSize + pad), -(pad + r * (iconSize + pad)))
    end
end

function HUD:RebuildCooldowns()
    if not self.cdFrame then return end
    local cfg = VRKMageDB or {}

    for i = 1, #self.cdPool do
        self.cdPool[i]:Hide()
    end
    wipe(self.cdButtons)

    local entries = {}
    for i = 1, #NS.CORE_COOLDOWNS do
        local def = NS.CORE_COOLDOWNS[i]
        if (not def.optional or cfg.cdShowExtra) and NS.IsSpellKnownByName(def.name) then
            local _, icon = NS.GetSpellInfoSafe(def.name)
            entries[#entries + 1] = { kind = "spell", name = def.name, icon = icon or def.fallbackIcon, major = def.major }
        end
    end

    -- #59 Racial cooldowns
    if cfg.cdShowRacials ~= false then
        for i = 1, #NS.RACIAL_COOLDOWNS do
            local r = NS.RACIAL_COOLDOWNS[i]
            if NS.IsSpellKnownByName(r.name) then
                local _, icon = NS.GetSpellInfoSafe(r.name)
                entries[#entries + 1] = { kind = "spell", name = r.name, icon = icon or r.fallbackIcon, major = true }
            end
        end
    end

    -- #58 Key consumable & trinket item cooldowns
    if cfg.cdShowItems ~= false then
        for i = 1, #NS.TRACKED_ITEM_COOLDOWNS do
            local t = NS.TRACKED_ITEM_COOLDOWNS[i]
            local foundID = nil
            for j = 1, #t.ids do
                if NS.GetItemCountSafe(t.ids[j]) > 0 then foundID = t.ids[j]; break end
            end
            if foundID then
                entries[#entries + 1] = {
                    kind = "item",
                    name = t.label,
                    activeItemID = foundID,
                    icon = NS.GetItemIconSafe(foundID) or t.fallbackIcon,
                }
            end
        end
        for invSlot = 13, 14 do
            local okI, itemID = pcall(GetInventoryItemID, "player", invSlot)
            itemID = okI and NS.Readable(itemID) or nil
            if type(itemID) == "number" and itemID > 0 and GetItemSpell then
                local okS, spName = pcall(GetItemSpell, itemID)
                if okS and NS.Readable(spName) then
                    entries[#entries + 1] = {
                        kind = "trinket",
                        name = "T" .. (invSlot - 12),
                        invSlot = invSlot,
                        icon = NS.GetItemIconSafe(itemID) or "Interface\\Icons\\INV_Jewelry_TrinketPVP_01",
                    }
                end
            end
        end
    end

    if #entries == 0 then
        self.cdFrame:Hide()
        return
    end

    for i = 1, #entries do
        local def = entries[i]
        local slot = AcquireCDSlot(self.cdFrame, i)
        slot.tex:SetTexture(def.icon)
        slot.kind = def.kind
        slot.entryName = def.name
        slot.activeItemID = def.activeItemID
        slot.invSlot = def.invSlot
        slot.major = def.major
        slot.flash:SetVertexColor(0.3, 1.0, 0.7, 0)
        slot:Show()
        self.cdButtons[i] = slot
    end

    LayoutCDSlots(self.cdButtons)
end

function HUD:ApplySettings()
    if not VRKMageDB then return end
    local cfg = VRKMageDB

    if self.abFrame then
        self.abFrame:SetScale(cfg.scale or 1.0)
        self.abFrame:EnableMouse(not cfg.locked)
        if cfg.abPos and cfg.abPos.point then
            self.abFrame:ClearAllPoints()
            self.abFrame:SetPoint(cfg.abPos.point, UIParent, cfg.abPos.relPoint or cfg.abPos.point, cfg.abPos.x or 0, cfg.abPos.y or -90)
        end
        if self.fsrBar then
            self.fsrBar:SetShown(cfg.show5SRBar ~= false)
        end
    end

    if self.cdFrame then
        self.cdFrame:SetScale(cfg.scale or 1.0)
        self.cdFrame:EnableMouse(not cfg.locked)
        if cfg.cdPos and cfg.cdPos.point then
            self.cdFrame:ClearAllPoints()
            self.cdFrame:SetPoint(cfg.cdPos.point, UIParent, cfg.cdPos.relPoint or cfg.cdPos.point, cfg.cdPos.x or 0, cfg.cdPos.y or -138)
        end
        -- #68 Icon-only minimalist toggle
        if cfg.cdIconOnly then
            self.cdFrame:SetBackdropColor(0, 0, 0, 0)
            self.cdFrame:SetBackdropBorderColor(0, 0, 0, 0)
        else
            self.cdFrame:SetBackdropColor(0.05, 0.06, 0.10, 0.72)
            self.cdFrame:SetBackdropBorderColor(0.30, 0.55, 0.85, 0.70)
        end
        self:RebuildCooldowns()
    end
end

local function LayoutPips(count)
    local totalW = 162
    local gap = 4
    local pipW = math.floor((totalW - (count - 1) * gap) / count)
    for i = 1, MAX_PIPS do
        local pip = HUD.pips[i]
        if i <= count then
            pip:ClearAllPoints()
            pip:SetSize(pipW, 10)
            pip:SetPoint("TOPLEFT", HUD.abFrame, "TOPLEFT", 7 + (i - 1) * (pipW + gap), -18)
            pip:Show()
        else
            pip:Hide()
        end
    end
end

function HUD:UpdateArcaneBlast(debuffs, buffs, targetDebuffs)
    local cfg = VRKMageDB or {}
    local unlocked = not cfg.locked
    if cfg.showArcaneBlast == false then
        self.abFrame:Hide()
        return
    end

    local spec = NS.GetActiveSpec()
    self.barStaticVal = nil

    -- FIRE SPEC HUD: Heating Up (3 pips) / Hot Streak + Combustion + Scorch stacks (#64)
    if spec == "FIRE" then
        LayoutPips(3)
        self.abFrame:SetBackdropBorderColor(0.95, 0.45, 0.14, 0.85)
        self.abBar:SetStatusBarColor(1.00, 0.50, 0.14, 1.0)

        local hot = buffs and (buffs["hot streak"] or buffs["instant pyroblast"])
        local heat = buffs and buffs["heating up"]
        local comb = buffs and buffs["combustion"]
        local sc = targetDebuffs and (targetDebuffs["fire vulnerability"] or targetDebuffs["improved scorch"])
        local scStacks = sc and math.min(5, math.max(1, sc.stacks or 1)) or 0
        local stacks, exp, dur = 0, 0, 10

        if hot then
            stacks, exp, dur = 3, hot.expire or 0, (hot.duration and hot.duration > 0) and hot.duration or 10
        elseif heat then
            stacks, exp, dur = math.min(3, math.max(1, heat.stacks or 1)), heat.expire or 0, (heat.duration and heat.duration > 0) and heat.duration or 10
        end

        self.abStacks, self.abExpire, self.abDuration = stacks, exp, dur
        if stacks > 0 or comb or scStacks > 0 or unlocked then
            self.abFrame:Show()
        else
            self.abFrame:Hide()
            return
        end

        for i = 1, 3 do
            if i <= stacks then
                self.pips[i]:SetVertexColor(stacks >= 3 and 1.00 or 1.00, stacks >= 3 and 0.82 or 0.45, stacks >= 3 and 0.18 or 0.12, 1.0)
            else
                self.pips[i]:SetVertexColor(0.22, 0.14, 0.12, 0.85)
            end
        end

        if stacks >= 3 then self.abHeader:SetText("|cffffcc22PYROBLAST READY!|r")
        elseif stacks > 0 then self.abHeader:SetText("|cffff7a29Heating Up x" .. stacks .. "|r")
        elseif scStacks > 0 then self.abHeader:SetText("|cffff9944Scorch " .. scStacks .. "/5|r")
        else self.abHeader:SetText("|cffff7a29Fire HUD|r") end

        if comb then
            self.abCostText:SetText("|cffffdd44Combust" .. ((comb.stacks and comb.stacks > 0) and (" x" .. comb.stacks) or "") .. "|r")
        elseif scStacks > 0 and sc and sc.expire then
            self.abCostText:SetText(string.format("|cffffaa55Sc:%.0fs|r", math.max(0, sc.expire - GetTime())))
        else
            self.abCostText:SetText("")
        end
        return
    end

    -- FROST SPEC HUD: Fingers of Frost (2 pips) + Winter's Chill + Ice Barrier Timer (#65, #67)
    if spec == "FROST" then
        LayoutPips(2)
        self.abFrame:SetBackdropBorderColor(0.30, 0.82, 1.00, 0.85)
        self.abBar:SetStatusBarColor(0.35, 0.88, 1.00, 1.0)

        local fof = buffs and buffs["fingers of frost"]
        local fofStacks = fof and math.min(2, math.max(1, fof.stacks or 1)) or 0
        local bf = buffs and (buffs["brain freeze"] or buffs["fireball!"])
        local barrier = buffs and buffs["ice barrier"]
        local wc = targetDebuffs and targetDebuffs["winter's chill"]
        local wcStacks = wc and math.min(5, math.max(1, wc.stacks or 1)) or 0
        local inCombat = InCombatLockdown and InCombatLockdown()

        self.abStacks = fofStacks
        if fof then
            self.abExpire = fof.expire or 0
            self.abDuration = (fof.duration and fof.duration > 0) and fof.duration or 15
        elseif bf then
            self.abExpire = bf.expire or 0
            self.abDuration = (bf.duration and bf.duration > 0) and bf.duration or 15
        else
            self.abExpire = 0
            self.barStaticVal = wcStacks / 5
        end

        if fofStacks > 0 or bf or wcStacks > 0 or inCombat or unlocked then
            self.abFrame:Show()
        else
            self.abFrame:Hide()
            return
        end

        for i = 1, 2 do
            if i <= fofStacks then
                self.pips[i]:SetVertexColor(fofStacks == 1 and 0.25 or 0.35, fofStacks == 1 and 1.00 or 0.85, fofStacks == 1 and 0.85 or 1.00, 1.0)
            else
                self.pips[i]:SetVertexColor(0.12, 0.18, 0.24, 0.85)
            end
        end

        if bf then self.abHeader:SetText("|cff66eeffBRAIN FREEZE!|r")
        elseif fofStacks == 1 then self.abHeader:SetText("|cff33ffddFoF x1 LANCE!|r")
        elseif fofStacks >= 2 then self.abHeader:SetText("|cff59e0ffFoF x" .. fofStacks .. " Shatter|r")
        elseif wcStacks > 0 then self.abHeader:SetText("|cff69ccf0Winter's Chill x" .. wcStacks .. "|r")
        else self.abHeader:SetText("|cff59e0ffFrost HUD|r") end

        if NS.IsSpellKnownByName("Ice Barrier") then
            if barrier and type(barrier.expire) == "number" and barrier.expire > GetTime() then
                self.abCostText:SetText(string.format("|cff33ff99IB %.0fs|r", barrier.expire - GetTime()))
            elseif barrier then
                self.abCostText:SetText("|cff33ff99Barrier|r")
            else
                self.abCostText:SetText("|cffff5555No Barrier!|r")
            end
        else
            self.abCostText:SetText("")
        end
        return
    end

    -- ARCANE SPEC HUD: Arcane Blast Stacks (4 pips) + Cumulative Cost (#55) + Decay Timer (#66)
    LayoutPips(4)
    self.abFrame:SetBackdropBorderColor(0.55, 0.35, 0.90, 0.85)
    self.abBar:SetStatusBarColor(0.75, 0.40, 1.0, 1.0)

    local ab = (debuffs and debuffs["arcane blast"]) or (buffs and buffs["arcane blast"])
    if ab then
        self.abStacks = math.max(1, ab.stacks or 1)
        self.abExpire = ab.expire or 0
        self.abDuration = (ab.duration and ab.duration > 0) and ab.duration or 8
    else
        self.abStacks = 0
        self.abExpire = 0
    end

    if self.abStacks > 0 or unlocked or (cfg.show5SRBar ~= false and NS.GetFiveSecondRuleRemaining() > 0) then
        self.abFrame:Show()
    else
        self.abFrame:Hide()
        return
    end

    for i = 1, MAX_PIPS do
        if i <= self.abStacks then
            if self.abStacks >= 3 then
                self.pips[i]:SetVertexColor(1.00, 0.35, 0.55, 1.0)
            else
                self.pips[i]:SetVertexColor(0.75, 0.42, 1.00, 1.0)
            end
        else
            self.pips[i]:SetVertexColor(0.18, 0.16, 0.25, 0.85)
        end
    end

    local cost = NS.GetSpellManaCost("Arcane Blast")
    if self.abStacks >= 3 then
        self.abHeader:SetText("|cffff6688AB x" .. self.abStacks .. " DUMP!|r")
    elseif self.abStacks > 0 then
        self.abHeader:SetText("|cffc084ffArcane Blast x" .. self.abStacks .. "|r")
    else
        self.abHeader:SetText("|cffc084ffArcane Blast|r")
    end

    if cost and cost > 0 then
        local curM = NS.GetPlayerManaSafe()
        local castsLeft = math.floor(curM / cost)
        -- Estimate cumulative remaining cost up to 4 stacks
        local cum = 0
        local mult = 1.0
        for s = self.abStacks + 1, 4 do
            cum = cum + math.floor(cost * mult)
            mult = mult + 0.5
        end
        local cumStr = (self.abStacks < 4 and cum > cost) and ("/" .. cum) or ""
        if castsLeft <= 1 then
            self.abCostText:SetText(string.format("|cffff5555%dm%s (%d)|r", cost, cumStr, castsLeft))
        elseif castsLeft <= 3 then
            self.abCostText:SetText(string.format("|cffffcc44%dm%s (%d)|r", cost, cumStr, castsLeft))
        else
            self.abCostText:SetText(string.format("%dm%s (%d)", cost, cumStr, castsLeft))
        end
    else
        self.abCostText:SetText("")
    end
end

-- #63 Smooth frame-rate decay + 5SR + 2s Mana Ticker spark!
function HUD:OnFrameUpdate()
    local now = GetTime()
    if self.abFrame and self.abFrame:IsShown() then
        if self.barStaticVal ~= nil then
            self.abBar:SetValue(self.barStaticVal)
            self.abBarTimer:SetText("")
        elseif self.abExpire > 0 then
            local rem = self.abExpire - now
            if rem > 0 then
                self.abBar:SetValue(math.min(1, rem / self.abDuration))
                self.abBarTimer:SetText(string.format("%.1fs", rem))
            else
                self.abBar:SetValue(0)
                self.abBarTimer:SetText("")
            end
        else
            self.abBar:SetValue(0)
            self.abBarTimer:SetText("")
        end

        if self.fsrBar and self.fsrBar:IsShown() then
            local fsrRem = NS.GetFiveSecondRuleRemaining()
            if fsrRem > 0 then
                self.fsrBar:SetStatusBarColor(1.0, 0.62, 0.20, 0.92)
                self.fsrBar:SetValue(fsrRem / 5.0)
                self.fsrSpark:Hide()
            else
                self.fsrBar:SetStatusBarColor(0.22, 0.68, 1.0, 0.45)
                self.fsrBar:SetValue(1.0)
                local p = NS.GetManaTickProgress()
                self.fsrSpark:ClearAllPoints()
                self.fsrSpark:SetPoint("CENTER", self.fsrBar, "LEFT", p * self.fsrBar:GetWidth(), 0)
                self.fsrSpark:Show()
            end
        end
    end
end

local function GetEntryCooldown(slot, now)
    if slot.kind == "item" and slot.activeItemID then
        local s, d = NS.GetItemCooldownSafe(slot.activeItemID)
        if d <= 1.5 then return true, 0 end
        local rem = (s + d) - now
        return rem <= 0.05, math.max(0, rem)
    elseif slot.kind == "trinket" and GetInventoryItemCooldown then
        local ok, s, d = pcall(GetInventoryItemCooldown, "player", slot.invSlot)
        s = ok and NS.Readable(s) or 0
        d = ok and NS.Readable(d) or 0
        if d <= 1.5 then return true, 0 end
        local rem = (s + d) - now
        return rem <= 0.05, math.max(0, rem)
    end
    return NS.IsSpellReady(slot.entryName)
end

function HUD:OnUpdate()
    local cfg = VRKMageDB or {}
    if not self.cdFrame then return end
    if cfg.showCooldownStrip == false or #self.cdButtons == 0 then
        self.cdFrame:Hide()
        return
    end

    local inCombat = InCombatLockdown and InCombatLockdown()
    if cfg.combatOnlyCD and not inCombat and cfg.locked then
        self.cdFrame:Hide()
        return
    end
    self.cdFrame:Show()

    local now = GetTime()
    local needResort = false
    for i = 1, #self.cdButtons do
        local slot = self.cdButtons[i]
        local ready, rem = GetEntryCooldown(slot, now)
        local key = slot.entryName
        local prev = cdWasReady[key]
        slot.isReady = ready
        slot.remTime = rem

        if ready then
            if prev == false and cfg.cdReadyFlash ~= false then
                cdFlashEnd[key] = now + 1.2
                if slot.major then
                    NS.PlaySoundKey("ping")
                    if NS.HUDPolish and NS.HUDPolish.ShowCDReadyPopup then
                        NS.HUDPolish:ShowCDReadyPopup(key, slot.tex:GetTexture())
                    end
                end
            end
            slot.tex:SetDesaturated(false)
            slot.tex:SetAlpha(1.0)
            slot.cdText:SetText("")
        else
            slot.tex:SetDesaturated(true)
            slot.tex:SetAlpha(0.45)
            if rem >= 60 then
                slot.cdText:SetText(string.format("%dm", math.ceil(rem / 60)))
            else
                slot.cdText:SetText(string.format("%.0f", rem))
            end
        end

        if prev ~= ready then
            needResort = true
        end
        cdWasReady[key] = ready

        local fe = cdFlashEnd[key] or 0
        if fe > now then
            slot.flash:SetVertexColor(0.3, 1.0, 0.7, (fe - now) / 1.2)
        else
            slot.flash:SetVertexColor(0.3, 1.0, 0.7, 0)
        end
    end

    -- #69 Ready-first optional sorting
    if needResort and cfg.cdSortReadyFirst then
        table.sort(self.cdButtons, function(a, b)
            if a.isReady ~= b.isReady then return a.isReady and not b.isReady end
            return (a.remTime or 0) < (b.remTime or 0)
        end)
        LayoutCDSlots(self.cdButtons)
    end
end
