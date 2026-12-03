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

	-- CoreRPG's ActorHealthManager.getWoundPercent calls this hook for health status, token colours
	-- and wound percentages.
	GameManager.setFunction("onActorGetHealthStatus", ActorManagerGURPS4e.getInjuryPercent);

	-- HP summary ("current / max") for CoreRPG's ActorHealthManager.getHealthSummary, which otherwise
	-- reads the d20 fields hp.total and hp.wounds.
	GameManager.setFunction("onActorGetHealthSummary", ActorManagerGURPS4e.getHealthSummary);

	-- CoreRPG counts only Dying, Dead and Destroyed as dying or dead. GURPS also counts Critical
	-- (-1xHP or worse), so CoreRPG's death markers and condition clearing agree with the ruleset.
	-- CoreRPG's ActorHealthManager.isDyingOrDead reads the status through the onActorGetHealthStatus
	-- hook above and then calls isDyingOrDeadStatus through the table, so replacing that one function
	-- reaches every caller. Turn skipping does not use it: see CombatManagerGURPS4e.isActorToSkipTurn.
	ActorHealthManager.isDyingOrDeadStatus = ActorManagerGURPS4e.isDyingOrDeadStatus;
end

-- HP, FP, injury and fatigue of an actor. PCs are read from the character sheet, where damage and
-- fatigue are applied; the CT copies of those fields only follow the sheet while the CT is open.
-- NPCs and vehicles are read from their combat tracker entry.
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

-- Half Move and Dodge: below 1/3 of HP or FP left [B419, B426]. The box is ticked or cleared only when
-- the actor crosses that line, so a GM can still change it by hand in between.
-- attributes.halfmovedodge_auto keeps the last state worked out here.
function onTabletopInit()
	if Session.IsHost then
		DB.addHandler(CombatManager.CT_LIST .. ".*.injury", "onUpdate", ActorManagerGURPS4e.onCTPoolChanged);
		DB.addHandler(CombatManager.CT_LIST .. ".*.fatigue", "onUpdate", ActorManagerGURPS4e.onCTPoolChanged);

		-- Combatants already in the CT are checked once on load, for a campaign last saved by a version
		-- without these rules. A combatant added later is checked as it is added (CombatManagerGURPS4e).
		CombatManager.callForEachCombatant(ActorManagerGURPS4e.updatePoolThresholds);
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

function isBelowOneThird(nMax, nLost)
	return (nMax > 0) and ((nLost * 3) > (nMax * 2));
end

function updateHalfMoveDodge(v)
	local rActor = ActorManager.resolveActor(v);
	if not rActor or ActorManager.isRecordType(rActor, "vehicle") then
		return;
	end
	local bPC = ActorManager.isPC(rActor);
	local nodeActor = bPC and ActorManager.getCreatureNode(rActor) or ActorManager.getCTNode(rActor);
	if not nodeActor or not DB.isOwner(nodeActor) then
		return;
	end

	local bHalf = ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getHitPoints(rActor), ActorManagerGURPS4e.getInjury(rActor))
			or ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getFatiguePoints(rActor), ActorManagerGURPS4e.getFatigue(rActor));
	local nHalf = bHalf and 1 or 0;
	local nLast = DB.getValue(nodeActor, "attributes.halfmovedodge_auto", -1);
	if nLast == nHalf then
		return;
	end
	DB.setValue(nodeActor, "attributes.halfmovedodge_auto", "number", nHalf);
	if (nLast == -1) and not bHalf then
		-- First check for this actor: leave a box that was ticked by hand.
		return;
	end
	if DB.getValue(nodeActor, "attributes.halfmovedodge", 0) ~= nHalf then
		-- A PC's sheet follows through the encumbrance handler; a CT entry is updated here.
		DB.setValue(nodeActor, "attributes.halfmovedodge", "number", nHalf);
		if not bPC then
			CombatManagerGURPS4e.updateMoveDodge(nodeActor);
		end
	end
end

-- Below 1/3 of FP left, ST is halved, rounding up [B426]. This only changes ST rolls, not damage, so it is
-- a "Low FP; ST: half-up" effect on the CT entry, kept while the actor is below 1/3 FP (see
-- Halving in ActionsManagerGURPS4e). An actor not in the CT gets none.
LOW_FATIGUE_EFFECT = "Low FP";
LOW_FATIGUE_EFFECT_TEXT = "Low FP; ST: half-up";

function isLowFatigue(rActor)
	return ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getFatiguePoints(rActor), ActorManagerGURPS4e.getFatigue(rActor));
end

-- Host only. Called when FP or fatigue change. Keeps one Low FP effect while below 1/3 FP, and none otherwise.
function updateLowFatigue(v)
	if not Session.IsHost then
		return;
	end
	local rActor = ActorManager.resolveActor(v);
	if not rActor or ActorManager.isRecordType(rActor, "vehicle") then
		return;
	end
	if not ActorManager.getCTNode(rActor) then
		return;
	end

	local sWanted = ActorManagerGURPS4e.isLowFatigue(rActor) and ActorManagerGURPS4e.LOW_FATIGUE_EFFECT_TEXT or "";
	local bFound = false;
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, ActorManagerGURPS4e.LOW_FATIGUE_EFFECT)) do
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

-- Injury percent, status and colour. The status comes from getInjuryPercent (CoreRPG's
-- onActorGetHealthStatus hook) and the colour from the status colours registered in onInit.
function getInjuryStatus(v)
	return ActorHealthManager.getHealthInfo(v);
end

-- "current / max" HP. Current HP is HP minus injury and goes below 0, as in GURPS.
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
			-- Only a combatant record itself (a direct child of a tracker list) is an actor. Child
			-- nodes such as a CT weapon or attack line are also under the tracker, so keep walking up.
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
