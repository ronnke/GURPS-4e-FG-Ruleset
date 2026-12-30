--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

EXPIRATION_DECSTART = "";
EXPIRATION_DECEND = "end";
EXPIRATION_DECENDNEXT = "endnext";
EXPIRATION_INCSTART = "incstart";
EXPIRATION_INCEND = "incend";
EXPIRATION_HOUR = "hour";
EXPIRATION_DAY = "day";
EXPIRATION_PERM = "perm";

local _fnParseEffectCompSimple = nil;
local _fnGetEffectStringConditions = nil;
local _fnSetupDuration = nil;

local _tConditionNames = {};
local _tConditionButtons = {};
local _tConditionGroups = {};
local _tConditionClears = {};

local function isEffectNoticePrivate(rActor, rEffect, nodeEffect)
	return ((rEffect.nGMOnly or 0) == 1) or EffectManager.isGMEffect(rActor, nodeEffect);
end

local function hasPrivateDuplicate(rActor, rEffect)
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if (EffectVarManager.getEffectVarFromNode(nodeEffect, "nGMOnly", 0) == 1) and
				(EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "") == (rEffect.sName or "")) and
				(EffectVarManager.getEffectVarFromNode(nodeEffect, "sSource", "") == (rEffect.sSource or "")) then
			return true;
		end
	end
	return false;
end

local function setupEffectDuration(rActor, rEffect)
	if not EffectDurationManager.setupNoTickUnits(rEffect) then
		_fnSetupDuration(rActor, rEffect);
	end
end

local function reportMistakes(rActor, nodeEffect, rEffect)
	local tMistakes = {};
	for _,sComp in ipairs(EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))) do
		local sMistake = EffectSyntaxManager.getMistake(EffectManager.parseEffectCompSimple(sComp));
		if sMistake then
			table.insert(tMistakes, sMistake);
		end
	end
	if #tMistakes > 0 then
		EffectManager.message(table.concat(tMistakes, "\n"), rActor, isEffectNoticePrivate(rActor, rEffect, nodeEffect));
	end
end

local function handleEffectPostAdd(rActor, nodeEffect, rEffect)
	EffectManagerGURPS4e.replaceGroupedEffects(rActor, nodeEffect);
	EffectNoticeManager.announceAdded(rActor, rEffect);
	reportMistakes(rActor, nodeEffect, rEffect);
	EffectOngoingManager.applyTiming(rActor, nodeEffect, EffectSyntaxManager.TIMING_ADD);
end

local function isAddNoticePrivate(rActor, rEffect)
	return isEffectNoticePrivate(rActor, rEffect) or (not rEffect.bSkipAnnounce and hasPrivateDuplicate(rActor, rEffect));
end

local function handleEffectPreAdd(rActor, rEffect)
	if not EffectManagerGURPS4e.onEffectPreAdd(rActor, rEffect) then
		return false;
	end
	-- CoreRPG sends its duplicate notices with the effect's own GM flag
	local nGMOnly = rEffect.nGMOnly;
	if isAddNoticePrivate(rActor, rEffect) then
		rEffect.nGMOnly = 1;
	end
	local bAdd = EffectManager.onEffectPreAddDefault(rActor, rEffect);
	rEffect.nGMOnly = nGMOnly;
	return bAdd;
end

local function getRemainingConditionImmunities()
	return {};
end

