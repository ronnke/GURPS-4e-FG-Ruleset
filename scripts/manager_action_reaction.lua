--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tReactionLevels = {
	{ nMax = 0, sLabel = "Disastrous" },
	{ nMax = 3, sLabel = "Very Bad" },
	{ nMax = 6, sLabel = "Bad" },
	{ nMax = 9, sLabel = "Poor" },
	{ nMax = 12, sLabel = "Neutral" },
	{ nMax = 15, sLabel = "Good" },
	{ nMax = 18, sLabel = "Very Good" },
};
local REACTION_LEVEL_BEST = "Excellent";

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
	return ActionsManagerGURPS4e.getDiceRollPreview(rActor, ActionReaction.getRoll(), "Reaction", "3d", nil, true);
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, { EffectManagerGURPS4e.TAG_REACTION }, { "reaction" });
end

function getReactionLevel(nTotal)
	for _,tLevel in ipairs(_tReactionLevels) do
		if nTotal <= tLevel.nMax then
			return tLevel.sLabel;
		end
	end
	return REACTION_LEVEL_BEST;
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	local nTotal = ActionsManagerGURPS4e.total(rRoll);

	local sDiceWork = "";
	if (rRoll.sDiceWork or "") ~= "" then
		local nMod = tonumber(rRoll.nMod) or 0;
		local nDice = nTotal - nMod;
		nTotal = ActionsManagerGURPS4e.applyDiceAmounts(nDice, rRoll) + nMod;
		sDiceWork = ActionsManagerGURPS4e.getDiceWorkText(rRoll, nDice, nTotal);
	end

	rMessage.text = string.format("%s%s\n[ %s! ]", ActionsManagerGURPS4e.getTargetPrefix(rTarget, rMessage.secret), rMessage.text, ActionReaction.getReactionLevel(nTotal));
	if sDiceWork ~= "" then
		rMessage.text = rMessage.text .. string.format("\nReaction %s", sDiceWork);
	end

	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end
