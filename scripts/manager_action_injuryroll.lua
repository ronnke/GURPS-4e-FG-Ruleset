--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Rolls that follow injury (B419-B423): knockdown and stunning, consciousness, death checks and recovery from stun

-- Rolled by the host for the combatant, or by hand from the combat tracker (with the modifier stack)
ACTION_TYPE = "injuryroll";
ACTION_TYPE_MANUAL = "injuryrollmanual";

OOB_MSGTYPE_RESULT = "injuryrollresult";
OOB_MSGTYPE_REMOVE = "injuryrollremove";
OOB_MSGTYPE_USER = "injuryrolluser";
OOB_MSGTYPE_THROW = "injuryrollthrow";
OOB_MSGTYPE_ACTION = "injuryrollaction";
OOB_MSGTYPE_RELEASE = "injuryrollrelease";
OOB_MSGTYPE_FOCUS = "injuryrollfocus";

KIND_KNOCKDOWN = "knockdown";
KIND_CONSCIOUSNESS = "consciousness";
KIND_DEATH = "death";
KIND_STUN = "stun";
KIND_MENTALSTUN = "mentalstun";

MODE_ROLL = "roll";
MODE_MANUAL = "manual";

-- Rolls waiting to be made by hand, on the CT entry
PENDING_LIST = "injuryrolls";

-- The GM's option covers everything the GM runs; each player has a Per User option for the characters they control
OPTION_GM = "AUTOINJROLL";
GM_OFF = "off";
GM_AUTO = "on";
GM_MANUAL = "manual";
OPTION_USER = "PCINJROLL";
USER_AUTO = "auto";
USER_MANUAL = "manual";
-- House rule: the roll to stay conscious comes after the action that calls for it, or before
OPTION_ORDER = "CONSCROLL";
ORDER_AFTER = "after";
-- House rule: how far a knockdown roll fails by decides what it does (see getOutcome)
OPTION_KNOCKDOWN = "KDGRADED";

-- Physical stun comes from injury and is shaken off on HT; mental stun is set by the GM and shaken off on IQ (B420)
EFFECT_PHYSICAL_STUN = "Physical Stun";
EFFECT_MENTAL_STUN = "Mental Stun";
EFFECT_PRONE = "Prone";
EFFECT_SUPINE = "Supine";
EFFECT_KNEELING = "Kneeling";
EFFECT_SEATED = "Seated";
EFFECT_CROUCHED = "Crouched";
EFFECT_DISARMED = "Disarmed";
EFFECT_UNCONSCIOUS = "Unconscious";
EFFECT_MORTAL_WOUND = "Mortally Wounded";
EFFECT_DEAD = "Dead";
-- Added at -10xHP, with no roll (B423)
EFFECT_DESTROYED = "Destroyed";
-- Added at the start of each turn at 0 HP or less: its bearer rolls to stay conscious on acting, and the roll uses it up (B419)
EFFECT_CONSCIOUSNESS = "Consciousness Roll";
-- In the Mental Stun effect, "RECOVER: Will" has the roll to shake it off made on Will; it is made on IQ without it
TAG_RECOVER = "RECOVER";

-- sFilter: the word effects pick the roll out by (the kind, if none); sStun: the effect a success ends
local _tKinds = {
	[KIND_KNOCKDOWN] = { sTag = "[KNOCKDOWN]", sAttribute = "HT", tImmune = { "knockdown" } },
	[KIND_CONSCIOUSNESS] = { sTag = "[CONSCIOUSNESS]", sAttribute = "HT", tImmune = { "consciousness", "consciousness roll", "consciousness rolls", "roll for consciousness", "unconscious" }, bOnePending = true },
	[KIND_DEATH] = { sTag = "[DEATH ROLL]", sAttribute = "HT", tImmune = { "death", "dead" } },
	[KIND_STUN] = { sTag = "[PHYSICAL STUN RECOVERY]", sAttribute = "HT", sFilter = "stun", bOnePending = true, sStun = EFFECT_PHYSICAL_STUN },
	[KIND_MENTALSTUN] = { sTag = "[MENTAL STUN RECOVERY]", sAttribute = "IQ", sFilter = "stun", bOnePending = true, sStun = EFFECT_MENTAL_STUN },
};
-- Death checks come first, then knockdown rolls, then the rest in the order they were called for
local _tKindPriorities = { [KIND_DEATH] = 1, [KIND_KNOCKDOWN] = 2 };
local LAST_PRIORITY = 3;
-- The recovery rolls, in the order they are made at the end of a turn
local _tStunKinds = { KIND_STUN, KIND_MENTALSTUN };
local _tAttributeFields = { HT = "attributes.health", IQ = "attributes.intelligence", Will = "attributes.will" };
-- What the RECOVER tag of the Mental Stun effect can name
local _tRecoverAttributes = { iq = "IQ", intelligence = "IQ", will = "Will", willpower = "Will" };

-- The actions that call for a roll to stay conscious from the bearer of "Consciousness Roll"
local _tStrenuousActions = { ability = true, melee = true, ranged = true, dodge = true, parry = true, block = true };

-- On the computer that made them: actions held back for a roll to stay conscious, by id
local _tWaitingActions = {};
local _nWaitingActions = 0;
-- Host: each combatant's consciousness roll, in the air or in the CT, and the action waiting for it
local _tWaiters = {};

-- CoreRPG entry points for ordinary actions, dice tower actions, and results
local _fnActionRoll = nil;
local _fnRoll = nil;
local _fnResolveAction = nil;

-- What each player chose, by user name. Per User options stay on the player's computer, so each player sends theirs to the host
local _tUserChoices = {};
local _tUserModes = { [USER_AUTO] = MODE_ROLL, [USER_MANUAL] = MODE_MANUAL };

-- Automatic rolls from an injury, by combatant: each is made once the one before it has its result, death checks first
local _tQueues = {};
-- Seconds after which a roll with no result no longer holds the others back
local QUEUE_TIMEOUT = 30;
local function hasTimedOut(nSince)
	return (os.time() - nSince) > QUEUE_TIMEOUT;
end

-- Host: the automatic rolls in the air, by id, until their result comes back or recoverLostRolls gives up on them
local _tThrown = {};
local _nThrown = 0;

-- CoreRPG's handler for dice leaving the hand, which onDiceLaunched wraps
local _fnDiceLaunched = nil;

-- Host: where each combatant's token stood when their turn began, by CT node, and whether a move has called for the roll since
local _tTurnMoves = {};

-- Postures that falling ends
local _tUprightPostures = { EFFECT_CROUCHED, EFFECT_KNEELING, EFFECT_SEATED };

function onInit()
	EffectVarManager.setEffectVar("nInjuryThreshold", { sDBType = "number", sDBField = "injurythreshold" });
	GameManager.addEventFunction("onInjuryPostApply", ActionInjuryRoll.onInjuryPostApply);
	for _,sType in ipairs({ ActionInjuryRoll.ACTION_TYPE, ActionInjuryRoll.ACTION_TYPE_MANUAL }) do
		ActionsManager.registerModHandler(sType, ActionInjuryRoll.modRoll);
		ActionsManager.registerResultHandler(sType, ActionInjuryRoll.onRoll);
	end
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_RESULT, ActionInjuryRoll.handleResult);
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_REMOVE, ActionInjuryRoll.handleRemove);
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_USER, ActionInjuryRoll.handleUserChoice);
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_THROW, ActionInjuryRoll.handleThrow);
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_ACTION, ActionInjuryRoll.handleAction);
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_RELEASE, ActionInjuryRoll.handleRelease);
	OOBManager.registerOOBMsgHandler(ActionInjuryRoll.OOB_MSGTYPE_FOCUS, ActionInjuryRoll.handlePendingFocus);

	-- A BEFORE check suspends the action before CoreRPG applies modifiers or rolls.
	-- The dice tower enters at ActionsManager.roll after modifiers have been applied.
	_fnActionRoll = ActionsManager.actionRoll;
	ActionsManager.actionRoll = ActionInjuryRoll.actionRoll;
	_fnRoll = ActionsManager.roll;
	ActionsManager.roll = ActionInjuryRoll.roll;

	-- onActionPostResolve runs before CoreRPG sends its completion notification.
	_fnResolveAction = ActionsManager.resolveAction;
	ActionsManager.resolveAction = ActionInjuryRoll.resolveAction;

	-- CoreRPG registers DiceManager.onDiceLaunched as the dice handler once the tabletop is up, so it picks up this one
	_fnDiceLaunched = DiceManager.onDiceLaunched;
	DiceManager.onDiceLaunched = ActionInjuryRoll.onDiceLaunched;

	if not Session.IsHost then
		OptionsManager.registerCallback(ActionInjuryRoll.OPTION_USER, ActionInjuryRoll.sendUserChoice);
	end
