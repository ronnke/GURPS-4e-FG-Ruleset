--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _nRequest = 0;
local _nRow = 0;
local _nSession;
local _tApplications = {};

function nextId()
	_nSession = _nSession or os.time();
	_nRequest = _nRequest + 1;
	return string.format("%.0f%06d", _nSession, _nRequest);
end

function take(tRequests, sId)
	local tRequest = tRequests[sId or ""];
	if tRequest then
		tRequests[sId] = nil;
	end
	return tRequest;
end

function matchingKeys(tItems, fnMatch)
	local tKeys = {};
	for vKey,vItem in pairs(tItems) do
		if fnMatch(vItem) then
			table.insert(tKeys, vKey);
		end
	end
	return tKeys;
end

function getHostList(sRoot, nodeCT, tPending)
	local nodeList = DB.createNode(DB.getPath(sRoot, DB.getPath(nodeCT)));
	for _,node in ipairs(DB.getChildList(nodeList)) do
		if not tPending[DB.getPath(node)] then
			DB.deleteNode(node);
		end
	end
	return nodeList;
end

function addHostRow(sRoot, sCombatant, sId, sSection, tValues)
	local node = DB.createChild(DB.createNode(DB.getPath(sRoot, sCombatant)), sId);
	for sName,vValue in pairs(tValues) do
		DB.setValue(node, sName, type(vValue), vValue);
	end
	_nRow = _nRow + 1;
	DB.setValue(node, "order", "number", _nRow);
	WindowManagerGURPS4e.showPendingAction(DB.getPath(node), sCombatant, sSection);
end

function getCombatant(sPath, sId)
	local rActor = sId and ActorManager.resolveActor(sPath);
	if rActor and ActorManager.getCTNodeName(rActor) == sPath and AbilitySequenceManager.getCombatantId(sPath) == sId then
		return rActor;
	end
end

function ownsPC(rActor)
	return rActor and ActorManager.isPC(rActor) and ActorManager.isOwner(rActor);
end

function matchesOwner(rActor, sUser)
	return rActor and (sUser or "") ~= "" and ActorManager.getOwner(rActor) == sUser;
end

function canActFor(rActor, sUser)
	return rActor and (not ActorManager.isPC(rActor) or RequestManager.matchesOwner(rActor, sUser));
end

local function getApplicationID(rActor)
	return rActor and AbilitySequenceManager.getCombatantId(ActorManager.getCTNodeName(rActor));
end

function sendApplication(rSource, rTarget, msg)
	msg.sRequestID = RequestManager.nextId();
	msg.sUser = Session.UserName;
	msg.sSourceNode = ActorManager.getCreatureNodeName(rSource);
	msg.sSourceID = getApplicationID(rSource);
	if rTarget then
		msg.sTargetNode = ActorManager.getCreatureNodeName(rTarget);
		msg.sTargetID = getApplicationID(rTarget);
	end
	Comm.deliverOOBMessage(msg, "");
end

local function resolveParticipant(sPath, sID)
	if type(sPath) ~= "string" or sPath == "" or not sID then
		return;
	end
	local rActor = ActorManager.resolveActor(sPath);
	if rActor and ActorManager.getCreatureNodeName(rActor) == sPath and getApplicationID(rActor) == sID then
		return rActor;
	end
end

function acceptApplication(msg)
	if not Session.IsHost or type(msg.sRequestID) ~= "string" or not msg.sRequestID:match("^%d+$")
			or type(msg.sUser) ~= "string" then
		return;
	end
	local rSource = resolveParticipant(msg.sSourceNode, msg.sSourceID);
	if not RequestManager.canActFor(rSource, msg.sUser) then
		return;
	end
	local rTarget = resolveParticipant(msg.sTargetNode, msg.sTargetID);
	if msg.sTargetNode and not rTarget then
		return;
	end
	local sKey = msg.sUser .. ":" .. msg.sRequestID;
	if _tApplications[sKey] then
		return;
	end
	_tApplications[sKey] = true;
	return rSource, rTarget;
end

function getActiveOwner(rActor)
	if not ActorManager.isPC(rActor) then
		return nil;
	end
	local nodeChar = ActorManager.getCreatureNode(rActor);
	local sOwner = nodeChar and ActorManager.getOwner(rActor) or "";
	if (sOwner ~= "") and StringManager.contains(User.getActiveUsers(), sOwner)
			and StringManager.contains(User.getActiveIdentities(sOwner), DB.getName(nodeChar)) then
		return sOwner;
	end
	return nil;
end

-- Calls fnLeft(fnOwned, sUser, sCharacter) when a player releases a PC, or disconnects (no sCharacter).
-- fnOwned(sOwner, sCreature) tells whether a request belonged to that player.
function onPlayerLeft(fnLeft)
	User.addEventHandler("onLogin", function(sUser, bActivated)
		if not bActivated then
			fnLeft(function(sOwner) return sOwner == sUser; end, sUser);
		end
	end);
	User.addEventHandler("onIdentityActivation", function(sIdentity, sUser, bActivated)
		if not bActivated then
			local sCharacter = "charsheet." .. sIdentity;
			fnLeft(function(sOwner, sCreature) return sOwner == sUser and sCreature == sCharacter; end, sUser, sCharacter);
		end
	end);
end
