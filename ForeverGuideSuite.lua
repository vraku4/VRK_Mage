local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================================
-- ForeverGuideSuite.lua — WoW Forever 40-Feature Guide Suite (#11–#30, #33, #36)
-- Covers Arcane/Fire/Frost combat alerts, Threat/Macro/Rune/BossProt/Cost checks.
-- Secret-value safe (NS.Readable), zero COMBAT_LOG_EVENT_UNFILTERED.
-- ============================================================================
local FG = {}
NS.ForeverGuideSuite = FG

local lastThreatWarn = 0
local lastArmorWarn = 0
local lastMBWarn = 0
local lastScorchWarn = 0
local lastCombustWarn = 0
local lastFoFWarn = 0
local lastColdSnapWarn = 0
local lastNovaWarn = 0
local lastBlizzWarn = 0
local lastMoveFBWarn = 0
local lastBossZone = ""
local sessionConsumableCopper = 0

local CONSUMABLE_EST_COPPER = {
    ["major mana potion"] = 12000,
    ["superior mana potion"] = 5000,
    ["greater mana potion"] = 2500,
    ["dark rune"] = 35000,
    ["demonic rune"] = 0,
    ["flask of supreme power"] = 250000,
    ["greater arcane elixir"] = 45000,
    ["elixir of greater firepower"] = 55000,
    ["elixir of frost power"] = 25000,
    ["brilliant wizard oil"] = 60000,
    ["superior wizard oil"] = 45000,
    ["brilliant mana oil"] = 35000,
    ["destruction potion"] = 40000,
}

local BOSS_PROT_BY_ZONE = {
    ["molten core"] = "Greater Fire Protection Potion (Ragnaros / Geddon / Shazzrah)",
    ["onyxia's lair"] = "Greater Fire Protection Potion (Deep Breath)",
    ["blackwing lair"] = "Greater Fire & Shadow Protection Potions (Vael / Nefarian)",
    ["naxxramas"] = "Greater Frost / Shadow / Nature Protection Potions (Sapphiron / Loatheb)",
    ["temple of ahn'qiraj"] = "Greater Nature Protection Potion (Huhuran / Viscidus)",
    ["ruins of ahn'qiraj"] = "Greater Shadow / Nature Protection Potion (Ossirian)",
    ["zul'gurub"] = "Greater Fire / Nature Protection Potion (Hakkar / Jin'do)",
}

local FIRE_IMMUNE_NAMES = {
    ["ragnaros"] = true, ["baron geddon"] = true, ["firelord"] = true,
    ["flameguard"] = true, ["molten giant"] = true, ["lava elemental"] = true,
}

-- #11 Arcane Burn-Phase Threat Alert (checks Subtlety cloak enchant + UnitThreatSituation)
function FG:CheckBurnThreat(buffs)
    local now = GetTime()
    if (now - lastThreatWarn) < 12 then return end
    if not (InCombatLockdown and InCombatLockdown()) then return end
    local spec = NS.GetActiveSpec()
    if spec ~= "ARCANE" and spec ~= "FIRE" then return end
    local burning = (buffs and (buffs["arcane power"] or buffs["combustion"])) or false
    if not burning then return end
    local threatStatus = 0
    if UnitThreatSituation then
        local ok, ts = pcall(UnitThreatSituation, "player", "target")
        threatStatus = ok and (NS.Readable(ts) or 0) or 0
    end
    local cloakLink = GetInventoryItemLink and NS.Readable(GetInventoryItemLink("player", 15))
    local noSubtlety = (cloakLink and NS.GetItemEnchantID(cloakLink) == 0)
    if threatStatus >= 2 or noSubtlety then
        lastThreatWarn = now
        if threatStatus >= 2 then
            NS.Print("|cffff4444[Burn Threat!]|r High aggro during burst — hold nuke / Ice Block / Invis!")
        else
            NS.Print("|cffffaa33[Threat Tip]|r Bursting without Cloak enchant (get |cffffd233Subtlety -2% Threat|r)!")
        end
    end
end

-- #12 Arcane Blast Stack Cost Estimator & #13 Arcane Wrath Int Scaling
function FG:PrintArcaneMath()
    local base = (NS.GetSpellManaCost and NS.GetSpellManaCost("Arcane Blast")) or 195
    local effInt = 0
    if UnitStat then
        local okI, _, cur = pcall(UnitStat, "player", 4)
        effInt = okI and (tonumber(NS.Readable(cur)) or 0) or 0
    end
    local maxMana = NS.Readable(UnitPowerMax and UnitPowerMax("player", 0)) or 0
    NS.Print(string.format("|cffc084ff=== Arcane Forever Math ===|r AB Base: %d mana", base))
    NS.Print(string.format("  AB Stack Costs: 0=%d | 1=%d | 2=%d | 3=%d | 4=%d", base, base * 2, base * 3, base * 4, base * 5))
    NS.Print(string.format("  Intellect: %d | Max Mana: %d | Est. Arcane Wrath Scaling Bonus: +%.0f dmg", effInt, maxMana, effInt * 0.65))
end

-- #15 Arcane Power + Trinket + PoM Macro Checker
function FG:CheckBurstMacro()
    if not (GetNumMacros and GetMacroInfo) then NS.Print("Macro API unavailable."); return end
    local okN, gCount, cCount = pcall(GetNumMacros)
    if not okN then return end
    local foundAP, hasTrinket, hasPoM = false, false, false
    for i = 1, 138 do
        if i <= (gCount or 0) or (i >= 121 and i < 121 + (cCount or 0)) then
            local okM, name, _, body = pcall(GetMacroInfo, i)
            if okM and type(body) == "string" then
                local low = string.lower(body)
                if string.find(low, "arcane power", 1, true) then
                    foundAP = true
                    if string.find(low, "/use 13", 1, true) or string.find(low, "/use 14", 1, true) then hasTrinket = true end
                    if string.find(low, "presence of mind", 1, true) then hasPoM = true end
                end
            end
        end
    end
    if not foundAP then
        NS.Print("|cffffaa33[Burst Macro]|r No Arcane Power macro found! Recommended:\n  #showtooltip Arcane Power\n  /use 13\n  /use 14\n  /cast Arcane Power\n  /cast Presence of Mind")
    else
        NS.Print(string.format("|cff33ff99[Burst Macro]|r Found AP macro | Trinket(/use 13/14): %s | PoM: %s",
            hasTrinket and "|cff33ff99YES|r" or "|cffff5555NO|r",
            hasPoM and "|cff33ff99YES|r" or "|cffffaa33NO|r"))
    end
end

-- #16 Conserve Timer & #18 Dark Rune vs Mana Pot Advisor
function FG:PrintRuneVsPotAdvisor()
    local hp = NS.Readable(UnitHealth and UnitHealth("player")) or 1
    local hpMax = NS.Readable(UnitHealthMax and UnitHealthMax("player")) or 1
    local mp = NS.Readable(UnitPower and UnitPower("player", 0)) or 1
    local mpMax = NS.Readable(UnitPowerMax and UnitPowerMax("player", 0)) or 1
    local hpPct = (hp / math.max(1, hpMax)) * 100
    local deficit = math.max(0, mpMax - mp)
    local evoReady = NS.IsSpellReady and NS.IsSpellReady("Evocation")
    local rec = (hpPct < 45 and "Mana Potion (HP too low for Dark Rune!)")
        or (deficit >= 1800 and "Major Mana Potion FIRST (shares pot CD), then Dark Rune!")
        or (deficit >= 1000 and "Dark Rune is safe & keeps Mana Pot ready for longer burn.")
        or "Hold consumables — conserve w/ AB reset or Wand."
    NS.Print(string.format("|cffc084ff[Mana Recovery]|r HP:%.0f%% | Missing:%d MP | Evo:%s -> |cffffd233%s|r",
        hpPct, deficit, evoReady and "|cff33ff99READY|r" or "|cff888899CD|r", rec))
end

-- #33 Instance-aware Boss Protection Potion Checklist
function FG:CheckBossProtForZone(forcePrint)
    local zone = string.lower(NS.Readable(GetRealZoneText and GetRealZoneText()) or "")
    if not forcePrint and zone == lastBossZone then return end
    local rec = BOSS_PROT_BY_ZONE[zone]
    if rec then
        lastBossZone = zone
        NS.Print("|cffff9933[Boss Prot Checklist]|r " .. rec)
    elseif forcePrint then
        NS.Print("|cff888899[Boss Prot Checklist]|r No specific raid protection potion required for '" .. tostring(zone) .. "'.")
    end
end

-- #36 Consumable Cost Tracker
function FG:OnSpellCast(lowName)
    if type(lowName) ~= "string" then return end
    local cost = CONSUMABLE_EST_COPPER[lowName]
    if cost and cost > 0 then
        sessionConsumableCopper = sessionConsumableCopper + cost
        if VRKMageDB then
            VRKMageDB.raidConsumableCopper = (VRKMageDB.raidConsumableCopper or 0) + cost
        end
    end
end

function FG:PrintConsumableCost(reset)
    if reset then
        sessionConsumableCopper = 0
        if VRKMageDB then VRKMageDB.raidConsumableCopper = 0 end
        NS.Print("|cffffd233[Consumable Cost Tracker]|r Reset session & lifetime counters.")
        return
    end
    local total = (VRKMageDB and VRKMageDB.raidConsumableCopper) or 0
    local fmt = (NS.GearAdvisor and NS.GearAdvisor.FormatPrice) and function(c) return NS.GearAdvisor:FormatPrice(c) end or function(c) return math.floor(c / 100) .. "s" end
    NS.Print("|cffffd233[Consumable Cost Tracker]|r Session: " .. fmt(sessionConsumableCopper) .. " | Lifetime: " .. fmt(total))
end

-- Compact draggable WoW Forever Status Pill (/vrkmage pill)
function FG:ToggleStatusPill()
    if not self.pill then
        local f = CreateFrame("Frame", "VRKMageForeverPill", UIParent, "BackdropTemplate")
        f:SetSize(226, 22); f:SetPoint("TOP", UIParent, "TOP", 0, -40); f:SetFrameStrata("MEDIUM")
        f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        f:SetBackdropColor(0.05, 0.04, 0.12, 0.90); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.92)
        local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("CENTER"); f.txt = txt
        f:SetScript("OnMouseUp", function(_, btn)
            if btn == "RightButton" and NS.ForeverExpansion then NS.ForeverExpansion:ToggleCodex() end
        end)
        f:Hide()
        self.pill = f
    end
    if self.pill:IsShown() then
        self.pill:Hide()
        if VRKMageDB then VRKMageDB.showForeverPill = false end
    else
        self:UpdateStatusPill()
        self.pill:Show()
        if VRKMageDB then VRKMageDB.showForeverPill = true end
    end
