local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- UXLocaleAndEcoSuite.lua — VRK_Mage v7.1.0 (#1301–#1320)
-- UX, Zen Mode, Drag Grid, LSM/LDB, EN/RO Localization & VRK Ecosystem
-- #1301 Reorganized 10-Tab Options GUI (wired in Options.lua)
-- #1302 Content-Type Auto-Profile Switcher (SOLO/PARTY/RAID/PVP)
-- #1303 Zen / Minimal Mode (/vrkmage zen)
-- #1304 Snap-to-Grid & Live Coords Overlay on Unlock (VRKMageDragGrid)
-- #1305 Click-Through Lock Mode for Decorative Bars
-- #1306 Optional LibSharedMedia-3.0 Font/Texture Bridge
-- #1307 Quick-Action Command Palette (/vrkmage find <query>)
-- #1308 Optional LibDataBroker-1.1 Data Feed
-- #1309 Global Opacity per State (City/GroupOOC/Combat/Dead)
-- #1310 Sound Preview & Custom Sounds Folder Helper
-- #1311 Complete EN / RO Localization Layer (NS.T / /vrkmage lang)
-- #1312 Shared VRKM Sync Protocol v2 (SCORCH/WC/POLY/PORT/WATER/READY)
-- #1313 VRK_Mage <-> VRK_Paladin Silent Addon Handshake (VRKPAL)
-- #1314 VRK_Hub Dashboard Feed (NS.API.GetHubSnapshot)
-- #1315 Configurable Auto-Invite Keywords & Cooldown
-- #1316 AFK / BRB Party Auto-Notice & Return Chime
-- #1317 Ready-Check One-Click Buff Whisper Strip Trigger
-- #1318 Session Recap Share Card (/vrkmage recap [party])
-- #1319 Raid Night Prep Reminder (/vrkmage raidsched)
-- #1320 Mentor / Explain-Why Tooltip Mode
-- ============================================================
local UX = {}
NS.UXLocaleAndEcoSuite = UX

local dragGridFrame = nil
local paletteFrame = nil
local lastContentType = ""
local lastInviteSent = {}
local lastRaidRemind = 0
local lastPalaHandshake = 0
local lastSyncSeen = {}

-- #1311 Complete EN / RO Localization Layer
local LOCALE = {
    en = {
        loaded = "Loaded", locked = "Locked", unlocked = "Unlocked",
        zen_on = "Zen Mode ON (minimal combat HUD)", zen_off = "Zen Mode OFF (restored)",
        ready_ok = "Ready check OK!", afk_ping = "Someone mentioned pull/ready while AFK!",
        clickthrough = "Click-through decorative bars", lang_set = "Language set to English.",
        raid_remind = "Raid starts soon — check oils, flasks, runes, and repairs!",
        mentor_on = "Mentor Hints ON (explains recommended spells)", mentor_off = "Mentor Hints OFF",
    },
    ro = {
        loaded = "Incarcat", locked = "Blocat", unlocked = "Deblocat",
        zen_on = "Mod Zen ACTIV (HUD minimal de lupta)", zen_off = "Mod Zen OPRIT (restaurat)",
        ready_ok = "Ready check OK!", afk_ping = "Cineva a scris pull/ready cat timp erai AFK!",
        clickthrough = "Barele decorative ignora click-ul", lang_set = "Limba setata pe Romana.",
        raid_remind = "Raidul incepe curand — verifica uleiuri, flask-uri, rune si reparatii!",
        mentor_on = "Hint-uri Mentor ACTIVE (explica spell-ul recomandat)", mentor_off = "Hint-uri Mentor OPRITE",
    },
}

function NS.T(key, fallback)
    local lang = (VRKMageDB and VRKMageDB.lang == "ro") and "ro" or "en"
    local tbl = LOCALE[lang] or LOCALE.en
    return tbl[key] or LOCALE.en[key] or fallback or tostring(key)
end

function UX:SetLang(lang)
    lang = string.lower(lang or "")
    if lang ~= "en" and lang ~= "ro" then
        NS.Print("Usage: /vrkmage lang en | ro")
        return
    end
    if VRKMageDB then VRKMageDB.lang = lang end
    NS.Print("|cff33ff99[Lang #1311]|r " .. NS.T("lang_set"))
end

-- #1302 Content-Type Auto-Profile Switcher
function UX:CheckAutoProfile()
    if not (VRKMageDB and type(VRKMageDB.autoProfileMap) == "table") then return end
    local ctx = "SOLO"
    if IsInInstance then
        local ok, _, it = pcall(IsInInstance)
        it = ok and NS.Readable(it) or ""
        if it == "pvp" or it == "arena" then ctx = "PVP"
        elseif it == "raid" then ctx = "RAID"
        elseif it == "party" then ctx = "PARTY" end
    end
    if ctx == lastContentType then return end
    lastContentType = ctx
    local prof = VRKMageDB.autoProfileMap[ctx]
    if prof and prof ~= "" and NS.UXPolishAndDevSuite and NS.UXPolishAndDevSuite.ManageProfiles then
        if VRKMageDB.namedProfiles and VRKMageDB.namedProfiles[prof] then
            NS.UXPolishAndDevSuite:ManageProfiles("load " .. prof)
        end
    end
end

-- #1303 Zen / Minimal Mode
local DECORATIVE_FRAMES = {
    "VRKMageCastTimeline", "VRKMageGroupPulse", "VRKMageCombatIntelBar",
    "VRKMageNetMPSBar", "VRKMageArcaneRing", "VRKMageSplitABMB",
    "VRKMageSplitFire", "VRKMageSplitFrost", "VRKMageManaGraph",
    "VRKMageXPWidget", "VRKMageConjureStrip", "VRKMagePvPBar",
}

function UX:ToggleZenMode()
    if not VRKMageDB then return end
    VRKMageDB.zenMode = not VRKMageDB.zenMode
    for i = 1, #DECORATIVE_FRAMES do
        local f = _G[DECORATIVE_FRAMES[i]]
        if f then
            if VRKMageDB.zenMode then f:Hide() end
        end
    end
    if not VRKMageDB.zenMode and NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print("|cff69ccf0[Zen #1303]|r " .. NS.T(VRKMageDB.zenMode and "zen_on" or "zen_off"))
end

-- #1304 Snap-to-Grid & Live Coords Overlay on Unlock
function UX:UpdateDragGrid()
    local unlocked = VRKMageDB and not VRKMageDB.locked
    if unlocked then
        if not dragGridFrame then
            local f = CreateFrame("Frame", "VRKMageDragGrid", UIParent)
            f:SetAllPoints(UIParent); f:SetFrameStrata("BACKGROUND")
            local vx = f:CreateTexture(nil, "BACKGROUND"); vx:SetColorTexture(0.45, 0.80, 1.0, 0.25); vx:SetSize(1, UIParent:GetHeight()); vx:SetPoint("CENTER")
            local hx = f:CreateTexture(nil, "BACKGROUND"); hx:SetColorTexture(0.45, 0.80, 1.0, 0.25); hx:SetSize(UIParent:GetWidth(), 1); hx:SetPoint("CENTER")
            local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            lbl:SetPoint("TOP", 0, -44); lbl:SetText("|cff69ccf0VRK Drag Grid Active (HOLD SHIFT to snap center) — /vrkmage lock when done|r")
            dragGridFrame = f
        end
        dragGridFrame:Show()
    elseif dragGridFrame then
        dragGridFrame:Hide()
    end
end

-- #1305 Click-Through Lock Mode
function UX:ApplyClickThrough()
    local ct = (VRKMageDB and VRKMageDB.clickThroughDecorative == true) and (VRKMageDB.locked ~= false)
    for i = 1, #DECORATIVE_FRAMES do
        local f = _G[DECORATIVE_FRAMES[i]]
        if f and f.EnableMouse and ct then f:EnableMouse(false) end
    end
end

-- #1306 Optional LibSharedMedia-3.0 Bridge
function UX:GetSharedMediaLists()
    local lsm = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not lsm then return { "flat", "smooth", "raid" }, { "friz", "arial", "morpheus", "skurri" } end
    local okT, bars = pcall(lsm.List, lsm, "statusbar")
    local okF, fonts = pcall(lsm.List, lsm, "font")
    return (okT and bars) or { "flat" }, (okF and fonts) or { "friz" }
end

-- #1307 Quick-Action Command Palette (/vrkmage find <query>)
function UX:OpenCommandPalette(initial)
    if not paletteFrame then
        local f = CreateFrame("Frame", "VRKMageCmdPalette", UIParent, "BackdropTemplate")
        f:SetSize(380, 260); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.06, 0.05, 0.12, 1.0); f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.95)
        local cls = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cls:SetPoint("TOPRIGHT", -2, -2)
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetSize(330, 22); eb:SetPoint("TOPLEFT", 14, -14); eb:SetAutoFocus(true)
        local listTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        listTxt:SetPoint("TOPLEFT", 14, -44); listTxt:SetPoint("BOTTOMRIGHT", -14, 14); listTxt:SetJustifyH("LEFT"); listTxt:SetJustifyV("TOP")
        local quickCmds = {
            "config", "zen", "wisdom", "bow", "buffsync", "watermatrix", "customers", "polyassign",
            "rlstatus", "manabreak", "resetinst", "downrank", "sqwtrain", "scrollmissing", "discover",
            "apidiff", "customproc", "talentsnap", "bardrift", "waypoint", "enchantroi", "craftprofit",
            "crosschar", "containers", "lang", "recap", "raidsched", "doctor", "profiler", "arcane",
            "fire", "frost", "trilogy", "stats", "prep", "intel", "lock", "unlock", "selftest",
        }
        local function Update(q)
            q = string.lower(q or "")
            local m = {}
            for i = 1, #quickCmds do
                if q == "" or string.find(quickCmds[i], q, 1, true) then
                    m[#m + 1] = "/vrkmage " .. quickCmds[i]
                end
            end
            listTxt:SetText(#m > 0 and table.concat(m, "\n") or "(no matching commands)")
        end
        eb:SetScript("OnTextChanged", function(s) Update(s:GetText()) end)
        eb:SetScript("OnEnterPressed", function(s)
            local q = string.lower(string.match(s:GetText() or "", "^(%S*)") or "")
            if q ~= "" and SlashCmdList["VRKMAGE"] then SlashCmdList["VRKMAGE"](q); f:Hide() end
        end)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        f.eb = eb; f.Update = Update; paletteFrame = f
    end
    paletteFrame.eb:SetText(initial or "")
    paletteFrame.Update(initial or "")
    paletteFrame:Show()
end

-- #1308 Optional LibDataBroker-1.1 Data Feed
function UX:InitLDB()
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if not ldb or self.ldbObj then return end
    self.ldbObj = ldb:NewDataObject("VRK_Mage", {
        type = "data source",
        text = "VRK Mage",
        icon = "Interface\\Icons\\Spell_Frost_FrostBolt02",
        OnClick = function() if NS.Options then NS.Options:Toggle() end end,
        OnTooltipShow = function(tt)
            local _, _, mp = NS.GetPlayerManaSafe()
            tt:AddLine("VRK_Mage v" .. NS.GetAddonVersion())
            tt:AddLine(string.format("Spec: %s | MP: %.0f%% | Runes TP:%d P:%d",
                NS.GetActiveSpec(), mp or 0, NS.GetItemCountSafe(17031), NS.GetItemCountSafe(17032)))
        end,
    })
end

function UX:UpdateLDB()
    if not self.ldbObj then return end
    local _, _, mp = NS.GetPlayerManaSafe()
    self.ldbObj.text = string.format("%s %.0f%%", string.sub(NS.GetActiveSpec(), 1, 3), mp or 0)
end

-- #1309 Global Opacity per State
function UX:ApplyStateOpacity()
    if not (VRKMageDB and VRKMageDB.useStateOpacity) then return end
    local alpha = VRKMageDB.opacityGroupOOC or 0.85
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then alpha = VRKMageDB.opacityDead or 0.45
    elseif InCombatLockdown and InCombatLockdown() then alpha = VRKMageDB.opacityCombat or 1.0
    elseif IsResting and NS.Readable(IsResting()) == true then alpha = VRKMageDB.opacityCity or 0.65 end
    for _, name in ipairs({ "VRKMageRotFrame", "VRKMageABFrame", "VRKMageCDFrame" }) do
        local f = _G[name]
        if f and f.SetAlpha then f:SetAlpha(alpha) end
    end
end

-- #1310 Sound Preview Helper (+ Sounds/ folder support)
function UX:PlayCustomSound(fileName)
    if NS.UXPolishAndDevSuite and NS.UXPolishAndDevSuite:IsMuted() then return end
    if type(fileName) == "string" and fileName ~= "" and PlaySoundFile then
        pcall(PlaySoundFile, "Interface\\AddOns\\VRK_Mage\\Sounds\\" .. fileName, "Master")
    else
        NS.PlaySoundKey(VRKMageDB and VRKMageDB.soundKey or "arcane")
    end
end

-- #1312 Shared VRKM Sync Protocol v2
function UX:SendSyncV2(kind, payload)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage and IsInGroup and IsInGroup()) then return end
    local ch = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
    pcall(C_ChatInfo.SendAddonMessage, "VRKM", "V2:" .. tostring(kind) .. ":" .. tostring(payload or ""), ch)
end

function UX:OnAddonMessage(prefix, msg, sender)
    prefix, msg, sender = NS.Readable(prefix), NS.Readable(msg), NS.Readable(sender)
    if type(msg) ~= "string" then return end
    if prefix == "VRKM" and string.sub(msg, 1, 3) == "V2:" then
        local kind, payload = string.match(msg, "^V2:([^:]+):(.*)$")
        if kind then lastSyncSeen[kind] = { who = sender or "?", val = payload, t = GetTime() } end
    elseif prefix == "VRKPAL" then
        -- #1313 VRK_Mage <-> VRK_Paladin handshake reply
        if string.sub(msg, 1, 4) == "ACK:" then
            NS.Print("|cff33ff99[VRK_Paladin Link #1313]|r " .. tostring(sender or "Paladin") .. " acknowledged: " .. string.sub(msg, 5))
        end
    end
end

-- #1313 VRK_Mage <-> VRK_Paladin Silent Handshake
function UX:SendPaladinBlessRequest(blessKey)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage and IsInGroup and IsInGroup()) then return false end
    local now = GetTime()
    if (now - lastPalaHandshake) < 15 then return false end
    lastPalaHandshake = now
    local ch = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
    local ok = pcall(C_ChatInfo.SendAddonMessage, "VRKPAL", "REQBLESS:" .. string.lower(blessKey or "bow") .. ":" .. (NS.Readable(UnitName("player")) or "Mage"), ch)
    return ok == true
