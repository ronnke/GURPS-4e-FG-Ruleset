-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--


function onDrop(x, y, draginfo)
	if WindowManager.getReadOnlyState(getDatabaseNode()) then
		return true;
	end

	if not draginfo.isType("shortcut") then
		return false;
	end

	local nodeItem = draginfo.getDatabaseNode();
	local nodeNPC = getDatabaseNode();
	local bAdded = false;

	-- The entries are built the same way as on a character sheet (CharCombatManager), without the
	-- inventory link.
	if LibraryDataGURPS4e.isMeleeWeapon(nodeItem) then
		bAdded = CharCombatManager.addMeleeEntry(nodeNPC, nodeItem, false) or bAdded;
	end
	if LibraryDataGURPS4e.isRangedWeapon(nodeItem) then
		bAdded = CharCombatManager.addRangedEntry(nodeNPC, nodeItem, false) or bAdded;
	end
	if LibraryDataGURPS4e.isDefense(nodeItem) then
		bAdded = CharCombatManager.addDefenseEntry(nodeNPC, nodeItem, false) or bAdded;
	end

	return bAdded;
end
