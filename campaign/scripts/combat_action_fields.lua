--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	DB.addHandler(DB.getPath(getDatabaseNode(), "type"), "onUpdate", self.updateDisplay);
	DB.addHandler(DB.getPath(getDatabaseNode(), "seqtarget"), "onAdd", self.updateDisplay);
	DB.addHandler(DB.getPath(getDatabaseNode(), "seqtarget"), "onUpdate", self.updateDisplay);
	DB.addHandler(DB.getParent(getDatabaseNode()), "onChildDeleted", self.updateDisplay);
	self.updateDisplay();
end

function onClose()
	DB.removeHandler(DB.getPath(getDatabaseNode(), "type"), "onUpdate", self.updateDisplay);
	DB.removeHandler(DB.getPath(getDatabaseNode(), "seqtarget"), "onAdd", self.updateDisplay);
	DB.removeHandler(DB.getPath(getDatabaseNode(), "seqtarget"), "onUpdate", self.updateDisplay);
	DB.removeHandler(DB.getParent(getDatabaseNode()), "onChildDeleted", self.updateDisplay);
end

function updateTarget()
	local node = getDatabaseNode();
	local sTarget = AbilityActionManager.getStepTarget(node);
	seqtarget.setValue(sTarget == "self" and "self" or "");
end

function toggleTarget()
	local node = getDatabaseNode();
	if not AbilityActionManager.isTrackerAction(self) and DB.getValue(node, "type", "") ~= "roll"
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
	recipient_label.setVisible(sType ~= "roll");
	expression.setAnchor("right", "", "right", "absolute", sType == "effect" and -134 or -8);
	self.updateTarget();
	WindowManager.callSafeControlsSetLockMode(self, { "expression", "duration", "unit", "expiration", "initsource", "condition", "seqtarget" }, bLock);
end
