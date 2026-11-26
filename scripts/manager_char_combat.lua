--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

-- Combat lists that inventory items add entries to.
local _tCombatLists = { "combat.defenseslist", "combat.meleecombatlist", "combat.rangedcombatlist" };

function onInit()
end

function onTabletopInit()
	if Session.IsHost then
		DB.addHandler("charsheet.*.inventorylist.*.isidentified", "onUpdate", CharCombatManager.onItemIDChanged);
		DB.addHandler("charsheet.*.inventorylist.*.carried", "onUpdate", CharCombatManager.onCarriedChanged);
	end
end

-- Adds the combat entries an inventory item provides (defense, melee and ranged). Returns true when
-- any entry was added.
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

-- Combat entries link back to their inventory item with a relative path, stored from the
-- shortcut field: shortcut > entry > list > combat > charsheet.id, so five dots.
-- Absolute paths and the older four-dot form are also accepted.
function isLinkedToItem(sRecord, nodeItem)
	if not sRecord or sRecord == "" or not nodeItem then
		return false;
	end
	local sName = DB.getName(nodeItem);
	return sRecord == DB.getPath(nodeItem)
		or sRecord == (".....inventorylist." .. sName)
		or sRecord == ("....inventorylist." .. sName);
end

-- Calls fn(nodeEntry) for each combat entry linked to an inventory item.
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

-- The name to show for an item: its name when identified, otherwise its unidentified name.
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
		-- The stored link is usually relative, which DB.findNode cannot resolve,
		-- so callers should pass the item node they already have.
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

--
-- Creating combat entries from items (character sheets and NPCs)
--

function hasWeaponModes(nodeItem)
	return (DB.getChild(nodeItem, "meleemodelist") ~= nil) or (DB.getChild(nodeItem, "rangedmodelist") ~= nil);
end

-- A number from an item field that may be text ("2", "+1", ""); nDefault when there is none.
local function toNumber(v, nDefault)
	return tonumber(string.match(tostring(v or ""), "[%+%-]?%d+%.?%d*") or "") or (nDefault or 0);
end

-- Mode name and damage for a weapon mode: "thr" and "sw" damage is resolved with the wielder's
-- thrust or swing ("sw+2 cut" with swing 1d+1 is "1d+3 cut").
function getModeNameAndDamage(sDamage, sThrust, sSwing)
	local sDamageLower = (sDamage or ""):lower();
	if sDamageLower:find("thr") then
		return "Thrust", ManagerGURPS4e.calculateDam(sThrust, sDamage);
	elseif sDamageLower:find("sw") then
		return "Swing", ManagerGURPS4e.calculateDam(sSwing, sDamage);
	end
	return "", sDamage or "";
end

-- Thrust, swing and ST for an actor: the sheet's own values, or from vST when it differs from the
-- actor's ST (a weapon's own ST).
local function getActorBasicDamage(nodeActor, vST)
	local nST = DB.getValue(nodeActor, "attributes.strength", 0);
	local nUseST = toNumber(vST, nST);
	if nUseST == nST then
		return DB.getValue(nodeActor, "attributes.thrust", ManagerGURPS4e.getItemThrust(nST)),
				DB.getValue(nodeActor, "attributes.swing", ManagerGURPS4e.getItemSwing(nST)), nST;
	end
	return ManagerGURPS4e.getItemThrust(nUseST), ManagerGURPS4e.getItemSwing(nUseST), nUseST;
end

-- Creates a combat entry in sList for an item. bPC adds the inventory link and identification.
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

-- The minimum ST of the modes that were added (values nFirst to nLast of the item's "|"-separated
-- ST), without repeats.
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

