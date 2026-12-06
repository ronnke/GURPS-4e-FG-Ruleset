--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

STATUS_HEALTH_HEALTHY = "Healthy";
STATUS_HEALTH_GOOD = "Good";
STATUS_HEALTH_FAIR = "Fair";
STATUS_HEALTH_SERIOUS = "Serious";
STATUS_HEALTH_CRITICAL = "Critical";
STATUS_HEALTH_DEAD = "Dead";
STATUS_HEALTH_DESTROYED = "Destroyed";

COLOR_HEALTH_HEALTHY = "008000";
COLOR_HEALTH_GOOD = "408000";
COLOR_HEALTH_FAIR = "AF7817";
COLOR_HEALTH_SERIOUS = "E56717";
COLOR_HEALTH_CRITICAL = "C11B17";
COLOR_HEALTH_DEAD = "404040";
COLOR_HEALTH_DESTROYED = "404040";

STATUS_FATIGUE_NORMAL = "Normal";
STATUS_FATIGUE_FATIGUED = "Fatigued";
STATUS_FATIGUE_SERIOUS = "Serious";
STATUS_FATIGUE_UNCONSCIOUS = "Unconscious";

COLOR_FATIGUE_NORMAL = "008000";
COLOR_FATIGUE_FATIGUED = "AF7817";
COLOR_FATIGUE_SERIOUS = "E56717";
COLOR_FATIGUE_UNCONSCIOUS = "C11B17";

function onInit()
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_HEALTHY, ActorManagerGURPS4e.COLOR_HEALTH_HEALTHY);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_GOOD, ActorManagerGURPS4e.COLOR_HEALTH_GOOD);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_FAIR, ActorManagerGURPS4e.COLOR_HEALTH_FAIR);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_SERIOUS, ActorManagerGURPS4e.COLOR_HEALTH_SERIOUS);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL, ActorManagerGURPS4e.COLOR_HEALTH_CRITICAL);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_DEAD, ActorManagerGURPS4e.COLOR_HEALTH_DEAD);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED, ActorManagerGURPS4e.COLOR_HEALTH_DESTROYED);

	-- CoreRPG reads health status, token colours and wound percentages through this hook
	GameManager.setFunction("onActorGetHealthStatus", ActorManagerGURPS4e.getInjuryPercent);

	-- HP summary ("current / max") in place of CoreRPG's d20 fields
	GameManager.setFunction("onActorGetHealthSummary", ActorManagerGURPS4e.getHealthSummary);

	-- The dead, the destroyed, the mortally wounded and the unconscious count as dying or dead, not those at -1xHP or worse
	ActorHealthManager.isDyingOrDeadStatus = ActorManagerGURPS4e.isDyingOrDeadStatus;
	ActorHealthManager.isDyingOrDead = ActorManagerGURPS4e.isDyingOrDead;

	-- A PC's pools are under "attributes" on the sheet; an NPC's or vehicle's are on its CT entry
	for _,sKey in ipairs({ "injury", "fatigue", "hps", "fps", "hpstatus", "fpstatus" }) do
		GameManager.setRecordFieldMap("charsheet", sKey, "attributes." .. sKey);
	end
	GameManager.setRecordFieldMap("", "hitpoints", "attributes.hitpoints");
	GameManager.setRecordFieldMap("", "fatiguepoints", "attributes.fatiguepoints");
end

function getHitPoints(rActor)
	return GameManager.getRecordFieldValue(rActor, "hitpoints", 0);
end

function getInjury(rActor)
	return GameManager.getRecordFieldValue(rActor, "injury", 0);
end

function getFatiguePoints(rActor)
	return GameManager.getRecordFieldValue(rActor, "fatiguepoints", 0);
end

function getFatigue(rActor)
	return GameManager.getRecordFieldValue(rActor, "fatigue", 0);
end

