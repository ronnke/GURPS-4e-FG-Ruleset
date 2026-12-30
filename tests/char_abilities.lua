-- Exercise ability levels, defaults and library drops against a tree of in-memory records.
local nodes, handlers, registered = {}, {}, {}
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
		assert(not registered[key], "a manager registered two handlers for " .. key)
		registered[key] = true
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
ActorManager.resolveActor = function(v) return v.sType and v or { sType = v.path:match("^%a+"), sCreatureNode = v.path } end
CombatManager.resolveNode = function(node) return node end
resolve("charsheet", nil, true)
local function start(manager)
	registered = {}
	manager.onTabletopInit()
end
start(CharManager)
start(CharAbilityManager)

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
	add(pc, "skilllist", {name="TK", type="DX/H", points=4})
	local short = add(pc, "skilllist", {name="Lock", type="Tech/A", defaults="TK-1", points=1})
	expect(short, 12)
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
	expect(short, 15)
	print("PASS techniques follow two-letter base skills")
	expect(manual, 14)
	print("PASS attribute changes refresh abilities that default to the attribute and leave manual levels alone")

	local getValue, reads = DB.getValue, 0
	DB.getValue = function(node, path, ...)
		if path == "name" then reads = reads + 1 end
		return getValue(node, path, ...)
	end
	DB.setValue(named, "defaults", "string", "Judo-1, Boxing-2, Brawling-3, TK-1, Karate-4, DX-3")
	DB.getValue = getValue
	expect(named, 14)
	assert(reads < 20, "the names of the 8 abilities were read again for each default: " .. reads)
	print("PASS the defaults of an ability are found in one pass over the character's abilities")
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
	local pc = actor("charsheet.id-10", 12)
	DB.setValue(pc, "attributes.intelligence", "number", 11)
	ActionAbility.onInit()
	local oldApply, filters = ActionsManagerGURPS4e.applyEffectModifiers, nil
	ActionsManagerGURPS4e.applyEffectModifiers = function(_, _, _, _, tDescriptors) filters = table.concat(tDescriptors, ",") end
	local function getFilters(node, attribute)
		ActionAbility.applyEffects(pc, nil, ActionAbility.getRoll("SKILL", DB.getValue(node, "name"), 12, DB.getPath(node), attribute))
		return filters
	end
	add(pc, "skilllist", { name = "Karate", type = "DX/H", points = 4 })
	add(pc, "skilllist", { name = "Swimming", type = "HT/E", points = 4 })
	add(pc, "powerlist", { name = "Telekinesis", type = "Will/H", points = 4 })
	local feint = add(pc, "skilllist", { name = "Feint", type = "Tech/A", defaults = "Karate, IQ-9", points = 2 })
	for _,case in ipairs({
		{ "Tech/A", "Feint-1", ",DX" }, { "Technique/Hard", "Karate-2", ",DX" }, { "Tech/H", "Swimming-1", ",HT" }, { "Tech/H", "POWER: Telekinesis", ",Will" },
		{ "Tech/A", "Karate-9, IQ-2", ",IQ" }, { "Tech/A", "IQ-2, DX-3", ",IQ" }, { "Tech/A", "DX-3, IQ-2", ",DX" }, { "Tech/A", "Judo-2", "" }, { "Tech/A", "", "" }, { "DX/A", "IQ-5", ",DX" },
	}) do
		local node = add(pc, "skilllist", { name = "Any", type = case[1], defaults = case[2], points = 1 })
		assert(getFilters(node) == "skill," .. case[1]:match("^%a+") .. case[3], case[2] .. ": " .. filters)
		delete(node)
	end
	assert(getFilters(feint, "IQ") == "skill,IQ", "a relative skill roll uses only the attribute it was dropped on")
	DB.setValue(feint, "defaults", "string", "Sweep")
	local sweep = add(pc, "skilllist", { name = "Sweep", type = "Tech/A", defaults = "Feint", points = 1 })
	assert(getFilters(sweep) == "skill,Tech", "techniques based on each other have no attribute")
	print("PASS effects see the attribute behind a technique, through other techniques and with its best default")

	local word
	ActionsManagerGURPS4e.applyEffectModifiers = function(_, _, _, _, tDescriptors) word = tDescriptors[3] end
	local function getAttackWord(node, skill)
		local mode = record(DB.createChild(resolve(node, "combat.meleecombatlist.id-1.meleemodelist", true)), { name = "Any", skill = skill })
		ActionsManagerGURPS4e.applyAttackEffects(node, nil, { sNode = DB.getPath(mode) }, "melee")
		return word
	end
	add(pc, "skilllist", { name = "Arm Lock", type = "Tech/A", defaults = "Karate", points = 1 })
	add(pc, "powerlist", { name = "Bolt", type = "IQ/H", points = 4 })
	add(pc, "otherlist", { name = "Breath", otherlevel = 13 })
	for skill,attribute in pairs({
		["Karate"] = "DX", ["Swimming"] = "HT", ["Bolt"] = "IQ", ["Telekinesis"] = "Will", ["Arm Lock"] = "DX", ["ST"] = "ST", ["Per-1"] = "Per",
		["Swimming-9, DX-5"] = "DX", ["Breath"] = "DX", ["Missing"] = "DX", [""] = "DX",
	}) do
		assert(getAttackWord(pc, skill) == attribute, skill .. ": " .. word)
	end
	local npc = actor("npc.id-10", 12)
	add(npc, "abilitieslist", { name = "Bite", level = 14 })
	assert(getAttackWord(npc, "Bite") == "DX" and getAttackWord(npc, "HT") == "HT")
	ActionsManagerGURPS4e.applyAttackEffects(pc, nil, {}, "melee")
	assert(word == "DX")
	ActionsManagerGURPS4e.applyEffectModifiers = oldApply
	print("PASS effects see the attribute behind an attack's skill, and DX when the sheet does not say")
