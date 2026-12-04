-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Damage rolls: building them, the effects on them, and handing the result to the target's damage window.

OOB_MSGTYPE_APPLYDMG = "applydmg";

function onInit()
	OOBManager.registerOOBMsgHandler(ActionDamage.OOB_MSGTYPE_APPLYDMG, ActionDamage.handleApplyDamage);

	ActionsManager.registerModHandler("damage", ActionDamage.modRoll);
	ActionsManager.registerResultHandler("damage", ActionDamage.onRoll);
end

-- The host check guards against older senders that broadcast.
function handleApplyDamage(msgOOB)
	if not Session.IsHost then
		return;
	end

	local rSource = ActorManager.resolveActor(msgOOB.sSourceNode);
	local rTarget = ActorManager.resolveActor(msgOOB.sTargetNode);
	if not rTarget then
		return;
	end

	local rRoll = UtilityManager.decodeRollFromOOB(msgOOB);
	ActionDamage.applyDamage(rSource, rTarget, rRoll);
end

-- CoreRPG's applyModifiers clears a dice formula unless the mod handler returns true.
function modRoll(rSource, rTarget, rRoll)
	-- A dragged roll carries both a formula and dice: keep only the one this roll uses.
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

-- Multipliers apply when the roll lands (getAdjustedDamage). Fixed damage takes no DMG effects.
function applyDamageEffects(rSource, rTarget, rRoll)
	if not rSource or not rRoll.aDice then
		return;
	end
	local bFormula = ((rRoll.aDice.expr or "") ~= "");
	if not bFormula and (#rRoll.aDice == 0) then
		return;
	end

	local tDescriptors = { "damage", rRoll.sAttackType or "", rRoll.sWeapon or "", rRoll.sMode or "" };
	for _, dt in ipairs(StringManagerGURPS4e.splitDamageTypes(rRoll.sDamageType or "")) do
		table.insert(tDescriptors, dt);
	end

	local tAmounts = EffectManagerGURPS4e.getEffectAmounts(rSource, EffectManagerGURPS4e.TAG_DAMAGE, tDescriptors, rTarget, ActionsManagerGURPS4e.getRollQueryOptions(rRoll));
	if tAmounts.nCount <= 0 then
		return;
	end

	if #tAmounts.tAdd > 0 then
		local tDice = {};
		for _, tComp in ipairs(tAmounts.tAdd) do
			for _, sDie in ipairs(tComp.dice or {}) do
				table.insert(tDice, sDie);
			end
		end
		local nMod = EffectManagerGURPS4e.roundValue(tAmounts.nAdd, tAmounts.sAddRound);
		if bFormula then
			rRoll.aDice.expr = rRoll.aDice.expr .. ActionDamage.getFormulaEffectBonus(tDice, nMod);
		else
			if #tDice > 0 then
				local tEffectDice = {};
				for _, sDie in ipairs(tDice) do
					table.insert(tEffectDice, ManagerGURPS4e.normalizeGURPSDice(sDie));
				end
				DiceRollManager.addRollDamageDice(rSource, rRoll, tEffectDice, ActionDamage.getDiceSkinData(rRoll, true));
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
		rRoll.sMultiplier = EffectManagerGURPS4e.getAmountsMultiplierText(tAmounts);
		rRoll.sMultRound = tAmounts.sMultRound or "down";
		if rRoll.tNotifications then
			table.insert(rRoll.tNotifications, EffectManager.buildEffectOutput(rRoll.sMultiplier));
		end
	end
end

-- Effect dice are written as "p": "+2p6+1".
function getFormulaEffectBonus(tDice, nMod)
	local sBonus = ManagerGURPS4e.normalizeGURPSDice(StringManager.convertDiceToString(tDice, nMod, true));
	sBonus = sBonus:gsub("(%d*)d(%d+)", "%1p%2");
	if sBonus ~= "" and not sBonus:match("^[%+%-]") then
		sBonus = "+" .. sBonus;
	end
	return sBonus;
end

-- Hit locations are chosen only in the damage window.
local function hasLocationFilter(tComp)
	for _, s in ipairs(tComp.remainder or {}) do
		local sWord = StringManager.trim(s):lower():gsub("^!%s*", "");
		for _, sLocation in ipairs(DataCommon.aHitLocationData) do
			if sWord == sLocation:lower() then
				return true;
			end
		end
	end
	return false;
end

-- Parts with dice join the roll (rRoll.sTargetEffects); the damage window adds the others.
function applyTargetDamageDice(rSource, rTarget, rRoll)
	if not rTarget or not rRoll.aDice or rRoll.bHalfDamage or rRoll.nMultiplier then
		return;
	end
	local bFormula = ((rRoll.aDice.expr or "") ~= "");

	local tDescriptors = { "", rRoll.sAttackType or "", rRoll.sWeapon or "", rRoll.sMode or "" };
	for _, dt in ipairs(StringManagerGURPS4e.splitDamageTypes(rRoll.sDamageType or "")) do
		table.insert(tDescriptors, dt);
	end

	local tDice, nMod, tKeys = {}, 0, {};
	for _, tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rTarget, EffectManagerGURPS4e.TAG_DAMAGE_AGAINST, tDescriptors, rSource, { bIgnoreExpire = true })) do
		local nCompMod = tComp.mod or 0;
		local bJoins = not tComp.nMult and (#(tComp.dice or {}) > 0) and (nCompMod >= 0)
			and (nCompMod == math.floor(nCompMod)) and not hasLocationFilter(tComp);
		for _, sDie in ipairs(tComp.dice or {}) do
			if sDie:match("^%-") then
				bJoins = false;
			end
		end
		if bJoins then
			for _, sDie in ipairs(tComp.dice) do
				table.insert(tDice, ManagerGURPS4e.normalizeGURPSDice(sDie));
			end
			nMod = nMod + (tComp.mod or 0);
			table.insert(tKeys, EffectManagerGURPS4e.getEffectCompKey(tComp));
		end
	end
	if #tKeys == 0 then
		return;
	end

	if bFormula then
		local sBonus = ActionDamage.getFormulaEffectBonus(tDice, nMod);
		rRoll.aDice.expr = rRoll.aDice.expr .. sBonus;
	else
		DiceRollManager.addRollDamageDice(rSource, rRoll, tDice, ActionDamage.getDiceSkinData(rRoll, true));
		rRoll.nMod = (rRoll.nMod or 0) + nMod;
	end
	-- An effect part has no ";" in it, so the keys are joined with one.
	rRoll.sTargetEffects = table.concat(tKeys, ";");
	if rRoll.nEffectMod then
		ActionCore.applyModRollEffect(rRoll, tDice, nMod, #tKeys);
	end
end

-- CoreRPG uses the first damage type with a skin set. bEffect tints the dice.
function getDiceSkinData(rRoll, bEffect)
	local tData = { dmgtype = table.concat(StringManagerGURPS4e.splitDamageTypes(rRoll.sDamageType or ""), ",") };
	if bEffect then
		tData.iconcolor = "FF00FF";
	end
	return tData;
end

-- nDamageMod is the damage's own part of nMod. Returns false for damage that must stay a formula ("3dx2").
function addSimpleDamageDice(rRoll, sExpr, bEffect)
	local nCount, nSides, nMod = ManagerGURPS4e.parseSimpleDice(sExpr);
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

-- Half damage rounds down, then DMG multipliers round as they say.
function getAdjustedDamage(rRoll)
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
		tAdjusted.nTotal = EffectManagerGURPS4e.roundValue(tAdjusted.nHalf * tAdjusted.nMult, tAdjusted.sRound);
	end
	return tAdjusted;
end
function getAdjustedDamageTotal(rRoll)
	return ActionDamage.getAdjustedDamage(rRoll).nTotal;
end

function getDiceLabel(tDice)
	if (tDice.expr or "") ~= "" then
		return tDice.expr;
	end
	local tTypes, tCount = {}, {};
	for _, vDie in ipairs(tDice) do
		local sType = tostring((type(vDie) == "table") and vDie.type or vDie);
		if not tCount[sType] then
			table.insert(tTypes, sType);
			tCount[sType] = 0;
		end
		tCount[sType] = tCount[sType] + 1;
	end
	local sLabel = "";
	for _, sType in ipairs(tTypes) do
		local sSign, sDie = sType:match("^(%-?)(.*)$");
		if (sSign == "") and (sLabel ~= "") then
			sSign = "+";
		end
		sLabel = sLabel .. sSign .. tCount[sType] .. sDie;
	end
	return sLabel;
end

-- "x2.5 /2 up" is "*2.5/2".
local function getMultiplierFormula(sMult)
	return (sMult:gsub("%s+%a+$", ""):gsub("%s+", ""):gsub("[xX]", "*"));
end

-- Adds a formula line such as ((6d6*3+18)/2)*2.5 when FG evaluates rewritten formulas.
function showAdjustedTotal(rMessage, rRoll, tAdjusted)
	local tSteps = {};
	if tAdjusted.bHalfDamage then
		table.insert(tSteps, "HALVED");
	end
	if tAdjusted.nMult then
		table.insert(tSteps, tAdjusted.sMult);
	end
	rMessage.text = rMessage.text .. string.format("\n[%s TO %d]", table.concat(tSteps, ", "), tAdjusted.nTotal);

	local tDice = UtilityManager.copyDeep(rRoll.aDice);
	local sRolled = tDice.expr;
	local nRolled = Utility.getDiceTotal(tDice);
	local nMod = tonumber(rRoll.nMod) or 0;
	local sBase = ActionDamage.getDiceLabel(tDice);
	if nMod ~= 0 then
		sBase = sBase .. string.format("%+d", nMod);
	end

	-- The check: a formula that comes to 1 less than the dice as rolled.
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

function onRoll(rSource, rTarget, rRoll)
	if not rSource and not rTarget then
		return;
	end

	local _, _, sDamage = DamageManagerGURPS4e.decodeDamageRoll(rRoll.sDesc or "");
	sDamage = rRoll.sDamage or sDamage;

	if not sDamage or sDamage == "" then
		return;
	end

	local sResult, tResult = DamageManagerGURPS4e.parseDamageString(sDamage)

	rRoll.sDamage = sResult;
	rRoll.nDivisor = tResult.nDivisor;
	rRoll.sFragmentation = tResult.sFragmentation;
	rRoll.sDamageType = tResult.sDamageType;

	-- Half damage past 1/2D, and the multipliers of DMG effects.
	local tAdjusted = nil;
	if rRoll.bHalfDamage or rRoll.nMultiplier then
		tAdjusted = ActionDamage.getAdjustedDamage(rRoll);
		rRoll.nTotal = tAdjusted.nTotal;
		rRoll.bHalfDamage = nil;
		rRoll.nMultiplier = nil;
		rRoll.sMultiplier = nil;
		rRoll.sMultRound = nil;
	end
	-- The modifier shown in chat leaves out the part that is in the damage itself ("2d+1").
	local nShownMod = (tonumber(rRoll.nMod) or 0) - (tonumber(rRoll.nDamageMod) or 0);

	if rSource then
		local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
		rRoll.nTotal = ActionsManagerGURPS4e.total(rRoll);

		rMessage.text = string.format("%s%s\n%s%s: %s%s",
			rTarget and rTarget.sName and rTarget.sName .. ", " or "",
			rMessage.text,
			rRoll.sWeapon or "",
			rRoll.sMode and rRoll.sMode ~= "" and ((rRoll.sWeapon and rRoll.sWeapon ~= "") and " (" .. rRoll.sMode .. ")" or rRoll.sMode) or "",
			rRoll.sDamage or "",
			nShownMod ~= 0 and string.format(" : [%+d]", nShownMod) or ""
		);
		rMessage.nTotal = rRoll.nTotal;
		if tAdjusted then
			ActionDamage.showAdjustedTotal(rMessage, rRoll, tAdjusted);
		end

		if rRoll.nTotal <= 0 and StringManagerGURPS4e.containsAny({ "cr" }, rRoll.sDamageType) then
			rMessage.text = rMessage.text .. "\n[NO DAMAGE]";
			rMessage.nTotal = 0;
		elseif rRoll.nTotal < 1 then
			rMessage.text = rMessage.text .. "\n[MINIMUM 1 DAMAGE]";
			rMessage.nTotal = 1;
		end

		ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
	end

	if rTarget then
		if not rSource then
			local rMessage = ActionsManagerGURPS4e.createActionMessage(nil, rRoll);
			rRoll.nTotal = ActionsManagerGURPS4e.total(rRoll);

			rMessage.sender = nil;
			rMessage.text = string.format("[DAMAGE] %s%s",
				rTarget and rTarget.sName or "",
				string.format(" : %s", rRoll.sDamage or "")
			);
			rMessage.nTotal = rRoll.nTotal;
			if tAdjusted then
				ActionDamage.showAdjustedTotal(rMessage, rRoll, tAdjusted);
			end
			ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
		end

		local msgOOB = UtilityManager.encodeRollToOOB(rRoll);
		msgOOB.type = ActionDamage.OOB_MSGTYPE_APPLYDMG;
		msgOOB.sSourceNode = ActorManager.getCreatureNodeName(rSource);
		msgOOB.sTargetNode = ActorManager.getCreatureNodeName(rTarget);

		Comm.deliverOOBMessage(msgOOB, "");
	end
end

-- Host only.
function applyDamageFromDrop(rTarget, draginfo)
	if not rTarget or not draginfo then
		return;
	end

	local rRoll = {
		sType = "damage",
		sDesc = draginfo.getDescription() or "",
		nTotal = tonumber(draginfo.getNumberData()) or 0,
		sDamageType = "",
	};
	ActionDamage.applyDamage(nil, rTarget, rRoll);
end

function applyDamage(rSource, rTarget, rRoll)
	local nodeCT = ActorManager.getCTNode(rTarget);
	if not nodeCT then
		-- Damage is worked out in the combat tracker, so tell the GM instead of dropping it.
		if rTarget and Session.IsHost then
			ChatManager.SystemMessage(string.format(Interface.getString("damage_message_notinct"), ActorManager.resolveDisplayName(rTarget)));
		end
		return;
	end

	local nTotal = rRoll.nTotal or 0;
	if nTotal <= 0 and StringManagerGURPS4e.containsAny({ "cr" }, rRoll.sDamageType) then
		nTotal = 0;
	elseif nTotal < 1 then
		nTotal = 1;
	end

	if nTotal <= 0 then
		return;
	end

	local sHitLocation = "Torso";
	local nDR = InjuryManagerGURPS4e.getLocationDR(rTarget, sHitLocation);

	local nodeDamage = DB.createChild(DB.createChild(nodeCT, "damage"));
	DB.setValue(nodeDamage, "sourcenode", "string", ActorManager.getCreatureNodeName(rSource));
	DB.setValue(nodeDamage, "targetnode", "string", ActorManager.getCreatureNodeName(rTarget));
	DB.setValue(nodeDamage, "armordivisor", "number", tonumber(rRoll.nDivisor) or 1);
	DB.setValue(nodeDamage, "damagetype", "string", rRoll.sDamageType or "");
	DB.setValue(nodeDamage, "dr", "number", nDR);
	DB.setValue(nodeDamage, "hitlocation", "string", sHitLocation);
	DB.setValue(nodeDamage, "weapon", "string", rRoll.sWeapon or "");
	DB.setValue(nodeDamage, "mode", "string", rRoll.sMode or "");
	DB.setValue(nodeDamage, "attacktype", "string", rRoll.sAttackType or "");
	DB.setValue(nodeDamage, "rolledeffects", "string", rRoll.sTargetEffects or "");
	DB.setValue(nodeDamage, "injurytolerance", "string", DB.getValue(nodeCT, "damage_injurytolerance", "None"));
	DB.setValue(nodeDamage, "hardened", "string", DB.getValue(nodeCT, "damage_hardened", "None"));
	-- Damage goes in last: an open damage window recalculates on it and needs the fields above.
	DB.setValue(nodeDamage, "damage", "number", nTotal);
end

-- nil when there is nothing to roll ("HT-3 aff").
function buildDamageRoll(rActor, sWeapon, sMode, sDamage, bHalfDamage, sAttackType)
	-- "thr" and "sw" use the roller's current thrust or swing.
	sDamage = CharCombatManager.resolveActorDamage(rActor and ActorManager.getCreatureNode(rActor), sDamage);
	local sResult, tResult = DamageManagerGURPS4e.parseDamageString(sDamage);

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
	};

	-- Dice are halved after the roll (onRoll).
	if ActionDamage.addSimpleDamageDice(rRoll, sBase) then
		rRoll.bHalfDamage = bHalfDamage and true or nil;
	elseif sBase:match("%d[dD]") or sBase:match("^[dD]") then
		-- Other dice ("3dx2") stay a formula, with no skin.
		rRoll.aDice = { expr = ManagerGURPS4e.normalizeGURPSDice(sBase) };
		rRoll.bDiceFormula = true;
		rRoll.bHalfDamage = bHalfDamage and true or nil;
	elseif tonumber((sBase:gsub("%s+", ""))) then
		-- Fixed damage ("3 cr").
		rRoll.nMod = tonumber((sBase:gsub("%s+", "")));
		if bHalfDamage then
			rRoll.nMod = math.floor(rRoll.nMod / 2);
		end
	else
		return nil;
	end
	return rRoll;
end

-- sNode is the weapon mode, which tells melee from ranged. Each comma-separated part is its own roll and hit.
function getRolls(rActor, sWeapon, sMode, sDamage, bHalfDamage, sNode)
	local sAttackType = "";
	if (sNode or ""):match("rangedmodelist") then
		sAttackType = "ranged";
	elseif (sNode or ""):match("meleemodelist") then
		sAttackType = "melee";
	end

	local tRolls = {};
	for _, sPart in ipairs(DamageManagerGURPS4e.splitDamageParts(sDamage)) do
		local rRoll = ActionDamage.buildDamageRoll(rActor, sWeapon, sMode, sPart, bHalfDamage, sAttackType);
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

-- No attacker (DMGO, FATO). sLabel names the source in chat.
function performOngoingRoll(rActor, sDamage, sLabel, bSecret)
	local sResult, tResult = DamageManagerGURPS4e.parseDamageString(sDamage);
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
	};
	if not ActionDamage.addSimpleDamageDice(rRoll, sExpr, true) then
		if sExpr:lower():match("d") then
			rRoll.aDice = { expr = ManagerGURPS4e.normalizeGURPSDice(sExpr) };
			rRoll.bDiceFormula = true;
		else
			rRoll.nMod = tonumber((sExpr:gsub("%s+", ""))) or 0;
		end
	end

	ActionsManager.actionDirect(nil, "damage", { rRoll }, rActor);
