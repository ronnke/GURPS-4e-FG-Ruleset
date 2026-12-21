--
-- Please see the license.html file included with this distribution for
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

	for _,sType in ipairs({ "ability", "heal", "damage", "effect" }) do
		ActionsManagerGURPS4e.addPostResolveHandler(sType, AbilitySequenceManager.onStepResolved);
	end

	local fnGetRoll = GameManager.getFunction("onActionGetRoll");
	GameManager.setFunction("onActionGetRoll", function(rSource, tTargets, tEntry)
		if tEntry and tEntry.rGurpsRoll then
			return AbilitySequenceManager.getQueuedRoll(rSource, tTargets, tEntry.rGurpsRoll, tEntry.sTargeting);
		end
		if fnGetRoll then
			return fnGetRoll(rSource, tTargets, tEntry);
		end
	end);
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

-- A linked step may finish before its host-directed apply message arrives.
-- Keep only outstanding deliveries, keyed by combatant and unique step.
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
	-- Claim this recipient before delivery. CoreRPG still completes the step
	-- in onActionPostResolve, including for multi-target actions.
	tEntry.tRecipients[sActor] = nil;
	rRoll.sGurpsRecipient = sRecipient;
	return true;
end

local function getEffectRoll(rRoll)
	-- Core prefixes tower chat with a localized tag. Its effect decoder expects
	-- the effect tag at the start of the description, even for secret rolls.
	if rRoll.bTower and rRoll.bGurpsTowerSelf then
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

local function advanceQueue(rSource, bCancel)
	local sSource = ActorManager.getCreatureNodeName(rSource);
	_tActiveSources[sSource] = nil;
	local rCurrent = ActorManager.resolveActor(sSource) or rSource;
	if bCancel then
		ActionsPerformManager.dequeueActorActionQueueData(rCurrent);
		ActionsPerformManager.performNextQueueAction(rCurrent);
	else
		ActionsPerformManager.finalizeQueueAction(rCurrent);
	end
end

local function cancelUse(rSource, sStep)
	if not Session.IsHost or not AbilitySequenceManager.getCurrentStep(rSource, sStep) then
		return;
	end
	_tWaitingForEffects[sStep] = nil;
	advanceQueue(rSource, true);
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
			fnResume();
		else
			cancel();
		end
	end, cancel);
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
				tQueue.bGurpsSecret = true;
				rRoll.bSecret = true;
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
	ActionContest.onCombatantDeleted(sPath);
	local sRecipient = _tCombatants[sPath];
	if sRecipient then
		_tPendingApplies[sRecipient] = nil;
	end
	_tCombatants[sPath] = nil;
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

local function isCustom(node)
	return getCustomSource(DB.getPath(node)) ~= nil;
end

local function getRollSettings(step, rSource)
	-- Include the matched row so a pending roll cannot switch to a namesake.
	local sList, sRef, nFixed, sLookup = AbilityActionManager.getRollSelection(step, rSource);
	local sSettings = string.format("%q %q %s %s", sList, sRef, DB.getValue(step, "rollmod", 0), nFixed or 0);
	local nCap = AbilityActionManager.getRollCap(step);
	if nCap then
		sSettings = sSettings .. " cap " .. nCap;
	end
	return sLookup and (sSettings .. " " .. sLookup) or sSettings, nCap;
end

-- Share the order only within one operation. Host requests and dice results
-- each read the current sheet again so edits still invalidate pending uses.
local function readAction(node)
	local tSteps = AbilityActionManager.getOrderedSteps(node);
	return {
		node = node, steps = tSteps, ability = AbilityActionManager.getOpeningAbility(node),
		first = AbilityActionManager.getOpeningStep(node, tSteps),
		contest = ContestManager.getStep(node, tSteps),
	};
end

local function getSettings(action, rSource)
	local tSettings = { "action" };
	local first = action.first;
	local nCap;
	if first then
		table.insert(tSettings, DB.getName(first));
		table.insert(tSettings, DB.getValue(first, "expression", ""));
		local sSettings;
		sSettings, nCap = getRollSettings(first, rSource);
		table.insert(tSettings, sSettings);
	end
	local contest = action.contest;
	if contest then
		local sSettings, nContestCap = ContestManager.getSettings(contest);
		table.insert(tSettings, sSettings);
		if nContestCap and (not nCap or nContestCap < nCap) then
			nCap = nContestCap;
		end
	elseif contest == false then
		return nil;
	end
	return table.concat(tSettings, "|"), nCap;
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

