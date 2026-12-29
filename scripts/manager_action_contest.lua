--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

MODE_HOLD = "hold";

local _tPending = {};
local _tUserModes = {};
local HOST_QUEUE = "gurps_pendingcontestrolls";
local USER_MODE = "gurpscontestuser";

local function sourceKind(rSource)
	if ActorManager.isPC(rSource) then
		return "pc";
	elseif ActorManager.isRecordType(rSource, "npc") then
		return "npc";
	end
end

function inScope(sKind)
	local sScope = OptionsManager.getOption("AUTOCONTESTRES");
	return sScope == "all" or ((sKind == "pc" or sKind == "npc") and sScope == sKind);
end

function isEnabled(rSource)
	return ActionContest.inScope(sourceKind(rSource));
end

local function rollMode(sValue)
	return (sValue == "on" or sValue == "prompt") and sValue or "off";
end

local function stopMatching(fn)
	for _,sId in ipairs(RequestManager.matchingKeys(_tPending, fn)) do
		ActionContest.stop(sId);
	end
end

local function closeHostRow(t)
	DB.deleteNode(t.sHostPath);
	t.sHostPath = nil;
end

function handleUserMode(msg)
	if not Session.IsHost or (msg.sUser or "") == "" then
		return;
	end
	local sMode = rollMode(msg.sRollMode);
	_tUserModes[msg.sUser] = sMode;
	local function isOutdated(t)
		return t.sOwner == msg.sUser and t.sRollMode ~= sMode;
	end
	if sMode == "off" then
		ActionContest.holdMatching(isOutdated);
	else
		stopMatching(isOutdated);
	end
end

function sendUserMode()
	local sMode = rollMode(OptionsManager.getOption("PROMPTCONTEST"));
	Comm.deliverOOBMessage({ type = USER_MODE, sUser = Session.UserName, sRollMode = sMode }, "");
	ContestPromptManager.dismissMatching(function(t)
		return t.sRollMode ~= ActionContest.MODE_HOLD and t.sRollMode ~= sMode;
	end);
end

function onInit()
	OOBManager.registerOOBMsgHandler(ContestPromptManager.REPLY, ActionContest.handleReply);
	if Session.IsHost then
		OOBManager.registerOOBMsgHandler(USER_MODE, ActionContest.handleUserMode);
		Comm.registerSlashHandler("contest", ActionContest.takeOver);
	end
end

function onTabletopInit()
	if Session.IsHost then
		RequestManager.onPlayerLeft(ActionContest.onPlayerLeft);
		User.addEventHandler("onIdentityActivation", ActionContest.onIdentityActivation);
		OptionsManager.registerCallback("AUTOCONTESTRES", function()
			stopMatching(function(t) return not ActionContest.inScope(t.sSourceKind); end);
		end);
		OptionsManager.registerCallback("PROMPTCONTEST", function()
			if OptionsManager.getOption("PROMPTCONTEST") ~= "prompt" then
				stopMatching(function(t) return t.sHostPath and t.sRollMode ~= ActionContest.MODE_HOLD; end);
			end
		end);
	else
		OptionsManager.registerCallback("PROMPTCONTEST", ActionContest.sendUserMode);
		OptionsManager.registerCallback("AUTOCONTESTRES", function()
			ContestPromptManager.dismissMatching(function(t) return not ActionContest.inScope(t.sSourceKind); end);
		end);
		ActionContest.sendUserMode();
	end
end

