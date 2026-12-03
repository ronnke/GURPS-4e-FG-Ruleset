-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--


OOB_MSGTYPE_APPLYDMG = "applydmg";
OOB_MSGTYPE_APPLYINJ = "applyinj";

function onInit()
	OOBManager.registerOOBMsgHandler(ActionDamage.OOB_MSGTYPE_APPLYDMG, ActionDamage.handleApplyDamage);
	OOBManager.registerOOBMsgHandler(ActionDamage.OOB_MSGTYPE_APPLYINJ, ActionDamage.handleApplyInjury);

	ActionsManager.registerModHandler("damage", ActionDamage.modRoll);
	ActionsManager.registerResultHandler("damage", ActionDamage.onRoll);
	ActionsManager.registerResultHandler("effectdice", ActionDamage.onEffectDiceRoll);
end

-- Both OOB messages are sent to the host only; the host check guards against older senders that broadcast.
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

function handleApplyInjury(msgOOB)
	if not Session.IsHost then
		return;
	end

	local rSource = ActorManager.resolveActor(msgOOB.sSourceNode);
	local rTarget = ActorManager.resolveActor(msgOOB.sTargetNode);
	if not rTarget then
		return;
	end

	ActionDamage.applyInjuryToPools(rSource, rTarget, msgOOB.sDamageType, tonumber(msgOOB.nInjury) or 0, msgOOB.sMessage or "");
end

-- Applies injury to each pool (HP, FP, CP) the damage type names. Host only.
function applyInjuryToPools(rSource, rTarget, sDamageType, nInjury, sMessage)
	local tPools = ActionDamage.getInjuryPools(sDamageType);
	if tPools.HP then
		ActionDamage.applyInjury(rSource, rTarget, "HP", nInjury, sMessage);
	end
	if tPools.FP then
		ActionDamage.applyInjury(rSource, rTarget, "FP", nInjury, sMessage);
	end
	if tPools.CP then
		ActionDamage.applyInjury(rSource, rTarget, "CP", nInjury, sMessage);
	end
end

-- Damage type tags that change how a hit works but don't name an injury pool.
local tInjuryModifierTypes = { dkb = true, nkb = true, dbt = true, nbt = true, ex = true, exp = true, inc = true, frag = true, sur = true };

function getInjuryPools(sDamageType)
    local tPools = { HP = false, FP = false, CP = false };
    local bAffliction = false;

    for _, dt in ipairs(StringManagerGURPS4e.splitDamageTypes(sDamageType or "")) do
        dt = dt:lower();
        if dt == "fat" then
            tPools.FP = true;
        elseif dt == "con" then
            tPools.CP = true;
        elseif dt == "aff" then
            bAffliction = true;
        elseif not tInjuryModifierTypes[dt] then
            tPools.HP = true;
        end
    end

    if not tPools.HP and not tPools.FP and not tPools.CP and not bAffliction then
        tPools.HP = true;
    end

    return tPools;
end

-- Damage rolls are separate dice (aDice list) when the damage is plain dice, or a dice formula
-- (aDice.expr) otherwise. CoreRPG's ActionsManager.applyModifiers clears a formula unless the mod handler
-- returns true, so this handler always does.
function modRoll(rSource, rTarget, rRoll)
    -- A dragged roll arrives with both a formula and a list of dice. A formula roll (bDiceFormula) keeps
    -- only its formula, and any other roll only its dice, so that what effects add below is rolled.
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

-- DMG effects on the attacker, the first step of the damage sequence. Their numbers and dice are added
-- to the roll: the dice join it as effect dice, and the numbers are added up and rounded. Their
-- multipliers ("DMG: x2", "/5") are multiplied together and go with the roll, which is
-- multiplied when it lands (see getAdjustedDamage). Effects can filter on the weapon, mode, melee or
-- ranged, and damage types. Fixed damage (no dice) takes no DMG effects.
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

    local tAmounts = EffectManagerGURPS4e.getEffectAmounts(rSource, EffectManagerGURPS4e.TAG_DAMAGE, tDescriptors, rTarget);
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
            -- Separate dice: the effect dice join the list with the damage type's skin, tinted as effect dice.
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

-- What effects add to a dice formula, such as "+2p6+1": their dice are written as effect dice (p6).
function getFormulaEffectBonus(tDice, nMod)
    local sBonus = ManagerGURPS4e.normalizeGURPSDice(StringManager.convertDiceToString(tDice, nMod, true));
    sBonus = sBonus:gsub("(%d*)d(%d+)", "%1p%2");
    if sBonus ~= "" and not sBonus:match("^[%+%-]") then
        sBonus = "+" .. sBonus;
    end
    return sBonus;
end

-- What tells one effect part from another, for the parts counted for a hit.
function getEffectCompKey(tComp)
    return string.format("%s|%d|%s", tComp.node and DB.getPath(tComp.node) or "", tComp.kComp or 0, tComp.original or "");
end

-- Whether an effect part filters on a hit location, which is only chosen in the damage window.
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

-- @DMG effects on the target of a damage roll made at it: the parts with dice join the roll as effect
-- dice, with their number, so they are thrown with the damage. They are listed in rRoll.sTargetEffects,
-- and the damage window then leaves them out (see getDamageTakenEffects).
-- The damage window still adds the rest, as it does for damage that arrives with no roll at the target:
--   * parts with no dice, and parts that take damage off (a negative die or number), which can take a
--     hit down to 0;
--   * parts that filter on a hit location;
--   * parts that multiply, and parts whose number has a fraction, which is rounded with the others;
--   * every part when the roll is halved or multiplied (half damage, or a DMG multiplier), as @DMG
--     is added to the damage after that.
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
            table.insert(tKeys, ActionDamage.getEffectCompKey(tComp));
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

-- Which dice skin a damage roll uses: CoreRPG takes the first of the roll's damage types that has a skin
-- set in the dice skin settings ("cut imp" uses the cut skin, then imp), else the general damage skin.
-- bEffect tints the dice as effect dice.
function getDiceSkinData(rRoll, bEffect)
    local tData = { dmgtype = table.concat(StringManagerGURPS4e.splitDamageTypes(rRoll.sDamageType or ""), ",") };
    if bEffect then
        tData.iconcolor = "FF00FF";
    end
    return tData;
end

-- Plain damage dice ("2d+1 cut") become separate dice with the damage type's skin. The modifier goes in
-- nMod, and nDamageMod records how much of nMod is the weapon's own adds and DMG effects: the rest is
-- the modifier box, which the chat text shows on its own.
-- Returns false, changing nothing, for damage that must stay a formula ("3dx2"). bEffect tints the dice
-- as effect dice, for damage an effect rolls (DMGO, FATO).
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

