--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_THROW = "injuryrollthrow";

local QUEUE_TIMEOUT = 30;

local _tQueues = {};
local _tThrown = {};

function onInit()
	if Session.IsHost then
		CombatManager.setCustomDeleteCombatantHandler(InjuryRollQueueManagerGURPS4e.onCombatantDeleted);
	end
	OOBManager.registerOOBMsgHandler(InjuryRollQueueManagerGURPS4e.OOB_MSGTYPE_THROW, InjuryRollQueueManagerGURPS4e.handleThrow);
end

function onTabletopInit()
	if Session.IsHost then
		User.addEventHandler("onLogin", InjuryRollQueueManagerGURPS4e.onUserLogin);
		User.addEventHandler("onIdentityActivation", InjuryRollQueueManagerGURPS4e.onIdentityActivation);
	end
end

function hasTimedOut(nSince)
	return (os.time() - nSince) > QUEUE_TIMEOUT;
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
	local nPriority = ActionInjuryRoll.getKindPriority(rRoll.sKind);
	local nPos = 1;
	while tQueue.tRolls[nPos] and (ActionInjuryRoll.getKindPriority(tQueue.tRolls[nPos].sKind) <= nPriority) do
		nPos = nPos + 1;
	end
	rRoll.sQueued = "1";
	table.insert(tQueue.tRolls, nPos, rRoll);
end

function startQueue(rActor)
	local tQueue = _tQueues[ActorManager.getCTNodeName(rActor)];
	if tQueue and (not tQueue.nRolledAt or InjuryRollQueueManagerGURPS4e.hasTimedOut(tQueue.nRolledAt)) then
		InjuryRollQueueManagerGURPS4e.rollNextQueued(rActor);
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
		if ActionInjuryRoll.isRollNeeded(rActor, rRoll.sKind) then
			tQueue.nRolledAt = os.time();
			InjuryRollQueueManagerGURPS4e.throw(rActor, rRoll);
			return;
		end
	end
	_tQueues[sCT] = nil;
end

--
-- Who throws an automatic roll
--

local function track(rActor, rRoll, sUser)
	local sId = RequestManagerGURPS4e.nextId();
	_tThrown[sId] = {
		sActor = ActorManager.getCTNodeName(rActor), sKind = rRoll.sKind, bQueued = (rRoll.sQueued == "1"),
		sUser = sUser, nAt = os.time(), nMod = rRoll.nMod, sLocation = rRoll.sLocation, bMalesOnly = (rRoll.sMalesOnly == "1"),
		bPrivateResult = (rRoll.sHidden == "1"),
	};
	return sId;
end

local function throwAsGM(rActor, rRoll)
	rRoll.sThrownId = track(rActor, rRoll, "");
	ActionsManager.performAction(nil, rActor, rRoll);
end

function throw(rActor, rRoll)
	local sOwner = (not rRoll.bSecret) and ActionInjuryRoll.getActiveOwner(rActor) or nil;
	if not sOwner then
		throwAsGM(rActor, rRoll);
		return;
	end

	local sId = track(rActor, rRoll, sOwner);
	Comm.deliverOOBMessage({
		type = InjuryRollQueueManagerGURPS4e.OOB_MSGTYPE_THROW,
		sId = sId,
		sActor = ActorManager.getCTNodeName(rActor),
		sKind = rRoll.sKind,
		nMod = rRoll.nMod,
		sLocation = rRoll.sLocation,
		sMalesOnly = rRoll.sMalesOnly or "",
	}, sOwner);
end

function handleThrow(msgOOB)
	if Session.IsHost then
		return;
	end
	local rActor = ActionInjuryRoll.isKind(msgOOB.sKind) and ActorManager.resolveActor(msgOOB.sActor);
	if not RequestManagerGURPS4e.ownsPC(rActor) or ActorManager.getCTNodeName(rActor) ~= msgOOB.sActor then
		Comm.deliverOOBMessage({ type = ActionInjuryRoll.OOB_MSGTYPE_RESULT, sThrownId = msgOOB.sId,
			sActor = msgOOB.sActor, sKind = msgOOB.sKind, sUser = Session.UserName, sDeclined = "1" }, "");
		return;
	end
	local rRoll = ActionInjuryRoll.getRoll(rActor, msgOOB.sKind, tonumber(msgOOB.nMod) or 0, msgOOB.sLocation, (msgOOB.sMalesOnly == "1"));
	rRoll.sThrownId = msgOOB.sId;
	ActionsManager.performAction(nil, rActor, rRoll);
