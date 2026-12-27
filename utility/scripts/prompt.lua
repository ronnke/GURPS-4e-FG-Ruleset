--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _sId;
local _bRoll = false;
local _sChoice;
local _tDefense;
local _tWatched = {};
local _tParries = {};
local MAX_ROWS = 6;
local WIDTH = 580;
local HEIGHT = 206;
local DEFENSE_HEIGHT = 241;
local _nHeight = HEIGHT;

local function setHeight(nHeight)
	if nHeight ~= _nHeight then
		_nHeight = nHeight;
		setSize(WIDTH, nHeight);
	end
end

local function updateParries(rDefender, rAttacker)
	local nCount = DefenseQueueManager.updateParryList(self, _tParries, rDefender, rAttacker);
	setHeight(DEFENSE_HEIGHT + 22 * math.min(nCount, MAX_ROWS));
	parryscroll.setVisible(nCount > MAX_ROWS);
end

local function refresh(bButtons, bParries)
	local rDefender, rAttacker = DefensePromptManager.getParticipants(_tDefense);
	if not rDefender then
		close();
		return;
	end
	if bButtons then
		DefenseQueueManager.updateButtons(self, rDefender, rAttacker);
	end
	if bParries then
		updateParries(rDefender, rAttacker);
	end
end

local function onScoresChanged() refresh(true, false); end
local function onWeaponsChanged() refresh(false, true); end
local function onEffectsChanged() refresh(true, true); end

local function watch(tHandlers)
	_tWatched = WindowManagerGURPS4e.replaceHandlers(_tWatched, tHandlers);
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
	_tDefense = nil;
	for _,wRow in pairs(_tParries) do
		wRow.close();
	end
	_tParries = {};
	weaponparries.setVisible(false);
	parryscroll.setVisible(false);
	label_parries.setVisible(false);
	setHeight(HEIGHT);
end

function updatePager()
	local sId, n, nTotal = PromptManager.getPage(_sId, 0);
	if not sId then
		_sId = nil;
		close();
		return;
	end
	local bMultiple = nTotal > 1;
	previous.setVisible(bMultiple);
	position.setVisible(bMultiple);
	nextprompt.setVisible(bMultiple);
	position.setValue(string.format(Interface.getString("ct_prompt_roll_position"), n, nTotal));
	participants.setAnchor("right", "anchor_section", "right", "absolute", bMultiple and -163 or -5);
end

local function display(c, sText, sTooltip)
	sText = (sText or "") ~= "" and sText or "—";
	c.setValue(sText);
	c.setTooltipText(sTooltip or sText);
end

local function setLayout(bDefense, bCheck)
	local bDamage = not bDefense and not bCheck;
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
end

local function showDetails(tPage)
	title.setValue(tPage.sTitle);
	display(participants, tPage.sParticipants);
	display(check, tPage.sCheck, tPage.sCheckTooltip);
	display(weapon, tPage.sWeapon);
	display(mode, tPage.sMode);
	display(context, tPage.sContext);
	label_context.setValue(tPage.sContextLabel or "");
	display(result, tPage.sResult, tPage.sResultTooltip);
	label_result.setValue(tPage.sResultLabel);
end

local function refreshDetails()
	local tPage = PromptManager.getPageData(PromptManager.getPrompt(_sId));
	if tPage then
		showDetails(tPage);
	else
		close();
	end
end

local function showPage(sId)
	watch({});
	leaveDefense();
	_sId, _bRoll, _sChoice = sId, false, nil;
	local t = PromptManager.getPrompt(sId);
	local tPage = t and PromptManager.getPageData(t);
	if not tPage then
		close();
		return;
	end
	local bDefense = t.sKind == "defense";
	setLayout(bDefense, tPage.sCheck ~= nil);
	showDetails(tPage);
	if bDefense then
		_tDefense = t;
		watch(DefenseQueueManager.getScoreHandlers(PromptManager.getRoller(t), t.sOpponentCT,
			onScoresChanged, onWeaponsChanged, onEffectsChanged));
		onEffectsChanged();
	elseif t.sKind == "injury" then
		watch(InjuryRollPendingManager.getScoreHandlers(DB.findNode(t.sRollerCT), refreshDetails));
	end
	self.updatePager();
end

function setData(tData)
	showPage(tData.sId);
end

function selectPrompt(nStep)
	local sId = PromptManager.getPage(_sId, nStep);
	if sId and sId ~= _sId then
		showPage(sId);
	end
end

function processRoll()
	_bRoll = true;
	close();
end

function onClose()
	watch({});
	if _sId then
		PromptManager.answer(_sId, _bRoll, _sChoice);
		_sId = nil;
	end
	PromptManager.openNext();
end
