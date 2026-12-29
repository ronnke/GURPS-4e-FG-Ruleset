--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

-- One roll for all targets: its setting, its targets and the outcome for each of them

local _tRanks = { success = 3, tie = 2, failure = 1 };

--
-- Setting and targets
--

-- The checkbox counts only on an opening roll, and only while it is visible
function isEnabled(nodeAction, tSteps)
	local nodeOpening = AbilityActionManager.getOpeningAbility(nodeAction) and nodeAction or AbilityActionManager.getOpeningStep(nodeAction, tSteps);
	return nodeOpening ~= nil and DB.getValue(nodeOpening, "rollshared", 0) == 1
		and SharedRollManager.isAvailable(nodeAction, nodeOpening, tSteps);
end

function isAvailable(nodeAction, nodeOpening, tSteps)
	if RollRangeManager.getMode(nodeOpening) ~= "" then
		return true;
	end
	for _,nodeStep in ipairs(tSteps or DB.getChildList(nodeAction, "gurpsactions")) do
		if DB.getValue(nodeStep, "type", "") == "contest" then
			return true;
		end
	end
	return false;
end

function showCheckbox(w, bShow)
	w.rollshared.setVisible(bShow);
	w.rollshared_label.setVisible(bShow);
end

-- Reads both settings of an ability's own roll
function readOpening(rRoll, nodeAbility)
	local nodeAction = nodeAbility and DB.getChild(nodeAbility, "combataction");
	rRoll.sGurpsRange = RollRangeManager.getMode(nodeAction);
	rRoll.bGurpsShared = nodeAction and SharedRollManager.isEnabled(nodeAction) or nil;
end

-- With one target or none, the setting makes no difference
function isShared(rRoll)
	return rRoll.bGurpsShared ~= nil and (rRoll.sGurpsRangeTargets or ""):find("|", 1, true) ~= nil;
end

function getTargets(rRoll)
	local tMods = StringManager.split(rRoll.sGurpsRangeMods or "", "|", true);
	local tCaps = StringManager.split(rRoll.sGurpsTargetCaps or "", "|", true);
	local tTargets = {};
	for i,sPath in ipairs(StringManager.split(rRoll.sGurpsRangeTargets or "", "|", true)) do
		tTargets[i] = { sPath = sPath, nMod = tonumber(tMods[i]) or 0, nCap = tonumber(tCaps[i]) or tonumber(rRoll.nGurpsRollCap) };
	end
	return tTargets;
end

function hasHiddenTarget(rRoll)
	for _,t in ipairs(SharedRollManager.getTargets(rRoll)) do
		if CombatManager.isCTHidden(t.sPath) then
			return true;
		end
	end
	return false;
end

-- Returns a line for each target with its range, score and result, then the best score.
-- nScore leaves out range and caps.
function getResultText(rRoll, nTotal, nScore)
	local tLines, nBest = {}, nil;
	for _,t in ipairs(SharedRollManager.getTargets(rRoll)) do
		local rTarget = ActorManager.resolveActor(t.sPath);
		-- A combatant can leave while the dice are rolling
		if rTarget then
			local nTarget = nScore + t.nMod;
			local sLine = ActorManager.resolveDisplayName(rTarget) .. ":";
			if t.nMod ~= 0 then
				sLine = sLine .. " " .. RollRangeManager.getNote(t.nMod);
			end
			if t.nCap and t.nCap < nTarget then
				sLine = string.format("%s (%d) ->", sLine, nTarget);
				nTarget = t.nCap;
			end
			table.insert(tLines, string.format("%s (%d) %s", sLine, nTarget, ActionsManagerGURPS4e.getRollResultText(nTotal, nTarget)));
			nBest = math.max(nBest or nTarget, nTarget);
		end
	end
	return table.concat(tLines, "\n"), nBest;
end

--
-- Outcomes. These functions only calculate.
--

-- Removes repeated and empty paths, and the one that can't be a target
function getDistinctPaths(tPaths, sExcluded)
	local tDistinct, tSeen = {}, {};
	for _,sPath in ipairs(tPaths) do
		if sPath ~= "" and sPath ~= sExcluded and not tSeen[sPath] then
			tSeen[sPath] = true;
			table.insert(tDistinct, sPath);
		end
	end
	return tDistinct;
end

-- Reads a whole number of 0 or less for each target. Returns nothing if the list doesn't fit the use.
function readModifiers(sMods, nTargets, bRange)
	local tMods = StringManager.split(sMods or "", "|", true);
	if #tMods ~= (bRange and nTargets or 0) then
		return;
	end
	for i,sMod in ipairs(tMods) do
		local nMod = sMod:match("^%-?%d+$") and tonumber(sMod);
		if not nMod or nMod > 0 then
			return;
		end
		tMods[i] = nMod;
	end
	return tMods;
end

-- Returns a copy of the context of the roll with the result for one target
function getTargetContext(tContext, nMod, nCap)
	local tResult = UtilityManager.copyDeep(tContext);
	tResult.tOpening = ActionsManagerGURPS4e.getRollResult(tContext.tOpening.nTotal, tContext.tOpening.nTarget + nMod);
	tResult.sOutcome = tResult.tOpening.bSuccess and "success" or "failure";
	ActionsManagerGURPS4e.applyOpeningCap(tResult, nCap);
	return tResult;
end

-- Only a won Quick or Resistance Contest has a margin of victory
local function getMargin(tContext)
	return tContext.sOutcome == "success" and tContext.nMOV or (tContext.tActing or tContext.tOpening).nMargin;
end

-- Returns the context that Self steps use: the best outcome, then the best margin, then the target selected first
function getBest(tContexts)
	local tBest;
	for _,tContext in ipairs(tContexts) do
		local nLead = tBest and _tRanks[tContext.sOutcome] - _tRanks[tBest.sOutcome];
		if not tBest or nLead > 0 or (nLead == 0 and getMargin(tContext) > getMargin(tBest)) then
			tBest = tContext;
		end
	end
	return tBest;
end
