-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Layered over CoreRPG's preset list: CoreRPG builds a button per condition with the name only.
-- Conditions listed in DataCommon.conditionpresets also get their duration, expiration and modifier
-- tags; the button still shows the condition's name.
--
-- Every condition button times its effect on the bearer's turn (CoreRPG's "target" init source):
-- a condition is the bearer's own state, so All-Out Defense lasts until the bearer's next turn
-- [B366], whoever was active when it was added. The effect keeps its source (CoreRPG uses the active
-- combatant), so IFT: and targeted effects still know who applied it.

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
