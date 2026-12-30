--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

--
-- Effects that apply to a combatant
--

local function getAppliedEffectNodes(rActor)
	local tNodes = {};
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		table.insert(tNodes, nodeEffect);
	end
	for _,tEffectData in ipairs(CombatManager.getGlobalEffectsData()) do
		table.insert(tNodes, tEffectData.node);
	end
	return tNodes;
end

local function buildAction(rActor, nodeEffect, tParts)
	if not rActor or (#tParts == 0) then
		return nil;
	end
	local tAction = {
		rActor = rActor,
		sName = EffectManager.parseEffect(EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", ""))[1] or "",
		bSecret = EffectManager.isGMEffect(rActor, nodeEffect),
		tCosts = {}, tGains = {}, tHits = {},
	};
	for _,tCompData in ipairs(tParts) do
		if tCompData.type == EffectManagerGURPS4e.TAG_TAKE_DAMAGE then
			for _,sDamage in ipairs(tCompData.tHits) do
				table.insert(tAction.tHits, sDamage);
			end
		else
			table.insert((tCompData.type == EffectManagerGURPS4e.TAG_COST) and tAction.tCosts or tAction.tGains,
				{ sText = tCompData.original, dice = tCompData.dice, mod = tCompData.mod, tPools = tCompData.tPools });
		end
	end
	return tAction;
end

--
-- Start and end of a turn
--

local _tTurnLimits = { ["onceperturn"] = true, ["onceperround"] = true, ["twiceperround"] = true };

local function isUsedUp(nodeEffect)
	return (DB.getValue(nodeEffect, "isactive", 0) == 2) and (_tTurnLimits[EffectVarManager.getEffectVarFromNode(nodeEffect, "sApply", "")] == true);
end

local function hasTiming(tEffectData, sTiming)
	for _,tCompData in ipairs(EffectManager.parseEffectComps(tEffectData)) do
		if EffectQueryManager.isFollowOnCompData(tCompData) then
			return false;
		elseif tCompData.sTiming == sTiming then
			return true;
		end
	end
	return false;
end

local function getLastTurnTiming(nodeEffect)
	local tEffectData = EffectIndexManager.getEffectData(nodeEffect);
	if hasTiming(tEffectData, EffectSyntaxManager.TIMING_END) then
		return EffectSyntaxManager.TIMING_END;
	end
	return hasTiming(tEffectData, EffectSyntaxManager.TIMING_START) and EffectSyntaxManager.TIMING_START or nil;
end

-- An effect that acts at the start or the end of a turn stays skipped until the last of its parts there is due
function isTurnSkipped(nodeEffect)
	return (DB.getValue(nodeEffect, "isactive", 0) == 2) and not isUsedUp(nodeEffect) and (getLastTurnTiming(nodeEffect) ~= nil);
end

function applyTurnEffects(rActor, sTiming)
	if not Session.IsHost then
		return;
	end
	local tRecoveries = {};
	for _,nodeEffect in ipairs(getAppliedEffectNodes(rActor)) do
		if EffectOngoingManager.isTurnSkipped(nodeEffect) then
			if getLastTurnTiming(nodeEffect) == sTiming then
				DB.setValue(nodeEffect, "isactive", "number", 1);
			end
		else
			local tActions = {};
			for _,tCompData in ipairs(EffectOngoingManager.getDueParts(rActor, nodeEffect, sTiming)) do
				table.insert((tCompData.type == EffectManagerGURPS4e.TAG_RECOVER) and tRecoveries or tActions, tCompData);
			end
			EffectOngoingManager.performAction(buildAction(rActor, nodeEffect, tActions));
		end
	end
	EffectRecoveryManager.requestRolls(rActor, tRecoveries);
end

function isEffectCompSecret(tCompData)
	local nodeEffect = tCompData and tCompData.node;
	if not nodeEffect then
		return false;
	end
	return EffectManager.isGMEffect(DB.getChild(nodeEffect, "..."), nodeEffect);
end

--
-- Parts that act by themselves
--

local OOB_MSGTYPE_EFFECTPARTS = "gurpseffectparts";

local _tPendingTotals = {};
local _nLastPending = 0;

local function getEffectAfter(nodeEffect)
	local tParts = nil;
	for _,tCompData in ipairs(EffectIndexManager.getEffectCompsData(nodeEffect)) do
		if tParts then
			table.insert(tParts, tCompData.original);
		elseif (tCompData.type == "AFTER") or (tCompData.original == "AFTER") then
			tParts = {};
		end
	end
	return EffectManager.rebuildParsedEffect(tParts or {});
end

local function isEffectAfterRefused(rActor, nodeEffect, tData)
	local rEffect = { sName = getEffectAfter(nodeEffect), sSource = EffectVarManager.getEffectVarFromNode(nodeEffect, "sSource", "") };
	local bImmune, nodeImmunity = EffectQueryManagerGURPS4e.isImmuneToEffect(rActor, rEffect, nodeEffect);
	if not bImmune then
		return false;
	end
	if not (tData and tData.bSkipAnnounce) then
		EffectNoticeManager.announceStatus(rActor, rEffect.sName, "effect_status_targetimmune",
			EffectManager.isGMEffect(rActor, nodeEffect) or EffectManager.isGMEffect(rActor, nodeImmunity));
	end
	return true;
end

function registerTimings()
	OOBManager.registerOOBMsgHandler(OOB_MSGTYPE_EFFECTPARTS, EffectOngoingManager.handleParts);
	GameManager.addEventFunction("onEffectExpire", EffectOngoingManager.onEffectExpire);

	-- Extends EffectManager.handleEffectAfter
	local fnEffectAfter = EffectManager.handleEffectAfter;
	EffectManager.handleEffectAfter = function(rActor, nodeEffect, tData)
		if isEffectAfterRefused(rActor, nodeEffect, tData) then
			return false;
		end
		local sOldEffect = EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "");
		local tAction = EffectOngoingManager.getTimingAction(rActor, nodeEffect, EffectSyntaxManager.TIMING_EXPIRE);
		local bUsedUp = isUsedUp(nodeEffect);
		local bChanged = fnEffectAfter(rActor, nodeEffect, { bSkipAnnounce = true });
		if bChanged then
			if bUsedUp then
				DB.setValue(nodeEffect, "isactive", "number", 1);
			end
			EffectManagerGURPS4e.replaceGroupedEffects(rActor, nodeEffect);
			if not (tData and tData.bSkipAnnounce) then
				EffectNoticeManager.announceChanged(rActor, nodeEffect, sOldEffect);
			end
			EffectOngoingManager.performAction(tAction);
			EffectOngoingManager.applyTiming(rActor, nodeEffect, EffectSyntaxManager.TIMING_ADD);
		end
		return bChanged;
	end;

	-- Extends EffectManager.applyFollowOnExpiration
	local fnFollowOnExpiration = EffectManager.applyFollowOnExpiration;
	EffectManager.applyFollowOnExpiration = function(rActor, nodeEffect, tCompData)
		fnFollowOnExpiration(rActor, nodeEffect, tCompData);
		if rActor and not StringManager.startsWith(tCompData.sRemainder, "inherit") then
			EffectVarManager.setEffectVarToNode(nodeEffect, "sInitSource", "target");
		end
	end;
end

-- Most effects have no such part, so their conditions need no check
function getDueParts(rActor, nodeEffect, sTiming, rTarget)
	local tParts = {};
	local tEffectData = EffectIndexManager.getEffectData(nodeEffect);
	if not rActor or not hasTiming(tEffectData, sTiming) or (DB.getValue(nodeEffect, "isactive", 0) == 0) then
		return tParts;
	end
	local tCheckData = { rActor = rActor, rTarget = rTarget };
	for _,tCompData in ipairs(EffectQueryManager.getActiveEffectCompsData(rActor, nodeEffect, tCheckData)) do
		if (tCompData.sTiming == sTiming) and not tCompData.bUnresolved and
				EffectQueryManagerGURPS4e.checkPartCondition(tCompData, tEffectData, tCheckData) then
			table.insert(tParts, tCompData);
		end
	end
	return tParts;
end

function getTimingAction(rActor, nodeEffect, sTiming)
	return buildAction(rActor, nodeEffect, EffectOngoingManager.getDueParts(rActor, nodeEffect, sTiming));
end

function applyTiming(rActor, nodeEffect, sTiming)
	EffectOngoingManager.performAction(EffectOngoingManager.getTimingAction(rActor, nodeEffect, sTiming));
end

function onEffectExpire(rActor, nodeEffect)
	EffectOngoingManager.applyTiming(rActor, nodeEffect, EffectSyntaxManager.TIMING_EXPIRE);
end

--
-- Each time an effect is used
--

local function sendParts(rSource, rTarget, rActor, nodeEffect, tParts)
	if Session.IsHost then
		EffectOngoingManager.performAction(buildAction(rActor, nodeEffect, tParts));
		return;
	end
	local tText = {};
	for _,tCompData in ipairs(tParts) do
		table.insert(tText, tCompData.original);
	end
	RequestManager.sendApplication(rSource, rTarget, {
		type = OOB_MSGTYPE_EFFECTPARTS, sActor = ActorManager.getCTNodeName(rActor),
		sEffect = DB.getPath(nodeEffect), sParts = table.concat(tText, ";"),
	});
end

function handleParts(msgOOB)
	local rSource, rTarget = RequestManager.acceptApplication(msgOOB);
	if not rSource or type(msgOOB.sEffect) ~= "string" or type(msgOOB.sParts) ~= "string" then
		return;
	end
	local rActor, rOther = rSource, rTarget;
	if ActorManager.getCTNodeName(rSource) ~= msgOOB.sActor then
		rActor, rOther = rTarget, rSource;
	end
	if not rActor or ActorManager.getCTNodeName(rActor) ~= msgOOB.sActor then
		return;
	end
	local nodeEffect;
	for _,node in ipairs(getAppliedEffectNodes(rActor)) do
		if DB.getPath(node) == msgOOB.sEffect then
			nodeEffect = node;
			break;
		end
	end
	if not nodeEffect or DB.getValue(nodeEffect, "isactive", 0) ~= 1 then
		return;
	end
	local tUsed, tParts = EffectManager.parseEffect(msgOOB.sParts), {};
	for _,tCompData in ipairs(EffectOngoingManager.getDueParts(rActor, nodeEffect, EffectSyntaxManager.TIMING_USE, rOther)) do
		if StringManager.contains(tUsed, tCompData.original) then
			table.insert(tParts, tCompData);
		end
	end
	EffectOngoingManager.performAction(buildAction(rActor, nodeEffect, tParts));
end

local function isRollCounted(rActor, nodeEffect, tCompData, tRoll)
	if not tCompData.tGroups then
		local tUse = tRoll.tUses[nodeEffect];
		return (tUse ~= nil) and (tUse.tActors[ActorManager.getCTNodeName(rActor)] == true);
	end
	return tRoll.bSuccessRoll and (not EffectManager.isTargetedEffect(nodeEffect) or EffectManager.isEffectTarget(nodeEffect, tRoll.rOther)) and
			EffectSyntaxManager.matchGroups(tCompData.tGroups, tRoll.tDescriptorSet, tRoll.bSelf);
end

local function collectUses(tCharges, rActor, tRoll)
	for _,nodeEffect in ipairs(rActor and getAppliedEffectNodes(rActor) or {}) do
		local tParts, tCounted = {}, {};
		for _,tCompData in ipairs(EffectOngoingManager.getDueParts(rActor, nodeEffect, EffectSyntaxManager.TIMING_USE, tRoll.rOther)) do
			if not EffectUseManager.isHeld(nodeEffect, tCompData.kComp) and isRollCounted(rActor, nodeEffect, tCompData, tRoll) then
				table.insert(tParts, tCompData);
				if tCompData.tGroups then
					table.insert(tCounted, tCompData.kComp);
				end
			end
		end
		EffectQueryManagerGURPS4e.recordEffectUse(tRoll.tUses, rActor, nodeEffect, tCounted);
		if #tParts > 0 and DB.getValue(nodeEffect, "isactive", 0) == 1 then
			table.insert(tCharges, { rActor = rActor, nodeEffect = nodeEffect, tParts = tParts });
		end
	end
end

function getRollCharges(rSource, rTarget, tUses, tDescriptors, bSuccessRoll)
	local tCharges = {};
	local tDescriptorSet = EffectSyntaxManager.buildDescriptorSet(tDescriptors);
	for _,sWord in ipairs(EffectSyntaxManager.HURT_WORDS) do
		if tDescriptorSet.tKeywords[sWord] then
			return tCharges;
		end
	end
	local bSelf = ActorManager.isEqual(rSource, rTarget);
	collectUses(tCharges, rSource, { rOther = rTarget, tUses = tUses, tDescriptorSet = tDescriptorSet, bSuccessRoll = bSuccessRoll, bSelf = bSelf });
	if not bSelf then
		collectUses(tCharges, rTarget, { rOther = rSource, tUses = tUses });
	end
	return tCharges;
end

function applyRollCharges(rSource, rTarget, tCharges, tEffects)
	for _,tCharge in ipairs(tCharges) do
		if not tEffects or tEffects[tCharge.nodeEffect] then
			sendParts(rSource, rTarget, tCharge.rActor, tCharge.nodeEffect, tCharge.tParts);
		end
	end
end

--
-- Paying costs, giving gains and taking damage
--

local function rollTotals(tAction, tParts, fnDone)
	local tPending = { tAction = tAction, tParts = tParts, fnDone = fnDone, nWaiting = 0 };
	for _,tPart in ipairs(tParts) do
		if #tPart.dice > 0 then
			tPending.nWaiting = tPending.nWaiting + 1;
		else
			tPart.nTotal = tPart.mod;
		end
	end
	if tPending.nWaiting == 0 then
		fnDone(tAction);
		return;
	end
	_nLastPending = _nLastPending + 1;
	local sPending = tostring(_nLastPending);
	_tPendingTotals[sPending] = tPending;
	for nPart,tPart in ipairs(tParts) do
		if #tPart.dice > 0 then
			EffectOngoingManager.throwEffectDice(tAction.rActor, { dice = tPart.dice, original = tPart.sText }, tPart.mod, {
				sPending = sPending,
				nPart = nPart,
				bPrivateResult = tAction.bSecret,
			});
		end
	end
end

local function storePartTotal(sPending, nPart, nTotal)
	local tPending = _tPendingTotals[sPending];
	local tPart = tPending and tPending.tParts[nPart];
	if not tPart or tPart.nTotal ~= nil then
		return;
	end
	tPart.nTotal = nTotal;
	tPending.nWaiting = tPending.nWaiting - 1;
	if tPending.nWaiting <= 0 then
		_tPendingTotals[sPending] = nil;
		tPending.fnDone(tPending.tAction);
	end
end

local function getPayment(tAction, tParts)
	return { rActor = tAction.rActor, sName = tAction.sName, bPrivate = tAction.bSecret, tParts = tParts };
end

-- The dead regain nothing (B419)
local function giveGains(tAction)
	if not ActionInjury.isDead(tAction.rActor) then
		PoolManager.give(getPayment(tAction, tAction.tGains));
	end
end

local function payCosts(tAction)
	if PoolManager.pay(getPayment(tAction, tAction.tCosts)) then
		rollTotals(tAction, tAction.tGains, giveGains);
	end
end

function performAction(tAction)
	if not tAction or not Session.IsHost then
		return;
	end
	rollTotals(tAction, tAction.tCosts, payCosts);
	for _,sDamage in ipairs(tAction.tHits) do
		ActionDamage.performOngoingRoll(tAction.rActor, sDamage, tAction.sName, tAction.bSecret);
	end
end

--
-- Effect dice
--
local EFFECTDICE_TIMEOUT = 60;
local _tPendingEffectDice = {};

function getEffectCompKey(tComp)
	return string.format("%s|%d|%s", tComp.node and DB.getPath(tComp.node) or "", tComp.kComp or 0, tComp.original or "");
end

function throwEffectDice(rTarget, tCompData, nMod, tRoll)
	local rRoll = {
		sType = "effectdice",
		sDesc = "[EFFECT]",
		aDice = {},
		nMod = nMod,
		sEffect = tCompData.original or "",
	};
	for k,v in pairs(tRoll) do
		rRoll[k] = v;
	end
	rRoll.bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(nil, rTarget,
		rRoll.bPrivateResult or EffectOngoingManager.isEffectCompSecret(tCompData));
	rRoll.bSecret = rRoll.bPrivateResult or rRoll.bSecret;
	DiceRollManager.addRollEffectDice(nil, rRoll, tCompData.dice, {});
	ActionsManager.actionDirect(nil, "effectdice", { rRoll }, rTarget);
end

local function outputEffectDiceMessage(rTarget, rRoll, bPrivateResult)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(nil, rRoll);
	rMessage.sender = rTarget and ActorManager.resolveDisplayName(rTarget);
	if bPrivateResult then
		rMessage.secret = true;
	end
	rMessage.text = string.format(Interface.getString("effectdice_message"), rRoll.sEffect or "");
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function onEffectDiceRoll(_, rTarget, rRoll)
	local nTotal = tonumber(rRoll.nTotal) or 0;
	local bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(nil, rTarget, rRoll.bPrivateResult);
	RollPresentationManager.present("effect dice", outputEffectDiceMessage, rTarget, rRoll, bPrivateResult);

	if rRoll.sPending then
		storePartTotal(rRoll.sPending, tonumber(rRoll.nPart) or 0, nTotal);
	else
		EffectOngoingManager.storeHitEffectDice(rRoll.sDamageNode or "", rRoll.sEffectKey or "", nTotal, rRoll.sEffectAttempt);
	end
end

local function isEffectDicePending(sPending)
	local tAttempt = _tPendingEffectDice[sPending];
	if not tAttempt then
		return false;
	end
	if (os.time() - tAttempt.nAt) > EFFECTDICE_TIMEOUT then
		_tPendingEffectDice[sPending] = nil;
		return false;
	end
	return true;
end

local function getStoredEffectDice(nodeDamage, sKey)
	for _,nodeRoll in ipairs(DB.getChildList(nodeDamage, "effectdice")) do
		if DB.getValue(nodeRoll, "key", "") == sKey then
			return DB.getValue(nodeRoll, "roll", 0);
		end
	end
	return nil;
end

function storeHitEffectDice(sDamagePath, sKey, nRoll, sAttempt)
	local sPending = sDamagePath .. "|" .. sKey;
	local tAttempt = _tPendingEffectDice[sPending];
	if not tAttempt or tAttempt.sId ~= sAttempt then
		return;
	end
	_tPendingEffectDice[sPending] = nil;
	local nodeDamage = (sDamagePath ~= "") and DB.findNode(sDamagePath) or nil;
	if not nodeDamage or getStoredEffectDice(nodeDamage, sKey) then
		return;
	end
	local nodeRoll = DB.createChild(DB.createChild(nodeDamage, "effectdice"));
	DB.setValue(nodeRoll, "roll", "number", nRoll);
	DB.setValue(nodeRoll, "key", "string", sKey);
end

function getHitEffectDiceTotal(nodeDamage, tDiceComps)
	if not nodeDamage then
		return 0;
	end
	local nTotal = 0;
	local tMissing;
	for _,tComp in ipairs(tDiceComps or {}) do
		local sKey = EffectOngoingManager.getEffectCompKey(tComp);
		local nRoll = getStoredEffectDice(nodeDamage, sKey);
		if nRoll then
			nTotal = nTotal + nRoll;
		else
			tMissing = tMissing or {};
			table.insert(tMissing, tComp);
		end
	end
	return nTotal, tMissing;
end

function requestHitEffectDice(nodeDamage, rTarget, tMissing)
	if not nodeDamage or not tMissing then
		return;
	end
	local sDamagePath = DB.getPath(nodeDamage);
	local bPrivateResult = InjuryManager.isDamageEntryPrivate(nodeDamage, rTarget);
	local bPrivateDice = bPrivateResult or (InjuryManager.canCauseInjury(DB.getValue(nodeDamage, "damagetype", "")) and ActionsManagerGURPS4e.hideInjuryDetails(rTarget));
	for _,tComp in ipairs(tMissing) do
		local sKey = EffectOngoingManager.getEffectCompKey(tComp);
		local sPending = sDamagePath .. "|" .. sKey;
		if not isEffectDicePending(sPending) and not getStoredEffectDice(nodeDamage, sKey) then
			local sAttempt = RequestManager.nextId();
			_tPendingEffectDice[sPending] = { nAt = os.time(), sId = sAttempt };
			EffectOngoingManager.throwEffectDice(rTarget, tComp, 0, {
				sDamageNode = sDamagePath,
				sEffectKey = sKey,
				sEffectAttempt = sAttempt,
				bPrivateResult = bPrivateDice,
			});
		end
	end
end
