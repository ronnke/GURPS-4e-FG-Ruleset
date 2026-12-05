--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_APPLYINJ = "applyinj";
-- "GURPS: Apply Automatic Conditions"; the key is from when the option was for Shock alone
OPTION_AUTO_CONDITIONS = "AUTOSHOCK";

function onInit()
	OOBManager.registerOOBMsgHandler(InjuryManagerGURPS4e.OOB_MSGTYPE_APPLYINJ, InjuryManagerGURPS4e.handleApplyInjury);
end

function onTabletopInit()
	if not Session.IsHost then
		return;
	end
	for _,sField in ipairs({ "hitpoints", "injury", "fatiguepoints", "fatigue" }) do
		DB.addHandler("charsheet.*.attributes." .. sField, "onUpdate", InjuryManagerGURPS4e.onPoolFieldChanged);
	end
	-- A combatant's injury and fatigue are first written when it is first hurt
	for _,sField in ipairs({ "attributes.hitpoints", "injury", "attributes.fatiguepoints", "fatigue" }) do
		CombatManager.addAllCombatantFieldChangeHandler(sField, "onAdd", InjuryManagerGURPS4e.onPoolFieldChanged);
		CombatManager.addAllCombatantFieldChangeHandler(sField, "onUpdate", InjuryManagerGURPS4e.onPoolFieldChanged);
	end
	OptionsManager.registerCallback(InjuryManagerGURPS4e.OPTION_AUTO_CONDITIONS, InjuryManagerGURPS4e.onAutoConditionsOptionChanged);
end

-- Shock, Fatigued, Half Move & Dodge, Dead at -5xHP and Destroyed at -10xHP. On unless the option is set to Off
function hasAutoConditions()
	return OptionsManager.getOption(InjuryManagerGURPS4e.OPTION_AUTO_CONDITIONS) ~= "off";
end

-- Fatigued and Half Move & Dodge follow the option at once; Dead and Destroyed are added with it on, and left with it off
function onAutoConditionsOptionChanged()
	for _,nodeCT in pairs(CombatManager.getCombatantNodes() or {}) do
		ActorManagerGURPS4e.updateHalfMoveDodge(nodeCT);
		ActorManagerGURPS4e.updateLowFatigue(nodeCT);
		ActionInjuryRoll.onHitPointsChanged(nodeCT);
	end
end

function handleApplyInjury(msgOOB)
	if not Session.IsHost then
		return;
	end

	local rSource = ActorManager.resolveActor(msgOOB.sSourceNode);
	local rTarget = ActorManager.resolveActor(msgOOB.sTargetNode);
	if not rTarget then
		return;
	end

	InjuryManagerGURPS4e.applyToPools(rSource, rTarget, msgOOB.sDamageType, tonumber(msgOOB.nInjury) or 0, msgOOB.sMessage or "",
		{ sHitLocation = msgOOB.sHitLocation, sInjuryTolerance = msgOOB.sInjuryTolerance });
end

--
-- Rules: values in, values out, nothing here touches the database
--

-- Tags that change how a hit works but name no injury pool
local _tModifierTypes = { dkb = true, nkb = true, dbt = true, nbt = true, ex = true, exp = true, inc = true, frag = true, sur = true };

local _tToleranceOptions = {
	Diffuse = { noBrain = true, noVitals = true, noBlood = true },
	Homogeneous = { noBrain = true, noVitals = true },
};

local _tHardenedStep = { [0] = 100, [100] = 10, [10] = 5, [5] = 3, [3] = 2, [2] = 1 };

local _tCrippleDivisor = { Arm = 2, Leg = 2, Hand = 3, Foot = 3 };

local _tSmallWoundTypes = { imp = true, ["pi-"] = true, pi = true, ["pi+"] = true, ["pi++"] = true };

-- Tags that carry no damage of their own
local _tTagOnlyTypes = { dkb = true, nkb = true, dbt = true, nbt = true, sur = true };

local _tHeadAndVitals = { Skull = true, Face = true, Eye = true, ["Eye Only"] = true, Vitals = true };

-- Modifier to the knockdown roll for a major wound (B420); the groin's is for males only
local _tMajorWoundKnockdown = { Skull = -10, Eye = -10, Face = -5, Vitals = -5, ["Eye Only"] = -5, Groin = -5 };

