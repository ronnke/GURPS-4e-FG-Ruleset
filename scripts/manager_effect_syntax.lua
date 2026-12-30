--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

TIMING_ADD = "add";
TIMING_USE = "use";
TIMING_START = "start";
TIMING_END = "end";
TIMING_EXPIRE = "expire";
RECOVERY_TIMINGS = { TIMING_START, TIMING_END };

FILTER_SELF = "self";

ATTRIBUTE_WORDS = { "st", "dx", "iq", "ht", "will", "per" };
RESIST_WORDS = { "resistance", "recovery" };
ATTACK_WORDS = { "attack", "melee", "ranged" };
DEFENSE_WORDS = { "defense", "dodge", "parry", "block", "fencing", "unbalanced" };
HURT_WORDS = { "knockdown", "consciousness", "death" };
INJURY_ROLL_WORDS = { "knockdown", "consciousness", "death", "stunned" };

local _tTagKeywords, _tKnownWords;
local _tBearerOnlyTags = { ["INIT"] = true, ["MOVE"] = true };
local _tConditionalTags = { ["IF"] = true, ["IFT"] = true, ["ELSEIF"] = true, ["ELSEIFT"] = true };
local _tInstructions = { ["ELSE"] = true, ["STACK"] = true };
local _tAfterWords = { ["start"] = true, ["end"] = true, ["endnext"] = true, ["inherit"] = true, ["second"] = true, ["seconds"] = true };
local _tTimings = { [TIMING_ADD] = true, [TIMING_USE] = true, [TIMING_START] = true, [TIMING_END] = true, [TIMING_EXPIRE] = true };
local _tPoolWords = { ["hp"] = "HP", ["fp"] = "FP", ["cp"] = "CP" };

--
-- Keywords
--

local function joinLists(...)
	local tResult, tSeen = {}, {};
	for _,tList in ipairs({ ... }) do
		for _,s in ipairs(tList) do
			local sWord = s:lower();
			if not tSeen[sWord] then
				tSeen[sWord] = true;
				table.insert(tResult, sWord);
			end
		end
	end
	return tResult;
end

local function getTagKeywords()
	if _tTagKeywords then
		return _tTagKeywords;
	end
	local tDamageTypes = DataCommon.aDamageTypeData;
	local tLocations = DataCommon.aHitLocationData;
	local tAbilityWords = joinLists(ATTRIBUTE_WORDS, { "attribute", "skill", "ability", "tech", "spell", "power", "other" });
	local tRollWords = joinLists(tAbilityWords, ATTACK_WORDS, DEFENSE_WORDS, { "stunned" }, RESIST_WORDS);
	_tTagKeywords = {
		["CHECK"] = joinLists(tRollWords, HURT_WORDS),
		["SKILL"] = joinLists({ "skill", "ability" }, ATTRIBUTE_WORDS),
		["SPELL"] = joinLists({ "spell" }, ATTRIBUTE_WORDS),
		["POWER"] = joinLists({ "power" }, ATTRIBUTE_WORDS),
		["OTHER"] = joinLists({ "other" }, ATTRIBUTE_WORDS),
		["ATK"] = ATTACK_WORDS, ["@ATK"] = ATTACK_WORDS,
		["DEF"] = DEFENSE_WORDS, ["@DEF"] = DEFENSE_WORDS,
		["REACT"] = { "reaction" }, ["INIT"] = { "initiative" }, ["MOVE"] = { "move" },
		["REACH"] = joinLists({ "melee" }, tAbilityWords),
		["DMG"] = joinLists({ "damage", "melee", "ranged" }, tDamageTypes),
		["IMMUNE"] = joinLists(tDamageTypes, INJURY_ROLL_WORDS, { "unconscious", "dead", "shock" }),
		["COST"] = tRollWords, ["GAIN"] = tRollWords, ["TAKEDMG"] = tRollWords,
	};
	for _,s in ipairs(ATTRIBUTE_WORDS) do
		_tTagKeywords[s:upper()] = joinLists(INJURY_ROLL_WORDS, RESIST_WORDS, tLocations);
	end
	for _,s in ipairs({ "@DMG", "DR", "VULN", "DMGRED", "INJ", "@INJ" }) do
		_tTagKeywords[s] = joinLists(tLocations, { "melee", "ranged" }, tDamageTypes);
	end
	return _tTagKeywords;
