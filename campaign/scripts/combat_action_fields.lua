--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local function bindFields(fn, tFields, fnRefresh)
	for _,sField in ipairs(tFields) do
		local sPath = DB.getPath(getDatabaseNode(), sField);
		fn(sPath, "onAdd", fnRefresh);
		fn(sPath, "onUpdate", fnRefresh);
	end
end

local function bindOptions(fn)
	bindFields(fn, { "duration", "durationexpr" }, self.refreshDuration);
	bindFields(fn, { "contestmode", "contestcapenabled", "contestcap", "contestrule16" }, self.refreshContest);
	bindFields(fn, { "contestkind", "expression" }, contestkind.refreshSelection);
end

function onInit()
	bindOptions(DB.addHandler);
	self.refreshDuration();
	DB.addHandler(DB.getPath(getDatabaseNode(), "type"), "onUpdate", self.updateDisplay);
	DB.addHandler(DB.getPath(getDatabaseNode(), "seqtarget"), "onAdd", self.updateDisplay);
	DB.addHandler(DB.getPath(getDatabaseNode(), "seqtarget"), "onUpdate", self.updateDisplay);
	DB.addHandler(DB.getParent(getDatabaseNode()), "onChildDeleted", self.updateDisplay);
	self.updateDisplay();
end

function onClose()
	bindOptions(DB.removeHandler);
	DB.removeHandler(DB.getPath(getDatabaseNode(), "type"), "onUpdate", self.updateDisplay);
	DB.removeHandler(DB.getPath(getDatabaseNode(), "seqtarget"), "onAdd", self.updateDisplay);
	DB.removeHandler(DB.getPath(getDatabaseNode(), "seqtarget"), "onUpdate", self.updateDisplay);
	DB.removeHandler(DB.getParent(getDatabaseNode()), "onChildDeleted", self.updateDisplay);
end

-- Display legacy actions without writing to the sheet on open or refresh.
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

function updateDisplay()
	if not condition then
		return;
	end
	local node = getDatabaseNode();
	local group = DB.getChild(node, "...");
	local sType = PowerActionManagerCore.getActionType(node);
	if sType == "" or not group then
		return;
	end
	local bOpening = sType == "roll" and AbilityActionManager.getOpeningStep(group) == node;
	local bLock = AbilityActionManager.isTrackerAction(self) or WindowManager.getWindowReadOnlyState(self);
	AbilityActionManager.showFields(self, sType, bOpening, bLock);
	recipient_label.setVisible(sType ~= "roll" and sType ~= "contest");
	expression.setAnchor("left", "", "left", "absolute", sType == "contest" and 176 or 66);
	expression.setAnchor("right", "", "right", "absolute", sType == "effect" and -38 or -8);
	self.refreshContest();
	self.updateTarget();
	WindowManager.callSafeControlsSetLockMode(self, { "expression", "duration", "unit", "expiration", "initsource", "condition", "seqtarget", "contestmode", "contestmod", "contestcapenabled", "contestcap" }, bLock);
end
