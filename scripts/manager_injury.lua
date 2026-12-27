--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local SHOCK_EFFECT = "Shock";

OPTION_AUTO_CONDITIONS = "AUTOSHOCK";
OPTION_FATIGUE_INJURY = "FPINJURY";

DEATH_MULTIPLE = 5;
DESTROYED_MULTIPLE = 10;
SHOCK_MAX = 4;

function onInit()
	GameManager.addEventFunction("onEffectDelayedUpdateComplete", InjuryManager.onEffectsReady);
end

function onTabletopInit()
	if not Session.IsHost then
		return;
	end
	for _,sField in ipairs({ "hitpoints", "injury", "fatiguepoints", "fatigue" }) do
		DB.addHandler("charsheet.*.attributes." .. sField, "onUpdate", InjuryManager.onPoolFieldChanged);
	end
	for _,sField in ipairs({ "attributes.hitpoints", "injury", "attributes.fatiguepoints", "fatigue" }) do
		CombatManager.addAllCombatantFieldChangeHandler(sField, "onAdd", InjuryManager.onPoolFieldChanged);
		CombatManager.addAllCombatantFieldChangeHandler(sField, "onUpdate", InjuryManager.onPoolFieldChanged);
	end
	OptionsManager.registerCallback(InjuryManager.OPTION_AUTO_CONDITIONS, InjuryManager.onAutoConditionsOptionChanged);
end

function hasAutoConditions()
	return OptionsManager.getOption(InjuryManager.OPTION_AUTO_CONDITIONS) ~= "off";
end

function onAutoConditionsOptionChanged()
	for _,nodeCT in pairs(CombatManager.getCombatantNodes() or {}) do
		ActorManagerGURPS4e.updateHalfMoveDodge(nodeCT);
		ActorManagerGURPS4e.updateLowFatigue(nodeCT);
		ActionInjury.onHitPointsChanged(nodeCT);
	end
end

--
-- Rules
--

local _tModifierTypes = { dkb = true, nkb = true, dbt = true, nbt = true, ex = true, exp = true, inc = true, frag = true, rad = true, sur = true };
local _tTagOnlyTypes = { dkb = true, nkb = true, dbt = true, nbt = true, sur = true };
local _tSmallWoundTypes = { imp = true, ["pi-"] = true, pi = true, ["pi+"] = true, ["pi++"] = true };
local _tBluntTraumaPoints = { cr = 5, cut = 10, imp = 10, ["pi-"] = 10, pi = 10, ["pi+"] = 10, ["pi++"] = 10 };
local _tDoubleBluntTraumaPoints = { cr = 5, cut = 5, imp = 5, ["pi-"] = 5, pi = 5, ["pi+"] = 5, ["pi++"] = 5, burn = 10, cor = 10 };
local _tNoSkullOrEye = { tox = true, fat = true };
local _tNoLocation = { fat = true };
local _tNoHeadOrVitals = { Homogeneous = true, Diffuse = true };
local _tHardenedSteps = { 100, 10, 5, 3, 2, 1 };
local _tCrippleDivisor = { Arm = 2, Leg = 2, Hand = 3, Foot = 3 };
local _tHeadAndVitals = { Skull = true, Face = true, Eye = true, ["Eye Only"] = true, Vitals = true };
local _tKnockdownModifier = { Skull = -10, Eye = -10, Face = -5, Vitals = -5, ["Eye Only"] = -5, Groin = -5 };

function getInjuryPools(sDamageType)
	local tPools = { HP = false, FP = false, CP = false };
	local tTypes = StringManagerGURPS4e.getDamageKeywords((sDamageType or ""):lower());
	local bRadiation = StringManager.contains(tTypes, "rad");
	local bNoInjury = false;

	for _,sType in ipairs(tTypes) do
		if sType == "fat" then
			tPools.FP = true;
		elseif sType == "con" then
			tPools.CP = true;
		elseif (sType == "aff") or ((sType == "tox") and bRadiation) then
			-- Toxic radiation gives a dose in rads instead of damage (B105)
			bNoInjury = true;
		elseif StringManager.contains(DataCommon.aDamageTypeData, sType) and not _tModifierTypes[sType] then
			tPools.HP = true;
		end
	end

	if not tPools.HP and not tPools.FP and not tPools.CP and not bNoInjury then
		tPools.HP = true;
	end

	return tPools;
end

local function isIncendiary(sDamageType)
	return StringManager.contains(StringManagerGURPS4e.getDamageKeywords((sDamageType or ""):lower()), "inc");
end

function canCauseInjury(sDamageType)
	local tPools = InjuryManager.getInjuryPools(sDamageType);
	return tPools.HP or tPools.FP or isIncendiary(sDamageType);
end

function getWoundModifier(sDamageType, sHitLocation, sInjuryTolerance)
	local tByLocation = DataCommon.aWoundsData[sDamageType];
	local tByTolerance = tByLocation and (tByLocation[sHitLocation] or tByLocation["Other"] or tByLocation["All"]);
	return tByTolerance and tByTolerance[sInjuryTolerance] or 1;
end

local function getHardenedStep(nDivisor)
	for _,nStep in ipairs(_tHardenedSteps) do
		if (nDivisor == 0) or (nDivisor > nStep) then
			return nStep;
		end
	end
	return nDivisor;
end

local function applyHardened(nDivisor, sHardened)
	for _ = 1, tonumber(sHardened) or 0 do
		nDivisor = getHardenedStep(nDivisor);
	end
	return nDivisor;
end

local function getCrippleThreshold(sHitLocation, nHP)
	local nDivisor = _tCrippleDivisor[sHitLocation];
	return nDivisor and (math.floor(nHP / nDivisor) + 1);
end

local function getInjuryCap(sHitLocation, tHit, tTypes, tIs)
	if tHit.sInjuryTolerance ~= "Diffuse" then
		return getCrippleThreshold(sHitLocation, tHit.nHP) or 0;
	end
	if tIs.ex or tIs.exp then
		return 0;
	end
	local bSmallWound = false;
	for _,sType in ipairs(tTypes) do
		if _tSmallWoundTypes[sType] then
			bSmallWound = true;
		elseif not _tTagOnlyTypes[sType] then
			return 2;
		end
	end
	return bSmallWound and 1 or 2;
end

local function getHighestWoundModifier(tTypes, sHitLocation, sInjuryTolerance)
	local nHighest = nil;
	for _,sType in ipairs(tTypes) do
		if DataCommon.aWoundsData[sType] then
			local nModifier = InjuryManager.getWoundModifier(sType, sHitLocation, sInjuryTolerance);
			if not nHighest or (nModifier > nHighest) then
				nHighest = nModifier;
			end
		end
	end
	return nHighest or 1;
end

local function hasOnlyWoundTypes(tTypes, tAllowed)
	local bFound = false;
	for _,sType in ipairs(tTypes) do
		if tAllowed[sType] then
			bFound = true;
		elseif DataCommon.aWoundsData[sType] then
			return false;
		end
	end
	return bFound;
end

-- Toxic and fatigue damage treat the skull and eyes like the torso (B398-399)
local function ignoresSkullAndEye(tTypes)
	return hasOnlyWoundTypes(tTypes, _tNoSkullOrEye);
end

-- Fatigue damage ignores hit location, so it always meets the torso's DR (B398)
local function getStruckLocation(sHitLocation, sDamageType)
	local tTypes = StringManagerGURPS4e.getDamageKeywords((sDamageType or ""):lower());
	return hasOnlyWoundTypes(tTypes, _tNoLocation) and "Torso" or sHitLocation;
end

local function getEffectiveDR(nDR, nDivisor)
	if nDivisor == 0 then
		return 0;
	elseif (nDivisor < 1) and (nDR <= 0) then
		return 1;
	end
	return math.floor(nDR / nDivisor);
end

local function getBluntTrauma(tHit, tTypes, tIs, nDamage, nDivisor, nEffectDR)
	local tLayers = tHit.tFlexibleLayers;
	if not tLayers or tIs.nbt or (nDivisor == 0) then
		return 0;
	end
	local nArmorDR = getEffectiveDR(tHit.nDR - tLayers.nInnerDR + math.min(0, nEffectDR), nDivisor);
	if nDamage > nArmorDR then
		return 0;
	end

	local nStopped = nDamage - math.floor(tLayers.nOuterDR / nDivisor);
	local tPoints = tIs.dbt and _tDoubleBluntTraumaPoints or _tBluntTraumaPoints;
	local nInjury = 0;
	for _,sType in ipairs(tTypes) do
		if tPoints[sType] then
			nInjury = math.max(nInjury, math.floor(nStopped / tPoints[sType]));
		end
	end
	return nInjury;
end

local function roundInjury(nInjury, sRound)
	return (nInjury > 0) and math.max(1, EffectAmountManager.roundValue(nInjury, sRound)) or 0;
end

local function getKnockback(nDamage, bDouble, nST, nHP)
	local nResistance = math.max(1, (nST or 0) > 0 and (nST - 2) or nHP);
	return math.floor((bDouble and (nDamage * 2) or nDamage) / nResistance);
