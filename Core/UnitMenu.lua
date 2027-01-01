local _, ns = ...

-- Every menu the target frame opens (TargetFrame_OpenMenu, Mainline/TargetFrame.lua:630-680): NPCs, friendly and enemy players, party and raid members, plus the focus and boss frames. FIND targets any unit by its exact name, so players count too. FRIEND is the menu a right-click on a player name in chat opens (ItemRefHandlers.lua:41-42), which the friends and /who lists share.
local UNIT_MENU_TAGS = {
    "MENU_UNIT_FRIEND",
    "MENU_UNIT_TARGET",
    "MENU_UNIT_PLAYER",
    "MENU_UNIT_ENEMY_PLAYER",
    "MENU_UNIT_PARTY",
    "MENU_UNIT_RAID_PLAYER",
    "MENU_UNIT_FOCUS",
    "MENU_UNIT_BOSS",
}

-- Blizzard's unit menus open with the unit's name as their first element (UnitPopupShared.lua:110-125), so Target Finder's entries go right under it.
local FIRST_ENTRY = 2

local TARGET_NOW_LABEL = "Target Now"
local COMBAT_BLOCK = "Unavailable in combat."

local targetOverlay

local function targetNowHelp(name)
    return "Tries to target " .. name .. " right now."
end

local function hideOverlay()
    if not targetOverlay then return end
    targetOverlay.host = nil
    targetOverlay.menu = nil
    targetOverlay.entry = nil
    targetOverlay.targetName = nil
    targetOverlay:ClearAllPoints()
    targetOverlay:Hide()
end

local function syncOverlayLayer(overlay)
    local host, menu = overlay.host, overlay.menu
    if not host or not menu then return end
    overlay:SetFrameStrata(menu:GetFrameStrata())
    overlay:SetFrameLevel(math.max(menu:GetFrameLevel() + 21, host:GetFrameLevel() + 1))
end

-- TargetUnit is protected (TargetScriptDocumentation.lua:197-206) and Blizzard's own Target entry hides when a menu carries no unit (UnitPopupSharedButtonMixins.lua:371-373). InsecureActionButtonTemplate (SecureTemplates.xml:13-18) runs SecureActionButton_OnClick out of combat without being a protected frame, so an addon-owned overlay over the menu row executes /targetexact cleanly and can still hide if combat starts while the menu is open. useOnKeyDown = false keeps LeftButtonUp working when ActionButtonUseKeyDown is on (SecureTemplates.lua:792-811).
local function getTargetOverlay()
    if targetOverlay then return targetOverlay end
    local overlay = CreateFrame("Button", nil, UIParent, "InsecureActionButtonTemplate")
    overlay:RegisterForClicks("LeftButtonUp")
    overlay:SetAttribute("useOnKeyDown", false)
    overlay:SetAttribute("type", "macro")
    overlay:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    overlay:Hide()

    overlay:SetScript("OnEnter", function(self)
        if not self.targetName then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip, TARGET_NOW_LABEL)
        GameTooltip_AddNormalLine(GameTooltip, targetNowHelp(self.targetName))
        if InCombatLockdown() then
            GameTooltip_AddErrorLine(GameTooltip, COMBAT_BLOCK)
        end
        GameTooltip:Show()
    end)
    overlay:SetScript("OnLeave", GameTooltip_Hide)

    -- PostClick runs after InsecureActionButtonTemplate's secure OnClick without replacing it.
    overlay:SetScript("PostClick", function(self)
        local menu, entry = self.menu, self.entry
        hideOverlay()
        if InCombatLockdown() then
            UIErrorsFrame:AddExternalErrorMessage(COMBAT_BLOCK)
        else
            PlaySound(MenuVariants.GetButtonSoundKit())
        end
        -- A response closes the menu in Blizzard's own code, because menu:Close() from here taints the list under it (Menu.lua:2376).
        if menu then menu:SendResponse(entry, MenuResponse.Close) end
    end)

    -- Menu.lua raises the menu's frame level right before Show (Menu.lua:2531-2532), after element initializers run, so OnShow aligns the overlay above the row and OnClose clears it before teardown.
    EventRegistry:RegisterCallback("MenuProxy.OnShow", function(_, menu)
        if targetOverlay and targetOverlay.menu == menu then
            syncOverlayLayer(targetOverlay)
        end
    end)
    EventRegistry:RegisterCallback("MenuProxy.OnClose", function(_, menu)
        if targetOverlay and targetOverlay.menu == menu then
            hideOverlay()
        end
    end)

    targetOverlay = overlay
    return overlay
end

local function usable(name)
    if not name or name == "" or name == UNKNOWN then return nil end
    return name
end

