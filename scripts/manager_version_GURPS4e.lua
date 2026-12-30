--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local RULESET_NAME = "GURPS";

local MODULE_MIGRATIONS = { npc = "fnNPC", effect = "fnEffect", vehicle = "fnVehicle" };

local _tTabletopMigrations = nil;

local function getMigrations()
	return {
		{ nVersion = 3, fnChar = VersionManagerGURPS4e.migrateChar3 },
		{ nVersion = 4, fnChar = VersionManagerGURPS4e.migrateChar4 },
		{ nVersion = 5, fnChar = VersionManagerGURPS4e.migrateChar5 },
		{ nVersion = 6, fnChar = VersionManagerGURPS4e.migrateChar6 },
		{ nVersion = 7, fnChar = VersionManagerGURPS4e.migrateChar7 },
		{ nVersion = 8, fnChar = VersionManagerGURPS4e.migrateChar8 },
		{ nVersion = 9, fnChar = VersionManagerGURPS4e.migrateChar9 },
		{ nVersion = 10, fnChar = VersionManagerGURPS4e.migrateChar10 },
		{ nVersion = 11, fnChar = VersionManagerGURPS4e.migrateChar11, fnEffect = VersionManagerGURPS4e.migrateEffect11, fnCampaign = VersionManagerGURPS4e.migrateCombatEffects11 },
		{ nVersion = 12, fnChar = VersionManagerGURPS4e.migrateChar12, fnCampaign = VersionManagerGURPS4e.migrateCombatants12 },
		-- A test build used version 13 without this step
		{ nVersion = 14, fnNPC = VersionManagerGURPS4e.migrateNPC14, fnCampaign = VersionManagerGURPS4e.migrateCombatants14 },
		{ nVersion = 15, fnVehicle = VersionManagerGURPS4e.migrateVehicle15, fnCampaign = VersionManagerGURPS4e.migrateCombatants15 },
	};
end

local function getMajorVersion(tMajorVersions)
	if not tMajorVersions then
		return nil;
	end
	return tMajorVersions[Session.RulesetName] or tMajorVersions[RULESET_NAME];
end

