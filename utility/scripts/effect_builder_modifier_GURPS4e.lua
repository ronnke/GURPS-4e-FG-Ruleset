--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local APPLIES_ALL = "";
local APPLIES_ONLY = "only";
local APPLIES_EXCEPT = "except";

local _tCategoryTags = {};
local _tPart = nil;
local _bLoading = false;

function onInit()
	local tItems = {};
	for _,tCategory in ipairs(EffectBuilderManagerGURPS4e.getTagCategories()) do
		table.insert(tItems, { sValue = tCategory.sKey, sText = tCategory.sLabel, sTooltip = tCategory.sTooltip });
		_tCategoryTags[tCategory.sKey] = tCategory.tTags;
	end
	category.setItems(tItems);
	round.setItems({
		{ sValue = "", sText = Interface.getString("effect_builder_round_default"), sTooltip = Interface.getString("effect_builder_tooltip_round_default") },
		{ sValue = "up", sText = Interface.getString("effect_builder_round_up"), sTooltip = Interface.getString("effect_builder_tooltip_round_up") },
		{ sValue = "nearest", sText = Interface.getString("effect_builder_round_nearest"), sTooltip = Interface.getString("effect_builder_tooltip_round_nearest") },
	});
end

--
-- Filter words
--

local function splitWords(s)
	local tWords = {};
	for _,sWord in ipairs(StringManager.split(s or "", ",", true)) do
		if sWord ~= "" then
			table.insert(tWords, sWord);
		end
	end
	return tWords;
end

local function getAppliesMode(tPart)
	if #(tPart.tOnly or {}) > 0 then
		return APPLIES_ONLY;
	elseif #(tPart.tExcept or {}) > 0 then
		return APPLIES_EXCEPT;
	end
	return APPLIES_ALL;
end

local function getWordsText(tPart, sMode)
	if sMode == APPLIES_EXCEPT then
		return table.concat(tPart.tExcept, ", ");
	end
	local tWords = {};
	for _,s in ipairs(tPart.tOnly or {}) do
		table.insert(tWords, s);
	end
	for _,s in ipairs(tPart.tExcept or {}) do
		table.insert(tWords, "!" .. s);
	end
	return table.concat(tWords, ", ");
end

local function setFilters(tPart, sMode, sWords)
	tPart.tOnly, tPart.tExcept = {}, {};
	if sMode == APPLIES_ALL then
		return;
	end
	for _,sWord in ipairs(splitWords(sWords)) do
		local sExcept = sWord:match("^!%s*(.+)$");
		if sMode == APPLIES_EXCEPT then
			table.insert(tPart.tExcept, sExcept or sWord);
		elseif sExcept then
			table.insert(tPart.tExcept, sExcept);
		else
			table.insert(tPart.tOnly, sWord);
		end
	end
end

--
-- Editing
--

function setPart(tPart)
	_tPart = tPart;
	local sMode = getAppliesMode(tPart);
	_bLoading = true;
	local tCategory = EffectBuilderManagerGURPS4e.getTagCategory(tPart.sTag);
	category.setValue(tCategory and tCategory.sKey or "");
	self.refreshTagChoices();
	tag.setValue(tPart.sTag);
	self.refreshTagOptions();
	amount.setValue(tPart.sAmount);
	value.setValue(tPart.sValue or "");
	round.setValue(tPart.sRound or "");
	applies.setValue(sMode);
	words.setValue(getWordsText(tPart, sMode));
	selftarget.setValue(tPart.sSelf or "");
	_bLoading = false;
	self.refreshFields();
end

function refreshTagChoices()
	local tItems = {};
	for _,sTag in ipairs(_tCategoryTags[category.getValue()] or {}) do
		table.insert(tItems, { sValue = sTag, sText = EffectBuilderManagerGURPS4e.getTagChoiceLabel(sTag), sTooltip = EffectBuilderManagerGURPS4e.getTagChoiceTooltip(sTag) });
	end
	tag.setItems(tItems);
	tag_label.setVisible(#tItems > 1);
	tag.setVisible(#tItems > 1);
end

function onCategoryChanged()
	if _bLoading then
		return;
	end
	_bLoading = true;
	self.refreshTagChoices();
	tag.setValue(tag.getValues()[1] or "");
	_bLoading = false;
	self.onTagChanged();
end

function refreshTagOptions()
	local tKinds = {};
	for _,sKind in ipairs(EffectBuilderManagerGURPS4e.getAmountKinds(tag.getValue())) do
		table.insert(tKinds, { sValue = sKind, sText = Interface.getString("effect_builder_amount_" .. sKind), sTooltip = Interface.getString("effect_builder_tooltip_amount_" .. sKind) });
	end
	amount.setItems(tKinds);

	local tWords = {};
	for _,sWord in ipairs(EffectBuilderManagerGURPS4e.getSuggestions(tag.getValue(), parentcontrol.window.getBearerNode())) do
		table.insert(tWords, { sValue = sWord, sText = sWord });
	end
	suggestions.setItems(tWords);
end

function refreshFields()
	local sAmount = amount.getValue();
	local bAmount = (amount.getValueCount() > 0);
	local bValue = bAmount and EffectBuilderManagerGURPS4e.hasAmountValue(sAmount);
	local bRound = bValue and EffectBuilderManagerGURPS4e.hasRounding(tag.getValue(), sAmount);
	local bWords = (applies.getValue() ~= APPLIES_ALL);
	amount_label.setVisible(bAmount);
	amount.setVisible(bAmount);
	value.setVisible(bValue);
	round_label.setVisible(bRound);
	round.setVisible(bRound);
	words_label.setVisible(bWords);
	words.setVisible(bWords);
	suggestions_label.setVisible(bWords);
	suggestions.setVisible(bWords);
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
	self.refreshFields();
	self.onFieldChanged();
end

function onAppliesChanged()
	if _bLoading then
		return;
	end
	self.refreshFields();
	self.onFieldChanged();
end

function addWord(sWord)
	if _bLoading or (sWord == "") then
		return;
	end
	local tWords = splitWords(words.getValue());
	if not StringManager.contains(tWords, sWord) then
		table.insert(tWords, sWord);
	end
	words.setValue(table.concat(tWords, ", "));
	_bLoading = true;
	suggestions.setValue("");
	_bLoading = false;
end

function onFieldChanged()
	if _bLoading or not _tPart then
		return;
	end
	_tPart.sTag = tag.getValue();
	_tPart.sAmount = amount.getValue();
	_tPart.sValue = value.isVisible() and value.getValue() or "";
	_tPart.sRound = round.isVisible() and round.getValue() or "";
	_tPart.sSelf = selftarget.getValue();
	setFilters(_tPart, applies.getValue(), words.getValue());
	parentcontrol.window.onPartChanged();
end
