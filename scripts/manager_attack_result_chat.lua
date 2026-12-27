--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	if Session.IsHost then
		GameManager.addEventFunction("onGurpsAttackResolved", AttackResultChat.onResolved);
	end
end

local function getCheckSummary(tCheck)
	local sResult = tCheck.bSuccess and "success" or "failure";
	if tCheck.bCriticalSuccess or tCheck.bCriticalFailure then
		sResult = "critical_" .. sResult;
	end
	return string.format(Interface.getString("attack_result_margin"), Interface.getString("attack_result_" .. sResult),
		tCheck.bSuccess and tCheck.nMOS or tCheck.nMOF);
end

local function displayName(rActor)
	local sName = ActorManager.resolveDisplayName(rActor);
	return (sName or "") ~= "" and sName or Interface.getString("attack_result_unknown_actor");
end

function getSender(rSource, rTarget)
	return string.format(Interface.getString("attack_result_sender"), displayName(rSource), displayName(rTarget));
end

local function burstText(t)
	local nHits = t.nRemainingHits;
	if nHits == 0 then
		return string.format(Interface.getString("attack_result_all_avoided"), t.nPotentialHits);
	elseif nHits == t.nPotentialHits then
		return string.format(Interface.getString("attack_result_all_hit"), nHits);
	end
	return string.format(Interface.getString("attack_result_partial"), nHits, t.nPotentialHits, t.nPotentialHits - nHits);
end

local function outcomeText(t)
	if t.sOutcome == "miss" then
		return ActionsManagerGURPS4e.getRollResultText(t.tAttack.nTotal, t.tAttack.nTarget);
	end
	local sLabel = Interface.getString("attack_result_outcome_" .. t.sOutcome);
	local sDetail;
	if not t.tDefense and not t.bUndefended then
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
			Interface.getString("ct_label_" .. t.sDefense), getCheckSummary(t.tDefense)));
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
	local rAttacker = ActorManager.resolveActor(t.sAttacker);
	local rDefender = ActorManager.resolveActor(t.sDefender);
	if not rAttacker or not rDefender then
		return;
	end
	local bPublic = AttackResolutionManager.isPublic(rAttacker, rDefender, t.bSecret);
	local sIcon = t.nRemainingHits > 0 and "action_hit" or "action_miss";
	ActionsManagerGURPS4e.outputResultSummary(AttackResultChat.getSender(rAttacker, rDefender), resultText(t), bPublic, nil, sIcon);
end

function onResolved(t)
	RollPresentationManager.present("attack summary", report, t);
end
