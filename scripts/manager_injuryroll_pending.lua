--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

PENDING_LIST = "injuryrolls";

OOB_MSGTYPE_FOCUS = "injuryrollfocus";

local _tRolled = {};
local _tLapsed = {};

local KIND = "injury";

function onInit()
	OOBManager.registerOOBMsgHandler(InjuryRollPendingManager.OOB_MSGTYPE_FOCUS, InjuryRollPendingManager.handlePendingFocus);
	PromptManager.registerKind(KIND, { fnGetPage = InjuryRollPendingManager.getPage, fnPerform = InjuryRollPendingManager.performPrompt });
end

local function dismissPrompt(node)
	local sPath = DB.getPath(node);
	PromptManager.dismissMatching(function(t) return t.sPendingNode == sPath; end);
end

local function forgetRoll(node)
	_tRolled[DB.getPath(node)] = nil;
end

local function checkCombatant(nodeCT)
	for _,node in ipairs(DB.getChildList(nodeCT, InjuryRollPendingManager.PENDING_LIST)) do
		InjuryRollPendingManager.tryPrompt(node);
	end
end

local function checkExistingPrompts()
	for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
		checkCombatant(nodeCT);
	end
end

function onTabletopInit()
	local sPath = CombatManager.CT_COMBATANT_PATH .. "." .. InjuryRollPendingManager.PENDING_LIST .. ".*";
	if Session.IsHost then
		DB.addHandler(sPath, "onDelete", forgetRoll);
		return;
	end
	local function onFieldChanged(node)
		InjuryRollPendingManager.tryPrompt(DB.getParent(node));
	end
	DB.addHandler(sPath .. ".*", "onAdd", onFieldChanged);
	DB.addHandler(sPath .. ".*", "onUpdate", onFieldChanged);
	local function onCombatantChanged(node)
		checkCombatant(DB.getParent(node));
	end
	for _,sField in ipairs({ "link", "gurpscombatantid" }) do
		local sFieldPath = CombatManager.CT_COMBATANT_PATH .. "." .. sField;
		DB.addHandler(sFieldPath, "onAdd", onCombatantChanged);
		DB.addHandler(sFieldPath, "onUpdate", onCombatantChanged);
	end
	DB.addHandler(sPath, "onDelete", function(node)
		forgetRoll(node);
		dismissPrompt(node);
	end);
	User.addEventHandler("onIdentityActivation", function(_, sUser, bActive)
		if bActive and sUser == Session.UserName then
			checkExistingPrompts();
		end
	end);
	checkExistingPrompts();
end

--
-- Waiting rolls
--

function getRecovery(nodePending)
	local sRecovery = DB.getValue(nodePending, "recovery", "");
	return (sRecovery ~= "") and sRecovery or nil;
end

function getPendingNodes(rActor, sKind, sRecovery)
	local tNodes = {};
	for _,nodePending in ipairs(DB.getChildList(ActorManager.getCTNode(rActor), InjuryRollPendingManager.PENDING_LIST)) do
		if (not sKind or (DB.getValue(nodePending, "kind", "") == sKind)) and
				(not sRecovery or (DB.getValue(nodePending, "recovery", ""):lower() == sRecovery:lower())) then
			table.insert(tNodes, nodePending);
		end
	end
	return tNodes;
end

-- A new check can have the path of the one that was rolled
local function isSameCheck(sKind1, sRecovery1, sKind2, sRecovery2)
	return (sKind1 == sKind2) and ((sRecovery1 or ""):lower() == (sRecovery2 or ""):lower());
end

