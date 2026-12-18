--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sPath;
local _bReadOnly;

function onContentChanged()
	if _bReadOnly then
		AbilityActionsGURPS4e.updateSheetActions(self, true);
	end
end

function onInit()
	_sPath = DB.getPath(getDatabaseNode());
	AbilityActionsGURPS4e.bindSheetActionHandlers(_sPath, DB.addHandler, self.onContentChanged);
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onClose()
	AbilityActionsGURPS4e.bindSheetActionHandlers(_sPath, DB.removeHandler, self.onContentChanged);
end

function onLockModeChanged(bReadOnly)
	_bReadOnly = bReadOnly;
	-- PCs edit points. NPC abilities store the level directly.
	WindowManager.callSafeControlsSetLockMode(self, { "name", points and "points" or "level", "idelete" }, bReadOnly);
	AbilityActionsGURPS4e.updateSheetActions(self, bReadOnly);
end