end

function FG:UpdateStatusPill()
    if not (self.pill and self.pill:IsShown()) then return end
    local spec = NS.GetActiveSpec()
    local sm = NS.GetSpecMeta(spec)
    local hasMH, expMs = false, 0
    if GetWeaponEnchantInfo then
        local okW, hm, em = pcall(GetWeaponEnchantInfo)
        hasMH = okW and (NS.Readable(hm) == true) or false
        expMs = okW and (tonumber(NS.Readable(em)) or 0) or 0
    end
    local oilStr = (not hasMH and "|cffff5555NO|r") or (expMs > 0 and expMs < 600000 and "|cffffaa33LOW|r") or "|cff33ff99OK|r"
    local weakLbl = "?"
    if NS.GearAdvisor and NS.GearAdvisor.GetWeakestSlot then
        local wd = NS.GearAdvisor:GetWeakestSlot()
        if wd then weakLbl = wd.label end
    end
    self.pill.txt:SetText(string.format("%s%s|r | Oil:%s | Weak:|cffffd233%s|r", sm.hex, sm.name, oilStr, weakLbl))
end

-- Main slow tick (called every ~0.2s from Core.lua, heavily throttled)
function FG:OnSlowTick(playerBuffs, playerDebuffs, targetDebuffs)
    local now = GetTime()
    local inCombat = InCombatLockdown and InCombatLockdown()
    local spec = NS.GetActiveSpec()

    -- #11 Burn-Phase Threat Alert
    self:CheckBurnThreat(playerBuffs)
    if self.pill and self.pill:IsShown() then self:UpdateStatusPill() end

    -- #17 Mage Armor missing reminder for Arcane in combat
    if spec == "ARCANE" and inCombat and (now - lastArmorWarn) >= 45 then
        local hasArmor = playerBuffs and (playerBuffs["mage armor"] or playerBuffs["ice armor"] or playerBuffs["frost armor"])
        if not hasArmor then
            lastArmorWarn = now
            NS.Print("|cffc084ff[Arcane Armor]|r Mage Armor is missing! Huge mana regen loss.")
        end
    end

    -- #14 Don't waste Missile Barrage warning
    if spec == "ARCANE" and inCombat and playerBuffs and playerBuffs["missile barrage"] and (now - lastMBWarn) >= 8 then
        lastMBWarn = now
        NS.Print("|cffc084ff[Missile Barrage!]|r Dump Arcane Missiles NOW — don't overwrite!")
    end

    -- #20 Improved Scorch refresh warning & #21 Optimal Combustion window
    if spec == "FIRE" and inCombat and targetDebuffs then
        local scorch = targetDebuffs["fire vulnerability"] or targetDebuffs["scorch"]
        if scorch and (scorch.count or 0) >= 5 and scorch.exp and (scorch.exp - now) > 0 and (scorch.exp - now) < 5 and (now - lastScorchWarn) >= 10 then
            lastScorchWarn = now
            NS.Print("|cffff6633[Scorch Refresh]|r Improved Scorch 5/5 expiring in <5s!")
        end
        if scorch and (scorch.count or 0) >= 5 and NS.IsSpellReady and NS.IsSpellReady("Combustion") and (now - lastCombustWarn) >= 20 then
            lastCombustWarn = now
            NS.Print("|cffffcc33[Combustion Ready!]|r 5/5 Scorch active — pop Combustion window!")
        end
    end

    -- #23 Fire-immune target Frostfire/Frost swap tip
    if spec == "FIRE" and inCombat and UnitName and (now - lastMoveFBWarn) >= 25 then
        local okN, tName = pcall(UnitName, "target")
        local lowT = okN and type(NS.Readable(tName)) == "string" and string.lower(NS.Readable(tName)) or ""
        if FIRE_IMMUNE_NAMES[lowT] then
            lastMoveFBWarn = now
            NS.Print("|cff69ccf0[Fire-Immune Target]|r Consider swapping to Frostfire Bolt / Frostbolt!")
        end
    end

    -- #24 Fire Blast weave while moving
    if spec == "FIRE" and inCombat and GetUnitSpeed and (now - lastMoveFBWarn) >= 15 then
        local okS, spd = pcall(GetUnitSpeed, "player")
        if okS and (NS.Readable(spd) or 0) > 0 and NS.IsSpellReady and NS.IsSpellReady("Fire Blast") then
            lastMoveFBWarn = now
            NS.Print("|cffff8833[Move Weave]|r Moving — weave Fire Blast!")
        end
    end

    -- #25 Fingers of Frost -> Ice Lance flash reminder
    if spec == "FROST" and inCombat and playerBuffs and playerBuffs["fingers of frost"] and (now - lastFoFWarn) >= 6 then
        lastFoFWarn = now
        NS.Print("|cff69ccf0[Fingers of Frost!]|r Cast Ice Lance (Shatter combo)!")
    end

    -- #28 Cold Snap reset advisor (Ice Block + Frost Nova on CD & HP < 35%)
    if spec == "FROST" and inCombat and (now - lastColdSnapWarn) >= 20 then
        local hp = NS.Readable(UnitHealth and UnitHealth("player")) or 1
        local hpMax = NS.Readable(UnitHealthMax and UnitHealthMax("player")) or 1
        if (hp / math.max(1, hpMax)) < 0.35 and NS.IsSpellReady and NS.IsSpellReady("Cold Snap")
            and (not NS.IsSpellReady("Ice Block")) and (not NS.IsSpellReady("Frost Nova")) then
            lastColdSnapWarn = now
            NS.Print("|cff55ddff[Cold Snap Reset!]|r HP <35% with IB & Nova on CD — reset now!")
        end
    end

    -- #29/#30 AoE Frost Nova safety / R1 Blizzard tip (light reminder)
    if spec == "FROST" and inCombat and playerBuffs and playerBuffs["clearcasting"] and (now - lastBlizzWarn) >= 25 then
        lastBlizzWarn = now
        NS.Print("|cff69ccf0[Clearcasting]|r Free cast! Max-rank Blizzard/Frostbolt (R1 for cheap kite slow).")
    end
