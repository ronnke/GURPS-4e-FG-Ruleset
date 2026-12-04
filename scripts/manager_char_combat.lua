--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Combat lists that inventory items add entries to.
local _tCombatLists = { "combat.defenseslist", "combat.meleecombatlist", "combat.rangedcombatlist" };

-- Attributes a weapon mode's skill can name, and the ability lists of PCs and NPCs.
local _tWeaponSkillAttributes = { "strength", "dexterity", "intelligence", "health", "perception", "will" };
local _tPCAbilityLists = { "skilllist", "spelllist", "powerlist", "otherlist" };
local _tNPCAbilityLists = { "abilitieslist" };

function onTabletopInit()
	if Session.IsHost then
		DB.addHandler("charsheet.*.inventorylist.*.isidentified", "onUpdate", CharCombatManager.onItemIDChanged);
		DB.addHandler("charsheet.*.inventorylist.*.carried", "onUpdate", CharCombatManager.onCarriedChanged);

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

			DB.addHandler(sActors .. ".combat.meleecombatlist.*.meleemodelist.*.skill", "onUpdate", CharCombatManager.onModeSkillChanged);
			DB.addHandler(sActors .. ".combat.rangedcombatlist.*.rangedmodelist.*.skill", "onUpdate", CharCombatManager.onModeSkillChanged);

			DB.addHandler(sActors .. ".combat.meleecombatlist.*.meleemodelist.*.basedamage", "onUpdate", CharCombatManager.onModeBaseDamageChanged);
			DB.addHandler(sActors .. ".combat.rangedcombatlist.*.rangedmodelist.*.basedamage", "onUpdate", CharCombatManager.onModeBaseDamageChanged);
			DB.addHandler(sActors .. ".attributes.thrust", "onUpdate", CharCombatManager.onBasicDamageChanged);
			DB.addHandler(sActors .. ".attributes.swing", "onUpdate", CharCombatManager.onBasicDamageChanged);

			DB.addHandler(sActors .. ".attributes.strength", "onUpdate", CharCombatManager.onRangeSTChanged);
		end
	end
end

-- "skill" may list alternatives ("Broadsword, DX-5"); the level is the best. With none, the typed level stays.

-- mode > mode list > weapon > weapon list > combat > actor.
function getModeActor(nodeMode)
	local node = nodeMode;
	for _ = 1, 5 do
		node = node and DB.getParent(node);
		if not node then
			return nil;
		end
	end
	return node;
end

function getWeaponSkillLevel(nodeActor, sSkill)
	if not nodeActor or ((sSkill or "") == "") then
		return nil;
	end
	local nBest = nil;
	for _,sExpr in ipairs(StringManager.split(sSkill, ",", true)) do
		local sName, nMod = CharAbilityManager.splitAbilityModifier(sExpr);
		local stat = ActorManagerGURPS4e.getStat(nodeActor, sName);
		if stat and stat.level then
			local nLevel = stat.level + (nMod or 0);
			if not nBest or (nLevel > nBest) then
				nBest = nLevel;
			end
		end
	end
	return nBest;
end

function updateModeLevel(nodeMode, nodeActor)
	local sSkill = DB.getValue(nodeMode, "skill", "");
	if sSkill == "" then
		return;
	end
	local nLevel = CharCombatManager.getWeaponSkillLevel(nodeActor or CharCombatManager.getModeActor(nodeMode), sSkill);
	if nLevel and (DB.getValue(nodeMode, "level", 0) ~= nLevel) then
		DB.setValue(nodeMode, "level", "number", nLevel);
	end
end

function forEachWeaponMode(nodeActor, fn)
	if not nodeActor then
		return;
	end
	for _,sPair in ipairs({ { "combat.meleecombatlist", "meleemodelist" }, { "combat.rangedcombatlist", "rangedmodelist" } }) do
		for _,nodeWeapon in ipairs(DB.getChildList(nodeActor, sPair[1])) do
			for _,nodeMode in ipairs(DB.getChildList(nodeWeapon, sPair[2])) do
				fn(nodeMode);
			end
		end
	end
end

function updateWeaponLevels(nodeActor)
	CharCombatManager.forEachWeaponMode(nodeActor, function(nodeMode) CharCombatManager.updateModeLevel(nodeMode, nodeActor); end);
