--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local OOB_MSGTYPE_ATTACKDROP = "gurps_drop_attack_result";

local QUEUE_ROOT = "gurps_pendingdefenses";
local PLAYER_RESULTS = "gurps_defense_results";
local SHEET_ATTACKS = "gurps_defense_attackers";
local SHEET_NEWEST_FIRST = "gurps_defense_newestfirst";
local PLAYER_ANSWERS = "gurps_defense_answers";
local CHAT_ATTACK_DRAG_TYPE = "gurps_attack_result";
local CHAT_ATTACK_PREFIX = CHAT_ATTACK_DRAG_TYPE .. ":";
local CHAT_ATTACK_METADATA = "gurps_attack";

local _tAttackResults = {};
local _tResultsByAttacker = {};
local _tReceivedPlayerResults = {};
local _tRolling = {};

function onInit()
	CombatDropManager.setDragTypeDropCallback(CHAT_ATTACK_DRAG_TYPE, DefenseQueueManager.onChatAttackDrop);
	if Session.IsHost then
		OOBManager.registerOOBMsgHandler(OOB_MSGTYPE_ATTACKDROP, DefenseQueueManager.handleAttackDrop);
		local sResultPath = DB.getPath("charsheet.*", PLAYER_RESULTS, "*");
		DB.addHandler(sResultPath, "onAdd", DefenseQueueManager.onPlayerAttackResult);
		DB.addHandler(sResultPath, "onUpdate", DefenseQueueManager.onPlayerAttackResult);
		local sAnswerPath = DB.getPath("charsheet.*", PLAYER_ANSWERS, "*");
		DB.addHandler(sAnswerPath, "onAdd", DefenseQueueManager.onPlayerDefenseResult);
		DB.addHandler(sAnswerPath, "onUpdate", DefenseQueueManager.onPlayerDefenseResult);
		CombatManager.setCustomDeleteCombatantHandler(DefenseQueueManager.onCombatantDeleted);
		OptionsManager.registerCallback("PROMPTDEF", DefenseQueueManager.onHelperChanged);
	end
end

function getQueuePath(nodeCT)
	return DB.getPath(QUEUE_ROOT, DB.getPath(nodeCT));
end

-- The option is the GM's own, so a PC's tracker entry tells the player which waiting attack goes first
local function updateSheetOrder(nodeCT)
	CharManager.setValueIfChanged(nodeCT, SHEET_NEWEST_FIRST, "number", OptionsManager.isOption("PROMPTDEF", "prompt") and 0 or 1);
end

function onHelperChanged()
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		if DB.getChildCount(nodeCT, SHEET_ATTACKS) > 0 then
			updateSheetOrder(nodeCT);
		end
	end
end

function onCombatantDeleted(nodeCT)
	local sCombatant = DB.getPath(nodeCT);
	AttackResolutionManager.onCombatantDeleted(sCombatant);
	local tResults = RequestManager.take(_tResultsByAttacker, sCombatant);
	if tResults then
		for _,sResult in ipairs(tResults) do
			_tAttackResults[sResult] = nil;
		end
	end
	local sQueue = DefenseQueueManager.getQueuePath(nodeCT);
	for _,nodePending in ipairs(DB.getChildList(sQueue)) do
		_tRolling[DB.getPath(nodePending)] = nil;
	end
	DB.deleteNode(sQueue);
	for _,nodeDefender in pairs(CombatManager.getCombatantNodes()) do
		for _,nodePending in ipairs(DB.getChildList(DefenseQueueManager.getQueuePath(nodeDefender))) do
			if DB.getValue(nodePending, "attacker", "") == sCombatant then
				DefenseQueueManager.removePending(nodePending);
			end
		end
		for _,nodeAttack in ipairs(DB.getChildList(nodeDefender, SHEET_ATTACKS)) do
			if DB.getValue(nodeAttack, "") == sCombatant then
				DB.deleteNode(nodeAttack);
			end
		end
	end
end

--
-- Attack results
--

local function getAttackerPath(rSource)
	local sAttacker = ActorManager.getCTNodeName(rSource);
	return sAttacker ~= "" and sAttacker or ActorManager.getCreatureNodeName(rSource);
end

