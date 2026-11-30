-- Blessings Flyout
-- Recreates the Paladin "Blessings" flyout from the WoW Forever beta.
--
-- Put it on your action bar:
--   /bfly macro             puts a "Blessings" button on your cursor;
--                           drop it in any action bar slot
--   Click that slot (or press its keybind) to open the flyout of every
--   blessing you have learned, then click a blessing to cast it.
--
-- Other commands:
--   /bfly up|down|left|right  which way the flyout opens
--   /bfly scale 1.2           size of the flyout buttons
--   /bfly reset               reset direction, size and position
--
-- If the macro isn't on a bar, a free-floating Blessings button is shown
-- instead (shift-drag it to move it).

local ADDON = ...

local _, playerClass = UnitClass("player")
if playerClass ~= "PALADIN" then return end

-- Blessings in the flyout, in this order. Only the ones you have learned
-- are shown. Delete a line to leave that blessing out.
local BLESSINGS = {
    "Blessing of Might",
    "Blessing of Kings",
    "Blessing of Wisdom",
    "Blessing of Freedom",
    "Blessing of Protection",
    "Blessing of Sacrifice",
    "Greater Blessing of Might",
    "Greater Blessing of Kings",
    "Greater Blessing of Wisdom",
}

local MACRO_NAME = "Blessings"
local MACRO_BODY = "/click BlessingsFlyoutMain"

local SIZE, GAP = 36, 4
local DEFAULT_ICON = "Interface\\Icons\\Spell_Magic_MageArmor"
local QUESTION_MARK = 134400

