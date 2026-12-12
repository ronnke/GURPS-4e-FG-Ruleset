--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	if not conditions_list then
		return;
	end
	for _,w in ipairs(conditions_list.getWindows()) do
		local rEffect = w.getEffect and w.getEffect();
		if rEffect and not EffectManagerGURPS4e.hasConditionButton(rEffect.sName) then
			w.close();
		elseif rEffect then
			local rPreset = EffectManagerGURPS4e.getConditionEffect(rEffect.sName);
			rPreset.sDisplayName = rEffect.sDisplayName or EffectManagerGURPS4e.getConditionName(rEffect.sName);
			w.setEffect(rPreset);
		end
	end
end
