--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local BEGIN = "gurpssequencebegin";
local RESULT = "gurpssequence";
local _tUses = {};
local _tWaitingForEffects = {};
-- Core owns queue lifetimes, including /cq. Track only the casting actors.
local _tActiveSources = {};
-- The host owns the IDs. The CT field lets a player capture the same
-- identity before a BEGIN message can be delayed in transit.
local COMBATANT_ID = "gurpscombatantid";
local _tCombatants = {};

function onInit()
	if Session.IsHost then
		CombatManager.setCustomDeleteCombatantHandler(AbilitySequenceGURPS4e.onCombatantDeleted);
		CombatManager.setCustomPostDeleteCombatantHandler(AbilitySequenceGURPS4e.onPostCombatantDeleted);
	end
	OOBManager.registerOOBMsgHandler(BEGIN, AbilitySequenceGURPS4e.handleBegin);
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
			return AbilitySequenceGURPS4e.getQueuedRoll(rSource, tTargets, tEntry.rGurpsRoll, tEntry.sTargeting);
		end
		if fnGetRoll then
			return fnGetRoll(rSource, tTargets, tEntry);
		end
	end);
	for _,sType in ipairs(AbilityActionsGURPS4e.getActionTypes()) do
		ActionsManagerGURPS4e.addPostResolveHandler(sType, function(rSource, rTarget, rRoll)
			if Session.IsHost and rRoll.sGurpsStep then
				AbilitySequenceGURPS4e.completeStep(rSource, rTarget, rRoll.sGurpsStep);
			end
		end);
	end
end

local function onCombatantAdded(_, nodeCT)
	local sId = "ct" .. RequestManagerGURPS4e.nextId();
	_tCombatants[DB.getPath(nodeCT)] = sId;
	DB.setValue(nodeCT, COMBATANT_ID, "string", sId);
end

local function onCombatantIdChanged(nodeId)
	-- Core can copy a record into the new CT node after onChildAdded.
	local nodeCT = DB.getParent(nodeId);
	local sId = _tCombatants[DB.getPath(nodeCT)];
	if sId and DB.getValue(nodeCT, COMBATANT_ID, "") ~= sId then
		DB.setValue(nodeCT, COMBATANT_ID, "string", sId);
	end
end

local function getCombatantId(sPath)
	if sPath == "" then
		return "-"; -- A PC can have no CT entry.
	end
	if Session.IsHost then
		return _tCombatants[sPath];
	end
	local nodeCT = DB.findNode(sPath);
	local sId = nodeCT and DB.getValue(nodeCT, COMBATANT_ID, "");
	if sId and sId ~= "" then
		return sId;
	end
end

function matchesRecipient(rTarget, sRecipient)
	-- Ordinary manual actions carry no sequence identity.
	if not sRecipient then
		return true;
	end
	return rTarget and ActorManager.getCTNode(rTarget)
		and _tCombatants[ActorManager.getCTNodeName(rTarget)] == sRecipient;
end

local function isRemoved(tEntry, rTarget)
	local sPath = ActorManager.getCTNodeName(rTarget);
	local sRecipient = tEntry.tGurpsCombatants[sPath];
	return not sRecipient or not AbilitySequenceGURPS4e.matchesRecipient(rTarget, sRecipient);
end

function getCurrentStep(rSource, sStep)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue and tQueue.tSet[1];
	if tEntry and tEntry.rGurpsRoll and tEntry.sType == sStep and tEntry.rGurpsRoll.sGurpsStep == sStep then
		return tEntry;
	end
end

-- Core decodes shortcuts again when dice land. A PC sheet can survive
-- removal and an NPC path can resolve to an entirely different actor.
function acceptResult(rSource, rTarget, rRoll)
	if not rRoll.sGurpsStep then
		return true;
	end
	local tEntry = AbilitySequenceGURPS4e.getCurrentStep(rSource, rRoll.sGurpsStep);
	if not tEntry or not rTarget or not tEntry.tRecipients then
		return false;
	end
	local sActor = ActorManager.getCreatureNodeName(rTarget);
	local sRecipient = tEntry.tRecipients[sActor];
	if not sRecipient or tEntry.tCompleted[sActor] or not AbilitySequenceGURPS4e.matchesRecipient(rTarget, sRecipient) then
		return false;
	end
	if rRoll.sType == "effect" and (rRoll.sTargets or "") ~= "" then
		-- The bearer can survive while a filter target disappears. An empty
		-- filter would broaden the effect to everyone, so skip it instead.
		local tPaths = {};
		for _,sPath in ipairs(StringManager.split(rRoll.sTargets, "|", true)) do
			if _tCombatants[sPath] and _tCombatants[sPath] == tEntry.tGurpsCombatants[sPath] and DB.findNode(sPath) then
				table.insert(tPaths, sPath);
			end
		end
		if #tPaths == 0 then
			return false;
		end
		rRoll.sTargets = table.concat(tPaths, "|");
	end
	rRoll.sGurpsRecipient = sRecipient;
	return true;
