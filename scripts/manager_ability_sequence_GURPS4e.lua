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

	for _,sType in ipairs({ "ability", "heal", "damage", "effect" }) do
		ActionsManagerGURPS4e.addPostResolveHandler(sType, AbilitySequenceGURPS4e.onStepResolved);
	end

	local fnGetRoll = GameManager.getFunction("onActionGetRoll");
	GameManager.setFunction("onActionGetRoll", function(rSource, tTargets, tEntry)
		if tEntry and tEntry.rGurpsRoll then
			return AbilitySequenceGURPS4e.getQueuedRoll(rSource, tTargets, tEntry.rGurpsRoll, tEntry.sTargeting);
		end
		if fnGetRoll then
			return fnGetRoll(rSource, tTargets, tEntry);
		end
	end);
end

function onStepResolved(rSource, rTarget, rRoll)
	if rRoll.sType == "ability" and rSource and rRoll.sGurpsUse and not rRoll.bPreview then
		AbilitySequenceGURPS4e.onCheck(rSource, rRoll);
	elseif Session.IsHost and rRoll.sGurpsStep then
		AbilitySequenceGURPS4e.completeStep(rSource, rTarget, rRoll.sGurpsStep);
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

-- An NPC's CT record can itself be the source. PC sheet queues survive
-- removal from the tracker, as do checks that started outside it.
local function isDeletedCaster(tEntry, rSource, sSource)
	return tEntry.sGurpsCaster and sSource == ActorManager.getCTNodeName(rSource)
		and _tCombatants[sSource] ~= tEntry.sGurpsCaster;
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

local function cancelUse(rSource, sStep)
	if not Session.IsHost or not AbilitySequenceGURPS4e.getCurrentStep(rSource, sStep) then
		return;
	end
	-- One Core queue per use. Keep unrelated queued uses.
	_tWaitingForEffects[sStep] = nil;
	advanceQueue(rSource, true);
end

function cancelManualStep(rSource, sStep)
	cancelUse(rSource, sStep);
end

-- The native queue counts targets before onActionPostTargeting. Reconcile
-- its completion list with any edits made by extensions during that event.
function setStepTargets(rSource, rRoll, tGroups)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue.tSet[1];
	if tEntry.sTargeting == "none" and #tGroups > 0 then
		-- Core accepts any completion when its tracking list is empty, even
		-- the opener's late message. Track one completion against the source
		-- while leaving the actual roll's target group empty.
		tQueue.tActionTargets = { rSource };
		return true;
	end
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
	if tEntry and tEntry.sTargeting == "none" then
		rTarget = rSource;
	end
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
	-- Completing the last target can start another queued use synchronously.
	-- Wait for Core's onChildDeleted, then retire the affected steps once.
	local tRetire, tCancel = {}, {};
	for sSource,rSource in pairs(_tActiveSources) do
		local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
		local tEntry = tQueue and tQueue.tSet[1];
		if not tEntry or not tEntry.tGurpsCombatants then
			_tActiveSources[sSource] = nil;
		elseif isDeletedCaster(tEntry, rSource, sSource) then
			-- The pending dice can no longer resolve their source.
			table.insert(tCancel, { rSource, tEntry.sType });
		elseif tEntry.sTargeting ~= "none" then
			for _,rTarget in ipairs(tQueue.tActionTargets) do
				if isRemoved(tEntry, rTarget) then
					table.insert(tRetire, { rSource, rTarget, tEntry.sType });
				end
			end
		end
	end
	for _,t in ipairs(tCancel) do
		cancelUse(unpack(t));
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

local function getCustomSource(sPath)
	-- Module names belong to the actor path and may themselves contain dots.
	local sRecord, sModule = sPath:match("^([^@]*)(.*)$");
	local sSource = sRecord:match("^(.+)%.combat%.actionlist%.[^.]+$") or AbilityActionsGURPS4e.getSheetActionSource(sRecord);
	return sSource and (sSource .. sModule);
end

local function isCustom(node)
	return getCustomSource(DB.getPath(node)) ~= nil;
end

local function getRollSettings(step)
	return string.format("%q %q %s %s", DB.getValue(step, "rolllist", ""), DB.getValue(step, "rollref", ""),
		DB.getValue(step, "rollmod", 0), DB.getValue(step, "level", 0));
end

