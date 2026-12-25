-- Run combatants and saved campaigns through the real managers on an in-memory database.
-- Nodes hold typed values. Relative paths, wildcard handlers and event order follow Fantasy Grounds.
local Node = {}
local luaType = type
function type(v) return getmetatable(v) == Node and "databasenode" or luaType(v) end
local defaults = {number = 0, string = "", formattedtext = "", token = "", windowreference = ""}
local root, handlers

local function fire(event, node, ...)
	for _,handler in ipairs(handlers) do
		if handler.event == event and node.path:match(handler.pattern) then handler.fn(...) end
	end
end
local function addChild(parent, name)
	local child = setmetatable({name = name, parent = parent, children = {}, path = (parent == root and "" or parent.path .. ".") .. name}, Node)
	table.insert(parent.children, child)
	return child
end
local function find(node, path, create)
	if luaType(node) == "string" then node, path = root, path and (node .. "." .. path) or node end
	local dots, rest = (path or ""):match("^(%.*)(.*)$")
	for _ = 2, #dots do node = node and node.parent end
	for name in rest:gmatch("[^.]+") do
		if not node then return nil end
		local child
		for _,v in ipairs(node.children) do
			if v.name == name then child = v end
		end
		if not child and create then
			child = addChild(node, name)
			child.isNew = true
		end
		node = child
	end
	return node
end
local function remove(node)
	fire("onDelete", node, node)
	for i,v in ipairs(node.parent.children) do
		if v == node then table.remove(node.parent.children, i) break end
	end
	fire("onChildDeleted", node.parent, node.parent)
