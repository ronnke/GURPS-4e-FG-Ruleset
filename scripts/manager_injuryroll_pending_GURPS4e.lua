--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

PENDING_LIST = "injuryrolls";

OOB_MSGTYPE_REMOVE = "injuryrollremove";
OOB_MSGTYPE_FOCUS = "injuryrollfocus";

function onInit()
	OOBManager.registerOOBMsgHandler(InjuryRollPendingManagerGURPS4e.OOB_MSGTYPE_REMOVE, InjuryRollPendingManagerGURPS4e.handleRemove);
	OOBManager.registerOOBMsgHandler(InjuryRollPendingManagerGURPS4e.OOB_MSGTYPE_FOCUS, InjuryRollPendingManagerGURPS4e.handlePendingFocus);
end

--
-- Waiting rolls
--

function getPendingNodes(rActor, sKind)
	local tNodes = {};
	for _,nodePending in ipairs(DB.getChildList(ActorManager.getCTNode(rActor), InjuryRollPendingManagerGURPS4e.PENDING_LIST)) do
		if not sKind or (DB.getValue(nodePending, "kind", "") == sKind) then
			table.insert(tNodes, nodePending);
		end
	end
	return tNodes;
end

function addPending(rActor, rRoll)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT or (ActionInjuryRoll.isOnePending(rRoll.sKind) and (#InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor, rRoll.sKind) > 0)) then
		return;
	end
	local nOrder = 0;
	for _,nodeOther in ipairs(InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor)) do
		nOrder = math.max(nOrder, DB.getValue(nodeOther, "order", 0));
	end
	local nodePending = DB.createChild(DB.createChild(nodeCT, InjuryRollPendingManagerGURPS4e.PENDING_LIST));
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
		local sOwner = not rRoll.bSecret and not bPrivate and not bMalesOnly and ActionInjuryRoll.getActiveOwner(rActor);
		if sOwner then
			Comm.deliverOOBMessage({
				type = InjuryRollPendingManagerGURPS4e.OOB_MSGTYPE_FOCUS,
				sCharacter = ActorManager.getCreatureNodeName(rActor),
				sPendingNode = sPendingNode,
				sCombatant = sCombatant,
			}, sOwner);
		end
	end
	return nodePending;
end

function handlePendingFocus(msgOOB)
	if not Session.IsHost and (msgOOB.sCharacter or "") ~= "" and DB.isOwner(msgOOB.sCharacter) then
		WindowManagerGURPS4e.showPendingAction(msgOOB.sPendingNode, msgOOB.sCombatant, "sub_injuryrolls");
	end
end

function isPendingPrivate(nodePending)
	return DB.getValue(nodePending, "privatechat", 0) == 1;
end

function comparePending(nodePending1, nodePending2)
	local nPriority1 = ActionInjuryRoll.getKindPriority(DB.getValue(nodePending1, "kind", ""));
	local nPriority2 = ActionInjuryRoll.getKindPriority(DB.getValue(nodePending2, "kind", ""));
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
	for _,nodePending in ipairs(InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor, sKind)) do
		DB.deleteNode(nodePending);
	end
end

--
-- Rolling by hand
--

function getPendingRoll(nodePending, bApplyGroinPenalty)
	local bPrivateResult = nodePending and InjuryRollPendingManagerGURPS4e.isPendingPrivate(nodePending);
	if bPrivateResult and not Session.IsHost then
		return nil, nil;
	end
	local sKind = nodePending and DB.getValue(nodePending, "kind", "") or "";
	local rActor = ActionInjuryRoll.isKind(sKind) and ActorManager.resolveActor(DB.getChild(nodePending, "..."));
	if not rActor then
		return nil, nil;
	end
	local bChooseGroinPenalty = (DB.getValue(nodePending, "malesonly", 0) == 1);
	local nMod = DB.getValue(nodePending, "modifier", 0);
	if bChooseGroinPenalty and not bApplyGroinPenalty then
		nMod = 0;
	end
	local rRoll = ActionInjuryRoll.getRoll(rActor, sKind, nMod, DB.getValue(nodePending, "location", ""), bChooseGroinPenalty and bApplyGroinPenalty, bPrivateResult);
	rRoll.sType = ActionInjuryRoll.ACTION_TYPE_MANUAL;
	rRoll.sPendingNode = DB.getPath(nodePending);
	return rActor, rRoll, bChooseGroinPenalty;