-- The skill level stored on an item's mode record, if any.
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
	DB.setValue(nodeEntry, "weight", "string", DB.getValue(nodeItem, "weight", ""));
	DB.setValue(nodeEntry, "cost", "string", DB.getValue(nodeItem, "cost", ""));
	DB.setValue(nodeEntry, "tl", "string", DB.getValue(nodeItem, "tl", ""));

	local sThrust, sSwing = getActorBasicDamage(nodeActor);
	local nodeModeList = DB.createChild(nodeEntry, "meleemodelist");

	local function addMode(sName, sDamage, sReach, sParry, nLevel)
		local sModeName, sResolvedDamage = CharCombatManager.getModeNameAndDamage(sDamage, sThrust, sSwing);
		local nodeMode = DB.createChild(nodeModeList);
		DB.setValue(nodeMode, "name", "string", (sName ~= "") and sName or sModeName);
		DB.setValue(nodeMode, "level", "number", nLevel or 0);
		DB.setValue(nodeMode, "damage", "string", sResolvedDamage);
		DB.setValue(nodeMode, "reach", "string", sReach or "");
		DB.setValue(nodeMode, "parry", "string", ManagerGURPS4e.calculateParry(sParry));
	end

	local tModes = DB.getChildList(nodeItem, "meleemodelist");
	if #tModes == 0 then
		-- Simple item: modes are "|"-separated in the damage, reach and parry fields.
		local sDamage = DB.getValue(nodeItem, "damage", "");
		local sReach = DB.getValue(nodeItem, "reach", "");
		local sParry = DB.getValue(nodeItem, "parry", "");
		local tReach = StringManager.split(sReach, "|");
		local tParry = StringManager.split(sParry, "|");
		for i,s in ipairs(StringManager.split(sDamage, "|")) do
			addMode("", StringManager.trim(s), StringManager.trim(tReach[i] or sReach), StringManager.trim(tParry[i] or sParry), 0);
		end
	else
		-- Item with mode records (such as an import): one combat mode per named mode.
		local nCount = 0;
		for _,nodeItemMode in ipairs(tModes) do
			local sModeName = DB.getValue(nodeItemMode, "modename", "");
			if sModeName ~= "" then
				nCount = nCount + 1;
				addMode(sModeName, DB.getValue(nodeItemMode, "damage", ""), DB.getValue(nodeItemMode, "reach", ""),
						DB.getValue(nodeItemMode, "parry", ""), getItemModeLevel(nodeItemMode));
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

	local tModes = DB.getChildList(nodeItem, "rangedmodelist");
	if #tModes == 0 then
		-- Simple item: modes are "|"-separated in each field.
		local sThrust, sSwing, nST = getActorBasicDamage(nodeActor);
		local tFields = {};
		for _,sField in ipairs({ "damage", "acc", "range", "rof", "shots", "rcl" }) do
			local sValue = DB.getValue(nodeItem, sField, "");
			tFields[sField] = { sAll = sValue, tParts = StringManager.split(sValue, "|") };
		end
		local function getPart(sField, i)
			local t = tFields[sField];
			return StringManager.trim(t.tParts[i] or t.sAll);
		end
		for i,_ in ipairs(tFields.damage.tParts) do
			local sModeName, sResolvedDamage = CharCombatManager.getModeNameAndDamage(getPart("damage", i), sThrust, sSwing);
			local nodeMode = DB.createChild(nodeModeList);
			DB.setValue(nodeMode, "name", "string", sModeName);
			DB.setValue(nodeMode, "level", "number", 0);
			DB.setValue(nodeMode, "damage", "string", sResolvedDamage);
			DB.setValue(nodeMode, "acc", "number", toNumber(getPart("acc", i), 0));
			DB.setValue(nodeMode, "range", "string", ManagerGURPS4e.calculateRange(nST, getPart("range", i)));
			DB.setValue(nodeMode, "rof", "string", getPart("rof", i));
			DB.setValue(nodeMode, "shots", "string", getPart("shots", i));
			DB.setValue(nodeMode, "rcl", "number", toNumber(getPart("rcl", i), 0));
		end
	else
		-- Item with mode records (such as an import): one combat mode per named mode.
		local sThrust, sSwing, nUseST = getActorBasicDamage(nodeActor, DB.getValue(nodeItem, "weaponst", ""));
		local bAccBonusAdded = false;
		local nCount = 0;
		for _,nodeItemMode in ipairs(tModes) do
			local sModeName = DB.getValue(nodeItemMode, "modename", "");
			if sModeName ~= "" then
				nCount = nCount + 1;
				local _, sResolvedDamage = CharCombatManager.getModeNameAndDamage(DB.getValue(nodeItemMode, "damage", ""), sThrust, sSwing);
				-- Accuracy may carry a scope bonus: "2+1" is Acc 2 with +1.
				local tAcc = ManagerGURPS4e.strsplit("%+", DB.getValue(nodeItemMode, "acc", "0"));

				local nodeMode = DB.createChild(nodeModeList);
				DB.setValue(nodeMode, "name", "string", sModeName);
				DB.setValue(nodeMode, "level", "number", getItemModeLevel(nodeItemMode));
				DB.setValue(nodeMode, "damage", "string", sResolvedDamage);
				DB.setValue(nodeMode, "acc", "number", toNumber(tAcc[1], 0));
				DB.setValue(nodeMode, "range", "string", ManagerGURPS4e.calculateRange(nUseST, DB.getValue(nodeItemMode, "range", "")));
				DB.setValue(nodeMode, "rof", "string", DB.getValue(nodeItemMode, "rof", ""));
				DB.setValue(nodeMode, "shots", "string", DB.getValue(nodeItemMode, "shots", ""));
				DB.setValue(nodeMode, "rcl", "number", toNumber(DB.getValue(nodeItemMode, "rcl", ""), 0));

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
