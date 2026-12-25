--
-- Please see the license.html file included with this distribution for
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
local _fnMessage = nil;
local _fnEffectPostAdd = nil;
local _fnEffectPreAdd = nil;
local _fnEffectTextEncode = nil;
local _fnEffectTextDecode = nil;

local _bPrivatePreAddNotice = nil;
local _tConditionNames = {};
local _tConditionButtons = {};
local _tConditionGroups = {};
local _tOldText = {};

local function isEffectNoticePrivate(rActor, rEffect, nodeEffect)
	return ((rEffect.nGMOnly or 0) == 1) or EffectManager.isGMEffect(rActor, nodeEffect);
end

local function isEffectSourceHidden(rEffect)
	return ((rEffect.sSource or "") ~= "") and CombatManager.isCTHidden(ActorManager.getCTNode(EffectManager.getSourceActor(rEffect)));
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
	if not EffectManagerGURPS4e.setupNoTickUnits(rEffect) then
		_fnSetupDuration(rActor, rEffect);
	end
end

local function sendEffectMessage(sMsg, vActor, bGMOnly, sUser)
	_fnMessage(sMsg, vActor, bGMOnly or _bPrivatePreAddNotice, sUser);
end

local function reportMistakes(rActor, nodeEffect, rEffect)
	local tMistakes = {};
	for _,sComp in ipairs(EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))) do
		local sError = EffectManager.parseEffectCompSimple(sComp).sError;
		if sError then
			table.insert(tMistakes, string.format(Interface.getString("effect_message_mistake"), sComp, sError));
		end
	end
	if #tMistakes > 0 then
		EffectManager.message(table.concat(tMistakes, "\n"), rActor, isEffectNoticePrivate(rActor, rEffect, nodeEffect));
	end
end

local function handleEffectPostAdd(rActor, nodeEffect, rEffect)
	EffectManagerGURPS4e.replaceGroupedEffects(rActor, nodeEffect);
	EffectManagerGURPS4e.replaceOldCopies(rActor, nodeEffect);
	if _fnEffectPostAdd then
		if isEffectSourceHidden(rEffect) then
			rEffect = UtilityManager.copyDeep(rEffect);
			rEffect.sSource = "";
		end
		_fnEffectPostAdd(rActor, nodeEffect, rEffect);
	end
	reportMistakes(rActor, nodeEffect, rEffect);
	EffectOngoingManager.applyTiming(rActor, nodeEffect, EffectSyntaxManager.TIMING_ADD);
end

local function handleEffectPreAdd(rActor, rEffect)
	if not EffectManagerGURPS4e.onEffectPreAdd(rActor, rEffect) then
		return false;
	end
	if not _fnEffectPreAdd then
		return true;
	end
	local bPrevious = _bPrivatePreAddNotice;
	_bPrivatePreAddNotice = isEffectNoticePrivate(rActor, rEffect) or (not rEffect.bSkipAnnounce and hasPrivateDuplicate(rActor, rEffect));
	local bOK, vResult = pcall(_fnEffectPreAdd, rActor, rEffect);
	_bPrivatePreAddNotice = bPrevious;
	if not bOK then
		error(vResult, 0);
	end
	return vResult;
end

local function getRemainingConditionImmunities()
	return {};
end

local function handleEffectTextEncode(rEffect)
	local tOutput = {};
	local sPrevious = _fnEffectTextEncode and _fnEffectTextEncode(rEffect) or "";
	if sPrevious ~= "" then
		table.insert(tOutput, sPrevious);
	end
	local sGURPS = EffectManagerGURPS4e.onEffectTextEncode(rEffect) or "";
	if sGURPS ~= "" then
		table.insert(tOutput, sGURPS);
	end
	return table.concat(tOutput, " ");
end

