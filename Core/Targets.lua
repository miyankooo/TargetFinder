local _, ns = ...

local MAX_TARGETS = ns.MAX_TARGETS

-- The open window already shows each change, so chat only speaks for changes made while it is closed. That is one line, ending with the bar reminder after an addition while FIND still needs one.
local function report(text, remind)
    if ns.PanelShown() then return end
    local hint = remind and ns.MacroHint()
    ns.Print(hint and (text .. " " .. hint) or text)
end

-- The list is full once FIND has no room for another row (ns.FinderFits) or every slot is taken. Quest rows the list filled itself make way first, the lowest one first, since the next quest sync puts back what still fits. A name the player added and a quest row they pinned count as chosen.
local function isAuto(entry)
    return entry.quest and not entry.pinned
end

-- The rows in slot order, without the slot being rewritten.
local function rows(except)
    local list = {}
    for slot = 1, MAX_TARGETS do
        if slot ~= except and ns.targets[slot] then list[#list + 1] = ns.targets[slot] end
    end
    return list
end

local function fitsWith(list, name)
    if #list >= MAX_TARGETS then return false end
    list[#list + 1] = { name = name }
    local fits = ns.FinderFits(list)
    list[#list] = nil
    return fits
end

-- The row that leaves next: the lowest auto quest row, else the lowest row. autoOnly stops before a chosen one.
local function nextToLeave(list, autoOnly)
    for i = #list, 1, -1 do
        if isAuto(list[i]) then return i end
    end
    if not autoOnly and #list > 0 then return #list end
end

-- Takes rows off list until name fits beside them. Returns what it took and whether name fits.
local function makeRoom(list, name, autoOnly)
    local taken = {}
    while not fitsWith(list, name) do
        local index = nextToLeave(list, autoOnly)
        if not index then return taken, false end
        taken[#taken + 1] = table.remove(list, index)
    end
    return taken, true
end

-- Find Target and Find First put the name in row 1, so FIND prefers what the player just picked. Add to List, last, puts it under the last row. The rows close up around it. On a full list auto quest rows make way on their own, while a chosen name leaves only once the replace dialog confirms it, and confirmed skips the dialog. It reruns on accept, so it acts on the list as it is then.
function ns.AddFinder(name, last, confirmed)
    if ns.SlotForName(name) then
        ns.Print(name .. " is already tracked.")
        return
    end

    local list = rows()
    local taken, fits = makeRoom(list, name)
    if not fits then
        ns.Print(name .. " is too long for FIND.")
        return
    end
    if not confirmed then
        for _, entry in ipairs(taken) do
            if not isAuto(entry) then
                ns.ConfirmReplace(name, taken, function() ns.AddFinder(name, last, true) end)
                return
            end
        end
    end

    table.insert(list, last and #list + 1 or 1, ns.MakeEntry(name))
    ns.WipeTargets()
    for i, entry in ipairs(list) do ns.targets[i] = entry end

    ns.WriteFinderMacro()
    report("Tracking " .. name .. ".", true)
    ns.ShowFinder()
end

function ns.RemoveFinder(slot)
    local removed = ns.targets[slot]
    if not removed then return end
    ns.targets[slot] = nil
    ns.WriteFinderMacro()
    report("Removed " .. removed.name .. ".")
end

-- A row dragged to another place in the window. The rows between move one step toward the gap it left, empty rows included, so the rest keep their order. A quest NPC stays a quest NPC, so the quest log can still swap it out.
function ns.MoveTarget(from, to)
    if from == to or not ns.targets[from] then return end
    local list = {}
    for slot = 1, MAX_TARGETS do list[slot] = ns.targets[slot] or false end
    local entry = table.remove(list, from)
    table.insert(list, to, entry)
    for slot = 1, MAX_TARGETS do ns.targets[slot] = list[slot] or nil end
    ns.WriteFinderMacro()
end

-- A name typed or picked into one row of the open window. Auto quest rows make way for it; when only chosen names fill FIND, the row refuses it with Blizzard's red error text and returns false. It stays until the player removes it, even when a quest needs it, so moving on never takes away a name the player chose. ns.ApplyRowInput has already rejected empty and tracked names.
function ns.SetSlot(slot, name)
    local taken, fits = makeRoom(rows(slot), name, true)
    if not fits then
        UIErrorsFrame:AddExternalErrorMessage("FIND is full. Remove a name first.")
        return false
    end
    for _, entry in ipairs(taken) do ns.targets[ns.SlotForName(entry.name)] = nil end
    ns.targets[slot] = ns.MakeEntry(name)
    ns.WriteFinderMacro()
    return true
end

-- A setting that lengthens FIND, such as Apply Pings or Exact Names, can leave rows it no longer holds. Those leave the list by the same order, so every row stays one FIND can target, and a chosen name that leaves gets one chat line.
function ns.FitList()
    local list = rows()
    while not ns.FinderFits(list) do
        local entry = table.remove(list, nextToLeave(list))
        ns.targets[ns.SlotForName(entry.name)] = nil
        if not isAuto(entry) then report("FIND is full, so " .. entry.name .. " was removed.") end
    end
end

local function listSignature()
    local names = {}
    for slot = 1, MAX_TARGETS do
        local entry = ns.targets[slot]
        names[slot] = entry and entry.name or ""
    end
    return table.concat(names, "\n")
end

-- Quest entries follow the quest log without a chat line. With keep, the quest entries named in it hold their slots and the others leave; without it every quest entry makes way. wanted, best first, then fills the free slots for as long as FIND has room, a name too long for what is left giving way to the next. Typed names keep their slots. byPlayer marks a quest picked in the window, which shows the combat notice. A list that did not change still writes while FIND is missing, so saved quest rows get their FIND on the first sync.
function ns.SyncQuestEntries(wanted, keep, byPlayer)
    local before = listSignature()
    for slot = 1, MAX_TARGETS do
        local entry = ns.targets[slot]
        if entry and entry.quest and not (keep and keep[entry.name]) then ns.targets[slot] = nil end
    end
    for _, item in ipairs(wanted) do
        local slot = not ns.SlotForName(item.name) and ns.FirstEmptySlot()
        if slot and fitsWith(rows(), item.name) then ns.targets[slot] = ns.MakeEntry(item.name, true, item.kind, item.pinned) end
    end
    if listSignature() ~= before or GetMacroIndexByName(ns.FIND_MACRO) == 0 then ns.WriteFinderMacro(false, not byPlayer) end
end
