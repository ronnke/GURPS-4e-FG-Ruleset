--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

--
-- Built-in effects with new text
--

local _tConditionTexts = {
	["Mental Stun"] = { "SKIPTURN; IF: !Physical Stun; DEF: -4" },
	["Mental Stun (Will)"] = { "RECOVER: Will; SKIPTURN; IF: !Physical Stun; DEF: -4" },
	["Unconscious"] = { "SKIPTURN" },
	["Mortally Wounded"] = { "SKIPTURN" },
	["Dead"] = { "SKIPTURN" },
	["Destroyed"] = { "SKIPTURN" },
	["Grappled"] = { "CHECK: -4 dx; ATK: -4; MOVE: =0", "CHECK(dx): -4; MOVE: =0" },
	["Pinned"] = { "MOVE: =0; DEF: disabled" },
	["Tipsy"] = { "CHECK: -1 dx, iq; ATK: -1", "CHECK: -1 dx, iq, will, per, tech, ability, !resistance, !recovery; ATK: -1" },
	["Drunk"] = { "CHECK: -2 dx, iq; ATK: -2", "CHECK: -2 dx, iq, will, per, tech, ability, !resistance, !recovery; ATK: -2" },
	["On Fire"] = { "DMGO: 1d-1 burn", "TAKEDMG: 1d-1 burn on turn" },
	["On Fire (Partial)"] = { "DMGO: 1d-4 burn", "TAKEDMG: 1d-4 burn on turn" },
};

local _tPresetTexts = {
	["bound"] = "Bound; MOVE: =0; DEF: =0",
	["aoa_strong"] = "All Out Attack (Strong); DEF: disabled; DMG(melee): 2",
	["committed_strong"] = "Committed Attack (Strong); DMG(melee): 1; DEF: -2",
	["mighty_blow"] = "Mighty Blow; DMG(melee): 2; COST: 1 fp",
};

local _tBuiltInLabels = nil;

local function getTextKey(sLabel)
	return (sLabel:lower():gsub("[%s%+]", ""):gsub("d6", "d"));
end

local function getBuiltInLabel(sLabel)
	if not _tBuiltInLabels then
		_tBuiltInLabels = {};
		for sCondition,tTexts in pairs(_tConditionTexts) do
			local sNew = EffectManagerGURPS4e.getConditionEffect(sCondition).sName;
			for _,sTags in ipairs(tTexts) do
				_tBuiltInLabels[getTextKey(EffectManager.parseEffect(sNew)[1] .. ";" .. sTags)] = sNew;
			end
		end
		for sKey,sText in pairs(_tPresetTexts) do
			_tBuiltInLabels[getTextKey(sText)] = DataCommon.effectpresets[sKey].sName;
		end
	end
	return _tBuiltInLabels[getTextKey(sLabel)];
end

--
-- Removed tags
--

local _tRemovedTags = {
	["FPCOST"] = "COST: %s fp",
	["FATO"] = "COST: %s fp on turn",
	["DMGO"] = "TAKEDMG: %s on turn",
};

local function convertRemovedTag(sPart)
	local sTag, sAmount = sPart:match("^(%u+):%s*(.-)%s*$");
	if sTag == "HEALO" then
		return string.format("GAIN: %s on turn", EffectMigrationManager.convertHeal(sAmount));
	end
	return _tRemovedTags[sTag] and string.format(_tRemovedTags[sTag], sAmount);
end

--
-- Filters after the amount
--

local function hasWord(tFilters, tWords)
	for _,s in ipairs(tFilters) do
		if StringManager.contains(tWords, s:lower()) then
			return true;
		end
	end
	return false;
end

local function hasName(tFilters)
	for _,s in ipairs(tFilters) do
		if s:match('^"') then
			return true;
		end
	end
	return false;
end

