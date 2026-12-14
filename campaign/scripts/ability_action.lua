--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	DB.addHandler(DB.getPath(getDatabaseNode(), "type"), "onUpdate", self.updateMode);
	self.updateMode();
end

function onClose()
	DB.removeHandler(DB.getPath(getDatabaseNode(), "type"), "onUpdate", self.updateMode);
end

function updateMode()
	local node = getDatabaseNode();
	local sType = PowerActionManagerCore.getActionType(node);
	local bEdit = windowlist.window.canEdit();
	local bConfigure = bEdit and windowlist.window.seqenabled.getValue() == 1;
	seqwhen.setVisible(bConfigure);
	expression.setAnchor("left", "", "left", "absolute", bConfigure and 209 or 112);
	expression.setReadOnly(not bEdit);
	duration.setReadOnly(not bEdit);
	duration.setVisible(sType == "effect");
	idelete.setVisible(bEdit);
	if sType ~= "" then
		kind.setValue(Interface.getString("gurps_action_" .. sType));
		expression.setTooltipText(Interface.getString("gurps_action_hint_" .. sType));
		execute.setIcons(PowerActionManagerCore.getActionButtonIcons(node));
	end
end
