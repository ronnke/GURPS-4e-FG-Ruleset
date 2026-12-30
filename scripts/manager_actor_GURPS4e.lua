--
-- Please see the license.txt file included with this distribution for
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

CT_DEFENSES = { "dodge", "parry", "block" };

HALF_MOVE_DODGE_EFFECT = "Half Move & Dodge";
HALF_MOVE_DODGE_EFFECT_TEXT = "Half Move & Dodge; MOVE: /2 [up]; DEF(dodge): /2 [up]";
LOW_FATIGUE_EFFECT = "Fatigued";
LOW_FATIGUE_EFFECT_TEXT = "Fatigued; ST: /2 [up]";

local MIN_STAT_NAME_LENGTH = 2;

local _tAttributeNames = {
	["st"] = "strength", ["dx"] = "dexterity", ["iq"] = "intelligence", ["ht"] = "health", ["per"] = "perception",
	["strength"] = "strength", ["dexterity"] = "dexterity", ["intelligence"] = "intelligence", ["health"] = "health",
	["will"] = "will", ["perception"] = "perception",
};
local _tAbilityLists = {
	["charsheet"] = {
		{ sList = "abilities.skilllist", sStatType = "skill" },
		{ sList = "abilities.spelllist", sStatType = "spell" },
		{ sList = "abilities.powerlist", sStatType = "power" },
		{ sList = "abilities.otherlist", sStatType = "other" },
	},
	["npc"] = {
		{ sList = "abilities.abilitieslist", sStatType = "ability" },
	},
};

-- Scores that a set value such as =DX-5 can use, apart from HP
local _tScoreFields = {
	"attributes.strength", "attributes.dexterity", "attributes.intelligence", "attributes.health", "attributes.will", "attributes.perception",
	"attributes.fatiguepoints", "attributes.basicspeed", "attributes.basicmove",
};

local _bApplyingMove = false;

local _fnIsDyingOrDead;

function onInit()
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_HEALTHY, ActorManagerGURPS4e.COLOR_HEALTH_HEALTHY);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_GOOD, ActorManagerGURPS4e.COLOR_HEALTH_GOOD);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_FAIR, ActorManagerGURPS4e.COLOR_HEALTH_FAIR);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_SERIOUS, ActorManagerGURPS4e.COLOR_HEALTH_SERIOUS);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL, ActorManagerGURPS4e.COLOR_HEALTH_CRITICAL);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_DEAD, ActorManagerGURPS4e.COLOR_HEALTH_DEAD);
	ActorHealthManager.registerStatusHealthColor(ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED, ActorManagerGURPS4e.COLOR_HEALTH_DESTROYED);

	GameManager.setFunction("onActorGetHealthStatus", ActorManagerGURPS4e.getHealthStatus);
	GameManager.setFunction("onActorGetHealthSummary", ActorManagerGURPS4e.getHealthSummary);

	-- Extends ActorHealthManager.isDyingOrDead
	_fnIsDyingOrDead = ActorHealthManager.isDyingOrDead;
	ActorHealthManager.isDyingOrDead = ActorManagerGURPS4e.isDyingOrDead;

	for _,sKey in ipairs({ "injury", "fatigue", "hps", "fps", "hpstatus", "fpstatus" }) do
		GameManager.setRecordFieldMap("charsheet", sKey, "attributes." .. sKey);
	end
	GameManager.setRecordFieldMap("", "hitpoints", "attributes.hitpoints");
	GameManager.setRecordFieldMap("", "fatiguepoints", "attributes.fatiguepoints");
end