end

function onTabletopInit()
	-- Values from before the options were Off, Auto, Manual for the GM and Auto, Manual for a player
	if Session.IsHost then
		local sOption = OptionsManager.getOption(ActionInjuryRoll.OPTION_GM);
		if (sOption ~= ActionInjuryRoll.GM_OFF) and (sOption ~= ActionInjuryRoll.GM_AUTO) and (sOption ~= ActionInjuryRoll.GM_MANUAL) then
			OptionsManager.setOption(ActionInjuryRoll.OPTION_GM, ActionInjuryRoll.GM_AUTO);
		end
		-- A player who leaves, or lets go of a character, cannot send the result of a roll handed to them
		User.addEventHandler("onLogin", ActionInjuryRoll.onUserLogin);
		User.addEventHandler("onIdentityActivation", ActionInjuryRoll.onIdentityActivation);
		Token.addEventHandler("onMove", ActionInjuryRoll.onTokenMove);
	else
		if not _tUserModes[OptionsManager.getOption(ActionInjuryRoll.OPTION_USER)] then
			OptionsManager.setOption(ActionInjuryRoll.OPTION_USER, ActionInjuryRoll.USER_AUTO);
		end
		ActionInjuryRoll.sendUserChoice();
	end
end

-- With "Chat: Show GM rolls" off, CoreRPG hides every throw the GM makes. A PC's HT roll after injury stays in view
function onDiceLaunched(draginfo)
	local vResult = _fnDiceLaunched(draginfo);
	if Session.IsHost and draginfo.getSecret() then
		local sType = draginfo.getType();
		if (sType == ActionInjuryRoll.ACTION_TYPE) or (sType == ActionInjuryRoll.ACTION_TYPE_MANUAL) then
			draginfo.setSlot(1);
			if (draginfo.getMetaData("sShown") == "1") and (draginfo.getMetaData("sHidden") ~= "1") then
				draginfo.setSecret(false);
			end
		end
	end
	return vResult;
end

--
-- Who is rolled for
--

-- A player tells the host their Per User choice, on joining and whenever they change it
function sendUserChoice()
	Comm.deliverOOBMessage({
		type = ActionInjuryRoll.OOB_MSGTYPE_USER,
		user = Session.UserName,
		sChoice = OptionsManager.getOption(ActionInjuryRoll.OPTION_USER),
	}, "");
end

function handleUserChoice(msgOOB)
	if Session.IsHost and ((msgOOB.user or "") ~= "") then
		_tUserChoices[msgOOB.user] = _tUserModes[msgOOB.sChoice or ""] and msgOOB.sChoice or nil;
	end
end

-- The choice of the player who owns a PC: USER_AUTO, USER_MANUAL, or nil when no player owns it or theirs is not known
function getUserChoice(rActor)
	local sOwner = DB.getOwner(ActorManager.getCreatureNode(rActor)) or "";
	if sOwner == "" then
		return nil;
	end
	return _tUserChoices[sOwner];
end

-- MODE_ROLL or MODE_MANUAL for everyone the GM runs; nil when the GM's option is Off
local function getGMMode()
	local sOption = OptionsManager.getOption(ActionInjuryRoll.OPTION_GM);
	if (sOption == "") or (sOption == ActionInjuryRoll.GM_OFF) then
		return nil;
	end
	return (sOption == ActionInjuryRoll.GM_MANUAL) and ActionInjuryRoll.MODE_MANUAL or ActionInjuryRoll.MODE_ROLL;
end

-- MODE_ROLL, MODE_MANUAL or nil when the GM's option is Off; a PC follows its player's option, everyone else the GM's
function getMode(rActor)
	local sGMMode = getGMMode();
	if sGMMode and ActorManager.isPC(rActor) then
		return _tUserModes[ActionInjuryRoll.getUserChoice(rActor) or ""] or sGMMode;
	end
	return sGMMode;
end

local function isCombatant(rActor)
	return (rActor ~= nil) and (ActorManager.getCTNode(rActor) ~= nil);
end

local function resolveCombatant(v)
	local rActor = ActorManager.resolveActor(v);
	return isCombatant(rActor) and rActor or nil;
end

local function isCharacterOrNPC(rActor)
	return ActorManager.isPC(rActor) or ActorManager.isRecordType(rActor, "npc");
end

-- Only the host rolls, and only for characters and NPCs in the combat tracker
local function getCombatantMode(rActor)
	if not Session.IsHost or not isCombatant(rActor) or not isCharacterOrNPC(rActor) then
		return nil;
	end
	return ActionInjuryRoll.getMode(rActor);
end

-- An effect that is switched off does not count
local function hasEffect(rActor, sName)
	return #EffectManagerGURPS4e.getEffectNodesByName(rActor, sName, true) > 0;
end

-- A condition that is there but switched off is switched back on
local function addOutcomeCondition(rActor, sCondition)
	EffectManagerGURPS4e.addAutoCondition(rActor, sCondition, nil, true);
end

-- Prone, unless already lying down
local function fall(rActor)
	if hasEffect(rActor, ActionInjuryRoll.EFFECT_PRONE) or hasEffect(rActor, ActionInjuryRoll.EFFECT_SUPINE) then
		return;
	end
	for _,sPosture in ipairs(_tUprightPostures) do
		EffectManagerGURPS4e.removeEffectsByName(rActor, sPosture);
	end
	addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_PRONE);
end

-- A kind of roll its bearer never makes: "IMMUNE: knockdown"
local function isImmune(rActor, sKind)
	local tWords = _tKinds[sKind].tImmune;
	return (tWords ~= nil) and EffectManagerGURPS4e.hasImmunity(rActor, tWords);
end

-- A condition its bearer cannot be given: "IMMUNE: unconscious", "IMMUNE: dead", "IMMUNE: destroyed"
local function isImmuneToCondition(rActor, sCondition)
	return EffectManagerGURPS4e.isImmuneToEffect(rActor, { sName = sCondition });
end

-- Through CoreRPG's condition lookup, so one behind a conditional counts while it holds: "Fragile; IF: -1HP; Dead"
local function hasConditionEffect(rActor, sEffect)
	return (rActor ~= nil) and EffectManager.hasCondition(rActor, sEffect, { bIgnoreExpire = true });
end

local function hasDeathEffect(rActor)
	return hasConditionEffect(rActor, ActionInjuryRoll.EFFECT_DEAD) or hasConditionEffect(rActor, ActionInjuryRoll.EFFECT_DESTROYED);
end

-- Dead by effect, or by HP: at -5xHP unless "IMMUNE: dead" (or "death"), and at -10xHP unless "IMMUNE: destroyed"
function isDead(rActor)
	if hasDeathEffect(rActor) then
		return true;
	end
	local _, sStatus = ActorManagerGURPS4e.getInjuryPercent(rActor);
	local bDestroyed = (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED);
	if bDestroyed and not isImmuneToCondition(rActor, ActionInjuryRoll.EFFECT_DESTROYED) then
		return true;
	end
	return (bDestroyed or (sStatus == ActorManagerGURPS4e.STATUS_HEALTH_DEAD)) and not isImmune(rActor, ActionInjuryRoll.KIND_DEATH);
end

