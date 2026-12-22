local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local QoL = {}
NS.QoL = QoL

-- Fast /rl reload shortcut
if not SlashCmdList["VRKRL"] then
    SLASH_VRKRL1 = "/rl"
    SlashCmdList["VRKRL"] = function() if ReloadUI then ReloadUI() end end
end

function QoL:GetFreeBagSlots()
    local free = 0
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    for bag = 0, maxBag do
        if C_Container and C_Container.GetContainerNumFreeSlots then
            local ok, cnt, bagType = pcall(C_Container.GetContainerNumFreeSlots, bag)
            cnt, bagType = ok and NS.Readable(cnt) or 0, ok and NS.Readable(bagType) or 0
            if type(cnt) == "number" and (bagType == 0 or bagType == nil) then free = free + cnt end
        end
    end
    return free
end

-- #135 Trade Window v2: Drop Water + Drop Food + Shift(2)/Ctrl(4) multi-stack!
local function DropStacksInTrade(idList, label, wantedStacks)
    if not TradeFrame or not TradeFrame:IsShown() or (InCombatLockdown and InCombatLockdown()) then return end
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    local dropped = 0
    for idx = 1, #idList do
        local wantID = idList[idx]
        for bag = 0, maxBag do
            local numSlots = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
            if type(numSlots) == "number" and numSlots > 0 then
                for slot = 1, numSlots do
                    if dropped >= wantedStacks then break end
                    local id = C_Container.GetContainerItemID and NS.Readable(C_Container.GetContainerItemID(bag, slot))
                    if id == wantID then
                        local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
                        local stack = (info and NS.Readable(info.stackCount)) or 1
                        if wantedStacks == 1 or stack >= 10 then
                            for tSlot = 1, 6 do
                                local existing = GetTradePlayerItemLink and NS.Readable(GetTradePlayerItemLink(tSlot))
                                if not existing then
                                    C_Container.PickupContainerItem(bag, slot)
                                    ClickTradeButton(tSlot)
                                    dropped = dropped + 1
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if dropped > 0 then
        NS.Print(string.format("Dropped %d stack(s) of %s into Trade!", dropped, label))
    else
        NS.Print("No " .. label .. " found in bags! Conjure some first.")
    end
end

function QoL:InitTradeButton()
    if self.tradeBtn or not TradeFrame then return end
    local btn = CreateFrame("Button", "VRKMageTradeWaterBtn", TradeFrame, "UIPanelButtonTemplate")
    btn:SetSize(96, 22)
    btn:SetPoint("BOTTOMLEFT", TradeFrame, "TOPLEFT", 12, 2)
    btn:SetText("|cff55ccffDrop Water|r")
    btn:SetScript("OnClick", function()
        local n = (IsControlKeyDown and IsControlKeyDown()) and 4 or ((IsShiftKeyDown and IsShiftKeyDown()) and 2 or 1)
        DropStacksInTrade(NS.CONJURED_WATER_IDS, "Conjured Water", n)
    end)
    self.tradeBtn = btn

    local fBtn = CreateFrame("Button", "VRKMageTradeFoodBtn", TradeFrame, "UIPanelButtonTemplate")
    fBtn:SetSize(88, 22)
    fBtn:SetPoint("LEFT", btn, "RIGHT", 4, 0)
    fBtn:SetText("|cffffcc55Drop Food|r")
    fBtn:SetScript("OnClick", function()
        local n = (IsControlKeyDown and IsControlKeyDown()) and 4 or ((IsShiftKeyDown and IsShiftKeyDown()) and 2 or 1)
        DropStacksInTrade(NS.CONJURED_FOOD_IDS, "Conjured Food", n)
    end)
    self.tradeFoodBtn = fBtn
end

