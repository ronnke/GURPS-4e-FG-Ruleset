--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_APPLYDMG = "applydmg";
local PLAYER_RESULT = "gurpsdamageresult";

THRUST_NAME = "Basic Thrust";
SWING_NAME = "Basic Swing";

function onInit()
	OOBManager.registerOOBMsgHandler(ActionDamage.OOB_MSGTYPE_APPLYDMG, ActionDamage.handleApply);
	OOBManager.registerOOBMsgHandler(PLAYER_RESULT, ActionDamage.onPlayerDamageResult);
	ActionsManagerGURPS4e.registerRollHandlers("damage", ActionDamage.modRoll, ActionDamage.onRoll);
end

local function queueDamage(rSource, rTarget, rRoll)
	if rRoll.sDamageTargetID and not DamagePromptManager.acceptApply(rSource, rTarget, rRoll) then
		return;
	end
	InjuryManager.queueDamageEntry(rSource, rTarget, rRoll);
end

local function submitPlayerDamage(rSource, rTarget, rRoll)
	local sSource = ActorManager.getCTNodeName(rSource);
	local sTarget = ActorManager.getCTNodeName(rTarget);
	local sSourceID = rRoll.sDamageSourceID or rRoll.sOriginalSourceID or AbilitySequenceManager.getCombatantId(sSource);
	local sTargetID = rRoll.sDamageTargetID or rRoll.sOriginalTargetID or AbilitySequenceManager.getCombatantId(sTarget);
	if sSource == "" or sTarget == "" or not sSourceID or not sTargetID then
		return;
	end
	local sKey = rRoll.sDamageRollID or ("manual-" .. sSourceID .. "-" .. RequestManager.nextId());
	local bPrivate = ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget,
		rRoll.bPrivateResult or ActionsManagerGURPS4e.isRollSecret(rRoll));
	Comm.deliverOOBMessage({
		type = PLAYER_RESULT, sUser = Session.UserName, sCharacter = ActorManager.getCreatureNodeName(rSource),
		sDamageRollID = sKey, sDamageSource = sSource, sDamageSourceID = sSourceID,
		sDamageTarget = sTarget, sDamageTargetID = sTargetID,
		sTotal = tostring(rRoll.nTotal), sDivisor = tostring(rRoll.nDivisor or 1),
		sPrivate = bPrivate and "1" or "0", sDamageType = rRoll.sDamageType,
		sWeapon = rRoll.sWeapon, sMode = rRoll.sMode, sAttackType = rRoll.sAttackType,
		sTargetEffects = rRoll.sTargetEffects,
	}, "");
end

function onPlayerDamageResult(msg)
	if not Session.IsHost then
		return;
	end
	local nTotal, nDivisor = tonumber(msg.sTotal), tonumber(msg.sDivisor);
	if not nTotal or nTotal % 1 ~= 0 or not (nDivisor and nDivisor >= 0 and nDivisor < math.huge)
			or type(msg.sDamageSource) ~= "string" or not UtilityManager.isPathMatch(msg.sDamageSource, CombatManager.CT_COMBATANT_PATH)
			or type(msg.sDamageTarget) ~= "string" or not UtilityManager.isPathMatch(msg.sDamageTarget, CombatManager.CT_COMBATANT_PATH) then
		return;
	end
	local rSource = ActorManager.resolveActor(msg.sDamageSource);
	local rTarget = ActorManager.resolveActor(msg.sDamageTarget);
	if not rSource or not ActorManager.isPC(rSource) or ActorManager.getCreatureNodeName(rSource) ~= msg.sCharacter
			or not RequestManager.matchesOwner(rSource, msg.sUser) then
		return;
	end
	local rRoll = {
		nTotal = nTotal, nDivisor = nDivisor, bPrivateResult = msg.sPrivate ~= "0",
		sDamageRollID = msg.sDamageRollID, sDamageSourceID = msg.sDamageSourceID,
		sDamageTarget = msg.sDamageTarget, sDamageTargetID = msg.sDamageTargetID,
	};
	for _,sField in ipairs({ "sDamageType", "sWeapon", "sMode", "sAttackType", "sTargetEffects" }) do
		if msg[sField] ~= nil and type(msg[sField]) ~= "string" then
			return;
		end
		rRoll[sField] = msg[sField];
	end
	if not rRoll.sDamageTargetID then
		return;
	end
	queueDamage(rSource, rTarget, rRoll);
