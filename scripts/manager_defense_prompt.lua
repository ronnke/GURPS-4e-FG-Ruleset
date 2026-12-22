--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

UNDEFENDED = "undefended";

local PROMPT = "gurpsdefenseprompt";
local _tOffered = {};

function onInit()
	OOBManager.registerOOBMsgHandler(PROMPT, DefensePromptManager.handlePrompt);
end

local function withdrawMatching(fn)
	for _,sKey in ipairs(RequestManager.matchingKeys(_tOffered, fn)) do
		DefensePromptManager.withdraw(sKey);
	end
end

function onTabletopInit()
	if Session.IsHost then
		User.addEventHandler("onIdentityActivation", function(sIdentity, sUser, bActive)
			if not bActive then
				withdrawMatching(function(t) return t.sUser == sUser and t.sTarget == "charsheet." .. sIdentity; end);
			end
		end);
		User.addEventHandler("onLogin", function(sUser, bActive)
			if not bActive then
				for sKey,t in pairs(_tOffered) do
					if t.sUser == sUser then
						_tOffered[sKey] = nil;
					end
				end
			end
		end);
	else
		OptionsManager.registerCallback("PROMPTDEF", function()
			if not OptionsManager.isOption("PROMPTDEF", "prompt") then
				ContestPromptManager.dismissMatching(function(t) return t.bDefense; end);
			end
		end);
		-- The owner message and the public tracker field can arrive in either order.
		local sPath = DefenseQueueManager.getSheetAttackPath(CombatManager.CT_COMBATANT_PATH, "*");
		DB.addHandler(sPath, "onAdd", DefensePromptManager.onAttackAvailable);
		DB.addHandler(sPath, "onUpdate", DefensePromptManager.onAttackAvailable);
	end
end

-- Only the active owner receives the public offer. The receiving client
-- decides whether to display it using its own local preference.
function offer(rDefender, rAttacker, tAttack, sKey)
	if not Session.IsHost then
		return;
	end
	local sOwner = RequestManager.getActiveOwner(rDefender);
	if not sOwner then
		return;
	end
	local sCT = ActorManager.getCTNodeName(rDefender);
	local t = {
		type = PROMPT, sId = sKey, sUser = sOwner,
		sWeapon = tAttack.sWeapon or "", sMode = tAttack.sMode or "", sAttackType = tAttack.sType,
		sTarget = ActorManager.getCreatureNodeName(rDefender), sTargetCT = sCT,
		sTargetID = AbilitySequenceManager.getCombatantId(sCT),
		sAttacker = tAttack.sAttacker, sAttackerID = AbilitySequenceManager.getCombatantId(tAttack.sAttacker),
	};
	-- The owner can defend even when the GM keeps roll results private.
	if AttackResolutionManager.isPublic(rAttacker, rDefender, tAttack.bSecret) then
		t.sHits = tostring(math.max(1, math.floor(tAttack.nRapidFireHits or 0)));
		if tAttack.nCriticalFollowUpHits then
			t.sDefendable = tostring(tAttack.nCriticalFollowUpHits);
		end
	end
	if t.sTargetID and t.sAttackerID then
		_tOffered[sKey] = t;
		Comm.deliverOOBMessage(t, sOwner);
	end
end

function withdraw(sKey)
	local t = RequestManager.take(_tOffered, sKey);
	if t then
		Comm.deliverOOBMessage({ type = ContestPromptManager.DISMISS, sId = sKey }, t.sUser);
	end
end

function withdrawCombatant(sPath)
	withdrawMatching(function(t) return t.sTargetCT == sPath or t.sAttacker == sPath; end);
end

local function matchesAttack(t)
	return DB.getValue(DefenseQueueManager.getSheetAttackPath(t.sTargetCT, t.sId), "") == t.sAttacker;
end

function onAttackAvailable(node)
	local t = ContestPromptManager.getPrompt(DB.getName(node));
	if t and t.bDefense and t.bWaiting and matchesAttack(t) then
		ContestPromptManager.releasePrompt(t.sId);
	end
end

function handlePrompt(msg)
	if Session.IsHost or msg.sUser ~= Session.UserName or not OptionsManager.isOption("PROMPTDEF", "prompt")
			or type(msg.sId) ~= "string" or not msg.sId:match("^attack%-%d+$")
			or type(msg.sTargetCT) ~= "string" or not UtilityManager.isPathMatch(msg.sTargetCT, CombatManager.CT_COMBATANT_PATH)
			or type(msg.sAttacker) ~= "string" or not UtilityManager.isPathMatch(msg.sAttacker, CombatManager.CT_COMBATANT_PATH)
			or not msg.sTargetID or not msg.sAttackerID or not msg.sTarget
			or (msg.sWeapon and type(msg.sWeapon) ~= "string") or (msg.sMode and type(msg.sMode) ~= "string")
			or (msg.sHits and (type(msg.sHits) ~= "string" or not msg.sHits:match("^[1-9]%d*$")))
			or (msg.sDefendable and (not msg.sHits or type(msg.sDefendable) ~= "string" or not msg.sDefendable:match("^[1-9]%d*$")))
			or not ContestPromptManager.getRoller(msg) or not ContestPromptManager.acceptRequest(msg.sId) then
		return;
	end
	ContestPromptManager.queuePrompt({
		bDefense = true, bWaiting = not matchesAttack(msg), sId = msg.sId, sWeapon = msg.sWeapon,
		sMode = msg.sMode, sAttackType = msg.sAttackType, sHits = msg.sHits, sDefendable = msg.sDefendable,
		sTarget = msg.sTarget, sTargetCT = msg.sTargetCT, sTargetID = msg.sTargetID,
		sAttacker = msg.sAttacker, sAttackerID = msg.sAttackerID,
	});
end

function getParticipants(t)
	if Session.IsHost or not OptionsManager.isOption("PROMPTDEF", "prompt") or not matchesAttack(t)
			or AbilitySequenceManager.getCombatantId(t.sAttacker) ~= t.sAttackerID then
		return;
	end
	local rDefender = ContestPromptManager.getRoller(t);
	local rAttacker = ActorManager.resolveActor(t.sAttacker);
	if rDefender and rAttacker and ActorManager.getCTNodeName(rAttacker) == t.sAttacker
			and not ActionsManagerGURPS4e.isInjuryResultPrivate(rAttacker, rDefender) then
		return rDefender, rAttacker;
	end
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
	-- Rebuild at click time so a preview never spends an effect or locks in
	-- equipment, scores or modifiers which have since changed.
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
