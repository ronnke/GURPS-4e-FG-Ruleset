function onInit()
	-- Reads the GURPS status and colour through the hooks set in ActorManagerGURPS4e.onInit.
	TokenManager.addDefaultHealthFeatures(nil, {"injury", "fatigue"});

	TokenManager.addDefaultEffectFeatures();
end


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

-- Also returns the map's distance suffix ("" when the map sets none).
function getDistanceBetween(rSource, rTarget)
	local tokenSource = ActorManager.getToken(rSource);
	local nDistance, bAdjacent = TokenManagerGURPS4e.getDistance(tokenSource, ActorManager.getToken(rTarget));
	if not nDistance then
		return nil;
	end
	local _, sUnits = TokenManager.getImageGridUnits(tokenSource);
	return nDistance, bAdjacent, StringManager.trim(sUnits or ""):lower();
end

