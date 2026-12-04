--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

DEFAULT_BASIS_NAME = "Attribute";

local MIN_ABILITY_NAME_LENGTH = 3;
local DEFAULT_NEW_ABILITY_POINTS = 1;

local _tBasisNames = {
	["st"] = "ST", ["dx"] = "DX", ["iq"] = "IQ", ["ht"] = "HT",
	["will"] = "Will", ["per"] = "Per", ["perception"] = "Per",
	["tech"] = "Tech", ["technique"] = "Tech",
};
local _tDifficulties = {
	["easy"] = "E", ["e"] = "E",
	["average"] = "A", ["a"] = "A",
	["hard"] = "H", ["h"] = "H",
	["very hard"] = "VH", ["vh"] = "VH",
};

local _tSkillNames = {};

function onTabletopInit()
	if not Session.IsHost then
		return;
	end

	local tDataHandlers = {
		["skilllist"] = { fn = CharAbilityManager.onSkillDataChanged, tFields = { "type", "points", "defaults", "level_adj", "points_adj" } },
		["spelllist"] = { fn = CharAbilityManager.onSpellDataChanged, tFields = { "type", "points", "level_adj", "points_adj" } },
		["powerlist"] = { fn = CharAbilityManager.onPowerDataChanged, tFields = { "type", "points", "defaults", "level_adj", "points_adj" } },
		["otherlist"] = { fn = CharAbilityManager.onOtherDataChanged, tFields = { "otherlevel", "points", "defaults" } },
	};
	for sList,tHandler in pairs(tDataHandlers) do
		for _,sField in ipairs(tHandler.tFields) do
			DB.addHandler("charsheet.*.abilities." .. sList .. ".*." .. sField, "onUpdate", tHandler.fn);
		end
	end
	DB.addHandler("charsheet.*.abilities.skilllist.*.name", "onUpdate", CharAbilityManager.onSkillNameChanged);
	DB.addHandler("charsheet.*.abilities.skilllist.*.level", "onUpdate", CharAbilityManager.onSkillLevelChanged);

	CharAbilityManager.initSkillNames();
end

--
-- Change handlers
--

local function onAbilityDataChanged(nodeField, fnReconcile)
	fnReconcile(DB.getParent(nodeField));
	CharManager.updatePointsTotal(DB.getChild(nodeField, "....."));
end

function onSkillDataChanged(nodeField)
	onAbilityDataChanged(nodeField, CharAbilityManager.reconcileSkill);
end

function onSpellDataChanged(nodeField)
	onAbilityDataChanged(nodeField, CharAbilityManager.reconcileSpell);
end

function onPowerDataChanged(nodeField)
	onAbilityDataChanged(nodeField, CharAbilityManager.reconcileSkill);
end

function onOtherDataChanged(nodeField)
	onAbilityDataChanged(nodeField, CharAbilityManager.reconcileOther);
end

-- Skill names by node path, so a rename knows the old name
function initSkillNames()
	for _,nodeChar in ipairs(DB.getChildList("charsheet")) do
		for _,nodeSkill in ipairs(DB.getChildList(nodeChar, "abilities.skilllist")) do
			_tSkillNames[DB.getPath(nodeSkill)] = DB.getValue(nodeSkill, "name", "");
		end
	end
end

local function defaultsNameEither(sDefaults, sOldName, sNewName)
	for _,sName in ipairs(CharAbilityManager.parseAbilityDefaultNames(sDefaults)) do
		if (sName == sOldName) or (sName == sNewName) then
			return true;
		end
	end
	return false;
end

function onSkillNameChanged(nodeField)
	local nodeSkill = DB.getParent(nodeField);
	local sPath = DB.getPath(nodeSkill);
	local sOldName = _tSkillNames[sPath];
	local sNewName = DB.getValue(nodeField, "", "");
	_tSkillNames[sPath] = sNewName;

	CharAbilityManager.reconcileSkill(nodeSkill);
	for _,nodeOther in ipairs(DB.getChildList(DB.getParent(nodeSkill))) do
		local sDefaults = DB.getValue(nodeOther, "defaults", "");
		if (nodeOther ~= nodeSkill) and (sDefaults ~= "") and (not sOldName or defaultsNameEither(sDefaults, sOldName, sNewName)) then
			CharAbilityManager.reconcileSkill(nodeOther);
		end
	end
