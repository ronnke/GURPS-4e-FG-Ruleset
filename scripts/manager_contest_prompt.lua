--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- The player's side of a contest: requests from the host, and the dice that answer them

PROMPT = "gurpscontestprompt";
REPLY = "gurpscontestreply";

local KIND = "contest";

function onInit()
	OOBManager.registerOOBMsgHandler(ContestPromptManager.PROMPT, ContestPromptManager.handlePrompt);
	PromptManager.registerKind(KIND, { fnGetPage = ContestPromptManager.getPage, fnAnswer = ContestPromptManager.answer });
end

local function reply(t, sDice, bDecline, nMod)
	if t.sRollMode == ActionContest.MODE_HOLD and not sDice and not bDecline then
		t.bRolling = nil;
		return;
	end
	PromptManager.removePrompt(t.sId);
	Comm.deliverOOBMessage({
		type = ContestPromptManager.REPLY, sId = t.sId, sUser = Session.UserName, sOffer = t.sOffer,
		sRollerCT = t.sRollerCT, sRollerID = t.sRollerID, sRoller = t.sRoller,
		sDice = sDice, sPass = not sDice and not bDecline and "1" or nil,
		sDecline = bDecline and "1" or nil,
		sMod = nMod and string.format("%d", nMod) or nil,
	}, "");
end

local function acceptsMode(t)
	local bAccepted = t.sRollMode == ActionContest.MODE_HOLD
		or ((t.sRollMode == "on" or t.sRollMode == "prompt") and OptionsManager.getOption("PROMPTCONTEST") == t.sRollMode);
	return bAccepted and ActionContest.inScope(t.sSourceKind);
end

function handlePrompt(t)
	if t.sUser ~= Session.UserName or not tonumber(t.sScore) or not PromptManager.acceptRequest(t.sId) then
		return;
	end
	t.sKind = KIND;
	if not acceptsMode(t) then
		reply(t, nil, true);
	elseif t.sRollMode == ActionContest.MODE_HOLD then
		PromptManager.addPrompt(t);
	elseif not PromptManager.getRoller(t) then
		reply(t);
	elseif t.sRollMode == "on" then
		PromptManager.addPrompt(t);
		PromptManager.answer(t.sId, true);
	else
		PromptManager.addPrompt(t, true);
	end
end

local function describeCheck(t)
	return string.format(Interface.getString("gurps_action_contest_check"), t.sCheck, tonumber(t.sScore));
end

function getPage(t)
	local rActor = PromptManager.getRoller(t);
	return rActor and {
		sTitle = ContestManager.getModeLabel(t.sMode),
		sParticipants = string.format(Interface.getString("gurps_action_contest_prompt"), ActorManager.resolveDisplayName(rActor), t.sOpponent or ""),
		sCheck = t.sCheck, sCheckTooltip = describeCheck(t),
		sResult = t.sScore, sResultLabel = Interface.getString("ct_prompt_target"),
	};
end

function answer(t, bRoll)
	if not acceptsMode(t) then
		reply(t, nil, true);
		return;
	end
	local rActor = bRoll and PromptManager.getRoller(t);
	if not rActor then
		reply(t);
		return;
	end
	t.bRolling = true;
	local sCheck = describeCheck(t);
	local rRoll = ActionsManagerGURPS4e.build3d6Roll("ability", sCheck, sCheck, tonumber(t.sScore));
	rRoll.sGurpsContest = t.sId;
	rRoll.nGurpsOffer = t.nOrder;
	ActionsManager.roll(rActor, {}, rRoll, true);
end

function matchesCheck(sAbility, sCheck, rRoll)
	if sAbility then
		return rRoll.sAbilityNode == sAbility and rRoll.sKind ~= "RELATIVE SKILL";
	end
	return rRoll.sKind == "ATTRIBUTE" and EffectQueryManagerGURPS4e.getAttributeTag(rRoll.sTargetDesc) == sCheck;
end

function isFixedNumber(sAbility, sCheck)
	return not sAbility and sCheck:match("^%d+$") ~= nil;
end

local function findOldest(rActor, fnMatch)
	local sCreature = rActor and ActorManager.getCreatureNodeName(rActor);
	return PromptManager.findOldest(function(t)
		return t.sKind == KIND and not t.bRolling and (not sCreature or t.sRoller == sCreature)
			and fnMatch(t) and PromptManager.getRoller(t) ~= nil;
	end);
end

function answerFromSheet(rActor, rRoll)
	local tOldest = findOldest(rActor, function(t)
		return ContestPromptManager.matchesCheck(t.sAbility, t.sCheck, rRoll);
	end);
	if not tOldest then
		return false;
	end
	PromptManager.answer(tOldest.sId, true);
	PromptManager.refreshDialog();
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
		return ContestPromptManager.isFixedNumber(t.sAbility, t.sCheck) and acceptsMode(t);
	end);
	if not tOldest then
		return false;
	end
	reply(tOldest, table.concat(tDice), false, nMod);
	PromptManager.refreshDialog();
	return true;
end

function onResult(rActor, rRoll)
	local t = PromptManager.getPrompt(rRoll.sGurpsContest);
	if not t or not t.bRolling or rRoll.nGurpsOffer ~= t.nOrder or rRoll.bPreview or not rActor
			or ActorManager.getCreatureNodeName(rActor) ~= t.sRoller or ActorManager.getCTNodeName(rActor) ~= t.sRollerCT then
		return;
	end
	local tDice = PromptManager.getRoller(t) and DiceManagerGURPS4e.get3d6Faces(rRoll);
	reply(t, tDice and table.concat(tDice) or nil);
end

function isRolling(sId, nOffer)
	local t = PromptManager.getPrompt(sId);
	return t and t.bRolling and (not nOffer or nOffer == t.nOrder);
end

function cancel(sId, nOffer)
	if ContestPromptManager.isRolling(sId, nOffer) then
		reply(PromptManager.getPrompt(sId));
	end
end

function dismissMatching(fnMatch)
	PromptManager.dismissMatching(function(t) return t.sKind == KIND and fnMatch(t); end);
end
