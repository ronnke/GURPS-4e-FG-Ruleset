--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _tKinds = { skilllist = "SKILL", spelllist = "SPELL", powerlist = "POWER", otherlist = "OTHER" };
local _tNPCKinds = { abilitieslist = "ABILITY" };
local _tNPCActionLists = { ["abilities.abilitieslist"] = true };
local _tSpellDetails = { "page", "college", "resist", "costmaintain", "duration", "time" };
local _tActionLists = {
	["traits.adslist"] = true, ["traits.perkslist"] = true, ["traits.disadslist"] = true,
	["traits.quirkslist"] = true, ["traits.featureslist"] = true,
};
local _tIcons = { roll = "button_roll", contest = "button_action_parry", cost = "button_action_cost", gain = "button_action_heal", damage = "button_action_damage", effect = "button_action_effect" };
local _tEffectFields = { unit = "sUnits", expiration = "sExpiration", initsource = "sInitSource" };
local _tUnitLabels = { minute = "min", hour = "hr", day = "day" };

DEFAULT_CAP = 16;

function normalizeCap(nValue)
	return math.max(1, math.floor(tonumber(nValue) or DEFAULT_CAP));
end

function getRollCap(nodeStep)
	if nodeStep and DB.getValue(nodeStep, "rollcapenabled", 0) == 1 then
		return AbilityActionManager.normalizeCap(DB.getValue(nodeStep, "rollcap", DEFAULT_CAP));
	end
end

function saveRollCap(nodeStep, bEnabled, nValue)
	DB.setValue(nodeStep, "rollcap", "number", AbilityActionManager.normalizeCap(nValue));
	DB.setValue(nodeStep, "rollcapenabled", "number", bEnabled and 1 or 0);
end

local function getSheetAction(w, bCreate)
	local node = w.getDatabaseNode();
	if w.traits_label then
		node = DB.getChild(node, "traits") or (bCreate and DB.createChild(node, "traits"));
	end
	if node then
		return DB.getChild(node, "combataction") or (bCreate and DB.createChild(node, "combataction"));
	end
end

function openSheetEditor(w, bReadOnly)
	if bReadOnly == nil then
		bReadOnly = WindowManager.getWindowReadOnlyState(w);
	end
	local nodeAction = getSheetAction(w, not bReadOnly);
	if not nodeAction or (bReadOnly and not AbilityActionManager.hasSheetSettings(nodeAction)) then
		w.actioneditor.setVisible(false);
		return false;
	end
	local sClass = bReadOnly and "gurps_sheet_action_icons" or "gurps_sheet_action_editor";
	local wPanel = w.actioneditor.subwindow;
	if not wPanel or wPanel.getClass() ~= sClass or wPanel.getDatabaseNode() ~= nodeAction then
		w.actioneditor.setValue(sClass, nodeAction);
	end
	w.actioneditor.setVisible(true);
	return true;
end

function bindSheetActionHandlers(sPath, fnBind, fnOnChanged)
	fnBind(sPath, "onChildUpdate", fnOnChanged);
	fnBind(sPath, "onChildDeleted", fnOnChanged);
	fnBind(sPath .. ".combataction.gurpsactions", "onChildDeleted", fnOnChanged);
end

function bindStepHandlers(sPath, fnBind, fnOnChanged)
	fnBind(sPath, "onChildAdded", fnOnChanged);
	fnBind(sPath, "onChildUpdate", fnOnChanged);
	fnBind(sPath, "onChildDeleted", fnOnChanged);
end

-- Everything the settings of the opening roll depend on
function bindOpeningHandlers(sSteps, sRange, fnBind, fnOnChanged)
	AbilityActionManager.bindStepHandlers(sSteps, fnBind, fnOnChanged);
	fnBind(sRange, "onAdd", fnOnChanged);
	fnBind(sRange, "onUpdate", fnOnChanged);
end

local function hasSheetContent(w)
	if w.idetails then
		local node = w.getDatabaseNode();
		for _,sField in ipairs(_tSpellDetails) do
			if StringManager.trim(DB.getValue(node, sField, "")) ~= "" then
				return true;
			end
		end
	end
	local nodeAction = getSheetAction(w, false);
	return nodeAction and AbilityActionManager.hasSheetSettings(nodeAction) or false;
end

