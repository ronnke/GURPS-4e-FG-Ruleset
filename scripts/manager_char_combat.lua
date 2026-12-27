--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local _tCombatLists = { "combat.defenseslist", "combat.meleecombatlist", "combat.rangedcombatlist" };
local _tDefenseFields = { "db", "dr", "drtypes", "locations" };
local _tWeaponModeLists = {
	{ sWeapons = "combat.meleecombatlist", sModes = "meleemodelist" },
	{ sWeapons = "combat.rangedcombatlist", sModes = "rangedmodelist" },
};

local _tWeaponSkillAttributes = { "strength", "dexterity", "intelligence", "health", "perception", "will" };
local _tPCAbilityLists = { "skilllist", "spelllist", "powerlist", "otherlist" };
local _tNPCAbilityLists = { "abilitieslist" };

local ROUNDING_TOLERANCE = 0.000001;
local DEFAULT_ATTACK_ATTRIBUTE = "DX";

local _bSettingBasicDamage = false;
local _bBasicDamageChanged = false;

function onTabletopInit()
	if not Session.IsHost then
		return;
	end

	CharInventoryManager.registerFieldUpdateCallback("isidentified", CharCombatManager.onItemIDChanged);
	CharInventoryManager.registerFieldUpdateCallback("carried", CharCombatManager.onCarriedChanged);
	for _,sField in ipairs(_tDefenseFields) do
		CharInventoryManager.registerFieldUpdateCallback(sField, CharCombatManager.onDefenseFieldChanged);
	end

	local tActorAbilityLists = {
		["charsheet.*"] = _tPCAbilityLists,
		["npc.*"] = _tNPCAbilityLists,
		[CombatManager.CT_LIST .. ".*"] = _tNPCAbilityLists,
	};
	for sActors,tAbilityLists in pairs(tActorAbilityLists) do
		for _,sList in ipairs(tAbilityLists) do
			DB.addHandler(sActors .. ".abilities." .. sList .. ".*.level", "onUpdate", CharCombatManager.onWeaponSkillFieldChanged);
			DB.addHandler(sActors .. ".abilities." .. sList .. ".*.name", "onUpdate", CharCombatManager.onWeaponSkillFieldChanged);
			DB.addHandler(sActors .. ".abilities." .. sList, "onChildDeleted", CharCombatManager.onWeaponSkillDeleted);
		end
		for _,sAttribute in ipairs(_tWeaponSkillAttributes) do
			DB.addHandler(sActors .. ".attributes." .. sAttribute, "onUpdate", CharCombatManager.onWeaponAttributeChanged);
		end
		for _,tLists in ipairs(_tWeaponModeLists) do
			local sModes = sActors .. "." .. tLists.sWeapons .. ".*." .. tLists.sModes .. ".*";
			DB.addHandler(sModes .. ".skill", "onUpdate", CharCombatManager.onModeSkillChanged);
			DB.addHandler(sModes .. ".basedamage", "onUpdate", CharCombatManager.onModeBaseDamageChanged);
			DB.addHandler(sModes .. ".range", "onUpdate", CharCombatManager.onModeRangeChanged);
		end
		DB.addHandler(sActors .. ".attributes.thrust", "onUpdate", CharCombatManager.onBasicDamageChanged);
		DB.addHandler(sActors .. ".attributes.swing", "onUpdate", CharCombatManager.onBasicDamageChanged);
	end
end

function getModeActor(nodeMode)
	return nodeMode and DB.getChild(nodeMode, "......");
end

local function forEachWeaponMode(nodeActor, fn)
	if not nodeActor then
		return;
	end
	for _,tLists in ipairs(_tWeaponModeLists) do
		for _,nodeWeapon in ipairs(DB.getChildList(nodeActor, tLists.sWeapons)) do
			for _,nodeMode in ipairs(DB.getChildList(nodeWeapon, tLists.sModes)) do
				fn(nodeMode);
			end
		end
	end
end

--
-- Weapon skill levels
--

