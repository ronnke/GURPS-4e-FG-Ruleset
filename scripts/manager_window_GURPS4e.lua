--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function updateControls(w, tControls, bReadOnly, bForceHide)
	local bAnyVisible = false;
	for _,sControl in ipairs(tControls) do
		bAnyVisible = WindowManager.callSafeControlUpdate(w, sControl, bReadOnly, bForceHide) or bAnyVisible;
	end
	return bAnyVisible;
end
