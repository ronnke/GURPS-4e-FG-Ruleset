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

--	TODO	CharInventoryManager.registerFieldUpdateCallback("carried", CharManager.onCharInventoryArmorCalc);
--	TODO	CharInventoryManager.registerFieldUpdateCallback("isidentified", CharManager.onCharInventoryArmorCalcIfCarried);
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
-- Lists whose entries' points count toward the totals. Skill, spell, power and other point changes
-- are handled by CharAbilityManager, which also recalculates levels; deleting an entry is handled here.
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

function hasSkills(nodeChar)
	return DB.getChildCount(nodeChar, "abilities.skilllist") > 0
end

function hasSpells(nodeChar)
	return DB.getChildCount(nodeChar, "abilities.spelllist") > 0
end

function hasPowers(nodeChar)
	return DB.getChildCount(nodeChar, "abilities.powerlist") > 0
end

function hasOther(nodeChar)
	return DB.getChildCount(nodeChar, "abilities.otherlist") > 0
end

function hasAbilities(nodeChar)
	return DB.getChildCount(nodeChar, "abilities.abilitieslist") > 0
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

-- A new inventory item is carried, as in CoreRPG, so it counts toward encumbrance. An item that adds
-- combat entries (a weapon, armor or shield) is equipped, so those entries show on the Combat tab.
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
	CharManager.setValueIfChanged(nodeActor, "attributes.thrust", "string", ManagerGURPS4e.getItemThrust(nST));
	CharManager.setValueIfChanged(nodeActor, "attributes.swing", "string", ManagerGURPS4e.getItemSwing(nST));
	return true;
end

-- ST changed on an NPC record or a combat tracker entry. A PC's CT entry shows the character
-- sheet's ST, which onStrengthChanged handles.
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
		-- Basic Lift is ST x ST / 5, rounded to a whole number when 10 or more [B15].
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

function updatePointsTotal(nodeChar)
	local total = 0;
	local temp = 0;
	local tempquirks = 0;
	local tempdisadvantages = 0;

	local attributes = {};
	table.insert(attributes, DB.getValue(nodeChar,"attributes.strength_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.dexterity_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.intelligence_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.health_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.hitpoints_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.will_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.perception_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.fatiguepoints_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.basicspeed_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"attributes.basicmove_points",0));
	table.insert(attributes, DB.getValue(nodeChar,"traits.tl_points",0));
  
	for _,value in pairs(attributes) do 
		temp = temp + value;
		if value < 0 then
			tempdisadvantages = tempdisadvantages + value;
		end
	end
	DB.setValue(nodeChar,"pointtotals.attributes","number",temp);
	total = total + temp;

	temp = 0;
	for _,node in pairs(DB.getChildren(nodeChar,"traits.culturalfamiliaritylist")) do
		temp = temp + DB.getValue(node,"points",0);
	end

	for _,node in pairs(DB.getChildren(nodeChar,"traits.languagelist")) do
		temp = temp + DB.getValue(node,"points",0);
	end

	for _,node in pairs(DB.getChildren(nodeChar,"traits.adslist")) do
		temp = temp + DB.getValue(node,"points",0);
	end
	local tempadvantages = temp;
	total = total + temp;

	temp = 0;
	for _,node in pairs(DB.getChildren(nodeChar,"traits.perkslist")) do
		temp = temp + DB.getValue(node,"points",0);
	end
	DB.setValue(nodeChar,"pointtotals.perks","number",temp);
	-- Perks count towards the advantages total.
	DB.setValue(nodeChar,"pointtotals.ads","number",tempadvantages + temp);
	total = total + temp;

	temp = 0;
	for _,node in pairs(DB.getChildren(nodeChar,"traits.disadslist")) do
		temp = temp + DB.getValue(node,"points",0);
	end
	DB.setValue(nodeChar,"pointtotals.disads","number",temp);
	-- Total disadvantages: the disadvantage list, plus quirks and negative attributes below.
	tempdisadvantages = tempdisadvantages + temp;
	total = total + temp;

	temp = 0;
	for _,node in pairs(DB.getChildren(nodeChar,"traits.quirkslist")) do
		temp = temp + DB.getValue(node,"points",0);
	end
	DB.setValue(nodeChar,"pointtotals.quirks","number",temp);
  	DB.setValue(nodeChar,"pointtotals.totaldisads","number",temp + tempdisadvantages);
	total = total + temp

	temp = 0;
	for _,node in pairs(DB.getChildren(nodeChar,"abilities.skilllist")) do
		temp = temp + DB.getValue(node,"points",0);
	end
	DB.setValue(nodeChar,"pointtotals.skills","number",temp);
	total = total + temp;

	temp = 0;
	for _,node in pairs(DB.getChildren(nodeChar,"abilities.spelllist")) do
		temp = temp + DB.getValue(node,"points",0);
	end
	DB.setValue(nodeChar,"pointtotals.spells","number",temp);
	total = total + temp;

	temp = 0;
	for _,node in pairs(DB.getChildren(nodeChar,"abilities.powerlist")) do
		temp = temp + DB.getValue(node,"points",0);
	end
	DB.setValue(nodeChar,"pointtotals.powers","number",temp);
	total = total + temp;

	temp = 0;
	for _,node in pairs(DB.getChildren(nodeChar,"abilities.otherlist")) do
		temp = temp + DB.getValue(node,"points",0);
	end
	DB.setValue(nodeChar,"pointtotals.others","number",temp);
	total = total + temp;

	local disads = DB.getValue(nodeChar,"pointtotals.disads",0);
	local totaldisads = DB.getValue(nodeChar,"pointtotals.totaldisads",0);

	if disads == totaldisads then
		DB.setValue(nodeChar,"pointtotals.disadsummary","string", string.format("%d", disads));
	else
		DB.setValue(nodeChar,"pointtotals.disadsummary","string", string.format("%d (%d)", disads, totaldisads));  
	end 

	DB.setValue(nodeChar,"pointtotals.totalpoints","number",total);
end
