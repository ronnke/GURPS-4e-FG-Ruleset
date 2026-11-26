-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- GURPS Utility Functions

-- Whether a 3d6 success roll of nTotal succeeds against nTarget: 3-4 always succeed, 17-18 always fail.
function isRollSuccess(nTotal, nTarget)
  return nTotal <= 4 or (nTotal <= 16 and nTotal <= nTarget);
end

function rollResult(nTotal, nTarget)
  local sResult = "";
  
  if ManagerGURPS4e.isRollSuccess(nTotal, nTarget) then
    if nTotal <= 4 then
      sResult = string.format("[ Critical Success! ] by %s", math.abs(nTotal - (nTarget < 4 and nTotal or nTarget)));
    elseif nTarget - nTotal >= 10 and nTotal <= 6 then
      sResult = string.format("[ Margin Critical! ] by %s", math.abs(nTotal - nTarget));
    else
      sResult = string.format("[ Success! ] by %s", math.abs(nTotal - nTarget));
    end
  else
    if nTotal == 18 or (nTotal == 17 and nTarget <= 15) or nTotal - nTarget >= 10 then
      sResult = string.format("[ Critical Failure! ] by %s", math.abs(nTotal - (nTarget > 18 and 18 or nTarget)));
    else
      sResult = string.format("[ Failure! ] by %s", math.abs(nTotal - (nTarget > 18 and 18 or nTarget)));
    end
  end
  
  return sResult;
end

-- Range penalty (Size and Speed/Range Table, B550) for a distance in yards: 0 to 2 yd is 0, 3 yd is -1,
-- 5 yd is -2, and so on, -6 per tenfold distance.
function getRangePenaltyYards(nYards)
  nYards = tonumber(nYards) or 0;
  if nYards <= 2 or nYards ~= nYards or nYards == math.huge then
    return 0;
  end
  local tSteps = { 2, 3, 5, 7, 10, 15 };
  local nScale = 1;
  local nFactor = 0;
  while true do
    for i, nStep in ipairs(tSteps) do
      if nYards <= nStep * nScale then
        return -((nFactor * 6) + (i - 1));
      end
    end
    nScale = nScale * 10;
    nFactor = nFactor + 1;
  end
end

-- Range penalty for a distance in map units (GameSystem.getDistanceUnitsPerGrid per grid; taken as yards).
function calcRangeMod(nRange)
  return ManagerGURPS4e.getRangePenaltyYards((tonumber(nRange) or 0) * GameSystem.getDistanceUnitsPerGrid());
end

function calcSizeModifierGridUnits(nSM)
  local nSize = 1;
  local nSizeModifier = tonumber(nSM and nSM or 0);
  
 if nSizeModifier == nil or nSizeModifier <= 0 then
    nSize = 1;
  elseif nSizeModifier == 1 then
    nSize = 2
  elseif nSizeModifier == 2 then
    nSize = 3
  elseif nSizeModifier == 3 then
    nSize = 5
  elseif nSizeModifier == 4 then
    nSize = 7
  elseif nSizeModifier == 5 then
    nSize = 10
  elseif nSizeModifier == 6 then
    nSize = 15
  elseif nSizeModifier == 7 then
    nSize = 20
  elseif nSizeModifier == 8 then
    nSize = 30
  elseif nSizeModifier == 9 then
    nSize = 50
  elseif nSizeModifier == 10 then
    nSize = 70
  else
    nSize = 100 -- Stop at 100 so the token scale doesn't become extreme
  end

  return nSize;
end

-- Yards per unit for the distance suffixes FG maps use.
local _tYardsPerUnit = {
  ["ft"] = 1/3,
  ["yd"] = 1,
  ["mi"] = 1760,
  ["m"] = 1.0936133,
  ["km"] = 1093.6133,
  ["nmi"] = 2025.37,
};