end

function onSkillLevelChanged(nodeField)
	CharAbilityManager.reconcileDependentSkills(DB.getParent(nodeField));
end

--
-- Levels
--

local function setIfChanged(node, sField, sType, vValue)
	if DB.getValue(node, sField, (sType == "number") and 0 or "") ~= vValue then
		DB.setValue(node, sField, sType, vValue);
	end
end

local function getTotalPoints(nodeAbility)
	return math.max(0, DB.getValue(nodeAbility, "points", 0) + DB.getValue(nodeAbility, "points_adj", 0));
end

function reconcileSkill(nodeSkill)
	if not nodeSkill then
		return;
	end

	local nodeChar = DB.getChild(nodeSkill, "....");
	local sDefaults = DB.getValue(nodeSkill, "defaults", "");
	local nLevelAdj = DB.getValue(nodeSkill, "level_adj", 0);

	local sBasis, sRelative, nLevel = "", "", nLevelAdj;
	local tInfo = CharAbilityManager.calculateAbilityInfo(nodeChar, DB.getValue(nodeSkill, "type", ""), getTotalPoints(nodeSkill),
			DB.getValue(nodeSkill, "name", ""), sDefaults, nLevelAdj);
	if tInfo then
		sBasis, sRelative, nLevel = tInfo.basis or "", tInfo.relativelevel or "", tInfo.level;
	else
		local nBestDefault = CharAbilityManager.getBestDefaultLevel(nodeChar, sDefaults);
		if nBestDefault > 0 then
			sRelative = CharAbilityManager.makeRelativeLevelString("Def", nLevelAdj);
			nLevel = nBestDefault + nLevelAdj;
		end
	end

	setIfChanged(nodeSkill, "basis", "string", sBasis);
	setIfChanged(nodeSkill, "relativelevel", "string", sRelative);
	setIfChanged(nodeSkill, "level", "number", nLevel);
end

function reconcileSpell(nodeSpell)
	if not nodeSpell then
		return;
	end

	local nLevelAdj = DB.getValue(nodeSpell, "level_adj", 0);
	local tInfo = CharAbilityManager.calculateAbilityInfo(DB.getChild(nodeSpell, "...."), DB.getValue(nodeSpell, "type", ""), getTotalPoints(nodeSpell),
			DB.getValue(nodeSpell, "name", ""), "", nLevelAdj);
	setIfChanged(nodeSpell, "level", "number", tInfo and tInfo.level or nLevelAdj);
end

function reconcileOther(nodeOther)
	if not nodeOther then
		return;
	end

	local nBestDefault = CharAbilityManager.getBestDefaultLevel(DB.getChild(nodeOther, "...."), DB.getValue(nodeOther, "defaults", ""));
	setIfChanged(nodeOther, "level", "number", math.max(nBestDefault, DB.getValue(nodeOther, "otherlevel", 0)));
end

function reconcileDependentSkills(nodeChangedSkill)
	local sChangedName = DB.getValue(nodeChangedSkill, "name", "");
	if #sChangedName < MIN_ABILITY_NAME_LENGTH then
		return;
	end

	for _,nodeSkill in ipairs(DB.getChildList(DB.getParent(nodeChangedSkill))) do
		if (nodeSkill ~= nodeChangedSkill)
				and StringManager.contains(CharAbilityManager.parseAbilityDefaultNames(DB.getValue(nodeSkill, "defaults", "")), sChangedName) then
			CharAbilityManager.reconcileSkill(nodeSkill);
		end
	end
end

