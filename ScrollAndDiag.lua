local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- ScrollAndDiag.lua — VRK_Mage v6.4.0 Wave 1 (#601-#620, #699-#700)
-- Comprehend Scroll Codex, Sheep-Backfire & Study 1h Timer,
-- Comprehension Tier Bar, Bag Scroll Highlights, Safe-Zone Cue,
-- Taint/Monkey-Patch Detector, C_UnitAuras Probe, C_RestrictedActions
-- Telemetry, SecureActionButton Auditor, Alert Tester & Master /vrkmage diag
-- ============================================================
local SD = {}
NS.ScrollAndDiag = SD

local STUDY_CD = 3600
local TIERS = { 1, 15, 50, 175, 300 }
local LIGHT_FEATHER_ID = 17056

SD.lastScrollCastStart = 0
SD.lastScrollCastName = nil
SD.lastScrollSheepCounted = false

-- ============================================================
-- #604 Comprehension Skill & Tier Helper
-- ============================================================
function SD:GetComprehensionSkill()
    local cur, cap = 0, 0
    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        num = okN and NS.Readable(num) or 0
        if type(num) == "number" then
            for i = 1, num do
                local okS, name, isHeader, _, rank, _, _, maxRank = pcall(GetSkillLineInfo, i)
                if okS and NS.Readable(isHeader) ~= true then
                    name = NS.Readable(name)
                    if type(name) == "string" and string.find(string.lower(name), "comprehen", 1, true) then
                        cur = tonumber(NS.Readable(rank)) or 0
                        cap = tonumber(NS.Readable(maxRank)) or 0
                        break
                    end
                end
            end
        end
    end
    if cap <= 0 and UnitLevel then
        local okL, lvl = pcall(UnitLevel, "player")
        lvl = okL and NS.Readable(lvl) or nil
        if type(lvl) == "number" and lvl > 0 then cap = math.min(300, lvl * 5) end
    end
    local tierIdx, nextTier = 1, TIERS[#TIERS]
    for i = 1, #TIERS do
        if cur >= TIERS[i] then
            tierIdx = i
            nextTier = TIERS[i + 1] or 300
        end
    end
    return cur, cap, tierIdx, nextTier
end

-- ============================================================
-- #601 Codex & #602 Success / Sheep-Backfire Tracking
-- ============================================================
local function EnsureScrollDB()
    if not VRKMageDB then return nil, nil end
    VRKMageDB.scrollCodex = type(VRKMageDB.scrollCodex) == "table" and VRKMageDB.scrollCodex or {}
    if type(VRKMageDB.scrollStats) ~= "table" then
        VRKMageDB.scrollStats = { ok = 0, sheep = 0, streak = 0, bestStreak = 0 }
    end
    return VRKMageDB.scrollCodex, VRKMageDB.scrollStats
end

function SD:OnScrollCastStart(scrollName)
    self.lastScrollCastStart = GetTime()
    self.lastScrollCastName = (type(scrollName) == "string" and scrollName ~= "") and scrollName or "Scroll"
    self.lastScrollSheepCounted = false
end

function SD:OnDecipherSuccess(scrollName)
    local codex, stats = EnsureScrollDB()
    if codex then
        local key = (type(scrollName) == "string" and scrollName ~= "") and scrollName or (self.lastScrollCastName or "Unknown Scroll")
        local entry = codex[key]
        if type(entry) ~= "table" then entry = { count = 0 } end
        entry.count = (entry.count or 0) + 1
        entry.last = date and date("%Y-%m-%d %H:%M") or ""
        codex[key] = entry
    end
    if stats then
        stats.ok = (stats.ok or 0) + 1
        stats.streak = (stats.streak or 0) + 1
        if stats.streak > (stats.bestStreak or 0) then stats.bestStreak = stats.streak end
    end
    self.lastScrollCastStart = 0
end

function SD:CheckSheepBackfire(debuffs)
    if self.lastScrollCastStart <= 0 or self.lastScrollSheepCounted then return end
    if (GetTime() - self.lastScrollCastStart) > 8 then
        self.lastScrollCastStart = 0
        return
    end
    if debuffs and (debuffs["polymorph"] or debuffs["polymorph: sheep"] or debuffs["sheep"]) then
        local _, stats = EnsureScrollDB()
        if stats then
            stats.sheep = (stats.sheep or 0) + 1
            stats.streak = 0
        end
        self.lastScrollSheepCounted = true
        self.lastScrollCastStart = 0
        NS.Print("|cffff77cc[Scroll Backfire]|r Sheeped! (Best streak: " .. tostring(stats and stats.bestStreak or 0) .. ")")
    end
end

-- #603 Hourly Library Study Timer
function SD:OnStudyCast()
    if VRKMageDB then
        VRKMageDB.studyLastTime = time and time() or GetTime()
        NS.Print("|cffc084ff[Library Study]|r 1h cooldown started!")
    end
end

function SD:GetStudyStatus()
    local last = VRKMageDB and VRKMageDB.studyLastTime or 0
    local feathers = NS.GetItemCountSafe(LIGHT_FEATHER_ID)
    if type(last) ~= "number" or last <= 0 then
        return true, 0, feathers
    end
    local nowEpoch = time and time() or GetTime()
    local rem = math.max(0, (last + STUDY_CD) - nowEpoch)
    if rem > STUDY_CD then rem = 0 end -- clock/session fallback safety
    return rem <= 0, rem, feathers
end

function SD:PrintCodex()
    local codex, stats = EnsureScrollDB()
    local cur, cap, tierIdx, nextTier = self:GetComprehensionSkill()
    local okCnt = (stats and stats.ok) or 0
    local shCnt = (stats and stats.sheep) or 0
    local total = okCnt + shCnt
    local rate = total > 0 and math.floor((okCnt / total) * 100) or 100
    NS.Print(string.format("|cffc084ff=== Comprehend Scroll Codex ===|r Skill: %d/%d (Tier %d -> %d)", cur, cap, tierIdx, nextTier))
    NS.Print(string.format("  Success: |cff33ff99%d|r | Sheep: |cffff5555%d|r | Rate: %d%% | Streak: %d (Best: %d)",
        okCnt, shCnt, rate, (stats and stats.streak) or 0, (stats and stats.bestStreak) or 0))
    local ready, rem, feathers = self:GetStudyStatus()
    NS.Print(string.format("  Library Study: %s | Light Feathers: %d",
        ready and "|cff33ff99READY!|r" or string.format("|cffffcc33%.0fm left|r", math.ceil(rem / 60)), feathers))
    if codex then
        local rows = {}
        for k, v in pairs(codex) do
            if type(v) == "table" then rows[#rows + 1] = { name = k, count = v.count or 0, last = v.last or "" } end
        end
        table.sort(rows, function(a, b) return a.count > b.count end)
        if #rows == 0 then
            NS.Print("  No scrolls recorded yet in Codex.")
        else
            for i = 1, math.min(10, #rows) do
                NS.Print(string.format("  %s x%d |cff888899(%s)|r", rows[i].name, rows[i].count, rows[i].last))
            end
        end
    end
end

-- ============================================================
-- #606 Bag Scroll Highlight Overlay (read-only visual border, zero taint)
-- ============================================================
local function ApplyScrollBorder(itemButton, bag, slot)
    if not itemButton then return end
    local link = C_Container and C_Container.GetContainerItemLink and NS.Readable(C_Container.GetContainerItemLink(bag, slot))
    local mode = nil
    if type(link) == "string" and link ~= "" then
        local nm = string.match(link, "%[(.-)%]")
        if type(nm) == "string" and string.find(string.lower(nm), "scroll:", 1, true) then
            mode = "ready"
            if NS.ScrollHelper and NS.ScrollHelper.lockedScrolls then
                for i = 1, #NS.ScrollHelper.lockedScrolls do
                    local lk = NS.ScrollHelper.lockedScrolls[i]
                    if lk.bag == bag and lk.slot == slot then mode = "locked"; break end
                end
            end
        end
    end
    local ov = itemButton.vrkScrollBorder
    if not mode then
        if ov then ov:Hide() end
        return
    end
    if not ov then
        ov = CreateFrame("Frame", nil, itemButton, "BackdropTemplate")
        ov:SetPoint("TOPLEFT", itemButton, "TOPLEFT", -1, 1)
        ov:SetPoint("BOTTOMRIGHT", itemButton, "BOTTOMRIGHT", 1, -1)
        ov:SetFrameLevel(math.max(1, (itemButton:GetFrameLevel() or 1) + 4))
        ov:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
        itemButton.vrkScrollBorder = ov
    end
    if mode == "locked" then
        ov:SetBackdropBorderColor(1.0, 0.25, 0.25, 0.95)
    else
        ov:SetBackdropBorderColor(0.75, 0.40, 1.0, 0.95)
    end
    ov:Show()
end

function SD:UpdateBagScrollHighlights()
    if VRKMageDB and VRKMageDB.scrollBagHighlight == false then return end
    if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() and ContainerFrameCombinedBags.EnumerateValidItems then
        for _, itemButton in ContainerFrameCombinedBags:EnumerateValidItems() do
            local bag = itemButton.GetBagID and itemButton:GetBagID()
            local slot = itemButton.GetID and itemButton:GetID()
            if bag ~= nil and slot ~= nil then ApplyScrollBorder(itemButton, bag, slot) end
        end
    end
    for i = 1, 6 do
        local cf = _G["ContainerFrame" .. i]
        if cf and cf:IsShown() and cf.EnumerateValidItems then
            for _, itemButton in cf:EnumerateValidItems() do
                local bag = itemButton.GetBagID and itemButton:GetBagID()
                local slot = itemButton.GetID and itemButton:GetID()
                if bag ~= nil and slot ~= nil then ApplyScrollBorder(itemButton, bag, slot) end
            end
        end
    end
end

-- ============================================================
-- #611 Global Taint / Monkey-Patch Detector
-- ============================================================
function SD:ScanTaint()
    local results = {}
    if not issecurevariable then
        return results, false
    end
    local targets = {
        { label = "C_Container.UseContainerItem",     tbl = C_Container, key = "UseContainerItem" },
        { label = "C_UnitAuras.GetAuraDataByIndex",   tbl = C_UnitAuras, key = "GetAuraDataByIndex" },
        { label = "C_UnitAuras.GetPlayerAuraBySpellID", tbl = C_UnitAuras, key = "GetPlayerAuraBySpellID" },
        { label = "C_UnitAuras.GetAuraDataBySpellName", tbl = C_UnitAuras, key = "GetAuraDataBySpellName" },
        { label = "CastSpellByName",                  tbl = _G,          key = "CastSpellByName" },
        { label = "UseInventoryItem",                 tbl = _G,          key = "UseInventoryItem" },
    }
    for i = 1, #targets do
        local t = targets[i]
        if t.tbl and t.tbl[t.key] ~= nil then
            local ok, isSec, source = pcall(issecurevariable, t.tbl, t.key)
            if ok and NS.Readable(isSec) == false then
                results[#results + 1] = { label = t.label, source = NS.Readable(source) or "unknown" }
            end
        end
    end
    return results, true
end

function SD:WarnTaintOnLogin()
    local tainted = self:ScanTaint()
    if #tainted > 0 then
        for i = 1, #tainted do
            NS.Print(string.format("|cffff4444[TAINT WARNING]|r %s modified by |cffffcc33%s|r!", tainted[i].label, tainted[i].source))
        end
    end
end

-- ============================================================
-- #614 C_RestrictedActions Live State
-- ============================================================
function SD:GetRestrictionState()
    local active = {}
    if InCombatLockdown and InCombatLockdown() then active[#active + 1] = "Combat" end
    if C_RestrictedActions and C_RestrictedActions.GetAddOnRestrictionState and Enum and Enum.AddOnRestrictionType then
        local T = Enum.AddOnRestrictionType
        local list = {
            { "Encounter", T.Encounter },
            { "ChallengeMode", T.ChallengeMode },
            { "PvPMatch", T.PvPMatch },
        }
        for i = 1, #list do
            local rType = list[i][2]
            if rType ~= nil then
                local ok, st = pcall(C_RestrictedActions.GetAddOnRestrictionState, rType)
                if ok then
                    if NS.IsSecret(st) then
                        active[#active + 1] = list[i][1] .. "(secret)"
                    elseif type(st) == "number" and st ~= 0 then
                        active[#active + 1] = list[i][1]
                    end
                end
            end
        end
    end
    return active
end

-- ============================================================
-- #616 Active C_UnitAuras Probe
-- ============================================================
function SD:ProbeAuraAPIs()
    local out = {}
    local function Try(label, fn, ...)
        if not fn then out[#out + 1] = { label = label, status = "MISSING" }; return end
        local ok, v = pcall(fn, ...)
        if not ok then out[#out + 1] = { label = label, status = "ERR" }
        elseif NS.IsSecret(v) then out[#out + 1] = { label = label, status = "SECRET" }
        else out[#out + 1] = { label = label, status = v ~= nil and "OK(data)" or "OK(nil)" } end
    end
    local ua = C_UnitAuras
    Try("GetAuraDataByIndex", ua and ua.GetAuraDataByIndex, "player", 1, "HELPFUL")
    Try("GetBuffDataByIndex", ua and ua.GetBuffDataByIndex, "player", 1)
    Try("GetPlayerAuraBySpellID", ua and ua.GetPlayerAuraBySpellID, 1459)
    Try("GetAuraDataBySpellName", ua and ua.GetAuraDataBySpellName, "player", "Arcane Intellect", "HELPFUL")
    return out
end

-- ============================================================
-- #612 /vrkmage auras Inspector
-- ============================================================
function SD:PrintAuras()
    if not (NS.Core and NS.Core.GetCachedAuras) then return end
    local bf = NS.Core:GetCachedAuras()
    local src = NS.Core.GetCachedAuraSources and NS.Core:GetCachedAuraSources() or {}
    local rows = {}
    for k in pairs(bf or {}) do
        rows[#rows + 1] = string.format("%s [%s]", k, src[k] or "?")
    end
    table.sort(rows)
    local restr = self:GetRestrictionState()
    NS.Print(string.format("|cffc084ff=== Player Buff Cache (%d) ===|r idxRestr=%s dirRestr=%s kept=%d restr=%s",
        #rows, tostring(NS.Core.auraIndexRestricted == true), tostring(NS.Core.buffsRestricted == true),
        NS.Core.buffsPreserved or 0, #restr > 0 and table.concat(restr, ",") or "none"))
    if #rows == 0 then
        NS.Print("  (empty)")
    else
        NS.Print("  " .. table.concat(rows, ", "))
    end
end

-- ============================================================
-- #620 SecureActionButton Hygiene Audit
-- ============================================================
function SD:AuditSecureButtons()
    local names = { "VRKMageScrollBtn", "VRKQoLOpenBtn" }
    for i = 1, 8 do names[#names + 1] = "VRKMageDecurseBtn" .. i end
    for i = 1, 10 do names[#names + 1] = "VRKMagePortalBtn" .. i end
    local checked, issues = 0, {}
    for i = 1, #names do
        local b = _G[names[i]]
        if b then
            checked = checked + 1
            local t = b.GetAttribute and b:GetAttribute("type") or nil
            local mt = b.GetAttribute and b:GetAttribute("macrotext") or nil
            if mt ~= nil and mt ~= "" then
                issues[#issues + 1] = names[i] .. " still has macrotext"
            end
            if b.SetBackdrop ~= nil then
                issues[#issues + 1] = names[i] .. " mixes BackdropTemplate"
            end
            if t == "macro" then
                issues[#issues + 1] = names[i] .. " uses type=macro"
            end
        end
    end
    return checked, issues
end

-- ============================================================
-- #700 Master /vrkmage diag Report
-- ============================================================
function SD:PrintDiag()
    local buildStr = "?"
    if GetBuildInfo then
        local ok, v, b = pcall(GetBuildInfo)
        if ok then buildStr = tostring(NS.Readable(v) or "") .. "." .. tostring(NS.Readable(b) or "") end
    end
    local modNames = {
        "Procs", "ArcaneHUD", "ChannelBar", "Rotation", "GearAdvisor", "QoL", "ScrollHelper",
        "DungeonRaid", "PvP", "CombatExtras", "SpecMastery", "ManaEconomy", "HUDPolish",
        "Encounters", "PvPPlaybooks", "EconomyAndTravel", "Engine", "ScrollAndDiag",
        "LevelingSuite", "CombatTelemetry", "GearAndEcoSuite", "UXAndGroupSuite",
        "GroupPulseAndPvP", "ConfigAndEnginePlus",
        "ExtrasUI", "Alerts", "PortalBar", "MinimapButton", "Options", "Core",
    }
    local loaded = 0
    for i = 1, #modNames do if NS[modNames[i]] then loaded = loaded + 1 end end

    local dbKeys = 0
    for _ in pairs(VRKMageDB or {}) do dbKeys = dbKeys + 1 end

    local restr = self:GetRestrictionState()
    local tainted, hasISV = self:ScanTaint()
    local secChecked, secIssues = self:AuditSecureButtons()
    local errCnt = (NS.Engine and NS.Engine.GetErrorCount and NS.Engine:GetErrorCount()) or 0

    NS.Print(string.format("|cffc084ff=== VRK_Mage v%s Master Diag ===|r Build: %s | Modules: %d/%d | DB Keys: %d",
        NS.GetAddonVersion(), buildStr, loaded, #modNames, dbKeys))
    NS.Print(string.format("  Restrictions: %s | SafeCall Errors: %d | SecureBtns: %d checked (%d issues)",
        #restr > 0 and table.concat(restr, ",") or "none", errCnt, secChecked, #secIssues))
    for i = 1, #secIssues do NS.Print("  |cffff5555[SEC]|r " .. secIssues[i]) end
    if not hasISV then
        NS.Print("  Taint Scan: issecurevariable unavailable")
    elseif #tainted == 0 then
        NS.Print("  Taint Scan: |cff33ff99CLEAN (0 tainted APIs)|r")
    else
        for i = 1, #tainted do
            NS.Print(string.format("  |cffff4444[TAINT]|r %s <- %s", tainted[i].label, tainted[i].source))
        end
    end
    local probes = self:ProbeAuraAPIs()
    local parts = {}
    for i = 1, #probes do parts[#parts + 1] = probes[i].label .. "=" .. probes[i].status end
    NS.Print("  Aura Probe: " .. table.concat(parts, " | "))
end

-- ============================================================
-- #699 Alert Tester (/vrkmage testalert <key>)
-- ============================================================
local TEST_ALERTS = {
    armor  = { text = "|cffff5544[TEST] MISSING FROST ARMOR!|r", sound = "bell" },
    int    = { text = "|cff66aaff[TEST] MISSING ARCANE INTELLECT!|r", sound = "bell" },
    mana   = { text = "|cff3399ff[TEST] LOW MANA! Use Gem / Evocation!|r", sound = "bell" },
    kick   = { text = "|cffff4444[TEST] INTERRUPT -> COUNTERSPELL!|r", sound = "ping" },
    curse  = { text = "|cffbb66ff[TEST] CURSED! Cast Remove Lesser Curse!|r", sound = "bell" },
    oil    = { text = "|cffc084ff[TEST] APPLY MANA/WIZARD OIL!|r", sound = "ready" },
    hc     = { text = "|cffff2222[TEST HC SAFE] HP 30% -> DEFENSIVE / BLINK!|r", sound = "bell" },
    scroll = { text = "|cffc084ff[TEST] Scroll Codex Ready — Study Available!|r", sound = "coin" },
}

function SD:TestAlert(key)
    key = string.lower(key or "")
    local a = TEST_ALERTS[key]
    if not a then
        NS.Print("Usage: /vrkmage testalert armor | int | mana | kick | curse | oil | hc | scroll")
        return
    end
    if NS.Alerts and NS.Alerts.ShowToast then
        NS.Alerts:ShowToast(a.text, 4)
    else
        NS.Print(a.text)
    end
    NS.PlaySoundKey(a.sound)
end

-- #617 Restricted-mode indicator badge on Mini Dock
function SD:UpdateRestrictedBadge()
    if not (NS.Engine and NS.Engine.dock) then return end
    if not self.restrBadge then
        local b = CreateFrame("Frame", "VRKMageRestrBadge", NS.Engine.dock, "BackdropTemplate")
        b:SetSize(16, 16)
        b:SetPoint("TOPRIGHT", NS.Engine.dock, "TOPLEFT", -3, -4)
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 5 })
        b:SetBackdropColor(0.35, 0.25, 0.02, 0.92)
        b:SetBackdropBorderColor(1.0, 0.78, 0.20, 0.95)
        local t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t:SetPoint("CENTER", 0, 0); t:SetText("|cffffcc33R|r")
        b:SetScript("OnEnter", function(sf)
            GameTooltip:SetOwner(sf, "ANCHOR_TOP")
            GameTooltip:AddLine("|cffffcc33VRK Mage — Restricted Aura Mode|r")
            GameTooltip:AddLine("Client is masking aura fields; MISSING buff alerts are paused.", 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Hide()
        self.restrBadge = b
    end
    local active = NS.Core and (NS.Core.auraIndexRestricted or NS.Core.buffsRestricted)
    self.restrBadge:SetShown(active == true)
end

function SD:Init()
    EnsureScrollDB()
    if not self.bagHooked then
        self.bagHooked = true
        if ContainerFrame_Update then
            hooksecurefunc("ContainerFrame_Update", function() SD:UpdateBagScrollHighlights() end)
        end
        if ContainerFrameCombinedBags and ContainerFrameCombinedBags.UpdateItems then
            hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", function() SD:UpdateBagScrollHighlights() end)
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(2.0, function() SD:WarnTaintOnLogin() end)
    end
end