function onInit()
	EffectVarManager.setUnitDurationMult("minute", 60);

	-- Extends EffectManager.parseEffectCompSimple
	_fnParseEffectCompSimple = EffectManager.parseEffectCompSimple;
	EffectManager.parseEffectCompSimple = EffectManagerGURPS4e.parseEffectCompSimple;
	EffectManagerGURPS4e.keepAmountText();

	-- Extends EffectVarManager.onEffectAddSetupDuration
	_fnSetupDuration = EffectVarManager.onEffectAddSetupDuration;
	EffectVarManager.onEffectAddSetupDuration = setupEffectDuration;

	EffectManagerGURPS4e.registerEffectQueries();
	EffectManagerGURPS4e.registerConditionGroups();
	EffectOngoingManager.registerTimings();
	GameManager.setFunction("onActorGetBonus", EffectAmountManager.getScoreBonus);
	ActionsManager.registerResultHandler("effectdice", EffectOngoingManager.onEffectDiceRoll);

	-- Extends EffectManager.getEffectStringConditions
	_fnGetEffectStringConditions = EffectManager.getEffectStringConditions;
	EffectManager.getEffectStringConditions = EffectManagerGURPS4e.getEffectStringConditions;

	EffectManager.onCheckEffectAddIgnoreIsNewEffectLonger = EffectDurationManager.isNewEffectLonger;

	local tExpirationVar = EffectVarManager.getEffectVar("sExpiration");
	if tExpirationVar then
		tExpirationVar.fDisplay = EffectDurationManager.getExpirationSummary;
	end

	GameManager.setFunction("onEffectPostAdd", handleEffectPostAdd);
	GameManager.setFunction("onEffectPreAdd", handleEffectPreAdd);
	GameManager.setFunction("onActorEffectConditionImmune", getRemainingConditionImmunities);
	GameManager.setFunction("onEffectTextEncode", EffectDurationManager.getExpirationTag);
	GameManager.setFunction("onEffectTextDecode", EffectDurationManager.onEffectTextDecode);
end

function getHealthEffectGMOnly(rActor, nGMOnly)
	if ActionsManagerGURPS4e.hideInjuryDetails(rActor) then
		return 1;
	end
	return nGMOnly or 0;
end

function addAutoEffect(rActor, sEffect, sExpiration, nGMOnly)
	return EffectManager.addEffectByTable(rActor, {
		sName = sEffect,
		nDuration = 0,
		sExpiration = sExpiration,
		nGMOnly = EffectManagerGURPS4e.getHealthEffectGMOnly(rActor, nGMOnly),
		bSkipAnnounce = true,
	});
end

function getConditionName(sCondition)
	return _tConditionNames[StringManager.trim(sCondition or ""):lower()] or sCondition;
end

function getConditionEffect(sCondition)
	sCondition = EffectManagerGURPS4e.getConditionName(sCondition);
	local tPreset = DataCommon.conditionpresets[sCondition or ""] or {};
	local sName = tPreset.sEffectName or sCondition;
	if (tPreset.sTags or "") ~= "" then
		sName = sName .. "; " .. tPreset.sTags;
	end
	return {
		sName = sName,
		nDuration = 0,
		sExpiration = tPreset.sExpiration or "",
		sApply = tPreset.sApply or "",
		sInitSource = "target",
	};
end

function addAutoCondition(rActor, sCondition, sNote, bReactivate, nGMOnly)
	local rEffect = EffectManagerGURPS4e.getConditionEffect(sCondition);
	rEffect.nGMOnly = nGMOnly;
	rEffect.bSkipAnnounce = true;
	local sName = EffectManager.parseEffect(rEffect.sName)[1];
	local tNodes = EffectManagerGURPS4e.getEffectNodesByName(rActor, sName);
	if #tNodes > 0 then
		if bReactivate and (#EffectManagerGURPS4e.getEffectNodesByName(rActor, sName, true) == 0) then
			EffectManagerGURPS4e.reactivateEffect(rActor, tNodes[1], rEffect);
		end
		return;
	end
	if (sNote or "") ~= "" then
		rEffect.sName = rEffect.sName .. "; " .. sNote;
	end
	EffectManager.addEffectByTable(rActor, rEffect);
end

function getEffectNodesByName(rActor, sName, bActiveOnly)
	local tNodes = {};
	local sLower = (sName or ""):lower();
	if sLower == "" then
		return tNodes;
	end
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if ((EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))[1] or ""):lower() == sLower) and
				(not bActiveOnly or (DB.getValue(nodeEffect, "isactive", 0) ~= 0)) then
			table.insert(tNodes, nodeEffect);
		end
	end
	return tNodes;
end

function removeEffectsByName(rActor, sName)
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, sName)) do
		EffectManager.removeEffectByNode(rActor, nodeEffect);
	end
end

local function announceNotAdded(rActor, rEffect, sStatusRes, nodeEffect)
	if rEffect.bSkipAnnounce then
		return;
	end
	EffectNoticeManager.announceStatus(rActor, rEffect.sName or "", sStatusRes, isEffectNoticePrivate(rActor, rEffect, nodeEffect));
