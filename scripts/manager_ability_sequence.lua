--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local BEGIN = "gurpssequencebegin";
local RESULT = "gurpssequence";
local _tUses = {};
local _tWaitingForEffects = {};
local _tActiveSources = {};
local COMBATANT_ID = "gurpscombatantid";
local _tCombatants = {};

function onInit()
	if Session.IsHost then
		CombatManager.setCustomDeleteCombatantHandler(AbilitySequenceManager.onCombatantDeleted);
		CombatManager.setCustomPostDeleteCombatantHandler(AbilitySequenceManager.onPostCombatantDeleted);
	end
	OOBManager.registerOOBMsgHandler(BEGIN, AbilitySequenceManager.handleBegin);
	OOBManager.registerOOBMsgHandler(RESULT, AbilitySequenceManager.handleResult);
	GameManager.addEventFunction("onEffectDelayedUpdateComplete", AbilitySequenceManager.onEffectsReady);

	for _,sType in ipairs({ "ability", "heal", "damage", "effect" }) do
		ActionsManagerGURPS4e.addPostResolveHandler(sType, AbilitySequenceManager.onStepResolved);
	end

	local fnGetRoll = GameManager.getFunction("onActionGetRoll");
	GameManager.setFunction("onActionGetRoll", function(rSource, tTargets, tEntry)
		if tEntry and tEntry.rGurpsRoll then
			return AbilitySequenceManager.getQueuedRoll(rSource, tTargets, tEntry.rGurpsRoll, tEntry.sTargeting);
		end
		if fnGetRoll then
			return fnGetRoll(rSource, tTargets, tEntry);
		end
	end);
end

function onStepResolved(rSource, rTarget, rRoll)
	if rRoll.sType == "ability" and rSource and rRoll.sGurpsUse and not rRoll.bPreview then
		AbilitySequenceManager.onCheck(rSource, rRoll);
	elseif Session.IsHost and rRoll.sGurpsStep then
		AbilitySequenceManager.completeStep(rSource, rTarget, rRoll.sGurpsStep);
	end
end

local function onCombatantAdded(_, nodeCT)
	local sId = "ct" .. RequestManager.nextId();
	_tCombatants[DB.getPath(nodeCT)] = sId;
	DB.setValue(nodeCT, COMBATANT_ID, "string", sId);
end

local function onCombatantIdChanged(nodeId)
	local nodeCT = DB.getParent(nodeId);
	local sId = _tCombatants[DB.getPath(nodeCT)];
	if sId and DB.getValue(nodeCT, COMBATANT_ID, "") ~= sId then
		DB.setValue(nodeCT, COMBATANT_ID, "string", sId);
	end
end

function getCombatantId(sPath)
	if sPath == "" then
		return "-";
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
	if not sRecipient then
		return true;
	end
	return rTarget and ActorManager.getCTNode(rTarget)
		and _tCombatants[ActorManager.getCTNodeName(rTarget)] == sRecipient;
end

local function isRemoved(tEntry, rTarget)
	local sPath = ActorManager.getCTNodeName(rTarget);
	local sRecipient = tEntry.tGurpsCombatants[sPath];
	return not sRecipient or not AbilitySequenceManager.matchesRecipient(rTarget, sRecipient);
end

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

function acceptResult(rSource, rTarget, rRoll)
	if not rRoll.sGurpsStep then
		return true;
	end
	local tEntry = AbilitySequenceManager.getCurrentStep(rSource, rRoll.sGurpsStep);
	if not tEntry or not rTarget or not tEntry.tRecipients then
		return false;
	end
	local sActor = ActorManager.getCreatureNodeName(rTarget);
	local sRecipient = tEntry.tRecipients[sActor];
	if not sRecipient or tEntry.tCompleted[sActor] or not AbilitySequenceManager.matchesRecipient(rTarget, sRecipient) then
		return false;
	end
	if rRoll.sType == "effect" and (rRoll.sTargets or "") ~= "" then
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