function updateSheetActions(w, bReadOnly)
	local cArrow = w.iactions or w.idetails;
	local bShow = not bReadOnly or hasSheetContent(w);
	cArrow.setVisible(bShow);
	if cArrow.getValue() == 1 then
		if not bShow then
			cArrow.setValue(0);
		elseif w.iactions then
			if not AbilityActionManager.openSheetEditor(w, bReadOnly) then
				cArrow.setValue(0);
			end
		elseif w.details.subwindow then
			AbilityActionManager.openSheetEditor(w.details.subwindow, bReadOnly);
		end
	end
	return bShow;
end

function getSheetActionSource(sRecord)
	local sPC, sList = sRecord:match("^(charsheet%.[%w_%-]+)%.(%a+%.%a+list)%.[%w_%-]+%.combataction$");
	if sPC and _tActionLists[sList] then
		return sPC;
	end
	local sNPC = sRecord:match("^(.+)%.abilities%.abilitieslist%.[%w_%-]+%.combataction$")
			or sRecord:match("^(.+)%.traits%.combataction$");
	if sNPC and (sNPC:match("^npc%.[%w_%-]+$") or sNPC:match("^combattracker%.list%.[%w_%-]+$")) then
		return sNPC;
	end
end

function getActionName(node)
	if DB.getName(node) == "combataction" then
		node = DB.getParent(node);
		if DB.getName(node) == "traits" then
			return Interface.getString("npc_label_traits");
		end
	end
	return DB.getValue(node, "name", "");
end

function isTrackerAction(w)
	return WindowManager.getTopWindow(w).getClass() == "combattracker_host";
end

function canEdit(node)
	local rActor = node and ActorManagerGURPS4e.resolveActor(node);
	local nodeSheet = rActor and ActorManager.getCreatureNode(rActor);
	return nodeSheet ~= nil and not WindowManager.getReadOnlyState(nodeSheet) and not DB.isReadOnly(node);
end

function showFields(w, sType, bOpening, bReadOnly)
	local bContest = sType == "contest";
	for _,sKey in ipairs({ "contestmode", "contestmode_label", "contestmod", "contestmod_label", "contestcapenabled", "contestcap", "contestcap_label" }) do
		w[sKey].setVisible(bContest);
	end
	w.expression.setVisible(sType ~= "roll" and not bContest);
	w.expression_label.setVisible(sType ~= "roll");
	w.rollkind.showPicker(sType == "roll", bOpening, bReadOnly);
	w.contestkind.showPicker(bContest, bReadOnly);
	w.seqtarget.setVisible(sType ~= "roll" and not bContest);
	w.condition.setVisible(not bOpening and not bContest);
	w.when_label.setVisible(not bOpening and not bContest);
	w.builder.setVisible(sType == "effect" and not bReadOnly);
	w.expiration.setVisible(sType == "effect");
	if w.poolchoice then
		w.poolchoice.setVisible(ActionPool.isPoolType(sType));
		w.poolchoice_label.setVisible(ActionPool.isPoolType(sType));
	end
	AbilityActionManager.updateEffectControls(w);
	if sType ~= "roll" then
		w.expression_label.setValue(Interface.getString("gurps_action_field_" .. sType));
	end
	local sHint = Interface.getString("gurps_action_hint_" .. sType);
	w.expression.setTooltipText(sHint);
	if w.hint then
		w.hint.setValue(sHint);
	end
end

function getStepTarget(nodeStep, node)
	local sType = DB.getValue(nodeStep, "type", "");
	if sType == "contest" then
		return "targets";
	elseif sType == "roll" then
		return "self";
	end
	local sTarget = DB.getValue(nodeStep, "seqtarget", "");
	if sTarget == "" then
		node = node or DB.getChild(nodeStep, "...");
		sTarget = node and DB.getValue(node, "seqtarget", "");
	end
	return sTarget == "self" and "self" or "targets";
end

function updateEffectControls(w)
	local sExpire = w.expiration.getValue();
	local bTimed = w.expiration.isVisible() and sExpire ~= "perm";
	local bDuration = bTimed and EffectDurationManager.usesActionDuration(sExpire);
	w.duration_label.setVisible(bDuration);
	w.duration.setVisible(bDuration);
	w.unit.setVisible(bDuration);
	w.initsource.setVisible(bTimed);
	if sExpire == "perm" and tostring(w.duration.getValue()) ~= "0" and not AbilityActionManager.isTrackerAction(w)
			and AbilityActionManager.canEdit(w.getDatabaseNode()) then
		w.duration.setValue("0");
		if w.commitDuration then
			w.commitDuration();
		end
	end
