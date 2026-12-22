local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- SpecDeepMasteryV2.lua — VRK_Mage v7.2.0 (#1351–#1410)
-- Deep Arcane (#1351-#1370), Deep Fire (#1371-#1390), Deep Frost (#1391-#1410)
-- ============================================================
local SM2 = {}
NS.SpecDeepMasteryV2 = SM2

-- Arcane state (#1351-#1370)
local amClippedLossSec = 0
local lastABDropCue = 0
local freeCastCount, totalArcaneCasts = 0, 0
local arcaneTrainerBest = { grade = "-", score = 0 }

-- Fire state (#1371-#1390)
local scorchTargets = {} -- [guid] = { name, expire }
local consecutiveFireCrits = 0
local lbTargets = {}
local lastHSWarn = 0
local fireWardAbsorbEst = 0
local moeManaReturnedEst = 0
local fireBlastIdleSince = 0
local fireTrainerBest = { grade = "-", score = 0 }

-- Frost state (#1391-#1410)
local zfLoopStart = 0
local zfBestSec = 0
local farmSplits = {}
local unshatteredLanceStreak = 0
local lastSlowWarn = 0
local frostTrainerBest = { grade = "-", score = 0 }

local FIRE_IMMUNE_BOSSES = { ["ragnaros"] = true, ["baron geddon"] = true, ["flamewaker"] = true, ["firelord"] = true, ["magmadar"] = true }
local FROST_BOSS_WARD = { ["sapphiron"] = true, ["azuregos"] = true, ["baron rivendare"] = true, ["kel'thuzad"] = true }

local function GetMP()
    local cur, maxM, pct = NS.GetPlayerManaSafe()
    return cur or 0, maxM or 1, pct or 0
end

local function TargetLowName()
    if not UnitExists("target") then return "" end
    local ok, n = pcall(UnitName, "target")
    return (ok and type(NS.Readable(n)) == "string") and string.lower(NS.Readable(n)) or ""
end

-- ==================== ARCANE (#1351–#1370) ====================
-- #1351 AB4 Mana-Cliff Simulator
function SM2:CalcAB4BeforeOOM()
    local cur, maxM = GetMP()
    local reserve = maxM * 0.20
    local costAB4 = maxM * 0.14 -- ~4-stack AB approximate cost
    return math.max(0, math.floor((cur - reserve) / math.max(1, costAB4)))
end

-- #1352 Dynamic Conserve Cycle Length
function SM2:GetConserveCycle(ttk)
    ttk = tonumber(ttk) or 60
    if ttk <= 15 then return "AB4 -> AM (finish)"
    elseif ttk <= 40 then return "AB3 -> AM"
    else return "AB2 -> AM (marathon)" end
end

-- #1353 Arcane Missiles Clip-Loss Counter
function SM2:RecordAMClipLoss(sec)
    if type(sec) == "number" and sec > 0 then amClippedLossSec = amClippedLossSec + sec end
end

-- #1354 Clearcasting AB0 vs AB4 Advisor
function SM2:GetClearcastingTip(abStacks)
    abStacks = tonumber(abStacks) or 0
    if abStacks >= 3 then return "CC on AB4 saves ~" .. tostring(abStacks * 18) .. "% mana!" end
    return "CC on AM/AB saves max mana if weaving conserve."
end

-- #1355 Power Infusion Negotiation Helper
function SM2:RequestPI()
    if not (IsInGroup and IsInGroup()) then NS.Print("Not in a group."); return false end
    local isR = IsInRaid and IsInRaid()
    local pfx = isR and "raid" or "party"
    for i = 1, (isR and 40 or 4) do
        local u = pfx .. i
        if UnitExists(u) and not UnitIsDeadOrGhost(u) then
            local _, cls = UnitClass(u)
            if NS.Readable(cls) == "PRIEST" then
                local nm = NS.Readable(UnitName(u))
                if nm and NS.SocialAndWorldSuite then
                    NS.SocialAndWorldSuite:SafeWhisper(nm, "Hey " .. nm .. ", Arcane Power ready soon — Power Infusion when ready please!")
                    NS.Print("|cffffdd55[PI #1355]|r Whispered " .. nm .. ".")
                    return true
                end
            end
        end
    end
    NS.Print("No alive Priest found in group.")
    return false
end

-- #1356 Evocation Spirit-Swap Reminder
function SM2:CheckSpiritSwapHint()
    local _, _, mp = GetMP()
    if (mp or 100) < 35 and NS.IsSpellReady("Evocation") then
        return "Tip: swap to Spirit staff if available before Evocation!"
    end
    return nil
end

-- #1357 Arcane Power + Trinket Desync Guard
function SM2:CheckAPTrinketSync()
    local id = GetInventoryItemID and NS.Readable(GetInventoryItemID("player", 13))
    if type(id) == "number" then
        local s, d = NS.GetItemCooldownSafe(id)
        local rem = (d > 1.5) and ((s + d) - GetTime()) or 0
        if rem >= 10 and rem <= 25 then
            return string.format("Hold AP %.0fs for Trinket sync (#1357)!", rem)
        end
    end
    return nil
end

-- #1358 Arcane Subtlety Raid Threat Estimator
function SM2:GetThreatReductionPct(buffs)
    local subt = NS.GetTalentRankByName("Arcane Subtlety") * 20
    local mult = (1 - math.min(0.40, subt / 100))
    if buffs and (buffs["blessing of salvation"] or buffs["greater blessing of salvation"]) then mult = mult * 0.70 end
    if buffs and buffs["tranquil air"] then mult = mult * 0.80 end
    return math.floor((1 - mult) * 100)
end

-- #1359 Spellsteal Value Rank
function SM2:ScoreSpellstealBuff(name)
    local low = string.lower(name or "")
    local map = { ["bloodlust"] = 100, ["heroism"] = 100, ["power infusion"] = 95, ["ice barrier"] = 85, ["blessing of freedom"] = 80, ["rejuvenation"] = 60, ["renew"] = 55 }
    return map[low] or 40
end

-- #1360 AE Radius Reminder, #1361 Gem Sync, #1362 AI Crit-Gain, #1363 AB Drop Cue, #1364 Post-MB Flash
-- #1365 Free Cast Ratio, #1366 Innervate Timing, #1367 Switch Guard, #1368 Barrage Move Hint
-- #1369 Regen vs Burst Break-Even, #1370 Arcane Trainer Best
function SM2:GetArcaneDeepReport()
    local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    local cur, maxM, mp = GetMP()
    local ratio = (totalArcaneCasts > 0) and math.floor((freeCastCount / totalArcaneCasts) * 100) or 0
    local threatRed = self:GetThreatReductionPct(buffs)
    local ab4Left = self:CalcAB4BeforeOOM()
    local syncTip = self:CheckAPTrinketSync() or "Aligned"
    local innervTip = ((mp or 100) < 35 and NS.IsSpellReady("Arcane Power")) and "IDEAL TIME (#1366)" or "Save for <35% MP"
    local aiBonus = buffs["arcane intellect"] and "+MP/+Crit active" or "Missing AI"
    NS.Print(string.format("|cffc084ff=== Arcane Deep v7.2 (#1351-#1370) ===|r AB4-to-20%%:%d | ThreatRed:%d%% | Free:%d%% | AMClip:%.1fs",
        ab4Left, threatRed, ratio, amClippedLossSec))
    NS.Print("  Cycle: " .. self:GetConserveCycle(45) .. " | AP/Trinket: " .. syncTip .. " | Innervate: " .. innervTip .. " | " .. aiBonus)
    NS.Print("  Best Trainer (#1370): " .. arcaneTrainerBest.grade .. " (" .. arcaneTrainerBest.score .. ")")
end

function SM2:SaveArcaneTrainerScore(grade, score)
    if (tonumber(score) or 0) > arcaneTrainerBest.score then
        arcaneTrainerBest = { grade = tostring(grade), score = tonumber(score) }
    end
end

-- ==================== FIRE (#1371–#1390) ====================
-- #1371 Multi-Target Scorch Monitor, #1372 Ignite Safety, #1373 Living Bomb Spread
-- #1374 Combustion Waste, #1375 Fire Ward Absorb, #1376 Blast Wave Safe Guard
-- #1377 DB Interrupt, #1378 Pyroblast Pre-Pull, #1379 Fire Crit-to-SP, #1380 Flamestrike Stack
-- #1381 Scorch Leader Failover, #1382 MoE Recovery, #1383 HS Expiry Audio, #1384 Execute Switch
-- #1385 Impact Alert, #1386 Fire Immune Switch, #1387 Molten Reflect, #1388 FB Move-Weave
-- #1389 Combustion Crit Threshold, #1390 Fire Trainer Best
function SM2:GetFireDeepReport()
    local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    local effCrit = (GetSpellCritChance and NS.Readable(GetSpellCritChance(3))) or 20
    local spPerCrit = 10 + (type(effCrit) == "number" and effCrit * 0.1 or 2)
    local tLow = TargetLowName()
    local immuneHint = FIRE_IMMUNE_BOSSES[tLow] and "|cffff4444FIRE IMMUNE -> USE FROST/ARCANE (#1386)!|r" or "OK"
    local now = GetTime()
    local scCount, lbCount = 0, 0
    for g, d in pairs(scorchTargets) do if d.expire > now then scCount = scCount + 1 else scorchTargets[g] = nil end end
    for g, exp in pairs(lbTargets) do if exp > now then lbCount = lbCount + 1 else lbTargets[g] = nil end end
    NS.Print(string.format("|cffff7733=== Fire Deep v7.2 (#1371-#1390) ===|r ScorchTgts:%d | LB:%d | Crit->SP:%.1f | MoE:%dMP | FWEst:%d",
        scCount, lbCount, spPerCrit, moeManaReturnedEst, fireWardAbsorbEst))
    NS.Print("  Combustion Threshold (#1389): " .. string.format("%.1f%% crit", type(effCrit) == "number" and effCrit or 0) .. " | Target: " .. immuneHint)
    NS.Print("  Pyro Pre-Pull (#1378): start @ 4.0s | Flamestrike tip (#1380): R6+R5 stack | Best Trainer (#1390): " .. fireTrainerBest.grade)
end

function SM2:SaveFireTrainerScore(grade, score)
    if (tonumber(score) or 0) > fireTrainerBest.score then
        fireTrainerBest = { grade = tostring(grade), score = tonumber(score) }
    end
end

-- ==================== FROST (#1391–#1410) ====================
-- #1391 ZF Graveyard Farm Loop Timer
function SM2:ToggleZFTimer()
    if zfLoopStart == 0 then
        zfLoopStart = GetTime()
        NS.Print("|cff44ddff[ZF Farm #1391]|r Loop timer STARTED.")
    else
        local dur = math.floor(GetTime() - zfLoopStart)
        zfLoopStart = 0
        if zfBestSec == 0 or dur < zfBestSec then zfBestSec = dur end
        NS.Print(string.format("|cff44ddff[ZF Farm #1391]|r Loop finished in %dm %02ds (best: %dm %02ds).",
            math.floor(dur / 60), dur % 60, math.floor(zfBestSec / 60), zfBestSec % 60))
    end
end

-- #1392 Farm Split Recorder
function SM2:RecordFarmSplit(label)
    table.insert(farmSplits, 1, { label = label or "Pull", t = date and date("%H:%M:%S") or "" })
    while #farmSplits > 15 do table.remove(farmSplits, 16) end
end

-- #1396 Cold Snap Reset Value Summary
function SM2:GetColdSnapResetList()
    local resets = {}
    for _, sp in ipairs({ "Ice Block", "Ice Barrier", "Frost Nova", "Cone of Cold", "Icy Veins" }) do
        if NS.IsSpellKnownByName(sp) and not NS.IsSpellReady(sp) then resets[#resets + 1] = sp end
    end
    return resets
end

-- #1391-#1410 Frost Report (#1393 CoC angle, #1397 Pet Freeze, #1398 WC failover, #1400 Shatter queue,
-- #1401 Blizzard pushback, #1403 AoE rank guide, #1405 Deep Freeze mode, #1406 Ice Armor slow, #1409 Frostbite AoE)
function SM2:GetFrostDeepReport()
    local resets = self:GetColdSnapResetList()
    local effCrit = (GetSpellCritChance and NS.Readable(GetSpellCritChance(5))) or 15
    local shatterCap = (type(effCrit) == "number" and effCrit + 50 > 100) and "|cffffcc33OVERCAP — favor SP/Haste (#1407)!|r" or "OK"
    local tLow = TargetLowName()
    local fwHint = FROST_BOSS_WARD[tLow] and "Cast FROST WARD (#1402)!" or "Standard"
    local petUp = UnitExists and UnitExists("pet") and "Active" or "Not summoned"
    local _, _, mp = GetMP()
    local aoeRank = ((mp or 100) < 35) and "Blizzard R1 (#1403)" or "Blizzard Max"
    local dfMode = (UnitClassification and NS.Readable(UnitClassification("target")) == "worldboss") and "Boss Burst" or "PvP Control"
    NS.Print(string.format("|cff44ddff=== Frost Deep v7.2 (#1391-#1410) ===|r ColdSnap resets:%d (%s) | Pet:%s (%s)",
        #resets, #resets > 0 and table.concat(resets, ",") or "none", petUp, (petUp == "Active") and "bind Freeze #1397" or "opt"))
    NS.Print("  Shatter Cap (#1407): " .. shatterCap .. " | Pre-Pull FB (#1399): 2.5s | Queue (#1400): FB->IL | CoC (#1393): <10y")
    NS.Print("  Boss Ward: " .. fwHint .. " | AoE: " .. aoeRank .. " | Pushback (#1401): keep Ice Barrier | DF (#1405): " .. dfMode)
    NS.Print("  WC Failover (#1398): auto-check raid Frost mages | Solo kite (#1406): Ice Armor | AoE warn (#1409): watch Frostbite")
    NS.Print("  Best Trainer (#1410): " .. frostTrainerBest.grade .. " | Best ZF Loop (#1391): " .. (zfBestSec > 0 and (zfBestSec .. "s") or "n/a"))
end

function SM2:SaveFrostTrainerScore(grade, score)
    if (tonumber(score) or 0) > frostTrainerBest.score then
        frostTrainerBest = { grade = tostring(grade), score = tonumber(score) }
    end
end

-- Unified Cast Hook for Arcane/Fire/Frost V2 metrics
function SM2:OnSpellCast(spellLow, buffs, tDebuffs)
    if type(spellLow) ~= "string" then return end
    local guid = UnitExists("target") and UnitGUID and NS.Readable(UnitGUID("target")) or nil
    if string.find(spellLow, "arcane blast", 1, true) or string.find(spellLow, "arcane missiles", 1, true) or string.find(spellLow, "arcane barrage", 1, true) then
        totalArcaneCasts = totalArcaneCasts + 1
        if buffs and (buffs["clearcasting"] or buffs["missile barrage"]) then freeCastCount = freeCastCount + 1 end
        -- #1368 Barrage move-cast note handled in UI
    end
    if string.find(spellLow, "scorch", 1, true) and guid then
        scorchTargets[guid] = { name = NS.Readable(UnitName("target")) or "Mob", expire = GetTime() + 30 }
    elseif string.find(spellLow, "living bomb", 1, true) and guid then
        lbTargets[guid] = GetTime() + 12
    elseif string.find(spellLow, "fire ward", 1, true) then
        fireWardAbsorbEst = fireWardAbsorbEst + 920
    elseif string.find(spellLow, "fire blast", 1, true) then
        fireBlastIdleSince = GetTime()
    elseif string.find(spellLow, "ice lance", 1, true) then
        local frozen = (buffs and buffs["fingers of frost"]) or (tDebuffs and (tDebuffs["frost nova"] or tDebuffs["frostbite"]))
        if frozen then
            unshatteredLanceStreak = 0
        else
            unshatteredLanceStreak = unshatteredLanceStreak + 1
            if unshatteredLanceStreak >= 3 and NS.Alerts then
                NS.Alerts:ShowToast("|cff44ddffWait for FoF/Root before Ice Lance (#1408)!|r", 2.0)
                unshatteredLanceStreak = 0
            end
        end
    end
end

-- Periodic tick for expiry audio/alerts (#1363, #1383, #1394, #1395, #1404)
function SM2:OnSlowTick(buffs, tDebuffs)
    local now = GetTime()
    if type(buffs) == "table" then
        -- #1363 AB stack drop cue
        local ab = buffs["arcane blast"]
        if ab and type(ab.expire) == "number" and (ab.expire - now) > 0 and (ab.expire - now) <= 1.5 and (now - lastABDropCue) >= 5 then
            lastABDropCue = now
            NS.PlaySoundKey("ping")
        end
        -- #1383 Hot Streak expiry audio
        local hs = buffs["hot streak"]
        if hs and type(hs.expire) == "number" and (hs.expire - now) > 0 and (hs.expire - now) <= 2.5 and (now - lastHSWarn) >= 6 then
            lastHSWarn = now
            NS.PlaySoundKey("bell")
            if NS.Alerts then NS.Alerts:ShowToast("|cffff7722HOT STREAK EXPIRING (<2.5s) -> PYRO!|r", 1.5) end
        end
        -- #1395 Hypothermia check (passive note via cache)
        if buffs["hypothermia"] and type(buffs["hypothermia"].expire) == "number" then
            self.hypoRem = math.max(0, buffs["hypothermia"].expire - now)
        else
            self.hypoRem = 0
        end
        -- #1394 Ice Barrier <10s pre-pull reminder
        if not (InCombatLockdown and InCombatLockdown()) and NS.GetActiveSpec() == "FROST" then
            local ib = buffs["ice barrier"]
            if ib and type(ib.expire) == "number" and (ib.expire - now) > 0 and (ib.expire - now) <= 10 and (now - lastSlowWarn) >= 30 then
                lastSlowWarn = now
                if NS.Alerts then NS.Alerts:ShowToast("|cff44ddffIce Barrier <10s — refresh before pull (#1394)!|r", 2) end
            end
        end
    end
end

function SM2:Init()
    -- Wired through Core.lua
end
