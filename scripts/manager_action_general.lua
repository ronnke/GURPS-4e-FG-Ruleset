-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
	ActionsManager.registerModHandler("dice", ActionGeneral.modRoll);
	ActionsManager.registerResultHandler("dice", ActionGeneral.onRoll);
end

-- Returning true keeps a dice formula (aDice.expr), which CoreRPG's applyModifiers otherwise clears.
function modRoll(rSource, rTarget, rRoll)
	return true;
end

function onRoll(rSource, rTarget, rRoll)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end
