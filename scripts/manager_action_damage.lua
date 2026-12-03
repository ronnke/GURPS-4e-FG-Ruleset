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
    ActionDamage.applyDamageEffects(rSource, rTarget, rRoll);
    return true;
end

-- DMG effects on the attacker: their dice and modifier join the roll's dice and are part of the damage,
-- so half damage halves them too. Effects can filter on the weapon, mode, melee or ranged, and damage types.
-- Fixed damage (no dice) takes no DMG effects. nDamageEffectMod records how much of nDamageMod came from
-- DMG effects, as "DMG: half-up" halves the damage before they are added (see getHalvedDamageTotal).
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

    -- "DMG: half-up", "half-down" or "half" halves the damage after the roll (see getHalvedDamageTotal).
    rRoll.sHalving = ActionsManagerGURPS4e.getRollHalving(rSource, rTarget, { EffectManagerGURPS4e.TAG_DAMAGE }, tDescriptors);
    if rRoll.sHalving and bFormula then
        -- Half damage written into the formula is taken out and applied after the roll, as it is for
        -- separate dice: (damage)/2 first, then the effect's halving (see getHalvedDamageTotal).
        local sHalfInner = rRoll.aDice.expr:match("^%((.*)%)/2$");
        if sHalfInner then
            rRoll.aDice.expr = sHalfInner;
            rRoll.bHalfDamage = true;
        end
    end

    local tDice, nMod, nCount = EffectManagerGURPS4e.getEffectDiceModifier(rSource, EffectManagerGURPS4e.TAG_DAMAGE, tDescriptors, rTarget);
    if nCount <= 0 then
        return;
    end

    if not bFormula then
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
        rRoll.nDamageEffectMod = (tonumber(rRoll.nDamageEffectMod) or 0) + nMod;
    elseif (#tDice > 0) or (nMod ~= 0) then
        local nFormulaMod = nMod;
        if rRoll.sHalving then
            -- Halved damage: the bonus stays out of the formula, and is added after the halving.
            rRoll.nMod = (rRoll.nMod or 0) + nMod;
            rRoll.nDamageMod = (tonumber(rRoll.nDamageMod) or 0) + nMod;
            rRoll.nDamageEffectMod = (tonumber(rRoll.nDamageEffectMod) or 0) + nMod;
            nFormulaMod = 0;
        end
        local sBonus = ManagerGURPS4e.normalizeGURPSDice(StringManager.convertDiceToString(tDice, nFormulaMod, true));
        if sBonus ~= "" and not sBonus:match("^[%+%-]") then
            sBonus = "+" .. sBonus;
        end
        local sInner = rRoll.aDice.expr:match("^%((.*)%)/2$");
        if sInner then
            rRoll.aDice.expr = "(" .. sInner .. sBonus .. ")/2";
        else
            rRoll.aDice.expr = rRoll.aDice.expr .. sBonus;
        end
    end
    if rRoll.nEffectMod then
        ActionCore.applyModRollEffect(rRoll, tDice, nMod, nCount);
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
-- nMod, and nDamageMod records how much of nMod is part of the damage (for halving and the chat text).
-- Returns false, changing nothing, for damage that must stay a formula ("3dx2").
function addSimpleDamageDice(rRoll, sExpr)
    local nCount, nSides, nMod = ManagerGURPS4e.parseSimpleDice(sExpr);
    if not nCount then
        return false;
    end
    local tDice = {};
    for _ = 1, nCount do
        table.insert(tDice, "d" .. nSides);
    end
    rRoll.aDice = {};
    DiceRollManager.addRollDamageDice(nil, rRoll, tDice, ActionDamage.getDiceSkinData(rRoll));
    rRoll.nMod = (rRoll.nMod or 0) + nMod;
    rRoll.nDamageMod = nMod;
    return true;
end

-- A damage roll that is halved after the roll, worked out from the roll's total.
--   * Half damage (rRoll.bHalfDamage, the half damage button, past 1/2D) comes first: (damage)/2, rounding
--     down, as the formula "(dice+mod)/2" does. The damage is the dice, the weapon's own adds ("2d+1") and
--     the dice and bonuses of DMG effects. "DMG: half-up", "half-down" or "half" (rRoll.sHalving) then
--     halves that result.
--   * With no half damage, "DMG: half-up", "half-down" or "half" halves the damage itself: the dice, with
--     any DMG effect dice, and the weapon's own adds. Bonuses from DMG effects are added after.
--   * Modifiers from the modifier box are not part of the damage and are added last, in full.
-- Returns the steps: nInside is the part of the roll's modifier that is in the damage halved, nBase that
-- damage, nHalf what half damage leaves of it, nHalved what the effect's halving leaves of that, and
-- nTotal the roll's new total.
function getHalvedDamage(rRoll)
    local nMod = tonumber(rRoll.nMod) or 0;
    local nDamageMod = tonumber(rRoll.nDamageMod) or 0;
    local nEffectMod = tonumber(rRoll.nDamageEffectMod) or 0;
    local tHalved = {
        bHalfDamage = rRoll.bHalfDamage and true or false,
        sHalving = ((rRoll.sHalving or "") ~= "") and rRoll.sHalving or nil,
    };
    tHalved.nInside = tHalved.bHalfDamage and nDamageMod or (nDamageMod - nEffectMod);
    tHalved.nBase = (tonumber(rRoll.nTotal) or 0) - nMod + tHalved.nInside;
    tHalved.nHalf = tHalved.bHalfDamage and math.floor(tHalved.nBase / 2) or tHalved.nBase;
    tHalved.nHalved = tHalved.sHalving and ActionsManagerGURPS4e.halveValue(tHalved.nHalf, tHalved.sHalving) or tHalved.nHalf;
    tHalved.nTotal = tHalved.nHalved + (nMod - tHalved.nInside);
    return tHalved;
end
function getHalvedDamageTotal(rRoll)
    return ActionDamage.getHalvedDamage(rRoll).nTotal;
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

-- Shows a halved damage roll in its chat message. tHalved is the roll's getHalvedDamage.
-- The message's result is the halved total, and its formula line shows how the roll got there:
--   half damage                      (6d6*3+18)/2
--   a halving effect                 (6d6*3+18)-(46)       the damage, less what the halving took off
--   half damage and a halving effect ((6d6*3+18)/2)-(20)
-- Fantasy Grounds writes the line from the dice's formula and works the result out from it, so the
-- formula is rewritten on a copy of the dice. Whether a rewritten formula is worked out again is checked
-- first: if it isn't, the dice are left as rolled. Either way the
-- message's modifier is set to what takes the dice to the halved total, so the result is right, and the
-- modifier box and DMG bonuses added after the halving follow the formula as a modifier.
function showHalvedTotal(rMessage, rRoll, tHalved)
    rMessage.text = rMessage.text .. string.format("\n[HALVED TO %d]", tHalved.nTotal);

    local tDice = UtilityManager.copyDeep(rRoll.aDice);
    local sRolled = tDice.expr;
    local nRolled = Utility.getDiceTotal(tDice);
    local sBase = ActionDamage.getDiceLabel(tDice);
    if tHalved.nInside ~= 0 then
        sBase = sBase .. string.format("%+d", tHalved.nInside);
    end

    -- The check: a formula that comes to 1 less than the dice as rolled.
    tDice.expr = string.format("(%s)-(%d)", sBase, tHalved.nInside + 1);
    if (sBase ~= "") and (Utility.getDiceTotal(tDice) == nRolled - 1) then
        local sFormula = string.format("(%s)", sBase);
        local nFrom = tHalved.nBase;
        if tHalved.bHalfDamage then
            sFormula = sFormula .. "/2";
            if tHalved.sHalving then
                -- What Fantasy Grounds makes of the half, so that what is taken off it leaves the result.
                tDice.expr = sFormula;
                nFrom = Utility.getDiceTotal(tDice);
                sFormula = string.format("(%s)", sFormula);
            end
        end
        if tHalved.sHalving then
            sFormula = string.format("%s-(%s)", sFormula, tostring(nFrom - tHalved.nHalved));
        end
        tDice.expr = sFormula;
    else
        tDice.expr = sRolled;
    end

    rMessage.dice = tDice;
    rMessage.diemodifier = tHalved.nTotal - Utility.getDiceTotal(tDice);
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

    -- Half damage past 1/2D, and DMG effects with half-up, half-down or half.
    local tHalved = nil;
    if rRoll.bHalfDamage or ((rRoll.sHalving or "") ~= "") then
        tHalved = ActionDamage.getHalvedDamage(rRoll);
        rRoll.nTotal = tHalved.nTotal;
        rRoll.bHalfDamage = nil;
        rRoll.sHalving = nil;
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
        if tHalved then
            ActionDamage.showHalvedTotal(rMessage, rRoll, tHalved);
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
            if tHalved then
                ActionDamage.showHalvedTotal(rMessage, rRoll, tHalved);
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

    if ActionDamage.addSimpleDamageDice(rRoll, sBase) then
        -- Separate dice with the damage type's skin; half damage is halved after the roll (onRoll).
        if bHalfDamage then
            rRoll.bHalfDamage = true;
        end
    elseif sBase:match("%d[dD]") or sBase:match("^[dD]") then
        -- Other dice ("3dx2") stay a formula, with no skin.
        local sExpr = bHalfDamage and ("(" .. sBase .. ")/2") or sBase;
        rRoll.aDice = { expr = ManagerGURPS4e.normalizeGURPSDice(sExpr) };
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
-- CT damage list like any hit. sLabel names the source in chat.
function performOngoingRoll(rActor, sDamage, sLabel)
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
    };
    if not ActionDamage.addSimpleDamageDice(rRoll, sExpr) then
        if sExpr:lower():match("d") then
            rRoll.aDice = { expr = ManagerGURPS4e.normalizeGURPSDice(sExpr) };
        else
            rRoll.nMod = tonumber((sExpr:gsub("%s+", ""))) or 0;
        end
    end

    ActionsManager.actionDirect(nil, "damage", { rRoll }, rActor);
