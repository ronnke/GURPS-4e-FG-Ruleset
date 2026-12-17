--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local OOB_MSGTYPE_ATTACKDROP = "gurps_drop_attack_result";

local QUEUE_ROOT = "gurps_pendingdefenses";
local PLAYER_RESULTS = "gurps_defense_results";
local CHAT_ATTACK_DRAG_TYPE = "gurps_attack_result";
local CHAT_ATTACK_PREFIX = CHAT_ATTACK_DRAG_TYPE .. ":";
local CHAT_ATTACK_METADATA = "gurps_attack";

local _tAttackResults = {};
local _tRolling = {};

function onInit()
	CombatDropManager.setDragTypeDropCallback(CHAT_ATTACK_DRAG_TYPE, DefenseQueueManagerGURPS4e.onChatAttackDrop);
	if Session.IsHost then
		OOBManager.registerOOBMsgHandler(OOB_MSGTYPE_ATTACKDROP, DefenseQueueManagerGURPS4e.handleAttackDrop);
		local sResultPath = DB.getPath("charsheet.*", PLAYER_RESULTS, "*");
		DB.addHandler(sResultPath, "onAdd", DefenseQueueManagerGURPS4e.onPlayerAttackResult);
		DB.addHandler(sResultPath, "onUpdate", DefenseQueueManagerGURPS4e.onPlayerAttackResult);
		CombatManager.setCustomDeleteCombatantHandler(DefenseQueueManagerGURPS4e.onCombatantDeleted);
	end
end

function getQueuePath(nodeCT)
	return DB.getPath(QUEUE_ROOT, DB.getPath(nodeCT));
end

function onCombatantDeleted(nodeCT)
	local sCombatant = DB.getPath(nodeCT);
	for sResult,tAttack in pairs(_tAttackResults) do
		if tAttack.sAttacker == sCombatant then
			_tAttackResults[sResult] = nil;
		else
			tAttack.tDefenders[sCombatant] = nil;
		end
	end
	local sQueue = DefenseQueueManagerGURPS4e.getQueuePath(nodeCT);
	for _,nodePending in ipairs(DB.getChildList(sQueue)) do
		_tRolling[DB.getPath(nodePending)] = nil;
	end
	DB.deleteNode(sQueue);
end

--
-- Attack results
--

local function getAttackerPath(rSource)
	local sAttacker = ActorManager.getCTNodeName(rSource);
	return sAttacker ~= "" and sAttacker or ActorManager.getCreatureNodeName(rSource);
end

local function findWeaponMode(nodeCombatant, sType, sModePath)
	local nodeMode = nodeCombatant and DB.findNode(sModePath);
	local nodeModes = nodeMode and DB.getParent(nodeMode);
	local nodeWeapon = nodeModes and DB.getParent(nodeModes);
	if nodeWeapon and DB.getName(nodeModes) == sType .. "modelist"
		and DB.getPath(DB.getParent(nodeWeapon)) == DB.getPath(nodeCombatant, "combat", sType .. "combatlist") then
		return nodeMode, nodeWeapon;
	end
end

local function getDefenseRequirement(tAttack)
	local nTotal, nTarget = tonumber(tAttack.nTotal), tonumber(tAttack.nTarget);
	if not nTotal or not nTarget or not ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget) then
		return false;
	end
	if not ActionsManagerGURPS4e.isRollCriticalSuccess(nTotal, nTarget) then
		return true;
	end
	local nRapidFireHits = tonumber(tAttack.nRapidFireHits) or 0;
	if nRapidFireHits >= 2 and nRapidFireHits < math.huge then
		return true, math.floor(nRapidFireHits) - 1;
	end
	return false;
end

