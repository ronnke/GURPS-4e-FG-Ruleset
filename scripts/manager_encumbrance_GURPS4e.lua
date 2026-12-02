-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
	CharEncumbranceManager.addCustomCalc(CharEncumbranceManagerGURPS4e.calcEncumbrance);
end

function onTabletopInit()
	if Session.IsHost then
		DB.addHandler("charsheet.*.attributes.basiclift", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicLiftChange);
		DB.addHandler("charsheet.*.attributes.basicmove", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicMoveChange);
		DB.addHandler("charsheet.*.attributes.halfmovedodge", "onUpdate", CharEncumbranceManagerGURPS4e.onHalfMoveDodgeChange);
		DB.addHandler("charsheet.*.attributes.basicspeed", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicSpeedChange);

		-- Weight, Move and Dodge at each level: the current Move and Dodge follow any of them. Dodge at
		-- None also sets Dodge at the other levels.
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
end

function onHalfMoveDodgeChange(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

-- Basic Lift is ST x ST / 5 lbs. When it is 10 or more it is rounded to the nearest whole number [B15].
function calcBasicLift(nST)
	local nBL = (nST * nST) / 5;
	if nBL >= 10 then
		return math.floor(nBL + 0.5);
	end
	return nBL;
end

-- A weight as the sheet shows it: a whole number, or one decimal place.
function formatWeight(nWeight)
	return string.format("%g", math.floor(nWeight * 10 + 0.5) / 10);
end

-- A weight from a sheet field, decimals included.
function parseWeight(sWeight)
	return tonumber(string.match(sWeight or "", "%d+%.?%d*")) or 0;
end

-- Encumbrance levels are multiples of Basic Lift: None 1x, Light 2x, Medium 3x, Heavy 6x and
-- Extra-Heavy 10x [B17].
local aEncumbranceMultipliers = { 1, 2, 3, 6, 10 };

function onBasicLiftChange(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	local nBL = CharEncumbranceManagerGURPS4e.parseWeight(DB.getValue(nodeField, "", ""));
	if nBL > 0 then
		for i, nMult in ipairs(aEncumbranceMultipliers) do
			CharManager.setValueIfChanged(nodeChar, "encumbrance.enc" .. (i - 1) .. "_weight", "string", CharEncumbranceManagerGURPS4e.formatWeight(nBL * nMult));
		end
	end
	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

-- Move at each encumbrance level is Basic Move x 1, 0.8, 0.6, 0.4 and 0.2, dropping fractions, but
-- never below 1 [B17]. The current Move follows the level the character is at.
local aEncumbranceMoveFifths = { 5, 4, 3, 2, 1 };

function onBasicMoveChange(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	local nBasicMove = tonumber(string.match(DB.getValue(nodeField, "", ""), "%d+"));
	if nBasicMove then
		for i, nFifths in ipairs(aEncumbranceMoveFifths) do
			local nMove = math.floor(nBasicMove * nFifths / 5);
			if nBasicMove > 0 then
				nMove = math.max(1, nMove);
			end
			CharManager.setValueIfChanged(nodeChar, "encumbrance.enc" .. (i - 1) .. "_move", "string", tostring(nMove));
		end
	end
	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

function onEncumbranceFieldChange(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

-- Dodge is Basic Speed + 3, dropping fractions [B17]. Bonuses such as Combat Reflexes are typed into
-- Dodge at None on top of that. encumbrance.dodgebase keeps the Basic Speed part, so a Basic Speed
-- change moves Dodge by the same amount and keeps the bonus.
function getDodgeBase(nodeChar)
	local nBasicSpeed = ManagerGURPS4e.getBasicSpeed(nodeChar);
	if nBasicSpeed <= 0 then
		return nil;
	end
	return math.floor(nBasicSpeed) + 3;
end

-- Characters saved before dodgebase existed: their Dodge was typed for their current Basic Speed.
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
		-- Dodge was typed (or imported) before Basic Speed: keep it, and follow Basic Speed from now on.
		DB.setValue(nodeChar, "encumbrance.dodgebase", "number", nBase);
		return;
	end
	local nBonus = nodeOldBase and (nDodge - DB.getValue(nodeOldBase, "", 0)) or 0;
	CharManager.setValueIfChanged(nodeChar, "encumbrance.dodgebase", "number", nBase);
	-- onNoEncumbranceDodgeChange then sets the other levels and the current Dodge.
	CharManager.setValueIfChanged(nodeChar, "encumbrance.enc0_dodge", "number", nBase + nBonus);
end

-- Dodge at each encumbrance level is Dodge at None minus the level [B17].
function onNoEncumbranceDodgeChange(nodeField)
	local nodeChar = DB.getChild(nodeField, "...");
	local nDodge = DB.getValue(nodeField, "", 0);
	for i = 1, 4 do
		CharManager.setValueIfChanged(nodeChar, "encumbrance.enc" .. i .. "_dodge", "number", nDodge - i);
	end
	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

function calcEncumbrance(nodeChar)
	local nEncumbrance = CharEncumbranceManager.calcDefaultInventoryEncumbrance(nodeChar);
	nEncumbrance = nEncumbrance + CharEncumbranceManager.calcDefaultCurrencyEncumbrance(nodeChar);
	CharEncumbranceManager.setDefaultEncumbranceValue(nodeChar, nEncumbrance);

	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

-- Encumbrance level names, by level 0 to 4, then overloaded.
local _tEncumbranceLevelNames = { [0] = "None", "Light", "Medium", "Heavy", "X-Heavy", "Overloaded" };

function updateEncumbranceLevel(nodeChar)
	if not DB.isOwner(nodeChar) then
		return;
	end

	local nodeEnc = DB.getChild(nodeChar, "encumbrance");
	local nTotal = DB.getValue(nodeEnc, "load", 0);

	-- The level the load falls in: 0 (None) to 4 (X-Heavy), or nil when overloaded.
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

	if DB.getValue(nodeChar, "attributes.halfmovedodge", 0) == 1 then
		sMove = tostring(math.ceil((tonumber(string.match(sMove, "%d+")) or 0) / 2));
		nDodge = math.ceil(nDodge / 2);
	end

	-- Only changed fields are written, so their update handlers don't fire for nothing.
	local setValueIfChanged = CharManager.setValueIfChanged;
	setValueIfChanged(nodeEnc, "level", "string", _tEncumbranceLevelNames[nLevel or 5]);
	for i = 0, 4 do
		-- The current level is marked; when overloaded, every level is.
		setValueIfChanged(nodeEnc, "enc_" .. i, "number", ((nLevel == nil) or (nLevel == i)) and 1 or 0);
	end
	setValueIfChanged(nodeChar, "attributes.move", "string", sMove);
	setValueIfChanged(nodeChar, "combat.dodge", "number", nDodge);
end
