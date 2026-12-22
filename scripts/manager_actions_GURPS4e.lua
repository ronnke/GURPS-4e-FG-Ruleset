--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

DICE_MARK = "#";
MIN_EFFECTIVE_SKILL = 3;

function onInit()
	local fnGetGroups = ActionsManager.getTargetingGroups;
	ActionsManager.getTargetingGroups = function(rSource, vPreTargeted, tRolls)
		local tGroups = fnGetGroups(rSource, vPreTargeted, tRolls);
		return ActionsManagerGURPS4e.onPostTargeting(rSource, tGroups, tRolls) or tGroups;
	end

	local fnDrop = ActionsManager.actionDropHelper;
	ActionsManager.actionDropHelper = function(draginfo, ...)
		if not DisabledRollManager.isActionType(draginfo.getType()) then
			return fnDrop(draginfo, ...);
		end
		local rSource, tRolls, tTargets = ActionsManager.decodeActionFromDrag(draginfo, false);
		return rSource, ActionsManagerGURPS4e.prepareTowerRolls(rSource, tRolls, tTargets), tTargets;
	end
end

function registerRollHandlers(sType, fnMod, fnResult, fnPostRoll)
	ActionsManager.registerModHandler(sType, fnMod);
	if fnPostRoll then
		ActionsManager.registerPostRollHandler(sType, fnPostRoll);
	end
	ActionsManager.registerResultHandler(sType, fnResult);
end

function buildApplyMessage(sType, rSource, rRoll)
	local msg = UtilityManager.encodeRollToOOB(rRoll);
	msg.type = sType;
	msg.sSourceNode = ActorManager.getCreatureNodeName(rSource);
	return msg;
end

function resolveApplyActor(sNode)
	if Session.IsHost and (sNode or "") ~= "" then
		return ActorManager.resolveActor(sNode);
	end
end

function addPostResolveHandler(sType, fn)
	local fnPrevious = GameManager.getMultiKeyFunction("onActionPostResolve", sType);
	GameManager.setMultiKeyFunction("onActionPostResolve", sType, function(...)
		if fnPrevious then
			fnPrevious(...);
		end
		fn(...);
	end);
end

-- CoreRPG locks both the stack and delayed effect updates. Always release
-- them, even if a roll handler fails. Only a completed use resets the stack.
function withLockedModifiers(fn, ...)
	ActionsManager.lockModifiers();
	local bOK, vUsed = pcall(fn, ...);
	ActionsManager.unlockModifiers(bOK and vUsed == true);
	if not bOK then
		error(vUsed, 0);
	end
end

function takeModifierStack()
	local sDesc, nMod = ModifierStack.getStack(true);
	return { sDesc = sDesc, nMod = nMod };
end

