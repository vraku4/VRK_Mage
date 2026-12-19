local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local Alerts = {}
NS.Alerts = Alerts

local wasDrinking = false
local playedFullManaChime = false
local fallStartTime = 0
local sheepTargetName = nil
local sheepExpireTime = 0
local focusSheepName = nil
local focusSheepExpire = 0
local toastExpireTime = 0
local toastMessage = nil
local toastHistory = {} -- #85 Toast History ring buffer

local CRITICAL_KICK_PATTERNS = { "heal", "fear", "polymorph", "mind control", "chain lightning", "pyroblast", "volley", "shadow bolt volley", "revive", "resurrection" }
local FIRE_CAST_PATTERNS  = { "pyroblast", "fireball", "flame breath", "flamestrike", "fire blast", "immolate", "scorch" }
local FROST_CAST_PATTERNS = { "frostbolt", "blizzard", "frost breath", "ice bolt", "cone of cold" }
local lastHeartbeatTime = 0
local lastCritKickSound = 0

local function PlayAlertSound(alertKey, defaultSound)
    local cfg = VRKMageDB or {}
    if cfg.soundKey == "none" then return end
    local custom = cfg.alertSounds and cfg.alertSounds[alertKey]
    NS.PlaySoundKey((type(custom) == "string" and custom ~= "") and custom or defaultSound)
end

function Alerts:Init()
    if self.frame then return end

    -- Priority Alert Banner (2-line capable for #72 non-flickering secondary context!)
    local f = CreateFrame("Frame", "VRKMageAlertBanner", UIParent, "BackdropTemplate")
    f:SetSize(270, 32)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 210)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropColor(0.08, 0.06, 0.14, 0.88)
    f:SetBackdropBorderColor(0.55, 0.78, 1.0, 0.90)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf)
        sf:StopMovingOrSizing()
        if NS.Core then NS.Core:SnapFramePos(sf, "alertPos") end
    end)

    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    txt:SetPoint("CENTER", f, "CENTER", 0, 0)
    txt:SetShadowOffset(1, -1)
    self.text = txt

    local subTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subTxt:SetPoint("TOP", f, "BOTTOM", 0, -1)
    subTxt:SetShadowOffset(1, -1)
    self.subText = subTxt

    f:Hide()
    self.frame = f

    -- Polymorph Timer Bar
    local poly = CreateFrame("StatusBar", "VRKMagePolyBar", UIParent, "BackdropTemplate")
    poly:SetSize(210, 18)
    poly:SetPoint("TOP", f, "BOTTOM", 0, -14)
    poly:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    poly:SetStatusBarColor(0.45, 0.78, 1.0, 0.95)
    poly:SetMinMaxValues(0, 50)
    poly:SetValue(0)
    poly:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    poly:SetBackdropColor(0.05, 0.08, 0.12, 0.85)
    poly:SetBackdropBorderColor(0.45, 0.78, 1.0, 0.90)

    local polyText = poly:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    polyText:SetPoint("CENTER", poly, "CENTER", 0, 0)
    self.polyText = polyText
    poly:Hide()
    self.polyBar = poly

    -- #111 Separate Focus Sheep Timer Bar
    local fpoly = CreateFrame("StatusBar", "VRKMageFocusPolyBar", UIParent, "BackdropTemplate")
    fpoly:SetSize(190, 15)
    fpoly:SetPoint("TOP", poly, "BOTTOM", 0, -2)
    fpoly:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    fpoly:SetStatusBarColor(0.75, 0.55, 1.0, 0.92)
    fpoly:SetMinMaxValues(0, 50)
    fpoly:SetValue(0)
    fpoly:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 6,
        insets   = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    fpoly:SetBackdropColor(0.06, 0.04, 0.12, 0.85)
    fpoly:SetBackdropBorderColor(0.72, 0.50, 1.0, 0.88)
    local fpTxt = fpoly:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fpTxt:SetPoint("CENTER")
    self.focusPolyText = fpTxt
    fpoly:Hide()
    self.focusPolyBar = fpoly

    self:ApplySettings()
end

