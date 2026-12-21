--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

PENDING_LIST = "injuryrolls";

OOB_MSGTYPE_REMOVE = "injuryrollremove";
OOB_MSGTYPE_FOCUS = "injuryrollfocus";

function onInit()
	OOBManager.registerOOBMsgHandler(InjuryRollPendingManager.OOB_MSGTYPE_REMOVE, InjuryRollPendingManager.handleRemove);
	OOBManager.registerOOBMsgHandler(InjuryRollPendingManager.OOB_MSGTYPE_FOCUS, InjuryRollPendingManager.handlePendingFocus);
end

local function dismissPrompts(node)
	local sPath = DB.getPath(node);
	ContestPromptManager.dismissMatching(function(t)
		return t.bInjury and (t.sPendingNode == sPath or t.sTargetCT == sPath);
	end);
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
	if Session.IsHost then
		return;
	end
	local sPath = CombatManager.CT_COMBATANT_PATH .. "." .. InjuryRollPendingManager.PENDING_LIST .. ".*";
	-- A client can receive the fields in a different order from the host's writes.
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
	DB.addHandler(sPath, "onDelete", dismissPrompts);
	DB.addHandler(CombatManager.CT_COMBATANT_PATH, "onDelete", dismissPrompts);
	User.addEventHandler("onIdentityActivation", function(sIdentity, sUser, bActive)
		if sUser ~= Session.UserName then
			return;
		end
		if bActive then
			checkExistingPrompts();
		else
			ContestPromptManager.dismissMatching(function(t) return t.bInjury and t.sTarget == "charsheet." .. sIdentity; end);
		end
	end);
	checkExistingPrompts();
end

--
-- Waiting rolls
--

function getPendingNodes(rActor, sKind)
	local tNodes = {};
	for _,nodePending in ipairs(DB.getChildList(ActorManager.getCTNode(rActor), InjuryRollPendingManager.PENDING_LIST)) do
		if not sKind or (DB.getValue(nodePending, "kind", "") == sKind) then
			table.insert(tNodes, nodePending);
		end
	end
	return tNodes;
end

