--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local function sendNotice(tPayment, sRes, ...)
	EffectManager.message(string.format(Interface.getString(sRes), tPayment.sName, ...), tPayment.rActor, tPayment.bPrivate);
end

--
-- Working out the change to each pool before any is made
--

local function openPool(tPayment, tLedger, tPool)
	local sKey = tPool.sPool or tPool.sName:lower();
	for _,tEntry in ipairs(tLedger) do
		if (tEntry.sKey == sKey) and (tEntry.sPool == tPool.sPool) then
			return tEntry;
		end
	end
	local tEntry = { sKey = sKey, sPool = tPool.sPool, nLevel = 0, nMin = 0, nMax = 0 };
	local nLevel, nMax;
	if tPool.sPool then
		nLevel, nMax, tEntry.bOverdraw = InjuryManager.getPoolLevels(tPayment.rActor, tPool.sPool);
	else
		tEntry.nodeResource = ResourceManager.getResource(tPayment.rActor, tPool.sName);
		if tEntry.nodeResource then
			nLevel, tEntry.nMin, nMax = ResourceManager.getLevels(tEntry.nodeResource);
		end
	end
	if nLevel then
		tEntry.nLevel, tEntry.nMax = nLevel, nMax;
	else
		sendNotice(tPayment, "effect_action_message_nopool", tPool.sPool or tPool.sName);
	end
	tEntry.nStart = tEntry.nLevel;
	table.insert(tLedger, tEntry);
	return tEntry;
end

local function takeCost(tPayment, tLedger, tPart)
	local nLeft = math.max(0, math.floor(tPart.nTotal));
	for nPool,tPool in ipairs(tPart.tPools) do
		if nLeft > 0 then
			local tEntry = openPool(tPayment, tLedger, tPool);
			local nTaken = math.min(nLeft, math.max(0, tEntry.nLevel - tEntry.nMin));
			if tEntry.bOverdraw and (nPool == #tPart.tPools) then
				nTaken = nLeft;
			end
			tEntry.nLevel = tEntry.nLevel - nTaken;
			nLeft = nLeft - nTaken;
		end
	end
	return (nLeft == 0);
end

local function giveGain(tPayment, tLedger, tPart)
	local nLeft = math.max(0, math.floor(tPart.nTotal));
	for _,tPool in ipairs(tPart.tPools) do
		if nLeft > 0 then
			local tEntry = openPool(tPayment, tLedger, tPool);
			local nGiven = math.min(nLeft, math.max(0, tEntry.nMax - tEntry.nLevel));
			tEntry.nLevel = tEntry.nLevel + nGiven;
			nLeft = nLeft - nGiven;
		end
	end
end

local function closeLedger(tPayment, tLedger)
	for _,tEntry in ipairs(tLedger) do
		local nChange = tEntry.nLevel - tEntry.nStart;
		if nChange ~= 0 then
			if tEntry.nodeResource then
				DB.setValue(tEntry.nodeResource, "resource_level", "number", tEntry.nLevel);
				sendNotice(tPayment, "effect_action_message_resource", DB.getValue(tEntry.nodeResource, "name", ""), tEntry.nStart, tEntry.nLevel);
			elseif tEntry.sPool == "CP" then
				InjuryManager.applyInjury(nil, tPayment.rActor, tEntry.sPool, nChange, tPayment.sName, nil, tPayment.bPrivate, tPayment.rSource);
			elseif nChange > 0 then
				InjuryManager.applyHealing(tPayment.rActor, tEntry.sPool, nChange, tPayment.sName, tPayment.bPrivate, tPayment.rSource);
			else
				InjuryManager.applyPayment(tPayment.rActor, tEntry.sPool, -nChange, tPayment.sName, tPayment.bPrivate, tPayment.rSource);
			end
		end
	end
end

--
-- Paying costs and giving gains
--

function pay(tPayment)
	local tLedger, tUnpaid = {}, {};
	for _,tPart in ipairs(tPayment.tParts) do
		if not takeCost(tPayment, tLedger, tPart) then
			table.insert(tUnpaid, tPart.sText);
		end
	end
	if #tUnpaid > 0 then
		sendNotice(tPayment, "effect_action_message_unpaid", table.concat(tUnpaid, "; "));
		return false;
	end
	closeLedger(tPayment, tLedger);
	return true;
end

function give(tPayment)
	local tLedger = {};
	for _,tPart in ipairs(tPayment.tParts) do
		giveGain(tPayment, tLedger, tPart);
	end
	closeLedger(tPayment, tLedger);
end
