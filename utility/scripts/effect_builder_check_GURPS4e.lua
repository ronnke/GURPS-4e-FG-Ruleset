--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _nIndex = 0;
local _tCheck = nil;
local _bLoading = false;

function setCheck(nIndex, tCheck)
	_nIndex = nIndex;
	_tCheck = tCheck;
	_bLoading = true;

	local tItems = { { sValue = "", sText = Interface.getString("effect_builder_check_raw"), sTooltip = Interface.getString("effect_builder_tooltip_check_raw") } };
	local tChecks = EffectBuilderManagerGURPS4e.getConditionalChecks();
	if ((tCheck.sCheck or "") ~= "") and not StringManager.contains(tChecks, tCheck.sCheck) then
		table.insert(tChecks, tCheck.sCheck);
	end
	for _,sCheck in ipairs(tChecks) do
		table.insert(tItems, { sValue = sCheck, sText = EffectBuilderManagerGURPS4e.getCheckLabel(sCheck), sTooltip = EffectBuilderManagerGURPS4e.getCheckTooltip(sCheck) });
	end
	check.setItems(tItems);

	join.setVisible(nIndex > 1);
	join.setValue((tCheck.sJoin == EffectBuilderManagerGURPS4e.JOIN_OR) and EffectBuilderManagerGURPS4e.JOIN_OR or "");
	negate.setValue(tCheck.bNot and "!" or "");
	check.setValue(tCheck.sCheck or "");
	_bLoading = false;
	self.refreshValueField();
end

function getIndex()
	return _nIndex;
end

local function findSuggestion(tSuggestions, sValue)
	local sLower = (sValue or ""):lower();
	for _,s in ipairs(tSuggestions) do
		if s:lower() == sLower then
			return s;
		end
	end
	return nil;
end

function refreshValueField()
	local sValue = _tCheck.sValue or "";
	local tSuggestions = EffectBuilderManagerGURPS4e.getCheckSuggestions(check.getValue());
	local bList = (#tSuggestions > 0);

	_bLoading = true;
	if bList then
		local sMatch = findSuggestion(tSuggestions, sValue);
		if not sMatch and (sValue ~= "") then
			table.insert(tSuggestions, 1, sValue);
			sMatch = sValue;
		end
		local tItems = {};
		for _,s in ipairs(tSuggestions) do
			table.insert(tItems, { sValue = s, sText = s });
		end
		value_list.setItems(tItems);
		value_list.setValue(sMatch or "");
	else
		value.setValue(sValue);
	end
	_bLoading = false;

	value_list.setVisible(bList);
	value.setVisible(not bList);
end

function onCheckChanged()
	if _bLoading or not _tCheck then
		return;
	end
	_tCheck.sValue = "";
	self.refreshValueField();
	self.onFieldChanged();
end

function onFieldChanged()
	if _bLoading or not _tCheck then
		return;
	end
	if _nIndex > 1 then
		_tCheck.sJoin = (join.getValue() == EffectBuilderManagerGURPS4e.JOIN_OR) and EffectBuilderManagerGURPS4e.JOIN_OR or EffectBuilderManagerGURPS4e.JOIN_AND;
	end
	_tCheck.bNot = (negate.getValue() == "!");
	_tCheck.sCheck = check.getValue();
	_tCheck.sValue = value_list.isVisible() and value_list.getValue() or value.getValue();
	windowlist.window.onCheckChanged();
end

function remove()
	windowlist.window.removeCheck(_nIndex);
end
