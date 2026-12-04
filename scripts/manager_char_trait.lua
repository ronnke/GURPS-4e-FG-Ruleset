--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local function getTraitList(nodeTrait)
	if LibraryDataGURPS4e.isAdvantage(nodeTrait) then
		return "traits.adslist";
	elseif LibraryDataGURPS4e.isPerk(nodeTrait) then
		return "traits.perkslist";
	elseif LibraryDataGURPS4e.isDisadvantage(nodeTrait) then
		return "traits.disadslist";
	elseif LibraryDataGURPS4e.isQuirk(nodeTrait) then
		return "traits.quirkslist";
	elseif LibraryDataGURPS4e.isFeature(nodeTrait) then
		return "traits.featureslist";
	end
	return nil;
end

function addTrait(nodeChar, nodeTrait)
	if not nodeChar or not nodeTrait then
		return false;
	end
	local sList = getTraitList(nodeTrait);
	if not sList or not ActorManager.getCreatureNode(nodeChar) then
		return false;
	end

	if ActorManager.isRecordType(nodeChar, "npc") then
		local sTraits = DB.getValue(nodeChar, "traits.description", "");
		if sTraits ~= "" then
			sTraits = sTraits .. ", ";
		end
		DB.setValue(nodeChar, "traits.description", "string", sTraits .. DB.getValue(nodeTrait, "name", ""));
		return true;
	end

	if ActorManager.isPC(nodeChar) then
		local nodeNewTrait = DB.createChild(DB.createChild(nodeChar, sList));
		DB.setValue(nodeNewTrait, "type", "string", DB.getValue(nodeTrait, "type", ""));
		DB.setValue(nodeNewTrait, "subtype", "string", DB.getValue(nodeTrait, "subtype", ""));
		DB.setValue(nodeNewTrait, "name", "string", DB.getValue(nodeTrait, "name", ""));
		DB.setValue(nodeNewTrait, "points", "number", DB.getValue(nodeTrait, "points", 0));
		DB.setValue(nodeNewTrait, "page", "string", DB.getValue(nodeTrait, "page", ""));
		DB.setValue(nodeNewTrait, "text", "formattedtext", DB.getValue(nodeTrait, "text", ""));
		return true;
	end

	return false;
end
