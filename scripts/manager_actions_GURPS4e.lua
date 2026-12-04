-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

--  ACTION FLOW
--
--	1. INITIATE ACTION (DRAG OR DOUBLE-CLICK)
--	2. DETERMINE TARGETS (DROP OR TARGETING SUBSYSTEM)
--	3. APPLY MODIFIERS
--	4. PERFORM ROLLS (IF ANY)
--	5. RESOLVE ACTION

-- ROLL
--		.sType
--		.sDesc
--		.aDice
--		.nMod
--		(Any other fields added as string -> string map, if possible)

function total(rRoll)
	local nTotal = rRoll and rRoll.nTotal or 0;
	
	if GameSystem.actions[rRoll.sType] and not GameSystem.actions[rRoll.sType].bAddMod then
		nTotal = nTotal - rRoll.nMod;
	end
	
	return nTotal;
end

function actionIcon(rRoll)
	if not rRoll or not rRoll.sType then
		return "action_roll";
	end

	return GameSystem.actions[rRoll.sType] and GameSystem.actions[rRoll.sType].sIcon or "action_roll";
end

local function handleSecretRolls(draginfo, rActor, tRolls)
	if not Input.isControlPressed() then
		return false;
	end
	if Session.IsHost then
		for _,rRoll in ipairs(tRolls) do
			rRoll.bSecret = true;
		end
		return false;
	end
	if draginfo or not OptionsManager.isOption("TBOX", "on") then
		return false;
	end
	ActionsManagerGURPS4e.sendRollsToTower(rActor, tRolls);
	return true;
end

-- CoreRPG reads a roll's "n..." fields back as numbers, so a target written as text ("50/70", "11c",
-- "10U") would come back empty. Roll against its first number and keep the text in sTargetText.
function prepareRollTarget(rRoll)
	if not rRoll or (type(rRoll.nTarget) ~= "string") then
		return;
	end
	if not tonumber(rRoll.nTarget) then
		rRoll.sTargetText = rRoll.nTarget;
	end
	rRoll.nTarget = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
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

