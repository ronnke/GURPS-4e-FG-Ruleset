--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sSteps;
local _bReadOnly;
local _bAbility;

function onInit()
	_bAbility = AbilityActionManager.getOpeningAbility(getDatabaseNode()) ~= nil;
	if _bAbility then
		label_steps.setValue(Interface.getString("gurps_action_after_roll"));
	end
	if showincombat then
		_sSteps = DB.getPath(getDatabaseNode(), "gurpsactions");
		AbilityActionManager.bindStepHandlers(_sSteps, DB.addHandler, self.updateActions);
	end
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onClose()
	if _sSteps then
		AbilityActionManager.bindStepHandlers(_sSteps, DB.removeHandler, self.updateActions);
		_sSteps = nil;
	end
end

function updateActions()
	local node = getDatabaseNode();
	local bConfigured = AbilityActionManager.hasConfiguredStep(node);
	local bShow = not _bReadOnly and bConfigured;
	showincombat.setVisible(bShow);
	label_showincombat.setVisible(bShow);
	local bRun = not _bAbility and AbilitySequenceManager.hasSequence(node);
	run.setVisible(not _bReadOnly and bRun);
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
