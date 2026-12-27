-- Run the actual Main window scripts against controls named by ps_main.xml.
local function noop() end
local function identity(v) return v end
local pc = {
	path = "charsheet.id-1", ["traits.race"] = "Elf", ["pointtotals.totalpoints"] = 150,
	["attributes.perception"] = 13, ["attributes.will"] = 11, ["attributes.hps"] = -3,
	["attributes.hitpoints"] = 12, ["attributes.injury"] = 15, ["attributes.fps"] = 0, ["attributes.fatiguepoints"] = 0,
	["attributes.basicspeed"] = "6.25", ["combat.dodge"] = 9, ["attributes.move"] = "5/10",
	["combat.parry"] = 10, ["encumbrance.enc_1"] = 1, ["encumbrance.enc1_move"] = "5",
}
local other = {path = "charsheet.id-2", ["attributes.perception"] = 9}
local roster = {{link = pc.path}, {link = other.path}, {link = "charsheet.missing"}}
local nodes = {[pc.path] = pc, [other.path] = other}
local tracker = {path = "combattracker.list.id-1", dodgeeffects = 1, effdodge = 7}
nodes[tracker.path] = tracker
local linked = true
local function addSkill(actor, name, level)
	local list = actor["abilities.skilllist"] or {name = "skilllist"}
	actor["abilities.skilllist"] = list
	local path = actor.path .. ".abilities.skilllist." .. (#list+1)
	nodes[path] = {path = path, parent = list, name = name, level = level}
	table.insert(list, nodes[path])
end
addSkill(pc, "Stealth", "14")
addSkill(pc, "Will", "16")
addSkill(other, " stealth ", "12")
addSkill(other, "Climbing", "10")

local callbacks, rolls, messages = {}, {}, {}
local reveal = true
Session = {IsHost = true}
Input = {isControlPressed = function() return false end}
Interface = { getString = function(key) return partyStrings[key] or key end }
OptionsManager = {
	isOption = function(key, value) return key == "REVL" and value == "off" and not reveal end,
	registerCallback = noop, unregisterCallback = noop,
}
DB = {
	getValue = function(node, field, default)
		if field == "link" then return "charsheet", node.link end
		return node[field] or default
	end,
	findNode = function(path) return nodes[path] end,
	getChildList = function(node, field)
		if node == PartyManager.PS_LIST then return roster end
		return node[field] or {}
	end,
	getParent = function(node) return node.parent end,
	getName = function(node) return node.name end,
	getPath = function(node, field) return node.path .. (field and "." .. field or "") end,
	addHandler = function(path, event, fn)
		assert(fn and not callbacks[path .. event])
		callbacks[path .. event] = fn
	end,
	removeHandler = function(path, event, fn)
		assert(callbacks[path .. event] == fn)
		callbacks[path .. event] = nil
	end,
}
ActorManager = {
	getCreatureNode = identity,
	getCTNode = function(actor)
		if actor == pc and linked then return tracker end
	end,
	getRecordType = function() return "charsheet" end,
	isPC = function() return true end,
	getCreatureNodeName = DB.getPath,
	isEqual = rawequal,
	resolveActor = function(v) return type(v) == "table" and v or nodes[v] end,
}
CombatManager.isCTHidden = function() return false end
CombatManager.isTrackerCT = function() return false end
DiceRollManager.getActorDiceSkin = noop
DiceRollManager.resolveAction = noop
ActionInjury.isCombatant = function() return false end
Comm = {deliverChatMessage = function(m) table.insert(messages, m) end}
EffectVarManager.onInit()
ActorManagerGURPS4e.onInit()
ActionsManagerGURPS4e.onInit()
ActionAbility.onInit()
ActionDefense.onInit()
local effects = {PER = {{mod = 2}}, dodge = {{mod = -2}}}
local queries = 0
local previewOnly = true
EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, descriptors, _, options)
	if actor == pc then
		queries = queries + 1
		if previewOnly then assert(options and options.bIgnoreExpire) end
		return effects[tag == "DEF" and descriptors[2] or tag] or {}
	end
	return {}
end
ActionsManager.roll = function(actor, _, roll) table.insert(rolls, roll) end
ActionsManagerGURPS4e.createActionMessage = function(_, roll) return {text = "", secret = roll.bSecret} end