local function handleEffectTextDecode(sEffect, rEffect)
	local s = _fnEffectTextDecode and _fnEffectTextDecode(sEffect, rEffect) or sEffect;
	return EffectManagerGURPS4e.onEffectTextDecode(s, rEffect);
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
	EffectManagerGURPS4e.registerOldText();
	EffectOngoingManager.registerTimings();
	GameManager.setFunction("onActorGetBonus", EffectManagerGURPS4e.getScoreBonus);
	ActionsManager.registerResultHandler("effectdice", EffectManagerGURPS4e.onEffectDiceRoll);

	-- Extends EffectManager.getEffectStringConditions
	_fnGetEffectStringConditions = EffectManager.getEffectStringConditions;
	EffectManager.getEffectStringConditions = EffectManagerGURPS4e.getEffectStringConditions;

	-- Extends EffectManager.onCheckEffectAddIgnoreIsNewEffectLonger
	local fnIsNewEffectLonger = EffectManager.onCheckEffectAddIgnoreIsNewEffectLonger;
	EffectManager.onCheckEffectAddIgnoreIsNewEffectLonger = function(rEffect, nodeEffect)
		return EffectManagerGURPS4e.isNewEffectLonger(rEffect, nodeEffect, fnIsNewEffectLonger);
	end;

	local tExpirationVar = EffectVarManager.getEffectVar("sExpiration");
	if tExpirationVar then
		tExpirationVar.fDisplay = EffectManagerGURPS4e.getExpirationSummary;
	end

	-- Extends EffectManager.message
	_fnMessage = EffectManager.message;
	EffectManager.message = sendEffectMessage;

	_fnEffectPostAdd = GameManager.getFunction("onEffectPostAdd");
	_fnEffectPreAdd = GameManager.getFunction("onEffectPreAdd");
	_fnEffectTextEncode = GameManager.getFunction("onEffectTextEncode");
	_fnEffectTextDecode = GameManager.getFunction("onEffectTextDecode");
	GameManager.setFunction("onEffectPostAdd", handleEffectPostAdd);
	GameManager.setFunction("onEffectPreAdd", handleEffectPreAdd);
	GameManager.setFunction("onActorEffectConditionImmune", getRemainingConditionImmunities);
	GameManager.setFunction("onEffectTextEncode", handleEffectTextEncode);
	GameManager.setFunction("onEffectTextDecode", handleEffectTextDecode);
end

function getHealthEffectGMOnly(rActor, nGMOnly)
	if ActionsManagerGURPS4e.hideInjuryDetails(rActor) then
		return 1;
	end
	return nGMOnly or 0;
end

