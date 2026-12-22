--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Only the host keeps the continuation. Each request belongs to one
-- player, a tracker row or a local throw, never more than one at a time.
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

function handleUserMode(msg)
	if not Session.IsHost or (msg.sUser or "") == "" then
		return;
	end
	local sMode = rollMode(msg.sRollMode);
	_tUserModes[msg.sUser] = sMode;
	cancelMatching(function(t) return t.sOwner == msg.sUser and t.sRollMode ~= sMode; end);
end

function sendUserMode()
	local sMode = rollMode(OptionsManager.getOption("PROMPTCONTEST"));
	Comm.deliverOOBMessage({ type = USER_MODE, sUser = Session.UserName, sRollMode = sMode }, "");
	ContestPromptManager.dismissMatching(function(t) return t.sRollMode and t.sRollMode ~= sMode; end);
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
				cancelMatching(function(t) return t.sHostPath; end);
			end
		end);
	else
		OptionsManager.registerCallback("PROMPTCONTEST", ActionContest.sendUserMode);
		OptionsManager.registerCallback("AUTOCONTESTRES", function()
			ContestPromptManager.dismissMatching(function(t)
				return t.sRollMode and not ActionContest.inScope(t.sSourceKind);
			end);
		end);
		ActionContest.sendUserMode();
	end
end

function cancel(sId)
	if not Session.IsHost then
		ContestPromptManager.cancel(sId);
		return;
	end
	local t = RequestManager.take(_tPending, sId);
	if t and t.sOwner then
		Comm.deliverOOBMessage({ type = ContestPromptManager.DISMISS, sId = sId }, t.sOwner);
	elseif t and t.sHostPath then
		DB.deleteNode(t.sHostPath);
		t.sHostPath = nil;
	end
end

function onCombatantDeleted(sPath)
	cancelMatching(function(t) return t.sOtherCT == sPath or t.sTargetCT == sPath; end);
end

-- Manual dice can outlive a scope change, a withdrawal or a removed actor.
function isRolling(sId)
	if not Session.IsHost then
		local t = ContestPromptManager.getPrompt(sId);
		return t and t.bRolling;
	end
	local t = _tPending[sId];
	return t and not t.sOwner and not t.sHostPath;
end

local function throwAsHost(t, rTarget)
	local sId = RequestManager.nextId();
	t.sOwner = nil;
	t.rRoll.sGurpsContest = sId;
	_tPending[sId] = t;
	ActionsManager.roll(rTarget, {}, UtilityManager.copyDeep(t.rRoll), true);
end

function getHostList(nodeCT)
	return RequestManager.getHostList(HOST_QUEUE, nodeCT, _tPending);
end

local function queueHost(t, rSource, rTarget)
	local nodeList = DB.createNode(DB.getPath(HOST_QUEUE, t.sTargetCT));
	-- Use an XML-safe child name and the exact path the tracker buttons read.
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
end

local function showNotice(sKey, ...)
	ChatManager.SystemMessage(string.format(Interface.getString(sKey), ...));
end

local function promptOwner(t, rSource, rTarget)
	t.sTargetID = AbilitySequenceManager.getCombatantId(t.sTargetCT);
	local sId = RequestManager.nextId();
	_tPending[sId] = t;
	Comm.deliverOOBMessage({
		type = ContestPromptManager.PROMPT, sId = sId, sUser = t.sOwner, sMode = t.sMode,
		sRollMode = t.sRollMode, sSourceKind = t.sSourceKind,
		sTarget = t.sTarget, sTargetCT = t.sTargetCT, sTargetID = t.sTargetID,
		sOpponent = ActorManager.resolveDisplayName(rSource), sCheck = t.rRoll.sTargetDesc, sScore = tostring(t.nTarget),
	}, t.sOwner);
	if t.sRollMode == "prompt" then
		RollPresentationManager.present("contest request", showNotice, "gurps_action_contest_wait",
			t.sOwner, t.rRoll.sTargetDesc, ActorManager.resolveDisplayName(rTarget));
	end
end

function answerHost(sPath, bRoll)
	if not Session.IsHost then
		return;
	end
	local t = _tPending[sPath];
	if not t or t.sHostPath ~= sPath then
		return;
	end
	ActionContest.cancel(sPath);
	if not bRoll or OptionsManager.getOption("PROMPTCONTEST") ~= "prompt" then
		return;
	end
	local actor, _, targets, _, bSecret = t.fnValidate(t.sAbility, t.rRoll.bSecret);
	if not actor then
		return;
	end
	t.rRoll.bSecret = bSecret;
	local sOwner = not t.bTransferred and not t.tContext.bHostOnly and RequestManager.getActiveOwner(targets[1]);
	local sOwnerMode = sOwner and _tUserModes[sOwner] or "off";
	if sOwnerMode ~= "off" then
		t.sOwner, t.sRollMode = sOwner, sOwnerMode;
		promptOwner(t, actor, targets[1]);
	else
		throwAsHost(t, targets[1]);
	end
