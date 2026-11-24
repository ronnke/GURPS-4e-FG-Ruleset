-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Effect timing uses CoreRPG's effect system:
--   * Durations are in seconds. One combat turn is one second, so CoreRPG's "round" unit is
--     shown as SEC, and minutes, hours and days convert to seconds when an effect is added.
--   * Counting down (start of turn, end of turn, end of next turn) is CoreRPG's own countdown,
--     lined up with GURPS turn order by CombatManagerGURPS4e.syncTurnOrder.
--   * GURPS adds two expiration options that count up instead and never expire:
--     "incstart" (start of turn) and "incend" (end of turn), on the bearer's turn, or for a
--     global effect on its source's turn (once per round with no source).
--   * Hour and day effects keep their number and never count down. They are stored with the
--     GURPS expiration "hour" or "day", which CoreRPG's countdown ignores.
--   * Permanent effects use the GURPS expiration "perm": duration 0, never counted or expired.
--   * All hooks are CoreRPG's GameManager hooks, chained to any handler set before them.

-- CoreRPG's own values for counting down; CoreRPG's countdown only recognises these.
EXPIRATION_DECSTART = "";
EXPIRATION_DECEND = "end";
EXPIRATION_INCSTART = "incstart";
EXPIRATION_INCEND = "incend";
EXPIRATION_HOUR = "hour";
EXPIRATION_DAY = "day";
EXPIRATION_PERM = "perm";

function onInit()
	EffectVarManager.setUnitDurationMult("minute", 60);

	-- Show GURPS expirations in effect summaries, next to CoreRPG's own.
	local tExpirationVar = EffectVarManager.getEffectVar("sExpiration");
	if tExpirationVar then
		tExpirationVar.fDisplay = EffectManagerGURPS4e.getExpirationSummary;
	end

	local fnPrevStartTurn = GameManager.getFunction("onActorStartTurn");
	GameManager.setFunction("onActorStartTurn", function(rActor)
		if fnPrevStartTurn then
			fnPrevStartTurn(rActor);
		end
		EffectManagerGURPS4e.onActorStartTurn(rActor);
	end);

	local fnPrevEndTurn = GameManager.getFunction("onActorEndTurn");
	GameManager.setFunction("onActorEndTurn", function(rActor)
		if fnPrevEndTurn then
			fnPrevEndTurn(rActor);
		end
		EffectManagerGURPS4e.onActorEndTurn(rActor);
	end);

	local fnPrevPreAdd = GameManager.getFunction("onEffectPreAdd");
	GameManager.setFunction("onEffectPreAdd", function(rActor, rEffect)
		if not EffectManagerGURPS4e.onEffectPreAdd(rActor, rEffect) then
			return false;
		end
		if fnPrevPreAdd then
			return fnPrevPreAdd(rActor, rEffect);
		end
		return true;
	end);

	local fnPrevTextEncode = GameManager.getFunction("onEffectTextEncode");
	GameManager.setFunction("onEffectTextEncode", function(rEffect)
		local tOutput = {};
		if fnPrevTextEncode then
			local sPrev = fnPrevTextEncode(rEffect);
			if (sPrev or "") ~= "" then
				table.insert(tOutput, sPrev);
			end
		end
		local sGURPS = EffectManagerGURPS4e.onEffectTextEncode(rEffect);
		if (sGURPS or "") ~= "" then
			table.insert(tOutput, sGURPS);
		end
		return table.concat(tOutput, " ");
	end);

	local fnPrevTextDecode = GameManager.getFunction("onEffectTextDecode");
	GameManager.setFunction("onEffectTextDecode", function(sEffect, rEffect)
		local s = sEffect;
		if fnPrevTextDecode then
			s = fnPrevTextDecode(s, rEffect) or s;
		end
		return EffectManagerGURPS4e.onEffectTextDecode(s, rEffect);
	end);
end

function isCounterExpiration(sExpiration)
	return (sExpiration == EXPIRATION_INCSTART) or (sExpiration == EXPIRATION_INCEND);
end
function isCounterEffect(nodeEffect)
	return EffectManagerGURPS4e.isCounterExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end
-- CoreRPG's count-down expirations: start of turn ("") and end of turn.
function isCountDownExpiration(sExpiration)
	return ((sExpiration or "") == EXPIRATION_DECSTART) or (sExpiration == EXPIRATION_DECEND);
end
-- Hour, day and permanent effects never count down in combat.
function isNoTickExpiration(sExpiration)
	return (sExpiration == EXPIRATION_HOUR) or (sExpiration == EXPIRATION_DAY) or (sExpiration == EXPIRATION_PERM);
end
function isNoTickEffect(nodeEffect)
	return EffectManagerGURPS4e.isNoTickExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end