end

do
	local pc = actor("charsheet.id-4", 10)
	add(pc, "skilllist", { name = "Broadsword", type = "DX/A", points = 8 })
	local force = add(pc, "skilllist", { name = "Force Sword", type = "DX/A", defaults = "Broadsword-1" })
	local knife = add(pc, "skilllist", { name = "Knife", type = "DX/E", defaults = "DX-4, Force Sword-3" })
	expect(force, 11)
	expect(knife, 6)
	DB.setValue(force, "points", "number", 1)
	expect(force, 11)
	expect(knife, 8)
	DB.setValue(force, "points", "number", 0)
	expect(knife, 6)
	DB.setValue(force, "points_adj", "number", 1)
	expect(knife, 8)

	local first = add(pc, "skilllist", { name = "Axe", type = "DX/A", points = 4, defaults = "Mace-2" })
	local second = add(pc, "skilllist", { name = "Mace", type = "DX/A", points = 4, defaults = "Axe-2" })
	for _,node in ipairs({ first, second }) do
		DB.setValue(node, "points", "number", 1)
		expect(node, 10)
		DB.setValue(node, "points", "number", 4)
	end
	print("PASS gaining or losing the first point refreshes skills that default to the changed skill")
end

do
	local pc = actor("charsheet.id-15", 12)
	local broadsword = add(pc, "skilllist", { name = "Broadsword", type = "DX/A", points = 20 })
	add(pc, "skilllist", { name = "Combat Art or Sport", type = "DX/A", points = 20 })
	local short = add(pc, "skilllist", { name = "Shortsword", type = "DX/A" })
	for _,defaults in ipairs({
		"DX-5, Broadsword-2", "DX-5 or Broadsword-2", "Broadsword-2 or DX-5", "DX-5, or Broadsword-2", "DX-5, Judo-1, or Broadsword-2.",
		"Broadsword-2.", "Broadsword-2.*", "Combat Art or Sport-2",
	}) do
		DB.setValue(short, "defaults", "string", defaults)
		expect(short, 15)
		assert(CharCombatManager.getWeaponSkillLevel(pc, defaults) == 15, defaults)
	end
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Brawling or Broadsword") == 17)
	DB.setValue(short, "defaults", "string", "DX-5 or Broadsword-2.")
	DB.setValue(broadsword, "points", "number", 24)
	expect(short, 16)
	print("PASS defaults copied from the book with the word or, a final period or an asterisk count")
end

do
	local pc = actor("charsheet.id-16", 12)
	record(pc, { ["attributes.swing"] = "1d", ["attributes.move"] = "5" })
	local dodge = add(pc, "skilllist", { name = "Sidestep", type = "DX/A", defaults = "Move-2, Swing-2, DX-5" })
	expect(dodge, 7)
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Swing") == nil and CharCombatManager.getWeaponSkillLevel(pc, "Move") == nil)
	add(pc, "skilllist", { name = "Swing", type = "DX/E", points = 4 })
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Swing") == 14)
	DB.setValue(dodge, "defaults", "string", "Swing-2")
	expect(dodge, 12)
	print("PASS a default or weapon skill named Swing or Move is an ability and not a field of the sheet")
end

