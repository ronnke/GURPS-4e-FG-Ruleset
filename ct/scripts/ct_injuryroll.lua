--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	update();
end

function update()
	local tInfo = InjuryRollPendingManager.getPendingInfo(getDatabaseNode());
	if not tInfo then
		if not Session.IsHost and InjuryRollPendingManager.isPendingPrivate(getDatabaseNode()) then
			windowlist.applyFilter();
		end
		return;
	end
	title.setValue(tInfo.sTitle);
	label_score.setValue(tInfo.sAttribute .. ":");
	score.setValue(tInfo.sScore);
	modifier.setValue(tInfo.sModifier);
	target.setValue(tInfo.sTarget);
	note.setValue(tInfo.sNote);
	note.setVisible(tInfo.sNote ~= "");
	roll.setVisible(Session.IsHost or not tInfo.bChooseGroinPenalty);
	roll_groin_penalty.setVisible(Session.IsHost and tInfo.bChooseGroinPenalty);
	windowlist.applySort();
end

function performRoll(bApplyGroinPenalty)
	InjuryRollPendingManager.performPendingRoll(getDatabaseNode(), bApplyGroinPenalty);
end

function removeEntry()
	InjuryRollPendingManager.removePending(getDatabaseNode());
end
