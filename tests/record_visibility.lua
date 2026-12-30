-- Share and list records through the real CoreRPG managers.
local records = {
	item = {
		{ name = "Flametongue", nonid_name = "Old Sword", nonid_notes = "Warm to the touch", notes = "Burns on command", type = "Melee Weapon", isidentified = 0 },
		{ name = "Mail Shirt", type = "Defense", isidentified = 1 },
		{ name = "Longbow", type = "Ranged Weapon" },
		{ name = "Cloak of Shadows", type = "Defense", isidentified = 0 },
		{ name = "Seeker Bow", type = "Ranged Weapon", isidentified = 0 },
		{ name = "Broadsword", type = "Melee Weapon", isidentified = 1 },
	},
	vehicle = {
		{ name = "Spy Van", nonid_name = "Plain Van", notes = "Hidden radar", type = "Ground Vehicle", isidentified = 0 },
		{ name = "Pickup", notes = "Rusty", type = "Ground Vehicle", isidentified = 1 },
		{ name = "Smuggler", notes = "False hull", type = "Watercraft", isidentified = 0 },
		{ name = "Stealth Jet", notes = "Radar proof", type = "Aircraft", isidentified = 0 },
		{ name = "Rowboat", type = "Watercraft" },
		{ name = "Q-Ship", notes = "Armed", type = "Spacecraft", isidentified = 0 },
	},
}
DB = {
	getValue = function(node, field, default)
		if node[field] == nil then return default end
		return node[field]
	end,
	getChildList = function() return {} end,
	getCategory = function() return "" end,
}
DB.getText = DB.getValue
Interface = { getString = function(name) return name end }
Utility = { convertStringToLower = string.lower }
CombatManager.resolveNode = function(node) return node end
RecordDataManager.setDisplayText("vehicle", "sSingleDisplayText", "Vehicle")
RecordDataManager.setDisplayText("vehicle", "sEmptyUnidentifiedNameText", "Unidentified Vehicle")
RecordDataManager.setDisplayText("item", "sSingleDisplayText", "Item")
RecordDataManager.setDisplayText("item", "sEmptyUnidentifiedNameText", "Unidentified Item")
LibraryDataGURPS4e.onInit()

local function share(handler, node)
	local output = {}
	handler(node, output)
	return table.concat(output, "\n")
end
for _,host in ipairs({ true, false }) do
	Session = { IsHost = host }
	local van, pickup, boat = unpack(records.vehicle)
	local text = share(RecordShareManagerGURPS4e.handleVehicleShare, van)
	assert(text:find("Plain Van", 1, true) and not text:find("Spy Van", 1, true) and not text:find("Hidden radar", 1, true), text)
	text = share(RecordShareManagerGURPS4e.handleVehicleShare, boat)
	assert(text:find("Unidentified Vehicle", 1, true) and not text:find("False hull", 1, true), text)
	text = share(RecordShareManagerGURPS4e.handleVehicleShare, pickup)
	assert(text:find("Pickup", 1, true) and text:find("Rusty", 1, true), text)
	text = share(RecordShareManagerGURPS4e.handleItemShare, records.item[1])
	assert(text:find("Old Sword", 1, true) and text:find("Warm to the touch", 1, true) and not text:find("Burns", 1, true), text)
end
local fields = { "skill", "damage", "st", "reach", "parry", "acc", "range" }
for kind,count in pairs({ ["Melee Weapon"] = 5, ["Ranged Weapon"] = 5, ["Melee Weapon, Ranged Weapon"] = 7 }) do
	local text = share(RecordShareManagerGURPS4e.handleItemShare, { name = "Spear", type = kind, skill = "Spear", damage = "thr+2 imp",
		st = "9", reach = "1*", parry = "0", acc = "2", range = "x1/x1.5" })
	local shared = 0
	for _,field in ipairs(fields) do
		local _, times = text:gsub("item_label_" .. field .. ":", "")
		assert(times <= 1, string.format("%s of a %s is shared %d times", field, kind, times))
		shared = shared + times
	end
	assert(shared == count, text)
end
print("PASS a shared weapon lists each statistic once")
assert(share(RecordShareManagerGURPS4e.handleTraitShare, { name = "Luck" }):match("^Luck\n"))
assert(share(RecordShareManagerGURPS4e.handleTraitShare, { name = "Luck", type = "Advantage" }):match("^Advantage %- Luck\n"))
local combo = share(RecordShareManagerGURPS4e.handleAbilityOtherShare, { name = "Combo", points = 4, defaults = "Karate-4", page = "MA80" })
assert(combo:find("points_label: 4", 1, true) and combo:find("Karate-4", 1, true) and combo:find("MA80", 1, true), combo)
print("PASS shared traits and other abilities show their sheet fields and a clean title")
print("PASS shared unidentified items and vehicles show only their public details")

