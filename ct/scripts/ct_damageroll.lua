--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function updatePrompt()
	local node = getDatabaseNode();
	local sType = DB.getValue(node, "typelabel", "");
	local nHits = DB.getValue(node, "hits", 1);
	type_display.setValue(sType ~= "" and sType or "—");
	actors.setValue(DB.getValue(node, "actors", ""));
	actors.setTooltipText(DB.getValue(node, "summary", ""));
	weapon.setValue(DB.getValue(node, "weapon", ""));
	mode.setValue(DB.getValue(node, "mode", ""));
	hits.setValue(tostring(nHits));
	formula.setValue(DB.getValue(node, "formula", ""));
	label_formula.setValue(Interface.getString(nHits > 1 and "ct_prompt_per_hit" or "ct_damage_label_damage"));
	local sDetails = DB.getValue(node, "details", "");
	for _,c in ipairs({ weapon, mode, hits, formula }) do
		c.setTooltipText(sDetails);
	end
end