end

function onTabletopInit()
	if Session.IsHost then
		for _,sKey in ipairs(CombatManager.getTrackerKeys()) do
			DB.addHandler(CombatManager.getTrackerPath(sKey), "onChildAdded", onCombatantAdded);
			for _,nodeCT in pairs(CombatManager.getCombatantNodes(sKey)) do
				onCombatantAdded(nil, nodeCT);
			end
		end
		CombatManager.addAllCombatantFieldChangeHandler(COMBATANT_ID, "onUpdate", onCombatantIdChanged);
	end

	-- Core owns effects and installs its result slot at tabletop init.
	-- Its post-resolve hook fires after the effect has been applied.
	local fnEffect = ActionsManager.getResultHandler("effect");
	if Session.IsHost and fnEffect then
		ActionsManager.registerResultHandler("effect", function(rSource, rTarget, rRoll)
			if AbilitySequenceGURPS4e.acceptResult(rSource, rTarget, rRoll) then
				return fnEffect(rSource, rTarget, rRoll);
			end
		end);
	end
end

local function advanceQueue(rSource, bCancel)
	-- Core keys the queue by sheet, but passes the finishing actor to the
	-- next step. A manual roll or deletion can retain an obsolete CT path.
	local sSource = ActorManager.getCreatureNodeName(rSource);
	_tActiveSources[sSource] = nil;
	local rCurrent = ActorManager.resolveActor(sSource) or rSource;
	if bCancel then
		ActionsPerformManager.dequeueActorActionQueueData(rCurrent);
		ActionsPerformManager.performNextQueueAction(rCurrent);
	else
		ActionsPerformManager.finalizeQueueAction(rCurrent);
	end
end

function cancelManualStep(rSource, sStep)
	if not Session.IsHost or not AbilitySequenceGURPS4e.getCurrentStep(rSource, sStep) then
		return;
	end
	-- One Core queue per use. Keep unrelated queued uses and prior payments.
	_tWaitingForEffects[sStep] = nil;
	advanceQueue(rSource, true);
end

-- The native queue counts targets before onActionPostTargeting. Reconcile
-- its completion list with any edits made by extensions during that event.
function setStepTargets(rSource, rRoll, tGroups)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue.tSet[1];
	tEntry.tRecipients = {};
	local tTargets, tSeen = {}, {};
	for _,tGroup in ipairs(tGroups) do
		for _,rTarget in ipairs(tGroup) do
			local sTarget = ActorManager.getCreatureNodeName(rTarget);
			if not tSeen[sTarget] then
				tSeen[sTarget] = true;
				local sPath = ActorManager.getCTNodeName(rTarget);
				if not tEntry.tGurpsCombatants[sPath] then
					-- An extension redirected this group during targeting.
					tEntry.tGurpsCombatants[sPath] = _tCombatants[sPath];
				end
				tEntry.tRecipients[sTarget] = tEntry.tGurpsCombatants[sPath];
				table.insert(tTargets, rTarget);
			end
			if CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
				tQueue.bGurpsSecret = true;
				rRoll.bSecret = true;
			end
		end
	end
	tQueue.tActionTargets = tTargets;
	if #tTargets == 0 then
		-- Core unlocks delayed effects even when there are no groups.
		_tWaitingForEffects[rRoll.sGurpsStep] = rSource;
		return false;
	end
	return true;
end

-- Core's normal completion message checks both directions, so a self roll
-- can advance two consecutive actions of the same type. Match this step
-- explicitly and let the native queue count each target once.
function completeStep(rSource, rTarget, sStep)
	local tEntry = AbilitySequenceGURPS4e.getCurrentStep(rSource, sStep);
	if not tEntry or not rTarget then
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
			advanceQueue(rSource);
		end
	end
