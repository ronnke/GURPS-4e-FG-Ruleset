--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tActionTypes = { ability = true, melee = true, ranged = true, dodge = true, parry = true, block = true };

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

function isRollDisabled(rActor, rRoll, rTarget)
	if not isActionRoll(rRoll) then
		return false;
	end
	local rPreview = UtilityManager.copyDeep(rRoll);
	return ActionsManagerGURPS4e.applyPreviewEffects(rActor, rPreview, rTarget) and (rPreview.bDisabled == true);
end

local function getGroupTarget(tTargets)
	if #tTargets == 1 then
		return tTargets[1];
	end
	return nil;
end

local function findDisabledRoll(rSource, rTarget, tRolls)
	for _,rRoll in ipairs(tRolls) do
		if DisabledRollManagerGURPS4e.isRollDisabled(rSource, rRoll, rTarget) then
			return rRoll;
		end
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

function actionRoll(rSource, vPreTargeted, rRolls)
	if not hasActionRoll(rRolls) then
		return _fnActionRoll(rSource, vPreTargeted, rRolls);
	end

	local tEnabledGroups = {};
	for _,tTargets in ipairs(ActionsManager.getTargetingGroups(rSource, vPreTargeted, rRolls)) do
		local rTarget = getGroupTarget(tTargets);
		local rDisabled = findDisabledRoll(rSource, rTarget, rRolls);
		if rDisabled then
			DefenseQueueManagerGURPS4e.cancelPendingRoll(rDisabled.sPendingDefense);
			DisabledRollManagerGURPS4e.outputNotice(rSource, rTarget, rDisabled, isNoticeSecret(rDisabled));
		else
			table.insert(tEnabledGroups, tTargets);
		end
	end
	if #tEnabledGroups > 0 then
		return _fnActionRoll(rSource, tEnabledGroups, rRolls);
	end
end

function removeDisabledRolls(rActor, tRolls)
	local tEnabled = {};
	for _,rRoll in ipairs(tRolls) do
		if DisabledRollManagerGURPS4e.isRollDisabled(rActor, rRoll) then
			DisabledRollManagerGURPS4e.outputNotice(rActor, nil, rRoll, true);
		else
			table.insert(tEnabled, rRoll);
		end
	end
	return tEnabled;
end