end

function isStepBefore(a, b)
	local nA = DB.getValue(a, "steporder", 0);
	local nB = DB.getValue(b, "steporder", 0);
	if nA == nB then
		return DB.getName(a) < DB.getName(b);
	end
	return nA < nB;
end

function getOrderedSteps(node)
	local tSteps = DB.getChildList(node, "gurpsactions");
	table.sort(tSteps, AbilityActionManager.isStepBefore);
	return tSteps;
end

local function saveOrder(tSteps)
	for n,nodeStep in ipairs(tSteps) do
		if DB.getValue(nodeStep, "steporder", 0) ~= n then
			DB.setValue(nodeStep, "steporder", "number", n);
		end
	end
end

function moveStep(nodeStep, nDirection)
	if not nodeStep or (nDirection ~= -1 and nDirection ~= 1) or not AbilityActionManager.canEdit(nodeStep) then
		return;
	end
	local node = DB.getChild(nodeStep, "...");
	if not node then
		return;
	end
	local tSteps = AbilityActionManager.getOrderedSteps(node);
	local bWasValid = ContestManager.getStep(node, tSteps) ~= false;
	for i,v in ipairs(tSteps) do
		if v == nodeStep then
			local j = i + nDirection;
			if not tSteps[j] then
				return;
			end
			tSteps[i], tSteps[j] = tSteps[j], tSteps[i];
			if bWasValid and ContestManager.getStep(node, tSteps) == false then
				ChatManager.SystemMessage(Interface.getString("gurps_sequence_contest_invalid"));
				return;
			end
			saveOrder(tSteps);
			return true;
		end
	end
end

function getOpeningAbility(node)
	if DB.getName(node) == "combataction" then
		local nodeAbility = DB.getParent(node);
		if AbilityActionManager.getKind(nodeAbility) then
			return nodeAbility;
		end
	end
end

function getOpeningStep(node, tSteps)
	if AbilityActionManager.getOpeningAbility(node) then
		return;
	end
	local nodeFirst = tSteps and tSteps[1];
	if not tSteps then
		for _,nodeStep in ipairs(DB.getChildList(node, "gurpsactions")) do
			if not nodeFirst or AbilityActionManager.isStepBefore(nodeStep, nodeFirst) then
				nodeFirst = nodeStep;
			end
		end
	end
	if nodeFirst and DB.getValue(nodeFirst, "type", "") == "roll" and DB.getValue(nodeFirst, "condition", "") ~= "manual"
			and AbilityActionManager.isConfigured(nodeFirst) then
		return nodeFirst;
	end
end

function onInit()
	for sList in pairs(_tKinds) do
		_tActionLists["abilities." .. sList] = true;
	end

	for sType in pairs(_tIcons) do
		PowerActionManagerCore.registerActionType(sType, {
			fnGetButtonIcons = AbilityActionManager.getIcons,
			fnGetText = AbilityActionManager.getText,
			fnGetTooltip = AbilityActionManager.getTooltip,
			fnPerform = AbilityActionManager.perform,
		});
	end
end

function getKind(nodeAbility)
	local sList = DB.getName(DB.getParent(nodeAbility));
	return _tKinds[sList] or _tNPCKinds[sList];
end

function getCheck(nodeAbility)
	local sKind = AbilityActionManager.getKind(nodeAbility);
	if sKind then
		return ActionAbility.getNodeRoll(sKind, nodeAbility);
	end
end

-- The ability's own roll as its linked action makes it. A hotkey made from it reads the setting again.
function getOpeningCheck(nodeAbility)
	local rRoll = AbilityActionManager.getCheck(nodeAbility);
	if rRoll then
		rRoll.bGurpsOpening = true;
		SharedRollManager.readOpening(rRoll, nodeAbility);
	end
	return rRoll;
end