function getWeaponSkillLevel(nodeActor, sSkill, tStats)
	if not nodeActor or ((sSkill or "") == "") then
		return nil;
	end
	local nBest, sBest, tBest = nil, nil, nil;
	for _,sAlternative in ipairs(StringManager.split(sSkill, ",", true)) do
		local sName, nMod = CharAbilityManager.splitAbilityModifier(sAlternative);
		local tStat = tStats and tStats[sName];
		if tStat == nil then
			tStat = ActorManagerGURPS4e.getStat(nodeActor, sName);
			if tStats then
				tStats[sName] = tStat or false;
			end
		end
		if tStat and tStat.level then
			local bAttributeDefault = nMod and (tStat.statType == "attribute");
			local nLevel = (bAttributeDefault and math.min(tStat.level, CharAbilityManager.ATTRIBUTE_DEFAULT_MAX) or tStat.level) + (nMod or 0);
			if not nBest or (nLevel > nBest) then
				nBest, sBest, tBest = nLevel, sName, tStat;
			end
		end
	end
	return nBest, sBest, tBest;
end

function getModeAttribute(nodeMode)
	local sSkill = nodeMode and DB.getValue(nodeMode, "skill", "") or "";
	local _, _, tStat = CharCombatManager.getWeaponSkillLevel(CharCombatManager.getModeActor(nodeMode), sSkill);
	return CharAbilityManager.getStatAttribute(tStat) or DEFAULT_ATTACK_ATTRIBUTE;
end

local function modeNamesSkill(sModeSkill, sName)
	if ((sModeSkill or "") == "") or ((sName or "") == "") then
		return false;
	end
	for _,sAlternative in ipairs(StringManager.split(sModeSkill, ",", true)) do
		if CharAbilityManager.splitAbilityModifier(sAlternative) == sName then
			return true;
		end
	end
	return false;
end

local function updateModeLevel(nodeMode, nodeActor, tStats, sChangedSkill)
	local sSkill = DB.getValue(nodeMode, "skill", "");
	if sSkill == "" or (sChangedSkill and not modeNamesSkill(sSkill, sChangedSkill)) then
		return;
	end
	local nLevel = CharCombatManager.getWeaponSkillLevel(nodeActor or CharCombatManager.getModeActor(nodeMode), sSkill, tStats);
	if nLevel then
		CharManager.setValueIfChanged(nodeMode, "level", "number", nLevel);
	end
end

function updateWeaponLevels(nodeActor, sChangedSkill)
	local tStats = {};
	forEachWeaponMode(nodeActor, function(nodeMode)
		updateModeLevel(nodeMode, nodeActor, tStats, sChangedSkill);
	end);
end

function onWeaponSkillFieldChanged(nodeField)
	local nodeActor = DB.getChild(nodeField, ".....");
	if DB.getName(nodeField) == "name" then
		CharCombatManager.updateWeaponLevels(nodeActor);
		return;
	end
	CharCombatManager.updateWeaponLevels(nodeActor, DB.getValue(DB.getParent(nodeField), "name", ""));
end

function onWeaponSkillDeleted(nodeList)
	CharCombatManager.updateWeaponLevels(DB.getChild(nodeList, "..."));
end

function onWeaponAttributeChanged(nodeField)
	local nodeActor = DB.getChild(nodeField, "...");
	local sAttribute = EffectQueryManagerGURPS4e.getAttributeTag(DB.getName(nodeField));
	local tStats = {};
	forEachWeaponMode(nodeActor, function(nodeMode)
		for _,sAlternative in ipairs(StringManager.split(DB.getValue(nodeMode, "skill", ""), ",", true)) do
			local sName = CharAbilityManager.splitAbilityModifier(sAlternative);
			if EffectQueryManagerGURPS4e.getAttributeTag(sName) == sAttribute then
				updateModeLevel(nodeMode, nodeActor, tStats);
				break;
			end
		end
	end);
	if DB.getName(nodeField) == "strength" then
		CharCombatManager.updateWeaponRanges(nodeActor);
	end
end

function onModeSkillChanged(nodeField)
	updateModeLevel(DB.getParent(nodeField));
end

--
-- Weapon damage
--

local function getModeName(sDamage)
	local sBase = DamageManager.getDamageBase(sDamage);
	if sBase == "thr" then
		return "Thrust";
	elseif sBase == "sw" then
		return "Swing";
	end
	return "";
end