function reconcileAbilitiesBasedOn(nodeActor, sBasis)
	if not ActorManager.isPC(nodeActor) then
		return;
	end

	local tTypedLists = {
		{ sList = "abilities.skilllist", fnReconcile = CharAbilityManager.reconcileSkill },
		{ sList = "abilities.spelllist", fnReconcile = CharAbilityManager.reconcileSpell },
		{ sList = "abilities.powerlist", fnReconcile = CharAbilityManager.reconcileSkill },
	};
	for _,tTyped in ipairs(tTypedLists) do
		for _,nodeAbility in ipairs(DB.getChildList(nodeActor, tTyped.sList)) do
			local tType = CharAbilityManager.getBasisAndDiffFromType(DB.getValue(nodeAbility, "type", ""));
			if tType and (tType.basis == sBasis) then
				tTyped.fnReconcile(nodeAbility);
			end
		end
	end
	for _,nodeOther in ipairs(DB.getChildList(nodeActor, "abilities.otherlist")) do
		CharAbilityManager.reconcileOther(nodeOther);
	end
end

--
-- Names and defaults
-- "Guns/TL8 (Pistol)-2" is the skill "Guns/TL8 (Pistol)" at -2; a hyphen with no number after it is part of the name
--

function splitAbilityModifier(sExpression)
	local sTrimmed = StringManager.trim(sExpression or "");
	local sName, sModifier = sTrimmed:match("^(.-)%s*([+-]%s*%d+)$");
	if sName and sName ~= "" then
		return StringManager.trim(sName), tonumber((sModifier:gsub("%s+", "")));
	end
	return sTrimmed, nil;
end

function parseAbilityExpression(sExpression)
	if (sExpression or "") == "" then
		return nil;
	end

	local tAbility = {};
	local sRemainder;
	sRemainder, tAbility.modifier = CharAbilityManager.splitAbilityModifier(sExpression);
	tAbility.name = sRemainder;

	local sBefore, sSpecialty = sRemainder:match("(.+)%((.+)%)$");
	if sSpecialty then
		tAbility.specialty = sSpecialty;
		sRemainder = StringManager.trim(sBefore);
	end

	local sTechLevel;
	sBefore, sTechLevel = sRemainder:match("(.+)%/TL(.*)$");
	if sTechLevel then
		tAbility.tl = sTechLevel;
		sRemainder = StringManager.trim(sBefore);
	end

	if sRemainder == "" then
		return tAbility;
	end

	tAbility.wild = (sRemainder:sub(-1) == "!");
	if tAbility.wild then
		sRemainder = sRemainder:sub(1, -2);
	end
	tAbility.root_name = sRemainder;
	return tAbility;
end

function parseAbilityDefaultNames(sDefaults)
	local tNames = {};
	for _,sDefault in ipairs(StringManager.split(sDefaults or "", ",", true)) do
		table.insert(tNames, (CharAbilityManager.splitAbilityModifier(sDefault)));
	end
	return tNames;
end

-- The actor's stat for each default it can use, by default expression. An ability counts once it has points.
function parseAbilityDefaults(nodeActor, sDefaults)
	local tStats = {};
	if not nodeActor or not sDefaults then
		return tStats;
	end

	for _,sDefault in ipairs(StringManager.split(sDefaults, ",", true)) do
		local tDefault = CharAbilityManager.parseAbilityExpression(sDefault);
		if tDefault then
			if tDefault.name == "None" then
				return {};
			end

			local tStat = ActorManagerGURPS4e.getStat(nodeActor, tDefault.name);
			if tStat and tStat.level then
				local bAttribute = (tStat.statType == "attribute");
				if bAttribute or (tStat.points > 0) or (tStat.points_adj > 0) then
					-- Rule of 20 (B173)
					local nLevel = bAttribute and math.min(tStat.level, 20) or tStat.level;
					tDefault.level = nLevel + (tDefault.modifier or 0);
					tStat.defaultInfo = tDefault;
					tStats[sDefault] = tStat;
				end
			end
		end
	end
	return tStats;
end

function getBestDefaultLevel(nodeChar, sDefaults)
	local nBest = 0;
	for _,tStat in pairs(CharAbilityManager.parseAbilityDefaults(nodeChar, sDefaults)) do
		nBest = math.max(nBest, tStat.defaultInfo.level);
	end
	return nBest;
