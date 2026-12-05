--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local tInfo = ActionInjuryRoll.getPendingInfo(getDatabaseNode());
	if not tInfo then
		return;
	end
	title.setValue(tInfo.sTitle);
	label_score.setValue(tInfo.sAttribute .. ":");
	score.setValue(tInfo.sScore);
	modifier.setValue(tInfo.sModifier);
	target.setValue(tInfo.sTarget);
	note.setValue(tInfo.sNote);
	note.setVisible(tInfo.sNote ~= "");
	windowlist.applySort();
end

function roll()
	ActionInjuryRoll.performPendingRoll(getDatabaseNode());
end

function removeEntry()
	ActionInjuryRoll.removePending(getDatabaseNode());
end
