-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Define as module constants instead of local variables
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

	-- CoreRPG reads health status, token colours and wound percentages through this hook.
	GameManager.setFunction("onActorGetHealthStatus", ActorManagerGURPS4e.getInjuryPercent);

	-- HP summary ("current / max") in place of CoreRPG's d20 fields.
	GameManager.setFunction("onActorGetHealthSummary", ActorManagerGURPS4e.getHealthSummary);

	-- GURPS also counts Critical (-1xHP or worse) as dying, so CoreRPG's death markers and condition
	-- clearing agree with the ruleset. Turn skipping does not use this (CombatManagerGURPS4e.isActorToSkipTurn).
	ActorHealthManager.isDyingOrDeadStatus = ActorManagerGURPS4e.isDyingOrDeadStatus;
end

-- PCs are read from the character sheet, NPCs and vehicles from their CT entry.
local function getActorPoolValue(rActor, sPCField, sCTField)
	if not rActor then
		return 0;
	end
	if ActorManager.isPC(rActor) then
		return DB.getValue(ActorManager.getCreatureNode(rActor), sPCField, 0);
	end
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT then
		return 0;
	end
	return DB.getValue(nodeCT, sCTField, 0);
end
function getHitPoints(rActor)
	return getActorPoolValue(rActor, "attributes.hitpoints", "attributes.hitpoints");
end
function getInjury(rActor)
	return getActorPoolValue(rActor, "attributes.injury", "injury");
end
function getFatiguePoints(rActor)
	return getActorPoolValue(rActor, "attributes.fatiguepoints", "attributes.fatiguepoints");
end
function getFatigue(rActor)
	return getActorPoolValue(rActor, "attributes.fatigue", "fatigue");
end

-- Below 1/3 HP or FP a CT entry carries Half Move and Dodge (B419, B426), and below 1/3 FP also
-- Low FP (B426). Vehicles have no FP.
function onTabletopInit()
	if Session.IsHost then
		DB.addHandler(CombatManager.CT_LIST .. ".*.injury", "onUpdate", ActorManagerGURPS4e.onCTPoolChanged);
		DB.addHandler(CombatManager.CT_LIST .. ".*.fatigue", "onUpdate", ActorManagerGURPS4e.onCTPoolChanged);

		-- Current Move follows MOVE effects as they change.
		for _,sField in ipairs({ "label", "isactive" }) do
			CombatManager.addAllCombatantEffectFieldChangeHandler(sField, "onAdd", ActorManagerGURPS4e.onCTEffectFieldChanged);
			CombatManager.addAllCombatantEffectFieldChangeHandler(sField, "onUpdate", ActorManagerGURPS4e.onCTEffectFieldChanged);
		end
		CombatManager.setCustomDeleteCombatantEffectHandler(ActorManagerGURPS4e.onCTEffectDeleted);

		-- Defenses after effects follow the defenses as written too: a PC's are on the sheet, the others'
		-- on the CT entry. A vehicle's Dodge is outside "combat".
		for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
			DB.addHandler("charsheet.*.combat." .. sDefense, "onUpdate", ActorManagerGURPS4e.onCharDefenseChanged);
			DB.addHandler(CombatManager.CT_LIST .. ".*.combat." .. sDefense, "onAdd", ActorManagerGURPS4e.onCTDefenseChanged);
			DB.addHandler(CombatManager.CT_LIST .. ".*.combat." .. sDefense, "onUpdate", ActorManagerGURPS4e.onCTDefenseChanged);
		end
		DB.addHandler(CombatManager.CT_LIST .. ".*.dodge", "onAdd", ActorManagerGURPS4e.onCTDefenseChanged);
		DB.addHandler(CombatManager.CT_LIST .. ".*.dodge", "onUpdate", ActorManagerGURPS4e.onCTDefenseChanged);

		-- Before the automatic effects are added below.
		VersionManagerGURPS4e.runTabletopMigrations();

		-- Check combatants already in the CT once on load; later ones are checked as they are added.
		CombatManager.callForEachCombatant(ActorManagerGURPS4e.updatePoolThresholds);
		CombatManager.callForEachCombatant(ActorManagerGURPS4e.updateEffectDefenses);
	end
end

function updatePoolThresholds(v)
	ActorManagerGURPS4e.updateHalfMoveDodge(v);
	ActorManagerGURPS4e.updateLowFatigue(v);
