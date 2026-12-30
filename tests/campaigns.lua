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
	fire("onChildDeleted", node.parent, node.parent, node.name)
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
		local parent = find(node, "", true)
		if name then return find(parent, name, true) end
		local id = 1
		while find(parent, string.format("id-%05d", id)) do id = id + 1 end
		local child = addChild(parent, string.format("id-%05d", id))
		fire("onChildAdded", parent, parent, child)
		return child
	end,
	-- As in Fantasy Grounds, one whole path can stand for the node and the path
	getValue = function(node, path, ...)
		if path and luaType(path) ~= "string" then return DB.getValue(node, "", path) end
		local field = find(node, path)
		if not field or not field.type then return ... end
		if field.type == "windowreference" then return field.value, field.record end
		return field.value
	end,
	setValue = function(node, path, kind, value, record)
		if value == nil then path, kind, value = "", path, kind end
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
		table.insert(handlers, {path = path, event = event, fn = fn, pattern = "^" .. path:gsub("[%-%.]", "%%%0"):gsub("%*", "[^.]+") .. "$"})
	end,
	removeHandler = function(path, event, fn)
		for i,handler in ipairs(handlers) do
			if handler.path == path and handler.event == event and handler.fn == fn then table.remove(handlers, i) return end
		end
	end,
	addEventHandler = function() end,
	isOwner = function() return true end,
	isIntact = function() return true end,
	setOwner = function() end,
	backup = function() end,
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

-- Injury rolls are automated, so that damage and turns run their checks too.
local options = {[ActionInjury.OPTION_SCOPE] = ActionInjury.SCOPE_ALL}
Session = {IsHost = true, RulesetName = "GURPS", UserName = "GM"}
Module = {addEventHandler = function() end, getModuleInfo = function() return {intact = true} end}
CampaignRegistry = {}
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
	getIDMode = function() return false end, getIDState = function() return true end, getRecordTypeFromRecordPath = function(path) return path:match("^[^.]+") end,
	getRecordTypeDisplayClass = same, getRecordTypeFromDisplayClass = same,
}

ItemManager = {
	getInventoryPaths = function() return {"inventorylist"} end, getCurrencyPaths = function() return {} end,
	setCustomCharAdd = function() end, setCustomCharRemove = function() end,
}
CharInventoryManager = {
	enableInventoryUpdates = function() end, enableSimpleLocationHandling = function() end, registerFieldUpdateCallback = function() end,
}

RollPresentationManager.present = function() end
WindowManagerGURPS4e.showPendingAction = function() end

-- Register the scripts once, then load one campaign after another as Fantasy Grounds does.
local scriptHandlers
local function load(version)
	DB.getRulesetVersion = function() return nil, nil, {GURPS = version} end
	handlers = {}
	VersionManagerGURPS4e.updateCampaign()
	handlers = {unpack(scriptHandlers)}
	for _,manager in ipairs({
		EffectIndexManager, InjuryManager, CharManager, CharAbilityManager, CharCombatManager, CharEncumbranceManagerGURPS4e, ActorManagerGURPS4e, CombatManagerGURPS4e,
	}) do manager.onTabletopInit() end
end
local function newDatabase()
	root, handlers = setmetatable({name = "", path = "", children = {}}, Node), {}
