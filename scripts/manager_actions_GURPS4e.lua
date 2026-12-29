--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

DICE_MARK = "#";
MIN_EFFECTIVE_SKILL = 3;

local _tPendingUses = {};
local TOWER_USES = "gurpstoweruses";

local function appliesToSelf(tRolls)
	return tRolls and tRolls[1] and tRolls[1].bGurpsSelf;
end

function onInit()
	OOBManager.registerOOBMsgHandler(TOWER_USES, ActionsManagerGURPS4e.onTowerUses);
	local fnGetGroups = ActionsManager.getTargetingGroups;
	ActionsManager.getTargetingGroups = function(rSource, vPreTargeted, tRolls)
		if tRolls and tRolls[1] and tRolls[1].sGurpsRun then
			AbilitySequenceManager.start(DB.findNode(tRolls[1].sGurpsRun), vPreTargeted);
			return {};
		end
		if not vPreTargeted and appliesToSelf(tRolls) then
			vPreTargeted = rSource;
		end
		local tGroups = fnGetGroups(rSource, vPreTargeted, tRolls);
		return ActionsManagerGURPS4e.onPostTargeting(rSource, tGroups, tRolls) or tGroups;
	end

	local fnDrop = ActionsManager.actionDropHelper;
	ActionsManager.actionDropHelper = function(draginfo, ...)
		if not DisabledRollManager.isActionType(draginfo.getType()) then
			return fnDrop(draginfo, ...);
		end
		local rSource, tRolls, tTargets = ActionsManager.decodeActionFromDrag(draginfo, false);
		if appliesToSelf(tRolls) then
			tTargets = { rSource };
		end
		return rSource, ActionsManagerGURPS4e.prepareTowerRolls(rSource, tRolls, tTargets), tTargets;
	end

	DiceManager.registerCustomPostDecodeRollHandler(ActionsManagerGURPS4e.onPostDecodeRoll);
end

function registerRollHandlers(sType, fnMod, fnResult, fnPostRoll)
	ActionsManager.registerModHandler(sType, fnMod);
	if fnPostRoll then
		ActionsManager.registerPostRollHandler(sType, fnPostRoll);
	end
	ActionsManager.registerResultHandler(sType, fnResult);
	ActionsManagerGURPS4e.addPostResolveHandler(sType, function(_, _, rRoll)
		if not rRoll.sGurpsContest then
			ActionsManagerGURPS4e.finishRollUses(rRoll, false);
		end
	end);
end

function buildApplyMessage(sType, rSource, rRoll)
	local msg = UtilityManager.encodeRollToOOB(rRoll);
	msg.type = sType;
	msg.sSourceNode = ActorManager.getCreatureNodeName(rSource);
	return msg;
end

function resolveApplyActor(sNode)
	if Session.IsHost and (sNode or "") ~= "" then
		return ActorManager.resolveActor(sNode);
	end
end

function addPostResolveHandler(sType, fn)
	local fnPrevious = GameManager.getMultiKeyFunction("onActionPostResolve", sType);
	GameManager.setMultiKeyFunction("onActionPostResolve", sType, function(...)
		if fnPrevious then
			fnPrevious(...);
		end
		fn(...);
	end);
end

function withLockedModifiers(fn, ...)
	ActionsManager.lockModifiers();
	local bOK, vUsed = pcall(fn, ...);
	ActionsManager.unlockModifiers(bOK and vUsed == true);
	if not bOK then
		error(vUsed, 0);
	end
end

function getDroppedCheck(draginfo)
	if draginfo.getType() ~= "ability" then
		return;
	end
	local rSource, tRolls = ActionsManager.decodeActionFromDrag(draginfo, false);
	if rSource and #tRolls == 1 and not tRolls[1].sGurpsRun then
		return rSource, tRolls[1];
	end
end

function takeModifierStack()
	local sDesc, nMod = ModifierStack.getStack(true);
	return { sDesc = sDesc, nMod = nMod };
end

