local ADDON_NAME, NS = ...
if not NS.IS_MAGE then return end

-- ============================================================
-- ExtrasUI.lua (v6.1.0)
-- Dedicated GUI Editors:
--   1. Custom Stat Weights Editor (/vrkmage weightsui)
--   2. Custom Wishlist Editor (/vrkmage wishui)
--   3. Custom Missing-Buff Trigger Editor (/vrkmage triggerui)
--   4. Drag-Nudge ±1px / ±10px Pad (/vrkmage nudge)
--   5. Portal Shop & Trade Queue Window (/vrkmage shop)
--   6. Gear Set Comparator (/vrkmage comparesets A B)
--   7. Profile Backup Rollback (/vrkmage backups)
-- ============================================================
local UI = {}
NS.ExtrasUI = UI

local function MakeModal(name, w, h, titleText)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    if NS.UITheme and NS.UITheme.EnableWindowStacking then NS.UITheme.EnableWindowStacking(f) end
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.06, 0.05, 0.11, 1.0)
    f:SetBackdropBorderColor(0.55, 0.42, 0.95, 0.95)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t:SetPoint("TOPLEFT", 12, -10); t:SetText(titleText)
    local cls = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cls:SetPoint("TOPRIGHT", -3, -3)
    if UISpecialFrames then
        local exists = false
        for i = 1, #UISpecialFrames do if UISpecialFrames[i] == name then exists = true; break end end
        if not exists then table.insert(UISpecialFrames, name) end
    end
    f:Hide()
    return f
end

local function MakeBox(parent, w, h)
    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    eb:SetSize(w, h); eb:SetAutoFocus(false)
    eb:SetFontObject(GameFontHighlightSmall); eb:SetTextInsets(5, 5, 2, 2)
    eb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    eb:SetBackdropColor(0.04, 0.04, 0.08, 0.95); eb:SetBackdropBorderColor(0.45, 0.35, 0.72, 0.85)
    eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    return eb
end