local function rollResolvedGroups(rSource, tActions, tStack)
	local bUsed = false;
	for _,tAction in ipairs(tActions) do
		for _,tGroup in ipairs(tAction.tGroups) do
			local tRolls = UtilityManager.copyDeep(tAction.tRolls);
			if tStack then
				for _,rRoll in ipairs(tRolls) do
					ActionsManager.applyModifiers(rSource, #tGroup == 1 and tGroup[1] or nil, rRoll, true);
					if (tStack.sDesc or "") ~= "" then
						rRoll.sDesc = rRoll.sDesc .. " [" .. tStack.sDesc .. "]";
					end
					rRoll.nMod = rRoll.nMod + (tStack.nMod or 0);
				end
			elseif ActionsManager.applyModifiersToRolls(rSource, tGroup, tRolls) then
				bUsed = true;
			end
			for _,rRoll in ipairs(tRolls) do
				ActionsManager.roll(rSource, tGroup, rRoll, true);
			end
		end
	end
	return bUsed;
end

function onPostTargeting(rSource, tGroups, tRolls)
	if tRolls and AbilitySequenceManager.expandSheetContest(rSource, tRolls, tGroups) then
		-- Each opening already carries its opponent. Avoid rolling the whole
		-- list again for each pre-targeted group.
		tGroups = { {} };
	end
	local rFirst = tRolls and tRolls[1];
	if not rFirst then
		return;
	end
	local bLinked = Session.IsHost and #tRolls == 1 and rFirst.sGurpsStep
			and AbilitySequenceManager.getCurrentStep(rSource, rFirst.sGurpsStep) ~= nil;
	if not bLinked then
		for _,rRoll in ipairs(tRolls) do
			rRoll.sGurpsStep, rRoll.sGurpsRecipient = nil, nil;
			rRoll.sGurpsContest = nil;
		end
	end
	if not bLinked and not DisabledRollManager.hasActionRoll(tRolls) then
		return;
	end
	local tStack = rFirst.tGurpsPartyStack;
	rFirst.tGurpsPartyStack = nil;
	local tActions;
	if bLinked then
		if not AbilitySequenceManager.setStepTargets(rSource, rFirst, tGroups) then
			return {};
		end
		tActions = { { tGroups = tGroups, tRolls = tRolls } };
		tStack = {};
	else
		tActions = DisabledRollManager.groupTargetsByEnabledRolls(rSource, tGroups, tRolls);
	end
	local function dispatch()
		ActionsManagerGURPS4e.withLockedModifiers(rollResolvedGroups, rSource, tActions, tStack);
	end
	if bLinked then
		if rFirst.sType ~= "ability" or not AbilitySequenceManager.holdLinkedCheck(rSource, tRolls, dispatch) then
			dispatch();
		end
		return {};
	end
	local bHeld = #tActions > 0 and ConsciousnessManager.holdIfRequired(rSource, tRolls, dispatch);
	if bHeld then
		tStack = tStack or ActionsManagerGURPS4e.takeModifierStack();
		tStack.bHeld = true;
	end
	if not bHeld and #tActions == 1 and #tActions[1].tRolls == #tRolls then
		return tActions[1].tGroups;
	end
	if not bHeld and #tActions > 0 then
		dispatch();
	end
	return {};
end

--
-- Success rolls (B345, B556)
--

local _tInvoluntaryRolls = { dodge = true, parry = true, block = true, injuryroll = true, injuryrollmanual = true };

function isInvoluntaryRoll(rRoll)
	return _tInvoluntaryRolls[rRoll.sType] or (rRoll.sGurpsContest ~= nil);
end

function canAttemptRoll(nTarget, bInvoluntary)
	return bInvoluntary or (nTarget >= ActionsManagerGURPS4e.MIN_EFFECTIVE_SKILL);
end

function isRollSuccess(nTotal, nTarget, bInvoluntary)
	if not ActionsManagerGURPS4e.canAttemptRoll(nTarget, bInvoluntary) then
		return false;
	end
	return nTotal <= 4 or (nTotal <= 16 and nTotal <= nTarget);
end

function isRollCriticalSuccess(nTotal, nTarget, bInvoluntary)
	if not ActionsManagerGURPS4e.canAttemptRoll(nTarget, bInvoluntary) then
		return false;
	end
	return (nTotal <= 4) or ((nTotal <= 6) and ((nTarget - nTotal) >= 10));
end

function isRollCriticalFailure(nTotal, nTarget, bInvoluntary)
	if not ActionsManagerGURPS4e.canAttemptRoll(nTarget, bInvoluntary) or ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget, bInvoluntary) then
		return false;
	end
	return (nTotal == 18) or ((nTotal == 17) and (nTarget <= 15)) or ((nTotal - nTarget) >= 10);
end

function getRollResult(nTotal, nTarget, bInvoluntary)
	local bSuccess = ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget, bInvoluntary);
	-- Automatic success or failure can contradict the arithmetic difference.
	-- Keep the actual outcome and give it zero margin in that case.
	local nMOS = bSuccess and math.max(0, nTarget - nTotal) or 0;
	local nMOF = not bSuccess and math.max(0, nTotal - nTarget) or 0;
	return {
		nTotal = nTotal, nTarget = nTarget, bSuccess = bSuccess,
		bCriticalSuccess = ActionsManagerGURPS4e.isRollCriticalSuccess(nTotal, nTarget, bInvoluntary),
		bCriticalFailure = ActionsManagerGURPS4e.isRollCriticalFailure(nTotal, nTarget, bInvoluntary),
		nMOS = nMOS, nMOF = nMOF, nMargin = nMOS - nMOF,
	};
