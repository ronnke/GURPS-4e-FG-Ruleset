--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tEncumbranceMultipliers = { 1, 2, 3, 6, 10 };
local _tEncumbranceMoveFifths = { 5, 4, 3, 2, 1 };
local _tEncumbranceLevelNames = { [0] = "None", "Light", "Medium", "Heavy", "X-Heavy", "Overloaded" };

local _bSettingLevels = false;

function onInit()
	GameManager.setOption("encloadnoround", true);
	CharEncumbranceManager.addCustomCalc(CharEncumbranceManagerGURPS4e.calcEncumbrance);
end

function onTabletopInit()
	if not Session.IsHost then
		return;
	end

	DB.addHandler("charsheet.*.attributes.basiclift", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicLiftChange);
	DB.addHandler("charsheet.*.attributes.basicmove", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicMoveChange);
	DB.addHandler("charsheet.*.attributes.basicspeed", "onUpdate", CharEncumbranceManagerGURPS4e.onBasicSpeedChange);

	for i = 0, 4 do
		for _,sField in ipairs({ "_weight", "_move", "_dodge" }) do
			local fn = CharEncumbranceManagerGURPS4e.onEncumbranceFieldChange;
			if (i == 0) and (sField == "_dodge") then
				fn = CharEncumbranceManagerGURPS4e.onNoEncumbranceDodgeChange;
			end
			DB.addHandler("charsheet.*.encumbrance.enc" .. i .. sField, "onUpdate", fn);
		end
	end

	for _,nodeChar in ipairs(DB.getChildList("charsheet")) do
		CharEncumbranceManagerGURPS4e.initCharacter(nodeChar);
	end
end

--
-- Basic Lift and weights
--

function calcBasicLift(nST)
	local nBL = (nST * nST) / 5;
	if nBL >= 10 then
		return math.floor(nBL + 0.5);
	end
	return nBL;
end

function formatWeight(nWeight)
	return (string.format("%.1f", math.floor(nWeight * 10 + 0.5) / 10):gsub("%.0$", ""));
end

function parseWeight(sWeight)
	return tonumber(string.match(sWeight or "", "%d+%.?%d*")) or 0;
end

--
-- Encumbrance levels
--

local function setLevelFields(nodeChar, sSuffix, sType, tValues)
	_bSettingLevels = true;
	for nLevel,vValue in pairs(tValues) do
		CharManager.setValueIfChanged(nodeChar, "encumbrance.enc" .. nLevel .. sSuffix, sType, vValue);
	end
	_bSettingLevels = false;
	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

function onBasicLiftChange(nodeField)
	local nBL = CharEncumbranceManagerGURPS4e.parseWeight(DB.getValue(nodeField, "", ""));
	local tWeights = {};
	if nBL > 0 then
		for i,nMult in ipairs(_tEncumbranceMultipliers) do
			tWeights[i - 1] = CharEncumbranceManagerGURPS4e.formatWeight(nBL * nMult);
		end
	end
	setLevelFields(DB.getChild(nodeField, "..."), "_weight", "string", tWeights);
end

local function getLevelMoves(sBasicMove)
	local nBasicMove = tonumber(string.match(sBasicMove, "%d+"));
	local tMoves = {};
	if nBasicMove then
		for i,nFifths in ipairs(_tEncumbranceMoveFifths) do
			local nMove = math.floor(nBasicMove * nFifths / 5);
			if nBasicMove > 0 then
				nMove = math.max(1, nMove);
			end
			tMoves[i - 1] = tostring(nMove);
		end
	end
	return tMoves;
end

function onBasicMoveChange(nodeField)
	setLevelFields(DB.getChild(nodeField, "..."), "_move", "string", getLevelMoves(DB.getValue(nodeField, "", "")));
end

function onEncumbranceFieldChange(nodeField)
	if not _bSettingLevels then
		CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(DB.getChild(nodeField, "..."));
	end
end

--
-- Dodge
--

function getDodgeBase(nodeChar)
	local nBasicSpeed = ActorManagerGURPS4e.getBasicSpeed(nodeChar);
	if nBasicSpeed <= 0 then
		return nil;
	end
	return math.floor(nBasicSpeed) + 3;
end

local function getLevelDodge(nDodge, nLevel)
	return math.max((nDodge > 0) and 1 or 0, nDodge - nLevel);
end

