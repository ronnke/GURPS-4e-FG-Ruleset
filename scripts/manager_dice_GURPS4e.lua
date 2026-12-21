--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

SIMPLE_DICE_MAX = 100;

local _tDamageTypeKeys = { "cr", "cut", "imp", "pi-", "pi", "pi+", "pi++", "burn", "cor", "tox", "fat", "con", "rad" };

function onInit()
	DiceManagerGURPS4e.registerDiceRolls();
end

function registerDiceRolls()
	DiceRollManager.registerDamageKey();
	DiceRollManager.registerHealKey();
	for _,sKey in ipairs(_tDamageTypeKeys) do
		DiceRollManager.registerDamageTypeKey(sKey);
	end
end

local function isD6Face(n)
	return type(n) == "number" and n >= 1 and n <= 6 and n % 1 == 0;
end

-- Extract local CoreRPG dice once for attacks, defenses and contests.
function get3d6Faces(rRoll)
	local tDice = rRoll.aDice;
	if type(tDice) ~= "table" or #tDice ~= 3 then
		return;
	end
	local tFaces, nTotal = {}, 0;
	for i = 1, 3 do
		local die = tDice[i];
		local n = type(die) == "table" and tonumber(die.value or die.result);
		if not isD6Face(n) then
			return;
		end
		tFaces[i] = n;
		nTotal = nTotal + n;
	end
	return tFaces, nTotal;
end

-- Owner-written JSON must contain three numbers. Do not coerce strings.
function get3d6Total(tFaces)
	if type(tFaces) == "table" and #tFaces == 3
			and isD6Face(tFaces[1]) and isD6Face(tFaces[2]) and isD6Face(tFaces[3]) then
		return tFaces[1] + tFaces[2] + tFaces[3];
	end
end

--
-- Dice notation
--

function normalizeDice(sDice)
	local s = sDice:gsub("%s+", ""):gsub("x", "*");
	s = s:gsub("(%d*)d([^%d])", "%1d6%2");
	s = s:gsub("(%d*)d$", "%1d6");
	return s;
end

function parseSimpleDice(sDice)
	local sCount, sSides, sMods = DiceManagerGURPS4e.normalizeDice((sDice or ""):lower()):match("^(%d*)d(%d+)(.*)$");
	if not sSides then
		return nil;
	end
	local nCount = (sCount == "") and 1 or tonumber(sCount);
	local nSides = tonumber(sSides);
	if (nCount < 1) or (nCount > DiceManagerGURPS4e.SIMPLE_DICE_MAX) or (nSides < 1) then
		return nil;
	end

	local nMod = 0;
	local sRest = sMods:gsub("([%+%-])(%d+)", function(sSign, sNumber)
		nMod = nMod + ((sSign == "-") and -1 or 1) * tonumber(sNumber);
		return "";
	end);
	if sRest ~= "" then
		return nil;
	end
	return nCount, nSides, nMod;
end