local function getSettings(node)
	local tSettings = { "action", DB.getValue(node, "seqtarget", "") };
	if isCustom(node) then
		-- A custom opener is a child. Keep the real skill path on the roll.
		local first = AbilityActionsGURPS4e.getOpeningStep(node);
		if first then
			table.insert(tSettings, DB.getName(first));
			table.insert(tSettings, DB.getValue(first, "expression", ""));
			table.insert(tSettings, getRollSettings(first));
		end
	end
	return table.concat(tSettings, "|");
end

local function getTargeting(rRoll, sRecipient)
	if rRoll.sType == "ability" then
		return "none"; -- One check regardless of the number of recipients.
	end
	-- Inline effect tags can also specify a bearer and filter targets.
	if rRoll.sType == "effect" and rRoll.bSelfTarget then
		return rRoll.sTargets and "totargets" or "self";
	end
	if sRecipient == "self" then
		return "self";
	end
	return rRoll.sType == "effect" and "all" or "each";
end

local function matchesOutcome(sWhen, sOutcome, bCustom)
	return sWhen == "either" or sWhen == sOutcome or (bCustom and sWhen == "");
end

-- Count configured steps across both outcomes. The actual roll selects
-- its branch later, independently of whether the Run button is visible.
function hasSequence(node)
	local nSteps = AbilityActionsGURPS4e.getOpeningAbility(node) and 1 or 0;
	for _,step in ipairs(DB.getChildList(node, "gurpsactions")) do
		local sWhen = DB.getValue(step, "condition", "");
		if (matchesOutcome(sWhen, "success", true) or sWhen == "failure") and AbilityActionsGURPS4e.isConfigured(step) then
			nSteps = nSteps + 1;
			if nSteps == 2 then
				return true;
			end
		end
	end
	return false;
end

-- Compare only the selected steps across asynchronous checks. Building a
-- snapshot must never invoke a roll builder or read a new target selection.
local function getBranch(node, sOutcome, tNodes)
	local tRows, tSnapshot = {}, { string.format("%q", AbilityActionsGURPS4e.getActionName(node)) };
	local bCustom = isCustom(node);
	local bChildOpener = bCustom and not AbilityActionsGURPS4e.getOpeningAbility(node);
	for i,v in ipairs(tNodes or AbilityActionsGURPS4e.getOrderedSteps(node)) do
		local sWhen = DB.getValue(v, bCustom and "condition" or "seqwhen", "");
		local bOpening = bChildOpener and i == 1 and DB.getValue(v, "type", "") == "roll";
		if not bOpening and matchesOutcome(sWhen, sOutcome, bCustom) and AbilityActionsGURPS4e.isConfigured(v) then
			table.insert(tRows, v);
			table.insert(tSnapshot, string.format("%q %q %q %s %q %q %s %q %q %q %q", DB.getName(v), sWhen,
				DB.getValue(v, "name", ""), getRollSettings(v),
				DB.getValue(v, "type", ""), DB.getValue(v, "expression", ""), DB.getValue(v, "duration", 0),
				DB.getValue(v, "unit", ""), DB.getValue(v, "expiration", ""), DB.getValue(v, "initsource", ""),
				AbilityActionsGURPS4e.getStepTarget(node, v)));
		end
	end
	return table.concat(tSnapshot, "\n"), tRows;
end

local function buildEntries(rSource, node, tRows)
	local tEntries = {};
	for _,v in ipairs(tRows) do
		local sRecipient = AbilityActionsGURPS4e.getStepTarget(node, v);
		local tRolls = AbilityActionsGURPS4e.getLinkedRolls(v, rSource, AbilityActionsGURPS4e.getActionName(node));
		if #tRolls == 0 then
			warn("invalid");
			return;
		end
		for _,rRoll in ipairs(tRolls) do
			rRoll.sGurpsStep = "gurpslinked" .. RequestManagerGURPS4e.nextId();
			table.insert(tEntries, { sType = rRoll.sGurpsStep, rGurpsRoll = rRoll, tCompleted = {},
				sTargeting = getTargeting(rRoll, sRecipient) });
		end
	end
	return tEntries;
end

