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

function onInit()
	self.updateAttack();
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
			self[sDefense].setText(sText, sText);
			self[sDefense].setEnabled(nScore > 0);
		end
	end
end

function updateAttack()
	local nodePending = getDatabaseNode();
	if DB.getValue(nodePending, "order", 0) == 0 then
		return;
	end
	local sLabel = DB.getValue(nodePending, "attacklabel", "");
	title.setValue(sLabel ~= "" and string.format(Interface.getString("ct_defense_label_against"), sLabel)
		or Interface.getString("char_label_combat_defenses"));
	local rDefender = DefenseQueueManager.getDefender(nodePending);
	local nodeCombatant = DefenseQueueManager.getCombatNode(rDefender);
	if nodeCombatant and not _sScoresPath then
		_sCombatant = DB.getPath(nodeCombatant);
		_sScoresPath = ActorManager.isRecordType(rDefender, "vehicle") and _sCombatant or DB.getPath(nodeCombatant, "combat");
		DB.addHandler(_sScoresPath, "onChildUpdate", self.updateScores);
		DefenseQueueManager.setParryHandlers(DB.addHandler, _sCombatant, self.updateParries);
	end
	updateScoreButtons(rDefender);
	DefenseQueueManager.updateParryList(nodeCombatant, weaponparries, _tParries);
	windowlist.applySort();
end

function updateScores()
	updateScoreButtons(DefenseQueueManager.getDefender(getDatabaseNode()));
end

function updateParries()
	DefenseQueueManager.updateParryList(DB.findNode(_sCombatant), weaponparries, _tParries);
end