end

local function getShockPenalty(nHP, nInjury)
	local nPerPenalty = (nHP >= 20) and math.floor(nHP / 10) or 1;
	return math.floor((nInjury or 0) / nPerPenalty);
end

function getMultiplesBelowZero(nHP, nLost)
	if nHP <= 0 then
		return 0;
	end
	return math.max(0, math.floor(nLost / nHP) - 1);
end

function getDeathChecks(nHP, nLostBefore, nLostAfter)
	local nBefore = InjuryManager.getMultiplesBelowZero(nHP, nLostBefore);
	local nAfter = InjuryManager.getMultiplesBelowZero(nHP, nLostAfter);
	if nAfter >= InjuryManager.DEATH_MULTIPLE then
		return 0;
	end
	return math.max(0, nAfter - nBefore);
end

function getConsciousnessModifier(nHP, nLost)
	if (nHP <= 0) or (nLost < nHP) then
		return nil;
	end
	return 0 - InjuryManager.getMultiplesBelowZero(nHP, nLost);
end

local function recordEffectComponents(tUsed, tComps)
	if not tUsed or not tComps then
		return;
	end
	local tRecorded = {};
	for _,tComp in ipairs(tUsed) do
		tRecorded[tComp] = true;
	end
	for _,tComp in ipairs(tComps) do
		if not tRecorded[tComp] then
			table.insert(tUsed, tComp);
		end
	end
end

local function applyDamageAmounts(nDamage, tEffects, nMinimum, fnApplyAmounts)
	if nDamage <= 0 then
		return nDamage, false;
	end
	local nAdded, sMult, bDicePending;
	nDamage, nAdded, sMult, bDicePending = fnApplyAmounts(nDamage, tEffects.tDamage, nMinimum);
	nDamage = math.max(nMinimum, nDamage);
	if sMult then
		table.insert(tEffects.tNotes, 1, string.format(Interface.getString("injury_note_damage"), sMult));
	end
	if nAdded and not bDicePending then
		table.insert(tEffects.tNotes, 1, string.format(Interface.getString("injury_note_damage"), string.format("%+g", nAdded)));
	end
	return nDamage, bDicePending;
end

local function applyInjuryAmounts(nInjury, tEffects, fnApplyAmounts)
	local nAdded, sMult, bDicePending;
	nInjury, nAdded, sMult, bDicePending = fnApplyAmounts(nInjury, tEffects.tInjury, 1);
	if nAdded and not bDicePending then
		table.insert(tEffects.tNotes, string.format(Interface.getString("injury_note_injury"), string.format("%+g", nAdded)));
	end
	if sMult then
		table.insert(tEffects.tNotes, string.format(Interface.getString("injury_note_injury"), sMult));
	end
	return nInjury, bDicePending;
end

-- Records the immunity or vulnerability that changed the injury
local function applyImmunity(nInjury, nBluntTrauma, tEffects)
	if nInjury > 0 then
		if tEffects.bImmune then
			recordEffectComponents(tEffects.tUsed, tEffects.tImmunity);
			return 0;
		elseif nBluntTrauma == 0 then
			recordEffectComponents(tEffects.tUsed, tEffects.tVuln);
		end
	end
	return nInjury;
end

local function getReducedInjury(nInjury, tEffects)
	if (nInjury <= 0) or (tEffects.nReduce <= 1) then
		return nInjury;
	end
	return math.max(1, EffectAmountManager.roundValue(nInjury / tEffects.nReduce, tEffects.sReduceRound));
end

local function getCompKeys(tComps)
	local tKeys = {};
	for _,tComp in ipairs(tComps) do
		tKeys[EffectOngoingManager.getEffectCompKey(tComp)] = true;
	end
	return tKeys;
end

-- Returns the parts that the other list also holds (bShared) or lacks
local function filterComps(tComps, tOther, bShared)
	local tKeys, tResult = getCompKeys(tOther), {};
	for _,tComp in ipairs(tComps) do
		if (tKeys[EffectOngoingManager.getEffectCompKey(tComp)] or false) == bShared then
			table.insert(tResult, tComp);
		end
	end
	return tResult;
end