-- Capture the selection separately from the caster. Adding the caster
-- to a mixed queue's target list would also hit it on every Targets step.
local function getTargetMode(node)
	if not isCustom(node) then
		return DB.getValue(node, "seqtarget", "") == "self" and "self" or "targets";
	end
	local first = AbilityActionsGURPS4e.getOpeningAbility(node) or AbilityActionsGURPS4e.getOpeningStep(node);
	local mode;
	for _,step in ipairs(DB.getChildList(node, "gurpsactions")) do
		local sWhen = DB.getValue(step, "condition", "");
		if DB.getValue(step, "type", "") ~= "roll"
				and AbilityActionsGURPS4e.isConfigured(step) and
				(matchesOutcome(sWhen, "success", true) or (first and sWhen == "failure")) then
			local recipient = AbilityActionsGURPS4e.getStepTarget(node, step);
			if mode and mode ~= recipient then
				return "mixed";
			end
			mode = recipient;
		end
	end
	return mode or "none";
end

-- Player checks can finish locally or in the GM's tower. Record the
-- selection on the host before either path can deliver a result.
function handleBegin(msg, bLocal)
	if not Session.IsHost or (msg.sUse or "") == "" then
		return;
	end
	local rSource = ActorManager.resolveActor(msg.sSource);
	if not rSource or (not bLocal and (not ActorManager.isPC(rSource)
			or not RequestManagerGURPS4e.matchesOwner(rSource, msg.sUser))) then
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
	local sCustomSource = getCustomSource(msg.sAbility or "");
	if sCustomSource and sCustomSource ~= msg.sSource then
		return;
	end
	local node = sCustomSource and DB.findNode(msg.sAbility);
	if (sCustomSource and not node) or #tIDs ~= #tPaths then
		return;
	end
	local mode = node and getTargetMode(node);
	-- A changed mode can turn the caster's self-only snapshot into a
	-- selection for a newly targeted step while a player request is in transit.
	if (mode and mode ~= msg.sTargetMode)
			or (#tPaths == 0 and mode ~= "none" and mode ~= "mixed")
			or (mode == "self" and (#tPaths ~= 1 or tPaths[1] ~= sSourceCT))
			or (mode == "mixed" and sSourceCT == "") then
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
	local tUse = { tGurpsCombatants = tCombatants, sTargets = msg.sTargets, sAbility = msg.sAbility,
		sSourceCT = sSourceCT, sTargetMode = mode, sOwner = not bLocal and msg.sUser or nil };
	if node then
		local tSteps = AbilityActionsGURPS4e.getOrderedSteps(node);
		tUse.tBranches = {
			success = getBranch(node, "success", tSteps),
			failure = getBranch(node, "failure", tSteps),
		};
	end
	_tUses[sKey] = tUse;
end

local function getTargetPaths(tTargets)
	local tPaths = {};
	for i,rTarget in ipairs(tTargets) do
		tPaths[i] = ActorManager.getCTNodeName(rTarget);
	end
	return tPaths;
end

local function sendBegin(node, rSource, rRoll, mode, tPaths)
	local sSourceID = getCombatantId(ActorManager.getCTNodeName(rSource));
	if not sSourceID then
		warn("sync");
		return;
	end
	local tTargetIDs = {};
	for i,sPath in ipairs(tPaths) do
		tTargetIDs[i] = getCombatantId(sPath);
		if not tTargetIDs[i] then
			warn("sync");
			return;
		end
	end
	-- Only scalar metadata survives a dice throw or tower transfer.
	rRoll.sGurpsAction = DB.getPath(node);
	rRoll.sGurpsUse = (Session.UserName or "") .. "-" .. RequestManagerGURPS4e.nextId();
	rRoll.sGurpsTargets = table.concat(tPaths, "|");
	local msg = { type = BEGIN, sSource = ActorManager.getCreatureNodeName(rSource), sUser = Session.UserName,
		sSourceID = sSourceID, sTargetMode = mode, sTargetIDs = table.concat(tTargetIDs, "|"),
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sGurpsAction, sTargets = rRoll.sGurpsTargets };
	if Session.IsHost then
		AbilitySequenceGURPS4e.handleBegin(msg, true);
	else
		Comm.deliverOOBMessage(msg, "");
	end
	return rRoll;
end

local function beginUse(node, rSource, rRoll, bSkipCheck, rTarget)
	if not bSkipCheck and ActionsManagerGURPS4e.getRollTargetNumber(rRoll) <= 0 then
		warn("invalid");
		return;
	end

	local mode = getTargetMode(node);
	local tPaths = {};
	if mode ~= "none" then
		if mode == "self" or rTarget then
			tPaths = getTargetPaths({ mode == "self" and rSource or rTarget });
		elseif ModifierStack.getTargeting() then
			tPaths = getTargetPaths(TargetingManager.getFullTargets(rSource));
		end
	end
	if (mode == "mixed" and ActorManager.getCTNodeName(rSource) == "")
			or ((mode == "self" or mode == "targets") and (tPaths[1] or "") == "") then
		warn("target");
		return;
	end
	rRoll = rRoll or { bSecret = Input.isControlPressed() };
	rRoll.sGurpsSettings = getSettings(node);
	return sendBegin(node, rSource, rRoll, mode, tPaths);
end

-- The original roll is already in progress. Attach the same host snapshot
-- used by Run, leaving a normal check intact if it has no runnable follow-up.
function prepareSheetRoll(rSource, rTarget, rRoll)
	if not rSource or not rRoll.sAbilityNode or rRoll.sGurpsUse or rRoll.sGurpsStep then
		return;
	end
	local sRecord, sModule = rRoll.sAbilityNode:match("^([^@]*)(.*)$");
	local sAction = sRecord .. ".combataction" .. sModule;
	if getCustomSource(sAction) ~= ActorManager.getCreatureNodeName(rSource) then
		return;
	end
	local node = DB.findNode(sAction);
	if node and AbilitySequenceGURPS4e.hasSequence(node) and (Session.IsHost or RequestManagerGURPS4e.ownsPC(rSource)) then
		beginUse(node, rSource, rRoll, false, rTarget);
	end
end

function start(node)
	if not node then
		return;
	end
	local bCustom = isCustom(node);
	if not bCustom and DB.getValue(node, "seqenabled", 0) ~= 1 then
		warn("setup");
		return;
	end
	local rSource = ActorManagerGURPS4e.resolveActor(node);
	if not RequestManagerGURPS4e.ownsPC(rSource) and not (bCustom and Session.IsHost and rSource) then
		return;
	end
	local rRoll, bSkipCheck;
	local ability = AbilityActionsGURPS4e.getOpeningAbility(node);
	if ability or not bCustom then
		rRoll = AbilityActionsGURPS4e.getCheck(ability or node);
	else
		local first = AbilityActionsGURPS4e.getOpeningStep(node);
		if first then
			rRoll = AbilityActionsGURPS4e.getLinkedRolls(first, rSource, AbilityActionsGURPS4e.getActionName(node))[1];
		else
			local _, tRows = getBranch(node, "success");
			if #tRows == 0 then
				warn("empty");
				return;
			end
			bSkipCheck = true;
		end
	end
	rRoll = beginUse(node, rSource, rRoll, bSkipCheck);
	if not rRoll then
		return;
	end
	if bSkipCheck then
		AbilitySequenceGURPS4e.onCheck(rSource, rRoll, "success");
	else
		ActionsManagerGURPS4e.performAction(nil, rSource, rRoll);
	end
end

function succeeded(rRoll)
	local nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + (tonumber(rRoll.nMod) or 0);
	return ActionsManagerGURPS4e.isRollSuccess(ActionsManagerGURPS4e.total(rRoll), nTarget);
end

function onCheck(rSource, rRoll, sOutcome)
	local msg = {
		type = RESULT, sSource = ActorManager.getCreatureNodeName(rSource), sUser = Session.UserName,
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sGurpsAction or rRoll.sAbilityNode, sTargets = rRoll.sGurpsTargets,
		sSettings = rRoll.sGurpsSettings,
		sOutcome = sOutcome or (AbilitySequenceGURPS4e.succeeded(rRoll) and "success" or "failure"),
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
local function isPrivate(rSource, bSecret, tTargets)
	if ActionsManagerGURPS4e.isRollSecret({ bSecret = bSecret })
			or CombatManager.isCTHidden(ActorManager.getCTNode(rSource)) then
		return true;
	end
	for _,rTarget in ipairs(tTargets or {}) do
		if CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
			return true;
		end
	end
	return false;
end

function handleResult(msg, bLocal)
	if not Session.IsHost or (msg.sUse or "") == "" or (msg.sOutcome ~= "success" and msg.sOutcome ~= "failure") then
		return;
	end
	local sGroup = getCustomSource(msg.sAbility or "");
	local sSource = sGroup or (msg.sAbility or ""):match("^(charsheet%.[%w_%-]+)%.abilities%.%a+list%.[%w_%-]+$");
	if not sSource or sSource ~= msg.sSource then
		return;
	end
	local rSource = ActorManager.resolveActor(sSource);
	local node = DB.findNode(msg.sAbility);
	if not rSource or not node or ActorManager.getCreatureNodeName(rSource) ~= sSource then
		return;
	end
	if not sGroup and (not AbilityActionsGURPS4e.getKind(node) or DB.getValue(node, "seqenabled", 0) ~= 1) then
		return;
	end
	if not bLocal and (not ActorManager.isPC(rSource) or not RequestManagerGURPS4e.matchesOwner(rSource, msg.sUser)) then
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
	local sBranch, tRows = getBranch(node, msg.sOutcome);
	if tUse.tBranches and tUse.tBranches[msg.sOutcome] ~= sBranch then
		warn("changed");
		return;
	end
	-- BEGIN already validated the absence of targets. A later edit to the
	-- unselected branch should not change the original targeting requirement.
	local bNoTargets = tUse.sTargets == "";
	if not validCaster() or msg.sTargets ~= tUse.sTargets or
			(not sGroup and DB.getValue(node, "seqtarget", "") == "self" and msg.sTargets ~= ActorManager.getCTNodeName(rSource)) then
		warn("target");
		return;
	end
	local tTargets = resolveTargets(tUse);
	if not bNoTargets and #tTargets == 0 then
		warn("target");
		return;
	end

	if bNoTargets and tUse.sTargetMode == "mixed" then
		-- A missing selection cannot redirect a Targets step to the caster.
		local bHasSelf = false;
		for i = #tRows, 1, -1 do
			local step = tRows[i];
			if DB.getValue(step, "type", "") ~= "roll" then
				if AbilityActionsGURPS4e.getStepTarget(node, step) == "self" then
					bHasSelf = true;
				else
					table.remove(tRows, i);
				end
			end
		end
		if not bHasSelf then
			warn("target");
			return;
		end
	end
	local tEntries = buildEntries(rSource, node, tRows);
	if not tEntries then
		return;
	end
	local bSecret = isPrivate(rSource, msg.sSecret == "1", tTargets);
	local sCasterID = tUse.tGurpsCombatants[tUse.sSourceCT];
	for _,entry in ipairs(tEntries) do
		entry.sGurpsCaster = sCasterID;
		entry.tGurpsCombatants = tUse.tGurpsCombatants;
		if bSecret then
			entry.rGurpsRoll.bSecret = true;
		end
	end
	ActionsPerformManager.performActionQueue(rSource, tTargets, tEntries);
end

function getQueuedRoll(rSource, tTargets, rRoll, sTargeting)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue.tSet[1];
	local sSource = ActorManager.getCreatureNodeName(rSource);
	-- Queued uses from a deleted NPC must not run on a reused CT path.
	if isDeletedCaster(tEntry, rSource, sSource) then
		return;
	end
	-- For SELF TO TARGETS, Core supplies only the filters in tTargets.
	-- Check the bearer separately and let Core skip just this step.
	local bSelf = sTargeting == "totargets" or sTargeting == "self";
	if bSelf and not tEntry.sGurpsCaster then
		return;
	end
	-- Checks can start outside the tracker. Once tracked, they belong to
	-- that same combatant for the rest of the sequence.
	if (bSelf or sTargeting == "none") and not AbilitySequenceGURPS4e.matchesRecipient(rSource, tEntry.sGurpsCaster) then
		return;
	end
	tQueue.bGurpsSecret = isPrivate(rSource, tQueue.bGurpsSecret or rRoll.bSecret, tQueue.tTargets);
	if tQueue.bGurpsSecret then
		rRoll.bSecret = true;
	end
	if sTargeting == "none" then
		ActionsManagerGURPS4e.prepareRollTarget(rRoll);
		if DisabledRollManagerGURPS4e.isRollDisabled(rSource, rRoll) then
			DisabledRollManagerGURPS4e.outputNotice(rSource, nil, rRoll, ActionsManagerGURPS4e.isRollSecret(rRoll));
			return;
		end
		_tActiveSources[sSource] = rSource;
		return rRoll;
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
	if #tTargets == 0 then
		return;
	end
	_tActiveSources[sSource] = rSource;
	if sTargeting == "totargets" then
		rRoll.sTargets = table.concat(getTargetPaths(tTargets), "|");
	end
	return rRoll;
end
