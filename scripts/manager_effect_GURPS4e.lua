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

local function handleEffectPostAdd(rActor, nodeEffect, rEffect)
	EffectManagerGURPS4e.replaceGroupedEffects(rActor, nodeEffect);
	if _fnEffectPostAdd then
		if isEffectSourceHidden(rEffect) then
			rEffect = UtilityManager.copyDeep(rEffect);
			rEffect.sSource = "";
		end
		_fnEffectPostAdd(rActor, nodeEffect, rEffect);
	end
	EffectManagerGURPS4e.applyFatigueCost(rActor, nodeEffect);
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
	GameManager.setFunction("onActorGetBonus", EffectManagerGURPS4e.getScoreBonus);
	ActionsManager.registerResultHandler("effectdice", EffectManagerGURPS4e.onEffectDiceRoll);

	-- Extends EffectManager.getEffectStringConditions
	_fnGetEffectStringConditions = EffectManager.getEffectStringConditions;
	EffectManager.getEffectStringConditions = EffectManagerGURPS4e.getEffectStringConditions;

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
	GameManager.setFunction("onEffectTextEncode", handleEffectTextEncode);
	GameManager.setFunction("onEffectTextDecode", handleEffectTextDecode);
end

--
-- Expirations and counters
--

function isCounterExpiration(sExpiration)
	return (sExpiration == EXPIRATION_INCSTART) or (sExpiration == EXPIRATION_INCEND);
end

function isCounterEffect(nodeEffect)
	return EffectManagerGURPS4e.isCounterExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end

function isCountDownExpiration(sExpiration)
	return ((sExpiration or "") == EXPIRATION_DECSTART) or (sExpiration == EXPIRATION_DECEND);
end

function isNoTickExpiration(sExpiration)
	return (sExpiration == EXPIRATION_HOUR) or (sExpiration == EXPIRATION_DAY) or (sExpiration == EXPIRATION_PERM);
end

function isNoTickEffect(nodeEffect)
	return EffectManagerGURPS4e.isNoTickExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end

function updatePermControls(w)
	if not w or not w.expiration or (w.expiration.getValue() ~= EXPIRATION_PERM) then
		return;
	end
	for _,sControl in ipairs({ "duration", "unit", "initsource", "init" }) do
		if w[sControl] then
			w[sControl].setVisible(false);
		end
	end
	local nodeEffect = w.getDatabaseNode();
	if nodeEffect and DB.isOwner(nodeEffect) and not DB.isReadOnly(nodeEffect) and (DB.getValue(nodeEffect, "duration", 0) ~= 0) then
		DB.setValue(nodeEffect, "duration", "number", 0);
	end
end

function onActorStartTurn(rActor)
	EffectManagerGURPS4e.incrementCounters(rActor, EXPIRATION_INCSTART);
	EffectManagerGURPS4e.applyOngoingEffects(rActor);
end

function onActorEndTurn(rActor)
	EffectManagerGURPS4e.incrementCounters(rActor, EXPIRATION_INCEND);
end

function incrementCounters(rActor, sExpiration)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT then
		return;
	end

	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if EffectManagerGURPS4e.isActiveCounter(nodeEffect, sExpiration) then
			EffectManagerGURPS4e.incrementCounter(nodeEffect);
		end
	end

	local nPosition = DB.getValue(nodeCT, "initresult", 0);
	local sPathCT = DB.getPath(nodeCT);
	local bRoundTurn = nil;
	local function isRoundTurn()
		if bRoundTurn == nil then
			if sExpiration == EXPIRATION_INCSTART then
				bRoundTurn = (nPosition == 1);
			else
				local nLast = 0;
				for _,v in pairs(CombatManager.getCombatantNodes()) do
					nLast = math.max(nLast, DB.getValue(v, "initresult", 0));
				end
				bRoundTurn = (nPosition == nLast);
			end
		end
		return bRoundTurn;
	end
	CombatManager.callForEachGlobalEffect(function(nodeEffect)
		if EffectManagerGURPS4e.isActiveCounter(nodeEffect, sExpiration) and
				EffectManagerGURPS4e.isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, isRoundTurn) then
			EffectManagerGURPS4e.incrementCounter(nodeEffect);
		end
	end);
end

function isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, fnIsRoundTurn)
	if EffectVarManager.getEffectVarFromNode(nodeEffect, "sInitSource", "") == "turn" then
		return (EffectVarManager.getEffectVarFromNode(nodeEffect, "nInit", 0) == nPosition);
	end
	local rSource = EffectManager.getSourceActor(nodeEffect);
	local nodeSourceCT = rSource and ActorManager.getCTNode(rSource);
	if nodeSourceCT then
		return (DB.getPath(nodeSourceCT) == sPathCT);
	end
	return fnIsRoundTurn();
end

function isActiveCounter(nodeEffect, sExpiration)
	return (DB.getValue(nodeEffect, "isactive", 0) ~= 0) and
			(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "") == sExpiration);
end

function incrementCounter(nodeEffect)
	local nCount = EffectVarManager.getEffectVarFromNode(nodeEffect, "nDuration", 0);
	EffectVarManager.setEffectVarToNode(nodeEffect, "nDuration", nCount + 1);
end

--
-- Adding effects
--

local _tNoTickUnits = { ["hour"] = EXPIRATION_HOUR, ["day"] = EXPIRATION_DAY };

function setupNoTickUnits(rEffect)
	if not rEffect then
		return false;
	end
	local sExpiration = _tNoTickUnits[rEffect.sUnits or ""];
	if not sExpiration then
		return false;
	end
	if EffectManagerGURPS4e.isCounterExpiration(rEffect.sExpiration) or (rEffect.sExpiration == EXPIRATION_PERM) then
		rEffect.sUnits = "";
		return false;
	end
	rEffect.nDuration = rEffect.nDuration or 0;
	rEffect.sExpiration = sExpiration;
	rEffect.sUnits = "";
	return true;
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
-- Expirations in effect text
--