-- Returns whether the same effect gives both parts of an incendiary hit their highest vulnerability or reduction
local function hasSharedEffect(tEffects, tBurn, sComps, sNumber, sRound)
	if tEffects == tBurn then
		return true;
	end
	return (tEffects[sNumber] == tBurn[sNumber]) and (tEffects[sRound] == tBurn[sRound])
		and (#filterComps(tEffects[sComps] or {}, tBurn[sComps] or {}, true) > 0);
end

local function getAddedAmounts(tComps)
	local tResult = { tAdd = tComps, nAdd = 0, tMult = {}, nMult = 1 };
	for _,tComp in ipairs(tComps) do
		tResult.nAdd = tResult.nAdd + (tComp.mod or 0);
		tResult.sAddRound = EffectAmountManager.pickRounding(tResult.sAddRound, tComp.sRound);
	end
	return tResult;
end

-- Reduces the two parts of an incendiary hit that both cost HP. Whatever applies to both acts on their total,
-- and each total is rounded once. Also returns the burning part of the injury
local function applyBothParts(nOwnInjury, nBurnInjury, tEffects, tBurn, fnApply)
	local nInjury;
	if hasSharedEffect(tEffects, tBurn, "tReduce", "nReduce", "sReduceRound") then
		nInjury = getReducedInjury(nOwnInjury + nBurnInjury, tEffects);
		nBurnInjury = math.min(getReducedInjury(nBurnInjury, tBurn), nInjury - 1);
		nOwnInjury = nInjury - nBurnInjury;
	else
		nOwnInjury, nBurnInjury = getReducedInjury(nOwnInjury, tEffects), getReducedInjury(nBurnInjury, tBurn);
	end

	local tNone = { tAdd = {}, tMult = {}, nMult = 1 };
	local tOwnAmounts, tBurnAmounts = tEffects.tInjury or tNone, tBurn.tInjury or tNone;
	nOwnInjury = fnApply(nOwnInjury, getAddedAmounts(filterComps(tOwnAmounts.tAdd, tBurnAmounts.tAdd, false)));
	nBurnInjury = fnApply(nBurnInjury, getAddedAmounts(filterComps(tBurnAmounts.tAdd, tOwnAmounts.tAdd, false)));
	nInjury = fnApply(nOwnInjury + nBurnInjury, getAddedAmounts(filterComps(tOwnAmounts.tAdd, tBurnAmounts.tAdd, true)));
	nBurnInjury = math.min(nBurnInjury, nInjury);
	nOwnInjury = nInjury - nBurnInjury;

	local tMult = filterComps(tBurnAmounts.tMult, tOwnAmounts.tMult, false);
	for i,tComp in ipairs(tOwnAmounts.tMult) do
		table.insert(tMult, i, tComp);
	end
	if (nInjury > 0) and (#tMult > 0) then
		local sRound = EffectAmountManager.pickRounding(tOwnAmounts.sMultRound, tBurnAmounts.sMultRound);
		local nMult = (nOwnInjury * tOwnAmounts.nMult + nBurnInjury * tBurnAmounts.nMult) / nInjury;
		nInjury = fnApply(nInjury, { tAdd = {}, nAdd = 0, tMult = tMult, nMult = nMult, sMultRound = sRound });
		nBurnInjury = math.min(roundInjury(nBurnInjury * tBurnAmounts.nMult, sRound), nInjury);
	end
	return nInjury, nBurnInjury;
end

-- The injury of both parts of an incendiary hit when the same vulnerability multiplies them. It is rounded once
local function getSharedVulnerableInjury(nOwnInjury, nBurnInjury, tEffects)
	local tBurn = tEffects.tIncendiary or tEffects;
	if (tEffects.nVuln > 1) and hasSharedEffect(tEffects, tBurn, "tVuln", "nVuln", "sVulnRound") then
		return roundInjury(math.max(1, nOwnInjury) + nBurnInjury, tEffects.sVulnRound);
	end
end

-- Applies damage reduction and injury amounts. Returns the hit's own injury, the HP injury and the burning part of that
local function applyInjuryEffects(nOwnInjury, nBurnInjury, nSharedInjury, tPools, tEffects, fnApplyAmounts)
	local tBurn = tEffects.tIncendiary or tEffects;
	local bDicePending = false;
	local function apply(nInjury, tAmounts, tNotes)
		if tAmounts and tAmounts.tAdd and (#tAmounts.tAdd == 0) and (#tAmounts.tMult == 0) then
			return nInjury;
		end
		local nResult, bPending = applyInjuryAmounts(nInjury, { tInjury = tAmounts, tNotes = tNotes or tEffects.tNotes }, fnApplyAmounts);
		bDicePending = bDicePending or bPending;
		return nResult;
	end

	local bOwn, bBurn = nOwnInjury > 0, nBurnInjury > 0;
	if bOwn and (tEffects.nReduce > 1) then
		recordEffectComponents(tEffects.tUsed, tEffects.tReduce);
	end
	if bBurn and (tBurn.nReduce > 1) then
		recordEffectComponents(tEffects.tUsed, bOwn and filterComps(tBurn.tReduce or {}, tEffects.tReduce or {}, false) or tBurn.tReduce);
	end

	if bOwn and bBurn and tPools.HP then
		local nHPInjury = nSharedInjury or (nOwnInjury + nBurnInjury);
		local nHPBurnInjury = math.min(nBurnInjury, nHPInjury - 1);
		nHPInjury, nHPBurnInjury = applyBothParts(nHPInjury - nHPBurnInjury, nHPBurnInjury, tEffects, tBurn, apply);
		if not tPools.FP and not tPools.CP then
			return nHPInjury, nHPInjury, nHPBurnInjury, bDicePending;
		end
		nOwnInjury = apply(getReducedInjury(nOwnInjury, tEffects), tEffects.tInjury, {});
		return nOwnInjury, nHPInjury, nHPBurnInjury, bDicePending;
	end
	if bOwn then
		nOwnInjury = apply(getReducedInjury(nOwnInjury, tEffects), tEffects.tInjury);
	end
	if bBurn then
		local tAmounts = tBurn.tInjury;
		if bOwn and tAmounts and tEffects.tInjury then
			-- The hit's own pool already gained the amounts that match both parts
			tAmounts = getAddedAmounts(filterComps(tAmounts.tAdd, tEffects.tInjury.tAdd, false));
			tAmounts.tMult, tAmounts.nMult, tAmounts.sMultRound = tBurn.tInjury.tMult, tBurn.tInjury.nMult, tBurn.tInjury.sMultRound;
		end
		nBurnInjury = apply(getReducedInjury(nBurnInjury, tBurn), tAmounts);
	end
	return nOwnInjury, (tPools.HP and nOwnInjury or 0) + nBurnInjury, nBurnInjury, bDicePending;
end

local function getSkullDR(sHitLocation, sInjuryTolerance)
	return ((sHitLocation == "Skull") and not _tNoHeadOrVitals[sInjuryTolerance]) and 2 or 0;
end

-- Incendiary damage adds one linked point of burning damage, with its own DR, location and effects (B433).
-- Returns the injury before and after vulnerability, which is not rounded yet
local function getIncendiaryInjury(tHit, sBurnLocation, tEffects, nDivisor)
	local tBurn = tEffects.tIncendiary or tEffects;
	local nSkullDR = getSkullDR(sBurnLocation, tHit.sInjuryTolerance);
	local nDR = getEffectiveDR(math.max(0, (tHit.nBurnDR or tHit.nDR) + tBurn.nDR + nSkullDR), nDivisor);
	local nIncendiary = roundInjury(math.max(0, 1 - nDR) * InjuryManager.getWoundModifier("burn", sBurnLocation, tHit.sInjuryTolerance));
	if nIncendiary == 0 then
		return 0, 0;
	elseif tBurn.bImmune then
		recordEffectComponents(tEffects.tUsed, tBurn.tImmunity);
		return 0, 0;
	end
	recordEffectComponents(tEffects.tUsed, tBurn.tVuln);
	return nIncendiary, nIncendiary * tBurn.nVuln;
end

function calculateInjury(tHit, tEffects, fnApplyAmounts)
	local sHitLocation, sInjuryTolerance = tHit.sHitLocation, tHit.sInjuryTolerance;
	local tTypes = StringManagerGURPS4e.getDamageKeywords(tHit.sDamageType);
	local tIs = {};
	for _,sType in ipairs(tTypes) do
		tIs[sType] = true;
	end
	local nDamage, bDicePending = applyDamageAmounts(tHit.nDamage, tEffects, tIs.cr and 0 or 1, fnApplyAmounts);

	local nDivisor = applyHardened(tHit.nDivisor, tHit.sHardened);
	local nSkullDR = ignoresSkullAndEye(tTypes) and 0 or getSkullDR(sHitLocation, sInjuryTolerance);
	local nDR = getEffectiveDR(math.max(0, tHit.nDR + tEffects.nDR + nSkullDR), nDivisor);

	local nPenetrating = math.max(0, nDamage - nDR);
	local nBluntTrauma = getBluntTrauma(tHit, tTypes, tIs, nDamage, nDivisor, tEffects.nDR);
	local nWounding = (nBluntTrauma > 0) and 1 or getHighestWoundModifier(tTypes, sHitLocation, sInjuryTolerance);
	local nIncendiary, nBurnInjury = 0, 0;
	local sBurnLocation = tHit.sBurnLocation or sHitLocation;
	if tIs.inc then
		nIncendiary, nBurnInjury = getIncendiaryInjury(tHit, sBurnLocation, tEffects, nDivisor);
	end

	local tPools = tHit.tPools;
	local bOtherPool = (tPools.FP or tPools.CP) and true or false;
	local nOwnInjury, nSharedInjury = 0, nil;
	if tPools.HP or bOtherPool then
		local nUnrounded = nPenetrating * tEffects.nVuln * nWounding;
		nOwnInjury = roundInjury(nUnrounded, tEffects.sVulnRound) + nBluntTrauma;
		nOwnInjury = applyImmunity(nOwnInjury, nBluntTrauma, tEffects);
		if (nOwnInjury > 0) and (nBurnInjury > 0) and (nBluntTrauma == 0) then
			nSharedInjury = getSharedVulnerableInjury(nUnrounded, nBurnInjury, tEffects);
		end
	end
	nBurnInjury = roundInjury(nBurnInjury, (tEffects.tIncendiary or tEffects).sVulnRound);
	local nHPInjury = 0;
	if not bDicePending then
		nOwnInjury, nHPInjury, nBurnInjury, bDicePending = applyInjuryEffects(nOwnInjury, nBurnInjury, nSharedInjury, tPools, tEffects, fnApplyAmounts);
	end
	if bDicePending then
		table.insert(tEffects.tNotes, 1, Interface.getString("ct_damage_note_dicepending"));
	end

	-- The burning point always costs HP, whatever the rest of the hit costs
	local bSeparateHP = bOtherPool and not tPools.HP;
	local nCap = getInjuryCap(bSeparateHP and sBurnLocation or sHitLocation, tHit, tTypes, tIs);
	local bCapped = nCap > 0 and nHPInjury > nCap;
	if bCapped then
		nHPInjury = nCap;
	end

	local nKnockback = 0;
	if not tIs.nkb and ((tIs.cr and (nDamage > 0)) or (tIs.cut and nPenetrating == 0)) then
		nKnockback = getKnockback(nDamage, tIs.dkb, tHit.nST, tHit.nHP);
	end

	return {
		nDamage = nDamage,
		nEffectiveDR = nDR,
		nPenetrating = nPenetrating,
		nWounding = nWounding,
		nIncendiary = nIncendiary,
		nBluntTrauma = nBluntTrauma,
		bCapped = bCapped and not bSeparateHP,
		tPools = { HP = tPools.HP or (tIs.inc and not bOtherPool), FP = tPools.FP, CP = tPools.CP },
		nInjury = bSeparateHP and nOwnInjury or nHPInjury,
		nUncappedInjury = nOwnInjury,
		nSeparateHPInjury = bSeparateHP and nHPInjury or 0,
		nBurnInjury = math.min(nBurnInjury, nHPInjury),
		sBurnLocation = sBurnLocation,
		nKnockback = nKnockback,
		nDivisor = nDivisor,
		bDicePending = bDicePending,
		sNotes = table.concat(tEffects.tNotes, "; "),
	};
end

local function getWoundLocation(sHitLocation, sInjuryTolerance, sDamageType)
	if ((sHitLocation == "Skull") or (sHitLocation == "Eye")) and ignoresSkullAndEye(StringManagerGURPS4e.getDamageKeywords(sDamageType)) then
		return "Torso";
	end
	local bDiffuse = (sInjuryTolerance == "Diffuse");
	if bDiffuse or (sInjuryTolerance == "Homogeneous") then
		if sHitLocation == "Skull" then
			return "Face";
		elseif (sHitLocation == "Vitals") or (sHitLocation == "Groin") then
			return "Torso";
		elseif bDiffuse and _tCrippleDivisor[sHitLocation] then
			return "Torso";
		elseif sHitLocation == "Eye" then
			return "Eye Only";
		end
	elseif not StringManagerGURPS4e.containsAny({ "imp", "pi-", "pi", "pi+", "pi++", "burn" }, sDamageType) then
		if sHitLocation == "Vitals" then
			return "Torso";
		elseif sHitLocation == "Eye" then
			return "Eye Only";
		end
	end
	return sHitLocation;
end

-- An entered injury replaces the hit's own injury. An entered 0 also removes a separate burning point
function setHitResult(tHit, tResult, nOverride)
	tHit.nInjury = nOverride or tResult.nInjury;
	tHit.nUncappedInjury = nOverride or tResult.nUncappedInjury;
	tHit.nHPInjury = (tResult.nSeparateHPInjury > 0) and (nOverride ~= 0) and tResult.nSeparateHPInjury or nil;
	tHit.sBurnLocation = tResult.sBurnLocation;
	tHit.nBurnInjury = tResult.nBurnInjury;
	if nOverride and not tHit.nHPInjury then
		local bOnlyBurn = (tResult.nBurnInjury > 0) and (tResult.nBurnInjury == tResult.nInjury);
		tHit.nBurnInjury = bOnlyBurn and nOverride or math.min(tResult.nBurnInjury, nOverride);
	end
	tHit.tPools = { HP = tResult.tPools.HP or (tHit.nHPInjury ~= nil), FP = tResult.tPools.FP, CP = tResult.tPools.CP };
	tHit.nKnockback = tResult.nKnockback;
	tHit.nIncendiary = tResult.nIncendiary;
	tHit.nBluntTrauma = tResult.nBluntTrauma;
end

local function getPartWoundEffects(nInjury, sDamageType, sHitLocation, sInjuryTolerance, nHP)
	local sLocation = getWoundLocation(sHitLocation, sInjuryTolerance, sDamageType);
	local tResult = { sLocation = sLocation };
	local bNoHeadOrVitals = _tNoHeadOrVitals[sInjuryTolerance];
	local bEye = (sLocation == "Eye") or (sLocation == "Eye Only");
	local nCripple = getCrippleThreshold(sLocation, nHP);
	local nMajorWound = math.floor(nHP / 2) + 1;
	local bEyeBlinded = bEye and (nInjury > math.floor(nHP / 10));

	if nCripple and (nInjury >= nCripple) then
		tResult.bMajorWound = true;
		tResult.bCrippled = true;
		tResult.nKnockdown = 0;
	elseif bEyeBlinded or (nInjury >= nMajorWound) then
		tResult.bMajorWound = true;
		tResult.nKnockdown = not bNoHeadOrVitals and _tKnockdownModifier[sLocation] or 0;
		tResult.bMalesOnly = (sLocation == "Groin");
		if bEyeBlinded then
			tResult.sBlinded = Interface.getString("injury_note_eye");
		elseif (sLocation == "Face") and StringManagerGURPS4e.containsAny({ "cor" }, sDamageType) then
			tResult.sBlinded = Interface.getString((nInjury > nHP) and "injury_note_eye_both" or "injury_note_eye_one");
		end
	elseif not bNoHeadOrVitals and _tHeadAndVitals[sLocation] and (getShockPenalty(nHP, nInjury) > 0) then
		tResult.nKnockdown = 0;
	end
	return tResult;
end

-- The burning point of an incendiary hit wounds like a linked burning attack, and the worse knockdown counts
function getWoundEffects(tWound)
	local sDamageType, sTolerance, nHP = tWound.sDamageType, tWound.sInjuryTolerance, tWound.nHP;
	local tPools = tWound.tPools or InjuryManager.getInjuryPools(sDamageType);
	if not tPools.HP then
		return { sLocation = getWoundLocation(tWound.sHitLocation, sTolerance, sDamageType) };
	end

	local nInjury = tWound.nHPInjury or tWound.nInjury;
	local nBurnInjury = math.min(tWound.nBurnInjury or 0, nInjury);
	local tBurn = (nBurnInjury > 0) and getPartWoundEffects(nBurnInjury, "burn", tWound.sBurnLocation or tWound.sHitLocation, sTolerance, nHP);
	if tBurn and (nBurnInjury == nInjury) then
		return tBurn;
	end
	local tResult = getPartWoundEffects(nInjury, sDamageType, tWound.sHitLocation, sTolerance, nHP);
	if tBurn then
		if tBurn.nKnockdown and (not tResult.nKnockdown or (tBurn.nKnockdown < tResult.nKnockdown)) then
			tResult.nKnockdown, tResult.bMalesOnly = tBurn.nKnockdown, tBurn.bMalesOnly;
			tResult.sLocation = tBurn.sLocation;
		end
		tResult.bMajorWound = tResult.bMajorWound or tBurn.bMajorWound;
		tResult.bCrippled = tResult.bCrippled or tBurn.bCrippled;
		tResult.sBlinded = tResult.sBlinded or tBurn.sBlinded;
	end
	return tResult;
end

local function getKnockdownNote(tWoundEffects, bPreview)
	local nMod = tWoundEffects.nKnockdown;
	local sKnockdown = Interface.getString("injury_note_knockdown");
	if bPreview then
		sKnockdown = string.format(Interface.getString("ct_damage_knockdown"), nMod ~= 0 and string.format("%+d", nMod) or "");
	elseif nMod ~= 0 then
		sKnockdown = string.format(Interface.getString("injury_note_knockdown_modifier"), nMod);
	end
	if tWoundEffects.bMalesOnly then
		sKnockdown = string.format(Interface.getString("injury_note_malesonly"), sKnockdown);
	end
	return sKnockdown;
end

function getInjuryMessage(tWound, sEffectNotes, bPreview)
	local tWoundEffects = InjuryManager.getWoundEffects(tWound);
	local sLocation = tWoundEffects.sLocation;

	local tMessage = {};
	local function add(s)
		table.insert(tMessage, s);
	end

	if (sEffectNotes or "") ~= "" and not bPreview then
		add(sEffectNotes);
	end
	if sLocation == "Skull" and not bPreview then
		add(Interface.getString("injury_note_skulldr"));
	end
	if (math.max(tWound.nInjury, tWound.nHPInjury or 0) > 0) and ((tWound.nIncendiary or 0) > 0) then
		add(Interface.getString("injury_note_incendiary"));
	end
	if (tWound.nInjury > 0) and ((tWound.nBluntTrauma or 0) > 0) then
		add(Interface.getString("ct_damage_blunttrauma"));
	end

	if tWoundEffects.bMajorWound then
		add(Interface.getString("injury_note_majorwound"));
	end
	if tWoundEffects.bCrippled then
		add(string.format(Interface.getString("injury_note_crippled"), sLocation));
	end
	if tWoundEffects.nKnockdown then
		add(getKnockdownNote(tWoundEffects, bPreview));
	end
	if tWoundEffects.sBlinded then
		add(tWoundEffects.sBlinded);
	end

	if tWound.nKnockback > 0 then
		add(string.format(Interface.getString("injury_note_knockback"), tWound.nKnockback));
	end

	if bPreview then
		if sLocation == "Skull" then
			add(Interface.getString("injury_note_skulldr"));
		end
		if (sEffectNotes or "") ~= "" then
			add(sEffectNotes);
		end
		return table.concat(tMessage, " · ");
	end
	return table.concat(tMessage, "; ");
end

--
-- Hits on combatants
--

local _tLocationWords = {
	Eye = { "eye", "eyes", "head" },
	Skull = { "skull", "head", "suit", "all" },
	Face = { "face", "head", "all" },
	Neck = { "neck", "body", "suit", "fullsuit", "all" },
	Torso = { "torso", "body", "chest", "suit", "fullsuit", "all" },
	Vitals = { "vitals", "torso", "body", "chest", "suit", "fullsuit", "all" },
	Groin = { "groin", "body", "suit", "fullsuit", "all" },
	Arm = { "arm", "arms", "limbs", "suit", "fullsuit", "all" },
	Leg = { "leg", "legs", "limbs", "suit", "fullsuit", "all" },
	Hand = { "hand", "hands", "extremities", "suit", "fullsuit", "all" },
	Foot = { "foot", "feet", "extremities", "suit", "fullsuit", "all" },
};

local function isFlexibleDR(sDR)
	return sDR:find("*", 1, true) ~= nil;
end

local function parseDRValues(sDR)
	local tValues = {};
	for sValue in sDR:gmatch("[^/]+") do
		local sNumber = sValue:match("%d+");
		if sNumber then
			table.insert(tValues, tonumber(sNumber));
		end
	end
	return tValues;
end

local function parseDRTypes(sTypes)
	local tEntries = {};
	for sEntry in (sTypes:lower() .. "/"):gmatch("([^/]*)/") do
		local tEntry = {};
		for sType in sEntry:gmatch("[^%s,]+") do
			if (sType ~= "*") and not StringManager.contains(DataCommon.aDamageTypeData, sType) then
				return nil;
			end
			tEntry[sType] = true;
		end
		if not next(tEntry) then
			return nil;
		end
		table.insert(tEntries, tEntry);
	end
	return tEntries;
end

local function coversDamageType(tEntry, tDamageTypes)
	for _,sType in ipairs(tDamageTypes) do
		if tEntry[sType] or tEntry[DataCommon.tDamageTypeAliases[sType]] or (tEntry["pi"] and sType:match("^pi[+-]")) then
			return true;
		end
	end
	return false;
end

local function getDefenseDR(nodeDefense, sDamageType)
	local tValues = parseDRValues(DB.getValue(nodeDefense, "dr", ""));
	local nFirst = tValues[1] or 0;
	local sTypes = StringManager.trim(DB.getValue(nodeDefense, "drtypes", ""));
	if not sDamageType or (#tValues == 0) or ((#tValues == 1) and (sTypes == "")) then
		return nFirst, true;
	end

	local tEntries = parseDRTypes(sTypes);
	if not tEntries or (#tEntries ~= #tValues) then
		return nFirst, false;
	end

	local tDamageTypes = StringManagerGURPS4e.getDamageKeywords(sDamageType:lower());
	local nOther = 0;
	for i,tEntry in ipairs(tEntries) do
		if coversDamageType(tEntry, tDamageTypes) then
			return tValues[i], true;
		elseif tEntry["*"] then
			nOther = tValues[i];
		end
	end
	return nOther, true;
end

local function getArmorDR(nodeActor, sHitLocation, sDamageType)
	local tWords = {};
	for _,s in ipairs(_tLocationWords[sHitLocation or ""] or {}) do
		tWords[s] = true;
	end

	local nDR, nFlexibleDR = 0, 0;
	local tUnmatched = {};
	for _,nodeDefense in ipairs(DB.getChildList(nodeActor, "combat.defenseslist")) do
		local sLocations = DB.getValue(nodeDefense, "locations", ""):lower():gsub("full%s+suit", "fullsuit");
		if sLocations:match("%a") and CharCombatManager.isEntryVisible(nodeActor, nodeDefense) then
			for sWord in sLocations:gmatch("%a+") do
				if tWords[sWord] then
					local nDefenseDR, bMatched = getDefenseDR(nodeDefense, sDamageType);
					nDR = nDR + nDefenseDR;
					if isFlexibleDR(DB.getValue(nodeDefense, "dr", "")) then
						nFlexibleDR = nFlexibleDR + nDefenseDR;
					end
					if not bMatched then
						table.insert(tUnmatched, nodeDefense);
					end
					break;
				end
			end
		end
	end
	return nDR, nFlexibleDR, tUnmatched;
end

function getLocationDR(rActor, sHitLocation, sDamageType)
	sHitLocation = getStruckLocation(sHitLocation, sDamageType);
	local nodeActor = ActorManager.getCreatureNode(rActor);
	local sGeneral = DB.getValue(nodeActor, "combat.dr", "0");

	local nArmor, nFlexible, tUnmatched = getArmorDR(nodeActor, sHitLocation, sDamageType);
	local nTorsoArmor = getArmorDR(nodeActor, "Torso");
	local nUnlisted = math.max(0, StringManagerGURPS4e.toNumber(sGeneral, 0) - nTorsoArmor);

	local nDR = nArmor + nUnlisted;
	local tFlexibleLayers = { nOuterDR = nArmor - nFlexible, nInnerDR = isFlexibleDR(sGeneral) and 0 or nUnlisted };
	local bFlexible = nDR > (tFlexibleLayers.nOuterDR + tFlexibleLayers.nInnerDR);
	return nDR, tUnmatched, bFlexible and tFlexibleLayers or nil;
end

local function getDamageDescriptors(sDamageType, sHitLocation, tAttack)
	local tNames = {};
	local tTypes = StringManagerGURPS4e.splitDamageTypes(sDamageType or "", tNames);
	tTypes.tNames = tNames;
	local tDescriptors = { sHitLocation or "", tAttack.sAttackType or "", tNames = { tAttack.sWeapon or "", tAttack.sMode or "" } };
	for _,sName in ipairs(tNames) do
		table.insert(tDescriptors.tNames, sName);
	end
	for _,sDescriptor in ipairs(tTypes) do
		table.insert(tDescriptors, sDescriptor);
	end
	return tDescriptors, tTypes;
end

-- Skips the effects whose dice were added when the damage was rolled
local function getRolledEffectFilter(sRolledEffects, tUsed)
	if (sRolledEffects or "") == "" then
		return nil;
	end
	local tRolled = {};
	for sKey in sRolledEffects:gmatch("[^;]+") do
		tRolled[sKey] = true;
	end
	return function(tComp)
		local bRolled = tRolled[EffectOngoingManager.getEffectCompKey(tComp)];
		if bRolled and tUsed then
			table.insert(tUsed, tComp);
		end
		return bRolled;
	end;
end

local function setHighestEffect(tResult, tComps, sTag, sNumber, sRound, sOp, sNoteRes)
	local sDefaultRound = EffectManagerGURPS4e.getDefaultRounding(sTag);
	local tHighest = {};
	for _,tComp in ipairs(tComps) do
		local nValue = tComp.mod or 1;
		if tComp.sMultOp then
			nValue = (tComp.sMultOp == sOp) and tComp.nMultValue or (1 / tComp.nMultValue);
		end
		if nValue > tResult[sNumber] then
			tResult[sNumber] = nValue;
			tResult[sRound] = tComp.sRound or sDefaultRound;
			tHighest = { tComp };
		elseif (nValue == tResult[sNumber]) and (nValue > 1) then
			tResult[sRound] = EffectAmountManager.pickRounding(tResult[sRound], tComp.sRound or sDefaultRound);
			table.insert(tHighest, tComp);
		end
	end
	if tResult[sNumber] > 1 then
		local sValue = sOp .. tResult[sNumber];
		if tResult[sRound] ~= sDefaultRound then
			sValue = sValue .. " " .. tResult[sRound];
		end
		table.insert(tResult.tNotes, string.format(Interface.getString(sNoteRes), sValue));
	end
	return tHighest;
end

-- The extra point of an incendiary hit keeps the hit's own damage words
local function getIncendiaryTypes(sDamageType)
	local sTypes = "burn inc";
	for sOwnType in sDamageType:gmatch('"[^"]+"') do
		sTypes = sTypes .. " " .. sOwnType;
	end
	return sTypes;
end

function getTakenEffects(rTarget, rSource, sDamageType, sHitLocation, tAttack, bTrackEffects)
	local tUsed = (bTrackEffects ~= false) and {} or nil;
	local tResult = { nDR = 0, nVuln = 1, nReduce = 1, bImmune = false, tNotes = {}, tUsed = tUsed };
	if not rTarget then
		return tResult;
	end

	tAttack = tAttack or {};
	local tDescriptors, tTypeDescriptors = getDamageDescriptors(sDamageType, sHitLocation, tAttack);
	local tExtra = { bIgnoreExpire = true };

	if StringManager.contains(tTypeDescriptors, "inc") and not StringManager.contains(tTypeDescriptors, "burn") then
		tResult.tIncendiary = InjuryManager.getTakenEffects(rTarget, rSource, getIncendiaryTypes(sDamageType), tAttack.sBurnLocation or sHitLocation, tAttack, bTrackEffects);
		recordEffectComponents(tUsed, tResult.tIncendiary.tUsed);
	end

	local fnAlreadyRolled = getRolledEffectFilter(tAttack.sRolledEffects, tUsed);
	tResult.tDamage = EffectQueryManagerGURPS4e.getEffectAmounts(rTarget, EffectManagerGURPS4e.TAG_DAMAGE_AGAINST, tDescriptors, rSource, tExtra, nil, fnAlreadyRolled);

	local tImmunity = EffectQueryManagerGURPS4e.getEffectComps(rTarget, EffectManagerGURPS4e.TAG_IMMUNE, tTypeDescriptors, rSource, tExtra);
	if #tImmunity > 0 then
		tResult.bImmune = true;
		tResult.tImmunity = tImmunity;
		table.insert(tResult.tNotes, Interface.getString("injury_note_immune"));
		return tResult;
	end

	local tPools = InjuryManager.getInjuryPools(sDamageType);
	local bNoInjury = not tPools.HP and not tPools.FP and not tPools.CP;
	-- A dose of radiation gets through whatever the DR is (B105)
	local bSpendDR = not bNoInjury or not StringManager.contains(tTypeDescriptors, "rad");
	local nDR = EffectQueryManagerGURPS4e.getEffectModifier(rTarget, EffectManagerGURPS4e.TAG_DR, tDescriptors, rSource, tExtra);
	if nDR ~= 0 then
		tResult.nDR = nDR;
		table.insert(tResult.tNotes, string.format(Interface.getString("injury_note_dr"), string.format("%+g", nDR)));
		if tUsed and bSpendDR then
			for _,tComp in ipairs(EffectQueryManagerGURPS4e.getEffectComps(rTarget, EffectManagerGURPS4e.TAG_DR, tDescriptors, rSource, tExtra)) do
				if (tComp.mod or 0) ~= 0 then
					table.insert(tUsed, tComp);
				end
			end
		end
	end

	-- Damage that causes no injury of its own does not meet the effects on injury
	if bNoInjury then
		return tResult;
	end

	local tVuln = EffectQueryManagerGURPS4e.getEffectComps(rTarget, EffectManagerGURPS4e.TAG_VULN, tDescriptors, rSource, tExtra);
	tResult.tVuln = setHighestEffect(tResult, tVuln, EffectManagerGURPS4e.TAG_VULN, "nVuln", "sVulnRound", "x", "injury_note_vulnerable");
	local tReduce = EffectQueryManagerGURPS4e.getEffectComps(rTarget, EffectManagerGURPS4e.TAG_DMGRED, tDescriptors, rSource, tExtra);
	tResult.tReduce = setHighestEffect(tResult, tReduce, EffectManagerGURPS4e.TAG_DMGRED, "nReduce", "sReduceRound", "/", "injury_note_reduction");

	tResult.tInjury = EffectQueryManagerGURPS4e.getEffectAmounts(rTarget, EffectManagerGURPS4e.TAG_INJURY_AGAINST, tDescriptors, rSource, tExtra);
	if rSource then
		EffectQueryManagerGURPS4e.getEffectAmounts(rSource, EffectManagerGURPS4e.TAG_INJURY, tDescriptors, rTarget, tExtra, tResult.tInjury);
	end

	return tResult;
end

local function calculateEffectAmounts(nodeDamage, nValue, tAmounts, nMin)
	if not tAmounts then
		return nValue;
	end

	local tDiceComps = {};
	for _,tComp in ipairs(tAmounts.tAdd) do
		if #(tComp.dice or {}) > 0 then
			table.insert(tDiceComps, tComp);
		end
	end
	local nAdded, sMult, tMissing;
	if (#tDiceComps > 0) or (tAmounts.nAdd ~= 0) then
		local nDice;
		nDice, tMissing = EffectOngoingManager.getHitEffectDiceTotal(nodeDamage, tDiceComps);
		nAdded = EffectAmountManager.roundValue(nValue + tAmounts.nAdd + nDice, tAmounts.sAddRound) - nValue;
		nValue = math.max(0, nValue + nAdded);
		if (nAdded == 0) and (#tDiceComps == 0) then
			nAdded = nil;
		end
	end

	if #tAmounts.tMult > 0 then
		sMult = EffectAmountManager.getAmountsMultiplierText(tAmounts);
		if nValue > 0 then
			nValue = math.max(nMin or 0, EffectAmountManager.roundValue(nValue * tAmounts.nMult, tAmounts.sMultRound));
		end
	end
	return nValue, nAdded, sMult, tMissing;
end

-- Fills in the armor's DR. The burning point of an incendiary hit has its own DR until the GM enters one
function setLocationDR(nodeDamage, rTarget, sHitLocation)
	local sDamageType = DB.getValue(nodeDamage, "damagetype", "");
	local nDR,_,tFlexibleLayers = InjuryManager.getLocationDR(rTarget, sHitLocation, sDamageType);
	local bChanged = DB.getValue(nodeDamage, "dr", 0) ~= nDR;
	if isIncendiary(sDamageType) then
		DB.setValue(nodeDamage, "burndr", "number", (InjuryManager.getLocationDR(rTarget, sHitLocation, "burn")));
	end
	DB.setValue(nodeDamage, "calculateddr", "number", nDR);
	DB.setValue(nodeDamage, "flexible", "number", tFlexibleLayers and 1 or 0);
	DB.setValue(nodeDamage, "dr", "number", nDR);
	return bChanged;
end

local function getBurnDR(nodeDamage, nDR)
	if DB.getValue(nodeDamage, "calculateddr", nDR) ~= nDR then
		return nDR;
	end
	return DB.getValue(nodeDamage, "burndr", nDR);
end

local function getStrength(nodeActor)
	local nST = DB.getValue(nodeActor, "attributes.strength", 0);
	return (nST > 0) and nST or CombatManagerGURPS4e.getVehicleST(nodeActor);
end

local function calculateHit(nodeDamage, rTarget, tChoices, bTrackEffects)
	tChoices = tChoices or {
		sHitLocation = DB.getValue(nodeDamage, "hitlocation", "Torso"),
		sHardened = DB.getValue(nodeDamage, "hardened", "None"),
		sInjuryTolerance = DB.getValue(nodeDamage, "injurytolerance", "None"),
	};
	local tHit = {
		nDamage = math.max(0, tonumber(DB.getValue(nodeDamage, "damage", 0)) or 0),
		sDamageType = DB.getValue(nodeDamage, "damagetype", ""),
		nDR = DB.getValue(nodeDamage, "dr", 0),
		nDivisor = DB.getValue(nodeDamage, "armordivisor", 1),
		sHitLocation = tChoices.sHitLocation,
		sHardened = tChoices.sHardened,
		sInjuryTolerance = tChoices.sInjuryTolerance,
		nHP = ActorManagerGURPS4e.getHitPoints(rTarget),
		nST = getStrength(ActorManager.getCreatureNode(rTarget)),
	};
	tHit.sBurnLocation = tHit.sHitLocation;
	tHit.sHitLocation = getStruckLocation(tHit.sHitLocation, tHit.sDamageType);
	tHit.nBurnDR = getBurnDR(nodeDamage, tHit.nDR);
	tHit.tPools = InjuryManager.getInjuryPools(tHit.sDamageType);
	if DB.getValue(nodeDamage, "flexible", 0) == 1 then
		local _,_,tFlexibleLayers = InjuryManager.getLocationDR(rTarget, tHit.sHitLocation, tHit.sDamageType);
		tHit.tFlexibleLayers = tFlexibleLayers or { nOuterDR = 0, nInnerDR = 0 };
	end
	local tAttack = {
		sWeapon = DB.getValue(nodeDamage, "weapon", ""),
		sMode = DB.getValue(nodeDamage, "mode", ""),
		sAttackType = DB.getValue(nodeDamage, "attacktype", ""),
		sRolledEffects = DB.getValue(nodeDamage, "rolledeffects", ""),
		sBurnLocation = tHit.sBurnLocation,
	};
	local rSource = ActorManager.resolveActor(DB.getValue(nodeDamage, "sourcenode", ""));
	local tEffects = InjuryManager.getTakenEffects(rTarget, rSource, tHit.sDamageType, tHit.sHitLocation, tAttack, bTrackEffects);

	local tMissingEffectDice;
	local tResult = InjuryManager.calculateInjury(tHit, tEffects, function(nValue, tAmounts, nMin)
		if tEffects.tUsed and tAmounts then
			recordEffectComponents(tEffects.tUsed, tAmounts.tAdd);
			recordEffectComponents(tEffects.tUsed, tAmounts.tMult);
		end
		local nAdjusted, nAdded, sMult, tMissing = calculateEffectAmounts(nodeDamage, nValue, tAmounts, nMin);
		for _,tComp in ipairs(tMissing or {}) do
			tMissingEffectDice = tMissingEffectDice or {};
			table.insert(tMissingEffectDice, tComp);
		end
		return nAdjusted, nAdded, sMult, tMissing ~= nil;
	end);
	tResult.tMissingEffectDice = tMissingEffectDice;
	return tResult, tHit, tEffects.tUsed, rSource;
end

local function consumeDamageEffects(tUsed)
	local tEffects = {};
	for _,tComp in ipairs(tUsed) do
		local sPath = DB.getPath(tComp.node);
		local tIndices = tEffects[sPath] or {};
		tIndices[tComp.kComp] = true;
		tEffects[sPath] = tIndices;
	end
	for sPath,tIndices in pairs(tEffects) do
		local nodeEffect = DB.findNode(sPath);
		local sApply = EffectVarManager.getEffectVarFromNode(nodeEffect, "sApply", "");
		if sApply ~= "" then
			EffectQueryManagerGURPS4e.spendEffectParts(nodeEffect, tIndices);
		end
	end
end

function queueDamageEntry(rSource, rTarget, rRoll)
	local nodeCT = ActorManager.getCTNode(rTarget);
	if not nodeCT then
		if rTarget and Session.IsHost then
			ChatManager.SystemMessage(string.format(Interface.getString("damage_message_notinct"), ActorManager.resolveDisplayName(rTarget)));
		end
		return;
	end

	local nTotal = DamageManager.limitDamage(rRoll.nTotal or 0, rRoll.sDamageType);
	if (nTotal <= 0) and not isIncendiary(rRoll.sDamageType) then
		return;
	end

	local sHitLocation = "Torso";
	local nodeDamage = DB.createChild(DB.createChild(nodeCT, "damage"));
	DB.setValue(nodeDamage, "sourcenode", "string", ActorManager.getCreatureNodeName(rSource));
	local bPrivateResult = rRoll.bTower or rRoll.bPrivateResult or (rRoll.bPrivateResult == nil and rRoll.bSecret);
	bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget, bPrivateResult);
	DB.setValue(nodeDamage, "privatechat", "number", bPrivateResult and 1 or 0);
	DB.setValue(nodeDamage, "armordivisor", "number", tonumber(rRoll.nDivisor) or 1);
	DB.setValue(nodeDamage, "damagetype", "string", rRoll.sDamageType or "");
	InjuryManager.setLocationDR(nodeDamage, rTarget, sHitLocation);
	DB.setValue(nodeDamage, "hitlocation", "string", sHitLocation);
	DB.setValue(nodeDamage, "weapon", "string", rRoll.sWeapon or "");
	DB.setValue(nodeDamage, "mode", "string", rRoll.sMode or "");
	DB.setValue(nodeDamage, "attacktype", "string", rRoll.sAttackType or "");
	DB.setValue(nodeDamage, "rolledeffects", "string", rRoll.sTargetEffects or "");
	DB.setValue(nodeDamage, "injurytolerance", "string", DB.getValue(nodeCT, "damage_injurytolerance", "None"));
	DB.setValue(nodeDamage, "hardened", "string", DB.getValue(nodeCT, "damage_hardened", "None"));
	DB.setValue(nodeDamage, "damage", "number", nTotal);
	if Session.IsHost then
		WindowManagerGURPS4e.showPendingAction(DB.getPath(nodeDamage), DB.getPath(nodeCT), "sub_damage");
	end
	return nodeDamage;
end

function getDamageTarget(nodeDamage)
	local nodeList = nodeDamage and DB.getParent(nodeDamage);
	if nodeList and (DB.getName(nodeList) == "damage") and CombatManager.isTrackerCT(nodeDamage) then
		local rTarget = ActorManager.resolveActor(DB.getParent(nodeList));
		if rTarget and ActorManager.getCTNode(rTarget) then
			return rTarget;
		end
	end
end

function isDamageEntryPrivate(nodeDamage, rTarget)
	local rSource = ActorManager.resolveActor(DB.getValue(nodeDamage, "sourcenode", ""));
	return ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget, DB.getValue(nodeDamage, "privatechat", 0) == 1);
end

function getInjuryOverride(nodeDamage)
	local nEntered = DB.getValue(nodeDamage, "injury");
	local nCalculated = DB.getValue(nodeDamage, "calculatedinjury", nEntered);
	if nEntered ~= nCalculated or DB.getValue(nodeDamage, "injuryoverride", 0) == 1 then
		return nEntered;
	end
end

function updateCalculatedInjury(nodeDamage, nCalculated)
	if DB.getValue(nodeDamage, "calculatedinjury") == nCalculated then
		return;
	end
	local nOverride = InjuryManager.getInjuryOverride(nodeDamage);
	if nOverride == nCalculated then
		DB.setValue(nodeDamage, "injuryoverride", "number", 1);
	end
	DB.setValue(nodeDamage, "calculatedinjury", "number", nCalculated);
	if nOverride == nil then
		DB.setValue(nodeDamage, "injury", "number", nCalculated);
	end
end

function prepareDamageEntry(nodeDamage, rTarget, tChoices)
	local tResult, tHit, tUsed, rSource = calculateHit(nodeDamage, rTarget, tChoices, not tChoices);
	return {
		node = nodeDamage, nodeCT = ActorManager.getCTNode(rTarget), rSource = rSource,
		tResult = tResult, tHit = tHit, tUsed = tUsed,
	};
end

function applyDamageEntry(nodeDamage, tEntry)
	local rTarget = Session.IsHost and InjuryManager.getDamageTarget(nodeDamage);
	if not rTarget then
		return;
	end
	tEntry = tEntry or InjuryManager.prepareDamageEntry(nodeDamage, rTarget);
	if tEntry.node ~= nodeDamage or tEntry.nodeCT ~= ActorManager.getCTNode(rTarget) or not tEntry.tUsed then
		return;
	end
	local tResult, tHit, tUsed = tEntry.tResult, tEntry.tHit, tEntry.tUsed;
	if tResult.bDicePending then
		EffectOngoingManager.requestHitEffectDice(nodeDamage, rTarget, tResult.tMissingEffectDice);
		ChatManager.SystemMessage(Interface.getString("ct_damage_message_dicepending"));
		return;
	end
	local nOverride = InjuryManager.getInjuryOverride(nodeDamage);
	InjuryManager.setHitResult(tHit, tResult, nOverride);
	tHit.bPrivateResult = InjuryManager.isDamageEntryPrivate(nodeDamage, rTarget);
	for _,tComp in ipairs(tUsed or {}) do
		if EffectOngoingManager.isEffectCompSecret(tComp) then
			tHit.bPrivateNotes = true;
			break;
		end
	end
	local sMessage = InjuryManager.getInjuryMessage(tHit, tResult.sNotes);
	DB.deleteNode(nodeDamage);
	consumeDamageEffects(tUsed);
	InjuryManager.applyToPools(tEntry.rSource, rTarget, tHit.sDamageType, tHit.nInjury, sMessage, tHit);
end

--
-- Injury and healing applied
--

local _tPoolOrder = { "HP", "FP", "CP" };

function applyToPools(rSource, rTarget, sDamageType, nInjury, sMessage, tWound)
	local tPools = tWound and tWound.sDamageType == sDamageType and tWound.tPools or InjuryManager.getInjuryPools(sDamageType);
	if tWound then
		tWound.sDamageType = sDamageType;
		tWound.tPools = tPools;
		tWound.bIncludesInjury = tPools.HP or tPools.FP;
	end
	local bReported = false;
	for _,sPool in ipairs(_tPoolOrder) do
		if tPools[sPool] and InjuryManager.getPoolLevels(rTarget, sPool) then
			local nPoolInjury = tWound and ((sPool == "HP") and tWound.nHPInjury or (sPool ~= "HP") and tWound.nUncappedInjury) or nInjury;
			InjuryManager.applyInjury(rSource, rTarget, sPool, nPoolInjury, sMessage, tWound);
			bReported = true;
		end
	end
	-- Affliction, toxic radiation and fatigue on a vehicle cost no pool
	if not bReported then
		InjuryManager.applyInjury(rSource, rTarget, "HP", 0, sMessage, tWound);
	end
end

local function applyPoolLoss(rSource, rTarget, sPool, nInjury, sMessage, tWound, bPrivateResult, rHealer, bPayment)
	local nBefore, nAfter;
	if sPool == "CP" then
		local nodeCT = ActorManager.getCTNode(rTarget);
		if not nodeCT then
			return;
		end
		nBefore = DB.getValue(nodeCT, "controlpoints", 0);
		nAfter = math.max(nBefore + nInjury, 0);
		DB.setValue(nodeCT, "controlpoints", "number", nAfter);
	else
		local bApplied;
		bApplied, nBefore, nAfter = InjuryManager.addToPool(rTarget, sPool, nInjury);
		if not bApplied then
			return;
		end
	end

	local tApplyData = {
		sPool = sPool,
		bHealing = nInjury < 0,
		nBefore = nBefore,
		nAfter = nAfter,
		nDelta = nAfter - nBefore,
		tHit = tWound,
		sNotes = sMessage,
		rHealer = rHealer,
		bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget, bPrivateResult or (tWound and tWound.bPrivateResult)),
		bPrivateNotes = tWound and tWound.bPrivateNotes,
		bPayment = bPayment,
	};
	RollPresentationManager.present("injury result", ActionsManagerGURPS4e.outputInjuryResult, rSource, rTarget, tApplyData);
	GameManager.callEventFunctions("onInjuryPostApply", rSource, rTarget, tApplyData);
end

function applyInjury(rSource, rTarget, sPool, nInjury, sMessage, tWound, bPrivateResult, rHealer)
	if not rSource and not rTarget then
		return;
	end
	local nLoss, nFatigueInjury = nInjury, 0;
	if sPool == "FP" then
		nLoss, nFatigueInjury = InjuryManager.getFatigueLoss(rTarget, nInjury);
	end
	if (nLoss ~= 0) or (nFatigueInjury == 0) then
		applyPoolLoss(rSource, rTarget, sPool, nLoss, sMessage, tWound, bPrivateResult, rHealer);
	end
	if nFatigueInjury > 0 then
		applyPoolLoss(rSource, rTarget, "HP", nFatigueInjury, Interface.getString("damage_note_fatigueinjury"), nil,
			bPrivateResult or (tWound and tWound.bPrivateResult));
	end
end

function applyPayment(rActor, sPool, nCost, sMessage, bPrivateResult, rCollector)
	if sPool == "HP" then
		applyPoolLoss(nil, rActor, sPool, nCost, sMessage, nil, bPrivateResult, rCollector, true);
	else
		InjuryManager.applyInjury(nil, rActor, sPool, nCost, sMessage, nil, bPrivateResult, rCollector);
	end
end

function applyShock(rActor, nInjury)
	if not InjuryManager.hasAutoConditions() or not ActorManager.getCTNode(rActor) then
		return;
	end
	if EffectQueryManagerGURPS4e.hasImmunity(rActor, { SHOCK_EFFECT }) then
		return;
	end

	local nShock = getShockPenalty(ActorManagerGURPS4e.getHitPoints(rActor), nInjury);
	if nShock <= 0 then
		return;
	end

	local nGMOnly = 0;
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, SHOCK_EFFECT, true)) do
		for _,sComp in ipairs(EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))) do
			local tCompData = EffectManager.parseEffectCompSimple(sComp);
			if tCompData.type == EffectManagerGURPS4e.TAG_CHECK then
				nShock = nShock - tCompData.mod;
				break;
			end
		end
		nGMOnly = math.max(nGMOnly, EffectVarManager.getEffectVarFromNode(nodeEffect, "nGMOnly", 0));
		EffectManager.removeEffectByNode(rActor, nodeEffect);
	end
	nShock = math.min(nShock, InjuryManager.SHOCK_MAX);

	EffectManagerGURPS4e.addAutoEffect(rActor,
		string.format("%s; %s-%d; STACK", SHOCK_EFFECT, DataCommon.DX_IQ_PENALTY, nShock),
		EffectManagerGURPS4e.EXPIRATION_DECENDNEXT, nGMOnly);
