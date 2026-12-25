--
-- Please see the license.html file included with this distribution for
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

local function isGlobalEffect(nodeEffect)
	return DB.getPath(DB.getParent(nodeEffect)) == CombatManager.CT_EFFECT_PARENT;
end

--
-- Start of a turn
--

local _tTurnLimits = { ["onceperturn"] = true, ["onceperround"] = true, ["twiceperround"] = true };

local function isTurnSkipped(nodeEffect)
	return (DB.getValue(nodeEffect, "isactive", 0) == 2) and not _tTurnLimits[EffectVarManager.getEffectVarFromNode(nodeEffect, "sApply", "")];
end

function applyOngoingEffects(rActor)
	if not Session.IsHost then
		return;
	end
	for _,nodeEffect in ipairs(getAppliedEffectNodes(rActor)) do
		local tAction = EffectOngoingManager.getTimingAction(rActor, nodeEffect, EffectSyntaxManager.TIMING_TURN);
		if tAction and isTurnSkipped(nodeEffect) then
			DB.setValue(nodeEffect, "isactive", "number", 1);
		else
			EffectOngoingManager.performAction(tAction);
		end
	end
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

function registerTimings()
	OOBManager.registerOOBMsgHandler(OOB_MSGTYPE_EFFECTPARTS, EffectOngoingManager.handleParts);
	GameManager.addEventFunction("onEffectExpire", EffectOngoingManager.onEffectExpire);

	-- Extends EffectManager.handleEffectAfter
	local fnEffectAfter = EffectManager.handleEffectAfter;
	EffectManager.handleEffectAfter = function(rActor, nodeEffect, ...)
		local tAction = EffectOngoingManager.getTimingAction(rActor, nodeEffect, EffectSyntaxManager.TIMING_EXPIRE);
		local bChanged = fnEffectAfter(rActor, nodeEffect, ...);
		if bChanged then
			EffectOngoingManager.performAction(tAction);
			EffectOngoingManager.applyTiming(rActor, nodeEffect, EffectSyntaxManager.TIMING_ADD);
		end
		return bChanged;
	end;
end

local function getDueParts(rActor, nodeEffect, sTiming, rTarget)
	local tParts = {};
	if not rActor or (DB.getValue(nodeEffect, "isactive", 0) == 0) then
		return tParts;
	end
	for _,tCompData in ipairs(EffectQueryManager.getActiveEffectCompsData(rActor, nodeEffect, { rTarget = rTarget })) do
		if (tCompData.sTiming == sTiming) and not tCompData.bUnresolved then
			table.insert(tParts, tCompData);
		end
	end
	return tParts;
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

function getTimingAction(rActor, nodeEffect, sTiming)
	return buildAction(rActor, nodeEffect, getDueParts(rActor, nodeEffect, sTiming));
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

local function sendParts(rActor, nodeEffect, tParts)
	if #tParts == 0 then
		return;
	elseif Session.IsHost then
		EffectOngoingManager.performAction(buildAction(rActor, nodeEffect, tParts));
		return;
	end
	local tText = {};
	for _,tCompData in ipairs(tParts) do
		table.insert(tText, tCompData.original);
	end
	Comm.deliverOOBMessage({ type = OOB_MSGTYPE_EFFECTPARTS, sActor = ActorManager.getCTNodeName(rActor), sEffect = DB.getPath(nodeEffect), sParts = table.concat(tText, ";") }, "");
end

function handleParts(msgOOB)
	local nodeEffect = DB.findNode(msgOOB.sEffect or "");
	if not nodeEffect then
		return;
	end
	local tUsed, tParts = EffectManager.parseEffect(msgOOB.sParts), {};
	for _,sPart in ipairs(EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))) do
		local tCompData = EffectManager.parseEffectCompSimple(sPart);
		if (tCompData.sTiming == EffectSyntaxManager.TIMING_USE) and StringManager.contains(tUsed, tCompData.original) then
			table.insert(tParts, tCompData);
		end
	end
	local nodeBearer = isGlobalEffect(nodeEffect) and CombatManager.getCTFromNode(msgOOB.sActor or "");
	EffectOngoingManager.performAction(buildAction(ActorManager.resolveActor(nodeBearer or DB.getChild(nodeEffect, "...")), nodeEffect, tParts));
end

local function isRollCounted(rActor, nodeEffect, tCompData, tRoll)
	if not tCompData.tGroups then
		local tUse = tRoll.tUses[nodeEffect];
		return (tUse ~= nil) and (tUse.tActors[ActorManager.getCTNodeName(rActor)] == true);
	end
	return tRoll.bSuccessRoll and (not EffectManager.isTargetedEffect(nodeEffect) or EffectManager.isEffectTarget(nodeEffect, tRoll.rOther)) and
			EffectSyntaxManager.matchGroups(tCompData.tGroups, tRoll.tDescriptorSet, tRoll.bSelf);
