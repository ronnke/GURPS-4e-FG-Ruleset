--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

-- A recovery is named by effect text, such as "Nauseated; RECOVER: HT-2 on end".
-- Effects that share it share one roll.

-- Rolls asked for since the last turn ended
local _tNewRolls = {};
-- Rolls at the start of the active combatant's turn that did not end their effect
local _tFailedRolls = {};

function onInit()
	if Session.IsHost then
		CombatManager.setCustomTurnEnd(EffectRecoveryManager.onTurnEnd);
		CombatManager.setCustomDeleteCombatantEffectHandler(EffectRecoveryManager.onEffectDeleted);
	end
end

--
-- Names of recoveries
--

local function isSame(sRecovery1, sRecovery2)
	return sRecovery1:lower() == sRecovery2:lower();
end

local function buildRecovery(nodeEffect, tCompData)
	return string.format("%s; %s: %s on %s", EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))[1] or "",
		EffectManagerGURPS4e.TAG_RECOVER, tCompData.sWhat, tCompData.sTiming);
end

function getName(sRecovery)
	return EffectManager.parseEffect(sRecovery or "")[1] or "";
end

local function getRollData(sRecovery)
	return EffectManager.parseEffectCompSimple(EffectManager.parseEffect(sRecovery or "")[2] or "");
end

function getAttribute(sRecovery)
	return getRollData(sRecovery).sAttribute;
end

local function getRollKey(rActor, sRecovery)
	return ActorManager.getCTNodeName(rActor) .. "|" .. sRecovery:lower();
end

--
-- Effects that a recovery can end
--

-- Everyone has a global effect, so no one can recover from it
local function isBearer(rActor, nodeEffect)
	return DB.getPath(DB.getChild(nodeEffect, "...")) == ActorManager.getCTNodeName(rActor);
end

local function hasRecovery(nodeEffect, sRecovery)
	for _,tCompData in ipairs(EffectIndexManager.getEffectCompsData(nodeEffect)) do
		if EffectQueryManager.isFollowOnCompData(tCompData) then
			return false;
		elseif (tCompData.type == EffectManagerGURPS4e.TAG_RECOVER) and isSame(buildRecovery(nodeEffect, tCompData), sRecovery) then
			return true;
		end
	end
	return false;
end

local function getEffectNodes(rActor, sRecovery, bActiveOnly)
	local tNodes = {};
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, EffectRecoveryManager.getName(sRecovery), bActiveOnly)) do
		if hasRecovery(nodeEffect, sRecovery) then
			table.insert(tNodes, nodeEffect);
		end
	end
	return tNodes;
end

function hasEffect(rActor, sRecovery)
	return #getEffectNodes(rActor, sRecovery, true) > 0;
end

function removeEffects(rActor, sRecovery)
	for _,nodeEffect in ipairs(getEffectNodes(rActor, sRecovery)) do
		EffectManager.removeEffectByNode(rActor, nodeEffect);
	end
end

function getDescriptors(rActor, sRecovery)
	local tNames = { EffectRecoveryManager.getName(sRecovery) };
	for _,nodeEffect in ipairs(getEffectNodes(rActor, sRecovery, true)) do
		for _,sName in ipairs(EffectQueryManagerGURPS4e.getEffectNames(DB.getValue(nodeEffect, "label", ""))) do
			table.insert(tNames, sName);
		end
	end
	EffectQueryManagerGURPS4e.addConditionAliases(tNames);

	local tDescriptors = { "recovery", tNames = tNames };
	for _,sName in ipairs(tNames) do
		if ActionCore.isCondition(sName:lower()) then
			table.insert(tDescriptors, sName);
		end
	end
	return tDescriptors;
end

--
-- Asking for rolls
--

