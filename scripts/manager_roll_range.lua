--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

MODE_YARD = "yard";
MODE_TABLE = "table";

local _tModeLabels = { [MODE_YARD] = "gurps_action_range_yard", [MODE_TABLE] = "gurps_action_range_table" };

--
-- Settings
--

-- Reads the setting of a Roll step, or of the action linked to an ability for the ability's own roll
function getMode(node)
	local sMode = node and DB.getValue(node, "rollrange", "") or "";
	return _tModeLabels[sMode] and sMode or "";
end

function getOpeningMode(nodeAbility)
	return RollRangeManager.getMode(nodeAbility and DB.getChild(nodeAbility, "combataction"));
end

function getModeLabel(sMode)
	return Interface.getString(_tModeLabels[sMode] or "gurps_action_range_off");
end

-- An opponent's roll never takes a range
function hasRange(rRoll)
	return _tModeLabels[rRoll.sGurpsRange] ~= nil and not rRoll.sGurpsContest;
end

function addTooltip(sText, rRoll)
	if not RollRangeManager.hasRange(rRoll) then
		return sText;
	end
	local sRange = string.format("%s: %s", Interface.getString("gurps_action_range"), RollRangeManager.getModeLabel(rRoll.sGurpsRange));
	return sText and (sText .. "\r" .. sRange) or sRange;
end

--
-- Targets
--

function getSelectedTargets(rSource, rTarget)
	if rTarget then
		return { rTarget };
	end
	return ModifierStack.getTargeting() and TargetingManager.getFullTargets(rSource) or {};
end

local function getRollTargets(rSource, rTarget, rRoll)
	if not rRoll.sGurpsRangeTargets then
		return RollRangeManager.getSelectedTargets(rSource, rTarget);
	end
	local tTargets = {};
	for _,sPath in ipairs(StringManager.split(rRoll.sGurpsRangeTargets, "|", true)) do
		table.insert(tTargets, ActorManager.resolveActor(sPath));
	end
	return tTargets;
end

-- Returns the one combatant to measure to. A roll at several has no single range.
function getTarget(rSource, rTarget, rRoll)
	if not RollRangeManager.hasRange(rRoll) then
		return nil;
	end
	local rResult;
	for _,rOther in ipairs(getRollTargets(rSource, rTarget, rRoll)) do
		if rResult and not ActorManager.isEqual(rResult, rOther) then
			return nil;
		end
		rResult = rOther;
	end
	if not rResult or ActorManager.isEqual(rSource, rResult) then
		return nil;
	end
	-- A tooltip must not tell a player how far away a hidden combatant is
	if rRoll.bPreview and not Session.IsHost and CombatManager.isCTHidden(ActorManager.getCTNode(rResult)) then
		return nil;
	end
	return rResult;
end

--
-- Penalties
--

-- Distance penalty for regular spells (B239), from the end of the caster's reach (B240)
local function getYardPenalty(nYards, nReach)
	return -math.ceil(TokenManagerGURPS4e.roundDistance(math.max(0, nYards - nReach)));
end

-- Returns the penalty, then the effects that changed it
function getPenalty(rSource, rTarget, rRoll, tDescriptors)
	local nYards, nRange;
	if rSource and rTarget then
		nYards, nRange = ActionRanged.getYardsBetween(rSource, rTarget);
	end
	if not nYards then
		return 0;
	elseif rRoll.sGurpsRange == MODE_TABLE then
		return ActionRanged.getRangePenalty(nRange);
	end
	local tUses = {};
	local nReach, nBaseReach = EffectQueryManagerGURPS4e.getEffectReach(rSource, tDescriptors, rTarget, { tUses = tUses, bIgnoreExpire = rRoll.bPreview });
	local nPenalty = getYardPenalty(nYards, nReach);
	return nPenalty, nPenalty ~= getYardPenalty(nYards, nBaseReach) and tUses or nil;
end

function applyPenalty(rRoll, nPenalty)
	if nPenalty ~= 0 and not rRoll.bDisabled then
		rRoll.nMod = (rRoll.nMod or 0) + nPenalty;
		rRoll.sDesc = string.format("%s [%s %+d]", rRoll.sDesc or "", Interface.getString("gurps_action_range"), nPenalty);
	end
end