end

local function applyUses(rActor, tRoll)
	for _,nodeEffect in ipairs(rActor and getAppliedEffectNodes(rActor) or {}) do
		if DB.getValue(nodeEffect, "isactive", 0) == 1 then
			local tParts = {};
			for _,tCompData in ipairs(getDueParts(rActor, nodeEffect, EffectSyntaxManager.TIMING_USE, tRoll.rOther)) do
				if isRollCounted(rActor, nodeEffect, tCompData, tRoll) then
					table.insert(tParts, tCompData);
				end
			end
			sendParts(rActor, nodeEffect, tParts);
		end
	end
end

function applyRollUses(rSource, rTarget, tUses, tDescriptors, bSuccessRoll)
	local tDescriptorSet = EffectSyntaxManager.buildDescriptorSet(tDescriptors);
	for _,sWord in ipairs(EffectSyntaxManager.HURT_WORDS) do
		if tDescriptorSet.tKeywords[sWord] then
			return;
		end
	end
	local bSelf = ActorManager.isEqual(rSource, rTarget);
	applyUses(rSource, { rOther = rTarget, tUses = tUses, tDescriptorSet = tDescriptorSet, bSuccessRoll = bSuccessRoll, bSelf = bSelf });
	if not bSelf then
		applyUses(rTarget, { rOther = rSource, tUses = tUses });
	end
end

--
-- Paying costs, giving gains and taking damage
--

local function sendNotice(tAction, sRes, ...)
	EffectManager.message(string.format(Interface.getString(sRes), tAction.sName, ...), tAction.rActor, tAction.bSecret);
end