local function lapseOldRolls(rActor)
	for _,nodePending in ipairs(InjuryRollPendingManager.getPendingNodes(rActor, ActionInjury.KIND_RECOVERY)) do
		local sRecovery = InjuryRollPendingManager.getRecovery(nodePending);
		if not _tNewRolls[getRollKey(rActor, sRecovery)] and InjuryRollPendingManager.isHeldForGM(nodePending) then
			local bPrivate = InjuryRollPendingManager.isPendingPrivate(nodePending);
			InjuryRollPendingManager.lapsePending(nodePending);
			RollPresentationManager.present("injury reminder", ActionInjury.announceLapsed, rActor, sRecovery, bPrivate);
		end
	end
end

local function removeUnneededRolls(rActor)
	for _,nodePending in ipairs(InjuryRollPendingManager.getPendingNodes(rActor, ActionInjury.KIND_RECOVERY)) do
		if ActionInjury.isDead(rActor) or not EffectRecoveryManager.hasEffect(rActor, InjuryRollPendingManager.getRecovery(nodePending)) then
			DB.deleteNode(nodePending);
		end
	end
end

function requestRolls(rActor, tParts)
	InjuryRollQueueManager.recoverLostRolls();
	if not ActionInjury.isCombatantInScope(rActor) then
		return;
	end
	removeUnneededRolls(rActor);
	lapseOldRolls(rActor);
	if ActionInjury.isDead(rActor) then
		return;
	end

	local tOrder, tRolls = {}, {};
	for _,tCompData in ipairs(tParts) do
		if isBearer(rActor, tCompData.node) then
			local sRecovery = buildRecovery(tCompData.node, tCompData);
			local sKey = getRollKey(rActor, sRecovery);
			if not tRolls[sKey] then
				tRolls[sKey] = { sRecovery = sRecovery, nMod = tCompData.mod, bPrivate = true };
				table.insert(tOrder, sKey);
			end
			tRolls[sKey].bPrivate = tRolls[sKey].bPrivate and EffectManager.isGMEffect(rActor, tCompData.node);
		end
	end
	for _,sKey in ipairs(tOrder) do
		_tNewRolls[sKey] = true;
		ActionInjury.request(rActor, ActionInjury.KIND_RECOVERY, tRolls[sKey].nMod, nil, nil, tRolls[sKey].bPrivate, tRolls[sKey].sRecovery);
	end
	InjuryRollQueueManager.startQueue(rActor);
end

function onTurnEnd()
	_tNewRolls, _tFailedRolls = {}, {};
end

function onEffectDeleted(nodeCT)
	local rActor = ActorManager.resolveActor(nodeCT);
	if rActor then
		removeUnneededRolls(rActor);
	end
end

--
-- Turns that wait for a roll
--

-- A SKIPTURN waits for the roll that its own effect asks for at the start of the turn
function isTurnUndecided(rActor, nodeEffect)
	if not isBearer(rActor, nodeEffect) or EffectOngoingManager.isTurnSkipped(nodeEffect) then
		return false;
	end
	local bActive = CombatManager.isActive(ActorManager.getCTNode(rActor));
	for _,tCompData in ipairs(EffectOngoingManager.getDueParts(rActor, nodeEffect, EffectSyntaxManager.TIMING_START)) do
		if (tCompData.type == EffectManagerGURPS4e.TAG_RECOVER) and
				not (bActive and _tFailedRolls[getRollKey(rActor, buildRecovery(nodeEffect, tCompData))]) then
			return ActionInjury.getCombatantMode(rActor, ActionInjury.KIND_RECOVERY) ~= nil and not ActionInjury.isDead(rActor);
		end
	end
	return false;
end

function onNotRecovered(rActor, sRecovery)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not CombatManager.isActive(nodeCT) or (getRollData(sRecovery).sTiming ~= EffectSyntaxManager.TIMING_START) or
			(#InjuryRollPendingManager.getPendingNodes(rActor, ActionInjury.KIND_RECOVERY, sRecovery) > 0) then
		return;
	end
	local bWaited = not CombatManager.isActorToSkipTurn(nodeCT);
	_tFailedRolls[getRollKey(rActor, sRecovery)] = true;
	if bWaited and CombatManager.isActorToSkipTurn(nodeCT) then
		CombatManager.nextActor();
	end
end
