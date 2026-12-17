--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tAbilityKinds = {};

function onInit()
	_tAbilityKinds = {
		["ATTRIBUTE"] = { tDescriptors = { "attribute" } },
		["SKILL"] = { tDescriptors = { "skill" }, sTag = EffectManagerGURPS4e.TAG_SKILL },
		["RELATIVE SKILL"] = { tDescriptors = { "skill" }, sTag = EffectManagerGURPS4e.TAG_SKILL },
		["ABILITY"] = { tDescriptors = { "ability", "skill" }, sTag = EffectManagerGURPS4e.TAG_SKILL },
		["SPELL"] = { tDescriptors = { "spell" }, sTag = EffectManagerGURPS4e.TAG_SPELL },
		["POWER"] = { tDescriptors = { "power" }, sTag = EffectManagerGURPS4e.TAG_POWER },
		["OTHER"] = { tDescriptors = { "other" }, sTag = EffectManagerGURPS4e.TAG_OTHER },
	};

	ActionsManagerGURPS4e.registerRollHandlers("ability", ActionAbility.modRoll, ActionAbility.onRoll);
end

function getRoll(sKind, sTargetDesc, nTarget, sAbilityNode, sAttribute)
	local rRoll = ActionsManagerGURPS4e.build3d6Roll("ability", "[" .. sKind .. "]", sTargetDesc, nTarget);
	rRoll.sKind = sKind;
	rRoll.sAbilityNode = sAbilityNode;
	rRoll.sAttribute = sAttribute;
	return rRoll;
end

function getNodeRoll(sKind, node)
	return ActionAbility.getRoll(sKind, DB.getValue(node, "name", ""), DB.getValue(node, "level", ""), DB.getPath(node));
end

function performRelativeSkillRoll(draginfo, rActor, sTargetDesc, nTarget, sAbilityNode, sAttribute)
	ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionAbility.getRoll("RELATIVE SKILL", sTargetDesc, nTarget, sAbilityNode, sAttribute));
end

function modRoll(rSource, rTarget, rRoll)
	-- Only bind a sequence when a sheet roll is actually dispatched. A drag
	-- can be cancelled, saved as a hotkey, or previewed before it is rolled.
	if rRoll.bGurpsSheetRoll and not rRoll.bPreview then
		rRoll.bGurpsSheetRoll = nil;
		AbilitySequenceGURPS4e.prepareSheetRoll(rSource, rTarget, rRoll);
	end
	ActionAbility.applyEffects(rSource, rTarget, rRoll);
end

function applyEffects(rSource, rTarget, rRoll)
	-- Hotkeys saved before sKind was added only have the description.
	local sKind = rRoll.sKind;
	if (sKind or "") == "" then
		sKind = (rRoll.sDesc or ""):match("^%[([^%]]+)%]");
	end
	local tKind = _tAbilityKinds[sKind];
	if not tKind then
		return;
	end

	local tTags = { EffectManagerGURPS4e.TAG_CHECK };
	local tDescriptors = {};
	for _,s in ipairs(tKind.tDescriptors) do
		table.insert(tDescriptors, s);
	end

	if sKind == "ATTRIBUTE" then
		table.insert(tDescriptors, rRoll.sTargetDesc);
		local sTag = EffectManagerGURPS4e.getAttributeTag(rRoll.sTargetDesc);
		if sTag then
			table.insert(tTags, sTag);
		end
	else
		local nodeAbility = DB.findNode(rRoll.sAbilityNode or "");
		local sName = nodeAbility and DB.getValue(nodeAbility, "name", "") or (rRoll.sTargetDesc or "");
		table.insert(tDescriptors, sName);
		table.insert(tTags, tKind.sTag);
		local sAttribute = rRoll.sAttribute or ActionAbility.getAbilityAttribute(nodeAbility);
		if (sAttribute or "") ~= "" then
			table.insert(tDescriptors, sAttribute);
		end
	end

	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, tTags, tDescriptors);
end

function getAbilityAttribute(nodeAbility)
	if not nodeAbility then
		return nil;
	end
	return DB.getValue(nodeAbility, "type", ""):match("^%s*([^/%s]+)%s*/");
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	local rMessage, nTotal, nTarget = ActionsManagerGURPS4e.createSuccessMessage(rSource, rTarget, rRoll, rRoll.sTargetDesc or "");
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
	if rRoll.sGurpsPartyCheck then
		PartyManagerGURPS4e.onCheckResult(rSource, rRoll, nTotal, nTarget);
	end
end