local function rollResolvedGroups(rSource, tActions, tStack)
	local bUsed = false;
	for _,tAction in ipairs(tActions) do
		for _,tGroup in ipairs(tAction.tGroups) do
			local tRolls = UtilityManager.copyDeep(tAction.tRolls);
			if tStack then
				for _,rRoll in ipairs(tRolls) do
					ActionsManager.applyModifiers(rSource, #tGroup == 1 and tGroup[1] or nil, rRoll, true);
					if (tStack.sDesc or "") ~= "" then
						rRoll.sDesc = rRoll.sDesc .. " [" .. tStack.sDesc .. "]";
					end
					rRoll.nMod = rRoll.nMod + (tStack.nMod or 0);
				end
			elseif ActionsManager.applyModifiersToRolls(rSource, tGroup, tRolls) then
				bUsed = true;
			end
			for _,rRoll in ipairs(tRolls) do
				if not SequenceThrowManager.request(rSource, tGroup, rRoll) then
					ActionsManager.roll(rSource, tGroup, rRoll, true);
				end
			end
		end
	end
	return bUsed;
end

function answerWaitingCheck(rSource, tRolls, bSequence)
	local rRoll = tRolls and #tRolls == 1 and tRolls[1];
	if not rSource or not rRoll or rRoll.sType ~= "ability" or rRoll.bPreview or rRoll.sGurpsUse or rRoll.sGurpsStep
			or rRoll.sGurpsContest or rRoll.tGurpsPartyStack then
		return false;
	end
	if not InjuryRollPendingManager.answerFromSheet(rSource, rRoll) and not ActionContest.answerFromSheet(rSource, rRoll)
			and not InjuryRollPendingManager.answerFromSheet(rSource, rRoll, true) then
		return false;
	end
	if bSequence or AbilitySequenceManager.startsSequence(rSource, rRoll) then
		RollPresentationManager.present("sequence notice", ChatManager.SystemMessage, Interface.getString("gurps_sequence_answered"));
	end
	return true;
end

-- The targets and the settings of a roll can change while a consciousness check holds it
local function splitHeldActions(rSource, tActions)
	local tSplit = {};
	for _,tAction in ipairs(tActions) do
		local rRoll, tGroups = tAction.tRolls[1], tAction.tGroups;
		if AbilitySequenceManager.splitByTarget(rSource, tAction.tRolls, tGroups) then
			tGroups = { {} };
		end
		if tAction.tRolls[1] == rRoll then
			table.insert(tSplit, tAction);
		else
			for _,tEnabled in ipairs(DisabledRollManager.groupTargetsByEnabledRolls(rSource, tGroups, tAction.tRolls)) do
				table.insert(tSplit, tEnabled);
			end
		end
	end
	return tSplit;
end

function onPostTargeting(rSource, tGroups, tRolls)
	if ActionsManagerGURPS4e.answerWaitingCheck(rSource, tRolls) then
		return {};
	end
	if tRolls and AbilitySequenceManager.splitByTarget(rSource, tRolls, tGroups) then
		tGroups = { {} };
	end
	local rFirst = tRolls and tRolls[1];
	if not rFirst then
		return;
	end
	local bLinked = Session.IsHost and #tRolls == 1 and rFirst.sGurpsStep
			and AbilitySequenceManager.getCurrentStep(rSource, rFirst.sGurpsStep) ~= nil;
	if not bLinked then
		for _,rRoll in ipairs(tRolls) do
			rRoll.sGurpsStep, rRoll.sGurpsRecipient = nil, nil;
			rRoll.sGurpsContest, rRoll.bGurpsPlayerDice = nil, nil;
		end
	end
	if not bLinked and not DisabledRollManager.hasActionRoll(tRolls) then
		return;
	end
	local tStack = rFirst.tGurpsPartyStack;
	rFirst.tGurpsPartyStack = nil;
	local tActions;
	if bLinked then
		if not AbilitySequenceManager.setStepTargets(rSource, rFirst, tGroups) then
			return {};
		end
		tActions = { { tGroups = tGroups, tRolls = tRolls } };
		tStack = {};
	else
		tActions = DisabledRollManager.groupTargetsByEnabledRolls(rSource, tGroups, tRolls);
	end
	local function dispatch()
		if tStack and tStack.bHeld then
			tActions = splitHeldActions(rSource, tActions);
		end
		ActionsManagerGURPS4e.withLockedModifiers(rollResolvedGroups, rSource, tActions, tStack);
	end
	if bLinked then
		if rFirst.sType ~= "ability" or not AbilitySequenceManager.holdLinkedCheck(rSource, tRolls, dispatch) then
			dispatch();
		end
		return {};
	end
	local bHeld = #tActions > 0 and ConsciousnessManager.holdIfRequired(rSource, tRolls, dispatch);
	if bHeld then
		tStack = tStack or ActionsManagerGURPS4e.takeModifierStack();
		tStack.bHeld = true;
	end
	if not bHeld and #tActions == 1 and #tActions[1].tRolls == #tRolls then
		return tActions[1].tGroups;
	end
	if not bHeld and #tActions > 0 then
		dispatch();
	end
	return {};
end

--
-- Success rolls (B345, B556)
--

local _tInvoluntaryRolls = { dodge = true, parry = true, block = true, injuryroll = true, injuryrollmanual = true };

function isInvoluntaryRoll(rRoll)
	return _tInvoluntaryRolls[rRoll.sType] or (rRoll.sGurpsContest ~= nil);
end

local function canAttemptRoll(nTarget, bInvoluntary)
	return bInvoluntary or (nTarget >= ActionsManagerGURPS4e.MIN_EFFECTIVE_SKILL);
end

function isRollSuccess(nTotal, nTarget, bInvoluntary)
	if not canAttemptRoll(nTarget, bInvoluntary) then
		return false;
	end
	return nTotal <= 4 or (nTotal <= 16 and nTotal <= nTarget);
end

function isRollCriticalSuccess(nTotal, nTarget, bInvoluntary)
	if not canAttemptRoll(nTarget, bInvoluntary) then
		return false;
	end
	return (nTotal <= 4) or ((nTotal <= 6) and ((nTarget - nTotal) >= 10));
end

function isRollCriticalFailure(nTotal, nTarget, bInvoluntary)
	if not canAttemptRoll(nTarget, bInvoluntary) or ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget, bInvoluntary) then
		return false;
	end
	return (nTotal == 18) or ((nTotal == 17) and (nTarget <= 15)) or ((nTotal - nTarget) >= 10);
end

function getRollResult(nTotal, nTarget, bInvoluntary)
	local bSuccess = ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget, bInvoluntary);
	local nMOS = bSuccess and math.max(0, nTarget - nTotal) or 0;
	local nMOF = not bSuccess and math.max(0, nTotal - nTarget) or 0;
	return {
		nTotal = nTotal, nTarget = nTarget, bSuccess = bSuccess,
		bCriticalSuccess = ActionsManagerGURPS4e.isRollCriticalSuccess(nTotal, nTarget, bInvoluntary),
		bCriticalFailure = ActionsManagerGURPS4e.isRollCriticalFailure(nTotal, nTarget, bInvoluntary),
		nMOS = nMOS, nMOF = nMOF, nMargin = nMOS - nMOF,
	};
end