-- A damage roll that is halved or multiplied when it lands, worked out from the roll's total.
--   * The damage is everything rolled and added: the dice, the weapon's own adds ("2d+1"), the dice and
--     numbers of DMG effects, and the modifier box.
--   * Half damage (rRoll.bHalfDamage, the half damage button, past 1/2D) comes first: (damage)/2,
--     rounding down.
--   * The multipliers of DMG effects (rRoll.nMultiplier) then multiply that, and the result is rounded
--     as they say (rRoll.sMultRound), down when they don't.
-- Returns the steps: nBase is the damage, nHalf what half damage leaves of it, and nTotal the roll's
-- new total.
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

-- A roll's dice as the chat writes them: the formula of a formula roll, or the dice of a list ("2d6").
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

-- A DMG multiplier as a dice formula writes it: "x2.5 /2 up" is "*2.5/2".
local function getMultiplierFormula(sMult)
    return (sMult:gsub("%s+%a+$", ""):gsub("%s+", ""):gsub("[xX]", "*"));
end

-- Shows a halved or multiplied damage roll in its chat message. tAdjusted is the roll's
-- getAdjustedDamage. The message's result is the new total, and its formula line shows how the roll got
-- there:
--   half damage                     (6d6*3+18)/2
--   a multiplier                    (6d6*3+18)*2.5
--   half damage and a multiplier    ((6d6*3+18)/2)*2.5
-- Fantasy Grounds writes the line from the dice's formula and works the result out from it, so the
-- formula is rewritten on a copy of the dice. Whether a rewritten formula is worked out again is checked
-- first: if it isn't, the dice are left as rolled. When Fantasy Grounds makes something else of the
-- formula than the new total (it rounds its own way), the line shows what was added or taken off
-- instead, as in (6d6*3+18)-(46). Either way the message's modifier is set to what takes the dice to the
-- new total, so the result is right.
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

    local _, _, sDamage = ActionDamage.decodeDamageRoll(rRoll.sDesc or "");
    sDamage = rRoll.sDamage or sDamage;

    if not sDamage or sDamage == "" then
        return;
    end

    local sResult, tResult = ActionDamage.parseDamageString(sDamage)

    -- Add damage details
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

        -- Send the chat message
		ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
    end

    if rTarget then
        if not rSource then
            local rMessage = ActionsManagerGURPS4e.createActionMessage(nil, rRoll);
            rRoll.nTotal = ActionsManagerGURPS4e.total(rRoll);
    
            rMessage.sender = nil; -- No sender for target-only messages
            rMessage.text = string.format("[DAMAGE] %s%s",
                rTarget and rTarget.sName or "",
                string.format(" : %s", rRoll.sDamage or "")
            );
            rMessage.nTotal = rRoll.nTotal;
            if tAdjusted then
                ActionDamage.showAdjustedTotal(rMessage, rRoll, tAdjusted);
            end
            -- Send the chat message
		    ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
        end

        local msgOOB = UtilityManager.encodeRollToOOB(rRoll);
        msgOOB.type = ActionDamage.OOB_MSGTYPE_APPLYDMG;
        msgOOB.sSourceNode = ActorManager.getCreatureNodeName(rSource);
        msgOOB.sTargetNode = ActorManager.getCreatureNodeName(rTarget);
        
        -- Send the OOB message to the host only
        Comm.deliverOOBMessage(msgOOB, "");
    end
end

-- Applies a number or damage value dropped onto a combat tracker field (host only).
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
	local nDR = ActionDamage.getLocationDR(rTarget, sHitLocation);

	local nodeDamage = DB.createChild(DB.createChild(nodeCT, "damage"));
    DB.setValue(nodeDamage, "sourcenode", "string", ActorManager.getCreatureNodeName(rSource));
    DB.setValue(nodeDamage, "targetnode", "string", ActorManager.getCreatureNodeName(rTarget));
	DB.setValue(nodeDamage, "armordivisor", "number", tonumber(rRoll.nDivisor) or 1);
	DB.setValue(nodeDamage, "damagetype", "string", rRoll.sDamageType or "");
	DB.setValue(nodeDamage, "dr", "number", nDR);
	DB.setValue(nodeDamage, "hitlocation", "string", sHitLocation);
	-- What made the hit, for the filters of effects read by the damage window.
	DB.setValue(nodeDamage, "weapon", "string", rRoll.sWeapon or "");
	DB.setValue(nodeDamage, "mode", "string", rRoll.sMode or "");
	DB.setValue(nodeDamage, "attacktype", "string", rRoll.sAttackType or "");
	-- The target's @DMG parts whose dice were thrown with the damage roll (see applyTargetDamageDice).
	DB.setValue(nodeDamage, "rolledeffects", "string", rRoll.sTargetEffects or "");
	-- The target's Injury Tolerance and Hardened, as last chosen in its damage window.
	DB.setValue(nodeDamage, "injurytolerance", "string", DB.getValue(nodeCT, "damage_injurytolerance", "None"));
	DB.setValue(nodeDamage, "hardened", "string", DB.getValue(nodeCT, "damage_hardened", "None"));
	-- The damage goes in last. An open damage window works out the injury when the damage changes, and
	-- by then it needs the damage type, armor divisor and DR (a DR of 0 raises no change of its own).
	DB.setValue(nodeDamage, "damage", "number", nTotal);
end

-- Words in a defense's locations that cover each hit location. "Body" is torso, vitals and groin
-- [B283]; "all" is every location but the eyes.
local _tLocationWords = {
	Eye = { "eye", "eyes" },
	Skull = { "skull", "head", "all" },
	Face = { "face", "head", "all" },
	Neck = { "neck", "all" },
	Torso = { "torso", "body", "chest", "all" },
	Vitals = { "vitals", "torso", "body", "chest", "all" },
	Groin = { "groin", "body", "all" },
	Arm = { "arm", "arms", "limbs", "all" },
	Leg = { "leg", "legs", "limbs", "all" },
	Hand = { "hand", "hands", "extremities", "all" },
	Foot = { "foot", "feet", "extremities", "all" },
};

