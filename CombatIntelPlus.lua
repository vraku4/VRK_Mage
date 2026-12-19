local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- CombatIntelPlus.lua — VRK_Mage v6.7.0 (#951–#970)
-- #951 Rolling Target TTK Estimator (6-sample window)
-- #952 Execute-Phase Alert (<20% HP finish recommendation)
-- #953 Enemy Caster Interrupt Whitelist (priority PvE/PvP spells)
-- #954 Non-Interruptible Shield Detector (notInt flag suppression)
-- #955 Enemy Shield / Reflect / Immunity Aura Scanner
-- #956 Spellsteal / Purge Opportunity Radar
-- #957 School Lockout Cross-School Fallback Suggester
-- #958 Active DoT / Debuff Uptime Tracker on Target
-- #959 Winter's Chill / Improved Scorch Stack Maintainer
-- #960 Burn / Sustain / Conserve / Evocate Phase Advisor
-- #961 Mana-to-Evocation Seconds Estimator
-- #962 Wand vs Spell Break-Even Advisor
-- #963 Multi-Mob Hostile Nameplate Counter
-- #964 Target-of-Target Aggro Watcher (group-safe)
-- #965 Boss Enrage / Frenzy Aura Alert
-- #966 Multi-Tier Spell Range Checker (20/30/35-40y)
-- #967 Instant-Cast Movement Helper
-- #968 Trinket Slots 13/14 & Burst CD Sync Checker
-- #969 Combat Session Proxy Telemetry (no CLEU)
-- #970 Compact Movable Combat Intel Micro-Bar + /vrkmage intel / steal
-- ============================================================
local CI = {}
NS.CombatIntelPlus = CI

-- #953 High-priority enemy casts worth Counterspelling immediately
local INTERRUPT_PRIORITY = {
    ["heal"] = "HIGH", ["greater heal"] = "HIGH", ["healing touch"] = "HIGH",
    ["healing wave"] = "HIGH", ["holy light"] = "HIGH", ["flash heal"] = "HIGH",
    ["flash of light"] = "HIGH", ["regrowth"] = "HIGH", ["chain heal"] = "HIGH",
    ["deep sleep"] = "CRIT", ["polymorph"] = "CRIT", ["fear"] = "CRIT",
    ["psychic scream"] = "CRIT", ["mind control"] = "CRIT", ["cyclone"] = "CRIT",
    ["frostbolt volley"] = "CRIT", ["arcane explosion"] = "CRIT",
    ["shadow bolt volley"] = "CRIT", ["rain of fire"] = "HIGH",
    ["mind blast"] = "MED", ["shadow bolt"] = "MED", ["pyroblast"] = "HIGH",
    ["soul fire"] = "CRIT", ["banish"] = "HIGH", ["dominate mind"] = "CRIT",
    ["entangling roots"] = "MED", ["shackle undead"] = "MED",
    ["mana burn"] = "HIGH", ["chain lightning"] = "HIGH",
}

-- #955 Enemy immunities / reflects / wards
local ENEMY_BLOCK_AURAS = {
    ["divine shield"] = "IMMUNE",
    ["ice block"] = "IMMUNE",
    ["blessing of protection"] = "PHYS IMMUNE",
    ["anti-magic shell"] = "MAGIC IMMUNE",
    ["spell reflection"] = "REFLECT!",
    ["grounding totem effect"] = "GROUNDING!",
    ["deterrence"] = "DEFLECT",
    ["cloak of shadows"] = "MAGIC IMMUNE",
}

-- #956 High-value Spellsteal / magic buffs
local STEALABLE_BUFFS = {
    ["power word: shield"] = "Absorb",
    ["ice barrier"] = "Absorb",
    ["mana shield"] = "Absorb",
    ["innervate"] = "HUGE MANA!",
    ["blessing of freedom"] = "Freedom!",
    ["blessing of protection"] = "BoP",
    ["rejuvenation"] = "HoT",
    ["regrowth"] = "HoT",
    ["renew"] = "HoT",
    ["bloodlust"] = "HASTE!",
    ["heroism"] = "HASTE!",
    ["power infusion"] = "HASTE/DMG!",
    ["arcane power"] = "DMG!",
    ["icy veins"] = "HASTE!",
    ["mage armor"] = "Armor",
    ["molten armor"] = "Armor",
}

-- #965 Boss Enrage / Frenzy buffs
local ENRAGE_AURAS = {
    ["enrage"] = true, ["frenzy"] = true, ["berserk"] = true,
    ["unholy frenzy"] = true, ["bloodrage"] = true, ["recklessness"] = true,
}

-- #958 Tracked target debuffs
local TRACKED_DEBUFFS = {
    { key = "winter's chill",   label = "WC",   warnUnder = 4 },
    { key = "fire vulnerability", label = "Scorch", warnUnder = 4 },
    { key = "ignite",           label = "Ign",  warnUnder = 0 },
    { key = "frostbite",        label = "FBite", warnUnder = 0 },
    { key = "frost nova",       label = "Nova", warnUnder = 0 },
    { key = "polymorph",        label = "Poly", warnUnder = 6 },
    { key = "slow",             label = "Slow", warnUnder = 3 },
    { key = "chilled",          label = "Chill", warnUnder = 0 },
}

-- State
local ttkSamples = {}
local lastTargetGUID = nil
local lastExecGUID = nil
local lastAggroWarn = 0
local lastEnrageGUID = nil
local lastMaintWarn = 0
local lastManaSample = { t = 0, cur = 0, burnRate = 0 }
local proxy = { fights = 0, casts = 0, instants = 0, kicks = 0, startT = 0, peakManaSpent = 0, fightStartMana = 0 }

-- #951 Rolling Target TTK Estimator
local function UpdateTTK()
    if not (UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")) then
        wipe(ttkSamples)
        lastTargetGUID = nil
        return nil, nil
    end
    local guid = UnitGUID and NS.Readable(UnitGUID("target")) or nil
    if guid ~= lastTargetGUID then
        wipe(ttkSamples)
        lastTargetGUID = guid
    end
    local okC, hp = pcall(UnitHealth, "target")
    local okM, hpMax = pcall(UnitHealthMax, "target")
    hp = okC and NS.Readable(hp) or nil
    hpMax = okM and NS.Readable(hpMax) or nil
    if type(hp) ~= "number" or type(hpMax) ~= "number" or hpMax <= 0 then
        return nil, nil
    end
    local pct = (hp / hpMax) * 100
    local now = GetTime()
    local n = #ttkSamples
    if n == 0 or (now - ttkSamples[n].t) >= 0.45 then
        ttkSamples[n + 1] = { t = now, hp = hp }
        if #ttkSamples > 8 then table.remove(ttkSamples, 1) end
    end
    if #ttkSamples >= 2 then
        local first, last = ttkSamples[1], ttkSamples[#ttkSamples]
        local dt = last.t - first.t
        local dh = first.hp - last.hp
        if dt >= 0.8 and dh > 0 then
            local dps = dh / dt
            return math.min(999, hp / dps), pct
        end
    end
    return nil, pct
end

-- #953 & #954 Enemy Cast Interrupt Evaluation
function CI:EvaluateInterrupt(unit)
    unit = unit or "target"
    if not (UnitExists(unit) and UnitCanAttack("player", unit)) then return nil end
    local cName, _, endMS, kind, notInt = NS.GetUnitCastSafe(unit)
    if not cName then return nil end
    if notInt then
        return { spell = cName, interruptible = false, prio = "IMMUNE", rem = 0 }
    end
    local low = string.lower(cName)
    local prio = INTERRUPT_PRIORITY[low] or "LOW"
    if prio == "LOW" then
        for k, p in pairs(INTERRUPT_PRIORITY) do
            if string.find(low, k, 1, true) then prio = p; break end
        end
    end
    local rem = (type(endMS) == "number") and math.max(0, (endMS / 1000) - GetTime()) or 0
    return { spell = cName, interruptible = true, prio = prio, rem = rem, kind = kind }
end

-- #955, #956 & #965 Target Helpful Aura Scanner (Shields, Spellsteal, Enrage)
function CI:ScanTargetBuffs()
    local blocks, steals, enrages = {}, {}, {}
    if not (UnitExists("target") and UnitCanAttack("player", "target")) then
        return blocks, steals, enrages
    end
    local function CheckAuraName(name, dur, exp)
        if type(name) ~= "string" or name == "" then return end
        local low = string.lower(name)
        if ENEMY_BLOCK_AURAS[low] then
            blocks[#blocks + 1] = { name = name, tag = ENEMY_BLOCK_AURAS[low] }
        end
        if STEALABLE_BUFFS[low] then
            local rem = (type(exp) == "number" and exp > 0) and math.max(0, exp - GetTime()) or nil
            steals[#steals + 1] = { name = name, tag = STEALABLE_BUFFS[low], rem = rem }
        end
        if ENRAGE_AURAS[low] then
            enrages[#enrages + 1] = name
        end
    end

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HELPFUL")
            if not ok or NS.IsSecret(a) or a == nil then break end
            if type(a) == "table" then
                CheckAuraName(NS.Readable(a.name), NS.Readable(a.duration), NS.Readable(a.expirationTime))
            end
        end
    elseif UnitBuff then
        for i = 1, 40 do
            local ok, name, _, _, _, dur, exp = pcall(UnitBuff, "target", i)
            if not ok or NS.IsSecret(name) or not name then break end
            CheckAuraName(NS.Readable(name), NS.Readable(dur), NS.Readable(exp))
        end
    end
    return blocks, steals, enrages
end

-- #957 Cross-School Fallback Suggester when locked out
function CI:GetLockoutFallback()
    local school, rem = NS.GetPlayerSchoolLockout()
    if not school then return nil end
    if school == "Frost" then
        if NS.IsSpellKnownByName("Fireball") then return "Fireball", school, rem end
        if NS.IsSpellKnownByName("Scorch") then return "Scorch", school, rem end
        return "Arcane Missiles", school, rem
    elseif school == "Fire" then
        if NS.IsSpellKnownByName("Frostbolt") then return "Frostbolt", school, rem end
        return "Arcane Missiles", school, rem
    elseif school == "Arcane" then
        if NS.GetActiveSpec() == "FIRE" then return "Fireball", school, rem end
        return "Frostbolt", school, rem
    end
    return "Shoot (Wand)", school, rem
end

-- #958 & #959 Target Debuff Uptime + WC/Scorch Maintenance
function CI:GetTrackedDebuffs(targetDebuffs)
    local out, warnings = {}, {}
    if type(targetDebuffs) ~= "table" then return out, warnings end
    local now = GetTime()
    for i = 1, #TRACKED_DEBUFFS do
        local td = TRACKED_DEBUFFS[i]
        local a = targetDebuffs[td.key]
        if a then
            local rem = (type(a.expire) == "number" and a.expire > 0) and math.max(0, a.expire - now) or nil
            local stacks = (type(a.stacks) == "number") and a.stacks or 0
            out[#out + 1] = { key = td.key, label = td.label, rem = rem, stacks = stacks }
            if td.warnUnder > 0 and rem and rem > 0 and rem < td.warnUnder then
                warnings[#warnings + 1] = string.format("Refresh %s (%.1fs)", td.label, rem)
            end
        end
    end
    return out, warnings
end

-- #966 Multi-Tier Spell Range Checker
function CI:GetRangeTier()
    if not (UnitExists("target") and UnitCanAttack("player", "target")) then return "NO TGT" end
    if NS.IsSpellKnownByName("Frost Nova") and NS.IsSpellInRangeSafe("Frost Nova", "target") then
        -- Note: Nova isn't a targeted range check everywhere; use Fire Blast (20y) / Poly (30y) / Frostbolt (30-36y)
    end
    if NS.CheckCloseRangeSafe and NS.CheckCloseRangeSafe("target") then return "<10y" end
    if NS.IsSpellKnownByName("Fire Blast") and NS.IsSpellInRangeSafe("Fire Blast", "target") then return "<=20y" end
    if NS.IsSpellKnownByName("Polymorph") and NS.IsSpellInRangeSafe("Polymorph", "target") then return "21-30y" end
    if NS.IsSpellKnownByName("Frostbolt") and NS.IsSpellInRangeSafe("Frostbolt", "target") then return "31-36y" end
    if NS.IsSpellKnownByName("Fireball") and NS.IsSpellInRangeSafe("Fireball", "target") then return "31-41y" end
    return "OOR"
end

-- #967 Instant-Cast Movement Helper
function CI:GetMoveInstant(buffs)
    local speed = GetUnitSpeed and NS.Readable(GetUnitSpeed("player")) or 0
    if type(speed) ~= "number" or speed <= 0.1 then return nil end
    if buffs then
        if buffs["presence of mind"] then return "PoM Cast!" end
        if buffs["hot streak"] or buffs["instant pyroblast"] then return "Pyroblast!" end
        if buffs["brain freeze"] then return "Fireball (BF)!" end
    end
    if NS.IsSpellKnownByName("Ice Lance") and NS.IsSpellReady("Ice Lance") then return "Ice Lance" end
    if NS.IsSpellKnownByName("Fire Blast") and NS.IsSpellReady("Fire Blast") then return "Fire Blast" end
    if NS.IsSpellKnownByName("Arcane Explosion") then return "AE (if melee)" end
    if NS.IsSpellKnownByName("Cone of Cold") and NS.IsSpellReady("Cone of Cold") then return "CoC" end
    return "Keep moving"
end

-- #968 Trinket Slots 13/14 & Burst CD Sync Checker
function CI:CheckTrinketSync()
    local readySlots = {}
    if GetInventoryItemCooldown and GetInventoryItemLink then
        for _, slot in ipairs({ 13, 14 }) do
            local okL, link = pcall(GetInventoryItemLink, "player", slot)
            link = okL and NS.Readable(link) or nil
            if type(link) == "string" then
                local okC, s, d, e = pcall(GetInventoryItemCooldown, "player", slot)
                if okC then
                    s, d, e = NS.Readable(s) or 0, NS.Readable(d) or 0, NS.Readable(e)
                    local rem = (type(d) == "number" and d > 1.5 and type(s) == "number") and math.max(0, (s + d) - GetTime()) or 0
                    if e ~= 0 and rem <= 0.1 then readySlots[#readySlots + 1] = slot end
                end
            end
        end
    end
    local majorReady = false
    for _, sp in ipairs({ "Arcane Power", "Combustion", "Icy Veins" }) do
        if NS.IsSpellKnownByName(sp) and NS.IsSpellReady(sp) then majorReady = true; break end
    end
    return readySlots, majorReady
end

-- #963 Hostile Visible Nameplate Counter
function CI:CountHostilePlates()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return 0 end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return 0 end
    local count = 0
    for i = 1, #plates do
        local p = plates[i]
        local u = p and p.namePlateUnitToken
        if u and UnitExists(u) and UnitCanAttack("player", u) and not UnitIsDead(u) then
            count = count + 1
        end
    end
    return count
end

-- #960 Burn vs Sustain vs Conserve vs Evocate Phase & #961 Time-to-Evo
function CI:GetCombatPhase(manaPct, hpPct, ttk)
    local evoReady = NS.IsSpellKnownByName("Evocation") and NS.IsSpellReady("Evocation")
    local _, majorReady = self:CheckTrinketSync()
    if manaPct <= 18 and evoReady then return "EVOCATE", "|cff55ccff" end
    if (hpPct and hpPct <= 20) or (ttk and ttk <= 8) then return "EXECUTE", "|cffff6655" end
    if majorReady and manaPct >= 55 and (not ttk or ttk >= 12) then return "BURN", "|cffff44ff" end
    if manaPct <= 35 then return "CONSERVE", "|cffffcc33" end
    return "SUSTAIN", "|cff33ff99"
end

function CI:GetSecondsToEvo(curMana, maxMana)
    if not curMana or not maxMana or maxMana <= 0 then return nil end
    local targetFloor = maxMana * 0.18
    if curMana <= targetFloor then return 0 end
    if lastManaSample.burnRate <= 5 then return nil end
    return (curMana - targetFloor) / lastManaSample.burnRate
end

-- #962 Wand vs Spell Break-Even Advisor
function CI:ShouldWandFinish(manaPct, hpPct, ttk)
    if not hpPct then return false end
    if manaPct < 10 then return true, "OOM (<10% MP)" end
    if hpPct < 12 and (not ttk or ttk < 4.5) then return true, "Low HP finish" end
    return false
end

-- #969 Session Proxy Event Hooks
function CI:OnCombatStart()
    proxy.startT = GetTime()
    local curM = NS.GetPlayerManaSafe()
    proxy.fightStartMana = curM or 0
end

function CI:OnCombatEnd()
    if proxy.startT > 0 then
        local dur = GetTime() - proxy.startT
        if dur >= 1 then
            proxy.fights = proxy.fights + 1
            local curM = NS.GetPlayerManaSafe()
            local spent = math.max(0, (proxy.fightStartMana or 0) - (curM or 0))
            if spent > proxy.peakManaSpent then proxy.peakManaSpent = spent end
        end
        proxy.startT = 0
    end
end

function CI:OnSpellCast(lowName, buffs)
    proxy.casts = proxy.casts + 1
    if lowName and (string.find(lowName, "fire blast", 1, true)
        or string.find(lowName, "ice lance", 1, true)
        or string.find(lowName, "counterspell", 1, true)
        or (string.find(lowName, "pyroblast", 1, true) and buffs and (buffs["hot streak"] or buffs["instant pyroblast"]))
        or (string.find(lowName, "arcane missiles", 1, true) and buffs and buffs["missile barrage"])) then
        proxy.instants = proxy.instants + 1
    end
end

function CI:OnKickSuccess()
    proxy.kicks = proxy.kicks + 1
end

-- #970 Compact Movable Combat Intel Micro-Bar
function CI:InitBar()
    if self.bar then return end
    local f = CreateFrame("Frame", "VRKMageCombatIntelBar", UIParent, "BackdropTemplate")
    f:SetSize(256, 22)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 224)
    f:SetMovable(true); f:EnableMouse(false); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    f:SetBackdropColor(0.04, 0.05, 0.11, 0.86)
    f:SetBackdropBorderColor(0.45, 0.72, 1.0, 0.85)
    f:SetScript("OnDragStart", function(sf) if not (VRKMageDB and VRKMageDB.locked) then sf:StartMoving() end end)
    f:SetScript("OnDragStop", function(sf) sf:StopMovingOrSizing(); if NS.Core then NS.Core:SnapFramePos(sf, "intelBarPos") end end)
    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", 0, 0)
    txt:SetText("Intel Ready")
    f.text = txt
    f:Hide()
    self.bar = f
end

function CI:ApplySettings()
    if not self.bar then return end
    local locked = not (VRKMageDB and VRKMageDB.locked == false)
    self.bar:EnableMouse(not locked)
    self.bar:SetScale((VRKMageDB and VRKMageDB.scale) or 1.0)
    if VRKMageDB and VRKMageDB.intelBarPos and VRKMageDB.intelBarPos.point then
        local p = VRKMageDB.intelBarPos
        self.bar:ClearAllPoints()
        self.bar:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 224)
    end
    local show = (VRKMageDB and VRKMageDB.showCombatIntelBar == true)
    self.bar:SetShown(show)
end

function CI:OnSlowTick(buffs, targetDebuffs)
    local curM, maxM, manaPct = NS.GetPlayerManaSafe()
    local now = GetTime()
    if lastManaSample.t > 0 then
        local dt = now - lastManaSample.t
        if dt >= 0.4 and curM and lastManaSample.cur > curM then
            local rate = (lastManaSample.cur - curM) / dt
            lastManaSample.burnRate = (lastManaSample.burnRate * 0.6) + (rate * 0.4)
        elseif dt >= 1.5 and curM and curM >= lastManaSample.cur then
            lastManaSample.burnRate = lastManaSample.burnRate * 0.7
        end
    end
    lastManaSample.t = now
    lastManaSample.cur = curM or 0

    local ttk, hpPct = UpdateTTK()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local guid = UnitExists("target") and UnitGUID and NS.Readable(UnitGUID("target")) or nil

    -- #952 Execute alert once per target
    if inCombat and hpPct and hpPct <= 20 and guid and guid ~= lastExecGUID and (VRKMageDB and VRKMageDB.alertIntel ~= false) then
        lastExecGUID = guid
        if NS.Alerts and NS.Alerts.ShowToast and (not NS.UXPolishAndDevSuite or NS.UXPolishAndDevSuite:CanShowToast("info")) then
            NS.Alerts:ShowToast("|cffff7755EXECUTE (<20%) — Finish fast!|r", 2.5)
        end
    end

    -- #964 Target-of-Target Aggro Watcher in groups
    local tgtIsMe = false
    if inCombat and IsInGroup and IsInGroup() and UnitExists("target") and UnitIsUnit then
        local okU, resU = pcall(UnitIsUnit, "targettarget", "player")
        tgtIsMe = okU and NS.Readable(resU) == true
    end
    if tgtIsMe then
        if (now - lastAggroWarn) >= 10 then
            lastAggroWarn = now
            if NS.Alerts and NS.Alerts.ShowToast then
                NS.Alerts:ShowToast("|cffff3333AGGRO ON YOU! Blink / Frost Nova / Ice Block!|r", 3)
            end
        end
    end

    -- #965 Enrage alert & #955/#956 Buff checks
    local blocks, steals, enrages = self:ScanTargetBuffs()
    if #enrages > 0 and guid and guid ~= lastEnrageGUID then
        lastEnrageGUID = guid
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffff4422TARGET ENRAGED (" .. enrages[1] .. ")!|r", 3)
        end
    end

    -- #959 Debuff refresh warning
    local _, debuffWarns = self:GetTrackedDebuffs(targetDebuffs)
    if inCombat and #debuffWarns > 0 and (now - lastMaintWarn) >= 8 then
        lastMaintWarn = now
        if NS.Alerts and NS.Alerts.ShowToast then
            NS.Alerts:ShowToast("|cffffcc33" .. debuffWarns[1] .. "|r", 2)
        end
    end

    -- Update compact micro-bar
    if self.bar and self.bar:IsShown() then
        local phase, col = self:GetCombatPhase(manaPct or 100, hpPct, ttk)
        local plates = self:CountHostilePlates()
        local rng = self:GetRangeTier()
        local ttkStr = ttk and string.format("%.0fs", ttk) or "-"
        local extra = ""
        local kick = self:EvaluateInterrupt("target")
        local fallback = self:GetLockoutFallback()
        if #blocks > 0 then
            extra = "|cffff4444" .. blocks[1].tag .. "|r"
        elseif fallback then
            extra = "|cffffaa33->" .. fallback .. "|r"
        elseif kick and kick.interruptible and (kick.prio == "CRIT" or kick.prio == "HIGH") then
            extra = "|cffff66ffKICK!|r"
        elseif #steals > 0 then
            extra = "|cff66ccffSTEAL|r"
        elseif self:ShouldWandFinish(manaPct or 100, hpPct, ttk) then
            extra = "|cffffcc33WAND|r"
        end
        self.bar.text:SetText(string.format("%s%s|r TTK:%s P:%d %s %s", col, phase, ttkStr, plates, rng, extra))
    end
end

function CI:PrintIntel()
    local curM, maxM, manaPct = NS.GetPlayerManaSafe()
    local ttk, hpPct = UpdateTTK()
    local phase, col = self:GetCombatPhase(manaPct or 100, hpPct, ttk)
    local evoS = self:GetSecondsToEvo(curM, maxM)
    local plates = self:CountHostilePlates()
    local rng = self:GetRangeTier()
    local blocks, steals, enrages = self:ScanTargetBuffs()
    local trk, maj = self:CheckTrinketSync()
    local fb = self:GetLockoutFallback()
    local buffs, _, tDebuffs = {}, {}, {}
    if NS.Core and NS.Core.GetCachedAuras then buffs, _, tDebuffs = NS.Core:GetCachedAuras() end
    local moveRec = self:GetMoveInstant(buffs)
    local debList = self:GetTrackedDebuffs(tDebuffs)
    local dStr = {}
    for i = 1, #debList do
        local d = debList[i]
        dStr[#dStr + 1] = string.format("%s(%s%s)", d.label, d.stacks > 0 and ("x" .. d.stacks .. " ") or "", d.rem and string.format("%.0fs", d.rem) or "on")
    end
    NS.Print(string.format("|cff69ccf0=== Combat Intel ===|r Phase: %s%s|r | TTK: %s | Plates: %d | Range: %s",
        col, phase, ttk and string.format("%.1fs", ttk) or "-", plates, rng))
    NS.Print(string.format("  MP: %.0f%% | ToEvo: %s | TrinketsRdy: %s | MajorCD: %s",
        manaPct or 0, evoS and string.format("%.0fs", evoS) or "-", #trk > 0 and table.concat(trk, ",") or "none", maj and "YES" or "no"))
    if #dStr > 0 then NS.Print("  Debuffs: " .. table.concat(dStr, ", ")) end
    if #blocks > 0 then NS.Print("  |cffff4444Blocked Auras:|r " .. blocks[1].name .. " (" .. blocks[1].tag .. ")") end
    if #steals > 0 then NS.Print("  |cff55ccffStealable:|r " .. steals[1].name .. " (" .. steals[1].tag .. ")") end
    if #enrages > 0 then NS.Print("  |cffff5522Enraged:|r " .. table.concat(enrages, ", ")) end
    if fb then NS.Print("  |cffffaa33Lockout Fallback:|r Cast " .. fb) end
    if moveRec then NS.Print("  Move Instant: " .. moveRec) end
    NS.Print(string.format("  Session Proxy: Fights:%d | Casts:%d | Instants:%d | Kicks:%d | PeakMana:%.0f",
        proxy.fights, proxy.casts, proxy.instants, proxy.kicks, proxy.peakManaSpent))
end

function CI:PrintStealScan()
    local blocks, steals, enrages = self:ScanTargetBuffs()
    NS.Print("|cff55ccff=== Target Buff Scan ===|r")
    if #steals == 0 and #blocks == 0 and #enrages == 0 then
        NS.Print("  No priority steal/immunity/enrage buffs detected on target.")
        return
    end
    for i = 1, #steals do
        local s = steals[i]
        NS.Print(string.format("  [STEAL] %s — %s%s", s.name, s.tag, s.rem and string.format(" (%.0fs)", s.rem) or ""))
    end
    for i = 1, #blocks do
        NS.Print(string.format("  [BLOCK] %s — |cffff4444%s|r", blocks[i].name, blocks[i].tag))
    end
    for i = 1, #enrages do
        NS.Print("  [ENRAGE] |cffff5522" .. enrages[i] .. "|r")
    end
end

function CI:Init()
    self:InitBar()
    self:ApplySettings()
end
