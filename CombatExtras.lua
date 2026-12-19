local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local Extra = {}
NS.CombatExtras = Extra

-- ============================================================
-- Spell Cast History Strip (Last 4 Spells, filtered) + Boss Combat Alerts
-- Fixed #8 (Scorch boss-only), #9 (WC Cone of Cold range), #10 (Burst Sync HP/TTK)
-- Added #46 (Scorch stacks 1-5), #47 (Scorch stack-up prompt)
-- ============================================================
local historyIcons = {}
local historyQueue = {}
local lastWCChimeTarget = nil
local lastBurstSyncTime = 0

local IGNORED_CAST_PATTERNS = {
    "attack", "shoot", "mount", "hearthstone", "opening", "fishing",
    "mining", "herbalism", "skinning", "creating", "alchemy", "tailoring",
    "enchanting", "first aid", "cooking", "bandaging",
}

local function IsEliteOrBossTarget()
    if not UnitExists("target") then return false end
    local okC, cls = pcall(UnitClassification, "target")
    cls = okC and NS.Readable(cls) or nil
    if cls == "worldboss" or cls == "rareelite" or cls == "elite" then
        return true
    end
    local okL, lvl = pcall(UnitLevel, "target")
    lvl = okL and NS.Readable(lvl) or 0
    return type(lvl) == "number" and lvl < 0
end

local function GetTargetHPAndTTK()
    local hp = NS.Readable(UnitHealth("target"))
    local hpMax = NS.Readable(UnitHealthMax("target"))
    local pct = (type(hp) == "number" and type(hpMax) == "number" and hpMax > 0) and (hp / hpMax * 100) or 100
    local ttk = (NS.Rotation and NS.Rotation.lastTTK) or 999
    return pct, ttk
end

function Extra:Init()
    if self.histFrame then return end

    local f = CreateFrame("Frame", "VRKMageHistoryStrip", UIParent, "BackdropTemplate")
    f:SetSize(124, 32)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -304)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropColor(0.05, 0.04, 0.10, 0.72)
    f:SetBackdropBorderColor(0.45, 0.35, 0.75, 0.75)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "histPos") end
    end)

    for i = 1, 4 do
        local tex = f:CreateTexture(nil, "ARTWORK")
        tex:SetSize(24, 24)
        tex:SetPoint("LEFT", f, "LEFT", 6 + (i - 1) * 29, 0)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tex:SetAlpha(1.0 - (i - 1) * 0.18)
        tex:Hide()
        historyIcons[i] = tex
    end

    f:Hide()
    self.histFrame = f
    self:ApplySettings()
end

function Extra:ApplySettings()
    if not self.histFrame or not VRKMageDB then return end
    local cfg = VRKMageDB
    self.histFrame:SetScale(cfg.scale or 1.0)
    self.histFrame:EnableMouse(not cfg.locked)
    if cfg.histPos and cfg.histPos.point then
        self.histFrame:ClearAllPoints()
        self.histFrame:SetPoint(cfg.histPos.point, UIParent, cfg.histPos.relPoint or cfg.histPos.point, cfg.histPos.x or 0, cfg.histPos.y or -304)
    end
    if not cfg.locked then
        self.histFrame:Show()
    elseif cfg.showHistoryStrip == false or #historyQueue == 0 then
        self.histFrame:Hide()
    end
end

function Extra:RecordCast(spellIDOrName)
    if not self.histFrame or (VRKMageDB and VRKMageDB.showHistoryStrip == false) then return end
    local name, icon = NS.GetSpellInfoSafe(spellIDOrName)
    if not icon then return end
    if name then
        local low = string.lower(name)
        for i = 1, #IGNORED_CAST_PATTERNS do
            if string.find(low, IGNORED_CAST_PATTERNS[i], 1, true) then
                return
            end
        end
    end
    table.insert(historyQueue, 1, icon)
    if #historyQueue > 4 then table.remove(historyQueue, 5) end
    for i = 1, 4 do
        if historyQueue[i] then
            historyIcons[i]:SetTexture(historyQueue[i])
            historyIcons[i]:Show()
        else
            historyIcons[i]:Hide()
        end
    end
    self.histFrame:Show()
end

function Extra:EvaluateAlerts(buffs, targetDebuffs)
    local inCombat = InCombatLockdown and InCombatLockdown()
    if not inCombat or not UnitExists("target") or not UnitCanAttack("player", "target") or UnitIsDead("target") then
        return nil
    end

    local spec = NS.GetActiveSpec()
    local now = GetTime()
    local isBoss = IsEliteOrBossTarget()
    local hpPct, ttk = GetTargetHPAndTTK()

    -- #8 & #46/#47 Fire Scorch Refresh ONLY on Boss/Elite (with TTK > 10s!)
    if spec == "FIRE" and isBoss and ttk > 10 and targetDebuffs then
        local sc = targetDebuffs["fire vulnerability"] or targetDebuffs["improved scorch"]
        if sc and type(sc.expire) == "number" and sc.expire > now then
            local rem = sc.expire - now
            local stacks = sc.stacks or 1
            if rem <= 4.0 then
                return string.format("|cffff7a29REFRESH SCORCH (%d/5 — %.1fs left)!|r", stacks, rem), 1.0, 0.48, 0.14
            elseif stacks < 5 and hpPct > 30 and ttk > 20 then
                return string.format("|cffff9944STACK SCORCH (%d/5)!|r", stacks), 1.0, 0.60, 0.22
            end
        end
    end

    -- #9 Frost Winter's Chill 5/5 Audio Cue + Banner ONLY when Cone of Cold is in range!
    if spec == "FROST" and targetDebuffs then
        local wc = targetDebuffs["winter's chill"]
        local inCoCRange = false
        if CheckInteractDistance then
            local ok, close = pcall(CheckInteractDistance, "target", 3)
            inCoCRange = ok and NS.Readable(close) == true
        end
        if not inCoCRange and NS.IsSpellInRangeSafe("Cone of Cold", "target") then
            inCoCRange = CheckInteractDistance and false or true
        end
        if wc and (wc.stacks or 0) >= 5 and inCoCRange and NS.IsSpellKnownByName("Cone of Cold") and NS.IsSpellReady("Cone of Cold") then
            local guid = (UnitGUID and NS.Readable(UnitGUID("target"))) or "t"
            if lastWCChimeTarget ~= guid then
                lastWCChimeTarget = guid
                NS.PlaySoundKey("ping")
            end
            return "|cff44eeffWINTER'S CHILL 5/5 -> CONE OF COLD!|r", 0.30, 0.90, 1.0
        else
            lastWCChimeTarget = nil
        end
    end

    -- #10 Burst Sync Banner (AP + PoM both ready on Boss/Elite with HP > 25% & TTK > 12s!)
    if isBoss and hpPct > 25 and ttk > 12 and spec == "ARCANE"
        and NS.IsSpellKnownByName("Arcane Power") and NS.IsSpellKnownByName("Presence of Mind") then
        if NS.IsSpellReady("Arcane Power") and NS.IsSpellReady("Presence of Mind") and not (buffs and buffs["arcane power"]) then
            if (now - lastBurstSyncTime) >= 35 then
                lastBurstSyncTime = now
                return "|cffffd233BURST SYNC READY! (Arcane Power + PoM!)|r", 1.0, 0.80, 0.20
            end
        end
    end

    return nil
end
