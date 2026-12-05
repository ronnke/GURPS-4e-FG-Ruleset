--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

COLOR_RESOURCE_MAX = "008000";
COLOR_RESOURCE_MIN = "C11B17";
COLOR_RESOURCE_USED = "AF7817";

-- Attributes that skills are based on, by sheet field
local _tSkillBasisAttributes = {
	["strength"] = "ST",
	["dexterity"] = "DX",
	["intelligence"] = "IQ",
	["health"] = "HT",
	["will"] = "Will",
	["perception"] = "Per",
};

-- Fields and lists whose points count toward the character's point totals
local _tPointFields = {
	"attributes.strength_points", "attributes.dexterity_points", "attributes.intelligence_points",
	"attributes.health_points", "attributes.hitpoints_points", "attributes.will_points",
	"attributes.perception_points", "attributes.fatiguepoints_points", "attributes.basicspeed_points",
	"attributes.basicmove_points", "traits.tl_points",
};
local _tTraitPointLists = {
	"traits.adslist", "traits.perkslist", "traits.disadslist", "traits.quirkslist",
	"traits.languagelist", "traits.culturalfamiliaritylist",
};
local _tAbilityPointLists = {
	"abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist",
};

function onInit()
	ItemManager.setCustomCharAdd(CharManager.onCharItemAdd);
	ItemManager.setCustomCharRemove(CharManager.onCharItemDelete);

	if Session.IsHost then
		CharInventoryManager.enableInventoryUpdates();
		CharInventoryManager.enableSimpleLocationHandling();
	end
end

function onTabletopInit()
	if not Session.IsHost then
		return;
	end

	-- One handler per attribute field
	for sAttribute in pairs(_tSkillBasisAttributes) do
		DB.addHandler("charsheet.*.attributes." .. sAttribute, "onUpdate", CharManager.onAttributeChanged);
	end
	DB.addHandler("npc.*.attributes.strength", "onUpdate", CharManager.onNPCStrengthChanged);
	DB.addHandler(CombatManager.CT_LIST .. ".*.attributes.strength", "onUpdate", CharManager.onNPCStrengthChanged);

	for _,sField in ipairs({ "min_level", "max_level", "resource_level" }) do
		DB.addHandler("charsheet.*.traits.resourcelist.*." .. sField, "onUpdate", CharManager.onResourceChanged);
	end

	CharManager.registerPointHandlers();
end

function setValueIfChanged(node, sField, sType, vValue)
	if DB.getValue(node, sField) ~= vValue then
		DB.setValue(node, sField, sType, vValue);
	end
end

--
-- Sheet contents
--

function hasAdvantages(nodeChar)
	return DB.getChildCount(nodeChar, "traits.adslist") > 0;
end

function hasPerks(nodeChar)
	return DB.getChildCount(nodeChar, "traits.perkslist") > 0;
end

function hasDisadvantages(nodeChar)
	return DB.getChildCount(nodeChar, "traits.disadslist") > 0;
end

function hasQuirks(nodeChar)
	return DB.getChildCount(nodeChar, "traits.quirkslist") > 0;
end

function hasFeatures(nodeChar)
	return DB.getChildCount(nodeChar, "traits.featureslist") > 0;
end

function hasMeleeWeapons(nodeChar)
	return DB.getChildCount(nodeChar, "combat.meleecombatlist") > 0;
end

function hasRangedWeapons(nodeChar)
	return DB.getChildCount(nodeChar, "combat.rangedcombatlist") > 0;
end

function hasDefenses(nodeChar)
	return DB.getChildCount(nodeChar, "combat.defenseslist") > 0;
end

function addTrait(nodeChar, nodeTrait)
	CharTraitManager.addTrait(nodeChar, nodeTrait);
end

function addAbility(nodeChar, nodeAbility)
	CharAbilityManager.addAbility(nodeChar, nodeAbility);
end

-- An item that adds combat entries is equipped (carried = 2), so they show on the Combat tab
function onCharItemAdd(nodeItem)
	local bCombat = CharCombatManager.addItem(nodeItem);
	DB.setValue(nodeItem, "carried", "number", bCombat and 2 or 1);
	CharCombatManager.onCarriedChanged(nodeItem);
end

function onCharItemDelete(nodeItem)
	CharCombatManager.removeItem(nodeItem);
end

--
-- Attributes
--

-- An actor with no ST keeps the thrust and swing written on its sheet
function setBasicDamageFromST(nodeActor, nST)
	if (nST or 0) <= 0 then
		return false;
	end
	CharCombatManager.setBasicDamage(nodeActor, DamageManagerGURPS4e.getThrust(nST), DamageManagerGURPS4e.getSwing(nST));
	return true;
end

function onStrengthChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	local nST = DB.getValue(nodeField, "", 0);
	if CharManager.setBasicDamageFromST(nodeChar, nST) then
		local sBasicLift = CharEncumbranceManagerGURPS4e.formatWeight(CharEncumbranceManagerGURPS4e.calcBasicLift(nST));
		CharManager.setValueIfChanged(nodeChar, "attributes.basiclift", "string", sBasicLift);
	end
end

