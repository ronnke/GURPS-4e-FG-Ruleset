--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

ACTION_TYPE = "injuryroll";
ACTION_TYPE_MANUAL = "injuryrollmanual";

OOB_MSGTYPE_RESULT = "injuryrollresult";
OOB_MSGTYPE_USER = "injuryrolluser";

KIND_KNOCKDOWN = "knockdown";
KIND_CONSCIOUSNESS = "consciousness";
KIND_DEATH = "death";
KIND_STUN = "stun";
KIND_MENTALSTUN = "mentalstun";

MODE_ROLL = "roll";
MODE_MANUAL = "manual";
MODE_HOLD = "hold";

OPTION_SCOPE = "AUTOINJROLL";
SCOPE_ALL = "all";
SCOPE_PC = "pc";
SCOPE_NPC = "npc";
OPTION_AUTOMATE_KNOCKDOWN = "INJROLLKD";
OPTION_AUTOMATE_CONSCIOUSNESS = "INJROLLCONSC";
OPTION_AUTOMATE_DEATH = "INJROLLDEATH";
OPTION_AUTOMATE_STUN = "INJROLLSTUN";
OPTION_GRADED_KNOCKDOWN = "KDGRADED";

EFFECT_PHYSICAL_STUN = "Physical Stun";
EFFECT_MENTAL_STUN = "Mental Stun";
EFFECT_PRONE = "Prone";
EFFECT_SUPINE = "Supine";
EFFECT_KNEELING = "Kneeling";
EFFECT_SEATED = "Seated";
EFFECT_CROUCHED = "Crouched";
EFFECT_CRAWLING = "Crawling";
EFFECT_DISARMED = "Disarmed";
EFFECT_UNCONSCIOUS = "Unconscious";
EFFECT_MORTAL_WOUND = "Mortally Wounded";
EFFECT_DEAD = "Dead";
EFFECT_DESTROYED = "Destroyed";
EFFECT_CONSCIOUSNESS = "Consciousness Roll";
TAG_RECOVER = "RECOVER";

local _tKinds = {
	[KIND_KNOCKDOWN] = { sTag = "[KNOCKDOWN]", sIcon = "action_knockdown", sAttribute = "HT", sOption = OPTION_AUTOMATE_KNOCKDOWN, tImmune = { "knockdown" } },
	[KIND_CONSCIOUSNESS] = { sTag = "[CONSCIOUSNESS]", sIcon = "action_consciousness", sAttribute = "HT", sOption = OPTION_AUTOMATE_CONSCIOUSNESS, tImmune = { "consciousness", "consciousness roll", "consciousness rolls", "roll for consciousness", "unconscious" }, bOnePending = true },
	[KIND_DEATH] = { sTag = "[DEATH ROLL]", sIcon = "action_death", sAttribute = "HT", sOption = OPTION_AUTOMATE_DEATH, tImmune = { "death", "dead" } },
	[KIND_STUN] = { sTag = "[PHYSICAL STUN RECOVERY]", sIcon = "action_stun", sAttribute = "HT", sOption = OPTION_AUTOMATE_STUN, sFilter = "stun", bOnePending = true, sStun = EFFECT_PHYSICAL_STUN },
	[KIND_MENTALSTUN] = { sTag = "[MENTAL STUN RECOVERY]", sIcon = "action_stun", sAttribute = "IQ", sOption = OPTION_AUTOMATE_STUN, sFilter = "stun", bOnePending = true, sStun = EFFECT_MENTAL_STUN },
};
local _tKindPriorities = { [KIND_DEATH] = 1, [KIND_KNOCKDOWN] = 2 };
local LAST_PRIORITY = 3;
local _tStunKinds = { KIND_STUN, KIND_MENTALSTUN };
local _tRecoverAttributes = { iq = "IQ", intelligence = "IQ", will = "Will", willpower = "Will" };

local _tAutomateOptions = { OPTION_AUTOMATE_KNOCKDOWN, OPTION_AUTOMATE_CONSCIOUSNESS, OPTION_AUTOMATE_DEATH, OPTION_AUTOMATE_STUN };
local _tRollModes = { on = MODE_ROLL, prompt = MODE_MANUAL };
local _tUserChoices = {};
local _tNewStunRecovery = {};

local _tRaisedPostures = { EFFECT_CROUCHED, EFFECT_KNEELING, EFFECT_SEATED, EFFECT_CRAWLING };

function onInit()
	EffectVarManager.setEffectVar("nInjuryThreshold", { sDBType = "number", sDBField = "injurythreshold" });
	GameManager.addEventFunction("onInjuryPostApply", ActionInjury.onInjuryPostApply);
	GameManager.addEventFunction("onEffectAdd", ActionInjury.onEffectAdd);
	CombatManager.setCustomTurnStart(ActionInjury.onTurnStart);
	CombatManager.setCustomTurnEnd(ActionInjury.onTurnEnd);
	for _,sType in ipairs({ ActionInjury.ACTION_TYPE, ActionInjury.ACTION_TYPE_MANUAL }) do
		ActionsManagerGURPS4e.registerRollHandlers(sType, ActionInjury.modRoll, ActionInjury.onRoll);
	end
	OOBManager.registerOOBMsgHandler(ActionInjury.OOB_MSGTYPE_RESULT, ActionInjury.handleResult);
	OOBManager.registerOOBMsgHandler(ActionInjury.OOB_MSGTYPE_USER, ActionInjury.handleUserChoices);

	if not Session.IsHost then
		for _,sOption in ipairs(_tAutomateOptions) do
			OptionsManager.registerCallback(sOption, ActionInjury.sendUserChoices);
		end
	end
