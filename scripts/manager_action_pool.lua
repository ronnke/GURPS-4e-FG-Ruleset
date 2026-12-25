--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_APPLYPOOL = "applypool";

TYPE_COST = "cost";
TYPE_GAIN = "gain";
TYPE_HEAL = "heal";

function onInit()
	OOBManager.registerOOBMsgHandler(ActionPool.OOB_MSGTYPE_APPLYPOOL, ActionPool.handleApply);

	ActionsManager.registerResultHandler(ActionPool.TYPE_COST, ActionPool.onRoll);
	ActionsManager.registerResultHandler(ActionPool.TYPE_GAIN, ActionPool.onRoll);
	ActionsManager.registerResultHandler(ActionPool.TYPE_HEAL, ActionPool.onHealRoll);
end

function isPoolType(sType)
	return (sType == ActionPool.TYPE_COST) or (sType == ActionPool.TYPE_GAIN) or (sType == ActionPool.TYPE_HEAL);
end

--
-- Reading the text
--

local _tHealWords = { ["hp"] = "hp", ["fp"] = "fp", ["fat"] = "fp" };

local function readText(sType, sText)
	local sTag = (sType == ActionPool.TYPE_COST) and EffectManagerGURPS4e.TAG_COST or EffectManagerGURPS4e.TAG_GAIN;
	local tCompData = EffectManager.parseEffectCompSimple(string.format("%s: %s", sTag, StringManager.trim(sText or "")));
	if tCompData.sError then
		return nil, tCompData.sError;
	elseif tCompData.tCondition then
		return nil, Interface.getString("pool_error_condition");
	elseif tCompData.sTiming ~= EffectSyntaxManager.TIMING_ADD then
		return nil, Interface.getString("pool_error_timing");
	elseif tCompData.bUnresolved then
		return nil, Interface.getString("pool_error_brackets");
	end
	return tCompData;
end

local function getHealText(sHeal)
	local sPool = "hp";
	local tAmount = {};
	for _,sWord in ipairs(StringManager.split(sHeal or "", " ", true)) do
		local sWordPool = _tHealWords[sWord:lower()];
		if sWordPool then
			sPool = sWordPool;
		else
			table.insert(tAmount, sWord);
		end
	end
	return string.format("%s %s", table.concat(tAmount), sPool);
end

function readStep(sType, sText)
	local tCompData, sError = readText(sType, sText);
	if not tCompData and (sType == ActionPool.TYPE_HEAL) then
		tCompData = readText(sType, getHealText(sText));
	end
	return tCompData, sError;
end

function addPool(sType, sText, sPool)
	sText = StringManager.trim(sText or "");
	if sText == "" then
		sText = "1";
	end
	local sFirst = string.format("%s %s", sText, sPool);
	if ActionPool.readStep(sType, sFirst) then
		return sFirst;
	end
	return string.format("%s then %s", sText, sPool);
end

--
-- Rolls
--

function getRoll(sType, sWeapon, sMode, sText)
	local tCompData, sError = ActionPool.readStep(sType, sText);
	if not tCompData then
		return nil, sError;
	end
	local bCost = (sType == ActionPool.TYPE_COST);
	local rRoll = {
		sType = bCost and ActionPool.TYPE_COST or ActionPool.TYPE_GAIN,
		sDesc = bCost and "[COST]" or "[GAIN]",
		aDice = {},
		nMod = tCompData.mod,
		sWeapon = sWeapon,
		sMode = sMode,
		sAmount = tCompData.sAmount,
		sPools = tCompData.sWhat,
	};
	if bCost then
		for _,sDie in ipairs(tCompData.dice) do
			table.insert(rRoll.aDice, sDie);
		end
	else
		DiceRollManager.addRollHealDice(nil, rRoll, tCompData.dice, {});
	end
	return rRoll;
end

function performRoll(draginfo, rActor, sType, sWeapon, sMode, sText)
	local rRoll, sError = ActionPool.getRoll(sType, sWeapon, sMode, sText);
	if not rRoll then
		ChatManager.SystemMessage(string.format("%s: %s", ActionsManagerGURPS4e.getWeaponLabel(sWeapon, sMode), sError));
		return;
	end
	ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
end

--
-- Results
--

function getTotal(rRoll)
	return math.max(math.floor(ActionsManagerGURPS4e.total(rRoll)), 0);
end