end

function isThrown(sId)
	return _tThrown[sId or ""] ~= nil;
end

function forgetThrows(sCT, sKind)
	for sId,tThrown in pairs(_tThrown) do
		if (tThrown.sActor == sCT) and (tThrown.sKind == sKind) then
			_tThrown[sId] = nil;
		end
	end
end

--
-- Results of automatic rolls
--

function onThrownResult(sId, sOutcome)
	local tThrown = Session.IsHost and RequestManagerGURPS4e.take(_tThrown, sId);
	if not tThrown then
		return;
	end
	if tThrown.sPendingNode then
		if ActionInjuryRoll.isOutcomeOfKind(sOutcome, tThrown.sKind) then
			ActionInjuryRoll.applyOutcome(nil, sOutcome, tThrown.sPendingNode);
		end
		return;
	end
	local rActor = ActorManager.resolveActor(tThrown.sActor);
	if rActor and tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS and
			(not ConsciousnessManagerGURPS4e.isAtZeroOrBelow(rActor) or not ConsciousnessManagerGURPS4e.getActiveEffect(rActor)) then
		ConsciousnessManagerGURPS4e.resolveWaiter(rActor, not ActionInjuryRoll.isDown(rActor));
	elseif rActor and ActionInjuryRoll.isOutcomeOfKind(sOutcome, tThrown.sKind) then
		ActionInjuryRoll.applyOutcome(rActor, sOutcome);
	end
	if rActor and tThrown.bQueued then
		InjuryRollQueueManagerGURPS4e.rollNextQueued(rActor);
	end
end

-- Validate network data before the existing local result entry point.
function handlePlayerResult(msg)
	local t = Session.IsHost and _tThrown[msg.sThrownId or ""];
	if not t or t.sUser == "" or t.sUser ~= msg.sUser or t.sActor ~= msg.sActor or t.sKind ~= msg.sKind then
		return;
	end
	local rActor = ActorManager.resolveActor(t.sActor);
	if not rActor or ActionInjuryRoll.getActiveOwner(rActor) ~= t.sUser then
		InjuryRollQueueManagerGURPS4e.rethrow(msg.sThrownId);
		return;
	end
	InjuryRollQueueManagerGURPS4e.onPlayerResult(msg.sThrownId, msg.sOutcome, msg.sDeclined == "1");
end

function onPlayerResult(sId, sOutcome, bDeclined)
	local tThrown = _tThrown[sId or ""];
	if not tThrown or tThrown.sUser == "" then
		return;
	end
	if bDeclined then
		InjuryRollQueueManagerGURPS4e.rethrow(sId);
	elseif ActionInjuryRoll.isOutcomeOfKind(sOutcome, tThrown.sKind) then
		InjuryRollQueueManagerGURPS4e.onThrownResult(sId, sOutcome);
	end
end

--
-- Rolls whose result never comes back
--

local function isThrownDue(rActor, tThrown)
	local sKind = tThrown.sKind;
	if not ActionInjuryRoll.isRollNeeded(rActor, sKind) then
		return false;
	elseif sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
		return ConsciousnessManagerGURPS4e.isAtZeroOrBelow(rActor) and (ConsciousnessManagerGURPS4e.getActiveEffect(rActor) ~= nil);
	end
	local sStun = ActionInjuryRoll.getStunEffect(sKind);
	if sStun then
		return ActionInjuryRoll.hasEffect(rActor, sStun);
	end
	return true;
end

local function letGo(rActor, tThrown)
	if tThrown.bQueued then
		InjuryRollQueueManagerGURPS4e.rollNextQueued(rActor);
	end
	if (tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS) and not tThrown.sPendingNode then
		ConsciousnessManagerGURPS4e.resolveWaiter(rActor, not ActionInjuryRoll.isDown(rActor));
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
	local rActor = ActionInjuryRoll.resolveCombatant(tThrown.sActor);
	if not rActor then
		_tQueues[tThrown.sActor] = nil;
		return;
	end
	if not isThrownDue(rActor, tThrown) then
		letGo(rActor, tThrown);
		return;
	end

	local rRoll = ActionInjuryRoll.getRoll(rActor, tThrown.sKind, tThrown.nMod, tThrown.sLocation, tThrown.bMalesOnly, tThrown.bPrivateResult);
	if tThrown.bQueued then
		rRoll.sQueued = "1";
		if _tQueues[tThrown.sActor] then
			_tQueues[tThrown.sActor].nRolledAt = os.time();
		end
	end
	if tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
		ConsciousnessManagerGURPS4e.restartWaiterClock(tThrown.sActor);
	end
	throwAsGM(rActor, rRoll);
