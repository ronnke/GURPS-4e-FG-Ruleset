--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local BEGIN = "gurpssequencebegin";
local RESULT = "gurpssequence";
local _tUses = {};
local _tWaitingForEffects = {};
local _tActiveSources = {};
local COMBATANT_ID = "gurpscombatantid";
local _tCombatants = {};
local _tPendingApplies = {};

function onInit()
	if Session.IsHost then
		CombatManager.setCustomDeleteCombatantHandler(AbilitySequenceManager.onCombatantDeleted);
		CombatManager.setCustomPostDeleteCombatantHandler(AbilitySequenceManager.onPostCombatantDeleted);
	end
	OOBManager.registerOOBMsgHandler(BEGIN, AbilitySequenceManager.handleBegin);
	OOBManager.registerOOBMsgHandler(RESULT, AbilitySequenceManager.handleResult);
	GameManager.addEventFunction("onEffectDelayedUpdateComplete", AbilitySequenceManager.onEffectsReady);

	for _,sType in ipairs({ "ability", "cost", "gain", "damage", "effect" }) do
		ActionsManagerGURPS4e.addPostResolveHandler(sType, AbilitySequenceManager.onStepResolved);
	end

	GameManager.setFunction("onActionGetRoll", AbilitySequenceManager.getQueuedRoll);
end

function onStepResolved(rSource, rTarget, rRoll)
	if rRoll.sType == "ability" and rRoll.sGurpsContest then
		ActionContest.onResult(rSource, rRoll);
	elseif rRoll.sType == "ability" and rSource and rRoll.sGurpsUse and not rRoll.bPreview then
		AbilitySequenceManager.onCheck(rSource, rRoll);
	elseif Session.IsHost and rRoll.sGurpsStep then
		AbilitySequenceManager.completeStep(rSource, rTarget, rRoll.sGurpsStep);
	end
end

local function onCombatantAdded(_, nodeCT)
	local sId = "ct" .. RequestManager.nextId();
	_tCombatants[DB.getPath(nodeCT)] = sId;
	DB.setValue(nodeCT, COMBATANT_ID, "string", sId);
end

local function onCombatantIdChanged(nodeId)
	local nodeCT = DB.getParent(nodeId);
	local sId = _tCombatants[DB.getPath(nodeCT)];
	if sId and DB.getValue(nodeCT, COMBATANT_ID, "") ~= sId then
		DB.setValue(nodeCT, COMBATANT_ID, "string", sId);
	end
end

function getCombatantId(sPath)
	if sPath == "" then
		return "-";
	end
	if Session.IsHost then
		return _tCombatants[sPath];
	end
	local nodeCT = DB.findNode(sPath);
	local sId = nodeCT and DB.getValue(nodeCT, COMBATANT_ID, "");
	if sId and sId ~= "" then
		return sId;
	end
end

function matchesRecipient(rTarget, sRecipient)
	if not sRecipient then
		return true;
	end
	return rTarget and ActorManager.getCTNode(rTarget)
		and _tCombatants[ActorManager.getCTNodeName(rTarget)] == sRecipient;
end

function deliverApply(msg)
	local sRecipient, sStep = msg.sGurpsRecipient, msg.sGurpsStep;
	if Session.IsHost and sRecipient and sStep then
		_tPendingApplies[sRecipient] = _tPendingApplies[sRecipient] or {};
		_tPendingApplies[sRecipient][sStep] = msg.type;
	end
	Comm.deliverOOBMessage(msg, "");
end

function acceptApply(rTarget, msg)
	local sRecipient, sStep = msg.sGurpsRecipient, msg.sGurpsStep;
	if not sRecipient and not sStep then
		return true;
	end
	local tPending = _tPendingApplies[sRecipient];
	if not tPending or not sStep or not msg.type or tPending[sStep] ~= msg.type
			or not AbilitySequenceManager.matchesRecipient(rTarget, sRecipient) then
		return false;
	end
	tPending[sStep] = nil;
	if not next(tPending) then
		_tPendingApplies[sRecipient] = nil;
	end
	return true;
end

local function isRemoved(tEntry, rTarget)
	local sPath = ActorManager.getCTNodeName(rTarget);
	local sRecipient = tEntry.tGurpsCombatants[sPath];
	return not sRecipient or not AbilitySequenceManager.matchesRecipient(rTarget, sRecipient);
end

local function isDeletedCaster(tEntry, rSource, sSource)
	return tEntry.sGurpsCaster and sSource == ActorManager.getCTNodeName(rSource)
		and _tCombatants[sSource] ~= tEntry.sGurpsCaster;
end

function getCurrentStep(rSource, sStep)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue and tQueue.tSet[1];
	if tEntry and tEntry.rGurpsRoll and tEntry.sType == sStep and tEntry.rGurpsRoll.sGurpsStep == sStep then
		return tEntry;
	end
end

function getStepOwner(rSource, rRoll)
	local tEntry = rRoll.sGurpsStep and AbilitySequenceManager.getCurrentStep(rSource, rRoll.sGurpsStep);
	return tEntry and tEntry.sGurpsOwner;
end

function acceptResult(rSource, rTarget, rRoll)
	if not rRoll.sGurpsStep then
		return true;
	end
	local tEntry = AbilitySequenceManager.getCurrentStep(rSource, rRoll.sGurpsStep);
	if not tEntry or not rTarget or not tEntry.tRecipients then
		return false;
	end
	local sActor = ActorManager.getCreatureNodeName(rTarget);
	local sRecipient = tEntry.tRecipients[sActor];
	if not sRecipient or tEntry.tCompleted[sActor] or not AbilitySequenceManager.matchesRecipient(rTarget, sRecipient) then
		return false;
	end
	if rRoll.sType == "effect" and (rRoll.sTargets or "") ~= "" then
		local tPaths = {};
		for _,sPath in ipairs(StringManager.split(rRoll.sTargets, "|", true)) do
			if _tCombatants[sPath] and _tCombatants[sPath] == tEntry.tGurpsCombatants[sPath] and DB.findNode(sPath) then
				table.insert(tPaths, sPath);
			end
		end
		if #tPaths == 0 then
			return false;
		end
		rRoll.sTargets = table.concat(tPaths, "|");
	end
	tEntry.tRecipients[sActor] = nil;
	rRoll.sGurpsRecipient = sRecipient;
	return true;
end