local _tExpirationTags = {
	[EXPIRATION_INCSTART] = "[INCSTART]",
	[EXPIRATION_INCEND] = "[INCEND]",
	[EXPIRATION_HOUR] = "[UNITS HR]",
	[EXPIRATION_DAY] = "[UNITS DAY]",
	[EXPIRATION_PERM] = "[PERM]",
};
local _tLegacyUnitTags = {
	["sec"] = "[UNITS SEC]",
	["sec+"] = "[UNITS SEC+]",
	["min"] = "[UNITS MIN]",
	["hr"] = "[UNITS HR]",
};

function onEffectTextEncode(rEffect)
	local tOutput = {};
	local sExpiration = EffectManagerGURPS4e.getExpirationTag(rEffect);
	if sExpiration ~= "" then
		table.insert(tOutput, sExpiration);
	end
	local sLegacyUnits = _tLegacyUnitTags[rEffect.sUnits or ""];
	if sLegacyUnits then
		table.insert(tOutput, sLegacyUnits);
	end
	return table.concat(tOutput, " ");
end

function getExpirationSummary(nodeEffect)
	local s = EffectVarManager.getEffectVarExpirationSummary(nodeEffect);
	if (s or "") ~= "" then
		return s;
	end
	return EffectManagerGURPS4e.getExpirationTag({ sExpiration = EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "") });
end

function getExpirationTag(rEffect)
	return _tExpirationTags[rEffect.sExpiration or ""] or "";
end

local function removeTag(s, sTag)
	local nCount;
	s, nCount = s:gsub("%s*%[" .. sTag .. "%]", "");
	return s, (nCount > 0);
end

function onEffectTextDecode(sEffect, rEffect)
	local s, bFound = removeTag(sEffect, "PERM");
	if bFound then
		s = removeTag(s, "UNITS [^%]]*");
		for _,sTag in ipairs({ "ENDTURN", "ENDNEXT", "INCSTART", "INCEND" }) do
			s = removeTag(s, sTag);
		end
		rEffect.sExpiration = EXPIRATION_PERM;
		return s;
	end

	if s:match("%[ENDNEXT%]") then
		return (removeTag(s, "UNITS [^%]]*"));
	end

	local bHour, bDay;
	s, bHour = removeTag(s, "UNITS HR");
	s, bDay = removeTag(s, "UNITS DAY");
	if bHour or bDay then
		for _,sTag in ipairs({ "ENDTURN", "INCSTART", "INCEND" }) do
			s = removeTag(s, sTag);
		end
		rEffect.sExpiration = bHour and EXPIRATION_HOUR or EXPIRATION_DAY;
		return s;
	end

	for _,tExpiration in ipairs({
		{ "INCEND", EXPIRATION_INCEND },
		{ "INCSTART", EXPIRATION_INCSTART },
		{ "UNITS SEC", EXPIRATION_DECEND },
		{ "UNITS SEC%+", EXPIRATION_INCEND },
	}) do
		s, bFound = removeTag(s, tExpiration[1]);
		if bFound then
			rEffect.sExpiration = tExpiration[2];
		end
	end

	return s;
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
TAG_DAMAGE_ONGOING = "DMGO";
TAG_FATIGUE_ONGOING = "FATO";
TAG_HEAL = "HEAL";
TAG_HEAL_AGAINST = "@HEAL";
TAG_HEAL_ONGOING = "HEALO";
TAG_FATIGUE_COST = "FPCOST";

local _tAttributeTags = {
	["st"] = "ST", ["strength"] = "ST",
	["dx"] = "DX", ["dexterity"] = "DX",
	["iq"] = "IQ", ["intelligence"] = "IQ",
	["ht"] = "HT", ["health"] = "HT",
	["will"] = "WILL", ["willpower"] = "WILL",
	["per"] = "PER", ["perception"] = "PER",
};
local FILTER_KEY = "gurps";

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
		addCondition(tPreset.sEffectName or sPreset);
	end
	for sAlias,tMembers in pairs(DataCommon.conditionaliases or {}) do
		addCondition(sAlias, true);
		-- CoreRPG searches only the members. Include literal legacy effects too.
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

-- Keep the member lookup available to extensions using the original API.
function getConditionAliases(s)
	local sLower = StringManager.trim(s or ""):lower();
	for sAlias,tNames in pairs(DataCommon.conditionaliases or {}) do
		if sAlias:lower() == sLower then
			return tNames;
		end
	end
	return {};
end

function onConditionCheck(rActor, sCheck, ...)
	local sLower = StringManager.trim(sCheck or ""):lower();
	-- CoreRPG condition group keys are case-sensitive.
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

function isCondition(s)
	return (_tConditionNames[StringManager.trim(s or ""):lower()] ~= nil);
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

--
-- Amounts: dice, multipliers, set values and rounding
--

function normalizeEffectDice(s)
	local sHead, sDice, sTail = (s or ""):match("^(%s*@?%w+:%s*)([%.%w%+%-]+)(.*)$");
	if not sDice or not sDice:match("[dD]") then
		return s;
	end
	local sNew = sDice:gsub("%f[%w](%d*)[dD]%f[^%w]", "%1d6");
	if (sNew == sDice) or not DiceManager.isDiceString(sNew) then
		return s;
	end
	return sHead .. sNew .. sTail;
end