-- Effect windows (CT and effect list): a permanent effect hides its duration controls, and
-- any duration left in the field is cleared.
function updatePermControls(w)
	if not w or not w.expiration or (w.expiration.getValue() ~= EXPIRATION_PERM) then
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
	EffectManagerGURPS4e.incrementCounters(rActor, EXPIRATION_INCSTART);
end
function onActorEndTurn(rActor)
	EffectManagerGURPS4e.incrementCounters(rActor, EXPIRATION_INCEND);
end

-- Counts up the counters that belong to this turn: the actor's own CT effects, and global effects
-- whose source is the actor (or applied on its turn). Global counters with no source count once
-- per round: +STA on the first turn, +END on the last.
function incrementCounters(rActor, sExpiration)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT then
		return;
	end

	for _,nodeEffect in ipairs(DB.getChildList(nodeCT, "effects")) do
		if EffectManagerGURPS4e.isActiveCounter(nodeEffect, sExpiration) then
			EffectManagerGURPS4e.incrementCounter(nodeEffect);
		end
	end

	local nPosition = DB.getValue(nodeCT, "initresult", 0);
	local sPathCT = DB.getPath(nodeCT);
	local bRoundTurn = nil;
	local function isRoundTurn()
		if bRoundTurn == nil then
			if sExpiration == EXPIRATION_INCSTART then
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

function onEffectPreAdd(rActor, rEffect)
	if rEffect.sExpiration == EXPIRATION_PERM then
		rEffect.nDuration = 0;
	elseif EffectManagerGURPS4e.isCountDownExpiration(rEffect.sExpiration) and ((rEffect.nDuration or 0) <= 0) then
		rEffect.sExpiration = EXPIRATION_PERM;
		rEffect.nDuration = 0;
	end

	-- No source on the CT (none, or a sheet that isn't in combat): count on the bearer's turn.
	if (rEffect.sInitSource or "") == "" then
		local rSource = ((rEffect.sSource or "") ~= "") and EffectManager.getSourceActor(rEffect);
		if not (rSource and ActorManager.getCTNode(rSource)) then
			local nodeCT = ActorManager.getCTNode(rActor);
			if nodeCT then
				rEffect.nInit = DB.getValue(nodeCT, "initresult", 0);
			end
		end
	end

	if not EffectManagerGURPS4e.isCounterExpiration(rEffect.sExpiration) then
		return true;
	end
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if (EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "") == (rEffect.sName or "")) and
				EffectManagerGURPS4e.isCounterEffect(nodeEffect) then
			if not rEffect.bSkipAnnounce then
				local sMsg = string.format("%s ['%s'] -> [%s]", Interface.getString("effect_label"), rEffect.sName, Interface.getString("effect_status_exists"));
				EffectManager.message(sMsg, rActor, ((rEffect.nGMOnly or 0) == 1));
			end
			return false;
		end
	end
	return true;
end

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
	if rEffect.sExpiration == EXPIRATION_INCSTART then
		return "[INCSTART]";
	elseif rEffect.sExpiration == EXPIRATION_INCEND then
		return "[INCEND]";
	elseif rEffect.sExpiration == EXPIRATION_HOUR then
		return "[UNITS HR]";
	elseif rEffect.sExpiration == EXPIRATION_DAY then
		return "[UNITS DAY]";
	elseif rEffect.sExpiration == EXPIRATION_PERM then
		return "[PERM]";
	end
	return "";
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
		rEffect.sExpiration = EXPIRATION_PERM;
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
		rEffect.sExpiration = bHour and EXPIRATION_HOUR or EXPIRATION_DAY;
		return s;
	end

	s, bFound = removeTag(s, "INCEND");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCEND;
	end
	s, bFound = removeTag(s, "INCSTART");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCSTART;
	end
	s, bFound = removeTag(s, "UNITS SEC");
	if bFound then
		rEffect.sExpiration = EXPIRATION_DECEND;
	end
	s, bFound = removeTag(s, "UNITS SEC%+");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCEND;
	end

	return s;
end

