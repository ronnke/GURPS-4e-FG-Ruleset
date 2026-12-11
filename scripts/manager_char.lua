--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

COLOR_RESOURCE_MAX = "008000";
COLOR_RESOURCE_MIN = "C11B17";
COLOR_RESOURCE_USED = "AF7817";

local _tSkillBasisAttributes = {
	["strength"] = "ST",
	["dexterity"] = "DX",
	["intelligence"] = "IQ",
	["health"] = "HT",
	["will"] = "Will",
	["perception"] = "Per",
};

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

local _tPCDerivedFields = { "thrust", "swing", "basiclift" };
local _tNPCDerivedFields = { "thrust", "swing" };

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

	for sAttribute in pairs(_tSkillBasisAttributes) do
		DB.addHandler("charsheet.*.attributes." .. sAttribute, "onUpdate", CharManager.onAttributeChanged);
	end
	DB.addHandler("npc.*.attributes.strength", "onUpdate", CharManager.onNPCStrengthChanged);
	DB.addHandler(CombatManager.CT_LIST .. ".*.attributes.strength", "onUpdate", CharManager.onNPCStrengthChanged);
	CharManager.rememberDerivedSTs();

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
	return CharTraitManager.addTrait(nodeChar, nodeTrait);
end

function addAbility(nodeChar, nodeAbility)
	return CharAbilityManager.addAbility(nodeChar, nodeAbility);
end

function onCharItemAdd(nodeItem)
	local bCombat = CharCombatManager.addItem(DB.getChild(nodeItem, "..."), nodeItem, true);
	DB.setValue(nodeItem, "carried", "number", bCombat and 2 or 1);
	CharCombatManager.onCarriedChanged(nodeItem);
end

function onCharItemDelete(nodeItem)
	CharCombatManager.removeItem(nodeItem);
end

--
-- Attributes
--

function getDerivedFromST(sField, nST)
	if sField == "thrust" then
		return DamageManagerGURPS4e.getThrust(nST);
	elseif sField == "swing" then
		return DamageManagerGURPS4e.getSwing(nST);
	end
	return CharEncumbranceManagerGURPS4e.formatWeight(CharEncumbranceManagerGURPS4e.calcBasicLift(nST));
end

function isDerivedFromST(nodeActor, tFields, nST)
	for _,sField in ipairs(tFields) do
		local sValue = DB.getValue(nodeActor, "attributes." .. sField, "");
		if (sValue ~= "") and (sValue ~= CharManager.getDerivedFromST(sField, nST)) then
			return false;
		end
	end
	return true;
end

function rememberDerivedST(nodeActor, tFields)
	if DB.getValue(nodeActor, "attributes.derivedst", 0) > 0 then
		return;
	end
	local nST = DB.getValue(nodeActor, "attributes.strength", 0);
	if (nST > 0) and CharManager.isDerivedFromST(nodeActor, tFields, nST) then
		DB.setValue(nodeActor, "attributes.derivedst", "number", nST);
	end
end

function rememberDerivedSTs()
	for _,nodeChar in ipairs(DB.getChildList("charsheet")) do
		CharManager.rememberDerivedST(nodeChar, _tPCDerivedFields);
	end
	for _,nodeNPC in ipairs(DB.getChildList("npc")) do
		CharManager.rememberDerivedST(nodeNPC, _tNPCDerivedFields);
	end
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		if not ActorManager.isPC(nodeCT) then
			CharManager.rememberDerivedST(nodeCT, _tNPCDerivedFields);
		end
	end
end

function updateDerivedFromST(nodeActor, nST, tFields)
	if nST <= 0 then
		return;
	end
	local nPreviousST = DB.getValue(nodeActor, "attributes.derivedst", 0);
	local tValues = {};
	for _,sField in ipairs(tFields) do
		local sValue = DB.getValue(nodeActor, "attributes." .. sField, "");
		if (sValue == "") or ((nPreviousST > 0) and (sValue == CharManager.getDerivedFromST(sField, nPreviousST))) then
			sValue = CharManager.getDerivedFromST(sField, nST);
		end
		tValues[sField] = sValue;
	end
	CharCombatManager.setBasicDamage(nodeActor, tValues.thrust, tValues.swing);
	if tValues.basiclift then
		CharManager.setValueIfChanged(nodeActor, "attributes.basiclift", "string", tValues.basiclift);
	end
	CharManager.setValueIfChanged(nodeActor, "attributes.derivedst", "number", nST);
end

function onStrengthChanged(nodeField)
	CharManager.updateDerivedFromST(DB.getChild(nodeField, "..."), DB.getValue(nodeField, "", 0), _tPCDerivedFields);
end

function onNPCStrengthChanged(nodeField)
	local nodeActor = DB.getChild(nodeField, "...");
	if not ActorManager.isPC(ActorManager.resolveActor(nodeActor)) then
		CharManager.updateDerivedFromST(nodeActor, DB.getValue(nodeField, "", 0), _tNPCDerivedFields);
	end
end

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
	for _,tLists in ipairs({ _tTraitPointLists, _tAbilityPointLists }) do
		for _,sList in ipairs(tLists) do
			DB.addHandler("charsheet.*." .. sList .. ".*.points", "onUpdate", CharManager.onPointsChanged);
			DB.addHandler("charsheet.*." .. sList, "onChildDeleted", CharManager.onPointsChanged);
		end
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