-- DR of the equipped defenses that cover a hit location (layered armour adds [B286]), and whether any
-- equipped defense lists locations at all.
local function getArmorDR(nodeActor, sHitLocation)
	local tWords = {};
	for _,s in ipairs(_tLocationWords[sHitLocation or ""] or {}) do
		tWords[s] = true;
	end

	local bHasLocations = false;
	local nDR = 0;
	for _,nodeDefense in ipairs(DB.getChildList(nodeActor, "combat.defenseslist")) do
		local sLocations = DB.getValue(nodeDefense, "locations", ""):lower();
		if (DB.getValue(nodeDefense, "isHidden", 0) == 0) and sLocations:match("%a") then
			bHasLocations = true;
			for sWord in sLocations:gmatch("%a+") do
				if tWords[sWord] then
					nDR = nDR + (tonumber(string.match(DB.getValue(nodeDefense, "dr", ""), "%d+") or "") or 0);
					break;
				end
			end
		end
	end
	return nDR, bHasLocations;
end

-- DR at a hit location. The actor's DR field ("combat.dr", read from the character sheet for a PC and
-- from the CT entry for an NPC) is its DR on the torso. When no equipped defense lists locations, that
-- value is used everywhere, as before. Otherwise the DR is the armour covering the location, plus
-- whatever the DR field holds beyond the torso armour: DR from traits such as Damage Resistance or
-- Toughness, which covers every location.
function getLocationDR(rActor, sHitLocation)
	local nodeActor = ActorManager.getCreatureNode(rActor);
	local nGeneral = tonumber(string.match(DB.getValue(nodeActor, "combat.dr", "0"), "%-?%d+%.?%d*") or "") or 0;

	local nArmor, bHasLocations = getArmorDR(nodeActor, sHitLocation);
	if not bHasLocations then
		return nGeneral;
	end
	local nTorsoArmor = getArmorDR(nodeActor, "Torso");
	return nArmor + math.max(0, nGeneral - nTorsoArmor);
end

function applyInjury(rSource, rTarget, sType, nInjury, sMessage)
    if not rSource and not rTarget then
        return;
    end

    local nodeTarget;
	if ActorManager.isPC(rTarget) then
		nodeTarget = ActorManager.getCreatureNode(rTarget);
	else
		nodeTarget = ActorManager.getCTNode(rTarget);
	end
	if not nodeTarget then
		return;
	end

    local nHP, nFP;
    if sType == "CP" then
        local nodeCT = ActorManager.getCTNode(rTarget);
        if not nodeCT then
            return;
        end
        local nCP = DB.getValue(nodeCT, "controlpoints", 0) + nInjury;
        DB.setValue(nodeCT, "controlpoints", "number", (nCP < 0 and 0 or nCP));
    elseif ActorManager.isPC(rTarget) then
        nHP = DB.getValue(nodeTarget, "attributes.injury", 0) + (sType == "HP" and nInjury or 0);
        nFP = DB.getValue(nodeTarget, "attributes.fatigue", 0) + (sType == "FP" and nInjury or 0);
        DB.setValue(nodeTarget, "attributes.injury", "number", (nHP < 0 and 0 or nHP));
        DB.setValue(nodeTarget, "attributes.fatigue", "number", (nFP < 0 and 0 or nFP));
    elseif ActorManager.isRecordType(rTarget, "npc") then
        nHP = DB.getValue(nodeTarget, "injury", 0) + (sType == "HP" and nInjury or 0);
        nFP = DB.getValue(nodeTarget, "fatigue", 0) + (sType == "FP" and nInjury or 0);
        DB.setValue(nodeTarget, "injury", "number", (nHP < 0 and 0 or nHP));
        DB.setValue(nodeTarget, "fatigue", "number", (nFP < 0 and 0 or nFP));
    elseif ActorManager.isRecordType(rTarget, "vehicle") then
        -- TODO: Vehicle Damage. Until then, tell the GM rather than dropping the hit silently.
        -- (Injury is applied on the host, so this local message is GM only.)
        ChatManager.SystemMessage(string.format(Interface.getString("damage_message_vehicle"),
                nInjury, sType, ActorManager.resolveDisplayName(rTarget)));
        return;
    else
        return;
    end

    local rMessageGM = { font = "sheetlabel", icon = "action_damage" };
    local rMessagePlayer = { font = "sheetlabel", icon = "action_damage" };

    if (sType == "HP" or sType == "FP") and nInjury < 0 then
	    rMessageGM.text = string.format(Interface.getString("damage_message_healing_gm"), -nInjury, sType, ActorManager.resolveDisplayName(rTarget));
        rMessagePlayer.text = string.format(Interface.getString("damage_message_healing"), ActorManager.resolveDisplayName(rTarget));
        if sMessage and sMessage ~= "" then
            rMessageGM.text = rMessageGM.text .. string.format("\n( %s)",sMessage);
        end
    elseif sType == "HP" or sType == "FP" then
	    rMessageGM.text = string.format(Interface.getString("damage_message_injury_gm"), nInjury, sType, ActorManager.resolveDisplayName(rTarget));
        rMessagePlayer.text = string.format(Interface.getString("damage_message_injury"), ActorManager.resolveDisplayName(rTarget));
        if sMessage and sMessage ~= "" then
            rMessageGM.text = rMessageGM.text .. string.format("\n( %s)",sMessage);
        end
    elseif sType == "CP" then
	    rMessageGM.text = string.format(Interface.getString("damage_message_cp_gm"), nInjury, ActorManager.resolveDisplayName(rTarget));
        rMessagePlayer.text = string.format(Interface.getString("damage_message_cp"), ActorManager.resolveDisplayName(rTarget));
        if sMessage and sMessage ~= "" then
            rMessageGM.text = rMessageGM.text .. string.format("\n( %s)",sMessage);
        end
    end

    ActionsManagerGURPS4e.messageDamageResult(rSource, rTarget, rMessageGM, rMessagePlayer);

    if sType == "HP" and nInjury > 0 then
        ActionDamage.applyShock(rTarget, nInjury);
    end
end