end

-- "basedamage" is the damage as listed ("sw+2 cut") and "damage" the dice rolled ("2d+1 cut").

function updateModeDamage(nodeMode, nodeActor)
	local sBase = DB.getValue(nodeMode, "basedamage", "");
	if sBase == "" then
		-- Modes written before base damage existed may hold "sw+2 cut" as their damage.
		local sDamage = DB.getValue(nodeMode, "damage", "");
		if not CharCombatManager.getDamageBase(sDamage) then
			return;
		end
		sBase = sDamage;
		DB.setValue(nodeMode, "basedamage", "string", sBase);
	end
	local sDamage = CharCombatManager.resolveActorDamage(nodeActor or CharCombatManager.getModeActor(nodeMode), sBase);
	if DB.getValue(nodeMode, "damage", "") ~= sDamage then
		DB.setValue(nodeMode, "damage", "string", sDamage);
	end
end

function updateWeaponDamage(nodeActor)
	CharCombatManager.forEachWeaponMode(nodeActor, function(nodeMode) CharCombatManager.updateModeDamage(nodeMode, nodeActor); end);
end

function onModeBaseDamageChanged(nodeField)
	CharCombatManager.updateModeDamage(DB.getParent(nodeField));
end
-- While setBasicDamage writes thrust and swing, the update waits and runs once.
local _bBasicDamageBatch = false;
local _bBasicDamagePending = false;
function onBasicDamageChanged(nodeField)
	if _bBasicDamageBatch then
		_bBasicDamagePending = true;
		return;
	end
	CharCombatManager.updateWeaponDamage(DB.getChild(nodeField, "..."));
end

function setBasicDamage(nodeActor, sThrust, sSwing)
	_bBasicDamageBatch = true;
	_bBasicDamagePending = false;
	CharManager.setValueIfChanged(nodeActor, "attributes.thrust", "string", sThrust);
	CharManager.setValueIfChanged(nodeActor, "attributes.swing", "string", sSwing);
	_bBasicDamageBatch = false;
	if _bBasicDamagePending then
		_bBasicDamagePending = false;
		CharCombatManager.updateWeaponDamage(nodeActor);
	end
end

function modeNamesSkill(sModeSkill, sName)
	if ((sModeSkill or "") == "") or ((sName or "") == "") then
		return false;
	end
	for _,sExpr in ipairs(StringManager.split(sModeSkill, ",", true)) do
		if CharAbilityManager.splitAbilityModifier(sExpr) == sName then
			return true;
		end
	end
	return false;
end

-- A level change only rechecks the modes naming that ability. A rename rechecks every mode.
function onWeaponSkillFieldChanged(nodeField)
	local nodeActor = DB.getChild(nodeField, ".....");
	if DB.getName(nodeField) == "name" then
		CharCombatManager.updateWeaponLevels(nodeActor);
		return;
	end
	local sName = DB.getValue(DB.getParent(nodeField), "name", "");
	CharCombatManager.forEachWeaponMode(nodeActor, function(nodeMode)
		if CharCombatManager.modeNamesSkill(DB.getValue(nodeMode, "skill", ""), sName) then
			CharCombatManager.updateModeLevel(nodeMode, nodeActor);
		end
	end);
end
function onWeaponSkillDeleted(nodeList)
	CharCombatManager.updateWeaponLevels(DB.getChild(nodeList, "..."));
end
function onWeaponAttributeChanged(nodeField)
	CharCombatManager.updateWeaponLevels(DB.getChild(nodeField, "..."));
end
function onModeSkillChanged(nodeField)
	CharCombatManager.updateModeLevel(DB.getParent(nodeField));
end

-- "baserange" is the range as written. An ST-based one uses the wielder's ST, or the weapon's own ("rangest").

function isSTRange(sRange)
	return ManagerGURPS4e.calculateRange(1, sRange) ~= ManagerGURPS4e.calculateRange(2, sRange);
end

