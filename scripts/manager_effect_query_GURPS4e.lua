--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tAttributeTags = {
	["st"] = "ST", ["strength"] = "ST",
	["dx"] = "DX", ["dexterity"] = "DX",
	["iq"] = "IQ", ["intelligence"] = "IQ",
	["ht"] = "HT", ["health"] = "HT",
	["will"] = "WILL", ["willpower"] = "WILL",
	["per"] = "PER", ["perception"] = "PER",
};

--
-- Conditions and filters
--

function getHealthStatusNames()
	return {
		ActorManagerGURPS4e.STATUS_HEALTH_HEALTHY, ActorManagerGURPS4e.STATUS_HEALTH_GOOD,
		ActorManagerGURPS4e.STATUS_HEALTH_FAIR, ActorManagerGURPS4e.STATUS_HEALTH_SERIOUS,
		ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL, ActorManagerGURPS4e.STATUS_HEALTH_DEAD,
		ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED,
	};
end

function getHitPointsMultiple(s)
	local sNumber = StringManager.trim(s or ""):lower():match("^%-%s*(%d*%.?%d+)%s*[x%*]?%s*hp$");
	return tonumber(sNumber or "");
end

function onHitPointsCheck(rActor, sCheck)
	local nMultiple = EffectManagerGURPS4e.getHitPointsMultiple(sCheck);
	if not rActor or not nMultiple then
		return false;
	end
	local nHP = ActorManagerGURPS4e.getHitPoints(rActor);
	if nHP <= 0 then
		return false;
	end
	return ActorManagerGURPS4e.getInjury(rActor) >= ((nMultiple + 1) * nHP);
end

function onStatusCheck(rActor, sCheck)
	local sCheckLower = StringManager.trim(sCheck or ""):lower();
	if sCheckLower == "" then
		return false;
	end
	local nPercent, sStatus = ActorManagerGURPS4e.getInjuryPercent(rActor);
	if sCheckLower == "wounded" then
		return (nPercent > 0);
	end
	return (sCheckLower == (sStatus or ""):lower());
end

function getAttributeTag(sAttribute)
	return _tAttributeTags[StringManager.trim(sAttribute or ""):lower()];
end

local function hasDescriptor(tDescriptors, sWord)
	if sWord:match("^%b()$") and tDescriptors[StringManager.trim(sWord:sub(2, -2))] then
		return true;
	end
	return tDescriptors[sWord] == true;
end

local function matchCommaName(tDescriptors, tFilters)
	local sFilters = string.format(", %s,", table.concat(tFilters, ", ")):lower();
	for sName in pairs(tDescriptors) do
		if sName:find(",", 1, true) then
			local sFilter = sName:gsub("%s*,%s*", ", ") .. ",";
			if sFilters:find(", !" .. sFilter, 1, true) then
				return true, true;
			elseif sFilters:find(", " .. sFilter, 1, true) then
				return true, false;
			end
		end
	end
	return false, false;
end

function checkPartCondition(tCompData, tEffectData, tCheckData)
	local tCondition = tCompData and tCompData.tCondition;
	if not tCondition then
		return true;
	elseif tCheckData.bSkipConditionals then
		return false;
	end
	local rActor, rOther = tCheckData.rActor, tCheckData.rTarget;
	if tCondition.type == "IFT" then
		rActor, rOther = rOther, rActor;
	end
	if not rActor then
		return StringManager.startsWith(tCondition.sRemainder, "!");
	end
	tCheckData.rCondActor, tCheckData.rCondTarget, tCheckData.tCondIgnore = rActor, rOther, {};
	local bResult = EffectQueryManager.checkCondition(tCondition, tEffectData, tCheckData);
	tCheckData.rCondActor, tCheckData.rCondTarget, tCheckData.tCondIgnore = nil, nil, nil;
	return bResult;
end