local function queueAttack(tAttack, sDefender, bPrivate)
	if type(sDefender) ~= "string" or tAttack.tDefenders[sDefender]
		or not UtilityManager.isPathMatch(sDefender, CombatManager.CT_COMBATANT_PATH) then
		return;
	end
	local nodeDefender = DB.findNode(sDefender);
	local rAttacker = ActorManager.resolveActor(tAttack.sAttacker);
	if not nodeDefender or DB.getPath(nodeDefender) ~= sDefender or not rAttacker then
		return;
	end

	local sAttack = ActorManager.getDisplayName(rAttacker) or "";
	local sWeapon = ActionsManagerGURPS4e.getWeaponLabel(tAttack.sWeapon, tAttack.sMode);
	if sWeapon ~= "" then
		sAttack = sAttack ~= "" and (sAttack .. " - " .. sWeapon) or sWeapon;
	end
	if tAttack.nCriticalFollowUpHits then
		sAttack = string.format(Interface.getString("ct_defense_label_critical_burst"),
			sAttack, tAttack.nCriticalFollowUpHits, tAttack.nCriticalFollowUpHits + 1);
	end
	local sCounter = DB.getPath(QUEUE_ROOT, "nextattack");
	local nOrder = DB.getValue(sCounter, 0) + 1;
	DB.setValue(sCounter, "number", nOrder);
	local nodeQueue = DB.createNode(DefenseQueueManagerGURPS4e.getQueuePath(nodeDefender));
	local nodePending = DB.createChild(nodeQueue, string.format("attack-%09d", nOrder));
	tAttack.tDefenders[sDefender] = true;
	DB.setValue(nodePending, "attacker", "string", tAttack.sAttacker);
	DB.setValue(nodePending, "defender", "string", sDefender);
	DB.setValue(nodePending, "privatechat", "number", (tAttack.bSecret or bPrivate) and 1 or 0);
	DB.setValue(nodePending, "attacklabel", "string", sAttack);
	DB.setValue(nodePending, "order", "number", nOrder);
	WindowManagerGURPS4e.showPendingAction(DB.getPath(nodePending), sDefender, "sub_defenses");
end

local function recordAttack(sResult, tAttack, sDefender)
	local bNeedsDefense, nCriticalFollowUpHits = getDefenseRequirement(tAttack);
	if _tAttackResults[sResult] or not bNeedsDefense then
		return;
	end
	tAttack.nCriticalFollowUpHits = nCriticalFollowUpHits;
	tAttack.tDefenders = {};
	_tAttackResults[sResult] = tAttack;
	queueAttack(tAttack, sDefender);
end

local function getAttackDiceTotal(tDice)
	if type(tDice) ~= "table" or #tDice ~= 3 then
		return;
	end
	local nTotal = 0;
	for i = 1, 3 do
		local nDie = tDice[i];
		if type(nDie) ~= "number" or nDie < 1 or nDie > 6 or nDie % 1 ~= 0 then
			return;
		end
		nTotal = nTotal + nDie;
	end
	return nTotal;
end

function onPlayerAttackResult(nodeResult)
	local sData = DB.getValue(nodeResult, "");
	if type(sData) ~= "string" or sData == "" then
		return;
	end
	local sResult = DB.getPath(nodeResult);
	local nodeChar = DB.getChild(nodeResult, "...");
	local sCharacter = DB.getPath(nodeChar);
	local sOwner = DB.getOwner(nodeChar) or "";
	DB.deleteNode(nodeResult);
	if sOwner == "" or _tAttackResults[sResult] then
		return;
	end

	local tResult = Utility.decodeJSON(sData);
	if type(tResult) ~= "table" or (tResult.sType ~= "melee" and tResult.sType ~= "ranged")
		or type(tResult.sModePath) ~= "string" or type(tResult.nTarget) ~= "number" or tResult.nTarget % 1 ~= 0 then
		return;
	end
	local nTotal = getAttackDiceTotal(tResult.tDice);
	local sType = tResult.sType;
	local nodeMode = findWeaponMode(nodeChar, sType, tResult.sModePath);
	if not nTotal or not nodeMode then
		return;
	end
	local rAttacker = type(tResult.sAttacker) == "string" and ActorManager.resolveActor(tResult.sAttacker);
	if not rAttacker or ActorManager.getCreatureNodeName(rAttacker) ~= sCharacter then
		return;
	end
	local rRoll = (sType == "melee" and ActionMelee or ActionRanged).getRoll(rAttacker, DB.getPath(nodeMode));
	local tAttack = {
		sAttacker = getAttackerPath(rAttacker),
		sWeapon = rRoll.sWeapon,
		sMode = rRoll.sMode,
		nTotal = nTotal,
		nTarget = tResult.nTarget,
		nRapidFireHits = sType == "ranged" and ActionRanged.getRapidFireHits(rRoll, nTotal, tResult.nTarget) or nil,
		bSecret = tResult.bSecret == true or CombatManager.isCTHidden(ActorManager.getCTNode(rAttacker)),
	};
	recordAttack(sResult, tAttack, tResult.sDefender);