-- Shock (Basic Set): -1 per HP of injury to DX- and IQ-based rolls, including attacks, until the end of
-- the victim's next turn, to a maximum of -4. With 20 or more HP, -1 per HP/10 (rounded down) of injury.
-- A new hit adds to an existing Shock effect, still to -4. An "IMMUNE: shock" effect (High Pain
-- Threshold and the like) stops it. Turned off by the AUTOSHOCK option. On a combatant that is not
-- friendly the effect is for the GM only unless the AUTOEFFVIS option shows it to all.
SHOCK_MAX = 4;
SHOCK_EFFECT = "Shock";
function applyShock(rActor, nInjury)
    if OptionsManager.getOption("AUTOSHOCK") == "off" then
        return;
    end
    if not ActorManager.getCTNode(rActor) then
        return;
    end
    if #EffectManagerGURPS4e.getEffectComps(rActor, EffectManagerGURPS4e.TAG_IMMUNE, { ActionDamage.SHOCK_EFFECT }, nil, { bIgnoreExpire = true }) > 0 then
        return;
    end

    local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
    local nPerPenalty = (nHP >= 20) and math.floor(nHP / 10) or 1;
    local nShock = math.floor((nInjury or 0) / nPerPenalty);
    if nShock <= 0 then
        return;
    end

    -- Add to the penalty of a Shock effect already on the actor, and replace it.
    for _, nodeEffect in ipairs(EffectManagerGURPS4e.getEffectNodesByName(rActor, ActionDamage.SHOCK_EFFECT)) do
        for _, sComp in ipairs(EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))) do
            local tCompData = EffectManager.parseEffectCompSimple(sComp);
            if tCompData.type == EffectManagerGURPS4e.TAG_CHECK then
                nShock = nShock - tCompData.mod;
                break;
            end
        end
        EffectManager.removeEffectByNode(rActor, nodeEffect);
    end
    nShock = math.min(nShock, ActionDamage.SHOCK_MAX);

    EffectManagerGURPS4e.addAutoEffect(rActor,
        string.format("%s; CHECK: -%d dx, iq; ATK: -%d", ActionDamage.SHOCK_EFFECT, nShock, nShock),
        EffectManagerGURPS4e.EXPIRATION_DECENDNEXT);
end

function updateDamage(rActor)
	local nodeActor;
	if ActorManager.isPC(rActor) then
		nodeActor = ActorManager.getCreatureNode(rActor);
	else
		nodeActor = ActorManager.getCTNode(rActor);
	end
	if not nodeActor then
		return;
	end

    local nHP, nInjury;
    if ActorManager.isPC(rActor) then
        nHP = DB.getValue(nodeActor, "attributes.hitpoints", 0);
        nInjury = DB.getValue(nodeActor, "attributes.injury", 0);
        DB.setValue(nodeActor, "attributes.hps", "number", nHP - (nInjury < 0 and 0 or nInjury));
        DB.setValue(nodeActor, "attributes.hpstatus", "string", ActorManagerGURPS4e.getHPStatusThreshold(rActor));
    elseif ActorManager.isRecordType(rActor, "npc") then
        nHP = DB.getValue(nodeActor, "attributes.hitpoints", 0);
        nInjury = DB.getValue(nodeActor, "injury", 0);
        DB.setValue(nodeActor, "hps", "number", nHP - (nInjury < 0 and 0 or nInjury));
        DB.setValue(nodeActor, "hpstatus", "string", ActorManagerGURPS4e.getHPStatusThreshold(rActor));
    elseif ActorManager.isRecordType(rActor, "vehicle") then
    -- TODO: Vehicle Damage
		return;
	else
		return;
    end

	ActorManagerGURPS4e.updateHalfMoveDodge(rActor);
end

-- The parts of a damage text that are rolled on their own: "1d imp, 2d cut" is "1d imp" and "2d cut".
-- Commas inside brackets, such as an armor divisor or fragmentation, do not split.
function splitDamageParts(sDamage)
    local tParts = {};
    local nDepth = 0;
    local sPart = "";
    for sChar in (sDamage or ""):gmatch(".") do
        if (sChar == "(") or (sChar == "[") then
            nDepth = nDepth + 1;
        elseif (sChar == ")") or (sChar == "]") then
            nDepth = math.max(0, nDepth - 1);
        end
        if (sChar == ",") and (nDepth == 0) then
            table.insert(tParts, sPart);
            sPart = "";
        else
            sPart = sPart .. sChar;
        end
    end
    table.insert(tParts, sPart);

    local tResult = {};
    for _, s in ipairs(tParts) do
        s = StringManager.trim(s);
        if s ~= "" then
            table.insert(tResult, s);
        end
    end
    return tResult;
end

-- The damage roll for one part of a weapon's damage ("2d+1 cut"), or nil when it has nothing to roll,
-- such as an affliction ("HT-3 aff").
function buildDamageRoll(rActor, sWeapon, sMode, sDamage, bHalfDamage, sAttackType)
    -- Weapon damage written as "thr" or "sw" ("sw+2 cut") uses the roller's current thrust or swing.
    sDamage = CharCombatManager.resolveActorDamage(rActor and ActorManager.getCreatureNode(rActor), sDamage);
    local sResult, tResult = ActionDamage.parseDamageString(sDamage);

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

    -- Half damage of dice is halved after the roll (onRoll), with everything that was added to it.
    if ActionDamage.addSimpleDamageDice(rRoll, sBase) then
        -- Separate dice with the damage type's skin.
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

-- sNode is the weapon mode rolled, if any; it tells melee from ranged for effects.
-- Damage with parts separated by commas ("1d imp, 2d cut") is a damage roll for each part, and each
-- lands on the target as a hit of its own. A part with nothing to roll is left out.
function performRoll(draginfo, rActor, sWeapon, sMode, sDamage, bHalfDamage, sNode)
    local sAttackType = "";
    if (sNode or ""):match("rangedmodelist") then
        sAttackType = "ranged";
    elseif (sNode or ""):match("meleemodelist") then
        sAttackType = "melee";
    end

    local tRolls = {};
    for _, sPart in ipairs(ActionDamage.splitDamageParts(sDamage)) do
        local rRoll = ActionDamage.buildDamageRoll(rActor, sWeapon, sMode, sPart, bHalfDamage, sAttackType);
        if rRoll then
            table.insert(tRolls, rRoll);
        end
    end
    if #tRolls == 0 then
        -- Not damage dice, such as an affliction ("HT-3 aff"): nothing to roll.
        ChatManager.SystemMessage(string.format(Interface.getString("damage_message_nodice"), sWeapon or "", sDamage or ""));
        return;
    end

    ActionsManagerGURPS4e.performMultiAction(draginfo, rActor, "damage", tRolls);
end

-- Rolls damage onto rActor with no attacker, for ongoing effects (DMGO, FATO). The result lands in the
-- CT damage list like any hit. sLabel names the source in chat. Plain dice are thrown as effect dice.
-- bSecret rolls in secret.
function performOngoingRoll(rActor, sDamage, sLabel, bSecret)
    local sResult, tResult = ActionDamage.parseDamageString(sDamage);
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