function findWeaponMode(nodeCombatant, sType, sModePath)
	local nodeMode = nodeCombatant and DB.findNode(sModePath);
	local nodeModes = nodeMode and DB.getParent(nodeMode);
	local nodeWeapon = nodeModes and DB.getParent(nodeModes);
	if nodeWeapon and DB.getName(nodeModes) == sType .. "modelist"
		and DB.getPath(DB.getParent(nodeWeapon)) == DB.getPath(nodeCombatant, "combat", sType .. "combatlist") then
		return nodeMode, nodeWeapon;
	end
end

local function prepareAttack(tAttack, sDefender)
	local nTotal, nTarget = tonumber(tAttack.nTotal), tonumber(tAttack.nTarget);
	if not nTotal or not nTarget or not ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget) then
		return;
	end
	if ActionsManagerGURPS4e.isRollCriticalSuccess(nTotal, nTarget) then
		local nRapidFireHits = tonumber(tAttack.nRapidFireHits) or 0;
		if nRapidFireHits >= 2 and nRapidFireHits < math.huge then
			tAttack.nCriticalFollowUpHits = math.floor(nRapidFireHits) - 1;
		end
		tAttack.bUndefendable = not tAttack.nCriticalFollowUpHits;
	end
	-- The hit can be dropped on a defender from chat, unless it is already settled
	if sDefender == "" or not tAttack.bUndefendable then
		tAttack.tDefenders = {};
	end
end

local function remind(rDefender, rAttacker, sWeapon, bPrivate)
	local sAttack = ActorManager.resolveDisplayName(rAttacker);
	if sWeapon ~= "" then
		sAttack = string.format("%s: %s", sAttack, sWeapon);
	end
	local sUser = RequestManager.getActiveOwner(rDefender);
	ActionInjury.deliverRequest(rDefender, AttackResultChat.getSender(rAttacker, rDefender), Interface.getString("defense_message_tag"),
		string.format(Interface.getString("defense_message_request"), sAttack), bPrivate or not sUser, sUser);
end

local function getAttackLabel(tAttack, sAttacker, sWeapon)
	local sAttack = sAttacker;
	if sWeapon ~= "" then
		sAttack = sAttack ~= "" and (sAttack .. " - " .. sWeapon) or sWeapon;
	end
	if tAttack.nCriticalFollowUpHits then
		sAttack = string.format(Interface.getString("ct_defense_label_critical_burst"),
			sAttack, tAttack.nCriticalFollowUpHits, tAttack.nCriticalFollowUpHits + 1);
	end
	return sAttack;
end

local function createPendingDefense(nodeDefender, tAttack, sAttacker, sWeapon, bPrivate)
	local sCounter = DB.getPath(QUEUE_ROOT, "nextattack");
	local nOrder = DB.getValue(sCounter, 0) + 1;
	DB.setValue(sCounter, "number", nOrder);
	local sKey = string.format("attack-%09d", nOrder);
	local nodePending = DB.createChild(DB.createNode(DefenseQueueManager.getQueuePath(nodeDefender)), sKey);
	DB.setValue(nodePending, "attacker", "string", tAttack.sAttacker);
	DB.setValue(nodePending, "defender", "string", DB.getPath(nodeDefender));
	DB.setValue(nodePending, "privatechat", "number", bPrivate and 1 or 0);
	DB.setValue(nodePending, "attacklabel", "string", getAttackLabel(tAttack, sAttacker, sWeapon));
	DB.setValue(nodePending, "attackername", "string", sAttacker);
	DB.setValue(nodePending, "weapon", "string", tAttack.sWeapon or "");
	DB.setValue(nodePending, "mode", "string", tAttack.sMode or "");
	DB.setValue(nodePending, "attacktype", "string", tAttack.sType);
	DB.setValue(nodePending, "hits", "number", math.max(1, math.floor(tAttack.nRapidFireHits or 0)));
	if tAttack.nCriticalFollowUpHits then
		DB.setValue(nodePending, "defendable", "number", tAttack.nCriticalFollowUpHits);
	end
	DB.setValue(nodePending, "order", "number", nOrder);
	return nodePending, sKey;
end