-- The only way a request leaves the waiting list. fn settles it, throws it or offers it again.
-- A request that isn't waiting afterwards has ended. Its contest hears that once, with whatever fn returns.
local function proceed(sId, fn, ...)
	local t = RequestManager.take(_tPending, sId);
	if not t then
		return;
	end
	local sUser = t.sOwner or t.sSheetUser;
	if sUser then
		Comm.deliverOOBMessage({ type = PromptManager.WITHDRAW, sId = sId }, sUser);
	end
	if t.sHostPath then
		closeHostRow(t);
	end
	local bOK, vActor, tAction, tTargets = pcall(fn, t, ...);
	local sWaiting = RequestManager.matchingKeys(_tPending, function(v) return v == t; end)[1];
	if sWaiting and not bOK and not t.sOwner and not t.sHostPath then
		-- Its dice were never thrown
		_tPending[sWaiting], sWaiting = nil, nil;
	end
	local fnEnd = not sWaiting and t.fnEnd;
	if fnEnd then
		t.fnEnd = nil;
		ActionsManagerGURPS4e.discardRollUses(t.rRoll and t.rRoll.sGurpsEffectUse);
		fnEnd(bOK and vActor or nil, tAction, tTargets);
	end
	if not bOK then
		error(vActor, 0);
	end
end

function cancel(sId, nOffer)
	if not Session.IsHost then
		ContestPromptManager.cancel(sId, nOffer);
		return;
	end
	proceed(sId, function() end);
end

function onCombatantDeleted(sPath)
	for _,sId in ipairs(RequestManager.matchingKeys(_tPending, function(t) return t.sOpponentCT == sPath or t.sRollerCT == sPath; end)) do
		ActionContest.cancel(sId);
	end
	DB.deleteNode(DB.getPath(HOST_QUEUE, sPath));
end

function isRolling(sId, nOffer)
	if not Session.IsHost then
		return ContestPromptManager.isRolling(sId, nOffer);
	end
	local t = _tPending[sId];
	return t and not t.sOwner and not t.sHostPath;
end

local function throwAsHost(t, rTarget)
	local sId = RequestManager.nextId();
	t.sOwner = nil;
	t.rRoll.sGurpsContest = sId;
	t.rRoll.bGurpsPlayerDice = nil;
	ActionsManagerGURPS4e.markHiddenGMDice(t.rRoll);
	_tPending[sId] = t;
	ActionsManager.roll(rTarget, {}, UtilityManager.copyDeep(t.rRoll), true);
end

function getHostList(nodeCT)
	return RequestManager.getHostList(HOST_QUEUE, nodeCT, _tPending);
end

local function getModeTag(t)
	return string.format("[%s]", ContestManager.getModeLabel(t.sMode):upper());
end

local function getCheckText(t)
	if ContestPromptManager.isFixedNumber(t.sAbility, t.sCheck) then
		return string.format(Interface.getString("gurps_action_contest_request_fixed"), t.nTarget);
	end
	return t.sCheck;
end

local function remind(t, rSource, rTarget, sUser)
	local sFormat = Interface.getString("gurps_action_contest_request_" .. (ContestManager.isResistance(t.sMode) and "resist" or "oppose"));
	local sRoll = getCheckText(t);
	local sSource = ActorManager.resolveDisplayName(rSource);
	local sAction = t.sAction ~= "" and string.format("%s: %s", sSource, t.sAction) or sSource;
	ActionInjury.deliverRequest(rTarget, AttackResultChat.getSender(rSource, rTarget), getModeTag(t),
		string.format(sFormat, sRoll, sAction), t.rRoll.bSecret or not sUser, sUser, string.format(sFormat, sRoll, sSource));
end

local function announceEnd(t)
	-- The caster doesn't have to be in the tracker
	local rSource, rTarget = ActorManager.resolveActor(t.sOpponentCT) or t.rOpponent, ActorManager.resolveActor(t.sRollerCT);
	local bPrivate = t.rRoll.bSecret or CombatManager.isCTHidden(t.sOpponentCT);
	local sUser = not bPrivate and RequestManager.getActiveOwner(rTarget);
	ActionInjury.deliverRequest(rTarget, AttackResultChat.getSender(rSource, rTarget), getModeTag(t),
		Interface.getString("gurps_action_contest_ended"), not sUser, sUser);
end

-- Cancels a contest that nobody will roll for, and says so
function stop(sId)
	proceed(sId, function(t)
		RollPresentationManager.present("contest end", announceEnd, t);
	end);
end

