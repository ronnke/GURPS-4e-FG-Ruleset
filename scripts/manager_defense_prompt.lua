--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

UNDEFENDED = "undefended";

local PROMPT = "gurpsdefenseprompt";
local KIND = "defense";

function onInit()
	OOBManager.registerOOBMsgHandler(PROMPT, DefensePromptManager.handlePrompt);
	PromptManager.registerKind(KIND, { fnGetPage = DefensePromptManager.getPage, fnPerform = DefensePromptManager.perform });
end

function onTabletopInit()
	if Session.IsHost then
		return;
	end
	OptionsManager.registerCallback("PROMPTDEF", function()
		if not OptionsManager.isOption("PROMPTDEF", "prompt") then
			PromptManager.dismissKind(KIND);
		end
	end);
	local sPath = DefenseQueueManager.getSheetAttackPath(CombatManager.CT_COMBATANT_PATH, "*");
	DB.addHandler(sPath, "onAdd", DefensePromptManager.onAttackAvailable);
	DB.addHandler(sPath, "onUpdate", DefensePromptManager.onAttackAvailable);
end

function offer(rDefender, rAttacker, tAttack, sKey)
	local sOwner = RequestManager.getActiveOwner(rDefender);
	if not sOwner then
		return;
	end
	local sCT = ActorManager.getCTNodeName(rDefender);
	local t = {
		type = PROMPT, sId = sKey, sUser = sOwner,
		sWeapon = tAttack.sWeapon or "", sMode = tAttack.sMode or "", sAttackType = tAttack.sType,
		sRoller = ActorManager.getCreatureNodeName(rDefender), sRollerCT = sCT,
		sRollerID = AbilitySequenceManager.getCombatantId(sCT),
		sOpponentCT = tAttack.sAttacker, sOpponentID = AbilitySequenceManager.getCombatantId(tAttack.sAttacker),
	};
	if AttackResolutionManager.isPublic(rAttacker, rDefender, tAttack.bSecret) then
		t.sHits = tostring(math.max(1, math.floor(tAttack.nRapidFireHits or 0)));
		if tAttack.nCriticalFollowUpHits then
			t.sDefendable = tostring(tAttack.nCriticalFollowUpHits);
		end
	end
	if t.sRollerID and t.sOpponentID then
		Comm.deliverOOBMessage(t, sOwner);
	end
end

function withdraw(rDefender, sKey)
	local sOwner = RequestManager.getActiveOwner(rDefender);
	if sOwner then
		Comm.deliverOOBMessage({ type = PromptManager.WITHDRAW, sId = sKey }, sOwner);
	end
end

local function matchesAttack(t)
	return DB.getValue(DefenseQueueManager.getSheetAttackPath(t.sRollerCT, t.sId), "") == t.sOpponentCT;
end

local function showIfAvailable(t)
	if matchesAttack(t) then
		PromptManager.showPrompt(t.sId);
	end
end

function onAttackAvailable(node)
	local t = PromptManager.getPrompt(DB.getName(node));
	if t and t.sKind == KIND then
		showIfAvailable(t);
	end
end

function handlePrompt(t)
	if t.sUser ~= Session.UserName or not OptionsManager.isOption("PROMPTDEF", "prompt")
			or not PromptManager.getRoller(t) or not PromptManager.acceptRequest(t.sId) then
		return;
	end
	t.sKind = KIND;
	PromptManager.addPrompt(t);
	showIfAvailable(t);
end

function getParticipants(t)
	local rDefender = OptionsManager.isOption("PROMPTDEF", "prompt") and matchesAttack(t) and PromptManager.getRoller(t);
	local rAttacker = rDefender and RequestManager.getCombatant(t.sOpponentCT, t.sOpponentID);
	if rAttacker and not ActionsManagerGURPS4e.isInjuryResultPrivate(rAttacker, rDefender) then
		return rDefender, rAttacker;
	end
end

function getPage(t)
	local rDefender, rAttacker = DefensePromptManager.getParticipants(t);
	return rDefender and {
		sTitle = Interface.getString("defense_prompt_title"),
		sParticipants = string.format(Interface.getString("defense_prompt_participants"),
			ActorManager.resolveDisplayName(rAttacker), ActorManager.resolveDisplayName(rDefender)),
		sWeapon = t.sWeapon, sMode = t.sMode,
		sContext = t.sAttackType == "ranged" and Interface.getString("ct_label_rangedcombat")
			or t.sAttackType == "melee" and Interface.getString("ct_label_meleecombat"),
		sContextLabel = Interface.getString("ct_prompt_attack_type"),
		sResult = t.sDefendable and (t.sDefendable .. " / " .. t.sHits) or t.sHits,
		sResultLabel = Interface.getString(t.sDefendable and "ct_prompt_defendable" or "ct_prompt_hits"),
	};
end

function perform(t, sChoice)
	local rDefender, rAttacker = DefensePromptManager.getParticipants(t);
	if not rDefender or (sChoice or "") == "" then
		return;
	end
	if sChoice == DefensePromptManager.UNDEFENDED then
		DefenseQueueManager.submitPlayerUndefended(rDefender, t.sId);
		return;
	end
	local sMode = not StringManager.contains(ActorManagerGURPS4e.CT_DEFENSES, sChoice) and sChoice or nil;
	local rRoll = DefenseQueueManager.getDefenseRoll(rDefender, sMode and "parry" or sChoice, sMode);
	if not rRoll or DisabledRollManager.isRollDisabled(rDefender, rRoll, rAttacker) then
		ChatManager.SystemMessage(Interface.getString("defense_prompt_changed"));
		return;
	end
	rRoll.sDefenseAttack = t.sId;
	rRoll.bDefensePrompt = true;
	ActionsManagerGURPS4e.performMultiAction(nil, rDefender, rRoll.sType, { rRoll }, rAttacker);
end
