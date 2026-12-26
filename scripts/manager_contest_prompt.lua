--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

PROMPT = "gurpscontestprompt";
REPLY = "gurpscontestreply";
DISMISS = "gurpscontestdismiss";
local DIALOG = "gurps_contest_prompt";
local _tPrompts = {};
local _tReceived = {};
local _tReady = {};
local _nOrder = 0;

function onInit()
	OOBManager.registerOOBMsgHandler(ContestPromptManager.PROMPT, ContestPromptManager.handlePrompt);
	OOBManager.registerOOBMsgHandler(ContestPromptManager.DISMISS, ContestPromptManager.handleDismiss);
end

function getRoller(t)
	local rActor = ActorManager.resolveActor(t.sTargetCT);
	if RequestManager.ownsPC(rActor) and RequestManager.matchesOwner(rActor, Session.UserName)
			and ActorManager.getCTNodeName(rActor) == t.sTargetCT
			and ActorManager.getCreatureNodeName(rActor) == t.sTarget
			and AbilitySequenceManager.getCombatantId(t.sTargetCT) == t.sTargetID then
		return rActor;
	end
end

local function addPrompt(t)
	_nOrder = _nOrder + 1;
	t.nOrder = _nOrder;
	_tPrompts[t.sId] = t;
end

local function reply(t, sDice, bDecline, nMod)
	if t.sRollMode == ActionContest.MODE_HOLD and not sDice and not bDecline then
		t.bRolling = nil;
		return;
	end
	_tPrompts[t.sId] = nil;
	Comm.deliverOOBMessage({
		type = ContestPromptManager.REPLY, sId = t.sId, sUser = Session.UserName, sOffer = t.sOffer,
		sTargetCT = t.sTargetCT, sTargetID = t.sTargetID, sTarget = t.sTarget,
		sDice = sDice, sPass = not sDice and not bDecline and "1" or nil,
		sDecline = bDecline and "1" or nil,
		sMod = nMod and string.format("%d", nMod) or nil,
	}, "");
end

function acceptRequest(sId)
	if Session.IsHost or type(sId) ~= "string" or sId == "" or _tReceived[sId] then
		return false;
	end
	_tReceived[sId] = true;
	return true;
end

local function acceptsMode(t)
	local bAccepted = t.sRollMode == ActionContest.MODE_HOLD
		or ((t.sRollMode == "on" or t.sRollMode == "prompt") and OptionsManager.getOption("PROMPTCONTEST") == t.sRollMode);
	return bAccepted and ActionContest.inScope(t.sSourceKind);
end

function handlePrompt(msg)
	local nScore = tonumber(msg.sScore);
	if msg.sUser ~= Session.UserName
			or (msg.sTargetCT or "") == "" or (msg.sTargetID or "") == "" or (msg.sTarget or "") == ""
			or not nScore or nScore % 1 ~= 0 or not msg.sCheck or not msg.sOpponent
			or not ContestPromptManager.acceptRequest(msg.sId) then
		return;
	end
	if not acceptsMode(msg) then
		reply(msg, nil, true);
		return;
	end
	local t = {
		sId = msg.sId, sOffer = msg.sOffer, sTargetCT = msg.sTargetCT, sTargetID = msg.sTargetID, sTarget = msg.sTarget,
		sMode = msg.sMode, nScore = nScore, sCheckLabel = msg.sCheck,
		sRollMode = msg.sRollMode, sSourceKind = msg.sSourceKind, sAbility = msg.sAbility,
		sCheck = string.format(Interface.getString("gurps_action_contest_check"), msg.sCheck, nScore),
	};
	if t.sRollMode == ActionContest.MODE_HOLD then
		addPrompt(t);
		return;
	end
	local rActor = ContestPromptManager.getRoller(t);
	if not rActor then
		reply(t);
		return;
	end
	t.sParticipants = string.format(Interface.getString("gurps_action_contest_prompt"),
		ActorManager.resolveDisplayName(rActor), msg.sOpponent);
	if t.sRollMode == "on" then
		addPrompt(t);
		ContestPromptManager.answer(t.sId, true);
	else
		ContestPromptManager.queuePrompt(t);
	end
end

local function refreshDialog()
	local w = Interface.findWindow(DIALOG, "");
	if w then
		w.updatePager();
	end
end

local function removePage(sId)
	for i,sReadyId in ipairs(_tReady) do
		if sReadyId == sId then
			table.remove(_tReady, i);
			return;
		end
	end
end

function getPage(sId, nStep)
	for i,sReadyId in ipairs(_tReady) do
		if sReadyId == sId then
			local n = 1 + (i - 1 + nStep) % #_tReady;
			return _tReady[n], n, #_tReady;
		end
	end
end

function openNext()
	if _tReady[1] then
		DialogManager.openDialog(DIALOG, { sId = _tReady[1] });
	end
end

local function addPage(sId)
	table.insert(_tReady, sId);
	local w = Interface.findWindow(DIALOG, "");
	if w then
		w.updatePager();
		w.bringToFront();
	else
		ContestPromptManager.openNext();
	end
end

function queuePrompt(t)
	if Session.IsHost or _tPrompts[t.sId] then
		return;
	end
	addPrompt(t);
	if not t.bWaiting then
		addPage(t.sId);
	end
end

function releasePrompt(sId)
	local t = _tPrompts[sId];
	if t and t.bWaiting then
		t.bWaiting = nil;
		addPage(sId);
	end
end

function getPrompt(sId)
	return _tPrompts[sId];
end