-- #138 & #140 Optional Auto-Buy Reagents & Auto-Repair at Vendor
function QoL:OnMerchantShow()
    local cfg = VRKMageDB or {}
    if cfg.autoRepair and CanMerchantRepair and CanMerchantRepair() then
        local cost, canRep = GetRepairAllCost()
        cost = NS.Readable(cost) or 0
        if canRep and cost > 0 then
            local usedGuild = false
            if cfg.autoRepairGuild and IsInGuild and IsInGuild() and CanGuildBankRepair and CanGuildBankRepair() then
                RepairAllItems(true)
                usedGuild = true
            else
                local myG = NS.Readable(GetMoney and GetMoney()) or 0
                if myG >= cost then
                    RepairAllItems(false)
                else
                    NS.Print("|cffff5544Not enough gold to repair!|r")
                end
            end
            NS.Print(string.format("Auto-Repaired (%s): %.1fg", usedGuild and "Guild" or "Self", cost / 10000))
        end
    end

    if cfg.autoBuyReagents and GetMerchantNumItems and GetMerchantItemInfo and BuyMerchantItem then
        local targets = cfg.reagentTargets or {}
        local nItems = NS.Readable(GetMerchantNumItems()) or 0
        for i = 1, nItems do
            local link = GetMerchantItemLink and NS.Readable(GetMerchantItemLink(i))
            local id = link and NS.GetItemIDFromLink(link)
            local want = id and targets[id]
            if want and want > 0 then
                local have = NS.GetItemCountSafe(id)
                local need = want - have
                if need > 0 then
                    local ok, _, price, qty = pcall(GetMerchantItemInfo, i)
                    qty = (ok and NS.Readable(qty)) or 1
                    price = (ok and NS.Readable(price)) or 0
                    if qty > 0 then
                        local packs = math.ceil(need / qty)
                        pcall(BuyMerchantItem, i, packs)
                        NS.Print(string.format("Auto-bought %d x %s (%.1fg)", packs * qty, link or "Reagent", (packs * price) / 10000))
                    end
                end
            end
        end
    end
end

-- #137 Macro Generator v2 (safe confirm/force + 14 useful Mage macros!)
local function UpsertMacro(name, icon, body, allowOverwrite)
    if InCombatLockdown and InCombatLockdown() then return false end
    local idx = GetMacroIndexByName and GetMacroIndexByName(name) or 0
    if idx and idx > 0 then
        if not allowOverwrite then return false end
        EditMacro(idx, name, icon, body)
        return true
    end
    local numGlobal, numChar = GetNumMacros()
    if (numChar or 0) < 18 then CreateMacro(name, icon, body, true); return true
    elseif (numGlobal or 0) < 120 then CreateMacro(name, icon, body, false); return true end
    return false
end