end

function onTabletopInit()
	if Session.IsHost then
		User.addEventHandler("onLogin", function(sUser, bActive)
			if not bActive then
				_tUserChoices[sUser] = nil;
			end
		end);
	else
		ActionInjury.sendUserChoices();
	end
end

--
-- Kinds of roll
--

function isKind(sKind)
	return _tKinds[sKind or ""] ~= nil;
end

function isOnePending(sKind)
	return _tKinds[sKind].bOnePending == true;
end

function getStunEffect(sKind)
	local tKind = _tKinds[sKind or ""];
	return tKind and tKind.sStun;
end

function getKindPriority(sKind)
	return _tKindPriorities[sKind] or LAST_PRIORITY;
end

--
-- Who is rolled for
--

function sendUserChoices()
	local msgOOB = { type = ActionInjury.OOB_MSGTYPE_USER, user = Session.UserName };
	for _,sOption in ipairs(_tAutomateOptions) do
		msgOOB[sOption] = OptionsManager.getOption(sOption);
	end
	Comm.deliverOOBMessage(msgOOB, "");
	PromptManager.dismissMatching(function(t)
		return t.sRollKind and msgOOB[_tKinds[t.sRollKind].sOption] ~= "prompt";
	end);
end

function handleUserChoices(msgOOB)
	if not Session.IsHost or ((msgOOB.user or "") == "") then
		return;
	end
	local tChoices = {};
	for _,sOption in ipairs(_tAutomateOptions) do
		tChoices[sOption] = _tRollModes[msgOOB[sOption]];
	end
	_tUserChoices[msgOOB.user] = tChoices;
end

function getUserChoices(rActor)
	local sOwner = RequestManager.getActiveOwner(rActor);
	return sOwner and (_tUserChoices[sOwner] or {});
end

function isInScope(rActor)
	local sScope = OptionsManager.getOption(ActionInjury.OPTION_SCOPE);
	if ActorManager.isPC(rActor) then
		return sScope == ActionInjury.SCOPE_ALL or sScope == ActionInjury.SCOPE_PC;
	end
	return (sScope == ActionInjury.SCOPE_ALL or sScope == ActionInjury.SCOPE_NPC) and ActorManager.isRecordType(rActor, "npc");
end

function getRollMode(rActor, sKind)
	local sOption = _tKinds[sKind].sOption;
	local tChoices = Session.IsHost and ActionInjury.getUserChoices(rActor);
	if tChoices then
		return tChoices[sOption] or ActionInjury.MODE_HOLD;
	end
	return _tRollModes[OptionsManager.getOption(sOption)] or (not Session.IsHost and ActionInjury.MODE_HOLD) or nil;
end

function isCombatant(rActor)
	return (rActor ~= nil) and (ActorManager.getCTNode(rActor) ~= nil);
end

function resolveCombatant(v)
	local rActor = ActorManager.resolveActor(v);
	return ActionInjury.isCombatant(rActor) and rActor or nil;
end

local function isCharacterOrNPC(rActor)
	return ActorManager.isPC(rActor) or ActorManager.isRecordType(rActor, "npc");
end

function isCombatantInScope(rActor)
	return Session.IsHost and ActionInjury.isCombatant(rActor) and ActionInjury.isInScope(rActor);
end

function getCombatantMode(rActor, sKind)
	if not ActionInjury.isCombatantInScope(rActor) then
		return nil;
	end
	return ActionInjury.getRollMode(rActor, sKind);
end

--
-- Combatant state
--

function hasEffect(rActor, sName)
	return #EffectManagerGURPS4e.getEffectNodesByName(rActor, sName, true) > 0;
end

local function addOutcomeCondition(rActor, sCondition)
	EffectManagerGURPS4e.addAutoCondition(rActor, sCondition, nil, true);
end

local function isImmuneToCondition(rActor, sCondition)
	return EffectQueryManagerGURPS4e.isImmuneToEffect(rActor, { sName = sCondition });
end

local function fall(rActor)
	if isImmuneToCondition(rActor, ActionInjury.EFFECT_PRONE) or
			ActionInjury.hasEffect(rActor, ActionInjury.EFFECT_PRONE) or ActionInjury.hasEffect(rActor, ActionInjury.EFFECT_SUPINE) then
		return;
	end
	for _,sPosture in ipairs(_tRaisedPostures) do
		EffectManagerGURPS4e.removeEffectsByName(rActor, sPosture);
	end
	addOutcomeCondition(rActor, ActionInjury.EFFECT_PRONE);
end

