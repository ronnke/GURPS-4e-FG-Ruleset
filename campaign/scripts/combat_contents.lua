--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tEquipmentHandlers = {};
local _tEquipmentSections = {
	meleecombatlist = "meleecombat",
	rangedcombatlist = "rangedcombat",
	defenseslist = "defenses",
};

local function watchEquipment(node, sField, sEvent)
	local sPath = DB.getPath(node, sField);
	DB.addHandler(sPath, sEvent, self.updateEquipment);
	table.insert(_tEquipmentHandlers, { sPath, sEvent });
end

function onInit()
	local node = getDatabaseNode();
	if node and getClass() == "charsheet_combat_contents" then
		watchEquipment(node, "inventorylist.*.carried", "onUpdate");
		watchEquipment(node, "combat.*.*.shortcut", "onUpdate");
		watchEquipment(node, "combat.*", "onChildDeleted");
	end
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onClose()
	for _,tHandler in ipairs(_tEquipmentHandlers) do
		DB.removeHandler(tHandler[1], tHandler[2], self.updateEquipment);
	end
	_tEquipmentHandlers = {};
end

local function refreshEntryMenu(list, nodeEntry, bReadOnly)
	for _,w in ipairs(list.getWindows()) do
		if w.getDatabaseNode() == nodeEntry then
			list.updateLinkMenu(w, bReadOnly);
			return;
		end
	end
end

function updateEquipment(nodeChanged)
	local bReadOnly = WindowManager.getWindowReadOnlyState(self);
	local sField = DB.getName(nodeChanged);
	if sField == "carried" then
		-- One inventory item can supply entries in all three sections.
		for _,sSection in pairs(_tEquipmentSections) do
			local w = self[sSection].subwindow;
			if w and w.list then
				w.list.applyFilter();
			end
		end
	else
		-- Shortcut updates supply the field. Deletions supply the parent list.
		local nodeEntry = sField == "shortcut" and DB.getParent(nodeChanged);
		local nodeList = nodeEntry and DB.getParent(nodeEntry) or nodeChanged;
		local sSection = _tEquipmentSections[DB.getName(nodeList)];
		if not sSection then
			return;
		end
		local w = self[sSection].subwindow;
		if nodeEntry and w and w.list then
			refreshEntryMenu(w.list, nodeEntry, bReadOnly);
			w.list.applyFilter();
		end
	end
	self.onLockModeChanged(bReadOnly);
end

function onLockModeChanged(bReadOnly)
	local node = getDatabaseNode();
	if not node then
		return;
	end

	local bShowAll = not bReadOnly;
	meleecombat.setVisible(bShowAll or CharManager.hasMeleeWeapons(node));
	rangedcombat.setVisible(bShowAll or CharManager.hasRangedWeapons(node));
	defenses.setVisible(bShowAll or CharManager.hasDefenses(node));
end