end

function onCombatantDeleted(nodeCT)
	_tCombatants[DB.getPath(nodeCT)] = nil;
end

function onPostCombatantDeleted()
	-- Completing the last target can start another paid use synchronously.
	-- Wait for Core's onChildDeleted, then retire the affected steps once.
	local tRetire = {};
	for sSource,rSource in pairs(_tActiveSources) do
		local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
		local tEntry = tQueue and tQueue.tSet[1];
		if not tEntry or not tEntry.tGurpsCombatants then
			_tActiveSources[sSource] = nil;
		else
			for _,rTarget in ipairs(tQueue.tActionTargets) do
				if isRemoved(tEntry, rTarget) then
					table.insert(tRetire, { rSource, rTarget, tEntry.sType });
				end
			end
		end
	end
	for _,t in ipairs(tRetire) do
		AbilitySequenceGURPS4e.completeStep(unpack(t));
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
			advanceQueue(rSource);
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

local function pay(rSource, node, nCost, bCommit, bSecret)
	local sPool = DB.getValue(node, "seqpool", "");
	local bOK, sError;
	if bCommit then
		bOK, sError = ResourceManagerGURPS4e.spend(rSource, sPool, nCost, DB.getValue(node, "name", ""), bSecret);
	else
		bOK, sError = ResourceManagerGURPS4e.canSpend(rSource, sPool, nCost);
	end
	if not bOK then
		warn(sError);
	end
	return bOK;
end

local function getTargeting(rRoll)
	if rRoll.sType ~= "effect" then
		return "each";
	end
	if rRoll.bSelfTarget then
		return rRoll.sTargets and "totargets" or "self";
	end
	return "all";
end

-- Keep the chosen branch on the host. Compare its inputs across the
-- resistance wait without invoking any extension roll builder twice.
local function getBranch(node, sOutcome)
	local tRows, tSnapshot = {}, {};
	local tNodes = DB.getChildList(node, "gurpsactions");
	table.sort(tNodes, function(a,b) return DB.getName(a) < DB.getName(b); end);
	for _,v in ipairs(tNodes) do
		local sWhen = DB.getValue(v, "seqwhen", "");
		if sWhen == "either" or sWhen == sOutcome then
			table.insert(tRows, v);
			table.insert(tSnapshot, string.format("%q %q %q %q %s", DB.getName(v), sWhen,
				DB.getValue(v, "type", ""), DB.getValue(v, "expression", ""), DB.getValue(v, "duration", 0)));
		end
	end
	return table.concat(tSnapshot, "\n"), tRows;
end

local function buildEntries(rSource, node, tRows)
	local tEntries = {};
	for _,v in ipairs(tRows) do
		local tRolls = AbilityActionsGURPS4e.getLinkedRolls(v, rSource, DB.getValue(node, "name", ""));
		if #tRolls == 0 then
			warn("invalid");
			return;
		end
		for _,rRoll in ipairs(tRolls) do
			rRoll.sGurpsStep = "gurpslinked" .. RequestManagerGURPS4e.nextId();
			table.insert(tEntries, { sType = rRoll.sGurpsStep, rGurpsRoll = rRoll, tCompleted = {},
				sTargeting = getTargeting(rRoll) });
		end
	end
	return tEntries;
end

-- Player checks can finish locally or in the GM's tower. Record the
-- selection on the host before either path can deliver a result.
function handleBegin(msg, bLocal)
	if not Session.IsHost or (msg.sUse or "") == "" then
		return;
	end
	local rSource = ActorManager.resolveActor(msg.sSource);
	if not rSource or not ActorManager.isPC(rSource) or
			(not bLocal and not RequestManagerGURPS4e.matchesOwner(rSource, msg.sUser)) then
		return;
	end
	local sKey = msg.sSource .. "|" .. msg.sUse;
	if _tUses[sKey] then
		return;
	end
	local sSourceCT = ActorManager.getCTNodeName(rSource);
	if not msg.sSourceID or msg.sSourceID ~= getCombatantId(sSourceCT) then
		return;
	end
	local tPaths = StringManager.split(msg.sTargets or "", "|", true);
	local tIDs = StringManager.split(msg.sTargetIDs or "", "|", true);
	if #tIDs ~= #tPaths or #tPaths == 0 then
		return;
	end
	-- Keep only the original combatants still present at delivery.
	-- resolveTargets checks them again after the dice land.
	local tCombatants = {};
	if sSourceCT ~= "" then
		tCombatants[sSourceCT] = msg.sSourceID;
	end
	for i,sPath in ipairs(tPaths) do
		if tCombatants[sPath] and tCombatants[sPath] ~= tIDs[i] then
			return;
		end
		if _tCombatants[sPath] == tIDs[i] then
			tCombatants[sPath] = tIDs[i];
		end
	end
	_tUses[sKey] = { tGurpsCombatants = tCombatants, sTargets = msg.sTargets, sAbility = msg.sAbility,
		sSourceCT = sSourceCT, sOwner = not bLocal and msg.sUser or nil };
