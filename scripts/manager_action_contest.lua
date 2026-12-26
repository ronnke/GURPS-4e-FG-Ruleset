--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

MODE_HOLD = "hold";

local _tPending = {};
local _tUserModes = {};
local HOST_QUEUE = "gurps_pendingcontestrolls";
local USER_MODE = "gurpscontestuser";
local _nOrder = 0;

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

local function cancelMatching(fn)
	for _,sId in ipairs(RequestManager.matchingKeys(_tPending, fn)) do
		ActionContest.cancel(sId);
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
		cancelMatching(isOutdated);
	end
end

function sendUserMode()
	local sMode = rollMode(OptionsManager.getOption("PROMPTCONTEST"));
	Comm.deliverOOBMessage({ type = USER_MODE, sUser = Session.UserName, sRollMode = sMode }, "");
	ContestPromptManager.dismissMatching(function(t)
		return t.sRollMode and t.sRollMode ~= ActionContest.MODE_HOLD and t.sRollMode ~= sMode;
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
		User.addEventHandler("onLogin", ActionContest.onUserLogin);
		User.addEventHandler("onIdentityActivation", ActionContest.onIdentityActivation);
		OptionsManager.registerCallback("AUTOCONTESTRES", function()
			cancelMatching(function(t) return not ActionContest.inScope(t.sSourceKind); end);
		end);
		OptionsManager.registerCallback("PROMPTCONTEST", function()
			if OptionsManager.getOption("PROMPTCONTEST") ~= "prompt" then
				cancelMatching(function(t) return t.sHostPath and t.sRollMode ~= ActionContest.MODE_HOLD; end);
			end
		end);
	else
		OptionsManager.registerCallback("PROMPTCONTEST", ActionContest.sendUserMode);
		OptionsManager.registerCallback("AUTOCONTESTRES", function()
			ContestPromptManager.dismissMatching(function(t)
				return t.sRollMode and not ActionContest.inScope(t.sSourceKind);
			end);
		end);
		User.addEventHandler("onIdentityActivation", function(sIdentity, sUser, bActivated)
			if not bActivated and sUser == Session.UserName then
				ContestPromptManager.releaseMatching(function(t)
					return t.sRollMode == ActionContest.MODE_HOLD and t.sTarget == "charsheet." .. sIdentity;
				end);
			end
		end);
		ActionContest.sendUserMode();
	end
end

local function detachRequest(sId)
	local t = RequestManager.take(_tPending, sId);
	if not t then
		return;
	end
	local sUser = t.sOwner or t.sSheetUser;
	if sUser then
		Comm.deliverOOBMessage({ type = ContestPromptManager.DISMISS, sId = sId }, sUser);
	end
	if t.sHostPath then
		closeHostRow(t);
	end
	return t;
end

function cancel(sId, nOffer)
	if not Session.IsHost then
		ContestPromptManager.cancel(sId, nOffer);
		return;
	end
	local t = detachRequest(sId);
	if t then
		ActionsManagerGURPS4e.discardRollUses(t.rRoll.sGurpsEffectUse);
	end
end

function onCombatantDeleted(sPath)
	cancelMatching(function(t) return t.sOtherCT == sPath or t.sTargetCT == sPath; end);
end

function isRolling(sId, nOffer)
	if not Session.IsHost then
		local t = ContestPromptManager.getPrompt(sId);
		return t and t.bRolling and (not nOffer or nOffer == t.nOrder);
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

local function queueHost(t, rSource, rTarget, sUser)
	local nodeList = DB.createNode(DB.getPath(HOST_QUEUE, t.sTargetCT));
	local node = DB.createChild(nodeList, "contest-" .. RequestManager.nextId());
	t.sHostPath = DB.getPath(node);
	_tPending[t.sHostPath] = t;
	_nOrder = _nOrder + 1;
	DB.setValue(node, "typelabel", "string", ContestManager.getModeLabel(t.sMode));
	DB.setValue(node, "actors", "string", string.format(Interface.getString("gurps_action_contest_prompt"),
		ActorManager.resolveDisplayName(rTarget), ActorManager.resolveDisplayName(rSource)));
	DB.setValue(node, "checklabel", "string", t.sCheck);
	DB.setValue(node, "score", "number", t.nTarget);
	DB.setValue(node, "order", "number", _nOrder);
	WindowManagerGURPS4e.showPendingAction(t.sHostPath, t.sTargetCT, "sub_contestrolls");
	RollPresentationManager.present("contest request", remind, t, rSource, rTarget, sUser);
end

local function showNotice(sKey, ...)
	ChatManager.SystemMessage(string.format(Interface.getString(sKey), ...));
end

local function offerRoll(sId, t, rSource, sUser)
	t.sTargetID = AbilitySequenceManager.getCombatantId(t.sTargetCT);
	t.rRoll.bGurpsPlayerDice = true;
	Comm.deliverOOBMessage({
		type = ContestPromptManager.PROMPT, sId = sId, sUser = sUser, sMode = t.sMode, sOffer = t.sOffer,
		sRollMode = t.sRollMode, sSourceKind = t.sSourceKind,
		sTarget = t.sTarget, sTargetCT = t.sTargetCT, sTargetID = t.sTargetID,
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

local function offerHeldAgain(sTarget, sUser)
	local tPaths = RequestManager.matchingKeys(_tPending, function(t)
		return t.sHostPath and t.sRollMode == ActionContest.MODE_HOLD and t.sTarget == sTarget and not t.rRoll.bSecret
			and (not t.sOffer or t.sSheetUser ~= sUser);
	end);
	table.sort(tPaths);
	for _,sPath in ipairs(tPaths) do
		local t = _tPending[sPath];
		local rSource, _, tTargets, _, bPrivate = t.fnValidate(t.sAbility, t.rRoll.bSecret);
		if rSource and not bPrivate and RequestManager.getActiveOwner(tTargets[1]) == sUser then
			offerToSheet(t, rSource, sUser);
		end
	end
end

function answerHost(sPath, bRoll, bSecret)
	if not Session.IsHost then
		return;
	end
	local t = _tPending[sPath];
	if not t or t.sHostPath ~= sPath then
		return;
	end
	detachRequest(sPath);
	t.rRoll.bSecret = t.rRoll.bSecret or bSecret or Input.isControlPressed();
	if not bRoll or (t.sRollMode ~= ActionContest.MODE_HOLD and OptionsManager.getOption("PROMPTCONTEST") ~= "prompt") then
		ActionsManagerGURPS4e.discardRollUses(t.rRoll.sGurpsEffectUse);
		return;
	end
	t.sSheetUser = nil;
	local rActor, _, tTargets, _, bPrivate = t.fnValidate(t.sAbility, t.rRoll.bSecret);
	if not rActor then
		ActionsManagerGURPS4e.discardRollUses(t.rRoll.sGurpsEffectUse);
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

function answerFromSheet(rActor, rRoll)
	if not Session.IsHost then
		return ContestPromptManager.answerFromSheet(rActor, rRoll);
	end
	local sCreature = ActorManager.getCreatureNodeName(rActor);
	local tPaths = RequestManager.matchingKeys(_tPending, function(t)
		return t.sHostPath and t.sTarget == sCreature and ContestPromptManager.matchesCheck(t.sAbility, t.sCheck, rRoll);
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
	if not t or not rSource or ActorManager.getCreatureNodeName(rSource) ~= t.sTarget then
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
		ActionsManagerGURPS4e.discardRollUses(t.rRoll.sGurpsEffectUse);
	end
end

local function requestRoll(t, rRoller, rOther, rRoll)
	t.sOtherCT = ActorManager.getCTNodeName(rOther);
	t.sTargetCT = ActorManager.getCTNodeName(rRoller);
	t.sTarget = ActorManager.getCreatureNodeName(rRoller);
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
	rMessage.secret = bPrivate or rMessage.secret;
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

local function finish(t, rRoll, nTotal)
	local bPrivateRoll = rRoll and ActionsManagerGURPS4e.isPrivateCombatRoll(rRoll);
	local rActor, nodeAction, tTargets, _, bPrivate = t.fnValidate(t.sAbility, bPrivateRoll);
	if not rActor then
		ActionsManagerGURPS4e.discardRollUses(rRoll and rRoll.sGurpsEffectUse);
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
	t.fnFinish(rActor, nodeAction, tTargets);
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

function start(rSource, rTarget, nodeStep, tContext, bPrivate, fnValidate, fnFinish, sAction)
	local sMode = ContestManager.getOptions(nodeStep);
	local t = { sMode = sMode, tContext = tContext, fnValidate = fnValidate, fnFinish = fnFinish, sAction = sAction,
		nCap = ContestManager.getCap(nodeStep) };
	if ContestManager.isResistance(sMode) and not tContext.tOpening.bSuccess then
		local sName = AbilityActionManager.getText(nodeStep);
		t.sCheck = DB.getValue(nodeStep, "contestkind", "") == "skill" and sName or EffectQueryManagerGURPS4e.getAttributeTag(sName) or sName;
		finish(t);
		return;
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

function onResult(rActor, rRoll)
	if not Session.IsHost then
		ContestPromptManager.onResult(rActor, rRoll);
		return;
	end
	local tRequest = _tPending[rRoll.sGurpsContest];
	if not tRequest or tRequest.sOwner or tRequest.sHostPath or not rActor or rRoll.bPreview
			or ActorManager.getCreatureNodeName(rActor) ~= tRequest.sTarget
			or ActorManager.getCTNodeName(rActor) ~= tRequest.sTargetCT then
		return;
	end
	local nTotal, nTarget = ActionsManagerGURPS4e.getCheckValues(rRoll);
	if nTarget ~= tRequest.nTarget then
		return;
	end
	_tPending[rRoll.sGurpsContest] = nil;
	if nTotal < 3 or nTotal > 18 or nTotal % 1 ~= 0 then
		ChatManager.SystemMessage(Interface.getString("gurps_action_contest_invaliddice"));
		throwAsHost(tRequest, rActor);
		return;
	end
	finish(tRequest, rRoll, nTotal);
end

local function takeOverRequest(sId, sMode)
	local t = _tPending[sId];
	if not t or not t.sOwner then
		return;
	end
	detachRequest(sId);
	local rActor, _, tTargets, _, bPrivate = t.fnValidate(t.sAbility, t.rRoll.bSecret);
	local rTarget = rActor and tTargets[1];
	if rTarget and ActorManager.getCreatureNodeName(rTarget) == t.sTarget then
		t.rRoll.bSecret = bPrivate;
		t.bTransferred = true;
		t.sRollMode = sMode or rollMode(OptionsManager.getOption("PROMPTCONTEST"));
		routeHost(t, rActor, rTarget);
	else
		ActionsManagerGURPS4e.discardRollUses(t.rRoll.sGurpsEffectUse);
	end
end

function holdMatching(fn)
	local tIds = RequestManager.matchingKeys(_tPending, fn);
	table.sort(tIds);
	for _,sId in ipairs(tIds) do
		takeOverRequest(sId, ActionContest.MODE_HOLD);
	end
end

function handleReply(msg)
	local t = Session.IsHost and _tPending[msg.sId or ""];
	local sUser = t and (t.sOwner or t.sSheetUser);
	if not sUser or msg.sUser ~= sUser or msg.sTarget ~= t.sTarget or t.sOffer == false or msg.sOffer ~= t.sOffer
			or msg.sTargetCT ~= t.sTargetCT or msg.sTargetID ~= t.sTargetID then
		return;
	end
	local rTarget = ActorManager.resolveActor(t.sTargetCT);
	if not rTarget or ActorManager.getCreatureNodeName(rTarget) ~= t.sTarget
			or not AbilitySequenceManager.matchesRecipient(rTarget, t.sTargetID) then
		ActionContest.cancel(msg.sId);
		return;
	end
	if msg.sDecline == "1" then
		ActionContest.cancel(msg.sId);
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
	_tPending[msg.sId] = nil;
	if t.sHostPath then
		closeHostRow(t);
	end
	local nTotal = 0;
	for i = 1, 3 do
		local n = tonumber(msg.sDice:sub(i, i));
		t.rRoll.aDice[i] = { type = "d6", result = n, value = n };
		nTotal = nTotal + n;
	end
	if nMod ~= 0 then
		addReplyModifier(t, nMod);
	end
	t.rRoll.sGurpsContest = msg.sId;
	t.rRoll.nTotal = nTotal + t.rRoll.nMod;
	finish(t, t.rRoll, nTotal);
end

function takeOver()
	if not Session.IsHost then
		return;
	end
	local sOldest;
	for sId,t in pairs(_tPending) do
		if t.sOwner and (not sOldest or sId < sOldest) then
			sOldest = sId;
		end
	end
	if sOldest then
		takeOverRequest(sOldest, "on");
	else
		ChatManager.SystemMessage(Interface.getString("gurps_action_contest_empty"));
	end
end

local function retireOffers(sUser, sTarget)
	for _,t in pairs(_tPending) do
		if t.sSheetUser == sUser and (not sTarget or t.sTarget == sTarget) then
			t.sOffer = false;
		end
	end
end

function onUserLogin(sUser, bActivated)
	if not bActivated then
		retireOffers(sUser);
		_tUserModes[sUser] = nil;
		for _,sId in ipairs(RequestManager.matchingKeys(_tPending, function(t) return t.sOwner == sUser; end)) do
			takeOverRequest(sId);
		end
	end
end

function onIdentityActivation(sIdentity, sUser, bActivated)
	local sTarget = "charsheet." .. sIdentity;
	if bActivated then
		offerHeldAgain(sTarget, sUser);
		return;
	end
	retireOffers(sUser, sTarget);
	for _,sId in ipairs(RequestManager.matchingKeys(_tPending, function(t)
		return t.sOwner == sUser and t.sTarget == sTarget;
	end)) do
		takeOverRequest(sId);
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
