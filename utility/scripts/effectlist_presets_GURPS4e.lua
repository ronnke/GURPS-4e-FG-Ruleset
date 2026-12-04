-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Condition buttons add the duration, expiration and tags from DataCommon.conditionpresets.
-- They time on the bearer's turn ("target" init source), so All-Out Defense lasts until the
-- bearer's next turn [B366].

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	if not conditions_list then
		return;
	end
	local tPresets = DataCommon.conditionpresets or {};
	for _,w in ipairs(conditions_list.getWindows()) do
		local rEffect = w.getEffect and w.getEffect();
		if rEffect then
			local tPreset = tPresets[(rEffect.sName or "")] or {};
			local sName = tPreset.sEffectName or rEffect.sName;
			if (tPreset.sTags or "") ~= "" then
				sName = sName .. "; " .. tPreset.sTags;
			end
			w.setEffect({
				sName = sName,
				sDisplayName = rEffect.sDisplayName or rEffect.sName,
				nDuration = tPreset.nDuration or 0,
				sExpiration = tPreset.sExpiration or "",
				sInitSource = "target",
			});
		end
	end
end
