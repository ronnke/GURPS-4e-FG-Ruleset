--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local bReadOnly = WindowManager.getReadOnlyState(getDatabaseNode());

	divider1.setVisible(WindowManagerGURPS4e.updateControls(self, { "type", "subtype", "points", "college", "class", "resist", "duration", "costmaintain", "time", "prereqs", "page", "level_adj", "points_adj" }, bReadOnly));

	text.setReadOnly(bReadOnly);
end