function onTabletopInit()
	if Session.IsHost then
		for _,sField in ipairs({ "label", "isactive" }) do
			CombatManager.addAllCombatantEffectFieldChangeHandler(sField, "onAdd", ActorManagerGURPS4e.onCTEffectFieldChanged);
			CombatManager.addAllCombatantEffectFieldChangeHandler(sField, "onUpdate", ActorManagerGURPS4e.onCTEffectFieldChanged);
		end
		CombatManager.setCustomDeleteCombatantEffectHandler(ActorManagerGURPS4e.onCTEffectDeleted);

		-- A PC's defenses are on the sheet, the others' on the CT entry; a vehicle's Dodge is outside "combat"
		for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
			DB.addHandler("charsheet.*.combat." .. sDefense, "onUpdate", ActorManagerGURPS4e.onCharDefenseChanged);
			DB.addHandler(CombatManager.CT_LIST .. ".*.combat." .. sDefense, "onAdd", ActorManagerGURPS4e.onCTDefenseChanged);
			DB.addHandler(CombatManager.CT_LIST .. ".*.combat." .. sDefense, "onUpdate", ActorManagerGURPS4e.onCTDefenseChanged);
		end
		DB.addHandler(CombatManager.CT_LIST .. ".*.dodge", "onAdd", ActorManagerGURPS4e.onCTDefenseChanged);
		DB.addHandler(CombatManager.CT_LIST .. ".*.dodge", "onUpdate", ActorManagerGURPS4e.onCTDefenseChanged);

		-- Before the automatic effects are added below
		VersionManagerGURPS4e.runTabletopMigrations();

		-- Combatants added later are checked as they are added
		CombatManager.callForEachCombatant(InjuryManagerGURPS4e.updatePools);
		CombatManager.callForEachCombatant(ActorManagerGURPS4e.updateEffectDefenses);
	end
end

--
-- Effects on Move and defenses
--

function onCTEffectFieldChanged(nodeField)
	EffectIndexManager.clearEffectData(DB.getParent(nodeField));
	local nodeCT = DB.getChild(nodeField, "....");
	ActorManagerGURPS4e.updateEffectMove(nodeCT);
	ActorManagerGURPS4e.updateEffectDefenses(nodeCT);
end

function onCTEffectDeleted(nodeCT)
	ActorManagerGURPS4e.updateEffectMove(nodeCT);
	ActorManagerGURPS4e.updateEffectDefenses(nodeCT);
end

function onCTDefenseChanged(nodeField)
	-- "combat.parry" is two levels below the CT entry, a vehicle's "dodge" one
	local nodeParent = DB.getParent(nodeField);
	ActorManagerGURPS4e.updateEffectDefenses((DB.getName(nodeParent) == "combat") and DB.getParent(nodeParent) or nodeParent);
end

function onCharDefenseChanged(nodeField)
	local rActor = ActorManager.resolveActor(DB.getChild(nodeField, "..."));
	ActorManagerGURPS4e.updateEffectDefenses(rActor and ActorManager.getCTNode(rActor));
end

-- An NPC or vehicle entry is only touched while it has MOVE effects, or just lost them
function updateEffectMove(nodeCT)
	local rActor = ActorManager.resolveActor(nodeCT);
	if not Session.IsHost or not rActor then
		return;
	end
	if ActorManager.isPC(rActor) then
		CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(ActorManager.getCreatureNode(rActor));
		return;
	end
	if ActorManager.isRecordType(rActor, "vehicle") then
		ActorManagerGURPS4e.updateVehicleEffectMove(nodeCT, rActor);
		return;
	end

	local bWasChanged = (DB.getValue(nodeCT, "moveeffects", 0) == 1);
	local _, bEffects = EffectManagerGURPS4e.getEffectMove(rActor, "0");
	if not bEffects and not bWasChanged then
		return;
	end
	if not bWasChanged then
		-- "basemove" keeps the Move from before the first MOVE effect
		DB.setValue(nodeCT, "basemove", "string", DB.getValue(nodeCT, "attributes.move", "0"));
	end
	DB.setValue(nodeCT, "moveeffects", "number", bEffects and 1 or 0);
	CombatManagerGURPS4e.updateMove(nodeCT);
end

-- A vehicle's Move is text ("2/15*")
function updateVehicleEffectMove(nodeCT, rActor)
	local bWasChanged = (DB.getValue(nodeCT, "moveeffects", 0) == 1);
	local _, bEffects = EffectManagerGURPS4e.getEffectMoveText(rActor, "");
	if not bEffects and not bWasChanged then
		return;
	end
	if not bWasChanged then
		DB.setValue(nodeCT, "basemove", "string", DB.getValue(nodeCT, "move", ""));
	end
	DB.setValue(nodeCT, "moveeffects", "number", bEffects and 1 or 0);
	DB.setValue(nodeCT, "move", "string", (EffectManagerGURPS4e.getEffectMoveText(rActor, DB.getValue(nodeCT, "basemove", ""))));
end

CT_DEFENSES = { "dodge", "parry", "block" };

