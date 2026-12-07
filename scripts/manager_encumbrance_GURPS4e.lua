--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	CharEncumbranceManager.addCustomCalc(CharEncumbranceManagerGURPS4e.calcEncumbrance);
end

function onTabletopInit()
	if not Session.IsHost then
		return;
	end

	DB.addHandler("charsheet.*.attributes.basiclift", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicLiftChange);
	DB.addHandler("charsheet.*.attributes.basicmove", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicMoveChange);
	DB.addHandler("charsheet.*.attributes.basicspeed", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicSpeedChange);

	-- Dodge at None also sets the other levels
	for i = 0, 4 do
		for _,sField in ipairs({ "_weight", "_move", "_dodge" }) do
			local fn = CharEncumbranceManagerGURPS4e.onEncumbranceFieldChange;
			if (i == 0) and (sField == "_dodge") then
				fn = CharEncumbranceManagerGURPS4e.onNoEncumbranceDodgeChange;
			end
			DB.addHandler("charsheet.*.encumbrance.enc" .. i .. sField, "onUpdate", fn);
		end
	end

	CharEncumbranceManagerGURPS4e.initDodgeBase();
end

-- Basic Lift is ST x ST / 5 lbs, rounded to a whole number at 10 or more (B15)
function calcBasicLift(nST)
	local nBL = (nST * nST) / 5;
	if nBL >= 10 then
		return math.floor(nBL + 0.5);
	end
	return nBL;
end

function formatWeight(nWeight)
	return string.format("%g", math.floor(nWeight * 10 + 0.5) / 10);
end

function parseWeight(sWeight)
	return tonumber(string.match(sWeight or "", "%d+%.?%d*")) or 0;
end

local _bSettingLevels = false;

local function setLevelFields(nodeChar, sSuffix, sType, tValues)
	_bSettingLevels = true;
	for nLevel, vValue in pairs(tValues) do
		CharManager.setValueIfChanged(nodeChar, "encumbrance.enc" .. nLevel .. sSuffix, sType, vValue);
	end
	_bSettingLevels = false;
	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

-- Multiples of Basic Lift: None, Light, Medium, Heavy, Extra-Heavy (B17)
local _tEncumbranceMultipliers = { 1, 2, 3, 6, 10 };

function onBasicLiftChange(nodeField)
	local nBL = CharEncumbranceManagerGURPS4e.parseWeight(DB.getValue(nodeField, "", ""));
	local tWeights = {};
	if nBL > 0 then
		for i, nMult in ipairs(_tEncumbranceMultipliers) do
			tWeights[i - 1] = CharEncumbranceManagerGURPS4e.formatWeight(nBL * nMult);
		end
	end
	setLevelFields(DB.getChild(nodeField, "..."), "_weight", "string", tWeights);
end

-- Move at each level in fifths of Basic Move, dropping fractions, never below 1 (B17)
local _tEncumbranceMoveFifths = { 5, 4, 3, 2, 1 };

function onBasicMoveChange(nodeField)
	local nBasicMove = tonumber(string.match(DB.getValue(nodeField, "", ""), "%d+"));
	local tMoves = {};
	if nBasicMove then
		for i, nFifths in ipairs(_tEncumbranceMoveFifths) do
			local nMove = math.floor(nBasicMove * nFifths / 5);
			if nBasicMove > 0 then
				nMove = math.max(1, nMove);
			end
			tMoves[i - 1] = tostring(nMove);
		end
	end
	setLevelFields(DB.getChild(nodeField, "..."), "_move", "string", tMoves);
end

function onEncumbranceFieldChange(nodeField)
	if not _bSettingLevels then
		CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(DB.getChild(nodeField, "..."));
	end
end

-- Dodge is Basic Speed + 3, dropping fractions (B17); "dodgebase" keeps that part, so typed bonuses survive
function getDodgeBase(nodeChar)
	local nBasicSpeed = ActorManagerGURPS4e.getBasicSpeed(nodeChar);
	if nBasicSpeed <= 0 then
		return nil;
	end
	return math.floor(nBasicSpeed) + 3;
end

