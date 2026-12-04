--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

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

function onMeasurePointer(_, _, nStartX, nStartY, nEndX, nEndY)
	local nDistance = math.floor((getDistanceBetween({ x = nStartX, y = nStartY }, { x = nEndX, y = nEndY }) * 100) + 0.5) / 100;
	local sUnits = getDistanceSuffix();

	local nYardsPerUnit = ActionRanged.getYardsPerUnit(sUnits);
	if nYardsPerUnit and (DB.getValue(DB.getParent(getDatabaseNode()), "rangemodifer", 0) ~= 0) then
		return nDistance .. sUnits .. " (" .. ActionRanged.getRangePenalty(nDistance * nYardsPerUnit) .. ")";
	end
	return nDistance .. sUnits;
end
