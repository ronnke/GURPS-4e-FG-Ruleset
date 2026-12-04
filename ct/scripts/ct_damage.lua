-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Effect dice for this hit are still on the table.
local _bDicePending = false;
local _bUpdating = false;
local _bUpdateAgain = false;
local _sEffectDicePath = nil;

local _tDivisorText = { [0] = "(∞)", [1] = "(none)" };

function onInit()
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

-- nil unless the hit's target is in the combat tracker.
local function getTarget()
	local node = getDatabaseNode();
	local rActor = node and ActorManager.resolveActor(DB.getChild(node, "..."));
	if rActor and ActorManager.getCTNode(rActor) then
		return rActor;
	end
	return nil;
end

function onHitLocationChanged()
	local node = getDatabaseNode();
	local rActor = node and ActorManager.resolveActor(DB.getChild(node, "..."));
	if rActor then
		DB.setValue(node, "dr", "number", InjuryManagerGURPS4e.getLocationDR(rActor, hitlocation.getValue()));
	end
	updateInjury();
end

-- Kept on the target, so its next hit starts with the same choice.
function saveTargetDefaults()
	local node = getDatabaseNode();
	local nodeCT = node and DB.getChild(node, "...");
	if nodeCT then
		DB.setValue(nodeCT, "damage_injurytolerance", "string", injurytolerance.getValue());
		DB.setValue(nodeCT, "damage_hardened", "string", hardened.getValue());
	end
end

-- A call made while one is running runs after it.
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
	local rActor = getTarget();
	if not rActor then
		return;
	end
	local node = getDatabaseNode();

	local tResult = InjuryManagerGURPS4e.calculateHit(node, rActor, {
		sHitLocation = hitlocation.getValue(),
		sHardened = hardened.getValue(),
		sInjuryTolerance = injurytolerance.getValue(),
	});

	_bDicePending = tResult.bDicePending;
	apply.setVisible(not _bDicePending);
	DB.setValue(node, "effectnotes", "string", tResult.sNotes);
	armordivisortext.setValue(_tDivisorText[tResult.nDivisor] or string.format("(%s)", tResult.nDivisor));
	DB.setValue(node, "knockback", "number", tResult.nKnockback);
	DB.setValue(node, "injury", "number", tResult.nInjury);

	updateInjuryMessage();
end

function updateInjuryMessage()
	local rActor = getTarget();
	if not rActor then
		return;
	end
	local node = getDatabaseNode();

	local sMessage = InjuryManagerGURPS4e.getInjuryMessage({
		sHitLocation = hitlocation.getValue(),
		sInjuryTolerance = injurytolerance.getValue(),
		sDamageType = DB.getValue(node, "damagetype", ""),
		nInjury = DB.getValue(node, "injury", 0),
		nKnockback = DB.getValue(node, "knockback", 0),
		nHP = ActorManagerGURPS4e.getHitPoints(rActor),
	});
	local sEffectNotes = DB.getValue(node, "effectnotes", "");
	if sEffectNotes ~= "" then
		sMessage = sEffectNotes .. "; " .. sMessage;
	end
	messagetext.setValue(sMessage);
	DB.setValue(node, "message", "string", sMessage);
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
			InjuryManagerGURPS4e.applyToPools(ActorManager.resolveActor(sSourceNode), rTarget, sDamageType, nInjury, sMessage);
		end
	else
		local msgOOB = {
			type = InjuryManagerGURPS4e.OOB_MSGTYPE_APPLYINJ,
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
