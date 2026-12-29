--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_ACTION = "injuryrollaction";
OOB_MSGTYPE_RELEASE = "injuryrollrelease";

OPTION_ORDER = "CONSCROLL";
ORDER_AFTER = "after";

local _tStrenuousActions = { ability = true, melee = true, ranged = true, dodge = true, parry = true, block = true };
local POSTURE_GROUP = "Posture";

local _tWaitingActions = {};
local _tWaiters = {};
local _tDeletedWaiters = {};
local _tDeletingCombatants = {};
local _tTurnMoves = {};
local _bForcedPostureChange = false;

local _fnRoll = nil;

function onInit()
	if Session.IsHost then
		CombatManager.setCustomPreDeleteCombatantHandler(ConsciousnessManager.onPreCombatantDeleted);
		CombatManager.setCustomDeleteCombatantHandler(ConsciousnessManager.onCombatantDeleted);
		CombatManager.setCustomPostDeleteCombatantHandler(ConsciousnessManager.onPostCombatantDeleted);
	end
	OOBManager.registerOOBMsgHandler(ConsciousnessManager.OOB_MSGTYPE_ACTION, ConsciousnessManager.handleAction);
	OOBManager.registerOOBMsgHandler(ConsciousnessManager.OOB_MSGTYPE_RELEASE, ConsciousnessManager.handleRelease);

	_fnRoll = ActionsManager.roll;
	ActionsManager.roll = ConsciousnessManager.roll;

	for sType in pairs(_tStrenuousActions) do
		ActionsManagerGURPS4e.addPostResolveHandler(sType, ConsciousnessManager.onStrenuousActionResolved);
	end
	GameManager.addEventFunction("onEffectAdd", ConsciousnessManager.onEffectAdd);
	CombatManager.setCustomPreDeleteCombatantEffectHandler(ConsciousnessManager.onEffectDelete);
end

function onTabletopInit()
	if Session.IsHost then
		Token.addEventHandler("onMove", ConsciousnessManager.onTokenMove);
	end
end

--
-- The Consciousness Roll effect
--

local function getInjuryModifier(rActor)
	return InjuryManager.getConsciousnessModifier(ActorManagerGURPS4e.getHitPoints(rActor), ActorManagerGURPS4e.getInjury(rActor));
end

function isAtZeroOrBelow(rActor)
	return getInjuryModifier(rActor) ~= nil;
end

function getRollModifier(rActor)
	if ActionInjury.isDown(rActor) or ActionInjury.isImmune(rActor, ActionInjury.KIND_CONSCIOUSNESS) then
		return nil;
	end
	return getInjuryModifier(rActor) or 0;
end

function getActiveEffect(rActor)
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, ActionInjury.EFFECT_CONSCIOUSNESS)) do
		if DB.getValue(nodeEffect, "isactive", 0) == 1 then
			return nodeEffect;
		end
	end
	return nil;
end

function useEffect(rActor)
	local nodeEffect = ConsciousnessManager.getActiveEffect(rActor);
	if nodeEffect then
		EffectManager.applyEffectExpiration(nodeEffect, 1);
	end
end

function expireEffect(rActor)
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, ActionInjury.EFFECT_CONSCIOUSNESS)) do
		EffectManager.expireEffectByNode(rActor, nodeEffect);
	end
end

--
-- Turns and hit points
--

local function getTokenPlace(nodeCT)
	local tokenCT = CombatManager.getTokenFromCT(nodeCT);
	if not tokenCT then
		return {};
	end
	local nX, nY = tokenCT.getPosition();
	return { nX = nX, nY = nY, sMap = DB.getPath(tokenCT.getContainerNode()) };
end

local function returnToken(nodeCT, tPlace)
	local tokenCT = CombatManager.getTokenFromCT(nodeCT);
	if tokenCT and (DB.getPath(tokenCT.getContainerNode()) == tPlace.sMap) then
		tokenCT.setPosition(tPlace.nX, tPlace.nY);
	end
end