local function getActorBasicDamage(nodeActor, nWeaponST)
	if (nWeaponST or 0) > 0 then
		return DamageManager.getThrust(nWeaponST), DamageManager.getSwing(nWeaponST);
	end
	local sThrust = StringManagerGURPS4e.normalizeMinus(DB.getValue(nodeActor, "attributes.thrust", ""));
	local sSwing = StringManagerGURPS4e.normalizeMinus(DB.getValue(nodeActor, "attributes.swing", ""));
	local nST = DB.getValue(nodeActor, "attributes.strength", 0);
	if nST > 0 then
		if sThrust == "" then
			sThrust = DamageManager.getThrust(nST);
		end
		if sSwing == "" then
			sSwing = DamageManager.getSwing(nST);
		end
	end
	return sThrust, sSwing;
end

function resolveActorDamage(nodeActor, sDamage, nWeaponST)
	sDamage = sDamage or "";
	local sLowerDamage = sDamage:lower();
	if not nodeActor or (not sLowerDamage:find("thr", 1, true) and not sLowerDamage:find("sw", 1, true)) then
		return sDamage;
	end
	local tParts = DamageManager.splitDamageParts(StringManagerGURPS4e.normalizeMinus(sDamage));
	local sThrust, sSwing;
	for k,sPart in ipairs(tParts) do
		if DamageManager.getDamageBase(sPart) then
			if not sThrust then
				sThrust, sSwing = getActorBasicDamage(nodeActor, nWeaponST);
			end
			tParts[k] = DamageManager.resolveBasicDamage(sPart, sThrust, sSwing);
		end
	end
	return sThrust and table.concat(tParts, ", ") or sDamage;
end

local function updateModeDamage(nodeMode, nodeActor)
	nodeActor = nodeActor or CharCombatManager.getModeActor(nodeMode);
	local sBase = DB.getValue(nodeMode, "basedamage", "");
	local bLegacy = (sBase == "");
	if bLegacy then
		sBase = DB.getValue(nodeMode, "damage", "");
	end
	local sDamage = CharCombatManager.resolveActorDamage(nodeActor, sBase, CharCombatManager.getModeWeaponST(nodeMode));
	if bLegacy then
		if sDamage == sBase then
			return;
		end
		DB.setValue(nodeMode, "basedamage", "string", sBase);
	end
	CharManager.setValueIfChanged(nodeMode, "damage", "string", sDamage);
end

local function updateWeaponDamage(nodeActor)
	forEachWeaponMode(nodeActor, function(nodeMode) updateModeDamage(nodeMode, nodeActor); end);
end

function onModeBaseDamageChanged(nodeField)
	updateModeDamage(DB.getParent(nodeField));
end

function onBasicDamageChanged(nodeField)
	if _bSettingBasicDamage then
		_bBasicDamageChanged = true;
		return;
	end
	updateWeaponDamage(DB.getChild(nodeField, "..."));
end

function setBasicDamage(nodeActor, sThrust, sSwing)
	_bSettingBasicDamage = true;
	_bBasicDamageChanged = false;
	CharManager.setValueIfChanged(nodeActor, "attributes.thrust", "string", sThrust);
	CharManager.setValueIfChanged(nodeActor, "attributes.swing", "string", sSwing);
	_bSettingBasicDamage = false;
	if _bBasicDamageChanged then
		_bBasicDamageChanged = false;
		updateWeaponDamage(nodeActor);
	end
end

--
-- Weapon ranges
--

local function getRangePartForST(nST, sPart)
	local s = StringManagerGURPS4e.normalizeMinus(sPart:lower()):gsub("%s+", "");
	if s == "st" then
		return nST, true;
	end
	local nMultiplier = tonumber(s:match("^[x%*]([%d%.]+)$") or s:match("^st[x%*]([%d%.]+)$"));
	if nMultiplier then
		return math.floor(nST * nMultiplier + ROUNDING_TOLERANCE), nMultiplier ~= 0;
	end
	local sSign, sNumber = s:match("^st([%+%-])(%d+)$");
	if sSign then
		return (sSign == "+") and (nST + tonumber(sNumber)) or (nST - tonumber(sNumber)), true;
	end
	return sPart, false;
end

function getRangeForST(nST, sRange)
	nST = tonumber(nST) or 0;
	local tParts = {};
	for _,sPart in ipairs(StringManager.split(tostring(sRange or ""), "/", true)) do
		local vRange = getRangePartForST(nST, sPart);
		table.insert(tParts, tostring(vRange));
	end
	return table.concat(tParts, "/");
end