local function queueHost(t, rSource, rTarget, sUser)
	local sId = "contest-" .. RequestManager.nextId();
	t.sHostPath = DB.getPath(HOST_QUEUE, t.sRollerCT, sId);
	_tPending[t.sHostPath] = t;
	RequestManager.addHostRow(HOST_QUEUE, t.sRollerCT, sId, "sub_contestrolls", {
		typelabel = ContestManager.getModeLabel(t.sMode), checklabel = t.sCheck, score = t.nTarget,
		actors = string.format(Interface.getString("gurps_action_contest_prompt"),
			ActorManager.resolveDisplayName(rTarget), ActorManager.resolveDisplayName(rSource)),
	});
	RollPresentationManager.present("contest request", remind, t, rSource, rTarget, sUser);
end

local function showNotice(sKey, ...)
	ChatManager.SystemMessage(string.format(Interface.getString(sKey), ...));
end

local function offerRoll(sId, t, rSource, sUser)
	t.sRollerID = AbilitySequenceManager.getCombatantId(t.sRollerCT);
	t.rRoll.bGurpsPlayerDice = true;
	Comm.deliverOOBMessage({
		type = ContestPromptManager.PROMPT, sId = sId, sUser = sUser, sMode = t.sMode, sOffer = t.sOffer,
		sRollMode = t.sRollMode, sSourceKind = t.sSourceKind,
		sRoller = t.sRoller, sRollerCT = t.sRollerCT, sRollerID = t.sRollerID,
		sOpponent = ActorManager.resolveDisplayName(rSource), sCheck = t.rRoll.sTargetDesc, sScore = tostring(t.nTarget),
		sAbility = t.sAbility,
	}, sUser);
end

local function promptOwner(t, rSource, rTarget)
	local sId = RequestManager.nextId();
	_tPending[sId] = t;
	offerRoll(sId, t, rSource, t.sOwner);
	if t.sRollMode == "prompt" then
		RollPresentationManager.present("contest request", showNotice, "gurps_action_contest_wait",
			t.sOwner, t.rRoll.sTargetDesc, ActorManager.resolveDisplayName(rTarget));
	end
end

local function offerToSheet(t, rSource, sUser)
	t.sSheetUser, t.sOffer = sUser, RequestManager.nextId();
	offerRoll(t.sHostPath, t, rSource, sUser);
end

local function holdForGM(t, rSource, rTarget)
	local sUser = t.sOwner;
	t.sOwner, t.bTransferred = nil, true;
	queueHost(t, rSource, rTarget, sUser);
	if not t.rRoll.bSecret then
		offerToSheet(t, rSource, sUser);
	end
end

local function offerHeldAgain(sRoller, sUser)
	local tPaths = RequestManager.matchingKeys(_tPending, function(t)
		return t.sHostPath and t.sRollMode == ActionContest.MODE_HOLD and t.sRoller == sRoller and not t.rRoll.bSecret
			and (not t.sOffer or t.sSheetUser ~= sUser);
	end);
	table.sort(tPaths);
	for _,sPath in ipairs(tPaths) do
		local t = _tPending[sPath];
		local rSource, _, tTargets, bPrivate = t.fnValidate(t.sAbility, t.rRoll.bSecret);
		if rSource and not bPrivate and RequestManager.getActiveOwner(tTargets[1]) == sUser then
			offerToSheet(t, rSource, sUser);
		end
	end
end

local function answerRow(t, bRoll, bSecret)
	t.rRoll.bSecret = t.rRoll.bSecret or bSecret or Input.isControlPressed();
	if not bRoll or (t.sRollMode ~= ActionContest.MODE_HOLD and OptionsManager.getOption("PROMPTCONTEST") ~= "prompt") then
		return;
	end
	t.sSheetUser = nil;
	local rActor, _, tTargets, bPrivate = t.fnValidate(t.sAbility, t.rRoll.bSecret);
	if not rActor then
		return;
	end
	t.rRoll.bSecret = bPrivate;
	local sOwner = not t.bTransferred and not bPrivate and RequestManager.getActiveOwner(tTargets[1]);
	local sOwnerMode = sOwner and _tUserModes[sOwner] or "off";
	if sOwnerMode ~= "off" then
		t.sOwner, t.sRollMode = sOwner, sOwnerMode;
		promptOwner(t, rActor, tTargets[1]);
	else
		throwAsHost(t, tTargets[1]);
	end
