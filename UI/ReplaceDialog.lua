local _, ns = ...

-- Asks before a unit added from the menu or /tf add takes the place of a name the player chose, the one case where adding removes something the player cares about. Auto quest rows make way without it. A dialog in Blizzard's dialog chrome: DialogBorderTemplate, DialogHeaderTemplate with the title and UIPanelCloseButton 2 px in from the corner (Blizzard_Channels/Mainline/CreateChannelPopup.xml:72-75), the body 40 from the top and 24 in from the sides, Replace in the bottom-right corner with Cancel 8 to its left. Built on first use.
local WIDTH = 400
local SIDE, TOP, SECTION, ROW, GAP = 24, 40, 24, 24, 8

local dialog

-- "A", "A and B", "A, B and C".
local function joinNames(entries)
    local names = {}
    for i, entry in ipairs(entries) do names[i] = entry.name end
    if #names == 1 then return names[1] end
    return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

local function build()
    dialog = CreateFrame("Frame", "TargetFinderReplaceDialog", UIParent)
    dialog:SetWidth(WIDTH)
    CreateFrame("Frame", nil, dialog, "DialogBorderTemplate")
    CreateFrame("Frame", nil, dialog, "DialogHeaderTemplate"):Setup(ns.title)

    -- UIPanelCloseButton_OnClick goes through HideUIPanel, which refuses insecure callers in combat.
    local close = CreateFrame("Button", nil, dialog, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() dialog:Hide() end)

    dialog.text = ns.CreateText(dialog, GameFontHighlight)
    dialog.text:SetPoint("TOPLEFT", SIDE, -TOP)
    dialog.text:SetWidth(WIDTH - 2 * SIDE)
    dialog.text:SetSpacing(4)

    dialog.replace = ns.CreateButton(dialog, REPLACE)
    dialog.replace:SetPoint("BOTTOMRIGHT", -SIDE, SIDE)
    local cancel = ns.CreateButton(dialog, CANCEL)
    cancel:SetPoint("RIGHT", dialog.replace, "LEFT", -GAP, 0)
    cancel:SetScript("OnClick", function() dialog:Hide() end)

    ns.MakeMovable(dialog, "TargetFinderReplaceDialog", "DIALOG")
end

-- name is the unit being added, removed the rows that make room for it, and accept runs on Replace.
function ns.ConfirmReplace(name, removed, accept)
    if not dialog then build() end
    dialog.text:SetText(("FIND has no room left for %s. Replace %s with it?"):format(name, joinNames(removed)))
    local height = TOP + math.ceil(dialog.text:GetStringHeight()) + SECTION + ROW + SIDE
    dialog:SetHeight(math.ceil(height / 8) * 8)
    dialog.replace:SetScript("OnClick", function()
        dialog:Hide()
        accept()
    end)
    dialog:Show()
end
