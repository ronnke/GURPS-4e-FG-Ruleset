--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local PROMPT = "gurpsdamageprompt";
local HOST_QUEUE = "gurps_pendingdamagerolls";
local _tHostPending = {};
local _tAppliedByTarget = {};
local _nOrder = 0;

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
	end
end

function getHostList(nodeCT)
	return RequestManager.getHostList(HOST_QUEUE, nodeCT, _tHostPending);
end

local function combatant(sPath)
	local rActor = ActorManager.resolveActor(sPath);
	if rActor and ActorManager.getCTNodeName(rActor) == sPath then
		return rActor;
	end
end

local function sendToOwner(t, rAttacker, sOwner)
	t.type, t.sUser = PROMPT, sOwner;
	t.sCharacter = ActorManager.getCreatureNodeName(rAttacker);
	t.bSecret, t.sShownDamage = nil, nil;
	Comm.deliverOOBMessage(t, sOwner);
end

local function returnToOwner(t)
	local rAttacker, rDefender = combatant(t.sAttacker), combatant(t.sDefender);
	local sOwner = rAttacker and rDefender and RequestManager.getActiveOwner(rAttacker);
	if not sOwner then
		return false;
	end
	if AttackResolutionManager.isPublic(rAttacker, rDefender, t.bSecret) then
		sendToOwner(t, rAttacker, sOwner);
	end
	ChatManager.SystemMessage(string.format(Interface.getString("damage_prompt_returned"), sOwner, ActorManager.resolveDisplayName(rAttacker)));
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
	dismissHost(function(t) return t.sAttacker == sPath or t.sDefender == sPath; end);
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
				local rAttacker = ActorManager.resolveActor(t.sAttacker);
				return not rAttacker or not AttackResolutionManager.isEnabled(rAttacker);
			end);
		end
		OptionsManager.registerCallback("PROMPTDMG", onHostOptionChanged);
		OptionsManager.registerCallback("AUTOATTACKRES", onHostOptionChanged);
		return;
	end
	local function onOptionChanged()
		if not AttackResolutionManager.isPCEnabled() or not OptionsManager.isOption("PROMPTDMG", "prompt") then
			ContestPromptManager.dismissMatching(function(t) return t.bDamage; end);
		end
	end
	OptionsManager.registerCallback("PROMPTDMG", onOptionChanged);
	OptionsManager.registerCallback("AUTOATTACKRES", onOptionChanged);
	DB.addHandler(CombatManager.CT_COMBATANT_PATH, "onDelete", function(node)
		local sPath = DB.getPath(node);
		ContestPromptManager.dismissMatching(function(t)
			return t.bDamage and (t.sAttacker == sPath or t.sDefender == sPath);
		end);
	end);
	User.addEventHandler("onIdentityActivation", function(sIdentity, sUser, bActive)
		if not bActive and sUser == Session.UserName then
			ContestPromptManager.dismissMatching(function(t) return t.bDamage and t.sCharacter == "charsheet." .. sIdentity; end);
		end
	end);
end

-- Never trust a mode from another actor, or silently substitute a different
-- weapon if the equipment list changed while the attack was pending.
local function getMode(rAttacker, t)
	local nodeActor = DefenseQueueManager.getCombatNode(rAttacker);
	local nodeMode, nodeWeapon = DefenseQueueManager.findWeaponMode(nodeActor, t.sAttackType, t.sModePath);
	if nodeMode and DB.getValue(nodeWeapon, "name", "") == t.sWeapon
			and DB.getValue(nodeMode, "name", "") == t.sMode
			and CharCombatManager.isEntryVisible(nodeActor, nodeWeapon) then
		return nodeMode;
	end
end