function onActorStartTurn(rActor)
	InjuryRollQueueManager.recoverLostRolls();
	if not rActor then
		return;
	end
	_tTurnMoves[ActorManager.getCTNodeName(rActor)] = getTokenPlace(ActorManager.getCTNode(rActor));
	if not ActionInjury.getCombatantMode(rActor, ActionInjury.KIND_CONSCIOUSNESS) then
		return;
	end
	if ActionInjury.isImmune(rActor, ActionInjury.KIND_CONSCIOUSNESS) then
		ConsciousnessManager.expireEffect(rActor);
	elseif ConsciousnessManager.isAtZeroOrBelow(rActor) and not ActionInjury.isDown(rActor) then
		EffectManagerGURPS4e.addAutoCondition(rActor, ActionInjury.EFFECT_CONSCIOUSNESS, nil, false, EffectManagerGURPS4e.getHealthEffectGMOnly(rActor));
	end
end

function onHitPointsChanged(rActor)
	if ConsciousnessManager.isAtZeroOrBelow(rActor) then
		return;
	end
	ConsciousnessManager.expireEffect(rActor);
	InjuryRollPendingManager.removePendingKind(rActor, ActionInjury.KIND_CONSCIOUSNESS);
	InjuryRollQueueManager.forgetThrows(ActorManager.getCTNodeName(rActor), ActionInjury.KIND_CONSCIOUSNESS);
	ConsciousnessManager.resolveWaiter(rActor, not ActionInjury.isDown(rActor));
end

--
-- Actions that call for the roll
--

local function hasRollDue(rSource)
	return ActionInjury.isCombatant(rSource) and ActionInjury.isInScope(rSource)
		and (ConsciousnessManager.getActiveEffect(rSource) ~= nil)
		and (ActionInjury.getRollMode(rSource, ActionInjury.KIND_CONSCIOUSNESS) ~= nil);
end

local function isRollDue(rSource, sType)
	return (_tStrenuousActions[sType or ""] == true) and hasRollDue(rSource);
end

local function isRollAfterAction(rActor)
	return OptionsManager.isOption(ConsciousnessManager.OPTION_ORDER, ConsciousnessManager.ORDER_AFTER)
		or (ActorManager.isPC(rActor) and (ActionInjury.getRollMode(rActor, ActionInjury.KIND_CONSCIOUSNESS) == ActionInjury.MODE_HOLD));
end

local function notifyAction(rSource, sId)
	if Session.IsHost then
		ConsciousnessManager.applyAction(rSource, "", sId);
	else
		local sCT = ActorManager.getCTNodeName(rSource);
		Comm.deliverOOBMessage({
			type = ConsciousnessManager.OOB_MSGTYPE_ACTION,
			user = Session.UserName,
			sActor = sCT,
			sCombatantID = AbilitySequenceManager.getCombatantId(sCT),
			sId = sId,
		}, "");
	end
end

-- Rolls of one action at several targets reach the tower one by one. They share sSplit, and so wait for the same check.
local function holdAction(rSource, fnResume, fnCancel, sSplit)
	local sId = sSplit and (ActorManager.getCTNodeName(rSource) .. "|" .. sSplit) or RequestManager.nextId();
	local tHeld = { fnResume = fnResume, fnCancel = fnCancel };
	if _tWaitingActions[sId] then
		table.insert(_tWaitingActions[sId], tHeld);
		return;
	end
	_tWaitingActions[sId] = { tHeld };
	notifyAction(rSource, sId);
end

function holdIfRequired(rSource, rRolls, fnResume, fnCancel)
	if rRolls and isRollDue(rSource, rRolls.sDragType or (rRolls[1] and rRolls[1].sType)) and not isRollAfterAction(rSource) then
		holdAction(rSource, fnResume, fnCancel or function()
			for _,rRoll in ipairs(rRolls) do
				DefenseQueueManager.cancelPendingRoll(rRoll.sPendingDefense);
				AbilitySequenceManager.cancelOpening(rSource, rRoll);
			end
		end);
		return true;
	end
	return false;
end

function roll(rSource, vTargets, rRoll, bMultiTarget)
	if Session.IsHost and rRoll and rRoll.bTower and isRollDue(rSource, rRoll.sType) and not isRollAfterAction(rSource) then
		holdAction(rSource, function() _fnRoll(rSource, vTargets, rRoll, bMultiTarget); end, function()
			AbilitySequenceManager.cancelOpening(rSource, rRoll);
			ActionsManagerGURPS4e.finishRollUses(rRoll, false);
		end, rRoll.sGurpsSplit);
		return;
	end
	return _fnRoll(rSource, vTargets, rRoll, bMultiTarget);
end

function onStrenuousActionResolved(rSource, _, rRoll)
	if not rRoll.sGurpsContest and isRollDue(rSource, rRoll.sType) and isRollAfterAction(rSource) then
		notifyAction(rSource, "");
	end