end

local function routeHost(t, rSource, rTarget)
	t.sOwner = nil;
	if t.sRollMode == "on" then
		if t.bTransferred then
			RollPresentationManager.present("contest takeover", showNotice, "gurps_action_contest_takeover",
				t.rRoll.sTargetDesc, ActorManager.resolveDisplayName(rTarget));
		end
		throwAsHost(t, rTarget);
	elseif t.sRollMode == "prompt" then
		queueHost(t, rSource, rTarget);
	end
end

local function requestRoll(t, rRoller, rOther, rRoll)
	t.sOtherCT = ActorManager.getCTNodeName(rOther);
	t.sTargetCT = ActorManager.getCTNodeName(rRoller);
	t.sTarget = ActorManager.getCreatureNodeName(rRoller);
	t.rRoll = rRoll;
	t.nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + rRoll.nMod;
	if t.sOwner then
		promptOwner(t, rOther, rRoller);
	else
		routeHost(t, rOther, rRoller);
	end
end

local function outputOpposingRoll(rTarget, rRoll, bSecret)
	local message = ActionsManagerGURPS4e.createSuccessMessage(rTarget, nil, rRoll, rRoll.sTargetDesc);
	message.secret = bSecret or message.secret;
	ActionsManagerGURPS4e.outputRollMessage(rRoll, message);
end

local function finish(t, rRoll, nTotal)
	local actor, action, targets, _, bSecret = t.fnValidate(t.sAbility, rRoll and rRoll.bSecret);
	if not actor then
		return;
	end
	local context = t.tContext;
	t.sAction = t.sAction or AbilityActionManager.getActionName(action);
	if t.sAction == "" then
		t.sAction = Interface.getString("gurps_action_roll");
	end
	if rRoll then
		RollPresentationManager.present("opposing roll", outputOpposingRoll, targets[1], rRoll, bSecret);
	end
	local tCheck = rRoll and ActionsManagerGURPS4e.getRollResult(nTotal, t.nTarget, true);
	ContestManager.resolve(context, t.sMode, tCheck);
	RollPresentationManager.present("contest result", ActionContest.report, actor, targets[1], t, bSecret);
	t.fnFinish(actor, action, targets);
end

local function prepareResponse(t, rSource, rTarget, rRoll)
	ActionsManager.applyModifiers(rTarget, rSource, rRoll, true);
	t.sAbility = rRoll.sAbilityNode;
	t.sCheck = rRoll.sTargetDesc;
	if t.sMode == "regular" then
		local _, nScore = ActionsManagerGURPS4e.getCheckValues(rRoll);
		ContestManager.prepareRegular(t.tContext, nScore);
		if t.tContext.nOriginalDefense then
			-- The summary explains the conversion from the original modified score.
			rRoll.nTarget, rRoll.nMod, rRoll.sTargetWork = t.tContext.nDefense, 0, nil;
		end
	end
	requestRoll(t, rTarget, rSource, rRoll);
end

function start(rSource, rTarget, step, tContext, bSecret, fnValidate, fnFinish, opening)
	local sMode = ContestManager.getOptions(step);
	local t = { sMode = sMode, tContext = tContext, fnValidate = fnValidate, fnFinish = fnFinish };
	t.sAction = opening and opening.sTargetDesc;
	if ContestManager.isResistance(sMode) and not tContext.tOpening.bSuccess then
		local sName = AbilityActionManager.getText(step);
		t.sCheck = DB.getValue(step, "contestkind", "") == "skill" and sName or EffectManagerGURPS4e.getAttributeTag(sName) or sName;
		finish(t);
		return;
	end
	-- Decide before applying effects. An active owner's Off must never
	-- fall back to a GM roll or spend the opponent's temporary modifiers.
	t.sSourceKind = sourceKind(rSource);
	t.sOwner = not tContext.bHostOnly and RequestManager.getActiveOwner(rTarget) or nil;
	if t.sOwner then
		t.sRollMode = _tUserModes[t.sOwner] or "off";
	else
		t.sRollMode = rollMode(OptionsManager.getOption("PROMPTCONTEST"));
	end
	if t.sRollMode == "off" then
		return;
	end
	local rRoll = AbilityActionManager.getOpposingCheck(rTarget, step);
	if not rRoll then
		RollPresentationManager.present("contest check", showNotice, "gurps_action_contest_missing",
			ActorManager.resolveDisplayName(rTarget));
		return;
	end
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	if DisabledRollManager.isRollDisabled(rTarget, rRoll, rSource) then
		DisabledRollManager.outputNotice(rTarget, rSource, rRoll, bSecret);
		return;
	end
	-- This is the target's passive response, independent of either user's stack
	-- and any actions attached to the target's skill.
	rRoll.bSecret = bSecret;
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