do
	local pc = actor("charsheet.id-5", 10)
	local karate = add(pc, "skilllist", { name = "Karate", type = "DX/H", defaults = "DX-1", points = 4 })
	local kick = add(pc, "skilllist", { name = "Kicking", type = "Tech/H", defaults = "Karate-2" })
	local boxing = add(pc, "skilllist", { name = "Boxing", type = "DX/A", defaults = "Karate-3" })
	expect(kick, 8)
	expect(boxing, 7)
	for _,case in ipairs({ { 4, -4 }, { 4, -8 }, { -1, 1 }, { 0, 0 } }) do
		DB.setValue(karate, "points", "number", case[1])
		DB.setValue(karate, "points_adj", "number", case[2])
		expect(kick, 0)
		expect(boxing, 0)
	end
	DB.setValue(karate, "points_adj", "number", 4)
	expect(kick, 8)
	print("PASS a skill whose points are adjusted down to 0 gives no default (B173)")

	add(pc, "skilllist", { name = "Judo", type = "DX/H", points = 8 })
	local arm = add(pc, "skilllist", { name = "Arm Lock", type = "Tech/A", defaults = "Judo, Wrestling" })
	local finger = add(pc, "skilllist", { name = "Finger Lock", type = "Tech/H", defaults = "Arm Lock-3" })
	expect(arm, 11)
	expect(finger, 8)
	DB.setValue(arm, "points", "number", 2)
	expect(finger, 10)
	DB.setValue(arm, "points", "number", 0)
	DB.setValue(arm, "defaults", "string", "Wrestling")
	expect(arm, 0)
	expect(finger, 0)
	DB.setValue(arm, "type", "string", "DX/A")
	DB.setValue(arm, "defaults", "string", "Judo")
	expect(arm, 11)
	expect(finger, 0)
	DB.setValue(arm, "type", "string", "Tech/A")
	expect(arm, 11)
	expect(finger, 8)
	DB.setValue(arm, "type", "string", "DX/A")
	expect(finger, 0)
	print("PASS a technique known at default gives a default to another technique (B232)")
end

do
	local pc = actor("charsheet.id-14", 12)
	add(pc, "skilllist", { name = "Broadsword", type = "DX/A", points = 8 })
	add(pc, "skilllist", { name = "Swimming", type = "HT/E", points = 8 })
	local field, desc, target = campaign_rollable, nil, nil
	field.rollable_attribute, field.stat, field.getValue = true, { "IQ" }, function() return 10 end
	local oldRoll = ActionAbility.performRelativeSkillRoll
	ActionAbility.performRelativeSkillRoll = function(_, _, sDesc, nTarget) desc, target = sDesc, nTarget end
	for _,case in ipairs({
		-- Broadsword is DX+2, Swimming is HT+3. Type, defaults, points, level and the roll on IQ 10
		{ "DX/A", "", 8, 14, "IQ+2", 12 }, { "DX/A", "Broadsword-4", 0, 10, "IQ-2", 8 }, { "DX/H", "", 1, 10, "IQ-2", 8 },
		{ "Tech/H", "Broadsword", 4, 17, "IQ+5", 15 }, { "Tech/H", "Broadsword-1", 0, 13, "IQ+1", 11 }, { "Tech/A", "Swimming-1, DX-5", 1, 13, "IQ+3", 13 },
		{ "Tech/A", "DX-2", 1, 11, "IQ-1", 9 }, { "Tech/A", "Unknown", 1, 0, "IQ+0", 10 }, { "", "DX-2", 0, 10, "IQ+0", 10 },
	}) do
		local node = add(pc, "skilllist", { name = "Any", type = case[1], defaults = case[2], points = case[3] })
		expect(node, case[4])
		field.onDrop(0, 0, { getDescription = function() return "[SKILL]" end, getDatabaseNode = function() return node end })
		assert(desc == "Any [" .. case[5] .. "]" and target == case[6], string.format("%s %s: %s against %d", case[1], case[2], desc, target))
		delete(node)
	end
	ActionAbility.performRelativeSkillRoll = oldRoll
	print("PASS a skill or technique dropped on another attribute adds its level above its controlling attribute (B172)")
end

do
	local pc = actor("charsheet.id-5", 10)
	DB.setValue(pc, "attributes.intelligence", "number", 16)
	local driving = add(pc, "skilllist", { name = "Driving", type = "DX/A", defaults = "DX-5, IQ-5" })
	for _,case in ipairs({ { 0, 11 }, { 1, 11 }, { 2, 11 }, { 4, 12 }, { 8, 13 } }) do
		DB.setValue(driving, "points", "number", case[1])
		expect(driving, case[2])
	end
	assert(DB.getValue(driving, "basis") == "Attribute")
	print("PASS points raise a skill from its best attribute default and never lower it")
end

do
	for i,list in ipairs({ "powerlist", "spelllist", "otherlist" }) do
		local prefix = ({ "POWER: ", "spell:", "Other : " })[i]
		local pc = actor("charsheet.id-6" .. i, 10)
		local source = add(pc, list, { name = "Telekinesis", type = "IQ/H", points = 4, otherlevel = 10 })
		local technique = add(pc, "skilllist", { name = "Grip", type = "Tech/H", defaults = prefix .. "Telekinesis-4" })
		expect(technique, 6)
		if list == "otherlist" then
			DB.setValue(source, "otherlevel", "number", 11)
		else
			DB.setValue(source, "points", "number", 8)
		end
		expect(technique, 7)
		DB.setValue(source, "name", "string", "Levitation")
		expect(technique, 0)
		DB.setValue(source, "name", "string", "Telekinesis")
		expect(technique, 7)
		delete(source)
		expect(technique, 0)
	end
	print("PASS abilities that default to a power, spell or other ability follow its level, name and deletion")
end