local function applyAttack(tAttack, sDefender, rAttacker, bPrivate)
	if type(sDefender) ~= "string" or not UtilityManager.isPathMatch(sDefender, CombatManager.CT_COMBATANT_PATH) then
		return;
	end
	local sDefenderID;
	if tAttack.tDefenders then
		sDefenderID = AbilitySequenceManager.getCombatantId(sDefender) or sDefender;
		if tAttack.tDefenders[sDefender] == sDefenderID then
			return;
		end
	end
	local nodeDefender = DB.findNode(sDefender);
	local rDefender = nodeDefender and ActorManager.resolveActor(nodeDefender);
	if not rDefender or ActorManager.getCTNodeName(rDefender) ~= sDefender then
		return;
	end
	rAttacker = rAttacker or ActorManager.resolveActor(tAttack.sAttacker);
	if not rAttacker then
		return;
	end
	local bPrivateDefense = ActionsManagerGURPS4e.isInjuryResultPrivate(rAttacker, rDefender, tAttack.bSecret or bPrivate);
	if not tAttack.tDefenders or tAttack.bUndefendable then
		if tAttack.tDefenders and AttackResolutionManager.isEnabled(rAttacker) then
			tAttack.tDefenders[sDefender] = sDefenderID;
		end
		AttackResolutionManager.begin(tAttack, rAttacker, sDefender, bPrivateDefense);
		return;
	end
	local bPC = ActorManager.isPC(rDefender);
	local bSheet = not bPrivateDefense and ActorManager.getCTNode(rAttacker) and (bPC or AttackResolutionManager.isEnabled(rAttacker));
	local bTracker = OptionsManager.isOption("PROMPTDEF", "prompt");
	if not bTracker and not bSheet then
		return;
	end

	local sAttacker = ActorManager.getDisplayName(rAttacker) or "";
	local sWeapon = ActionsManagerGURPS4e.getWeaponLabel(tAttack.sWeapon, tAttack.sMode);
	tAttack.tDefenders[sDefender] = sDefenderID;
	local nodePending, sKey = createPendingDefense(nodeDefender, tAttack, sAttacker, sWeapon, bPrivateDefense);
	AttackResolutionManager.begin(tAttack, rAttacker, sDefender, bPrivateDefense, nodePending);
	if bSheet and bPC then
		updateSheetOrder(nodeDefender);
		DB.setValue(nodeDefender, DB.getPath(SHEET_ATTACKS, sKey), "string", tAttack.sAttacker);
		DefensePromptManager.offer(rDefender, rAttacker, tAttack, sKey);
	end
	if bTracker then
		WindowManagerGURPS4e.showPendingAction(DB.getPath(nodePending), sDefender, "sub_defenses");
	end
	if AttackResolutionManager.isEnabled(rAttacker) then
		RollPresentationManager.present("defense request", remind, rDefender, rAttacker, sWeapon, bPrivateDefense);
	end
end

local function recordAttack(tAttack, sDefender, rAttacker)
	if tAttack.tDefenders then
		_tAttackResults[tAttack.sResult] = tAttack;
		local tResults = _tResultsByAttacker[tAttack.sAttacker];
		if not tResults then
			tResults = {};
			_tResultsByAttacker[tAttack.sAttacker] = tResults;
		end
		table.insert(tResults, tAttack.sResult);
	end
	applyAttack(tAttack, sDefender, rAttacker);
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
	if sOwner == "" or _tReceivedPlayerResults[sResult] then
		return;
	end

	local bOK, tResult = pcall(Utility.decodeJSON, sData);
	if not bOK or type(tResult) ~= "table" or (tResult.sType ~= "melee" and tResult.sType ~= "ranged")
		or type(tResult.sModePath) ~= "string" or type(tResult.nTarget) ~= "number" or tResult.nTarget % 1 ~= 0 then
		return;
	end
	local nTotal = DiceManagerGURPS4e.get3d6Total(tResult.tDice);
	if not nTotal then
		return;
	end
	local sType = tResult.sType;
	local nodeMode, nodeWeapon = DefenseQueueManager.findWeaponMode(nodeChar, sType, tResult.sModePath);
	if not nodeMode then
		return;
	end
	local rAttacker = type(tResult.sAttacker) == "string" and ActorManager.resolveActor(tResult.sAttacker);
	if not rAttacker or ActorManager.getCreatureNodeName(rAttacker) ~= sCharacter then
		return;
	end
	if type(tResult.sDefender) ~= "string" or not tResult.sOriginalSourceID or not tResult.sOriginalTargetID
			or tResult.sOriginalSourceID ~= AbilitySequenceManager.getCombatantId(ActorManager.getCTNodeName(rAttacker))
			or tResult.sOriginalTargetID ~= AbilitySequenceManager.getCombatantId(tResult.sDefender) then
		return;
	end
	local nHits;
	if sType == "ranged" then
		local tStats = ActionRanged.getRapidFireStats(nodeMode);
		if type(tResult.nShotsFired) == "number" then
			tStats.nShotsFired = math.max(0, math.min(math.floor(tResult.nShotsFired), tStats.nRoF));
		end
		nHits = ActionRanged.getRapidFireHits(tStats, nTotal, tResult.nTarget);
	end
	local tAttack = {
		sResult = sResult, sAttacker = getAttackerPath(rAttacker),
		sType = sType, sModePath = tResult.sModePath,
		sWeapon = DB.getValue(nodeWeapon, "name", ""),
		sMode = DB.getValue(nodeMode, "name", ""),
		nTotal = nTotal,
		nTarget = tResult.nTarget,
		nRapidFireHits = nHits,
		bSecret = tResult.bSecret == true or CombatManager.isCTHidden(ActorManager.getCTNode(rAttacker)),
	};
	_tReceivedPlayerResults[sResult] = true;
	prepareAttack(tAttack, tResult.sDefender);
	recordAttack(tAttack, tResult.sDefender, rAttacker);