function getInjuryPools(sDamageType)
	local tPools = { HP = false, FP = false, CP = false };
	local bAffliction = false;

	for _, sType in ipairs(StringManagerGURPS4e.splitDamageTypes(sDamageType or "")) do
		sType = sType:lower();
		if sType == "fat" then
			tPools.FP = true;
		elseif sType == "con" then
			tPools.CP = true;
		elseif sType == "aff" then
			bAffliction = true;
		elseif not _tModifierTypes[sType] then
			tPools.HP = true;
		end
	end

	if not tPools.HP and not tPools.FP and not tPools.CP and not bAffliction then
		tPools.HP = true;
	end

	return tPools;
end

-- A location the target lacks counts as "Other"
function getWoundModifier(sDamageType, sHitLocation, sInjuryTolerance, tOptions)
	tOptions = tOptions or {};
	if tOptions.noBrain and (sHitLocation == "Skull") then
		sHitLocation = "Other";
	elseif tOptions.noBrain and (sHitLocation == "Eye") then
		sHitLocation = "Face";
	end
	if (tOptions.noHead and ((sHitLocation == "Skull") or (sHitLocation == "Face")))
		or (tOptions.noEyes and (sHitLocation == "Eye"))
		or (tOptions.noNeck and (sHitLocation == "Neck"))
		or (tOptions.noVitals and (sHitLocation == "Vitals")) then
		sHitLocation = "Other";
	end

	local tByLocation = DataCommon.aWoundsData[sDamageType];
	local tByTolerance = tByLocation and (tByLocation[sHitLocation] or tByLocation["Other"] or tByLocation["All"]);
	return tByTolerance and tByTolerance[sInjuryTolerance] or 1;
end

-- Each level of Hardened lowers an armor divisor above 1 by one step
function applyHardened(nDivisor, sHardened)
	for _ = 1, tonumber(sHardened) or 0 do
		nDivisor = _tHardenedStep[nDivisor] or nDivisor;
	end
	return nDivisor;
end

-- The injury that cripples a limb or extremity
local function getCrippleThreshold(sHitLocation, nHP)
	local nDivisor = _tCrippleDivisor[sHitLocation];
	return nDivisor and (math.floor(nHP / nDivisor) + 1);
end

-- The most injury one hit can do, 0 for no limit: a crippled limb, or to a Diffuse target 1 from impaling or piercing and 2 from anything else
local function getInjuryCap(tHit, tTypes, tIs)
	if tHit.sInjuryTolerance ~= "Diffuse" then
		return getCrippleThreshold(tHit.sHitLocation, tHit.nHP) or 0;
	end
	if tIs.ex or tIs.exp then
		return 0;
	end
	local bSmallWound = false;
	for _, sType in ipairs(tTypes) do
		if _tSmallWoundTypes[sType] then
			bSmallWound = true;
		elseif not _tTagOnlyTypes[sType] then
			return 2;
		end
	end
	return bSmallWound and 1 or 2;
end

local function getHighestWoundModifier(tTypes, sHitLocation, sInjuryTolerance, tOptions)
	local nHighest = nil;
	for _, sType in ipairs(tTypes) do
		if DataCommon.aWoundsData[sType] then
			local nModifier = InjuryManagerGURPS4e.getWoundModifier(sType, sHitLocation, sInjuryTolerance, tOptions);
			if not nHighest or (nModifier > nHighest) then
				nHighest = nModifier;
			end
		end
	end
	return nHighest or 1;
end

-- A divisor of 0 ignores DR; one below 1 treats no DR as DR 1
local function getEffectiveDR(nDR, nDivisor)
	if nDivisor == 0 then
		return 0;
	elseif (nDivisor < 1) and (nDR <= 0) then
		return 1;
	end
	return math.floor(nDR / nDivisor);
end

-- Any injury up to 1 is 1
local function roundInjury(nInjury)
	return ((nInjury > 0) and (nInjury <= 1)) and 1 or math.floor(nInjury);
end

-- Knockback in yards; a target with no ST resists with HP
local function getKnockback(nDamage, bDouble, nST, nHP)
	local nResistance = math.max(3, (nST > 0) and nST or nHP) - 2;
	return math.floor((bDouble and (nDamage * 2) or nDamage) / nResistance);
end

-- Shock (B419): -1 per HP of injury, or per HP/10 at 20 HP or more
local function getShockPenalty(nHP, nInjury)
	local nPerPenalty = (nHP >= 20) and math.floor(nHP / 10) or 1;
	return math.floor((nInjury or 0) / nPerPenalty);