function addAutoEffect(rActor, sEffect, sExpiration, nGMOnly)
	EffectManager.addEffectByTable(rActor, {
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
	local tPreset = (DataCommon.conditionpresets or {})[sCondition or ""] or {};
	local sName = tPreset.sEffectName or sCondition;
	if (tPreset.sTags or "") ~= "" then
		sName = sName .. "; " .. tPreset.sTags;
	end
	return {
		sName = sName,
		nDuration = tPreset.nDuration or 0,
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
	local sMsg = string.format("%s ['%s'] -> [%s]", Interface.getString("effect_label"), rEffect.sName or "", Interface.getString(sStatusRes));
	EffectManager.message(sMsg, rActor, isEffectNoticePrivate(rActor, rEffect, nodeEffect));
end

function reactivateEffect(rActor, nodeEffect, rEffect)
	if EffectManagerGURPS4e.isImmuneToEffect(rActor, rEffect) then
		announceNotAdded(rActor, rEffect, "effect_status_targetimmune", nodeEffect);
		return;
	end
	if Session.IsHost then
		DB.setValue(nodeEffect, "isactive", "number", 1);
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
	if EffectManagerGURPS4e.isImmuneToEffect(rActor, rEffect) then
		announceNotAdded(rActor, rEffect, "effect_status_targetimmune");
		return false;
	end

	if rEffect.sExpiration == EXPIRATION_PERM then
		rEffect.nDuration = 0;
	elseif EffectManagerGURPS4e.isCountDownExpiration(rEffect.sExpiration) and ((rEffect.nDuration or 0) <= 0) then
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

	if not EffectManagerGURPS4e.isCounterExpiration(rEffect.sExpiration) then
		return true;
	end
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if (EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "") == (rEffect.sName or "")) and
				EffectManagerGURPS4e.isCounterEffect(nodeEffect) then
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
	_tConditionGroups = {};
	for sGroup,tConditions in pairs(DataCommon.conditiongroups or {}) do
		for _,sCondition in ipairs(tConditions) do
			local tPreset = (DataCommon.conditionpresets or {})[sCondition] or {};
			_tConditionGroups[sCondition:lower()] = sGroup;
			_tConditionGroups[(tPreset.sEffectName or sCondition):lower()] = sGroup;
		end
	end
end

function getEffectConditionGroups(sEffect)
	local tGroups = {};
	for _,sName in ipairs(EffectManagerGURPS4e.getEffectNames(sEffect)) do
		local sGroup = _tConditionGroups[sName];
		if sGroup then
			tGroups[sGroup] = true;
		end
	end
	return tGroups;
end

local function isInConditionGroups(nodeEffect, tGroups)
	for sGroup in pairs(EffectManagerGURPS4e.getEffectConditionGroups(DB.getValue(nodeEffect, "label", ""))) do
		if tGroups[sGroup] then
			return true;
		end
	end
	return false;
end

function replaceGroupedEffects(rActor, nodeNew)
	local tGroups = EffectManagerGURPS4e.getEffectConditionGroups(DB.getValue(nodeNew, "label", ""));
	if not next(tGroups) then
		return;
	end
	local sPathNew = DB.getPath(nodeNew);
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if (DB.getPath(nodeEffect) ~= sPathNew) and isInConditionGroups(nodeEffect, tGroups) then
			EffectManager.removeEffectByNode(rActor, nodeEffect);
		end
	end
end

--
-- Built-in effects with new text
--

local function getSavedText(sEffect)
	local rEffect = { sName = sEffect };
	EffectManager.onEffectEvalTagBonusCombine(rEffect);
	return rEffect.sName;
end

function registerOldText()
	_tOldText = {};
	local function addOldText(sNew, sOld)
		sNew = getSavedText(sNew);
		_tOldText[sNew] = _tOldText[sNew] or {};
		_tOldText[sNew][getSavedText(sOld)] = true;
	end
	for sCondition,tPreset in pairs(DataCommon.conditionpresets or {}) do
		for _,sTags in ipairs(tPreset.tOldTags or {}) do
			addOldText(EffectManagerGURPS4e.getConditionEffect(sCondition).sName, string.format("%s; %s", tPreset.sEffectName or sCondition, sTags));
		end
	end
	for _,tPreset in pairs(DataCommon.effectpresets or {}) do
		if tPreset.sOldName then
			addOldText(tPreset.sName, tPreset.sOldName);
		end
	end
end

function replaceOldCopies(rActor, nodeNew)
	local tOldText = _tOldText[getSavedText(DB.getValue(nodeNew, "label", ""))];
	if not tOldText then
		return;
	end
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if tOldText[getSavedText(DB.getValue(nodeEffect, "label", ""))] then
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

local FILTER_KEY = "gurps";
local USES_KEY = "gurpsuses";

function registerEffectQueries()
	EffectManager.registerBasicConditionals();
	local tConditions = {};
	_tConditionNames = {};
	_tConditionButtons = {};
	local function addCondition(s, bNoButton)
		local sLower = s:lower();
		if (sLower ~= "") and not _tConditionNames[sLower] then
			_tConditionNames[sLower] = s;
			_tConditionButtons[sLower] = not bNoButton;
			table.insert(tConditions, sLower);
		end
	end
	for _,s in ipairs(DataCommon.conditionnames or {}) do
		addCondition(s);
	end
	for sPreset,tPreset in pairs(DataCommon.conditionpresets or {}) do
		addCondition(tPreset.sEffectName or sPreset, tPreset.bNoButton);
	end
	for sAlias,tMembers in pairs(DataCommon.conditionaliases or {}) do
		addCondition(sAlias, true);
		local tTags = { sAlias };
		for _,sMember in ipairs(tMembers) do
			table.insert(tTags, sMember);
		end
		EffectManager.addConditionGroup({ sKey = sAlias, tTags = tTags });
	end
	for sName in pairs(DataCommon.condcomps or {}) do
		addCondition(sName, true);
	end
	for _,tPreset in pairs(DataCommon.effectpresets or {}) do
		addCondition(EffectManager.parseEffect(tPreset.sName)[1] or "", true);
	end
	ActionCore.setConditions(tConditions);
	EffectManager.setConditionalCheck("CONDITION", EffectManagerGURPS4e.onConditionCheck, tConditions);

	local tStatus = {};
	for _,s in ipairs(EffectManagerGURPS4e.getHealthStatusNames()) do
		if not _tConditionNames[s:lower()] then
			table.insert(tStatus, s:lower());
		end
	end
	table.insert(tStatus, "wounded");
	EffectManager.setConditionalCheck("STATUS", EffectManagerGURPS4e.onStatusCheck, tStatus);

	-- Extends EffectQueryManager.getConditionalCheckFromDescriptor
	EffectManager.setConditionalCheck("HP", EffectManagerGURPS4e.onHitPointsCheck, {});
	local fnFromDescriptor = EffectQueryManager.getConditionalCheckFromDescriptor;
	EffectQueryManager.getConditionalCheckFromDescriptor = function(s)
		local sKey, sCheck, bInvert = fnFromDescriptor(s);
		if ((sKey or "") == "") and EffectManagerGURPS4e.getHitPointsMultiple(sCheck) then
			return "HP", sCheck, bInvert;
		end
		return sKey, sCheck, bInvert;
	end;

	-- Extends EffectQueryManager.checkConditionParse
	local fnConditionParse = EffectQueryManager.checkConditionParse;
	EffectQueryManager.checkConditionParse = function(s)
		local sInvert, sName = StringManager.trim(s or ""):match("^(!?)%s*(.*)$");
		if ActionCore.isCondition(sName:lower()) then
			return "CONDITION", sName, (sInvert == "!");
		end
		return fnConditionParse(s);
	end;

	-- Extends EffectQueryManager.checkEffectsExpiration
	local fnEffectsExpiration = EffectQueryManager.checkEffectsExpiration;
	EffectQueryManager.checkEffectsExpiration = function(tCheckData)
		local tFilters = tCheckData and tCheckData.tFilters;
		if not (tFilters and tFilters[FILTER_KEY]) then
			return fnEffectsExpiration(tCheckData);
		end
		local tUses = tFilters[USES_KEY] or {};
		EffectManagerGURPS4e.recordUses(tCheckData, tUses);
		if not tFilters[USES_KEY] then
			EffectManagerGURPS4e.spendUses(tUses);
		end
	end;

	-- Extends EffectQueryManager.checkConditional
	local fnConditional = EffectQueryManager.checkConditional;
	EffectQueryManager.checkConditional = function(tCompData, tEffectData, tCheckData)
		return fnConditional(tCompData, tEffectData, tCheckData) and
				EffectManagerGURPS4e.checkPartCondition(tCompData, tEffectData, tCheckData);
	end;

	local fnPrevCompFilter = GameManager.getFunction("onEffectCheckCompFilter");
	GameManager.setFunction("onEffectCheckCompFilter", function(tCompData, tCheckData)
		local tDescriptors = tCheckData and tCheckData.tFilters and tCheckData.tFilters[FILTER_KEY];
		if tDescriptors then
			return EffectManagerGURPS4e.checkCompDescriptors(tCompData, tCheckData, tDescriptors);
		end
		if fnPrevCompFilter then
			return fnPrevCompFilter(tCompData, tCheckData);
		end
		return true;
	end);
end

function onConditionCheck(rActor, sCheck, ...)
	local sLower = StringManager.trim(sCheck or ""):lower();
	if EffectQueryManager.onConditionCheck(rActor, _tConditionNames[sLower] or sCheck, ...) then
		return true;
	end
	for _,s in ipairs(EffectManagerGURPS4e.getHealthStatusNames()) do
		if s:lower() == sLower then
			return EffectManagerGURPS4e.onStatusCheck(rActor, sCheck);
		end
	end
	return false;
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
local RULES_DAMAGE_ROLL = { bAdd = true, bDice = true, bMultiply = true, bDisable = true };
local RULES_DAMAGE = { bAdd = true, bDice = true, bMultiply = true };
local RULES_VULNERABILITY = { bAdd = true, bMultiply = true, sFactorOp = "x" };
local RULES_DAMAGE_REDUCTION = { bAdd = true, bMultiply = true, sFactorOp = "/", sRound = "up" };
local RULES_ADD = { bAdd = true };
local RULES_ACTION = { bAdd = true, bDice = true, bAction = true };
local RULES_FILTERS = {};
local _tTagRules = {
	["ST"] = RULES_ROLL, ["DX"] = RULES_ROLL, ["IQ"] = RULES_ROLL, ["HT"] = RULES_ROLL, ["WILL"] = RULES_ROLL, ["PER"] = RULES_ROLL,
	[TAG_CHECK] = RULES_ROLL, [TAG_SKILL] = RULES_ROLL, [TAG_SPELL] = RULES_ROLL, [TAG_POWER] = RULES_ROLL, [TAG_OTHER] = RULES_ROLL,
	[TAG_ATTACK] = RULES_ROLL, [TAG_ATTACK_AGAINST] = RULES_ROLL, [TAG_DEFENSE] = RULES_ROLL, [TAG_DEFENSE_AGAINST] = RULES_ROLL,
	[TAG_REACTION] = RULES_ROLL, [TAG_INIT] = RULES_VALUE, [TAG_MOVE] = RULES_VALUE,
	[TAG_DAMAGE] = RULES_DAMAGE_ROLL, [TAG_DAMAGE_AGAINST] = RULES_DAMAGE, [TAG_INJURY] = RULES_DAMAGE, [TAG_INJURY_AGAINST] = RULES_DAMAGE,
	[TAG_VULN] = RULES_VULNERABILITY, [TAG_DMGRED] = RULES_DAMAGE_REDUCTION, [TAG_DR] = RULES_ADD, [TAG_IMMUNE] = RULES_FILTERS,
	[TAG_COST] = RULES_ACTION, [TAG_GAIN] = RULES_ACTION, [TAG_TAKE_DAMAGE] = RULES_ACTION,
};

function getTagRules(sTag)
	return _tTagRules[(sTag or ""):upper()];
end

function getDefaultRounding(sTag)
	local tRules = EffectManagerGURPS4e.getTagRules(sTag);
	return tRules and tRules.sRound or "down";
end

function getTags()
	local tTags = {};
	for sTag in pairs(_tTagRules) do
		table.insert(tTags, sTag);
	end
	table.sort(tTags);
	return tTags;
end

local function bypassHalfPrefix(sTag)
	local sSign, sScore = (sTag or ""):match("^%[([%+%-]?)(H[TP]%d*)%]$");
	return sScore and string.format("[%s1%s]", sSign, sScore) or sTag;
end

-- Extends EffectManager.rebuildParsedEffectCompSimple, ActorEffectManager.evalEffectTags and ActorEffectManager.evalEffectTagsBonus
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
			rEffect.sName = EffectSyntaxManager.capitalizeEffectValues(rEffect.sName);
		end
		return fnEffectTags(rActor, rEffect, ...);
	end;

	local fnTagBonus = ActorEffectManager.evalEffectTagsBonus;
	ActorEffectManager.evalEffectTagsBonus = function(rActor, sTag, ...)
		if EffectAmountManager.isMarginTag(sTag) then
			local rEffect = ...;
			if type(rEffect) == "table" then
				rEffect.sGurpsMarginError = EffectAmountManager.getMarginError(EffectAmountManager.parseMarginTag(sTag))
						or "gurps_action_margin_invalid";
			end
			return nil;
		end
		if EffectAmountManager.isRoundingTag(sTag) then
			return nil;
		end
		return fnTagBonus(rActor, bypassHalfPrefix(sTag), ...);
	end;
end

--
-- Queries
--

function buildQueryData(tDescriptors, rTarget, tExtra)
	local tData = {
		rTarget = rTarget,
		tFilter = {
			[FILTER_KEY] = EffectManagerGURPS4e.buildDescriptorSet(tDescriptors),
			[USES_KEY] = tExtra and tExtra.tUses,
		},
	};
	for k,v in pairs(tExtra or {}) do
		tData[k] = v;
	end
	return tData;
end

EFFECTDICE_HIT = "hit";
EFFECTDICE_PART = "part";

-- Duration
function isCounterExpiration(sExpiration)
	return EffectDurationManager.isCounterExpiration(sExpiration);
end
function isCounterEffect(nodeEffect)
	return EffectDurationManager.isCounterEffect(nodeEffect);
end
function isCountDownExpiration(sExpiration)
	return EffectDurationManager.isCountDownExpiration(sExpiration);
end
function isNoTickExpiration(sExpiration)
	return EffectDurationManager.isNoTickExpiration(sExpiration);
end
function isNoTickEffect(nodeEffect)
	return EffectDurationManager.isNoTickEffect(nodeEffect);
end
function updatePermControls(w)
	return EffectDurationManager.updatePermControls(w);
end
function onActorStartTurn(rActor)
	return EffectDurationManager.onActorStartTurn(rActor);
end
function onActorEndTurn(rActor)
	return EffectDurationManager.onActorEndTurn(rActor);
end
function incrementCounters(rActor, sExpiration)
	return EffectDurationManager.incrementCounters(rActor, sExpiration);
end
function isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, fnIsRoundTurn)
	return EffectDurationManager.isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, fnIsRoundTurn);
