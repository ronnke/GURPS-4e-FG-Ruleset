--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sSteps;
local _sName;
local _bShowRun;
local _bAbility;

function onInit()
	_bAbility = false;
	_bShowRun = nil;
	if source_name then
		local node = getDatabaseNode();
		_sName = DB.getPath(DB.getName(node) == "combataction" and DB.getParent(node) or node, "name");
		DB.addHandler(_sName, "onUpdate", self.updateName);
		self.updateName();
		_bAbility = AbilityActionsGURPS4e.getOpeningAbility(getDatabaseNode()) ~= nil;
		if abilityroll then
			abilityroll.setVisible(_bAbility);
		end
	end
	_sSteps = DB.getPath(getDatabaseNode(), "gurpsactions");
	DB.addHandler(_sSteps, "onChildAdded", self.updateRun);
	DB.addHandler(_sSteps, "onChildUpdate", self.updateRun);
	DB.addHandler(_sSteps, "onChildDeleted", self.updateRun);
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
	self.updateRun();
end

function onClose()
	if _sName then
		DB.removeHandler(_sName, "onUpdate", self.updateName);
		_sName = nil;
	end
	if _sSteps then
		DB.removeHandler(_sSteps, "onChildAdded", self.updateRun);
		DB.removeHandler(_sSteps, "onChildUpdate", self.updateRun);
		DB.removeHandler(_sSteps, "onChildDeleted", self.updateRun);
		_sSteps = nil;
	end
end

function updateName()
	source_name.setValue(AbilityActionsGURPS4e.getActionName(getDatabaseNode()));
	if AbilityActionsGURPS4e.isTrackerAction(self) then
		source_name.setTooltipText(source_name.getValue());
	end
end

function updateRun()
	if AbilityActionsGURPS4e.isTrackerAction(self) then
		icons.applyFilter();
		if editor.subwindow then
			editor.subwindow.list.applyFilter();
		end
	end
	local bShow = AbilitySequenceGURPS4e.hasSequence(getDatabaseNode());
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
	end
end
