-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Layered over CoreRPG's preset list: CoreRPG builds a button per condition with the name only.
-- Conditions listed in DataCommon.conditionpresets also get their duration, expiration and modifier
-- tags; the button still shows the condition's name.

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
			local sName = rEffect.sName;
			if (tPreset.sTags or "") ~= "" then
				sName = sName .. "; " .. tPreset.sTags;
			end
			w.setEffect({
				sName = sName,
				sDisplayName = rEffect.sDisplayName or rEffect.sName,
				nDuration = tPreset.nDuration or 0,
				sExpiration = tPreset.sExpiration or "",
			});
		end
	end
end