local function getEffectRoll(rRoll)
	-- Core prefixes tower chat with a localized tag. Its effect decoder expects
	-- the effect tag at the start of the description, even for secret rolls.
	if rRoll.bTower and rRoll.bGurpsTowerSelf then
		local sPrefix = "[" .. Interface.getString("dicetower_tag") .. "] ";
		if (rRoll.sDesc or ""):sub(1, #sPrefix) == sPrefix then
			local rEffectRoll = UtilityManager.copyDeep(rRoll);
			rEffectRoll.sDesc = rRoll.sDesc:sub(#sPrefix + 1);
			return rEffectRoll;
		end
	end
	return rRoll;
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

	local fnEffect = ActionsManager.getResultHandler("effect");
	if Session.IsHost and fnEffect then
		ActionsManager.registerResultHandler("effect", function(rSource, rTarget, rRoll)
			rTarget = ActionsManagerGURPS4e.getTowerTarget(rSource, rTarget, rRoll);
			if AbilitySequenceManager.acceptResult(rSource, rTarget, rRoll) then
				return fnEffect(rSource, rTarget, getEffectRoll(rRoll));
			end
		end);
	end
end

local function advanceQueue(rSource, bCancel)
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
	if not Session.IsHost or not AbilitySequenceManager.getCurrentStep(rSource, sStep) then
		return;
	end
	_tWaitingForEffects[sStep] = nil;
	advanceQueue(rSource, true);
end

function cancelManualStep(rSource, sStep)
	cancelUse(rSource, sStep);
end

function holdLinkedCheck(rSource, tRolls, fnResume)
	local sStep = tRolls[1].sGurpsStep;
	local function cancel()
		cancelUse(rSource, sStep);
	end
	return ConsciousnessManager.holdIfRequired(rSource, tRolls, function()
		local tEntry = AbilitySequenceManager.getCurrentStep(rSource, sStep);
		if tEntry and AbilitySequenceManager.matchesRecipient(rSource, tEntry.sGurpsCaster) then
			fnResume();
		else
			cancel();
		end
	end, cancel);
end

function setStepTargets(rSource, rRoll, tGroups)
	local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
	local tEntry = tQueue.tSet[1];
	if tEntry.sTargeting == "none" and #tGroups > 0 then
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
		_tWaitingForEffects[rRoll.sGurpsStep] = rSource;
		return false;
	end
	return true;
end

function completeStep(rSource, rTarget, sStep)
	local tEntry = AbilitySequenceManager.getCurrentStep(rSource, sStep);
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
	local tRetire, tCancel = {}, {};
	for sSource,rSource in pairs(_tActiveSources) do
		local tQueue = ActionsPerformManager.peekActorActionQueueData(rSource);
		local tEntry = tQueue and tQueue.tSet[1];
		if not tEntry or not tEntry.tGurpsCombatants then
			_tActiveSources[sSource] = nil;
		elseif isDeletedCaster(tEntry, rSource, sSource) then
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
		AbilitySequenceManager.completeStep(unpack(t));
	end
end

function onEffectsReady()
	if EffectManager.isDelayedUpdate() or not next(_tWaitingForEffects) then
		return;
	end
	local tWaiting = _tWaitingForEffects;
	_tWaitingForEffects = {};
	for sStep,rSource in pairs(tWaiting) do
		if AbilitySequenceManager.getCurrentStep(rSource, sStep) then
			advanceQueue(rSource);
		end
	end
end

local function warn(sKey)
	ChatManager.SystemMessage(Interface.getString("gurps_sequence_" .. sKey));
end

local function getCustomSource(sPath)
	local sRecord, sModule = sPath:match("^([^@]*)(.*)$");
	local sSource = sRecord:match("^(.+)%.combat%.actionlist%.[^.]+$") or AbilityActionManager.getSheetActionSource(sRecord);
	return sSource and (sSource .. sModule);
end

local function isCustom(node)
	return getCustomSource(DB.getPath(node)) ~= nil;
end

local function getRollSettings(step, rSource)
	-- Include the matched row so a pending roll cannot switch to a namesake.
	local sList, sRef, nFixed, sLookup = AbilityActionManager.getRollSelection(step, rSource);
	local sSettings = string.format("%q %q %s %s", sList, sRef, DB.getValue(step, "rollmod", 0), nFixed or 0);
	return sLookup and (sSettings .. " " .. sLookup) or sSettings;
end

local function getSettings(node, rSource)
	local tSettings = { "action" };
	local first = AbilityActionManager.getOpeningStep(node);
	if first then
		table.insert(tSettings, DB.getName(first));
		table.insert(tSettings, DB.getValue(first, "expression", ""));
		table.insert(tSettings, getRollSettings(first, rSource));
	end
	return table.concat(tSettings, "|");
end

local function getTargeting(rRoll, sRecipient)
	if rRoll.sType == "ability" then
		return "none";
	end
	if rRoll.sType == "effect" and rRoll.bSelfTarget then
		return rRoll.sTargets and "totargets" or "self";
	end
	if sRecipient == "self" then
		return "self";
	end
	return rRoll.sType == "effect" and "all" or "each";
end

local function matchesOutcome(sWhen, sOutcome)
	return sWhen == "" or sWhen == sOutcome;
end

function hasSequence(node)
	local nSteps = AbilityActionManager.getOpeningAbility(node) and 1 or 0;
	for _,step in ipairs(DB.getChildList(node, "gurpsactions")) do
		local sWhen = DB.getValue(step, "condition", "");
		if (matchesOutcome(sWhen, "success") or sWhen == "failure") and AbilityActionManager.isConfigured(step) then
			nSteps = nSteps + 1;
			if nSteps == 2 then
				return true;
			end
		end
	end
	return false;
end

local function getBranch(node, rSource, sOutcome, tNodes)
	local tRows, tSnapshot = {}, { string.format("%q", AbilityActionManager.getActionName(node)) };
	local bChildOpener = not AbilityActionManager.getOpeningAbility(node);
	for i,v in ipairs(tNodes or AbilityActionManager.getOrderedSteps(node)) do
		local sWhen = DB.getValue(v, "condition", "");
		local bOpening = bChildOpener and i == 1 and DB.getValue(v, "type", "") == "roll";
		if not bOpening and matchesOutcome(sWhen, sOutcome) and AbilityActionManager.isConfigured(v) then
			table.insert(tRows, v);
			table.insert(tSnapshot, string.format("%q %q %q %s %q %q %s %q %q %q %q", DB.getName(v), sWhen,
				DB.getValue(v, "name", ""), getRollSettings(v, rSource),
				DB.getValue(v, "type", ""), DB.getValue(v, "expression", ""), DB.getValue(v, "duration", 0),
				DB.getValue(v, "unit", ""), DB.getValue(v, "expiration", ""), DB.getValue(v, "initsource", ""),
				AbilityActionManager.getStepTarget(v, node)));
		end
	end
	return table.concat(tSnapshot, "\n"), tRows;
end

local function buildEntries(rSource, node, tRows)
	local tEntries = {};
	for _,v in ipairs(tRows) do
		local sRecipient = AbilityActionManager.getStepTarget(v, node);
		local tRolls = AbilityActionManager.getLinkedRolls(v, rSource, AbilityActionManager.getActionName(node));
		if #tRolls == 0 then
			warn("invalid");
			return;
		end
		for _,rRoll in ipairs(tRolls) do
			rRoll.sGurpsStep = "gurpslinked" .. RequestManager.nextId();
			table.insert(tEntries, { sType = rRoll.sGurpsStep, rGurpsRoll = rRoll, tCompleted = {},
				sTargeting = getTargeting(rRoll, sRecipient) });
		end
	end
	return tEntries;
end

local function getTargetMode(node)
	local first = AbilityActionManager.getOpeningAbility(node) or AbilityActionManager.getOpeningStep(node);
	local mode;
	for _,step in ipairs(DB.getChildList(node, "gurpsactions")) do
		local sWhen = DB.getValue(step, "condition", "");
		if DB.getValue(step, "type", "") ~= "roll"
				and AbilityActionManager.isConfigured(step) and
				(matchesOutcome(sWhen, "success") or (first and sWhen == "failure")) then
			local recipient = AbilityActionManager.getStepTarget(step, node);
			if mode and mode ~= recipient then
				return "mixed";
			end
			mode = recipient;
		end
	end
	return mode or "none";
end

function handleBegin(msg, bLocal)
	if not Session.IsHost or (msg.sUse or "") == "" then
		return;
	end
	local rSource = ActorManager.resolveActor(msg.sSource);
	if not rSource or (not bLocal and (not ActorManager.isPC(rSource)
			or not RequestManager.matchesOwner(rSource, msg.sUser))) then
		return;
	end
	local sKey = msg.sSource .. "|" .. msg.sUse;
	if _tUses[sKey] then
		return;
	end
	local sSourceCT = ActorManager.getCTNodeName(rSource);
	if not msg.sSourceID or msg.sSourceID ~= AbilitySequenceManager.getCombatantId(sSourceCT) then
		return;
	end
	local tPaths = StringManager.split(msg.sTargets or "", "|", true);
	local tIDs = StringManager.split(msg.sTargetIDs or "", "|", true);
	if getCustomSource(msg.sAbility or "") ~= msg.sSource then
		return;
	end
	local node = DB.findNode(msg.sAbility);
	if not node or #tIDs ~= #tPaths then
		return;
	end
	local mode = getTargetMode(node);
	if mode ~= msg.sTargetMode
			or (#tPaths == 0 and mode ~= "none" and mode ~= "mixed")
			or (mode == "self" and (#tPaths ~= 1 or tPaths[1] ~= sSourceCT))
			or (mode == "mixed" and sSourceCT == "") then
		return;
	end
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
	local tSteps = AbilityActionManager.getOrderedSteps(node);
	_tUses[sKey] = { tGurpsCombatants = tCombatants, sTargets = msg.sTargets, sAbility = msg.sAbility,
		sSourceCT = sSourceCT, sTargetMode = mode, sOwner = not bLocal and msg.sUser or nil,
		tBranches = {
			success = getBranch(node, rSource, "success", tSteps),
			failure = getBranch(node, rSource, "failure", tSteps),
		},
	};
end

local function getTargetPaths(tTargets)
	local tPaths = {};
	for i,rTarget in ipairs(tTargets) do
		tPaths[i] = ActorManager.getCTNodeName(rTarget);
	end
	return tPaths;
end

local function sendBegin(node, rSource, rRoll, mode, tPaths)
	local sSourceID = AbilitySequenceManager.getCombatantId(ActorManager.getCTNodeName(rSource));
	if not sSourceID then
		warn("sync");
		return;
	end
	local tTargetIDs = {};
	for i,sPath in ipairs(tPaths) do
		tTargetIDs[i] = AbilitySequenceManager.getCombatantId(sPath);
		if not tTargetIDs[i] then
			warn("sync");
			return;
		end
	end
	rRoll.sGurpsAction = DB.getPath(node);
	rRoll.sGurpsUse = (Session.UserName or "") .. "-" .. RequestManager.nextId();
	rRoll.sGurpsTargets = table.concat(tPaths, "|");
	local msg = { type = BEGIN, sSource = ActorManager.getCreatureNodeName(rSource), sUser = Session.UserName,
		sSourceID = sSourceID, sTargetMode = mode, sTargetIDs = table.concat(tTargetIDs, "|"),
		sUse = rRoll.sGurpsUse, sAbility = rRoll.sGurpsAction, sTargets = rRoll.sGurpsTargets };
	if Session.IsHost then
		AbilitySequenceManager.handleBegin(msg, true);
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
	rRoll.sGurpsSettings = getSettings(node, rSource);
	return sendBegin(node, rSource, rRoll, mode, tPaths);
end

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
	if node and AbilitySequenceManager.hasSequence(node) and (Session.IsHost or RequestManager.ownsPC(rSource)) then
		beginUse(node, rSource, rRoll, false, rTarget);
	end
end

function start(node)
	if not node or not isCustom(node) then
		return;
	end
	local rSource = ActorManagerGURPS4e.resolveActor(node);
	if not RequestManager.ownsPC(rSource) and not (Session.IsHost and rSource) then
		return;
	end
	local rRoll, bSkipCheck;
	local ability = AbilityActionManager.getOpeningAbility(node);
	if ability then
		rRoll = AbilityActionManager.getCheck(ability);
	else
		local first = AbilityActionManager.getOpeningStep(node);
		if first then
			rRoll = AbilityActionManager.getLinkedRolls(first, rSource, AbilityActionManager.getActionName(node))[1];
		else
			local _, tRows = getBranch(node, rSource, "success");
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
		AbilitySequenceManager.onCheck(rSource, rRoll, "success");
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
		sOutcome = sOutcome or (AbilitySequenceManager.succeeded(rRoll) and "success" or "failure"),
		sSecret = ActionsManagerGURPS4e.isRollSecret(rRoll) and "1" or "0",
	};
	if Session.IsHost then
		AbilitySequenceManager.handleResult(msg, true);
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
	local sSource = getCustomSource(msg.sAbility or "");
	if not sSource or sSource ~= msg.sSource then
		return;
	end
	local rSource = ActorManager.resolveActor(sSource);
	local node = DB.findNode(msg.sAbility);
	if not rSource or not node or ActorManager.getCreatureNodeName(rSource) ~= sSource then
		return;
	end
	if not bLocal and (not ActorManager.isPC(rSource) or not RequestManager.matchesOwner(rSource, msg.sUser)) then
		return;
	end
	local sKey = sSource .. "|" .. msg.sUse;
	local tUse = _tUses[sKey];
	if type(tUse) ~= "table" or tUse.sAbility ~= msg.sAbility or (not bLocal and tUse.sOwner ~= msg.sUser) then
		return;
	end
	_tUses[sKey] = true;
	local function validCaster()
		return (not tUse.sOwner or RequestManager.matchesOwner(rSource, tUse.sOwner))
			and (tUse.sSourceCT == "" or (ActorManager.getCTNodeName(rSource) == tUse.sSourceCT and not isRemoved(tUse, rSource)));
	end
	if getSettings(node, rSource) ~= msg.sSettings then
		warn("changed");
		return;
	end
	local sBranch, tRows = getBranch(node, rSource, msg.sOutcome);
	if tUse.tBranches[msg.sOutcome] ~= sBranch then
		warn("changed");
		return;
	end
	local bNoTargets = tUse.sTargets == "";
	if not validCaster() or msg.sTargets ~= tUse.sTargets then
		warn("target");
		return;
	end
	local tTargets = resolveTargets(tUse);
	if not bNoTargets and #tTargets == 0 then
		warn("target");
		return;
	end

	if bNoTargets and tUse.sTargetMode == "mixed" then
		local bHasSelf = false;
		for i = #tRows, 1, -1 do
			local step = tRows[i];
			if DB.getValue(step, "type", "") ~= "roll" then
				if AbilityActionManager.getStepTarget(step, node) == "self" then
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
	if isDeletedCaster(tEntry, rSource, sSource) then
		return;
	end
	local bSelf = sTargeting == "totargets" or sTargeting == "self";
	if bSelf and not tEntry.sGurpsCaster then
		return;
	end
	if (bSelf or sTargeting == "none") and not AbilitySequenceManager.matchesRecipient(rSource, tEntry.sGurpsCaster) then
		return;
	end
	tQueue.bGurpsSecret = isPrivate(rSource, tQueue.bGurpsSecret or rRoll.bSecret, tQueue.tTargets);
	if tQueue.bGurpsSecret then
		rRoll.bSecret = true;
	end
	if sTargeting == "none" then
		ActionsManagerGURPS4e.prepareRollTarget(rRoll);
		if DisabledRollManager.isRollDisabled(rSource, rRoll) then
			DisabledRollManager.outputNotice(rSource, nil, rRoll, ActionsManagerGURPS4e.isRollSecret(rRoll));
			return;
		end
		_tActiveSources[sSource] = rSource;
		return rRoll;
	end
	for i = #tTargets, 1, -1 do
		local rTarget = tTargets[i];
		if isRemoved(tEntry, rTarget) then
			table.remove(tTargets, i);
		elseif DisabledRollManager.isRollDisabled(rSource, rRoll, rTarget) then
			DisabledRollManager.outputNotice(rSource, rTarget, rRoll, ActionsManagerGURPS4e.isRollSecret(rRoll));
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