-- Dead, mortally wounded or unconscious (by effect or by FP): no knockdown, consciousness or stun rolls, and counted as dying or dead
function isDown(rActor)
	if ActionInjuryRoll.isDead(rActor) or hasConditionEffect(rActor, ActionInjuryRoll.EFFECT_MORTAL_WOUND) or hasConditionEffect(rActor, ActionInjuryRoll.EFFECT_UNCONSCIOUS) then
		return true;
	end
	local _, sFatigueStatus = ActorManagerGURPS4e.getFatiguePercent(rActor);
	return (sFatigueStatus == ActorManagerGURPS4e.STATUS_FATIGUE_UNCONSCIOUS);
end

-- The dead need no more rolls, and anyone down needs only death checks
local function isRollNeeded(rActor, sKind)
	if sKind == ActionInjuryRoll.KIND_DEATH then
		return not ActionInjuryRoll.isDead(rActor);
	end
	return not ActionInjuryRoll.isDown(rActor);
end

--
-- When a roll is due
--

-- Marks only threshold effects so changes to maximum HP or injury do not undo other causes of death.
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
	if (nAfter < nLine) or not bCanHave or hasEffect(rActor, sEffect) then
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

-- Host: Dead at -5xHP and Destroyed at -10xHP follow the injury, whatever the option for the rolls says. True when dead by effect
function applyDeathByInjury(rActor, nLostAfter, bPrivateResult)
	if not Session.IsHost or not isCombatant(rActor) then
		return false;
	end
	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	if isCharacterOrNPC(rActor) then
		local bAutomatic = InjuryManagerGURPS4e.hasAutoConditions();
		local nAfter = InjuryManagerGURPS4e.getMultiplesBelowZero(nHP, nLostAfter);
		-- One message when both come at once
		local bDestroyed = updateDeathEffect(rActor, ActionInjuryRoll.EFFECT_DESTROYED, InjuryManagerGURPS4e.DESTROYED_MULTIPLE, nAfter,
			bAutomatic and not isImmuneToCondition(rActor, ActionInjuryRoll.EFFECT_DESTROYED), "injuryroll_message_destroyed", bPrivateResult);
		updateDeathEffect(rActor, ActionInjuryRoll.EFFECT_DEAD, InjuryManagerGURPS4e.DEATH_MULTIPLE, nAfter,
			bAutomatic and not isImmune(rActor, ActionInjuryRoll.KIND_DEATH), (not bDestroyed) and "injuryroll_message_dead" or nil, bPrivateResult);
	end
	if hasDeathEffect(rActor) then
		-- A conditional that has just come true leaves rolls waiting as well
		ActionInjuryRoll.removeUnneededPending(rActor);
		return true;
	end
	return false;
end

-- nLostBefore is the HP lost before this injury; tWound is the hit as the damage window had it, nil for injury without one
function onInjuryPostApply(_, rTarget, tApplyData)
	-- A vehicle has no DX or IQ for Shock to lower.
	if (tApplyData.sPool ~= "HP") or (tApplyData.nDelta <= 0) or ActorManager.isRecordType(rTarget, "vehicle") then
		return;
	end
	InjuryManagerGURPS4e.applyShock(rTarget, tApplyData.nDelta);
	ActionInjuryRoll.onInjury(rTarget, tApplyData.nBefore, tApplyData.nDelta, tApplyData.tHit, tApplyData.bPrivateResult);
end

function onInjury(rActor, nLostBefore, nInjury, tWound, bPrivateResult)
	ActionInjuryRoll.recoverLostRolls();
	local nLostAfter = nLostBefore + nInjury;
	local bDead = ActionInjuryRoll.applyDeathByInjury(rActor, nLostAfter, bPrivateResult);
	local sMode = getCombatantMode(rActor);
	local nHP = sMode and ActorManagerGURPS4e.getHitPoints(rActor) or 0;
	if bDead or (nHP <= 0) then
		return;
	end

	if not isImmune(rActor, ActionInjuryRoll.KIND_DEATH) then
		local nChecks = InjuryManagerGURPS4e.getDeathChecks(nHP, nLostBefore, nLostAfter);
		-- One for each multiple of HP this injury passed
		for _ = 1, nChecks do
			ActionInjuryRoll.request(rActor, sMode, ActionInjuryRoll.KIND_DEATH, 0, nil, nil, bPrivateResult);
		end
	end

	-- Knockdown comes after the death checks, and only for someone who is still up
	if tWound and not ActionInjuryRoll.isDown(rActor) and not isImmune(rActor, ActionInjuryRoll.KIND_KNOCKDOWN) then
		local tWoundEffects = InjuryManagerGURPS4e.getWoundEffects({
			sHitLocation = tWound.sHitLocation or "",
			sInjuryTolerance = tWound.sInjuryTolerance or "",
			sDamageType = tWound.sDamageType or "",
			nInjury = nInjury,
			nHP = nHP,
		});
		if tWoundEffects.nKnockdown then
			ActionInjuryRoll.request(rActor, sMode, ActionInjuryRoll.KIND_KNOCKDOWN, tWoundEffects.nKnockdown, tWoundEffects.sLocation, tWoundEffects.bMalesOnly, bPrivateResult);
		end
	end

	ActionInjuryRoll.startQueue(rActor);
end

-- A roll at the end of each turn to recover from each kind of stun: HT for physical stun, IQ for mental stun
function onActorEndTurn(rActor)
	ActionInjuryRoll.recoverLostRolls();
	local sMode = getCombatantMode(rActor);
	if not sMode then
		return;
	end
	local bDown = ActionInjuryRoll.isDown(rActor);
	for _,sKind in ipairs(_tStunKinds) do
		if bDown or not hasEffect(rActor, _tKinds[sKind].sStun) then
			ActionInjuryRoll.removePendingKind(rActor, sKind);
		else
			ActionInjuryRoll.request(rActor, sMode, sKind, 0);
		end
	end
	ActionInjuryRoll.startQueue(rActor);
end

--
-- Rolls and reminders
--

-- What a kind of roll is made against. For mental stun the effect itself can say: "Mental Stun; RECOVER: Will"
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

-- A hidden combatant's rolls are GM-only. Otherwise a PC's are always shown, and an NPC's follow "Chat: Show GM rolls"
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
	elseif ActorManager.isPC(rActor) then
		-- The GM throws these for the player: the dice are shown too (see onDiceLaunched)
		rRoll.sShown = "1";
	end
	return rRoll;
end

-- Queued for startQueue, or left in the combat tracker with a reminder in chat; never rolled with no score to roll against
function request(rActor, sMode, sKind, nMod, sLocation, bMalesOnly, bPrivateResult)
	local rRoll = ActionInjuryRoll.getRoll(rActor, sKind, nMod, sLocation, bMalesOnly, bPrivateResult);
	if (sMode == ActionInjuryRoll.MODE_ROLL) and (rRoll.nTarget > 0) and not bMalesOnly then
		ActionInjuryRoll.enqueue(rActor, rRoll);
		return;
	end
	ActionInjuryRoll.addPending(rActor, rRoll);
	ActionInjuryRoll.remind(rActor, rRoll);
end

--
-- Automatic rolls in order
--

local function getKindPriority(sKind)
	return _tKindPriorities[sKind] or LAST_PRIORITY;
end

function enqueue(rActor, rRoll)
	local sCT = ActorManager.getCTNodeName(rActor);
	local tQueue = _tQueues[sCT];
	if not tQueue then
		tQueue = { tRolls = {} };
		_tQueues[sCT] = tQueue;
	end
	local nPriority = getKindPriority(rRoll.sKind);
	local nPos = 1;
	while tQueue.tRolls[nPos] and (getKindPriority(tQueue.tRolls[nPos].sKind) <= nPriority) do
		nPos = nPos + 1;
	end
	rRoll.sQueued = "1";
	table.insert(tQueue.tRolls, nPos, rRoll);
end

-- Starts the rolls unless one is still in the air
function startQueue(rActor)
	local tQueue = _tQueues[ActorManager.getCTNodeName(rActor)];
	if tQueue and (not tQueue.nRolledAt or hasTimedOut(tQueue.nRolledAt)) then
		ActionInjuryRoll.rollNextQueued(rActor);
	end
end

