local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

local Options = {}
NS.Options = Options

-- #143, #144, #145: 6-Tab Scrollable GUI + Tooltips + Search + All v5.0 Toggles!
local function ApplyAll()
    if NS.Core then NS.Core:ApplyAllSettings() end
end

local function CreateCheckbox(parent, label, tip, key, postFn)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)
    cb.labelText = text
    cb.cfgKey = key
    cb.searchText = string.lower((label or "") .. " " .. (tip or ""))
    cb:SetScript("OnClick", function(selfBtn)
        if not VRKMageDB or not key then return end
        VRKMageDB[key] = selfBtn:GetChecked() and true or false
        if postFn then postFn(VRKMageDB[key]) end
    end)
    if tip and tip ~= "" then
        cb:SetScript("OnEnter", function(selfBtn)
            GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
            GameTooltip:AddLine(label, 1, 0.85, 0.25)
            GameTooltip:AddLine(tip, 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return cb
end

local function CreateCleanSlider(parent, label, minVal, maxVal, step, formatFn, key, postFn)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(440, 36)
    holder.cfgKey = key
    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0); title:SetText(label)
    local valText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    slider:SetPoint("TOPRIGHT", valText, "BOTTOMRIGHT", 0, -5)
    slider:SetHeight(14); slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal); slider:SetValueStep(step); slider:SetObeyStepOnDrag(true)
    slider:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    slider:SetBackdropColor(0.10, 0.08, 0.18, 0.9); slider:SetBackdropBorderColor(0.55, 0.40, 0.88, 0.8)
    local thumb = slider:CreateTexture(nil, "ARTWORK"); thumb:SetSize(14, 16); thumb:SetColorTexture(0.65, 0.45, 1.0, 1); slider:SetThumbTexture(thumb)
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / step + 0.5) * step
        valText:SetText(formatFn(value))
        if VRKMageDB and key and not holder.suppress then
            VRKMageDB[key] = value
            if postFn then postFn(value) end
        end
    end)
    holder.SetValueSafe = function(_, v)
        holder.suppress = true
        slider:SetValue(v)
        valText:SetText(formatFn(v))
        holder.suppress = false
    end
    return holder
end

local function CreateCycleButton(parent, width, getter, cycler, formatter, postFn)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(width, 22)
    btn:SetScript("OnClick", function()
        local nxt = cycler(getter())
        if postFn then postFn(nxt) end
        Options:Refresh()
    end)
    btn.RefreshLabel = function(selfBtn)
        selfBtn:SetText(formatter(getter()))
    end
    return btn
end

function Options:SelectTab(idx)
    self.activeTab = idx
    for i = 1, #self.pages do
        local active = (i == idx)
        self.pages[i]:SetShown(active)
        self.tabButtons[i]:SetBackdropColor(active and 0.32 or 0.10, active and 0.20 or 0.08, active and 0.58 or 0.17, active and 0.98 or 0.85)
        self.tabButtons[i]:SetBackdropBorderColor(active and 0.75 or 0.35, active and 0.55 or 0.30, active and 1.0 or 0.52, active and 1.0 or 0.70)
        self.tabButtons[i].label:SetTextColor(active and 1.0 or 0.72, active and 0.95 or 0.74, active and 1.0 or 0.84)
    end
end

