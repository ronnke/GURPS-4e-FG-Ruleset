--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

actions = {
	["dice"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = true },
	["table"] = { sIcon = "action_table" },
	["effect"] = { sIcon = "action_effect", sTargeting = "all" },
	["ability"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = false },
	["resistance"] = { sIcon = "action_roll", bUseModStack = false, bAddMod = false },
	["melee"] = { sIcon = "action_melee", bUseModStack = true, bAddMod = false, sTargeting = "each" },
	["ranged"] = { sIcon = "action_ranged", bUseModStack = true, bAddMod = false, sTargeting = "each" },
	["dodge"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false, sTargeting = "all" },
	["parry"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false, sTargeting = "all" },
	["block"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false, sTargeting = "all" },
	["damage"] = { sIcon = "action_damage", bUseModStack = true, bAddMod = true, sTargeting = "each" },
	["heal"] = { sIcon = "action_heal", bUseModStack = true, bAddMod = true, sTargeting = "each" },
	["reaction"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = true },
	["initiative"] = { bUseModStack = true, bAddMod = true },
	["effectdice"] = { sIcon = "action_effect", bAddMod = true },
	["injuryroll"] = { sIcon = "action_roll", bAddMod = false },
	["injuryrollmanual"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = false },
};

languages = {};

currencies = {
	{ name = "$", weight = 0.0, value = 1 },
};
currencyDefault = "$";

function onInit()
	CombatListManager.registerStandardInitSupport();

	GameSystem.registerStandardDeathMarkersGURPS();

	VisionManager.addVisionType(Interface.getString("vision_nightvision"), "nightvision");
end

function registerStandardDeathMarkersGURPS()
	ImageDeathMarkerManager.setEnabled(true);

	ImageDeathMarkerManager.registerGetCreatureTypeFunction(GameSystem.getCreatureTypeGURPS);
	ImageDeathMarkerManager.registerCreatureTypes(DataCommon and DataCommon.creaturetype);
end

function getCreatureTypeGURPS()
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
