-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

OOB_MSGTYPE_APPLYINIT = "applyinit";

function onInit()
	OOBManager.registerOOBMsgHandler(OOB_MSGTYPE_APPLYINIT, ActionInitiative.handleApplyInit);

	ActionsManager.registerModHandler("initiative", ActionInitiative.modRoll);
	ActionsManager.registerResultHandler("initiative", ActionInitiative.onRoll);
end

function handleApplyInit(msgOOB)
	if not Session.IsHost then
		return;
	end
	local rSource = ActorManager.resolveActor(msgOOB.sSourceNode);
	local nTotal = tonumber(msgOOB.nTotal) or 0;

    local nodeCT = ActorManager.getCTNode(rSource);
	if not nodeCT then
        return;
    end

    local nSpeed = nTotal;
	if ActorManager.isPC(rSource) then
		local nodePC = ActorManager.getCreatureNode(rSource);
		if nodePC then
            nSpeed = nSpeed + ManagerGURPS4e.getBasicSpeed(nodePC);
		end
    else
        nSpeed = nSpeed + ManagerGURPS4e.getBasicSpeed(nodeCT);
	end

    DB.setValue(nodeCT, "speed", "number", nSpeed);
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, { EffectManagerGURPS4e.TAG_INIT }, { "initiative" });
end

-- rActor's INIT effects as initiative roll fields, for initiative rolled from the CT menu.
function getInitEffects(rActor)
	local rRoll = { nMod = 0, sDesc = "" };
	ActionInitiative.modRoll(rActor, nil, rRoll);
	return rRoll;
end

-- What an initiative die adds to Basic Speed: INIT effects set or multiply the die, the d4x and d6x
-- options count a quarter of it, then modifiers are added in full.
function getInitBonus(nDie, nMod, rRoll)
	local nBonus = ActionsManagerGURPS4e.applyDiceAmounts(nDie or 0, rRoll);
	local sOptRNDINIT = OptionsManager.getOption("RNDINIT");
	if sOptRNDINIT == "d4x" or sOptRNDINIT == "d6x" then
		nBonus = nBonus * 0.25;
	end
	return nBonus + (nMod or 0);
end

function onRoll(rSource, rTarget, rRoll)
    if not rSource then
        return;
    end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	-- Basic Speed is added when the result is applied.
	local nMod = tonumber(rRoll.nMod) or 0;
	local nTotal = ActionInitiative.getInitBonus(ActionsManagerGURPS4e.total(rRoll) - nMod, nMod, rRoll);

    local msgOOB = UtilityManager.encodeRollToOOB(rRoll);
	msgOOB.type = ActionInitiative.OOB_MSGTYPE_APPLYINIT;
    msgOOB.sSourceNode = ActorManager.getCreatureNodeName(rSource);
	msgOOB.nTotal = nTotal;

	Comm.deliverOOBMessage(msgOOB, "");

    -- Send the chat message
    rMessage.text = string.format("%s %s", rMessage.text, string.format("[ %+g ]", nTotal));

    ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function performRoll(draginfo, rActor)
    local sOptRNDINIT = OptionsManager.getOption("RNDINIT");

    local aDice;
    if sOptRNDINIT == "d4" or sOptRNDINIT == "d4x" then
        aDice = { "d4" };
    elseif sOptRNDINIT == "d6" or sOptRNDINIT == "d6x" then
        aDice = { "d6" };
    else
        -- With random initiative off, turn order is Basic Speed and there is nothing to roll.
        ChatManager.SystemMessage(Interface.getString("init_message_randomoff"));
        return;
    end

    local rRoll = { sType = "initiative", sDesc = "[INIT]", aDice = aDice, nMod = 0 };

    ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
end