function isImmune(rActor, sKind)
	local tWords = _tKinds[sKind].tImmune;
	return (tWords ~= nil) and EffectQueryManagerGURPS4e.hasImmunity(rActor, tWords);
end

local function hasConditionEffect(rActor, sEffect)
	return (rActor ~= nil) and EffectManager.hasCondition(rActor, sEffect, { bIgnoreExpire = true });
end

local function hasDeathEffect(rActor)
	return hasConditionEffect(rActor, ActionInjury.EFFECT_DEAD) or hasConditionEffect(rActor, ActionInjury.EFFECT_DESTROYED);
end

function isDead(rActor)
	if hasDeathEffect(rActor) then
		return true;
	end
	local _, sStatus = ActorManagerGURPS4e.getInjuryPercent(rActor);
	local bDestroyed = (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED);
	if bDestroyed and not isImmuneToCondition(rActor, ActionInjury.EFFECT_DESTROYED) then
		return true;
	end
	return (bDestroyed or (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DEAD)) and not ActionInjury.isImmune(rActor, ActionInjury.KIND_DEATH);
end

function isDown(rActor)
	if ActionInjury.isDead(rActor) or hasConditionEffect(rActor, ActionInjury.EFFECT_MORTAL_WOUND) or hasConditionEffect(rActor, ActionInjury.EFFECT_UNCONSCIOUS) then
		return true;
	end
	local _, sFatigueStatus = ActorManagerGURPS4e.getFatiguePercent(rActor);
	return (sFatigueStatus == ActorManagerGURPS4e.STATUS_FATIGUE_UNCONSCIOUS);
end

function isRollNeeded(rActor, sKind)
	if sKind == ActionInjury.KIND_DEATH then
		return not ActionInjury.isDead(rActor);
	end
	return not ActionInjury.isDown(rActor);
end

--
-- When a roll is due
--

local function updateDeathEffect(rActor, sEffect, nLine, nAfter, bCanHave, sMessageRes, bPrivateResult)
	local nodeThreshold;
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, sEffect)) do
		if EffectVarManager.getEffectVarFromNode(nodeEffect, "nInjuryThreshold", 0) == nLine then
			if nAfter < nLine then
				EffectManager.removeEffectByNode(rActor, nodeEffect);
			else
				nodeThreshold = nodeEffect;
			end
		end
	end
	if (nAfter < nLine) or not bCanHave or ActionInjury.hasEffect(rActor, sEffect) then
		return false;
	end

	local rEffect = EffectManagerGURPS4e.getConditionEffect(sEffect);
	rEffect.bSkipAnnounce = true;
	if nodeThreshold then
		EffectManagerGURPS4e.reactivateEffect(rActor, nodeThreshold, rEffect);
	else
		rEffect.nInjuryThreshold = nLine;
		EffectManager.addEffectByTable(rActor, rEffect);
	end
	if sMessageRes then
		RollPresentationManager.present("injury threshold", ActionInjury.deliverMessage, rActor, Interface.getString(sMessageRes),
			bPrivateResult or EffectManager.isGMEffect(rActor, nodeThreshold), nil, nil, ActorManager.resolveDisplayName(rActor));
	end
	fall(rActor);
	ActionInjury.removeUnneededPending(rActor);
	return true;
end

function applyDeathByInjury(rActor, nLostAfter, bPrivateResult)
	if not Session.IsHost or not ActionInjury.isCombatant(rActor) then
		return false;
	end
	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	if isCharacterOrNPC(rActor) then
		local bAutomatic = InjuryManager.hasAutoConditions();
		local nAfter = InjuryManager.getMultiplesBelowZero(nHP, nLostAfter);
		local bDestroyed = updateDeathEffect(rActor, ActionInjury.EFFECT_DESTROYED, InjuryManager.DESTROYED_MULTIPLE, nAfter,
			bAutomatic and (nAfter >= InjuryManager.DESTROYED_MULTIPLE) and not isImmuneToCondition(rActor, ActionInjury.EFFECT_DESTROYED),
			"injuryroll_message_destroyed", bPrivateResult);
		updateDeathEffect(rActor, ActionInjury.EFFECT_DEAD, InjuryManager.DEATH_MULTIPLE, nAfter,
			bAutomatic and (nAfter >= InjuryManager.DEATH_MULTIPLE) and not ActionInjury.isImmune(rActor, ActionInjury.KIND_DEATH),
			(not bDestroyed) and "injuryroll_message_dead" or nil, bPrivateResult);
	end
	if hasDeathEffect(rActor) then
		ActionInjury.removeUnneededPending(rActor);
		return true;
	end
	return false;
end

function onInjuryPostApply(_, rTarget, tApplyData)
	if (tApplyData.sPool ~= "HP") or (tApplyData.nDelta <= 0) or ActorManager.isRecordType(rTarget, "vehicle") then
		return;
	end
	if not tApplyData.bPayment then
		InjuryManager.applyShock(rTarget, tApplyData.nDelta);
	end
	ActionInjury.onInjury(rTarget, tApplyData.nBefore, tApplyData.nDelta, tApplyData.tHit, tApplyData.bPrivateResult);
