--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

--
-- Amounts: dice, multipliers, set values and rounding
--

local function expandDice(s)
	return (s:gsub("%f[%w](%d*)[dD]%f[^%w]", "%1d6"));
end

function normalizeEffectDice(s)
	local sHead, sDice, sTail = (s or ""):match("^(%s*@?%w+:%s*)([%.%w%+%-]+)(.*)$");
	if not sDice or not sDice:match("[dD]") then
		return s;
	end
	local sNew = expandDice(sDice);
	if (sNew == sDice) or not DiceManager.isDiceString(sNew) then
		return s;
	end
	return sHead .. sNew .. sTail;
end

local function isNumber(s)
	return (s:find("%d") ~= nil) and DiceManager.isDiceString(expandDice(s));
end

local function joinNumbers(s)
	local sHead, sTotal, sRest = s:match("^(%s*@?%w+:%s*)(%S+)%s*(.*)$");
	if not sHead or not isNumber(sTotal) then
		return s;
	end
	local sNext = sRest:match("^%S+");
	while sNext and isNumber(sNext) do
		sTotal = sTotal .. (sNext:match("^[%+%-]") and "" or "+") .. sNext;
		sRest = StringManager.trim(sRest:sub(#sNext + 1));
		sNext = sRest:match("^%S+");
	end
	return StringManager.trim(sHead .. sTotal .. " " .. sRest);
end

local AMOUNT_DISABLED = "disabled";
local _tRoundingWords = { ["up"] = "up", ["down"] = "down", ["nearest"] = "nearest" };
local _tRoundingOrder = { "up", "nearest", "down" };

function isRoundingTag(sTag)
	return _tRoundingWords[StringManager.trim(tostring(sTag or ""):sub(2, -2)):lower()] ~= nil;
end

local function readPerDice(s)
	local tPerDice, bPerDie = {}, false;
	for _,sAmount in ipairs(StringManager.splitByPattern(s:lower(), "%s+or%s+", true)) do
		local sNumber, sPer = sAmount:match("^([%+%-]?%d+)%s*(.*)$");
		local nPer = sPer and (sPer:match("^per%s+die$") and 1 or tonumber(sPer:match("^per%s+(%d+)%s+dice$")));
		if not sNumber or ((sPer ~= "") and ((nPer or 0) == 0)) then
			return nil;
		end
		table.insert(tPerDice, { nAmount = tonumber(sNumber), nPer = nPer });
		bPerDie = bPerDie or (nPer ~= nil);
	end
	return bPerDie and tPerDice or nil;
end

function getPerDiceAmount(tCompData, nDice)
	local nBest = nil;
	for _,tAmount in ipairs(tCompData.tPerDice or {}) do
		local nSteps = tAmount.nPer and EffectAmountManager.roundValue(nDice / tAmount.nPer, tCompData.sRound) or 1;
		nBest = math.max(nBest or -math.huge, tAmount.nAmount * nSteps);
	end
	return nBest or 0;
end

local function splitEffectAmount(s)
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

	tAmount.tPerDice = tRules.bPerDie and readPerDice(sBody) or nil;
	if tAmount.tPerDice then
		return sTag .. ":", tAmount;
	end

	local sWord, sAfter = sBody:match("^(%a+)(.*)$");
	if tRules.bDisable and sWord and (sWord:lower() == AMOUNT_DISABLED) and ((sAfter == "") or sAfter:match("^[%s,]")) then
		tAmount.bDisabled = true;
		tAmount.sExtra = sAfter:gsub("^[%s,]+", "");
		return sTag .. ":", tAmount;
	end

	local sOp, sNumber, sRest = sBody:match("^([xX%*/])%s*(%d*%.?%d+)(.*)$");
	local nValue = tonumber(sNumber or "") or 0;
	if sOp and (nValue > 0) and ((sRest == "") or sRest:match("^[%s,]")) then
		tAmount.sMultOp = (sOp == "/") and "/" or "x";
		tAmount.nMultValue = nValue;
		tAmount.nMult = (sOp == "/") and (1 / nValue) or nValue;
		tAmount.sExtra = sRest:gsub("^[%s,]+", "");
		return sTag .. ":", tAmount;
	end
	return sTag .. ": " .. sBody, tAmount;
end

function parseEffectCompSimple(s, fnParse)
	if not s then
		return fnParse(s);
	end
	local tPart = EffectSyntaxManager.readPart(s);
	local sText = StringManager.trim(s);
	local sParse, tAmount = splitEffectAmount(tPart.sText);
	local tCompData = fnParse(EffectAmountManager.normalizeEffectDice(joinNumbers(sParse)));
	tCompData.original = tPart.bInstruction and tPart.sText or sText;
	tCompData.bKeepText = (tPart.sText ~= sText) or ((tAmount ~= nil) and (next(tAmount) ~= nil)) or nil;
	for k,v in pairs(tAmount or {}) do
		tCompData[k] = v;
	end
	return EffectSyntaxManager.completePart(tPart, tCompData, fnParse);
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

function getScoreNames(sField)
	local tNames = {};
	for sName,sScoreField in pairs(_tScoreFields) do
		if sScoreField == sField then
			table.insert(tNames, sName);
		end
	end
	if sField == "attributes.basicmove" then
		table.insert(tNames, "basic move");
	end
	return tNames;
end

function hasScoreName(tCompData, tNames)
	local sSet = (tCompData.sSet or ""):lower();
	for _,sName in ipairs(tNames) do
		if (sName ~= "") and sSet:find(sName, 1, true) then
			return true;
		end
	end
	return false;
end

function getSetActor(sTag, rActor, rTarget)
	if (sTag or ""):sub(1, 1) == "@" then
		return rTarget;
	end
	return rActor;
end

local function getBasicMove(nodeActor)
	return StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, "attributes.basicmove", ""))
		or StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, "basemove", ""));