end

function getKeywords(sTag)
	return getTagKeywords()[sTag] or {};
end

function hasOtherCombatant(sTag)
	return not _tBearerOnlyTags[sTag];
end

-- A recovery roll carries the conditions of the effect it can end
local function takesConditions(sTag)
	return (sTag == EffectManagerGURPS4e.TAG_IMMUNE) or StringManager.contains(EffectSyntaxManager.getKeywords(sTag), "recovery");
end

local function isKeyword(sTag, sWord)
	if sWord == FILTER_SELF then
		return EffectSyntaxManager.hasOtherCombatant(sTag);
	end
	return StringManager.contains(EffectSyntaxManager.getKeywords(sTag), sWord) or (takesConditions(sTag) and ActionCore.isCondition(sWord));
end

local function isKnownWord(sWord)
	if not _tKnownWords then
		_tKnownWords = {};
		for _,tWords in pairs(getTagKeywords()) do
			for _,s in ipairs(tWords) do
				_tKnownWords[s] = true;
			end
		end
	end
	return _tKnownWords[sWord] or ActionCore.isCondition(sWord);
end

function isActionTag(sTag)
	local tRules = EffectManagerGURPS4e.getTagRules(sTag);
	return (tRules ~= nil) and (tRules.bAction == true);
end

--
-- What a roll supplies
--

-- The base name of a skill leaves out its specialty, and its tech level
local function addToSet(tSet, s)
	tSet[s] = true;
	local sBase = StringManager.trim(s:match("^[^%(]+") or "");
	for _,sName in ipairs({ sBase, (sBase:gsub("%s*/tl%d*%^?$", "")) }) do
		if sName ~= "" then
			tSet[sName] = true;
		end
	end
end

function buildDescriptorSet(tDescriptors)
	local tSet = { tAll = {}, tKeywords = {}, tNames = {} };
	local function add(v, bName)
		local s = StringManager.trim(tostring(v or "")):lower();
		if s == "" then
			return;
		end
		addToSet(tSet.tAll, s);
		if not bName then
			addToSet(tSet.tKeywords, s);
			local sAlias = DataCommon.tDamageTypeAliases[s];
			if sAlias then
				addToSet(tSet.tKeywords, sAlias);
			end
		end
		if bName or not isKnownWord(s) then
			addToSet(tSet.tNames, s);
		end
	end
	for k,v in pairs(tDescriptors or {}) do
		if k == "tNames" then
			for _,sName in pairs(v) do
				add(sName, true);
			end
		else
			add(v);
		end
	end
	return tSet;
end

local function matchFilter(tFilter, tDescriptors, bSelf)
	if tFilter.bName then
		return (tFilter.bAnyWord and tDescriptors.tAll or tDescriptors.tNames)[tFilter.sWord] == true;
	elseif tFilter.sWord == FILTER_SELF then
		return bSelf;
	end
	return tDescriptors.tKeywords[tFilter.sWord] == true;
end

local function matchGroup(tGroup, tDescriptors, bSelf)
	local bRequired, bMatched = false, false;
	for _,tFilter in ipairs(tGroup) do
		local bMatch = matchFilter(tFilter, tDescriptors, bSelf);
		if tFilter.bNot then
			if bMatch then
				return false;
			end
		else
			bRequired = true;
			bMatched = bMatched or bMatch;
		end
	end
	return bMatched or not bRequired;
end

function matchGroups(tGroups, tDescriptors, bSelf)
	for _,tGroup in ipairs(tGroups) do
		if not matchGroup(tGroup, tDescriptors, bSelf) then
			return false;
		end
	end
	return true;
end

--
-- Quotes and bracketed values
--

local MARK_QUOTE = "\1";
local MARK_ESCAPE = "\2";

local function maskQuotes(s)
	local tQuotes = {};
	local sMasked = s:gsub('\\"', MARK_ESCAPE):gsub('"([^"]*)"', function(sQuoted)
		table.insert(tQuotes, sQuoted);
		return MARK_QUOTE .. #tQuotes .. MARK_QUOTE;
	end);
	if sMasked:find('"', 1, true) then
		return s, {}, true;
	end
	return sMasked, tQuotes, false;
end

