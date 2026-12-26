--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	ActorManager.getDistanceBetween = TokenManagerGURPS4e.getDistanceBetween;

	TokenManager.addDefaultHealthFeatures(nil, { "injury", "hps", "fatigue", "fps" });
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
	local tIcons = TokenManager.getEffectInfoDefault(nodeCT, ...);
	local rActor = ActorManager.resolveActor(nodeCT);
	for i = #tIcons, 1, -1 do
		local nodeEffect = tIcons[i].node;
		if nodeEffect and hasInlineCondition(nodeEffect) and not hasVisiblePart(rActor, nodeEffect) then
			table.remove(tIcons, i);
		end
	end
	return tIcons;
end

function roundDistance(nDistance)
	return math.floor((nDistance * 100) + 0.5) / 100;
end

-- Returns the distance between two tokens, then the effective range of a shot from the first at the second
function getTokenDistance(tokenSource, tokenTarget)
	local nodeImage = tokenSource and tokenSource.getContainerNode();
	if not nodeImage or not tokenTarget or (tokenTarget.getContainerNode() ~= nodeImage) then
		return nil;
	end
	local nSourceX, nSourceY = tokenSource.getPosition();
	local nTargetX, nTargetY = tokenTarget.getPosition();
	local nGround = Image.getDistanceBetween(nodeImage, { x = nSourceX, y = nSourceY }, { x = nTargetX, y = nTargetY });
	local nElevation = tokenTarget.getHeight() - tokenSource.getHeight();
	if nElevation ~= 0 then
		nElevation = nElevation / Image.getGridSize(nodeImage) * Image.getDistanceBaseUnits(nodeImage);
	end
	return TokenManagerGURPS4e.roundDistance(math.sqrt((nGround * nGround) + (nElevation * nElevation))),
			TokenManagerGURPS4e.roundDistance(ActionRanged.getEffectiveRange(nGround, nElevation));
end

-- Replaces ActorManager.getDistanceBetween
function getDistanceBetween(rSource, rTarget)
	return TokenManagerGURPS4e.getTokenDistance(ActorManager.getToken(rSource), ActorManager.getToken(rTarget));
end