-- 1. Custom Stat Weights Editor (#93)
local wFrame, wBoxes = nil, {}
local WEIGHT_KEYS = {
    { "spellPower", "Spell Power", 1.0 },
    { "intellect", "Intellect", 0.9 },
    { "spellHitPct", "Spell Hit %", 16.0 },
    { "spellCritPct", "Spell Crit %", 10.5 },
    { "spellHastePct", "Spell Haste %", 10.0 },
    { "mp5", "MP5", 0.55 },
    { "spirit", "Spirit", 0.2 },
    { "stamina", "Stamina", 0.1 },
}

function UI:OpenWeightsEditor()
    if not wFrame then
        wFrame = MakeModal("VRKMageWeightsModal", 300, 290, "|cffc084ffCustom Stat Weights|r")
        local hint = wFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", 12, -30)
        wFrame.hint = hint
        for i, wk in ipairs(WEIGHT_KEYS) do
            local y = -50 - (i - 1) * 24
            local lbl = wFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("TOPLEFT", 14, y - 3); lbl:SetText(wk[2])
            local eb = MakeBox(wFrame, 70, 18)
            eb:SetPoint("TOPRIGHT", -14, y)
            wBoxes[wk[1]] = eb
        end
        local bSave = CreateFrame("Button", nil, wFrame, "UIPanelButtonTemplate")
        bSave:SetSize(120, 24); bSave:SetPoint("BOTTOMLEFT", 14, 12); bSave:SetText("Save Weights")
        bSave:SetScript("OnClick", function()
            local sp = NS.GetActiveSpec()
            VRKMageDB.customWeights = VRKMageDB.customWeights or {}
            local tbl = {}
            for _, wk in ipairs(WEIGHT_KEYS) do
                local v = tonumber(wBoxes[wk[1]]:GetText())
                if v then tbl[wk[1]] = v end
            end
            VRKMageDB.customWeights[sp] = tbl
            if NS.GearAdvisor then NS.GearAdvisor:ClearCache(); NS.GearAdvisor:UpdateBagArrows() end
            NS.Print("Saved custom stat weights for " .. sp .. "!")
            wFrame:Hide()
        end)
        local bReset = CreateFrame("Button", nil, wFrame, "UIPanelButtonTemplate")
        bReset:SetSize(120, 24); bReset:SetPoint("BOTTOMRIGHT", -14, 12); bReset:SetText("Reset Default")
        bReset:SetScript("OnClick", function()
            local sp = NS.GetActiveSpec()
            if VRKMageDB.customWeights then VRKMageDB.customWeights[sp] = nil end
            if NS.GearAdvisor then NS.GearAdvisor:ClearCache(); NS.GearAdvisor:UpdateBagArrows() end
            NS.Print("Reset stat weights for " .. sp .. ".")
            wFrame:Hide()
        end)
    end
    local sp = NS.GetActiveSpec()
    wFrame.hint:SetText("Editing active spec: " .. NS.GetSpecMeta(sp).hex .. sp .. "|r")
    local cur = VRKMageDB.customWeights and VRKMageDB.customWeights[sp] or {}
    for _, wk in ipairs(WEIGHT_KEYS) do
        wBoxes[wk[1]]:SetText(tostring(cur[wk[1]] or wk[3]))
    end
    wFrame:Show()
end

-- 2. Custom Wishlist Editor (#93)
local wishFrame
function UI:OpenWishlistEditor()
    if not wishFrame then
        wishFrame = MakeModal("VRKMageWishlistModal", 330, 230, "|cffffd233Custom Wishlist Editor|r")
        local l1 = wishFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); l1:SetPoint("TOPLEFT", 14, -36); l1:SetText("ItemID:")
        local bID = MakeBox(wishFrame, 90, 20); bID:SetPoint("LEFT", l1, "RIGHT", 6, 0)
        local l2 = wishFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); l2:SetPoint("TOPLEFT", 14, -64); l2:SetText("Note:")
        local bNote = MakeBox(wishFrame, 210, 20); bNote:SetPoint("LEFT", l2, "RIGHT", 16, 0)
        local listTxt = wishFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        listTxt:SetPoint("TOPLEFT", 14, -98); listTxt:SetWidth(300); listTxt:SetJustifyH("LEFT")
        wishFrame.listTxt = listTxt
        local function RefreshList()
            local lines = {}
            for id, note in pairs(VRKMageDB.gearCustomWishlist or {}) do
                lines[#lines + 1] = tostring(id) .. " — " .. tostring(note)
            end
            listTxt:SetText(#lines > 0 and table.concat(lines, "\n") or "(No custom wishlist items yet)")
        end
        wishFrame.RefreshList = RefreshList

        local bAdd = CreateFrame("Button", nil, wishFrame, "UIPanelButtonTemplate")
        bAdd:SetSize(130, 22); bAdd:SetPoint("BOTTOMLEFT", 14, 12); bAdd:SetText("Add ItemID")
        bAdd:SetScript("OnClick", function()
            local id = tonumber(bID:GetText())
            if not id then return end
            VRKMageDB.gearCustomWishlist[id] = (bNote:GetText() ~= "" and bNote:GetText()) or "Custom Wishlist"
            bID:SetText(""); bNote:SetText(""); RefreshList()
            NS.Print("Added itemID " .. id .. " to Custom Wishlist.")
        end)
        local bRem = CreateFrame("Button", nil, wishFrame, "UIPanelButtonTemplate")
        bRem:SetSize(130, 22); bRem:SetPoint("BOTTOMRIGHT", -14, 12); bRem:SetText("Remove ItemID")
        bRem:SetScript("OnClick", function()
            local id = tonumber(bID:GetText())
            if not id then return end
            VRKMageDB.gearCustomWishlist[id] = nil
            bID:SetText(""); RefreshList()
            NS.Print("Removed itemID " .. id .. " from Custom Wishlist.")
        end)
    end
    wishFrame.RefreshList()
    wishFrame:Show()
end

-- 3. Custom Trigger Editor (#561)
local trFrame
function UI:OpenTriggerEditor()
    if not trFrame then
        trFrame = MakeModal("VRKMageTriggerModal", 320, 220, "|cff69ccf0Custom Missing-Buff Triggers|r")
        local bName = MakeBox(trFrame, 210, 20); bName:SetPoint("TOPLEFT", 14, -36)
        local listTxt = trFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        listTxt:SetPoint("TOPLEFT", 14, -68); listTxt:SetWidth(290); listTxt:SetJustifyH("LEFT")
        local function RefreshList()
            local lines = {}
            for _, v in pairs(VRKMageDB.customTriggers or {}) do lines[#lines + 1] = "• " .. tostring(v) end
            listTxt:SetText(#lines > 0 and table.concat(lines, "\n") or "(No custom triggers — type buff name above)")
        end
        trFrame.RefreshList = RefreshList
        local bAdd = CreateFrame("Button", nil, trFrame, "UIPanelButtonTemplate")
        bAdd:SetSize(74, 22); bAdd:SetPoint("LEFT", bName, "RIGHT", 6, 0); bAdd:SetText("Add")
        bAdd:SetScript("OnClick", function()
            local s = bName:GetText()
            if s and s ~= "" then
                VRKMageDB.customTriggers = VRKMageDB.customTriggers or {}
                VRKMageDB.customTriggers[string.lower(s)] = s
                bName:SetText(""); RefreshList()
            end
        end)
        local bClr = CreateFrame("Button", nil, trFrame, "UIPanelButtonTemplate")
        bClr:SetSize(130, 22); bClr:SetPoint("BOTTOM", 0, 12); bClr:SetText("Clear All Triggers")
        bClr:SetScript("OnClick", function() VRKMageDB.customTriggers = {}; RefreshList() end)
    end
    trFrame.RefreshList()
    trFrame:Show()
end

-- 4. Drag-Nudge ±1px / ±10px Control Pad (#309)
local nudgeFrame
local NUDGE_KEYS = { "pos", "rotPos", "abPos", "cdPos", "chanPos", "burstPos", "alertPos", "gearPos", "novaPos", "pullPos", "targetCastPos", "focusCastPos" }
local nudgeIdx = 1
function UI:OpenNudgePad()
    if not nudgeFrame then
        nudgeFrame = MakeModal("VRKMageNudgeModal", 210, 165, "|cff69ccf0Frame Nudge Pad|r")
        local bSel = CreateFrame("Button", nil, nudgeFrame, "UIPanelButtonTemplate")
        bSel:SetSize(180, 22); bSel:SetPoint("TOP", 0, -32)
        local coords = nudgeFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        coords:SetPoint("TOP", bSel, "BOTTOM", 0, -4)
        local function UpdateLbl()
            local k = NUDGE_KEYS[nudgeIdx]
            local p = VRKMageDB[k] or { x = 0, y = 0 }
            bSel:SetText("Frame: " .. k)
            coords:SetText(string.format("x=%d  y=%d  (Shift=10px)", p.x or 0, p.y or 0))
        end
        bSel:SetScript("OnClick", function() nudgeIdx = (nudgeIdx % #NUDGE_KEYS) + 1; UpdateLbl() end)
        local function Nudge(dx, dy)
            local step = (IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1
            local k = NUDGE_KEYS[nudgeIdx]
            local p = VRKMageDB[k] or { point = "CENTER", relPoint = "CENTER", x = 0, y = 0 }
            VRKMageDB[k] = { point = p.point or "CENTER", relPoint = p.relPoint or "CENTER", x = (p.x or 0) + dx * step, y = (p.y or 0) + dy * step }
            if NS.Core then NS.Core:ApplyAllSettings() end
            UpdateLbl()
        end
        local bU = CreateFrame("Button", nil, nudgeFrame, "UIPanelButtonTemplate"); bU:SetSize(44, 22); bU:SetPoint("TOP", coords, "BOTTOM", 0, -6); bU:SetText("Up"); bU:SetScript("OnClick", function() Nudge(0, 1) end)
        local bD = CreateFrame("Button", nil, nudgeFrame, "UIPanelButtonTemplate"); bD:SetSize(44, 22); bD:SetPoint("TOP", bU, "BOTTOM", 0, -24); bD:SetText("Down"); bD:SetScript("OnClick", function() Nudge(0, -1) end)
        local bL = CreateFrame("Button", nil, nudgeFrame, "UIPanelButtonTemplate"); bL:SetSize(44, 22); bL:SetPoint("RIGHT", bU, "LEFT", -6, -23); bL:SetText("Left"); bL:SetScript("OnClick", function() Nudge(-1, 0) end)
        local bR = CreateFrame("Button", nil, nudgeFrame, "UIPanelButtonTemplate"); bR:SetSize(44, 22); bR:SetPoint("LEFT", bU, "RIGHT", 6, -23); bR:SetText("Right"); bR:SetScript("OnClick", function() Nudge(1, 0) end)
        nudgeFrame.UpdateLbl = UpdateLbl
    end
    nudgeFrame.UpdateLbl()
    nudgeFrame:Show()
end

-- 5. Portal Shop & Trade Queue Window (#528–#532)
local shopQueue = {}
local shopFrame
function UI:RecordShopWhisper(sender, msg)
    if not sender or not msg then return end
    local short = string.match(sender, "^([^%-]+)") or sender
    local low = string.lower(msg)
    if string.find(low, "port", 1, true) or string.find(low, "water", 1, true) or string.find(low, "food", 1, true) then
        local exists = false
        for i = 1, #shopQueue do if shopQueue[i].name == short then shopQueue[i].msg = msg; exists = true; break end end
        if not exists then shopQueue[#shopQueue + 1] = { name = short, msg = msg } end
        if #shopQueue > 8 then table.remove(shopQueue, 1) end
        if shopFrame and shopFrame:IsShown() then shopFrame.Refresh() end

        -- Optional Auto-Reply & Auto-Invite (#529, #530 — both OFF by default!)
        if VRKMageDB and VRKMageDB.autoReplyPort and string.find(low, "port", 1, true) then
            local inInst = IsInInstance and select(1, pcall(IsInInstance)) and NS.Readable(select(2, pcall(IsInInstance)))
            local reply = (inInst == true) and "In dungeon right now, sorry!" or "Portals ready (SW/IF/Darn) — whisper 'inv port'!"
            pcall(SendChatMessage, reply, "WHISPER", nil, short)
        end
        if VRKMageDB and VRKMageDB.autoInvitePort and string.find(low, "inv port", 1, true) and not (InCombatLockdown and InCombatLockdown()) then
            if C_PartyInfo and C_PartyInfo.InviteUnit then pcall(C_PartyInfo.InviteUnit, short)
            elseif InviteUnit then pcall(InviteUnit, short) end
        end
    end
end

function UI:OpenPortalShop()
    if not shopFrame then
        shopFrame = MakeModal("VRKMageShopModal", 330, 260, "|cff55ccffPortal Shop & Trade Queue|r")
        local rows = {}
        for i = 1, 8 do
            local y = -34 - (i - 1) * 22
            local lbl = shopFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("TOPLEFT", 12, y - 3); lbl:SetWidth(205); lbl:SetJustifyH("LEFT"); lbl:SetWordWrap(false)
            local bInv = CreateFrame("Button", nil, shopFrame, "UIPanelButtonTemplate")
            bInv:SetSize(38, 18); bInv:SetPoint("TOPRIGHT", -52, y); bInv:SetText("Inv")
            local bW = CreateFrame("Button", nil, shopFrame, "UIPanelButtonTemplate")
            bW:SetSize(34, 18); bW:SetPoint("TOPRIGHT", -12, y); bW:SetText("W")
            bInv:Hide(); bW:Hide(); lbl:Hide()
            rows[i] = { lbl = lbl, bInv = bInv, bW = bW }
        end
        local emptyTxt = shopFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        emptyTxt:SetPoint("TOPLEFT", 14, -40); emptyTxt:SetText("(Queue empty — whispers for port/water appear here)")
        local function Refresh()
            emptyTxt:SetShown(#shopQueue == 0)
            for i = 1, 8 do
                local r, e = rows[i], shopQueue[i]
                if e then
                    r.lbl:SetText(i .. ". " .. e.name .. ": " .. NS.UTF8Sub(e.msg, 22)); r.lbl:Show()
                    r.bInv:SetScript("OnClick", function()
                        if not (InCombatLockdown and InCombatLockdown()) then
                            if C_PartyInfo and C_PartyInfo.InviteUnit then pcall(C_PartyInfo.InviteUnit, e.name)
                            elseif InviteUnit then pcall(InviteUnit, e.name) end
                        end
                    end)
                    r.bW:SetScript("OnClick", function()
                        if ChatFrame_SendTell then pcall(ChatFrame_SendTell, e.name) end
                    end)
                    r.bInv:Show(); r.bW:Show()
                else
                    r.lbl:Hide(); r.bInv:Hide(); r.bW:Hide()
                end
            end
        end
        shopFrame.Refresh = Refresh
        local bAd = CreateFrame("Button", nil, shopFrame, "UIPanelButtonTemplate")
        bAd:SetSize(140, 22); bAd:SetPoint("BOTTOMLEFT", 14, 12); bAd:SetText("Post /2 Ad")
        bAd:SetScript("OnClick", function() pcall(SendChatMessage, "WTS Mage Portals (SW/IF/Darn) & Conjured Water/Food — pst!", "CHANNEL", nil, 2) end)
        local bClr = CreateFrame("Button", nil, shopFrame, "UIPanelButtonTemplate")
        bClr:SetSize(140, 22); bClr:SetPoint("BOTTOMRIGHT", -14, 12); bClr:SetText("Clear Queue")
        bClr:SetScript("OnClick", function() wipe(shopQueue); Refresh() end)
    end
    shopFrame.Refresh()
    shopFrame:Show()
end

-- 6. Gear Set Comparator (#457)
function UI:CompareSets(setA, setB)
    local ss = VRKMageDB and VRKMageDB.specSets
    if not ss or not ss[setA] or not ss[setB] then
        NS.Print("Usage: /vrkmage comparesets <SetA> <SetB> (check /vrkmage sets)")
        return
    end
    local function SumSet(tbl)
        local total = 0
        for _, key in pairs(tbl) do
            local id = tonumber(string.match(tostring(key), "^(%d+)"))
            if id and NS.GearAdvisor then
                local sc = NS.GearAdvisor:ScoreItem("item:" .. id)
                if sc then total = total + (sc.score or 0) end
            end
        end
        return total
    end
    local sA, sB = SumSet(ss[setA]), SumSet(ss[setB])
    NS.Print(string.format("|cff69ccf0Set Compare:|r %s (%.1f) vs %s (%.1f) -> Delta: %+.1f", setA, sA, setB, sB, sB - sA))
end

-- 7. Profile Backup Rollback (#566) & Factory Reset Single Tab (#565)
function UI:PrintBackups()
    local bk = VRKMageDB and VRKMageDB.profileBackups
    if not bk or #bk == 0 then NS.Print("No profile backups saved yet."); return end
    NS.Print("|cffc084ff=== Profile Backups ===|r (Use /vrkmage rollback <#> )")
    for i = 1, #bk do
        NS.Print(string.format("  %d. v%s (%s) scale=%.1f spec=%s", i, tostring(bk[i].ver), tostring(bk[i].t), tonumber(bk[i].scale) or 1.0, tostring(bk[i].specOverride)))
    end
end

function UI:RollbackBackup(idx)
    idx = tonumber(idx) or 1
    local bk = VRKMageDB and VRKMageDB.profileBackups and VRKMageDB.profileBackups[idx]
    if not bk then NS.Print("No backup #" .. tostring(idx) .. " found."); return end
    if bk.scale then VRKMageDB.scale = bk.scale end
    if bk.specOverride then VRKMageDB.specOverride = bk.specOverride end
    if NS.Core then NS.Core:ApplyAllSettings() end
    NS.Print(string.format("Rolled back profile backup #%d (from v%s, %s).", idx, tostring(bk.ver), tostring(bk.t)))
end

local TAB_RESET_KEYS = {
    procs  = { "procMissileBarrage", "procClearcasting", "procPoM", "procFireFrost", "procMultiShow", "screenPulse", "screenFlashCombatOnly", "flashStyle", "soundKey" },
    rot    = { "showRotation", "combatOnlyRot", "rotAutoAoE", "rotShowThird", "rotDownrankTips", "rotHoldOnCC", "rotCoach", "showHistoryStrip", "rotConserveStacks", "rotAoEThreshold" },
    hud    = { "showArcaneBlast", "show5SRBar", "showChannelBar", "showBurstBar", "showCastBar", "showCooldownStrip", "combatOnlyCD", "cdShowExtra", "cdShowItems", "cdShowRacials", "cdReadyFlash", "cdIconOnly", "cdSortReadyFirst", "showPortalBar", "showRangeBadge", "showPullBar", "showNovaBar", "showScrollBtn", "oocFade" },
    alerts = { "alertBuffs", "alertMana", "alertInterrupt", "alertDefensives", "alertPoly", "alertDecurse", "alertWand", "alertDrinkDone", "alertOOC", "alertPartyWater", "alertThreat", "alertHealerMana", "alertTankPullGrace", "alertBossFinalBurn", "alertOilReminder", "alertDrown", "alertDazed", "alertHeartbeat", "lowManaPct" },
    gear   = { "gearTooltips", "gearLootRoll", "gearPopup", "gearOffSpec", "gearMerchantArrows", "gearCharScore", "gearIgnoreEnchants" },
    v6     = { "showManaGraph", "showTargetCastBar", "showFocusCastBar", "showGCDBar", "showCursorRing", "showPlayerThinBars", "showCDReadyPopup", "showXPWidget", "showMiniDock", "showPartyMana", "rotNativeGlow", "enableTTS", "autoThankTip", "autoReplyPort", "autoInvitePort", "hudTheme", "barTexture", "hudFont" },
}

function UI:ResetTab(tabName)
    local keys = TAB_RESET_KEYS[string.lower(tabName or "")]
    if not keys or not NS.DEFAULTS or not VRKMageDB then
        NS.Print("Usage: /vrkmage resettab procs|rot|hud|alerts|gear|v6")
        return
    end
    for i = 1, #keys do
        local k = keys[i]
        VRKMageDB[k] = NS.DeepCopy(NS.DEFAULTS[k])
    end
    if NS.Core then NS.Core:ApplyAllSettings() end
    if NS.Options and NS.Options.frame and NS.Options.frame:IsShown() then NS.Options:Refresh() end
    NS.Print("Reset tab |cff69ccf0" .. tabName .. "|r to default values.")
end
