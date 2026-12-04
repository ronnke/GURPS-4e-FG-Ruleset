-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- A defense after effects (CT field "effdodge", "effparry" or "effblock"), shown in place of the
-- defense named in <aftereffects> while its flag ("dodgeeffects" and so on) is 1.
-- ActorManagerGURPS4e.updateEffectDefenses keeps both fields.

local _sDefense = nil;
local _sFlagPath = nil;

function onInit()
	_sDefense = aftereffects[1];
	_sFlagPath = DB.getPath(window.getDatabaseNode(), _sDefense .. "effects");
	DB.addHandler(_sFlagPath, "onAdd", updateDisplay);
	DB.addHandler(_sFlagPath, "onUpdate", updateDisplay);

	if super and super.onInit then
		super.onInit();
	end
	updateDisplay();
end
function onClose()
	if _sFlagPath then
		DB.removeHandler(_sFlagPath, "onAdd", updateDisplay);
		DB.removeHandler(_sFlagPath, "onUpdate", updateDisplay);
	end
	if super and super.onClose then
		super.onClose();
	end
end

-- number_crosslink calls update() on load and on every change of value.
function update()
	setReadOnly(true);
	updateDisplay();
end

function updateDisplay()
	if not _sDefense then
		return;
	end
	local nodeCT = window.getDatabaseNode();
	local bShow = (DB.getValue(nodeCT, _sDefense .. "effects", 0) == 1);
	setVisible(bShow);
	if window[_sDefense] then
		window[_sDefense].setVisible(not bShow);
	end
	if not bShow then
		return;
	end

	local nBase = ActorManagerGURPS4e.getBaseDefense(nodeCT, _sDefense);
	setColor((getValue() < nBase) and ActorManagerGURPS4e.COLOR_HEALTH_CRITICAL or ActorManagerGURPS4e.COLOR_HEALTH_HEALTHY);
	setTooltipText(string.format(Interface.getString("ct_tooltip_defense_aftereffects"), Interface.getString("ct_label_" .. _sDefense), nBase));
end