function Alerts:ApplySettings()
    if not self.frame or not VRKMageDB then return end
    local cfg = VRKMageDB
    self.frame:SetScale(cfg.scale or 1.0)
    self.frame:EnableMouse(not cfg.locked)
    if cfg.alertPos and cfg.alertPos.point then
        self.frame:ClearAllPoints()
        self.frame:SetPoint(cfg.alertPos.point, UIParent, cfg.alertPos.relPoint or cfg.alertPos.point, cfg.alertPos.x or 0, cfg.alertPos.y or 210)
    end
end

function Alerts:ShowToast(msg, duration)
    toastMessage = msg
    toastExpireTime = GetTime() + (duration or 5)
    -- #85 Toast History ring buffer
    table.insert(toastHistory, 1, { t = date and date("%H:%M:%S") or "", msg = msg })
    if #toastHistory > 10 then table.remove(toastHistory, 11) end
end

function Alerts:PrintToastHistory()
    if #toastHistory == 0 then
        NS.Print("No alerts/toasts recorded yet.")
        return
    end
    NS.Print("|cffffcc33=== VRK Mage Recent Alerts ===|r")
    for i = 1, #toastHistory do
        local h = toastHistory[i]
        NS.Print(string.format("  %d. [%s] %s", i, h.t, h.msg))
    end
end

function Alerts:IsPolymorphActive()
    return sheepExpireTime > GetTime()
end

function Alerts:OnPolymorphCast(targetName, isFocus)
    if not VRKMageDB or VRKMageDB.alertPoly == false then return end
    if isFocus then
        focusSheepName = targetName or "Focus"
        focusSheepExpire = GetTime() + 50
        self.focusPolyBar:SetMinMaxValues(0, 50)
        self.focusPolyBar:Show()
    else
        sheepTargetName = targetName or "Target"
        sheepExpireTime = GetTime() + 50
        self.polyBar:SetMinMaxValues(0, 50)
        self.polyBar:Show()
    end
end

function Alerts:ClearPolymorph(earlyWarn)
    if sheepExpireTime > GetTime() + 2 and earlyWarn and VRKMageDB and VRKMageDB.alertPoly ~= false then
        self:ShowToast("|cffff5544SHEEP BROKE EARLY (" .. (sheepTargetName or "Target") .. ")!|r", 4)
        PlayAlertSound("sheepBreak", "bell")
    end
    sheepTargetName = nil
    sheepExpireTime = 0
    if self.polyBar then self.polyBar:Hide() end
end

local function SetBanner(text, r, g, b, secondLine)
    Alerts.text:SetText(text)
    Alerts.frame:SetBackdropBorderColor(r, g, b, 0.95)
    if secondLine and secondLine ~= "" then
        Alerts.subText:SetText(secondLine)
        Alerts.subText:Show()
    else
        Alerts.subText:SetText("")
        Alerts.subText:Hide()
    end
    Alerts.frame:Show()
end

local function GetBestOwnedManaGem()
    for i = 1, #NS.MANA_GEMS do
        local g = NS.MANA_GEMS[i]
        if NS.GetItemCountSafe(g.id) > 0 then return g end
    end
    return nil
end

local function GetReadyHealthConsumable(now)
    for _, list in ipairs({ NS.HEALTHSTONE_IDS, NS.HEALTH_POTION_IDS }) do
        for i = 1, #list do
            local id = list[i]
            if NS.GetItemCountSafe(id) > 0 then
                local s, d = NS.GetItemCooldownSafe(id)
                if d <= 1.5 or (s + d - now) <= 0.1 then
                    local nm = (C_Item and C_Item.GetItemNameByID and NS.Readable(C_Item.GetItemNameByID(id))) or "Healing Item"
                    return { id = id, name = nm }
                end
            end
        end
    end
    return nil
end

local function MatchesAny(low, list)
    for i = 1, #list do
        if string.find(low, list[i], 1, true) then return true end
    end
    return false
end

local function GetTotalItems(idList)
    local total = 0
    for i = 1, #idList do
        total = total + NS.GetItemCountSafe(idList[i])
    end
    return total
end