local function AddGridCheckboxes(parent, defs, startY, allCheckboxes)
    local colX = { 10, 238 }
    local y = startY
    for i = 1, #defs do
        local d = defs[i]
        local col = ((i - 1) % 2) + 1
        local row = math.floor((i - 1) / 2)
        local cb = CreateCheckbox(parent, d[1], d[2], d[3], d[4])
        cb:SetPoint("TOPLEFT", parent, "TOPLEFT", colX[col], y - row * 24)
        allCheckboxes[#allCheckboxes + 1] = cb
    end
    return y - (math.ceil(#defs / 2) * 24) - 8
end

function Options:Init()
    if self.frame then return end

    local f = CreateFrame("Frame", "VRKMageOptionsFrame", UIParent, "BackdropTemplate")
    f:SetSize(530, 500)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if UISpecialFrames then
        local exists = false
        for i = 1, #UISpecialFrames do if UISpecialFrames[i] == "VRKMageOptionsFrame" then exists = true; break end end
        if not exists then table.insert(UISpecialFrames, "VRKMageOptionsFrame") end
    end
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    f:SetBackdropColor(0.06, 0.05, 0.11, 0.97); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.95)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12); title:SetText("|cff69ccf0VRK|r |cffff80ffMage|r |cff888888v" .. NS.GetAddonVersion() .. "|r")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -4, -4)

    -- #145 Search filter box
    local search = CreateFrame("EditBox", nil, f, "BackdropTemplate")
    search:SetSize(150, 20); search:SetPoint("TOPRIGHT", -38, -12); search:SetAutoFocus(false)
    search:SetFontObject(GameFontHighlightSmall); search:SetTextInsets(6, 6, 2, 2)
    search:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    search:SetBackdropColor(0.04, 0.04, 0.08, 0.9); search:SetBackdropBorderColor(0.45, 0.35, 0.72, 0.8)
    local sHint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sHint:SetPoint("LEFT", 6, 0); sHint:SetText("Search...")
    search:SetScript("OnEscapePressed", function(sb) sb:ClearFocus() end)
    self.allCheckboxes = {}
    self.allSliders = {}
    self.cycleButtons = {}

    search:SetScript("OnTextChanged", function(sb)
        local q = string.lower(sb:GetText() or "")
        sHint:SetShown(q == "")
        for i = 1, #self.allCheckboxes do
            local cb = self.allCheckboxes[i]
            local match = (q == "") or (string.find(cb.searchText, q, 1, true) ~= nil)
            cb:SetAlpha(match and 1.0 or 0.22)
        end
    end)

    -- Spec Profile Switcher
    local btnSpec = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnSpec:SetSize(498, 22); btnSpec:SetPoint("TOPLEFT", 16, -38)
    btnSpec:SetScript("OnClick", function()
        local cur = VRKMageDB.specOverride or "AUTO"
        VRKMageDB.specOverride = (cur == "AUTO" and "ARCANE") or (cur == "ARCANE" and "FIRE") or (cur == "FIRE" and "FROST") or "AUTO"
        if NS.Core then NS.Core:OnSpecChanged(false) end
        Options:Refresh()
    end)
    self.btnSpec = btnSpec

    -- 7 Tabs
    local tabNames = { "Procs", "Rotation", "HUD & Bars", "Alerts", "Gear & BiS", "Group/PvP", "v6 Suite" }
    self.tabButtons, self.pages, self.scrollContents = {}, {}, {}
    local tabW = 67
    for i, tName in ipairs(tabNames) do
        local tb = CreateFrame("Button", nil, f, "BackdropTemplate")
        tb:SetSize(tabW, 24); tb:SetPoint("TOPLEFT", 16 + (i - 1) * (tabW + 4.8), -66)
        tb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        local lbl = tb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); lbl:SetPoint("CENTER"); lbl:SetText(tName); tb.label = lbl
        tb:SetScript("OnClick", function() Options:SelectTab(i) end)
        self.tabButtons[i] = tb

        local page = CreateFrame("Frame", nil, f, "BackdropTemplate")
        page:SetPoint("TOPLEFT", 16, -94); page:SetPoint("BOTTOMRIGHT", -16, 48)
        page:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        page:SetBackdropColor(0.08, 0.07, 0.14, 0.72); page:SetBackdropBorderColor(0.35, 0.28, 0.60, 0.75)

        local sf = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 4, -6); sf:SetPoint("BOTTOMRIGHT", -24, 6)
        local content = CreateFrame("Frame", nil, sf)
        content:SetSize(465, 1000)
        sf:SetScrollChild(content)

        page:Hide()
        self.pages[i] = page
        self.scrollContents[i] = content
    end

    -- TAB 1: Procs
    local c1 = self.scrollContents[1]
    local y = AddGridCheckboxes(c1, {
        { "Missile Barrage (AM!)",  "Urgent flash when AM is free & fast",       "procMissileBarrage" },
        { "Clearcasting Flash",     "Emerald calm glow on Clearcasting",         "procClearcasting" },
        { "Presence of Mind",       "Flash when PoM is active",                  "procPoM" },
        { "Fire / Frost Procs",     "Hot Streak, Heating Up, FoF, Brain Freeze", "procFireFrost" },
        { "Multi-Proc Side Icons",  "Show secondary overlapping procs",          "procMultiShow" },
        { "Screen-edge pulse",      "Vignette edge flash on major procs",        "screenPulse" },
        { "Screen flash combat only","Avoid screen flash when testing/OOC",      "screenFlashCombatOnly" },
    }, -10, self.allCheckboxes)
    local bStyle = CreateCycleButton(c1, 210,
        function() return VRKMageDB.flashStyle or "icon" end,
        function(v) return (v == "icon" and "arcs") or (v == "arcs" and "minimal") or "icon" end,
        function(v) return "Style: " .. ({ icon = "Icon + Text", arcs = "Spell Arcs", minimal = "Minimal (No Text)" })[v] end,
        function(v) VRKMageDB.flashStyle = v; ApplyAll() end)
    bStyle:SetPoint("TOPLEFT", 10, y - 4); self.cycleButtons[#self.cycleButtons + 1] = bStyle

    local bSound = CreateCycleButton(c1, 230,
        function() return VRKMageDB.soundKey or "arcane" end,
        function(cur)
            for i = 1, #NS.SOUNDS do if NS.SOUNDS[i].key == cur then return NS.SOUNDS[(i % #NS.SOUNDS) + 1].key end end
            return "arcane"
        end,
        function(cur)
            for i = 1, #NS.SOUNDS do if NS.SOUNDS[i].key == cur then return "Sound: " .. NS.SOUNDS[i].label end end
            return "Sound: Arcane"
        end,
        function(v) VRKMageDB.soundKey = v; NS.PlaySoundKey(v) end)
    bSound:SetPoint("LEFT", bStyle, "RIGHT", 12, 0); self.cycleButtons[#self.cycleButtons + 1] = bSound

    -- TAB 2: Rotation
    local c2 = self.scrollContents[2]
    y = AddGridCheckboxes(c2, {
        { "Rotation (NOW + NEXT)",  "Enable smart rotation advisor",             "showRotation", ApplyAll },
        { "Rotation combat-only",   "Hide rotation out of combat",               "combatOnlyRot", ApplyAll },
        { "Auto-AoE Mode",          "Auto switch ST->AoE on pack size",          "rotAutoAoE", ApplyAll },
        { "3-Icon Queue (+THEN)",   "Show 3rd predicted GCD icon",               "rotShowThird", ApplyAll },
        { "Downrank Tips (R1)",     "Suggest R1 Blizzard/AE/FB when low mana",   "rotDownrankTips" },
        { "Hold DPS on CC Target",  "Stop suggesting casts on sheep/sap target", "rotHoldOnCC" },
        { "Post-Combat Coach",      "Log fight summary & proc usage",            "rotCoach" },
        { "Spell History Strip",    "Last 4 casts strip",                        "showHistoryStrip", ApplyAll },
    }, -10, self.allCheckboxes)
    local sCon = CreateCleanSlider(c2, "Conserve Max Arcane Blast Stacks", 1, 4, 1, function(v) return string.format("%d stacks", v) end, "rotConserveStacks", ApplyAll)
    sCon:SetPoint("TOPLEFT", 10, y - 6); self.allSliders[#self.allSliders + 1] = sCon
    local sAoE = CreateCleanSlider(c2, "Auto-AoE Enemy Threshold", 2, 6, 1, function(v) return string.format("%d+ mobs", v) end, "rotAoEThreshold")
    sAoE:SetPoint("TOPLEFT", 10, y - 52); self.allSliders[#self.allSliders + 1] = sAoE

    -- TAB 3: HUD & Bars
    local c3 = self.scrollContents[3]
    y = AddGridCheckboxes(c3, {
        { "Spec Resource HUD",      "AB stacks / Heating Up / FoF pips",         "showArcaneBlast", ApplyAll },
        { "5SR & 2s Mana Ticker",   "Five-Second Rule + regen spark bar",        "show5SRBar", ApplyAll },
        { "Anti-Clip Channel Bar",  "AM / Evocation / Blizzard safe-zone",       "showChannelBar", ApplyAll },
        { "Multi-Bar Burst Trackers","AP / Combust / IV / PI / Lust / Trinkets", "showBurstBar", ApplyAll },
        { "Mini Player Castbar",    "Compact castbar with pre-queue safe zone",  "showCastBar", ApplyAll },
        { "Core Cooldown Strip",    "Major Mage cooldown icons",                 "showCooldownStrip", ApplyAll },
        { "CD strip combat-only",   "Hide CD strip OOC",                         "combatOnlyCD", ApplyAll },
        { "Extra Utility CDs",      "Add Nova, CoC, Fire Blast, Wards, Spellsteal","cdShowExtra", ApplyAll },
        { "Item & Trinket CDs",     "Gem, Mana Pot, HS, Sapper, LIP, T13/T14",   "cdShowItems", ApplyAll },
        { "Racial Cooldowns",       "Auto-track racial CDs if known",            "cdShowRacials", ApplyAll },
        { "Ready Flash + Chime",    "Flash border when major CDs return",        "cdReadyFlash" },
        { "CD Icon-Only Mode",      "Hide CD strip border & background",         "cdIconOnly", ApplyAll },
        { "Sort Ready CDs First",   "Put ready abilities on the left",           "cdSortReadyFirst" },
        { "Teleport & Portal Bar",  "Collapsible portal bar + runes + Hearth",   "showPortalBar", ApplyAll },
        { "Portal Auto-Collapse",   "Collapse flyout after clicking",            "portalAutoCollapse" },
        { "Live Range Badge",       "Shows target distance tier below rotation", "showRangeBadge", ApplyAll },
        { "Pull Timer Bar",         "DBM / BigWigs / /vrkmage pull countdown",   "showPullBar", ApplyAll },
        { "Frost Nova Root Bar",    "Independent Nova root duration tracker",    "showNovaBar", ApplyAll },
        { "Comprehend Scroll Btn",  "WoW Forever scroll deciphering button",     "showScrollBtn", ApplyAll },
        { "OOC Auto-Fade (35%)",    "Smoothly fade HUD when out of combat",      "oocFade", ApplyAll },
    }, -10, self.allCheckboxes)
    local bCDLay = CreateCycleButton(c3, 145,
        function() return VRKMageDB.cdLayout or "horizontal" end,
        function(v) return (v == "horizontal" and "vertical") or (v == "vertical" and "grid") or "horizontal" end,
        function(v) return "CD: " .. v end,
        function(v) VRKMageDB.cdLayout = v; ApplyAll() end)
    bCDLay:SetPoint("TOPLEFT", 10, y - 4); self.cycleButtons[#self.cycleButtons + 1] = bCDLay

    local bPLay = CreateCycleButton(c3, 145,
        function() return VRKMageDB.portalLayout or "vertical" end,
        function(v) return (v == "vertical" and "horizontal") or (v == "horizontal" and "grid") or "vertical" end,
        function(v) return "Portals: " .. v end,
        function(v) VRKMageDB.portalLayout = v; if NS.PortalBar then NS.PortalBar:Rebuild() end end)
    bPLay:SetPoint("LEFT", bCDLay, "RIGHT", 8, 0); self.cycleButtons[#self.cycleButtons + 1] = bPLay

    local bScMode = CreateCycleButton(c3, 145,
        function() return VRKMageDB.scrollShowMode or "scrolls" end,
        function(v) return (v == "scrolls" and "cities") or (v == "cities" and "always") or "scrolls" end,
        function(v) return "Scrolls: " .. v end,
        function(v) VRKMageDB.scrollShowMode = v; if NS.ScrollHelper then NS.ScrollHelper:Refresh() end end)
    bScMode:SetPoint("LEFT", bPLay, "RIGHT", 8, 0); self.cycleButtons[#self.cycleButtons + 1] = bScMode

    -- TAB 4: Alerts
    local c4 = self.scrollContents[4]
    y = AddGridCheckboxes(c4, {
        { "Missing Armor / Int",    "Buff checks & <3m expiring alerts",         "alertBuffs" },
        { "Low Mana / Gem / Evo",   "Alert on low mana threshold in combat",     "alertMana" },
        { "Counterspell Interrupt", "Kick alert for target & focus casts",       "alertInterrupt" },
        { "Ice Block / Slow Fall",  "Survival defensives & Cold Snap combo",     "alertDefensives" },
        { "Polymorph Timer/Break",  "Sheep bar + early break warning",           "alertPoly" },
        { "Decurse Alert",          "Warn when you have a Curse",                "alertDecurse" },
        { "Wand Finish (<15%)",     "Save mana on dying trash",                  "alertWand" },
        { "Full Mana Drink Chime",  "Ping when mana reaches 98% drinking",       "alertDrinkDone" },
        { "OOC Gem/Water/Reagent",  "Durability, wand, gem, water, reagent tips","alertOOC" },
        { "Party 'water' Toast",    "Filtered water/food request notifications", "alertPartyWater" },
        { "Threat / Aggro Danger",  "Warn at high aggro in party/raid",          "alertThreat" },
        { "Healer Low Mana",        "Warn when group healer is <22% mana",       "alertHealerMana" },
        { "Tank Pull Grace",        "Wait 2.5s before AoE until tank aggro",     "alertTankPullGrace" },
        { "Boss Final Burn (<20%)", "Spend all CDs once-per-boss alert",         "alertBossFinalBurn" },
        { "Weapon Oil Reminder",    "Wizard/Mana oil OOC in group",              "alertOilReminder" },
        { "Underwater Drown Guard", "Warn below 20% breath remaining",           "alertDrown" },
        { "Dazed Alert",            "Remind Blink/Frost Nova when dazed",        "alertDazed" },
        { "Low HP Heartbeat",       "Audio warning under 25% HP",                "alertHeartbeat" },
    }, -10, self.allCheckboxes)
    local sMana = CreateCleanSlider(c4, "Low Mana Alert Threshold", 10, 60, 5, function(v) return string.format("%d%%", v) end, "lowManaPct")
    sMana:SetPoint("TOPLEFT", 10, y - 6); self.allSliders[#self.allSliders + 1] = sMana

    -- TAB 5: Gear & BiS
    local c5 = self.scrollContents[5]
    y = AddGridCheckboxes(c5, {
        { "Gear Tooltips & Arrows", "Upgrade scores & bag arrows",               "gearTooltips", ApplyAll },
        { "Dungeon NEED Banner",    "Loot roll upgrade & unique guard",          "gearLootRoll", ApplyAll },
        { "Upgrade Loot Popup",     "1-click Equip popup on upgrade drop",       "gearPopup" },
        { "Off-Spec Hints & Arrows","Purple arrow & tooltip for other specs",    "gearOffSpec", ApplyAll },
        { "Merchant Upgrade Arrows","Green arrow on vendor gear upgrades",       "gearMerchantArrows" },
        { "Character Sheet Score",  "Total VRK score on PaperDoll frame",        "gearCharScore" },
        { "Ignore Enchants Compare","Skip enchant green line when scoring",      "gearIgnoreEnchants", ApplyAll },
    }, -10, self.allCheckboxes)
    local bTestGear = CreateFrame("Button", nil, c5, "UIPanelButtonTemplate")
    bTestGear:SetSize(210, 24); bTestGear:SetPoint("TOPLEFT", 10, y - 6); bTestGear:SetText("Test Gear Upgrade Popup")
    bTestGear:SetScript("OnClick", function() if NS.GearAdvisor then NS.GearAdvisor:ShowTestPopup() end end)
    local bGearAud = CreateFrame("Button", nil, c5, "UIPanelButtonTemplate")
    bGearAud:SetSize(210, 24); bGearAud:SetPoint("LEFT", bTestGear, "RIGHT", 12, 0); bGearAud:SetText("Run Gear & Hit Audit")
    bGearAud:SetScript("OnClick", function() if NS.GearAdvisor then NS.GearAdvisor:PrintGearAudit() end end)

    local bWish = CreateFrame("Button", nil, c5, "UIPanelButtonTemplate")
    bWish:SetSize(210, 24); bWish:SetPoint("TOPLEFT", bTestGear, "BOTTOMLEFT", 0, -8); bWish:SetText("Print Wishlist / BiS")
    bWish:SetScript("OnClick", function() if NS.GearAdvisor then NS.GearAdvisor:PrintWishlist() end end)
    local bCons = CreateFrame("Button", nil, c5, "UIPanelButtonTemplate")
    bCons:SetSize(210, 24); bCons:SetPoint("LEFT", bWish, "RIGHT", 12, 0); bCons:SetText("Consumables Audit")
    bCons:SetScript("OnClick", function() if NS.GearAdvisor then NS.GearAdvisor:PrintConsumablesAudit() end end)

    -- TAB 6: Group / PvP / Layout
    local c6 = self.scrollContents[6]
    y = AddGridCheckboxes(c6, {
        { "Party/Raid Decurse Bar", "1-click Remove Lesser Curse bar",           "showDecurseBar", ApplyAll },
        { "Raid Mode (8 slots)",    "Expand decurse bar to 8 slots in raid",     "decurseRaidMode", ApplyAll },
        { "Announce Interrupts",    "Chat announce real Counterspell kicks",     "announceKick" },
        { "Announce Sheep Target",  "Chat announce sheep mark on pull",          "announceSheep" },
        { "Announce Portals",       "Chat announce when opening a portal",       "announcePortal" },
        { "Enemy Buff/Spellsteal",  "Immune/Reflect/Ground & Spellsteal alerts", "alertEnemyBuffs" },
        { "Ready Check Audit",      "Audit buffs, gem, mana, reagents, party AI","alertReadyAudit" },
        { "Auto-Accept Summon",     "Accept summon OOC automatically",           "autoAcceptSummon" },
        { "Filter Error Spam",      "Hide 'spell not ready yet' spam",           "filterErrors" },
        { "Auto-Quest (Shift off)", "Fast accept & single-reward turn-in",       "autoQuest" },
        { "Auto-Buy Reagents",      "Refill runes/powder/feathers at vendor",    "autoBuyReagents" },
        { "Auto-Repair at Vendor",  "Auto-repair gear (guild fallback)",         "autoRepair" },
        { "Per-Spec HUD Profiles",  "Separate frame positions per spec",         "useSpecProfiles" },
        { "Show Minimap Button",    "Toggle minimap launcher icon",              "showMinimapBtn", ApplyAll },
        { "Square Minimap Mode",    "Clamp icon to square minimap edge",         "minimapSquare", ApplyAll },
        { "Hide Minimap in Combat", "Hide icon while in combat",                 "minimapHideCombat", ApplyAll },
    }, -10, self.allCheckboxes)
    local sScale = CreateCleanSlider(c6, "Global UI Scale", 0.6, 2.0, 0.1, function(v) return string.format("%.1fx", v) end, "scale", ApplyAll)
    sScale:SetPoint("TOPLEFT", 10, y - 4); self.allSliders[#self.allSliders + 1] = sScale

    local bL1 = CreateFrame("Button", nil, c6, "UIPanelButtonTemplate"); bL1:SetSize(140, 24); bL1:SetPoint("TOPLEFT", 10, y - 48); bL1:SetText("Center HUD")
    bL1:SetScript("OnClick", function() if NS.QoL then NS.QoL:ApplyLayoutPreset("center") end end)
    local bL2 = CreateFrame("Button", nil, c6, "UIPanelButtonTemplate"); bL2:SetSize(140, 24); bL2:SetPoint("LEFT", bL1, "RIGHT", 10, 0); bL2:SetText("Compact HUD")
    bL2:SetScript("OnClick", function() if NS.QoL then NS.QoL:ApplyLayoutPreset("compact") end end)
    local bL3 = CreateFrame("Button", nil, c6, "UIPanelButtonTemplate"); bL3:SetSize(140, 24); bL3:SetPoint("LEFT", bL2, "RIGHT", 10, 0); bL3:SetText("High HUD")
    bL3:SetScript("OnClick", function() if NS.QoL then NS.QoL:ApplyLayoutPreset("high") end end)

    local bMac = CreateFrame("Button", nil, c6, "UIPanelButtonTemplate"); bMac:SetSize(140, 24); bMac:SetPoint("TOPLEFT", bL1, "BOTTOMLEFT", 0, -8); bMac:SetText("Create Macros")
    bMac:SetScript("OnClick", function() if NS.QoL then NS.QoL:GenerateRecommendedMacros(false) end end)
    local bSet = CreateFrame("Button", nil, c6, "UIPanelButtonTemplate"); bSet:SetSize(140, 24); bSet:SetPoint("LEFT", bMac, "RIGHT", 10, 0); bSet:SetText("Save Spec Set")
    bSet:SetScript("OnClick", function() if NS.QoL then NS.QoL:SaveSpecGearSet() end end)
    local bExp = CreateFrame("Button", nil, c6, "UIPanelButtonTemplate"); bExp:SetSize(140, 24); bExp:SetPoint("LEFT", bSet, "RIGHT", 10, 0); bExp:SetText("Export / Import")
    bExp:SetScript("OnClick", function() if NS.QoL then NS.QoL:OpenProfileExportModal() end end)

    -- TAB 7: v6 Suite (#151-#600)
    local c7 = self.scrollContents[7]
    y = AddGridCheckboxes(c7, {
        { "Mana Sparkline Graph",   "30s live mana% & regen/sec bar",          "showManaGraph", ApplyAll },
        { "Target Castbar",         "Interruptible/critical color castbar",      "showTargetCastBar", ApplyAll },
        { "Focus Castbar",          "Compact focus target castbar",              "showFocusCastBar", ApplyAll },
        { "GCD Sweep Bar",          "Thin GCD timer below Rotation frame",       "showGCDBar", ApplyAll },
        { "Cursor Ring",            "Mana% ring following mouse cursor",         "showCursorRing", ApplyAll },
        { "Thin Player HP/MP Bars", "Compact bars under Rotation frame",         "showPlayerThinBars", ApplyAll },
        { "CD Ready Popup",         "Floating icon flash when major CD returns", "showCDReadyPopup" },
        { "XP/hr Mini Widget",      "Live leveling XP/hour counter",             "showXPWidget" },
        { "VRK Mini Dock",          "Floating 4-button quick bar",               "showMiniDock", ApplyAll },
        { "Native Action Bar Glow", "Highlight Blizzard button for NOW spell",   "rotNativeGlow" },
        { "TTS Critical Alerts",    "Spoken alerts via C_VoiceChat",             "enableTTS" },
        { "Auto-Thank Trade Tips",  "Whisper thanks after gold tip trade",       "autoThankTip" },
        { "Shop Auto-Reply 'port?'","Reply to portal whispers automatically",    "autoReplyPort" },
        { "Shop Auto-Invite",       "Invite players whispering 'inv port' OOC",  "autoInvitePort" },
        { "Party Mana Mini-Bar",    "Compact bar showing party mana users",      "showPartyMana", ApplyAll },
        { "Hardcore-Safe Mode",     "Conservative HP < 45% defensive warnings",  "hardcoreSafeMode" },
        { "Combat Intel Micro-Bar", "TTK/Phase/Plates/Range/Kick bar (v6.7)",    "showCombatIntelBar", ApplyAll },
        { "Intel Execute Alerts",   "Execute <20% and debuff refresh toasts",    "alertIntel" },
        { "Quiet Raid Mode",        "Suppress non-critical toasts (v6.7)",       "quietRaidMode" },
        { "Mute Audio Alerts",      "Silence VRK_Mage sound effects (v6.7)",     "muted" },
        { "Auto Water Whisper",     "Polite reply to water/food whispers",       "autoWaterReply" },
        { "Friend/Guild Auto-Inv",  "Accept group invites OOC from friends",     "autoAcceptFriendInvite" },
        { "Arcane Mode Pill (v6.8)","AUTO/BURN/CONS/TRASH clickable pill",      "showArcaneModePill", ApplyAll },
        { "Arcane Tips & Warnings", "Hardcast-AM / queue / double-proc hints",   "alertArcaneTips" },
        { "PoM Hold for Movement",  "Suggest banking PoM for run phases",        "pomHoldForMove" },
        { "OOC Conjure Gem Strip",  "Show reminder when you have 0 Mana Gems",   "showGemReminder", ApplyAll },
        { "Net Mana/sec Bar (v6.8)","Bidirectional gain/drain MPS spark bar",    "showNetMPSBar", ApplyAll },
        { "Radial AB Ring (v6.8)",  "4-segment Arcane Blast radial indicator",   "showArcaneRing", ApplyAll },
        { "Split AB/MB Dual Bar",   "Minimal side-by-side AB/MB bar (v6.8)",     "showSplitABMB", ApplyAll },
        { "Scorch 5/5 Bar (v6.9)",  "Improved Scorch & Ignite timer bar",        "showScorchBar", ApplyAll },
        { "Fire Mode Pill (v6.9)",  "BOSS/AOE/PYRO/SAVE clickable pill",         "showFireModePill", ApplyAll },
        { "Split Scorch/Pyro Bar",  "Minimal side-by-side Scorch/Pyro bar",      "showSplitFire", ApplyAll },
        { "Fire Tips & Warnings",   "Hardcast-Pyro / Hot-Hand / Scorch save",    "alertFireTips" },
        { "WC 5/5 Bar (v7.0)",      "Winter's Chill & Root timer bar",           "showWCBar", ApplyAll },
        { "Frost Mode Pill (v7.0)", "ST/FARM/PVP/SAVE clickable pill",           "showFrostModePill", ApplyAll },
        { "Split WC/FoF Dual Bar",  "Minimal side-by-side WC/FoF bar",           "showSplitFrost", ApplyAll },
        { "Frost Tips & Warnings",  "Unshattered Lance / Ice Barrier alerts",    "alertFrostTips" },
    }, -10, self.allCheckboxes)

    local bTheme = CreateCycleButton(c7, 140,
        function() return VRKMageDB.hudTheme or "auto" end,
        function(v)
            local order = { "auto", "arcane", "fire", "frost", "gold", "stealth", "cb_deut", "cb_prot", "cb_trit" }
            for i = 1, #order do if order[i] == v then return order[(i % #order) + 1] end end
            return "auto"
        end,
        function(v) return "Theme: " .. v end,
        function(v) VRKMageDB.hudTheme = v; ApplyAll() end)
    bTheme:SetPoint("TOPLEFT", 10, y - 4); self.cycleButtons[#self.cycleButtons + 1] = bTheme

    local bTex = CreateCycleButton(c7, 140,
        function() return VRKMageDB.barTexture or "flat" end,
        function(v) return (v == "flat" and "smooth") or (v == "smooth" and "raid") or "flat" end,
        function(v) return "Tex: " .. v end,
        function(v) VRKMageDB.barTexture = v; ApplyAll() end)
    bTex:SetPoint("LEFT", bTheme, "RIGHT", 10, 0); self.cycleButtons[#self.cycleButtons + 1] = bTex

    local bFont = CreateCycleButton(c7, 140,
        function() return VRKMageDB.hudFont or "friz" end,
        function(v) return (v == "friz" and "arial") or (v == "arial" and "morpheus") or (v == "morpheus" and "skurri") or "friz" end,
        function(v) return "Font: " .. v end,
        function(v) VRKMageDB.hudFont = v; ApplyAll() end)
    bFont:SetPoint("LEFT", bTex, "RIGHT", 10, 0); self.cycleButtons[#self.cycleButtons + 1] = bFont

    local bPrev = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bPrev:SetSize(140, 24); bPrev:SetPoint("TOPLEFT", bTheme, "BOTTOMLEFT", 0, -10); bPrev:SetText("Preview All Bars")
    bPrev:SetScript("OnClick", function() if NS.HUDPolish then NS.HUDPolish:PreviewAll() end end)
    local bMast = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bMast:SetSize(140, 24); bMast:SetPoint("LEFT", bPrev, "RIGHT", 10, 0); bMast:SetText("Spec Mastery")
    bMast:SetScript("OnClick", function() if NS.SpecMastery then NS.SpecMastery:PrintReport() end end)
    local bShop = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bShop:SetSize(140, 24); bShop:SetPoint("LEFT", bMast, "RIGHT", 10, 0); bShop:SetText("Raid Shoplist")
    bShop:SetScript("OnClick", function() if NS.ManaEconomy then NS.ManaEconomy:PrintShoppingList() end end)

    local bPerf = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bPerf:SetSize(140, 24); bPerf:SetPoint("TOPLEFT", bPrev, "BOTTOMLEFT", 0, -8); bPerf:SetText("Perf & Secret Audit")
    bPerf:SetScript("OnClick", function() if NS.Engine then NS.Engine:PrintPerf(); NS.Engine:PrintSecretAudit() end end)
    local bKeys = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bKeys:SetSize(140, 24); bKeys:SetPoint("LEFT", bPerf, "RIGHT", 10, 0); bKeys:SetText("Keys & Attune")
    bKeys:SetScript("OnClick", function() if NS.EconomyAndTravel then NS.EconomyAndTravel:PrintKeys(); NS.EconomyAndTravel:PrintAttunements() end end)
    local bSelf = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bSelf:SetSize(140, 24); bSelf:SetPoint("LEFT", bKeys, "RIGHT", 10, 0); bSelf:SetText("Run Self-Test")
    bSelf:SetScript("OnClick", function() if NS.Core then NS.Core:RunSelfTest() end end)

    local bWU = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bWU:SetSize(140, 24); bWU:SetPoint("TOPLEFT", bPerf, "BOTTOMLEFT", 0, -8); bWU:SetText("Weights Editor")
    bWU:SetScript("OnClick", function() if NS.ExtrasUI then NS.ExtrasUI:OpenWeightsEditor() end end)
    local bWL = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bWL:SetSize(140, 24); bWL:SetPoint("LEFT", bWU, "RIGHT", 10, 0); bWL:SetText("Wishlist Editor")
    bWL:SetScript("OnClick", function() if NS.ExtrasUI then NS.ExtrasUI:OpenWishlistEditor() end end)
    local bTrU = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bTrU:SetSize(140, 24); bTrU:SetPoint("LEFT", bWL, "RIGHT", 10, 0); bTrU:SetText("Triggers Editor")
    bTrU:SetScript("OnClick", function() if NS.ExtrasUI then NS.ExtrasUI:OpenTriggerEditor() end end)

    local bNdg = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bNdg:SetSize(140, 24); bNdg:SetPoint("TOPLEFT", bWU, "BOTTOMLEFT", 0, -8); bNdg:SetText("Nudge Pad (±1px)")
    bNdg:SetScript("OnClick", function() if NS.ExtrasUI then NS.ExtrasUI:OpenNudgePad() end end)
    local bShp = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bShp:SetSize(140, 24); bShp:SetPoint("LEFT", bNdg, "RIGHT", 10, 0); bShp:SetText("Portal Shop Queue")
    bShp:SetScript("OnClick", function() if NS.ExtrasUI then NS.ExtrasUI:OpenPortalShop() end end)
    local bBk = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bBk:SetSize(140, 24); bBk:SetPoint("LEFT", bShp, "RIGHT", 10, 0); bBk:SetText("Profile Backups")
    bBk:SetScript("OnClick", function() if NS.ExtrasUI then NS.ExtrasUI:PrintBackups() end end)

    local bInt = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bInt:SetSize(140, 24); bInt:SetPoint("TOPLEFT", bNdg, "BOTTOMLEFT", 0, -8); bInt:SetText("Combat Intel")
    bInt:SetScript("OnClick", function() if NS.CombatIntelPlus then NS.CombatIntelPlus:PrintIntel() end end)
    local bPrp = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bPrp:SetSize(140, 24); bPrp:SetPoint("LEFT", bInt, "RIGHT", 10, 0); bPrp:SetText("Pre-Raid Prep %")
    bPrp:SetScript("OnClick", function() if NS.MacroAndPrepSuite then NS.MacroAndPrepSuite:PrintPrepScore() end end)
    local bSt = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bSt:SetSize(140, 24); bSt:SetPoint("LEFT", bPrp, "RIGHT", 10, 0); bSt:SetText("Session Stats")
    bSt:SetScript("OnClick", function() if NS.SessionAnalytics then NS.SessionAnalytics:PrintStats() end end)

    local bCh = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bCh:SetSize(140, 24); bCh:SetPoint("TOPLEFT", bInt, "BOTTOMLEFT", 0, -8); bCh:SetText("v6.7 Changelog")
    bCh:SetScript("OnClick", function() if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:OpenChangelog() end end)
    local bCm = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bCm:SetSize(140, 24); bCm:SetPoint("LEFT", bCh, "RIGHT", 10, 0); bCm:SetText("All Commands")
    bCm:SetScript("OnClick", function() if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:OpenCmdBrowser() end end)
    local b67 = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); b67:SetSize(140, 24); b67:SetPoint("LEFT", bCm, "RIGHT", 10, 0); b67:SetText("v6.7 Self-Test")
    b67:SetScript("OnClick", function() if NS.UXPolishAndDevSuite then NS.UXPolishAndDevSuite:RunV67SelfTest() end end)

    local bArc = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bArc:SetSize(140, 24); bArc:SetPoint("TOPLEFT", bCh, "BOTTOMLEFT", 0, -8); bArc:SetText("Arcane Dashboard")
    bArc:SetScript("OnClick", function() if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:OpenDashboard() end end)
    local bAOp = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bAOp:SetSize(140, 24); bAOp:SetPoint("LEFT", bArc, "RIGHT", 10, 0); bAOp:SetText("Arcane Opener")
    bAOp:SetScript("OnClick", function() if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:PrintOpenerScript() end end)
    local bACk = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bACk:SetSize(140, 24); bACk:SetPoint("LEFT", bAOp, "RIGHT", 10, 0); bACk:SetText("Arcane v6.8 Test")
    bACk:SetScript("OnClick", function() if NS.ArcaneUtilityAndUI then NS.ArcaneUtilityAndUI:RunArcaneCheck() end end)

    local sBias = CreateCleanSlider(c7, "Arcane DPM <-> Burst Bias", 0, 100, 5, function(v) return string.format("%d/100", v) end, "arcaneBurstBias")
    sBias:SetPoint("TOPLEFT", bArc, "BOTTOMLEFT", 0, -14); self.allSliders[#self.allSliders + 1] = sBias

    local bFir = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bFir:SetSize(140, 24); bFir:SetPoint("TOPLEFT", sBias, "BOTTOMLEFT", 0, -10); bFir:SetText("Fire Dashboard")
    bFir:SetScript("OnClick", function() if NS.FireUtilityAndUI then NS.FireUtilityAndUI:OpenDashboard() end end)
    local bFOp = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bFOp:SetSize(140, 24); bFOp:SetPoint("LEFT", bFir, "RIGHT", 10, 0); bFOp:SetText("Fire Opener")
    bFOp:SetScript("OnClick", function() if NS.FireUtilityAndUI then NS.FireUtilityAndUI:PrintOpenerScript() end end)
    local bFCk = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bFCk:SetSize(140, 24); bFCk:SetPoint("LEFT", bFOp, "RIGHT", 10, 0); bFCk:SetText("Fire v6.9 Test")
    bFCk:SetScript("OnClick", function() if NS.FireUtilityAndUI then NS.FireUtilityAndUI:RunFireCheck() end end)

    local sFBias = CreateCleanSlider(c7, "Fire DPM <-> Burst Bias", 0, 100, 5, function(v) return string.format("%d/100", v) end, "fireBurstBias")
    sFBias:SetPoint("TOPLEFT", bFir, "BOTTOMLEFT", 0, -14); self.allSliders[#self.allSliders + 1] = sFBias

    local bFr = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bFr:SetSize(140, 24); bFr:SetPoint("TOPLEFT", sFBias, "BOTTOMLEFT", 0, -10); bFr:SetText("Frost Dashboard")
    bFr:SetScript("OnClick", function() if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:OpenDashboard() end end)
    local bFrO = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bFrO:SetSize(140, 24); bFrO:SetPoint("LEFT", bFr, "RIGHT", 10, 0); bFrO:SetText("Frost Opener")
    bFrO:SetScript("OnClick", function() if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:PrintOpenerScript() end end)
    local bTri = CreateFrame("Button", nil, c7, "UIPanelButtonTemplate"); bTri:SetSize(140, 24); bTri:SetPoint("LEFT", bFrO, "RIGHT", 10, 0); bTri:SetText("Trilogy Check")
    bTri:SetScript("OnClick", function() if NS.FrostUtilityAndUI then NS.FrostUtilityAndUI:RunTrilogyCheck() end end)

    local sFrBias = CreateCleanSlider(c7, "Frost DPM <-> Burst Bias", 0, 100, 5, function(v) return string.format("%d/100", v) end, "frostBurstBias")
    sFrBias:SetPoint("TOPLEFT", bFr, "BOTTOMLEFT", 0, -14); self.allSliders[#self.allSliders + 1] = sFrBias

    -- Always-Visible Footer
    local btnTest = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); btnTest:SetSize(156, 24); btnTest:SetPoint("BOTTOMLEFT", 16, 14); btnTest:SetText("Test Flash & Rotation")
    btnTest:SetScript("OnClick", function() NS.Procs.testEndTime = GetTime() + 6; if NS.Core then NS.Core:ScanAuras() end end)

    local btnLock = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); btnLock:SetSize(156, 24); btnLock:SetPoint("LEFT", btnTest, "RIGHT", 15, 0)
    btnLock:SetScript("OnClick", function()
        VRKMageDB.locked = not VRKMageDB.locked
        NS.Procs.testEndTime = (not VRKMageDB.locked) and (GetTime() + 20) or 0
        ApplyAll(); if NS.Core then NS.Core:ScanAuras() end; Options:Refresh()
    end)
    self.btnLock = btnLock

    -- #18 Reset Positions covers EVERY movable frame!
    local btnReset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); btnReset:SetSize(156, 24); btnReset:SetPoint("LEFT", btnLock, "RIGHT", 15, 0); btnReset:SetText("Reset All Positions")
    btnReset:SetScript("OnClick", function()
        for k, v in pairs(NS.DEFAULTS or {}) do
            if type(k) == "string" and string.match(k, "Pos$") or k == "pos" then
                VRKMageDB[k] = NS.DeepCopy(v)
            end
        end
        VRKMageDB.portalPos = nil
        VRKMageDB.minimapAngle = 215
        ApplyAll()
        NS.Print("All frame positions reset (including Nova, Pull, Burst, Castbar).")
    end)

    self:SelectTab(1)
    f:Hide()
    self.frame = f
end

function Options:Refresh()
    if not self.frame or not VRKMageDB then return end
    local cfg = VRKMageDB
    for i = 1, #self.allCheckboxes do
        local cb = self.allCheckboxes[i]
        if cb.cfgKey then cb:SetChecked(cfg[cb.cfgKey] == true) end
    end
    for i = 1, #self.allSliders do
        local sl = self.allSliders[i]
        if sl.cfgKey and cfg[sl.cfgKey] ~= nil then sl:SetValueSafe(cfg[sl.cfgKey]) end
    end
    for i = 1, #self.cycleButtons do
        self.cycleButtons[i]:RefreshLabel()
    end
    local ov = cfg.specOverride or "AUTO"
    local sm = NS.GetSpecMeta()
    self.btnSpec:SetText((ov == "AUTO" and "Spec Profile: Auto -> " or "Spec Profile: Forced ") .. sm.hex .. sm.name .. "|r (Click to switch)")
    self.btnLock:SetText(cfg.locked and "Unlock Frames" or "Lock Frames")
end

function Options:Toggle()
    if not self.frame then self:Init() end
    if self.frame:IsShown() then self.frame:Hide()
    else self:Refresh(); self.frame:Show() end
end