-- Throws the next roll in line that is still needed
function rollNextQueued(rActor)
	local sCT = ActorManager.getCTNodeName(rActor);
	local tQueue = _tQueues[sCT];
	if not tQueue then
		return;
	end
	while tQueue.tRolls[1] do
		local rRoll = table.remove(tQueue.tRolls, 1);
		if isRollNeeded(rActor, rRoll.sKind) then
			tQueue.nRolledAt = os.time();
			ActionInjuryRoll.throw(rActor, rRoll);
			return;
		end
	end
	_tQueues[sCT] = nil;
end

--
-- Who throws an automatic roll
--

-- The connected player who owns a PC and has it active
local function getActiveOwner(rActor)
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

-- Host: an automatic roll is in the air, with sUser to throw it ("" for the GM). Returns its id
local function track(rActor, rRoll, sUser)
	_nThrown = _nThrown + 1;
	local sId = tostring(_nThrown);
	_tThrown[sId] = {
		sActor = ActorManager.getCTNodeName(rActor), sKind = rRoll.sKind, bQueued = (rRoll.sQueued == "1"),
		-- For a result that never comes: who has the roll, since when, and what it takes to make it again
		sUser = sUser, nAt = os.time(), nMod = rRoll.nMod, sLocation = rRoll.sLocation, bMalesOnly = (rRoll.sMalesOnly == "1"),
		bPrivateResult = (rRoll.sHidden == "1"),
	};
	return sId;
end

-- Host: the roll carries its id, as CoreRPG says nothing of one the GM cancels in the manual dice window
local function throwAsGM(rActor, rRoll)
	rRoll.sThrownId = track(rActor, rRoll, "");
	ActionsManager.performAction(nil, rActor, rRoll);
end

-- A PC's roll is thrown by its player's client; the GM throws for NPCs, hidden combatants and PCs with no player connected
function throw(rActor, rRoll)
	local sOwner = (not rRoll.bSecret) and getActiveOwner(rActor) or nil;
	if not sOwner then
		throwAsGM(rActor, rRoll);
		return;
	end

	local sId = track(rActor, rRoll, sOwner);
	Comm.deliverOOBMessage({
		type = ActionInjuryRoll.OOB_MSGTYPE_THROW,
		sId = sId,
		sActor = ActorManager.getCTNodeName(rActor),
		sKind = rRoll.sKind,
		nMod = rRoll.nMod,
		sLocation = rRoll.sLocation,
		sMalesOnly = rRoll.sMalesOnly or "",
	}, sOwner);
end

-- On the player's client: throws the roll the host asked for, or tells the host it will not
function handleThrow(msgOOB)
	if Session.IsHost then
		return;
	end
	local rActor = _tKinds[msgOOB.sKind or ""] and ActorManager.resolveActor(msgOOB.sActor);
	if not rActor or not ActorManager.isPC(rActor) or not DB.isOwner(ActorManager.getCreatureNode(rActor)) then
		Comm.deliverOOBMessage({ type = ActionInjuryRoll.OOB_MSGTYPE_RESULT, sThrownId = msgOOB.sId, sDeclined = "1" }, "");
		return;
	end
	local rRoll = ActionInjuryRoll.getRoll(rActor, msgOOB.sKind, tonumber(msgOOB.nMod) or 0, msgOOB.sLocation, (msgOOB.sMalesOnly == "1"));
	rRoll.sThrownId = msgOOB.sId;
	ActionsManager.performAction(nil, rActor, rRoll);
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

-- "HT-5": the roll as written, without the combatant's score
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

-- CHECK and the attribute's own tags; filters: "knockdown", "consciousness", "death", "stun" and the hit location
function modRoll(rSource, rTarget, rRoll)
	local tKind = _tKinds[rRoll.sKind or ""] or {};
	local sAttribute = rRoll.sTargetDesc or tKind.sAttribute or "HT";
	local tTags = { EffectManagerGURPS4e.TAG_CHECK };
	for _,sTag in ipairs(EffectManagerGURPS4e.getAttributeTags(sAttribute)) do
		table.insert(tTags, sTag);
	end
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, tTags, { "attribute", sAttribute, tKind.sFilter or rRoll.sKind, rRoll.sLocation });
end

--
-- Rolls waiting in the combat tracker to be made by hand
--

local function getPendingNodes(rActor, sKind)
	local tNodes = {};
	for _,nodePending in ipairs(DB.getChildList(ActorManager.getCTNode(rActor), ActionInjuryRoll.PENDING_LIST)) do
		if not sKind or (DB.getValue(nodePending, "kind", "") == sKind) then
			table.insert(tNodes, nodePending);
		end
	end
	return tNodes;
end