local function isSTRange(sRange)
	for _,sPart in ipairs(StringManager.split(tostring(sRange or ""), "/", true)) do
		local _, bScales = getRangePartForST(1, sPart);
		if bScales then
			return true;
		end
	end
	return false;
end

function getModeWeaponST(nodeMode)
	local nodeModes = nodeMode and DB.getParent(nodeMode);
	if not nodeModes or DB.getName(nodeModes) ~= "rangedmodelist" then
		return nil;
	end
	local nST = DB.getValue(nodeMode, "rangest", 0);
	if nST > 0 then
		return nST;
	end
	local nodeEntry = DB.getChild(nodeMode, "...");
	local _, sRecord = DB.getValue(nodeEntry, "shortcut", "", "");
	if (sRecord or "") == "" then
		return nil;
	end
	local sItem = sRecord:match("^%.+inventorylist%.([^%.]+)$");
	local nodeItem = sItem and DB.getChild(CharCombatManager.getModeActor(nodeMode), "inventorylist." .. sItem) or DB.findNode(sRecord);
	nST = nodeItem and StringManagerGURPS4e.toNumber(DB.getValue(nodeItem, "weaponst", ""), 0) or 0;
	return (nST > 0) and nST or nil;
end

local function getModeRange(nodeMode, nodeActor)
	local sBase = DB.getValue(nodeMode, "baserange", "");
	if (sBase == "") or not isSTRange(sBase) then
		return nil;
	end
	local nST = CharCombatManager.getModeWeaponST(nodeMode) or DB.getValue(nodeActor, "attributes.strength", 0);
	return CharCombatManager.getRangeForST(nST, sBase);
end

local function updateModeRange(nodeMode, nodeActor)
	local sRange = getModeRange(nodeMode, nodeActor);
	if sRange then
		CharManager.setValueIfChanged(nodeMode, "range", "string", sRange);
	end
end

function onModeRangeChanged(nodeField)
	local nodeMode = DB.getParent(nodeField);
	local sRange = getModeRange(nodeMode, CharCombatManager.getModeActor(nodeMode));
	if sRange and (DB.getValue(nodeField, "", "") ~= sRange) then
		DB.setValue(nodeMode, "baserange", "string", "");
	end
end

function updateWeaponRanges(nodeActor)
	forEachWeaponMode(nodeActor, function(nodeMode) updateModeRange(nodeMode, nodeActor); end);
end

--
-- Combat entries linked to inventory items
--

function addItem(nodeActor, nodeItem, bPC)
	if not nodeActor or not nodeItem then
		return false;
	end

	local bAdded = false;
	if LibraryDataGURPS4e.isDefense(nodeItem) then
		bAdded = CharCombatManager.addDefenseEntry(nodeActor, nodeItem, bPC) or bAdded;
	end
	if LibraryDataGURPS4e.isMeleeWeapon(nodeItem) then
		bAdded = CharCombatManager.addMeleeEntry(nodeActor, nodeItem, bPC) or bAdded;
	end
	if LibraryDataGURPS4e.isRangedWeapon(nodeItem) then
		bAdded = CharCombatManager.addRangedEntry(nodeActor, nodeItem, bPC) or bAdded;
	end
	return bAdded;
end

function isLinkedToItem(sRecord, nodeItem)
	if ((sRecord or "") == "") or not nodeItem then
		return false;
	end
	local sName = DB.getName(nodeItem);
	return sRecord == DB.getPath(nodeItem)
		or sRecord == (".....inventorylist." .. sName)
		or sRecord == ("....inventorylist." .. sName);
end

function getLinkedItem(nodeActor, nodeEntry)
	local _, sRecord = DB.getValue(nodeEntry, "shortcut", "", "");
	local sItem = (sRecord or ""):match("inventorylist%.([^%.]+)$");
	if sItem then
		local nodeItem = DB.getChild(nodeActor, "inventorylist." .. sItem);
		if CharCombatManager.isLinkedToItem(sRecord, nodeItem) then
			return nodeItem;
		end
	end
end

local function isEquipped(nodeItem)
	return DB.getValue(nodeItem, "carried", 0) == 2;
end

function isEntryVisible(nodeActor, nodeEntry)
	local nodeItem = CharCombatManager.getLinkedItem(nodeActor, nodeEntry);
	if nodeItem then
		return isEquipped(nodeItem);
	end
	return ActorManager.isPC(nodeActor) or DB.getValue(nodeEntry, "isHidden", 0) == 0;