function onTabletopInit()
	if not Session.IsHost then
		return;
	end

	for _,sField in ipairs({ "label", "isactive" }) do
		CombatManager.addAllCombatantEffectFieldChangeHandler(sField, "onAdd", ActorManagerGURPS4e.onCTEffectFieldChanged);
		CombatManager.addAllCombatantEffectFieldChangeHandler(sField, "onUpdate", ActorManagerGURPS4e.onCTEffectFieldChanged);
		CombatManager.addAllEffectFieldChangeHandler(sField, "onAdd", ActorManagerGURPS4e.onGlobalEffectFieldChanged);
		CombatManager.addAllEffectFieldChangeHandler(sField, "onUpdate", ActorManagerGURPS4e.onGlobalEffectFieldChanged);
	end
	CombatManager.setCustomDeleteCombatantEffectHandler(ActorManagerGURPS4e.refreshEffects);

	for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		DB.addHandler("charsheet.*.combat." .. sDefense, "onUpdate", ActorManagerGURPS4e.onCharDefenseChanged);
		DB.addHandler(CombatManager.CT_LIST .. ".*.combat." .. sDefense, "onAdd", ActorManagerGURPS4e.onCTDefenseChanged);
		DB.addHandler(CombatManager.CT_LIST .. ".*.combat." .. sDefense, "onUpdate", ActorManagerGURPS4e.onCTDefenseChanged);
	end
	DB.addHandler(CombatManager.CT_LIST .. ".*.dodge", "onAdd", ActorManagerGURPS4e.onCTDefenseChanged);
	DB.addHandler(CombatManager.CT_LIST .. ".*.dodge", "onUpdate", ActorManagerGURPS4e.onCTDefenseChanged);

	DB.addHandler(CombatManager.CT_LIST .. ".*.attributes.move", "onUpdate", ActorManagerGURPS4e.onCTMoveChanged);
	DB.addHandler(CombatManager.CT_LIST .. ".*.move", "onUpdate", ActorManagerGURPS4e.onCTMoveChanged);

	for sList,tAbilityLists in pairs({ ["charsheet"] = _tAbilityLists["charsheet"], [CombatManager.CT_LIST] = _tAbilityLists["npc"] }) do
		for _,sField in ipairs(_tScoreFields) do
			DB.addHandler(sList .. ".*." .. sField, "onUpdate", ActorManagerGURPS4e.onScoreChanged);
		end
		for _,tAbilityList in ipairs(tAbilityLists) do
			DB.addHandler(sList .. ".*." .. tAbilityList.sList .. ".*.level", "onUpdate", ActorManagerGURPS4e.onAbilityLevelChanged);
		end
	end

	VersionManagerGURPS4e.runTabletopMigrations();

	CombatManager.callForEachCombatant(InjuryManager.updatePools);
	CombatManager.callForEachCombatant(ActorManagerGURPS4e.updateEffectDefenses);
end

--
-- HP and FP
--

local function getPoolValue(rActor, sField)
	if type(rActor) == "table" and rActor.bUseCTHealth then
		return GameManager.getRecordFieldValueLinked(rActor, sField, 0);
	end
	return GameManager.getRecordFieldValue(rActor, sField, 0);
end

function getHitPoints(rActor)
	return getPoolValue(rActor, "hitpoints");
end

function getInjury(rActor)
	return getPoolValue(rActor, "injury");
end

function getFatiguePoints(rActor)
	return getPoolValue(rActor, "fatiguepoints");
end

function getFatigue(rActor)
	return getPoolValue(rActor, "fatigue");
end

--
-- Effects on Move, defenses and Reach
--

local function isRefreshNeeded(nodeField)
	local nodeEffect = DB.getParent(nodeField);
	EffectIndexManager.clearEffectData(nodeEffect);
	return (DB.getName(nodeField) == "isactive") or (DB.getValue(nodeEffect, "isactive", 0) ~= 0);
end

function onCTEffectFieldChanged(nodeField)
	if isRefreshNeeded(nodeField) then
		ActorManagerGURPS4e.refreshEffects(DB.getChild(nodeField, "...."));
	end
end

function onGlobalEffectFieldChanged(nodeField)
	if isRefreshNeeded(nodeField) then
		CombatManager.callForEachCombatant(ActorManagerGURPS4e.refreshEffects);
	end
end

function refreshEffects(nodeCT)
	ActorManagerGURPS4e.updateEffectMove(nodeCT);
	ActorManagerGURPS4e.updateEffectDefenses(nodeCT);
	ActorManagerGURPS4e.updateEffectReach(nodeCT);
end

