--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _bReady = false;
local _bSkill = false;
local _bUpdating = false;
local _bRolling = false;

local function getContent()
	return sub_content.subwindow;
end

local function rows()
	local w = getContent();
	return (w and w.list and w.list.getWindows()) or {};
end

local function query()
	if _bSkill then
		return skill.getValue(), skillmod.getValue();
	end
	return attribute.getValue(), attributemod.getValue();
end

function isSkillSelected()
	return _bSkill;
end

function onInit()
	if super and super.onInit then
		super.onInit();
	end
	if not Session.IsHost then
		return;
	end
	for _,s in ipairs(PartyManagerGURPS4e.ATTRIBUTES) do
		attribute.add(s, Interface.getString("gurps_party_" .. s:lower()));
	end
	attribute.setValue("Per");
	PartyManagerGURPS4e.setMainRolls(self);
	OptionsManager.registerCallback("REVL", self.updateVisibility);
	DB.addHandler(PartyManager.PS_LIST, "onChildDeleted", self.updateSkills);
	_bReady = true;
	self.updateSkills();
	self.updateVisibility();
	self.selectGroup(false);
end

function onClose()
	if not _bReady then
		return;
	end
	_bReady = false;
	PartyManagerGURPS4e.setMainRolls(nil);
	OptionsManager.unregisterCallback("REVL", self.updateVisibility);
	DB.removeHandler(PartyManager.PS_LIST, "onChildDeleted", self.updateSkills);
end

function updateVisibility()
	if not _bReady then
		return;
	end
	local bForced = OptionsManager.isOption("REVL", "off");
	secret.setVisible(not bForced);
	forcedsecret.setVisible(bForced);
	self.refreshPreviews(true);
end

function updateSkills()
	if not _bReady or _bUpdating then
		return;
	end
	local tNames = PartyManagerGURPS4e.getSkillNames();
	local tOld = skill.getValues();
	if table.concat(tNames, "\n") == table.concat(tOld, "\n") then
		return;
	end
	_bUpdating = true;
	local sPrevious = skill.getValue();
	local sSelected = "";
	for _,sName in ipairs(tNames) do
		if sName:lower() == sPrevious:lower() then
			sSelected = sName;
			break;
		end
	end
	if #tOld == 0 and #tNames > 0 then
		sSelected = tNames[1];
	end
	local tItems = {};
	for _,sName in ipairs(tNames) do
		table.insert(tItems, { sValue = sName, sText = sName, sTooltip = sName });
	end
	skill.setItems(tItems);
	skill.setValue(sSelected);
	skill.setTooltipText(sSelected);
	skillroll.setEnabled(sSelected ~= "");
	_bUpdating = false;
	if _bSkill then
		self.refreshPreviews(sPrevious ~= skill.getValue());
	end
end

function selectAttribute(sName)
	attribute.setValue(sName);
	self.selectGroup(false);
end

function selectGroup(bSkill)
	if not _bReady or _bUpdating then
		return;
	end
	_bSkill = bSkill;
	skill.setTooltipText(skill.getValue());
	skillroll.setEnabled(skill.getValue() ~= "");
	attributelabel.setFont(bSkill and "sheettext" or "sheetlabel");
	skilllabel.setFont(bSkill and "sheetlabel" or "sheettext");
	self.refreshPreviews(true);
end

local function isPreviewHeld(bReset)
	return not bReset and ModifierStackManagerGURPS4e.isEditing();
end

function previewRow(w, bReset)
	if _bReady and not _bUpdating and not isPreviewHeld(bReset) then
		local sName, nMod = query();
		w.setPreview(sName, _bSkill, nMod + ModifierStack.getSum(), bReset);
	end
end

function onStackChanged()
	self.refreshPreviews(not _bRolling);
end

function refreshPreviews(bReset)
	if not _bReady or _bUpdating or isPreviewHeld(bReset) then
		return;
	end
	_bUpdating = true;
	local sName, nMod = query();
	nMod = nMod + ModifierStack.getSum();
	local w = getContent();
	local wLabels = w and w.sub_labels and w.sub_labels.subwindow;
	if wLabels then
		local sLabel = sName .. (nMod ~= 0 and string.format(" %+d", nMod) or "");
		wLabels.query.setValue(sLabel);
		wLabels.query.setTooltipText(sLabel);
	end
	for _,wRow in pairs(rows()) do
		wRow.setPreview(sName, _bSkill, nMod, bReset);
	end
	_bUpdating = false;
end

local function dispatch(sMember)
	local sName, nMod = query();
	if sName == "" then
		return;
	end
	local sCheck = PartyManagerGURPS4e.nextCheckID();
	for _,w in pairs(rows()) do
		if not sMember or w.getMemberPath() == sMember then
			w.expectResult(sCheck);
		end
	end
	local bSecret = secret.getValue() == 1 or OptionsManager.isOption("REVL", "off");
	_bRolling = true;
	PartyManagerGURPS4e.rollParty(sName, bSecret, {
		sMember = sMember, bSkill = _bSkill, nMod = nMod, sCheck = sCheck,
	});
	_bRolling = false;
end

function rollMember(w, sAttribute)
	local sMember = w.getMemberPath();
	if not sMember then
		return;
	end
	if sAttribute and (_bSkill or attribute.getValue() ~= sAttribute) then
		self.selectAttribute(sAttribute);
	else
		self.previewRow(w, true);
	end
	dispatch(sMember);
end

function rollGroup(bSkill)
	self.selectGroup(bSkill);
	dispatch();
end

function showResult(nodeChar, rRoll, nTotal, nTarget)
	for _,w in pairs(rows()) do
		w.showResult(nodeChar, rRoll, nTotal, nTarget);
	end
end