end

function getRollResultText(nTotal, nTarget, bInvoluntary)
	if not ActionsManagerGURPS4e.canAttemptRoll(nTarget, bInvoluntary) then
		return string.format(Interface.getString("roll_result_notallowed"), ActionsManagerGURPS4e.MIN_EFFECTIVE_SKILL);
	end
	local tResult = ActionsManagerGURPS4e.getRollResult(nTotal, nTarget, bInvoluntary);
	local sLabel;
	if tResult.bSuccess then
		if nTotal <= 4 then
			sLabel = "[ Critical Success! ]";
		elseif tResult.bCriticalSuccess then
			sLabel = "[ Margin Critical! ]";
		else
			sLabel = "[ Success! ]";
		end
		if nTotal <= nTarget then
			return string.format("%s by %d", sLabel, tResult.nMOS);
		end
		return sLabel;
	end
	sLabel = tResult.bCriticalFailure and "[ Critical Failure! ]" or "[ Failure! ]";
	if tResult.nMOF > 0 then
		return string.format("%s by %d", sLabel, tResult.nMOF);
	end
	return sLabel;
end

--
-- Roll totals and targets
--

local function isModifierExcluded(rRoll)
	local tAction = GameSystem.actions[rRoll.sType];
	return (tAction ~= nil) and not tAction.bAddMod;
end

function total(rRoll)
	local nTotal = rRoll.nTotal or 0;
	if isModifierExcluded(rRoll) then
		nTotal = nTotal - (rRoll.nMod or 0);
	end
	return nTotal;
end

function getRollTargetNumber(rRoll)
	return tonumber(string.match(tostring(rRoll and rRoll.nTarget or ""), "%-?%d+") or "") or 0;
end

function getUncappedCheckValues(rRoll)
	local nBase = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
	return ActionsManagerGURPS4e.total(rRoll), nBase + (tonumber(rRoll.nMod) or 0), nBase;
end

local function getCappedScore(rRoll, nScore)
	local nCap = tonumber(rRoll.nGurpsRollCap);
	return nCap and math.min(nScore, nCap) or nScore;
end

function getCheckValues(rRoll)
	local nTotal, nScore, nBase = ActionsManagerGURPS4e.getUncappedCheckValues(rRoll);
	local nTarget = getCappedScore(rRoll, nScore);
	return nTotal, nTarget, nBase, nTarget < nScore and nScore or nil;
end

function applyOpeningCap(tContext, nLimit)
	local tOpening = tContext.tOpening;
	if nLimit and tOpening and tOpening.nTarget > nLimit then
		tContext.nUncapped = tOpening.nTarget;
		tContext.tOpening = ActionsManagerGURPS4e.getRollResult(tOpening.nTotal, nLimit);
		tContext.sOutcome = tContext.tOpening.bSuccess and "success" or "failure";
	end
end

function prepareRollTarget(rRoll)
	if not rRoll or (type(rRoll.nTarget) ~= "string") then
		return;
	end
	if not tonumber(rRoll.nTarget) then
		rRoll.sTargetText = rRoll.nTarget;
	end
	rRoll.nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
end

--
-- Performing rolls
--

function isRollSecret(rRoll)
	return rRoll.bSecret or rRoll.bTower or (Session.IsHost and OptionsManager.isOption("REVL", "off"));
end

-- CoreRPG marks GM dice secret at launch when REVL is off. Remember which
-- combat rolls were public before that flag was applied to the dice.
function markHiddenGMDice(rRoll)
	rRoll.bGurpsHiddenDice = Session.IsHost and not rRoll.bSecret and not rRoll.bTower
		and OptionsManager.isOption("REVL", "off") or nil;
end

function isPrivateCombatRoll(rRoll, rMessage)
	return rRoll.bTower or ((rRoll.bSecret or (rMessage and rMessage.secret))
		and not (Session.IsHost and rRoll.bGurpsHiddenDice));
end

local function setRollsSecret(tRolls)
	for _,rRoll in ipairs(tRolls) do
		rRoll.bSecret = true;
	end
end