function addPending(rActor, rRoll)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT or (ActionInjury.isOnePending(rRoll.sKind) and (#InjuryRollPendingManager.getPendingNodes(rActor, rRoll.sKind) > 0)) then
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
	DB.setValue(nodePending, "kind", "string", rRoll.sKind);
	if Session.IsHost then
		local sPendingNode = DB.getPath(nodePending);
		local sCombatant = DB.getPath(nodeCT);
		WindowManagerGURPS4e.showPendingAction(sPendingNode, sCombatant, "sub_injuryrolls");
		local sOwner = not rRoll.bSecret and not bPrivate and not bMalesOnly and ActionInjury.getActiveOwner(rActor);
		if sOwner then
			local sId = "injury-" .. RequestManager.nextId();
			DB.setValue(nodePending, "promptid", "string", sId);
			Comm.deliverOOBMessage({
				type = InjuryRollPendingManager.OOB_MSGTYPE_FOCUS,
				sId = sId, sUser = sOwner, sKind = rRoll.sKind, sPendingNode = sPendingNode,
				sTarget = ActorManager.getCreatureNodeName(rActor), sTargetCT = sCombatant,
				sTargetID = AbilitySequenceManager.getCombatantId(sCombatant),
			}, sOwner);
		end
	end
	return nodePending;
end

-- The notification is a fast path. The public row can also supply the
-- request after a late identity activation, a missed message or a reconnect.
function handlePendingFocus(msg)
	if Session.IsHost or msg.sUser ~= Session.UserName or not ActionInjury.isKind(msg.sKind)
			or type(msg.sId) ~= "string" or not msg.sId:match("^injury%-%d+$")
			or type(msg.sTargetCT) ~= "string" or not UtilityManager.isPathMatch(msg.sTargetCT, CombatManager.CT_COMBATANT_PATH)
			or type(msg.sPendingNode) ~= "string" or not UtilityManager.isPathMatch(msg.sPendingNode, msg.sTargetCT .. "." .. InjuryRollPendingManager.PENDING_LIST .. ".*")
			or not msg.sTargetID then
		return;
	end
	local rActor = ContestPromptManager.getRoller(msg);
	if not rActor then
		return;
	end
	local sMode = ActionInjury.getRollMode(rActor, msg.sKind);
	if sMode == ActionInjury.MODE_MANUAL then
		local node = DB.findNode(msg.sPendingNode);
		if node and DB.getValue(node, "promptid", "") == msg.sId and DB.getValue(node, "kind", "") == msg.sKind then
			InjuryRollPendingManager.tryPrompt(node);
		end
	elseif sMode == ActionInjury.MODE_ROLL and ContestPromptManager.acceptRequest(msg.sId) then
		-- An automatic throw timed out or could not be made.
		WindowManagerGURPS4e.showPendingAction(msg.sPendingNode, msg.sTargetCT, "sub_injuryrolls");
	end
end

function tryPrompt(node)
	if Session.IsHost or not node then
		return;
	end
	local sId = DB.getValue(node, "promptid", "");
	local sKind = DB.getValue(node, "kind", "");
	if not sId:match("^injury%-%d+$") or not ActionInjury.isKind(sKind)
			or DB.getValue(node, "privatechat", -1) ~= 0 or DB.getValue(node, "malesonly", -1) ~= 0
			or not DB.getChild(node, "modifier") then
		return;
	end
	local nodeCT = DB.getChild(node, "...");
	local rActor = ActorManager.resolveActor(nodeCT);
	if not RequestManager.ownsPC(rActor) then
		return;
	end
	local sCT = DB.getPath(nodeCT);
	local t = {
		bInjury = true, sId = sId, sPendingNode = DB.getPath(node), sKind = sKind,
		sTarget = ActorManager.getCreatureNodeName(rActor), sTargetCT = sCT,
		sTargetID = AbilitySequenceManager.getCombatantId(sCT),
	};
	-- Consume the ID only after the complete row and its owner are available.
	if t.sTargetID and InjuryRollPendingManager.getPromptNode(t) and ContestPromptManager.acceptRequest(sId) then
		ContestPromptManager.queuePrompt(t);
	end
end

function getPromptNode(t)
	local rActor = ContestPromptManager.getRoller(t);
	local node = rActor and DB.findNode(t.sPendingNode);
	if node and DB.getValue(node, "promptid", "") == t.sId and DB.getValue(node, "kind", "") == t.sKind
			and StringManager.contains(User.getActiveIdentities(), DB.getName(ActorManager.getCreatureNode(rActor)))
			and not InjuryRollPendingManager.isPendingPrivate(node) and DB.getValue(node, "malesonly", 0) ~= 1
			and not CombatManager.isCTHidden(ActorManager.getCTNode(rActor))
			and ActionInjury.getRollMode(rActor, t.sKind) == ActionInjury.MODE_MANUAL then
		return node, rActor;
	end
end

function isPendingPrivate(nodePending)
	return DB.getValue(nodePending, "privatechat", 0) == 1;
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
	local bPrivateResult = nodePending and InjuryRollPendingManager.isPendingPrivate(nodePending);
	if bPrivateResult and not Session.IsHost then
		return nil, nil;
	end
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
	local rRoll = ActionInjury.getRoll(rActor, sKind, nMod, DB.getValue(nodePending, "location", ""), bChooseGroinPenalty and bApplyGroinPenalty, bPrivateResult);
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

	local sTitle = Interface.getString("injuryroll_title_" .. sKind);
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

function performPendingRoll(nodePending, bApplyGroinPenalty)
	local rActor, rRoll, bChooseGroinPenalty = InjuryRollPendingManager.getPendingRoll(nodePending, bApplyGroinPenalty);
	if bChooseGroinPenalty and (not Session.IsHost or bApplyGroinPenalty == nil) then
		return;
	end
	if rRoll then
		if Session.IsHost and Input.isControlPressed() then
			rRoll.sHidden = "1";
		elseif not Session.IsHost then
			dismissPrompts(nodePending);
		end
		ActionsManagerGURPS4e.performAction(nil, rActor, rRoll);
	end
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

function findPlayerPendingNode(sPath)
	local nodePending = InjuryRollPendingManager.findPendingNode(sPath);
	if not nodePending or InjuryRollPendingManager.isPendingPrivate(nodePending) then
		return;
	end
	local rActor = ActorManager.resolveActor(DB.getChild(nodePending, "..."));
	local nodeChar = ActorManager.isPC(rActor) and ActorManager.getCreatureNode(rActor);
	if nodeChar and (DB.getOwner(nodeChar) or "") ~= "" then
		return nodePending;
	end
end

function resolvePlayerRequest(msg)
	local node = InjuryRollPendingManager.findPlayerPendingNode(msg.sPendingNode);
	if not node or DB.getValue(node, "kind", "") ~= msg.sKind then
		return;
	end
	local rActor = ActorManager.resolveActor(DB.getChild(node, "..."));
	if RequestManager.matchesOwner(rActor, msg.sUser) and ActorManager.getCTNodeName(rActor) == msg.sActor then
		return node;
	end
end

local function removePendingNode(nodePending)
	if not nodePending then
		return;
	end
	local sPath = DB.getPath(nodePending);
	local sCT = DB.getPath(DB.getChild(nodePending, "..."));
	DB.deleteNode(nodePending);
	ConsciousnessManager.onPendingRemoved(sCT, sPath);
end

function removePending(nodePending)
	if not nodePending then
		return;
	end
	local sPath = DB.getPath(nodePending);
	if Session.IsHost then
		removePendingNode(InjuryRollPendingManager.findPendingNode(sPath));
	else
		Comm.deliverOOBMessage({ type = InjuryRollPendingManager.OOB_MSGTYPE_REMOVE, sPendingNode = sPath,
			sActor = DB.getPath(DB.getChild(nodePending, "...")), sKind = DB.getValue(nodePending, "kind", ""),
			sUser = Session.UserName }, "");
	end
end

function handleRemove(msgOOB)
	if Session.IsHost then
		removePendingNode(InjuryRollPendingManager.resolvePlayerRequest(msgOOB));
	end
end