end
function isActiveCounter(nodeEffect, sExpiration)
	return EffectDurationManager.isActiveCounter(nodeEffect, sExpiration);
end
function incrementCounter(nodeEffect)
	return EffectDurationManager.incrementCounter(nodeEffect);
end
function isNewEffectLonger(rEffect, nodeEffect, fnNative)
	return EffectDurationManager.isNewEffectLonger(rEffect, nodeEffect, fnNative);
end
function setupNoTickUnits(rEffect)
	return EffectDurationManager.setupNoTickUnits(rEffect);
end
function onEffectTextEncode(rEffect)
	return EffectDurationManager.onEffectTextEncode(rEffect);
end
function getExpirationSummary(nodeEffect)
	return EffectDurationManager.getExpirationSummary(nodeEffect);
end
function getExpirationTag(rEffect)
	return EffectDurationManager.getExpirationTag(rEffect);
end
function onEffectTextDecode(sEffect, rEffect)
	return EffectDurationManager.onEffectTextDecode(sEffect, rEffect);
end

-- Amount
function normalizeEffectDice(s)
	return EffectAmountManager.normalizeEffectDice(s);
end
function splitEffectAmount(s)
	return EffectAmountManager.splitEffectAmount(s);
end
function parseEffectCompSimple(s)
	return EffectAmountManager.parseEffectCompSimple(s, _fnParseEffectCompSimple);
