--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local MENU_LINK, MENU_UNLINK = 4, 5;

function onFilter(w)
	return CharCombatManager.isEntryVisible(window.getDatabaseNode(), w.getDatabaseNode());
end

function updateLinkMenu(w, bReadOnly)
	w.resetMenuItems();
	if bReadOnly then
		return;
	end
	local nodeItem = CharCombatManager.getLinkedItem(window.getDatabaseNode(), w.getDatabaseNode());
	w.registerMenuItem(Interface.getString("gurps_equipment_link"), "textlink", MENU_LINK);
	if nodeItem then
		w.registerMenuItem(Interface.getString("gurps_equipment_unlink"), "erase", MENU_UNLINK);
	end
end

local function getOption(nodeItem, bSelected)
	local sName = CharCombatManager.getItemDisplayName(nodeItem);
	if sName == "" then
		sName = Interface.getString("gurps_equipment_unnamed");
	end
	local sLocation = DB.getValue(nodeItem, "location", "");
	if sLocation ~= "" then
		sName = sName .. " (" .. sLocation .. ")";
	end
	local nCarried = DB.getValue(nodeItem, "carried", 0);
	local sState = Interface.getString("gurps_equipment_state_" .. nCarried);
	return {
		text = sName .. " [" .. sState .. "]",
		linkclass = "item", linkrecord = DB.getPath(nodeItem), selected = bSelected,
	};
end

local function sortOptions(tOptions)
	table.sort(tOptions, function(a, b)
		local sA, sB = a.text:lower(), b.text:lower();
		if sA == sB then
			return a.linkrecord < b.linkrecord;
		end
		return sA < sB;
	end);
	-- Use the same case-insensitive grouping for sorting and numbering.
	local sPrevious, nCopy = nil, 0;
	for i,tOption in ipairs(tOptions) do
		local sLabel = tOption.text:lower();
		nCopy = sPrevious == sLabel and nCopy + 1 or 1;
		if nCopy > 1 or (tOptions[i + 1] and tOptions[i + 1].text:lower() == sLabel) then
			tOption.text = tOption.text .. " #" .. nCopy;
		end
		sPrevious = sLabel;
	end
end

function onLinkMenuSelection(w, selection)
	if WindowManager.getWindowReadOnlyState(w) then
		return;
	end
	local nodeEntry = w.getDatabaseNode();
	if selection == MENU_UNLINK then
		CharCombatManager.unlinkInventoryItem(nodeEntry);
		return;
	elseif selection ~= MENU_LINK then
		return;
	end

	local nodeChar = window.getDatabaseNode();
	local _, sRecord = DB.getValue(nodeEntry, "shortcut", "", "");
	local tOptions, tItems = {}, {};
	for _,nodeItem in ipairs(DB.getChildList(nodeChar, "inventorylist")) do
		local tOption = getOption(nodeItem, CharCombatManager.isLinkedToItem(sRecord, nodeItem));
		table.insert(tOptions, tOption);
		tItems[tOption.linkrecord] = nodeItem;
	end
	if #tOptions == 0 then
		ChatManager.SystemMessage(Interface.getString("gurps_equipment_empty"));
		return;
	end
	sortOptions(tOptions);
	DialogManager.requestSelectionDialog({
		title = Interface.getString("gurps_equipment_link"),
		msg = string.format(Interface.getString("gurps_equipment_prompt"), DB.getValue(nodeEntry, "name", "")),
		options = tOptions, min = 1, max = 1,
		callback = CharCombatManager.onInventoryLinkSelected,
		custom = { nodeEntry = nodeEntry, sEntry = DB.getPath(nodeEntry), sRecord = sRecord, tItems = tItems },
	});
end
