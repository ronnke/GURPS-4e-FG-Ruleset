--
-- Please see the license.html file included with this distribution for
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
local _tIcons = { roll = "button_roll", heal = "button_action_heal", damage = "button_action_damage", effect = "button_action_effect" };
local _tEffectFields = { unit = "sUnits", expiration = "sExpiration", initsource = "sInitSource" };
local _tUnitLabels = { minute = "min", hour = "hr", day = "day" };

-- These are action records under gurpsactions. Core's global power handlers
-- also control unrelated records and default use, which must stay independent.
function getActionTypes()
	return { "roll", "heal", "damage", "effect" };
end

function getSheetActionLists(bNPC)
	return bNPC and _tNPCActionLists or _tActionLists;
end

local function getSheetAction(w, bCreate)
	local node = w.getDatabaseNode();
	-- NPCs have a single free-text Traits field, independent of their ability rows.
	if w.traits_label then
		node = DB.getChild(node, "traits") or (bCreate and DB.createChild(node, "traits"));
	end
	if node then
		return DB.getChild(node, "combataction") or (bCreate and DB.createChild(node, "combataction"));
	end
end

-- The disclosure state belongs to the row. Only its contents depend on
-- the lock, including when the user locks an already expanded sheet.
function openSheetEditor(w, bReadOnly)
	if bReadOnly == nil then
		bReadOnly = WindowManager.getWindowReadOnlyState(w);
	end
	local action = getSheetAction(w, not bReadOnly);
	if not action or (bReadOnly and not AbilityActionsGURPS4e.hasConfiguredStep(action)) then
		w.actioneditor.setVisible(false);
		return false;
	end
	local sClass = bReadOnly and "gurps_sheet_action_icons" or "gurps_sheet_action_editor";
	local panel = w.actioneditor.subwindow;
	if not panel or panel.getClass() ~= sClass or panel.getDatabaseNode() ~= action then
		w.actioneditor.setValue(sClass, action);
	end
	w.actioneditor.setVisible(true);
	return true;
end

function bindSheetActionHandlers(sPath, fn, onChanged)
	fn(sPath, "onChildUpdate", onChanged);
	fn(sPath, "onChildDeleted", onChanged);
	fn(sPath .. ".combataction.gurpsactions", "onChildDeleted", onChanged);
end

function bindStepHandlers(sPath, fn, onChanged)
	fn(sPath, "onChildAdded", onChanged);
	fn(sPath, "onChildUpdate", onChanged);
	fn(sPath, "onChildDeleted", onChanged);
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
	local action = getSheetAction(w, false);
	return action and AbilityActionsGURPS4e.hasConfiguredStep(action) or false;
end

function updateSheetActions(w, bReadOnly)
	-- Empty entries still need an arrow for adding the first step while editing.
	local arrow = w.iactions or w.idetails;
	local bShow = not bReadOnly or hasSheetContent(w);
	arrow.setVisible(bShow);
	if arrow.getValue() == 1 then
		if not bShow then
			arrow.setValue(0);
		elseif w.iactions then
			if not AbilityActionsGURPS4e.openSheetEditor(w, bReadOnly) then
				arrow.setValue(0);
			end
		elseif w.details.subwindow then
			AbilityActionsGURPS4e.openSheetEditor(w.details.subwindow, bReadOnly);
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

-- A sheet action inherits its label without copying or renaming the source.
function getActionName(node)
	if DB.getName(node) == "combataction" then
		node = DB.getParent(node);
		if DB.getName(node) == "traits" then
			return Interface.getString("npc_label_traits");
		end
	end
	return DB.getValue(node, "name", "");
end

-- An NPC sheet opened from the tracker can edit the same node as a read-only step card.
function isTrackerAction(w)
	return WindowManager.getTopWindow(w).getClass() == "combattracker_host";
end

-- A standalone editor can outlive a change to the owning sheet's lock.
function canEdit(node)
	local actor = node and ActorManagerGURPS4e.resolveActor(node);
	local sheet = actor and ActorManager.getCreatureNode(actor);
	return sheet ~= nil and not WindowManager.getReadOnlyState(sheet) and not DB.isReadOnly(node);
