--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActionsManager.registerModHandler("ranged", ActionRanged.modRanged);
	ActionsManager.registerPostRollHandler("ranged", ActionRanged.onRangedRoll);
	ActionsManager.registerResultHandler("ranged", ActionRanged.onRanged);
end

--
-- Range penalties
--

-- Size and Speed/Range Table (B550): linear measurements in yards, repeating every factor of 10
local _tRangeSteps = { 2, 3, 5, 7, 10, 15 };

-- Yards per map distance unit
local _tYardsPerUnit = {
	["ft"] = 1/3,
	["yd"] = 1,
	["mi"] = 1760,
	["m"] = 1.0936133,
	["km"] = 1093.6133,
	["nmi"] = 2025.37,
};

function getRangePenalty(nYards)
	nYards = tonumber(nYards) or 0;
	if nYards <= 2 or nYards ~= nYards or nYards == math.huge then
		return 0;
	end
	local nScale = 1;
	local nPenalty = 0;
	while true do
		for i, nStep in ipairs(_tRangeSteps) do
			if nYards <= nStep * nScale then
				return -(nPenalty + i - 1);
			end
		end
		nScale = nScale * 10;
		nPenalty = nPenalty + #_tRangeSteps;
	end
end

function getYardsPerUnit(sUnits)
	return _tYardsPerUnit[sUnits or ""];
end

function applyRangeModifier(rSource, rTarget, rRoll)
	if not rSource or not rTarget or (OptionsManager.getOption("AUTORANGE") ~= "on") then
		return;
	end
	local nDistance, _, sUnits = TokenManagerGURPS4e.getDistanceBetween(rSource, rTarget);
	if not nDistance or (nDistance <= 0) then
		return;
	end

	local nPenalty = ActionRanged.getRangePenalty(nDistance * (ActionRanged.getYardsPerUnit(sUnits) or 1));
	if nPenalty ~= 0 then
		rRoll.nMod = (rRoll.nMod or 0) + nPenalty;
		rRoll.sDesc = string.format("%s(%+d)", rRoll.sDesc or "", nPenalty);
	end
end

--
-- Rolls
--

function getRoll(_, sNode)
	local rRoll, nodeMode = ActionsManagerGURPS4e.getAttackRoll("ranged", sNode);
	if nodeMode then
		local sRoF, sRoFMultiplier = string.match(DB.getValue(nodeMode, "rof", ""), "(%d+)%s*[x]?%s*(%d*)");
		rRoll.nRoF = tonumber(sRoF) or 0;
		rRoll.nRoFMultiplier = tonumber(sRoFMultiplier) or 1;
		rRoll.nRcl = math.max(1, tonumber(string.match(DB.getValue(nodeMode, "rcl", ""), "%d+")) or 1);
	end
	return rRoll;
end

function modRanged(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.applyAttackEffects(rSource, rTarget, rRoll, "ranged");
	ActionRanged.applyRangeModifier(rSource, rTarget, rRoll);
end

-- Rapid fire (B373): one hit, plus one per full Rcl of margin, up to the shots fired
function getRapidFireHits(rRoll, nTotal, nTarget)
	if not ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget) then
		return 0;
	end
	local nShots = (tonumber(rRoll.nRoF) or 0) * (tonumber(rRoll.nRoFMultiplier) or 1);
	local nHits = 1 + math.floor(math.max(0, nTarget - nTotal) / (tonumber(rRoll.nRcl) or 1));
	return math.min(nHits, nShots);
end

function onRanged(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	local sWeapon = ActionsManagerGURPS4e.getWeaponLabel(rRoll.sWeapon, rRoll.sMode);
	local nTotal, nTarget = ActionsManagerGURPS4e.setSuccessRollText(rMessage, rTarget, rRoll, sWeapon);

	local nHits = ActionRanged.getRapidFireHits(rRoll, nTotal, nTarget);
	if nHits > 0 then
		rMessage.text = rMessage.text .. string.format(" [Maximum %d hit%s]", nHits, nHits > 1 and "s" or "");
	end

	DefenseQueueManagerGURPS4e.outputAttackResult(rMessage, rSource, rTarget, rRoll, nTotal, nTarget, nHits);
end

-- Ammo is spent once per roll, not once per target
function onRangedRoll(_, rRoll)
	local nodeMode = DB.findNode(rRoll.sNode or "");
	local nodeWeapon = nodeMode and DB.getChild(nodeMode, "...");
	if not nodeWeapon or not (Session.IsHost or DB.isOwner(nodeMode)) then
		return;
	end

	local nAmmo = DB.getValue(nodeWeapon, "ammo", 0) - (tonumber(rRoll.nRoF) or 0);
	DB.setValue(nodeWeapon, "ammo", "number", math.max(0, nAmmo));
end

modRoll = modRanged;
onRoll = onRanged;
onPostRoll = onRangedRoll;