end

function answerHost(sPath, bRoll, bSecret)
	local t = Session.IsHost and _tPending[sPath];
	if t and t.sHostPath == sPath then
		proceed(sPath, answerRow, bRoll, bSecret);
	end
end

function answerFromSheet(rActor, rRoll)
	if not Session.IsHost then
		return ContestPromptManager.answerFromSheet(rActor, rRoll);
	end
	local sCreature = ActorManager.getCreatureNodeName(rActor);
	local tPaths = RequestManager.matchingKeys(_tPending, function(t)
		return t.sHostPath and t.sRoller == sCreature and ContestPromptManager.matchesCheck(t.sAbility, t.sCheck, rRoll);
	end);
	table.sort(tPaths);
	if not tPaths[1] then
		return false;
	end
	ActionContest.answerHost(tPaths[1], true, rRoll.bSecret);
	return true;
end

function handleDrop(sPath, draginfo)
	local t = Session.IsHost and _tPending[sPath];
	local rSource, rDropped = ActionsManagerGURPS4e.getDroppedCheck(draginfo);
	if not t or not rSource or ActorManager.getCreatureNodeName(rSource) ~= t.sRoller then
		return;
	end
	if ContestPromptManager.matchesCheck(t.sAbility, t.sCheck, rDropped) then
		ActionContest.answerHost(sPath, true, rDropped.bSecret);
	else
		showNotice("ct_prompt_wrong_check", t.sCheck, rDropped.sTargetDesc);
	end
	return true;
end

local function routeHost(t, rSource, rTarget)
	if t.sRollMode == ActionContest.MODE_HOLD then
		holdForGM(t, rSource, rTarget);
		return;
	end
	t.sOwner = nil;
	if t.sRollMode == "on" then
		if t.bTransferred then
			RollPresentationManager.present("contest takeover", showNotice, "gurps_action_contest_takeover",
				t.rRoll.sTargetDesc, ActorManager.resolveDisplayName(rTarget));
		end
		throwAsHost(t, rTarget);
	elseif t.sRollMode == "prompt" then
		queueHost(t, rSource, rTarget);
	else
		RollPresentationManager.present("contest end", announceEnd, t);
	end
end

local function requestRoll(t, rRoller, rOther, rRoll)
	t.rOpponent, t.sOpponentCT = rOther, ActorManager.getCTNodeName(rOther);
	t.sRollerCT = ActorManager.getCTNodeName(rRoller);
	t.sRoller = ActorManager.getCreatureNodeName(rRoller);
	t.rRoll = rRoll;
	t.nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + rRoll.nMod;
	if t.sOwner and t.sRollMode ~= ActionContest.MODE_HOLD then
		promptOwner(t, rOther, rRoller);
	else
		routeHost(t, rOther, rRoller);
	end
end

local function outputOpposingRoll(rTarget, rRoll, bPrivate)
	local rMessage = ActionsManagerGURPS4e.createSuccessMessage(rTarget, nil, rRoll, rRoll.sTargetDesc);
	rMessage.icon = "action_contest";
	rMessage.secret = bPrivate or rMessage.secret;
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

-- Returns the caster, the action and the targets of a contest that still counts
local function finish(t, rRoll, nTotal)
	local bPrivateRoll = rRoll and ActionsManagerGURPS4e.isPrivateCombatRoll(rRoll);
	local rActor, tAction, tTargets, bPrivate = t.fnValidate(t.sAbility, bPrivateRoll);
	if not rActor then
		return;
	end
	local tContext = t.tContext;
	if t.sAction == "" then
		t.sAction = Interface.getString("gurps_action_roll");
	end
	if rRoll then
		RollPresentationManager.present("opposing roll", outputOpposingRoll, tTargets[1], rRoll, bPrivate);
		ActionsManagerGURPS4e.commitRollUses(t.rRoll);
	end
	local tCheck = rRoll and ActionsManagerGURPS4e.getRollResult(nTotal, t.nTarget, true);
	ContestManager.resolve(tContext, t.sMode, tCheck);
	RollPresentationManager.present("contest result", ActionContest.report, rActor, tTargets[1], t, bPrivate);
	return rActor, tAction, tTargets;