end

-- Full multiples of HP below zero: 1 at -1xHP, 2 at -2xHP
function getMultiplesBelowZero(nHP, nLost)
	if nHP <= 0 then
		return 0;
	end
	return math.max(0, math.floor(nLost / nHP) - 1);
end

-- Death checks (B419): one on reaching -1xHP and one for each further multiple; at -5xHP death is certain
DEATH_MULTIPLE = 5;
function getDeathChecks(nHP, nLostBefore, nLostAfter)
	local nBefore = InjuryManagerGURPS4e.getMultiplesBelowZero(nHP, nLostBefore);
	local nAfter = InjuryManagerGURPS4e.getMultiplesBelowZero(nHP, nLostAfter);
	if nAfter >= InjuryManagerGURPS4e.DEATH_MULTIPLE then
		return 0, (nBefore < InjuryManagerGURPS4e.DEATH_MULTIPLE);
	end
	return math.max(0, nAfter - nBefore), false;
end

-- At -10xHP the body is destroyed (B423)
DESTROYED_MULTIPLE = 10;

-- The roll to stay conscious at 0 HP or less (B419): -1 per full multiple of HP below zero; nil above 0 HP
function getConsciousnessModifier(nHP, nLost)
	if (nHP <= 0) or (nLost < nHP) then
		return nil;
	end
	return 0 - InjuryManagerGURPS4e.getMultiplesBelowZero(nHP, nLost);
end

function calculateInjury(tHit, tEffects, fnApplyAmounts)
	local sHitLocation, sInjuryTolerance = tHit.sHitLocation, tHit.sInjuryTolerance;
	local tOptions = _tToleranceOptions[sInjuryTolerance] or {};
	local tTypes = StringManagerGURPS4e.splitDamageTypes(tHit.sDamageType);
	local tIs = {};
	for _, sType in ipairs(tTypes) do
		tIs[sType] = true;
	end
	local tNotes = tEffects.tNotes;

	-- @DMG adds, then multiplies; dividing leaves at least 1 damage, or 0 for crushing
	local nDamage, bDicePending = tHit.nDamage, false;
	if nDamage > 0 then
		local nAdded, sMult;
		nDamage, nAdded, sMult, bDicePending = fnApplyAmounts(nDamage, tEffects.tDamage, tIs.cr and 0 or 1);
		if sMult then
			table.insert(tNotes, 1, string.format("Damage %s (effect)", sMult));
		end
		if nAdded and not bDicePending then
			table.insert(tNotes, 1, string.format("Damage %+g (effect)", nAdded));
		end
	end

	local nDivisor = InjuryManagerGURPS4e.applyHardened(tHit.nDivisor, tHit.sHardened);
	local nSkullDR = ((sHitLocation == "Skull") and not tOptions.noBrain) and 2 or 0;
	local nDR = getEffectiveDR(tHit.nDR + tEffects.nDR + nSkullDR, nDivisor);

	local nInjury = roundInjury(math.max(0, nDamage - nDR) * getHighestWoundModifier(tTypes, sHitLocation, sInjuryTolerance, tOptions));
	if tIs.inc then
		-- Incendiary adds 1 point of burning damage
		nInjury = nInjury + roundInjury(math.max(0, 1 - nDR) * InjuryManagerGURPS4e.getWoundModifier("burn", sHitLocation, sInjuryTolerance, tOptions));
	end

	if tEffects.bImmune then
		nInjury = 0;
	elseif nInjury > 0 then
		nInjury = EffectManagerGURPS4e.roundValue(nInjury * tEffects.nVuln, tEffects.sVulnRound);
		if tEffects.nReduce > 1 then
			nInjury = math.max(1, EffectManagerGURPS4e.roundValue(nInjury / tEffects.nReduce, tEffects.sReduceRound));
		end
	end
	local bInjured = (nInjury > 0);

	-- INJ and @INJ wait for @DMG dice; they add, then multiply (minimum 1)
	if bInjured and not bDicePending then
		local nAdded, sMult;
		nInjury, nAdded, sMult, bDicePending = fnApplyAmounts(nInjury, tEffects.tInjury, 1);
		if nAdded and not bDicePending then
			table.insert(tNotes, string.format("Injury %+g (effect)", nAdded));
		end
		if sMult then
			table.insert(tNotes, string.format("Injury %s (effect)", sMult));
		end
	end
	if bDicePending then
		table.insert(tNotes, 1, Interface.getString("ct_damage_note_dicepending"));
	end

	local nCap = getInjuryCap(tHit, tTypes, tIs);
	if (nCap ~= 0) and (nInjury >= nCap) then
		nInjury = nCap;
	end

	-- Crushing knocks back whenever it does damage, cutting only when it does no injury
	local nKnockback = 0;
	if not tIs.nkb and ((tIs.cr and (nDamage > 0)) or (tIs.cut and not bInjured)) then
		nKnockback = getKnockback(nDamage, tIs.dkb, tHit.nST, tHit.nHP);
	end

	return {
		nInjury = nInjury,
		nKnockback = nKnockback,
		nDivisor = nDivisor,
		bDicePending = bDicePending,
		sNotes = table.concat(tNotes, "; "),
	};
