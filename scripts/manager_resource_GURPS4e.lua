--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local function getLevels(nodeResource)
	local nLevel = DB.getValue(nodeResource, "resource_level", 0);
	local nMin = DB.getValue(nodeResource, "min_level", 0);
	local nMax = DB.getValue(nodeResource, "max_level", 0);
	return nLevel, nMin, nMax;
end

function onResourceChanged(nodeField)
	local nodeResource = DB.getParent(nodeField);
	local nLevel, nMin, nMax = getLevels(nodeResource);

	if nLevel < nMin then
		DB.setValue(nodeResource, "resource_level", "number", nMin);
	elseif (nMax > nMin) and (nLevel > nMax) then
		DB.setValue(nodeResource, "resource_level", "number", nMax);
	end
end

function getResourceColor(nodeResource)
	if not nodeResource then
		return nil;
	end

	local nLevel, nMin, nMax = getLevels(nodeResource);

	if (nMax > nMin) and (nLevel >= nMax) then
		return CharManager.COLOR_RESOURCE_MAX;
	elseif nLevel <= nMin then
		return CharManager.COLOR_RESOURCE_MIN;
	end
	return CharManager.COLOR_RESOURCE_USED;
end

-- Resolve only an actor's own PC record. Empty and FP are reserved for fatigue.
function getResource(rActor, sName)
	local node = rActor and ActorManager.getCreatureNode(rActor);
	if not node or not ActorManager.isPC(rActor) or not DB.getPath(node):match("^charsheet%.[^.]+$") then
		return nil;
	end
	local sKey = StringManager.trim(sName or ""):lower();
	if sKey == "" or sKey == "fp" then
		return { bFP = true, nAvailable = math.max(0,
			ActorManagerGURPS4e.getFatiguePoints(rActor) - ActorManagerGURPS4e.getFatigue(rActor)) };
	end
	local nodePool;
	for _,v in ipairs(DB.getChildList(node, "traits.resourcelist")) do
		if StringManager.trim(DB.getValue(v, "name", "")):lower() == sKey then
			if nodePool then
				return nil;
			end
			nodePool = v;
		end
	end
	if nodePool then
		local nLevel, nMin, nMax = getLevels(nodePool);
		return { node = nodePool, nLevel = nLevel, nAvailable = math.max(0, nLevel - nMin),
			nMax = nMax > nMin and nMax or nil };
	end
end

function getAvailable(rActor, sName)
	local tPool = ResourceManagerGURPS4e.getResource(rActor, sName);
	return tPool and tPool.nAvailable;
end

local function validAmount(n)
	return type(n) == "number" and n >= 0 and n < math.huge and n == math.floor(n);
end

function canSpend(rActor, sName, nCost)
	if not validAmount(nCost) then
		return false, "invalid";
	elseif nCost == 0 then
		return true;
	end
	local tPool = ResourceManagerGURPS4e.getResource(rActor, sName);
	if not tPool then
		return false, "pool";
	elseif nCost > tPool.nAvailable then
		return false, "insufficient";
	end
	return true, nil, tPool;
end

-- Never accept an earlier availability snapshot for a commit.
function spend(rActor, sName, nCost, sLabel, bSecret)
	if not Session.IsHost then
		return false, "invalid";
	end
	local bOK, sError, tPool = ResourceManagerGURPS4e.canSpend(rActor, sName, nCost);
	if not bOK or nCost == 0 then
		return bOK, sError;
	end
	if tPool.bFP then
		InjuryManagerGURPS4e.applyInjury(nil, rActor, "FP", nCost, sLabel, nil, bSecret);
	else
		DB.setValue(tPool.node, "resource_level", "number", tPool.nLevel - nCost);
	end
	return true;
end

function restore(rActor, sName, nAmount, sLabel, bSecret)
	if not Session.IsHost or not validAmount(nAmount) then
		return false, "invalid";
	end
	local tPool = ResourceManagerGURPS4e.getResource(rActor, sName);
	if not tPool then
		return false, "pool";
	end
	if tPool.bFP then
		InjuryManagerGURPS4e.applyHealing(rActor, "FP", nAmount, sLabel, bSecret);
	else
		local nLevel = math.min(tPool.nLevel + nAmount, tPool.nMax or math.huge);
		if nLevel > tPool.nLevel then
			DB.setValue(tPool.node, "resource_level", "number", nLevel);
		end
	end
	return true;
end
