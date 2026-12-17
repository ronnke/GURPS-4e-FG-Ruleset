--
-- See license.html for attribution and copyright information.
--

local _bReady = false;
local _nodeChar;
local _sCheck;
local _bShowingResult = false;
local _tHandlers = {};
local _tCTHandlers = {};
local _sCTPath;
local _tMarkers = { gurps_party_missing = "-", gurps_party_ambiguous = "?", roll_tooltip_disabled = "×" };

local function watch(sPath, sEvent, fn, tHandlers)
	DB.addHandler(sPath, sEvent, fn);
	table.insert(tHandlers or _tHandlers, { sPath, sEvent, fn });
end

local function unwatch(tHandlers)
	for _,t in ipairs(tHandlers) do
		DB.removeHandler(t[1], t[2], t[3]);
	end
end

local function clearResult()
	_sCheck = nil;
	_bShowingResult = false;
	if _bReady and Session.IsHost then
		result.setVisible(false);
		target.setAnchoredHeight(41);
	end
end

local function detach()
	unwatch(_tHandlers);
	unwatch(_tCTHandlers);
	_tHandlers = {};
	_tCTHandlers = {};
	_sCTPath = nil;
	_nodeChar = nil;
	clearResult();
end

function onInit()
	_bReady = true;
	self.bindMember();
end

function onClose()
	_bReady = false;
	detach();
end

-- A tracker edit should only re-evaluate the affected character's checks.
local function bindTracker()
	local rActor = _nodeChar and ActorManager.resolveActor(_nodeChar);
	local nodeCT = rActor and ActorManager.getCTNode(rActor);
	local sPath = nodeCT and DB.getPath(nodeCT);
	if sPath == _sCTPath then
		return false;
	end
	unwatch(_tCTHandlers);
	_tCTHandlers = {};
	_sCTPath = sPath;
	if sPath then
		watch(sPath .. ".effects", "onChildUpdate", self.refreshMember, _tCTHandlers);
		watch(sPath .. ".effects", "onChildDeleted", self.refreshMember, _tCTHandlers);
		for _,s in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
			for _,sField in ipairs({ "eff" .. s, s .. "effects" }) do
				watch(sPath .. "." .. sField, "onAdd", self.refreshDefenses, _tCTHandlers);
				watch(sPath .. "." .. sField, "onUpdate", self.refreshDefenses, _tCTHandlers);
			end
		end
	end
	return true;
end

function onTrackerChanged()
	if bindTracker() then
		self.refreshMember();
	end
end

function bindMember()
	if not _bReady then
		return;
	end
	detach();
	portrait.update();
	-- Only the normal CoreRPG name/link are shared. Do not create fields
	-- on another player's sheet or copy their stats into partyinformation.
	_nodeChar = PartyManager.mapPStoChar(getDatabaseNode());
	if _nodeChar then
		for sGroup,fn in pairs({
			attributes = self.refreshMember, combat = self.refreshDefenses,
			encumbrance = self.refreshMove, traits = self.refreshDetails, pointtotals = self.refreshDetails,
		}) do
			watch(DB.getPath(_nodeChar, sGroup), "onChildUpdate", fn);
			watch(DB.getPath(_nodeChar, sGroup), "onChildDeleted", fn);
		end
		watch(CombatManager.CT_LIST, "onChildDeleted", self.onTrackerChanged);
		watch(CombatManager.CT_LIST .. ".*.link", "onAdd", self.onTrackerChanged);
		watch(CombatManager.CT_LIST .. ".*.link", "onUpdate", self.onTrackerChanged);
		bindTracker();
		if Session.IsHost then
			local sSkills = DB.getPath(_nodeChar, "abilities.skilllist");
			watch(sSkills, "onChildUpdate", self.onSkillsChanged);
			watch(sSkills, "onChildDeleted", self.onSkillsChanged);
		end
	end
	self.refreshDetails();
	self.refreshMember();
	self.onSkillsChanged();
end

function onSkillsChanged()
	local w = PartyManagerGURPS4e.getMainRolls();
	if w then
		w.updateSkills();
		w.previewRow(self);
	end