local function startsWithName(s, tNames)
	for _,sName in ipairs(tNames) do
		if (s:sub(1, #sName) == sName) and not s:sub(#sName + 1, #sName + 1):match("[%w_]") then
			return true;
		end
	end
	return false;
end

local function trimFilterWords(sName, sTag)
	local sShorter, sLast = sName:match("^(.*%S)%s+(%S+)$");
	while sLast and EffectSyntaxManager.isKeyword(sTag, sLast) and not StringManager.contains(EffectSyntaxManager.RESIST_WORDS, sLast) do
		sName = sShorter;
		sShorter, sLast = sName:match("^(.*%S)%s+(%S+)$");
	end
	return sName;
end

local function getFormulaValues(sFormula, sTag)
	local sLower = sFormula:lower();
	local tNames, tScoreNames = EffectManagerGURPS4e.getScoreNames(), EffectManagerGURPS4e.getScoreNames();
	for sQuoted in sLower:gmatch('"([^"]+)"') do
		table.insert(tNames, StringManager.trim(sQuoted));
	end
	for sSpecialized in sLower:gmatch("%a[%w%s'!]*%b()") do
		table.insert(tNames, sSpecialized);
	end
	for sWords,nNext in sLower:gmatch("(%a[%w%s'!]*)()") do
		local sName = StringManager.trim((sWords:gsub("%s+!.*$", "")));
		if not startsWithName(sName, tScoreNames) then
			local sBeforeFactor = sName:match("^(.-)%s+x%s*%d");
			if sBeforeFactor then
				sName = sBeforeFactor;
			elseif not sLower:match("^[%+%-%*/]%s*[%w%(\"]", nNext) then
				sName = trimFilterWords(sName, sTag);
			end
			table.insert(tNames, sName);
		end
	end
	table.sort(tNames, function(a, b) return #a > #b; end);

	local tValues = {};
	for _,sName in ipairs(tNames) do
		tValues[sName] = 1;
	end
	return tValues, tNames;
end

local function splitFormula(sFormula, sTag)
	local nValue, sRest = EffectManagerGURPS4e.evalSetValue(sFormula, getFormulaValues(sFormula, sTag));
	if not nValue then
		return sFormula, "";
	end
	return StringManager.trim(sFormula:sub(1, #sFormula - #sRest)), sRest;
end

local function splitAmount(sBody, sTag)
	if sBody:match("^=") then
		local sFormula, sRest = splitFormula(sBody:sub(2), sTag);
		return "=" .. sFormula, sRest;
	end
	local sAmount, sRest = sBody:match("^([xX%*/]?%s*{_[^_]+_})(.*)$");
	if not sAmount then
		sAmount, sRest = sBody:match("^([xX%*/]?%s*[^%s,]+)(.*)$");
	end
	local sNext, sAfter = (sRest or ""):match("^%s+([%+%-]?%d[%d%.dD%+%-]*)%f[%s,%z](.*)$");
	while sNext do
		sAmount, sRest = sAmount .. " " .. sNext, sAfter;
		sNext, sAfter = sRest:match("^%s+([%+%-]?%d[%d%.dD%+%-]*)%f[%s,%z](.*)$");
	end
	return sAmount or "", sRest or "";
end

local function isFilterWord(sFilter, sTag)
	local sWord = StringManager.trim((sFilter:gsub("^!", ""))):lower();
	return (sWord == EffectSyntaxManager.FILTER_SELF) or EffectSyntaxManager.isKeyword(sTag, sWord) or EffectSyntaxManager.isKnownWord(sWord);
end

local function splitFilters(sFilters, sTag)
	local tFilters = {};
	for _,sFilter in ipairs(EffectManager.parseEffectCompSimple((sFilters:gsub("^[%s,]+", ""))).remainder) do
		local sLast = tFilters[#tFilters];
		if sLast and sFilter:match("^%.?%d") and not isFilterWord(sLast, sTag) then
			tFilters[#tFilters] = sLast .. ", " .. sFilter;
		else
			table.insert(tFilters, sFilter);
		end
	end
	return tFilters;
end

local function readFilters(sFilters, sTag)
	local tOnly, tExcept, sSelf = {}, {}, "";
	for _,sFilter in ipairs(splitFilters(sFilters, sTag)) do
		local sNot, sWord = sFilter:match("^(!?)%s*(.*)$");
		sWord = StringManager.trim(sWord:match("^%((.*)%)$") or sWord);
		if sWord:lower() == EffectSyntaxManager.FILTER_SELF then
			sSelf = string.format("(%s%s)", sNot, EffectSyntaxManager.FILTER_SELF);
		elseif sWord ~= "" then
			table.insert((sNot ~= "") and tExcept or tOnly, isFilterWord(sWord, sTag) and sWord or EffectSyntaxManager.quoteName(sWord));
		end
	end
	return tOnly, tExcept, sSelf;
end

local function buildGroup(tOnly, tExcept)
	local tFilters = {};
	for _,s in ipairs(tOnly) do
		table.insert(tFilters, s);
	end
	for _,s in ipairs(tExcept) do
		table.insert(tFilters, "!" .. s);
	end
	return (#tFilters > 0) and string.format("(%s)", table.concat(tFilters, ",")) or "";
end

local function withoutAttributes(tFilters)
	local tResult = {};
	for _,s in ipairs(tFilters) do
		if not StringManager.contains(EffectSyntaxManager.ATTRIBUTE_WORDS, s:lower()) then
			table.insert(tResult, s);
		end
	end
	return tResult;
end

-- An attack did not count as its attribute.
local function getCheckGroups(tOnly, tExcept)
	local bOnly, bExcept = hasWord(tOnly, EffectSyntaxManager.ATTRIBUTE_WORDS), hasWord(tExcept, EffectSyntaxManager.ATTRIBUTE_WORDS);
	if hasWord(tExcept, { "attack" }) or not (bOnly or bExcept) then
		return { buildGroup(tOnly, tExcept) };
	end
	local tOnlyAttacks = withoutAttributes(tOnly);
	if not bExcept and hasWord(tOnly, { "attack" }) then
		return { buildGroup(tOnly, tExcept) };
	elseif bOnly and not (hasName(tOnlyAttacks) or hasWord(tOnlyAttacks, EffectSyntaxManager.ATTACK_WORDS)) then
		table.insert(tExcept, "attack");
		return { buildGroup(tOnly, tExcept) };
	end
	return { buildGroup(tOnly, tExcept) .. "(!attack)", buildGroup(tOnlyAttacks, withoutAttributes(tExcept)) .. "(attack)" };
end

local function splitCondition(sPart)
	local sBefore, sCondition = sPart:match("^(.-)%s+(IFT?%s+.+)$");
	if sBefore then
		return sBefore, " " .. sCondition;
	end
	return sPart, "";
end

local function convertFilters(sPart)
	local sTag = EffectSyntaxManager.readPart(sPart).sTag;
	if not sTag or EffectSyntaxManager.isActionTag(sTag) then
		return nil;
	end
	local sBefore, sCondition = splitCondition(sPart);
	local sBody = sBefore:match("^[^:%(]+:%s*(.*)$");
	if not sBody then
		return nil;
	end

	local sAmount, sFilters, sRound = "", sBody, "";
	if sTag ~= EffectManagerGURPS4e.TAG_IMMUNE then
		if EffectManagerGURPS4e.getTagRules(sTag).bMultiply then
			sBody = sBody:gsub("%s*%[%s*(%a+)%s*%]", function(sWord)
				if EffectAmountManager.isRoundingTag("[" .. sWord .. "]") then
					sRound = string.format(" [%s]", sWord);
					return "";
				end
			end);
		end
		sAmount, sFilters = splitAmount(sBody, sTag);
		sAmount = ": " .. sAmount .. sRound;
	end

	if sFilters:find("[", 1, true) then
		return nil;
	end
	local tOnly, tExcept, sSelf = readFilters(sFilters, sTag);
	if (#tOnly == 0) and (#tExcept == 0) and (sSelf == "") then
		return nil;
	end
	local tGroups = (sTag == EffectManagerGURPS4e.TAG_CHECK) and getCheckGroups(tOnly, tExcept) or { buildGroup(tOnly, tExcept) };
	local tParts = {};
	for _,sGroup in ipairs(tGroups) do
		table.insert(tParts, sTag .. sGroup .. sSelf .. sAmount .. sCondition);
	end
	return table.concat(tParts, "; ");
end

--
-- Converting saved text
--

local function hasMistake(sLabel)
	for _,sPart in ipairs(EffectManager.parseEffect(sLabel)) do
		if EffectManager.parseEffectCompSimple(sPart).sError then
			return true;
		end
	end
	return false;
end

local function convertPart(sPart)
	local sNew = convertRemovedTag(sPart) or convertFilters(sPart);
	return (sNew and not hasMistake(sNew)) and sNew or sPart;
end

function convertEffect(sLabel)
	local sBuiltIn = getBuiltInLabel(sLabel);
	if sBuiltIn then
		return sBuiltIn;
	end
	local tParts, bChanged = {}, false;
	for _,sPart in ipairs(EffectManager.parseEffect(sLabel)) do
		local sNew = convertPart(sPart);
		bChanged = bChanged or (sNew ~= sPart);
		table.insert(tParts, sNew);
	end
	local sNew = bChanged and EffectManager.rebuildParsedEffect(tParts) or sLabel;
	return getBuiltInLabel(sNew) or sNew;
end

local _tHealPools = { ["hp"] = "hp", ["fp"] = "fp", ["fat"] = "fp" };

function convertHeal(sText)
	if (StringManager.trim(sText) == "") or ActionPool.readStep(ActionPool.TYPE_GAIN, sText) then
		return sText;
	end
	local sPool, tAmount = "hp", {};
	for _,sWord in ipairs(StringManager.split(sText, " ", true)) do
		if _tHealPools[sWord:lower()] then
			sPool = _tHealPools[sWord:lower()];
		else
			table.insert(tAmount, sWord);
		end
	end
	local sNew = string.format("%s %s", table.concat(tAmount), sPool);
	return ActionPool.readStep(ActionPool.TYPE_GAIN, sNew) and sNew or sText;
end
