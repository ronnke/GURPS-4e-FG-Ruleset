--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

PART_MODIFIER = "modifier";
PART_CONDITIONAL = "conditional";
PART_NAME = "name";
PART_FLAG = "flag";
PART_TEXT = "text";

AMOUNT_ADD = "add";
AMOUNT_MULTIPLY = "multiply";
AMOUNT_DIVIDE = "divide";
AMOUNT_SET = "set";
AMOUNT_DISABLED = "disabled";

SELF_ANY = "";
SELF_ONLY = "self";
SELF_NEVER = "!self";

KEYWORD_IF = "IF";
KEYWORD_IFT = "IFT";
KEYWORD_ELSEIF = "ELSEIF";
KEYWORD_ELSEIFT = "ELSEIFT";
KEYWORD_ELSE = "ELSE";

JOIN_AND = "AND";
JOIN_OR = "OR";

FLAG_SKIPTURN = "SKIPTURN";
FLAG_RECOVER_WILL = "RECOVER: Will";

local CHECK_CONDITION = "CONDITION";
local CHECK_HP = "HP";
local CHECK_STATUS = "STATUS";

--
-- Catalog
--

local CATEGORY_OTHER = "other";
local _tTagCategories = {
	{ sKey = "check", tTags = { "CHECK" } },
	{ sKey = "attribute", tTags = { "ST", "DX", "IQ", "HT", "WILL", "PER" } },
	{ sKey = "ability", tTags = { "SKILL", "SPELL", "POWER", "OTHER" } },
	{ sKey = "attack", tTags = { "ATK", "@ATK" } },
	{ sKey = "defense", tTags = { "DEF", "@DEF" } },
	{ sKey = "damage", tTags = { "DMG", "@DMG" } },
	{ sKey = "injury", tTags = { "INJ", "@INJ" } },
	{ sKey = "protection", tTags = { "DR", "VULN", "DMGRED", "IMMUNE" } },
	{ sKey = "action", tTags = { "COST", "GAIN", "TAKEDMG" } },
	{ sKey = "react", tTags = { "REACT" } },
	{ sKey = "init", tTags = { "INIT" } },
	{ sKey = "move", tTags = { "MOVE" } },
};
local _tUnsignedTags = { ["DR"] = true, ["VULN"] = true, ["DMGRED"] = true, ["COST"] = true, ["GAIN"] = true, ["TAKEDMG"] = true };
local _tNoUseTags = { ["MOVE"] = true, ["DR"] = true, ["VULN"] = true, ["DMGRED"] = true, ["IMMUNE"] = true, ["@DMG"] = true, ["INJ"] = true, ["@INJ"] = true };
local _tFlags = { FLAG_SKIPTURN, FLAG_RECOVER_WILL };
local _tChecks = { CHECK_CONDITION, "CUSTOM", CHECK_STATUS, CHECK_HP, "FACTION", "NAME", "RANGE" };
local _tDescriptorChecks = { [CHECK_CONDITION] = true, [CHECK_STATUS] = true };

local function joinLists(...)
	local tResult, tSeen = {}, {};
	for _,tList in ipairs({ ... }) do
		for _,s in ipairs(tList) do
			if not tSeen[s] then
				tSeen[s] = true;
				table.insert(tResult, s);
			end
		end
	end
	return tResult;
end

local function getStringKey(sTag)
	return sTag:lower():gsub("@", "vs_");
end

local function getTagNoun(sTag)
	local sNoun = Interface.getString("effect_builder_tag_" .. getStringKey(sTag));
	return ((sNoun or "") ~= "") and sNoun or sTag;
end

function getTagChoiceLabel(sTag)
	local sChoice = Interface.getString("effect_builder_choice_" .. getStringKey(sTag));
	if (sChoice or "") == "" then
		return sTag;
	end
	return string.format("%s (%s)", sChoice, sTag);
end

function getTagChoiceTooltip(sTag)
	return Interface.getString("effect_builder_tooltip_choice_" .. getStringKey(sTag));
end

function getTagCategories()
	local tCategories, tListed = {}, {};
	for _,tCategory in ipairs(_tTagCategories) do
		local tTags = {};
		for _,sTag in ipairs(tCategory.tTags) do
			if EffectManagerGURPS4e.getTagRules(sTag) then
				tListed[sTag] = true;
				table.insert(tTags, sTag);
			end
		end
		if #tTags > 0 then
			table.insert(tCategories, { sKey = tCategory.sKey, tTags = tTags });
		end
	end
	local tOther = {};
	for _,sTag in ipairs(EffectManagerGURPS4e.getTags()) do
		if not tListed[sTag] then
			table.insert(tOther, sTag);
		end
	end
	if #tOther > 0 then
		table.insert(tCategories, { sKey = CATEGORY_OTHER, tTags = tOther });
	end
	for _,tCategory in ipairs(tCategories) do
		tCategory.sLabel = Interface.getString("effect_builder_category_" .. tCategory.sKey);
		tCategory.sTooltip = Interface.getString("effect_builder_tooltip_category_" .. tCategory.sKey);
	end
	return tCategories;
end

function getTagCategory(sTag)
	for _,tCategory in ipairs(EffectBuilderManager.getTagCategories()) do
		if StringManager.contains(tCategory.tTags, sTag) then
			return tCategory;
		end
	end
	return nil;
end

function getAmountKinds(sTag)
	local tRules = EffectManagerGURPS4e.getTagRules(sTag) or {};
	local tKinds = {};
	if tRules.bAdd then
		table.insert(tKinds, AMOUNT_ADD);
	end
	if tRules.bMultiply and (tRules.sFactorOp ~= "/") then
		table.insert(tKinds, AMOUNT_MULTIPLY);
	end
	if tRules.bMultiply and (tRules.sFactorOp ~= "x") then
		table.insert(tKinds, AMOUNT_DIVIDE);
	end
	if tRules.bSet then
		table.insert(tKinds, AMOUNT_SET);
	end
	if tRules.bDisable then
		table.insert(tKinds, AMOUNT_DISABLED);
	end
	return tKinds;
end

function hasAmountValue(sAmount)
	return (sAmount ~= AMOUNT_DISABLED);
end