local function handleSecretRolls(draginfo, rActor, tRolls, rTarget)
	if not Input.isControlPressed() then
		return false;
	end
	if Session.IsHost then
		setRollsSecret(tRolls);
		return false;
	end
	if draginfo or not OptionsManager.isOption("TBOX", "on") then
		return false;
	end
	ActionsManagerGURPS4e.sendRollsToTower(rActor, tRolls, rTarget);
	return true;
end

function performAction(draginfo, rActor, rRoll)
	if not rRoll then
		return;
	end
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	if handleSecretRolls(draginfo, rActor, { rRoll }) then
		return;
	end
	ActionsManager.performAction(draginfo, rActor, rRoll);
end

function performMultiAction(draginfo, rActor, sType, tRolls, rTarget)
	if not tRolls or (#tRolls == 0) then
		return;
	end
	if #tRolls == 1 and not rTarget then
		ActionsManagerGURPS4e.performAction(draginfo, rActor, tRolls[1]);
		return;
	end
	for _,rRoll in ipairs(tRolls) do
		ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	end
	if handleSecretRolls(draginfo, rActor, tRolls, rTarget) then
		return;
	end
	if Session.IsHost and CombatManager.isCTHidden(ActorManager.getCTNode(rActor)) then
		setRollsSecret(tRolls);
	end
	if rTarget and not draginfo then
		ActionsManager.actionDirect(rActor, sType, tRolls, { { rTarget } });
	else
		ActionsManager.performMultiAction(draginfo, rActor, sType, tRolls);
	end
end

function build3d6Roll(sType, sDesc, sTargetDesc, nTarget, nMod)
	return {
		sType = sType,
		sDesc = sDesc or ("[" .. sType:upper() .. "]"),
		aDice = { "d6", "d6", "d6" },
		nMod = nMod or 0,
		sTargetDesc = sTargetDesc,
		nTarget = nTarget,
	};
end

function getAttackRoll(sType, sNode)
	local rRoll = ActionsManagerGURPS4e.build3d6Roll(sType);
	rRoll.sNode = sNode;

	local nodeMode = DB.findNode(sNode or "");
	if nodeMode then
		rRoll.sWeapon = DB.getValue(DB.getChild(nodeMode, "..."), "name", "");
		rRoll.sMode = DB.getValue(nodeMode, "name", "");
		rRoll.nTarget = DB.getValue(nodeMode, "level", 0);
	end
	return rRoll, nodeMode;
end

function prepareTowerRolls(rActor, tRolls, tTargets)
	if AbilitySequenceManager.expandSheetContest(rActor, tRolls, { tTargets or {} }) then
		tTargets = nil;
	end
	tRolls = DisabledRollManager.removeDisabledRolls(rActor, tRolls, tTargets);
	if #tRolls > 0 then
		ActionsManagerGURPS4e.withLockedModifiers(ActionsManager.applyModifiersToRolls, rActor, tTargets, tRolls);
	end
	return tRolls;
end

function sendRollsToTower(rActor, tRolls, rTarget)
	local bSelf = rTarget ~= nil and ActorManager.getCreatureNodeName(rTarget) == ActorManager.getCreatureNodeName(rActor);
	for _,rRoll in ipairs(ActionsManagerGURPS4e.prepareTowerRolls(rActor, tRolls, rTarget and { rTarget })) do
		rRoll.bGurpsTowerSelf = bSelf or nil;
		DiceTowerManager.sendRoll(rRoll, rActor);
	end
end

function getTowerTarget(rSource, rTarget, rRoll)
	if not rTarget and rRoll.bTower and rRoll.bGurpsTowerSelf then
		return rSource;
	end
	return rTarget;
end

--
-- Effect modifiers
--

function getRollQueryOptions(rRoll)
	return rRoll and rRoll.bPreview and { bIgnoreExpire = true } or nil;
end

function getRollAmounts(rSource, rTarget, tSourceTags, tDescriptors, tTargetTags, tExtra)
	local tQuery = { tUses = {} };
	for k,v in pairs(tExtra or {}) do
		tQuery[k] = v;
	end
	local tAmounts = nil;
	local function addAmounts(rActor, tTags, rOther)
		for _,sTag in ipairs(rActor and tTags or {}) do
			tAmounts = EffectManagerGURPS4e.getEffectAmounts(rActor, sTag, tDescriptors, rOther, tQuery, tAmounts);
		end
	end
	addAmounts(rSource, tSourceTags, rTarget);
	addAmounts(rTarget, tTargetTags, rSource);
	EffectManagerGURPS4e.spendUses(tQuery.tUses);
	return tAmounts or EffectManagerGURPS4e.getEffectAmounts(nil, "", tDescriptors);
end

local function applyAmountsToTarget(rRoll, tAmounts)
	local vBase = rRoll.vTargetSheet or rRoll.nTarget;
	rRoll.vTargetSheet = vBase;
	local nBase = ActionsManagerGURPS4e.getRollTargetNumber({ nTarget = vBase });
	local nValue = EffectManagerGURPS4e.getAmountsValue(nBase, tAmounts, true);
	rRoll.sTargetWork = EffectManagerGURPS4e.getAmountsWorkText(nBase, tAmounts);
	if (type(vBase) == "number") or not tostring(vBase):match("%d") then
		rRoll.nTarget = nValue;
	else
		rRoll.nTarget = (tostring(vBase):gsub("%-?%d+", tostring(nValue), 1));
	end
end

local function applyAmountsToDice(rRoll, tAmounts)
	rRoll.nDiceSet = tAmounts.nSet;
	if #tAmounts.tMult > 0 then
		rRoll.nDiceMult = tAmounts.nMult;
		rRoll.sDiceRound = tAmounts.sMultRound or "down";
	end
	rRoll.sDiceWork = EffectManagerGURPS4e.getAmountsWorkText(DICE_MARK, tAmounts);
end

function applyEffectModifiers(rSource, rTarget, rRoll, tSourceTags, tDescriptors, tTargetTags)
	if not rRoll then
		return;
	end

	local tAmounts = ActionsManagerGURPS4e.getRollAmounts(rSource, rTarget, tSourceTags, tDescriptors, tTargetTags, ActionsManagerGURPS4e.getRollQueryOptions(rRoll));
	if tAmounts.nCount <= 0 then
		return;
	end
	rRoll.bDisabled = tAmounts.bDisabled;

	local sValueText = EffectManagerGURPS4e.getAmountsValueText(tAmounts);
	if sValueText ~= "" then
		if rRoll.nTarget ~= nil then
			applyAmountsToTarget(rRoll, tAmounts);
		else
			applyAmountsToDice(rRoll, tAmounts);
		end
	end
	ActionsManagerGURPS4e.applyRollEffectNote(rRoll, sValueText, EffectManagerGURPS4e.roundValue(tAmounts.nAdd, tAmounts.sAddRound), #tAmounts.tAdd);
end

function applyRollEffectNote(rRoll, sValueText, nAdd, nAddCount)
	if (sValueText or "") == "" then
		if nAddCount > 0 then
			ActionsManagerGURPS4e.applyRollEffectModifier(rRoll, nAdd, nAddCount);
		end
		return;
	end
	local sText = sValueText;
	if nAdd ~= 0 then
		sText = string.format("%s, %+d", sText, nAdd);
	end
	local sNote = EffectManager.buildEffectOutput(sText);
	rRoll.nMod = (rRoll.nMod or 0) + nAdd;
	if rRoll.tNotifications then
		table.insert(rRoll.tNotifications, sNote);
	else
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc or "", sNote);
	end
end

function applyRollEffectModifier(rRoll, nMod, nCount)
	if rRoll.nEffectMod then
		ActionCore.applyModRollEffect(rRoll, nil, nMod, nCount);
	else
		rRoll.nMod = (rRoll.nMod or 0) + nMod;
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc or "", EffectManager.buildEffectOutput(nMod));
	end