-- A chat name, as its player link carries it, or nil when the client hides it. Ambiguate drops the player's own realm the way chat shows the name (ChatFrameUtil.lua:1096), so it matches what UnitName gives for the same player, while another realm's name keeps its realm.
local function chatName(name)
    if not ns.CanAccess(name) or type(name) ~= "string" then return nil end
    return usable(ns.Trim(Ambiguate(name, "none")))
end

-- Blizzard fills contextData.name with the RAID_TARGET_ICON string for NPC target menus, so a menu with a unit reads the name from the unit token. A chat name opens the menu with a name and no unit (FriendsFrame_ShowDropdown, Camelot/FriendsFrame.lua:199-221), so that name is used.
local function menuName(context)
    local unit = context.unit
    if not unit then return chatName(context.name) end
    if not UnitExists(unit) then return nil end
    return usable(ns.ReadableName(unit))
end

-- Defer past the click so the menu tears down before the action writes a macro.
local function menuButton(label, help, action)
    local button = MenuUtil.CreateButton(label, function()
        C_Timer.After(0, action)
        -- Close, because the default CloseAll reads this entry first and taints the list under the menu (Menu.lua:2325).
        return MenuResponse.Close
    end)
    button:SetTooltip(function(tooltip)
        GameTooltip_SetTitle(tooltip, label)
        GameTooltip_AddNormalLine(tooltip, help)
    end)
    return button
end

-- Chat, friends and /who menus carry no unit, so Blizzard hides its own Target button. Target Now sits over the menu row with InsecureActionButtonTemplate out of combat, and greys out in combat with why in its tooltip.
local function targetNowButton(name)
    local button = MenuUtil.CreateButton(TARGET_NOW_LABEL)
    button:SetEnabled(function() return not InCombatLockdown() end)
    button:SetTooltip(function(tooltip)
        GameTooltip_SetTitle(tooltip, TARGET_NOW_LABEL)
        GameTooltip_AddNormalLine(tooltip, targetNowHelp(name))
        if InCombatLockdown() then
            GameTooltip_AddErrorLine(tooltip, COMBAT_BLOCK)
        end
    end)
    button:AddInitializer(function(frame, entry, menu)
        if InCombatLockdown() then
            hideOverlay()
            return
        end
        local overlay = getTargetOverlay()
        overlay.host = frame
        overlay.menu = menu
        overlay.entry = entry
        overlay.targetName = name
        overlay:SetAttribute("macrotext", "/targetexact " .. name)
        overlay:ClearAllPoints()
        overlay:SetAllPoints(frame)
        syncOverlayLayer(overlay)
        overlay:Show()
    end)
    button:AddResetter(function(frame)
        if targetOverlay and targetOverlay.host == frame then
            hideOverlay()
        end
    end)
    return button
end

-- A tracked unit offers Untrack, which looks the row up at click time, because a quest sync may refill rows while the menu is open. An empty list offers Find Target. Otherwise Find First puts the unit in row 1 and Add to List under the last row. A unitless menu (chat, friends and /who) also offers Target Now.
local function menuButtons(name, canTarget)
    local buttons
    if ns.SlotForName(name) then
        buttons = { menuButton("Untrack", "Takes " .. name .. " off the FIND list.", function() ns.RemoveFinder(ns.SlotForName(name)) end) }
    elseif next(ns.targets) == nil then
        buttons = { menuButton("Find Target", "Puts " .. name .. " on the FIND list, so FIND targets it.", function() ns.AddFinder(name) end) }
    else
        buttons = {
            menuButton("Find First", "Puts " .. name .. " in row 1, so FIND targets it before the rest.", function() ns.AddFinder(name) end),
            menuButton("Add to List", "Puts " .. name .. " under the last row, so FIND targets it once no row above it is in range.", function() ns.AddFinder(name, true) end),
        }
    end
    if canTarget then
        buttons[#buttons + 1] = targetNowButton(name)
    end
    return buttons
end

-- Insert is the description's own method that CreateButton appends with (Menu.lua:427), here given the index under the title. Menu.PopulateDescription runs this after Blizzard's generator, so the title is already in place.
local function appendMenu(_, root, context)
    if not context then return end
    local name = menuName(context)
    if not name then return end

    local buttons = menuButtons(name, not context.unit and not name:find("[\r\n]"))
    root:Insert(MenuUtil.CreateTitle(ns.title), FIRST_ENTRY)
    for i, button in ipairs(buttons) do root:Insert(button, FIRST_ENTRY + i) end
    root:Insert(MenuUtil.CreateDivider(), FIRST_ENTRY + #buttons + 1)
end

function ns.RegisterUnitMenus()
    for _, tag in ipairs(UNIT_MENU_TAGS) do
        Menu.ModifyMenu(tag, appendMenu)
    end
end
