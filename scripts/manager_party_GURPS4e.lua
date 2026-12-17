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

function getRoll(rActor, sQuery)
	local nodeChar = rActor and ActorManager.getCreatureNode(rActor);
	local sName = StringManager.trim(sQuery or ""):lower();
	if not nodeChar or sName == "" then
		return nil, "gurps_party_missing";
	end

	local sTag = EffectManagerGURPS4e.getAttributeTag(sName);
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

function getPreview(rActor, sQuery)
	local rRoll, sReason = PartyManagerGURPS4e.getRoll(rActor, sQuery);
	if not rRoll then
		return Interface.getString(sReason);
	end
	local nTarget = ActionsManagerGURPS4e.getRollPreview(rActor, rRoll);
	if DisabledRollManagerGURPS4e.isDisabledAfterEffects(rRoll) then
		return Interface.getString("roll_tooltip_disabled");
	end
	return tostring(nTarget or rRoll.nTarget);
end

function rollParty(sQuery, bSecret)
	if not Session.IsHost then
		return;
	end
	-- Keep the modifier stack available until the last check has used it.
	ModifierManager.lock();
	local sDesc, nMod = ModifierStack.getStack(true);
	local tStack = { sDesc = sDesc, nMod = nMod };
	for _,rActor in ipairs(PartyManager.getPartyActors()) do
		local rRoll = PartyManagerGURPS4e.getRoll(rActor, sQuery);
		if rRoll then
			rRoll.tGurpsPartyStack = tStack;
			if bSecret then
				rRoll.bSecret = true;
			end
			ActionsManagerGURPS4e.performAction(nil, rActor, rRoll);
		end
	end
	ModifierManager.unlock(tStack.bHeld);
end
