--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local REQUEST = "gurpsresist";
local RESULT = "gurpsresistresult";
local _tPending = {};

function onInit()
	if Session.IsHost then
		CombatManager.setCustomDeleteCombatantHandler(ResistanceManagerGURPS4e.onCombatantDeleted);
	end
	OOBManager.registerOOBMsgHandler(REQUEST, ResistanceManagerGURPS4e.handleRequest);
	OOBManager.registerOOBMsgHandler(RESULT, ResistanceManagerGURPS4e.handleResult);
	ActionsManagerGURPS4e.registerRollHandlers("resistance", ActionAbility.modRoll, ResistanceManagerGURPS4e.onRoll);
	if Session.IsHost then
		Comm.registerSlashHandler("cancelresists", ResistanceManagerGURPS4e.cancel);
	end
end

function onTabletopInit()
	if Session.IsHost then
		User.addEventHandler("onLogin", ResistanceManagerGURPS4e.onLogin);
		User.addEventHandler("onIdentityActivation", ResistanceManagerGURPS4e.onIdentityActivation);
	end
end

local function getRoll(rTarget, sTag, sId, bSecret)
	local node = ActorManager.getCreatureNode(rTarget);
	local nScore = node and EffectManagerGURPS4e.getAttributeScore(node, sTag);
	if (tonumber(nScore) or 0) <= 0 then
		return;
	end
	local rRoll = ActionAbility.getRoll("ATTRIBUTE", sTag, nScore);
	rRoll.sType = "resistance";
	rRoll.sDesc = Interface.getString("gurps_resistance_roll");
	rRoll.sResistId = sId;
	rRoll.bSecret = bSecret;
	return rRoll;
end

local function complete(sId, bPassed)
	local tPending = RequestManagerGURPS4e.take(_tPending, sId);
	if not tPending then
		return;
	end
	local tGroup = tPending.tGroup;
	if not bPassed then
		table.insert(tGroup.tFailed, tPending.sTarget);
	end
	tGroup.nLeft = tGroup.nLeft - 1;
	if tGroup.nLeft == 0 then
		local tEligible = {};
		for _,sPath in ipairs(tGroup.tFailed) do
			local rActor = ActorManager.resolveActor(sPath);
			if rActor and ActorManager.getCTNodeName(rActor) == sPath then
				table.insert(tEligible, rActor);
			end
		end
		tGroup.finish(tEligible);
	end
end

local function throwResistance(rTarget, rRoll)
	local rPreview = UtilityManager.copyDeep(rRoll);
	if ActionsManagerGURPS4e.applyPreviewEffects(rTarget, rPreview) and rPreview.bDisabled then
		-- Exclude a blocked target without spending a limited-use effect.
		ResistanceManagerGURPS4e.onRoll(rTarget, nil, rPreview);
	else
		ActionsManager.performAction(nil, rTarget, rRoll);
	end
end

local function throwAsHost(sId)
	local t = _tPending[sId];
	t.sUser = nil;
	local rTarget = ActorManager.resolveActor(t.sTarget);
	local bSecret = t.bSecret or (rTarget and CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)));
	local rRoll = rTarget and getRoll(rTarget, t.sTag, sId, bSecret);
	if rRoll then
		throwResistance(rTarget, rRoll);
	else
		-- Missing data is not a failed resistance check.
		ChatManager.SystemMessage(Interface.getString("gurps_resistance_missing"));
		complete(sId, true);
	end
end

