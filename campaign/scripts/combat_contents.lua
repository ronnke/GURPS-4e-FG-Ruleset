--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tHandlers = {};
local _tEquipmentSections = {
	meleecombatlist = "meleecombat",
	rangedcombatlist = "rangedcombat",
	defenseslist = "defenses",
};

local function watch(node, sField, sEvent, fn)
	local sPath = DB.getPath(node, sField);
	DB.addHandler(sPath, sEvent, fn);
	table.insert(_tHandlers, { sPath, sEvent, fn });
end

function onInit()
	local node = getDatabaseNode();
	if node and getClass() == "charsheet_combat_contents" then
		watch(node, "inventorylist.*.carried", "onUpdate", self.updateEquipment);
		watch(node, "combat.*.*.shortcut", "onUpdate", self.updateEquipment);
		watch(node, "combat.*", "onChildDeleted", self.updateEquipment);
	end
	if node then
		watch(node, "combat.actionlist", "onChildAdded", self.onActionsChanged);
		watch(node, "combat.actionlist", "onChildDeleted", self.onActionsChanged);
	end
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onClose()
	for _,tHandler in ipairs(_tHandlers) do
		DB.removeHandler(tHandler[1], tHandler[2], tHandler[3]);
	end
	_tHandlers = {};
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
		for _,sSection in pairs(_tEquipmentSections) do
			local w = self[sSection].subwindow;
			if w and w.list then
				w.list.applyFilter();
			end
		end
	else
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

function onActionsChanged()
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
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
	actions.setVisible(bShowAll or AbilityActionManager.hasCombatActions(node));
end
