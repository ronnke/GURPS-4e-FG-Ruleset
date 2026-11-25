function onInit()
	TokenManager.addDefaultHealthFeatures(TokenManagerGURPS4e.getTokenHealthInfo, {"injury", "fatigue"});

	-- CoreRPG's default effect icons: condition, bonus and other icons from DataCommon, with IF:/IFT:
	-- handled by CoreRPG's effect queries.
	TokenManager.addDefaultEffectFeatures();
end

function getTokenHealthInfo(v)
	local nPercent, sStatus, sColor = ActorManagerGURPS4e.getInjuryStatus(v);
	return nPercent, sStatus, sColor;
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

-- Distance between two actors' tokens (see getDistance).
function getDistanceBetween(rSource, rTarget)
	return TokenManagerGURPS4e.getDistance(ActorManager.getToken(rSource), ActorManager.getToken(rTarget));
end


function getTokenDistance(ctrlImage, tokenSource, tokenTarget)
	if ctrlImage and tokenSource and tokenTarget then
		local nDistance = ctrlImage.getDistanceBetween(tokenSource, tokenTarget)
		local nAdjacentThreshold = math.max(Interface.getDistanceDiagMult(), 1)
		return nDistance, nDistance <= nAdjacentThreshold
	end
end
