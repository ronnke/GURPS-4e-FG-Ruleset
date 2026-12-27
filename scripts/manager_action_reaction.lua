--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _tReactionLevels = {
	{ nMax = 0, sLabelRes = "reaction_level_disastrous" },
	{ nMax = 3, sLabelRes = "reaction_level_verybad" },
	{ nMax = 6, sLabelRes = "reaction_level_bad" },
	{ nMax = 9, sLabelRes = "reaction_level_poor" },
	{ nMax = 12, sLabelRes = "reaction_level_neutral" },
	{ nMax = 15, sLabelRes = "reaction_level_good" },
	{ nMax = 18, sLabelRes = "reaction_level_verygood" },
};
local REACTION_LEVEL_BEST = "reaction_level_excellent";

function onInit()
	ActionsManagerGURPS4e.registerRollHandlers("reaction", ActionReaction.modRoll, ActionReaction.onRoll);
end

function getRoll()
	return ActionsManagerGURPS4e.build3d6Roll("reaction");
end

function performRoll(draginfo, rActor)
	ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionReaction.getRoll());
end

function getPreviewText(rActor)
	return ActionsManagerGURPS4e.getDiceRollPreview(rActor, ActionReaction.getRoll(), Interface.getString("reaction_label"), "3d", nil, true);
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.markHiddenParticipants(rSource, rTarget, rRoll);
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, { EffectManagerGURPS4e.TAG_REACTION }, { "reaction" });
end

function getReactionLevel(nTotal)
	for _,tLevel in ipairs(_tReactionLevels) do
		if nTotal <= tLevel.nMax then
			return Interface.getString(tLevel.sLabelRes);
		end
	end
	return Interface.getString(REACTION_LEVEL_BEST);
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll, rTarget);
	local nTotal = ActionsManagerGURPS4e.total(rRoll);

	local sDiceWork = "";
	if (rRoll.sDiceWork or "") ~= "" then
		local nMod = tonumber(rRoll.nMod) or 0;
		local nDice = nTotal - nMod;
		nTotal = ActionsManagerGURPS4e.applyDiceAmounts(nDice, rRoll) + nMod;
		sDiceWork = ActionsManagerGURPS4e.getDiceWorkText(rRoll, nDice, nTotal);
	end

	local sResult = string.format(Interface.getString("reaction_result"), ActionReaction.getReactionLevel(nTotal));
	rMessage.text = string.format("%s%s\n%s", ActionsManagerGURPS4e.getTargetPrefix(rTarget, rMessage.secret), rMessage.text, sResult);
	if sDiceWork ~= "" then
		rMessage.text = string.format("%s\n%s %s", rMessage.text, Interface.getString("reaction_label"), sDiceWork);
	end

	RollPresentationManager.presentRoll(rRoll, rMessage);
	ActionsManagerGURPS4e.commitRollUses(rRoll);
end
