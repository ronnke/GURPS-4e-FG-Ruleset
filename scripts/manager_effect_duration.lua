--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

function usesActionDuration(sExpiration)
	return sExpiration ~= "perm" and sExpiration ~= "endnext";
end

function parseActionDuration(vInput)
	local sText = StringManager.trim(tostring(vInput or ""));
	if sText == "" then
		return 0, "";
	end
	if sText:match("^%d+$") and tonumber(sText) < math.huge then
		return tonumber(sText), "";
	end
	if EffectAmountManager.parseMarginTag(sText) then
		return 0, sText;
	end
end

function saveActionDuration(node, nDuration, sExpression)
	DB.setValue(node, "duration", "number", nDuration);
	if DB.getValue(node, "durationexpr", "") ~= sExpression then
		DB.setValue(node, "durationexpr", "string", sExpression);
	end
end

function resolveActionDuration(sExpression, tOpening)
	local tMargin = EffectAmountManager.parseMarginTag(sExpression);
	local nDuration = EffectAmountManager.getMarginValue(tMargin, tOpening);
	if not nDuration then
		local sKey = EffectAmountManager.getMarginError(tMargin, tOpening) or "gurps_action_duration_invalid";
		ChatManager.SystemMessage(Interface.getString(sKey));
	elseif nDuration > 0 then
		return nDuration;
	end
end

--
-- Expirations and counters
--

function isCounterExpiration(sExpiration)
	return (sExpiration == EffectManagerGURPS4e.EXPIRATION_INCSTART) or (sExpiration == EffectManagerGURPS4e.EXPIRATION_INCEND);
end

function isCounterEffect(nodeEffect)
	return EffectDurationManager.isCounterExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end

function isCountDownExpiration(sExpiration)
	return ((sExpiration or "") == EffectManagerGURPS4e.EXPIRATION_DECSTART) or (sExpiration == EffectManagerGURPS4e.EXPIRATION_DECEND);
end

local function isNoTickExpiration(sExpiration)
	return (sExpiration == EffectManagerGURPS4e.EXPIRATION_HOUR) or (sExpiration == EffectManagerGURPS4e.EXPIRATION_DAY) or (sExpiration == EffectManagerGURPS4e.EXPIRATION_PERM);
end

function isNoTickEffect(nodeEffect)
	return isNoTickExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end

function updatePermControls(w)
	if not w or not w.expiration then
		return;
	end
	local bPerm = (w.expiration.getValue() == EffectManagerGURPS4e.EXPIRATION_PERM);
	-- CoreRPG's combat tracker never shows the initiative source again
	if w.initsource then
		w.initsource.setVisible(not bPerm);
	end
	if not bPerm then
		return;
	end
	for _,sControl in ipairs({ "duration", "unit", "init" }) do
		if w[sControl] then
			w[sControl].setVisible(false);
		end
	end
	local nodeEffect = w.getDatabaseNode();
	if nodeEffect and DB.isOwner(nodeEffect) and not DB.isReadOnly(nodeEffect) and (DB.getValue(nodeEffect, "duration", 0) ~= 0) then
		DB.setValue(nodeEffect, "duration", "number", 0);
	end
end

function onActorStartTurn(rActor)
	EffectDurationManager.incrementCounters(rActor, EffectManagerGURPS4e.EXPIRATION_INCSTART);
	EffectOngoingManager.applyTurnEffects(rActor, EffectSyntaxManager.TIMING_START);
end

function onActorEndTurn(rActor)
	EffectDurationManager.incrementCounters(rActor, EffectManagerGURPS4e.EXPIRATION_INCEND);
	EffectOngoingManager.applyTurnEffects(rActor, EffectSyntaxManager.TIMING_END);
end

function incrementCounters(rActor, sExpiration)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT then
		return;
	end

	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if EffectDurationManager.isActiveCounter(nodeEffect, sExpiration) then
			EffectDurationManager.incrementCounter(nodeEffect);
		end
	end

	local nPosition = DB.getValue(nodeCT, "initresult", 0);
	local sPathCT = DB.getPath(nodeCT);
	-- The position that starts or ends the round
	local nRoundPosition = 1;
	if sExpiration == EffectManagerGURPS4e.EXPIRATION_INCEND then
		nRoundPosition = 0;
		for _,v in pairs(CombatManager.getCombatantNodes()) do
			nRoundPosition = math.max(nRoundPosition, DB.getValue(v, "initresult", 0));
		end
	end
	CombatManager.callForEachGlobalEffect(function(nodeEffect)
		if EffectDurationManager.isActiveCounter(nodeEffect, sExpiration) and
				EffectDurationManager.isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, nRoundPosition) then
			EffectDurationManager.incrementCounter(nodeEffect);
		end
	end);
end

function isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, nRoundPosition)
	if EffectVarManager.getEffectVarFromNode(nodeEffect, "sInitSource", "") == "turn" then
		return (EffectVarManager.getEffectVarFromNode(nodeEffect, "nInit", 0) == nPosition);
	end
	local rSource = EffectManager.getSourceActor(nodeEffect);
	local nodeSourceCT = rSource and ActorManager.getCTNode(rSource);
	if nodeSourceCT then
		return (DB.getPath(nodeSourceCT) == sPathCT);
	end
	return (nPosition == nRoundPosition);
end

function isActiveCounter(nodeEffect, sExpiration)
	return (DB.getValue(nodeEffect, "isactive", 0) ~= 0) and
			(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "") == sExpiration);
end

function incrementCounter(nodeEffect)
	local nCount = EffectVarManager.getEffectVarFromNode(nodeEffect, "nDuration", 0);
	EffectVarManager.setEffectVarToNode(nodeEffect, "nDuration", nCount + 1);
end

--
-- Adding effects
--

function setupNoTickUnits(rEffect)
	local sExpiration = rEffect.sUnits;
	if sExpiration ~= EffectManagerGURPS4e.EXPIRATION_HOUR and sExpiration ~= EffectManagerGURPS4e.EXPIRATION_DAY then
		return false;
	end
	if EffectDurationManager.isCounterExpiration(rEffect.sExpiration) or (rEffect.sExpiration == EffectManagerGURPS4e.EXPIRATION_PERM) then
		rEffect.sUnits = "";
		return false;
	end
	rEffect.nDuration = rEffect.nDuration or 0;
	rEffect.sExpiration = sExpiration;
	rEffect.sUnits = "";
	return true;
end

local _tExpirationSeconds = {
	["hour"] = 3600,
	["day"] = 86400,
};

local function getDurationSeconds(sExpiration, nDuration)
	if ((nDuration or 0) <= 0) or EffectDurationManager.isCounterExpiration(sExpiration) then
		return math.huge;
	end
	return nDuration * (_tExpirationSeconds[sExpiration] or 1);
end

-- Replaces EffectManager.onCheckEffectAddIgnoreIsNewEffectLonger
function isNewEffectLonger(rEffect, nodeEffect)
	local sCurrent = EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "");
	return getDurationSeconds(rEffect.sExpiration, rEffect.nDuration) >
			getDurationSeconds(sCurrent, EffectVarManager.getEffectVarFromNode(nodeEffect, "nDuration", 0));
end

--
-- Expirations in effect text
--

local _tExpirationTags = {
	["incstart"] = "[INCSTART]",
	["incend"] = "[INCEND]",
	["hour"] = "[UNITS HR]",
	["day"] = "[UNITS DAY]",
	["perm"] = "[PERM]",
};

function getExpirationSummary(nodeEffect)
	local s = EffectVarManager.getEffectVarExpirationSummary(nodeEffect);
	if (s or "") ~= "" then
		return s;
	end
	return EffectDurationManager.getExpirationTag({ sExpiration = EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "") });
end

function getExpirationTag(rEffect)
	return _tExpirationTags[rEffect.sExpiration or ""] or "";
end

local function removeTag(s, sTag)
	local nCount;
	s, nCount = s:gsub("%s*%[" .. sTag .. "%]", "");
	return s, (nCount > 0);
end

function onEffectTextDecode(sEffect, rEffect)
	local s, bFound = removeTag(sEffect, "PERM");
	if bFound then
		s = removeTag(s, "UNITS [^%]]*");
		for _,sTag in ipairs({ "ENDTURN", "ENDNEXT", "INCSTART", "INCEND" }) do
			s = removeTag(s, sTag);
		end
		rEffect.sExpiration = EffectManagerGURPS4e.EXPIRATION_PERM;
		return s;
	end

	if s:match("%[ENDNEXT%]") then
		return (removeTag(s, "UNITS [^%]]*"));
	end

	local bHour, bDay;
	s, bHour = removeTag(s, "UNITS HR");
	s, bDay = removeTag(s, "UNITS DAY");
	if bHour or bDay then
		for _,sTag in ipairs({ "ENDTURN", "INCSTART", "INCEND" }) do
			s = removeTag(s, sTag);
		end
		rEffect.sUnits = bHour and EffectManagerGURPS4e.EXPIRATION_HOUR or EffectManagerGURPS4e.EXPIRATION_DAY;
		return s;
	end

	for _,tExpiration in ipairs({
		{ "INCEND", EffectManagerGURPS4e.EXPIRATION_INCEND },
		{ "INCSTART", EffectManagerGURPS4e.EXPIRATION_INCSTART },
		-- Hotkeys saved by v3.19.2
		{ "UNITS SEC%+", EffectManagerGURPS4e.EXPIRATION_INCEND },
		{ "UNITS SEC", EffectManagerGURPS4e.EXPIRATION_DECEND },
	}) do
		s, bFound = removeTag(s, tExpiration[1]);
		if bFound then
			rEffect.sExpiration = tExpiration[2];
		end
	end

	return s;
end
