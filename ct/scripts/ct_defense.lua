--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sScoresPath;
local _sCombatant;
local _tScores = {};
local _tParries = {};

function performDefense(sDefense, sModePath)
	DefenseQueueManager.performPending(getDatabaseNode(), sDefense, sModePath);
end

function getDefensePreview(sDefense, sModePath)
	return DefenseQueueManager.getPreview(getDatabaseNode(), sDefense, sModePath);
end

function onClose()
	if _sScoresPath then
		DB.removeHandler(_sScoresPath, "onChildUpdate", self.updateScores);
	end
	if _sCombatant then
		DefenseQueueManager.setParryHandlers(DB.removeHandler, _sCombatant, self.updateParries);
	end
end

local function updateScoreButtons(rDefender)
	local nodeCT = ActorManager.getCTNode(rDefender);
	for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		local nScore = nodeCT and ActorManagerGURPS4e.getBaseDefense(nodeCT, sDefense, rDefender) or 0;
		if _tScores[sDefense] ~= nScore then
			_tScores[sDefense] = nScore;
			local sLabel = Interface.getString("ct_label_" .. sDefense);
			local sText = string.format(Interface.getString("ct_defense_button_score"), sLabel, tostring(nScore));
			self[sDefense].setCaption(sText);
			self[sDefense].setEnabled(nScore > 0);
		end
	end
end

local function showParries(nodeCombatant)
	local n = DefenseQueueManager.updateParryList(nodeCombatant, weaponparries, _tParries);
	label_parries.setVisible(n > 0);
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
	local rDefender = DefenseQueueManager.getDefender(nodePending);
	local nodeCombatant = DefenseQueueManager.getCombatNode(rDefender);
	if nodeCombatant and not _sScoresPath then
		_sCombatant = DB.getPath(nodeCombatant);
		_sScoresPath = ActorManager.isRecordType(rDefender, "vehicle") and _sCombatant or DB.getPath(nodeCombatant, "combat");
		DB.addHandler(_sScoresPath, "onChildUpdate", self.updateScores);
		DefenseQueueManager.setParryHandlers(DB.addHandler, _sCombatant, self.updateParries);
	end
	updateScoreButtons(rDefender);
	showParries(nodeCombatant);
end

function updateScores()
	updateScoreButtons(DefenseQueueManager.getDefender(getDatabaseNode()));
end

function updateParries()
	showParries(DB.findNode(_sCombatant));
end