function checkCompDescriptors(tCompData, tCheckData, tDescriptors)
	if not tCompData or tCompData.bUnresolved then
		return false;
	end
	local tFilters = tCompData.remainder or {};
	if tCompData.sSet then
		local nValue;
		nValue, tFilters = EffectManagerGURPS4e.getCompSetValue(tCompData, EffectManagerGURPS4e.getSetActor(tCompData.type, tCheckData.rActor, tCheckData.rTarget));
		if not nValue or (tCompData.tGroups and (#tFilters > 0)) then
			return false;
		end
	end
	if tCompData.tGroups then
		return EffectSyntaxManager.matchGroups(tCompData.tGroups, tDescriptors, ActorManager.isEqual(tCheckData.rActor, tCheckData.rTarget));
	end

	tDescriptors = tDescriptors.tAll;
	local bMatched, bExcluded = matchCommaName(tDescriptors, tFilters);
	if bExcluded then
		return false;
	end
	local bRequired = false;
	for _,s in ipairs(tFilters) do
		local sWord = StringManager.trim(s or ""):lower();
		local bNegated = StringManager.startsWith(sWord, "!");
		if bNegated then
			sWord = StringManager.trim(sWord:sub(2));
		end
		if sWord == "self" then
			if ActorManager.isEqual(tCheckData.rActor, tCheckData.rTarget) == bNegated then
				return false;
			end
		elseif sWord ~= "" then
			if bNegated then
				if hasDescriptor(tDescriptors, sWord) then
					return false;
				end
			else
				bRequired = true;
				bMatched = bMatched or hasDescriptor(tDescriptors, sWord);
			end
		end
	end
	return (not bRequired) or bMatched;
end

function getEffectModifier(rActor, sTag, tDescriptors, rTarget, tExtra)
	if not rActor or ((sTag or "") == "") then
		return 0, 0;
	end
	return EffectManager.getBonusMod(rActor, sTag, EffectManagerGURPS4e.buildQueryData(tDescriptors, rTarget, tExtra));
end

function getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)
	if not rActor or ((sTag or "") == "") then
		return {};
	end
	return EffectManager.getCompsDataByTag(rActor, sTag, EffectManagerGURPS4e.buildQueryData(tDescriptors, rTarget, tExtra));
end

function getEffectAmounts(rActor, sTag, tDescriptors, rTarget, tExtra, tAmounts, fnSkip)
	tAmounts = tAmounts or { tSet = {}, tAdd = {}, nAdd = 0, tMult = {}, nMult = 1, nCount = 0 };
	for _,tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)) do
		if not (fnSkip and fnSkip(tComp)) then
			if tComp.bDisabled then
				tAmounts.nCount = tAmounts.nCount + 1;
				tAmounts.bDisabled = true;
			elseif tComp.sSet then
				local nSet, _, sSum = EffectManagerGURPS4e.getCompSetValue(tComp, EffectManagerGURPS4e.getSetActor(sTag, rActor, rTarget));
				if nSet then
					nSet = EffectManagerGURPS4e.roundValue(nSet, tComp.sRound);
					tAmounts.nCount = tAmounts.nCount + 1;
					table.insert(tAmounts.tSet, tComp);
					if not tAmounts.nSet or (nSet < tAmounts.nSet) then
						tAmounts.nSet, tAmounts.tSetComp, tAmounts.sSetSum = nSet, tComp, sSum;
					end
				end
			elseif tComp.nMult then
				tAmounts.nCount = tAmounts.nCount + 1;
				table.insert(tAmounts.tMult, tComp);
				tAmounts.nMult = tAmounts.nMult * tComp.nMult;
				tAmounts.sMultRound = EffectManagerGURPS4e.pickRounding(tAmounts.sMultRound, tComp.sRound);
			else
				tAmounts.nCount = tAmounts.nCount + 1;
				table.insert(tAmounts.tAdd, tComp);
				tAmounts.nAdd = tAmounts.nAdd + (tComp.mod or 0);
				tAmounts.sAddRound = EffectManagerGURPS4e.pickRounding(tAmounts.sAddRound, tComp.sRound);
			end
		end
	end
	return tAmounts;
end

--
-- Limited uses
--

function recordUses(tCheckData, tUses)
	if tCheckData.bIgnoreExpire or (tCheckData.tTagOptions and tCheckData.tTagOptions.bIgnoreExpire) then
		return;
	end
	local sActor = ActorManager.getCTNodeName(tCheckData.rActor);
	for nEffect,tMatch in pairs(tCheckData.tMatch) do
		local nodeEffect = tCheckData.tEffectsData[nEffect].node;
		for _,nPart in ipairs(tMatch) do
			tUses[nodeEffect] = tUses[nodeEffect] or { tParts = {}, tActors = {} };
			tUses[nodeEffect].tParts[nPart] = true;
			tUses[nodeEffect].tActors[sActor] = true;
		end
	end
end

function spendUses(tUses)
	for nodeEffect,tUse in pairs(tUses) do
		EffectManagerGURPS4e.spendEffectParts(nodeEffect, tUse.tParts);
	end
end

function spendEffectParts(nodeEffect, tParts)
	local tOrder = {};
	for nPart in pairs(tParts) do
		table.insert(tOrder, nPart);
	end
	table.sort(tOrder, function(a, b) return a > b; end);

	local bEachPart = (DB.getValue(nodeEffect, "isactive", 0) == 1) and
			(EffectVarManager.getEffectVarFromNode(nodeEffect, "sApply", "") == "single");
	for i = 1, bEachPart and #tOrder or 1 do
		EffectManager.applyEffectExpiration(nodeEffect, tOrder[i]);
	end