-- Range penalty for a length in the given unit ("ft", "yd", "m" and so on). Other units give 0.
function calcRangeModifier(length, unit)
  local nYardsPerUnit = _tYardsPerUnit[unit or ""];
  if not nYardsPerUnit then
    return 0;
  end
  return ManagerGURPS4e.getRangePenaltyYards((tonumber(length) or 0) * nYardsPerUnit);
end

function normalizeGURPSDice(s)
    -- Remove all whitespace and convert 'x' to '*'
    s = s:gsub("%s+", ""):gsub("x", "*")

    -- Replace shorthand 'd' not followed by a digit (e.g., 'd+1', '2d+1') with 'd6'
    s = s:gsub("(%d*)d([^%d])", function(count, tail)
        if count == "" then
            return "d6" .. tail
        else
            return count .. "d6" .. tail
        end
    end)

    -- Replace terminal 'd' (e.g., 'd', '2d') with 'd6'
    s = s:gsub("(%d*)d$", function(count)
        return (count == "" and "d6" or count .. "d6")
    end)

    return s
end

local thrustDmg = {
[1]="1d-6",
[2]="1d-6",
[3]="1d-5",
[4]="1d-5",
[5]="1d-4",
[6]="1d-4",
[7]="1d-3",
[8]="1d-3",
[9]="1d-2",
[10]="1d-2",
[11]="1d-1",
[12]="1d-1",
[13]="1d",
[14]="1d",
[15]="1d+1",
[16]="1d+1",
[17]="1d+2",
[18]="1d+2",
[19]="2d-1",
[20]="2d-1",
[21]="2d",
[22]="2d",
[23]="2d+1",
[24]="2d+1",
[25]="2d+2",
[26]="2d+2",
[27]="3d-1",
[28]="3d-1",
[29]="3d",
[30]="3d",
[31]="3d+1",
[32]="3d+1",
[33]="3d+2",
[34]="3d+2",
[35]="4d-1",
[36]="4d-1",
[37]="4d",
[38]="4d",
[39]="4d+1",
[40]="4d+1",
[45]="5d",
[50]="5d+2",
[55]="6d",
[60]="7d-1",
[65]="7d+1",
[70]="8d",
[75]="8d+2",
[80]="9d",
[85]="9d+2",
[90]="10d",
[95]="10d+2",
[100]="11d"
};

local swingDmg = {
[1]="1d-5",
[2]="1d-5",
[3]="1d-4",
[4]="1d-4",
[5]="1d-3",
[6]="1d-3",
[7]="1d-2",
[8]="1d-2",
[9]="1d-1",
[10]="1d",
[11]="1d+1",
[12]="1d+2",
[13]="2d-1",
[14]="2d",
[15]="2d+1",
[16]="2d+2",
[17]="3d-1",
[18]="3d",
[19]="3d+1",
[20]="3d+2",
[21]="4d-1",
[22]="4d",
[23]="4d+1",
[24]="4d+2",
[25]="5d-1",
[26]="5d",
[27]="5d+1",
[28]="5d+1",
[29]="5d+2",
[30]="5d+2",
[31]="6d-1",
[32]="6d-1",
[33]="6d",
[34]="6d",
[35]="6d+1",
[36]="6d+1",
[37]="6d+2",
[38]="6d+2",
[39]="7d-1",
[40]="7d-1",
[45]="7d+1",
[50]="8d-1",
[55]="8d+1",
[60]="9d",
[65]="9d+2",
[70]="10d",
[75]="10d+2",
[80]="11d",
[85]="11d+2",
[90]="12d",
[95]="12d+2",
[100]="13d"
};

-- Looks up basic damage for a given ST in a thrust or swing table.
-- ST between table entries rounds up to the next entry.
-- Above ST 100, adds +1d per full or partial 10 ST (B17).
local function lookupBasicDamage(tTable, vST)
	local nST = tonumber(vST);
	if not nST then
		return "";
	end
	nST = math.max(1, math.ceil(nST));

	if nST > 100 then
		local sDice, sRest = tTable[100]:match("^(%d+)d(.*)$");
		local nExtra = math.ceil((nST - 100) / 10);
		return tostring(tonumber(sDice) + nExtra) .. "d" .. sRest;
	end

	while not tTable[nST] do
		nST = nST + 1;
	end
	return tTable[nST];