-- A defense as written, before effects
function getBaseDefense(nodeCT, sDefense)
	local rActor = ActorManager.resolveActor(nodeCT);
	if rActor and ActorManager.isPC(rActor) then
		return DB.getValue(ActorManager.getCreatureNode(rActor), "combat." .. sDefense, 0);
	end
	if rActor and ActorManager.isRecordType(rActor, "vehicle") then
		return DB.getValue(nodeCT, sDefense, 0);
	end
	return DB.getValue(nodeCT, "combat." .. sDefense, 0);
end

-- "eff<defense>" on the CT entry is the defense after effects; "<defense>effects" is 1 while it differs
function updateEffectDefenses(nodeCT)
	local rActor = ActorManager.resolveActor(nodeCT);
	nodeCT = rActor and ActorManager.getCTNode(rActor);
	if not Session.IsHost or not nodeCT then
		return;
	end
	for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		local nBase = ActorManagerGURPS4e.getBaseDefense(nodeCT, sDefense);
		local nValue, bEffects = EffectManagerGURPS4e.getEffectDefense(rActor, sDefense, nBase);
		local bChanged = bEffects and (nBase ~= 0) and (nValue ~= nBase);
		if bChanged or (DB.getValue(nodeCT, sDefense .. "effects", 0) == 1) then
			CharManager.setValueIfChanged(nodeCT, "eff" .. sDefense, "number", nValue);
			CharManager.setValueIfChanged(nodeCT, sDefense .. "effects", "number", bChanged and 1 or 0);
		end
	end
end

--
-- Effects kept by the ruleset
--

function isBelowOneThird(nMax, nLost)
	return (nMax > 0) and ((nLost * 3) > (nMax * 2));
end

-- Keeps one effect named sName on the CT entry while bWanted(rActor) and "GURPS: Apply Automatic Conditions" is on
function updateAutoEffect(v, sName, sEffect, bWanted)
	if not Session.IsHost then
		return;
	end
	local rActor = ActorManager.resolveActor(v);
	if not rActor or not ActorManager.getCTNode(rActor) then
		return;
	end

	local sWanted = (InjuryManagerGURPS4e.hasAutoConditions() and bWanted(rActor)) and sEffect or "";
	local bFound = false;
	local nGMOnly = 0;
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, sName)) do
		if (DB.getValue(nodeEffect, "label", "") == sWanted) and not bFound then
			bFound = true;
		else
			nGMOnly = math.max(nGMOnly, EffectVarManager.getEffectVarFromNode(nodeEffect, "nGMOnly", 0));
			EffectManager.removeEffectByNode(rActor, nodeEffect);
		end
	end
	if (sWanted ~= "") and not bFound then
		EffectManagerGURPS4e.addAutoEffect(rActor, sWanted, EffectManagerGURPS4e.EXPIRATION_PERM, nGMOnly);
	end
end

-- Below 1/3 HP or FP, Move and Dodge are halved, rounding up (B419, B426)
HALF_MOVE_DODGE_EFFECT = "Half Move & Dodge";
HALF_MOVE_DODGE_EFFECT_TEXT = "Half Move & Dodge; MOVE: /2 [up]; DEF: /2 [up] dodge";

function isHalfMoveDodge(rActor)
	return ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getHitPoints(rActor), ActorManagerGURPS4e.getInjury(rActor))
			or ActorManagerGURPS4e.isLowFatigue(rActor);
end

function updateHalfMoveDodge(v)
	ActorManagerGURPS4e.updateAutoEffect(v, ActorManagerGURPS4e.HALF_MOVE_DODGE_EFFECT, ActorManagerGURPS4e.HALF_MOVE_DODGE_EFFECT_TEXT, ActorManagerGURPS4e.isHalfMoveDodge);
end

-- Below 1/3 FP, ST is halved too, rounding up (B426): only ST rolls change, not damage
LOW_FATIGUE_EFFECT = "Fatigued";
LOW_FATIGUE_EFFECT_TEXT = "Fatigued; ST: /2 [up]";

function isLowFatigue(rActor)
	if ActorManager.isRecordType(rActor, "vehicle") then
		return false;
	end
	return ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getFatiguePoints(rActor), ActorManagerGURPS4e.getFatigue(rActor));
end

function updateLowFatigue(v)
	ActorManagerGURPS4e.updateAutoEffect(v, ActorManagerGURPS4e.LOW_FATIGUE_EFFECT, ActorManagerGURPS4e.LOW_FATIGUE_EFFECT_TEXT, ActorManagerGURPS4e.isLowFatigue);
end

--
-- Health and fatigue status
--

