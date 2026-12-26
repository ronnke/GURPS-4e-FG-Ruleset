--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _fnGetEffectInfo;

function onInit()
	TokenManager.addDefaultHealthFeatures(nil, { "injury", "hps", "fatigue", "fps" });
	_fnGetEffectInfo = TokenManager.getDefaultEffectInfoFunction();
	TokenManager.addDefaultEffectFeatures(TokenManagerGURPS4e.getEffectInfo);

	CombatManager.addAllCombatantFieldChangeHandler("injury", "onUpdate", TokenManagerGURPS4e.onHitPointsChanged);
	CombatManager.addAllCombatantFieldChangeHandler("attributes.hitpoints", "onUpdate", TokenManagerGURPS4e.onHitPointsChanged);
	DB.addHandler("charsheet.*.attributes.injury", "onUpdate", TokenManagerGURPS4e.onHitPointsChanged);
	DB.addHandler("charsheet.*.attributes.hitpoints", "onUpdate", TokenManagerGURPS4e.onHitPointsChanged);
end

function onHitPointsChanged(nodeField)
	local nodeActor = DB.getParent(nodeField);
	if DB.getName(nodeActor) == "attributes" then
		nodeActor = DB.getParent(nodeActor);
	end
	local nodeCT = ActorManager.getCTNode(nodeActor);
	if nodeCT and DB.getChildCount(nodeCT, "effects") > 0 then
		ActorDisplayManager.updateCTEffects(nodeCT);
	end
end

local function hasInlineCondition(nodeEffect)
	for _,tCompData in ipairs(EffectIndexManager.getEffectCompsData(nodeEffect)) do
		if tCompData.tCondition then
			return true;
		end
	end
	return false;
end

local function hasVisiblePart(rActor, nodeEffect)
	local tEffectData = EffectIndexManager.getEffectData(nodeEffect);
	local tCheckData = { rActor = rActor, bIgnoreExpire = true };
	for _,tCompData in ipairs(EffectQueryManager.getActiveEffectCompsData(rActor, nodeEffect)) do
		if EffectQueryManagerGURPS4e.checkPartCondition(tCompData, tEffectData, tCheckData) then
			return true;
		end
	end
	return false;
end

function getEffectInfo(nodeCT, ...)
	local tIcons = _fnGetEffectInfo(nodeCT, ...);
	local rActor = ActorManager.resolveActor(nodeCT);
	for i = #tIcons, 1, -1 do
		local nodeEffect = tIcons[i].node;
		if nodeEffect and hasInlineCondition(nodeEffect) and not hasVisiblePart(rActor, nodeEffect) then
			table.remove(tIcons, i);
		end
	end
	return tIcons;
end

function getDistance(tokenSource, tokenTarget)
	if not tokenSource or not tokenTarget then
		return nil;
	end
	if DB.getPath(tokenSource.getContainerNode()) ~= DB.getPath(tokenTarget.getContainerNode()) then
		return nil;
	end

	local nDistance = Token.getDistanceBetween(tokenSource, tokenTarget);
	if not nDistance then
		return nil;
	end
	local nAdjacentThreshold = math.max(Interface.getDistanceDiagMult(), 1);
	return nDistance, nDistance <= nAdjacentThreshold;
end

function getDistanceBetween(rSource, rTarget)
	local tokenSource = ActorManager.getToken(rSource);
	local nDistance, bAdjacent = TokenManagerGURPS4e.getDistance(tokenSource, ActorManager.getToken(rTarget));
	if not nDistance then
		return nil;
	end
	local _, sUnits = TokenManager.getImageGridUnits(tokenSource);
	return nDistance, bAdjacent, StringManager.trim(sUnits or ""):lower();
end