end

local function submitPlayerAttack(sKey, tAttack, sDefender, rSource, rRoll)
	local nodeChar = ActorManager.isPC(rSource) and ActorManager.getCreatureNode(rSource);
	if not RequestManagerGURPS4e.ownsPC(rSource) then
		return;
	end
	local tDice = {};
	for i,rDie in ipairs(rRoll.aDice) do
		tDice[i] = rDie.value or rDie.result;
	end
	local sData = Utility.encodeJSON({
		sType = rRoll.sType, sModePath = rRoll.sNode, sAttacker = tAttack.sAttacker,
		sDefender = sDefender, nTarget = tAttack.nTarget, tDice = tDice, bSecret = tAttack.bSecret,
	});
	if sData then
		local sPath = DB.getPath(nodeChar, PLAYER_RESULTS, sKey);
		DB.setValue(sPath, "string", sData);
		return sPath;
	end
end

function outputAttackResult(rMessage, rSource, rTarget, rRoll, nTotal, nTarget, nRapidFireHits)
	local tAttack = {
		sAttacker = getAttackerPath(rSource),
		sWeapon = rRoll.sWeapon or "",
		sMode = rRoll.sMode or "",
		nTotal = nTotal,
		nTarget = nTarget,
		nRapidFireHits = nRapidFireHits,
		bSecret = rMessage.secret or rRoll.bTower or false,
	};
	local sResult, sDefender;
	if getDefenseRequirement(tAttack) then
		local sKey = string.format("attack-%d-%d-%s", os.time(), math.random(1, 1000000000), RequestManagerGURPS4e.nextId());
		sDefender = ActorManager.getCTNodeName(rTarget);
		if Session.IsHost then
			sResult = sKey;
		else
			sResult = submitPlayerAttack(sKey, tAttack, sDefender, rSource, rRoll);
		end
	end
	rMessage.type = CHAT_ATTACK_PREFIX .. rRoll.sType .. ":" .. (sResult or "-");
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
	if Session.IsHost and sResult then
		recordAttack(sResult, tAttack, sDefender);
	end
end

--
-- Attacks dropped from chat
--

function onChatDragStart(draginfo)
	local sType, sData = (draginfo.getType() or ""):match("^" .. CHAT_ATTACK_PREFIX .. "(%a+):(.+)$");
	if not sType then
		return false;
	end
	draginfo.setType(CHAT_ATTACK_DRAG_TYPE);
	draginfo.setMetaData(CHAT_ATTACK_METADATA, sData);
	draginfo.setIcon(ActionsManagerGURPS4e.actionIcon({ sType = sType }));
	return true;
end

function onChatAttackDrop(tDrop)
	local rTarget = ActorManager.resolveActor(tDrop.sTargetPath);
	local sResult = tDrop.draginfo.getMetaData(CHAT_ATTACK_METADATA);
	if not rTarget or not sResult then
		return false;
	end
	local sDefender = ActorManager.getCTNodeName(rTarget);
	if Session.IsHost then
		local tAttack = _tAttackResults[sResult];
		if tAttack then
			queueAttack(tAttack, sDefender, tDrop.draginfo.getSecret());
		end
	elseif sResult ~= "-" and sDefender ~= "" then
		Comm.deliverOOBMessage({ type = OOB_MSGTYPE_ATTACKDROP, sResult = sResult, sDefender = sDefender }, "");
	end
	return true;
end

function handleAttackDrop(msg)
	local tAttack = type(msg.sResult) == "string" and _tAttackResults[msg.sResult];
	if tAttack and not tAttack.bSecret then
		queueAttack(tAttack, msg.sDefender);
	end
end