end

local function isDefenseEntry(nodeEntry)
	return DB.getName(DB.getParent(nodeEntry)) == "defenseslist";
end

local function copyDefenseField(nodeEntry, nodeItem, sField)
	local sValue = DB.getValue(nodeItem, sField, "");
	if sField == "db" then
		CharManager.setValueIfChanged(nodeEntry, sField, "number", StringManagerGURPS4e.toNumber(sValue, 0));
	else
		CharManager.setValueIfChanged(nodeEntry, sField, "string", sValue);
	end
end

local function setInventoryLink(nodeEntry, nodeItem, bManual)
	if bManual then
		DB.setValue(nodeEntry, "manualinventorylink", "number", 1);
	end
	DB.setValue(nodeEntry, "isHidden", "number", isEquipped(nodeItem) and 0 or 1);
	DB.setValue(nodeEntry, "shortcut", "windowreference", "item", ".....inventorylist." .. DB.getName(nodeItem));
end

local function clearInventoryLink(nodeEntry)
	DB.setValue(nodeEntry, "isHidden", "number", 0);
	DB.deleteChild(nodeEntry, "manualinventorylink");
	DB.setValue(nodeEntry, "shortcut", "windowreference", "", "");
	if isDefenseEntry(nodeEntry) then
		CharManager.setValueIfChanged(nodeEntry, "drtypes", "string", "");
	end
end

local function getEditableCharacter(nodeEntry)
	if not nodeEntry or DB.isReadOnly(nodeEntry) then
		return;
	end
	local nodeChar = DB.getChild(nodeEntry, "....");
	if nodeChar and not WindowManager.getReadOnlyState(nodeChar) then
		return nodeChar;
	end
end

function onInventoryLinkSelected(_, tContext, tLinks)
	local nodeEntry = DB.findNode(tContext.sEntry);
	local nodeChar = nodeEntry == tContext.nodeEntry and getEditableCharacter(nodeEntry);
	if not nodeChar then
		return;
	end
	local _, sRecord = DB.getValue(nodeEntry, "shortcut", "", "");
	if sRecord ~= tContext.sRecord then
		return;
	end
	local sPath = tLinks and tLinks[1] and tLinks[1].linkrecord;
	local nodeItem = sPath and tContext.tItems[sPath];
	if not nodeItem or DB.findNode(sPath) ~= nodeItem or DB.getParent(nodeItem) ~= DB.getChild(nodeChar, "inventorylist") then
		return;
	end
	if CharCombatManager.isLinkedToItem(sRecord, nodeItem) then
		return;
	end
	setInventoryLink(nodeEntry, nodeItem, true);
	if isDefenseEntry(nodeEntry) then
		copyDefenseField(nodeEntry, nodeItem, "drtypes");
	end
end

function unlinkInventoryItem(nodeEntry)
	local nodeChar = getEditableCharacter(nodeEntry);
	if nodeChar and CharCombatManager.getLinkedItem(nodeChar, nodeEntry) then
		clearInventoryLink(nodeEntry);
	end
end

local function forEachLinkedEntry(nodeItem, fn)
	local nodeChar = DB.getChild(nodeItem, "...");
	for _,sList in ipairs(_tCombatLists) do
		for _,nodeEntry in ipairs(DB.getChildList(nodeChar, sList)) do
			local _, sRecord = DB.getValue(nodeEntry, "shortcut", "", "");
			if CharCombatManager.isLinkedToItem(sRecord, nodeItem) then
				fn(nodeEntry);
			end
		end
	end
end

