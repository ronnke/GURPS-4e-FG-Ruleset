--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local PROMPT = "gurpsdamageprompt";
local KIND = "damage";
local HOST_QUEUE = "gurps_pendingdamagerolls";
local _tHostPending = {};
local _tAppliedByTarget = {};

local function playerEnabled()
	return not Session.IsHost and AttackResolutionManager.isPCEnabled()
		and (OptionsManager.isOption("PROMPTDMG", "on") or OptionsManager.isOption("PROMPTDMG", "prompt"));
end

function onInit()
	if Session.IsHost then
		GameManager.addEventFunction("onGurpsAttackResolved", DamagePromptManager.onResolved);
		CombatManager.setCustomDeleteCombatantHandler(DamagePromptManager.onCombatantDeleted);
	else
		OOBManager.registerOOBMsgHandler(PROMPT, DamagePromptManager.handlePrompt);
		PromptManager.registerKind(KIND, { fnGetPage = DamagePromptManager.getPage, fnPerform = DamagePromptManager.perform });
	end
end

function getHostList(nodeCT)
	return RequestManager.getHostList(HOST_QUEUE, nodeCT, _tHostPending);
end

local function resolveParticipants(t)
	local rAttacker = RequestManager.getCombatant(t.sRollerCT, t.sRollerID);
	local rDefender = rAttacker and RequestManager.getCombatant(t.sOpponentCT, t.sOpponentID);
	if rDefender then
		return rAttacker, rDefender;
	end
end

local function sendToOwner(t, rAttacker, sOwner)
	Comm.deliverOOBMessage({
		type = PROMPT, sId = t.sId, sUser = sOwner, sHits = t.sHits, sRoller = ActorManager.getCreatureNodeName(rAttacker),
		sRollerCT = t.sRollerCT, sRollerID = t.sRollerID, sOpponentCT = t.sOpponentCT, sOpponentID = t.sOpponentID,
		sAttackType = t.sAttackType, sModePath = t.sModePath, sWeapon = t.sWeapon, sMode = t.sMode,
	}, sOwner);
end

local function returnToOwner(t)
	local rAttacker, rDefender = resolveParticipants(t);
	local sOwner = rAttacker and RequestManager.getActiveOwner(rAttacker);
	if not sOwner then
		return false;
	end
	local sNotice = "damage_prompt_returned_private";
	if not ActionsManagerGURPS4e.isInjuryResultPrivate(rAttacker, rDefender, t.bSecret) then
		sNotice = "damage_prompt_returned";
		sendToOwner(t, rAttacker, sOwner);
	end
	ChatManager.SystemMessage(string.format(Interface.getString(sNotice), sOwner, ActorManager.resolveDisplayName(rAttacker)));
	return true;
end

function answerHost(sPath, bRoll)
	if not Session.IsHost then
		return;
	end
	local t = RequestManager.take(_tHostPending, sPath);
	if t then
		DB.deleteNode(sPath);
		if bRoll and OptionsManager.isOption("PROMPTDMG", "prompt") and not returnToOwner(t) then
			DamagePromptManager.perform(t);
		end
	end
end

local function dismissHost(fn)
	for _,sPath in ipairs(RequestManager.matchingKeys(_tHostPending, fn)) do
		DamagePromptManager.answerHost(sPath, false);
	end
end

function onCombatantDeleted(nodeCT)
	local sPath = DB.getPath(nodeCT);
	_tAppliedByTarget[sPath] = nil;
	dismissHost(function(t) return t.sRollerCT == sPath or t.sOpponentCT == sPath; end);
	DB.deleteNode(DB.getPath(HOST_QUEUE, sPath));
end

function onTabletopInit()
	if Session.IsHost then
		local function onHostOptionChanged()
			local bPrompt = OptionsManager.isOption("PROMPTDMG", "prompt");
			dismissHost(function(t)
				if not bPrompt then
					return true;
				end
				local rAttacker = ActorManager.resolveActor(t.sRollerCT);
				return not rAttacker or not AttackResolutionManager.isEnabled(rAttacker);
			end);
		end
		OptionsManager.registerCallback("PROMPTDMG", onHostOptionChanged);
		OptionsManager.registerCallback("AUTOATTACKRES", onHostOptionChanged);
		return;
	end
	local function onOptionChanged()
		if not AttackResolutionManager.isPCEnabled() or not OptionsManager.isOption("PROMPTDMG", "prompt") then
			PromptManager.dismissKind(KIND);
		end
	end
	OptionsManager.registerCallback("PROMPTDMG", onOptionChanged);
	OptionsManager.registerCallback("AUTOATTACKRES", onOptionChanged);
end