function performMultiAction(draginfo, rActor, sType, tRolls)
	if not tRolls or (#tRolls == 0) then
		return;
	end
	if #tRolls == 1 then
		ActionsManagerGURPS4e.performAction(draginfo, rActor, tRolls[1]);
		return;
	end
	for _,rRoll in ipairs(tRolls) do
		ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	end
	if handleSecretRolls(draginfo, rActor, tRolls) then
		return;
	end
	if Session.IsHost and CombatManager.isCTHidden(ActorManager.getCTNode(rActor)) then
		for _,rRoll in ipairs(tRolls) do
			rRoll.bSecret = true;
		end
	end
	ActionsManager.performMultiAction(draginfo, rActor, sType, tRolls);
end

function sendRollsToTower(rActor, tRolls)
	ActionsManager.lockModifiers();
	local bModStackUsed = ActionsManager.applyModifiersToRolls(rActor, nil, tRolls);
	ActionsManager.unlockModifiers(bModStackUsed);
	for _,rRoll in ipairs(tRolls) do
		DiceTowerManager.sendRoll(rRoll, rActor);
	end
end

function outputRollMessage(rRoll, rMessage)
	if rRoll and rRoll.bTower then
		rMessage.secret = true;
		Comm.deliverChatMessage(rMessage, "");
	else
		Comm.deliverChatMessage(rMessage);
	end
end

-- Stands for the dice in the working of a dice roll.
DICE_MARK = "#";

-- Applies effects to a roll. tTags are read from the roller and tTargetTags from the other side.
-- A roll against a value (rRoll.nTarget) has the value set, then multiplied. A roll of dice alone
-- (reaction, initiative) carries the set value and multiplier for after the roll (applyDiceAmounts).
-- Numbers added become the roll's modifier.
function applyEffectModifiers(rSource, rTarget, rRoll, tTags, tDescriptors, tTargetTags)
	if not rRoll then
		return;
	end

	local tAmounts = ActionsManagerGURPS4e.getRollAmounts(rSource, rTarget, tTags, tDescriptors, tTargetTags, ActionsManagerGURPS4e.getRollQueryOptions(rRoll));
	if tAmounts.nCount <= 0 then
		return;
	end

	local sValueText = EffectManagerGURPS4e.getAmountsValueText(tAmounts);
	if sValueText ~= "" then
		if rRoll.nTarget ~= nil then
			-- vTargetSheet keeps the starting value, so effects are never applied to their own result.
			local vBase = rRoll.vTargetSheet or rRoll.nTarget;
			rRoll.vTargetSheet = vBase;
			local nBase = ActionsManagerGURPS4e.getRollTargetNumber({ nTarget = vBase });
			local nValue = EffectManagerGURPS4e.getAmountsValue(nBase, tAmounts, true);
			rRoll.sTargetWork = EffectManagerGURPS4e.getAmountsWorkText(nBase, tAmounts);
			-- A defense keeps the letter after its number ("10U").
			if (type(vBase) == "number") or not tostring(vBase):match("%d") then
				rRoll.nTarget = nValue;
			else
				rRoll.nTarget = (tostring(vBase):gsub("%-?%d+", tostring(nValue), 1));
			end
		else
			rRoll.nDiceSet = tAmounts.nSet;
			if #tAmounts.tMult > 0 then
				rRoll.nDiceMult = tAmounts.nMult;
				rRoll.sDiceRound = tAmounts.sMultRound or "down";
			end
			rRoll.sDiceWork = EffectManagerGURPS4e.getAmountsWorkText(DICE_MARK, tAmounts);
		end
	end
	ActionsManagerGURPS4e.applyRollEffectNote(rRoll, sValueText, EffectManagerGURPS4e.roundValue(tAmounts.nAdd, tAmounts.sAddRound), #tAmounts.tAdd);
end

-- Adds nAdd to the roll with its note: "[EFFECTS +2]" or "[EFFECTS ST/2 up, +2]".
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

-- The working of a roll's value for its chat line: "(12-2)=" or "(12/2+2)=". "" when nothing changed it.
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

-- tExtra adds CoreRPG query options.
function getRollAmounts(rSource, rTarget, tTags, tDescriptors, tTargetTags, tExtra)
	local tAmounts = nil;
	local function addAmounts(rActor, tActorTags, rOther)
		for _,sTag in ipairs(rActor and tActorTags or {}) do
			tAmounts = EffectManagerGURPS4e.getEffectAmounts(rActor, sTag, tDescriptors, rOther, tExtra, tAmounts);
		end
	end
	addAmounts(rSource, tTags, rTarget);
	addAmounts(rTarget, tTargetTags, rSource);
	return tAmounts or EffectManagerGURPS4e.getEffectAmounts(nil, "", tDescriptors);
end

-- The dice of a roll after its effects' set value and multiplier. Modifiers are added by the caller.
function applyDiceAmounts(nDice, rRoll)
	local nValue = tonumber(rRoll and rRoll.nDiceSet) or nDice or 0;
	local nMult = tonumber(rRoll and rRoll.nDiceMult);
	if nMult then
		nValue = EffectManagerGURPS4e.roundValue(nValue * nMult, rRoll.sDiceRound);
	end
	return nValue;
end
-- The working of a roll whose dice were set or multiplied: "(11/2+2)=(8)". "" for any other roll.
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

function applyRollEffectModifier(rRoll, nMod, nCount)
	if rRoll.nEffectMod then
		ActionCore.applyModRollEffect(rRoll, nil, nMod, nCount);
	else
		rRoll.nMod = (rRoll.nMod or 0) + nMod;
		rRoll.sDesc = string.format("%s %s", rRoll.sDesc or "", EffectManager.buildEffectOutput(nMod));
	end
end

function getRollTargetNumber(rRoll)
	return tonumber(string.match(tostring(rRoll and rRoll.nTarget or ""), "%-?%d+") or "") or 0;
end

--
-- Rolls after effects, for tooltips
--
-- A tooltip builds a roll as its get...Roll does and runs the roll type's own effect step on it, without
-- rolling. Nothing is targeted, so effects that depend on a target or attacker are not counted, and
-- neither is the modifier stack.

-- CoreRPG query options for a roll's effects: a roll built for a tooltip (rRoll.bPreview) leaves
-- one-shot effects unspent.
function getRollQueryOptions(rRoll)
	return rRoll and rRoll.bPreview and { bIgnoreExpire = true } or nil;
end

-- Runs rRoll's effect step for a tooltip. Returns false when there is nothing to run: effects live in
-- the combat tracker, so rActor must be in it.
function applyPreviewEffects(rActor, rRoll)
	if not rRoll or not rActor or not ActorManager.getCTNode(rActor) then
		return false;
	end
	local fnMod = ActionsManager.getModHandler(rRoll.sType);
	if not fnMod then
		return false;
	end
	rRoll.bPreview = true;
	fnMod(rActor, nil, rRoll);
	return true;
end

-- What a tooltip calls a roll: "Broadsword (Swing)", or the roll's own description ("DX", "Dodge").
function getRollLabel(rRoll)
	local sLabel = rRoll.sWeapon or "";
	local sMode = rRoll.sMode or "";
	if sLabel == "" then
		return rRoll.sTargetDesc or "";
	elseif sMode ~= "" then
		return string.format("%s (%s)", sLabel, sMode);
	end
	return sLabel;
end

-- Tooltip line for a roll that effects change: "Broadsword (Swing): 11 after effects". The wording
-- (roll_tooltip_aftereffects) can also show the roll before effects. nil when the two are the same.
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

-- The value a success roll would be made against after the roller's effects, and the value before.
-- nil when there is nothing to work from.
function getRollPreview(rActor, rRoll)
	if not rRoll then
		return nil;
	end
	ActionsManagerGURPS4e.prepareRollTarget(rRoll);
	local nBase = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
	if (nBase == 0) or not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll) then
		return nil;
	end
	return ActionsManagerGURPS4e.getRollTargetNumber(rRoll) + (tonumber(rRoll.nMod) or 0), nBase;
end

-- Tooltip line for a success roll, or nil when effects leave its value as it is.
function getRollPreviewText(rActor, rRoll)
	local nValue, nBase = ActionsManagerGURPS4e.getRollPreview(rActor, rRoll);
	if not nValue or (nValue == nBase) then
		return nil;
	end
	-- A parry keeps the letter after its number ("10U").
	local sFlag = string.match(tostring(rRoll.sTargetText or ""), "[uUfF]") or "";
	return ActionsManagerGURPS4e.getPreviewText(ActionsManagerGURPS4e.getRollLabel(rRoll), tostring(nValue) .. sFlag, nBase);
end

-- A roll of dice alone (reaction, initiative) after its effect step, as a tooltip writes it: "3d/2+2".
-- sDice names the dice thrown, and sAfter is what always follows them ("/4").
function getDicePreviewText(rRoll, sDice, sAfter)
	local sText = sDice;
	if (rRoll.sDiceWork or "") ~= "" then
		sText = rRoll.sDiceWork:gsub(DICE_MARK, sDice);
	end
	sText = sText .. (sAfter or "");
	local nMod = tonumber(rRoll.nMod) or 0;
	if nMod ~= 0 then
		sText = string.format("%s%+d", sText, nMod);
	end
	return sText;
end

function applyAttackEffects(rSource, rTarget, rRoll, sAttackType)
	local nodeMode = DB.findNode(rRoll.sNode or "");
	local sMode = nodeMode and DB.getValue(nodeMode, "name", "") or "";
	local sWeapon = nodeMode and DB.getValue(DB.getChild(nodeMode, "..."), "name", "") or "";

	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll,
			{ EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.TAG_ATTACK },
			{ "attack", sAttackType, sWeapon, sMode }, { EffectManagerGURPS4e.TAG_ATTACK_AGAINST });