local RULES_ROLL = { bAdd = true, bMultiply = true, bSet = true, bDisable = true };
local RULES_VALUE = { bAdd = true, bMultiply = true, bSet = true };
local RULES_DAMAGE_ROLL = { bAdd = true, bDice = true, bMultiply = true, bDisable = true };
local RULES_DAMAGE = { bAdd = true, bDice = true, bMultiply = true };
local RULES_INJURY_FACTOR = { bAdd = true, bMultiply = true };
local RULES_ONGOING = { bAdd = true, bDice = true };
local RULES_ADD = { bAdd = true };
local RULES_FILTERS = {};
local _tTagRules = {
	["ST"] = RULES_ROLL, ["DX"] = RULES_ROLL, ["IQ"] = RULES_ROLL, ["HT"] = RULES_ROLL, ["WILL"] = RULES_ROLL, ["PER"] = RULES_ROLL,
	[TAG_CHECK] = RULES_ROLL, [TAG_SKILL] = RULES_ROLL, [TAG_SPELL] = RULES_ROLL, [TAG_POWER] = RULES_ROLL, [TAG_OTHER] = RULES_ROLL,
	[TAG_ATTACK] = RULES_ROLL, [TAG_ATTACK_AGAINST] = RULES_ROLL, [TAG_DEFENSE] = RULES_ROLL, [TAG_DEFENSE_AGAINST] = RULES_ROLL,
	[TAG_REACTION] = RULES_ROLL, [TAG_INIT] = RULES_VALUE, [TAG_MOVE] = RULES_VALUE,
	[TAG_DAMAGE] = RULES_DAMAGE_ROLL, [TAG_DAMAGE_AGAINST] = RULES_DAMAGE, [TAG_INJURY] = RULES_DAMAGE, [TAG_INJURY_AGAINST] = RULES_DAMAGE,
	[TAG_HEAL] = RULES_DAMAGE, [TAG_HEAL_AGAINST] = RULES_DAMAGE,
	[TAG_VULN] = RULES_INJURY_FACTOR, [TAG_DMGRED] = RULES_INJURY_FACTOR, [TAG_DR] = RULES_ADD, [TAG_IMMUNE] = RULES_FILTERS,
	[TAG_DAMAGE_ONGOING] = RULES_ONGOING, [TAG_FATIGUE_ONGOING] = RULES_ONGOING, [TAG_HEAL_ONGOING] = RULES_ONGOING,
	[TAG_FATIGUE_COST] = RULES_ADD,
};
local AMOUNT_DISABLED = "disabled";
local _tRoundingWords = { ["up"] = "up", ["down"] = "down", ["nearest"] = "nearest" };
local _tRoundingOrder = { "up", "nearest", "down" };

function getTagRules(sTag)
	return _tTagRules[(sTag or ""):upper()];
end

function getTags()
	local tTags = {};
	for sTag in pairs(_tTagRules) do
		table.insert(tTags, sTag);
	end
	table.sort(tTags);
	return tTags;
end

function splitEffectAmount(s)
	local sTag, sBody = (s or ""):match("^%s*(@?%w+):%s*(.*)$");
	local tRules = EffectManagerGURPS4e.getTagRules(sTag);
	if not (tRules and tRules.bMultiply) then
		return s, nil;
	end

	local tAmount = {};
	sBody = sBody:gsub("%[%s*(%a+)%s*%]", function(sWord)
		local sRound = _tRoundingWords[sWord:lower()];
		if sRound and not tAmount.sRound then
			tAmount.sRound = sRound;
			return " ";
		end
	end);
	sBody = StringManager.trim(sBody);

	if tRules.bSet and (sBody:sub(1, 1) == "=") then
		tAmount.sSet = StringManager.trim(sBody:sub(2));
		return sTag .. ":", tAmount;
	end

	local sWord, sAfter = sBody:match("^(%a+)(.*)$");
	if tRules.bDisable and sWord and (sWord:lower() == AMOUNT_DISABLED) and ((sAfter == "") or sAfter:match("^[%s,]")) then
		tAmount.bDisabled = true;
		return sTag .. ": " .. StringManager.trim(sAfter), tAmount;
	end

	local sOp, sNumber, sRest = sBody:match("^([xX%*/])%s*(%d*%.?%d+)(.*)$");
	local nValue = tonumber(sNumber or "") or 0;
	if sOp and (nValue > 0) and ((sRest == "") or sRest:match("^[%s,]")) then
		tAmount.sMultOp = (sOp == "/") and "/" or "x";
		tAmount.nMultValue = nValue;
		tAmount.nMult = (sOp == "/") and (1 / nValue) or nValue;
		sBody = sRest;
	end
	return sTag .. ": " .. StringManager.trim(sBody), tAmount;
end

local function bypassHalfPrefix(sTag)
	local sSign, sScore = (sTag or ""):match("^%[([%+%-]?)(H[TP]%d*)%]$");
	return sScore and string.format("[%s1%s]", sSign, sScore) or sTag;
end

-- Extends EffectManager.rebuildParsedEffectCompSimple and ActorEffectManager.evalEffectTagsBonus
function keepAmountText()
	local fnRebuild = EffectManager.rebuildParsedEffectCompSimple;
	EffectManager.rebuildParsedEffectCompSimple = function(tCompData)
		if tCompData and tCompData.bAmountTag then
			return tCompData.original or "";
		end
		return fnRebuild(tCompData);
	end;

	local fnTagBonus = ActorEffectManager.evalEffectTagsBonus;
	ActorEffectManager.evalEffectTagsBonus = function(rActor, sTag, ...)
		if _tRoundingWords[StringManager.trim(tostring(sTag or ""):sub(2, -2)):lower()] then
			return nil;
		end
		return fnTagBonus(rActor, bypassHalfPrefix(sTag), ...);
	end;
end

