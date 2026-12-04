-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Replaces CoreRPG's GameSystem script, whose tables other CoreRPG managers read while loading.
-- Keep CoreRPG's entries in step when CoreRPG changes.

-- Ruleset action types
actions = {
  ["dice"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = true },
  ["table"] = { sIcon = "action_table", },
  ["effect"] = { sIcon = "action_effect", sTargeting = "all" },
  ["ability"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = false },
  ["melee"] = { sIcon = "action_melee", bUseModStack = true, bAddMod = false, sTargeting = "each" },
  ["ranged"] = { sIcon = "action_ranged", bUseModStack = true, bAddMod = false, sTargeting = "each" },
  ["dodge"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false },
  ["parry"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false },
  ["block"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false },
  ["damage"] = { sIcon = "action_damage", bUseModStack = true, bAddMod = true, sTargeting = "each"},
  ["reaction"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = true },
  ["initiative"] = { bUseModStack = true, bAddMod = true },
  -- Effect dice thrown by the ruleset (ActionDamage.throwEffectDice). No modifier box.
  ["effectdice"] = { sIcon = "action_effect", bAddMod = true },
};

languages = { };

currencies = { 
	{ name = "$", weight = 0.0, value = 1 },
};
currencyDefault = "$";

function onInit()
	CombatListManager.registerStandardInitSupport();

	GameSystem.registerStandardDeathMarkersGURPS()

	VisionManager.addVisionType(Interface.getString("vision_nightvision"), "nightvision");
end

function registerStandardDeathMarkersGURPS()
	ImageDeathMarkerManager.setEnabled(true);

	ImageDeathMarkerManager.registerGetCreatureTypeFunction(GameSystem.getCreatureTypeGURPS);
	ImageDeathMarkerManager.registerCreatureTypes(DataCommon and DataCommon.creaturetype);
end

function getCreatureTypeGURPS(rActor)
	return DataCommon.creaturedefaulttype;
end

function getCharSelectDetailHost(nodeChar)
  return "Points: " .. DB.getValue(nodeChar, "pointtotals.totalpoints", 0);
end

function requestCharSelectDetailClient()
  return "name,#pointtotals.totalpoints,#pointtotals.unspentpoints";
end

function receiveCharSelectDetailClient(vDetails)
  return vDetails[1], "Points: " .. vDetails[2] .. "\n" .. "Unspent Points: " .. vDetails[3];
end

function getDistanceUnitsPerGrid()
  return 1;
end