end

local function value(sField, vDefault)
	if _nodeChar then
		return DB.getValue(_nodeChar, sField, vDefault);
	end
	return vDefault;
end

local function display(c, v)
	local s = tostring(v or "");
	if s == "" then
		s = "-";
	end
	c.setValue(s);
	c.setTooltipText(s);
end

local function updatePool(rActor, sPool, sCurrent, sMaximum, fnStatus)
	local cBar, cCurrent = self[sPool .. "bar"], self[sPool];
	local cMax, cDivider = self[sPool .. "max"], self[sPool .. "divider"];
	local nCurrent = value("attributes." .. sCurrent, 0);
	local nMaximum = value("attributes." .. sMaximum, 0);
	-- The CoreRPG bar clamps its fill. Keep the actual (possibly negative)
	-- score in the readout and tooltip.
	cBar.setMax(math.max(0, nMaximum));
	cBar.setValue(nCurrent);
	local sTip = sPool:upper() .. " " .. (_nodeChar and string.format("%d / %d", nCurrent, nMaximum) or "-");
	cBar.setText(sTip);
	cCurrent.setValue(_nodeChar and tostring(nCurrent) or "-");
	cDivider.setVisible(_nodeChar ~= nil);
	cMax.setValue(_nodeChar and tostring(nMaximum) or "");
	cCurrent.setTooltipText(sTip);
	cMax.setTooltipText(sTip);
	local sColor;
	if rActor then
		local _, _, sStatusColor = fnStatus(rActor);
		sColor = sStatusColor;
	end
	cCurrent.setColor(sColor);
end

function refreshDetails()
	local sRace = value("traits.race", "");
	if Session.IsHost and _nodeChar then
		local sPoints = string.format(Interface.getString("gurps_party_points"), value("pointtotals.totalpoints", 0));
		sRace = (sRace ~= "" and (sRace .. " · ") or "") .. sPoints;
	end
	details.setValue(sRace);
	details.setTooltipText(sRace);
	name.setTooltipText(DB.getValue(getDatabaseNode(), "name", ""));
end

local function effectColor(nValue, nBase)
	if nValue and nBase and nValue ~= nBase then
		return nValue > nBase and ActorManagerGURPS4e.COLOR_HEALTH_HEALTHY or ActorManagerGURPS4e.COLOR_HEALTH_CRITICAL;
	end
	return nil;
end

function refreshDefenses()
	local nodeCT = _sCTPath and DB.findNode(_sCTPath);
	for _,s in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
		local nBase = value("combat." .. s, 0);
		local nDefense = nBase;
		if nodeCT and nBase ~= 0 and DB.getValue(nodeCT, s .. "effects", 0) == 1 then
			nDefense = DB.getValue(nodeCT, "eff" .. s, nBase);
		end
		display(self[s], nBase ~= 0 and nBase or "-");
		self[s].setColor(effectColor(nDefense, nBase));
	end
end

function refreshMove()
	local sMove = value("attributes.move", "");
	-- Current Move includes effects. Keep the original text from the
	-- selected encumbrance row, where all five boxes mean overloaded.
	local sBase;
	if _sCTPath then
		for i = 0, 4 do
			if value("encumbrance.enc_" .. i, 0) == 1 then
				if i == 0 and value("encumbrance.enc_4", 0) == 1 then
					sBase = "0";
				else
					sBase = value("encumbrance.enc" .. i .. "_move", "");
				end
				break;
			end
		end
	end
	local sColor = effectColor(StringManagerGURPS4e.toNumber(sMove), StringManagerGURPS4e.toNumber(sBase));
	display(move, sColor and sBase or sMove);
	move.setColor(sColor);
	if sColor then
		move.setTooltipText(ActionsManagerGURPS4e.getPreviewText(Interface.getString("gurps_party_move"), sMove, sBase));
	end
end