local function isOutdated(nVersion)
	local tMigrations = getMigrations();
	return nVersion and nVersion > 0 and nVersion < tMigrations[#tMigrations].nVersion;
end

local function getImportVersion()
	local _, _, tMajorVersions = DB.getImportRulesetVersion();
	return getMajorVersion(tMajorVersions);
end

function onInit()
	if Session.IsHost then
		VersionManagerGURPS4e.updateCampaign();
	end

	DB.addEventHandler("onAuxCharLoad", VersionManagerGURPS4e.onCharImport);
	DB.addEventHandler("onImport", VersionManagerGURPS4e.onImport);
	Module.addEventHandler("onModuleLoad", VersionManagerGURPS4e.onModuleLoad);
end

function onTabletopInit()
	if not Session.IsHost then
		return;
	end
	for sRecordType,_ in pairs(MODULE_MIGRATIONS) do
		for _,sPath in ipairs(RecordDataManager.getDataPaths(sRecordType)) do
			DB.addHandler(sPath .. ".*@*", "onIntegrityChange", VersionManagerGURPS4e.onModuleRecordChanged);
		end
	end
end

--
-- Imported ability levels
--

local function keepAbilityLevel(nodeAbility)
	if DB.getChild(nodeAbility, "level_adj") then
		return;
	end

	local tInfo = CharAbilityManager.getLevelInfo(nodeAbility, 0);
	DB.setValue(nodeAbility, "basis", "string", tInfo.basis);
	local nLevel = DB.getValue(nodeAbility, "level", 0);
	if (nLevel ~= 0) and (nLevel ~= tInfo.level) then
		DB.setValue(nodeAbility, "level_adj", "number", nLevel - tInfo.level);
	end
end

local function keepAbilityLevels(nodeChar, sList)
	for _,nodeAbility in ipairs(DB.getChildList(nodeChar, "abilities." .. sList)) do
		keepAbilityLevel(nodeAbility);
	end
end

--
-- Migration dispatch
--

local function updateRecord(node, sMigration, nVersion)
	for _,tMigration in ipairs(getMigrations()) do
		if tMigration[sMigration] and (nVersion or 0) < tMigration.nVersion then
			tMigration[sMigration](node);
		end
	end
end

-- The campaign saves its changes to a module under its own version, which hides the version of the module's file
local function getModuleVersions(sModule)
	local _, _, tMajorVersions = DB.getRulesetVersion(sModule);
	local nSavedVersion = getMajorVersion(tMajorVersions) or 0;
	local tFileVersions = CampaignRegistry.GURPSModuleVersions or {};
	return tFileVersions[sModule] or nSavedVersion, nSavedVersion;
end

local function keepFileVersion(sModule)
	CampaignRegistry.GURPSModuleVersions = CampaignRegistry.GURPSModuleVersions or {};
	local tFileVersions = CampaignRegistry.GURPSModuleVersions;
	if not tFileVersions[sModule] or Module.getModuleInfo(sModule).intact then
		local _, nSavedVersion = getModuleVersions(sModule);
		tFileVersions[sModule] = nSavedVersion;
	end
end

local function updateModuleRecord(node, sMigration, nFileVersion, nSavedVersion)
	local nVersion = DB.isIntact(node) and nFileVersion or nSavedVersion;
	-- v3.19.2 showed both notes boxes of a vehicle whatever the module's version
	if (nVersion > 0) or (sMigration == "fnVehicle") then
		updateRecord(node, sMigration, nVersion);
	end
end

local function importChar(nodePC, nVersion)
	VersionManagerGURPS4e.updateChar(nodePC, nVersion);
	if Session.IsHost then
		for _,sList in ipairs({ "skilllist", "spelllist", "powerlist" }) do
			keepAbilityLevels(nodePC, sList);
		end
		CharEncumbranceManagerGURPS4e.initCharacter(nodePC);
	end
end

function onCharImport(nodePC)
	importChar(nodePC, getImportVersion());
end

function onPregenCharAdded(nodePC, sModule)
	importChar(nodePC, (getModuleVersions(sModule)));
end

function onImport(node)
	if UtilityManager.isPathMatch(DB.getPath(node), "charsheet.*") then
		VersionManagerGURPS4e.onCharImport(node);
	elseif UtilityManager.isPathMatch(DB.getPath(node), "npc.*") then
		updateRecord(node, "fnNPC", getImportVersion());
	elseif UtilityManager.isPathMatch(DB.getPath(node), "vehicle.*") then
		updateRecord(node, "fnVehicle", getImportVersion());
	end
end

function onModuleLoad(sModule)
	local nodeRoot = DB.getRoot(sModule);
	if not nodeRoot then
		return;
	end
	keepFileVersion(sModule);
	local nFileVersion, nSavedVersion = getModuleVersions(sModule);
	if nFileVersion > 0 and not isOutdated(nFileVersion) then
		return;
	end

	for sRecordType,sMigration in pairs(MODULE_MIGRATIONS) do
		for _,sPath in ipairs(RecordDataManager.getDataPaths(sRecordType)) do
			for _,node in ipairs(DB.getChildList(nodeRoot, sPath)) do
				updateModuleRecord(node, sMigration, nFileVersion, nSavedVersion);
			end
		end
	end
end

-- Reverting a record brings back the one in the module's file
function onModuleRecordChanged(node)
	local sModule = DB.getModule(node);
	if ((sModule or "") == "") or not DB.isIntact(node) then
		return;
	end
	local sMigration = MODULE_MIGRATIONS[RecordDataManager.getRecordTypeFromRecordPath(DB.getPath(node))];
	if sMigration then
		updateModuleRecord(node, sMigration, getModuleVersions(sModule));
	end
end

function updateChar(nodePC, nVersion)
	nVersion = nVersion or 0;
	if nVersion == 0 and (DB.getChild(nodePC, "attributes.hitpoints") or DB.getChild(nodePC, "attributes.fatiguepoints")
			or DB.getChild(nodePC, "attributes.move")) then
		nVersion = 4;
	end
	updateRecord(nodePC, "fnChar", nVersion);
end

function updateCampaign()
	local _, _, tMajorVersions = DB.getRulesetVersion();
	local nVersion = getMajorVersion(tMajorVersions);
	if not isOutdated(nVersion) then
		return;
	end

	print("Migrating campaign database to latest data version. (" .. RULESET_NAME .. ")");
	DB.backup();

	_tTabletopMigrations = {};
	for _,tMigration in ipairs(getMigrations()) do
		if nVersion < tMigration.nVersion then
			for sPath,sMigration in pairs({ charsheet = "fnChar", npc = "fnNPC", effects = "fnEffect", vehicle = "fnVehicle" }) do
				local fnRecord = tMigration[sMigration];
				for _,node in ipairs(fnRecord and DB.getChildList(sPath) or {}) do
					fnRecord(node);
				end
			end
			if tMigration.fnCampaign then
				tMigration.fnCampaign();
			end
		end
	end
end

function runTabletopMigrations()
	for _,fnMigration in ipairs(_tTabletopMigrations or {}) do
		fnMigration();
	end
	_tTabletopMigrations = nil;
end

--
-- Field copies
--

local function copyFields(nodeSource, nodeTarget, tFields)
	for _,tField in ipairs(tFields) do
		local vValue = DB.getValue(nodeSource, tField.sFrom, tField.vDefault or ((tField.sType == "number") and 0 or ""));
		if tField.bFromText then
			vValue = tonumber(vValue) or 0;
		end
		DB.setValue(nodeTarget, tField.sTo, tField.sType, vValue);
	end
end

local function moveList(nodeChar, sOldList, sNewList, tFields)
	local nodeNewList = DB.createChild(nodeChar, sNewList);
	for _,nodeOld in ipairs(DB.getChildList(nodeChar, sOldList)) do
		copyFields(nodeOld, DB.createChild(nodeNewList), tFields);
	end
	DB.deleteChild(nodeChar, sOldList);
end

local function getFirstText(node, tFields)
	for _,sField in ipairs(tFields) do
		local sText = DB.getValue(node, sField, "");
		if sText ~= "" then
			return sText;
		end
	end
	return "";
end

local function hasContent(node, tFields)
	for _,tField in ipairs(tFields) do
		local vValue = DB.getValue(node, tField.sFrom, "");
		if (vValue ~= "") and (vValue ~= 0) then
			return true;
		end
	end
	return false;
end

local function getWeaponName(nodeOld, tWeapon)
	local sName = getFirstText(nodeOld, tWeapon.tNameFields);
	if (sName == "") and (hasContent(nodeOld, tWeapon.tFields) or hasContent(nodeOld, tWeapon.tModeFields)) then
		return Interface.getString("gurps_equipment_unnamed");
	end
	return sName;
end

local function moveWeaponList(nodeChar, sOldList, sNewList, tWeapon)
	local nodeNewList = DB.createChild(nodeChar, sNewList);
	local tWeapons = {};
	for _,nodeExisting in ipairs(DB.getChildList(nodeChar, sNewList)) do
		local sName = DB.getValue(nodeExisting, "name", "");
		if sName ~= "" then
			tWeapons[sName] = tWeapons[sName] or nodeExisting;
		end
	end
	for _,nodeOld in ipairs(DB.getChildList(nodeChar, sOldList)) do
		local nodeWeapon = tWeapons[DB.getValue(nodeOld, tWeapon.tNameFields[1], "")];
		if not nodeWeapon then
			local sName = getWeaponName(nodeOld, tWeapon);
			if sName ~= "" then
				nodeWeapon = DB.createChild(nodeNewList);
				DB.setValue(nodeWeapon, "name", "string", sName);
				copyFields(nodeOld, nodeWeapon, tWeapon.tFields);
				if DB.getValue(nodeOld, tWeapon.tNameFields[1], "") ~= "" then
					tWeapons[sName] = tWeapons[sName] or nodeWeapon;
				end
			end
		end

		if nodeWeapon then
			copyFields(nodeOld, DB.createChild(DB.createChild(nodeWeapon, tWeapon.sModeList)), tWeapon.tModeFields);
		end
	end
	DB.deleteChild(nodeChar, sOldList);
end

--
-- Character migrations
--

local function migrateStats3(nodeChar)
	copyFields(nodeChar, nodeChar, {
		{ sFrom = "stats.strength", sTo = "attributes.strength", sType = "number" },
		{ sFrom = "stats.strength_points", sTo = "attributes.strength_points", sType = "number" },
		{ sFrom = "stats.dexterity", sTo = "attributes.dexterity", sType = "number" },
		{ sFrom = "stats.dexterity_points", sTo = "attributes.dexterity_points", sType = "number" },
		{ sFrom = "stats.intelligence", sTo = "attributes.intelligence", sType = "number" },
		{ sFrom = "stats.intelligence_points", sTo = "attributes.intelligence_points", sType = "number" },
		{ sFrom = "stats.health", sTo = "attributes.health", sType = "number" },
		{ sFrom = "stats.health_points", sTo = "attributes.health_points", sType = "number" },
		{ sFrom = "stats.hps", sTo = "attributes.hps", sType = "number" },
		{ sFrom = "stats.hps_points", sTo = "attributes.hps_points", sType = "number" },
		{ sFrom = "stats.will", sTo = "attributes.will", sType = "number" },
		{ sFrom = "stats.will_points", sTo = "attributes.will_points", sType = "number" },
		{ sFrom = "stats.perception", sTo = "attributes.perception", sType = "number" },
		{ sFrom = "stats.perception_points", sTo = "attributes.perception_points", sType = "number" },
		{ sFrom = "stats.fps", sTo = "attributes.fps", sType = "number" },
		{ sFrom = "stats.fps_points", sTo = "attributes.fps_points", sType = "number" },

		{ sFrom = "stats.basic_lift", sTo = "attributes.basiclift", sType = "string" },
		{ sFrom = "stats.speed", sTo = "attributes.basicspeed", sType = "string" },
		{ sFrom = "stats.speed_points", sTo = "attributes.basicspeed_points", sType = "number" },
		{ sFrom = "stats.move", sTo = "attributes.basicmove", sType = "string" },
		{ sFrom = "stats.move_points", sTo = "attributes.basicmove_points", sType = "number" },

		{ sFrom = "stats.swing", sTo = "attributes.swing", sType = "string" },
		{ sFrom = "stats.thrust", sTo = "attributes.thrust", sType = "string" },

		{ sFrom = "stats.current_hps", sTo = "attributes.current_hps", sType = "number", vDefault = DB.getValue(nodeChar, "stats.hps", 0) },
		{ sFrom = "stats.current_fps", sTo = "attributes.current_fps", sType = "number", vDefault = DB.getValue(nodeChar, "stats.fps", 0) },

		{ sFrom = "stats.block", sTo = "combat.block", sType = "number" },
		{ sFrom = "stats.block_notes", sTo = "combat.block_notes", sType = "string", vDefault = 0 },
		{ sFrom = "stats.parry", sTo = "combat.parry", sType = "number" },
		{ sFrom = "stats.parry_notes", sTo = "combat.parry_notes", sType = "string", vDefault = 0 },
		{ sFrom = "stats.dr_torso", sTo = "combat.dr", sType = "string" },
	});
	DB.setValue(nodeChar, "attributes.current_move", "string", "");
	DB.deleteChild(nodeChar, "stats");
end

local function migrateEncumbrance3(nodeChar)
	local tDodges = {};
	for i = 0, 4 do
		DB.setValue(nodeChar, "encumbrance.enc_" .. i, "number", DB.getValue(nodeChar, "enc_" .. i, 0));
		DB.deleteChild(nodeChar, "enc_" .. i);
		tDodges[i] = DB.getValue(nodeChar, "encumbrance.enc" .. i .. "_dodge", 0);
		DB.deleteChild(nodeChar, "encumbrance.enc" .. i .. "_dodge");
	end
	for i = 0, 4 do
		DB.setValue(nodeChar, "encumbrance.enc" .. i .. "_dodge", "number", tDodges[i]);
	end
end

local function migrateGeneral3(nodeChar)
	copyFields(nodeChar, nodeChar, {
		{ sFrom = "general.race", sTo = "traits.race", sType = "string" },
		{ sFrom = "general.age", sTo = "traits.age", sType = "string" },
		{ sFrom = "general.height", sTo = "traits.height", sType = "string" },
		{ sFrom = "general.weight", sTo = "traits.weight", sType = "string" },
		{ sFrom = "general.size_modifier", sTo = "traits.sizemodifier", sType = "string" },
		{ sFrom = "general.appearance", sTo = "traits.appearance", sType = "string" },
		{ sFrom = "general.tl_score", sTo = "traits.tl", sType = "string" },
		{ sFrom = "general.tl_points", sTo = "traits.tl_points", sType = "number" },
		{ sFrom = "general.description", sTo = "description", sType = "string" },
		{ sFrom = "general.reaction_modifiers", sTo = "traits.reactionmodifiers", sType = "string" },
	});

	local sNotes = DB.getValue(nodeChar, "general.notes", "");
	if sNotes ~= "" then
		local nodeNote = DB.createChild(DB.createChild(nodeChar, "notelist"));
		DB.setValue(nodeNote, "name", "string", "Imported Note");
		DB.setValue(nodeNote, "text", "string", sNotes);
	end

	DB.deleteChild(nodeChar, "general");
end

local function migrateTraits3(nodeChar)
	local tTraitFields = {
		{ sFrom = "trait_name", sTo = "name", sType = "string" },
		{ sFrom = "trait_points", sTo = "points", sType = "number" },
	};

	if DB.getChild(nodeChar, "languagelist") then
		moveList(nodeChar, "languagelist", "traits.languagelist", {
			{ sFrom = "language_name", sTo = "name", sType = "string" },
			{ sFrom = "language_spoken", sTo = "spoken", sType = "string" },
			{ sFrom = "language_written", sTo = "written", sType = "string" },
			{ sFrom = "language_points", sTo = "points", sType = "number" },
		});
	end
	if DB.getChild(nodeChar, "culturelist") then
		moveList(nodeChar, "culturelist", "traits.culturalfamiliaritylist", {
			{ sFrom = "culture_name", sTo = "name", sType = "string" },
			{ sFrom = "culture_points", sTo = "points", sType = "number" },
		});
	end
	if DB.getChild(nodeChar, "adslist") then
		moveList(nodeChar, "adslist", "traits.adslist", tTraitFields);
	end
	if DB.getChild(nodeChar, "disadslist") then
		moveList(nodeChar, "disadslist", "traits.disadslist", tTraitFields);
	end
end

local function migrateAbilities3(nodeChar)
	-- During an import, the other fields recalculate the level, so it comes last
	local tSkillFields = {
		{ sFrom = "skill_name", sTo = "name", sType = "string" },
		{ sFrom = "skill_type", sTo = "type", sType = "string" },
		{ sFrom = "skill_relative_level", sTo = "relativelevel", sType = "string" },
		{ sFrom = "skill_points", sTo = "points", sType = "number" },
		{ sFrom = "skill_level", sTo = "level", sType = "number" },
	};
	if DB.getChild(nodeChar, "skilllist") then
		moveList(nodeChar, "skilllist", "abilities.skilllist", tSkillFields);
	end
	for _,nodeCategory in ipairs(DB.getChildList(nodeChar, "maincategorylist")) do
		moveList(nodeChar, "maincategorylist." .. DB.getName(nodeCategory) .. ".attributelist", "abilities.skilllist", tSkillFields);
	end
	if DB.getChild(nodeChar, "spelllist") then
		moveList(nodeChar, "spelllist", "abilities.spelllist", {
			{ sFrom = "skill_name", sTo = "name", sType = "string" },
			{ sFrom = "skill_type", sTo = "type", sType = "string" },
			{ sFrom = "skill_points", sTo = "points", sType = "number" },
			{ sFrom = "skill_level", sTo = "level", sType = "number" },
		});
	end
	if DB.getChild(nodeChar, "powerlist") then
		moveList(nodeChar, "powerlist", "abilities.powerlist", {
			{ sFrom = "power_name", sTo = "name", sType = "string" },
			{ sFrom = "power_points", sTo = "points", sType = "number" },
		});
	end
end

local function migrateCombat3(nodeChar)
	if DB.getChild(nodeChar, "handweaponlist") then
		moveWeaponList(nodeChar, "handweaponlist", "combat.meleecombatlist", {
			tNameFields = { "handweapon_name", "handweapon_mode" },
			tFields = {
				{ sFrom = "handweapon_notes", sTo = "text", sType = "string" },
				{ sFrom = "handweapon_ST", sTo = "st", sType = "string" },
				{ sFrom = "handweapon_weight", sTo = "weight", sType = "string" },
				{ sFrom = "handweapon_cost", sTo = "cost", sType = "string" },
			},
			sModeList = "meleemodelist",
			tModeFields = {
				{ sFrom = "handweapon_mode", sTo = "name", sType = "string" },
				{ sFrom = "handweapon_skilllevel", sTo = "level", sType = "number" },
				{ sFrom = "handweapon_damage", sTo = "damage", sType = "string" },
				{ sFrom = "handweapon_reach", sTo = "reach", sType = "string" },
				{ sFrom = "handweapon_parry", sTo = "parry", sType = "string" },
			},
		});
	end
	if DB.getChild(nodeChar, "rangedweaponlist") then
		moveWeaponList(nodeChar, "rangedweaponlist", "combat.rangedcombatlist", {
			tNameFields = { "rangedweapon_name", "rangedweapon_name_mode", "rangedweapon_mode" },
			tFields = {
				{ sFrom = "rangedweapon_notes", sTo = "text", sType = "string" },
				{ sFrom = "rangedweapon_ST", sTo = "st", sType = "string" },
				{ sFrom = "rangedweapon_bulk", sTo = "bulk", sType = "number", bFromText = true },
				{ sFrom = "rangedweapon_weight", sTo = "weight", sType = "string" },
				{ sFrom = "rangedweapon_cost", sTo = "cost", sType = "string" },
				{ sFrom = "rangedweapon_lc", sTo = "lc", sType = "string" },
			},
			sModeList = "rangedmodelist",
			tModeFields = {
				{ sFrom = "rangedweapon_name_mode", sTo = "name", sType = "string" },
				{ sFrom = "rangedweapon_skilllevel", sTo = "level", sType = "number", bFromText = true },
				{ sFrom = "rangedweapon_damage", sTo = "damage", sType = "string" },
				{ sFrom = "rangedweapon_acc", sTo = "acc", sType = "number", bFromText = true },
				{ sFrom = "rangedweapon_range", sTo = "range", sType = "string" },
				{ sFrom = "rangedweapon_rof", sTo = "rof", sType = "string", vDefault = 0 },
				{ sFrom = "rangedweapon_shots", sTo = "shots", sType = "string" },
				{ sFrom = "rangedweapon_recoil", sTo = "rcl", sType = "number", bFromText = true },
			},
		});
	end
	if DB.getChild(nodeChar, "DRlist") then
		moveList(nodeChar, "DRlist", "combat.protectionlist", {
			{ sFrom = "DR_score", sTo = "dr", sType = "string", vDefault = 0 },
			{ sFrom = "DR_location", sTo = "location", sType = "string" },
		});
	end
end

local function migrateItem3(nodeItem)
	for _,sField in ipairs({ "name", "location" }) do
		local sValue = DB.getValue(nodeItem, "inventory_" .. sField);
		if sValue then
			DB.setValue(nodeItem, sField, "string", sValue);
			DB.deleteChild(nodeItem, "inventory_" .. sField);
		end
	end
	local nQuantity = tonumber(DB.getValue(nodeItem, "inventory_quantity", ""));
	local nWeight = tonumber(DB.getValue(nodeItem, "inventory_weight", ""));
	local sCost = DB.getValue(nodeItem, "inventory_cost");
	local nDivisor = nQuantity and nQuantity ~= 0 and nQuantity or 1;
	if sCost then
		local nCost = tonumber(sCost);
		DB.setValue(nodeItem, "cost", "string", nCost and tostring(nCost / nDivisor) or sCost);
		DB.deleteChild(nodeItem, "inventory_cost");
	end
	if nWeight then
		DB.setValue(nodeItem, "weight", "number", nWeight / nDivisor);
		DB.deleteChild(nodeItem, "inventory_weight");
	end
	if nQuantity then
		DB.setValue(nodeItem, "count", "number", nQuantity);
		DB.deleteChild(nodeItem, "inventory_quantity");
	end
end

local function migrateCurrentMove3(nodeChar)
	for i = 0, 4 do
		if DB.getValue(nodeChar, "encumbrance.enc_" .. i, 0) == 1 then
			DB.setValue(nodeChar, "attributes.current_move", "string", DB.getValue(nodeChar, "encumbrance.enc" .. i .. "_move", ""));
			DB.setValue(nodeChar, "combat.dodge", "number", DB.getValue(nodeChar, "encumbrance.enc" .. i .. "_dodge", 0));
			return;
		end
	end
end

local function migratePointTotals3(nodeChar)
	copyFields(nodeChar, nodeChar, {
		{ sFrom = "points_cost_totals.total_stats_points", sTo = "pointtotals.attributes", sType = "number" },
		{ sFrom = "points_cost_totals.total_ads_points", sTo = "pointtotals.ads", sType = "number" },
		{ sFrom = "points_cost_totals.total_disads_points", sTo = "pointtotals.disads", sType = "number" },
		{ sFrom = "points_cost_totals.total_quirks_points", sTo = "pointtotals.quirks", sType = "number" },
		{ sFrom = "points_cost_totals.total_skills_points", sTo = "pointtotals.skills", sType = "number" },
		{ sFrom = "points_cost_totals.total_spells_points", sTo = "pointtotals.spells", sType = "number" },
		{ sFrom = "points_cost_totals.total_powers_points", sTo = "pointtotals.powers", sType = "number" },
		{ sFrom = "points_cost_totals.total_points", sTo = "pointtotals.totalpoints", sType = "number" },
		{ sFrom = "points_cost_totals.unspent_points", sTo = "pointtotals.unspentpoints", sType = "number" },
	});
	DB.setValue(nodeChar, "pointtotals.others", "number", 0);
	DB.deleteChild(nodeChar, "points_cost_totals");
end

function migrateChar3(nodeChar)
	if DB.getChild(nodeChar, "stats") then
		migrateStats3(nodeChar);
	end
	if DB.getChild(nodeChar, "encumbrance") then
		migrateEncumbrance3(nodeChar);
	end
	if DB.getChild(nodeChar, "general") then
		migrateGeneral3(nodeChar);
	end
	migrateTraits3(nodeChar);
	migrateAbilities3(nodeChar);
	migrateCombat3(nodeChar);
	for _,nodeItem in ipairs(DB.getChildList(nodeChar, "inventorylist")) do
		migrateItem3(nodeItem);
	end
	migrateCurrentMove3(nodeChar);
	if DB.getChild(nodeChar, "points_cost_totals") then
		migratePointTotals3(nodeChar);
	end

	DB.deleteChild(nodeChar, "use_powers");
	DB.deleteChild(nodeChar, "points_visible");
	DB.deleteChild(nodeChar, "disclaimer_link");
end

function migrateChar4(nodeChar)
	if not DB.getChild(nodeChar, "attributes") then
		return;
	end

	copyFields(nodeChar, nodeChar, {
		{ sFrom = "attributes.hps", sTo = "attributes.hitpoints", sType = "number" },
		{ sFrom = "attributes.hps_points", sTo = "attributes.hitpoints_points", sType = "number" },
		{ sFrom = "attributes.fps", sTo = "attributes.fatiguepoints", sType = "number" },
		{ sFrom = "attributes.fps_points", sTo = "attributes.fatiguepoints_points", sType = "number" },
	});
	for _,sField in ipairs({ "hps", "hps_points", "fps", "fps_points" }) do
		DB.deleteChild(nodeChar, "attributes." .. sField);
	end

	copyFields(nodeChar, nodeChar, {
		{ sFrom = "attributes.current_hps", sTo = "attributes.hps", sType = "number", vDefault = DB.getValue(nodeChar, "attributes.hitpoints", 0) },
		{ sFrom = "attributes.current_fps", sTo = "attributes.fps", sType = "number", vDefault = DB.getValue(nodeChar, "attributes.fatiguepoints", 0) },
		{ sFrom = "attributes.current_move", sTo = "attributes.move", sType = "string" },
	});
	for _,sField in ipairs({ "current_hps", "current_fps", "current_move" }) do
		DB.deleteChild(nodeChar, "attributes." .. sField);
	end
end
function migrateChar5(nodeChar)
	for _,sList in ipairs({ "notelist", "traits.adslist", "traits.disadslist",
			"abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist",
			"combat.meleecombatlist", "combat.rangedcombatlist", "combat.protectionlist" }) do
		for _,nodeOld in ipairs(DB.getChildList(nodeChar, sList)) do
			local nodeText = DB.getChild(nodeOld, "text");
			if nodeText and DB.getType(nodeText) == "string" then
				local sText = DB.getValue(nodeOld, "text", "");
				DB.deleteChild(nodeOld, "text");
				DB.setValue(nodeOld, "text", "formattedtext", sText);
			end
		end
	end
end

function migrateChar6(nodeChar)
	if DB.getChild(nodeChar, "combat.protectionlist") then
		moveList(nodeChar, "combat.protectionlist", "combat.defenseslist", {
			{ sFrom = "name", sTo = "name", sType = "string" },
			{ sFrom = "db", sTo = "db", sType = "number" },
			{ sFrom = "dr", sTo = "dr", sType = "string" },
			{ sFrom = "location", sTo = "locations", sType = "string" },
			{ sFrom = "text", sTo = "text", sType = "formattedtext" },
		});
	end
end

function migrateChar7(nodeChar)
	for _,nodeItem in ipairs(DB.getChildList(nodeChar, "inventorylist")) do
		if not DB.getChild(nodeItem, "isidentified") then
			DB.setValue(nodeItem, "isidentified", "number", 1);
		end
	end
end

local function migratePool8(nodeChar, sMax, sCurrent, sLoss)
	local nMax = DB.getValue(nodeChar, sMax);
	local nCurrent = DB.getValue(nodeChar, sCurrent);
	local nLoss = DB.getValue(nodeChar, sLoss);
	if nCurrent == nil and nMax ~= nil then
		nCurrent = nMax - (nLoss or 0);
		DB.setValue(nodeChar, sCurrent, "number", nCurrent);
	end
	if nLoss == nil then
		DB.setValue(nodeChar, sLoss, "number", math.max((nMax or 0) - (nCurrent or 0), 0));
	end
end

function migrateChar8(nodeChar)
	if DB.getChild(nodeChar, "attributes") then
		migratePool8(nodeChar, "attributes.hitpoints", "attributes.hps", "attributes.injury");
		migratePool8(nodeChar, "attributes.fatiguepoints", "attributes.fps", "attributes.fatigue");
	end
end

function migrateChar9(nodeChar)
	keepAbilityLevels(nodeChar, "skilllist");
	keepAbilityLevels(nodeChar, "spelllist");
end

function migrateChar10(nodeChar)
	keepAbilityLevels(nodeChar, "powerlist");
	local tOtherLevels = {};
	for _,nodeOther in ipairs(DB.getChildList(nodeChar, "abilities.otherlist")) do
		if not DB.getChild(nodeOther, "otherlevel") then
			tOtherLevels[nodeOther] = DB.getValue(nodeOther, "level", 0);
		end
	end
	for nodeOther,nLevel in pairs(tOtherLevels) do
		DB.setValue(nodeOther, "otherlevel", "number", nLevel);
	end
end

-- Combat entries used to show whether or not their item was equipped
function migrateChar11(nodeChar)
	for _,sList in ipairs({ "combat.defenseslist", "combat.meleecombatlist", "combat.rangedcombatlist" }) do
		for _,nodeEntry in ipairs(DB.getChildList(nodeChar, sList)) do
			local nodeItem = CharCombatManager.getLinkedItem(nodeChar, nodeEntry);
			if nodeItem then
				CharManager.setValueIfChanged(nodeItem, "carried", "number", 2);
			end
		end
	end
end

--
-- Effect migrations
--

-- A duration without a unit never counted down
local function migratePermanentEffect11(nodeEffect)
	local sExpiration = DB.getValue(nodeEffect, "expiration", "");
	local bHasUnit = (sExpiration ~= "") or (DB.getValue(nodeEffect, "unit", "") ~= "");
	if bHasUnit and (DB.getValue(nodeEffect, "duration", 0) ~= 0) then
		return;
	end
	if not EffectDurationManager.isCountDownExpiration(sExpiration) then
		return;
	end
	DB.setValue(nodeEffect, "duration", "number", 0);
	DB.setValue(nodeEffect, "expiration", "string", EffectManagerGURPS4e.EXPIRATION_PERM);
	DB.deleteChild(nodeEffect, "unit");
end

function migrateEffect11(nodeEffect)
	local tLegacyUnitCoreRPG = { ["hr"] = "hour", ["day"] = "day" };

	local sUnits = DB.getValue(nodeEffect, "units", "");
	if sUnits == "" then
		sUnits = DB.getValue(nodeEffect, "unit", "");
	end
	if sUnits == "sec+" then
		DB.setValue(nodeEffect, "expiration", "string", EffectManagerGURPS4e.EXPIRATION_INCEND);
		DB.setValue(nodeEffect, "unit", "string", "");
	elseif sUnits == "sec" then
		DB.setValue(nodeEffect, "expiration", "string", EffectManagerGURPS4e.EXPIRATION_DECEND);
		DB.setValue(nodeEffect, "unit", "string", "");
	elseif sUnits == "min" then
		DB.setValue(nodeEffect, "expiration", "string", EffectManagerGURPS4e.EXPIRATION_DECEND);
		DB.setValue(nodeEffect, "unit", "string", "minute");
	elseif tLegacyUnitCoreRPG[sUnits] then
		DB.setValue(nodeEffect, "unit", "string", tLegacyUnitCoreRPG[sUnits]);
	end
	DB.deleteChild(nodeEffect, "units");
	DB.deleteChild(nodeEffect, "status");
	migratePermanentEffect11(nodeEffect);
end

function migrateCombatEffects11()
	local tLegacyUnitSeconds = { ["sec"] = 1, ["min"] = 60 };
	local tLegacyUnitNoTick = { ["hr"] = EffectManagerGURPS4e.EXPIRATION_HOUR, ["day"] = EffectManagerGURPS4e.EXPIRATION_DAY };

	local function migrateCombatEffect(nodeEffect)
		local sUnits = DB.getValue(nodeEffect, "units", "");
		local nDuration = DB.getValue(nodeEffect, "duration", 0);
		if sUnits == "sec+" then
			DB.setValue(nodeEffect, "expiration", "string", EffectManagerGURPS4e.EXPIRATION_INCEND);
		elseif tLegacyUnitNoTick[sUnits] then
			DB.setValue(nodeEffect, "expiration", "string", tLegacyUnitNoTick[sUnits]);
		elseif tLegacyUnitSeconds[sUnits] then
			DB.setValue(nodeEffect, "duration", "number", nDuration * tLegacyUnitSeconds[sUnits]);
			DB.setValue(nodeEffect, "expiration", "string", EffectManagerGURPS4e.EXPIRATION_DECEND);
		end
		DB.deleteChild(nodeEffect, "units");
		DB.deleteChild(nodeEffect, "status");
		migratePermanentEffect11(nodeEffect);
	end

	for _,nodeCT in ipairs(DB.getChildList(CombatManager.CT_LIST)) do
		for _,nodeEffect in ipairs(DB.getChildList(nodeCT, "effects")) do
			migrateCombatEffect(nodeEffect);
		end
	end
	for _,nodeEffect in ipairs(DB.getChildList(CombatManager.CT_EFFECT_PARENT)) do
		migrateCombatEffect(nodeEffect);
	end
end

--
-- Half Move/Dodge checkbox replaced by effects
--

local function removeHalfMoveDodgeBox(node)
	local bTicked = (DB.getValue(node, "attributes.halfmovedodge", 0) == 1);
	DB.deleteChild(node, "attributes.halfmovedodge");
	DB.deleteChild(node, "attributes.halfmovedodge_auto");
	return bTicked;
end

function migrateChar12(nodeChar)
	if removeHalfMoveDodgeBox(nodeChar) then
		if _tTabletopMigrations then
			table.insert(_tTabletopMigrations, function()
				CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
			end);
		else
			CharEncumbranceManagerGURPS4e.updateEncumbranceLevel(nodeChar);
		end
	end

	if DB.getChild(nodeChar, "pointtotals.unspent") then
		if DB.getValue(nodeChar, "pointtotals.unspentpoints", 0) == 0 then
			DB.setValue(nodeChar, "pointtotals.unspentpoints", "number", DB.getValue(nodeChar, "pointtotals.unspent", 0));
		end
		DB.deleteChild(nodeChar, "pointtotals.unspent");
	end

	for _,sList in ipairs({ "abilities.skilllist", "abilities.spelllist", "abilities.powerlist" }) do
		for _,nodeAbility in ipairs(DB.getChildList(nodeChar, sList)) do
			local sType = DB.getValue(nodeAbility, "type", "");
			local sNormal = sType:match("^%a+/[%a%s]+$") and CharAbilityManager.normalizeType(sType);
			if (sNormal or "") ~= "" and sNormal ~= sType then
				DB.setValue(nodeAbility, "type", "string", sNormal);
			end
		end
	end
end

function migrateCombatants12()
	local function restoreHalfMoveDodge(nodeCT)
		local bTicked = removeHalfMoveDodgeBox(nodeCT);
		local nodeDodge = DB.getChild(nodeCT, "basedodge");
		if bTicked and not ActorManager.isPC(nodeCT) and DB.getChild(nodeCT, "basemove") then
			DB.setValue(nodeCT, "attributes.move", "string", DB.getValue(nodeCT, "basemove", "0"));
			ActorManagerGURPS4e.updateEffectMove(nodeCT);
			if nodeDodge then
				DB.setValue(nodeCT, "combat.dodge", "number", DB.getValue(nodeCT, "basedodge", 0));
			end
		end
		if nodeDodge then
			DB.deleteNode(nodeDodge);
		end
	end

	table.insert(_tTabletopMigrations, function()
		for _,nodeCT in pairs(CombatManager.getCombatantNodes()) do
			restoreHalfMoveDodge(nodeCT);
		end
	end);
end

--
-- NPC fields that releases before v3.20.0 renamed without converting them
--

local function getFormattedText(node, sField)
	local sText = DB.getValue(node, sField, "");
	return sText:gsub("</?p%s*/?>", ""):match("%S") and sText or "";
end

local function joinFormattedText(node, sFrom, sTo)
	local sText, sTarget = getFormattedText(node, sFrom), getFormattedText(node, sTo);
	if not sTarget:find(sText, 1, true) then
		DB.setValue(node, sTo, "formattedtext", sTarget .. sText);
	end
	DB.deleteChild(node, sFrom);
end

function migrateNPC14(nodeNPC)
	for _,tField in ipairs({
		{ sFrom = "attributes.hps", sTo = "attributes.hitpoints", sType = "number" },
		{ sFrom = "attributes.fps", sTo = "attributes.fatiguepoints", sType = "number" },
		{ sFrom = "traits.reaction_modifiers", sTo = "traits.reactionmodifiers", sType = "string" },
	}) do
		if DB.getChild(nodeNPC, tField.sFrom) then
			if not hasContent(nodeNPC, { { sFrom = tField.sTo } }) then
				copyFields(nodeNPC, nodeNPC, { tField });
			end
			DB.deleteChild(nodeNPC, tField.sFrom);
		end
	end

	for _,nodeOld in ipairs(DB.getChildList(nodeNPC, "abilitieslist")) do
		DB.copyNode(nodeOld, DB.createChild(DB.createChild(nodeNPC, "abilities.abilitieslist")));
	end
	DB.deleteChild(nodeNPC, "abilitieslist");

	joinFormattedText(nodeNPC, "notes", "text");
end

function migrateCombatants14()
	for _,nodeCT in ipairs(DB.getChildList(CombatManager.CT_LIST)) do
		if DB.getValue(nodeCT, "link", "") == "npc" then
			VersionManagerGURPS4e.migrateNPC14(nodeCT);
			-- Entries from before data version 8 have no injury, which the current HP are now calculated from
			migratePool8(nodeCT, "attributes.hitpoints", "hps", "injury");
			migratePool8(nodeCT, "attributes.fatiguepoints", "fps", "fatigue");
		end
	end
end

--
-- The Notes tab of vehicles, which had a second notes box on the Main tab
--

function migrateVehicle15(nodeVehicle)
	joinFormattedText(nodeVehicle, "text", "notes");
end

function migrateCombatants15()
	for _,nodeCT in ipairs(DB.getChildList(CombatManager.CT_LIST)) do
		if DB.getValue(nodeCT, "link", "") == "vehicle" then
			VersionManagerGURPS4e.migrateVehicle15(nodeCT);
		end
	end
end
