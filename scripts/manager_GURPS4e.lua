--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

--
-- Names from earlier releases, kept for extensions
-- The ruleset itself calls the managers these forward to
--

function rollResult(nTotal, nTarget)
	return ActionsManagerGURPS4e.getRollResultText(nTotal, nTarget);
end

function calcRangeMod(nRange)
	return ActionRanged.getRangePenalty((tonumber(nRange) or 0) * GameSystem.getDistanceUnitsPerGrid());
end

function calcRangeModifier(nLength, sUnits)
	local nYardsPerUnit = ActionRanged.getYardsPerUnit(sUnits);
	if not nYardsPerUnit then
		return 0;
	end
	return ActionRanged.getRangePenalty((tonumber(nLength) or 0) * nYardsPerUnit);
end

function calcSizeModifierGridUnits(nSizeModifier)
	return CombatManagerGURPS4e.getSizeGridUnits(nSizeModifier);
end

function normalizeGURPSDice(sDice)
	return DiceManagerGURPS4e.normalizeDice(sDice);
end

function getItemThrust(nST)
	return DamageManagerGURPS4e.getThrust(nST);
end

function getItemSwing(nST)
	return DamageManagerGURPS4e.getSwing(nST);
end

function calculateRange(nST, sRange)
	return CharCombatManager.getRangeForST(nST, sRange);
end

function calculateDam(sBasicDamage, sDamage)
	return DamageManagerGURPS4e.addToBasicDamage(sBasicDamage, sDamage);
end

function getSkillType(sType)
	return CharAbilityManager.normalizeType(sType);
end

function getVehicleHP(nodeVehicle)
	return CombatManagerGURPS4e.getVehicleHP(nodeVehicle);
end

function strsplit(sDelimiterPattern, sText)
	if string.find("", sDelimiterPattern, 1) then
		error("delimiter matches empty string!");
	end

	local tParts = {};
	local nStart = 1;
	while true do
		local nFirst, nLast = string.find(sText, sDelimiterPattern, nStart);
		if not nFirst then
			table.insert(tParts, string.sub(sText, nStart));
			return tParts;
		end
		table.insert(tParts, string.sub(sText, nStart, nFirst - 1));
		nStart = nLast + 1;
	end
end
