--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local nodeRecord = getDatabaseNode();
	local bReadOnly = WindowManager.getReadOnlyState(nodeRecord);
	local bSpacecraft = LibraryDataGURPS4e.isSpacecraft(nodeRecord);

	divider2.setVisible(WindowManagerGURPS4e.updateControls(self, { "type", "subtype" }, bReadOnly));
	WindowManagerGURPS4e.updateControls(self, { "tl", "sthp", "hndsr", "ht", "lwt", "load", "sm", "occ", "dr", "range", "cost", "locations" }, bReadOnly);
	WindowManagerGURPS4e.updateControls(self, { "move" }, bReadOnly, bSpacecraft);
	WindowManagerGURPS4e.updateControls(self, { "moveg" }, bReadOnly, not bSpacecraft);
	WindowManagerGURPS4e.updateControls(self, { "draft" }, bReadOnly, not LibraryDataGURPS4e.isWatercraft(nodeRecord));
	WindowManagerGURPS4e.updateControls(self, { "stall" }, bReadOnly, not LibraryDataGURPS4e.isAircraft(nodeRecord));
end
