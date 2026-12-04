-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Reads damage as it is written on a weapon: "2d+1(2) cut", "6dx2(0.5) pi++ [2d]".

local _tDivisorDisplay = {
	["(1/5)"] = "(0.2)",
	["(0.2)"] = "(0.2)",
	["(1/2)"] = "(0.5)",
	["(0.5)"] = "(0.5)",
	["(1)"] = "(1)",
	["(2)"] = "(2)",
	["(3)"] = "(3)",
	["(5)"] = "(5)",
	["(10)"] = "(10)",
	["(100)"] = "(100)",
	["(inf)"] = "(∞)",
	["(inf.)"] = "(∞)",
	["(∞)"] = "(∞)",
};

local _tDivisorValue = {
	["(1/5)"] = 0.2,
	["(0.2)"] = 0.2,
	["(1/2)"] = 0.5,
	["(0.5)"] = 0.5,
	["(1)"] = 1,
	["(2)"] = 2,
	["(3)"] = 3,
	["(5)"] = 5,
	["(10)"] = 10,
	["(100)"] = 100,
	["(inf)"] = 0,
	["(inf.)"] = 0,
	["(∞)"] = 0,
};

-- Built from DataCommon on first use.
local _tTypeSet, _tTypesLongestFirst, _tDivisorSet;

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""));
end

local function loadTables()
	if _tTypeSet then
		return;
	end
	_tTypeSet, _tTypesLongestFirst, _tDivisorSet = {}, {}, {};
	for _, s in ipairs(DataCommon.aDamageTypeData) do
		local sType = trim(s);
		_tTypeSet[sType] = true;
		table.insert(_tTypesLongestFirst, sType);
	end
	table.sort(_tTypesLongestFirst, function(a, b)
		if #a == #b then
			return a > b;
		end
		return #a > #b;
	end);
	for _, s in ipairs(DataCommon.aArmorDivisorData) do
		_tDivisorSet[trim(s)] = true;
	end
end

-- Pasted text: Unicode signs become ASCII, separators become spaces, other symbols are dropped.
local function normalizeInput(s)
	s = s:gsub("×", "x");
	for _, sDash in ipairs({ "–", "—", "−" }) do
		s = s:gsub(sDash, "-");
	end
	s = s:gsub("[,&;]", " ");
	s = s:gsub("[^%a%d%s%(%)%[%]%+%-%./xX%*∞]", "");
	return trim((s:gsub("%s+", " ")));
end

-- "2d * 3" and "2d X 3" become "2dx3".
local function normalizeMultipliers(s)
	for _, sTimes in ipairs({ "%*", "[xX]" }) do
		s = s:gsub("(%d[dD])%s*" .. sTimes .. "%s*(%d+)", "%1x%2");
		s = s:gsub("(%a+)%s*" .. sTimes .. "%s*(%d+)", "%1x%2");
		s = s:gsub("(%b())%s*" .. sTimes .. "%s*(%d+)", "%1x%2");
	end
	return s;
end

-- Fragmentation is the first "[...]". Returns the rest, then what was inside.
local function takeFragmentation(s)
	local nStart, nEnd = s:find("%b[]");
	if not nStart then
		return s, "";
	end
	return trim(s:sub(1, nStart - 1) .. s:sub(nEnd + 1)), trim(s:sub(nStart + 1, nEnd - 1));
end

-- The armor divisor is the last "(...)" that is one. Returns the rest, its value and how it is shown.
local function takeArmorDivisor(s)
	local nStart, nEnd;
	local nFrom = 1;
	while true do
		local nTokenStart, nTokenEnd = s:find("%b()", nFrom);
		if not nTokenStart then
			break;
		end
		if _tDivisorSet[s:sub(nTokenStart, nTokenEnd)] then
			nStart, nEnd = nTokenStart, nTokenEnd;
		end
		nFrom = nTokenEnd + 1;
	end
	if not nStart then
		return s, nil, nil;
	end
	local sToken = s:sub(nStart, nEnd);
	return trim(s:sub(1, nStart - 1) .. " " .. s:sub(nEnd + 1)), _tDivisorValue[sToken], _tDivisorDisplay[sToken];
end