function addPending(rActor, rRoll)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT or (ActionInjury.isOnePending(rRoll.sKind) and (#InjuryRollPendingManager.getPendingNodes(rActor, rRoll.sKind, rRoll.sRecovery) > 0)) then
		return;
	end
	local nOrder = 0;
	for _,nodeOther in ipairs(InjuryRollPendingManager.getPendingNodes(rActor)) do
		nOrder = math.max(nOrder, DB.getValue(nodeOther, "order", 0));
	end
	local nodePending = DB.createChild(DB.createChild(nodeCT, InjuryRollPendingManager.PENDING_LIST));
	local bPrivate = rRoll.sHidden == "1";
	local bMalesOnly = rRoll.sMalesOnly == "1";
	DB.setValue(nodePending, "privatechat", "number", bPrivate and 1 or 0);
	DB.setValue(nodePending, "order", "number", nOrder + 1);
	DB.setValue(nodePending, "modifier", "number", rRoll.nMod);
	DB.setValue(nodePending, "location", "string", rRoll.sLocation);
	DB.setValue(nodePending, "malesonly", "number", bMalesOnly and 1 or 0);
	DB.setValue(nodePending, "recovery", "string", rRoll.sRecovery or "");
	DB.setValue(nodePending, "kind", "string", rRoll.sKind);
	if InjuryRollPendingManager.isHeldForGM(nodePending) then
		DB.setValue(nodePending, "held", "number", 1);
	end
	local sPendingNode = DB.getPath(nodePending);
	-- Dice of the check it replaces now settle this one
	local tLapsed = _tLapsed[sPendingNode];
	if tLapsed and isSameCheck(tLapsed.sKind, tLapsed.sRecovery, rRoll.sKind, rRoll.sRecovery) then
		_tLapsed[sPendingNode] = nil;
	end
	WindowManagerGURPS4e.showPendingAction(sPendingNode, DB.getPath(nodeCT), "sub_injuryrolls");
	local sOwner = not rRoll.bSecret and not bPrivate and not bMalesOnly and RequestManager.getActiveOwner(rActor);
	if sOwner then
		DB.setValue(nodePending, "promptid", "string", "injury-" .. RequestManager.nextId());
		Comm.deliverOOBMessage({ type = InjuryRollPendingManager.OOB_MSGTYPE_FOCUS, sPendingNode = sPendingNode }, sOwner);
	end
	return nodePending;
end

function handlePendingFocus(msg)
	InjuryRollPendingManager.tryPrompt(DB.findNode(msg.sPendingNode or ""));
end

function tryPrompt(node)
	local sId = node and DB.getValue(node, "promptid", "") or "";
	local nodeCT = sId ~= "" and DB.getChild(node, "...");
	local rActor = nodeCT and ActorManager.resolveActor(nodeCT);
	if Session.IsHost or not rActor then
		return;
	end
	local sCT = DB.getPath(nodeCT);
	local t = {
		sId = sId, sKind = KIND, sPendingNode = DB.getPath(node), sRollKind = DB.getValue(node, "kind", ""),
		sRoller = ActorManager.getCreatureNodeName(rActor), sRollerCT = sCT,
		sRollerID = AbilitySequenceManager.getCombatantId(sCT),
	};
	if InjuryRollPendingManager.getPromptNode(t) and PromptManager.acceptRequest(sId) then
		PromptManager.addPrompt(t, true);
	end
end

function getPromptNode(t)
	local rActor = PromptManager.getRoller(t);
	local node = rActor and DB.findNode(t.sPendingNode);
	if node and DB.getValue(node, "promptid", "") == t.sId and DB.getValue(node, "kind", "") == t.sRollKind
			and ActionInjury.isKind(t.sRollKind) and DB.getChild(node, "modifier")
			and DB.getValue(node, "privatechat", -1) == 0 and DB.getValue(node, "malesonly", -1) == 0
			and not InjuryRollPendingManager.isHeldForGM(node)
			and not CombatManager.isCTHidden(ActorManager.getCTNode(rActor))
			and ActionInjury.getRollMode(rActor, t.sRollKind) == ActionInjury.MODE_MANUAL then
		return node, rActor;
	end
end

function getPage(t)
	local node, rActor = InjuryRollPendingManager.getPromptNode(t);
	local tInfo = node and InjuryRollPendingManager.getPendingInfo(node);
	return tInfo and {
		sTitle = Interface.getString("ct_prompt_injury"), sParticipants = ActorManager.resolveDisplayName(rActor),
		sCheck = tInfo.sTitle, sCheckTooltip = StringManager.append(tInfo.sTitle, tInfo.sNote, "\n"),
		sResult = tInfo.sAttribute .. " " .. tInfo.sTarget, sResultLabel = Interface.getString("ct_prompt_target"),
	};
end

function performPrompt(t)
	local node = InjuryRollPendingManager.getPromptNode(t);
	if node then
		InjuryRollPendingManager.performPendingRoll(node);
	end
end

function isPendingPrivate(nodePending)
	return DB.getValue(nodePending, "privatechat", 0) == 1;
end

function isHeldForGM(nodePending)
	if DB.getValue(nodePending, "held", 0) == 1 then
		return true;
	end
	local rActor = ActorManager.resolveActor(DB.getChild(nodePending, "..."));
	return ActionInjury.getRollMode(rActor, DB.getValue(nodePending, "kind", "")) == ActionInjury.MODE_HOLD;
end

function comparePending(nodePending1, nodePending2)
	local nPriority1 = ActionInjury.getKindPriority(DB.getValue(nodePending1, "kind", ""));
	local nPriority2 = ActionInjury.getKindPriority(DB.getValue(nodePending2, "kind", ""));
	if nPriority1 ~= nPriority2 then
		return nPriority1 > nPriority2;
	end
	local nOrder1, nOrder2 = DB.getValue(nodePending1, "order", 0), DB.getValue(nodePending2, "order", 0);
	if nOrder1 ~= nOrder2 then
		return nOrder1 > nOrder2;
	end
	return DB.getName(nodePending1) > DB.getName(nodePending2);
end

function removePendingKind(rActor, sKind)
	for _,nodePending in ipairs(InjuryRollPendingManager.getPendingNodes(rActor, sKind)) do
		DB.deleteNode(nodePending);
	end
end

--
-- Rolling by hand
--

function getPendingRoll(nodePending, bApplyGroinPenalty)
	local sKind = nodePending and DB.getValue(nodePending, "kind", "") or "";
	local rActor = ActionInjury.isKind(sKind) and ActorManager.resolveActor(DB.getChild(nodePending, "..."));
	if not rActor then
		return nil, nil;
	end
	local bChooseGroinPenalty = (DB.getValue(nodePending, "malesonly", 0) == 1);
	local nMod = DB.getValue(nodePending, "modifier", 0);
	if bChooseGroinPenalty and not bApplyGroinPenalty then
		nMod = 0;
	end
	local rRoll = ActionInjury.getRoll(rActor, sKind, nMod, DB.getValue(nodePending, "location", ""), bChooseGroinPenalty and bApplyGroinPenalty,
			InjuryRollPendingManager.isPendingPrivate(nodePending), InjuryRollPendingManager.getRecovery(nodePending));
	if (rRoll.sHidden == "1") and not Session.IsHost then
		return nil, nil;
	end
	rRoll.sType = ActionInjury.ACTION_TYPE_MANUAL;
	rRoll.sPendingNode = DB.getPath(nodePending);
	return rActor, rRoll, bChooseGroinPenalty;
end

function getPendingInfo(nodePending)
	local rActor, rRoll, bChooseGroinPenalty = InjuryRollPendingManager.getPendingRoll(nodePending);
	if not rRoll then
		return nil;
	end
	local sKind, nMod, nScore, sLocation = rRoll.sKind, rRoll.nMod, rRoll.nTarget, rRoll.sLocation;
	local nValue = ActionsManagerGURPS4e.getRollPreview(rActor, rRoll) or (nScore + nMod);

	local sTitle = string.format(Interface.getString("injuryroll_title_" .. sKind), EffectRecoveryManager.getName(rRoll.sRecovery));
	if sLocation ~= "" then
		sTitle = string.format("%s: %s", sTitle, sLocation);
	end
	local sNote = "";
	if bChooseGroinPenalty then
		sNote = Interface.getString("injuryroll_choose_groin_penalty");
	elseif nMod ~= 0 then
		if (sKind == ActionInjury.KIND_KNOCKDOWN) and (sLocation ~= "") then
			sNote = string.format(Interface.getString("injuryroll_modifier_knockdown"), sLocation);
		elseif sKind == ActionInjury.KIND_CONSCIOUSNESS then
			sNote = Interface.getString("injuryroll_modifier_consciousness");
		end
	end
	return {
		sTitle = sTitle,
		sAttribute = rRoll.sTargetDesc,
		sScore = tostring(nScore),
		sModifier = (nMod ~= 0) and string.format("%+d", nMod) or "0",
		sEffects = nValue == nScore + nMod and "0" or string.format("%+d", nValue - nScore - nMod),
		sTarget = tostring(nValue),
		sNote = sNote,
		bChooseGroinPenalty = bChooseGroinPenalty,
	};
end

-- The database handlers for everything that can change the target of a combatant's checks
function getScoreHandlers(nodeCT, fnChanged)
	local sEffects = DB.getPath(nodeCT, "effects");
	return {
		{ sEffects, "onChildUpdate", fnChanged },
		{ sEffects, "onChildDeleted", fnChanged },
		{ DB.getPath(ActorManager.getCreatureNode(nodeCT) or nodeCT, "attributes"), "onChildUpdate", fnChanged },
	};
end

function performPendingRoll(nodePending, bApplyGroinPenalty, bSecret)
	local rActor, rRoll, bChooseGroinPenalty = InjuryRollPendingManager.getPendingRoll(nodePending, bApplyGroinPenalty);
	if bChooseGroinPenalty and bApplyGroinPenalty == nil then
		return;
	end
	if rRoll then
		if Session.IsHost and (bSecret or Input.isControlPressed()) then
			rRoll.sHidden, rRoll.bSecret = "1", true;
		elseif not Session.IsHost then
			dismissPrompt(nodePending);
		end
		_tRolled[rRoll.sPendingNode] = true;
		ActionsManagerGURPS4e.performAction(nil, rActor, rRoll);
	end
end

function cancelRoll(sPath)
	_tRolled[sPath] = nil;
end

local function matchesAttribute(rRoll, rCheck)
	return EffectQueryManagerGURPS4e.getAttributeTag(rRoll.sTargetDesc) == EffectQueryManagerGURPS4e.getAttributeTag(rCheck.sTargetDesc);
end

function answerFromSheet(rActor, rRoll, bAgain)
	local nodeCT = ActorManager.getCTNode(rActor);
	if rRoll.sKind ~= "ATTRIBUTE" or not nodeCT then
		return false;
	end
	if not Session.IsHost and (not RequestManager.ownsPC(rActor) or CombatManager.isCTHidden(nodeCT)) then
		return false;
	end
	InjuryRollQueueManager.recoverLostRolls();
	local tPending = InjuryRollPendingManager.getPendingNodes(rActor);
	table.sort(tPending, function(a, b) return InjuryRollPendingManager.comparePending(b, a); end);
	for _,nodePending in ipairs(tPending) do
		local _, rCheck = InjuryRollPendingManager.getPendingRoll(nodePending);
		if rCheck and matchesAttribute(rRoll, rCheck) and (bAgain or not _tRolled[rCheck.sPendingNode]) then
			InjuryRollPendingManager.performPendingRoll(nodePending, false, rRoll.bSecret);
			return true;
		end
	end
	return false;
end

function handleDrop(nodePending, draginfo)
	local rSource, rDropped = ActionsManagerGURPS4e.getDroppedCheck(draginfo);
	if not rSource then
		return;
	end
	local rActor, rRoll = InjuryRollPendingManager.getPendingRoll(nodePending);
	if not rRoll or ActorManager.getCreatureNodeName(rSource) ~= ActorManager.getCreatureNodeName(rActor) then
		return;
	end
	if rDropped.sKind ~= "ATTRIBUTE" or not matchesAttribute(rDropped, rRoll) then
		ChatManager.SystemMessage(string.format(Interface.getString("ct_prompt_wrong_check"), rRoll.sTargetDesc, rDropped.sTargetDesc));
	else
		InjuryRollPendingManager.performPendingRoll(nodePending, false, rDropped.bSecret);
	end
	return true;
end

--
-- Removing waiting rolls
--

function findPendingNode(sPath)
	local nodePending = ((sPath or "") ~= "") and DB.findNode(sPath) or nil;
	local nodeList = nodePending and DB.getParent(nodePending);
	local nodeCT = nodeList and DB.getParent(nodeList);
	if not nodeCT or DB.getName(nodeList) ~= InjuryRollPendingManager.PENDING_LIST or not CombatManager.isTrackerCT(nodeCT) then
		return;
	end
	local sCombatantPath = CombatManager.getTrackerCombatantPath(CombatManager.getTrackerKeyFromCT(nodeCT));
	if UtilityManager.isPathMatch(DB.getPath(nodeCT), sCombatantPath) then
		return nodePending;
	end
end

local function findPendingCheck(sPath, sKind, sRecovery)
	local nodePending = InjuryRollPendingManager.findPendingNode(sPath);
	return nodePending and isSameCheck(DB.getValue(nodePending, "kind", ""), InjuryRollPendingManager.getRecovery(nodePending), sKind, sRecovery) and nodePending or nil;
end

function findRolledCheck(sPath, sKind, sRecovery)
	local nodePending = findPendingCheck(sPath, sKind, sRecovery);
	if nodePending then
		return ActorManager.resolveActor(DB.getChild(nodePending, "...")), InjuryRollPendingManager.isPendingPrivate(nodePending);
	end
	local tLapsed = _tLapsed[sPath or ""];
	if tLapsed and isSameCheck(tLapsed.sKind, tLapsed.sRecovery, sKind, sRecovery) and not InjuryRollQueueManager.hasTimedOut(tLapsed.nAt) then
		return ActorManager.resolveActor(tLapsed.sCT), tLapsed.bPrivate;
	end
end

function closeRolledCheck(sPath, sKind, sRecovery)
	local nodePending = findPendingCheck(sPath, sKind, sRecovery);
	if nodePending then
		DB.deleteNode(nodePending);
	else
		_tLapsed[sPath] = nil;
	end
end

function resolvePlayerRequest(msg)
	local rActor, bPrivate = InjuryRollPendingManager.findRolledCheck(msg.sPendingNode, msg.sKind, msg.sRecovery);
	return rActor and not bPrivate and ActorManager.isPC(rActor) and RequestManager.matchesOwner(rActor, msg.sUser)
		and ActorManager.getCTNodeName(rActor) == msg.sActor;
end

function lapsePending(nodePending)
	_tLapsed[DB.getPath(nodePending)] = {
		sKind = DB.getValue(nodePending, "kind", ""), sCT = DB.getPath(DB.getChild(nodePending, "...")),
		sRecovery = InjuryRollPendingManager.getRecovery(nodePending), bPrivate = InjuryRollPendingManager.isPendingPrivate(nodePending), nAt = os.time(),
	};
	DB.deleteNode(nodePending);
end

-- A new recovery roll takes the place of a check left from an earlier turn
function lapseRecovery(rActor, sRecovery)
	for _,nodePending in ipairs(InjuryRollPendingManager.getPendingNodes(rActor, ActionInjury.KIND_RECOVERY, sRecovery)) do
		InjuryRollPendingManager.lapsePending(nodePending);
	end
end

function removePending(nodePending)
	nodePending = Session.IsHost and nodePending and InjuryRollPendingManager.findPendingNode(DB.getPath(nodePending));
	if not nodePending then
		return;
	end
	local sPath = DB.getPath(nodePending);
	local nodeCT = DB.getChild(nodePending, "...");
	local sRecovery = InjuryRollPendingManager.getRecovery(nodePending);
	DB.deleteNode(nodePending);
	ConsciousnessManager.onPendingRemoved(DB.getPath(nodeCT), sPath);
	if sRecovery then
		EffectRecoveryManager.onNotRecovered(ActorManager.resolveActor(nodeCT), sRecovery);
	end
end