-- Effects that change the damage and injury of a hit, for the CT damage window. They can filter on the
-- hit location, the damage types and what made the hit (tHit); rSource is the attacker, for IFT: and
-- targeted effects.
--   tDamage   @DMG effects on the target, which change the damage of the hit before DR (see
--             EffectManagerGURPS4e.getEffectAmounts). @DMG parts that were thrown with the damage roll
--             are in the damage already, and are left out: they are listed in tHit.sRolledEffects (see
--             applyTargetDamageDice).
--   nDR       DR effects on the target, added to its DR.
--   bImmune   IMMUNE on the target stops injury.
--   nVuln     VULN multiplies the injury and nReduce (DMGRED) divides it. The highest of each counts,
--             and sVulnRound and sReduceRound are how it rounds.
--   tInjury   INJ effects on the attacker and @INJ effects on the target, which change the injury itself.
-- These checks run each time the window recalculates, so they don't use up effects, and dice are not
-- rolled here: the window rolls each part once for a hit (see getEffectDiceTotal).
function getDamageTakenEffects(rTarget, rSource, sDamageType, sHitLocation, tHit)
    local tResult = { nDR = 0, nVuln = 1, nReduce = 1, bImmune = false, tNotes = {} };
    if not rTarget then
        return tResult;
    end

    -- IMMUNE matches damage types only. The other tags also match the hit location and what made the
    -- hit (tHit: sWeapon, sMode and sAttackType, "melee" or "ranged"), as DMG does on the damage roll.
    local tTypeDescriptors = StringManagerGURPS4e.splitDamageTypes(sDamageType or "");
    tHit = tHit or {};
    local tDescriptors = { sHitLocation or "", tHit.sAttackType or "", tHit.sWeapon or "", tHit.sMode or "" };
    for _, dt in ipairs(tTypeDescriptors) do
        table.insert(tDescriptors, dt);
    end
    local tExtra = { bIgnoreExpire = true };

    -- The highest multiplier (VULN) or divisor (DMGRED) above 1 among the target's sTag effects goes in
    -- tResult[sNumber], and how it rounds in tResult[sRound], with a note. "VULN: 2" and "VULN: x2" are
    -- the same, as are "DMGRED: 2" and "DMGRED: /2".
    local function setHighestEffect(sTag, sNumber, sRound, sOp, sNoteFormat)
        for _, tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rTarget, sTag, tDescriptors, rSource, tExtra)) do
            local nValue = tComp.mod or 1;
            if tComp.sMultOp then
                nValue = (tComp.sMultOp == sOp) and tComp.nMultValue or (1 / tComp.nMultValue);
            end
            if nValue > tResult[sNumber] then
                tResult[sNumber] = nValue;
                tResult[sRound] = tComp.sRound;
            elseif (nValue == tResult[sNumber]) and (nValue > 1) then
                tResult[sRound] = EffectManagerGURPS4e.pickRounding(tResult[sRound], tComp.sRound);
            end
        end
        if tResult[sNumber] > 1 then
            local sNote = string.format(sNoteFormat, tResult[sNumber]);
            if tResult[sRound] and (tResult[sRound] ~= "down") then
                sNote = sNote:gsub(" %(effect%)$", string.format(" %s (effect)", tResult[sRound]));
            end
            table.insert(tResult.tNotes, sNote);
        end
    end

    -- @DMG counts for a target that is immune too, as knockback is worked out from the damage.
    local tRolled = {};
    for sKey in (tHit.sRolledEffects or ""):gmatch("[^;]+") do
        tRolled[sKey] = true;
    end
    tResult.tDamage = EffectManagerGURPS4e.getEffectAmounts(rTarget, EffectManagerGURPS4e.TAG_DAMAGE_AGAINST, tDescriptors, rSource, tExtra, nil,
        function(tComp) return tRolled[ActionDamage.getEffectCompKey(tComp)]; end);

    if #EffectManagerGURPS4e.getEffectComps(rTarget, EffectManagerGURPS4e.TAG_IMMUNE, tTypeDescriptors, rSource, tExtra) > 0 then
        tResult.bImmune = true;
        table.insert(tResult.tNotes, "Immune (effect)");
        return tResult;
    end

    local nDR, nCount = EffectManagerGURPS4e.getEffectModifier(rTarget, EffectManagerGURPS4e.TAG_DR, tDescriptors, rSource, tExtra);
    if nCount > 0 and nDR ~= 0 then
        tResult.nDR = nDR;
        table.insert(tResult.tNotes, string.format("DR %+g (effect)", nDR));
    end

    setHighestEffect(EffectManagerGURPS4e.TAG_VULN, "nVuln", "sVulnRound", "x", "Vulnerable x%s (effect)");
    setHighestEffect(EffectManagerGURPS4e.TAG_DMGRED, "nReduce", "sReduceRound", "/", "Damage Reduction /%s (effect)");

    -- INJ needs an attacker, which ongoing damage does not have.
    tResult.tInjury = EffectManagerGURPS4e.getEffectAmounts(rTarget, EffectManagerGURPS4e.TAG_INJURY_AGAINST, tDescriptors, rSource, tExtra);
    if rSource then
        EffectManagerGURPS4e.getEffectAmounts(rSource, EffectManagerGURPS4e.TAG_INJURY, tDescriptors, rTarget, tExtra, tResult.tInjury);
    end

    return tResult;
end

--
-- Effect dice
--
-- The dice of HEALO, @DMG, INJ and @INJ effects are thrown on the table as effect dice, by the host,
-- as a roll of their own ("effectdice"). What the roll is for goes with it (sEffectRoll), and is done
-- when the dice land (onEffectDiceRoll). DMG dice join the damage roll, and DMGO and FATO are damage
-- rolls (performOngoingRoll).
--

EFFECTDICE_HEAL = "heal";
EFFECTDICE_HIT = "hit";

-- Throws the dice of an effect part (tCompData.dice, with nMod added) at rTarget, the combatant the
-- result is for. tRoll holds what the roll is for, and is sent with it.
function throwEffectDice(rTarget, tCompData, nMod, tRoll)
    local rRoll = {
        sType = "effectdice",
        sDesc = "[EFFECT]",
        aDice = {},
        nMod = nMod or 0,
        sEffect = tCompData.original or "",
        bSecret = EffectManagerGURPS4e.isEffectCompSecret(tCompData) and true or nil,
    };
    for k, v in pairs(tRoll or {}) do
        rRoll[k] = v;
    end
    DiceRollManager.addRollEffectDice(nil, rRoll, tCompData.dice, {});
    ActionsManager.actionDirect(nil, "effectdice", { rRoll }, rTarget);
end