end

function getItemThrust(useST)
	return lookupBasicDamage(thrustDmg, useST);
end

function getItemSwing(useST)
	return lookupBasicDamage(swingDmg, useST);
end

function calculateRange(charSt, itemRange)   	
	local newRange = "";
	local minmax = {};
	local symbol ="";
	local sep = "/";
	local pattern = string.format("([^%s]+)", sep);
	if not string.match(itemRange, "[%+-*]") then	    
		string.gsub(itemRange, pattern, function(c) minmax[#minmax + 1] = c end)
		if not tonumber(minmax[1]) then
			newRange = itemRange;
		else
			newRange = itemRange;
		end
	else
		local temp = {}
		string.gsub(itemRange, pattern, function(c) minmax[#minmax + 1] = c end)
		for _, k in ipairs(minmax) do
			local calc = string.gsub(k, string.match(itemRange, "(%a+)"), charSt);			
			symbol = string.match(calc, "[%+-*]");						
			local res = strsplit(symbol, calc);
			local result;
			if symbol == "*" then result = tonumber(res[1] * res[2]);
			elseif symbol == "+" then result = tonumber(res[1]) + tonumber(res[2]);
			elseif symbol == "-" then result = tonumber(res[1]) - tonumber(res[2]);
			else result = itemRange;
			end			
			table.insert(temp, result);
		end		
		for i = 1, #temp do			
			newRange = newRange .. math.ceil(temp[i]);
			if (i < #temp) then newRange = newRange .. "/"; end
		end
	end	
	return newRange
end 

-- Returns the weapon mode's parry value as written on the item (e.g. "0", "-1", "0F", "No").
function calculateParry(sParry)
	return StringManager.trim(tostring(sParry or ""));
end

-- The Parry to roll against for a weapon mode, and its flags ("F" fencing, "U" unbalanced).
-- sParry is either a modifier as written on a weapon table ("0", "-1", "+1", "0F") or a final
-- Parry score ("10", "9U"): an unsigned number of 3 or more is taken as the score; anything else is a
-- modifier to 3 + half the weapon's skill level (B376). Returns nil for "No" or a blank parry.
function getParryTarget(sParry, nLevel)
	local s = StringManager.trim(tostring(sParry or ""));
	local sSign, sNumber = s:match("^([%+%-]?)%s*(%d+)");
	if not sNumber then
		return nil, "";
	end
	local sFlags = (s:match("%d+%s*([FfUu]+)") or ""):upper();
	local nValue = tonumber(sNumber) or 0;
	if sSign == "" and nValue >= 3 then
		return nValue, sFlags;
	end
	if sSign == "-" then
		nValue = -nValue;
	end
	return 3 + math.floor((tonumber(nLevel) or 0) / 2) + nValue, sFlags;
end

function calculateDam(charDmg, itemDmg)
    if not charDmg or not itemDmg then
        return "";
    end
    charDmg = StringManager.trim(tostring(charDmg));
    itemDmg = StringManager.trim(tostring(itemDmg));

	local nDieCount = tonumber(string.match(charDmg, "([^d]+)"));			
	if (nDieCount == nil) then nDieCount = 0; end	
    local nMod = tonumber(string.match(charDmg, "[^d]-$"));
	if (nMod == nil) then nMod = 0; end	
	local dmgType = string.match(itemDmg, "%s.-$") or "";
	-- Everything that is not a letter or a space (%a already covers any letters in the string).
	local itemMod = string.match(itemDmg, "[^%a%s]+");
	if not (itemMod) then
		itemMod = itemDmg;
	end
	local armDivOut = "";
	local armDiv = strsplit("%(", itemMod);
	if (armDiv[2]) then
		itemMod = armDiv[1];
		armDivOut = "("..armDiv[2];		
	end
	itemMod = tonumber(itemMod); if (itemMod == nil) then itemMod = 0; end				
	local newDmg = itemDmg;	
	local newMod = nMod + itemMod;
	if (newMod > 0) then newMod = "+" .. tostring(newMod); end 
	if (newMod == 0) then newMod = ""; end		
	newDmg = nDieCount .. "d" .. newMod .. armDivOut .. dmgType;	
	return newDmg
end

function strsplit(delimiter, text)
  local list = {};
  local pos = 1 ;
  if string.find("", delimiter, 1) then
    error("delimiter matches empty string!");
  end
  while 1 do
    local first, last = string.find(text, delimiter, pos);
    if first then 
      table.insert(list, string.sub(text, pos, first-1));
      pos = last+1;
    else
      table.insert(list, string.sub(text, pos));
      break;
    end
  end
  return list;
end

-- Skill and technique bases as the character sheet stores them (the type cycler's values).
local _tSkillBasis = {
	["st"] = "ST", ["dx"] = "DX", ["iq"] = "IQ", ["ht"] = "HT",
	["will"] = "Will", ["per"] = "Per", ["perception"] = "Per",
	["tech"] = "Tech", ["technique"] = "Tech",
};
-- The sheet's spelling of a skill basis: "WILL" and "will" are "Will", "dx" is "DX". Unknown bases are
-- returned unchanged.
function normalizeSkillBasis(sBasis)
	local sTrimmed = StringManager.trim(sBasis or "");
	return _tSkillBasis[sTrimmed:lower()] or sTrimmed;
end

-- A skill type in the sheet's form ("Will/H", "Tech/A") from library or imported text such as
-- "WILL/Hard" or "IQ/VH". Returns nil when the text isn't a type, and "" for an unknown difficulty.
function getSkillType(sType)
	if not sType then return end

	local sAttribute, sDifficulty = sType:match("^(%a+)[/]([%a%s]+)");
	if not sAttribute or not sDifficulty then
		return;
	end

	local sResult = "";
	sAttribute = ManagerGURPS4e.normalizeSkillBasis(sAttribute);
	sDifficulty = StringManager.trim(sDifficulty):lower();

	if sDifficulty == "easy" or sDifficulty == "e" then
		sResult = sAttribute.."/".."E";
	elseif sDifficulty == "average" or sDifficulty == "a" then
		sResult = sAttribute.."/".."A";
	elseif sDifficulty == "hard" or sDifficulty == "h" then
		sResult = sAttribute.."/".."H";
	elseif sDifficulty == "very hard" or sDifficulty == "vh" then
		sResult = sAttribute.."/".."VH";
	end

	return sResult;
end

function getVehicleST(nodeVehicle)
    if not nodeVehicle then
		return 0;
	end

	local sST,sHP = DB.getValue(nodeVehicle, "sthp", "0/0"):match("^%s*([0-9]+)[%s\\/|,]*([0-9]*)");

	if StringManager.isNumberString(sST) then
		return tonumber(sST);
	end

	return 0;
end

function getVehicleHP(nodeVehicle)
    if not nodeVehicle then
		return 0;
	end

	local sST,sHP = DB.getValue(nodeVehicle, "sthp", "0/0"):match("^%s*([0-9]+)[%s\\/|,]*([0-9]*)");

	if StringManager.isNumberString(sHP) then
		return tonumber(sHP);
	end

	if StringManager.isNumberString(sST) then
		return tonumber(sST);
	end

	return 0;
end

function getVehicleHT(nodeVehicle)
    if not nodeVehicle then
		return 0;
	end

	local sHT = DB.getValue(nodeVehicle, "ht", "0");

	if StringManager.isNumberString(sHT) then
		return tonumber(sHT);
	end

	return 0;
end
