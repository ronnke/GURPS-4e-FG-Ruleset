--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local function addGroup(sTitleRes, aPresets)
	if #aPresets == 0 then
		return;
	end
	table.sort(aPresets, function(a, b)
		return a.sDisplayName:lower() < b.sDisplayName:lower();
	end);
	local wGroup = condition_groups.createWindow();
	wGroup.header.setValue(Interface.getString(sTitleRes));
	for _,rPreset in ipairs(aPresets) do
		wGroup.buttons.createWindow().setEffect(rPreset);
	end
end

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	if not conditions_list then
		return;
	end

	-- Keep CoreRPG's lights and use its populated list as the source of visible conditions.
	conditions_label.setVisible(false);
	conditions_list.setVisible(false);
	local tPresets = {};
	for _,w in ipairs(conditions_list.getWindows()) do
		local rEffect = w.getEffect and w.getEffect();
		if rEffect and EffectManagerGURPS4e.hasConditionButton(rEffect.sName) then
			local rPreset = EffectManagerGURPS4e.getConditionEffect(rEffect.sName);
			rPreset.sDisplayName = rEffect.sDisplayName or EffectManagerGURPS4e.getConditionName(rEffect.sName);
			tPresets[rEffect.sName:lower()] = rPreset;
		end
		w.close();
	end

	for _,tGroup in ipairs(DataCommon.conditionbuttongroups) do
		local aPresets = {};
		for _,sCondition in ipairs(tGroup.aConditions) do
			local sKey = sCondition:lower();
			if tPresets[sKey] then
				table.insert(aPresets, tPresets[sKey]);
				tPresets[sKey] = nil;
			end
		end
		addGroup(tGroup.sTitleRes, aPresets);
	end
	local aOther = {};
	for _,rPreset in pairs(tPresets) do
		table.insert(aOther, rPreset);
	end
	addGroup("effect_group_other", aOther);
end
