--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _nRequest = 0;
local _nSession;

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

-- Tracker rows persist across sessions, while their requests live in memory.
-- Remove stale display rows only when binding the list, never on insertion.
function getHostList(sRoot, nodeCT, tPending)
	local nodeList = DB.createNode(DB.getPath(sRoot, DB.getPath(nodeCT)));
	for _,node in ipairs(DB.getChildList(nodeList)) do
		if not tPending[DB.getPath(node)] then
			DB.deleteNode(node);
		end
	end
	return nodeList;
end

function ownsPC(rActor)
	return rActor and ActorManager.isPC(rActor) and ActorManager.isOwner(rActor);
end

function matchesOwner(rActor, sUser)
	return rActor and (sUser or "") ~= "" and ActorManager.getOwner(rActor) == sUser;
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
