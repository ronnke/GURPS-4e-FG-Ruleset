-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

COLOR_RESOURCE_MAX = "008000";
COLOR_RESOURCE_MIN = "C11B17";
COLOR_RESOURCE_USED = "AF7817";

function onInit()
	ItemManager.setCustomCharAdd(onCharItemAdd);
	ItemManager.setCustomCharRemove(onCharItemDelete);

	if Session.IsHost then
		CharInventoryManager.enableInventoryUpdates();
		CharInventoryManager.enableSimpleLocationHandling();
	end
end

function onTabletopInit()
	if Session.IsHost then
		DB.addHandler("charsheet.*.attributes.strength", "onUpdate", CharManager.onStrengthChanged);
		DB.addHandler("npc.*.attributes.strength", "onUpdate", CharManager.onNPCStrengthChanged);
		DB.addHandler(CombatManager.CT_LIST .. ".*.attributes.strength", "onUpdate", CharManager.onNPCStrengthChanged);
		DB.addHandler("charsheet.*.attributes.dexterity", "onUpdate", CharManager.onDexterityChanged);
		DB.addHandler("charsheet.*.attributes.intelligence", "onUpdate", CharManager.onIntelligenceChanged);
		DB.addHandler("charsheet.*.attributes.health", "onUpdate", CharManager.onHealthChanged);
		DB.addHandler("charsheet.*.attributes.hitpoints", "onUpdate", CharManager.onHitPointsChanged);
		DB.addHandler("charsheet.*.attributes.will", "onUpdate", CharManager.onWillChanged);
		DB.addHandler("charsheet.*.attributes.perception", "onUpdate", CharManager.onPerceptionChanged);
		DB.addHandler("charsheet.*.attributes.fatiguepoints", "onUpdate", CharManager.onFatiguePointsChanged);

		DB.addHandler("charsheet.*.traits.resourcelist.*.min_level", "onUpdate", CharManager.onResourceChanged);
		DB.addHandler("charsheet.*.traits.resourcelist.*.max_level", "onUpdate", CharManager.onResourceChanged);
		DB.addHandler("charsheet.*.traits.resourcelist.*.resource_level", "onUpdate", CharManager.onResourceChanged);

		DB.addHandler("charsheet.*.attributes.injury", "onUpdate", CharManager.onInjuryChanged);
		DB.addHandler("charsheet.*.attributes.fatigue", "onUpdate", CharManager.onFatigueChanged);

		CharManager.registerPointHandlers();
	end
end

-- Point fields that count toward the character's point totals.
local _tPointFields = {
	"attributes.strength_points", "attributes.dexterity_points", "attributes.intelligence_points",
	"attributes.health_points", "attributes.hitpoints_points", "attributes.will_points",
	"attributes.perception_points", "attributes.fatiguepoints_points", "attributes.basicspeed_points",
	"attributes.basicmove_points", "traits.tl_points",
};
-- Lists whose entries' points count toward the totals. CharAbilityManager handles ability point changes.
local _tTraitPointLists = {
	"traits.adslist", "traits.perkslist", "traits.disadslist", "traits.quirkslist",
	"traits.languagelist", "traits.culturalfamiliaritylist",
};
local _tAbilityPointLists = {
	"abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist",
};

-- Host only: keep the point totals current when any point value changes or an entry is removed.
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

-- The charsheet record a node belongs to (charsheet.<id>), or nil.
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

function hasAdvantages(nodeChar)
	return DB.getChildCount(nodeChar, "traits.adslist") > 0
end

function hasPerks(nodeChar)
	return DB.getChildCount(nodeChar, "traits.perkslist") > 0
end

function hasDisadvantages(nodeChar)
	return DB.getChildCount(nodeChar, "traits.disadslist") > 0
end

function hasQuirks(nodeChar)
	return DB.getChildCount(nodeChar, "traits.quirkslist") > 0
end

function hasFeatures(nodeChar)
	return DB.getChildCount(nodeChar, "traits.featureslist") > 0
end

function hasMeleeWeapons(nodeChar)
	return DB.getChildCount(nodeChar, "combat.meleecombatlist") > 0
end

function hasRangedWeapons(nodeChar)
	return DB.getChildCount(nodeChar, "combat.rangedcombatlist") > 0
end

function hasDefenses(nodeChar)
	return DB.getChildCount(nodeChar, "combat.defenseslist") > 0
end

function addTrait(nodeChar, nodeTrait)
	CharTraitManager.addTrait(nodeChar, nodeTrait);
end

function addAbility(nodeChar, nodeAbility)
	CharAbilityManager.addAbility(nodeChar, nodeAbility);
end

