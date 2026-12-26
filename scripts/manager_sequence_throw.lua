--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local THROW = "gurpssequencethrow";
local DICE = "gurpssequencedice";
local WITHDRAW = "gurpssequencewithdraw";
local ROLL_TYPE = "followup";
local _tWaiting = {};
local _tThrows = {};

function onInit()
	OOBManager.registerOOBMsgHandler(THROW, SequenceThrowManager.handleThrow);
	OOBManager.registerOOBMsgHandler(DICE, SequenceThrowManager.handleDice);
	OOBManager.registerOOBMsgHandler(WITHDRAW, SequenceThrowManager.handleWithdraw);
	ActionsManager.registerResultHandler(ROLL_TYPE, SequenceThrowManager.onThrown);
	if Session.IsHost then
		Comm.registerSlashHandler("followup", SequenceThrowManager.takeOverOldest);
	end
end

function onTabletopInit()
	if Session.IsHost then
		User.addEventHandler("onLogin", SequenceThrowManager.onUserLogin);
		User.addEventHandler("onIdentityActivation", SequenceThrowManager.onIdentityActivation);
	end
end

--
-- Dice
--

local function isFormula(tDice)
	return (tDice.expr or "") ~= "";
end

local function getDiceTypes(tDice)
	local tTypes = {};
	if isFormula(tDice) then
		for sCount,sDie in tDice.expr:gmatch("(%d*)(%a%d+)") do
			local nCount = tonumber(sCount) or 1;
			if nCount > DiceManagerGURPS4e.SIMPLE_DICE_MAX then
				return {};
			end
			for _ = 1, nCount do
				table.insert(tTypes, sDie);
			end
		end
		return tTypes;
	end
	for i,vDie in ipairs(tDice) do
		tTypes[i] = type(vDie) == "table" and vDie.type or vDie;
	end
	return tTypes;
end

local function readDice(tDice, sValues)
	local tTypes = getDiceTypes(tDice);
	local tValues = StringManager.split(sValues or "", ",", true);
	if #tTypes == 0 or #tValues ~= #tTypes then
		return;
	end
	local tRolled = UtilityManager.copyDeep(tDice);
	for i,sType in ipairs(tTypes) do
		local sSign, sSides = sType:match("^(%-?)%a(%d+)$");
		local nSides, nValue = tonumber(sSides), tonumber(tValues[i]);
		if not nSides or not nValue or nValue % 1 ~= 0 or math.abs(nValue) < 1 or math.abs(nValue) > nSides
				or (not isFormula(tDice) and (nValue < 0) ~= (sSign == "-")) then
			return;
		end
		local tDie = type(tRolled[i]) == "table" and tRolled[i] or { type = sType };
		tDie.result, tDie.value = nValue, nValue;
		tRolled[i] = tDie;
	end
	return tRolled;
end

--
-- GM: requests
--

local function getWaitingIds(fnMatch)
	local tIds = RequestManager.matchingKeys(_tWaiting, fnMatch);
	table.sort(tIds);
	return tIds;
end

local function isCurrent(t)
	return AbilitySequenceManager.getCurrentStep(t.rSource, t.rRoll.sGurpsStep) ~= nil;
end

local function drop(t)
	ActionsManagerGURPS4e.discardRollUses(t.rRoll.sGurpsEffectUse);
end

local function withdraw(sId)
	local t = RequestManager.take(_tWaiting, sId);
	if t then
		Comm.deliverOOBMessage({ type = WITHDRAW, sId = sId }, t.sOwner);
	end
	return t;
end

function withdrawStale()
	for _,sId in ipairs(getWaitingIds(function(t) return not isCurrent(t); end)) do
		drop(withdraw(sId));
	end
end

