local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- RaidEncountersV2.lua — VRK_Mage v7.2.0 (#1331–#1350)
-- Deep Dungeon & Raid Encounters (no CLEU, secret-safe)
-- #1331 MC Decurse Timer Card (/vrkmage mctimer)
-- #1332 BWL Chromaggus Breath Tracker (/vrkmage chroma)
-- #1333 ZG Jin'do / Hakkar Alert Helper
-- #1334 AQ40 Viscidus Frost-Hit Counter (/vrkmage viscidus)
-- #1335 Naxx Loatheb Consumable Sync (/vrkmage loatheb)
-- #1336 Naxx Sapphiron Ice Block Helper
-- #1337 BRD Arena / Emperor Checklist
-- #1338 UBRS Rend / Drakkisath Helper
-- #1339 Stratholme UD Speed-Run Splits (/vrkmage stratsplits)
-- #1340 Scholomance Boss Prep Cards
-- #1341 Dire Maul Tribute Buff Reminder
-- #1342 Trash Pack Pull Counter
-- #1343 Boss Attempts & Wipe Counter (/vrkmage wipes)
-- #1344 Dungeon Lockout Calendar View (/vrkmage raidreset)
-- #1345 Safe Polymorph Target Rememberer (AoE warn)
-- #1346 Healer Range Indicator
-- #1347 Tank Target Assist Indicator
-- #1348 Raid Consumable Snapshot per Boss Kill
-- #1349 Post-Boss Loot Note Recorder (/vrkmage lootnote)
-- #1350 Instance Re-Entry Safe Warning (<3m after death)
-- ============================================================
local RE = {}
NS.RaidEncountersV2 = RE

local mcWaveEnd = 0
local loathebEnd = 0
local viscidusHits = 0
local pullCount = 0
local stratStart = 0
local stratSplits = {}
local lastSheepMob = nil
local lastSheepExpire = 0
local lastDeathInZone = {}
local lastBossName = ""
local lastReEntryWarn = 0
local chromaVuln = "Unknown"
local chromaFrame = nil

local MC_BOSSES = { ["lucifron"] = 15, ["shazzrah"] = 20, ["gehennas"] = 30 }
local BOSS_CARDS = {
    ["jin'do the hexxer"]       = "ZG Jin'do: Remove Curse, kill healing/brainwash totems, AE skeletons!",
    ["hakkar"]                  = "ZG Hakkar: Watch MC target, Dampen/Decurse, Sheep mind-controlled allies!",
    ["sapphiron"]               = "Naxx Sapphiron: Ice Barrier / Frost Ward pre-air, Ice Block emergency!",
    ["emperor dagran thaurissan"] = "BRD Emperor: CS Priestess heals, Sheep/kite adds, Dampen Magic!",
    ["general drakkisath"]      = "UBRS Drakkisath: Fire Ward / GFPP, kite boss safely, don't pull aggro early!",
    ["rattlegore"]              = "Scholo Rattlegore: Max range, kite if aggro, Frost Nova when loose!",
    ["darkmaster gandling"]     = "Scholo Gandling: Save Ice Block/Blink for teleport rooms, Remove Curse!",
    ["baron rivendare"]         = "Strat Baron: AE skeletons, Frost Ward vs aura, kite adds!",
    ["hearthsinger forresten"]  = "Strat Split #1 recorded!",
    ["magistrate barthilas"]    = "Strat Split #2 recorded!",
    ["ramstein the gorger"]     = "Strat Split #3 recorded!",
}
local DM_TRIBUTES = { "slip'kik's savvy", "fengus' ferocity", "mol'dar's moxie" }
local CHROMA_SCHOOLS = { "Arcane", "Fire", "Frost", "Nature", "Shadow" }

local function SafeName(u)
    if not (UnitExists and UnitExists(u)) then return nil end
    local ok, n = pcall(UnitName, u)
    return ok and NS.Readable(n) or nil
end

-- #1331 MC Decurse Timer Card
function RE:StartMCDecurseTimer(boss)
    local dur = MC_BOSSES[string.lower(boss or "lucifron")] or 15
    mcWaveEnd = GetTime() + dur
    NS.Print(string.format("|cffbb66ff[MC Decurse #1331]|r Next curse wave in ~%ds (%s).", dur, boss or "Lucifron"))
end

-- #1332 BWL Chromaggus Breath/Vuln Tracker
function RE:OpenChromaggusTracker()
    if not chromaFrame then
        local f = CreateFrame("Frame", "VRKMageChromaFrame", UIParent, "BackdropTemplate")
        f:SetSize(250, 56); f:SetPoint("TOP", UIParent, "TOP", 0, -54)
        f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        f:SetBackdropColor(0.08, 0.04, 0.12, 0.92); f:SetBackdropBorderColor(0.85, 0.55, 1.0, 0.9)
        local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("TOP", 0, -6); f.lbl = lbl
        for i = 1, #CHROMA_SCHOOLS do
            local sc = CHROMA_SCHOOLS[i]
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(46, 20); b:SetPoint("BOTTOMLEFT", 6 + (i - 1) * 48, 8); b:SetText(string.sub(sc, 1, 4))
            b:SetScript("OnClick", function()
                chromaVuln = sc
                lbl:SetText("Chromaggus Vuln: |cff33ff99" .. sc .. "|r")
                NS.Print("|cffc084ff[Chromaggus #1332]|r Vulnerability -> " .. sc)
            end)
        end
        lbl:SetText("Chromaggus Vuln: " .. chromaVuln)
        local cls = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cls:SetSize(18, 18); cls:SetPoint("TOPRIGHT", -1, -1)
        chromaFrame = f
    end
    chromaFrame:SetShown(not chromaFrame:IsShown())
end

-- #1334 AQ40 Viscidus Frost-Hit Counter
function RE:OnSpellCast(spellLow)
    if type(spellLow) ~= "string" then return end
    local tn = string.lower(SafeName("target") or "")
    if string.find(tn, "viscidus", 1, true) then
        if string.find(spellLow, "frostbolt", 1, true) or spellLow == "shoot" then
            viscidusHits = viscidusHits + 1
            if viscidusHits % 10 == 0 then
                NS.Print("|cff44ddff[Viscidus #1334]|r Personal Frost hits this fight: " .. viscidusHits)
            end
        end
    end
    -- #1345 Safe Polymorph AoE Warning
    if lastSheepMob and GetTime() < lastSheepExpire then
        if string.find(spellLow, "arcane explosion", 1, true) or string.find(spellLow, "blizzard", 1, true)
            or string.find(spellLow, "flamestrike", 1, true) or string.find(spellLow, "blast wave", 1, true) then
            if NS.Alerts then NS.Alerts:ShowToast("|cffff6644WATCH SHEEP (" .. lastSheepMob .. ") BEFORE AoE!|r", 2.0) end
        end
    end
end

function RE:ResetViscidus()
    viscidusHits = 0
    NS.Print("|cff44ddff[Viscidus #1334]|r Frost-hit counter reset.")
end

-- #1335 Naxx Loatheb Consumable Sync
function RE:StartLoathebSync(sec)
    sec = tonumber(sec) or 120
    loathebEnd = GetTime() + sec
    NS.Print("|cffbb66ff[Loatheb #1335]|r Consumable CD timer started (" .. sec .. "s).")
end

-- #1345 Record last sheeped mob name
function RE:RecordSheepTarget(name)
    if type(name) == "string" and name ~= "" then
        lastSheepMob = name
        lastSheepExpire = GetTime() + 45
    end
end

-- #1333, #1336, #1337, #1338, #1339, #1340 Target Boss Cards & Splits
function RE:OnTargetChanged()
    local nm = SafeName("target")
    if not nm then return end
    local low = string.lower(nm)
    local card = BOSS_CARDS[low]
    if card and nm ~= lastBossName then
        lastBossName = nm
        NS.Print("|cffc084ff[Encounter Card]|r " .. card)
        if string.find(low, "forresten", 1, true) or string.find(low, "barthilas", 1, true)
            or string.find(low, "ramstein", 1, true) or string.find(low, "rivendare", 1, true) then
            if stratStart == 0 then stratStart = GetTime() end
            stratSplits[nm] = math.floor(GetTime() - stratStart)
        end
    end
    -- #1347 Tank Target Assist Indicator
    if IsInGroup and IsInGroup() then
        local okT, cls = pcall(UnitClass, "target")
        if okT and UnitExists("targettarget") and not UnitCanAttack("player", "target") then return end
        local isR = IsInRaid and IsInRaid()
        local pfx = isR and "raid" or "party"
        for i = 1, (isR and 40 or 4) do
            local u = pfx .. i
            if UnitExists(u) and UnitGroupRolesAssigned and NS.Readable(UnitGroupRolesAssigned(u)) == "TANK" then
                local tu = u .. "target"
                if UnitExists(tu) and UnitExists("target") and UnitIsUnit then
                    local okU, same = pcall(UnitIsUnit, tu, "target")
                    if okU and NS.Readable(same) == false and (not lastSheepMob or GetTime() >= lastSheepExpire) then
                        local tnm = SafeName(tu)
                        if tnm and NS.Alerts then
                            NS.Alerts:ShowToast("|cffffcc33[ASSIST TANK]|r -> " .. tnm, 1.5)
                        end
                    end
                end
                break
            end
        end
    end
end

-- #1339 Stratholme UD Speed-Run Splits
function RE:PrintStratSplits()
    NS.Print("|cff69ccf0=== Stratholme Splits (#1339) ===|r")
    local any = false
    for boss, sec in pairs(stratSplits) do
        any = true
        NS.Print(string.format("  %-26s %dm %02ds", boss, math.floor(sec / 60), sec % 60))
    end
    if not any then NS.Print("  No Stratholme boss splits recorded yet this session.") end
end

-- #1341 Dire Maul Tribute Buff Reminder
function RE:PrintDMTribute(buffs)
    buffs = buffs or (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
    local have = {}
    for i = 1, #DM_TRIBUTES do
        if buffs[DM_TRIBUTES[i]] then have[#have + 1] = DM_TRIBUTES[i] end
    end
    NS.Print(string.format("|cff33ff99[DM Tribute #1341]|r Active: %d/3 (%s)", #have, #have > 0 and table.concat(have, ", ") or "none"))
end

-- #1342 Pull counter & #1343 Boss Attempts/Wipe Counter + #1348 Consumable Snapshot
function RE:OnCombatStart()
    pullCount = pullCount + 1
end

function RE:OnCombatEnd()
    if lastBossName ~= "" and VRKMageDB then
        VRKMageDB.bossStats = VRKMageDB.bossStats or {}
        local st = VRKMageDB.bossStats[lastBossName] or { pulls = 0, wipes = 0 }
        st.pulls = st.pulls + 1
        VRKMageDB.bossStats[lastBossName] = st
        -- #1348 Save consumable snapshot
        local buffs = (NS.Core and NS.Core.GetCachedAuras and NS.Core:GetCachedAuras()) or {}
        local active = {}
        for _, k in ipairs({ "flask of supreme power", "greater arcane elixir", "elixir of greater firepower", "elixir of frost power", "blessing of wisdom" }) do
            if buffs[k] then active[#active + 1] = k end
        end
        st.lastCons = active
    end
end

function RE:OnPlayerDead()
    local z = NS.Readable(GetRealZoneText and GetRealZoneText()) or ""
    if z ~= "" then lastDeathInZone[z] = GetTime() end
    if lastBossName ~= "" and VRKMageDB then
        VRKMageDB.bossStats = VRKMageDB.bossStats or {}
        local st = VRKMageDB.bossStats[lastBossName] or { pulls = 0, wipes = 0 }
        st.wipes = st.wipes + 1
        VRKMageDB.bossStats[lastBossName] = st
    end
end

function RE:PrintWipeStats()
    local bs = (VRKMageDB and VRKMageDB.bossStats) or {}
    NS.Print(string.format("|cffc084ff=== Boss Stats (#1343) | Session Pulls: %d ===|r", pullCount))
    for k, v in pairs(bs) do
        NS.Print(string.format("  %-24s pulls:%d wipes:%d", k, v.pulls or 0, v.wipes or 0))
    end
end

-- #1344 Dungeon Lockout Calendar View
function RE:PrintRaidResets()
    NS.Print("|cff69ccf0=== Raid Reset Schedule (#1344) ===|r")
    if GetNumSavedInstances and GetSavedInstanceInfo then
        local ok, n = pcall(GetNumSavedInstances)
        n = ok and NS.Readable(n) or 0
        if type(n) == "number" and n > 0 then
            for i = 1, n do
                local okI, nm, _, reset = pcall(GetSavedInstanceInfo, i)
                if okI then
                    nm, reset = NS.Readable(nm), NS.Readable(reset)
                    local hrs = (type(reset) == "number") and math.floor(reset / 3600) or 0
                    NS.Print(string.format("  %-22s resets in ~%dh", tostring(nm or "?"), hrs))
                end
            end
            return
        end
    end
    NS.Print("  No saved raid lockouts (ZG/AQ20: 3d | Ony: 5d | MC/BWL/AQ40/Naxx: 7d).")
end

-- #1346 Healer Range Indicator
function RE:CheckHealerRange()
    if not (IsInGroup and IsInGroup() and InCombatLockdown and InCombatLockdown()) then return end
    local isR = IsInRaid and IsInRaid()
    local pfx = isR and "raid" or "party"
    for i = 1, (isR and 40 or 4) do
        local u = pfx .. i
        if UnitExists(u) and UnitGroupRolesAssigned and NS.Readable(UnitGroupRolesAssigned(u)) == "HEALER" then
            if UnitInRange then
                local ok, inR = pcall(UnitInRange, u)
                if ok and NS.Readable(inR) == false and NS.Alerts then
                    NS.Alerts:ShowToast("|cffffaa33[Healer Out of Range #1346]|r " .. tostring(SafeName(u) or u), 1.5)
                end
            end
            break
        end
    end
end

-- #1349 Post-Boss Loot Note Recorder
function RE:AddLootNote(note)
    if not VRKMageDB then return end
    if not note or note == "" then
        NS.Print("Usage: /vrkmage lootnote <text>")
        return
    end
    VRKMageDB.lootNotes = VRKMageDB.lootNotes or {}
    table.insert(VRKMageDB.lootNotes, 1, {
        boss = (lastBossName ~= "") and lastBossName or "General",
        note = note,
        t = date and date("%Y-%m-%d %H:%M") or "",
    })
    while #VRKMageDB.lootNotes > 40 do table.remove(VRKMageDB.lootNotes, 41) end
    NS.Print("|cff33ff99[Loot Note #1349]|r Saved for " .. ((lastBossName ~= "") and lastBossName or "General") .. ".")
end

-- #1350 Instance Re-Entry Safe Warning
function RE:OnZoneChanged()
    local z = NS.Readable(GetRealZoneText and GetRealZoneText()) or ""
    local tDeath = lastDeathInZone[z]
    local now = GetTime()
    if tDeath and (now - tDeath) <= 180 and (now - lastReEntryWarn) >= 30 then
        lastReEntryWarn = now
        NS.Print("|cffff6644[Re-Entry Guard #1350]|r Died here <3m ago — check Armor, AI, Mana & Gem before pulling!")
    end
end

function RE:OnSlowTick()
    local now = GetTime()
    if mcWaveEnd > 0 and now >= mcWaveEnd then
        mcWaveEnd = 0
        if NS.Alerts then NS.Alerts:ShowToast("|cffbb66ff[MC #1331] Curse wave due NOW!|r", 3) end
    end
    if loathebEnd > 0 and now >= loathebEnd then
        loathebEnd = 0
        if NS.Alerts then NS.Alerts:ShowToast("|cffbb66ff[Loatheb #1335] Consumable/SPP CD READY!|r", 3) end
    end
    self:CheckHealerRange()
end

function RE:Init()
    -- Wired through Core.lua
end