end

function onInjury(rActor, nLostBefore, nInjury, tWound, bPrivateResult)
	InjuryRollQueueManager.recoverLostRolls();
	local nLostAfter = nLostBefore + nInjury;
	local bDead = ActionInjury.applyDeathByInjury(rActor, nLostAfter, bPrivateResult);
	local nHP = ActionInjury.isCombatantInScope(rActor) and ActorManagerGURPS4e.getHitPoints(rActor) or 0;
	if bDead or (nHP <= 0) then
		return;
	end

	if not ActionInjury.isImmune(rActor, ActionInjury.KIND_DEATH) then
		local nChecks = InjuryManager.getDeathChecks(nHP, nLostBefore, nLostAfter);
		for _ = 1, nChecks do
			ActionInjury.request(rActor, ActionInjury.KIND_DEATH, 0, nil, nil, bPrivateResult);
		end
	end

	if tWound and not ActionInjury.isDown(rActor) and not ActionInjury.isImmune(rActor, ActionInjury.KIND_KNOCKDOWN) then
		local tWoundEffects = InjuryManager.getWoundEffects({
			sHitLocation = tWound.sHitLocation or "",
			sInjuryTolerance = tWound.sInjuryTolerance or "",
			sDamageType = tWound.sDamageType or "",
			tPools = tWound.tPools,
			nBurnInjury = tWound.nBurnInjury,
			sBurnLocation = tWound.sBurnLocation,
			nInjury = nInjury,
			nHP = nHP,
		});
		if tWoundEffects.nKnockdown then
			ActionInjury.request(rActor, ActionInjury.KIND_KNOCKDOWN,
				tWoundEffects.nKnockdown, tWoundEffects.sLocation, tWoundEffects.bMalesOnly, bPrivateResult);
		end
	end

	InjuryRollQueueManager.startQueue(rActor);
end

local function lapseStunRecovery(rActor, sKind)
	local nodePending = InjuryRollPendingManager.getPendingNodes(rActor, sKind)[1];
	if nodePending and InjuryRollPendingManager.isHeldForGM(nodePending) then
		local bPrivate = InjuryRollPendingManager.isPendingPrivate(nodePending);
		InjuryRollPendingManager.lapsePending(nodePending);
		RollPresentationManager.present("injury reminder", ActionInjury.deliverRequest, rActor, ActorManager.resolveDisplayName(rActor), _tKinds[sKind].sTag,
			string.format(Interface.getString("injuryroll_message_lapsed"), Interface.getString("injuryroll_result_" .. sKind .. "_remains")), bPrivate, RequestManager.getActiveOwner(rActor));
	end
end

function onTurnStart(nodeCT)
	if _tNewStunRecovery[DB.getPath(nodeCT)] then
		return;
	end
	local rActor = ActorManager.resolveActor(nodeCT);
	for _,sKind in ipairs(_tStunKinds) do
		lapseStunRecovery(rActor, sKind);
	end
end

function onTurnEnd()
	_tNewStunRecovery = {};
end

function onActorEndTurn(rActor)
	InjuryRollQueueManager.recoverLostRolls();
	if not ActionInjury.isCombatantInScope(rActor) then
		return;
	end
	for _,sKind in ipairs(_tStunKinds) do
		if not ActionInjury.hasEffect(rActor, _tKinds[sKind].sStun) or ActionInjury.isDown(rActor) then
			InjuryRollPendingManager.removePendingKind(rActor, sKind);
		else
			lapseStunRecovery(rActor, sKind);
			_tNewStunRecovery[ActorManager.getCTNodeName(rActor)] = true;
			ActionInjury.request(rActor, sKind, 0);
		end
	end
	InjuryRollQueueManager.startQueue(rActor);
end

function onEffectAdd(rActor)
	if Session.IsHost and hasDeathEffect(rActor) then
		ActionInjury.removeUnneededPending(rActor);
	end
end

function onHitPointsChanged(nodeActor)
	local rActor = Session.IsHost and ActionInjury.resolveCombatant(nodeActor);
	if not rActor then
		return;
	end
	ConsciousnessManager.onHitPointsChanged(rActor);
	if not InjuryManager.isApplyingHPInjury(rActor) then
		ActionInjury.applyDeathByInjury(rActor, ActorManagerGURPS4e.getInjury(rActor));
	end
end

--
-- Rolls and reminders
--

local function getKindAttribute(rActor, sKind)
	local tKind = _tKinds[sKind];
	if sKind == ActionInjury.KIND_MENTALSTUN then
		local sPattern = "^%s*" .. ActionInjury.TAG_RECOVER .. "%s*:%s*(%a+)%s*$";
		for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, tKind.sStun, true)) do
			for _,sComp in ipairs(EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))) do
				local sAttribute = _tRecoverAttributes[(sComp:upper():match(sPattern) or ""):lower()];
				if sAttribute then
					return sAttribute;
				end
			end
		end
	end
	return tKind.sAttribute;
end