end

-- Where the wound counts as landing: some targets have no brain or vitals, and only some damage reaches them
local function getWoundLocation(sHitLocation, sInjuryTolerance, sDamageType)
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

-- What a wound does beyond its injury (B420): nKnockdown is the modifier to the knockdown roll, nil when none is due
function getWoundEffects(tWound)
	local sDamageType, nInjury, nHP = tWound.sDamageType, tWound.nInjury, tWound.nHP;
	local sLocation = getWoundLocation(tWound.sHitLocation, tWound.sInjuryTolerance, sDamageType);
	local bEye = (sLocation == "Eye") or (sLocation == "Eye Only");
	local nCripple = getCrippleThreshold(sLocation, nHP);
	local nMajorWound = math.floor(nHP / 2) + 1;
	local nEyeBlinding = math.floor(nHP / 10) + 1;

	local tResult = { sLocation = sLocation };
	if nCripple and (nInjury >= nCripple) then
		tResult.bMajorWound = true;
		tResult.bCrippled = true;
		tResult.nKnockdown = 0;
	elseif nInjury >= nMajorWound then
		tResult.bMajorWound = true;
		tResult.nKnockdown = _tMajorWoundKnockdown[sLocation] or 0;
		tResult.bMalesOnly = (sLocation == "Groin");
		if bEye then
			tResult.sBlinded = "Eye blinded";
		elseif (sLocation == "Face") and StringManagerGURPS4e.containsAny({ "cor" }, sDamageType) then
			tResult.sBlinded = (nInjury > nHP) and "Both eyes blinded" or "One eye blinded";
		end
	elseif _tHeadAndVitals[sLocation] then
		-- A hit to the head or vitals needs enough injury for a shock penalty
		if bEye and (nInjury >= nEyeBlinding) then
			tResult.nKnockdown = 0;
			tResult.sBlinded = "Eye blinded";
		elseif getShockPenalty(nHP, nInjury) > 0 then
			tResult.nKnockdown = 0;
		end
	end
	return tResult;
end

