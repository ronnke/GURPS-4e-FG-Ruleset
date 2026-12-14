--
-- Please see the license.html file included with this distribution for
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

OPTION_SCOPE = "AUTOINJROLL";
SCOPE_ALL = "all";
SCOPE_PC = "pc";
SCOPE_NPC = "npc";
SCOPE_OFF = "off";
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
	[KIND_KNOCKDOWN] = { sTag = "[KNOCKDOWN]", sAttribute = "HT", sOption = OPTION_AUTOMATE_KNOCKDOWN, tImmune = { "knockdown" } },
	[KIND_CONSCIOUSNESS] = { sTag = "[CONSCIOUSNESS]", sAttribute = "HT", sOption = OPTION_AUTOMATE_CONSCIOUSNESS, tImmune = { "consciousness", "consciousness roll", "consciousness rolls", "roll for consciousness", "unconscious" }, bOnePending = true },
	[KIND_DEATH] = { sTag = "[DEATH ROLL]", sAttribute = "HT", sOption = OPTION_AUTOMATE_DEATH, tImmune = { "death", "dead" } },
	[KIND_STUN] = { sTag = "[PHYSICAL STUN RECOVERY]", sAttribute = "HT", sOption = OPTION_AUTOMATE_STUN, sFilter = "stun", bOnePending = true, sStun = EFFECT_PHYSICAL_STUN },
	[KIND_MENTALSTUN] = { sTag = "[MENTAL STUN RECOVERY]", sAttribute = "IQ", sOption = OPTION_AUTOMATE_STUN, sFilter = "stun", bOnePending = true, sStun = EFFECT_MENTAL_STUN },
};
local _tKindPriorities = { [KIND_DEATH] = 1, [KIND_KNOCKDOWN] = 2 };
local LAST_PRIORITY = 3;
local _tStunKinds = { KIND_STUN, KIND_MENTALSTUN };
local _tAttributeFields = { HT = "attributes.health", IQ = "attributes.intelligence", Will = "attributes.will" };
local _tRecoverAttributes = { iq = "IQ", intelligence = "IQ", will = "Will", willpower = "Will" };

local _tScopes = {
	[SCOPE_ALL] = { bPC = true, bNPC = true },
	[SCOPE_PC] = { bPC = true },
	[SCOPE_NPC] = { bNPC = true },
};
local _tAutomateOptions = { OPTION_AUTOMATE_KNOCKDOWN, OPTION_AUTOMATE_CONSCIOUSNESS, OPTION_AUTOMATE_DEATH, OPTION_AUTOMATE_STUN };
local _tUserChoices = {};
local LEGACY_MANUAL = "manual";
local LEGACY_USER_OPTION = "OptPCINJROLL";

local _tRaisedPostures = { EFFECT_CROUCHED, EFFECT_KNEELING, EFFECT_SEATED, EFFECT_CRAWLING };

function onInit()
	EffectVarManager.setEffectVar("nInjuryThreshold", { sDBType = "number", sDBField = "injurythreshold" });
	GameManager.addEventFunction("onInjuryPostApply", ActionInjuryRoll.onInjuryPostApply);
	for _,sType in ipairs({ ActionInjuryRoll.ACTION_TYPE, ActionInjuryRoll.ACTION_TYPE_MANUAL }) do
		ActionsManager.registerModHandler(sType, ActionInjuryRoll.modRoll);
		ActionsManager.registerResultHandler(sType, ActionInjuryRoll.onRoll);
	end
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_RESULT, ActionInjuryRoll.handleResult);
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_USER, ActionInjuryRoll.handleUserChoices);

	if not Session.IsHost then
		for _,sOption in ipairs(_tAutomateOptions) do
			OptionsManager.registerCallback(sOption, ActionInjuryRoll.sendUserChoices);
		end
	end
end

local function setAllRollsManual()
	for _,sOption in ipairs(_tAutomateOptions) do
		OptionsManager.setOption(sOption, "off");
	end
end

