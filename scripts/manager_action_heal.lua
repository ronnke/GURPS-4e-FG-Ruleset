--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_APPLYHEAL = "applyheal";

POOL_HP = "HP";
POOL_FP = "FP";

local _tPoolWords = { hp = POOL_HP, fp = POOL_FP, fat = POOL_FP };

function onInit()
	OOBManager.registerOOBMsgHandler(ActionHeal.OOB_MSGTYPE_APPLYHEAL, ActionHeal.handleApply);

	ActionsManager.registerResultHandler("heal", ActionHeal.onRoll);
end

--
-- Rolls
--

local function parseHeal(sHeal)
	local sPool = ActionHeal.POOL_HP;
	local tExpr = {};
	for _,sWord in ipairs(StringManager.split(sHeal or "", " ", true)) do
		local sWordPool = _tPoolWords[sWord:lower()];
		if sWordPool then
			sPool = sWordPool;
		else
			table.insert(tExpr, sWord);
		end
	end
	return table.concat(tExpr), sPool;
end

function getRoll(sWeapon, sMode, sHeal)
	local sExpr, sPool = parseHeal(sHeal);
	local rRoll = {
		sType = "heal",
		sDesc = "[HEAL]",
		aDice = {},
		nMod = 0,
		sWeapon = sWeapon,
		sMode = sMode,
		sHeal = sExpr,
		sPool = sPool,
	};

	local nCount, nSides, nMod = DiceManagerGURPS4e.parseSimpleDice(sExpr);
	if nCount then
		local tDice = {};
		for _ = 1, nCount do
			table.insert(tDice, "d" .. nSides);
		end
		DiceRollManager.addRollHealDice(nil, rRoll, tDice, {});
		rRoll.nMod = nMod;
		return rRoll;
	end

	local nFlat = tonumber(sExpr);
	if nFlat then
		rRoll.nMod = nFlat;
		return rRoll;
	end
	return nil;
end

function performRoll(draginfo, rActor, sWeapon, sMode, sHeal)
	local rRoll = ActionHeal.getRoll(sWeapon, sMode, sHeal);
	if not rRoll then
		ChatManager.SystemMessage(string.format(Interface.getString("heal_message_nodice"), ActionsManagerGURPS4e.getWeaponLabel(sWeapon, sMode), sHeal or ""));
		return;
	end
	ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
end

--
-- Results
--

function getHealTotal(rRoll)
	return math.max(math.floor(ActionsManagerGURPS4e.total(rRoll)), 0);
end

local function outputHealMessage(rSource, rTarget, rRoll, nHeal)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	rMessage.text = string.format("%s%s\n%s: %s %s",
		ActionsManagerGURPS4e.getTargetPrefix(rTarget, rMessage.secret),
		rMessage.text,
		ActionsManagerGURPS4e.getRollLabel(rRoll),
		rRoll.sHeal or "",
		rRoll.sPool or ""
	);
	if nHeal <= 0 then
		rMessage.text = rMessage.text .. "\n" .. Interface.getString("heal_message_none");
	end
	rMessage.diemodifier = nHeal - Utility.getDiceTotal(rRoll.aDice);
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function onRoll(rSource, rTarget, rRoll)
	rTarget = ActionsManagerGURPS4e.getTowerTarget(rSource, rTarget, rRoll);
	if not AbilitySequenceManager.acceptResult(rSource, rTarget, rRoll) then
		return;
	end
	local nHeal = ActionHeal.getHealTotal(rRoll);
	RollPresentationManager.present("healing", outputHealMessage, rSource, rTarget, rRoll, nHeal);
	if nHeal > 0 then
		ActionHeal.notifyApply(rSource, rTarget, rRoll, nHeal);
	end
end

--
-- Applying healing
--

function notifyApply(rSource, rTarget, rRoll, nHeal)
	if not rTarget then
		return;
	end
	AbilitySequenceManager.deliverApply({
		type = ActionHeal.OOB_MSGTYPE_APPLYHEAL,
		sSourceNode = ActorManager.getCreatureNodeName(rSource),
		sTargetNode = ActorManager.getCreatureNodeName(rTarget),
		sGurpsRecipient = rRoll.sGurpsRecipient,
		sGurpsStep = rRoll.sGurpsStep,
		sPool = rRoll.sPool,
		nHeal = tostring(nHeal),
		sLabel = ActionsManagerGURPS4e.getRollLabel(rRoll),
		sPrivateResult = ActionsManagerGURPS4e.isRollSecret(rRoll) and "1" or "0",
	});
end

function handleApply(msgOOB)
	local rTarget = ActionsManagerGURPS4e.resolveApplyActor(msgOOB.sTargetNode);
	if rTarget and AbilitySequenceManager.acceptApply(rTarget, msgOOB) then
		ActionHeal.applyHeal(rTarget, msgOOB.sPool, msgOOB.nHeal, msgOOB.sLabel, msgOOB.sPrivateResult == "1",
			ActionsManagerGURPS4e.resolveApplyActor(msgOOB.sSourceNode));
	end
end

function applyHeal(rTarget, sPool, nHeal, sLabel, bPrivateResult, rHealer)
	nHeal = tonumber(nHeal) or 0;
	if (sPool ~= ActionHeal.POOL_HP and sPool ~= ActionHeal.POOL_FP) or not (nHeal > 0 and nHeal < math.huge) then
		return;
	end
	if ActionInjury.isDead(rTarget) then
		ActionInjury.deliverMessage(rTarget, Interface.getString("heal_message_dead"), bPrivateResult, nil, nil,
			ActionsManagerGURPS4e.getInjurySender(rHealer, rTarget, bPrivateResult));
		return;
	end
	InjuryManager.applyHealing(rTarget, sPool, nHeal, sLabel, bPrivateResult, rHealer);
end