function getInjuryMessage(tWound)
	local tWoundEffects = InjuryManagerGURPS4e.getWoundEffects(tWound);
	local sLocation = tWoundEffects.sLocation;

	local tMessage = {};
	local function add(s)
		table.insert(tMessage, s);
	end

	if sLocation == "Skull" then
		add("Skull DR +2");
	end
	if (tWound.nInjury > 0) and StringManagerGURPS4e.containsAny({ "inc" }, tWound.sDamageType) then
		add("+1 Incendiary damage");
	end

	if tWoundEffects.bMajorWound then
		add("Major Wound");
	end
	if tWoundEffects.bCrippled then
		add(string.format("Crippled (%s)", sLocation));
	end
	if tWoundEffects.nKnockdown then
		local sKnockdown = "Knockdown";
		if tWoundEffects.nKnockdown ~= 0 then
			sKnockdown = string.format("%d Knockdown", tWoundEffects.nKnockdown);
		end
		if tWoundEffects.bMalesOnly then
			sKnockdown = sKnockdown .. " (Males only)";
		end
		add(sKnockdown);
	end
	if tWoundEffects.sBlinded then
		add(tWoundEffects.sBlinded);
	end

	if tWound.nKnockback > 0 then
		add(string.format("Knockback %s yards", tWound.nKnockback));
	end

	return (#tMessage > 0) and (table.concat(tMessage, "; ") .. "; ") or "";
end

--
-- Hits on combatants
--

-- "Body" is torso, vitals and groin (B283); "all" is every location but the eyes
local _tLocationWords = {
	Eye = { "eye", "eyes" },
	Skull = { "skull", "head", "all" },
	Face = { "face", "head", "all" },
	Neck = { "neck", "all" },
	Torso = { "torso", "body", "chest", "all" },
	Vitals = { "vitals", "torso", "body", "chest", "all" },
	Groin = { "groin", "body", "all" },
	Arm = { "arm", "arms", "limbs", "all" },
	Leg = { "leg", "legs", "limbs", "all" },
	Hand = { "hand", "hands", "extremities", "all" },
	Foot = { "foot", "feet", "extremities", "all" },
};

-- Layers of armor add (B286)
local function getArmorDR(nodeActor, sHitLocation)
	local tWords = {};
	for _,s in ipairs(_tLocationWords[sHitLocation or ""] or {}) do
		tWords[s] = true;
	end

	local bHasLocations = false;
	local nDR = 0;
	for _,nodeDefense in ipairs(DB.getChildList(nodeActor, "combat.defenseslist")) do
		local sLocations = DB.getValue(nodeDefense, "locations", ""):lower();
		if (DB.getValue(nodeDefense, "isHidden", 0) == 0) and sLocations:match("%a") then
			bHasLocations = true;
			for sWord in sLocations:gmatch("%a+") do
				if tWords[sWord] then
					nDR = nDR + (tonumber(string.match(DB.getValue(nodeDefense, "dr", ""), "%d+") or "") or 0);
					break;
				end
			end
		end
	end
	return nDR, bHasLocations;
end

-- With locations: the armor covering it plus the DR field's excess over torso armor (trait DR)
function getLocationDR(rActor, sHitLocation)
	local nodeActor = ActorManager.getCreatureNode(rActor);
	local nGeneral = tonumber(string.match(DB.getValue(nodeActor, "combat.dr", "0"), "%-?%d+%.?%d*") or "") or 0;

	local nArmor, bHasLocations = getArmorDR(nodeActor, sHitLocation);
	if not bHasLocations then
		return nGeneral;
	end
	local nTorsoArmor = getArmorDR(nodeActor, "Torso");
	return nArmor + math.max(0, nGeneral - nTorsoArmor);
end

-- Runs on every recalculation of the damage window: effects are not used up and no dice are rolled
function getTakenEffects(rTarget, rSource, sDamageType, sHitLocation, tAttack)
	local tResult = { nDR = 0, nVuln = 1, nReduce = 1, bImmune = false, tNotes = {} };
	if not rTarget then
		return tResult;
	end

	-- IMMUNE matches damage types only; other tags also match hit location, weapon, mode and attack type
	local tTypeDescriptors = StringManagerGURPS4e.splitDamageTypes(sDamageType or "");
	tAttack = tAttack or {};
	local tDescriptors = { sHitLocation or "", tAttack.sAttackType or "", tAttack.sWeapon or "", tAttack.sMode or "" };
	for _, dt in ipairs(tTypeDescriptors) do
		table.insert(tDescriptors, dt);
	end
	local tExtra = { bIgnoreExpire = true };

	-- The highest VULN multiplier or DMGRED divisor above 1 ("VULN: 2" and "VULN: x2" are the same)
	local function setHighestEffect(sTag, sNumber, sRound, sOp, sNoteFormat)
		for _, tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rTarget, sTag, tDescriptors, rSource, tExtra)) do
			local nValue = tComp.mod or 1;
			if tComp.sMultOp then
				nValue = (tComp.sMultOp == sOp) and tComp.nMultValue or (1 / tComp.nMultValue);
			end
			if nValue > tResult[sNumber] then
				tResult[sNumber] = nValue;
				tResult[sRound] = tComp.sRound;
			elseif (nValue == tResult[sNumber]) and (nValue > 1) then
				tResult[sRound] = EffectManagerGURPS4e.pickRounding(tResult[sRound], tComp.sRound);
			end
		end
		if tResult[sNumber] > 1 then
			local sNote = string.format(sNoteFormat, tResult[sNumber]);
			if tResult[sRound] and (tResult[sRound] ~= "down") then
				sNote = sNote:gsub(" %(effect%)$", string.format(" %s (effect)", tResult[sRound]));
			end
			table.insert(tResult.tNotes, sNote);
		end
	end

	-- @DMG counts for an immune target too, as knockback is worked out from the damage
	local tRolled = {};
	for sKey in (tAttack.sRolledEffects or ""):gmatch("[^;]+") do
		tRolled[sKey] = true;
	end
	tResult.tDamage = EffectManagerGURPS4e.getEffectAmounts(rTarget, EffectManagerGURPS4e.TAG_DAMAGE_AGAINST, tDescriptors, rSource, tExtra, nil,
		function(tComp) return tRolled[EffectManagerGURPS4e.getEffectCompKey(tComp)]; end);

	if #EffectManagerGURPS4e.getEffectComps(rTarget, EffectManagerGURPS4e.TAG_IMMUNE, tTypeDescriptors, rSource, tExtra) > 0 then
		tResult.bImmune = true;
		table.insert(tResult.tNotes, "Immune (effect)");
		return tResult;
	end

	local nDR, nCount = EffectManagerGURPS4e.getEffectModifier(rTarget, EffectManagerGURPS4e.TAG_DR, tDescriptors, rSource, tExtra);
	if nCount > 0 and nDR ~= 0 then
		tResult.nDR = nDR;
		table.insert(tResult.tNotes, string.format("DR %+g (effect)", nDR));
	end

	setHighestEffect(EffectManagerGURPS4e.TAG_VULN, "nVuln", "sVulnRound", "x", "Vulnerable x%s (effect)");
	setHighestEffect(EffectManagerGURPS4e.TAG_DMGRED, "nReduce", "sReduceRound", "/", "Damage Reduction /%s (effect)");

	-- INJ needs an attacker, which ongoing damage does not have
	tResult.tInjury = EffectManagerGURPS4e.getEffectAmounts(rTarget, EffectManagerGURPS4e.TAG_INJURY_AGAINST, tDescriptors, rSource, tExtra);
	if rSource then
		EffectManagerGURPS4e.getEffectAmounts(rSource, EffectManagerGURPS4e.TAG_INJURY, tDescriptors, rTarget, tExtra, tResult.tInjury);
	end

	return tResult;
