--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	self.updateType();
	stepname.setFocus();
end

function onClose()
	self.closeBuilder();
end

function closeBuilder()
	local w = Interface.findWindow("gurps_action_effect_builder", getDatabaseNode());
	if w then
		w.close();
	end
end

-- The global unit selector also accepts drags. A draft cannot be run yet.
function actionDrag()
	return true;
end

function getType()
	local sType = kind.getValue() or "";
	return sType ~= "" and sType or "roll";
end

function updateType()
	local sType = self.getType();
	if sType ~= "effect" then
		self.closeBuilder();
	end
	local node = getDatabaseNode();
	local bOpening = sType == "roll" and not AbilityActionsGURPS4e.getOpeningAbility(node)
		and #DB.getChildList(node, "gurpsactions") == 0;
	AbilityActionsGURPS4e.showFields(self, sType, bOpening);
	hint.setVisible(sType ~= "roll");
	expression.setAnchor("right", "", "right", "absolute", sType == "effect" and -180 or -54);
end

function save()
	local node = getDatabaseNode();
	if not AbilityActionsGURPS4e.canEdit(node) then
		close();
		return;
	end
	local sType = self.getType();
	local sName = StringManager.trim(stepname.getValue());
	local sText = StringManager.trim(expression.getValue());
	local sList, sRef;
	if sType == "roll" then
		sList, sRef, sText = rollkind.getSelection();
		if not sText then
			return;
		end
	elseif not AbilityActionsGURPS4e.isStepConfigured(sType, sText, 0) then
		expression.setFocus();
		return;
	end
	local part = AbilityActionsGURPS4e.addAction(node, sType);
	if part then
		DB.setValue(part, "name", "string", sName);
		if sType == "roll" then
			AbilityActionsGURPS4e.saveRollSelection(part, sList, sRef, sText);
			DB.setValue(part, "rollmod", "number", rollmod.getValue());
		else
			DB.setValue(part, "expression", "string", sText);
			DB.setValue(part, "seqtarget", "string", seqtarget.getValue() == "self" and "self" or "targets");
		end
		local sWhen = condition.getValue() or "";
		if condition.isVisible() and sWhen ~= "" and AbilityActionsGURPS4e.getOpeningStep(node) ~= part then
			DB.setValue(part, "condition", "string", sWhen);
		end
		if sType == "effect" then
			DB.setValue(part, "duration", "number", duration.getValue());
			DB.setValue(part, "unit", "string", unit.getValue());
			DB.setValue(part, "expiration", "string", expiration.getValue());
			DB.setValue(part, "initsource", "string", initsource.getValue());
		end
		close();
	end
end