function getRollResultText(nTotal, nTarget, bInvoluntary)
	if not canAttemptRoll(nTarget, bInvoluntary) then
		return string.format(Interface.getString("roll_result_notallowed"), ActionsManagerGURPS4e.MIN_EFFECTIVE_SKILL);
	end
	local tResult = ActionsManagerGURPS4e.getRollResult(nTotal, nTarget, bInvoluntary);
	local sLabel;
	if tResult.bSuccess then
		if nTotal <= 4 then
			sLabel = Interface.getString("roll_result_critical_success");
		elseif tResult.bCriticalSuccess then
			sLabel = Interface.getString("roll_result_margin_critical");
		else
			sLabel = Interface.getString("roll_result_success");
		end
		if nTotal <= nTarget then
			return string.format(Interface.getString("attack_result_margin"), sLabel, tResult.nMOS);
		end
		return sLabel;
	end
	sLabel = Interface.getString(tResult.bCriticalFailure and "roll_result_critical_failure" or "roll_result_failure");
	if tResult.nMOF > 0 then
		return string.format(Interface.getString("attack_result_margin"), sLabel, tResult.nMOF);
	end
	return sLabel;
end

--
-- Roll totals and targets
--

local function isModifierExcluded(rRoll)
	local tAction = GameSystem.actions[rRoll.sType];
	return (tAction ~= nil) and not tAction.bAddMod;
end

function total(rRoll)
	local nTotal = rRoll.nTotal or 0;
	if isModifierExcluded(rRoll) then
		nTotal = nTotal - (rRoll.nMod or 0);
	end
	return nTotal;
end

function getRollTargetNumber(rRoll)
	return tonumber(string.match(tostring(rRoll and rRoll.nTarget or ""), "%-?%d+") or "") or 0;
end

function getUncappedCheckValues(rRoll)
	local nBase = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
	return ActionsManagerGURPS4e.total(rRoll), nBase + (tonumber(rRoll.nMod) or 0), nBase;
end

local function getCappedScore(rRoll, nScore)
	local nCap = tonumber(rRoll.nGurpsRollCap);
	return nCap and math.min(nScore, nCap) or nScore;
end

function getCheckValues(rRoll)
	local nTotal, nScore, nBase = ActionsManagerGURPS4e.getUncappedCheckValues(rRoll);
	local nTarget = getCappedScore(rRoll, nScore);
	return nTotal, nTarget, nBase, nTarget < nScore and nScore or nil;
end

function applyOpeningCap(tContext, nLimit)
	local tOpening = tContext.tOpening;
	if nLimit and tOpening and tOpening.nTarget > nLimit then
		tContext.nUncapped = tOpening.nTarget;
		tContext.tOpening = ActionsManagerGURPS4e.getRollResult(tOpening.nTotal, nLimit);
		tContext.sOutcome = tContext.tOpening.bSuccess and "success" or "failure";
	end
end

function replaceOpeningCap(tContext, nContestCap)
	local nPrevious = tContext.tOpening.nTarget;
	if tContext.nUncapped then
		tContext.tOpening = ActionsManagerGURPS4e.getRollResult(tContext.tOpening.nTotal, tContext.nUncapped);
		tContext.sOutcome = tContext.tOpening.bSuccess and "success" or "failure";
		tContext.nUncapped = nil;
	end
	ActionsManagerGURPS4e.applyOpeningCap(tContext, math.min(nContestCap, tContext.nRollCap or nContestCap));
	if tContext.tOpening.nTarget ~= nPrevious then
		tContext.bReportCap = tContext.nUncapped ~= nil and nContestCap < (tContext.nRollCap or math.huge);
	end
end

function prepareRollTarget(rRoll)
	if not rRoll or (type(rRoll.nTarget) ~= "string") then
		return;
	end
	if not tonumber(rRoll.nTarget) then
		rRoll.sTargetText = rRoll.nTarget;
	end
	rRoll.nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
end

--
-- Performing rolls
--

local function hidesGMDice(rRoll)
	return Session.IsHost and not rRoll.bGurpsPlayerDice and OptionsManager.isOption("REVL", "off");
end

function isRollSecret(rRoll)
	return rRoll.bSecret or rRoll.bTower or hidesGMDice(rRoll);
end

function markHiddenGMDice(rRoll)
	rRoll.bGurpsHiddenDice = not rRoll.bSecret and not rRoll.bTower and hidesGMDice(rRoll) or nil;
end

-- A hotkey keeps the roll it was given, perhaps by an older version
local function updateSavedRoll(rRoll)
	if rRoll.sType == "melee" or rRoll.sType == "ranged" then
		ActionsManagerGURPS4e.updateAttackRoll(rRoll);
	elseif rRoll.sType == "damage" then
		ActionDamage.updateOldRoll(rRoll);
	elseif rRoll.bGurpsSheetRoll or rRoll.bGurpsOpening then
		SharedRollManager.readOpening(rRoll, DB.findNode(rRoll.sAbilityNode or ""));
	end
end

function onPostDecodeRoll(rRoll, bFinal)
	if rRoll.bGurpsPlayerDice then
		rRoll.bSecret = false;
	end
	if not bFinal then
		updateSavedRoll(rRoll);
	end
end

function isPrivateCombatRoll(rRoll, rMessage)
	return rRoll.bTower or ((rRoll.bSecret or (rMessage and rMessage.secret))
		and not (Session.IsHost and rRoll.bGurpsHiddenDice));
end

local function setRollsSecret(tRolls)
	for _,rRoll in ipairs(tRolls) do
		rRoll.bSecret = true;
	end
end

function isTowerRequested()
	return not Session.IsHost and Input.isControlPressed() and OptionsManager.isOption("TBOX", "on");
end

