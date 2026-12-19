local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- EconomyAndTravel.lua — Domains 9, 10, 11 (#456–#555)
-- Gear Theorycraft (Bank Sweep, Resist Builder, Vault, Saved-Set Vendor Guard,
-- Stat Equivalence, Progression History), Leveling/Grind/XP/hr, Cloth Farm,
-- Keys & Attunements, Rank-Down Bar Scanner, Portal Shop Tips & Alt Mail Advisor
-- ============================================================
local ET = {}
NS.EconomyAndTravel = ET

local grind = { startTime = 0, startXP = 0, startGold = 0, kills = 0 }
local CLOTH_IDS = {
    { name = "Linen",     id = 2589 },
    { name = "Wool",      id = 2592 },
    { name = "Silk",      id = 4306 },
    { name = "Mageweave", id = 4338 },
    { name = "Runecloth", id = 14047 },
    { name = "Felcloth",  id = 14256 },
}

-- #523 Dungeon Keys database
local DUNGEON_KEYS = {
    { name = "Scarlet Key",             id = 7146 },
    { name = "Shadowforge Key (BRD)",   id = 11000 },
    { name = "Skeleton Key (Scholo)",   id = 13704 },
    { name = "Key to the City (Strat)", id = 12382 },
    { name = "Crescent Key (DM)",       id = 18249 },
    { name = "Seal of Ascension (UBRS)",id = 12344 },
}

-- #492 Level-Up Milestone cards
local LEVEL_MILESTONES = {
    [10] = "Talents unlocked! Pick your core Mage tree.",
    [14] = "Arcane Explosion unlocked!",
    [20] = "Blink + Blizzard + Teleport unlocked! Massive QoL jump!",
    [22] = "Evocation unlocked! Zero downtime!",
    [24] = "Counterspell unlocked!",
    [28] = "Mana Agate unlocked!",
    [30] = "Ice Block + Ice Armor unlocked!",
    [34] = "Mage Armor unlocked!",
    [38] = "Mana Jade unlocked!",
    [40] = "MOUNT + Portals unlocked! Huge milestone!",
    [48] = "Mana Citrine unlocked!",
    [56] = "Arcane Brilliance unlocked!",
    [58] = "Mana Ruby unlocked!",
    [60] = "MAX LEVEL! Check /vrkmage gear, bis, attune, keys & shoplist!",
}

-- #498 Solo AoE Farming Spots guide
local AOE_SPOTS = {
    "Lv22-26: Duskwood (Ravens/Ghouls) or Wetlands (Gnolls)",
    "Lv26-32: Hillsbrad Foothills (Farmers) or Duskwood (Worgen)",
    "Lv32-38: Arathi Highlands (Farmers) or Stranglethorn",
    "Lv38-44: Swamp of Sorrows (Murlocs) or Dustwallow Marsh",
    "Lv44-54: Zul'Farrak (Zombies solo farm! Massive XP/hr!)",
    "Lv54-60: WPL (Sorrow Hill/Andorhal) or Hearthglen / DM East Lashers",
}

-- #466 Stat Weight Presets
local WEIGHT_PRESETS = {
    leveling = { spellPower = 1.0, intellect = 0.90, spirit = 0.40, mp5 = 0.70, stamina = 0.30, spellHitPct = 10.0, spellCritPct = 8.0 },
    dungeon  = { spellPower = 1.0, intellect = 0.85, spirit = 0.25, mp5 = 0.55, stamina = 0.15, spellHitPct = 12.0, spellCritPct = 10.0 },
    raidburn = { spellPower = 1.0, intellect = 0.65, spirit = 0.10, mp5 = 0.35, stamina = 0.08, spellHitPct = 16.0, spellCritPct = 12.5 },
    raidcons = { spellPower = 1.0, intellect = 0.95, spirit = 0.20, mp5 = 0.75, stamina = 0.08, spellHitPct = 16.0, spellCritPct = 10.0 },
    pvp      = { spellPower = 1.0, intellect = 0.80, spirit = 0.15, mp5 = 0.40, stamina = 0.85, spellHitPct = 6.0,  spellCritPct = 11.0 },
    aoefarm  = { spellPower = 0.8, intellect = 1.15, spirit = 0.45, mp5 = 0.80, stamina = 0.75, spellHitPct = 5.0,  spellCritPct = 6.0 },
}

local tradeGoldBefore = 0
local lastTradePartner = nil
local lastMoveTime = 0
local lastMountWarn = 0
local restingCapWarned = false

function ET:Init()
    grind.startTime = GetTime()
    grind.startXP = NS.Readable(UnitXP and UnitXP("player")) or 0
    grind.startGold = NS.Readable(GetMoney and GetMoney()) or 0

    -- #494 Optional XP/hr & Level ETA Mini-Widget
    if not self.xpBar then
        local f = CreateFrame("Frame", "VRKMageXPWidget", UIParent, "BackdropTemplate")
        f:SetSize(160, 20)
        f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 14, 14)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        f:SetBackdropColor(0.05, 0.04, 0.10, 0.80)
        f:SetBackdropBorderColor(0.45, 0.68, 1.0, 0.75)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t:SetPoint("CENTER"); f.text = t
        f:Hide()
        self.xpBar = f
    end

    -- #544 Alt-Gear Sender Tooltip hint for Vraku Pala!
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip ~= GameTooltip then return end
            local ok, _, link = pcall(tooltip.GetItem, tooltip)
            link = ok and NS.Readable(link) or (data and NS.Readable(data.hyperlink))
            if not link then return end
            local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            if not fn then return end
            local okI, _, _, q, _, _, _, _, _, equipLoc, _, _, classID, subClassID, bindType = pcall(fn, link)
            if not okI then return end
            q, bindType, classID, subClassID = NS.Readable(q) or 0, NS.Readable(bindType) or 0, NS.Readable(classID) or 0, NS.Readable(subClassID) or 0
            equipLoc = NS.Readable(equipLoc) or ""
            if bindType == 2 and q >= 2 then
                local is2H = (equipLoc == "INVTYPE_2HWEAPON")
                local isPlateOrMail = (classID == 4 and (subClassID == 3 or subClassID == 4))
                if is2H or isPlateOrMail then
                    tooltip:AddLine("|cfff48cbaVRK Alt Hint:|r BoE usable by |cfff48cbaVraku Pala|r (send via Mail!)")
                end
            end
        end)
    end