end

local function setRegularScores(t, rRoll)
	local tContext = t.tContext;
	local _, nScore = ActionsManagerGURPS4e.getCheckValues(rRoll);
	tContext.nOriginalDefense = nil;
	ContestManager.prepareRegular(tContext, nScore);
	if tContext.nOriginalDefense then
		rRoll.nTarget, rRoll.nMod, rRoll.sTargetWork = tContext.nDefense, 0, nil;
	end
end

local function addReplyModifier(t, nMod)
	local rRoll = t.rRoll;
	if t.tContext.nOriginalDefense then
		rRoll.nTarget = t.tContext.nOriginalDefense;
	end
	rRoll.nMod = rRoll.nMod + nMod;
	if t.nCap then
		local _, nScore = ActionsManagerGURPS4e.getCheckValues(rRoll);
		ActionsManagerGURPS4e.replaceOpeningCap(t.tContext, math.max(t.nCap, nScore));
	end
	if t.sMode == "regular" then
		setRegularScores(t, rRoll);
	end
	t.nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + rRoll.nMod;
end

local function prepareResponse(t, rSource, rTarget, rRoll)
	ActionsManager.applyModifiers(rTarget, rSource, rRoll, true);
	t.sAbility = rRoll.sAbilityNode;
	t.sCheck = rRoll.sTargetDesc;
	if t.sMode == "regular" then
		setRegularScores(t, rRoll);
	end
	requestRoll(t, rTarget, rSource, rRoll);
end

local function openRequest(t, rSource, rTarget, nodeStep, bPrivate)
	if ContestManager.isResistance(t.sMode) and not t.tContext.tOpening.bSuccess then
		local sName = AbilityActionManager.getText(nodeStep);
		t.sCheck = DB.getValue(nodeStep, "contestkind", "") == "skill" and sName or EffectQueryManagerGURPS4e.getAttributeTag(sName) or sName;
		return finish(t);
	end
	t.sSourceKind = sourceKind(rSource);
	t.sOwner = not bPrivate and RequestManager.getActiveOwner(rTarget) or nil;
	if t.sOwner then
		t.sRollMode = _tUserModes[t.sOwner] or "off";
		if t.sRollMode == "off" then
			t.sRollMode = ActionContest.MODE_HOLD;
		end
	else
		t.sRollMode = rollMode(OptionsManager.getOption("PROMPTCONTEST"));
	end
	if t.sRollMode == "off" then
		return;
	end
	local rRoll = AbilityActionManager.getOpposingCheck(rTarget, nodeStep);
	if not rRoll then
		RollPresentationManager.present("contest check", showNotice, "gurps_action_contest_missing",
			ActorManager.resolveDisplayName(rTarget));
		return;
	end
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	if DisabledRollManager.isRollDisabled(rTarget, rRoll, rSource) then
		DisabledRollManager.outputNotice(rTarget, rSource, rRoll,
			bPrivate or (not t.sOwner and ActionsManagerGURPS4e.isRollSecret(rRoll)));
		return;
	end
	rRoll.bSecret = bPrivate;
	ActionsManagerGURPS4e.withLockedModifiers(prepareResponse, t, rSource, rTarget, rRoll);
end

-- Calls fnEnd once when the contest ends: with the caster, the action and the targets, or with nothing if it has no result
function start(rSource, rTarget, nodeStep, tContext, bPrivate, fnValidate, fnEnd, sAction)
	local sId = RequestManager.nextId();
	_tPending[sId] = { sMode = ContestManager.getOptions(nodeStep), tContext = tContext, fnValidate = fnValidate, fnEnd = fnEnd,
		sAction = sAction, nCap = ContestManager.getCap(nodeStep) };
	proceed(sId, openRequest, rSource, rTarget, nodeStep, bPrivate);
end