local function matchesOutcome(sWhen, sOutcome)
	return sWhen == "" or sWhen == sOutcome;
end

function hasSequence(node)
	local nSteps = AbilityActionManager.getOpeningAbility(node) and 1 or 0;
	for _,step in ipairs(DB.getChildList(node, "gurpsactions")) do
		local sWhen = DB.getValue(step, "condition", "");
		-- A Contest already counts as the second step. A Tie alone cannot run.
		if (matchesOutcome(sWhen, "success") or sWhen == "failure") and AbilityActionManager.isConfigured(step) then
			nSteps = nSteps + 1;
			if nSteps == 2 then
				return true;
			end
		end
	end
	return false;
end

local function getStepSettings(step, node, rSource, sType, sWhen)
	local sRoll = sType == "roll" and getRollSettings(step, rSource) or "";
	return string.format("%q %q %q %s %q %q %s %q %q %q %q %q", DB.getName(step), sWhen,
		DB.getValue(step, "name", ""), sRoll, sType, DB.getValue(step, "expression", ""),
		DB.getValue(step, "duration", 0), DB.getValue(step, "durationexpr", ""),
		DB.getValue(step, "unit", ""), DB.getValue(step, "expiration", ""), DB.getValue(step, "initsource", ""),
		AbilityActionManager.getStepTarget(step, node));
end

-- Capture all possible branches at the start, then only the selected branch
-- on completion. An Always step has the same settings in every branch.
local function getBranches(action, rSource, sOutcome)
	local sName = string.format("%q", AbilityActionManager.getActionName(action.node));
	local tBranches, tRows;
	if sOutcome then
		tBranches, tRows = { [sOutcome] = { sName } }, {};
	else
		tBranches = { success = { sName }, failure = { sName }, tie = action.contest and { sName } or nil };
	end
	for i,v in ipairs(action.steps) do
		local sWhen = DB.getValue(v, "condition", "");
		local sType = DB.getValue(v, "type", "");
		local bOpening = not action.ability and i == 1 and sType == "roll";
		if not bOpening and sType ~= "contest" and (sWhen == "" or tBranches[sWhen]) and AbilityActionManager.isConfigured(v) then
			local sStep = getStepSettings(v, action.node, rSource, sType, sWhen);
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

