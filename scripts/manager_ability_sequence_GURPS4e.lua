--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local RESULT = "gurpssequence";
local _nUse = 0;
local _nStep = 0;
local _tSeen = {};
local _tWaitingForEffects = {};

function onInit()
	OOBManager.registerOOBMsgHandler(RESULT, AbilitySequenceGURPS4e.handleResult);
	GameManager.addEventFunction("onEffectDelayedUpdateComplete", AbilitySequenceGURPS4e.onEffectsReady);

	ActionsManagerGURPS4e.addPostResolveHandler("ability", function(rSource, _, rRoll)
		if rSource and rRoll.sGurpsUse and not rRoll.bPreview then
			AbilitySequenceGURPS4e.onCheck(rSource, rRoll);
		end
	end);

	local fnGetRoll = GameManager.getFunction("onActionGetRoll");
	GameManager.setFunction("onActionGetRoll", function(rSource, tTargets, tEntry)
		if tEntry and tEntry.rGurpsRoll then
			return AbilitySequenceGURPS4e.getQueuedRoll(rSource, tTargets, tEntry.rGurpsRoll);
		end
		if fnGetRoll then
			return fnGetRoll(rSource, tTargets, tEntry);
		end
	end);
	for _,sType in ipairs({ "heal", "damage", "effect" }) do
		ActionsManagerGURPS4e.addPostResolveHandler(sType, function(rSource, rTarget, rRoll)
			if Session.IsHost and rRoll.sGurpsStep then
				AbilitySequenceGURPS4e.completeStep(rSource, rTarget, rRoll.sGurpsStep);
			end
		end);
	end
end

function getCurrentStep(rSource, sStep)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue and tQueue.tSet[1];
	if tEntry and tEntry.rGurpsRoll and tEntry.sType == sStep then
		return tEntry;
	end
end

-- Core's normal completion message checks both directions, so a self roll
-- can advance two consecutive actions of the same type. Match this step
-- explicitly and let the native queue count each target once.
function completeStep(rSource, rTarget, sStep)
	local tEntry = AbilitySequenceGURPS4e.getCurrentStep(rSource, sStep);
	if not tEntry then
		return;
	end
	local sTarget = ActorManager.getCreatureNodeName(rTarget);
	if tEntry.tCompleted[sTarget] then
		return;
	end
	tEntry.tCompleted[sTarget] = true;
	if ActionsPerformManager.checkActionComplete(rSource, rTarget, { sType = sStep }) then
		if EffectManager.isDelayedUpdate() then
			_tWaitingForEffects[sStep] = rSource;
		else
			ActionsPerformManager.finalizeQueueAction(rSource);
		end
	end
end

-- A no-dice effect can resolve synchronously while CoreRPG still has its
-- database changes buffered. Let those changes reach the next roll.
function onEffectsReady()
	if EffectManager.isDelayedUpdate() or not next(_tWaitingForEffects) then
		return;
	end
	local tWaiting = _tWaitingForEffects;
	_tWaitingForEffects = {};
	for sStep,rSource in pairs(tWaiting) do
		if AbilitySequenceGURPS4e.getCurrentStep(rSource, sStep) then
			ActionsPerformManager.finalizeQueueAction(rSource);
		end
	end
end

local function warn(sKey)
	ChatManager.SystemMessage(Interface.getString("gurps_sequence_" .. sKey));
end

local function getCost(node, bSuccess)
	local nCost = tonumber(DB.getValue(node, bSuccess and "seqcost" or "seqfailcost", 0));
	if nCost and nCost >= 0 and nCost < math.huge and nCost == math.floor(nCost) then
		return nCost;
	end
	return nil;
end

-- Carry the selected terms through the dice tower. The host still reads
-- amounts and resource names from the character record before spending.
local function getSettings(node)
	return table.concat({
		DB.getValue(node, "seqtarget", ""), DB.getValue(node, "seqresist", ""),
		tostring(getCost(node, true)), tostring(getCost(node, false)),
		StringManager.trim(DB.getValue(node, "seqpool", "")):lower(),
	}, "|");
end