end

-- Effects on rTarget that change damage taken, for the CT damage window. DR adds to DR, VULN multiplies
-- injury and DMGRED divides it (the highest of each counts), IMMUNE stops injury. Effects can filter on
-- the hit location, the damage types and what made the hit (tHit); rSource is the attacker, for IFT:
-- and targeted effects.
-- nDamage is added to the damage of the hit, before DR: the numbers of @DMG effects on the target.
-- nInjury is added to the injury itself: the numbers of INJ effects on the attacker plus @INJ effects on
-- the target. The parts of these that have dice are listed in tDamageDice and tInjuryDice (see
-- getEffectDiceTotal).
-- These checks run each time the window recalculates, so they don't use up effects.
function getDamageTakenEffects(rTarget, rSource, sDamageType, sHitLocation, tHit)
    local tResult = { nDR = 0, nVuln = 1, nReduce = 1, nDamage = 0, tDamageDice = {}, nInjury = 0, tInjuryDice = {}, bImmune = false, tNotes = {} };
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

    -- The numbers of a tag's effects add up in tResult[sNumber], and their parts with dice are listed in
    -- tResult[sDice]. The window recalculates, so dice are not rolled here: the window rolls each part
    -- once for a hit.
    local function addEffectComps(rActor, sTag, rOther, sNumber, sDice)
        for _, tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, sTag, tDescriptors, rOther, tExtra)) do
            tResult[sNumber] = tResult[sNumber] + (tComp.mod or 0);
            if #(tComp.dice or {}) > 0 then
                table.insert(tResult[sDice], tComp);
            end
        end
    end
    -- The highest number above 1 among the target's sTag effects goes in tResult[sNumber], with a note.
    local function setHighestEffect(sTag, sNumber, sNoteFormat)
        for _, tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rTarget, sTag, tDescriptors, rSource, tExtra)) do
            tResult[sNumber] = math.max(tResult[sNumber], tComp.mod or 1);
        end
        if tResult[sNumber] > 1 then
            table.insert(tResult.tNotes, string.format(sNoteFormat, tResult[sNumber]));
        end
    end

    -- @DMG counts for a target that is immune too, as knockback is worked out from the damage.
    addEffectComps(rTarget, EffectManagerGURPS4e.TAG_DAMAGE_AGAINST, rSource, "nDamage", "tDamageDice");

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

    setHighestEffect(EffectManagerGURPS4e.TAG_VULN, "nVuln", "Vulnerable x%s (effect)");
    setHighestEffect(EffectManagerGURPS4e.TAG_DMGRED, "nReduce", "Damage Reduction /%s (effect)");

    if rSource then
        addEffectComps(rSource, EffectManagerGURPS4e.TAG_INJURY, rTarget, "nInjury", "tInjuryDice");
    end
    addEffectComps(rTarget, EffectManagerGURPS4e.TAG_INJURY_AGAINST, rSource, "nInjury", "tInjuryDice");

    return tResult;