local function getEffectRoll(rRoll)
	if rRoll.bTower and rRoll.bGurpsSelf then
		local sPrefix = "[" .. Interface.getString("dicetower_tag") .. "] ";
		if (rRoll.sDesc or ""):sub(1, #sPrefix) == sPrefix then
			local rEffectRoll = UtilityManager.copyDeep(rRoll);
			rEffectRoll.sDesc = rRoll.sDesc:sub(#sPrefix + 1);
			return rEffectRoll;
		end
	end
	return rRoll;
end

function onTabletopInit()
	if Session.IsHost then
		for _,sKey in ipairs(CombatManager.getTrackerKeys()) do
			DB.addHandler(CombatManager.getTrackerPath(sKey), "onChildAdded", onCombatantAdded);
			for _,nodeCT in pairs(CombatManager.getCombatantNodes(sKey)) do
				onCombatantAdded(nil, nodeCT);
			end
		end
		CombatManager.addAllCombatantFieldChangeHandler(COMBATANT_ID, "onUpdate", onCombatantIdChanged);
	end

	local fnEffect = ActionsManager.getResultHandler("effect");
	if Session.IsHost and fnEffect then
		ActionsManager.registerResultHandler("effect", function(rSource, rTarget, rRoll)
			rTarget = ActionsManagerGURPS4e.getTowerTarget(rSource, rTarget, rRoll);
			if AbilitySequenceManager.acceptResult(rSource, rTarget, rRoll) then
				return fnEffect(rSource, rTarget, getEffectRoll(rRoll));
			end
		end);
	end
end

local function isUnpaid(rSource)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue and tQueue.tSet[1];
	return tEntry ~= nil and tEntry.bPaid == false;
end

local function advanceQueue(rSource, bCancel)
	local sSource = ActorManager.getCreatureNodeName(rSource);
	bCancel = bCancel or isUnpaid(rSource);
	_tActiveSources[sSource] = nil;
	local rCurrent = ActorManager.resolveActor(sSource) or rSource;
	if bCancel then
		ActionsPerformManager.dequeueActorActionQueueData(rCurrent);
		ActionsPerformManager.performNextQueueAction(rCurrent);
	else
		ActionsPerformManager.finalizeQueueAction(rCurrent);
	end
	SequenceThrowManager.withdrawStale();
end

local function cancelUse(rSource, sStep)
	if not Session.IsHost or not AbilitySequenceManager.getCurrentStep(rSource, sStep) then
		return;
	end
	_tWaitingForEffects[sStep] = nil;
	advanceQueue(rSource, true);
end

function recordPayment(rSource, sStep, bPaid)
	local tEntry = AbilitySequenceManager.getCurrentStep(rSource, sStep);
	if tEntry then
		tEntry.bPaid = tEntry.bPaid or bPaid;
	end
end

function cancelManualStep(rSource, sStep)
	cancelUse(rSource, sStep);
end

function holdLinkedCheck(rSource, tRolls, fnResume)
	local sStep = tRolls[1].sGurpsStep;
	local function cancel()
		cancelUse(rSource, sStep);
	end
	return ConsciousnessManager.holdIfRequired(rSource, tRolls, function()
		local tEntry = AbilitySequenceManager.getCurrentStep(rSource, sStep);
		if tEntry and AbilitySequenceManager.matchesRecipient(rSource, tEntry.sGurpsCaster) then
			-- A target can be hidden during the check
			AbilitySequenceManager.updateStepSecrecy(rSource, tRolls[1], true);
			fnResume();
		else
			cancel();
		end
	end, cancel);
end

local function hideRoll(rRoll)
	rRoll.bSecret, rRoll.bPrivateResult, rRoll.bGurpsPlayerDice = true, true, nil;
end

local function makeSecret(tQueue, rRoll)
	tQueue.bGurpsSecret = true;
	hideRoll(rRoll);
end

function setStepTargets(rSource, rRoll, tGroups)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue.tSet[1];
	if tEntry.sTargeting == "none" and #tGroups > 0 then
		tQueue.tActionTargets = { rSource };
		return true;
	end
	tEntry.tRecipients = {};
	local tTargets, tSeen = {}, {};
	for _,tGroup in ipairs(tGroups) do
		for _,rTarget in ipairs(tGroup) do
			local sTarget = ActorManager.getCreatureNodeName(rTarget);
			if not tSeen[sTarget] then
				tSeen[sTarget] = true;
				local sPath = ActorManager.getCTNodeName(rTarget);
				if not tEntry.tGurpsCombatants[sPath] then
					tEntry.tGurpsCombatants[sPath] = _tCombatants[sPath];
				end
				tEntry.tRecipients[sTarget] = tEntry.tGurpsCombatants[sPath];
				table.insert(tTargets, rTarget);
			end
			if CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
				makeSecret(tQueue, rRoll);
			end
		end
	end
	tQueue.tActionTargets = tTargets;
	if #tTargets == 0 then
		_tWaitingForEffects[rRoll.sGurpsStep] = rSource;
		return false;
	end
	return true;
end

function completeStep(rSource, rTarget, sStep)
	local tEntry = AbilitySequenceManager.getCurrentStep(rSource, sStep);
	if tEntry and tEntry.sTargeting == "none" then
		rTarget = rSource;
	end
	if not tEntry or not rTarget then
		return;
	end
	local sTarget = ActorManager.getCreatureNodeName(rTarget);
	if tEntry.tCompleted[sTarget] then
		return;
	end
	tEntry.tCompleted[sTarget] = true;
	if ActionsPerformManager.checkActionComplete(rSource, rTarget, { sType = sStep }) then
		if EffectManager.isDelayedUpdate() then
			_tWaitingForEffects[sStep] = rSource;
		else
			advanceQueue(rSource);
		end
	end
end

function onCombatantDeleted(nodeCT)
	local sPath = DB.getPath(nodeCT);
	local sRecipient = _tCombatants[sPath];
	if sRecipient then
		_tPendingApplies[sRecipient] = nil;
	end
	_tCombatants[sPath] = nil;
	-- The end of a contest can start the steps of a shared roll, which must not reach this combatant
	ActionContest.onCombatantDeleted(sPath);
end

function onPostCombatantDeleted()
	local tRetire, tCancel = {}, {};
	for sSource,rSource in pairs(_tActiveSources) do
		local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
		local tEntry = tQueue and tQueue.tSet[1];
		if not tEntry or not tEntry.tGurpsCombatants then
			_tActiveSources[sSource] = nil;
		elseif isDeletedCaster(tEntry, rSource, sSource) then
			table.insert(tCancel, { rSource, tEntry.sType });
		elseif tEntry.sTargeting ~= "none" then
			for _,rTarget in ipairs(tQueue.tActionTargets) do
				if isRemoved(tEntry, rTarget) then
					table.insert(tRetire, { rSource, rTarget, tEntry.sType });
				end
			end
		end
	end
	for _,t in ipairs(tCancel) do
		cancelUse(unpack(t));
	end
	for _,t in ipairs(tRetire) do
		AbilitySequenceManager.completeStep(unpack(t));
	end
end

function onEffectsReady()
	if EffectManager.isDelayedUpdate() or not next(_tWaitingForEffects) then
		return;
	end
	local tWaiting = _tWaitingForEffects;
	_tWaitingForEffects = {};
	for sStep,rSource in pairs(tWaiting) do
		if AbilitySequenceManager.getCurrentStep(rSource, sStep) then
			advanceQueue(rSource);
		end
	end
end

local function warn(sKey)
	RollPresentationManager.present("sequence notice", ChatManager.SystemMessage, Interface.getString("gurps_sequence_" .. sKey));
end

local function getCustomSource(sPath)
	local sRecord, sModule = sPath:match("^([^@]*)(.*)$");
	local sSource = sRecord:match("^(.+)%.combat%.actionlist%.[^.]+$") or AbilityActionManager.getSheetActionSource(sRecord);
	return sSource and (sSource .. sModule);
end

local function getRollSettings(nodeStep, rSource)
	local sList, sRef, nFixed, sLookup = AbilityActionManager.getRollSelection(nodeStep, rSource);
	local sSettings = string.format("%q %q %s %s", sList, sRef, DB.getValue(nodeStep, "rollmod", 0), nFixed or 0);
	local nCap = AbilityActionManager.getRollCap(nodeStep);
	if nCap then
		sSettings = sSettings .. " cap " .. nCap;
	end
	local sRange = RollRangeManager.getMode(nodeStep);
	if sRange ~= "" then
		sSettings = sSettings .. " range " .. sRange;
	end
	return sLookup and (sSettings .. " " .. sLookup) or sSettings;
end

local function readAction(node)
	local tSteps = AbilityActionManager.getOrderedSteps(node);
	return {
		node = node, tSteps = tSteps, nodeAbility = AbilityActionManager.getOpeningAbility(node),
		nodeFirst = AbilityActionManager.getOpeningStep(node, tSteps),
		nodeContest = ContestManager.getStep(node, tSteps),
	};
end

local function getSettings(tAction, rSource)
	local tSettings = { "action" };
	local sRange = tAction.nodeAbility and RollRangeManager.getMode(tAction.node) or "";
	if sRange ~= "" then
		table.insert(tSettings, "range " .. sRange);
	end
	if SharedRollManager.isEnabled(tAction.node, tAction.tSteps) then
		table.insert(tSettings, "shared");
	end
	local nodeFirst = tAction.nodeFirst;
	if nodeFirst then
		table.insert(tSettings, DB.getName(nodeFirst));
		table.insert(tSettings, DB.getValue(nodeFirst, "expression", ""));
		table.insert(tSettings, getRollSettings(nodeFirst, rSource));
	end
	local nodeContest = tAction.nodeContest;
	if nodeContest then
		table.insert(tSettings, ContestManager.getSettings(nodeContest));
	elseif nodeContest == false then
		return nil;
	end
	return table.concat(tSettings, "|");
end

local function getOpeningRange(tAction)
	return RollRangeManager.getMode(tAction.nodeAbility and tAction.node or tAction.nodeFirst);
end

local function getOpeningCap(tAction, rSource, sOpponentCT)
	local nRollCap = AbilityActionManager.getRollCap(tAction.nodeFirst);
	local nContestCap = tAction.nodeContest
		and ContestManager.getCapAgainst(tAction.nodeContest, rSource, ActorManager.resolveActor(sOpponentCT));
	if nRollCap and nContestCap then
		return math.min(nRollCap, nContestCap);
	end
	return nRollCap or nContestCap;
end

-- Either every opponent has a cap or none does
local function getOpeningCaps(tAction, rSource, tPaths)
	local tCaps = {};
	for i,sPath in ipairs(tPaths) do
		tCaps[i] = getOpeningCap(tAction, rSource, sPath);
	end
	return tCaps;
end

local function getTargeting(rRoll, sRecipient)
	if rRoll.sType == "ability" then
		return "none";
	end
	if rRoll.sType == "effect" and rRoll.bSelfTarget then
		return rRoll.sTargets and "totargets" or "self";
	end
	if sRecipient == "self" then
		return "self";
	end
	return rRoll.sType == "effect" and "all" or "each";
end

function hasSequence(node)
	local nSteps = AbilityActionManager.getOpeningAbility(node) and 1 or 0;
	for _,nodeStep in ipairs(DB.getChildList(node, "gurpsactions")) do
		local sWhen = DB.getValue(nodeStep, "condition", "");
		if (sWhen == "" or sWhen == "success" or sWhen == "failure") and AbilityActionManager.isConfigured(nodeStep) then
			nSteps = nSteps + 1;
			if nSteps == 2 then
				return true;
			end
		end
	end
	return false;
end

local function getStepSettings(nodeStep, node, rSource, sType, sWhen)
	local sRoll = sType == "roll" and getRollSettings(nodeStep, rSource) or "";
	return string.format("%q %q %q %s %q %q %s %q %q %q %q %q", DB.getName(nodeStep), sWhen,
		DB.getValue(nodeStep, "name", ""), sRoll, sType, DB.getValue(nodeStep, "expression", ""),
		DB.getValue(nodeStep, "duration", 0), DB.getValue(nodeStep, "durationexpr", ""),
		DB.getValue(nodeStep, "unit", ""), DB.getValue(nodeStep, "expiration", ""), DB.getValue(nodeStep, "initsource", ""),
		AbilityActionManager.getStepTarget(nodeStep, node));
end

local function getBranches(tAction, rSource, sOutcome)
	local sName = string.format("%q", AbilityActionManager.getActionName(tAction.node));
	local tBranches, tRows;
	if sOutcome then
		tBranches, tRows = { [sOutcome] = { sName } }, {};
	else
		tBranches = { success = { sName }, failure = { sName }, tie = tAction.nodeContest and { sName } or nil };
	end
	for i,v in ipairs(tAction.tSteps) do
		local sWhen = DB.getValue(v, "condition", "");
		local sType = DB.getValue(v, "type", "");
		local bOpening = not tAction.nodeAbility and i == 1 and sType == "roll";
		if not bOpening and sType ~= "contest" and (sWhen == "" or tBranches[sWhen]) and AbilityActionManager.isConfigured(v) then
			local sStep = getStepSettings(v, tAction.node, rSource, sType, sWhen);
			if sWhen == "" then
				for _,tBranch in pairs(tBranches) do
					table.insert(tBranch, sStep);
				end
			else
				table.insert(tBranches[sWhen], sStep);
			end
			if tRows then
				table.insert(tRows, v);
			end
		end
	end
	for sKey,tBranch in pairs(tBranches) do
		tBranches[sKey] = table.concat(tBranch, "\n");
	end
	return tBranches, tRows;
end

local function buildEntries(rSource, node, tRows)
	local tEntries = {};
	local sName = AbilityActionManager.getActionName(node);
	for _,v in ipairs(tRows) do
		local sRecipient = AbilityActionManager.getStepTarget(v, node);
		local tRolls, sDuration = AbilityActionManager.getLinkedRolls(v, rSource, sName);
		if #tRolls == 0 then
			warn("invalid");
			return;
		end
		for _,rRoll in ipairs(tRolls) do
			rRoll.sGurpsStep = "gurpslinked" .. RequestManager.nextId();
			table.insert(tEntries, { sType = rRoll.sGurpsStep, rGurpsRoll = rRoll, tCompleted = {},
				sGurpsDuration = sDuration, sTargeting = getTargeting(rRoll, sRecipient) });
		end
	end
	return tEntries;
end

local function getTargetMode(tAction)
	local nodeContest = tAction.nodeContest;
	if nodeContest == false then
		return "invalid";
	elseif nodeContest then
		return "contest", true;
	end
	local nodeFirst = tAction.nodeAbility or tAction.nodeFirst;
	local sMode;
	for _,nodeStep in ipairs(tAction.tSteps) do
		local sWhen = DB.getValue(nodeStep, "condition", "");
		if DB.getValue(nodeStep, "type", "") ~= "roll"
				and AbilityActionManager.isConfigured(nodeStep) and
				(sWhen == "" or sWhen == "success" or (nodeFirst and sWhen == "failure")) then
			local sRecipient = AbilityActionManager.getStepTarget(nodeStep, tAction.node);
			if sMode and sMode ~= sRecipient then
				return "mixed", nodeFirst ~= nil;
			end
			sMode = sRecipient;
		end
	end
	return sMode or "none", nodeFirst ~= nil;
end

-- A step set to Self reaches the actor through its tracker entry
local function needsCaster(tAction, rSource, sMode)
	if sMode ~= "contest" then
		return sMode == "self" or sMode == "mixed";
	elseif not ActionContest.isEnabled(rSource) then
		return false;
	end
	for _,nodeStep in ipairs(tAction.tSteps) do
		if DB.getValue(nodeStep, "type", "") ~= "roll" and DB.getValue(nodeStep, "condition", "") ~= "manual"
				and AbilityActionManager.isConfigured(nodeStep)
				and AbilityActionManager.getStepTarget(nodeStep, tAction.node) == "self" then
			return true;
		end
	end
	return false;
end

function handleBegin(msg, bLocal)
	if not Session.IsHost or (msg.sUse or "") == "" then
		return;
	end
	local rSource = ActorManager.resolveActor(msg.sSource);
	if not rSource or (not bLocal and (not ActorManager.isPC(rSource)
			or not RequestManager.matchesOwner(rSource, msg.sUser))) then
		return;
	end
	local sKey = msg.sSource .. "|" .. msg.sUse;
	if _tUses[sKey] then
		return;
	end
	local sSourceCT = ActorManager.getCTNodeName(rSource);
	if not msg.sSourceID or msg.sSourceID ~= AbilitySequenceManager.getCombatantId(sSourceCT) then
		return;
	end
	local tPaths = StringManager.split(msg.sTargets or "", "|", true);
	local tIDs = StringManager.split(msg.sTargetIDs or "", "|", true);
	if getCustomSource(msg.sAbility or "") ~= msg.sSource then
		return;
	end
	local node = DB.findNode(msg.sAbility);
	if not node or #tIDs ~= #tPaths then
		return;
	end
	local tAction = readAction(node);
	local sMode, bHasCheck = getTargetMode(tAction);
	if sMode == "invalid" or sMode ~= msg.sTargetMode or (sSourceCT == "" and needsCaster(tAction, rSource, sMode)) then
		return;
	end
	local bShared, bRange = msg.sShared == "1", getOpeningRange(tAction) ~= "";
	if bShared and not SharedRollManager.isEnabled(node, tAction.tSteps) or (not bShared and bRange and #tPaths > 1) then
		warn("changed");
		return;
	elseif bShared then
		if #tPaths < 2 or msg.sRangeTargets ~= msg.sTargets
				or #SharedRollManager.getDistinctPaths(tPaths, sMode == "contest" and sSourceCT) ~= #tPaths then
			return;
		end
	elseif (sMode == "contest" and (#tPaths ~= 1 or tPaths[1] == sSourceCT))
			or (#tPaths == 0 and sMode ~= "none" and sMode ~= "mixed")
			or (sMode == "self" and (#tPaths ~= 1 or tPaths[1] ~= sSourceCT)) then
		return;
	end
	local tCombatants = {};
	if sSourceCT ~= "" then
		tCombatants[sSourceCT] = msg.sSourceID;
	end
	for i,sPath in ipairs(tPaths) do
		if tCombatants[sPath] and tCombatants[sPath] ~= tIDs[i] then
			return;
		end
		if _tCombatants[sPath] == tIDs[i] then
			tCombatants[sPath] = tIDs[i];
		end
	end
	local tRangeTargets = {};
	for _,sPath in ipairs(SharedRollManager.getDistinctPaths(StringManager.split(msg.sRangeTargets or "", "|", true))) do
		if _tCombatants[sPath] then
			table.insert(tRangeTargets, { sPath = sPath, sID = _tCombatants[sPath] });
		end
	end
	_tUses[sKey] = { tGurpsCombatants = tCombatants, sTargets = msg.sTargets, sAbility = msg.sAbility, bHasCheck = bHasCheck,
		sSettings = getSettings(tAction, rSource), nCap = not bShared and getOpeningCap(tAction, rSource, tPaths[1]) or nil,
		tPaths = bShared and tPaths or nil, tCaps = bShared and getOpeningCaps(tAction, rSource, tPaths) or nil,
		sSourceCT = sSourceCT, sTargetMode = sMode, sOwner = not bLocal and msg.sUser or nil,
		tBranches = getBranches(tAction, rSource), tRangeTargets = tRangeTargets, bRange = bRange,
	};
end

local function getTargetPaths(tTargets)
	local tPaths = {};
	for i,rTarget in ipairs(tTargets) do
		tPaths[i] = ActorManager.getCTNodeName(rTarget);
	end
	return tPaths;
end

local function sendBegin(node, rSource, rRoll, sMode, tPaths)
	local sSourceID = AbilitySequenceManager.getCombatantId(ActorManager.getCTNodeName(rSource));
	if not sSourceID then
		warn("sync");
		return;
	end
	local tTargetIDs = {};
	for i,sPath in ipairs(tPaths) do
		tTargetIDs[i] = AbilitySequenceManager.getCombatantId(sPath);
		if not tTargetIDs[i] then
			warn("sync");
			return;
		end
	end
	rRoll.sGurpsAction = DB.getPath(node);
	rRoll.sGurpsUse = (Session.UserName or "") .. "-" .. RequestManager.nextId();
	rRoll.sGurpsTargets = table.concat(tPaths, "|");
	local msg = { type = BEGIN, sSource = ActorManager.getCreatureNodeName(rSource), sUser = Session.UserName,
		sSourceID = sSourceID, sTargetMode = sMode, sTargetIDs = table.concat(tTargetIDs, "|"),
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sGurpsAction, sTargets = rRoll.sGurpsTargets,
		sRangeTargets = rRoll.sGurpsRangeTargets, sShared = SharedRollManager.isShared(rRoll) and "1" or nil };
	if Session.IsHost then
		AbilitySequenceManager.handleBegin(msg, true);
	else
		Comm.deliverOOBMessage(msg, "");
	end
	return rRoll;
end

-- Checks what is the same for every target
local function canBegin(tAction, rRoll, bSkipCheck)
	if not bSkipCheck and ActionsManagerGURPS4e.getRollTargetNumber(rRoll) <= 0 then
		warn("invalid");
		return false;
	elseif tAction.nodeContest == false then
		warn("contest_invalid");
		return false;
	end
	return true;
end

-- tShared holds the paths of the targets of a roll for all of them
local function beginUse(tAction, rSource, rRoll, rTarget, tShared)
	local sMode = getTargetMode(tAction);
	local tPaths = tShared or {};
	if not tShared and sMode ~= "none" then
		if sMode == "self" or rTarget then
			tPaths = getTargetPaths({ sMode == "self" and rSource or rTarget });
		else
			tPaths = getTargetPaths(RollRangeManager.getSelectedTargets(rSource));
		end
	end
	if sMode == "contest" then
		if not tShared and (#tPaths ~= 1 or tPaths[1] == "" or tPaths[1] == ActorManager.getCTNodeName(rSource)) then
			warn("contest_target");
			return;
		end
		rRoll.bGurpsContestOpening = true;
		if CombatManager.isCTHidden(tPaths[1]) then
			rRoll.bSecret = true;
		end
	end
	if ActorManager.getCTNodeName(rSource) == "" and needsCaster(tAction, rSource, sMode) then
		warn("caster");
		return;
	end
	if sMode == "targets" and (tPaths[1] or "") == "" then
		warn("target");
		return;
	end
	rRoll = rRoll or { bSecret = Input.isControlPressed() and (Session.IsHost or ActionsManagerGURPS4e.isTowerRequested()) };
	rRoll.sGurpsSettings = getSettings(tAction, rSource);
	rRoll.sGurpsRange = getOpeningRange(tAction);
	rRoll.sGurpsRangeTargets = table.concat(tShared or getTargetPaths(RollRangeManager.getSelectedTargets(rSource, rTarget)), "|");
	if Session.IsHost and tShared then
		rRoll.sGurpsTargetCaps = table.concat(getOpeningCaps(tAction, rSource, tPaths), "|");
	elseif Session.IsHost then
		rRoll.nGurpsRollCap = getOpeningCap(tAction, rSource, tPaths[1]);
	else
		rRoll.nGurpsRollCap = AbilityActionManager.getRollCap(tAction.nodeFirst);
		rRoll.nGurpsContestCap = tAction.nodeContest and ContestManager.getCap(tAction.nodeContest) or nil;
	end
	return sendBegin(tAction.node, rSource, rRoll, sMode, tPaths);
end

local function getSheetSequence(rSource, rRoll)
	if not rSource or not rRoll.sAbilityNode or rRoll.sGurpsUse or rRoll.sGurpsStep then
		return;
	end
	local sRecord, sModule = rRoll.sAbilityNode:match("^([^@]*)(.*)$");
	local sAction = sRecord .. ".combataction" .. sModule;
	if getCustomSource(sAction) ~= ActorManager.getCreatureNodeName(rSource) then
		return;
	end
	local node = DB.findNode(sAction);
	if node and AbilitySequenceManager.hasSequence(node) and (Session.IsHost or RequestManager.ownsPC(rSource)) then
		return node;
	end
end

function startsSequence(rSource, rRoll)
	return rRoll.bGurpsSheetRoll and getSheetSequence(rSource, rRoll) ~= nil;
end

function prepareSheetRoll(rSource, rTarget, rRoll)
	local node = getSheetSequence(rSource, rRoll);
	local tAction = node and readAction(node);
	if tAction and canBegin(tAction, rRoll) then
		beginUse(tAction, rSource, rRoll, rTarget);
	end
end

-- Returns one roll per target for a Contest or a range, or nothing if there is no target or the roll needs none.
-- One roll for all targets stays a single roll. With an action, each roll begins its own use.
local function getTargetRolls(tAction, rSource, rRoll, tTargets)
	local nodeContest = tAction and tAction.nodeContest;
	if not nodeContest and not RollRangeManager.hasRange(rRoll) then
		return;
	end
	local tRolls, tSeen = {}, {};
	local sExcluded = nodeContest and ActorManager.getCTNodeName(rSource);
	local tShared = rRoll.bGurpsShared and SharedRollManager.getDistinctPaths(getTargetPaths(tTargets), sExcluded) or {};
	if #tShared > 1 then
		local rSharedRoll = UtilityManager.copyDeep(rRoll);
		rSharedRoll.sGurpsRangeTargets = table.concat(tShared, "|");
		rSharedRoll.bSecret = rSharedRoll.bSecret or SharedRollManager.hasHiddenTarget(rSharedRoll) or nil;
		return { (not tAction or beginUse(tAction, rSource, rSharedRoll, nil, tShared)) and rSharedRoll or nil };
	end
	local sSplit = (Session.UserName or "") .. "-" .. RequestManager.nextId();
	for _,rTarget in ipairs(tTargets) do
		local sPath = ActorManager.getCTNodeName(rTarget);
		if sPath ~= "" and sPath ~= sExcluded and not tSeen[sPath] then
			tSeen[sPath] = true;
			local rTargetRoll = UtilityManager.copyDeep(rRoll);
			rTargetRoll.bGurpsSheetRoll = nil;
			rTargetRoll.sGurpsRangeTargets, rTargetRoll.sGurpsSplit = sPath, sSplit;
			if not tAction or beginUse(tAction, rSource, rTargetRoll, rTarget) then
				if CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
					rTargetRoll.bSecret = true;
				elseif #tTargets > 1 then
					rTargetRoll.sGurpsOpponent = ActorManager.resolveDisplayName(rTarget);
				end
				table.insert(tRolls, rTargetRoll);
			end
		end
	end
	return next(tSeen) and tRolls;
end

-- Replaces a roll that needs one for each target, before a consciousness check can hold it and again after the check.
-- Returns true if the new rolls no longer share a target.
function splitByTarget(rSource, tRolls, tGroups)
	local rRoll = tRolls[1];
	if #tRolls ~= 1 or rRoll.bPreview or rRoll.sGurpsRangeTargets then
		return;
	end
	if rRoll.bGurpsSheetRoll or rRoll.bGurpsOpening then
		SharedRollManager.readOpening(rRoll, DB.findNode(rRoll.sAbilityNode or ""));
	end
	local node = rRoll.bGurpsSheetRoll and getSheetSequence(rSource, rRoll);
	local tAction = node and readAction(node);
	local nodeContest = tAction and tAction.nodeContest;
	if not nodeContest and not RollRangeManager.hasRange(rRoll) then
		return;
	end
	local tTargets = {};
	for _,tGroup in ipairs(tGroups) do
		for _,rTarget in ipairs(tGroup) do
			table.insert(tTargets, rTarget);
		end
	end
	if #tTargets == 0 then
		tTargets = RollRangeManager.getSelectedTargets(rSource);
	end
	-- Targets can still be selected while a check holds the roll
	if #SharedRollManager.getDistinctPaths(getTargetPaths(tTargets), nodeContest and ActorManager.getCTNodeName(rSource)) == 0 then
		return;
	end
	local tTargetRolls;
	if tAction and canBegin(tAction, rRoll) then
		tTargetRolls = getTargetRolls(tAction, rSource, rRoll, tTargets);
	end
	if not tTargetRolls or #tTargetRolls == 0 then
		-- The entry still makes its ordinary check
		rRoll.bGurpsSheetRoll = nil;
		tTargetRolls = getTargetRolls(nil, rSource, rRoll, tTargets);
	end
	for i,rTargetRoll in ipairs(tTargetRolls or {}) do
		tRolls[i] = rTargetRoll;
	end
	-- A roll dropped on its only opponent keeps that target
	return tTargetRolls ~= nil and #tTargets > 1;
end

local function getOpeningRoll(tAction, rSource)
	if tAction.nodeAbility then
		return AbilityActionManager.getOpeningCheck(tAction.nodeAbility);
	end
	if tAction.nodeFirst then
		return AbilityActionManager.getLinkedRolls(tAction.nodeFirst, rSource, AbilityActionManager.getActionName(tAction.node))[1];
	end
	return nil, true;
end

local function getRunner(node)
	local rSource = node and getCustomSource(DB.getPath(node)) and ActorManagerGURPS4e.resolveActor(node);
	if rSource and not Session.IsHost and not RequestManager.ownsPC(rSource) then
		warn("owner");
		return;
	end
	return rSource;
end

function encodeDrag(node, draginfo)
	local rSource = getRunner(node);
	if rSource then
		local rRoll = { sType = "ability", sDesc = AbilityActionManager.getActionName(node), aDice = {}, nMod = 0, sGurpsRun = DB.getPath(node) };
		ActionsManager.encodeActionForDrag(draginfo, rSource, rRoll.sType, { rRoll });
		draginfo.setIcon("action_sequence");
		return true;
	end
end

function start(node, rTarget)
	local rSource = getRunner(node);
	if not rSource then
		return;
	end
	local tAction = readAction(node);
	local rRoll, bSkipCheck = getOpeningRoll(tAction, rSource);
	if bSkipCheck then
		local _, tRows = getBranches(tAction, rSource, "success");
		if #tRows == 0 then
			warn("empty");
			return;
		end
	end
	if rRoll and not ActionsManagerGURPS4e.isTowerRequested() and ActionsManagerGURPS4e.answerWaitingCheck(rSource, { rRoll }, true) then
		return;
	end
	if not canBegin(tAction, rRoll, bSkipCheck) then
		return;
	end
	local tRolls = rRoll and getTargetRolls(tAction, rSource, rRoll, RollRangeManager.getSelectedTargets(rSource, rTarget));
	if not tRolls then
		rRoll = beginUse(tAction, rSource, rRoll, rTarget);
		if not rRoll then
			return;
		elseif bSkipCheck then
			AbilitySequenceManager.onCheck(rSource, rRoll, "success");
			return;
		end
		tRolls = { rRoll };
	end
	-- A Contest opening finds its opponent by itself
	ActionsManagerGURPS4e.performMultiAction(nil, rSource, "ability", tRolls, not tAction.nodeContest and rTarget or nil);
end

function cancelOpening(rSource, rRoll)
	if rSource and rRoll.sType == "ability" and rRoll.sGurpsUse and not rRoll.bPreview then
		AbilitySequenceManager.onCheck(rSource, rRoll, "cancel");
	end
end

function onCheck(rSource, rRoll, sOutcome)
	local msg = {
		type = RESULT, sSource = ActorManager.getCreatureNodeName(rSource), sUser = Session.UserName,
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sGurpsAction, sTargets = rRoll.sGurpsTargets,
		sSettings = rRoll.sGurpsSettings, sOutcome = sOutcome,
		sSecret = ActionsManagerGURPS4e.isRollSecret(rRoll) and "1" or "0", sRangeMods = rRoll.sGurpsRangeMods,
	};
	if not sOutcome then
		local nTotal, nTarget = ActionsManagerGURPS4e.getUncappedCheckValues(rRoll);
		msg.sTotal, msg.sTarget = tostring(nTotal), tostring(nTarget);
		msg.sOutcome = ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget) and "success" or "failure";
	end
	if Session.IsHost then
		AbilitySequenceManager.handleResult(msg, true, rRoll);
	else
		Comm.deliverOOBMessage(msg, "");
	end
end

local function getResultContext(tUse, msg)
	local tOpening;
	if tUse.bHasCheck then
		local nTotal, nTarget = tonumber(msg.sTotal), tonumber(msg.sTarget);
		if not nTotal or nTotal % 1 ~= 0 or nTotal < 3 or nTotal > 18 or not nTarget or nTarget % 1 ~= 0 then
			return;
		end
		tOpening = ActionsManagerGURPS4e.getRollResult(nTotal, nTarget);
		if tOpening.bSuccess ~= (msg.sOutcome == "success") then
			return;
		end
	elseif msg.sOutcome ~= "success" or msg.sTotal or msg.sTarget then
		return;
	end
	local tMods = tUse.tPaths and SharedRollManager.readModifiers(msg.sRangeMods, #tUse.tPaths, tUse.bRange);
	if tUse.tPaths and not tMods then
		return;
	end
	return {
		sUse = msg.sUse, sSource = msg.sSource, sAbility = tUse.sAbility, sTargets = tUse.sTargets,
		sOutcome = msg.sOutcome, tOpening = tOpening, tRangeMods = tMods,
	};
end

local function resolveTargets(tUse)
	local tTargets, tSeen = {}, {};
	for _,sPath in ipairs(StringManager.split(tUse.sTargets, "|", true)) do
		local rTarget = ActorManager.resolveActor(sPath);
		if rTarget and ActorManager.getCTNodeName(rTarget) == sPath and not tSeen[sPath] and not isRemoved(tUse, rTarget) then
			tSeen[sPath] = true;
			table.insert(tTargets, rTarget);
		end
	end
	return tTargets;
end

-- Nothing may reveal the score or the result against a combatant hidden in the meantime
local function hasHiddenRangeTarget(tUse)
	for _,t in ipairs((tUse.bRange or tUse.tPaths) and tUse.tRangeTargets or {}) do
		if CombatManager.isCTHidden(t.sPath) then
			return true;
		end
	end
	return false;
end

local function hasHiddenParticipant(rSource, tTargets)
	if CombatManager.isCTHidden(ActorManager.getCTNode(rSource)) then
		return true;
	end
	for _,rTarget in ipairs(tTargets or {}) do
		if CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
			return true;
		end
	end
	return false;
end

-- A resumed roll can be secret only because the GM's dice are hidden, which hides no other step
function updateStepSecrecy(rSource, rRoll, bResumed)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tSharedUse = tQueue.tSet[1].tSharedUse;
	if tQueue.bGurpsSecret or (not bResumed and ActionsManagerGURPS4e.isPrivateCombatRoll(rRoll)) or hasHiddenParticipant(rSource, tQueue.tTargets)
			or (tSharedUse and hasHiddenRangeTarget(tSharedUse)) then
		makeSecret(tQueue, rRoll);
	-- An effect has no dice of the GM's to hide
	elseif rRoll.sType ~= "effect" and (tQueue.tSet[1].tGurpsContext.bHiddenDice or ActionsManagerGURPS4e.isRollSecret(rRoll)) then
		hideRoll(rRoll);
	end
end

local function validateUse(tUse, msg)
	local rSource = ActorManager.resolveActor(msg.sSource);
	local node = DB.findNode(tUse.sAbility);
	if not rSource or not node or ActorManager.getCreatureNodeName(rSource) ~= msg.sSource
			or (tUse.sOwner and not RequestManager.matchesOwner(rSource, tUse.sOwner))
			or (tUse.sSourceCT ~= "" and (ActorManager.getCTNodeName(rSource) ~= tUse.sSourceCT or isRemoved(tUse, rSource)))
			or msg.sTargets ~= tUse.sTargets then
		warn("target");
		return;
	end
	local tAction = readAction(node);
	if not tUse.sSettings or tUse.sSettings ~= msg.sSettings or getSettings(tAction, rSource) ~= tUse.sSettings then
		warn("changed");
		return;
	end
	local tTargets = resolveTargets(tUse);
	if tUse.sTargets ~= "" and #tTargets == 0 and tUse.sTargetMode ~= "mixed" then
		warn("target");
		return;
	end
	return rSource, tAction, tTargets;
end

-- An entry without its own context or combatants uses those of the whole use
local function performEntries(tUse, tContext, rSource, tTargets, tEntries, bPrivate)
	local sCasterID = tUse.tGurpsCombatants[tUse.sSourceCT];
	for _,tEntry in ipairs(tEntries) do
		tEntry.tGurpsContext = tEntry.tGurpsContext or tContext;
		tEntry.sGurpsCaster = sCasterID;
		tEntry.tGurpsCombatants = tEntry.tGurpsCombatants or tUse.tGurpsCombatants;
		tEntry.tGurpsRangeTargets = tUse.tRangeTargets;
		tEntry.tSharedUse = tUse.tPaths and tUse or nil;
		if bPrivate then
			tEntry.rGurpsRoll.bSecret = true;
		elseif tUse.sOwner then
			tEntry.rGurpsRoll.bGurpsPlayerDice = true;
			tEntry.sGurpsOwner = tUse.sOwner;
		end
	end
	ActionsPerformManager.performActionQueue(rSource, tTargets, tEntries);
end

local function dispatchBranch(tUse, tContext, rSource, tAction, tTargets, bPrivate)
	local node = tAction.node;
	local tBranches, tRows = getBranches(tAction, rSource, tContext.sOutcome);
	if tUse.tBranches[tContext.sOutcome] ~= tBranches[tContext.sOutcome] then
		warn("changed");
		return;
	end
	if #tTargets == 0 and tUse.sTargetMode == "mixed" then
		local bHasSelf = false;
		for i = #tRows, 1, -1 do
			local nodeStep = tRows[i];
			if DB.getValue(nodeStep, "type", "") ~= "roll" then
				if AbilityActionManager.getStepTarget(nodeStep, node) == "self" then
					bHasSelf = true;
				else
					table.remove(tRows, i);
				end
			end
		end
		if not bHasSelf then
			warn("target");
			return;
		end
	end
	local tEntries = buildEntries(rSource, node, tRows);
	if tEntries then
		performEntries(tUse, tContext, rSource, tTargets, tEntries, bPrivate);
	end
end

-- Returns one ordered queue for all targets. tRuns holds the steps that run for each outcome, and tContexts the result
-- of each target. A step reaches only the combatants named in its entry.
local function buildSharedEntries(tUse, rSource, tAction, tTargets, tContexts, tRuns)
	local tBest = SharedRollManager.getBest(tContexts);
	local tEntries = {};
	for _,nodeStep in ipairs(tAction.tSteps) do
		local tMatching, tCombatants = {}, {};
		for i,rTarget in ipairs(tTargets) do
			if tRuns[tContexts[i].sOutcome][nodeStep] then
				local sPath = ActorManager.getCTNodeName(rTarget);
				tCombatants[sPath] = tUse.tGurpsCombatants[sPath];
				table.insert(tMatching, { sPath = sPath, tContext = tContexts[i] });
			end
		end
		local tStepEntries = #tMatching > 0 and buildEntries(rSource, tAction.node, { nodeStep }) or {};
		if #tMatching > 0 and #tStepEntries == 0 then
			return;
		end
		for _,tEntry in ipairs(tStepEntries) do
			if tEntry.sTargeting == "all" then
				-- An effect reads the margins of its target
				for _,t in ipairs(tMatching) do
					local tCopy = UtilityManager.copyDeep(tEntry);
					tCopy.sType = "gurpslinked" .. RequestManager.nextId();
					tCopy.rGurpsRoll.sGurpsStep = tCopy.sType;
					tCopy.tGurpsContext, tCopy.tGurpsCombatants = t.tContext, { [t.sPath] = tCombatants[t.sPath] };
					table.insert(tEntries, tCopy);
				end
			elseif tEntry.sTargeting == "each" or tRuns[tBest.sOutcome][nodeStep] then
				-- The targets share any other step, so that one who can't pay a Cost doesn't stop the rest
				tEntry.tGurpsContext = tBest;
				if tEntry.sTargeting == "each" or tEntry.sTargeting == "totargets" then
					tEntry.tGurpsCombatants = tCombatants;
				end
				tEntry.rGurpsRoll.bGurpsShared = RollRangeManager.hasRange(tEntry.rGurpsRoll) or nil;
				table.insert(tEntries, tEntry);
			end
		end
	end
	return tEntries;
end

-- Runs the steps of a shared use once. tResults holds the context of each target with a result, by path.
local function dispatchShared(tUse, msg, tResults, bPrivate)
	local rSource, tAction, tCurrentTargets = validateUse(tUse, msg);
	if not rSource or (tAction.nodeContest and not ActionContest.isEnabled(rSource)) then
		return;
	end
	local tTargets, tContexts, tRuns = {}, {}, {};
	for _,rTarget in ipairs(tCurrentTargets) do
		local tContext = tResults[ActorManager.getCTNodeName(rTarget)];
		if tContext then
			table.insert(tTargets, rTarget);
			table.insert(tContexts, tContext);
			tRuns[tContext.sOutcome] = {};
		end
	end
	if #tTargets == 0 then
		warn("target");
		return;
	end
	for sOutcome,tRun in pairs(tRuns) do
		local tBranches, tRows = getBranches(tAction, rSource, sOutcome);
		if tUse.tBranches[sOutcome] ~= tBranches[sOutcome] then
			warn("changed");
			return;
		end
		for _,nodeStep in ipairs(tRows) do
			tRun[nodeStep] = true;
		end
	end
	local tEntries = buildSharedEntries(tUse, rSource, tAction, tTargets, tContexts, tRuns);
	if tEntries then
		performEntries(tUse, nil, rSource, tTargets, tEntries, bPrivate or hasHiddenRangeTarget(tUse));
	end
end

-- Finds the use a result belongs to, unless the sender may not report it
local function findReportedUse(msg, bLocal)
	if (msg.sUse or "") == "" or (msg.sOutcome ~= "success" and msg.sOutcome ~= "failure" and msg.sOutcome ~= "cancel") then
		return;
	end
	local sSource = getCustomSource(msg.sAbility or "");
	if not sSource or sSource ~= msg.sSource then
		return;
	end
	local sKey = sSource .. "|" .. msg.sUse;
	local tUse = _tUses[sKey];
	if type(tUse) ~= "table" or tUse.sAbility ~= msg.sAbility or (not bLocal and tUse.sOwner ~= msg.sUser) then
		return;
	end
	local rSource = ActorManager.resolveActor(sSource);
	local node = DB.findNode(msg.sAbility);
	if not rSource or not node or ActorManager.getCreatureNodeName(rSource) ~= sSource then
		return;
	end
	if not bLocal and (not ActorManager.isPC(rSource) or not RequestManager.matchesOwner(rSource, msg.sUser)) then
		return;
	end
	return tUse, sKey;
end

-- With fnEnd, the contest only reports whether it has a result, and whether that result is private
local function startContest(tUse, msg, tContext, rSource, tAction, tTargets, bPrivate, fnEnd)
	local sOpponent = ActorManager.getCreatureNodeName(tTargets[1]);
	local function validateContest(sAbility, bPrivateRoll)
		local rActor, tCurrent, tCurrentTargets = validateUse(tUse, msg);
		if not rActor or not ActionContest.isEnabled(rActor) then
			return;
		end
		if ActorManager.getCreatureNodeName(tCurrentTargets[1]) ~= sOpponent then
			warn("changed");
			return;
		end
		if sAbility then
			local rCheck = AbilityActionManager.getOpposingCheck(tCurrentTargets[1], tCurrent.nodeContest);
			if not rCheck or rCheck.sAbilityNode ~= sAbility then
				warn("changed");
				return;
			end
		end
		bPrivate = bPrivate or bPrivateRoll or hasHiddenParticipant(rActor, tCurrentTargets) or hasHiddenRangeTarget(tUse);
		return rActor, tCurrent, tCurrentTargets, bPrivate;
	end
	local function endContest(rActor, tCurrent, tCurrentTargets)
		if fnEnd then
			fnEnd(rActor ~= nil, bPrivate);
		elseif rActor then
			dispatchBranch(tUse, tContext, rActor, tCurrent, tCurrentTargets, bPrivate);
		end
	end
	local rOpeningRoll = getOpeningRoll(tAction, rSource);
	local sAction = rOpeningRoll and rOpeningRoll.sTargetDesc or AbilityActionManager.getActionName(tAction.node);
	ActionContest.start(rSource, tTargets[1], tAction.nodeContest, tContext, bPrivate, validateContest, endContest, sAction);
end

-- Starts a contest for each target. The steps wait until each of them has ended once, with or without a result.
local function startSharedContests(tUse, msg, tContexts, rSource, tAction, tTargets, bPrivate)
	local tWaiting, tResults, vError = {}, {}, nil;
	for _,rTarget in ipairs(tTargets) do
		tWaiting[ActorManager.getCTNodeName(rTarget)] = true;
	end
	for _,rTarget in ipairs(tTargets) do
		local sPath = ActorManager.getCTNodeName(rTarget);
		local function endTarget(bResult, bPrivateResult)
			tWaiting[sPath] = nil;
			tResults[sPath] = bResult and tContexts[sPath] or nil;
			bPrivate = bPrivate or bPrivateResult;
			local bCaster = _tCombatants[tUse.sSourceCT] == tUse.tGurpsCombatants[tUse.sSourceCT];
			if bCaster and not next(tWaiting) and next(tResults) then
				dispatchShared(tUse, msg, tResults, bPrivate);
			end
		end
		local tTargetUse = UtilityManager.copyDeep(tUse);
		tTargetUse.sTargets = sPath;
		local tTargetMsg = { sSource = msg.sSource, sSettings = msg.sSettings, sTargets = sPath };
		-- An error must not keep the other opponents from their contests
		local bOK, vResult = pcall(startContest, tTargetUse, tTargetMsg, tContexts[sPath], rSource, tAction, { rTarget }, bPrivate, endTarget);
		vError = vError or (not bOK and vResult) or nil;
	end
	if vError then
		error(vError, 0);
	end
end

-- Works out the result for each target from one roll
local function resolveShared(tUse, msg, tContext, rSource, tAction, tTargets, bPrivate, bLocal)
	local nRollCap = AbilityActionManager.getRollCap(tAction.nodeFirst);
	local tContexts, tMods = {}, tContext.tRangeMods;
	tContext.tRangeMods = nil;
	for i,sPath in ipairs(tUse.tPaths) do
		local nCap = tUse.tCaps[i];
		local tTargetContext = SharedRollManager.getTargetContext(tContext, tMods[i] or 0, nCap);
		tTargetContext.nRollCap = nRollCap;
		tTargetContext.bReportCap = not bLocal and tTargetContext.nUncapped ~= nil and nCap ~= nRollCap;
		tContexts[sPath] = tTargetContext;
	end
	if tUse.sTargetMode ~= "contest" then
		dispatchShared(tUse, msg, tContexts, bPrivate);
	elseif ActionContest.isEnabled(rSource) then
		startSharedContests(tUse, msg, tContexts, rSource, tAction, tTargets, bPrivate);
	end
end

function handleResult(msg, bLocal, rOpening)
	if not Session.IsHost then
		return;
	end
	local tUse, sKey = findReportedUse(msg, bLocal);
	if not tUse then
		return;
	end
	if msg.sOutcome == "cancel" then
		if tUse.bHasCheck and tUse.sTargets == msg.sTargets and tUse.sSettings == msg.sSettings then
			_tUses[sKey] = true;
		end
		return;
	end
	local tContext = getResultContext(tUse, msg);
	if not tContext then
		-- After a change of Range, the range modifiers no longer fit the use
		if tUse.tPaths and msg.sSettings ~= tUse.sSettings then
			_tUses[sKey] = true;
			warn("changed");
		end
		return;
	end
	_tUses[sKey] = true;
	local rSource, tAction, tTargets = validateUse(tUse, msg);
	if not rSource then
		return;
	end
	ActionsManagerGURPS4e.applyOpeningCap(tContext, tUse.nCap);
	tContext.bHiddenDice = msg.sSecret == "1";
	local bPrivate = tContext.bHiddenDice;
	if rOpening then
		bPrivate = ActionsManagerGURPS4e.isPrivateCombatRoll(rOpening);
	end
	bPrivate = bPrivate or hasHiddenParticipant(rSource, tTargets) or hasHiddenRangeTarget(tUse);
	if tUse.tPaths then
		resolveShared(tUse, msg, tContext, rSource, tAction, tTargets, bPrivate, bLocal);
	elseif tUse.sTargetMode ~= "contest" then
		dispatchBranch(tUse, tContext, rSource, tAction, tTargets, bPrivate);
	elseif ActionContest.isEnabled(rSource) then
		tContext.nRollCap = AbilityActionManager.getRollCap(tAction.nodeFirst);
		tContext.bReportCap = not bLocal and tContext.nUncapped ~= nil and tUse.nCap ~= tContext.nRollCap;
		startContest(tUse, msg, tContext, rSource, tAction, tTargets, bPrivate);
	end
end

-- A follow-up roll measures to the targets of the opening roll, not to the GM's selection
local function getRangeTargets(tEntry)
	local tPaths = {};
	for _,t in ipairs(tEntry.tGurpsRangeTargets) do
		if _tCombatants[t.sPath] == t.sID then
			table.insert(tPaths, t.sPath);
		end
	end
	return table.concat(tPaths, "|");
end

function getQueuedRoll(rSource, tTargets, tEntry)
	local rRoll, sTargeting = tEntry.rGurpsRoll, tEntry.sTargeting;
	local sSource = ActorManager.getCreatureNodeName(rSource);
	if isDeletedCaster(tEntry, rSource, sSource) then
		return;
	end
	local bSelf = sTargeting == "totargets" or sTargeting == "self";
	if bSelf and not tEntry.sGurpsCaster then
		return;
	end
	if (bSelf or sTargeting == "none") and not AbilitySequenceManager.matchesRecipient(rSource, tEntry.sGurpsCaster) then
		return;
	end
	AbilitySequenceManager.updateStepSecrecy(rSource, rRoll);
	if sTargeting == "none" then
		rRoll.sGurpsRangeTargets = getRangeTargets(tEntry);
		ActionsManagerGURPS4e.prepareRollTarget(rRoll);
		if DisabledRollManager.isRollDisabled(rSource, rRoll) then
			DisabledRollManager.outputNotice(rSource, nil, rRoll, ActionsManagerGURPS4e.isRollSecret(rRoll));
			return;
		end
		_tActiveSources[sSource] = rSource;
		return rRoll;
	end
	for i = #tTargets, 1, -1 do
		local rTarget = tTargets[i];
		if isRemoved(tEntry, rTarget) then
			table.remove(tTargets, i);
		elseif DisabledRollManager.isRollDisabled(rSource, rRoll, rTarget) then
			DisabledRollManager.outputNotice(rSource, rTarget, rRoll, ActionsManagerGURPS4e.isRollSecret(rRoll));
			table.remove(tTargets, i);
		end
	end
	if #tTargets == 0 then
		return;
	end
	if rRoll.sType == "effect" then
		local tContext = tEntry.tGurpsContext;
		local tMargins = tContext and (tContext.tMargins or tContext.tOpening);
		if tEntry.sGurpsDuration then
			local nDuration = EffectDurationManager.resolveActionDuration(tEntry.sGurpsDuration, tMargins);
			if not nDuration then
				return;
			end
			rRoll.nMod = nDuration;
		end
		local sResolved = EffectManagerGURPS4e.resolveRollMargins(rRoll.sDesc, tMargins);
		if not sResolved then
			return;
		end
		rRoll.sDesc = sResolved;
	end
	_tActiveSources[sSource] = rSource;
	if sTargeting == "totargets" then
		rRoll.sTargets = table.concat(getTargetPaths(tTargets), "|");
	end
	return rRoll;
end
