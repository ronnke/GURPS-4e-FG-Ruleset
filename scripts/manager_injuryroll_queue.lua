--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_THROW = "injuryrollthrow";

local QUEUE_TIMEOUT = 30;

local _tQueues = {};
local _tThrown = {};

function onInit()
	if Session.IsHost then
		CombatManager.setCustomDeleteCombatantHandler(InjuryRollQueueManager.onCombatantDeleted);
	end
	OOBManager.registerOOBMsgHandler(InjuryRollQueueManager.OOB_MSGTYPE_THROW, InjuryRollQueueManager.handleThrow);
end

function onTabletopInit()
	if Session.IsHost then
		RequestManager.onPlayerLeft(InjuryRollQueueManager.onPlayerLeft);
	end
end

function hasTimedOut(nSince)
	return (os.time() - nSince) > QUEUE_TIMEOUT;
end

local function isStillDue(rActor, sKind, sRecovery)
	if not ActionInjury.isRollNeeded(rActor, sKind) then
		return false;
	elseif sKind == ActionInjury.KIND_CONSCIOUSNESS then
		return ConsciousnessManager.isAtZeroOrBelow(rActor) and (ConsciousnessManager.getActiveEffect(rActor) ~= nil);
	end
	return not sRecovery or EffectRecoveryManager.hasEffect(rActor, sRecovery);
end

--
-- Automatic rolls in order
--

function enqueue(rActor, rRoll)
	local sCT = ActorManager.getCTNodeName(rActor);
	local tQueue = _tQueues[sCT];
	if not tQueue then
		tQueue = { tRolls = {} };
		_tQueues[sCT] = tQueue;
	end
	local nPriority = ActionInjury.getKindPriority(rRoll.sKind);
	local nPos = 1;
	while tQueue.tRolls[nPos] and (ActionInjury.getKindPriority(tQueue.tRolls[nPos].sKind) <= nPriority) do
		nPos = nPos + 1;
	end
	rRoll.sQueued = "1";
	table.insert(tQueue.tRolls, nPos, rRoll);
end

function startQueue(rActor)
	local tQueue = _tQueues[ActorManager.getCTNodeName(rActor)];
	if tQueue and (not tQueue.nRolledAt or InjuryRollQueueManager.hasTimedOut(tQueue.nRolledAt)) then
		InjuryRollQueueManager.rollNextQueued(rActor);
	end
end

function rollNextQueued(rActor)
	local sCT = ActorManager.getCTNodeName(rActor);
	local tQueue = _tQueues[sCT];
	if not tQueue then
		return;
	end
	while tQueue.tRolls[1] do
		local rRoll = table.remove(tQueue.tRolls, 1);
		if isStillDue(rActor, rRoll.sKind, rRoll.sRecovery) then
			tQueue.nRolledAt = os.time();
			if rRoll.sRecovery then
				InjuryRollPendingManager.lapseRecovery(rActor, rRoll.sRecovery);
			end
			InjuryRollQueueManager.throw(rActor, rRoll);
			return;
		end
	end
	_tQueues[sCT] = nil;
end

--
-- Who throws an automatic roll
--

local function track(rActor, rRoll, sUser)
	local sId = RequestManager.nextId();
	_tThrown[sId] = {
		sActor = ActorManager.getCTNodeName(rActor), sKind = rRoll.sKind, bQueued = (rRoll.sQueued == "1"),
		sUser = sUser, nAt = os.time(), nMod = rRoll.nMod, sLocation = rRoll.sLocation, sRecovery = rRoll.sRecovery, bPrivateResult = (rRoll.sHidden == "1"),
	};
	return sId;
end

local function throwAsGM(rActor, rRoll)
	rRoll.sThrownId = track(rActor, rRoll, "");
	ActionsManager.performAction(nil, rActor, rRoll);
end

function throw(rActor, rRoll)
	if EffectRecoveryManager.isPrivate(rActor, rRoll.sRecovery) then
		rRoll.sHidden, rRoll.bSecret = "1", true;
	end
	rRoll.bSecret = rRoll.bSecret or ActionInjury.isSecret(rActor);
	local sOwner = (not rRoll.bSecret) and RequestManager.getActiveOwner(rActor) or nil;
	if not sOwner then
		throwAsGM(rActor, rRoll);
		return;
	end

	local sId = track(rActor, rRoll, sOwner);
	Comm.deliverOOBMessage({
		type = InjuryRollQueueManager.OOB_MSGTYPE_THROW,
		sId = sId,
		sActor = ActorManager.getCTNodeName(rActor),
		sKind = rRoll.sKind,
		nMod = rRoll.nMod,
		sLocation = rRoll.sLocation,
		sRecovery = rRoll.sRecovery,
	}, sOwner);
end

