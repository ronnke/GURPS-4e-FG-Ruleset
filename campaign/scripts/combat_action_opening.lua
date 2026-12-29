--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _sName;

function onInit()
	local nodeAbility = AbilityActionManager.getOpeningAbility(getDatabaseNode());
	if not nodeAbility then
		return;
	end
	_sName = DB.getPath(nodeAbility, "name");
	DB.addHandler(_sName, "onUpdate", self.updateTitle);
	self.updateTitle();
	more.setValue(1);
end

function onClose()
	if _sName then
		DB.removeHandler(_sName, "onUpdate", self.updateTitle);
	end
end

function updateTitle()
	title.setValue(string.format(Interface.getString("gurps_action_opening_roll"), AbilityActionManager.getActionName(getDatabaseNode())));
	title.setTooltipText(title.getValue());
end
