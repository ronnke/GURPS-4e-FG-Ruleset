--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Temporary observer for testing attack resolution. It owns no combat state.
function onInit()
	if not Session.IsHost then
		return;
	end
	OptionsManager.registerOptionData({
		sKey = "ATTACKDIAG", sGroupRes = "option_header_combat", bLocal = true,
		tCustom = { labelsres = "option_val_on", values = "on", baselabelres = "option_val_off", baseval = "off", default = "off" },
	});
	GameManager.addEventFunction("onGurpsAttackResolved", AttackDiagnostics.onResolved);
end

local function actorName(sPath)
	local sName = ActorManager.getDisplayName(sPath);
	return (sName or "") ~= "" and sName or Interface.getString("attack_result_unknown_actor");
end

local function checkText(tCheck)
	local sText = AttackResultChat.getCheckSummary(tCheck);
	return string.format(Interface.getString("attack_diag_check"), sText, tCheck.nTotal, tCheck.nTarget);
end

local function report(tContext)
	if not Session.IsHost or not AttackResolutionManager.isEnabled() or not OptionsManager.isOption("ATTACKDIAG", "on") then
		return;
	end
	local tLines = {
		string.format(Interface.getString("attack_diag_header"), actorName(tContext.sAttacker), actorName(tContext.sDefender)),
		string.format(Interface.getString("attack_diag_attack"), checkText(tContext.tAttack)),
	};
	if tContext.tDefense then
		table.insert(tLines, string.format(Interface.getString("attack_diag_defense"),
			Interface.getString("ct_label_" .. tContext.sDefense), checkText(tContext.tDefense)));
	elseif tContext.bUndefended then
		table.insert(tLines, Interface.getString("attack_diag_undefended"));
	elseif tContext.sOutcome == "unreported" then
		table.insert(tLines, Interface.getString("attack_diag_unavailable"));
	end
	table.insert(tLines, string.format(Interface.getString("attack_diag_resolution"),
		Interface.getString("attack_result_outcome_" .. tContext.sOutcome)));
	local sHits = tContext.nRemainingHits;
	if sHits == nil then
		if tContext.sOutcome == "cancelled" then
			sHits = Interface.getString("attack_diag_na");
		else
			sHits = Interface.getString("attack_diag_unknown");
		end
	end
	table.insert(tLines, string.format(Interface.getString("attack_diag_hits"), sHits));
	-- CoreRPG adds SystemMessage to local chat only, including for tower rolls.
	ChatManager.SystemMessage(table.concat(tLines, "\n"));
end

function onResolved(tContext)
	RollPresentationManager.present("attack diagnostics", report, tContext);
end