function handleThrow(msgOOB)
	if Session.IsHost then
		return;
	end
	local rActor = ActionInjury.isKind(msgOOB.sKind) and ActorManager.resolveActor(msgOOB.sActor);
	if not RequestManager.ownsPC(rActor) or ActorManager.getCTNodeName(rActor) ~= msgOOB.sActor then
		Comm.deliverOOBMessage({ type = ActionInjury.OOB_MSGTYPE_RESULT, sThrownId = msgOOB.sId,
			sActor = msgOOB.sActor, sKind = msgOOB.sKind, sUser = Session.UserName, sDeclined = "1" }, "");
		return;
	end
	local rRoll = ActionInjury.getRoll(rActor, msgOOB.sKind, tonumber(msgOOB.nMod) or 0, msgOOB.sLocation, nil, nil, msgOOB.sRecovery);
	rRoll.sThrownId = msgOOB.sId;
	ActionsManager.performAction(nil, rActor, rRoll);
end

function isThrown(sId)
	return _tThrown[sId or ""] ~= nil;
end

-- Whether a recovery roll is still queued or in the air
function isRolling(rActor, sRecovery)
	local sCT = ActorManager.getCTNodeName(rActor);
	local function isMatch(tRoll)
		return (tRoll.sRecovery or ""):lower() == sRecovery:lower();
	end
	return (#RequestManager.matchingKeys(_tQueues[sCT] and _tQueues[sCT].tRolls or {}, isMatch) > 0) or
			(#RequestManager.matchingKeys(_tThrown, function(t) return t.sActor == sCT and not t.sPendingNode and isMatch(t); end) > 0);
end

function forgetThrows(sCT, sKind)
	for sId,tThrown in pairs(_tThrown) do
		if (tThrown.sActor == sCT) and (not sKind or (tThrown.sKind == sKind)) then
			_tThrown[sId] = nil;
		end
	end
end

--
-- Results of automatic rolls
--

function onThrownResult(sId, sOutcome, tSummary)
	local tThrown = Session.IsHost and RequestManager.take(_tThrown, sId);
	if not tThrown then
		return;
	end
	if tSummary and tThrown.bPrivateResult then
		tSummary.bPrivate = true;
	end
	if tSummary then
		tSummary.sRecovery = tThrown.sRecovery;
	end
	if tThrown.sPendingNode then
		if ActionInjury.isOutcomeOfKind(sOutcome, tThrown.sKind) then
			ActionInjury.applyOutcome(nil, sOutcome, tThrown.sPendingNode, tSummary);
		end
		return;
	end
	local rActor = ActorManager.resolveActor(tThrown.sActor);
	if rActor and tThrown.sKind == ActionInjury.KIND_CONSCIOUSNESS and
			(not ConsciousnessManager.isAtZeroOrBelow(rActor) or not ConsciousnessManager.getActiveEffect(rActor)) then
		ConsciousnessManager.resolveWaiter(rActor, not ActionInjury.isDown(rActor));
	elseif rActor and ActionInjury.isOutcomeOfKind(sOutcome, tThrown.sKind) then
		ActionInjury.applyOutcome(rActor, sOutcome, nil, tSummary);
	end
	if rActor and tThrown.bQueued then
		InjuryRollQueueManager.rollNextQueued(rActor);
	end
end

function handlePlayerResult(msg, tSummary)
	local t = _tThrown[msg.sThrownId or ""];
	if not t or t.sUser == "" or t.sUser ~= msg.sUser or t.sActor ~= msg.sActor or t.sKind ~= msg.sKind then
		return;
	end
	local rActor = ActorManager.resolveActor(t.sActor);
	if not rActor or RequestManager.getActiveOwner(rActor) ~= t.sUser then
		InjuryRollQueueManager.rethrow(msg.sThrownId);
	elseif msg.sCancelled == "1" then
		InjuryRollQueueManager.setAside(msg.sThrownId);
	elseif msg.sDeclined == "1" then
		InjuryRollQueueManager.rethrow(msg.sThrownId);
	elseif ActionInjury.isOutcomeOfKind(tSummary.sOutcome, t.sKind) then
		InjuryRollQueueManager.onThrownResult(msg.sThrownId, tSummary.sOutcome, tSummary);
	end
end

--
-- Rolls whose result never comes back
--

local function letGo(rActor, tThrown)
	if tThrown.bQueued then
		InjuryRollQueueManager.rollNextQueued(rActor);
	end
	if (tThrown.sKind == ActionInjury.KIND_CONSCIOUSNESS) and not tThrown.sPendingNode then
		ConsciousnessManager.resolveWaiter(rActor, not ActionInjury.isDown(rActor));
	end
end

function rethrow(sId)
	local tThrown = _tThrown[sId or ""];
	if not Session.IsHost or not tThrown then
		return;
	end
	_tThrown[sId] = nil;
	if tThrown.sPendingNode then
		return;
	end
	local rActor = ActionInjury.resolveCombatant(tThrown.sActor);
	if not rActor then
		_tQueues[tThrown.sActor] = nil;
		return;
	end
	if not isStillDue(rActor, tThrown.sKind, tThrown.sRecovery) then
		letGo(rActor, tThrown);
		return;
	end

	local rRoll = ActionInjury.getRoll(rActor, tThrown.sKind, tThrown.nMod, tThrown.sLocation, false, tThrown.bPrivateResult, tThrown.sRecovery);
	if tThrown.bQueued then
		rRoll.sQueued = "1";
		if _tQueues[tThrown.sActor] then
			_tQueues[tThrown.sActor].nRolledAt = os.time();
		end
	end
	if tThrown.sKind == ActionInjury.KIND_CONSCIOUSNESS then
		ConsciousnessManager.restartWaiterClock(tThrown.sActor);
	end
	throwAsGM(rActor, rRoll);
end

function setAside(sId)
	local tThrown = _tThrown[sId];
	if not tThrown or tThrown.sPendingNode then
		return;
	end
	local rActor = ActionInjury.resolveCombatant(tThrown.sActor);
	if not rActor then
		_tThrown[sId] = nil;
		_tQueues[tThrown.sActor] = nil;
		return;
	end

	local nodePending = nil;
	if isStillDue(rActor, tThrown.sKind, tThrown.sRecovery) then
		nodePending = ActionInjury.isOnePending(tThrown.sKind) and InjuryRollPendingManager.getPendingNodes(rActor, tThrown.sKind, tThrown.sRecovery)[1] or nil;
		if not nodePending then
			local rRoll = ActionInjury.getRoll(rActor, tThrown.sKind, tThrown.nMod, tThrown.sLocation, false, tThrown.bPrivateResult, tThrown.sRecovery);
			nodePending = InjuryRollPendingManager.addPending(rActor, rRoll);
			if nodePending then
				RollPresentationManager.present("injury reminder", ActionInjury.remind, rActor, rRoll);
			end
		end
	end
	if nodePending then
		tThrown.sPendingNode = DB.getPath(nodePending);
		if tThrown.sKind == ActionInjury.KIND_CONSCIOUSNESS then
			ConsciousnessManager.setWaiterPendingNode(tThrown.sActor, tThrown.sPendingNode);
		end
	else
		_tThrown[sId] = nil;
	end
	letGo(rActor, tThrown);
end

function cancelThrow(rActor, rRoll)
	if Session.IsHost then
		InjuryRollQueueManager.setAside(rRoll.sThrownId);
	else
		Comm.deliverOOBMessage({ type = ActionInjury.OOB_MSGTYPE_RESULT, sThrownId = rRoll.sThrownId,
			sActor = ActorManager.getCTNodeName(rActor), sKind = rRoll.sKind, sUser = Session.UserName, sCancelled = "1" }, "");
	end
end

local function setAsideOverdueThrows()
	local tIds = {};
	for sId,tThrown in pairs(_tThrown) do
		if tThrown.sPendingNode then
			if not InjuryRollPendingManager.findPendingNode(tThrown.sPendingNode) then
				_tThrown[sId] = nil;
			end
		elseif InjuryRollQueueManager.hasTimedOut(tThrown.nAt) then
			table.insert(tIds, sId);
		end
	end
	table.sort(tIds, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0); end);
	for _,sId in ipairs(tIds) do
		InjuryRollQueueManager.setAside(sId);
	end
end

local function restartStalledQueues()
	local tStalled = RequestManager.matchingKeys(_tQueues, function(tQueue)
		return tQueue.nRolledAt and InjuryRollQueueManager.hasTimedOut(tQueue.nRolledAt);
	end);
	for _,sCT in ipairs(tStalled) do
		local rActor = ActionInjury.resolveCombatant(sCT);
		if rActor then
			InjuryRollQueueManager.rollNextQueued(rActor);
		else
			_tQueues[sCT] = nil;
		end
	end
end

function recoverLostRolls()
	if not Session.IsHost then
		return;
	end
	setAsideOverdueThrows();
	restartStalledQueues();
	ConsciousnessManager.dropOrphanedWaiters();
end

--
-- Players who leave
--

function onPlayerLeft(fnOwned, sUser, sCharacter)
	if not sCharacter then
		ConsciousnessManager.onUserLeft(sUser);
	end
	for _,sId in ipairs(RequestManager.matchingKeys(_tThrown, function(t)
		return fnOwned(t.sUser, ActorManager.getCreatureNodeName(t.sActor));
	end)) do
		InjuryRollQueueManager.rethrow(sId);
	end
end

function onCombatantDeleted(nodeCT)
	local sPath = DB.getPath(nodeCT);
	_tQueues[sPath] = nil;
	InjuryRollQueueManager.forgetThrows(sPath);
end