function addPending(rActor, rRoll)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT or (_tKinds[rRoll.sKind].bOnePending and (#getPendingNodes(rActor, rRoll.sKind) > 0)) then
		return;
	end
	local nOrder = 0;
	for _,nodeOther in ipairs(getPendingNodes(rActor)) do
		nOrder = math.max(nOrder, DB.getValue(nodeOther, "order", 0));
	end
	local nodePending = DB.createChild(DB.createChild(nodeCT, ActionInjuryRoll.PENDING_LIST));
	local bPrivate = rRoll.sHidden == "1";
	local bMalesOnly = rRoll.sMalesOnly == "1";
	DB.setValue(nodePending, "privatechat", "number", bPrivate and 1 or 0);
	DB.setValue(nodePending, "order", "number", nOrder + 1);
	DB.setValue(nodePending, "modifier", "number", rRoll.nMod);
	DB.setValue(nodePending, "location", "string", rRoll.sLocation);
	DB.setValue(nodePending, "malesonly", "number", bMalesOnly and 1 or 0);
	-- Last: an open combat tracker fills the section in on it
	DB.setValue(nodePending, "kind", "string", rRoll.sKind);
	if Session.IsHost then
		local sPendingNode = DB.getPath(nodePending);
		local sCombatant = DB.getPath(nodeCT);
		WindowManagerGURPS4e.showPendingAction(sPendingNode, sCombatant, "sub_injuryrolls");
		local sOwner = not rRoll.bSecret and not bPrivate and not bMalesOnly and getActiveOwner(rActor);
		if sOwner then
			Comm.deliverOOBMessage({
				type = ActionInjuryRoll.OOB_MSGTYPE_FOCUS,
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

-- For the combat tracker's list: true when the first entry goes below the second
function comparePending(nodePending1, nodePending2)
	local nPriority1 = getKindPriority(DB.getValue(nodePending1, "kind", ""));
	local nPriority2 = getKindPriority(DB.getValue(nodePending2, "kind", ""));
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
	for _,nodePending in ipairs(getPendingNodes(rActor, sKind)) do
		DB.deleteNode(nodePending);
	end
end

-- The combatant and the roll of an entry in its list
function getPendingRoll(nodePending, bApplyGroinPenalty)
	local bPrivateResult = nodePending and ActionInjuryRoll.isPendingPrivate(nodePending);
	if bPrivateResult and not Session.IsHost then
		return nil, nil;
	end
	local sKind = nodePending and DB.getValue(nodePending, "kind", "") or "";
	local rActor = _tKinds[sKind] and ActorManager.resolveActor(DB.getChild(nodePending, "..."));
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

-- What the combat tracker shows for a waiting roll
function getPendingInfo(nodePending)
	local rActor, rRoll, bChooseGroinPenalty = ActionInjuryRoll.getPendingRoll(nodePending);
	if not rRoll then
		return nil;
	end
	local sKind, nMod, nScore, sLocation = rRoll.sKind, rRoll.nMod, rRoll.nTarget, rRoll.sLocation;
	local nValue = ActionsManagerGURPS4e.getRollPreview(rActor, rRoll) or (nScore + nMod);

	local sTitle = Interface.getString("injuryroll_title_" .. sKind);
	if sLocation ~= "" then
		sTitle = string.format("%s: %s", sTitle, sLocation);
	end
	-- The note says where a modifier comes from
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
	local rActor, rRoll, bChooseGroinPenalty = ActionInjuryRoll.getPendingRoll(nodePending, bApplyGroinPenalty);
	if bChooseGroinPenalty and (not Session.IsHost or bApplyGroinPenalty == nil) then
		return;
	end
	if rRoll then
		-- A GM who holds Ctrl means the roll to stay hidden, a PC's too
		if Session.IsHost and Input.isControlPressed() then
			rRoll.sHidden = "1";
		end
		ActionsManagerGURPS4e.performAction(nil, rActor, rRoll);
	end
end

local function findPendingNode(sPath)
	local nodePending = ((sPath or "") ~= "") and DB.findNode(sPath) or nil;
	local nodeList = nodePending and DB.getParent(nodePending);
	local nodeCT = nodeList and DB.getParent(nodeList);
	if not nodeCT or DB.getName(nodeList) ~= ActionInjuryRoll.PENDING_LIST or not CombatManager.isTrackerCT(nodeCT) then
		return;
	end
	local sCombatantPath = CombatManager.getTrackerCombatantPath(CombatManager.getTrackerKeyFromCT(nodeCT));
	if UtilityManager.isPathMatch(DB.getPath(nodeCT), sCombatantPath) then
		return nodePending;
	end
end

local function findPlayerPendingNode(sPath)
	local nodePending = findPendingNode(sPath);
	if not nodePending or ActionInjuryRoll.isPendingPrivate(nodePending) then
		return;
	end
	local rActor = ActorManager.resolveActor(DB.getChild(nodePending, "..."));
	local nodeChar = ActorManager.isPC(rActor) and ActorManager.getCreatureNode(rActor);
	if nodeChar and (DB.getOwner(nodeChar) or "") ~= "" then
		return nodePending;
	end
end

local function resolveWaiterForCombatant(sCT, bGo)
	local tWaiter = _tWaiters[sCT];
	if tWaiter then
		_tWaiters[sCT] = nil;
		if not bGo and tWaiter.fnDropped then
			tWaiter.fnDropped();
		end
		ActionInjuryRoll.release(tWaiter.sUser, tWaiter.sId, bGo);
	end
end

local function resolveWaiter(rActor, bGo)
	resolveWaiterForCombatant(ActorManager.getCTNodeName(rActor), bGo);
end

local function removePendingNode(nodePending)
	if not nodePending then
		return;
	end
	local sPath = DB.getPath(nodePending);
	local sCT = DB.getPath(DB.getChild(nodePending, "..."));
	local tWaiter = _tWaiters[sCT];
	DB.deleteNode(nodePending);
	if tWaiter and tWaiter.sPendingNode == sPath then
		resolveWaiterForCombatant(sCT, false);
	end
end

function removePending(nodePending)
	if not nodePending then
		return;
	end
	local sPath = DB.getPath(nodePending);
	if Session.IsHost then
		removePendingNode(findPendingNode(sPath));
	else
		Comm.deliverOOBMessage({ type = ActionInjuryRoll.OOB_MSGTYPE_REMOVE, sPendingNode = sPath }, "");
	end
end

function handleRemove(msgOOB)
	if Session.IsHost then
		removePendingNode(findPlayerPendingNode(msgOOB.sPendingNode));
	end
end

--
-- Staying conscious at 0 HP or less
--

-- -1 for each full multiple of HP below zero (B419); nil above 0 HP
local function getInjuryModifier(rActor)
	return InjuryManagerGURPS4e.getConsciousnessModifier(ActorManagerGURPS4e.getHitPoints(rActor), ActorManagerGURPS4e.getInjury(rActor));
end

local function isAtZeroOrBelow(rActor)
	return getInjuryModifier(rActor) ~= nil;
end

-- nil for those who are down or cannot fall unconscious
local function getConsciousnessRollModifier(rActor)
	if ActionInjuryRoll.isDown(rActor) or isImmune(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS) then
		return nil;
	end
	return getInjuryModifier(rActor) or 0;
end

-- The effect that calls for the roll, while it is on: not switched off, and not used up for now
local function getActiveConsciousnessEffect(rActor)
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, ActionInjuryRoll.EFFECT_CONSCIOUSNESS)) do
		if DB.getValue(nodeEffect, "isactive", 0) == 1 then
			return nodeEffect;
		end
	end
	return nil;
end

-- Host: the roll uses the effect as its expiry setting says: ACTN (as added) and ROLL end it, 1/RD rests it, ALL keeps it
local function useConsciousnessEffect(rActor)
	local nodeEffect = getActiveConsciousnessEffect(rActor);
	if nodeEffect then
		EffectManager.applyEffectExpiration(nodeEffect, 1);
	end
end

-- Host: the roll is no longer called for, whatever the effect's expiry setting
local function expireConsciousnessEffect(rActor)
	for _,nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, ActionInjuryRoll.EFFECT_CONSCIOUSNESS)) do
		EffectManager.expireEffectByNode(rActor, nodeEffect);
	end
end

local function getTokenPlace(nodeCT)
	local tokenCT = CombatManager.getTokenFromCT(nodeCT);
	if not tokenCT then
		return {};
	end
	local nX, nY = tokenCT.getPosition();
	return { nX = nX, nY = nY, sMap = DB.getPath(tokenCT.getContainerNode()) };
end

-- Back to where the turn began, if the token is still on that map
local function returnToken(nodeCT, tPlace)
	local tokenCT = CombatManager.getTokenFromCT(nodeCT);
	if tokenCT and (DB.getPath(tokenCT.getContainerNode()) == tPlace.sMap) then
		tokenCT.setPosition(tPlace.nX, tPlace.nY);
	end
end

-- A new turn at 0 HP or less: "Consciousness Roll" is added, and at no other time. It stays until its bearer acts
function onActorStartTurn(rActor)
	ActionInjuryRoll.recoverLostRolls();
	if not rActor then
		return;
	end
	_tTurnMoves[ActorManager.getCTNodeName(rActor)] = getTokenPlace(ActorManager.getCTNode(rActor));
	if not getCombatantMode(rActor) then
		return;
	end
	if isImmune(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS) then
		-- One left from before the immunity
		expireConsciousnessEffect(rActor);
	elseif isAtZeroOrBelow(rActor) and not ActionInjuryRoll.isDown(rActor) then
		EffectManagerGURPS4e.addAutoCondition(rActor, ActionInjuryRoll.EFFECT_CONSCIOUSNESS);
	end
end

-- Host: hit points or injury changed (from InjuryManagerGURPS4e). Nobody above 0 HP has to roll to stay conscious
function onHitPointsChanged(nodeActor)
	local rActor = Session.IsHost and resolveCombatant(nodeActor);
	if not rActor then
		return;
	end
	if not isAtZeroOrBelow(rActor) then
		expireConsciousnessEffect(rActor);
		ActionInjuryRoll.removePendingKind(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS);
		local sCT = ActorManager.getCTNodeName(rActor);
		for sId,tThrown in pairs(_tThrown) do
			if (tThrown.sActor == sCT) and (tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS) then
				_tThrown[sId] = nil;
			end
		end
		resolveWaiter(rActor, not ActionInjuryRoll.isDown(rActor));
	end

	if not InjuryManagerGURPS4e.isApplyingHPInjury(rActor) then
		ActionInjuryRoll.applyDeathByInjury(rActor, ActorManagerGURPS4e.getInjury(rActor));
	end
end

-- True for a combatant whose next action calls for a roll to stay conscious, as far as this computer can tell: the host decides
local function hasConsciousnessRollDue(rSource)
	return isCombatant(rSource) and (getGMMode() ~= nil) and (getActiveConsciousnessEffect(rSource) ~= nil);
end

local function isConsciousnessRollDue(rSource, sType)
	return (_tStrenuousActions[sType or ""] == true) and hasConsciousnessRollDue(rSource);
end

local function isRollAfterAction()
	return OptionsManager.isOption(ActionInjuryRoll.OPTION_ORDER, ActionInjuryRoll.ORDER_AFTER);
end

-- Tells the host that a combatant is acting; sId names the action this computer is holding back, if any
local function notifyAction(rSource, sId)
	if Session.IsHost then
		ActionInjuryRoll.applyAction(rSource, "", sId);
	else
		Comm.deliverOOBMessage({
			type = ActionInjuryRoll.OOB_MSGTYPE_ACTION,
			user = Session.UserName,
			sActor = ActorManager.getCTNodeName(rSource),
			sId = sId,
		}, "");
	end
