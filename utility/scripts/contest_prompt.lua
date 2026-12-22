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
local WIDTH = 580;
local HEIGHT = 206;

local function updateButtons(rDefender, preview)
	for _,sDefense in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		local sScore = preview(DefenseQueueManager.getDefenseRoll(rDefender, sDefense));
		local sText = Interface.getString("ct_label_" .. sDefense);
		if sScore then
			sText = string.format(Interface.getString("ct_defense_button_score"), sText, sScore);
		end
		local button = self[sDefense];
		button.setCaption(sText);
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
		setSize(WIDTH, HEIGHT + 22 * nRows);
	end
	label_parries.setVisible(nCount > 0);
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

local function leaveDefense()
	if not _tDefense then
		return;
	end
	defenseHandlers(DB.removeHandler);
	_tDefense = nil;
	for _,row in pairs(_tParries) do
		row.close();
	end
	_tParries = {};
	weaponparries.setVisible(false);
	parryscroll.setVisible(false);
	label_parries.setVisible(false);
	if _nRows > 0 then
		_nRows = 0;
		setSize(WIDTH, HEIGHT);
	end
end

function updatePager()
	local id, n, total = ContestPromptManager.getPage(_sId, 0);
	if not id then
		-- A withdrawal must never answer the request that replaced this page.
		_sId = nil;
		close();
		return;
	end
	local bMultiple = total > 1;
	previous.setVisible(bMultiple);
	position.setVisible(bMultiple);
	nextprompt.setVisible(bMultiple);
	position.setValue(string.format(Interface.getString("ct_prompt_roll_position"), n, total));
	participants.setAnchor("right", "anchor_section", "right", "absolute", bMultiple and -163 or -5);
end

local function display(c, sText)
	sText = (sText or "") ~= "" and sText or "—";
	c.setValue(sText);
	c.setTooltipText(sText);
end

local function setLayout(t)
	local bDefense, bDamage = t.bDefense == true, t.bDamage == true;
	local bCheck = not bDefense and not bDamage;
	defense_icon.setVisible(bDefense);
	roll_icon.setVisible(not bDefense);
	for _,c in ipairs({ weapon, label_weapon, mode, label_mode, context, label_context, divider_weapon, divider_mode }) do
		c.setVisible(not bCheck);
	end
	check.setVisible(bCheck);
	label_check.setVisible(bCheck);
	for _,c in ipairs({ undefended, dodge, parry, block }) do
		c.setVisible(bDefense);
	end
	roll.setVisible(not bDefense);
	pass.setAnchor("right", bDefense and "undefended" or "roll", "left", "absolute", -8);
	pass.setAnchoredWidth(bCheck and 132 or 82);
	local sIcon = bCheck and "button_action_roll132" or "button_action_discard";
	pass.setIcons(sIcon, sIcon .. "_down");
	pass.setCaption(Interface.getString(bDefense and "defense_prompt_later"
		or bDamage and "damage_prompt_skip" or "gurps_action_contest_pass"));
	roll.setCaption(Interface.getString(bDamage and "damage_prompt_roll" or "gurps_action_contest_roll"));
	if not bCheck then
		display(weapon, t.sWeapon);
		display(mode, t.sMode);
	end
end

local function showPage(sId)
	leaveDefense();
	_sId, _bRoll, _sChoice = sId, false, nil;
	local t = ContestPromptManager.getPrompt(sId);
	if not t or t.bWaiting or t.bRolling then
		_sId = nil;
		close();
		return;
	end
	setLayout(t);
	if t.bInjury then
		local node, rActor = InjuryRollPendingManager.getPromptNode(t);
		local tInfo = node and InjuryRollPendingManager.getPendingInfo(node);
		if not tInfo then
			close();
			return;
		end
		title.setValue(Interface.getString("ct_prompt_injury"));
		display(participants, ActorManager.resolveDisplayName(rActor));
		display(check, tInfo.sTitle);
		if tInfo.sNote ~= "" then
			check.setTooltipText(tInfo.sTitle .. "\n" .. tInfo.sNote);
		end
		display(result, tInfo.sAttribute .. " " .. tInfo.sTarget);
		label_result.setValue(Interface.getString("ct_prompt_target"));
	elseif t.bDamage then
		local sTitle, sActors, sDamage = DamagePromptManager.getDetails(t);
		if not sTitle then
			close();
			return;
		end
		title.setValue(sTitle);
		display(participants, sActors);
		display(context, t.sHits);
		label_context.setValue(Interface.getString("ct_prompt_hits"));
		display(result, t.sShownDamage);
		result.setTooltipText(sDamage);
		label_result.setValue(Interface.getString(tonumber(t.sHits) > 1 and "ct_prompt_per_hit" or "ct_damage_label_damage"));
	elseif t.bDefense then
		local rDefender, rAttacker = DefensePromptManager.getParticipants(t);
		if not rDefender then
			close();
			return;
		end
		title.setValue(Interface.getString("defense_prompt_title"));
		display(participants, string.format(Interface.getString("defense_prompt_participants"),
			ActorManager.resolveDisplayName(rAttacker), ActorManager.resolveDisplayName(rDefender)));
		display(context, t.sAttackType == "ranged" and Interface.getString("ct_label_rangedcombat")
			or t.sAttackType == "melee" and Interface.getString("ct_label_meleecombat"));
		label_context.setValue(Interface.getString("ct_prompt_attack_type"));
		display(result, t.sDefendable and (t.sDefendable .. " / " .. t.sHits) or t.sHits);
		label_result.setValue(Interface.getString(t.sDefendable and "ct_prompt_defendable" or "ct_prompt_hits"));
		_tDefense = t;
		defenseHandlers(DB.addHandler);
		refresh(nil, rDefender, rAttacker);
	else
		if not ContestPromptManager.getRoller(t) then
			close();
			return;
		end
		title.setValue(ContestManager.getModeLabel(t.sMode));
		display(participants, t.sParticipants);
		display(check, t.sCheckLabel);
		check.setTooltipText(t.sCheck);
		display(result, tostring(t.nScore));
		label_result.setValue(Interface.getString("ct_prompt_target"));
	end
	self.updatePager();
end

function setData(tData)
	showPage(tData.sId);
end

function selectPrompt(nStep)
	local sId = ContestPromptManager.getPage(_sId, nStep);
	if sId and sId ~= _sId then
		showPage(sId);
	end
end

function processRoll()
	_bRoll = true;
	close();
end

function onClose()
	if _tDefense then
		defenseHandlers(DB.removeHandler);
		_tDefense = nil;
	end
	if _sId then
		ContestPromptManager.answer(_sId, _bRoll, _sChoice);
		_sId = nil;
	end
	ContestPromptManager.openNext();
end