end
DB = {
	findNode = function(path) return find(root, path) end,
	getChild = find,
	getParent = function(node) return node.parent end,
	getName = function(node) return node.name end,
	getPath = function(node, ...)
		return table.concat({luaType(node) == "string" and node or node.path, ...}, ".")
	end,
	getType = function(node) return node.type or "node" end,
	getChildList = function(node, path)
		local list = find(node, path)
		return {unpack(list and list.children or {})}
	end,
	getChildren = function(node, path)
		local children = {}
		for _,v in ipairs(DB.getChildList(node, path)) do children[v.name] = v end
		return children
	end,
	getChildCount = function(node, path) return #DB.getChildList(node, path) end,
	createNode = function(path) return find(root, path, true) end,
	createChild = function(node, name)
		local parent = find(node, "")
		if name then return find(parent, name, true) end
		local id = 1
		while find(parent, string.format("id-%05d", id)) do id = id + 1 end
		local child = addChild(parent, string.format("id-%05d", id))
		fire("onChildAdded", parent, parent, child)
		return child
	end,
	getValue = function(node, path, ...)
		local field = find(node, path)
		if not field or not field.type then return ... end
		if field.type == "windowreference" then return field.value, field.record end
		return field.value
	end,
	setValue = function(node, path, kind, value, record)
		assert(defaults[kind] and luaType(value) == luaType(defaults[kind]), "wrong " .. kind .. " value for " .. path)
		local field = find(node, path, true)
		assert(not field.type or field.type == kind, field.path .. " is already a " .. tostring(field.type))
		assert(#field.children == 0, field.path .. " is a list")
		local before, link = field.value or defaults[kind], field.record
		field.type, field.value, field.record = kind, value, record
		if field.isNew then
			field.isNew = nil
			fire("onAdd", field, field)
			fire("onChildAdded", field.parent, field.parent, field)
		end
		if value ~= before or record ~= link then fire("onUpdate", field, field) end
	end,
	deleteNode = function(node) remove(find(node, "")) end,
	deleteChild = function(node, path)
		local child = find(node, path)
		if child then remove(child) end
	end,
	deleteChildren = function(node, path)
		for _,v in ipairs(DB.getChildList(node, path)) do remove(v) end
	end,
	copyNode = function(source, target)
		for _,v in ipairs(source.children) do
			if v.type then DB.setValue(target, v.name, v.type, v.value, v.record) else DB.copyNode(v, find(target, v.name, true)) end
		end
	end,
	addHandler = function(path, event, fn)
		assert(fn, event .. " handler missing for " .. path)
		table.insert(handlers, {event = event, fn = fn, pattern = "^" .. path:gsub("[%-%.]", "%%%0"):gsub("%*", "[^.]+") .. "$"})
	end,
	addEventHandler = function() end,
	isOwner = function() return true end,
	setOwner = function() end,
}

local function fill(node, fields)
	for name,value in pairs(fields) do DB.setValue(node, name, type(value), value) end
	return node
end
local function dump(node, lines)
	lines = lines or {}
	if node.type then
		table.insert(lines, string.format("%s=%s:%s", node.path, node.type, tostring(node.value)))
	end
	for _,v in ipairs(node.children) do dump(v, lines) end
	table.sort(lines)
	return table.concat(lines, "\n")
end

--
-- Fantasy Grounds services
--

local options = {}
Session = {IsHost = true, RulesetName = "GURPS", UserName = "GM"}
Interface = {
	getString = function(key) return key end, isToken = function() return true end,
}
OptionsManager = {
	getOption = function(key) return options[key] or "" end,
	isOption = function(key, value) return options[key] == value end,
	registerCallback = function() end, registerOptionData = function() end,
}
local function same(value) return value end
RecordDataManager = {
	isRecordType = function() return true end, getCustomData = function() return {"vehicle"} end,
	getIDMode = function() return false end, getRecordTypeFromRecordPath = function(path) return path:match("^[^.]+") end,
	getRecordTypeDisplayClass = same, getRecordTypeFromDisplayClass = same,
}

ItemManager = {
	getInventoryPaths = function() return {"inventorylist"} end, getCurrencyPaths = function() return {} end,
	setCustomCharAdd = function() end, setCustomCharRemove = function() end,
}
CharInventoryManager = {enableInventoryUpdates = function() end, enableSimpleLocationHandling = function() end}

-- Register the scripts once, then load one campaign after another as Fantasy Grounds does.
local scriptHandlers
local function load(version)
	DB.getRulesetVersion = function() return nil, nil, {GURPS = version} end
	handlers = {}
	VersionManagerGURPS4e.updateCampaign()
	handlers = {unpack(scriptHandlers)}
	for _,manager in ipairs({
		EffectIndexManager, InjuryManager, CharManager, CharAbilityManager, CharEncumbranceManagerGURPS4e, ActorManagerGURPS4e, CombatManagerGURPS4e,
	}) do manager.onTabletopInit() end
end
local function newDatabase()
	root, handlers = setmetatable({name = "", path = "", children = {}}, Node), {}
end
newDatabase()
DB.getRulesetVersion = function() end
for _,manager in ipairs({
	ActorManager, ActorCommonManager, CombatManager, EffectManager, EffectQueryManager, EffectVarManager, ActorEffectManager, CombatRecordManager,
	EffectManagerGURPS4e, ActorManagerGURPS4e, CombatManagerGURPS4e, VersionManagerGURPS4e, CharEncumbranceManagerGURPS4e, CharManager, ActionInjury,
}) do manager.onInit() end
CombatManager.initTrackers()
scriptHandlers = handlers
load(dataVersion)

local function expect(node, fields)
	for path,value in pairs(fields) do
		local actual = DB.getValue(node, path)
		assert(actual == value, string.format("%s.%s: expected %s, got %s", node.path, path, tostring(value), tostring(actual)))
	end
end
local function effects(node, name)
	local list = {}
	for _,v in ipairs(DB.getChildList(node, "effects")) do
		if not name or DB.getValue(v, "label", ""):match("^[^;]+") == name then table.insert(list, v) end
	end
	return list
end

--
-- Combatants added to the tracker
--

local function add(kind, fields)
	local record = fill(DB.createChild(DB.createNode(kind)), fields)
	local custom = {nodeRecord = record}
	assert(CombatRecordManager.onRecordTypeEvent(kind, custom))
	return custom.nodeCT, record
end
local van = add("vehicle", {name="Van", sthp="1,200/75", move="4/30", sm="+4", dr="5/3"})
local orc = add("npc", {
	name="Orc", ["attributes.hitpoints"]=14, ["attributes.fatiguepoints"]=11, ["attributes.basicspeed"]="5.25", ["attributes.move"]="5",
	["combat.dodge"]=8, ["traits.sizemodifier"]="+1", ["traits.reach"]="1,2",
})
local pc, hero = add("charsheet", {
	name="Hero", ["attributes.hitpoints"]=12, ["attributes.injury"]=3, ["attributes.fatiguepoints"]=10, ["attributes.fatigue"]=1,
	["attributes.basicspeed"]="5.75", ["attributes.basicmove"]="5", ["attributes.basiclift"]="20",
})
expect(pc, {speed=5.75, hps=9, fps=9, skip=0, friendfoe="friend", initresult=1})
expect(hero, {["attributes.hps"]=9, ["attributes.fps"]=9, ["attributes.move"]="5", ["combat.dodge"]=8})
expect(orc, {speed=5.25, hps=14, fps=11, skip=0, basemove="5", ["attributes.move"]="5", friendfoe="foe", space=2, reach=2, initresult=2})
expect(van, {
	speed=0, hps=75, fps=0, skip=0, basemove="4/30", move="4/30", ["attributes.hitpoints"]=75, ["attributes.fatiguepoints"]=0,
	["traits.sizemodifier"]="+4", ["traits.reach"]="0", ["combat.dr"]="5/3", space=7, reach=0, initresult=3,
})
options.RNDINIT = "d6"
expect(add("charsheet", {name="Squire", ["attributes.hitpoints"]=10, ["attributes.basicspeed"]="6"}), {speed=0, hps=10})
options.RNDINIT = nil
print("PASS characters, NPCs and vehicles join the tracker with their HP, FP, Speed, Move, size and turn order")

--
-- Shock
--

local function shock(node, hp, ...)
	for _,v in ipairs(effects(node)) do DB.deleteNode(v) end
	DB.setValue(node, "attributes.hitpoints", "number", hp)
	for _,injury in ipairs({...}) do InjuryManager.applyShock(node, injury) end
	local list = effects(node, "Shock")
	assert(#list <= 1, "Shock is listed twice")
	return list[1] and DB.getValue(list[1], "label"), list[1]
end
local function penalty(n)
	return n and string.format("Shock; CHECK(dx,iq,will,per,ability,!resistance,!recovery): -%d", n)
end
for _,case in ipairs({
	-- B419: HP, penalty, then the injuries before the next turn
	{10, 1, 1}, {10, 4, 4}, {10, 4, 9}, {19, 3, 3}, {20, nil, 1}, {20, 1, 2}, {29, 3, 7}, {30, 1, 5}, {30, 2, 6}, {30, 4, 40},
	{10, 3, 1, 2}, {10, 4, 3, 3}, {10, 4, 4, 1}, {10, nil, 0},
}) do
	local label = shock(orc, case[1], unpack(case, 3))
	assert(label == penalty(case[2]), string.format("%d HP: expected %s, got %s", case[1], tostring(penalty(case[2])), tostring(label)))
end
-- Shock lasts through the end of the next turn, so it outlives the current one when a combatant is hurt on its own turn.
expect(select(2, shock(orc, 10, 2)), {expiration="end", duration=1, isactive=1, isgmonly=1})
fill(orc, {active=1})
expect(select(2, shock(orc, 10, 2)), {expiration="end", duration=2})
fill(orc, {active=0, ["attributes.hitpoints"]=14})
local bruise = fill(DB.createChild(DB.createChild(pc, "effects")), {label="Shock; CHECK(dx,iq,!attack): -1; ATK: -1", isactive=1})
InjuryManager.applyShock(pc, 2)
assert(#effects(pc) == 1 and effects(pc)[1] ~= bruise, "Shock added by hand is not merged")
assert(DB.getValue(effects(pc)[1], "label") == penalty(3) and DB.getValue(effects(pc)[1], "isgmonly", 0) == 0)
DB.deleteNode(effects(pc)[1])

local immune = EffectManager.addEffectByTable(orc, {sName="High Pain Threshold; HT(knockdown): +3; IMMUNE(shock)", sExpiration="perm", bSkipAnnounce=true})
InjuryManager.applyShock(orc, 3)
assert(#effects(orc, "Shock") == 1, "existing Shock stays when immunity stops more")
DB.deleteNode(effects(orc, "Shock")[1])
InjuryManager.applyShock(orc, 3)
assert(#effects(orc, "Shock") == 0, "IMMUNE(shock) is ignored")
DB.deleteNode(immune)
options.AUTOSHOCK = "off"
InjuryManager.applyShock(orc, 3)
assert(#effects(orc, "Shock") == 0, "Shock is added with the option off")
options.AUTOSHOCK = nil
print("PASS Shock follows HP, merges up to -4, expires after the next turn and respects immunity and the option")

--
-- Encumbrance
--

local pack = fill(DB.createChild(DB.createChild(hero, "inventorylist")), {name="Pack", count=1, carried=1})
local function carry(weight, level, move, dodge)
	DB.setValue(pack, "weight", "number", weight)
	CharEncumbranceManagerGURPS4e.calcEncumbrance(hero)
	expect(hero, {["encumbrance.load"]=weight, ["encumbrance.level"]=level, ["attributes.move"]=move, ["combat.dodge"]=dodge})
end
carry(20, "None", "5", 8)
carry(20.5, "Light", "4", 7)
carry(60, "Medium", "3", 6)
carry(60.1, "Heavy", "2", 5)
carry(200, "X-Heavy", "1", 4)
carry(200.1, "Overloaded", "0", 3)
carry(40, "Light", "4", 7)
expect(hero, {["encumbrance.enc_0"]=0, ["encumbrance.enc_1"]=1, ["encumbrance.enc_2"]=0})
DB.setValue(hero, "attributes.basiclift", "string", "13")
expect(hero, {["encumbrance.level"]="Heavy", ["attributes.move"]="2", ["combat.dodge"]=5})
DB.setValue(hero, "attributes.basiclift", "string", "20")
expect(hero, {["encumbrance.level"]="Light", ["attributes.move"]="4", ["combat.dodge"]=7})
print("PASS a changed load or Basic Lift updates the encumbrance level, Move and Dodge")

--
-- Half Move & Dodge and Fatigued
--

local halfMove, fatigued = "Half Move & Dodge", "Fatigued"
local function automatic(actor, half, tired)
	assert(#effects(actor, halfMove) == half and #effects(actor, fatigued) == tired,
		string.format("%s: %d %s, %d %s", DB.getValue(actor, "name", "Hero"), #effects(actor, halfMove), halfMove, #effects(actor, fatigued), fatigued))
end
fill(hero, {["attributes.hitpoints"]=12, ["attributes.injury"]=8})
automatic(pc, 0, 0)
fill(hero, {["attributes.injury"]=9})
automatic(pc, 1, 0)
expect(effects(pc, halfMove)[1], {label="Half Move & Dodge; MOVE: /2 [up]; DEF(dodge): /2 [up]", expiration="perm"})
expect(hero, {["attributes.hps"]=3, ["attributes.hpstatus"]="1/3 HP", ["attributes.move"]="2"})
expect(pc, {effdodge=4})
fill(hero, {["attributes.injury"]=10})
automatic(pc, 1, 0)
fill(hero, {["attributes.injury"]=8})
automatic(pc, 0, 0)
expect(hero, {["attributes.hps"]=4, ["attributes.move"]="4"})
expect(pc, {effdodge=7, dodgeeffects=0})

fill(hero, {["attributes.fatigue"]=6})
automatic(pc, 0, 0)
fill(hero, {["attributes.fatigue"]=7})
automatic(pc, 1, 1)
expect(effects(pc, fatigued)[1], {label="Fatigued; ST: /2 [up]", expiration="perm"})
fill(hero, {["attributes.injury"]=9})
fill(hero, {["attributes.fatigue"]=0})
automatic(pc, 1, 0)

fill(orc, {injury=10})
automatic(orc, 1, 0)
expect(effects(orc, halfMove)[1], {isgmonly=1})
expect(orc, {["attributes.move"]="3", basemove="5", effdodge=4})
options.AUTOSHOCK = "off"
InjuryManager.onAutoConditionsOptionChanged()
automatic(pc, 0, 0)
automatic(orc, 0, 0)
expect(orc, {["attributes.move"]="5", effdodge=8})
options.AUTOSHOCK = nil
InjuryManager.onAutoConditionsOptionChanged()
automatic(orc, 1, 0)
fill(orc, {injury=9})
automatic(orc, 0, 0)
expect(orc, {["attributes.move"]="5"})
fill(van, {fatigue=5, injury=51})
automatic(van, 1, 0)
print("PASS less than 1/3 HP or FP halves Move and Dodge once, and recovery or the option removes the effects")

--
-- Injury from a hit to destruction
--

local function noop() end
local rolls = {}
options[ActionInjury.OPTION_SCOPE] = ActionInjury.SCOPE_ALL
ActionInjury.request = function(_, kind, modifier) table.insert(rolls, kind .. modifier) end
ActionInjury.removeUnneededPending = noop
InjuryRollQueueManager.recoverLostRolls, InjuryRollQueueManager.startQueue = noop, noop
RollPresentationManager.present = noop
fill(orc, {injury=0})
for _,case in ipairs({
	-- B419: injury, HP left of 14, death rolls at no modifier, conditions
	{2, 12, 0, "Shock"}, {25, -13, 0, "Half Move & Dodge, Shock"}, {1, -14, 1, "Half Move & Dodge, Shock"}, {28, -42, 2, "Half Move & Dodge, Shock"},
	{28, -70, 0, "Dead, Half Move & Dodge, Prone, Shock"}, {70, -140, 0, "Dead, Destroyed, Half Move & Dodge, Prone, Shock"},
}) do
	rolls = {}
	InjuryManager.applyInjury(nil, ActorManager.resolveActor(orc), "HP", case[1], "")
	local names = {}
	for _,v in ipairs(effects(orc)) do table.insert(names, (DB.getValue(v, "label"):match("^[^;]+"))) end
	table.sort(names)
	expect(orc, {hps=case[2]})
	assert(table.concat(names, ", ") == case[4], case[2] .. " HP: " .. table.concat(names, ", "))
	assert(table.concat(rolls, " ") == StringManager.trim(string.rep(ActionInjury.KIND_DEATH .. "0 ", case[3])), case[2] .. " HP: " .. table.concat(rolls, " "))
end
print("PASS an injury causes Shock, a death roll at each multiple of HP below zero, then death and destruction")

--
-- Campaigns saved by older versions
--

-- Each row is one stored value: the value, then where each data version from there on kept it. Column 2 is any version before 3.
-- A path ending in "!" holds the value as text, and {path, value} holds another value. The last column is what the migrations must produce.
-- A new migration step needs a column for the version that it converts to. Version 3 is the oldest that the specification supports.
local OLDEST, NEWEST = 2, 13
local history = {
	["charsheet.id-00001"] = {
		{"Hero", [2]="name"},
		-- Attributes, damage and pools
		{12, [2]="stats.strength", [3]="attributes.strength"}, {20, [2]="stats.strength_points", [3]="attributes.strength_points"},
		{13, [2]="stats.dexterity", [3]="attributes.dexterity"}, {60, [2]="stats.dexterity_points", [3]="attributes.dexterity_points"},
		{11, [2]="stats.intelligence", [3]="attributes.intelligence"}, {21, [2]="stats.intelligence_points", [3]="attributes.intelligence_points"},
		{10, [2]="stats.health", [3]="attributes.health"}, {1, [2]="stats.health_points", [3]="attributes.health_points"},
		{14, [2]="stats.will", [3]="attributes.will"}, {15, [2]="stats.will_points", [3]="attributes.will_points"},
		{9, [2]="stats.perception", [3]="attributes.perception"}, {-10, [2]="stats.perception_points", [3]="attributes.perception_points"},
		{"29", [2]="stats.basic_lift", [3]="attributes.basiclift"},
		{"5.75", [2]="stats.speed", [3]="attributes.basicspeed"}, {2, [2]="stats.speed_points", [3]="attributes.basicspeed_points"},
		{"6", [2]="stats.move", [3]="attributes.basicmove"}, {5, [2]="stats.move_points", [3]="attributes.basicmove_points"},
		{"1d+2", [2]="stats.swing", [3]="attributes.swing"}, {"1d-1", [2]="stats.thrust", [3]="attributes.thrust"},
		{16, [2]="stats.hps", [3]="attributes.hps", [4]="attributes.hitpoints"},
		{8, [2]="stats.hps_points", [3]="attributes.hps_points", [4]="attributes.hitpoints_points"},
		{10, [2]="stats.current_hps", [3]="attributes.current_hps", [4]="attributes.hps"}, {6, [8]="attributes.injury"},
		{17, [2]="stats.fps", [3]="attributes.fps", [4]="attributes.fatiguepoints"},
		{3, [2]="stats.fps_points", [3]="attributes.fps_points", [4]="attributes.fatiguepoints_points"},
		{12, [2]="stats.current_fps", [3]="attributes.current_fps", [4]="attributes.fps"}, {5, [8]="attributes.fatigue"},
		-- Defenses and encumbrance: 30 lbs. is Light for ST 12
		{7, [2]="stats.block", [3]="combat.block"}, {"DB 2", [2]="stats.block_notes", [3]="combat.block_notes"},
		{8, [2]="stats.parry", [3]="combat.parry"}, {"Sword", [2]="stats.parry_notes", [3]="combat.parry_notes"},
		{"4", [2]="stats.dr_torso", [3]="combat.dr"},
		{30, [2]="encumbrance.load"}, {1, [2]="enc_1", [3]="encumbrance.enc_1"}, {0, [2]="enc_0", [3]="encumbrance.enc_0"},
		{"6", [2]="encumbrance.enc0_move"}, {"29", [2]="encumbrance.enc0_weight"}, {8, [2]="encumbrance.enc0_dodge"},
		{"4", [2]="encumbrance.enc1_move"}, {"58", [2]="encumbrance.enc1_weight"}, {7, [2]="encumbrance.enc1_dodge"},
		{"4", [3]="attributes.current_move", [4]="attributes.move", [11]={"attributes.move", "2"}, [12]="attributes.move"}, {7, [3]="combat.dodge"},
		{1, [9]="attributes.halfmovedodge", [12]=false}, {1, [9]="attributes.halfmovedodge_auto", [12]=false},
		-- Traits and notes
		{"Elf", [2]="general.race", [3]="traits.race"}, {"120", [2]="general.age", [3]="traits.age"},
		{"6'1\"", [2]="general.height", [3]="traits.height"}, {"150", [2]="general.weight", [3]="traits.weight"},
		{"0", [2]="general.size_modifier", [3]="traits.sizemodifier"}, {"Attractive", [2]="general.appearance", [3]="traits.appearance"},
		{"3", [2]="general.tl_score", [3]="traits.tl"}, {-5, [2]="general.tl_points", [3]="traits.tl_points"},
		{"Tall", [2]="general.description", [3]="description"}, {"+1 elves", [2]="general.reaction_modifiers", [3]="traits.reactionmodifiers"},
		{"Owes a favor", [2]="general.notes", [3]="notelist.id-00001.text", [5]="notelist.id-00001.text!"},
		{"Latin", [2]="languagelist.id-00001.language_name", [3]="traits.languagelist.id-00001.name"},
		{"Native", [2]="languagelist.id-00001.language_spoken", [3]="traits.languagelist.id-00001.spoken"},
		{"Broken", [2]="languagelist.id-00001.language_written", [3]="traits.languagelist.id-00001.written"},
		{4, [2]="languagelist.id-00001.language_points", [3]="traits.languagelist.id-00001.points"},
		{"Elven", [2]="culturelist.id-00001.culture_name", [3]="traits.culturalfamiliaritylist.id-00001.name"},
		{1, [2]="culturelist.id-00001.culture_points", [3]="traits.culturalfamiliaritylist.id-00001.points"},
		{"Luck", [2]="adslist.id-00001.trait_name", [3]="traits.adslist.id-00001.name"},
		{15, [2]="adslist.id-00001.trait_points", [3]="traits.adslist.id-00001.points"},
		{"Greed", [2]="disadslist.id-00001.trait_name", [3]="traits.disadslist.id-00001.name"},
		{-15, [2]="disadslist.id-00001.trait_points", [3]="traits.disadslist.id-00001.points"},
		-- Abilities. Stealth is DX+1 for 4 points and Light is IQ-2 for 1, so 16 and 10 are 2 and 1 above the calculated level.
		{"Stealth", [2]="skilllist.id-00001.skill_name", [3]="abilities.skilllist.id-00001.name"},
		{16, [2]="skilllist.id-00001.skill_level", [3]="abilities.skilllist.id-00001.level"}, {2, [9]="abilities.skilllist.id-00001.level_adj"},
		{"DX/A", [2]={"skilllist.id-00001.skill_type", "DX/Average"}, [3]={"abilities.skilllist.id-00001.type", "DX/Average"}, [12]="abilities.skilllist.id-00001.type"},
		{"DX+3", [2]="skilllist.id-00001.skill_relative_level", [3]="abilities.skilllist.id-00001.relativelevel"},
		{4, [2]="skilllist.id-00001.skill_points", [3]="abilities.skilllist.id-00001.points"},
		{"Light", [2]="spelllist.id-00001.skill_name", [3]="abilities.spelllist.id-00001.name"},
		{10, [2]="spelllist.id-00001.skill_level", [3]="abilities.spelllist.id-00001.level"}, {1, [9]="abilities.spelllist.id-00001.level_adj"},
		{"IQ/H", [2]="spelllist.id-00001.skill_type", [3]="abilities.spelllist.id-00001.type"},
		{1, [2]="spelllist.id-00001.skill_points", [3]="abilities.spelllist.id-00001.points"},
		{"Chi", [2]="powerlist.id-00001.power_name", [3]="abilities.powerlist.id-00001.name"},
		{10, [2]="powerlist.id-00001.power_points", [3]="abilities.powerlist.id-00001.points"},
		{14, since=3, [3]="abilities.powerlist.id-00001.level"}, {14, since=3, [10]="abilities.powerlist.id-00001.level_adj"},
		{12, since=3, [3]="abilities.otherlist.id-00001.level"}, {12, since=3, [10]="abilities.otherlist.id-00001.otherlevel"},
		-- Weapons, armor and equipment
		{"Sword", [2]="handweaponlist.id-00001.handweapon_name", [3]="combat.meleecombatlist.id-00001.name"},
		{"Fine", [2]="handweaponlist.id-00001.handweapon_notes", [3]="combat.meleecombatlist.id-00001.text", [5]="combat.meleecombatlist.id-00001.text!"},
		{"10", [2]="handweaponlist.id-00001.handweapon_ST", [3]="combat.meleecombatlist.id-00001.st"},
		{"3", [2]="handweaponlist.id-00001.handweapon_weight", [3]="combat.meleecombatlist.id-00001.weight"},
		{"500", [2]="handweaponlist.id-00001.handweapon_cost", [3]="combat.meleecombatlist.id-00001.cost"},
		{"Swing", [2]="handweaponlist.id-00001.handweapon_mode", [3]="combat.meleecombatlist.id-00001.meleemodelist.id-00001.name"},
		{14, [2]="handweaponlist.id-00001.handweapon_skilllevel", [3]="combat.meleecombatlist.id-00001.meleemodelist.id-00001.level"},
		{"2d-1 cut", [2]="handweaponlist.id-00001.handweapon_damage", [3]="combat.meleecombatlist.id-00001.meleemodelist.id-00001.damage"},
		{"1", [2]="handweaponlist.id-00001.handweapon_reach", [3]="combat.meleecombatlist.id-00001.meleemodelist.id-00001.reach"},
		{"10", [2]="handweaponlist.id-00001.handweapon_parry", [3]="combat.meleecombatlist.id-00001.meleemodelist.id-00001.parry"},
		{"Bow", [2]="rangedweaponlist.id-00001.rangedweapon_name", [3]="combat.rangedcombatlist.id-00001.name"},
		{"Yew", [2]="rangedweaponlist.id-00001.rangedweapon_notes", [3]="combat.rangedcombatlist.id-00001.text", [5]="combat.rangedcombatlist.id-00001.text!"},
		{"11", [2]="rangedweaponlist.id-00001.rangedweapon_ST", [3]="combat.rangedcombatlist.id-00001.st"},
		{-7, [2]={"rangedweaponlist.id-00001.rangedweapon_bulk", "-7"}, [3]="combat.rangedcombatlist.id-00001.bulk"},
		{"2", [2]="rangedweaponlist.id-00001.rangedweapon_weight", [3]="combat.rangedcombatlist.id-00001.weight"},
		{"100", [2]="rangedweaponlist.id-00001.rangedweapon_cost", [3]="combat.rangedcombatlist.id-00001.cost"},
		{"4", [2]="rangedweaponlist.id-00001.rangedweapon_lc", [3]="combat.rangedcombatlist.id-00001.lc"},
		{"Shot", [2]="rangedweaponlist.id-00001.rangedweapon_name_mode", [3]="combat.rangedcombatlist.id-00001.rangedmodelist.id-00001.name"},
		{13, [2]={"rangedweaponlist.id-00001.rangedweapon_skilllevel", "13"}, [3]="combat.rangedcombatlist.id-00001.rangedmodelist.id-00001.level"},
		{"1d imp", [2]="rangedweaponlist.id-00001.rangedweapon_damage", [3]="combat.rangedcombatlist.id-00001.rangedmodelist.id-00001.damage"},
		{2, [2]={"rangedweaponlist.id-00001.rangedweapon_acc", "2"}, [3]="combat.rangedcombatlist.id-00001.rangedmodelist.id-00001.acc"},
		{"150/200", [2]="rangedweaponlist.id-00001.rangedweapon_range", [3]="combat.rangedcombatlist.id-00001.rangedmodelist.id-00001.range"},
		{"1", [2]="rangedweaponlist.id-00001.rangedweapon_rof", [3]="combat.rangedcombatlist.id-00001.rangedmodelist.id-00001.rof"},
		{"1(2)", [2]="rangedweaponlist.id-00001.rangedweapon_shots", [3]="combat.rangedcombatlist.id-00001.rangedmodelist.id-00001.shots"},
		{3, [2]={"rangedweaponlist.id-00001.rangedweapon_recoil", "3"}, [3]="combat.rangedcombatlist.id-00001.rangedmodelist.id-00001.rcl"},
		{"4*", [2]="DRlist.id-00001.DR_score", [3]="combat.protectionlist.id-00001.dr", [6]="combat.defenseslist.id-00001.dr"},
		{"torso", [2]="DRlist.id-00001.DR_location", [3]="combat.protectionlist.id-00001.location", [6]="combat.defenseslist.id-00001.locations"},
		{"Mail", since=3, [3]="combat.protectionlist.id-00001.name", [6]="combat.defenseslist.id-00001.name"},
		{2, since=3, [3]="combat.protectionlist.id-00001.db", [6]="combat.defenseslist.id-00001.db"},
		{"Rusty", since=3, [3]="combat.protectionlist.id-00001.text", [5]="combat.protectionlist.id-00001.text!", [6]="combat.defenseslist.id-00001.text!"},
		{"Rope", [2]="inventorylist.id-00001.inventory_name", [3]="inventorylist.id-00001.name"},
		{"Pack", [2]="inventorylist.id-00001.inventory_location", [3]="inventorylist.id-00001.location"},
		{3, [2]={"inventorylist.id-00001.inventory_quantity", "3"}, [3]="inventorylist.id-00001.count"},
		{2, [2]={"inventorylist.id-00001.inventory_weight", "6"}, [3]="inventorylist.id-00001.weight"},
		{"4", [2]={"inventorylist.id-00001.inventory_cost", "12"}, [3]="inventorylist.id-00001.cost"},
		{1, [7]="inventorylist.id-00001.isidentified"},
		-- Point totals
		{116, [2]="points_cost_totals.total_stats_points", [3]="pointtotals.attributes"}, {20, [2]="points_cost_totals.total_ads_points", [3]="pointtotals.ads"},
		{-15, [2]="points_cost_totals.total_disads_points", [3]="pointtotals.disads"}, {-2, [2]="points_cost_totals.total_quirks_points", [3]="pointtotals.quirks"},
		{4, [2]="points_cost_totals.total_skills_points", [3]="pointtotals.skills"}, {1, [2]="points_cost_totals.total_spells_points", [3]="pointtotals.spells"},
		{10, [2]="points_cost_totals.total_powers_points", [3]="pointtotals.powers"}, {134, [2]="points_cost_totals.total_points", [3]="pointtotals.totalpoints"},
		-- Action steps, which started in version 12
		{"effect", since=12, [12]="combat.actionlist.id-00001.gurpsactions.id-00001.type"},
		{"Rage; ATK(melee): +2", since=12, [12]={"combat.actionlist.id-00001.gurpsactions.id-00001.expression", "Rage; ATK: +2 melee"}, [13]="combat.actionlist.id-00001.gurpsactions.id-00001.expression"},
		{"gain", since=12, [12]={"abilities.skilllist.id-00001.combataction.gurpsactions.id-00001.type", "heal"}, [13]="abilities.skilllist.id-00001.combataction.gurpsactions.id-00001.type"},
		{"1d hp", since=12, [12]={"abilities.skilllist.id-00001.combataction.gurpsactions.id-00001.expression", "1d"}, [13]="abilities.skilllist.id-00001.combataction.gurpsactions.id-00001.expression"},
		{7, [2]="points_cost_totals.unspent_points", [3]="pointtotals.unspentpoints", [11]="pointtotals.unspent", [12]="pointtotals.unspentpoints"},
	},
	-- An orc with 4 of 14 HP left. The Half Move/Dodge box kept its halved values in the ordinary fields.
	["combattracker.list.id-00001"] = {
		{"Orc", [2]="name"}, {14, [2]="attributes.hitpoints"}, {10, [2]="injury"}, {11, [2]="attributes.fatiguepoints"},
		{1, [2]="attributes.halfmovedodge", [12]=false}, {1, [2]="attributes.halfmovedodge_auto", [12]=false},
		{"5", [2]="basemove"}, {"3", [2]="attributes.move"}, {1, [12]="moveeffects"}, {9, [2]="basedodge", [12]="combat.dodge"},
		{4, [2]="hps"}, {5, [12]="effdodge"},
		-- Effects: 2 minutes, 10 seconds, an upward counter, hours, days and one without a duration
		{120, [2]={"effects.id-00001.duration", 2}, [11]="effects.id-00001.duration"}, {"end", [2]={"effects.id-00001.units", "min"}, [11]="effects.id-00001.expiration"},
		{10, [2]="effects.id-00002.duration"}, {"end", [2]={"effects.id-00002.units", "sec"}, [11]="effects.id-00002.expiration"},
		{3, [2]="effects.id-00003.duration"}, {"incend", [2]={"effects.id-00003.units", "sec+"}, [11]="effects.id-00003.expiration"},
		{4, [2]="effects.id-00004.duration"}, {"hour", [2]={"effects.id-00004.units", "hr"}, [11]="effects.id-00004.expiration"},
		{5, [2]="effects.id-00005.duration"}, {"day", [2]={"effects.id-00005.units", "day"}, [11]="effects.id-00005.expiration"},
		{0, [2]="effects.id-00006.duration"}, {"perm", [2]={"effects.id-00006.units", "sec"}, [11]="effects.id-00006.expiration"},
		{"Rage; ATK(melee): +2", [2]={"effects.id-00002.label", "Rage; ATK: +2 melee"}, [13]="effects.id-00002.label"},
		{"Tipsy; CHECK(dx,iq,will,per,ability,!resistance,!recovery): -1", [2]={"effects.id-00003.label", "Tipsy; CHECK: -1 dx, iq; ATK: -1"}, [13]="effects.id-00003.label"},
		{"gain", since=12, [12]={"traits.combataction.gurpsactions.id-00001.type", "heal"}, [13]="traits.combataction.gurpsactions.id-00001.type"},
		{"Bless; ATK: +1", [2]="effects.id-00001.label"}, {"on", [2]="effects.id-00001.status", [11]=false},
	},
	["combattracker.effects.id-00001"] = {
		{"Fog; ATK(ranged): -1", [2]={"label", "Fog; ATK: -1 ranged"}, [13]="label"}, {180, [2]={"duration", 3}, [11]="duration"}, {"end", [2]={"units", "min"}, [11]="expiration"},
	},
	-- Library effects keep the unit for the next time they are used.
	["npc.id-00001"] = {
		{"effect", since=12, [12]="combat.actionlist.id-00001.gurpsactions.id-00001.type"},
		{"Bite; COST: 1 fp on turn", since=12, [12]={"combat.actionlist.id-00001.gurpsactions.id-00001.expression", "Bite; FATO: 1"}, [13]="combat.actionlist.id-00001.gurpsactions.id-00001.expression"},
	},
	["effects.id-00001"] = {{"Ward; IMMUNE(tox)", [2]={"label", "Ward; IMMUNE: tox"}, [13]="label"}, {2, [2]="duration"}, {"end", [2]={"units", "min"}, [11]="expiration"}, {"minute", [11]="unit"}, {"on", [2]="status", [11]=false}},
	["effects.id-00002"] = {{10, [2]="duration"}, {"end", [2]={"units", "sec"}, [11]="expiration"}, {"", [11]="unit"}},
	["effects.id-00003"] = {{3, [2]="duration"}, {"incend", [2]={"units", "sec+"}, [11]="expiration"}, {"", [11]="unit"}},
	["effects.id-00004"] = {{4, [2]="duration"}, {"hour", [2]={"unit", "hr"}, [11]="unit"}},
	["effects.id-00005"] = {{5, [2]="duration"}, {"day", [2]={"units", "day"}, [11]="unit"}},
	["effects.id-00006"] = {{0, [2]="duration"}, {"perm", [2]={"units", "sec"}, [11]="expiration"}},
}
local function stored(row, version)
	for v = version, OLDEST, -1 do
		local place = row[v]
		if place == false then return nil end
		if place then
			local path, value = place, row[1]
			if luaType(place) == "table" then path, value = unpack(place) end
			local text = path:match("^(.*)!$")
			return text or path, text and "formattedtext" or type(value), value
		end
	end
end

local backups, backup = 0, nil
DB.backup = function() backups, backup = backups + 1, dump(root) end
local console = print
assert(NEWEST == dataVersion, "add a column for the new data version")
for version = OLDEST, NEWEST - 1 do
	newDatabase()
	DB.setValue("combattracker.list.id-00001.link", "", "windowreference", "npc", "")
	for record,rows in pairs(history) do
		for _,row in ipairs(rows) do
			local path, kind, value = stored(row, version)
			if path then DB.setValue(record .. "." .. path, "", kind, value) end
		end
	end
	local before = dump(root)
	backups = 0
	print = function() end
	load(version)
	print = console
	assert(backups == 1 and backup == before, "version " .. version .. ": one backup is due before the first change")

	for record,rows in pairs(history) do
		local current = {}
		for _,row in ipairs(rows) do
			local path, kind, value = stored(row, NEWEST)
			if path and version >= (row.since or OLDEST) then
				local field = DB.getChild(record .. "." .. path)
				assert(field and field.type == kind and field.value == value, string.format("version %d: %s.%s should be %s %q, not %s %q",
					version, record, path, kind, value, tostring(field and field.type), tostring(field and field.value)))
			end
			current[path or ""] = true
		end
		for _,row in ipairs(rows) do
			local path = stored(row, version)
			assert(not path or current[path] or not DB.getChild(record .. "." .. path), string.format("version %d: %s.%s is left over", version, record, path or ""))
		end
	end
	local orcNode = DB.findNode("combattracker.list.id-00001")
	assert(#effects(orcNode, halfMove) == 1, "version " .. version .. ": Half Move & Dodge is missing")

	local converted = dump(root)
	load(dataVersion)
	assert(backups == 1 and dump(root) == converted, "version " .. version .. ": opening the converted campaign again changed it")
end
print("PASS campaigns of every older data version convert completely after one backup and open unchanged the next time")

--
-- Built-in effects in an older campaign
--

local presets, oldPresets = DataCommon.effectpresets, UtilityManager.copyDeep(DataCommon.effectpresets)
oldPresets.bound.sName = "Bound; MOVE: =0; DEF: =0"
oldPresets.mighty_blow.sName = "Mighty Blow; DMG(melee): +2; COST: 1 fp"
newDatabase()
DB.createNode("effects")
DataCommon.effectpresets = oldPresets
EffectPresetManager.refreshEffects()
local count = #DB.getChildList("effects")
DB.setValue(DB.createChild("effects"), "label", "string", "Rage; ATK: +2 melee")
DataCommon.effectpresets = presets
print = function() end
load(dataVersion - 1)
print = console
EffectPresetManager.refreshEffects()
local labels = {}
for _,node in ipairs(DB.getChildList("effects")) do
	local label = DB.getValue(node, "label")
	assert(not labels[label], label .. " is listed twice")
	labels[label] = true
end
assert(#DB.getChildList("effects") == count + 1 and labels["Rage; ATK(melee): +2"] and labels["Bound"] and labels[presets.mighty_blow.sName])
print("PASS built-in effects take their new text once when an older campaign opens, and the GM's own effects are converted")