end

-- #1314 VRK_Hub Dashboard Feed
function UX:GetHubSnapshot()
    local _, _, mp = NS.GetPlayerManaSafe()
    return {
        addon = "VRK_Mage",
        version = NS.GetAddonVersion(),
        spec = NS.GetActiveSpec(),
        manaPct = math.floor(mp or 0),
        runesTP = NS.GetItemCountSafe(17031),
        runesPort = NS.GetItemCountSafe(17032),
        powder = NS.GetItemCountSafe(17020),
        lang = (VRKMageDB and VRKMageDB.lang) or "en",
        zenMode = (VRKMageDB and VRKMageDB.zenMode) == true,
    }
end

-- #1315 Configurable Auto-Invite Keywords
function UX:OnChatKeywordCheck(sender, msg)
    if not (VRKMageDB and VRKMageDB.autoInvitePort) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if NS.GearPvPEcoSuite and NS.GearPvPEcoSuite:IsPvPInstance() then return end
    sender, msg = NS.Readable(sender), NS.Readable(msg)
    if type(sender) ~= "string" or type(msg) ~= "string" then return end
    local short = string.match(sender, "^([^%-]+)") or sender
    local now = GetTime()
    if (now - (lastInviteSent[short] or 0)) < 30 then return end
    local low = string.lower(msg)
    local kws = (VRKMageDB and VRKMageDB.inviteKeywords) or { "inv port", "inv water", "inv mage" }
    for i = 1, #kws do
        if string.find(low, string.lower(kws[i]), 1, true) then
            lastInviteSent[short] = now
            if C_PartyInfo and C_PartyInfo.InviteUnit then pcall(C_PartyInfo.InviteUnit, sender)
            elseif InviteUnit then pcall(InviteUnit, sender) end
            NS.Print("|cff33ff99[Auto-Inv #1315]|r Invited " .. short .. " (" .. kws[i] .. ")")
            return
        end
    end