-- Blizzard's action bar buttons, searched for the Blessings macro.
local BAR_BUTTONS = {
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
    "MultiBarRightButton", "MultiBarLeftButton",
    "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}

local DIRS = {
    UP    = { anchor = "BOTTOM", rel = "TOP",    dx = 0,  dy = 1,  rot = 0 },
    DOWN  = { anchor = "TOP",    rel = "BOTTOM", dx = 0,  dy = -1, rot = math.pi },
    LEFT  = { anchor = "RIGHT",  rel = "LEFT",   dx = -1, dy = 0,  rot = math.pi / 2 },
    RIGHT = { anchor = "LEFT",   rel = "RIGHT",  dx = 1,  dy = 0,  rot = -math.pi / 2 },
}

local wanted = {}
for i, name in ipairs(BLESSINGS) do wanted[name] = i end

local db
local pending = false       -- layout waiting for combat to end
local pendingIcon = false   -- macro icon waiting for combat to end
local barButton             -- the action bar button holding the macro, if any

local function Print(msg)
    print("|cfff58cbaBlessings Flyout:|r " .. msg)
end

local function SpellTexture(spell)
    if not spell then return end
    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(spell)
    end
    return GetSpellTexture and GetSpellTexture(spell)
end

-- Give a button the look of an action bar button.
local function Skin(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    b:SetNormalTexture("Interface\\Buttons\\UI-Quickslot2")
    local normal = b:GetNormalTexture()
    normal:ClearAllPoints()
    normal:SetPoint("CENTER", 0, -1)
    normal:SetSize(SIZE * 1.83, SIZE * 1.83)

    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
end

-- The little flyout arrow Blizzard draws on flyout buttons.
local function MakeArrow(parent)
    local arrow = parent:CreateTexture(nil, "OVERLAY")
    if not pcall(arrow.SetAtlas, arrow, "UI-HUD-ActionBar-Flyout", true) then
        arrow:SetTexture("Interface\\Buttons\\ActionBarFlyoutButton")
        arrow:SetTexCoord(0.625, 0.984375, 0.7421875, 0.828125)
        arrow:SetSize(23, 11)
    end
    return arrow
end

---------------------------------------------------------------------------
-- The "Blessings" button. The macro on your bar clicks this; when the
-- macro isn't on a bar, this button is shown on screen instead.
---------------------------------------------------------------------------
local main = CreateFrame("Button", "BlessingsFlyoutMain", UIParent, "SecureHandlerClickTemplate")
main:SetSize(SIZE, SIZE)
main:SetFrameStrata("HIGH")
main:SetClampedToScreen(true)
main:SetMovable(true)
main:RegisterForClicks("AnyUp", "AnyDown")
main:RegisterForDrag("LeftButton")
Skin(main)
main.icon:SetTexture(DEFAULT_ICON)
main.arrow = MakeArrow(main)

-- The row of blessings. Opening and closing it happens in secure code,
-- so it works in combat.
local flyout = CreateFrame("Frame", "BlessingsFlyoutPanel", UIParent, "SecureFrameTemplate")
flyout:SetFrameStrata("DIALOG")
flyout:Hide()

main:SetFrameRef("flyout", flyout)
main:SetAttribute("_onclick", [=[
    if down then return end
    local f = self:GetFrameRef("flyout")
    if f:IsShown() then f:Hide() else f:Show() end
]=])

main:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Blessings")
    GameTooltip:AddLine("Click to choose a blessing.", 1, 1, 1)
    GameTooltip:AddLine("Shift-drag to move. Type /bfly macro to put it on your action bar.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
main:SetScript("OnLeave", GameTooltip_Hide)

main:SetScript("OnDragStart", function(self)
    if IsShiftKeyDown() and not InCombatLockdown() then
        self:StartMoving()
    end
end)
main:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    db.point = { point, relPoint, x, y }
end)

-- Arrow drawn on top of the action bar slot that holds the macro.
local barArrowFrame = CreateFrame("Frame", nil, UIParent)
barArrowFrame:SetFrameStrata("HIGH")
barArrowFrame:EnableMouse(false)
barArrowFrame:Hide()
local barArrow = MakeArrow(barArrowFrame)

---------------------------------------------------------------------------
-- The macro on your bar
---------------------------------------------------------------------------
local function MacroIndex()
    local idx = GetMacroIndexByName(MACRO_NAME)
    if idx and idx > 0 then return idx end
end

-- Show the last blessing you used as the macro's icon, like the beta did.
local function UpdateMacroIcon()
    if InCombatLockdown() then
        pendingIcon = true
        return
    end
    pendingIcon = false
    local idx = MacroIndex()
    if not idx then return end
    local tex = SpellTexture(db and db.last) or QUESTION_MARK
    local _, currentIcon = GetMacroInfo(idx)
    if currentIcon ~= tex then
        EditMacro(idx, MACRO_NAME, tex, MACRO_BODY)
    end
end

local function GetButtonSlot(btn)
    local slot = btn.action
    if type(slot) ~= "number" and btn.GetAttribute then
        slot = btn:GetAttribute("action")
    end
    if type(slot) ~= "number" and btn.CalculateAction then
        slot = btn:CalculateAction()
    end
    return type(slot) == "number" and slot or nil
end

-- Find the action bar button that holds the Blessings macro.
local function FindBarButton()
    local idx = MacroIndex()
    if not idx then return end
    for _, prefix in ipairs(BAR_BUTTONS) do
        for i = 1, 12 do
            local btn = _G[prefix .. i]
            if btn and btn:IsVisible() then
                local slot = GetButtonSlot(btn)
                if slot and HasAction(slot) then
                    local kind, id = GetActionInfo(slot)
                    if kind == "macro" and (id == idx or GetActionText(slot) == MACRO_NAME) then
                        return btn
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- One button per blessing
---------------------------------------------------------------------------
local buttons = {}

local function SetMainIcon(spellName)
    main.icon:SetTexture(SpellTexture(spellName) or DEFAULT_ICON)
end

for i = 1, #BLESSINGS do
    local b = CreateFrame("Button", "BlessingsFlyoutButton" .. i, flyout, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "spell")
    Skin(b)

    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints(b.icon)

    b:SetScript("OnEnter", function(self)
        if not self.spellID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.spellID)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)

    -- Remember the last blessing used and show it on the button.
    b:HookScript("PostClick", function(self, _, down)
        if down or not self.spellName then return end
        db.last = self.spellName
        SetMainIcon(self.spellName)
        UpdateMacroIcon()
    end)

    -- Close the flyout after a blessing is clicked (secure, so it works in combat).
    SecureHandlerWrapScript(b, "OnClick", main, [=[
        if not down then self:GetParent():Hide() end
    ]=])

    b:Hide()
    buttons[i] = b
end

---------------------------------------------------------------------------
-- Find the blessings you have learned
---------------------------------------------------------------------------
local function ScanSpellbook()
    local known = {}
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = Enum.SpellBookSpellBank.Player
        local SPELL = Enum.SpellBookItemType.Spell
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info then
                local first = info.itemIndexOffset + 1
                local last = info.itemIndexOffset + info.numSpellBookItems
                for slot = first, last do
                    local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                    -- Unlearned spells show in the spellbook as "future" spells; skip them.
                    if item and item.itemType == SPELL and item.name and wanted[item.name] then
                        known[item.name] = item.spellID or item.actionID
                    end
                end
            end
        end
    elseif C_Spell and C_Spell.GetSpellInfo then
        for _, name in ipairs(BLESSINGS) do
            local info = C_Spell.GetSpellInfo(name)
            if info and IsPlayerSpell(info.spellID) then
                known[name] = info.spellID
            end
        end
    end
    return known
end

---------------------------------------------------------------------------
-- Lay out the flyout
---------------------------------------------------------------------------
local function Build()
    if not db then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false

    local known = ScanSpellbook()
    local d = DIRS[db.dir] or DIRS.UP
    local n, firstName = 0, nil

    flyout:SetScale(db.scale)

    for i, name in ipairs(BLESSINGS) do
        local b = buttons[i]
        local id = known[name]
        if id then
            n = n + 1
            firstName = firstName or name
            b.spellName, b.spellID = name, id
            b:SetAttribute("spell", name)
            b.icon:SetTexture(SpellTexture(id) or SpellTexture(name))
            local offset = (n - 1) * (SIZE + GAP)
            b:ClearAllPoints()
            b:SetPoint(d.anchor, flyout, d.anchor, d.dx * offset, d.dy * offset)
            b:Show()
        else
            b.spellName, b.spellID = nil, nil
            b:SetAttribute("spell", nil)
            b:Hide()
        end
    end

    local length = math.max(n, 1) * SIZE + math.max(n - 1, 0) * GAP
    if d.dx == 0 then
        flyout:SetSize(SIZE, length)
    else
        flyout:SetSize(length, SIZE)
    end

    -- Open out of the action bar slot if the macro is on a bar,
    -- otherwise out of the floating button.
    barButton = FindBarButton()
    local anchorTo = barButton or main

    flyout:ClearAllPoints()
    flyout:SetPoint(d.anchor, anchorTo, d.rel, d.dx * GAP, d.dy * GAP)

    if barButton then
        main:SetAlpha(0)
        main:EnableMouse(false)
        barArrowFrame:ClearAllPoints()
        barArrowFrame:SetAllPoints(barButton)
        barArrowFrame:SetFrameLevel(barButton:GetFrameLevel() + 5)
        barArrow:ClearAllPoints()
        barArrow:SetPoint("CENTER", barArrowFrame, d.rel, -d.dx * 3, -d.dy * 3)
        barArrow:SetRotation(d.rot)
        barArrowFrame:Show()
    else
        main:SetAlpha(1)
        main:EnableMouse(true)
        barArrowFrame:Hide()
        main.arrow:ClearAllPoints()
        main.arrow:SetPoint("CENTER", main, d.rel, -d.dx * 3, -d.dy * 3)
        main.arrow:SetRotation(d.rot)
    end

    if not (db.last and known[db.last]) then
        db.last = firstName
    end
    SetMainIcon(db.last)
    UpdateMacroIcon()

    if n > 0 then main:Show() else main:Hide() end
end

local function UpdateCooldowns()
    if not flyout:IsShown() then return end
    for _, b in ipairs(buttons) do
        if b.spellName and b:IsShown() then
            pcall(function()
                local cd = C_Spell.GetSpellCooldown(b.spellName)
                if cd then b.cd:SetCooldown(cd.startTime, cd.duration) end
            end)
        end
    end
end
flyout:SetScript("OnShow", UpdateCooldowns)

local function RestorePosition()
    if InCombatLockdown() then
        pending = true
        return
    end
    local p = db.point
    main:ClearAllPoints()
    main:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    main:SetScale(db.scale)
end

---------------------------------------------------------------------------
-- Put the macro on the cursor so it can be dropped on a bar
---------------------------------------------------------------------------
local function PickUpMacro()
    local idx = MacroIndex()
    if not idx then
        local icon = SpellTexture(db.last) or QUESTION_MARK
        idx = CreateMacro(MACRO_NAME, icon, MACRO_BODY, true)
        if not idx then
            Print("couldn't make the macro, your character macros may be full. Delete one and try again.")
            return
        end
    end
    PickupMacro(idx)
    Print("drop the Blessings button into any action bar slot.")
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local DEFAULTS = { dir = "UP", scale = 1, point = { "CENTER", "CENTER", 0, -150 } }

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
events:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
events:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
events:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
events:RegisterEvent("UPDATE_MACROS")

local queued = false
local function QueueBuild()
    -- Several of these events fire in bursts; lay out once per burst.
    if queued then return end
    queued = true
    C_Timer.After(0.1, function()
        queued = false
        Build()
    end)
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        BlessingsFlyoutDB = BlessingsFlyoutDB or {}
        db = BlessingsFlyoutDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        RestorePosition()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then
            RestorePosition()
            Build()
        elseif pendingIcon then
            UpdateMacroIcon()
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        UpdateCooldowns()
    elseif event == "PLAYER_ENTERING_WORLD" then
        QueueBuild()
        if db and not db.hinted and not MacroIndex() then
            db.hinted = true
            Print("type |cffffff00/bfly macro|r to put the Blessings button on your action bar.")
        end
    else
        QueueBuild()
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_BLESSINGSFLYOUT1 = "/bfly"
SLASH_BLESSINGSFLYOUT2 = "/blessings"
SlashCmdList.BLESSINGSFLYOUT = function(msg)
    local cmd, arg = strtrim(msg or ""):lower():match("^(%S*)%s*(.-)$")
    if InCombatLockdown() then
        Print("can't do that in combat.")
        return
    end
    if cmd == "macro" or cmd == "bar" then
        PickUpMacro()
    elseif DIRS[cmd:upper()] then
        db.dir = cmd:upper()
        Build()
        Print("flyout now opens " .. cmd .. ".")
    elseif cmd == "scale" and tonumber(arg) then
        db.scale = math.min(math.max(tonumber(arg), 0.5), 2)
        main:SetScale(db.scale)
        Build()
        Print("scale set to " .. db.scale .. ".")
    elseif cmd == "reset" then
        db.point = { unpack(DEFAULTS.point) }
        db.scale, db.dir = 1, "UP"
        RestorePosition()
        Build()
        Print("reset.")
    else
        Print("/bfly macro puts the Blessings button on your cursor for your action bar. " ..
              "Also: /bfly up | down | left | right, /bfly scale 0.5-2, /bfly reset.")
    end
end
