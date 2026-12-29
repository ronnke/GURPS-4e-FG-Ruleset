--
-- Please see the license.txt file included with this distribution for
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
	ActionsManagerGURPS4e.markHiddenParticipants(rSource, rTarget, rRoll);
	if rRoll.bGurpsSheetRoll and not rRoll.bPreview then
		rRoll.bGurpsSheetRoll = nil;
		AbilitySequenceManager.prepareSheetRoll(rSource, rTarget, rRoll);
	end
	if SharedRollManager.isShared(rRoll) then
		rRoll.bSecret = rRoll.bSecret or SharedRollManager.hasHiddenTarget(rRoll) or nil;
	elseif rRoll.bGurpsContestOpening and rRoll.sGurpsTargets then
		rTarget = ActorManager.resolveActor(rRoll.sGurpsTargets) or rTarget;
	end
	local rRangeTarget = RollRangeManager.getTarget(rSource, rTarget, rRoll);
	if rRangeTarget then
		ActionsManagerGURPS4e.markHiddenParticipants(rSource, rRangeTarget, rRoll);
	end
	if rRoll.sGurpsUse then
		ActionsManagerGURPS4e.markHiddenGMDice(rRoll);
	end
	rRoll.sGurpsRangeTarget = rRangeTarget and ActorManager.getCTNodeName(rRangeTarget) or nil;
	ActionAbility.applyEffects(rSource, rTarget, rRoll, rRangeTarget);
end

function applyEffects(rSource, rTarget, rRoll, rRangeTarget)
	local sKind = rRoll.sKind;
	if (sKind or "") == "" then
		sKind = (rRoll.sDesc or ""):match("^%[([^%]]+)%]");
	end
	local tKind = _tAbilityKinds[sKind];
	if not tKind then
		return;
	end

	local tTags = { EffectManagerGURPS4e.TAG_CHECK };
	local tDescriptors = UtilityManager.copyDeep(tKind.tDescriptors);

	if sKind == "ATTRIBUTE" then
		table.insert(tDescriptors, rRoll.sTargetDesc);
		local sTag = EffectQueryManagerGURPS4e.getAttributeTag(rRoll.sTargetDesc);
		if sTag then
			table.insert(tTags, sTag);
		end
	else
		local nodeAbility = DB.findNode(rRoll.sAbilityNode or "");
		local sName = nodeAbility and DB.getValue(nodeAbility, "name", "") or (rRoll.sTargetDesc or "");
		tDescriptors.tNames = { sName };
		table.insert(tTags, tKind.sTag);
		local sAttribute = rRoll.sAttribute or ActionAbility.getAbilityAttribute(nodeAbility);
		if (sAttribute or "") ~= "" then
			table.insert(tDescriptors, sAttribute);
		end
		if nodeAbility and not rRoll.sAttribute then
			table.insert(tDescriptors, CharAbilityManager.getAbilityAttribute(nodeAbility));
		end
	end
	if rRoll.bResistance then
		table.insert(tDescriptors, "resistance");
	end

	local nRangePenalty, tReachUses = 0, nil;
	if SharedRollManager.isShared(rRoll) then
		rRoll.sGurpsRangeMods, tReachUses = RollRangeManager.getSharedPenalties(rSource, rRoll, tDescriptors);
	else
		nRangePenalty, tReachUses = RollRangeManager.getPenalty(rSource, rRangeTarget, rRoll, tDescriptors);
	end
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, tTags, tDescriptors, nil, tReachUses, rRangeTarget);
	RollRangeManager.applyPenalty(rRoll, nRangePenalty);
end

function getAbilityAttribute(nodeAbility)
	if not nodeAbility then
		return nil;
	end
	return DB.getValue(nodeAbility, "type", ""):match("^%s*([^/%s]+)%s*/");
end

local function outputAbilityMessage(rSource, rTarget, rRoll)
	local rMessage, nTotal, nTarget = ActionsManagerGURPS4e.createSuccessMessage(rSource, rTarget, rRoll, rRoll.sTargetDesc or "");
	-- The opponent, or the combatant the range was measured to, may have been hidden while the dice were rolling
	local bHidden;
	if SharedRollManager.isShared(rRoll) then
		bHidden = SharedRollManager.hasHiddenTarget(rRoll);
	else
		bHidden = (rRoll.bGurpsContestOpening and CombatManager.isCTHidden(rRoll.sGurpsTargets))
			or (rRoll.sGurpsRangeTarget and CombatManager.isCTHidden(rRoll.sGurpsRangeTarget));
	end
	if bHidden then
		rMessage.secret = true;
	end
	if rRoll.sGurpsOpponent then
		rMessage.sender = string.format("%s vs %s", ActorManager.resolveDisplayName(rSource), rRoll.sGurpsOpponent);
	end
	local nContestCap = tonumber(rRoll.nGurpsContestCap);
	if nContestCap and nTarget > nContestCap then
		rMessage.text = string.format("%s\n%s", rMessage.text, string.format(Interface.getString("gurps_action_contest_cap_note"), nContestCap));
	end
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
	return nTotal, nTarget;
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource or rRoll.sGurpsContest then
		return;
	end

	local nTotal, nTarget = RollPresentationManager.present("ability", outputAbilityMessage, rSource, rTarget, rRoll);
	ActionsManagerGURPS4e.commitRollUses(rRoll);
	if rRoll.sGurpsPartyCheck then
		if not nTotal then
			nTotal, nTarget = ActionsManagerGURPS4e.getCheckValues(rRoll);
		end
		PartyManagerGURPS4e.onCheckResult(rSource, rRoll, nTotal, nTarget);
	end
end
