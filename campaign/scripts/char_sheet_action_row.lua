--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sPath;
local _bReadOnly;

function onContentChanged()
	if _bReadOnly then
		AbilityActionManager.updateSheetActions(self, true);
	end
end

function onInit()
	_sPath = DB.getPath(getDatabaseNode());
	AbilityActionManager.bindSheetActionHandlers(_sPath, DB.addHandler, self.onContentChanged);
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onClose()
	AbilityActionManager.bindSheetActionHandlers(_sPath, DB.removeHandler, self.onContentChanged);
end

function onLockModeChanged(bReadOnly)
	_bReadOnly = bReadOnly;
	WindowManager.callSafeControlsSetLockMode(self, { "name", points and "points" or "level", "idelete" }, bReadOnly);
	AbilityActionManager.updateSheetActions(self, bReadOnly);
end