end

function modAttack(rSource, rTarget, rRoll, sType)
	ActionsManagerGURPS4e.markHiddenGMDice(rRoll);
	ActionsManagerGURPS4e.applyAttackEffects(rSource, rTarget, rRoll, sType);
	ActionsManagerGURPS4e.applyAttackSizeModifier(rSource, rTarget, rRoll, sType);
end

function applyAttackEffects(rSource, rTarget, rRoll, sAttackType)
	local nodeMode = DB.findNode(rRoll.sNode or "");
	local sMode = nodeMode and DB.getValue(nodeMode, "name", "") or "";
	local sWeapon = nodeMode and DB.getValue(DB.getChild(nodeMode, "..."), "name", "") or "";

	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll,
			{ EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.TAG_ATTACK },
			{ "attack", sAttackType, sWeapon, sMode }, { EffectManagerGURPS4e.TAG_ATTACK_AGAINST });
end

function applyAttackSizeModifier(rSource, rTarget, rRoll, sAttackType)
	local nSizeModifier = CombatManagerGURPS4e.getAttackSizeModifier(rSource, rTarget, sAttackType);
	if nSizeModifier ~= 0 then
		rRoll.nMod = (rRoll.nMod or 0) + nSizeModifier;
		rRoll.sDesc = string.format("%s [SM %+d]", rRoll.sDesc or "", nSizeModifier);
	end
