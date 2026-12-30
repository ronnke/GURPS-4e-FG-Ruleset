--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

DEFAULT_BASIS_NAME = "Attribute";
TECHNIQUE_BASIS = "Tech";

local ATTRIBUTE_DEFAULT_MAX = 20;
local MIN_ABILITY_NAME_LENGTH = 2;
local DEFAULT_NEW_ABILITY_POINTS = 1;
local MIN_WILDCARD_POINTS = 3;

local _tBasisNames = {
	["st"] = "ST", ["dx"] = "DX", ["iq"] = "IQ", ["ht"] = "HT",
	["strength"] = "ST", ["dexterity"] = "DX", ["intelligence"] = "IQ", ["health"] = "HT",
	["will"] = "Will", ["per"] = "Per", ["perception"] = "Per",
	["tech"] = TECHNIQUE_BASIS, ["technique"] = TECHNIQUE_BASIS,
};
local _tDifficulties = {
	["easy"] = "E", ["e"] = "E",
	["average"] = "A", ["a"] = "A",
	["hard"] = "H", ["h"] = "H",
	["very hard"] = "VH", ["vh"] = "VH",
};

-- Prefixes such as SKILL: that limit a default or a weapon skill to one kind of ability
local _tAbilityKinds = { ["skill"] = true, ["spell"] = true, ["power"] = true, ["other"] = true };

-- The kinds of ability that a default without a prefix can use. The other lists have no limit
local _tDefaultKinds = {
	["skilllist"] = { ["skill"] = true },
	["powerlist"] = { ["skill"] = true, ["power"] = true },
};

local _tAbilityLists = { "skilllist", "spelllist", "powerlist", "otherlist" };
local _tAbilityNames = {};

-- Set while an attribute updates the abilities, which then share one search for the defaults that use them
local _tChangedNames;

-- The old name finds the defaults and weapons that used a renamed or deleted ability
local function trackAbilityNames(sRecords, sList)
	local sListPath = sRecords .. ".*.abilities." .. sList;
	DB.addHandler(sListPath .. ".*.name", "onAdd", CharAbilityManager.onAbilityNameAdded);
	DB.addHandler(sListPath .. ".*.name", "onUpdate", CharAbilityManager.onAbilityNameChanged);
	DB.addHandler(sListPath, "onChildDeleted", CharAbilityManager.onAbilityDeleted);

	for _,nodeActor in ipairs(DB.getChildList(sRecords)) do
		for _,nodeAbility in ipairs(DB.getChildList(nodeActor, "abilities." .. sList)) do
			_tAbilityNames[DB.getPath(nodeAbility)] = DB.getValue(nodeAbility, "name", "");
		end
	end
end

function onTabletopInit()
	if not Session.IsHost then
		return;
	end

	local tDataFields = {
		["skilllist"] = { "defaults", "level_adj" },
		["spelllist"] = { "level_adj" },
		["powerlist"] = { "defaults", "level_adj" },
		["otherlist"] = { "otherlevel", "defaults" },
	};
	for sList,tFields in pairs(tDataFields) do
		local sListPath = "charsheet.*.abilities." .. sList;
		for _,sField in ipairs(tFields) do
			DB.addHandler(sListPath .. ".*." .. sField, "onUpdate", CharAbilityManager.onAbilityDataChanged);
		end
		for _,sField in ipairs({ "type", "points", "points_adj" }) do
			DB.addHandler(sListPath .. ".*." .. sField, "onUpdate", CharAbilityManager.onAbilityTrainingChanged);
		end
		DB.addHandler(sListPath .. ".*.level", "onUpdate", CharAbilityManager.onAbilityLevelChanged);
		trackAbilityNames("charsheet", sList);
	end
	for _,sRecords in ipairs({ "npc", CombatManager.CT_LIST }) do
		trackAbilityNames(sRecords, "abilitieslist");
	end
end

--
-- Change handlers
--

function onAbilityDataChanged(nodeField)
	CharAbilityManager.reconcileAbility(DB.getParent(nodeField));
end

-- The type and points also decide whether anything can default to the ability
function onAbilityTrainingChanged(nodeField)
	local nodeAbility = DB.getParent(nodeField);
	CharAbilityManager.reconcileAbility(nodeAbility);
	CharAbilityManager.reconcileDependentAbilities(nodeAbility);
	CharCombatManager.updateWeaponDefaults(DB.getChild(nodeAbility, "...."), DB.getValue(nodeAbility, "name", ""));
