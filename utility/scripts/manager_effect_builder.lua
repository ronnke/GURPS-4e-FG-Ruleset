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
	{ sKey = "healing", tTags = { "HEAL", "@HEAL" } },
	{ sKey = "injury", tTags = { "INJ", "@INJ" } },
	{ sKey = "protection", tTags = { "DR", "VULN", "DMGRED", "IMMUNE" } },
	{ sKey = "ongoing", tTags = { "DMGO", "FATO", "HEALO" } },
	{ sKey = "cost", tTags = { "FPCOST" } },
	{ sKey = "react", tTags = { "REACT" } },
	{ sKey = "init", tTags = { "INIT" } },
	{ sKey = "move", tTags = { "MOVE" } },
};
local _tTypeWordTags = { ["DMGO"] = true, ["FATO"] = true, ["HEALO"] = true };
local _tUnsignedTags = { ["DR"] = true, ["VULN"] = true, ["DMGRED"] = true, ["DMGO"] = true, ["FATO"] = true, ["HEALO"] = true, ["FPCOST"] = true };
local _tBearerOnlyTags = { ["INIT"] = true, ["MOVE"] = true, ["DMGO"] = true, ["FATO"] = true, ["HEALO"] = true, ["FPCOST"] = true };
local _tFlags = { FLAG_SKIPTURN, FLAG_RECOVER_WILL };
local _tChecks = { CHECK_CONDITION, "CUSTOM", CHECK_STATUS, CHECK_HP, "FACTION", "NAME", "RANGE" };
local _tDescriptorChecks = { [CHECK_CONDITION] = true, [CHECK_STATUS] = true };

local ATTRIBUTE_WORDS = { "st", "dx", "iq", "ht", "will", "per" };
local INJURY_ROLL_WORDS = { "knockdown", "consciousness", "death", "stun" };
local RESIST_WORDS = { "resistance", "recovery" };
local ATTACK_WORDS = { "attack", "melee", "ranged" };
local DEFENSE_WORDS = { "defense", "dodge", "parry", "block", "fencing", "unbalanced" };

local function lowerList(tList)
	local tLower = {};
	for _,s in ipairs(tList or {}) do
		table.insert(tLower, s:lower());
	end
	return tLower;
end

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

local function getTagWords(sTag)
	local tDamageTypes = DataCommon.aDamageTypeData or {};
	local tLocations = lowerList(DataCommon.aHitLocationData);
	local tTagWords = {
		["CHECK"] = joinLists(ATTRIBUTE_WORDS, { "skill", "ability", "tech", "spell", "power", "other" }, ATTACK_WORDS, DEFENSE_WORDS, INJURY_ROLL_WORDS, RESIST_WORDS),
		["SKILL"] = joinLists({ "skill", "ability" }, ATTRIBUTE_WORDS),
		["SPELL"] = joinLists({ "spell" }, ATTRIBUTE_WORDS),
		["POWER"] = joinLists({ "power" }, ATTRIBUTE_WORDS),
		["OTHER"] = joinLists({ "other" }, ATTRIBUTE_WORDS),
		["ATK"] = ATTACK_WORDS,
		["@ATK"] = ATTACK_WORDS,
		["DEF"] = DEFENSE_WORDS,
		["@DEF"] = DEFENSE_WORDS,
		["REACT"] = { "reaction" },
		["INIT"] = { "initiative" },
		["MOVE"] = { "move" },
		["DMG"] = joinLists({ "damage", "melee", "ranged" }, tDamageTypes),
		["IMMUNE"] = joinLists(tDamageTypes, INJURY_ROLL_WORDS, { "unconscious", "dead", "shock", "stunned" }),
		["DMGO"] = tDamageTypes,
		["HEALO"] = { "fp" },
		["HEAL"] = { "hp", "fp" },
		["@HEAL"] = { "hp", "fp" },
	};
	for _,s in ipairs(ATTRIBUTE_WORDS) do
		tTagWords[s:upper()] = joinLists(INJURY_ROLL_WORDS, RESIST_WORDS, tLocations);
	end
	for _,s in ipairs({ "@DMG", "DR", "VULN", "DMGRED", "INJ", "@INJ" }) do
		tTagWords[s] = joinLists(tLocations, { "melee", "ranged" }, tDamageTypes);
	end
	return tTagWords[sTag] or {};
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
	return not _tBearerOnlyTags[sTag];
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
	["HEAL"] = { "abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist" },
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
	if #EffectManagerGURPS4e.splitFilters(sName) > 1 then
		sName = string.format("(%s)", sName);
	end
	table.insert(tNames, sName);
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
	return joinLists(getTagWords(sTag), getBearerWords(sTag, nodeBearer));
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
	while sLast and StringManager.contains(tFilterWords, sLast) and not StringManager.contains(RESIST_WORDS, sLast) do
		sName = sShorter;
		sShorter, sLast = sName:match("^(.*%S)%s+(%S+)$");
	end
	return sName;
