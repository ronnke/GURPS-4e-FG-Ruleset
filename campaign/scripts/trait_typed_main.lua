--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local bReadOnly = WindowManager.getReadOnlyState(getDatabaseNode());

	local bSection1 = WindowManagerGURPS4e.updateControls(self, { "type" }, true);
	bSection1 = WindowManagerGURPS4e.updateControls(self, { "page" }, bReadOnly) or bSection1;
	divider1.setVisible(bSection1);
	divider2.setVisible(WindowManagerGURPS4e.updateControls(self, { "points" }, bReadOnly));

	text.setReadOnly(bReadOnly);
end
