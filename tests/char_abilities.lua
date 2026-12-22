-- Exercise ability levels, defaults and library drops against a tree of in-memory records.
local nodes, handlers = {}, {}
local function resolve(node, path, create)
	node = nodes[node] or node
	if type(node) == "string" then
		if not create then return nil end
		nodes[node] = { path = node, children = {} }
		node = nodes[node]
	end
	if (path or "") == "" then return node end
	if path:match("^%.+$") then
		for _ = 2, #path do node = node.parent end
		return node
	end
	for name in path:gmatch("[^.]+") do
		if not node then return nil end
		local child = node.path .. "." .. name
		if not nodes[child] and create then
			nodes[child] = { path = child, name = name, parent = node, children = {} }
			table.insert(node.children, nodes[child])
		end
		node = nodes[child]
	end
	return node
end
local function fire(node, event, ...)
	for _,handler in ipairs(handlers[event .. ":" .. node.path:gsub("id%-%d+", "*")] or {}) do handler(...) end
end
DB = {
	getChild = resolve,
	findNode = function(path) return nodes[path] end,
	getParent = function(node) return node.parent end,
	getName = function(node) return node.name end,
	getPath = function(node, name) return name and (node.path .. "." .. name) or node.path end,
	getChildList = function(node, path)
		local list = resolve(node, path)
		return { unpack(list and list.children or {}) }
	end,
	createChild = function(node, name) return resolve(node, name or string.format("id-%05d", #node.children + 1), true) end,
	getValue = function(node, path, default)
		local field = resolve(node, path)
		if field and field.value ~= nil then return field.value end
		return default
	end,
	setValue = function(node, path, _, value)
		local field = resolve(node, path, true)
		if field.value == value then return end
		field.value = value
		fire(field, "onUpdate", field)
	end,
	addHandler = function(path, event, fn)
		local key = event .. ":" .. path
		handlers[key] = handlers[key] or {}
		table.insert(handlers[key], fn)
	end,
}
local function delete(node)
	local list = node.parent
	for i,child in ipairs(list.children) do
		if child == node then table.remove(list.children, i) break end
	end
	nodes[node.path] = nil
	fire(list, "onChildDeleted", list, node.name)
end

Session = { IsHost = true }
ActorManager.isPC = function(node) return node.path:match("^charsheet") ~= nil end
ActorManager.isRecordType = function(node, kind) return node.path:match("^" .. kind) ~= nil end
ActorManager.getCreatureNode = function(node) return node end
CombatManager.resolveNode = function(node) return node end
resolve("charsheet", nil, true)
CharManager.onTabletopInit()
CharAbilityManager.onTabletopInit()

local function actor(path, dx)
	local node = resolve(path, nil, true)
	for name,value in pairs({ strength = 10, dexterity = dx, intelligence = 10, health = 10, will = 10, perception = 10 }) do
		DB.setValue(node, "attributes." .. name, "number", value)
	end
	return node
end
local function record(node, fields)
	for name,value in pairs(fields) do DB.setValue(node, name, type(value), value) end
	return node
end
local function add(node, list, fields)
	return record(DB.createChild(resolve(node, "abilities." .. list, true)), fields)
end
local function expect(node, level)
	local actual = DB.getValue(node, "level", 0)
	assert(actual == level, string.format("%s: expected %s, got %s", DB.getValue(node, "name", ""), level, actual))
end

do
	local pc = actor("charsheet.id-1", 12)
	local crossed = add(pc, "skilllist", { name = "Crossed", type = "IQ/A", defaults = "IQ-5, DX-3" })
	local named = add(pc, "skilllist", { name = "Named", type = "IQ/A", defaults = "Dexterity-3" })
	local technique = add(pc, "skilllist", { name = "Feint (Karate)", type = "Tech/A", defaults = "Karate, DX-2", points = 1 })
	local power = add(pc, "powerlist", { name = "Chi", defaults = "DX-3" })
	local other = add(pc, "otherlist", { name = "Combo", defaults = "DX-3" })
	local manual = add(pc, "skilllist", { name = "Manual" })
	DB.setValue(manual, "level", "number", 14)
	for _,node in ipairs({ crossed, named, power, other }) do expect(node, 9) end
	expect(technique, 11)
	DB.setValue(pc, "attributes.dexterity", "number", 15)
	for _,node in ipairs({ crossed, named, power, other }) do expect(node, 12) end
	expect(technique, 14)
	expect(manual, 14)
	print("PASS attribute changes refresh abilities that default to the attribute and leave manual levels alone")
end

do
	local pc = actor("charsheet.id-2", 12)
	local karate = add(pc, "skilllist", { name = "Karate", type = "DX/H", points = 4 })
	local dependents = {
		add(pc, "skilllist", { name = "Arm Lock", type = "Tech/A", defaults = "Karate-2", points = 1 }),
		add(pc, "powerlist", { name = "Chi", defaults = "Karate-1" }),
		add(pc, "otherlist", { name = "Combo", defaults = "Karate-1" }),
	}
	local unrelated = add(pc, "powerlist", { name = "Unrelated", defaults = "Judo" })
	DB.setValue(unrelated, "level", "number", 12)
	local function expectAll(level)
		for _,node in ipairs(dependents) do expect(node, level) end
	end
	expect(karate, 12)
	expectAll(11)
	DB.setValue(karate, "points", "number", 20)
	expect(karate, 16)
	expectAll(15)
	DB.setValue(karate, "name", "string", "Boxing")
	expectAll(0)
	DB.setValue(karate, "name", "string", "Karate")
	expectAll(15)
	delete(karate)
	expectAll(0)
	expect(unrelated, 12)
	print("PASS changing, renaming or deleting a skill refreshes dependent skills, powers and other abilities only")
end

do
	local npc, pc = actor("npc.id-1", 12), actor("charsheet.id-3", 12)
	local library = resolve("ability", nil, true)
	local function drop(target, list, fields)
		assert(CharAbilityManager.addAbility(target, record(DB.createChild(library), fields)))
		local children = DB.getChildList(target, "abilities." .. list)
		return children[#children]
	end
	local feint = { name = "Feint (Karate)", type = "Skill", skilltype = "Tech/A", skilldefault = "Karate, DX-2" }
	expect(drop(npc, "abilitieslist", feint), 11)
	expect(drop(pc, "skilllist", feint), 11)
	add(npc, "abilitieslist", { name = "Karate", level = 14 })
	expect(drop(npc, "abilitieslist", feint), 15)
	expect(drop(npc, "abilitieslist", { name = "Chi", type = "Power", powerskill = "Tech/H", powerdefault = "Karate-3" }), 11)
	expect(drop(npc, "abilitieslist", { name = "Combo", type = "Other", otherlevel = 8, otherdefault = "Karate-4" }), 10)
	expect(drop(npc, "abilitieslist", { name = "Fixed", type = "Other", otherlevel = 13 }), 13)
	expect(drop(npc, "abilitieslist", { name = "Stealth", type = "Skill", skilltype = "DX/A", skilldefault = "DX-5, IQ-5" }), 11)
	expect(drop(npc, "abilitieslist", { name = "Light", type = "Spell", spelltype = "IQ/H" }), 8)
	print("PASS library abilities dropped on an NPC use their defaults and the NPC's own abilities")
end

for name,view in pairs(LibraryDataGURPS4e.aListViews.ability) do
	for _,column in ipairs(view.aColumns) do
		assert(abilityFields[column.sName], name .. " list has no record field for column " .. column.sName)
	end
end
print("PASS ability list columns match the library record fields")
