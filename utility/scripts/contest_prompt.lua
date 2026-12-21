--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sId;
local _bRoll = false;
local _sChoice;
local _tDefense;
local _tParries = {};
local _nRows = 0;
local MAX_ROWS = 6;

local function updateButtons(rDefender, preview)
	for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		local sScore = preview(DefenseQueueManager.getDefenseRoll(rDefender, sDefense));
		local sText = Interface.getString("ct_label_" .. sDefense);
		if sScore then
			sText = string.format(Interface.getString("ct_defense_button_score"), sText, sScore);
		end
		local button = self[sDefense];
		button.setText(sText, sText);
		button.setEnabled(sScore ~= nil);
		button.setVisible(true);
	end
end

local function updateParries(rDefender, preview)
	local nCount = DefenseQueueManager.updateParryList(ActorManager.getCreatureNode(rDefender), weaponparries, _tParries, preview);
	local nRows = math.min(nCount, MAX_ROWS);
	if nRows ~= _nRows then
		_nRows = nRows;
		-- The panel and list follow the window bottom. Each tracker row adds a 20px icon and 2px margin.
		setSize(396, 218 + 22 * nRows);
	end
	parryscroll.setVisible(nCount > MAX_ROWS);
end

local function refresh(fn, rDefender, rAttacker)
	if not rDefender then
		rDefender, rAttacker = DefensePromptManager.getParticipants(_tDefense);
	end
	if not rDefender then
		close();
		return;
	end
	local function preview(rRoll)
		local nScore = ActionsManagerGURPS4e.getRollPreview(rDefender, rRoll, rAttacker);
		if nScore and not DisabledRollManager.isDisabledAfterEffects(rRoll) then
			return tostring(nScore) .. (rRoll.sParryFlags or "");
		end
	end
	if fn then
		fn(rDefender, preview);
	else
		updateButtons(rDefender, preview);
		updateParries(rDefender, preview);
	end
end

local function onScoresChanged() refresh(updateButtons); end
local function onWeaponsChanged() refresh(updateParries); end
local function onEffectsChanged() refresh(); end

local function defenseHandlers(fn)
	DefenseQueueManager.setParryHandlers(fn, _tDefense.sTarget, onWeaponsChanged);
	fn(_tDefense.sTarget .. ".combat", "onChildUpdate", onScoresChanged);
	for _,sCT in ipairs({ _tDefense.sAttacker, _tDefense.sTargetCT }) do
		fn(sCT .. ".effects", "onChildUpdate", onEffectsChanged);
		fn(sCT .. ".effects", "onChildDeleted", onEffectsChanged);
	end
end

function getDefensePreview(sDefense, sModePath)
	local rDefender, rAttacker = DefensePromptManager.getParticipants(_tDefense);
	if rDefender then
		local rRoll = DefenseQueueManager.getDefenseRoll(rDefender, sDefense, sModePath);
		return ActionsManagerGURPS4e.getRollPreviewText(rDefender, rRoll, rAttacker);
	end
end

function performDefense(sDefense, sModePath)
	_sChoice = sModePath or sDefense;
	self.processRoll();
end

function setData(tData)
	local tPrompt = ContestPromptManager.getPrompt(tData.sId);
	if not tPrompt then
		-- The host withdrew this request while another dialog was open.
		close();
		return;
	end
	_sId = tData.sId;
	if tPrompt.bDamage then
		local sTitle, sParticipants, sDamage = DamagePromptManager.getDetails(tPrompt);
		if not sTitle then
			close();
			return;
		end
		title.setValue(sTitle);
		participants.setValue(sParticipants);
		check.setValue(sDamage);
		local sSkip = Interface.getString("damage_prompt_skip");
		local sRoll = Interface.getString("damage_prompt_roll");
		pass.setText(sSkip, sSkip);
		roll.setText(sRoll, sRoll);
		return;
	end
	if tPrompt.bDefense then
		local rDefender, rAttacker = DefensePromptManager.getParticipants(tPrompt);
		if not rDefender then
			close();
			return;
		end
		title.setValue(Interface.getString("defense_prompt_title"));
		local sText = string.format(Interface.getString("defense_prompt_participants"),
			ActorManager.resolveDisplayName(rAttacker), ActorManager.resolveDisplayName(rDefender));
		participants.setValue(StringManager.append(sText, tPrompt.sWeapon or "", "\n"));
		check.setVisible(false);
		roll.setVisible(false);
		local sLater = Interface.getString("defense_prompt_later");
		pass.setText(sLater, sLater);
		pass.setAnchor("left", "detailsframe", "center", "absolute", -71);
		_tDefense = tPrompt;
		defenseHandlers(DB.addHandler);
		refresh(nil, rDefender, rAttacker);
		return;
	end
	title.setValue(ContestManager.getModeLabel(tPrompt.sMode));
	participants.setValue(tPrompt.sParticipants);
	check.setValue(tPrompt.sCheck);
end

function closeIfWithdrawn()
	if _sId and not ContestPromptManager.getPrompt(_sId) then
		_sId = nil;
		close();
	end
end

function processRoll()
	_bRoll = true;
	close();
end

function onClose()
	if _tDefense then
		defenseHandlers(DB.removeHandler);
	end
	if _sId then
		ContestPromptManager.answer(_sId, _bRoll, _sChoice);
	end
end
