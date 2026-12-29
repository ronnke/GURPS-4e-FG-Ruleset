--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActionsManagerGURPS4e.registerRollHandlers("ranged", ActionRanged.modRoll, ActionRanged.onRoll, ActionRanged.onPostRoll);
end

--
-- Range penalties
--

local _tRangeSteps = { 2, 3, 5, 7, 10, 15 };

local _tYardsPerUnit = {
	[""] = 1,
	["ft"] = 1/3,
	["yd"] = 1,
	["mi"] = 1760,
	["m"] = 1.0936133,
	["km"] = 1093.6133,
	["nmi"] = 2025.37,
};
-- With the house rule on, a metre is a yard, as in "Game Metric" (B9)
local _tGameMetricYardsPerUnit = { ["m"] = 1, ["km"] = 1000 };

function getRangePenalty(nYards)
	nYards = tonumber(nYards) or 0;
	if nYards <= 2 or nYards ~= nYards or nYards == math.huge then
		return 0;
	end
	local nScale = 1;
	local nPenalty = 0;
	while true do
		for i,nStep in ipairs(_tRangeSteps) do
			if nYards <= nStep * nScale then
				return -(nPenalty + i - 1);
			end
		end
		nScale = nScale * 10;
		nPenalty = nPenalty + #_tRangeSteps;
	end
end

-- Firing upward and downward (B407)
function getEffectiveRange(nGround, nElevation)
	if nElevation > 0 then
		return nGround + nElevation;
	end
	return math.max(nGround + (nElevation / 2), nGround / 2);
end

function getYardsPerUnit(sUnits)
	sUnits = StringManager.trim(sUnits or ""):lower();
	return (OptionsManager.isOption("METREYARD", "on") and _tGameMetricYardsPerUnit[sUnits]) or _tYardsPerUnit[sUnits];
end

-- Returns the distance in yards, then the effective range
function getYardsBetween(rSource, rTarget)
	local nDistance, nRange = TokenManagerGURPS4e.getDistanceBetween(rSource, rTarget);
	if not nDistance then
		return nil;
	end
	local _, sUnits = TokenManager.getImageGridUnits(ActorManager.getToken(rSource));
	local nYardsPerUnit = ActionRanged.getYardsPerUnit(sUnits);
	if not nYardsPerUnit then
		return nil;
	end
	return nDistance * nYardsPerUnit, nRange * nYardsPerUnit;
end

function applyRangeModifier(rSource, rTarget, rRoll)
	if not rSource or not rTarget or (OptionsManager.getOption("AUTORANGE") ~= "on") then
		return;
	end
	local _, nRange = ActionRanged.getYardsBetween(rSource, rTarget);
	if not nRange then
		return;
	end
	local nPenalty = ActionRanged.getRangePenalty(nRange);
	if nPenalty ~= 0 then
		rRoll.nMod = (rRoll.nMod or 0) + nPenalty;
		rRoll.sDesc = string.format("%s(%+d)", rRoll.sDesc or "", nPenalty);
	end
end

--
-- Rolls
--

function getRateOfFire(nodeMode)
	local sRoF, sRest = tostring(DB.getValue(nodeMode, "rof", "")):match("(%d+)(.*)");
	local sMultiplier = sRest and sRest:gsub("×", "x"):match("^%s*[xX]%s*(%d+)");
	return tonumber(sRoF) or 0, tonumber(sMultiplier) or 1;
end

function getRapidFireStats(nodeMode, tStats)
	tStats = tStats or {};
	tStats.nRoF, tStats.nRoFMultiplier = ActionRanged.getRateOfFire(nodeMode);
	tStats.nRcl = math.max(1, tonumber(string.match(DB.getValue(nodeMode, "rcl", ""), "%d+")) or 1);
	return tStats;
end

function getRoll(_, sNode)
	return ActionsManagerGURPS4e.getAttackRoll("ranged", sNode);
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.modAttack(rSource, rTarget, rRoll, "ranged");
	ActionRanged.applyRangeModifier(rSource, rTarget, rRoll);
end

function getRapidFireHits(rRoll, nTotal, nTarget)
	if not ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget) then
		return 0;
	end
	local nShots = (tonumber(rRoll.nShotsFired) or tonumber(rRoll.nRoF) or 0) * (tonumber(rRoll.nRoFMultiplier) or 1);
	local nHits = 1 + math.floor(math.max(0, nTarget - nTotal) / (tonumber(rRoll.nRcl) or 1));
	return math.min(nHits, nShots);
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	local rMessage, nTotal, nTarget = RollPresentationManager.getAttackResult(rSource, rTarget, rRoll);

	local nHits = ActionRanged.getRapidFireHits(rRoll, nTotal, nTarget);
	if rMessage and nHits > 0 then
		rMessage.text = rMessage.text .. " " .. string.format(Interface.getString(nHits > 1 and "ranged_result_maximum_multiple" or "ranged_result_maximum"), nHits);
	end

	DefenseQueueManager.outputAttackResult(rMessage, rSource, rTarget, rRoll, nTotal, nTarget, nHits);
end

function onPostRoll(_, rRoll)
	local nodeMode = DB.findNode(rRoll.sNode or "");
	local nodeWeapon = nodeMode and DB.getChild(nodeMode, "...");
	if not nodeWeapon or not (Session.IsHost or DB.isOwner(nodeMode)) then
		return;
	end

	local nAmmo = DB.getValue(nodeWeapon, "ammo", 0);
	if nAmmo > 0 then
		rRoll.nShotsFired = math.min(nAmmo, tonumber(rRoll.nRoF) or 0);
		DB.setValue(nodeWeapon, "ammo", "number", nAmmo - rRoll.nShotsFired);
	end
end