local function migrateScopeOption()
	local sScope = OptionsManager.getOption(ActionInjuryRoll.OPTION_SCOPE);
	if sScope == LEGACY_MANUAL then
		setAllRollsManual();
	end
	if (sScope ~= ActionInjuryRoll.SCOPE_OFF) and not _tScopes[sScope] then
		OptionsManager.setOption(ActionInjuryRoll.OPTION_SCOPE, ActionInjuryRoll.SCOPE_ALL);
	end
end

local function migrateUserOption()
	if CampaignRegistry[LEGACY_USER_OPTION] == LEGACY_MANUAL then
		setAllRollsManual();
	end
	CampaignRegistry[LEGACY_USER_OPTION] = nil;
end

function onTabletopInit()
	if Session.IsHost then
		migrateScopeOption();
	else
		migrateUserOption();
		ActionInjuryRoll.sendUserChoices();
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
	local msgOOB = { type = ActionInjuryRoll.OOB_MSGTYPE_USER, user = Session.UserName };
	for _,sOption in ipairs(_tAutomateOptions) do
		msgOOB[sOption] = OptionsManager.getOption(sOption);
	end
	Comm.deliverOOBMessage(msgOOB, "");
end

function handleUserChoices(msgOOB)
	if not Session.IsHost or ((msgOOB.user or "") == "") then
		return;
	end
	local tChoices = {};
	for _,sOption in ipairs(_tAutomateOptions) do
		tChoices[sOption] = (msgOOB[sOption] ~= "off");
	end
	_tUserChoices[msgOOB.user] = tChoices;
end

function getUserChoices(rActor)
	if not ActorManager.isPC(rActor) then
		return nil;
	end
	return _tUserChoices[DB.getOwner(ActorManager.getCreatureNode(rActor)) or ""];
end

function isInScope(rActor)
	local tScope = _tScopes[OptionsManager.getOption(ActionInjuryRoll.OPTION_SCOPE)] or {};
	if ActorManager.isPC(rActor) then
		return tScope.bPC == true;
	end
	return (tScope.bNPC == true) and ActorManager.isRecordType(rActor, "npc");
end

function isAutomated(rActor, sKind)
	local sOption = _tKinds[sKind].sOption;
	local tChoices = ActionInjuryRoll.getUserChoices(rActor);
	if tChoices then
		return tChoices[sOption];
	end
	return not OptionsManager.isOption(sOption, "off");
end

function isCombatant(rActor)
	return (rActor ~= nil) and (ActorManager.getCTNode(rActor) ~= nil);
end

function resolveCombatant(v)
	local rActor = ActorManager.resolveActor(v);
	return ActionInjuryRoll.isCombatant(rActor) and rActor or nil;
end

local function isCharacterOrNPC(rActor)
	return ActorManager.isPC(rActor) or ActorManager.isRecordType(rActor, "npc");
end

function isCombatantInScope(rActor)
	return Session.IsHost and ActionInjuryRoll.isCombatant(rActor) and ActionInjuryRoll.isInScope(rActor);
end

function getCombatantMode(rActor, sKind)
	if not ActionInjuryRoll.isCombatantInScope(rActor) then
		return nil;
	end
	return ActionInjuryRoll.isAutomated(rActor, sKind) and ActionInjuryRoll.MODE_ROLL or ActionInjuryRoll.MODE_MANUAL;
end

function getActiveOwner(rActor)
	if not ActorManager.isPC(rActor) then
		return nil;
	end
	local nodeChar = ActorManager.getCreatureNode(rActor);
	local sOwner = nodeChar and DB.getOwner(nodeChar) or "";
	if (sOwner ~= "") and StringManager.contains(User.getActiveUsers(), sOwner)
			and StringManager.contains(User.getActiveIdentities(sOwner), DB.getName(nodeChar)) then
		return sOwner;
	end
	return nil;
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

local function fall(rActor)
	if ActionInjuryRoll.hasEffect(rActor, ActionInjuryRoll.EFFECT_PRONE) or ActionInjuryRoll.hasEffect(rActor, ActionInjuryRoll.EFFECT_SUPINE) then
		return;
	end
	for _,sPosture in ipairs(_tRaisedPostures) do
		EffectManagerGURPS4e.removeEffectsByName(rActor, sPosture);
	end
	addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_PRONE);
end

