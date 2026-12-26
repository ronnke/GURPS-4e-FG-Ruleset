--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

OOB_MSGTYPE_NOTICE = "gurpseffectnotice";

function onInit()
	OOBManager.registerOOBMsgHandler(OOB_MSGTYPE_NOTICE, EffectNoticeManager.handleNotice);
	GameManager.setFunction("onEffectExpire", EffectNoticeManager.onEffectExpire);
end

--
-- Writing a notice on each client
--

local function getEffectSummary(sEffect)
	if OptionsManager.isOption("EFFSHORT", "on") then
		local tEffectComps = EffectManager.parseEffect(sEffect);
		if #tEffectComps > 1 then
			return tEffectComps[1] .. "*";
		end
	end
	return sEffect;
end

function handleNotice(msgOOB)
	local sText = string.format("%s ['%s']", Interface.getString("effect_label"), getEffectSummary(msgOOB.sEffect));
	if msgOOB.sNewEffect then
		sText = string.format("%s -> ['%s']", sText, getEffectSummary(msgOOB.sNewEffect));
	end
	Comm.addChatMessage({
		font = "msgfont",
		icon = "action_effect",
		text = sText .. msgOOB.sDetails,
		secret = (msgOOB.sSecret == "1"),
	});
end

--
-- Sending notices
--

local function sendNotice(msgOOB, bPrivate)
	msgOOB.type = OOB_MSGTYPE_NOTICE;
	if bPrivate then
		msgOOB.sSecret = "1";
		EffectNoticeManager.handleNotice(msgOOB);
	else
		Comm.deliverOOBMessage(msgOOB);
	end
end

local function getBearerText(rActor)
	return rActor and string.format(" [on %s]", ActorManager.getDisplayName(rActor)) or "";
end

local function isSourceHidden(rEffect)
	return CombatManager.isCTHidden(ActorManager.getCTNode(EffectManager.getSourceActor(rEffect)));
end

function announceAdded(rActor, rEffect)
	if rEffect.bSkipAnnounce then
		return;
	end

	local sDetails = string.format("\r-> [to %s]", ActorManager.getDisplayName(rActor));
	if ((rEffect.sSource or "") ~= "") and not isSourceHidden(rEffect) then
		sDetails = string.format("%s\r[by %s]", sDetails, ActorManager.getDisplayName(DB.findNode(rEffect.sSource)));
	end

	local msgOOB = { sEffect = rEffect.sName, sDetails = sDetails };
	local bHidden = CombatManager.isCTHidden(ActorManager.getCTNode(rActor));
	if ((rEffect.nGMOnly or 0) ~= 1) and bHidden and ((rEffect.sUser or "") ~= "") then
		-- The player who added an effect to a hidden combatant sees it too
		msgOOB.type = OOB_MSGTYPE_NOTICE;
		EffectNoticeManager.handleNotice(msgOOB);
		Comm.deliverOOBMessage(msgOOB, rEffect.sUser);
	else
		sendNotice(msgOOB, bHidden or (rEffect.nGMOnly == 1));
	end
end

function announceStatus(rActor, sEffect, sStatusRes, bPrivate)
	local sDetails = string.format(" -> [%s]%s", Interface.getString(sStatusRes), getBearerText(rActor));
	sendNotice({ sEffect = sEffect, sDetails = sDetails }, bPrivate);
end

function announceChanged(rActor, nodeEffect, sOldEffect)
	local sNewEffect = EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "");
	sendNotice({ sEffect = sOldEffect, sNewEffect = sNewEffect, sDetails = getBearerText(rActor) },
		EffectManager.isGMEffect(rActor, nodeEffect));
end

function onEffectExpire(rActor, nodeEffect, tData)
	if tData and tData.bSkipAnnounce then
		return true;
	end

	local sEffect = EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "");
	EffectNoticeManager.announceStatus(rActor, sEffect, "effect_status_expired", EffectManager.isGMEffect(rActor, nodeEffect));

	-- Finish as CoreRPG would. Setting bSkipAnnounce instead would also stop its token notice.
	GameManager.callEventFunctions("onEffectExpire", rActor, nodeEffect, tData);
	DB.deleteNode(nodeEffect);
	return false;
end
