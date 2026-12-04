--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local nodeRecord = getDatabaseNode();
	local bReadOnly = WindowManager.getReadOnlyState(nodeRecord);
	local bSkill = LibraryDataGURPS4e.isSkill(nodeRecord);
	local bSpell = LibraryDataGURPS4e.isSpell(nodeRecord);
	local bPower = LibraryDataGURPS4e.isPower(nodeRecord);
	local bOther = LibraryDataGURPS4e.isOther(nodeRecord);

	divider1.setVisible(WindowManagerGURPS4e.updateControls(self, { "type", "subtype", "page" }, bReadOnly));
	divider2.setVisible(WindowManagerGURPS4e.updateControls(self, { "skilltype", "skilldefault", "skillprerequisite" }, bReadOnly, not bSkill));
	divider3.setVisible(WindowManagerGURPS4e.updateControls(self, { "spellcollege", "spellclass", "spelltype", "spellresist", "spellduration", "spellcost", "spelltimetocast", "spellprerequisite" }, bReadOnly, not bSpell));
	divider4.setVisible(WindowManagerGURPS4e.updateControls(self, { "powerskill", "powerdefault" }, bReadOnly, not bPower));
	divider5.setVisible(WindowManagerGURPS4e.updateControls(self, { "otherpoints", "otherlevel", "otherdefault" }, bReadOnly, not bOther));

	text.setReadOnly(bReadOnly);
end