end

local function holdAction(rSource, fnResume, fnCancel)
	_nWaitingActions = _nWaitingActions + 1;
	local sId = tostring(_nWaitingActions);
	_tWaitingActions[sId] = { fnResume = fnResume, fnCancel = fnCancel };
	notifyAction(rSource, sId);
end

-- With the roll to stay conscious made first, the action is held back for its result.
function actionRoll(rSource, vPreTargeted, rRolls)
	if rRolls and not isRollAfterAction() and isConsciousnessRollDue(rSource, rRolls.sDragType or (rRolls[1] and rRolls[1].sType)) then
		holdAction(rSource, function() _fnActionRoll(rSource, vPreTargeted, rRolls); end, function()
			for _,rRoll in ipairs(rRolls) do
				DefenseQueueManagerGURPS4e.cancelPendingRoll(rRoll.sPendingDefense);
			end
		end);
		return;
	end
	return _fnActionRoll(rSource, vPreTargeted, rRolls);
end

function roll(rSource, vTargets, rRoll, bMultiTarget)
	if Session.IsHost and rRoll and rRoll.bTower and not isRollAfterAction() and isConsciousnessRollDue(rSource, rRoll.sType) then
		holdAction(rSource, function() _fnRoll(rSource, vTargets, rRoll, bMultiTarget); end);
		return;
	end
	return _fnRoll(rSource, vTargets, rRoll, bMultiTarget);
end

-- In place of ActionsManager.resolveAction: with the roll to stay conscious made after the action, it is called for here
function resolveAction(rSource, rTarget, rRoll)
	_fnResolveAction(rSource, rTarget, rRoll);
	if rRoll and isRollAfterAction() and isConsciousnessRollDue(rSource, rRoll.sType) then
		notifyAction(rSource, "");
	end
end

-- Host: moving on a map in one's own turn is an action too, once a turn. The move is already made, so the roll follows it;
-- with the roll made before the action, a failure puts the token back where the turn began
function onTokenMove(tokenMap)
	local nodeCT = CombatManager.getCTFromToken(tokenMap);
	if not nodeCT or not CombatManager.isActive(nodeCT) then
		return;
	end
	local sCT = DB.getPath(nodeCT);
	local tTurn = _tTurnMoves[sCT] or {};
	_tTurnMoves[sCT] = tTurn;
	local rActor = ActorManager.resolveActor(nodeCT);
	if tTurn.bRolled or not hasConsciousnessRollDue(rActor) then
		return;
	end
	tTurn.bRolled = true;
	local fnDropped = nil;
	if tTurn.sMap and not isRollAfterAction() then
		fnDropped = function()
			returnToken(nodeCT, tTurn);
		end;
	end
	ActionInjuryRoll.applyAction(rActor, "", "", fnDropped);
end

function handleAction(msgOOB)
	if not Session.IsHost or ((msgOOB.user or "") == "") then
		return;
	end
	local rActor = ActorManager.resolveActor(msgOOB.sActor);
	if rActor then
		ActionInjuryRoll.applyAction(rActor, msgOOB.user, msgOOB.sId or "");
	else
		ActionInjuryRoll.release(msgOOB.user, msgOOB.sId or "", true);
	end
end

-- Host: a combatant with "Consciousness Roll" acts; sUser ("" for the host) holds the action sId back ("" for none).
-- fnDropped undoes an action that could not be held back, when the roll fails
function applyAction(rActor, sUser, sId, fnDropped)
	ActionInjuryRoll.recoverLostRolls();
	sId = sId or "";
	local sMode = getCombatantMode(rActor);
	local nMod = nil;
	if sMode and getActiveConsciousnessEffect(rActor) then
		nMod = getConsciousnessRollModifier(rActor);
	end
	if not nMod then
		if sMode and isImmune(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS) then
			expireConsciousnessEffect(rActor);
		end
		if sId ~= "" then
			ActionInjuryRoll.release(sUser, sId, not ActionInjuryRoll.isDown(rActor));
		end
		return;
	end

	-- Keep the triggering action while its roll is in the air or waiting in the tracker.
	local sCT = ActorManager.getCTNodeName(rActor);
	local tWaiter = _tWaiters[sCT];
	if tWaiter then
		if (tWaiter.sId == "") then
			tWaiter.sUser, tWaiter.sId = sUser, sId;
		elseif (sId ~= "") and ((tWaiter.sUser ~= sUser) or (tWaiter.sId ~= sId)) then
			ActionInjuryRoll.release(sUser, sId, false);
		end
		tWaiter.fnDropped = tWaiter.fnDropped or fnDropped;
		return;
	end

	tWaiter = { sUser = sUser, sId = sId, nAt = os.time(), fnDropped = fnDropped };
	_tWaiters[sCT] = tWaiter;
	local rRoll = ActionInjuryRoll.getRoll(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS, nMod);
	local nodePending = getPendingNodes(rActor, ActionInjuryRoll.KIND_CONSCIOUSNESS)[1];
	if nodePending then
		tWaiter.sPendingNode = DB.getPath(nodePending);
		return;
	end
	if (sMode ~= ActionInjuryRoll.MODE_ROLL) or (rRoll.nTarget <= 0) then
		nodePending = ActionInjuryRoll.addPending(rActor, rRoll);
		if nodePending then
			tWaiter.sPendingNode = DB.getPath(nodePending);
			ActionInjuryRoll.remind(rActor, rRoll);
		else
			resolveWaiter(rActor, false);
		end
		return;
	end
	ActionInjuryRoll.throw(rActor, rRoll);
end

function release(sUser, sId, bGo)
	if (sId or "") == "" then
		return;
	end
	if (sUser or "") == "" then
		ActionInjuryRoll.resumeAction(sId, bGo);
	else
		Comm.deliverOOBMessage({ type = ActionInjuryRoll.OOB_MSGTYPE_RELEASE, sId = sId, sGo = bGo and "1" or "0" }, sUser);
	end
end

function handleRelease(msgOOB)
	if not Session.IsHost then
		ActionInjuryRoll.resumeAction(msgOOB.sId, (msgOOB.sGo == "1"));
	end
end

-- On the computer that held the action back: make it, or forget it when its maker fell unconscious
function resumeAction(sId, bGo)
	local tAction = _tWaitingActions[sId or ""];
	if not tAction then
		return;
	end
	_tWaitingActions[sId] = nil;
	if bGo then
		tAction.fnResume();
	elseif tAction.fnCancel then
		tAction.fnCancel();
	end
end

--
-- Results
--

function isGradedKnockdown()
	return OptionsManager.isOption(ActionInjuryRoll.OPTION_KNOCKDOWN, "on");
end

-- The result of a roll, as the key of its text and of what it does
function getOutcome(sKind, nTotal, nTarget)
	local bSuccess = ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget);
	local nMargin = nTotal - nTarget;
	if sKind == ActionInjuryRoll.KIND_KNOCKDOWN then
		-- Failure stuns and knocks down; by 5 or more, or a critical failure, knocks out (B420)
		if bSuccess then
			return "knockdown_success";
		elseif (nMargin >= 5) or ActionsManagerGURPS4e.isRollCriticalFailure(nTotal, nTarget) then
			return "knockdown_unconscious";
		elseif ActionInjuryRoll.isGradedKnockdown() then
			-- House rule: a failure by 1 to 4 does more the further it fails by; a 17 that fails against a higher number fails by 1
			return string.format("knockdown_fail%d", math.min(4, math.max(1, math.floor(nMargin))));
		end
		return "knockdown_stunned";
	elseif sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
		return bSuccess and "conscious" or "unconscious";
	elseif sKind == ActionInjuryRoll.KIND_DEATH then
		-- Failure by 1 or 2 is a mortal wound (B423)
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

