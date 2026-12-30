--
-- Please see the license.txt file included with this distribution for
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
local _tAttributeNames = { ["WILL"] = "Will", ["PER"] = "Per" };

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
	local nMultiple = EffectQueryManagerGURPS4e.getHitPointsMultiple(sCheck);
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

function getAttributeName(sAttribute)
	local sTag = EffectQueryManagerGURPS4e.getAttributeTag(sAttribute);
	return _tAttributeNames[sTag or ""] or sTag;
end

function hasQueriedPart(tCheckData)
	local tEffectData = tCheckData.tEffectsData[tCheckData.nEffectCheck];
	local sText = tCheckData.bFullText and tCheckData.sEffectTag:lower();
	for _,tCompData in ipairs(EffectManager.parseEffectComps(tEffectData)) do
		if tCheckData.bFullText then
			if tCompData.original:lower() == sText then
				return EffectQueryManagerGURPS4e.checkPartCondition(tCompData, tEffectData, tCheckData);
			end
		elseif tCompData.type == tCheckData.sEffectTag then
			return true;
		end
	end
	return false;
end

function checkPartCondition(tCompData, tEffectData, tCheckData)
	local tCondition = tCompData and tCompData.tCondition;
	if not tCondition then
		return true;
	elseif tCompData.sError or tCheckData.bSkipConditionals then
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
	if tCompData.sSet and not EffectAmountManager.getCompSetValue(tCompData, EffectAmountManager.getSetActor(tCompData.type, tCheckData.rActor, tCheckData.rTarget)) then
		return false;
	end
	return EffectSyntaxManager.matchGroups(tCompData.tGroups or {}, tDescriptors, ActorManager.isEqual(tCheckData.rActor, tCheckData.rTarget));
end

function getEffectModifier(rActor, sTag, tDescriptors, rTarget, tExtra)
	if not rActor or ((sTag or "") == "") then
		return 0, 0;
	end
	local tData = EffectManagerGURPS4e.buildQueryData(tDescriptors, rTarget, tExtra);
	local nMod, nCount = EffectManager.getBonusMod(rActor, sTag, tData);
	EffectManagerGURPS4e.spendQueryUses(tData);
	return nMod, nCount;
end

function getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)
	if not rActor or ((sTag or "") == "") then
		return {};
	end
	local tData = EffectManagerGURPS4e.buildQueryData(tDescriptors, rTarget, tExtra);
	local tComps = EffectManager.getCompsDataByTag(rActor, sTag, tData);
	EffectManagerGURPS4e.spendQueryUses(tData);
	return tComps;
end

function getEffectAmounts(rActor, sTag, tDescriptors, rTarget, tExtra, tAmounts, fnSkip)
	tAmounts = tAmounts or { tAdd = {}, nAdd = 0, tMult = {}, nMult = 1, nCount = 0 };
	for _,tComp in ipairs(EffectQueryManagerGURPS4e.getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)) do
		if not (fnSkip and fnSkip(tComp)) then
			tAmounts.nCount = tAmounts.nCount + 1;
			if tComp.bDisabled then
				tAmounts.bDisabled = true;
			elseif tComp.sSet then
				local nSet = EffectAmountManager.getCompSetValue(tComp, EffectAmountManager.getSetActor(sTag, rActor, rTarget));
				nSet = EffectAmountManager.roundValue(nSet, tComp.sRound);
				if not tAmounts.nSet or (nSet < tAmounts.nSet) then
					tAmounts.nSet, tAmounts.tSetComp = nSet, tComp;
				end
			elseif tComp.nMult then
				table.insert(tAmounts.tMult, tComp);
				tAmounts.nMult = tAmounts.nMult * tComp.nMult;
				tAmounts.sMultRound = EffectAmountManager.pickRounding(tAmounts.sMultRound, tComp.sRound);
			else
				table.insert(tAmounts.tAdd, tComp);
				tAmounts.nAdd = tAmounts.nAdd + (tComp.mod or 0);
				tAmounts.sAddRound = EffectAmountManager.pickRounding(tAmounts.sAddRound, tComp.sRound);
			end
		end
	end
	return tAmounts;
end

--
-- Limited uses
--

function recordUses(tQuery, tUses)
	for nEffect,tMatch in pairs(tQuery.tMatch) do
		EffectQueryManagerGURPS4e.recordEffectUse(tUses, tQuery.rActor, tQuery.tEffectsData[nEffect].node, tMatch);
	end
end

function recordEffectUse(tUses, rActor, nodeEffect, tMatch)
	if #tMatch == 0 then
		return;
	end
	local tUse = tUses[nodeEffect] or { tParts = {}, tActors = {} };
	tUses[nodeEffect] = tUse;
	tUse.tActors[ActorManager.getCTNodeName(rActor)] = true;
	for _,nPart in ipairs(tMatch) do
		tUse.tParts[nPart] = true;
	end
end

function spendUses(tUses)
	for nodeEffect,tUse in pairs(tUses) do
		EffectQueryManagerGURPS4e.spendEffectParts(nodeEffect, tUse.tParts);
	end
end

function spendEffectParts(nodeEffect, tParts)
	if EffectOngoingManager.isTurnSkipped(nodeEffect) then
		return;
	end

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
	if not ActorManager.getCTNode(rActor) then
		return nil;
	end
	local tAmounts = EffectQueryManagerGURPS4e.getEffectAmounts(rActor, EffectManagerGURPS4e.TAG_MOVE, { "move" }, nil, { bIgnoreExpire = true });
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
	return tostring(math.max(0, EffectAmountManager.getAmountsValue(StringManagerGURPS4e.toNumber(sMove, 0), tAmounts))), true;
