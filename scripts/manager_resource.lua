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