-- Characters saved before "dodgebase": their Dodge was typed for their current Basic Speed
function initDodgeBase()
	for _,nodeChar in ipairs(DB.getChildList("charsheet")) do
		if not DB.getChild(nodeChar, "encumbrance.dodgebase") then
			local nBase = CharEncumbranceManagerGURPS4e.getDodgeBase(nodeChar);
			if nBase and (DB.getValue(nodeChar, "encumbrance.enc0_dodge", 0) ~= 0) then
				DB.setValue(nodeChar, "encumbrance.dodgebase", "number", nBase);
			end
		end
	end
end

function onBasicSpeedChange(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	local nBase = CharEncumbranceManagerGURPS4e.getDodgeBase(nodeChar);
	if not nBase then
		return;
	end
	local nDodge = DB.getValue(nodeChar, "encumbrance.enc0_dodge", 0);
	local nodeOldBase = DB.getChild(nodeChar, "encumbrance.dodgebase");
	if not nodeOldBase and (nDodge ~= 0) then
		-- Dodge typed or imported before Basic Speed is kept, and follows Basic Speed from now on
		DB.setValue(nodeChar, "encumbrance.dodgebase", "number", nBase);
		return;
	end
	local nBonus = nodeOldBase and (nDodge - DB.getValue(nodeOldBase, "", 0)) or 0;
	CharManager.setValueIfChanged(nodeChar, "encumbrance.dodgebase", "number", nBase);
	CharManager.setValueIfChanged(nodeChar, "encumbrance.enc0_dodge", "number", nBase + nBonus);
end

-- Dodge at each encumbrance level is Dodge at None minus the level (B17)
function onNoEncumbranceDodgeChange(nodeField)
	local nDodge = DB.getValue(nodeField, "", 0);
	local tDodges = {};
	for nLevel = 1, 4 do
		tDodges[nLevel] = nDodge - nLevel;
	end
	setLevelFields(DB.getChild(nodeField, "..."), "_dodge", "number", tDodges);
end

function calcEncumbrance(nodeChar)
	local nEncumbrance = CharEncumbranceManager.calcDefaultInventoryEncumbrance(nodeChar);
	nEncumbrance = nEncumbrance + CharEncumbranceManager.calcDefaultCurrencyEncumbrance(nodeChar);
	CharEncumbranceManager.setDefaultEncumbranceValue(nodeChar, nEncumbrance);

	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

local _tEncumbranceLevelNames = { [0] = "None", "Light", "Medium", "Heavy", "X-Heavy", "Overloaded" };

function updateEncumbranceLevel(nodeChar)
	if not DB.isOwner(nodeChar) then
		return;
	end

	local nodeEnc = DB.getChild(nodeChar, "encumbrance");
	local nTotal = DB.getValue(nodeEnc, "load", 0);

	-- 0 (None) to 4 (X-Heavy), or nil when overloaded
	local nLevel = nil;
	for i = 0, 4 do
		if nTotal <= CharEncumbranceManagerGURPS4e.parseWeight(DB.getValue(nodeEnc, "enc" .. i .. "_weight", "0")) then
			nLevel = i;
			break;
		end
	end

	local sMove, nDodge;
	if nLevel then
		sMove = DB.getValue(nodeEnc, "enc" .. nLevel .. "_move", "0");
		nDodge = DB.getValue(nodeEnc, "enc" .. nLevel .. "_dodge", 0);
	else
		sMove = "0";
		nDodge = 3;
	end

	-- MOVE effects change the current Move, not Basic Move or the Move of each level
	sMove = EffectManagerGURPS4e.getEffectMove(ActorManager.resolveActor(nodeChar), sMove);

	local setValueIfChanged = CharManager.setValueIfChanged;
	setValueIfChanged(nodeEnc, "level", "string", _tEncumbranceLevelNames[nLevel or 5]);
	for i = 0, 4 do
		-- The current level is marked; when overloaded, every level is
		setValueIfChanged(nodeEnc, "enc_" .. i, "number", ((nLevel == nil) or (nLevel == i)) and 1 or 0);
	end
	setValueIfChanged(nodeChar, "attributes.move", "string", sMove);
	setValueIfChanged(nodeChar, "combat.dodge", "number", nDodge);
end
