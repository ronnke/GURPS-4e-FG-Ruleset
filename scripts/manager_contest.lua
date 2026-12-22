--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Existing steps with an empty mode remain ordinary Quick Contests.
local _tModes = { [""] = "quick", resist = "resist", regular = "regular" };

function getOptions(step)
	local sMode = DB.getValue(step, "contestmode", "");
	-- Read both older representations without changing a sheet on open.
	local nEnabled = DB.getValue(step, "contestrule16", 0);
	if sMode == "rule16" then
		sMode, nEnabled = "resist", 1;
	end
	return sMode, DB.getValue(step, "contestcapenabled", nEnabled) == 1,
		AbilityActionManager.normalizeCap(DB.getValue(step, "contestcap", AbilityActionManager.DEFAULT_CAP));
end

function setOptions(step, sMode, bCap, nCap)
	DB.setValue(step, "contestcap", "number", AbilityActionManager.normalizeCap(nCap));
	DB.setValue(step, "contestcapenabled", "number", bCap and 1 or 0);
	DB.setValue(step, "contestmode", "string", sMode or "");
end

function getModeLabel(sMode)
	return Interface.getString("gurps_action_contest_" .. (_tModes[sMode] or "quick"));
end

function isResistance(sMode)
	return sMode == "resist";
end

function getPosition(node, tSteps)
	if AbilityActionManager.getOpeningAbility(node) then
		return 1;
	elseif AbilityActionManager.getOpeningStep(node, tSteps) then
		return 2;
	end
end

-- nil means no contest. A misplaced or incomplete step must never silently
-- turn an opposed action into an unopposed one.
function getStep(node, tSteps)
	local contest;
	tSteps = tSteps or AbilityActionManager.getOrderedSteps(node);
	for i,step in ipairs(tSteps) do
		if DB.getValue(step, "type", "") == "contest" then
			if contest or i ~= ContestManager.getPosition(node, tSteps) or AbilityActionManager.getText(step) == ""
					or DB.getValue(step, "condition", "") ~= "" or not _tModes[ContestManager.getOptions(step)] then
				return false;
			end
			contest = step;
		end
	end
	return contest;
end

function getSettings(step)
	local sMode, bCap, nCap = ContestManager.getOptions(step);
	return string.format("%q %q %q %q %s %d", DB.getName(step), DB.getValue(step, "contestkind", ""), AbilityActionManager.getText(step),
		sMode, DB.getValue(step, "contestmod", 0), bCap and nCap or 0), bCap and nCap or nil;
end

-- B349. Adjust effective scores once, after both sides' modifiers are known.
function getRegularScores(nActor, nOpponent)
	local nLow = math.min(nActor, nOpponent);
	if nLow > 20 then
		return math.floor(10 * nActor / nLow), math.floor(10 * nOpponent / nLow);
	elseif nLow >= 14 or math.max(nActor, nOpponent) <= 6 then
		return nActor - nLow + 10, nOpponent - nLow + 10;
	end
	return nActor, nOpponent;
end

function prepareRegular(tContext, nOpponent)
	local tOpening = tContext.tOpening;
	local nActor, nDefense = ContestManager.getRegularScores(tOpening.nTarget, nOpponent);
	tContext.tActing = ActionsManagerGURPS4e.getRollResult(tOpening.nTotal, nActor);
	tContext.nDefense = nDefense;
	if nDefense ~= nOpponent then
		tContext.nOriginalDefense = nOpponent;
	end
end

-- Never turn automatic failures into successes by comparing numbers.
function resolve(tContext, sMode, tDefense)
	local tAttack = tContext.tOpening;
	if sMode == "regular" then
		if not tContext.tActing then
			ContestManager.prepareRegular(tContext, tDefense.nTarget);
			tDefense = ActionsManagerGURPS4e.getRollResult(tDefense.nTotal, tContext.nDefense, true);
		end
		tAttack = tContext.tActing;
		tContext.tOpposing = tDefense;
		-- Each use resolves one pair of checks. Matching outcomes tie regardless of margin.
		if tAttack.bSuccess == tDefense.bSuccess then
			tContext.sOutcome = "tie";
		else
			tContext.sOutcome = tAttack.bSuccess and "success" or "failure";
		end
		tContext.tMargins = { nMOS = tAttack.nMOS, nMOF = tAttack.nMOF };
		return;
	end
	local sOutcome, nDifference;
	if ContestManager.isResistance(sMode) and not tAttack.bSuccess then
		sOutcome = "failure";
	else
		nDifference = tAttack.nMargin - tDefense.nMargin;
		if tAttack.bSuccess ~= tDefense.bSuccess then
			sOutcome = tAttack.bSuccess and "success" or "failure";
		elseif nDifference == 0 then
			sOutcome = sMode == "" and "tie" or "failure";
		else
			sOutcome = nDifference > 0 and "success" or "failure";
		end
	end
	tContext.sOutcome = sOutcome;
	tContext.tOpposing = tDefense;
	tContext.nDifference = nDifference;
	tContext.nMOV = sOutcome == "success" and nDifference or 0;
	tContext.tMargins = { nMOS = tAttack.nMOS, nMOF = tAttack.nMOF, nMOV = tContext.nMOV };
end
