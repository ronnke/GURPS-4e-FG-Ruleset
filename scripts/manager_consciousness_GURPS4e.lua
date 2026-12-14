--
-- Please see the license.html file included with this distribution for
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
local _tTurnMoves = {};
local _bForcedPostureChange = false;

local _fnRoll = nil;

function onInit()
	if Session.IsHost then
		CombatManager.setCustomDeleteCombatantHandler(ConsciousnessManagerGURPS4e.onCombatantDeleted);
	end
	OOBManager.registerOOBMsgHandler(ConsciousnessManagerGURPS4e.OOB_MSGTYPE_ACTION, ConsciousnessManagerGURPS4e.handleAction);
	OOBManager.registerOOBMsgHandler(ConsciousnessManagerGURPS4e.OOB_MSGTYPE_RELEASE, ConsciousnessManagerGURPS4e.handleRelease);

	-- CoreRPG's dice tower calls roll directly, bypassing actionRoll.
	_fnRoll = ActionsManager.roll;
	ActionsManager.roll = ConsciousnessManagerGURPS4e.roll;

	for sType in pairs(_tStrenuousActions) do
		ActionsManagerGURPS4e.addPostResolveHandler(sType, ConsciousnessManagerGURPS4e.onStrenuousActionResolved);
	end
	GameManager.addEventFunction("onEffectAdd", ConsciousnessManagerGURPS4e.onEffectAdd);
	CombatManager.setCustomPreDeleteCombatantEffectHandler(ConsciousnessManagerGURPS4e.onEffectDelete);
end

function onTabletopInit()
	if Session.IsHost then
		Token.addEventHandler("onMove", ConsciousnessManagerGURPS4e.onTokenMove);
	end
end

--
-- The Consciousness Roll effect
--

local function getInjuryModifier(rActor)
	return InjuryManagerGURPS4e.getConsciousnessModifier(ActorManagerGURPS4e.getHitPoints(rActor), ActorManagerGURPS4e.getInjury(rActor));
end

function isAtZeroOrBelow(rActor)
	return getInjuryModifier(rActor) ~= nil;
end

function getRollModifier(rActor)
	if ActionInjuryRoll.isDown(rActor) or ActionInjuryRoll.isImmune(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS) then
		return nil;
	end
	return getInjuryModifier(rActor) or 0;
end

function getActiveEffect(rActor)
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, ActionInjuryRoll.EFFECT_CONSCIOUSNESS)) do
		if DB.getValue(nodeEffect, "isactive", 0) == 1 then
			return nodeEffect;
		end
	end
	return nil;
end

function useEffect(rActor)
	local nodeEffect = ConsciousnessManagerGURPS4e.getActiveEffect(rActor);
	if nodeEffect then
		EffectManager.applyEffectExpiration(nodeEffect, 1);
	end
end

function expireEffect(rActor)
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, ActionInjuryRoll.EFFECT_CONSCIOUSNESS)) do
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
	InjuryRollQueueManagerGURPS4e.recoverLostRolls();
	if not rActor then
		return;
	end
	_tTurnMoves[ActorManager.getCTNodeName(rActor)] = getTokenPlace(ActorManager.getCTNode(rActor));
	if not ActionInjuryRoll.isCombatantInScope(rActor) then
		return;
	end
	if ActionInjuryRoll.isImmune(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS) then
		ConsciousnessManagerGURPS4e.expireEffect(rActor);
	elseif ConsciousnessManagerGURPS4e.isAtZeroOrBelow(rActor) and not ActionInjuryRoll.isDown(rActor) then
		EffectManagerGURPS4e.addAutoCondition(rActor, ActionInjuryRoll.EFFECT_CONSCIOUSNESS, nil, false, EffectManagerGURPS4e.getHealthEffectGMOnly(rActor));
	end
end

function onHitPointsChanged(rActor)
	if ConsciousnessManagerGURPS4e.isAtZeroOrBelow(rActor) then
		return;
	end
	ConsciousnessManagerGURPS4e.expireEffect(rActor);
	InjuryRollPendingManagerGURPS4e.removePendingKind(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS);
	InjuryRollQueueManagerGURPS4e.forgetThrows(ActorManager.getCTNodeName(rActor), ActionInjuryRoll.KIND_CONSCIOUSNESS);
	ConsciousnessManagerGURPS4e.resolveWaiter(rActor, not ActionInjuryRoll.isDown(rActor));
