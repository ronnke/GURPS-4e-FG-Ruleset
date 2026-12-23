--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tModes = { [""] = "quick", resist = "resist", regular = "regular" };

function getOptions(nodeStep)
	local sMode = DB.getValue(nodeStep, "contestmode", "");
	local nEnabled = DB.getValue(nodeStep, "contestrule16", 0);
	if sMode == "rule16" then
		sMode, nEnabled = "resist", 1;
	end
	return sMode, DB.getValue(nodeStep, "contestcapenabled", nEnabled) == 1,
		AbilityActionManager.normalizeCap(DB.getValue(nodeStep, "contestcap", AbilityActionManager.DEFAULT_CAP));
end

function setOptions(nodeStep, sMode, bCap, nCap)
	DB.setValue(nodeStep, "contestcap", "number", AbilityActionManager.normalizeCap(nCap));
	DB.setValue(nodeStep, "contestcapenabled", "number", bCap and 1 or 0);
	DB.setValue(nodeStep, "contestmode", "string", sMode or "");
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

function getStep(node, tSteps)
	local nodeContest;
	tSteps = tSteps or AbilityActionManager.getOrderedSteps(node);
	for i,nodeStep in ipairs(tSteps) do
		if DB.getValue(nodeStep, "type", "") == "contest" then
			if nodeContest or i ~= ContestManager.getPosition(node, tSteps) or AbilityActionManager.getText(nodeStep) == ""
					or DB.getValue(nodeStep, "condition", "") ~= "" or not _tModes[ContestManager.getOptions(nodeStep)] then
				return false;
			end
			nodeContest = nodeStep;
		end
	end
	return nodeContest;
end

function getCap(nodeStep)
	local _, bCap, nCap = ContestManager.getOptions(nodeStep);
	return bCap and nCap or nil;
end

function getCapAgainst(nodeStep, rActor, rOpponent)
	local nCap = ContestManager.getCap(nodeStep);
	if not nCap then
		return nil;
	end
	local rCheck = AbilityActionManager.getOpposingCheck(rOpponent, nodeStep);
	return math.max(nCap, ActionsManagerGURPS4e.getRollPreview(rOpponent, rCheck, rActor) or 0);
end

function getSettings(nodeStep)
	local sMode = ContestManager.getOptions(nodeStep);
	return string.format("%q %q %q %q %s %d", DB.getName(nodeStep), DB.getValue(nodeStep, "contestkind", ""), AbilityActionManager.getText(nodeStep),
		sMode, DB.getValue(nodeStep, "contestmod", 0), ContestManager.getCap(nodeStep) or 0);
end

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

function resolve(tContext, sMode, tDefense)
	local tAttack = tContext.tOpening;
	if sMode == "regular" then
		if not tContext.tActing then
			ContestManager.prepareRegular(tContext, tDefense.nTarget);
			tDefense = ActionsManagerGURPS4e.getRollResult(tDefense.nTotal, tContext.nDefense, true);
		end
		tAttack = tContext.tActing;
		tContext.tOpposing = tDefense;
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