end

local function getScoreValues(rActor, sOnly)
	local nodeActor = rActor and ActorManager.getCreatureNode(rActor);
	if not nodeActor then
		return {}, {};
	end

	local sOnlyField = _tScoreFields[sOnly];
	if sOnlyField then
		local nValue = StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, sOnlyField, 0), 0);
		return { [sOnly] = nValue }, { sOnly };
	end
	local nBasicMove = getBasicMove(nodeActor);
	if sOnly == "basic move" and nBasicMove then
		return { [sOnly] = nBasicMove }, { sOnly };
	end

	local tValues, tNames = {}, {};
	for _,sList in ipairs(_tAbilityLists) do
		for _,nodeAbility in ipairs(DB.getChildList(nodeActor, sList)) do
			local sName = StringManager.trim(DB.getValue(nodeAbility, "name", "")):lower();
			local nLevel = StringManagerGURPS4e.toNumber(DB.getValue(nodeAbility, "level", 0));
			if (sName ~= "") and nLevel and (not tValues[sName] or (nLevel > tValues[sName])) then
				tValues[sName] = nLevel;
			end
		end
	end
	local tFields = {};
	for sName,sField in pairs(_tScoreFields) do
		tFields[sField] = tFields[sField] or StringManagerGURPS4e.toNumber(DB.getValue(nodeActor, sField, 0), 0);
		tValues[sName] = tFields[sField];
	end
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

local _tUnreadSigns = { "=", "÷", "¼", "½", "¾" };

local function isUnreadFormula(sFormula)
	for _,sSign in ipairs(_tUnreadSigns) do
		if sFormula:find(sSign, 1, true) then
			return true;
		end
	end
	for sDivisor in sFormula:gmatch("/%s*([%d%.]+)") do
		if tonumber(sDivisor) == 0 then
			return true;
		end
	end
	for sWord in sFormula:gmatch("%f[%w]%d+(%a+)") do
		if _tScoreFields[sWord:lower()] then
			return true;
		end
	end
	return ("(" .. sFormula .. ")"):find("[%+%-%*/%(]%s*[%*/%)]") ~= nil;
end