end

function notifyApply(rSource, rTarget, rRoll)
	if not rTarget then
		return;
	end
	if rRoll.sGurpsRecipient then
		local msgOOB = ActionsManagerGURPS4e.buildApplyMessage(ActionDamage.OOB_MSGTYPE_APPLYDMG, rSource, rRoll);
		msgOOB.sTargetNode = ActorManager.getCreatureNodeName(rTarget);
		AbilitySequenceManager.deliverApply(msgOOB);
	elseif Session.IsHost then
		queueDamage(rSource, rTarget, rRoll);
	elseif RequestManager.ownsPC(rSource) and ActorManager.getCTNodeName(rSource) ~= "" then
		submitPlayerDamage(rSource, rTarget, rRoll);
	elseif rSource then
		RequestManager.sendApplication(rSource, rTarget, ActionsManagerGURPS4e.buildApplyMessage(ActionDamage.OOB_MSGTYPE_APPLYDMG, rSource, rRoll));
	end
end

function handleApply(msgOOB)
	local rSource, rTarget;
	if msgOOB.sGurpsRecipient then
		rTarget = ActionsManagerGURPS4e.resolveApplyActor(msgOOB.sTargetNode);
		if not rTarget or not AbilitySequenceManager.acceptApply(rTarget, msgOOB) then
			return;
		end
		rSource = ActorManager.resolveActor(msgOOB.sSourceNode);
	else
		rSource, rTarget = RequestManager.acceptApplication(msgOOB);
		if not rTarget then
			return;
		end
	end
	local rRoll = UtilityManager.decodeRollFromOOB(msgOOB);
	queueDamage(rSource, rTarget, rRoll);
end

--
-- Effects
--

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.prepareCombatRoll(rSource, rTarget, rRoll);
	rRoll.bPrivateResult = rRoll.bPrivateResult or rRoll.bSecret or false;
	if rRoll.aDice then
		if rRoll.bDiceFormula then
			for i = #rRoll.aDice, 1, -1 do
				table.remove(rRoll.aDice, i);
			end
		else
			rRoll.aDice.expr = nil;
		end
	end
	ActionDamage.applyDamageEffects(rSource, rTarget, rRoll);
	ActionDamage.applyTargetDamageDice(rSource, rTarget, rRoll);
	return true;
end

local function getDamageDescriptors(rRoll, sKind)
	local tDescriptors = { sKind, rRoll.sAttackType or "", tNames = { rRoll.sWeapon or "", rRoll.sMode or "" } };
	for _,sDamageType in ipairs(StringManagerGURPS4e.splitDamageTypes(rRoll.sDamageType or "", tDescriptors.tNames)) do
		table.insert(tDescriptors, sDamageType);
	end
	return tDescriptors;
end

local function normalizeDiceList(tDice)
	local tNormalized = {};
	for _,sDie in ipairs(tDice) do
		table.insert(tNormalized, DiceManagerGURPS4e.normalizeDice(sDie));
	end
	return tNormalized;
end

local function countDice(tDice)
	local nDice = #tDice;
	for sCount in (tDice.expr or ""):gmatch("(%d*)[dD]%d") do
		nDice = nDice + (tonumber(sCount) or 1);
	end
	return nDice;
end