function isImmune(rActor, sKind)
	local tWords = _tKinds[sKind].tImmune;
	return (tWords ~= nil) and EffectManagerGURPS4e.hasImmunity(rActor, tWords);
end

local function isImmuneToCondition(rActor, sCondition)
	return EffectManagerGURPS4e.isImmuneToEffect(rActor, { sName = sCondition });
end

local function hasConditionEffect(rActor, sEffect)
	return (rActor ~= nil) and EffectManager.hasCondition(rActor, sEffect, { bIgnoreExpire = true });
end

local function hasDeathEffect(rActor)
	return hasConditionEffect(rActor, ActionInjuryRoll.EFFECT_DEAD) or hasConditionEffect(rActor, ActionInjuryRoll.EFFECT_DESTROYED);
end

function isDead(rActor)
	if hasDeathEffect(rActor) then
		return true;
	end
	local _, sStatus = ActorManagerGURPS4e.getInjuryPercent(rActor);
	local bDestroyed = (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED);
	if bDestroyed and not isImmuneToCondition(rActor, ActionInjuryRoll.EFFECT_DESTROYED) then
		return true;
	end
	return (bDestroyed or (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DEAD)) and not ActionInjuryRoll.isImmune(rActor, ActionInjuryRoll.KIND_DEATH);
end

function isDown(rActor)
	if ActionInjuryRoll.isDead(rActor) or hasConditionEffect(rActor, ActionInjuryRoll.EFFECT_MORTAL_WOUND) or hasConditionEffect(rActor, ActionInjuryRoll.EFFECT_UNCONSCIOUS) then
		return true;
	end
	local _, sFatigueStatus = ActorManagerGURPS4e.getFatiguePercent(rActor);
	return (sFatigueStatus == ActorManagerGURPS4e.STATUS_FATIGUE_UNCONSCIOUS);
end

function isRollNeeded(rActor, sKind)
	if sKind == ActionInjuryRoll.KIND_DEATH then
		return not ActionInjuryRoll.isDead(rActor);
	end
	return not ActionInjuryRoll.isDown(rActor);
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
	if (nAfter < nLine) or not bCanHave or ActionInjuryRoll.hasEffect(rActor, sEffect) then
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
		ActionInjuryRoll.deliverMessage(rActor, string.format(Interface.getString(sMessageRes), ActorManager.resolveDisplayName(rActor)),
			bPrivateResult or EffectManager.isGMEffect(rActor, nodeThreshold));
	end
	fall(rActor);
	ActionInjuryRoll.removeUnneededPending(rActor);
	return true;
end

function applyDeathByInjury(rActor, nLostAfter, bPrivateResult)
	if not Session.IsHost or not ActionInjuryRoll.isCombatant(rActor) then
		return false;
	end
	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	if isCharacterOrNPC(rActor) then
		local bAutomatic = InjuryManagerGURPS4e.hasAutoConditions();
		local nAfter = InjuryManagerGURPS4e.getMultiplesBelowZero(nHP, nLostAfter);
		local bDestroyed = updateDeathEffect(rActor, ActionInjuryRoll.EFFECT_DESTROYED, InjuryManagerGURPS4e.DESTROYED_MULTIPLE, nAfter,
			bAutomatic and (nAfter >= InjuryManagerGURPS4e.DESTROYED_MULTIPLE) and not isImmuneToCondition(rActor, ActionInjuryRoll.EFFECT_DESTROYED),
			"injuryroll_message_destroyed", bPrivateResult);
		updateDeathEffect(rActor, ActionInjuryRoll.EFFECT_DEAD, InjuryManagerGURPS4e.DEATH_MULTIPLE, nAfter,
			bAutomatic and (nAfter >= InjuryManagerGURPS4e.DEATH_MULTIPLE) and not ActionInjuryRoll.isImmune(rActor, ActionInjuryRoll.KIND_DEATH),
			(not bDestroyed) and "injuryroll_message_dead" or nil, bPrivateResult);
	end
	if hasDeathEffect(rActor) then
		ActionInjuryRoll.removeUnneededPending(rActor);
		return true;
	end
	return false;
end