local function refreshDependentValues(rActor, tScores, bConditions)
	local nodeCT = rActor and ActorManager.getCTNode(rActor);
	if not nodeCT then
		return;
	end
	local bMove, bDefenses, bReach = EffectQueryManagerGURPS4e.getDependentValues(rActor, tScores, bConditions);
	if bMove then
		ActorManagerGURPS4e.updateEffectMove(nodeCT);
	end
	if bDefenses then
		ActorManagerGURPS4e.updateEffectDefenses(nodeCT);
	end
	if bReach then
		ActorManagerGURPS4e.updateEffectReach(nodeCT);
	end
end

function onHitPointsChanged(rActor)
	refreshDependentValues(rActor, EffectAmountManager.getScoreNames("attributes.hitpoints"), true);
end

function onScoreChanged(nodeField)
	refreshDependentValues(ActorManager.resolveActor(DB.getChild(nodeField, "...")), EffectAmountManager.getScoreNames("attributes." .. DB.getName(nodeField)));
end

function onAbilityLevelChanged(nodeField)
	local sName = StringManager.trim(DB.getValue(DB.getParent(nodeField), "name", "")):lower();
	refreshDependentValues(ActorManager.resolveActor(DB.getChild(nodeField, ".....")), { sName });
end

function onCTDefenseChanged(nodeField)
	local nodeParent = DB.getParent(nodeField);
	ActorManagerGURPS4e.updateEffectDefenses((DB.getName(nodeParent) == "combat") and DB.getParent(nodeParent) or nodeParent);
end

function onCharDefenseChanged(nodeField)
	local rActor = ActorManager.resolveActor(DB.getChild(nodeField, "..."));
	ActorManagerGURPS4e.updateEffectDefenses(rActor and ActorManager.getCTNode(rActor));
end

local function applyEffectMove(nodeCT, sField, sDefault, fnGetMove)
	local bWasChanged = (DB.getValue(nodeCT, "moveeffects", 0) == 1);
	local sBase = DB.getValue(nodeCT, bWasChanged and "basemove" or sField, sDefault);
	local sMove, bEffects = fnGetMove(sBase);
	if not bEffects and not bWasChanged then
		return;
	end
	if not bWasChanged then
		DB.setValue(nodeCT, "basemove", "string", sBase);
	end
	DB.setValue(nodeCT, "moveeffects", "number", bEffects and 1 or 0);
	_bApplyingMove = true;
	DB.setValue(nodeCT, sField, "string", bEffects and sMove or sBase);
	_bApplyingMove = false;
end

function onCTMoveChanged(nodeField)
	if _bApplyingMove then
		return;
	end
	local nodeCT = DB.getChild(nodeField, (DB.getName(DB.getParent(nodeField)) == "attributes") and "..." or "..");
	DB.setValue(nodeCT, "basemove", "string", DB.getValue(nodeField, "", ""));
	ActorManagerGURPS4e.updateEffectMove(nodeCT);
end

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
		applyEffectMove(nodeCT, "move", "", function(sBase)
			return EffectQueryManagerGURPS4e.getEffectMoveText(rActor, sBase);
		end);
		return;
	end

	applyEffectMove(nodeCT, "attributes.move", "0", function(sBase)
		return EffectQueryManagerGURPS4e.getEffectMove(rActor, string.match(sBase, "%d+") or "0");
	end);
end

-- The circle around a token shows the Reach after effects
function updateEffectReach(nodeCT)
	if not Session.IsHost then
		return;
	end
	local _, nReach = ActorCommonManager.getSpaceReach(nodeCT);
	if DB.getValue(nodeCT, "reach", 0) ~= nReach then
		ActorCommonManager.onSizeChanged(nodeCT);
	end
end

function getBaseDefense(nodeCT, sDefense, rActor)
	rActor = rActor or ActorManager.resolveActor(nodeCT);
	if rActor and ActorManager.isPC(rActor) then
		return DB.getValue(ActorManager.getCreatureNode(rActor), "combat." .. sDefense, 0);
	end
	if rActor and ActorManager.isRecordType(rActor, "vehicle") then
		return DB.getValue(nodeCT, sDefense, 0);
	end
	return DB.getValue(nodeCT, "combat." .. sDefense, 0);
end