end

function onCTPoolChanged(nodeField)
	ActorManagerGURPS4e.updateHalfMoveDodge(DB.getParent(nodeField));
	if DB.getName(nodeField) == "fatigue" then
		ActorManagerGURPS4e.updateLowFatigue(DB.getParent(nodeField));
	end
end

function onCTEffectFieldChanged(nodeField)
	-- Drop CoreRPG's cached copy of the effect.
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
	-- "combat.parry" is two levels below the CT entry, a vehicle's "dodge" one.
	local nodeParent = DB.getParent(nodeField);
	ActorManagerGURPS4e.updateEffectDefenses((DB.getName(nodeParent) == "combat") and DB.getParent(nodeParent) or nodeParent);
end
function onCharDefenseChanged(nodeField)
	local rActor = ActorManager.resolveActor(DB.getChild(nodeField, "..."));
	ActorManagerGURPS4e.updateEffectDefenses(rActor and ActorManager.getCTNode(rActor));
end

-- Host only. Recalculates current Move for a combatant whose effects changed. An NPC or vehicle
-- entry is only touched while it has MOVE effects, or just lost them.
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
		-- "basemove" keeps the Move from before the first MOVE effect.
		DB.setValue(nodeCT, "basemove", "string", DB.getValue(nodeCT, "attributes.move", "0"));
	end
	DB.setValue(nodeCT, "moveeffects", "number", bEffects and 1 or 0);
	CombatManagerGURPS4e.updateMove(nodeCT);
end

-- A vehicle's Move is text ("2/15*").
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

-- The defenses the combat tracker shows after effects.
CT_DEFENSES = { "dodge", "parry", "block" };

-- A defense as written, before effects: a PC's from the sheet, the others' from their CT entry.
function getBaseDefense(nodeCT, sDefense)
	local rActor = ActorManager.resolveActor(nodeCT);
	if rActor and ActorManager.isPC(rActor) then
		return DB.getValue(ActorManager.getCreatureNode(rActor), "combat." .. sDefense, 0);
	end
	if rActor and ActorManager.isRecordType(rActor, "vehicle") then
		-- A vehicle only has Dodge, outside "combat".
		return DB.getValue(nodeCT, sDefense, 0);
	end
	return DB.getValue(nodeCT, "combat." .. sDefense, 0);
end

-- Host only. Keeps each defense after effects on a CT entry ("effdodge", "effparry", "effblock"), for
-- display: the stored defense stays as written, and the roll applies the effects itself. "dodgeeffects"
-- (and so on) is 1 while the two differ. A field is only touched while effects change that defense, or
-- just stopped.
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

function isBelowOneThird(nMax, nLost)
	return (nMax > 0) and ((nLost * 3) > (nMax * 2));
end

-- Host only. Keeps one effect named sName with the text sEffect on the CT entry while bWanted(rActor).
function updateAutoEffect(v, sName, sEffect, bWanted)
	if not Session.IsHost then
		return;
	end
	local rActor = ActorManager.resolveActor(v);
	if not rActor or not ActorManager.getCTNode(rActor) then
		return;
	end

	local sWanted = bWanted(rActor) and sEffect or "";
	local bFound = false;
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, sName)) do
		if (DB.getValue(nodeEffect, "label", "") == sWanted) and not bFound then
			bFound = true;
		else
			EffectManager.removeEffectByNode(rActor, nodeEffect);
		end
	end
	if (sWanted ~= "") and not bFound then
		EffectManagerGURPS4e.addAutoEffect(rActor, sWanted, EffectManagerGURPS4e.EXPIRATION_PERM);
	end
end

-- Below 1/3 HP or FP, Move and Dodge are halved, rounding up (B419, B426).
HALF_MOVE_DODGE_EFFECT = "Half Move and Dodge";
HALF_MOVE_DODGE_EFFECT_TEXT = "Half Move and Dodge; MOVE: /2 [up]; DEF: /2 [up] dodge";

function isHalfMoveDodge(rActor)
	return ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getHitPoints(rActor), ActorManagerGURPS4e.getInjury(rActor))
			or ActorManagerGURPS4e.isLowFatigue(rActor);