end

-- Add and round (not below 0), then multiply and round (not below nMin)
function applyEffectAmounts(nodeDamage, rTarget, nValue, tAmounts, nMin)
	local nAdded, sMult, bPending = nil, nil, false;
	if not tAmounts then
		return nValue, nAdded, sMult, bPending;
	end

	local tDiceComps = {};
	for _, tComp in ipairs(tAmounts.tAdd) do
		if #(tComp.dice or {}) > 0 then
			table.insert(tDiceComps, tComp);
		end
	end
	if (#tDiceComps > 0) or (tAmounts.nAdd ~= 0) then
		local nDice = 0;
		if #tDiceComps > 0 then
			nDice, bPending = EffectManagerGURPS4e.getEffectDiceTotal(nodeDamage, tDiceComps, rTarget);
		end
		nAdded = EffectManagerGURPS4e.roundValue(nValue + tAmounts.nAdd + nDice, tAmounts.sAddRound) - nValue;
		nValue = math.max(0, nValue + nAdded);
		-- A fraction that rounds away ("+0.4") adds nothing
		if (nAdded == 0) and (#tDiceComps == 0) then
			nAdded = nil;
		end
	end

	if #tAmounts.tMult > 0 then
		sMult = EffectManagerGURPS4e.getAmountsMultiplierText(tAmounts);
		if nValue > 0 then
			nValue = math.max(nMin or 0, EffectManagerGURPS4e.roundValue(nValue * tAmounts.nMult, tAmounts.sMultRound));
		end
	end
	return nValue, nAdded, sMult, bPending;
end

function calculateHit(nodeDamage, rTarget, tChoices)
	local tHit = {
		nDamage = math.max(0, tonumber(DB.getValue(nodeDamage, "damage", 0)) or 0),
		sDamageType = DB.getValue(nodeDamage, "damagetype", ""),
		nDR = DB.getValue(nodeDamage, "dr", 0),
		nDivisor = DB.getValue(nodeDamage, "armordivisor", 1),
		sHitLocation = tChoices.sHitLocation,
		sHardened = tChoices.sHardened,
		sInjuryTolerance = tChoices.sInjuryTolerance,
		nHP = ActorManagerGURPS4e.getHitPoints(rTarget),
		nST = DB.getValue(ActorManager.getCreatureNode(rTarget), "attributes.strength", 0),
	};
	local tAttack = {
		sWeapon = DB.getValue(nodeDamage, "weapon", ""),
		sMode = DB.getValue(nodeDamage, "mode", ""),
		sAttackType = DB.getValue(nodeDamage, "attacktype", ""),
		sRolledEffects = DB.getValue(nodeDamage, "rolledeffects", ""),
	};
	local rSource = ActorManager.resolveActor(DB.getValue(nodeDamage, "sourcenode", ""));
	local tEffects = InjuryManagerGURPS4e.getTakenEffects(rTarget, rSource, tHit.sDamageType, tHit.sHitLocation, tAttack);

	return InjuryManagerGURPS4e.calculateInjury(tHit, tEffects, function(nValue, tAmounts, nMin)
		return InjuryManagerGURPS4e.applyEffectAmounts(nodeDamage, rTarget, nValue, tAmounts, nMin);
	end);
end

--
-- Injury and healing applied
--

-- tWound (sHitLocation, sInjuryTolerance) is the hit as the damage window had it, for the rolls that follow injury
function applyToPools(rSource, rTarget, sDamageType, nInjury, sMessage, tWound)
	if tWound then
		tWound.sDamageType = sDamageType;
	end
	local tPools = InjuryManagerGURPS4e.getInjuryPools(sDamageType);
	for _,sPool in ipairs({ "HP", "FP", "CP" }) do
		if tPools[sPool] then
			InjuryManagerGURPS4e.applyInjury(rSource, rTarget, sPool, nInjury, sMessage, tWound);
		end
	end
end

function applyInjury(rSource, rTarget, sType, nInjury, sMessage, tWound)
	if not rSource and not rTarget then
		return;
	end

	if sType == "CP" then
		local nodeCT = ActorManager.getCTNode(rTarget);
		if not nodeCT then
			return;
		end
		DB.setValue(nodeCT, "controlpoints", "number", math.max(DB.getValue(nodeCT, "controlpoints", 0) + nInjury, 0));
	elseif not InjuryManagerGURPS4e.addToPool(rTarget, sType, nInjury) then
		return;
	end

	local sTarget = ActorManager.resolveDisplayName(rTarget);
	local rMessageGM = { font = "sheetlabel", icon = "action_damage" };
	local rMessagePlayer = { font = "sheetlabel", icon = "action_damage" };
	if sType == "CP" then
		rMessageGM.text = string.format(Interface.getString("damage_message_cp_gm"), nInjury, sTarget);
		rMessagePlayer.text = string.format(Interface.getString("damage_message_cp"), sTarget);
	elseif nInjury < 0 then
		rMessageGM.text = string.format(Interface.getString("damage_message_healing_gm"), -nInjury, sType, sTarget);
		rMessagePlayer.text = string.format(Interface.getString("damage_message_healing"), sTarget);
	else
		rMessageGM.text = string.format(Interface.getString("damage_message_injury_gm"), nInjury, sType, sTarget);
		rMessagePlayer.text = string.format(Interface.getString("damage_message_injury"), sTarget);
	end
	if (sMessage or "") ~= "" then
		rMessageGM.text = rMessageGM.text .. string.format("\n( %s)", sMessage);
	end

	ActionsManagerGURPS4e.messageDamageResult(rSource, rTarget, rMessageGM, rMessagePlayer);

	-- A vehicle has no DX or IQ for Shock to lower
	if (sType == "HP") and (nInjury > 0) and not ActorManager.isRecordType(rTarget, "vehicle") then
		InjuryManagerGURPS4e.applyShock(rTarget, nInjury);
		ActionInjuryRoll.onInjury(rTarget, ActorManagerGURPS4e.getInjury(rTarget) - nInjury, nInjury, tWound);
	end
end

-- Shock (B419): -1 per HP of injury (per HP/10 at 20+ HP) to DX and IQ, maximum -4
SHOCK_MAX = 4;
SHOCK_EFFECT = "Shock";
function applyShock(rActor, nInjury)
	if not InjuryManagerGURPS4e.hasAutoConditions() or not ActorManager.getCTNode(rActor) then
		return;
	end
	if #EffectManagerGURPS4e.getEffectComps(rActor, EffectManagerGURPS4e.TAG_IMMUNE, { InjuryManagerGURPS4e.SHOCK_EFFECT }, nil, { bIgnoreExpire = true }) > 0 then
		return;
	end

	local nShock = getShockPenalty(ActorManagerGURPS4e.getHitPoints(rActor), nInjury);
	if nShock <= 0 then
		return;
	end

	for _, nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, InjuryManagerGURPS4e.SHOCK_EFFECT)) do
		for _, sComp in ipairs(EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))) do
			local tCompData = EffectManager.parseEffectCompSimple(sComp);
			if tCompData.type == EffectManagerGURPS4e.TAG_CHECK then
				nShock = nShock - tCompData.mod;
				break;
			end
		end
		EffectManager.removeEffectByNode(rActor, nodeEffect);
	end
	nShock = math.min(nShock, InjuryManagerGURPS4e.SHOCK_MAX);

	EffectManagerGURPS4e.addAutoEffect(rActor,
		string.format("%s; CHECK: -%d dx, iq; ATK: -%d", InjuryManagerGURPS4e.SHOCK_EFFECT, nShock, nShock),
		EffectManagerGURPS4e.EXPIRATION_DECENDNEXT);