end

function showFields(w, sType, bOpening, bReadOnly)
	w.expression.setVisible(sType ~= "roll");
	w.expression_label.setVisible(sType ~= "roll");
	w.rollkind.showPicker(sType == "roll", bOpening, bReadOnly);
	w.seqtarget.setVisible(sType ~= "roll");
	w.condition.setVisible(not bOpening);
	w.when_label.setVisible(not bOpening);
	w.builder.setVisible(sType == "effect" and not bReadOnly);
	w.expiration.setVisible(sType == "effect");
	AbilityActionsGURPS4e.updateEffectControls(w);
	if sType ~= "roll" then
		w.expression_label.setValue(Interface.getString("gurps_action_field_" .. sType));
	end
	local sHint = Interface.getString("gurps_action_hint_" .. sType);
	w.expression.setTooltipText(sHint);
	if w.hint then
		w.hint.setValue(sHint);
	end
end

-- Old steps inherit the action's choice until individually edited.
-- An explicit "targets" overrides an inherited "self".
function getStepTarget(node, step)
	if DB.getValue(step, "type", "") == "roll" then
		return "self";
	end
	local sTarget = DB.getValue(step, "seqtarget", "");
	if sTarget == "" then
		sTarget = DB.getValue(node, "seqtarget", "");
	end
	return sTarget == "self" and "self" or "targets";
end

function updateEffectControls(w)
	local sExpire = w.expiration.getValue();
	local bTimed = w.expiration.isVisible() and sExpire ~= "perm";
	local bDuration = bTimed and sExpire ~= "endnext";
	w.duration.setVisible(bDuration);
	w.unit.setVisible(bDuration);
	w.initsource.setVisible(bTimed);
	-- Only the saved step's number control is bound to the database.
	if sExpire == "perm" and w.duration.getValue() ~= 0 and not AbilityActionsGURPS4e.isTrackerAction(w)
			and AbilityActionsGURPS4e.canEdit(w.getDatabaseNode()) then
		w.duration.setValue(0);
	end
end

-- Older records have no steporder, so ties retain their creation order.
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
	table.sort(tSteps, AbilityActionsGURPS4e.isStepBefore);
	return tSteps;
end

function moveStep(step, nDirection)
	if not step or (nDirection ~= -1 and nDirection ~= 1) or not AbilityActionsGURPS4e.canEdit(step) then
		return;
	end
	local node = DB.getChild(step, "...");
	if not node then
		return;
	end
	local tSteps = AbilityActionsGURPS4e.getOrderedSteps(node);
	for i,v in ipairs(tSteps) do
		if v == step then
			local j = i + nDirection;
			if not tSteps[j] then
				return;
			end
			tSteps[i], tSteps[j] = tSteps[j], tSteps[i];
			-- Keep the records intact so open editors and linked rows stay bound.
			for n,part in ipairs(tSteps) do
				if DB.getValue(part, "steporder", 0) ~= n then
					DB.setValue(part, "steporder", "number", n);
				end
			end
			return true;
		end
	end
end

-- A sheet ability supplies its own check. Its saved rolls are follow-ups.
function getOpeningAbility(node)
	if DB.getName(node) == "combataction" then
		local ability = DB.getParent(node);
		if AbilityActionsGURPS4e.getKind(ability) then
			return ability;
		end
	end
end

function getOpeningStep(node)
	if AbilityActionsGURPS4e.getOpeningAbility(node) then
		return;
	end
	local first;
	for _,step in ipairs(DB.getChildList(node, "gurpsactions")) do
		if not first or AbilityActionsGURPS4e.isStepBefore(step, first) then
			first = step;
		end
	end
	-- Moving or deleting a step can put a manual roll first.
	if first and DB.getValue(first, "type", "") == "roll" and DB.getValue(first, "condition", "") ~= "manual"
			and AbilityActionsGURPS4e.isConfigured(first) then
		return first;
	end
