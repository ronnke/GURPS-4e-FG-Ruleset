--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

function onTabletopInit()
	RecordShareManager.setRecordTypeCallback("ability", RecordShareManagerGURPS4e.handleAbilityShare);
	RecordShareManager.setRecordTypeCallback("trait", RecordShareManagerGURPS4e.handleTraitShare);
	RecordShareManager.setRecordTypeCallback("item", RecordShareManagerGURPS4e.handleItemShare);
	RecordShareManager.setRecordTypeCallback("vehicle", RecordShareManagerGURPS4e.handleVehicleShare);

	RecordShareManager.setWindowClassCallback("ability_skill", RecordShareManagerGURPS4e.handleAbilitySkillShare);
	RecordShareManager.setWindowClassCallback("ability_spell", RecordShareManagerGURPS4e.handleAbilitySpellShare);
	RecordShareManager.setWindowClassCallback("ability_power", RecordShareManagerGURPS4e.handleAbilityPowerShare);
	RecordShareManager.setWindowClassCallback("ability_other", RecordShareManagerGURPS4e.handleAbilityOtherShare);

	for _,sTraitClass in ipairs({ "trait_advantage", "trait_perk", "trait_disadvantage", "trait_quirk", "trait_feature" }) do
		RecordShareManager.setWindowClassCallback(sTraitClass, RecordShareManagerGURPS4e.handleTraitShare);
	end

	RecordShareManager.setWindowClassCallback("charnote", RecordShareManagerGURPS4e.handleNoteShare);
end

--
-- Output lines
--

local function addTitle(node, tOutput, sRecordType)
	local sName = DB.getText(node, "name", "");
	table.insert(tOutput, (sRecordType ~= "") and string.format("%s - %s", sRecordType, sName) or sName);
	table.insert(tOutput, "");
end

local function addLabeledValue(tOutput, sLabelResource, sValue)
	if sValue ~= "" then
		table.insert(tOutput, string.format("%s: %s", Interface.getString(sLabelResource), sValue));
	end
end

local function addLabeledFields(node, tOutput, tFields)
	for _,tField in ipairs(tFields) do
		addLabeledValue(tOutput, tField.sLabel, DB.getText(node, tField.sField, ""));
	end
end

local function addParagraph(node, tOutput, sField)
	local sText = DB.getText(node, sField, "");
	if sText ~= "" then
		table.insert(tOutput, "");
		table.insert(tOutput, sText);
	end
end

--
-- Abilities
--

local function getSheetAbilityType(node, sCategory, sLibraryField)
	local sType = StringManager.trim(DB.getText(node, "type", ""));
	if (sType:lower() == sCategory) or (DB.getText(node, sLibraryField, "") ~= "") then
		return "";
	end
	return sType;
end

function handleAbilityShare(node, tOutput)
	if LibraryDataGURPS4e.isSkill(node) then
		RecordShareManagerGURPS4e.handleAbilitySkillShare(node, tOutput);
	elseif LibraryDataGURPS4e.isSpell(node) then
		RecordShareManagerGURPS4e.handleAbilitySpellShare(node, tOutput);
	elseif LibraryDataGURPS4e.isPower(node) then
		RecordShareManagerGURPS4e.handleAbilityPowerShare(node, tOutput);
	elseif LibraryDataGURPS4e.isOther(node) then
		RecordShareManagerGURPS4e.handleAbilityOtherShare(node, tOutput);
	else
		addTitle(node, tOutput, RecordDataManager.getRecordTypeDisplayTextSingle("ability"));
		addLabeledFields(node, tOutput, { { sField = "page", sLabel = "ability_page_label" } });
		addParagraph(node, tOutput, "text");
	end
end

function handleAbilitySkillShare(node, tOutput)
	addTitle(node, tOutput, Interface.getString("library_recordtype_single_skill"));

	-- Library record
	addLabeledFields(node, tOutput, {
		{ sField = "skilltype", sLabel = "ability_type_label" },
		{ sField = "skilldefault", sLabel = "ability_default_label" },
		{ sField = "skillprerequisite", sLabel = "ability_prerequisite_label" },
	});

	-- Character sheet entry
	addLabeledValue(tOutput, "ability_type_label", getSheetAbilityType(node, "skill", "skilltype"));
	addLabeledFields(node, tOutput, {
		{ sField = "defaults", sLabel = "ability_default_label" },
		{ sField = "prereqs", sLabel = "ability_prerequisite_label" },
		{ sField = "page", sLabel = "ability_page_label" },
	});

	addParagraph(node, tOutput, "text");
end

function handleAbilitySpellShare(node, tOutput)
	addTitle(node, tOutput, Interface.getString("library_recordtype_single_spell"));

	-- Library record
	addLabeledFields(node, tOutput, {
		{ sField = "spellcollege", sLabel = "ability_spellcollege_label" },
		{ sField = "spellclass", sLabel = "ability_spellclass_label" },
		{ sField = "spelltype", sLabel = "ability_spelltype_label" },
		{ sField = "spellresist", sLabel = "ability_spellresist_label" },
		{ sField = "spellduration", sLabel = "ability_spellduration_label" },
		{ sField = "spellcost", sLabel = "ability_spellcost_label" },
		{ sField = "spelltimetocast", sLabel = "ability_spelltimetocast_label" },
		{ sField = "spellprerequisite", sLabel = "ability_spellprerequisite_label" },
	});

	-- Character sheet entry
	addLabeledFields(node, tOutput, {
		{ sField = "college", sLabel = "ability_spellcollege_label" },
		{ sField = "class", sLabel = "ability_spellclass_label" },
	});
	addLabeledValue(tOutput, "ability_spelltype_label", getSheetAbilityType(node, "spell", "spelltype"));
	addLabeledFields(node, tOutput, {
		{ sField = "resist", sLabel = "ability_spellresist_label" },
		{ sField = "duration", sLabel = "ability_spellduration_label" },
		{ sField = "costmaintain", sLabel = "ability_spellcost_label" },
		{ sField = "time", sLabel = "ability_spelltimetocast_label" },
		{ sField = "prereqs", sLabel = "ability_spellprerequisite_label" },
		{ sField = "page", sLabel = "ability_page_label" },
	});

	addParagraph(node, tOutput, "text");
