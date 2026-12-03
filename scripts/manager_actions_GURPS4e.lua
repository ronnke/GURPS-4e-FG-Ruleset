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

local function handleSecretRolls(draginfo, rActor, tRolls)
	if not Input.isControlPressed() then
		return false;
	end
	if Session.IsHost then
		for _,rRoll in ipairs(tRolls) do
			rRoll.bSecret = true;
		end
		return false;
	end
	if draginfo or not OptionsManager.isOption("TBOX", "on") then
		return false;
	end
	ActionsManagerGURPS4e.sendRollsToTower(rActor, tRolls);
	return true;
end

function performAction(draginfo, rActor, rRoll)
	if not rRoll or handleSecretRolls(draginfo, rActor, { rRoll }) then
		return;
	end
	ActionsManager.performAction(draginfo, rActor, rRoll);
end

function performMultiAction(draginfo, rActor, sType, tRolls)
	if not tRolls or (#tRolls == 0) then
		return;
	end
	if #tRolls == 1 then
		ActionsManagerGURPS4e.performAction(draginfo, rActor, tRolls[1]);
		return;
	end
	if handleSecretRolls(draginfo, rActor, tRolls) then
		return;
	end
	if Session.IsHost and CombatManager.isCTHidden(ActorManager.getCTNode(rActor)) then
		for _,rRoll in ipairs(tRolls) do
			rRoll.bSecret = true;
		end
	end
	ActionsManager.performMultiAction(draginfo, rActor, sType, tRolls);
end

function sendRollsToTower(rActor, tRolls)
	ActionsManager.lockModifiers();
	local bModStackUsed = ActionsManager.applyModifiersToRolls(rActor, nil, tRolls);
	ActionsManager.unlockModifiers(bModStackUsed);
	for _,rRoll in ipairs(tRolls) do
		DiceTowerManager.sendRoll(rRoll, rActor);
	end
end

function outputRollMessage(rRoll, rMessage)
	if rRoll and rRoll.bTower then
		rMessage.secret = true;
		Comm.deliverChatMessage(rMessage, "");
	else
		Comm.deliverChatMessage(rMessage);
	end
end

function applyEffectModifiers(rSource, rTarget, rRoll, tTags, tDescriptors, tTargetTags)
	if not rRoll then
		return;
	end

	local nTotal = 0;
	local nTotalCount = 0;
	local function addModifiers(rActor, tActorTags, rOther)
		if not rActor then
			return;
		end
		for _,sTag in ipairs(tActorTags or {}) do
			local nMod, nCount = EffectManagerGURPS4e.getEffectModifier(rActor, sTag, tDescriptors, rOther);
			nTotal = nTotal + nMod;
			nTotalCount = nTotalCount + nCount;
		end
	end
	addModifiers(rSource, tTags, rTarget);
	addModifiers(rTarget, tTargetTags, rSource);

	local sHalving = ActionsManagerGURPS4e.getRollHalving(rSource, rTarget, tTags, tDescriptors, tTargetTags);
	if sHalving then
		if rRoll.nTarget ~= nil then
			local nBase = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
			local nHalfMod = ActionsManagerGURPS4e.getHalvingMod(nBase, sHalving);
			if nHalfMod ~= 0 then
				nTotal = nTotal + nHalfMod;
				nTotalCount = nTotalCount + 1;
			end
		else
			rRoll.sHalving = sHalving;
		end
	end

	if nTotalCount <= 0 then
		return;
	end
	ActionsManagerGURPS4e.applyRollEffectModifier(rRoll, nTotal, nTotalCount);
end

function applyRollEffectModifier(rRoll, nMod, nCount)
	if rRoll.nEffectMod then
		ActionCore.applyModRollEffect(rRoll, nil, nMod, nCount);
	else
		rRoll.nMod = (rRoll.nMod or 0) + nMod;
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc or "", EffectManager.buildEffectOutput(nMod));
	end
end

function getRollTargetNumber(rRoll)
	return tonumber(string.match(tostring(rRoll and rRoll.nTarget or ""), "%-?%d+") or "") or 0;
end

HALVED_DICE_TEXT = "[DICE HALVED]";

local _tHalvingOrder = { "up", "nearest", "down" };
local function pickHalving(tFound)
	for _,sHalving in ipairs(_tHalvingOrder) do
		if tFound[sHalving] then
			return sHalving;
		end
	end
	return nil;
end

function getHalving(rActor, rOther, sTag, tDescriptors)
	if not rActor or ((sTag or "") == "") then
		return nil;
	end
	local tQuery = {};
	for sWord in pairs(EffectManagerGURPS4e.HALVING_WORDS) do
		table.insert(tQuery, sWord);
	end
	for _,s in pairs(tDescriptors or {}) do
		table.insert(tQuery, s);
	end

	local tFound = {};
	for _,tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, sTag, tQuery, rOther)) do
		local sWord = nil;
		for _,s in ipairs(tComp.remainder or {}) do
			sWord = sWord or EffectManagerGURPS4e.splitHalving(s, tComp);
		end
		if sWord then
			tFound[EffectManagerGURPS4e.HALVING_WORDS[sWord]] = true;
		end
	end
	return pickHalving(tFound);
end

function getRollHalving(rSource, rTarget, tTags, tDescriptors, tTargetTags)
	local tFound = {};
	local function addHalving(rActor, tActorTags, rOther)
		if not rActor then
			return;
		end
		for _,sTag in ipairs(tActorTags or {}) do
			local sHalving = ActionsManagerGURPS4e.getHalving(rActor, rOther, sTag, tDescriptors);
			if sHalving then
				tFound[sHalving] = true;
			end
		end
	end
	addHalving(rSource, tTags, rTarget);
	addHalving(rTarget, tTargetTags, rSource);
	return pickHalving(tFound);
end

function getHalvingMod(nBase, sHalving)
	nBase = nBase or 0;
	return ActionsManagerGURPS4e.halveValue(nBase, sHalving) - nBase;
end

local _tHalvingRound = {
	["up"] = function(nHalf) return math.ceil(nHalf); end,
	["down"] = function(nHalf) return math.floor(nHalf); end,
	["nearest"] = function(nHalf) return math.floor(nHalf + 0.5); end,
};

function halveValue(n, sHalving)
	n = n or 0;
	local fnRound = _tHalvingRound[sHalving or ""];
	if not fnRound then
		return n;
	end
	local nHalf = n / 2;
	if n == math.floor(n) then
		nHalf = fnRound(nHalf);
	end
	return nHalf;
end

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

	if bShowGMToPlayers then
		rMessageGM.secret = false;
		Comm.deliverChatMessage(rMessageGM);
		return;
	end

	rMessageGM.secret = true;
	Comm.deliverChatMessage(rMessageGM, "");

	if Session.IsHost then
		local tUsers = User.getActiveUsers();
		if #tUsers > 0 then
			Comm.deliverChatMessage(rMessagePlayer, tUsers);
		end
	else
		Comm.addChatMessage(rMessagePlayer);
	end
end
