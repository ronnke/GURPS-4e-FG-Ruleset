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
	if cActions ~= wCombatant[tPending.sSection] then
		return;
	end
	local bFound = false;
	if cActions.hasPrompt then
		bFound = cActions.hasPrompt(tPending.sActionPath);
	else
		for _,wAction in ipairs(cActions.getWindows()) do
			if WindowManager.getDatabasePath(wAction) == tPending.sActionPath then
				bFound = true;
				break;
			end
		end
	end
	if bFound then
		_tPendingActionScroll = nil;
		wCombatant.windowlist.scrollToWindow(wCombatant, cActions, true);
	end
end

function showPendingAction(sActionPath, sCombatantPath, sSection)
	if not sActionPath or sActionPath == "" or not sCombatantPath or sCombatantPath == "" then
		return;
	end
	local tPending = { sActionPath = sActionPath, sCombatantPath = sCombatantPath, sSection = sSection };
	_tPendingActionScroll = tPending;
	local wTracker = Interface.openWindow("combattracker_host", CombatManager.CT_MAIN_PATH);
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

-- Each handler is { sPath, sEvent, fn }
function replaceHandlers(tOld, tNew)
	for _,t in ipairs(tOld) do
		DB.removeHandler(t[1], t[2], t[3]);
	end
	for _,t in ipairs(tNew) do
		DB.addHandler(t[1], t[2], t[3]);
	end
	return tNew;
end

function updateControls(w, tControls, bReadOnly, bForceHide)
	local bAnyVisible = false;
	for _,sControl in ipairs(tControls) do
		bAnyVisible = WindowManager.callSafeControlUpdate(w, sControl, bReadOnly, bForceHide) or bAnyVisible;
	end
	return bAnyVisible;
end