do
	local pc = actor("charsheet.id-11", 11)
	DB.setValue(pc, "attributes.intelligence", "number", 14)
	local spell = add(pc, "spelllist", { name = "Shield", type = "IQ/H", points = 8 })
	local buckler = add(pc, "skilllist", { name = "Shield (Buckler)", type = "DX/E", defaults = "Shield-2, DX-4", points = 4 })
	expect(spell, 15)
	expect(buckler, 13)
	assert(DB.getValue(buckler, "basis") == "Attribute")
	DB.setValue(spell, "points", "number", 20)
	expect(buckler, 13)
	local shield = add(pc, "skilllist", { name = "Shield", type = "DX/E", points = 20 })
	expect(shield, 17)
	expect(buckler, 16)
	assert(DB.getValue(buckler, "basis") == "Shield")
	print("PASS a skill defaults to a skill and not to a spell with the same name")
end

do
	local pc = actor("charsheet.id-12", 10)
	local levels = {
		skilllist = add(pc, "skilllist", { name = "Guard", type = "DX/E", points = 1 }),
		spelllist = add(pc, "spelllist", { name = "Guard", type = "IQ/H", points = 20 }),
		powerlist = add(pc, "powerlist", { name = "Guard", type = "IQ/H", points = 8 }),
		otherlist = add(pc, "otherlist", { name = "Guard", otherlevel = 13, points = 1 }),
	}
	local users = {
		skill = add(pc, "skilllist", { name = "Block", type = "DX/E" }), technique = add(pc, "skilllist", { name = "Feint", type = "Tech/H" }),
		power = add(pc, "powerlist", { name = "Ward", type = "IQ/H" }), other = add(pc, "otherlist", { name = "Trick" }),
	}
	local function check(reference, expected)
		for user,node in pairs(users) do
			DB.setValue(node, "defaults", "string", reference .. "-1")
			assert(DB.getValue(node, "level") == (expected[user] or expected.all), string.format("%s: %s %s", reference, user, DB.getValue(node, "level")))
		end
		assert(CharCombatManager.getWeaponSkillLevel(pc, reference) == (expected.weapon or expected.all + 1), reference)
	end
	check("SKILL: Guard", { all = 9 })
	check("SPELL: Guard", { all = 13 })
	check("power:Guard", { all = 10 })
	check("Other : Guard", { all = 12 })
	-- Without a prefix, the first kind that can be used and has the name counts, whatever its level
	check("Guard", { all = 9 })
	DB.setValue(levels.skilllist, "name", "string", "Gone")
	check("Guard", { skill = 0, technique = 0, power = 10, other = 13, weapon = 14 })
	DB.setValue(levels.spelllist, "name", "string", "Gone")
	check("Guard", { skill = 0, technique = 0, power = 10, other = 10, weapon = 11 })
	DB.setValue(levels.powerlist, "name", "string", "Gone")
	check("Guard", { skill = 0, technique = 0, power = 0, other = 12, weapon = 13 })
	print("PASS a default uses the kinds of ability its list allows, a weapon uses any kind, and a prefix picks one kind")
end

do
	local pc = actor("charsheet.id-17", 10)
	add(pc, "skilllist", { name = "Shield", type = "DX/E" })
	add(pc, "spelllist", { name = "Shield", type = "IQ/H", points = 24 })
	local buckler = add(pc, "skilllist", { name = "Buckler", type = "DX/E", defaults = "Shield-2" })
	expect(buckler, 0)
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Shield-2, DX-4") == 6, "an untrained skill hides the spell")
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Shield-2, SPELL: Shield-5, DX-4") == 10, "the best entry counts")
	assert(CharCombatManager.getWeaponSkillLevel(pc, "SKILL: Axe or DX-4") == 6)
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Combat: Shield") == nil, "only the four kinds are prefixes")

	add(pc, "skilllist", { name = "Will", type = "DX/E", points = 20 })
	DB.setValue(pc, "attributes.will", "number", 18)
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Will") == 16, "a weapon uses an attribute after every ability")
	DB.setValue(buckler, "defaults", "string", "Will-5")
	expect(buckler, 13)
	DB.setValue(buckler, "defaults", "string", "SKILL: Will-5")
	expect(buckler, 11)
	print("PASS the first kind with the name counts even without points, and a default uses an attribute before an ability")
end

do
	local pc = actor("charsheet.id-18", 10)
	local spell = add(pc, "spelllist", { name = "Shield", type = "IQ/H", points = 8 })
	local function weapon(skill)
		return record(DB.createChild(resolve(pc, "combat.meleecombatlist.id-1.meleemodelist", true)), { name = "Bash", skill = skill })
	end
	local bash, blast, any = weapon("SKILL: Shield"), weapon("SPELL: Shield"), weapon("Shield")
	local function check(...)
		for i,mode in ipairs({ bash, blast, any }) do assert(DB.getValue(mode, "level", 0) == select(i, ...), DB.getValue(mode, "skill")) end
	end
	for _,mode in ipairs({ bash, blast, any }) do CharCombatManager.onModeSkillChanged(DB.getChild(mode, "skill")) end
	check(0, 11, 11)
	local shield = add(pc, "skilllist", { name = "Shield", type = "DX/E", points = 4 })
	CharCombatManager.updateWeaponLevels(pc, "Shield")
	check(12, 11, 12)
	DB.setValue(spell, "points", "number", 24)
	DB.setValue(shield, "points", "number", 8)
	CharCombatManager.updateWeaponLevels(pc, "Shield")
	check(13, 15, 13)
	local _, name, stat = CharCombatManager.getWeaponSkillLevel(pc, "SPELL: Shield")
	assert(name == "Shield" and stat.node == spell, "effects see the name without its prefix")
	print("PASS a weapon follows the Shield skill before the spell, and a prefix picks either")