end

local function getPlayerAttackResult(sKey, tAttack, sDefender, rSource, rRoll)
	if not RequestManager.ownsPC(rSource) then
		return;
	end
	local tDice = DiceManagerGURPS4e.get3d6Faces(rRoll);
	if not tDice then
		return;
	end
	local sData = Utility.encodeJSON({
		sType = rRoll.sType, sModePath = rRoll.sNode, sAttacker = tAttack.sAttacker,
		sDefender = sDefender, nTarget = tAttack.nTarget, tDice = tDice, bSecret = tAttack.bSecret,
		sOriginalSourceID = rRoll.sOriginalSourceID or AbilitySequenceManager.getCombatantId(ActorManager.getCTNodeName(rSource)),
		sOriginalTargetID = rRoll.sOriginalTargetID or AbilitySequenceManager.getCombatantId(sDefender),
		nShotsFired = rRoll.nShotsFired,
	});
	if sData then
		return DB.getPath(ActorManager.getCreatureNode(rSource), PLAYER_RESULTS, sKey), sData;
	end
end

function outputAttackResult(rMessage, rSource, rTarget, rRoll, nTotal, nTarget, nRapidFireHits)
	rTarget = ActionsManagerGURPS4e.getTowerTarget(rSource, rTarget, rRoll);
	if not ActionsManagerGURPS4e.matchesCombatRoll(rSource, rTarget, rRoll) then
		return;
	end
	local bHidden = ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget);
	if bHidden and rMessage then
		rMessage.secret = true;
	end
	local tAttack = {
		sAttacker = getAttackerPath(rSource),
		sType = rRoll.sType, sModePath = rRoll.sNode,
		sWeapon = rRoll.sWeapon or "",
		sMode = rRoll.sMode or "",
		nTotal = nTotal,
		nTarget = nTarget,
		nRapidFireHits = nRapidFireHits,
		bHiddenDice = Session.IsHost and rRoll.bGurpsHiddenDice,
		bSecret = bHidden or ActionsManagerGURPS4e.isPrivateCombatRoll(rRoll, rMessage) or false,
	};
	local sDefender = ActorManager.getCTNodeName(rTarget);
	prepareAttack(tAttack, sDefender);
	local sPlayerData;
	if tAttack.tDefenders or (sDefender ~= "" and AttackResolutionManager.isEnabled(rSource)) then
		local sKey = string.format("attack-%d-%d-%s", os.time(), math.random(1, 1000000000), RequestManager.nextId());
		if Session.IsHost then
			tAttack.sResult = sKey;
		else
			tAttack.sResult, sPlayerData = getPlayerAttackResult(sKey, tAttack, sDefender, rSource, rRoll);
		end
	end
	if rMessage then
		rMessage.type = CHAT_ATTACK_PREFIX .. rRoll.sType .. ":" .. (tAttack.tDefenders and tAttack.sResult or "-");
		RollPresentationManager.presentRoll(rRoll, rMessage);
	end
	ActionsManagerGURPS4e.commitRollUses(rRoll);
	if sPlayerData then
		DB.setValue(tAttack.sResult, "string", sPlayerData);
	elseif Session.IsHost and tAttack.sResult then
		recordAttack(tAttack, sDefender, rSource);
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
			applyAttack(tAttack, sDefender, nil, tDrop.draginfo.getSecret() and not tAttack.bHiddenDice);
		end
	elseif sResult ~= "-" and sDefender ~= "" then
		Comm.deliverOOBMessage({ type = OOB_MSGTYPE_ATTACKDROP, sResult = sResult, sDefender = sDefender }, "");
	end
	return true;