function onInjuryPostApply(_, rTarget, tApplyData)
	if (tApplyData.sPool ~= "HP") or (tApplyData.nDelta <= 0) or ActorManager.isRecordType(rTarget, "vehicle") then
		return;
	end
	InjuryManagerGURPS4e.applyShock(rTarget, tApplyData.nDelta);
	ActionInjuryRoll.onInjury(rTarget, tApplyData.nBefore, tApplyData.nDelta, tApplyData.tHit, tApplyData.bPrivateResult);
end

function onInjury(rActor, nLostBefore, nInjury, tWound, bPrivateResult)
	InjuryRollQueueManagerGURPS4e.recoverLostRolls();
	local nLostAfter = nLostBefore + nInjury;
	local bDead = ActionInjuryRoll.applyDeathByInjury(rActor, nLostAfter, bPrivateResult);
	local nHP = ActionInjuryRoll.isCombatantInScope(rActor) and ActorManagerGURPS4e.getHitPoints(rActor) or 0;
	if bDead or (nHP <= 0) then
		return;
	end

	if not ActionInjuryRoll.isImmune(rActor, ActionInjuryRoll.KIND_DEATH) then
		local nChecks = InjuryManagerGURPS4e.getDeathChecks(nHP, nLostBefore, nLostAfter);
		for _ = 1, nChecks do
			ActionInjuryRoll.request(rActor, ActionInjuryRoll.KIND_DEATH, 0, nil, nil, bPrivateResult);
		end
	end

	if tWound and not ActionInjuryRoll.isDown(rActor) and not ActionInjuryRoll.isImmune(rActor, ActionInjuryRoll.KIND_KNOCKDOWN) then
		local tWoundEffects = InjuryManagerGURPS4e.getWoundEffects({
			sHitLocation = tWound.sHitLocation or "",
			sInjuryTolerance = tWound.sInjuryTolerance or "",
			sDamageType = tWound.sDamageType or "",
			nInjury = nInjury,
			nHP = nHP,
		});
		if tWoundEffects.nKnockdown then
			ActionInjuryRoll.request(rActor, ActionInjuryRoll.KIND_KNOCKDOWN, tWoundEffects.nKnockdown, tWoundEffects.sLocation, tWoundEffects.bMalesOnly, bPrivateResult);
		end
	end

	InjuryRollQueueManagerGURPS4e.startQueue(rActor);
end

function onActorEndTurn(rActor)
	InjuryRollQueueManagerGURPS4e.recoverLostRolls();
	if not ActionInjuryRoll.isCombatantInScope(rActor) then
		return;
	end
	local bDown;
	for _,sKind in ipairs(_tStunKinds) do
		local bStunned = ActionInjuryRoll.hasEffect(rActor, _tKinds[sKind].sStun);
		if bStunned and (bDown == nil) then
			bDown = ActionInjuryRoll.isDown(rActor);
		end
		if not bStunned or bDown then
			InjuryRollPendingManagerGURPS4e.removePendingKind(rActor, sKind);
		else
			ActionInjuryRoll.request(rActor, sKind, 0);
		end
	end
	InjuryRollQueueManagerGURPS4e.startQueue(rActor);
end

function onHitPointsChanged(nodeActor)
	local rActor = Session.IsHost and ActionInjuryRoll.resolveCombatant(nodeActor);
	if not rActor then
		return;
	end
	ConsciousnessManagerGURPS4e.onHitPointsChanged(rActor);
	if not InjuryManagerGURPS4e.isApplyingHPInjury(rActor) then
		ActionInjuryRoll.applyDeathByInjury(rActor, ActorManagerGURPS4e.getInjury(rActor));
	end
end

--
-- Rolls and reminders
--

local function getKindAttribute(rActor, sKind)
	local tKind = _tKinds[sKind];
	if sKind == ActionInjuryRoll.KIND_MENTALSTUN then
		local sPattern = "^%s*" .. ActionInjuryRoll.TAG_RECOVER .. "%s*:%s*(%a+)%s*$";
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
	local vScore = DB.getValue(ActorManager.getCreatureNode(rActor), _tAttributeFields[sAttribute], 0);
	return tonumber(string.match(tostring(vScore), "%-?%d+") or "") or 0;
end