end

THRUST_NAME = "Basic Thrust";
SWING_NAME = "Basic Swing";

-- In GURPS dice: "2d+3", "3dx2+1d", "(2d+3) x2".
function getDamageText(rRoll)
	local sText = ActionDamage.getDiceLabel(rRoll.aDice or {});
	local nMod = tonumber(rRoll.nMod) or 0;
	if sText == "" then
		sText = tostring(nMod);
	elseif nMod ~= 0 then
		sText = sText .. string.format("%+d", nMod);
	end
	-- A formula writes effect dice as "p6" and multiplies with "*".
	sText = sText:gsub("p(%d)", "d%1"):gsub("d6%f[%D]", "d"):gsub("%*", "x");
	if (rRoll.sMultiplier or "") ~= "" then
		if sText:match("[%+%-x/]") then
			sText = "(" .. sText .. ")";
		end
		sText = sText .. " " .. rRoll.sMultiplier;
	end
	return sText;
end

-- nil when DMG effects don't change the damage.
function getPreviewText(rActor, tRolls)
	if not tRolls or (#tRolls == 0) then
		return nil;
	end
	local tBase, tAfter = {}, {};
	for _, rRoll in ipairs(tRolls) do
		table.insert(tBase, ActionDamage.getDamageText(rRoll));
		if not ActionsManagerGURPS4e.applyPreviewEffects(rActor, rRoll) then
			return nil;
		end
		table.insert(tAfter, ActionDamage.getDamageText(rRoll));
	end
	return ActionsManagerGURPS4e.getPreviewText(ActionsManagerGURPS4e.getRollLabel(tRolls[1]), table.concat(tAfter, ", "), table.concat(tBase, ", "));
end
