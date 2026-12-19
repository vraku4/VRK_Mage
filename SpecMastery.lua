local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- SpecMastery.lua — Deep Arcane (#151–185), Fire (#186–220), Frost (#221–260)
-- ============================================================
local SM = {}
NS.SpecMastery = SM

SM.mbProcsSeen = 0
SM.abCastsSinceMB = 0
SM.mbMistakes = 0
SM.lastCritStreak = 0
SM.bestCritStreak = 0
SM.highestCrit = 0
SM.flamestrikeEnd = 0
SM.blizzardWaves = 0
SM.aoePullCount = 0
SM.aoeBestPack = 0
SM.pomReadyAt = 0
SM.pomUnusedWarned = false
SM.pyroInstantCount = 0
SM.pyroHardcastCount = 0
SM.lanceShattered = 0
SM.lanceUnshattered = 0
SM.arcaneMode = "auto" -- "auto", "burn", "conserve", "trash"
SM.fireMode = "boss"   -- "boss", "aoe"
SM.frostMode = "st"    -- "st", "aoefarm", "pvp"
SM.lastCastSpell = nil
SM.lastSpellHadMB = false
SM.scorchAssignee = nil
SM.burnStartTime = 0
SM.burnTotalTime = 0
SM.conserveTotalTime = 0
SM.combatLastModeTick = 0
SM.lastABStackAlert = 0
SM.lastIBAlert = 0

local BOSS_FIRE_IMMUNE = {
    ["ragnaros"] = true, ["baron geddon"] = true, ["garr"] = true,
    ["firelord"] = true, ["magmadar"] = true, ["vaelastrasz"] = true,
    ["firemaw"] = true, ["ebonroc"] = true, ["flamegor"] = true,
}

local BOSS_FROST_IMMUNE = {
    ["sapphiron"] = true, ["azuregos"] = true, ["hydrospawn"] = true,
    ["ahune"] = true, ["princess huhuran"] = false,
}

local function GetTargetLower()
    if not UnitExists("target") then return "" end
    local n = NS.Readable(UnitName("target"))
    return type(n) == "string" and string.lower(n) or ""
end

local function IsBossOrElite()
    if not UnitExists("target") then return false end
    local okC, cls = pcall(UnitClassification, "target")
    cls = okC and NS.Readable(cls) or nil
    if cls == "worldboss" or cls == "rareelite" or cls == "elite" then return true end
    local okL, lvl = pcall(UnitLevel, "target")
    return (okL and type(NS.Readable(lvl)) == "number" and NS.Readable(lvl) < 0) or false
end

-- #151 Live AB0 -> AB4 Mana-per-Stack table
function SM:CalcArcaneBlastStackCosts()
    local baseCost = NS.GetSpellManaCost("Arcane Blast") or 195
    local abStacks = (NS.ArcaneHUD and NS.ArcaneHUD.abStacks) or 0
    -- Estimate base cost by dividing out current stack multiplier (1 + 0.5*stacks or 1 + 1.75*stacks fallback)
    local curMult = 1 + (0.5 * math.min(4, abStacks))
    local estBase = math.max(50, baseCost / curMult)
    local out = {}
    for s = 0, 4 do
        out[s] = math.floor(estBase * (1 + 0.5 * s))
    end
    return out
end

-- #183 Burn Ceiling: how many ABx4 casts fit inside remaining Arcane Power
function SM:GetAPCastCeiling(buffs)
    local ap = buffs and buffs["arcane power"]
    if not ap or type(ap.expire) ~= "number" then return 0, 0 end
    local rem = math.max(0, ap.expire - GetTime())
    local castsFit = math.floor(rem / 2.5)
    local curM = NS.GetPlayerManaSafe()
    local cost = NS.GetSpellManaCost("Arcane Blast") or 200
    local afford = cost > 0 and math.floor(curM / cost) or castsFit
    return castsFit, afford
end

-- #154 AM(MB) vs ABx4 DPS/DPM comparator
function SM:CompareMBvsAB()
    local abCost = NS.GetSpellManaCost("Arcane Blast") or 200
    local sp = (NS.GearAdvisor and NS.GearAdvisor.GetCachedTotalSP and NS.GearAdvisor:GetCachedTotalSP()) or 150
    local abDmg = 650 + sp * 0.714
    local amDmg = 980 + sp * 1.43 -- 5 fast ticks
    local abDPM = abCost > 0 and (abDmg / abCost) or 0
    return string.format("AM(MB): ~%.0f dmg (FREE) | AB: ~%.0f dmg (%.1f DPM)", amDmg, abDmg, abDPM)
end

-- #159 Observed MB proc rate
function SM:GetMBProcStats()
    local ab = math.max(1, self.abCastsSinceMB)
    local pct = (self.mbProcsSeen / ab) * 100
    return string.format("MB procs: %d / %d AB (%.0f%%) | AB-over-MB mistakes: %d", self.mbProcsSeen, self.abCastsSinceMB, pct, self.mbMistakes)
end

-- #175 Detect Arcanist / Netherwind set pieces equipped
function SM:GetEquippedMageSetCount()
    local counts = { arcanist = 0, netherwind = 0, magister = 0, bloodvine = 0 }
    for slot = 1, 18 do
        local ok, link = pcall(GetInventoryItemLink, "player", slot)
        link = ok and NS.Readable(link) or nil
        if type(link) == "string" then
            local low = string.lower(link)
            if string.find(low, "arcanist", 1, true) then counts.arcanist = counts.arcanist + 1 end
            if string.find(low, "netherwind", 1, true) then counts.netherwind = counts.netherwind + 1 end
            if string.find(low, "magister", 1, true) then counts.magister = counts.magister + 1 end
            if string.find(low, "bloodvine", 1, true) then counts.bloodvine = counts.bloodvine + 1 end
        end
    end
    return counts
end

-- #216 Effective Crit % Estimator
function SM:GetEffectiveCritPct()
    local base = 5.0
    if GetSpellCritChance then
        for _, school in ipairs({ 7, 3, 5 }) do -- Arcane=7, Fire=3, Frost=5
            local ok, c = pcall(GetSpellCritChance, school)
            c = ok and NS.Readable(c) or nil
            if type(c) == "number" and c > 0 then base = math.max(base, c) end
        end
    end
    local spec = NS.GetActiveSpec()
    if spec == "FROST" then
        local shatter = NS.GetTalentRankByName("Shatter") * 10
        return base, base + shatter
    end
    return base, base
end

-- #229 Cold Snap Reset Preview list
function SM:GetColdSnapResetList()
    local resettable = { "Ice Barrier", "Ice Block", "Icy Veins", "Frost Nova", "Cone of Cold", "Frost Ward" }
    local onCD = {}
    for i = 1, #resettable do
        local sp = resettable[i]
        if NS.IsSpellKnownByName(sp) then
            local ready, rem = NS.IsSpellReady(sp)
            if not ready and rem > 1 then
                onCD[#onCD + 1] = string.format("%s (%ds)", sp, math.ceil(rem))
            end
        end
    end
    return onCD
end

-- #209, #239, #256 Detect Forever custom spells
function SM:ScanForeverCustomSpells()
    local extras = { "Arcane Wrath", "Arcane Barrage", "Frostfire Bolt", "Living Bomb", "Deep Freeze", "Summon Water Elemental", "Dragon's Breath", "Molten Armor" }
    local found = {}
    for i = 1, #extras do
        if NS.IsSpellKnownByName(extras[i]) then found[#found + 1] = extras[i] end
    end
    return found
end

function SM:OnCombatStart()
    self.burnTotalTime = 0
    self.conserveTotalTime = 0
    self.combatLastModeTick = GetTime()
    self.blizzardWaves = 0
    self.pomUnusedWarned = false
    if NS.IsSpellKnownByName("Presence of Mind") and NS.IsSpellReady("Presence of Mind") then
        self.pomReadyAt = GetTime()
    else
        self.pomReadyAt = 0
    end
end

function SM:OnCombatEnd()
    local cfg = VRKMageDB or {}
    if cfg.rotCoach == false then return end
    local spec = NS.GetActiveSpec()
    if spec == "ARCANE" and (self.burnTotalTime + self.conserveTotalTime) >= 15 then
        local tot = self.burnTotalTime + self.conserveTotalTime
        NS.Print(string.format("|cffc084ffArcane Pacing:|r Burn %.0f%% | Conserve %.0f%% | MB mistakes: %d",
            self.burnTotalTime / tot * 100, self.conserveTotalTime / tot * 100, self.mbMistakes))
    elseif spec == "FIRE" and (self.pyroInstantCount + self.pyroHardcastCount) > 0 then
        NS.Print(string.format("|cffff7a29Fire Coach:|r Pyro Instant %d vs Hardcast %d | Best Crit Streak: %d",
            self.pyroInstantCount, self.pyroHardcastCount, self.bestCritStreak))
    elseif spec == "FROST" and (self.lanceShattered + self.lanceUnshattered) > 0 then
        NS.Print(string.format("|cff59e0ffFrost Coach:|r Ice Lance Shattered %d vs Unshattered %d | Blizz waves: %d",
            self.lanceShattered, self.lanceUnshattered, self.blizzardWaves))
    end
    self.pyroInstantCount, self.pyroHardcastCount = 0, 0
    self.lanceShattered, self.lanceUnshattered = 0, 0
end

function SM:OnSpellCast(spellLow, buffs, targetDebuffs)
    local now = GetTime()
    if string.find(spellLow, "arcane blast", 1, true) then
        self.abCastsSinceMB = self.abCastsSinceMB + 1
        if self.lastSpellHadMB then
            self.mbMistakes = self.mbMistakes + 1
        end
    elseif string.find(spellLow, "flamestrike", 1, true) then
        self.flamestrikeEnd = now + 8.0
    elseif string.find(spellLow, "blizzard", 1, true) then
        self.blizzardWaves = self.blizzardWaves + 1
    elseif string.find(spellLow, "pyroblast", 1, true) then
        if buffs and (buffs["hot streak"] or buffs["instant pyroblast"] or buffs["presence of mind"]) then
            self.pyroInstantCount = self.pyroInstantCount + 1
        else
            self.pyroHardcastCount = self.pyroHardcastCount + 1
        end
    elseif string.find(spellLow, "ice lance", 1, true) then
        local frozen = (buffs and buffs["fingers of frost"])
            or (targetDebuffs and (targetDebuffs["frost nova"] or targetDebuffs["freeze"] or targetDebuffs["frostbite"] or targetDebuffs["frozen"]))
        if frozen then self.lanceShattered = self.lanceShattered + 1
        else self.lanceUnshattered = self.lanceUnshattered + 1 end
    elseif string.find(spellLow, "presence of mind", 1, true) then
        self.pomReadyAt = 0
        self.pomUnusedWarned = false
    elseif string.find(spellLow, "frost nova", 1, true) then
        self.aoePullCount = self.aoePullCount + 1
    end
    self.lastCastSpell = spellLow
    self.lastSpellHadMB = NS.Procs and NS.Procs:IsMissileBarrageActive(buffs or {}) or false
end

function SM:OnProcSeen(procKey)
    if procKey == "missilebarrage" then
        self.mbProcsSeen = self.mbProcsSeen + 1
    end
end

function SM:EvaluateMasteryAlerts(buffs, targetDebuffs)
    local cfg = VRKMageDB or {}
    if not (InCombatLockdown and InCombatLockdown()) then return nil end
    local now = GetTime()
    local spec = NS.GetActiveSpec()
    local tLow = GetTargetLower()
    local _, _, manaPct = NS.GetPlayerManaSafe()

    -- Track burn vs conserve time
    if self.combatLastModeTick > 0 then
        local dt = math.max(0, math.min(1.0, now - self.combatLastModeTick))
        self.combatLastModeTick = now
        if spec == "ARCANE" then
            if (buffs and buffs["arcane power"]) or manaPct >= 65 then
                self.burnTotalTime = self.burnTotalTime + dt
            else
                self.conserveTotalTime = self.conserveTotalTime + dt
            end
        end
    end

    -- #181 PoM unused > 60s on boss
    if spec == "ARCANE" and self.pomReadyAt > 0 and (now - self.pomReadyAt) >= 60 and not self.pomUnusedWarned and IsBossOrElite() then
        self.pomUnusedWarned = true
        return "|cff55eeffPoM UNUSED > 60s — Pop with Burst!|r", 0.35, 0.90, 1.0
    end

    -- #153 AB Debuff Expiring (<2s)
    if spec == "ARCANE" and buffs then
        local ab = buffs["arcane blast"]
        if ab and type(ab.expire) == "number" then
            local rem = ab.expire - now
            if rem > 0.2 and rem <= 1.8 and (ab.stacks or 0) >= 2 and (now - self.lastABStackAlert) >= 5 then
                self.lastABStackAlert = now
                return string.format("|cffc084ffAB x%d expiring (%.1fs)!|r", ab.stacks or 1, rem), 0.78, 0.48, 1.0
            end
        end
        -- #155 PoM expiring in 3s
        local pom = buffs["presence of mind"]
        if pom and type(pom.expire) == "number" and (pom.expire - now) > 0 and (pom.expire - now) <= 3.0 then
            return string.format("|cff55eeffUSE PoM NOW! (%.1fs left)|r", pom.expire - now), 0.35, 0.92, 1.0
        end
        -- #156 AP active but low mana for last cast
        local ap = buffs["arcane power"]
        if ap and manaPct <= 12 then
            return "|cffff5544AP ACTIVE + LOW MANA -> GEM / EVO!|r", 1.0, 0.32, 0.28
        end
    end

    -- #198 Fire Immune Boss
    if spec == "FIRE" and BOSS_FIRE_IMMUNE[tLow] then
        return "|cffff4444BOSS FIRE IMMUNE — Swap Frost/Arcane!|r", 1.0, 0.25, 0.25
    end
    -- #190 Combustion before 5/5 Scorch warning
    if spec == "FIRE" and buffs and buffs["combustion"] and IsBossOrElite() and targetDebuffs then
        local sc = targetDebuffs["fire vulnerability"] or targetDebuffs["improved scorch"]
        if not sc or (sc.stacks or 0) < 5 then
            return "|cffff7a29Combustion active without 5/5 Scorch!|r", 1.0, 0.48, 0.14
        end
    end
    -- #193 Flamestrike ground DoT active
    if spec == "FIRE" and self.flamestrikeEnd > now and cfg.rotAoE then
        return string.format("|cffff9933Flamestrike DoT: %.1fs -> Blast Wave / AE|r", self.flamestrikeEnd - now), 1.0, 0.60, 0.20
    end

    -- #241 Frost Immune Boss
    if spec == "FROST" and BOSS_FROST_IMMUNE[tLow] then
        return "|cff44ddffBOSS FROST IMMUNE — Swap Fire/Arcane!|r", 0.30, 0.85, 1.0
    end
    -- #230 Ice Barrier expiring <10s in combat
    if spec == "FROST" and buffs and buffs["ice barrier"] and type(buffs["ice barrier"].expire) == "number" then
        local rem = buffs["ice barrier"].expire - now
        if rem > 0 and rem <= 10 and (now - self.lastIBAlert) >= 8 then
            self.lastIBAlert = now
            return string.format("|cff33ddffIce Barrier expiring in %.0fs (+Frost DMG)!|r", rem), 0.25, 0.85, 1.0
        end
    end
    -- #222 Frostbite proc flash
    if spec == "FROST" and targetDebuffs and targetDebuffs["frostbite"] then
        return "|cff33ffffFROSTBITE! SHATTER LANCE!|r", 0.20, 1.0, 1.0
    end
    -- #259 Nova safety near melee teammate
    if spec == "FROST" and IsInGroup and IsInGroup() and targetDebuffs and targetDebuffs["frost nova"] then
        return "|cffffcc44Target NOVA'd — Watch melee threat!|r", 1.0, 0.80, 0.25
    end
    -- #248 Cold Snap ready when Barrier & Block on CD
    if spec == "FROST" and NS.IsSpellKnownByName("Cold Snap") and NS.IsSpellReady("Cold Snap") then
        local ibR = NS.IsSpellReady("Ice Block")
        local brR = NS.IsSpellReady("Ice Barrier")
        local hp = NS.Readable(UnitHealth("player")) or 100
        local mx = NS.Readable(UnitHealthMax("player")) or 100
        if not ibR and not brR and mx > 0 and (hp / mx * 100) <= 45 then
            return "|cff44eeffCOLD SNAP READY (Resets IB + Barrier)!|r", 0.25, 0.92, 1.0
        end
    end

    return nil
end

function SM:PrintReport()
    NS.Print("|cffc084ff=== VRK Mage Spec Mastery Report ===|r")
    local costs = self:CalcArcaneBlastStackCosts()
    NS.Print(string.format("  AB Costs (est): x0=%d | x1=%d | x2=%d | x3=%d | x4=%d", costs[0], costs[1], costs[2], costs[3], costs[4]))
    NS.Print("  " .. self:CompareMBvsAB())
    NS.Print("  " .. self:GetMBProcStats())
    local baseC, shatC = self:GetEffectiveCritPct()
    NS.Print(string.format("  Spell Crit: %.1f%% (Frost Shatter est: %.1f%%)", baseC, shatC))
    local sets = self:GetEquippedMageSetCount()
    NS.Print(string.format("  Sets: Arcanist=%d Netherwind=%d Magister=%d Bloodvine=%d", sets.arcanist, sets.netherwind, sets.magister, sets.bloodvine))
    local custom = self:ScanForeverCustomSpells()
    if #custom > 0 then
        NS.Print("  Forever/Spec Spells: " .. table.concat(custom, ", "))
    end
    local csList = self:GetColdSnapResetList()
    if #csList > 0 then
        NS.Print("  Cold Snap would reset: " .. table.concat(csList, ", "))
    end
    NS.Print(string.format("  Modes: Arcane=%s | Fire=%s | Frost=%s", self.arcaneMode, self.fireMode, self.frostMode))
end

function SM:Init()
    -- Pure logic + alert provider initialized cleanly
end