end

--
-- Actions that call for the roll
--

local function hasRollDue(rSource)
	return ActionInjuryRoll.isCombatant(rSource) and ActionInjuryRoll.isInScope(rSource) and (ConsciousnessManagerGURPS4e.getActiveEffect(rSource) ~= nil);
end

local function isRollDue(rSource, sType)
	return (_tStrenuousActions[sType or ""] == true) and hasRollDue(rSource);
end

local function isRollAfterAction()
	return OptionsManager.isOption(ConsciousnessManagerGURPS4e.OPTION_ORDER, ConsciousnessManagerGURPS4e.ORDER_AFTER);
end

local function notifyAction(rSource, sId)
	if Session.IsHost then
		ConsciousnessManagerGURPS4e.applyAction(rSource, "", sId);
	else
		Comm.deliverOOBMessage({
			type = ConsciousnessManagerGURPS4e.OOB_MSGTYPE_ACTION,
			user = Session.UserName,
			sActor = ActorManager.getCTNodeName(rSource),
			sId = sId,
		}, "");
	end
end

local function holdAction(rSource, fnResume, fnCancel)
	local sId = RequestManagerGURPS4e.nextId();
	_tWaitingActions[sId] = { fnResume = fnResume, fnCancel = fnCancel };
	notifyAction(rSource, sId);
end

function holdIfRequired(rSource, rRolls, fnResume)
	if rRolls and not isRollAfterAction() and isRollDue(rSource, rRolls.sDragType or (rRolls[1] and rRolls[1].sType)) then
		holdAction(rSource, fnResume, function()
			for _,rRoll in ipairs(rRolls) do
				DefenseQueueManagerGURPS4e.cancelPendingRoll(rRoll.sPendingDefense);
			end
		end);
		return true;
	end
	return false;
end

function roll(rSource, vTargets, rRoll, bMultiTarget)
	if Session.IsHost and rRoll and rRoll.bTower and not isRollAfterAction() and isRollDue(rSource, rRoll.sType) then
		holdAction(rSource, function() _fnRoll(rSource, vTargets, rRoll, bMultiTarget); end);
		return;
	end
	return _fnRoll(rSource, vTargets, rRoll, bMultiTarget);
end

function onStrenuousActionResolved(rSource, _, rRoll)
	if isRollAfterAction() and isRollDue(rSource, rRoll.sType) then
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
	if tTurn.sMap and not isRollAfterAction() then
		fnDropped = function()
			returnToken(nodeCT, tTurn);
		end;
	end
	ConsciousnessManagerGURPS4e.applyAction(rActor, "", "", fnDropped);
end

local function isPostureEffect(nodeEffect)
	return (DB.getValue(nodeEffect, "isactive", 0) == 1) and
			(EffectManagerGURPS4e.getEffectConditionGroups(DB.getValue(nodeEffect, "label", ""))[POSTURE_GROUP] == true);
end

local function onPostureChanged(rActor)
	if _bForcedPostureChange or not rActor or not CombatManager.isActive(ActorManager.getCTNode(rActor)) then
		return;
	end
	if hasRollDue(rActor) then
		ConsciousnessManagerGURPS4e.applyAction(rActor, "", "");
	end
end

function onEffectAdd(rActor, nodeEffect)
	if isPostureEffect(nodeEffect) then
		onPostureChanged(rActor);
	end
end

function onEffectDelete(nodeEffect)
	if Session.IsHost and isPostureEffect(nodeEffect) then
		onPostureChanged(ActorManager.resolveActor(DB.getChild(nodeEffect, "...")));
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
	local rActor = ActorManager.resolveActor(msgOOB.sActor);
	if RequestManagerGURPS4e.matchesOwner(rActor, msgOOB.user) then
		ConsciousnessManagerGURPS4e.applyAction(rActor, msgOOB.user, msgOOB.sId or "");
	else
		ConsciousnessManagerGURPS4e.release(msgOOB.user, msgOOB.sId or "", not rActor);
	end
end

