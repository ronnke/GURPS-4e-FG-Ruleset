--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function updatePrompt()
	local node = getDatabaseNode();
	type_display.setValue(DB.getValue(node, "typelabel", ""));
	actors.setValue(DB.getValue(node, "actors", ""));
	local sCheck = DB.getValue(node, "checklabel", "");
	checklabel.setValue(sCheck);
	checklabel.setTooltipText(sCheck);
	score.setValue(tostring(DB.getValue(node, "score", 0)));
end
