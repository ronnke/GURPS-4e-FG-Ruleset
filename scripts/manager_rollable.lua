--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

--
-- Roll kinds
--

local function successKind(sName, fnGetRoll, fnPreviewTarget)
	return {
		name = sName,
		roll = function(draginfo, control, node, rActor)
			ActionsManagerGURPS4e.performAction(draginfo, rActor, fnGetRoll(control, node, rActor));
		end,
		preview = function(control, node, rActor)
			local rTarget = fnPreviewTarget and fnPreviewTarget(rActor);
			return ActionsManagerGURPS4e.getRollPreviewText(rActor, fnGetRoll(control, node, rActor), rTarget);
		end,
	};
end

local function abilityKind(sName, sRollKind)
	local function getRoll(node)
		if not sRollKind then
			return AbilityActionManager.getOpeningCheck(DB.getParent(node));
		end
		local rRoll = ActionAbility.getNodeRoll(sRollKind, node);
		rRoll.sGurpsRange = RollRangeManager.getOpeningMode(node);
		return rRoll;
	end
	return {
		name = sName,
		roll = function(draginfo, _, node, rActor)
			local rRoll = getRoll(node);
			if sRollKind then
				rRoll.bGurpsSheetRoll = true;
			end
			ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
		end,
		preview = function(_, node, rActor)
			local rRoll = getRoll(node);
			if not sRollKind then
				return AbilityActionManager.getCheckTooltip(rActor, rRoll);
			end
			return RollRangeManager.addTooltip(ActionsManagerGURPS4e.getRollPreviewText(rActor, rRoll), rRoll);
		end,
	};
end

local function getDefenseTarget(control, node)
	if control.aftereffects then
		return ActorManagerGURPS4e.getBaseDefense(node, control.aftereffects[1]);
	end
	return control.getValue();
end

local function getDefensePreviewTarget(rActor)
	local tTargets = ModifierStack.getTargeting() and TargetingManager.getFullTargets(rActor) or {};
	return #tTargets == 1 and tTargets[1] or nil;
end

local function defenseKind(sName)
	return successKind(sName, function(control, node)
		return ActionDefense.getRoll(sName, getDefenseTarget(control, node));
	end, getDefensePreviewTarget);
end

local function damageKind(sName, fnGetArgs)
	return {
		name = sName,
		roll = function(draginfo, _, node, rActor)
			ActionDamage.performRoll(draginfo, rActor, fnGetArgs(node));
		end,
		preview = function(_, node, rActor)
			return ActionDamage.getPreviewText(rActor, ActionDamage.getRolls(rActor, fnGetArgs(node)));
		end,
	};
end

local function withCurrentText(tKind, fnGetCurrentText)
	local fnPreview = tKind.preview;
	tKind.preview = function(control, node, rActor)
		return fnPreview(control, node, rActor) or fnGetCurrentText(node, rActor);
	end
	return tKind;
end

local function weaponSuccessKind(sName, fnGetRoll, fnPreviewTarget)
	local tKind = successKind(sName, function(_, node, rActor) return fnGetRoll(node, rActor); end, fnPreviewTarget);
	return withCurrentText(tKind, function(node, rActor)
		return ActionsManagerGURPS4e.getCurrentRollText(fnGetRoll(node, rActor));
	end);
end

local function weaponDamageKind(sName, bHalfDamage)
	local function getArgs(nodeMode)
		return DB.getValue(DB.getChild(nodeMode, "..."), "name", ""), DB.getValue(nodeMode, "name", ""), DB.getValue(nodeMode, "damage", ""), bHalfDamage, DB.getPath(nodeMode);
	end
	return withCurrentText(damageKind(sName, getArgs), function(nodeMode, rActor)
		return ActionDamage.getCurrentText(ActionDamage.getRolls(rActor, getArgs(nodeMode)));
	end);
end

local _tKinds = {
	successKind("attribute", function(control) return ActionAbility.getRoll("ATTRIBUTE", control.stat[1], control.getValue()); end),
	abilityKind("skill", "SKILL"),
	abilityKind("spell", "SPELL"),
	abilityKind("power", "POWER"),
	abilityKind("other", "OTHER"),
	abilityKind("linkedability"),
	abilityKind("ability", "ABILITY"),
	{
		name = "abilityaction",
		roll = function(draginfo, _, node) PowerActionManagerCore.performAction(draginfo, node); end,
		preview = function(_, node) return PowerActionManagerCore.getActionTooltip(node); end,
	},
	weaponSuccessKind("melee", function(node, rActor) return ActionMelee.getRoll(rActor, DB.getPath(node)); end),
	weaponSuccessKind("ranged", function(node, rActor) return ActionRanged.getRoll(rActor, DB.getPath(node)); end),
	defenseKind("dodge"),
	defenseKind("parry"),
	defenseKind("block"),
	weaponSuccessKind("weaponparry", function(node) return ActionDefense.getWeaponParryRoll(node); end, getDefensePreviewTarget),

	weaponDamageKind("damage", false),
	weaponDamageKind("halfdamage", true),
	damageKind("thrust", function(node) return ActionDamage.THRUST_NAME, "", DB.getValue(node, "attributes.thrust", ""); end),
	damageKind("swing", function(node) return ActionDamage.SWING_NAME, "", DB.getValue(node, "attributes.swing", ""); end),

	{
		name = "reaction",
		roll = function(draginfo, _, _, rActor) ActionReaction.performRoll(draginfo, rActor); end,
		preview = function(_, _, rActor) return ActionReaction.getPreviewText(rActor); end,
	},
	{
		name = "initiative",
		roll = function(draginfo, _, _, rActor) ActionInitiative.performRoll(draginfo, rActor); end,
		preview = function(_, _, rActor) return ActionInitiative.getPreviewText(rActor); end,
	},
};

function getKind(control)
	for _,tKind in ipairs(_tKinds) do
		if control["rollable_" .. tKind.name] then
			return tKind, false;
		elseif control["rollable_button_" .. tKind.name] then
			return tKind, true;
		end
	end
	return nil, false;
end