for recordType,window in pairs({ npc = npcWindow, vehicle = vehicleWindow }) do
	for _,case in ipairs({ { host = true, id = 0, shown = true }, { host = false, id = 1, shown = true }, { host = false, id = 0, shown = false } }) do
		local shown = true
		Session = { IsHost = case.host }
		window.super = { onIDChanged = function() end }
		window.tabs = { setVisible = function(value) shown = value end }
		window.getDatabaseNode = function() return { isidentified = case.id } end
		if window.onIDChanged then window.onIDChanged() end
		assert(shown == case.shown, string.format("%s with isidentified %d: the %s %s its tabs", recordType, case.id,
			case.host and "GM" or "player", shown and "sees" or "does not see"))
	end
end
print("PASS an unidentified NPC or vehicle opens for a player without its statistics and notes")

-- CoreRPG's record header edits the public name of anything that can be unidentified
for recordType,window in pairs({ item = itemMain, vehicle = vehicleMain }) do
	assert(RecordDataManager.getIDMode(recordType))
	WindowManager = {}
	window.self = window
	for _,name in ipairs(window.control_names) do
		window[name] = { setVisible = function(value) window[name].visible = value end, setReadOnly = function(value) window[name].readonly = value end }
	end
	WindowManager.callSafeControlUpdate = function(w, name, readonly, hide)
		local value = w.getDatabaseNode()[name]
		w[name].visible = not hide and (not readonly or (value or "") ~= "")
		return w[name].visible
	end
	assert(not window.nonid_name, recordType .. ": the Main tab repeats the public name of the header")
	for _,host in ipairs({ true, false }) do
		for _,locked in ipairs({ true, false }) do
			for _,node in ipairs(records[recordType]) do
				Session = { IsHost = host }
				WindowManager.getReadOnlyState = function() return locked end
				window.getDatabaseNode = function() return node end
				window.onInit()
				assert(window.type.visible and window.divider2.visible, recordType .. ": the type is hidden")
				if window.nonid_notes then
					local shown = (host or node.isidentified == 0) and (not locked or node.nonid_notes ~= nil)
					assert(window.nonid_notes.visible == shown and window.divider1.visible == shown, node.name .. ": wrong public notes")
				end
			end
		end
	end
end
print("PASS items and vehicles have one field for the public name, and vehicles one notes box")

local function listed(recordType, view)
	local info = { bView = true, tListDef = RecordIndexViewManager.getRecordTypeView(recordType, view), tRecords = {}, tGroups = {} }
	for _,node in ipairs(records[recordType]) do ListManager.helperAddDataRecord(info, node) end
	local names = {}
	for _,record in pairs(info.tRecords) do table.insert(names, record.sDisplayName) end
	table.sort(names)
	return table.concat(names, ", ")
end
local views = {
	item = {
		bytype = { "Broadsword, Cloak of Shadows, Flametongue, Longbow, Mail Shirt, Seeker Bow", "Broadsword, Longbow, Mail Shirt" },
		defense = { "Cloak of Shadows, Mail Shirt", "Mail Shirt" },
		meleeweapon = { "Broadsword, Flametongue", "Broadsword" },
		rangedweapon = { "Longbow, Seeker Bow", "Longbow" },
	},
	vehicle = {
		bytype = { "Pickup, Q-Ship, Rowboat, Smuggler, Spy Van, Stealth Jet", "Pickup, Rowboat" },
		groundvehicle = { "Pickup, Spy Van", "Pickup" },
		watercraft = { "Rowboat, Smuggler", "Rowboat" },
		aircraft = { "Stealth Jet", "" },
		spacecraft = { "Q-Ship", "" },
	},
}
for recordType,tests in pairs(views) do
	for view in pairs(RecordIndexViewManager.getRecordTypeViews(recordType)) do
		local expected = assert(tests[view], recordType .. " " .. view .. " has no visibility check")
		for i,host in ipairs({ true, false }) do
			Session = { IsHost = host }
			local names = listed(recordType, view)
			assert(names == expected[i], string.format("%s %s for %s: %s", recordType, view, host and "GM" or "player", names))
		end
	end
end
for _,recordType in ipairs({ "item", "npc", "vehicle" }) do
	assert(RecordDataManager.getRecordTypeData(recordType).sListDisplayClass == "masterindexitem_id", "the library list shows players the real name of every " .. recordType)
end
local columns = {}
for _,column in ipairs(RecordIndexViewManager.getRecordTypeView("vehicle", "bytype").aColumns) do columns[column.sName] = true end
assert(columns.move and columns.moveg and not columns.speed, "vehicles by type do not list their Move")
print("PASS item and vehicle views hide unidentified records from players and keep them for the GM")