local function getAttribute(rActor, sAttribute)
	local vScore = EffectAmountManager.getAttributeScore(ActorManager.getCreatureNode(rActor), sAttribute);
	return ActionsManagerGURPS4e.getRollTargetNumber({ nTarget = vScore });
end

function isSecret(rActor)
	if CombatManager.isCTHidden(ActorManager.getCTNode(rActor)) then
		return true;
	end
	if ActorManager.isPC(rActor) then
		return false;
	end
	return OptionsManager.isOption("REVL", "off");
end

function getRoll(rActor, sKind, nMod, sLocation, bMalesOnly, bPrivateResult)
	local sAttribute = getKindAttribute(rActor, sKind);
	local rRoll = ActionsManagerGURPS4e.build3d6Roll(ActionInjury.ACTION_TYPE,
			_tKinds[sKind].sTag, sAttribute, getAttribute(rActor, sAttribute), nMod);
	rRoll.sKind = sKind;
	rRoll.sLocation = sLocation or "";
	if bMalesOnly then
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc, Interface.getString("injuryroll_note_malesonly"));
		rRoll.sMalesOnly = "1";
	end
	if bPrivateResult then
		rRoll.sHidden = "1";
	end
	if bPrivateResult or ActionInjury.isSecret(rActor) then
		rRoll.bSecret = true;
	end
	return rRoll;
end

function request(rActor, sKind, nMod, sLocation, bMalesOnly, bPrivateResult)
	local sMode = ActionInjury.getCombatantMode(rActor, sKind);
	if not sMode then
		return;
	end
	local rRoll = ActionInjury.getRoll(rActor, sKind, nMod, sLocation, bMalesOnly, bPrivateResult);
	if (sMode == ActionInjury.MODE_ROLL) and (rRoll.nTarget > 0) and not bMalesOnly then
		InjuryRollQueueManager.enqueue(rActor, rRoll);
		return;
	end
	InjuryRollPendingManager.addPending(rActor, rRoll);
	RollPresentationManager.present("injury reminder", ActionInjury.remind, rActor, rRoll);
end

function deliverMessage(rActor, sText, bPrivateResult, sUser, sUserText, sSender)
	local rMessage = { font = "sheetlabel", icon = "action_notice", sender = sSender, text = sText };
	if bPrivateResult or ActionInjury.isSecret(rActor) then
		rMessage.secret = true;
		Comm.deliverChatMessage(rMessage, "");
	elseif sUser then
		Comm.deliverChatMessage({ font = rMessage.font, icon = rMessage.icon, sender = sSender, text = sUserText or sText }, sUser);
		Comm.deliverChatMessage(rMessage, "");
	else
		Comm.deliverChatMessage(rMessage);
	end
end

function deliverRequest(rActor, sSender, sTag, sText, bPrivateResult, sUser, sUserText)
	local sHeader = sTag .. "\n";
	ActionInjury.deliverMessage(rActor, sHeader .. sText, bPrivateResult, sUser, sUserText and (sHeader .. sUserText), sSender);
end

function remind(rActor, rRoll)
	local sKind, nMod = rRoll.sKind, rRoll.nMod;
	local sRoll = rRoll.sTargetDesc;
	if rRoll.sMalesOnly == "1" then
		sRoll = string.format(Interface.getString("injuryroll_remind_malesonly"), sRoll, nMod);
	elseif nMod ~= 0 then
		sRoll = string.format("%s%+d", sRoll, nMod);
	end
	local sUser = ActionInjury.getRollMode(rActor, sKind) == ActionInjury.MODE_HOLD and RequestManager.getActiveOwner(rActor);
	ActionInjury.deliverRequest(rActor, ActorManager.resolveDisplayName(rActor), _tKinds[sKind].sTag,
		string.format(Interface.getString("injuryroll_remind_" .. sKind), sRoll), rRoll.sHidden == "1", sUser);
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.markHiddenParticipants(rSource, rTarget, rRoll);
	ActionsManagerGURPS4e.markHiddenGMDice(rRoll);
	local tKind = _tKinds[rRoll.sKind or ""] or {};
	local sAttribute = rRoll.sTargetDesc or tKind.sAttribute or "HT";
	local tTags = { EffectManagerGURPS4e.TAG_CHECK, EffectQueryManagerGURPS4e.getAttributeTag(sAttribute) };
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, tTags, { "attribute", sAttribute, tKind.sFilter or rRoll.sKind, rRoll.sLocation, tKind.sStun and "recovery" });
end

--
-- Results
--

local function isGradedKnockdown()
	return OptionsManager.isOption(ActionInjury.OPTION_GRADED_KNOCKDOWN, "on");
end