local function handleSecretRolls(draginfo, rActor, tRolls, rTarget)
	if not Input.isControlPressed() then
		return false;
	end
	if Session.IsHost then
		setRollsSecret(tRolls);
		return false;
	end
	if draginfo or not ActionsManagerGURPS4e.isTowerRequested() then
		return false;
	end
	ActionsManagerGURPS4e.sendRollsToTower(rActor, tRolls, rTarget);
	return true;
end

function performAction(draginfo, rActor, rRoll)
	if not rRoll then
		return;
	end
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	if handleSecretRolls(draginfo, rActor, { rRoll }) then
		return;
	end
	ActionsManager.performAction(draginfo, rActor, rRoll);
end

function performMultiAction(draginfo, rActor, sType, tRolls, rTarget)
	if not tRolls or (#tRolls == 0) then
		return;
	end
	if #tRolls == 1 and not rTarget then
		ActionsManagerGURPS4e.performAction(draginfo, rActor, tRolls[1]);
		return;
	end
	local bSelf = rTarget ~= nil and ActorManager.getCreatureNodeName(rTarget) == ActorManager.getCreatureNodeName(rActor);
	for _,rRoll in ipairs(tRolls) do
		ActionsManagerGURPS4e.prepareRollTarget(rRoll);
		rRoll.bGurpsSelf = bSelf or nil;
	end
	if handleSecretRolls(draginfo, rActor, tRolls, rTarget) then
		return;
	end
	if Session.IsHost and CombatManager.isCTHidden(ActorManager.getCTNode(rActor)) then
		setRollsSecret(tRolls);
	end
	if rTarget and not draginfo then
		ActionsManager.actionDirect(rActor, sType, tRolls, { { rTarget } });
	else
		ActionsManager.performMultiAction(draginfo, rActor, sType, tRolls);
	end
end

function build3d6Roll(sType, sDesc, sTargetDesc, nTarget, nMod)
	return {
		sType = sType,
		sDesc = sDesc or ("[" .. sType:upper() .. "]"),
		aDice = { "d6", "d6", "d6" },
		nMod = nMod or 0,
		sTargetDesc = sTargetDesc,
		nTarget = nTarget,
	};
end

function getAttackRoll(sType, sNode)
	local rRoll = ActionsManagerGURPS4e.build3d6Roll(sType);
	rRoll.sNode = sNode;
	ActionsManagerGURPS4e.updateAttackRoll(rRoll);
	return rRoll;
end

function updateAttackRoll(rRoll)
	local nodeMode = DB.findNode(rRoll.sNode or "");
	if not nodeMode then
		return;
	end
	rRoll.sWeapon = DB.getValue(DB.getChild(nodeMode, "..."), "name", "");
	rRoll.sMode = DB.getValue(nodeMode, "name", "");
	rRoll.nTarget = DB.getValue(nodeMode, "level", 0);
	if rRoll.sType == "ranged" then
		ActionRanged.getRapidFireStats(nodeMode, rRoll);
	end
end

function prepareTowerRolls(rActor, tRolls, tTargets)
	if tRolls[1] and tRolls[1].sGurpsRun then
		return {};
	end
	if AbilitySequenceManager.splitByTarget(rActor, tRolls, { tTargets or {} }) then
		tTargets = nil;
	end
	tRolls = DisabledRollManager.removeDisabledRolls(rActor, tRolls, tTargets);
	if #tRolls > 0 then
		ActionsManagerGURPS4e.withLockedModifiers(ActionsManager.applyModifiersToRolls, rActor, tTargets, tRolls);
		for _,rRoll in ipairs(tRolls) do
			local tPending = _tPendingUses[rRoll.sGurpsEffectUse];
			if tPending and not Session.IsHost then
				tPending.bTower = true;
				rRoll.sGurpsUseOwner = Session.UserName;
			end
		end
	end
	return tRolls;
end

function sendRollsToTower(rActor, tRolls, rTarget)
	for _,rRoll in ipairs(ActionsManagerGURPS4e.prepareTowerRolls(rActor, tRolls, rTarget and { rTarget })) do
		DiceTowerManager.sendRoll(rRoll, rActor);
	end
end

function getTowerTarget(rSource, rTarget, rRoll)
	if not rTarget and rRoll.bTower then
		if rRoll.bGurpsSelf then
			return rSource;
		elseif rRoll.sOriginalTargetID and (rRoll.sOriginalTarget or "") ~= "" then
			return ActorManager.resolveActor(rRoll.sOriginalTarget);
		end
	end
	return rTarget;
end

--
-- Effect modifiers
--

function discardRollUses(sId)
	if RequestManager.take(_tPendingUses, sId) then
		EffectUseManager.release(sId);
	end
end

local function prepareRollUses(rRoll, rSource, rTarget, tUses, tCharges)
	if not rRoll.sType then
		EffectOngoingManager.applyRollCharges(rSource, rTarget, tCharges);
		EffectQueryManagerGURPS4e.spendUses(tUses);
		return;
	end
	local tEffects = {};
	local function remember(nodeEffect)
		tEffects[nodeEffect] = { sPath = DB.getPath(nodeEffect), sLabel = DB.getValue(nodeEffect, "label", "") };
	end
	for nodeEffect in pairs(tUses) do
		remember(nodeEffect);
	end
	for _,tCharge in ipairs(tCharges) do
		remember(tCharge.nodeEffect);
	end
	rRoll.sGurpsEffectUse = RequestManager.nextId();
	_tPendingUses[rRoll.sGurpsEffectUse] = {
		rSource = rSource, rTarget = rTarget, tUses = tUses, tCharges = tCharges, tEffects = tEffects,
	};
	EffectUseManager.hold(rRoll.sGurpsEffectUse, tUses);
end

local function spendRollUses(sId)
	local tPending = RequestManager.take(_tPendingUses, sId);
	if not tPending then
		return;
	end
	for nodeEffect,tEffect in pairs(tPending.tEffects) do
		if DB.findNode(tEffect.sPath) ~= nodeEffect or DB.getValue(nodeEffect, "isactive", 0) == 0
				or not EffectUseManager.followParts(nodeEffect, tPending.tUses[nodeEffect], tEffect.sLabel) then
			tPending.tEffects[nodeEffect] = nil;
			tPending.tUses[nodeEffect] = nil;
		end
	end
	EffectOngoingManager.applyRollCharges(tPending.rSource, tPending.rTarget, tPending.tCharges, tPending.tEffects);
	EffectQueryManagerGURPS4e.spendUses(tPending.tUses);
	EffectUseManager.release(sId);
end

local function settleRollUses(sId, bSpend)
	if bSpend then
		spendRollUses(sId);
	else
		ActionsManagerGURPS4e.discardRollUses(sId);
	end
end

function onTowerUses(msg)
	local tPending = _tPendingUses[msg.sId];
	if not Session.IsHost and tPending and tPending.bTower then
		settleRollUses(msg.sId, msg.sSpend == "1");
	end
end

function finishRollUses(rRoll, bSpend)
	local sId = rRoll.sGurpsEffectUse;
	if not sId then
		return;
	end
	rRoll.sGurpsEffectUse = nil;
	if Session.IsHost and rRoll.bTower and rRoll.sGurpsUseOwner then
		Comm.deliverOOBMessage({ type = TOWER_USES, sId = sId, sSpend = bSpend and "1" or "0" }, rRoll.sGurpsUseOwner);
		return;
	end
	settleRollUses(sId, bSpend);
end

function commitRollUses(rRoll)
	ActionsManagerGURPS4e.finishRollUses(rRoll, true);
end

-- tUses holds effects that the roll already uses, against rUseTarget if the roll has no target of its own
function getRollAmounts(rSource, rTarget, rRoll, tSourceTags, tDescriptors, tTargetTags, tUses, rUseTarget)
	local tQuery = { tUses = tUses or {}, bIgnoreExpire = rRoll.bPreview };
	local tAmounts = nil;
	local function addAmounts(rActor, tTags, rOther)
		for _,sTag in ipairs(rActor and tTags or {}) do
			tAmounts = EffectQueryManagerGURPS4e.getEffectAmounts(rActor, sTag, tDescriptors, rOther, tQuery, tAmounts);
		end
	end
	addAmounts(rSource, tSourceTags, rTarget);
	addAmounts(rTarget, tTargetTags, rSource);
	if not tQuery.bIgnoreExpire and not (tAmounts and tAmounts.bDisabled) then
		local rOther = rTarget or (tUses and rUseTarget);
		local tCharges = EffectOngoingManager.getRollCharges(rSource, rOther, tQuery.tUses, tDescriptors,
			StringManager.contains(tSourceTags, EffectManagerGURPS4e.TAG_CHECK));
		if next(tQuery.tUses) or #tCharges > 0 then
			prepareRollUses(rRoll, rSource, rOther, tQuery.tUses, tCharges);
		end
	end
	return tAmounts or EffectQueryManagerGURPS4e.getEffectAmounts(nil, "", tDescriptors);
end

local function applyAmountsToTarget(rRoll, tAmounts)
	local vBase = rRoll.vTargetSheet or rRoll.nTarget;
	rRoll.vTargetSheet = vBase;
	local nBase = ActionsManagerGURPS4e.getRollTargetNumber({ nTarget = vBase });
	local nValue = EffectAmountManager.getAmountsValue(nBase, tAmounts, true);
	rRoll.sTargetWork = EffectAmountManager.getAmountsWorkText(nBase, tAmounts);
	if (type(vBase) == "number") or not tostring(vBase):match("%d") then
		rRoll.nTarget = nValue;
	else
		rRoll.nTarget = (tostring(vBase):gsub("%-?%d+", tostring(nValue), 1));
	end
end

local function applyAmountsToDice(rRoll, tAmounts)
	rRoll.nDiceSet = tAmounts.nSet;
	if #tAmounts.tMult > 0 then
		rRoll.nDiceMult = tAmounts.nMult;
		rRoll.sDiceRound = tAmounts.sMultRound or "down";
	end
	rRoll.sDiceWork = EffectAmountManager.getAmountsWorkText(DICE_MARK, tAmounts);
end

local function addValueNote(rRoll, sText, nAdd)
	if nAdd ~= 0 then
		sText = string.format("%s, %+d", sText, nAdd);
	end
	local sNote = EffectManager.buildEffectOutput(sText);
	rRoll.nMod = (rRoll.nMod or 0) + nAdd;
	if rRoll.tNotifications then
		table.insert(rRoll.tNotifications, sNote);
	else
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc or "", sNote);
	end
