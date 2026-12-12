--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tModel = { sName = "", tParts = {} };
local _nSelected = 0;
local _bDirty = false;
local _bChangedElsewhere = false;
local _bLoading = false;

function onInit()
	local node = getDatabaseNode();
	DB.addHandler(DB.getPath(node, "label"), "onUpdate", self.onLabelChanged);
	button_apply.setVisible(DB.isOwner(node) and not DB.isReadOnly(node));
	self.initPresets();
	self.loadEffect();
end

function onClose()
	DB.removeHandler(DB.getPath(getDatabaseNode(), "label"), "onUpdate", self.onLabelChanged);
end

function getBearerNode()
	return EffectBuilderManagerGURPS4e.getBearerNode(getDatabaseNode());
end

--
-- Loading and applying
--

function initPresets()
	local tItems = { { sValue = "", sText = Interface.getString("effect_builder_preset_choose") } };
	for _,sCondition in ipairs(DataCommon.conditionnames or {}) do
		table.insert(tItems, { sValue = sCondition, sText = sCondition, sTooltip = EffectBuilderManagerGURPS4e.getPresetLabel(sCondition) });
	end
	preset.setItems(tItems);
end

function loadEffect()
	_tModel = EffectBuilderManagerGURPS4e.parseLabel(EffectVarManager.getEffectVarFromNode(getDatabaseNode(), "sName", ""));
	_bDirty = false;
	_bChangedElsewhere = false;
	self.setModelName();
	self.rebuildParts(1);
end

function onLabelChanged()
	if _bDirty then
		_bChangedElsewhere = true;
		self.refreshPreview();
	else
		self.loadEffect();
	end
end

function applyChanges()
	if _bDirty then
		local node = getDatabaseNode();
		DB.removeHandler(DB.getPath(node, "label"), "onUpdate", self.onLabelChanged);
		EffectVarManager.setEffectVarToNode(node, "sName", EffectBuilderManagerGURPS4e.buildLabel(_tModel));
	end
	close();
end

function onPresetSelected(sCondition)
	if _bLoading or (sCondition == "") then
		return;
	end
	_tModel = EffectBuilderManagerGURPS4e.parseLabel(EffectBuilderManagerGURPS4e.getPresetLabel(sCondition));
	self.setModelName();
	self.rebuildParts(1);
	self.setDirty();
	_bLoading = true;
	preset.setValue("");
	_bLoading = false;
end

function setModelName()
	_bLoading = true;
	name.setValue(_tModel.sName);
	_bLoading = false;
end

function onNameChanged(sName)
	if _bLoading then
		return;
	end
	_tModel.sName = sName;
	self.setDirty();
end

function setDirty()
	_bDirty = true;
	self.refreshPreview();
end

function refreshPreview()
	local wPreview = sub_preview.subwindow;
	wPreview.preview.setValue(EffectBuilderManagerGURPS4e.buildLabel(_tModel));
	local tWarnings = EffectBuilderManagerGURPS4e.getWarnings(_tModel, EffectBuilderManagerGURPS4e.isApplied(getDatabaseNode()));
	if _bChangedElsewhere then
		table.insert(tWarnings, 1, Interface.getString("effect_builder_warn_changed"));
	end
	wPreview.warnings.setValue(table.concat(tWarnings, "\n"));
end

--
-- Parts list
--

function rebuildParts(nSelect)
	local cList = sub_parts.subwindow.list;
	cList.closeAll();
	for nIndex,tPart in ipairs(_tModel.tParts) do
		cList.createWindow().setPart(nIndex, tPart);
	end
	cList.applySort();
	self.refreshPartRows();
	self.selectPart(math.min(nSelect or _nSelected, #_tModel.tParts));
end

function refreshPartRows()
	for _,w in ipairs(sub_parts.subwindow.list.getWindows()) do
		local nIndex = w.getIndex();
		w.refresh(EffectBuilderManagerGURPS4e.isGated(_tModel, nIndex), nIndex == _nSelected);
	end
	self.refreshPreview();
end

function selectPart(nIndex)
	_nSelected = nIndex;
	local tPart = _tModel.tParts[nIndex];
	if tPart then
		sub_editor.setValue(EffectBuilderManagerGURPS4e.getEditorClass(tPart.sKind), getDatabaseNode());
		sub_editor.subwindow.header.setValue(string.format(Interface.getString("effect_builder_label_editor"), Interface.getString("effect_builder_kind_" .. tPart.sKind)));
		sub_editor.subwindow.setPart(tPart);
	else
		sub_editor.setValue("effect_builder_noeditor", getDatabaseNode());
	end
	self.refreshPartRows();
end

function onPartChanged()
	local tPart = _tModel.tParts[_nSelected];
	if tPart then
		tPart.bEdited = true;
	end
	self.refreshPartRows();
	self.setDirty();
end

function onAddPartSelected(sKind)
	if _bLoading or (sKind == "") then
		return;
	end
	self.addPart(sKind);
	_bLoading = true;
	sub_parts.subwindow.add_part.setValue("");
	_bLoading = false;
end

function addPart(sKind)
	local nIndex = (_nSelected > 0) and (_nSelected + 1) or (#_tModel.tParts + 1);
	table.insert(_tModel.tParts, nIndex, EffectBuilderManagerGURPS4e.newPart(sKind));
	self.rebuildParts(nIndex);
	self.setDirty();
end

function deleteSelectedPart()
	if not _tModel.tParts[_nSelected] then
		return;
	end
	table.remove(_tModel.tParts, _nSelected);
	self.rebuildParts(math.max(_nSelected - 1, 1));
	self.setDirty();
end

function moveSelectedPart(nStep)
	local nTarget = _nSelected + nStep;
	if not _tModel.tParts[_nSelected] or not _tModel.tParts[nTarget] then
		return;
	end
	_tModel.tParts[_nSelected], _tModel.tParts[nTarget] = _tModel.tParts[nTarget], _tModel.tParts[_nSelected];
	self.rebuildParts(nTarget);
	self.setDirty();
end