local function isSecret(rActor)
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
	local rRoll = {
		sType = ActionInjuryRoll.ACTION_TYPE,
		sDesc = _tKinds[sKind].sTag,
		aDice = { "d6", "d6", "d6" },
		nMod = nMod or 0,
		sTargetDesc = sAttribute,
		nTarget = getAttribute(rActor, sAttribute),
		sKind = sKind,
		sLocation = sLocation or "",
	};
	if bMalesOnly then
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc, Interface.getString("injuryroll_note_malesonly"));
		rRoll.sMalesOnly = "1";
	end
	if bPrivateResult then
		rRoll.sHidden = "1";
	end
	if bPrivateResult or isSecret(rActor) then
		rRoll.bSecret = true;
	end
	return rRoll;
end

function request(rActor, sKind, nMod, sLocation, bMalesOnly, bPrivateResult)
	local rRoll = ActionInjuryRoll.getRoll(rActor, sKind, nMod, sLocation, bMalesOnly, bPrivateResult);
	if (ActionInjuryRoll.getCombatantMode(rActor, sKind) == ActionInjuryRoll.MODE_ROLL) and (rRoll.nTarget > 0) and not bMalesOnly then
		InjuryRollQueueManagerGURPS4e.enqueue(rActor, rRoll);
		return;
	end
	InjuryRollPendingManagerGURPS4e.addPending(rActor, rRoll);
	ActionInjuryRoll.remind(rActor, rRoll);
end

function deliverMessage(rActor, sText, bPrivateResult)
	local rMessage = { font = "sheetlabel", icon = "action_roll", text = sText };
	if bPrivateResult or isSecret(rActor) then
		rMessage.secret = true;
		Comm.deliverChatMessage(rMessage, "");
	else
		Comm.deliverChatMessage(rMessage);
	end
end

function remind(rActor, rRoll)
	local sKind, nMod, sDesc = rRoll.sKind, rRoll.nMod, rRoll.sDesc;
	local sRoll = rRoll.sTargetDesc;
	if rRoll.sMalesOnly == "1" then
		sRoll = string.format("%s / %s%+d", sRoll, sRoll, nMod);
	elseif nMod ~= 0 then
		sRoll = string.format("%s%+d", sRoll, nMod);
	end
	ActionInjuryRoll.deliverMessage(rActor, string.format("%s %s",
		sDesc, string.format(Interface.getString("injuryroll_remind_" .. sKind), ActorManager.resolveDisplayName(rActor), sRoll)),
		rRoll.sHidden == "1");
end

function modRoll(rSource, rTarget, rRoll)
	local tKind = _tKinds[rRoll.sKind or ""] or {};
	local sAttribute = rRoll.sTargetDesc or tKind.sAttribute or "HT";
	local tTags = { EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.getAttributeTag(sAttribute) };
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, tTags, { "attribute", sAttribute, tKind.sFilter or rRoll.sKind, rRoll.sLocation });
end

--
-- Results
--

function isGradedKnockdown()
	return OptionsManager.isOption(ActionInjuryRoll.OPTION_GRADED_KNOCKDOWN, "on");
end

function getOutcome(sKind, nTotal, nTarget)
	local bSuccess = ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget);
	local nMargin = nTotal - nTarget;
	if sKind == ActionInjuryRoll.KIND_KNOCKDOWN then
		if bSuccess then
			return "knockdown_success";
		elseif (nMargin >= 5) or ActionsManagerGURPS4e.isRollCriticalFailure(nTotal, nTarget) then
			return "knockdown_unconscious";
		elseif ActionInjuryRoll.isGradedKnockdown() then
			return string.format("knockdown_fail%d", math.min(4, math.max(1, math.floor(nMargin))));
		end
		return "knockdown_stunned";
	elseif sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
		return bSuccess and "conscious" or "unconscious";
	elseif sKind == ActionInjuryRoll.KIND_DEATH then
		if bSuccess then
			return "death_success";
		elseif nMargin <= 2 then
			return "death_mortalwound";
		end
		return "death_dead";
	elseif _tKinds[sKind] and _tKinds[sKind].sStun then
		return sKind .. (bSuccess and "_recovered" or "_remains");
	end
	return nil;
end