local function control()
	local c = {value = 0, items = {}}
	c.getValue = function() return c.value end
	c.setValue = function(v) c.value = v end
	c.setMax = function(v) c.max = v end
	c.setVisible = function(v) c.visible = v end
	c.setEnabled = function(v) c.enabled = v end
	c.setFrame = function(v) c.frame = v end
	c.setAnchoredHeight = function(h) c.height = h end
	c.setTooltipText = function(v) c.tip = v end
	c.setColor = function(v) c.color = v end
	c.setFont, c.setText, c.update = noop, noop, noop
	c.add = function(v) table.insert(c.items, v) end
	c.getValues = function() return c.items end
	c.setItems = function(items)
		c.items = {}
		for _,item in ipairs(items) do
			assert(item.sTooltip == item.sText and item.sText == item.sValue)
			table.insert(c.items, item.sValue)
		end
	end
	return c
end
local row, panel, manager = ps_mainitem, ps_main, PartyManagerGURPS4e
for _,w in ipairs({row, panel}) do
	w.self = w
	for _,name in ipairs(w.controls) do
		w[name] = control()
		w[name].getName = function() return name end
	end
end
local labels = {query = control()}
panel.skill.setValue("")
local content = {list = {getWindows = function() return {row} end}, sub_labels = {subwindow = labels}}
panel.sub_content = {subwindow = content}
row.getDatabaseNode = function() return roster[1] end
row.onInit()
panel.onInit()
assert(panel.secret.visible and not panel.forcedsecret.visible and not panel.visibility)
assert(row.details.value == "Elf · 150 pts")
assert(row.hp.value == "-3" and row.hpmax.value == "12" and row.hpbar.max == 12)
assert(row.fp.value == "0" and row.fpmax.value == "0")
assert(row.hp.color == ActorManagerGURPS4e.COLOR_HEALTH_SERIOUS)
assert(row.basicspeed.value == "6.25" and row.move.value == "5/10" and row.dodge.value == "9" and row.block.value == "-")
pc["attributes.basicspeed"] = "7.00"
callbacks[pc.path .. ".attributesonChildUpdate"]()
assert(row.basicspeed.value == "7.00" and row.move.value == "5/10")
print("PASS Main shows live Basic Speed separately from current Move")
pc["attributes.fatiguepoints"] = 12
for _,case in ipairs({
	{12, "HEALTHY", "NORMAL"}, {8, "GOOD", "NORMAL"}, {6, "GOOD", "NORMAL"}, {5, "FAIR", "NORMAL"},
	{4, "FAIR", "NORMAL"}, {3, "FAIR", "FATIGUED"}, {0, "SERIOUS", "SERIOUS"},
	{-12, "CRITICAL", "UNCONSCIOUS"},
}) do
	local n = case[1]
	pc["attributes.hps"], pc["attributes.fps"] = n, n
	pc["attributes.injury"], pc["attributes.fatigue"] = 12 - n, 12 - n
	callbacks[pc.path .. ".attributesonChildUpdate"]()
	assert(row.hp.value == tostring(n) and row.fp.value == tostring(n))
	assert(row.hp.color == ActorManagerGURPS4e["COLOR_HEALTH_" .. case[2]])
	assert(row.fp.color == ActorManagerGURPS4e["COLOR_FATIGUE_" .. case[3]])
	assert(not row.hpmax.color and not row.fpmax.color)
end
print("PASS Main HP and FP use combat tracker thresholds on current values only")
local function checkPartyRecovery()
	local refresh = callbacks[pc.path .. ".attributesonChildUpdate"]
	local function set(field, value)
		pc["attributes." .. field] = value
		refresh()
	end
	local function check(hp, fp, health, fatigue)
		assert(row.hp.value == tostring(hp) and row.fp.value == tostring(fp))
		assert(row.hp.color == ActorManagerGURPS4e["COLOR_HEALTH_" .. health])
		assert(row.fp.color == ActorManagerGURPS4e["COLOR_FATIGUE_" .. fatigue])
		assert(not row.hpmax.color and not row.fpmax.color)
	end
	-- Individual field notifications may arrive in either order.
	set("injury", 6)
	set("hps", 6)
	set("fps", 3)
	set("fatigue", 9)
	check(6, 3, "GOOD", "FATIGUED")
	set("hitpoints", 8)
	set("injury", 2)
	set("fatiguepoints", 9)
	set("fatigue", 6)
	check(6, 3, "GOOD", "NORMAL")
	set("fatigue", 9)
	set("fps", 0)
	check(6, 0, "GOOD", "SERIOUS")
	set("hps", 8)
	set("injury", 0)
	check(8, 0, "HEALTHY", "SERIOUS")
	set("fatigue", 0)
	set("fps", 9)
	check(8, 9, "HEALTHY", "NORMAL")
	set("hitpoints", 12)
	set("fatiguepoints", 12)
	set("hps", 12)
	set("fps", 12)
	print("PASS Party Sheet " .. (Session.IsHost and "GM" or "player") .. " HP and FP updates, maximum changes and recovery")
