-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

--
-- Actions
--

-- Dice of @DMG, INJ or @INJ effects for this hit are still on the table.
local _bDicePending = false;
local _bUpdating = false;
local _bUpdateAgain = false;
local _sEffectDicePath = nil;

function onInit()
	-- A roll of effect dice for this hit is stored under the entry when it lands.
	local node = getDatabaseNode();
	if node then
		_sEffectDicePath = DB.getPath(node, "effectdice.*.key");
		DB.addHandler(_sEffectDicePath, "onUpdate", onEffectDiceLanded);
	end
	updateInjury();
end
function onClose()
	if _sEffectDicePath then
		DB.removeHandler(_sEffectDicePath, "onUpdate", onEffectDiceLanded);
		_sEffectDicePath = nil;
	end
end
function onEffectDiceLanded()
	updateInjury();
end

-- The target's DR for the chosen hit location, then the injury.
function onHitLocationChanged()
	local node = getDatabaseNode();
	local rActor = node and ActorManager.resolveActor(DB.getChild(node, "..."));
	if rActor then
		DB.setValue(node, "dr", "number", ActionDamage.getLocationDR(rActor, hitlocation.getValue()));
	end
	updateInjury();
end

-- Injury Tolerance and Hardened belong to the target, so the next hit on it starts with the same choice.
function saveTargetDefaults()
	local node = getDatabaseNode();
	local nodeCT = node and DB.getChild(node, "...");
	if nodeCT then
		DB.setValue(nodeCT, "damage_injurytolerance", "string", injurytolerance.getValue());
		DB.setValue(nodeCT, "damage_hardened", "string", hardened.getValue());
	end
end

-- A call made while one is running, as when effect dice land at once, runs after it.
function updateInjury()
	if _bUpdating then
		_bUpdateAgain = true;
		return;
	end
	_bUpdating = true;
	repeat
		_bUpdateAgain = false;
		calculateInjury();
	until not _bUpdateAgain;
	_bUpdating = false;
end

