-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

--  ACTION FLOW
--
--	1. INITIATE ACTION (DRAG OR DOUBLE-CLICK)
--	2. DETERMINE TARGETS (DROP OR TARGETING SUBSYSTEM)
--	3. APPLY MODIFIERS
--	4. PERFORM ROLLS (IF ANY)
--	5. RESOLVE ACTION

-- ROLL
--		.sType
--		.sDesc
--		.aDice
--		.nMod
--		(Any other fields added as string -> string map, if possible)

function total(rRoll)
	local nTotal = rRoll and rRoll.nTotal or 0;
	
	if GameSystem.actions[rRoll.sType] and not GameSystem.actions[rRoll.sType].bAddMod then
		nTotal = nTotal - rRoll.nMod;
	end
	
	return nTotal;
end

function actionIcon(rRoll)
	if not rRoll or not rRoll.sType then
		return "action_roll";
	end

	return GameSystem.actions[rRoll.sType] and GameSystem.actions[rRoll.sType].sIcon or "action_roll";
end

function performAction(draginfo, rActor, rRoll)
	if Input.isControlPressed() then
	    rRoll.bSecret = true;
	    rRoll.bTower = true;
	end 
	ActionsManager.performAction(draginfo, rActor, rRoll);
end

-- Adds effect modifiers to a roll from its mod handler. tTags are read from the roller's effects;
-- tTargetTags (such as "@ATK") from the target's, for effects that change actions against their bearer.
-- tDescriptors are words describing the roll that effects can filter on (see EffectManagerGURPS4e).
-- CoreRPG's ActionCore.finalizeModRoll then adds the total to rRoll.nMod and notes [EFFECTS] on the roll.
function applyEffectModifiers(rSource, rTarget, rRoll, tTags, tDescriptors, tTargetTags)
	if not rRoll then
		return;
	end

	local nTotal = 0;
	local nTotalCount = 0;
	if rSource then
		for _,sTag in ipairs(tTags or {}) do
			local nMod, nCount = EffectManagerGURPS4e.getEffectModifier(rSource, sTag, tDescriptors, rTarget);
			nTotal = nTotal + nMod;
			nTotalCount = nTotalCount + nCount;
		end
	end
	if rTarget then
		for _,sTag in ipairs(tTargetTags or {}) do
			local nMod, nCount = EffectManagerGURPS4e.getEffectModifier(rTarget, sTag, tDescriptors, rSource);
			nTotal = nTotal + nMod;
			nTotalCount = nTotalCount + nCount;
		end
	end
	if nTotalCount <= 0 then
		return;
	end

	if rRoll.nEffectMod then
		ActionCore.applyModRollEffect(rRoll, nil, nTotal, nTotalCount);
	else
		-- Not called from ActionsManager.applyModifiers: apply directly.
		rRoll.nMod = (rRoll.nMod or 0) + nTotal;
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc or "", EffectManager.buildEffectOutput(nTotal));
	end
end

-- Effects on melee and ranged attack rolls: ATK from the attacker, @ATK from the target.
function applyAttackEffects(rSource, rTarget, rRoll, sAttackType)
	local nodeMode = DB.findNode(rRoll.sNode or "");
	local sMode = nodeMode and DB.getValue(nodeMode, "name", "") or "";
	local sWeapon = nodeMode and DB.getValue(DB.getChild(nodeMode, "..."), "name", "") or "";

	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll,
			{ EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.TAG_ATTACK },
			{ "attack", sAttackType, sWeapon, sMode }, { EffectManagerGURPS4e.TAG_ATTACK_AGAINST });
end

function createActionMessage(rSource, rRoll)
	local rMessage = ActionsManager.createActionMessage(rSource, rRoll);
	rMessage.icon = ActionsManagerGURPS4e.actionIcon(rRoll);
	rMessage.diemodifier = GameSystem.actions[rRoll.sType] and not GameSystem.actions[rRoll.sType].bAddMod and 0 or rMessage.diemodifier
	return rMessage;
end

function messageDamageResult(rSource, rTarget, rMessageGM, rMessagePlayer)
	local bTargetFriendly = rTarget and ActorManager.isFaction(rTarget, "friend");
	local nodeCT = ActorManager.getCTNode(rTarget);
	local bIsTargetHidden = nodeCT and CombatManager.isCTHidden(nodeCT);

	local bShowGMToPlayers = bTargetFriendly and not bIsTargetHidden;

	-- GM always sees GM message
	if bShowGMToPlayers then
		rMessageGM.secret = false;
		Comm.deliverChatMessage(rMessageGM);
		return; -- already shown to everyone
	end

	rMessageGM.secret = true;
	Comm.deliverChatMessage(rMessageGM, "");

	-- Players see player message only when GM message is secret/hidden
	if Session.IsHost then
		local tUsers = User.getActiveUsers();
		if #tUsers > 0 then
			Comm.deliverChatMessage(rMessagePlayer, tUsers);
		end
	else
		Comm.addChatMessage(rMessagePlayer);
	end
end