end

function isBasedOnAbility(nodeChar, sName, sNameToFind, tVisited)
	if not nodeChar or ((sName or "") == "") or ((sNameToFind or "") == "") then
		return false;
	end
	if sName == sNameToFind then
		return true;
	end

	tVisited = tVisited or {};
	if tVisited[sName] then
		return false;
	end
	tVisited[sName] = true;

	local tStat = ActorManagerGURPS4e.getStat(nodeChar, sName);
	if not tStat or (tStat.statType == "attribute") or not tStat.basis or (tStat.basis == CharAbilityManager.DEFAULT_BASIS_NAME) then
		return false;
	end
	return CharAbilityManager.isBasedOnAbility(nodeChar, tStat.basis, sNameToFind, tVisited);
end

--
-- Types: "DX/A" is basis DX, difficulty Average
--

local function parseType(sType)
	local sBasis, sDifficulty = (sType or ""):match("^(%a+)/([%a%s]+)");
	if not sBasis then
		return nil;
	end
	sDifficulty = StringManager.trim(sDifficulty);
	return _tBasisNames[sBasis:lower()] or sBasis, _tDifficulties[sDifficulty:lower()], sDifficulty;
end

function getBasisAndDiffFromType(sType)
	local sBasis, sDifficulty, sUnknownDifficulty = parseType(sType);
	if not sBasis then
		return nil;
	end
	return { basis = sBasis, difficulty = sDifficulty or sUnknownDifficulty };
end

-- The type as the sheet stores it: nil when the text isn't a type, "" for an unknown difficulty
function normalizeType(sType)
	local sBasis, sDifficulty = parseType(sType);
	if not sBasis then
		return nil;
	end
	return sDifficulty and (sBasis .. "/" .. sDifficulty) or "";
end

--
-- Level from points (B170) and defaults (B173)
--

function calculatePointsNeededForAbilityLevel(nStatLevel, sDifficulty, nDesiredLevel)
	local nRelative = nDesiredLevel - nStatLevel;
	if sDifficulty == "A" then
		nRelative = nRelative + 1;
	elseif sDifficulty == "H" then
		nRelative = nRelative + 2;
	elseif sDifficulty == "VH" then
		nRelative = nRelative + 3;
	end

	if nRelative >= 2 then
		return (nRelative - 1) * 4;
	elseif nRelative >= 1 then
		return 2;
	elseif nRelative >= 0 then
		return 1;
	end
	return 0;
end

function makeRelativeLevelString(sBasis, nRelative)
	if #sBasis > 4 then
		sBasis = "Base";
	end
	if nRelative >= 0 then
		return sBasis .. "+" .. tostring(nRelative);
	end
	return sBasis .. tostring(nRelative);
end