function handlePrompt(msg)
	if not playerEnabled() or msg.sUser ~= Session.UserName
			or type(msg.sId) ~= "string" or not msg.sId:match("^damage%-%d+$")
			or type(msg.sAttacker) ~= "string" or not UtilityManager.isPathMatch(msg.sAttacker, CombatManager.CT_COMBATANT_PATH)
			or type(msg.sDefender) ~= "string" or not UtilityManager.isPathMatch(msg.sDefender, CombatManager.CT_COMBATANT_PATH)
			or type(msg.sModePath) ~= "string" or (msg.sAttackType ~= "melee" and msg.sAttackType ~= "ranged")
			or type(msg.sHits) ~= "string" or not msg.sHits:match("^[1-9]%d*$")
			or not ContestPromptManager.acceptRequest(msg.sId) then
		return;
	end
	local t = {
		bDamage = true, sId = msg.sId, sHits = msg.sHits, sCharacter = msg.sCharacter,
		sAttacker = msg.sAttacker, sAttackerID = msg.sAttackerID,
		sDefender = msg.sDefender, sDefenderID = msg.sDefenderID,
		sAttackType = msg.sAttackType, sModePath = msg.sModePath, sWeapon = msg.sWeapon or "", sMode = msg.sMode or "",
	};
	if OptionsManager.isOption("PROMPTDMG", "on") then
		DamagePromptManager.perform(t);
	else
		ContestPromptManager.queuePrompt(t);
	end
end

local function getParticipants(t)
	if (not Session.IsHost and not playerEnabled())
			or not t.sAttackerID or AbilitySequenceManager.getCombatantId(t.sAttacker) ~= t.sAttackerID
			or not t.sDefenderID or AbilitySequenceManager.getCombatantId(t.sDefender) ~= t.sDefenderID then
		return;
	end
	local rAttacker = combatant(t.sAttacker);
	local rDefender = combatant(t.sDefender);
	if not rAttacker or not rDefender then
		return;
	end
	if Session.IsHost then
		if not AttackResolutionManager.isEnabled(rAttacker) or RequestManager.getActiveOwner(rAttacker)
				or OptionsManager.isOption("PROMPTDMG", "off") then
			return;
		end
	elseif not RequestManager.ownsPC(rAttacker)
			or not RequestManager.matchesOwner(rAttacker, Session.UserName)
			or ActorManager.getCreatureNodeName(rAttacker) ~= t.sCharacter
			or not StringManager.contains(User.getActiveIdentities(), DB.getName(ActorManager.getCreatureNode(rAttacker)))
			or not AttackResolutionManager.isPublic(rAttacker, rDefender) then
		return;
	end
	return rAttacker, rDefender;
end

local function prepareRolls(t, rAttacker, rDefender)
	if not rAttacker or not rDefender then
		return;
	end
	if Session.IsHost then
		t.bSecret = not AttackResolutionManager.isPublic(rAttacker, rDefender, t.bSecret);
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

local function describeDamage(t, rAttacker, rDefender)
	local tRolls, nHits = prepareRolls(t, rAttacker, rDefender);
	if not tRolls then
		return;
	end
	local sTitle = Interface.getString("damage_prompt_title");
	local sActors = string.format(Interface.getString("attack_result_sender"),
		ActorManager.resolveDisplayName(rAttacker), ActorManager.resolveDisplayName(rDefender));
	local sWeapon = ActionsManagerGURPS4e.getWeaponLabel(t.sWeapon, t.sMode);
	local sDamage = damageFormula(tRolls);
	t.sShownDamage = sDamage;
	if nHits > 1 then
		sTitle = string.format(Interface.getString("damage_prompt_multiple"), nHits);
		sDamage = string.format(Interface.getString("damage_prompt_per_hit"), sDamage);
	end
	if Session.IsHost then
		local sType = tRolls[1].sDamageType or "";
		local sLabel = DamageManager.getTypeLabel(sType);
		for _,rRoll in ipairs(tRolls) do
			if (rRoll.sDamageType or "") ~= sType then
				sLabel = Interface.getString("ct_prompt_multiple_types");
				break;
			end
		end
		return sTitle, sActors, sDamage, sWeapon, sLabel;
	end
	return sTitle, sActors, sDamage;
end

-- Check again on landing and on the GM before queuing damage. A tracker
-- path can belong to a different combatant after a manual dice delay.
function matchesRoll(rSource, rTarget, rRoll)
	return rSource and rTarget and rRoll.sDamageSourceID and rRoll.sDamageTargetID
		and ActorManager.getCTNodeName(rTarget) == rRoll.sDamageTarget
		and AbilitySequenceManager.getCombatantId(rRoll.sDamageTarget) == rRoll.sDamageTargetID
		and AbilitySequenceManager.getCombatantId(ActorManager.getCTNodeName(rSource)) == rRoll.sDamageSourceID;
end