-- A new item is carried, as in CoreRPG. One that adds combat entries is equipped, so they show on
-- the Combat tab.
function onCharItemAdd(nodeItem)
	local bCombat = CharCombatManager.addItem(nodeItem);
	DB.setValue(nodeItem, "carried", "number", bCombat and 2 or 1);
	CharCombatManager.onCarriedChanged(DB.getChild(nodeItem, "carried"));
end

function onCharItemDelete(nodeItem)
	CharCombatManager.removeItem(nodeItem);
end

-- Writes a field only when its value changes, so update handlers don't fire for nothing.
function setValueIfChanged(node, sField, sType, vValue)
	if DB.getValue(node, sField) ~= vValue then
		DB.setValue(node, sField, sType, vValue);
	end
end

-- Thrust and swing follow ST [B16]. An actor with no ST keeps what is written on its sheet.
function setBasicDamageFromST(nodeActor, nST)
	if (nST or 0) <= 0 then
		return false;
	end
	CharCombatManager.setBasicDamage(nodeActor, ManagerGURPS4e.getItemThrust(nST), ManagerGURPS4e.getItemSwing(nST));
	return true;
end

-- ST changed on an NPC record or CT entry. A PC's ST is handled by onStrengthChanged.
function onNPCStrengthChanged(nodeField)
	local nodeActor = DB.getChild(nodeField, "...");
	if ActorManager.isPC(ActorManager.resolveActor(nodeActor)) then
		return;
	end
	CharManager.setBasicDamageFromST(nodeActor, DB.getValue(nodeField, "", 0));
end

function onStrengthChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	local nST = DB.getValue(nodeField, "", 0);
	if CharManager.setBasicDamageFromST(nodeChar, nST) then
		CharManager.setValueIfChanged(nodeChar, "attributes.basiclift", "string", CharEncumbranceManagerGURPS4e.formatWeight(CharEncumbranceManagerGURPS4e.calcBasicLift(nST)));
	end
	CharAbilityManager.reconcileAbilitiesBasedOn(nodeChar, "ST");
end

function onDexterityChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	CharAbilityManager.reconcileAbilitiesBasedOn(nodeChar, "DX");
end

function onIntelligenceChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	CharAbilityManager.reconcileAbilitiesBasedOn(nodeChar, "IQ");
end

function onHealthChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	CharAbilityManager.reconcileAbilitiesBasedOn(nodeChar, "HT");
end

function onPerceptionChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	CharAbilityManager.reconcileAbilitiesBasedOn(nodeChar, "Per");
end

function onWillChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	CharAbilityManager.reconcileAbilitiesBasedOn(nodeChar, "Will");
end

function onHitPointsChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	ActionDamage.updateDamage(nodeChar);
end

function onFatiguePointsChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	ActionFatigue.updateFatigue(nodeChar);
end

function onResourceChanged(nodeField)
	local nodeResource = DB.getChild(nodeField, "..");
	local resourceLevel = DB.getValue(nodeResource, "resource_level", 0);

	local min = DB.getValue(nodeResource, "min_level", 0);
	if min and resourceLevel < min then
		DB.setValue(nodeResource, "resource_level", "number", min);
		return;
	end

	-- A maximum of 0 (or one not above the minimum) means the resource has no maximum.
	local max = DB.getValue(nodeResource, "max_level", 0);
	if max > min and resourceLevel > max then
		DB.setValue(nodeResource, "resource_level", "number", max);
		return;
	end
end

function onInjuryChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	ActionDamage.updateDamage(nodeChar);
end

function onFatigueChanged(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	ActionFatigue.updateFatigue(nodeChar);
end

function getResourceColor(nodeResource)
	if not nodeResource then return end;

	local resourceLevel = DB.getValue(nodeResource, "resource_level", 0);

	local min = DB.getValue(nodeResource, "min_level", 0);
	local max = DB.getValue(nodeResource, "max_level", 0);
	local bHasMax = max > min;

	if bHasMax and resourceLevel >= max then
		return COLOR_RESOURCE_MAX
	end

	if resourceLevel <= min then
		return COLOR_RESOURCE_MIN
	end

	return COLOR_RESOURCE_USED;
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
	-- Total disadvantages include quirks and negative attributes.
	local nTotalDisads = nDisads + nQuirks + nNegativeAttributes;

	local sDisadSummary = string.format("%d", nDisads);
	if nDisads ~= nTotalDisads then
		sDisadSummary = string.format("%d (%d)", nDisads, nTotalDisads);
	end

	CharManager.setValueIfChanged(nodeChar, "pointtotals.attributes", "number", nAttributes);
	-- Perks count towards the advantages total.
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