-- Down on their knees, unless already there or lower
local function kneel(rActor)
	for _,sPosture in ipairs({ ActionInjuryRoll.EFFECT_KNEELING, ActionInjuryRoll.EFFECT_SEATED, ActionInjuryRoll.EFFECT_PRONE, ActionInjuryRoll.EFFECT_SUPINE }) do
		if hasEffect(rActor, sPosture) then
			return;
		end
	end
	EffectManagerGURPS4e.removeEffectsByName(rActor, ActionInjuryRoll.EFFECT_CROUCHED);
	addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_KNEELING);
end

-- A failed knockdown roll always stuns, and may change posture and disarm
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

local function fallUnconscious(rActor)
	if ActionInjuryRoll.isDead(rActor) then
		return;
	end
	addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_UNCONSCIOUS);
	fall(rActor);
end

local function sufferMortalWound(rActor)
	if ActionInjuryRoll.isDead(rActor) then
		return;
	end
	addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_MORTAL_WOUND);
	fall(rActor);
end

local function die(rActor)
	addOutcomeCondition(rActor, ActionInjuryRoll.EFFECT_DEAD);
	fall(rActor);
end

-- Recovery ends that kind of stun, and leaves the other
local function getStunRecovery(sKind)
	return function(rActor)
		EffectManagerGURPS4e.removeEffectsByName(rActor, _tKinds[sKind].sStun);
	end
end

-- Every result by key: the kind of roll it belongs to and what it does to the combatant.
-- sImmunity names a condition; one who cannot be given it gets sImmuneOutcome instead (sImmuneGradedOutcome with Graded Knockdown)
local _tOutcomes = {
	knockdown_success = { sKind = KIND_KNOCKDOWN },
	knockdown_stunned = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(fall, false) },
	-- Graded Knockdown, by 1: stunned. By 2: kneeling too. By 3: kneeling and disarmed. By 4: prone and disarmed
	knockdown_fail1 = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(nil, false) },
	knockdown_fail2 = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(kneel, false) },
	knockdown_fail3 = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(kneel, true) },
	knockdown_fail4 = { sKind = KIND_KNOCKDOWN, fnApply = getKnockdownEffects(fall, true) },
	knockdown_unconscious = {
		sKind = KIND_KNOCKDOWN, fnApply = fallUnconscious,
		sImmunity = EFFECT_UNCONSCIOUS, sImmuneOutcome = "knockdown_stunned", sImmuneGradedOutcome = "knockdown_fail4",
	},
	conscious = { sKind = KIND_CONSCIOUSNESS, fnApply = useConsciousnessEffect, bConscious = true },
	unconscious = {
		sKind = KIND_CONSCIOUSNESS, fnApply = fallUnconscious, bConscious = false,
		sImmunity = EFFECT_UNCONSCIOUS, sImmuneOutcome = "conscious",
	},
	death_success = { sKind = KIND_DEATH },
	death_mortalwound = { sKind = KIND_DEATH, fnApply = sufferMortalWound },
	death_dead = { sKind = KIND_DEATH, fnApply = die, sImmunity = EFFECT_DEAD, sImmuneOutcome = "death_success" },
	stun_recovered = { sKind = KIND_STUN, fnApply = getStunRecovery(KIND_STUN) },
	stun_remains = { sKind = KIND_STUN },
	mentalstun_recovered = { sKind = KIND_MENTALSTUN, fnApply = getStunRecovery(KIND_MENTALSTUN) },
	mentalstun_remains = { sKind = KIND_MENTALSTUN },
};

local function isOutcomeOfKind(sOutcome, sKind)
	local tOutcome = _tOutcomes[sOutcome or ""];
	return (tOutcome ~= nil) and (tOutcome.sKind == sKind);
end

-- A result as it goes for this combatant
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
		if not isAtZeroOrBelow(rSource) or (Session.IsHost and sThrownId ~= "" and not _tThrown[sThrownId]) then
			if Session.IsHost and sThrownId ~= "" then
				ActionInjuryRoll.onThrownResult(sThrownId);
			end
			return;
		end
	end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	-- The GM rolls these for the players' characters, so "Chat: Show GM rolls" being off does not hide them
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
			-- The GM's own throw of an automatic roll
			ActionInjuryRoll.onThrownResult(rRoll.sThrownId, sOutcome);
		else
			ActionInjuryRoll.applyOutcome(rSource, sOutcome, rRoll.sPendingNode);
			if rRoll.sQueued == "1" then
				ActionInjuryRoll.rollNextQueued(rSource);
			end
		end
	elseif (rRoll.sThrownId or "") ~= "" then
		Comm.deliverOOBMessage({
			type = ActionInjuryRoll.OOB_MSGTYPE_RESULT,
			sOutcome = sOutcome,
			sThrownId = rRoll.sThrownId,
		}, "");
	elseif (rRoll.sPendingNode or "") ~= "" then
		Comm.deliverOOBMessage({
			type = ActionInjuryRoll.OOB_MSGTYPE_RESULT,
			sOutcome = sOutcome,
			sPendingNode = rRoll.sPendingNode,
		}, "");
	end
end

-- A roll made by hand counts once: its entry in the combat tracker is used up
function applyOutcome(rActor, sOutcome, sPendingNode)
	if not Session.IsHost then
		return;
	end
	local nodePending;
	if (sPendingNode or "") ~= "" then
		nodePending = findPendingNode(sPendingNode);
		if not nodePending or not isOutcomeOfKind(sOutcome, DB.getValue(nodePending, "kind", "")) then
			return;
		end
		rActor = ActorManager.resolveActor(DB.getChild(nodePending, "..."));
	end
	if not isCombatant(rActor) then
		return;
	end
	-- The host has the last word on what a result from a player's client comes to
	local tOutcome = _tOutcomes[ActionInjuryRoll.getActorOutcome(rActor, sOutcome) or ""];
	if not tOutcome then
		return;
	end
	if nodePending then
		DB.deleteNode(nodePending);
	end
	if tOutcome.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS and
			(not isAtZeroOrBelow(rActor) or not getConsciousnessRollModifier(rActor)) then
		resolveWaiter(rActor, not ActionInjuryRoll.isDown(rActor));
		return;
	end
	if tOutcome.fnApply then
		tOutcome.fnApply(rActor);
		ActionInjuryRoll.removeUnneededPending(rActor);
	end
	-- An action held back for the roll to stay conscious goes ahead, or is lost with its maker's consciousness
	if tOutcome.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
		resolveWaiter(rActor, tOutcome.bConscious);
	end
end

-- Rolls still waiting that the result made pointless: all of them for the dead, all but death checks for anyone down
function removeUnneededPending(rActor)
	if not ActionInjuryRoll.isDown(rActor) then
		return;
	end
	expireConsciousnessEffect(rActor);
	local bDead = ActionInjuryRoll.isDead(rActor);
	for _,nodePending in ipairs(getPendingNodes(rActor)) do
		local sKind = DB.getValue(nodePending, "kind", "");
		if bDead or (_tKinds[sKind] and sKind ~= ActionInjuryRoll.KIND_DEATH) then
			DB.deleteNode(nodePending);
		end
	end
	resolveWaiter(rActor, false);
end

-- Host: the result of an automatic roll is back; nothing comes of one that is no longer in the air
function onThrownResult(sId, sOutcome)
	local tThrown = Session.IsHost and _tThrown[sId or ""];
	if not tThrown then
		return;
	end
	_tThrown[sId] = nil;
	if tThrown.sPendingNode then
		if isOutcomeOfKind(sOutcome, tThrown.sKind) then
			ActionInjuryRoll.applyOutcome(nil, sOutcome, tThrown.sPendingNode);
		end
		return;
	end
	local rActor = ActorManager.resolveActor(tThrown.sActor);
	if rActor and tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS and
			(not isAtZeroOrBelow(rActor) or not getActiveConsciousnessEffect(rActor)) then
		resolveWaiter(rActor, not ActionInjuryRoll.isDown(rActor));
	elseif rActor and isOutcomeOfKind(sOutcome, tThrown.sKind) then
		ActionInjuryRoll.applyOutcome(rActor, sOutcome);
	end
	if rActor and tThrown.bQueued then
		ActionInjuryRoll.rollNextQueued(rActor);
	end
