--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _bOpening = false;

function onInit()
	duration.setValue("0");
	rollcap.setValue(AbilityActionManager.DEFAULT_CAP);
	contestcap.setValue(AbilityActionManager.DEFAULT_CAP);
	self.loadPools();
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
	local bOpening = sType == "roll" and not AbilityActionManager.getOpeningAbility(node)
		and #DB.getChildList(node, "gurpsactions") == 0;
	AbilityActionManager.showFields(self, sType, bOpening);
	_bOpening = bOpening;
	self.updateShared();
	hint.setVisible(sType ~= "roll");
	expression.setAnchor("right", "", "right", "absolute", sType == "effect" and -84 or -54);
end

-- An opening Roll is the first step, so there is no Contest yet
function updateShared()
	if rollshared then
		SharedRollManager.showCheckbox(self, _bOpening and (rollrange.getValue() or "") ~= "");
	end
end

function loadPools()
	local rActor = ActorManagerGURPS4e.resolveActor(getDatabaseNode());
	local tItems = {};
	for _,sPool in ipairs(EffectBuilderManager.getWhatSuggestions(EffectManagerGURPS4e.TAG_COST, rActor and ActorManager.getCreatureNode(rActor))) do
		table.insert(tItems, { sValue = sPool, sText = sPool });
	end
	poolchoice.setItems(tItems);
end

function addPool()
	local sPool = poolchoice.getValue();
	if sPool == "" then
		return;
	end
	expression.setValue(ActionPool.addPool(self.getType(), expression.getValue(), sPool));
	poolchoice.setValue("");
	poolchoice.refreshDisplay();
end

-- Returns what the new step does, or nil when the form still needs a value
local function readStep(sType, sName)
	if sType == "roll" then
		local sList, sRef, sText = rollkind.getSelection();
		return sText, sList, sRef;
	end
	if sType == "contest" then
		local sText = contestkind.getSelection();
		if sText == "" then
			if contestcustom.isVisible() then
				contestcustom.setFocus();
			end
			return nil;
		end
		return sText;
	end

	local sText = StringManager.trim(expression.getValue());
	if not AbilityActionManager.isStepConfigured(sType, sText) then
		expression.setFocus();
		return nil;
	end
	if ActionPool.isPoolType(sType) then
		local rRoll, sError = ActionPool.getRoll(sType, sName, "", sText);
		if not rRoll then
			ChatManager.SystemMessage(sError);
			expression.setFocus();
			return nil;
		end
	end
	return sText;
end

local function saveStep(nodeStep, sType, sText, sList, sRef)
	if sType == "roll" then
		AbilityActionManager.saveRollSelection(nodeStep, sList, sRef, sText);
		DB.setValue(nodeStep, "rollmod", "number", rollmod.getValue());
		AbilityActionManager.saveRollCap(nodeStep, rollcapenabled.getValue() == 1, rollcap.getValue());
		DB.setValue(nodeStep, "rollrange", "string", rollrange.getValue());
		DB.setValue(nodeStep, "rollshared", "number", rollshared.getValue());
	elseif sType == "contest" then
		DB.setValue(nodeStep, "contestkind", "string", contestkind.getValue());
		DB.setValue(nodeStep, "expression", "string", sText);
		ContestManager.setOptions(nodeStep, contestmode.getValue(), contestcapenabled.getValue() == 1, contestcap.getValue());
		DB.setValue(nodeStep, "contestmod", "number", contestmod.getValue());
	else
		DB.setValue(nodeStep, "expression", "string", sText);
		DB.setValue(nodeStep, "seqtarget", "string", seqtarget.getValue() == "self" and "self" or "targets");
	end
end

function save()
	local node = getDatabaseNode();
	if not AbilityActionManager.canEdit(node) then
		close();
		return;
	end
	local sType = self.getType();
	local sName = StringManager.trim(stepname.getValue());
	local sText, sList, sRef = readStep(sType, sName);
	if not sText then
		return;
	end
	local nDuration, sDuration = 0, "";
	if sType == "effect" and EffectDurationManager.usesActionDuration(expiration.getValue()) then
		nDuration, sDuration = EffectDurationManager.parseActionDuration(duration.getValue());
		if not nDuration then
			ChatManager.SystemMessage(Interface.getString("gurps_action_duration_invalid"));
			duration.setFocus();
			return;
		end
	end
	local nodeStep = AbilityActionManager.addAction(node, sType);
	if not nodeStep then
		return;
	end
	DB.setValue(nodeStep, "name", "string", sName);
	saveStep(nodeStep, sType, sText, sList, sRef);
	local sWhen = condition.getValue() or "";
	if condition.isVisible() and sWhen ~= "" and AbilityActionManager.getOpeningStep(node) ~= nodeStep then
		DB.setValue(nodeStep, "condition", "string", sWhen);
	end
	if sType == "effect" then
		EffectDurationManager.saveActionDuration(nodeStep, nDuration, sDuration);
		DB.setValue(nodeStep, "unit", "string", unit.getValue());
		DB.setValue(nodeStep, "expiration", "string", expiration.getValue());
		DB.setValue(nodeStep, "initsource", "string", initsource.getValue());
	end
	close();
end