end

-- The total of the dice in @DMG, INJ or @INJ effects (tDamageDice or tInjuryDice from
-- getDamageTakenEffects) for one hit. nodeDamage is the hit's entry in the CT damage window. Each effect
-- part is rolled once for a hit, when the window first counts it, and the roll is kept under the entry's
-- "effectdice", so the injury stays the same when the window recalculates or the hit location changes.
-- The GM is told each roll.
function getEffectDiceTotal(nodeDamage, tDiceComps, rTarget)
    local nTotal = 0;
    if not nodeDamage then
        return nTotal;
    end
    for _, tComp in ipairs(tDiceComps or {}) do
        local sKey = string.format("%s|%d|%s", tComp.node and DB.getPath(tComp.node) or "", tComp.kComp or 0, tComp.original or "");
        local nRoll = nil;
        for _, nodeRoll in ipairs(DB.getChildList(nodeDamage, "effectdice")) do
            if DB.getValue(nodeRoll, "key", "") == sKey then
                nRoll = DB.getValue(nodeRoll, "roll", 0);
                break;
            end
        end
        if not nRoll then
            nRoll = DiceManager.evalDice(tComp.dice, 0);
            local nodeRoll = DB.createChild(DB.createChild(nodeDamage, "effectdice"));
            DB.setValue(nodeRoll, "key", "string", sKey);
            DB.setValue(nodeRoll, "roll", "number", nRoll);
            ChatManager.SystemMessage(string.format(Interface.getString("damage_message_effectdice"),
                tComp.original or "", nRoll, ActorManager.resolveDisplayName(rTarget)));
        end
        nTotal = nTotal + nRoll;
    end
    return nTotal;
end

-- nValue, the damage or the injury of a hit, with the number (nNumber) and dice (tDiceComps) of the
-- effects that change it added: a whole number, not below 0. Also returns what was added, or nil when
-- no effect counted. nodeDamage and rTarget are as for getEffectDiceTotal.
function addEffectAmount(nodeDamage, rTarget, nValue, nNumber, tDiceComps)
    local nAdded = nNumber or 0;
    if #(tDiceComps or {}) > 0 then
        nAdded = nAdded + ActionDamage.getEffectDiceTotal(nodeDamage, tDiceComps, rTarget);
    elseif nAdded == 0 then
        return nValue, nil;
    end
    return math.max(0, math.floor(nValue + nAdded)), nAdded;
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
