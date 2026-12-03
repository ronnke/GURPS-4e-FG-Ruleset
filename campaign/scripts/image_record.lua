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
		if sGridType == "hexcolumn" or sGridType == "hexrow" then
			setTokenOrientationCount(12);
		else
			setTokenOrientationCount(8);
		end
	end
end

function onMeasurePointer(nLength, sPointerType, nStartX, nStartY, nEndX, nEndY)
	local rStart = { x = nStartX, y = nStartY };
	local rEnd = { x = nEndX, y = nEndY };
	local nDistance = math.floor((getDistanceBetween(rStart, rEnd) * 100) + 0.5) / 100;
	local sUnits = getDistanceSuffix();

	local node = DB.getChild(getDatabaseNode(), "..");
	if (DB.getValue(node, "rangemodifer", 0) ~= 0) then
		if sUnits == "ft" or sUnits == "yd" or sUnits == "mi" or sUnits == "m" or sUnits == "km" or sUnits == "nmi" then
			return nDistance .. sUnits .. " (" .. ManagerGURPS4e.calcRangeModifier(nDistance, sUnits) .. ")";
		end
	end
	return nDistance .. sUnits;
end
