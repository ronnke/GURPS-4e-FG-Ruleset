--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

actions = {
	["dice"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = true },
	["table"] = { sIcon = "action_table" },
	["effect"] = { sIcon = "action_effect", sTargeting = "all" },
	["ability"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = false },
	["melee"] = { sIcon = "action_melee", bUseModStack = true, bAddMod = false, sTargeting = "each" },
	["ranged"] = { sIcon = "action_ranged", bUseModStack = true, bAddMod = false, sTargeting = "each" },
	["dodge"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false, sTargeting = "all" },
	["parry"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false, sTargeting = "all" },
	["block"] = { sIcon = "action_defense", bUseModStack = true, bAddMod = false, sTargeting = "all" },
	["damage"] = { sIcon = "action_damage", bUseModStack = true, bAddMod = true, sTargeting = "each" },
	["cost"] = { sIcon = "action_cost", bAddMod = true, sTargeting = "each" },
	["gain"] = { sIcon = "action_heal", bUseModStack = true, bAddMod = true, sTargeting = "each" },
	["heal"] = { sIcon = "action_heal", bUseModStack = true, bAddMod = true, sTargeting = "each" },
	["reaction"] = { sIcon = "action_roll", bUseModStack = true, bAddMod = true },
	["initiative"] = { bUseModStack = true, bAddMod = true },
	["followup"] = { sIcon = "action_roll", bAddMod = true },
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
	ActorDisplayManager.setDisplayCallback("initresult", "combatlist", GameSystem.addActorDisplaySpeed);
	CombatManager.addAllCombatantFieldChangeHandler("speed", "onUpdate", CombatListManager.onInitResultUpdate);

	GameSystem.registerStandardDeathMarkersGURPS();

	VisionManager.addVisionType(Interface.getString("vision_nightvision"), "nightvision");
	VisionManager.addVisionType(Interface.getString("vision_infravision"), "infravision");
end

function addActorDisplaySpeed(cDisplay, rActor)
	CombatListManager.addActorDisplayDefaultInitResult(cDisplay, rActor);

	local wgt = cDisplay and cDisplay.findWidget("initresult");
	if wgt then
		wgt.setText(string.format("%g", DB.getValue(ActorManager.getCTNode(rActor), "speed", 0)));
	end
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
	return string.format(Interface.getString("char_select_points"), DB.getValue(nodeChar, "pointtotals.totalpoints", 0));
end

function requestCharSelectDetailClient()
	return "name,#pointtotals.totalpoints,#pointtotals.unspentpoints";
end

function receiveCharSelectDetailClient(vDetails)
	return vDetails[1], string.format("%s\n%s", string.format(Interface.getString("char_select_points"), vDetails[2]),
		string.format(Interface.getString("char_select_unspentpoints"), vDetails[3]));
end

function getDistanceUnitsPerGrid()
	return 1;
end
