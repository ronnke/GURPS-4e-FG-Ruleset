--
-- Please see the license.txt file included with this distribution for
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

local CHECK_CONDITION = "CONDITION";
local CHECK_HP = "HP";
local CHECK_STATUS = "STATUS";

--
-- Catalog
--

local _tTagCategories = {
	{ sKey = "check", tTags = { "CHECK" } },
	{ sKey = "attribute", tTags = { "ST", "DX", "IQ", "HT", "WILL", "PER" } },
	{ sKey = "ability", tTags = { "SKILL", "SPELL", "POWER", "OTHER" } },
	{ sKey = "attack", tTags = { "ATK", "@ATK" } },
	{ sKey = "defense", tTags = { "DEF", "@DEF" } },
	{ sKey = "damage", tTags = { "DMG", "@DMG" } },
	{ sKey = "injury", tTags = { "INJ", "@INJ" } },
	{ sKey = "protection", tTags = { "DR", "VULN", "DMGRED", "IMMUNE" } },
	{ sKey = "action", tTags = { "COST", "GAIN", "TAKEDMG", "RECOVER" } },
	{ sKey = "react", tTags = { "REACT" } },
	{ sKey = "init", tTags = { "INIT" } },
	{ sKey = "move", tTags = { "MOVE" } },
	{ sKey = "reach", tTags = { "REACH" } },
};
local _tUnsignedTags = { ["DR"] = true, ["VULN"] = true, ["DMGRED"] = true, ["COST"] = true, ["GAIN"] = true, ["TAKEDMG"] = true };
local _tNoUseTags = { ["MOVE"] = true, ["DR"] = true, ["VULN"] = true, ["DMGRED"] = true, ["IMMUNE"] = true, ["@DMG"] = true, ["INJ"] = true, ["@INJ"] = true };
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
	local tCategories = {};
	for _,tCategory in ipairs(_tTagCategories) do
		table.insert(tCategories, {
			sKey = tCategory.sKey,
			tTags = tCategory.tTags,
			sLabel = Interface.getString("effect_builder_category_" .. tCategory.sKey),
			sTooltip = Interface.getString("effect_builder_tooltip_category_" .. tCategory.sKey),
		});
	end
	return tCategories;
end

function getTagCategory(sTag)
	for _,tCategory in ipairs(_tTagCategories) do
		if StringManager.contains(tCategory.tTags, sTag) then
			return tCategory.sKey;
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

function hasFilters(sTag, sTiming)
	return not EffectSyntaxManager.isActionTag(sTag) or (sTiming == EffectSyntaxManager.TIMING_USE);
end

function getTimings(sTag)
	if sTag == EffectManagerGURPS4e.TAG_RECOVER then
		return EffectSyntaxManager.RECOVERY_TIMINGS;
	end
	return {
		EffectSyntaxManager.TIMING_ADD, EffectSyntaxManager.TIMING_USE, EffectSyntaxManager.TIMING_START,
		EffectSyntaxManager.TIMING_END, EffectSyntaxManager.TIMING_EXPIRE,
	};
end

function getWhatSuggestions(sTag, nodeBearer)
	if sTag == EffectManagerGURPS4e.TAG_TAKE_DAMAGE then
		return DataCommon.aDamageTypeData;
	elseif sTag == EffectManagerGURPS4e.TAG_RECOVER then
		return { "HT", "Will", "IQ", "Per", "DX", "ST" };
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
	sWhat = StringManager.trim(sWhat or "");
	if sTag == EffectManagerGURPS4e.TAG_RECOVER then
		-- A new attribute keeps the modifier, but nothing left from another tag
		local sRoll = sNew .. sWhat:gsub("^%a+", "");
		return EffectSyntaxManager.readPart(sTag .. ": " .. sRoll .. " on " .. EffectSyntaxManager.TIMING_END).sError and sNew or sRoll;
	elseif sWhat == "" then
		return sNew;
	end
	return string.format((sTag == EffectManagerGURPS4e.TAG_TAKE_DAMAGE) and "%s %s" or "%s then %s", sWhat, sNew);