function hasRounding(sTag, sAmount)
	local tRules = EffectManagerGURPS4e.getTagRules(sTag) or {};
	return (tRules.bMultiply == true) and EffectBuilderManager.hasAmountValue(sAmount);
end

function getRoundingChoices(sTag)
	local sDefault = EffectManagerGURPS4e.getDefaultRounding(sTag);
	local tChoices = {};
	for _,sRound in ipairs({ "down", "up", "nearest" }) do
		local bDefault = (sRound == sDefault);
		table.insert(tChoices, bDefault and 1 or (#tChoices + 1), {
			sValue = bDefault and "" or sRound,
			sText = Interface.getString("effect_builder_round_" .. sRound),
			sTooltip = Interface.getString("effect_builder_tooltip_round_" .. sRound),
		});
	end
	return tChoices;
end

function hasOtherParticipant(sTag)
	return EffectSyntaxManager.hasOtherCombatant(sTag);
end

function hasFilters(sTag, sTiming)
	return not EffectSyntaxManager.isActionTag(sTag) or (sTiming == EffectSyntaxManager.TIMING_USE);
end

function getTimings()
	return { EffectSyntaxManager.TIMING_ADD, EffectSyntaxManager.TIMING_USE, EffectSyntaxManager.TIMING_TURN, EffectSyntaxManager.TIMING_EXPIRE };
end

function getWhatSuggestions(sTag, nodeBearer)
	if sTag == EffectManagerGURPS4e.TAG_TAKE_DAMAGE then
		return DataCommon.aDamageTypeData;
	end
	local tPools = { "hp", "fp", "cp" };
	for _,nodeResource in ipairs(nodeBearer and DB.getChildList(nodeBearer, "traits.resourcelist") or {}) do
		local sName = StringManager.trim(DB.getValue(nodeResource, "name", ""));
		if sName ~= "" then
			table.insert(tPools, EffectSyntaxManager.quoteName(sName));
		end
	end
	return tPools;
end

function addWhat(sTag, sWhat, sNew)
	if StringManager.trim(sWhat or "") == "" then
		return sNew;
	end
	return string.format((sTag == EffectManagerGURPS4e.TAG_TAKE_DAMAGE) and "%s %s" or "%s then %s", StringManager.trim(sWhat), sNew);
end

function getFlags()
	return _tFlags;
end

local _tFlagKeys = { [FLAG_SKIPTURN] = "skipturn", [FLAG_RECOVER_WILL] = "recover" };

function getFlagLabel(sFlag)
	local sKey = _tFlagKeys[sFlag];
	return sKey and Interface.getString("effect_builder_desc_flag_" .. sKey) or (sFlag or "");
end

function getFlagTooltip(sFlag)
	local sKey = _tFlagKeys[sFlag];
	return sKey and Interface.getString("effect_builder_tooltip_flag_" .. sKey) or "";
end

function getConditionalChecks()
	local tChecks = {};
	for _,sCheck in ipairs(_tChecks) do
		if EffectQueryManager.hasConditionalCheck(sCheck) then
			table.insert(tChecks, sCheck);
		end
	end
	return tChecks;
end

function getCheckLabel(sCheck)
	local sLabel = Interface.getString("effect_builder_check_" .. sCheck:lower());
	if (sLabel or "") == "" then
		return sCheck;
	end
	return sLabel;
end

function getCheckTooltip(sCheck)
	return Interface.getString("effect_builder_tooltip_check_" .. sCheck:lower());
end

local function getDescriptorName(sCheck, s)
	if sCheck == CHECK_CONDITION then
		return EffectManagerGURPS4e.getConditionName(s);
	elseif sCheck == CHECK_STATUS then
		return StringManager.capitalize(s);
	end
	return s;
end

local function isCheckableName(sCheck, sName)
	local tPreset = (sCheck == CHECK_CONDITION) and (DataCommon.conditionpresets or {})[sName];
	return not (tPreset and tPreset.sEffectName);
end

function getCheckSuggestions(sCheck)
	local tWords = {};
	for _,s in ipairs(EffectQueryManager.getConditionalCheckDescriptors(sCheck) or {}) do
		local sWord = getDescriptorName(sCheck, s);
		if isCheckableName(sCheck, sWord) and not StringManager.contains(tWords, sWord) then
			table.insert(tWords, sWord);
		end
	end
	table.sort(tWords);
	return tWords;
end

--
-- Suggestions from the bearer
--

local _tBearerAbilityLists = {
	["SKILL"] = { "abilities.skilllist", "abilities.abilitieslist" },
	["SPELL"] = { "abilities.spelllist", "abilities.abilitieslist" },
	["POWER"] = { "abilities.powerlist", "abilities.abilitieslist" },
	["OTHER"] = { "abilities.otherlist", "abilities.abilitieslist" },
	["DEF"] = { "abilities.skilllist", "abilities.abilitieslist" },
	["CHECK"] = { "abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist", "abilities.abilitieslist" },
};
local _tBearerWeaponTags = { ["ATK"] = true, ["DEF"] = true, ["DMG"] = true };
local _tWeaponLists = {
	{ sWeapons = "combat.meleecombatlist", sModes = "meleemodelist" },
	{ sWeapons = "combat.rangedcombatlist", sModes = "rangedmodelist" },
};

function isApplied(nodeEffect)
	return StringManager.startsWith(DB.getPath(nodeEffect), CombatManager.CT_MAIN_PATH .. ".");
end

function getBearerNode(nodeEffect)
	local nodeEffects = nodeEffect and DB.getParent(nodeEffect);
	if not nodeEffects or (DB.getName(nodeEffects) ~= "effects") then
		return nil;
	end
	local nodeCT = DB.getParent(nodeEffects);
	if not nodeCT or (DB.getPath(DB.getParent(nodeCT)) ~= CombatManager.CT_LIST) then
		return nil;
	end
	return ActorManager.getCreatureNode(ActorManager.resolveActor(nodeCT));
end

local function addNameFilter(tNames, node)
	local sName = StringManager.trim(DB.getValue(node, "name", ""));
	if sName == "" then
		return;
	end
	table.insert(tNames, EffectSyntaxManager.quoteName(sName));
end

local function addChildNames(tNames, node, sList)
	for _,nodeChild in ipairs(DB.getChildList(node, sList)) do
		addNameFilter(tNames, nodeChild);
	end
end