--
-- Pending defenses
--

function getDefender(nodePending)
	return ActorManager.resolveActor(DB.getValue(nodePending, "defender", ""));
end

function getCombatNode(rDefender)
	if ActorManager.isPC(rDefender) then
		return ActorManager.getCreatureNode(rDefender);
	end
	return ActorManager.getCTNode(rDefender);
end

function canOfferWeaponParry(nodeCombatant, nodeWeapon)
	return not ActorManager.isPC(nodeCombatant) or CharCombatManager.isEntryVisible(nodeCombatant, nodeWeapon);
end

local function getPendingWeaponParryRoll(rDefender, sModePath)
	local nodeCombatant = DefenseQueueManagerGURPS4e.getCombatNode(rDefender);
	local nodeMode, nodeWeapon = findWeaponMode(nodeCombatant, "melee", sModePath);
	-- The equipment can change between showing the prompt and clicking a row.
	if nodeMode and DefenseQueueManagerGURPS4e.canOfferWeaponParry(nodeCombatant, nodeWeapon) then
		return ActionDefense.getWeaponParryRoll(nodeMode);
	end
end

local function getPendingRoll(nodePending, sDefense, sModePath)
	local rDefender = DefenseQueueManagerGURPS4e.getDefender(nodePending);
	local nodeCT = ActorManager.getCTNode(rDefender);
	if not nodeCT then
		return nil;
	end
	local rRoll;
	if sModePath then
		rRoll = getPendingWeaponParryRoll(rDefender, sModePath);
	elseif StringManager.contains(ActorManagerGURPS4e.CT_DEFENSES, sDefense) then
		local nTarget = ActorManagerGURPS4e.getBaseDefense(nodeCT, sDefense);
		if nTarget > 0 then
			rRoll = ActionDefense.getRoll(sDefense, nTarget);
		end
	end
	local rAttacker = ActorManager.resolveActor(DB.getValue(nodePending, "attacker", ""));
	return rRoll, rDefender, rAttacker;
end

function getPreview(nodePending, sDefense, sModePath)
	local rRoll, rDefender, rAttacker = getPendingRoll(nodePending, sDefense, sModePath);
	return ActionsManagerGURPS4e.getRollPreviewText(rDefender, rRoll, rAttacker);
end

function performPending(nodePending, sDefense, sModePath)
	if not Session.IsHost or not nodePending then
		return;
	end
	local sPending = DB.getPath(nodePending);
	if _tRolling[sPending] then
		return;
	end
	local rRoll, rDefender, rAttacker = getPendingRoll(nodePending, sDefense, sModePath);
	if not rRoll then
		return;
	end
	rRoll.sPendingDefense = sPending;
	rRoll.bSecret = Input.isControlPressed()
		or ActionsManagerGURPS4e.isInjuryResultPrivate(rDefender, rAttacker, DB.getValue(nodePending, "privatechat", 0) == 1);
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	_tRolling[sPending] = not OptionsManager.isOption("MANUALROLL", "on") or nil;
	local bOK, sError = pcall(ActionsManager.actionDirect, rDefender, rRoll.sType, { rRoll }, { { rAttacker } });
	if not bOK then
		DefenseQueueManagerGURPS4e.cancelPendingRoll(sPending);
		error(sError, 0);
	end
end

function cancelPendingRoll(sPending)
	if Session.IsHost and sPending then
		_tRolling[sPending] = nil;
	end
end

function removePending(nodePending)
	if Session.IsHost and nodePending then
		DefenseQueueManagerGURPS4e.cancelPendingRoll(DB.getPath(nodePending));
		DB.deleteNode(nodePending);
	end
end

function onDefenseResult(rSource, rRoll)
	if not Session.IsHost or not rRoll.sPendingDefense then
		return;
	end
	local nodeCT = ActorManager.getCTNode(rSource);
	local nodePending = DB.findNode(rRoll.sPendingDefense);
	if nodeCT and nodePending and DB.getPath(DB.getParent(nodePending)) == DefenseQueueManagerGURPS4e.getQueuePath(nodeCT) then
		DefenseQueueManagerGURPS4e.removePending(nodePending);
	end
end
