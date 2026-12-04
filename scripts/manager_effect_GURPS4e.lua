-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Durations are in seconds (one turn is one second). Tags, filters and examples are in EFFECTS_GUIDE.md.

-- The first three are CoreRPG's own count-down values.
EXPIRATION_DECSTART = "";
EXPIRATION_DECEND = "end";
EXPIRATION_DECENDNEXT = "endnext";
EXPIRATION_INCSTART = "incstart";
EXPIRATION_INCEND = "incend";
EXPIRATION_HOUR = "hour";
EXPIRATION_DAY = "day";
EXPIRATION_PERM = "perm";

local _fnParseEffectCompSimple = nil;

function onInit()
	EffectVarManager.setUnitDurationMult("minute", 60);

	-- GURPS dice in effects: "1d" is 1d6.
	_fnParseEffectCompSimple = EffectManager.parseEffectCompSimple;
	EffectManager.parseEffectCompSimple = EffectManagerGURPS4e.parseEffectCompSimple;
	EffectManagerGURPS4e.keepAmountText();

	-- Hours and days keep their number instead of converting to rounds.
	local fnPrevSetupDuration = EffectVarManager.onEffectAddSetupDuration;
	EffectVarManager.onEffectAddSetupDuration = function(rActor, rEffect)
		if EffectManagerGURPS4e.setupNoTickUnits(rEffect) then
			return;
		end
		fnPrevSetupDuration(rActor, rEffect);
	end;

	EffectManagerGURPS4e.registerEffectQueries();
	ActionsManager.registerResultHandler("effectdice", EffectManagerGURPS4e.onEffectDiceRoll);

	local tExpirationVar = EffectVarManager.getEffectVar("sExpiration");
	if tExpirationVar then
		tExpirationVar.fDisplay = EffectManagerGURPS4e.getExpirationSummary;
	end

	local fnPrevStartTurn = GameManager.getFunction("onActorStartTurn");
	GameManager.setFunction("onActorStartTurn", function(rActor)
		if fnPrevStartTurn then
			fnPrevStartTurn(rActor);
		end
		EffectManagerGURPS4e.onActorStartTurn(rActor);
	end);

	local fnPrevEndTurn = GameManager.getFunction("onActorEndTurn");
	GameManager.setFunction("onActorEndTurn", function(rActor)
		if fnPrevEndTurn then
			fnPrevEndTurn(rActor);
		end
		EffectManagerGURPS4e.onActorEndTurn(rActor);
	end);

	local fnPrevPreAdd = GameManager.getFunction("onEffectPreAdd");
	GameManager.setFunction("onEffectPreAdd", function(rActor, rEffect)
		if not EffectManagerGURPS4e.onEffectPreAdd(rActor, rEffect) then
			return false;
		end
		if fnPrevPreAdd then
			return fnPrevPreAdd(rActor, rEffect);
		end
		return true;
	end);

	local fnPrevTextEncode = GameManager.getFunction("onEffectTextEncode");
	GameManager.setFunction("onEffectTextEncode", function(rEffect)
		local tOutput = {};
		if fnPrevTextEncode then
			local sPrev = fnPrevTextEncode(rEffect);
			if (sPrev or "") ~= "" then
				table.insert(tOutput, sPrev);
			end
		end
		local sGURPS = EffectManagerGURPS4e.onEffectTextEncode(rEffect);
		if (sGURPS or "") ~= "" then
			table.insert(tOutput, sGURPS);
		end
		return table.concat(tOutput, " ");
	end);

	local fnPrevTextDecode = GameManager.getFunction("onEffectTextDecode");
	GameManager.setFunction("onEffectTextDecode", function(sEffect, rEffect)
		local s = sEffect;
		if fnPrevTextDecode then
			s = fnPrevTextDecode(s, rEffect) or s;
		end
		return EffectManagerGURPS4e.onEffectTextDecode(s, rEffect);
	end);
end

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

-- Global counters with no source count once per round.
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

-- CoreRPG's "hour" and "day" units become the matching no-tick expiration.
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
		-- Counters and permanent effects ignore units.
		rEffect.sUnits = "";
		return false;
	end
	rEffect.nDuration = rEffect.nDuration or 0;
	rEffect.sExpiration = sExpiration;
	rEffect.sUnits = "";
	return true;
end

-- GM-only on non-friendly combatants unless AUTOEFFVIS is "all".
function getAutoEffectGMOnly(rActor)
	if OptionsManager.isOption("AUTOEFFVIS", "all") or ActorManager.isFaction(rActor, "friend") then
		return 0;
	end
	return 1;
