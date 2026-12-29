--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _rActor, _nodeStep;
local _bActive, _bUpdating, _bLocked;
local _sWatch, _sStepPath;
local _nFixed;
local _bWatchNames;

local function watch(sList)
	local nodeSheet = sList ~= "" and _rActor and ActorManager.getCreatureNode(_rActor);
	local sPath;
	if nodeSheet then
		sPath = DB.getPath(nodeSheet, sList == "attribute" and "attributes" or "abilities." .. sList);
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
		local sPrompt = _nFixed and Interface.getString("gurps_action_fixed_roll") or Interface.getString("gurps_action_select_type");
		table.insert(tItems, { sValue = "", sText = sPrompt });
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
	local nodeSheet = ActorManager.getCreatureNode(_rActor);
	local tItems = {};
	local function add(sRef, sName, vScore)
		local sText = string.format("%s (%s)", sName, vScore);
		table.insert(tItems, { sValue = sRef, sText = sText, sTooltip = sText });
	end
	if sList == "attribute" then
		for _,sName in ipairs(PartyManagerGURPS4e.ATTRIBUTES) do
			local sTag = EffectQueryManagerGURPS4e.getAttributeTag(sName);
			add(sTag, sName, EffectAmountManager.getAttributeScore(nodeSheet, sTag));
		end
	elseif sList ~= "" then
		for _,node in ipairs(DB.getChildList(nodeSheet, "abilities." .. sList)) do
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
	local rRoll = AbilityActionManager.getSelectedCheck(_rActor, sList, sRef);
	local nScore = ActionsManagerGURPS4e.getRollTargetNumber(rRoll);
	if nScore > 0 then
		return sList, sRef, StringManager.trim(rRoll.sTargetDesc), nScore;
	end
end

local function updateTarget()
	local _, _, _, nScore = self.getSelection();
	nScore = _nFixed or nScore;
	if nScore then
		nScore = nScore + window.rollmod.getValue();
		if window.rollcapenabled.getValue() == 1 then
			nScore = math.min(nScore, AbilityActionManager.normalizeCap(window.rollcap.getValue()));
		end
	end
	window.rolltarget.setValue(nScore and tostring(nScore) or "-");
	if window.add then
		window.add.setEnabled(nScore ~= nil);
	end
	window.rollmod.setReadOnly(_bLocked or (_nodeStep ~= nil and not nScore));
end

local function populate(sRef, sPrevious)
	local sList, cChoice = self.getValue(), window.rollchoice;
	watch(_bWatchNames and "*" or sList);
	local tItems = getChoices(sList);
	local bEmpty = #tItems == 0;
	cChoice.setItems(tItems);
	if sRef == "" or not cChoice.hasValue(sRef) then
		local sPrompt = Interface.getString(bEmpty and "gurps_action_no_rolls" or "gurps_action_select_roll");
		if (sPrevious or "") ~= "" then
			sPrompt = sPrevious .. (_nFixed and (" (" .. _nFixed .. ")") or " (?)");
		end
		cChoice.addItem({ sValue = "", sText = sPrompt });
	end
	cChoice.setValue(sRef);
	cChoice.refreshDisplay();
	cChoice.setVisible(sList ~= "" or (sPrevious or "") ~= "");
	cChoice.setReadOnly(_bLocked or bEmpty);
	cChoice.setTooltipText(cChoice.getItemDataByValue(cChoice.getValue()).sText);
	updateTarget();
end

function onStepChanged()
	if not _bActive or _bUpdating or not _nodeStep then
		return;
	end
	_bUpdating = true;
	local sList, sRef, nFixed, sLookup = AbilityActionManager.getRollSelection(_nodeStep, _rActor);
	_bWatchNames = sLookup ~= nil;
	_nFixed = nFixed;
	self.setItems(getKinds(sList));
	self.setValue(sList);
	window.rollmod.setValue(DB.getValue(_nodeStep, "rollmod", 0));
	window.rollcapenabled.setValue(DB.getValue(_nodeStep, "rollcapenabled", 0));
	window.rollcap.setValue(DB.getValue(_nodeStep, "rollcap", AbilityActionManager.DEFAULT_CAP));
	local sText = AbilityActionManager.getText(_nodeStep);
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
	if _nodeStep and (_bWatchNames or self.getValue() == AbilityActionManager.getRollSelection(_nodeStep, _rActor)) then
		self.onStepChanged();
	else
		_bUpdating = true;
		populate(window.rollchoice.getValue());
		_bUpdating = false;
	end
end

function showPicker(bRoll, bOpening, bLocked)
	_bLocked = bLocked or false;
	for _,key in ipairs({ "rollkind_label", "rollkind", "rollmod_label", "rollmod", "rolltarget_label", "rolltarget",
			"rollcap_label", "rollcapenabled", "rollcap", "rollrange_label", "rollrange" }) do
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
	window.rollcapenabled.setReadOnly(_bLocked);
	window.rollcap.setReadOnly(_bLocked);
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
	_bWatchNames = false;
	populate("");
	_bUpdating = false;
end

function onChoiceChanged()
	if not _bActive or _bUpdating or _bLocked then
		return;
	end
	local sList, sRef, sName = self.getSelection();
	if _nodeStep then
		if sName and AbilityActionManager.canEdit(_nodeStep) then
			_bUpdating = true;
			AbilityActionManager.saveRollSelection(_nodeStep, sList, sRef, sName);
			_bUpdating = false;
		end
		self.onStepChanged();
	else
		local cChoice = window.rollchoice;
		cChoice.setTooltipText(cChoice.getItemDataByValue(cChoice.getValue()).sText);
		updateTarget();
	end
end

function onModifierChanged()
	if not _bActive or _bUpdating or _bLocked then
		return;
	end
	if _nodeStep and AbilityActionManager.canEdit(_nodeStep) and (_nFixed or self.getSelection()) then
		_bUpdating = true;
		DB.setValue(_nodeStep, "rollmod", "number", window.rollmod.getValue());
		_bUpdating = false;
	end
	updateTarget();
end

function onCapChanged()
	if not _bActive or _bUpdating or _bLocked then
		return;
	end
	if _nodeStep and AbilityActionManager.canEdit(_nodeStep) then
		_bUpdating = true;
		AbilityActionManager.saveRollCap(_nodeStep, window.rollcapenabled.getValue() == 1, window.rollcap.getValue());
		_bUpdating = false;
	end
	updateTarget();
end
