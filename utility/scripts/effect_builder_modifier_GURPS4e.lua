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
	for _,tCategory in ipairs(EffectBuilderManager.getTagCategories()) do
		table.insert(tItems, { sValue = tCategory.sKey, sText = tCategory.sLabel, sTooltip = tCategory.sTooltip });
		_tCategoryTags[tCategory.sKey] = tCategory.tTags;
	end
	category.setItems(tItems);

	local tTimings = {};
	for _,sTiming in ipairs(EffectBuilderManager.getTimings()) do
		table.insert(tTimings, { sValue = sTiming, sText = Interface.getString("effect_builder_timing_" .. sTiming), sTooltip = Interface.getString("effect_builder_tooltip_timing_" .. sTiming) });
	end
	timing.setItems(tTimings);
end

--
-- Filter words
--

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

local function setFilters(tPart, sMode, sWords, sAlso)
	tPart.tOnly, tPart.tExcept, tPart.tAlso = {}, {}, {};
	if sMode == APPLIES_ALL then
		return;
	end
	tPart.tAlso = EffectSyntaxManager.splitFilters(sAlso);
	for _,sWord in ipairs(EffectSyntaxManager.splitFilters(sWords)) do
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
	local tCategory = EffectBuilderManager.getTagCategory(tPart.sTag);
	category.setValue(tCategory and tCategory.sKey or "");
	self.refreshTagChoices();
	tag.setValue(tPart.sTag);
	self.refreshTagOptions();
	amount.setValue(tPart.sAmount);
	value.setValue(tPart.sValue or "");
	round.setValue(tPart.sRound or "");
	what.setValue(tPart.sWhat or "");
	timing.setValue(tPart.sTiming or EffectSyntaxManager.TIMING_ADD);
	applies.setValue(sMode);
	words.setValue(getWordsText(tPart, sMode));
	also.setValue(table.concat(tPart.tAlso or {}, ", "));
	selftarget.setValue(tPart.sSelf or "");
	onlyif.setValue(tPart.sIf or "");
	onlyif_text.setValue(tPart.sIfText or "");
	_bLoading = false;
	self.refreshFields();
end

function refreshTagChoices()
	local tItems = {};
	for _,sTag in ipairs(_tCategoryTags[category.getValue()] or {}) do
		table.insert(tItems, { sValue = sTag, sText = EffectBuilderManager.getTagChoiceLabel(sTag), sTooltip = EffectBuilderManager.getTagChoiceTooltip(sTag) });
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

local function getListItems(tValues)
	local tItems = {};
	for _,sValue in ipairs(tValues) do
		table.insert(tItems, { sValue = sValue, sText = sValue });
	end
	return tItems;
end

function refreshTagOptions()
	local sTag = tag.getValue();
	local bAction = EffectSyntaxManager.isActionTag(sTag);
	local tKinds = {};
	for _,sKind in ipairs(EffectBuilderManager.getAmountKinds(sTag)) do
		table.insert(tKinds, { sValue = sKind, sText = Interface.getString("effect_builder_amount_" .. (bAction and "points" or sKind)), sTooltip = Interface.getString("effect_builder_tooltip_amount_" .. sKind) });
	end
	amount.setItems(tKinds);
	round.setItems(EffectBuilderManager.getRoundingChoices(sTag));

	local tWords = getListItems(EffectBuilderManager.getSuggestions(sTag, parentcontrol.window.getBearerNode()));
	suggestions.setItems(tWords);
	also_suggestions.setItems(tWords);
	if bAction then
		local bDamage = (sTag == EffectManagerGURPS4e.TAG_TAKE_DAMAGE);
		what_label.setValue(Interface.getString(bDamage and "effect_builder_label_what_takedmg" or "effect_builder_label_what_cost"));
		what_suggestions.setItems(getListItems(EffectBuilderManager.getWhatSuggestions(sTag, parentcontrol.window.getBearerNode())));
	end
end

function refreshFields()
	local sAmount = amount.getValue();
	local bAmount = (amount.getValueCount() > 0);
	local bValue = bAmount and EffectBuilderManager.hasAmountValue(sAmount);
	local bRound = bValue and EffectBuilderManager.hasRounding(tag.getValue(), sAmount);
	local bAction = EffectSyntaxManager.isActionTag(tag.getValue());
	local bFilters = EffectBuilderManager.hasFilters(tag.getValue(), timing.getValue());
	local bWords = bFilters and (applies.getValue() ~= APPLIES_ALL);
	local bSelf = bFilters and EffectBuilderManager.hasOtherParticipant(tag.getValue());
	local bOnlyIf = (onlyif.getValue() ~= "");
	what_label.setVisible(bAction);
	what.setVisible(bAction);
	what_suggestions.setVisible(bAction);
	timing_label.setVisible(bAction);
	timing.setVisible(bAction);
	applies_label.setVisible(bFilters);
	applies.setVisible(bFilters);
	amount_label.setVisible(bAmount);
	amount.setVisible(bAmount);
	value.setVisible(bValue);
	round_label.setVisible(bRound);
	round.setVisible(bRound);
	words_label.setVisible(bWords);
	words.setVisible(bWords);
	suggestions_label.setVisible(bWords);
	suggestions.setVisible(bWords);
	also_label.setVisible(bWords);
	also.setVisible(bWords);
	also_suggestions.setVisible(bWords);
	onlyif_text.setVisible(bOnlyIf);
	selftarget_label.setVisible(bSelf);
	selftarget.setVisible(bSelf);
end

function onTagChanged()
	if _bLoading then
		return;
	end
	local sAmount, sRound = amount.getValue(), round.getValue();
	_bLoading = true;
	self.refreshTagOptions();
	amount.setValue(sAmount);
	round.setValue(sRound);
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

function onLayoutChanged()
	if _bLoading then
		return;
	end
	self.refreshFields();
	self.onFieldChanged();
end

local function clearChoice(cList)
	_bLoading = true;
	cList.setValue("");
	cList.refreshDisplay();
	_bLoading = false;
end

function addWord(cWords, cList)
	local sWord = cList.getValue();
	if _bLoading or (sWord == "") then
		return;
	end
	local tWords = EffectSyntaxManager.splitFilters(cWords.getValue());
	if not StringManager.contains(tWords, sWord) then
		table.insert(tWords, sWord);
	end
	cWords.setValue(table.concat(tWords, ", "));
	clearChoice(cList);
end

function addWhat()
	local sNew = what_suggestions.getValue();
	if _bLoading or (sNew == "") then
		return;
	end
	what.setValue(EffectBuilderManager.addWhat(tag.getValue(), what.getValue(), sNew));
	clearChoice(what_suggestions);
end

function onFieldChanged()
	if _bLoading or not _tPart then
		return;
	end
	_tPart.sTag = tag.getValue();
	_tPart.sAmount = amount.getValue();
	_tPart.sValue = value.isVisible() and value.getValue() or "";
	_tPart.sRound = round.isVisible() and round.getValue() or "";
	_tPart.sWhat = what.isVisible() and what.getValue() or nil;
	_tPart.sTiming = timing.isVisible() and timing.getValue() or nil;
	_tPart.sSelf = selftarget.isVisible() and selftarget.getValue() or "";
	_tPart.sIf = onlyif.getValue();
	_tPart.sIfText = onlyif_text.getValue();
	setFilters(_tPart, applies.getValue(), words.getValue(), also.getValue());
	parentcontrol.window.onPartChanged();
end
