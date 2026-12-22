--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local IGNORE_DR = "(∞)";

--
-- Ongoing damage, fatigue and healing
--

function applyOngoingEffects(rActor)
	if not Session.IsHost then
		return;
	end
	EffectManager.applyTurnChangeEffect(rActor, EffectManagerGURPS4e.TAG_DAMAGE_ONGOING, EffectManagerGURPS4e.applyOngoingDamage);
	EffectManager.applyTurnChangeEffect(rActor, EffectManagerGURPS4e.TAG_FATIGUE_ONGOING, EffectManagerGURPS4e.applyOngoingFatigue);
	EffectManager.applyTurnChangeEffect(rActor, EffectManagerGURPS4e.TAG_HEAL_ONGOING, EffectManagerGURPS4e.applyOngoingHealing);
end

local function getOngoingText(tCompData)
	local sText = StringManager.trim((tCompData.original or ""):match("^@?%w+:%s*(.*)$") or "");
	local sName = EffectManager.parseEffect(EffectVarManager.getEffectVarFromNode(tCompData.node, "sName", ""))[1] or "";
	return sText, sName;
end

function isEffectCompSecret(tCompData)
	local nodeEffect = tCompData and tCompData.node;
	if not nodeEffect then
		return false;
	end
	return EffectManager.isGMEffect(DB.getChild(nodeEffect, "..."), nodeEffect);
end

function applyOngoingDamage(rActor, tCompData)
	local sDamage, sName = getOngoingText(tCompData);
	if sDamage ~= "" then
		ActionDamage.performOngoingRoll(rActor, sDamage, sName, EffectManagerGURPS4e.isEffectCompSecret(tCompData));
	end
end

function applyOngoingFatigue(rActor, tCompData)
	local sDamage, sName = getOngoingText(tCompData);
	if sDamage == "" then
		return;
	end
	if not sDamage:lower():match("%f[%w]fat%f[%W]") then
		sDamage = sDamage .. " fat";
	end
	local _, tDamage = DamageManager.parseDamageString(sDamage);
	local bIgnoreDR = not tDamage.nDivisor;
	if bIgnoreDR then
		sDamage = sDamage .. " " .. IGNORE_DR;
	end
	ActionDamage.performOngoingRoll(rActor, sDamage, sName, EffectManagerGURPS4e.isEffectCompSecret(tCompData), bIgnoreDR);
end

function applyOngoingHealing(rActor, tCompData)
	local sPool = "HP";
	for _,s in ipairs(tCompData.remainder or {}) do
		local sLower = s:lower();
		if (sLower == "fp") or (sLower == "fat") then
			sPool = "FP";
		end
	end
	local _, sName = getOngoingText(tCompData);
	InjuryManager.performOngoingHealing(rActor, sPool, tCompData, sName);
end

--
-- Fatigue cost
--

function applyFatigueCost(rActor, nodeEffect)
	for _,tCompData in ipairs(EffectQueryManager.getActiveEffectCompsData(rActor, nodeEffect)) do
		if (tCompData.type == EffectManagerGURPS4e.TAG_FATIGUE_COST) and (tCompData.mod > 0) then
			local _, sName = getOngoingText(tCompData);
			InjuryManager.applyInjury(nil, rActor, "FP", tCompData.mod, sName, nil, EffectManagerGURPS4e.isEffectCompSecret(tCompData));
		end
	end
end

--
-- Effect dice
--
local EFFECTDICE_TIMEOUT = 60;
local _tPendingEffectDice = {};

function getEffectCompKey(tComp)
	return string.format("%s|%d|%s", tComp.node and DB.getPath(tComp.node) or "", tComp.kComp or 0, tComp.original or "");
end

function throwEffectDice(rTarget, tCompData, nMod, tRoll)
	local rRoll = {
		sType = "effectdice",
		sDesc = "[EFFECT]",
		aDice = {},
		nMod = nMod or 0,
		sEffect = tCompData.original or "",
	};
	for k,v in pairs(tRoll or {}) do
		rRoll[k] = v;
	end
	rRoll.bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(nil, rTarget,
		rRoll.bPrivateResult or EffectManagerGURPS4e.isEffectCompSecret(tCompData));
	rRoll.bSecret = rRoll.bPrivateResult or rRoll.bSecret;
	DiceRollManager.addRollEffectDice(nil, rRoll, tCompData.dice, {});
	ActionsManager.actionDirect(nil, "effectdice", { rRoll }, rTarget);