end

function handleAttackDrop(msg)
	local tAttack = type(msg.sResult) == "string" and _tAttackResults[msg.sResult];
	if tAttack and not tAttack.bSecret and not tAttack.bHiddenDice then
		applyAttack(tAttack, msg.sDefender);
	end
end

--
-- Pending defenses
--

function getSheetAttackPath(sDefender, sKey)
	return DB.getPath(sDefender, SHEET_ATTACKS, sKey);
end

-- A PC's public attacks are listed on its tracker entry for the player. The GM's queue lists those on anyone else.
local function getSheetAttackers(nodeCT)
	local tAttackers = {};
	if ActorManager.isPC(nodeCT) then
		for _,nodeAttack in ipairs(DB.getChildList(nodeCT, SHEET_ATTACKS)) do
			tAttackers[DB.getName(nodeAttack)] = DB.getValue(nodeAttack, "");
		end
	elseif Session.IsHost then
		for _,nodePending in ipairs(DB.getChildList(DefenseQueueManager.getQueuePath(nodeCT))) do
			if DB.getValue(nodePending, "privatechat", 0) == 0 then
				tAttackers[DB.getName(nodePending)] = DB.getValue(nodePending, "attacker", "");
			end
		end
	end
	return tAttackers;
end

function isSheetAttackWaiting(rDefender, sKey)
	local nodeCT = ActorManager.getCTNode(rDefender);
	return nodeCT ~= nil and getSheetAttackers(nodeCT)[sKey] ~= nil;
end

local function isNewestFirst(nodeCT)
	if ActorManager.isPC(nodeCT) then
		return (DB.getValue(nodeCT, SHEET_NEWEST_FIRST, 0) == 1);
	end
	return not OptionsManager.isOption("PROMPTDEF", "prompt");
end

-- The GM answers for a hidden defender from the helper, or from the sheet while the helper is off
local function canAnswerFromSheet(nodeCT)
	return not CombatManager.isCTHidden(nodeCT) or (Session.IsHost and not OptionsManager.isOption("PROMPTDEF", "prompt"));
end

function getSheetAttack(rDefender, rTarget)
	local nodeCT = ActorManager.getCTNode(rDefender);
	if not nodeCT or not canAnswerFromSheet(nodeCT) then
		return;
	end
	local sTarget = rTarget and ActorManager.getCTNodeName(rTarget);
	local bNewestFirst = isNewestFirst(nodeCT);
	local sAttacker, sKey;
	for sName,sPath in pairs(getSheetAttackers(nodeCT)) do
		if (not sTarget or sTarget == sPath) and not CombatManager.isCTHidden(sPath) then
			if not bNewestFirst and sAttacker and sAttacker ~= sPath then
				return;
			end
			if not sKey or ((sName > sKey) == bNewestFirst) then
				sAttacker, sKey = sPath, sName;
			end
		end
	end
	local nodeAttacker = sAttacker and DB.findNode(sAttacker);
	if nodeAttacker then
		return rTarget or ActorManager.resolveActor(nodeAttacker), sKey;
	end
end

function getDefender(nodePending)
	return ActorManager.resolveActor(DB.getValue(nodePending, "defender", ""));
end

function getParticipants(nodePending)
	return DefenseQueueManager.getDefender(nodePending), ActorManager.resolveActor(DB.getValue(nodePending, "attacker", ""));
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