local function getQuotedName(tQuotes, sIndex)
	return StringManager.trim((tQuotes[tonumber(sIndex)] or ""):gsub(MARK_ESCAPE, '"'));
end

local function unmaskQuotes(s, tQuotes)
	return (s:gsub(MARK_QUOTE .. "(%d+)" .. MARK_QUOTE, function(sIndex)
		return '"' .. tQuotes[tonumber(sIndex)] .. '"';
	end):gsub(MARK_ESCAPE, '\\"'));
end

local function normalizeSymbols(s)
	return (StringManagerGURPS4e.normalizeMinus(s):gsub("×", "*"));
end

-- The value as CoreRPG reads it, or nil if it cannot be worked out
local function getBracketValue(s)
	local sValue = normalizeSymbols(s):gsub("%s*([%[%]%+%-%*/%^])%s*", "%1");
	if sValue:match("%a%a") then
		sValue = sValue:upper();
	end
	if EffectAmountManager.isMarginTag(sValue) or DiceManager.isDiceString(sValue:match("^%[(.*)%]$")) or
			(EffectAmountManager.hasBracketScore(sValue) and ActorEffectManager.evalEffectTagsBonus(nil, sValue)) then
		return sValue;
	end
end

local function isBracketValue(s)
	return s and (getBracketValue(s) or EffectAmountManager.hasBracketScore(s));
end

local function normalizeValues(s)
	return (s:gsub("%[[^%[%]]*%]", getBracketValue):gsub("{_[^_]+_}", normalizeSymbols));
end

local function getUnreadValue(s)
	for sValue in s:gmatch("%[[^%[%]]*%]") do
		if isBracketValue(sValue) and not getBracketValue(sValue) then
			return sValue;
		end
	end
end

function quoteName(sName)
	return '"' .. sName:gsub('"', '\\"') .. '"';
end

function splitFilters(s)
	local tFilters = {};
	local sMasked, tQuotes = maskQuotes(s or "");
	for sFilter in (sMasked .. ","):gmatch("([^,]*),") do
		sFilter = StringManager.trim(unmaskQuotes(sFilter, tQuotes));
		if sFilter ~= "" then
			table.insert(tFilters, sFilter);
		end
	end
	return tFilters;
end

local function maskValues(s)
	local nValues = 0;
	local function maskValue(sValue)
		if (sValue:sub(1, 1) == "{") or getBracketValue(sValue) then
			nValues = nValues + 1;
			return "1";
		end
	end
	s = s:gsub("{_[^_]+_}", maskValue):gsub("%[[^%[%]]*%]", maskValue);
	return s, nValues > 0;
end

function isAmountText(s)
	s = normalizeSymbols(s);
	return (s:match("^[%+%-xX%*/]%s*[%d%.%[{]") or s:match("^=") or s:match("^%d+[dD]%d*%f[^%w]") or s:lower():match("^disabled%f[^%a]") or
			s:match("^{_") or isBracketValue(s:match("^%[[^%[%]]*%]"))) and true or false;
end

--
-- Reading one part
--

local function getError(sKey, ...)
	return string.format(Interface.getString("effect_syntax_error_" .. sKey), ...);
end

local function readFilter(sFilter, sTag, tQuotes)
	local sNot, sWord = StringManager.trim(sFilter):match("^(!?)%s*(.*)$");
	if sWord == "" then
		return nil, getError("empty");
	end
	local sIndex = sWord:match("^" .. MARK_QUOTE .. "(%d+)" .. MARK_QUOTE .. "$");
	if sIndex then
		local sName = getQuotedName(tQuotes, sIndex);
		if sName == "" then
			return nil, getError("empty");
		end
		return { sWord = sName:lower(), sText = sName, bName = true, bAnyWord = (sTag == EffectManagerGURPS4e.TAG_IMMUNE), bNot = (sNot ~= "") };
	end
	local sLower = sWord:lower();
	if isKeyword(sTag, sLower) then
		return { sWord = sLower, sText = sWord, bNot = (sNot ~= "") };
	end
	sWord = unmaskQuotes(sWord, tQuotes);
	if EffectSyntaxManager.isActionTag(sTag) then
		if StringManager.contains(HURT_WORDS, sLower) then
			return nil, getError("hurtroll", sWord);
		elseif _tPoolWords[sLower] or StringManager.contains(DataCommon.aDamageTypeData, sLower) then
			return nil, getError("afteramount", sWord);
		end
	end
	return nil, getError("filter", sWord, sTag);