end

--
-- HP and FP pools
--

local _tPools = {
	HP = { sMax = "hitpoints", sLost = "injury", sCurrent = "hps", sStatus = "hpstatus" },
	FP = { sMax = "fatiguepoints", sLost = "fatigue", sCurrent = "fps", sStatus = "fpstatus" },
};
local _tFieldPools = { hitpoints = "HP", injury = "HP", fatiguepoints = "FP", fatigue = "FP" };
local _tPoolWrite;
local _tWaitingPools = {};

local function hasPool(rActor, sPool)
	if not _tPools[sPool] then
		return false;
	end
	if ActorManager.isPC(rActor) then
		return true;
	end
	if not ActorManager.getCTNode(rActor) then
		return false;
	end
	if ActorManager.isRecordType(rActor, "vehicle") then
		return (sPool == "HP");
	end
	return ActorManager.isRecordType(rActor, "npc");
end

function getFatigueLoss(rActor, nLoss)
	local nMax = hasPool(rActor, "FP") and GameManager.getRecordFieldValue(rActor, _tPools.FP.sMax, 0) or 0;
	if (nLoss <= 0) or (nMax <= 0) or not OptionsManager.isOption(InjuryManager.OPTION_FATIGUE_INJURY, "on") then
		return nLoss, 0;
	end
	local nLost = math.max(0, GameManager.getRecordFieldValue(rActor, _tPools.FP.sLost, 0));
	return math.max(0, math.min(nLoss, 2 * nMax - nLost)), math.max(0, math.min(nLoss, nLost + nLoss - nMax));