end

--
-- Move and defenses after effects
--

local function getMoveAmounts(rActor)
	if not rActor or not ActorManager.getCTNode(rActor) then
		return nil;
	end
	local tAmounts = EffectManagerGURPS4e.getEffectAmounts(rActor, EffectManagerGURPS4e.TAG_MOVE, { "move" }, nil, { bIgnoreExpire = true });
	if tAmounts.nCount <= 0 then
		return nil;
	end
	return tAmounts;
end

function getEffectMove(rActor, sMove)
	local tAmounts = getMoveAmounts(rActor);
	if not tAmounts then
		return sMove, false;
	end
	return tostring(math.max(0, EffectManagerGURPS4e.getAmountsValue(StringManagerGURPS4e.toNumber(sMove, 0), tAmounts))), true;
end

function getEffectDefense(rActor, sDefense, nValue)
	if not rActor or not ActorManager.getCTNode(rActor) then
		return nValue, false;
	end
	local tTags, tDescriptors = ActionDefense.getEffectQuery(sDefense);
	local tAmounts = nil;
	for _,sTag in ipairs(tTags) do
		tAmounts = EffectManagerGURPS4e.getEffectAmounts(rActor, sTag, tDescriptors, nil, { bIgnoreExpire = true }, tAmounts);
	end
	if tAmounts.nCount <= 0 then
		return nValue, false;
	end
	return EffectManagerGURPS4e.getAmountsValue(nValue, tAmounts), true;
end

function getEffectMoveText(rActor, sMove)
	local tAmounts = getMoveAmounts(rActor);
	if not tAmounts then
		return sMove, false;
	end
	local sResult = tostring(sMove or ""):gsub("%d+%.?%d*", function(sNumber)
		local sWhole, sAfter = sNumber:match("^(%d+)(%.?)$");
		if sWhole then
			return tostring(math.max(0, EffectManagerGURPS4e.getAmountsValue(tonumber(sWhole) or 0, tAmounts))) .. sAfter;
		end
		local nValue = (tAmounts.nSet or tonumber(sNumber) or 0) * tAmounts.nMult + tAmounts.nAdd;
		return string.format("%g", math.floor(math.max(0, nValue) * 1000 + 0.5) / 1000);
	end);
	return sResult, true;
end

--
-- Immunity
--

local function hasOnlyExclusions(tFilters)
	for _,s in ipairs(tFilters) do
		if not StringManager.trim(s):match("^!") then
			return false;
		end
	end
	return #tFilters > 0;
end

function hasImmunity(rActor, tDescriptors, rSource)
	for _,tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, EffectManagerGURPS4e.TAG_IMMUNE, tDescriptors, rSource, { bIgnoreExpire = true })) do
		if not hasOnlyExclusions(tComp.remainder or {}) then
			return true;
		end
	end
	return false;
end

function getEffectNames(sEffect)
	local tNames = {};
	for _,sComp in ipairs(EffectManager.parseEffect(sEffect or "")) do
		local tCompData = EffectManager.parseEffectCompSimple(sComp);
		if (tCompData.type or "") == "" then
			local sName = StringManager.trim(sComp):lower();
			if sName ~= "" then
				table.insert(tNames, sName);
			end
		end
	end
	return tNames;
end

function isImmuneToEffect(rActor, rEffect)
	if not rActor or not rEffect then
		return false;
	end
	local tNames = EffectManagerGURPS4e.getEffectNames(rEffect.sName);
	if #tNames == 0 then
		return false;
	end
	local tNameSet = EffectManagerGURPS4e.buildDescriptorSet(tNames).tAll;
	for sAlias,tAliased in pairs(DataCommon.conditionaliases or {}) do
		for _,s in ipairs(tAliased) do
			if tNameSet[s:lower()] then
				table.insert(tNames, sAlias:lower());
				tNameSet[sAlias:lower()] = true;
				break;
			end
		end
	end
	local rSource = ((rEffect.sSource or "") ~= "") and EffectManager.getSourceActor(rEffect) or nil;
	for _,tCompData in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, EffectManagerGURPS4e.TAG_IMMUNE, tNames, rSource, { bIgnoreExpire = true })) do
		for _,s in ipairs(tCompData.remainder or {}) do
			if tNameSet[StringManager.trim(s):lower()] then
				return true;
			end
		end
	end
	return false;
end
