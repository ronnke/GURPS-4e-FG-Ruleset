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
	local bSpacecraft = LibraryDataGURPS4e.isSpacecraft(nodeRecord);

	divider1.setVisible(WindowManagerGURPS4e.updateControls(self, { "nonid_name" }, bReadOnly, not Session.IsHost));
	divider2.setVisible(WindowManagerGURPS4e.updateControls(self, { "type", "subtype" }, bReadOnly));

	local bSection3 = WindowManagerGURPS4e.updateControls(self, { "tl", "sthp", "hndsr", "ht", "lwt", "load", "sm", "occ", "dr", "range", "cost", "locations" }, bReadOnly);
	bSection3 = WindowManagerGURPS4e.updateControls(self, { "move" }, bReadOnly, bSpacecraft) or bSection3;
	bSection3 = WindowManagerGURPS4e.updateControls(self, { "moveg" }, bReadOnly, not bSpacecraft) or bSection3;
	bSection3 = WindowManagerGURPS4e.updateControls(self, { "draft" }, bReadOnly, not LibraryDataGURPS4e.isWatercraft(nodeRecord)) or bSection3;
	bSection3 = WindowManagerGURPS4e.updateControls(self, { "stall" }, bReadOnly, not LibraryDataGURPS4e.isAircraft(nodeRecord)) or bSection3;
	divider3.setVisible(bSection3);

	notes.setReadOnly(bReadOnly);
end