end

function applyDiceAmounts(nDice, rRoll)
	local nValue = tonumber(rRoll and rRoll.nDiceSet) or nDice or 0;
	local nMult = tonumber(rRoll and rRoll.nDiceMult);
	if nMult then
		nValue = EffectManagerGURPS4e.roundValue(nValue * nMult, rRoll.sDiceRound);
	end
	return nValue;
end

--
-- Working shown in chat
--

function getTargetWorkText(rRoll, nTarget)
	local sWork = rRoll.sTargetWork or "";
	local nMod = tonumber(rRoll.nMod) or 0;
	local bChanged = (sWork ~= "") and (sWork ~= tostring(nTarget));
	if (nMod == 0) and not bChanged then
		return "";
	end
	if sWork == "" then
		sWork = tostring(nTarget);
	end
	if nMod ~= 0 then
		sWork = string.format("%s%+d", sWork, nMod);
	end
	return string.format("(%s)=", sWork);
end

function getDiceWorkText(rRoll, nDice, nTotal)
	local sWork = (rRoll and rRoll.sDiceWork) or "";
	if sWork == "" then
		return "";
	end
	sWork = sWork:gsub(DICE_MARK, tostring(nDice));
	local nMod = tonumber(rRoll.nMod) or 0;
	if nMod ~= 0 then
		sWork = string.format("%s%+d", sWork, nMod);
	end
	return string.format("(%s)=(%s)", sWork, tostring(nTotal));
end

--
-- Tooltip previews
--

function applyPreviewEffects(rActor, rRoll, rTarget)
	if not rRoll or not rActor then
		return false;
	end
	local fnMod = ActionsManager.getModHandler(rRoll.sType);
	if not fnMod then
		return false;
	end
	rRoll.bPreview = true;
	fnMod(rActor, rTarget, rRoll);
	return true;
end

function getDiceRollPreview(rActor, rRoll, sLabel, sDice, sScale, bCanDisable)
	if not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll) then
		return nil;
	end
	if bCanDisable and DisabledRollManager.isDisabledAfterEffects(rRoll) then
		return ActionsManagerGURPS4e.getDisabledPreviewText(sLabel);
	end
	local sValue = ActionsManagerGURPS4e.getDicePreviewText(rRoll, sDice, sScale);
	return ActionsManagerGURPS4e.getPreviewText(sLabel, sValue, sDice .. (sScale or ""));
end

function getWeaponLabel(sWeapon, sMode)
	sWeapon, sMode = sWeapon or "", sMode or "";
	if (sWeapon ~= "") and (sMode ~= "") then
		return string.format("%s (%s)", sWeapon, sMode);
	end
	return sWeapon .. sMode;
end

function getRollLabel(rRoll)
	if (rRoll.sWeapon or "") == "" then
		return rRoll.sTargetDesc or "";
	end
	return ActionsManagerGURPS4e.getWeaponLabel(rRoll.sWeapon, rRoll.sMode);
end