end
function addAutoEffect(rActor, sEffect, sExpiration)
	EffectManager.addEffectByTable(rActor, {
		sName = sEffect,
		nDuration = 0,
		sExpiration = sExpiration,
		nGMOnly = EffectManagerGURPS4e.getAutoEffectGMOnly(rActor),
	});
end
-- CT effect nodes whose first label part is sName.
function getEffectNodesByName(rActor, sName)
	local tNodes = {};
	local nodeCT = ActorManager.getCTNode(rActor);
	if nodeCT then
		for _,nodeEffect in ipairs(DB.getChildList(nodeCT, "effects")) do
			if EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))[1] == sName then
				table.insert(tNodes, nodeEffect);
			end
		end
	end
	return tNodes;
end

local function announceNotAdded(rActor, rEffect, sStatusRes)
	if rEffect.bSkipAnnounce then
		return;
	end
	local sMsg = string.format("%s ['%s'] -> [%s]", Interface.getString("effect_label"), rEffect.sName or "", Interface.getString(sStatusRes));
	EffectManager.message(sMsg, rActor, ((rEffect.nGMOnly or 0) == 1));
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

	-- No source in the CT: count on the bearer's turn.
	if (rEffect.sInitSource or "") == "" then
		local rSource = ((rEffect.sSource or "") ~= "") and EffectManager.getSourceActor(rEffect);
		if not (rSource and ActorManager.getCTNode(rSource)) then
			local nodeCT = ActorManager.getCTNode(rActor);
			if nodeCT then
				rEffect.nInit = DB.getValue(nodeCT, "initresult", 0);
			end
		end
	end

	-- Only one counter of a given name.
	if not EffectManagerGURPS4e.isCounterExpiration(rEffect.sExpiration) then
		return true;
	end
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if (EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "") == (rEffect.sName or "")) and
				EffectManagerGURPS4e.isCounterEffect(nodeEffect) then
			announceNotAdded(rActor, rEffect, "effect_status_exists");
			return false;
		end
	end
	return true;
end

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
local _tExpirationTags = {
	[EXPIRATION_INCSTART] = "[INCSTART]",
	[EXPIRATION_INCEND] = "[INCEND]",
	[EXPIRATION_HOUR] = "[UNITS HR]",
	[EXPIRATION_DAY] = "[UNITS DAY]",
	[EXPIRATION_PERM] = "[PERM]",
};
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

	s, bFound = removeTag(s, "INCEND");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCEND;
	end
	s, bFound = removeTag(s, "INCSTART");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCSTART;
	end
	s, bFound = removeTag(s, "UNITS SEC");
	if bFound then
		rEffect.sExpiration = EXPIRATION_DECEND;
	end
	s, bFound = removeTag(s, "UNITS SEC%+");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCEND;
	end

	return s;
end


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
TAG_HEAL_ONGOING = "HEALO";

local _tAttributeTags = {
	["st"] = "ST", ["strength"] = "ST",
	["dx"] = "DX", ["dexterity"] = "DX",
	["iq"] = "IQ", ["intelligence"] = "IQ",
	["ht"] = "HT", ["health"] = "HT",
	["will"] = "WILL",
	["per"] = "PER", ["perception"] = "PER",
};
-- Key for GURPS roll descriptors in CoreRPG's effect query filter data.
local FILTER_KEY = "gurps";

function registerEffectQueries()
	-- GURPS conditions are recognised by name in IF:/IFT: ("IF: Prone").
	EffectManager.registerBasicConditionals();
	local tConditions = {};
	for _,s in ipairs(DataCommon.conditions or {}) do
		table.insert(tConditions, s:lower());
	end
	-- Preset buttons can add a condition under another name.
	local tAdded = {};
	for _,tPreset in pairs(DataCommon.conditionpresets or {}) do
		local s = (tPreset.sEffectName or ""):lower();
		if (s ~= "") and not tAdded[s] then
			tAdded[s] = true;
			table.insert(tConditions, s);
		end
	end
	EffectQueryManager.setConditionalCheckDescriptors("CONDITION", tConditions);

	-- STATUS uses the GURPS health statuses ("IF: Serious").
	local tStatus = {};
	for _,s in ipairs(EffectManagerGURPS4e.getHealthStatusNames()) do
		table.insert(tStatus, s:lower());
	end
	table.insert(tStatus, "wounded");
	EffectManager.setConditionalCheck("STATUS", EffectManagerGURPS4e.onStatusCheck, tStatus);

	-- Filter by GURPS roll descriptors when a query carries them.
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