end

-- #456 Stat Equivalence Converter
function ET:PrintStatEquivalence()
    local spec = NS.GetActiveSpec()
    NS.Print(string.format("|cff69ccf0=== %s Stat Equivalence (vs 1.0 SP) ===|r", NS.GetSpecMeta(spec).name))
    if spec == "FIRE" then
        NS.Print("  1% Hit = 16.0 SP | 1% Crit = 14.0 SP | 1 Int = 0.65 SP | 1 MP5 = 0.35 SP")
    elseif spec == "FROST" then
        NS.Print("  1% Hit = 15.0 SP | 1% Crit = 8.5 SP  | 1 Int = 0.72 SP | 1 MP5 = 0.40 SP")
    else
        NS.Print("  1% Hit = 16.0 SP | 1% Crit = 10.5 SP | 1 Int = 0.95 SP | 1 MP5 = 0.55 SP")
    end
end

-- #466 Apply custom stat weight preset
function ET:ApplyWeightPreset(name)
    local p = WEIGHT_PRESETS[string.lower(name or "")]
    if not p or not VRKMageDB then
        NS.Print("Usage: /vrkmage weights leveling|dungeon|raidburn|raidcons|pvp|aoefarm|reset")
        return
    end
    local spec = NS.GetActiveSpec()
    VRKMageDB.customWeights = VRKMageDB.customWeights or {}
    if string.lower(name) == "reset" then
        VRKMageDB.customWeights[spec] = nil
        NS.Print("Reset custom stat weights for " .. spec .. ".")
    else
        VRKMageDB.customWeights[spec] = NS.DeepCopy(p)
        NS.Print("Applied |cff33ff99" .. name .. "|r stat weights to " .. spec .. ".")
    end
    if NS.GearAdvisor then NS.GearAdvisor:ClearCache(); NS.GearAdvisor:UpdateBagArrows() end
end