local function outputPoolMessage(rSource, rTarget, rRoll, nTotal)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	rMessage.text = string.format("%s%s\n%s: %s %s",
		ActionsManagerGURPS4e.getTargetPrefix(rTarget, rMessage.secret),
		rMessage.text,
		ActionsManagerGURPS4e.getRollLabel(rRoll),
		rRoll.sAmount or "",
		rRoll.sPools or ""
	);
	if nTotal <= 0 then
		rMessage.text = rMessage.text .. "\n" .. Interface.getString("pool_message_none_" .. rRoll.sType);
	end
	rMessage.diemodifier = nTotal - Utility.getDiceTotal(rRoll.aDice);
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function onRoll(rSource, rTarget, rRoll)
	rTarget = ActionsManagerGURPS4e.getTowerTarget(rSource, rTarget, rRoll);
	if not AbilitySequenceManager.acceptResult(rSource, rTarget, rRoll) then
		return;
	end
	local nTotal = ActionPool.getTotal(rRoll);
	RollPresentationManager.present("pool", outputPoolMessage, rSource, rTarget, rRoll, nTotal);
	if rRoll.sGurpsStep then
		local bPaid = ActionPool.apply(rSource, rTarget, rRoll.sType, nTotal, rRoll.sPools, ActionsManagerGURPS4e.getRollLabel(rRoll),
			ActionsManagerGURPS4e.isRollSecret(rRoll));
		if rRoll.sType == ActionPool.TYPE_COST then
			AbilitySequenceManager.recordPayment(rSource, rRoll.sGurpsStep, bPaid);
		end
	elseif nTotal > 0 then
		ActionPool.notifyApply(rSource, rTarget, rRoll, nTotal);
	end
end

function onHealRoll(rSource, rTarget, rRoll)
	rRoll.sType, rRoll.sDesc = ActionPool.TYPE_GAIN, "[GAIN]";
	rRoll.sAmount, rRoll.sPools = rRoll.sHeal, rRoll.sPool;
	ActionPool.onRoll(rSource, rTarget, rRoll);
end

--
-- Changing the pools
--

function notifyApply(rSource, rTarget, rRoll, nTotal)
	if not rTarget then
		return;
	end
	Comm.deliverOOBMessage({
		type = ActionPool.OOB_MSGTYPE_APPLYPOOL,
		sSourceNode = ActorManager.getCreatureNodeName(rSource),
		sTargetNode = ActorManager.getCreatureNodeName(rTarget),
		sKind = rRoll.sType,
		nTotal = tostring(nTotal),
		sPools = rRoll.sPools,
		sLabel = ActionsManagerGURPS4e.getRollLabel(rRoll),
		sPrivateResult = ActionsManagerGURPS4e.isRollSecret(rRoll) and "1" or "0",
	}, "");
end

function handleApply(msgOOB)
	local rTarget = ActionsManagerGURPS4e.resolveApplyActor(msgOOB.sTargetNode);
	if rTarget and ((msgOOB.sKind == ActionPool.TYPE_COST) or (msgOOB.sKind == ActionPool.TYPE_GAIN)) then
		ActionPool.apply(ActionsManagerGURPS4e.resolveApplyActor(msgOOB.sSourceNode), rTarget, msgOOB.sKind, msgOOB.nTotal,
			msgOOB.sPools, msgOOB.sLabel, msgOOB.sPrivateResult == "1");
	end
end

function apply(rSource, rTarget, sType, nTotal, sPools, sLabel, bPrivateResult)
	nTotal = tonumber(nTotal) or -1;
	if not (nTotal >= 0 and nTotal < math.huge) then
		return false;
	end
	local sText = string.format("%.0f %s", nTotal, sPools or "");
	local tCompData = ActionPool.readStep(sType, sText);
	if not tCompData then
		return false;
	end
	local tPayment = {
		rActor = rTarget,
		rSource = rSource,
		sName = sLabel or "",
		bPrivate = ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget, bPrivateResult),
		tParts = { { sText = sText, nTotal = nTotal, tPools = tCompData.tPools } },
	};
	if sType == ActionPool.TYPE_COST then
		return PoolManager.pay(tPayment);
	elseif nTotal > 0 then
		if ActionInjury.isDead(rTarget) then
			ActionInjury.deliverMessage(rTarget, Interface.getString("pool_message_dead"), bPrivateResult, nil, nil,
				ActionsManagerGURPS4e.getInjurySender(rSource, rTarget, bPrivateResult));
			return false;
		end
		PoolManager.give(tPayment);
	end
	return true;
end
