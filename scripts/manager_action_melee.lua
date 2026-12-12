--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActionsManager.registerModHandler("melee", ActionMelee.modRoll);
	ActionsManager.registerResultHandler("melee", ActionMelee.onRoll);
end

function getRoll(_, sNode)
	return (ActionsManagerGURPS4e.getAttackRoll("melee", sNode));
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.applyAttackEffects(rSource, rTarget, rRoll, "melee");
	ActionsManagerGURPS4e.applyAttackSizeModifier(rSource, rTarget, rRoll, "melee");
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	local sWeapon = ActionsManagerGURPS4e.getWeaponLabel(rRoll.sWeapon, rRoll.sMode);
	local nTotal, nTarget = ActionsManagerGURPS4e.setSuccessRollText(rMessage, rTarget, rRoll, sWeapon);
	DefenseQueueManagerGURPS4e.outputAttackResult(rMessage, rSource, rTarget, rRoll, nTotal, nTarget);
end