end

local function readGroups(s, sTag, tQuotes)
	local tGroups = {};
	while s:sub(1, 1) == "(" do
		local sGroup, sRest = s:match("^%(([^()]*)%)%s*(.*)$");
		if not sGroup then
			return nil, nil, getError(s:match("^%([^)]*%(") and "nested" or "bracket");
		end
		local tGroup = {};
		for sFilter in (sGroup .. ","):gmatch("([^,]*),") do
			local tFilter, sError = readFilter(sFilter, sTag, tQuotes);
			if not tFilter then
				return nil, nil, sError;
			end
			table.insert(tGroup, tFilter);
		end
		table.insert(tGroups, tGroup);
		s = sRest;
	end
	return tGroups, s;
end

local function splitCondition(s, bCapitalsOnly)
	s = " " .. s;
	local nStart, nEnd, sWord = s:find("%s([iI][fF][tT]?)%f[%s]");
	while nStart do
		if not bCapitalsOnly or (sWord == sWord:upper()) then
			return StringManager.trim(s:sub(1, nStart - 1)), sWord:upper(), StringManager.trim(s:sub(nEnd + 1));
		end
		nStart, nEnd, sWord = s:find("%s([iI][fF][tT]?)%f[%s]", nEnd);
	end
	return StringManager.trim(s);
end

local function capitalizeJoins(s)
	local nDepth = 0;
	return (s:gsub("%S+", function(sWord)
		local bOutside = (nDepth == 0);
		nDepth = math.max(0, nDepth + select(2, sWord:gsub("%(", "")) - select(2, sWord:gsub("%)", "")));
		local sUpper = sWord:upper();
		if bOutside and ((sUpper == "AND") or (sUpper == "OR")) then
			return sUpper;
		end
	end));
end

function getDefaultTiming(sTag)
	return (sTag == EffectManagerGURPS4e.TAG_RECOVER) and TIMING_END or TIMING_ADD;
end

local function readTiming(s, sTag)
	local sBefore, sTiming = s:match("^(.*%S)%s+[oO][nN]%s+(%S+)$");
	if not sTiming then
		return s, EffectSyntaxManager.getDefaultTiming(sTag);
	elseif (sTag == EffectManagerGURPS4e.TAG_RECOVER) and not StringManager.contains(RECOVERY_TIMINGS, sTiming:lower()) then
		return nil, nil, getError("recovertiming", sTiming);
	elseif not _tTimings[sTiming:lower()] then
		return nil, nil, getError("timing", sTiming);
	end
	return sBefore, sTiming:lower();
end

local function isPositiveAmount(s)
	local sDice = EffectAmountManager.normalizeEffectDice("TAG: " .. s):match("^TAG: (.*)$");
	return DiceManager.isDiceString(sDice) and not sDice:match("^%-");
end

local function readPools(s, sTag, tQuotes)
	local tPools = {};
	while true do
		local sIndex, sRest = s:match("^" .. MARK_QUOTE .. "(%d+)" .. MARK_QUOTE .. "%s*(.*)$");
		if sIndex then
			table.insert(tPools, { sName = getQuotedName(tQuotes, sIndex) });
		else
			local sWord;
			sWord, sRest = s:match("^(%S+)%s*(.*)$");
			if not sWord then
				return nil, getError("nopool", sTag);
			end
			local sPool = _tPoolWords[sWord:lower()];
			if not sPool then
				return nil, getError("pool", unmaskQuotes(s, tQuotes));
			end
			table.insert(tPools, { sPool = sPool });
		end
		if sRest == "" then
			return tPools;
		end
		s = sRest:match("^[tT][hH][eE][nN]%s+(.+)$");
		if not s then
			return nil, getError("then", unmaskQuotes(sRest, tQuotes));
		end
	end
end

local function readHits(sDamage)
	local tHits = DamageManager.splitDamageParts(sDamage);
	for _,sHit in ipairs(tHits) do
		local _, tDamage = DamageManager.parseDamageString(sHit);
		if not tDamage.sDamage:match("^%d") then
			return nil, getError("amount", EffectManagerGURPS4e.TAG_TAKE_DAMAGE);
		end
		if tDamage.sUnread then
			return nil, getError("type", tDamage.sUnread);
		elseif tDamage.sDamageType == "" then
			return nil, getError("notype");
		end
	end
	return tHits;
