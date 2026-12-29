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

function getModeLabel(sMode)
	return Interface.getString(_tModeLabels[sMode] or "gurps_action_range_off");
end

-- An opponent's roll never takes a range
function hasRange(rRoll)
	return _tModeLabels[rRoll.sGurpsRange] ~= nil and not rRoll.sGurpsContest;
end

function addTooltip(sText, rRoll)
	local tLines = {};
	if sText then
		table.insert(tLines, sText);
	end
	if RollRangeManager.hasRange(rRoll) then
		table.insert(tLines, string.format("%s: %s", Interface.getString("gurps_action_range"), RollRangeManager.getModeLabel(rRoll.sGurpsRange)));
	end
	if rRoll.bGurpsShared then
		table.insert(tLines, Interface.getString("gurps_action_shared"));
	end
	return #tLines > 0 and table.concat(tLines, "\r") or nil;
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
	if not RollRangeManager.hasRange(rRoll) or SharedRollManager.isShared(rRoll) then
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
	local rReachTarget = not SharedRollManager.isShared(rRoll) and rTarget or nil;
	local nReach, nBaseReach = EffectQueryManagerGURPS4e.getEffectReach(rSource, tDescriptors, rReachTarget, { tUses = tUses, bIgnoreExpire = rRoll.bPreview });
	local nPenalty = getYardPenalty(nYards, nReach);
	return nPenalty, nPenalty ~= getYardPenalty(nYards, nBaseReach) and tUses or nil;
end

-- Returns the penalty for each target of a shared roll, then the effects that changed any of them.
-- Effects that depend on one target don't count.
function getSharedPenalties(rSource, rRoll, tDescriptors)
	if not RollRangeManager.hasRange(rRoll) then
		return;
	end
	local tPenalties, tUses = {}, nil;
	for i,t in ipairs(SharedRollManager.getTargets(rRoll)) do
		local nPenalty, tTargetUses = RollRangeManager.getPenalty(rSource, ActorManager.resolveActor(t.sPath), rRoll, tDescriptors);
		tPenalties[i], tUses = string.format("%d", nPenalty), tUses or tTargetUses;
	end
	return table.concat(tPenalties, "|"), tUses;
end

function getNote(nPenalty)
	return string.format("[%s %+d]", Interface.getString("gurps_action_range"), nPenalty);
end

function applyPenalty(rRoll, nPenalty)
	if nPenalty ~= 0 and not rRoll.bDisabled then
		rRoll.nMod = (rRoll.nMod or 0) + nPenalty;
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc or "", RollRangeManager.getNote(nPenalty));
	end
end
