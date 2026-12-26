--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local COLOR_MAX = "008000";
local COLOR_MIN = "C11B17";
local COLOR_USED = "AF7817";

function getLevels(nodeResource)
	local nLevel = DB.getValue(nodeResource, "resource_level", 0);
	local nMin = DB.getValue(nodeResource, "min_level", 0);
	local nMax = DB.getValue(nodeResource, "max_level", 0);
	return nLevel, nMin, (nMax > nMin) and nMax or math.huge;
end

function getResource(rActor, sName)
	local nodeFound;
	for _,nodeResource in ipairs(ActorManager.isPC(rActor) and DB.getChildList(ActorManager.getCreatureNode(rActor), "traits.resourcelist") or {}) do
		if StringManager.trim(DB.getValue(nodeResource, "name", "")):lower() == sName:lower() then
			if nodeFound then
				return nil;
			end
			nodeFound = nodeResource;
		end
	end
	return nodeFound;
end

function onResourceChanged(nodeField)
	local nodeResource = DB.getParent(nodeField);
	local nLevel, nMin, nMax = ResourceManager.getLevels(nodeResource);

	if nLevel < nMin then
		DB.setValue(nodeResource, "resource_level", "number", nMin);
	elseif nLevel > nMax then
		DB.setValue(nodeResource, "resource_level", "number", nMax);
	end
end

function getResourceColor(nodeResource)
	if not nodeResource then
		return nil;
	end

	local nLevel, nMin, nMax = ResourceManager.getLevels(nodeResource);

	if nLevel >= nMax then
		return COLOR_MAX;
	elseif nLevel <= nMin then
		return COLOR_MIN;
	end
	return COLOR_USED;
end