function answer(sId, bRoll, sChoice)
	local t = _tPrompts[sId];
	if Session.IsHost or not t or t.bRolling or t.bWaiting then
		return;
	end
	removePage(sId);
	if t.bDamage or t.bDefense or t.bInjury then
		_tPrompts[sId] = nil;
		if not bRoll then
			return;
		end
		if t.bInjury then
			local node = InjuryRollPendingManager.getPromptNode(t);
			if node then
				InjuryRollPendingManager.performPendingRoll(node);
			end
		elseif t.bDamage then
			DamagePromptManager.perform(t);
		else
			DefensePromptManager.perform(t, sChoice);
		end
		return;
	end
	if not acceptsMode(t) then
		reply(t, nil, true);
		return;
	end
	local rActor = bRoll and ContestPromptManager.getRoller(t);
	if not rActor then
		reply(t);
		return;
	end
	t.bRolling = true;
	local rRoll = ActionsManagerGURPS4e.build3d6Roll("ability", t.sCheck, t.sCheck, t.nScore);
	rRoll.sGurpsContest = sId;
	rRoll.nGurpsOffer = t.nOrder;
	ActionsManager.roll(rActor, {}, rRoll, true);
end

function matchesCheck(sAbility, sCheckLabel, rRoll)
	if sAbility then
		return rRoll.sAbilityNode == sAbility and rRoll.sKind ~= "RELATIVE SKILL";
	end
	return rRoll.sKind == "ATTRIBUTE" and EffectQueryManagerGURPS4e.getAttributeTag(rRoll.sTargetDesc) == sCheckLabel;
end

function isFixedNumber(sAbility, sCheckLabel)
	return not sAbility and sCheckLabel:match("^%d+$") ~= nil;
end

local function findOldest(rActor, fnMatch)
	local sCreature = rActor and ActorManager.getCreatureNodeName(rActor);
	local tOldest;
	for _,t in pairs(_tPrompts) do
		if t.sRollMode and not t.bRolling and (not sCreature or t.sTarget == sCreature)
				and fnMatch(t) and ContestPromptManager.getRoller(t) and (not tOldest or t.nOrder < tOldest.nOrder) then
			tOldest = t;
		end
	end
	return tOldest;
end

function answerFromSheet(rActor, rRoll)
	local tOldest = findOldest(rActor, function(t)
		return ContestPromptManager.matchesCheck(t.sAbility, t.sCheckLabel, rRoll);
	end);
	if not tOldest then
		return false;
	end
	ContestPromptManager.answer(tOldest.sId, true);
	refreshDialog();
	return true;
end

local function getPlainModifier(rRoll)
	local sExpr = (rRoll.aDice.expr or ""):gsub("%s", "");
	local sMod = sExpr == "" and "" or sExpr:match("^3[dD]6$") and "" or sExpr:match("^3[dD]6([+-]%d+)$");
	local nMod = sMod and (rRoll.nMod or 0) + (tonumber(sMod) or 0);
	return nMod and nMod % 1 == 0 and nMod or nil;
end

function answerFromDice(rActor, rRoll)
	local tDice = not Session.IsHost and not rRoll.bTower and DiceManagerGURPS4e.get3d6Faces(rRoll);
	local nMod = tDice and getPlainModifier(rRoll);
	if not nMod then
		return false;
	end
	for _,vDie in ipairs(rRoll.aDice) do
		if not tostring(vDie.type):match("^%a6$") then
			return false;
		end
	end
	local tOldest = findOldest(rActor, function(t)
		return ContestPromptManager.isFixedNumber(t.sAbility, t.sCheckLabel) and acceptsMode(t);
	end);
	if not tOldest then
		return false;
	end
	removePage(tOldest.sId);
	reply(tOldest, table.concat(tDice), false, nMod);
	refreshDialog();
	return true;
end

function onResult(rActor, rRoll)
	local t = _tPrompts[rRoll.sGurpsContest];
	if Session.IsHost or not t or not t.bRolling or rRoll.nGurpsOffer ~= t.nOrder or rRoll.bPreview or not rActor
			or ActorManager.getCreatureNodeName(rActor) ~= t.sTarget or ActorManager.getCTNodeName(rActor) ~= t.sTargetCT then
		return;
	end
	local tDice = ContestPromptManager.getRoller(t) and DiceManagerGURPS4e.get3d6Faces(rRoll);
	reply(t, tDice and table.concat(tDice) or nil);
end

function cancel(sId, nOffer)
	local t = _tPrompts[sId];
	if t and (not nOffer or nOffer == t.nOrder) and not t.bDefense and not t.bDamage and not t.bInjury then
		removePage(sId);
		reply(t);
	end
end

function releaseMatching(fn)
	ContestPromptManager.dismissMatching(fn, true);
end

function dismissMatching(fn, bOfferAgain)
	local bRemoved = false;
	for sId,t in pairs(_tPrompts) do
		if fn(t) then
			_tPrompts[sId] = nil;
			if bOfferAgain then
				_tReceived[sId] = nil;
			end
			bRemoved = true;
		end
	end
	if bRemoved then
		local tReady = {};
		for _,sId in ipairs(_tReady) do
			if _tPrompts[sId] then
				table.insert(tReady, sId);
			end
		end
		_tReady = tReady;
		refreshDialog();
	end
end

function handleDismiss(msg)
	if not Session.IsHost and type(msg.sId) == "string" and msg.sId ~= "" then
		_tReceived[msg.sId] = true;
		if RequestManager.take(_tPrompts, msg.sId) then
			removePage(msg.sId);
			refreshDialog();
		end
	end
end