local function rollTotals(tAction, tParts, fnDone)
	local tPending = { tAction = tAction, tParts = tParts, fnDone = fnDone, nWaiting = 0 };
	for _,tPart in ipairs(tParts) do
		tPart.nTotal = tPart.mod;
		tPending.nWaiting = tPending.nWaiting + ((#tPart.dice > 0) and 1 or 0);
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
			EffectManagerGURPS4e.throwEffectDice(tAction.rActor, { dice = tPart.dice, original = tPart.sText }, tPart.mod, {
				sEffectRoll = EffectManagerGURPS4e.EFFECTDICE_PART,
				sPending = sPending,
				nPart = nPart,
				bPrivateResult = tAction.bSecret,
			});
		end
	end
end

local function storePartTotal(sPending, nPart, nTotal)
	local tPending = _tPendingTotals[sPending];
	if not tPending then
		return;
	end
	tPending.tParts[nPart].nTotal = nTotal;
	tPending.nWaiting = tPending.nWaiting - 1;
	if tPending.nWaiting <= 0 then
		_tPendingTotals[sPending] = nil;
		tPending.fnDone(tPending.tAction);
	end
end

local function openPool(tAction, tLedger, tPool)
	local sKey = tPool.sPool or tPool.sName:lower();
	for _,tEntry in ipairs(tLedger) do
		if (tEntry.sKey == sKey) and (tEntry.sPool == tPool.sPool) then
			return tEntry;
		end
	end
	local tEntry = { sKey = sKey, sPool = tPool.sPool, nLevel = 0, nMin = 0, nMax = 0 };
	local nLevel, nMax;
	if tPool.sPool then
		nLevel, nMax = InjuryManager.getPoolLevels(tAction.rActor, tPool.sPool);
	else
		tEntry.nodeResource = ResourceManager.getResource(tAction.rActor, tPool.sName);
		if tEntry.nodeResource then
			nLevel, tEntry.nMin, nMax = ResourceManager.getLevels(tEntry.nodeResource);
		end
	end
	if nLevel then
		tEntry.nLevel, tEntry.nMax, tEntry.bOverdraw = nLevel, nMax, (tPool.sPool ~= nil);
	else
		sendNotice(tAction, "effect_action_message_nopool", tPool.sPool or tPool.sName);
	end
	tEntry.nStart = tEntry.nLevel;
	table.insert(tLedger, tEntry);
	return tEntry;
end

local function takeCost(tAction, tLedger, tPart)
	local nLeft = math.max(0, tPart.nTotal);
	for nPool,tPool in ipairs(tPart.tPools) do
		if nLeft > 0 then
			local tEntry = openPool(tAction, tLedger, tPool);
			local nTaken = math.min(nLeft, math.max(0, tEntry.nLevel - tEntry.nMin));
			if tEntry.bOverdraw and (nPool == #tPart.tPools) then
				nTaken = nLeft;
			end
			tEntry.nLevel = tEntry.nLevel - nTaken;
			nLeft = nLeft - nTaken;
		end
	end
	return (nLeft == 0);
end

local function giveGain(tAction, tLedger, tPart)
	local nLeft = math.max(0, tPart.nTotal);
	for _,tPool in ipairs(tPart.tPools) do
		if nLeft > 0 then
			local tEntry = openPool(tAction, tLedger, tPool);
			local nGiven = math.min(nLeft, math.max(0, tEntry.nMax - tEntry.nLevel));
			tEntry.nLevel = tEntry.nLevel + nGiven;
			nLeft = nLeft - nGiven;
		end
	end
end

local function closeLedger(tAction, tLedger)
	for _,tEntry in ipairs(tLedger) do
		local nChange = tEntry.nLevel - tEntry.nStart;
		if nChange ~= 0 then
			if tEntry.nodeResource then
				DB.setValue(tEntry.nodeResource, "resource_level", "number", tEntry.nLevel);
				sendNotice(tAction, "effect_action_message_resource", DB.getValue(tEntry.nodeResource, "name", ""), tEntry.nStart, tEntry.nLevel);
			elseif nChange > 0 then
				InjuryManager.applyHealing(tAction.rActor, tEntry.sPool, nChange, tAction.sName, tAction.bSecret);
			else
				InjuryManager.applyPayment(tAction.rActor, tEntry.sPool, -nChange, tAction.sName, tAction.bSecret);
			end
		end
	end
end

local function giveGains(tAction)
	local tLedger = {};
	for _,tPart in ipairs(tAction.tGains) do
		giveGain(tAction, tLedger, tPart);
	end
	closeLedger(tAction, tLedger);
end

local function payCosts(tAction)
	local tLedger, tUnpaid = {}, {};
	for _,tPart in ipairs(tAction.tCosts) do
		if not takeCost(tAction, tLedger, tPart) then
			table.insert(tUnpaid, tPart.sText);
		end
	end
	if #tUnpaid > 0 then
		sendNotice(tAction, "effect_action_message_unpaid", table.concat(tUnpaid, "; "));
		return;
	end
	closeLedger(tAction, tLedger);
	rollTotals(tAction, tAction.tGains, giveGains);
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
		nMod = nMod or 0,
		sEffect = tCompData.original or "",
	};
	for k,v in pairs(tRoll or {}) do
		rRoll[k] = v;
	end
	rRoll.bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(nil, rTarget,
		rRoll.bPrivateResult or EffectManagerGURPS4e.isEffectCompSecret(tCompData));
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

	if rRoll.sEffectRoll == EffectManagerGURPS4e.EFFECTDICE_HIT then
		EffectManagerGURPS4e.storeHitEffectDice(rRoll.sDamageNode or "", rRoll.sEffectKey or "", nTotal);
	elseif rRoll.sEffectRoll == EffectManagerGURPS4e.EFFECTDICE_PART then
		storePartTotal(rRoll.sPending or "", tonumber(rRoll.nPart) or 0, nTotal);
	end
end

local function isEffectDicePending(sPending)
	local nSince = _tPendingEffectDice[sPending];
	if not nSince then
		return false;
	end
	if (os.time() - nSince) > EFFECTDICE_TIMEOUT then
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

function storeHitEffectDice(sDamagePath, sKey, nRoll)
	_tPendingEffectDice[sDamagePath .. "|" .. sKey] = nil;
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
		local sKey = EffectManagerGURPS4e.getEffectCompKey(tComp);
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
	local tPools = InjuryManager.getInjuryPools(DB.getValue(nodeDamage, "damagetype", ""));
	local bPrivateDice = bPrivateResult or ((tPools.HP or tPools.FP) and ActionsManagerGURPS4e.hideInjuryDetails(rTarget));
	for _,tComp in ipairs(tMissing) do
		local sKey = EffectManagerGURPS4e.getEffectCompKey(tComp);
		local sPending = sDamagePath .. "|" .. sKey;
		if not isEffectDicePending(sPending) and not getStoredEffectDice(nodeDamage, sKey) then
			_tPendingEffectDice[sPending] = os.time();
			EffectManagerGURPS4e.throwEffectDice(rTarget, tComp, 0, {
				sEffectRoll = EffectManagerGURPS4e.EFFECTDICE_HIT,
				sDamageNode = sDamagePath,
				sEffectKey = sKey,
				bPrivateResult = bPrivateDice,
			});
		end
	end
end