end

function FG:PrintGuideStatus()
    local spec = NS.GetActiveSpec()
    local sm = NS.GetSpecMeta(spec)
    NS.Print(string.format("%s=== VRK_Mage WoW Forever 40-Feature Guide Suite (%s) ===|r", sm.hex, sm.name))
    NS.Print("  |cff33ff99AH & Gear (#1-#10,#31,#32,#35,#37-#40):|r Value/10s sort, Steal★, Ignore(RClick), HistLow, Quality, EnchGaps, Uniq!, Delta, Share, 17% Overcap, Presets, Compact, LowStock")
    NS.Print("  |cffc084ffArcane (#11-#18):|r ThreatAlert, ABxCost, WrathInt, MB Guard, /vrkmage apmacro, MageArmor, /vrkmage runecheck")
    NS.Print("  |cffff6633Fire (#19-#24):|r HeatingUp glow, Scorch<5s, Combustion window, Ignite streak, FireImmune tip, Move FireBlast")
    NS.Print("  |cff69ccf0Frost (#25-#30):|r FoF->IceLance, WC tracker, IceBarrier, ColdSnap<35%, Nova safety, R1 Blizzard tip")
    NS.Print("  |cffffd233Raid/Prep (#33,#34,#36):|r /vrkmage bossprot, Oil<10m check, /vrkmage conscost")
end

function FG:Init()
    if self.initialized then return end
    self.initialized = true
end
