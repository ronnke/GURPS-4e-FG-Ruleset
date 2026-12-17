--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onLockModeChanged(bReadOnly)
	WindowManager.callSafeControlsSetLockMode(self, { "pts", "type" }, bReadOnly);
	divider1.setVisible(WindowManager.getAnyControlVisible(self, { "type", "pts" }));

	WindowManager.callSafeControlsSetLockMode(self, { "strength", "dexterity", "intelligence", "health", "hitpoints", "will", "perception", "fatiguepoints" }, bReadOnly);
	WindowManager.callSafeControlsSetLockMode(self, { "basicspeed", "move", "sizemodifier", "reach", "swing", "thrust", "reactionmodifiers" }, bReadOnly);

	WindowManager.callSafeControlsSetLockMode(self, { "traits" }, bReadOnly);
	local bShow = not bReadOnly or WindowManager.getAnyControlVisible(self, { "traits" })
			or DB.getChild(getDatabaseNode(), "traits.combataction") ~= nil;
	traits_label.setVisible(bShow);
	iactions.setVisible(bShow);
	AbilityActionsGURPS4e.updateSheetActions(self, bReadOnly);
end

function onDrop(_, _, draginfo)
	return CharDropManagerGURPS4e.handleNPCDrop(getDatabaseNode(), draginfo, "main", WindowManager.getReadOnlyState(getDatabaseNode()));
end