end

local function outputEffectDiceMessage(rTarget, rRoll, bHeal, bPrivateResult)
	local rMessage = ActionsManagerGURPS4e.createActionMessage(nil, rRoll);
	rMessage.sender = nil;
	if bPrivateResult then
		rMessage.secret = true;
	end
	if bHeal then
		rMessage.icon = "action_heal";
	end
	rMessage.text = string.format(Interface.getString(bHeal and "effectdice_message_heal" or "effectdice_message_hit"),
		rRoll.sEffect or "", rTarget and ActorManager.resolveDisplayName(rTarget) or "");
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function onEffectDiceRoll(_, rTarget, rRoll)
	local nTotal = tonumber(rRoll.nTotal) or 0;
	local bHeal = (rRoll.sEffectRoll == EffectManagerGURPS4e.EFFECTDICE_HEAL);
	local bPrivateResult = ActionsManagerGURPS4e.isInjuryResultPrivate(nil, rTarget, rRoll.bPrivateResult);
	RollPresentationManager.present("effect dice", outputEffectDiceMessage, rTarget, rRoll, bHeal, bPrivateResult);

	if bHeal then
		if rTarget and (nTotal > 0) then
			InjuryManager.applyHealing(rTarget, rRoll.sPool or "HP", nTotal, rRoll.sLabel, bPrivateResult);
		end
	elseif rRoll.sEffectRoll == EffectManagerGURPS4e.EFFECTDICE_HIT then
		EffectManagerGURPS4e.storeHitEffectDice(rRoll.sDamageNode or "", rRoll.sEffectKey or "", nTotal);
	end
end

local function isEffectDicePending(sPending)
	local nSince = _tPendingEffectDice[sPending];
	if not nSince then
		return false;
	end
	if (os.time() - nSince) > EFFECTDICE_TIMEOUT then
		_tPendingEffectDice[sPending] = nil;
		return false;
	end
	return true;
end

local function getStoredEffectDice(nodeDamage, sKey)
	for _,nodeRoll in ipairs(DB.getChildList(nodeDamage, "effectdice")) do
		if DB.getValue(nodeRoll, "key", "") == sKey then
			return DB.getValue(nodeRoll, "roll", 0);
		end
	end
	return nil;
end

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

function getHitEffectDiceTotal(nodeDamage, tDiceComps)
	if not nodeDamage then
		return 0;
	end
	local nTotal = 0;
	local tMissing;
	for _,tComp in ipairs(tDiceComps or {}) do
		local sKey = EffectManagerGURPS4e.getEffectCompKey(tComp);
		local nRoll = getStoredEffectDice(nodeDamage, sKey);
		if nRoll then
			nTotal = nTotal + nRoll;
		else
			tMissing = tMissing or {};
			table.insert(tMissing, tComp);
		end
	end
	return nTotal, tMissing;
end

function requestHitEffectDice(nodeDamage, rTarget, tMissing)
	if not nodeDamage or not tMissing then
		return;
	end
	local sDamagePath = DB.getPath(nodeDamage);
	local bPrivateResult = InjuryManager.isDamageEntryPrivate(nodeDamage, rTarget);
	local tPools = InjuryManager.getInjuryPools(DB.getValue(nodeDamage, "damagetype", ""));
	local bPrivateDice = bPrivateResult or ((tPools.HP or tPools.FP) and ActionsManagerGURPS4e.hideInjuryDetails(rTarget));
	for _,tComp in ipairs(tMissing) do
		local sKey = EffectManagerGURPS4e.getEffectCompKey(tComp);
		local sPending = sDamagePath .. "|" .. sKey;
		if not isEffectDicePending(sPending) and not getStoredEffectDice(nodeDamage, sKey) then
			_tPendingEffectDice[sPending] = os.time();
			EffectManagerGURPS4e.throwEffectDice(rTarget, tComp, 0, {
				sEffectRoll = EffectManagerGURPS4e.EFFECTDICE_HIT,
				sDamageNode = sDamagePath,
				sEffectKey = sKey,
				bPrivateResult = bPrivateDice,
			});
		end
	end
end