end

function reactivateEffect(rActor, nodeEffect, rEffect)
	if EffectQueryManagerGURPS4e.isImmuneToEffect(rActor, rEffect) then
		announceNotAdded(rActor, rEffect, "effect_status_targetimmune", nodeEffect);
		return;
	end
	if Session.IsHost then
		DB.setValue(nodeEffect, "isactive", "number", 1);
		EffectManagerGURPS4e.replaceGroupedEffects(rActor, nodeEffect);
	else
		EffectManager.notifySetActive(nodeEffect);
	end
end

function onEffectPreAdd(rActor, rEffect)
	if rEffect.sGurpsMarginError then
		EffectManager.message(Interface.getString(rEffect.sGurpsMarginError), rActor,
			isEffectNoticePrivate(rActor, rEffect), rEffect.sUser);
		return false;
	end
	local bImmune, nodeImmunity = EffectQueryManagerGURPS4e.isImmuneToEffect(rActor, rEffect);
	if bImmune then
		announceNotAdded(rActor, rEffect, "effect_status_targetimmune", nodeImmunity);
		return false;
	end

	if rEffect.sExpiration == EXPIRATION_PERM then
		rEffect.nDuration = 0;
	elseif EffectDurationManager.isCountDownExpiration(rEffect.sExpiration) and ((rEffect.nDuration or 0) <= 0) then
		rEffect.sExpiration = EXPIRATION_PERM;
		rEffect.nDuration = 0;
	end

	if (rEffect.sInitSource or "") == "" then
		local rSource = ((rEffect.sSource or "") ~= "") and EffectManager.getSourceActor(rEffect);
		if not (rSource and ActorManager.getCTNode(rSource)) then
			local nodeCT = ActorManager.getCTNode(rActor);
			if nodeCT then
				rEffect.nInit = DB.getValue(nodeCT, "initresult", 0);
			end
		end
	end

	if not EffectDurationManager.isCounterExpiration(rEffect.sExpiration) then
		return true;
	end
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if (EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "") == (rEffect.sName or "")) and
				EffectDurationManager.isCounterEffect(nodeEffect) then
			announceNotAdded(rActor, rEffect, "effect_status_exists", nodeEffect);
			return false;
		end
	end
	return true;
end

--
-- Condition groups
--

function registerConditionGroups()
	for sGroup,tConditions in pairs(DataCommon.conditiongroups) do
		for _,sCondition in ipairs(tConditions) do
			local tPreset = DataCommon.conditionpresets[sCondition] or {};
			_tConditionGroups[sCondition:lower()] = sGroup;
			_tConditionGroups[(tPreset.sEffectName or sCondition):lower()] = sGroup;
		end
	end
	for sCondition,tCleared in pairs(DataCommon.conditionclears) do
		_tConditionClears[sCondition:lower()] = tCleared;
	end
end

local function getActiveNames(rActor, nodeEffect)
	local tNames = {};
	for _,tCompData in ipairs(EffectQueryManager.getActiveEffectCompsData(rActor, nodeEffect)) do
		table.insert(tNames, tCompData.original:lower());
	end
	return tNames;
end

function getEffectConditionGroups(rActor, nodeEffect)
	local tGroups = {};
	for _,sName in ipairs(getActiveNames(rActor, nodeEffect)) do
		if _tConditionGroups[sName] then
			tGroups[_tConditionGroups[sName]] = true;
		end
	end
	return tGroups;
end

local function isReplaced(rActor, nodeEffect, tGroups, tCleared)
	for _,sName in ipairs(getActiveNames(rActor, nodeEffect)) do
		if tCleared[sName] or tGroups[_tConditionGroups[sName] or ""] then
			return true;
		end
	end
	return false;
end

