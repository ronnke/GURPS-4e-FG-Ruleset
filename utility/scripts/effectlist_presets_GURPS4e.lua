-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Layered over CoreRPG's preset list: CoreRPG builds a button per condition with the name only.
-- Conditions listed in DataCommon.conditionpresets also get their duration and expiration.

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	if not conditions_list or not DataCommon.conditionpresets then
		return;
	end
	for _,w in ipairs(conditions_list.getWindows()) do
		local rEffect = w.getEffect and w.getEffect();
		local tPreset = rEffect and DataCommon.conditionpresets[(rEffect.sName or "")];
		if tPreset then
			w.setEffect({
				sName = rEffect.sName,
				sDisplayName = rEffect.sDisplayName,
				nDuration = tPreset.nDuration or 0,
				sExpiration = tPreset.sExpiration or "",
			});
		end
	end
end