function getPreviewText(sLabel, vValue, vBase)
	local sValue, sBase = tostring(vValue), tostring(vBase);
	if sValue == sBase then
		return nil;
	end
	local sText = string.format(Interface.getString("roll_tooltip_aftereffects"), sValue, sBase);
	if (sLabel or "") ~= "" then
		sText = string.format("%s: %s", sLabel, sText);
	end
	return sText;
end

function getDisabledPreviewText(sLabel)
	local sText = Interface.getString("roll_tooltip_disabled");
	if (sLabel or "") ~= "" then
		sText = string.format("%s: %s", sLabel, sText);
	end
	return sText;
end

function getRollPreview(rActor, rRoll, rTarget)
	if not rRoll then
		return nil;
	end
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	local nBase = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
	if (nBase == 0) or not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll, rTarget) then
		return nil;
	end
	local nScore = ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + (tonumber(rRoll.nMod) or 0);
	return getCappedScore(rRoll, nScore), nBase;
end

function getRollPreviewText(rActor, rRoll, rTarget)
	local nValue, nBase = ActionsManagerGURPS4e.getRollPreview(rActor, rRoll, rTarget);
	if DisabledRollManager.isDisabledAfterEffects(rRoll) then
		return ActionsManagerGURPS4e.getDisabledPreviewText(ActionsManagerGURPS4e.getRollLabel(rRoll));
	end
	if not nValue or (nValue == nBase) then
		return nil;
	end
	return ActionsManagerGURPS4e.getPreviewText(ActionsManagerGURPS4e.getRollLabel(rRoll), tostring(nValue) .. ActionsManagerGURPS4e.getTargetFlag(rRoll), nBase);
end

function getDicePreviewText(rRoll, sDice, sSuffix)
	local sText = sDice;
	if (rRoll.sDiceWork or "") ~= "" then
		sText = rRoll.sDiceWork:gsub(DICE_MARK, sDice);
	end
	sText = sText .. (sSuffix or "");
	local nMod = tonumber(rRoll.nMod) or 0;
	if nMod ~= 0 then
		sText = string.format("%s%+d", sText, nMod);
	end
	return sText;
end

--
-- Chat messages
--

function actionIcon(rRoll)
	local tAction = rRoll and GameSystem.actions[rRoll.sType or ""];
	return tAction and tAction.sIcon or "action_roll";
end

function createActionMessage(rSource, rRoll)
	local rMessage = ActionsManager.createActionMessage(rSource, rRoll);
	rMessage.icon = ActionsManagerGURPS4e.actionIcon(rRoll);
	if isModifierExcluded(rRoll) then
		rMessage.diemodifier = 0;
	end
	return rMessage;
end

function getTargetPrefix(rTarget, bSecret)
	if not rTarget or (not bSecret and CombatManager.isCTHidden(ActorManager.getCTNode(rTarget))) then
		return "";
	end
	return (rTarget.sName and (rTarget.sName .. ", ")) or "";
end

function getTargetFlag(rRoll)
	return string.match(tostring(rRoll.sTargetText or rRoll.nTarget or ""), "[uUfF]") or "";
end

function setSuccessRollText(rMessage, rTarget, rRoll, sLabel, sTargetFlag)
	local nTotal, nTarget, nBase, nUncapped = ActionsManagerGURPS4e.getCheckValues(rRoll);
	local sWork = ActionsManagerGURPS4e.getTargetWorkText(rRoll, nBase);
	if nUncapped and (rRoll.bGurpsContestOpening or sWork ~= "") then
		sWork = string.format("%s(%d) -> ", sWork, nUncapped);
	end

	rMessage.text = string.format("%s%s\n%s %s(%d%s)\n%s",
		ActionsManagerGURPS4e.getTargetPrefix(rTarget, rMessage.secret),
		rMessage.text,
		sLabel,
		sWork,
		nTarget,
		sTargetFlag or "",
		ActionsManagerGURPS4e.getRollResultText(nTotal, nTarget, ActionsManagerGURPS4e.isInvoluntaryRoll(rRoll))
	);
	return nTotal, nTarget;
end

function createSuccessMessage(rSource, rTarget, rRoll, sLabel, sFlag)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	local nTotal, nTarget = ActionsManagerGURPS4e.setSuccessRollText(rMessage, rTarget, rRoll, sLabel, sFlag);
	return rMessage, nTotal, nTarget;