local function getLabel(rRoll, tTargets)
	local sKind = (rRoll.sDesc or ""):match("^%[[^%]]+%]") or "";
	local sLabel = StringManager.append(sKind, ActionsManagerGURPS4e.getRollLabel(rRoll), " ");
	return ActionsManagerGURPS4e.getTargetPrefix(#tTargets == 1 and tTargets[1] or nil) .. sLabel;
end

function request(rSource, tTargets, rRoll)
	if not Session.IsHost or not rRoll.bGurpsPlayerDice or not ActionsManager.doesRollHaveDice(rRoll) then
		return false;
	end
	local sOwner = AbilitySequenceManager.getStepOwner(rSource, rRoll);
	if not sOwner then
		return false;
	end
	AbilitySequenceManager.updateStepSecrecy(rSource, rRoll);
	if rRoll.bSecret or RequestManager.getActiveOwner(rSource) ~= sOwner then
		return false;
	end
	SequenceThrowManager.withdrawStale();
	local sId = RequestManager.nextId();
	local bFormula = isFormula(rRoll.aDice);
	_tWaiting[sId] = { rSource = rSource, tTargets = tTargets, rRoll = rRoll, sOwner = sOwner };
	Comm.deliverOOBMessage({
		type = THROW, sId = sId, sUser = sOwner, sKind = rRoll.sType, sLabel = getLabel(rRoll, tTargets),
		sFormula = bFormula and rRoll.aDice.expr or nil,
		sDice = not bFormula and table.concat(getDiceTypes(rRoll.aDice), ",") or nil,
		sDamageType = rRoll.sDamageType,
	}, sOwner);
	return true;
end

--
-- GM: replies and takeover
--

local function showTakeover(sOwner)
	ChatManager.SystemMessage(string.format(Interface.getString("gurps_followup_takeover"), sOwner));
end

local function takeOver(sId)
	local t = withdraw(sId);
	if not t then
		return;
	elseif not isCurrent(t) then
		drop(t);
		return;
	end
	AbilitySequenceManager.updateStepSecrecy(t.rSource, t.rRoll);
	RollPresentationManager.present("follow-up takeover", showTakeover, t.sOwner);
	ActionsManager.roll(t.rSource, t.tTargets, t.rRoll, true);
end

function handleDice(msg)
	local t = Session.IsHost and _tWaiting[msg.sId or ""];
	if not t or msg.sUser ~= t.sOwner then
		return;
	end
	if msg.sStop == "1" then
		_tWaiting[msg.sId] = nil;
		drop(t);
		AbilitySequenceManager.cancelManualStep(t.rSource, t.rRoll.sGurpsStep);
		return;
	end
	local tDice = RequestManager.getActiveOwner(t.rSource) == t.sOwner and readDice(t.rRoll.aDice, msg.sDice);
	if not tDice then
		takeOver(msg.sId);
		return;
	end
	_tWaiting[msg.sId] = nil;
	if not isCurrent(t) then
		drop(t);
		return;
	end
	t.rRoll.aDice = tDice;
	if msg.sManual == "1" then
		t.rRoll.sDesc = string.format("%s [%s]", t.rRoll.sDesc, Interface.getString("message_manualroll"));
	end
	AbilitySequenceManager.updateStepSecrecy(t.rSource, t.rRoll);
	ActionsManager.handleResolution(t.rRoll, t.rSource, t.tTargets);
end

function takeOverOldest()
	SequenceThrowManager.withdrawStale();
	local sId = getWaitingIds(function() return true; end)[1];
	if sId then
		takeOver(sId);
	else
		ChatManager.SystemMessage(Interface.getString("gurps_followup_empty"));
	end
end

function onUserLogin(sUser, bActivated)
	if not bActivated then
		for _,sId in ipairs(getWaitingIds(function(t) return t.sOwner == sUser; end)) do
			takeOver(sId);
		end
	end
end

function onIdentityActivation(sIdentity, sUser, bActivated)
	if not bActivated then
		for _,sId in ipairs(getWaitingIds(function(t)
			return t.sOwner == sUser and ActorManager.getCreatureNodeName(t.rSource) == "charsheet." .. sIdentity;
		end)) do
			takeOver(sId);
		end
	end
end

--
-- Player: throwing
--

local function finish(sId, msg)
	if Session.IsHost or not SequenceThrowManager.isRolling(sId) then
		return;
	end
	_tThrows[sId] = false;
	msg.type, msg.sId, msg.sUser = DICE, sId, Session.UserName;
	Comm.deliverOOBMessage(msg, "");
end

function isRolling(sId)
	return _tThrows[sId or ""] == true;
end

function handleThrow(msg)
	if Session.IsHost or msg.sUser ~= Session.UserName or (msg.sId or "") == "" or _tThrows[msg.sId] ~= nil then
		return;
	end
	_tThrows[msg.sId] = true;
	local rRoll = { sType = ROLL_TYPE, sDesc = msg.sLabel or "", aDice = {}, nMod = 0, sGurpsThrow = msg.sId };
	local tTypes = StringManager.split(msg.sDice or "", ",", true);
	if (msg.sFormula or "") ~= "" then
		rRoll.aDice.expr = msg.sFormula;
	elseif msg.sKind == "damage" then
		DiceRollManager.addRollDamageDice(nil, rRoll, tTypes, ActionDamage.getDiceSkinData(msg));
	elseif msg.sKind == "gain" then
		DiceRollManager.addRollHealDice(nil, rRoll, tTypes, {});
	else
		rRoll.aDice = tTypes;
	end
	ActionsManager.roll(nil, {}, rRoll, true);
end

function onThrown(_, _, rRoll)
	local tValues = {};
	for i,vDie in ipairs(rRoll.aDice) do
		tValues[i] = type(vDie) == "table" and tostring(vDie.value or vDie.result or "") or "";
	end
	local sManual = string.format("[%s]", Interface.getString("message_manualroll"));
	finish(rRoll.sGurpsThrow, {
		sDice = table.concat(tValues, ","),
		sManual = (rRoll.sDesc or ""):find(sManual, 1, true) and "1" or nil,
	});
end

function stop(sId)
	finish(sId, { sStop = "1" });
end

function handleWithdraw(msg)
	if not Session.IsHost and (msg.sId or "") ~= "" then
		_tThrows[msg.sId] = false;
	end
end
