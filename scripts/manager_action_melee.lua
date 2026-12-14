--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActionsManagerGURPS4e.registerRollHandlers("melee", ActionMelee.modRoll, ActionMelee.onRoll);
end

function getRoll(_, sNode)
	return (ActionsManagerGURPS4e.getAttackRoll("melee", sNode));
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.modAttack(rSource, rTarget, rRoll, "melee");
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	local rMessage, nTotal, nTarget = ActionsManagerGURPS4e.createAttackMessage(rSource, rTarget, rRoll);
	DefenseQueueManagerGURPS4e.outputAttackResult(rMessage, rSource, rTarget, rRoll, nTotal, nTarget);
end
