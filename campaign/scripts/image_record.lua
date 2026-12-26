--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tAreaPointers = { circle = true, cone = true, rectangle = true };

function onInit()
	if super and super.onInit then
		super.onInit();
	end

	onGridStateChanged(getGridType());
end

function onGridStateChanged(sGridType)
	if Session.IsHost then
		local bHexGrid = (sGridType == "hexcolumn") or (sGridType == "hexrow");
		setTokenOrientationCount(bHexGrid and 12 or 8);
	end
end

local function isHiddenToken(token)
	return not Session.IsHost and CombatManager.isCTHidden(CombatManager.getCTFromToken(token));
end

local function findToken(nX, nY)
	local tokenNearest;
	local nNearest = math.huge;
	for _,token in ipairs(getTokens()) do
		local nTokenX, nTokenY = token.getPosition();
		local nOffset = math.max(math.abs(nTokenX - nX), math.abs(nTokenY - nY));
		if nOffset < nNearest and nOffset < TokenManager.getTokenSpace(token) * getGridSize() / 2 and not isHiddenToken(token) then
			tokenNearest, nNearest = token, nOffset;
		end
	end
	return tokenNearest;
end

-- Returns the distance to show, then the range for the penalty
local function getPointerDistance(sType, nStartX, nStartY, nEndX, nEndY)
	if not _tAreaPointers[sType] then
		local tokenStart, tokenEnd = findToken(nStartX, nStartY), findToken(nEndX, nEndY);
		if tokenStart and tokenEnd and tokenStart ~= tokenEnd then
			return TokenManagerGURPS4e.getTokenDistance(tokenStart, tokenEnd);
		end
	end
	local nDistance = TokenManagerGURPS4e.roundDistance(getDistanceBetween({ x = nStartX, y = nStartY }, { x = nEndX, y = nEndY }));
	return nDistance, nDistance;
end

function onMeasurePointer(_, sType, nStartX, nStartY, nEndX, nEndY)
	local nDistance, nRange = getPointerDistance(sType, nStartX, nStartY, nEndX, nEndY);
	local sUnits = getDistanceSuffix();

	local nYardsPerUnit = ActionRanged.getYardsPerUnit(sUnits);
	if nYardsPerUnit and (DB.getValue(DB.getParent(getDatabaseNode()), "rangemodifer", 0) ~= 0) then
		return nDistance .. sUnits .. " (" .. ActionRanged.getRangePenalty(nRange * nYardsPerUnit) .. ")";
	end
	return nDistance .. sUnits;
end