end
function updateHalfMoveDodge(v)
	ActorManagerGURPS4e.updateAutoEffect(v, ActorManagerGURPS4e.HALF_MOVE_DODGE_EFFECT, ActorManagerGURPS4e.HALF_MOVE_DODGE_EFFECT_TEXT, ActorManagerGURPS4e.isHalfMoveDodge);
end

-- Below 1/3 FP, ST is halved too, rounding up (B426). Only ST rolls change, not damage.
LOW_FATIGUE_EFFECT = "Low FP";
LOW_FATIGUE_EFFECT_TEXT = "Low FP; ST: /2 [up]";

function isLowFatigue(rActor)
	-- A vehicle has no FP.
	if ActorManager.isRecordType(rActor, "vehicle") then
		return false;
	end
	return ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getFatiguePoints(rActor), ActorManagerGURPS4e.getFatigue(rActor));
end
function updateLowFatigue(v)
	ActorManagerGURPS4e.updateAutoEffect(v, ActorManagerGURPS4e.LOW_FATIGUE_EFFECT, ActorManagerGURPS4e.LOW_FATIGUE_EFFECT_TEXT, ActorManagerGURPS4e.isLowFatigue);
end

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

-- Injury percent, status and colour, through CoreRPG's health hooks.
function getInjuryStatus(v)
	return ActorHealthManager.getHealthInfo(v);
end

-- "current / max" HP. Current HP goes below 0, as in GURPS.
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
	if nFP> 0 then
		nPercentFatigued = nFatigue / nFP;
	end

	local sStatus;
	if nPercentFatigued >= 2 then
		sStatus = ActorManagerGURPS4e.STATUS_FATIGUE_UNCONSCIOUS;
	elseif nPercentFatigued >= 1 then
		sStatus = ActorManagerGURPS4e.STATUS_FATIGUE_SERIOUS;
	elseif ActorManagerGURPS4e.isBelowOneThird(nFP, nFatigue) then
		-- Less than 1/3 FP left: half Move, Dodge and ST (B426).
		sStatus = ActorManagerGURPS4e.STATUS_FATIGUE_FATIGUED;
	else
		sStatus = ActorManagerGURPS4e.STATUS_FATIGUE_NORMAL;
	end

	return nPercentFatigued, sStatus, nFP;
end

function getFatigueStatus(v)
	local nPercent, sStatus = ActorManagerGURPS4e.getFatiguePercent(v);

	local aColorMap = {
		[ActorManagerGURPS4e.STATUS_FATIGUE_NORMAL] = ActorManagerGURPS4e.COLOR_FATIGUE_NORMAL,
		[ActorManagerGURPS4e.STATUS_FATIGUE_FATIGUED] = ActorManagerGURPS4e.COLOR_FATIGUE_FATIGUED,
		[ActorManagerGURPS4e.STATUS_FATIGUE_SERIOUS] = ActorManagerGURPS4e.COLOR_FATIGUE_SERIOUS,
		[ActorManagerGURPS4e.STATUS_FATIGUE_UNCONSCIOUS] = ActorManagerGURPS4e.COLOR_FATIGUE_UNCONSCIOUS,
	};

	local sColor = aColorMap[sStatus] or ActorManagerGURPS4e.COLOR_FATIGUE_NORMAL;

	return nPercent, sStatus, sColor;
end

function getHPStatusThreshold(v)
	local nPercent, _, nHP = ActorManagerGURPS4e.getInjuryPercent(v);
	
	if nHP <= 0 then
		return "N/A";
	end

	if nPercent >= 2 then
		return string.format("-%dxHP", math.floor(nPercent - 1));
	elseif nPercent >= 1 then
		return "0 HP";
	elseif ActorManagerGURPS4e.isBelowOneThird(nHP, ActorManagerGURPS4e.getInjury(ActorManager.resolveActor(v))) then
		-- Less than 1/3 HP left (B419).
		return "1/3 HP";
	else
		return "";
	end
end

function getFPStatusThreshold(v)
	local nPercent, _, nFP = ActorManagerGURPS4e.getFatiguePercent(v);
	
	if nFP <= 0 then
		return "N/A";
	end

	if nPercent >= 2 then
		return string.format("-%dxFP", math.floor(nPercent - 1));
	elseif nPercent >= 1 then
		return "0 FP";
	elseif ActorManagerGURPS4e.isBelowOneThird(nFP, ActorManagerGURPS4e.getFatigue(ActorManager.resolveActor(v))) then
		-- Less than 1/3 FP left (B426).
		return "1/3 FP";
	else
		return "";
	end