end

local function hasDefault(sDefaults, tNames)
	for sName in pairs(tNames) do
		if sDefaults:find(sName, 1, true) then
			for _,sDefaultName in ipairs(CharAbilityManager.parseAbilityDefaultNames(sDefaults)) do
				if CharAbilityManager.isReferenceTo(sDefaultName, sName) then
					return true;
				end
			end
		end
	end
	return false;
end

-- The names are keys. Without them, every ability with defaults is updated
local function updateDefaults(nodeAbilities, nodeChanged, tNames)
	for _,sList in ipairs(_tAbilityLists) do
		for _,nodeAbility in ipairs(DB.getChildList(nodeAbilities, sList)) do
			local sDefaults = DB.getValue(nodeAbility, "defaults", "");
			if nodeAbility ~= nodeChanged and sDefaults ~= "" and (not tNames or hasDefault(sDefaults, tNames)) then
				CharAbilityManager.reconcileAbility(nodeAbility);
			end
		end
	end
end

function onAbilityDeleted(nodeList, sChild)
	local sPath = DB.getPath(nodeList, sChild);
	local sOldName = _tAbilityNames[sPath];
	_tAbilityNames[sPath] = nil;
	updateDefaults(DB.getParent(nodeList), nil, sOldName and { [sOldName] = true });
	CharCombatManager.updateWeaponLevels(DB.getChild(nodeList, "..."), sOldName);
end

-- A copied record arrives with its names
function onAbilityNameAdded(nodeField)
	_tAbilityNames[DB.getPath(DB.getParent(nodeField))] = DB.getValue(nodeField, "", "");
end

function onAbilityNameChanged(nodeField)
	local nodeAbility = DB.getParent(nodeField);
	local sPath = DB.getPath(nodeAbility);
	local sOldName = _tAbilityNames[sPath];
	local sNewName = DB.getValue(nodeField, "", "");
	_tAbilityNames[sPath] = sNewName;

	local nodeActor = DB.getChild(nodeAbility, "....");
	if ActorManager.isPC(nodeActor) then
		CharAbilityManager.reconcileAbility(nodeAbility);
		updateDefaults(DB.getChild(nodeAbility, "..."), nodeAbility, sOldName and { [sOldName] = true, [sNewName] = true });
	end
	CharCombatManager.updateWeaponLevels(nodeActor, sNewName, sOldName);
end

function onAbilityLevelChanged(nodeField)
	CharAbilityManager.reconcileDependentAbilities(DB.getParent(nodeField));
end

--
-- Levels
--

local function setIfChanged(node, sField, sType, vValue)
	if DB.getValue(node, sField, (sType == "number") and 0 or "") == vValue then
		return false;
	end
	DB.setValue(node, sField, sType, vValue);
	return true;
end

local function getTotalPoints(nodeAbility)
	return math.max(0, DB.getValue(nodeAbility, "points", 0) + DB.getValue(nodeAbility, "points_adj", 0));
end

function reconcileAbility(nodeAbility)
	local sList = DB.getName(DB.getParent(nodeAbility));
	if sList == "spelllist" then
		CharAbilityManager.reconcileSpell(nodeAbility);
	elseif sList == "otherlist" then
		CharAbilityManager.reconcileOther(nodeAbility);
	else
		CharAbilityManager.reconcileSkill(nodeAbility);
	end
end

local function setBasisAndLevel(nodeAbility, sBasis, nLevel)
	local bBasisChanged = setIfChanged(nodeAbility, "basis", "string", sBasis);
	local bLevelChanged = setIfChanged(nodeAbility, "level", "number", nLevel);
	if bBasisChanged and not bLevelChanged then
		CharAbilityManager.reconcileDependentAbilities(nodeAbility);
	end
end

function getLevelInfo(nodeAbility, nLevelAdj)
	local nodeChar = DB.getChild(nodeAbility, "....");
	local sName = DB.getValue(nodeAbility, "name", "");
	local sDefaults = DB.getValue(nodeAbility, "defaults", "");

	local tInfo = CharAbilityManager.calculateAbilityInfo(nodeChar, DB.getValue(nodeAbility, "type", ""), getTotalPoints(nodeAbility),
			sName, sDefaults, nLevelAdj, nodeAbility);
	if tInfo then
		return tInfo;
	end

	local nBestDefault, sBasis = CharAbilityManager.getBestDefault(nodeChar, nodeAbility, sDefaults);
	if nBestDefault > 0 then
		return { basis = sBasis or "", level = nBestDefault + nLevelAdj, relativelevel = CharAbilityManager.makeRelativeLevelString("Def", nLevelAdj) };
	end
	return { basis = "", level = nLevelAdj, relativelevel = "" };