end

local function getFormulaNames(sSet, sTag)
	local tScoreNames = EffectManagerGURPS4e.getScoreNames();
	local tFilterWords = joinLists(getTagWords(sTag), { SELF_ONLY });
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

local function setFilters(tPart, tFilters)
	tPart.tOnly, tPart.tExcept, tPart.sSelf = {}, {}, SELF_ANY;
	for _,sFilter in ipairs(tFilters) do
		local sWord = StringManager.trim(sFilter);
		local sLower = sWord:lower();
		if (sLower == SELF_ONLY) or (sLower == SELF_NEVER) then
			tPart.sSelf = sLower;
		elseif sWord:sub(1, 1) == "!" then
			table.insert(tPart.tExcept, StringManager.trim(sWord:sub(2)));
		elseif sWord ~= "" then
			table.insert(tPart.tOnly, sWord);
		end
	end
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

local function parseModifier(tComp)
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
	local tPart = parseModifier(EffectManagerGURPS4e.parseEffectCompSimple(sTag .. sFilters));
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

local _tConditionalKeywords = {
	[KEYWORD_IF] = true, [KEYWORD_IFT] = true, [KEYWORD_ELSEIF] = true, [KEYWORD_ELSEIFT] = true,
};

function parsePart(sPhrase)
	if sPhrase == KEYWORD_ELSE then
		return { sKind = PART_CONDITIONAL, sKeyword = KEYWORD_ELSE, tChecks = {}, sOriginal = sPhrase };
	end
	if sPhrase:upper() == FLAG_SKIPTURN then
		return { sKind = PART_FLAG, sText = FLAG_SKIPTURN, sOriginal = sPhrase };
	end

	local tComp = EffectManagerGURPS4e.parseEffectCompSimple(sPhrase);
	local sType = tComp.type or "";
	local tPart;
	if sType == "" then
		tPart = { sKind = PART_NAME, sText = sPhrase };
	elseif _tConditionalKeywords[sType] then
		tPart = parseConditional(tComp);
	elseif sType:upper() == ActionInjury.TAG_RECOVER then
		tPart = { sKind = PART_FLAG, sText = sPhrase };
	elseif EffectManagerGURPS4e.getTagRules(sType) then
		tPart = parseScoreModifier(sPhrase) or parseModifier(tComp);
	else
		tPart = { sKind = PART_TEXT, sText = sPhrase };
	end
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

local function buildFilters(tPart)
	local tFilters = {};
	for _,s in ipairs(tPart.tOnly or {}) do
		table.insert(tFilters, s);
	end
	for _,s in ipairs(tPart.tExcept or {}) do
		table.insert(tFilters, "!" .. s);
	end
	if (tPart.sSelf or "") ~= "" then
		table.insert(tFilters, tPart.sSelf);
	end
	return table.concat(tFilters, ", ");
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
	local tWords = {};
	for _,s in ipairs({ buildAmount(tPart), buildFilters(tPart) }) do
		if s ~= "" then
			table.insert(tWords, s);
		end
	end
	if #tWords == 0 then
		return tPart.sTag .. ":";
	end
	return tPart.sTag .. ": " .. table.concat(tWords, " ");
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
	if #(tPart.tOnly or {}) > 0 then
		local sRes = _tTypeWordTags[tPart.sTag] and "effect_builder_desc_types" or "effect_builder_desc_only";
		table.insert(tClauses, string.format(Interface.getString(sRes), table.concat(tPart.tOnly, ", ")));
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

local function describeModifier(tPart)
	local tClauses = { describeAmount(tPart) };
	for _,s in ipairs(describeFilters(tPart)) do
		table.insert(tClauses, s);
	end
	return StringManager.capitalize(table.concat(tClauses, ", "));
end

local function describeCheck(tCheck, sSubject)
	local sCheck = ((tCheck.sCheck or "") ~= "") and tCheck.sCheck:lower() or "raw";
	local sFormat = Interface.getString(string.format("effect_builder_desc_check_%s%s", sCheck, tCheck.bNot and "_not" or ""));
	if (sFormat or "") == "" then
		return buildCheck(tCheck);
	end
	return string.format(sFormat, sSubject, StringManager.trim(tCheck.sValue or ""));
end

