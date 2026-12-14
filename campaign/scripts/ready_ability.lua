--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	local sKind = AbilityActionsGURPS4e.getKind(getDatabaseNode());
	kind.setValue(Interface.getString("gurps_action_" .. sKind:lower()));
	self.updateMode();
end

function canEdit()
	return windowlist.window.isPreparing() and not WindowManager.getWindowReadOnlyState(self);
end

function updateMode()
	local bEdit = self.canEdit();
	actionready.setVisible(windowlist.window.isPreparing());
	actionready.setReadOnly(not bEdit);
	add_heal.setVisible(bEdit);
	add_damage.setVisible(bEdit);
	add_effect.setVisible(bEdit);
	name.setAnchor("right", "contentanchor", "right", "absolute", bEdit and -267 or -43);
	for _,w in pairs(actions.getWindows()) do
		w.updateMode();
	end
end

function addAction(sType)
	if self.canEdit() then
		AbilityActionsGURPS4e.addAction(getDatabaseNode(), sType);
	end
end
