--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tModel = { sName = "", tParts = {} };
local _nSelected = 0;
local _bDirty = false;
local _bChangedElsewhere = false;
local _bLoading = false;
local _bAction = false;
local _wDraft;
local _sWatchPath;

local function canEdit()
	local node = getDatabaseNode();
	if not node or not DB.isOwner(node) or DB.isReadOnly(node) then
		return false;
	end
	if _bAction then
		if not _wDraft and DB.getValue(node, "type", "") ~= "effect" then
			return false;
		end
		return AbilityActionManager.canEdit(node);
	end
	return true;
end

function onInit()
	local node = getDatabaseNode();
	_bAction = getClass() == "gurps_action_effect_builder";
	_wDraft = _bAction and Interface.findWindow("gurps_action_add", node);
	if not _wDraft then
		_sWatchPath = DB.getPath(node, _bAction and "expression" or "label");
		DB.addHandler(_sWatchPath, "onUpdate", self.onLabelChanged);
	end
	button_apply.setVisible(canEdit());
	self.initPresets();
	self.loadEffect();
end

local function stopWatching()
	if _sWatchPath then
		DB.removeHandler(_sWatchPath, "onUpdate", self.onLabelChanged);
		_sWatchPath = nil;
	end
end

function onClose()
	stopWatching();
end

function getBearerNode()
	return EffectBuilderManager.getBearerNode(getDatabaseNode());
end

--
-- Loading and applying
--

function initPresets()
	local tItems = { { sValue = "", sText = Interface.getString("effect_builder_preset_choose") } };
	for _,tItem in ipairs(EffectBuilderManager.getPresetItems()) do
		table.insert(tItems, tItem);
	end
	preset.setItems(tItems);
end

function loadEffect()
	local sLabel;
	if _wDraft then
		sLabel = _wDraft.expression.getValue();
	elseif _bAction then
		sLabel = DB.getValue(getDatabaseNode(), "expression", "");
	else
		sLabel = EffectVarManager.getEffectVarFromNode(getDatabaseNode(), "sName", "");
	end
	_tModel = EffectBuilderManager.parseLabel(sLabel);
	_bDirty = false;
	_bChangedElsewhere = false;
	self.setModelName();
	self.rebuildParts(1);
end

function convertEffect()
	EffectBuilderManager.convertModel(_tModel);
	self.rebuildParts();
	self.setDirty();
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
	if _bDirty and canEdit() then
		local node = getDatabaseNode();
		local sLabel = EffectBuilderManager.buildLabel(_tModel);
		stopWatching();
		if _wDraft then
			_wDraft.expression.setValue(sLabel);
		elseif _bAction then
			DB.setValue(node, "expression", "string", sLabel);
		else
			EffectVarManager.setEffectVarToNode(node, "sName", sLabel);
		end
	end
	close();
end

function onPresetSelected(sLabel)
	if _bLoading or (sLabel == "") then
		return;
	end
	_tModel = EffectBuilderManager.parseLabel(sLabel);
	self.setModelName();
	self.rebuildParts(1);
	self.setDirty();
	_bLoading = true;
	preset.setValue("");
	preset.refreshDisplay();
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
	wPreview.preview.setValue(EffectBuilderManager.buildLabel(_tModel));
	local bApplied = not _bAction and EffectBuilderManager.isApplied(getDatabaseNode());
	local tWarnings = EffectBuilderManager.getWarnings(_tModel, bApplied, EffectVarManager.getEffectVarFromNode(getDatabaseNode(), "sApply", ""));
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
		w.refresh(EffectBuilderManager.isGated(_tModel, nIndex), nIndex == _nSelected);
	end
	self.refreshPreview();
end

function selectPart(nIndex)
	_nSelected = nIndex;
	local tPart = _tModel.tParts[nIndex];
	if tPart then
		sub_editor.setValue(EffectBuilderManager.getEditorClass(tPart.sKind), getDatabaseNode());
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
	sub_parts.subwindow.add_part.refreshDisplay();
	_bLoading = false;
end

function addPart(sKind)
	local nIndex = (_nSelected > 0) and (_nSelected + 1) or (#_tModel.tParts + 1);
	table.insert(_tModel.tParts, nIndex, EffectBuilderManager.newPart(sKind));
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
