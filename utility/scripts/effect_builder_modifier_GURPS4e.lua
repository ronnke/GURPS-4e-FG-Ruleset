--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tPart = nil;
local _bLoading = false;

function onInit()
	local tItems = {};
	for _,tGroup in ipairs(EffectBuilderManagerGURPS4e.getTagGroups()) do
		for _,sTag in ipairs(tGroup.tTags) do
			table.insert(tItems, { sValue = sTag, sText = string.format("%s: %s", tGroup.sLabel, EffectBuilderManagerGURPS4e.getTagLabel(sTag)) });
		end
	end
	tag.setItems(tItems);
	round.setItems({
		{ sValue = "", sText = Interface.getString("effect_builder_round_default") },
		{ sValue = "up", sText = Interface.getString("effect_builder_round_up") },
		{ sValue = "nearest", sText = Interface.getString("effect_builder_round_nearest") },
	});
end

local function joinWords(tWords)
	return table.concat(tWords or {}, ", ");
end

local function splitWords(s)
	local tWords = {};
	for _,sWord in ipairs(StringManager.split(s or "", ",", true)) do
		if sWord ~= "" then
			table.insert(tWords, sWord);
		end
	end
	return tWords;
end

function setPart(tPart)
	_tPart = tPart;
	_bLoading = true;
	tag.setValue(tPart.sTag);
	self.refreshTagOptions();
	amount.setValue(tPart.sAmount);
	value.setValue(tPart.sValue or "");
	round.setValue(tPart.sRound or "");
	only.setValue(joinWords(tPart.tOnly));
	except.setValue(joinWords(tPart.tExcept));
	selftarget.setValue(tPart.sSelf or "");
	_bLoading = false;
	self.refreshAmountFields();
end

function refreshTagOptions()
	local tKinds = {};
	for _,sKind in ipairs(EffectBuilderManagerGURPS4e.getAmountKinds(tag.getValue())) do
		table.insert(tKinds, { sValue = sKind, sText = Interface.getString("effect_builder_amount_" .. sKind) });
	end
	amount.setItems(tKinds);
	amount.setVisible(#tKinds > 0);
	amount_label.setVisible(#tKinds > 0);

	local tWords = {};
	for _,sWord in ipairs(EffectBuilderManagerGURPS4e.getSuggestions(tag.getValue(), parentcontrol.window.getBearerNode())) do
		table.insert(tWords, { sValue = sWord, sText = sWord });
	end
	only_add.setItems(tWords);
	except_add.setItems(tWords);
end

function refreshAmountFields()
	local sAmount = amount.getValue();
	local bValue = (sAmount ~= "") and EffectBuilderManagerGURPS4e.hasAmountValue(sAmount);
	local bRound = EffectBuilderManagerGURPS4e.hasRounding(sAmount);
	value_label.setVisible(bValue);
	value.setVisible(bValue);
	round_label.setVisible(bRound);
	round.setVisible(bRound);
end

function onTagChanged()
	if _bLoading then
		return;
	end
	local sAmount = amount.getValue();
	_bLoading = true;
	self.refreshTagOptions();
	amount.setValue(sAmount);
	if (amount.getValue() == "") and (amount.getValueCount() > 0) then
		amount.setValue(amount.getValues()[1]);
	end
	_bLoading = false;
	self.onAmountChanged();
end

function onAmountChanged()
	if _bLoading then
		return;
	end
	self.refreshAmountFields();
	self.onFieldChanged();
end

function addWord(cTarget, sWord)
	if _bLoading or (sWord == "") then
		return;
	end
	local tWords = splitWords(cTarget.getValue());
	if not StringManager.contains(tWords, sWord) then
		table.insert(tWords, sWord);
	end
	cTarget.setValue(joinWords(tWords));
	_bLoading = true;
	only_add.setValue("");
	except_add.setValue("");
	_bLoading = false;
end

function onFieldChanged()
	if _bLoading or not _tPart then
		return;
	end
	_tPart.sTag = tag.getValue();
	_tPart.sAmount = amount.getValue();
	_tPart.sValue = value.getValue();
	_tPart.sRound = round.getValue();
	_tPart.tOnly = splitWords(only.getValue());
	_tPart.tExcept = splitWords(except.getValue());
	_tPart.sSelf = selftarget.getValue();
	parentcontrol.window.onPartChanged();
end