end

function onTokenMove(tokenMap)
	local nodeCT = CombatManager.getCTFromToken(tokenMap);
	if not nodeCT or not CombatManager.isActive(nodeCT) then
		return;
	end
	local sCT = DB.getPath(nodeCT);
	local tTurn = _tTurnMoves[sCT] or {};
	_tTurnMoves[sCT] = tTurn;
	local rActor = ActorManager.resolveActor(nodeCT);
	if tTurn.bRolled or not hasRollDue(rActor) then
		return;
	end
	tTurn.bRolled = true;
	local fnDropped = nil;
	if tTurn.sMap and not isRollAfterAction(rActor) then
		fnDropped = function()
			returnToken(nodeCT, tTurn);
		end;
	end
	ConsciousnessManager.applyAction(rActor, "", "", fnDropped);
end

local function isPostureEffect(rActor, nodeEffect)
	return (DB.getValue(nodeEffect, "isactive", 0) == 1) and
			(EffectManagerGURPS4e.getEffectConditionGroups(rActor, nodeEffect)[POSTURE_GROUP] == true);
end

local function onEffectChanged(rActor, nodeEffect)
	if _bForcedPostureChange or not rActor or _tDeletingCombatants[ActorManager.getCTNodeName(rActor)]
			or not CombatManager.isActive(ActorManager.getCTNode(rActor)) then
		return;
	end
	if isPostureEffect(rActor, nodeEffect) and hasRollDue(rActor) then
		ConsciousnessManager.applyAction(rActor, "", "");
	end
end

function onEffectAdd(rActor, nodeEffect)
	onEffectChanged(rActor, nodeEffect);
end

function onEffectDelete(nodeEffect)
	if Session.IsHost then
		onEffectChanged(ActorManager.resolveActor(DB.getChild(nodeEffect, "...")), nodeEffect);
	end
end

function applyForcedPostureChange(fnApply, rActor)
	local bPrevious = _bForcedPostureChange;
	_bForcedPostureChange = true;
	local bOK, sError = pcall(fnApply, rActor);
	_bForcedPostureChange = bPrevious;
	if not bOK then
		error(sError, 0);
	end
end

function handleAction(msgOOB)
	if not Session.IsHost or ((msgOOB.user or "") == "") then
		return;
	end
	local rActor = RequestManager.getCombatant(msgOOB.sActor, msgOOB.sCombatantID);
	if RequestManager.canActFor(rActor, msgOOB.user) then
		ConsciousnessManager.applyAction(rActor, msgOOB.user, msgOOB.sId or "");
	else
		ConsciousnessManager.release(msgOOB.user, msgOOB.sId or "", false);
	end
end

function applyAction(rActor, sUser, sId, fnDropped)
	InjuryRollQueueManager.recoverLostRolls();
	local sMode = ActionInjury.getCombatantMode(rActor, ActionInjury.KIND_CONSCIOUSNESS);
	local nMod = nil;
	if sMode and ConsciousnessManager.getActiveEffect(rActor) then
		nMod = ConsciousnessManager.getRollModifier(rActor);
	end
	if not nMod then
		if sMode and ActionInjury.isImmune(rActor, ActionInjury.KIND_CONSCIOUSNESS) then
			ConsciousnessManager.expireEffect(rActor);
		end
		if sId ~= "" then
			ConsciousnessManager.release(sUser, sId, not ActionInjury.isDown(rActor));
		end
		return;
	end

	local nodePending = InjuryRollPendingManager.getPendingNodes(rActor, ActionInjury.KIND_CONSCIOUSNESS)[1];
	if nodePending and InjuryRollPendingManager.isHeldForGM(nodePending) then
		ConsciousnessManager.release(sUser, sId, true);
		return;
	end

	local sCT = ActorManager.getCTNodeName(rActor);
	local tWaiter = _tWaiters[sCT];
	if tWaiter then
		if tWaiter.sId == "" then
			tWaiter.sUser, tWaiter.sId = sUser, sId;
		elseif (sId ~= "") and ((tWaiter.sUser ~= sUser) or (tWaiter.sId ~= sId)) then
			ConsciousnessManager.release(sUser, sId, false);
		end
		tWaiter.fnDropped = tWaiter.fnDropped or fnDropped;
		return;
	end

	tWaiter = { sUser = sUser, sId = sId, nAt = os.time(), fnDropped = fnDropped };
	_tWaiters[sCT] = tWaiter;
	local rRoll = ActionInjury.getRoll(rActor, ActionInjury.KIND_CONSCIOUSNESS, nMod);
	if nodePending then
		tWaiter.sPendingNode = DB.getPath(nodePending);
		return;
	end
	if (sMode ~= ActionInjury.MODE_ROLL) or (rRoll.nTarget <= 0) then
		nodePending = InjuryRollPendingManager.addPending(rActor, rRoll);
		if nodePending then
			tWaiter.sPendingNode = DB.getPath(nodePending);
			RollPresentationManager.present("injury reminder", ActionInjury.remind, rActor, rRoll);
		else
			ConsciousnessManager.resolveWaiter(rActor, false);
		end
		return;
	end
	InjuryRollQueueManager.throw(rActor, rRoll);
