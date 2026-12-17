--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

ATTRIBUTES = { "ST", "DX", "IQ", "HT", "Will", "Per" };

function onInit()
	if Session.IsHost then
		WindowTabManager.registerTab("partysheet_host", { sName = "gurps", sTabRes = "tab_gurps_party", sClass = "ps_gurps" });
	end
end

-- CoreRPG shares partysheet with players. Keep GM records outside that tree
-- and key them by character so changing party membership preserves notes.
function getPrivateNode(nodePS)
	if not Session.IsHost then
		return;
	end
	local nodeChar = PartyManager.mapPStoChar(nodePS);
	local sID = nodeChar and DB.getPath(nodeChar):match("^charsheet%.([%w_%-]+)$");
	if sID then
		local nodeRoot = DB.createNode("gurpsgm");
		if DB.isPublic(nodeRoot) then
			DB.setPublic(nodeRoot, false);
		end
		return DB.createChild(nodeRoot, sID);
	end
end

-- Main uses separate selectors. A skill called "Will" must still be a skill.
-- The original GM tab continues to auto-detect attributes.
function getRoll(rActor, sQuery, bSkill)
	local nodeChar = rActor and ActorManager.getCreatureNode(rActor);
	local sName = StringManager.trim(sQuery or ""):lower();
	if not nodeChar or sName == "" then
		return nil, "gurps_party_missing";
	end

	local sTag = not bSkill and EffectManagerGURPS4e.getAttributeTag(sName);
	local rRoll;
	if sTag then
		local nScore = EffectManagerGURPS4e.getAttributeScore(nodeChar, sTag);
		rRoll = ActionAbility.getRoll("ATTRIBUTE", sTag, nScore);
	else
		for _,node in ipairs(DB.getChildList(nodeChar, "abilities.skilllist")) do
			if StringManager.trim(DB.getValue(node, "name", "")):lower() == sName then
				if rRoll then
					return nil, "gurps_party_ambiguous";
				end
				rRoll = AbilityActionsGURPS4e.getCheck(node);
			end
		end
	end
	if ActionsManagerGURPS4e.getRollTargetNumber(rRoll) <= 0 then
		return nil, "gurps_party_missing";
	end
	return rRoll;
end

function getPreview(rActor, sQuery, bSkill, nAdjustment)
	local rRoll, sReason = PartyManagerGURPS4e.getRoll(rActor, sQuery, bSkill);
	if not rRoll then
		return Interface.getString(sReason), sReason;
	end
	local nTarget = ActionsManagerGURPS4e.getRollPreview(rActor, rRoll);
	if DisabledRollManagerGURPS4e.isDisabledAfterEffects(rRoll) then
		return Interface.getString("roll_tooltip_disabled"), "roll_tooltip_disabled";
	end
	-- Characters outside the tracker have no effect preview.
	return tostring((nTarget or ActionsManagerGURPS4e.getRollTargetNumber(rRoll)) + (nAdjustment or 0));
end

function getSkillNames()
	local tNames, tSeen = {}, {};
	if Session.IsHost then
		for _,rActor in ipairs(PartyManager.getPartyActors()) do
			local nodeChar = ActorManager.getCreatureNode(rActor);
			for _,node in ipairs(nodeChar and DB.getChildList(nodeChar, "abilities.skilllist") or {}) do
				local sName = StringManager.trim(DB.getValue(node, "name", ""));
				if sName ~= "" and not tSeen[sName:lower()] then
					tSeen[sName:lower()] = true;
					table.insert(tNames, sName);
				end
			end
		end
		table.sort(tNames, function(a, b) return a:lower() < b:lower(); end);
	end
	return tNames;
end

-- The party sheet is a singleton. Keep GM controls and asynchronous results
-- in the open window only. The partyinformation database is public.
local _wMainRolls;
local _nCheck = 0;

function setMainRolls(w)
	if Session.IsHost then
		_wMainRolls = w;
	end
end

function getMainRolls()
	return _wMainRolls;
end

function nextCheckID()
	_nCheck = _nCheck + 1;
	return "party-" .. _nCheck;
end

function onCheckResult(rSource, rRoll, nTotal, nTarget)
	if Session.IsHost and _wMainRolls and rRoll.sGurpsPartyCheck then
		_wMainRolls.showResult(ActorManager.getCreatureNode(rSource), rRoll, nTotal, nTarget);
	end
end

function rollParty(sQuery, bSecret, tOptions)
	if not Session.IsHost then
		return;
	end
	tOptions = tOptions or {};
	-- Keep the modifier stack available until the last check has used it.
	ModifierManager.lock();
	local sDesc, nMod = ModifierStack.getStack(true);
	local tStack = { sDesc = sDesc, nMod = nMod };
	for _,rActor in ipairs(PartyManager.getPartyActors()) do
		local rRoll;
		if not tOptions.sMember or ActorManager.getCreatureNodeName(rActor) == tOptions.sMember then
			rRoll = PartyManagerGURPS4e.getRoll(rActor, sQuery, tOptions.bSkill);
		end
		if rRoll then
			rRoll.nMod = (rRoll.nMod or 0) + (tOptions.nMod or 0);
			rRoll.sGurpsPartyCheck = tOptions.sCheck;
			rRoll.tGurpsPartyStack = tStack;
			if bSecret then
				rRoll.bSecret = true;
			end
			ActionsManagerGURPS4e.performAction(nil, rActor, rRoll);
		end
	end
	ModifierManager.unlock(tStack.bHeld);
end