-- The dice of an effect have landed: shows the roll, then heals (HEALO) or stores the roll for the hit
-- it is part of (@DMG, INJ, @INJ).
function onEffectDiceRoll(_, rTarget, rRoll)
    local nTotal = tonumber(rRoll.nTotal) or 0;
    local bHeal = (rRoll.sEffectRoll == ActionDamage.EFFECTDICE_HEAL);

    local rMessage = ActionsManagerGURPS4e.createActionMessage(nil, rRoll);
    rMessage.sender = nil;
    if bHeal then
        rMessage.icon = "action_heal";
    end
    rMessage.text = string.format(Interface.getString(bHeal and "effectdice_message_heal" or "effectdice_message_hit"),
        rRoll.sEffect or "", rTarget and ActorManager.resolveDisplayName(rTarget) or "");
    ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);

    if bHeal then
        if rTarget and (nTotal > 0) then
            ActionDamage.applyHealing(rTarget, rRoll.sPool or "HP", nTotal, rRoll.sLabel);
        end
    elseif rRoll.sEffectRoll == ActionDamage.EFFECTDICE_HIT then
        ActionDamage.storeHitEffectDice(rRoll.sDamageNode or "", rRoll.sEffectKey or "", nTotal);
    end
end

-- Heals rActor by an ongoing effect (HEALO), whose part is tCompData. A number heals at once. Dice are
-- thrown, and the healing follows when they land. Nothing is rolled for a bearer with nothing to heal.
function performOngoingHealing(rActor, sPool, tCompData, sLabel)
    local nMod = tCompData.mod or 0;
    if #(tCompData.dice or {}) == 0 then
        if nMod > 0 then
            ActionDamage.applyHealing(rActor, sPool, nMod, sLabel);
        end
        return;
    end
    if ActionDamage.getCurrentInjury(rActor, sPool) <= 0 then
        return;
    end
    ActionDamage.throwEffectDice(rActor, tCompData, nMod, {
        sEffectRoll = ActionDamage.EFFECTDICE_HEAL,
        sPool = sPool,
        sLabel = sLabel,
    });
end

-- The dice of @DMG, INJ and @INJ effects that are on the table for a hit, by the hit's entry and the
-- effect part's key, with when they were thrown. A throw that has not landed after
-- EFFECTDICE_TIMEOUT seconds is given up, and its dice are thrown again when the hit is next worked out.
local _tPendingEffectDice = {};
local EFFECTDICE_TIMEOUT = 60;

local function getTime()
    return (os and os.time and os.time()) or 0;
end
local function isEffectDicePending(sPending)
    local nSince = _tPendingEffectDice[sPending];
    if not nSince then
        return false;
    end
    if (getTime() - nSince) > EFFECTDICE_TIMEOUT then
        _tPendingEffectDice[sPending] = nil;
        return false;
    end
    return true;
end
-- The roll kept for an effect part (sKey) under a hit's entry, or nil.
local function getStoredEffectDice(nodeDamage, sKey)
    for _, nodeRoll in ipairs(DB.getChildList(nodeDamage, "effectdice")) do
        if DB.getValue(nodeRoll, "key", "") == sKey then
            return DB.getValue(nodeRoll, "roll", 0);
        end
    end
    return nil;
end

-- Keeps the roll of an effect part's dice under the hit's entry (sDamagePath), unless the hit has gone
-- or already has a roll for the part. The key is written last: the damage window works the hit out
-- again when it changes.
function storeHitEffectDice(sDamagePath, sKey, nRoll)
    _tPendingEffectDice[sDamagePath .. "|" .. sKey] = nil;
    local nodeDamage = (sDamagePath ~= "") and DB.findNode(sDamagePath) or nil;
    if not nodeDamage or getStoredEffectDice(nodeDamage, sKey) then
        return;
    end
    local nodeRoll = DB.createChild(DB.createChild(nodeDamage, "effectdice"));
    DB.setValue(nodeRoll, "roll", "number", nRoll);
    DB.setValue(nodeRoll, "key", "string", sKey);
end

-- The total of the dice in @DMG, INJ or @INJ effects (tDiceComps, the parts that have dice) for one
-- hit. nodeDamage is the hit's entry in the CT damage window. Each effect
-- part is rolled once for a hit: its dice are thrown when the window first counts it, and the roll is
-- kept under the entry's "effectdice" when they land, so the injury stays the same when the window
-- recalculates or the hit location changes.
-- Also returns whether any of the dice are still on the table. Those count as 0 until they land.
function getEffectDiceTotal(nodeDamage, tDiceComps, rTarget)
    local nTotal, bPending = 0, false;
    if not nodeDamage then
        return nTotal, bPending;
    end
    local sDamagePath = DB.getPath(nodeDamage);
    for _, tComp in ipairs(tDiceComps or {}) do
        local sKey = ActionDamage.getEffectCompKey(tComp);
        local nRoll = getStoredEffectDice(nodeDamage, sKey);
        if nRoll then
            nTotal = nTotal + nRoll;
        else
            bPending = true;
            local sPending = sDamagePath .. "|" .. sKey;
            if not isEffectDicePending(sPending) then
                _tPendingEffectDice[sPending] = getTime();
                ActionDamage.throwEffectDice(rTarget, tComp, 0, {
                    sEffectRoll = ActionDamage.EFFECTDICE_HIT,
                    sDamageNode = sDamagePath,
                    sEffectKey = sKey,
                });
            end
        end
    end
    return nTotal, bPending;
end