-- A burst can produce identical results. Deduplicate by hit component, never
-- by damage value, and only after checking the current combatants.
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
	-- getRolls builds fresh components for the first hit. Only additional
	-- hits need independent copies of the dice and modifiers.
	local nParts = #tParts;
	for hit = 2, nHits do
		for part = 1, nParts do
			table.insert(tParts, UtilityManager.copyDeep(tParts[part]));
		end
	end
	for i,rRoll in ipairs(tParts) do
		if t.bSecret then
			rRoll.bSecret, rRoll.bPrivateResult = true, true;
		end
		rRoll.sDamageTarget = t.sDefender;
		rRoll.sDamageTargetID = t.sDefenderID;
		rRoll.sDamageSourceID = t.sAttackerID;
		rRoll.sDamageRollID = t.sId .. "-" .. i;
	end
	ActionsManagerGURPS4e.performMultiAction(nil, rAttacker, "damage", tParts, rDefender);
end

-- Revalidate a request each time it crosses a client or dialog boundary.
function getDetails(t)
	return describeDamage(t, getParticipants(t));
end

function perform(t)
	rollDamage(t, getParticipants(t));
end

local function queueHost(t, rAttacker, rDefender)
	local sTitle, sActors, sDamage, sWeapon, sLabel = describeDamage(t, rAttacker, rDefender);
	if not sTitle then
		return;
	end
	local nodeList = DB.createNode(DB.getPath(HOST_QUEUE, t.sAttacker));
	local sPath = DB.getPath(nodeList, t.sId);
	_tHostPending[sPath] = t;
	local node = DB.createChild(nodeList, t.sId);
	_nOrder = _nOrder + 1;
	DB.setValue(node, "summary", "string", sTitle .. "  " .. sActors);
	DB.setValue(node, "details", "string", StringManager.append(sWeapon, sDamage, "  "));
	DB.setValue(node, "actors", "string", sActors);
	DB.setValue(node, "weapon", "string", t.sWeapon);
	DB.setValue(node, "mode", "string", t.sMode);
	DB.setValue(node, "hits", "number", tonumber(t.sHits));
	DB.setValue(node, "formula", "string", t.sShownDamage);
	DB.setValue(node, "typelabel", "string", sLabel);
	DB.setValue(node, "order", "number", _nOrder);
	WindowManagerGURPS4e.showPendingAction(sPath, t.sAttacker, "sub_damagerolls");
end

function onResolved(tContext)
	if not Session.IsHost or (tContext.nRemainingHits or 0) < 1
			or (tContext.sOutcome ~= "hit" and tContext.sOutcome ~= "criticalhit")
			or (tContext.sModePath or "") == "" then
		return;
	end
	local rAttacker = combatant(tContext.sAttacker);
	if not rAttacker or not AttackResolutionManager.isEnabled(rAttacker) then
		return;
	end
	local sOwner = RequestManager.getActiveOwner(rAttacker);
	if not sOwner and OptionsManager.isOption("PROMPTDMG", "off") then
		return;
	end
	local rDefender = combatant(tContext.sDefender);
	if not rDefender or (sOwner and not AttackResolutionManager.isPublic(rAttacker, rDefender, tContext.bSecret)) then
		return;
	end
	local t = {
		sId = "damage-" .. RequestManager.nextId(), sHits = tostring(tContext.nRemainingHits),
		sAttacker = tContext.sAttacker, sAttackerID = AbilitySequenceManager.getCombatantId(tContext.sAttacker),
		sDefender = tContext.sDefender, sDefenderID = AbilitySequenceManager.getCombatantId(tContext.sDefender),
		sAttackType = tContext.sType, sModePath = tContext.sModePath,
		sWeapon = tContext.sWeapon or "", sMode = tContext.sMode or "",
	};
	if not t.sAttackerID or not t.sDefenderID then
		return;
	end
	if sOwner then
		if getMode(rAttacker, t) then
			sendToOwner(t, rAttacker, sOwner);
		end
		return;
	end
	t.bSecret = tContext.bSecret;
	if OptionsManager.isOption("PROMPTDMG", "prompt") then
		queueHost(t, rAttacker, rDefender);
	elseif OptionsManager.isOption("PROMPTDMG", "on") then
		rollDamage(t, rAttacker, rDefender);
	end
end
