--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sTraitsPath;
local _bReadOnly;

function onInit()
	_sTraitsPath = DB.getPath(getDatabaseNode(), "traits");
	AbilityActionManager.bindSheetActionHandlers(_sTraitsPath, DB.addHandler, self.onTraitsChanged);
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onClose()
	AbilityActionManager.bindSheetActionHandlers(_sTraitsPath, DB.removeHandler, self.onTraitsChanged);
end

local function updateTraits()
	local bShowActions = AbilityActionManager.updateSheetActions(self, _bReadOnly);
	traits_label.setVisible(bShowActions or WindowManager.getAnyControlVisible(self, { "traits" }));
end

function onTraitsChanged()
	if _bReadOnly then
		updateTraits();
	end
end

function onLockModeChanged(bReadOnly)
	_bReadOnly = bReadOnly;
	WindowManager.callSafeControlsSetLockMode(self, { "pts", "type" }, bReadOnly);
	divider1.setVisible(WindowManager.getAnyControlVisible(self, { "type", "pts" }));

	WindowManager.callSafeControlsSetLockMode(self, { "strength", "dexterity", "intelligence", "health", "hitpoints", "will", "perception", "fatiguepoints" }, bReadOnly);
	WindowManager.callSafeControlsSetLockMode(self, { "basicspeed", "move", "sizemodifier", "reach", "swing", "thrust", "reactionmodifiers", "senses" }, bReadOnly);

	WindowManager.callSafeControlsSetLockMode(self, { "traits" }, bReadOnly);
	updateTraits();
end

function onDrop(_, _, draginfo)
	return CharDropManager.handleNPCDrop(getDatabaseNode(), draginfo, "main", WindowManager.getReadOnlyState(getDatabaseNode()));
end