end

function getDamagePreview(rActor, sDamageType, nInjury, tPools, nUncappedInjury, nHPInjury)
	tPools = tPools or InjuryManager.getInjuryPools(sDamageType);
	local tLosses = { HP = tPools.HP and (nHPInjury or nInjury), FP = tPools.FP and (nUncappedInjury or nInjury), CP = tPools.CP and (nUncappedInjury or nInjury) };
	if tLosses.FP then
		local nFatigueInjury;
		tLosses.FP, nFatigueInjury = InjuryManager.getFatigueLoss(rActor, tLosses.FP);
		if nFatigueInjury > 0 then
			tLosses.HP = (tLosses.HP or 0) + nFatigueInjury;
		end
	end
	local tPreview = {};
	for _,sPool in ipairs(_tPoolOrder) do
		local nLoss = tLosses[sPool];
		if nLoss then
			local nBefore, nAfter, nMax;
			if sPool == "CP" then
				nBefore = DB.getValue(ActorManager.getCTNode(rActor), "controlpoints", 0);
				nAfter = math.max(0, nBefore + nLoss);
			elseif hasPool(rActor, sPool) then
				local tPool = _tPools[sPool];
				nMax = GameManager.getRecordFieldValue(rActor, tPool.sMax, 0);
				local nLost = GameManager.getRecordFieldValue(rActor, tPool.sLost, 0);
				nBefore = nMax - math.max(0, nLost);
				nAfter = nMax - math.max(0, nLost + nLoss);
			end
			if nBefore then
				table.insert(tPreview, { sPool = sPool, nBefore = nBefore, nAfter = nAfter, nMax = nMax });
			end
		end
	end
	return tPreview;