function updateEffectDefenses(nodeCT)
	local rActor = ActorManager.resolveActor(nodeCT);
	nodeCT = rActor and ActorManager.getCTNode(rActor);
	if not Session.IsHost or not nodeCT then
		return;
	end
	for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		local nBase = ActorManagerGURPS4e.getBaseDefense(nodeCT, sDefense, rActor);
		local bWasChanged = (DB.getValue(nodeCT, sDefense .. "effects", 0) == 1);
		if (nBase ~= 0) or bWasChanged then
			local nValue, bEffects = EffectQueryManagerGURPS4e.getEffectDefense(rActor, sDefense, nBase);
			local bChanged = bEffects and (nBase ~= 0) and (nValue ~= nBase);
			if bChanged or bWasChanged then
				CharManager.setValueIfChanged(nodeCT, "eff" .. sDefense, "number", nValue);
				CharManager.setValueIfChanged(nodeCT, sDefense .. "effects", "number", bChanged and 1 or 0);
			end
		end
	end
end

--
-- Effects kept by the ruleset
--

function isBelowOneThird(nMax, nLost)
	return (nMax > 0) and ((nLost * 3) > (nMax * 2));
end

local function updateAutoEffect(v, sName, sEffect, fnIsWanted)
	if not Session.IsHost then
		return;
	end
	local rActor = ActorManager.resolveActor(v);
	if not rActor or not ActorManager.getCTNode(rActor) then
		return;
	end

	local sWanted = (InjuryManager.hasAutoConditions() and fnIsWanted(rActor)) and sEffect or "";
	local bFound, bChanged = false, false;
	local nGMOnly = 0;
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, sName)) do
		if (DB.getValue(nodeEffect, "label", "") == sWanted) and not bFound then
			bFound = true;
		else
			nGMOnly = math.max(nGMOnly, EffectVarManager.getEffectVarFromNode(nodeEffect, "nGMOnly", 0));
			EffectManager.removeEffectByNode(rActor, nodeEffect);
			bChanged = true;
		end
	end
	if (sWanted ~= "") and not bFound then
		bChanged = (EffectManagerGURPS4e.addAutoEffect(rActor, sWanted, EffectManagerGURPS4e.EXPIRATION_PERM, nGMOnly) ~= nil) or bChanged;
	end
	return bChanged;
end

function isHalfMoveDodge(rActor)
	return ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getHitPoints(rActor), ActorManagerGURPS4e.getInjury(rActor))
			or ActorManagerGURPS4e.isLowFatigue(rActor);
end

function updateHalfMoveDodge(v)
	return updateAutoEffect(v, ActorManagerGURPS4e.HALF_MOVE_DODGE_EFFECT, ActorManagerGURPS4e.HALF_MOVE_DODGE_EFFECT_TEXT, ActorManagerGURPS4e.isHalfMoveDodge);
end

function isLowFatigue(rActor)
	if ActorManager.isRecordType(rActor, "vehicle") then
		return false;
	end
	return ActorManagerGURPS4e.isBelowOneThird(ActorManagerGURPS4e.getFatiguePoints(rActor), ActorManagerGURPS4e.getFatigue(rActor));
end

function updateLowFatigue(v)
	updateAutoEffect(v, ActorManagerGURPS4e.LOW_FATIGUE_EFFECT, ActorManagerGURPS4e.LOW_FATIGUE_EFFECT_TEXT, ActorManagerGURPS4e.isLowFatigue);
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
	elseif nPercentInjured > 1/2 then
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_FAIR;
	elseif nPercentInjured > 0 then
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_GOOD;
	else
		sStatus = ActorManagerGURPS4e.STATUS_HEALTH_HEALTHY;
	end

	return nPercentInjured, sStatus, nHP;
end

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

function getHealthStatus(v)
	local nPercent, sStatus, nHP = ActorManagerGURPS4e.getInjuryPercent(v);
	if (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DEAD) or (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED) then
		local rActor = ActorManager.resolveActor(v);
		if rActor and not ActionInjury.isDead(rActor) then
			sStatus = ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL;
		end
	end
	return nPercent, sStatus, nHP;
end