end

--
-- HP and FP pools
--

-- Pool fields by field map key (ActorManagerGURPS4e.onInit)
local _tPools = {
	HP = { sMax = "hitpoints", sLost = "injury", sCurrent = "hps", sStatus = "hpstatus" },
	FP = { sMax = "fatiguepoints", sLost = "fatigue", sCurrent = "fps", sStatus = "fpstatus" },
};
local _tFieldPools = { hitpoints = "HP", injury = "HP", fatiguepoints = "FP", fatigue = "FP" };

-- An NPC or vehicle only has pools as a combatant, and a vehicle has no FP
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

-- True while addToPool writes the field: the change comes from applyInjury, which tells ActionInjuryRoll of it itself
local _bAddingToPool = false;
function isAddingToPool()
	return _bAddingToPool;
end

-- A negative amount heals
function addToPool(rActor, sPool, nAmount)
	if not hasPool(rActor, sPool) then
		return false;
	end
	local sLost = _tPools[sPool].sLost;
	_bAddingToPool = true;
	setPoolField(rActor, sLost, "number", math.max(GameManager.getRecordFieldValue(rActor, sLost, 0) + nAmount, 0));
	_bAddingToPool = false;
	return true;
end

-- What is left of a pool, its threshold text and the effects that depend on it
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

	ActorManagerGURPS4e.updateHalfMoveDodge(rActor);
	if sPool == "FP" then
		ActorManagerGURPS4e.updateLowFatigue(rActor);
	else
		-- Dead and Destroyed, and the roll to stay conscious
		ActionInjuryRoll.onHitPointsChanged(rActor);
	end
