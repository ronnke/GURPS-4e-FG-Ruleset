--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_HOLD = "gurpseffecthold";

local _tHolds = {};
local _nAction = 0;

function onInit()
	OOBManager.registerOOBMsgHandler(OOB_MSGTYPE_HOLD, EffectUseManager.handleHold);
	GameManager.addEventFunction("onEffectDelayedUpdateComplete", EffectUseManager.onActionComplete);
end

function onTabletopInit()
	if Session.IsHost then
		User.addEventHandler("onLogin", EffectUseManager.onUserLogin);
	end
end

local function getApply(nodeEffect)
	return EffectVarManager.getEffectVarFromNode(nodeEffect, "sApply", "");
end

--
-- Reserving uses
--

local function share(msg)
	msg.type = OOB_MSGTYPE_HOLD;
	if not Session.IsHost then
		Comm.deliverOOBMessage(msg, "");
		return;
	end
	for _,sUser in ipairs(User.getActiveUsers()) do
		if sUser ~= msg.sUser then
			Comm.deliverOOBMessage(msg, sUser);
		end
	end
end

local function getHoldKey(sUser, sId)
	return sUser .. ":" .. sId;
end

local function addHold(msg, nAction)
	local sKey = getHoldKey(msg.sUser, msg.sId);
	_tHolds[sKey] = _tHolds[sKey] or { sUser = msg.sUser, sId = msg.sId, tEffects = {} };
	_tHolds[sKey].tEffects[msg.sEffect] = { tParts = EffectManager.parseEffect(msg.sParts), nAction = nAction };
end

function hold(sId, tUses)
	for nodeEffect,tUse in pairs(tUses) do
		if getApply(nodeEffect) ~= "" and DB.getValue(nodeEffect, "isactive", 0) == 1 then
			local tLabel, tParts = EffectManager.parseEffect(DB.getValue(nodeEffect, "label", "")), {};
			for nPart in pairs(tUse.tParts) do
				table.insert(tParts, tLabel[nPart]);
			end
			local msg = { sUser = Session.UserName, sId = sId, sEffect = DB.getPath(nodeEffect), sParts = table.concat(tParts, ";") };
			addHold(msg, EffectManager.isDelayedUpdate() and _nAction or nil);
			share(msg);
		end
	end
end

function release(sId, sUser)
	sUser = sUser or Session.UserName;
	if RequestManager.take(_tHolds, getHoldKey(sUser, sId)) then
		share({ sUser = sUser, sId = sId });
	end
end

function handleHold(msg)
	if type(msg.sUser) ~= "string" or type(msg.sId) ~= "string" or msg.sUser == Session.UserName then
		return;
	end
	if type(msg.sEffect) == "string" and type(msg.sParts) == "string" then
		addHold(msg);
		if Session.IsHost then
			share(msg);
		end
	elseif Session.IsHost then
		EffectUseManager.release(msg.sId, msg.sUser);
	else
		_tHolds[getHoldKey(msg.sUser, msg.sId)] = nil;
	end
end

function onActionComplete()
	_nAction = _nAction + 1;
end

function onUserLogin(sUser, bActivated)
	if bActivated then
		return;
	end
	for _,sKey in ipairs(RequestManager.matchingKeys(_tHolds, function(t) return t.sUser == sUser; end)) do
		EffectUseManager.release(_tHolds[sKey].sId, sUser);
	end
end

--
-- Checking and spending uses
--

function isHeld(nodeEffect, nPart)
	if not next(_tHolds) or DB.getValue(nodeEffect, "isactive", 0) ~= 1 then
		return false;
	end
	local sApply, sPath, nHeld = getApply(nodeEffect), DB.getPath(nodeEffect), 0;
	local sPart = sApply == "single" and EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))[nPart or 0];
	for _,tHold in pairs(_tHolds) do
		local tEffect = tHold.tEffects[sPath];
		if tEffect and not (sApply == "action" and tEffect.nAction == _nAction)
				and (sApply ~= "single" or StringManager.contains(tEffect.tParts, sPart)) then
			nHeld = nHeld + 1;
		end
	end
	local nUses = sApply == "twiceperround" and DB.getValue(nodeEffect, "remaininguses", 0) or 1;
	return sApply ~= "" and nHeld >= math.max(nUses, 1);
end

function followParts(nodeEffect, tUse, sLabel)
	local sCurrent = DB.getValue(nodeEffect, "label", "");
	if sCurrent == sLabel then
		return true;
	elseif not tUse or getApply(nodeEffect) ~= "single" then
		return false;
	end
	local tOld, tNew, tParts = EffectManager.parseEffect(sLabel), EffectManager.parseEffect(sCurrent), {};
	for nPart in pairs(tUse.tParts) do
		for nNew,sPart in ipairs(tNew) do
			if sPart == tOld[nPart] and not tParts[nNew] then
				tParts[nNew] = true;
				break;
			end
		end
	end
	tUse.tParts = tParts;
	return next(tParts) ~= nil;
end
