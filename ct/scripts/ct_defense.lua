--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tParries = {};

function performDefense(sDefense, sModePath)
	DefenseQueueManager.performPending(getDatabaseNode(), sDefense, sModePath);
end

function getDefensePreview(sDefense, sModePath)
	return DefenseQueueManager.getPreview(getDatabaseNode(), sDefense, sModePath);
end

function updatePrompt()
	local nodePending = getDatabaseNode();
	local sLabel = DB.getValue(nodePending, "attacklabel", "");
	local sType = DB.getValue(nodePending, "attacktype", "");
	local sAttacker = DB.getValue(nodePending, "attackername", "");
	local nDefendable = DB.getValue(nodePending, "defendable", 0);
	local nHits = DB.getValue(nodePending, "hits", 1);
	type_display.setValue(sType == "ranged" and Interface.getString("ct_label_rangedcombat")
		or sType == "melee" and Interface.getString("ct_label_meleecombat") or "—");
	attackername.setValue(sAttacker ~= "" and sAttacker or sLabel);
	weapon.setValue(DB.getValue(nodePending, "weapon", ""));
	mode.setValue(DB.getValue(nodePending, "mode", ""));
	hits.setValue(nDefendable > 0 and string.format("%d / %d", nDefendable, nHits) or tostring(nHits));
	label_hits.setValue(Interface.getString(nDefendable > 0 and "ct_prompt_defendable" or "ct_prompt_hits"));
	for _,c in ipairs({ attackername, weapon, mode, hits }) do
		c.setTooltipText(sLabel);
	end
	local rDefender, rAttacker = DefenseQueueManager.getParticipants(nodePending);
	DefenseQueueManager.updateButtons(self, rDefender, rAttacker);
	DefenseQueueManager.updateParryList(self, _tParries, rDefender, rAttacker);
end