end

local function setAside(sId)
	local tThrown = _tThrown[sId];
	if not tThrown then
		return;
	end
	local rActor = ActionInjuryRoll.resolveCombatant(tThrown.sActor);
	if not rActor then
		_tThrown[sId] = nil;
		_tQueues[tThrown.sActor] = nil;
		return;
	end

	local nodePending = nil;
	if isThrownDue(rActor, tThrown) then
		nodePending = ActionInjuryRoll.isOnePending(tThrown.sKind) and InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor, tThrown.sKind)[1] or nil;
		if not nodePending then
			local rRoll = ActionInjuryRoll.getRoll(rActor, tThrown.sKind, tThrown.nMod, tThrown.sLocation, tThrown.bMalesOnly, tThrown.bPrivateResult);
			nodePending = InjuryRollPendingManagerGURPS4e.addPending(rActor, rRoll);
			if nodePending then
				ActionInjuryRoll.remind(rActor, rRoll);
			end
		end
	end
	if nodePending then
		tThrown.sPendingNode = DB.getPath(nodePending);
		if tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
			ConsciousnessManagerGURPS4e.setWaiterPendingNode(tThrown.sActor, tThrown.sPendingNode);
		end
	else
		_tThrown[sId] = nil;
	end
	letGo(rActor, tThrown);
end

local function setAsideOverdueThrows()
	local tIds = {};
	for sId,tThrown in pairs(_tThrown) do
		if tThrown.sPendingNode then
			if not InjuryRollPendingManagerGURPS4e.findPendingNode(tThrown.sPendingNode) then
				_tThrown[sId] = nil;
			end
		elseif InjuryRollQueueManagerGURPS4e.hasTimedOut(tThrown.nAt) then
			table.insert(tIds, sId);
		end
	end
	table.sort(tIds, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0); end);
	for _,sId in ipairs(tIds) do
		setAside(sId);
	end
end

local function restartStalledQueues()
	local tStalled = RequestManagerGURPS4e.matchingKeys(_tQueues, function(tQueue)
		return tQueue.nRolledAt and InjuryRollQueueManagerGURPS4e.hasTimedOut(tQueue.nRolledAt);
	end);
	for _,sCT in ipairs(tStalled) do
		local rActor = ActionInjuryRoll.resolveCombatant(sCT);
		if rActor then
			InjuryRollQueueManagerGURPS4e.rollNextQueued(rActor);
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
	ConsciousnessManagerGURPS4e.dropOrphanedWaiters();
end

--
-- Players who leave
--

local function rethrowMatching(fnMatch)
	for _,sId in ipairs(RequestManagerGURPS4e.matchingKeys(_tThrown, fnMatch)) do
		InjuryRollQueueManagerGURPS4e.rethrow(sId);
	end
end

function onUserLogin(sUser, bActivated)
	if bActivated then
		return;
	end
	ConsciousnessManagerGURPS4e.onUserLeft(sUser);
	rethrowMatching(function(tThrown)
		return (tThrown.sUser == sUser);
	end);
end

function onIdentityActivation(sIdentity, sUser, bActivated)
	if bActivated then
		return;
	end
	rethrowMatching(function(tThrown)
		if tThrown.sUser ~= sUser then
			return false;
		end
		local rActor = ActorManager.resolveActor(tThrown.sActor);
		local nodeChar = rActor and ActorManager.getCreatureNode(rActor);
		return nodeChar and (DB.getName(nodeChar) == sIdentity);
	end);
end

function onCombatantDeleted(nodeCT)
	local sPath = DB.getPath(nodeCT);
	_tQueues[sPath] = nil;
	for sId,t in pairs(_tThrown) do
		if t.sActor == sPath then
			_tThrown[sId] = nil;
		end
	end
end
