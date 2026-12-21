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

-- Only the three die faces cross back to the host. It retains the modified
-- score, opening result and continuation for this use.
local function reply(t, sDice)
	_tPrompts[t.sId] = nil;
	Comm.deliverOOBMessage({
		type = ContestPromptManager.REPLY, sId = t.sId, sUser = Session.UserName,
		sTargetCT = t.sTargetCT, sTargetID = t.sTargetID, sTarget = t.sTarget,
		sDice = sDice, sPass = not sDice and "1" or nil,
	}, "");
end

-- IDs are unique for the session. Remember them after a reply, Later, or
-- withdrawal so delayed offers cannot start a second roll.
function acceptRequest(sId)
	if Session.IsHost or type(sId) ~= "string" or sId == "" or _tReceived[sId] then
		return false;
	end
	_tReceived[sId] = true;
	return true;
end

function handlePrompt(msg)
	local nScore = tonumber(msg.sScore);
	if msg.sUser ~= Session.UserName
			or (msg.sTargetCT or "") == "" or (msg.sTargetID or "") == "" or (msg.sTarget or "") == ""
			or not nScore or nScore % 1 ~= 0 or not msg.sCheck or not msg.sOpponent
			or not ContestPromptManager.acceptRequest(msg.sId) then
		return;
	end
	local rActor = ContestPromptManager.getRoller(msg);
	if not rActor then
		reply(msg);
		return;
	end
	local t = {
		sId = msg.sId, sTargetCT = msg.sTargetCT, sTargetID = msg.sTargetID, sTarget = msg.sTarget,
		sMode = msg.sMode, nScore = nScore,
		sParticipants = string.format(Interface.getString("gurps_action_contest_prompt"),
			ActorManager.resolveDisplayName(rActor), msg.sOpponent),
		sCheck = string.format(Interface.getString("gurps_action_contest_check"), msg.sCheck, nScore),
	};
	ContestPromptManager.queuePrompt(t);
end

-- Contests, defenses and damage use one CoreRPG dialog queue. Keep only the ID in
-- the queue so withdrawing a request also invalidates an unopened window.
function queuePrompt(t)
	if Session.IsHost or _tPrompts[t.sId] then
		return;
	end
	_tPrompts[t.sId] = t;
	if not t.bWaiting then
		DialogManager.openDialog(DIALOG, { sId = t.sId });
	end
end

function releasePrompt(sId)
	local t = _tPrompts[sId];
	if t and t.bWaiting then
		t.bWaiting = nil;
		DialogManager.openDialog(DIALOG, { sId = sId });
	end
end

function getPrompt(sId)
	return _tPrompts[sId];
end

function answer(sId, bRoll, sChoice)
	local t = _tPrompts[sId];
	if Session.IsHost or not t or t.bRolling then
		return;
	end
	if t.bDamage or t.bDefense then
		_tPrompts[sId] = nil;
		if not bRoll then
			return;
		end
		if t.bDamage then
			DamagePromptManager.perform(t);
		else
			DefensePromptManager.perform(t, sChoice);
		end
		return;
	end
	local rActor = bRoll and ContestPromptManager.getRoller(t);
	if not rActor then
		reply(t);
		return;
	end
	t.bRolling = true;
	-- The host already applied effects. Bypass modifier stacks and linked actions.
	local rRoll = ActionsManagerGURPS4e.build3d6Roll("ability", t.sCheck, t.sCheck, t.nScore);
	rRoll.sGurpsContest = sId;
	ActionsManager.roll(rActor, {}, rRoll, true);
end

function onResult(rActor, rRoll)
	local t = _tPrompts[rRoll.sGurpsContest];
	if Session.IsHost or not t or not t.bRolling or rRoll.bPreview or not rActor
			or ActorManager.getCreatureNodeName(rActor) ~= t.sTarget or ActorManager.getCTNodeName(rActor) ~= t.sTargetCT then
		return;
	end
	local tDice = ContestPromptManager.getRoller(t) and DiceManagerGURPS4e.get3d6Faces(rRoll);
	reply(t, tDice and table.concat(tDice) or nil);
end

function cancel(sId)
	local t = _tPrompts[sId];
	if t and not t.bDefense and not t.bDamage then
		reply(t);
	end
end

local function closeWithdrawnPrompt()
	local w = Interface.findWindow(DIALOG, "");
	if w then
		w.closeIfWithdrawn();
	end
end

function dismissMatching(fn)
	-- Closing a dialog advances CoreRPG's queue synchronously. Invalidate
	-- every matching request before the next dialog can read its data.
	local bRemoved = false;
	for sId,t in pairs(_tPrompts) do
		if fn(t) then
			_tPrompts[sId] = nil;
			bRemoved = true;
		end
	end
	if bRemoved then
		closeWithdrawnPrompt();
	end
end

function handleDismiss(msg)
	if not Session.IsHost and type(msg.sId) == "string" and msg.sId ~= "" then
		-- Withdrawal can arrive before the original offer.
		_tReceived[msg.sId] = true;
		if RequestManager.take(_tPrompts, msg.sId) then
			closeWithdrawnPrompt();
		end
	end
end