end

function reconcileSkill(nodeSkill)
	local tInfo = CharAbilityManager.getLevelInfo(nodeSkill, DB.getValue(nodeSkill, "level_adj", 0));
	setIfChanged(nodeSkill, "relativelevel", "string", tInfo.relativelevel);
	setBasisAndLevel(nodeSkill, tInfo.basis, tInfo.level);
end

function reconcileSpell(nodeSpell)
	local nLevelAdj = DB.getValue(nodeSpell, "level_adj", 0);
	local tInfo = CharAbilityManager.calculateAbilityInfo(DB.getChild(nodeSpell, "...."), DB.getValue(nodeSpell, "type", ""), getTotalPoints(nodeSpell),
			DB.getValue(nodeSpell, "name", ""), "", nLevelAdj);
	setIfChanged(nodeSpell, "level", "number", tInfo and tInfo.level or nLevelAdj);
end

function reconcileOther(nodeOther)
	local nLevel = DB.getValue(nodeOther, "otherlevel", 0);
	local nBestDefault, sBasis = CharAbilityManager.getBestDefault(DB.getChild(nodeOther, "...."), nodeOther, DB.getValue(nodeOther, "defaults", ""));
	if nBestDefault > nLevel then
		setBasisAndLevel(nodeOther, sBasis or "", nBestDefault);
	else
		setBasisAndLevel(nodeOther, "", nLevel);
	end
end

function reconcileDependentAbilities(nodeChanged)
	local sChangedName = DB.getValue(nodeChanged, "name", "");
	if #sChangedName < MIN_ABILITY_NAME_LENGTH then
		return;
	end

	if _tChangedNames then
		_tChangedNames[sChangedName] = true;
	else
		updateDefaults(DB.getChild(nodeChanged, "..."), nodeChanged, { [sChangedName] = true });
	end
end

local function dependsOnAttribute(nodeAbility, sBasis)
	local tType = CharAbilityManager.getBasisAndDiffFromType(DB.getValue(nodeAbility, "type", ""));
	if tType and (tType.basis == sBasis) then
		return true;
	end
	for _,sName in ipairs(CharAbilityManager.parseAbilityDefaultNames(DB.getValue(nodeAbility, "defaults", ""))) do
		if _tBasisNames[sName:lower()] == sBasis then
			return true;
		end
	end
	return false;
end

function reconcileAbilitiesBasedOn(nodeActor, sBasis)
	if not ActorManager.isPC(nodeActor) then
		return;
	end

	_tChangedNames = {};
	for _,sList in ipairs({ "skilllist", "spelllist", "powerlist" }) do
		for _,nodeAbility in ipairs(DB.getChildList(nodeActor, "abilities." .. sList)) do
			if dependsOnAttribute(nodeAbility, sBasis) then
				CharAbilityManager.reconcileAbility(nodeAbility);
			end
		end
	end
	for _,nodeOther in ipairs(DB.getChildList(nodeActor, "abilities.otherlist")) do
		CharAbilityManager.reconcileOther(nodeOther);
	end
	local tNames = _tChangedNames;
	_tChangedNames = nil;
	if next(tNames) then
		updateDefaults(DB.getChild(nodeActor, "abilities"), nil, tNames);
	end
end

--
-- Names and defaults
--

function splitAbilityModifier(sExpression)
	local sTrimmed = StringManager.trim(sExpression or "");
	-- The sign is one character, which can take several bytes. The book prints a period or an asterisk after some numbers
	local sName, sSign, sNumber = sTrimmed:match("^(.-)%s*([^\128-\191][\128-\191]*)%s*(%d+)[%.%*]*$");
	sSign = StringManagerGURPS4e.normalizeMinus(sSign or "");
	if (sSign == "+" or sSign == "-") and (sName ~= "") then
		return sName, tonumber(sSign .. sNumber);
	end
	return sTrimmed, nil;
end

-- Splits a name such as SKILL: Shield
function splitAbilityKind(sReference)
	local sPrefix, sName = sReference:match("^%s*(%a+)%s*:%s*(.+)$");
	local sKind = sPrefix and sPrefix:lower();
	if _tAbilityKinds[sKind or ""] then
		return sName, sKind;
	end
	return sReference, nil;
