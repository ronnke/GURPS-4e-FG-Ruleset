--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

--
-- Damage notation
--

local _tDamageTypes = {
	imp = "ct_damage_type_imp", cut = "ct_damage_type_cut", cr = "ct_damage_type_cr",
	burn = "ct_damage_type_burn", cor = "ct_damage_type_cor", pi = "ct_damage_type_pi",
	["pi-"] = "ct_damage_type_pi_small", ["pi+"] = "ct_damage_type_pi_large", ["pi++"] = "ct_damage_type_pi_huge",
	fat = "ct_damage_type_fat", aff = "ct_damage_type_aff", tox = "ct_damage_type_tox",
	con = "ct_damage_type_con", rad = "ct_damage_type_rad",
};

function getTypeLabel(sType)
	return _tDamageTypes[sType] and Interface.getString(_tDamageTypes[sType]) or sType;
end

local _tTypesLongestFirst, _tWordPatterns;

local function loadTables()
	if _tTypesLongestFirst then
		return;
	end
	_tTypesLongestFirst, _tWordPatterns = {}, {};
	for _,sType in ipairs(DataCommon.aDamageTypeData) do
		table.insert(_tTypesLongestFirst, sType);
	end
	table.sort(_tTypesLongestFirst, function(a, b) return #a > #b; end);
	for sWord,sType in pairs(DataCommon.tDamageWords) do
		local sAnyCase = sWord:gsub("%a", function(sLetter) return "[" .. sLetter:upper() .. sLetter .. "]"; end);
		table.insert(_tWordPatterns, { sPattern = sAnyCase .. "%f[%A]", sType = sType });
	end
	table.sort(_tWordPatterns, function(a, b) return #a.sPattern > #b.sPattern; end);
end

local function normalizeSymbols(s)
	return (StringManagerGURPS4e.normalizeMinus(s):gsub("×", "x"));
end

local function normalizeInput(s)
	s = normalizeSymbols(s):gsub("[,&;]", " "):gsub("/(%a)", " %1");
	s = s:gsub("[^%a%d%s%(%)%[%]%+%-%./xX%*∞]", "");
	return StringManager.strip(s);
end

local function normalizeMultipliers(s)
	return (s:gsub("([%w%)])%s*[xX%*]%s*(%d)", "%1x%2"));
end

-- Reads "2d cutting", "2d cut*" and "2d cut." as "2d cut"
local function shortenDamageWords(s)
	for _,tWord in ipairs(_tWordPatterns) do
		s = s:gsub(tWord.sPattern, tWord.sType);
	end
	return (s:gsub("(%a[%+%-]*)[%.%*]+%f[^%w%.%*]", "%1"));
end

local function takeOwnTypes(s)
	local tOwnTypes = {};
	s = s:gsub('"([^"]*)"', function(sOwnType)
		sOwnType = StringManager.trim(sOwnType);
		if sOwnType ~= "" then
			table.insert(tOwnTypes, string.format('"%s"', sOwnType:lower()));
		end
		return " ";
	end);
	return s, tOwnTypes;
end

local function takeFragmentation(s)
	local nStart, nEnd = s:find("%b[]");
	if not nStart then
		return s, "";
	end
	return StringManager.trim(s:sub(1, nStart - 1) .. s:sub(nEnd + 1)), StringManager.trim(s:sub(nStart + 1, nEnd - 1));
end

function getArmorDivisor(sBracket)
	local nDivisor = tonumber(sBracket:match("^%(([%d%.]+)%)$")) or 0;
	return (nDivisor > 0) and nDivisor or DataCommon.tArmorDivisors[sBracket:lower()];
end

local function takeArmorDivisor(s)
	local nStart, nEnd = s:find("%b()");
	while nStart do
		local nDivisor = DamageManager.getArmorDivisor(s:sub(nStart, nEnd));
		if nDivisor then
			local sDisplay = (nDivisor == 0) and "(∞)" or string.format("(%g)", nDivisor);
			return StringManager.trim(s:sub(1, nStart - 1) .. " " .. s:sub(nEnd + 1)), nDivisor, sDisplay;
		end
		nStart, nEnd = s:find("%b()", nEnd + 1);
	end
	return s, nil, nil;
end

-- Separates "2d+1cut" into "2d+1" and its types
local function splitCompactToken(sToken)
	for _,sType in ipairs(_tTypesLongestFirst) do
		if sToken:sub(-#sType):lower() == sType then
			local sPrefix, tTypes = splitCompactToken(sToken:sub(1, -#sType - 1));
			table.insert(tTypes, sType);
			return sPrefix, tTypes;
		end
	end
	return sToken, {};
end

-- Leaves "+2" of "sw+2"
local function removeDamageBase(s)
	return DamageManager.getDamageBase(s) and s:gsub("^%a-([xX]?%f[%A])", "%1") or s;
end

local function isDiceText(s)
	local sFormula = DiceManagerGURPS4e.normalizeDice(removeDamageBase((s:gsub("^%(", ""))));
	return (sFormula == "") or (not sFormula:find("%w%(") and DiceManager.isDiceMathString(sFormula));
end

local function splitDamageAndTypes(s)
	-- A word or bracket right after a number is not part of it
	s = s:gsub("(%d)([^dDxX%A]%a)", "%1 %2"):gsub("(%w)%(", "%1 (");
	local sDamage, tTypes, tUnread = "", {}, {};
	for sToken in s:gmatch("%S+") do
		local bDamage = (#tTypes + #tUnread == 0);
		local sPrefix, tTokenTypes = splitCompactToken(sToken);
		if not isDiceText(bDamage and (sDamage .. sPrefix) or sPrefix) then
			table.insert(tUnread, sToken);
		else
			if bDamage then
				sDamage = sDamage .. sPrefix .. " ";
			elseif sPrefix ~= "" then
				table.insert(tUnread, sPrefix);
			end
			for _,sType in ipairs(tTokenTypes) do
				table.insert(tTypes, sType);
			end
		end
	end

	-- Adds may also follow the types, as in "2d cut +2"
	local sUnread = table.concat(tUnread, " ");
	local sWords, sAdds = (" " .. sUnread):match("^(.*)%s([%+%-]%s*%d+)$");
	if sAdds and sDamage:find("%S") then
		sDamage, sUnread = sDamage .. sAdds, StringManager.trim(sWords);
	end
	return sDamage, tTypes, (sUnread ~= "") and sUnread or nil;
end

local function tidyMultiplier(sDamage)
	-- "2d + poison" leaves an operator behind
	sDamage = normalizeMultipliers(StringManager.strip(sDamage)):gsub("[%s%+%-xX%*/]+$", "");

	local sBase, sTimes = sDamage:match("^(.-)(x%d.*)$");
	if sBase then
		sBase = StringManager.trim(sBase);
		if sBase:find("[%+%-]") and not sBase:match("^%b()$") then
			sDamage = "(" .. sBase .. ")" .. sTimes;
		end
	end
	return sDamage;
end

function limitDamage(nTotal, sDamageType)
	if (nTotal <= 0) and StringManagerGURPS4e.containsAny({ "cr" }, sDamageType or "") then
		-- An incendiary hit still has its burning point (B433)
		local bIncendiary = StringManagerGURPS4e.containsAny({ "inc" }, sDamageType);
		return 0, not bIncendiary and Interface.getString("damage_result_none") or nil;
	elseif nTotal < 1 then
		return 1, Interface.getString("damage_result_minimum");
	end
	return nTotal, nil;
end

function parseDamageString(s)
	if not s or s:match("^%s*$") then
		return "", { sDamage = "", sFragmentation = "", sDamageType = "" };
	end
	loadTables();

	local sFragmentation, nDivisor, sDivisor, tOwnTypes;
	s, tOwnTypes = takeOwnTypes(s);
	s = shortenDamageWords(normalizeMultipliers(normalizeInput(s:match("^([^,]*)") or s)));
	s, sFragmentation = takeFragmentation(s);
	s, nDivisor, sDivisor = takeArmorDivisor(s);
	local sDamage, tTypes, sUnread = splitDamageAndTypes(s);
	sDamage = tidyMultiplier(sDamage);
	for _,sOwnType in ipairs(tOwnTypes) do
		table.insert(tTypes, sOwnType);
	end
	local sDamageType = table.concat(tTypes, " ");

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

	return StringManager.trim(sResult), {
		sDamage = sDamage,
		nDivisor = nDivisor,
		sFragmentation = sFragmentation,
		sDamageType = sDamageType,
		sUnread = sUnread,
	};
end

local function startsDamagePart(s)
	s = s:gsub('"[^"]*"', "");
	return (s:find("%d") ~= nil) or (DamageManager.getDamageBase(s) ~= nil);
end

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
	for _,s in ipairs(tParts) do
		s = StringManager.trim(s);
		if (#tResult > 0) and (s ~= "") and not startsDamagePart(s) then
			tResult[#tResult] = tResult[#tResult] .. " " .. s;
		elseif s ~= "" then
			table.insert(tResult, s);
		end
	end
	return tResult;
end

--
-- Damage rolls in chat
--

local function matchDamageTag(sText)
	return sText:match("^%[HALF%s+DAMAGE[%]%}]%s*(.*)$") or sText:match("^%[DAMAGE[%]%}]%s*(.*)$");
end

function decodeDamageRoll(sDesc)
	if type(sDesc) ~= "string" then
		return nil, nil, nil;
	end

	local sHeader, sBody = sDesc:match("^([^\r\n]+)[\r\n]+(.*)$");
	local nTag = sHeader and (sHeader:find("[DAMAGE]", 1, true) or sHeader:find("[HALF DAMAGE]", 1, true));
	if nTag then
		local sTarget = StringManager.trim(sHeader:sub(1, nTag - 1):gsub(",%s*$", ""));
		for sLine in sBody:gmatch("[^\r\n]+") do
			sLine = StringManager.trim(sLine);
			if sLine:sub(1, 1) ~= "[" then
				local sLabel, sDamage = sLine:match("^([^:]+):%s*(.+)$");
				if sLabel then
					sDamage = sDamage:gsub("%s*:%s*%[%s*[%+%-]?%d+%s*%]%s*$", "");
					return sTarget, StringManager.trim(sLabel), sDamage;
				end
			end
		end
	end

	local sLine = sDesc:match("^(.-):%s*%[%s*[%+%-]?%d+%s*%]%s*$") or sDesc;
	local sCore, sDamage = sLine:match("^(.-):%s*(.-)%s*$");
	if not sCore or not sDamage then
		return nil, nil, nil;
	end

	local sName, sAfterTag = sCore:match("^(.-)%s*,%s*(.*)$");
	if sAfterTag then
		sAfterTag = matchDamageTag(sAfterTag);
	end
	if not sAfterTag then
		sName = "";
		sAfterTag = matchDamageTag(sCore);
		if not sAfterTag then
			return nil, nil, nil;
		end
	end

	local sMode = sAfterTag:match("^%[.-%]%s*(.-)%s*$") or sAfterTag:match("^(.-)%s*$") or "";
	return sName, sMode, sDamage;
end

--
-- Basic damage by ST (B16)
--

local _tThrust = {
	[1] = "1d-6",
	[2] = "1d-6",
	[3] = "1d-5",
	[4] = "1d-5",
	[5] = "1d-4",
	[6] = "1d-4",
	[7] = "1d-3",
	[8] = "1d-3",
	[9] = "1d-2",
	[10] = "1d-2",
	[11] = "1d-1",
	[12] = "1d-1",
	[13] = "1d",
	[14] = "1d",
	[15] = "1d+1",
	[16] = "1d+1",
	[17] = "1d+2",
	[18] = "1d+2",
	[19] = "2d-1",
	[20] = "2d-1",
	[21] = "2d",
	[22] = "2d",
	[23] = "2d+1",
	[24] = "2d+1",
	[25] = "2d+2",
	[26] = "2d+2",
	[27] = "3d-1",
	[28] = "3d-1",
	[29] = "3d",
	[30] = "3d",
	[31] = "3d+1",
	[32] = "3d+1",
	[33] = "3d+2",
	[34] = "3d+2",
	[35] = "4d-1",
	[36] = "4d-1",
	[37] = "4d",
	[38] = "4d",
	[39] = "4d+1",
	[40] = "4d+1",
	[45] = "5d",
	[50] = "5d+2",
	[55] = "6d",
	[60] = "7d-1",
	[65] = "7d+1",
	[70] = "8d",
	[75] = "8d+2",
	[80] = "9d",
	[85] = "9d+2",
	[90] = "10d",
	[95] = "10d+2",
	[100] = "11d",
};

local _tSwing = {
	[1] = "1d-5",
	[2] = "1d-5",
	[3] = "1d-4",
	[4] = "1d-4",
	[5] = "1d-3",
	[6] = "1d-3",
	[7] = "1d-2",
	[8] = "1d-2",
	[9] = "1d-1",
	[10] = "1d",
	[11] = "1d+1",
	[12] = "1d+2",
	[13] = "2d-1",
	[14] = "2d",
	[15] = "2d+1",
	[16] = "2d+2",
	[17] = "3d-1",
	[18] = "3d",
	[19] = "3d+1",
	[20] = "3d+2",
	[21] = "4d-1",
	[22] = "4d",
	[23] = "4d+1",
	[24] = "4d+2",
	[25] = "5d-1",
	[26] = "5d",
	[27] = "5d+1",
	[28] = "5d+1",
	[29] = "5d+2",
	[30] = "5d+2",
	[31] = "6d-1",
	[32] = "6d-1",
	[33] = "6d",
	[34] = "6d",
	[35] = "6d+1",
	[36] = "6d+1",
	[37] = "6d+2",
	[38] = "6d+2",
	[39] = "7d-1",
	[40] = "7d-1",
	[45] = "7d+1",
	[50] = "8d-1",
	[55] = "8d+1",
	[60] = "9d",
	[65] = "9d+2",
	[70] = "10d",
	[75] = "10d+2",
	[80] = "11d",
	[85] = "11d+2",
	[90] = "12d",
	[95] = "12d+2",
	[100] = "13d",
};

local function lookupBasicDamage(tDamage, vST)
	local nST = tonumber(vST);
	if not nST then
		return "";
	end
	nST = math.max(1, math.floor(nST));

	if nST > 100 then
		local sDice, sAdds = tDamage[100]:match("^(%d+)d(.*)$");
		return tostring(tonumber(sDice) + math.floor((nST - 100) / 10)) .. "d" .. sAdds;
	end

	while not tDamage[nST] do
		nST = nST - 1;
	end
	return tDamage[nST];
end

function getThrust(nST)
	return lookupBasicDamage(_tThrust, nST);
end

function getSwing(nST)
	return lookupBasicDamage(_tSwing, nST);
end

--
-- Damage based on thrust or swing
--

function getDamageBase(sDamage)
	local s = StringManager.trim(sDamage or ""):lower();
	if s:match("^thr") then
		return "thr";
	elseif s:match("^sw") then
		return "sw";
	end
	return nil;
end

local _sTermPattern = "^([%+%-]?%d*%.?%d+)([dD]?)6?(.*)$";

local function addToBasicDamage(sBasic, sDamage)
	local _, tBasic = DamageManager.parseDamageString(sBasic);
	local sText, tDamage = DamageManager.parseDamageString(sDamage);
	local sAdds = removeDamageBase((tDamage.sDamage:gsub("[%s%(%)]", ""))):gsub("^%d", "+%0");

	local nDice, nAdds = 0, 0;
	local sTerms = tBasic.sDamage:gsub("%s+", "") .. sAdds;
	local sNumber, sDie, sNext = sTerms:match(_sTermPattern);
	while sNumber and not sNext:match("^%d") do
		if sDie == "" then
			nAdds = nAdds + tonumber(sNumber);
		else
			nDice = nDice + tonumber(sNumber);
		end
		sTerms = sNext;
		sNumber, sDie, sNext = sTerms:match(_sTermPattern);
	end

	local sRolled = nDice .. "d";
	if nAdds ~= 0 then
		sRolled = sRolled .. string.format("%+g", nAdds);
		if sTerms:match("^[x/]") then
			sRolled = "(" .. sRolled .. ")";
		end
	end
	local sRest = sText:sub(#tDamage.sDamage + 1) .. (tDamage.sUnread and (" " .. tDamage.sUnread) or "");
	return sRolled .. sTerms .. sRest;
end

function resolveBasicDamage(sDamage, sThrust, sSwing)
	local sBase = DamageManager.getDamageBase(sDamage);
	if sBase == "thr" then
		return addToBasicDamage(sThrust, sDamage);
	elseif sBase == "sw" then
		return addToBasicDamage(sSwing, sDamage);
	end
	return sDamage or "";
end