function replaceGroupedEffects(rActor, nodeNew)
	local tGroups, tCleared = EffectManagerGURPS4e.getEffectConditionGroups(rActor, nodeNew), {};
	for _,sName in ipairs(getActiveNames(rActor, nodeNew)) do
		for _,sCondition in ipairs(_tConditionClears[sName] or {}) do
			tCleared[sCondition:lower()] = true;
		end
	end
	if not next(tGroups) and not next(tCleared) then
		return;
	end
	local sPathNew = DB.getPath(nodeNew);
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if (DB.getPath(nodeEffect) ~= sPathNew) and isReplaced(rActor, nodeEffect, tGroups, tCleared) then
			EffectManager.removeEffectByNode(rActor, nodeEffect);
		end
	end
end

--
-- Tags
--

TAG_CHECK = "CHECK";
TAG_SKILL = "SKILL";
TAG_SPELL = "SPELL";
TAG_POWER = "POWER";
TAG_OTHER = "OTHER";
TAG_ATTACK = "ATK";
TAG_ATTACK_AGAINST = "@ATK";
TAG_DEFENSE = "DEF";
TAG_DEFENSE_AGAINST = "@DEF";
TAG_REACTION = "REACT";
TAG_INIT = "INIT";
TAG_MOVE = "MOVE";
TAG_REACH = "REACH";
TAG_DAMAGE = "DMG";
TAG_DAMAGE_AGAINST = "@DMG";
TAG_DR = "DR";
TAG_VULN = "VULN";
TAG_DMGRED = "DMGRED";
TAG_IMMUNE = "IMMUNE";
TAG_INJURY = "INJ";
TAG_INJURY_AGAINST = "@INJ";
TAG_COST = "COST";
TAG_GAIN = "GAIN";
TAG_TAKE_DAMAGE = "TAKEDMG";
TAG_RECOVER = "RECOVER";
TAG_SKIP_TURN = "SKIPTURN";

local FILTER_KEY = "gurps";
local QUERY_KEY = "gurpsquery";

local function getRegisteredCondition(sName)
	return _tConditionNames[StringManager.trim(sName):lower()];
end

local function registerConditions()
	local tConditions = {};
	local function addCondition(s, bNoButton)
		local sLower = s:lower();
		if (sLower ~= "") and not _tConditionNames[sLower] then
			_tConditionNames[sLower] = s;
			_tConditionButtons[sLower] = not bNoButton;
			table.insert(tConditions, sLower);
		end
	end
	for _,s in ipairs(DataCommon.conditionnames) do
		addCondition(s);
	end
	for sPreset,tPreset in pairs(DataCommon.conditionpresets) do
		addCondition(tPreset.sEffectName or sPreset, tPreset.bNoButton);
	end
	for sAlias,tMembers in pairs(DataCommon.conditionaliases) do
		addCondition(sAlias, true);
		local tTags = { sAlias };
		for _,sMember in ipairs(tMembers) do
			table.insert(tTags, sMember);
		end
		EffectManager.addConditionGroup({ sKey = sAlias, tTags = tTags });
	end
	for sName in pairs(DataCommon.condcomps) do
		addCondition(sName, true);
	end
	ActionCore.setConditions(tConditions);

	-- These can be checked, but have no button and stay out of CoreRPG's turn notice
	local tChecks = UtilityManager.copyDeep(tConditions);
	for _,s in ipairs({ ActorManagerGURPS4e.LOW_FATIGUE_EFFECT, ActorManagerGURPS4e.HALF_MOVE_DODGE_EFFECT }) do
		_tConditionNames[s:lower()] = s;
		table.insert(tChecks, s:lower());
	end
	EffectManager.setConditionalCheck("CONDITION", EffectManagerGURPS4e.onConditionCheck, tChecks);
end

local function registerStatusChecks()
	local tStatus = {};
	for _,s in ipairs(EffectQueryManagerGURPS4e.getHealthStatusNames()) do
		if not _tConditionNames[s:lower()] then
			table.insert(tStatus, s:lower());
		end
	end
	table.insert(tStatus, "wounded");
	EffectManager.setConditionalCheck("STATUS", EffectQueryManagerGURPS4e.onStatusCheck, tStatus);
end

local function getUnquoted(s)
	return s:match('^"([^"]*)"$') or s;
end

