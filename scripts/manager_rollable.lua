-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- The rolls a sheet or tracker control can make. A control picks its kind with a <rollable_KIND /> tag
-- (double-click) or a <rollable_button_KIND /> tag (press). Each kind says how to roll it and how to preview it.

-- fnGetRoll(control, node, rActor) returns the roll, or nil when there is none to make.
local function successKind(sName, fnGetRoll)
	return {
		name = sName,
		roll = function(draginfo, control, node, rActor)
			ActionsManagerGURPS4e.performAction(draginfo, rActor, fnGetRoll(control, node, rActor));
		end,
		preview = function(control, node, rActor)
			return ActionsManagerGURPS4e.getRollPreviewText(rActor, fnGetRoll(control, node, rActor));
		end,
	};
end

-- fnGetArgs(node) returns the weapon, mode, damage, whether it is halved, and the mode's path.
local function damageKind(sName, fnGetArgs)
	return {
		name = sName,
		roll = function(draginfo, control, node, rActor)
			ActionDamage.performRoll(draginfo, rActor, fnGetArgs(node));
		end,
		preview = function(control, node, rActor)
			return ActionDamage.getPreviewText(rActor, ActionDamage.getRolls(rActor, fnGetArgs(node)));
		end,
	};
end

local function getAbilityArgs(node)
	return DB.getValue(node, "name", ""), DB.getValue(node, "level", ""), DB.getPath(node);
end

-- A defense shown after effects rolls the defense as written: the roll applies the effects.
local function getDefenseTarget(control, node)
	if control.aftereffects then
		return ActorManagerGURPS4e.getBaseDefense(node, control.aftereffects[1]);
	end
	return control.getValue();
end

-- nil for a weapon that can't parry.
local function getWeaponParryRoll(control, node, rActor)
	local nParry, sFlags = ManagerGURPS4e.getParryTarget(DB.getValue(node, "parry", ""), DB.getValue(node, "level", 0));
	if not nParry then
		return nil;
	end
	local sMode = DB.getValue(node, "name", "");
	return ActionDefense.getWeaponParryRoll(rActor, DB.getValue(DB.getChild(node, "..."), "name", ""), sMode, sMode, tostring(nParry) .. sFlags);
end

local function getWeaponDamageArgs(node, bHalfDamage)
	return DB.getValue(DB.getChild(node, "..."), "name", ""), DB.getValue(node, "name", ""), DB.getValue(node, "damage", ""), bHalfDamage, DB.getPath(node);
end

local KINDS = {
	successKind("attribute", function(control, node, rActor) return ActionAbility.getAttributeRoll(rActor, control.stat[1], control.getValue()); end),
	successKind("skill", function(control, node, rActor) return ActionAbility.getSkillRoll(rActor, getAbilityArgs(node)); end),
	successKind("spell", function(control, node, rActor) return ActionAbility.getSpellRoll(rActor, getAbilityArgs(node)); end),
	successKind("power", function(control, node, rActor) return ActionAbility.getPowerRoll(rActor, getAbilityArgs(node)); end),
	successKind("other", function(control, node, rActor) return ActionAbility.getOtherRoll(rActor, getAbilityArgs(node)); end),
	successKind("ability", function(control, node, rActor) return ActionAbility.getAbilityRoll(rActor, getAbilityArgs(node)); end),
	successKind("melee", function(control, node, rActor) return ActionMelee.getRoll(rActor, DB.getPath(node)); end),
	successKind("ranged", function(control, node, rActor) return ActionRanged.getRoll(rActor, DB.getPath(node)); end),
	successKind("dodge", function(control, node, rActor) return ActionDefense.getDodgeRoll(rActor, getDefenseTarget(control, node)); end),
	successKind("parry", function(control, node, rActor) return ActionDefense.getParryRoll(rActor, getDefenseTarget(control, node)); end),
	successKind("block", function(control, node, rActor) return ActionDefense.getBlockRoll(rActor, getDefenseTarget(control, node)); end),
	successKind("weaponparry", getWeaponParryRoll),

	damageKind("damage", function(node) return getWeaponDamageArgs(node, false); end),
	damageKind("halfdamage", function(node) return getWeaponDamageArgs(node, true); end),
	damageKind("thrust", function(node) return ActionDamage.THRUST_NAME, "", DB.getValue(DB.getChild(node, "attributes"), "thrust", ""); end),
	damageKind("swing", function(node) return ActionDamage.SWING_NAME, "", DB.getValue(DB.getChild(node, "attributes"), "swing", ""); end),

	{
		name = "reaction",
		roll = function(draginfo, control, node, rActor) ActionReaction.performRoll(draginfo, rActor); end,
		preview = function(control, node, rActor) return ActionReaction.getPreviewText(rActor); end,
	},
	{
		name = "initiative",
		roll = function(draginfo, control, node, rActor) ActionInitiative.performRoll(draginfo, rActor); end,
		preview = function(control, node, rActor) return ActionInitiative.getPreviewText(rActor); end,
	},
};

-- Returns the control's kind, and whether a press rolls it where a double-click otherwise would.
function getKind(control)
	for _,tKind in ipairs(KINDS) do
		if control["rollable_" .. tKind.name] then
			return tKind, false;
		elseif control["rollable_button_" .. tKind.name] then
			return tKind, true;
		end
	end
	return nil, false;
end
