-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
  ActionsManager.registerModHandler("reaction", ActionReaction.modRoll);
  ActionsManager.registerResultHandler("reaction", ActionReaction.onRoll);
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, { EffectManagerGURPS4e.TAG_REACTION }, { "reaction" });
end

function onRoll(rSource, rTarget, rRoll)
    if not rSource then
        return;
    end

    -- Send the chat message
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	local nTotal = ActionsManagerGURPS4e.total(rRoll);
	-- REACT effects with half-up, half-down or half halve the dice; the modifiers are added after.
	local bHalved = false;
	if (rRoll.sHalving or "") ~= "" then
		local nMod = tonumber(rRoll.nMod) or 0;
		nTotal = ActionsManagerGURPS4e.halveValue(nTotal - nMod, rRoll.sHalving) + nMod;
		bHalved = true;
	end

    local sResult = "";
    if nTotal <= 0 then
        sResult = "[ Disastrous! ]";
    elseif nTotal >= 1 and nTotal <=3 then
        sResult = "[ Very Bad! ]";
    elseif nTotal >= 4 and nTotal <=6 then
        sResult = "[ Bad! ]";
    elseif nTotal >= 7 and nTotal <=9 then
        sResult = "[ Poor! ]";
    elseif nTotal >= 10 and nTotal <=12 then
        sResult = "[ Neutral! ]";
    elseif nTotal >= 13 and nTotal <=15 then
        sResult = "[ Good! ]";
    elseif nTotal >= 16 and nTotal <=18 then
        sResult = "[ Very Good! ]";
    elseif nTotal >= 19 then
        sResult = "[ Excellent! ]";
    end
    
    rMessage.text = string.format("%s\n%s", string.format("%s%s",(rTarget and string.format("%s, ",rTarget.sName) or ""), rMessage.text), sResult);
    if bHalved then
        rMessage.text = rMessage.text .. string.format("\n%s [TOTAL %d]", ActionsManagerGURPS4e.HALVED_DICE_TEXT, nTotal);
    end
  	
    ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function performRoll(draginfo, rActor)
    local rRoll = { sType = "reaction", sDesc = "[REACTION]", aDice = { "d6","d6","d6" }, nMod = 0 };
    
    ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
end
