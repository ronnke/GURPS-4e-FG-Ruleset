--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
	if actionmode then
		DB.addHandler(DB.getPath(getDatabaseNode(), "combat.*.*.isHidden"), "onUpdate", self.updateEquipment);
		self.updateMode();
	end
end

function onClose()
	if actionmode then
		DB.removeHandler(DB.getPath(getDatabaseNode(), "combat.*.*.isHidden"), "onUpdate", self.updateEquipment);
	end
end

function onLockModeChanged(bReadOnly)
	self.updateVisibility(bReadOnly);
	if quickactions and quickactions.subwindow then
		quickactions.subwindow.updateMode();
	end
end

function updateMode()
	if not quickactions or not actionmode or not modehint then
		return;
	end
	local sMode = actionmode.getValue() or "";
	local bActions = sMode == "prepare" or sMode == "combat";
	modehint.setValue(Interface.getString("gurps_hint_" .. (bActions and sMode or "standard")));
	if bActions and not quickactions.subwindow then
		quickactions.setValue("gurps_quick_actions", getDatabaseNode());
	end
	quickactions.setVisible(bActions);
	if quickactions.subwindow then
		quickactions.subwindow.updateMode();
	end
	self.updateEquipment();
end

function updateEquipment()
	for _,c in ipairs({ meleecombat, rangedcombat, defenses }) do
		if c.subwindow and c.subwindow.list then
			c.subwindow.list.applyFilter();
		end
	end
end

function updateVisibility(bReadOnly)
	local node = getDatabaseNode();
	if not node then
		return;
	end

	local bShowAll = not bReadOnly;
	meleecombat.setVisible(bShowAll or CharManager.hasMeleeWeapons(node));
	rangedcombat.setVisible(bShowAll or CharManager.hasRangedWeapons(node));
	defenses.setVisible(bShowAll or CharManager.hasDefenses(node));
end
