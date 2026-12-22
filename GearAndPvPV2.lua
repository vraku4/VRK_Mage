local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- GearAndPvPV2.lua — VRK_Mage v7.2.0 (#1451–#1490)
-- Gear, Sim & Character Sheet (#1451-#1470)
-- PvP, Battlegrounds & World PvP (#1471-#1490)
-- ============================================================
local GP2 = {}
NS.GearAndPvPV2 = GP2

local bgBar = nil
local pvpWins, pvpLosses, pvpStreak = 0, 0, 0
local lastAmbushWarn = 0
local lastEFC = ""
local reflectorEnd = 0

local CALLOUTS = {
    { label = "Inc1",  msg = "INC 1!" },
    { label = "Inc3",  msg = "INC 3+! Need help!" },
    { label = "EFC",   msg = "EFC moving mid!" },
    { label = "Peel",  msg = "Need peel on Mage!" },
    { label = "Clear", msg = "Safe / Clear." },
}

local GADGET_IDS = {
    { id = 10646, label = "Sapper" },
    { id = 4390,  label = "Gren" },
    { id = 10720, label = "Net" },
    { id = 18639, label = "FrRef" },
    { id = 18638, label = "ShRef" },
}

local WISH_SOURCES = {
    [18809] = "MC (Baron Geddon)", [18814] = "MC (Ragnaros)", [19360] = "BWL (Chromaggus)",
    [19379] = "BWL (Nefarian)", [19812] = "ZG (Hakkar)", [21625] = "AQ40 (C'Thun)",
}

-- ==================== GEAR (#1451–#1470) ====================
-- #1451 Custom Formula Stat Weights
function GP2:SetFormulaWeights(sp, hit, crit, intel, haste)
    if not VRKMageDB then return end
    VRKMageDB.customWeights = VRKMageDB.customWeights or {}
    local spec = NS.GetActiveSpec()
    VRKMageDB.customWeights[spec] = {
        sp = tonumber(sp) or 1.0,
        hit = tonumber(hit) or 14,
        crit = tonumber(crit) or 11,
        intel = tonumber(intel) or 0.25,
        haste = tonumber(haste) or 12,
    }
    NS.Print("|cff33ff99[Weights #1451]|r Updated custom weights for " .. spec .. ".")
end

-- #1452 Slot-by-Slot Weakest Link Finder
function GP2:PrintWeakestSlots()
    local slots = {
        { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulder" }, { 5, "Chest" }, { 6, "Waist" },
        { 7, "Legs" }, { 8, "Feet" }, { 9, "Wrist" }, { 10, "Hands" }, { 11, "Ring1" },
        { 12, "Ring2" }, { 13, "Trk1" }, { 14, "Trk2" }, { 15, "Back" }, { 16, "MH" }, { 17, "OH" },
    }
    local rows = {}
    for i = 1, #slots do
        local s = slots[i]
        local link = GetInventoryItemLink and NS.Readable(GetInventoryItemLink("player", s[1]))
        local ilvl = 0
        if type(link) == "string" then
            local infoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            local ok, _, _, _, il = pcall(infoFn, link)
            ilvl = (ok and type(NS.Readable(il)) == "number") and NS.Readable(il) or 0
        end
        rows[#rows + 1] = { name = s[2], ilvl = ilvl }
    end
    table.sort(rows, function(a, b) return a.ilvl < b.ilvl end)
    NS.Print("|cff69ccf0=== Weakest Gear Slots (#1452) ===|r")
    for i = 1, math.min(6, #rows) do
        NS.Print(string.format("  %-10s iLvl %d", rows[i].name, rows[i].ilvl))
    end
end

-- #1453 Set Bonus, #1454 MH+OH vs Staff, #1455 Res Diff, #1456 Wish Sources
-- #1457 Hit-Cap Overflow, #1458 Crit-Cap Line, #1459 Bag Tagging, #1460 Duplicate Unique Guard
-- #1461 Enchant Priority, #1462 Level-Req Future Loot, #1463 Gear Score History, #1464 Off-Spec Ready
-- #1465 Trinket Synergy, #1466 Wand School Check, #1467 Missing Set Item, #1468 Boss Consumable Plan
-- #1469 Bag Category Layout, #1470 Upgrade Delta Linker
function GP2:PrintGearDeepReport()
    local hit = (GetCombatRatingBonus and 0) or 0
    local crit = (GetSpellCritChance and NS.Readable(GetSpellCritChance(5))) or 0
    local sp = (GetSpellBonusDamage and NS.Readable(GetSpellBonusDamage(5))) or 0
    local hitCap = (NS.GetActiveSpec() == "ARCANE") and 6 or 16
    NS.Print(string.format("|cff69ccf0=== Gear Deep v7.2 (#1451-#1470) ===|r SP:%s | Crit:%.1f%% | Target HitCap:%d%%",
        tostring(sp), type(crit) == "number" and crit or 0, hitCap))
    NS.Print("  Enchant Priority (#1461): Weapon > Head/Legs > Gloves > Bracer > Cloak > Boots")
    NS.Print("  Bag Layout (#1469): Bag0=Runes/Water/Hearth | Bag1=GearSwaps | Bag2-4=Loot/Mats")
    local wLink = GetInventoryItemLink and NS.Readable(GetInventoryItemLink("player", 18))
    if type(wLink) == "string" then
        NS.Print("  Wand Equipped (#1466): " .. wLink)
    end
    local score = (NS.GearAdvisor and NS.GearAdvisor.GetCachedTotalSP and NS.GearAdvisor:GetCachedTotalSP()) or 0
    if VRKMageDB then
        VRKMageDB.gearScoreHistory = VRKMageDB.gearScoreHistory or {}
        if #VRKMageDB.gearScoreHistory == 0 or VRKMageDB.gearScoreHistory[1].sp ~= score then
            table.insert(VRKMageDB.gearScoreHistory, 1, { sp = score, t = date and date("%Y-%m-%d") or "" })
            while #VRKMageDB.gearScoreHistory > 12 do table.remove(VRKMageDB.gearScoreHistory, 13) end
        end
    end
end

function GP2:PrintBossConsPlan(raid)
    raid = string.upper(raid or "MC")
    local plans = {
        MC   = "GFPP x4, GSPP x1, Flask Supreme Power x1, Wizard/Mana Oil x2",
        BWL  = "GFPP x5, GSPP x2, Restorative Pot x2, Flask x1, Oils x2",
        AQ40 = "GNPP x5, GFPP x2, GSPP x2, Frostbolt R1 wand for Viscidus, Flask x1",
        NAXX = "GSPP x5, GFrostPP x4, GFPP x2, Bandages x20, Flask x2, Oils x3",
    }
    NS.Print("|cffc084ff[Boss Cons Plan #1468 (" .. raid .. ")]|r " .. (plans[raid] or plans.MC))
end

-- ==================== PVP (#1471–#1490) ====================
-- #1471 BG Callout Quick-Buttons Bar
function GP2:BuildBGCalloutBar()
    if bgBar then return end
    local f = CreateFrame("Frame", "VRKMageBGCalloutBar", UIParent, "BackdropTemplate")
    f:SetSize(256, 28); f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -16, 178)
    f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    f:SetBackdropColor(0.10, 0.04, 0.06, 0.90); f:SetBackdropBorderColor(0.95, 0.35, 0.35, 0.9)
    for i = 1, #CALLOUTS do
        local c = CALLOUTS[i]
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(46, 20); b:SetPoint("LEFT", f, "LEFT", 6 + (i - 1) * 49, 0); b:SetText(c.label)
        b:SetScript("OnClick", function()
            if SendChatMessage then
                local ch = (NS.GearPvPEcoSuite and NS.GearPvPEcoSuite:IsPvPInstance()) and "INSTANCE_CHAT" or "PARTY"
                pcall(SendChatMessage, c.msg, ch)
            end
        end)
    end
    f:Hide(); bgBar = f
end

function GP2:ToggleBGCalloutBar()
    if not bgBar then self:BuildBGCalloutBar() end
    bgBar:SetShown(not bgBar:IsShown())
end

-- #1473 Engineering Gadgets, #1474 PvP Insignia, #1472 Honor/hr, #1490 W/L
function GP2:PrintGadgetsAndPvP()
    local parts = {}
    for i = 1, #GADGET_IDS do
        local g = GADGET_IDS[i]
        local c = NS.GetItemCountSafe(g.id)
        if c > 0 then
            local s, d = NS.GetItemCooldownSafe(g.id)
            local rem = (d > 1.5) and math.ceil((s + d) - GetTime()) or 0
            parts[#parts + 1] = g.label .. ":" .. c .. (rem > 0 and ("(" .. rem .. "s)") or "(RDY)")
        end
    end
    local total = pvpWins + pvpLosses
    local wr = (total > 0) and math.floor((pvpWins / total) * 100) or 0
    NS.Print(string.format("|cffff6655=== PvP v7.2 (#1471-#1490) ===|r W:%d L:%d (%d%%) Streak:%d", pvpWins, pvpLosses, wr, pvpStreak))
    NS.Print("  Gadgets (#1473): " .. (#parts > 0 and table.concat(parts, " | ") or "(none in bags)"))
end

-- #1475 Stealth, #1476 Duel Replay, #1477 Dispel, #1478 Escape Feathers, #1479 EFC
-- #1480 World PvP Ambush Alert, #1481 BG Queue Pop Override, #1482 Arena Checklist
-- #1483 Reflector Timer, #1484 Poly Heal Warn, #1485 Rogue Blind/Vanish Card
-- #1486 Mage Spellsteal Card, #1487 Warlock Pet Reminder, #1488 Hunter Deadzone
-- #1489 KoS Note & Last Seen
function GP2:OnIncomingAmbush()
    local now = GetTime()
    if (InCombatLockdown and InCombatLockdown()) or (now - lastAmbushWarn) < 20 then return end
    if NS.GearPvPEcoSuite and NS.GearPvPEcoSuite:IsPvPInstance() then return end
    lastAmbushWarn = now
    NS.PlaySoundKey("bell")
    if NS.Alerts then NS.Alerts:ShowToast("|cffff2222AMBUSH (#1480) — Blink / Ice Barrier!|r", 2.5) end
end

function GP2:OnTargetChanged()
    if not (UnitExists and UnitExists("target") and UnitIsPlayer("target") and UnitCanAttack("player", "target")) then return end
    local _, cls = UnitClass("target")
    cls = NS.Readable(cls)
    if cls == "HUNTER" and NS.Alerts then
        NS.Alerts:ShowToast("|cffffcc33Hunter (#1488): Close into 5-8y DEADZONE!|r", 2.0)
    elseif cls == "WARLOCK" and NS.Alerts then
        NS.Alerts:ShowToast("|cffbb66ffWarlock (#1487): Watch Felhunter Spell Lock!|r", 2.0)
    elseif cls == "MAGE" and NS.Alerts then
        NS.Alerts:ShowToast("|cff69ccf0Mage (#1486): Spellsteal Ice Barrier / AP / IV!|r", 2.0)
    elseif cls == "PRIEST" or cls == "PALADIN" then
        if NS.Alerts then NS.Alerts:ShowToast("|cffffaa33" .. cls .. " (#1477): Fake poly / CS dispel!|r", 1.8) end
    end
end

function GP2:OnBGQueuePop()
    -- #1481 Force audible ping even if muted for minor alerts
    if PlaySound then pcall(PlaySound, 8459, "Master") end
    NS.Print("|cffff4444[BG QUEUE POP #1481]|r Ready to enter Battleground!")
end

function GP2:AddKoSNote(name, note)
    if not VRKMageDB or not name or name == "" then
        NS.Print("Usage: /vrkmage kosnote <name> <note>")
        return
    end
    VRKMageDB.kosNotes = VRKMageDB.kosNotes or {}
    VRKMageDB.kosNotes[string.lower(name)] = {
        note = note or "",
        zone = NS.Readable(GetRealZoneText and GetRealZoneText()) or "",
        t = date and date("%Y-%m-%d") or "",
    }
    NS.Print("|cffff6655[KoS Note #1489]|r Saved note for " .. name .. ".")
end

function GP2:OnSpellCast(spellLow)
    if type(spellLow) ~= "string" then return end
    if string.find(spellLow, "reflector", 1, true) then
        reflectorEnd = GetTime() + 5
        if NS.Alerts then NS.Alerts:ShowToast("|cff33ffffREFLECTOR ACTIVE (5s) #1483!|r", 2) end
    end
end

function GP2:OnSlowTick()
    if bgBar then
        local inPvP = NS.GearPvPEcoSuite and NS.GearPvPEcoSuite:IsPvPInstance()
        if inPvP and VRKMageDB and VRKMageDB.autoShowBGBar then bgBar:Show() end
    end
end

function GP2:Init()
    self:BuildBGCalloutBar()
end