end

function onInit()
	for sList in pairs(_tKinds) do
		_tActionLists["abilities." .. sList] = true;
	end

	for _,sType in ipairs(AbilityActionsGURPS4e.getActionTypes()) do
		local fnRegister = PowerActionManagerCore.registerActionType;
		if PowerActionManagerCore.isActionType(sType) then
			fnRegister = PowerActionManagerCore.overrideActionType;
		end
		fnRegister(sType, {
			fnGetButtonIcons = AbilityActionsGURPS4e.getIcons,
			fnGetText = AbilityActionsGURPS4e.getText,
			fnGetTooltip = AbilityActionsGURPS4e.getTooltip,
			fnPerform = AbilityActionsGURPS4e.perform,
			fnGetGurpsRolls = AbilityActionsGURPS4e.buildLinkedRolls,
		});
	end
end

function getKind(nodeAbility)
	local sList = DB.getName(DB.getParent(nodeAbility));
	return _tKinds[sList] or _tNPCKinds[sList];
end

function getCheck(nodeAbility)
	local sKind = AbilityActionsGURPS4e.getKind(nodeAbility);
	if sKind then
		return ActionAbility.getNodeRoll(sKind, nodeAbility);
	end
end

function addAction(nodeAbility, sType)
	if not _tIcons[sType] or not nodeAbility or DB.isReadOnly(nodeAbility) then
		return;
	end
	local nOrder = 0;
	for _,step in ipairs(DB.getChildList(nodeAbility, "gurpsactions")) do
		nOrder = math.max(nOrder, DB.getValue(step, "steporder", 0));
	end
	local nodeList = DB.createChild(nodeAbility, "gurpsactions");
	local nodeAction = nodeList and DB.createChild(nodeList);
	if nodeAction then
		DB.setValue(nodeAction, "type", "string", sType);
		DB.setValue(nodeAction, "steporder", "number", nOrder + 1);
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

function isStepConfigured(sType, sText, nLevel)
	return _tIcons[sType] ~= nil and (sText ~= "" or (sType == "roll" and nLevel > 0));
end

function isConfigured(step)
	return AbilityActionsGURPS4e.isStepConfigured(DB.getValue(step, "type", ""),
		AbilityActionsGURPS4e.getText(step), DB.getValue(step, "level", 0));
end

function hasConfiguredStep(node)
	for _,step in ipairs(DB.getChildList(node, "gurpsactions")) do
		if AbilityActionsGURPS4e.isConfigured(step) then
			return true;
		end
	end
	return false;
end

-- Preparation stored steps directly on an ability. Only offer a copy
-- into an empty editor, never merge it with a player's newer sequence.
function canImportSteps(node)
	local ability = AbilityActionsGURPS4e.getOpeningAbility(node);
	return ability ~= nil and #DB.getChildList(node, "gurpsactions") == 0
		and AbilityActionsGURPS4e.hasConfiguredStep(ability);
end

local function copySettings(source, dest, strings, numbers)
	for _,key in ipairs(strings) do
		DB.setValue(dest, key, "string", DB.getValue(source, key, ""));
	end
	for _,key in ipairs(numbers) do
		DB.setValue(dest, key, "number", DB.getValue(source, key, 0));
	end
end

function importSteps(node)
	if not AbilityActionsGURPS4e.canEdit(node) or not AbilityActionsGURPS4e.canImportSteps(node) then
		return;
	end
	local ability = DB.getParent(node);
	local enabled = DB.getValue(ability, "seqenabled", 0) == 1;
	local conditions = { success = "success", failure = "failure", either = "" };
	local created = {};
	for _,step in ipairs(AbilityActionsGURPS4e.getOrderedSteps(ability)) do
		if AbilityActionsGURPS4e.isConfigured(step) then
			local part = AbilityActionsGURPS4e.addAction(node, DB.getValue(step, "type", ""));
			if not part then
				for _,added in ipairs(created) do
					DB.deleteNode(added);
				end
				ChatManager.SystemMessage(Interface.getString("gurps_action_import_failed"));
				return;
			end
			table.insert(created, part);
			-- Blank used to mean Manual. In the new editor it means Always.
			local when = enabled and conditions[DB.getValue(step, "seqwhen", "")] or "manual";
			DB.setValue(part, "condition", "string", when);
			if DB.getValue(step, "type", "") ~= "roll" then
				DB.setValue(part, "seqtarget", "string", AbilityActionsGURPS4e.getStepTarget(ability, step));
			end
			copySettings(step, part, { "name", "expression", "unit", "expiration", "initsource", "rolllist", "rollref" },
				{ "level", "duration", "rollmod" });
		end
	end
	DB.setValue(node, "showincombat", "number", 0);
