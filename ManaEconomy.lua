local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- ManaEconomy.lua — Domain 4 (#261–#295)
-- Sparkline Graph, Regen/sec, Consumables Panel, 5SR Discipline, Shopping List
-- ============================================================
local ME = {}
NS.ManaEconomy = ME

local samples = {}
local sampleAccum = 0
local sparkBars = {}
local MAX_BARS = 24
ME.goldSpentSession = 0
ME.timeIn5SR = 0
ME.timeOut5SR = 0
ME.lastTickTime = 0
ME.prevManaPct = 100
ME.lowManaOOCRemindAt = 0

local ELIXIR_BUFFS = {
    "flask of supreme power", "flask of distilled wisdom", "greater arcane elixir",
    "arcane elixir", "elixir of frost power", "elixir of greater firepower",
    "brilliant wizard oil", "brilliant mana oil", "well fed", "runn tum tuber surprise",
    "nightfin soup", "sagefish delight",
}

local function CountIDs(list)
    local t = 0
    for i = 1, #list do t = t + NS.GetItemCountSafe(list[i]) end
    return t
end

function ME:Init()
    if self.graphFrame then return end

    -- #261 Compact 30s Mana Sparkline Graph
    local f = CreateFrame("Frame", "VRKMageManaGraph", UIParent, "BackdropTemplate")
    f:SetSize(136, 36)
    f:SetPoint("CENTER", UIParent, "CENTER", 170, -90)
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
    f:SetBackdropColor(0.04, 0.05, 0.12, 0.80)
    f:SetBackdropBorderColor(0.28, 0.62, 1.0, 0.78)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "manaGraphPos") end
    end)

    for i = 1, MAX_BARS do
        local bar = f:CreateTexture(nil, "ARTWORK")
        bar:SetWidth(4)
        bar:SetHeight(2)
        bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4 + (i - 1) * 5.2, 4)
        bar:SetColorTexture(0.25, 0.68, 1.0, 0.90)
        sparkBars[i] = bar
    end

    local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -3)
    lbl:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    self.label = lbl

    f:Hide()
    self.graphFrame = f

    -- #271 Active Consumables / Elixirs Expiry Strip
    local el = CreateFrame("Frame", "VRKMageConsumablesStrip", UIParent, "BackdropTemplate")
    el:SetSize(160, 18)
    el:SetPoint("TOP", f, "BOTTOM", 0, -2)
    el:SetFrameStrata("MEDIUM")
    el:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 6,
        insets   = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    el:SetBackdropColor(0.05, 0.04, 0.10, 0.75)
    el:SetBackdropBorderColor(0.55, 0.42, 0.90, 0.65)
    local eTxt = el:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    eTxt:SetPoint("CENTER")
    eTxt:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    self.elixirText = eTxt
    el:Hide()
    self.elixirFrame = el

    self:ApplySettings()
end

function ME:ApplySettings()
    if not self.graphFrame or not VRKMageDB then return end
    local cfg = VRKMageDB
    self.graphFrame:SetScale(cfg.scale or 1.0)
    self.graphFrame:EnableMouse(not cfg.locked)
    if cfg.manaGraphPos and cfg.manaGraphPos.point then
        self.graphFrame:ClearAllPoints()
        self.graphFrame:SetPoint(cfg.manaGraphPos.point, UIParent, cfg.manaGraphPos.relPoint or cfg.manaGraphPos.point, cfg.manaGraphPos.x or 170, cfg.manaGraphPos.y or -90)
    end
    local show = (not cfg.locked) or (cfg.showManaGraph == true)
    self.graphFrame:SetShown(show)
    if not show then self.elixirFrame:Hide() end
end

-- #262 Live Mana Regen/sec calculator
function ME:GetLiveRegenPerSec()
    local fsr = NS.GetFiveSecondRuleRemaining()
    local r = 0
    if GetManaRegen then
        local ok, baseR, castR = pcall(GetManaRegen)
        if ok then
            baseR, castR = NS.Readable(baseR), NS.Readable(castR)
            r = (fsr > 0) and (type(castR) == "number" and castR or 0) or (type(baseR) == "number" and baseR or 0)
        end
    end
    return r, (fsr > 0)
end