end
function roundValue(n, sRound)
	return EffectAmountManager.roundValue(n, sRound);
end
function pickRounding(sRound1, sRound2)
	return EffectAmountManager.pickRounding(sRound1, sRound2);
end
function getAttributeScore(nodeChar, sTag)
	return EffectAmountManager.getAttributeScore(nodeChar, sTag);
end
function getScoreNames()
	return EffectAmountManager.getScoreNames();
end
function getSetActor(sTag, rActor, rTarget)
	return EffectAmountManager.getSetActor(sTag, rActor, rTarget);
end
function getScoreValues(rActor, sOnly)
	return EffectAmountManager.getScoreValues(rActor, sOnly);
end
function splitFilters(s)
	return EffectAmountManager.splitFilters(s);
end
function evalSetValue(sText, tValues, tNames)
	return EffectAmountManager.evalSetValue(sText, tValues, tNames);
end
function getCompSetValue(tCompData, rActor)
	return EffectAmountManager.getCompSetValue(tCompData, rActor);
end
function hasBracketScore(s)
	return EffectAmountManager.hasBracketScore(s);
end
function getScoreBonus(rActor, sKey)
	return EffectAmountManager.getScoreBonus(rActor, sKey);
end

function resolveRollMargins(sText, tOpening)
	local sResolved, sError = EffectAmountManager.resolveRollMargins(sText, tOpening);
	if sError then
		ChatManager.SystemMessage(Interface.getString(sError));
	end
	return sResolved;