end

local function readRecovery(tPart, sTag, sRoll)
	local sAttribute, sModifier = sRoll:match("^(%a+)%s*(.*)$");
	local sName = EffectQueryManagerGURPS4e.getAttributeName(sAttribute);
	sModifier = (sModifier or ""):gsub("^[%+%-%s]*([%+%-])%s*", "%1");
	-- The minus can be inside the brackets, as in HT [-MOF]
	local sNumber, bUnresolved = maskValues((sModifier:gsub("^([%[{]_?)%-", "-%1")));
	if not sName or not (sNumber == "" or sNumber == "0" or sNumber:match("^[%+%-]%d+$")) then
		return getError("recover", sRoll);
	end
	local nMod = tonumber(sModifier);
	if nMod then
		sModifier = (nMod ~= 0) and string.format("%+d", nMod) or "";
	end
	tPart.sAmount, tPart.sWhat, tPart.bUnresolved = "", sName .. sModifier, bUnresolved;
	tPart.sAttribute = sName;
	tPart.sText = sTag .. ": " .. sNumber;
end

local function readAction(tPart, sTag, sBody, tQuotes)
	local sAct, sTiming, sError = readTiming(sBody, sTag);
	if not sAct then
		return sError;
	end
	tPart.sTiming = sTiming;
	if tPart.tGroups and (sTiming ~= TIMING_USE) then
		return getError("needsuse", sTag);
	end

	if sTag == EffectManagerGURPS4e.TAG_RECOVER then
		return readRecovery(tPart, sTag, unmaskQuotes(sAct, tQuotes));
	end
	local sAmount, sPools = sAct:match("^(%S+)%s*(.*)$");
	tPart.sAmount, tPart.sWhat = sAmount, unmaskQuotes(sPools, tQuotes);
	if sTag == EffectManagerGURPS4e.TAG_TAKE_DAMAGE then
		sAct, tPart.bUnresolved = maskValues(unmaskQuotes(sAct, tQuotes));
		tPart.tHits, sError = readHits(sAct);
		tPart.sText = sTag .. ":";
	else
		sAmount, tPart.bUnresolved = maskValues(sAmount);
		if not isPositiveAmount(sAmount) then
			return getError("amount", sTag);
		end
		tPart.tPools, sError = readPools(sPools, sTag, tQuotes);
		tPart.sText = sTag .. ": " .. sAmount;
	end
	return sError;
end

-- Without capitals, only a whole roll counts, so that "Recover: 1 per hour" stays a note
local function isRecoveryText(s)
	local sAttribute, sRest = splitCondition(normalizeSymbols(s)):match("^(%a+)%s*(.*)$");
	return EffectQueryManagerGURPS4e.getAttributeName(sAttribute) and
			(sRest == "" or sRest:match("^[%+%-%[{]") or sRest:match("^[oO][nN]%s+%S+$"));
end

