function onInit()
	-- CoreRPG's default token health info, which reads the GURPS status and colour through the hooks
	-- set in ActorManagerGURPS4e.onInit.
	TokenManager.addDefaultHealthFeatures(nil, {"injury", "fatigue"});

	-- CoreRPG's default effect icons, from DataCommon.
	TokenManager.addDefaultEffectFeatures();
end


--
-- Distance
--

-- Distance between two tokens on the same map, in map units, and whether they are adjacent.
-- nil when a token is missing or they are on different maps.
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

-- Distance between two actors' tokens, and the map's distance suffix ("" when the map sets none).
function getDistanceBetween(rSource, rTarget)
	local tokenSource = ActorManager.getToken(rSource);
	local nDistance, bAdjacent = TokenManagerGURPS4e.getDistance(tokenSource, ActorManager.getToken(rTarget));
	if not nDistance then
		return nil;
	end
	local _, sUnits = TokenManager.getImageGridUnits(tokenSource);
	return nDistance, bAdjacent, StringManager.trim(sUnits or ""):lower();
end

