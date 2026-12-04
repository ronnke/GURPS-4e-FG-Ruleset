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
	for _,sKey in ipairs(_tDamageTypeKeys) do
		DiceRollManager.registerDamageTypeKey(sKey);
	end
end

--
-- Dice notation: "2d+1" is 2d6+1, "x" multiplies
--

function normalizeDice(sDice)
	local s = sDice:gsub("%s+", ""):gsub("x", "*");
	s = s:gsub("(%d*)d([^%d])", "%1d6%2");
	s = s:gsub("(%d*)d$", "%1d6");
	return s;
end

-- Plain dice plus modifiers ("2d+1"), not "3dx2" or "5"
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