-- Build the same preview as the character sheet on hover, always from
-- the original score. This also handles checks disabled by an effect.
function updateEffectTooltip(c, sAttribute)
	if not _sCTPath then
		return;
	end
	local rActor = ActorManager.resolveActor(_nodeChar);
	local rRoll, sTip;
	if sAttribute then
		rRoll = PartyManagerGURPS4e.getRoll(rActor, sAttribute, false);
		sTip = Interface.getString("gurps_party_" .. sAttribute:lower());
	else
		local s = c.getName();
		rRoll = ActionDefense.getRoll(s, value("combat." .. s, 0));
		sTip = c.getValue();
	end
	local sText = ActionsManagerGURPS4e.getRollPreviewText(rActor, rRoll);
	c.setTooltipText(sText or sTip);
end

function refreshMember()
	local rActor = _nodeChar and ActorManager.resolveActor(_nodeChar);
	updatePool(rActor, "hp", "hps", "hitpoints", ActorManagerGURPS4e.getInjuryStatus);
	updatePool(rActor, "fp", "fps", "fatiguepoints", ActorManagerGURPS4e.getFatigueStatus);
	for _,s in ipairs(PartyManagerGURPS4e.ATTRIBUTES) do
		local c = self[s:lower()];
		local nBase = _nodeChar and EffectManagerGURPS4e.getAttributeScore(_nodeChar, s);
		local nValue = nBase;
		if _sCTPath and nBase > 0 then
			local rRoll = ActionAbility.getRoll("ATTRIBUTE", s:upper(), nBase);
			nValue = ActionsManagerGURPS4e.getRollPreview(rActor, rRoll) or nBase;
		end
		-- Keep the sheet score visible. The colour and tooltip reflect the roll preview.
		c.setValue(nBase and tostring(nBase) or "-");
		c.setColor(effectColor(nValue, nBase));
		c.setTooltipText(Interface.getString("gurps_party_" .. s:lower()));
	end
	self.refreshDefenses();
	display(basicspeed, value("attributes.basicspeed", ""));
	self.refreshMove();

	local w = PartyManagerGURPS4e.getMainRolls();
	if w then
		w.previewRow(self);
	end
end

function getMemberPath()
	return _nodeChar and DB.getPath(_nodeChar);
end

function setPreview(sQuery, bSkill, nMod, bReset)
	if not Session.IsHost then
		return;
	end
	if bReset then
		clearResult();
	end
	for _,s in ipairs(PartyManagerGURPS4e.ATTRIBUTES) do
		local c = self[s:lower()];
		if not bSkill and s == sQuery then
			c.setFrame("fielddark", 1, 2, 1, 2);
		else
			c.setFrame(nil);
		end
	end
	if _bShowingResult then
		return;
	end
	local rActor = _nodeChar and ActorManager.resolveActor(_nodeChar);
	local sText, sReason = PartyManagerGURPS4e.getPreview(rActor, sQuery, bSkill, nMod);
	target.setValue(_tMarkers[sReason] or sText);
	target.setColor("096675");
	target.setTooltipText(sQuery .. "  " .. sText);
end

function expectResult(sCheck)
	_sCheck = sCheck;
end

function showResult(nodeChar, rRoll, nTotal, nTarget)
	if not Session.IsHost or not nodeChar or not _sCheck or rRoll.sGurpsPartyCheck ~= _sCheck or DB.getPath(nodeChar) ~= self.getMemberPath() then
		return;
	end
	_sCheck = nil;
	_bShowingResult = true;
	local bSuccess = ActionsManagerGURPS4e.isRollSuccess(nTotal, nTarget);
	local sColor = bSuccess and ActorManagerGURPS4e.COLOR_HEALTH_HEALTHY or ActorManagerGURPS4e.COLOR_HEALTH_CRITICAL;
	local sOutcome = ActionsManagerGURPS4e.getRollResultText(nTotal, nTarget);
	local sCheck = string.format(Interface.getString("gurps_party_result"), rRoll.sTargetDesc or "", nTarget);
	local sTooltip = sCheck .. "\r" .. sOutcome;
	target.setAnchoredHeight(20);
	target.setValue(sCheck);
	target.setTooltipText(sTooltip);
	result.setValue(sOutcome);
	result.setTooltipText(sTooltip);
	result.setColor(sColor);
	result.setVisible(true);
end