-- "2dpi++" is damage "2d" of type "pi++".
local function splitCompactToken(sToken)
	for _, sType in ipairs(_tTypesLongestFirst) do
		if (#sToken > #sType) and (sToken:sub(-#sType) == sType) then
			return sToken:sub(1, #sToken - #sType), sType;
		end
	end
end

-- The damage ends at the first damage type. After it, anything that is not a type is dropped ("linked").
local function splitDamageAndTypes(s)
	local tDamage, tTypes = {}, {};
	for sToken in s:gmatch("%S+") do
		local sPrefix, sType;
		if _tTypeSet[sToken] then
			sType = sToken;
		else
			sPrefix, sType = splitCompactToken(sToken);
		end
		if sType then
			if sPrefix and (#tTypes == 0) then
				table.insert(tDamage, sPrefix);
			end
			table.insert(tTypes, sType);
		elseif #tTypes == 0 then
			table.insert(tDamage, sToken);
		end
	end
	return table.concat(tDamage, " "), table.concat(tTypes, " ");
end

-- "2d+2 x3" becomes "(2d+2)x3".
local function tidyMultiplier(sDamage)
	sDamage = trim(sDamage);
	sDamage = sDamage:gsub("(%b())%s+x(%d+)", "%1x%2");
	sDamage = sDamage:gsub("([%a%d%+%-]+)%s+x(%d+)", "%1x%2");

	local sBase, sTimes = sDamage:match("^(.-)x(%d+)$");
	if sBase then
		sBase = trim(sBase);
		if sBase:find("[%+%-]") and not sBase:match("^%b()$") then
			sDamage = "(" .. sBase .. ")x" .. sTimes;
		end
	end
	return sDamage;
end

-- Returns the damage in standard form, and its parts: sDamage, nDivisor, sFragmentation, sDamageType.
-- Reads only the first comma-separated part (see splitDamageParts).
function parseDamageString(s)
	if not s or s:match("^%s*$") then
		return "", { sDamage = "", sFragmentation = "", sDamageType = "" };
	end
	loadTables();

	local sFragmentation, nDivisor, sDivisor;
	s = normalizeMultipliers(normalizeInput(s:match("^([^,]*)") or s));
	s, sFragmentation = takeFragmentation(s);
	s, nDivisor, sDivisor = takeArmorDivisor(s);
	local sDamage, sDamageType = splitDamageAndTypes(s);
	sDamage = tidyMultiplier(sDamage);

	local sResult = sDamage;
	if sDivisor and (sDivisor ~= "(1)") then
		sResult = sResult .. sDivisor;
	end
	if sFragmentation ~= "" then
		sResult = sResult .. " [" .. sFragmentation .. "]";
	end
	if sDamageType ~= "" then
		sResult = sResult .. " " .. sDamageType;
	end

	return trim(sResult), {
		sDamage = sDamage,
		nDivisor = nDivisor,
		sFragmentation = sFragmentation,
		sDamageType = sDamageType,
	};
end

-- Commas inside brackets don't split.
function splitDamageParts(sDamage)
	local tParts = {};
	local nDepth = 0;
	local sPart = "";
	for sChar in (sDamage or ""):gmatch(".") do
		if (sChar == "(") or (sChar == "[") then
			nDepth = nDepth + 1;
		elseif (sChar == ")") or (sChar == "]") then
			nDepth = math.max(0, nDepth - 1);
		end
		if (sChar == ",") and (nDepth == 0) then
			table.insert(tParts, sPart);
			sPart = "";
		else
			sPart = sPart .. sChar;
		end
	end
	table.insert(tParts, sPart);

	local tResult = {};
	for _, s in ipairs(tParts) do
		s = StringManager.trim(s);
		if s ~= "" then
			table.insert(tResult, s);
		end
	end
	return tResult;
end

function decodeDamageRoll(s)
	if type(s) ~= "string" then
		return nil, nil, nil;
	end

	local line = s:match("^(.-):%s*%[%s*[%+%-]?%d+%s*%]%s*$") or s;

	local core, damage = line:match("^(.-):%s*(.-)%s*$");
	if not core or not damage then return nil, nil, nil end

	local function matchDamageTag(text, prefix)
		return text:match(prefix .. "%[HALF%s+DAMAGE[%]%}]%s*(.*)$")
			or text:match(prefix .. "%[DAMAGE[%]%}]%s*(.*)$");
	end

	local name, afterDamage = core:match("^(.-)%s*,%s*(.*)$");
	if afterDamage then
		afterDamage = matchDamageTag(afterDamage, "^");
	end

	if not afterDamage then
		name = "";
		afterDamage = matchDamageTag(core, "^");
		if not afterDamage then return nil, nil, nil end
	end

	local mode = afterDamage:match("^%[.-%]%s*(.-)%s*$") or afterDamage:match("^(.-)%s*$") or "";

	return name, mode, damage;
end