function parseEffectCompSimple(s)
	local sParse, tAmount = EffectManagerGURPS4e.splitEffectAmount(s);
	local tCompData = _fnParseEffectCompSimple(EffectManagerGURPS4e.normalizeEffectDice(sParse));
	if s and tCompData then
		tCompData.original = StringManager.trim(s) or "";
		tCompData.bAmountTag = (tAmount and (tAmount.sSet or tAmount.nMult or tAmount.sRound or tAmount.bDisabled) and true) or nil;
		for k,v in pairs(tAmount or {}) do
			tCompData[k] = v;
		end
	end
	return tCompData;
end

function roundValue(n, sRound)
	n = math.floor((n or 0) * 1000000 + 0.5) / 1000000;
	if sRound == "up" then
		return math.ceil(n);
	elseif sRound == "nearest" then
		return math.floor(n + 0.5);
	end
	return math.floor(n);
end

function pickRounding(sRound1, sRound2)
	for _,sRound in ipairs(_tRoundingOrder) do
		if (sRound1 == sRound) or (sRound2 == sRound) then
			return sRound;
		end
	end
	return nil;
end

--
-- Conditions and filters
--

function getHealthStatusNames()
	return {
		ActorManagerGURPS4e.STATUS_HEALTH_HEALTHY, ActorManagerGURPS4e.STATUS_HEALTH_GOOD,
		ActorManagerGURPS4e.STATUS_HEALTH_FAIR, ActorManagerGURPS4e.STATUS_HEALTH_SERIOUS,
		ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL, ActorManagerGURPS4e.STATUS_HEALTH_DEAD,
		ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED,
	};
end

function getHitPointsMultiple(s)
	local sNumber = StringManager.trim(s or ""):lower():match("^%-%s*(%d*%.?%d+)%s*[x%*]?%s*hp$");
	return tonumber(sNumber or "");
end

function onHitPointsCheck(rActor, sCheck)
	local nMultiple = EffectManagerGURPS4e.getHitPointsMultiple(sCheck);
	if not rActor or not nMultiple then
		return false;
	end
	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	if nHP <= 0 then
		return false;
	end
	return ActorManagerGURPS4e.getInjury(rActor) >= ((nMultiple + 1) * nHP);
end

function onStatusCheck(rActor, sCheck)
	local sCheckLower = StringManager.trim(sCheck or ""):lower();
	if sCheckLower == "" then
		return false;
	end
	local nPercent, sStatus = ActorManagerGURPS4e.getInjuryPercent(rActor);
	if sCheckLower == "wounded" then
		return (nPercent > 0);
	end
	return (sCheckLower == (sStatus or ""):lower());
end

function getAttributeTag(sAttribute)
	return _tAttributeTags[StringManager.trim(sAttribute or ""):lower()];
end

function buildDescriptorSet(tDescriptors)
	local tSet = {};
	for _,v in pairs(tDescriptors or {}) do
		local sWord = StringManager.trim(tostring(v or "")):lower();
		if sWord ~= "" then
			tSet[sWord] = true;
			local sBase = StringManager.trim(sWord:match("^([^%(]+)%(") or "");
			if sBase ~= "" then
				tSet[sBase] = true;
			end
		end
	end
	return tSet;
end

function checkCompDescriptors(tCompData, tCheckData, tDescriptors)
	local tFilters = tCompData and tCompData.remainder or {};
	if tCompData and tCompData.sSet then
		local nValue;
		nValue, tFilters = EffectManagerGURPS4e.getCompSetValue(tCompData, EffectManagerGURPS4e.getSetActor(tCompData.type, tCheckData.rActor, tCheckData.rTarget));
		if not nValue then
			return false;
		end
	end

	local bRequired = false;
	local bMatched = false;
	for _,s in ipairs(tFilters) do
		local sWord = StringManager.trim(s or ""):lower();
		local bNegated = StringManager.startsWith(sWord, "!");
		if bNegated then
			sWord = StringManager.trim(sWord:sub(2));
		end
		if sWord == "self" then
			if ActorManager.isEqual(tCheckData.rActor, tCheckData.rTarget) == bNegated then
				return false;
			end
		elseif sWord ~= "" then
			if bNegated then
				if tDescriptors[sWord] then
					return false;
				end
			else
				bRequired = true;
				if tDescriptors[sWord] then
					bMatched = true;
				end
			end
		end
	end
	return (not bRequired) or bMatched;
end

--
-- Set values
--

local _tScoreFields = {
	["st"] = "attributes.strength", ["strength"] = "attributes.strength",
	["dx"] = "attributes.dexterity", ["dexterity"] = "attributes.dexterity",
	["iq"] = "attributes.intelligence", ["intelligence"] = "attributes.intelligence",
	["ht"] = "attributes.health", ["health"] = "attributes.health",
	["will"] = "attributes.will", ["willpower"] = "attributes.will",
	["per"] = "attributes.perception", ["perception"] = "attributes.perception",
	["hp"] = "attributes.hitpoints",
	["fp"] = "attributes.fatiguepoints",
	["basic speed"] = "attributes.basicspeed", ["speed"] = "attributes.basicspeed",
};
local _tAbilityLists = { "abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist", "abilities.abilitieslist" };

function getAttributeScore(nodeChar, sTag)
	return DB.getValue(nodeChar, _tScoreFields[sTag:lower()], 0);
end

function getScoreNames()
	local tNames = { "basic move" };
	for sName in pairs(_tScoreFields) do
		table.insert(tNames, sName);
	end
	return tNames;
end

function getSetActor(sTag, rActor, rTarget)
	if (sTag or ""):sub(1, 1) == "@" then
		return rTarget;
	end
	return rActor;
end