end

do
	local pc = actor("charsheet.id-13", 10)
	add(pc, "spelllist", { name = "Shield", type = "IQ/H", points = 1 })
	local buckler = add(pc, "powerlist", { name = "Buckler", type = "DX/E", points = 20 })
	add(pc, "powerlist", { name = "Shield", type = "IQ/H", defaults = "Buckler", points = 1 })
	local grip = add(pc, "powerlist", { name = "Grip", type = "DX/E", defaults = "Shield", points = 1 })
	expect(grip, 16)
	DB.setValue(buckler, "defaults", "string", "Grip")
	expect(grip, 16)
	assert(DB.getValue(buckler, "basis") == "Attribute")
	print("PASS a spell does not hide a loop of defaults through a power with the same name")
end

do
	local pc = actor("charsheet.id-19", 10)
	add(pc, "spelllist", { name = "Shield", type = "IQ/H", points = 20 })
	local buckler = add(pc, "skilllist", { name = "Buckler", type = "DX/E", defaults = "SPELL: Shield-2, DX-4", points = 4 })
	local shield = add(pc, "skilllist", { name = "Shield", type = "DX/E", defaults = "Buckler-2, DX-4" })
	expect(buckler, 13)
	expect(shield, 11)

	add(pc, "spelllist", { name = "Fireball", type = "IQ/H", points = 8 })
	local power = add(pc, "powerlist", { name = "Fireball", type = "Will/H", defaults = "Fireball-1", points = 1 })
	expect(power, 8)
	DB.setValue(power, "defaults", "string", "SPELL: Fireball-1")
	expect(power, 10)
	assert(DB.getValue(power, "basis") == "SPELL: Fireball")
	print("PASS abilities of different kinds that share a name do not look like a loop of defaults, and none defaults to itself")
end

do
	local pc = actor("charsheet.id-20", 11)
	DB.setValue(pc, "attributes.intelligence", "number", 10)
	add(pc, "skilllist", { name = "Shield", type = "DX/A", points = 8, defaults = "Shield-3" })
	add(pc, "powerlist", { name = "Shield", type = "IQ/H", points = 20, defaults = "POWER: Shield-2" })
	expect(add(pc, "powerlist", { name = "Shield", type = "DX/A", points = 4, defaults = "SKILL: Shield-2" }), 12)
	print("PASS abilities that share a name and default to it settle")
end

do
	local pc = actor("charsheet.id-21", 10)
	local fire = add(pc, "powerlist", { name = "Power: Fire", type = "IQ/H", points = 8 })
	local bolt = add(pc, "skilllist", { name = "Bolt", type = "DX/H", defaults = "Power: Fire-2" })
	expect(bolt, 9)
	DB.setValue(fire, "points", "number", 12)
	expect(bolt, 10)
	assert(select(2, CharCombatManager.getWeaponSkillLevel(pc, "Power: Fire")) == "Power: Fire")

	add(pc, "skilllist", { name = "Power: Blow", type = "DX/E", points = 8 })
	DB.setValue(bolt, "defaults", "string", "Power: Blow-2")
	expect(bolt, 11)
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Power: Blow") == 13)
	add(pc, "powerlist", { name = "Blow", type = "IQ/H", points = 4 })
	assert(CharCombatManager.getWeaponSkillLevel(pc, "Power: Blow") == 10, "a prefix picks its kind before a name that starts with it")

	local orc = actor("npc.id-19", 10)
	add(orc, "abilitieslist", { name = "Shield", level = 13 })
	add(orc, "abilitieslist", { name = "Spell: Fireball", level = 14 })
	for reference,level in pairs({ ["Shield"] = 13, ["SKILL: Shield-2"] = 11, ["Spell: Fireball"] = 14 }) do
		assert(CharCombatManager.getWeaponSkillLevel(orc, reference) == level, reference)
	end
	print("PASS a prefix finds an ability whose own name starts with it, and an NPC's abilities, which have no kind")
end

