--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local REQUEST = "gurpsresist";
local RESULT = "gurpsresistresult";
local _tPending = {};
local _nRequest = 0;

function onInit()
	OOBManager.registerOOBMsgHandler(REQUEST, ResistanceManagerGURPS4e.handleRequest);
	OOBManager.registerOOBMsgHandler(RESULT, ResistanceManagerGURPS4e.handleResult);
	ActionsManager.registerModHandler("resistance", ActionAbility.modRoll);
	ActionsManager.registerResultHandler("resistance", ResistanceManagerGURPS4e.onRoll);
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
	local tPending = _tPending[sId];
	if not tPending then
		return;
	end
	_tPending[sId] = nil;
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
	local rRoll = rTarget and getRoll(rTarget, t.sTag, sId, t.bSecret);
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
		_nRequest = _nRequest + 1;
		local sId = tostring(_nRequest);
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
	if sTag and rActor and ActorManager.isPC(rActor) and DB.isOwner(ActorManager.getCreatureNode(rActor)) then
		local rRoll = getRoll(rActor, sTag, msg.sId, false);
		if rRoll then
			throwResistance(rActor, rRoll);
			return;
		end
	end
	Comm.deliverOOBMessage({ type = RESULT, sId = msg.sId, sUser = Session.UserName,
		sTarget = msg.sTarget, sResult = "declined" }, "");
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
	if msg.sResult == "declined" and t.sUser then
		throwAsHost(msg.sId);
	elseif msg.sResult == "passed" or msg.sResult == "failed" then
		complete(msg.sId, msg.sResult == "passed");
	end
end

function onIdentityActivation(sIdentity, sUser, bActive)
	if bActive then
		return;
	end
	for sId,t in pairs(_tPending) do
		if t.sUser == sUser then
			local rActor = ActorManager.resolveActor(t.sTarget);
			local node = rActor and ActorManager.getCreatureNode(rActor);
			if not sIdentity or not node or DB.getName(node) == sIdentity then
				throwAsHost(sId);
			end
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
