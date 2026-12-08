--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local SUBJECT_TARGET = "T";

local _tPart = nil;
local _bLoading = false;

local function isTargetKeyword(sKeyword)
	return (sKeyword == EffectBuilderManagerGURPS4e.KEYWORD_IFT) or (sKeyword == EffectBuilderManagerGURPS4e.KEYWORD_ELSEIFT);
end

local function getKeywordBase(sKeyword)
	if sKeyword == EffectBuilderManagerGURPS4e.KEYWORD_ELSE then
		return EffectBuilderManagerGURPS4e.KEYWORD_ELSE;
	elseif (sKeyword == EffectBuilderManagerGURPS4e.KEYWORD_ELSEIF) or (sKeyword == EffectBuilderManagerGURPS4e.KEYWORD_ELSEIFT) then
		return EffectBuilderManagerGURPS4e.KEYWORD_ELSEIF;
	end
	return "";
end

local function composeKeyword(sBase, bTarget)
	if sBase == EffectBuilderManagerGURPS4e.KEYWORD_ELSE then
		return EffectBuilderManagerGURPS4e.KEYWORD_ELSE;
	elseif sBase == EffectBuilderManagerGURPS4e.KEYWORD_ELSEIF then
		return bTarget and EffectBuilderManagerGURPS4e.KEYWORD_ELSEIFT or EffectBuilderManagerGURPS4e.KEYWORD_ELSEIF;
	end
	return bTarget and EffectBuilderManagerGURPS4e.KEYWORD_IFT or EffectBuilderManagerGURPS4e.KEYWORD_IF;
end

function setPart(tPart)
	_tPart = tPart;
	_bLoading = true;
	keyword.setValue(getKeywordBase(tPart.sKeyword));
	subject.setValue(isTargetKeyword(tPart.sKeyword) and SUBJECT_TARGET or "");
	_bLoading = false;
	self.rebuildChecks();
end

function rebuildChecks()
	local bElse = (_tPart.sKeyword == EffectBuilderManagerGURPS4e.KEYWORD_ELSE);
	subject_label.setVisible(not bElse);
	subject.setVisible(not bElse);
	add_check.setVisible(not bElse);

	checks.closeAll();
	if not bElse then
		for nIndex,tCheck in ipairs(_tPart.tChecks) do
			checks.createWindow().setCheck(nIndex, tCheck);
		end
		checks.applySort();
	end
	checks.setVisible(not bElse);
end

function onFieldChanged()
	if _bLoading or not _tPart then
		return;
	end
	local bWasElse = (_tPart.sKeyword == EffectBuilderManagerGURPS4e.KEYWORD_ELSE);
	_tPart.sKeyword = composeKeyword(keyword.getValue(), subject.getValue() == SUBJECT_TARGET);
	local bElse = (_tPart.sKeyword == EffectBuilderManagerGURPS4e.KEYWORD_ELSE);
	if bWasElse and not bElse and (#_tPart.tChecks == 0) then
		table.insert(_tPart.tChecks, EffectBuilderManagerGURPS4e.newCheck());
	end
	if bWasElse ~= bElse then
		self.rebuildChecks();
	end
	parentcontrol.window.onPartChanged();
end

function onCheckChanged()
	parentcontrol.window.onPartChanged();
end

function addCheck()
	table.insert(_tPart.tChecks, EffectBuilderManagerGURPS4e.newCheck());
	self.rebuildChecks();
	parentcontrol.window.onPartChanged();
end

function removeCheck(nIndex)
	if #_tPart.tChecks <= 1 then
		return;
	end
	table.remove(_tPart.tChecks, nIndex);
	self.rebuildChecks();
	parentcontrol.window.onPartChanged();
end