-- Only PC resources are eligible. Never search the GM's private party records.
local function pay(rSource, node, nCost, bCommit, bSecret)
	if not nCost then
		warn("invalid");
		return false;
	elseif nCost == 0 then
		return true;
	end
	local sPool = StringManager.trim(DB.getValue(node, "seqpool", "")):lower();
	if sPool == "" or sPool == "fp" then
		if ActorManagerGURPS4e.getFatiguePoints(rSource) - ActorManagerGURPS4e.getFatigue(rSource) < nCost then
			warn("insufficient");
			return false;
		end
		if bCommit then
			InjuryManagerGURPS4e.applyInjury(nil, rSource, "FP", nCost, DB.getValue(node, "name", ""), nil, bSecret);
		end
		return true;
	end
	local nodePool;
	for _,v in ipairs(DB.getChildList(ActorManager.getCreatureNode(rSource), "traits.resourcelist")) do
		if StringManager.trim(DB.getValue(v, "name", "")):lower() == sPool then
			if nodePool then
				warn("pool");
				return false;
			end
			nodePool = v;
		end
	end
	if not nodePool then
		warn("pool");
		return false;
	end
	local nRemaining = DB.getValue(nodePool, "resource_level", 0) - nCost;
	if nRemaining < DB.getValue(nodePool, "min_level", 0) then
		warn("insufficient");
		return false;
	end
	if bCommit then
		DB.setValue(nodePool, "resource_level", "number", nRemaining);
	end
	return true;
end

local function buildEntries(rSource, node, sOutcome)
	local tEntries = {};
	local tNodes = DB.getChildList(node, "gurpsactions");
	table.sort(tNodes, function(a,b) return DB.getName(a) < DB.getName(b); end);
	for _,v in ipairs(tNodes) do
		local sWhen = DB.getValue(v, "seqwhen", "");
		if sWhen == "either" or sWhen == sOutcome then
			local tRolls = AbilityActionsGURPS4e.getLinkedRolls(v, rSource, DB.getValue(node, "name", ""));
			if #tRolls == 0 then
				warn("invalid");
				return;
			end
			for _,rRoll in ipairs(tRolls) do
				_nStep = _nStep + 1;
				rRoll.sGurpsStep = "gurpslinked" .. _nStep;
				table.insert(tEntries, { sType = rRoll.sGurpsStep, rGurpsRoll = rRoll, tCompleted = {},
					sTargeting = (rRoll.sType == "effect") and "all" or "each" });
			end
		end
	end
	return tEntries;
end

function start(node)
	if not node or DB.getValue(node, "seqenabled", 0) ~= 1 then
		return;
	end
	local rSource = ActorManagerGURPS4e.resolveActor(node);
	local rRoll = AbilityActionsGURPS4e.getCheck(node);
	if not rSource or not ActorManager.isPC(rSource) or (not Session.IsHost and not DB.isOwner(ActorManager.getCreatureNode(rSource))) then
		return;
	end
	local nCost, nFailure = getCost(node, true), getCost(node, false);
	if not nCost or not nFailure or ActionsManagerGURPS4e.getRollTargetNumber(rRoll) <= 0 then
		warn("invalid");
		return;
	end
	if not pay(rSource, node, math.max(nCost, nFailure), false) then
		return;
	end

	local tTargets = {};
	if DB.getValue(node, "seqtarget", "") == "self" then
		table.insert(tTargets, ActorManager.getCTNodeName(rSource));
	else
		for _,rTarget in ipairs(TargetingManager.getFullTargets(rSource)) do
			table.insert(tTargets, ActorManager.getCTNodeName(rTarget));
		end
	end
	if not tTargets[1] or tTargets[1] == "" then
		warn("target");
		return;
	end
	-- Only scalar metadata survives a dice throw or tower transfer.
	_nUse = _nUse + 1;
	rRoll.sGurpsUse = table.concat({ Session.UserName or "", os.time(), _nUse }, "-");
	rRoll.sGurpsTargets = table.concat(tTargets, "|");
	rRoll.sGurpsSettings = getSettings(node);
	ActionsManagerGURPS4e.performAction(nil, rSource, rRoll);
end

function succeeded(rRoll)
	local nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + (tonumber(rRoll.nMod) or 0);
	return ActionsManagerGURPS4e.isRollSuccess(ActionsManagerGURPS4e.total(rRoll), nTarget);
end

function onCheck(rSource, rRoll)
	local msg = {
		type = RESULT, sSource = ActorManager.getCreatureNodeName(rSource), sUser = Session.UserName,
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sAbilityNode, sTargets = rRoll.sGurpsTargets,
		sSettings = rRoll.sGurpsSettings,
		sOutcome = AbilitySequenceGURPS4e.succeeded(rRoll) and "success" or "failure",
		sSecret = ActionsManagerGURPS4e.isRollSecret(rRoll) and "1" or "0",
	};
	if Session.IsHost then
		AbilitySequenceGURPS4e.handleResult(msg, true);
	else
		Comm.deliverOOBMessage(msg, "");
	end
