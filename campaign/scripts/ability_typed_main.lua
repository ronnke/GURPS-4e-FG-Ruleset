--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Each kind of ability shows only some of these fields; the rest are skipped.
local _tFields = {
	"type", "points", "otherlevel", "college", "class", "resist", "duration", "costmaintain", "time",
	"defaults", "prereqs", "page", "level_adj", "points_adj",
};

function onInit()
	update();
end

function update()
	local bReadOnly = WindowManager.getReadOnlyState(getDatabaseNode());

	divider1.setVisible(WindowManagerGURPS4e.updateControls(self, _tFields, bReadOnly));

	text.setReadOnly(bReadOnly);
end