-- The database handlers for everything that can change the defender's scores
function getScoreHandlers(rDefender, sAttacker, fnScores, fnParries, fnEffects)
	local nodeCombatant = DefenseQueueManager.getCombatNode(rDefender);
	if not nodeCombatant then
		return {};
	end
	local sCombatant = DB.getPath(nodeCombatant);
	local sWeapons = sCombatant .. ".combat.meleecombatlist";
	local sModes = sWeapons .. ".*.meleemodelist";
	local tHandlers = {
		{ ActorManager.isRecordType(rDefender, "vehicle") and sCombatant or sCombatant .. ".combat", "onChildUpdate", fnScores },
		{ sWeapons, "onChildDeleted", fnParries },
		{ sModes, "onChildDeleted", fnParries },
		{ sCombatant .. ".inventorylist.*.carried", "onUpdate", fnParries },
	};
	for _,sPath in ipairs({ sWeapons, sWeapons .. ".*", sModes, sModes .. ".*" }) do
		table.insert(tHandlers, { sPath, "onChildUpdate", fnParries });
	end
	for _,sCT in ipairs({ ActorManager.getCTNodeName(rDefender), sAttacker }) do
		if sCT ~= "" then
			table.insert(tHandlers, { sCT .. ".effects", "onChildUpdate", fnEffects });
			table.insert(tHandlers, { sCT .. ".effects", "onChildDeleted", fnEffects });
		end
	end
	return tHandlers;
end

local function getScoreText(rDefender, rRoll, rAttacker)
	if not rRoll then
		return;
	end
	-- The attack is known, so the preview must not pick one from the sheet
	rRoll.sPendingDefense = "";
	local nScore = ActionsManagerGURPS4e.getRollPreview(rDefender, rRoll, rAttacker);
	if nScore and not DisabledRollManager.isDisabledAfterEffects(rRoll) then
		return tostring(nScore) .. (rRoll.sParryFlags or "");
	end
end

function updateButtons(w, rDefender, rAttacker)
	local bShown = false;
	for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		local sScore = getScoreText(rDefender, DefenseQueueManager.getDefenseRoll(rDefender, sDefense), rAttacker);
		w[sDefense].setVisible(sScore ~= nil);
		if sScore then
			w[sDefense].setCaption(string.format(Interface.getString("ct_defense_button_score"), Interface.getString("ct_label_" .. sDefense), sScore));
			bShown = true;
		end
	end
	w.defense_row.setVisible(bShown);
end

function updateParryList(w, tRows, rDefender, rAttacker)
	local nodeCombatant = DefenseQueueManager.getCombatNode(rDefender);
	local list = w.weaponparries;
	local tActive, nCount, bSort = {}, 0, false;
	local tWeapons = nodeCombatant and DB.getChildList(nodeCombatant, "combat.meleecombatlist") or {};
	for _,nodeWeapon in ipairs(tWeapons) do
		if DefenseQueueManager.canOfferWeaponParry(nodeCombatant, nodeWeapon) then
			local sWeapon = DB.getValue(nodeWeapon, "name", "");
			for _,nodeMode in ipairs(DB.getChildList(nodeWeapon, "meleemodelist")) do
				local rRoll = ActionDefense.getWeaponParryRoll(nodeMode, sWeapon);
				local sScore = getScoreText(rDefender, rRoll, rAttacker);
				if sScore then
					local sPath = DB.getPath(nodeMode);
					local wRow = tRows[sPath] or list.createWindow();
					tRows[sPath], tActive[sPath] = wRow, true;
					bSort = wRow.setMode(sPath, ActionsManagerGURPS4e.getWeaponLabel(sWeapon, rRoll.sMode), sScore) or bSort;
					nCount = nCount + 1;
				end
			end
		end
	end
	for sPath,wRow in pairs(tRows) do
		if not tActive[sPath] then
			wRow.close();
			tRows[sPath] = nil;
		end
	end
	if bSort then
		list.applySort();
	end
	list.setVisible(nCount > 0);
	w.label_parries.setVisible(nCount > 0);
	return nCount;
end

local function getPendingWeaponParryRoll(rDefender, sModePath)
	local nodeCombatant = DefenseQueueManager.getCombatNode(rDefender);
	local nodeMode, nodeWeapon = DefenseQueueManager.findWeaponMode(nodeCombatant, "melee", sModePath);
	if nodeMode and DefenseQueueManager.canOfferWeaponParry(nodeCombatant, nodeWeapon) then
		return ActionDefense.getWeaponParryRoll(nodeMode);
	end
end

