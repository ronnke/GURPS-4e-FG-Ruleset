--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActionsManager.registerModHandler("dice", ActionGeneral.modRoll);
	ActionsManager.registerResultHandler("dice", ActionGeneral.onRoll);
end

function modRoll()
	return true;
end

function onRoll(rSource, _, rRoll)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end