function onResult(rActor, rRoll)
	if not Session.IsHost then
		ContestPromptManager.onResult(rActor, rRoll);
		return;
	end
	local tRequest = _tPending[rRoll.sGurpsContest];
	if not tRequest or tRequest.sOwner or tRequest.sHostPath or rRoll.bPreview or rRoll.bTower then
		return;
	end
	local nTotal, nTarget = ActionsManagerGURPS4e.getCheckValues(rRoll);
	if not rActor or ActorManager.getCreatureNodeName(rActor) ~= tRequest.sRoller
			or ActorManager.getCTNodeName(rActor) ~= tRequest.sRollerCT or nTarget ~= tRequest.nTarget then
		-- These dice were thrown once, so the contest can't end any other way
		ActionContest.stop(rRoll.sGurpsContest);
		return;
	end
	if nTotal < 3 or nTotal > 18 or nTotal % 1 ~= 0 then
		ChatManager.SystemMessage(Interface.getString("gurps_action_contest_invaliddice"));
		proceed(rRoll.sGurpsContest, throwAsHost, rActor);
		return;
	end
	proceed(rRoll.sGurpsContest, finish, rRoll, nTotal);
end

local function transfer(t, sMode)
	local rActor, _, tTargets, bPrivate = t.fnValidate(t.sAbility, t.rRoll.bSecret);
	local rTarget = rActor and tTargets[1];
	if rTarget and ActorManager.getCreatureNodeName(rTarget) == t.sRoller then
		t.rRoll.bSecret = bPrivate;
		t.bTransferred = true;
		t.sRollMode = sMode or rollMode(OptionsManager.getOption("PROMPTCONTEST"));
		routeHost(t, rActor, rTarget);
	end
end

local function takeOverRequest(sId, sMode)
	if _tPending[sId] and _tPending[sId].sOwner then
		proceed(sId, transfer, sMode);
	end
end

function holdMatching(fn)
	local tIds = RequestManager.matchingKeys(_tPending, fn);
	table.sort(tIds);
	for _,sId in ipairs(tIds) do
		takeOverRequest(sId, ActionContest.MODE_HOLD);
	end
end

local function acceptReply(t, sId, nMod)
	if nMod ~= 0 then
		addReplyModifier(t, nMod);
	end
	local nTotal = 0;
	for _,tDie in ipairs(t.rRoll.aDice) do
		nTotal = nTotal + tDie.value;
	end
	t.rRoll.sGurpsContest = sId;
	t.rRoll.nTotal = nTotal + t.rRoll.nMod;
	return finish(t, t.rRoll, nTotal);
end

function handleReply(msg)
	local t = Session.IsHost and _tPending[msg.sId or ""];
	local sUser = t and (t.sOwner or t.sSheetUser);
	if not sUser or msg.sUser ~= sUser or msg.sRoller ~= t.sRoller or t.sOffer == false or msg.sOffer ~= t.sOffer
			or msg.sRollerCT ~= t.sRollerCT or msg.sRollerID ~= t.sRollerID then
		return;
	end
	local rTarget = ActorManager.resolveActor(t.sRollerCT);
	if not rTarget or ActorManager.getCreatureNodeName(rTarget) ~= t.sRoller
			or not AbilitySequenceManager.matchesRecipient(rTarget, t.sRollerID) then
		ActionContest.cancel(msg.sId);
		return;
	end
	if msg.sDecline == "1" then
		ActionContest.stop(msg.sId);
		return;
	end
	if RequestManager.getActiveOwner(rTarget) ~= sUser or msg.sPass == "1" then
		takeOverRequest(msg.sId);
		return;
	end
	if type(msg.sDice) ~= "string" or not msg.sDice:match("^[1-6][1-6][1-6]$") then
		return;
	end
	local nMod = ContestPromptManager.isFixedNumber(t.sAbility, t.sCheck) and tonumber(msg.sMod) or 0;
	if nMod % 1 ~= 0 then
		return;
	end
	for i = 1, 3 do
		local n = tonumber(msg.sDice:sub(i, i));
		t.rRoll.aDice[i] = { type = "d6", result = n, value = n };
	end
	-- The player's prompt closed with the reply
	t.sOwner, t.sSheetUser = nil, nil;
	proceed(msg.sId, acceptReply, msg.sId, nMod);
