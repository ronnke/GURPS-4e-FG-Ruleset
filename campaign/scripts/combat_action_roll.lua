--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Shared by the local Add draft and the saved step's detail panel.
-- Both dropdowns are sourceless. Browsing types must not replace a working
-- roll until a specific entry is chosen.
local _rActor, _nodeStep;
local _bActive, _bUpdating, _bLocked;
local _sWatch, _sStepPath;
local _nFixed;

local function watch(sList)
	local sheet = sList ~= "" and _rActor and ActorManager.getCreatureNode(_rActor);
	local sPath;
	if sheet and sList ~= "" then
		sPath = DB.getPath(sheet, sList == "attribute" and "attributes" or "abilities." .. sList);
	end
	if _sWatch == sPath then
		return;
	end
	for _,sEvent in ipairs({ "onChildAdded", "onChildDeleted", "onChildUpdate" }) do
		if _sWatch then
			DB.removeHandler(_sWatch, sEvent, self.onSheetChanged);
		end
		if sPath then
			DB.addHandler(sPath, sEvent, self.onSheetChanged);
		end
	end
	_sWatch = sPath;
end

local function stopWatching()
	watch("");
	if _sStepPath then
		DB.removeHandler(_sStepPath, "onChildUpdate", self.onStepChanged);
		_sStepPath = nil;
	end
	_bActive = false;
end

function onClose()
	stopWatching();
	super.onClose();
end

local function getKinds(sCurrent)
	local tItems = {};
	if sCurrent == "" then
		table.insert(tItems, { sValue = "", sText = Interface.getString(_nFixed and "gurps_action_fixed_roll" or "gurps_action_select_type") });
	end
	table.insert(tItems, { sValue = "attribute", sText = Interface.getString("gurps_party_attribute") });
	if ActorManager.isPC(_rActor) then
		for _,sKind in ipairs({ "skill", "spell", "power", "other" }) do
			table.insert(tItems, { sValue = sKind .. "list", sText = Interface.getString("library_recordtype_single_" .. sKind) });
		end
	else
		table.insert(tItems, { sValue = "abilitieslist", sText = Interface.getString("library_recordtype_single_ability") });
	end
	return tItems;
end

local function getChoices(sList)
	local sheet = ActorManager.getCreatureNode(_rActor);
	local tItems = {};
	local function add(sRef, sName, vScore)
		local sText = string.format("%s (%s)", sName, vScore);
		table.insert(tItems, { sValue = sRef, sText = sText, sTooltip = sText });
	end
	if sList == "attribute" then
		for _,sName in ipairs(PartyManagerGURPS4e.ATTRIBUTES) do
			local sTag = EffectManagerGURPS4e.getAttributeTag(sName);
			add(sTag, sName, EffectManagerGURPS4e.getAttributeScore(sheet, sTag));
		end
	elseif sList ~= "" then
		for _,node in ipairs(DB.getChildList(sheet, "abilities." .. sList)) do
			local sName = StringManager.trim(DB.getValue(node, "name", ""));
			if sName ~= "" then
				add(DB.getName(node), sName, DB.getValue(node, "level", 0));
			end
		end
		table.sort(tItems, function(a, b)
			local x, y = a.sText:lower(), b.sText:lower();
			return x < y or (x == y and a.sValue < b.sValue);
		end);
		local tCounts = {};
		for _,v in ipairs(tItems) do
			local sKey = v.sText:lower();
			tCounts[sKey] = (tCounts[sKey] or 0) + 1;
			if tCounts[sKey] > 1 then
				v.sText = v.sText .. " #" .. tCounts[sKey];
				v.sTooltip = v.sText;
			end
		end
	end
	return tItems;
end

function getSelection()
	if not _bActive then
		return;
	end
	local sList, sRef = self.getValue(), window.rollchoice.getValue();
	local rRoll = AbilityActionsGURPS4e.getSelectedCheck(_rActor, sList, sRef);
	local nScore = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
	if nScore > 0 then
		return sList, sRef, StringManager.trim(rRoll.sTargetDesc), nScore;
	end
end

local function updateTarget()
	local _, _, _, nScore = self.getSelection();
	nScore = _nFixed or nScore;
	window.rolltarget.setValue(nScore and tostring(nScore + window.rollmod.getValue()) or "-");
	if window.add then
		window.add.setEnabled(nScore ~= nil);
	end
	window.rollmod.setReadOnly(_bLocked or (_nodeStep ~= nil and not nScore));
end