local function kneel(rActor)
	for _,sPosture in ipairs({ ActionInjuryRoll.EFFECT_KNEELING, ActionInjuryRoll.EFFECT_SEATED, ActionInjuryRoll.EFFECT_CRAWLING, ActionInjuryRoll.EFFECT_PRONE, ActionInjuryRoll.EFFECT_SUPINE }) do
		if ActionInjuryRoll.hasEffect(rActor, sPosture) then
			return;
		end
	end
	EffectManagerGURPS4e.removeEffectsByName(rActor, ActionInjuryRoll.EFFECT_CROUCHED);
	addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_KNEELING);
end

local function getKnockdownEffects(fnPosture, bDisarm)
	return function(rActor)
		if ActionInjuryRoll.isDown(rActor) then
			return;
		end
		addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_PHYSICAL_STUN);
		if fnPosture then
			fnPosture(rActor);
		end
		if bDisarm then
			addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_DISARMED);
		end
	end
end

local function fallWith(sCondition)
	return function(rActor)
		if ActionInjuryRoll.isDead(rActor) then
			return;
		end
		addOutcomeCondition(rActor, sCondition);
		fall(rActor);
	end
end
local fallUnconscious = fallWith(EFFECT_UNCONSCIOUS);

local function die(rActor)
	addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_DEAD);
	fall(rActor);
end

local function stayConscious(rActor)
	ConsciousnessManagerGURPS4e.useEffect(rActor);
end

local function getStunRecovery(sKind)
	return function(rActor)
		EffectManagerGURPS4e.removeEffectsByName(rActor, _tKinds[sKind].sStun);
	end
end

local _tOutcomes = {
	knockdown_success = { sKind = KIND_KNOCKDOWN },
	knockdown_stunned = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(fall, false) },
	knockdown_fail1 = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(nil, false) },
	knockdown_fail2 = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(kneel, false) },
	knockdown_fail3 = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(kneel, true) },
	knockdown_fail4 = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(fall, true) },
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
	death_mortalwound = { sKind = KIND_DEATH, fnApply = fallWith(EFFECT_MORTAL_WOUND) },
	death_dead = { sKind = KIND_DEATH, fnApply = die, sImmunity = EFFECT_DEAD, sImmuneOutcome = "death_success" },
	stun_recovered = { sKind = KIND_STUN, fnApply = getStunRecovery(KIND_STUN) },
	stun_remains = { sKind = KIND_STUN },
	mentalstun_recovered = { sKind = KIND_MENTALSTUN, fnApply = getStunRecovery(KIND_MENTALSTUN) },
	mentalstun_remains = { sKind = KIND_MENTALSTUN },
};

function isOutcomeOfKind(sOutcome, sKind)
	local tOutcome = _tOutcomes[sOutcome or ""];
	return (tOutcome ~= nil) and (tOutcome.sKind == sKind);
end

function getActorOutcome(rActor, sOutcome)
	local tOutcome = _tOutcomes[sOutcome or ""];
	if not tOutcome or not tOutcome.sImmunity or not isImmuneToCondition(rActor, tOutcome.sImmunity) then
		return sOutcome;
	end
	return (ActionInjuryRoll.isGradedKnockdown() and tOutcome.sImmuneGradedOutcome) or tOutcome.sImmuneOutcome;
end

