--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	if Session.IsHost then
		GameManager.addEventFunction("onGurpsAttackResolved", AttackResultChat.onResolved);
	end
end

function getCheckSummary(tCheck, bAlwaysShowMargin)
	local sResult = tCheck.bSuccess and "success" or "failure";
	if tCheck.bCriticalSuccess or tCheck.bCriticalFailure then
		sResult = "critical_" .. sResult;
	end
	local sText = Interface.getString("attack_result_" .. sResult);
	-- The ruleset assigns a zero margin when an automatic result overrides the score.
	if bAlwaysShowMargin or tCheck.bSuccess == (tCheck.nTotal <= tCheck.nTarget) then
		sText = string.format(Interface.getString("attack_result_margin"), sText, tCheck.bSuccess and tCheck.nMOS or tCheck.nMOF);
	end
	return sText;
end

local function displayName(rActor)
	local sName = ActorManager.resolveDisplayName(rActor);
	return (sName or "") ~= "" and sName or Interface.getString("attack_result_unknown_actor");
end

local function outcomeLabel(sOutcome)
	return string.format("[%s]", Interface.getString("attack_result_outcome_" .. sOutcome));
end

local function burstText(t)
	local nHits = t.nRemainingHits;
	if nHits == 0 then
		return string.format(Interface.getString("attack_result_all_avoided"), t.nPotentialHits);
	elseif nHits == t.nPotentialHits then
		return string.format(Interface.getString("attack_result_all_hit"), nHits);
	end

	local nAvoided = t.nPotentialHits - nHits;
	if t.sOutcome == "criticalhit" then
		local sKey = nHits == 1 and "attack_result_critical_one" or "attack_result_critical_multiple";
		return string.format(Interface.getString(sKey), nHits, nAvoided);
	end
	return string.format(Interface.getString("attack_result_partial"), nHits, t.nPotentialHits, nAvoided);
end

local function outcomeText(t)
	local sLabel = outcomeLabel(t.sOutcome);
	local sDetail;
	if t.sOutcome == "miss" then
		sDetail = AttackResultChat.getCheckSummary(t.tAttack);
	elseif not t.tDefense and not t.bUndefended then
		sDetail = Interface.getString("attack_result_no_defense");
	elseif t.nPotentialHits > 1 then
		sDetail = burstText(t);
	else
		return sLabel;
	end
	return sLabel .. " " .. sDetail;
end

local function resultText(t)
	local sWeapon = ActionsManagerGURPS4e.getWeaponLabel(t.sWeapon, t.sMode);
	local sAttack = StringManager.append(Interface.getString("attack_result_header"), sWeapon, " ");
	if t.nPotentialHits > 1 then
		sAttack = string.format(Interface.getString("attack_result_burst_header"), sAttack, t.nPotentialHits);
	end
	local tLines = { sAttack };
	if t.tDefense then
		table.insert(tLines, string.format(Interface.getString("attack_result_defense"),
			Interface.getString("ct_label_" .. t.sDefense), AttackResultChat.getCheckSummary(t.tDefense, true)));
	elseif t.bUndefended then
		table.insert(tLines, Interface.getString("attack_result_undefended"));
	end
	table.insert(tLines, outcomeText(t));
	return table.concat(tLines, "\n");
end

local function report(t)
	if not Session.IsHost or not AttackResolutionManager.isEnabled()
			or t.sOutcome == "cancelled" or t.sOutcome == "unreported" then
		return;
	end
	local bAll = OptionsManager.isOption("SHOWATTACKRES", "all");
	if not bAll and not OptionsManager.isOption("SHOWATTACKRES", "gm") then
		return;
	end
	local rAttacker = ActorManager.resolveActor(t.sAttacker);
	local rDefender = ActorManager.resolveActor(t.sDefender);
	if not rAttacker or not rDefender then
		return;
	end
	-- Retain the original privacy decision and recheck both actors at delivery.
	-- CoreRPG's normal result fallback can still send a short message to players.
	local bPublic = bAll and AttackResolutionManager.isPublic(rAttacker, rDefender, t.bSecret);
	local sSender = string.format(Interface.getString("attack_result_sender"), displayName(rAttacker), displayName(rDefender));
	ActionsManagerGURPS4e.outputResultSummary(sSender, resultText(t), bPublic);
end

function onResolved(t)
	RollPresentationManager.present("attack summary", report, t);
end