end
checkPartyRecovery()
assert(row.per.value == "13" and row.per.frame == "fielddark" and row.target.value == "15")
assert(table.concat(panel.skill.items, ",") == "Climbing,Stealth,Will")
assert(not roster[1].skill and not roster[1].target)
print("PASS Main roster, live values, negative pools, effective defenses and dynamic skills")

local green, red = ActorManagerGURPS4e.COLOR_HEALTH_HEALTHY, ActorManagerGURPS4e.COLOR_HEALTH_CRITICAL
local function hover(c, attr)
	local script = attr and score_ps_gurps or defense_ps_gurps
	script.window, script.self, script.attribute = row, c, {attr}
	script.onHover(true)
	return c.tip
end
assert(row.per.color == green and hover(row.per, "Per") == "PER: 15 after effects")
assert(row.dodge.value == "9" and row.dodge.color == red and hover(row.dodge) == "Dodge: 7 after effects")
assert(not row.block.color and not row.move.color and not row.basicspeed.color)
local before = queries
effects.parry = {{mod = 1}}
tracker.parryeffects, tracker.effparry = 1, 11
callbacks[tracker.path .. ".parryeffectsonAdd"]()
assert(queries == before and row.parry.color == green and row.parry.value == "10")
assert(hover(row.parry) == "Parry: 11 after effects")
effects.WILL = {{mod = -2}}
callbacks[tracker.path .. ".effectsonChildUpdate"]()
assert(row.will.value == "11" and row.will.color == red and hover(row.will, "Will") == "WILL: 9 after effects")
effects.WILL = {{bDisabled = true}}
callbacks[tracker.path .. ".effectsonChildUpdate"]()
assert(hover(row.will, "Will") == "WILL: Disabled by effects")
effects.WILL, effects.parry = nil, nil
tracker.parryeffects = 0
callbacks[tracker.path .. ".effectsonChildDeleted"]()
assert(row.will.value == "11" and not row.will.color and row.will.tip == "Will")
assert(row.parry.value == "10" and not row.parry.color and row.parry.tip == "10")
pc["combat.block"], tracker.blockeffects, tracker.effblock = 8, 1, 6
effects.block = {{mod = -2}}
callbacks[tracker.path .. ".effblockonUpdate"]()
assert(row.block.color == red and row.block.value == "8" and hover(row.block) == "Block: 6 after effects")
for tag,field in pairs({ST = "strength", DX = "dexterity", IQ = "intelligence", HT = "health"}) do
	pc["attributes." .. field] = 10
	effects[tag] = {{mod = 1}}
	callbacks[tracker.path .. ".effectsonChildUpdate"]()
	local c = row[tag:lower()]
	assert(c.color == green and c.value == "10" and hover(c, tag) == tag .. ": 11 after effects")
	effects[tag] = nil
	pc["attributes." .. field] = nil
	callbacks[tracker.path .. ".effectsonChildDeleted"]()
	assert(not c.color and c.tip == partyStrings["gurps_party_" .. tag:lower()])
end
print("PASS Main keeps base attributes and defences visible and previews adjusted scores without expiring effects")
for _,case in ipairs({{"3", red}, {"0", red}, {"7", green}, {"5", nil}}) do
	effects.MOVE = {{mod = tonumber(case[1]) - 5}}
	pc["attributes.move"] = EffectQueryManagerGURPS4e.getEffectMove(pc, pc["encumbrance.enc1_move"])
	callbacks[pc.path .. ".attributesonChildUpdate"]()
	assert(row.move.value == "5" and row.move.color == case[2] and not row.basicspeed.color)
	assert(row.move.tip == (case[2] and "Move: " .. case[1] .. " after effects" or case[1]))