-- #73 Low Durability check (<20% on any equipped item)
local function GetLowestDurabilityPct()
    if not GetInventoryItemDurability then return 100 end
    local lowest = 100
    for slot = 1, 18 do
        local ok, cur, mx = pcall(GetInventoryItemDurability, slot)
        cur = ok and NS.Readable(cur) or nil
        mx = ok and NS.Readable(mx) or nil
        if type(cur) == "number" and type(mx) == "number" and mx > 0 then
            local p = (cur / mx) * 100
            if p < lowest then lowest = p end
        end
    end
    return lowest
end

function Alerts:Evaluate(buffs, debuffs, hasCurse, targetDebuffs)
    if not self.frame then return end
    local cfg = VRKMageDB or {}
    local now = GetTime()

    -- Update Polymorph bars
    if sheepExpireTime > 0 then
        local rem = sheepExpireTime - now
        if rem > 0 then
            self.polyBar:SetValue(rem)
            self.polyText:SetText(string.format("Sheep: %s (%.1fs)", sheepTargetName or "", rem))
            self.polyBar:Show()
        else
            self:ClearPolymorph(false)
        end
    end
    if focusSheepExpire > 0 then
        local rem = focusSheepExpire - now
        if rem > 0 then
            self.focusPolyBar:SetValue(rem)
            self.focusPolyText:SetText(string.format("Focus Sheep: %s (%.1fs)", focusSheepName or "", rem))
            self.focusPolyBar:Show()
        else
            focusSheepExpire = 0
            self.focusPolyBar:Hide()
        end
    end

    -- Drinking 100% Full Mana chime
    local isDrinking = (buffs["drink"] ~= nil or buffs["refreshment"] ~= nil or buffs["conjured water"] ~= nil)
    local curMana, maxMana, manaPct = NS.GetPlayerManaSafe()
    if isDrinking then
        wasDrinking = true
        if manaPct >= 98 and not playedFullManaChime and cfg.alertDrinkDone ~= false then
            playedFullManaChime = true
            PlayAlertSound("fullMana", "ping")
            self:ShowToast("|cff33ff99FULL MANA! Ready to pull!|r", 2.5)
        end
    elseif wasDrinking then
        wasDrinking = false
        playedFullManaChime = false
    end

    -- Slow Fall tracking (#84 false-positive guard: skip if swimming or on taxi!)
    local falling = IsFalling and NS.Readable(IsFalling())
    local swimming = IsSwimming and NS.Readable(IsSwimming())
    local onTaxi = UnitOnTaxi and NS.Readable(UnitOnTaxi("player"))
    if falling and not swimming and not onTaxi then
        if fallStartTime == 0 then fallStartTime = now end
    else
        fallStartTime = 0
    end

    if not cfg.locked and toastExpireTime < now then
        SetBanner("|cff69ccf0VRK Mage Alerts (Drag to move)|r", 0.45, 0.80, 1.0)
        return
    end

    -- #72 Collect priority alerts (render primary + optional concise secondary line!)
    local queue = {}
    local function Push(text, r, g, b)
        if #queue < 2 then queue[#queue + 1] = { text = text, r = r, g = g, b = b } end
    end

    if toastMessage and now < toastExpireTime then
        Push(toastMessage, 1.0, 0.80, 0.25)
    end

    local inCombat = InCombatLockdown and InCombatLockdown()
    local hp = NS.Readable(UnitHealth("player"))
    local hpMax = NS.Readable(UnitHealthMax("player"))
    local hpPct = (type(hp) == "number" and type(hpMax) == "number" and hpMax > 0) and (hp / hpMax * 100) or 100

    -- #78 Personal Spell School Lockout alert
    local lockSchool, lockRem = NS.GetPlayerSchoolLockout()
    if lockSchool and lockRem > 0.1 then
        Push(string.format("|cffff4466%s LOCKED (%.1fs) — Use another school!|r", string.upper(lockSchool), lockRem), 1.0, 0.25, 0.35)
    end

    -- Slow Fall emergency
    if cfg.alertDefensives ~= false and fallStartTime > 0 and (now - fallStartTime) >= 1.0 and not buffs["slow fall"] then
        if NS.IsSpellKnownByName("Slow Fall") then
            local feathers = NS.GetItemCountSafe(17056)
            if feathers > 0 then
                Push("|cff66ddffFALLING! Cast SLOW FALL! (" .. feathers .. " feathers)|r", 0.35, 0.85, 1.0)
            else
                Push("|cffff5544FALLING! NO LIGHT FEATHERS — BLINK / ICE BLOCK!|r", 1.0, 0.35, 0.25)
            end
        end
    end

    -- Ice Block Safe-Exit / Low HP / Healthstone / Potion
    if cfg.alertDefensives ~= false and inCombat then
        if buffs["ice block"] and hpPct >= 70 then
            Push("|cff33ff99ICE BLOCK: HP SAFE (" .. math.floor(hpPct) .. "%) -> CANCEL & DPS!|r", 0.20, 0.95, 0.55)
        elseif cfg.hardcoreSafeMode and hpPct <= 45 and not buffs["ice block"] then
            -- #525 Hardcore-Safe Ultra-Conservative HP Alert
            Push("|cffff2222[HC SAFE] HP " .. math.floor(hpPct) .. "% -> DEFENSIVE / NOVA / BLINK!|r", 1.0, 0.15, 0.15)
        elseif hpPct <= 25 and not buffs["ice block"] and NS.IsSpellKnownByName("Ice Block") then
            if NS.IsSpellReady("Ice Block") then
                Push("|cff55eeffLOW HP! ICE BLOCK READY!|r", 0.25, 0.90, 1.0)
            elseif NS.IsSpellKnownByName("Cold Snap") and NS.IsSpellReady("Cold Snap") then
                -- #127 Cold Snap -> Ice Block combo!
                Push("|cff33ffffLOW HP! COLD SNAP -> ICE BLOCK!|r", 0.20, 1.0, 1.0)
            end
        elseif hpPct <= 35 and not buffs["ice block"] then
            local hItem = GetReadyHealthConsumable(now)
            if hItem then
                Push("|cffff6655LOW HP (" .. math.floor(hpPct) .. "%) -> Use " .. hItem.name .. "!|r", 1.0, 0.35, 0.30)
            end
        end
    end

    if cfg.alertDrown ~= false and cfg.alertDefensives ~= false and GetMirrorTimerProgress then
        local okB, prog = pcall(GetMirrorTimerProgress, "BREATH")
        prog = okB and NS.Readable(prog) or nil
        if type(prog) == "number" and prog > 0 and prog < 12000 then
            Push("|cff33ddffLOW BREATH — SURFACE NOW!|r", 0.20, 0.85, 1.0)
        end
    end

    if cfg.alertDazed ~= false and cfg.alertDefensives ~= false and debuffs and debuffs["dazed"] then
        Push("|cffffbb33DAZED! Blink / Frost Nova!|r", 1.0, 0.72, 0.20)
    end

    if cfg.alertHeartbeat ~= false and cfg.alertDefensives ~= false and inCombat and hpPct > 0 and hpPct <= 25 and not buffs["ice block"] then
        if (now - lastHeartbeatTime) >= 3.5 then
            lastHeartbeatTime = now
            PlayAlertSound("lowHP", "bell")
        end
    end

    -- Tank Pull Grace
    if cfg.alertTankPullGrace ~= false and NS.DungeonRaid and NS.DungeonRaid:ShouldWaitForTank() then
        Push("|cffffcc33TANK PULLING — WAIT BEFORE AoE!|r", 1.0, 0.78, 0.20)
    end

    -- Combat Extras
    if NS.CombatExtras then
        local exMsg, exR, exG, exB = NS.CombatExtras:EvaluateAlerts(buffs, targetDebuffs)
        if exMsg then Push(exMsg, exR or 1, exG or 0.7, exB or 0.2) end
    end

    -- Spec Mastery alerts (v6.0)
    if NS.SpecMastery then
        local smMsg, smR, smG, smB = NS.SpecMastery:EvaluateMasteryAlerts(buffs, targetDebuffs)
        if smMsg then Push(smMsg, smR or 0.7, smG or 0.5, smB or 1.0) end
    end

    -- Custom WeakAuras-free missing-buff triggers (v6.0)
    if NS.Engine then
        local trMsg, trR, trG, trB = NS.Engine:EvaluateCustomTriggers(buffs)
        if trMsg then Push(trMsg, trR or 1, trG or 0.7, trB or 0.2) end
    end

    -- PvP Playbook live alerts (v6.0)
    if NS.PvPPlaybooks then
        local pbMsg, pbR, pbG, pbB = NS.PvPPlaybooks:EvaluatePvPAlerts(buffs, debuffs)
        if pbMsg then Push(pbMsg, pbR or 1, pbG or 0.4, pbB or 0.3) end
    end

    -- DungeonRaid priority alerts
    if NS.DungeonRaid then
        local drMsg, drR, drG, drB = NS.DungeonRaid:GetPriorityAlert()
        if drMsg then Push(drMsg, drR or 1, drG or 0.3, drB or 0.3) end
    end

    -- PvP priority alerts
    if NS.PvP then
        local pvpMsg, pR, pG, pB = NS.PvP:GetPriorityAlert(buffs, debuffs)
        if pvpMsg then Push(pvpMsg, pR or 0.3, pG or 0.85, pB or 1.0) end
    end

    -- Counterspell Interrupt & Reactive Fire/Frost Ward
    if UnitExists("target") and UnitCanAttack("player", "target") then
        local castName, _, _, _, notInt = NS.GetUnitCastSafe("target")
        if type(castName) == "string" and castName ~= "" then
            if cfg.alertInterrupt ~= false and notInt ~= true
                and NS.IsSpellKnownByName("Counterspell") and NS.IsSpellReady("Counterspell")
                and NS.IsSpellInRangeSafe("Counterspell", "target") then
                local lowC = string.lower(castName)
                if MatchesAny(lowC, CRITICAL_KICK_PATTERNS) then
                    if (now - lastCritKickSound) >= 2.5 then
                        lastCritKickSound = now
                        PlayAlertSound("critKick", "bell")
                    end
                    Push("|cffff2244CRITICAL KICK: " .. castName .. " (COUNTERSPELL!)|r", 1.0, 0.15, 0.25)
                else
                    Push("|cffff44ffINTERRUPT: " .. castName .. " (Counterspell!)|r", 1.0, 0.25, 0.85)
                end
            elseif cfg.alertDefensives ~= false and inCombat then
                local lowCast = string.lower(castName)
                if not buffs["fire ward"] and MatchesAny(lowCast, FIRE_CAST_PATTERNS)
                    and NS.IsSpellKnownByName("Fire Ward") and NS.IsSpellReady("Fire Ward") then
                    Push("|cffff7722INCOMING FIRE (" .. castName .. ") -> FIRE WARD!|r", 1.0, 0.48, 0.15)
                elseif not buffs["frost ward"] and MatchesAny(lowCast, FROST_CAST_PATTERNS)
                    and NS.IsSpellKnownByName("Frost Ward") and NS.IsSpellReady("Frost Ward") then
                    Push("|cff44ddffINCOMING FROST (" .. castName .. ") -> FROST WARD!|r", 0.30, 0.88, 1.0)
                end
            end
        end
    end

    -- Decurse Alert
    if cfg.alertDecurse ~= false and hasCurse and NS.IsSpellKnownByName("Remove Lesser Curse") then
        Push("|cffbb66ffCURSED! Cast Remove Lesser Curse!|r", 0.75, 0.35, 1.0)
    end

    -- #1 FIXED Mana Gem cooldown check using NS.GetItemCooldownSafe!
    local lowManaThresh = cfg.lowManaPct or 25
    if cfg.alertMana ~= false and inCombat and manaPct <= lowManaThresh then
        local gem = GetBestOwnedManaGem()
        local pushedMana = false
        if gem then
            local s, d = NS.GetItemCooldownSafe(gem.id)
            if d <= 1.5 or (s + d - now) <= 0.1 then
                Push("|cff33ff99LOW MANA (" .. math.floor(manaPct) .. "%) -> Use " .. gem.name .. "!|r", 0.20, 0.95, 0.55)
                pushedMana = true
            end
        end
        if not pushedMana and NS.IsSpellKnownByName("Evocation") and NS.IsSpellReady("Evocation") then
            Push("|cff44bbffLOW MANA (" .. math.floor(manaPct) .. "%) -> EVOCATION READY!|r", 0.25, 0.75, 1.0)
        end
    end

    -- #77 Clearcasting emergency note at low mana
    if inCombat and manaPct <= 20 and buffs["clearcasting"] then
        Push("|cff33ff99CLEARCASTING — Cast big free spell!|r", 0.20, 1.0, 0.65)
    end

    -- Wand finish
    if cfg.alertWand ~= false and inCombat and UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") then
        local thp = NS.Readable(UnitHealth("target"))
        local thpMax = NS.Readable(UnitHealthMax("target"))
        if type(thp) == "number" and type(thpMax) == "number" and thpMax > 0 then
            local tPct = (thp / thpMax) * 100
            if tPct > 0 and tPct <= 15 and manaPct < 80 then
                Push("|cffffdd55Target " .. math.floor(tPct) .. "% -> Finish with WAND!|r", 1.0, 0.85, 0.30)
            end
        end
    end

    local buffsBlocked = NS.Core and (NS.Core.buffsRestricted or NS.Core.auraIndexRestricted)

    -- Frost Ice Barrier DPS Upkeep
    local activeSpec = NS.GetActiveSpec()
    if cfg.alertBuffs ~= false and not buffsBlocked and activeSpec == "FROST" and inCombat and not buffs["ice barrier"] then
        if NS.IsSpellKnownByName("Ice Barrier") and NS.IsSpellReady("Ice Barrier") then
            Push("|cff44ddffCAST ICE BARRIER (+Frost DMG)!|r", 0.30, 0.88, 1.0)
        end
    end

    -- Buffs & Context Checks (#74 expiring <3m, #79 Brilliance, #83 Wrong Armor)
    if cfg.alertBuffs ~= false and not buffsBlocked then
        local armorBuff = buffs["mage armor"] or buffs["ice armor"] or buffs["frost armor"] or buffs["molten armor"]
        local bestArmor = NS.GetBestKnownArmorLabel(activeSpec)
        local knowsMageArmor = NS.KnowsSpellAtLevel("Mage Armor", 34)
        local knowsAI = NS.KnowsSpellAtLevel("Arcane Intellect", 1)
        if not armorBuff then
            if bestArmor and (not NS.UXAndGroupSuite or NS.UXAndGroupSuite:CanPostAlert("armor")) then
                Push("|cffff5544MISSING " .. bestArmor .. "!|r", 1.0, 0.30, 0.25)
            end
        elseif not inCombat then
            if type(armorBuff.expire) == "number" and (armorBuff.expire - now) > 0 and (armorBuff.expire - now) < 180 then
                Push("|cffffbb33Armor expiring soon (<3m)!|r", 1.0, 0.72, 0.20)
            elseif IsInRaid and IsInRaid() and (buffs["frost armor"] or buffs["ice armor"]) and activeSpec ~= "FROST" and knowsMageArmor then
                Push("|cffffcc33RAID TIP: Swap to MAGE ARMOR for regen!|r", 1.0, 0.80, 0.25)
            end
        end

        local intBuff = buffs["arcane intellect"] or buffs["arcane brilliance"]
        if not intBuff and knowsAI and (not NS.UXAndGroupSuite or NS.UXAndGroupSuite:CanPostAlert("int")) then
            Push("|cff66aaffMISSING ARCANE INTELLECT!|r", 0.35, 0.65, 1.0)
        elseif not inCombat and intBuff and type(intBuff.expire) == "number" and (intBuff.expire - now) > 0 and (intBuff.expire - now) < 180 then
            Push("|cff66aaffIntellect expiring soon (<3m)!|r", 0.35, 0.65, 1.0)
        end

        if not inCombat and knowsAI and NS.DungeonRaid then
            local missParty = NS.DungeonRaid:GetMissingPartyIntellectCount()
            if missParty >= 3 and NS.KnowsSpellAtLevel("Arcane Brilliance", 56) and NS.GetItemCountSafe(17020) > 0 then
                Push("|cff66aaff" .. missParty .. " missing Int -> Cast ARCANE BRILLIANCE!|r", 0.35, 0.65, 1.0)
            elseif missParty > 0 then
                Push("|cff66aaff" .. missParty .. " PARTY MEMBER(S) MISSING INTELLECT!|r", 0.35, 0.65, 1.0)
            end
        end
    end

    -- Out-of-Combat QoL (#73 Durability/Wand, #80 Reagents in dungeon/town, #81 Feathers, #82 Oils)
    if not inCombat and cfg.alertOOC ~= false then
        if GetInventoryItemID then
            local okW, wid = pcall(GetInventoryItemID, "player", 18)
            local pLvl = NS.Readable(UnitLevel and UnitLevel("player"))
            if not (okW and NS.Readable(wid)) and type(pLvl) == "number" and pLvl >= 15 then
                Push("|cffff9933NO WAND EQUIPPED!|r", 1.0, 0.60, 0.20)
            end
        end
        local minDur = GetLowestDurabilityPct()
        if minDur < 20 then
            Push(string.format("|cffff5544LOW DURABILITY (%.0f%%) — REPAIR!|r", minDur), 1.0, 0.30, 0.25)
        end

        if not GetBestOwnedManaGem() and (NS.IsSpellKnownByName("Conjure Mana Emerald") or NS.IsSpellKnownByName("Conjure Mana Ruby")
            or NS.IsSpellKnownByName("Conjure Mana Citrine") or NS.IsSpellKnownByName("Conjure Mana Jade") or NS.IsSpellKnownByName("Conjure Mana Agate")) then
            Push("|cff33eeaa0 Mana Gems -> Conjure Mana Gem!|r", 0.20, 0.88, 0.65)
        end

        if NS.IsSpellKnownByName("Conjure Water") and GetTotalItems(NS.CONJURED_WATER_IDS) < 6 then
            Push("|cff55bbffLow Conjured Water (<6) -> Conjure Water|r", 0.30, 0.70, 1.0)
        end

        if cfg.alertOilReminder ~= false and IsInGroup and IsInGroup() and GetWeaponEnchantInfo then
            local hasWiz = GetTotalItems(NS.WIZARD_OIL_IDS) > 0
            local hasManaOil = GetTotalItems(NS.MANA_OIL_IDS) > 0
            if hasWiz or hasManaOil then
                local okO, hasMH, mhExp = pcall(GetWeaponEnchantInfo)
                hasMH = okO and NS.Readable(hasMH) == true
                mhExp = okO and NS.Readable(mhExp) or 0
                if not hasMH or (type(mhExp) == "number" and mhExp < 300000) then
                    local rec = (NS.GetActiveSpec() == "ARCANE" and hasManaOil) and "MANA OIL" or "WIZARD OIL"
                    Push("|cffc084ffAPPLY " .. rec .. " TO WEAPON!|r", 0.78, 0.45, 1.0)
                end
            end
        end

        if NS.QoL then
            local freeSlots = NS.QoL:GetFreeBagSlots()
            if freeSlots <= 3 then
                Push("|cffff9933LOW BAG SPACE (" .. freeSlots .. " slots left)!|r", 1.0, 0.60, 0.20)
            end
        end

        local inInst = IsInInstance and select(1, pcall(IsInInstance)) and NS.Readable(select(2, pcall(IsInInstance)))
        if (IsResting and IsResting()) or inInst == true then
            for i = 1, #NS.REAGENTS do
                local r = NS.REAGENTS[i]
                local cnt = NS.GetItemCountSafe(r.id)
                if cnt > 0 and cnt < 5 then
                    Push("|cffffbb44Low Reagent: " .. r.name .. " (" .. cnt .. " left)|r", 1.0, 0.75, 0.25)
                end
            end
        end
    end

    if #queue > 0 then
        local first = queue[1]
        local second = queue[2] and ("|cffcccccc" .. queue[2].text .. "|r") or nil
        SetBanner(first.text, first.r, first.g, first.b, second)
    else
        self.frame:Hide()
    end
end