function calculateInjury()
	local node = getDatabaseNode();
	if not node then return end

	local rActor = ActorManager.resolveActor(DB.getChild(node, "..."));
	local nodeCT = rActor and ActorManager.getCTNode(rActor);
	if not nodeCT then return end

	local function setArmorDivisorText(nDivisor)
		if nDivisor == 0 then
			armordivisortext.setValue("(∞)");
		elseif nDivisor == 0.5 then
			armordivisortext.setValue("(0.5)");
		elseif nDivisor == 0.2 then
			armordivisortext.setValue("(0.2)");
		elseif nDivisor == 1 then
			armordivisortext.setValue("(none)");
		else
			armordivisortext.setValue(string.format("(%s)", nDivisor));
		end
	end

	local function getLocationMaxDamage(sHitLocation, nHP)
		if sHitLocation == "Arm" or sHitLocation == "Leg" then
			return math.floor(nHP / 2) + 1;
		elseif sHitLocation == "Hand" or sHitLocation == "Foot" then
			return math.floor(nHP / 3) + 1;
		end
		return 0;
	end

	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	local nST = DB.getValue(ActorManager.getCreatureNode(rActor), "attributes.strength", 0);

	local nDamage = math.max(0, tonumber(DB.getValue(node, "damage", 0)) or 0);
	local sDamageType = DB.getValue(node, "damagetype", "");
	local nDR = DB.getValue(node, "dr", 0);
	local nDivisor = DB.getValue(node, "armordivisor", 1);

	local sHitLocation = hitlocation.getValue();
	local sHardened = hardened.getValue();
	local sInjuryTolerance = injurytolerance.getValue();

	local bDiffuse = sInjuryTolerance == "Diffuse";
	local bHomogeneous = sInjuryTolerance == "Homogeneous";

	local nDamageMultiplier = nil;
	local nMaxDamage = getLocationMaxDamage(sHitLocation, nHP);
	local nDRModifier = (sHitLocation == "Skull" and not bDiffuse and not bHomogeneous) and 2 or 0;
	local nKnockback = 0;

	local bInc = false;
	local bExplosion = false;
	local bCr = false;
	local bCut = false;
	local bNoKnockback = false;
	local bDoubleKnockback = false;

	local tOptions = {};
	if bDiffuse then
		tOptions = { noBrain = true, noVitals = true, noBlood = true };
	elseif bHomogeneous then
		tOptions = { noBrain = true, noVitals = true };
	end

	local tDamageTypes = StringManagerGURPS4e.splitDamageTypes(sDamageType);

	for _, dt in ipairs(tDamageTypes) do
		if dt == "inc" then bInc = true end
		if dt == "ex" or dt == "exp" then bExplosion = true end
		if dt == "cr" then bCr = true end
		if dt == "cut" then bCut = true end
		if dt == "nkb" then bNoKnockback = true end
		if dt == "dkb" then bDoubleKnockback = true end

		if DataCommon.aWoundsData[dt] then
			local nDM = ActionDamage.getWoundModifier(dt, sHitLocation, sInjuryTolerance, tOptions);
			if not nDamageMultiplier or nDM > nDamageMultiplier then
				nDamageMultiplier = nDM;
			end
		end
	end
	nDamageMultiplier = nDamageMultiplier or 1;

	if bDiffuse then
		if bExplosion then
			nMaxDamage = 0;
		else
			nMaxDamage = 1;
			for _, dt in ipairs(tDamageTypes) do
				local nMax = (dt == "imp" or dt == "pi-" or dt == "pi" or dt == "pi+" or dt == "pi++") and 1 or 2;
				if nMax > nMaxDamage then
					nMaxDamage = nMax;
				end
			end
		end
	end

	local rSource = ActorManager.resolveActor(DB.getValue(node, "sourcenode", ""));
	local tHit = {
		sWeapon = DB.getValue(node, "weapon", ""),
		sMode = DB.getValue(node, "mode", ""),
		sAttackType = DB.getValue(node, "attacktype", ""),
		sRolledEffects = DB.getValue(node, "rolledeffects", ""),
	};
	local tEffects = ActionDamage.getDamageTakenEffects(rActor, rSource, sDamageType, sHitLocation, tHit);
	nDR = nDR + tEffects.nDR;

	-- @DMG: added to the damage, which is then multiplied. Dividing leaves at least 1 damage, or 0 for crushing.
	local bDicePending = false;
	if nDamage > 0 then
		local nAdded, sMult, bPending;
		nDamage, nAdded, sMult, bPending = ActionDamage.applyEffectAmounts(node, rActor, nDamage, tEffects.tDamage, bCr and 0 or 1);
		bDicePending = bPending;
		if sMult then
			table.insert(tEffects.tNotes, 1, string.format("Damage %s (effect)", sMult));
		end
		if nAdded and not bPending then
			table.insert(tEffects.tNotes, 1, string.format("Damage %+g (effect)", nAdded));
		end
	end

	nDivisor = ActionDamage.applyHardened(nDivisor, sHardened);

	if nDivisor == 0 then
		nDR = 0;
	elseif (nDivisor < 1) and ((nDR + nDRModifier) <= 0) then
		nDR = 1;
	else
		nDR = math.floor((nDR + nDRModifier) / nDivisor);
	end

	local nInjury = math.max(0, nDamage - nDR);
	nInjury = nInjury * nDamageMultiplier;
	nInjury = (nInjury > 0 and nInjury <= 1) and 1 or math.floor(nInjury);

	if bInc then
		local nIncMultiplier = ActionDamage.getWoundModifier("burn", sHitLocation, sInjuryTolerance, tOptions);
		local nIncInjury = math.max(0, 1 - nDR) * nIncMultiplier;
		nIncInjury = (nIncInjury > 0 and nIncInjury <= 1) and 1 or math.floor(nIncInjury);
		nInjury = nInjury + nIncInjury;
	end

	if tEffects.bImmune then
		nInjury = 0;
	elseif nInjury > 0 then
		nInjury = EffectManagerGURPS4e.roundValue(nInjury * tEffects.nVuln, tEffects.sVulnRound);
		if tEffects.nReduce > 1 then
			nInjury = math.max(1, EffectManagerGURPS4e.roundValue(nInjury / tEffects.nReduce, tEffects.sReduceRound));
		end
	end

	-- INJ and @INJ dice wait for @DMG dice still on the table, as the damage is not known until they land.
	-- They are added to the injury, which is then multiplied. Dividing leaves at least 1 injury.
	local bNoInjury = (nInjury == 0);
	if not bNoInjury and not bDicePending then
		local nAdded, sMult, bPending;
		nInjury, nAdded, sMult, bPending = ActionDamage.applyEffectAmounts(node, rActor, nInjury, tEffects.tInjury, 1);
		bDicePending = bPending;
		if nAdded and not bPending then
			table.insert(tEffects.tNotes, string.format("Injury %+g (effect)", nAdded));
		end
		if sMult then
			table.insert(tEffects.tNotes, string.format("Injury %s (effect)", sMult));
		end
	end
	-- The hit can't be applied until its effect dice land.
	if bDicePending then
		table.insert(tEffects.tNotes, 1, Interface.getString("ct_damage_note_dicepending"));
	end
	_bDicePending = bDicePending;
	apply.setVisible(not bDicePending);
	DB.setValue(node, "effectnotes", "string", table.concat(tEffects.tNotes, "; "));

	if nMaxDamage ~= 0 and nInjury >= nMaxDamage then
		nInjury = nMaxDamage;
	end

	if not bNoKnockback and ((bCr and nDamage > 0) or (bCut and bNoInjury)) then
		local nKBST = math.max(3, (nST > 0 and nST or nHP));
		local nKBDamage = bDoubleKnockback and (nDamage * 2) or nDamage;
		nKnockback = math.floor(nKBDamage / (nKBST - 2));
	end

	setArmorDivisorText(nDivisor);

	DB.setValue(node, "knockback", "number", nKnockback);
	DB.setValue(node, "injury", "number", nInjury);

	updateInjuryMessage();