local function getBearerWords(sTag, nodeBearer)
	local tNames = {};
	if not nodeBearer then
		return tNames;
	end
	for _,sList in ipairs(_tBearerAbilityLists[sTag] or {}) do
		addChildNames(tNames, nodeBearer, sList);
	end
	if _tBearerWeaponTags[sTag] then
		for _,tLists in ipairs(_tWeaponLists) do
			for _,nodeWeapon in ipairs(DB.getChildList(nodeBearer, tLists.sWeapons)) do
				addNameFilter(tNames, nodeWeapon);
				addChildNames(tNames, nodeWeapon, tLists.sModes);
			end
		end
	end
	table.sort(tNames);
	return tNames;
end

function getSuggestions(sTag, nodeBearer)
	return joinLists(EffectSyntaxManager.getKeywords(sTag), getBearerWords(sTag, nodeBearer));
end

--
-- Parsing
--

local function startsWithName(s, tNames)
	for _,sName in ipairs(tNames) do
		if (s:sub(1, #sName) == sName) and not s:sub(#sName + 1, #sName + 1):match("[%w_]") then
			return true;
		end
	end
	return false;
end

local function trimFilterWords(sName, tFilterWords)
	local sShorter, sLast = sName:match("^(.*%S)%s+(%S+)$");
	while sLast and StringManager.contains(tFilterWords, sLast) and not StringManager.contains(EffectSyntaxManager.RESIST_WORDS, sLast) do
		sName = sShorter;
		sShorter, sLast = sName:match("^(.*%S)%s+(%S+)$");
	end
	return sName;
end

local function getFormulaNames(sSet, sTag)
	local tScoreNames = EffectManagerGURPS4e.getScoreNames();
	local tFilterWords = joinLists(EffectSyntaxManager.getKeywords(sTag), { SELF_ONLY });
	local sLower = sSet:lower();
	local tAbilityNames = {};
	for sQuoted in sLower:gmatch('"([^"]+)"') do
		table.insert(tAbilityNames, StringManager.trim(sQuoted));
	end
	for sSpecialized in sLower:gmatch("%a[%w%s'!]*%b()") do
		table.insert(tAbilityNames, sSpecialized);
	end
	for sWords,nNext in sLower:gmatch("(%a[%w%s'!]*)()") do
		local sName = StringManager.trim((sWords:gsub("%s+!.*$", "")));
		if not startsWithName(sName, tScoreNames) then
			local sBeforeFactor = sName:match("^(.-)%s+x%s*%d");
			if sBeforeFactor then
				sName = sBeforeFactor;
			elseif not sLower:match("^[%+%-%*/]%s*[%w%(\"]", nNext) then
				sName = trimFilterWords(sName, tFilterWords);
			end
			table.insert(tAbilityNames, sName);
		end
	end
	return joinLists(tScoreNames, tAbilityNames);
end

local function splitSetExpression(sSet, sTag)
	local tValues = {};
	local tNames = getFormulaNames(sSet, sTag);
	for _,sName in ipairs(tNames) do
		tValues[sName] = 1;
	end
	table.sort(tNames, function(a, b) return #a > #b; end);

	local nValue, sRest = EffectManagerGURPS4e.evalSetValue(sSet, tValues, tNames);
	if not nValue then
		return sSet, {};
	end
	return StringManager.trim(sSet:sub(1, #sSet - #sRest)), EffectManagerGURPS4e.splitFilters(sRest);
end

local function toFilterText(sTag, sWord)
	sWord = StringManager.trim(sWord:match("^%((.*)%)$") or sWord);
	if EffectSyntaxManager.isKeyword(sTag, sWord:lower()) or EffectSyntaxManager.isKnownWord(sWord:lower()) then
		return sWord;
	end
	return EffectSyntaxManager.quoteName(sWord);
end

local function hasAnyWord(tTexts, tWords)
	for _,s in ipairs(tTexts) do
		if StringManager.contains(tWords, s:lower()) then
			return true;
		end
	end
	return false;
end

local function excludeAttacksByAttribute(tPart)
	if hasAnyWord(tPart.tExcept, EffectSyntaxManager.ATTRIBUTE_WORDS) then
		tPart.bUnclear = true;
	elseif hasAnyWord(tPart.tOnly, EffectSyntaxManager.ATTRIBUTE_WORDS) and not hasAnyWord(joinLists(tPart.tOnly, tPart.tExcept), { "attack" }) then
		table.insert(tPart.tExcept, "attack");
		for _,s in ipairs(tPart.tOnly) do
			tPart.bUnclear = tPart.bUnclear or (s:sub(1, 1) == '"') or hasAnyWord({ s }, EffectSyntaxManager.ATTACK_WORDS);
		end
	end
end

local function setFilters(tPart, tFilters)
	tPart.tOnly, tPart.tExcept, tPart.tAlso, tPart.sSelf = {}, {}, {}, SELF_ANY;
	local bAfterName = false;
	for _,sFilter in ipairs(tFilters) do
		local sWord = StringManager.trim(sFilter);
		local sLower = sWord:lower();
		local sExcept = sWord:match("^!%s*(.+)$");
		local sText = toFilterText(tPart.sTag, sExcept or sWord);
		local bName = (sText:sub(1, 1) == '"');
		if (sLower == SELF_ONLY) or (sLower == SELF_NEVER) then
			tPart.sSelf, bName = sLower, false;
		elseif sExcept then
			table.insert(tPart.tExcept, sText);
		elseif sWord ~= "" then
			tPart.bUnclear = tPart.bUnclear or (bName and bAfterName);
			table.insert(tPart.tOnly, sText);
		end
		bAfterName = bName;
	end
	if tPart.sTag == EffectManagerGURPS4e.TAG_CHECK then
		excludeAttacksByAttribute(tPart);
	end
end

local function getGroupTexts(tGroup)
	local tTexts, sSelf = {}, nil;
	for _,tFilter in ipairs(tGroup) do
		local sText = tFilter.bName and EffectSyntaxManager.quoteName(tFilter.sText) or tFilter.sText;
		if not tFilter.bName and (tFilter.sWord == SELF_ONLY) then
			sSelf = tFilter.bNot and SELF_NEVER or SELF_ONLY;
		else
			table.insert(tTexts, { sText = sText, bNot = tFilter.bNot });
		end
	end
	return tTexts, sSelf;
end

local function setGroups(tPart, tGroups)
	setFilters(tPart, {});
	local tRows = {};
	for _,tGroup in ipairs(tGroups) do
		local tTexts, sSelf = getGroupTexts(tGroup);
		if sSelf and ((tPart.sSelf ~= SELF_ANY) or ((sSelf == SELF_ONLY) and (#tTexts > 0))) then
			return false;
		end
		tPart.sSelf = sSelf or tPart.sSelf;
		if #tTexts > 0 then
			table.insert(tRows, tTexts);
		end
	end
	for _,tText in ipairs(tRows[1] or {}) do
		table.insert(tText.bNot and tPart.tExcept or tPart.tOnly, tText.sText);
	end
	for _,tText in ipairs(tRows[2] or {}) do
		table.insert(tPart.tAlso, (tText.bNot and "!" or "") .. tText.sText);
	end
	return (#tRows <= 2);
end

local function formatDice(tDice, nMod, bSigned)
	local sDice = StringManager.convertDiceToString(tDice, nMod, bSigned);
	return (sDice:gsub("d6$", "d"):gsub("d6([^%d])", "d%1"));
end

local function formatNumber(n)
	if n == math.floor(n) then
		return tostring(math.floor(n));
	end
	return tostring(n);
end

local function parseAmount(tComp)
	local tPart = { sKind = PART_MODIFIER, sTag = tComp.type:upper(), sAmount = AMOUNT_ADD, sValue = "", sRound = tComp.sRound or "" };
	local tFilters = tComp.remainder or {};
	if tComp.bDisabled then
		tPart.sAmount = AMOUNT_DISABLED;
	elseif tComp.sSet then
		tPart.sAmount = AMOUNT_SET;
		tPart.sValue, tFilters = splitSetExpression(tComp.sSet, tPart.sTag);
	elseif tComp.sMultOp then
		local sOp, nValue = tComp.sMultOp, tComp.nMultValue;
		local sFactorOp = (EffectManagerGURPS4e.getTagRules(tPart.sTag) or {}).sFactorOp;
		if sFactorOp and (sOp ~= sFactorOp) then
			sOp, nValue = sFactorOp, 1 / nValue;
		end
		tPart.sAmount = (sOp == "/") and AMOUNT_DIVIDE or AMOUNT_MULTIPLY;
		tPart.sValue = formatNumber(nValue);
	elseif (#(tComp.dice or {}) > 0) or ((tComp.mod or 0) ~= 0) then
		tPart.sValue = formatDice(tComp.dice, tComp.mod, not _tUnsignedTags[tPart.sTag]);
	end
	setFilters(tPart, tFilters);
	return tPart;
end

local function isScoreAmount(s)
	if s:find("{_", 1, true) then
		return s:match("{_[^_]+_}") ~= nil;
	end
	return EffectManagerGURPS4e.hasBracketScore(s) or EffectAmountManager.isMarginTag(s:match("%[.*"));
end

local function parseScoreModifier(sPhrase)
	local sTag, sAmount, sFilters = sPhrase:match("^(@?%w+:)%s*([^%s,=][^%s,]*)(.*)$");
	if not sAmount or not isScoreAmount(sAmount) then
		return nil;
	end
	local tPart = parseAmount(EffectManagerGURPS4e.parseEffectCompSimple(sTag .. sFilters));
	local sOp, sValue = sAmount:match("^([xX%*/])(.+)$");
	if sOp then
		tPart.sAmount = (sOp == "/") and AMOUNT_DIVIDE or AMOUNT_MULTIPLY;
	end
	tPart.sValue = sValue or sAmount;
	return tPart;
end

local function parseCheck(sText, sJoin)
	local sCheck, sValue, bNot = EffectQueryManager.checkConditionParse(sText);
	if not EffectQueryManager.hasConditionalCheck(sCheck) or ((sValue or "") == "") then
		return { sJoin = sJoin, bNot = false, sCheck = "", sValue = StringManager.trim(sText) };
	end
	return { sJoin = sJoin, bNot = bNot, sCheck = sCheck:upper(), sValue = sValue };
end

local function parseConditional(tComp)
	local tPart = { sKind = PART_CONDITIONAL, sKeyword = tComp.type, tChecks = {} };
	local sChecks = table.concat(tComp.remainder or {}, " OR ");
	for nOr,sOr in ipairs(StringManager.splitByPattern(sChecks, "%s+OR%s+", true)) do
		for nAnd,sAnd in ipairs(StringManager.splitByPattern(sOr, "%s+AND%s+", true)) do
			local sJoin = (nAnd > 1) and JOIN_AND or ((nOr > 1) and JOIN_OR or nil);
			table.insert(tPart.tChecks, parseCheck(sAnd, sJoin));
		end
	end
	return tPart;
end

local function parseAction(tComp)
	local tPart = { sKind = PART_MODIFIER, sTag = tComp.type, sAmount = AMOUNT_ADD, sValue = tComp.sAmount, sRound = "", sWhat = tComp.sWhat, sTiming = tComp.sTiming };
	setFilters(tPart, {});
	return tPart;
end

local function parseModifier(tComp)
	local tPart;
	if tComp.sTiming then
		tPart = parseAction(tComp);
	else
		local sPlain = string.format("%s: %s", tComp.type, tComp.sAmount);
		tPart = parseScoreModifier(sPlain) or parseAmount(EffectManagerGURPS4e.parseEffectCompSimple(sPlain));
	end
	if tComp.tGroups and not setGroups(tPart, tComp.tGroups) then
		return nil;
	end
	if tComp.tCondition then
		tPart.sIf = tComp.tCondition.type;
		tPart.sIfText = tComp.tCondition.original:match("^%a+:%s*(.*)$");
	end
	return tPart;
end

local _tConditionalKeywords = {
	[KEYWORD_IF] = true, [KEYWORD_IFT] = true, [KEYWORD_ELSEIF] = true, [KEYWORD_ELSEIFT] = true,
};

function parsePart(sPhrase)
	if sPhrase:upper() == KEYWORD_ELSE then
		return { sKind = PART_CONDITIONAL, sKeyword = KEYWORD_ELSE, tChecks = {}, sOriginal = sPhrase };
	end
	if sPhrase:upper() == FLAG_SKIPTURN then
		return { sKind = PART_FLAG, sText = FLAG_SKIPTURN, sOriginal = sPhrase };
	end

	local tComp = EffectManagerGURPS4e.parseEffectCompSimple(sPhrase);
	local sType = tComp.type or "";
	local tPart;
	if tComp.sError then
		tPart = { sKind = PART_TEXT, sText = sPhrase };
	elseif sType == "" then
		tPart = { sKind = PART_NAME, sText = sPhrase };
	elseif _tConditionalKeywords[sType] then
		tPart = parseConditional(tComp);
	elseif sType:upper() == ActionInjury.TAG_RECOVER then
		tPart = { sKind = PART_FLAG, sText = sPhrase };
	elseif tComp.sAmount then
		tPart = parseModifier(tComp);
	end
	tPart = tPart or { sKind = PART_TEXT, sText = sPhrase };
	tPart.sOriginal = sPhrase;
	return tPart;
end

function parseLabel(sLabel)
	local tModel = { sName = "", tParts = {} };
	for nIndex,sPhrase in ipairs(EffectManager.parseEffect(sLabel)) do
		local tPart = EffectBuilderManager.parsePart(sPhrase);
		if (nIndex == 1) and (tPart.sKind == PART_NAME) then
			tModel.sName = tPart.sText;
		else
			table.insert(tModel.tParts, tPart);
		end
	end
	return tModel;
end

--
-- Building
--

local function buildGroup(tFilters)
	return (#tFilters > 0) and string.format("(%s)", table.concat(tFilters, ",")) or "";
end

local function buildFilters(tPart)
	if not EffectBuilderManager.hasFilters(tPart.sTag, tPart.sTiming) then
		return "";
	end
	local tFilters = {};
	for _,s in ipairs(tPart.tOnly or {}) do
		table.insert(tFilters, s);
	end
	for _,s in ipairs(tPart.tExcept or {}) do
		table.insert(tFilters, "!" .. s);
	end
	if tPart.sSelf == SELF_NEVER then
		table.insert(tFilters, SELF_NEVER);
	end
	return buildGroup(tFilters) .. buildGroup(tPart.tAlso or {}) .. buildGroup({ (tPart.sSelf == SELF_ONLY) and SELF_ONLY or nil });
end

local function buildAddValue(tPart)
	local sValue = StringManager.trim(tPart.sValue or "");
	if sValue:match("^%d") and not _tUnsignedTags[tPart.sTag] then
		return "+" .. sValue;
	end
	return sValue;
end

local function buildAmount(tPart)
	local sValue = StringManager.trim(tPart.sValue or "");
	local sAmount;
	if tPart.sAmount == AMOUNT_DISABLED then
		sAmount = AMOUNT_DISABLED;
	elseif tPart.sAmount == AMOUNT_SET then
		sAmount = "=" .. sValue;
	elseif tPart.sAmount == AMOUNT_MULTIPLY then
		sAmount = "x" .. sValue;
	elseif tPart.sAmount == AMOUNT_DIVIDE then
		sAmount = "/" .. sValue;
	else
		sAmount = buildAddValue(tPart);
	end
	if EffectBuilderManager.hasRounding(tPart.sTag, tPart.sAmount) and ((tPart.sRound or "") ~= "") then
		sAmount = string.format("%s [%s]", sAmount, tPart.sRound);
	end
	return sAmount;
end

local function buildModifier(tPart)
	local tWords = { buildAmount(tPart) };
	if EffectSyntaxManager.isActionTag(tPart.sTag) then
		table.insert(tWords, StringManager.trim(tPart.sWhat or ""));
		if (tPart.sTiming or "") ~= EffectSyntaxManager.TIMING_ADD then
			table.insert(tWords, "on " .. (tPart.sTiming or ""));
		end
	end
	if ((tPart.sIf or "") ~= "") and (StringManager.trim(tPart.sIfText or "") ~= "") then
		table.insert(tWords, tPart.sIf);
		table.insert(tWords, StringManager.trim(tPart.sIfText));
	end

	local sOutput = tPart.sTag .. buildFilters(tPart);
	if (tPart.sTag ~= EffectManagerGURPS4e.TAG_IMMUNE) or (sOutput == tPart.sTag) then
		sOutput = sOutput .. ":";
	end
	for _,s in ipairs(tWords) do
		if s ~= "" then
			sOutput = sOutput .. " " .. s;
		end
	end
	return sOutput;
end

local function isDescriptorCheck(sCheck, sValue)
	if (sCheck == "") or (sCheck == CHECK_HP) then
		return true;
	end
	if not _tDescriptorChecks[sCheck] then
		return false;
	end
	return StringManager.contains(EffectQueryManager.getConditionalCheckDescriptors(sCheck) or {}, sValue:lower());
end

local function buildCheck(tCheck)
	local sValue = StringManager.trim(tCheck.sValue or "");
	local sCheck = tCheck.sCheck or "";
	local sText;
	if isDescriptorCheck(sCheck, sValue) then
		sText = sValue;
	else
		sText = string.format("%s(%s)", sCheck, sValue);
	end
	if tCheck.bNot then
		sText = "!" .. sText;
	end
	return sText;
end

local function buildConditional(tPart)
	if tPart.sKeyword == KEYWORD_ELSE then
		return KEYWORD_ELSE;
	end
	local tOutput = {};
	for nIndex,tCheck in ipairs(tPart.tChecks) do
		if nIndex > 1 then
			table.insert(tOutput, tCheck.sJoin or JOIN_AND);
		end
		table.insert(tOutput, buildCheck(tCheck));
	end
	return tPart.sKeyword .. ": " .. table.concat(tOutput, " ");
end

function buildPart(tPart)
	if not tPart.bEdited and tPart.sOriginal then
		return tPart.sOriginal;
	end
	if tPart.sKind == PART_MODIFIER then
		return buildModifier(tPart);
	elseif tPart.sKind == PART_CONDITIONAL then
		return buildConditional(tPart);
	end
	return StringManager.trim(tPart.sText or "");
end

function buildLabel(tModel)
	local tPhrases = {};
	if StringManager.trim(tModel.sName or "") ~= "" then
		table.insert(tPhrases, StringManager.trim(tModel.sName));
	end
	for _,tPart in ipairs(tModel.tParts) do
		local sPhrase = EffectBuilderManager.buildPart(tPart);
		if sPhrase ~= "" then
			table.insert(tPhrases, sPhrase);
		end
	end
	return EffectManager.rebuildParsedEffect(tPhrases);
end

--
-- Descriptions
--

local function describeFilters(tPart)
	local tClauses = {};
	if not EffectBuilderManager.hasFilters(tPart.sTag, tPart.sTiming) then
		return tClauses;
	end
	for _,tWords in ipairs({ tPart.tOnly or {}, tPart.tAlso or {} }) do
		if #tWords > 0 then
			table.insert(tClauses, string.format(Interface.getString("effect_builder_desc_only"), table.concat(tWords, ", ")));
		end
	end
	if #(tPart.tExcept or {}) > 0 then
		table.insert(tClauses, string.format(Interface.getString("effect_builder_desc_except"), table.concat(tPart.tExcept, ", ")));
	end
	if tPart.sSelf == SELF_ONLY then
		table.insert(tClauses, Interface.getString("effect_builder_desc_selfonly"));
	elseif tPart.sSelf == SELF_NEVER then
		table.insert(tClauses, Interface.getString("effect_builder_desc_selfnever"));
	end
	return tClauses;
end

local function describeAction(tPart)
	local sAmount = StringManager.trim(string.format("%s %s", tPart.sValue or "", tPart.sWhat or ""));
	return string.format("%s %s", string.format(Interface.getString("effect_builder_desc_add_" .. getStringKey(tPart.sTag)), sAmount),
		Interface.getString("effect_builder_desc_timing_" .. (tPart.sTiming or EffectSyntaxManager.TIMING_ADD)));
end

local function describeAmountValue(tPart)
	local sNoun = getTagNoun(tPart.sTag);
	local sValue = StringManager.trim(tPart.sValue or "");
	if tPart.sAmount == AMOUNT_DISABLED then
		return string.format(Interface.getString("effect_builder_desc_disabled"), sNoun);
	end

	local sAmount = ((tPart.sAmount or "") ~= "") and tPart.sAmount or AMOUNT_ADD;
	if (sAmount == AMOUNT_ADD) and (sValue == "") then
		return sNoun;
	end
	local sShown = (sAmount == AMOUNT_ADD) and buildAddValue(tPart) or sValue;
	local sTagFormat = Interface.getString(string.format("effect_builder_desc_%s_%s", sAmount, getStringKey(tPart.sTag)));
	if (sTagFormat or "") ~= "" then
		return string.format(sTagFormat, sShown);
	elseif sAmount == AMOUNT_ADD then
		return string.format(Interface.getString("effect_builder_desc_add"), sShown, sNoun);
	end
	return string.format(Interface.getString("effect_builder_desc_" .. sAmount), sNoun, sShown);
end

local function describeAmount(tPart)
	local sText = describeAmountValue(tPart);
	if EffectBuilderManager.hasRounding(tPart.sTag, tPart.sAmount) and ((tPart.sRound or "") ~= "") then
		sText = string.format(Interface.getString("effect_builder_desc_round"), sText, Interface.getString("effect_builder_round_" .. tPart.sRound):lower());
	end
	return sText;
end

local function describeCheck(tCheck, sSubject)
	local sCheck = ((tCheck.sCheck or "") ~= "") and tCheck.sCheck:lower() or "raw";
	local sFormat = Interface.getString(string.format("effect_builder_desc_check_%s%s", sCheck, tCheck.bNot and "_not" or ""));
	if (sFormat or "") == "" then
		return buildCheck(tCheck);
	end
	return string.format(sFormat, sSubject, StringManager.trim(tCheck.sValue or ""));
end

local function describeChecks(tPart)
	local bTarget = (tPart.sKeyword == KEYWORD_IFT) or (tPart.sKeyword == KEYWORD_ELSEIFT);
	local sSubject = Interface.getString(bTarget and "effect_builder_desc_subject_other" or "effect_builder_desc_subject_bearer");
	local tOutput = {};
	for nIndex,tCheck in ipairs(tPart.tChecks) do
		if nIndex > 1 then
			table.insert(tOutput, Interface.getString("effect_builder_desc_join_" .. (tCheck.sJoin or JOIN_AND):lower()));
		end
		table.insert(tOutput, describeCheck(tCheck, sSubject));
	end
	return table.concat(tOutput, " ");
end

local function getOwnCondition(tPart)
	if (tPart.sIf or "") == "" then
		return nil;
	end
	return parseConditional(EffectManagerGURPS4e.parseEffectCompSimple(string.format("%s: %s", tPart.sIf, tPart.sIfText or "")));
end

local function describeModifier(tPart)
	local tClauses = { EffectSyntaxManager.isActionTag(tPart.sTag) and describeAction(tPart) or describeAmount(tPart) };
	for _,s in ipairs(describeFilters(tPart)) do
		table.insert(tClauses, s);
	end
	local tCondition = getOwnCondition(tPart);
	if tCondition then
		table.insert(tClauses, string.format(Interface.getString("effect_builder_desc_onlyif"), describeChecks(tCondition)));
	end
	return StringManager.capitalize(table.concat(tClauses, ", "));
end

local function describeConditional(tPart)
	if tPart.sKeyword == KEYWORD_ELSE then
		return Interface.getString("effect_builder_desc_else");
	end
	local bElse = (tPart.sKeyword == KEYWORD_ELSEIF) or (tPart.sKeyword == KEYWORD_ELSEIFT);
	return string.format(Interface.getString(bElse and "effect_builder_desc_elseif" or "effect_builder_desc_if"), describeChecks(tPart));
end

function describePart(tPart)
	if tPart.sKind == PART_MODIFIER then
		return describeModifier(tPart);
	elseif tPart.sKind == PART_CONDITIONAL then
		return describeConditional(tPart);
	elseif tPart.sKind == PART_FLAG then
		return EffectBuilderManager.getFlagLabel(tPart.sText);
	end
	return string.format(Interface.getString("effect_builder_desc_" .. tPart.sKind), tPart.sText or "");
end

function isGated(tModel, nIndex)
	for i = nIndex - 1, 1, -1 do
		if tModel.tParts[i].sKind == PART_CONDITIONAL then
			return true;
		end
	end
	return false;
end

--
-- Warnings
--

local function getPhraseFilter(tPart)
	local tKnown = joinLists(EffectSyntaxManager.ATTRIBUTE_WORDS, EffectSyntaxManager.ATTACK_WORDS, EffectSyntaxManager.DEFENSE_WORDS, EffectSyntaxManager.INJURY_ROLL_WORDS, DataCommon.aDamageTypeData or {});
	for _,s in ipairs(joinLists(tPart.tOnly or {}, tPart.tExcept or {}, tPart.tAlso or {})) do
		local tWords = StringManager.split((s:lower():gsub('[!"]', "")), " ", true);
		if #tWords > 1 then
			local bAllKnown = true;
			for _,sWord in ipairs(tWords) do
				if not StringManager.contains(tKnown, sWord) then
					bAllKnown = false;
				end
			end
			if bAllKnown then
				return s;
			end
		end
	end
	return nil;
end

local function addWarning(tWarnings, sRes, ...)
	local sWarning = string.format(Interface.getString(sRes), ...);
	if not StringManager.contains(tWarnings, sWarning) then
		table.insert(tWarnings, sWarning);
	end
end

local function getPartError(tPart)
	return EffectManagerGURPS4e.parseEffectCompSimple(EffectBuilderManager.buildPart(tPart)).sError;
end

local function hasUnreadAmount(tPart)
	local tCopy = UtilityManager.copyDeep(tPart);
	tCopy.bEdited = true;
	local tRead = EffectBuilderManager.parsePart(EffectBuilderManager.buildPart(tCopy));
	return (#(tRead.tOnly or {}) ~= #(tPart.tOnly or {})) or (#(tRead.tExcept or {}) ~= #(tPart.tExcept or {}));
end

local function getSplitSuggestion(tPart)
	local tLocations, tOthers = {}, {};
	for _,s in ipairs(tPart.tOnly or {}) do
		local bLocation = false;
		for _,sLocation in ipairs(DataCommon.aHitLocationData) do
			bLocation = bLocation or (sLocation:lower() == s:lower());
		end
		table.insert(bLocation and tLocations or tOthers, s);
	end
	if (#tLocations == 0) or (#tOthers == 0) then
		return nil;
	end
	return tPart.sTag .. buildGroup(tLocations) .. buildGroup(tOthers);
end

local function addActionWarnings(tWarnings, tPart, tModel, sApply)
	local bOnUse = (tPart.sTiming == EffectSyntaxManager.TIMING_USE);
	if bOnUse and (buildFilters(tPart) == "") then
		local bChangesRoll = false;
		for _,tOther in ipairs(tModel.tParts) do
			bChangesRoll = bChangesRoll or ((tOther.sKind == PART_MODIFIER) and not EffectSyntaxManager.isActionTag(tOther.sTag) and not _tNoUseTags[tOther.sTag]);
		end
		if not bChangesRoll then
			addWarning(tWarnings, "effect_builder_warn_nouse", tPart.sTag, tPart.sTag);
		end
	end
	if not bOnUse and (tPart.sIf == KEYWORD_IFT) then
		addWarning(tWarnings, "effect_builder_warn_noother", tPart.sTag);
	end
	if sApply == "single" then
		addWarning(tWarnings, "effect_builder_warn_eachonce", tPart.sTag);
	end
end

local function addModifierWarnings(tWarnings, tPart, tModel, tTags, bApplied, sApply)
	local tRules = EffectManagerGURPS4e.getTagRules(tPart.sTag) or {};
	local sValue = StringManager.trim(tPart.sValue or "");
	if StringManager.contains(EffectSyntaxManager.ATTRIBUTE_WORDS, tPart.sTag:lower()) and (#(tPart.tOnly or {}) == 0) and not tTags["CHECK"] then
		addWarning(tWarnings, "effect_builder_warn_attribute", tPart.sTag, tPart.sTag, tPart.sTag:lower());
	end
	if EffectBuilderManager.hasAmountValue(tPart.sAmount) and (sValue == "") and tRules.bAdd then
		addWarning(tWarnings, "effect_builder_warn_noamount", tPart.sTag);
	end
	local sError = getPartError(tPart);
	if sError and ((sValue ~= "") or not tRules.bAdd) then
		addWarning(tWarnings, "effect_builder_warn_error", EffectBuilderManager.buildPart(tPart), sError);
	elseif not sError and EffectBuilderManager.hasAmountValue(tPart.sAmount) and (sValue ~= "") and hasUnreadAmount(tPart) then
		addWarning(tWarnings, "effect_builder_warn_amount", tPart.sTag);
	end
	if EffectSyntaxManager.isActionTag(tPart.sTag) then
		addActionWarnings(tWarnings, tPart, tModel, sApply);
	end
	if tPart.bUnclear and (tPart.bEdited or tPart.bKept) then
		addWarning(tWarnings, "effect_builder_warn_unclear", EffectBuilderManager.buildPart(tPart));
	elseif tPart.bKept then
		addWarning(tWarnings, "effect_builder_warn_kept", EffectBuilderManager.buildPart(tPart));
	end
	local sSplit = getSplitSuggestion(tPart);
	if sSplit then
		addWarning(tWarnings, "effect_builder_warn_split", EffectBuilderManager.buildPart(tPart), sSplit);
	end
	if (tPart.sSelf == SELF_ONLY) and not EffectBuilderManager.hasOtherParticipant(tPart.sTag) then
		addWarning(tWarnings, "effect_builder_warn_self", tPart.sTag);
	end
	if tRules.sFactorOp and ((tonumber(sValue) or math.huge) <= 1) then
		addWarning(tWarnings, "effect_builder_warn_factor", tPart.sTag);
	end
	if bApplied and EffectManagerGURPS4e.hasBracketScore(sValue) then
		addWarning(tWarnings, "effect_builder_warn_brackets", tPart.sTag);
	end
	if (tPart.sAmount == AMOUNT_ADD) and sValue:match("%d[dD]") and not tRules.bDice then
		addWarning(tWarnings, "effect_builder_warn_dice", tPart.sTag);
	end
	local sPhrase = getPhraseFilter(tPart);
	if sPhrase then
		addWarning(tWarnings, "effect_builder_warn_phrase", sPhrase);
	end
end

local function hasUnreadableParentheses(tCheck)
	if not tCheck.sValue:find("[()]") then
		return false;
	end
	local sCheck = EffectQueryManager.checkConditionParse(buildCheck(tCheck));
	return not EffectQueryManager.hasConditionalCheck(sCheck);
end

local function isUnknownCheck(tCheck)
	return not EffectQueryManager.hasConditionalCheck((EffectQueryManager.checkConditionParse(buildCheck(tCheck))));
end

local function addCheckWarnings(tWarnings, tPart)
	for _,tCheck in ipairs(tPart.tChecks) do
		if StringManager.trim(tCheck.sValue or "") == "" then
			addWarning(tWarnings, "effect_builder_warn_emptycheck");
		elseif (tCheck.sCheck == CHECK_HP) and not EffectManagerGURPS4e.getHitPointsMultiple(tCheck.sValue) then
			addWarning(tWarnings, "effect_builder_warn_hp", tCheck.sValue);
		elseif hasUnreadableParentheses(tCheck) then
			addWarning(tWarnings, "effect_builder_warn_parentheses", tCheck.sValue);
		elseif isUnknownCheck(tCheck) then
			addWarning(tWarnings, "effect_builder_warn_unknowncheck", tCheck.sValue, tCheck.sValue);
		end
	end
end

local function looksLikeRule(sText)
	local sWord, sRest = sText:match("^(@?%a+)%s*(.*)$");
	if not sWord then
		return false;
	end
	if sRest:match("^[%(%[][^:]*[%)%]]%s*:%s*%S") then
		return true;
	end
	local sAmount = sRest:match("^:%s*(.+)$");
	if not sAmount or not (sAmount:match("^%d") or EffectSyntaxManager.isAmountText(sAmount)) then
		return false;
	end
	return (EffectManagerGURPS4e.getTagRules(sWord) ~= nil) or
			((sWord == sWord:upper()) and (next(EffectQueryManager.getTagOptions(sWord)) == nil));
end

local function addTextWarnings(tWarnings, tPart)
	local sText = EffectBuilderManager.buildPart(tPart);
	local sError = getPartError(tPart);
	if sError then
		addWarning(tWarnings, "effect_builder_warn_error", sText, sError);
	elseif looksLikeRule(sText) then
		addWarning(tWarnings, "effect_builder_warn_note", sText);
	end
end

function getWarnings(tModel, bApplied, sApply)
	local tWarnings = {};
	if StringManager.trim(tModel.sName or "") == "" then
		addWarning(tWarnings, "effect_builder_warn_noname");
	end
	addTextWarnings(tWarnings, { sKind = PART_NAME, sText = tModel.sName });

	local tTags = {};
	for _,tPart in ipairs(tModel.tParts) do
		if tPart.sKind == PART_MODIFIER then
			tTags[tPart.sTag] = true;
		end
	end

	for nIndex,tPart in ipairs(tModel.tParts) do
		if tPart.sKind == PART_MODIFIER then
			addModifierWarnings(tWarnings, tPart, tModel, tTags, bApplied, sApply);
			local tCondition = getOwnCondition(tPart);
			if tCondition then
				addCheckWarnings(tWarnings, tCondition);
			end
		elseif (tPart.sKind == PART_NAME) or (tPart.sKind == PART_TEXT) then
			addTextWarnings(tWarnings, tPart);
		elseif tPart.sKind == PART_CONDITIONAL then
			if tPart.sKeyword ~= KEYWORD_ELSE then
				addCheckWarnings(tWarnings, tPart);
			end
			local tNext = tModel.tParts[nIndex + 1];
			if not tNext or (tNext.sKind == PART_CONDITIONAL) then
				addWarning(tWarnings, "effect_builder_warn_emptycondition");
			end
		end
	end
	return tWarnings;
end

--
-- Model editing
--

local _tEditorClasses = {
	[PART_MODIFIER] = "effect_builder_modifier",
	[PART_CONDITIONAL] = "effect_builder_conditional",
	[PART_NAME] = "effect_builder_text",
	[PART_FLAG] = "effect_builder_text",
	[PART_TEXT] = "effect_builder_text",
};

function getEditorClass(sKind)
	return _tEditorClasses[sKind];
end

function newPart(sKind)
	if sKind == PART_MODIFIER then
		return { sKind = PART_MODIFIER, sTag = "ATK", sAmount = AMOUNT_ADD, sValue = "", sRound = "", tOnly = {}, tExcept = {}, tAlso = {}, sSelf = SELF_ANY, bEdited = true };
	elseif sKind == PART_CONDITIONAL then
		return { sKind = PART_CONDITIONAL, sKeyword = KEYWORD_IF, tChecks = { { bNot = false, sCheck = CHECK_CONDITION, sValue = "" } }, bEdited = true };
	elseif sKind == PART_FLAG then
		return { sKind = PART_FLAG, sText = FLAG_SKIPTURN, bEdited = true };
	end
	return { sKind = sKind, sText = "", bEdited = true };
end

function convertModel(tModel)
	for _,tPart in ipairs(tModel.tParts) do
		if (tPart.sKind == PART_MODIFIER) and not tPart.bEdited then
			tPart.bEdited = true;
			if tPart.bUnclear or getPartError(tPart) then
				tPart.bEdited, tPart.bKept = nil, true;
			end
		end
	end
end

function newCheck()
	return { sJoin = JOIN_AND, bNot = false, sCheck = CHECK_CONDITION, sValue = "" };
end

local function newPresetItem(sName, sLabel)
	return { sValue = sLabel, sText = sName, sTooltip = sLabel };
end

function getPresetItems()
	local tItems = {};
	for _,sCondition in ipairs(DataCommon.conditionnames or {}) do
		table.insert(tItems, newPresetItem(sCondition, EffectManagerGURPS4e.getConditionEffect(sCondition).sName));
	end
	local tBuiltIns = {};
	for _,tPreset in pairs(DataCommon.effectpresets or {}) do
		table.insert(tBuiltIns, newPresetItem(EffectManager.parseEffect(tPreset.sName)[1] or "", tPreset.sName));
	end
	table.sort(tBuiltIns, function(a, b) return a.sText < b.sText; end);
	return joinLists(tItems, tBuiltIns);
end