function getOutcome(sKind, nTotal, nTarget)
	local bSuccess = ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget, true);
	local nMargin = nTotal - nTarget;
	if sKind == ActionInjury.KIND_KNOCKDOWN then
		if bSuccess then
			return "knockdown_success";
		elseif (nMargin >= 5) or ActionsManagerGURPS4e.isRollCriticalFailure(nTotal, nTarget, true) then
			return "knockdown_unconscious";
		elseif isGradedKnockdown() then
			return string.format("knockdown_fail%d", math.min(4, math.max(1, math.floor(nMargin))));
		end
		return "knockdown_stunned";
	elseif sKind == ActionInjury.KIND_CONSCIOUSNESS then
		return bSuccess and "conscious" or "unconscious";
	elseif sKind == ActionInjury.KIND_DEATH then
		if bSuccess then
			return "death_success";
		elseif nMargin <= 2 then
			return "death_mortalwound";
		end
		return "death_dead";
	elseif ActionInjury.getStunEffect(sKind) then
		return sKind .. (bSuccess and "_recovered" or "_remains");
	end
end

local function kneel(rActor)
	if isImmuneToCondition(rActor, ActionInjury.EFFECT_KNEELING) then
		return;
	end
	for _,sPosture in ipairs({ ActionInjury.EFFECT_KNEELING, ActionInjury.EFFECT_SEATED, ActionInjury.EFFECT_CRAWLING, ActionInjury.EFFECT_PRONE, ActionInjury.EFFECT_SUPINE }) do
		if ActionInjury.hasEffect(rActor, sPosture) then
			return;
		end
	end
	EffectManagerGURPS4e.removeEffectsByName(rActor, ActionInjury.EFFECT_CROUCHED);
	addOutcomeCondition(rActor, ActionInjury.EFFECT_KNEELING);
end

local _tConditionFunctions = { [EFFECT_PRONE] = fall, [EFFECT_KNEELING] = kneel };

local function getKnockdownOutcome(tConditions, bDropsHeld)
	return {
		sKind = KIND_KNOCKDOWN, tConditions = tConditions, bDropsHeld = bDropsHeld,
		fnApply = function(rActor)
			if ActionInjury.isDown(rActor) then
				return;
			end
			for _,sCondition in ipairs(tConditions) do
				(_tConditionFunctions[sCondition] or addOutcomeCondition)(rActor, sCondition);
			end
		end,
	};
end

local function fallWith(sCondition)
	return function(rActor)
		if ActionInjury.isDead(rActor) then
			return;
		end
		addOutcomeCondition(rActor, sCondition);
		fall(rActor);
	end
end
local fallUnconscious = fallWith(EFFECT_UNCONSCIOUS);

local function die(rActor)
	addOutcomeCondition(rActor, ActionInjury.EFFECT_DEAD);
	fall(rActor);
end

local function stayConscious(rActor)
	ConsciousnessManager.useEffect(rActor);
end

local function getStunRecovery(sKind)
	return function(rActor)
		EffectManagerGURPS4e.removeEffectsByName(rActor, _tKinds[sKind].sStun);
		InjuryRollPendingManager.removePendingKind(rActor, sKind);
	end
end

local _tOutcomes = {
	knockdown_success = { sKind = KIND_KNOCKDOWN },
	knockdown_stunned = getKnockdownOutcome({ EFFECT_PHYSICAL_STUN, EFFECT_PRONE }, true),
	knockdown_fail1 = getKnockdownOutcome({ EFFECT_PHYSICAL_STUN }),
	knockdown_fail2 = getKnockdownOutcome({ EFFECT_PHYSICAL_STUN, EFFECT_KNEELING }),
	knockdown_fail3 = getKnockdownOutcome({ EFFECT_PHYSICAL_STUN, EFFECT_KNEELING, EFFECT_DISARMED }),
	knockdown_fail4 = getKnockdownOutcome({ EFFECT_PHYSICAL_STUN, EFFECT_PRONE, EFFECT_DISARMED }),
	knockdown_unconscious = {
		sKind = KIND_KNOCKDOWN, fnApply = fallUnconscious,
		sImmunity = EFFECT_UNCONSCIOUS, sImmuneOutcome = "knockdown_stunned", sImmuneGradedOutcome = "knockdown_fail4",
	},
	conscious = { sKind = KIND_CONSCIOUSNESS, fnApply = stayConscious, bConscious = true },
	unconscious = {
		sKind = KIND_CONSCIOUSNESS, fnApply = fallUnconscious, bConscious = false,
		sImmunity = EFFECT_UNCONSCIOUS, sImmuneOutcome = "conscious",
	},
	death_success = { sKind = KIND_DEATH },
	death_mortalwound = {
		sKind = KIND_DEATH, fnApply = fallWith(EFFECT_MORTAL_WOUND),
		sImmunity = EFFECT_MORTAL_WOUND, sImmuneOutcome = "death_success",
	},
	death_dead = { sKind = KIND_DEATH, fnApply = die, sImmunity = EFFECT_DEAD, sImmuneOutcome = "death_success" },
	stun_recovered = { sKind = KIND_STUN, fnApply = getStunRecovery(KIND_STUN) },
	stun_remains = { sKind = KIND_STUN },
	mentalstun_recovered = { sKind = KIND_MENTALSTUN, fnApply = getStunRecovery(KIND_MENTALSTUN) },
	mentalstun_remains = { sKind = KIND_MENTALSTUN },
};
local _tConditionTextRes = {
	[EFFECT_PHYSICAL_STUN] = "injuryroll_result_part_stun",
	[EFFECT_KNEELING] = "injuryroll_result_part_kneeling",
	[EFFECT_PRONE] = "injuryroll_result_part_prone",
	[EFFECT_DISARMED] = "injuryroll_result_part_disarmed",
};