function getInjuryPercent(v)
	local rActor = ActorManager.resolveActor(v);

	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	local nInjury = ActorManagerGURPS4e.getInjury(rActor);

	local nPercentInjured = 0;
	if nHP > 0 then
		nPercentInjured = nInjury / nHP;
	end

	local sStatus;
	if nPercentInjured >= 11 then
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED;
	elseif nPercentInjured >= 6 then
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_DEAD;
	elseif nPercentInjured >= 2 then
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL;
	elseif nPercentInjured >= 1 then
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_SERIOUS;
	elseif nPercentInjured >= 1/2 then
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_FAIR;
	elseif nPercentInjured > 0 then
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_GOOD;
	else
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_HEALTHY;
	end

	return nPercentInjured, sStatus, nHP;
end

function getInjuryStatus(v)
	return ActorHealthManager.getHealthInfo(v);
end

-- Current HP goes below 0
function getHealthSummary(v)
	local rActor = ActorManager.resolveActor(v);
	if not rActor then
		return "";
	end
	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	return string.format("%d / %d", nHP - ActorManagerGURPS4e.getInjury(rActor), nHP);
end

function getFatiguePercent(v)
	local rActor = ActorManager.resolveActor(v);

	local nFP = ActorManagerGURPS4e.getFatiguePoints(rActor);
	local nFatigue = ActorManagerGURPS4e.getFatigue(rActor);

	local nPercentFatigued = 0;
	if nFP > 0 then
		nPercentFatigued = nFatigue / nFP;
	end

	local sStatus;
	if nPercentFatigued >= 2 then
		sStatus = ActorManagerGURPS4e.STATUS_FATIGUE_UNCONSCIOUS;
	elseif nPercentFatigued >= 1 then
		sStatus = ActorManagerGURPS4e.STATUS_FATIGUE_SERIOUS;
	elseif ActorManagerGURPS4e.isBelowOneThird(nFP, nFatigue) then
		sStatus = ActorManagerGURPS4e.STATUS_FATIGUE_FATIGUED;
	else
		sStatus = ActorManagerGURPS4e.STATUS_FATIGUE_NORMAL;
	end

	return nPercentFatigued, sStatus, nFP;
end

function getFatigueStatus(v)
	local nPercent, sStatus = ActorManagerGURPS4e.getFatiguePercent(v);
	local tColors = {
		[ActorManagerGURPS4e.STATUS_FATIGUE_NORMAL] = ActorManagerGURPS4e.COLOR_FATIGUE_NORMAL,
		[ActorManagerGURPS4e.STATUS_FATIGUE_FATIGUED] = ActorManagerGURPS4e.COLOR_FATIGUE_FATIGUED,
		[ActorManagerGURPS4e.STATUS_FATIGUE_SERIOUS] = ActorManagerGURPS4e.COLOR_FATIGUE_SERIOUS,
		[ActorManagerGURPS4e.STATUS_FATIGUE_UNCONSCIOUS] = ActorManagerGURPS4e.COLOR_FATIGUE_UNCONSCIOUS,
	};
	return nPercent, sStatus, tColors[sStatus] or ActorManagerGURPS4e.COLOR_FATIGUE_NORMAL;
end

local function getStatusThreshold(sPool, nPercent, nMax, nLost)
	if nMax <= 0 then
		return "N/A";
	end
	if nPercent >= 2 then
		return string.format("-%dx%s", math.floor(nPercent - 1), sPool);
	elseif nPercent >= 1 then
		return "0 " .. sPool;
	elseif ActorManagerGURPS4e.isBelowOneThird(nMax, nLost) then
		return "1/3 " .. sPool;
	end
	return "";
end

function getHPStatusThreshold(v)
	local nPercent, _, nHP = ActorManagerGURPS4e.getInjuryPercent(v);
	return getStatusThreshold("HP", nPercent, nHP, ActorManagerGURPS4e.getInjury(ActorManager.resolveActor(v)));
end

function getFPStatusThreshold(v)
	local nPercent, _, nFP = ActorManagerGURPS4e.getFatiguePercent(v);
	return getStatusThreshold("FP", nPercent, nFP, ActorManagerGURPS4e.getFatigue(ActorManager.resolveActor(v)));
end

-- Dead, destroyed, mortally wounded or unconscious (see ActionInjuryRoll.isDown). Being at -1xHP or worse does not count
function isDyingOrDead(v)
	local rActor = ActorManager.resolveActor(v);
	if not rActor then
		return false;
	end
	return ActionInjuryRoll.isDown(rActor);
end

function isDyingOrDeadStatus(sStatus)
	return (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DEAD) or (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED);
end

--
-- Actors
--