function getDefenseRoll(rDefender, sDefense, sModePath)
	local nodeCT = ActorManager.getCTNode(rDefender);
	if not nodeCT then
		return nil;
	end
	if sModePath then
		return getPendingWeaponParryRoll(rDefender, sModePath);
	elseif StringManager.contains(ActorManagerGURPS4e.CT_DEFENSES, sDefense) then
		local nTarget = ActorManagerGURPS4e.getBaseDefense(nodeCT, sDefense, rDefender);
		if nTarget > 0 then
			return ActionDefense.getRoll(sDefense, nTarget);
		end
	end
end

local function getPendingRoll(nodePending, sDefense, sModePath)
	local rDefender, rAttacker = DefenseQueueManager.getParticipants(nodePending);
	local rRoll = DefenseQueueManager.getDefenseRoll(rDefender, sDefense, sModePath);
	if rRoll then
		rRoll.sPendingDefense = DB.getPath(nodePending);
	end
	return rRoll, rDefender, rAttacker;
end

function getPreview(nodePending, sDefense, sModePath)
	local rRoll, rDefender, rAttacker = getPendingRoll(nodePending, sDefense, sModePath);
	return ActionsManagerGURPS4e.getRollPreviewText(rDefender, rRoll, rAttacker);
end

local function withdrawOffer(nodePending)
	local rDefender = DefenseQueueManager.getDefender(nodePending);
	local sKey = DB.getName(nodePending);
	if DB.findNode(DefenseQueueManager.getSheetAttackPath(DB.getValue(nodePending, "defender", ""), sKey)) then
		DefensePromptManager.withdraw(rDefender, sKey);
	end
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
	rRoll.bSecret = Input.isControlPressed()
		or ActionsManagerGURPS4e.isInjuryResultPrivate(rDefender, rAttacker, DB.getValue(nodePending, "privatechat", 0) == 1);
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	withdrawOffer(nodePending);
	_tRolling[sPending] = true;
	local bOK, sError = pcall(ActionsManager.actionDirect, rDefender, rRoll.sType, { rRoll }, { { rAttacker } });
	if not bOK then
		DefenseQueueManager.cancelPendingRoll(sPending);
		error(sError, 0);
	end
end

function cancelPendingRoll(sPending)
	if Session.IsHost and sPending then
		_tRolling[sPending] = nil;
	end
end

local function closePending(nodePending, rRoll, bAnswered)
	if Session.IsHost and nodePending then
		local sPending = DB.getPath(nodePending);
		withdrawOffer(nodePending);
		DefenseQueueManager.cancelPendingRoll(sPending);
		DB.deleteNode(DefenseQueueManager.getSheetAttackPath(DB.getValue(nodePending, "defender", ""), DB.getName(nodePending)));
		DB.deleteNode(nodePending);
		AttackResolutionManager.finish(sPending, rRoll, bAnswered);
	end
end

function removePending(nodePending)
	closePending(nodePending);
end

function closeHiddenAttacks()
	if not Session.IsHost or OptionsManager.isOption("PROMPTDEF", "prompt") then
		return;
	end
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		for _,nodePending in ipairs(DB.getChildList(DefenseQueueManager.getQueuePath(nodeCT))) do
			if not _tRolling[DB.getPath(nodePending)] then
				closePending(nodePending);
			end
		end
	end
end

function markUndefended(nodePending)
	if nodePending and not _tRolling[DB.getPath(nodePending)] then
		closePending(nodePending, { bUndefended = true }, true);
	end
end

local function finishSheetDefense(nodeCT, sKey, rRoll)
	if not nodeCT or type(sKey) ~= "string" or not sKey:match("^attack%-%d+$") then
		return;
	end
	local sPending = DB.getPath(DefenseQueueManager.getQueuePath(nodeCT), sKey);
	local nodePending = DB.findNode(sPending);
	local sAttacker = getSheetAttackers(nodeCT)[sKey] or "";
	if nodePending and not _tRolling[sPending] and DB.getValue(nodePending, "privatechat", 0) == 0
			and DB.getValue(nodePending, "defender", "") == DB.getPath(nodeCT)
			and sAttacker ~= "" and sAttacker == DB.getValue(nodePending, "attacker", "") then
		closePending(nodePending, rRoll, true);
	end
end

local function sendPlayerAnswer(rSource, sKey, sData)
	if sData then
		DB.setValue(ActorManager.getCreatureNode(rSource), DB.getPath(PLAYER_ANSWERS, sKey), "string", sData);
	end