end

function isReferenceTo(sReference, sName)
	return (sReference == sName) or (CharAbilityManager.splitAbilityKind(sReference) == sName);
end

-- A wildcard skill has a ! before any tech level and specialty
local function isWildcard(sName)
	local sBaseName = CharAbilityManager.splitAbilityModifier(sName):gsub("%s*%(.+%)$", ""):gsub("%s*/TL.*$", "");
	return sBaseName:sub(-1) == "!";
end

-- Splits a list written as in the book, such as DX-5, Flail-4, or Axe/Mace-3
function splitDefaults(sDefaults)
	local tDefaults = {};
	for _,sEntry in ipairs(StringManager.split(sDefaults or "", ",", true)) do
		local tAlternatives = StringManager.splitByPattern(" " .. sEntry, "%sor%s", true);
		-- The name of an ability can contain the word too, such as Combat Art or Sport
		if #tAlternatives > 1 then
			table.insert(tDefaults, sEntry);
		end
		for _,sAlternative in ipairs(tAlternatives) do
			table.insert(tDefaults, sAlternative);
		end
	end
	return tDefaults;
end

function parseAbilityDefaultNames(sDefaults)
	local tNames = {};
	for _,sDefault in ipairs(CharAbilityManager.splitDefaults(sDefaults)) do
		table.insert(tNames, (CharAbilityManager.splitAbilityModifier(sDefault)));
	end
	return tNames;
end

local function isTechnique(nodeAbility)
	local tType = CharAbilityManager.getBasisAndDiffFromType(DB.getValue(nodeAbility, "type", ""));
	return (tType ~= nil) and (tType.basis == TECHNIQUE_BASIS);
end

local function getDefaultKinds(nodeAbility)
	return nodeAbility and _tDefaultKinds[DB.getName(DB.getParent(nodeAbility))];
end

-- Follows the defaults that the ability's level builds on
local function isBasedOnAbility(rActor, tStat, nodeToFind)
	local sPathToFind = DB.getPath(nodeToFind);
	local tVisited = {};
	while tStat and tStat.node do
		local sPath = DB.getPath(tStat.node);
		if sPath == sPathToFind then
			return true;
		end
		if tVisited[sPath] or not tStat.basis or (tStat.basis == CharAbilityManager.DEFAULT_BASIS_NAME) then
			return false;
		end
		tVisited[sPath] = true;
		tStat = ActorManagerGURPS4e.getStat(rActor, tStat.basis, getDefaultKinds(tStat.node));
	end
	return false;
end

function getDefaultLevel(tStat, nModifier, bRequiresPoints)
	if tStat.statType == "attribute" then
		return math.min(tStat.level, ATTRIBUTE_DEFAULT_MAX) + nModifier;
	end
	if bRequiresPoints and (getTotalPoints(tStat.node) <= 0) and not isTechnique(tStat.node) then
		return 0;
	end
	return tStat.level + nModifier;
end

-- A new ability has no node yet. The last result is the default as written, with any prefix
local function getBestDefaultStat(vActor, nodeAbility, sDefaults)
	local tNames, tModifiers = {}, {};
	for _,sDefault in ipairs(CharAbilityManager.splitDefaults(sDefaults)) do
		local sDefaultName, nModifier = CharAbilityManager.splitAbilityModifier(sDefault);
		if sDefaultName == "None" then
			return 0, nil;
		end
		table.insert(tNames, sDefaultName);
		table.insert(tModifiers, nModifier or 0);
	end
	if #tNames == 0 then
		return 0, nil;
	end

	local rActor = ActorManager.resolveActor(vActor);
	local bRequiresPoints = ActorManager.isPC(rActor);
	local tStats = ActorManagerGURPS4e.getStats(rActor, tNames, getDefaultKinds(nodeAbility));
	local nBest, tBest, sBest = 0, nil, nil;
	for i,sDefaultName in ipairs(tNames) do
		local tStat = tStats[sDefaultName];
		local nLevel = tStat and CharAbilityManager.getDefaultLevel(tStat, tModifiers[i], bRequiresPoints) or 0;
		if (nLevel > nBest) and not (nodeAbility and isBasedOnAbility(rActor, tStat, nodeAbility)) then
			nBest, tBest, sBest = nLevel, tStat, sDefaultName;
		end
	end
	return nBest, tBest, sBest;
end