end

--
-- Actions held back for the roll
--

function release(sUser, sId, bGo)
	if (sId or "") == "" then
		return;
	end
	if (sUser or "") == "" then
		ConsciousnessManager.resumeAction(sId, bGo);
	else
		Comm.deliverOOBMessage({ type = ConsciousnessManager.OOB_MSGTYPE_RELEASE, sId = sId, sGo = bGo and "1" or "0" }, sUser);
	end
end

function handleRelease(msgOOB)
	if not Session.IsHost then
		ConsciousnessManager.resumeAction(msgOOB.sId, msgOOB.sGo == "1");
	end
end

function resumeAction(sId, bGo)
	for _,tHeld in ipairs(RequestManager.take(_tWaitingActions, sId) or {}) do
		if bGo then
			tHeld.fnResume();
		else
			tHeld.fnCancel();
		end
	end
end

local function resolveWaiterForCombatant(sCT, bGo)
	local tWaiter = RequestManager.take(_tWaiters, sCT);
	if tWaiter then
		if not bGo and tWaiter.fnDropped then
			tWaiter.fnDropped();
		end
		ConsciousnessManager.release(tWaiter.sUser, tWaiter.sId, bGo);
	end
end

function resolveWaiter(rActor, bGo)
	resolveWaiterForCombatant(ActorManager.getCTNodeName(rActor), bGo);
end

function onPendingRemoved(sCT, sPendingNode)
	local tWaiter = _tWaiters[sCT];
	if tWaiter and (tWaiter.sPendingNode == sPendingNode) then
		resolveWaiterForCombatant(sCT, false);
	end
end

function setWaiterPendingNode(sCT, sPendingNode)
	local tWaiter = _tWaiters[sCT];
	if tWaiter then
		tWaiter.sPendingNode = sPendingNode;
	end
end

function restartWaiterClock(sCT)
	local tWaiter = _tWaiters[sCT];
	if tWaiter then
		tWaiter.nAt = os.time();
	end
end

function onUserLeft(sUser)
	for _,tWaiter in pairs(_tWaiters) do
		if tWaiter.sUser == sUser then
			tWaiter.sUser, tWaiter.sId = "", "";
		end
	end
end

local function isOrphaned(tWaiter)
	if tWaiter.sPendingNode then
		return not InjuryRollPendingManager.findPendingNode(tWaiter.sPendingNode);
	end
	return InjuryRollQueueManager.hasTimedOut(tWaiter.nAt);
end

function dropOrphanedWaiters()
	for _,sCT in ipairs(RequestManager.matchingKeys(_tWaiters, isOrphaned)) do
		local tWaiter = _tWaiters[sCT];
		if tWaiter then
			if not ActionInjury.resolveCombatant(sCT) then
				tWaiter.fnDropped = nil;
			end
			resolveWaiterForCombatant(sCT, false);
		end
	end
end

function onPreCombatantDeleted(nodeCT)
	_tDeletingCombatants[DB.getPath(nodeCT)] = true;
end

function onCombatantDeleted(nodeCT)
	local sPath = DB.getPath(nodeCT);
	_tDeletingCombatants[sPath] = nil;
	_tTurnMoves[sPath] = nil;
	local tWaiter = RequestManager.take(_tWaiters, sPath);
	if tWaiter then
		table.insert(_tDeletedWaiters, tWaiter);
	end
end

function onPostCombatantDeleted()
	local tDeleted = _tDeletedWaiters;
	_tDeletedWaiters = {};
	for _,tWaiter in ipairs(tDeleted) do
		ConsciousnessManager.release(tWaiter.sUser, tWaiter.sId, false);
	end
end
