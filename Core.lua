local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local Core = {}
NS.Core = Core

local DEFAULTS = {
    scale                 = 1.0,
    locked                = true,
    useSpecProfiles       = false,
    specOverride          = "AUTO", -- "AUTO", "ARCANE", "FIRE", "FROST"
    flashStyle            = "icon", -- "icon", "arcs", "minimal"
    soundKey              = "arcane",
    screenPulse           = true,
    screenFlashCombatOnly = false,
    procMissileBarrage    = true,
    procClearcasting      = true,
    procPoM               = true,
    procFireFrost         = true,
    procMultiShow         = true,
    procColors            = {},
    procSounds            = {},
    showArcaneBlast       = true,
    show5SRBar            = true,
    showChannelBar        = true,
    showBurstBar          = true,
    showCastBar           = false,
    showHistoryStrip      = true,
    showRotation          = true,
    combatOnlyRot         = false,
    rotAoE                = false,
    rotAutoAoE            = false,
    rotAoEThreshold       = 3,
    rotConserveStacks     = 3,
    rotShowThird          = false,
    rotDownrankTips       = true,
    rotCoach              = true,
    rotHoldOnCC           = true,
    trinketBlacklist      = {},
    gearTooltips          = true,
    gearOffSpec           = true,
    gearLootRoll          = true,
    gearPopup             = true,
    gearMerchantArrows    = true,
    gearCharScore         = true,
    gearIgnoreEnchants    = false,
    gearCustomWishlist    = {},
    gearAHScanEnabled     = true,
    gearAHMaxPrice        = 5000, -- 50s default in copper
    gearAHMaxSilver       = 50,   -- synced helper for Options slider
    gearAHOnlyUsableLevel = true,
    customWeights         = {},
    announceKick          = false,
    announceSheep         = false,
    announcePortal        = false,
    sheepMarkIcon         = 5, -- 5 = Moon
    filterErrors          = true,
    autoQuest             = false,
    autoBuyReagents       = false,
    reagentTargets        = { [17031] = 10, [17032] = 10, [17020] = 20, [17056] = 10 },
    autoRepair            = false,
    autoRepairGuild       = true,
    autoAcceptSummon      = false,
    showScrollBtn         = true,
    scrollShowMode        = "scrolls", -- "scrolls", "cities", "always"
    scrollBagHighlight    = true,
    scrollCodex           = {},
    scrollStats           = { ok = 0, sheep = 0, streak = 0, bestStreak = 0 },
    studyLastTime         = 0,
    showCastTimeline      = false,
    timelinePos           = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 196 },
    hideLevelingAt60      = true,
    autoSheepWhisper      = false,
    altLedger             = {},
    gearByLevel           = {},
    dailyMailGold         = {},
    showGroupPulse        = false,
    groupPulsePos         = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 16, y = -240 },
    bestRuns              = {},
    dailyBackups          = {},
    -- v6.7.0 defaults (#951-#1050)
    showCombatIntelBar    = false,
    intelBarPos           = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 224 },
    alertIntel            = true,
    quietRaidMode         = false,
    muted                 = false,
    autoWaterReply        = false,
    autoAcceptFriendInvite = false,
    autoAskWisdom         = false,
    askWisdomChannel      = "WHISPER", -- "WHISPER", "PARTY"
    -- v7.1.0 defaults (#1231-#1330)
    showBuffReqBar        = false,
    buffReqBarPos         = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 16, y = -280 },
    showConjureStrip      = false,
    conjureStripPos       = { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 16, y = 178 },
    showPullCheckBar      = false,
    pullCheckPos          = { point = "TOP", relPoint = "TOP", x = 0, y = -18 },
    autoThankBuffs        = false,
    bowIgnoreList         = {},
    reqTemplates          = {},
    reagentProfile        = "DUNGEON",
    vendingMode           = false,
    showMoveInstantBar    = false,
    moveInstantPos        = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 280 },
    showWandBar           = false,
    wandBarPos            = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 308 },
    autoAdaptSecrets      = true,
    showDETooltip         = true,
    showPvPBar            = false,
    pvpBarPos             = { point = "RIGHT", relPoint = "RIGHT", x = -16, y = 12 },
    ibRingPos             = { point = "CENTER", relPoint = "CENTER", x = 0, y = 48 },
    drBarPos              = { point = "RIGHT", relPoint = "RIGHT", x = -16, y = 40 },
    lang                  = "en",
    zenMode               = false,
    clickThroughDecorative = false,
    useStateOpacity       = false,
    opacityCity           = 0.65,
    opacityGroupOOC       = 0.85,
    opacityCombat         = 1.0,
    opacityDead           = 0.45,
    mentorHints           = false,
    autoProfileMap        = {},
    inviteKeywords        = { "inv port", "inv water", "inv mage" },
    raidSchedule          = "",
    schemaVer             = 7,
    -- v7.2.0 defaults (#1331-#1530)
    afkFade               = false,
    cleanCityHide         = false,
    autoScreenshot        = false,
    autoShowBGBar         = false,
    dailyGoldGoal         = 50,
    namedProfiles         = {},
    analytics             = {},
    lastBannerVer         = "",
    -- v6.8.0 Arcane defaults (#1051-#1110)
    showArcaneModePill    = false,
    arcaneModePillPos     = { point = "CENTER", relPoint = "CENTER", x = 152, y = 4 },
    alertArcaneTips       = true,
    arcaneBurstBias       = 50,
    pomHoldForMove        = false,
    showGemReminder       = true,
    gemReminderPos        = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 252 },
    showNetMPSBar         = false,
    netMPSBarPos          = { point = "CENTER", relPoint = "CENTER", x = -220, y = -68 },
    showArcaneRing        = false,
    arcaneRingPos         = { point = "CENTER", relPoint = "CENTER", x = -148, y = -28 },
    showSplitABMB         = false,
    splitABMBPos          = { point = "CENTER", relPoint = "CENTER", x = -220, y = -98 },
    -- v6.9.0 Fire defaults (#1111-#1170)
    showScorchBar         = false,
    scorchBarPos          = { point = "CENTER", relPoint = "CENTER", x = 220, y = 60 },
    showFireModePill      = false,
    fireModePillPos       = { point = "CENTER", relPoint = "CENTER", x = 152, y = -20 },
    flamestrikeBarPos     = { point = "CENTER", relPoint = "CENTER", x = 220, y = 40 },
    showSplitFire         = false,
    splitFirePos          = { point = "CENTER", relPoint = "CENTER", x = -220, y = -128 },
    alertFireTips         = true,
    fireBurstBias         = 50,
    -- v7.0.0 Frost defaults (#1171-#1230)
    showWCBar             = false,
    wcBarPos              = { point = "CENTER", relPoint = "CENTER", x = 220, y = 20 },
    showFrostModePill     = false,
    frostModePillPos      = { point = "CENTER", relPoint = "CENTER", x = 152, y = -44 },
    blizzBarPos           = { point = "CENTER", relPoint = "CENTER", x = 220, y = 0 },
    showSplitFrost        = false,
    splitFrostPos         = { point = "CENTER", relPoint = "CENTER", x = -220, y = -158 },
    alertFrostTips        = true,
    frostBurstBias        = 50,
    showDecurseBar        = true,
    decurseRaidMode       = true,
    decurseIgnoreList     = {},
    decursePriorityList   = {},
    showRangeBadge        = true,
    showPullBar           = true,
    showNovaBar           = true,
    alertThreat           = true,
    alertHealerMana       = true,
    alertTankPullGrace    = true,
    alertBossFinalBurn    = true,
    alertReadyAudit       = true,
    alertEnemyBuffs       = true,
    alertBuffs            = true,
    alertMana             = true,
    lowManaPct            = 25,
    alertInterrupt        = true,
    alertDefensives       = true,
    alertPoly             = true,
    alertDecurse          = true,
    alertWand             = true,
    alertDrinkDone        = true,
    alertOOC              = true,
    alertPartyWater       = true,
    alertOilReminder      = true,
    alertDrown            = true,
    alertDazed            = true,
    alertHeartbeat        = true,
    alertSounds           = {},
    oocFade               = false,
    showCooldownStrip     = false,
    combatOnlyCD          = false,
    cdShowExtra           = false,
    cdShowItems           = true,
    cdShowRacials         = true,
    cdReadyFlash          = true,
    cdLayout              = "horizontal", -- "horizontal", "vertical", "grid"
    cdIconOnly            = false,
    cdSortReadyFirst      = false,
    showPortalBar         = true,
    portalLayout          = "vertical",   -- "vertical", "horizontal", "grid"
    portalAutoCollapse    = true,
    showMinimapBtn        = true,
    minimapSquare         = false,
    minimapHideCombat     = false,
    minimapAngle          = 215,
    -- v6.0 defaults (#151-#600)
    showManaGraph         = false,
    showTargetCastBar     = true,
    showFocusCastBar      = true,
    showGCDBar            = true,
    showCursorRing        = false,
    showPlayerThinBars    = false,
    showCDReadyPopup      = true,
    showXPWidget          = false,
    showMiniDock          = false,
    rotNativeGlow         = false,
    enableTTS             = false,
    autoThankTip          = false,
    autoReplyPort         = false,
    autoInvitePort        = false,
    hardcoreSafeMode      = false,
    hudTheme              = "auto",
    barTexture            = "flat",
    hudFont               = "friz",
    showPartyMana         = false,
    partyManaPos          = { point = "LEFT", relPoint = "LEFT", x = 16, y = 40 },
    targetCastPos         = { point = "CENTER", relPoint = "CENTER", x = 0, y = 95 },
    focusCastPos          = { point = "CENTER", relPoint = "CENTER", x = 0, y = 75 },
    manaGraphPos          = { point = "CENTER", relPoint = "CENTER", x = 170, y = -90 },
    pos                   = { point = "CENTER", relPoint = "CENTER", x = 0, y = 135 },
    rotPos                = { point = "CENTER", relPoint = "CENTER", x = 0, y = -28 },
    rotUnlocked           = false,
    rotLocked             = false,
    abPos                 = { point = "CENTER", relPoint = "CENTER", x = 0, y = -90 },
    cdPos                 = { point = "CENTER", relPoint = "CENTER", x = 0, y = -138 },
    chanPos               = { point = "CENTER", relPoint = "CENTER", x = 0, y = -182 },
    burstPos              = { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 },
    castPos               = { point = "CENTER", relPoint = "CENTER", x = 0, y = -205 },
    scrollPos             = { point = "CENTER", relPoint = "CENTER", x = 0, y = -222 },
    decursePos            = { point = "CENTER", relPoint = "CENTER", x = 0, y = -264 },
    histPos               = { point = "CENTER", relPoint = "CENTER", x = 0, y = -304 },
    alertPos              = { point = "CENTER", relPoint = "CENTER", x = 0, y = 210 },
    gearPos               = { point = "CENTER", relPoint = "CENTER", x = 0, y = 265 },
    novaPos               = { point = "CENTER", relPoint = "CENTER", x = 0, y = 155 },
    pullPos               = { point = "CENTER", relPoint = "CENTER", x = 0, y = 175 },
}

NS.DEFAULTS = DEFAULTS

local playerBuffs = {}
local playerBuffSources = {}
local playerDebuffs = {}
local auraRescanPending = false
local targetDebuffs = {}
local playerHasCurse = false
local lastActiveSpec = nil
local lastCSCastTime = 0
local lastCSTargetName = nil
local lastCSTargetSpell = nil
local lastPolyTargetGUID = nil
local lastPolyTargetUnit = nil

-- #2 Death Recap ring buffer wired via UNIT_COMBAT (no forbidden CLEU!)
local recentHits = {}

local function RecordIncomingHit(srcName, spellName, amount)
    if type(amount) ~= "number" or amount <= 0 then return end
    recentHits[#recentHits + 1] = {
        t      = GetTime(),
        source = srcName or "Enemy",
        spell  = spellName or "Hit",
        amount = math.floor(amount),
    }
    if #recentHits > 6 then
        table.remove(recentHits, 1)
    end
end

local function PrintDeathRecap()
    if #recentHits == 0 then return end
    local now = GetTime()
    local lines = {}
    for i = 1, #recentHits do
        local h = recentHits[i]
        if (now - h.t) <= 20 then
            lines[#lines + 1] = string.format("%s's %s (-%d)", h.source, h.spell, h.amount)
        end
    end
    if #lines > 0 then
        NS.Print("|cffff5544Death Recap:|r " .. table.concat(lines, " -> "))
    end
    wipe(recentHits)
end

-- Snap-to-grid unlock overlay (#146)
local gridOverlay
function Core:UpdateGridOverlay()
    local unlocked = VRKMageDB and not VRKMageDB.locked
    if not unlocked then
        if gridOverlay then gridOverlay:Hide() end
        return
    end
    if not gridOverlay then
        local g = CreateFrame("Frame", "VRKMageGridOverlay", UIParent)
        g:SetAllPoints(UIParent)
        g:SetFrameStrata("BACKGROUND")
        g:EnableMouse(false)

        local vLine = g:CreateTexture(nil, "BACKGROUND")
        vLine:SetWidth(1)
        vLine:SetPoint("TOP", g, "TOP", 0, 0)
        vLine:SetPoint("BOTTOM", g, "BOTTOM", 0, 0)
        vLine:SetColorTexture(0.42, 0.78, 1.0, 0.45)

        local hLine = g:CreateTexture(nil, "BACKGROUND")
        hLine:SetHeight(1)
        hLine:SetPoint("LEFT", g, "LEFT", 0, 0)
        hLine:SetPoint("RIGHT", g, "RIGHT", 0, 0)
        hLine:SetColorTexture(0.42, 0.78, 1.0, 0.45)

        local tip = g:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        tip:SetPoint("TOP", g, "TOP", 0, -24)
        tip:SetText("|cff69ccf0VRK Mage Unlocked — Drag frames (hold SHIFT for center snap) | /vrkmage lock when done|r")
        gridOverlay = g
    end
    gridOverlay:Show()
end

function Core:SnapFramePos(frame, dbKey)
    local p, _, rp, x, y = frame:GetPoint()
    if IsShiftKeyDown and IsShiftKeyDown() and math.abs(x or 0) <= 18 then
        x = 0
        frame:ClearAllPoints()
        frame:SetPoint(p, UIParent, rp or p, x, y)
    end
    if VRKMageDB and dbKey then
        VRKMageDB[dbKey] = { point = p, relPoint = rp, x = math.floor((x or 0) + 0.5), y = math.floor((y or 0) + 0.5) }
    end
end

local function InitDB()
    if type(VRKMageDB) ~= "table" then
        VRKMageDB = {}
    end
    for k, v in pairs(DEFAULTS) do
        if VRKMageDB[k] == nil then
            VRKMageDB[k] = NS.DeepCopy(v)
        end
    end
end

-- #147 Optional Per-Spec Position Profile snapshot/restore
local POS_KEYS = { "pos", "rotPos", "abPos", "cdPos", "chanPos", "burstPos", "castPos", "scrollPos", "decursePos", "histPos", "alertPos", "gearPos", "novaPos", "pullPos" }
local function ApplySpecProfile(oldSpec, newSpec)
    if not VRKMageDB or not VRKMageDB.useSpecProfiles then return end
    VRKMageDB.specProfiles = VRKMageDB.specProfiles or {}
    if oldSpec then
        local snap = {}
        for i = 1, #POS_KEYS do
            local k = POS_KEYS[i]
            snap[k] = NS.DeepCopy(VRKMageDB[k])
        end
        VRKMageDB.specProfiles[oldSpec] = snap
    end
    local saved = VRKMageDB.specProfiles[newSpec]
    if type(saved) == "table" then
        for i = 1, #POS_KEYS do
            local k = POS_KEYS[i]
            if saved[k] then VRKMageDB[k] = NS.DeepCopy(saved[k]) end
        end
    end
end

function Core:ApplyAllSettings()
    self:UpdateGridOverlay()
    if NS.Procs then NS.Procs:ApplySettings() end
    if NS.ArcaneHUD then NS.ArcaneHUD:ApplySettings(); NS.ArcaneHUD:UpdateArcaneBlast(playerDebuffs, playerBuffs, targetDebuffs) end
    if NS.ChannelBar then NS.ChannelBar:ApplySettings(); NS.ChannelBar:UpdateBurstBar(playerBuffs) end
    if NS.Rotation then NS.Rotation:ApplySettings(); NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
    if NS.GearAdvisor then NS.GearAdvisor:ClearCache(); NS.GearAdvisor:ApplySettings(); NS.GearAdvisor:UpdateBagArrows(); NS.GearAdvisor:UpdateLootRollFrames(false) end
    if NS.ScrollHelper then NS.ScrollHelper:ApplySettings() end
    if NS.DungeonRaid then NS.DungeonRaid:ApplySettings() end
    if NS.PvP then NS.PvP:ApplySettings() end
    if NS.CombatExtras then NS.CombatExtras:ApplySettings() end
    if NS.QoL then NS.QoL:ApplyOOCFade() end
    if NS.Alerts then NS.Alerts:ApplySettings() end
    if NS.PortalBar then NS.PortalBar:ApplySettings() end
    if NS.MinimapButton then NS.MinimapButton:ApplySettings() end
    if NS.ManaEconomy then NS.ManaEconomy:ApplySettings() end
    if NS.HUDPolish then NS.HUDPolish:ApplySettings() end
    if NS.Encounters and NS.Encounters.ApplySettings then NS.Encounters:ApplySettings() end
    if NS.CombatTelemetry and NS.CombatTelemetry.ApplySettings then NS.CombatTelemetry:ApplySettings() end
    if NS.GroupPulseAndPvP and NS.GroupPulseAndPvP.ApplySettings then NS.GroupPulseAndPvP:ApplySettings() end
    if NS.CombatIntelPlus and NS.CombatIntelPlus.ApplySettings then NS.CombatIntelPlus:ApplySettings() end
    if NS.ArcaneMasteryPlus and NS.ArcaneMasteryPlus.ApplySettings then NS.ArcaneMasteryPlus:ApplySettings() end
    if NS.ArcaneEconomyAndSpells and NS.ArcaneEconomyAndSpells.ApplySettings then NS.ArcaneEconomyAndSpells:ApplySettings() end
    if NS.ArcaneUtilityAndUI and NS.ArcaneUtilityAndUI.ApplySettings then NS.ArcaneUtilityAndUI:ApplySettings() end
    if NS.FireMasteryPlus and NS.FireMasteryPlus.ApplySettings then NS.FireMasteryPlus:ApplySettings() end
    if NS.FireAoEAndEconomy and NS.FireAoEAndEconomy.ApplySettings then NS.FireAoEAndEconomy:ApplySettings() end
    if NS.FireUtilityAndUI and NS.FireUtilityAndUI.ApplySettings then NS.FireUtilityAndUI:ApplySettings() end
    if NS.FrostMasteryPlus and NS.FrostMasteryPlus.ApplySettings then NS.FrostMasteryPlus:ApplySettings() end
    if NS.FrostAoEAndEconomy and NS.FrostAoEAndEconomy.ApplySettings then NS.FrostAoEAndEconomy:ApplySettings() end
    if NS.FrostUtilityAndUI and NS.FrostUtilityAndUI.ApplySettings then NS.FrostUtilityAndUI:ApplySettings() end
    if NS.Engine and NS.Engine.dock then NS.Engine.dock:SetShown(VRKMageDB and VRKMageDB.showMiniDock == true) end
end

function Core:OnSpecChanged(announce)
    NS.DetectSpec()
    local cur = NS.GetActiveSpec()
    if lastActiveSpec and cur ~= lastActiveSpec then
        ApplySpecProfile(lastActiveSpec, cur)
        self:ApplyAllSettings()
    end
    if NS.GearAdvisor then
        NS.GearAdvisor:ClearCache()
        NS.GearAdvisor:UpdateBagArrows()
        NS.GearAdvisor:UpdateLootRollFrames(false)
        NS.GearAdvisor:RefreshAHUI()
    end
    if NS.UITheme then NS.UITheme.RefreshAll() end
    if NS.ArcaneHUD then
        NS.ArcaneHUD:RebuildCooldowns()
        NS.ArcaneHUD:UpdateArcaneBlast(playerDebuffs, playerBuffs, targetDebuffs)
    end
    if NS.Rotation then
        NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs)
    end
    if NS.Options and NS.Options.frame and NS.Options.frame:IsShown() then
        NS.Options:Refresh()
    end
    if announce and lastActiveSpec and cur ~= lastActiveSpec then
        local m = NS.GetSpecMeta(cur)
        NS.Print("Switched active spec profile to " .. m.hex .. m.name .. "|r (Rotation + HUD + Gear Advisor updated).")
        if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:OnSpecChanged(cur) end
    end
    lastActiveSpec = cur
end

function Core:GetCachedAuras()
    return playerBuffs, playerDebuffs, targetDebuffs, playerHasCurse
end

function Core:GetCachedAuraSources()
    return playerBuffSources
end

-- #619 Debounced rescan scheduler (prevents duplicate ScanAuras bursts)
function Core:ScheduleAuraRescan(delay)
    if auraRescanPending then return end
    if C_Timer and C_Timer.After then
        auraRescanPending = true
        C_Timer.After(delay or 0.25, function()
            auraRescanPending = false
            Core:ScanAuras()
        end)
    else
        Core:ScanAuras()
    end
end

function Core:ScanTargetDebuffs()
    wipe(targetDebuffs)
    if not UnitExists("target") or not UnitCanAttack("player", "target") then return end

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
            if not ok or not aura then break end
            local name = NS.Readable(aura.name)
            if type(name) == "string" and name ~= "" then
                targetDebuffs[string.lower(name)] = {
                    expire   = NS.Readable(aura.expirationTime),
                    duration = NS.Readable(aura.duration),
                    stacks   = NS.Readable(aura.applications) or 0,
                }
            end
        end
    elseif UnitDebuff then
        for i = 1, 40 do
            local ok, name, _, count, _, dur, exp = pcall(UnitDebuff, "target", i)
            if not ok or not name then break end
            name = NS.Readable(name)
            if type(name) == "string" and name ~= "" then
                targetDebuffs[string.lower(name)] = {
                    expire = NS.Readable(exp), duration = NS.Readable(dur), stacks = NS.Readable(count) or 0,
                }
            end
        end
    end

    -- #4 Check if active Polymorph broke early on our sheeped target
    if lastPolyTargetGUID and NS.Alerts and NS.Alerts.IsPolymorphActive and NS.Alerts:IsPolymorphActive() then
        local curGUID = UnitGUID and NS.Readable(UnitGUID("target"))
        if curGUID and curGUID == lastPolyTargetGUID then
            if UnitIsDead("target") then
                lastPolyTargetGUID = nil
                NS.Alerts:ClearPolymorph(false)
                if NS.SessionAnalytics then NS.SessionAnalytics:OnPolymorphEnded(false) end
            elseif not targetDebuffs["polymorph"] and not targetDebuffs["polymorph: turtle"] and not targetDebuffs["polymorph: pig"] then
                lastPolyTargetGUID = nil
                NS.Alerts:ClearPolymorph(true)
                if NS.PvP and NS.PvP.OnPolymorphEnded then NS.PvP:OnPolymorphEnded(curGUID) end
                if NS.UXAndGroupSuite then NS.UXAndGroupSuite:OnSheepBroken() end
                if NS.SessionAnalytics then NS.SessionAnalytics:OnPolymorphEnded(true) end
            end
        end
    end
end

-- Direct fallback lookup for key Mage buffs (WoW Forever 1.60.x can mark GetAuraDataByIndex fields as secret
-- while GetPlayerAuraBySpellID / GetAuraDataBySpellName still return non-nil when the buff IS active).
local KEY_PLAYER_BUFFS = {
    { key = "frost armor",       name = "Frost Armor",       ids = { 168, 7300, 7301 } },
    { key = "ice armor",         name = "Ice Armor",         ids = { 7302, 7320, 10219, 10220 } },
    { key = "mage armor",        name = "Mage Armor",        ids = { 6117, 22782, 22783 } },
    { key = "molten armor",      name = "Molten Armor",      ids = { 30482 } },
    { key = "arcane intellect",  name = "Arcane Intellect",  ids = { 1459, 1460, 1461, 10156, 10157 } },
    { key = "arcane brilliance", name = "Arcane Brilliance", ids = { 23028 } },
    { key = "ice barrier",       name = "Ice Barrier",       ids = { 11426, 13031, 13032, 13033 } },
    { key = "mana shield",       name = "Mana Shield",       ids = { 1463, 8494, 8495, 10191, 10192, 10193 } },
    { key = "fire ward",         name = "Fire Ward",         ids = { 543, 8457, 8458, 10223, 10225 } },
    { key = "frost ward",        name = "Frost Ward",        ids = { 6143, 8461, 8462, 10177 } },
    { key = "ice block",         name = "Ice Block",         ids = { 11958, 45438 } },
    { key = "slow fall",         name = "Slow Fall",         ids = { 130 } },
    { key = "clearcasting",      name = "Clearcasting",      ids = { 12536 } },
    { key = "presence of mind",  name = "Presence of Mind",  ids = { 12043 } },
    { key = "arcane power",      name = "Arcane Power",      ids = { 12042 } },
    { key = "combustion",        name = "Combustion",        ids = { 11129, 28682 } },
    { key = "icy veins",         name = "Icy Veins",         ids = { 12472 } },
    { key = "missile barrage",   name = "Missile Barrage",   ids = {} },
    { key = "hot streak",        name = "Hot Streak",        ids = {} },
    { key = "instant pyroblast", name = "Instant Pyroblast", ids = {} },
    { key = "heating up",        name = "Heating Up",        ids = {} },
    { key = "fingers of frost",  name = "Fingers of Frost",  ids = {} },
    { key = "brain freeze",      name = "Brain Freeze",      ids = {} },
    { key = "innervate",         name = "Innervate",         ids = { 29166 } },
    { key = "blessing of wisdom", name = "Blessing of Wisdom", ids = { 19742, 19850, 19852, 19853, 19854, 25290 } },
    { key = "greater blessing of wisdom", name = "Greater Blessing of Wisdom", ids = { 25894, 25918 } },
    { key = "mana tide",         name = "Mana Tide",         ids = { 16190 } },
    { key = "mana tide totem",   name = "Mana Tide Totem",   ids = {} },
    { key = "power infusion",    name = "Power Infusion",    ids = { 10060 } },
}

local function StorePlayerAura(tbl, key, aura, srcTag)
    if tbl[key] then return end
    local okF, icon, exp, dur, cnt, sid = pcall(function()
        return aura.icon, aura.expirationTime, aura.duration, aura.applications, aura.spellId
    end)
    if okF then
        tbl[key] = {
            icon     = NS.Readable(icon),
            expire   = NS.Readable(exp),
            duration = NS.Readable(dur),
            stacks   = NS.Readable(cnt) or 0,
            spellId  = NS.Readable(sid),
        }
    else
        tbl[key] = { stacks = 0 }
    end
    if srcTag then playerBuffSources[key] = srcTag end
end

local function IsNonNilSafe(v)
    local ok, res = pcall(function() return v ~= nil end)
    return ok and res == true
end

local PERSISTENT_BUFF_KEYS = {
    ["frost armor"] = true, ["ice armor"] = true, ["mage armor"] = true, ["molten armor"] = true,
    ["arcane intellect"] = true, ["arcane brilliance"] = true, ["ice barrier"] = true,
    ["blessing of wisdom"] = true, ["greater blessing of wisdom"] = true,
}

-- Single unified aura scan (buffs + debuffs + curses) with full secret-value safety
function Core:ScanAuras()
    local prevPersistent = {}
    local nowT = GetTime()
    for k in pairs(PERSISTENT_BUFF_KEYS) do
        local pv = playerBuffs[k]
        -- #613 Respect last known expirationTime (TTL) so preserved buffs never linger forever
        if pv and not (type(pv.expire) == "number" and pv.expire > 0 and nowT >= pv.expire) then
            prevPersistent[k] = pv
        end
    end
    wipe(playerBuffs)
    wipe(playerBuffSources)
    wipe(playerDebuffs)
    playerHasCurse = false
    local indexRestricted = false
    local directRestricted = false
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or NS.IsSecret(aura) then
                indexRestricted = true
                break
            end
            if aura == nil then break end
            if type(aura) == "table" then
                local name = NS.Readable(aura.name)
                local sid = NS.Readable(aura.spellId)
                if type(name) ~= "string" or name == "" then
                    if NS.IsSecret(aura.name) then indexRestricted = true end
                    if type(sid) == "number" then
                        local sn = NS.GetSpellInfoSafe(sid)
                        if type(sn) == "string" and sn ~= "" then name = sn end
                    end
                end
                if type(name) == "string" and name ~= "" then
                    StorePlayerAura(playerBuffs, string.lower(name), aura, "index")
                end
            end
        end
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HARMFUL")
            if not ok or NS.IsSecret(aura) or aura == nil then break end
            if type(aura) == "table" then
                local name = NS.Readable(aura.name)
                local dispel = NS.Readable(aura.dispelName)
                if dispel == "Curse" then
                    playerHasCurse = true
                end
                if type(name) == "string" and name ~= "" then
                    playerDebuffs[string.lower(name)] = {
                        icon     = NS.Readable(aura.icon),
                        expire   = NS.Readable(aura.expirationTime),
                        duration = NS.Readable(aura.duration),
                        stacks   = NS.Readable(aura.applications) or 0,
                        dispel   = dispel,
                    }
                end
            end
        end
    elseif UnitBuff and UnitDebuff then
        for i = 1, 40 do
            local ok, name, tex, count, _, dur, exp = pcall(UnitBuff, "player", i)
            if not ok or NS.IsSecret(name) or not name then
                if not ok or NS.IsSecret(name) then indexRestricted = true end
                break
            end
            name = NS.Readable(name)
            if type(name) == "string" and name ~= "" then
                playerBuffs[string.lower(name)] = {
                    icon = NS.Readable(tex), expire = NS.Readable(exp),
                    duration = NS.Readable(dur), stacks = NS.Readable(count) or 0,
                }
                playerBuffSources[string.lower(name)] = "unitbuff"
            end
        end
        for i = 1, 40 do
            local ok, name, tex, count, dispel, dur, exp = pcall(UnitDebuff, "player", i)
            if not ok or NS.IsSecret(name) or not name then break end
            if NS.Readable(dispel) == "Curse" then playerHasCurse = true end
            name = NS.Readable(name)
            if type(name) == "string" and name ~= "" then
                playerDebuffs[string.lower(name)] = {
                    icon = NS.Readable(tex), expire = NS.Readable(exp),
                    duration = NS.Readable(dur), stacks = NS.Readable(count) or 0,
                    dispel = NS.Readable(dispel),
                }
            end
        end
    end

    -- Direct lookup fallback for key Mage buffs (catches active buffs even when index fields are secret!)
    local bySpellID = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    local byUnitSpellID = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
    local byName = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if bySpellID or byUnitSpellID or byName then
        for i = 1, #KEY_PLAYER_BUFFS do
            local entry = KEY_PLAYER_BUFFS[i]
            if not playerBuffs[entry.key] then
                local found = false
                if bySpellID then
                    for j = 1, #entry.ids do
                        local ok, aura = pcall(bySpellID, entry.ids[j])
                        if not ok then directRestricted = true
                        elseif IsNonNilSafe(aura) then
                            StorePlayerAura(playerBuffs, entry.key, aura, "spellID")
                            found = true; break
                        end
                    end
                elseif byUnitSpellID then
                    for j = 1, #entry.ids do
                        local ok, aura = pcall(byUnitSpellID, "player", entry.ids[j])
                        if not ok then directRestricted = true
                        elseif IsNonNilSafe(aura) then
                            StorePlayerAura(playerBuffs, entry.key, aura, "unitSpellID")
                            found = true; break
                        end
                    end
                end
                if not found and byName then
                    local ok, aura = pcall(byName, "player", entry.name, "HELPFUL")
                    if not ok then directRestricted = true
                    elseif IsNonNilSafe(aura) then
                        StorePlayerAura(playerBuffs, entry.key, aura, "name")
                    end
                end
            end
        end
    elseif indexRestricted then
        directRestricted = true
    end

    -- Preserve already-active persistent buffs during combat or when any aura query was restricted
    -- (prevents WoW Forever 1.60.x secret/restricted scans from falsely flipping active buffs to "missing").
    local preservedCount = 0
    if inCombat or indexRestricted or directRestricted then
        for k, v in pairs(prevPersistent) do
            if not playerBuffs[k] then
                playerBuffs[k] = v
                playerBuffSources[k] = "kept"
                preservedCount = preservedCount + 1
            end
        end
    end

    Core.buffsRestricted = directRestricted
    Core.auraIndexRestricted = indexRestricted
    Core.buffsPreserved = preservedCount

    if NS.ScrollAndDiag then
        NS.ScrollAndDiag:CheckSheepBackfire(playerDebuffs)
        NS.ScrollAndDiag:UpdateRestrictedBadge()
    end

    NS.SetPlayerBuffsRef(playerBuffs)
    Core:ScanTargetDebuffs()
    if NS.Procs then NS.Procs:Evaluate(playerBuffs) end
    if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:OnAuraState(playerBuffs, targetDebuffs) end
    if NS.FireMasteryPlus then NS.FireMasteryPlus:OnAuraState(playerBuffs, targetDebuffs) end
    if NS.FrostMasteryPlus then NS.FrostMasteryPlus:OnAuraState(playerBuffs, targetDebuffs) end
    if NS.ArcaneHUD then NS.ArcaneHUD:UpdateArcaneBlast(playerDebuffs, playerBuffs, targetDebuffs) end
    if NS.ChannelBar then NS.ChannelBar:UpdateBurstBar(playerBuffs) end
    if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
end

-- #149 Gated Update Loop: only ticks active/visible modules!
local slowAccum = 0
local tickFrame = CreateFrame("Frame")
tickFrame:SetScript("OnUpdate", function(_, elapsed)
    if NS.Procs and (NS.Procs.activeProc or NS.Procs.hasFlashFade or (NS.Procs.testEndTime and NS.Procs.testEndTime > 0)) then
        NS.Procs:OnUpdate(elapsed)
    end
    if NS.ChannelBar and NS.ChannelBar:IsActive() then
        NS.ChannelBar:OnUpdate()
    end
    if NS.ArcaneHUD and NS.ArcaneHUD.abFrame and NS.ArcaneHUD.abFrame:IsShown() then
        NS.ArcaneHUD:OnFrameUpdate()
    end
    if NS.Rotation and NS.Rotation.frame and NS.Rotation.frame:IsShown() then
        NS.Rotation:OnUpdate(elapsed)
    end
    if NS.GearAdvisor and NS.GearAdvisor:IsActive() then
        NS.GearAdvisor:OnUpdate()
    end
    if NS.DungeonRaid and NS.DungeonRaid.pullBar and NS.DungeonRaid.pullBar:IsShown() then
        NS.DungeonRaid:OnUpdate()
    end
    if NS.PvP and NS.PvP:IsActive() then
        NS.PvP:OnUpdate()
    end
    if NS.QoL and NS.QoL.IsFading and NS.QoL:IsFading() then
        NS.QoL:OnUpdateFade(elapsed)
    end
    if NS.HUDPolish and NS.HUDPolish:IsActive() then
        NS.HUDPolish:OnUpdate()
    end

    slowAccum = slowAccum + elapsed
    if slowAccum >= 0.20 then
        slowAccum = 0
        -- Check focus sheep break cleanly (#4)
        if lastPolyTargetGUID and NS.Alerts and NS.Alerts.IsPolymorphActive and NS.Alerts:IsPolymorphActive() then
            local fUnit = nil
            if UnitExists("focus") and NS.Readable(UnitGUID("focus")) == lastPolyTargetGUID then fUnit = "focus"
            elseif UnitExists("target") and NS.Readable(UnitGUID("target")) == lastPolyTargetGUID then fUnit = "target" end
            if fUnit then
                if UnitIsDead(fUnit) then
                    lastPolyTargetGUID = nil
                    NS.Alerts:ClearPolymorph(false)
                elseif not NS.UnitHasCCDebuff(fUnit) then
                    lastPolyTargetGUID = nil
                    NS.Alerts:ClearPolymorph(true)
                end
            end
        end

        if NS.ArcaneHUD then NS.ArcaneHUD:OnUpdate() end
        if NS.Procs then NS.Procs:Evaluate(playerBuffs) end
    if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:OnAuraState(playerBuffs, targetDebuffs) end
    if NS.FireMasteryPlus then NS.FireMasteryPlus:OnAuraState(playerBuffs, targetDebuffs) end
    if NS.FrostMasteryPlus then NS.FrostMasteryPlus:OnAuraState(playerBuffs, targetDebuffs) end
        if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
        if NS.DungeonRaid then NS.DungeonRaid:OnSlowTick(); NS.DungeonRaid:CheckBossFinalBurn() end
        if NS.Alerts then NS.Alerts:Evaluate(playerBuffs, playerDebuffs, playerHasCurse, targetDebuffs) end
        if NS.ManaEconomy then NS.ManaEconomy:OnSlowTick(playerBuffs) end
        if NS.Encounters then NS.Encounters:OnSlowTick(playerBuffs, playerDebuffs) end
        if NS.EconomyAndTravel then NS.EconomyAndTravel:OnSlowTick() end
        if NS.LevelingSuite then NS.LevelingSuite:OnSlowTick() end
        if NS.CombatTelemetry then NS.CombatTelemetry:OnSlowTick(playerBuffs) end
        if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:OnSlowTick() end
        if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:CheckLowFPS() end
        if NS.CombatIntelPlus then NS.CombatIntelPlus:OnSlowTick(playerBuffs, targetDebuffs) end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnSlowTick() end
        if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:OnSlowTick() end
        if NS.SocialAndWorldSuite and NS.SocialAndWorldSuite.OnSlowTick then NS.SocialAndWorldSuite:OnSlowTick(playerBuffs) end
        if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:OnSlowTick(playerBuffs) end
        if NS.ArcaneEconomyAndSpells then NS.ArcaneEconomyAndSpells:OnSlowTick(playerBuffs) end
        if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:OnSlowTick(playerBuffs, playerDebuffs) end
        if NS.FireMasteryPlus then NS.FireMasteryPlus:OnSlowTick(playerBuffs, targetDebuffs) end
        if NS.FireAoEAndEconomy then NS.FireAoEAndEconomy:OnSlowTick(playerBuffs, targetDebuffs) end
        if NS.FireUtilityAndUI then NS.FireUtilityAndUI:OnSlowTick(playerBuffs, targetDebuffs) end
        if NS.FrostMasteryPlus then NS.FrostMasteryPlus:OnSlowTick(playerBuffs, targetDebuffs) end
        if NS.FrostAoEAndEconomy then NS.FrostAoEAndEconomy:OnSlowTick(playerBuffs, playerDebuffs) end
        if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:OnSlowTick(playerBuffs, targetDebuffs) end
        if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:OnSlowTick(playerBuffs) end
        if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:OnSlowTick(playerBuffs, targetDebuffs) end
        if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:OnSlowTick(playerBuffs, playerDebuffs) end
        if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:OnSlowTick() end
        if NS.RaidEncountersV2 then NS.RaidEncountersV2:OnSlowTick() end
        if NS.SpecDeepMasteryV2 then NS.SpecDeepMasteryV2:OnSlowTick(playerBuffs, targetDebuffs) end
        if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:OnSlowTick(playerBuffs) end
        if NS.GearAndPvPV2 then NS.GearAndPvPV2:OnSlowTick() end
    if NS.ForeverGuideSuite then NS.ForeverGuideSuite:OnSlowTick(playerBuffs, playerDebuffs, targetDebuffs) end
        if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:OnSlowTick() end
        if NS.ArchAndDevOpsV2 then NS.ArchAndDevOpsV2:OnSlowTick() end
        if NS.Engine then NS.Engine:UpdateActionBarGlow() end
    end
    if NS.DevDoctorAndScheduler then NS.DevDoctorAndScheduler:RunScheduler(elapsed, playerBuffs, playerDebuffs, targetDebuffs) end
end)

-- Event dispatcher
local evt = CreateFrame("Frame")
local EVENTS = {
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED",
    "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "CHARACTER_POINTS_CHANGED",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_TARGET_CHANGED",
    "SPELL_UPDATE_COOLDOWN", "UNIT_AURA", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_COMBAT", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "BAG_UPDATE_DELAYED",
    "PLAYER_EQUIPMENT_CHANGED", "QUEST_COMPLETE", "QUEST_DETAIL", "QUEST_PROGRESS",
    "PLAYER_LEVEL_UP", "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED", "CVAR_UPDATE",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "RESURRECT_REQUEST",
    "DUEL_REQUESTED", "CHAT_MSG_SYSTEM", "ZONE_CHANGED_NEW_AREA",
    "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_ADDON",
    "CHAT_MSG_WHISPER", "READY_CHECK", "MERCHANT_SHOW", "BANKFRAME_OPENED",
    "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_ITEM_LIST_UPDATE",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "MAIL_SHOW", "CONFIRM_SUMMON", "UPDATE_BATTLEFIELD_STATUS",
    "UNIT_SPELLCAST_FAILED", "GROUP_ROSTER_UPDATE",
    "TRADE_SHOW", "TRADE_CLOSED", "CHAT_MSG_LOOT", "PARTY_KILL",
    "GUILDBANKFRAME_OPENED", "DISPLAY_SIZE_CHANGED", "PLAYER_LOGOUT",
    "PLAYER_XP_UPDATE", "PLAYER_MONEY", "MAIL_CLOSED",
    "MERCHANT_CLOSED", "PARTY_INVITE_REQUEST",
}
for i = 1, #EVENTS do
    pcall(evt.RegisterEvent, evt, EVENTS[i])
end

-- #30 Overlay spell glow mapping across all 3 specs
local function HandleOverlayGlow(spellID, shown)
    local sName = NS.GetSpellInfoSafe(spellID)
    if type(sName) ~= "string" then return end
    local low = string.lower(sName)
    if string.find(low, "arcane missiles", 1, true) then
        NS.Procs.overlayGlows["missilebarrage"] = shown and true or nil
        NS.Procs.glowFallbackActive = shown and true or false
        Core:ScanAuras()
    elseif string.find(low, "pyroblast", 1, true) then
        NS.Procs.overlayGlows["hotstreak"] = shown and true or nil
        Core:ScanAuras()
    elseif string.find(low, "frostfire bolt", 1, true) or string.find(low, "fireball", 1, true) then
        if NS.GetActiveSpec() == "FROST" then
            NS.Procs.overlayGlows["brainfreeze"] = shown and true or nil
            Core:ScanAuras()
        end
    elseif string.find(low, "ice lance", 1, true) then
        NS.Procs.overlayGlows["fof"] = shown and true or nil
        Core:ScanAuras()
    end
end

evt:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:CountEvent(event) end
    if NS.ArchAndDevOpsV2 then NS.ArchAndDevOpsV2:RecordEvent(event, arg1) end
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        InitDB()
        NS.Procs:Init()
        NS.ArcaneHUD:Init()
        NS.ChannelBar:Init()
        NS.Rotation:Init()
        NS.GearAdvisor:Init()
        NS.QoL:Init()
        NS.ScrollHelper:Init()
        NS.Alerts:Init()
        NS.DungeonRaid:Init()
        NS.PvP:Init()
        NS.CombatExtras:Init()
        NS.PortalBar:Init()
        NS.MinimapButton:Init()
        if NS.SpecMastery then NS.SpecMastery:Init() end
        if NS.ManaEconomy then NS.ManaEconomy:Init() end
        if NS.HUDPolish then NS.HUDPolish:Init() end
        if NS.Encounters then NS.Encounters:Init() end
        if NS.PvPPlaybooks then NS.PvPPlaybooks:Init() end
        if NS.EconomyAndTravel then NS.EconomyAndTravel:Init() end
        if NS.Engine then NS.Engine:Init() end
        if NS.ScrollAndDiag then NS.ScrollAndDiag:Init() end
        if NS.LevelingSuite then NS.LevelingSuite:Init() end
        if NS.CombatTelemetry then NS.CombatTelemetry:Init() end
        if NS.GearAndEcoSuite then NS.GearAndEcoSuite:Init() end
        if NS.UXAndGroupSuite then NS.UXAndGroupSuite:Init() end
        if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:Init() end
        if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:Init() end
        if NS.CombatIntelPlus then NS.CombatIntelPlus:Init() end
        if NS.SessionAnalytics then NS.SessionAnalytics:Init() end
        if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:Init() end
        if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:Init() end
        if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:Init() end
        if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:Init() end
        if NS.ArcaneEconomyAndSpells then NS.ArcaneEconomyAndSpells:Init() end
        if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:Init() end
        if NS.FireMasteryPlus then NS.FireMasteryPlus:Init() end
        if NS.FireAoEAndEconomy then NS.FireAoEAndEconomy:Init() end
        if NS.FireUtilityAndUI then NS.FireUtilityAndUI:Init() end
        if NS.FrostMasteryPlus then NS.FrostMasteryPlus:Init() end
        if NS.FrostAoEAndEconomy then NS.FrostAoEAndEconomy:Init() end
        if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:Init() end
        if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:Init() end
        if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:Init() end
        if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:Init() end
        if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:Init() end
        if NS.DevDoctorAndScheduler then NS.DevDoctorAndScheduler:Init() end
        if NS.RaidEncountersV2 then NS.RaidEncountersV2:Init() end
        if NS.SpecDeepMasteryV2 then NS.SpecDeepMasteryV2:Init() end
        if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:Init() end
        if NS.GearAndPvPV2 then NS.GearAndPvPV2:Init() end
    if NS.ForeverGuideSuite then NS.ForeverGuideSuite:Init() end
    if VRKMageDB and not VRKMageDB.vrkDisableCDStripDone then
        VRKMageDB.showCooldownStrip = false
        VRKMageDB.vrkDisableCDStripDone = true
    end
    if NS.ForeverExpansion then NS.ForeverExpansion:Init() end
    if NS.GearRoadmap then NS.GearRoadmap:Init() end
    if NS.AHSuitePro then NS.AHSuitePro:Init() end
    if NS.AHQuickSell then NS.AHQuickSell:Init() end
    if NS.AHMarketTools then NS.AHMarketTools:Init() end
    if NS.CharGearPlanner then NS.CharGearPlanner:Init(); NS.CharGearPlanner:AttachToCharacterFrame() end
    if NS.GearAdvisor then C_Timer.After(4.0, function() NS.GearAdvisor:CheckLoginReagentStock() end) end
        if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:Init() end
        if NS.ArchAndDevOpsV2 then NS.ArchAndDevOpsV2:Init() end
        -- #1324 Unified tiered tick scheduler registrations
        if NS.RegisterTick then
            NS.RegisterTick("combat_fast", 0.15, function(pb, _, td)
                if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:UpdateWandBar() end
            end)
            NS.RegisterTick("hud_mid", 0.50, function(pb, pd, td)
                if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:UpdateDRBar() end
            end)
            NS.RegisterTick("social_ooc", 1.00, function(pb)
                if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:UpdateLDB() end
            end)
        end
        -- #1322 Lazy UI init: Options builds on first /vrkmage open
        if NS.Options and not NS.Options.Toggle then NS.Options:Init() end
        NS.DetectSpec()
        lastActiveSpec = NS.GetActiveSpec()
        local sm = NS.GetSpecMeta(lastActiveSpec)
        NS.Print("v" .. NS.GetAddonVersion() .. " Loaded! Spec: " .. sm.hex .. sm.name .. "|r | /vrkmage | help <gear|pvp|raid> | selftest | mastery | mana | previewall")

    elseif event == "PLAYER_ENTERING_WORLD" then
        NS.Procs.glowFallbackActive = false
        wipe(NS.Procs.overlayGlows)
        NS.GetPlayerManaSafe()
        NS.ArcaneHUD:RebuildCooldowns()
        NS.Rotation:RefreshKnownSpells()
        NS.Rotation:RefreshKeybinds()
        NS.PortalBar:Rebuild()
        Core:OnSpecChanged(false)
        Core:ScanAuras()
        C_Timer.After(1.0, function()
            if NS.GearAdvisor then
                NS.GearAdvisor:ScanBagsForNewUpgrades()
                NS.GearAdvisor:UpdateBagArrows()
            end
            if NS.Rotation then NS.Rotation:RefreshKeybinds() end
            if NS.ScrollHelper then NS.ScrollHelper:Refresh() end
        if NS.LevelingSuite then NS.LevelingSuite:OnBagUpdate() end
            if NS.DungeonRaid then NS.DungeonRaid:OnEnterZoneAdvisor() end
            if NS.PvP then NS.PvP:SeedPvPSession() end
            if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:PrintWelcomeBanner() end
        end)

    elseif event == "SPELLS_CHANGED" then
        NS.ArcaneHUD:RebuildCooldowns()
        NS.Rotation:RefreshKnownSpells()
        NS.PortalBar:Rebuild()
        if NS.ScrollHelper then NS.ScrollHelper:Refresh() end
        if NS.LevelingSuite then NS.LevelingSuite:OnBagUpdate() end
        Core:OnSpecChanged(true)

    elseif event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "CHARACTER_POINTS_CHANGED" then
        NS.Rotation:RefreshKnownSpells()
        NS.ArcaneHUD:RebuildCooldowns()
        if NS.ArcaneEconomyAndSpells then NS.ArcaneEconomyAndSpells:ScanArcaneTalents() end
        if NS.FireAoEAndEconomy then NS.FireAoEAndEconomy:ScanFireTalents() end
        if NS.FrostAoEAndEconomy then NS.FrostAoEAndEconomy:ScanFrostTalents() end
        Core:OnSpecChanged(true)

    elseif event == "CVAR_UPDATE" then
        local cvar = NS.Readable(arg1)
        if cvar == "ActionButtonUseKeyDown" then
            if NS.DungeonRaid and NS.DungeonRaid.RefreshClickTypes then NS.DungeonRaid:RefreshClickTypes() end
            if NS.ScrollHelper and NS.ScrollHelper.RefreshClickTypes then NS.ScrollHelper:RefreshClickTypes() end
        end

    elseif event == "GROUP_ROSTER_UPDATE" then
        if NS.DungeonRaid then NS.DungeonRaid:ApplySettings() end
        if NS.SocialAndWorldSuite and NS.SocialAndWorldSuite.OnGroupRosterUpdate then NS.SocialAndWorldSuite:OnGroupRosterUpdate() end

    elseif event == "PLAYER_REGEN_ENABLED" then
        Core:ScanAuras()
        Core:ScheduleAuraRescan(0.25)
        if NS.PortalBar and NS.PortalBar.needsRebuild then NS.PortalBar:Rebuild() end
        if NS.ScrollHelper and NS.ScrollHelper.needsRefresh then NS.ScrollHelper:Refresh() end
        if NS.DungeonRaid and NS.DungeonRaid.needsApply then NS.DungeonRaid:ApplySettings() end
        if NS.MinimapButton then NS.MinimapButton:ApplySettings() end
        if NS.QoL then NS.QoL:ApplyOOCFade() end
        if NS.Rotation then
            NS.Rotation:OnCombatEnd()
            NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs)
        end
        if NS.SpecMastery then NS.SpecMastery:OnCombatEnd() end
        if NS.CombatTelemetry then NS.CombatTelemetry:OnCombatEnd() end
        if NS.CombatIntelPlus then NS.CombatIntelPlus:OnCombatEnd() end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnCombatEnd() end
        if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:OnCombatEnd() end
        if NS.FireMasteryPlus then NS.FireMasteryPlus:OnCombatEnd() end
        if NS.FireUtilityAndUI then NS.FireUtilityAndUI:OnCombatEnd() end
        if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:OnCombatEnd() end
        if NS.RaidEncountersV2 then NS.RaidEncountersV2:OnCombatEnd() end
        if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:FlushOOC() end

    elseif event == "PLAYER_REGEN_DISABLED" then
        wipe(recentHits)
        if NS.MinimapButton then NS.MinimapButton:ApplySettings() end
        if NS.DungeonRaid then NS.DungeonRaid:OnCombatStart() end
        if NS.QoL then NS.QoL:ApplyOOCFade() end
        if NS.Rotation then
            NS.Rotation:OnCombatStart()
            NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs)
        end
        if NS.SpecMastery then NS.SpecMastery:OnCombatStart() end
        if NS.CombatTelemetry then NS.CombatTelemetry:OnCombatStart() end
        if NS.CombatIntelPlus then NS.CombatIntelPlus:OnCombatStart() end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnCombatStart() end
        if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:OnCombatStart() end
        if NS.FireUtilityAndUI then NS.FireUtilityAndUI:OnCombatStart() end
        if NS.FrostMasteryPlus then NS.FrostMasteryPlus:OnCombatStart() end
        if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:OnCombatStart() end
        if NS.RaidEncountersV2 then NS.RaidEncountersV2:OnCombatStart() end

    elseif event == "PLAYER_TARGET_CHANGED" then
        Core:ScanTargetDebuffs()
        if NS.ArcaneHUD then NS.ArcaneHUD:UpdateArcaneBlast(playerDebuffs, playerBuffs, targetDebuffs) end
        if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
        if NS.Encounters then NS.Encounters:OnTargetChanged() end
        if NS.PvPPlaybooks then NS.PvPPlaybooks:OnTargetChanged() end
        if NS.GroupAndBuffSuite then
            NS.GroupAndBuffSuite:CheckTargetTrashCC()
            NS.GroupAndBuffSuite:CheckFocusSuggestion()
            NS.GroupAndBuffSuite:CheckSkullTargetWarning()
        end
        if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:OnTargetChanged(targetDebuffs) end
        if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:CheckTargetHealerMark() end
        if NS.RaidEncountersV2 then NS.RaidEncountersV2:OnTargetChanged() end
        if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:OnTargetChanged() end
        if NS.GearAndPvPV2 then NS.GearAndPvPV2:OnTargetChanged() end
        if NS.LevelingSuite then NS.LevelingSuite:CheckTargetDanger() end
        if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:CheckKoSTarget("target") end

    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end

    elseif event == "UPDATE_BINDINGS" or event == "ACTIONBAR_SLOT_CHANGED" then
        if NS.Rotation then NS.Rotation:RefreshKeybinds() end

    elseif event == "UNIT_SPELLCAST_START" then
        local u = NS.Readable(arg1)
        if u == "player" then
            if NS.ChannelBar then NS.ChannelBar:OnCastStart() end
            if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:OnSpellCastStart() end
            local sn = NS.GetSpellInfoSafe(arg3)
            if type(sn) == "string" and NS.FireMasteryPlus then
                NS.FireMasteryPlus:OnSpellStart(sn, playerBuffs)
            end
            if type(sn) == "string" and string.find(string.lower(sn), "comprehend scroll", 1, true) and NS.ScrollAndDiag then
                NS.ScrollAndDiag:OnScrollCastStart(NS.ScrollHelper and NS.ScrollHelper.currentName or nil)
            end
        elseif u == "target" and NS.PvP then
            NS.PvP:OnTargetCastUpdate()
        end

    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED" then
        if NS.Readable(arg1) == "player" then
            if NS.ChannelBar then NS.ChannelBar:OnCastStop() end
            if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:OnSpellCastEnd() end
            if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:OnChannelStop(true) end
        end

    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        local u = NS.Readable(arg1)
        if u == "player" then
            if NS.ChannelBar then NS.ChannelBar:OnCastStop() end
            if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:OnSpellCastEnd() end
            if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:OnChannelStop(true) end
            -- Track lockout school if interrupted while casting (#78)
            local sName = NS.GetSpellInfoSafe(arg3)
            if type(sName) == "string" then
                local low = string.lower(sName)
                if string.find(low, "arcane", 1, true) then NS.RecordPlayerSchoolLockout("Arcane", 4)
                elseif string.find(low, "fire", 1, true) or string.find(low, "scorch", 1, true) or string.find(low, "pyro", 1, true) then NS.RecordPlayerSchoolLockout("Fire", 4)
                elseif string.find(low, "frost", 1, true) or string.find(low, "blizz", 1, true) then NS.RecordPlayerSchoolLockout("Frost", 4) end
            end
        elseif (u == "target" or u == "focus") and (GetTime() - lastCSCastTime) <= 1.5 then
            -- #3 Real announceKick + #122 Counterspell Lockout Bar!
            local victim = NS.Readable(UnitName(u)) or lastCSTargetName or "Target"
            local kicked = lastCSTargetSpell or "spell"
            lastCSCastTime = 0
            local impCS = NS.GetTalentRankByName("Improved Counterspell")
            local dur = (impCS >= 2) and 10 or ((impCS == 1) and 8 or 6)
            if NS.PvP then NS.PvP:OnCounterspellSuccess(victim, kicked, dur) end
            if NS.Rotation and NS.Rotation.RecordSuccessfulKick then NS.Rotation:RecordSuccessfulKick() end
            if NS.CombatIntelPlus then NS.CombatIntelPlus:OnKickSuccess() end
            if NS.SessionAnalytics then NS.SessionAnalytics:OnCounterspellHit() end
            if VRKMageDB and VRKMageDB.announceKick then
                local msg = string.format("[VRK Mage] Counterspelled %s's %s!", victim, kicked)
                if IsInRaid and IsInRaid() then
                    pcall(SendChatMessage, msg, "RAID")
                elseif IsInGroup and IsInGroup() then
                    pcall(SendChatMessage, msg, "PARTY")
                else
                    NS.Print(msg)
                end
            end
        end

    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        if NS.Readable(arg1) == "player" then
            if NS.ChannelBar then NS.ChannelBar:OnChannelStart() end
            if NS.ArcaneMasteryPlus then
                local chName, chS, chE = NS.GetUnitCastSafe("player")
                NS.ArcaneMasteryPlus:OnChannelStart(chName, chS, chE, playerBuffs)
                if NS.FrostAoEAndEconomy then NS.FrostAoEAndEconomy:OnChannelStart(chName, chS, chE) end
            elseif NS.FrostAoEAndEconomy then
                local chName, chS, chE = NS.GetUnitCastSafe("player")
                NS.FrostAoEAndEconomy:OnChannelStart(chName, chS, chE)
            end
            if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
        end

    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        if NS.Readable(arg1) == "player" and NS.ChannelBar then
            NS.ChannelBar:OnChannelUpdate()
        end

    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if NS.Readable(arg1) == "player" then
            if NS.ChannelBar then NS.ChannelBar:OnChannelStop() end
            if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:OnChannelStop(false) end
            if NS.FrostAoEAndEconomy then NS.FrostAoEAndEconomy:OnChannelStop() end
            if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
        end

    elseif event == "UNIT_COMBAT" then
        local u = NS.Readable(arg1)
        if u == "player" then
            local flag = NS.Readable(arg2)
            local dmg = NS.Readable(arg4)
            if (flag == "WOUND" or flag == "CRITICAL") and type(dmg) == "number" and dmg > 0 then
                local src = (UnitExists("target") and UnitCanAttack("player", "target") and NS.Readable(UnitName("target"))) or "Enemy"
                RecordIncomingHit(src, flag == "CRITICAL" and "Crit" or "Hit", dmg)
                if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:OnIncomingHit() end
                if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:OnIncomingHit() end
                if NS.GearAndPvPV2 then NS.GearAndPvPV2:OnIncomingAmbush() end
            end
        end

    elseif event == "START_LOOT_ROLL" then
        if NS.GearAdvisor then
            C_Timer.After(0.15, function() NS.GearAdvisor:UpdateLootRollFrames(true) end)
        end

    elseif event == "CANCEL_LOOT_ROLL" then
        if NS.GearAdvisor then
            C_Timer.After(0.10, function() NS.GearAdvisor:UpdateLootRollFrames(false) end)
        end

    elseif event == "BAG_UPDATE_DELAYED" then
        if NS.GearAdvisor then
            NS.GearAdvisor:RefreshCompanionCache()
            NS.GearAdvisor:ScanBagsForNewUpgrades()
            NS.GearAdvisor:UpdateBagArrows()
        end
        if NS.AHQuickSell then NS.AHQuickSell:OnAuctionHouseEvent(event) end
        if NS.ScrollHelper then NS.ScrollHelper:Refresh() end
        if NS.LevelingSuite then NS.LevelingSuite:OnBagUpdate() end

    elseif event == "MERCHANT_SHOW" then
        if NS.QoL then
            NS.QoL:OnMerchantShow()
        end
        if NS.GearAdvisor then
            C_Timer.After(0.15, function() NS.GearAdvisor:UpdateMerchantUpgrades() end)
        end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnMerchantShow() end

    elseif event == "MERCHANT_CLOSED" then
        if NS.SessionAnalytics then NS.SessionAnalytics:OnMerchantClosed() end

    elseif event == "BANKFRAME_OPENED" or event == "AUCTION_HOUSE_SHOW" or event == "MAIL_SHOW" or event == "GUILDBANKFRAME_OPENED" then
        if event == "MAIL_SHOW" and NS.GearAndEcoSuite then NS.GearAndEcoSuite:OnMailShow() end
        if event == "AUCTION_HOUSE_SHOW" and NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:OnAuctionHouseShow() end
        if event == "AUCTION_HOUSE_SHOW" and NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:OnAuctionHouseShow() end
        if NS.GearAdvisor then
            C_Timer.After(0.25, function()
                NS.GearAdvisor:UpdateExtraWindowArrows(event)
                if event == "AUCTION_HOUSE_SHOW" then
                    NS.GearAdvisor:OnAuctionHouseEvent(event)
                    if NS.AHQuickSell then NS.AHQuickSell:OnAuctionHouseEvent(event) end
                end
            end)
        end

    elseif event == "AUCTION_HOUSE_CLOSED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" or event == "AUCTION_ITEM_LIST_UPDATE" or event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if NS.GearAdvisor then
            NS.GearAdvisor:OnAuctionHouseEvent(event)
        end
        if NS.AHQuickSell then
            NS.AHQuickSell:OnAuctionHouseEvent(event, arg1)
        end

    elseif event == "MAIL_CLOSED" then
        if NS.GearAndEcoSuite then NS.GearAndEcoSuite:OnMailClosed() end

    elseif event == "PLAYER_XP_UPDATE" then
        if NS.LevelingSuite then NS.LevelingSuite:OnXPUpdate() end

    elseif event == "PLAYER_MONEY" then
        if NS.LevelingSuite then NS.LevelingSuite:OnMoneyChanged() end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnMoneyChanged() end
        if NS.AHMarketTools then
            local inAH = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown()) or false
            NS.AHMarketTools:OnMoneyChanged(inAH)
        end

    elseif event == "DISPLAY_SIZE_CHANGED" then
        Core:ApplyAllSettings()

    elseif event == "PLAYER_LOGOUT" then
        if NS.ManaEconomy then NS.ManaEconomy:CheckConjuredNotice() end
        if NS.DevDoctorAndScheduler then NS.DevDoctorAndScheduler:SaveReloadState() end
        if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:SaveCrossCharSnapshot() end
        if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:CheckLogoutRested() end

    elseif event == "PLAYER_LEVEL_UP" then
        if NS.EconomyAndTravel then NS.EconomyAndTravel:OnLevelUp(arg1) end
        if NS.LevelingSuite then NS.LevelingSuite:OnLevelUp(arg1) end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnLevelUp(arg1) end
        if NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:OnLevelUp(arg1) end
        if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:MaybeScreenshot("LevelUp") end
        if NS.GearAdvisor then
            NS.GearAdvisor:ClearCache()
            C_Timer.After(0.25, function() NS.GearAdvisor:UpdateBagArrows(); NS.GearAdvisor:UpdateLootRollFrames(false) end)
        end

    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if NS.GearAdvisor then
            NS.GearAdvisor:ClearCache()
            C_Timer.After(0.25, function()
                NS.GearAdvisor:UpdateBagArrows()
                NS.GearAdvisor:UpdateLootRollFrames(false)
            end)
        end

    elseif event == "QUEST_COMPLETE" or event == "QUEST_DETAIL" or event == "QUEST_PROGRESS" then
        if NS.QoL then NS.QoL:OnQuestEvent(event) end
        if event ~= "QUEST_PROGRESS" and NS.GearAdvisor then
            C_Timer.After(0.15, function() NS.GearAdvisor:UpdateQuestRewards() end)
        end
        if event == "QUEST_COMPLETE" and NS.LevelingAndEcoV2 then NS.LevelingAndEcoV2:CheckQuestRewardVendorMax() end

    elseif event == "PLAYER_DEAD" then
        PrintDeathRecap()
        if NS.DungeonRaid then NS.DungeonRaid:RecordDeath() end
        if NS.PvPPlaybooks then NS.PvPPlaybooks:OnDeath() end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnDeath() end
        if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:OnPlayerDeadInBG() end
        if NS.RaidEncountersV2 then NS.RaidEncountersV2:OnPlayerDead() end
        if HasSoulstone and NS.Readable(HasSoulstone()) then
            NS.Print("|cff33ff99DON'T RELEASE! You have a SOULSTONE ready!|r")
            if NS.Alerts then NS.Alerts:ShowToast("|cff33ff99SOULSTONE READY — DON'T RELEASE!|r", 8) end
        end

    elseif event == "PARTY_KILL" then
        if NS.PvPPlaybooks then NS.PvPPlaybooks:OnKill() end
        if NS.EconomyAndTravel then NS.EconomyAndTravel:OnKill() end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnKill() end

    elseif event == "TRADE_SHOW" then
        if NS.EconomyAndTravel then NS.EconomyAndTravel:OnTradeShow() end

    elseif event == "TRADE_CLOSED" then
        if NS.EconomyAndTravel then NS.EconomyAndTravel:OnTradeClosed() end

    elseif event == "CHAT_MSG_LOOT" then
        if NS.Encounters then NS.Encounters:OnLootMessage(arg1) end
        if NS.SessionAnalytics then NS.SessionAnalytics:OnLootMessage(arg1) end

    elseif event == "RESURRECT_REQUEST" then
        local rezzer = NS.Readable(arg1) or "Healer"
        NS.Print("|cff33ff99INCOMING REZ from " .. rezzer .. " — DON'T RELEASE!|r")
        if NS.Alerts then NS.Alerts:ShowToast("|cff33ff99INCOMING REZ (" .. rezzer .. ")!|r", 8) end
        NS.PlaySoundKey("ready")

    elseif event == "CONFIRM_SUMMON" then
        if NS.SocialAndWorldSuite then
            local okSum, reason = NS.SocialAndWorldSuite:CanAutoAcceptSummon()
            if not okSum then
                NS.Print("|cffffcc33[Summon Guard]|r Auto-accept paused (" .. tostring(reason) .. ").")
            elseif NS.DungeonRaid then
                NS.DungeonRaid:OnConfirmSummon()
            end
        elseif NS.DungeonRaid then
            NS.DungeonRaid:OnConfirmSummon()
        end

    elseif event == "PARTY_INVITE_REQUEST" then
        if NS.SocialUXAndAccessV2 and NS.SocialUXAndAccessV2:IsInviteSpam(arg1) then
            NS.Print("|cffffaa33[Invite Spam #1492]|r Ignored repeated invite from " .. tostring(NS.Readable(arg1) or "?"))
        elseif NS.SocialAndWorldSuite then
            NS.SocialAndWorldSuite:OnPartyInvite(arg1)
        end

    elseif event == "UPDATE_BATTLEFIELD_STATUS" then
        if NS.PvP then NS.PvP:OnBattlefieldUpdate() end
        if NS.PvPPlaybooks then NS.PvPPlaybooks:OnBattlefieldUpdate() end
        if NS.GearAndPvPV2 and GetBattlefieldStatus then
            for bi = 1, 3 do
                local okB, stB = pcall(GetBattlefieldStatus, bi)
                if okB and NS.Readable(stB) == "confirm" then NS.GearAndPvPV2:OnBGQueuePop(); break end
            end
        end

    elseif event == "DUEL_REQUESTED" then
        if NS.GroupAndBuffSuite and NS.GroupAndBuffSuite:ShouldDeclineDuelInVendMode() and CancelDuel then
            pcall(CancelDuel)
            NS.Print("|cffffaa33[Vend Mode #1247]|r Auto-declined duel from " .. tostring(NS.Readable(arg1) or "?"))
        else
            if NS.PvP then NS.PvP:OnDuelRequested(arg1) end
            if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:OnDuelRequested(arg1) end
            if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:ShowDuelCard(NS.Readable(arg1) or "Opponent") end
        end

    elseif event == "CHAT_MSG_SYSTEM" then
        if NS.PvP then NS.PvP:OnSystemMessage(arg1) end

    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if NS.DungeonRaid then NS.DungeonRaid:OnPlayerResurrected() end
        if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:OnWipeRecover() end

    elseif event == "ZONE_CHANGED_NEW_AREA" then
        if NS.DungeonRaid then NS.DungeonRaid:OnEnterZoneAdvisor() end
        if NS.PvP then NS.PvP:ResetSpottedHealers() end
        if NS.PvPPlaybooks then NS.PvPPlaybooks:OnZoneChanged() end
        if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:OnZoneChanged() end
        if NS.RaidEncountersV2 then NS.RaidEncountersV2:OnZoneChanged() end
        if NS.ForeverGuideSuite then NS.ForeverGuideSuite:CheckBossProtForZone(false) end
        if NS.GearAdvisor and IsInInstance then
            local okD, inD, iType = pcall(IsInInstance)
            if okD and NS.Readable(inD) == true and (NS.Readable(iType) == "party" or NS.Readable(iType) == "raid") then
                C_Timer.After(2.0, function() NS.GearAdvisor:CheckPullBuffs(playerBuffs, false) end)
            end
        end
        if NS.ScrollHelper then NS.ScrollHelper:Refresh() end
        if NS.LevelingSuite then NS.LevelingSuite:OnBagUpdate() end
        if NS.Encounters and IsInInstance then
            local okI, inI = pcall(IsInInstance)
            if okI and NS.Readable(inI) == true then
                local zName = NS.Readable(GetRealZoneText and GetRealZoneText()) or "Instance"
                NS.Encounters:RecordInstanceEnter(zName)
                NS.Encounters:SendMageHello()
                if NS.UXAndGroupSuite then NS.UXAndGroupSuite:OnEnterInstance(zName) end
                if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:CheckPreDungeonRepair() end
                if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:RecordInstanceEnter(zName) end
                if NS.SessionAnalytics then NS.SessionAnalytics:OnEnterInstance() end
            elseif NS.UXAndGroupSuite then
                NS.UXAndGroupSuite:OnLeaveInstance()
            end
        end

    elseif event == "UNIT_AURA" then
        local u = NS.Readable(arg1)
        if u == "player" then
            Core:ScanAuras()
            if NS.LevelingSuite then NS.LevelingSuite:RecordPlayerDebuffs(playerDebuffs) end
        elseif u == "target" then
            Core:ScanTargetDebuffs()
            if NS.ArcaneHUD then NS.ArcaneHUD:UpdateArcaneBlast(playerDebuffs, playerBuffs, targetDebuffs) end
            if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
        end

    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then
        if NS.Readable(arg1) == "player" then
            NS.GetPlayerManaSafe()
            if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
        end

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if NS.Readable(arg1) == "player" then
            local sName = NS.GetSpellInfoSafe(arg3)
            if type(sName) == "string" then
                local low = string.lower(sName)
                local wasFree = (playerBuffs["clearcasting"] ~= nil)
                    or (string.find(low, "arcane missiles", 1, true) and NS.Procs and NS.Procs:IsMissileBarrageActive(playerBuffs))
                NS.OnPlayerSpellCastMana(sName, wasFree)
                if NS.CombatExtras then NS.CombatExtras:RecordCast(arg3 or sName) end
                if NS.Rotation then NS.Rotation:RecordProcCast(low) end
                if NS.SpecMastery then NS.SpecMastery:OnSpellCast(low, playerBuffs, targetDebuffs) end
                if NS.CombatTelemetry then NS.CombatTelemetry:OnSpellCast(arg3 or sName, playerBuffs) end
                if NS.CombatIntelPlus then NS.CombatIntelPlus:OnSpellCast(low, playerBuffs) end
                if NS.SessionAnalytics then NS.SessionAnalytics:OnSpellCast(sName, playerBuffs) end
                if NS.ArcaneMasteryPlus then NS.ArcaneMasteryPlus:OnSpellCast(low, playerBuffs) end
                if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:OnSpellCast(low, playerBuffs) end
                if NS.FireMasteryPlus then NS.FireMasteryPlus:OnSpellCast(low, playerBuffs) end
                if NS.FireAoEAndEconomy then NS.FireAoEAndEconomy:OnSpellCast(low) end
                if NS.FireUtilityAndUI then NS.FireUtilityAndUI:OnSpellCast(low, playerBuffs) end
                if NS.FrostMasteryPlus then NS.FrostMasteryPlus:OnSpellCast(low, playerBuffs, targetDebuffs) end
                if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:OnSpellCast(low, playerBuffs, targetDebuffs) end
                if NS.RaidEncountersV2 then NS.RaidEncountersV2:OnSpellCast(low) end
                if NS.SpecDeepMasteryV2 then NS.SpecDeepMasteryV2:OnSpellCast(low, playerBuffs, targetDebuffs) end
                if NS.GearAndPvPV2 then NS.GearAndPvPV2:OnSpellCast(low) end

                if string.find(low, "counterspell", 1, true) then
                    lastCSCastTime = GetTime()
                    if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:OnPlayerCounterspell() end
                    local u = (UnitExists("target") and UnitCanAttack("player", "target") and "target")
                           or (UnitExists("focus") and UnitCanAttack("player", "focus") and "focus") or nil
                    if u then
                        lastCSTargetName = NS.Readable(UnitName(u))
                        lastCSTargetSpell = NS.GetUnitCastSafe(u)
                    end
                elseif string.find(low, "polymorph", 1, true) then
                    if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:RecordDR("poly") end
                    local tUnit = (UnitExists("mouseover") and UnitCanAttack("player", "mouseover") and "mouseover")
                               or (UnitExists("focus") and UnitCanAttack("player", "focus") and "focus")
                               or "target"
                    local tName = UnitExists(tUnit) and NS.Readable(UnitName(tUnit)) or "Target"
                    lastPolyTargetUnit = tUnit
                    lastPolyTargetGUID = UnitExists(tUnit) and (UnitGUID and NS.Readable(UnitGUID(tUnit))) or nil
                    if NS.Alerts then NS.Alerts:OnPolymorphCast(tName, tUnit == "focus") end
                    if NS.RaidEncountersV2 then NS.RaidEncountersV2:RecordSheepTarget(tName) end
                    if NS.DungeonRaid then NS.DungeonRaid:TryMarkSheepTarget(tUnit) end
                    if NS.PvP then NS.PvP:OnPolymorphPlayerTarget(tUnit) end
                    if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:OnPolymorphApplied(lastPolyTargetGUID, tName) end
                elseif string.find(low, "frost nova", 1, true) then
                    if NS.PvP then NS.PvP:OnFrostNovaCast() end
                    if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:RecordDR("root") end
                elseif low == "shoot" then
                    if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:OnWandShoot() end
                elseif string.find(low, "remove lesser curse", 1, true) then
                    if NS.DungeonRaid and NS.DungeonRaid.RecordDecurse then NS.DungeonRaid:RecordDecurse() end
                elseif string.find(low, "portal:", 1, true) then
                    if NS.PortalBar then NS.PortalBar:OnPortalCast(sName) end
                    if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:OnPortalCast(sName) end
                    if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:SendSyncV2("PORT", sName) end
                elseif string.find(low, "comprehend scroll", 1, true) and NS.ScrollHelper then
                    NS.ScrollHelper:OnDecipherSuccess()
                    if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:RecordScrollLocation(NS.ScrollHelper.currentName) end
                elseif low == "study" and NS.ScrollAndDiag then
                    NS.ScrollAndDiag:OnStudyCast()
                end
                if NS.Rotation then NS.Rotation:Evaluate(playerBuffs, playerDebuffs, targetDebuffs) end
            end
        else
            local u = NS.Readable(arg1)
            if (u == "target" or u == "focus") and NS.SocialAndWorldSuite then
                local sn = NS.GetSpellInfoSafe(arg3)
                if type(sn) == "string" then
                    NS.SocialAndWorldSuite:RecordEnemyCast(u, sn)
                    if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:RecordEnemySpell(u, sn) end
                end
            end
        end

    elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
        HandleOverlayGlow(arg1, true)

    elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
        HandleOverlayGlow(arg1, false)

    elseif event == "READY_CHECK" then
        if NS.DungeonRaid then NS.DungeonRaid:OnReadyCheck(playerBuffs) end
        if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:OnReadyCheck(playerBuffs) end
        if NS.GearAdvisor then NS.GearAdvisor:CheckPullBuffs(playerBuffs, false) end

    elseif event == "CHAT_MSG_ADDON" then
        if NS.DungeonRaid then NS.DungeonRaid:OnAddonMessage(arg1, arg2) end
        if NS.Encounters then NS.Encounters:OnAddonMessage(arg1, arg2, arg4) end
        if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:OnAddonMessage(arg1, arg2, arg4) end
        if NS.FireMasteryPlus then NS.FireMasteryPlus:OnAddonMessage(arg1, arg2) end
        if NS.FrostMasteryPlus then NS.FrostMasteryPlus:OnAddonMessage(arg1, arg2) end
        if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:OnAddonMessage(arg1, arg2, arg4) end

    elseif event == "CHAT_MSG_RAID" or event == "CHAT_MSG_RAID_LEADER" or event == "CHAT_MSG_RAID_WARNING" then
        if NS.DungeonRaid then NS.DungeonRaid:OnChatPullCheck(arg1) end
        if NS.Encounters then NS.Encounters:OnChatMessage(arg1, arg2) end

    elseif event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" or event == "CHAT_MSG_WHISPER" then
        if event == "CHAT_MSG_WHISPER" then
            if NS.ExtrasUI then NS.ExtrasUI:RecordShopWhisper(NS.Readable(arg2), NS.Readable(arg1)) end
            if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:OnWhisper(arg2, arg1) end
            if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:OnChatKeywordCheck(arg2, arg1) end
            if NS.SocialUXAndAccessV2 then NS.SocialUXAndAccessV2:RecordWhisper(arg2, arg1) end
            if NS.GroupAndBuffSuite then
                local wLow = string.lower(NS.Readable(arg1) or "")
                if string.find(wLow, "port", 1, true) then NS.GroupAndBuffSuite:RecordCustomer(NS.Readable(arg2), "Portal") end
            end
        end
        if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:CheckAFKChatPing(arg1) end
        if event ~= "CHAT_MSG_WHISPER" and NS.DungeonRaid then
            NS.DungeonRaid:OnChatPullCheck(arg1)
        end
        if VRKMageDB and VRKMageDB.alertPartyWater ~= false then
            local msg = NS.Readable(arg1)
            local sender = NS.Readable(arg2)
            if type(msg) == "string" and type(sender) == "string" then
                local myName = NS.Readable(UnitName("player"))
                local shortSender = string.match(sender, "^([^%-]+)") or sender
                if shortSender ~= myName then
                    local low = string.lower(msg)
                    -- #76 Filter out false positives ("underwater", "water elemental", "drinking")
                    local ignored = string.find(low, "underwater", 1, true)
                        or string.find(low, "water elemental", 1, true)
                        or string.find(low, "drinking", 1, true)
                        or string.find(low, "waterfall", 1, true)
                    if not ignored and (string.find(low, "water", 1, true) or string.find(low, "food", 1, true) or string.find(low, "table", 1, true)) then
                        NS.Alerts:ShowToast("|cff55ccff" .. shortSender .. " asked for water/food!|r", 5)
                        if NS.DungeonRaid and NS.DungeonRaid.RecordWaterRequest then
                            NS.DungeonRaid:RecordWaterRequest(shortSender)
                        end
                    end
                end
            end
        end
    end
end)

-- #150 Self-Test Diagnostic Suite
function Core:RunSelfTest()
    NS.Print("|cffc084ff=== VRK Mage v" .. NS.GetAddonVersion() .. " Self-Test ===|r")
    local apis = NS.CheckAPIAvailability()
    local okCnt = 0
    for i = 1, #apis do
        local a = apis[i]
        if a.ok then okCnt = okCnt + 1 end
        NS.Print(string.format("  API %-20s: %s", a.name, a.ok and "|cff33ff99OK|r" or "|cffffaa33MISSING|r"))
    end
    local rawP = UnitPower and UnitPower("player", 0)
    NS.Print(string.format("  Secret Values active?  : %s", NS.IsSecret(rawP) and "|cffffcc33YES (fallback tracker active)|r" or "|cff33ff99NO (exact readings)|r"))
    local mods = { "Procs", "ArcaneHUD", "ChannelBar", "Rotation", "GearAdvisor", "QoL", "ScrollHelper", "Alerts", "DungeonRaid", "PvP", "CombatExtras", "PortalBar", "MinimapButton", "Options", "CombatIntelPlus", "SessionAnalytics", "MacroAndPrepSuite", "SocialAndWorldSuite", "UXPolishAndDevSuite", "ArcaneMasteryPlus", "ArcaneEconomyAndSpells", "ArcaneUtilityAndUI", "FireMasteryPlus", "FireAoEAndEconomy", "FireUtilityAndUI", "FrostMasteryPlus", "FrostAoEAndEconomy", "FrostUtilityAndUI" }
    local modOK = 0
    for i = 1, #mods do if NS[mods[i]] then modOK = modOK + 1 end end
    NS.Print(string.format("  Modules loaded         : %d / %d", modOK, #mods))
    if NS.GearAdvisor and NS.GearAdvisor.ValidateWishlist then
        NS.GearAdvisor:ValidateWishlist()
    end
    if NS.ScrollAndDiag and NS.ScrollAndDiag.ProbeAuraAPIs then
        local probes = NS.ScrollAndDiag:ProbeAuraAPIs()
        local ps = {}
        for i = 1, #probes do ps[#ps + 1] = probes[i].label .. "=" .. probes[i].status end
        NS.Print("  Aura Probe: " .. table.concat(ps, " | "))
    end
    NS.Print(string.format("|cff33ff99Self-Test done (%d/%d APIs available).|r", okCnt, #apis))
end

-- Slash commands
SLASH_VRKMAGE1 = "/vrkmage"
SLASH_VRKMAGE2 = "/vmage"
SlashCmdList["VRKMAGE"] = function(msg)
    local cmd, arg = string.match(msg or "", "^(%S*)%s*(.-)$")
    cmd = string.lower(cmd or "")

    if cmd == "" or cmd == "config" or cmd == "options" then
        NS.Options:Toggle()
    elseif NS.COMMANDS and NS.COMMANDS[cmd] then
        NS.COMMANDS[cmd](arg)
    elseif cmd == "selftest" then
        Core:RunSelfTest()
    elseif cmd == "test" then
        NS.Procs.testEndTime = GetTime() + 6
        Core:ScanAuras()
        NS.Print("Testing Arcane Missiles flash & Rotation Helper for 6 seconds.")
    elseif cmd == "testgear" then
        if NS.GearAdvisor then NS.GearAdvisor:ShowTestPopup() end
        NS.Print("Testing Upgrade Popup for 8 seconds.")
    elseif cmd == "lock" then
        VRKMageDB.locked = true
        VRKMageDB.rotUnlocked = false
        VRKMageDB.rotLocked = true
        NS.Procs.testEndTime = 0
        Core:ApplyAllSettings()
        Core:ScanAuras()
        NS.Print("All frames |cffff6644locked|r.")
    elseif cmd == "unlock" then
        VRKMageDB.locked = false
        VRKMageDB.rotLocked = false
        NS.Procs.testEndTime = GetTime() + 20
        Core:ApplyAllSettings()
        Core:ScanAuras()
        NS.Print("All frames |cff33ff99unlocked|r for dragging! Hold SHIFT to snap center. Type |cff69ccf0/vrkmage lock|r when done.")
    elseif cmd == "spec" then
        local a = string.upper(arg or "")
        if a == "AUTO" or a == "ARCANE" or a == "FIRE" or a == "FROST" then
            VRKMageDB.specOverride = a
            Core:OnSpecChanged(false)
            local m = NS.GetSpecMeta()
            NS.Print("Spec Mode set to |cffffffff" .. a .. "|r -> Active: " .. m.hex .. m.name .. "|r")
        else
            NS.Print("Usage: /vrkmage spec auto | arcane | fire | frost")
        end
    elseif cmd == "aoe" then
        VRKMageDB.rotAoE = not VRKMageDB.rotAoE
        if NS.Rotation then NS.Rotation:UpdateAoEButton() end
        Core:ScanAuras()
        NS.Print("Rotation mode: " .. (VRKMageDB.rotAoE and "|cffffcc33AoE|r" or "|cff69ccf0Single-Target (ST)|r"))
    elseif cmd == "rot" or cmd == "rotation" then
        local a = string.lower(arg or "")
        if a == "on" or a == "show" then
            if NS.Rotation then NS.Rotation:ToggleEnabled(true) end
        elseif a == "off" or a == "hide" then
            if NS.Rotation then NS.Rotation:ToggleEnabled(false) end
        elseif a == "move" or a == "unlock" then
            if NS.Rotation then NS.Rotation:SetUnlocked(true) end
        elseif a == "lock" then
            if NS.Rotation then NS.Rotation:SetUnlocked(false) end
        elseif a == "reset" then
            if NS.Rotation then NS.Rotation:ResetPos() end
        else
            if NS.Rotation then NS.Rotation:ToggleEnabled() end
        end
    elseif cmd == "gear" then
        if NS.GearAdvisor then NS.GearAdvisor:PrintGearAudit() end
    elseif cmd == "ah" then
        if NS.GearAdvisor then NS.GearAdvisor:PrintAHUpgrades() end
    elseif cmd == "ahscan" then
        if NS.GearAdvisor then
            NS.GearAdvisor:ScanAuctionHouse(true)
        end
    elseif cmd == "ahspec" then
        if NS.GearAdvisor then
            NS.GearAdvisor:PrintAHSpecGuide()
        end
    elseif cmd == "ahdock" then
        if VRKMageDB then
            VRKMageDB.ahDockLeft = not VRKMageDB.ahDockLeft
            NS.Print("AH panels docked on: |cffffd233" .. (VRKMageDB.ahDockLeft and "LEFT" or "RIGHT") .. "|r side of Auction House.")
            if NS.GearAdvisor and NS.GearAdvisor.ahPanel then NS.GearAdvisor:InitAHPanel() end
            if NS.AHQuickSell and NS.AHQuickSell.frame then NS.AHQuickSell:OnAuctionHouseEvent("AUCTION_HOUSE_SHOW") end
        end
    elseif cmd == "ahwatch" then
        local wName, wPrice = string.match(arg or "", "^(.-)%s+(%S+)$")
        if wName and wPrice and NS.AHMarketTools and NS.GearAdvisor then
            local c = NS.GearAdvisor:ParsePriceCopper(wPrice)
            if c then NS.AHMarketTools:AddWatch(wName, c) else NS.Print("Usage: /vrkmage ahwatch Freezing Band 20g") end
        else
            if NS.AHMarketTools then NS.AHMarketTools:Toggle(); NS.AHMarketTools:SelectTab("WATCH") end
        end
    elseif cmd == "prepbuffs" then
        if NS.GearAdvisor then
            NS.GearAdvisor:CheckPullBuffs(playerBuffs, true)
        end
    elseif cmd == "ahignore" then
        if string.lower(arg or "") == "reset" then
            if VRKMageDB then VRKMageDB.ahIgnoreList = {} end
            NS.Print("AH Ignore list cleared.")
            if NS.GearAdvisor then NS.GearAdvisor:ScanAuctionHouse(false) end
        else
            local cnt = 0
            if VRKMageDB and VRKMageDB.ahIgnoreList then for _ in pairs(VRKMageDB.ahIgnoreList) do cnt = cnt + 1 end end
            NS.Print("AH Ignored items: " .. cnt .. " (clear: /vrkmage ahignore reset | Right-Click any AH row to ignore)")
        end
    elseif cmd == "arcanemath" then
        if NS.ForeverGuideSuite then NS.ForeverGuideSuite:PrintArcaneMath() end
    elseif cmd == "apmacro" then
        if NS.ForeverGuideSuite then NS.ForeverGuideSuite:CheckBurstMacro() end
    elseif cmd == "runecheck" then
        if NS.ForeverGuideSuite then NS.ForeverGuideSuite:PrintRuneVsPotAdvisor() end
    elseif cmd == "bossprot" then
        if NS.ForeverGuideSuite then NS.ForeverGuideSuite:CheckBossProtForZone(true) end
    elseif cmd == "conscost" then
        if NS.ForeverGuideSuite then NS.ForeverGuideSuite:PrintConsumableCost(string.lower(arg or "") == "reset") end
    elseif cmd == "pill" then
        if NS.ForeverGuideSuite then NS.ForeverGuideSuite:ToggleStatusPill() end
    elseif cmd == "codex" or cmd == "macros" then
        if NS.ForeverExpansion then
            NS.ForeverExpansion:ToggleCodex(cmd == "macros" and "MACRO" or (arg ~= "" and arg or nil))
        end
    elseif cmd == "roadmap" then
        if NS.GearRoadmap then NS.GearRoadmap:Toggle() end
    elseif cmd == "planner" then
        if NS.CharGearPlanner then NS.CharGearPlanner:Toggle() end
    elseif cmd == "pvpcard" then
        if NS.ForeverExpansion then NS.ForeverExpansion:PrintPvPCard(arg) end
    elseif cmd == "guide40" then
        if NS.ForeverGuideSuite then NS.ForeverGuideSuite:PrintGuideStatus() end
    elseif cmd == "ahmax" then
        if NS.GearAdvisor then
            if arg and arg ~= "" then
                NS.GearAdvisor:SetAHMaxPriceFromText(arg)
            else
                NS.Print("AH Upgrade Max Budget: |cffffd233" .. NS.GearAdvisor:FormatPrice(NS.GearAdvisor:GetAHMaxPriceCopper()) .. "|r (Usage: /vrkmage ahmax 50s | 1g50s | 2g)")
            end
        end
    elseif cmd == "bis" or cmd == "wishlist" then
        local sub, idStr = string.match(arg or "", "^(%S*)%s*(.*)$")
        sub = string.lower(sub or "")
        if sub == "add" and tonumber(idStr) then
            VRKMageDB.gearCustomWishlist[tonumber(idStr)] = "Custom Wishlist"
            NS.Print("Added itemID " .. idStr .. " to Custom Wishlist.")
        elseif sub == "remove" and tonumber(idStr) then
            VRKMageDB.gearCustomWishlist[tonumber(idStr)] = nil
            NS.Print("Removed itemID " .. idStr .. " from Custom Wishlist.")
        else
            if NS.GearAdvisor then NS.GearAdvisor:PrintWishlist() end
        end
    elseif cmd == "lootlog" then
        if NS.GearAdvisor then NS.GearAdvisor:PrintUpgradeLog() end
    elseif cmd == "undoswap" then
        if NS.GearAdvisor then NS.GearAdvisor:UndoLastSwap() end
    elseif cmd == "cons" or cmd == "consumables" then
        if NS.GearAdvisor then NS.GearAdvisor:PrintConsumablesAudit() end
    elseif cmd == "alerts" then
        if NS.Alerts then NS.Alerts:PrintToastHistory() end
    elseif cmd == "decurses" then
        if NS.DungeonRaid then NS.DungeonRaid:PrintDecurseStats() end
    elseif cmd == "runs" then
        if NS.DungeonRaid then NS.DungeonRaid:PrintRunHistory() end
    elseif cmd == "coach" then
        if NS.Rotation then NS.Rotation:PrintCoachHistory(string.lower(arg or "") == "share") end
    elseif cmd == "duels" then
        if NS.PvP then NS.PvP:PrintDuelStats(string.lower(arg or "") == "reset") end
    elseif cmd == "pvp" then
        if NS.PvP then NS.PvP:PrintPvPStats() end
    elseif cmd == "macros" then
        if NS.QoL then NS.QoL:GenerateRecommendedMacros(string.lower(arg or "") == "force") end
    elseif cmd == "scroll" or cmd == "scrolls" then
        if string.lower(arg or "") == "codex" and NS.ScrollAndDiag then
            NS.ScrollAndDiag:PrintCodex()
        elseif NS.ScrollHelper then
            NS.ScrollHelper:Refresh()
            NS.ScrollHelper:PrintFound()
        end
    elseif cmd == "pull" then
        local sec = tonumber(arg) or 10
        if NS.DungeonRaid then NS.DungeonRaid:StartPullTimer(sec, true) end
    elseif cmd == "saveset" then
        if NS.QoL then NS.QoL:SaveSpecGearSet(arg ~= "" and arg or nil) end
    elseif cmd == "loadset" then
        if NS.QoL then NS.QoL:LoadSpecGearSet(arg ~= "" and arg or nil) end
    elseif cmd == "sets" then
        if NS.QoL then NS.QoL:ListGearSets() end
    elseif cmd == "export" or cmd == "import" then
        if NS.QoL then NS.QoL:OpenProfileExportModal() end
    elseif cmd == "layout" then
        local preset = string.lower(arg or "")
        if preset == "center" or preset == "compact" or preset == "high" then
            if NS.QoL then NS.QoL:ApplyLayoutPreset(preset) end
        else
            NS.Print("Usage: /vrkmage layout center | compact | high")
        end
    elseif cmd == "scale" then
        local s = tonumber(arg)
        if s and s >= 0.6 and s <= 2.0 then
            VRKMageDB.scale = s
            Core:ApplyAllSettings()
            NS.Print(string.format("Scale set to %.1fx.", s))
        else
            NS.Print("Usage: /vrkmage scale 1.2 (0.6 to 2.0)")
        end
    -- v6.0 commands (#151-#600)
    elseif cmd == "mastery" then if NS.SpecMastery then NS.SpecMastery:PrintReport() end
    elseif cmd == "mana" then if NS.ManaEconomy then NS.ManaEconomy:PrintManaReport() end
    elseif cmd == "shoplist" then if NS.ManaEconomy then NS.ManaEconomy:PrintShoppingList() end
    elseif cmd == "previewall" then if NS.HUDPolish then NS.HUDPolish:PreviewAll() end
    elseif cmd == "move" then
        local fk, fx, fy = string.match(arg or "", "^(%S+)%s+(-?%d+)%s+(-?%d+)$")
        if NS.HUDPolish then NS.HUDPolish:MoveFrame(fk, fx, fy) end
    elseif cmd == "break" then if NS.Encounters then NS.Encounters:StartBreakTimer(tonumber(arg) or 5, true) end
    elseif cmd == "raidlog" then if NS.Encounters then NS.Encounters:PrintRaidLog(playerBuffs) end
    elseif cmd == "raidcheck" then if NS.Encounters then NS.Encounters:PrintRaidCheckLine() end
    elseif cmd == "innervate" then if NS.Encounters then NS.Encounters:RequestInnervate() end
    elseif cmd == "matchup" then if NS.PvPPlaybooks then NS.PvPPlaybooks:PrintMatchup(arg) end
    elseif cmd == "kos" then
        local s, n = string.match(arg or "", "^(%S*)%s*(.*)$")
        if NS.PvPPlaybooks then NS.PvPPlaybooks:ManageKoS(s, n) end
    elseif cmd == "eqstats" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintStatEquivalence() end
    elseif cmd == "weights" then if NS.EconomyAndTravel then NS.EconomyAndTravel:ApplyWeightPreset(arg) end
    elseif cmd == "bankgear" then if NS.EconomyAndTravel then NS.EconomyAndTravel:ScanBagVault(true) end
    elseif cmd == "vault" then if NS.EconomyAndTravel then NS.EconomyAndTravel:ScanBagVault(false) end
    elseif cmd == "buildres" then if NS.EconomyAndTravel then NS.EconomyAndTravel:EquipBestResist(arg) end
    elseif cmd == "checkranks" then if NS.EconomyAndTravel then NS.EconomyAndTravel:CheckActionBarRanks() end
    elseif cmd == "keys" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintKeys() end
    elseif cmd == "attune" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintAttunements() end
    elseif cmd == "grind" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintGrindStats() end
    elseif cmd == "spots" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintAoESpots() end
    elseif cmd == "tips" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintTips() end
    elseif cmd == "junk" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintJunkValue() end
    elseif cmd == "wands" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintWandGuide() end
    elseif cmd == "trainer" then if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintTrainerChecklist() end
    elseif cmd == "perf" then if NS.Engine then NS.Engine:PrintPerf() end
    elseif cmd == "secrets" then if NS.Engine then NS.Engine:PrintSecretAudit() end
    elseif cmd == "auras" then if NS.ScrollAndDiag then NS.ScrollAndDiag:PrintAuras() end
    elseif cmd == "errors" then if NS.Engine then NS.Engine:PrintErrors(string.lower(arg or "") == "clear") end
    elseif cmd == "diag" then if NS.ScrollAndDiag then NS.ScrollAndDiag:PrintDiag() end
    elseif cmd == "testalert" then if NS.ScrollAndDiag then NS.ScrollAndDiag:TestAlert(arg) end
    -- v6.5 commands (#701-#950)
    elseif cmd == "level" then if NS.LevelingSuite then NS.LevelingSuite:PrintLevelStatus() end
    elseif cmd == "travel" then if NS.LevelingSuite then NS.LevelingSuite:PrintTravelETA() end
    elseif cmd == "batch" then
        local w, f = string.match(arg or "", "^(%d*)%s*(%d*)$")
        if NS.LevelingSuite then NS.LevelingSuite:PrintConjureBatch(w, f) end
    elseif cmd == "zone" then if NS.LevelingSuite then NS.LevelingSuite:PrintZoneGuide() end
    elseif cmd == "telemetry" then if NS.CombatTelemetry then NS.CombatTelemetry:PrintTelemetry(string.lower(arg or "")) end
    elseif cmd == "timeline" then
        VRKMageDB.showCastTimeline = not VRKMageDB.showCastTimeline
        if NS.CombatTelemetry then NS.CombatTelemetry:ApplySettings() end
        NS.Print("Cast Timeline: " .. (VRKMageDB.showCastTimeline and "|cff33ff99ON|r" or "|cffff6655OFF|r"))
    elseif cmd == "simrot" then
        local sp, mp, ttk = string.match(arg or "", "^(%S*)%s*(%d*)%s*(%d*)$")
        if NS.CombatTelemetry then NS.CombatTelemetry:SimulateRotation(sp ~= "" and sp or nil, mp, ttk) end
    elseif cmd == "eco" then if NS.GearAndEcoSuite then NS.GearAndEcoSuite:PrintEcoSummary() end
    elseif cmd == "cloth" then if NS.GearAndEcoSuite then NS.GearAndEcoSuite:PrintClothPlan() end
    elseif cmd == "portalprofit" then if NS.GearAndEcoSuite then NS.GearAndEcoSuite:PrintPortalProfit(arg) end
    elseif cmd == "vrkcheck" then if NS.GearAndEcoSuite then NS.GearAndEcoSuite:PrintVRKEcosystemCheck() end
    elseif cmd == "preset" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:ApplyPreset(arg) end
    elseif cmd == "res" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:ApplyResolution(arg) end
    elseif cmd == "clean" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:ToggleCleanMode() end
    elseif cmd == "snooze" then
        local k, m = string.match(arg or "", "^(%S+)%s*(%d*)$")
        if NS.UXAndGroupSuite then NS.UXAndGroupSuite:SnoozeAlert(k, m) end
    elseif cmd == "undoopt" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:UndoSettings() end
    elseif cmd == "wizard" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:PrintWizard() end
    elseif cmd == "share" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:ExportTriggerSnippet() end
    elseif cmd == "reagents" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:PrintReagentRequest() end
    elseif cmd == "gc" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:RunGC() end
    elseif cmd == "version" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:PrintVersions() end
    elseif cmd == "testfault" then if NS.UXAndGroupSuite then NS.UXAndGroupSuite:TestFault() end
    -- v6.6 commands
    elseif cmd == "grouppulse" then
        VRKMageDB.showGroupPulse = not VRKMageDB.showGroupPulse
        if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:ApplySettings() end
        NS.Print("Group Pulse: " .. (VRKMageDB.showGroupPulse and "|cff33ff99ON|r" or "|cffff6655OFF|r"))
    elseif cmd == "aicheck" then if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:PrintAICountdown() end
    elseif cmd == "waterlog" then if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:PrintWaterLog() end
    elseif cmd == "polydr" then if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:PrintPolyDR() end
    elseif cmd == "escapekit" then if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:PrintEscapeKit() end
    elseif cmd == "magefriends" then if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:PrintMageFriends() end
    elseif cmd == "mark" then if NS.GroupPulseAndPvP then NS.GroupPulseAndPvP:SetTargetMark(arg) end
    elseif cmd == "tools" then if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:OpenToolsLauncher() end
    elseif cmd == "bench" then if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:RunBenchmark() end
    elseif cmd == "compact" then if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:CompactDB() end
    elseif cmd == "fixpos" then if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:FixOffScreenPositions() end
    elseif cmd == "cmp" then if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:CompareTwoItems(arg) end
    elseif cmd == "gearsum" then if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:PrintGearSummary() end
    elseif cmd == "diagbundle" then if NS.ConfigAndEnginePlus then NS.ConfigAndEnginePlus:OpenDiagBundle() end
    -- v6.7.0 commands (#951-#1050)
    elseif cmd == "intel" then if NS.CombatIntelPlus then NS.CombatIntelPlus:PrintIntel() end
    elseif cmd == "steal" then if NS.CombatIntelPlus then NS.CombatIntelPlus:PrintStealScan() end
    elseif cmd == "stats" then if NS.SessionAnalytics then NS.SessionAnalytics:PrintStats() end
    elseif cmd == "weekly" then if NS.SessionAnalytics then NS.SessionAnalytics:PrintWeekly() end
    elseif cmd == "topcasts" then if NS.SessionAnalytics then NS.SessionAnalytics:PrintTopCasts() end
    elseif cmd == "resetsession" then if NS.SessionAnalytics then NS.SessionAnalytics:ResetSession() end
    elseif cmd == "prep" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintPrepScore() end
    elseif cmd == "enchants" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintEnchantAudit() end
    elseif cmd == "hitcap" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintHitCapPlan() end
    elseif cmd == "rescheck" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintResistanceCheck() end
    elseif cmd == "macrocheck" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:AuditMacros() end
    elseif cmd == "macv2" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:CreateUtilityMacros() end
    elseif cmd == "altmail" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintAltMailPrep() end
    elseif cmd == "buffsync" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintGroupBuffSync() end
    elseif cmd == "profstock" then if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintProfStock() end
    elseif cmd == "net" then if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:PrintMageNetwork() end
    elseif cmd == "lockouts" then if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:PrintLockouts() end
    elseif cmd == "comp" then if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:PrintGroupComp() end
    elseif cmd == "route" then if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:PrintRoute(arg) end
    elseif cmd == "portlog" then if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:PrintPortLog() end
    elseif cmd == "readyline" then if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:PrintReadyLine() end
    elseif cmd == "enemycds" then if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:PrintEnemyCDs() end
    elseif cmd == "wisdom" or cmd == "bow" then if NS.SocialAndWorldSuite then NS.SocialAndWorldSuite:HandleWisdomCommand(arg) end
    -- v7.1.0 commands (#1231-#1330)
    elseif cmd == "tpl" then
        local k, v = string.match(arg or "", "^(%S*)%s*(.*)$")
        if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:SetTemplate(k, v) end
    elseif cmd == "blessplan" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:PrintBlessingPlan() end
    elseif cmd == "salv" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:RequestSalvation() end
    elseif cmd == "bop" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:RequestPaladinSave("bop") end
    elseif cmd == "freedom" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:RequestPaladinSave("freedom") end
    elseif cmd == "watermatrix" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:PrintWaterMatrix() end
    elseif cmd == "customers" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:PrintCustomers() end
    elseif cmd == "followup" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:FollowUpCustomer(arg) end
    elseif cmd == "reagentprof" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:ApplyReagentProfile(arg) end
    elseif cmd == "vendmode" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:ToggleVendMode(arg == "on" and true or (arg == "off" and false or nil)) end
    elseif cmd == "polyassign" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:BroadcastPolyAssign() end
    elseif cmd == "rlstatus" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:SendRaidLeadStatus() end
    elseif cmd == "manabreak" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:PrintManaBreakETA() end
    elseif cmd == "resetinst" then if NS.GroupAndBuffSuite then NS.GroupAndBuffSuite:SafeResetInstances() end
    elseif cmd == "downrank" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:PrintDownrankAdvice() end
    elseif cmd == "sqwtrain" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:PrintSQWTrainer() end
    elseif cmd == "scrollmissing" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:PrintMissingScrolls() end
    elseif cmd == "discover" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:DiscoverUnknownSpells() end
    elseif cmd == "apidiff" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:PrintAPIDiff() end
    elseif cmd == "customproc" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:ManageCustomProcs(arg) end
    elseif cmd == "talentsnap" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:ManageTalentSnaps(arg) end
    elseif cmd == "bardrift" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:ScanActionBarDrift() end
    elseif cmd == "waypoint" then if NS.CombatAndForeverSuite then NS.CombatAndForeverSuite:SetWaypoint(arg) end
    elseif cmd == "enchantroi" then if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:PrintEnchantROI() end
    elseif cmd == "craftprofit" then if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:PrintCraftProfit() end
    elseif cmd == "buyprof" then
        local m, g = string.match(arg or "", "^(%S*)%s*(%d*)$")
        if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:ApplyBuyProfile(m, g) end
    elseif cmd == "crosschar" then if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:PrintCrossChar() end
    elseif cmd == "containers" then if NS.GearPvPEcoSuite then NS.GearPvPEcoSuite:PrintContainers() end
    elseif cmd == "zen" then if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:ToggleZenMode() end
    elseif cmd == "find" then if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:OpenCommandPalette(arg) end
    elseif cmd == "lang" then if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:SetLang(arg) end
    elseif cmd == "recap" then if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:PrintSessionRecap(string.lower(arg or "") == "party") end
    elseif cmd == "raidsched" then if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:ManageRaidSched(arg) end
    elseif cmd == "mentor" then if NS.UXLocaleAndEcoSuite then NS.UXLocaleAndEcoSuite:ToggleMentorHints() end
    elseif cmd == "doctor" then if NS.DevDoctorAndScheduler then NS.DevDoctorAndScheduler:RunDoctor() end
    elseif cmd == "profiler" then if NS.DevDoctorAndScheduler then NS.DevDoctorAndScheduler:PrintProfiler() end
    elseif cmd == "profile" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:ManageProfiles(arg) end
    elseif cmd == "pdiff" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:PrintProfileDiff(arg) end
    elseif cmd == "auditpos" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:AuditPositions() end
    elseif cmd == "binds" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:CheckKeybinds() end
    elseif cmd == "changelog" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:OpenChangelog() end
    elseif cmd == "cmds" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:OpenCmdBrowser() end
    elseif cmd == "modules" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:PrintModulesAudit() end
    elseif cmd == "secretprobe" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:PrintSecretProbe() end
    elseif cmd == "events" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:PrintEventRates() end
    elseif cmd == "mute" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:SetMute(arg) end
    elseif cmd == "quiet" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:ToggleQuiet() end
    elseif cmd == "resetframe" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:ResetSingleFrame(arg) end
    elseif cmd == "report" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:OpenBugReport() end
    elseif cmd == "v67" then if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:RunV67SelfTest() end
    -- v6.8.0 Arcane commands (#1051-#1110)
    elseif cmd == "arcane" then if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:OpenDashboard() end
    elseif cmd == "arcanecheck" then if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:RunArcaneCheck() end
    elseif cmd == "arcanetrainer" then if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:ToggleTrainer() end
    elseif cmd == "arcaneopener" then if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:PrintOpenerScript() end
    elseif cmd == "arcanebias" then if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:SetBurstBias(arg) end
    -- v6.9.0 Fire commands (#1111-#1170)
    elseif cmd == "fire" then if NS.FireUtilityAndUI then NS.FireUtilityAndUI:OpenDashboard() end
    elseif cmd == "firecheck" then if NS.FireUtilityAndUI then NS.FireUtilityAndUI:RunFireCheck() end
    elseif cmd == "firetrainer" then if NS.FireUtilityAndUI then NS.FireUtilityAndUI:ToggleTrainer() end
    elseif cmd == "fireopener" then if NS.FireUtilityAndUI then NS.FireUtilityAndUI:PrintOpenerScript() end
    elseif cmd == "firebias" then if NS.FireUtilityAndUI then NS.FireUtilityAndUI:SetBurstBias(arg) end
    elseif cmd == "scorchlead" then if NS.FireMasteryPlus then NS.FireMasteryPlus:SetScorchLeader(arg, true) end
    elseif cmd == "firepvp" then if NS.FireUtilityAndUI then NS.FireUtilityAndUI:PrintPvPBurstCard() end
    -- v7.0.0 Frost commands (#1171-#1230)
    elseif cmd == "frost" then if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:OpenDashboard() end
    elseif cmd == "frostcheck" then if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:RunFrostCheck() end
    elseif cmd == "frosttrainer" then if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:ToggleTrainer() end
    elseif cmd == "frostopener" then if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:PrintOpenerScript() end
    elseif cmd == "frostbias" then if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:SetBurstBias(arg) end
    elseif cmd == "wclead" then if NS.FrostMasteryPlus then NS.FrostMasteryPlus:SetWCLeader(arg, true) end
    elseif cmd == "frostpvp" then if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:PrintPvPCard() end
    elseif cmd == "trilogy" then if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:RunTrilogyCheck() end
    elseif cmd == "dump" then if NS.Engine then NS.Engine:DumpMageSpells() end
    elseif cmd == "diff" then if NS.Engine then NS.Engine:PrintConfigDiff() end
    elseif cmd == "bug" then if NS.Engine then NS.Engine:PrintBugSnapshot() end
    elseif cmd == "trigger" then
        local s, n = string.match(arg or "", "^(%S*)%s*(.*)$")
        if NS.Engine then NS.Engine:ManageTriggers(s, n) end
    -- v6.1 UI editors & tools
    elseif cmd == "weightsui" then if NS.ExtrasUI then NS.ExtrasUI:OpenWeightsEditor() end
    elseif cmd == "wishui" then if NS.ExtrasUI then NS.ExtrasUI:OpenWishlistEditor() end
    elseif cmd == "triggerui" then if NS.ExtrasUI then NS.ExtrasUI:OpenTriggerEditor() end
    elseif cmd == "nudge" then if NS.ExtrasUI then NS.ExtrasUI:OpenNudgePad() end
    elseif cmd == "shop" then if NS.ExtrasUI then NS.ExtrasUI:OpenPortalShop() end
    elseif cmd == "comparesets" then
        local a, b = string.match(arg or "", "^(%S+)%s+(%S+)$")
        if NS.ExtrasUI then NS.ExtrasUI:CompareSets(a, b) end
    elseif cmd == "backups" then if NS.ExtrasUI then NS.ExtrasUI:PrintBackups() end
    elseif cmd == "rollback" then if NS.ExtrasUI then NS.ExtrasUI:RollbackBackup(arg) end
    elseif cmd == "resettab" then if NS.ExtrasUI then NS.ExtrasUI:ResetTab(arg) end
    elseif cmd == "assign" then if NS.Encounters then NS.Encounters:BroadcastAssignment(arg) end
    elseif cmd == "help" then if NS.Engine then NS.Engine:PrintHelp(arg) end
    elseif cmd == "debug" then
        Core:ScanAuras()
        NS.Print("Raw player buffs:")
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            for i = 1, 40 do
                local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
                if not ok or not a then break end
                local n = NS.Readable(a.name) or "<secret>"
                local sid = NS.Readable(a.spellId) or "<secret>"
                NS.Print(string.format("  [%d] %s (ID=%s)", i, tostring(n), tostring(sid)))
            end
        end
        local curM, maxM, pctM, estM = NS.GetPlayerManaSafe()
        local fsr = NS.GetFiveSecondRuleRemaining()
        NS.Print(string.format("Spec: %s (det=%s, ov=%s) | AoE=%s | 5SR=%.1fs",
            tostring(NS.GetActiveSpec()), tostring(NS.detectedSpec), tostring(VRKMageDB.specOverride), tostring(VRKMageDB.rotAoE), fsr))
        NS.Print(string.format("Mana: %.0f/%.0f (%.0f%%, est=%s) | glowFallback=%s", curM, maxM, pctM, tostring(estM), tostring(NS.Procs.glowFallbackActive)))
    else
        local hint = NS.UXPolishAndDevSuite and NS.UXPolishAndDevSuite:SuggestCommand(cmd)
        if hint then
            NS.Print("Unknown command '|cffff8844" .. cmd .. "|r'. Did you mean |cff33ff99/vrkmage " .. hint .. "|r? Type |cff69ccf0/vrkmage cmds|r for all commands.")
        else
            NS.Print("Cmds: |cff69ccf0/vrkmage|r, cmds, intel, stats, prep, net, v67, selftest, spec, aoe, gear, bis, cons, macros, pull, export, unlock/lock, debug")
        end
    end
end