end

function createActionMessage(rSource, rRoll)
	local rMessage = ActionsManager.createActionMessage(rSource, rRoll);
	rMessage.icon = ActionsManagerGURPS4e.actionIcon(rRoll);
	rMessage.diemodifier = GameSystem.actions[rRoll.sType] and not GameSystem.actions[rRoll.sType].bAddMod and 0 or rMessage.diemodifier
	return rMessage;
end

function messageDamageResult(rSource, rTarget, rMessageGM, rMessagePlayer)
	local bTargetFriendly = rTarget and ActorManager.isFaction(rTarget, "friend");
	local nodeCT = ActorManager.getCTNode(rTarget);
	local bIsTargetHidden = nodeCT and CombatManager.isCTHidden(nodeCT);

	local bShowGMToPlayers = bTargetFriendly and not bIsTargetHidden;

	if bShowGMToPlayers then
		rMessageGM.secret = false;
		Comm.deliverChatMessage(rMessageGM);
		return;
	end

	rMessageGM.secret = true;
	Comm.deliverChatMessage(rMessageGM, "");

	if Session.IsHost then
		local tUsers = User.getActiveUsers();
		if #tUsers > 0 then
			Comm.deliverChatMessage(rMessagePlayer, tUsers);
		end
	else
		Comm.addChatMessage(rMessagePlayer);
	end
end