end

function formatDamageProjection(tPool)
	return string.format(Interface.getString("ct_damage_projection"), tPool.sPool, tPool.nBefore, tPool.nAfter);
end

local function setPoolField(rActor, sKey, sType, vValue)
	if GameManager.getRecordFieldValue(rActor, sKey) ~= vValue then
		GameManager.setRecordFieldValue(rActor, sKey, sType, vValue);
	end
end

local function getPoolThreshold(rActor, sPool)
	if sPool == "FP" then
		return ActorManagerGURPS4e.getFPStatusThreshold(rActor);
	end
	return ActorManagerGURPS4e.getHPStatusThreshold(rActor);
end

function isApplyingHPInjury(rActor)
	return _tPoolWrite ~= nil and _tPoolWrite.bHPInjury and ActorManager.isEqual(_tPoolWrite.rActor, rActor);
end

function getPoolLevels(rActor, sPool)
	if sPool == "CP" then
		local nodeCT = ActorManager.getCTNode(rActor);
		if nodeCT then
			return DB.getValue(nodeCT, "controlpoints", 0), math.huge, false;
		end
	end
	if not hasPool(rActor, sPool) then
		return nil;
	end
	local nMax = GameManager.getRecordFieldValue(rActor, _tPools[sPool].sMax, 0);
	return nMax - math.max(0, GameManager.getRecordFieldValue(rActor, _tPools[sPool].sLost, 0)), nMax, true;
