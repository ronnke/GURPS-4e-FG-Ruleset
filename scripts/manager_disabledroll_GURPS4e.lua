--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tActionTypes = { ability = true, melee = true, ranged = true, dodge = true, parry = true, block = true, damage = true, reaction = true };

local _fnActionRoll = nil;

function onInit()
	-- Extends ActionsManager.actionRoll, ahead of ConsciousnessManagerGURPS4e
	_fnActionRoll = ActionsManager.actionRoll;
	ActionsManager.actionRoll = DisabledRollManagerGURPS4e.actionRoll;
end

--
-- Checks
--

local function isActionRoll(rRoll)
	return _tActionTypes[rRoll.sType or ""] == true;
end

local function hasActionRoll(tRolls)
	for _,rRoll in ipairs(tRolls or {}) do
		if isActionRoll(rRoll) then
			return true;
		end
	end
	return false;
end

function isDisabledAfterEffects(rRoll)
	return (rRoll ~= nil) and isActionRoll(rRoll) and (rRoll.bDisabled == true);
end

function isRollDisabled(rActor, rRoll, rTarget)
	if not isActionRoll(rRoll) then
		return false;
	end
	local rPreview = UtilityManager.copyDeep(rRoll);
	return ActionsManagerGURPS4e.applyPreviewEffects(rActor, rPreview, rTarget) and DisabledRollManagerGURPS4e.isDisabledAfterEffects(rPreview);
end

local function getGroupTarget(tTargets)
	if #tTargets == 1 then
		return tTargets[1];
	end
	return nil;
end

--
-- Chat notice
--

local function isNoticeSecret(rRoll)
	return rRoll.bSecret or (Session.IsHost and OptionsManager.isOption("REVL", "off"));
end

function outputNotice(rSource, rTarget, rRoll, bSecret)
	local tLines = { ActionsManagerGURPS4e.getTargetPrefix(rTarget, bSecret) .. (rRoll.sDesc or "") };
	local sLabel = ActionsManagerGURPS4e.getRollLabel(rRoll);
	if sLabel ~= "" then
		table.insert(tLines, sLabel);
	end
	table.insert(tLines, Interface.getString("roll_message_disabled"));

	local rMessage = ChatManager.createBaseMessage(rSource, rRoll.sUser);
	rMessage.icon = ActionsManagerGURPS4e.actionIcon(rRoll);
	rMessage.text = table.concat(tLines, "\n");
	if bSecret then
		rMessage.secret = true;
		Comm.addChatMessage(rMessage);
	else
		Comm.deliverChatMessage(rMessage);
	end
end

--
-- Stopping rolls
--

local function copyListFields(tRolls)
	local tCopy = {};
	for k,v in pairs(tRolls) do
		if type(k) ~= "number" then
			tCopy[k] = v;
		end
	end
	return tCopy;
end

local function filterRolls(rSource, rTarget, tRolls, bSecret)
	local tEnabled, tEnabledIndexes = copyListFields(tRolls), {};
	for i,rRoll in ipairs(tRolls) do
		if DisabledRollManagerGURPS4e.isRollDisabled(rSource, rRoll, rTarget) then
			DefenseQueueManagerGURPS4e.cancelPendingRoll(rRoll.sPendingDefense);
			DisabledRollManagerGURPS4e.outputNotice(rSource, rTarget, rRoll, bSecret or isNoticeSecret(rRoll));
		else
			table.insert(tEnabled, rRoll);
			table.insert(tEnabledIndexes, i);
		end
	end
	return tEnabled, table.concat(tEnabledIndexes, ",");
end

local function groupTargetsByEnabledRolls(rSource, vPreTargeted, rRolls)
	local tActions, tActionsByKey = {}, {};
	for _,tTargets in ipairs(ActionsManager.getTargetingGroups(rSource, vPreTargeted, rRolls)) do
		local tEnabled, sKey = filterRolls(rSource, getGroupTarget(tTargets), rRolls);
		if #tEnabled > 0 then
			local tAction = tActionsByKey[sKey];
			if not tAction then
				tAction = { tRolls = tEnabled, tGroups = {} };
				tActionsByKey[sKey] = tAction;
				table.insert(tActions, tAction);
			end
			table.insert(tAction.tGroups, tTargets);
		end
	end
	return tActions;
end

function actionRoll(rSource, vPreTargeted, rRolls)
	if not hasActionRoll(rRolls) then
		return _fnActionRoll(rSource, vPreTargeted, rRolls);
	end

	ActionsManager.lockModifiers();
	for _,tAction in ipairs(groupTargetsByEnabledRolls(rSource, vPreTargeted, rRolls)) do
		_fnActionRoll(rSource, tAction.tGroups, tAction.tRolls);
	end
	ActionsManager.unlockModifiers(false);
end

function removeDisabledRolls(rActor, tRolls)
	return (filterRolls(rActor, nil, tRolls, true));
end
