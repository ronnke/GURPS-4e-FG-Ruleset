function onInit()
	-- CoreRPG's default token health info (ActorHealthManager.getTokenHealthInfo) reads the GURPS
	-- status through the onActorGetHealthStatus hook and its colour from the registered status colours
	-- (see ActorManagerGURPS4e.onInit).
	TokenManager.addDefaultHealthFeatures(nil, {"injury", "fatigue"});

	-- CoreRPG's default effect icons: condition, bonus and other icons from DataCommon, with IF:/IFT:
	-- handled by CoreRPG's effect queries.
	TokenManager.addDefaultEffectFeatures();
end


--
-- Distance
--

-- Distance between two tokens on the same map, in map units, and whether they are adjacent.
-- Nil when a token is missing or they are on different maps. Uses Token.getDistanceBetween (as
-- CoreRPG's ActorManager.getDistanceBetween does), so no image window has to be opened.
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

-- Distance between two actors' tokens (see getDistance), and the map's distance suffix ("ft", "yd",
-- "m" and so on; "" when the map sets none).
function getDistanceBetween(rSource, rTarget)
	local tokenSource = ActorManager.getToken(rSource);
	local nDistance, bAdjacent = TokenManagerGURPS4e.getDistance(tokenSource, ActorManager.getToken(rTarget));
	if not nDistance then
		return nil;
	end
	local _, sUnits = TokenManager.getImageGridUnits(tokenSource);
	return nDistance, bAdjacent, StringManager.trim(sUnits or ""):lower();
end