local function readTag(tPart, sText)
	local sTyped, sBody = sText:match("^(@?%a+)%s*([:%(].*)$");
	local sTag = (sTyped or ""):upper();
	local tRules = sTyped and EffectManagerGURPS4e.getTagRules(sTag);
	if not tRules then
		return;
	end
	local sMasked, tQuotes, bOpenQuote = maskQuotes(sBody);
	local bGroups = (sBody:sub(1, 1) == "(");
	local bFilterOnly = (sTag == EffectManagerGURPS4e.TAG_IMMUNE);
	if sTyped ~= sTag then
		local bRule;
		if bGroups then
			bRule = bFilterOnly or (sMasked:find("%)%s*:") ~= nil);
		elseif sTag == EffectManagerGURPS4e.TAG_RECOVER then
			bRule = isRecoveryText(sBody:sub(2));
		else
			bRule = EffectSyntaxManager.isAmountText(StringManager.trim(sBody:sub(2)));
		end
		if not bRule then
			return;
		end
	end
	tPart.sTag = sTag;
	if bGroups and (sTag == EffectManagerGURPS4e.TAG_RECOVER) then
		return getError("recoverfilter");
	elseif bGroups and bOpenQuote then
		return getError("quote");
	end

	if bGroups then
		local sError;
		tPart.tGroups, sMasked, sError = readGroups(sMasked, sTag, tQuotes);
		if sError then
			return sError;
		end
	end

	local sBefore, sConditionTag, sCondition = splitCondition(sMasked);
	sMasked = sBefore;
	if sConditionTag then
		tPart.sCondition = sConditionTag .. ": " .. capitalizeJoins(unmaskQuotes(sCondition, tQuotes));
		if select(2, splitCondition(sCondition, true)) then
			return getError("condition");
		end
	end

	local sAmount = normalizeValues(normalizeSymbols(StringManager.trim(sMasked:match("^:(.*)$") or "")));
	local sUnread = getUnreadValue(sAmount);
	if sUnread then
		return getError("value", sUnread);
	end
	if tRules.bAction then
		if sAmount == "" then
			return getError("noamount", sTag);
		end
		return readAction(tPart, sTag, sAmount, tQuotes);
	end
	tPart.sAmount = unmaskQuotes(sAmount, tQuotes);
	if bFilterOnly then
		if (sMasked ~= "") and (sMasked ~= ":") then
			return getError("text", unmaskQuotes(StringManager.trim((sMasked:gsub("^:", ""))), tQuotes));
		end
	elseif bGroups and (sAmount == "") then
		return getError("noamount", sTag);
	end
	sAmount, tPart.bUnresolved = maskValues(sAmount);
	tPart.sText = sTag .. ":" .. ((sAmount ~= "") and (" " .. unmaskQuotes(sAmount, tQuotes)) or "");
end

-- The checks of an IF, IFT, ELSEIF or ELSEIFT, and how each is joined to the one before
function getChecks(tCondition)
	local tChecks = {};
	for nOr,sOr in ipairs(StringManager.splitByPattern(table.concat(tCondition.remainder, " OR "), "%s+OR%s+", true)) do
		for nAnd,sAnd in ipairs(StringManager.splitByPattern(sOr, "%s+AND%s+", true)) do
			table.insert(tChecks, { sText = sAnd, sJoin = (nAnd > 1) and "AND" or ((nOr > 1) and "OR" or nil) });
		end
	end
	return tChecks;
end

function getCheckError(sCheck)
	local sKey, sValue = EffectQueryManager.checkConditionParse(sCheck);
	if EffectQueryManager.hasConditionalCheck(sKey) and (sValue ~= "") then
		return nil;
	end
	local sName = sCheck:match("^!?%s*(.-)%s*$");
	if sName == "" then
		return getError("nocheck");
	elseif sName:find("[()]") then
		return getError("checkbrackets", sName);
	end
	return getError("check", sName, sName);
end