function calculateAbilityInfo(nodeChar, sType, nPoints, sName, sDefaults, nLevelAdj)
	if not nodeChar then
		return nil;
	end
	local tType = CharAbilityManager.getBasisAndDiffFromType(sType);
	local tName = CharAbilityManager.parseAbilityExpression(sName);
	if not tType or not tName then
		return nil;
	end

	local nBestDefault, tBestDefault = 0, nil;
	for _,tStat in pairs(CharAbilityManager.parseAbilityDefaults(nodeChar, sDefaults)) do
		if (tStat.defaultInfo.level > nBestDefault) and not CharAbilityManager.isBasedOnAbility(nodeChar, tStat.name, tName.name) then
			nBestDefault = tStat.defaultInfo.level;
			tBestDefault = tStat;
		end
	end
	local bAbilityDefault = tBestDefault and (tBestDefault.statType ~= "attribute");

	local sBasis = CharAbilityManager.DEFAULT_BASIS_NAME;
	local nLevel = nLevelAdj;
	local sRelative = "";

	if tType.basis == "Tech" then
		-- Technique: bought up from its default
		if tBestDefault then
			nLevel = nLevel + nBestDefault;
			if bAbilityDefault then
				sBasis = tBestDefault.name;
			end
			if nPoints > 0 then
				if tType.difficulty == "A" then
					nLevel = nLevel + nPoints;
				elseif (tType.difficulty == "H") and (nPoints >= 2) then
					nLevel = nLevel + nPoints - 1;
				end
			end
			sRelative = CharAbilityManager.makeRelativeLevelString("Def", nLevel - nBestDefault);
		end
	elseif tName.wild then
		-- Wildcard skill: triple cost, attributes only
		local tBaseStat = ActorManagerGURPS4e.getStat(nodeChar, tType.basis);
		if tBaseStat and (tBaseStat.statType == "attribute") then
			if nPoints >= 6 then
				nLevel = nLevel + tBaseStat.level + math.floor(nPoints / 12) - 2;
			elseif nPoints >= 3 then
				nLevel = nLevel + tBaseStat.level - 3;
			end
			sRelative = CharAbilityManager.makeRelativeLevelString(tType.basis, nLevel - tBaseStat.level);
		end
	else
		local tBaseStat = ActorManagerGURPS4e.getStat(nodeChar, tType.basis);
		if tBaseStat then
			if nPoints <= 0 then
				-- No points: the best default
				if tBestDefault then
					nLevel = nLevel + nBestDefault;
					if bAbilityDefault then
						sBasis = tBestDefault.name;
					end
				end
				sRelative = CharAbilityManager.makeRelativeLevelString("Def", nLevel - tBaseStat.level);
			else
				-- Improving a skill from its default (B173)
				if bAbilityDefault then
					local nDefaultPoints = CharAbilityManager.calculatePointsNeededForAbilityLevel(tBaseStat.level, tType.difficulty, nBestDefault);
					if nDefaultPoints > 0 then
						sBasis = tBestDefault.name;
					end
					nPoints = nPoints + nDefaultPoints;
				end

				if nPoints >= 2 then
					nLevel = nLevel + tBaseStat.level + math.floor(nPoints / 4) - 2;
				else
					nLevel = nLevel + tBaseStat.level - 3;
				end
				if tType.difficulty == "E" then
					nLevel = nLevel + 3;
				elseif tType.difficulty == "A" then
					nLevel = nLevel + 2;
				elseif tType.difficulty == "H" then
					nLevel = nLevel + 1;
				end

				local sRelativeTo = (nBestDefault == nLevel) and "Def" or tType.basis;
				sRelative = CharAbilityManager.makeRelativeLevelString(sRelativeTo, nLevel - tBaseStat.level);
			end
		end
	end

	return { basis = sBasis, level = nLevel, relativelevel = sRelative };
end

--
-- Abilities added from library records
--

local function createAbility(nodeChar, sList, nodeAbility)
	local nodeNew = DB.createChild(DB.createChild(nodeChar, "abilities." .. sList));
	DB.setValue(nodeNew, "name", "string", DB.getValue(nodeAbility, "name", ""));
	DB.setValue(nodeNew, "page", "string", DB.getValue(nodeAbility, "page", ""));
	DB.setValue(nodeNew, "text", "formattedtext", DB.getValue(nodeAbility, "text", ""));
	return nodeNew;
end

local function setNewAbilityLevelData(nodeNew, sType, sDefaults)
	DB.setValue(nodeNew, "type", "string", CharAbilityManager.normalizeType(sType) or "");
	DB.setValue(nodeNew, "points", "number", DEFAULT_NEW_ABILITY_POINTS);
	if sDefaults then
		DB.setValue(nodeNew, "defaults", "string", sDefaults);
	end
	DB.setValue(nodeNew, "level_adj", "number", 0);
	DB.setValue(nodeNew, "points_adj", "number", 0);
end

local function addSkill(nodeChar, nodeAbility)
	local nodeSkill = createAbility(nodeChar, "skilllist", nodeAbility);
	DB.setValue(nodeSkill, "prereqs", "string", DB.getValue(nodeAbility, "skillprerequisite", ""));
	setNewAbilityLevelData(nodeSkill, DB.getValue(nodeAbility, "skilltype", ""), DB.getValue(nodeAbility, "skilldefault", ""));