local function populate(sRef, sPrevious)
	local sList, choice = self.getValue(), window.rollchoice;
	watch(sList);
	local tItems = getChoices(sList);
	local bEmpty = #tItems == 0;
	choice.setItems(tItems);
	if sRef == "" or not choice.hasValue(sRef) then
		local sPrompt = Interface.getString(bEmpty and "gurps_action_no_rolls" or "gurps_action_select_roll");
		if (sPrevious or "") ~= "" then
			sPrompt = sPrevious .. (_nFixed and (" (" .. _nFixed .. ")") or " (?)");
		end
		choice.addItem({ sValue = "", sText = sPrompt });
	end
	choice.setValue(sRef);
	choice.setVisible(sList ~= "" or (sPrevious or "") ~= "");
	choice.setReadOnly(_bLocked or bEmpty);
	choice.setTooltipText(choice.getItemDataByValue(choice.getValue()).sText);
	updateTarget();
end

function onStepChanged()
	if not _bActive or _bUpdating or not _nodeStep then
		return;
	end
	_bUpdating = true;
	local sList, sRef, nFixed = AbilityActionsGURPS4e.getRollSelection(_rActor, _nodeStep);
	_nFixed = nFixed;
	self.setItems(getKinds(sList));
	self.setValue(sList);
	window.rollmod.setValue(DB.getValue(_nodeStep, "rollmod", 0));
	local sText = AbilityActionsGURPS4e.getText(_nodeStep);
	if nFixed and sText == "" then
		sText = DB.getValue(_nodeStep, "name", "");
	end
	populate(sRef, sText);
	_bUpdating = false;
end

function onSheetChanged()
	if not _bActive or _bUpdating then
		return;
	end
	-- An empty list may acquire its first entry while the user is browsing
	-- a replacement category. Keep that category open until they choose.
	if _nodeStep and self.getValue() == AbilityActionsGURPS4e.getRollSelection(_rActor, _nodeStep) then
		self.onStepChanged();
	else
		_bUpdating = true;
		populate(window.rollchoice.getValue());
		_bUpdating = false;
	end
end

function showPicker(bRoll, bOpening, bLocked)
	_bLocked = bLocked or false;
	for _,key in ipairs({ "rollkind_label", "rollkind", "rollmod_label", "rollmod", "rolltarget_label", "rolltarget" }) do
		window[key].setVisible(bRoll);
	end
	if not bRoll then
		stopWatching();
		window.rollchoice.setVisible(false);
		if window.add then
			window.add.setEnabled(true);
		end
		return;
	end
	if _bUpdating then
		return;
	end
	self.setReadOnly(_bLocked);
	if not window.stepname then
		window.rollmod_label.setAnchor("left", "", bOpening and "left" or "center", "absolute", bOpening and 3 or 7);
	end
	local node = window.getDatabaseNode();
	_rActor = ActorManagerGURPS4e.resolveActor(node);
	if not _rActor or not ActorManager.getCreatureNode(_rActor) then
		stopWatching();
		window.rollchoice.setVisible(false);
		window.rolltarget.setValue("-");
		if window.add then
			window.add.setEnabled(false);
		end
		return;
	end
	_bActive = true;
	if window.stepname then
		_bUpdating = true;
		self.setItems(getKinds(""));
		populate(window.rollchoice.getValue());
		_bUpdating = false;
	else
		_nodeStep = node;
		if not _sStepPath then
			_sStepPath = DB.getPath(node);
			DB.addHandler(_sStepPath, "onChildUpdate", self.onStepChanged);
		end
		self.onStepChanged();
	end
end

function onValueChanged()
	if not _bActive or _bUpdating or _bLocked then
		return;
	end
	if _nodeStep and self.getValue() == "" then
		self.onStepChanged();
		return;
	end
	_bUpdating = true;
	_nFixed = nil;
	populate("");
	_bUpdating = false;
end

function onChoiceChanged()
	if not _bActive or _bUpdating or _bLocked then
		return;
	end
	local sList, sRef, sName = self.getSelection();
	if _nodeStep then
		if sName and AbilityActionsGURPS4e.canEdit(_nodeStep) then
			_bUpdating = true;
			AbilityActionsGURPS4e.saveRollSelection(_nodeStep, sList, sRef, sName);
			_bUpdating = false;
		end
		self.onStepChanged();
	else
		local choice = window.rollchoice;
		choice.setTooltipText(choice.getItemDataByValue(choice.getValue()).sText);
		updateTarget();
	end
end

function onModifierChanged()
	if not _bActive or _bUpdating or _bLocked then
		return;
	end
	if _nodeStep and AbilityActionsGURPS4e.canEdit(_nodeStep) and (_nFixed or self.getSelection()) then
		_bUpdating = true;
		DB.setValue(_nodeStep, "rollmod", "number", window.rollmod.getValue());
		_bUpdating = false;
	end
	updateTarget();
end
