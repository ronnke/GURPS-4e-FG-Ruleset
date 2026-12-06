--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tDefenseLabels = { dodge = "Dodge", parry = "Parry", block = "Block" };

function onInit()
	for sType in pairs(_tDefenseLabels) do
		ActionsManager.registerTargetingHandler(sType, ActionDefense.getTargeting);
		ActionsManager.registerModHandler(sType, ActionDefense.modRoll);
		ActionsManager.registerResultHandler(sType, ActionDefense.onRoll);
	end
end

-- One defense is rolled against one attacker. With an ambiguous selection, roll without an attacker.
function getTargeting(_, tGroups)
	if (#tGroups == 1) and (#tGroups[1] == 1) then
		return tGroups;
	end
	return {};
end

--
-- Rolls
--

local function buildRoll(sType, sTargetDesc, nTarget, sWeapon, sMode)
	return {
		sType = sType,
		sDesc = "[" .. sType:upper() .. "]",
		aDice = { "d6", "d6", "d6" },
		nMod = 0,
		sWeapon = sWeapon,
		sMode = sMode,
		sTargetDesc = sTargetDesc,
		nTarget = nTarget,
	};
end

function getRoll(sType, nTarget)
	return buildRoll(sType, _tDefenseLabels[sType], nTarget);
end

-- Zero and signed values modify 3 + half skill. Unsigned positive values are fixed scores.
function getParryTarget(sParry, nLevel)
	local s = StringManager.trim(tostring(sParry or ""));
	local sSign, sNumber, sSeparator, sFlags = s:match("^([%+%-]?)%s*(%d+)(%s*)(%a*)$");
	-- Existing modes may have a space before the F or U flag.
	if not sNumber or (sSeparator ~= "" and sFlags:find("[^FfUu]")) then
		return nil, "";
	end
	sFlags = sFlags:upper();
	local nValue = tonumber(sNumber) or 0;
	if sSign == "" and nValue > 0 then
		return nValue, sFlags;
	end
	if sSign == "-" then
		nValue = -nValue;
	end
	return 3 + math.floor((tonumber(nLevel) or 0) / 2) + nValue, sFlags;
end

function getWeaponParryRoll(nodeMode)
	local nParry, sFlags = ActionDefense.getParryTarget(DB.getValue(nodeMode, "parry", ""), DB.getValue(nodeMode, "level", 0));
	if not nParry then
		return nil;
	end
	local sMode = DB.getValue(nodeMode, "name", "");
	return buildRoll("parry", sMode, tostring(nParry) .. sFlags, DB.getValue(DB.getChild(nodeMode, "..."), "name", ""), sMode);
end

--
-- Effects: DEF from the defender, @DEF from the attacker
--

function getEffectQuery(sType, sWeapon, sMode)
	return { EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.TAG_DEFENSE }, { "defense", sType, sWeapon, sMode };
end

function modRoll(rSource, rTarget, rRoll)
	local tTags, tDescriptors = ActionDefense.getEffectQuery(rRoll.sType, rRoll.sWeapon, rRoll.sMode);
	ActionsManagerGURPS4e.applyEffectModifiers(rSource, rTarget, rRoll, tTags, tDescriptors, { EffectManagerGURPS4e.TAG_DEFENSE_AGAINST });
end

--
-- Results
--

local function getDefenseLabel(rRoll)
	local sWeapon, sDefense = rRoll.sWeapon or "", rRoll.sTargetDesc or "";
	if (sWeapon ~= "") and (sDefense ~= "") then
		return sWeapon .. "\n" .. sDefense;
	end
	return sWeapon .. sDefense;
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	local rMessage = ActionsManagerGURPS4e.createActionMessage(rSource, rRoll);
	ActionsManagerGURPS4e.setSuccessRollText(rMessage, rTarget, rRoll, getDefenseLabel(rRoll), ActionsManagerGURPS4e.getTargetFlag(rRoll));
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
	DefenseQueueManagerGURPS4e.onDefenseResult(rSource, rRoll);
end
