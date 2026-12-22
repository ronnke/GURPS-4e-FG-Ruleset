--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local nodeRecord = getDatabaseNode();
	local bReadOnly = WindowManager.getReadOnlyState(nodeRecord);
	local bID = RecordDataManager.getIDState("item", nodeRecord);
	local bDefense = LibraryDataGURPS4e.isDefense(nodeRecord);
	local bMeleeWeapon = LibraryDataGURPS4e.isMeleeWeapon(nodeRecord);
	local bRangedWeapon = LibraryDataGURPS4e.isRangedWeapon(nodeRecord);

	-- Unidentified name and notes
	local bSection1 = WindowManagerGURPS4e.updateControls(self, { "nonid_name" }, bReadOnly, not Session.IsHost);
	bSection1 = WindowManagerGURPS4e.updateControls(self, { "nonid_notes" }, bReadOnly, not Session.IsHost and bID) or bSection1;
	divider1.setVisible(bSection1);

	divider2.setVisible(WindowManagerGURPS4e.updateControls(self, { "type", "subtype" }, bReadOnly));
	divider3.setVisible(WindowManagerGURPS4e.updateControls(self, { "tl", "cost", "weight", "lc" }, bReadOnly, not bID));

	-- Defense and weapon statistics
	local bSection4 = WindowManagerGURPS4e.updateControls(self, { "locations", "db", "dr", "drtypes", "don", "holdout" }, bReadOnly, not bID or not bDefense);
	bSection4 = WindowManagerGURPS4e.updateControls(self, { "skill", "damage", "st" }, bReadOnly, not bID or not (bMeleeWeapon or bRangedWeapon)) or bSection4;
	bSection4 = WindowManagerGURPS4e.updateControls(self, { "reach", "parry" }, bReadOnly, not bID or not bMeleeWeapon) or bSection4;
	bSection4 = WindowManagerGURPS4e.updateControls(self, { "acc", "range", "rof", "shots", "bulk", "rcl" }, bReadOnly, not bID or not bRangedWeapon) or bSection4;
	divider4.setVisible(bSection4);

	notes.setVisible(bID);
	notes.setReadOnly(bReadOnly);
end