end

function getAmountsMultiplierText(tAmounts)
	return EffectAmountManager.getAmountsMultiplierText(tAmounts);
end
function getAmountsValue(nBase, tAmounts, bNoAdd)
	return EffectAmountManager.getAmountsValue(nBase, tAmounts, bNoAdd);
end
function getAmountsValueText(tAmounts)
	return EffectAmountManager.getAmountsValueText(tAmounts);
end
function getAmountsWorkText(sBase, tAmounts)
	return EffectAmountManager.getAmountsWorkText(sBase, tAmounts);
end

-- Query
function getHealthStatusNames()
	return EffectQueryManagerGURPS4e.getHealthStatusNames();
end
function getHitPointsMultiple(s)
	return EffectQueryManagerGURPS4e.getHitPointsMultiple(s);
end
function onHitPointsCheck(rActor, sCheck)
	return EffectQueryManagerGURPS4e.onHitPointsCheck(rActor, sCheck);
end
function onStatusCheck(rActor, sCheck)
	return EffectQueryManagerGURPS4e.onStatusCheck(rActor, sCheck);
end
function getAttributeTag(sAttribute)
	return EffectQueryManagerGURPS4e.getAttributeTag(sAttribute);
end
function buildDescriptorSet(tDescriptors)
	return EffectSyntaxManager.buildDescriptorSet(tDescriptors);