function onRoll(rSource, _, rRoll)
	if not rSource then
		return;
	end
	if rRoll.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
		local sThrownId = rRoll.sThrownId or "";
		if not ConsciousnessManagerGURPS4e.isAtZeroOrBelow(rSource) or (Session.IsHost and sThrownId ~= "" and not InjuryRollQueueManagerGURPS4e.isThrown(sThrownId)) then
			if Session.IsHost and sThrownId ~= "" then
				InjuryRollQueueManagerGURPS4e.onThrownResult(sThrownId);
			end
			return;
		end
	end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	if ActorManager.isPC(rSource) and not isSecret(rSource) and not rRoll.bTower and (rRoll.sHidden ~= "1") then
		rMessage.secret = nil;
	end
	local nTotal, nTarget = ActionsManagerGURPS4e.setSuccessRollText(rMessage, nil, rRoll, rRoll.sTargetDesc or "HT");

	local sOutcome = ActionInjuryRoll.getActorOutcome(rSource, ActionInjuryRoll.getOutcome(rRoll.sKind, nTotal, nTarget));
	if sOutcome then
		rMessage.text = string.format("%s\n%s", rMessage.text, Interface.getString("injuryroll_result_" .. sOutcome));
	end
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);

	if not sOutcome then
		return;
	end
	if Session.IsHost then
		if (rRoll.sThrownId or "") ~= "" then
			InjuryRollQueueManagerGURPS4e.onThrownResult(rRoll.sThrownId, sOutcome);
		else
			ActionInjuryRoll.applyOutcome(rSource, sOutcome, rRoll.sPendingNode);
			if rRoll.sQueued == "1" then
				InjuryRollQueueManagerGURPS4e.rollNextQueued(rSource);
			end
		end
	elseif ((rRoll.sThrownId or "") ~= "") or ((rRoll.sPendingNode or "") ~= "") then
		Comm.deliverOOBMessage({
			type = ActionInjuryRoll.OOB_MSGTYPE_RESULT,
			sOutcome = sOutcome,
			sThrownId = rRoll.sThrownId,
			sPendingNode = rRoll.sPendingNode,
		}, "");
	end
end

function applyOutcome(rActor, sOutcome, sPendingNode)
	if not Session.IsHost then
		return;
	end
	local nodePending;
	if (sPendingNode or "") ~= "" then
		nodePending = InjuryRollPendingManagerGURPS4e.findPendingNode(sPendingNode);
		if not nodePending or not ActionInjuryRoll.isOutcomeOfKind(sOutcome, DB.getValue(nodePending, "kind", "")) then
			return;
		end
		rActor = ActorManager.resolveActor(DB.getChild(nodePending, "..."));
	end
	if not ActionInjuryRoll.isCombatant(rActor) then
		return;
	end
	local tOutcome = _tOutcomes[ActionInjuryRoll.getActorOutcome(rActor, sOutcome) or ""];
	if not tOutcome then
		return;
	end
	if nodePending then
		DB.deleteNode(nodePending);
	end
	if tOutcome.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS and
			(not ConsciousnessManagerGURPS4e.isAtZeroOrBelow(rActor) or not ConsciousnessManagerGURPS4e.getRollModifier(rActor)) then
		ConsciousnessManagerGURPS4e.resolveWaiter(rActor, not ActionInjuryRoll.isDown(rActor));
		return;
	end
	if tOutcome.fnApply then
		ConsciousnessManagerGURPS4e.applyForcedPostureChange(tOutcome.fnApply, rActor);
		ActionInjuryRoll.removeUnneededPending(rActor);
	end
	if tOutcome.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
		ConsciousnessManagerGURPS4e.resolveWaiter(rActor, tOutcome.bConscious);
	end
end

function removeUnneededPending(rActor)
	if not ActionInjuryRoll.isDown(rActor) then
		return;
	end
	ConsciousnessManagerGURPS4e.expireEffect(rActor);
	local bDead = ActionInjuryRoll.isDead(rActor);
	for _,nodePending in ipairs(InjuryRollPendingManagerGURPS4e.getPendingNodes(rActor)) do
		local sKind = DB.getValue(nodePending, "kind", "");
		if bDead or (ActionInjuryRoll.isKind(sKind) and sKind ~= ActionInjuryRoll.KIND_DEATH) then
			DB.deleteNode(nodePending);
		end
	end
	ConsciousnessManagerGURPS4e.resolveWaiter(rActor, false);
end

function handleResult(msgOOB)
	if not Session.IsHost then
		return;
	end
	if (msgOOB.sPendingNode or "") ~= "" then
		local nodePending = InjuryRollPendingManagerGURPS4e.findPlayerPendingNode(msgOOB.sPendingNode);
		if nodePending and DB.getValue(nodePending, "malesonly", 0) ~= 1 then
			ActionInjuryRoll.applyOutcome(nil, msgOOB.sOutcome, msgOOB.sPendingNode);
		end
		return;
	end
	InjuryRollQueueManagerGURPS4e.onPlayerResult(msgOOB.sThrownId, msgOOB.sOutcome, msgOOB.sDeclined == "1");
end