end

function addToPool(rActor, sPool, nAmount)
	if not hasPool(rActor, sPool) then
		return false;
	end
	local sLost = _tPools[sPool].sLost;
	local nBefore = GameManager.getRecordFieldValue(rActor, sLost, 0);
	local nAfter = math.max(nBefore + nAmount, 0);
	local tPrevious = _tPoolWrite;
	_tPoolWrite = { rActor = rActor, bHPInjury = (sPool == "HP") and (nAmount > 0) };
	setPoolField(rActor, sLost, "number", nAfter);
	_tPoolWrite = tPrevious;
	return true, nBefore, nAfter;
end

function addFatigue(rActor, nAmount)
	local nLoss, nFatigueInjury = InjuryManager.getFatigueLoss(rActor, nAmount);
	InjuryManager.addToPool(rActor, "FP", nLoss);
	if nFatigueInjury > 0 then
		InjuryManager.applyInjury(nil, rActor, "HP", nFatigueInjury, Interface.getString("damage_note_fatigueinjury"));
	end
end

local function updatePoolConditions(rActor, sPool)
	if EffectManager.isDelayedUpdate() then
		table.insert(_tWaitingPools, { rActor = rActor, sPool = sPool });
		return;
	end
	local bRefreshed = ActorManagerGURPS4e.updateHalfMoveDodge(rActor);
	if sPool == "FP" then
		ActorManagerGURPS4e.updateLowFatigue(rActor);
		return;
	end
	ActionInjury.onHitPointsChanged(rActor);
	if not bRefreshed then
		ActorManagerGURPS4e.onHitPointsChanged(rActor);
	end