function removeItem(nodeItem)
	if not nodeItem then
		return false;
	end

	local tLinked = {};
	forEachLinkedEntry(nodeItem, function(nodeEntry) table.insert(tLinked, nodeEntry); end);
	for _,nodeEntry in ipairs(tLinked) do
		if DB.getValue(nodeEntry, "manualinventorylink", 0) == 1 then
			clearInventoryLink(nodeEntry);
		else
			DB.deleteNode(nodeEntry);
		end
	end
	return (#tLinked > 0);
end

function getItemDisplayName(nodeItem)
	if RecordDataManager.getIDState("item", nodeItem, true) then
		return DB.getValue(nodeItem, "name", "");
	end
	local sName = DB.getValue(nodeItem, "nonid_name", "");
	if sName == "" then
		sName = Interface.getString("item_unidentified");
	end
	return "** " .. sName .. " **";
end

local function itemIDChange(nodeCombatItem, nodeItem)
	if not nodeItem then
		local _, sRecord = DB.getValue(nodeCombatItem, "shortcut", "", "");
		nodeItem = (sRecord ~= "") and DB.findNode(sRecord);
		if not nodeItem then
			return;
		end
	end
	DB.setValue(nodeCombatItem, "name", "string", CharCombatManager.getItemDisplayName(nodeItem));
end

function onItemIDChanged(nodeItem)
	forEachLinkedEntry(nodeItem, function(nodeEntry)
		if DB.getValue(nodeEntry, "manualinventorylink", 0) == 0 then
			itemIDChange(nodeEntry, nodeItem);
		end
	end);
end

function onCarriedChanged(nodeItem)
	local nHidden = isEquipped(nodeItem) and 0 or 1;
	forEachLinkedEntry(nodeItem, function(nodeEntry)
		CharManager.setValueIfChanged(nodeEntry, "isHidden", "number", nHidden);
	end);
end

function onDefenseFieldChanged(nodeItem, sField)
	forEachLinkedEntry(nodeItem, function(nodeEntry)
		if isDefenseEntry(nodeEntry) then
			copyDefenseField(nodeEntry, nodeItem, sField);
		end
	end);
end

--
-- Combat entries built from items
--

local function createEntry(nodeActor, nodeItem, sList, bPC)
	if not nodeActor or not nodeItem then
		return nil;
	end
	local nodeEntry = DB.createChild(DB.createChild(nodeActor, sList));
	if not nodeEntry then
		return nil;
	end
	if bPC then
		local nItemID = RecordDataManager.getIDState("item", nodeItem, true) and 1 or 0;
		DB.setValue(nodeEntry, "isidentified", "number", nItemID);
		setInventoryLink(nodeEntry, nodeItem, false);
		DB.setValue(nodeEntry, "name", "string", CharCombatManager.getItemDisplayName(nodeItem));
	else
		DB.setValue(nodeEntry, "name", "string", DB.getValue(nodeItem, "name", ""));
	end
	DB.setValue(nodeEntry, "text", "formattedtext", DB.getValue(nodeItem, "notes", ""));
	return nodeEntry;
end

local function getModesST(sItemST, nFirst, nLast)
	local tValues = StringManager.splitByPattern(sItemST, "|", false, true);
	local tModesST = {};
	local sPrevious = "";
	for i = math.max(1, nFirst), nLast do
		local s = tValues[i];
		if s and (tonumber(s) ~= tonumber(sPrevious)) then
			table.insert(tModesST, s);
			sPrevious = s;
		end
	end
	return table.concat(tModesST, "|");
end

local function getItemModeLevel(nodeItemMode)
	return StringManagerGURPS4e.toNumber(DB.getValue(nodeItemMode, "level", nil) or DB.getValue(nodeItemMode, "Level", nil), 0);
end

local function getItemModeSkill(nodeItemMode, tItemSkill, sItemSkill, nMode)
	local sSkill = DB.getValue(nodeItemMode, "skill", "");
	if sSkill == "" then
		sSkill = StringManager.trim(tItemSkill[nMode] or sItemSkill);
	end
	return sSkill;
end

local function getNamedModes(tItemModes)
	local tNamed = {};
	for _,nodeItemMode in ipairs(tItemModes) do
		if DB.getValue(nodeItemMode, "modename", "") ~= "" then
			table.insert(tNamed, nodeItemMode);
		end
	end
	return tNamed;
end

function addDefenseEntry(nodeActor, nodeItem, bPC)
	local nodeEntry = createEntry(nodeActor, nodeItem, "combat.defenseslist", bPC);
	if not nodeEntry then
		return false;
	end
	for _,sField in ipairs(_tDefenseFields) do
		copyDefenseField(nodeEntry, nodeItem, sField);
	end
	return true;
end

function addMeleeEntry(nodeActor, nodeItem, bPC)
	local nodeEntry = createEntry(nodeActor, nodeItem, "combat.meleecombatlist", bPC);
	if not nodeEntry then
		return false;
	end
	DB.setValue(nodeEntry, "st", "string", DB.getValue(nodeItem, "st", ""));
	DB.setValue(nodeEntry, "weight", "string", tostring(DB.getValue(nodeItem, "weight", "")));
	DB.setValue(nodeEntry, "cost", "string", DB.getValue(nodeItem, "cost", ""));
	DB.setValue(nodeEntry, "tl", "string", DB.getValue(nodeItem, "tl", ""));

	local nodeModeList = DB.createChild(nodeEntry, "meleemodelist");
	local sItemSkill = DB.getValue(nodeItem, "skill", "");
	local tItemSkill = StringManager.split(sItemSkill, "|");

	local function addMode(sName, sDamage, sReach, sParry, nLevel, sSkill)
		local nodeMode = DB.createChild(nodeModeList);
		DB.setValue(nodeMode, "name", "string", (sName ~= "") and sName or getModeName(sDamage));
		DB.setValue(nodeMode, "skill", "string", sSkill);
		DB.setValue(nodeMode, "level", "number", nLevel);
		DB.setValue(nodeMode, "basedamage", "string", sDamage);
		DB.setValue(nodeMode, "damage", "string", sDamage);
		updateModeDamage(nodeMode, nodeActor);
		DB.setValue(nodeMode, "reach", "string", sReach);
		DB.setValue(nodeMode, "parry", "string", StringManager.trim(sParry));
		updateModeLevel(nodeMode, nodeActor);
	end

	local tItemModes = DB.getChildList(nodeItem, "meleemodelist");
	if #tItemModes == 0 then
		local sReach = DB.getValue(nodeItem, "reach", "");
		local sParry = DB.getValue(nodeItem, "parry", "");
		local tReach = StringManager.split(sReach, "|");
		local tParry = StringManager.split(sParry, "|");
		for i,sDamage in ipairs(StringManager.split(DB.getValue(nodeItem, "damage", ""), "|")) do
			addMode("", StringManager.trim(sDamage), StringManager.trim(tReach[i] or sReach), tParry[i] or sParry, 0,
					StringManager.trim(tItemSkill[i] or sItemSkill));
		end
	else
		local tNamedModes = getNamedModes(tItemModes);
		for i,nodeItemMode in ipairs(tNamedModes) do
			addMode(DB.getValue(nodeItemMode, "modename", ""), DB.getValue(nodeItemMode, "damage", ""), DB.getValue(nodeItemMode, "reach", ""),
					DB.getValue(nodeItemMode, "parry", ""), getItemModeLevel(nodeItemMode), getItemModeSkill(nodeItemMode, tItemSkill, sItemSkill, i));
		end
		DB.setValue(nodeEntry, "st", "string", getModesST(DB.getValue(nodeItem, "st", ""), 1, #tNamedModes));
	end
	return true;
end

-- An item without a mode list holds the values of all its modes in each field, separated by |
local function getFieldRangedModes(nodeItem)
	local tFields = {};
	for _,sField in ipairs({ "damage", "acc", "range", "rof", "shots", "rcl", "skill" }) do
		local sValue = DB.getValue(nodeItem, sField, "");
		tFields[sField] = { sAll = sValue, tParts = StringManager.split(sValue, "|") };
	end
	local function getPart(sField, i)
		return StringManager.trim(tFields[sField].tParts[i] or tFields[sField].sAll);
	end

	local tModes = {};
	for i in ipairs(tFields.damage.tParts) do
		local sDamage = getPart("damage", i);
		table.insert(tModes, {
			sName = getModeName(sDamage),
			sSkill = getPart("skill", i),
			nLevel = 0,
			sDamage = sDamage,
			sAcc = getPart("acc", i),
			sRange = getPart("range", i),
			sRoF = getPart("rof", i),
			sShots = getPart("shots", i),
			sRcl = getPart("rcl", i),
		});
	end
	return tModes;
end

local function getNamedRangedModes(nodeItem, tNamedModes)
	local sItemSkill = DB.getValue(nodeItem, "skill", "");
	local tItemSkill = StringManager.split(sItemSkill, "|");
	local tModes = {};
	for i,nodeItemMode in ipairs(tNamedModes) do
		table.insert(tModes, {
			sName = DB.getValue(nodeItemMode, "modename", ""),
			sSkill = getItemModeSkill(nodeItemMode, tItemSkill, sItemSkill, i),
			nLevel = getItemModeLevel(nodeItemMode),
			sDamage = DB.getValue(nodeItemMode, "damage", ""),
			sAcc = tostring(DB.getValue(nodeItemMode, "acc", "0")),
			sRange = DB.getValue(nodeItemMode, "range", ""),
			sRoF = DB.getValue(nodeItemMode, "rof", ""),
			sShots = DB.getValue(nodeItemMode, "shots", ""),
			sRcl = DB.getValue(nodeItemMode, "rcl", ""),
		});
	end
	return tModes;
end

-- Returns the bonus from an Acc such as 5+2
local function addRangedMode(nodeActor, nodeModeList, nWeaponST, tMode)
	local sBaseAcc, sBonusAcc = tMode.sAcc:match("^([^%+]*)%+([^%+]*)");
	local nRangeST = (nWeaponST > 0) and nWeaponST or DB.getValue(nodeActor, "attributes.strength", 0);
	local nodeMode = DB.createChild(nodeModeList);
	DB.setValue(nodeMode, "name", "string", tMode.sName);
	DB.setValue(nodeMode, "skill", "string", tMode.sSkill);
	DB.setValue(nodeMode, "level", "number", tMode.nLevel);
	if nWeaponST > 0 then
		DB.setValue(nodeMode, "rangest", "number", nWeaponST);
	end
	DB.setValue(nodeMode, "basedamage", "string", tMode.sDamage);
	DB.setValue(nodeMode, "damage", "string", tMode.sDamage);
	updateModeDamage(nodeMode, nodeActor);
	DB.setValue(nodeMode, "acc", "number", StringManagerGURPS4e.toNumber(sBaseAcc or tMode.sAcc, 0));
	DB.setValue(nodeMode, "baserange", "string", tMode.sRange);
	DB.setValue(nodeMode, "range", "string", CharCombatManager.getRangeForST(nRangeST, tMode.sRange));
	DB.setValue(nodeMode, "rof", "string", tMode.sRoF);
	DB.setValue(nodeMode, "shots", "string", tMode.sShots);
	DB.setValue(nodeMode, "rcl", "number", StringManagerGURPS4e.toNumber(tMode.sRcl, 0));
	updateModeLevel(nodeMode, nodeActor);
	return sBonusAcc;
end

function addRangedEntry(nodeActor, nodeItem, bPC)
	local nodeEntry = createEntry(nodeActor, nodeItem, "combat.rangedcombatlist", bPC);
	if not nodeEntry then
		return false;
	end
	DB.setValue(nodeEntry, "st", "string", DB.getValue(nodeItem, "st", ""));
	DB.setValue(nodeEntry, "bulk", "number", StringManagerGURPS4e.toNumber(DB.getValue(nodeItem, "bulk", ""), 0));
	DB.setValue(nodeEntry, "lc", "string", DB.getValue(nodeItem, "lc", ""));
	DB.setValue(nodeEntry, "tl", "string", DB.getValue(nodeItem, "tl", ""));

	local nodeModeList = DB.createChild(nodeEntry, "rangedmodelist");
	local nWeaponST = StringManagerGURPS4e.toNumber(DB.getValue(nodeItem, "weaponst", ""), 0);
	local tItemModes = DB.getChildList(nodeItem, "rangedmodelist");
	local tModes;
	if #tItemModes == 0 then
		tModes = getFieldRangedModes(nodeItem);
	else
		tModes = getNamedRangedModes(nodeItem, getNamedModes(tItemModes));
		local sItemST = DB.getValue(nodeItem, "st", "");
		local nValues = #StringManager.splitByPattern(sItemST, "|", false, true);
		DB.setValue(nodeEntry, "st", "string", getModesST(sItemST, nValues - #tModes + 1, nValues));
	end

	local sBonusAcc;
	for _,tMode in ipairs(tModes) do
		local sModeBonusAcc = addRangedMode(nodeActor, nodeModeList, nWeaponST, tMode);
		sBonusAcc = sBonusAcc or sModeBonusAcc;
	end
	if sBonusAcc then
		local nodeModifier = DB.createChild(DB.createChild(nodeEntry, "modifierlist"));
		DB.setValue(nodeModifier, "name", "string", "Bonus Acc");
		DB.setValue(nodeModifier, "modifier", "number", StringManagerGURPS4e.toNumber(sBonusAcc, 0));
	end
	return true;
end