-- "DMG: 1d burn" becomes "DMG: 1d6 burn". Only the dice right after the tag change.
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

-- Amount tags can multiply ("x2.5", "/5") and round ("[up]"). Value tags can also set ("ST: =DX+2").
local _tDamageTags = { ["DMG"] = true, ["@DMG"] = true, ["INJ"] = true, ["@INJ"] = true, ["VULN"] = true, ["DMGRED"] = true };
local _tValueTags = {
	["ST"] = true, ["DX"] = true, ["IQ"] = true, ["HT"] = true, ["WILL"] = true, ["PER"] = true,
	["CHECK"] = true, ["SKILL"] = true, ["SPELL"] = true, ["POWER"] = true, ["OTHER"] = true,
	["ATK"] = true, ["@ATK"] = true, ["DEF"] = true, ["@DEF"] = true,
	["REACT"] = true, ["INIT"] = true, ["MOVE"] = true,
};
local _tRoundingWords = { ["up"] = "up", ["down"] = "down", ["nearest"] = "nearest" };
-- Precedence when parts round differently.
local _tRoundingOrder = { "up", "nearest", "down" };

-- Returns the part for CoreRPG's parser and { nMult, sMultOp, nMultValue, sSet, sRound }, or the part and nil.
function splitEffectAmount(s)
	local sTag, sBody = (s or ""):match("^%s*(@?%w+):%s*(.*)$");
	local bValueTag = sTag and _tValueTags[sTag:upper()];
	if not sTag or not (bValueTag or _tDamageTags[sTag:upper()]) then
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

	if bValueTag and (sBody:sub(1, 1) == "=") then
		tAmount.sSet = StringManager.trim(sBody:sub(2));
		return sTag .. ":", tAmount;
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

-- CoreRPG rebuilds parts from parsed values, losing multipliers, set values and rounding. Keep them as typed.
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
		return fnTagBonus(rActor, sTag, ...);
	end;
end

function parseEffectCompSimple(s)
	local sParse, tAmount = EffectManagerGURPS4e.splitEffectAmount(s);
	local tCompData = _fnParseEffectCompSimple(EffectManagerGURPS4e.normalizeEffectDice(sParse));
	if s and tCompData then
		tCompData.original = StringManager.trim(s) or "";
		tCompData.bAmountTag = (tAmount and (tAmount.sSet or tAmount.nMult or tAmount.sRound) and true) or nil;
		for k,v in pairs(tAmount or {}) do
			tCompData[k] = v;
		end
	end
	return tCompData;
end

function roundValue(n, sRound)
	-- Absorb floating point error (2.4 x 5).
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

function getHealthStatusNames()
	return {
		ActorManagerGURPS4e.STATUS_HEALTH_HEALTHY, ActorManagerGURPS4e.STATUS_HEALTH_GOOD,
		ActorManagerGURPS4e.STATUS_HEALTH_FAIR, ActorManagerGURPS4e.STATUS_HEALTH_SERIOUS,
		ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL, ActorManagerGURPS4e.STATUS_HEALTH_DEAD,
		ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED,
	};
end
-- "Wounded" is any injury.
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

function getAttributeTags(sAttribute)
	local tTags = {};
	local sTag = _tAttributeTags[StringManager.trim(sAttribute or ""):lower()];
	if sTag then
		table.insert(tTags, sTag);
	end
	return tTags;
end

-- "Guns (Pistol)" also adds "guns". Read with pairs so a nil entry doesn't cut the list short.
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

-- A filter word must match a descriptor; "!word" excludes. A set value that can't be worked out does not apply.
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

-- Set values ("ST: =DX+2"): numbers, + - * / x, brackets, and score and ability names. Filters follow the sum.

local _tScoreFields = {
	["st"] = "attributes.strength", ["strength"] = "attributes.strength",
	["dx"] = "attributes.dexterity", ["dexterity"] = "attributes.dexterity",
	["iq"] = "attributes.intelligence", ["intelligence"] = "attributes.intelligence",
	["ht"] = "attributes.health", ["health"] = "attributes.health",
	["will"] = "attributes.will",
	["per"] = "attributes.perception", ["perception"] = "attributes.perception",
	["hp"] = "attributes.hitpoints",
	["fp"] = "attributes.fatiguepoints",
	["basic speed"] = "attributes.basicspeed", ["speed"] = "attributes.basicspeed",
};
local _tAbilityLists = { "abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist", "abilities.abilitieslist" };