function applyDamageEffects(rSource, rTarget, rRoll)
	if not rSource or not rRoll.aDice then
		return;
	end
	local bFormula = ((rRoll.aDice.expr or "") ~= "");

	local tAmounts = ActionsManagerGURPS4e.getRollAmounts(rSource, rTarget, { EffectManagerGURPS4e.TAG_DAMAGE }, getDamageDescriptors(rRoll, "damage"), nil,
			ActionsManagerGURPS4e.getRollQueryOptions(rRoll), rRoll);
	if tAmounts.nCount <= 0 then
		return;
	end
	rRoll.bDisabled = tAmounts.bDisabled;

	if #tAmounts.tAdd > 0 then
		local tDice, nAdd = {}, tAmounts.nAdd;
		local nWeaponDice = countDice(rRoll.aDice);
		for _,tComp in ipairs(tAmounts.tAdd) do
			nAdd = nAdd + EffectAmountManager.getPerDiceAmount(tComp, nWeaponDice);
			for _,sDie in ipairs(tComp.dice or {}) do
				table.insert(tDice, sDie);
			end
		end
		local nMod = EffectAmountManager.roundValue(nAdd, tAmounts.sAddRound);
		if bFormula then
			rRoll.aDice.expr = rRoll.aDice.expr .. ActionDamage.getFormulaEffectBonus(tDice, nMod);
		else
			if #tDice > 0 then
				DiceRollManager.addRollDamageDice(rSource, rRoll, normalizeDiceList(tDice), ActionDamage.getDiceSkinData(rRoll, true));
			end
			rRoll.nMod = (rRoll.nMod or 0) + nMod;
			rRoll.nDamageMod = (tonumber(rRoll.nDamageMod) or 0) + nMod;
		end
		if rRoll.nEffectMod then
			ActionCore.applyModRollEffect(rRoll, tDice, nMod, #tAmounts.tAdd);
		end
	end

	if #tAmounts.tMult > 0 then
		rRoll.nMultiplier = tAmounts.nMult;
		rRoll.sMultiplier = EffectAmountManager.getAmountsMultiplierText(tAmounts);
		rRoll.sMultRound = tAmounts.sMultRound or "down";
		if rRoll.tNotifications then
			table.insert(rRoll.tNotifications, EffectManager.buildEffectOutput(rRoll.sMultiplier));
		end
	end
end

function getFormulaEffectBonus(tDice, nMod)
	local sBonus = DiceManagerGURPS4e.normalizeDice(StringManager.convertDiceToString(tDice, nMod, true));
	sBonus = sBonus:gsub("(%d*)d(%d+)", "%1p%2");
	if sBonus ~= "" and not sBonus:match("^[%+%-]") then
		sBonus = "+" .. sBonus;
	end
	return sBonus;
end

local function hasLocationFilter(tComp)
	for _,s in ipairs(tComp.remainder or {}) do
		local sWord = StringManager.trim(s):lower():gsub("^!%s*", "");
		for _,sLocation in ipairs(DataCommon.aHitLocationData) do
			if sWord == sLocation:lower() then
				return true;
			end
		end
	end
	return false;
end

function applyTargetDamageDice(rSource, rTarget, rRoll)
	if not rTarget or not rRoll.aDice or rRoll.bHalfDamage or rRoll.nMultiplier then
		return;
	end
	local bFormula = ((rRoll.aDice.expr or "") ~= "");

	local tDice, nMod, tKeys = {}, 0, {};
	local tComps = EffectQueryManagerGURPS4e.getEffectComps(rTarget, EffectManagerGURPS4e.TAG_DAMAGE_AGAINST, getDamageDescriptors(rRoll, ""), rSource, { bIgnoreExpire = true });
	for _,tComp in ipairs(tComps) do
		local nCompMod = tComp.mod or 0;
		local bJoins = (EffectVarManager.getEffectVarFromNode(tComp.node, "sApply", "") == "")
			and not tComp.nMult and (#(tComp.dice or {}) > 0) and (nCompMod >= 0)
			and (nCompMod == math.floor(nCompMod)) and not hasLocationFilter(tComp);
		for _,sDie in ipairs(tComp.dice or {}) do
			if sDie:match("^%-") then
				bJoins = false;
			end
		end
		if bJoins then
			for _,sDie in ipairs(normalizeDiceList(tComp.dice)) do
				table.insert(tDice, sDie);
			end
			nMod = nMod + nCompMod;
			table.insert(tKeys, EffectOngoingManager.getEffectCompKey(tComp));
		end
	end
	if #tKeys == 0 then
		return;
	end

	if bFormula then
		rRoll.aDice.expr = rRoll.aDice.expr .. ActionDamage.getFormulaEffectBonus(tDice, nMod);
	else
		DiceRollManager.addRollDamageDice(rSource, rRoll, tDice, ActionDamage.getDiceSkinData(rRoll, true));
		rRoll.nMod = (rRoll.nMod or 0) + nMod;
	end
	rRoll.sTargetEffects = table.concat(tKeys, ";");
	if rRoll.nEffectMod then
		ActionCore.applyModRollEffect(rRoll, tDice, nMod, #tKeys);
	end
end

--
-- Dice
--

function getDiceSkinData(rRoll, bEffect)
	local tData = { dmgtype = table.concat(StringManagerGURPS4e.splitDamageTypes(rRoll.sDamageType or ""), ",") };
	if bEffect then
		tData.iconcolor = "FF00FF";
	end
	return tData;
end

local function addSimpleDamageDice(rRoll, sExpr, bEffect)
	local nCount, nSides, nMod = DiceManagerGURPS4e.parseSimpleDice(sExpr);
	if not nCount then
		return false;
	end
	local tDice = {};
	for _ = 1, nCount do
		table.insert(tDice, "d" .. nSides);
	end
	rRoll.aDice = {};
	DiceRollManager.addRollDamageDice(nil, rRoll, tDice, ActionDamage.getDiceSkinData(rRoll, bEffect));
	rRoll.nMod = (rRoll.nMod or 0) + nMod;
	rRoll.nDamageMod = nMod;
	return true;
end

--
-- Half damage and multipliers
--

local function getAdjustedDamage(rRoll)
	local tAdjusted = {
		bHalfDamage = rRoll.bHalfDamage and true or false,
		nMult = tonumber(rRoll.nMultiplier),
		sMult = rRoll.sMultiplier or "",
		sRound = rRoll.sMultRound,
	};
	tAdjusted.nBase = tonumber(rRoll.nTotal) or 0;
	tAdjusted.nHalf = tAdjusted.bHalfDamage and math.floor(tAdjusted.nBase / 2) or tAdjusted.nBase;
	tAdjusted.nTotal = tAdjusted.nHalf;
	if tAdjusted.nMult then
		tAdjusted.nTotal = EffectAmountManager.roundValue(tAdjusted.nHalf * tAdjusted.nMult, tAdjusted.sRound);
	end
	return tAdjusted;
end

local function getDiceLabel(tDice)
	if (tDice.expr or "") ~= "" then
		return tDice.expr;
	end
	local tTypes, tCount = {}, {};
	for _,vDie in ipairs(tDice) do
		local sType = tostring((type(vDie) == "table") and vDie.type or vDie);
		if not tCount[sType] then
			table.insert(tTypes, sType);
			tCount[sType] = 0;
		end
		tCount[sType] = tCount[sType] + 1;
	end
	local sLabel = "";
	for _,sType in ipairs(tTypes) do
		local sSign, sDie = sType:match("^(%-?)(.*)$");
		if (sSign == "") and (sLabel ~= "") then
			sSign = "+";
		end
		sLabel = sLabel .. sSign .. tCount[sType] .. sDie;
	end
	return sLabel;
end

local function getMultiplierFormula(sMult)
	return (sMult:gsub("%s+%a+$", ""):gsub("%s+", ""):gsub("[xX]", "*"));
end

local function showAdjustedTotal(rMessage, rRoll, tAdjusted)
	local tDice = UtilityManager.copyDeep(rRoll.aDice);
	local sRolled = tDice.expr;
	local nRolled = Utility.getDiceTotal(tDice);
	local nMod = tonumber(rRoll.nMod) or 0;
	local sBase = getDiceLabel(tDice);
	if nMod ~= 0 then
		sBase = sBase .. string.format("%+d", nMod);
	end

	tDice.expr = string.format("(%s)-(%d)", sBase, nMod + 1);
	if (sBase ~= "") and (Utility.getDiceTotal(tDice) == nRolled - 1) then
		local sInner = string.format("(%s)", sBase);
		if tAdjusted.bHalfDamage then
			sInner = sInner .. "/2";
		end
		local sFormula = sInner;
		if tAdjusted.nMult then
			if tAdjusted.bHalfDamage then
				sFormula = string.format("(%s)", sFormula);
			end
			sFormula = sFormula .. getMultiplierFormula(tAdjusted.sMult);
		end
		tDice.expr = sFormula;
		if Utility.getDiceTotal(tDice) ~= tAdjusted.nTotal then
			if tAdjusted.nMult and tAdjusted.bHalfDamage then
				sInner = string.format("(%s)", sInner);
			end
			tDice.expr = sInner;
			local nDifference = tAdjusted.nTotal - Utility.getDiceTotal(tDice);
			if nDifference ~= 0 then
				tDice.expr = string.format("%s%s(%d)", sInner, (nDifference < 0) and "-" or "+", math.abs(nDifference));
			end
		end
	else
		tDice.expr = sRolled;
	end

	rMessage.dice = tDice;
	rMessage.diemodifier = tAdjusted.nTotal - Utility.getDiceTotal(tDice);
end

--
-- Results
--

local function outputDamageMessage(rSource, rTarget, rRoll, tAdjusted)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);

	if rSource then
		local nShownMod = (tonumber(rRoll.nMod) or 0) - (tonumber(rRoll.nDamageMod) or 0);
		rMessage.text = string.format("%s%s\n%s: %s%s",
			ActionsManagerGURPS4e.getTargetPrefix(rTarget, rMessage.secret),
			rMessage.text,
			ActionsManagerGURPS4e.getWeaponLabel(rRoll.sWeapon, rRoll.sMode),
			rRoll.sDamage or "",
			(nShownMod ~= 0) and string.format(" : [%+d]", nShownMod) or ""
		);
	else
		rMessage.sender = nil;
		if CombatManager.isCTHidden(ActorManager.getCTNode(rTarget)) then
			rMessage.secret = true;
		end
		rMessage.text = string.format("[DAMAGE] %s : %s", rTarget.sName or "", rRoll.sDamage or "");
	end
	if tAdjusted then
		showAdjustedTotal(rMessage, rRoll, tAdjusted);
	end

	local nLimited, sLimit = DamageManager.limitDamage(rRoll.nTotal, rRoll.sDamageType);
	rMessage.nTotal = nLimited;
	if sLimit then
		rMessage.text = rMessage.text .. "\n" .. sLimit;
	end

	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function onRoll(rSource, rTarget, rRoll)
	rTarget = ActionsManagerGURPS4e.getTowerTarget(rSource, rTarget, rRoll);
	if not ActionsManagerGURPS4e.matchesCombatRoll(rSource, rTarget, rRoll) then
		return;
	end
	if rRoll.sDamageTargetID then
		if rRoll.bTower and not rTarget then
			rTarget = ActorManager.resolveActor(rRoll.sDamageTarget);
		end
		if not DamagePromptManager.matchesRoll(rSource, rTarget, rRoll) then
			return;
		end
	end
	local bPrivate = rRoll.bPrivateResult or ActionsManagerGURPS4e.isPrivateCombatRoll(rRoll);
	if ActionsManagerGURPS4e.isInjuryResultPrivate(rSource, rTarget, bPrivate) then
		rRoll.bSecret, rRoll.bPrivateResult = true, true;
	end
	if (not rSource and not rTarget) or not AbilitySequenceManager.acceptResult(rSource, rTarget, rRoll) then
		return;
	end

	local _, _, sDamage = DamageManager.decodeDamageRoll(rRoll.sDesc or "");
	sDamage = rRoll.sDamage or sDamage;
	if (sDamage or "") == "" then
		return;
	end

	local sResult, tResult = DamageManager.parseDamageString(sDamage);
	rRoll.sDamage = sResult;
	rRoll.nDivisor = tResult.nDivisor;
	rRoll.sFragmentation = tResult.sFragmentation;
	rRoll.sDamageType = tResult.sDamageType;

	local tAdjusted = nil;
	if rRoll.bHalfDamage or rRoll.nMultiplier then
		tAdjusted = getAdjustedDamage(rRoll);
		rRoll.nTotal = tAdjusted.nTotal;
		rRoll.bHalfDamage = nil;
		rRoll.nMultiplier = nil;
		rRoll.sMultiplier = nil;
		rRoll.sMultRound = nil;
	end

	rRoll.nTotal = math.floor(ActionsManagerGURPS4e.total(rRoll));
	RollPresentationManager.present("damage", outputDamageMessage, rSource, rTarget, rRoll, tAdjusted);
	ActionsManagerGURPS4e.commitRollUses(rRoll);
	ActionDamage.notifyApply(rSource, rTarget, rRoll);
end

--
-- Damage dropped on the combat tracker
--

function queueDamageFromDrop(rTarget, draginfo)
	if not rTarget or not draginfo then
		return;
	end
	local nTotal = tonumber(draginfo.getNumberData());
	if not nTotal then
		return;
	end
	local _, _, sDamage = DamageManager.decodeDamageRoll(draginfo.getDescription());
	local _, tDamage = DamageManager.parseDamageString(sDamage);
	InjuryManager.queueDamageEntry(nil, rTarget, {
		nTotal = nTotal,
		sDamageType = tDamage.sDamageType,
		nDivisor = tDamage.nDivisor,
		bPrivateResult = draginfo.getSecret(),
	});
end

--
-- Rolls
--

function buildDamageRoll(rActor, sWeapon, sMode, sDamage, bHalfDamage, sAttackType, nWeaponST)
	sDamage = CharCombatManager.resolveActorDamage(rActor and ActorManager.getCreatureNode(rActor), sDamage, nWeaponST);
	local sResult, tResult = DamageManager.parseDamageString(sDamage);

	local sBase = tResult.sDamage or "";
	local rRoll = {
		sType = "damage",
		sDesc = bHalfDamage and "[HALF DAMAGE]" or "[DAMAGE]",
		aDice = {},
		nMod = 0,

		sWeapon = sWeapon,
		sMode = sMode,
		sDamage = sResult,
		sDamageType = tResult.sDamageType,
		sAttackType = sAttackType,
		bHalfDamage = bHalfDamage and true or nil,
	};

	if addSimpleDamageDice(rRoll, sBase) then
		return rRoll;
	end
	if sBase:match("%d[dD]") or sBase:match("^[dD]") then
		rRoll.aDice = { expr = DiceManagerGURPS4e.normalizeDice(sBase) };
		rRoll.bDiceFormula = true;
		return rRoll;
	end
	local nDamage = tonumber((sBase:gsub("%s+", "")));
	-- "+1 if mounted" and "10 yards" are not damage
	if nDamage and ((tResult.sDamageType ~= "") or not tResult.sUnread) then
		rRoll.nMod = nDamage;
		rRoll.nDamageMod = nDamage;
		return rRoll;
	end
end

-- v3.19.2 saved the adds and the halving only in the dice formula
function updateOldRoll(rRoll)
	if rRoll.nDamageMod or rRoll.bDiceFormula or not rRoll.sDamage then
		return;
	end
	local rCurrent = ActionDamage.buildDamageRoll(nil, rRoll.sWeapon, rRoll.sMode, rRoll.sDamage, rRoll.sDesc == "[HALF DAMAGE]");
	for sField,vValue in pairs(rCurrent or {}) do
		rRoll[sField] = vValue;
	end
end

function getRolls(rActor, sWeapon, sMode, sDamage, bHalfDamage, sNode)
	local sAttackType = "";
	local nWeaponST;
	if (sNode or ""):match("rangedmodelist") then
		sAttackType = "ranged";
		local nodeMode = DB.findNode(sNode);
		nWeaponST = nodeMode and CharCombatManager.getModeWeaponST(nodeMode);
	elseif (sNode or ""):match("meleemodelist") then
		sAttackType = "melee";
	end

	local tRolls = {};
	for _,sPart in ipairs(DamageManager.splitDamageParts(sDamage)) do
		local rRoll = ActionDamage.buildDamageRoll(rActor, sWeapon, sMode, sPart, bHalfDamage, sAttackType, nWeaponST);
		if rRoll then
			table.insert(tRolls, rRoll);
		end
	end
	return tRolls;
end

function performRoll(draginfo, rActor, sWeapon, sMode, sDamage, bHalfDamage, sNode)
	local tRolls = ActionDamage.getRolls(rActor, sWeapon, sMode, sDamage, bHalfDamage, sNode);
	if #tRolls == 0 then
		ChatManager.SystemMessage(string.format(Interface.getString("damage_message_nodice"), sWeapon or "", sDamage or ""));
		return;
	end

	ActionsManagerGURPS4e.performMultiAction(draginfo, rActor, "damage", tRolls);
end

function performOngoingRoll(rActor, sDamage, sLabel, bSecret)
	local sResult, tResult = DamageManager.parseDamageString(sDamage);
	local sExpr = tResult.sDamage or "";

	local rRoll = {
		sType = "damage",
		sDesc = "[DAMAGE]",
		aDice = {},
		nMod = 0,
		sWeapon = sLabel,
		sMode = "",
		sDamage = sResult,
		sDamageType = tResult.sDamageType,
		bSecret = bSecret and true or nil,
		bPrivateResult = bSecret and true or nil,
	};
	if not addSimpleDamageDice(rRoll, sExpr, true) then
		if sExpr:lower():match("d") then
			rRoll.aDice = { expr = DiceManagerGURPS4e.normalizeDice(sExpr) };
			rRoll.bDiceFormula = true;
		else
			rRoll.nMod = DiceManager.evalDiceMathExpression(DiceManagerGURPS4e.normalizeDice(sExpr)) or 0;
			rRoll.nDamageMod = rRoll.nMod;
		end
	end

	-- The modifier box is for the next roll made by hand
	ActionsManagerGURPS4e.withLockedModifiers(function()
		ActionsManager.applyModifiers(nil, rActor, rRoll, true);
		ActionsManager.roll(nil, { rActor }, rRoll, true);
	end);
end

--
-- Tooltip previews
--

local function getDamageText(rRoll)
	local sText = getDiceLabel(rRoll.aDice or {});
	local nMod = tonumber(rRoll.nMod) or 0;
	if sText == "" then
		sText = tostring(rRoll.bHalfDamage and math.floor(nMod / 2) or nMod);
	elseif nMod ~= 0 then
		sText = sText .. string.format("%+d", nMod);
	end
	sText = sText:gsub("p(%d)", "d%1"):gsub("d6%f[%D]", "d"):gsub("%*", "x");
	if (rRoll.sMultiplier or "") ~= "" then
		if sText:match("[%+%-x/]") then
			sText = "(" .. sText .. ")";
		end
		sText = sText .. " " .. rRoll.sMultiplier;
	end
	return sText;
end

function getCurrentText(tRolls)
	if not tRolls or (#tRolls == 0) then
		return nil;
	end
	local tText = {};
	for _,rRoll in ipairs(tRolls) do
		table.insert(tText, getDamageText(rRoll));
	end
	return ActionsManagerGURPS4e.getLabelledText(ActionsManagerGURPS4e.getRollLabel(tRolls[1]), table.concat(tText, ", "));
end

function getPreviewText(rActor, tRolls)
	if not tRolls or (#tRolls == 0) then
		return nil;
	end
	local tBase, tAfter = {}, {};
	local bAllDisabled = true;
	for _,rRoll in ipairs(tRolls) do
		table.insert(tBase, getDamageText(rRoll));
		if not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll) then
			return nil;
		end
		if DisabledRollManager.isDisabledAfterEffects(rRoll) then
			table.insert(tAfter, Interface.getString("roll_tooltip_disabled_part"));
		else
			bAllDisabled = false;
			table.insert(tAfter, getDamageText(rRoll));
		end
	end
	local sLabel = ActionsManagerGURPS4e.getRollLabel(tRolls[1]);
	if bAllDisabled then
		return ActionsManagerGURPS4e.getDisabledPreviewText(sLabel);
	end
	return ActionsManagerGURPS4e.getPreviewText(sLabel, table.concat(tAfter, ", "), table.concat(tBase, ", "));
end