end

-- #1316 AFK Return Chime on pull/ready/name mention
function UX:CheckAFKChatPing(msg)
    if not (UnitIsAFK and NS.Readable(UnitIsAFK("player")) == true) then return end
    msg = NS.Readable(msg)
    if type(msg) ~= "string" then return end
    local low = string.lower(msg)
    local myName = string.lower(NS.Readable(UnitName("player")) or "")
    if string.find(low, "pull", 1, true) or string.find(low, "ready", 1, true) or (myName ~= "" and string.find(low, myName, 1, true)) then
        NS.PlaySoundKey("ready")
        NS.Print("|cffffcc33[AFK #1316]|r " .. NS.T("afk_ping"))
    end
end

-- #1317 Ready-Check One-Click Buff Whisper Strip Trigger
function UX:OnReadyCheck(buffs)
    if NS.GroupAndBuffSuite then
        NS.GroupAndBuffSuite:RefreshBuffReqBar(buffs)
        if NS.GroupAndBuffSuite.reqBar and IsInGroup and IsInGroup() then
            NS.GroupAndBuffSuite.reqBar:Show()
        end
    end
end

-- #1318 Session Recap Share Card
function UX:PrintSessionRecap(sendParty)
    local spec = NS.GetActiveSpec()
    local dec = (NS.DungeonRaid and NS.DungeonRaid.GetSessionDecurses and NS.DungeonRaid:GetSessionDecurses()) or 0
    local line = string.format("[VRK Mage Recap] %s | TP:%d Port:%d Powder:%d | Decurses:%d | v%s",
        spec, NS.GetItemCountSafe(17031), NS.GetItemCountSafe(17032), NS.GetItemCountSafe(17020), dec, NS.GetAddonVersion())
    NS.Print(line)
    if sendParty and IsInGroup and IsInGroup() and SendChatMessage then
        pcall(SendChatMessage, line, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    end
end

-- #1319 Raid Night Prep Reminder
function UX:ManageRaidSched(arg)
    if not VRKMageDB then return end
    if arg and arg ~= "" then
        VRKMageDB.raidSchedule = arg
        NS.Print("|cff33ff99[Raid Schedule #1319]|r Set reminder note: " .. arg)
    else
        NS.Print("|cff69ccf0[Raid Schedule #1319]|r " .. tostring(VRKMageDB.raidSchedule or "(not set — /vrkmage raidsched Wed 20:00)"))
    end
end

function UX:CheckRaidReminder()
    if not (VRKMageDB and VRKMageDB.raidSchedule and VRKMageDB.raidSchedule ~= "") then return end
    local now = GetTime()
    if (now - lastRaidRemind) < 1800 then return end
    lastRaidRemind = now
    if NS.GetItemCountSafe(17020) < 10 then
        NS.Print("|cffffcc33[Raid Prep #1319]|r (" .. VRKMageDB.raidSchedule .. ") " .. NS.T("raid_remind"))
    end
end

-- #1320 Mentor / Explain-Why Mode
function UX:ToggleMentorHints()
    if not VRKMageDB then return end
    VRKMageDB.mentorHints = not VRKMageDB.mentorHints
    NS.Print("|cff69ccf0[Mentor #1320]|r " .. NS.T(VRKMageDB.mentorHints and "mentor_on" or "mentor_off"))
end

function UX:OnSlowTick()
    self:CheckAutoProfile()
    self:UpdateDragGrid()
    self:ApplyClickThrough()
    self:UpdateLDB()
    self:ApplyStateOpacity()
    self:CheckRaidReminder()
end

function UX:Init()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, "VRKM")
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, "VRKPAL")
    end
    self:InitLDB()
    if NS.API then
        NS.API.GetHubSnapshot = function() return UX:GetHubSnapshot() end
        NS.API.T = NS.T
    end
    self:UpdateDragGrid()
    self:ApplyClickThrough()
end
