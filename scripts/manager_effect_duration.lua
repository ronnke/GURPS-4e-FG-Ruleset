--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Effect steps keep their original numeric duration and an optional margin expression.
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
	-- A fixed zero may mean permanent. Never send a calculated zero to CoreRPG.
end

--
-- Expirations and counters
--

function isCounterExpiration(sExpiration)
	return (sExpiration == EffectManagerGURPS4e.EXPIRATION_INCSTART) or (sExpiration == EffectManagerGURPS4e.EXPIRATION_INCEND);
end

function isCounterEffect(nodeEffect)
	return EffectManagerGURPS4e.isCounterExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end

function isCountDownExpiration(sExpiration)
	return ((sExpiration or "") == EffectManagerGURPS4e.EXPIRATION_DECSTART) or (sExpiration == EffectManagerGURPS4e.EXPIRATION_DECEND);
end

function isNoTickExpiration(sExpiration)
	return (sExpiration == EffectManagerGURPS4e.EXPIRATION_HOUR) or (sExpiration == EffectManagerGURPS4e.EXPIRATION_DAY) or (sExpiration == EffectManagerGURPS4e.EXPIRATION_PERM);
end

function isNoTickEffect(nodeEffect)
	return EffectManagerGURPS4e.isNoTickExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end

function updatePermControls(w)
	if not w or not w.expiration or (w.expiration.getValue() ~= EffectManagerGURPS4e.EXPIRATION_PERM) then
		return;
	end
	for _,sControl in ipairs({ "duration", "unit", "initsource", "init" }) do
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
	EffectManagerGURPS4e.incrementCounters(rActor, EffectManagerGURPS4e.EXPIRATION_INCSTART);
	EffectManagerGURPS4e.applyOngoingEffects(rActor);
end

function onActorEndTurn(rActor)
	EffectManagerGURPS4e.incrementCounters(rActor, EffectManagerGURPS4e.EXPIRATION_INCEND);
end

function incrementCounters(rActor, sExpiration)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT then
		return;
	end

	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if EffectManagerGURPS4e.isActiveCounter(nodeEffect, sExpiration) then
			EffectManagerGURPS4e.incrementCounter(nodeEffect);
		end
	end

	local nPosition = DB.getValue(nodeCT, "initresult", 0);
	local sPathCT = DB.getPath(nodeCT);
	local bRoundTurn = nil;
	local function isRoundTurn()
		if bRoundTurn == nil then
			if sExpiration == EffectManagerGURPS4e.EXPIRATION_INCSTART then
				bRoundTurn = (nPosition == 1);
			else
				local nLast = 0;
				for _,v in pairs(CombatManager.getCombatantNodes()) do
					nLast = math.max(nLast, DB.getValue(v, "initresult", 0));
				end
				bRoundTurn = (nPosition == nLast);
			end
		end
		return bRoundTurn;
	end
	CombatManager.callForEachGlobalEffect(function(nodeEffect)
		if EffectManagerGURPS4e.isActiveCounter(nodeEffect, sExpiration) and
				EffectManagerGURPS4e.isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, isRoundTurn) then
			EffectManagerGURPS4e.incrementCounter(nodeEffect);
		end
	end);
end

function isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, fnIsRoundTurn)
	if EffectVarManager.getEffectVarFromNode(nodeEffect, "sInitSource", "") == "turn" then
		return (EffectVarManager.getEffectVarFromNode(nodeEffect, "nInit", 0) == nPosition);
	end
	local rSource = EffectManager.getSourceActor(nodeEffect);
	local nodeSourceCT = rSource and ActorManager.getCTNode(rSource);
	if nodeSourceCT then
		return (DB.getPath(nodeSourceCT) == sPathCT);
	end
	return fnIsRoundTurn();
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
	if not rEffect then
		return false;
	end
	local sExpiration = rEffect.sUnits;
	if sExpiration ~= EffectManagerGURPS4e.EXPIRATION_HOUR and sExpiration ~= EffectManagerGURPS4e.EXPIRATION_DAY then
		return false;
	end
	if EffectManagerGURPS4e.isCounterExpiration(rEffect.sExpiration) or (rEffect.sExpiration == EffectManagerGURPS4e.EXPIRATION_PERM) then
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

local function hasGURPSDuration(sExpiration)
	return _tExpirationSeconds[sExpiration] ~= nil or EffectManagerGURPS4e.isCounterExpiration(sExpiration);
end

local function getDurationSeconds(sExpiration, nDuration)
	if ((nDuration or 0) <= 0) or EffectManagerGURPS4e.isCounterExpiration(sExpiration) then
		return math.huge;
	end
	return nDuration * (_tExpirationSeconds[sExpiration] or 1);
end

function isNewEffectLonger(rEffect, nodeEffect, fnNative)
	local sCurrent = EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "");
	if not hasGURPSDuration(sCurrent) and not hasGURPSDuration(rEffect.sExpiration) then
		return fnNative(rEffect, nodeEffect);
	end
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
local _tLegacyUnitTags = {
	["sec"] = "[UNITS SEC]",
	["sec+"] = "[UNITS SEC+]",
	["min"] = "[UNITS MIN]",
	["hr"] = "[UNITS HR]",
};

function onEffectTextEncode(rEffect)
	local tOutput = {};
	local sExpiration = EffectManagerGURPS4e.getExpirationTag(rEffect);
	if sExpiration ~= "" then
		table.insert(tOutput, sExpiration);
	end
	local sLegacyUnits = _tLegacyUnitTags[rEffect.sUnits or ""];
	if sLegacyUnits then
		table.insert(tOutput, sLegacyUnits);
	end
	return table.concat(tOutput, " ");
end

function getExpirationSummary(nodeEffect)
	local s = EffectVarManager.getEffectVarExpirationSummary(nodeEffect);
	if (s or "") ~= "" then
		return s;
	end
	return EffectManagerGURPS4e.getExpirationTag({ sExpiration = EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "") });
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
		{ "UNITS SEC", EffectManagerGURPS4e.EXPIRATION_DECEND },
		{ "UNITS SEC%+", EffectManagerGURPS4e.EXPIRATION_INCEND },
	}) do
		s, bFound = removeTag(s, tExpiration[1]);
		if bFound then
			rEffect.sExpiration = tExpiration[2];
		end
	end

	return s;
end