end

local function getContext(nodeAction)
	local nodeAbility = DB.getChild(nodeAction, "...");
	local sName = StringManager.trim(DB.getValue(nodeAction, "name", ""));
	return ActorManagerGURPS4e.resolveActor(nodeAbility), sName ~= "" and sName or AbilityActionsGURPS4e.getActionName(nodeAbility),
			PowerActionManagerCore.getActionText(nodeAction);
end

-- Existing steps use a fixed level or an untyped name. Opening the picker
-- must not silently convert them or bind an ambiguous name to the first row.
local function getLegacyCheck(rActor, sName, sText, nLevel)
	if nLevel > 0 then
		return ActionAbility.getRoll("SKILL", sText ~= "" and sText or sName, nLevel);
	end
	if sText == "" then
		return;
	end
	local nodeActor = ActorManager.getCreatureNode(rActor);
	if not nodeActor then
		return;
	end
	local sTag = EffectManagerGURPS4e.getAttributeTag(sText);
	if sTag then
		return ActionAbility.getRoll("ATTRIBUTE", sTag, EffectManagerGURPS4e.getAttributeScore(nodeActor, sTag));
	end
	local rRoll, sMatchedList, sMatchedRef;
	local sQuery = sText:lower();
	local tLists = ActorManager.isPC(rActor) and _tKinds or _tNPCKinds;
	for sList,sKind in pairs(tLists) do
		for _,node in ipairs(DB.getChildList(nodeActor, "abilities." .. sList)) do
			if StringManager.trim(DB.getValue(node, "name", "")):lower() == sQuery then
				if rRoll then
					return nil, "gurps_action_duplicate";
				end
				rRoll = ActionAbility.getNodeRoll(sKind, node);
				sMatchedList, sMatchedRef = sList, DB.getName(node);
			end
		end
	end
	return rRoll, nil, sMatchedList, sMatchedRef;
end

function getRollSelection(rActor, step)
	local sList = DB.getValue(step, "rolllist", "");
	if sList ~= "" then
		return sList, DB.getValue(step, "rollref", "");
	end
	local nLevel = DB.getValue(step, "level", 0);
	if nLevel > 0 then
		return "", "", nLevel;
	end
	local sText = AbilityActionsGURPS4e.getText(step);
	local sTag = EffectManagerGURPS4e.getAttributeTag(sText);
	if sTag then
		return "attribute", sTag;
	end
	local _, _, sLegacyList, sRef = getLegacyCheck(rActor, "", sText, 0);
	return sLegacyList or "", sRef or "";
end

-- Store an actor-relative row ID, never a path to the original character.
-- The current sheet supplies the name, level and effect context at roll time.
function getSelectedCheck(rActor, sList, sRef)
	local sheet = ActorManager.getCreatureNode(rActor);
	if not sheet or sRef == "" then
		return;
	end
	if sList == "attribute" then
		local sTag = EffectManagerGURPS4e.getAttributeTag(sRef);
		if sTag then
			return ActionAbility.getRoll("ATTRIBUTE", sTag, EffectManagerGURPS4e.getAttributeScore(sheet, sTag));
		end
		return;
	end
	local tLists = ActorManager.isPC(rActor) and _tKinds or _tNPCKinds;
	if tLists[sList] and sRef:match("^[%w_%-]+$") then
		local node = DB.getChild(sheet, "abilities." .. sList .. "." .. sRef);
		if node and StringManager.trim(DB.getValue(node, "name", "")) ~= "" then
			return ActionAbility.getNodeRoll(tLists[sList], node);
		end
	end