function updateModeRange(nodeMode, nodeActor)
	local sBase = DB.getValue(nodeMode, "baserange", "");
	if (sBase == "") or not CharCombatManager.isSTRange(sBase) then
		return;
	end
	local nST = DB.getValue(nodeMode, "rangest", 0);
	if nST <= 0 then
		nST = DB.getValue(nodeActor, "attributes.strength", 0);
	end
	CharManager.setValueIfChanged(nodeMode, "range", "string", ManagerGURPS4e.calculateRange(nST, sBase));
end

function updateWeaponRanges(nodeActor)
	if not nodeActor then
		return;
	end
	for _,nodeWeapon in ipairs(DB.getChildList(nodeActor, "combat.rangedcombatlist")) do
		for _,nodeMode in ipairs(DB.getChildList(nodeWeapon, "rangedmodelist")) do
			CharCombatManager.updateModeRange(nodeMode, nodeActor);
		end
	end
end

function onRangeSTChanged(nodeField)
	CharCombatManager.updateWeaponRanges(DB.getChild(nodeField, "..."));
end

function addItem(nodeItem)
	if not nodeItem then
		return false;
	end

	local nodeChar = DB.getChild(nodeItem, "...");
	local bAdded = false;
	if LibraryDataGURPS4e.isDefense(nodeItem) then
		bAdded = CharCombatManager.addDefenseEntry(nodeChar, nodeItem, true) or bAdded;
	end
	if LibraryDataGURPS4e.isMeleeWeapon(nodeItem) then
		bAdded = CharCombatManager.addMeleeEntry(nodeChar, nodeItem, true) or bAdded;
	end
	if LibraryDataGURPS4e.isRangedWeapon(nodeItem) then
		bAdded = CharCombatManager.addRangedEntry(nodeChar, nodeItem, true) or bAdded;
	end
	return bAdded;
end

-- Links are relative paths (five dots from the shortcut field). Absolute and four-dot paths are also accepted.
function isLinkedToItem(sRecord, nodeItem)
	if not sRecord or sRecord == "" or not nodeItem then
		return false;
	end
	local sName = DB.getName(nodeItem);
	return sRecord == DB.getPath(nodeItem)
		or sRecord == (".....inventorylist." .. sName)
		or sRecord == ("....inventorylist." .. sName);
end

