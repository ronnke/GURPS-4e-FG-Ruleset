--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- IDs correlate events, they do not authenticate the sender. Keep injury IDs
-- numeric for the timeout queue's oldest-first sort.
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

-- Snapshot keys before callbacks can synchronously replace or finish a request.
function matchingKeys(tItems, fnMatch)
	local tKeys = {};
	for vKey,vItem in pairs(tItems) do
		if fnMatch(vItem) then
			table.insert(tKeys, vKey);
		end
	end
	return tKeys;
end

function ownsPC(rActor)
	local node = rActor and ActorManager.isPC(rActor) and ActorManager.getCreatureNode(rActor);
	return node and DB.isOwner(node);
end

-- CoreRPG passes only msg to OOB handlers. Compare a claimed identity with
-- host state, never use it alone to select an actor or authorize a result.
function matchesOwner(rActor, sUser)
	local node = rActor and ActorManager.isPC(rActor) and ActorManager.getCreatureNode(rActor);
	return node and (sUser or "") ~= "" and DB.getOwner(node) == sUser;
end

function getActiveOwner(rActor)
	if not ActorManager.isPC(rActor) then
		return nil;
	end
	local nodeChar = ActorManager.getCreatureNode(rActor);
	local sOwner = nodeChar and DB.getOwner(nodeChar) or "";
	if (sOwner ~= "") and StringManager.contains(User.getActiveUsers(), sOwner)
			and StringManager.contains(User.getActiveIdentities(sOwner), DB.getName(nodeChar)) then
		return sOwner;
	end
	return nil;
end