local function getMode(rAttacker, t)
	local nodeActor = DefenseQueueManager.getCombatNode(rAttacker);
	local nodeMode, nodeWeapon = DefenseQueueManager.findWeaponMode(nodeActor, t.sAttackType, t.sModePath);
	if nodeMode and DB.getValue(nodeWeapon, "name", "") == t.sWeapon
			and DB.getValue(nodeMode, "name", "") == t.sMode
			and CharCombatManager.isEntryVisible(nodeActor, nodeWeapon) then
		return nodeMode;
	end
end

function handlePrompt(t)
	if t.sUser ~= Session.UserName or not playerEnabled() or not PromptManager.acceptRequest(t.sId) then
		return;
	end
	t.sKind = KIND;
	if OptionsManager.isOption("PROMPTDMG", "on") then
		DamagePromptManager.perform(t);
	else
		PromptManager.addPrompt(t, true);
	end
end

local function canHostRoll(rAttacker)
	return AttackResolutionManager.isEnabled(rAttacker) and not RequestManager.getActiveOwner(rAttacker)
		and not OptionsManager.isOption("PROMPTDMG", "off");
end

local function canPlayerRoll(t, rAttacker, rDefender)
	return playerEnabled() and PromptManager.getRoller(t) and not ActionsManagerGURPS4e.isInjuryResultPrivate(rAttacker, rDefender);
end

local function getParticipants(t)
	local rAttacker, rDefender = resolveParticipants(t);
	if rAttacker and (Session.IsHost and canHostRoll(rAttacker) or not Session.IsHost and canPlayerRoll(t, rAttacker, rDefender)) then
		return rAttacker, rDefender;
	end
end

local function prepareRolls(t, rAttacker, rDefender)
	if not rAttacker or not rDefender then
		return;
	end
	if Session.IsHost then
		t.bSecret = ActionsManagerGURPS4e.isInjuryResultPrivate(rAttacker, rDefender, t.bSecret);
	end
	local nodeMode = getMode(rAttacker, t);
	local nHits = tonumber(t.sHits);
	if not nodeMode or not nHits or nHits < 1 or nHits % 1 ~= 0 or (nHits > 1 and t.sAttackType ~= "ranged") then
		return;
	end
	if nHits > 1 then
		local nRoF, nMultiplier = ActionRanged.getRateOfFire(nodeMode);
		if nHits > nRoF * nMultiplier then
			return;
		end
	end
	local sDamage = DB.getValue(nodeMode, "damage", "");
	local tRolls = ActionDamage.getRolls(rAttacker, t.sWeapon, t.sMode, sDamage, false, t.sModePath);
	if #tRolls == 0 then
		return;
	end
	return tRolls, nHits;
end

local function damageFormula(tRolls)
	local tParts = {};
	for _,rRoll in ipairs(tRolls) do
		table.insert(tParts, rRoll.sDamage);
	end
	return table.concat(tParts, ", ");
end

local function getTypeLabel(tRolls)
	local sType = tRolls[1].sDamageType or "";
	for _,rRoll in ipairs(tRolls) do
		if (rRoll.sDamageType or "") ~= sType then
			return Interface.getString("ct_prompt_multiple_types");
		end
	end
	return DamageManager.getTypeLabel(sType);
end

local function describeDamage(t, rAttacker, rDefender)
	local tRolls, nHits = prepareRolls(t, rAttacker, rDefender);
	if not tRolls then
		return;
	end
	t.sShownDamage = damageFormula(tRolls);
	local bMultiple = nHits > 1;
	return {
		tRolls = tRolls,
		sTitle = bMultiple and string.format(Interface.getString("damage_prompt_multiple"), nHits) or Interface.getString("damage_prompt_title"),
		sParticipants = string.format(Interface.getString("attack_result_sender"),
			ActorManager.resolveDisplayName(rAttacker), ActorManager.resolveDisplayName(rDefender)),
		sDamage = bMultiple and string.format(Interface.getString("damage_prompt_per_hit"), t.sShownDamage) or t.sShownDamage,
	};
end

function getPage(t)
	local tInfo = describeDamage(t, getParticipants(t));
	return tInfo and {
		sTitle = tInfo.sTitle, sParticipants = tInfo.sParticipants, sWeapon = t.sWeapon, sMode = t.sMode,
		sContext = t.sHits, sContextLabel = Interface.getString("ct_prompt_hits"),
		sResult = t.sShownDamage, sResultTooltip = tInfo.sDamage,
		sResultLabel = Interface.getString(tonumber(t.sHits) > 1 and "ct_prompt_per_hit" or "ct_damage_label_damage"),
	};
end

