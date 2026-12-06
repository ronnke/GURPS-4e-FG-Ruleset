--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _bDicePending = false;
local _bUpdating = false;
local _bUpdateAgain = false;
local _sEffectDicePath = nil;

local _tDivisorText = { [0] = "(∞)", [1] = "(none)" };

function onInit()
	local node = getDatabaseNode();
	if node then
		_sEffectDicePath = DB.getPath(node, "effectdice.*.key");
		DB.addHandler(_sEffectDicePath, "onUpdate", updateInjury);
	end
	updateInjury();
end

function onClose()
	if _sEffectDicePath then
		DB.removeHandler(_sEffectDicePath, "onUpdate", updateInjury);
		_sEffectDicePath = nil;
	end
end

function onHitLocationChanged()
	local node = getDatabaseNode();
	local rActor = InjuryManagerGURPS4e.getDamageTarget(node);
	if rActor then
		local nDR = InjuryManagerGURPS4e.getLocationDR(rActor, hitlocation.getValue());
		if DB.getValue(node, "dr", 0) ~= nDR then
			DB.setValue(node, "dr", "number", nDR);
			return;
		end
	end
	updateInjury();
end

function saveTargetDefaults()
	local node = getDatabaseNode();
	local nodeCT = node and DB.getChild(node, "...");
	if nodeCT then
		DB.setValue(nodeCT, "damage_injurytolerance", "string", injurytolerance.getValue());
		DB.setValue(nodeCT, "damage_hardened", "string", hardened.getValue());
	end
end

local function showInjuryMessage(node, tHit, sEffectNotes)
	local sMessage = InjuryManagerGURPS4e.getInjuryMessage(tHit, sEffectNotes);
	messagetext.setValue(sMessage);
	CharManager.setValueIfChanged(node, "message", "string", sMessage);
end

local function updatePreview()
	local node = getDatabaseNode();
	local rActor = InjuryManagerGURPS4e.getDamageTarget(node);
	if not rActor then
		return;
	end

	local tResult, tHit = InjuryManagerGURPS4e.calculateHit(node, rActor, {
		sHitLocation = hitlocation.getValue(),
		sHardened = hardened.getValue(),
		sInjuryTolerance = injurytolerance.getValue(),
	}, false);

	_bDicePending = tResult.bDicePending;
	apply.setVisible(not _bDicePending);
	CharManager.setValueIfChanged(node, "effectnotes", "string", tResult.sNotes);
	armordivisortext.setValue(_tDivisorText[tResult.nDivisor] or string.format("(%s)", tResult.nDivisor));
	CharManager.setValueIfChanged(node, "knockback", "number", tResult.nKnockback);
	-- Keep a manual injury override while the calculated value is unchanged.
	if DB.getValue(node, "calculatedinjury") ~= tResult.nInjury then
		DB.setValue(node, "calculatedinjury", "number", tResult.nInjury);
		DB.setValue(node, "injury", "number", tResult.nInjury);
	end

	tHit.nInjury = DB.getValue(node, "injury", tResult.nInjury);
	tHit.nKnockback = tResult.nKnockback;
	showInjuryMessage(node, tHit, tResult.sNotes);
	EffectManagerGURPS4e.requestHitEffectDice(node, rActor, tResult.tMissingEffectDice);
end

function updateInjury()
	if _bUpdating then
		_bUpdateAgain = true;
		return;
	end
	_bUpdating = true;
	local bOK, sError;
	repeat
		_bUpdateAgain = false;
		bOK, sError = pcall(updatePreview);
	until not bOK or not _bUpdateAgain;
	_bUpdating = false;
	if not bOK then
		error(sError, 0);
	end
end

function updateInjuryMessage()
	if _bUpdating then
		return;
	end
	local node = getDatabaseNode();
	local rActor = InjuryManagerGURPS4e.getDamageTarget(node);
	if not rActor then
		return;
	end

	showInjuryMessage(node, {
		sHitLocation = hitlocation.getValue(),
		sInjuryTolerance = injurytolerance.getValue(),
		sDamageType = DB.getValue(node, "damagetype", ""),
		nInjury = DB.getValue(node, "injury", 0),
		nKnockback = DB.getValue(node, "knockback", 0),
		nHP = ActorManagerGURPS4e.getHitPoints(rActor),
	}, DB.getValue(node, "effectnotes", ""));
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

	InjuryManagerGURPS4e.applyDamageEntry(node);
end

function removeEntry()
	DB.deleteNode(getDatabaseNode());
end