end

function getFlags()
	return { FLAG_SKIPTURN };
end

local _tFlagKeys = { [FLAG_SKIPTURN] = "skipturn" };

function getFlagLabel(sFlag)
	local sKey = _tFlagKeys[sFlag];
	return sKey and Interface.getString("effect_builder_desc_flag_" .. sKey) or sFlag;
end

function getFlagTooltip(sFlag)
	local sKey = _tFlagKeys[sFlag];
	return sKey and Interface.getString("effect_builder_tooltip_flag_" .. sKey) or "";
end

function getConditionalChecks()
	return { CHECK_CONDITION, "CUSTOM", CHECK_STATUS, CHECK_HP, "FACTION", "NAME", "RANGE" };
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
	local tPreset = (sCheck == CHECK_CONDITION) and DataCommon.conditionpresets[sName];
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

local _tAllAbilityLists = { "abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist", "abilities.abilitieslist" };
local _tBearerAbilityLists = {
	["SKILL"] = { "abilities.skilllist", "abilities.abilitieslist" },
	["SPELL"] = { "abilities.spelllist", "abilities.abilitieslist" },
	["POWER"] = { "abilities.powerlist", "abilities.abilitieslist" },
	["OTHER"] = { "abilities.otherlist", "abilities.abilitieslist" },
	["DEF"] = { "abilities.skilllist", "abilities.abilitieslist" },
	["CHECK"] = _tAllAbilityLists,
	["REACH"] = _tAllAbilityLists,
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
	tPart.tOnly, tPart.tExcept, tPart.tAlso, tPart.sSelf = {}, {}, {}, SELF_ANY;
	local tRows = {};
	for _,tGroup in ipairs(tGroups or {}) do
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
	if tComp.bDisabled then
		tPart.sAmount = AMOUNT_DISABLED;
	elseif tComp.sSet then
		tPart.sAmount = AMOUNT_SET;
		tPart.sValue = tComp.sSet;
	elseif tComp.sMultOp then
		local sOp, nValue = tComp.sMultOp, tComp.nMultValue;
		local sFactorOp = (EffectManagerGURPS4e.getTagRules(tPart.sTag) or {}).sFactorOp;
		if sFactorOp and (sOp ~= sFactorOp) then
			sOp, nValue = sFactorOp, 1 / nValue;
		end
		tPart.sAmount = (sOp == "/") and AMOUNT_DIVIDE or AMOUNT_MULTIPLY;
		tPart.sValue = formatNumber(nValue);
	elseif (#tComp.dice > 0) or (tComp.mod ~= 0) then
		tPart.sValue = formatDice(tComp.dice, tComp.mod, not _tUnsignedTags[tPart.sTag]);
	end
	return tPart;
end

local _tOperatorAmounts = { ["x"] = AMOUNT_MULTIPLY, ["*"] = AMOUNT_MULTIPLY, ["/"] = AMOUNT_DIVIDE, ["="] = AMOUNT_SET };

-- Damage per die and values in square brackets keep their text
local function parseTextAmount(tComp)
	local sValue = tComp.sAmount:gsub("%s*(%b[])", function(sTag)
		return EffectAmountManager.isRoundingTag(sTag) and "" or nil;
	end);
	local sOperator, sOperand = sValue:match("^([xX%*/=])%s*(.+)$");
	return {
		sKind = PART_MODIFIER,
		sTag = tComp.type,
		sAmount = sOperator and _tOperatorAmounts[sOperator:lower()] or AMOUNT_ADD,
		sValue = sOperand or sValue,
		sRound = tComp.sRound or "",
	};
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
	for _,tCheck in ipairs(EffectSyntaxManager.getChecks(tComp)) do
		table.insert(tPart.tChecks, parseCheck(tCheck.sText, tCheck.sJoin));
	end
	return tPart;
end

local function parseAction(tComp)
	return { sKind = PART_MODIFIER, sTag = tComp.type, sAmount = AMOUNT_ADD, sValue = tComp.sAmount, sRound = "", sWhat = tComp.sWhat, sTiming = tComp.sTiming };
end

local function parseModifier(tComp)
	local tPart;
	if tComp.sTiming then
		tPart = parseAction(tComp);
	elseif tComp.tPerDice or tComp.bUnresolved then
		tPart = parseTextAmount(tComp);
	else
		tPart = parseAmount(tComp);
	end
	if not setGroups(tPart, tComp.tGroups) then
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
	local sType = tComp.type;
	local tPart;
	if sType == "" then
		tPart = { sKind = tComp.sError and PART_TEXT or PART_NAME, sText = sPhrase };
	elseif _tConditionalKeywords[sType] then
		tPart = parseConditional(tComp);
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
	for _,s in ipairs(tPart.tOnly) do
		table.insert(tFilters, s);
	end
	for _,s in ipairs(tPart.tExcept) do
		table.insert(tFilters, "!" .. s);
	end
	if tPart.sSelf == SELF_NEVER then
		table.insert(tFilters, SELF_NEVER);
	end
	return buildGroup(tFilters) .. buildGroup(tPart.tAlso) .. buildGroup({ (tPart.sSelf == SELF_ONLY) and SELF_ONLY or nil });
end

local function buildAddValue(tPart)
	local sValue = StringManager.trim(tPart.sValue);
	if sValue:match("^%d") and not _tUnsignedTags[tPart.sTag] then
		return "+" .. sValue;
	end
	return sValue;
end

local function buildAmount(tPart)
	local sValue = StringManager.trim(tPart.sValue);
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
	if EffectBuilderManager.hasRounding(tPart.sTag, tPart.sAmount) and (tPart.sRound ~= "") then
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
	local sValue = StringManager.trim(tCheck.sValue);
	local sCheck = tCheck.sCheck;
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
	return StringManager.trim(tPart.sText);
end

function buildLabel(tModel)
	local tPhrases = {};
	if StringManager.trim(tModel.sName) ~= "" then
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
	for _,tWords in ipairs({ tPart.tOnly, tPart.tAlso }) do
		if #tWords > 0 then
			table.insert(tClauses, string.format(Interface.getString("effect_builder_desc_only"), table.concat(tWords, ", ")));
		end
	end
	if #tPart.tExcept > 0 then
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
	local sAmount = StringManager.trim(string.format("%s %s", tPart.sValue, tPart.sWhat or ""));
	return string.format("%s %s", string.format(Interface.getString("effect_builder_desc_add_" .. getStringKey(tPart.sTag)), sAmount),
		Interface.getString("effect_builder_desc_timing_" .. (tPart.sTiming or EffectSyntaxManager.getDefaultTiming(tPart.sTag))));
end

local function describeAmountValue(tPart)
	local sNoun = getTagNoun(tPart.sTag);
	local sValue = StringManager.trim(tPart.sValue);
	if tPart.sAmount == AMOUNT_DISABLED then
		return string.format(Interface.getString("effect_builder_desc_disabled"), sNoun);
	end

	local sAmount = (tPart.sAmount ~= "") and tPart.sAmount or AMOUNT_ADD;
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
	if EffectBuilderManager.hasRounding(tPart.sTag, tPart.sAmount) and (tPart.sRound ~= "") then
		sText = string.format(Interface.getString("effect_builder_desc_round"), sText, Interface.getString("effect_builder_round_" .. tPart.sRound):lower());
	end
	return sText;
end

local function describeCheck(tCheck, sSubject)
	local sCheck = (tCheck.sCheck ~= "") and tCheck.sCheck:lower() or "raw";
	local sFormat = Interface.getString(string.format("effect_builder_desc_check_%s%s", sCheck, tCheck.bNot and "_not" or ""));
	if (sFormat or "") == "" then
		return buildCheck(tCheck);
	end
	return string.format(sFormat, sSubject, StringManager.trim(tCheck.sValue));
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
	return string.format(Interface.getString("effect_builder_desc_" .. tPart.sKind), tPart.sText);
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
	local tKnown = joinLists(EffectSyntaxManager.ATTRIBUTE_WORDS, EffectSyntaxManager.ATTACK_WORDS, EffectSyntaxManager.DEFENSE_WORDS, EffectSyntaxManager.INJURY_ROLL_WORDS, DataCommon.aDamageTypeData);
	for _,s in ipairs(joinLists(tPart.tOnly, tPart.tExcept, tPart.tAlso)) do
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

local function addText(tWarnings, sWarning)
	if sWarning and not StringManager.contains(tWarnings, sWarning) then
		table.insert(tWarnings, sWarning);
	end
end

local function addWarning(tWarnings, sRes, ...)
	addText(tWarnings, string.format(Interface.getString(sRes), ...));
end

local function getPartMistake(tPart)
	return EffectSyntaxManager.getMistake(EffectManagerGURPS4e.parseEffectCompSimple(EffectBuilderManager.buildPart(tPart)));
end

local function getSplitSuggestion(tPart)
	local tLocations, tOthers = {}, {};
	for _,s in ipairs(tPart.tOnly) do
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
	local bFiltered = (buildFilters(tPart) ~= "");
	if bOnUse and not bFiltered then
		local bChangesRoll = false;
		for _,tOther in ipairs(tModel.tParts) do
			bChangesRoll = bChangesRoll or ((tOther.sKind == PART_MODIFIER) and not EffectSyntaxManager.isActionTag(tOther.sTag) and not _tNoUseTags[tOther.sTag]);
		end
		if not bChangesRoll then
			addWarning(tWarnings, "effect_builder_warn_nouse", tPart.sTag, tPart.sTag);
		end
	end
	if not bOnUse and (tPart.sIf == KEYWORD_IFT) then
		addWarning(tWarnings, (tPart.sTag == EffectManagerGURPS4e.TAG_RECOVER) and "effect_builder_warn_noother_recover" or "effect_builder_warn_noother", tPart.sTag);
	end
	if (sApply == "single") and not bFiltered then
		addWarning(tWarnings, "effect_builder_warn_eachonce", tPart.sTag);
	end
end

local function addModifierWarnings(tWarnings, tPart, tModel, tTags, bApplied, sApply)
	local tRules = EffectManagerGURPS4e.getTagRules(tPart.sTag) or {};
	local sValue = StringManager.trim(tPart.sValue);
	if StringManager.contains(EffectSyntaxManager.ATTRIBUTE_WORDS, tPart.sTag:lower()) and (#tPart.tOnly == 0) and not tTags["CHECK"] then
		addWarning(tWarnings, "effect_builder_warn_attribute", tPart.sTag, tPart.sTag, tPart.sTag:lower());
	end
	if EffectBuilderManager.hasAmountValue(tPart.sAmount) and (sValue == "") and tRules.bAdd then
		addWarning(tWarnings, "effect_builder_warn_noamount", tPart.sTag);
	else
		addText(tWarnings, getPartMistake(tPart));
	end
	if EffectSyntaxManager.isActionTag(tPart.sTag) then
		addActionWarnings(tWarnings, tPart, tModel, sApply);
	end
	local sSplit = getSplitSuggestion(tPart);
	if sSplit then
		addWarning(tWarnings, "effect_builder_warn_split", EffectBuilderManager.buildPart(tPart), sSplit);
	end
	if (tPart.sSelf == SELF_ONLY) and not EffectSyntaxManager.hasOtherCombatant(tPart.sTag) then
		addWarning(tWarnings, "effect_builder_warn_self", tPart.sTag);
	end
	if bApplied and EffectAmountManager.hasBracketScore(sValue .. (tPart.sWhat or "")) then
		addWarning(tWarnings, "effect_builder_warn_brackets", tPart.sTag);
	end
	local sPhrase = getPhraseFilter(tPart);
	if sPhrase then
		addWarning(tWarnings, "effect_builder_warn_phrase", sPhrase);
	end
end

local function addCheckWarnings(tWarnings, tPart)
	for _,tCheck in ipairs(tPart.tChecks) do
		if StringManager.trim(tCheck.sValue) == "" then
			addWarning(tWarnings, "effect_builder_warn_emptycheck");
		elseif (tCheck.sCheck == CHECK_HP) and not EffectQueryManagerGURPS4e.getHitPointsMultiple(tCheck.sValue) then
			addWarning(tWarnings, "effect_builder_warn_hp", tCheck.sValue);
		else
			addText(tWarnings, EffectSyntaxManager.getCheckError(buildCheck(tCheck)));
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
			((sWord == sWord:upper()) and (next(EffectQueryManager.getTagOptions(sWord)) == nil) and not EffectQueryManager.isFollowOnTag(sWord));
end

local function addTextWarnings(tWarnings, tPart)
	local sText = EffectBuilderManager.buildPart(tPart);
	local sMistake = getPartMistake(tPart);
	if sMistake then
		addText(tWarnings, sMistake);
	elseif looksLikeRule(sText) then
		addWarning(tWarnings, "effect_builder_warn_note", sText);
	end
end

function getWarnings(tModel, bApplied, sApply)
	local tWarnings = {};
	if StringManager.trim(tModel.sName) == "" then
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
		elseif (tPart.sKind == PART_NAME) or (tPart.sKind == PART_TEXT) then
			addTextWarnings(tWarnings, tPart);
		elseif tPart.sKind == PART_CONDITIONAL then
			if tPart.sKeyword ~= KEYWORD_ELSE then
				addCheckWarnings(tWarnings, tPart);
			end
			local tNext = tModel.tParts[nIndex + 1];
			local bNested = tNext and ((tNext.sKeyword == KEYWORD_IF) or (tNext.sKeyword == KEYWORD_IFT));
			if not tNext or ((tNext.sKind == PART_CONDITIONAL) and not bNested) then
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
		return { sKind = PART_CONDITIONAL, sKeyword = KEYWORD_IF, tChecks = { EffectBuilderManager.newCheck() }, bEdited = true };
	elseif sKind == PART_FLAG then
		return { sKind = PART_FLAG, sText = FLAG_SKIPTURN, bEdited = true };
	end
	return { sKind = sKind, sText = "", bEdited = true };
end

function newCheck()
	return { sJoin = JOIN_AND, bNot = false, sCheck = CHECK_CONDITION, sValue = "" };
end

local function newPresetItem(sName, sLabel)
	return { sValue = sLabel, sText = sName, sTooltip = sLabel };
end

local function getCustomItems()
	local tItems = {};
	for _,nodeEffect in ipairs(DB.getChildrenGlobal("effects")) do
		local sLabel = StringManager.trim(EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", ""));
		if sLabel ~= "" then
			table.insert(tItems, newPresetItem(EffectManager.parseEffect(sLabel)[1] or sLabel, sLabel));
		end
	end
	table.sort(tItems, function(a, b)
		local sA, sB = a.sText:lower(), b.sText:lower();
		if sA ~= sB then
			return sA < sB;
		end
		return a.sValue < b.sValue;
	end);
	return tItems;
end

-- The combo box leaves out an item whose text is already listed
function getPresetItems()
	local tItems = {};
	for _,sCondition in ipairs(DataCommon.conditionnames) do
		table.insert(tItems, newPresetItem(sCondition, EffectManagerGURPS4e.getConditionEffect(sCondition).sName));
	end
	return joinLists(tItems, getCustomItems());
end