-- #463 Bank Upgrade Sweep (/vrkmage bankgear) & #481 Future Upgrade Vault (/vrkmage vault)
function ET:ScanBagVault(includeBank)
    if not NS.GearAdvisor then return end
    local bags = { 0, 1, 2, 3, 4, 5 }
    if includeBank then bags[#bags + 1] = -1; for b = 6, 12 do bags[#bags + 1] = b end end
    local pLvl = NS.Readable(UnitLevel("player")) or 60
    local found = {}
    for _, bag in ipairs(bags) do
        local n = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(n) == "number" and n > 0 then
            for slot = 1, n do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
                if link then
                    local cmp = NS.GearAdvisor:Compare(link)
                    if cmp and cmp.verdict == "UPGRADE" then
                        found[#found + 1] = { link = link, pct = cmp.pct, req = cmp.cand.info.reqLevel, future = cmp.reqLevelTooHigh }
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.req < b.req end)
    NS.Print(includeBank and "|cff33ff99=== Bank & Bag Upgrade Sweep ===|r" or "|cffffcc33=== Future Upgrade Vault ===|r")
    local cnt = 0
    for i = 1, #found do
        local e = found[i]
        if includeBank or e.future then
            cnt = cnt + 1
            NS.Print(string.format("  %s (+%.0f%%) %s", e.link, e.pct, e.future and ("|cffffaa33[Req Lv" .. e.req .. "]|r") or "|cff33ff99[READY NOW]|r"))
        end
    end
    if cnt == 0 then NS.Print("  None found.") end
end

-- #489 Raid Resistance Set Builder (/vrkmage buildres FR|FrR|NR|SR)
function ET:EquipBestResist(resKey)
    if InCombatLockdown and InCombatLockdown() then NS.Print("Cannot swap gear in combat!"); return end
    resKey = string.upper(resKey or "FR")
    if resKey == "FRR" then resKey = "FrR" end
    if not NS.GearAdvisor then return end
    local bestBySlot = {}
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    for bag = 0, maxBag do
        local n = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(n) == "number" and n > 0 then
            for slot = 1, n do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
                if link then
                    local sc = NS.GearAdvisor:ScoreItem(link)
                    if sc and sc.usable and sc.stats.resist and (sc.stats.resist[resKey] or 0) > 0 then
                        local tSlot = sc.slotDef[1]
                        if not bestBySlot[tSlot] or sc.stats.resist[resKey] > bestBySlot[tSlot].val then
                            bestBySlot[tSlot] = { bag = bag, slot = slot, val = sc.stats.resist[resKey], link = link }
                        end
                    end
                end
            end
        end
    end
    local swapped = 0
    for tSlot, entry in pairs(bestBySlot) do
        if C_Container.PickupContainerItem and EquipCursorItem then
            C_Container.PickupContainerItem(entry.bag, entry.slot)
            EquipCursorItem(tSlot)
            swapped = swapped + 1
        end
    end
    NS.Print(string.format("Equipped %d best %s resistance piece(s) from bags!", swapped, resKey))
end

-- #513 Action-Bar Outdated Spell Rank Scanner (/vrkmage checkranks)
function ET:CheckActionBarRanks()
    if not GetActionInfo then return end
    local flagged = 0
    for slot = 1, 120 do
        local ok, aType, id = pcall(GetActionInfo, slot)
        if ok and NS.Readable(aType) == "spell" and NS.Readable(id) then
            local name, _, _ = NS.GetSpellInfoSafe(id)
            if name then
                local slotRank = 0
                if GetSpellSubtext then
                    local okS, sub = pcall(GetSpellSubtext, id)
                    slotRank = (okS and tonumber(string.match(NS.Readable(sub) or "", "(%d+)"))) or 0
                end
                local maxRank = NS.GetSpellRankSafe(name)
                if slotRank > 0 and maxRank > 0 and slotRank < maxRank then
                    flagged = flagged + 1
                    NS.Print(string.format("  |cffffaa33Outdated bar spell:|r %s (Rank %d -> Max Rank %d, slot %d)", name, slotRank, maxRank, slot))
                end
            end
        end
    end
    if flagged == 0 then
        NS.Print("|cff33ff99All spells on your action bars are max rank!|r")
    end
end

-- #523 Keys & #524 Attunements
function ET:PrintKeys()
    NS.Print("|cffffcc33=== Mage Dungeon Keys ===|r")
    for i = 1, #DUNGEON_KEYS do
        local k = DUNGEON_KEYS[i]
        local has = NS.GetItemCountSafe(k.id, true) > 0
        NS.Print(string.format("  %-26s: %s", k.name, has and "|cff33ff99OWNED|r" or "|cffff5555MISSING|r"))
    end
end

function ET:PrintAttunements()
    NS.Print("|cffffcc33=== Classic / Forever Raid Attunements ===|r")
    local hasOny = NS.GetItemCountSafe(16309, true) > 0
    NS.Print("  Onyxia (Drakefire Amulet): " .. (hasOny and "|cff33ff99COMPLETE|r" or "|cffffaa33INCOMPLETE|r"))
    NS.Print("  Molten Core: BRD Window -> Core Fragment quest")
    NS.Print("  Blackwing Lair: Blackhand's Command (UBRS Quartermaster)")
    NS.Print("  Naxxramas: Argent Dawn Honored/Revered/Exalted turn-in")
end

-- #496 & #497 Grind Session & Cloth Farm Tracker
function ET:PrintGrindStats()
    local dur = math.max(1, GetTime() - grind.startTime)
    local hrs = dur / 3600
    local curG = NS.Readable(GetMoney and GetMoney()) or grind.startGold
    local gHr = ((curG - grind.startGold) / hrs) / 10000
    local curXP = NS.Readable(UnitXP and UnitXP("player")) or grind.startXP
    local xpHr = math.max(0, (curXP - grind.startXP) / hrs)
    local cloth = {}
    for i = 1, #CLOTH_IDS do
        local c = NS.GetItemCountSafe(CLOTH_IDS[i].id)
        if c > 0 then cloth[#cloth + 1] = CLOTH_IDS[i].name .. ":" .. c end
    end
    NS.Print(string.format("|cff33ff99Grind Session (%.0fm):|r %.1fg/hr | %.0f XP/hr | Kills: %d", dur / 60, gHr, xpHr, grind.kills))
    if #cloth > 0 then NS.Print("  Cloth in bags: " .. table.concat(cloth, ", ")) end
end

function ET:PrintAoESpots()
    NS.Print("|cff59e0ff=== Solo Mage AoE Grinding Spots ===|r")
    for i = 1, #AOE_SPOTS do NS.Print("  " .. AOE_SPOTS[i]) end
end

function ET:OnKill()
    grind.kills = grind.kills + 1
end

-- #478 Wand Progression Advisor (/vrkmage wands) & #491 Trainer Checklist (/vrkmage trainer) & #493 Mount Budget
local WAND_GUIDE = {
    "Lv5-12: Lesser Magic Wand (Enchanting craft — huge DPS spike!)",
    "Lv13-19: Greater Magic Wand (Enchanting craft — melts everything!)",
    "Lv20-28: Cookie's Stirring Rod (Deadmines) / Gravestone Scepter (BFD quest)",
    "Lv29-39: Illusionary/Wand of Biting Cold / Starfaller / Nok-Ty",
    "Lv40-49: Gnomish / Wands from SM/ZF/Maraudon (Umbral / Charstone)",
    "Lv50-59: Stormrager (ST) / Bonecreeper Stylus (Scholo) / Lethtendris (DM)",
    "Lv60: Skul's Ghastly Touch (Strat Live) -> Touch of Chaos (ZG) -> Wand of Biting Cold (Naxx)",
}

local TRAINER_PRIORITY = {
    [10] = "Frostbolt, Fireball, Arcane Intellect (Skip useless melee ranks!)",
    [20] = "BUY NOW: Blink, Blizzard, Teleport, Mana Shield",
    [22] = "BUY NOW: Evocation",
    [24] = "BUY NOW: Counterspell",
    [30] = "BUY NOW: Ice Armor, Ice Block (talent)",
    [34] = "BUY NOW: Mage Armor",
    [40] = "SAVE FOR MOUNT FIRST (100g)! Buy Portals after mount.",
    [56] = "BUY NOW: Arcane Brilliance (if raiding)",
    [60] = "Train max ranks of main spec nuke, AM, AE, CoC, Ice Barrier, AI.",
}

function ET:PrintWandGuide()
    NS.Print("|cffc084ff=== Mage Wand Progression Guide (Lv5-60) ===|r")
    for i = 1, #WAND_GUIDE do NS.Print("  " .. WAND_GUIDE[i]) end
end

function ET:PrintTrainerChecklist()
    local lvl = NS.Readable(UnitLevel and UnitLevel("player")) or 1
    local curG = (NS.Readable(GetMoney and GetMoney()) or 0) / 10000
    NS.Print(string.format("|cffffcc33=== Trainer & Mount Budget (Lv%d | %.1fg) ===|r", lvl, curG))
    local targetMount = (lvl < 40) and 100 or 1000
    local pct = math.min(100, (curG / targetMount) * 100)
    NS.Print(string.format("  Mount Goal (%dg): |cff33ff99%.1fg / %dg (%.0f%%)|r", targetMount, curG, targetMount, pct))
    for _, k in ipairs({ 10, 20, 22, 24, 30, 34, 40, 56, 60 }) do
        if k >= lvl and k <= lvl + 12 then
            NS.Print(string.format("  Lv%d: %s", k, TRAINER_PRIORITY[k]))
        end
    end
end

function ET:OnLevelUp(newLvl)
    local msg = LEVEL_MILESTONES[tonumber(newLvl) or 0]
    if msg then
        NS.Print("|cffffd233★ DING Lv" .. tostring(newLvl) .. "!|r " .. msg)
        NS.PlaySoundKey("ready")
    end
    -- #482 Instant bag upgrade check on level-up!
    if NS.GearAdvisor then
        C_Timer.After(0.5, function() NS.GearAdvisor:ScanBagsForNewUpgrades() end)
    end
end

-- #526 & #527 Portal / Water Tip Ledger
function ET:OnTradeShow()
    tradeGoldBefore = NS.Readable(GetMoney and GetMoney()) or 0
    lastTradePartner = NS.Readable(UnitName and UnitName("npc")) or "Player"
end

function ET:OnTradeClosed()
    local curG = NS.Readable(GetMoney and GetMoney()) or tradeGoldBefore
    local delta = curG - tradeGoldBefore
    if delta > 0 and VRKMageDB then
        VRKMageDB.tipsEarned = (VRKMageDB.tipsEarned or 0) + delta
        NS.Print(string.format("|cffffd233Tip received:|r +%.1fg (Total tips: %.1fg)", delta / 10000, VRKMageDB.tipsEarned / 10000))
        if VRKMageDB.autoThankTip and lastTradePartner then
            pcall(SendChatMessage, "Thanks for the tip! Safe travels!", "WHISPER", nil, lastTradePartner)
        end
    end
end

function ET:PrintTips()
    local t = (VRKMageDB and VRKMageDB.tipsEarned) or 0
    NS.Print(string.format("|cffffd233Portal / Water Tip Ledger:|r %.1fg total earned.", t / 10000))
end

-- #522 Gray junk total in bags
function ET:PrintJunkValue()
    local total = 0
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    for bag = 0, maxBag do
        local n = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(n) == "number" and n > 0 then
            for slot = 1, n do
                local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
                if info and NS.Readable(info.quality) == 0 and info.hyperlink then
                    local ok, _, _, _, _, _, _, _, _, _, _, sp = pcall(GetItemInfo, info.hyperlink)
                    if ok and type(NS.Readable(sp)) == "number" then
                        total = total + NS.Readable(sp) * (NS.Readable(info.stackCount) or 1)
                    end
                end
            end
        end
    end
    NS.Print(string.format("Gray junk value in bags: |cffffd233%.1fg|r", total / 10000))
end

function ET:OnSlowTick()
    local now = GetTime()
    -- #495 Rested XP 150% cap warning
    if not restingCapWarned and IsResting and IsResting() and GetXPExhaustion and UnitXPMax then
        local ex = NS.Readable(GetXPExhaustion()) or 0
        local mx = NS.Readable(UnitXPMax("player")) or 1
        if mx > 0 and ex >= mx * 1.48 then
            restingCapWarned = true
            NS.Print("|cffffcc33Rested XP at 150% cap!|r Time to go grind/quest!")
        end
    end

    -- #504 Gentle mount reminder OOC running > 12s
    local inCombat = InCombatLockdown and InCombatLockdown()
    local speed = GetUnitSpeed and NS.Readable(GetUnitSpeed("player")) or 0
    local mounted = IsMounted and NS.Readable(IsMounted())
    local indoors = IsIndoors and NS.Readable(IsIndoors())
    if not inCombat and not mounted and not indoors and type(speed) == "number" and speed > 5 and speed < 8 then
        if lastMoveTime == 0 then lastMoveTime = now
        elseif (now - lastMoveTime) >= 12 and (now - lastMountWarn) >= 90 and (NS.Readable(UnitLevel("player")) or 1) >= 40 then
            lastMountWarn = now
            if NS.Alerts then NS.Alerts:ShowToast("|cff69ccf0Tip: Mount up!|r", 2) end
        end
    else
        lastMoveTime = 0
    end

    -- #494 Optional XP/hr widget
    if self.xpBar and VRKMageDB and VRKMageDB.showXPWidget then
        local dur = math.max(1, now - grind.startTime)
        local curXP = NS.Readable(UnitXP and UnitXP("player")) or grind.startXP
        local xpHr = math.max(0, (curXP - grind.startXP) / (dur / 3600))
        self.xpBar.text:SetText(string.format("XP/h: %.0fk", xpHr / 1000))
        self.xpBar:Show()
    elseif self.xpBar then
        self.xpBar:Hide()
    end
end
