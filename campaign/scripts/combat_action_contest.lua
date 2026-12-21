--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _bActive, _bLocked, _bUpdating;
local _nodeDraft;

-- Store names only. Each opponent supplies its own ability record and score.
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
			for _,skill in ipairs(DB.getChildList(node, sList)) do
				add(DB.getValue(skill, "name", ""));
			end
		end
	end
	add(sCurrent);
	local actor = ActorManagerGURPS4e.resolveActor(window.getDatabaseNode());
	if actor then
		addSheet(actor);
		if Session.IsHost then
			for _,target in ipairs(TargetingManager.getFullTargets(actor)) do
				addSheet(target);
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
	local choice = window.contestchoice;
	local item = choice.getItemDataByValue(choice.getValue());
	choice.setTooltipText(item and item.sText or "");
	if window.add then
		window.add.setEnabled(self.getValue() == "custom" or choice.getValue() ~= "");
	end
end

local function populate(sValue, bLoadSkills)
	local sKind, choice = self.getValue(), window.contestchoice;
	local custom = window.contestcustom or window.expression;
	custom.setVisible(sKind == "custom");
	choice.setVisible(sKind ~= "custom");
	choice.setReadOnly(_bLocked);
	local tItems = {};
	if sKind == "attribute" then
		for _,sName in ipairs(PartyManagerGURPS4e.ATTRIBUTES) do
			table.insert(tItems, { sValue = EffectManagerGURPS4e.getAttributeTag(sName), sText = sName });
		end
	elseif sKind == "skill" then
		-- Only scan loaded modules when opening the list, never on sheet refresh.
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
	choice.setItems(tItems);
	choice.setValue(sValue);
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
			local ability = AbilityActionManager.getOpeningAbility(node);
			local tag = ability and EffectManagerGURPS4e.getAttributeTag(DB.getValue(ability, "resist", ""));
			sKind, sValue = "attribute", tag or "";
			if tag then
				window.contestmode.setValue("resist");
			end
		end
	else
		sKind = DB.getValue(node, "contestkind", "");
		sValue = AbilityActionManager.getText(node);
		local tag = EffectManagerGURPS4e.getAttributeTag(sValue);
		if sKind == "" then
			sKind = tag and "attribute" or "custom";
		end
		if sKind == "attribute" then
			sValue = tag or "";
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