function addAction(nodeAbility, sType)
	if not _tIcons[sType] or not nodeAbility or DB.isReadOnly(nodeAbility) then
		return;
	end
	local tSteps, nPosition;
	local nOrder = 0;
	if sType == "contest" then
		tSteps = AbilityActionManager.getOrderedSteps(nodeAbility);
		nPosition = ContestManager.getPosition(nodeAbility, tSteps);
		if not nPosition or ContestManager.getStep(nodeAbility, tSteps) ~= nil then
			ChatManager.SystemMessage(Interface.getString("gurps_sequence_contest_invalid"));
			return;
		end
	else
		for _,nodeStep in ipairs(DB.getChildList(nodeAbility, "gurpsactions")) do
			nOrder = math.max(nOrder, DB.getValue(nodeStep, "steporder", 0));
		end
	end
	local nodeList = DB.createChild(nodeAbility, "gurpsactions");
	local nodeAction = nodeList and DB.createChild(nodeList);
	if nodeAction then
		DB.setValue(nodeAction, "type", "string", sType);
		if nPosition then
			table.insert(tSteps, nPosition, nodeAction);
			saveOrder(tSteps);
		else
			DB.setValue(nodeAction, "steporder", "number", nOrder + 1);
		end
	end
	return nodeAction;
end

function getIcons(_, tData)
	local sIcon = _tIcons[tData.sType];
	return sIcon, sIcon .. "_down";
end

function getText(nodeAction)
	return StringManager.trim(DB.getValue(nodeAction, "expression", ""));
end

function isStepConfigured(sType, sText)
	return _tIcons[sType] ~= nil and sText ~= "";
end

function isConfigured(nodeStep)
	local sType = DB.getValue(nodeStep, "type", "");
	if AbilityActionManager.isStepConfigured(sType, AbilityActionManager.getText(nodeStep)) then
		return true;
	end
	if sType == "roll" then
		local _, _, nFixed = AbilityActionManager.getRollSelection(nodeStep);
		return nFixed ~= nil;
	end
	return false;
end

function hasConfiguredStep(node)
	for _,nodeStep in ipairs(DB.getChildList(node, "gurpsactions")) do
		if AbilityActionManager.isConfigured(nodeStep) then
			return true;
		end
	end
	return false;
end

-- Returns whether a locked sheet has anything to show
function hasSheetSettings(nodeAction)
	return (AbilityActionManager.getOpeningAbility(nodeAction) ~= nil and RollRangeManager.getMode(nodeAction) ~= "")
			or AbilityActionManager.hasConfiguredStep(nodeAction);
end

function isLinkedActionShown(nodeAction)
	return nodeAction and (DB.getValue(nodeAction, "showincombat", 0) == 1) and AbilityActionManager.hasConfiguredStep(nodeAction);
end

function getLinkedActions(node)
	local bNPC = not ActorManager.isPC(node);
	local tActions = {};
	local function include(nodeAction)
		if AbilityActionManager.isLinkedActionShown(nodeAction) then
			table.insert(tActions, nodeAction);
		end
	end
	if bNPC then
		include(DB.getChild(node, "traits.combataction"));
	end
	for sList in pairs(bNPC and _tNPCActionLists or _tActionLists) do
		for _,nodeSource in ipairs(DB.getChildList(node, sList)) do
			include(DB.getChild(nodeSource, "combataction"));
		end
	end
	return tActions;
end