function getScoreValues(rActor)
	local tValues, tNames = {}, {};
	local nodeActor = rActor and ActorManager.getCreatureNode(rActor);
	if not nodeActor then
		return tValues, tNames;
	end

	for _,sList in ipairs(_tAbilityLists) do
		for _,nodeAbility in ipairs(DB.getChildList(nodeActor, sList)) do
			local sName = StringManager.trim(DB.getValue(nodeAbility, "name", "")):lower();
			local nLevel = StringManagerGURPS4e.toNumber(DB.getValue(nodeAbility, "level", 0));
			if (sName ~= "") and nLevel and (not tValues[sName] or (nLevel > tValues[sName])) then
				tValues[sName] = nLevel;
			end
		end
	end
	for sName,sField in pairs(_tScoreFields) do
		tValues[sName] = StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, sField, 0), 0);
	end
	local nBasicMove = StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, "attributes.basicmove", "")) or StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, "basemove", ""));
	if nBasicMove then
		tValues["basic move"] = nBasicMove;
	end

	for sName in pairs(tValues) do
		table.insert(tNames, sName);
	end
	table.sort(tNames, function(a, b)
		if #a ~= #b then
			return #a > #b;
		end
		return a < b;
	end);
	return tValues, tNames;
end

function evalSetValue(sText, tValues, tNames)
	sText = sText or "";
	local sLower = sText:lower();
	local nPos = 1;
	local function skipSpaces()
		nPos = sText:find("%S", nPos) or (#sText + 1);
	end
	local function readName()
		for _,sName in ipairs(tNames or {}) do
			local nEnd = nPos + #sName - 1;
			if (sLower:sub(nPos, nEnd) == sName) and not sLower:sub(nEnd + 1, nEnd + 1):match("[%w_]") then
				nPos = nEnd + 1;
				return tValues[sName];
			end
		end
		return nil;
	end

	local readSum;
	local function readValue()
		skipSpaces();
		local c = sText:sub(nPos, nPos);
		if (c == "-") or (c == "+") then
			nPos = nPos + 1;
			local n = readValue();
			return n and ((c == "-") and -n or n);
		elseif c == "(" then
			nPos = nPos + 1;
			local n = readSum();
			skipSpaces();
			if not n or (sText:sub(nPos, nPos) ~= ")") then
				return nil;
			end
			nPos = nPos + 1;
			return n;
		elseif c == '"' then
			local nEnd = sText:find('"', nPos + 1, true);
			if not nEnd then
				return nil;
			end
			local n = tValues[StringManager.trim(sLower:sub(nPos + 1, nEnd - 1))];
			nPos = nEnd + 1;
			return n;
		end
		local n = readName();
		if n then
			return n;
		end
		local sNumber = sText:match("^%d*%.?%d+", nPos);
		if sNumber and not sText:sub(nPos + #sNumber, nPos + #sNumber):match("[%a_]") then
			nPos = nPos + #sNumber;
			return tonumber(sNumber);
		end
		return nil;
	end
	local function readProduct()
		local n = readValue();
		while n do
			skipSpaces();
			local c = sText:sub(nPos, nPos);
			if ((c == "x") or (c == "X")) and sText:match("^[xX]%s*[%d%.%(]", nPos) then
				c = "*";
			end
			if (c ~= "*") and (c ~= "/") then
				break;
			end
			nPos = nPos + 1;
			local n2 = readValue();
			if not n2 or ((c == "/") and (n2 == 0)) then
				return nil;
			end
			n = (c == "*") and (n * n2) or (n / n2);
		end
		return n;
	end
	readSum = function()
		local n = readProduct();
		while n do
			skipSpaces();
			local c = sText:sub(nPos, nPos);
			if (c ~= "+") and (c ~= "-") then
				break;
			end
			nPos = nPos + 1;
			local n2 = readProduct();
			if not n2 then
				return nil;
			end
			n = (c == "+") and (n + n2) or (n - n2);
		end
		return n;
	end

	local nValue = readSum();
	skipSpaces();
	if not nValue or (sText:sub(nPos, nPos) == ")") then
		return nil, nil;
	end
	return nValue, sText:sub(nPos);
end

function getCompSetValue(tCompData, rActor)
	if not tCompData or not tCompData.sSet then
		return nil, nil, nil;
	end
	local nValue, sRest = EffectManagerGURPS4e.evalSetValue(tCompData.sSet, EffectManagerGURPS4e.getScoreValues(rActor));
	if not nValue then
		return nil, nil, nil;
	end
	local tFilters = {};
	for _,sFilter in ipairs(StringManager.split(sRest, ",", true)) do
		if sFilter ~= "" then
			table.insert(tFilters, sFilter);
		end
	end
	return nValue, tFilters, StringManager.trim(tCompData.sSet:sub(1, #tCompData.sSet - #sRest));
end

--
-- Scores in brackets
--

local _tBracketScores = {
	["ST"] = "st", ["DX"] = "dx", ["IQ"] = "iq", ["HT"] = "ht", ["WILL"] = "will", ["PER"] = "per",
	["HP"] = "hp", ["FP"] = "fp", ["SPEED"] = "basic speed", ["MOVE"] = "basic move",
};

function hasBracketScore(s)
	for sScore in (s or ""):gmatch("%[[^%]%a]*(%u+)[^%]]*%]") do
		if _tBracketScores[sScore] then
			return true;
		end
	end
	return false;
end

function getScoreBonus(rActor, sKey)
	local tValues = EffectManagerGURPS4e.getScoreValues(rActor);
	return tValues[_tBracketScores[sKey] or ""] or 0;
end

--
-- Queries
--

function buildQueryData(tDescriptors, rTarget, tExtra)
	local tData = {
		rTarget = rTarget,
		tFilter = { [FILTER_KEY] = EffectManagerGURPS4e.buildDescriptorSet(tDescriptors) },
	};
	for k,v in pairs(tExtra or {}) do
		tData[k] = v;
	end
	return tData;
end

function getEffectModifier(rActor, sTag, tDescriptors, rTarget, tExtra)
	if not rActor or ((sTag or "") == "") then
		return 0, 0;
	end
	return EffectManager.getBonusMod(rActor, sTag, EffectManagerGURPS4e.buildQueryData(tDescriptors, rTarget, tExtra));
end

function getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)
	if not rActor or ((sTag or "") == "") then
		return {};
	end
	return EffectManager.getCompsDataByTag(rActor, sTag, EffectManagerGURPS4e.buildQueryData(tDescriptors, rTarget, tExtra));
end

function getEffectAmounts(rActor, sTag, tDescriptors, rTarget, tExtra, tAmounts, fnSkip)
	tAmounts = tAmounts or { tSet = {}, tAdd = {}, nAdd = 0, tMult = {}, nMult = 1, nCount = 0 };
	for _,tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)) do
		if not (fnSkip and fnSkip(tComp)) then
			if tComp.bDisabled then
				tAmounts.nCount = tAmounts.nCount + 1;
				tAmounts.bDisabled = true;
			elseif tComp.sSet then
				local nSet, _, sSum = EffectManagerGURPS4e.getCompSetValue(tComp, EffectManagerGURPS4e.getSetActor(sTag, rActor, rTarget));
				if nSet then
					nSet = EffectManagerGURPS4e.roundValue(nSet, tComp.sRound);
					tAmounts.nCount = tAmounts.nCount + 1;
					table.insert(tAmounts.tSet, tComp);
					if not tAmounts.nSet or (nSet < tAmounts.nSet) then
						tAmounts.nSet, tAmounts.tSetComp, tAmounts.sSetSum = nSet, tComp, sSum;
					end
				end
			elseif tComp.nMult then
				tAmounts.nCount = tAmounts.nCount + 1;
				table.insert(tAmounts.tMult, tComp);
				tAmounts.nMult = tAmounts.nMult * tComp.nMult;
				tAmounts.sMultRound = EffectManagerGURPS4e.pickRounding(tAmounts.sMultRound, tComp.sRound);
			else
				tAmounts.nCount = tAmounts.nCount + 1;
				table.insert(tAmounts.tAdd, tComp);
				tAmounts.nAdd = tAmounts.nAdd + (tComp.mod or 0);
				tAmounts.sAddRound = EffectManagerGURPS4e.pickRounding(tAmounts.sAddRound, tComp.sRound);
			end
		end
	end
	return tAmounts;
end

function getAmountsMultiplierText(tAmounts)
	local tText = {};
	for _,tComp in ipairs(tAmounts.tMult or {}) do
		table.insert(tText, string.format("%s%s", tComp.sMultOp, tostring(tComp.nMultValue)));
	end
	local sText = table.concat(tText, " ");
	if tAmounts.sMultRound and (tAmounts.sMultRound ~= "down") then
		sText = string.format("%s %s", sText, tAmounts.sMultRound);
	end
	return sText;
end

function getAmountsValue(nBase, tAmounts, bNoAdd)
	local nValue = tAmounts.nSet or nBase or 0;
	if #tAmounts.tMult > 0 then
		nValue = EffectManagerGURPS4e.roundValue(nValue * tAmounts.nMult, tAmounts.sMultRound);
	end
	if not bNoAdd then
		nValue = nValue + EffectManagerGURPS4e.roundValue(tAmounts.nAdd, tAmounts.sAddRound);
	end
	return nValue;
end

local function getRoundingText(sRound)
	return (sRound and (sRound ~= "down")) and (" " .. sRound) or "";
end

function getAmountsValueText(tAmounts)
	local tText = {};
	if tAmounts.tSetComp then
		table.insert(tText, string.format("%s=%s%s", tAmounts.tSetComp.type, tAmounts.sSetSum, getRoundingText(tAmounts.tSetComp.sRound)));
	end
	for _,tComp in ipairs(tAmounts.tMult) do
		table.insert(tText, string.format("%s%s%s%s", tComp.type, tComp.sMultOp, tostring(tComp.nMultValue), getRoundingText(tComp.sRound)));
	end
	return table.concat(tText, ", ");
end

function getAmountsWorkText(sBase, tAmounts)
	local sText = tostring(sBase);
	if tAmounts.tSetComp then
		sText = tAmounts.sSetSum;
		if (#tAmounts.tMult > 0) and not sText:match("^[%w%.]+$") then
			sText = "(" .. sText .. ")";
		end
	end
	for _,tComp in ipairs(tAmounts.tMult) do
		sText = string.format("%s%s%s", sText, tComp.sMultOp, tostring(tComp.nMultValue));
	end
	return sText;
end

--
-- Move and defenses after effects
--

local function getMoveAmounts(rActor)
	if not rActor or not ActorManager.getCTNode(rActor) then
		return nil;
	end
	local tAmounts = EffectManagerGURPS4e.getEffectAmounts(rActor, TAG_MOVE, { "move" }, nil, { bIgnoreExpire = true });
	if tAmounts.nCount <= 0 then
		return nil;
	end
	return tAmounts;
end

function getEffectMove(rActor, sMove)
	local tAmounts = getMoveAmounts(rActor);
	if not tAmounts then
		return sMove, false;
	end
	return tostring(math.max(0, EffectManagerGURPS4e.getAmountsValue(StringManagerGURPS4e.toNumber(sMove, 0), tAmounts))), true;
end

function getEffectDefense(rActor, sDefense, nValue)
	if not rActor or not ActorManager.getCTNode(rActor) then
		return nValue, false;
	end
	local tTags, tDescriptors = ActionDefense.getEffectQuery(sDefense);
	local tAmounts = nil;
	for _,sTag in ipairs(tTags) do
		tAmounts = EffectManagerGURPS4e.getEffectAmounts(rActor, sTag, tDescriptors, nil, { bIgnoreExpire = true }, tAmounts);
	end
	if tAmounts.nCount <= 0 then
		return nValue, false;
	end
	return EffectManagerGURPS4e.getAmountsValue(nValue, tAmounts), true;
end

function getEffectMoveText(rActor, sMove)
	local tAmounts = getMoveAmounts(rActor);
	if not tAmounts then
		return sMove, false;
	end
	local sResult = tostring(sMove or ""):gsub("%d+%.?%d*", function(sNumber)
		local sWhole, sAfter = sNumber:match("^(%d+)(%.?)$");
		if sWhole then
			return tostring(math.max(0, EffectManagerGURPS4e.getAmountsValue(tonumber(sWhole) or 0, tAmounts))) .. sAfter;
		end
		local nValue = (tAmounts.nSet or tonumber(sNumber) or 0) * tAmounts.nMult + tAmounts.nAdd;
		return string.format("%g", math.floor(math.max(0, nValue) * 1000 + 0.5) / 1000);
	end);
	return sResult, true;
end

--
-- Immunity
--

function hasImmunity(rActor, tDescriptors, rSource)
	return #EffectManagerGURPS4e.getEffectComps(rActor, TAG_IMMUNE, tDescriptors, rSource, { bIgnoreExpire = true }) > 0;
end

function getEffectNames(sEffect)
	local tNames = {};
	for _,sComp in ipairs(EffectManager.parseEffect(sEffect or "")) do
		local tCompData = EffectManager.parseEffectCompSimple(sComp);
		if (tCompData.type or "") == "" then
			local sName = StringManager.trim(sComp):lower();
			if sName ~= "" then
				table.insert(tNames, sName);
			end
		end
	end
	return tNames;
end

function isImmuneToEffect(rActor, rEffect)
	if not rActor or not rEffect then
		return false;
	end
	local tNames = EffectManagerGURPS4e.getEffectNames(rEffect.sName);
	if #tNames == 0 then
		return false;
	end
	local tNameSet = EffectManagerGURPS4e.buildDescriptorSet(tNames);
	for sAlias,tAliased in pairs(DataCommon.conditionaliases or {}) do
		for _,s in ipairs(tAliased) do
			if tNameSet[s:lower()] then
				table.insert(tNames, sAlias:lower());
				tNameSet[sAlias:lower()] = true;
				break;
			end
		end
	end
	local rSource = ((rEffect.sSource or "") ~= "") and EffectManager.getSourceActor(rEffect) or nil;
	for _,tCompData in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, TAG_IMMUNE, tNames, rSource, { bIgnoreExpire = true })) do
		for _,s in ipairs(tCompData.remainder or {}) do
			if tNameSet[StringManager.trim(s):lower()] then
				return true;
			end
		end
	end
	return false;