end
function checkPartCondition(tCompData, tEffectData, tCheckData)
	return EffectQueryManagerGURPS4e.checkPartCondition(tCompData, tEffectData, tCheckData);
end
function checkCompDescriptors(tCompData, tCheckData, tDescriptors)
	return EffectQueryManagerGURPS4e.checkCompDescriptors(tCompData, tCheckData, tDescriptors);
end
function getEffectModifier(rActor, sTag, tDescriptors, rTarget, tExtra)
	return EffectQueryManagerGURPS4e.getEffectModifier(rActor, sTag, tDescriptors, rTarget, tExtra);
end
function getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)
	return EffectQueryManagerGURPS4e.getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra);
end
function getEffectAmounts(rActor, sTag, tDescriptors, rTarget, tExtra, tAmounts, fnSkip)
	return EffectQueryManagerGURPS4e.getEffectAmounts(rActor, sTag, tDescriptors, rTarget, tExtra, tAmounts, fnSkip);
end
function recordUses(tCheckData, tUses)
	return EffectQueryManagerGURPS4e.recordUses(tCheckData, tUses);
end
function spendUses(tUses)
	return EffectQueryManagerGURPS4e.spendUses(tUses);
end
function spendEffectParts(nodeEffect, tParts)
	return EffectQueryManagerGURPS4e.spendEffectParts(nodeEffect, tParts);
end
function getEffectMove(rActor, sMove)
	return EffectQueryManagerGURPS4e.getEffectMove(rActor, sMove);
end
function getEffectDefense(rActor, sDefense, nValue)
	return EffectQueryManagerGURPS4e.getEffectDefense(rActor, sDefense, nValue);
end
function getEffectMoveText(rActor, sMove)
	return EffectQueryManagerGURPS4e.getEffectMoveText(rActor, sMove);
end
function hasImmunity(rActor, tDescriptors, rSource)
	return EffectQueryManagerGURPS4e.hasImmunity(rActor, tDescriptors, rSource);
end
function getEffectNames(sEffect)
	return EffectQueryManagerGURPS4e.getEffectNames(sEffect);
end
function isImmuneToEffect(rActor, rEffect)
	return EffectQueryManagerGURPS4e.isImmuneToEffect(rActor, rEffect);
end

-- Ongoing
function applyOngoingEffects(rActor)
	return EffectOngoingManager.applyOngoingEffects(rActor);
end
function isEffectCompSecret(tCompData)
	return EffectOngoingManager.isEffectCompSecret(tCompData);
end
function getEffectCompKey(tComp)
	return EffectOngoingManager.getEffectCompKey(tComp);
end
function throwEffectDice(rTarget, tCompData, nMod, tRoll)
	return EffectOngoingManager.throwEffectDice(rTarget, tCompData, nMod, tRoll);
end
function onEffectDiceRoll(_, rTarget, rRoll)
	return EffectOngoingManager.onEffectDiceRoll(_, rTarget, rRoll);
end
function storeHitEffectDice(sDamagePath, sKey, nRoll)
	return EffectOngoingManager.storeHitEffectDice(sDamagePath, sKey, nRoll);
end
function getHitEffectDiceTotal(nodeDamage, tDiceComps)
	return EffectOngoingManager.getHitEffectDiceTotal(nodeDamage, tDiceComps);
end
function requestHitEffectDice(nodeDamage, rTarget, tMissing)
	return EffectOngoingManager.requestHitEffectDice(nodeDamage, rTarget, tMissing);
end
