--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sSteps;
local _bReadOnly;
local _bAbility;

function onInit()
	_bAbility = AbilityActionsGURPS4e.getOpeningAbility(getDatabaseNode()) ~= nil;
	if _bAbility then
		label_steps.setValue(Interface.getString("gurps_action_after_roll"));
	end
	if showincombat then
		_sSteps = DB.getPath(getDatabaseNode(), "gurpsactions");
		DB.addHandler(_sSteps, "onChildAdded", self.updateActions);
		DB.addHandler(_sSteps, "onChildUpdate", self.updateActions);
		DB.addHandler(_sSteps, "onChildDeleted", self.updateActions);
	end
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onClose()
	if _sSteps then
		DB.removeHandler(_sSteps, "onChildAdded", self.updateActions);
		DB.removeHandler(_sSteps, "onChildUpdate", self.updateActions);
		DB.removeHandler(_sSteps, "onChildDeleted", self.updateActions);
	end
end

function updateActions()
	local node = getDatabaseNode();
	local bConfigured = AbilityActionsGURPS4e.hasConfiguredStep(node);
	local bShow = not _bReadOnly and bConfigured;
	showincombat.setVisible(bShow);
	label_showincombat.setVisible(bShow);
	importsteps.setVisible(not _bReadOnly and _bAbility and AbilityActionsGURPS4e.canImportSteps(node));
	local bRun = not _bAbility and AbilitySequenceGURPS4e.hasSequence(node);
	run.setVisible(not _bReadOnly and bRun);
end

function importSteps()
	if not WindowManager.getWindowReadOnlyState(self) then
		AbilityActionsGURPS4e.importSteps(getDatabaseNode());
		self.updateActions();
	end
end

function onLockModeChanged(bReadOnly)
	_bReadOnly = bReadOnly;
	toolbar.setVisible(not bReadOnly);
	if showincombat then
		self.updateActions();
	end
	list_iadd.setVisible(not bReadOnly);
end

function addStep()
	if not WindowManager.getWindowReadOnlyState(self) then
		Interface.openWindow("gurps_action_add", getDatabaseNode());
	end
end
