--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function updatePrompt()
	local tInfo = InjuryRollPendingManager.getPendingInfo(getDatabaseNode());
	if not tInfo then
		return;
	end
	type_display.setValue(tInfo.sTitle);
	label_score.setValue(tInfo.sAttribute);
	score.setValue(tInfo.sScore);
	modifier.setValue(tInfo.sModifier);
	effects.setValue(tInfo.sEffects);
	target.setValue(tInfo.sTarget);

	local bRoll = Session.IsHost or not tInfo.bChooseGroinPenalty;
	local bPenalty = Session.IsHost and tInfo.bChooseGroinPenalty;
	roll.setVisible(bRoll);
	roll_groin_penalty.setVisible(bPenalty);
	clear.setAnchor("right", "anchor_section", "right", "absolute", bPenalty and -243 or (bRoll and -145 or -5));

	-- Give long instructions and narrow client trackers the entire line.
	local bInline = Session.IsHost and not bPenalty and #tInfo.sNote <= 32;
	inline_note.setValue(bInline and tInfo.sNote or "");
	note.setValue(tInfo.sNote);
	note.setVisible(not bInline and tInfo.sNote ~= "");
end

function performRoll(bApplyGroinPenalty)
	InjuryRollPendingManager.performPendingRoll(getDatabaseNode(), bApplyGroinPenalty);
end

function removeEntry()
	InjuryRollPendingManager.removePending(getDatabaseNode());
end