end

local function addModifierNote(rRoll, nAdd, nCount)
	if rRoll.nEffectMod then
		ActionCore.applyModRollEffect(rRoll, nil, nAdd, nCount);
	else
		rRoll.nMod = (rRoll.nMod or 0) + nAdd;
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc or "", EffectManager.buildEffectOutput(nAdd));
	end
end

function applyEffectModifiers(rSource, rTarget, rRoll, tSourceTags, tDescriptors, tTargetTags, tUses, rUseTarget)
	local tAmounts = ActionsManagerGURPS4e.getRollAmounts(rSource, rTarget, rRoll, tSourceTags, tDescriptors, tTargetTags, tUses, rUseTarget);
	if tAmounts.nCount <= 0 then
		return;
	end
	rRoll.bDisabled = tAmounts.bDisabled;

	local sValueText = EffectAmountManager.getAmountsValueText(tAmounts);
	local nAdd = EffectAmountManager.roundValue(tAmounts.nAdd, tAmounts.sAddRound);
	if sValueText ~= "" then
		if rRoll.nTarget ~= nil then
			applyAmountsToTarget(rRoll, tAmounts);
		else
			applyAmountsToDice(rRoll, tAmounts);
		end
		addValueNote(rRoll, sValueText, nAdd);
	elseif #tAmounts.tAdd > 0 then
		addModifierNote(rRoll, nAdd, #tAmounts.tAdd);
	end
end

local function combatantId(rActor)
	return rActor and AbilitySequenceManager.getCombatantId(ActorManager.getCTNodeName(rActor)) or nil;
end

-- A saved roll skips the sheet's own check for a hidden roller, and a reveal before the dice land must not make it public
function markHiddenParticipants(rSource, rTarget, rRoll)
	if ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget) then
		rRoll.bSecret = true;
	end
