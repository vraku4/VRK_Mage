local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- ArcaneMasteryPlus.lua — VRK_Mage v6.8.0 (#1051–#1070)
-- #1051 AB-to-MB Spell-Queue Safe Predictor (150ms post-AB window)
-- #1052 Dry-Streak Probability Gauge (1 - 0.6^n for 40% MB proc)
-- #1053 AB Stack Reset Decision Meter (Wait 8s vs AM(MB) vs Barrage)
-- #1054 Haste-Adjusted AB Cast-Time vs Remaining AB Debuff Check
-- #1055 Arcane Missiles 1/5..5/5 Volley Progress Overlay
-- #1056 Hardcast-AM Warning (channeling AM without MB/CC)
-- #1057 Double-Proc Overlap Resolver (CC + MB -> "AM FIRST -> AB FREE")
-- #1058 MB Remaining-GCD Safety Border (<2.5s urgent pulse)
-- #1059 AB Stack Ramp Cumulative Mana Cost Tracker
-- #1060 Exact-Kill AB Stack Limiter (caps AB via TTK + cast time)
-- #1061 Target Mana-Target Burn Calculator (BURN -> CONSERVE %)
-- #1062 Boss Bloodlust / Heroism / PI MEGA-BURN Detector
-- #1063 Evocation Full-Tick Optimal Mana Trigger (no overcap)
-- #1064 Evocation Movement / Raid-Mechanic Risk Check
-- #1065 Interrupted-Evocation Loss Tracker
-- #1066 Burn-Phase Mini-Scorecard (per Arcane Power cycle)
-- #1067 AP + Pot + Gem + Trinket Single-Window Planner ("ALIGN IN Xs")
-- #1068 Dynamic Conserve-Stack Tuner (regen/Mage Armor/Wisdom/Tide)
-- #1069 OOM Recovery Countdown Timer (seconds until AB0->AM reset)
-- #1070 Compact Movable AUTO|BURN|CONS|TRASH Mode Pill
-- ============================================================
local AM = {}
NS.ArcaneMasteryPlus = AM

local lastABFinishAt = 0
local dryStreakAB = 0
local chainManaSunk = 0
local chainStacks = 0
local lastMBActive = false
local mbAppearedAt = 0
local mbReactionTimes = {} -- ms samples (#1107 consumes this too)
AM.mbReactions = mbReactionTimes

local lastPlayerHitAt = 0
local evoActive = false
local evoStartT = 0
local evoStartMana = 0
local evoExpectedDur = 8.0
local evoLostHistory = {}

local amChanActive = false
local amChanStart = 0
local amChanEnd = 0
local amChanWasMB = false

local apCycle = { active = false, startT = 0, startMana = 0, ab = 0, mb = 0, wasted = 0 }
local lastQueueWarn = 0
local lastHardcastWarn = 0
local lastDoubleProcWarn = 0
local lastAPDropWarn = 0

local MODES = { "auto", "burn", "conserve", "trash" }
local MODE_LABELS = { auto = "AUTO", burn = "BURN", conserve = "CONS", trash = "TRASH" }
local MODE_COLORS = {
    auto = "|cff69ccf0AUTO|r",
    burn = "|cffff44ffBURN|r",
    conserve = "|cffffcc33CONS|r",
    trash = "|cff88ff88TRASH|r",
}

local function GetBias()
    -- #1103 Trade-off slider 0 (Safe Mana) .. 100 (Max Burst), default 50
    local v = VRKMageDB and tonumber(VRKMageDB.arcaneBurstBias) or 50
    return math.max(0, math.min(100, v))
end

local function GetSpellCastTimeSec(spellName, fallback)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellName)
        if ok and type(info) == "table" then
            local ct = NS.Readable(info.castTime)
            if type(ct) == "number" and ct > 0 then return ct / 1000 end
        end
    elseif GetSpellInfo then
        local ok, _, _, _, ct = pcall(GetSpellInfo, spellName)
        ct = ok and NS.Readable(ct) or nil
        if type(ct) == "number" and ct > 0 then return ct / 1000 end
    end
    return fallback or 2.5
end

-- #1052 Dry-Streak Probability Gauge (40% MB proc chance per AB)
function AM:GetDryStreakInfo()
    local prob = (1 - (0.6 ^ dryStreakAB)) * 100
    return dryStreakAB, math.min(99.9, prob)
end

-- #1051 AB-to-MB Spell-Queue Safe Predictor
function AM:IsInMBQueueWindow()
    if lastABFinishAt <= 0 then return false, 0 end
    local rem = (lastABFinishAt + 0.18) - GetTime()
    return rem > 0, math.max(0, rem)
end

-- #1053 AB Stack Reset Decision Meter
function AM:GetResetDecision(stacks, abRem)
    stacks = stacks or 0
    if stacks <= 0 then return "CLEAN (AB0)" end
    local base = NS.GetSpellManaCost("Arcane Blast") or 195
    local costWait = base * 3
    local costChain = (base * (1 + 0.5 * math.min(4, stacks))) * 3
    local save = math.max(0, costChain - costWait)
    if NS.Procs and NS.Procs.cachedMBActive then
        return string.format("CLEAR WITH AM(MB)! (saves ~%.0f MP)", save)
    elseif NS.IsSpellKnownByName("Arcane Barrage") and NS.IsSpellReady("Arcane Barrage") then
        return string.format("CLEAR WITH BARRAGE (saves ~%.0f MP)", save)
    elseif abRem and abRem <= 3.0 and stacks >= 3 then
        return string.format("LET DECAY (%.1fs -> saves ~%.0f MP)", abRem, save)
    end
    return string.format("HOLD/AM SOON (sunk %.0f MP)", chainManaSunk)
end

-- #1054 Haste-Adjusted AB Cast-Time vs Remaining Debuff Duration
function AM:CanRefreshABBeforeDrop(buffs)
    local ab = buffs and buffs["arcane blast"]
    if not ab or type(ab.expire) ~= "number" then return true, 0, GetSpellCastTimeSec("Arcane Blast", 2.5) end
    local rem = math.max(0, ab.expire - GetTime())
    local ct = GetSpellCastTimeSec("Arcane Blast", 2.5)
    return rem >= (ct + 0.1), rem, ct
end

-- #1055 Arcane Missiles 5-Tick Volley Progress
function AM:GetAMVolleyTick()
    if not amChanActive or amChanEnd <= amChanStart then return 0, 0, amChanWasMB end
    local dur = amChanEnd - amChanStart
    local prog = math.max(0, math.min(1, (GetTime() - amChanStart) / dur))
    local tick = math.min(5, math.floor(prog * 5) + 1)
    return tick, prog, amChanWasMB
end

-- #1059 Cumulative AB Chain Cost
function AM:GetChainManaSunk()
    return chainManaSunk, chainStacks
end

-- #1060 Exact-Kill AB Stack Limiter
function AM:GetExactKillABCap(ttk)
    if not ttk or ttk <= 0 or ttk > 30 then return 4 end
    local ct = GetSpellCastTimeSec("Arcane Blast", 2.5)
    local castsLeft = math.max(0, math.floor(ttk / math.max(0.8, ct)))
    if castsLeft <= 1 then return 0
    elseif castsLeft == 2 then return 1
    elseif castsLeft == 3 then return 2
    elseif castsLeft <= 5 then return 3 end
    return 4
end

-- #1061 Burn -> Conserve Target Mana % Flip Point
function AM:GetBurnFlipPct(fightRemSec)
    local bias = GetBias() -- 0..100
    local baseFloor = 65 - ((bias - 50) * 0.35) -- 47.5% at max burst, 82.5% at max safe
    if fightRemSec and fightRemSec <= 25 then baseFloor = baseFloor - 25 end
    if NS.IsSpellKnownByName("Evocation") and NS.IsSpellReady("Evocation") then
        baseFloor = baseFloor - 18
    end
    for i = 1, #NS.MANA_GEMS do
        if NS.GetItemCountSafe(NS.MANA_GEMS[i].id) > 0 then baseFloor = baseFloor - 6; break end
    end
    return math.max(15, math.min(85, math.floor(baseFloor + 0.5)))
end

-- #1062 Boss Bloodlust / Heroism / PI MEGA-BURN Detector
function AM:IsMegaBurn(buffs)
    if not buffs then return false, nil end
    local haste = buffs["bloodlust"] or buffs["heroism"] or buffs["power infusion"]
    if haste then
        local src = (buffs["bloodlust"] and "Bloodlust") or (buffs["heroism"] and "Heroism") or "Power Infusion"
        return true, src
    end
    return false, nil
end

-- #1063 Evocation Optimal Trigger (prevents overcapping 100%)
function AM:GetEvocationOptimalThreshold()
    local curM, maxM = NS.GetPlayerManaSafe()
    if not maxM or maxM <= 0 then return 25, false end
    -- Classic/Forever Evo restores ~60% (or up to 15%/s * 8s scaled by spirit)
    local estGainPct = 60
    local optPct = math.max(15, 100 - estGainPct - 5) -- ~35%
    local curPct = (curM / maxM) * 100
    return optPct, (curPct <= optPct)
end

-- #1064 Evocation Risk Check
function AM:GetEvocationRisk()
    if (GetTime() - lastPlayerHitAt) < 1.5 then
        return true, "Took damage <1.5s ago!"
    end
    if UnitExists("target") and UnitCanAttack("player", "target") then
        local cName, _, _, _, notInt = NS.GetUnitCastSafe("target")
        if cName and not notInt then return true, "Target casting " .. cName end
    end
    return false, nil
end

-- #1067 Single-Window Alignment Planner (AP + Pot + Gem + Trinket)
function AM:GetAlignmentETA()
    local maxWait, blockers = 0, {}
    local function CheckCD(label, ready, rem)
        if not ready and rem > maxWait then maxWait = rem end
        if not ready and rem > 0.5 then blockers[#blockers + 1] = string.format("%s(%.0fs)", label, rem) end
    end
    if NS.IsSpellKnownByName("Arcane Power") then
        local r, rem = NS.IsSpellReady("Arcane Power")
        CheckCD("AP", r, rem)
    end
    if NS.IsSpellKnownByName("Presence of Mind") then
        local r, rem = NS.IsSpellReady("Presence of Mind")
        CheckCD("PoM", r, rem)
    end
    if GetInventoryItemCooldown then
        for _, slot in ipairs({ 13, 14 }) do
            local ok, s, d, e = pcall(GetInventoryItemCooldown, "player", slot)
            if ok and NS.Readable(e) ~= 0 then
                s, d = NS.Readable(s) or 0, NS.Readable(d) or 0
                if d > 1.5 then CheckCD("T" .. slot, false, math.max(0, (s + d) - GetTime())) end
            end
        end
    end
    return maxWait, blockers
end

-- #1068 Dynamic Conserve-Stack Tuner
function AM:GetRecommendedConserveCap(buffs, manaPct)
    local cap = 2
    local hasBigRegen = buffs and (buffs["mage armor"] or buffs["mana tide"] or buffs["mana tide totem"]
        or buffs["blessing of wisdom"] or buffs["greater blessing of wisdom"] or buffs["innervate"])
    if hasBigRegen then cap = cap + 1 end
    local med = NS.GetTalentRankByName("Arcane Meditation")
    if med >= 3 then cap = cap + 1 end
    local bias = GetBias()
    if bias >= 70 then cap = cap + 1 elseif bias <= 30 then cap = cap - 1 end
    if manaPct and manaPct < 22 then cap = math.min(cap, 1) end
    return math.max(1, math.min(4, cap))
end

-- #1069 OOM Recovery Countdown Timer
function AM:GetSecondsUntilAB0AM()
    local curM = NS.GetPlayerManaSafe()
    local ab0 = NS.GetSpellManaCost("Arcane Blast") or 195
    if not curM or curM >= ab0 then return 0 end
    local deficit = ab0 - curM
    local rps = (NS.ManaEconomy and NS.ManaEconomy.GetLiveRegenPerSec and NS.ManaEconomy:GetLiveRegenPerSec()) or 40
    rps = math.max(5, rps)
    return deficit / rps
end

-- #1070 Compact Mode Pill (AUTO | BURN | CONS | TRASH)
function AM:InitModePill()
    if self.modePill then return end
    local f = CreateFrame("Button", "VRKMageArcaneModePill", UIParent, "BackdropTemplate")
    f:SetSize(74, 20)
    f:SetPoint("CENTER", UIParent, "CENTER", 132, -90)
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.06, 0.04, 0.14, 0.90)
    f:SetBackdropBorderColor(0.75, 0.45, 1.0, 0.92)
    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER"); f.text = txt
    f:SetScript("OnClick", function(_, btn)
        if not NS.SpecMastery then return end
        local cur = NS.SpecMastery.arcaneMode or "auto"
        local idx = 1
        for i = 1, #MODES do if MODES[i] == cur then idx = i; break end end
        local step = (btn == "RightButton") and -1 or 1
        local nxt = ((idx - 1 + step) % #MODES) + 1
        NS.SpecMastery.arcaneMode = MODES[nxt]
        AM:RefreshModePill()
        NS.Print("Arcane Mode: " .. (MODE_COLORS[MODES[nxt]] or MODES[nxt]))
    end)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "arcaneModePillPos") end end)
    f:SetScript("OnEnter", function(sf)
        GameTooltip:SetOwner(sf, "ANCHOR_TOP")
        GameTooltip:AddLine("VRK Arcane Mode Pill", 0.78, 0.48, 1.0)
        GameTooltip:AddLine("Left-click: cycle AUTO/BURN/CONS/TRASH\nRight-click: reverse | Unlock to drag", 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:Hide()
    self.modePill = f
    self:RefreshModePill()
end

function AM:RefreshModePill()
    if not self.modePill then return end
    local m = (NS.SpecMastery and NS.SpecMastery.arcaneMode) or "auto"
    local dry, prob = self:GetDryStreakInfo()
    local suffix = (dry >= 2) and string.format(" %d%%", math.floor(prob)) or ""
    self.modePill.text:SetText((MODE_COLORS[m] or "AUTO") .. suffix)
end

-- #1055 Volley Progress Overlay Bar (shown only while channeling AM)
function AM:InitVolleyBar()
    if self.volleyBar then return end
    local b = CreateFrame("StatusBar", "VRKMageAMVolleyBar", UIParent, "BackdropTemplate")
    b:SetSize(176, 14)
    b:SetPoint("CENTER", UIParent, "CENTER", 0, -118)
    b:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    b:SetStatusBarColor(0.95, 0.25, 0.90, 0.95)
    b:SetMinMaxValues(0, 1)
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    b:SetBackdropColor(0.05, 0.03, 0.10, 0.88)
    local t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("CENTER"); b.text = t
    b:Hide()
    self.volleyBar = b
end

function AM:ApplySettings()
    if self.modePill then
        local show = (VRKMageDB and VRKMageDB.showArcaneModePill == true) and (NS.GetActiveSpec() == "ARCANE")
        self.modePill:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
        if VRKMageDB and VRKMageDB.arcaneModePillPos and VRKMageDB.arcaneModePillPos.point then
            local p = VRKMageDB.arcaneModePillPos
            self.modePill:ClearAllPoints()
            self.modePill:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 132, p.y or -90)
        end
        self.modePill:SetShown(show)
    end
end

-- Event hooks
function AM:OnIncomingHit()
    lastPlayerHitAt = GetTime()
end

function AM:OnChannelStart(spellName, startMS, endMS, buffs)
    if type(spellName) ~= "string" then return end
    local low = string.lower(spellName)
    if string.find(low, "arcane missiles", 1, true) then
        local hasMB = NS.Procs and NS.Procs:IsMissileBarrageActive(buffs or {})
        local hasCC = buffs and buffs["clearcasting"] ~= nil
        amChanActive = true
        amChanStart = (type(startMS) == "number") and (startMS / 1000) or GetTime()
        amChanEnd = (type(endMS) == "number") and (endMS / 1000) or (amChanStart + (hasMB and 2.5 or 5.0))
        amChanWasMB = hasMB and true or false
        if self.volleyBar then
            self.volleyBar:SetStatusBarColor(hasMB and 0.96 or 0.35, hasMB and 0.22 or 0.72, hasMB and 0.88 or 1.0, 0.95)
            self.volleyBar:Show()
        end
        -- #1056 Hardcast-AM warning
        if not hasMB and not hasCC and (GetTime() - lastHardcastWarn) >= 8 and (VRKMageDB and VRKMageDB.alertArcaneTips ~= false) then
            lastHardcastWarn = GetTime()
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffffbb33Hardcast AM (no MB/CC) — AB is usually better!|r", 2)
            end
        end
    elseif string.find(low, "evocation", 1, true) then
        evoActive = true
        evoStartT = GetTime()
        local curM = NS.GetPlayerManaSafe()
        evoStartMana = curM or 0
        evoExpectedDur = (type(startMS) == "number" and type(endMS) == "number") and math.max(2, (endMS - startMS) / 1000) or 8.0
    end
end

function AM:OnChannelStop(wasInterrupted)
    if amChanActive then
        amChanActive = false
        if self.volleyBar then self.volleyBar:Hide() end
    end
    if evoActive then
        local elapsed = GetTime() - evoStartT
        evoActive = false
        -- #1065 Interrupted-Evocation Loss Tracker
        if wasInterrupted or (elapsed < (evoExpectedDur - 1.2)) then
            local lostPct = math.max(0, ((evoExpectedDur - elapsed) / math.max(1, evoExpectedDur)) * 60)
            table.insert(evoLostHistory, 1, { t = date and date("%H:%M") or "", lostPct = math.floor(lostPct) })
            while #evoLostHistory > 5 do table.remove(evoLostHistory, 6) end
            NS.Print(string.format("|cffff6655[Evo Cut Short]|r Stopped at %.1fs/%.1fs (~%.0f%% mana missed) — use Gem/Pot!", elapsed, evoExpectedDur, lostPct))
        end
    end
end

function AM:OnAuraState(buffs, targetDebuffs)
    local now = GetTime()
    local mbActive = NS.Procs and NS.Procs:IsMissileBarrageActive(buffs or {}) or false
    if mbActive and not lastMBActive then
        mbAppearedAt = now
        dryStreakAB = 0
    elseif not mbActive and lastMBActive then
        mbAppearedAt = 0
    end
    lastMBActive = mbActive

    -- #1057 Double-Proc Overlap Resolver (CC + MB active simultaneously)
    if mbActive and buffs and buffs["clearcasting"] and (now - lastDoubleProcWarn) >= 6 then
        lastDoubleProcWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffc084ffCC + MB! Order: AM FIRST -> FREE AB!|r", 2.5)
        end
    end

    -- #1058 MB Remaining-GCD Safety Border warning (<2.5s left)
    local mbAura = buffs and buffs["missile barrage"]
    if mbActive and mbAura and type(mbAura.expire) == "number" then
        local rem = mbAura.expire - now
        if rem > 0 and rem < 2.5 and (now - lastAPDropWarn) >= 4 then
            lastAPDropWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast(string.format("|cffff3366MB EXPIRING (%.1fs) — CAST AM NOW!|r", rem), 2)
            end
        end
    end

    -- #1066 Arcane Power Cycle Scorecard
    local apOn = buffs and buffs["arcane power"] ~= nil
    if apOn and not apCycle.active then
        local curM = NS.GetPlayerManaSafe()
        apCycle = { active = true, startT = now, startMana = curM or 0, ab = 0, mb = 0, wasted = 0 }
    elseif not apOn and apCycle.active then
        apCycle.active = false
        local curM = NS.GetPlayerManaSafe()
        local spent = math.max(0, apCycle.startMana - (curM or 0))
        NS.Print(string.format("|cffc084ff[AP Cycle]|r %.0fs | AB:%d | MB:%d | Wasted:%d | MP spent:~%.0f",
            now - apCycle.startT, apCycle.ab, apCycle.mb, apCycle.wasted, spent))
    end

    -- Reset chain sunk mana when AB debuff fades
    if not (buffs and buffs["arcane blast"]) then
        chainManaSunk = 0
        chainStacks = 0
    end
end

function AM:OnSpellCast(lowName, buffs)
    local now = GetTime()
    if string.find(lowName, "arcane blast", 1, true) then
        lastABFinishAt = now
        local mbOn = NS.Procs and NS.Procs:IsMissileBarrageActive(buffs or {}) or false
        if mbOn then
            if apCycle.active then apCycle.wasted = apCycle.wasted + 1 end
            if (now - lastQueueWarn) >= 3 then
                lastQueueWarn = now
                NS.Print("|cffff5588[MB Alert]|r Cast AB while MB was active — pause ~150ms after AB finish!")
            end
        else
            dryStreakAB = dryStreakAB + 1
        end
        local c = NS.GetSpellManaCost("Arcane Blast") or 195
        chainManaSunk = chainManaSunk + c
        chainStacks = math.min(4, chainStacks + 1)
        if apCycle.active then apCycle.ab = apCycle.ab + 1 end
    elseif string.find(lowName, "arcane missiles", 1, true) then
        if mbAppearedAt > 0 then
            local ms = math.floor((now - mbAppearedAt) * 1000 + 0.5)
            if ms >= 50 and ms <= 15000 then
                table.insert(mbReactionTimes, 1, ms)
                while #mbReactionTimes > 30 do table.remove(mbReactionTimes, 31) end
            end
            mbAppearedAt = 0
        end
        if apCycle.active then apCycle.mb = apCycle.mb + 1 end
    elseif string.find(lowName, "arcane barrage", 1, true) then
        chainManaSunk = 0
        chainStacks = 0
    end
end

function AM:OnSlowTick(buffs)
    if amChanActive and self.volleyBar and self.volleyBar:IsShown() then
        local tick, prog, wasMB = self:GetAMVolleyTick()
        self.volleyBar:SetValue(prog)
        self.volleyBar.text:SetText(string.format("%s AM Volley %d/5", wasMB and "|cffff66eeMB|r" or "AM", tick))
    end
    self:RefreshModePill()
    if NS.GetActiveSpec() == "ARCANE" and self.modePill then
        self.modePill:SetShown(VRKMageDB and VRKMageDB.showArcaneModePill == true)
    elseif self.modePill then
        self.modePill:Hide()
    end
end

function AM:GetEvoLossCount()
    return #evoLostHistory
end

function AM:Init()
    self:InitModePill()
    self:InitVolleyBar()
    self:ApplySettings()
end
