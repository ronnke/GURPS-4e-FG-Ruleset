--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActionsManagerGURPS4e.registerRollHandlers("dice", ActionGeneral.modRoll, ActionGeneral.onRoll);
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.markHiddenParticipants(rSource, rTarget, rRoll);
	return true;
end

function onRoll(rSource, _, rRoll)
	if ContestPromptManager.answerFromDice(rSource, rRoll) then
		return;
	end
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	RollPresentationManager.presentRoll(rRoll, rMessage);
end