function isDyingOrDead(v)
	local rActor = ActorManager.resolveActor(v);
	if not rActor then
		return false;
	end
	return ActionInjury.isDown(rActor) or _fnIsDyingOrDead(rActor);
end

--
-- Actors
--

function resolveActor(node)
	while node do
		local nodeParent = DB.getParent(node);
		if CombatManager.isTrackerCT(node) then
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
-- Basic Speed
--

function getBasicSpeed(nodeActor)
	return StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, "attributes.basicspeed", ""), 0);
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

local function getAttributeStat(nodeActor, sName)
	local sAttribute = _tAttributeNames[StringManager.trim(sName:lower())];
	local nodeAttribute = sAttribute and DB.getChild(nodeActor, "attributes." .. sAttribute);
	if not nodeAttribute then
		return nil;
	end
	return { name = sAttribute, statType = "attribute", level = DB.getValue(nodeAttribute, "", 0) };
end

local function matchesKind(sStatType, sKind, tKinds)
	-- An NPC's abilities have no kind, so they match any prefix
	if sStatType == "ability" then
		return true;
	elseif sKind then
		return sKind == sStatType;
	end
	return not tKinds or tKinds[sStatType];
end

-- Adds the first ability of one list that matches each reference without a match yet
local function addAbilityStats(tStats, nodeActor, tList, tReferences, tKinds, bWholeName)
	local tWanted = {};
	for sReference in pairs(tReferences) do
		local sName, sKind = CharAbilityManager.splitAbilityKind(sReference);
		local bMatchesKind = matchesKind(tList.sStatType, sKind, tKinds);
		if bWholeName then
			sName = sReference;
			bMatchesKind = sKind and (bMatchesKind or matchesKind(tList.sStatType, nil, tKinds));
		end
		if bMatchesKind and not tStats[sReference] then
			tWanted[sName] = tWanted[sName] or {};
			table.insert(tWanted[sName], sReference);
		end
	end
	if not next(tWanted) then
		return;
	end

	for _,nodeAbility in ipairs(DB.getChildList(nodeActor, tList.sList)) do
		local sName = DB.getValue(nodeAbility, "name", "");
		for _,sReference in ipairs(tWanted[sName] or {}) do
			tStats[sReference] = {
				node = nodeAbility,
				name = sName,
				statType = tList.sStatType,
				level = DB.getValue(nodeAbility, "level", 0),
				basis = DB.getValue(nodeAbility, "basis", CharAbilityManager.DEFAULT_BASIS_NAME),
			};
		end
		tWanted[sName] = nil;
		if not next(tWanted) then
			return;
		end
	end
end

function getStat(v, sReference, tKinds, bAbilitiesFirst)
	return ActorManagerGURPS4e.getStats(v, { sReference }, tKinds, bAbilitiesFirst)[sReference];
end

-- A reference is a name, with or without a prefix such as SKILL: that sets its kind.
-- tKinds limits the kinds of ability that a name without a prefix can match
function getStats(v, tReferences, tKinds, bAbilitiesFirst)
	local tStats = {};
	local rActor = ActorManager.resolveActor(v);
	local nodeActor = ActorManager.getCreatureNode(rActor);
	local tAbilityLists = rActor and _tAbilityLists[rActor.sType];
	if not nodeActor or not tAbilityLists then
		return tStats;
	end

	local tAttributes, tAbilityReferences = {}, {};
	for _,sReference in ipairs(tReferences) do
		if #sReference >= MIN_STAT_NAME_LENGTH then
			tAttributes[sReference] = getAttributeStat(nodeActor, sReference);
			tAbilityReferences[sReference] = bAbilitiesFirst or not tAttributes[sReference] or nil;
		end
	end
	-- The name of an ability can start with a prefix too, so then try the whole reference as a name
	for _,bWholeName in ipairs({ false, true }) do
		for _,tList in ipairs(tAbilityLists) do
			addAbilityStats(tStats, nodeActor, tList, tAbilityReferences, tKinds, bWholeName);
		end
	end
	for sReference,tStat in pairs(tAttributes) do
		tStats[sReference] = tStats[sReference] or tStat;
	end
	return tStats;
end
