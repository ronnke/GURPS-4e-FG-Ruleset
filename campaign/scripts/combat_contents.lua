--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onLockModeChanged(bReadOnly)
	self.updateVisibility(bReadOnly);
end
function updateVisibility(bReadOnly)
	local node = getDatabaseNode();
	if not node then
		return;
	end

	local bShowAll = not bReadOnly;
	meleecombat.setVisible(bShowAll or CharManager.hasMeleeWeapons(node));
	rangedcombat.setVisible(bShowAll or CharManager.hasRangedWeapons(node));
	defenses.setVisible(bShowAll or CharManager.hasDefenses(node));
end
