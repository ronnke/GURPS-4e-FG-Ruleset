--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

-- A recovery is named by effect text, such as "Nauseated; RECOVER: HT-2 on end".
-- Effects that share it share one roll.

-- Rolls asked for since the last turn ended
local _tNewRolls = {};
-- Whether a failed roll is passing the turn, which leaves the bearer's other rolls
local _bPassing = false;
-- Whether failed rolls have already started a round since someone last moved the tracker on
local _bRoundStarted = false;
-- Rolls that wait until the effects that run out at the same moment are gone
local _tDueRolls = {};

function onInit()
	if Session.IsHost then
		CombatManager.setCustomTurnEnd(EffectRecoveryManager.onTurnEnd);
		CombatManager.setCustomInitChange(EffectRecoveryManager.onInitChange);
		CombatManager.setCustomCombatReset(EffectRecoveryManager.onTurnEnd);
		CombatManager.setCustomDeleteCombatantEffectHandler(EffectRecoveryManager.onEffectDeleted);
		CombatManager.addCombatantFieldChangeHandler("active", "onUpdate", EffectRecoveryManager.onActiveChanged);
		for _,sField in ipairs({ "label", "isactive" }) do
			CombatManager.addAllCombatantEffectFieldChangeHandler(sField, "onUpdate", EffectRecoveryManager.onEffectFieldChanged);
		end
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

-- A roll that can end only GM-only effects stays with the GM
function isPrivate(rActor, sRecovery)
	local tNodes = getEffectNodes(rActor, sRecovery);
	for _,nodeEffect in ipairs(tNodes) do
		if not EffectManager.isGMEffect(rActor, nodeEffect) then
			return false;
		end
	end
	return #tNodes > 0;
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

local function isRollPossible(rActor)
	return ActionInjury.getCombatantMode(rActor, ActionInjury.KIND_RECOVERY) ~= nil and not ActionInjury.isDead(rActor);
end

local function lapseOldRolls(rActor)
	for _,nodePending in ipairs(InjuryRollPendingManager.getPendingNodes(rActor, ActionInjury.KIND_RECOVERY)) do
		local sRecovery = InjuryRollPendingManager.getRecovery(nodePending);
		if not _tNewRolls[getRollKey(rActor, sRecovery)] and InjuryRollPendingManager.isHeldForGM(nodePending) then
			local bPrivate = InjuryRollPendingManager.isPendingPrivate(nodePending) or EffectRecoveryManager.isPrivate(rActor, sRecovery);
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
	removeUnneededRolls(rActor);
	lapseOldRolls(rActor);

	local tKeys = {};
	for _,tCompData in ipairs(tParts) do
		if isBearer(rActor, tCompData.node) then
			local sRecovery = buildRecovery(tCompData.node, tCompData);
			local sKey = getRollKey(rActor, sRecovery);
			if not tKeys[sKey] then
				tKeys[sKey] = true;
				table.insert(_tDueRolls, { rActor = rActor, sRecovery = sRecovery, nMod = tCompData.mod });
			end
		end
	end
end

-- CoreRPG has already removed the effects that ran out
function onInitChange()
	local tDueRolls = _tDueRolls;
	_tDueRolls = {};
	for _,tRoll in ipairs(tDueRolls) do
		if isRollPossible(tRoll.rActor) and EffectRecoveryManager.hasEffect(tRoll.rActor, tRoll.sRecovery) then
			_tNewRolls[getRollKey(tRoll.rActor, tRoll.sRecovery)] = true;
			InjuryRollPendingManager.lapseRecovery(tRoll.rActor, tRoll.sRecovery);
			ActionInjury.request(tRoll.rActor, ActionInjury.KIND_RECOVERY, tRoll.nMod, nil, nil, nil, tRoll.sRecovery);
			InjuryRollQueueManager.startQueue(tRoll.rActor);
		end
	end
end

function onActiveChanged()
	if not _bPassing then
		_bRoundStarted = false;
	end
end

function onTurnEnd()
	if not _bPassing then
		_tNewRolls = {};
	end
end

function onEffectDeleted(nodeCT)
	local rActor = ActorManager.resolveActor(nodeCT);
	if rActor then
		removeUnneededRolls(rActor);
	end
end

function onEffectFieldChanged(nodeField)
	EffectIndexManager.clearEffectData(DB.getParent(nodeField));
	EffectRecoveryManager.onEffectDeleted(DB.getChild(nodeField, "...."));
end

--
-- Turns that wait for a roll
--

local function isRollOpen(rActor, sRecovery)
	return (#InjuryRollPendingManager.getPendingNodes(rActor, ActionInjury.KIND_RECOVERY, sRecovery) > 0) or
			InjuryRollQueueManager.isRolling(rActor, sRecovery);
end

-- Whether the effect runs out as the tracker reaches its bearer, so that no roll can decide the turn
local function endsAsTurnStarts(rActor, nodeEffect)
	if (EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "") ~= EffectManagerGURPS4e.EXPIRATION_DECSTART) or
			(EffectVarManager.getEffectVarFromNode(nodeEffect, "nDuration", 0) ~= 1) then
		return false;
	end
	local nInit = EffectVarManager.getEffectVarFromNode(nodeEffect, "nInit", 0);
	local nodeActive = CombatManager.getActiveCT();
	return (nInit > (nodeActive and DB.getValue(nodeActive, "initresult", 0) or -1)) and
			(nInit <= DB.getValue(ActorManager.getCTNode(rActor), "initresult", 0));
end

-- A SKIPTURN waits for the roll that its own effect asks for at the start of the turn
function isTurnUndecided(rActor, nodeEffect)
	if not isBearer(rActor, nodeEffect) or endsAsTurnStarts(rActor, nodeEffect) then
		return false;
	end
	local bActive = CombatManager.isActive(ActorManager.getCTNode(rActor));
	for _,tCompData in ipairs(EffectOngoingManager.getDueParts(rActor, nodeEffect, EffectSyntaxManager.TIMING_START)) do
		if (tCompData.type == EffectManagerGURPS4e.TAG_RECOVER) and
				(not bActive or isRollOpen(rActor, buildRecovery(nodeEffect, tCompData))) then
			return isRollPossible(rActor);
		end
	end
	return false;
end

-- Only the effects of this roll count, whatever else skips the turn by now. They do not skip it while another of their rolls is open.
local function useSkipTurn(rActor, sRecovery)
	local bSkipped = false;
	for _,tCompData in ipairs(EffectQueryManager.getCompsDataByText(rActor, EffectManagerGURPS4e.TAG_SKIP_TURN, { bIgnoreExpire = true })) do
		if hasRecovery(tCompData.node, sRecovery) then
			EffectManager.applyEffectExpiration(tCompData.node, tCompData.kComp);
			bSkipped = true;
		end
	end
	return bSkipped;
end

function onNotRecovered(rActor, sRecovery)
	if CombatManager.isActive(ActorManager.getCTNode(rActor)) and (getRollData(sRecovery).sTiming == EffectSyntaxManager.TIMING_START) and
			useSkipTurn(rActor, sRecovery) then
		local nRound = DB.getValue(CombatManager.CT_ROUND, 0);
		_bPassing = true;
		CombatManager.nextActor(nil, _bRoundStarted);
		_bPassing = false;
		_bRoundStarted = _bRoundStarted or (DB.getValue(CombatManager.CT_ROUND, 0) ~= nRound);
	end
end