end

function takeOver()
	local tIds = RequestManager.matchingKeys(_tPending, function(t) return t.sOwner; end);
	table.sort(tIds);
	if tIds[1] then
		takeOverRequest(tIds[1], "on");
	else
		ChatManager.SystemMessage(Interface.getString("gurps_action_contest_empty"));
	end
end

function onPlayerLeft(fnOwned, sUser, sCharacter)
	for _,t in pairs(_tPending) do
		if fnOwned(t.sSheetUser, t.sRoller) then
			t.sOffer = false;
		end
	end
	if not sCharacter then
		_tUserModes[sUser] = nil;
	end
	for _,sId in ipairs(RequestManager.matchingKeys(_tPending, function(t) return fnOwned(t.sOwner, t.sRoller); end)) do
		takeOverRequest(sId);
	end
end

function onIdentityActivation(sIdentity, sUser, bActivated)
	if bActivated then
		offerHeldAgain("charsheet." .. sIdentity, sUser);
	end
end

local function getOutcomeText(sMode, tContext)
	local bResisted = tContext.tOpposing and ContestManager.isResistance(sMode) and tContext.sOutcome == "failure";
	local sResult = Interface.getString("gurps_action_contest_" .. (bResisted and "resisted" or tContext.sOutcome));
	if not tContext.tOpposing then
		return string.format(Interface.getString("gurps_action_contest_no_roll"), sResult);
	elseif tContext.nDifference and tContext.nDifference ~= 0 then
		return string.format(Interface.getString("gurps_action_contest_by"), sResult, math.abs(tContext.nDifference));
	elseif bResisted then
		return string.format(Interface.getString("gurps_action_contest_tied"), sResult);
	end
	return sResult;
end

local function getFriendlySummary(rSource, rTarget, t)
	local sOutcome, bOpposed, bResistance = t.tContext.sOutcome, t.tContext.tOpposing ~= nil, ContestManager.isResistance(t.sMode);
	local rOpponent, sRoll = rTarget, t.sAction;
	if ActorManager.isFaction(rTarget, "friend") then
		if not bOpposed then
			return;
		end
		rOpponent, sRoll = rSource, getCheckText(t);
		if sOutcome == "failure" then
			sOutcome = bResistance and "resisted" or "success";
		elseif sOutcome == "success" then
			sOutcome = "failure";
		end
	elseif bOpposed and bResistance and sOutcome == "failure" then
		sOutcome = "resisted";
	end
	return string.format("%s\n%s vs %s\n%s", getModeTag(t), sRoll, ActorManager.resolveDisplayName(rOpponent),
		Interface.getString("gurps_action_contest_" .. sOutcome));
end

function report(rSource, rTarget, t, bPrivate)
	local tContext = t.tContext;
	local tLines = {
		getModeTag(t),
		string.format("%s vs %s", t.sAction, t.sCheck),
		getOutcomeText(t.sMode, tContext),
	};
	if tContext.bReportCap then
		table.insert(tLines, string.format(Interface.getString("gurps_action_contest_capped"), tContext.nUncapped, tContext.tOpening.nTarget));
	end
	if tContext.nOriginalDefense then
		table.insert(tLines, string.format(Interface.getString("gurps_action_contest_scores"),
			tContext.tOpening.nTarget, tContext.nOriginalDefense, tContext.tActing.nTarget, tContext.nDefense));
	end
	local bPublic = not bPrivate and ActionsManager.getShowResultToPlayer(rSource, rTarget);
	local sPlayerText = not bPrivate and ActionsManagerGURPS4e.isMixedFriendlyResult(rSource, rTarget)
		and getFriendlySummary(rSource, rTarget, t);
	ActionsManagerGURPS4e.outputResultSummary(AttackResultChat.getSender(rSource, rTarget), table.concat(tLines, "\n"), bPublic, sPlayerText);
end