-- Some exports omit the encumbrance table. Rebuild absent values only,
-- before recalculation can replace current Move and Dodge with zero.
function restoreMissingLevels(nodeChar)
	local nodeMove = DB.getChild(nodeChar, "encumbrance.enc0_move");
	local nodeDodge = DB.getChild(nodeChar, "encumbrance.enc0_dodge");
	if nodeMove and nodeDodge and DB.getChild(nodeChar, "encumbrance.enc0_weight") then
		return;
	end
	-- A character with no base values may have only a hand-entered
	-- current score. Do not trigger a recalculation that would erase it.
	local tMoves = getLevelMoves(DB.getValue(nodeChar, "attributes.basicmove", ""));
	local nDodge = DB.getValue(nodeChar, "encumbrance.enc0_dodge") or CharEncumbranceManagerGURPS4e.getDodgeBase(nodeChar);
	if not (nodeMove or tMoves[0]) or not nDodge then
		return;
	end
	local nLift = CharEncumbranceManagerGURPS4e.parseWeight(DB.getValue(nodeChar, "attributes.basiclift", ""));
	if nLift == 0 and not DB.getChild(nodeChar, "attributes.basiclift") then
		nLift = CharEncumbranceManagerGURPS4e.calcBasicLift(DB.getValue(nodeChar, "attributes.strength", 0));
	end
	local bChanged = false;
	local function fill(sField, sType, v)
		if v and not DB.getChild(nodeChar, sField) then
			DB.setValue(nodeChar, sField, sType, v);
			bChanged = true;
		end
	end
	_bSettingLevels = true;
	for i = 0, 4 do
		local sPrefix = "encumbrance.enc" .. i;
		fill(sPrefix .. "_move", "string", tMoves[i]);
		fill(sPrefix .. "_dodge", "number", getLevelDodge(nDodge, i));
		if nLift > 0 then
			fill(sPrefix .. "_weight", "string", CharEncumbranceManagerGURPS4e.formatWeight(nLift * _tEncumbranceMultipliers[i + 1]));
		end
	end
	_bSettingLevels = false;
	if bChanged then
		CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
	end
end

function initCharacter(nodeChar)
	CharEncumbranceManagerGURPS4e.restoreMissingLevels(nodeChar);
	if not DB.getChild(nodeChar, "encumbrance.dodgebase") then
		local nBase = CharEncumbranceManagerGURPS4e.getDodgeBase(nodeChar);
		if nBase and (DB.getValue(nodeChar, "encumbrance.enc0_dodge", 0) ~= 0) then
			DB.setValue(nodeChar, "encumbrance.dodgebase", "number", nBase);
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
		DB.setValue(nodeChar, "encumbrance.dodgebase", "number", nBase);
		return;
	end
	local nBonus = nodeOldBase and (nDodge - DB.getValue(nodeOldBase, "", 0)) or 0;
	CharManager.setValueIfChanged(nodeChar, "encumbrance.dodgebase", "number", nBase);
	CharManager.setValueIfChanged(nodeChar, "encumbrance.enc0_dodge", "number", nBase + nBonus);
end

function onNoEncumbranceDodgeChange(nodeField)
	if _bSettingLevels then
		return;
	end
	local nDodge = DB.getValue(nodeField, "", 0);
	local tDodges = {};
	for nLevel = 1, 4 do
		tDodges[nLevel] = getLevelDodge(nDodge, nLevel);
	end
	setLevelFields(DB.getChild(nodeField, "..."), "_dodge", "number", tDodges);
end

--
-- Current encumbrance
--

function calcEncumbrance(nodeChar)
	local nEncumbrance = CharEncumbranceManager.calcDefaultInventoryEncumbrance(nodeChar);
	nEncumbrance = nEncumbrance + CharEncumbranceManager.calcDefaultCurrencyEncumbrance(nodeChar);
	CharEncumbranceManager.setDefaultEncumbranceValue(nodeChar, math.floor(nEncumbrance * 100 + 0.5) / 100);

	CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
end

function updateEncumbranceLevel(nodeChar)
	if not DB.isOwner(nodeChar) then
		return;
	end

	local nodeEnc = DB.getChild(nodeChar, "encumbrance");
	local nTotal = DB.getValue(nodeEnc, "load", 0);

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

	sMove = EffectManagerGURPS4e.getEffectMove(ActorManager.resolveActor(nodeChar), sMove);

	local setValueIfChanged = CharManager.setValueIfChanged;
	setValueIfChanged(nodeEnc, "level", "string", _tEncumbranceLevelNames[nLevel or 5]);
	for i = 0, 4 do
		setValueIfChanged(nodeEnc, "enc_" .. i, "number", ((nLevel == nil) or (nLevel == i)) and 1 or 0);
	end
	setValueIfChanged(nodeChar, "attributes.move", "string", sMove);
	setValueIfChanged(nodeChar, "combat.dodge", "number", nDodge);
end