function applyAction(rActor, sUser, sId, fnDropped)
	InjuryRollQueueManagerGURPS4e.recoverLostRolls();
	sId = sId or "";
	local sMode = ActionInjuryRoll.getCombatantMode(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS);
	local nMod = nil;
	if sMode and ConsciousnessManagerGURPS4e.getActiveEffect(rActor) then
		nMod = ConsciousnessManagerGURPS4e.getRollModifier(rActor);
	end
	if not nMod then
		if sMode and ActionInjuryRoll.isImmune(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS) then
			ConsciousnessManagerGURPS4e.expireEffect(rActor);
		end
		if sId ~= "" then
			ConsciousnessManagerGURPS4e.release(sUser, sId, not ActionInjuryRoll.isDown(rActor));
		end
		return;
	end

	local sCT = ActorManager.getCTNodeName(rActor);
	local tWaiter = _tWaiters[sCT];
	if tWaiter then
		if tWaiter.sId == "" then
			tWaiter.sUser, tWaiter.sId = sUser, sId;
		elseif (sId ~= "") and ((tWaiter.sUser ~= sUser) or (tWaiter.sId ~= sId)) then
			ConsciousnessManagerGURPS4e.release(sUser, sId, false);
		end
		tWaiter.fnDropped = tWaiter.fnDropped or fnDropped;
		return;
	end

	tWaiter = { sUser = sUser, sId = sId, nAt = os.time(), fnDropped = fnDropped };
	_tWaiters[sCT] = tWaiter;
	local rRoll = ActionInjuryRoll.getRoll(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS, nMod);
	local nodePending = InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS)[1];
	if nodePending then
		tWaiter.sPendingNode = DB.getPath(nodePending);
		return;
	end
	if (sMode ~= ActionInjuryRoll.MODE_ROLL) or (rRoll.nTarget <= 0) then
		nodePending = InjuryRollPendingManagerGURPS4e.addPending(rActor, rRoll);
		if nodePending then
			tWaiter.sPendingNode = DB.getPath(nodePending);
			ActionInjuryRoll.remind(rActor, rRoll);
		else
			ConsciousnessManagerGURPS4e.resolveWaiter(rActor, false);
		end
		return;
	end
	InjuryRollQueueManagerGURPS4e.throw(rActor, rRoll);
end

--
-- Actions held back for the roll
--

function release(sUser, sId, bGo)
	if (sId or "") == "" then
		return;
	end
	if (sUser or "") == "" then
		ConsciousnessManagerGURPS4e.resumeAction(sId, bGo);
	else
		Comm.deliverOOBMessage({ type = ConsciousnessManagerGURPS4e.OOB_MSGTYPE_RELEASE, sId = sId, sGo = bGo and "1" or "0" }, sUser);
	end
end

function handleRelease(msgOOB)
	if not Session.IsHost then
		ConsciousnessManagerGURPS4e.resumeAction(msgOOB.sId, msgOOB.sGo == "1");
	end
end

function resumeAction(sId, bGo)
	local tAction = RequestManagerGURPS4e.take(_tWaitingActions, sId);
	if not tAction then
		return;
	end
	if bGo then
		tAction.fnResume();
	elseif tAction.fnCancel then
		tAction.fnCancel();
	end
end

local function resolveWaiterForCombatant(sCT, bGo)
	local tWaiter = RequestManagerGURPS4e.take(_tWaiters, sCT);
	if tWaiter then
		if not bGo and tWaiter.fnDropped then
			tWaiter.fnDropped();
		end
		ConsciousnessManagerGURPS4e.release(tWaiter.sUser, tWaiter.sId, bGo);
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
		return not InjuryRollPendingManagerGURPS4e.findPendingNode(tWaiter.sPendingNode);
	end
	return InjuryRollQueueManagerGURPS4e.hasTimedOut(tWaiter.nAt);
end

function dropOrphanedWaiters()
	local tOrphaned = {};
	for sCT,tWaiter in pairs(_tWaiters) do
		if isOrphaned(tWaiter) then
			table.insert(tOrphaned, sCT);
		end
	end
	for _,sCT in ipairs(tOrphaned) do
		local tWaiter = _tWaiters[sCT];
		if tWaiter then
			if not ActionInjuryRoll.resolveCombatant(sCT) then
				tWaiter.fnDropped = nil;
			end
			resolveWaiterForCombatant(sCT, false);
		end
	end
end

function onCombatantDeleted(nodeCT)
	local sPath = DB.getPath(nodeCT);
	_tTurnMoves[sPath] = nil;
	local tWaiter = RequestManagerGURPS4e.take(_tWaiters, sPath);
	if tWaiter then
		ConsciousnessManagerGURPS4e.release(tWaiter.sUser, tWaiter.sId, false);
	end
end
