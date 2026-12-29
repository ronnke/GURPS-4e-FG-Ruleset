--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local function bindFields(fn, tFields, fnRefresh)
	for _,sField in ipairs(tFields) do
		local sPath = DB.getPath(getDatabaseNode(), sField);
		fn(sPath, "onAdd", fnRefresh);
		fn(sPath, "onUpdate", fnRefresh);
	end
end

local function bindHandlers(fn)
	bindFields(fn, { "duration", "durationexpr" }, self.refreshDuration);
	bindFields(fn, { "contestmode", "contestcapenabled", "contestcap" }, self.refreshContest);
	bindFields(fn, { "contestkind", "expression" }, contestkind.refreshSelection);
	bindFields(fn, { "type", "seqtarget" }, self.updateDisplay);
	fn(DB.getParent(getDatabaseNode()), "onChildUpdate", self.updateShared);
	fn(DB.getParent(getDatabaseNode()), "onChildDeleted", self.updateDisplay);
end

function onInit()
	bindHandlers(DB.addHandler);
	self.refreshDuration();
	self.updateDisplay();
end

function onClose()
	bindHandlers(DB.removeHandler);
end

local _bContestReady = false;
function refreshContest()
	local node = getDatabaseNode();
	if not node or DB.getValue(node, "type", "") ~= "contest" then
		return;
	end
	local sMode, bCap, nCap = ContestManager.getOptions(node);
	_bContestReady = false;
	contestmode.setValue(sMode);
	contestcapenabled.setValue(bCap and 1 or 0);
	contestcap.setValue(nCap);
	_bContestReady = true;
end

function commitContest()
	if not _bContestReady then
		return;
	end
	local node = getDatabaseNode();
	if node and DB.getValue(node, "type", "") == "contest" and not AbilityActionManager.isTrackerAction(self)
			and not WindowManager.getWindowReadOnlyState(self) and AbilityActionManager.canEdit(node) then
		ContestManager.setOptions(node, contestmode.getValue(), contestcapenabled.getValue() == 1, contestcap.getValue());
	end
end

function refreshDuration()
	local node = getDatabaseNode();
	local sExpression = DB.getValue(node, "durationexpr", "");
	duration.setValue(sExpression ~= "" and sExpression or tostring(DB.getValue(node, "duration", 0)));
end

function commitDuration()
	local node = getDatabaseNode();
	if not node or DB.getValue(node, "type", "") ~= "effect" or AbilityActionManager.isTrackerAction(self)
			or WindowManager.getWindowReadOnlyState(self) or not AbilityActionManager.canEdit(node) then
		return;
	end
	local nValue, sExpression = EffectDurationManager.parseActionDuration(duration.getValue());
	if not nValue then
		ChatManager.SystemMessage(Interface.getString("gurps_action_duration_invalid"));
	elseif nValue ~= DB.getValue(node, "duration", 0) or sExpression ~= DB.getValue(node, "durationexpr", "") then
		EffectDurationManager.saveActionDuration(node, nValue, sExpression);
	end
	self.refreshDuration();
end

function updateTarget()
	local node = getDatabaseNode();
	local sTarget = AbilityActionManager.getStepTarget(node);
	seqtarget.setValue(sTarget == "self" and "self" or "");
end

function toggleTarget()
	local node = getDatabaseNode();
	local sType = DB.getValue(node, "type", "");
	if not AbilityActionManager.isTrackerAction(self) and sType ~= "roll" and sType ~= "contest"
			and AbilityActionManager.canEdit(node) then
		DB.setValue(node, "seqtarget", "string", seqtarget.getValue() == "self" and "targets" or "self");
	end
end

function onLockModeChanged()
	self.updateDisplay();
end

function actionDrag(draginfo)
	PowerActionManagerCore.performAction(draginfo, getDatabaseNode());
	return true;
end

function updateShared()
	local nodeStep = getDatabaseNode();
	local nodeAction = nodeStep and DB.getChild(nodeStep, "...");
	if rollshared and nodeAction and WindowManager.getTopWindow(self) then
		SharedRollManager.showCheckbox(self, AbilityActionManager.getOpeningStep(nodeAction) == nodeStep
			and SharedRollManager.isAvailable(nodeAction, nodeStep));
	end
end

function updateDisplay()
	-- Removing another step can close the linked row before this runs
	if not condition or not WindowManager.getTopWindow(self) then
		return;
	end
	local node = getDatabaseNode();
	local nodeAction = DB.getChild(node, "...");
	local sType = PowerActionManagerCore.getActionType(node);
	if sType == "" or not nodeAction then
		return;
	end
	local bOpening = sType == "roll" and AbilityActionManager.getOpeningStep(nodeAction) == node;
	local bLock = AbilityActionManager.isTrackerAction(self) or WindowManager.getWindowReadOnlyState(self);
	AbilityActionManager.showFields(self, sType, bOpening, bLock);
	self.updateShared();
	recipient_label.setVisible(sType ~= "roll" and sType ~= "contest");
	expression.setAnchor("left", "", "left", "absolute", sType == "contest" and 176 or 66);
	expression.setAnchor("right", "", "right", "absolute", sType == "effect" and -38 or -8);
	self.refreshContest();
	self.updateTarget();
	WindowManager.callSafeControlsSetLockMode(self, { "expression", "duration", "unit", "expiration", "initsource", "condition", "seqtarget", "contestmode", "contestmod", "contestcapenabled", "contestcap", "rollrange", "rollshared" }, bLock);
end
