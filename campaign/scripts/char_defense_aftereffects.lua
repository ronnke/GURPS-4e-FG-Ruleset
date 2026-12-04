-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- A PC's defense after effects, shown in place of the defense named in <aftereffects> while the PC is
-- in the combat tracker, effects change that defense, and the sheet is locked. The value is kept on the
-- CT entry by ActorManagerGURPS4e.updateEffectDefenses; nothing is stored on the character.

local _sDefense = nil;
local _bLocked = true;
local _tHandlers = {};

local function addHandler(sPath, sEvent)
	DB.addHandler(sPath, sEvent, updateDisplay);
	table.insert(_tHandlers, { sPath, sEvent });
end

function onInit()
	if super and super.onInit then
		super.onInit();
	end

	local nodeChar = window.getDatabaseNode();
	local rActor = ActorManager.resolveActor(nodeChar);
	if not aftereffects or not rActor or not ActorManager.isPC(rActor) then
		return;
	end
	_sDefense = aftereffects[1];
	_bLocked = WindowManager.getWindowReadOnlyState(window);

	-- The PC can join or leave the tracker while the sheet is open, so every CT entry is watched.
	for _,sField in ipairs({ _sDefense .. "effects", "eff" .. _sDefense }) do
		addHandler(CombatManager.CT_LIST .. ".*." .. sField, "onAdd");
		addHandler(CombatManager.CT_LIST .. ".*." .. sField, "onUpdate");
	end
	addHandler(CombatManager.CT_LIST, "onChildDeleted");
	addHandler(DB.getPath(nodeChar, "combat." .. _sDefense), "onUpdate");
	updateDisplay();
end
function onClose()
	for _,tHandler in ipairs(_tHandlers) do
		DB.removeHandler(tHandler[1], tHandler[2], updateDisplay);
	end
	if super and super.onClose then
		super.onClose();
	end
end

function setLocked(bLocked)
	_bLocked = bLocked;
	updateDisplay();
end

function updateDisplay()
	if not _sDefense then
		return;
	end
	local nodeChar = window.getDatabaseNode();
	local rActor = ActorManager.resolveActor(nodeChar);
	local nodeCT = rActor and ActorManager.getCTNode(rActor);
	local bShow = _bLocked and (nodeCT ~= nil) and (DB.getValue(nodeCT, _sDefense .. "effects", 0) == 1);
	setVisible(bShow);
	if window[_sDefense] then
		window[_sDefense].setVisible(not bShow);
	end
	if not bShow then
		return;
	end

	local nBase = DB.getValue(nodeChar, "combat." .. _sDefense, 0);
	local nValue = DB.getValue(nodeCT, "eff" .. _sDefense, nBase);
	setValue(nValue);
	setColor((nValue < nBase) and ActorManagerGURPS4e.COLOR_HEALTH_CRITICAL or ActorManagerGURPS4e.COLOR_HEALTH_HEALTHY);
	setTooltipText(string.format(Interface.getString("ct_tooltip_defense_aftereffects"), Interface.getString("ct_label_" .. _sDefense), nBase));
end
