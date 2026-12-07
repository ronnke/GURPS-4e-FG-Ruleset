--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onDrop(_, _, draginfo)
	if WindowManager.getReadOnlyState(getDatabaseNode()) then
		return true;
	end
	if not draginfo.isType("shortcut") then
		return false;
	end

	return CharCombatManager.addItem(getDatabaseNode(), draginfo.getDatabaseNode(), false);
end