-- Extends EffectQueryManager.checkConditionParse
local function extendConditionParse()
	local fnParse = EffectQueryManager.checkConditionParse;
	EffectQueryManager.checkConditionParse = function(s)
		local sInvert, sName = StringManager.trim(s or ""):match("^(!?)%s*(.*)$");
		local sCondition = getRegisteredCondition(getUnquoted(sName));
		if sCondition then
			return "CONDITION", sCondition, (sInvert == "!");
		end
		local sKey, sCheck, bInvert = fnParse(s);
		sCheck = getUnquoted(sCheck);
		if (sKey or "") == "" then
			if EffectQueryManagerGURPS4e.getHitPointsMultiple(sCheck) then
				return "HP", sCheck, bInvert;
			end
		elseif not EffectQueryManager.hasConditionalCheck(sKey) then
			sCondition = getRegisteredCondition(string.format("%s (%s)", sKey, sCheck));
			if sCondition then
				return "CONDITION", sCondition, bInvert;
			end
		end
		return sKey, sCheck, bInvert;
	end;
end

-- CoreRPG finds friend, foe and neutral only in lower case
local function registerFactionCheck()
	EffectManager.setConditionalCheck("FACTION", function(rActor, sCheck, ...)
		return EffectQueryManager.onFactionCheck(rActor, sCheck:lower(), ...);
	end, EffectQueryManager.getConditionalCheckDescriptors("FACTION"));
end

-- Extends EffectQueryManager.onNameCheck
local function extendNameCheck()
	local fnName = EffectQueryManager.onNameCheck;
	EffectQueryManager.onNameCheck = function(rActor, sCheck)
		return fnName(rActor, (StringManager.encodeAsPattern(sCheck)));
	end;
end

-- Extends EffectQueryManager.onRangeCheckTargetMatch
-- The client finds nearby tokens without their height, so measure each one again.
local function extendRangeCheck()
	local nRange;
	local fnMatch = EffectQueryManager.onRangeCheckTargetMatch;
	EffectQueryManager.onRangeCheckTargetMatch = function(rActor, rTarget, tFilters)
		return ActorManager.isInRange(rActor, rTarget, nRange) and fnMatch(rActor, rTarget, tFilters);
	end;
	EffectManager.setConditionalCheck("RANGE", function(rActor, sCheck, tCheckData)
		local nOuterRange = nRange;
		sCheck = (sCheck or ""):lower();
		nRange = tonumber(sCheck:match("%d+"));
		local bResult = EffectQueryManager.onRangeCheck(rActor, sCheck, tCheckData);
		nRange = nOuterRange;
		return bResult;
	end);
end

local function onEffectCheckApply(tCheckData)
	if not EffectQueryManager.checkEffectApplyDefault(tCheckData) or not EffectQueryManagerGURPS4e.hasQueriedPart(tCheckData) then
		return false;
	end
	local nodeEffect = tCheckData.tEffectsData[tCheckData.nEffectCheck].node;
	-- A match would switch the effect back on too early
	if EffectOngoingManager.isTurnSkipped(nodeEffect) then
		return false;
	end
	-- Only the turn order waits for a roll. A question asked by a condition has a parent.
	return (tCheckData.sEffectTag ~= TAG_SKIP_TURN) or (tCheckData.tParent ~= nil) or
			not EffectRecoveryManager.isTurnUndecided(tCheckData.rActor, nodeEffect);
end

local function onEffectCheckCompFilter(tCompData, tCheckData)
	local tFilters = tCheckData and tCheckData.tFilters or {};
	if tFilters[FILTER_KEY] then
		if not EffectQueryManagerGURPS4e.checkCompDescriptors(tCompData, tCheckData, tFilters[FILTER_KEY]) then
			return false;
		end
	elseif not EffectQueryManager.checkDataCompFilterDefault(tCompData, tCheckData) then
		return false;
	end
	local tEffectData = tCheckData.tEffectsData[tCheckData.nEffectCheck];
	if not EffectQueryManagerGURPS4e.checkPartCondition(tCompData, tEffectData, tCheckData) then
		return false;
	end
	local tQuery = tFilters[QUERY_KEY];
	if tQuery and not tCheckData.tTagOptions.bIgnoreExpire then
		if EffectUseManager.isHeld(tEffectData.node, tCheckData.nCompCheck) then
			return false;
		end
		tQuery.tMatch = tCheckData.tMatch;
		tQuery.tEffectsData = tCheckData.tEffectsData;
		tQuery.rActor = tCheckData.rActor;
	end
	return true;