end

function updateInjuryMessage()
	local node = getDatabaseNode();
	if not node then
		return;
	end

	local rActor = ActorManager.resolveActor(DB.getChild(node, "..."));
	local nodeCT = rActor and ActorManager.getCTNode(rActor);
	if not nodeCT then
		return;
	end

	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	local sDamageType = DB.getValue(node, "damagetype", "");
	local nInjury = DB.getValue(node, "injury", 0);
	local nKnockback = DB.getValue(node, "knockback", 0);
	local sInjuryTolerance = injurytolerance.getValue();
	local sHitLocation = hitlocation.getValue();

	local bDiffuse = sInjuryTolerance == "Diffuse";
	local bHomogeneous = sInjuryTolerance == "Homogeneous";
	local isImpPiBurn = StringManagerGURPS4e.containsAny({ "imp", "pi-", "pi", "pi+", "pi++", "burn" }, sDamageType);

	if bDiffuse or bHomogeneous then
		if sHitLocation == "Skull" then
			sHitLocation = "Face";
		elseif sHitLocation == "Vitals" or sHitLocation == "Groin" then
			sHitLocation = "Torso";
		elseif bDiffuse and (sHitLocation == "Arm" or sHitLocation == "Leg" or sHitLocation == "Hand" or sHitLocation == "Foot") then
			sHitLocation = "Torso";
		elseif sHitLocation == "Eye" then
			sHitLocation = "Eye Only";
		end
	elseif sHitLocation == "Vitals" and not isImpPiBurn then
		sHitLocation = "Torso";
	elseif sHitLocation == "Eye" and not isImpPiBurn then
		sHitLocation = "Eye Only";
	end

	local sMessageText = buildInjuryMessage(sHitLocation, sDamageType, nInjury, nHP, nKnockback);
	local sEffectNotes = DB.getValue(node, "effectnotes", "");
	if sEffectNotes ~= "" then
		sMessageText = sEffectNotes .. "; " .. sMessageText;
	end
	messagetext.setValue(sMessageText);
	DB.setValue(node, "message", "string", sMessageText);