end

--
-- Ongoing damage, fatigue and healing
--

function applyOngoingEffects(rActor)
	if not Session.IsHost then
		return;
	end
	EffectManager.applyTurnChangeEffect(rActor, TAG_DAMAGE_ONGOING, EffectManagerGURPS4e.applyOngoingDamage);
	EffectManager.applyTurnChangeEffect(rActor, TAG_FATIGUE_ONGOING, EffectManagerGURPS4e.applyOngoingFatigue);
	EffectManager.applyTurnChangeEffect(rActor, TAG_HEAL_ONGOING, EffectManagerGURPS4e.applyOngoingHealing);
end

local function getOngoingText(tCompData)
	local sText = StringManager.trim((tCompData.original or ""):match("^@?%w+:%s*(.*)$") or "");
	local sName = EffectManager.parseEffect(EffectVarManager.getEffectVarFromNode(tCompData.node, "sName", ""))[1] or "";
	return sText, sName;
end

function isEffectCompSecret(tCompData)
	local nodeEffect = tCompData and tCompData.node;
	if not nodeEffect then
		return false;
	end
	return EffectManager.isGMEffect(DB.getChild(nodeEffect, "..."), nodeEffect);
end

function applyOngoingDamage(rActor, tCompData)
	local sDamage, sName = getOngoingText(tCompData);
	if sDamage ~= "" then
		ActionDamage.performOngoingRoll(rActor, sDamage, sName, EffectManagerGURPS4e.isEffectCompSecret(tCompData));
	end