end

function saveRollSelection(step, sList, sRef, sName)
	DB.setValue(step, "rolllist", "string", sList);
	DB.setValue(step, "rollref", "string", sRef);
	if DB.getValue(step, "level", 0) ~= 0 then
		DB.setValue(step, "level", "number", 0);
	end
	DB.setValue(step, "expression", "string", sName);
end

local function resolveCheck(nodeAction, rActor, sName, sText)
	local sList = DB.getValue(nodeAction, "rolllist", "");
	local rRoll, sError;
	if sList ~= "" then
		rRoll = AbilityActionsGURPS4e.getSelectedCheck(rActor, sList, DB.getValue(nodeAction, "rollref", ""));
		sError = "gurps_action_roll_missing";
	else
		rRoll, sError = getLegacyCheck(rActor, sName, sText, DB.getValue(nodeAction, "level", 0));
	end
	if ActionsManagerGURPS4e.getRollTargetNumber(rRoll) > 0 then
		rRoll.nMod = (rRoll.nMod or 0) + DB.getValue(nodeAction, "rollmod", 0);
		return rRoll;
	end
	return nil, Interface.getString(sError or "gurps_action_hint_roll");
end

function getCheckTooltip(rActor, rRoll)
	local sText = string.format("%s (%s)", rRoll.sTargetDesc, rRoll.nTarget);
	if (rRoll.nMod or 0) ~= 0 then
		sText = string.format("%s (%s %+d = %d)", rRoll.sTargetDesc, rRoll.nTarget, rRoll.nMod,
			ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + rRoll.nMod);
	end
	local sPreview = ActionsManagerGURPS4e.getRollPreviewText(rActor, rRoll);
	return sPreview and (sText .. "\r" .. sPreview) or sText;
end

local function getEffect(nodeAction, sText)
	local rEffect = EffectManager.decodeEffectFromText(sText);
	if rEffect then
		rEffect.nDuration = math.max(0, DB.getValue(nodeAction, "duration", 0));
		-- Preserve inline effect tags on existing steps without timing settings.
		for field,key in pairs(_tEffectFields) do
			local sValue = DB.getValue(nodeAction, field, "");
			if sValue ~= "" then
				rEffect[key] = sValue;
			end
		end
		if rEffect.sExpiration == "perm" or rEffect.sExpiration == "endnext" then
			rEffect.nDuration = 0;
			rEffect.sUnits = "";
		end
	end
	return rEffect;
end

local function getEffectTooltip(nodeAction, sText)
	local rEffect = getEffect(nodeAction, sText);
	if not rEffect then
		return sText;
	end
	if rEffect.nDuration > 0 then
		local sSuffix = _tUnitLabels[rEffect.sUnits] or _tUnitLabels[rEffect.sExpiration] or "rnd";
		local sUnit = Interface.getString("effect_label_durunit" .. sSuffix);
		sText = string.format("%s (%d %s)", sText, rEffect.nDuration, sUnit);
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
			return AbilityActionsGURPS4e.getCheckTooltip(rActor, rRoll);
		end
		return sText ~= "" and (sText .. "\r" .. sError) or sError;
	elseif sText == "" then
		return Interface.getString("gurps_action_hint_" .. tData.sType);
	end
	local sPreview;
	if tData.sType == "heal" then
		sPreview = ActionHeal.getPreviewText(rActor, ActionHeal.getRoll(sName, "", sText));
	elseif tData.sType == "damage" then
		sPreview = ActionDamage.getPreviewText(rActor, ActionDamage.getRolls(rActor, sName, "", sText));
	elseif tData.sType == "effect" then
		sText = getEffectTooltip(nodeAction, sText);
	end
	local sLabel = Interface.getString("gurps_action_" .. tData.sType) .. " - " .. sText;
	return sPreview and (sLabel .. "\r" .. sPreview) or sLabel;