end

function onEffectsReady()
	if EffectManager.isDelayedUpdate() then
		return;
	end
	local tWaiting = _tWaitingPools;
	_tWaitingPools = {};
	for _,tPool in ipairs(tWaiting) do
		updatePoolConditions(tPool.rActor, tPool.sPool);
	end
end

function updatePool(v, sPool)
	local rActor = ActorManager.resolveActor(v);
	if not hasPool(rActor, sPool) then
		return;
	end

	local tPool = _tPools[sPool];
	local nMax = GameManager.getRecordFieldValue(rActor, tPool.sMax, 0);
	local nLost = math.max(GameManager.getRecordFieldValue(rActor, tPool.sLost, 0), 0);
	setPoolField(rActor, tPool.sCurrent, "number", nMax - nLost);
	setPoolField(rActor, tPool.sStatus, "string", getPoolThreshold(rActor, sPool));
	updatePoolConditions(rActor, sPool);
end

function updatePools(v)
	InjuryManager.updatePool(v, "HP");
	InjuryManager.updatePool(v, "FP");
end

function onPoolFieldChanged(nodeField)
	local nodeActor = DB.getParent(nodeField);
	if DB.getName(nodeActor) == "attributes" then
		nodeActor = DB.getParent(nodeActor);
	end
	InjuryManager.updatePool(nodeActor, _tFieldPools[DB.getName(nodeField)]);
end

--
-- Healing
--

function getCurrentInjury(rActor, sPool)
	if sPool == "FP" then
		return ActorManagerGURPS4e.getFatigue(rActor);
	end
	return ActorManagerGURPS4e.getInjury(rActor);
end

function applyHealing(rActor, sPool, nHeal, sLabel, bPrivateResult, rHealer)
	local nCurrent = InjuryManager.getCurrentInjury(rActor, sPool);
	local nApply = math.min(nHeal or 0, nCurrent);
	if nApply <= 0 then
		return;
	end
	InjuryManager.applyInjury(nil, rActor, sPool, -nApply, sLabel, nil, bPrivateResult, rHealer);
end
