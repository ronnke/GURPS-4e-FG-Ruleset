--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_APPLYINIT = "applyinit";

-- Random initiative by RNDINIT option value: the die, and how much of it counts
local _tRandomInit = {
	["d4"] = { nSides = 4, nScale = 1 },
	["d6"] = { nSides = 6, nScale = 1 },
	["d4x"] = { nSides = 4, nScale = 0.25 },
	["d6x"] = { nSides = 6, nScale = 0.25 },
};

function onInit()
	OOBManager.registerOOBMsgHandler(OOB_MSGTYPE_APPLYINIT, ActionInitiative.handleApplyInit);

	ActionsManager.registerModHandler("initiative", ActionInitiative.modRoll);
	ActionsManager.registerResultHandler("initiative", ActionInitiative.onRoll);
end

function getRandomInit()
	return _tRandomInit[OptionsManager.getOption("RNDINIT")];
end

function rollInitDie()
	local tRandomInit = ActionInitiative.getRandomInit();
	return tRandomInit and math.random(tRandomInit.nSides) or 0;
end

--
-- Rolls
--

function getRoll()
	local tRandomInit = ActionInitiative.getRandomInit();
	if not tRandomInit then
		return nil;
	end
	return { sType = "initiative", sDesc = "[INIT]", aDice = { "d" .. tRandomInit.nSides }, nMod = 0 };
end

function performRoll(draginfo, rActor)
	local rRoll = ActionInitiative.getRoll();
	if not rRoll then
		ChatManager.SystemMessage(Interface.getString("init_message_randomoff"));
		return;
	end

	ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
end

function getPreviewText(rActor)
	local tRandomInit = ActionInitiative.getRandomInit();
	local rRoll = ActionInitiative.getRoll();
	if not rRoll or not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll) then
		return nil;
	end
	local sDice = (tRandomInit.nSides == 6) and "1d" or ("1d" .. tRandomInit.nSides);
	local sScale = (tRandomInit.nScale == 1) and "" or ("/" .. (1 / tRandomInit.nScale));
	return ActionsManagerGURPS4e.getPreviewText("Initiative", ActionsManagerGURPS4e.getDicePreviewText(rRoll, sDice, sScale), sDice .. sScale);
end

--
-- Effects
--

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, { EffectManagerGURPS4e.TAG_INIT }, { "initiative" });
end

-- For initiative rolled from the CT menu
function getInitEffects(rActor)
	local rRoll = { nMod = 0, sDesc = "" };
	ActionInitiative.modRoll(rActor, nil, rRoll);
	return rRoll;
end

-- INIT effects set or multiply the die, the option scales it, then modifiers are added
function getInitBonus(nDie, nMod, rRoll)
	local tRandomInit = ActionInitiative.getRandomInit();
	local nBonus = ActionsManagerGURPS4e.applyDiceAmounts(nDie or 0, rRoll);
	return nBonus * (tRandomInit and tRandomInit.nScale or 1) + (nMod or 0);
end

--
-- Results (Basic Speed is added when the host applies the result)
--

function onRoll(rSource, _, rRoll)
	if not rSource then
		return;
	end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	local nMod = tonumber(rRoll.nMod) or 0;
	local nTotal = ActionInitiative.getInitBonus(ActionsManagerGURPS4e.total(rRoll) - nMod, nMod, rRoll);

	ActionInitiative.notifyApplyInit(rSource, rRoll, nTotal);

	rMessage.text = string.format("%s [ %+g ]", rMessage.text, nTotal);
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function notifyApplyInit(rSource, rRoll, nTotal)
	local msgOOB = UtilityManager.encodeRollToOOB(rRoll);
	msgOOB.type = ActionInitiative.OOB_MSGTYPE_APPLYINIT;
	msgOOB.sSourceNode = ActorManager.getCreatureNodeName(rSource);
	msgOOB.nTotal = nTotal;
	Comm.deliverOOBMessage(msgOOB, "");
end

function handleApplyInit(msgOOB)
	if not Session.IsHost then
		return;
	end
	local nodeCT = ActorManager.getCTNode(ActorManager.resolveActor(msgOOB.sSourceNode));
	if not nodeCT then
		return;
	end
	DB.setValue(nodeCT, "speed", "number", (tonumber(msgOOB.nTotal) or 0) + ActorManagerGURPS4e.getCombatantBasicSpeed(nodeCT));
end
