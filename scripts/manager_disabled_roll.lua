--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _tActionTypes = { ability = true, melee = true, ranged = true, dodge = true, parry = true, block = true, damage = true, reaction = true };

--
-- Checks
--

function isActionType(sType)
	return _tActionTypes[sType or ""] == true;
end

local function isActionRoll(rRoll)
	return DisabledRollManager.isActionType(rRoll.sType);
end

function hasActionRoll(tRolls)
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
	return ActionsManagerGURPS4e.applyPreviewEffects(rActor, rPreview, rTarget) and DisabledRollManager.isDisabledAfterEffects(rPreview);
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

local function displayNotice(rSource, rTarget, rRoll, bSecret)
	bSecret = ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget, bSecret);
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

function outputNotice(rSource, rTarget, rRoll, bSecret)
	RollPresentationManager.present("disabled action", displayNotice, rSource, rTarget, rRoll, bSecret);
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
		if DisabledRollManager.isRollDisabled(rSource, rRoll, rTarget) then
			DefenseQueueManager.cancelPendingRoll(rRoll.sPendingDefense);
			DisabledRollManager.outputNotice(rSource, rTarget, rRoll, bSecret or ActionsManagerGURPS4e.isRollSecret(rRoll));
		else
			table.insert(tEnabled, rRoll);
			table.insert(tEnabledIndexes, i);
		end
	end
	return tEnabled, table.concat(tEnabledIndexes, ",");
end

local function cancelSkippedOpenings(rSource, tRolls, tActions)
	local tKept = {};
	for _,tAction in ipairs(tActions) do
		for _,rRoll in ipairs(tAction.tRolls) do
			if rRoll.sGurpsUse then
				tKept[rRoll.sGurpsUse] = true;
			end
		end
	end
	for _,rRoll in ipairs(tRolls) do
		if rRoll.sGurpsUse and not tKept[rRoll.sGurpsUse] then
			AbilitySequenceManager.cancelOpening(rSource, rRoll);
		end
	end
end

function groupTargetsByEnabledRolls(rSource, tGroups, rRolls)
	local tActions, tActionsByKey = {}, {};
	local bAllKept = false;
	for _,tTargets in ipairs(tGroups) do
		local tEnabled, sKey = filterRolls(rSource, getGroupTarget(tTargets), rRolls);
		bAllKept = bAllKept or #tEnabled == #rRolls;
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
	if not bAllKept then
		cancelSkippedOpenings(rSource, rRolls, tActions);
	end
	return tActions;
end

function removeDisabledRolls(rActor, tRolls, tTargets)
	local tEnabled = filterRolls(rActor, tTargets and getGroupTarget(tTargets), tRolls, true);
	if #tEnabled < #tRolls then
		cancelSkippedOpenings(rActor, tRolls, { { tRolls = tEnabled } });
	end
	return tEnabled;
end