end

function isDyingOrDead(rActor)
	local _, sStatus = ActorManagerGURPS4e.getInjuryPercent(rActor);
	return ActorManagerGURPS4e.isDyingOrDeadStatus(sStatus);
end

function isDyingOrDeadStatus(sStatus)
	return ((sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED) or
			(sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DEAD) or
			(sStatus == ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL) or
			(sStatus == ActorHealthManager.STATUS_DYING));
end

function resolveActor(node)
	while node do
		local nodeParent = DB.getParent(node);
		if CombatManager.isTrackerCT(node) then
			-- Only a direct child of a tracker list is a combatant; CT weapon and attack lines keep walking up.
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

-- Given an actor and the name of an attribute or ability, this will return a table with
-- current information about that stat.
function getStat(rActor, sName)
	local nodeActor = ActorManager.getCreatureNode(rActor);
	if not nodeActor then
		return;
	end

	if not sName or sName:len() < 2 then
		return;
	end

	local stat;
	if ActorManager.isPC(rActor) then
		stat = getAttributeStatFromList(DB.getChild(nodeActor, "attributes"), sName, "pc");
		if stat then 
			return stat;
		end

		stat = getAbilityStatFromList(DB.getChild(nodeActor, "abilities.skilllist"), sName, "pc", "skill");
		if stat then 
			return stat;
		end

		stat = getAbilityStatFromList(DB.getChild(nodeActor, "abilities.spelllist"), sName, "pc", "spell");
		if stat then 
			return stat;
		end

		stat = getAbilityStatFromList(DB.getChild(nodeActor, "abilities.powerlist"), sName, "pc", "power");
		if stat then 
			return stat;
		end

		stat = getAbilityStatFromList(DB.getChild(nodeActor, "abilities.otherlist"), sName, "pc", "ability");
		if stat then 
			return stat;
		end
	elseif ActorManager.isRecordType(rActor, "npc") then
		stat = getAttributeStatFromList(DB.getChild(nodeActor, "attributes"), sName, "npc");
		if stat then 
			return stat;
		end

		stat = getAbilityStatFromList(DB.getChild(nodeActor, "abilities.abilitieslist"), sName, "npc", "ability");
		if stat then 
			return stat;
		end
    end
    
	return;
end

function getAttributeStatFromList(nAttributeList, sName, sActorType)
	if not nAttributeList or not sName or sName:len() < 2 then
		return;
    end
    
    local name = StringManager.trim(sName:lower());
    if name == "st" then
        name = "strength";
    elseif name == "dx" then
        name = "dexterity";
    elseif name == "iq" then
        name = "intelligence";
    elseif name == "ht" then
        name = "health";
    elseif name == "per" then
        name = "perception";
    end

	local node = DB.getChild(nAttributeList, name);
	if not node then
		return;
	end

	local result = {};
	result.requestedName = sName;
	result.name = name;
	result.actorType = sActorType;
	result.statType = "attribute";
	result.level = DB.getValue(nAttributeList, name, 0);
	result.points = DB.getValue(nAttributeList, name .. "_points", 0);
	return result;
end

-- Gets the numeric value of an ability from a list of abilities.
-- This will not return a default ability unless that default
-- ability has been entered in the list already.
function getAbilityStatFromList(nodeList, sName, sActorType, sStatType)
	if not nodeList or not sName or sName:len() < 2 then
		return;
	end

	for _, node in pairs(DB.getChildren(nodeList)) do
		local name = DB.getValue(node, "name", "");
		if name == sName then
			local result = {};
			result.requestedName = sName;
			result.name = name;
			result.actorType = sActorType;
			result.statType = sStatType;
			result.level = DB.getValue(node, "level", 0);
			result.level_adj = DB.getValue(node, "level_adj", 0);
			result.points = DB.getValue(node, "points", 0);
			result.points_adj = DB.getValue(node, "points_adj", 0);
			result.basis = DB.getValue(node, "basis", CharAbilityManager.DEFAULT_BASIS_NAME);
			result.relativelevel = DB.getValue(node, "relativelevel", "");
			result.type = DB.getValue(node, "type", "");
			return result;
		end
	end
end