end

function createAttackMessage(rSource, rTarget, rRoll)
	local sLabel = ActionsManagerGURPS4e.getWeaponLabel(rRoll.sWeapon, rRoll.sMode);
	return ActionsManagerGURPS4e.createSuccessMessage(rSource, rTarget, rRoll, sLabel);
end

function outputRollMessage(rRoll, rMessage)
	if rRoll and rRoll.bTower then
		rMessage.secret = true;
		Comm.deliverChatMessage(rMessage, "");
	else
		Comm.deliverChatMessage(rMessage);
	end
end

function outputResultSummary(sSender, sText, bPublic)
	local rMessage = { font = "chat_record_share", sender = sSender, text = sText, secret = not bPublic };
	if bPublic then
		Comm.deliverChatMessage(rMessage);
	else
		Comm.addChatMessage(rMessage);
	end
end

function isInjuryResultPrivate(rSource, rTarget, bPrivateResult)
	return bPrivateResult or CombatManager.isCTHidden(ActorManager.getCTNode(rSource)) or CombatManager.isCTHidden(ActorManager.getCTNode(rTarget));
end

function hideInjuryDetails(rTarget)
	return rTarget ~= nil and not ActorManager.isFaction(rTarget, "friend");
end

function outputInjuryResult(rSource, rTarget, tApplyData)
	local sTarget = ActorManager.resolveDisplayName(rTarget);
	local rMessageGM = { font = "sheetlabel", icon = "action_damage" };
	local rMessagePlayer = { font = "sheetlabel", icon = "action_damage" };
	if tApplyData.sPool == "CP" then
		rMessageGM.text = string.format(Interface.getString("damage_message_cp_gm"), tApplyData.nDelta, sTarget);
		rMessagePlayer.text = string.format(Interface.getString("damage_message_cp"), sTarget);
	elseif tApplyData.bHealing then
		rMessageGM.text = string.format(Interface.getString("damage_message_healing_gm"), -tApplyData.nDelta, tApplyData.sPool, sTarget);
		rMessagePlayer.text = string.format(Interface.getString("damage_message_healing"), sTarget);
	else
		rMessageGM.text = string.format(Interface.getString("damage_message_injury_gm"), tApplyData.nDelta, tApplyData.sPool, sTarget);
		rMessagePlayer.text = string.format(Interface.getString("damage_message_injury"), sTarget);
	end
	local bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget, tApplyData.bPrivateResult);
	local bFullToPlayers = not bPrivateResult and ActionsManager.getShowResultToPlayer(rSource, rTarget);
	local bIncludesInjury = (tApplyData.sPool ~= "CP") or (tApplyData.tHit and tApplyData.tHit.bIncludesInjury);
	local bShortOnly = bFullToPlayers and not tApplyData.bHealing and bIncludesInjury and
		ActionsManagerGURPS4e.hideInjuryDetails(rTarget);
	local bPrivateNotes = tApplyData.bPrivateNotes or ActionsManagerGURPS4e.hideInjuryDetails(rTarget);
	local rMessageNotes;
	if (tApplyData.sNotes or "") ~= "" then
		local sNotes = string.format("( %s)", tApplyData.sNotes);
		if bPrivateNotes and bFullToPlayers and not bShortOnly then
			rMessageNotes = { font = rMessageGM.font, icon = rMessageGM.icon, text = sTarget .. " " .. sNotes, secret = true };
		else
			rMessageGM.text = rMessageGM.text .. "\n" .. sNotes;
		end
	end
	ActionsManager.outputResult(bPrivateResult or bShortOnly, rSource, rTarget, rMessageGM, rMessagePlayer);
	if bShortOnly then
		if Session.IsHost then
			local tUsers = User.getActiveUsers();
			if #tUsers > 0 then
				Comm.deliverChatMessage(rMessagePlayer, tUsers);
			end
		else
			Comm.addChatMessage(rMessagePlayer);
		end
	end
	if rMessageNotes then
		Comm.deliverChatMessage(rMessageNotes, "");
	end
end
