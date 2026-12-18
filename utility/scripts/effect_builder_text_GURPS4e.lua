--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tPart = nil;
local _bLoading = false;

function setPart(tPart)
	_tPart = tPart;
	local bFlag = (tPart.sKind == EffectBuilderManager.PART_FLAG);
	_bLoading = true;
	text_label.setValue(Interface.getString("effect_builder_label_" .. tPart.sKind));
	text.setValue(tPart.sText or "");
	if bFlag then
		local tFlags = UtilityManager.copyDeep(EffectBuilderManager.getFlags());
		if not StringManager.contains(tFlags, tPart.sText) then
			table.insert(tFlags, tPart.sText);
		end
		local tItems = {};
		for _,sFlag in ipairs(tFlags) do
			table.insert(tItems, { sValue = sFlag, sText = EffectBuilderManager.getFlagLabel(sFlag), sTooltip = EffectBuilderManager.getFlagTooltip(sFlag) });
		end
		flag.setItems(tItems);
		flag.setValue(tPart.sText or "");
	end
	_bLoading = false;
	text_label.setVisible(not bFlag);
	text.setVisible(not bFlag);
	flag_label.setVisible(bFlag);
	flag.setVisible(bFlag);
end

function onFieldChanged()
	if _bLoading or not _tPart then
		return;
	end
	if _tPart.sKind == EffectBuilderManager.PART_FLAG then
		_tPart.sText = flag.getValue();
	else
		_tPart.sText = text.getValue();
	end
	parentcontrol.window.onPartChanged();
end