end

function prepareCombatRoll(rSource, rTarget, rRoll)
	if not rRoll.bPreview and not rRoll.sGurpsStep and not rRoll.sDamageTargetID then
		rRoll.sOriginalSourceID = rSource and (combatantId(rSource) or "");
		rRoll.sOriginalTargetID = rTarget and (combatantId(rTarget) or "");
		rRoll.sOriginalTarget = rTarget and ActorManager.getCTNodeName(rTarget) or nil;
	end
	ActionsManagerGURPS4e.markHiddenParticipants(rSource, rTarget, rRoll);
	ActionsManagerGURPS4e.markHiddenGMDice(rRoll);
end

function matchesCombatRoll(rSource, rTarget, rRoll)
	return (not rRoll.sOriginalSourceID or rRoll.sOriginalSourceID == combatantId(rSource))
		and (not rRoll.sOriginalTargetID or rRoll.sOriginalTargetID == combatantId(rTarget));
end

function modAttack(rSource, rTarget, rRoll, sType)
	ActionsManagerGURPS4e.prepareCombatRoll(rSource, rTarget, rRoll);
	ActionsManagerGURPS4e.applyAttackEffects(rSource, rTarget, rRoll, sType);
	ActionsManagerGURPS4e.applyAttackSizeModifier(rSource, rTarget, rRoll, sType);
end

function applyAttackEffects(rSource, rTarget, rRoll, sAttackType)
	local nodeMode = DB.findNode(rRoll.sNode or "");
	local sMode = nodeMode and DB.getValue(nodeMode, "name", "") or "";
	local sWeapon = nodeMode and DB.getValue(DB.getChild(nodeMode, "..."), "name", "") or "";

	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll,
			{ EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.TAG_ATTACK },
			{ "attack", sAttackType, CharCombatManager.getModeAttribute(nodeMode), tNames = { sWeapon, sMode } }, { EffectManagerGURPS4e.TAG_ATTACK_AGAINST });
end

function applyAttackSizeModifier(rSource, rTarget, rRoll, sAttackType)
	local nSizeModifier = CombatManagerGURPS4e.getAttackSizeModifier(rSource, rTarget, sAttackType);
	if nSizeModifier ~= 0 then
		rRoll.nMod = (rRoll.nMod or 0) + nSizeModifier;
		rRoll.sDesc = string.format("%s [SM %+d]", rRoll.sDesc or "", nSizeModifier);
	end
end

function applyDiceAmounts(nDice, rRoll)
	local nValue = tonumber(rRoll and rRoll.nDiceSet) or nDice or 0;
	local nMult = tonumber(rRoll and rRoll.nDiceMult);
	if nMult then
		nValue = EffectAmountManager.roundValue(nValue * nMult, rRoll.sDiceRound);
	end
	return nValue;
end

--
-- Working shown in chat
--

local function getTargetWorkText(rRoll, nTarget)
	local sWork = rRoll.sTargetWork or "";
	local nMod = tonumber(rRoll.nMod) or 0;
	local bChanged = (sWork ~= "") and (sWork ~= tostring(nTarget));
	if (nMod == 0) and not bChanged then
		return "";
	end
	if sWork == "" then
		sWork = tostring(nTarget);
	end
	if nMod ~= 0 then
		sWork = string.format("%s%+d", sWork, nMod);
	end
	return string.format("(%s)=", sWork);
end

function getDiceWorkText(rRoll, nDice, nTotal)
	local sWork = (rRoll and rRoll.sDiceWork) or "";
	if sWork == "" then
		return "";
	end
	sWork = sWork:gsub(DICE_MARK, tostring(nDice));
	local nMod = tonumber(rRoll.nMod) or 0;
	if nMod ~= 0 then
		sWork = string.format("%s%+d", sWork, nMod);
	end
	return string.format("(%s)=(%s)", sWork, tostring(nTotal));
end

--
-- Tooltip previews
--

function applyPreviewEffects(rActor, rRoll, rTarget)
	if not rRoll or not rActor then
		return false;
	end
	local fnMod = ActionsManager.getModHandler(rRoll.sType);
	if not fnMod then
		return false;
	end
	rRoll.bPreview = true;
	fnMod(rActor, rTarget, rRoll);
	return true;
end

function getDiceRollPreview(rActor, rRoll, sLabel, sDice, sScale, bCanDisable)
	if not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll) then
		return nil;
	end
	if bCanDisable and DisabledRollManager.isDisabledAfterEffects(rRoll) then
		return ActionsManagerGURPS4e.getDisabledPreviewText(sLabel);
	end
	local sValue = ActionsManagerGURPS4e.getDicePreviewText(rRoll, sDice, sScale);
	return ActionsManagerGURPS4e.getPreviewText(sLabel, sValue, sDice .. (sScale or ""));
