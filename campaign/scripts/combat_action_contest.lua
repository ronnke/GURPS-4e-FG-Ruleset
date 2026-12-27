--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _bActive, _bLocked, _bUpdating;
local _nodeDraft;

local function skillItems(sCurrent)
	local tItems, tSeen = {}, {};
	local function add(sName)
		sName = StringManager.trim(sName);
		if sName ~= "" and not tSeen[sName:lower()] then
			tSeen[sName:lower()] = true;
			table.insert(tItems, { sValue = sName, sText = sName, sTooltip = sName });
		end
	end
	local function addSheet(rActor)
		local node = ActorManager.getCreatureNode(rActor);
		if node then
			local sList = ActorManager.isPC(rActor) and "abilities.skilllist" or "abilities.abilitieslist";
			for _,nodeSkill in ipairs(DB.getChildList(node, sList)) do
				add(DB.getValue(nodeSkill, "name", ""));
			end
		end
	end
	add(sCurrent);
	local rActor = ActorManagerGURPS4e.resolveActor(window.getDatabaseNode());
	if rActor then
		addSheet(rActor);
		if Session.IsHost then
			for _,rTarget in ipairs(TargetingManager.getFullTargets(rActor)) do
				addSheet(rTarget);
			end
		end
	end
	RecordManager.callForEachRecord("ability", function(node)
		if DB.getValue(node, "type", ""):lower() == "skill" then
			add(DB.getValue(node, "name", ""));
		end
	end);
	table.sort(tItems, function(a, b) return a.sText:lower() < b.sText:lower(); end);
	return tItems;
end

function getSelection()
	if self.getValue() == "custom" then
		return StringManager.trim((window.contestcustom or window.expression).getValue());
	end
	return window.contestchoice.getValue();
end

local function updateChoice()
	local cChoice = window.contestchoice;
	local tItem = cChoice.getItemDataByValue(cChoice.getValue());
	cChoice.setTooltipText(tItem and tItem.sText or "");
	if window.add then
		window.add.setEnabled(self.getValue() == "custom" or cChoice.getValue() ~= "");
	end
end

local function populate(sValue, bLoadSkills)
	local sKind, cChoice = self.getValue(), window.contestchoice;
	local cCustom = window.contestcustom or window.expression;
	cCustom.setVisible(sKind == "custom");
	cChoice.setVisible(sKind ~= "custom");
	cChoice.setReadOnly(_bLocked);
	local tItems = {};
	if sKind == "attribute" then
		for _,sName in ipairs(PartyManagerGURPS4e.ATTRIBUTES) do
			table.insert(tItems, { sValue = EffectQueryManagerGURPS4e.getAttributeTag(sName), sText = sName });
		end
	elseif sKind == "skill" then
		if bLoadSkills then
			tItems = skillItems(sValue);
		elseif sValue ~= "" then
			table.insert(tItems, { sValue = sValue, sText = sValue });
		end
	end
	if sValue == "" then
		local sPrompt = bLoadSkills and #tItems == 0 and "gurps_action_contest_no_skills" or "gurps_action_select_roll";
		table.insert(tItems, 1, { sValue = "", sText = Interface.getString(sPrompt) });
	end
	cChoice.setItems(tItems);
	cChoice.setValue(sValue);
	cChoice.refreshDisplay();
	updateChoice();
end

function refreshSkills()
	if _bActive and not _bLocked and self.getValue() == "skill" then
		_bUpdating = true;
		populate(window.contestchoice.getValue(), true);
		_bUpdating = false;
	end
end

function refreshSelection()
	if not _bActive or _bUpdating then
		return;
	end
	_bUpdating = true;
	local node = window.getDatabaseNode();
	local sKind, sValue;
	if window.stepname then
		if _nodeDraft == node then
			sKind, sValue = self.getValue(), window.contestchoice.getValue();
		else
			_nodeDraft = node;
			local nodeAbility = AbilityActionManager.getOpeningAbility(node);
			local sTag = nodeAbility and EffectQueryManagerGURPS4e.getAttributeTag(DB.getValue(nodeAbility, "resist", ""));
			sKind, sValue = "attribute", sTag or "";
			if sTag then
				window.contestmode.setValue("resist");
			end
		end
	else
		sKind = DB.getValue(node, "contestkind", "");
		sValue = AbilityActionManager.getText(node);
		local sTag = EffectQueryManagerGURPS4e.getAttributeTag(sValue);
		if sKind == "" then
			sKind = sTag and "attribute" or "custom";
		end
		if sKind == "attribute" then
			sValue = sTag or "";
		end
	end
	self.setValue(sKind);
	populate(sValue);
	_bUpdating = false;
end

function showPicker(bContest, bLocked)
	_bActive, _bLocked = bContest, bLocked or false;
	self.setVisible(bContest);
	if not bContest then
		window.contestchoice.setVisible(false);
		if window.contestcustom then
			window.contestcustom.setVisible(false);
		end
		return;
	end
	self.setReadOnly(_bLocked);
	if not self.hasValues() then
		self.setItems({
			{ sValue = "attribute", sText = Interface.getString("gurps_party_attributes") },
			{ sValue = "skill", sText = Interface.getString("gurps_action_contest_skills") },
			{ sValue = "custom", sText = Interface.getString("gurps_action_contest_custom") },
		});
	end
	self.refreshSelection();
end

local function saveSelection(sValue)
	local node = window.getDatabaseNode();
	if not window.stepname and AbilityActionManager.canEdit(node) then
		DB.setValue(node, "contestkind", "string", self.getValue());
		if sValue then
			DB.setValue(node, "expression", "string", sValue);
		end
	end
end

function onValueChanged()
	if not _bActive or _bLocked or _bUpdating then
		return;
	end
	_bUpdating = true;
	populate("");
	if self.getValue() == "custom" then
		saveSelection();
	end
	_bUpdating = false;
end

function onChoiceChanged()
	if not _bActive or _bLocked or _bUpdating then
		return;
	end
	local sValue = window.contestchoice.getValue();
	if sValue == "" and not window.stepname then
		self.refreshSelection();
		return;
	end
	_bUpdating = true;
	if sValue ~= "" then
		saveSelection(sValue);
	end
	updateChoice();
	_bUpdating = false;
end
