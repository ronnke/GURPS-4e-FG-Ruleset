--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _bReadOnly;

function onInit()
	DB.addHandler(DB.getPath(getDatabaseNode(), "steporder"), "onUpdate", self.onOrderChanged);
	DB.addHandler(DB.getPath(getDatabaseNode(), "type"), "onUpdate", self.updateMode);
	if name then
		DB.addHandler(DB.getPath(getDatabaseNode(), "expression"), "onUpdate", self.updateMode);
		self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
	end
	self.updateMode();
end

function onClose()
	DB.removeHandler(DB.getPath(getDatabaseNode(), "steporder"), "onUpdate", self.onOrderChanged);
	DB.removeHandler(DB.getPath(getDatabaseNode(), "type"), "onUpdate", self.updateMode);
	if name then
		DB.removeHandler(DB.getPath(getDatabaseNode(), "expression"), "onUpdate", self.updateMode);
	end
end

function onLockModeChanged(bReadOnly)
	if name then
		_bReadOnly = bReadOnly or AbilityActionsGURPS4e.isTrackerAction(self);
		name.setReadOnly(_bReadOnly);
		idelete.setVisible(not _bReadOnly);
		self.updatePosition();
	end
end

function updatePosition(tSteps)
	-- Only editable cards need the order. Share it across a list refresh.
	if not _bReadOnly and not tSteps then
		tSteps = AbilityActionsGURPS4e.getOrderedSteps(windowlist.window.getDatabaseNode());
	end
	local node = getDatabaseNode();
	local bMove = not _bReadOnly and #tSteps > 1;
	movesteps.setVisible(bMove);
	moveup.setVisible(bMove and tSteps[1] ~= node);
	movedown.setVisible(bMove and tSteps[#tSteps] ~= node);
	if details.subwindow and DB.getValue(node, "type", "") == "roll" then
		details.subwindow.updateDisplay();
	end
	return tSteps;
end

function onOrderChanged()
	windowlist.applySort();
	if name then
		windowlist.onListChanged();
	end
end

function moveStep(nDirection)
	if not _bReadOnly and not WindowManager.getWindowReadOnlyState(self) then
		AbilityActionsGURPS4e.moveStep(getDatabaseNode(), nDirection);
	end
end

function updateMode()
	local node = getDatabaseNode();
	local sType = PowerActionManagerCore.getActionType(node);
	if sType ~= "" then
		execute.setIcons(PowerActionManagerCore.getActionButtonIcons(node));
		if name then
			kind.setValue(Interface.getString("gurps_action_" .. sType));
			local sText = PowerActionManagerCore.getActionText(node);
			name.setEmptyText(sText ~= "" and sText or Interface.getString("gurps_action_step_name"));
		end
	end
end