end

local function resolveTargets(sTargets)
	local tTargets, tSeen = {}, {};
	for _,sPath in ipairs(StringManager.split(sTargets or "", "|", true)) do
		local rTarget = ActorManager.resolveActor(sPath);
		if rTarget and ActorManager.getCTNodeName(rTarget) == sPath and not tSeen[sPath] then
			tSeen[sPath] = true;
			table.insert(tTargets, rTarget);
		end
	end
	return tTargets;
end

function handleResult(msg, bLocal)
	if not Session.IsHost or (msg.sUse or "") == "" or (msg.sOutcome ~= "success" and msg.sOutcome ~= "failure") then
		return;
	end
	local sSource = (msg.sAbility or ""):match("^(charsheet%.[%w_%-]+)%.abilities%.%a+list%.[%w_%-]+$");
	if not sSource or sSource ~= msg.sSource then
		return;
	end
	local rSource = ActorManager.resolveActor(sSource);
	local node = DB.findNode(msg.sAbility);
	if not rSource or not node or not AbilityActionsGURPS4e.getKind(node) or DB.getValue(node, "seqenabled", 0) ~= 1 then
		return;
	end
	if not bLocal and ((msg.sUser or "") == "" or DB.getOwner(ActorManager.getCreatureNode(rSource)) ~= msg.sUser) then
		return;
	end
	local sKey = sSource .. "|" .. msg.sUse;
	if _tSeen[sKey] then
		return;
	end
	_tSeen[sKey] = true;
	if getSettings(node) ~= msg.sSettings then
		warn("changed");
		return;
	end
	if DB.getValue(node, "seqtarget", "") == "self" and msg.sTargets ~= ActorManager.getCTNodeName(rSource) then
		warn("target");
		return;
	end
	local tTargets = resolveTargets(msg.sTargets);
	if #tTargets == 0 then
		warn("target");
		return;
	end

	local bSuccess = msg.sOutcome == "success";
	local bSecret = msg.sSecret == "1" or CombatManager.isCTHidden(ActorManager.getCTNode(rSource));
	local sResist = DB.getValue(node, "seqresist", "");
	local nCost = getCost(node, bSuccess);
	local tEntries = buildEntries(rSource, node, msg.sOutcome);
	if not tEntries then
		return;
	end
	local function finish(tEligible)
		if #tEligible == 0 then
			return;
		end
		local nodeAbility = DB.findNode(msg.sAbility);
		if not nodeAbility or DB.getValue(nodeAbility, "seqenabled", 0) ~= 1 then
			return;
		end
		if getSettings(nodeAbility) ~= msg.sSettings then
			warn("changed");
			return;
		end
		for _,rTarget in ipairs(tEligible) do
			bSecret = bSecret or CombatManager.isCTHidden(ActorManager.getCTNode(rTarget));
		end
		if not pay(rSource, nodeAbility, nCost, true, bSecret) then
			return;
		end
		if bSecret then
			for _,tEntry in ipairs(tEntries) do
				tEntry.rGurpsRoll.bSecret = true;
			end
		end
		ActionsPerformManager.performActionQueue(rSource, tEligible, tEntries);
	end
	if bSuccess and sResist ~= "" then
		ResistanceManagerGURPS4e.request(tTargets, sResist, bSecret, finish);
	else
		finish(tTargets);
	end
end

function getQueuedRoll(rSource, tTargets, rRoll)
	-- Core counts each target's result. A suppressed roll has no completion
	-- event, so exclude it from this step's target list before dispatch.
	for i = #tTargets, 1, -1 do
		local rTarget = tTargets[i];
		if not ActorManager.getCTNode(rTarget) then
			table.remove(tTargets, i);
		elseif DisabledRollManagerGURPS4e.isRollDisabled(rSource, rRoll, rTarget) then
			DisabledRollManagerGURPS4e.outputNotice(rSource, rTarget, rRoll, ActionsManagerGURPS4e.isRollSecret(rRoll));
			table.remove(tTargets, i);
		elseif CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
			rRoll.bSecret = true;
		end
	end
	if #tTargets > 0 then
		return rRoll;
	end
end
