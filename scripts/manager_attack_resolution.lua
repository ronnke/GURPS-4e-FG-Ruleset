--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- One host-only context per defender. A chat result can be dropped on more
-- than one combatant, so the result key alone cannot identify a response.
local _tPending = {};

function isPCEnabled()
	local sScope = OptionsManager.getOption("AUTOATTACKRES");
	return sScope == "all" or sScope == "pc";
end

-- The attacker determines scope, regardless of who rolls the defense.
function isEnabled(rAttacker)
	local sScope = OptionsManager.getOption("AUTOATTACKRES");
	if sScope == "pc" then
		return not rAttacker or ActorManager.isPC(rAttacker);
	elseif sScope == "npc" then
		return not rAttacker or ActorManager.isRecordType(rAttacker, "npc");
	end
	return sScope == "all";
end

-- Chat and damage prompts must both respect the original privacy decision
-- and CoreRPG's current visibility and result sharing settings.
function isPublic(rAttacker, rDefender, bSecret)
	return not bSecret and ActorManager.isVisible(rAttacker)
		and ActionsManager.getShowResultToPlayer(rAttacker, rDefender);
end

function onTabletopInit()
	if Session.IsHost then
		OptionsManager.registerCallback("AUTOATTACKRES", function()
			-- Keep eligible attacks in flight and leave all CT rows usable manually.
			for sPending,tContext in pairs(_tPending) do
				local rAttacker = ActorManager.resolveActor(tContext.sAttacker);
				if not rAttacker or not AttackResolutionManager.isEnabled(rAttacker) then
					_tPending[sPending] = nil;
				end
			end
		end);
	end
end

local function publish(tContext, sOutcome, nRemaining)
	tContext.sOutcome = sOutcome;
	tContext.nRemainingHits = nRemaining;
	GameManager.callEventFunctions("onGurpsAttackResolved", tContext);
end

-- The queue has validated the target and captured visibility for this attack.
-- Resolve the actors again only when the defense comes back.
function begin(tAttack, rAttacker, sDefender, bPrivate, nodePending)
	if not Session.IsHost or not AttackResolutionManager.isEnabled(rAttacker) then
		return;
	end
	local tCheck = ActionsManagerGURPS4e.getRollResult(tAttack.nTotal, tAttack.nTarget);
	local tContext = {
		sUse = nodePending and DB.getName(nodePending) or tAttack.sResult,
		sResult = tAttack.sResult, sType = tAttack.sType,
		sAttacker = tAttack.sAttacker, sDefender = sDefender,
		sWeapon = tAttack.sWeapon, sMode = tAttack.sMode, sModePath = tAttack.sModePath,
		tAttack = tCheck, sOutcome = "pending",
		nPotentialHits = tCheck.bSuccess and math.max(1, math.floor(tAttack.nRapidFireHits or 0)) or 0,
		bSecret = bPrivate or false,
	};
	if nodePending then
		_tPending[DB.getPath(nodePending)] = tContext;
	elseif not tCheck.bSuccess then
		publish(tContext, "miss", 0);
	elseif tCheck.bCriticalSuccess then
		publish(tContext, "criticalhit", 1);
	end
end

function onCombatantDeleted(sPath)
	local tKeys = RequestManager.matchingKeys(_tPending, function(t)
		return t.sAttacker == sPath or t.sDefender == sPath;
	end);
	for _,sPending in ipairs(tKeys) do
		AttackResolutionManager.finish(sPending);
	end
end

local function resolveBurstDefense(tContext)
	local bCriticalAttack = tContext.tAttack.bCriticalSuccess;
	-- Apply the B375 Dodge calculation to every accepted active defense.
	-- A critical defense avoids every defendable hit. The first critical hit stands.
	local nMinimum = bCriticalAttack and 1 or 0;
	local nRemaining = nMinimum;
	if not tContext.tDefense.bCriticalSuccess then
		nRemaining = math.max(nMinimum, tContext.nPotentialHits - 1 - tContext.tDefense.nMOS);
	end
	local sOutcome = bCriticalAttack and "criticalhit" or (nRemaining == 0 and "defended" or "hit");
	publish(tContext, sOutcome, nRemaining);
end

local function publishUndefendedHits(tContext)
	publish(tContext, tContext.tAttack.bCriticalSuccess and "criticalhit" or "hit", tContext.nPotentialHits);
end

-- Consume before notifying listeners. A cancelled or disabled attempt that
-- leaves the defense available must never reach this function.
function finish(sPending, rRoll, bAnswered)
	local tContext = RequestManager.take(_tPending, sPending);
	if not tContext or not AttackResolutionManager.isEnabled() then
		return;
	end
	if not bAnswered then
		publish(tContext, "cancelled");
		return;
	end
	local rAttacker = ActorManager.resolveActor(tContext.sAttacker);
	local rDefender = ActorManager.resolveActor(tContext.sDefender);
	if rAttacker and not AttackResolutionManager.isEnabled(rAttacker) then
		return;
	end
	if not rAttacker or not rDefender or ActorManager.getCTNodeName(rDefender) ~= tContext.sDefender then
		publish(tContext, "cancelled");
		return;
	end
	tContext.bSecret = ActionsManagerGURPS4e.isInjuryResultPrivate(rAttacker, rDefender,
		tContext.bSecret or (rRoll and ActionsManagerGURPS4e.isPrivateCombatRoll(rRoll))) or false;
	if rRoll and rRoll.bUndefended then
		tContext.bUndefended = true;
		publishUndefendedHits(tContext);
		return;
	end
	-- A sheet acknowledgement alone proves neither success nor failure.
	if not rRoll or not rRoll.nTotal or not StringManager.contains(ActorManagerGURPS4e.CT_DEFENSES, rRoll.sType) then
		publish(tContext, "unreported");
		return;
	end
	local nTotal, nTarget = ActionsManagerGURPS4e.getCheckValues(rRoll);
	if nTotal < 3 or nTotal > 18 or nTotal % 1 ~= 0 then
		publish(tContext, "unreported");
		return;
	end
	tContext.sDefense = rRoll.sType;
	tContext.tDefense = ActionsManagerGURPS4e.getRollResult(nTotal, nTarget, true);
	if not tContext.tDefense.bSuccess then
		publishUndefendedHits(tContext);
	elseif tContext.nPotentialHits == 1 then
		publish(tContext, "defended", 0);
	else
		resolveBurstDefense(tContext);
	end
end
