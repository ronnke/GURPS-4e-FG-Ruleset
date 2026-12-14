--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onFilter(w)
	local cParent = window.parentcontrol;
	if not cParent or not cParent.window.actionmode or cParent.window.actionmode.getValue() ~= "combat" then
		return true;
	end
	return DB.getValue(w.getDatabaseNode(), "isHidden", 0) == 0;
end
