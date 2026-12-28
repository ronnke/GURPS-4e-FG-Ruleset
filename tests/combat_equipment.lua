-- PC equipment lists and the CoreRPG selection dialog, in a separate sheet session.
local function identity(value) return value end
local function noop() end
local locked, notice = false, nil
local nodes, watched = {}, {}
local pc = {path = "charsheet.id-00001"}
nodes[pc.path] = pc
Session = { IsHost = true }
Interface = { getString = function(key) return assert(equipmentStrings[key], key) end }
ChatManager = { SystemMessage = function(s) notice = s end }
CombatManager.resolveNode = identity
ActorManager.getCreatureNode = identity
ActorManager.isPC = function(node) return node == pc end
RecordDataManager = { getIDState = function(nodeType, item) return not item.unidentified end }
WindowManager = {
	getWindowReadOnlyState = function() return locked end,
	getReadOnlyState = function(node) return node.locked or locked end,
	callSafeControlsSetLockMode = noop,
	callSafeControlsSetVisible = noop,
}

-- Keep every level of a dotted path. A shortcut climbs from the field,
-- a list row from the entry, and an inventory item from the item itself.
DB = {
	getName = function(node) return node.path:match("[^.]+$") end,
	getPath = function(node, ...)
		local path = type(node) == "string" and node or node.path
		return select("#", ...) > 0 and path .. "." .. table.concat({...}, ".") or path
	end,
	getParent = function(node) return node.parent end,
	findNode = function(path) return nodes[path] end,
	isReadOnly = function(node) return node.readonly end,
	deleteChild = function(node, key) node[key] = nil end,
	addHandler = function(path, event, fn)
		assert(not watched[path .. ":" .. event])
		watched[path .. ":" .. event] = fn
	end,
	removeHandler = function(path, event, fn)
		assert(watched[path .. ":" .. event] == fn)
		watched[path .. ":" .. event] = nil
	end,
}
function DB.createChild(node, key)
	key = key or string.format("id-%05d", #node + 1)
	for name in key:gmatch("[^.]+") do
		local path = DB.getPath(node, name)
		if not nodes[path] then
			nodes[path] = {path = path, parent = node}
			table.insert(node, nodes[path])
		end
		node = nodes[path]
	end
	return node
end
function DB.getChild(node, key)
	local dots = key:match("^%.+") or ""
	for i = 2, #dots do node = node.parent end
	return #key == #dots and node or nodes[DB.getPath(node, key:sub(#dots + 1))]
end
function DB.getChildList(node, key)
	if not key then return node end
	return DB.getChild(node, key) or {}
end
function DB.getChildCount(node, key) return #DB.getChildList(node, key) end
function DB.deleteNode(node)
	nodes[node.path] = nil
	for i,child in ipairs(node.parent) do
		if child == node then table.remove(node.parent, i) break end
	end
	local handler = watched[pc.path .. ".combat.*:onChildDeleted"]
	if handler and node.parent.parent == DB.getChild(pc, "combat") then
		handler(node.parent)
	end
end
function DB.getValue(node, key, default)
	if key == "shortcut" then return node.linkclass or "", node[key] or "" end
	return node[key] or default
end
function DB.setValue(node, key, kind, value, path)
	if kind == "windowreference" then node.linkclass = value end
	node[key] = kind == "windowreference" and path or value
	local pattern = ({carried = "inventorylist.*.carried", shortcut = "combat.*.*.shortcut"})[key]
	local handler = pattern and watched[DB.getPath(pc, pattern) .. ":onUpdate"]
	if handler then
		handler({path = DB.getPath(node, key), parent = node})
	end
end

local function control()
	local c = {value = 0, setTooltipText = noop}
	c.setVisible = function(v) c.visible = v end
	c.setValue = function(v) c.value = v end
	c.getValue = function() return c.value end
	return c
end
local function controls(row, names)
	for key in names:gmatch("%S+") do row[key] = control() end
end

for _,section in ipairs({section_meleecombat, section_rangedcombat, section_defenses, section_actions}) do
	local items = {}
	for _,name in ipairs(section.control_names) do
		local c = control()
		c.getName = function() return name end
		c.setReadOnly = function(value) c.readonly = value end
		c.visible = name ~= "idelete_header"
		section[name] = c
		table.insert(items, c)
	end
	section.self, section.getControls = section, function() return items end
	combat_header.window, combat_toggle.window, combat_toggle.self = section, section, combat_toggle
	local toggle = section.section_toggle
	combat_toggle.getValue = toggle.getValue
	toggle.updateEditControls = combat_toggle.updateEditControls
	toggle.setValue = function(value) toggle.value = value; combat_toggle.onValueChanged() end
	section.onInit()
	assert(toggle.value == 0 and section.list.visible and section.list_iadd.visible)
	assert(section.idelete_header.visible, "the headings of an unlocked list make room for the delete buttons")
	assert(not combat_header.onClickDown(2) and combat_header.onClickDown(1))
	combat_header.onClickRelease(1)
	for _,c in ipairs(items) do
		assert(c.visible == (c == section.header or c == toggle), c.getName())
	end
	locked = true
	section.onLockModeChanged(locked)
	combat_header.onClickRelease(1)
	for _,c in ipairs(items) do
		assert(c.visible == (c ~= section.list_iadd and c ~= section.idelete_header), c.getName())
	end
	if section == section_actions then assert(section.list.readonly and section.linked.visible) end
	toggle.setValue(1)
	locked = false
	section.onLockModeChanged(locked)
	assert(not section.list_iadd.visible and not section.idelete_header.visible)
	toggle.setValue(0)
	assert(section.list_iadd.visible and section.idelete_header.visible)
end
print("PASS all four Combat sections collapse and restore their lists and columns across lock changes")

for _,list in ipairs(heading_lists) do
	list.self, list.getDatabaseNode = list, function() return pc end
	WindowManager.callSafeControlsSetLockMode = function(w, names, lock)
		for _,name in ipairs(names) do
			if name == "idelete_header" then w.headings_moved = not lock end
		end
	end
	for _,lock in ipairs({ false, true }) do
		locked, list.headings_moved = lock, nil
		list.onLockModeChanged(lock)
		assert(list.headings_moved == not lock, list.window_name .. ": the headings stay beside the rows when the sheet is unlocked")
	end
end
locked = false
WindowManager.callSafeControlsSetLockMode = noop
print("PASS the headings of " .. #heading_lists .. " other lists move with their rows when the delete buttons show")

local w, filter = combat_contents, combat_equipment_filter
local inventory = DB.createChild(pc, "inventorylist")
local sections = { "meleecombat", "rangedcombat", "defenses" }
w.self, filter.window = w, w
w.getClass = function() return "charsheet_combat_contents" end
w.getDatabaseNode = function() return pc end
for _,key in ipairs(sections) do
	local path = "combat." .. key .. "list"
	local entries = DB.createChild(pc, path)
	local c = control()
	c.subwindow = { list = { applyFilter = function()
		c.refreshes = (c.refreshes or 0) + 1
		c.shown = {}
		for _,entry in ipairs(entries) do
			if filter.onFilter({ getDatabaseNode = function() return entry end }) then
				table.insert(c.shown, entry)
			end
		end
	end } }
	w[key] = c
end
w.actions = control()
local function addItem()
	local item = DB.createChild(inventory)
	item.name, item.type, item.locations, item.dr = "Test item", "melee ranged defense", "Torso", "3"
	item.drtypes = "*"
	CharManager.onCharItemAdd(item)
	assert(item.carried == 2)
	return item
end
local first, second = addItem(), addItem()
for _,entry in ipairs(DB.getChildList(pc, "combat.defenseslist")) do assert(entry.drtypes == "*") end
local melee = DB.getChild(pc, "combat.meleecombatlist")[1]
assert(DB.getChild({parent = melee}, melee.shortcut) == first and melee.linkclass == "item")
melee.name = "Edited"
DB.getChild(pc, "combat.rangedcombatlist")[1].shortcut = first.path
DB.getChild(pc, "combat.defenseslist")[1].shortcut = "....inventorylist." .. DB.getName(first)
locked = true
w.onInit()
local function carry(item, state)
	DB.setValue(item, "carried", "number", state)
	CharCombatManager.onCarriedChanged(item)
end
carry(first, 1)
for _,key in ipairs(sections) do
	local entries = DB.getChild(pc, "combat." .. key .. "list")
	assert(entries[1].isHidden == 1 and #w[key].shown == 1 and w[key].shown[1] == entries[2])
end
carry(second, 0)
for _,key in ipairs(sections) do assert(not w[key].visible and #w[key].shown == 0) end
locked = false
w.onLockModeChanged(locked)
for _,key in ipairs(sections) do assert(w[key].visible and #w[key].shown == 0) end
do
	local function locksTo(visible)
		locked = false
		w.onLockModeChanged(locked)
		assert(w.actions.visible)
		locked = true
		w.onLockModeChanged(locked)
		assert(w.actions.visible == visible)
	end
	locksTo(false)
	local action = DB.createChild(pc, "combat.actionlist.id-00001")
	watched[pc.path .. ".combat.actionlist:onChildAdded"](action.parent)
	assert(w.actions.visible)
	locksTo(true)
	DB.deleteNode(action)
	watched[pc.path .. ".combat.actionlist:onChildDeleted"](action.parent)
	assert(not w.actions.visible)

	local npc = {path = "npc.id-00001"}
	nodes[npc.path] = npc
	for _,source in ipairs({ { pc, "traits.adslist.id-00001" }, { pc, "traits.perkslist.id-00001" },
			{ npc, "traits" }, { npc, "abilities.abilitieslist.id-00001" } }) do
		w.getDatabaseNode = function() return source[1] end
		local linked = DB.createChild(source[1], source[2] .. ".combataction")
		local step = DB.createChild(linked, "gurpsactions.id-00001")
		step.type, step.expression = "gain", "1 HP"
		locksTo(false)
		linked.showincombat = 1
		w.onActionsChanged()
		assert(w.actions.visible)
		step.expression = ""
		locksTo(false)
	end
	w.getDatabaseNode = function() return pc end
	locked = false
	w.onLockModeChanged(locked)
	print("PASS locked PC and NPC sheets hide Actions until a standalone or linked action exists")
end
local manual = DB.createChild(DB.getChild(pc, "combat.meleecombatlist"))
manual.isHidden = 1
for _,shortcut in ipairs({"", ".....inventorylist.id-99999"}) do
	manual.shortcut = shortcut
	assert(filter.onFilter({getDatabaseNode = function() return manual end}))
end
manual.shortcut = ""
print("PASS stale hidden flags cannot hide unlinked or orphaned PC entries")
carry(first, 2)
assert(w.meleecombat.shown[1] == melee and melee.name == "Edited" and w.meleecombat.shown[2] == manual)
assert(#w.rangedcombat.shown == 1 and #w.defenses.shown == 1 and w.defenses.visible)
assert(InjuryManager.getLocationDR(pc, "Torso") == 3)
carry(first, 0)
assert(w.meleecombat.shown[1] == manual and w.defenses.visible and #w.defenses.shown == 0)
carry(first, 2)
do
	local callbacks, addHandler = {}, DB.addHandler
	CharInventoryManager = { registerFieldUpdateCallback = function(field, fn) callbacks[field] = fn end }
	DB.addHandler = noop
	CharCombatManager.onTabletopInit()
	DB.addHandler = addHandler
	local entry, other = unpack(DB.getChildList(pc, "combat.defenseslist"))
	local weapon = DB.getChild(pc, "combat.meleecombatlist")[1]
	local function edit(field, value)
		first[field] = value
		callbacks[field](first, field)
	end
	entry.name = "Custom"
	edit("dr", "4/2")
	edit("drtypes", "*/cr")
	assert(entry.dr == "4/2" and entry.drtypes == "*/cr")
	assert(InjuryManager.getLocationDR(pc, "Torso", '"cr"') == 4)
	assert(InjuryManager.getLocationDR(pc, "Torso", "cr") == 2)
	entry.dr = "6/3"
	edit("db", "2")
	edit("locations", "Suit")
	assert(entry.db == 2 and entry.locations == "Suit" and entry.dr == "6/3" and entry.name == "Custom")
	assert(other.dr == "3" and other.locations == "Torso" and not weapon.dr and not weapon.db)
	edit("dr", "3")
	edit("drtypes", "")
	edit("db", "")
	edit("locations", "Torso")
	assert(entry.dr == "3" and entry.drtypes == "" and entry.db == 0 and entry.locations == "Torso")
end
print("PASS editing an inventory item's defense values updates only its linked defense entry")
w.onClose()
assert(not next(watched))
locked = true
first.carried = 0 -- Simulate reopening an imported sheet with stale flags.
w.onInit()
assert(w.meleecombat.visible and not w.rangedcombat.visible and not w.defenses.visible)
assert(InjuryManager.getLocationDR(pc, "Torso") == 0)
local orphan = DB.getChild(pc, "combat.defenseslist")[1]
local originalLink = orphan.shortcut
orphan.shortcut, orphan.isHidden = ".....inventorylist.id-99999", 1
assert(InjuryManager.getLocationDR(pc, "Torso") == 3)
orphan.shortcut = originalLink
w.onClose()
local npc = {path = "npc.id-00001"}
DB.createChild(DB.createChild(npc, "combat.meleecombatlist")).isHidden = 1
assert(not CharCombatManager.isEntryVisible(npc, DB.getChild(npc, "combat.meleecombatlist")[1]))
w.getDatabaseNode = function() return npc end
w.getClass = function() return "npc_combat_contents" end
w.onInit()
for key in pairs(watched) do assert(key:find("^npc%.id%-00001%.combat%.actionlist:"), key) end
assert(w.meleecombat.visible and not w.defenses.visible)
w.onClose()
assert(not next(watched))
print("PASS inventory-linked combat lists, equipment changes, manual entries, sheet locks and location DR")
do
	local wearer = {path = "npc.id-00002"}
	local suit = DB.createChild(DB.createChild(wearer, "combat.defenseslist"))
	suit.dr = "5"
	local everywhere = { "Skull", "Face", "Eye", "Neck", "Torso", "Vitals", "Groin", "Arm", "Hand", "Leg", "Foot" }
	for locations,bare in pairs({
		["Suit"] = { Face = true, Eye = true },
		["Suit, Full Face"] = { Eye = true },
		["Full suit"] = { Skull = true, Face = true, Eye = true },
	}) do
		suit.locations = locations
		for _,location in ipairs(everywhere) do
			local dr = InjuryManager.getLocationDR(wearer, location)
			assert(dr == (bare[location] and 0 or 5), string.format("%s on %s: got DR %s", locations, location, dr))
		end
	end
end
print("PASS armor suits protect every location they cover")
do
	local wearer = {path = "npc.id-00003"}
	local armor = DB.createChild(DB.createChild(wearer, "combat.defenseslist"))
	armor.locations = "Torso"
	local function expect(dr, types, damage, value, unmatched)
		armor.dr, armor.drtypes = dr, types
		local actual, entries = InjuryManager.getLocationDR(wearer, "Torso", damage)
		local label = string.format("DR %s with '%s' against '%s'", dr, types, damage or "nothing")
		assert(actual == value, label .. ": got " .. actual)
		assert(#entries == (unmatched and 1 or 0) and (not unmatched or entries[1] == armor), label .. ": wrong warning")
	end
	expect("4", "", "cr", 4)
	expect("4/2", "*/cr", "cr", 2)
	expect("4/2", "*/cr", "cr ex", 2)
	expect("4/9", "*/ex", "cr exp", 9)
	expect("4/9", "*/exp", "cr ex", 9)
	expect("4/2", "*/cr", "cut", 4)
	expect("2/4", "cr/*", "cut", 4)
	expect("4/3", "*/cr, pi", "pi", 3)
	expect("4/3", "*/CR PI", "pi++", 3)
	expect("4/3", "*/pi+", "pi", 4)
	expect("4/3", "*/pi+", "pi+", 3)
	expect("4/2/3*", "* / cr / imp", "imp", 3)
	expect("10", "burn", "burn", 10)
	expect("10", "burn", "cut", 0)
	expect("4/2", "*/cr", "", 4)
	expect("4/2", "*/cr", nil, 4)
	expect("", "*/cr", "cr", 0)
	for _,types in ipairs({ "", "*", "*/cr/imp", "*/", "*/crush" }) do
		expect("4/2", types, "cr", 4, true)
	end
	wearer["combat.dr"] = "6"
	expect("4/2", "*/cr", "cr", 4)
	expect("4/2", "*/cr", "cut", 6)

	local under = DB.createChild(DB.getChild(wearer, "combat.defenseslist"))
	under.locations = "Torso"
	for _,case in ipairs({
		-- armor DR, second layer DR, sheet DR, total, outer, inner
		{"4/2*", "", "0", 2, 0, 0}, {"4/2", "", "0", 2}, {"4/2*", "6", "0", 8, 6, 0}, {"4/2*", "", "10", 8, 0, 6},
		{"0*", "3", "0", 3}, {"", "", "5*", 5, 0, 0}, {"", "", "5", 5}, {"", "6", "8*", 8, 6, 0},
	}) do
		armor.dr, armor.drtypes, under.dr, wearer["combat.dr"] = case[1], case[1]:find("/") and "*/cr" or "", case[2], case[3]
		local dr, _, layers = InjuryManager.getLocationDR(wearer, "Torso", "cr")
		local label = string.format("DR %s with %s and sheet DR %s", case[1], case[2], case[3])
		assert(dr == case[4], label .. ": got " .. dr)
		assert((layers and layers.nOuterDR) == case[5] and (layers and layers.nInnerDR) == case[6], label .. ": wrong layers")
	end
	armor.dr, armor.drtypes, under.dr, wearer["combat.dr"] = "4/2", "*/cr", "", "6"
	print("PASS an asterisk after DR marks flexible armor and separates its layers")

	local target = {path = "combattracker.list.id-00001"}
	ActorManager.getCTNode = function() return target end
	ActorManager.getCreatureNode = function(actor) return actor == target and wearer or actor end
	ActorManager.getCreatureNodeName = function() return "" end
	ActionsManagerGURPS4e.isInjuryResultPrivate = function() return false end
	WindowManagerGURPS4e.showPendingAction = noop
	assert(InjuryManager.queueDamageEntry(nil, target, { nTotal = 5, sDamageType = "cr" }).dr == 4)
	assert(InjuryManager.queueDamageEntry(nil, target, { nTotal = 5, sDamageType = "cut" }).dr == 6)
	for dr,flexible in pairs({ ["4/2"] = 0, ["4/2*"] = 1 }) do
		armor.dr = dr
		assert(InjuryManager.queueDamageEntry(nil, target, { nTotal = 5, sDamageType = "cr" }).flexible == flexible)
	end
	print("PASS split and single-type DR follows the damage type and reports DR types that do not fit")
	ActorManager.getCreatureNode = identity
end

-- Run the row menu scripts and CoreRPG's actual single-selection dialog.
w.getClass = function() return "charsheet_combat_contents" end
w.getDatabaseNode = function() return pc end
locked = false
w.onInit()
first.location, second.location = "Pack", "Belt"
carry(second, 2)
local dialog, choices = select_dialog, {}
dialog.self = dialog
dialog.close = function()
	local queue = dialog.getSelectionQueue()
	while #queue > 0 do table.remove(queue) end
end
dialog.title, dialog.text = control(), control()
dialog.sub_buttons = { subwindow = { button_ok = control() } }
dialog.list = {
	closeAll = function() choices = {} end,
	getWindows = function() return choices end,
	createWindow = function()
		local choice = { text = control(), shortcut = control(), selected = control() }
		choice.shortcut.setValue = function(class, path) choice.class, choice.path = class, path end
		choice.shortcut.getValue = function() return choice.class, choice.path end
		table.insert(choices, choice)
		return choice
	end,
}
DialogManager = { requestSelectionDialog = dialog.requestSelectionByData }
local function choose(item)
	for _,option in ipairs(choices) do
		if option.path == item.path then
			option.selected.setValue(1)
			dialog.onSelectionChanged(option)
			assert(dialog.sub_buttons.subwindow.button_ok.visible)
			dialog.processOK()
			return
		end
	end
	error("Item missing from selection dialog")
end
local rows = { meleecombat = row_meleecombat, rangedcombat = row_rangedcombat, defenses = row_defenses }
for key,r in pairs(rows) do
	local entry = key == "meleecombat" and manual or DB.createChild(DB.getChild(pc, "combat." .. key .. "list"))
	entry.name, entry.text = "Custom " .. key, "Keep this"
	r.self, r.windowlist = r, filter
	r.getDatabaseNode = function() return entry end
	r.resetMenuItems = function() r.menu = {} end
	r.registerMenuItem = function(label, _, index) r.menu[index] = label end
	controls(r, "name st weight cost tl shortcut idelete bulk button_bulk lc db button_db locations dr drtypes")
	r.drtypes.value = ""
	local list = w[key].subwindow.list
	list.getWindows = function() return { r } end
	list.updateLinkMenu = filter.updateLinkMenu
	r.onInit()
	assert(r.menu[4] == "Link Inventory Item" and not r.menu[5])
end
do
	local r, tooltip = rows.defenses, nil
	r.dr.setTooltipText = function(text) tooltip = text end
	for types,expected in pairs({ ["*/cr pi"] = "DR Types: */cr pi", [" "] = "" }) do
		r.drtypes.value = types
		r.onDRTypesChanged()
		assert(tooltip == expected, tooltip)
	end
end
for field,case in pairs({ db = { rows.defenses, "onDBChanged" }, bulk = { rows.rangedcombat, "onBulkChanged" } }) do
	local r, tooltip = case[1], nil
	r["button_" .. field].setTooltipText = function(text) tooltip = text end
	r[field].value = 2
	equipmentStrings["char_tooltip_apply_" .. field] = "Translated"
	r[case[2]]()
	assert(tooltip == "Translated: 2", tooltip)
end
print("PASS DR, DB and Bulk tooltips on combat rows take their labels from the strings file")
for key,r in pairs(rows) do
	local entry = r.getDatabaseNode()
	local refreshes = {}
	for section in pairs(rows) do refreshes[section] = w[section].refreshes end
	r.onMenuSelection(4)
	assert(#choices == 2 and choices[1].text.getValue() == "Test item (Belt) [Equipped]")
	assert(choices[2].text.getValue() == "Test item (Pack) [Not carried]")
	first.drtypes = "*/cr"
	choose(first)
	assert(entry.drtypes == (key == "defenses" and "*/cr" or nil))
	for section in pairs(rows) do
		assert(w[section].refreshes == refreshes[section] + (section == key and 1 or 0))
	end
	assert(r.menu[5] == "Unlink Inventory Item" and entry.manualinventorylink == 1)
	assert(entry.shortcut == ".....inventorylist." .. DB.getName(first) and entry.isHidden == 1)
	assert(not filter.onFilter(r))
	carry(first, 2)
	assert(filter.onFilter(r))
	r.onMenuSelection(4)
	assert(choices[2].selected.getValue() == 1)
	second.drtypes = "burn"
	choose(second)
	carry(first, 0)
	assert(CharCombatManager.getLinkedItem(pc, entry) == second and filter.onFilter(r))
	assert(entry.drtypes == (key == "defenses" and "burn" or nil))
	CharCombatManager.onItemIDChanged(second)
	assert(entry.name == "Custom " .. key and entry.text == "Keep this")
	r.onMenuSelection(5)
	assert(entry.shortcut == "" and not entry.manualinventorylink and not r.menu[5] and filter.onFilter(r))
	assert(entry.drtypes == (key == "defenses" and "" or nil))
end
print("PASS PC equipment menus, single-list refresh, CoreRPG selection, relinking and unlinking")

local r = rows.meleecombat
nodes[inventory.path] = nil
r.onMenuSelection(4)
assert(not next(dialog.getSelectionQueue()) and notice == equipmentStrings.gurps_equipment_empty)
nodes[inventory.path] = inventory
first.location = second.location
second.name = "TEST ITEM"
carry(first, 2)
r.onMenuSelection(4)
assert(choices[1].text.getValue():match("#1$") and choices[2].text.getValue():match("#2$"))
dialog.processCancel()
assert(manual.shortcut == "")
carry(first, 0)
r.onMenuSelection(4)
locked = true
r.onLockModeChanged(true)
choose(first)
assert(not next(r.menu) and manual.shortcut == "")
locked = false
r.onLockModeChanged(false)
-- The originally selected record must still exist, belong to this PC,
-- and point to the same row when the dialog is confirmed.
r.onMenuSelection(4)
nodes[first.path] = nil
choose(first)
assert(manual.shortcut == "")
nodes[first.path] = first
r.onMenuSelection(4)
nodes[manual.path] = {path = manual.path, parent = manual.parent}
choose(first)
assert(not nodes[manual.path].shortcut and manual.shortcut == "")
nodes[manual.path] = manual
r.onMenuSelection(4)
local other = DB.createChild({path = "charsheet.id-00002"}, "inventorylist")
first.parent = other
choose(first)
first.parent = inventory
assert(manual.shortcut == "")
r.onMenuSelection(4)
manual.shortcut = second.path
choose(first)
assert(manual.shortcut == second.path)
manual.shortcut = ""
first.unidentified, first.nonid_name = true, "Unknown item"
r.onMenuSelection(4)
assert(choices[1].text.getValue():find("Unknown item", 1, true))
dialog.processCancel()
print("PASS empty inventory, duplicate labels, unidentified items, cancellation, sheet lock and stale choices")

r.onMenuSelection(4)
choose(first)
assert(#inventory == 2 and first.carried == 0 and second.carried == 2)
CharManager.onCharItemDelete(first)
DB.deleteNode(first)
assert(not nodes[melee.path] and nodes[manual.path] == manual)
assert(manual.shortcut == "" and manual.isHidden == 0 and not manual.manualinventorylink)
assert(#inventory == 1 and inventory[1] == second and not r.menu[5])
w.onClose()
assert(not next(watched))
print("PASS inventory deletion removes generated entries and preserves manually linked entries")

-- Leave the defense prompt open with the sheet closed. A single linked
-- inventory record supplies two parries, and a manual entry has its own.
local queue, prompt = DefenseQueueManager, ct_defense
local pending = {path = "gurps_pendingdefenses.test", defender = pc.path, order = 1}
local function mode(entry, name)
	local m = DB.createChild(DB.createChild(entry, "meleemodelist"))
	m.name, m.parry = name, "10"
	return m
end
local linked = DB.getChild(pc, "combat.meleecombatlist")[1]
local a, b = mode(linked, "A"), mode(linked, "B")
local independent = mode(manual, "Independent")
manual.isHidden = 1 -- Old equipment flags cannot suppress an unlinked PC parry.
ActorManager.resolveActor = function(v) return nodes[v] or v end
ActorManager.getCTNode = identity
ActorManager.isRecordType = function() return false end
pc["combat.parry"] = 9
local visible, rolls = {}, {}
prompt.self = prompt
controls(prompt, "attackername weapon mode hits label_hits type_display label_parries defense_row")
pending.attacktype, pending.attackername, pending.hits, pending.defendable = "ranged", "Gunner", 4, 3
prompt.getDatabaseNode = function() return pending end
for _,key in ipairs(ActorManagerGURPS4e.CT_DEFENSES) do
	prompt[key] = {setCaption = noop, setVisible = function(b) prompt[key].visible = b end}
end
prompt.weaponparries = {
	applySort = noop, setVisible = function(v) prompt.weaponparries.visible = v end,
	createWindow = function()
		local active
		return {
			setMode = function(path, label, score)
				local m = assert(DB.findNode(path))
				assert(label:find(m.name,1,true) and score=="10")
				active = m
				visible[m] = true
			end,
			close = function() visible[active] = nil end,
		}
	end,
}
Input = {isControlPressed = function() return true end}
OptionsManager = {isOption = function() return false end}
ActionsManager.actionDirect = function(_, _, tRolls) table.insert(rolls, tRolls[1]) end
assert(queue.canOfferWeaponParry(npc, DB.getChild(npc, "combat.meleecombatlist")[1]))
second.carried = 0 -- A stale isHidden flag must not expose a parry when the prompt opens.
ActionsManager.getModHandler = function() return noop end
local handlers = WindowManagerGURPS4e.replaceHandlers({}, queue.getScoreHandlers(pc, "", prompt.updatePrompt, prompt.updatePrompt, prompt.updatePrompt))
prompt.updatePrompt()
assert(prompt.attackername.value=="Gunner" and prompt.hits.value=="3 / 4" and prompt.label_hits.value=="Defendable")
assert(prompt.label_parries.visible and prompt.weaponparries.visible, "show parries immediately")
assert(not visible[a] and not visible[b] and visible[independent])
carry(second, 2)
assert(visible[a] and visible[b] and visible[independent] and prompt.parry.visible)
carry(second, 1)
assert(not visible[a] and not visible[b] and visible[independent] and prompt.parry.visible)
independent.parry = "No"
prompt.updatePrompt()
assert(not prompt.label_parries.visible and not prompt.weaponparries.visible)
independent.parry = "10"
prompt.updatePrompt()
assert(prompt.label_parries.visible and prompt.weaponparries.visible and visible[independent])
assert(queue.getPreview(pending, "parry", a.path) == nil)
queue.performPending(pending, "parry", a.path)
assert(#rolls == 0)
queue.performPending(pending, "parry", independent.path)
assert(#rolls == 1 and rolls[1].sMode == "Independent")
queue.cancelPendingRoll(pending.path)
carry(second, 2)
assert(visible[a] and visible[b])
-- Simulate a click reaching the host before the displayed row refreshes.
second.carried = 0
queue.performPending(pending, "parry", b.path)
assert(#rolls == 1)
prompt.updatePrompt()
assert(not visible[a] and not visible[b] and visible[independent])
carry(second, 2)
queue.performPending(pending, "parry", b.path)
assert(#rolls == 2 and rolls[2].sMode == "B")
queue.cancelPendingRoll(pending.path)
WindowManagerGURPS4e.replaceHandlers(handlers, {})
assert(not next(watched))
print("PASS pending parries follow equipment changes and reject stale selections")

do
	pc.sType = "charsheet"
	local skill = DB.createChild(pc, "abilities.skilllist.id-001")
	skill.name, skill.level, skill.points = "Spear", 14, 4
	local field = DB.createChild(skill, "level")
	local meleeMode = DB.createChild(pc, "combat.meleecombatlist.spear.meleemodelist.thrust")
	local rangedMode = DB.createChild(pc, "combat.rangedcombatlist.spear.rangedmodelist.throw")
	meleeMode.skill, rangedMode.skill = "Spear, Throwing", "Spear -2, Throwing +1"
	local getStat, reads = ActorManagerGURPS4e.getStat, {}
	ActorManagerGURPS4e.getStat = function(actor, name)
		reads[name] = (reads[name] or 0) + 1
		return getStat(actor, name)
	end
	CharCombatManager.updateWeaponLevels(pc, "Spear")
	assert(meleeMode.level == 14 and rangedMode.level == 12)
	assert(reads.Spear == 1 and reads.Throwing == 1, "repeated skill scans across weapon modes")
	local throwing = DB.createChild(pc, "abilities.skilllist.id-002")
	throwing.name, throwing.level, throwing.points, skill.level, reads = "Throwing", 13, 4, 15, {}
	CharCombatManager.onWeaponSkillFieldChanged(field)
	assert(meleeMode.level == 15 and rangedMode.level == 14)
	assert(reads.Spear == 1 and reads.Throwing == 1)
	rangedMode.skill, rangedMode.level = "Throwing", 16
	skill.level = 17
	CharCombatManager.onWeaponSkillFieldChanged(field)
	assert(meleeMode.level == 17 and rangedMode.level == 16)
	CharCombatManager.onWeaponAttributeChanged(DB.createChild(pc, "attributes.intelligence"))
	assert(rangedMode.level == 16, "unrelated IQ edit reset manual Throwing level")
	ActorManagerGURPS4e.getStat = getStat
	print("PASS weapon modes share skill lookups within a refresh and see new and changed skills on the next update")
end