end

-- From a player's client: the result of a roll made by hand, or of one the host asked that client to throw
function handleResult(msgOOB)
	if not Session.IsHost then
		return;
	end
	if (msgOOB.sPendingNode or "") ~= "" then
		local nodePending = findPlayerPendingNode(msgOOB.sPendingNode);
		if nodePending and DB.getValue(nodePending, "malesonly", 0) ~= 1 then
			ActionInjuryRoll.applyOutcome(nil, msgOOB.sOutcome, msgOOB.sPendingNode);
		end
		return;
	end
	local tThrown = _tThrown[msgOOB.sThrownId or ""];
	if not tThrown or tThrown.sUser == "" then
		return;
	end
	if msgOOB.sDeclined == "1" then
		ActionInjuryRoll.rethrow(msgOOB.sThrownId);
	elseif isOutcomeOfKind(msgOOB.sOutcome, tThrown.sKind) then
		ActionInjuryRoll.onThrownResult(msgOOB.sThrownId, msgOOB.sOutcome);
	end
end

--
-- Rolls whose result never comes back
--

-- Whether a roll in the air still has to be made
local function isThrownDue(rActor, tThrown)
	local sKind = tThrown.sKind;
	if not isRollNeeded(rActor, sKind) then
		return false;
	elseif sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS then
		return isAtZeroOrBelow(rActor) and (getActiveConsciousnessEffect(rActor) ~= nil);
	elseif _tKinds[sKind].sStun then
		return hasEffect(rActor, _tKinds[sKind].sStun);
	end
	return true;
end

-- The next roll in line is made, and an action held back for this one goes ahead unless its maker is down
local function letGo(rActor, tThrown)
	if tThrown.bQueued then
		ActionInjuryRoll.rollNextQueued(rActor);
	end
	if (tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS) and not tThrown.sPendingNode then
		resolveWaiter(rActor, not ActionInjuryRoll.isDown(rActor));
	end
end

-- Host: the GM throws a roll its player's client will not throw, or whose player has left
function rethrow(sId)
	local tThrown = _tThrown[sId or ""];
	if not Session.IsHost or not tThrown then
		return;
	end
	_tThrown[sId] = nil;
	if tThrown.sPendingNode then
		-- Already waiting in the combat tracker
		return;
	end
	local rActor = resolveCombatant(tThrown.sActor);
	if not rActor then
		_tQueues[tThrown.sActor] = nil;
		return;
	end
	if not isThrownDue(rActor, tThrown) then
		letGo(rActor, tThrown);
		return;
	end

	local rRoll = ActionInjuryRoll.getRoll(rActor, tThrown.sKind, tThrown.nMod, tThrown.sLocation, tThrown.bMalesOnly, tThrown.bPrivateResult);
	local nNow = os.time();
	if tThrown.bQueued then
		rRoll.sQueued = "1";
		if _tQueues[tThrown.sActor] then
			_tQueues[tThrown.sActor].nRolledAt = nNow;
		end
	end
	if (tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS) and _tWaiters[tThrown.sActor] then
		_tWaiters[tThrown.sActor].nAt = nNow;
	end
	throwAsGM(rActor, rRoll);
end

-- Host: a roll with no result in time may still be on its way, so it waits in the combat tracker and a late result counts
local function setAside(sId)
	local tThrown = _tThrown[sId];
	if not tThrown then
		return;
	end
	local rActor = resolveCombatant(tThrown.sActor);
	if not rActor then
		_tThrown[sId] = nil;
		_tQueues[tThrown.sActor] = nil;
		return;
	end

	local nodePending = nil;
	if isThrownDue(rActor, tThrown) then
		-- One roll of its kind at a time for some: the result goes to the one already there
		nodePending = _tKinds[tThrown.sKind].bOnePending and getPendingNodes(rActor, tThrown.sKind)[1] or nil;
		if not nodePending then
			local rRoll = ActionInjuryRoll.getRoll(rActor, tThrown.sKind, tThrown.nMod, tThrown.sLocation, tThrown.bMalesOnly, tThrown.bPrivateResult);
			nodePending = ActionInjuryRoll.addPending(rActor, rRoll);
			if nodePending then
				ActionInjuryRoll.remind(rActor, rRoll);
			end
		end
	end
	if nodePending then
		tThrown.sPendingNode = DB.getPath(nodePending);
		local tWaiter = _tWaiters[tThrown.sActor];
		if (tThrown.sKind == ActionInjuryRoll.KIND_CONSCIOUSNESS) and tWaiter then
			tWaiter.sPendingNode = tThrown.sPendingNode;
		end
	else
		_tThrown[sId] = nil;
	end
	letGo(rActor, tThrown);
end

-- The keys are listed first, as what is done with them changes the table
local function getMatchingKeys(tItems, fnMatch)
	local tKeys = {};
	for vKey,vItem in pairs(tItems) do
		if fnMatch(vItem) then
			table.insert(tKeys, vKey);
		end
	end
	return tKeys;
end

-- Rolls in the air for too long, oldest first
local function setAsideOverdueThrows()
	local tIds = {};
	for sId,tThrown in pairs(_tThrown) do
		if tThrown.sPendingNode then
			-- Set aside before, and since made by hand or no longer needed
			if not findPendingNode(tThrown.sPendingNode) then
				_tThrown[sId] = nil;
			end
		elseif hasTimedOut(tThrown.nAt) then
			table.insert(tIds, sId);
		end
	end
	table.sort(tIds, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0); end);
	for _,sId in ipairs(tIds) do
		setAside(sId);
	end
end

-- A line of rolls left with nothing in the air: the next is made
local function restartStalledQueues()
	local tStalled = getMatchingKeys(_tQueues, function(tQueue)
		return tQueue.nRolledAt and hasTimedOut(tQueue.nRolledAt);
	end);
	for _,sCT in ipairs(tStalled) do
		local rActor = resolveCombatant(sCT);
		if rActor then
			ActionInjuryRoll.rollNextQueued(rActor);
		else
			_tQueues[sCT] = nil;
		end
	end
end

-- A tracker roll can wait indefinitely. Drop actions whose roll was removed or could not be recovered.
local function dropOrphanedWaiters()
	local tOrphaned = getMatchingKeys(_tWaiters, function(tWaiter)
		if tWaiter.sPendingNode then
			return not findPendingNode(tWaiter.sPendingNode);
		end
		return hasTimedOut(tWaiter.nAt);
	end);
	for _,sCT in ipairs(tOrphaned) do
		local tWaiter = _tWaiters[sCT];
		if tWaiter then
			if not resolveCombatant(sCT) then
				tWaiter.fnDropped = nil;
			end
			resolveWaiterForCombatant(sCT, false);
		end
	end
end

-- Host: nothing here can wait on a clock, so this runs when a turn starts or ends, an injury is applied or a combatant acts
function recoverLostRolls()
	if not Session.IsHost then
		return;
	end
	setAsideOverdueThrows();
	restartStalledQueues();
	dropOrphanedWaiters();
end

local function rethrowMatching(fnMatch)
	for _,sId in ipairs(getMatchingKeys(_tThrown, fnMatch)) do
		ActionInjuryRoll.rethrow(sId);
	end
end

-- Host: the GM throws the rolls a player who left was handed
function onUserLogin(sUser, bActivated)
	if bActivated then
		return;
	end
	for _,tWaiter in pairs(_tWaiters) do
		if tWaiter.sUser == sUser then
			tWaiter.sUser, tWaiter.sId = "", "";
		end
	end
	rethrowMatching(function(tThrown)
		return (tThrown.sUser == sUser);
	end);
end

-- Host: and those for a character its player let go of
function onIdentityActivation(sIdentity, sUser, bActivated)
	if bActivated then
		return;
	end
	rethrowMatching(function(tThrown)
		if tThrown.sUser ~= sUser then
			return false;
		end
		local rActor = ActorManager.resolveActor(tThrown.sActor);
		local nodeChar = rActor and ActorManager.getCreatureNode(rActor);
		return nodeChar and (DB.getName(nodeChar) == sIdentity);
	end);
end
