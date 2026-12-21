--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tDefenseLabels = { dodge = "Dodge", parry = "Parry", block = "Block" };
local _tParryFlagWords = { F = "fencing", U = "unbalanced" };

function onInit()
	for sType in pairs(_tDefenseLabels) do
		ActionsManager.registerTargetingHandler(sType, ActionDefense.getTargeting);
		ActionsManagerGURPS4e.registerRollHandlers(sType, ActionDefense.modRoll, ActionDefense.onRoll);
	end
end

function getTargeting(rSource, tGroups, tRolls)
	local rTarget = #tGroups == 1 and #tGroups[1] == 1 and tGroups[1][1] or nil;
	local rRoll = tRolls and tRolls[1];
	if rRoll and rRoll.bDefensePrompt then
		-- A later prompt can be answered before an earlier attack from the same opponent.
		rRoll.bDefensePrompt = nil;
	elseif rRoll and not rRoll.sPendingDefense then
		-- Keep the original attack even if another arrives while the roll is held.
		local rAttacker, sKey = DefenseQueueManager.getSheetAttack(rSource, rTarget);
		rRoll.sDefenseAttack = sKey;
		rTarget = rTarget or rAttacker;
	end
	return rTarget and { { rTarget } } or {};
end

--
-- Rolls
--

local function buildRoll(sType, sTargetDesc, nTarget, sWeapon, sMode)
	local rRoll = ActionsManagerGURPS4e.build3d6Roll(sType, nil, sTargetDesc, nTarget);
	rRoll.sWeapon = sWeapon;
	rRoll.sMode = sMode;
	return rRoll;
end

function getRoll(sType, nTarget)
	return buildRoll(sType, _tDefenseLabels[sType], nTarget);
end

function getParryTarget(sParry, nLevel)
	local s = StringManager.trim(tostring(sParry or ""));
	local sSign, sNumber, sSeparator, sFlags = s:match("^([%+%-]?)%s*(%d+)(%s*)(%a*)$");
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

local function getParrySkill(nodeMode)
	local _, sSkill = CharCombatManager.getWeaponSkillLevel(CharCombatManager.getModeActor(nodeMode), DB.getValue(nodeMode, "skill", ""));
	if EffectManagerGURPS4e.getAttributeTag(sSkill) then
		return nil;
	end
	return sSkill;
end

-- The tracker displays the base score without needing a skill or dice.
function getWeaponParryScore(nodeMode)
	local nParry, sFlags = ActionDefense.getParryTarget(DB.getValue(nodeMode, "parry", ""), DB.getValue(nodeMode, "level", 0));
	if nParry then
		return tostring(nParry) .. sFlags, sFlags;
	end
end

function getWeaponParryRoll(nodeMode, sWeapon)
	local sScore, sFlags = ActionDefense.getWeaponParryScore(nodeMode);
	if not sScore then
		return;
	end
	local sMode = DB.getValue(nodeMode, "name", "");
	local rRoll = buildRoll("parry", sMode, sScore, sWeapon or DB.getValue(DB.getChild(nodeMode, "..."), "name", ""), sMode);
	rRoll.sParryFlags = sFlags;
	rRoll.sSkill = getParrySkill(nodeMode);
	return rRoll;
end

--
-- Effects
--

function getEffectQuery(sType, rRoll)
	local tDescriptors = { "defense", sType };
	if rRoll then
		for _,sField in ipairs({ "sWeapon", "sMode", "sSkill" }) do
			table.insert(tDescriptors, rRoll[sField] or "");
		end
		for sFlag,sWord in pairs(_tParryFlagWords) do
			if (rRoll.sParryFlags or ""):find(sFlag, 1, true) then
				table.insert(tDescriptors, sWord);
			end
		end
	end
	return { EffectManagerGURPS4e.TAG_CHECK, EffectManagerGURPS4e.TAG_DEFENSE }, tDescriptors;
end

function modRoll(rSource, rTarget, rRoll)
	ActionsManagerGURPS4e.markHiddenGMDice(rRoll);
	if not rTarget and not rRoll.sPendingDefense then
		-- Previews and tower rolls can bypass the targeting handler.
		rTarget, rRoll.sDefenseAttack = DefenseQueueManager.getSheetAttack(rSource);
	end
	local tTags, tDescriptors = ActionDefense.getEffectQuery(rRoll.sType, rRoll);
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

local function outputDefenseMessage(rSource, rTarget, rRoll)
	local rMessage = ActionsManagerGURPS4e.createSuccessMessage(rSource, rTarget, rRoll, getDefenseLabel(rRoll), ActionsManagerGURPS4e.getTargetFlag(rRoll));
	ActionsManagerGURPS4e.outputRollMessage(rRoll, rMessage);
end

function onRoll(rSource, rTarget, rRoll)
	if not rSource then
		return;
	end

	RollPresentationManager.present("defense", outputDefenseMessage, rSource, rTarget, rRoll);
	DefenseQueueManager.onDefenseResult(rSource, rRoll);
end