end

function updatePools(v)
	InjuryManagerGURPS4e.updatePool(v, "HP");
	InjuryManagerGURPS4e.updatePool(v, "FP");
end

function onPoolFieldChanged(nodeField)
	-- Every pool field is under "attributes", except a CT entry's injury and fatigue
	local nodeActor = DB.getParent(nodeField);
	if DB.getName(nodeActor) == "attributes" then
		nodeActor = DB.getParent(nodeActor);
	end
	InjuryManagerGURPS4e.updatePool(nodeActor, _tFieldPools[DB.getName(nodeField)]);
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

function applyHealing(rActor, sPool, nHeal, sLabel)
	local nCurrent = InjuryManagerGURPS4e.getCurrentInjury(rActor, sPool);
	local nApply = math.min(nHeal or 0, nCurrent);
	if nApply <= 0 then
		return;
	end
	InjuryManagerGURPS4e.applyInjury(nil, rActor, sPool, -nApply, sLabel);
end

-- A number heals at once, dice heal when they land; nothing is rolled for an unhurt bearer
function performOngoingHealing(rActor, sPool, tCompData, sLabel)
	local nMod = tCompData.mod or 0;
	if #(tCompData.dice or {}) == 0 then
		if nMod > 0 then
			InjuryManagerGURPS4e.applyHealing(rActor, sPool, nMod, sLabel);
		end
		return;
	end
	if InjuryManagerGURPS4e.getCurrentInjury(rActor, sPool) <= 0 then
		return;
	end
	EffectManagerGURPS4e.throwEffectDice(rActor, tCompData, nMod, {
		sEffectRoll = EffectManagerGURPS4e.EFFECTDICE_HEAL,
		sPool = sPool,
		sLabel = sLabel,
	});
end