local function takeOverRequest(sId, bExplicit)
	local t = _tPending[sId];
	if not t or not t.sOwner then
		return;
	end
	-- Retire the player ID before launching local dice. Reuse the prepared
	-- roll so a fallback never spends a second use of a temporary effect.
	ActionContest.cancel(sId);
	local actor, _, targets, _, bSecret = t.fnValidate(t.sAbility, t.rRoll.bSecret);
	local rTarget = actor and targets[1];
	if rTarget and ActorManager.getCreatureNodeName(rTarget) == t.sTarget then
		t.rRoll.bSecret = bSecret;
		t.bTransferred = true;
		t.sRollMode = bExplicit and "on" or rollMode(OptionsManager.getOption("PROMPTCONTEST"));
		routeHost(t, actor, rTarget);
	end
end

function handleReply(msg)
	local t = Session.IsHost and _tPending[msg.sId or ""];
	if not t or not t.sOwner or msg.sUser ~= t.sOwner or msg.sTarget ~= t.sTarget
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
	if RequestManager.getActiveOwner(rTarget) ~= t.sOwner or msg.sPass == "1" then
		takeOverRequest(msg.sId);
		return;
	end
	if type(msg.sDice) ~= "string" or not msg.sDice:match("^[1-6][1-6][1-6]$") then
		return;
	end
	_tPending[msg.sId] = nil;
	local nTotal = 0;
	for i = 1, 3 do
		local n = tonumber(msg.sDice:sub(i, i));
		t.rRoll.aDice[i] = { type = "d6", result = n, value = n };
		nTotal = nTotal + n;
	end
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
		takeOverRequest(sOldest, true);
	else
		ChatManager.SystemMessage(Interface.getString("gurps_action_contest_empty"));
	end
end

function onUserLogin(sUser, bActivated)
	if not bActivated then
		_tUserModes[sUser] = nil;
		for _,sId in ipairs(RequestManager.matchingKeys(_tPending, function(t) return t.sOwner == sUser; end)) do
			takeOverRequest(sId);
		end
	end
end

function onIdentityActivation(sIdentity, sUser, bActivated)
	if not bActivated then
		for _,sId in ipairs(RequestManager.matchingKeys(_tPending, function(t)
			return t.sOwner == sUser and t.sTarget == "charsheet." .. sIdentity;
		end)) do
			takeOverRequest(sId);
		end
	end
end

local function getOutcomeText(sMode, context)
	local sOutcome = context.sOutcome;
	if not context.tOpposing then
		return Interface.getString("gurps_action_contest_no_roll");
	elseif ContestManager.isResistance(sMode) and sOutcome == "failure" then
		sOutcome = "resisted";
	end
	local sResult = Interface.getString("gurps_action_contest_" .. sOutcome);
	if context.nDifference and context.nDifference ~= 0 then
		return string.format(Interface.getString("gurps_action_contest_by"), sResult, math.abs(context.nDifference));
	end
	return sResult;
end

function report(rSource, rTarget, t, bSecret)
	local tContext = t.tContext;
	local sMode = ContestManager.getModeLabel(t.sMode):upper();
	local tLines = {
		string.format("[%s]", sMode),
		string.format("%s vs %s.", t.sAction, t.sCheck),
		string.format("[%s]", getOutcomeText(t.sMode, tContext)),
	};
	if tContext.nOriginalDefense then
		table.insert(tLines, string.format(Interface.getString("gurps_action_contest_scores"),
			tContext.tOpening.nTarget, tContext.nOriginalDefense, tContext.tActing.nTarget, tContext.nDefense));
	end
	local rMessage = ChatManager.createBaseMessage(rSource);
	rMessage.font = "chat_record_share";
	rMessage.sender = string.format("%s vs %s", ActorManager.resolveDisplayName(rSource), ActorManager.resolveDisplayName(rTarget));
	rMessage.text = table.concat(tLines, "\n");
	rMessage.secret = bSecret;
	Comm.deliverChatMessage(rMessage);
end
