--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local bReadOnly = WindowManager.getReadOnlyState(getDatabaseNode());

	divider1.setVisible(WindowManagerGURPS4e.updateControls(self, { "resource_level" }, false));
	divider2.setVisible(WindowManagerGURPS4e.updateControls(self, { "min_level", "max_level" }, bReadOnly));

	text.setReadOnly(bReadOnly);
end