local function toNumber(v)
	return tonumber(tostring(v or ""):match("%-?%d+%.?%d*") or "");
end

-- "@" tags read the scores of the character faced.
function getSetActor(sTag, rActor, rTarget)
	if (sTag or ""):sub(1, 1) == "@" then
		return rTarget;
	end
	return rActor;
end

-- Returns values by lower-case name, and the names longest first. Scores are before any effect.
function getScoreValues(rActor)
	local tValues, tNames = {}, {};
	local nodeActor = rActor and ActorManager.getCreatureNode(rActor);
	if not nodeActor then
		return tValues, tNames;
	end

	for _,sList in ipairs(_tAbilityLists) do
		for _,nodeAbility in ipairs(DB.getChildList(nodeActor, sList)) do
			local sName = StringManager.trim(DB.getValue(nodeAbility, "name", "")):lower();
			local nLevel = toNumber(DB.getValue(nodeAbility, "level", 0));
			if (sName ~= "") and nLevel and (not tValues[sName] or (nLevel > tValues[sName])) then
				tValues[sName] = nLevel;
			end
		end
	end
	for sName, sField in pairs(_tScoreFields) do
		tValues[sName] = toNumber(DB.getValue(nodeActor, sField, 0)) or 0;
	end
	-- Basic Move: on the sheet, or the Move a CT entry was added with.
	local nBasicMove = toNumber(DB.getValue(nodeActor, "attributes.basicmove", "")) or toNumber(DB.getValue(nodeActor, "basemove", ""));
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

-- Returns the result and the text after the sum, or nil when it can't be worked out.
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

-- Returns the value before rounding, its filters, and the sum as written.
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

-- rTarget is the other party (IFT:, targeted effects).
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

-- tAmounts continues an earlier call. fnSkip(tComp) leaves a part out.
function getEffectAmounts(rActor, sTag, tDescriptors, rTarget, tExtra, tAmounts, fnSkip)
	tAmounts = tAmounts or { tSet = {}, tAdd = {}, nAdd = 0, tMult = {}, nMult = 1, nCount = 0 };
	for _,tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)) do
		if not (fnSkip and fnSkip(tComp)) then
			if tComp.sSet then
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
-- As shown in notes and chat: "x2 /5 up".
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
-- Set, multiply, then add (unless bNoAdd).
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
-- Roll note: "ST=DX+2, CHECKx1.5".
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
-- Working from sBase: "(DX+2)/2x1.5".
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

-- Never below 0. Returns sMove and false when there are no MOVE effects.
function getEffectMove(rActor, sMove)
	if not rActor or not ActorManager.getCTNode(rActor) then
		return sMove, false;
	end
	local tAmounts = EffectManagerGURPS4e.getEffectAmounts(rActor, TAG_MOVE, { "move" }, nil, { bIgnoreExpire = true });
	if tAmounts.nCount <= 0 then
		return sMove, false;
	end
	return tostring(math.max(0, EffectManagerGURPS4e.getAmountsValue(toNumber(sMove) or 0, tAmounts))), true;
end

-- With no attacker or weapon named. Returns nValue and false when there are no effects.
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

-- Vehicle Move text ("2/15*"): each number changes, and decimals are not rounded.
function getEffectMoveText(rActor, sMove)
	if not rActor or not ActorManager.getCTNode(rActor) then
		return sMove, false;
	end
	local tAmounts = EffectManagerGURPS4e.getEffectAmounts(rActor, TAG_MOVE, { "move" }, nil, { bIgnoreExpire = true });
	if tAmounts.nCount <= 0 then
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

-- An IMMUNE without words doesn't block.
function isImmuneToEffect(rActor, rEffect)
	if not rActor or not rEffect then
		return false;
	end
	local tNames = EffectManagerGURPS4e.getEffectNames(rEffect.sName);
	if #tNames == 0 then
		return false;
	end
	local tNameSet = EffectManagerGURPS4e.buildDescriptorSet(tNames);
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

-- Effect dice are secret when the effect is GM-only or its bearer is hidden.
function isEffectCompSecret(tCompData)
	local nodeEffect = tCompData and tCompData.node;
	if not nodeEffect then
		return false;
	end
	if EffectVarManager.getEffectVarFromNode(nodeEffect, "nGMOnly", 0) == 1 then
		return true;
	end
	return CombatManager.isCTHidden(DB.getChild(nodeEffect, "..."));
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