local function describeConditional(tPart)
	if tPart.sKeyword == KEYWORD_ELSE then
		return Interface.getString("effect_builder_desc_else");
	end
	local bTarget = (tPart.sKeyword == KEYWORD_IFT) or (tPart.sKeyword == KEYWORD_ELSEIFT);
	local sSubject = Interface.getString(bTarget and "effect_builder_desc_subject_other" or "effect_builder_desc_subject_bearer");
	local tOutput = {};
	for nIndex,tCheck in ipairs(tPart.tChecks) do
		if nIndex > 1 then
			table.insert(tOutput, Interface.getString("effect_builder_desc_join_" .. (tCheck.sJoin or JOIN_AND):lower()));
		end
		table.insert(tOutput, describeCheck(tCheck, sSubject));
	end
	local bElse = (tPart.sKeyword == KEYWORD_ELSEIF) or (tPart.sKeyword == KEYWORD_ELSEIFT);
	return string.format(Interface.getString(bElse and "effect_builder_desc_elseif" or "effect_builder_desc_if"), table.concat(tOutput, " "));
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
	local tKnown = joinLists(ATTRIBUTE_WORDS, ATTACK_WORDS, DEFENSE_WORDS, INJURY_ROLL_WORDS, DataCommon.aDamageTypeData or {});
	for _,s in ipairs(joinLists(tPart.tOnly or {}, tPart.tExcept or {})) do
		local tWords = StringManager.split(s:lower(), " ", true);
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

local function hasUnreadAmount(tPart)
	local tCopy = UtilityManager.copyDeep(tPart);
	tCopy.bEdited = true;
	local tRead = EffectBuilderManager.parsePart(EffectBuilderManager.buildPart(tCopy));
	return (#(tRead.tOnly or {}) ~= #(tPart.tOnly or {})) or (#(tRead.tExcept or {}) ~= #(tPart.tExcept or {}));
end

local function hasLowercaseTag(tPart)
	local sWritten = not tPart.bEdited and (tPart.sOriginal or ""):match("^%s*(@?%w+):");
	return sWritten and (sWritten ~= tPart.sTag);
end

local function addModifierWarnings(tWarnings, tPart, tTags, bApplied)
	local tRules = EffectManagerGURPS4e.getTagRules(tPart.sTag) or {};
	local sValue = StringManager.trim(tPart.sValue or "");
	if StringManager.contains(ATTRIBUTE_WORDS, tPart.sTag:lower()) and (#(tPart.tOnly or {}) == 0) and not tTags["CHECK"] then
		addWarning(tWarnings, "effect_builder_warn_attribute", tPart.sTag, tPart.sTag, tPart.sTag:lower());
	end
	if EffectBuilderManager.hasAmountValue(tPart.sAmount) and (sValue == "") and tRules.bAdd then
		addWarning(tWarnings, "effect_builder_warn_noamount", tPart.sTag);
	end
	if EffectBuilderManager.hasAmountValue(tPart.sAmount) and (sValue ~= "") and hasUnreadAmount(tPart) then
		addWarning(tWarnings, "effect_builder_warn_amount", tPart.sTag);
	end
	if hasLowercaseTag(tPart) then
		addWarning(tWarnings, "effect_builder_warn_lowercase", tPart.sTag);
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

local function addCheckWarnings(tWarnings, tPart)
	for _,tCheck in ipairs(tPart.tChecks) do
		if StringManager.trim(tCheck.sValue or "") == "" then
			addWarning(tWarnings, "effect_builder_warn_emptycheck");
		elseif (tCheck.sCheck == CHECK_HP) and not EffectManagerGURPS4e.getHitPointsMultiple(tCheck.sValue) then
			addWarning(tWarnings, "effect_builder_warn_hp", tCheck.sValue);
		elseif hasUnreadableParentheses(tCheck) then
			addWarning(tWarnings, "effect_builder_warn_parentheses", tCheck.sValue);
		end
	end
end

function getWarnings(tModel, bApplied)
	local tWarnings = {};
	if StringManager.trim(tModel.sName or "") == "" then
		addWarning(tWarnings, "effect_builder_warn_noname");
	end

	local tTags = {};
	for _,tPart in ipairs(tModel.tParts) do
		if tPart.sKind == PART_MODIFIER then
			tTags[tPart.sTag] = true;
		end
	end

	for nIndex,tPart in ipairs(tModel.tParts) do
		if tPart.sKind == PART_MODIFIER then
			addModifierWarnings(tWarnings, tPart, tTags, bApplied);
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
		return { sKind = PART_MODIFIER, sTag = "ATK", sAmount = AMOUNT_ADD, sValue = "", sRound = "", tOnly = {}, tExcept = {}, sSelf = SELF_ANY, bEdited = true };
	elseif sKind == PART_CONDITIONAL then
		return { sKind = PART_CONDITIONAL, sKeyword = KEYWORD_IF, tChecks = { { bNot = false, sCheck = CHECK_CONDITION, sValue = "" } }, bEdited = true };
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