function hasCombatActions(node)
	return (DB.getChildCount(node, "combat.actionlist") > 0) or (#AbilityActionManager.getLinkedActions(node) > 0);
end

local function getContext(nodeAction)
	local nodeAbility = DB.getChild(nodeAction, "...");
	local sName = StringManager.trim(DB.getValue(nodeAction, "name", ""));
	return ActorManagerGURPS4e.resolveActor(nodeAbility), sName ~= "" and sName or AbilityActionManager.getActionName(nodeAbility),
			PowerActionManagerCore.getActionText(nodeAction);
end

local function findNamedRoll(rActor, sText, bSkillOnly)
	local sTag = not bSkillOnly and EffectQueryManagerGURPS4e.getAttributeTag(sText);
	if sTag then
		return "attribute", sTag;
	end
	local nodeSheet = ActorManager.getCreatureNode(rActor);
	local sQuery = sText:lower();
	local sMatch, sRef;
	if nodeSheet then
		local tLists = ActorManager.isPC(rActor) and (bSkillOnly and { skilllist = true } or _tKinds) or _tNPCKinds;
		for sList in pairs(tLists) do
			for _,node in ipairs(DB.getChildList(nodeSheet, "abilities." .. sList)) do
				if StringManager.trim(DB.getValue(node, "name", "")):lower() == sQuery then
					if sMatch then
						return "", "", nil, "duplicate";
					end
					sMatch, sRef = sList, DB.getName(node);
				end
			end
		end
	end
	return sMatch or "", sRef or "", nil, "name";
end

function getRollSelection(nodeStep, rActor)
	local sList, sRef = DB.getValue(nodeStep, "rolllist", ""), DB.getValue(nodeStep, "rollref", "");
	if sList == "" and sRef == "" then
		local nLevel = tonumber(DB.getValue(nodeStep, "level", 0)) or 0;
		if nLevel > 0 then
			return "", "", nLevel;
		end
		if rActor and DB.getValue(nodeStep, "type", "") == "roll" then
			local sText = AbilityActionManager.getText(nodeStep);
			if sText ~= "" then
				return findNamedRoll(rActor, sText);
			end
		end
	end
	return sList, sRef;
end

function getSelectedCheck(rActor, sList, sRef)
	local nodeSheet = ActorManager.getCreatureNode(rActor);
	if not nodeSheet or sRef == "" then
		return;
	end
	if sList == "attribute" then
		local sTag = EffectQueryManagerGURPS4e.getAttributeTag(sRef);
		if sTag then
			return ActionAbility.getRoll("ATTRIBUTE", sTag, EffectAmountManager.getAttributeScore(nodeSheet, sTag));
		end
		return;
	end
	local tLists = ActorManager.isPC(rActor) and _tKinds or _tNPCKinds;
	if tLists[sList] and sRef:match("^[%w_%-]+$") then
		local node = DB.getChild(nodeSheet, "abilities." .. sList .. "." .. sRef);
		if node and StringManager.trim(DB.getValue(node, "name", "")) ~= "" then
			return ActionAbility.getNodeRoll(tLists[sList], node);
		end
	end
end

function getOpposingCheck(rTarget, nodeStep)
	local sName = AbilityActionManager.getText(nodeStep);
	local sKind = DB.getValue(nodeStep, "contestkind", "");
	local rRoll;
	if sKind == "attribute" then
		rRoll = AbilityActionManager.getSelectedCheck(rTarget, "attribute", sName);
	elseif sKind ~= "skill" and sName:match("^%d+$") then
		rRoll = ActionAbility.getRoll("SKILL", sName, tonumber(sName));
	else
		local sList, sRef = findNamedRoll(rTarget, sName, sKind == "skill");
		rRoll = AbilityActionManager.getSelectedCheck(rTarget, sList, sRef);
	end
	if ActionsManagerGURPS4e.getRollTargetNumber(rRoll) > 0 then
		rRoll.nMod = DB.getValue(nodeStep, "contestmod", 0);
		rRoll.bResistance = ContestManager.isResistance(ContestManager.getOptions(nodeStep));
		return rRoll;
	end
end

function saveRollSelection(nodeStep, sList, sRef, sName)
	DB.setValue(nodeStep, "rolllist", "string", sList);
	DB.setValue(nodeStep, "rollref", "string", sRef);
	if DB.getValue(nodeStep, "level", 0) ~= 0 then
		DB.setValue(nodeStep, "level", "number", 0);
	end
	DB.setValue(nodeStep, "expression", "string", sName);
end

local function resolveCheck(nodeAction, rActor, sName, sText)
	local sList, sRef, nFixed, sLookup = AbilityActionManager.getRollSelection(nodeAction, rActor);
	if sLookup == "duplicate" then
		return nil, Interface.getString("gurps_action_duplicate");
	end
	local rRoll;
	if nFixed then
		rRoll = ActionAbility.getRoll("SKILL", sText ~= "" and sText or sName, nFixed);
	else
		rRoll = AbilityActionManager.getSelectedCheck(rActor, sList, sRef);
	end
	if ActionsManagerGURPS4e.getRollTargetNumber(rRoll) > 0 then
		rRoll.nMod = (rRoll.nMod or 0) + DB.getValue(nodeAction, "rollmod", 0);
		rRoll.nGurpsRollCap = AbilityActionManager.getRollCap(nodeAction);
		rRoll.sGurpsRange = RollRangeManager.getMode(nodeAction);
		if DB.getValue(nodeAction, "rollshared", 0) == 1 then
			-- A step keeps the setting when it is no longer the opening roll
			local node = DB.getChild(nodeAction, "...");
			rRoll.bGurpsShared = AbilityActionManager.getOpeningStep(node) == nodeAction and SharedRollManager.isEnabled(node) or nil;
		end
		return rRoll;
	end
	if sLookup or sList ~= "" or sRef ~= "" then
		return nil, Interface.getString("gurps_action_roll_missing");
	end
	return nil, Interface.getString("gurps_action_hint_roll");
end

function getCheckTooltip(rActor, rRoll)
	local sText = string.format("%s (%s)", rRoll.sTargetDesc, rRoll.nTarget);
	if (rRoll.nMod or 0) ~= 0 then
		sText = string.format("%s (%s %+d = %d)", rRoll.sTargetDesc, rRoll.nTarget, rRoll.nMod,
			ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + rRoll.nMod);
	end
	if rRoll.nGurpsRollCap then
		sText = string.format("%s / %s %d", sText, Interface.getString("gurps_action_contest_cap"), rRoll.nGurpsRollCap);
	end
	sText = RollRangeManager.addTooltip(sText, rRoll);
	local sPreview = ActionsManagerGURPS4e.getRollPreviewText(rActor, rRoll);
	return sPreview and (sText .. "\r" .. sPreview) or sText;
end

local function getEffect(nodeAction, sText)
	local rEffect = EffectManager.decodeEffectFromText(sText);
	local sDuration;
	if rEffect then
		rEffect.nDuration = math.max(0, DB.getValue(nodeAction, "duration", 0));
		for sField,sKey in pairs(_tEffectFields) do
			local sValue = DB.getValue(nodeAction, sField, "");
			if sValue ~= "" then
				rEffect[sKey] = sValue;
			end
		end
		if not EffectDurationManager.usesActionDuration(rEffect.sExpiration) then
			rEffect.nDuration = 0;
			rEffect.sUnits = "";
		else
			local sExpression = DB.getValue(nodeAction, "durationexpr", "");
			if sExpression ~= "" then
				sDuration = sExpression;
			end
		end
	end
	return rEffect, sDuration;
end

local function getEffectTooltip(nodeAction, sText)
	local rEffect, sDuration = getEffect(nodeAction, sText);
	if not rEffect then
		return sText;
	end
	if sDuration or rEffect.nDuration > 0 then
		local sSuffix = _tUnitLabels[rEffect.sUnits] or _tUnitLabels[rEffect.sExpiration] or "rnd";
		local sUnit = Interface.getString("effect_label_durunit" .. sSuffix);
		sText = string.format("%s (%s %s)", sText, sDuration or rEffect.nDuration, sUnit);
	end
	local sExpiry = rEffect.sExpiration;
	if sExpiry and sExpiry ~= "" then
		sText = sText .. "\r" .. Interface.getString("effect_tooltip_expiration_" .. sExpiry);
	end
	if sExpiry ~= "perm" and (rEffect.sInitSource == "target" or rEffect.sInitSource == "turn") then
		sText = sText .. "\r" .. Interface.getString("effect_tooltip_initsource_" .. rEffect.sInitSource);
	end
	return sText;
end

local function getStepTooltip(nodeAction, tData)
	local rActor, sName, sText = getContext(nodeAction);
	if tData.sType == "roll" and rActor then
		local rRoll, sError = resolveCheck(nodeAction, rActor, sName, sText);
		if rRoll then
			return AbilityActionManager.getCheckTooltip(rActor, rRoll);
		end
		return sText ~= "" and (sText .. "\r" .. sError) or sError;
	elseif sText == "" then
		return Interface.getString("gurps_action_hint_" .. tData.sType);
	end
	local sPreview;
	if tData.sType == "damage" then
		sPreview = ActionDamage.getPreviewText(rActor, ActionDamage.getRolls(rActor, sName, "", sText));
	elseif tData.sType == "effect" then
		sText = getEffectTooltip(nodeAction, sText);
	elseif ActionPool.isPoolType(tData.sType) then
		_, sPreview = ActionPool.getRoll(tData.sType, sName, "", sText);
	end
	local sLabel = Interface.getString("gurps_action_" .. tData.sType) .. " - " .. sText;
	return sPreview and (sLabel .. "\r" .. sPreview) or sLabel;
end

function getTooltip(nodeAction, tData)
	if tData.sType == "contest" then
		local sMode, bCap, nCap = ContestManager.getOptions(nodeAction);
		sMode = ContestManager.getModeLabel(sMode);
		if bCap then
			sMode = string.format("%s / %s %d", sMode, Interface.getString("gurps_action_contest_cap"), nCap);
		end
		return string.format("%s / %s %+d\r%s", sMode, AbilityActionManager.getText(nodeAction),
			DB.getValue(nodeAction, "contestmod", 0), Interface.getString("gurps_action_contest_run"));
	end
	local sName = StringManager.trim(DB.getValue(nodeAction, "name", ""));
	local sText = getStepTooltip(nodeAction, tData);
	local tDetails = {};
	if tData.sType ~= "roll" then
		local sTarget = AbilityActionManager.getStepTarget(nodeAction);
		table.insert(tDetails, Interface.getString("gurps_sequence_" .. sTarget));
	end
	if tData.sType ~= "roll" or AbilityActionManager.getOpeningStep(DB.getChild(nodeAction, "...")) ~= nodeAction then
		local sWhen = DB.getValue(nodeAction, "condition", "");
		local sKey = sWhen == "" and "gurps_action_always" or "gurps_sequence_" .. sWhen;
		table.insert(tDetails, Interface.getString(sKey));
	end
	if #tDetails > 0 then
		sText = sText .. "\r" .. table.concat(tDetails, " / ");
	end
	return sName ~= "" and (sName .. "\r" .. sText) or sText;
end

function getLinkedRolls(nodeAction, rActor, sName)
	local sStep = StringManager.trim(DB.getValue(nodeAction, "name", ""));
	if sStep ~= "" then
		sName = sStep;
	end
	local sType = PowerActionManagerCore.getActionType(nodeAction);
	local sText = PowerActionManagerCore.getActionText(nodeAction);
	if sType == "roll" then
		local rRoll = resolveCheck(nodeAction, rActor, sName, sText);
		return { rRoll };
	elseif sText == "" then
		return {};
	elseif ActionPool.isPoolType(sType) then
		return { (ActionPool.getRoll(sType, sName, "", sText)) };
	elseif sType == "damage" then
		return ActionDamage.getRolls(rActor, sName, "", sText);
	elseif sType == "effect" then
		local rEffect, sDuration = getEffect(nodeAction, sText);
		if rEffect then
			return { ActionEffect.getRoll(rActor, rEffect, {}) }, sDuration;
		end
	end
	return {};
end

function perform(nodeAction, tData)
	if tData.sType == "contest" then
		ChatManager.SystemMessage(Interface.getString("gurps_action_contest_run"));
		return;
	end
	local rActor, sName, sText = getContext(nodeAction);
	local rEffect;
	if not rActor then
		return;
	end
	if tData.sType == "roll" then
		local rRoll, sError = resolveCheck(nodeAction, rActor, sName, sText);
		if rRoll then
			ActionsManagerGURPS4e.performAction(tData.draginfo, rActor, rRoll);
		else
			ChatManager.SystemMessage(sError);
		end
		return;
	elseif sText == "" then
		ChatManager.SystemMessage(Interface.getString("gurps_action_hint_" .. tData.sType));
		return;
	elseif tData.sType == "effect" then
		local sDuration;
		rEffect, sDuration = getEffect(nodeAction, sText);
		if sDuration then
			EffectDurationManager.resolveActionDuration(sDuration);
			return;
		elseif not EffectManagerGURPS4e.resolveRollMargins(sText) then
			return;
		end
	end
	if AbilityActionManager.getStepTarget(nodeAction) == "self" then
		local tRolls = AbilityActionManager.getLinkedRolls(nodeAction, rActor, sName);
		if tRolls[1] and not (tRolls[1].bSelfTarget and tRolls[1].sTargets) then
			ActionsManagerGURPS4e.performMultiAction(tData.draginfo, rActor, tRolls[1].sType, tRolls, rActor);
			return;
		end
	end
	if ActionPool.isPoolType(tData.sType) then
		ActionPool.performRoll(tData.draginfo, rActor, tData.sType, sName, "", sText);
	elseif tData.sType == "damage" then
		ActionDamage.performRoll(tData.draginfo, rActor, sName, "", sText);
	elseif tData.sType == "effect" then
		if rEffect then
			ActionEffect.performRoll(tData.draginfo, rActor, rEffect);
		else
			ChatManager.SystemMessage(Interface.getString("gurps_action_hint_effect"));
		end
	end
end
