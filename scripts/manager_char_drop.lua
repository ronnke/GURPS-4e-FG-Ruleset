--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _tAbilityChecks = { skill = "isSkill", spell = "isSpell", power = "isPower", other = "isOther" };
local _tCombatChecks = { melee = "isMeleeWeapon", ranged = "isRangedWeapon", defense = "isDefense" };

local function matchesAny(sRecord, tChecks)
	for _,sCheck in pairs(tChecks) do
		if LibraryDataGURPS4e[sCheck](sRecord) then
			return true;
		end
	end
	return false;
end

function handleDrop(nodeActor, draginfo, sDestination)
	if not draginfo.isType("shortcut") then
		return;
	end
	if sDestination == "traits" then
		return CharTraitManager.addTrait(nodeActor, draginfo.getDatabaseNode());
	end
	local sAbilityCheck = _tAbilityChecks[sDestination];
	if sAbilityCheck then
		local nodeRecord = draginfo.getDatabaseNode();
		if LibraryDataGURPS4e[sAbilityCheck](nodeRecord) then
			return CharAbilityManager.addAbility(nodeActor, nodeRecord);
		end
		return;
	end
	-- The Combat tab of an NPC takes the drops on its sections
	if not ActorManager.isPC(nodeActor) then
		return;
	end
	local _, sRecord = draginfo.getShortcutData();
	local sCombatCheck = _tCombatChecks[sDestination];
	if (sDestination == "combat" and matchesAny(sRecord, _tCombatChecks)) or
			(sCombatCheck and LibraryDataGURPS4e[sCombatCheck](sRecord)) then
		return ItemManager.handleAnyDrop(nodeActor, draginfo);
	end
end

function handleNPCDrop(nodeActor, draginfo, sDestination, bReadOnly)
	if bReadOnly then
		return true;
	end
	if not draginfo.isType("shortcut") then
		if sDestination ~= "main" then
			return false;
		end
		return;
	end
	if sDestination == "combat" then
		return CharCombatManager.addItem(nodeActor, draginfo.getDatabaseNode(), false);
	end
	local sClass, sRecord = draginfo.getShortcutData();
	if sDestination == "main" then
		if (sClass == "reference_trait") or (sClass == "trait") then
			CharTraitManager.addTrait(nodeActor, draginfo.getDatabaseNode());
		end
		return true;
	end
	if sDestination == "abilities" and matchesAny(sRecord, _tAbilityChecks) then
		return CharAbilityManager.addAbility(nodeActor, draginfo.getDatabaseNode());
	end
	return false;
end