-- Dice of effects (HEALO, @DMG, INJ, @INJ). The host throws them and acts when they land.

EFFECTDICE_HEAL = "heal";
EFFECTDICE_HIT = "hit";

-- Names one part of an effect, on rolls and on the hits that wait for them.
function getEffectCompKey(tComp)
	return string.format("%s|%d|%s", tComp.node and DB.getPath(tComp.node) or "", tComp.kComp or 0, tComp.original or "");
end

-- tRoll says what the roll is for and is sent with it.
function throwEffectDice(rTarget, tCompData, nMod, tRoll)
	local rRoll = {
		sType = "effectdice",
		sDesc = "[EFFECT]",
		aDice = {},
		nMod = nMod or 0,
		sEffect = tCompData.original or "",
		bSecret = EffectManagerGURPS4e.isEffectCompSecret(tCompData) and true or nil,
	};
	for k, v in pairs(tRoll or {}) do
		rRoll[k] = v;
	end
	DiceRollManager.addRollEffectDice(nil, rRoll, tCompData.dice, {});
	ActionsManager.actionDirect(nil, "effectdice", { rRoll }, rTarget);
end

function onEffectDiceRoll(_, rTarget, rRoll)
	local nTotal = tonumber(rRoll.nTotal) or 0;
	local bHeal = (rRoll.sEffectRoll == EffectManagerGURPS4e.EFFECTDICE_HEAL);

	local rMessage = ActionsManagerGURPS4e.createActionMessage(nil, rRoll);
	rMessage.sender = nil;
	if bHeal then
		rMessage.icon = "action_heal";
	end
	rMessage.text = string.format(Interface.getString(bHeal and "effectdice_message_heal" or "effectdice_message_hit"),
		rRoll.sEffect or "", rTarget and ActorManager.resolveDisplayName(rTarget) or "");
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);

	if bHeal then
		if rTarget and (nTotal > 0) then
			InjuryManagerGURPS4e.applyHealing(rTarget, rRoll.sPool or "HP", nTotal, rRoll.sLabel);
		end
	elseif rRoll.sEffectRoll == EffectManagerGURPS4e.EFFECTDICE_HIT then
		EffectManagerGURPS4e.storeHitEffectDice(rRoll.sDamageNode or "", rRoll.sEffectKey or "", nTotal);
	end
end

-- By hit entry and effect part key, with the time thrown. Thrown again after EFFECTDICE_TIMEOUT seconds.
local _tPendingEffectDice = {};
local EFFECTDICE_TIMEOUT = 60;

local function getTime()
	return (os and os.time and os.time()) or 0;
end
local function isEffectDicePending(sPending)
	local nSince = _tPendingEffectDice[sPending];
	if not nSince then
		return false;
	end
	if (getTime() - nSince) > EFFECTDICE_TIMEOUT then
		_tPendingEffectDice[sPending] = nil;
		return false;
	end
	return true;
end
local function getStoredEffectDice(nodeDamage, sKey)
	for _, nodeRoll in ipairs(DB.getChildList(nodeDamage, "effectdice")) do
		if DB.getValue(nodeRoll, "key", "") == sKey then
			return DB.getValue(nodeRoll, "roll", 0);
		end
	end
	return nil;
end

-- The key is written last, as the damage window recalculates on it.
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

-- Each part is rolled once and kept under the entry's "effectdice".
function getEffectDiceTotal(nodeDamage, tDiceComps, rTarget)
	local nTotal, bPending = 0, false;
	if not nodeDamage then
		return nTotal, bPending;
	end
	local sDamagePath = DB.getPath(nodeDamage);
	for _, tComp in ipairs(tDiceComps or {}) do
		local sKey = EffectManagerGURPS4e.getEffectCompKey(tComp);
		local nRoll = getStoredEffectDice(nodeDamage, sKey);
		if nRoll then
			nTotal = nTotal + nRoll;
		else
			bPending = true;
			local sPending = sDamagePath .. "|" .. sKey;
			if not isEffectDicePending(sPending) then
				_tPendingEffectDice[sPending] = getTime();
				EffectManagerGURPS4e.throwEffectDice(rTarget, tComp, 0, {
					sEffectRoll = EffectManagerGURPS4e.EFFECTDICE_HIT,
					sDamageNode = sDamagePath,
					sEffectKey = sKey,
				});
			end
		end
	end
	return nTotal, bPending;
end