function matchesRoll(rSource, rTarget, rRoll)
	return rSource and rTarget and rRoll.sDamageSourceID and rRoll.sDamageTargetID
		and ActorManager.getCTNodeName(rTarget) == rRoll.sDamageTarget
		and AbilitySequenceManager.getCombatantId(rRoll.sDamageTarget) == rRoll.sDamageTargetID
		and AbilitySequenceManager.getCombatantId(ActorManager.getCTNodeName(rSource)) == rRoll.sDamageSourceID;
end

function acceptApply(rSource, rTarget, msg)
	local sId = msg.sDamageRollID;
	if type(sId) ~= "string" or not (sId:match("^damage%-%d+%-%d+$") or sId:match("^manual%-ct%d+%-%d+$"))
			or not DamagePromptManager.matchesRoll(rSource, rTarget, msg) then
		return false;
	end
	local tApplied = _tAppliedByTarget[msg.sDamageTarget];
	if not tApplied then
		tApplied = {};
		_tAppliedByTarget[msg.sDamageTarget] = tApplied;
	elseif tApplied[sId] then
		return false;
	end
	tApplied[sId] = true;
	return true;
end

local function rollDamage(t, rAttacker, rDefender)
	local tParts, nHits = prepareRolls(t, rAttacker, rDefender);
	if not tParts or (t.sShownDamage and t.sShownDamage ~= damageFormula(tParts)) then
		if t.sShownDamage then
			ChatManager.SystemMessage(Interface.getString("damage_prompt_changed"));
		end
		return;
	end
	local nParts = #tParts;
	for _ = 2, nHits do
		for nPart = 1, nParts do
			table.insert(tParts, UtilityManager.copyDeep(tParts[nPart]));
		end
	end
	for i,rRoll in ipairs(tParts) do
		if t.bSecret then
			rRoll.bSecret, rRoll.bPrivateResult = true, true;
		end
		rRoll.sDamageTarget = t.sOpponentCT;
		rRoll.sDamageTargetID = t.sOpponentID;
		rRoll.sDamageSourceID = t.sRollerID;
		rRoll.sDamageRollID = t.sId .. "-" .. i;
	end
	ActionsManagerGURPS4e.performMultiAction(nil, rAttacker, "damage", tParts, rDefender);
end

function perform(t)
	rollDamage(t, getParticipants(t));
end

local function queueHost(t, rAttacker, rDefender)
	local tInfo = describeDamage(t, rAttacker, rDefender);
	if not tInfo then
		return;
	end
	_tHostPending[DB.getPath(HOST_QUEUE, t.sRollerCT, t.sId)] = t;
	RequestManager.addHostRow(HOST_QUEUE, t.sRollerCT, t.sId, "sub_damagerolls", {
		summary = tInfo.sTitle .. "  " .. tInfo.sParticipants,
		details = StringManager.append(ActionsManagerGURPS4e.getWeaponLabel(t.sWeapon, t.sMode), tInfo.sDamage, "  "),
		actors = tInfo.sParticipants, weapon = t.sWeapon, mode = t.sMode, hits = tonumber(t.sHits),
		formula = t.sShownDamage, typelabel = getTypeLabel(tInfo.tRolls),
	});
end

function onResolved(tContext)
	if (tContext.nRemainingHits or 0) < 1 or (tContext.sModePath or "") == ""
			or (tContext.sOutcome ~= "hit" and tContext.sOutcome ~= "criticalhit") then
		return;
	end
	local t = {
		sId = "damage-" .. RequestManager.nextId(), sHits = tostring(tContext.nRemainingHits),
		sRollerCT = tContext.sAttacker, sRollerID = AbilitySequenceManager.getCombatantId(tContext.sAttacker),
		sOpponentCT = tContext.sDefender, sOpponentID = AbilitySequenceManager.getCombatantId(tContext.sDefender),
		sAttackType = tContext.sType, sModePath = tContext.sModePath,
		sWeapon = tContext.sWeapon or "", sMode = tContext.sMode or "", bSecret = tContext.bSecret,
	};
	local rAttacker, rDefender = resolveParticipants(t);
	if not rAttacker or not AttackResolutionManager.isEnabled(rAttacker) then
		return;
	end
	local sOwner = RequestManager.getActiveOwner(rAttacker);
	if sOwner then
		if getMode(rAttacker, t) and not ActionsManagerGURPS4e.isInjuryResultPrivate(rAttacker, rDefender, t.bSecret) then
			sendToOwner(t, rAttacker, sOwner);
		end
	elseif OptionsManager.isOption("PROMPTDMG", "prompt") then
		queueHost(t, rAttacker, rDefender);
	elseif OptionsManager.isOption("PROMPTDMG", "on") then
		rollDamage(t, rAttacker, rDefender);
	end
end