function onNPCStrengthChanged(nodeField)
	local nodeActor = DB.getChild(nodeField, "...");
	if not ActorManager.isPC(ActorManager.resolveActor(nodeActor)) then
		CharManager.setBasicDamageFromST(nodeActor, DB.getValue(nodeField, "", 0));
	end
end

-- A PC's ST also sets thrust, swing and Basic Lift, before the skills based on it
function onAttributeChanged(nodeField)
	local sAttribute = DB.getName(nodeField);
	if sAttribute == "strength" then
		CharManager.onStrengthChanged(nodeField);
	end
	CharAbilityManager.reconcileAbilitiesBasedOn(DB.getChild(nodeField, "..."), _tSkillBasisAttributes[sAttribute]);
end

--
-- Resources: a maximum that is not above the minimum means no maximum
--

function onResourceChanged(nodeField)
	local nodeResource = DB.getParent(nodeField);
	local nLevel = DB.getValue(nodeResource, "resource_level", 0);
	local nMin = DB.getValue(nodeResource, "min_level", 0);
	local nMax = DB.getValue(nodeResource, "max_level", 0);

	if nLevel < nMin then
		DB.setValue(nodeResource, "resource_level", "number", nMin);
	elseif (nMax > nMin) and (nLevel > nMax) then
		DB.setValue(nodeResource, "resource_level", "number", nMax);
	end
end

function getResourceColor(nodeResource)
	if not nodeResource then
		return nil;
	end

	local nLevel = DB.getValue(nodeResource, "resource_level", 0);
	local nMin = DB.getValue(nodeResource, "min_level", 0);
	local nMax = DB.getValue(nodeResource, "max_level", 0);

	if (nMax > nMin) and (nLevel >= nMax) then
		return CharManager.COLOR_RESOURCE_MAX;
	elseif nLevel <= nMin then
		return CharManager.COLOR_RESOURCE_MIN;
	end
	return CharManager.COLOR_RESOURCE_USED;
end

--
-- Point totals
--

function registerPointHandlers()
	for _,sField in ipairs(_tPointFields) do
		DB.addHandler("charsheet.*." .. sField, "onUpdate", CharManager.onPointsChanged);
	end
	for _,sList in ipairs(_tTraitPointLists) do
		DB.addHandler("charsheet.*." .. sList .. ".*.points", "onUpdate", CharManager.onPointsChanged);
		DB.addHandler("charsheet.*." .. sList, "onChildDeleted", CharManager.onPointsChanged);
	end
	for _,sList in ipairs(_tAbilityPointLists) do
		DB.addHandler("charsheet.*." .. sList, "onChildDeleted", CharManager.onPointsChanged);
	end
end

function getCharNodeFromChild(node)
	local sCharPath = DB.getPath(node):match("^(charsheet%.[^%.]+)");
	return sCharPath and DB.findNode(sCharPath);
end

function onPointsChanged(node)
	local nodeChar = CharManager.getCharNodeFromChild(node);
	if nodeChar then
		CharManager.updatePointsTotal(nodeChar);
	end
end

local function sumListPoints(nodeChar, sList)
	local nTotal = 0;
	for _,node in ipairs(DB.getChildList(nodeChar, sList)) do
		nTotal = nTotal + DB.getValue(node, "points", 0);
	end
	return nTotal;
end

function updatePointsTotal(nodeChar)
	local nAttributes, nNegativeAttributes = 0, 0;
	for _,sField in ipairs(_tPointFields) do
		local nPoints = DB.getValue(nodeChar, sField, 0);
		nAttributes = nAttributes + nPoints;
		if nPoints < 0 then
			nNegativeAttributes = nNegativeAttributes + nPoints;
		end
	end

	local nAds = sumListPoints(nodeChar, "traits.culturalfamiliaritylist")
			+ sumListPoints(nodeChar, "traits.languagelist")
			+ sumListPoints(nodeChar, "traits.adslist");
	local nPerks = sumListPoints(nodeChar, "traits.perkslist");
	local nDisads = sumListPoints(nodeChar, "traits.disadslist");
	local nQuirks = sumListPoints(nodeChar, "traits.quirkslist");
	local nSkills = sumListPoints(nodeChar, "abilities.skilllist");
	local nSpells = sumListPoints(nodeChar, "abilities.spelllist");
	local nPowers = sumListPoints(nodeChar, "abilities.powerlist");
	local nOthers = sumListPoints(nodeChar, "abilities.otherlist");

	local nTotalDisads = nDisads + nQuirks + nNegativeAttributes;
	local sDisadSummary = string.format("%d", nDisads);
	if nDisads ~= nTotalDisads then
		sDisadSummary = string.format("%d (%d)", nDisads, nTotalDisads);
	end

	CharManager.setValueIfChanged(nodeChar, "pointtotals.attributes", "number", nAttributes);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.ads", "number", nAds + nPerks);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.perks", "number", nPerks);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.disads", "number", nDisads);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.quirks", "number", nQuirks);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.totaldisads", "number", nTotalDisads);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.disadsummary", "string", sDisadSummary);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.skills", "number", nSkills);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.spells", "number", nSpells);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.powers", "number", nPowers);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.others", "number", nOthers);
	CharManager.setValueIfChanged(nodeChar, "pointtotals.totalpoints", "number",
			nAttributes + nAds + nPerks + nDisads + nQuirks + nSkills + nSpells + nPowers + nOthers);
end
