--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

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

	for _,sField in ipairs({ "min_level", "max_level", "resource_level" }) do
		DB.addHandler("charsheet.*.traits.resourcelist.*." .. sField, "onUpdate", ResourceManager.onResourceChanged);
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

local function hasCombatEntries(nodeChar, sList)
	if not ActorManager.isPC(nodeChar) then
		return DB.getChildCount(nodeChar, sList) > 0;
	end
	for _,nodeEntry in ipairs(DB.getChildList(nodeChar, sList)) do
		if CharCombatManager.isEntryVisible(nodeChar, nodeEntry) then
			return true;
		end
	end
	return false;
end

function hasMeleeWeapons(nodeChar)
	return hasCombatEntries(nodeChar, "combat.meleecombatlist");
end

function hasRangedWeapons(nodeChar)
	return hasCombatEntries(nodeChar, "combat.rangedcombatlist");
end

function hasDefenses(nodeChar)
	return hasCombatEntries(nodeChar, "combat.defenseslist");
end

-- CoreRPG also calls this for an item added to a treasure parcel
function onCharItemAdd(nodeItem)
	local nodeChar = DB.getChild(nodeItem, "...");
	if not ActorManager.isPC(nodeChar) then
		return;
	end

	local bCombat = CharCombatManager.addItem(nodeChar, nodeItem, true);
	DB.setValue(nodeItem, "carried", "number", bCombat and 2 or 1);
	CharCombatManager.onCarriedChanged(nodeItem);
end

function onCharItemDelete(nodeItem)
	CharCombatManager.removeItem(nodeItem);
end

--
-- Attributes
--

local function setBasicDamageFromST(nodeActor, nST)
	if (nST or 0) <= 0 then
		return false;
	end
	CharCombatManager.setBasicDamage(nodeActor, DamageManager.getThrust(nST), DamageManager.getSwing(nST));
	return true;
end

local function onStrengthChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	local nST = DB.getValue(nodeField, "", 0);
	if setBasicDamageFromST(nodeChar, nST) then
		local sBasicLift = CharEncumbranceManagerGURPS4e.formatWeight(CharEncumbranceManagerGURPS4e.calcBasicLift(nST));
		CharManager.setValueIfChanged(nodeChar, "attributes.basiclift", "string", sBasicLift);
	end
end

function onNPCStrengthChanged(nodeField)
	local nodeActor = DB.getChild(nodeField, "...");
	if not ActorManager.isPC(ActorManager.resolveActor(nodeActor)) then
		setBasicDamageFromST(nodeActor, DB.getValue(nodeField, "", 0));
	end
end

function onAttributeChanged(nodeField)
	local sAttribute = DB.getName(nodeField);
	if sAttribute == "strength" then
		onStrengthChanged(nodeField);
	end
	CharAbilityManager.reconcileAbilitiesBasedOn(DB.getChild(nodeField, "..."), _tSkillBasisAttributes[sAttribute]);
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

local function getCharNodeFromChild(node)
	local sCharPath = DB.getPath(node):match("^(charsheet%.[^%.]+)");
	return sCharPath and DB.findNode(sCharPath);
end

function onPointsChanged(node)
	local nodeChar = getCharNodeFromChild(node);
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