end

function getEffectDefense(rActor, sDefense, nValue)
	if not rActor or not ActorManager.getCTNode(rActor) then
		return nValue, false;
	end
	local tTags, tDescriptors = ActionDefense.getEffectQuery(sDefense);
	local tAmounts = nil;
	for _,sTag in ipairs(tTags) do
		tAmounts = EffectQueryManagerGURPS4e.getEffectAmounts(rActor, sTag, tDescriptors, nil, { bIgnoreExpire = true }, tAmounts);
	end
	if tAmounts.nCount <= 0 then
		return nValue, false;
	end
	return EffectAmountManager.getAmountsValue(nValue, tAmounts), true;
end

function getEffectMoveText(rActor, sMove)
	local tAmounts = getMoveAmounts(rActor);
	if not tAmounts then
		return sMove, false;
	end
	local sResult = tostring(sMove or ""):gsub("%d+%.?%d*", function(sNumber)
		local sWhole, sAfter = sNumber:match("^(%d+)(%.?)$");
		if sWhole then
			return tostring(math.max(0, EffectAmountManager.getAmountsValue(tonumber(sWhole) or 0, tAmounts))) .. sAfter;
		end
		local nValue = (tAmounts.nSet or tonumber(sNumber) or 0) * tAmounts.nMult + tAmounts.nAdd;
		return string.format("%g", math.floor(math.max(0, nValue) * 1000 + 0.5) / 1000);
	end);
	return sResult, true;
end

-- Returns the Reach after effects, then the Reach on the sheet
function getEffectReach(rActor, tDescriptors, rTarget, tExtra)
	local nReach = CombatManagerGURPS4e.getReach(rActor);
	local tAmounts = EffectQueryManagerGURPS4e.getEffectAmounts(rActor, EffectManagerGURPS4e.TAG_REACH, tDescriptors, rTarget, tExtra);
	return math.max(0, EffectAmountManager.getAmountsValue(nReach, tAmounts)), nReach;
end

-- Returns the Reach that tooltips and the circle around a token show
function getDisplayReach(rActor)
	local nReach = EffectQueryManagerGURPS4e.getEffectReach(rActor, { "melee" }, nil, { bIgnoreExpire = true });
	return nReach;
end

-- Returns whether effects make Move, the defenses, then Reach, depend on one of the named scores or, with bConditions, on a condition
function getDependentValues(rActor, tScores, bConditions)
	local bMove, bDefenses, bReach = false, false, false;
	for _,tEffectData in ipairs(ActorEffectManager.getEffectsData(rActor, { bIncludeGlobal = true })) do
		local bGated = false;
		for _,tCompData in ipairs(EffectManager.parseEffectComps(tEffectData)) do
			bGated = bGated or (bConditions and StringManager.contains({ "IF", "ELSEIF" }, tCompData.type));
			if bGated or (bConditions and tCompData.tCondition) or EffectAmountManager.hasScoreName(tCompData, tScores) then
				bMove = bMove or (tCompData.type == EffectManagerGURPS4e.TAG_MOVE);
				bReach = bReach or (tCompData.type == EffectManagerGURPS4e.TAG_REACH);
				bDefenses = bDefenses or StringManager.contains({ EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.TAG_DEFENSE }, tCompData.type);
			end
		end
	end
	return bMove, bDefenses, bReach;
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
	for _,tComp in ipairs(EffectQueryManagerGURPS4e.getEffectComps(rActor, EffectManagerGURPS4e.TAG_IMMUNE, tDescriptors, rSource, { bIgnoreExpire = true })) do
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
		if EffectQueryManager.isFollowOnCompData(tCompData) then
			break;
		end
		if (tCompData.type or "") == "" then
			local sName = StringManager.trim(sComp):lower();
			if sName ~= "" then
				table.insert(tNames, sName);
			end
		end
	end
	return tNames;
end

-- Adds "stunned" for physical stun, and so on. Returns the names as a set.
function addConditionAliases(tNames)
	local tNameSet = EffectSyntaxManager.buildDescriptorSet(tNames).tAll;
	for sAlias,tAliased in pairs(DataCommon.conditionaliases) do
		for _,s in ipairs(tAliased) do
			if tNameSet[s:lower()] then
				table.insert(tNames, sAlias:lower());
				tNameSet[sAlias:lower()] = true;
				break;
			end
		end
	end
	return tNameSet;
end

-- Returns whether the effect is refused, and the effect that refuses it
function isImmuneToEffect(rActor, rEffect, nodeIgnore)
	if not rActor or not rEffect then
		return false;
	end
	local tNames = EffectQueryManagerGURPS4e.getEffectNames(rEffect.sName);
	if #tNames == 0 then
		return false;
	end
	local tNameSet = EffectQueryManagerGURPS4e.addConditionAliases(tNames);
	local rSource = ((rEffect.sSource or "") ~= "") and EffectManager.getSourceActor(rEffect) or nil;
	local tExtra = { bIgnoreExpire = true, tEffectsIgnore = { nodeIgnore } };
	for _,tCompData in ipairs(EffectQueryManagerGURPS4e.getEffectComps(rActor, EffectManagerGURPS4e.TAG_IMMUNE, tNames, rSource, tExtra)) do
		for _,s in ipairs(tCompData.remainder or {}) do
			if tNameSet[StringManager.trim(s):lower()] then
				return true, tCompData.node;
			end
		end
	end
	return false;
end
