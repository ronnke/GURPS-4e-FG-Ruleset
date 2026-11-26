-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
	ActionsManager.registerModHandler("dice", ActionGeneral.modRoll);
	ActionsManager.registerResultHandler("dice", ActionGeneral.onRoll);
end

-- Nothing to add. Returning true keeps a dice formula (aDice.expr): CoreRPG's
-- ActionsManager.applyModifiers clears it when the mod handler returns anything else.
function modRoll(rSource, rTarget, rRoll)
	return true;
end

function onRoll(rSource, rTarget, rRoll)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end
