--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local bReadOnly = WindowManager.getReadOnlyState(getDatabaseNode());

	divider1.setVisible(WindowManagerGURPS4e.updateControls(self, { "subtype", "points", "otherlevel", "defaults", "page" }, bReadOnly));

	text.setReadOnly(bReadOnly);
end
