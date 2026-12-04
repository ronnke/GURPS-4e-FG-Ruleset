-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
	ActionsManager.registerModHandler("ability", ActionAbility.modRoll);
	ActionsManager.registerResultHandler("ability", ActionAbility.onRoll);
end

-- Roll kinds by the tag that starts the roll description: filter descriptors, and the effect tag
-- that reads rolls of that kind by name.
local _tAbilityKinds = {
	["ATTRIBUTE"] = { tDescriptors = { "attribute" } },
	["SKILL"] = { tDescriptors = { "skill" }, sTag = "SKILL" },
	["RELATIVE SKILL"] = { tDescriptors = { "skill" }, sTag = "SKILL" },
	["ABILITY"] = { tDescriptors = { "ability", "skill" }, sTag = "SKILL" },
	["SPELL"] = { tDescriptors = { "spell" }, sTag = "SPELL" },
	["POWER"] = { tDescriptors = { "power" }, sTag = "POWER" },
	["OTHER"] = { tDescriptors = { "other" }, sTag = "OTHER" },
};

function modRoll(rSource, rTarget, rRoll)
	ActionAbility.applyEffects(rSource, rTarget, rRoll);
end

-- Effects on success rolls: CHECK, plus the attribute's tag, or SKILL, SPELL, POWER or OTHER by name.
-- Attribute tags don't reach skills; a skill's attribute is only a filter word.
function applyEffects(rSource, rTarget, rRoll)
	local sKind = (rRoll.sDesc or ""):match("^%[([^%]]+)%]") or "";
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
		for _,sTag in ipairs(EffectManagerGURPS4e.getAttributeTags(rRoll.sTargetDesc)) do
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

-- The attribute a skill, spell or power is based on, from its type ("DX/A" is DX), if any.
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

    -- Send the chat message
    local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
    local nTotal = ActionsManagerGURPS4e.total(rRoll);

    local nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
  
    rMessage.text = string.format("%s\n%s%s%s %s(%d)\n%s",
        (string.format("%s%s",(rTarget and string.format("%s, ",rTarget.sName) or ""), rMessage.text)),
        (rRoll.sWeapon or ""), 
        ((rRoll.sWeapon and rRoll.sWeapon ~= '' and rRoll.sTargetDesc and rRoll.sTargetDesc ~= '') and "\n" or ""), 
        (rRoll.sTargetDesc or ""), 
        ActionsManagerGURPS4e.getTargetWorkText(rRoll, nTarget),
        nTarget + rRoll.nMod, 
        ManagerGURPS4e.rollResult(nTotal, nTarget + rRoll.nMod)
    );
 	
  	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

-- Each roll is built by its get...Roll and rolled by its perform...Roll, so a tooltip can build the
-- same roll without rolling it (ActionsManagerGURPS4e.getRollPreview).
function getAbilityRoll(rActor, sTargetDesc, nTarget, sAbilityNode)
    return { sType = "ability", sDesc = "[ABILITY]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = sTargetDesc, nTarget = nTarget, sAbilityNode = sAbilityNode };
end
function performAbilityRoll(draginfo, rActor, sTargetDesc, nTarget, sAbilityNode)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionAbility.getAbilityRoll(rActor, sTargetDesc, nTarget, sAbilityNode));
end

function getAttributeRoll(rActor, sTargetDesc, nTarget)
    return { sType = "ability", sDesc = "[ATTRIBUTE]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = sTargetDesc, nTarget = nTarget };
end
function performAttributeRoll(draginfo, rActor, sTargetDesc, nTarget)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionAbility.getAttributeRoll(rActor, sTargetDesc, nTarget));
end

function getSkillRoll(rActor, sTargetDesc, nTarget, sAbilityNode)
    return { sType = "ability", sDesc = "[SKILL]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = sTargetDesc, nTarget = nTarget, sAbilityNode = sAbilityNode };
end
function performSkillRoll(draginfo, rActor, sTargetDesc, nTarget, sAbilityNode)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionAbility.getSkillRoll(rActor, sTargetDesc, nTarget, sAbilityNode));
end

function getRelativeSkillRoll(rActor, sTargetDesc, nTarget, sAbilityNode, sAttribute)
    return { sType = "ability", sDesc = "[RELATIVE SKILL]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = sTargetDesc, nTarget = nTarget, sAbilityNode = sAbilityNode, sAttribute = sAttribute };
end
function performRelativeSkillRoll(draginfo, rActor, sTargetDesc, nTarget, sAbilityNode, sAttribute)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionAbility.getRelativeSkillRoll(rActor, sTargetDesc, nTarget, sAbilityNode, sAttribute));
end

function getSpellRoll(rActor, sTargetDesc, nTarget, sAbilityNode)
    return { sType = "ability", sDesc = "[SPELL]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = sTargetDesc, nTarget = nTarget, sAbilityNode = sAbilityNode };
end
function performSpellRoll(draginfo, rActor, sTargetDesc, nTarget, sAbilityNode)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionAbility.getSpellRoll(rActor, sTargetDesc, nTarget, sAbilityNode));
end

function getPowerRoll(rActor, sTargetDesc, nTarget, sAbilityNode)
    return { sType = "ability", sDesc = "[POWER]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = sTargetDesc, nTarget = nTarget, sAbilityNode = sAbilityNode };
end
function performPowerRoll(draginfo, rActor, sTargetDesc, nTarget, sAbilityNode)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionAbility.getPowerRoll(rActor, sTargetDesc, nTarget, sAbilityNode));
end

function getOtherRoll(rActor, sTargetDesc, nTarget, sAbilityNode)
    return { sType = "ability", sDesc = "[OTHER]", aDice = { "d6","d6","d6" }, nMod = 0, sTargetDesc = sTargetDesc, nTarget = nTarget, sAbilityNode = sAbilityNode };
end
function performOtherRoll(draginfo, rActor, sTargetDesc, nTarget, sAbilityNode)
    ActionsManagerGURPS4e.performAction(draginfo, rActor, ActionAbility.getOtherRoll(rActor, sTargetDesc, nTarget, sAbilityNode));
end