end

function registerEffectQueries()
	extendNameCheck();
	EffectManager.registerBasicConditionals();
	registerConditions();
	registerStatusChecks();
	registerFactionCheck();
	EffectManager.setConditionalCheck("HP", EffectQueryManagerGURPS4e.onHitPointsCheck, {});
	extendConditionParse();
	extendRangeCheck();
	GameManager.setFunction("onEffectCheckApply", onEffectCheckApply);
	GameManager.setFunction("onEffectCheckCompFilter", onEffectCheckCompFilter);
end

function onConditionCheck(rActor, sCheck, ...)
	if EffectQueryManager.onConditionCheck(rActor, EffectManagerGURPS4e.getConditionName(sCheck), ...) then
		return true;
	end
	return StringManager.contains(EffectQueryManagerGURPS4e.getHealthStatusNames(), StringManager.trim(sCheck or ""), true) and
			EffectQueryManagerGURPS4e.onStatusCheck(rActor, sCheck);
end

function hasConditionButton(s)
	return _tConditionButtons[StringManager.trim(s or ""):lower()] ~= false;
end

function getEffectStringConditions(nodeEffect, bPublicOnly, sSeparator)
	local sOutput = _fnGetEffectStringConditions(nodeEffect, bPublicOnly, sSeparator);
	if sOutput == "" then
		return "";
	end
	local bGMOnly = (EffectVarManager.getEffectVarFromNode(nodeEffect, "nGMOnly", 0) == 1);
	if bGMOnly then
		sOutput = sOutput:sub(2, -2);
	end
	local sJoin = sSeparator or " | ";
	local tNames = {};
	for sName in (sOutput .. sJoin):gmatch("(.-)" .. StringManager.encodeAsPattern(sJoin)) do
		table.insert(tNames, EffectManagerGURPS4e.getConditionName(sName));
	end
	sOutput = table.concat(tNames, sJoin);
	if bGMOnly then
		return string.format("(%s)", sOutput);
	end
	return sOutput;
end

local RULES_ROLL = { bAdd = true, bMultiply = true, bSet = true, bDisable = true };
local RULES_VALUE = { bAdd = true, bMultiply = true, bSet = true };
local RULES_DAMAGE_ROLL = { bAdd = true, bDice = true, bPerDie = true, bMultiply = true, bDisable = true };
local RULES_DAMAGE = { bAdd = true, bDice = true, bMultiply = true };
local RULES_VULNERABILITY = { bAdd = true, bMultiply = true, sFactorOp = "x" };
local RULES_DAMAGE_REDUCTION = { bAdd = true, bMultiply = true, sFactorOp = "/", sRound = "up" };
local RULES_ADD = { bAdd = true };
local RULES_ACTION = { bAdd = true, bDice = true, bAction = true };
local RULES_RECOVER = { bAction = true };
local RULES_FILTERS = {};
local _tTagRules = {
	["ST"] = RULES_ROLL, ["DX"] = RULES_ROLL, ["IQ"] = RULES_ROLL, ["HT"] = RULES_ROLL, ["WILL"] = RULES_ROLL, ["PER"] = RULES_ROLL,
	[TAG_CHECK] = RULES_ROLL, [TAG_SKILL] = RULES_ROLL, [TAG_SPELL] = RULES_ROLL, [TAG_POWER] = RULES_ROLL, [TAG_OTHER] = RULES_ROLL,
	[TAG_ATTACK] = RULES_ROLL, [TAG_ATTACK_AGAINST] = RULES_ROLL, [TAG_DEFENSE] = RULES_ROLL, [TAG_DEFENSE_AGAINST] = RULES_ROLL,
	[TAG_REACTION] = RULES_ROLL, [TAG_INIT] = RULES_VALUE, [TAG_MOVE] = RULES_VALUE, [TAG_REACH] = RULES_VALUE,
	[TAG_DAMAGE] = RULES_DAMAGE_ROLL, [TAG_DAMAGE_AGAINST] = RULES_DAMAGE, [TAG_INJURY] = RULES_DAMAGE, [TAG_INJURY_AGAINST] = RULES_DAMAGE,
	[TAG_VULN] = RULES_VULNERABILITY, [TAG_DMGRED] = RULES_DAMAGE_REDUCTION, [TAG_DR] = RULES_ADD, [TAG_IMMUNE] = RULES_FILTERS,
	[TAG_COST] = RULES_ACTION, [TAG_GAIN] = RULES_ACTION, [TAG_TAKE_DAMAGE] = RULES_ACTION, [TAG_RECOVER] = RULES_RECOVER,
};