function parseEffectComp(s)
	local sType = nil;
	local aDice = {};
	local nMod = 0;
	local aRemainder = {};
	local nRemainderIndex = 1;

	local aWords, aWordStats = StringManager.parseWords(s, "/\\%.%[%]%(%):{}");
	if #aWords > 0 then
		sType = aWords[1]:match("^([^:]+):");
		if sType then
			nRemainderIndex = 2;

			local sValueCheck = aWords[1]:sub(#sType + 2);
			if sValueCheck ~= "" then
				table.insert(aWords, 2, sValueCheck);
				table.insert(aWordStats, 2, { startpos = aWordStats[1].startpos + #sType + 1, endpos = aWordStats[1].endpos });
				aWords[1] = aWords[1]:sub(1, #sType + 1);
				aWordStats[1].endpos = #sType + 1;
			end

			if #aWords > 1 then
				if StringManager.isDiceString(aWords[2]) then
					aDice, nMod = StringManager.convertStringToDice(aWords[2]);
					nRemainderIndex = 3;
				end
			end
		end

		if nRemainderIndex <= #aWords then
			while nRemainderIndex <= #aWords and aWords[nRemainderIndex]:match("^%[[%+%-]?%w+%]$") do
				table.insert(aRemainder, aWords[nRemainderIndex]);
				nRemainderIndex = nRemainderIndex + 1;
			end
		end

		if nRemainderIndex <= #aWords then
			local sRemainder = s:sub(aWordStats[nRemainderIndex].startpos);
			local nStartRemainderPhrase = 1;
			local i = 1;
			while i < #sRemainder do
				local sCheck = sRemainder:sub(i, i);
				if sCheck == "," then
					local sRemainderPhrase = sRemainder:sub(nStartRemainderPhrase, i - 1);
					if sRemainderPhrase and sRemainderPhrase ~= "" then
						sRemainderPhrase = StringManager.trim(sRemainderPhrase);
						table.insert(aRemainder, sRemainderPhrase);
					end
					nStartRemainderPhrase = i + 1;
				elseif sCheck == "(" then
					while i < #sRemainder do
						if sRemainder:sub(i, i) == ")" then
							break;
						end
						i = i + 1;
					end
				elseif sCheck == "[" then
					while i < #sRemainder do
						if sRemainder:sub(i, i) == "]" then
							break;
						end
						i = i + 1;
					end
				end
				i = i + 1;
			end
			local sRemainderPhrase = sRemainder:sub(nStartRemainderPhrase, #sRemainder);
			if sRemainderPhrase and sRemainderPhrase ~= "" then
				sRemainderPhrase = StringManager.trim(sRemainderPhrase);
				table.insert(aRemainder, sRemainderPhrase);
			end
		end
	end

	return {
		type = sType or "",
		mod = nMod,
		dice = aDice,
		remainder = aRemainder,
		original = StringManager.trim(s),
	};
end

function checkConditional(rActor, nodeEffect, aConditions, rTarget, aIgnore)
	local bReturn = true;

	if not aIgnore then
		aIgnore = {};
	end
	table.insert(aIgnore, DB.getPath(nodeEffect));

	for _,v in ipairs(aConditions) do
		local sLower = v:lower();
		if StringManager.contains(DataCommon.conditions, sLower) then
			if not EffectManagerGURPS4e.checkConditionalHelper(rActor, sLower, rTarget, aIgnore) then
				bReturn = false;
				break;
			end
		elseif StringManager.contains(DataCommon.conditionaltags, sLower) then
			if not EffectManagerGURPS4e.checkConditionalHelper(rActor, sLower, rTarget, aIgnore) then
				bReturn = false;
				break;
			end
		else
		end
	end

	table.remove(aIgnore);

	return bReturn;
end

function checkConditionalHelper(rActor, sEffect, rTarget, aIgnore)
	if not rActor then
		return false;
	end

	for _,v in ipairs(DB.getChildList(ActorManager.getCTNode(rActor), "effects")) do
		local nActive = DB.getValue(v, "isactive", 0);
		if nActive ~= 0 and not StringManager.contains(aIgnore, DB.getPath(v)) then
			-- Parse each effect label
			local sLabel = DB.getValue(v, "label", "");
			local aEffectComps = EffectManager.parseEffect(sLabel);

			-- Iterate through each effect component looking for a type match
			for _,sEffectComp in ipairs(aEffectComps) do
				local rEffectComp = EffectManagerGURPS4e.parseEffectComp(sEffectComp);

				-- CHECK CONDITIONALS
				if rEffectComp.type == "IF" then
					if not EffectManagerGURPS4e.checkConditional(rActor, v, rEffectComp.remainder, nil, aIgnore) then
						break;
					end
				elseif rEffectComp.type == "IFT" then
					if not rTarget then
						break;
					end
					if not EffectManagerGURPS4e.checkConditional(rTarget, v, rEffectComp.remainder, rActor, aIgnore) then
						break;
					end

				-- CHECK FOR AN ACTUAL EFFECT MATCH
				elseif rEffectComp.original:lower() == sEffect then
					if EffectManager.isTargetedEffect(v) then
						if EffectManager.isEffectTarget(v, rTarget) then
							return true;
						end
					else
						return true;
					end
				end
			end
		end
	end

	return false;
end