function resolveActor(node)
	while node do
		local nodeParent = DB.getParent(node);
		if CombatManager.isTrackerCT(node) then
			-- Only a direct child of a tracker list is a combatant
			if nodeParent and DB.getPath(nodeParent) == CombatManager.getTrackerPath(CombatManager.getTrackerKeyFromPath(nodeParent)) then
				return ActorManager.resolveActor(node);
			end
		else
			local rActor = ActorManager.resolveActor(node);
			if rActor then
				return rActor;
			end
		end
		node = nodeParent;
	end
	return nil;
end

--
-- Basic Speed: text on the sheet, which may be blank or carry extra text ("5.25 (5)")
--

function getBasicSpeed(nodeActor)
	return tonumber(string.match(tostring(DB.getValue(nodeActor, "attributes.basicspeed", "") or ""), "%-?%d+%.?%d*")) or 0;
end

function getCombatantBasicSpeed(nodeCT)
	local rActor = ActorManager.resolveActor(nodeCT);
	if ActorManager.isPC(rActor) then
		return ActorManagerGURPS4e.getBasicSpeed(ActorManager.getCreatureNode(rActor) or nodeCT);
	end
	return ActorManagerGURPS4e.getBasicSpeed(nodeCT);
end

--
-- Attributes and abilities by name
--

local _tAttributeNames = { ["st"] = "strength", ["dx"] = "dexterity", ["iq"] = "intelligence", ["ht"] = "health", ["per"] = "perception" };

local _tPCAbilityLists = {
	{ sList = "abilities.skilllist", sStatType = "skill" },
	{ sList = "abilities.spelllist", sStatType = "spell" },
	{ sList = "abilities.powerlist", sStatType = "power" },
	{ sList = "abilities.otherlist", sStatType = "ability" },
};
local _tNPCAbilityLists = {
	{ sList = "abilities.abilitieslist", sStatType = "ability" },
};

function getStat(rActor, sName)
	local nodeActor = ActorManager.getCreatureNode(rActor);
	if not nodeActor or not sName or (#sName < 2) then
		return nil;
	end

	local sActorType, tAbilityLists;
	if ActorManager.isPC(rActor) then
		sActorType, tAbilityLists = "pc", _tPCAbilityLists;
	elseif ActorManager.isRecordType(rActor, "npc") then
		sActorType, tAbilityLists = "npc", _tNPCAbilityLists;
	else
		return nil;
	end

	local tStat = ActorManagerGURPS4e.getAttributeStatFromList(DB.getChild(nodeActor, "attributes"), sName, sActorType);
	if tStat then
		return tStat;
	end
	for _,tList in ipairs(tAbilityLists) do
		tStat = ActorManagerGURPS4e.getAbilityStatFromList(DB.getChild(nodeActor, tList.sList), sName, sActorType, tList.sStatType);
		if tStat then
			return tStat;
		end
	end
	return nil;
end

function getAttributeStatFromList(nodeAttributes, sName, sActorType)
	if not nodeAttributes or not sName or (#sName < 2) then
		return nil;
	end

	local sAttribute = StringManager.trim(sName:lower());
	sAttribute = _tAttributeNames[sAttribute] or sAttribute;
	if not DB.getChild(nodeAttributes, sAttribute) then
		return nil;
	end

	return {
		requestedName = sName,
		name = sAttribute,
		actorType = sActorType,
		statType = "attribute",
		level = DB.getValue(nodeAttributes, sAttribute, 0),
		points = DB.getValue(nodeAttributes, sAttribute .. "_points", 0),
	};
end

function getAbilityStatFromList(nodeList, sName, sActorType, sStatType)
	if not nodeList or not sName or (#sName < 2) then
		return nil;
	end

	for _,nodeAbility in ipairs(DB.getChildList(nodeList)) do
		if DB.getValue(nodeAbility, "name", "") == sName then
			return {
				requestedName = sName,
				name = sName,
				actorType = sActorType,
				statType = sStatType,
				level = DB.getValue(nodeAbility, "level", 0),
				level_adj = DB.getValue(nodeAbility, "level_adj", 0),
				points = DB.getValue(nodeAbility, "points", 0),
				points_adj = DB.getValue(nodeAbility, "points_adj", 0),
				basis = DB.getValue(nodeAbility, "basis", CharAbilityManager.DEFAULT_BASIS_NAME),
				relativelevel = DB.getValue(nodeAbility, "relativelevel", ""),
				type = DB.getValue(nodeAbility, "type", ""),
			};
		end
	end
	return nil;
end