-- nValue, the damage or the injury of a hit, changed by the effects in tAmounts (see
-- EffectManagerGURPS4e.getEffectAmounts). Their numbers and dice are added and the sum rounded, not
-- below 0. Their multipliers then multiply that, and the result is rounded, not below nMin (the least
-- that dividing leaves of damage or injury there is). Returns:
--   the new value;
--   what was added, or nil when no part that adds counted;
--   the multipliers as written ("x2.5"), or nil when there are none;
--   whether dice of these effects are still on the table (see getEffectDiceTotal).
-- nodeDamage and rTarget are as for getEffectDiceTotal.
function applyEffectAmounts(nodeDamage, rTarget, nValue, tAmounts, nMin)
    local nAdded, sMult, bPending = nil, nil, false;
    if not tAmounts then
        return nValue, nAdded, sMult, bPending;
    end

    local tDiceComps = {};
    for _, tComp in ipairs(tAmounts.tAdd) do
        if #(tComp.dice or {}) > 0 then
            table.insert(tDiceComps, tComp);
        end
    end
    if (#tDiceComps > 0) or (tAmounts.nAdd ~= 0) then
        local nDice = 0;
        if #tDiceComps > 0 then
            nDice, bPending = ActionDamage.getEffectDiceTotal(nodeDamage, tDiceComps, rTarget);
        end
        nAdded = EffectManagerGURPS4e.roundValue(nValue + tAmounts.nAdd + nDice, tAmounts.sAddRound) - nValue;
        nValue = math.max(0, nValue + nAdded);
        -- A fraction that rounds away ("+0.4") adds nothing.
        if (nAdded == 0) and (#tDiceComps == 0) then
            nAdded = nil;
        end
    end

    if #tAmounts.tMult > 0 then
        sMult = EffectManagerGURPS4e.getAmountsMultiplierText(tAmounts);
        if nValue > 0 then
            nValue = math.max(nMin or 0, EffectManagerGURPS4e.roundValue(nValue * tAmounts.nMult, tAmounts.sMultRound));
        end
    end
    return nValue, nAdded, sMult, bPending;
end

-- Current injury (HP) or fatigue (FP) of an actor.
function getCurrentInjury(rActor, sPool)
    if ActorManager.isPC(rActor) then
        local nodeChar = ActorManager.getCreatureNode(rActor);
        return DB.getValue(nodeChar, (sPool == "FP") and "attributes.fatigue" or "attributes.injury", 0);
    end
    local nodeCT = ActorManager.getCTNode(rActor);
    return DB.getValue(nodeCT, (sPool == "FP") and "fatigue" or "injury", 0);
end

-- Heals up to nHeal HP or FP, for ongoing effects (HEALO). Does nothing when unhurt.
function applyHealing(rActor, sPool, nHeal, sLabel)
    local nCurrent = ActionDamage.getCurrentInjury(rActor, sPool);
    local nApply = math.min(nHeal or 0, nCurrent);
    if nApply <= 0 then
        return;
    end
    ActionDamage.applyInjury(nil, rActor, sPool, -nApply, sLabel);
end

function performThrustRoll(draginfo, rActor, sDamage)
    ActionDamage.performRoll(draginfo, rActor, "Basic Thrust", "", sDamage);
end

function performSwingRoll(draginfo, rActor, sDamage)
    ActionDamage.performRoll(draginfo, rActor, "Basic Swing", "", sDamage);
end

-- Helper functions
function decodeDamageRoll(s)
    if type(s) ~= "string" then
        return nil, nil, nil;
    end

    local line = s:match("^(.-):%s*%[%s*[%+%-]?%d+%s*%]%s*$") or s;

    local core, damage = line:match("^(.-):%s*(.-)%s*$");
    if not core or not damage then return nil, nil, nil end

    local function matchDamageTag(text, prefix)
        return text:match(prefix .. "%[HALF%s+DAMAGE[%]%}]%s*(.*)$")
            or text:match(prefix .. "%[DAMAGE[%]%}]%s*(.*)$");
    end

    local name, afterDamage = core:match("^(.-)%s*,%s*(.*)$");
    if afterDamage then
        afterDamage = matchDamageTag(afterDamage, "^");
    end

    if not afterDamage then
        name = "";
        afterDamage = matchDamageTag(core, "^");
        if not afterDamage then return nil, nil, nil end
    end

    local mode = afterDamage:match("^%[.-%]%s*(.-)%s*$") or afterDamage:match("^(.-)%s*$") or "";

    return name, mode, damage;
end

-- Lookup tables for parseDamageString, built once from DataCommon on first use rather than on every call.
local _tDamageParseTables = nil;

local function trimDamageToken(str)
    return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function getDamageParseTables()
    if not _tDamageParseTables then
        local tTypeSet, tTypesSorted, tDivisorSet = {}, {}, {}
        for _, v in ipairs(DataCommon.aDamageTypeData) do
            local sType = trimDamageToken(v)
            tTypeSet[sType] = true
            table.insert(tTypesSorted, sType)
        end
        table.sort(tTypesSorted, function(a, b)
            if #a == #b then
                return a > b
            end
            return #a > #b
        end)
        for _, v in ipairs(DataCommon.aArmorDivisorData) do
            tDivisorSet[trimDamageToken(v)] = true
        end
        _tDamageParseTables = { tTypeSet, tTypesSorted, tDivisorSet }
    end
    return _tDamageParseTables[1], _tDamageParseTables[2], _tDamageParseTables[3]
end

local _tArmorDivisorNormalize = {
    ["(1/5)"] = "(0.2)",
    ["(0.2)"] = "(0.2)",
    ["(1/2)"] = "(0.5)",
    ["(0.5)"] = "(0.5)",
    ["(1)"] = "(1)",
    ["(2)"] = "(2)",
    ["(3)"] = "(3)",
    ["(5)"] = "(5)",
    ["(10)"] = "(10)",
    ["(100)"] = "(100)",
    ["(inf)"] = "(∞)",
    ["(inf.)"] = "(∞)",
    ["(∞)"] = "(∞)",
}

local _tArmorDivisorValue = {
    ["(1/5)"] = 0.2,
    ["(0.2)"] = 0.2,
    ["(1/2)"] = 0.5,
    ["(0.5)"] = 0.5,
    ["(1)"] = 1,
    ["(2)"] = 2,
    ["(3)"] = 3,
    ["(5)"] = 5,
    ["(10)"] = 10,
    ["(100)"] = 100,
    ["(inf)"] = 0,
    ["(inf.)"] = 0,
    ["(∞)"] = 0,
}

function parseDamageString(s)
    local function trim(str)
        return (str:gsub("^%s+", ""):gsub("%s+$", ""))
    end

    local function escapePattern(str)
        return str:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    end

    local tDamageTypeSet, tDamageTypesSorted, tArmorDivisorSet = getDamageParseTables()

    local function normalizeDamageInput(str)
        str = str or ""

        -- Normalize common pasted Unicode variants
        str = str:gsub("×", "x")
        str = str:gsub("–", "-")
        str = str:gsub("—", "-")
        str = str:gsub("−", "-")

        -- Normalize common separators to spaces
        str = str:gsub(",", " ")
        str = str:gsub("&", " ")
        str = str:gsub(";", " ")

        -- Remove characters not normally part of a standard damage string
        -- Keep: letters, digits, spaces, (), [], + - . / x X * and ∞
        str = str:gsub("[^%a%d%s%(%)%[%]%+%-%./xX%*∞]", "")

        -- Collapse whitespace
        str = trim(str:gsub("%s+", " "))

        return str
    end

    local function normalizeDamageExpressionNotation(str)
        str = str:gsub("(%d[dD])%s*%*%s*(%d+)", "%1x%2")
        str = str:gsub("([%a]+)%s*%*%s*(%d+)", "%1x%2")
        str = str:gsub("(%b())%s*%*%s*(%d+)", "%1x%2")

        str = str:gsub("(%d[dD])%s*[xX]%s*(%d+)", "%1x%2")
        str = str:gsub("([%a]+)%s*[xX]%s*(%d+)", "%1x%2")
        str = str:gsub("(%b())%s*[xX]%s*(%d+)", "%1x%2")

        return str
    end

    local function extractFragmentation(str)
        local fragToken = str:match("%b[]")
        if not fragToken then
            return str, ""
        end

        local fragInner = trim(fragToken:sub(2, -2))
        str = trim(str:gsub(escapePattern(fragToken), "", 1))

        return str, fragInner
    end

    local function extractArmorDivisor(str)
        local matches = {}
        local i = 1

        while i <= #str do
            local startPos, endPos = str:find("%b()", i)
            if not startPos then
                break
            end

            local token = str:sub(startPos, endPos)

            if tArmorDivisorSet[token] then
                table.insert(matches, {
                    token = token,
                    startPos = startPos,
                    endPos = endPos,
                    display = _tArmorDivisorNormalize[token],
                    value = _tArmorDivisorValue[token],
                })
            end

            i = endPos + 1
        end

        if #matches == 0 then
            return str, nil, nil
        end

        local match = matches[#matches]
        str = trim(str:sub(1, match.startPos - 1) .. " " .. str:sub(match.endPos + 1))

        return str, match.value, match.display
    end

    local function extractDamageAndTypes(str)
        local damageParts = {}
        local damageTypes = {}
        local foundTypeSection = false

        for token in str:gmatch("%S+") do
            local prefix, compactType = nil, nil

            -- Check compact token like "2dpi++"
            if not tDamageTypeSet[token] then
                for _, dtype in ipairs(tDamageTypesSorted) do
                    if #token > #dtype and token:sub(-#dtype) == dtype then
                        local p = token:sub(1, #token - #dtype)
                        if p ~= "" then
                            prefix, compactType = p, dtype
                            break
                        end
                    end
                end
            end

            if not foundTypeSection then
                if tDamageTypeSet[token] then
                    table.insert(damageTypes, token)
                    foundTypeSection = true

                elseif compactType then
                    table.insert(damageParts, prefix)
                    table.insert(damageTypes, compactType)
                    foundTypeSection = true

                else
                    table.insert(damageParts, token)
                end
            else
                -- Once type section has started, only keep recognized damage types
                if tDamageTypeSet[token] then
                    table.insert(damageTypes, token)
                elseif compactType then
                    table.insert(damageTypes, compactType)
                end
                -- else discard unknown trailing tokens like "linked"
            end
        end

        return table.concat(damageParts, " "), table.concat(damageTypes, " ")
    end

    local function normalizeDamageSpacing(damage)
        damage = trim(damage)

        damage = damage:gsub("(%b())%s+x(%d+)", "%1x%2")
        damage = damage:gsub("([%a%d%+%-]+)%s+x(%d+)", "%1x%2")

        local prefix, mult = damage:match("^(.-)x(%d+)$")
        if prefix and mult then
            prefix = trim(prefix)

            local isAlreadyParenthesized = prefix:match("^%b()$") ~= nil
            local isCompound = prefix:find("[%+%-]") ~= nil

            if isCompound and not isAlreadyParenthesized then
                damage = "(" .. prefix .. ")x" .. mult
            end
        end

        return damage
    end

    if not s or s:match("^%s*$") then
        return "", {
            sDamage = "",
            nDivisor = nil,
            sFragmentation = "",
            sDamageType = ""
        }
    end

    -- One damage roll: damage after a comma ("2d cut, 1d cr") is a roll of its own (see splitDamageParts).
    s = s:match("^([^,]*)") or s
    s = normalizeDamageInput(s)
    s = normalizeDamageExpressionNotation(s)

    local fragmentation, divisorDisplay, divisorValue

    s, fragmentation = extractFragmentation(s)
    s, divisorValue, divisorDisplay = extractArmorDivisor(s)

    local damage, damageType = extractDamageAndTypes(s)
    damage = normalizeDamageSpacing(trim(damage))

    local sResult = damage

    if divisorDisplay and divisorDisplay ~= "(1)" then
        sResult = sResult .. divisorDisplay
    end

    if fragmentation ~= "" then
        sResult = sResult .. " [" .. fragmentation .. "]"
    end

    if damageType ~= "" then
        sResult = sResult .. " " .. damageType
    end

    sResult = trim(sResult)

    return sResult, {
        sDamage = damage,
        nDivisor = divisorValue,
        sFragmentation = fragmentation,
        sDamageType = damageType
    }
end

function getWoundModifier( sDamageType, sHitLocation, sInjuryTolerance, options )
    options = options or {}
    
    local noBrain = options.noBrain == true
    local noHead = options.noHead == true
    local noEyes = options.noEyes == true
    local noNeck = options.noNeck == true
    local noVitals = options.noVitals == true

    if noBrain and sHitLocation == "Skull" then
        sHitLocation = "Other"
    elseif noBrain and sHitLocation == "Eye" then
        sHitLocation = "Face";
    end

    if noHead and (sHitLocation == "Skull" or sHitLocation == "Face") then
        sHitLocation = "Other"
    end

    if noEyes and sHitLocation == "Eye" then
        sHitLocation = "Other"
    end

    if noNeck and sHitLocation == "Neck" then
        sHitLocation = "Other"
    end

    if noVitals and sHitLocation == "Vitals" then
        sHitLocation = "Other"
    end

    local dtTable = DataCommon.aWoundsData[sDamageType]
    if not dtTable then
        return 1
    end

    local hlTable = dtTable[sHitLocation] or dtTable["Other"] or dtTable["All"]
    if not hlTable then
        return 1
    end

    return hlTable[sInjuryTolerance] or 1
end

function applyHardened(nDivisor, sHardened)
	local nHardened = tonumber(sHardened) or 0

	-- Fractional divisors are unaffected by Hardened
	if nDivisor > 0 and nDivisor < 1 then
		return nDivisor
	end

	for _ = 1, nHardened do
		if nDivisor == 0 then
			nDivisor = 100
		elseif nDivisor == 100 then
			nDivisor = 10
		elseif nDivisor == 10 then
			nDivisor = 5
		elseif nDivisor == 5 then
			nDivisor = 3
		elseif nDivisor == 3 then
			nDivisor = 2
		elseif nDivisor == 2 then
			nDivisor = 1
		else
			break
		end
	end

	return nDivisor
end