-- An unknown name can be an ability on some sheet, so only a formula that no sheet could complete is a mistake
function getSetValueError(sText)
	local sPlain = sText:gsub('"[^"]*"', function(sQuoted)
		return "1" .. string.rep(" ", #sQuoted - 1);
	end);
	if sPlain:match('^"') or sPlain:match('[%+%-%*/%(]%s*"') then
		return "quote";
	end
	local _, nOpen = sPlain:gsub("%(", "");
	local _, nClose = sPlain:gsub("%)", "");
	if (nOpen ~= nClose) or isUnreadFormula(sPlain) then
		return "amount";
	end

	local tValues, tNames = { ["basic move"] = 1 }, { "basic move" };
	for sName in pairs(_tScoreFields) do
		tValues[sName] = 1;
		table.insert(tNames, sName);
	end
	local _, sRest = EffectAmountManager.evalSetValue(sPlain, tValues, tNames);
	local nRest = #sText - #(sRest or "") + 1;
	if (nRest <= #sText) and not sText:sub(1, nRest - 1):match("%a%s*$") then
		return "text", sText:sub(nRest);
	end
end

function getCompSetValue(tCompData, rActor)
	if not tCompData or not tCompData.sSet then
		return nil, nil;
	end
	local nValue, sRest = EffectAmountManager.evalSetValue(tCompData.sSet, getScoreValues(rActor));
	if not nValue or (sRest ~= "") then
		return nil, nil;
	end
	return nValue, tCompData.sSet;
end

--
-- Scores in brackets
--

local _tBracketScores = {
	["ST"] = "st", ["DX"] = "dx", ["IQ"] = "iq", ["HT"] = "ht", ["WILL"] = "will", ["PER"] = "per",
	["HP"] = "hp", ["FP"] = "fp", ["SPEED"] = "basic speed", ["MOVE"] = "basic move",
};

function hasBracketScore(s)
	for sScore in (s or ""):upper():gmatch("%[[^%]%a]*(%u+)[^%]]*%]") do
		if _tBracketScores[sScore] then
			return true;
		end
	end
	return false;
end

function getScoreBonus(rActor, sKey)
	local sName = _tBracketScores[sKey];
	if not sName then
		return 0;
	end
	local tValues = getScoreValues(rActor, sName);
	return tValues[sName] or 0;
end

function isMarginTag(sTag)
	return (sTag or ""):upper():match("^%[[^%a%]]*MO[SFV]%f[%A]") ~= nil;
end

function parseMarginTag(sTag)
	local sSign, sKey, sCap, sRest = sTag:upper():match("^%[([+-]?)(MO[SFV])(%d*)(.-)%]$");
	if not sKey then
		return;
	end
	local tMargin = { sKey = "n" .. sKey, bNegative = sSign == "-", nCap = tonumber(sCap) };
	if sRest == "" then
		return tMargin;
	end
	local sRound, sOp, sAmount = sRest:match("^(%^?)([/*])(%d+)$");
	local nAmount = tonumber(sAmount);
	if not nAmount or nAmount == math.huge or (sOp == "/" and nAmount == 0) or (sOp == "*" and sRound == "^") then
		return;
	end
	tMargin.sOp, tMargin.nAmount, tMargin.bRoundUp = sOp, nAmount, sRound == "^";
	return tMargin;
end

function getMarginValue(tMargin, tOpening)
	local nValue = tMargin and tOpening and tOpening[tMargin.sKey];
	if not nValue then
		return;
	end
	nValue = math.min(nValue, tMargin.nCap or nValue);
	if tMargin.sOp == "/" then
		nValue = (tMargin.bRoundUp and math.ceil or math.floor)(nValue / tMargin.nAmount);
	elseif tMargin.sOp == "*" then
		nValue = nValue * tMargin.nAmount;
	end
	if nValue < math.huge then
		return tMargin.bNegative and nValue > 0 and -nValue or nValue;
	end
end

function resolveRollMargins(sText, tOpening)
	if not sText:upper():find("MO[SFV]") then
		return sText;
	end
	sText = EffectSyntaxManager.normalizeEffectValues(sText);
	local sError;
	local sResolved = sText:gsub("%[[^%[%]]+%]", function(sTag)
		if sError or not EffectAmountManager.isMarginTag(sTag) then
			return;
		end
		local tMargin = EffectAmountManager.parseMarginTag(sTag);
		local nValue = EffectAmountManager.getMarginValue(tMargin, tOpening);
		if not nValue then
			sError = EffectAmountManager.getMarginError(tMargin, tOpening) or "gurps_action_margin_invalid";
			return;
		end
		return string.format("%.0f", nValue);
	end);
	if sError then
		return nil, sError;
	end
	return sResolved;
end

function getMarginError(tMargin, tValues)
	if tMargin and not (tValues and tValues[tMargin.sKey]) then
		return tMargin.sKey == "nMOV" and "gurps_action_victory_missing" or "gurps_action_margin_missing";
	end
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
		nValue = EffectAmountManager.roundValue(nValue * tAmounts.nMult, tAmounts.sMultRound);
	end
	if not bNoAdd then
		nValue = nValue + EffectAmountManager.roundValue(tAmounts.nAdd, tAmounts.sAddRound);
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