end

function getTooltip(nodeAction, tData)
	local sName = StringManager.trim(DB.getValue(nodeAction, "name", ""));
	local sText = getStepTooltip(nodeAction, tData);
	local group = DB.getChild(nodeAction, "...");
	local tDetails = {};
	if tData.sType ~= "roll" then
		local sTarget = AbilityActionsGURPS4e.getStepTarget(group, nodeAction);
		table.insert(tDetails, Interface.getString("gurps_sequence_" .. sTarget));
	end
	if tData.sType ~= "roll" or AbilityActionsGURPS4e.getOpeningStep(group) ~= nodeAction then
		local sWhen = DB.getValue(nodeAction, "condition", "");
		local sKey = (sWhen == "" or sWhen == "either") and "gurps_action_always" or "gurps_sequence_" .. sWhen;
		table.insert(tDetails, Interface.getString(sKey));
	end
	if #tDetails > 0 then
		sText = sText .. "\r" .. table.concat(tDetails, " / ");
	end
	return sName ~= "" and (sName .. "\r" .. sText) or sText;
end

-- Queue entries need individual rolls, including each part of a damage expression.
function getLinkedRolls(nodeAction, rActor, sName)
	local sStep = StringManager.trim(DB.getValue(nodeAction, "name", ""));
	if sStep ~= "" then
		sName = sStep;
	end
	local tData = PowerActionManagerCore.resolveActionTypeData(nodeAction, { rActor = rActor, sName = sName });
	if not _tIcons[tData.sType] then
		return {};
	end
	return PowerActionManagerCore.callActionTypeFunction("fnGetGurpsRolls", nodeAction, tData) or {};
end

function buildLinkedRolls(nodeAction, tData)
	local sType, rActor, sName = tData.sType, tData.rActor, tData.sName;
	local sText = PowerActionManagerCore.getActionText(nodeAction);
	if sType == "roll" then
		local rRoll = resolveCheck(nodeAction, rActor, sName, sText);
		return { rRoll };
	elseif sText == "" then
		return {};
	elseif sType == "heal" then
		return { ActionHeal.getRoll(sName, "", sText) };
	elseif sType == "damage" then
		return ActionDamage.getRolls(rActor, sName, "", sText);
	elseif sType == "effect" then
		local rEffect = getEffect(nodeAction, sText);
		if rEffect then
			-- Never read the live selection for a linked roll. Core supplies
			-- the surviving filter targets at queue dispatch.
			return { ActionEffect.getRoll(rActor, rEffect, {}) };
		end
	end
	return {};
end

function perform(nodeAction, tData)
	local rActor, sName, sText = getContext(nodeAction);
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
	end
	-- An explicit drop chooses its own recipient. On click, pre-target
	-- every part of a Self step, including multi-part damage.
	if not tData.draginfo and AbilityActionsGURPS4e.getStepTarget(DB.getChild(nodeAction, "..."), nodeAction) == "self" then
		local rolls = AbilityActionsGURPS4e.getLinkedRolls(nodeAction, rActor, sName);
		-- Core supplies the live filters for a manual [SELF TO TARGETS] effect.
		if rolls[1] and not (rolls[1].bSelfTarget and rolls[1].sTargets) then
			ActionsManagerGURPS4e.performMultiAction(nil, rActor, tData.sType, rolls, rActor);
			return;
		end
	end
	if tData.sType == "heal" then
		ActionHeal.performRoll(tData.draginfo, rActor, sName, "", sText);
	elseif tData.sType == "damage" then
		ActionDamage.performRoll(tData.draginfo, rActor, sName, "", sText);
	elseif tData.sType == "effect" then
		local rEffect = getEffect(nodeAction, sText);
		if rEffect then
			ActionEffect.performRoll(tData.draginfo, rActor, rEffect);
		else
			ChatManager.SystemMessage(Interface.getString("gurps_action_hint_effect"));
		end
	end
end
