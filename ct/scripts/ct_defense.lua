--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sScoresPath;
local _sWeaponsPath;
local _sCarriedPath;
local _tScores = {};
local _tParryWindows = {};

local function updateWeaponHandlers(fnHandler)
	local sModes = _sWeaponsPath .. ".*.meleemodelist";
	for _,sPath in ipairs({ _sWeaponsPath, _sWeaponsPath .. ".*", sModes, sModes .. ".*" }) do
		fnHandler(sPath, "onChildUpdate", self.updateParries);
	end
	fnHandler(_sWeaponsPath, "onChildDeleted", self.updateParries);
	fnHandler(sModes, "onChildDeleted", self.updateParries);
	if _sCarriedPath then
		fnHandler(_sCarriedPath, "onUpdate", self.updateParries);
	end
end

function onInit()
	self.updateAttack();
end

function onClose()
	if _sScoresPath then
		DB.removeHandler(_sScoresPath, "onChildUpdate", self.updateScores);
	end
	if _sWeaponsPath then
		updateWeaponHandlers(DB.removeHandler);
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
	local rDefender = DefenseQueueManagerGURPS4e.getDefender(nodePending);
	local nodeCombatant = DefenseQueueManagerGURPS4e.getCombatNode(rDefender);
	if nodeCombatant and not _sScoresPath then
		local sCombat = DB.getPath(nodeCombatant, "combat");
		_sScoresPath = ActorManager.isRecordType(rDefender, "vehicle") and DB.getPath(nodeCombatant) or sCombat;
		_sWeaponsPath = DB.getPath(sCombat, "meleecombatlist");
		if ActorManager.isPC(rDefender) then
			_sCarriedPath = DB.getPath(nodeCombatant, "inventorylist.*.carried");
		end
		DB.addHandler(_sScoresPath, "onChildUpdate", self.updateScores);
		updateWeaponHandlers(DB.addHandler);
	end
	self.updateScores();
	self.updateParries();
	windowlist.applySort();
end

function updateScores()
	local rDefender = DefenseQueueManagerGURPS4e.getDefender(getDatabaseNode());
	local nodeCT = ActorManager.getCTNode(rDefender);
	for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		local nScore = nodeCT and ActorManagerGURPS4e.getBaseDefense(nodeCT, sDefense) or 0;
		if _tScores[sDefense] ~= nScore then
			_tScores[sDefense] = nScore;
			local sLabel = Interface.getString("ct_label_" .. sDefense);
			local sText = string.format(Interface.getString("ct_defense_button_score"), sLabel, tostring(nScore));
			self[sDefense].setText(sText, sText);
			self[sDefense].setEnabled(nScore > 0);
		end
	end
end

function updateParries()
	local rDefender = DefenseQueueManagerGURPS4e.getDefender(getDatabaseNode());
	local nodeCombatant = DefenseQueueManagerGURPS4e.getCombatNode(rDefender);
	local tParryWindows = {};
	local bSort = false;
	local tWeapons = nodeCombatant and DB.getChildList(nodeCombatant, "combat.meleecombatlist") or {};
	for _,nodeWeapon in ipairs(tWeapons) do
		local bAvailable = DefenseQueueManagerGURPS4e.canOfferWeaponParry(nodeCombatant, nodeWeapon);
		local tModes = bAvailable and DB.getChildList(nodeWeapon, "meleemodelist") or {};
		for _,nodeMode in ipairs(tModes) do
			local rRoll = ActionDefense.getWeaponParryRoll(nodeMode);
			if rRoll then
				local sPath = DB.getPath(nodeMode);
				local wParry = _tParryWindows[sPath] or weaponparries.createWindow();
				tParryWindows[sPath] = wParry;
				bSort = wParry.setMode(nodeMode, rRoll) or bSort;
			end
		end
	end
	for sPath,wParry in pairs(_tParryWindows) do
		if not tParryWindows[sPath] then
			wParry.close();
		end
	end
	if bSort then
		weaponparries.applySort();
	end
	local bHasParries = next(tParryWindows) ~= nil;
	if bHasParries ~= (next(_tParryWindows) ~= nil) then
		weaponparries.setVisible(bHasParries);
	end
	_tParryWindows = tParryWindows;
end
