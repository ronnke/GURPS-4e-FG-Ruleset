--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _sSteps;
local _sName;
local _bShowRun;
local _bAbility;

function onInit()
	local node = getDatabaseNode();
	_bAbility = false;
	_bShowRun = nil;
	if source_name then
		_sName = DB.getPath(DB.getName(node) == "combataction" and DB.getParent(node) or node, "name");
		DB.addHandler(_sName, "onUpdate", self.updateName);
		self.updateName();
		_bAbility = AbilityActionManager.getOpeningAbility(node) ~= nil;
		if abilityroll then
			abilityroll.setVisible(_bAbility);
		end
	end
	_sSteps = DB.getPath(node, "gurpsactions");
	AbilityActionManager.bindStepHandlers(_sSteps, DB.addHandler, self.updateRun);
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
	self.updateRun();
end

function onClose()
	if _sName then
		DB.removeHandler(_sName, "onUpdate", self.updateName);
	end
	AbilityActionManager.bindStepHandlers(_sSteps, DB.removeHandler, self.updateRun);
end

function updateName()
	source_name.setValue(AbilityActionManager.getActionName(getDatabaseNode()));
	if AbilityActionManager.isTrackerAction(self) then
		source_name.setTooltipText(source_name.getValue());
	end
end

function updateRun()
	-- Removing the last configured step closes a linked row before this runs
	if not WindowManager.getTopWindow(self) then
		return;
	end
	if AbilityActionManager.isTrackerAction(self) then
		icons.applyFilter();
		if editor.subwindow then
			editor.subwindow.list.applyFilter();
		end
	end
	local bShow = AbilitySequenceManager.hasSequence(getDatabaseNode());
	if bShow ~= _bShowRun then
		_bShowRun = bShow;
		run.setVisible(bShow);
		local sAfter = "isteps";
		if bShow then
			run.setAnchor("left", sAfter, "right", "absolute", 4);
			sAfter = "run";
		end
		if _bAbility then
			abilityroll.setAnchor("left", sAfter, "right", "absolute", 4);
			sAfter = "abilityroll";
		end
		icons.setAnchor("left", sAfter, "right", "absolute", 4);
	end
end

function onLockModeChanged(bReadOnly)
	if idelete then
		name.setReadOnly(bReadOnly);
		idelete.setVisible(not bReadOnly);
	elseif idelete_spacer then
		idelete_spacer.setVisible(not bReadOnly);
	end
end