function isOutcomeOfKind(sOutcome, sKind)
	local tOutcome = _tOutcomes[sOutcome or ""];
	return (tOutcome ~= nil) and (tOutcome.sKind == sKind);
end

local function getActorOutcome(rActor, sOutcome)
	if (sOutcome == "death_mortalwound") and hasConditionEffect(rActor, ActionInjury.EFFECT_MORTAL_WOUND) then
		sOutcome = "death_dead";
	end
	local tOutcome = _tOutcomes[sOutcome or ""];
	if not tOutcome or not tOutcome.sImmunity or not isImmuneToCondition(rActor, tOutcome.sImmunity) then
		return sOutcome;
	end
	return (isGradedKnockdown() and tOutcome.sImmuneGradedOutcome) or tOutcome.sImmuneOutcome;
end

local function getKnockdownText(rActor, tOutcome)
	local tParts = {};
	for _,sCondition in ipairs(tOutcome.tConditions) do
		if not isImmuneToCondition(rActor, sCondition) then
			table.insert(tParts, Interface.getString(_tConditionTextRes[sCondition]));
		end
	end
	local sLast = table.remove(tParts);
	local sText = table.concat(tParts, ", ");
	if sText ~= "" then
		sText = string.format(Interface.getString("injuryroll_result_part_last"), sText, sLast);
	else
		sText = sLast or "";
	end
	if tOutcome.bDropsHeld and not isImmuneToCondition(rActor, ActionInjury.EFFECT_DISARMED) then
		local sDrops = Interface.getString("injuryroll_result_part_drops");
		sText = (sText ~= "") and (sText .. "; " .. sDrops) or sDrops;
	end
	if sText == "" then
		return Interface.getString("injuryroll_result_knockdown_success");
	end
	return StringManager.capitalize(sText) .. "!";
end

local function getOutcomeText(rActor, sOutcome)
	local tOutcome = _tOutcomes[sOutcome];
	if tOutcome.tConditions then
		return getKnockdownText(rActor, tOutcome);
	end
	return Interface.getString("injuryroll_result_" .. sOutcome);
end

local function isPrivateRoll(rRoll)
	return rRoll.sHidden == "1" or ActionsManagerGURPS4e.isPrivateCombatRoll(rRoll);
end

local function outputInjuryRoll(rSource, rRoll, sOutcome)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	local tKind = _tKinds[rRoll.sKind or ""];
	if tKind then
		rMessage.icon = tKind.sIcon;
	end
	if ActionInjury.isSecret(rSource) or isPrivateRoll(rRoll) then
		rMessage.secret = true;
	elseif ActorManager.isPC(rSource) then
		rMessage.secret = nil;
	end
	ActionsManagerGURPS4e.setSuccessRollText(rMessage, nil, rRoll, rRoll.sTargetDesc or "HT");
	if sOutcome then
		rMessage.text = string.format("%s\n%s", rMessage.text, getOutcomeText(rSource, sOutcome));
	end
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

local function isDiceTotal(nTotal)
	return nTotal and nTotal >= 3 and nTotal <= 18 and nTotal % 1 == 0;
end

local function outputInjurySummary(rActor, sKind, sOutcome, tSummary)
	local tLines = { _tKinds[sKind].sTag };
	if tSummary.nTarget % 1 == 0 then
		table.insert(tLines, ActionsManagerGURPS4e.getRollResultText(tSummary.nTotal, tSummary.nTarget, true));
	end
	table.insert(tLines, getOutcomeText(rActor, sOutcome));
	local bPublic = not tSummary.bPrivate and not ActionInjury.isSecret(rActor) and ActionsManager.getShowResultToPlayer(rActor, rActor);
	ActionsManagerGURPS4e.outputResultSummary(ActorManager.resolveDisplayName(rActor), table.concat(tLines, "\n"), bPublic);
end

