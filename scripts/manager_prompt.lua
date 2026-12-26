--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Requests waiting for this player. Each has an sId, an sKind and the combatant
-- who rolls (sRoller, sRollerCT, sRollerID). Some also have an opponent
-- (sOpponentCT, sOpponentID).

WITHDRAW = "gurpspromptwithdraw";

local DIALOG = "gurps_prompt";
local _tKinds = {};
local _tPrompts = {};
local _tReceived = {};
local _tPages = {};
local _nOrder = 0;

function onInit()
	OOBManager.registerOOBMsgHandler(PromptManager.WITHDRAW, PromptManager.handleWithdraw);
end

function onTabletopInit()
	if Session.IsHost then
		return;
	end
	DB.addHandler(CombatManager.CT_COMBATANT_PATH, "onDelete", function(node)
		local sPath = DB.getPath(node);
		PromptManager.dismissMatching(function(t) return t.sRollerCT == sPath or t.sOpponentCT == sPath; end);
	end);
	User.addEventHandler("onIdentityActivation", function(sIdentity, sUser, bActive)
		if not bActive and sUser == Session.UserName then
			local sCharacter = "charsheet." .. sIdentity;
			PromptManager.dismissMatching(function(t) return t.sRoller == sCharacter; end, true);
		end
	end);
end

-- fnGetPage(t) returns what the dialog shows, or nil if the request is no longer valid.
-- fnPerform(t, sChoice) makes the roll. A kind that sends its own reply uses fnAnswer(t, bRoll) instead.
function registerKind(sKind, tHandlers)
	_tKinds[sKind] = tHandlers;
end

--
-- Dialog pages
--

local function removePage(sId)
	for i,sPageId in ipairs(_tPages) do
		if sPageId == sId then
			table.remove(_tPages, i);
			return;
		end
	end
end

function getPage(sId, nStep)
	for i,sPageId in ipairs(_tPages) do
		if sPageId == sId then
			local n = 1 + (i - 1 + nStep) % #_tPages;
			return _tPages[n], n, #_tPages;
		end
	end
end

function getPageData(t)
	return _tKinds[t.sKind].fnGetPage(t);
end

function openNext()
	if _tPages[1] then
		DialogManager.openDialog(DIALOG, { sId = _tPages[1] });
	end
end

function refreshDialog()
	local w = Interface.findWindow(DIALOG, "");
	if w then
		w.updatePager();
	end
	return w;
end

function showPrompt(sId)
	if not _tPrompts[sId] or PromptManager.getPage(sId, 0) then
		return;
	end
	table.insert(_tPages, sId);
	local w = PromptManager.refreshDialog();
	if w then
		w.bringToFront();
	else
		PromptManager.openNext();
	end
end

--
-- Requests
--

-- A request ID is used once, so a repeated or late offer cannot open again.
function acceptRequest(sId)
	if Session.IsHost or (sId or "") == "" or _tReceived[sId] then
		return false;
	end
	_tReceived[sId] = true;
	return true;
end

function getRoller(t)
	local rActor = RequestManager.getCombatant(t.sRollerCT, t.sRollerID);
	if RequestManager.ownsPC(rActor) and RequestManager.matchesOwner(rActor, Session.UserName)
			and ActorManager.getCreatureNodeName(rActor) == t.sRoller
			and StringManager.contains(User.getActiveIdentities(), DB.getName(ActorManager.getCreatureNode(rActor))) then
		return rActor;
	end
end

function getPrompt(sId)
	return _tPrompts[sId];
end

function findOldest(fnMatch)
	local tOldest;
	for _,t in pairs(_tPrompts) do
		if (not tOldest or t.nOrder < tOldest.nOrder) and fnMatch(t) then
			tOldest = t;
		end
	end
	return tOldest;
end

function addPrompt(t, bShow)
	_nOrder = _nOrder + 1;
	t.nOrder = _nOrder;
	_tPrompts[t.sId] = t;
	if bShow then
		PromptManager.showPrompt(t.sId);
	end
end

function removePrompt(sId)
	_tPrompts[sId] = nil;
	removePage(sId);
end

function dismissMatching(fnMatch, bOfferAgain)
	local tIds = RequestManager.matchingKeys(_tPrompts, fnMatch);
	for _,sId in ipairs(tIds) do
		PromptManager.removePrompt(sId);
		if bOfferAgain then
			_tReceived[sId] = nil;
		end
	end
	if tIds[1] then
		PromptManager.refreshDialog();
	end
end

function dismissKind(sKind)
	PromptManager.dismissMatching(function(t) return t.sKind == sKind; end);
end

function handleWithdraw(msg)
	if not Session.IsHost and (msg.sId or "") ~= "" then
		_tReceived[msg.sId] = true;
		PromptManager.dismissMatching(function(t) return t.sId == msg.sId; end);
	end
end

function answer(sId, bRoll, sChoice)
	local t = _tPrompts[sId];
	if not t or t.bRolling then
		return;
	end
	local tKind = _tKinds[t.sKind];
	if tKind.fnAnswer then
		removePage(sId);
		tKind.fnAnswer(t, bRoll);
		return;
	end
	PromptManager.removePrompt(sId);
	if bRoll then
		tKind.fnPerform(t, sChoice);
	end
end