end
pc["encumbrance.enc1_move"] = "6/12"
callbacks[pc.path .. ".encumbranceonChildUpdate"]()
assert(row.move.value == "6/12" and row.move.color == red and row.move.tip == "Move: 5 after effects")
for i = 0, 4 do pc["encumbrance.enc_" .. i] = 1 end
callbacks[pc.path .. ".encumbranceonChildUpdate"]()
assert(row.move.value == "0" and row.move.color == green and row.move.tip == "Move: 5 after effects")
for i = 0, 4 do pc["encumbrance.enc_" .. i] = nil end
callbacks[pc.path .. ".encumbranceonChildUpdate"]()
assert(row.move.value == "5" and not row.move.color and row.move.tip == "5")
pc["encumbrance.enc_1"] = 1
callbacks[pc.path .. ".encumbranceonChildUpdate"]()
assert(pc["attributes.move"] == "5" and row.move.value == "6/12")
print("PASS Main keeps encumbered Move visible and shows adjusted Move in the tooltip")
linked = false
callbacks[CombatManager.CT_LIST .. "onChildDeleted"]()
assert(not callbacks[tracker.path .. ".effectsonChildUpdate"])
assert(row.per.value == "13" and row.per.color == green and row.target.value == "15")
print("PASS Main previews Global Effects on members outside the tracker")
local trackerEffects = effects.PER
effects.PER = nil
callbacks[CombatManager.CT_EFFECT_PARENT .. "onChildDeleted"]()
assert(not row.per.color and row.per.value == "13" and row.per.tip == "Perception" and row.target.value == "13")
assert(not row.move.color and row.move.tip == "5" and not row.dodge.color and row.dodge.value == "9")
linked, effects.PER = true, trackerEffects
callbacks[CombatManager.CT_LIST .. ".*.linkonUpdate"]()
assert(row.per.value == "13" and row.per.color == green and row.dodge.color == red and row.target.value == "15")
assert(row.move.value == "6/12" and row.move.color == red and row.move.tip == "Move: 5 after effects")
assert(not callbacks[CombatManager.CT_LIST .. ".*.effectsonChildUpdate"])
print("PASS Main compares Move with encumbered Move and refreshes only the linked tracker row")
effects.WILL = {{mod = -2}}
callbacks[CombatManager.CT_EFFECT_PARENT .. "onChildUpdate"]()
assert(row.will.color == red)
effects.WILL = nil
callbacks[CombatManager.CT_EFFECT_PARENT .. "onChildDeleted"]()
assert(not row.will.color)
print("PASS Main refreshes when a Global Effect changes")
previewOnly = false
ModifierStack.setFreeAdjustment(3)
panel.attributemod.setValue(-2)
panel.selectGroup(false)
assert(row.target.value == "16" and labels.query.value == "Per +1" and ModifierStack.getSum() == 3)
assert(row.per.value == "13" and hover(row.per, "Per") == "PER: 15 after effects")
local sum = ModifierStack.getSum
ModifierStack.getSum = function() error("typing was interrupted") end
ModifierStackManagerGURPS4e.setEditing(true)
callbacks[CombatManager.CT_EFFECT_PARENT .. "onChildUpdate"]()
ModifierStackManagerGURPS4e.setEditing(false)
ModifierStack.getSum = sum
print("PASS party updates leave the Modifier box alone while the GM is typing in it")
panel.secret.setValue(1)
panel.rollGroup(false)
assert(#rolls == 2 and rolls[1].nMod == 3 and rolls[2].nMod == 1 and rolls[1].bSecret)
assert(ModifierStack.getSum() == 0)
rolls[1].nTotal = 13 + rolls[1].nMod
ActionAbility.onRoll(pc, nil, rolls[1])
assert(messages[1].secret and row.target.value == "PER (16)" and row.result.visible)
assert(row.target.height == 20 and row.result.value == "[ Success! ] by 3")
assert(row.result.value:find(messages[1].text:match("[^\n]+$"), 1, true))
do
	local sibling = {getMemberPath = function() return other.path end, setPreview = noop,
		expectResult = noop, showResult = noop}
	local list = content.list
	list.getWindows = function() return {row, sibling} end
	panel.rollMember(sibling)
	assert(row.target.value == "PER (16)" and row.result.visible)
	panel.rollGroup(false)
	local pending = rolls[#rolls - 1]
	panel.rollMember(sibling, "Per")
	pending.nTotal = 9 + pending.nMod
	ActionAbility.onRoll(pc, nil, pending)
	assert(row.target.value == "PER (13)" and row.result.visible)
	panel.rollMember(row)
	assert(row.target.value == "13" and not row.result.visible)
	list.getWindows = function() return {row} end
	print("PASS individual rerolls preserve completed results and pending checks for other members")
end
panel.onStackChanged()
assert(row.target.value == "13" and row.target.height == 41 and not row.result.visible)
for _,case in ipairs({{12, 16, "[ Failure! ] by 4"}, {13, 17, "[ Critical Failure! ] by 4"}}) do
	panel.attributemod.setValue(case[1] - 15)
	panel.rollGroup(false)
	local failed = rolls[#rolls - 1]
	failed.nTotal = case[2] + failed.nMod
	ActionAbility.onRoll(pc, nil, failed)
	assert(row.target.value == "PER (" .. case[1] .. ")" and row.result.value == case[3])
	assert(row.result.value:find(messages[#messages].text:match("[^\n]+$"), 1, true))
end
print("PASS Main results show the resolved target and chat margins for success, failure and critical failure")
pc["attributes.intelligence"] = 12
panel.selectAttribute("IQ")
panel.attributemod.setValue(0)
panel.rollGroup(false)
local iq = rolls[#rolls]
iq.nTotal = 9
ActionAbility.onRoll(pc, nil, iq)
assert(row.target.value == "IQ (12)" and row.result.value == "[ Success! ] by 3")
addSkill(pc, "Fast Draw (Sword)", "13")
row.onSkillsChanged()
panel.skill.setValue("Fast Draw (Sword)")
panel.rollGroup(true)
local draw = rolls[#rolls]
draw.nTotal = 14
ActionAbility.onRoll(pc, nil, draw)
assert(row.target.value == "Fast Draw (Sword) (13)" and row.result.value == "[ Failure! ] by 1")
assert(row.result.tip == row.target.value .. "\r" .. row.result.value and row.target.tip == row.result.tip)
table.remove(pc["abilities.skilllist"])
row.onSkillsChanged()
panel.attributemod.setValue(-2)
print("PASS Main group results match the attribute and specialised skill chat examples")
rolls = {}
panel.secret.setValue(0)
panel.rollMember(row, "Per")
assert(#rolls == 1 and rolls[1].nMod == 0 and not rolls[1].bSecret)
panel.skill.setValue("Will")
panel.skillmod.setValue(1)
panel.selectGroup(true)
assert(row.target.value == "17" and not row.per.frame)
rolls[1].nTotal = 9
ActionAbility.onRoll(pc, nil, rolls[1])
assert(row.target.value == "17" and not row.result.visible, "late result replaced a new selection")
reveal = false
panel.updateVisibility()
panel.rollMember(row)
assert(#rolls == 2 and rolls[2].bSecret and rolls[2].sKind == "SKILL" and rolls[2].nMod == 1)
assert(not panel.secret.visible and panel.forcedsecret.visible)
reveal = true
panel.updateVisibility()
assert(panel.secret.visible and not panel.forcedsecret.visible and panel.secret.getValue() == 0)
print("PASS preview/roll parity, local and shared modifiers, visibility, individual rolls and late results")

panel.skill.setValue("Climbing")
panel.selectGroup(true)
assert(row.target.value == "-")
addSkill(pc, "Climbing", "11")
local getSkillNames = manager.getSkillNames
manager.getSkillNames = function() error("a level change searched every skill of the party") end
callbacks[pc.path .. ".abilities.skilllistonChildUpdate"]()
manager.getSkillNames = getSkillNames
assert(row.target.value == "12")
addSkill(pc, "Climbing", "13")
callbacks[pc.path .. ".abilities.skilllist.*.nameonAdd"]()
assert(row.target.value == "?")
panel.rollMember(row)
assert(#rolls == 2)
pc["abilities.skilllist"][3], pc["abilities.skilllist"][4] = nil, nil
other["abilities.skilllist"][2] = nil
row.onSkillsChanged()
assert(panel.skill.value == "" and not panel.skillroll.enabled)
panel.rollGroup(true)
assert(#rolls == 2, "deleting a selected skill must not roll a different skill")
row.getDatabaseNode = function() return roster[3] end
row.bindMember()
panel.rollMember(row)
assert(row.hp.value == "-" and row.target.value == "-" and #rolls == 2)
assert(row.per.value == "-" and not row.per.color and row.dodge.value == "-" and not row.dodge.color)
assert(row.move.value == "-" and not row.move.color and row.move.tip == "-")
assert(not row.hp.color and not row.fp.color and not row.hpdivider.visible and not row.fpdivider.visible)
panel.onClose()
row.onClose()
assert(not next(callbacks) and not manager.getMainRolls())
Session.IsHost = false
manager.rollParty("Per", false)
assert(#rolls == 2 and #manager.getSkillNames() == 0)
row.getDatabaseNode = function() return roster[1] end
row.onInit()
checkPartyRecovery()
assert(row.details.value == "Elf" and row.per.value == "13" and row.per.color == green and hover(row.per, "Per") == "PER: 15 after effects")
assert(row.dodge.value == "9" and hover(row.dodge) == "Dodge: 7 after effects")
assert(row.move.value == "6/12" and row.move.tip == "Move: 5 after effects")
assert(not callbacks[pc.path .. ".abilities.skilllistonChildUpdate"] and not roster[1].per)
row.onClose()
assert(not next(callbacks))
print("PASS missing/duplicate skills, broken links, callback cleanup and client guards")
