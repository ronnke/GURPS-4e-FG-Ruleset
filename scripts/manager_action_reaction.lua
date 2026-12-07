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
	ActionsManager.registerModHandler("reaction", ActionReaction.modRoll);
	ActionsManager.registerResultHandler("reaction", ActionReaction.onRoll);
end

function getRoll()
	return { sType = "reaction", sDesc = "[REACTION]", aDice = { "d6", "d6", "d6" }, nMod = 0 };
end

function performRoll(draginfo, rActor)
	ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionReaction.getRoll());
end

function getPreviewText(rActor)
	local rRoll = ActionReaction.getRoll();
	if not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll) then
		return nil;
	end
	if DisabledRollManagerGURPS4e.isDisabledAfterEffects(rRoll) then
		return ActionsManagerGURPS4e.getDisabledPreviewText("Reaction");
	end
	return ActionsManagerGURPS4e.getPreviewText("Reaction", ActionsManagerGURPS4e.getDicePreviewText(rRoll, "3d"), "3d");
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