end

function buildInjuryMessage(sHitLocation, sDamageType, nInjury, nHP, nKnockback)
	local tMessage = {};
	local tLimb = { Arm = true, Leg = true };
	local tExtremity = { Hand = true, Foot = true };
	local tSpecial = { Skull = true, Face = true, Eye = true, ["Eye Only"] = true, Vitals = true };

	local function add(s)
		tMessage[#tMessage + 1] = s;
	end

	local nMajorWound = math.floor(nHP / 2) + 1;
	local nExtremityCripple = math.floor(nHP / 3) + 1;
	local nEyeBlinding = math.floor(nHP / 10) + 1;

	if sHitLocation == "Skull" then
		add("Skull DR +2");
	end

	if nInjury > 0 and StringManagerGURPS4e.containsAny({ "inc" }, sDamageType) then
		add("+1 Incendiary damage");
	end

	if tLimb[sHitLocation] and nInjury >= nMajorWound then
		add("Major Wound");
		add(string.format("Crippled (%s)", sHitLocation));
		add("Knockdown");

	elseif tExtremity[sHitLocation] and nInjury >= nExtremityCripple then
		add("Major Wound");
		add(string.format("Crippled (%s)", sHitLocation));
		add("Knockdown");

	elseif nInjury >= nMajorWound then
		add("Major Wound");

		if sHitLocation == "Skull" then
			add("-10 Knockdown");
		elseif sHitLocation == "Eye" then
			add("-10 Knockdown");
			add("Eye blinded");
		elseif sHitLocation == "Face" then
			add("-5 Knockdown");
			if StringManagerGURPS4e.containsAny({ "cor" }, sDamageType) then
				if nInjury > nHP then
					add("Both eyes blinded");
				else
					add("One eye blinded");
				end
			end
		elseif sHitLocation == "Vitals" then
			add("-5 Knockdown");
		elseif sHitLocation == "Eye Only" then
			add("-5 Knockdown");
			add("Eye blinded");
		elseif sHitLocation == "Groin" then
			add("-5 Knockdown (Males only)");
		else
			add("Knockdown");
		end

	elseif tSpecial[sHitLocation] then
		if (sHitLocation == "Eye" or sHitLocation == "Eye Only") and nInjury >= nEyeBlinding then
			add("Knockdown");
			add("Eye blinded");
		elseif nInjury > 0 then
			add("Knockdown");
		end
	end

	if nKnockback > 0 then
		add(string.format("Knockback %s yards", nKnockback));
	end

	return #tMessage > 0 and (table.concat(tMessage, "; ") .. "; ") or "";
end

function applyDamage()
	local node = getDatabaseNode();
	if not node then
		return;
	end
	if _bDicePending then
		ChatManager.SystemMessage(Interface.getString("ct_damage_message_dicepending"));
		return;
	end

	local sSourceNode = DB.getValue(node, "sourcenode", "");
	local sTargetNode = DB.getValue(node, "targetnode", "");
	local nInjury = DB.getValue(node, "injury", 0);
	local sDamageType = DB.getValue(node, "damagetype", "");
	local sMessage = DB.getValue(node, "message", "");

	if Session.IsHost then
		local rTarget = ActorManager.resolveActor(sTargetNode);
		if rTarget then
			ActionDamage.applyInjuryToPools(ActorManager.resolveActor(sSourceNode), rTarget, sDamageType, nInjury, sMessage);
		end
	else
		local msgOOB = {
			type = ActionDamage.OOB_MSGTYPE_APPLYINJ,
			sSourceNode = sSourceNode,
			sTargetNode = sTargetNode,
			nInjury = nInjury,
			sDamageType = sDamageType,
			sMessage = sMessage,
		};
		Comm.deliverOOBMessage(msgOOB, "");
	end

	removeEntry();
end

function removeEntry()
	DB.deleteNode(getDatabaseNode())
end