local function getTargetMode(action)
	local contest = action.contest;
	if contest == false then
		return "invalid";
	elseif contest then
		return "contest", true;
	end
	local first = action.ability or action.first;
	local mode;
	for _,step in ipairs(action.steps) do
		local sWhen = DB.getValue(step, "condition", "");
		if DB.getValue(step, "type", "") ~= "roll"
				and AbilityActionManager.isConfigured(step) and
				(matchesOutcome(sWhen, "success") or (first and sWhen == "failure")) then
			local recipient = AbilityActionManager.getStepTarget(step, action.node);
			if mode and mode ~= recipient then
				return "mixed", first ~= nil;
			end
			mode = recipient;
		end
	end
	return mode or "none", first ~= nil;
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
	local action = readAction(node);
	local mode, bHasCheck = getTargetMode(action);
	if mode == "invalid" or mode ~= msg.sTargetMode
			or (mode == "contest" and (#tPaths ~= 1 or tPaths[1] == sSourceCT))
			or (#tPaths == 0 and mode ~= "none" and mode ~= "mixed")
			or (mode == "self" and (#tPaths ~= 1 or tPaths[1] ~= sSourceCT))
			or (mode == "mixed" and sSourceCT == "") then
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
	local sSettings, nCap = getSettings(action, rSource);
	_tUses[sKey] = { tGurpsCombatants = tCombatants, sTargets = msg.sTargets, sAbility = msg.sAbility, bHasCheck = bHasCheck,
		sSettings = sSettings, nCap = nCap,
		sSourceCT = sSourceCT, sTargetMode = mode, sOwner = not bLocal and msg.sUser or nil,
		tBranches = getBranches(action, rSource),
	};
end

local function getTargetPaths(tTargets)
	local tPaths = {};
	for i,rTarget in ipairs(tTargets) do
		tPaths[i] = ActorManager.getCTNodeName(rTarget);
	end
	return tPaths;
end

local function sendBegin(node, rSource, rRoll, mode, tPaths)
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
		sSourceID = sSourceID, sTargetMode = mode, sTargetIDs = table.concat(tTargetIDs, "|"),
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sGurpsAction, sTargets = rRoll.sGurpsTargets };
	if Session.IsHost then
		AbilitySequenceManager.handleBegin(msg, true);
	else
		Comm.deliverOOBMessage(msg, "");
	end
	return rRoll;
end

local function beginUse(action, rSource, rRoll, bSkipCheck, rTarget)
	if not bSkipCheck and ActionsManagerGURPS4e.getRollTargetNumber(rRoll) <= 0 then
		warn("invalid");
		return;
	end

	local mode = getTargetMode(action);
	if mode == "invalid" then
		warn("contest_invalid");
		return;
	end
	local tPaths = {};
	if mode ~= "none" then
		if mode == "self" or rTarget then
			tPaths = getTargetPaths({ mode == "self" and rSource or rTarget });
		elseif ModifierStack.getTargeting() then
			tPaths = getTargetPaths(TargetingManager.getFullTargets(rSource));
		end
	end
	if mode == "contest" then
		if #tPaths ~= 1 or tPaths[1] == "" or tPaths[1] == ActorManager.getCTNodeName(rSource) then
			warn("contest_target");
			return;
		end
		rRoll.bGurpsContestOpening = true;
		if rTarget and CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
			rRoll.bSecret = true;
		end
	end
	if (mode == "mixed" and ActorManager.getCTNodeName(rSource) == "")
			or ((mode == "self" or mode == "targets") and (tPaths[1] or "") == "") then
		warn("target");
		return;
	end
	rRoll = rRoll or { bSecret = Input.isControlPressed() };
	rRoll.sGurpsSettings, rRoll.nGurpsRollCap = getSettings(action, rSource);
	return sendBegin(action.node, rSource, rRoll, mode, tPaths);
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

function prepareSheetRoll(rSource, rTarget, rRoll)
	local node = getSheetSequence(rSource, rRoll);
	if node then
		beginUse(readAction(node), rSource, rRoll, false, rTarget);
	end
end

-- A contest use always has one opponent. Split the selection before modifiers
-- and dice so every pair has its own opening check, CT guards and continuation.
local function contestOpeners(action, rSource, rRoll, tTargets)
	local tRolls, tSeen = {}, {};
	local sSourceCT = ActorManager.getCTNodeName(rSource);
	for _,rTarget in ipairs(tTargets) do
		local sPath = ActorManager.getCTNodeName(rTarget);
		if sPath ~= "" and sPath ~= sSourceCT and not tSeen[sPath] then
			tSeen[sPath] = true;
			local opening = UtilityManager.copyDeep(rRoll);
			opening.bGurpsSheetRoll = nil;
			if beginUse(action, rSource, opening, false, rTarget) then
				if #tTargets > 1 and not CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
					opening.sGurpsOpponent = ActorManager.resolveDisplayName(rTarget);
				end
				table.insert(tRolls, opening);
			end
		end
	end
	if not next(tSeen) then
		warn("contest_target");
	end
	return tRolls;
end

-- Original sheet buttons can also be dragged, put on hotkeys or sent through
-- the dice tower. Bind only at dispatch, respecting explicit drops first.
function expandSheetContest(rSource, tRolls, tGroups)
	local rRoll = tRolls[1];
	if #tRolls ~= 1 or not rRoll.bGurpsSheetRoll or rRoll.bPreview then
		return;
	end
	local node = getSheetSequence(rSource, rRoll);
	if not node then
		return;
	end
	local tTargets = {};
	for _,group in ipairs(tGroups) do
		for _,rTarget in ipairs(group) do
			table.insert(tTargets, rTarget);
		end
	end
	if #tTargets == 0 and ModifierStack.getTargeting() then
		tTargets = TargetingManager.getFullTargets(rSource);
	end
	if #tTargets < 2 then
		return;
	end
	local action = readAction(node);
	if not action.contest then
		return;
	end
	local tOpeners = contestOpeners(action, rSource, rRoll, tTargets);
	tRolls[1] = nil;
	for i,opening in ipairs(tOpeners) do
		tRolls[i] = opening;
	end
	return true;
end

local function getOpeningRoll(action, rSource)
	if action.ability then
		return AbilityActionManager.getCheck(action.ability);
	end
	if action.first then
		return AbilityActionManager.getLinkedRolls(action.first, rSource, AbilityActionManager.getActionName(action.node))[1];
	end
	return nil, true;
end

function start(node)
	if not node or not isCustom(node) then
		return;
	end
	local rSource = ActorManagerGURPS4e.resolveActor(node);
	if not RequestManager.ownsPC(rSource) and not (Session.IsHost and rSource) then
		return;
	end
	local action = readAction(node);
	local rRoll, bSkipCheck = getOpeningRoll(action, rSource);
	if bSkipCheck then
		local _, tRows = getBranches(action, rSource, "success");
		if #tRows == 0 then
			warn("empty");
			return;
		end
	end
	if rRoll and not bSkipCheck and action.contest then
		local tTargets = ModifierStack.getTargeting() and TargetingManager.getFullTargets(rSource) or {};
		local tRolls = contestOpeners(action, rSource, rRoll, tTargets);
		ActionsManagerGURPS4e.performMultiAction(nil, rSource, "ability", tRolls);
		return;
	end
	rRoll = beginUse(action, rSource, rRoll, bSkipCheck);
	if not rRoll then
		return;
	end
	if bSkipCheck then
		AbilitySequenceManager.onCheck(rSource, rRoll, "success");
	else
		ActionsManagerGURPS4e.performAction(nil, rSource, rRoll);
	end
end

function succeeded(rRoll)
	local nTotal, nTarget = ActionsManagerGURPS4e.getCheckValues(rRoll);
	return ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget);
end

function cancelOpening(rSource, rRoll)
	if rSource and rRoll.sType == "ability" and rRoll.sGurpsUse and not rRoll.bPreview then
		AbilitySequenceManager.onCheck(rSource, rRoll, "cancel");
	end
end

function onCheck(rSource, rRoll, sOutcome)
	local msg = {
		type = RESULT, sSource = ActorManager.getCreatureNodeName(rSource), sUser = Session.UserName,
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sGurpsAction or rRoll.sAbilityNode, sTargets = rRoll.sGurpsTargets,
		sSettings = rRoll.sGurpsSettings, sOutcome = sOutcome,
		sSecret = ActionsManagerGURPS4e.isRollSecret(rRoll) and "1" or "0",
	};
	if not sOutcome then
		-- The host independently applies the saved limits after checking the original result.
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
	return {
		sUse = msg.sUse, sSource = msg.sSource, sAbility = tUse.sAbility, sTargets = tUse.sTargets,
		sOutcome = msg.sOutcome, tOpening = tOpening,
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

local function isPrivate(rSource, bSecret, tTargets)
	return ActionsManagerGURPS4e.isRollSecret({ bSecret = bSecret }) or hasHiddenParticipant(rSource, tTargets);
end

local function validateUse(tUse, msg, rSource, node)
	-- A later contest reply must resolve both records again.
	rSource = rSource or ActorManager.resolveActor(msg.sSource);
	node = node or DB.findNode(tUse.sAbility);
	if not rSource or not node or ActorManager.getCreatureNodeName(rSource) ~= msg.sSource
			or (tUse.sOwner and not RequestManager.matchesOwner(rSource, tUse.sOwner))
			or (tUse.sSourceCT ~= "" and (ActorManager.getCTNodeName(rSource) ~= tUse.sSourceCT or isRemoved(tUse, rSource)))
			or msg.sTargets ~= tUse.sTargets then
		warn("target");
		return;
	end
	local action = readAction(node);
	if not tUse.sSettings or tUse.sSettings ~= msg.sSettings or getSettings(action, rSource) ~= tUse.sSettings then
		warn("changed");
		return;
	end
	local tTargets = resolveTargets(tUse);
	if tUse.sTargets ~= "" and #tTargets == 0 then
		warn("target");
		return;
	end
	return rSource, action, tTargets;
end

local function dispatchBranch(tUse, tContext, rSource, action, tTargets, bSecret)
	local node = action.node;
	local tBranches, tRows = getBranches(action, rSource, tContext.sOutcome);
	if tUse.tBranches[tContext.sOutcome] ~= tBranches[tContext.sOutcome] then
		warn("changed");
		return;
	end
	if tUse.sTargets == "" and tUse.sTargetMode == "mixed" then
		local bHasSelf = false;
		for i = #tRows, 1, -1 do
			local step = tRows[i];
			if DB.getValue(step, "type", "") ~= "roll" then
				if AbilityActionManager.getStepTarget(step, node) == "self" then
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
	if not tEntries then
		return;
	end
	local sCasterID = tUse.tGurpsCombatants[tUse.sSourceCT];
	for _,entry in ipairs(tEntries) do
		-- Shared by this use only. Keep private results off serialized rolls.
		entry.tGurpsContext = tContext;
		entry.sGurpsCaster = sCasterID;
		entry.tGurpsCombatants = tUse.tGurpsCombatants;
		if bSecret then
			entry.rGurpsRoll.bSecret = true;
		end
	end
	ActionsPerformManager.performActionQueue(rSource, tTargets, tEntries);
end

function handleResult(msg, bLocal, rOpening)
	if not Session.IsHost or (msg.sUse or "") == ""
			or (msg.sOutcome ~= "success" and msg.sOutcome ~= "failure" and msg.sOutcome ~= "cancel") then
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
	if msg.sOutcome == "cancel" then
		-- Release the branch snapshots, but keep the ID retired against late dice.
		if tUse.bHasCheck and tUse.sTargets == msg.sTargets and tUse.sSettings == msg.sSettings then
			_tUses[sKey] = true;
		end
		return;
	end
	local tContext = getResultContext(tUse, msg);
	if not tContext then
		return;
	end
	_tUses[sKey] = true;
	local action, tTargets;
	rSource, action, tTargets = validateUse(tUse, msg, rSource, node);
	if not rSource then
		return;
	end
	ActionsManagerGURPS4e.applyOpeningCap(tContext, tUse.nCap);
	if tUse.sTargetMode ~= "contest" then
		dispatchBranch(tUse, tContext, rSource, action, tTargets, isPrivate(rSource, msg.sSecret == "1", tTargets));
		return;
	end
	-- An excluded contest is still opposed. Never run the opener's branch alone.
	if not ActionContest.isEnabled(rSource) then
		return;
	end
	-- Hidden GM dice protect the opener, margin and follow-ups. Only an
	-- explicitly private roll or hidden participant prevents an owner prompt.
	-- Use the pre-launch marker only on the host's own roll.
	local bPrivateRoll = msg.sSecret == "1";
	if bLocal and rOpening then
		bPrivateRoll = ActionsManagerGURPS4e.isPrivateCombatRoll(rOpening);
	end
	tContext.bHostOnly = bPrivateRoll or hasHiddenParticipant(rSource, tTargets);
	local bSecret = tContext.bHostOnly or ActionsManagerGURPS4e.isRollSecret({ bSecret = msg.sSecret == "1" });
	local sOpponent = ActorManager.getCreatureNodeName(tTargets[1]);
	local function validateContest(sAbility, bRollSecret)
		local actor, current, targets = validateUse(tUse, msg);
		if not actor or not ActionContest.isEnabled(actor) then
			return;
		end
		if ActorManager.getCreatureNodeName(targets[1]) ~= sOpponent then
			warn("changed");
			return;
		end
		local step = current.contest;
		if sAbility then
			local check = AbilityActionManager.getOpposingCheck(targets[1], step);
			if not check or check.sAbilityNode ~= sAbility then
				warn("changed");
				return;
			end
		end
		-- Once hidden, the response and follow-ups stay private.
		bSecret = isPrivate(actor, bSecret or bRollSecret, targets);
		return actor, current.node, targets, step, bSecret;
	end
	local function finishContest(actor, nodeAction, targets)
		dispatchBranch(tUse, tContext, actor, readAction(nodeAction), targets, bSecret);
	end
	-- Resolve the label from the sheet, retaining the actual rolled score in tContext.
	local opening = getOpeningRoll(action, rSource);
	ActionContest.start(rSource, tTargets[1], action.contest, tContext, bSecret, validateContest, finishContest, opening);
end

function getQueuedRoll(rSource, tTargets, rRoll, sTargeting)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue.tSet[1];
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
	tQueue.bGurpsSecret = isPrivate(rSource, tQueue.bGurpsSecret or rRoll.bSecret, tQueue.tTargets);
	if tQueue.bGurpsSecret then
		rRoll.bSecret = true;
	end
	if sTargeting == "none" then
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
			-- CoreRPG transports effect duration in the roll modifier, in the selected unit.
			rRoll.nMod = nDuration;
		end
		local sResolved = EffectManagerGURPS4e.resolveRollMargins(rRoll.sDesc, tMargins);
		if not sResolved then
			return; -- Core skips just this step and continues the queue.
		end
		rRoll.sDesc = sResolved;
	end
	_tActiveSources[sSource] = rSource;
	if sTargeting == "totargets" then
		rRoll.sTargets = table.concat(getTargetPaths(tTargets), "|");
	end
	return rRoll;
end
