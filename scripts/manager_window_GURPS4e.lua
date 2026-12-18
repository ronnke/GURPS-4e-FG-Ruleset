--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tPendingActionScroll;

function scrollToPendingAction(cActions)
	local tPending = _tPendingActionScroll;
	if not tPending or not cActions or not cActions.isVisible() then
		return;
	end
	local wCombatant = cActions.window;
	if WindowManager.getDatabasePath(wCombatant) ~= tPending.sCombatantPath then
		return;
	end
	-- The damage list keeps the current hit in view as new hits arrive.
	for _,wAction in ipairs(cActions.getWindows(tPending.sSection ~= "sub_damage")) do
		if WindowManager.getDatabasePath(wAction) == tPending.sActionPath then
			_tPendingActionScroll = nil;
			wCombatant.windowlist.scrollToWindow(wCombatant, nil, true);
			return;
		end
	end
end

function showPendingAction(sActionPath, sCombatantPath, sSection)
	if not sActionPath or sActionPath == "" or not sCombatantPath or sCombatantPath == "" then
		return;
	end
	local tPending = { sActionPath = sActionPath, sCombatantPath = sCombatantPath, sSection = sSection };
	_tPendingActionScroll = tPending;
	local sClass = Session.IsHost and "combattracker_host" or "combattracker_client";
	local wTracker = Interface.openWindow(sClass, CombatManager.CT_MAIN_PATH);
	if not wTracker or _tPendingActionScroll ~= tPending then
		return;
	end
	for _,wCombatant in ipairs(wTracker.list.getWindows(true)) do
		if WindowManager.getDatabasePath(wCombatant) == sCombatantPath then
			WindowManagerGURPS4e.scrollToPendingAction(wCombatant[sSection]);
			return;
		end
	end
end

function updateControls(w, tControls, bReadOnly, bForceHide)
	local bAnyVisible = false;
	for _,sControl in ipairs(tControls) do
		bAnyVisible = WindowManager.callSafeControlUpdate(w, sControl, bReadOnly, bForceHide) or bAnyVisible;
	end
	return bAnyVisible;
end