function getTagRules(sTag)
	return _tTagRules[(sTag or ""):upper()];
end

function getDefaultRounding(sTag)
	local tRules = EffectManagerGURPS4e.getTagRules(sTag);
	return tRules and tRules.sRound or "down";
end

local MARK_OPEN = "\1";
local MARK_CLOSE = "\2";

local function prepareBracketValue(sTag, rEffect)
	if EffectAmountManager.isMarginTag(sTag) then
		rEffect.sGurpsMarginError = EffectAmountManager.getMarginError(EffectAmountManager.parseMarginTag(sTag))
				or "gurps_action_margin_invalid";
	elseif not EffectAmountManager.isRoundingTag(sTag) then
		local sSign, sScore = sTag:match("^%[([%+%-]?)(H[TP]%d*)%]$");
		return sScore and string.format("[%s1%s]", sSign, sScore) or sTag;
	end
	return MARK_OPEN .. sTag:sub(2, -2) .. MARK_CLOSE;
end

-- Extends EffectManager.rebuildParsedEffectCompSimple and ActorEffectManager.evalEffectTags
function keepAmountText()
	local fnRebuild = EffectManager.rebuildParsedEffectCompSimple;
	EffectManager.rebuildParsedEffectCompSimple = function(tCompData)
		if tCompData and tCompData.bKeepText then
			return tCompData.original or "";
		end
		return fnRebuild(tCompData);
	end;

	local fnEffectTags = ActorEffectManager.evalEffectTags;
	ActorEffectManager.evalEffectTags = function(rActor, rEffect, ...)
		if rEffect and rEffect.sName then
			rEffect.sName = EffectSyntaxManager.normalizeEffectValues(rEffect.sName);
		end
		if not rActor or not rEffect or not rEffect.sName then
			return;
		end
		rEffect.sName = rEffect.sName:gsub("[^;]+", function(sPart)
			return (sPart:gsub("%[[^%]]+%]", function(sTag)
				return prepareBracketValue(sTag, rEffect);
			end));
		end);
		fnEffectTags(rActor, rEffect, ...);
		rEffect.sName = rEffect.sName:gsub(MARK_OPEN, "["):gsub(MARK_CLOSE, "]");
	end;
end

--
-- Queries
--

function buildQueryData(tDescriptors, rTarget, tExtra)
	local tData = {
		rTarget = rTarget,
		tFilter = {
			[FILTER_KEY] = EffectSyntaxManager.buildDescriptorSet(tDescriptors),
		},
	};
	for k,v in pairs(tExtra or {}) do
		tData[k] = v;
	end
	if not tData.bIgnoreExpire then
		tData.tFilter[QUERY_KEY] = {};
		tData.bIgnoreExpire = true;
	end
	return tData;
end

function spendQueryUses(tData)
	local tQuery = tData.tFilter[QUERY_KEY];
	if not tQuery or not tQuery.tMatch then
		return;
	end
	local tUses = tData.tUses or {};
	EffectQueryManagerGURPS4e.recordUses(tQuery, tUses);
	if not tData.tUses then
		EffectQueryManagerGURPS4e.spendUses(tUses);
	end
end

--
-- Amounts
--

function parseEffectCompSimple(s)
	return EffectAmountManager.parseEffectCompSimple(s, _fnParseEffectCompSimple);
end

function resolveRollMargins(sText, tOpening)
	local sResolved, sError = EffectAmountManager.resolveRollMargins(sText, tOpening);
	if sError then
		ChatManager.SystemMessage(Interface.getString(sError));
	end
	return sResolved;
end