end

function handleAbilityPowerShare(node, tOutput)
	addTitle(node, tOutput, Interface.getString("library_recordtype_single_power"));

	-- Library record
	addLabeledFields(node, tOutput, {
		{ sField = "powerskill", sLabel = "ability_type_label" },
		{ sField = "powerdefault", sLabel = "ability_default_label" },
	});

	-- Character sheet entry
	addLabeledValue(tOutput, "ability_type_label", getSheetAbilityType(node, "power", "powerskill"));
	addLabeledFields(node, tOutput, {
		{ sField = "defaults", sLabel = "ability_default_label" },
		{ sField = "page", sLabel = "ability_page_label" },
	});

	addParagraph(node, tOutput, "text");
end

function handleAbilityOtherShare(node, tOutput)
	addTitle(node, tOutput, Interface.getString("library_recordtype_single_other"));
	addLabeledFields(node, tOutput, {
		{ sField = "otherpoints", sLabel = "ability_otherpoints_label" },
		{ sField = "points", sLabel = "ability_otherpoints_label" },
		{ sField = "otherlevel", sLabel = "ability_otherlevel_label" },
		{ sField = "otherdefault", sLabel = "ability_otherdefault_label" },
		{ sField = "defaults", sLabel = "ability_otherdefault_label" },
		{ sField = "page", sLabel = "ability_page_label" },
	});
	addParagraph(node, tOutput, "text");
end

--
-- Traits
--

function handleTraitShare(node, tOutput)
	addTitle(node, tOutput, StringManager.trim(DB.getText(node, "type", "")));
	addLabeledFields(node, tOutput, {
		{ sField = "subtype", sLabel = "trait_subtype_label" },
		{ sField = "page", sLabel = "trait_page_label" },
		{ sField = "points", sLabel = "trait_points_label" },
	});
	addParagraph(node, tOutput, "text");
end

--
-- Items
--

function handleItemShare(node, tOutput)
	if not RecordDataManager.getIDState("item", node, true) then
		RecordShareManager.onShareRecordTypeUnidentified("item", node, tOutput);

		local sNotes = DB.getText(node, "nonid_notes", "");
		if sNotes ~= "" then
			table.insert(tOutput, sNotes);
		end
		return;
	end

	addTitle(node, tOutput, StringManager.trim(DB.getText(node, "type", "")));
	table.insert(tOutput, string.format("%s: %s", Interface.getString("item_label_cost"), DB.getText(node, "cost", 0)));
	table.insert(tOutput, string.format("%s: %s", Interface.getString("item_label_weight"), DB.getText(node, "weight", 0)));
	addLabeledFields(node, tOutput, { { sField = "page", sLabel = "trait_page_label" } });

	if LibraryDataGURPS4e.isDefense(node) then
		RecordShareManagerGURPS4e.addItemShareFields(node, tOutput, { "db", "dr", "drtypes", "locations" });
	end
	local bMeleeWeapon = LibraryDataGURPS4e.isMeleeWeapon(node);
	local bRangedWeapon = LibraryDataGURPS4e.isRangedWeapon(node);
	if bMeleeWeapon or bRangedWeapon then
		RecordShareManagerGURPS4e.addItemShareFields(node, tOutput, { "skill", "damage", "st" });
	end
	if bMeleeWeapon then
		RecordShareManagerGURPS4e.addItemShareFields(node, tOutput, { "reach", "parry" });
		RecordShareManagerGURPS4e.addItemShareModes(node, tOutput, "meleemodelist", { "damage", "reach", "parry" });
	end
	if bRangedWeapon then
		RecordShareManagerGURPS4e.addItemShareFields(node, tOutput, { "acc", "range", "rof", "shots", "bulk", "rcl" });
		RecordShareManagerGURPS4e.addItemShareModes(node, tOutput, "rangedmodelist", { "damage", "acc", "range", "rof", "shots", "rcl" });
	end

	addParagraph(node, tOutput, "notes");
end

function addItemShareFields(node, tOutput, tFields)
	for _,sField in ipairs(tFields) do
		addLabeledValue(tOutput, "item_label_" .. sField, StringManager.trim(DB.getText(node, sField, "")));
	end
end

function addItemShareModes(node, tOutput, sList, tFields)
	for _,nodeMode in ipairs(DB.getChildList(node, sList)) do
		local sModeName = StringManager.trim(DB.getText(nodeMode, "modename", ""));
		if sModeName ~= "" then
			local tParts = {};
			for _,sField in ipairs(tFields) do
				local sValue = StringManager.trim(DB.getText(nodeMode, sField, ""));
				if sValue ~= "" then
					table.insert(tParts, string.format("%s %s", Interface.getString("item_label_" .. sField), sValue));
				end
			end
			table.insert(tOutput, string.format("%s: %s", sModeName, table.concat(tParts, ", ")));
		end
	end
end

--
-- Vehicles and notes
--

function handleVehicleShare(node, tOutput)
	RecordShareManager.onShareRecordType("vehicle", node, tOutput);
	if RecordDataManager.getIDState("vehicle", node, true) then
		addParagraph(node, tOutput, "notes");
	end
end

function handleNoteShare(node, tOutput)
	RecordShareManager.onShareRecordBasic(Interface.getString("library_recordtype_single_note"), node, tOutput);
end