end

function start(node)
	if not node or DB.getValue(node, "seqenabled", 0) ~= 1 then
		return;
	end
	local rSource = ActorManagerGURPS4e.resolveActor(node);
	local rRoll = AbilityActionsGURPS4e.getCheck(node);
	if not RequestManagerGURPS4e.ownsPC(rSource) then
		return;
	end
	local nCost, nFailure = getCost(node, true), getCost(node, false);
	if not rRoll or not nCost or not nFailure or ActionsManagerGURPS4e.getRollTargetNumber(rRoll) <= 0 then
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
	local sSourceID = getCombatantId(ActorManager.getCTNodeName(rSource));
	local tTargetIDs = {};
	for i,sPath in ipairs(tTargets) do
		tTargetIDs[i] = getCombatantId(sPath);
		if not sSourceID or not tTargetIDs[i] then
			warn("sync");
			return;
		end
	end
	-- Only scalar metadata survives a dice throw or tower transfer.
	rRoll.sGurpsUse = (Session.UserName or "") .. "-" .. RequestManagerGURPS4e.nextId();
	rRoll.sGurpsTargets = table.concat(tTargets, "|");
	rRoll.sGurpsSettings = getSettings(node);
	local msg = { type = BEGIN, sSource = ActorManager.getCreatureNodeName(rSource), sUser = Session.UserName,
		sSourceID = sSourceID, sTargetIDs = table.concat(tTargetIDs, "|"),
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sAbilityNode, sTargets = rRoll.sGurpsTargets };
	if Session.IsHost then
		AbilitySequenceGURPS4e.handleBegin(msg, true);
	else
		Comm.deliverOOBMessage(msg, "");
	end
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

local function resolveTargets(tUse)
	local tTargets, tSeen = {}, {};
	for _,sPath in ipairs(StringManager.split(tUse.sTargets, "|", true)) do
		local rTarget = ActorManager.resolveActor(sPath);
		if rTarget and ActorManager.getCTNodeName(rTarget) == sPath and not tSeen[sPath] and not isRemoved(tUse, rTarget) then
			tSeen[sPath] = true;
			table.insert(tTargets, rTarget);
		end
	end
	return tTargets;
end