function getBestDefault(nodeChar, nodeAbility, sDefaults)
	local nBest, tBest, sBest = getBestDefaultStat(nodeChar, nodeAbility, sDefaults);
	local sBasis = tBest and (tBest.statType ~= "attribute") and sBest or nil;
	return nBest, sBasis;
end

function getStatAttribute(tStat)
	local tVisited = {};
	while tStat do
		if tStat.statType == "attribute" then
			return _tBasisNames[tStat.name];
		end
		local sPath = DB.getPath(tStat.node);
		if tVisited[sPath] then
			return nil;
		end
		tVisited[sPath] = true;
		local tType = CharAbilityManager.getBasisAndDiffFromType(DB.getValue(tStat.node, "type", ""));
		if not tType or (tType.basis ~= TECHNIQUE_BASIS) then
			return tType and tType.basis;
		end
		tStat = select(2, getBestDefaultStat(DB.getChild(tStat.node, "...."), tStat.node, DB.getValue(tStat.node, "defaults", "")));
	end
	return nil;
end

function getAbilityAttribute(nodeAbility)
	return CharAbilityManager.getStatAttribute({ node = nodeAbility });
end

-- The level above the controlling attribute (B171). A technique's own text gives the level above its default
function getRelativeLevel(nodeAbility)
	local sAttribute = CharAbilityManager.getAbilityAttribute(nodeAbility);
	local tAttribute = sAttribute and ActorManagerGURPS4e.getStat(DB.getChild(nodeAbility, "...."), sAttribute);
	return tAttribute and (DB.getValue(nodeAbility, "level", 0) - tAttribute.level) or 0;
end

--
-- Types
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

function normalizeType(sType)
	local sBasis, sDifficulty = parseType(sType);
	if not sBasis then
		return nil;
	end
	return sDifficulty and (sBasis .. "/" .. sDifficulty) or "";
end

--
-- Levels from points (B170) and defaults (B173)
--

local function calculatePointsNeededForAbilityLevel(nStatLevel, sDifficulty, nDesiredLevel)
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
	return sBasis .. ((nRelative >= 0) and "+" or "") .. nRelative;
end

local function getTechniqueLevel(sDifficulty, nPoints, nDefault, nLevelAdj)
	local nLevel = nLevelAdj + nDefault;
	if (sDifficulty == "A") and (nPoints > 0) then
		nLevel = nLevel + nPoints;
	elseif (sDifficulty == "H") and (nPoints >= 2) then
		nLevel = nLevel + nPoints - 1;
	end
	return nLevel, CharAbilityManager.makeRelativeLevelString("Def", nLevel - nDefault);
end

local function getWildcardLevel(sBasis, nStat, nPoints, nLevelAdj)
	local nLevel = nLevelAdj;
	if nPoints >= 6 then
		nLevel = nLevel + nStat + math.floor(nPoints / 12) - 2;
	elseif nPoints >= 3 then
		nLevel = nLevel + nStat - 3;
	end
	return nLevel, CharAbilityManager.makeRelativeLevelString(sBasis, nLevel - nStat);
end

-- Also returns whether the level builds on a default
local function getSkillLevel(tType, nStat, nPoints, nDefault, nLevelAdj)
	if nPoints <= 0 then
		local nLevel = nLevelAdj + math.max(0, nDefault);
		return nLevel, CharAbilityManager.makeRelativeLevelString("Def", nLevel - nStat), nDefault > 0;
	end

	local nDefaultPoints = 0;
	if nDefault > 0 then
		nDefaultPoints = calculatePointsNeededForAbilityLevel(nStat, tType.difficulty, nDefault);
	end
	nPoints = nPoints + nDefaultPoints;

	local nLevel = nLevelAdj + nStat;
	if nPoints >= 2 then
		nLevel = nLevel + math.floor(nPoints / 4) - 2;
	else
		nLevel = nLevel - 3;
	end
	if tType.difficulty == "E" then
		nLevel = nLevel + 3;
	elseif tType.difficulty == "A" then
		nLevel = nLevel + 2;
	elseif tType.difficulty == "H" then
		nLevel = nLevel + 1;
	end

	local sRelativeTo = (nDefault == nLevel) and "Def" or tType.basis;
	return nLevel, CharAbilityManager.makeRelativeLevelString(sRelativeTo, nLevel - nStat), nDefaultPoints > 0;
end