function request(tTargets, sAttribute, bSecret, fnFinish)
	local sTag = EffectManagerGURPS4e.getAttributeTag(sAttribute);
	if not Session.IsHost or not sTag then
		return;
	end
	local tGroup = { nLeft = #tTargets, tFailed = {}, finish = fnFinish };
	for _,rTarget in ipairs(tTargets) do
		local sId = RequestManagerGURPS4e.nextId();
		local bPrivate = bSecret or CombatManager.isCTHidden(ActorManager.getCTNode(rTarget));
		local sUser = not bPrivate and ActionInjuryRoll.getActiveOwner(rTarget) or nil;
		local sTarget = ActorManager.getCTNodeName(rTarget);
		_tPending[sId] = { sTarget = sTarget, sTag = sTag, sUser = sUser, bSecret = bPrivate, tGroup = tGroup };
		if sUser then
			Comm.deliverOOBMessage({ type = REQUEST, sId = sId, sTarget = sTarget, sTag = sTag }, sUser);
		else
			throwAsHost(sId);
		end
	end
end

function handleRequest(msg)
	if Session.IsHost then
		return;
	end
	local rActor = ActorManager.resolveActor(msg.sTarget);
	local sTag = EffectManagerGURPS4e.getAttributeTag(msg.sTag);
	if sTag and RequestManagerGURPS4e.ownsPC(rActor) and ActorManager.getCTNodeName(rActor) == msg.sTarget then
		local rRoll = getRoll(rActor, sTag, msg.sId, false);
		if rRoll then
			throwResistance(rActor, rRoll);
			return;
		end
	end
	Comm.deliverOOBMessage({ type = RESULT, sId = msg.sId, sUser = Session.UserName,
		sTarget = msg.sTarget, sResult = "declined" }, "");
end

function cancelManualRoll(rSource, sId)
	if Session.IsHost then
		local t = _tPending[sId];
		if t and not t.sUser and t.sTarget == ActorManager.getCTNodeName(rSource) then
			-- A cancelled GM check excludes this target like an unavailable roll.
			complete(sId, true);
		end
	else
		-- A player declining a check hands it back to the GM.
		Comm.deliverOOBMessage({ type = RESULT, sId = sId, sUser = Session.UserName,
			sTarget = ActorManager.getCTNodeName(rSource), sResult = "declined" }, "");
	end
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end
	local bPassed = rRoll.bDisabled or AbilitySequenceGURPS4e.succeeded(rRoll);
	if rRoll.bDisabled then
		DisabledRollManagerGURPS4e.outputNotice(rSource, nil, rRoll, ActionsManagerGURPS4e.isRollSecret(rRoll));
	else
		ActionAbility.onRoll(rSource, rTarget, rRoll);
	end
	local msg = { type = RESULT, sId = rRoll.sResistId, sUser = Session.UserName,
		sTarget = ActorManager.getCTNodeName(rSource), sResult = bPassed and "passed" or "failed" };
	if Session.IsHost then
		ResistanceManagerGURPS4e.handleResult(msg, true);
	else
		Comm.deliverOOBMessage(msg, "");
	end
end

function handleResult(msg, bLocal)
	local t = _tPending[msg.sId];
	if not Session.IsHost or not t or t.sTarget ~= msg.sTarget then
		return;
	end
	if (bLocal and t.sUser) or (not bLocal and (not t.sUser or t.sUser ~= msg.sUser)) then
		return;
	end
	local rTarget = ActorManager.resolveActor(t.sTarget);
	if t.sUser and (msg.sResult == "declined" or not rTarget or ActionInjuryRoll.getActiveOwner(rTarget) ~= t.sUser) then
		throwAsHost(msg.sId);
	elseif msg.sResult == "passed" or msg.sResult == "failed" then
		complete(msg.sId, msg.sResult == "passed");
	end
end

function onIdentityActivation(sIdentity, sUser, bActive)
	if bActive then
		return;
	end
	local tIds = RequestManagerGURPS4e.matchingKeys(_tPending, function(t)
		if t.sUser ~= sUser then
			return false;
		end
		local rActor = ActorManager.resolveActor(t.sTarget);
		local node = rActor and ActorManager.getCreatureNode(rActor);
		return not sIdentity or not node or DB.getName(node) == sIdentity;
	end);
	for _,sId in ipairs(tIds) do
		if _tPending[sId] then
			throwAsHost(sId);
		end
	end
end

function onLogin(sUser, bActive)
	ResistanceManagerGURPS4e.onIdentityActivation(nil, sUser, bActive);
end

function cancel()
	_tPending = {};
	ChatManager.SystemMessage(Interface.getString("gurps_resistance_cancelled"));
end

function onCombatantDeleted(nodeCT)
	local sPath = DB.getPath(nodeCT);
	local tIds = RequestManagerGURPS4e.matchingKeys(_tPending, function(t) return t.sTarget == sPath; end);
	for _,sId in ipairs(tIds) do
		-- A removed target cannot fail its resistance or hold the other targets.
		complete(sId, true);
	end
end