-- #266 Exact Conjure Water/Food casts left to reach 4 full stacks (80)
function ME:GetConjureQueueNeeded()
    local w = CountIDs(NS.CONJURED_WATER_IDS)
    local f = CountIDs(NS.CONJURED_FOOD_IDS)
    local perCast = math.min(20, math.max(2, (NS.Readable(UnitLevel("player")) or 10) - 2))
    local wNeed = math.max(0, 80 - w)
    local fNeed = math.max(0, 40 - f)
    return math.ceil(wNeed / perCast), math.ceil(fNeed / perCast), w, f
end

-- #276 OOM Recovery Sequence hint
function ME:GetOOMRecoverySequence()
    local now = GetTime()
    local seq = {}
    for i = 1, #NS.MANA_GEMS do
        local g = NS.MANA_GEMS[i]
        if NS.GetItemCountSafe(g.id) > 0 then
            local s, d = NS.GetItemCooldownSafe(g.id)
            if d <= 1.5 or (s + d - now) <= 0.1 then seq[#seq + 1] = "Gem" break end
        end
    end
    if NS.GetItemCountSafe(20520) > 0 or NS.GetItemCountSafe(12662) > 0 then
        local hp = NS.Readable(UnitHealth("player")) or 100
        local mx = NS.Readable(UnitHealthMax("player")) or 100
        if mx > 0 and (hp / mx * 100) > 50 then seq[#seq + 1] = "Rune" end
    end
    for i = 1, #NS.MANA_POTION_IDS do
        if NS.GetItemCountSafe(NS.MANA_POTION_IDS[i]) > 0 then
            local s, d = NS.GetItemCooldownSafe(NS.MANA_POTION_IDS[i])
            if d <= 1.5 or (s + d - now) <= 0.1 then seq[#seq + 1] = "Pot" break end
        end
    end
    if NS.IsSpellKnownByName("Evocation") and NS.IsSpellReady("Evocation") then seq[#seq + 1] = "Evo" end
    seq[#seq + 1] = "Wand"
    return table.concat(seq, " -> ")
end

-- #277 Shared Potion Cooldown check (Healing & Mana potions share 2m CD!)
function ME:GetSharedPotionCD()
    local now = GetTime()
    for _, list in ipairs({ NS.MANA_POTION_IDS, NS.HEALTH_POTION_IDS }) do
        for i = 1, #list do
            if NS.GetItemCountSafe(list[i]) > 0 then
                local s, d = NS.GetItemCooldownSafe(list[i])
                if d > 1.5 then
                    local rem = (s + d) - now
                    if rem > 0.1 then return rem end
                end
            end
        end
    end
    return 0
end

-- #281 Logout/city conjured item expiry reminder helper
function ME:CheckConjuredNotice()
    local w = CountIDs(NS.CONJURED_WATER_IDS)
    if w >= 60 then
        NS.Print(string.format("|cff55ccffNote:|r You have %d conjured waters — trade extras before logging out!", w))
    end
end

-- #293 Shopping List Generator (/vrkmage shoplist)
function ME:PrintShoppingList()
    local checks = {
        { name = "Rune of Teleportation", id = 17031, want = 10 },
        { name = "Rune of Portals",       id = 17032, want = 10 },
        { name = "Arcane Powder",         id = 17020, want = 20 },
        { name = "Light Feather",         id = 17056, want = 10 },
        { name = "Major Mana Potion",     id = 13444, want = 10 },
        { name = "Brilliant Wizard Oil",  id = 20749, want = 2 },
        { name = "Greater Arcane Elixir", id = 13454, want = 3 },
        { name = "Dark Rune",             id = 20520, want = 5 },
        { name = "LIP",                   id = 3387,  want = 3 },
    }
    NS.Print("|cff55ccff=== Raid Shopping List ===|r")
    local anyNeed = false
    for i = 1, #checks do
        local c = checks[i]
        local have = NS.GetItemCountSafe(c.id, true)
        if have < c.want then
            anyNeed = true
            NS.Print(string.format("  Buy |cffffcc33%dx|r %s (have %d / %d)", c.want - have, c.name, have, c.want))
        end
    end
    if not anyNeed then
        NS.Print("  |cff33ff99Fully stocked for raid!|r")
    end
end

-- #280 5SR Discipline Score
function ME:Get5SRDisciplinePct()
    local tot = self.timeIn5SR + self.timeOut5SR
    if tot <= 1 then return 0 end
    return (self.timeOut5SR / tot) * 100
end

function ME:OnSlowTick(buffs)
    local now = GetTime()
    local curM, maxM, pctM = NS.GetPlayerManaSafe()
    local inCombat = InCombatLockdown and InCombatLockdown()

    if self.lastTickTime > 0 then
        local dt = math.max(0, math.min(1.0, now - self.lastTickTime))
        if inCombat then
            if NS.GetFiveSecondRuleRemaining() > 0 then self.timeIn5SR = self.timeIn5SR + dt
            else self.timeOut5SR = self.timeOut5SR + dt end
        end
    end
    self.lastTickTime = now

    sampleAccum = sampleAccum + 0.2
    if sampleAccum >= 1.25 then
        sampleAccum = 0
        samples[#samples + 1] = pctM
        if #samples > MAX_BARS then table.remove(samples, 1) end
    end

    if self.graphFrame and self.graphFrame:IsShown() then
        local n = #samples
        for i = 1, MAX_BARS do
            local val = samples[i] or 0
            local h = math.max(2, (val / 100) * 24)
            sparkBars[i]:SetHeight(h)
            if val <= 20 then sparkBars[i]:SetColorTexture(1.0, 0.30, 0.25, 0.92)
            elseif val <= 45 then sparkBars[i]:SetColorTexture(1.0, 0.78, 0.25, 0.90)
            else sparkBars[i]:SetColorTexture(0.25, 0.72, 1.0, 0.90) end
            sparkBars[i]:SetShown(i <= n or (VRKMageDB and not VRKMageDB.locked))
        end
        local rps, in5 = self:GetLiveRegenPerSec()
        self.label:SetText(string.format("%.0f%% | %.0f mp/s%s", pctM, rps, in5 and " (5SR)" or ""))

        -- #271 Show shortest active elixir/buff countdown
        local bestName, bestRem = nil, 99999
        if buffs then
            for i = 1, #ELIXIR_BUFFS do
                local b = buffs[ELIXIR_BUFFS[i]]
                if b and type(b.expire) == "number" and b.expire > now then
                    local rem = b.expire - now
                    if rem < bestRem then bestRem = rem; bestName = ELIXIR_BUFFS[i] end
                end
            end
        end
        if bestName then
            self.elixirText:SetText(string.format("|cffffcc55%s: %.0fm|r", string.sub(bestName, 1, 16), bestRem / 60))
            self.elixirFrame:Show()
        else
            self.elixirFrame:Hide()
        end
    end

    -- #288 Enemy Mana Burn warning check
    if inCombat and UnitExists("target") and UnitCanAttack("player", "target") then
        local c = NS.GetUnitCastSafe("target")
        if type(c) == "string" and string.find(string.lower(c), "mana burn", 1, true) then
            if NS.Alerts then NS.Alerts:ShowToast("|cffff22ffINCOMING MANA BURN -> KICK!|r", 2) end
        end
    end

    -- #275 OOC Drink reminder at <60% mana
    if not inCombat and pctM < 60 and (now - self.lowManaOOCRemindAt) >= 45 and buffs and not buffs["drink"] and not buffs["refreshment"] then
        self.lowManaOOCRemindAt = now
    end
    self.prevManaPct = pctM
end

function ME:PrintManaReport()
    local rps, in5 = self:GetLiveRegenPerSec()
    local wC, fC, wH, fH = self:GetConjureQueueNeeded()
    local potCD = self:GetSharedPotionCD()
    NS.Print("|cff55ccff=== VRK Mage Mana Economy ===|r")
    NS.Print(string.format("  Live Regen: %.1f mp/s (%s) | 5SR Discipline: %.0f%%", rps, in5 and "IN 5SR" or "FULL REGEN", self:Get5SRDisciplinePct()))
    NS.Print(string.format("  OOM Sequence: |cff33ff99%s|r | Shared Pot CD: %s", self:GetOOMRecoverySequence(), potCD > 0 and string.format("%.0fs", potCD) or "READY"))
    NS.Print(string.format("  Water: %d (need ~%d casts for 80) | Food: %d (need ~%d casts for 40)", wH, wC, fH, fC))
end
