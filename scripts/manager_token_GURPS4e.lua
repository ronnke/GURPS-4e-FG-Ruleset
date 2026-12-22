--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	TokenManager.addDefaultHealthFeatures(nil, { "injury", "hps", "fatigue", "fps" });
	TokenManager.addDefaultEffectFeatures();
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