end

local function addSpell(nodeChar, nodeAbility)
	local nodeSpell = createAbility(nodeChar, "spelllist", nodeAbility);
	DB.setValue(nodeSpell, "class", "string", DB.getValue(nodeAbility, "spellclass", ""));
	DB.setValue(nodeSpell, "time", "string", DB.getValue(nodeAbility, "spelltimetocast", ""));
	DB.setValue(nodeSpell, "duration", "string", DB.getValue(nodeAbility, "spellduration", ""));
	DB.setValue(nodeSpell, "costmaintain", "string", DB.getValue(nodeAbility, "spellcost", ""));
	DB.setValue(nodeSpell, "resist", "string", DB.getValue(nodeAbility, "spellresist", ""));
	DB.setValue(nodeSpell, "college", "string", DB.getValue(nodeAbility, "spellcollege", ""));
	DB.setValue(nodeSpell, "prereqs", "string", DB.getValue(nodeAbility, "spellprerequisite", ""));
	setNewAbilityLevelData(nodeSpell, DB.getValue(nodeAbility, "spelltype", ""));
end

local function addPower(nodeChar, nodeAbility)
	local nodePower = createAbility(nodeChar, "powerlist", nodeAbility);
	setNewAbilityLevelData(nodePower, DB.getValue(nodeAbility, "powerskill", ""), DB.getValue(nodeAbility, "powerdefault", ""));
end

local function addOther(nodeChar, nodeAbility)
	local nodeOther = createAbility(nodeChar, "otherlist", nodeAbility);
	DB.setValue(nodeOther, "points", "number", DB.getValue(nodeAbility, "otherpoints", 0));
	DB.setValue(nodeOther, "level", "number", DB.getValue(nodeAbility, "otherlevel", 0));
	DB.setValue(nodeOther, "otherlevel", "number", DB.getValue(nodeAbility, "otherlevel", 0));
	DB.setValue(nodeOther, "defaults", "string", DB.getValue(nodeAbility, "otherdefault", ""));
end

local function addNPCAbility(nodeChar, nodeAbility, sTypeField)
	local sName = DB.getValue(nodeAbility, "name", "");
	local nodeNew = DB.createChild(DB.createChild(nodeChar, "abilities.abilitieslist"));
	DB.setValue(nodeNew, "name", "string", sName);
	DB.setValue(nodeNew, "level", "number", DB.getValue(nodeAbility, "otherlevel", 0));
	if not sTypeField then
		return;
	end

	local tInfo = CharAbilityManager.calculateAbilityInfo(nodeChar, DB.getValue(nodeAbility, sTypeField, ""), DEFAULT_NEW_ABILITY_POINTS,
			sName, DB.getValue(nodeAbility, "defaults", ""), 0);
	if tInfo then
		DB.setValue(nodeNew, "level", "number", tInfo.level);
	end
end

local function getAbilityKind(nodeAbility)
	if LibraryDataGURPS4e.isSkill(nodeAbility) then
		return addSkill, "skilltype";
	elseif LibraryDataGURPS4e.isSpell(nodeAbility) then
		return addSpell, "spelltype";
	elseif LibraryDataGURPS4e.isPower(nodeAbility) then
		return addPower, "powerskill";
	elseif LibraryDataGURPS4e.isOther(nodeAbility) then
		return addOther, nil;
	end
	return nil, nil;
end

function addAbility(nodeChar, nodeAbility)
	if not nodeChar or not nodeAbility or not ActorManager.getCreatureNode(nodeChar) then
		return false;
	end
	local fnAddToPC, sTypeField = getAbilityKind(nodeAbility);
	if not fnAddToPC then
		return false;
	end

	if ActorManager.isRecordType(nodeChar, "npc") then
		addNPCAbility(nodeChar, nodeAbility, sTypeField);
		return true;
	elseif ActorManager.isPC(nodeChar) then
		fnAddToPC(nodeChar, nodeAbility);
		return true;
	end
	return false;
end
