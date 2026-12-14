--
-- Please see the license.html file included with this distribution for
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

-- Return nil for unhandled sheet drops so parent controls can process them.
function handleDrop(nodeActor, draginfo, sDestination)
	if not draginfo.isType("shortcut") then
		return;
	end
	if sDestination == "traits" then
		return CharManager.addTrait(nodeActor, draginfo.getDatabaseNode());
	end
	local sAbilityCheck = _tAbilityChecks[sDestination];
	if sAbilityCheck then
		local nodeRecord = draginfo.getDatabaseNode();
		if LibraryDataGURPS4e[sAbilityCheck](nodeRecord) then
			return CharManager.addAbility(nodeActor, nodeRecord);
		end
		return;
	end
	local _, sRecord = draginfo.getShortcutData();
	local sCombatCheck = _tCombatChecks[sDestination];
	if (sDestination == "combat" and matchesAny(sRecord, _tCombatChecks)) or
			(sCombatCheck and LibraryDataGURPS4e[sCombatCheck](sRecord)) then
		-- CoreRPG inserts into inventory and invokes the registered character callbacks.
		return ItemManager.handleAnyDrop(nodeActor, draginfo);
	end
end

-- NPCs store combat entries directly. The NPC main tab consumes all shortcuts.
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
			CharManager.addTrait(nodeActor, draginfo.getDatabaseNode());
		end
		return true;
	end
	if sDestination == "abilities" and matchesAny(sRecord, _tAbilityChecks) then
		return CharManager.addAbility(nodeActor, draginfo.getDatabaseNode());
	end
	return false;
end