function forEachLinkedEntry(nodeItem, fn)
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

	local tDelete = {};
	CharCombatManager.forEachLinkedEntry(nodeItem, function(nodeEntry) table.insert(tDelete, nodeEntry); end);
	for _,nodeEntry in ipairs(tDelete) do
		DB.deleteNode(nodeEntry);
	end
	return (#tDelete > 0);
end

function onItemIDChanged(nodeField)
	local nodeItem = DB.getParent(nodeField);
	CharCombatManager.forEachLinkedEntry(nodeItem, function(nodeEntry)
		CharCombatManager.itemIDChange(nodeEntry, nodeItem);
	end);
end

-- Only equipped items (carried = 2) show in the combat lists.
function onCarriedChanged(nodeField)
	local nodeItem = DB.getParent(nodeField);
	local nHidden = (DB.getValue(nodeItem, "carried", 0) == 2) and 0 or 1;
	CharCombatManager.forEachLinkedEntry(nodeItem, function(nodeEntry)
		DB.setValue(nodeEntry, "isHidden", "number", nHidden);
	end);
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

function itemIDChange(nodeCombatItem, nodeItem)
	if not nodeItem then
		-- The stored link is usually relative, which DB.findNode cannot resolve: pass the item node.
		local _,sRecord = DB.getValue(nodeCombatItem, "shortcut", "", "");
		if sRecord == "" then
			return;
		end
		nodeItem = DB.findNode(sRecord);
		if not nodeItem then
			return;
		end
	end
	DB.setValue(nodeCombatItem, "name", "string", CharCombatManager.getItemDisplayName(nodeItem));
end

local function toNumber(v, nDefault)
	return tonumber(string.match(tostring(v or ""), "[%+%-]?%d+%.?%d*") or "") or (nDefault or 0);
end

function getDamageBase(sDamage)
	local s = StringManager.trim(sDamage or ""):lower();
	if s:match("^thr") then
		return "thr";
	elseif s:match("^sw") then
		return "sw";
	end
	return nil;
end

function resolveBasicDamage(sDamage, sThrust, sSwing)
	local sBase = CharCombatManager.getDamageBase(sDamage);
	if sBase == "thr" then
		return ManagerGURPS4e.calculateDam(sThrust, sDamage);
	elseif sBase == "sw" then
		return ManagerGURPS4e.calculateDam(sSwing, sDamage);
	end
	return sDamage or "";
end

function getModeName(sDamage)
	local sBase = CharCombatManager.getDamageBase(sDamage);
	if sBase == "thr" then
		return "Thrust";
	elseif sBase == "sw" then
		return "Swing";
	end
	return "";
end


-- vST, when given, is a weapon's own ST. An actor with no ST keeps the thrust and swing on its sheet.
local function getActorBasicDamage(nodeActor, vST)
	local nST = DB.getValue(nodeActor, "attributes.strength", 0);
	local nUseST = toNumber(vST, nST);
	if nUseST <= 0 then
		return DB.getValue(nodeActor, "attributes.thrust", ""), DB.getValue(nodeActor, "attributes.swing", ""), nST;
	end
	return ManagerGURPS4e.getItemThrust(nUseST), ManagerGURPS4e.getItemSwing(nUseST), nUseST;
end

function resolveActorDamage(nodeActor, sDamage)
	if not nodeActor or not (sDamage or ""):lower():match("%f[%a][st][hw]") then
		return sDamage or "";
	end
	local tParts = DamageManagerGURPS4e.splitDamageParts(sDamage);
	local bResolved = false;
	local sThrust, sSwing;
	for k, sPart in ipairs(tParts) do
		if CharCombatManager.getDamageBase(sPart) then
			if not sThrust then
				sThrust, sSwing = getActorBasicDamage(nodeActor);
			end
			tParts[k] = CharCombatManager.resolveBasicDamage(sPart, sThrust, sSwing);
			bResolved = true;
		end
	end
	if not bResolved then
		return sDamage or "";
	end
	return table.concat(tParts, ", ");
end

-- bPC adds the inventory link and identification.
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
		DB.setValue(nodeEntry, "isHidden", "number", 0);
		DB.setValue(nodeEntry, "shortcut", "windowreference", "item", ".....inventorylist." .. DB.getName(nodeItem));
		DB.setValue(nodeEntry, "name", "string", CharCombatManager.getItemDisplayName(nodeItem));
	else
		DB.setValue(nodeEntry, "name", "string", DB.getValue(nodeItem, "name", ""));
	end
	DB.setValue(nodeEntry, "text", "formattedtext", DB.getValue(nodeItem, "notes", ""));
	return nodeEntry;
end

-- Minimum ST of the modes added (values nFirst to nLast of the "|"-separated ST), without repeats.
local function getModesST(sItemST, nFirst, nLast)
	local tValues = ManagerGURPS4e.strsplit("|", sItemST or "");
	local tOut = {};
	local sLast = "";
	for i = math.max(1, nFirst), nLast do
		local s = tValues[i];
		if s and (tonumber(s) ~= tonumber(sLast)) then
			table.insert(tOut, s);
			sLast = s;
		end
	end
	return table.concat(tOut, "|");
end

local function getItemModeLevel(nodeItemMode)
	return toNumber(DB.getValue(nodeItemMode, "level", nil) or DB.getValue(nodeItemMode, "Level", nil), 0);
end

function addDefenseEntry(nodeActor, nodeItem, bPC)
	local nodeEntry = createEntry(nodeActor, nodeItem, "combat.defenseslist", bPC);
	if not nodeEntry then
		return false;
	end
	DB.setValue(nodeEntry, "db", "number", toNumber(DB.getValue(nodeItem, "db", ""), 0));
	DB.setValue(nodeEntry, "dr", "string", DB.getValue(nodeItem, "dr", ""));
	DB.setValue(nodeEntry, "locations", "string", DB.getValue(nodeItem, "locations", ""));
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

	-- The damage as written is the mode's base damage.
	local function addMode(sName, sDamage, sReach, sParry, nLevel, sSkill)
		local nodeMode = DB.createChild(nodeModeList);
		DB.setValue(nodeMode, "name", "string", (sName ~= "") and sName or CharCombatManager.getModeName(sDamage));
		DB.setValue(nodeMode, "skill", "string", sSkill or "");
		DB.setValue(nodeMode, "level", "number", nLevel or 0);
		DB.setValue(nodeMode, "basedamage", "string", sDamage or "");
		DB.setValue(nodeMode, "damage", "string", sDamage or "");
		CharCombatManager.updateModeDamage(nodeMode, nodeActor);
		DB.setValue(nodeMode, "reach", "string", sReach or "");
		DB.setValue(nodeMode, "parry", "string", StringManager.trim(sParry or ""));
		CharCombatManager.updateModeLevel(nodeMode, nodeActor);
	end

	local tModes = DB.getChildList(nodeItem, "meleemodelist");
	if #tModes == 0 then
		-- Simple item: modes are "|"-separated in the damage, reach, parry and skill fields.
		local sDamage = DB.getValue(nodeItem, "damage", "");
		local sReach = DB.getValue(nodeItem, "reach", "");
		local sParry = DB.getValue(nodeItem, "parry", "");
		local tReach = StringManager.split(sReach, "|");
		local tParry = StringManager.split(sParry, "|");
		for i,s in ipairs(StringManager.split(sDamage, "|")) do
			addMode("", StringManager.trim(s), StringManager.trim(tReach[i] or sReach), StringManager.trim(tParry[i] or sParry), 0,
					StringManager.trim(tItemSkill[i] or sItemSkill));
		end
	else
		-- Item with mode records (such as an import): one combat mode per named mode.
		local nCount = 0;
		for _,nodeItemMode in ipairs(tModes) do
			local sModeName = DB.getValue(nodeItemMode, "modename", "");
			if sModeName ~= "" then
				nCount = nCount + 1;
				local sSkill = DB.getValue(nodeItemMode, "skill", "");
				if sSkill == "" then
					sSkill = StringManager.trim(tItemSkill[nCount] or sItemSkill);
				end
				addMode(sModeName, DB.getValue(nodeItemMode, "damage", ""), DB.getValue(nodeItemMode, "reach", ""),
						DB.getValue(nodeItemMode, "parry", ""), getItemModeLevel(nodeItemMode), sSkill);
			end
		end
		DB.setValue(nodeEntry, "st", "string", getModesST(DB.getValue(nodeItem, "st", ""), 1, nCount));
	end
	return true;
end

function addRangedEntry(nodeActor, nodeItem, bPC)
	local nodeEntry = createEntry(nodeActor, nodeItem, "combat.rangedcombatlist", bPC);
	if not nodeEntry then
		return false;
	end
	DB.setValue(nodeEntry, "st", "string", DB.getValue(nodeItem, "st", ""));
	DB.setValue(nodeEntry, "bulk", "number", toNumber(DB.getValue(nodeItem, "bulk", ""), 0));
	DB.setValue(nodeEntry, "lc", "string", DB.getValue(nodeItem, "lc", ""));
	DB.setValue(nodeEntry, "tl", "string", DB.getValue(nodeItem, "tl", ""));

	local nodeModeList = DB.createChild(nodeEntry, "rangedmodelist");
	local sItemSkill = DB.getValue(nodeItem, "skill", "");
	local tItemSkill = StringManager.split(sItemSkill, "|");

	local tModes = DB.getChildList(nodeItem, "rangedmodelist");
	if #tModes == 0 then
		-- Simple item: modes are "|"-separated in each field.
		local _, _, nST = getActorBasicDamage(nodeActor);
		local tFields = {};
		for _,sField in ipairs({ "damage", "acc", "range", "rof", "shots", "rcl", "skill" }) do
			local sValue = DB.getValue(nodeItem, sField, "");
			tFields[sField] = { sAll = sValue, tParts = StringManager.split(sValue, "|") };
		end
		local function getPart(sField, i)
			local t = tFields[sField];
			return StringManager.trim(t.tParts[i] or t.sAll);
		end
		for i,_ in ipairs(tFields.damage.tParts) do
			local sDamage = getPart("damage", i);
			local nodeMode = DB.createChild(nodeModeList);
			DB.setValue(nodeMode, "name", "string", CharCombatManager.getModeName(sDamage));
			DB.setValue(nodeMode, "skill", "string", getPart("skill", i));
			DB.setValue(nodeMode, "level", "number", 0);
			DB.setValue(nodeMode, "basedamage", "string", sDamage);
			DB.setValue(nodeMode, "damage", "string", sDamage);
			CharCombatManager.updateModeDamage(nodeMode, nodeActor);
			DB.setValue(nodeMode, "acc", "number", toNumber(getPart("acc", i), 0));
			DB.setValue(nodeMode, "baserange", "string", getPart("range", i));
			DB.setValue(nodeMode, "range", "string", ManagerGURPS4e.calculateRange(nST, getPart("range", i)));
			DB.setValue(nodeMode, "rof", "string", getPart("rof", i));
			DB.setValue(nodeMode, "shots", "string", getPart("shots", i));
			DB.setValue(nodeMode, "rcl", "number", toNumber(getPart("rcl", i), 0));
			CharCombatManager.updateModeLevel(nodeMode, nodeActor);
		end
	else
		-- Item with mode records: one combat mode per named mode. A weapon's own ST (a bow) resolves thr and sw.
		local sThrust, sSwing, nUseST = getActorBasicDamage(nodeActor, DB.getValue(nodeItem, "weaponst", ""));
		local bOwnST = (nUseST ~= DB.getValue(nodeActor, "attributes.strength", 0));
		local bAccBonusAdded = false;
		local nCount = 0;
		for _,nodeItemMode in ipairs(tModes) do
			local sModeName = DB.getValue(nodeItemMode, "modename", "");
			if sModeName ~= "" then
				nCount = nCount + 1;
				local sResolvedDamage = DB.getValue(nodeItemMode, "damage", "");
				if bOwnST then
					sResolvedDamage = CharCombatManager.resolveBasicDamage(sResolvedDamage, sThrust, sSwing);
				end
				local sSkill = DB.getValue(nodeItemMode, "skill", "");
				if sSkill == "" then
					sSkill = StringManager.trim(tItemSkill[nCount] or sItemSkill);
				end
				-- Accuracy may carry a scope bonus: "2+1" is Acc 2 with +1.
				local tAcc = ManagerGURPS4e.strsplit("%+", DB.getValue(nodeItemMode, "acc", "0"));

				local nodeMode = DB.createChild(nodeModeList);
				DB.setValue(nodeMode, "name", "string", sModeName);
				DB.setValue(nodeMode, "skill", "string", sSkill);
				DB.setValue(nodeMode, "level", "number", getItemModeLevel(nodeItemMode));
				DB.setValue(nodeMode, "basedamage", "string", sResolvedDamage);
				DB.setValue(nodeMode, "damage", "string", sResolvedDamage);
				CharCombatManager.updateModeDamage(nodeMode, nodeActor);
				DB.setValue(nodeMode, "acc", "number", toNumber(tAcc[1], 0));
				DB.setValue(nodeMode, "baserange", "string", DB.getValue(nodeItemMode, "range", ""));
				if bOwnST then
					DB.setValue(nodeMode, "rangest", "number", nUseST);
				end
				DB.setValue(nodeMode, "range", "string", ManagerGURPS4e.calculateRange(nUseST, DB.getValue(nodeItemMode, "range", "")));
				DB.setValue(nodeMode, "rof", "string", DB.getValue(nodeItemMode, "rof", ""));
				DB.setValue(nodeMode, "shots", "string", DB.getValue(nodeItemMode, "shots", ""));
				DB.setValue(nodeMode, "rcl", "number", toNumber(DB.getValue(nodeItemMode, "rcl", ""), 0));
				CharCombatManager.updateModeLevel(nodeMode, nodeActor);

				if (#tAcc > 1) and not bAccBonusAdded then
					bAccBonusAdded = true;
					local nodeModifier = DB.createChild(DB.createChild(nodeEntry, "modifierlist"));
					DB.setValue(nodeModifier, "name", "string", "Bonus Acc");
					DB.setValue(nodeModifier, "modifier", "number", toNumber(tAcc[2], 0));
				end
			end
		end
		local sItemST = DB.getValue(nodeItem, "st", "");
		local nValues = #ManagerGURPS4e.strsplit("|", sItemST);
		DB.setValue(nodeEntry, "st", "string", getModesST(sItemST, nValues - nCount + 1, nValues));
	end
	return true;
end