end
newDatabase()
DB.getRulesetVersion = function() end
for _,manager in ipairs({
	ActorManager, ActorCommonManager, CombatManager, EffectManager, EffectQueryManager, EffectVarManager, ActorEffectManager, CombatRecordManager,
	EffectManagerGURPS4e, ActorManagerGURPS4e, CombatManagerGURPS4e, InjuryManager, VersionManagerGURPS4e, CharEncumbranceManagerGURPS4e, CharManager, ActionInjury,
	EffectRecoveryManager,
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

local function track(kind, record)
	local custom = {nodeRecord = record}
	assert(CombatRecordManager.onRecordTypeEvent(kind, custom))
	return custom.nodeCT
end
local function add(kind, fields)
	local record = fill(DB.createChild(DB.createNode(kind)), fields)
	return track(kind, record), record
end
local function addEffect(node, fields)
	fields.bSkipAnnounce = true
	return EffectManager.addEffectByTable(node, fields)
end

-- One combatant of each kind, returned in turn order
local function newParty()
	local van = add("vehicle", {name="Van", sthp="1,200/75", move="4/30", sm="+4", dr="5/3"})
	local orc = add("npc", {
		name="Orc", ["attributes.hitpoints"]=14, ["attributes.fatiguepoints"]=11, ["attributes.basicspeed"]="5.25", ["attributes.move"]="5",
		["combat.dodge"]=8, ["traits.sizemodifier"]="+1", ["traits.reach"]="1,2",
	})
	local pc, hero = add("charsheet", {
		name="Hero", ["attributes.hitpoints"]=12, ["attributes.injury"]=3, ["attributes.fatiguepoints"]=10, ["attributes.fatigue"]=1,
		["attributes.basicspeed"]="5.75", ["attributes.basicmove"]="5", ["attributes.basiclift"]="20",
	})
	return pc, hero, orc, van
end

case("characters, NPCs and vehicles join the tracker with their HP, FP, Speed, Move, size and turn order", function()
	local pc, hero, orc, van = newParty()
	expect(pc, {speed=5.75, hps=9, fps=9, skip=0, friendfoe="friend", initresult=1})
	expect(hero, {["attributes.hps"]=9, ["attributes.fps"]=9, ["attributes.move"]="5", ["combat.dodge"]=8})
	expect(orc, {speed=5.25, hps=14, fps=11, skip=0, basemove="5", ["attributes.move"]="5", friendfoe="foe", space=2, reach=2, initresult=2})
	expect(van, {
		speed=0, hps=75, fps=0, skip=0, basemove="4/30", move="4/30", ["attributes.hitpoints"]=75, ["attributes.fatiguepoints"]=0,
		["traits.sizemodifier"]="+4", ["traits.reach"]="0", ["combat.dr"]="5/3", space=7, reach=0, initresult=3,
	})
	options.RNDINIT = "d6"
	expect(add("charsheet", {name="Squire", ["attributes.hitpoints"]=10, ["attributes.basicspeed"]="6"}), {speed=0, hps=10})
end)

--
-- Move and defenses that depend on HP or a score
--

case("Move and defenses on the tracker and sheet follow the HP and scores that effects depend on", function()
	local pc, hero, orc = newParty()
	local refreshed, updateMove, updateDefenses = 0, ActorManagerGURPS4e.updateEffectMove, ActorManagerGURPS4e.updateEffectDefenses
	ActorManagerGURPS4e.updateEffectMove = function(...) refreshed = refreshed + 1 return updateMove(...) end
	ActorManagerGURPS4e.updateEffectDefenses = function(...) refreshed = refreshed + 1 return updateDefenses(...) end
	local skill = fill(DB.createChild(DB.createChild(hero, "abilities.skilllist")), {name="Karate", level=12})
	local brawling = fill(DB.createChild(DB.createChild(orc, "abilities.abilitieslist")), {name="Brawling", level=12})
	local scores = {["attributes.dexterity"]=12, ["attributes.fatiguepoints"]=10}
	fill(hero, scores)
	fill(orc, scores)
	-- Half Move & Dodge starts below a third of the HP, so it plays no part here
	for _,case in ipairs({
		-- bearer, its HP and abilities, injury, effect, a changed value, then Move and Dodge before and after
		{orc, orc, "injury", "MOVE: +2 IF Fair; DEF(dodge): +1 IF Fair", {orc, "injury", 8}, "5", 8, "7", 9},
		{orc, orc, "injury", "IF: Wounded; MOVE: =0; CHECK(dodge): -2", {orc, "injury", 1}, "5", 8, "0", 6},
		{orc, orc, "injury", "MOVE: =HP/2", {orc, "attributes.hitpoints", 16}, "7", 8, "8", 8},
		{orc, orc, "injury", "MOVE: =DX-5; DEF(dodge): =Brawling/2", {orc, "attributes.dexterity", 8}, "7", 6, "3", 6},
		{orc, orc, "injury", "MOVE: =DX-5; DEF(dodge): =Brawling/2", {brawling, "level", 14}, "7", 6, "7", 7},
		{pc, hero, "attributes.injury", "MOVE: +2 IF Fair; DEF(dodge): +1 IF Fair", {hero, "attributes.injury", 7}, "5", 8, "7", 9},
		{pc, hero, "attributes.injury", "MOVE: =DX-5; DEF(dodge): =Karate/2+3", {hero, "attributes.dexterity", 8}, "7", 9, "3", 9},
		{pc, hero, "attributes.injury", "MOVE: =DX-5; DEF(dodge): =Karate/2+3", {skill, "level", 14}, "7", 9, "7", 10},
		{pc, hero, "attributes.injury", "MOVE: =FP; DEF(dodge): =Speed", {hero, "attributes.fatiguepoints", 12}, "10", 5, "12", 5},
	}) do
		local bearer, health, injury, label, change, move, dodge, newMove, newDodge = unpack(case)
		local node, field, value = unpack(change)
		local before, wounds = DB.getValue(node, field, 0), DB.getValue(health, injury, 0)
		local function shown(expected, expectedDodge, when)
			local got = DB.getValue(bearer, "dodgeeffects") == 1 and DB.getValue(bearer, "effdodge") or DB.getValue(health, "combat.dodge")
			assert(DB.getValue(health, "attributes.move") == expected and got == expectedDodge,
				string.format("%s %s: Move %s, Dodge %s, expected %s and %s", label, when, DB.getValue(health, "attributes.move"), got, expected, expectedDodge))
		end
		if field ~= injury then fill(health, {[injury]=0}) end
		if label:find("Wounded") then before = 0 end
		addEffect(bearer, {sName="Test; " .. label})
		shown(move, dodge, "at first")
		fill(node, {[field]=value})
		shown(newMove, newDodge, "after the change")
		fill(node, {[field]=before})
		shown(move, dodge, "when undone")
		DB.deleteNode(effects(bearer, "Test")[1])
		fill(health, {[injury]=wounds})
	end

	addEffect(orc, {sName="Prone; DEF: -3; MOVE: =1"})
	refreshed = 0
	fill(orc, {injury=1, ["attributes.dexterity"]=11})
	fill(orc, {injury=0, ["attributes.dexterity"]=12})
	fill(brawling, {level=13})
	assert(refreshed == 0, "a change that no effect depends on refreshed Move or the defenses")
	DB.deleteNode(effects(orc, "Prone")[1])
	local counts = {}
	for i,label in ipairs({"Rage; MOVE: +2; DEF: +1", "Rage; MOVE: +2 IF Fair; DEF: +1 IF Fair"}) do
		addEffect(orc, {sName=label})
		refreshed = 0
		fill(orc, {injury=10})
		counts[i] = refreshed
		expect(orc, {["attributes.move"]="5", effdodge=5})
		fill(orc, {injury=0})
		DB.deleteNode(effects(orc, "Rage")[1])
	end
	assert(counts[1] == counts[2], "Half Move & Dodge already refreshed Move and the defenses")
end)

--
-- NPC stat block import
--

local imported, messages = nil, {}
LibraryData = {getRootMapping = same}
ImportUtilityManager = {showRecord = function(kind, node) imported = kind == "npc" and node end}
ChatManager = {SystemMessageResource = function(...) table.insert(messages, table.concat({...}, " ")) end}

local function import(text)
	imported, messages = nil, {}
	assert(ImportNPCManager.performImport(text), "import refused")
	return imported
end
local function expectList(node, path, rows)
	local list = DB.getChildList(node, path)
	assert(#list == #rows, string.format("%s: expected %d rows, got %d", path, #rows, #list))
	for i,fields in ipairs(rows) do expect(list[i], fields) end
	return list
end
-- Imports a text and compares the sheet fields, abilities, attacks, defense entries, notes and number of chat messages
local function checkImport(text, result)
	local ok, err = pcall(function()
		local node = import(text)
		for path,value in pairs(result.fields or {}) do
			local got = DB.getValue(node, path, type(value) == "number" and 0 or "")
			assert(got == value, string.format("%s: expected %s, got %s", path, value, got))
		end
		for path,rows in pairs({["abilities.abilitieslist"]=result.abilities, ["combat.defenseslist"]=result.defenses}) do expectList(node, path, rows) end
		for _,kind in ipairs({"melee", "ranged"}) do
			local attacks = result[kind] or {}
			local names = {}
			for i,attack in ipairs(attacks) do names[i] = {name=attack[1]} end
			for i,weapon in ipairs(expectList(node, "combat." .. kind .. "combatlist", names)) do expectList(weapon, kind .. "modelist", attacks[i][2]) end
		end
		if result.text then expect(node, {text=result.text}) end
		for _,hit in ipairs(result.hits or {}) do
			local dr, unmatched = InjuryManager.getLocationDR(node, hit[1], hit[2])
			assert(dr == hit[3] and #unmatched == 0, string.format("%s at %s is DR %s", hit[2], hit[1], dr))
		end
		assert(#messages == (result.messages or 0), "messages: " .. table.concat(messages, "; "))
	end)
	assert(ok, text .. "\n" .. tostring(err))
end
local stats = "Test\nST: 10 HP: 10\n"

case("stat blocks fill in the NPC sheet and join the tracker", function()
	-- The creatures are made up, in the layouts of published stat blocks
	local tortoise = import([[
Kiln Tortoise
A hollow-shelled reptile of the ash flats. Potters bake
their wares inside it – the shell’s heat never drops
below a dull red. It grazes on charcoal . . .
ST: 19 HP: 21 Speed: 5.75
DX: 9 Will: 13 Move: 3
IQ: 2 Per: 8
HT: 14 FP: 15 SM: +1
Dodge: 8 Parry: N/A DR: 5
Beak (11): 2d-1 cutting. Reach C, 1.
Traits: Breath-Holding 2; Horizontal; Slow Eater;
Temperature Tolerance 6 (Heat); Unfazeable.
Skills: Brawling-11; Hiking-13.
Class: Slag Reptile (kept as livestock).
Notes: Rain halves its Move (p. 7). Hatchlings weigh 9 lbs.,
HP 6, DR 1, and nip for 1d-4 cutting. Leading one takes
Animal Handling-12.
]])
	expect(tortoise, {
		name="Kiln Tortoise", type="Slag Reptile", ["attributes.strength"]=19, ["attributes.dexterity"]=9, ["attributes.intelligence"]=2,
		["attributes.health"]=14, ["attributes.hitpoints"]=21, ["attributes.will"]=13, ["attributes.perception"]=8,
		["attributes.fatiguepoints"]=15, ["attributes.basicspeed"]="5.75", ["attributes.move"]="3", ["attributes.thrust"]="2d-1",
		["traits.sizemodifier"]="+1", ["traits.reach"]="C, 1", ["combat.dodge"]=8, ["combat.dr"]="5",
		["traits.description"]="Breath-Holding 2; Horizontal; Slow Eater; Temperature Tolerance 6 (Heat); Unfazeable",
		text="<p>A hollow-shelled reptile of the ash flats. Potters bake their wares inside it – the shell’s heat never drops "
			.. "below a dull red. It grazes on charcoal . . .</p>"
			.. "<p><b>Class:</b> Slag Reptile (kept as livestock).</p>"
			.. "<p><b>Notes:</b> Rain halves its Move (p. 7). Hatchlings weigh 9 lbs., HP 6, DR 1, and nip for 1d-4 cutting. Leading one takes "
			.. "Animal Handling-12.</p>",
	})
	assert(DB.getValue(tortoise, "combat.parry", 0) == 0 and #messages == 0)
	expectList(tortoise, "abilities.abilitieslist", {{name="Brawling", level=11}, {name="Hiking", level=13}})
	local beak = expectList(tortoise, "combat.meleecombatlist", {{name="Beak"}})[1]
	expectList(beak, "meleemodelist", {{name="", level=11, damage="2d-1 cut", basedamage="2d-1 cut", reach="C, 1", notes=""}})
	expect(track("npc", tortoise), {speed=5.75, hps=21, fps=15, basemove="3", space=2, reach=1})

	local heron = import([[
Frost Heron
A wading bird of blown ice, built to guard fish ponds.
ST: 10 HP: 8 Speed: 6.00
DX: 14 Will: 9 Move: 5
IQ: 6 Per: 12
HT: 10 FP: 13 SM: ‑1
Dodge: 9 Parry: 11 DR: 2
Chill Wake: Ponds freeze around its legs (see Cold, p. 12). The
sheet closes on swimmers for 1d crushing a minute, and thin
edges do 1d-3 cutting (a ST roll at -2
breaks free).
Bill (13): 1d+2 impaling at reach C, 1 or 1d-2 crushing
at reach C.
Traits: Doesn’t Sleep; Overconfidence (12);
Terrain Adaptation (Ice); Unhealing.
Skills: Spear-13.
Class: Construct.
Notes: Melts by midsummer. Its maker sells spare bills.
]])
	expect(heron, {
		name="Frost Heron", type="Construct", ["attributes.strength"]=10, ["attributes.dexterity"]=14, ["traits.sizemodifier"]="-1",
		["combat.dodge"]=9, ["combat.parry"]=11, ["combat.dr"]="2", ["traits.reach"]="C, 1",
		["traits.description"]="Doesn’t Sleep; Overconfidence (12); Terrain Adaptation (Ice); Unhealing",
	})
	local notes = DB.getValue(heron, "text")
	assert(notes:find("<p><b>Chill Wake:</b> Ponds freeze around its legs (see", 1, true)
		and notes:find("breaks free).</p><p><b>Notes:</b> Melts by midsummer. Its maker sells spare bills.</p>", 1, true), notes)
	assert(#messages == 0)
	expectList(heron, "abilities.abilitieslist", {{name="Spear", level=13}})
	local bill = expectList(heron, "combat.meleecombatlist", {{name="Bill"}})[1]
	expectList(bill, "meleemodelist", {
		{name="ct_damage_type_imp", level=13, damage="1d+2 imp", reach="C, 1", notes=""},
		{name="ct_damage_type_cr", level=13, damage="1d-2 cr", reach="C", notes=""},
	})
end)

case("wrapped columns, split words, shared stats, weapon choices and remarks survive a copy from a PDF", function()
	-- One stat to a line with wrapped columns, page numbers and words split by hyphens
	local warden = import(table.concat({
		"Reed Warden", "Wardens are tall, over\194\173", "grown, and slow to an-", "ger.", "ST: 16", "DX: 12", "IQ: 9", "HT: 12", "",
		"HP: 18*", "Will: 11", "Per: 10", "\226\128\131(Water Move 7)", "FP: N/A", "", "Speed: 6.00", "Move: 5", "", "Dodge: 9", "", "Page Header", "",
		"Parry/Block: 11", "", "DR: 3", "", "SM: *", "", "Thorn", "(14):", "1d+2 impal-", "ing. Reach C, 1.", "", "12", "",
		"Weapon (13 or 14): Billhook (2d+1 cutting or 1d+3", "impaling), or iron flail (2d+2 crushing, reach 1, 2*), etc. Reach 1.", "",
		"Traits: High Pain Threshold; Single-", "Minded; Vulnerability (Fire ¥2).", "",
		"Skills: Stealth-11 (15 if motionless in reeds); one of Axe/Mace-", "13, or Flail-14; Tracking-10†; Axe/Mace-12 or Two-", "Handed Axe/Mace-11; several other skills at 12+.", "",
		"Class: Plant? It bleeds, though.", "", "Notes: Wardens keep to the shal-", "lows.", "", "They never leave.",
	}, "\n"))
	expect(warden, {
		name="Reed Warden", type="Plant", ["attributes.hitpoints"]=18, ["attributes.perception"]=10, ["attributes.move"]="5 (Water Move 7)",
		["combat.parry"]=11, ["combat.block"]=11, ["combat.dr"]="3", ["traits.reach"]="1, 2*",
		["traits.description"]="High Pain Threshold; Single-Minded; Vulnerability (Fire ×2)",
		text="<p>Wardens are tall, overgrown, and slow to anger.</p><p><b>HP:</b> 18*</p><p><b>SM:</b> *</p>"
			.. "<p><b>Weapon:</b> Billhook (2d+1 cutting or 1d+3 impaling), or iron flail (2d+2 crushing, reach 1, 2*), etc. Reach 1.</p>"
			.. "<p><b>Stealth:</b> 11 (15 if motionless in reeds)</p><p><b>Skills:</b> one of Axe/Mace-13, or Flail-14</p>"
			.. "<p><b>Tracking:</b> 10 †</p><p><b>Skills:</b> Axe/Mace-12 or Two-Handed Axe/Mace-11</p><p><b>Class:</b> Plant? It bleeds, though.</p>"
			.. "<p><b>Notes:</b> Wardens keep to the shallows.</p><p>They never leave.</p>"
			.. "<h>import_npc_notes_unplaced</h><p>Page Header</p><p><b>Skills:</b> several other skills at 12+</p>",
	})
	expectList(warden, "abilities.abilitieslist", {
		{name="Stealth", level=11}, {name="Axe/Mace", level=13}, {name="Flail", level=14}, {name="Tracking", level=10},
		{name="Axe/Mace", level=12}, {name="Two-Handed Axe/Mace", level=11},
	})
	local thorn, weapon = unpack(expectList(warden, "combat.meleecombatlist", {{name="Thorn"}, {name="Weapon"}}))
	expectList(thorn, "meleemodelist", {{level=14, damage="1d+2 imp", reach="C, 1"}})
	expectList(weapon, "meleemodelist", {
		{name="Billhook (ct_damage_type_cut)", level=13, damage="2d+1 cut", reach="1", notes=""},
		{name="Billhook (ct_damage_type_imp)", level=13, damage="1d+3 imp", reach="1", notes=""},
		{name="Iron flail", level=13, damage="2d+2 cr", reach="1, 2*", notes=""},
	})
	local crab = import("Crab\nST: 10 Move: 6 (Ground or\nIQ: 2 Per: 9\nWater)/8 (Water)\nParry: 9 (unarmed)/ DR: 4\n11 (claw)\nSkills: Any two skills, at level 12.")
	expect(crab, {["attributes.move"]="6 (Ground or Water)/8 (Water)", ["combat.parry"]=9, ["combat.dr"]="4",
		text="<p><b>Parry:</b> 9 (unarmed)/ 11 (claw)</p><h>import_npc_notes_unplaced</h><p><b>Skills:</b> Any two skills, at level 12.</p>"})
end)

case("the short form without colons fills in HP, FP and DR that it leaves out", function()
	-- The short form of the Basic Set's animals
	local goat = import([[
Crag Goat
A sure-footed climber.
ST 11 is common; rams reach more.
ST 9; DX 13; IQ 3; HT 12.
Will 11; Per 12; Speed 6.25, Dodge 9;
Move 7 (Water Move 1).
SM ‑1 (2 hexes); 1,120 lbs.
Traits: DR 2; Hooves; Impaling Striker (Horns; Long); Quad-
ruped; Weak Bite.
Skills: Brawling-12; Climbing-15 (ewes have Climb-
ing-16 or better!).
Cost: $90.
]])
	expect(goat, {
		name="Crag Goat", ["attributes.strength"]=9, ["attributes.dexterity"]=13, ["attributes.intelligence"]=3, ["attributes.health"]=12,
		["attributes.hitpoints"]=9, ["attributes.fatiguepoints"]=12, ["attributes.will"]=11, ["attributes.perception"]=12,
		["attributes.basicspeed"]="6.25", ["attributes.move"]="7 (Water Move 1)", ["combat.dodge"]=9, ["combat.dr"]="2",
		["traits.sizemodifier"]="-1", ["traits.description"]="DR 2; Hooves; Impaling Striker (Horns; Long); Quadruped; Weak Bite",
		text="<p>A sure-footed climber. ST 11 is common; rams reach more.</p><p><b>SM:</b> -1 (2 hexes); 1,120 lbs</p>"
			.. "<p><b>Climbing:</b> 15 (ewes have Climbing-16 or better!)</p><p><b>Cost:</b> $90.</p>",
	})
	expectList(goat, "abilities.abilitieslist", {{name="Brawling", level=12}, {name="Climbing", level=15}})
	local kid = import("Kid\nST 4; DX 12; IQ 3; HT 11.\nWill 10; Per 11.\nSM ‑3; 20 lbs.\nTraits and Skills: As crag goat, but DR 1 (Skull only), plus Climbing-13.")
	expect(kid, {["attributes.hitpoints"]=4, ["traits.description"]="As crag goat, but DR 1 (Skull only), plus Climbing-13"})
	assert(DB.getValue(kid, "combat.dr", "") == "" and #messages == 0)
	expectList(kid, "abilities.abilitieslist", {{name="Climbing", level=13}})
	-- Line breaks after the first stat and between a label and its number
	for _,sStats in ipairs({"ST 11;\nDX 12; IQ 6; HT 13.", "ST\n11; DX 12; IQ 6; HT 13.", "ST 11; DX\n12; IQ 6; HT\n13.", "ST\n11\nDX\n12\nIQ\n6\nHT\n13"}) do
		expect(import("Stoat\n" .. sStats .. "\nWill 11; SM\n−2.\nTraits: Brave."), {
			name="Stoat", ["attributes.strength"]=11, ["attributes.dexterity"]=12, ["attributes.intelligence"]=6, ["attributes.health"]=13,
			["attributes.will"]=11, ["traits.sizemodifier"]="-2", ["traits.description"]="Brave", text="",
		})
	end
	local ghost = import("Ghost\nST: 0 HP: N/A\nHT: 10 FP: N/A\nTraits: DR 3.")
	expect(ghost, {["combat.dr"]="3"})
	assert(not DB.getValue(ghost, "attributes.hitpoints") and not DB.getValue(ghost, "attributes.fatiguepoints"), "HP or FP of N/A were filled in")
end)

case("a Size Modifier keeps a body shape letter only when the text has one", function()
	for text,result in pairs({
		["SM: +1S"]={"+1S"}, ["SM: 2u"]={"2u"}, ["SM: −1B"]={"-1B"}, ["SM +4b; 2 tons."]={"+4b", "+4b; 2 tons"},
		["SM: +1S (3 hexes)"]={"+1S", "+1S (3 hexes)"}, ["SM: +1 (3 hexes)"]={"+1", "+1 (3 hexes)"},
		["SM: +1 Sleek"]={"+1", "+1 Sleek"}, ["SM: +1Small"]={"+1", "+1Small"},
	}) do
		local beast = import("Beast\nST 20; DX 12; IQ 3; HT 12.\n" .. text .. "\nTraits: Quadruped.")
		expect(beast, {["traits.sizemodifier"]=result[1], text=result[2] and "<p><b>SM:</b> " .. result[2] .. "</p>" or ""})
	end
end)

case("a sentence after the skills does not become part of a skill's name", function()
	for label,note in pairs({Skills="<p><b>Skills:</b> A pack leader has Leadership-12, and Tactics-14.</p>", ["Traits and Skills"]=""}) do
		local wolf = import(stats .. label .. ": Brawling-14; Tactics-10. A pack leader has Leadership-12, and Tactics-14.")
		expectList(wolf, "abilities.abilitieslist", {{name="Brawling", level=14}, {name="Tactics", level=10}})
		assert(DB.getValue(wolf, "text", "") == note and #messages == 0, DB.getValue(wolf, "text", ""))
	end
end)

case("an abbreviation in brackets does not end the skill list", function()
	for _,label in ipairs({"Skills", "Traits and Skills"}) do
		local courtier = import(stats .. label .. ": Savoir-Faire-12 (16 vs. Nobles); Broadsword-15 (St. George school); Knife-12 (14, thrown). A guard has Knife-13.")
		expectList(courtier, "abilities.abilitieslist", {{name="Savoir-Faire", level=12}, {name="Broadsword", level=15}, {name="Knife", level=12}})
		assert(#messages == 0, label .. " left text over")
	end
end)

case("DR for a location or damage type is listed under Defenses and counts where the ruleset can apply it", function()
	for _,case in ipairs({
		-- DR, traits, list entries, then the DR of each location against each type
		{"1", "DR 2 vs. attacks on skull only; DR 1", {{dr="2", locations="Skull", drtypes="", name="DR 2 vs. attacks on skull only"}},
			{{"Skull", "cr", 3}, {"Torso", "cr", 1}, {"Arm", "cr", 1}}},
		{"1", "DR 2 (Partial, Arms and Legs)", {{dr="2", locations="Arms and legs"}}, {{"Leg", "cut", 3}, {"Face", "cut", 1}}},
		{"4", "DR 8 vs. cutting damage only", {{dr="0/8", locations="All, Eyes", drtypes="*/cut"}},
			{{"Torso", "cut", 12}, {"Eye", "cut", 12}, {"Torso", "imp", 4}, {"Arm", "imp", 4}, {"Eye", "imp", 4}}},
		{"0", "DR 5 (Limited, Crushing and Impaling)", {{dr="0/5", drtypes="*/cr, imp"}}, {{"Hand", "imp", 5}, {"Hand", "pi", 0}}},
		{"6 (4 vs. crushing, 9 vs. burning)", "Tough", {{name="DR 6 (4 vs. crushing, 9 vs. burning)", dr="6/4/9", drtypes="*/cr/burn", locations="All, Eyes"}},
			{{"Torso", "cr", 4}, {"Foot", "cut", 6}, {"Eye", "cut", 6}, {"Torso", "burn", 9}}},
		{"2 (4 on skull)", "Tough", {{dr="2", locations="Skull"}}, {{"Skull", "cr", 4}, {"Torso", "cr", 2}}},
		-- A condition on the DR stat itself, which a trait can repeat
		{"2 (Skull only)", "Tough", {{dr="2", locations="Skull", name="DR 2 (Skull only)"}}, {{"Skull", "cr", 2}, {"Torso", "cr", 0}, {"Arm", "cr", 0}}},
		{"2 (Skull)", "DR 1; DR 2 (Skull only)", {{dr="2", locations="Skull"}}, {{"Skull", "cr", 3}, {"Torso", "cr", 1}}},
		{"2 (4 on skull)", "DR 2; DR 2 (Skull only)", {{dr="2", locations="Skull"}}, {{"Skull", "cr", 4}, {"Torso", "cr", 2}}},
		{"3* (torso only)", "Tough", {{dr="3*", locations="Torso"}}, {{"Torso", "cut", 3}, {"Arm", "cut", 0}}},
		{"5 (Limited, Crushing)", "DR 5 (Limited, Crushing)", {{dr="0/5", locations="All, Eyes", drtypes="*/cr"}}, {{"Torso", "cr", 5}, {"Torso", "cut", 0}}},
		{"2 (front only)", "Tough", {{dr="2", locations="", name="DR 2 (front only)"}}, {{"Torso", "cr", 0}}, 1},
		-- Listed for the GM, but not counted
		{"3", "DR 10 vs. heat/fire only; DR 2 vs. attacks on back torso only; DR 9 vs. all magic; DR 1 (Torso only)",
			{{dr="10", locations="", name="DR 10 vs. heat/fire only"}, {dr="2", locations=""}, {dr="9", locations=""}, {dr="1", locations=""}},
			{{"Torso", "burn", 3}, {"Arm", "burn", 3}}, 1},
		{"3 (not vs. silver)", "Tough", {}, {{"Torso", "cut", 3}}},
		{nil, "DR 2 (Torso only); DR 3 (Skull only)", {{dr="2", locations="Torso"}, {dr="3", locations="Skull"}},
			{{"Torso", "cut", 2}, {"Arm", "cut", 0}, {"Skull", "cut", 3}}},
	}) do
		checkImport(stats .. (case[1] and "DR: " .. case[1] .. "\n" or "") .. "Traits: " .. case[2] .. ".", {defenses=case[3], hits=case[4], messages=case[5]})
	end
end)

case("imported attacks keep their damage, reach and ranged values, and anything else goes to the mode's notes", function()
	for _,case in ipairs({
		{"2d+1(2) impaling. Reach 1, 2*.", {damage="2d+1(2) imp", reach="1, 2*", notes=""}},
		{"2d+1(4) impaling. Reach 1.", {damage="2d+1(4) imp", reach="1", notes=""}},
		{"1d – 1 large piercing damage. Reach C-1.", {damage="1d-1 pi+", reach="C-1", notes=""}},
		{"1d cutting plus 2d toxic follow-up. Reach C, 2 attacks per turn.", {damage="1d cut, 2d tox", reach="C", notes="follow-up. 2 attacks per turn."}},
		{"No damage, but grapples the target. Reach C.", {damage="", reach="C", notes="No damage, but grapples the target."}},
		{"6dx2 crushing explosion", {damage="6dx2 cr exp", notes=""}},
		{"Up to two attacks! 2d cutting. Treat as a weapon! Reach C, 1.", {damage="2d cut", reach="C, 1", notes="Up to two attacks! Treat as a weapon!"}},
		{"2 points burning. Long arms have reach C-2.", {damage="2 burn", reach="C-2", notes="Long arms have reach C-2."}},
		{"Holds on until both reach 5 FP. This does 1d-1 cutting each turn.", {damage="1d-1 cut", notes="Holds on until both reach 5 FP. This does 1d-1 cutting each turn."}},
		{"1d impaling + follow-up 2d toxic, or 1d with a successful HT roll. Reach C.",
			{damage="1d imp", reach="C", notes="+ follow-up 2d toxic, or 1d with a successful HT roll."}},
		{"One effect of the GM’s choice: 1d burning or 1d corrosion.", {damage="", notes="One effect of the GM’s choice: 1d burning or 1d corrosion."}},
	}) do
		checkImport(stats .. "Strike (12): " .. case[1], {melee={{"Strike", {case[2]}}}})
	end
	local archer = import(stats .. "Bow (14): 1d+2 impaling. Acc 2, Range 150/200, RoF 1, Shots 1(2), Bulk -7.\nSpear (13): 1d+3 impaling at reach 1 or 1d+3 impaling, reach 1, Acc 2, Range 10/15.")
	local bow, spear = unpack(expectList(archer, "combat.rangedcombatlist", {{name="Bow", bulk=-7}, {name="Spear"}}))
	expectList(bow, "rangedmodelist", {{level=14, damage="1d+2 imp", acc=2, range="150/200", rof="1", shots="1(2)", notes=""}})
	expectList(spear, "rangedmodelist", {{level=13, damage="1d+3 imp", acc=2, range="10/15", notes="reach 1."}})
	expectList(expectList(archer, "combat.meleecombatlist", {{name="Spear"}})[1], "meleemodelist", {{level=13, damage="1d+3 imp", reach="1"}})
	for _,case in ipairs({
		{"2d cutting or impaling. Reach C-3.", {{damage="2d cut", reach="C-3"}, {damage="2d imp", reach="C-3"}}},
		{"2d+1 cutting, 2d impaling (may get stuck), or 1d impaling. Reach 1.",
			{{damage="2d+1 cut", reach="1"}, {damage="2d imp", reach="1", notes="(may get stuck)"}, {damage="1d imp", reach="1"}}},
		{"2d cutting, crushing, or impaling. Reach 1.",
			{{name="ct_damage_type_cut", damage="2d cut", reach="1", notes=""}, {damage="2d cr", reach="1", notes=""}, {damage="2d imp", reach="1", notes=""}}},
		{"1d+1 cutting or impaling or crushing. Reach C.", {{damage="1d+1 cut", reach="C"}, {damage="1d+1 imp", reach="C"}, {damage="1d+1 cr", reach="C", notes=""}}},
		{"2d cutting or impaling, toxic follow-up.", {{damage="2d cut", notes="toxic follow-up."}, {damage="2d imp", notes="toxic follow-up."}}},
	}) do
		checkImport(stats .. "Strike (12): " .. case[1], {melee={{"Strike", case[2]}}})
	end
	local spitter = import(stats .. "Spit (14): Costs 1 FP per use. 1d corrosion. Ranged, with Acc 3, 1/2D 10, Max 1,100.\n"
		.. "Dart (13): 1d-2 impaling. Ranged, with Acc 1, Max 20, RoF 1, Shots 1(2), Bulk ‑3.\n"
		.. "Rifle (13): 5d pi. Acc 5, Range 500/3,500, RoF 9!, Shots 30+1(3), Bulk -5, Rcl 2.")
	local spit, dart, rifle = unpack(expectList(spitter, "combat.rangedcombatlist", {{name="Spit"}, {name="Dart", bulk=-3}, {name="Rifle", bulk=-5}}))
	expectList(spit, "rangedmodelist", {{level=14, damage="1d cor", acc=3, range="10/1,100", notes="Costs 1 FP per use."}})
	expectList(dart, "rangedmodelist", {{level=13, damage="1d-2 imp", acc=1, range="20", rof="1", shots="1(2)", notes=""}})
	expectList(rifle, "rangedmodelist", {{level=13, damage="5d pi", acc=5, range="500/3,500", rof="9!", shots="30+1(3)", rcl=2, notes=""}})
end)

case("text the import cannot place is kept in Notes, and text without stats adds no NPC", function()
	local odd = import("Ogre & Son\r\nBig.\r\n\r\nMean.\r\nST: 20 HP: 20 Parry: 11 (x2)\r\nDR: 2 (4 on\r\nskull)\r\nUnlabelled <text>\r\n"
		.. "Skills: Axe/Mace–13; Guns (Pistol; TL8)-12; Stealth\r\nClass: Humanoid")
	expect(odd, {
		name="Ogre & Son", type="Humanoid", ["combat.parry"]=11, ["combat.dr"]="2 (4 on skull)",
		text="<p>Big.</p><p>Mean.</p><p><b>Parry:</b> 11 (x2)</p><h>import_npc_notes_unplaced</h><p>Unlabelled &lt;text&gt;</p><p><b>Skills:</b> Stealth</p>",
	})
	expectList(odd, "abilities.abilitieslist", {{name="Axe/Mace", level=13}, {name="Guns (Pistol; TL8)", level=12}})
	assert(#messages == 1 and messages[1] == "import_npc_message_unplaced Ogre & Son")
	local count = DB.getChildCount("npc")
	for _,text in ipairs({"", "Just some text\nwithout stats"}) do
		messages = {}
		assert(not ImportNPCManager.performImport(text) and messages[1] == "import_npc_message_nostats")
	end
	assert(DB.getChildCount("npc") == count, "a refused import added an NPC")
end)

case("a skill list can mix commas and semicolons", function()
	for _,case in ipairs({
		{"Skills: Brawling-14, Stealth-12 (15 in reeds); Guns (Pistol, Rifle)-13, and Tracking–11",
			{{name="Brawling", level=14}, {name="Stealth", level=12}, {name="Guns (Pistol, Rifle)", level=13}, {name="Tracking", level=11}}, "<p><b>Stealth:</b> 12 (15 in reeds)</p>"},
		{"Skills: Brawling-14; two of Climbing, Swimming and Tracking", {{name="Brawling", level=14}},
			"<h>import_npc_notes_unplaced</h><p><b>Skills:</b> two of Climbing, Swimming and Tracking</p>", 1},
		{"Traits and Skills: Brave, Keen Eyes, Climbing-10; Brawling-14, Stealth-12", {{name="Climbing", level=10}, {name="Brawling", level=14}, {name="Stealth", level=12}}, ""},
	}) do
		checkImport(stats .. case[1] .. ".", {abilities=case[2], text=case[3], messages=case[4]})
	end
end)

case("other labels, commas in numbers, DR remarks and tight beams keep the values around them", function()
	for _,case in ipairs({
		-- text after the name, sheet fields, notes, chat messages
		{"ST: 13 HP: 14\nDX: 11 Will: 10\nSize: 2\nHT: 12 FP: 13\nDodge: 9 Parry: 11 DR: 2\nTraits: Brave.",
			{["attributes.health"]=12, ["attributes.fatiguepoints"]=13, ["combat.dodge"]=9, ["combat.parry"]=11, ["combat.dr"]="2"}, "<p><b>Size:</b> 2</p>", 0},
		{"ST: 13 HP: 14\nSize: 2 HT: 12 FP: 13\n\nWeight: 90 lbs.\n\nMove: 6 (Ground or\nIQ: 2 Per: 9\nWater)/8 (Water)\nDodge: 8\nTerror: A Will roll at -2.",
			{["attributes.health"]=12, ["attributes.fatiguepoints"]=13, ["attributes.move"]="6 (Ground or Water)/8 (Water)", ["attributes.perception"]=9},
			"<p><b>Size:</b> 2</p><p><b>Weight:</b> 90 lbs.</p><p><b>Terror:</b> A Will roll at -2.</p>", 0},
		{"ST: 13 HP: 14\nHT: 12 Basic Speed: 6.00\nBasic Move: 6\nDodge: 9 DR: 2", {["attributes.basicspeed"]="6.00", ["attributes.move"]="6", ["combat.dodge"]=9, ["combat.dr"]="2"}, "", 0},
		{"ST 13; DX 11; IQ 9; HT 12.\nDamage 1d/2d-1; BL 34; HP 15; Will 9.\nBasic Speed 6.25; Dodge 9.",
			{["attributes.hitpoints"]=15, ["attributes.will"]=9, ["attributes.basicspeed"]="6.25", ["combat.dodge"]=9},
			"<h>import_npc_notes_unplaced</h><p>Damage 1d/2d-1; BL 34</p>", 1},
		{"ST 13; DX 11; IQ 9; HT 11.\nDamage 1d/2d-1; BL 34 lbs.; HP 14; Will 8; Per 10; FP 12.\nBasic Speed 5.50; Dodge 8.",
			{["attributes.hitpoints"]=14, ["attributes.will"]=8, ["attributes.perception"]=10, ["attributes.fatiguepoints"]=12, ["combat.dodge"]=8},
			"<h>import_npc_notes_unplaced</h><p>Damage 1d/2d-1; BL 34 lbs.</p>", 1},
		{"ST: 13 HP: 14\nIn its other form, ST 20; DX 8.", {["attributes.strength"]=13}, "<h>import_npc_notes_unplaced</h><p>In its other form, ST 20; DX 8.</p>", 1},
		{"ST: 1,300 HP: 1,200,000\nDR: 1,000", {["attributes.strength"]=1300, ["attributes.hitpoints"]=1200000, ["combat.dr"]="1000"}, "", 0},
		{"ST: 13 HP: 14, 20 enraged", {["attributes.hitpoints"]=14}, "<p><b>HP:</b> 14, 20 enraged</p>", 0},
		{"ST: 13 HP: 14\nDR: 2 (4 on\nskull)\nTerror Aura: A Fright Check within two yards.", {["combat.dr"]="2 (4 on skull)"},
			"<p><b>Terror Aura:</b> A Fright Check within two yards.</p>", 0},
		{"ST: 13 HP: 14\nSkills: None.", {}, "", 0}, {"ST: 13 HP: 14\nSkills: N/A", {}, "", 0}, {"ST: 13 HP: 14\nSpells: –", {}, "", 0},
	}) do
		local node = import("Beast\n" .. case[1])
		expect(node, case[2])
		assert(DB.getValue(node, "text", "") == case[3] and #messages == case[4], case[1] .. ": " .. DB.getValue(node, "text", ""))
	end
	for _,case in ipairs({
		-- traits, DR, defense entries, chat messages, DR against a hit to the arm
		{"DR 4 (Tough Skin); Night Vision 5", "4*", 0, 0, 4}, {"DR 4 (Flexible) [12]", "4*", 0, 0, 4}, {"DR 2 (Can’t Wear Armor)", "2", 0, 0, 2},
		{"DR 6 (Ablative; Hardened 1)", "6", 0, 0, 6}, {"DR 2; DR 3 (Tough Skin)", "5", 0, 0, 5}, {"DR 4 (Tough Skin); DR 2 (Skull only)", "4*", 1, 0, 4},
		{"DR 9 vs. all magic", nil, 1, 1, 0}, {"DR 4 (Tough Skin, Heat only)", nil, 1, 1, 0},
	}) do
		local node = import("Beast\nST: 13 HP: 14\nTraits: " .. case[1] .. ".")
		assert(DB.getValue(node, "combat.dr") == case[2] and #DB.getChildList(node, "combat.defenseslist") == case[3] and #messages == case[4], case[1])
		assert(InjuryManager.getLocationDR(node, "Arm", "cr") == case[5], case[1])
	end
	assert(messages[1] == "import_npc_message_uncounted_dr Beast")
	expectList(import("Beast\nST: 13 HP: 14 DR: 4\nTraits: DR 4 (Tough Skin)."), "combat.defenseslist", {})
	assert(#messages == 0, "DR already counted in the stats was reported")
	expectList(import("Beast\nST: 13 HP: 14 DR: 4\nTraits: DR 42 (Ablative)."), "combat.defenseslist", {{dr="42", locations="", name="DR 42 (Ablative)"}})
	assert(#messages == 1, "DR beyond the stats was dropped")
	for _,case in ipairs({
		{"3d(2) tight-beam burning. Acc 12, Range 300/900.", "3d(2) burn", "tight-beam."}, {"1d piercing incendiary. Acc 2.", "1d pi inc", ""},
		{"2d tight-beam burning plus 1d toxic. Acc 1.", "2d burn, 1d tox", "tight-beam."}, {"1d tight-beam. Acc 1.", "1d", "tight-beam."},
	}) do
		checkImport(stats .. "Laser (15): " .. case[1], {ranged={{"Laser", {{damage=case[2], notes=case[3]}}}}})
	end
end)

case("flexible DR on the DR line or in a trait that repeats it stays flexible", function()
	for _,case in ipairs({
		-- DR line, traits, DR on the sheet, flexible, DR of the skull
		{"4 (Tough Skin)", "Brave", "4* (Tough Skin)", true, 4}, {"4 (Flexible)", "DR 4 (Flexible)", "4* (Flexible)", true, 4}, {"4", "DR 4 (Tough Skin)", "4*", true, 4},
		{"4*", "DR 4 (Tough Skin)", "4*", true, 4}, {"2 (4 on skull)", "DR 2 (Tough Skin)", "2* (4 on skull)", true, 4},
		{"6 (4 vs. crushing)", "DR 6 (Tough Skin)", "6* (4 vs. crushing)", true, 4},
		{"4 (Ablative)", "Brave", "4 (Ablative)", false, 4}, {"4", "DR 2; DR 2 (Tough Skin)", "4", false, 4}, {"6", "DR 4 (Tough Skin)", "6", false, 6},
	}) do
		local node = import("Beast\nST: 13 HP: 14 DR: " .. case[1] .. "\nTraits: " .. case[2] .. ".")
		expect(node, {["combat.dr"]=case[3]})
		local _,_,layers = InjuryManager.getLocationDR(node, "Torso", "cr")
		assert((layers ~= nil) == case[4] and InjuryManager.getLocationDR(node, "Skull", "cr") == case[5], case[1] .. " with " .. case[2])
	end
end)

case("tabs, line breaks and hidden characters of web pages and word processors keep the stats", function()
	local newt = {name="Newt", ["attributes.strength"]=13, ["attributes.hitpoints"]=14, ["attributes.health"]=12, ["traits.sizemodifier"]="+1", ["combat.dodge"]=9, ["combat.dr"]="2"}
	for _,text in ipairs({
		"Newt\nST:\t13\tHP:\t14\nHT:\t12\tSM:\t+1\nDodge:\t9\tFP:\tN/A\tDR:\t2",
		"Newt\nST:\n13 HP:\n14\nHT:\n12\nSM:\n+1\nFP:\nNone\nDodge:\n9\nDR:\n2",
		"\239\187\191Newt\11\226\128\139ST:\226\128\139 13 HP: 14\r\nHT: 12 SM: +1\226\128\168Dodge: 9 FP: – DR: 2",
		"Newt\nST 13\tHP 14\nHT 12\tSM +1\nDodge 9\tDR 2\tFP: N/A",
		"Newt\nST\t13\tHP\t14\nHT\t12\tSM\t+1\nDodge\t9\tDR\t2\tFP\tN/A",
		"Newt\n\226\128\142ST: 13 HP: 14\n\226\128\143HT: 12\nSM:\n\n+1\n\nDodge:\n\n9\n\nFP:\n\nN/A\n\nDR:\n\n2",
		"Newt\nST:\194\16013 HP:\194\16014\nHT:\194\16012 SM:\194\160+1\nDodge:\194\1609 FP:\194\160– DR:\194\1602",
	}) do
		checkImport(text, {fields=newt, text=""})
		assert(not DB.getValue(imported, "attributes.fatiguepoints"), "a blank FP was filled in")
	end
	checkImport("57\nNewt\nA small lizard.\nST: 13 HP: 14", {fields={name="Newt"}, text="<p>A small lizard.</p>"})
	for _,case in ipairs({
		-- A remark or a name over several lines
		{"Newt\nST: 13 HP: 14\nTail (14): 2d cutting. Reach C.\nBog Wail (Resisted\nby Will-3): 3d toxic. Range 20.",
			{melee={{"Tail", {{damage="2d cut", reach="C"}}}}, text="<p><b>Bog Wail (Resisted by Will-3):</b> 3d toxic. Range 20.</p>"}},
		{"Newt\nST: 13 HP: 14\nDR: 4 (8 vs. crushing and cutting attacks,\nbut none at all against cold or\nenchanted iron)\nTraits: Brave.",
			{fields={["combat.dr"]="4 (8 vs. crushing and cutting attacks, but none at all against cold or enchanted iron)", ["traits.description"]="Brave"}, defenses={{dr="4/8", drtypes="*/cr, cut"}}}},
		{"Newt\nST: 13 HP: 14\nTail\n(14 or 15): 2d cutting. Reach C.", {melee={{"Tail", {{level=14, damage="2d cut"}}}}}},
		-- Values split at a slash or hyphen
		{"Newt\nST: 13 HP: 14\nParry/\nBlock: 10\nSling (14): 1d+2 impaling. Acc 2, Range 150/\n200, RoF 1.\nTail (13): 1d cutting. Reach 1-\n4*.\nTraits: Terrain Adaptation (Ice/\nSnow).\nSkills: Two-Handed Axe/\nMace-14.",
			{fields={["combat.parry"]=10, ["combat.block"]=10, ["traits.description"]="Terrain Adaptation (Ice/Snow)"}, abilities={{name="Two-Handed Axe/Mace", level=14}},
				ranged={{"Sling", {{range="150/200", notes=""}}}}, melee={{"Tail", {{reach="1-4*"}}}}, text=""}},
		{"Newt\nST:\t13\tHP:\t14\nSize:\t2\tHT:\t12\nHeight:\n7\nDodge: 9", {fields={["attributes.health"]=12, ["combat.dodge"]=9}, text="<p><b>Size:</b> 2</p><p><b>Height:</b> 7</p>"}},
		{"Newt\nST: 13 HP: 14\nBlock:\n\n• Bite (12): 1d cutting. Reach C.\n\tTreat as a weapon.", {melee={{"Bite", {{damage="1d cut", reach="C", notes="Treat as a weapon."}}}}, text=""}},
		{"Newt\nST: 13 HP: 14 Will:\n\n11\n\nDodge: 9 Block:\n9mm Pistol (14): 2d+2 piercing. Acc 2, Range 150/1,900.",
			{fields={["attributes.will"]=11, ["combat.dodge"]=9, ["combat.block"]=0}, ranged={{"9mm Pistol", {{level=14, damage="2d+2 pi", range="150/1,900"}}}}, text=""}},
		{"Newt\nST: 13 HP: 14\nWeapons:\n\n9mm Pistol (14 or 15): 2d+2 piercing. Acc 2, Range 150/1,900.", {ranged={{"9mm Pistol", {{level=14}}}}}},
		{"Newt\n•\tST: 13\n•\tHP: 14\n•\tBite (12): 1d cutting. Reach C.\n•\tTraits: Brave\n•\tSkills: Brawling-13\n•\tNotes: It bites.",
			{fields={["traits.description"]="Brave"}, melee={{"Bite", {{level=12, reach="C"}}}}, abilities={{name="Brawling", level=13}}, text="<p><b>Notes:</b> It bites.</p>"}},
		{"Newt\n•\tST: 13\n•\tDamage: 1d/2d-1\n•\tHP: 14\n•\tSM +1\n•\tDR: 2\n•\tBite (12): 1d cutting. Reach C.\n\nFrog\n•\tST: 7\n•\tTongue (10): 1d-3 crushing. Reach C.\n•\tTraits: Shy; DR 1.",
			{fields={["attributes.hitpoints"]=14, ["traits.sizemodifier"]="+1", ["combat.dr"]="2", ["traits.description"]=""}, melee={{"Bite", {{level=12, reach="C"}}}}, messages=1}},
		{"Newt\n•\tST 13\n•\tHT 12\n•\tDamage: Thrust 1d, Swing 2d-1; Basic Lift: 34 lbs.\n•\tHP 14\n•\tDR 2\n•\tParry:\n•\tTraits: Brave",
			{fields={["attributes.hitpoints"]=14, ["combat.dr"]="2", ["combat.parry"]=0, ["traits.description"]="Brave"}, text="<p><b>Damage:</b> Thrust 1d, Swing 2d-1; Basic Lift: 34 lbs.</p>"}},
		-- An empty cell at the end of a line, an attack in the cell after a label, and a value that is not a number
		{"Newt\nST:\t13\tHP:\t14\nDodge:\t9\tBlock:\t\nAttacks:\tBite (12): 1d cutting. Reach C.\nLanguages:\tCommon\nSpells:\t\nSkills:\tBrawling-13",
			{fields={["combat.dodge"]=9, ["combat.block"]=0}, melee={{"Bite", {{level=12, damage="1d cut", reach="C"}}}}, abilities={{name="Brawling", level=13}}}},
		{"Newt\nST:\t13\tHP:\t14\nLanguages:\tCommon\nDodge:\t9", {fields={["combat.dodge"]=9}, text="<p><b>Languages:</b> Common</p>"}},
		-- Page numbers without blank lines around them
		{"Newt\nST: 13 HP: 14\nSkills: Brawling-13, Stealth-12\n64\nClass: Animal\n65\nNotes: It bites.",
			{fields={type="Animal"}, abilities={{name="Brawling"}, {name="Stealth", level=12}}, text="<p><b>Notes:</b> It bites.</p>"}},
		{"Newt\nST: 13 HP: 14\nBite (12): 1d cutting. Reach C.\n57\nSkills: Brawling-13; Stealth-12.\n58\nNotes: Its cooldown is long.\n12\nseconds pass.",
			{melee={{"Bite", {{damage="1d cut", notes=""}}}}, abilities={{name="Brawling"}, {name="Stealth", level=12}}, text="<p><b>Notes:</b> Its cooldown is long. 12 seconds pass.</p>"}},
		{"Newt\nST: 13 HP: 14\nSpeed: 5½\nTail (12): 1d crushing. Takes 2½ seconds.\nTraits: DR 4 (\239\172\130exible); Semi‑Upright.",
			{fields={["attributes.basicspeed"]="5.5", ["combat.dr"]="4*", ["traits.description"]="DR 4 (flexible); Semi-Upright"}, melee={{"Tail", {{notes="Takes 2.5 seconds."}}}}}},
		{"Newt\nST 1,300; DX 12; IQ 6; HT 12.", {fields={["attributes.strength"]=1300, ["attributes.dexterity"]=12, ["attributes.hitpoints"]=1300}}},
	}) do
		checkImport(case[1], case[2])
	end
end)

case("labels the sheet does not know and remarks between the stats leave the stats around them alone", function()
	for _,case in ipairs({
		{"ST: 13 HP: 14\nBasic Lift: 34 lbs.\nDamage: 1d/2d-1\nDodge: 8\nTraits: Brave", {fields={["combat.dodge"]=8, ["traits.description"]="Brave"}, text="<p><b>Basic Lift:</b> 34 lbs.</p><p><b>Damage:</b> 1d/2d-1</p>"}},
		{"ST 11; DX 12; IQ 9; HT 12.\nWeight: 90 lbs.\nWill 11; Dodge 9.", {fields={["attributes.will"]=11, ["combat.dodge"]=9}, text="<p><b>Weight:</b> 90 lbs.</p>"}},
		{"ST: 13 HP: 14\nLanguages: Common (Native), Goblin (Broken), Draconic\nHT: 12 Dodge: 9", {fields={["attributes.health"]=12, ["combat.dodge"]=9}, text="<p><b>Languages:</b> Common (Native), Goblin (Broken), Draconic</p>"}},
		{"ST: 13 HP: 14\nBasic Speed/Move: 5.75/5", {fields={["attributes.basicspeed"]="5.75", ["attributes.move"]="5"}, text=""}},
		{"ST: 13, Move: 5/10\n(Air), Dodge: 9, Parry: 10, DR: 2, SM: +1, HP: 14",
			{fields={["attributes.move"]="5/10 (Air)", ["attributes.hitpoints"]=14, ["combat.dodge"]=9, ["combat.parry"]=10, ["combat.dr"]="2", ["traits.sizemodifier"]="+1"}, text=""}},
		-- The rest of a value at the start of a line
		{"ST: 13 HP: 14 BL:\n34 Speed: 5.75 Move: 5", {fields={["attributes.basicspeed"]="5.75", ["attributes.move"]="5"}, text="<p><b>HP:</b> 14 BL: 34</p>"}},
		{"ST: 13 HP: 14 Move: 5/\n10 SM: +1", {fields={["attributes.move"]="5/10", ["traits.sizemodifier"]="+1"}, text=""}},
		{"ST 13; DX 11; IQ 9; HT 12.\nLanguages: Common (Native), Goblin (Broken), Draconic\nHP 14; Will 10.\nDodge 9.",
			{fields={["attributes.hitpoints"]=14, ["attributes.will"]=10, ["combat.dodge"]=9}, text="<p><b>Languages:</b> Common (Native), Goblin (Broken), Draconic</p>"}},
		{"ST: 13 HP: 14 DR: 2\n\n30 newts live in the swamp north of the village.\nTraits: Brave", {fields={["combat.dr"]="2", ["traits.description"]="Brave"}, messages=1}},
		{"ST: 13 HP: 14\nDamage: Thrust 1d, Swing 2d-1; Basic Lift: 34 lbs.\nBasic Speed: 5.75\nDodge: 9",
			{fields={["attributes.basicspeed"]="5.75", ["combat.dodge"]=9}, text="<p><b>Damage:</b> Thrust 1d, Swing 2d-1; Basic Lift: 34 lbs.</p>"}},
		{"ST 13 [30]; DX 11 [20]; IQ 9 [–20]; HT 12 [20].\nWill 10 [5]; Dodge 9.", {fields={["attributes.strength"]=13, ["attributes.hitpoints"]=13, ["attributes.will"]=10, ["combat.dodge"]=9}}},
		-- Two lines of the short form in one
		{"ST 13; DX 11; IQ 6; HT 12. Will 10; Per 11; Dodge 9. Basic Speed 5.75. SM +1; 300 lbs.",
			{fields={["attributes.health"]=12, ["attributes.will"]=10, ["attributes.basicspeed"]="5.75", ["combat.dodge"]=9, ["traits.sizemodifier"]="+1"}, text="<p><b>SM:</b> +1; 300 lbs</p>"}},
		{"ST: 13; DX: 12; IQ: 5; HT: 12.\nDamage: 1d/2d-1; BL: 34 lbs.; HP: 15; Will: 11; Per: 12; FP: 13.\nBasic Speed: 6.00; Basic Move: 6; Dodge: 9.",
			{fields={["attributes.hitpoints"]=15, ["attributes.will"]=11, ["attributes.fatiguepoints"]=13, ["attributes.move"]="6", ["combat.dodge"]=9}, text="<p><b>Damage:</b> 1d/2d-1; BL: 34 lbs.</p>"}},
		{"ST: 13 HP: 14\nTerror Aura: Everyone who sees the newt must make a Will: roll or lose HP: 3.",
			{fields={["attributes.hitpoints"]=14}, text="<p><b>Terror Aura:</b> Everyone who sees the newt must make a Will: roll or lose HP: 3.</p>"}},
		{"ST: 13 HP: 14\nHT: 11 Speed: 6 Size: 2\nMove: 7 Weight: 90 lbs.\nDodge: 9",
			{fields={["attributes.basicspeed"]="6", ["attributes.move"]="7", ["combat.dodge"]=9}, text="<p><b>Size:</b> 2</p><p><b>Weight:</b> 90 lbs</p>"}},
		{"ST 13; DX 11; IQ 6; HT 12.\nFP N/A; Will 10; Dodge 9; Parry None.", {fields={["attributes.fatiguepoints"]=0, ["attributes.will"]=10, ["combat.dodge"]=9}, text=""}},
		{"Size: 2 ST: 13 HP: 14\nHT: 12", {fields={["attributes.strength"]=13, ["attributes.hitpoints"]=14, ["attributes.health"]=12}, text="<p><b>Size:</b> 2</p>"}},
		{"Beware: Its ST: 13 at birth.\nST: 15", {fields={["attributes.strength"]=15}, text="<p>Beware: Its ST: 13 at birth.</p>"}},
		{"ST: 13 HP: 14\nDodge: 9 Parry: 10\n(unarmed) DR: 4", {fields={["combat.dodge"]=9, ["combat.parry"]=10, ["combat.dr"]="4"}, text="<p><b>Parry:</b> 10 (unarmed)</p>"}},
		{"ST: 13 HP: 14\nDodge/Parry/Block: 9/10/N/A", {fields={["combat.dodge"]=9, ["combat.parry"]=10}, text=""}},
		{"ST: 13 HP: 14\nParry/Block: 10 (two/turn)/9", {fields={["combat.parry"]=10, ["combat.block"]=9}, text="<p><b>Parry:</b> 10 (two/turn)</p>"}},
		{"ST: 13 HP: 14 Air Move: 14\nDX: 11 Move: 6", {fields={["attributes.move"]="6"}, text="<p><b>Air Move:</b> 14</p>"}},
		{"ST: 13 HP: 14\nMove: 6 (Air Move: 14)\nDX: 11", {fields={["attributes.move"]="6 (Air Move: 14)", ["attributes.dexterity"]=11}, text=""}},
		{"ST: 13 HP: 14\nDR: Special (see p. 14)", {fields={["combat.dr"]=""}, text="<p><b>DR:</b> Special (see p. 14)</p>"}},
		{"ST: 13 HP: 14\nTraits: Luck.\nDodge: 9 Parry: 10", {fields={["combat.dodge"]=0}, text="<h>import_npc_notes_unplaced</h><p>Dodge: 9 Parry: 10</p>", messages=1}},
	}) do
		checkImport("Newt\n" .. case[1], case[2])
	end
end)

case("only the first of two stat blocks is imported, and the rest is kept in Notes", function()
	for _,rat in ipairs({"Bog Rat\nST 1; DX 14; IQ 2; HT 11.\nTraits: DR 1; Sharp Teeth.\nSkills: Stealth-15.", "Bog Rat\nST: 1 HP: 2\nTraits: DR 1; Sharp Teeth.\nSkills: Stealth-15."}) do
		local lines = "<p>" .. rat:gsub("\n", "</p><p>") .. "</p>"
		checkImport("Hog\nST 9; DX 13; IQ 3; HT 12.\nTraits: DR 2; Brave.\nSkills: Brawling-14.\n" .. rat, {
			fields={name="Hog", ["attributes.strength"]=9, ["combat.dr"]="2", ["traits.description"]="DR 2; Brave"}, abilities={{name="Brawling", level=14}},
			text="<h>import_npc_notes_unplaced</h>" .. lines, messages=1,
		})
	end
	checkImport("Ghost\nST: N/A HP: 10\nTraits: DR 2.\nBog Rat\nST: 1 HP: 2\nTraits: DR 1.", {fields={["combat.dr"]="2", ["traits.description"]="DR 2"}, messages=1})
	-- A line that starts with ST can also go on with a trait or a sentence
	for _,case in ipairs({
		{"Traits: Combat Reflexes; Brave; Arm\nST 2\nSkills: Brawling-13", {fields={["traits.description"]="Combat Reflexes; Brave; Arm ST 2"}, abilities={{name="Brawling"}}, text=""}},
		{"Traits: Brave.\n\nWind Witch\nShe rides the storms and\nhates iron.\nST 9\nHP 10\nDX 12\nTraits: Voice.", {fields={["traits.description"]="Brave"}, messages=1}},
		{"Traits: Combat Reflexes; Night\nVision 5; Striking\nST 2;\nWild Animal.", {fields={["traits.description"]="Combat Reflexes; Night Vision 5; Striking ST 2; Wild Animal"}, text=""}},
		{"Notes: It is big.\nElite specimens have\nST 14, DX 13, and HP 16.\nTraits: Brave", {fields={["traits.description"]="Brave"}, text="<p><b>Notes:</b> It is big. Elite specimens have ST 14, DX 13, and HP 16.</p>"}},
	}) do
		checkImport(stats .. case[1], case[2])
	end
end)

case("each attack, special ability and list ends where the next one starts", function()
	local claw = {"Claw", {{level=14, damage="2d cut", reach="C", notes=""}}}
	for _,case in ipairs({
		{"Claw (14): 2d cutting. Reach C.\nBog Fire (see p. 12): 3d burning. Range 20.", {melee={claw}, text="<p><b>Bog Fire (see p. 12):</b> 3d burning. Range 20.</p>"}},
		{"Claw (14): 2d cutting. Reach C.\nBreath of the Bog (Exhales a cloud of gas): 3d toxic.", {melee={claw}, text="<p><b>Breath of the Bog (Exhales a cloud of gas):</b> 3d toxic.</p>"}},
		{"Claw (14): 2d cutting. Reach C.\n9mm Pistol (14): 2d+2 piercing. Acc 2, Range 150/1,900.\n• Éclair (12): 1d burning. Reach 1.\n- Bite (13): 1d cutting. Reach C.",
			{melee={claw, {"Éclair", {{level=12, damage="1d burn"}}}, {"Bite", {{level=13}}}}, ranged={{"9mm Pistol", {{level=14, damage="2d+2 pi", range="150/1,900"}}}}}},
		{"Breath (14): A two-yard cone once per day.\nEffects depend on the brood: 2d burning for red newts. Reach C.\nRoll a Quick Contest: Will vs. HT.",
			{melee={{"Breath", {{damage="2d burn", reach="C", notes="A two-yard cone once per day. Effects depend on the brood: 2d burning for red newts. Roll a Quick Contest: Will vs. HT."}}}}, text=""}},
		{"Grab (12): Treat like any grapple, but hot! Reach C.\nSizzling! Anyone who touches it takes 1d burning.\nClaw (14): 2d cutting. Reach C.",
			{melee={{"Grab", {{damage="", reach="C"}}}, claw}, text="<p><b>Sizzling:</b> Anyone who touches it takes 1d burning.</p>"}},
		{"Grab (12): Reach C.\nBurning Aura! Anyone who touches it takes 1d burning.", {melee={{"Grab", {{damage="", notes=""}}}}, text="<p><b>Burning Aura:</b> Anyone who touches it takes 1d burning.</p>"}},
		{"Immune to all metal weapons: They pass through it.", {text="<p><b>Immune to all metal weapons:</b> They pass through it.</p>"}},
		{"Claw (14): 2d cutting. Reach C.\n“Death Gaze”: 3d toxic. Range 20.\nÉlan Vital: 1d toxic. Range 5.\n360° Vision: Sees everything.",
			{melee={claw}, text="<p><b>“Death Gaze”:</b> 3d toxic. Range 20.</p><p><b>Élan Vital:</b> 1d toxic. Range 5.</p><p><b>360° Vision:</b> Sees everything.</p>"}},
		{"Breath (12): Roll 1d on this table.\n1: 2d burning.\n2: 2d corrosion.\n• Ice: 2d fatigue.", {melee={{"Breath", {{damage="", notes="Roll 1d on this table. 1: 2d burning. 2: 2d corrosion. • Ice: 2d fatigue."}}}}, text=""}},
		{"• Claw (14): 2d cutting. Reach C.\n• Traits: Brave.\n• Skills: Brawling-13.", {melee={claw}, fields={["traits.description"]="Brave"}, abilities={{name="Brawling"}}, text=""}},
		{"Claw (14): 2d cutting. Reach C\ntraits: Brave\nskills: Brawling-13", {melee={claw}, fields={["traits.description"]="Brave"}, abilities={{name="Brawling"}}, text=""}},
		{"Claw (14):\nTraits: Brave.", {melee={{"Claw", {{level=14, damage="", notes=""}}}}, fields={["traits.description"]="Brave"}}},
		{"DR: 2\nclaw (14): 2d cutting. Reach C.\nbite (13): 1d cutting. Reach C.", {fields={["combat.dr"]="2"}, melee={claw, {"Bite", {{level=13}}}}, text=""}},
		{"Claw (14): 2d cutting, reach C, 1*\nBog Fire: 3d burning, range 20", {melee={{"Claw", {{damage="2d cut", reach="C, 1*", notes=""}}}}, text="<p><b>Bog Fire:</b> 3d burning, range 20</p>"}},
		{"skills: Brawling-13\ntraits: Brave", {abilities={{name="Brawling", level=13}}, fields={["traits.description"]="Brave"}, text=""}},
		{"Skills : Brawling-13", {abilities={{name="Brawling", level=13}}, text=""}},
		{"Skills: Brawling-13; and Stealth-12.", {abilities={{name="Brawling"}, {name="Stealth", level=12}}, text=""}},
		{"Traits: Luck; DR 3\n\nThe newt sleeps all day.", {fields={["combat.dr"]="3", ["traits.description"]="Luck; DR 3"}, text="<h>import_npc_notes_unplaced</h><p>The newt sleeps all day.</p>", messages=1}},
		{"Grapple (14): Reach C.\nDrag into the Mire: On a grapple, 1d crushing per turn.\nTraits: Brave.\nAttack from the Shadows: Gets +4 to Stealth.",
			{melee={{"Grapple", {{damage="", reach="C", notes=""}}}}, fields={["traits.description"]="Brave"},
				text="<p><b>Drag into the Mire:</b> On a grapple, 1d crushing per turn.</p><p><b>Attack from the Shadows:</b> Gets +4 to Stealth.</p>"}},
		{"Skills: Brawling-13\nBog Fire: 3d burning.", {abilities={{name="Brawling", level=13}}, text="<p><b>Bog Fire:</b> 3d burning.</p>"}},
		{"Traits: Luck; High\n\nPain Threshold.", {fields={["traits.description"]="Luck; High"}, text="<h>import_npc_notes_unplaced</h><p>Pain Threshold.</p>", messages=1}},
		{"Traits: Brave; High Pain\n\nThreshold; DR 2.\nSkills: Brawling-12; Two-Handed\n\nSword-13; Stealth-11.",
			{fields={["combat.dr"]="2", ["traits.description"]="Brave; High Pain Threshold; DR 2"}, abilities={{name="Brawling"}, {name="Two-Handed Sword", level=13}, {name="Stealth"}}, text=""}},
		{"Traits: Luck; DR 3\n\nThe newt sleeps all day; it hunts at night.", {fields={["combat.dr"]="3", ["traits.description"]="Luck; DR 3"}, messages=1}},
		{"Traits: Luck;\n\nFur.", {fields={["traits.description"]="Luck; Fur"}}},
		{"Class: Undead [p. 5].", {fields={type="Undead"}}}, {"Class: N/A", {fields={type=""}, text=""}},
		{"Claw (14): Works on those of noble\nclass: they get no roll, as in the\nnotes: below. Reach C.",
			{melee={{"Claw", {{notes="Works on those of noble class: they get no roll, as in the notes: below."}}}}, fields={type=""}, text=""}},
		{"Class: Animal\n\nThe newt sleeps; Grik tells more.", {fields={type="Animal"}, messages=1}},
	}) do
		checkImport(stats .. case[1], case[2])
	end
end)

case("DR counts once, against every type and location that the DR line or a trait names", function()
	for _,case in ipairs({
		-- DR line, traits, DR on the sheet, defense entries, hits, chat messages
		{"4 (12 vs. cutting)", "DR 4; DR 8 vs. cutting only", nil, {{dr="4/12"}}, {{"Torso", "cut", 12}, {"Torso", "cr", 4}}},
		{"2 (4 on arms and legs)", "DR 2; DR 2 (Limbs)", nil, {{dr="2", locations="Arms and legs"}}, {{"Arm", "cut", 4}, {"Leg", "cut", 4}, {"Torso", "cut", 2}}},
		{"2 (4 on skull)", "DR 2; DR 3 (Neck)", nil, {{dr="2", locations="Skull"}, {dr="3", locations="Neck"}}, {{"Skull", "cut", 4}, {"Neck", "cut", 5}}},
		{"6 (4 vs. crushing, cutting, and impaling)", "Brave", nil, {{dr="6/4", drtypes="*/cr, cut, imp"}}, {{"Torso", "cr", 4}, {"Torso", "cut", 4}, {"Arm", "imp", 4}, {"Arm", "burn", 6}}},
		{"2 (4 on skull, face and neck)", "Brave", nil, {{dr="2"}}, {{"Skull", "cr", 4}, {"Face", "cr", 4}, {"Neck", "cr", 4}, {"Arm", "cr", 2}}},
		{"6 (4 vs. crushing and 9 vs. burning)", "Brave", nil, {{dr="6/4/9"}}, {{"Torso", "cr", 4}, {"Torso", "burn", 9}}},
		{"2* (4* on skull)", "Brave", nil, {{dr="2*", locations="Skull"}}, {{"Skull", "cr", 4}}},
		{"0 (4 on torso)", "Brave", nil, {{dr="4", locations="Torso"}}, {{"Torso", "cr", 4}, {"Arm", "cr", 0}}},
		{"6 (Tough Skin; 4 vs. crushing)", "Brave", "6* (Tough Skin; 4 vs. crushing)", {{dr="6/4*"}}, {{"Torso", "cr", 4}, {"Torso", "cut", 6}}},
		{"2, 4 on skull", "Brave", "2, 4 on skull", {{dr="2", locations="Skull"}}, {{"Skull", "cr", 4}, {"Torso", "cr", 2}}},
		{"2 and 4 vs. crushing", "Brave", nil, {{dr="2/4", drtypes="*/cr"}}, {{"Torso", "cr", 4}, {"Torso", "cut", 2}}},
		{"5", "DR 3 (Tough Skin); DR 2", "5", {}, {{"Torso", "cr", 5}}},
		-- Listed or kept for the GM
		{"3 (10 vs. heat)", "Brave", nil, {{dr="7", locations=""}}, {{"Torso", "burn", 3}}, 1},
		{"3 (1 on face)", "Brave", "3 (1 on face)", {}, {{"Torso", "cr", 3}}, 1}, {"6 (2 vs. fire, 3 on belly)", "Brave", nil, {}, {{"Torso", "cr", 6}}, 1},
		{"5 on torso, 2 on legs", "Brave", nil, {}, {{"Torso", "cr", 5}}, 1},
		{"+2 (Skull only)", "Brave", "+2 (Skull only)", {}},
		{"10 (vs. heat)", "Brave", "", {{dr="10", locations="", name="DR 10 (vs. heat)"}}, {{"Torso", "burn", 0}}, 1}, {"10 against heat", "Brave", "", {{dr="10", locations=""}}, {{"Torso", "burn", 0}}, 1},
		-- Traits only
		{nil, "DR 2, Keen Eyes; Brave", "2", {}}, {nil, "Luck, Brave, and Damage Resistance 3", "3", {}}, {nil, "DR 3*; Quadruped", "3*", {}},
		{nil, "DR 3†; Quadruped", "3", {}}, {nil, "Brave; DR 2. The hide is thin", "2", {}}, {nil, "DR 4 (Tough Skin, -40%); Brave", "4*", {}},
		{nil, "DR 2 (Except eyes)", "2", {}}, {nil, "DR 10 (Absorption)", "10", {}}, {nil, "DR 10 (Reflection)", "10", {}},
		{nil, "DR 2 (Skull only) [3]; DR 4 (Tough Skin) [12]", "4*", {{dr="2", locations="Skull", name="DR 2 (Skull only) [3]"}}, {{"Skull", "cr", 6}, {"Torso", "cr", 4}}},
		{nil, "DR 2 (Skull only, –70%)", "", {{dr="2", locations="Skull"}}, {{"Skull", "cr", 2}, {"Torso", "cr", 0}}},
		{nil, "DR 3 (Tough Skin; Skull only)", "", {{dr="3*", locations="Skull"}}, {{"Skull", "cr", 3}, {"Torso", "cr", 0}}},
		{nil, "DR 5 vs. crushing, cutting, and impaling only; Luck", "", {{dr="0/5", drtypes="*/cr, cut, imp"}}, {{"Torso", "imp", 5}, {"Torso", "burn", 0}}},
		{nil, "DR 8 vs. Cutting only; Luck", "", {{dr="0/8", drtypes="*/cut"}}, {{"Torso", "cut", 8}}},
		{nil, "DR 5 (Limited: Crushing, -40%); DR 3 (Partial: Skull, -70%)", "", {{dr="0/5", drtypes="*/cr"}, {dr="3", locations="Skull"}}, {{"Torso", "cr", 5}, {"Skull", "cut", 3}}},
		{nil, "DR 8 vs. Cutting, Crushing; Luck", "", {{dr="0/8", drtypes="*/cut, cr"}}, {{"Torso", "cut", 8}, {"Torso", "cr", 8}, {"Torso", "imp", 0}}},
		{nil, "DR 2 on Skull, Face; Luck", "", {{dr="2", locations="Skull, face"}}, {{"Face", "cut", 2}}}, {nil, "DR 2, Skull only; Luck", "", {{dr="2", locations="Skull"}}, {{"Skull", "cut", 2}, {"Torso", "cut", 0}}},
		{nil, "Brave, Luck and DR 2", "2", {}}, {nil, "DR 2 (Skull) and DR 3", "3", {{dr="2", locations="Skull"}}, {{"Skull", "cut", 5}, {"Torso", "cut", 3}}},
		{nil, "DR 2 (Skull), Keen Eyes; Brave", "", {{dr="2", locations="Skull"}}, {{"Skull", "cut", 2}}},
	}) do
		checkImport("Beast\nST: 10 HP: 10\n" .. (case[1] and "DR: " .. case[1] .. "\n" or "") .. "Traits: " .. case[2] .. ".",
			{fields={["combat.dr"]=case[3]}, defenses=case[4], hits=case[5], messages=case[6]})
	end
end)

case("an attack's text gives its own damage and values, and sentences about something else stay in the notes", function()
	for _,case in ipairs({
		-- text, melee or ranged, modes
		{"Up to two attacks! 2d cutting (3d cutting on a slam). Reach C, 1.", "melee", {{name="", damage="2d cut", reach="C, 1", notes="Up to two attacks! (3d cutting on a slam)."}}},
		{"Axe (2d cutting) or mace (2d+1 crushing). Add 1d for a charge. Reach 1.", "melee", {{name="Axe", damage="2d cut", reach="1"}, {name="Mace", damage="2d+1 cr", reach="1"}}},
		{"Costs 1 FP. 1d burning (plus 1d toxic follow-up). Reach C.", "melee", {{damage="1d burn", reach="C", notes="Costs 1 FP. (plus 1d toxic follow-up)."}}},
		{"1d burning (plus 1d toxic follow-up) or 1d cutting.", "melee", {{damage="1d burn", notes="(plus 1d toxic follow-up)"}, {damage="1d cut"}}},
		{"6d × 5 crushing explosive. Acc 3, Range 100 / 1,000, RoF 3 × 9, Shots 6(3), Rcl 1.", "ranged", {{damage="6dx5 cr exp", acc=3, range="100/1,000", rof="3x9", shots="6(3)", rcl=1, notes=""}}},
		{"2d+1 × 2 cutting (x2 vs. plants). Reach 1.", "melee", {{damage="2d+1x2 cut", notes="(x2 vs. plants)."}}},
		{"1d-2 impaling. Reach C. The victim is dazed for 10 seconds or 1d minutes if the HT roll fails by 5.", "melee",
			{{damage="1d-2 imp", reach="C", notes="The victim is dazed for 10 seconds or 1d minutes if the HT roll fails by 5."}}},
		{"2d crushing. It ignores shots from behind while it charges. Reach C, 1.", "melee", {{damage="2d cr", reach="C, 1", notes="It ignores shots from behind while it charges."}}},
		{"2d burning. Shots T(1), Range 5.", "ranged", {{shots="T(1)", range="5", notes=""}}},
		{"5d [2d] cr ex. Range 30.", "ranged", {{damage="5d [2d] cr ex", range="30", notes=""}}},
		{"4d(10) [2d] cr ex. Range 30.", "ranged", {{damage="4d(10) [2d] cr ex", notes=""}}},
		{"5d [2d](2) cr ex. Range 30.", "ranged", {{damage="5d [2d](2) cr ex", notes=""}}},
		{"Up to two attacks! 2d cutting or 1d impaling. Reach C, 1.", "melee",
			{{damage="2d cut", reach="C, 1", notes="Up to two attacks!"}, {damage="1d imp", reach="C, 1", notes="Up to two attacks!"}}},
		{"Reach C, 1. 2d cutting or impaling.", "melee", {{damage="2d cut", reach="C, 1", notes=""}, {damage="2d imp", reach="C, 1", notes=""}}},
		{"Costs 1 FP. Ranged, with Acc 2, 1/2D 10, Max 20. 1d burning or corrosion.", "ranged",
			{{damage="1d burn", acc=2, range="10/20", notes="Costs 1 FP."}, {damage="1d cor", acc=2, range="10/20", notes="Costs 1 FP."}}},
		{"Reach C. 2d cutting or 1d impaling at reach 1.", "melee", {{damage="2d cut", reach="C"}, {damage="1d imp", reach="1"}}},
		{"Costs 1 FP. 2d cutting, at reach 1-3.", "melee", {{damage="2d cut", reach="1-3", notes="Costs 1 FP."}}},
		{"2d cutting. Reach C. If the prey is at range 2, it leaps.", "melee", {{damage="2d cut", reach="C", notes="If the prey is at range 2, it leaps."}}},
		{"1d+3 impaling. Reach 1, or thrown with acc 2 and range 10/15.", "ranged", {{damage="1d+3 imp", acc=2, range="10/15"}}},
		{"Up to two attacks! Axe (2d cutting) or mace (2d+1 crushing). Reach 1.", "melee", {{name="Axe", damage="2d cut", reach="1"}, {name="Mace", damage="2d+1 cr", reach="1"}}},
		{"9mm pistol (2d+2 pi) or revolver (2d pi). Acc 2, Range 150/1,900.", "ranged", {{name="9mm pistol", damage="2d+2 pi", acc=2}, {name="Revolver", damage="2d pi", range="150/1,900"}}},
		{"Reach C. 1d impaling, reach 1, or 1d-1 cutting.", "melee", {{damage="1d imp", reach="1"}, {damage="1d-1 cut", reach="C"}}},
		{"1d-2 impaling. Reach C. Roll vs. HT or take 2d toxic, or 1d toxic on a success.", "melee",
			{{name="", damage="1d-2 imp", reach="C", notes="Roll vs. HT or take 2d toxic, or 1d toxic on a success."}}},
		{"1d+2 impaling. Reach 1, or 1d+3 impaling. Reach 1, 2.", "melee", {{damage="1d+2 imp", reach="1"}, {damage="1d+3 imp", reach="1, 2"}}},
		{"Up to two attacks! 2d cutting, reach C, 1.", "melee", {{damage="2d cut", reach="C, 1", notes="Up to two attacks!"}}},
		{"1d cutting. Defends at +1 vs. reach 2 weapons. Reach 1.", "melee", {{damage="1d cut", reach="1", notes="Defends at +1 vs. reach 2 weapons."}}},
		{"Costs 1 FP. 2d tight-beam burning plus 1d toxic. Acc 1.", "ranged", {{damage="2d burn, 1d tox", acc=1, notes="Costs 1 FP. tight-beam."}}},
		{"Fires for 3d tight-beam burning. Acc 1.", "ranged", {{damage="3d burn", acc=1, notes="Fires for 3d tight-beam burning."}}},
		{"2d burning. Max 3 bolts per turn. Acc 3, Range 10/100.", "ranged", {{acc=3, range="10/100", notes="Max 3 bolts per turn."}}},
		{"2d burning. Acc 3, Max 100 yards.", "ranged", {{acc=3, range="100", notes=""}}},
		{"2d burning. 1/2D 5, Max 10.", "ranged", {{damage="2d burn", range="5/10", notes=""}}},
		{"2d burning. 1/2D 100 yards; Max 1,000 yards.", "ranged", {{range="100/1,000", notes=""}}},
		{"Any polearm with reach 2+; e.g., glaive, 1d+3 impaling, reach 2, 3*.", "melee", {{damage="1d+3 imp", reach="2, 3*", notes="Any polearm with reach 2+; e.g., glaive."}}},
		{"Axe (2d cutting) or spear (1d+3 impaling). Acc 2, Range 10/15, Shots 1(2).", "ranged",
			{{name="Axe", damage="2d cut", acc=2, range="10/15", shots="1(2)"}, {name="Spear", damage="1d+3 imp", acc=2, range="10/15", shots="1(2)"}}},
	}) do
		checkImport(stats .. "Strike (12): " .. case[1], {[case[2]]={{"Strike", case[3]}}})
	end
end)

case("every skill in a list or choice is added with its own level", function()
	local three = {{name="Brawling", level=14}, {name="Stealth", level=12}, {name="Tracking", level=11}}
	for _,case in ipairs({
		{"Skills: Brawling-14, Stealth-12 and Tracking-11.", three, ""}, {"Skills:\nBrawling-14\nStealth-12\nTracking-11", three, ""},
		{"Skills:\tBrawling-14\tStealth-12\tTracking-11", three, ""}, {"Traits and Skills: Luck; Brawling-14, Stealth-12 and Tracking-11", three, ""},
		{"Skills: Search and Rescue-11; Guns (AK-47 Rifle)-12", {{name="Search and Rescue", level=11}, {name="Guns (AK-47 Rifle)", level=12}}, ""},
		{"Skills: Stealth-12 (15 in reeds)\nTracking-11", {{name="Stealth", level=12}, {name="Tracking", level=11}}, "<p><b>Stealth:</b> 12 (15 in reeds)</p>"},
		{"Skills: Brawling-14; and one of Axe/Mace-13, Shortsword-14, or Flail-13.", {{name="Brawling"}, {name="Axe/Mace", level=13}, {name="Shortsword", level=14}, {name="Flail", level=13}},
			"<p><b>Skills:</b> and one of Axe/Mace-13, Shortsword-14, or Flail-13</p>"},
		{"Skills: Brawling-14, one of Axe/Mace-13, Shortsword-14, or Flail-13.", {{name="Brawling"}, {name="Axe/Mace"}, {name="Shortsword"}, {name="Flail"}},
			"<p><b>Skills:</b> one of Axe/Mace-13, Shortsword-14, or Flail-13</p>"},
		{"Skills: One of Axe/Mace-13 or Flail-12, Stealth-10.", {{name="Axe/Mace", level=13}, {name="Flail", level=12}, {name="Stealth", level=10}}, "<p><b>Skills:</b> One of Axe/Mace-13 or Flail-12</p>"},
		{"Skills: either Axe/Mace-13 or Flail-12.", {{name="Axe/Mace"}, {name="Flail"}}, "<p><b>Skills:</b> either Axe/Mace-13 or Flail-12</p>"},
		{"Traits and Skills: Luck; one of Axe/Mace-13, Flail-12.", {{name="Axe/Mace", level=13}, {name="Flail", level=12}}},
		{"Traits and Skills: Luck; Axe/Mace-13 or Flail-12.", {{name="Axe/Mace", level=13}, {name="Flail", level=12}}},
		{"Skills: Stealth-12 [4] and Brawling-13 [2].", {{name="Stealth", level=12}, {name="Brawling", level=13}}, "<p><b>Stealth:</b> 12 [4]</p><p><b>Brawling:</b> 13 [2]</p>"},
		{"Skills: Stealth (A) DX+2 [8]-12; Guns (Pistol) (E) DX+1 [2]-13", {{name="Stealth", level=12}, {name="Guns (Pistol)", level=13}},
			"<p><b>Stealth:</b> 12 (A) DX+2 [8]</p><p><b>Guns (Pistol):</b> 13 (E) DX+1 [2]</p>"},
		{"Traits and Skills: Luck; Status -1; Appearance (Ugly) -2 [-8]; Brawling-12.", {{name="Brawling", level=12}}, ""},
		{"Skills: Brawling-14, Stealth-12 & Tracking-11.", three, ""}, {"Skills: Brawling-14 / Stealth-12 and/or Tracking-11.", three, ""},
		{"Skills: Brawling-14, Stealth-12 and one of Axe/Mace-13 or Flail-12.", {{name="Brawling"}, {name="Stealth", level=12}, {name="Axe/Mace", level=13}, {name="Flail", level=12}},
			"<p><b>Skills:</b> one of Axe/Mace-13 or Flail-12</p>"},
		{"Traits and Skills: Luck; Stealth-12 and either Axe/Mace-13 or Flail-12.", {{name="Stealth", level=12}, {name="Axe/Mace", level=13}, {name="Flail", level=12}}},
		{"Skills: Stealth−12; Brawling−14. A pack leader has Tactics−14.", {{name="Stealth", level=12}, {name="Brawling", level=14}}, "<p><b>Skills:</b> A pack leader has Tactics−14.</p>"},
		{"Skills: Brawling-14; a weapon skill such as Axe/Mace-13 or Flail-12.", {{name="Brawling"}, {name="Axe/Mace", level=13}, {name="Flail", level=12}}},
		{"Skills: one of the following: Axe/Mace-13, Shortsword-14, or Flail-13.", {{name="Axe/Mace", level=13}, {name="Shortsword", level=14}, {name="Flail", level=13}}},
		{"Skills: Two of Axe/Mace-13, Shortsword-14 and Flail-13; Stealth-12.", {{name="Axe/Mace", level=13}, {name="Shortsword", level=14}, {name="Flail", level=13}, {name="Stealth", level=12}}},
	}) do
		checkImport(stats .. case[1], {abilities=case[2], text=case[3]})
	end
end)

case("a long text is read in a moment", function()
	local sentence = "The beast waits in the reeds until its prey walks past, and then it leaps (see p. 5) on "
	for _,text in ipairs({"Notes: " .. (sentence .. "\n"):rep(330), "Bite (12): 2d cutting. Reach C. " .. sentence:rep(330)}) do
		local start = os.clock()
		import(stats .. text)
		assert(os.clock() - start < 1, "30 KB took " .. os.clock() - start .. " s")
	end
end)

--
-- Abilities and weapons
--

local function newCharacter()
	return fill(DB.createChild(DB.createNode("charsheet")), {name="Knight", ["attributes.strength"]=12, ["attributes.dexterity"]=12, ["attributes.intelligence"]=11})
end
local function addSkill(actor, fields)
	return fill(DB.createChild(DB.createChild(actor, "abilities.skilllist")), fields)
end
local function addItem(actor, fields)
	assert(CharCombatManager.addItem(actor, fill(DB.createChild(DB.createChild(actor, "inventorylist")), fields), true))
end
local function getOnlyMode(actor, list)
	local entry = DB.getChildList(actor, "combat." .. list .. "combatlist")[1]
	local modes = DB.getChildList(entry, list .. "modelist")
	assert(#modes == 1, string.format("%s has %d modes", DB.getValue(entry, "name"), #modes))
	return modes[1]
end

case("numbers copied from a book with a printed minus sign or dash are negative", function()
	local knight = newCharacter()
	addSkill(knight, {name="Épée – Sabre", type="DX/A", points=4})
	for _,dash in ipairs({"-", "−", "–", "—", "‑", "‐"}) do
		expect(addSkill(knight, {name="Climbing", type="DX/A", defaults="DX" .. dash .. "5"}), {level=7})
		expect(addSkill(knight, {name="Main-Gauche", type="DX/A", defaults="Épée – Sabre" .. dash .. "3"}), {level=10})
		DB.deleteChildren(knight, "combat.rangedcombatlist")
		addItem(knight, {name="Rifle", type="Ranged Weapon", damage="5d pi", bulk=dash .. "4"})
		expect(DB.getChildList(knight, "combat.rangedcombatlist")[1], {bulk=-4})
	end
end)

case("weapon damage and Parry copied with a printed minus sign keep the penalty", function()
	local knight = newCharacter()
	for _,dash in ipairs({"-", "−", "–"}) do
		DB.setValue(knight, "attributes.thrust", "string", "1d" .. dash .. "1")
		DB.deleteChildren(knight, "combat.meleecombatlist")
		addItem(knight, {name="Club", type="Melee Weapon", damage="thr" .. dash .. "1 cr", parry=dash .. "2"})
		local mode = getOnlyMode(knight, "melee")
		expect(mode, {damage="1d-2 cr"})
		assert(ActionDefense.getParryTarget(DB.getValue(mode, "parry"), 12) == 7, "Parry " .. dash .. "2 is not read")
	end
end)

case("a Size Modifier written with a printed minus sign or dash is negative", function()
	options.TARGETSM = "standard"
	local imp = add("npc", {name="Imp", ["attributes.hitpoints"]=10})
	for _,dash in ipairs({"-", "−", "–"}) do
		DB.setValue(imp, "traits.sizemodifier", "string", dash .. "3")
		local modifier = CombatManagerGURPS4e.getAttackSizeModifier(nil, ActorManager.resolveActor(imp), "ranged")
		assert(modifier == -3, dash .. "3 is read as " .. modifier)
		expect(imp, {space=1})
	end
end)

case("a body shape letter on the Size Modifier resizes a combatant and leaves attacks alone", function()
	options.TARGETSM = "standard"
	local pc, hero, orc, van = newParty()
	for letter,size in pairs({[""]=10, S=11, b=8, U=6}) do
		local sm = "+5" .. letter
		DB.setValue(hero, "traits.sizemodifier", "string", sm)
		DB.setValue(orc, "traits.sizemodifier", "string", sm)
		DB.setValue(van, "sm", "string", sm)
		for _,combatant in ipairs({pc, orc, van}) do
			expect(combatant, {space=size})
			local modifier = CombatManagerGURPS4e.getAttackSizeModifier(nil, ActorManager.resolveActor(combatant), "ranged")
			assert(modifier == 5, sm .. " is attacked at " .. modifier)
		end
	end
end)

case("an item dropped on its own section of the Combat tab is added to a PC and to an NPC", function()
	local knight = newCharacter()
	local orc = fill(DB.createChild(DB.createNode("npc")), {name="Orc", ["attributes.strength"]=12})
	-- CoreRPG takes the drop of any item, but adds it only to a record with an inventory
	ItemManager.handleAnyDrop = function(actor, drag)
		if ActorManager.isPC(actor) then
			CharCombatManager.addItem(actor, drag.getDatabaseNode(), true)
		end
		return true
	end
	for section,item in pairs({
		melee = {type="Melee Weapon", list="meleecombatlist"}, ranged = {type="Ranged Weapon", list="rangedcombatlist"}, defense = {type="Defense", list="defenseslist"},
	}) do
		local record = fill(DB.createChild(DB.createNode("item")), {name=section, type=item.type, damage="1d cut"})
		local drag = {
			isType = function(kind) return kind == "shortcut" end,
			getDatabaseNode = function() return record end, getShortcutData = function() return "item", DB.getPath(record) end,
		}
		assert(CharDropManager.handleDrop(knight, drag, section))
		-- The NPC's tab gets the drop only if its section does not take it
		assert(CharDropManager.handleDrop(orc, drag, section) or CharDropManager.handleNPCDrop(orc, drag, "combat", false))
		for _,actor in ipairs({knight, orc}) do
			assert(DB.getChildCount(actor, "combat." .. item.list) == 1, DB.getValue(actor, "name") .. " did not get the " .. section .. " item")
		end
	end
end)

case("a weapon level edited by hand changes only with an ability that the weapon names", function()
	local function addRow(actor, list, fields)
		return fill(DB.createChild(DB.createChild(actor, list)), fields)
	end
	local function getAbilities(actor)
		return ActorManager.isPC(actor) and "abilities.skilllist" or "abilities.abilitieslist"
	end
	local weapons = {"Broadsword", "Shortsword, Broadsword-2", "Axe/Mace, DX-5"}
	-- Rows saved earlier, which the managers first see when the campaign opens
	handlers = {}
	local actors = {}
	for i,kind in ipairs({"charsheet", "npc"}) do
		actors[i] = fill(DB.createChild(DB.createNode(kind)), {name=kind, ["attributes.dexterity"]=12, ["attributes.hitpoints"]=10})
		for _,name in ipairs({"Shortsword", "Broadsword"}) do addRow(actors[i], getAbilities(actors[i]), {name=name, type="DX/A", points=4, level=13}) end
		for j,skill in ipairs(weapons) do addRow(addRow(actors[i], "combat.meleecombatlist", {}), "meleemodelist", {skill=skill, level=13 + j}) end
	end
	load(dataVersion)
	actors[3] = track("npc", actors[2])

	for _,actor in ipairs(actors) do
		local function check(change, ...)
			for i,entry in ipairs(DB.getChildList(actor, "combat.meleecombatlist")) do
				local level, expected = DB.getValue(DB.getChildList(entry, "meleemodelist")[1], "level"), select(i, ...)
				assert(level == expected, string.format("%s: %s sets %s to %d, not %d", actor.path, change, weapons[i], level, expected))
			end
		end
		local short = DB.getChildList(actor, getAbilities(actor))[1]
		local cooking = addRow(actor, getAbilities(actor), {name="Cooking", type="IQ/A", points=1, level=10})
		check("adding Cooking", 14, 15, 16)
		DB.setValue(cooking, "name", "string", "Baking")
		check("renaming Cooking", 14, 15, 16)
		DB.deleteNode(cooking)
		check("deleting Baking", 14, 15, 16)
		DB.setValue(short, "name", "string", "Knife")
		check("renaming Shortsword", 14, 11, 16)
		DB.setValue(short, "name", "string", "Shortsword")
		check("naming it Shortsword again", 14, 13, 16)
		DB.deleteNode(short)
		check("deleting Shortsword", 14, 11, 16)
		addRow(actor, getAbilities(actor), {name="Axe/Mace", type="DX/A", points=4, level=13})
		check("adding Axe/Mace", 14, 11, 13)
	end
end)

case("a weapon does not default to a skill that a PC knows only by default (B173)", function()
	local knight = newCharacter()
	addSkill(knight, {name="Broadsword", type="DX/A", points=20})
	local rapier = addSkill(knight, {name="Rapier", type="DX/A", defaults="Broadsword-4"})
	expect(rapier, {level=13})
	addItem(knight, {name="Main-Gauche", type="Melee Weapon", skill="Main-Gauche, Rapier-3, DX-5", damage="thr imp"})
	addItem(knight, {name="Rapier", type="Melee Weapon", skill="Rapier", damage="thr+1 imp"})
	local entries = DB.getChildList(knight, "combat.meleecombatlist")
	local offhand, main = DB.getChildList(entries[1], "meleemodelist")[1], DB.getChildList(entries[2], "meleemodelist")[1]
	expect(offhand, {level=7})
	expect(main, {level=13})
	DB.setValue(main, "level", "number", 14)
	-- The first point does not raise Rapier above its default, but makes it a skill of its own
	DB.setValue(rapier, "points", "number", 1)
	expect(rapier, {level=13})
	expect(offhand, {level=10})
	DB.setValue(rapier, "points", "number", 0)
	expect(offhand, {level=7})
	DB.setValue(rapier, "type", "string", "Tech/A")
	expect(offhand, {level=10})
	expect(main, {level=14})

	local orc = fill(DB.createChild(DB.createNode("npc")), {name="Orc", ["attributes.dexterity"]=10})
	fill(DB.createChild(DB.createChild(orc, "abilities.abilitieslist")), {name="Rapier", level=13})
	assert(CharCombatManager.getWeaponSkillLevel(orc, "Main-Gauche, Rapier-3, DX-5") == 10, "an NPC's abilities have no points")
end)

case("an item's values separated by | make one mode for each Damage", function()
	local knight = newCharacter()
	addItem(knight, {name="Spear", type="Melee Weapon", skill="Spear", damage="thr+2 imp| thr+3 imp", reach="1|1, 2", parry="0|-1"})
	expectList(DB.getChildList(knight, "combat.meleecombatlist")[1], "meleemodelist", {
		{name="Thrust", skill="Spear", damage="1d+1 imp", reach="1", parry="0"}, {name="Thrust", skill="Spear", damage="1d+2 imp", reach="1, 2", parry="-1"},
	})
	addItem(knight, {name="Shotgun", type="Ranged Weapon", skill="Guns (Shotgun)|Guns (Rifle)", damage="1d+1 pi|4d pi+", acc="3|4", range="50/125", rof="2x9|2"})
	expectList(DB.getChildList(knight, "combat.rangedcombatlist")[1], "rangedmodelist", {
		{name="", skill="Guns (Shotgun)", damage="1d+1 pi", acc=3, range="50/125", rof="2x9"}, {skill="Guns (Rifle)", damage="4d pi+", acc=4, range="50/125", rof="2"},
	})
end)

case("a weapon without Damage gets one mode with its other values", function()
	local knight = newCharacter()
	addSkill(knight, {name="Net", type="DX/H", points=8})
	addItem(knight, {name="Cloak", type="Melee Weapon", skill="Net", reach="1", parry="No", damage=""})
	expect(getOnlyMode(knight, "melee"), {name="", skill="Net", level=13, damage="", reach="1", parry="No"})
	addItem(knight, {name="Large Net", type="Ranged Weapon", skill="Net", acc="1", range="5", shots="T(1)", bulk="-4"})
	expect(getOnlyMode(knight, "ranged"), {name="", skill="Net", level=13, damage="", acc=1, range="5", shots="T(1)"})
end)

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

case("Shock follows HP, merges up to -4, expires after the next turn and respects immunity and the option", function()
	local pc, _, orc = newParty()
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

	local disabled = penalty(3)
	for _,active in ipairs({0, 1, 2}) do
		shock(orc, 10)
		local old = fill(DB.createChild(DB.createChild(orc, "effects")), {label=disabled, isactive=active})
		InjuryManager.applyShock(orc, 3)
		local list = effects(orc, "Shock")
		assert(#list == (active == 0 and 2 or 1), "switched-off Shock was removed, or active Shock was not merged")
		for _,v in ipairs(list) do
			expect(v, v == old and {label=disabled, isactive=0} or {label=penalty(active == 0 and 3 or 4), isactive=1})
		end
	end
	shock(orc, 14, 2)

	local immune = addEffect(orc, {sName="High Pain Threshold; HT(knockdown): +3; IMMUNE(shock)", sExpiration="perm"})
	InjuryManager.applyShock(orc, 3)
	assert(#effects(orc, "Shock") == 1, "existing Shock stays when immunity stops more")
	DB.deleteNode(effects(orc, "Shock")[1])
	InjuryManager.applyShock(orc, 3)
	assert(#effects(orc, "Shock") == 0, "IMMUNE(shock) is ignored")
	DB.deleteNode(immune)
	options.AUTOSHOCK = "off"
	InjuryManager.applyShock(orc, 3)
	assert(#effects(orc, "Shock") == 0, "Shock is added with the option off")
end)

--
-- Encumbrance
--

-- The party, with a pack on the hero that makes the encumbrance Light
local function newCarrier()
	local pc, hero, orc, van = newParty()
	local pack = fill(DB.createChild(DB.createChild(hero, "inventorylist")), {name="Pack", count=1, carried=1})
	local function carry(weight, level, move, dodge)
		DB.setValue(pack, "weight", "number", weight)
		CharEncumbranceManagerGURPS4e.calcEncumbrance(hero)
		expect(hero, {["encumbrance.load"]=weight, ["encumbrance.level"]=level, ["attributes.move"]=move, ["combat.dodge"]=dodge})
	end
	carry(40, "Light", "4", 7)
	return carry, pc, hero, orc, van
end

case("a changed load or Basic Lift updates the encumbrance level, Move and Dodge", function()
	local carry, _, hero = newCarrier()
	carry(20, "None", "5", 8)
	carry(20.5, "Light", "4", 7)
	carry(60, "Medium", "3", 6)
	carry(60.1, "Heavy", "2", 5)
	carry(200, "X-Heavy", "1", 4)
	carry(200.1, "Overloaded", "0", 3)
	DB.setValue(hero, "encumbrance.enc4_dodge", "number", 2)
	carry(200.2, "Overloaded", "0", 2)
	carry(40, "Light", "4", 7)
	expect(hero, {["encumbrance.enc_0"]=0, ["encumbrance.enc_1"]=1, ["encumbrance.enc_2"]=0})
	DB.setValue(hero, "attributes.basiclift", "string", "13")
	expect(hero, {["encumbrance.level"]="Heavy", ["attributes.move"]="2", ["combat.dodge"]=5})
	DB.setValue(hero, "attributes.basiclift", "string", "20")
	expect(hero, {["encumbrance.level"]="Light", ["attributes.move"]="4", ["combat.dodge"]=7})
end)

case("Basic Lift and encumbrance limits accept thousands separators and a leading decimal point", function()
	local carry, _, hero = newCarrier()
	DB.setValue(hero, "attributes.basiclift", "string", "1,000")
	expect(hero, {["encumbrance.enc0_weight"]="1000", ["encumbrance.enc4_weight"]="10000", ["encumbrance.level"]="None"})
	DB.setValue(hero, "encumbrance.enc1_weight", "string", "1,250.5 lb")
	carry(1250.5, "Light", "4", 7)
	carry(1251, "Medium", "3", 6)
	DB.setValue(hero, "attributes.basiclift", "string", ".5")
	expect(hero, {["encumbrance.enc0_weight"]="0.5", ["encumbrance.enc4_weight"]="5", ["encumbrance.level"]="Overloaded"})
	DB.setValue(hero, "attributes.basiclift", "string", "20")
	carry(40, "Light", "4", 7)
end)

case("items in a treasure parcel add no combat entries or encumbrance to it", function()
	local _, _, hero = newCarrier()
	local parcel = DB.createNode("treasureparcels.id-00001")
	local function addSword(record, list)
		return fill(DB.createChild(DB.createChild(record, list)), {name="Sword", type="Melee Weapon", damage="1d cut", count=1, weight=3})
	end
	local sword = addSword(parcel, "itemlist")
	local before = dump(parcel)
	CharManager.onCharItemAdd(sword)
	assert(dump(parcel) == before, "a weapon dropped into a parcel adds more than the item:\n" .. dump(parcel))
	CharEncumbranceManager.onCharItemFieldUpdate(DB.getChild(sword, "count"))
	CharEncumbranceManager.onCharItemDelete(DB.getChild(parcel, "itemlist"))
	assert(dump(parcel) == before, "an edited parcel got the fields of a character:\n" .. dump(parcel))

	local owned = addSword(hero, "inventorylist")
	CharManager.onCharItemAdd(owned)
	CharEncumbranceManager.onCharItemFieldUpdate(DB.getChild(owned, "carried"))
	assert(CharManager.hasMeleeWeapons(hero))
	expect(hero, {["encumbrance.load"]=43})
	CharManager.onCharItemDelete(owned)
	DB.deleteNode(owned)
	CharEncumbranceManager.onCharItemDelete(DB.getChild(hero, "inventorylist"))
	expect(hero, {["encumbrance.load"]=40})
end)

--
-- Half Move & Dodge and Fatigued
--

local halfMove, fatigued = "Half Move & Dodge", "Fatigued"
local function automatic(actor, half, tired)
	assert(#effects(actor, halfMove) == half and #effects(actor, fatigued) == tired,
		string.format("%s: %d %s, %d %s", DB.getValue(actor, "name", "Hero"), #effects(actor, halfMove), halfMove, #effects(actor, fatigued), fatigued))
end

case("less than 1/3 HP or FP halves Move and Dodge once, IF can check for it, and recovery or the option removes the effects", function()
	local _, pc, hero, orc, van = newCarrier()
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
	addEffect(pc, {sName="Stubborn; INIT: +1 IF Fatigued; INIT: +2 IF half move & dodge; INIT: +4 IF !Fatigued; IF: Fatigued; INIT: +8"})
	local function stubborn(bonus)
		local found = EffectQueryManagerGURPS4e.getEffectModifier(ActorManager.resolveActor(pc), "INIT")
		assert(found == bonus, found .. " instead of " .. bonus)
	end
	stubborn(1 + 2 + 8)
	fill(hero, {["attributes.injury"]=9})
	fill(hero, {["attributes.fatigue"]=0})
	automatic(pc, 1, 0)
	stubborn(2 + 4)
	DB.deleteNode(effects(pc, "Stubborn")[1])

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
end)

--
-- Injury from a hit to destruction
--

case("an injury causes Shock, a death roll at each multiple of HP below zero, then death and destruction", function()
	local _, _, orc = newParty()
	local rolls
	ActionInjury.request = function(_, kind, modifier) table.insert(rolls, kind .. modifier) end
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
end)

case("the dead regain no HP at the start of their turn (B419)", function()
	local pc, hero = newParty()
	fill(hero, {["attributes.hitpoints"]=12, ["attributes.injury"]=72})
	addEffect(pc, {sName="Regeneration; GAIN: 1 hp on start"})
	EffectOngoingManager.applyTurnEffects(ActorManager.resolveActor(pc), "start")
	expect(hero, {["attributes.injury"]=72})
	assert(#effects(pc, "Dead") == 1)
end)

case("a gain and a cost at one turn start leave the automatic conditions matching HP and FP", function()
	local pc, hero = newParty()
	local waking = ActionInjury.EFFECT_CONSCIOUSNESS
	for _,case in ipairs({
		-- pool, points lost of 12 HP and 10 FP, whether the gain comes first, then the conditions before and after the turn starts
		{"fatigue", 7, true, {[halfMove]=1, [fatigued]=1}}, {"fatigue", 6, false, {[halfMove]=0, [fatigued]=0}},
		{"injury", 9, true, {[halfMove]=1}}, {"injury", 8, false, {[halfMove]=0}},
		{"injury", 12, true, {[waking]=1, [halfMove]=1}},
	}) do
		local pool = case[1] == "fatigue" and "fp" or "hp"
		fill(hero, {["attributes.hitpoints"]=12, ["attributes.fatiguepoints"]=10, ["attributes.injury"]=0, ["attributes.fatigue"]=0})
		DB.deleteChildren(pc, "effects")
		fill(hero, {["attributes." .. case[1]]=case[2]})
		if case[4][waking] then addEffect(pc, {sName=waking, sApply="action"}) end
		local parts = {"Second Wind; GAIN: 1 " .. pool .. " on start", "Costly Shield; COST: 1 " .. pool .. " on start"}
		for i = 1,2 do addEffect(pc, {sName=parts[case[3] and i or 3 - i]}) end
		for turn = 0,2 do
			if turn > 0 then
				-- As EffectManager.processActorEffects does
				EffectManager.startDelayedUpdates()
				EffectOngoingManager.applyTurnEffects(ActorManager.resolveActor(pc), "start")
				EffectManager.endDelayedUpdates()
			end
			expect(hero, {["attributes." .. case[1]]=case[2]})
			for name,count in pairs(case[4]) do
				assert(#effects(pc, name) == count, string.format("%s %d, turn %d: %d %s, expected %d", case[1], case[2], turn, #effects(pc, name), name, count))
			end
		end
	end
end)

case("deleting a combatant leaves none of its waiting rolls in the campaign", function()
	for _,manager in ipairs({AbilitySequenceManager, DamagePromptManager, DefenseQueueManager}) do
		CombatManager.setCustomDeleteCombatantHandler(manager.onCombatantDeleted)
	end
	local troll = add("npc", {name="Troll"})
	-- The tracker opens these lists for each combatant it shows.
	ActionContest.getHostList(troll)
	DamagePromptManager.getHostList(troll)
	DB.createNode(DefenseQueueManager.getQueuePath(troll))
	CombatManager.deleteCombatant(troll)
	for _,list in ipairs(DB.getChildList(root)) do
		assert(not DB.findNode(DB.getPath(list, troll.path)), list.name .. " kept the deleted combatant")
	end
end)

--
-- Turn order, effect timing and copies in a tracker with an Archer, an Orc and a Troll, in that order
--

local function newTracker()
	newDatabase()
	load(dataVersion)
	local quiet = setmetatable({}, {__index = function() return function() end end})
	ChatIdentityManager, ChatManager, Comm, TableManager, TargetingManager = quiet, quiet, quiet, quiet, quiet
	User = {getActiveUsers = function() return {} end}
	Token = {getToken = function() end, addEventHandler = function() end}
	local function npc(name, speed)
		return (add("npc", {
			name=name, ["attributes.health"]=10, ["attributes.hitpoints"]=10, ["attributes.fatiguepoints"]=10,
			["attributes.basicspeed"]=speed, ["attributes.move"]="5",
		}))
	end
	return npc("Archer", "7"), npc("Orc", "6"), npc("Troll", "5"), npc
end

case("a copy of an NPC or vehicle has its own Move without the original's effects", function()
	local _, orc, troll = newTracker()
	addEffect(orc, {sName="Slowed; MOVE: -2", nDuration=2, sExpiration="end"})
	expect(orc, {["attributes.move"]="3", basemove="5"})
	local other = track("npc", orc)
	assert(#effects(other) == 0)
	expect(other, {["attributes.move"]="5", basemove="5"})

	fill(troll, {injury=7})
	expect(troll, {["attributes.move"]="3", basemove="5"})
	other = track("npc", troll)
	expect(other, {["attributes.move"]="3", basemove="5"})
	fill(other, {injury=0})
	expect(other, {["attributes.move"]="5", basemove="5"})

	local van = add("vehicle", {name="Van", sthp="75", move="4/30"})
	addEffect(van, {sName="Mud; MOVE: /2"})
	expect(van, {move="2/15", basemove="4/30"})
	expect(track("vehicle", van), {move="4/30", basemove="4/30"})
end)

case("an NPC or vehicle dragged from the tracker into its list keeps its own Move", function()
	for kind,field in pairs({npc="attributes.move", vehicle="move"}) do
		local other = add(kind, {name="Slowpoke", [field]="6"})
		addEffect(other, {sName="Slowed; MOVE: -2"})
		expect(other, {[field]="4"})
		local record = DB.createChild(DB.createNode(kind))
		DB.copyNode(other, record)
		RecordManager.onRecordAddEvent(kind, record)
		expect(record, {[field]="6"})
	end
end)

case("a Global Effect on Move also applies to combatants added later", function()
	local _, _, _, npc = newTracker()
	fill(DB.createChild(DB.createNode(CombatManager.CT_EFFECT_PARENT)), {label="Mud; MOVE: /2", isactive=1})
	expect(npc("Scout", "9"), {["attributes.move"]="2", basemove="5"})
	expect(add("vehicle", {name="Van", sthp="75", move="4/30"}), {move="2/15", basemove="4/30"})
end)

case("a copy of a combatant does not take over the damage and injury checks that wait for the original", function()
	local _, orc = newTracker()
	local van = add("vehicle", {name="Van", sthp="75"})
	for kind,node in pairs({npc=orc, vehicle=van}) do
		fill(DB.createChild(DB.createChild(node, InjuryRollPendingManager.PENDING_LIST)), {kind=ActionInjury.KIND_KNOCKDOWN, modifier=-5})
		fill(DB.createChild(DB.createChild(node, "damage")), {total=6})
		local other = track(kind, node)
		for _,list in ipairs({InjuryRollPendingManager.PENDING_LIST, "damage"}) do
			assert(DB.getChildCount(node, list) == 1 and DB.getChildCount(other, list) == 0, kind .. ": " .. list)
		end
	end
end)

case("copying a combatant leaves effects timed on Current Turn with the original", function()
	local archer, orc, troll = newTracker()
	CombatManager.requestActivation(orc)
	local effect = addEffect(archer, {sName="Dazzled", nDuration=2, sExpiration="end", sInitSource="turn"})
	expect(effect, {init=2})
	-- Fields are copied in no fixed order, so the position can come last
	DB.deleteChild(orc, "initresult")
	fill(orc, {initresult=2})
	local other = track("npc", orc)
	expect(orc, {initresult=2})
	expect(other, {initresult=3})
	expect(troll, {initresult=4})
	expect(effect, {init=2})
	DB.setValue(other, "speed", "number", 8)
	expect(orc, {initresult=3})
	expect(effect, {init=3})
end)

case("a new turn order searches the effects once, however many combatants move", function()
	local archer, orc, troll = newTracker()
	addEffect(archer, {sName="Slowed; MOVE: -2", nDuration=2, sExpiration="end", nInit=1, sSource=troll.path})
	local searches, search = 0, CombatManager.callForEachCombatantEffect
	CombatManager.callForEachCombatantEffect = function(...) searches = searches + 1 return search(...) end
	DB.setValue(troll, "speed", "number", 9)
	expect(troll, {initresult=1})
	expect(archer, {initresult=2})
	expect(orc, {initresult=3})
	expect(effects(archer, "Slowed")[1], {init=1})
	DB.setValue(troll, "speed", "number", 5)
	expect(effects(archer, "Slowed")[1], {init=3})
	assert(searches == 2, "searched " .. searches .. " times")
end)

case("effects timed on Current Turn follow their combatant when a campaign loads in another order", function()
	local archer, orc = newTracker()
	CombatManager.requestActivation(orc)
	local effect = addEffect(archer, {sName="Dazzled", nDuration=2, sExpiration="end", sInitSource="turn"})
	local campaign = root
	newDatabase()
	load(dataVersion)
	root, handlers = campaign, {}
	fill(orc, {speed=8})
	load(dataVersion)
	expect(orc, {initresult=1})
	expect(effect, {init=1})
end)

case("an effect or Global Effect set to Current Turn in the tracker counts on the active combatant's turn", function()
	local _, orc, troll = newTracker()
	CombatManager.requestActivation(orc)
	local lists = {DB.createChild(troll, "effects"), DB.createNode(CombatManager.CT_EFFECT_PARENT)}
	for i,list in ipairs(lists) do
		local effect = fill(DB.createChild(list), {label="Marked", isactive=1})
		lists[i] = effect
		-- The button goes through Self
		for _,source in ipairs({"target", "turn"}) do DB.setValue(effect, "initsource", "string", source) end
		fill(effect, {expiration="end", duration=2})
		expect(effect, {init=2})
	end
	CombatManager.nextActor()
	for _,effect in ipairs(lists) do expect(effect, {duration=1}) end
end)

case("an effect after AFTER keeps counting on the bearer's turn", function()
	local function start(after)
		local archer, _, troll, npc = newTracker()
		CombatManager.requestActivation(archer)
		local effect = addEffect(troll, {sName="Haste; MOVE: +2; AFTER: " .. after .. "; Tired; MOVE: -1", nDuration=1, sExpiration="end", sSource=archer.path})
		CombatManager.nextActor()
		expect(effect, {label="Tired; MOVE: -1"})
		return effect, archer, troll, npc
	end
	for _,change in ipairs({
		function(archer) fill(archer, {speed=5.5}) end, function(_, troll) fill(troll, {speed=9}) end,
		function(_, _, npc) npc("Scout", "9") end, function() load(dataVersion) end,
	}) do
		local effect, archer, troll, npc = start("3 end")
		expect(effect, {duration=3, init=3, source_name=archer.path})
		change(archer, troll, npc)
		expect(effect, {init=DB.getValue(troll, "initresult")})
	end
	local kept, archer = start("inherit")
	fill(archer, {speed=5.5})
	expect(kept, {duration=1, init=DB.getValue(archer, "initresult")})
end)

case("an effect given a duration later counts on its own combatant's turn", function()
	local archer, orc, _, npc = newTracker()
	local effect = addEffect(orc, {sName="Blessed", nDuration=0, sExpiration="end"})
	npc("Scout", "9")
	expect(orc, {initresult=3})
	DB.setValue(effect, "expiration", "string", "end")
	DB.setValue(effect, "duration", "number", 1)
	CombatManager.requestActivation(archer)
	CombatManager.nextActor()
	assert(CombatManager.getActiveCT() == orc and #effects(orc) == 1, "the effect ended with the turn before")
	CombatManager.nextActor()
	assert(#effects(orc) == 0, "the effect did not end with its combatant's turn")
end)

case("health and HP conditions hold for the right HP, and can make a combatant dead and skip its turn", function()
	local archer, orc, troll = newTracker()
	local bearer = ActorManager.resolveActor(orc)
	local checks = {
		-- the least and most HP lost of 10 that meet the check
		Healthy={0, 0}, Wounded={1, 120}, Good={1, 5}, Fair={6, 9}, Serious={10, 19}, Critical={20, 59}, Dead={60, 109}, Destroyed={110, 120},
		["-0HP"]={10, 120}, ["-1HP"]={20, 120}, ["-2xHP"]={30, 120}, ["!-1HP"]={0, 19},
	}
	for _,injury in ipairs({0, 1, 5, 6, 9, 10, 19, 20, 29, 30, 59, 60, 109, 110}) do
		fill(orc, {injury=injury})
		for check,range in pairs(checks) do
			-- Remove the automatic conditions, so that only the HP decides
			DB.deleteChildren(orc, "effects")
			addEffect(orc, {sName="Ward; DR: 3 IF " .. check})
			local met = EffectQueryManagerGURPS4e.getEffectModifier(bearer, "DR", {"torso"}) == 3
			assert(met == (injury >= range[1] and injury <= range[2]), string.format("IF %s is %s at %d of 10 HP", check, tostring(met), 10 - injury))
		end
	end
	DB.deleteChildren(orc, "effects")
	addEffect(orc, {sName="Fragile (Unnatural); IF: -1HP; Dead; SKIPTURN"})
	for injury,active in pairs({[19]=orc, [20]=troll}) do
		fill(orc, {injury=injury})
		CombatManager.requestActivation(archer)
		CombatManager.nextActor()
		assert(CombatManager.getActiveCT() == active, "wrong turn at " .. 10 - injury .. " HP")
		assert(ActionInjury.isDead(bearer) == (active == troll), "wrong health at " .. 10 - injury .. " HP")
	end
end)

case("an effect with two AFTER parts changes over twice, each time for the duration given", function()
	local archer, orc = newTracker()
	local sore = "Sore; MOVE: -2"
	local tired = "Tired; MOVE: -1; AFTER: 2; " .. sore
	local haste = "Haste; MOVE: 2; AFTER: 2 end; " .. tired
	addEffect(orc, {sName=haste, nDuration=1, sExpiration="end"})
	-- The effect and the Move on each of the Orc's turns
	for turn,row in ipairs({{haste, "7"}, {tired, "4"}, {tired, "4"}, {sore, "3"}, {nil, "5"}}) do
		CombatManager.requestActivation(archer)
		CombatManager.nextActor()
		local effect = effects(orc)[1]
		local label = effect and DB.getValue(effect, "label")
		assert(label == row[1], string.format("turn %d: %s", turn, tostring(label)))
		expect(orc, {["attributes.move"]=row[2]})
		CombatManager.nextActor()
	end
end)

case("the documented tags limit an effect, and any other count stays in its text and limits nothing", function()
	local _, orc = newTracker()
	local bearer = ActorManager.resolveActor(orc)
	Comm.deliverOOBMessage = OOBManager.processOOBMessage
	for tag,row in pairs({
		-- the bonus to three defenses in one turn, then the effect left in the tracker
		["[1/TN]"]={"2 0 0", "Lucky; DEF: 2"}, ["[1/RD]"]={"2 0 0", "Lucky; DEF: 2"}, ["[2/RD]"]={"2 2 0", "Lucky; DEF: 2"}, ["[ROLL]"]={"2 0 0"},
		["[2/TN]"]={"2 2 2", "Lucky; DEF: 2; [2/TN]"}, ["[3/RD]"]={"2 2 2", "Lucky; DEF: 2; [3/RD]"},
	}) do
		addEffect(orc, EffectManager.decodeEffectFromText("Lucky; DEF: +2; " .. tag))
		local bonuses = {}
		for i = 1,3 do
			local roll = {sType="dodge", nTarget=9, nMod=0}
			ActionDefense.modRoll(bearer, nil, roll)
			ActionsManagerGURPS4e.commitRollUses(roll)
			bonuses[i] = roll.nMod
		end
		bonuses = table.concat(bonuses, " ")
		local effect = effects(orc)[1]
		local label = effect and DB.getValue(effect, "label")
		assert(bonuses == row[1] and label == row[2], string.format("%s gave %s and left %s", tag, bonuses, tostring(label)))
		DB.deleteChildren(orc, "effects")
	end
end)

case("a failed knockdown roll follows the Graded Knockdown option", function()
	local _, orc = newTracker()
	local bearer = ActorManager.resolveActor(orc)
	for _,row in ipairs({
		-- the 3d6 total, a modifier to HT 10, then the conditions with the option off and on
		{10, 0, "", ""}, {11, 0, "Physical Stun, Prone", "Physical Stun"}, {12, 0, "Physical Stun, Prone", "Kneeling, Physical Stun"},
		{13, 0, "Physical Stun, Prone", "Disarmed, Kneeling, Physical Stun"}, {14, 0, "Physical Stun, Prone", "Disarmed, Physical Stun, Prone"},
		{15, 0, "Prone, Unconscious", "Prone, Unconscious"}, {18, 6, "Prone, Unconscious", "Prone, Unconscious"},
		{15, 0, "Physical Stun, Prone, Tough", "Disarmed, Physical Stun, Prone, Tough", "Tough; IMMUNE(unconscious)"},
	}) do
		for i,option in ipairs({"off", "on"}) do
			options.KDGRADED = option
			if row[5] then addEffect(orc, {sName=row[5]}) end
			local roll = ActionInjury.getRoll(bearer, ActionInjury.KIND_KNOCKDOWN, row[2])
			roll.nTotal = row[1] + roll.nMod
			ActionInjury.onRoll(bearer, nil, roll)
			local names = {}
			for _,v in ipairs(effects(orc)) do table.insert(names, (DB.getValue(v, "label"):match("^[^;]+"))) end
			table.sort(names)
			names = table.concat(names, ", ")
			assert(names == row[i + 2], string.format("%d against HT %d with the option %s: %s", row[1], 10 + row[2], option, names))
			DB.deleteChildren(orc, "effects")
		end
	end
end)

case("a combatant immune to a posture or a mortal wound keeps its posture after a failed injury roll", function()
	local _, orc = newTracker()
	local bearer = ActorManager.resolveActor(orc)
	for _,row in ipairs({
		-- the posture, the immunity, the roll and its 3d6 total against HT 10, then the conditions with Graded Knockdown off and on
		{"Kneeling", "prone", "knockdown", 14, "Kneeling, Physical Stun, Ward", "Disarmed, Kneeling, Physical Stun, Ward"},
		{"Kneeling", "prone", "knockdown", 15, "Kneeling, Unconscious, Ward", "Kneeling, Unconscious, Ward"},
		{"Kneeling", "prone", "death", 13, "Dead, Kneeling, Ward", "Dead, Kneeling, Ward"},
		{"Crouched", "kneeling", "knockdown", 12, "Physical Stun, Prone, Ward", "Crouched, Physical Stun, Ward"},
		{"Kneeling", "disarmed", "knockdown", 14, "Physical Stun, Prone, Ward", "Physical Stun, Prone, Ward"},
		{"Kneeling", "mortally wounded", "death", 12, "Kneeling, Ward", "Kneeling, Ward"},
		{"Kneeling", "shock", "death", 12, "Mortally Wounded, Prone, Ward", "Mortally Wounded, Prone, Ward"},
	}) do
		for i,option in ipairs({"off", "on"}) do
			options.KDGRADED = option
			addEffect(orc, {sName=row[1]})
			addEffect(orc, {sName="Ward; IMMUNE(" .. row[2] .. ")"})
			local roll = ActionInjury.getRoll(bearer, row[3], 0)
			roll.nTotal = row[4] + roll.nMod
			ActionInjury.onRoll(bearer, nil, roll)
			local names = {}
			for _,v in ipairs(effects(orc)) do table.insert(names, (DB.getValue(v, "label"):match("^[^;]+"))) end
			table.sort(names)
			names = table.concat(names, ", ")
			assert(names == row[i + 4], string.format("%s and immune to %s, %d on a %s roll with the option %s: %s", row[1], row[2], row[4], row[3], option, names))
			DB.deleteChildren(orc, "effects")
		end
	end
end)

case("clearing expiring effects never calls for a consciousness roll", function()
	local _, orc = newTracker()
	options.AUTOINJROLL, options.INJROLLCONSC = "all", "on"
	ConsciousnessManager.onInit()
	fill(orc, {injury=10})
	CombatManager.requestActivation(orc)
	addEffect(orc, {sName="Prone", nDuration=3, sExpiration="end"})
	addEffect(orc, {sName=ActionInjury.EFFECT_CONSCIOUSNESS, sExpiration="perm"})
	InjuryRollQueueManager.throw = function() error("a consciousness roll was thrown") end
	CombatManagerGURPS4e.clearExpiringEffects()
	assert(#effects(orc, "Prone") == 0 and #effects(orc, ActionInjury.EFFECT_CONSCIOUSNESS) == 1)
end)

case("a player's action from an NPC sheet asks for the NPC's consciousness roll as the GM's does", function()
	local _, orc = newTracker()
	DB.getOwner = function() return "" end
	local sent, receive, checks = {}, {}, 0
	Comm.deliverOOBMessage = function(msg) table.insert(sent, msg) end
	OOBManager.registerOOBMsgHandler = function(kind, fn) receive[kind] = fn end
	ConsciousnessManager.onInit()
	AbilitySequenceManager.onTabletopInit()
	InjuryRollQueueManager.throw = function() checks = checks + 1 end
	options.AUTOINJROLL = "all"
	fill(orc, {injury=10, friendfoe="friend"})
	addEffect(orc, {sName=ActionInjury.EFFECT_CONSCIOUSNESS, sExpiration="perm"})
	local rActor, rRoll = ActorManager.resolveActor(orc), {sType="melee"}

	local function become(user, choice)
		Session.IsHost, Session.UserName, options.INJROLLCONSC = user == "GM", user, choice
	end
	local function deliver()
		local messages = sent
		sent = {}
		for _,msg in ipairs(messages) do receive[msg.type](msg) end
	end
	for _,order in ipairs({"before", "after"}) do
		for _,case in ipairs({{"GM", "on"}, {"Pat", "on"}, {"Pat", "prompt"}, {"Pat", "off"}}) do
			for _,awake in ipairs({true, false}) do
				local user, choice = unpack(case)
				local label = string.format("%s rolls %s the action with the option %s: ", user, order, choice)
				local outcome
				checks, options.CONSCROLL = 0, order
				become(user, choice)
				local held = ConsciousnessManager.holdIfRequired(rActor, {rRoll}, function() outcome = true end, function() outcome = false end)
				assert(held == (order == "before"), label .. (held and "held" or "not held"))
				if not held then ConsciousnessManager.onStrenuousActionResolved(rActor, nil, rRoll) end
				become("GM", "on")
				deliver()
				assert(checks == 1 and outcome == nil, label .. checks .. " consciousness rolls")
				ConsciousnessManager.resolveWaiter(rActor, awake)
				become(user, choice)
				deliver()
				if held then assert(outcome == awake, label .. "the answer never came back") end
			end
		end
	end

	become("Pat", "off")
	options.CONSCROLL = "before"
	local resumed
	assert(ConsciousnessManager.holdIfRequired(rActor, {rRoll}, function() resumed = true end))
	become("GM", "off")
	deliver()
	become("Pat", "off")
	deliver()
	assert(resumed and checks == 1, "the GM's Off did not let the NPC act")
end)

case("switching the random turn order off keeps a Speed that no Basic Speed can replace", function()
	newTracker()
	local van = add("vehicle", {name="Van", sthp="75"})
	DB.setValue(van, "speed", "number", 6.5)
	CombatManagerGURPS4e.onRandomInitOptionChanged()
	expect(van, {speed=6.5})
end)

case("equal Basic Speeds go by the DX and name on the character sheet", function()
	local archer = newTracker()
	fill(archer, {["attributes.dexterity"]=12})
	local function hero(name, dx)
		return add("charsheet", {name=name, ["attributes.dexterity"]=dx, ["attributes.hitpoints"]=10, ["attributes.basicspeed"]="7"})
	end
	local carl, carlSheet = hero("Carl", 10)
	local anna, annaSheet = hero("Anna", 10)
	local bert = hero("Bert", 14)
	local function expectOrder(...)
		for position,node in ipairs({...}) do expect(node, {initresult=position}) end
	end
	expectOrder(bert, archer, anna, carl)
	DB.setValue(annaSheet, "name", "string", "Dora")
	expectOrder(bert, archer, carl, anna)
	DB.setValue(annaSheet, "attributes.dexterity", "number", 13)
	expectOrder(bert, anna, archer, carl)
	-- The tracker window leaves copies on the entry that go out of date when it is closed
	fill(carl, {["attributes.dexterity"]=10})
	DB.setValue(carlSheet, "attributes.dexterity", "number", 15)
	expectOrder(carl, bert, anna, archer)
end)

--
-- Damage that waits in the tracker
--

local function newOgre()
	return (add("npc", {name="Ogre", ["attributes.hitpoints"]=20, ["attributes.strength"]=20, ["attributes.fatiguepoints"]=11, ["combat.dr"]="0"}))
end
local function newTruck()
	return (add("vehicle", {name="Truck", sthp="50", dr="0"}))
end
local function queue(target, total, types)
	return InjuryManager.queueDamageEntry(nil, ActorManager.resolveActor(target), {nTotal=total, sDamageType=types})
end

case("an incendiary hit that rolls no damage still waits with its burning point (B433)", function()
	local ogre = newOgre()
	for _,case in ipairs({{0, "cr inc", 1}, {-1, "cr inc", 1}, {0, "cut inc", 2}, {0, "cr"}}) do
		fill(ogre, {injury=0})
		local entry = queue(ogre, case[1], case[2])
		assert((entry ~= nil) == (case[3] ~= nil), case[1] .. " " .. case[2] .. (entry and " was queued" or " was dropped"))
		if entry then InjuryManager.applyDamageEntry(entry) end
		expect(ogre, {injury=case[3] or 0})
	end
end)

case("damage reduced by an effect on the target keeps its minimum of 1, or 0 for crushing (B378)", function()
	local ogre = newOgre()
	for _,case in ipairs({
		{"@DMG: -5", "cut", 1}, {"@DMG: /10", "cut", 1}, {"@DMG: -1", "cut", 1}, {"@DMG: -5", "cr", 0}, {"@DMG: -5; @DMG: x3", "cut", 1}, {"@INJ: -5", "cut", 0},
	}) do
		fill(ogre, {injury=0})
		DB.deleteChildren(ogre, "effects")
		addEffect(ogre, {sName=case[1], sExpiration="perm"})
		InjuryManager.applyDamageEntry(queue(ogre, 2, case[2]))
		assert(DB.getValue(ogre, "injury") == case[3], case[1] .. " on 2 " .. case[2] .. " cost " .. DB.getValue(ogre, "injury") .. " HP")
	end
end)

case("a hit that cannot hurt the target still reports its result", function()
	local ogre, truck, results = newOgre(), newTruck(), nil
	RollPresentationManager.present = function(_, fn, ...) return fn(...) end
	ActionsManagerGURPS4e.outputInjuryResult = function(_, _, data) table.insert(results, data.sPool .. " " .. data.nDelta) end
	fill(ogre, {["combat.dr"]="9"})
	for _,case in ipairs({
		{ogre, "cr", "HP 0"}, {ogre, "aff", "HP 0"}, {ogre, "tox rad", "HP 0"}, {ogre, "fat", "FP 0"}, {ogre, "cr fat", "HP 0, FP 0"}, {ogre, "aff inc", "HP 0"},
		{truck, "cr", "HP 5"}, {truck, "fat", "HP 0"}, {truck, "fat inc", "HP 1"}, {truck, "cr fat", "HP 5"},
	}) do
		results = {}
		InjuryManager.applyDamageEntry(queue(case[1], 5, case[2]))
		assert(table.concat(results, ", ") == case[3], case[2] .. " reported " .. table.concat(results, ", "))
		assert(DB.getChildCount(case[1], "damage") == 0)
	end
end)

case("knockback on a vehicle uses its ST, or its HP when it is unpowered (B378, B462)", function()
	local truck = newTruck()
	-- The tracker shows a vehicle an empty ST field.
	fill(truck, {["attributes.strength"]=0})
	for _,case in ipairs({
		-- ST/HP, crushing damage, yards of knockback: ST - 2 for a powered vehicle, HP for an unpowered one
		{"50", 48, 1}, {"50", 47, 0}, {"50/60", 48, 1}, {"1,200/1,500", 1197, 0}, {"1,200/1,500", 1198, 1},
		{"50†", 49, 0}, {"50†", 50, 1}, {"0/50", 49, 0}, {"0/50", 50, 1},
	}) do
		DB.setValue(truck, "sthp", "string", case[1])
		local target = ActorManager.resolveActor(truck)
		local yards = InjuryManager.prepareDamageEntry(queue(truck, case[2], "cr"), target).tResult.nKnockback
		assert(yards == case[3], string.format("%d cr against ST/HP %s knocks it back %d yards", case[2], case[1], yards))
	end
end)

--
-- Campaigns saved by older versions
--

-- Each row is one stored value: the value, then where each data version from there on kept it. Column 2 is any version before 3.
-- A path ending in "!" holds the value as text, and {path, value} holds another value. The last column is what the migrations must produce.
-- A new migration step needs a column for the version that it converts to. Version 3 is the oldest that the specification supports.
local OLDEST, NEWEST = 2, 15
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
		{7, [2]="points_cost_totals.unspent_points", [3]="pointtotals.unspentpoints", [11]="pointtotals.unspent", [12]="pointtotals.unspentpoints"},
	},
	-- An orc with 4 of 14 HP left. The Half Move/Dodge box kept its halved values in the ordinary fields.
	["combattracker.list.id-00001"] = {
		{"Orc", [2]="name"}, {14, [2]="attributes.hps", [4]="attributes.hitpoints"}, {10, [8]="injury"},
		{11, [2]="attributes.fps", [4]="attributes.fatiguepoints"}, {9, [2]="fps"}, {2, [8]="fatigue"}, {"<p>Snores.</p>", [2]="notes!", [14]="text!"},
		{1, [2]="attributes.halfmovedodge", [12]=false}, {1, [2]="attributes.halfmovedodge_auto", [12]=false},
		{"5", [2]="basemove"}, {"3", [2]="attributes.move"}, {1, [12]="moveeffects"}, {9, [2]="basedodge", [12]="combat.dodge"},
		{4, [2]="hps"}, {5, [12]="effdodge"},
		-- Effects: 2 minutes, 10 seconds, an upward counter, hours, days, one without a duration and one without a unit, which never counted down
		{120, [2]={"effects.id-00001.duration", 2}, [11]="effects.id-00001.duration"}, {"end", [2]={"effects.id-00001.units", "min"}, [11]="effects.id-00001.expiration"},
		{10, [2]="effects.id-00002.duration"}, {"end", [2]={"effects.id-00002.units", "sec"}, [11]="effects.id-00002.expiration"},
		{3, [2]="effects.id-00003.duration"}, {"incend", [2]={"effects.id-00003.units", "sec+"}, [11]="effects.id-00003.expiration"},
		{4, [2]="effects.id-00004.duration"}, {"hour", [2]={"effects.id-00004.units", "hr"}, [11]="effects.id-00004.expiration"},
		{5, [2]="effects.id-00005.duration"}, {"day", [2]={"effects.id-00005.units", "day"}, [11]="effects.id-00005.expiration"},
		{0, [2]="effects.id-00006.duration"}, {"perm", [2]={"effects.id-00006.units", "sec"}, [11]="effects.id-00006.expiration"},
		{0, [2]={"effects.id-00007.duration", 5}, [11]="effects.id-00007.duration"}, {"perm", [2]={"effects.id-00007.units", ""}, [11]="effects.id-00007.expiration"},
		{"Rage; ATK: +2 melee", [2]="effects.id-00002.label"},
		{"Tipsy; CHECK: -1 dx, iq; ATK: -1", [2]="effects.id-00003.label"},
		{"Bless; ATK: +1", [2]="effects.id-00001.label"}, {"on", [2]="effects.id-00001.status", [11]=false},
	},
	["combattracker.effects.id-00001"] = {
		{"Fog; ATK: -1 ranged", [2]="label"}, {180, [2]={"duration", 3}, [11]="duration"}, {"end", [2]={"units", "min"}, [11]="expiration"},
	},
	-- Releases before v3.20.0 renamed these NPC fields without converting them, so any version can still hold the old ones.
	["npc.id-00001"] = {
		{"Goblin", [2]="name"}, {"<p>Hides by day.</p>", [2]="notes!", [14]="text!"}, {"<p>Hides by day.</p>", [12]={"text!", "<p />"}, [14]="text!"},
		{14, [2]="attributes.hps", [14]="attributes.hitpoints"}, {12, [2]="attributes.fps", [14]="attributes.fatiguepoints"},
		{"-2 from guards", [2]="traits.reaction_modifiers", [14]="traits.reactionmodifiers"},
		{"Stealth", [2]="abilitieslist.id-00001.name", [14]="abilities.abilitieslist.id-00001.name"},
		{13, [2]="abilitieslist.id-00001.level", [14]="abilities.abilitieslist.id-00001.level"},
	},
	-- What the GM entered since then stays.
	["npc.id-00002"] = {
		{"<p>Fled.</p><p>Hides by day.</p>", [2]={"text!", "<p>Fled.</p>"}, [14]="text!"}, {"<p>Hides by day.</p>", [2]="notes!", [14]=false},
		{15, [2]="attributes.hitpoints"}, {14, [2]="attributes.hps", [14]=false},
	},
	-- Vehicles had a notes box on the Main tab and one on the Notes tab. The Notes tab now shows the text of both.
	["vehicle.id-00001"] = {
		{"Truck", [2]="name"}, {"<p>Rusty.</p><p>Stolen.</p>", [2]={"notes!", "<p>Rusty.</p>"}, [15]="notes!"}, {"<p>Stolen.</p>", [2]="text!", [15]=false},
	},
	["vehicle.id-00002"] = {{"Boat", [2]="name"}, {"<p>Leaks.</p>", [2]="text!", [15]="notes!"}},
	["vehicle.id-00003"] = {{"Jet", [2]="name"}, {"<p>Loud.</p>", [2]="notes!"}, {"<p />", [2]="text!", [15]=false}},
	["combattracker.list.id-00002"] = {
		{"Van", [2]="name"}, {"<p>Slow.</p><p>Bugged.</p>", [2]={"notes!", "<p>Slow.</p>"}, [15]="notes!"}, {"<p>Bugged.</p>", [2]="text!", [15]=false},
	},
	-- Library effects keep the unit for the next time they are used.
	["effects.id-00001"] = {{"Ward; IMMUNE: tox", [2]="label"}, {2, [2]="duration"}, {"end", [2]={"units", "min"}, [11]="expiration"}, {"minute", [11]="unit"}, {"on", [2]="status", [11]=false}},
	["effects.id-00002"] = {{10, [2]="duration"}, {"end", [2]={"units", "sec"}, [11]="expiration"}, {"", [11]="unit"}},
	["effects.id-00003"] = {{3, [2]="duration"}, {"incend", [2]={"units", "sec+"}, [11]="expiration"}, {"", [11]="unit"}},
	["effects.id-00004"] = {{4, [2]="duration"}, {"hour", [2]={"unit", "hr"}, [11]="unit"}},
	["effects.id-00005"] = {{5, [2]="duration"}, {"day", [2]={"units", "day"}, [11]="unit"}},
	["effects.id-00006"] = {{0, [2]="duration"}, {"perm", [2]={"units", "sec"}, [11]="expiration"}},
	["effects.id-00007"] = {{0, [2]={"duration", 5}, [11]="duration"}, {"perm", [2]={"units", ""}, [11]="expiration"}},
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

local function store(record, rows, version)
	for _,row in ipairs(rows) do
		local path, kind, value = stored(row, version)
		if path then DB.setValue(record .. "." .. path, "", kind, value) end
	end
end
local function expectConverted(record, rows, version)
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

case("campaigns of every older data version convert completely after one backup and open unchanged the next time", function()
	local backups, backup = 0, nil
	DB.backup = function() backups, backup = backups + 1, dump(root) end
	assert(NEWEST == dataVersion, "add a column for the new data version")
	for version = OLDEST, NEWEST - 1 do
		newDatabase()
		DB.setValue("combattracker.list.id-00001.link", "", "windowreference", "npc", "")
		DB.setValue("combattracker.list.id-00002.link", "", "windowreference", "vehicle", "")
		for record,rows in pairs(history) do store(record, rows, version) end
		local before = dump(root)
		backups = 0
		load(version)
		assert(backups == 1 and backup == before, "version " .. version .. ": one backup is due before the first change")

		for record,rows in pairs(history) do expectConverted(record, rows, version) end
		local orcNode = DB.findNode("combattracker.list.id-00001")
		assert(#effects(orcNode, halfMove) == 1, "version " .. version .. ": Half Move & Dodge is missing")

		local converted = dump(root)
		load(dataVersion)
		assert(backups == 1 and dump(root) == converted, "version " .. version .. ": opening the converted campaign again changed it")
		-- Test builds stamped campaigns 13 with the last step already done
		load(13)
		assert(dump(root) == converted, "version " .. version .. ": converting the campaign again changed it")
	end
end)

case("the weapons and armor of a character from before v3.20.0 start equipped", function()
	local module = "Old Heroes"
	-- v3.19.2 showed the entries of an item whether it was carried or not
	local function newHero(carried)
		local pc = fill(DB.createChild(DB.createNode("charsheet")), {name="Hero", ["attributes.hitpoints"]=12, ["encumbrance.load"]=0})
		for name,list in pairs({Rifle="combat.rangedcombatlist", Mail="combat.defenseslist", Sword="combat.meleecombatlist", Rope=false}) do
			local item = fill(DB.createChild(DB.createChild(pc, "inventorylist")), {name=name, carried=carried, count=1, weight=2})
			if list then
				local entry = fill(DB.createChild(DB.createChild(pc, list)), {name=name, isHidden=0})
				DB.setValue(entry, "shortcut", "windowreference", "item", ".....inventorylist." .. item.name)
			end
		end
		return pc
	end
	local function expectCarried(pc, linked, rope)
		for _,item in ipairs(DB.getChildList(pc, "inventorylist")) do
			local name = DB.getValue(item, "name")
			expect(item, {carried = name == "Rope" and rope or linked})
		end
		local shown = (linked == 2)
		assert(CharManager.hasMeleeWeapons(pc) == shown and CharManager.hasRangedWeapons(pc) == shown and CharManager.hasDefenses(pc) == shown)
	end
	DB.getImportRulesetVersion = function() return nil, nil, {GURPS = 10} end
	for carried = 0, 2 do
		newDatabase()
		local pc = newHero(carried)
		load(10)
		expectCarried(pc, 2, carried)
		CharEncumbranceManager.updateEncumbrance(pc)
		expect(pc, {["encumbrance.load"] = carried == 0 and 6 or 8})
		local converted = dump(pc)
		load(dataVersion)
		assert(dump(pc) == converted)

		local imported, pregen = newHero(carried), newHero(carried)
		DB.getRulesetVersion = function(name) return nil, nil, {GURPS = name == module and 10} end
		VersionManagerGURPS4e.onCharImport(imported)
		VersionManagerGURPS4e.onPregenCharAdded(pregen, module)
		expectCarried(imported, 2, carried)
		expectCarried(pregen, 2, carried)

		newDatabase()
		pc = newHero(carried)
		load(12)
		expectCarried(pc, carried, carried)
	end
end)

case("an effect hotkey saved by v3.19.2 adds the effect under its own name and with its time unit", function()
	local _, orc = newTracker()
	for text,expected in pairs({
		["Stunned [UNITS SEC]"]="Stunned 3 end", ["Burning [UNITS SEC+]"]="Burning 3 incend", ["Blessed [UNITS MIN]"]="Blessed 180 ",
		["Drunk [UNITS HR]"]="Drunk 3 hour", ["Cursed [UNITS DAY]"]="Cursed 3 day",
	}) do
		local fields = EffectManager.decodeEffectFromText(text)
		fields.nDuration = 3
		local effect = addEffect(orc, fields)
		local got = table.concat({DB.getValue(effect, "label"), DB.getValue(effect, "duration"), DB.getValue(effect, "expiration", "")}, " ")
		assert(got == expected, text .. " became " .. got)
	end
end)

case("NPCs and vehicles from a file and the NPCs, vehicles and effects of a module from an older data version are converted", function()
	local module = "Old Monsters"
	DB.getRoot = function(name) return name == module and DB.createNode("module") end
	RecordDataManager.getDataPaths = function(kind)
		return ({npc={"npc", "reference.npcs"}, vehicle={"vehicle", "reference.vehicles"}, effect={"effects"}})[kind]
	end
	local function inReference(id) return "module.reference." .. id:gsub("^%a+", "%0s") end
	for version = OLDEST, NEWEST - 1 do
		newDatabase()
		for id,rows in pairs(history) do
			if id:match("^npc") or id:match("^vehicle") then
				store(id, rows, version)
				store("module." .. id, rows, version)
				store(inReference(id), rows, version)
			elseif id:match("^effects") then
				store("module." .. id, rows, version)
			end
		end
		DB.getImportRulesetVersion = function() return nil, nil, {GURPS = version} end
		DB.getRulesetVersion = function(name) return nil, nil, {GURPS = name == module and version} end
		for _,kind in ipairs({"npc", "vehicle"}) do
			for _,node in ipairs(DB.getChildList(kind)) do VersionManagerGURPS4e.onImport(node) end
		end
		VersionManagerGURPS4e.onModuleLoad(module)
		for id,rows in pairs(history) do
			if id:match("^npc") or id:match("^vehicle") then
				expectConverted(id, rows, version)
				expectConverted("module." .. id, rows, version)
				expectConverted(inReference(id), rows, version)
			elseif id:match("^effects") then
				expectConverted("module." .. id, rows, version)
			end
		end
	end
end)

case("a module from an older data version stays converted after the campaign saves its changes and after Revert", function()
	local module, saved = "Old Monsters", {}
	local converted, reverted, edited = "module.npc.id-00001", "module.npc.id-00002", "module.effects.id-00002"
	DB.getRoot = function() return DB.createNode("module") end
	DB.getModule = function(node) return node.path:match("^module%.") and module or "" end
	DB.isIntact = function(node) return not saved[node.path] end
	RecordDataManager.getDataPaths = function(kind) return {({npc="npc", vehicle="vehicle", effect="effects"})[kind]} end
	RecordDataManager.getRecordTypeFromRecordPath = function(path) return ({npc="npc", vehicle="vehicle", effects="effect"})[path:gsub("^module%.", ""):match("^%a+")] end
	-- Fantasy Grounds reports the version of the campaign's own changes as soon as it saved any
	local function loadModule(version, intact)
		DB.getRulesetVersion = function() return nil, nil, {GURPS = version} end
		Module.getModuleInfo = function() return {intact = intact} end
		VersionManagerGURPS4e.onModuleLoad(module)
	end
	local function revert(path, version)
		if DB.findNode(path) then DB.deleteNode(path) end
		store(path, history[path:gsub("^module%.", "")], version)
		saved[path] = nil
		fire("onIntegrityChange", DB.findNode(path), DB.findNode(path))
	end

	for version = OLDEST, NEWEST - 1 do
		newDatabase()
		saved = {}
		loadModule(version, true)
		VersionManagerGURPS4e.onTabletopInit()
		for _,handler in ipairs(handlers) do
			local path = handler.path:match("^(%a+)%.%*@%*$")
			handler.pattern = "^module%." .. assert(path, handler.path .. " misses the records of modules") .. "%.[^.]+$"
		end
		store(converted, history["npc.id-00001"], version)
		fill(DB.createNode(edited), {label="Ward", duration=5})
		saved[edited] = true
		local effect = dump(DB.findNode(edited))
		fire("onIntegrityChange", DB.findNode(edited), DB.findNode(edited))
		assert(dump(DB.findNode(edited)) == effect, "version " .. version .. ": an edit of the GM changed")
		loadModule(NEWEST, false)
		expectConverted(converted, history["npc.id-00001"], version)
		assert(dump(DB.findNode(edited)) == effect, "version " .. version .. ": a record that the campaign saved in the current format changed")

		for _,path in ipairs({reverted, "module.vehicle.id-00001", "module.effects.id-00001"}) do
			revert(path, version)
			expectConverted(path, history[path:gsub("^module%.", "")], version)
		end

		local pregen = fill(DB.createNode("charsheet.id-00001"), {["pointtotals.unspent"]=7})
		VersionManagerGURPS4e.onPregenCharAdded(pregen, module)
		assert((DB.getValue(pregen, "pointtotals.unspentpoints") == 7) == (version < 12))
	end

	loadModule(NEWEST, true)
	local effect = fill(DB.createNode("module.effects.id-00008"), {label="Ward", duration=5})
	local current = dump(effect)
	fire("onIntegrityChange", effect, effect)
	loadModule(NEWEST, false)
	assert(dump(effect) == current, "a module in the current format is converted")

	Session.IsHost, handlers = false, {}
	VersionManagerGURPS4e.onTabletopInit()
	assert(#handlers == 0)
end)

case("a module without a data version keeps both notes of its vehicles, however often it loads", function()
	local module, id = "Old Garage", "vehicle.id-00001"
	DB.getRoot = function(name) return name == module and DB.createNode("module") end
	RecordDataManager.getDataPaths = function(kind) return {kind} end
	for _,version in ipairs({ {}, {GURPS = 0} }) do
		DB.getRulesetVersion = function() return nil, nil, version end
		newDatabase()
		store("module.npc.id-00001", history["npc.id-00001"], 2)
		store("module." .. id, history[id], 14)
		local goblin = dump(DB.findNode("module.npc.id-00001"))
		for _ = 1,2 do
			VersionManagerGURPS4e.onModuleLoad(module)
			expectConverted("module." .. id, history[id], 14)
			DB.setValue("module." .. id .. ".text", "", "formattedtext", "<p>Stolen.</p>")
		end
		assert(dump(DB.findNode("module.npc.id-00001")) == goblin)
	end
end)

case("a character file from before data version 3 keeps the skill and spell levels typed on the sheet", function()
	newDatabase()
	store("charsheet.id-00001", history["charsheet.id-00001"], 2)
	load(dataVersion)
	DB.getImportRulesetVersion = function() return nil, nil, {GURPS = 2} end
	local hero = DB.findNode("charsheet.id-00001")
	VersionManagerGURPS4e.onImport(hero)
	expect(hero, {
		["abilities.skilllist.id-00001.level"]=16, ["abilities.skilllist.id-00001.level_adj"]=2, ["abilities.skilllist.id-00001.relativelevel"]="DX+3",
		["abilities.spelllist.id-00001.level"]=10, ["abilities.spelllist.id-00001.level_adj"]=1,
	})
end)

--
-- Reach
--

case("the circle around a token follows REACH effects and the Reach on the sheet stays as typed", function()
	local pc, hero, orc, van = newParty()
	fill(hero, {["traits.reach"]="C, 1", ["attributes.dexterity"]=12})
	for _,row in ipairs({{pc, hero, 1, "C, 1"}, {orc, orc, 2, "1,2"}}) do
		local node, sheet, reach, typed = unpack(row)
		expect(node, {reach=reach})
		addEffect(node, {sName="Test; REACH: +2"})
		expect(node, {reach=reach + 2})
		local effect = effects(node, "Test")[1]
		fill(effect, {label="Test; REACH(spell): +2"})
		expect(node, {reach=reach})
		fill(effect, {label="Test; REACH(melee): +1"})
		expect(node, {reach=reach + 1})
		fill(effect, {isactive=0})
		expect(node, {reach=reach})
		fill(effect, {isactive=1})
		expect(node, {reach=reach + 1})
		fill(sheet, {["traits.reach"]="5"})
		expect(node, {reach=6})
		fill(sheet, {["traits.reach"]=typed})
		DB.deleteNode(effect)
		expect(node, {reach=reach})
		expect(sheet, {["traits.reach"]=typed})
	end

	local moved = 0
	local onSizeChanged = ActorCommonManager.onSizeChanged
	ActorCommonManager.onSizeChanged = function(...) moved = moved + 1 return onSizeChanged(...) end
	addEffect(orc, {sName="Aim; ATK: +1"})
	assert(moved == 0, "an effect without REACH redrew the token's circle")
	addEffect(orc, {sName="Rage; REACH: +1 IF Wounded"})
	expect(orc, {reach=2})
	fill(orc, {injury=1})
	expect(orc, {reach=3})
	fill(orc, {injury=0})
	expect(orc, {reach=2, ["traits.reach"]="1,2"})
	addEffect(van, {sName="Test; REACH: +2"})
	expect(van, {reach=0})

	addEffect(orc, {sName="Long; REACH: +4"})
	expect(orc, {reach=6})
	expect(track("npc", orc), {reach=2, ["traits.reach"]="1,2"})
end)

--
-- Recovery rolls
--

local PHYSICAL, MENTAL = "Physical Stun; RECOVER: HT on end; SKIPTURN; DEF: -4", "Mental Stun; RECOVER: IQ on end; SKIPTURN; DEF: -4 IF !Physical Stun"
local WAITS = "Nauseated; RECOVER: HT on start; SKIPTURN"

Input = {isControlPressed = function() return false end}

local function checks(node) return InjuryRollPendingManager.getPendingNodes(ActorManager.resolveActor(node), ActionInjury.KIND_RECOVERY) end

-- Collects the dice. Calling roll(total) gives the first of them its 3d6 total.
local function newRecovery(mode)
	local archer, orc, troll, npc = newTracker()
	fill(orc, {["attributes.intelligence"]=10, ["attributes.will"]=10})
	options[ActionInjury.OPTION_AUTOMATE_RECOVERY] = mode or "on"
	local thrown = {}
	ActionsManager.performAction = function(_, actor, roll) table.insert(thrown, {actor=actor, roll=roll}) end
	local function roll(total)
		local v = table.remove(thrown, 1)
		assert(v and v.roll.sKind == ActionInjury.KIND_RECOVERY, "no recovery roll was made")
		v.roll.nTotal = total + v.roll.nMod
		ActionInjury.onRoll(v.actor, nil, v.roll)
		return v.roll
	end
	-- The GM rolls the first waiting check of a combatant
	local function settle(node, total)
		InjuryRollPendingManager.performPendingRoll(checks(node)[1])
		return roll(total)
	end
	return {archer=archer, orc=orc, troll=troll, npc=npc, actor=ActorManager.resolveActor(orc), thrown=thrown, roll=roll, settle=settle}
end
-- The same with the character of Pat, who has this choice for recovery rolls
local function newHero(choice)
	local r = newRecovery("prompt")
	r.hero, r.pc = add("charsheet", {name="Hero", ["attributes.health"]=10, ["attributes.intelligence"]=10, ["attributes.will"]=10,
		["attributes.hitpoints"]=10, ["attributes.fatiguepoints"]=10, ["attributes.basicspeed"]="6.5", ["attributes.basicmove"]="5"})
	User = {getActiveUsers=function() return {"Pat"} end, getActiveIdentities=function() return {DB.getName(r.pc)} end}
	ActorManager.getOwner = function(actor) return ActorManager.isPC(actor) and "Pat" or "" end
	ActorManager.isOwner = function(actor) return Session.IsHost or ActorManager.isPC(actor) end
	ActionInjury.handleUserChoices({user="Pat", [ActionInjury.OPTION_AUTOMATE_RECOVERY]=choice})
	return r
end
local function names(node)
	local list = {}
	for _,v in ipairs(effects(node)) do table.insert(list, (DB.getValue(v, "label"):match("^[^;]+"))) end
	table.sort(list)
	return table.concat(list, ", ")
end
local function assertActive(node, why)
	local active = CombatManager.getActiveCT()
	assert(active == node, why .. ": " .. tostring(active and DB.getValue(active, "name")) .. " is active")
end
local function passTurn(r, total)
	CombatManager.requestActivation(r.archer)
	CombatManager.nextActor()
	if total then return r.roll(total) end
end
local function endTurn(node)
	CombatManager.requestActivation(node)
	CombatManager.nextActor()
end

case("a recovery roll at the start of the turn decides whether the combatant acts", function()
	for _,mode in ipairs({"on", "prompt"}) do
		for _,total in ipairs({10, 11}) do
			local r = newRecovery(mode)
			addEffect(r.orc, {sName="Nauseated; RECOVER: HT on start; SKIPTURN"})
			local function takeTurn(result)
				passTurn(r)
				assertActive(r.orc, "the tracker did not wait for the roll")
				if mode == "prompt" then
					assert(#r.thrown == 0)
					InjuryRollPendingManager.performPendingRoll(InjuryRollPendingManager.getPendingNodes(r.actor)[1])
				end
				assert(#r.thrown == 1, #r.thrown .. " rolls")
				r.roll(result)
			end
			takeTurn(total)
			assert(#InjuryRollPendingManager.getPendingNodes(r.actor) == 0)
			assertActive(total == 10 and r.orc or r.troll, "rolled " .. total)
			assert(names(r.orc) == (total == 10 and "" or "Nauseated"))
			if total == 11 then
				takeTurn(10)
				assertActive(r.orc, "the next turn")
			end
		end
	end
end)

case("a recovery roll at the end of the turn is made as the tracker passes a combatant that skips it", function()
	local r = newRecovery()
	addEffect(r.orc, {sName="Nauseated; RECOVER: HT-3; SKIPTURN"})
	passTurn(r)
	assertActive(r.troll, "the turn was not skipped")
	assert(#r.thrown == 1)
	local roll = r.roll(8)
	assert(roll.nTarget == 10 and roll.nMod == -3 and names(r.orc) == "Nauseated")
	assertActive(r.troll, "a failed roll at the end of the turn moved the tracker")
	passTurn(r, 7)
	assert(names(r.orc) == "")
	passTurn(r)
	assertActive(r.orc, "after the recovery")

	-- Without SKIPTURN the roll follows the combatant's own turn
	addEffect(r.orc, {sName="Dizzy; RECOVER: HT; ATK: -2"})
	passTurn(r)
	assert(#r.thrown == 0)
	CombatManager.nextActor()
	r.roll(10)
	assert(names(r.orc) == "")
end)

case("a combatant is passed over when no roll at the start of the turn could let it act", function()
	local waits = "Nauseated; RECOVER: HT on start; SKIPTURN"
	for why,row in pairs({
		["another effect skips the turn"]={setup=function(r) addEffect(r.orc, {sName="Held; SKIPTURN"}) end, rolls=1},
		["another effect recovers at the end"]={setup=function(r) addEffect(r.orc, {sName="Dizzy; RECOVER: HT; SKIPTURN"}) end, rolls=2},
		["the GM skips the combatant"]={setup=function(r) fill(r.orc, {skip=1}) end, rolls=1},
		["recovery rolls are off"]={setup=function() options[ActionInjury.OPTION_AUTOMATE_RECOVERY] = "off" end, rolls=0},
		["no combatant is automated"]={setup=function() options[ActionInjury.OPTION_SCOPE] = "off" end, rolls=0},
		["dead"]={setup=function(r) addEffect(r.orc, {sName="Dead; SKIPTURN"}) end, rolls=0},
		["the effect is skipped this turn"]={setup=function(r) fill(effects(r.orc)[1], {isactive=2}) end, rolls=0},
		["the condition of the roll is not met"]={label="Nauseated; RECOVER: HT on start IF Wounded; SKIPTURN", rolls=0},
	}) do
		local r = newRecovery()
		addEffect(r.orc, {sName=row.label or waits})
		if row.setup then row.setup(r) end
		passTurn(r)
		assertActive(why == "the effect is skipped this turn" and r.orc or r.troll, why)
		local count = 0
		while r.thrown[1] do r.roll(10) count = count + 1 end
		assert(count == row.rolls, why .. ": " .. count .. " rolls")
		assertActive(why == "the effect is skipped this turn" and r.orc or r.troll, why .. ", after the rolls")
		options[ActionInjury.OPTION_SCOPE] = ActionInjury.SCOPE_ALL
	end
end)

case("two effects that hold the turn both need a success, and a failure passes the turn once", function()
	for _,row in ipairs({{10, 10, "orc", ""}, {10, 11, "troll", "Choking"}, {11, 10, "troll", "Nauseated"}, {11, 11, "troll", "Choking, Nauseated"}}) do
		local r = newRecovery()
		addEffect(r.orc, {sName="Nauseated; RECOVER: HT on start; SKIPTURN"})
		addEffect(r.orc, {sName="Choking; RECOVER: HT on start; SKIPTURN"})
		passTurn(r, row[1])
		r.roll(row[2])
		assertActive(r[row[3]], row[1] .. " and " .. row[2])
		assert(names(r.orc) == row[4], names(r.orc))
	end
end)

case("a check discarded at the start of the turn passes the turn, and a removed effect gives it", function()
	local r = newRecovery("prompt")
	local label = "Nauseated; RECOVER: HT on start; SKIPTURN"
	addEffect(r.orc, {sName=label})
	passTurn(r)
	InjuryRollPendingManager.removePending(InjuryRollPendingManager.getPendingNodes(r.actor)[1])
	assertActive(r.troll, "discarded")
	assert(names(r.orc) == "Nauseated")

	passTurn(r)
	assertActive(r.orc, "the next turn")
	DB.deleteNode(effects(r.orc)[1])
	assert(#InjuryRollPendingManager.getPendingNodes(r.actor) == 0, "the check outlived its effect")
	assertActive(r.orc, "the GM removed the effect")

	-- The GM moves on while the check waits. Its result still counts, and moves nothing.
	addEffect(r.orc, {sName=label})
	passTurn(r)
	CombatManager.nextActor()
	assertActive(r.troll, "the GM moved on")
	assert(names(r.orc) == "Nauseated")
	InjuryRollPendingManager.performPendingRoll(InjuryRollPendingManager.getPendingNodes(r.actor)[1])
	r.roll(11)
	assertActive(r.troll, "a late failure")
	assert(names(r.orc) == "Nauseated")
end)

case("effects with the same name and recovery share a roll, and others have their own", function()
	local r = newRecovery()
	for _,label in ipairs({"Nauseated; RECOVER: HT", "nauseated; RECOVER: HT on end; DEF: -1", "Nauseated; RECOVER: HT-2", "Nauseated; RECOVER: HT-2; DEF: -1", "Choking; RECOVER: HT"}) do
		addEffect(r.orc, {sName=label})
	end
	CombatManager.requestActivation(r.orc)
	CombatManager.nextActor()
	local targets = {}
	for _,total in ipairs({10, 10, 11}) do
		local roll = r.roll(total)
		table.insert(targets, EffectRecoveryManager.getName(roll.sRecovery) .. roll.nMod)
	end
	assert(#r.thrown == 0 and table.concat(targets, " ") == "Nauseated0 Nauseated-2 Choking0", table.concat(targets, " "))
	assert(names(r.orc) == "Choking, Nauseated, Nauseated", names(r.orc))
	assert(DB.getValue(effects(r.orc, "Nauseated")[1], "label") == "Nauseated; RECOVER: HT-2")
end)

case("Unconscious, Mortally Wounded, Dead and Destroyed end stun and keep it away, and stun ends none of them", function()
	for _,condition in ipairs({"Unconscious", "Mortally Wounded", "Dead", "Destroyed"}) do
		local r = newRecovery()
		addEffect(r.orc, {sName=PHYSICAL})
		addEffect(r.orc, {sName=MENTAL})
		addEffect(r.orc, {sName="Nauseated; RECOVER: HT"})
		assert(names(r.orc) == "Mental Stun, Nauseated, Physical Stun", names(r.orc))
		EffectManagerGURPS4e.addAutoCondition(r.actor, condition, nil, true)
		local kept = condition < "Nauseated" and condition .. ", Nauseated" or "Nauseated, " .. condition
		assert(names(r.orc) == kept, names(r.orc))
		addEffect(r.orc, {sName=PHYSICAL})
		addEffect(r.orc, {sName=MENTAL})
		assert(names(r.orc) == kept, "stun added while " .. condition .. ": " .. names(r.orc))
		passTurn(r)
		local rolls = (condition == "Dead" or condition == "Destroyed") and 0 or 1
		assert(#r.thrown == rolls, condition .. ": " .. #r.thrown .. " rolls")
		if rolls == 1 then
			r.roll(10)
			assert(names(r.orc) == condition, names(r.orc))
		end
	end
end)

case("bonuses to recovery rolls follow the attribute, the condition and the name of the effect", function()
	for _,row in ipairs({
		-- the bonus, then the modifier to recover from Physical Stun, Mental Stun, Nauseated, Choking and Gas
		{"HT(recovery): +1", 1, 0, 1, 1, 1}, {"HT(stunned): +2", 2, 0, 0, 0, 0}, {"IQ(stunned): +6", 0, 6, 0, 0, 0}, {"IQ(mental stun): +3", 0, 3, 0, 0, 0},
		{"HT(nauseated): +2", 0, 0, 2, 0, 2}, {'HT("Choking"): +4', 0, 0, 0, 4, 0}, {"HT: +1", 1, 0, 1, 1, 1}, {"HT(knockdown): +5", 0, 0, 0, 0, 0},
	}) do
		for i,label in ipairs({PHYSICAL, MENTAL, "Nauseated; RECOVER: HT", "Choking; RECOVER: HT", "Gas; Nauseated; RECOVER: HT"}) do
			local r = newRecovery()
			addEffect(r.orc, {sName="Bonus; " .. row[1]})
			addEffect(r.orc, {sName=label})
			CombatManager.requestActivation(r.orc)
			CombatManager.nextActor()
			local v = r.thrown[1]
			ActionInjury.modRoll(v.actor, nil, v.roll)
			assert(v.roll.nMod == row[i + 1], string.format("%s gave %d to %s", row[1], v.roll.nMod, label))
			r.roll(10)
		end
	end
end)

case("only an effect that the GM keeps to themselves hides its recovery roll", function()
	for i,row in ipairs({{true, false}, {true, true}}) do
		local r = newRecovery()
		fill(r.orc, {friendfoe="friend"})
		for n,hidden in ipairs(row) do
			local effect = addEffect(r.orc, {sName="Nauseated; RECOVER: HT; ATK: -" .. n})
			DB.setValue(effect, "isgmonly", "number", hidden and 1 or 0)
		end
		CombatManager.requestActivation(r.orc)
		CombatManager.nextActor()
		assert(#r.thrown == 1 and (r.thrown[1].roll.sHidden == "1") == (i == 2), "wrong privacy in row " .. i)
		r.roll(10)
	end
end)

case("a Global Effect asks no one to recover and holds no turn", function()
	local r = newRecovery("prompt")
	fill(DB.createChild(DB.createNode(CombatManager.CT_EFFECT_PARENT)), {label="Gas; RECOVER: HT on start; IF: Prone; SKIPTURN", isactive=1})
	addEffect(r.orc, {sName="Prone"})
	addEffect(r.troll, {sName="Gas; RECOVER: HT on start IF Wounded"})
	passTurn(r)
	assertActive(r.troll, "the orc is prone")
	assert(#checks(r.troll) == 0, "a check waits")
end)

case("a failed check passes the turn when something else skips the bearer by now, without using that up", function()
	local r = newRecovery("prompt")
	addEffect(r.orc, {sName=WAITS})
	passTurn(r)
	assertActive(r.orc, "the check waits")
	addEffect(r.orc, {sName="Unconscious; SKIPTURN"})
	r.settle(r.orc, 11)
	assertActive(r.troll, "the check failed")

	r = newRecovery("prompt")
	addEffect(r.orc, {sName="Dizzy; RECOVER: HT on start; ATK: -2"})
	passTurn(r)
	addEffect(r.orc, {sName="Lose a turn; SKIPTURN", sApply="action"})
	r.settle(r.orc, 11)
	assert(names(r.orc) == "Dizzy, Lose a turn", names(r.orc))
	assertActive(r.orc, "the check that failed held no turn")
end)

case("a failed roll that costs the turn uses up its own effect", function()
	for apply,left in pairs({action="", roll="", single="Nauseated; RECOVER: HT on start"}) do
		local r = newRecovery()
		addEffect(r.orc, {sName=WAITS, sApply=apply})
		passTurn(r, 11)
		assertActive(r.troll, apply .. ": the roll failed")
		assert((effects(r.orc)[1] and DB.getValue(effects(r.orc)[1], "label") or "") == left, apply)
	end
end)

case("a late failure passes no turn that it was not made for", function()
	-- The next round's roll is queued
	local r = newRecovery()
	DB.deleteNode(r.archer)
	addEffect(r.orc, {sName=WAITS})
	CombatManager.nextRound(1)
	CombatManager.nextRound(1)
	r.roll(11)
	r.roll(10)
	assert(names(r.orc) == "")
	assertActive(r.orc, "this turn's roll succeeded")

	-- The dice of this turn's roll are in the air
	r = newRecovery()
	addEffect(r.orc, {sName=WAITS})
	passTurn(r)
	local closed = table.remove(r.thrown)
	ActionInjury.cancelRoll(closed.actor, closed.roll)
	InjuryRollPendingManager.performPendingRoll(checks(r.orc)[1])
	passTurn(r)
	assert(#r.thrown == 2)
	r.roll(11)
	assertActive(r.orc, "this turn's roll is open")

	-- Someone else acts
	r = newRecovery("prompt")
	addEffect(r.orc, {sName=WAITS})
	passTurn(r)
	CombatManager.nextActor()
	options[ActionInjury.OPTION_AUTOMATE_RECOVERY] = "off"
	r.settle(r.orc, 11)
	assertActive(r.troll, "the troll's turn")

	-- The roll was for the end of the turn
	r = newRecovery("prompt")
	addEffect(r.orc, {sName="Nauseated; RECOVER: HT; SKIPTURN"})
	passTurn(r)
	CombatManager.requestActivation(r.orc)
	r.settle(r.orc, 11)
	assertActive(r.orc, "the GM gave the orc a turn")
end)

case("a failed roll of the last combatant in the order starts the next round", function()
	local r = newRecovery("prompt")
	addEffect(r.troll, {sName=WAITS})
	endTurn(r.orc)
	assertActive(r.troll, "the check waits")
	local round = DB.getValue(CombatManager.CT_ROUND, 0)
	r.settle(r.troll, 11)
	assertActive(r.archer, "the check failed")
	assert(DB.getValue(CombatManager.CT_ROUND, 0) == round + 1)
end)

case("SKIPTURN takes the last turn of a duration that counts down at the start of the turn", function()
	for _,mode in ipairs({"on", "prompt"}) do
		for _,label in ipairs({"Nauseated; SKIPTURN", "Nauseated; RECOVER: HT; SKIPTURN", WAITS}) do
			local r = newRecovery(mode)
			addEffect(r.orc, {sName=label, nDuration=1, sExpiration="", sInitSource="target"})
			passTurn(r)
			assertActive(r.troll, mode .. ", " .. label)
			assert(names(r.orc) == "" and #r.thrown == 0 and #checks(r.orc) == 0, mode .. ", " .. label)
		end
	end
	for why,fields in pairs({["two turns left"]={nDuration=2, sInitSource="target"}, ["counts down on another's turn"]={nDuration=1, sInitSource="source"}}) do
		local r = newRecovery("prompt")
		fields.sName, fields.sExpiration, fields.sSource = WAITS, "", DB.getPath(r.troll)
		addEffect(r.orc, fields)
		passTurn(r)
		assertActive(r.orc, why)
		assert(#checks(r.orc) == 1, why)
	end
end)

case("an effect that runs out at the end of the turn asks for no roll", function()
	local r = newRecovery()
	addEffect(r.orc, {sName="Poison; RECOVER: HT; ST: -4; AFTER: 10 end; Weak; ST: -2", nDuration=1, sExpiration="end", sInitSource="target"})
	endTurn(r.orc)
	assert(names(r.orc) == "Weak" and #r.thrown == 0, names(r.orc) .. ", " .. #r.thrown .. " rolls")

	-- Another one deals damage as it runs out
	r = newRecovery()
	Input.isShiftPressed = Input.isControlPressed
	addEffect(r.orc, {sName="Bomb; TAKEDMG: 1d burn on expire", nDuration=1, sExpiration="end", sInitSource="target"})
	addEffect(r.orc, {sName="Poison; RECOVER: HT", nDuration=1, sExpiration="end", sInitSource="target"})
	endTurn(r.orc)
	assert(names(r.orc) == "" and #r.thrown == 0, names(r.orc) .. ", " .. #r.thrown .. " rolls")
end)

case("dice count for the check that they were thrown for, also when a new check has its place", function()
	local r = newHero("off")
	addEffect(r.hero, {sName="Choking; RECOVER: HT on start; ATK: -4"})
	addEffect(r.hero, {sName="Nauseated; RECOVER: HT-4; DEF: -1"})
	passTurn(r)
	assertActive(r.hero, "the first turn")
	InjuryRollPendingManager.performPendingRoll(checks(r.hero)[1])
	CombatManager.nextActor()
	r.roll(10)
	assert(names(r.hero) == "Nauseated" and #checks(r.hero) == 1, names(r.hero) .. ", " .. #checks(r.hero) .. " checks")
end)

case("a bearer whose failed check passes the turn still makes the others", function()
	local r = newHero("off")
	addEffect(r.hero, {sName=WAITS})
	addEffect(r.hero, {sName="Choking; RECOVER: HT on start; SKIPTURN"})
	passTurn(r)
	assert(#checks(r.hero) == 2)
	r.settle(r.hero, 11)
	assert(CombatManager.getActiveCT() ~= r.hero, "the failure did not pass the turn")
	assert(#checks(r.hero) == 1, "the second check is gone")
end)

case("the last of two failures passes the turn after a reload", function()
	local r = newRecovery("prompt")
	addEffect(r.orc, {sName="Nauseated; RECOVER: HT on start; RECOVER: IQ on start; SKIPTURN"})
	passTurn(r)
	r.settle(r.orc, 11)
	assertActive(r.orc, "one check is left")
	EffectRecoveryManager.onTurnEnd() -- Empties the lists in memory, as a reload does
	r.settle(r.orc, 11)
	assertActive(r.troll, "both checks failed")
end)

case("a new roll takes the place of a check left from the turn before", function()
	local function cancel(r)
		local v = table.remove(r.thrown, 1)
		ActionInjury.cancelRoll(v.actor, v.roll)
	end
	local r = newRecovery()
	addEffect(r.orc, {sName=WAITS})
	passTurn(r)
	cancel(r)
	assert(#checks(r.orc) == 1)
	passTurn(r)
	assert(#r.thrown == 1 and #checks(r.orc) == 0, #r.thrown .. " rolls and " .. #checks(r.orc) .. " checks")
	passTurn(r)
	cancel(r)
	assert(#r.thrown == 1 and #checks(r.orc) == 0, "cancelled while the next roll waited")
	r.roll(11)
	assertActive(r.troll, "this turn's roll failed")

	-- The new check has the privacy that its effect has now
	r = newRecovery("prompt")
	fill(r.orc, {friendfoe="friend"})
	local effect = addEffect(r.orc, {sName="Nauseated; RECOVER: HT"})
	for _,hidden in ipairs({1, 0}) do
		DB.setValue(effect, "isgmonly", "number", hidden)
		endTurn(r.orc)
		assert(#checks(r.orc) == 1 and DB.getValue(checks(r.orc)[1], "privatechat") == hidden)
	end

	-- An automatic roll of another kind leaves it
	options[ActionInjury.OPTION_AUTOMATE_KNOCKDOWN] = "on"
	ActionInjury.request(r.actor, ActionInjury.KIND_KNOCKDOWN, 0)
	InjuryRollQueueManager.startQueue(r.actor)
	assert(#r.thrown == 1 and #checks(r.orc) == 1, "the knockdown roll cleared the check")
end)

case("a check counts one result, also after it took the place of an unanswered one", function()
	local r = newRecovery("prompt")
	addEffect(r.orc, {sName=WAITS})
	passTurn(r)
	passTurn(r)
	local check = checks(r.orc)[1]
	InjuryRollPendingManager.performPendingRoll(check)
	InjuryRollPendingManager.performPendingRoll(check)
	r.roll(11)
	r.roll(10)
	assert(names(r.orc) == "Nauseated", "the second roll counted")
end)

case("the GM can roll for a player whose dice never came", function()
	local r = newHero("on")
	addEffect(r.hero, {sName=WAITS})
	passTurn(r)
	assertActive(r.hero, "the player rolls")
	local now = os.time()
	os.time = function() return now + 31 end
	assert(InjuryRollPendingManager.answerFromSheet(ActorManager.resolveActor(r.hero), {sKind="ATTRIBUTE", sTargetDesc="HT"}), "no check took the roll")
end)

case("a check held for the GM lapses with the privacy of its effect, and Reset Combat starts afresh", function()
	for _,row in ipairs({{0, 0}, {0, 1}, {1, 0}}) do
		local r = newHero("off")
		local effect = addEffect(r.hero, {sName=WAITS})
		DB.setValue(effect, "isgmonly", "number", row[1])
		passTurn(r)
		assert(#checks(r.hero) == 1)
		DB.setValue(effect, "isgmonly", "number", row[2])
		local told = {}
		RollPresentationManager.present = function(_, fn, _, _, private)
			if fn == ActionInjury.announceLapsed then table.insert(told, private) end
		end
		CombatManager.nextActor()
		assert(#checks(r.hero) == 0 and #told == 1 and told[1] == (row[1] + row[2] > 0))
	end
	-- It lapses at the next turn, also when the option leaves out its bearer by then
	local r = newHero("off")
	addEffect(r.hero, {sName="Nauseated; RECOVER: HT; ATK: -2"})
	endTurn(r.hero)
	assert(#checks(r.hero) == 1)
	options[ActionInjury.OPTION_SCOPE] = "npc"
	passTurn(r)
	options[ActionInjury.OPTION_SCOPE] = ActionInjury.SCOPE_ALL
	assertActive(r.hero, "the next turn")
	assert(#checks(r.hero) == 0)

	endTurn(r.hero)
	assert(#checks(r.hero) == 1)
	DB.deleteNode(r.archer)
	CombatManager.resetInit()
	CombatManager.nextActor()
	assertActive(r.hero, "the first turn")
	assert(#checks(r.hero) == 0, "the check outlived the combat")
end)

case("a check goes when its effect is edited, renamed or switched off", function()
	for _,change in ipairs({{"label", "string", "Nauseated; RECOVER: HT-2 on start; SKIPTURN"}, {"label", "string", "Sick; RECOVER: HT on start; SKIPTURN"}, {"isactive", "number", 0}}) do
		local r = newRecovery("prompt")
		local effect = addEffect(r.orc, {sName=WAITS})
		passTurn(r)
		assert(#checks(r.orc) == 1)
		DB.setValue(effect, unpack(change))
		assert(#checks(r.orc) == 0, tostring(change[3]))
	end
end)

case("an effect removed while the dice roll gets no summary", function()
	local r = newRecovery()
	addEffect(r.orc, {sName="Nauseated; RECOVER: HT"})
	endTurn(r.orc)
	DB.deleteNode(effects(r.orc)[1])
	local shown = {}
	RollPresentationManager.present = function(what) table.insert(shown, what) end
	r.roll(10)
	assert(table.concat(shown, " ") == "injury roll", table.concat(shown, " "))
end)

case("a combatant dead by injury is passed over and asked for nothing, without a Dead effect", function()
	InjuryManager.hasAutoConditions = function() return false end
	for _,mode in ipairs({"on", "prompt"}) do
		local r = newRecovery(mode)
		addEffect(r.orc, {sName=WAITS})
		addEffect(r.orc, {sName="Dizzy; RECOVER: HT"})
		fill(r.orc, {injury=60})
		assert(names(r.orc) == "Dizzy, Nauseated" and ActionInjury.isDead(r.actor))
		passTurn(r)
		assertActive(r.troll, mode)
		assert(#r.thrown == 0 and #checks(r.orc) == 0, mode)
	end
	local r = newRecovery("prompt")
	addEffect(r.orc, {sName="Dizzy; RECOVER: HT"})
	endTurn(r.orc)
	fill(r.orc, {injury=60})
	passTurn(r)
	assert(#checks(r.orc) == 0, "a check still waits")
end)

case("only a RECOVER that is active now is rolled for, and a success neither expires the effect nor starts AFTER", function()
	local r = newRecovery()
	addEffect(r.orc, {sName="Nauseated; RECOVER: HT; COST: 1 fp on expire; AFTER: 10; Dizzy; ATK: -1", nDuration=5, sExpiration="end"})
	addEffect(r.orc, {sName="Nauseated; ATK: -1; AFTER: 10; Nauseated; RECOVER: HT", nDuration=5, sExpiration="end"})
	local choking = addEffect(r.orc, {sName="Choking; RECOVER: HT"})
	endTurn(r.orc)
	fill(choking, {isactive=0})
	r.roll(10)
	assert(#r.thrown == 0, "rolled for an effect that was switched off")
	assert(names(r.orc) == "Choking, Nauseated" and DB.getValue(effects(r.orc, "Nauseated")[1], "label"):find("ATK: -1", 1, true), names(r.orc))
end)

case("a knockout ends stun when a switched-off Unconscious comes back", function()
	local r = newRecovery()
	EffectManagerGURPS4e.addAutoCondition(r.actor, "Unconscious", nil, true)
	fill(effects(r.orc)[1], {isactive=0})
	addEffect(r.orc, {sName=PHYSICAL})
	ActionInjury.applyOutcome(r.actor, "knockdown_unconscious", nil, {nTotal=18, nTarget=10})
	assert(not names(r.orc):find("Stun"), names(r.orc))
end)

case("a GM-only Unconscious refuses stun without telling the players", function()
	for _,hidden in ipairs({0, 1}) do
		local r = newRecovery("off")
		fill(r.orc, {tokenvis=1})
		local condition = EffectManagerGURPS4e.getConditionEffect("Unconscious")
		condition.nGMOnly = hidden
		addEffect(r.orc, condition)
		local notices = {}
		EffectNoticeManager.announceStatus = function(_, _, _, private) table.insert(notices, private) end
		EffectManager.addEffectByTable(r.actor, {sName=MENTAL})
		assert(names(r.orc) == "Unconscious" and #notices == 1 and notices[1] == (hidden == 1), names(r.orc) .. ", " .. #notices .. " notices")
		local daze = addEffect(r.orc, {sName="Daze; AFTER: 10; Mental Stun; SKIPTURN", nDuration=1, sExpiration="end"})
		EffectManager.expireEffectByNode(r.actor, daze)
		assert(#notices == 2 and notices[2] == (hidden == 1), "after Daze")
	end
end)

case("a check stays with the GM once its effect is GM-only, and a roll that ends a public effect is public", function()
	local r = newRecovery("prompt")
	fill(r.orc, {friendfoe="friend"})
	local effect = addEffect(r.orc, {sName="Nauseated; RECOVER: HT"})
	endTurn(r.orc)
	DB.setValue(effect, "isgmonly", "number", 1)
	InjuryRollPendingManager.performPendingRoll(checks(r.orc)[1])
	assert(r.thrown[1].roll.bSecret, "the dice are public")
	assert(r.roll(10).sHidden == "1", "the result is public")

	r = newRecovery()
	fill(r.orc, {friendfoe="friend"})
	effect = addEffect(r.orc, {sName="Nauseated; RECOVER: HT"})
	endTurn(r.orc)
	DB.setValue(effect, "isgmonly", "number", 1)
	assert(r.roll(10).sHidden == "1", "the result of dice in the air is public")

	r = newRecovery()
	fill(r.orc, {friendfoe="friend"})
	DB.setValue(addEffect(r.orc, {sName="Nauseated; RECOVER: HT; ATK: -2"}), "isgmonly", "number", 1)
	DB.setValue(addEffect(r.orc, {sName="Nauseated; RECOVER: HT; DEF: -1"}), "isactive", "number", 0)
	endTurn(r.orc)
	assert(not r.thrown[1].roll.bSecret, "the switched-off effect is public")
	r.roll(10)
	assert(names(r.orc) == "")

	r = newRecovery()
	fill(r.orc, {friendfoe="friend"})
	addEffect(r.orc, {sName="Choking; RECOVER: HT"})
	effect = addEffect(r.orc, {sName="Nauseated; RECOVER: HT"})
	endTurn(r.orc)
	DB.setValue(effect, "isgmonly", "number", 1)
	r.roll(11)
	assert(r.thrown[1].roll.bSecret, "the dice that waited in the queue are public")
end)

case("a condition that asks for SKIPTURN does not wait for a roll", function()
	local r = newRecovery()
	addEffect(r.orc, {sName=WAITS})
	addEffect(r.orc, {sName="Open; IF: CUSTOM(SKIPTURN); DEF: -2"})
	assert(EffectQueryManagerGURPS4e.getEffectDefense(r.actor, "dodge", 10) == 8)

	-- Two effects that ask for each other's SKIPTURN
	r = newRecovery()
	addEffect(r.orc, {sName="Held; RECOVER: HT on start IF CUSTOM(SKIPTURN); SKIPTURN"})
	addEffect(r.orc, {sName="Bound; RECOVER: ST on start IF CUSTOM(SKIPTURN); SKIPTURN"})
	passTurn(r)
end)

case("a value in brackets in a recovery roll is worked out when the effect is applied", function()
	local r = newRecovery()
	addEffect(r.orc, {sName=EffectManagerGURPS4e.resolveRollMargins("Venom; RECOVER: HT-[MOS]", {nMOS=3, nMOF=0})})
	addEffect(r.orc, {sName=EffectManagerGURPS4e.resolveRollMargins("Gas; RECOVER: HT [-MOF]", {nMOS=3, nMOF=0})})
	endTurn(r.orc)
	assert(r.roll(8).nMod == -3 and r.roll(10).nMod == 0)
	assert(names(r.orc) == "Venom", names(r.orc))
end)

case("the recovery travels to the player's computer and survives a cancelled throw", function()
	local r = newHero("on")
	fill(r.pc, {["attributes.will"]=13})
	local sent
	Comm.deliverOOBMessage = function(msg) if msg.type == InjuryRollQueueManager.OOB_MSGTYPE_THROW then sent = msg end end
	addEffect(r.hero, {sName="Dazed; RECOVER: Will-1"})
	endTurn(r.hero)
	Session.IsHost = false
	InjuryRollQueueManager.handleThrow(sent)
	Session.IsHost = true
	local roll = r.thrown[1].roll
	assert(roll.sTargetDesc == "Will" and roll.nTarget == 13 and roll.nMod == -1, roll.sTargetDesc)
	InjuryRollQueueManager.setAside(sent.sId)
	assert(#checks(r.hero) == 1 and InjuryRollPendingManager.getRecovery(checks(r.hero)[1]) == "Dazed; RECOVER: Will-1 on end")
end)

case("a player's own roll of a waiting check comes back to the GM with its recovery", function()
	local r = newHero("prompt")
	addEffect(r.hero, {sName=WAITS})
	passTurn(r)
	local sent
	Comm.deliverOOBMessage = function(msg) sent = msg end
	Session.IsHost, Session.UserName = false, "Pat"
	r.settle(r.hero, 10)
	Session.IsHost = true
	ActionInjury.handleResult(sent)
	assert(#checks(r.hero) == 0 and names(r.hero) == "", "the result did not count")
end)

case("failed rolls start one new round, then the tracker waits for the GM", function()
	local function getRound() return DB.getValue(CombatManager.CT_ROUND, 0) end
	for _,mode in ipairs({"on", "prompt"}) do
		local r = newRecovery(mode)
		local function fail(node)
			if mode == "on" then r.roll(11) else r.settle(node, 11) end
		end
		addEffect(r.archer, {sName="Unconscious; SKIPTURN"})
		addEffect(r.orc, {sName=WAITS})
		addEffect(r.troll, {sName=WAITS})
		CombatManager.nextActor()
		for press = 1,2 do
			local round = getRound()
			for turn,node in ipairs({r.orc, r.troll, r.orc, r.troll}) do
				assertActive(node, mode .. ", press " .. press .. ", turn " .. turn)
				fail(node)
			end
			assertActive(r.troll, mode .. ", press " .. press .. ": everyone failed twice")
			assert(getRound() == round + 1 and #r.thrown == 0 and #checks(r.orc) == 0, mode .. ", press " .. press)
			CombatManager.nextActor()
			assert(getRound() == round + 2, mode .. ": the GM went on")
		end

		-- Someone who can act still gets the turn
		fail(r.orc)
		fail(r.troll)
		DB.deleteNode(effects(r.troll)[1])
		fail(r.orc)
		assertActive(r.troll, mode .. ": the troll can act")
	end

	-- The GM can also move the marker by hand
	local r = newRecovery("prompt")
	addEffect(r.orc, {sName=WAITS})
	addEffect(r.troll, {sName=WAITS})
	for _ = 1,3 do CombatManager.nextActor() end
	r.settle(r.troll, 11)
	assertActive(r.archer, "a new round started")
	CombatManager.requestActivation(r.orc)
	r.settle(r.orc, 11)
	r.settle(r.troll, 11)
	assertActive(r.archer, "the archer can act")
end)

case("a skipped effect stays skipped until its last part at the start or the end of the turn, whatever else asks for it", function()
	-- Skipped after its start, an effect that acts only then sits out the next start
	local r = newRecovery()
	local effect = addEffect(r.orc, {sName="Drain; COST: 1 fp on start"})
	passTurn(r)
	DB.setValue(effect, "isactive", "number", 2)
	CombatManager.nextActor()
	assert(DB.getValue(effect, "isactive") == 2, "the skip was lost with the turn that had started")
	passTurn(r)
	assert(DB.getValue(effect, "isactive") == 1 and DB.getValue(r.orc, "fatigue", 0) == 1, "FP lost: " .. DB.getValue(r.orc, "fatigue", 0))

	-- An effect that is used up for the round is not skipped
	r = newRecovery()
	Comm.deliverOOBMessage = OOBManager.processOOBMessage
	addEffect(r.orc, {sName="Rush; ATK: +4; COST: 1 hp on end", sApply="onceperround"})
	passTurn(r)
	assert(EffectQueryManagerGURPS4e.getEffectModifier(r.actor, "ATK", {"melee"}) == 4)
	CombatManager.nextActor()
	assert(DB.getValue(r.orc, "injury", 0) == 1, "the cost was not paid")

	for _,row in ipairs({
		-- the effect, then what it does over the turn after the skipped one
		{"Drain; COST: 1 fp on start; COST: 1 hp on end", "Drain Drain"},
		{"Drain; COST: 1 fp on start; ATK: -2; COST: 1 hp on end", "Drain Drain"},
		{"Drain; COST: 1 fp on start; COST(defense): 1 fp on use; COST: 1 hp on end", "Drain Drain"},
		{"Drain; COST: 1 fp on start IF Prone; COST: 1 hp on end", "Drain"},
		{"Drain; COST: 1 fp on start; COST: 1 hp on end IF Prone", "Drain"},
		{"Drain; COST: 1 fp on start; ATK: -2", "Drain", attack=-2},
		{"Held; COST: 1 fp on start; SKIPTURN; COST: 1 hp on end", "Held Held", passed=true},
		{WAITS, "roll"},
		{"Nauseated; RECOVER: HT; SKIPTURN; DEF: -2", "roll", passed=true},
		-- Without a part at the start or the end of a turn, or with one that is still to come, the first use counts as ever
		{"Rush; ATK: -2", "", attack=-2},
		{"Rush; ATK: -2; AFTER: 10; Tired; COST: 1 fp on end", "", attack=-2},
	}) do
		local label = row[1]
		local r = newRecovery()
		Comm.deliverOOBMessage = OOBManager.processOOBMessage
		local effect = addEffect(r.orc, {sName=label})
		DB.setValue(effect, "isactive", "number", 2)
		local acted = {}
		EffectOngoingManager.performAction = function(action) if action then table.insert(acted, action.sName) end end
		local function attack(total)
			assert(EffectQueryManagerGURPS4e.getEffectModifier(r.actor, "ATK", {"melee"}) == total, label .. ": the attack")
		end
		local function check(expected, when)
			while r.thrown[1] do r.roll(11) table.insert(acted, "roll") end
			assert(table.concat(acted, " ") == expected, label .. ", " .. when .. ": " .. table.concat(acted, " "))
			acted = {}
		end
		local dodge = {sType="dodge", nTarget=9, nMod=0}
		ActionDefense.modRoll(r.actor, nil, dodge)
		ActionsManagerGURPS4e.commitRollUses(dodge)
		assert(dodge.nMod == 0, label .. ": the defense")
		attack(0)
		passTurn(r)
		assertActive(r.orc, label .. ": the skipped turn")
		attack(row.attack or 0)
		CombatManager.nextActor()
		check("", "the skipped turn")
		assert(DB.getValue(effect, "isactive") == 1, label .. ": still skipped")
		attack(label:find("ATK: -2", 1, true) and -2 or 0)
		passTurn(r)
		if row.passed then assertActive(r.troll, label .. ": the next turn") else CombatManager.nextActor() end
		check(row[2], "the next turn")
	end
end)

case("costs, gains and damage apply at the start or the end of the turn", function()
	for _,timing in ipairs({"start", "end"}) do
		local r = newRecovery()
		fill(r.orc, {["attributes.fatigue"]=5, fatigue=5})
		addEffect(r.orc, {sName="Drain; COST: 1 FP on " .. timing})
		local acted = {}
		local perform = EffectOngoingManager.performAction
		EffectOngoingManager.performAction = function(action) if action then table.insert(acted, action.sName) end end
		passTurn(r)
		assert(#acted == (timing == "start" and 1 or 0), timing .. ": " .. #acted .. " at the start")
		CombatManager.nextActor()
		EffectOngoingManager.performAction = perform
		assert(#acted == 1, timing .. ": " .. #acted .. " after the turn")
	end
end)