end

function getWeaponLabel(sWeapon, sMode)
	sWeapon, sMode = sWeapon or "", sMode or "";
	if (sWeapon ~= "") and (sMode ~= "") then
		return string.format("%s (%s)", sWeapon, sMode);
	end
	return sWeapon .. sMode;
end

function getRollLabel(rRoll)
	if (rRoll.sWeapon or "") == "" then
		return rRoll.sTargetDesc or "";
	end
	return ActionsManagerGURPS4e.getWeaponLabel(rRoll.sWeapon, rRoll.sMode);
end

function getLabelledText(sLabel, sText)
	if (sLabel or "") == "" then
		return sText;
	end
	return string.format("%s: %s", sLabel, sText);
end

function getPreviewText(sLabel, vValue, vBase)
	local sValue, sBase = tostring(vValue), tostring(vBase);
	if sValue == sBase then
		return nil;
	end
	return ActionsManagerGURPS4e.getLabelledText(sLabel, string.format(Interface.getString("roll_tooltip_aftereffects"), sValue, sBase));
end

function getDisabledPreviewText(sLabel)
	return ActionsManagerGURPS4e.getLabelledText(sLabel, Interface.getString("roll_tooltip_disabled"));
end

function getCurrentRollText(rRoll)
	if not rRoll then
		return nil;
	end
	local sScore = ActionsManagerGURPS4e.getRollTargetNumber(rRoll) .. ActionsManagerGURPS4e.getTargetFlag(rRoll);
	return ActionsManagerGURPS4e.getLabelledText(ActionsManagerGURPS4e.getRollLabel(rRoll), sScore);
end

function getRollPreview(rActor, rRoll, rTarget)
	if not rRoll then
		return nil;
	end
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	local nBase = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
	if (nBase == 0) or not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll, rTarget) then
		return nil;
	end
	local nScore = ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + (tonumber(rRoll.nMod) or 0);
	return getCappedScore(rRoll, nScore), nBase;
end

function getRollPreviewText(rActor, rRoll, rTarget)
	local nValue, nBase = ActionsManagerGURPS4e.getRollPreview(rActor, rRoll, rTarget);
	if DisabledRollManager.isDisabledAfterEffects(rRoll) then
		return ActionsManagerGURPS4e.getDisabledPreviewText(ActionsManagerGURPS4e.getRollLabel(rRoll));
	end
	if not nValue or (nValue == nBase) then
		return nil;
	end
	return ActionsManagerGURPS4e.getPreviewText(ActionsManagerGURPS4e.getRollLabel(rRoll), tostring(nValue) .. ActionsManagerGURPS4e.getTargetFlag(rRoll), nBase);
end

function getDicePreviewText(rRoll, sDice, sSuffix)
	local sText = sDice;
	if (rRoll.sDiceWork or "") ~= "" then
		sText = rRoll.sDiceWork:gsub(DICE_MARK, sDice);
	end
	sText = sText .. (sSuffix or "");
	local nMod = tonumber(rRoll.nMod) or 0;
	if nMod ~= 0 then
		sText = string.format("%s%+d", sText, nMod);
	end
	return sText;
end

--
-- Chat messages
--

function actionIcon(rRoll)
	local tAction = rRoll and GameSystem.actions[rRoll.sType or ""];
	return tAction and tAction.sIcon or "action_roll";
end

function createActionMessage(rSource, rRoll, rTarget)
	local rMessage = ActionsManager.createActionMessage(rSource, rRoll);
	rMessage.icon = ActionsManagerGURPS4e.actionIcon(rRoll);
	if rRoll.bGurpsPlayerDice then
		rMessage.secret = rRoll.bSecret;
	end
	-- A combatant can be hidden while the dice are rolling
	if ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget) then
		rMessage.secret = true;
	end
	if isModifierExcluded(rRoll) then
		rMessage.diemodifier = 0;
	end
	return rMessage;
end

function getTargetPrefix(rTarget, bSecret)
	if not rTarget or (not bSecret and CombatManager.isCTHidden(ActorManager.getCTNode(rTarget))) then
		return "";
	end
	return (rTarget.sName and (rTarget.sName .. ", ")) or "";
end

function getTargetFlag(rRoll)
	return string.match(tostring(rRoll.sTargetText or rRoll.nTarget or ""), "[uUfF]") or "";
end

function setSuccessRollText(rMessage, rTarget, rRoll, sLabel, sTargetFlag)
	local nTotal, nTarget, nBase, nUncapped = ActionsManagerGURPS4e.getCheckValues(rRoll);
	local sWork = getTargetWorkText(rRoll, nBase);
	local sResult, nBest;
	if SharedRollManager.isShared(rRoll) then
		-- Each target has its own cap
		nTarget = nUncapped or nTarget;
		sResult, nBest = SharedRollManager.getResultText(rRoll, nTotal, nTarget);
	else
		if nUncapped and (rRoll.bGurpsContestOpening or sWork ~= "") then
			sWork = string.format("%s(%d) -> ", sWork, nUncapped);
		end
		sResult = ActionsManagerGURPS4e.getRollResultText(nTotal, nTarget, ActionsManagerGURPS4e.isInvoluntaryRoll(rRoll));
	end

	rMessage.text = string.format("%s%s\n%s %s(%d%s)%s",
		ActionsManagerGURPS4e.getTargetPrefix(rTarget, rMessage.secret),
		rMessage.text,
		sLabel,
		sWork,
		nTarget,
		sTargetFlag or "",
		sResult ~= "" and ("\n" .. sResult) or ""
	);
	return nTotal, nBest or nTarget;