function calculateAbilityInfo(nodeChar, sType, nPoints, sName, sDefaults, nLevelAdj, nodeAbility)
	local tType = CharAbilityManager.getBasisAndDiffFromType(sType);
	if not tType or (sName == "") then
		return nil;
	end

	local rActor = ActorManager.resolveActor(nodeChar);
	local nDefault, sDefaultBasis = CharAbilityManager.getBestDefault(rActor, nodeAbility, sDefaults);
	local nLevel, sRelative, bUsesDefault = nLevelAdj, "", false;
	if tType.basis == TECHNIQUE_BASIS then
		if nDefault > 0 then
			nLevel, sRelative = getTechniqueLevel(tType.difficulty, nPoints, nDefault, nLevelAdj);
			bUsesDefault = true;
		end
	else
		local tBaseStat = ActorManagerGURPS4e.getStat(rActor, tType.basis);
		if tBaseStat and not isWildcard(sName) then
			nLevel, sRelative, bUsesDefault = getSkillLevel(tType, tBaseStat.level, nPoints, nDefault, nLevelAdj);
		elseif tBaseStat and (tBaseStat.statType == "attribute") then
			nLevel, sRelative = getWildcardLevel(tType.basis, tBaseStat.level, nPoints, nLevelAdj);
		end
	end
	local sBasis = bUsesDefault and sDefaultBasis or CharAbilityManager.DEFAULT_BASIS_NAME;
	return { basis = sBasis, level = nLevel, relativelevel = sRelative };
end

--
-- Abilities added from library records
--

local function getNewAbilityPoints(sName)
	return isWildcard(sName) and MIN_WILDCARD_POINTS or DEFAULT_NEW_ABILITY_POINTS;
end

local function createAbility(nodeChar, sList, nodeAbility)
	local nodeNew = DB.createChild(DB.createChild(nodeChar, "abilities." .. sList));
	DB.setValue(nodeNew, "name", "string", DB.getValue(nodeAbility, "name", ""));
	DB.setValue(nodeNew, "page", "string", DB.getValue(nodeAbility, "page", ""));
	DB.setValue(nodeNew, "text", "formattedtext", DB.getValue(nodeAbility, "text", ""));
	return nodeNew;
end

local function setNewAbilityLevelData(nodeNew, sType, sDefaults)
	DB.setValue(nodeNew, "type", "string", CharAbilityManager.normalizeType(sType) or "");
	DB.setValue(nodeNew, "points", "number", getNewAbilityPoints(DB.getValue(nodeNew, "name", "")));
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

local function addNPCAbility(nodeChar, nodeAbility, sTypeField, sDefaultField)
	local sName = DB.getValue(nodeAbility, "name", "");
	local sType = sTypeField and DB.getValue(nodeAbility, sTypeField, "") or "";
	local sDefaults = sDefaultField and DB.getValue(nodeAbility, sDefaultField, "") or "";
	local tInfo = CharAbilityManager.calculateAbilityInfo(nodeChar, sType, getNewAbilityPoints(sName), sName, sDefaults, 0);
	local nLevel = tInfo and tInfo.level
			or math.max((CharAbilityManager.getBestDefault(nodeChar, nil, sDefaults)), DB.getValue(nodeAbility, "otherlevel", 0));

	local nodeNew = DB.createChild(DB.createChild(nodeChar, "abilities.abilitieslist"));
	DB.setValue(nodeNew, "name", "string", sName);
	DB.setValue(nodeNew, "level", "number", nLevel);
end

local function getAbilityKind(nodeAbility)
	if LibraryDataGURPS4e.isSkill(nodeAbility) then
		return addSkill, "skilltype", "skilldefault";
	elseif LibraryDataGURPS4e.isSpell(nodeAbility) then
		return addSpell, "spelltype", nil;
	elseif LibraryDataGURPS4e.isPower(nodeAbility) then
		return addPower, "powerskill", "powerdefault";
	elseif LibraryDataGURPS4e.isOther(nodeAbility) then
		return addOther, nil, "otherdefault";
	end
	return nil;
end

function addAbility(nodeChar, nodeAbility)
	if not ActorManager.getCreatureNode(nodeChar) then
		return false;
	end
	local fnAddToPC, sTypeField, sDefaultField = getAbilityKind(nodeAbility);
	if not fnAddToPC then
		return false;
	end

	if ActorManager.isRecordType(nodeChar, "npc") then
		addNPCAbility(nodeChar, nodeAbility, sTypeField, sDefaultField);
		return true;
	elseif ActorManager.isPC(nodeChar) then
		fnAddToPC(nodeChar, nodeAbility);
		return true;
	end
	return false;
end