end

function applyOngoingFatigue(rActor, tCompData)
	local sDamage, sName = getOngoingText(tCompData);
	if sDamage == "" then
		return;
	end
	if not sDamage:lower():match("%f[%w]fat%f[%W]") then
		sDamage = sDamage .. " fat";
	end
	ActionDamage.performOngoingRoll(rActor, sDamage, sName, EffectManagerGURPS4e.isEffectCompSecret(tCompData));
end

function applyOngoingHealing(rActor, tCompData)
	local sPool = "HP";
	for _,s in ipairs(tCompData.remainder or {}) do
		local sLower = s:lower();
		if (sLower == "fp") or (sLower == "fat") then
			sPool = "FP";
		end
	end
	local _, sName = getOngoingText(tCompData);
	InjuryManagerGURPS4e.performOngoingHealing(rActor, sPool, tCompData, sName);
end

--
-- Fatigue cost
--

function applyFatigueCost(rActor, nodeEffect)
	for _,tCompData in ipairs(EffectQueryManager.getActiveEffectCompsData(rActor, nodeEffect)) do
		if (tCompData.type == TAG_FATIGUE_COST) and (tCompData.mod > 0) then
			local _, sName = getOngoingText(tCompData);
			InjuryManagerGURPS4e.applyInjury(nil, rActor, "FP", tCompData.mod, sName, nil, EffectManagerGURPS4e.isEffectCompSecret(tCompData));
		end
	end