function onRoll(rSource, _, rRoll)
	if not rSource then
		return;
	end
	if rRoll.sKind == ActionInjury.KIND_CONSCIOUSNESS then
		local sThrownId = rRoll.sThrownId or "";
		if not ConsciousnessManager.isAtZeroOrBelow(rSource) or (Session.IsHost and sThrownId ~= "" and not InjuryRollQueueManager.isThrown(sThrownId)) then
			InjuryRollQueueManager.onThrownResult(sThrownId);
			return;
		end
	end

	local nTotal, nTarget = ActionsManagerGURPS4e.getCheckValues(rRoll);
	if not isDiceTotal(nTotal) then
		ChatManager.SystemMessage(Interface.getString("injuryroll_message_invaliddice"));
		ActionsManagerGURPS4e.finishRollUses(rRoll, false);
		ActionInjury.cancelRoll(rSource, rRoll);
		return;
	end
	local sOutcome = getActorOutcome(rSource, ActionInjury.getOutcome(rRoll.sKind, nTotal, nTarget));
	RollPresentationManager.present("injury roll", outputInjuryRoll, rSource, rRoll, sOutcome);
	ActionsManagerGURPS4e.commitRollUses(rRoll);

	if not sOutcome then
		return;
	end
	local bPrivate = isPrivateRoll(rRoll);
	if Session.IsHost then
		local tSummary = { nTotal = nTotal, nTarget = nTarget, bPrivate = bPrivate };
		if (rRoll.sThrownId or "") ~= "" then
			InjuryRollQueueManager.onThrownResult(rRoll.sThrownId, sOutcome, tSummary);
		else
			ActionInjury.applyOutcome(rSource, sOutcome, rRoll.sPendingNode, tSummary);
		end
	elseif ((rRoll.sThrownId or "") ~= "") or ((rRoll.sPendingNode or "") ~= "") then
		Comm.deliverOOBMessage({
			type = ActionInjury.OOB_MSGTYPE_RESULT,
			sUser = Session.UserName, sActor = ActorManager.getCTNodeName(rSource), sKind = rRoll.sKind,
			sTotal = tostring(nTotal), sTarget = tostring(nTarget), sPrivate = bPrivate and "1" or "0",
			sThrownId = rRoll.sThrownId,
			sPendingNode = rRoll.sPendingNode,
		}, "");
	end
end

function cancelRoll(rActor, rRoll)
	if rRoll.sPendingNode then
		InjuryRollPendingManager.cancelRoll(rRoll.sPendingNode);
	elseif rRoll.sThrownId then
		InjuryRollQueueManager.cancelThrow(rActor, rRoll);
	end
end

function applyOutcome(rActor, sOutcome, sPendingNode, tSummary)
	local bPending = (sPendingNode or "") ~= "";
	local bPrivate;
	if bPending then
		if not _tOutcomes[sOutcome or ""] then
			return;
		end
		rActor, bPrivate = InjuryRollPendingManager.findRolledCheck(sPendingNode, _tOutcomes[sOutcome].sKind);
	end
	if not ActionInjury.isCombatant(rActor) then
		return;
	end
	sOutcome = getActorOutcome(rActor, sOutcome);
	local tOutcome = _tOutcomes[sOutcome or ""];
	if not tOutcome then
		return;
	end
	if bPending then
		tSummary.bPrivate = tSummary.bPrivate or bPrivate;
		InjuryRollPendingManager.closeRolledCheck(sPendingNode, tOutcome.sKind);
	end
	if tOutcome.sKind == ActionInjury.KIND_CONSCIOUSNESS and
			(not ConsciousnessManager.isAtZeroOrBelow(rActor) or not ConsciousnessManager.getRollModifier(rActor)) then
		ConsciousnessManager.resolveWaiter(rActor, not ActionInjury.isDown(rActor));
		return;
	end
	RollPresentationManager.present("injury summary", outputInjurySummary, rActor, tOutcome.sKind, sOutcome, tSummary);
	if tOutcome.fnApply then
		ConsciousnessManager.applyForcedPostureChange(tOutcome.fnApply, rActor);
		ActionInjury.removeUnneededPending(rActor);
	end
	if tOutcome.sKind == ActionInjury.KIND_CONSCIOUSNESS then
		ConsciousnessManager.resolveWaiter(rActor, tOutcome.bConscious);
	end
end

function removeUnneededPending(rActor)
	if not ActionInjury.isDown(rActor) then
		return;
	end
	ConsciousnessManager.expireEffect(rActor);
	local bDead = ActionInjury.isDead(rActor);
	for _,nodePending in ipairs(InjuryRollPendingManager.getPendingNodes(rActor)) do
		local sKind = DB.getValue(nodePending, "kind", "");
		if bDead or (ActionInjury.isKind(sKind) and sKind ~= ActionInjury.KIND_DEATH) then
			DB.deleteNode(nodePending);
		end
	end
	ConsciousnessManager.resolveWaiter(rActor, false);
end

function handleResult(msgOOB)
	if not Session.IsHost then
		return;
	end
	local tSummary = { nTotal = tonumber(msgOOB.sTotal), nTarget = tonumber(msgOOB.sTarget), bPrivate = msgOOB.sPrivate ~= "0" };
	local nTotal, nTarget = tSummary.nTotal, tSummary.nTarget;
	if msgOOB.sDeclined ~= "1" and msgOOB.sCancelled ~= "1" then
		if not ActionInjury.isKind(msgOOB.sKind) or not isDiceTotal(nTotal) or not nTarget or nTarget % 1 ~= 0 then
			return;
		end
		tSummary.sOutcome = ActionInjury.getOutcome(msgOOB.sKind, nTotal, nTarget);
	end
	if (msgOOB.sPendingNode or "") ~= "" then
		if tSummary.sOutcome and InjuryRollPendingManager.resolvePlayerRequest(msgOOB) then
			ActionInjury.applyOutcome(nil, tSummary.sOutcome, msgOOB.sPendingNode, tSummary);
		end
		return;
	end
	InjuryRollQueueManager.handlePlayerResult(msgOOB, tSummary);
end