local function getConditionError(tCondition)
	local tChecks = EffectSyntaxManager.getChecks(tCondition);
	for _,tCheck in ipairs(tChecks) do
		local sError = EffectSyntaxManager.getCheckError(tCheck.sText);
		if sError then
			return sError;
		end
	end
	return (#tChecks == 0) and getError("nocheck") or nil;
end

function readPart(s)
	local sText = StringManager.trim(s or "");
	local tPart = { sText = sText };
	if _tInstructions[sText:upper()] then
		tPart.sText, tPart.bInstruction = sText:upper(), true;
		return tPart;
	end
	local sKeyword, sBody = sText:match("^(%a+)%s*:%s*(.*)$");
	if sKeyword == "AFTER" then
		tPart.sText = sKeyword .. ": " .. sBody:lower();
		tPart.bUnresolved = select(2, maskValues(sBody));
		return tPart;
	elseif sKeyword and _tConditionalTags[sKeyword:upper()] then
		tPart.sText = sKeyword:upper() .. ": " .. capitalizeJoins(sBody);
		return tPart;
	end
	tPart.sError = readTag(tPart, sText);
	return tPart;
end

--
-- Adding what was read to CoreRPG's part data
--

local function getFilterList(tGroups)
	local tList = {};
	for _,tGroup in ipairs(tGroups or {}) do
		for _,tFilter in ipairs(tGroup) do
			table.insert(tList, (tFilter.bNot and "!" or "") .. tFilter.sText);
		end
	end
	return tList;
end

local function checkAmount(tPart, tCompData)
	if not tPart.sTag or (tCompData.sSet and tPart.bUnresolved) then
		return nil;
	elseif tCompData.sSet then
		local sTiming = tCompData.sSet:match("%s([oO][nN]%s+%a+)$");
		if sTiming and _tTimings[sTiming:match("%a+$"):lower()] then
			return getError("text", sTiming);
		end
		local sKey, sExtra = EffectAmountManager.getSetValueError(tCompData.sSet);
		return sKey and getError(sKey, sExtra or tPart.sTag);
	elseif (tCompData.sExtra or "") ~= "" then
		return getError("text", tCompData.sExtra);
	elseif tCompData.dice2 then
		return getError("amount", tPart.sTag);
	elseif (#tCompData.dice > 0) and not EffectManagerGURPS4e.getTagRules(tPart.sTag).bDice then
		return getError("dice", tPart.sTag);
	elseif #tCompData.remainder == 0 then
		return nil;
	end
	if (#tCompData.dice == 0) and (tCompData.mod == 0) then
		return getError("amount", tPart.sTag);
	end
	return getError("text", tCompData.remainder[1]);
end

local function getFactorError(tCompData)
	local sFactorOp = (EffectManagerGURPS4e.getTagRules(tCompData.type) or {}).sFactorOp;
	if not sFactorOp or tCompData.bUnresolved then
		return nil;
	end
	local nFactor = tCompData.nMult or tCompData.mod;
	if tCompData.nMult and (sFactorOp == "/") then
		nFactor = 1 / nFactor;
	end
	return (nFactor <= 1) and getError("factor", tCompData.type) or nil;
end

local function getAfterError(tCompData)
	if tCompData.bUnresolved then
		return nil;
	end
	local bTime = (#tCompData.dice == 0) and not tCompData.dice2 and (tCompData.mod >= 0) and (tCompData.mod % 1 == 0);
	if bTime and ((tCompData.sRemainder == "") or _tAfterWords[StringManager.parseWords(tCompData.sRemainder)[1]]) then
		return nil;
	end
	return getError("after");
end

-- A part with one of these mistakes keeps its tag, so the Effect Builder can still take it apart
local function getRuleError(tCompData)
	if tCompData.tCondition then
		return getConditionError(tCompData.tCondition);
	elseif _tConditionalTags[tCompData.type] then
		return getConditionError(tCompData);
	elseif tCompData.type == "AFTER" then
		return getAfterError(tCompData);
	end
	return getFactorError(tCompData);
end

function completePart(tPart, tCompData, fnParse)
	tPart.sError = tPart.sError or checkAmount(tPart, tCompData);
	if tPart.sError then
		local tMistake = fnParse("");
		tMistake.original = tCompData.original;
		tMistake.bKeepText = true;
		tMistake.sError = tPart.sError;
		return tMistake;
	end

	for _,sField in ipairs({ "tGroups", "sAmount", "sWhat", "sAttribute", "sTiming", "tPools", "tHits", "bUnresolved" }) do
		tCompData[sField] = tPart[sField];
	end
	if tPart.sTag then
		tCompData.remainder = getFilterList(tPart.tGroups);
	else
		tCompData.bKeepText = true;
	end
	if tPart.sCondition then
		tCompData.tCondition = fnParse(tPart.sCondition);
	end
	tCompData.sError = getRuleError(tCompData);
	return tCompData;
end

-- IF and AFTER still act on the parts after them, so their mistakes do not say that they do nothing
function getMistake(tCompData)
	if not tCompData.sError or _tConditionalTags[tCompData.type] or (tCompData.type == "AFTER") then
		return tCompData.sError;
	end
	return string.format(Interface.getString("effect_message_mistake"), tCompData.original, tCompData.sError);
end

--
-- Working out bracketed values
--

local function normalizePartValues(sPart)
	if not EffectSyntaxManager.readPart(sPart).bUnresolved then
		return sPart;
	end
	return (normalizeValues(sPart):gsub("^(%s*)(@?%a+)", function(sSpace, sTag)
		return sSpace .. sTag:upper();
	end));
end

function normalizeEffectValues(sEffect)
	return ((sEffect or ""):gsub("[^;]+", normalizePartValues));
end