end

function createSuccessMessage(rSource, rTarget, rRoll, sLabel, sFlag)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll, rTarget);
	local nTotal, nTarget = ActionsManagerGURPS4e.setSuccessRollText(rMessage, rTarget, rRoll, sLabel, sFlag);
	return rMessage, nTotal, nTarget;
end

function createAttackMessage(rSource, rTarget, rRoll)
	local sLabel = ActionsManagerGURPS4e.getWeaponLabel(rRoll.sWeapon, rRoll.sMode);
	return ActionsManagerGURPS4e.createSuccessMessage(rSource, rTarget, rRoll, sLabel);
end

function outputRollMessage(rRoll, rMessage)
	if rRoll and rRoll.bTower then
		rMessage.secret = true;
	end
	if rMessage.secret then
		Comm.deliverChatMessage(rMessage, "");
	else
		Comm.deliverChatMessage(rMessage);
	end
end

function isMixedFriendlyResult(rSource, rTarget)
	return OptionsManager.getOption("SHRR") == "pconly" and ActorManager.isVisible(rTarget)
		and ActorManager.isFaction(rSource, "friend") ~= ActorManager.isFaction(rTarget, "friend");
end

function outputResultSummary(sSender, sText, bPublic, sPlayerText, sIcon)
	local rMessage = { font = "chat_record_share", icon = sIcon or "action_notice", sender = sSender, text = sText, secret = not bPublic };
	if bPublic then
		Comm.deliverChatMessage(rMessage);
		return;
	end
	Comm.deliverChatMessage(rMessage, "");
	local tUsers = sPlayerText and User.getActiveUsers() or {};
	if #tUsers > 0 then
		Comm.deliverChatMessage({ font = rMessage.font, icon = rMessage.icon, sender = sSender, text = sPlayerText }, tUsers);
	end
end

function isInjuryResultPrivate(rSource, rTarget, bPrivateResult)
	return bPrivateResult or CombatManager.isCTHidden(ActorManager.getCTNode(rSource)) or CombatManager.isCTHidden(ActorManager.getCTNode(rTarget));
end

function hideInjuryDetails(rTarget)
	return rTarget ~= nil and not ActorManager.isFaction(rTarget, "friend");
end

function getInjurySender(rSource, rTarget, bPrivateResult)
	if not rSource or ActorManager.getCreatureNodeName(rSource) == ActorManager.getCreatureNodeName(rTarget)
			or (not bPrivateResult and CombatManager.isCTHidden(ActorManager.getCTNode(rSource))) then
		return ActorManager.resolveDisplayName(rTarget);
	end
	return AttackResultChat.getSender(rSource, rTarget);
end

function outputInjuryResult(rSource, rTarget, tApplyData)
	local bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget, tApplyData.bPrivateResult);
	local sSender = ActionsManagerGURPS4e.getInjurySender(rSource or tApplyData.rHealer, rTarget, bPrivateResult);
	local sKind = (tApplyData.sPool == "CP" and "cp") or (tApplyData.bHealing and "healing") or "injury";
	if sKind == "cp" and tApplyData.nDelta < 0 then
		sKind = "cploss";
	end
	local nAmount = (sKind == "healing" or sKind == "cploss") and -tApplyData.nDelta or tApplyData.nDelta;
	local sHeader = Interface.getString("damage_message_" .. sKind .. "_tag") .. "\n";
	local sFull = string.format(Interface.getString("damage_message_" .. sKind .. "_gm"), nAmount, tApplyData.sPool);
	local sShort = Interface.getString("damage_message_" .. sKind);
	if nAmount == 0 and sKind ~= "healing" then
		sFull = Interface.getString("damage_message_" .. sKind .. "_none");
		sShort = sFull;
	end
	local rMessageGM = { font = "sheetlabel", icon = "action_notice", sender = sSender, text = sHeader .. sFull };
	local rMessagePlayer = { font = "sheetlabel", icon = "action_notice", sender = sSender, text = sHeader .. sShort };
	local bFullToPlayers = not bPrivateResult and ActionsManager.getShowResultToPlayer(rSource, rTarget);
	local tHit = tApplyData.tHit;
	local bIncludesInjury = (tApplyData.sPool ~= "CP") or (tHit and (tHit.tPools.HP or tHit.tPools.FP));
	local bShortOnly = bFullToPlayers and not tApplyData.bHealing and bIncludesInjury and
		ActionsManagerGURPS4e.hideInjuryDetails(rTarget);
	local bPrivateNotes = tApplyData.bPrivateNotes or ActionsManagerGURPS4e.hideInjuryDetails(rTarget);
	local rMessageNotes;
	if (tApplyData.sNotes or "") ~= "" then
		if bPrivateNotes and bFullToPlayers and not bShortOnly then
			rMessageNotes = { font = rMessageGM.font, icon = rMessageGM.icon, sender = sSender, text = sHeader .. tApplyData.sNotes, secret = true };
		else
			rMessageGM.text = rMessageGM.text .. "\n" .. tApplyData.sNotes;
		end
	end
	ActionsManager.outputResult(bPrivateResult or bShortOnly, rSource, rTarget, rMessageGM, rMessagePlayer);
	if bShortOnly then
		if Session.IsHost then
			local tUsers = User.getActiveUsers();
			if #tUsers > 0 then
				Comm.deliverChatMessage(rMessagePlayer, tUsers);
			end
		else
			Comm.addChatMessage(rMessagePlayer);
		end
	end
	if rMessageNotes then
		Comm.deliverChatMessage(rMessageNotes, "");
	end
end