-- A client cannot evaluate the GM's reveal option. Recheck on the host
-- at each asynchronous boundary without ever clearing prior secrecy.
local function isPrivate(rSource, bSecret)
	return ActionsManagerGURPS4e.isRollSecret({ bSecret = bSecret })
			or CombatManager.isCTHidden(ActorManager.getCTNode(rSource));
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
	if not bLocal and not RequestManagerGURPS4e.matchesOwner(rSource, msg.sUser) then
		return;
	end
	local sKey = sSource .. "|" .. msg.sUse;
	local tUse = _tUses[sKey];
	if type(tUse) ~= "table" or tUse.sAbility ~= msg.sAbility or (not bLocal and tUse.sOwner ~= msg.sUser) then
		return;
	end
	_tUses[sKey] = true; -- Reject replay without retaining the snapshot.
	local function validCaster()
		return (not tUse.sOwner or RequestManagerGURPS4e.matchesOwner(rSource, tUse.sOwner))
			and (tUse.sSourceCT == "" or (ActorManager.getCTNodeName(rSource) == tUse.sSourceCT and not isRemoved(tUse, rSource)));
	end
	if getSettings(node) ~= msg.sSettings then
		warn("changed");
		return;
	end
	if not validCaster() or msg.sTargets ~= tUse.sTargets or
			(DB.getValue(node, "seqtarget", "") == "self" and msg.sTargets ~= ActorManager.getCTNodeName(rSource)) then
		warn("target");
		return;
	end
	local tTargets = resolveTargets(tUse);
	if #tTargets == 0 then
		warn("target");
		return;
	end

	local bSuccess = msg.sOutcome == "success";
	local bSecret = isPrivate(rSource, msg.sSecret == "1");
	local sResist = DB.getValue(node, "seqresist", "");
	local bResist = bSuccess and sResist ~= "";
	local nCost = getCost(node, bSuccess);
	local sBranch, tRows = getBranch(node, msg.sOutcome);
	local tEntries = buildEntries(rSource, node, tRows);
	if not tEntries then
		return;
	end
	local function finish(tEligible)
		-- Failed resistance checks can outlive their CT entries while
		-- waiting for other players. Never pay for a replacement actor.
		for i = #tEligible, 1, -1 do
			if isRemoved(tUse, tEligible[i]) then
				table.remove(tEligible, i);
			end
		end
		if #tEligible == 0 then
			return;
		end
		local nodeAbility = DB.findNode(msg.sAbility);
		if not nodeAbility or DB.getValue(nodeAbility, "seqenabled", 0) ~= 1 then
			return;
		end
		if not ActorManager.getCreatureNode(rSource) or not validCaster() then
			return;
		end
		if getSettings(nodeAbility) ~= msg.sSettings or (bResist and getBranch(nodeAbility, msg.sOutcome) ~= sBranch) then
			warn("changed");
			return;
		end
		bSecret = isPrivate(rSource, bSecret);
		for _,rTarget in ipairs(tEligible) do
			bSecret = bSecret or CombatManager.isCTHidden(ActorManager.getCTNode(rTarget));
		end
		if not pay(rSource, nodeAbility, nCost, true, bSecret) then
			return;
		end
		for _,tEntry in ipairs(tEntries) do
			-- Extensions may add recipients to the shared map during targeting.
			tEntry.sGurpsCaster = tUse.tGurpsCombatants[tUse.sSourceCT];
			tEntry.tGurpsCombatants = tUse.tGurpsCombatants;
			if bSecret then
				tEntry.rGurpsRoll.bSecret = true;
			end
		end
		ActionsPerformManager.performActionQueue(rSource, tEligible, tEntries);
	end
	if bResist then
		ResistanceManagerGURPS4e.request(tTargets, sResist, bSecret, finish);
	else
		finish(tTargets);
	end
end

function getQueuedRoll(rSource, tTargets, rRoll, sTargeting)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue.tSet[1];
	-- For SELF TO TARGETS, Core supplies only the filters in tTargets.
	-- Check the bearer separately and let Core skip just this step.
	if sTargeting == "totargets" or sTargeting == "self" then
		if not tEntry.sGurpsCaster or not AbilitySequenceGURPS4e.matchesRecipient(rSource, tEntry.sGurpsCaster) then
			return;
		end
	end
	tQueue.bGurpsSecret = isPrivate(rSource, tQueue.bGurpsSecret or rRoll.bSecret);
	for _,rTarget in ipairs(tQueue.tTargets) do
		if CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
			tQueue.bGurpsSecret = true;
		end
	end
	if tQueue.bGurpsSecret then
		rRoll.bSecret = true;
	end
	-- Core counts each target's result. A suppressed roll has no completion
	-- event, so exclude it from this step's target list before dispatch.
	for i = #tTargets, 1, -1 do
		local rTarget = tTargets[i];
		if isRemoved(tEntry, rTarget) then
			table.remove(tTargets, i);
		elseif DisabledRollManagerGURPS4e.isRollDisabled(rSource, rRoll, rTarget) then
			DisabledRollManagerGURPS4e.outputNotice(rSource, rTarget, rRoll, ActionsManagerGURPS4e.isRollSecret(rRoll));
			table.remove(tTargets, i);
		end
	end
	if #tTargets > 0 then
		_tActiveSources[ActorManager.getCreatureNodeName(rSource)] = rSource;
		if sTargeting == "totargets" then
			-- Core targets the caster and passes the effect filter separately.
			local tPaths = {};
			for _,rTarget in ipairs(tTargets) do
				table.insert(tPaths, ActorManager.getCTNodeName(rTarget));
			end
			rRoll.sTargets = table.concat(tPaths, "|");
		end
		return rRoll;
	end
end