function QoL:GenerateRecommendedMacros(force)
    if InCombatLockdown and InCombatLockdown() then NS.Print("Cannot create macros during combat!"); return end
    local spec = NS.GetActiveSpec()
    local sm = NS.GetSpecMeta and NS.GetSpecMeta(spec) or { hex = "|cff69ccf0", name = spec }
    local burstBody
    if spec == "FIRE" then
        burstBody = "#showtooltip Combustion\n/cast Combustion\n/use 13\n/use 14\n/cast Fireball"
    elseif spec == "FROST" then
        local cd = NS.IsSpellKnownByName("Icy Veins") and "Icy Veins" or "Cold Snap"
        burstBody = "#showtooltip " .. cd .. "\n/cast " .. cd .. "\n/use 13\n/use 14\n/cast Frostbolt"
    else
        local main = NS.IsSpellKnownByName("Arcane Wrath") and "Arcane Wrath" or "Arcane Blast"
        burstBody = "#showtooltip Arcane Power\n/cast Arcane Power\n/cast Presence of Mind\n/use 13\n/use 14\n/cast " .. main
    end

    local bestGem = (NS.IsSpellKnownByName("Conjure Mana Emerald") and "Conjure Mana Emerald")
        or (NS.IsSpellKnownByName("Conjure Mana Ruby") and "Conjure Mana Ruby")
        or (NS.IsSpellKnownByName("Conjure Mana Citrine") and "Conjure Mana Citrine")
        or (NS.IsSpellKnownByName("Conjure Mana Jade") and "Conjure Mana Jade")
        or "Conjure Mana Agate"

    -- 1. Shared Essential Mage Macros (created for every spec)
    local defs = {
        { name = "VRK_Burst",    icon = "INV_MISC_QUESTIONMARK", body = burstBody },
        { name = "VRK_Gem",      icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip\n/cast [mod:shift] " .. bestGem .. "\n/stopmacro [mod:shift]\n/use item:22044\n/use item:8008\n/use item:8007\n/use item:5513\n/use item:5514" },
        { name = "VRK_CS",       icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Counterspell\n/stopcasting\n/cast [@mouseover,harm,nodead][] Counterspell" },
        { name = "VRK_FocusCS",  icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Counterspell\n/stopcasting\n/cast [@focus,harm,nodead][] Counterspell" },
        { name = "VRK_Poly",     icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Polymorph\n/stopcasting\n/cast [@mouseover,harm,nodead][@focus,harm,nodead][] Polymorph" },
        { name = "VRK_Block",    icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Ice Block\n/stopcasting\n/cancelaura Ice Block\n/cast Ice Block" },
        { name = "VRK_Blink",    icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Blink\n/stopcasting\n/cast Blink" },
        { name = "VRK_Decurse",  icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Remove Lesser Curse\n/cast [@mouseover,help,nodead][help,nodead][@player] Remove Lesser Curse" },
        { name = "VRK_StopWand", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Shoot\n/stopcasting\n/cast !Shoot" },
        { name = "VRK_R1AE",     icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Arcane Explosion(Rank 1)\n/cast Arcane Explosion(Rank 1)" },
        { name = "VRK_WaterFood",icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip\n/use [mod:shift] item:22895\n/use [mod:shift] item:8076\n/use [mod:shift] item:8075\n/use [mod:shift] item:1487\n/use [nomod] item:8079\n/use [nomod] item:8078\n/use [nomod] item:8077\n/use [nomod] item:3772" },
        { name = "VRK_SlowFall", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Slow Fall\n/stopcasting\n/cast [@mouseover,help,nodead][@player] Slow Fall" },
        { name = "VRK_Scroll",   icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Comprehend Scroll\n/click VRKMageScrollBtn" },
    }
    if NS.IsSpellKnownByName("Spellsteal") then
        defs[#defs + 1] = { name = "VRK_Steal", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Spellsteal\n/stopcasting\n/cast [@mouseover,harm,nodead][] Spellsteal" }
    end

    -- 2. Spec-Specific Macro Pack (ONLY adds macros for your active spec!)
    if spec == "ARCANE" then
        defs[#defs + 1] = { name = "VRK_AB",      icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Arcane Blast\n/cast [nochanneling:Arcane Missiles] Arcane Blast" }
        defs[#defs + 1] = { name = "VRK_AM",      icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Arcane Missiles\n/cast [nochanneling:Arcane Missiles] Arcane Missiles" }
        defs[#defs + 1] = { name = "VRK_ABWand",  icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Arcane Blast\n/cast [nomod] Arcane Blast; !Shoot" }
        defs[#defs + 1] = { name = "VRK_Evo",     icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Evocation\n/stopcasting\n/cast Evocation" }
        if NS.IsSpellKnownByName("Arcane Wrath") then
            defs[#defs + 1] = { name = "VRK_Wrath", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Arcane Wrath\n/cast [nochanneling:Arcane Missiles] Arcane Wrath" }
        end
    elseif spec == "FIRE" then
        defs[#defs + 1] = { name = "VRK_FBWand",  icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Fireball\n/cast [nomod] Fireball; !Shoot" }
        defs[#defs + 1] = { name = "VRK_Scorch",  icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Scorch\n/cast Scorch" }
        defs[#defs + 1] = { name = "VRK_FBlast",  icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Fire Blast\n/stopcasting\n/cast [@mouseover,harm,nodead][] Fire Blast" }
        defs[#defs + 1] = { name = "VRK_Pyro",    icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Pyroblast\n/cast [nomod] Pyroblast\n/cast [mod:shift] Presence of Mind\n/cast [mod:shift] Pyroblast" }
        defs[#defs + 1] = { name = "VRK_Combust", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Combustion\n/use 13\n/use 14\n/cast Combustion" }
        defs[#defs + 1] = { name = "VRK_FStrike", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Flamestrike\n/cast [mod:shift] Flamestrike(Rank 1); Flamestrike" }
    elseif spec == "FROST" then
        defs[#defs + 1] = { name = "VRK_FrBWand", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Frostbolt\n/cast [nomod] Frostbolt; !Shoot" }
        defs[#defs + 1] = { name = "VRK_R1FB",    icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Frostbolt(Rank 1)\n/cast Frostbolt(Rank 1)" }
        defs[#defs + 1] = { name = "VRK_R1Bliz",  icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Blizzard(Rank 1)\n/cast Blizzard(Rank 1)" }
        defs[#defs + 1] = { name = "VRK_CoC",     icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Cone of Cold\n/cast Cone of Cold" }
        defs[#defs + 1] = { name = "VRK_Nova",    icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Frost Nova\n/stopcasting\n/cast Frost Nova" }
        defs[#defs + 1] = { name = "VRK_Barrier", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Ice Barrier\n/cast Ice Barrier" }
        defs[#defs + 1] = { name = "VRK_CSnap",   icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Cold Snap\n/cast Cold Snap" }
        if NS.IsSpellKnownByName("Ice Lance") then
            defs[#defs + 1] = { name = "VRK_ILance", icon = "INV_MISC_QUESTIONMARK", body = "#showtooltip Ice Lance\n/cast [@mouseover,harm,nodead][] Ice Lance" }
        end
    end

    local created, skipped = 0, 0
    for i = 1, #defs do
        if UpsertMacro(defs[i].name, defs[i].icon, defs[i].body, force == true) then created = created + 1
        else skipped = skipped + 1 end
    end
    NS.Print(string.format("%s[%s Macros]|r Created/updated: |cff33ff99%d|r (skipped existing: %d). Click |cffffd233Overwrite Spec Macros|r to refresh.", sm.hex, sm.name, created, skipped))
end

local SUPPRESSED_ERRORS = {
    ["spell is not ready yet."] = true,
    ["ability is not ready yet."] = true,
    ["item is not ready yet."] = true,
    ["another action is in progress."] = true,
    ["can't do that while moving."] = true,
}

function QoL:FilterErrorMessage(msg)
    if not VRKMageDB or VRKMageDB.filterErrors == false then return false end
    local r = NS.Readable(msg)
    return type(r) == "string" and SUPPRESSED_ERRORS[string.lower(r)] == true
end

function QoL:ApplyLayoutPreset(preset)
    if not VRKMageDB then return end
    if preset == "compact" then
        VRKMageDB.scale = 0.9
        VRKMageDB.pos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 110 }
        VRKMageDB.rotPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -22 }
        VRKMageDB.abPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -80 }
        VRKMageDB.cdPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -124 }
        VRKMageDB.chanPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -164 }
        VRKMageDB.burstPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -144 }
        VRKMageDB.alertPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 175 }
        VRKMageDB.gearPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 235 }
    elseif preset == "high" then
        VRKMageDB.scale = 1.0
        VRKMageDB.pos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 185 }
        VRKMageDB.rotPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 85 }
        VRKMageDB.abPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 20 }
        VRKMageDB.cdPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -28 }
        VRKMageDB.chanPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -72 }
        VRKMageDB.burstPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -52 }
        VRKMageDB.alertPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 255 }
        VRKMageDB.gearPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 310 }
    else
        VRKMageDB.scale = 1.0
        VRKMageDB.pos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 135 }
        VRKMageDB.rotPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -28 }
        VRKMageDB.abPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -90 }
        VRKMageDB.cdPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -138 }
        VRKMageDB.chanPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -182 }
        VRKMageDB.burstPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 }
        VRKMageDB.alertPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 210 }
        VRKMageDB.gearPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 265 }
    end
    if NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print("Applied layout preset: |cff69ccf0" .. preset .. "|r")
end

function QoL:OnQuestEvent(event)
    if not VRKMageDB or VRKMageDB.autoQuest ~= true or (IsShiftKeyDown and IsShiftKeyDown()) then return end
    if event == "QUEST_DETAIL" then if AcceptQuest then pcall(AcceptQuest) end
    elseif event == "QUEST_PROGRESS" then if IsQuestCompletable and IsQuestCompletable() and CompleteQuest then pcall(CompleteQuest) end
    elseif event == "QUEST_COMPLETE" then
        local choices = GetNumQuestChoices and NS.Readable(GetNumQuestChoices()) or 0
        if type(choices) == "number" and choices <= 1 and GetQuestReward then pcall(GetQuestReward, choices == 1 and 1 or nil) end
    end
end

function QoL:Init()
    if self.initialized then return end
    self.initialized = true
    self:InitTradeButton()
    if UIErrorsFrame and UIErrorsFrame.AddMessage and not UIErrorsFrame.vrkErrorHooked then
        UIErrorsFrame.vrkErrorHooked = true
        local origAdd = UIErrorsFrame.AddMessage
        UIErrorsFrame.AddMessage = function(selfFrame, msg, ...)
            if QoL:FilterErrorMessage(msg) then return end
            return origAdd(selfFrame, msg, ...)
        end
    end
end

-- #136 Named Multi-Sets Gear Manager (full item link + suffix safe + 2H <-> 1H+OH!)
local function FindItemInBagsByKey(itemKey)
    local maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
    for bag = 0, maxBag do
        local n = (C_Container and C_Container.GetContainerNumSlots and NS.Readable(C_Container.GetContainerNumSlots(bag))) or 0
        if type(n) == "number" and n > 0 then
            for slot = 1, n do
                local link = C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
                if link and NS.GetItemKeyNoEnchant(link) == itemKey then
                    return bag, slot, link
                end
            end
        end
    end
    return nil
end

function QoL:SaveSpecGearSet(setName)
    if not VRKMageDB then return end
    local name = setName or NS.GetActiveSpec()
    VRKMageDB.specSets = VRKMageDB.specSets or {}
    local set, count = {}, 0
    for slot = 1, 18 do
        if slot ~= 4 then
            local ok, link = pcall(GetInventoryItemLink, "player", slot)
            link = ok and NS.Readable(link) or nil
            if type(link) == "string" then set[slot] = NS.GetItemKeyNoEnchant(link); count = count + 1 end
        end
    end
    VRKMageDB.specSets[name] = set
    NS.Print(string.format("Saved gear set |cff69ccf0%s|r (%d slots). Use |cff69ccf0/vrkmage loadset %s|r.", name, count, name))
end

function QoL:LoadSpecGearSet(setName)
    if InCombatLockdown and InCombatLockdown() then NS.Print("Cannot swap gear sets during combat!"); return end
    local name = setName or NS.GetActiveSpec()
    local set = VRKMageDB and VRKMageDB.specSets and VRKMageDB.specSets[name]
    if not set then NS.Print("No saved gear set named '" .. tostring(name) .. "'. Use /vrkmage sets."); return end
    local swapped = 0
    for slot, itemKey in pairs(set) do
        local okC, curLink = pcall(GetInventoryItemLink, "player", slot)
        local curKey = okC and curLink and NS.GetItemKeyNoEnchant(curLink)
        if type(itemKey) == "number" then
            itemKey = tostring(itemKey) .. ":0"
        end
        if curKey ~= itemKey then
            local bag, bSlot = FindItemInBagsByKey(itemKey)
            if bag and bSlot and C_Container.PickupContainerItem and EquipCursorItem then
                C_Container.PickupContainerItem(bag, bSlot)
                EquipCursorItem(slot)
                swapped = swapped + 1
            end
        end
    end
    NS.Print(string.format("Loaded gear set |cff69ccf0%s|r (%d item(s) swapped).", name, swapped))
end

function QoL:ListGearSets()
    local ss = VRKMageDB and VRKMageDB.specSets
    if not ss or not next(ss) then NS.Print("No gear sets saved yet."); return end
    local names = {}
    for k in pairs(ss) do names[#names + 1] = k end
    NS.Print("Saved gear sets: |cff69ccf0" .. table.concat(names, ", ") .. "|r")
end

-- #141 Complete Smooth OOC Fade across ALL HUD frames
local fadeCurAlpha, fadeTargetAlpha = 1.0, 1.0
function QoL:IsFading()
    return math.abs(fadeCurAlpha - fadeTargetAlpha) > 0.01
end

local function SetFadeAlpha(a)
    if NS.ArcaneHUD then
        if NS.ArcaneHUD.abFrame then NS.ArcaneHUD.abFrame:SetAlpha(a) end
        if NS.ArcaneHUD.cdFrame then NS.ArcaneHUD.cdFrame:SetAlpha(a) end
    end
    if NS.Rotation and NS.Rotation.frame then NS.Rotation.frame:SetAlpha(a) end
    if NS.ChannelBar and NS.ChannelBar.chanFrame then NS.ChannelBar.chanFrame:SetAlpha(a) end
    if NS.DungeonRaid then
        if NS.DungeonRaid.decurseFrame then NS.DungeonRaid.decurseFrame:SetAlpha(a) end
        if NS.DungeonRaid.rangeBadge then NS.DungeonRaid.rangeBadge:SetAlpha(a) end
    end
    if NS.ScrollHelper and NS.ScrollHelper.btn then NS.ScrollHelper.btn:SetAlpha(a) end
    if NS.CombatExtras and NS.CombatExtras.histFrame then NS.CombatExtras.histFrame:SetAlpha(a) end
    if NS.PortalBar and NS.PortalBar.frame then NS.PortalBar.frame:SetAlpha(a) end
end

function QoL:ApplyOOCFade()
    local cfg = VRKMageDB or {}
    local inCombat = InCombatLockdown and InCombatLockdown()
    fadeTargetAlpha = ((cfg.oocFade == true) and (not inCombat) and (cfg.locked ~= false)) and 0.35 or 1.0
    if not self:IsFading() then SetFadeAlpha(fadeTargetAlpha) end
end

function QoL:OnUpdateFade(elapsed)
    local step = elapsed * 3.0
    if fadeCurAlpha < fadeTargetAlpha then fadeCurAlpha = math.min(fadeTargetAlpha, fadeCurAlpha + step)
    else fadeCurAlpha = math.max(fadeTargetAlpha, fadeCurAlpha - step) end
    SetFadeAlpha(fadeCurAlpha)
end

-- #142 / #567 Validated Profile Export/Import v3 (Base64 + backwards compat v1/v2!)
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function Base64Encode(data)
    return ((data:gsub(".", function(x)
        local r, b = "", x:byte()
        for i = 8, 1, -1 do r = r .. (b % 2^i - b % 2^(i - 1) > 0 and "1" or "0") end
        return r
    end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
        if #x < 6 then return "" end
        local c = 0
        for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2^(6 - i) or 0) end
        return B64:sub(c + 1, c + 1)
    end) .. ({ "", "==", "=" })[#data % 3 + 1])
end

local function Base64Decode(data)
    data = string.gsub(data, "[^" .. B64 .. "=]", "")
    return (data:gsub(".", function(x)
        if x == "=" then return "" end
        local r, f = "", (B64:find(x, 1, true) - 1)
        for i = 6, 1, -1 do r = r .. (f % 2^i - f % 2^(i - 1) > 0 and "1" or "0") end
        return r
    end):gsub("%d%d%d?%d?%d?%d?%d?%d?", function(x)
        if #x ~= 8 then return "" end
        local c = 0
        for i = 1, 8 do c = c + (x:sub(i, i) == "1" and 2^(8 - i) or 0) end
        return string.char(c)
    end))
end

local EXPORT_SCHEMA = {
    scale = "number", flashStyle = "string", soundKey = "string", specOverride = "string",
    lowManaPct = "number", rotConserveStacks = "number", rotAoEThreshold = "number",
    screenPulse = "boolean", screenFlashCombatOnly = "boolean", showArcaneBlast = "boolean",
    show5SRBar = "boolean", showChannelBar = "boolean", showBurstBar = "boolean", showCastBar = "boolean",
    showRotation = "boolean", combatOnlyRot = "boolean", rotAutoAoE = "boolean", rotShowThird = "boolean",
    rotDownrankTips = "boolean", rotHoldOnCC = "boolean", showCooldownStrip = "boolean", combatOnlyCD = "boolean",
    cdShowExtra = "boolean", cdShowItems = "boolean", cdShowRacials = "boolean", cdLayout = "string",
    cdIconOnly = "boolean", cdSortReadyFirst = "boolean", showPortalBar = "boolean", portalLayout = "string",
    gearTooltips = "boolean", gearOffSpec = "boolean", gearLootRoll = "boolean", gearPopup = "boolean",
    gearIgnoreEnchants = "boolean", showScrollBtn = "boolean", showDecurseBar = "boolean", showRangeBadge = "boolean",
    oocFade = "boolean", useSpecProfiles = "boolean", hudTheme = "string", barTexture = "string",
    hudFont = "string", showPartyMana = "boolean", hardcoreSafeMode = "boolean",
    showManaGraph = "boolean", showTargetCastBar = "boolean", showFocusCastBar = "boolean",
    showGCDBar = "boolean", showCursorRing = "boolean", showPlayerThinBars = "boolean",
    showMiniDock = "boolean", rotNativeGlow = "boolean", enableTTS = "boolean",
    autoThankTip = "boolean", autoReplyPort = "boolean", autoInvitePort = "boolean",
}

function QoL:ExportProfileString()
    local cfg = VRKMageDB or {}
    local parts = { "v=6" }
    for k, expected in pairs(EXPORT_SCHEMA) do
        local v = cfg[k]
        if v ~= nil and type(v) == expected then
            parts[#parts + 1] = k .. "=" .. tostring(v)
        end
    end
    for _, pk in ipairs({ "pos", "rotPos", "abPos", "cdPos", "chanPos", "burstPos", "alertPos", "gearPos", "targetCastPos", "focusCastPos", "manaGraphPos", "partyManaPos" }) do
        local p = cfg[pk]
        if type(p) == "table" then
            parts[#parts + 1] = string.format("%s=%s,%s,%.0f,%.0f", pk, tostring(p.point or "CENTER"), tostring(p.relPoint or "CENTER"), p.x or 0, p.y or 0)
        end
    end
    local raw = table.concat(parts, ";")
    return "VRKMAGE3:" .. Base64Encode(raw)
end

function QoL:ImportProfileString(str)
    if type(str) ~= "string" then return 0 end
    local b64 = str:match("^%s*VRKMAGE3:(.-)%s*$")
    local body = b64 and Base64Decode(b64)
        or str:match("^%s*VRKMAGE2:(.-)%s*$")
        or str:match("^%s*VRKMAGE1:(.-)%s*$")
    if not body or body == "" or not VRKMageDB then return 0 end
    local applied = 0
    for tok in string.gmatch(body, "[^;]+") do
        local k, v = tok:match("^([%w_]+)=(.+)$")
        if k and v then
            local expected = EXPORT_SCHEMA[k]
            if expected == "boolean" and (v == "true" or v == "false") then
                VRKMageDB[k] = (v == "true"); applied = applied + 1
            elseif expected == "number" and tonumber(v) then
                VRKMageDB[k] = tonumber(v); applied = applied + 1
            elseif expected == "string" and #v <= 32 then
                VRKMageDB[k] = v; applied = applied + 1
            elseif k:match("Pos$") then
                local pt, rp, x, y = v:match("^([%a]+),([%a]+),(-?%d+),(-?%d+)$")
                if pt and rp and tonumber(x) and tonumber(y) then
                    VRKMageDB[k] = { point = pt, relPoint = rp, x = tonumber(x), y = tonumber(y) }
                    applied = applied + 1
                end
            end
        end
    end
    if applied > 0 and NS.Core then NS.Core:ApplyAllSettings() end
    return applied
end

local profFrame
function QoL:OpenProfileExportModal()
    if not profFrame then
        local f = CreateFrame("Frame", "VRKMageProfileExportFrame", UIParent, "BackdropTemplate")
        f:SetSize(400, 180); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.06, 0.05, 0.11, 1.0); f:SetBackdropBorderColor(0.65, 0.45, 1.00, 0.98)
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOPLEFT", 12, -10); t:SetText("|cffc084ffVRK Mage Profile Export / Import v2|r")
        local cls = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cls:SetPoint("TOPRIGHT", -4, -4)
        local eb = CreateFrame("EditBox", nil, f, "BackdropTemplate")
        eb:SetSize(376, 86); eb:SetPoint("TOPLEFT", 12, -34); eb:SetMultiLine(true); eb:SetAutoFocus(false)
        eb:SetFontObject(GameFontHighlightSmall); eb:SetTextInsets(6, 6, 4, 4)
        eb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        eb:SetBackdropColor(0.04, 0.04, 0.08, 0.95); eb:SetBackdropBorderColor(0.45, 0.35, 0.75, 0.85)
        eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
        f.eb = eb

        local bImp = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bImp:SetSize(140, 24); bImp:SetPoint("BOTTOMRIGHT", -12, 12); bImp:SetText("Import String")
        bImp:SetScript("OnClick", function()
            local n = QoL:ImportProfileString(eb:GetText() or "")
            NS.Print(n > 0 and ("Imported " .. n .. " validated settings!") or "|cffff5555Invalid profile string.|r")
            if n > 0 then f:Hide() end
        end)
        local bExp = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bExp:SetSize(140, 24); bExp:SetPoint("BOTTOMLEFT", 12, 12); bExp:SetText("Refresh Export")
        bExp:SetScript("OnClick", function() eb:SetText(QoL:ExportProfileString()); eb:SetFocus(); eb:HighlightText() end)
        profFrame = f
    end
    profFrame.eb:SetText(self:ExportProfileString())
    profFrame:Show(); profFrame.eb:SetFocus(); profFrame.eb:HighlightText()
end