do
	local names = { "Alpha", "Bravo", "Charlie", "Delta" }
	math.randomseed(4)
	for i = 1, 60 do
		local pc = actor("charsheet.id-7" .. i, 10)
		local skills = {}
		for _,name in ipairs(names) do
			local defaults = {}
			for _,other in ipairs(names) do
				if other ~= name then table.insert(defaults, other .. "-" .. math.random(1, 4)) end
			end
			table.insert(skills, add(pc, "skilllist", { name = name, type = "DX/A", defaults = table.concat(defaults, ", ") }))
		end
		for _ = 1, 40 do
			DB.setValue(skills[math.random(#skills)], "points", "number", math.random(0, 5) * 4)
		end
	end
	print("PASS skills that all default to each other settle after every change")
end

do
	local names = { "Alpha", "Bravo", "Charlie", "Delta" }
	local lists, prefixes = { "skilllist", "powerlist", "otherlist" }, { "SKILL: ", "POWER: ", "OTHER: " }
	math.randomseed(5)
	for i = 1, 60 do
		local pc = actor("charsheet.id-9" .. i, 10)
		local abilities, kinds = {}, {}
		for _,name in ipairs(names) do kinds[name] = math.random(#lists) end
		for _,name in ipairs(names) do
			local defaults = {}
			for _,other in ipairs(names) do
				if other ~= name then table.insert(defaults, prefixes[kinds[other]] .. other .. "-" .. math.random(1, 4)) end
			end
			local fields = { name = name, points = 4, defaults = table.concat(defaults, ", ") }
			local list = lists[kinds[name]]
			if list == "otherlist" then
				fields.otherlevel = math.random(5, 15)
			elseif math.random(2) == 1 then
				fields.type = "DX/A"
			end
			table.insert(abilities, add(pc, list, fields))
		end
		for _ = 1, 40 do
			DB.setValue(abilities[math.random(#abilities)], "points", "number", math.random(0, 5) * 4)
		end
	end

	local pc = actor("charsheet.id-90", 12)
	local skill = add(pc, "skilllist", { name = "Staff", type = "DX/A", points = 20, defaults = "OTHER: Omega-2" })
	local other = add(pc, "otherlist", { name = "Omega", points = 1, otherlevel = 10, defaults = "Staff-2" })
	expect(skill, 17)
	expect(other, 15)
	DB.setValue(skill, "points", "number", 24)
	expect(skill, 18)
	expect(other, 16)
	DB.setValue(other, "otherlevel", "number", 18)
	expect(other, 18)
	print("PASS skills, powers and other abilities that default to each other settle after every change")
end

local function legacy(pc, list, fields)
	local node = add(pc, list, {})
	for name,value in pairs(fields) do resolve(node, name, true).value = value end
	return node
end

do
	for i,list in ipairs({ "skilllist", "powerlist" }) do
		for j,type in ipairs({ "DX/A", "" }) do
			local pc = actor("charsheet.id-8" .. i .. j, 12)
			local sources = {
				legacy(pc, list, { name = "Broadsword", type = "DX/A", points = 4, level = 14 }),
				legacy(pc, list, { name = "Shortsword", type = type, points = 2, level = 14, defaults = "DX-5, Broadsword-2" }),
				legacy(pc, list, { name = "Knife", type = type, points = 2, level = 13, defaults = "Shortsword-2" }),
			}
			local others = {
				legacy(pc, "otherlist", { name = "Raised", points = 1, level = 8, defaults = "Broadsword-1" }),
				legacy(pc, "otherlist", { name = "Fixed", points = 1, level = 15, defaults = "Raised-3" }),
			}
			VersionManagerGURPS4e.migrateChar9(pc)
			VersionManagerGURPS4e.migrateChar10(pc)
			for k,level in ipairs({ 14, 14, 13 }) do expect(sources[k], level) end
			expect(others[1], 13)
			expect(others[2], 15)
		end
	end
	print("PASS abilities that default to each other keep their levels through migration")
end

do
	local pc = actor("charsheet.id-8", 10)
	local rows = {
		[legacy(pc, "powerlist", { name = "Telekinesis", type = "IQ/H", points = 4, level = 10 })] = { 0, 14 },
		[legacy(pc, "powerlist", { name = "Strong", type = "IQ/H", points = 4, level = 13 })] = { 3, 17 },
		[legacy(pc, "powerlist", { name = "Defaulted", defaults = "IQ-2", level = 9 })] = { 1, 9 },
		[legacy(pc, "powerlist", { name = "Untyped", level = 14 })] = { 14, 14 },
		[legacy(pc, "powerlist", { name = "Unset", type = "IQ/H", points = 4 })] = { 0, 14 },
		[legacy(pc, "skilllist", { name = "Boating", level = 14 })] = { 14, 14 },
		[legacy(pc, "skilllist", { name = "Rowing", type = "Unknown", defaults = "DX-4", level = 8 })] = { 2, 8 },
		[legacy(pc, "spelllist", { name = "Light", type = "Special", level = 13 })] = { 13, 13 },
	}
	VersionManagerGURPS4e.migrateChar9(pc)
	VersionManagerGURPS4e.migrateChar10(pc)
	for node,expected in pairs(rows) do
		assert(DB.getValue(node, "level_adj", 0) == expected[1], DB.getValue(node, "name"))
		DB.setValue(node, "points", "number", 20)
		expect(node, expected[2])
	end
	print("PASS older powers, skills and spells keep their level through migration and later point changes")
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

do
	local pc = actor("charsheet.id-11", 12)
	local imported = legacy(pc, "skilllist", { name = "Boating", level = 14 })
	local typed = legacy(pc, "skilllist", { name = "Karate", type = "DX/H", points = 4, level = 12 })
	Session.RulesetName = "GURPS"
	DB.getImportRulesetVersion = function() return nil, nil, { GURPS = 12 } end
	VersionManagerGURPS4e.onCharImport(pc)
	assert(DB.getValue(imported, "level_adj") == 14 and DB.getValue(typed, "level_adj", 0) == 0)
	DB.setValue(imported, "name", "string", "Sailing")
	expect(imported, 14)

	local alpha = add(pc, "skilllist", { name = "Alpha", points = 1, level_adj = 3 })
	local beta = add(pc, "skilllist", { name = "Beta", points = 1, level_adj = 3, defaults = "Alpha-2" })
	DB.setValue(alpha, "defaults", "string", "Beta-2")
	expect(beta, DB.getValue(alpha, "level") + 1)
	print("PASS imported untyped skills keep their level and untyped skills that default to each other settle")
end

do
	local npc = actor("npc.id-2", 12)
	for i,name in ipairs({ "Sword!", "Gun!/TL8", "Fist! (Karate)", "Drive!/TL8 (Any)" }) do
		assert(CharAbilityManager.addAbility(npc, record(DB.createChild(resolve("ability", nil, true)),
			{ name = name, type = "Skill", skilltype = "DX/VH" })))
		expect(DB.getChildList(npc, "abilities.abilitieslist")[i], 9)
	end

	local tall = actor("npc.id-3", 22)
	assert(CharCombatManager.getWeaponSkillLevel(tall, "DX-5") == 15)
	assert(CharCombatManager.getWeaponSkillLevel(tall, "DX") == 22)
	expect(add(actor("charsheet.id-12", 22), "skilllist", { name = "Stealth", type = "DX/A", points = 0, defaults = "DX-5" }), 15)
	print("PASS wildcard skills arrive at their lowest bought level, and weapon and skill defaults follow the Rule of 20")
end

do
	assert(CharCombatManager.getRangeForST(11, "x0.5/x1") == "5/11")
	assert(CharCombatManager.getRangeForST(10, "x1.1") == "11")
	assert(CharCombatManager.getRangeForST(10, "×15/×20") == "150/200")

	local pc = actor("charsheet.id-12", 12)
	CharInventoryManager = { registerFieldUpdateCallback = function() end }
	RecordDataManager = { getIDState = function() return true end }
	start(CharCombatManager)
	local item = record(DB.createChild(resolve(pc, "inventorylist", true)),
		{ name = "Bow", damage = "thr imp", acc = "2+1", range = "x15/x20", skill = "Bow" })
	assert(CharCombatManager.addRangedEntry(pc, item, true))
	local entry = DB.getChildList(pc, "combat.rangedcombatlist")[1]
	local mode, bonus = DB.getChildList(entry, "rangedmodelist")[1], DB.getChildList(entry, "modifierlist")[1]
	assert(DB.getValue(mode, "acc") == 2 and DB.getValue(bonus, "name") == "Bonus Acc" and DB.getValue(bonus, "modifier") == 1)
	assert(DB.getValue(mode, "range") == "150/200")
	DB.setValue(pc, "attributes.strength", "number", 12)
	CharCombatManager.updateWeaponRanges(pc)
	assert(DB.getValue(mode, "range") == "180/240")
	DB.setValue(mode, "range", "string", "100/200")
	DB.setValue(pc, "attributes.strength", "number", 14)
	CharCombatManager.updateWeaponRanges(pc)
	assert(DB.getValue(mode, "range") == "100/200")
	print("PASS ST ranges round down, accept a printed ×, follow ST until edited by hand and plain items keep their Bonus Acc")
end

do
	local enc = CharEncumbranceManagerGURPS4e
	assert(enc.formatWeight(1002530) == "1002530" and enc.formatWeight(20.9) == "20.9" and enc.formatWeight(29) == "29")

	local slow = actor("charsheet.id-13", 10)
	enc.updateEncumbranceLevel = function() end
	DB.setValue(slow, "attributes.basicspeed", "string", "0.75")
	DB.setValue(slow, "attributes.basicmove", "string", "1")
	enc.restoreMissingLevels(slow)
	for level,dodge in ipairs({ 2, 1, 1, 1 }) do
		assert(DB.getValue(slow, "encumbrance.enc" .. level .. "_dodge") == dodge)
	end

	local load
	CharEncumbranceManager = {
		calcDefaultInventoryEncumbrance = function() return 20.9 end,
		calcDefaultCurrencyEncumbrance = function() return 0 end,
		setDefaultEncumbranceValue = function(_, value) load = value end,
	}
	enc.calcEncumbrance(slow)
	assert(load == 20.9)
	print("PASS encumbrance keeps fractions of a pound, large limits and a Dodge of at least 1")
end

do
	local actors = ActorManagerGURPS4e
	local ct, bHalved = resolve("combattracker.list.id-1", nil, true), true
	local move = resolve(ct, "attributes.move", true)
	ActorManager.resolveActor = function(node) return node end
	EffectQueryManagerGURPS4e.getEffectMove = function(_, base) return tostring(math.ceil(base / 2)), bHalved end
	DB.addHandler("combattracker.list.*.attributes.move", "onUpdate", actors.onCTMoveChanged)
	DB.setValue(move, "", "string", "5")
	assert(DB.getValue(ct, "attributes.move") == "3" and DB.getValue(ct, "basemove") == "5")
	DB.setValue(move, "", "string", "7")
	assert(DB.getValue(ct, "attributes.move") == "4" and DB.getValue(ct, "basemove") == "7")
	bHalved = false
	actors.updateEffectMove(ct)
	assert(DB.getValue(ct, "attributes.move") == "7")
	print("PASS a Move edited while an effect changes it becomes the new base")

	local combat = CombatManagerGURPS4e
	local van = resolve("vehicle.id-1", nil, true)
	for text,hp in pairs({ ["1,200"] = 1200, ["1,200/1,500"] = 1500, ["50, 70"] = 70, ["12,000,000"] = 12000000, ["75/80"] = 80, ["60"] = 60 }) do
		DB.setValue(van, "sthp", "string", text)
		assert(combat.getVehicleHP(van) == hp, text)
	end
	for text,size in pairs({ ["+2 (3 yards)"] = 3, ["+2/+3"] = 3, ["-1"] = 1, ["0"] = 1, [""] = 1, ["4"] = 7 }) do
		assert(combat.getSizeGridUnits(text) == size, text)
	end
	print("PASS vehicle HP accepts thousands separators and Size Modifiers accept notes")

	-- Pyramid #3/77, p. 4: the longer side of each footprint at the low end of its range
	local sizes = {
		[""] = { [0] = 1, 2, 3, 5, 7, 10, 15, 20, 30, 50, 70 },
		s = { [0] = 2, 3, 4, 6, 8, 11, 16, 21, 31, 51, 71 },
		b = { [0] = 1, 2, 3, 4, 6, 8, 11, 16, 21, 31, 51 },
		u = { [0] = 1, 1, 2, 3, 4, 6, 8, 11, 16, 21, 31 },
	}
	for letter,row in pairs(sizes) do
		for sm = -3, 10 do
			for _,text in ipairs({ sm .. letter, sm .. letter:upper(), ((sm > 0) and "+" or "") .. sm .. letter }) do
				local size = combat.getSizeGridUnits(text)
				assert(size == (row[sm] or 1), text .. " gives " .. size)
			end
		end
	end
	for text,size in pairs({ ["−1S"] = 1, ["+1S (3 hexes)"] = 3, ["+20S"] = 100, ["+20U"] = 100 }) do
		assert(combat.getSizeGridUnits(text) == size, text)
	end
	for _,text in ipairs({ "+3 S", "+3 Small", "+3Small", "+3SM", "+3X", "+3 (S)", "+3/+4S" }) do
		assert(combat.getSizeGridUnits(text) == 5, text)
	end
	print("PASS a body shape letter directly after the Size Modifier sets the token size")

	local isRecordType, addFieldHandler = ActorManager.isRecordType, CombatManager.addAllCombatantFieldChangeHandler
	ActorManager.isRecordType = function(_, kind) return kind == "vehicle" end
	CombatManager.addAllCombatantFieldChangeHandler = function(field, event, fn)
		DB.addHandler("combattracker.list.*." .. field, event, fn)
	end
	local resized = {}
	ActorCommonManager = { onSizeChanged = function(node) table.insert(resized, node) end }
	registered = {}
	combat.initSizeSync()
	combat.initVehicleSync()
	local tank = resolve("combattracker.list.id-3", nil, true)
	DB.setValue(tank, "sm", "string", "+4")
	assert(DB.getValue(tank, "traits.sizemodifier") == "+4")
	assert(#resized == 1 and resized[1] == tank, "expected one size update, got " .. #resized)
	ActorManager.isRecordType, CombatManager.addAllCombatantFieldChangeHandler = isRecordType, addFieldHandler
	print("PASS editing a vehicle's Size Modifier updates its size once")
end

do
	local wgt
	CombatListManager = { addActorDisplayDefaultInitResult = function() wgt.text = 3 end }
	local display = { findWidget = function() return wgt end }
	local ct = resolve("combattracker.list.id-2", nil, true)
	DB.setValue(ct, "speed", "number", 5.75)
	ActorManager.getCTNode = function(node) return node end
	wgt = { setText = function(text) wgt.text = text end }
	GameSystem.addActorDisplaySpeed(display, ct)
	assert(wgt.text == "5.75")
	print("PASS the desktop combat list shows Speed rather than a place in the turn order")
end

for name,view in pairs(LibraryDataGURPS4e.aListViews.ability) do
	for _,column in ipairs(view.aColumns) do
		assert(abilityFields[column.sName], name .. " list has no record field for column " .. column.sName)
	end
end
print("PASS ability list columns match the library record fields")