end

--
-- Effect dice
--

EFFECTDICE_HEAL = "heal";
EFFECTDICE_HIT = "hit";

local EFFECTDICE_TIMEOUT = 60;
local _tPendingEffectDice = {};

function getEffectCompKey(tComp)
	return string.format("%s|%d|%s", tComp.node and DB.getPath(tComp.node) or "", tComp.kComp or 0, tComp.original or "");
end

function throwEffectDice(rTarget, tCompData, nMod, tRoll)
	local rRoll = {
		sType = "effectdice",
		sDesc = "[EFFECT]",
		aDice = {},
		nMod = nMod or 0,
		sEffect = tCompData.original or "",
	};
	for k,v in pairs(tRoll or {}) do
		rRoll[k] = v;
	end
	rRoll.bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(nil, rTarget,
		rRoll.bPrivateResult or EffectManagerGURPS4e.isEffectCompSecret(tCompData));
	rRoll.bSecret = rRoll.bPrivateResult or rRoll.bSecret;
	DiceRollManager.addRollEffectDice(nil, rRoll, tCompData.dice, {});
	ActionsManager.actionDirect(nil, "effectdice", { rRoll }, rTarget);
end

function onEffectDiceRoll(_, rTarget, rRoll)
	local nTotal = tonumber(rRoll.nTotal) or 0;
	local bHeal = (rRoll.sEffectRoll == EffectManagerGURPS4e.EFFECTDICE_HEAL);

	local rMessage = ActionsManagerGURPS4e.createActionMessage(nil, rRoll);
	rMessage.sender = nil;
	local bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(nil, rTarget, rRoll.bPrivateResult);
	if bPrivateResult then
		rMessage.secret = true;
	end
	if bHeal then
		rMessage.icon = "action_heal";
	end
	rMessage.text = string.format(Interface.getString(bHeal and "effectdice_message_heal" or "effectdice_message_hit"),
		rRoll.sEffect or "", rTarget and ActorManager.resolveDisplayName(rTarget) or "");
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);

	if bHeal then
		if rTarget and (nTotal > 0) then
			InjuryManagerGURPS4e.applyHealing(rTarget, rRoll.sPool or "HP", nTotal, rRoll.sLabel, bPrivateResult);
		end
	elseif rRoll.sEffectRoll == EffectManagerGURPS4e.EFFECTDICE_HIT then
		EffectManagerGURPS4e.storeHitEffectDice(rRoll.sDamageNode or "", rRoll.sEffectKey or "", nTotal);
	end
end

local function isEffectDicePending(sPending)
	local nSince = _tPendingEffectDice[sPending];
	if not nSince then
		return false;
	end
	if (os.time() - nSince) > EFFECTDICE_TIMEOUT then
		_tPendingEffectDice[sPending] = nil;
		return false;
	end
	return true;
end

local function getStoredEffectDice(nodeDamage, sKey)
	for _,nodeRoll in ipairs(DB.getChildList(nodeDamage, "effectdice")) do
		if DB.getValue(nodeRoll, "key", "") == sKey then
			return DB.getValue(nodeRoll, "roll", 0);
		end
	end
	return nil;
end

function storeHitEffectDice(sDamagePath, sKey, nRoll)
	_tPendingEffectDice[sDamagePath .. "|" .. sKey] = nil;
	local nodeDamage = (sDamagePath ~= "") and DB.findNode(sDamagePath) or nil;
	if not nodeDamage or getStoredEffectDice(nodeDamage, sKey) then
		return;
	end
	local nodeRoll = DB.createChild(DB.createChild(nodeDamage, "effectdice"));
	DB.setValue(nodeRoll, "roll", "number", nRoll);
	DB.setValue(nodeRoll, "key", "string", sKey);
end

function getHitEffectDiceTotal(nodeDamage, tDiceComps)
	if not nodeDamage then
		return 0;
	end
	local nTotal = 0;
	local tMissing;
	for _,tComp in ipairs(tDiceComps or {}) do
		local sKey = EffectManagerGURPS4e.getEffectCompKey(tComp);
		local nRoll = getStoredEffectDice(nodeDamage, sKey);
		if nRoll then
			nTotal = nTotal + nRoll;
		else
			tMissing = tMissing or {};
			table.insert(tMissing, tComp);
		end
	end
	return nTotal, tMissing;
end

function requestHitEffectDice(nodeDamage, rTarget, tMissing)
	if not nodeDamage or not tMissing then
		return;
	end
	local sDamagePath = DB.getPath(nodeDamage);
	local bPrivateResult = InjuryManagerGURPS4e.isDamageEntryPrivate(nodeDamage, rTarget);
	local tPools = InjuryManagerGURPS4e.getInjuryPools(DB.getValue(nodeDamage, "damagetype", ""));
	local bPrivateDice = bPrivateResult or ((tPools.HP or tPools.FP) and ActionsManagerGURPS4e.hideInjuryDetails(rTarget));
	for _,tComp in ipairs(tMissing) do
		local sKey = EffectManagerGURPS4e.getEffectCompKey(tComp);
		local sPending = sDamagePath .. "|" .. sKey;
		if not isEffectDicePending(sPending) and not getStoredEffectDice(nodeDamage, sKey) then
			_tPendingEffectDice[sPending] = os.time();
			EffectManagerGURPS4e.throwEffectDice(rTarget, tComp, 0, {
				sEffectRoll = EffectManagerGURPS4e.EFFECTDICE_HIT,
				sDamageNode = sDamagePath,
				sEffectKey = sKey,
				bPrivateResult = bPrivateDice,
			});
		end
	end
end