end

function submitPlayerUndefended(rSource, sKey)
	if RequestManager.ownsPC(rSource) then
		sendPlayerAnswer(rSource, sKey, Utility.encodeJSON({
			sKey = sKey, sDefender = ActorManager.getCTNodeName(rSource), sUser = Session.UserName, bUndefended = true,
		}));
	end
end

local function submitPlayerDefense(rSource, rRoll)
	local sDefender = ActorManager.getCTNodeName(rSource);
	if sDefender == "" or not RequestManager.ownsPC(rSource) then
		return;
	end
	local sAttacker = DB.getValue(DefenseQueueManager.getSheetAttackPath(sDefender, rRoll.sDefenseAttack), "");
	local rAttacker = sAttacker ~= "" and ActorManager.resolveActor(sAttacker);
	if not rAttacker then
		return;
	end
	local sData = sDefender;
	if AttackResolutionManager.isEnabled(rAttacker) then
		if ActionsManagerGURPS4e.isRollSecret(rRoll) then
			return;
		end
		local nTotal, nTarget = ActionsManagerGURPS4e.getCheckValues(rRoll);
		local tDice, nDiceTotal = DiceManagerGURPS4e.get3d6Faces(rRoll);
		if not tDice or nDiceTotal ~= nTotal then
			return;
		end
		sData = Utility.encodeJSON({
			sKey = rRoll.sDefenseAttack, sDefender = sDefender, sUser = Session.UserName,
			sType = rRoll.sType, nTarget = nTarget, tDice = tDice,
		});
	end
	sendPlayerAnswer(rSource, rRoll.sDefenseAttack, sData);
end

function onPlayerDefenseResult(nodeAnswer)
	if not Session.IsHost then
		return;
	end
	local sData = DB.getValue(nodeAnswer, "");
	if sData == "" then
		return;
	end
	local nodeChar = DB.getChild(nodeAnswer, "...");
	local sKey = DB.getName(nodeAnswer);
	DB.deleteNode(nodeAnswer);
	local rDefender = ActorManager.resolveActor(nodeChar);
	local sDefender = ActorManager.getCTNodeName(rDefender);
	local sOwner = DB.getOwner(nodeChar) or "";
	if sOwner == "" or sDefender == "" or type(sData) ~= "string" then
		return;
	end
	if sData == sDefender then
		finishSheetDefense(ActorManager.getCTNode(rDefender), sKey);
		return;
	end
	local bOK, tResult = pcall(Utility.decodeJSON, sData);
	if not bOK or type(tResult) ~= "table" or tResult.sKey ~= sKey
			or tResult.sUser ~= sOwner or tResult.sDefender ~= sDefender then
		return;
	end
	if tResult.bUndefended == true then
		finishSheetDefense(ActorManager.getCTNode(rDefender), sKey, { bUndefended = true });
		return;
	end
	if type(tResult.sType) ~= "string" or not StringManager.contains(ActorManagerGURPS4e.CT_DEFENSES, tResult.sType)
			or type(tResult.nTarget) ~= "number" or tResult.nTarget % 1 ~= 0 then
		return;
	end
	local nTotal = DiceManagerGURPS4e.get3d6Total(tResult.tDice);
	if not nTotal then
		return;
	end
	finishSheetDefense(ActorManager.getCTNode(rDefender), sKey, {
		sType = tResult.sType, nTarget = tResult.nTarget, nMod = 0, nTotal = nTotal,
	});
end

function onDefenseResult(rSource, rRoll)
	if rRoll.bPreview then
		return;
	end
	if rRoll.sDefenseAttack then
		if Session.IsHost then
			finishSheetDefense(ActorManager.getCTNode(rSource), rRoll.sDefenseAttack, rRoll);
		else
			submitPlayerDefense(rSource, rRoll);
		end
		return;
	end
	if not Session.IsHost or not rRoll.sPendingDefense then
		return;
	end
	local nodeCT = ActorManager.getCTNode(rSource);
	local nodePending = DB.findNode(rRoll.sPendingDefense);
	if nodeCT and nodePending and DB.getPath(DB.getParent(nodePending)) == DefenseQueueManager.getQueuePath(nodeCT) then
		closePending(nodePending, rRoll, true);
	end
end