end

function getPendingInfo(nodePending)
	local rActor, rRoll, bChooseGroinPenalty = InjuryRollPendingManagerGURPS4e.getPendingRoll(nodePending);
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
		if (sKind == ActionInjuryRoll.KIND_KNOCKDOWN) and (sLocation ~= "") then
			sNote = string.format(Interface.getString("injuryroll_modifier_knockdown"), sLocation);
		elseif sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
			sNote = Interface.getString("injuryroll_modifier_consciousness");
		end
	end
	return {
		sTitle = sTitle,
		sAttribute = rRoll.sTargetDesc,
		sScore = tostring(nScore),
		sModifier = (nMod ~= 0) and string.format("%+d", nMod) or "0",
		sTarget = tostring(nValue),
		sNote = sNote,
		bChooseGroinPenalty = bChooseGroinPenalty,
	};
end

function performPendingRoll(nodePending, bApplyGroinPenalty)
	local rActor, rRoll, bChooseGroinPenalty = InjuryRollPendingManagerGURPS4e.getPendingRoll(nodePending, bApplyGroinPenalty);
	if bChooseGroinPenalty and (not Session.IsHost or bApplyGroinPenalty == nil) then
		return;
	end
	if rRoll then
		if Session.IsHost and Input.isControlPressed() then
			rRoll.sHidden = "1";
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
	if not nodeCT or DB.getName(nodeList) ~= InjuryRollPendingManagerGURPS4e.PENDING_LIST or not CombatManager.isTrackerCT(nodeCT) then
		return;
	end
	local sCombatantPath = CombatManager.getTrackerCombatantPath(CombatManager.getTrackerKeyFromCT(nodeCT));
	if UtilityManager.isPathMatch(DB.getPath(nodeCT), sCombatantPath) then
		return nodePending;
	end
end

function findPlayerPendingNode(sPath)
	local nodePending = InjuryRollPendingManagerGURPS4e.findPendingNode(sPath);
	if not nodePending or InjuryRollPendingManagerGURPS4e.isPendingPrivate(nodePending) then
		return;
	end
	local rActor = ActorManager.resolveActor(DB.getChild(nodePending, "..."));
	local nodeChar = ActorManager.isPC(rActor) and ActorManager.getCreatureNode(rActor);
	if nodeChar and (DB.getOwner(nodeChar) or "") ~= "" then
		return nodePending;
	end
end

function resolvePlayerRequest(msg)
	local node = InjuryRollPendingManagerGURPS4e.findPlayerPendingNode(msg.sPendingNode);
	if not node or DB.getValue(node, "kind", "") ~= msg.sKind then
		return;
	end
	local rActor = ActorManager.resolveActor(DB.getChild(node, "..."));
	if RequestManagerGURPS4e.matchesOwner(rActor, msg.sUser) and ActorManager.getCTNodeName(rActor) == msg.sActor then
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
	ConsciousnessManagerGURPS4e.onPendingRemoved(sCT, sPath);
end

function removePending(nodePending)
	if not nodePending then
		return;
	end
	local sPath = DB.getPath(nodePending);
	if Session.IsHost then
		removePendingNode(InjuryRollPendingManagerGURPS4e.findPendingNode(sPath));
	else
		Comm.deliverOOBMessage({ type = InjuryRollPendingManagerGURPS4e.OOB_MSGTYPE_REMOVE, sPendingNode = sPath,
			sActor = DB.getPath(DB.getChild(nodePending, "...")), sKind = DB.getValue(nodePending, "kind", ""),
			sUser = Session.UserName }, "");
	end
end

function handleRemove(msgOOB)
	if Session.IsHost then
		removePendingNode(InjuryRollPendingManagerGURPS4e.resolvePlayerRequest(msgOOB));
	end
end
