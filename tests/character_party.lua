-- Exercise the native party roster and power action registry with in-memory records.
local function noop() end
local function identity(v) return v end
Session = { IsHost = false }
Input = { isControlPressed = function() return false end }
Interface = { getString = function(key) return actionStrings[key] or key end }
Interface.findWindow = noop
OptionsManager = { isOption = function() return false end }
CombatManager.isCTHidden = function() return false end
CombatManager.isTrackerCT = function() return false end
DiceRollManager.resolveAction = noop
DiceRollManager.getActorDiceSkin = noop
local handlers, messages = {}, {}
OOBManager = { registerOOBMsgHandler = function(key, fn) handlers[key] = fn end }
Comm = { deliverOOBMessage = function(msg) table.insert(messages, msg) end }
local nodes, roster = {}, {}
local function record(path, data)
	data.path = path
	nodes[path] = data
	return data
end
DB = {
	getValue = function(node, field, default)
		if field == "link" then return "charsheet", node.link end
		return node[field] or default
	end,
	setValue = function(node, field, _, value) node[field] = value end,
	getParent = function(node) return node.parent end,
	getName = function(node) return node.path:match("[^.]+$") end,
	getPath = function(node, field) return field and (node.path .. "." .. field) or node.path end,
	findNode = function(path) return nodes[path] end,
	getChildList = function(node, field)
		if node == PartyManager.PS_LIST then return roster end
		return {unpack(node[field] or {})}
	end,
	getChild = function(node, key)
		if key ~= "..." then return nodes[DB.getPath(node, key)] end
		return node.parent.parent
	end,
	createNode = function(path) return nodes[path] or record(path, {}) end,
	createChild = function(node, key)
		key = key or tostring(#node + 1)
		local path = node.path .. "." .. key
		if not nodes[path] then
			table.insert(node, record(path, { parent = node }))
		end
		return nodes[path]
	end,
	isReadOnly = function(node) return node.locked end,
}
ActorManager = {
	isPC = function(v) return v.pc end,
	resolveActor = function(v)
		local node = nodes[v] or v
		if type(node) == "table" and node.pc then return node end
	end,
	getCreatureNode = identity,
	getCreatureNodeName = DB.getPath, getCTNodeName = function() return "" end, getOwner = function() return "Pat" end,
	getCTNode = identity,
	isEqual = rawequal,
	resolveDisplayName = DB.getName,
}
local a = record("charsheet.id-1", { pc = true, ["attributes.perception"] = 13 })
local b = record("charsheet.id-2", { pc = true, ["attributes.perception"] = 9 })
roster = { {link = a.path}, {link = b.path}, {link = "charsheet.missing"} }
local ps, aa = PartyManagerGURPS4e, AbilityActionManager
ps.rollParty("Per", true)
EffectQueryManager.onInit()
EffectVarManager.type = function(n) return type(n) == "table" and "databasenode" or type(n) end
EffectVarManager.onInit()
Session.IsHost = true
EffectManagerGURPS4e.onInit()

aa.onInit()
ActionAbility.onInit()
ActionPool.onInit()
local function ability(pc, list, name, level)
	local path = "abilities." .. list
	local parent = DB.createChild(pc, path)
	pc[path] = parent
	local node = DB.createChild(parent)
	node.name, node.level = name, level
	return node
end
local skill = ability(a, "skilllist", "Stealth", 14)
local spell = ability(a, "spelllist", "Restore", 12)
assert(aa.getCheck(spell).sKind == "SPELL")
assert(aa.getCheck(ability(a, "otherlist", "Other", 10)).sKind == "OTHER")
assert(aa.getCheck(ability(a, "powerlist", "Light", 11)).sKind == "POWER")
assert(not aa.addAction(spell, "unknown"))
spell.locked = true
assert(not aa.addAction(spell, "gain"))
spell.locked = false
local heal = aa.addAction(spell, "gain")
local effect = aa.addAction(spell, "effect")
local damage = aa.addAction(spell, "damage")
assert(not spell.actionready and heal ~= effect and heal ~= damage)
heal.expression, effect.expression, effect.duration, damage.expression = " 1d+1 FP ", "Focus; IQ: 1", 3, "2d burn"
local power = PowerActionManagerCore
assert(power.getActionButtonIcons(heal) == "button_action_heal")
assert(power.getActionText(heal) == "1d+1 FP")
local dispatched = {}
local multi = ActionsManager.performMultiAction
ActionsManager.performMultiAction = function(drag, actor, kind, rolls)
	assert(actor == a and drag == "drag" and rolls[1].sType == kind)
	dispatched[kind] = rolls[1]
end
local actionButton, isButton = RollableManager.getKind({rollable_button_abilityaction = true})
assert(isButton)
for _,node in ipairs({heal, effect, damage}) do
	actionButton.roll("drag", nil, node, a)
end
local skillButton = RollableManager.getKind({rollable_button_skill = true})
skillButton.roll("drag", nil, skill, a)
assert(dispatched.ability.sKind == "SKILL" and dispatched.ability.sAbilityNode == skill.path)
ActionsManager.performMultiAction = multi
assert(dispatched.gain.sWeapon == "Restore" and dispatched.gain.sPools == "FP")
assert(dispatched.effect.nMod == 3 and dispatched.effect.sDesc:find("Focus", 1, true))
assert(#dispatched.damage.aDice == 2 and dispatched.damage.sDamageType == "burn")
print("PASS reusable checks, healing, damage and timed effects through CoreRPG")

local flat = ActionPool.getRoll("gain", "Restore", "", "3 hp")
assert(flat.sType == "gain" and flat.sPools == "hp" and flat.nMod == 3)
assert(not ActionPool.getRoll("gain", "Restore", "", "nonsense"))
assert(dispatched.gain.sPools == "FP" and dispatched.gain.nMod == 1)
assert(power.getActionTooltip(heal))
local roll = dispatched.gain
roll.nTotal, roll.bSecret = 4, true
assert(ActionPool.getTotal(roll) == 4)
Utility = { getDiceTotal = function() return 6 end }
ActionsManager.createActionMessage = function(_, r) return {text = r.sDesc, secret = r.bSecret} end
Comm.deliverChatMessage = function(message)
	assert(message.secret and message.diemodifier == -2)
end
local resolveGain = ActionsManager.getResultHandler("gain")
resolveGain(a, nil, roll)
assert(#messages == 0)
Session.IsHost, Session.UserName = false, "Pat"
resolveGain(a, b, roll)
local msg = messages[1]
assert(msg.nTotal == "4" and msg.sSourceNode == a.path and msg.sTargetNode == b.path and msg.sPrivateResult == "1")
local apply = handlers[msg.type]
local applied, dead = 0, false
ActionInjury.isDead = function() return dead end
ActionInjury.deliverMessage = function(_, _, secret) assert(secret) end
InjuryManager.getCurrentInjury = function() return 2 end
InjuryManager.getPoolLevels = function() return 8, 10, true end
InjuryManager.applyInjury = function(_, actor, pool, delta, label, _, secret, healer)
	assert(healer == a and actor == b and pool == "FP" and delta == -2 and label == "Restore" and secret)
	applied = applied + 1
end
Session.IsHost = false
apply(msg)
Session.IsHost = true
assert(applied == 0)
apply(msg)
apply(msg)
assert(applied == 1, "a replayed gain healed twice")
msg.sRequestID = RequestManager.nextId()
dead = true
apply(msg)
dead = false
msg.sRequestID = RequestManager.nextId()
msg.sPools = "other"
apply(msg)
msg.sRequestID = RequestManager.nextId()
msg.sPools, msg.nTotal = "FP", "-1"
apply(msg)
assert(applied == 1)
OptionsManager.isOption = function(key, value) return key == "REVL" and value == "off" end
local applyPool = ActionPool.apply
local private
ActionPool.apply = function(_, _, _, _, _, _, value) private = value end
ActionPool.notifyApply(a, b, flat, 3)
ActionPool.apply = applyPool
assert(private, "GM-only roll disclosed the applied amount")
OptionsManager.isOption = function() return false end
print("PASS healing previews, recipient modifiers, caps, privacy and host validation")

local checks = {}
ActionsManagerGURPS4e.onInit()
ActionInjury.isCombatant = function() return false end
ActionsManager.roll = function(actor, _, r)
	assert(not r.bPreview)
	table.insert(checks, r)
end
EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag)
	if actor == a and tag == "PER" then return { {mod = 2} } end
	return {}
end
assert(ps.getPreview(a, " Perception ") == "15")
assert(ps.getPreview(b, "Per") == "9")
assert(ps.getRoll(a, " stealth ").sAbilityNode == skill.path)
assert(not ps.getRoll(b, "stealth") and not ps.getRoll(a, "stea"))
ModifierStack.setFreeAdjustment(3)
do
	local getRoll = ps.getRoll
	ps.getRoll = function() error("party lookup failed") end
	local ok, err = pcall(ps.rollParty, "per", true)
	ps.getRoll = getRoll
	assert(not ok and err:find("party lookup failed"))
	assert(not ModifierManager.isLocked() and ModifierStack.getSum() == 3)
end
ps.rollParty("per", true)
assert(#checks == 2 and checks[1].bSecret and checks[2].bSecret)
assert(checks[1].nMod == 5 and checks[2].nMod == 3)
assert(not ModifierManager.isLocked() and ModifierStack.getSum() == 0)
DB.createChild(skill, "combataction").rollrange = "yard"
assert(aa.getOpeningCheck(skill).sGurpsRange == "yard")
ps.rollParty("STEALTH", false)
nodes[skill.path .. ".combataction"] = nil
table.remove(skill)
assert(not checks[3].sGurpsRange, "a party check took the range setting of the skill")
assert(#checks == 3 and not checks[3].bSecret and checks[3].sAbilityNode == skill.path)
ability(a, "skilllist", "Stealth", 12)
assert(ps.getPreview(a, "Stealth") == "gurps_party_ambiguous")
ModifierStack.setFreeAdjustment(2)
ps.rollParty("Stealth", false)
assert(#checks == 3 and ModifierStack.getSum() == 2 and not ModifierManager.isLocked())
EffectQueryManagerGURPS4e.getEffectComps = function() return { {bDisabled = true} } end
local skipped = 0
DisabledRollManager.outputNotice = function(_, _, _, secret)
	assert(secret)
	skipped = skipped + 1
end
assert(ps.getPreview(a, "Per") == "roll_tooltip_disabled")
ps.rollParty("Per", true)
assert(skipped == 2 and #checks == 3 and ModifierStack.getSum() == 2)
print("PASS party checks, actor effects, shared modifiers, missing and ambiguous skills")

-- One party member waits for consciousness while the second rolls immediately.
EffectQueryManagerGURPS4e.getEffectComps = function() return {} end
local cm = ConsciousnessManager
local waitID
ActionInjury.isCombatant = function(actor) return actor == a end
ActionInjury.isInScope = function() return true end
ActionInjury.getRollMode = function() return ActionInjury.MODE_MANUAL end
cm.getActiveEffect = function() return {} end
cm.applyAction = function(_, _, id) waitID = id end
ps.rollParty("Per", false)
assert(waitID and #checks == 4 and checks[4].nMod == 2)
ModifierStack.setFreeAdjustment(5)
cm.resumeAction(waitID, true)
assert(#checks == 5 and checks[5].nMod == 2, "held party check lost its original modifier")
assert(ModifierStack.getSum() == 5, "held party check spent a later modifier")
print("PASS deferred party member keeps the shared modifier")

TargetingManager = {getFullTargets = function() return {} end}
local locked = false
local topClass = "charsheet"
WindowManager = {
	getTopWindow = function() return topClass and {getClass = function() return topClass end} end,
	getWindowReadOnlyState = function() return locked end,
	getReadOnlyState = function() return locked end,
}
local function control()
	local c = { value = 0, setAnchor = noop, setFocus = noop }
	c.setVisible = function(visible) c.visible = visible end
	c.isVisible = function() return c.visible end
	c.setReadOnly = function(ro) c.readonly = ro end
	c.setTooltipText = function(text) c.tooltip = text end
	c.setIcons = function(icon) c.icon = icon end
	c.setValue = function(value) c.value = value end
	c.getValue = function() return c.value end
	return c
end
local row, editor, child = combat_action, combat_action_editor, ability_action
row.self, editor.self, child.self = row, editor, child
local function controls(w, names)
	for name in names:gmatch("%w[%w_]*") do w[name] = control() end
end
local section, draft, fields = combat_action_list, combat_action_add, combat_action_fields
controls(section, "list_iadd idelete_header list")
section.section_toggle = combat_toggle
combat_toggle.window, combat_toggle.getValue = section, function() return 0 end
controls(row, "name isteps run icons idelete")
controls(editor, "toolbar list_iadd list label_steps frame")
controls(child, "execute kind name idelete movesteps moveup movedown details")
controls(fields, "when_label condition expression_label expression duration recipient_label")
fields.expression.setAnchor = function(edge, _, _, _, offset)
	fields.expression[edge] = offset
end
controls(draft, "kind stepname expression_label expression duration hint condition when_label add")
controls(draft, "contestcustom poolchoice poolchoice_label")
draft.poolchoice.setItems = function(items) draft.poolchoice.items = items end
draft.poolchoice.refreshDisplay = noop
draft.contestcustom.setValue("")
draft.add.setEnabled = function(b) draft.add.enabled = b end
fields.rollkind, fields.rollchoice = saved_picker, saved_choice
draft.rollkind, draft.rollchoice = draft_picker, draft_choice
fields.contestkind, fields.contestchoice = saved_contestkind, saved_contestchoice
draft.contestkind, draft.contestchoice = draft_contestkind, draft_contestchoice
for _,w in ipairs({ fields, draft }) do
	controls(w, "unit expiration initsource builder seqtarget duration_label")
	controls(w, "contestmode contestmode_label contestmod contestmod_label contestcapenabled contestcap contestcap_label")
	controls(w, "rollkind_label rollmod_label rollmod rolltarget_label rolltarget")
	controls(w, "rollcap_label rollcapenabled rollcap rollrange_label rollrange rollshared rollshared_label")
	w.rollrange.setValue("")
	for _,c in ipairs({w.rollkind, w.rollchoice, w.contestkind, w.contestchoice}) do
		c.self, c.window, c.super = c, w, {onClose=noop}
		c.refreshDisplay = function()
			local item = c.getItemDataByValue(c.getValue())
			c.shown = item and item.sText or ""
		end
		c.setVisible = function(b) c.visible = b end
		c.setReadOnly = function(b) c.readonly = b end
		c.setTooltipText = function(v) c.tooltip = v end
	end
	w.contestchoice.isListControlActive = function() return false end
	w.contestchoice.super.activate = function() return true end
	for _,k in ipairs({"unit", "expiration", "initsource"}) do w[k].setValue("") end
end
draft.condition.setValue("")
section.self, draft.self, fields.self = section, draft, fields
local created = 0
section.list.createWindow = function()
	created = created + 1
	return row
end
WindowManager.callSafeControlsSetLockMode = function(w, keys, ro)
	for _,k in ipairs(keys) do w[k].setReadOnly(ro) end
end
section.onInit()
section.addAction()
assert(section.list_iadd.visible and not section.list.readonly and row.isteps.getValue() == 1 and created == 1)
local group = DB.createChild(DB.createChild(a, "combat.actionlist"))
a["combat.actionlist"] = group.parent
group.name = "First aid"
local source, current = group, nil
row.getDatabaseNode = function() return source end
editor.getDatabaseNode = row.getDatabaseNode
draft.getDatabaseNode = row.getDatabaseNode
child.getDatabaseNode = function() return current end
fields.getDatabaseNode = child.getDatabaseNode
child.name.setEmptyText = noop
local stepEvents, rollEvents = {}, {}
DB.addHandler = function(path, event, fn)
	if type(path) == "table" then path = path.path end
	if path ~= group.path .. ".gurpsactions" then
		rollEvents[path .. event .. tostring(fn)] = fn
		return
	end
	stepEvents[event] = fn
end
DB.removeHandler = function(path, event, fn)
	if type(path) == "table" then path = path.path end
	if path ~= group.path .. ".gurpsactions" then
		local key = path .. event .. tostring(fn)
		assert(rollEvents[key] == fn)
		rollEvents[key] = nil
		return
	end
	assert(path == group.path .. ".gurpsactions" and stepEvents[event] == fn)
	stepEvents[event] = nil
end
row.icons.setAnchor = function(edge, sibling, anchor, relation, offset)
	assert(edge == "left" and anchor == "right" and relation == "absolute" and (offset == 4 or offset == 10))
	row.icons.after = sibling
end
row.run.setAnchor = function(edge, sibling)
	if edge == "left" then row.run.after = sibling end
end
row.onInit()
assert(row.run.visible == false and row.icons.after == "isteps")
do
	local check = {path="id-1", type="roll", rolllist="attribute", rollref="HT", expression="HT"}
	local heal = {path="id-2", type="gain", expression="1 HP", condition="manual"}
	local effect = {path="id-3", type="effect", expression="Focus", condition="failure"}
	local function expectRun(visible, steps, event)
		group.gurpsactions = steps
		stepEvents[event or "onChildUpdate"]()
		assert(row.run.visible == visible and row.icons.after == (visible and "run" or "isteps"))
	end
	expectRun(false, {check})
	expectRun(false, {check, heal})
	expectRun(true, {effect, check, heal}, "onChildAdded")
	expectRun(false, {heal, effect}, "onChildDeleted")
	for _,left in ipairs({"", "success", "failure", "manual"}) do
		for _,right in ipairs({"", "success", "failure", "manual"}) do
			heal.condition, effect.condition = left, right
			expectRun(left ~= "manual" and right ~= "manual", {heal, effect})
		end
	end
	check.condition = "manual"
	heal.condition = ""
	expectRun(false, {check, heal})
	effect.condition = "success"
	expectRun(true, {heal, effect})
	effect.expression = " "
	expectRun(false, {heal, effect})
	effect.expression = "Focus"
	expectRun(true, {heal, effect})
	row.isteps.setValue(1)
	row.onLockModeChanged(true)
	assert(row.run.visible and row.run.after == "isteps" and row.icons.after == "run")
	assert(row.isteps.getValue() == 1)
	row.onLockModeChanged(false)
	assert(row.isteps.getValue() == 1)
	expectRun(false, {heal}, "onChildDeleted")
	expectRun(false, nil, "onChildDeleted")
	row.onClose()
	assert(not next(stepEvents))
	print("PASS Run follows the details arrow only for sequences with two eligible steps")
end
editor.onInit()
assert(not row.name.readonly and row.idelete.visible)
assert(editor.list_iadd.visible)
local opens, closes = 0, 0
Interface.openWindow = function(class, node)
	assert(class == "gurps_action_add" and node == group)
	opens = opens + 1
end
draft.close = function() closes = closes + 1 end
draft.expression.setAnchor = function(edge, _, _, _, offset)
	assert(edge == "right")
	draft.expression.right = offset
end
editor.addStep()
assert(opens == 1 and not nodes[group.path .. ".gurpsactions"])
draft.kind.setValue("")
draft.onInit()
assert(not draft.condition.visible)
assert(draft.rollcap.getValue() == 16 and draft.rollcapenabled.getValue() == 0)
for _,kind in ipairs({"cost", "gain", "damage", "effect", ""}) do
	draft.kind.setValue(kind)
	draft.updateType()
	assert(draft.rollkind.visible == (kind == "") and draft.duration.visible == (kind == "effect"))
	assert(draft.seqtarget.visible == (kind ~= ""))
	assert(draft.rollmod.visible == draft.rollkind.visible and draft.expression.visible == not draft.rollkind.visible)
	assert(draft.rollcap.visible == draft.rollkind.visible and draft.rollcapenabled.visible == draft.rollkind.visible)
	assert(draft.rollcap_label.visible == draft.rollkind.visible)
	assert(draft.poolchoice.visible == (kind == "cost" or kind == "gain") and draft.poolchoice_label.visible == draft.poolchoice.visible)
	assert(draft.unit.visible == draft.duration.visible and draft.builder.visible == draft.duration.visible)
	assert(draft.duration_label.visible == draft.duration.visible)
	assert(draft.expression.right == (draft.duration.visible and -84 or -54))
	assert(draft.condition.visible == (kind ~= "") and draft.when_label.visible == draft.condition.visible)
end
do
	local chat, message = ChatManager, nil
	ChatManager = {SystemMessage = function(text) message = text end}
	group.parent.parent["traits.resourcelist"] = {{name="Big Stone"}, {name=" "}}
	draft.loadPools()
	local names = {}
	for _,item in ipairs(draft.poolchoice.items) do table.insert(names, item.sValue) end
	assert(table.concat(names, "|") == 'hp|fp|cp|"Big Stone"', table.concat(names, "|"))
	draft.kind.setValue("cost")
	draft.expression.setValue("1d+1")
	for _,pool in ipairs({'"Big Stone"', "fp", "", "hp"}) do
		draft.poolchoice.setValue(pool)
		draft.addPool()
		assert(draft.poolchoice.getValue() == "")
	end
	assert(draft.expression.getValue() == '1d+1 "Big Stone" then fp then hp', draft.expression.getValue())
	draft.expression.setValue("")
	draft.poolchoice.setValue("fp")
	draft.addPool()
	assert(draft.expression.getValue() == "1 fp")
	draft.stepname.setValue("")
	for text, expected in pairs({
		["3"]="", ["fp"]="", ["3 mana"]="", ["3 fp hp"]="", ["-3 fp"]="", ['3 "Big Stone']="",
		["3 fp on start"]="timing", ["3 fp IF Prone"]="condition", ["[MOS] fp"]="brackets",
	}) do
		message = nil
		draft.expression.setValue(text)
		draft.save()
		assert(message and closes == 0 and not nodes[group.path .. ".gurpsactions"], text)
		assert(message:find(expected, 1, true), message)
	end
	draft.kind.setValue("")
	draft.updateType()
	group.parent.parent["traits.resourcelist"], ChatManager = nil, chat
	print("PASS Cost and Gain steps offer pools in priority order and refuse text they cannot use")
end
draft.stepname.setValue("Check")
draft.expression.setValue("")
draft.save()
assert(closes == 0 and not nodes[group.path .. ".gurpsactions"])
assert(not draft.rollchoice.visible and not draft.add.enabled)
assert(table.concat(draft.rollkind.getValuesData(), "|") == "|attribute|skilllist|spelllist|powerlist|otherlist")
draft.rollkind.setValue("attribute")
assert(draft.rollchoice.visible and not draft.add.enabled)
draft.rollchoice.setValue("PER")
assert(draft.rolltarget.value == "13" and draft.add.enabled)
draft.rollmod.setValue(-2)
draft.rollkind.onModifierChanged()
assert(draft.rolltarget.value == "11" and not group.rollmod)
draft.rollkind.setValue("skilllist")
assert(draft.rollchoice.getValue() == "" and draft.rolltarget.value == "-" and not draft.add.enabled)
draft.rollchoice.setValue(DB.getName(skill))
assert(draft.rolltarget.value == "12" and draft.rollchoice.tooltip == "Stealth (14)")
draft.rollkind.setValue("spelllist")
draft.rollchoice.setValue(DB.getName(spell))
assert(draft.rolltarget.value == "10" and not group.rollref)
button_action_rollcap.window, number_action_rollcap.window = draft, draft
draft.rollcapenabled.setValue(1)
button_action_rollcap.onValueChanged()
draft_range.window = draft
for mode,visible in pairs({table = true, [""] = false}) do
	draft.rollrange.setValue(mode)
	draft_range.onValueChanged()
	assert(draft.rollshared.visible == visible and draft.rollshared_label.visible == visible, "the form can't hold a Contest yet")
end
draft.rollrange.setValue("yard")
draft_range.onValueChanged()
for kind,visible in pairs({gain = false, contest = false, [""] = true}) do
	draft.kind.setValue(kind)
	draft.updateType()
	assert(draft.rollshared.visible == visible and draft.rollshared_label.visible == visible, kind)
end
draft.kind.setValue("")
draft.updateType()
draft.rollshared.setValue(1)
draft.rollcap.setValue(9)
number_action_rollcap.onValueChanged()
assert(draft.rolltarget.value == "9" and not group.rollcap and not group.rollcapenabled)
draft.save()
draft.rollkind.onClose()
local list = nodes[group.path .. ".gurpsactions"]
group.gurpsactions = list
current = list[1]
assert(closes == 1 and current.name == "Check" and current.expression == "Restore")
assert(current.type == "roll" and not group.actionready)
fields.updateDisplay()
child.updateMode()
assert(fields.rollkind.visible and not fields.condition.visible and not fields.seqtarget.visible and child.execute.icon == "button_roll")
assert(not fields.recipient_label.visible and not fields.expression.visible)
assert(current.rolllist == "spelllist" and current.rollref == DB.getName(spell) and current.rollmod == -2)
assert(fields.rolltarget.value == "9" and fields.rollmod.value == -2 and fields.rollchoice.getValue() == current.rollref)
assert(current.rollcapenabled == 1 and current.rollcap == 9 and not current.contestcapenabled)
assert(current.rollrange == "yard" and fields.rollrange.visible and fields.rollrange_label.visible)
assert(power.getActionTooltip(current):find("Range: -1/Yard\rOne roll for all targets", 1, true))
do
	-- The checkbox shows only while it can do something, and keeps its value
	assert(current.rollshared == 1 and fields.rollshared.visible and fields.rollshared_label.visible)
	local add, changed = DB.addHandler, nil
	DB.addHandler = function(path, event, fn)
		if path == list and event == "onChildUpdate" then changed = fn end
	end
	fields.onInit()
	DB.addHandler = add
	local function check(visible)
		changed()
		assert(fields.rollshared.visible == visible and fields.rollshared_label.visible == visible and current.rollshared == 1)
		assert((power.getActionTooltip(current):find("One roll for all targets", 1, true) ~= nil) == visible)
	end
	current.rollrange = ""
	check(false)
	assert(not power.getActionTooltip(current):find("Range", 1, true))
	local contest = {type="contest", contestkind="attribute", expression="HT", steporder=9}
	table.insert(list, contest)
	check(true)
	table.remove(list)
	check(false)
	current.rollrange = "yard"
	check(true)
	current.condition = "manual"
	check(false)
	current.condition, current.type = nil, "gain"
	changed()
	assert(not fields.rollshared.visible)
	current.type = "roll"
	fields.updateDisplay()
	assert(fields.rollshared.visible)
	fields.getDatabaseNode = noop
	changed()
	fields.getDatabaseNode = function() return current end
	current.rollrange, current.rollshared = "", nil
end
assert(fields.rollcap.visible and fields.rollcapenabled.visible and not fields.contestcap.visible)
assert(power.getActionTooltip(current):find("Cap roll 9", 1, true))
button_action_rollcap.window, number_action_rollcap.window = fields, fields
fields.rollcap.setValue(12)
number_action_rollcap.onValueChanged()
assert(current.rollcap == 12 and fields.rolltarget.value == "10")
fields.rollcapenabled.setValue(0)
button_action_rollcap.onValueChanged()
fields.updateDisplay()
assert(current.rollcapenabled == 0 and fields.rollcap.getValue() == 12)
assert(not power.getActionTooltip(current):find("Cap roll", 1, true))
draft.rollcapenabled.setValue(0)
print("PASS Roll cap starts off, previews the limited target and persists separately from Contest across edits")
do
	local picker = fields.rollkind
	spell.name, spell.level = "Restore vitality", 15
	rollEvents[spell.parent.path .. "onChildUpdate" .. tostring(picker.onSheetChanged)]()
	assert(fields.rolltarget.value == "13" and fields.rollchoice.tooltip == "Restore vitality (15)")
	spell.name, spell.level = "Restore", 12
	local powers = a["abilities.powerlist"]
	a["abilities.powerlist"] = {}
	picker.setValue("powerlist")
	assert(fields.rollchoice.readonly and fields.rollchoice.tooltip == "No entries on sheet")
	a["abilities.powerlist"] = powers
	picker.onSheetChanged()
	assert(picker.getValue() == "powerlist" and not fields.rollchoice.readonly and current.rolllist == "spelllist")
	picker.setValue("skilllist")
	assert(fields.rolltarget.value == "-" and current.rolllist == "spelllist")
	fields.rollchoice.setValue(DB.getName(skill))
	assert(current.rolllist == "skilllist" and current.expression == "Stealth" and fields.rolltarget.value == "12")
	local check = aa.getLinkedRolls(current, a, "Test")[1]
	assert(check.sKind == "SKILL" and check.sAbilityNode == skill.path and check.nMod == -2 and check.nTarget == 14)
	local untrained = ability(a, "skilllist", "Cooking", 0)
	picker.onSheetChanged()
	for _ = 1,2 do
		fields.rollchoice.setValue(DB.getName(untrained))
		assert(current.expression == "Stealth" and fields.rolltarget.value == "12")
		assert(fields.rollchoice.shown == "Stealth (14)", "the list shows a refused pick: " .. fields.rollchoice.shown)
	end
	table.remove(skill.parent)
	nodes[untrained.path] = nil
	picker.onSheetChanged()
	fields.rollmod.setValue(3)
	picker.onModifierChanged()
	assert(current.rollmod == 3 and fields.rolltarget.value == "17")
	locked = true
	fields.onLockModeChanged()
	assert(picker.readonly and fields.rollchoice.readonly and fields.rollmod.readonly)
	assert(fields.rollcap.readonly and fields.rollcapenabled.readonly and fields.rollrange.readonly and fields.rollshared.readonly)
	fields.rollcapenabled.setValue(1)
	button_action_rollcap.onValueChanged()
	assert(current.rollcapenabled == 0)
	fields.rollmod.setValue(5)
	picker.onModifierChanged()
	assert(current.rollmod == 3)
	locked = false
	fields.onLockModeChanged()
	for _,kind in ipairs({"otherlist", "powerlist", "spelllist"}) do
		picker.setValue(kind)
		fields.rollchoice.setValue("1")
		assert(current.rolllist == kind and current.rollref == "1")
	end
	fields.rollmod.setValue(-2)
	picker.onModifierChanged()
	nodes[spell.path] = nil
	picker.onSheetChanged()
	assert(fields.rolltarget.value == "-" and not aa.getLinkedRolls(current, a, "Test")[1])
	nodes[spell.path] = spell
	picker.onSheetChanged()
	assert(fields.rolltarget.value == "10")
	print("PASS roll dropdowns, live renamed entries, signed adjustments, distinct duplicate skills and lock handling")
end
assert(not current.seqtarget and aa.getOpeningStep(group) == current)
current.seqtarget = "targets"
fields.updateDisplay()
fields.toggleTarget()
assert(not fields.seqtarget.visible and aa.getOpeningStep(group) == current)
assert(aa.getStepTarget(current) == "self" and current.seqtarget == "targets")
print("PASS Roll steps have no recipient selector and always use the acting character")
local first, second = aa.addAction(group, "damage"), aa.addAction(group, "damage")
first.expression, second.expression = "1d burn", "2d cr"
draft.kind.setValue("effect")
draft.stepname.setValue("Recover")
draft.expression.setValue("Rested; PER: 1")
draft.duration.setValue("3")
draft.expiration.setValue("endnext")
draft.updateType()
assert(not draft.duration.visible and not draft.unit.visible and draft.initsource.visible)
draft.expiration.setValue("perm")
aa.updateEffectControls(draft)
assert(not draft.initsource.visible and not draft.duration.visible and draft.duration.getValue() == "0")
assert(group.duration == nil and group.expiration == nil)
draft.expiration.setValue("end")
draft.unit.setValue("minute")
draft.initsource.setValue("target")
draft.duration.setValue("3")
draft.condition.setValue("success")
draft.seqtarget.setValue("self")
draft.updateType()
assert(not group.seqtarget)
assert(draft.condition.visible and draft.duration.visible)
draft.save()
assert(#list == 4 and list[4].condition == "success" and list[4].duration == 3 and list[4].level == nil)
assert(list[4].seqtarget == "self" and not group.seqtarget)
assert(list[4].unit == "minute" and list[4].expiration == "end" and list[4].initsource == "target")
assert(power.getActionTooltip(list[4]):find("3 effect_label_durunitmin", 1, true))
local linked = aa.getLinkedRolls(list[4], a, group.name)[1]
assert(linked.sInitSource == "target" and linked.nMod == 3)
assert(linked.sDesc:find("[ENDTURN]", 1, true) and linked.sDesc:find("[UNITS MIN]", 1, true))
local function windowFor(node) return {getDatabaseNode = function() return node end} end
assert(not parts.onSortCompare(windowFor(first), windowFor(second)))
assert(parts.onSortCompare(windowFor(second), windowFor(first)))
assert(power.getActionTooltip(first):find("1d burn", 1, true))
assert(power.getActionTooltip(second):find("2d cr", 1, true))
current = list[4]
fields.updateDisplay()
child.updateMode()
assert(fields.duration.visible and fields.condition.visible and child.execute.icon == "button_action_effect")
assert(fields.seqtarget.visible and fields.seqtarget.getValue() == "self")
assert(fields.recipient_label.visible and fields.expression.right == -38)
assert(fields.builder.visible and fields.expiration.visible and fields.unit.visible and fields.initsource.visible)
ActionsManager.performMultiAction = function(drag, actor, kind, rolls)
	assert(actor == a and drag == "drag" and kind == "effect")
	dispatched.effect = rolls[1]
end
fields.actionDrag("drag")
ActionsManager.performMultiAction = multi
assert(dispatched.effect.sDesc == linked.sDesc and dispatched.effect.sInitSource == "target")
do
	local oldChat, oldText, notices = ChatManager, current.expression, 0
	ChatManager = {SystemMessage=function(s)
		assert(s == actionStrings.gurps_action_margin_missing)
		notices = notices + 1
	end}
	ActionsManager.performMultiAction = function() error("a manual effect inherited a margin") end
	current.expression = "Rested; PER: [MOS]"
	assert(power.getActionTooltip(current):find("[MOS]", 1, true) and notices == 0)
	power.performAction(nil, current)
	current.expression = "Fatigued; DX: [-MOF]"
	fields.actionDrag("drag")
	assert(notices == 2)
	ChatManager, current.expression, ActionsManager.performMultiAction = oldChat, oldText, multi
	print("PASS margin tooltips retain expressions and manual clicks and drags require a sequence")
end
do
	local timed = { type = "effect", expression = "Test", duration = 2, initsource = "turn" }
	for _,expiry in ipairs({"", "end", "endnext", "incstart", "incend", "perm"}) do
		timed.expiration = expiry
		local roll = aa.getLinkedRolls(timed, a, group.name)[1]
		local decoded = EffectManager.decodeEffectFromText(roll.sDesc)
		assert((decoded.sExpiration or "") == expiry and roll.sInitSource == "turn")
		assert(roll.nMod == ((expiry == "perm" or expiry == "endnext") and 0 or 2))
	end
	timed.expiration = ""
	for _,unit in ipairs({"hour", "day"}) do
		timed.unit = unit
		local roll = aa.getLinkedRolls(timed, a, group.name)[1]
		assert(EffectManager.decodeEffectFromText(roll.sDesc).sUnits == unit and roll.nMod == 2)
	end
end
print("PASS global effect timing controls, draft isolation, drag and sequence settings")
do
	local oldChat, previous, savedNode, notice = ChatManager, current, draft.getDatabaseNode
	ChatManager = {SystemMessage = function(s) notice = s end}
	local action = record(group.parent.path .. ".id-contest", {parent=group.parent})
	action.gurpsactions = DB.createChild(action, "gurpsactions")
	draft.getDatabaseNode = function() return action end
	draft.kind.setValue("contest")
	draft.contestmod.setValue(-2)
	draft.contestmode.setValue("resist")
	assert(draft.contestcapenabled.getValue() == 0 and draft.contestcap.getValue() == 16)
	draft.contestcapenabled.setValue(1)
	draft.contestcap.setValue(14)
	draft.updateType()
	assert(draft.contestkind.visible and draft.contestchoice.visible and not draft.expression.visible)
	assert(table.concat(draft.contestkind.getValuesData(), "|") == "attribute|skill|custom")
	assert(table.concat(draft.contestchoice.getValuesData(), "|") == "|ST|DX|IQ|HT|WILL|PER")
	assert(not draft.add.enabled)
	draft.save()
	assert(#action.gurpsactions == 0 and not notice)
	draft.contestchoice.setValue("WILL")
	assert(draft.add.enabled and not draft.contestcustom.visible)
	assert(draft.contestmode.visible and draft.contestmod.visible and not draft.condition.visible)
	assert(draft.contestcapenabled.visible and draft.contestcap.visible and draft.contestcap_label.visible)
	assert(not draft.rollcapenabled.visible and not draft.rollcap.visible)
	assert(not action.contestcapenabled and not action.contestcap)
	assert(not draft.rollkind.visible and not draft.duration.visible and not draft.seqtarget.visible)
	draft.save()
	assert(#action.gurpsactions == 0 and notice == actionStrings.gurps_sequence_contest_invalid)
	local opening = aa.addAction(action, "roll")
	opening.level = 13
	local existing = aa.addAction(action, "effect")
	existing.expression, existing.condition = "Shaken; DX: [-MOV]", "success"
	draft.save()
	current = ContestManager.getStep(action)
	assert(current.contestmod == -2 and current.contestmode == "resist" and current.expression == "WILL" and current.contestkind == "attribute")
	assert(current.contestcapenabled == 1 and current.contestcap == 14)
	assert(aa.getOrderedSteps(action)[2] == current and existing.steporder == 3)
	assert(not current.condition and not current.seqtarget and AbilitySequenceManager.hasSequence(action))
	assert(power.getActionTooltip(current):find("WILL -2", 1, true))
	assert(power.getActionTooltip(current):find("Resistance / Cap roll 14", 1, true))
	saved_contestmode.window, saved_contestcapenabled.window, saved_contestcap.window = fields, fields, fields
	fields.onInit()
	assert(fields.contestcapenabled.visible and fields.contestcapenabled.getValue() == 1)
	assert(not fields.expression.visible and fields.contestkind.getValue() == "attribute" and fields.contestchoice.getValue() == "WILL")
	assert(fields.contestcap.visible and fields.contestcap.getValue() == 14)
	fields.contestcap.setValue(19)
	saved_contestcap.onValueChanged()
	assert(current.contestcap == 19 and power.getActionTooltip(current):find("Cap roll 19", 1, true))
	fields.contestmode.setValue("regular")
	saved_contestmode.onValueChanged()
	assert(current.contestmode == "regular" and current.contestcapenabled == 1 and current.contestcap == 19)
	fields.contestcapenabled.setValue(0)
	saved_contestcapenabled.onValueChanged()
	fields.refreshContest()
	assert(fields.contestcap.getValue() == 19 and not power.getActionTooltip(current):find("Cap roll", 1, true))
	fields.contestcapenabled.setValue(1)
	saved_contestcapenabled.onValueChanged()
	assert(current.contestcapenabled == 1 and current.contestcap == 19)
	assert(ContestManager.getStep(action) == current and power.getActionTooltip(current):find("Regular Contest", 1, true))
	assert(not aa.moveStep(current, 1) and aa.getOrderedSteps(action)[2] == current)
	-- A misplaced Contest can be repaired by moving it after the opening Roll.
	opening.steporder, current.steporder = 2, 1
	assert(ContestManager.getStep(action) == false)
	assert(aa.moveStep(current, 1) and ContestManager.getStep(action) == current)
	local tOrder = aa.getOrderedSteps(action)
	assert(#tOrder == 3)
	local other = tOrder[3]
	current.steporder, other.steporder, opening.steporder = 1, 2, 3
	assert(ContestManager.getStep(action) == false and aa.moveStep(opening, -1))
	assert(aa.moveStep(opening, -1) and ContestManager.getStep(action) == current)
	draft.save()
	assert(#action.gurpsactions == 3)
	fields.updateDisplay()
	assert(fields.contestmode.visible and not fields.recipient_label.visible and not fields.condition.visible)
	locked = true
	fields.onLockModeChanged()
	assert(fields.contestkind.readonly and fields.contestchoice.readonly)
	fields.contestchoice.setValue("HT")
	assert(current.expression == "WILL")
	assert(fields.contestmode.readonly and fields.contestmod.readonly and fields.contestcapenabled.readonly and fields.contestcap.readonly)
	fields.contestcapenabled.setValue(0)
	fields.contestcap.setValue(10)
	saved_contestcapenabled.onValueChanged()
	saved_contestcap.onValueChanged()
	assert(current.contestcapenabled == 1 and current.contestcap == 19)
	locked = false
	current.contestmode, current.contestcapenabled, current.contestcap = "resist", 1, nil
	fields.onLockModeChanged()
	assert(fields.contestmode.getValue() == "resist" and fields.contestcapenabled.getValue() == 1 and fields.contestcap.getValue() == 16)
	fields.contestcapenabled.setValue(0)
	saved_contestcapenabled.onValueChanged()
	assert(current.contestmode == "resist" and current.contestcapenabled == 0)
	assert(not power.getActionTooltip(current):find("Cap roll", 1, true))
	fields.contestmode.setValue("")
	saved_contestmode.onValueChanged()
	assert(current.contestmode == "" and current.contestcapenabled == 0)
	do
		local oldRecords, oldTargets = RecordManager, TargetingManager
		local npc = {["abilities.abilitieslist"]={{name="Mind Shield", level=15}}}
		TargetingManager = {getFullTargets=function(actor)
			assert(actor == a and Session.IsHost)
			return {npc}
		end}
		RecordManager = {callForEachRecord=function(kind, fn)
			assert(kind == "ability")
			fn({type="Skill", name=" Acrobatics "})
			fn({type="Skill", name="stealth"})
			fn({type="Spell", name="Fireball"})
		end}
		local picker, choice = fields.contestkind, fields.contestchoice
		picker.setValue("skill")
		assert(choice.visible and not fields.expression.visible and choice.getValue() == "")
		assert(current.expression == "WILL" and current.contestkind == "attribute")
		assert(choice.activate())
		assert(table.concat(choice.getValuesData(), "|") == "|Acrobatics|Mind Shield|Stealth")
		choice.setValue("Mind Shield")
		assert(current.expression == "Mind Shield" and current.contestkind == "skill" and not current.rollref)
		choice.setValue("")
		assert(choice.getValue() == "Mind Shield" and current.expression == "Mind Shield")
		assert(choice.shown == "Mind Shield", "the list went blank after a refused pick")
		npc["abilities.abilitieslist"] = {}
		fields.updateDisplay()
		assert(choice.getValue() == "Mind Shield" and choice.tooltip == "Mind Shield")
		assert(choice.activate() and choice.hasValue("Mind Shield"))
		picker.setValue("custom")
		assert(fields.expression.visible and fields.expression.left == 176 and fields.expression.right == -8 and not choice.visible)
		assert(current.contestkind == "custom")
		current.expression, current.contestkind = "12", nil
		fields.updateDisplay()
		assert(picker.getValue() == "custom" and fields.expression.visible and not current.contestkind)
		current.expression = "Willpower"
		fields.updateDisplay()
		assert(picker.getValue() == "attribute" and choice.getValue() == "WILL" and not fields.expression.visible)
		assert(current.expression == "Willpower" and not current.contestkind)
		choice.setValue("DX")
		assert(current.expression == "DX" and current.contestkind == "attribute")

		local nextAction = record(group.parent.path .. ".id-skill", {parent=group.parent})
		nextAction.gurpsactions = DB.createChild(nextAction, "gurpsactions")
		aa.addAction(nextAction, "roll").level = 12
		draft.getDatabaseNode = function() return nextAction end
		draft.updateType()
		draft.contestkind.setValue("custom")
		assert(draft.contestcustom.visible and not draft.contestchoice.visible)
		draft.contestcustom.setValue(" 12 ")
		assert(draft.contestkind.getSelection() == "12")
		draft.contestkind.setValue("skill")
		assert(not draft.add.enabled and not draft.contestcustom.visible)
		Session.IsHost = false
		assert(draft.contestchoice.activate())
		Session.IsHost = true
		assert(table.concat(draft.contestchoice.getValuesData(), "|") == "|Acrobatics|Stealth")
		draft.contestchoice.setValue("Acrobatics")
		assert(draft.add.enabled and #nextAction.gurpsactions == 1)
		draft.save()
		local saved = ContestManager.getStep(nextAction)
		assert(saved.contestkind == "skill" and saved.expression == "Acrobatics" and not saved.rollref)
		RecordManager, TargetingManager = oldRecords, oldTargets
		print("PASS Contest dropdowns save attribute tags and unique skill names, retain Custom and respect sheet visibility")
	end
	fields.onClose()
	print("PASS editable roll cap persists across modes and toggles, respects locks and reads both legacy cap formats")
	power.performAction(nil, current)
	assert(notice == actionStrings.gurps_action_contest_run)
	local testSpell = record(spell.parent.path .. ".id-resist", {parent=spell.parent, resist="HT"})
	local linked = record(testSpell.path .. ".combataction", {parent=testSpell})
	linked.gurpsactions = DB.createChild(linked, "gurpsactions")
	draft.getDatabaseNode = function() return linked end
	draft.expression.setValue("")
	draft.contestcapenabled.setValue(0)
	draft.updateType()
	assert(draft.contestchoice.getValue() == "HT" and draft.contestmode.getValue() == "resist")
	draft.save()
	assert(ContestManager.getStep(linked) == linked.gurpsactions[1] and AbilitySequenceManager.hasSequence(linked))
	assert(linked.gurpsactions[1].contestcapenabled == 0)
	assert(linked.gurpsactions[1].expression == "HT" and linked.gurpsactions[1].contestkind == "attribute")
	draft.kind.setValue("effect")
	draft.expression.setValue("Rested; PER: 1")
	ChatManager, current, draft.getDatabaseNode = oldChat, previous, savedNode
	draft.updateType()
	assert(not draft.contestkind.visible and not draft.contestchoice.visible and not draft.contestcustom.visible and draft.expression.visible)
	assert(not draft.contestmode.visible and not draft.contestcapenabled.visible and not draft.contestcap.visible and not draft.contestcap_label.visible and draft.condition.visible)
	print("PASS Contest editor inserts after the opener, prevents duplicate or misplaced steps and recognises spell resistance")
end
do
	local oldChat, previous, savedNode, notice = ChatManager, current, draft.getDatabaseNode
	ChatManager = {SystemMessage = function(s) notice = s end}
	local action = record(group.parent.path .. ".id-duration", {parent=group.parent})
	draft.getDatabaseNode = function() return action end
	draft.duration.setValue("[MOS/0]")
	draft.save()
	assert(not DB.getChild(action, "gurpsactions") and notice == actionStrings.gurps_action_duration_invalid)
	draft.duration.setValue(" [MOS^/2] ")
	draft.save()
	current = DB.getChild(action, "gurpsactions")[1]
	assert(current.duration == 0 and current.durationexpr == "[MOS^/2]" and not action.durationexpr)
	assert(power.getActionTooltip(current):find("[MOS^/2] effect_label_durunitmin", 1, true))
	fields.onInit()
	saved_duration.window = fields
	assert(fields.duration.getValue() == "[MOS^/2]" and fields.duration_label.visible)
	fields.duration.setValue("7")
	assert(saved_duration.onEnter())
	assert(current.duration == 7 and current.durationexpr == "")
	fields.duration.setValue("[MOF*2]")
	saved_duration.onLoseFocus()
	assert(current.duration == 0 and current.durationexpr == "[MOF*2]")
	notice = nil
	fields.duration.setValue("[MOF]2")
	fields.commitDuration()
	assert(notice == actionStrings.gurps_action_duration_invalid and fields.duration.getValue() == "[MOF*2]")
	notice = nil
	saved_duration.onDragStart(1, 0, 0, "drag")
	assert(notice == actionStrings.gurps_action_margin_missing)
	notice = nil
	power.performAction(nil, current)
	assert(notice == actionStrings.gurps_action_margin_missing)
	locked = true
	fields.duration.setValue("3")
	fields.commitDuration()
	assert(current.durationexpr == "[MOF*2]")
	locked = false
	fields.onClose()
	ChatManager, current, draft.getDatabaseNode = oldChat, previous, savedNode
	fields.refreshDuration()
	assert(fields.duration.getValue() == "3" and current.durationexpr == nil)
	print("PASS draft and saved duration expressions, numeric round trips, invalid edits, locks and manual use")
end
fields.expiration.setValue("perm")
fields.duration.setValue("5")
-- The GM can inspect a step from the tracker while the NPC sheet is unlocked.
topClass = "combattracker_host"
fields.onLockModeChanged()
fields.toggleTarget()
assert(fields.duration.getValue() == "5" and not fields.builder.visible)
assert(fields.expression.readonly and fields.condition.readonly and fields.seqtarget.readonly and current.seqtarget == "self")
topClass = "charsheet"
locked = true
fields.onLockModeChanged()
assert(fields.duration.getValue() == "5" and not fields.duration.visible and not fields.builder.visible)
locked = false
fields.onLockModeChanged()
assert(fields.duration.getValue() == "0" and not fields.initsource.visible and fields.builder.visible)
fields.expiration.setValue("")
fields.updateDisplay()
assert(fields.unit.visible and fields.initsource.visible and fields.duration.visible)
current = first
fields.updateDisplay()
assert(fields.seqtarget.getValue() == "" and not first.seqtarget)
fields.toggleTarget()
fields.updateTarget()
assert(first.seqtarget == "self" and fields.seqtarget.getValue() == "self")
fields.toggleTarget()
fields.updateTarget()
assert(first.seqtarget == "targets" and fields.seqtarget.getValue() == "")
assert(aa.getStepTarget(second) == "targets")
group.seqtarget = "self"
first.seqtarget = nil
fields.updateDisplay()
assert(fields.seqtarget.getValue() == "self" and not first.seqtarget)
fields.toggleTarget()
fields.updateTarget()
assert(first.seqtarget == "targets" and fields.seqtarget.getValue() == "")
assert(aa.getStepTarget(second) == "self" and group.seqtarget == "self")
group.seqtarget = nil
print("PASS editing an inherited Self recipient changes only that step")
child.updateMode()
assert(not fields.rollkind.visible and not fields.rollchoice.visible and not fields.duration.visible and fields.condition.visible)
assert(fields.recipient_label.visible and fields.expression.right == -8)
locked = true
section.onLockModeChanged(true)
row.onLockModeChanged(true)
editor.onLockModeChanged(true)
fields.onLockModeChanged()
section.addAction()
assert(not section.list_iadd.visible and section.list.readonly and created == 1)
assert(row.name.readonly and not row.idelete.visible and not editor.list_iadd.visible)
assert(fields.expression.readonly and fields.condition.readonly)
fields.toggleTarget()
assert(fields.seqtarget.readonly and first.seqtarget == "targets")
print("PASS step recipients are independent and lock-safe")
assert(fields.expiration.readonly and fields.unit.readonly and fields.initsource.readonly and not fields.builder.visible)
editor.addStep()
draft.save()
assert(#list == 4 and opens == 1)
local builderClosed = 0
Interface.findWindow = function(class, node)
	assert(class == "gurps_action_effect_builder" and node == group)
	return {close = function() builderClosed = builderClosed + 1 end}
end
draft.onClose()
assert(builderClosed == 1 and not group.label and not group.expression and #list == 4)
Interface.findWindow = noop
print("PASS custom action list, type-specific drafts, ordered cards and lock-safe additions")

-- Use the same hover, click and drag handlers as the compact buttons.
local button = campaign_rollable
button.self, button.window = button, child
button.rollable_button_abilityaction = true
button.setTooltipText = child.execute.setTooltipText
local cardName = child.name
child.name = nil
current = list[4]
child.updateMode()
button.onHover(true)
assert(child.execute.tooltip:find("Recover", 1, true) and child.execute.tooltip:find("Rested; PER: 1", 1, true))
assert(child.execute.tooltip:find("Self / Success", 1, true))
current.condition, current.seqtarget = "manual", "targets"
button.onHover(true)
assert(child.execute.tooltip:find("Targets / Manual", 1, true))
current.condition, current.seqtarget = "success", "self"
print("PASS compact step tooltips show the live name, expression, recipient and trigger")
case("a tracker attribute rolls a skill dropped on it and leaves other drops to the tracker", function()
	local field, rolled = tracker_number, nil
	field.self, field.rollable_attribute, field.stat, field.getValue = field, true, {"DX"}, function() return 10 end
	ActorManagerGURPS4e.resolveActor = function() return {} end
	ActionAbility.performRelativeSkillRoll = function(_, _, desc, target) rolled = desc .. " " .. target end
	CharAbilityManager.getRelativeLevel = function() return 2 end
	local function drop(kind, desc)
		return field.onDrop(0, 0, {
			getType = function() return kind end, getDescription = function() return desc or "" end,
			getDatabaseNode = function() return {name="Judo"} end,
		})
	end
	assert(drop("ability", "[SKILL]") == true and rolled == "Judo [DX+2] 12", rolled)
	for _,kind in ipairs({"damage", "attack", "effect", "shortcut"}) do
		assert(drop(kind) == false, "the field swallowed a dropped " .. kind)
	end
	assert(drop("number") == nil, "a number dropped on the field does not reach Fantasy Grounds")
end)
current = list[1]
child.updateMode()
assert(child.execute.icon == "button_roll")
ActorManager.isPC = function(v) return v.pc end
ActorManager.resolveActor = function(v)
	local node = nodes[v] or v
	if type(node) == "table" and (node.pc or node.npc) then return node end
end
local actor, drag, result
ActionsManager.performMultiAction = function(d, r, _, rolls)
	actor, drag, result = r, d, rolls[1]
end
ActionInjury.isCombatant = function() return false end
button.onHover(true)
assert(child.execute.tooltip:find("Restore (12 -2 = 10)", 1, true))
button.onButtonPress()
assert(result.nTarget == 12 and result.nMod == -2 and result.sAbilityNode == spell.path)
assert(not next(rollEvents))
current.rollmod = 0
button.onHover(true)
assert(child.execute.tooltip:find("Restore (12)", 1, true))
spell.level = 15
button.onButtonPress()
assert(actor == a and not drag and result.sAbilityNode == spell.path and result.nTarget == 15)
assert(not result.sGurpsUse)
aa.saveRollSelection(current, "attribute", "PER", "PER")
local info = {setDatabaseNode = function(n) assert(n == current) end}
button.onDragStart(1, 0, 0, info)
assert(actor == a and drag == info and result.sKind == "ATTRIBUTE" and result.nTarget == 13)
do
	current.rolllist, current.rollref, current.expression = nil, nil, " Perception "
	local oldChat, notice = ChatManager
	ChatManager = {SystemMessage=function(s) notice = s end}
	drag, result = nil, nil
	button.onDragStart(1, 0, 0, info)
	assert(actor == a and drag == info and result.sKind == "ATTRIBUTE" and result.nTarget == 13)
	current.expression = " restore "
	fields.updateDisplay()
	assert(fields.rollkind.getValue() == "spelllist" and fields.rollchoice.getValue() == DB.getName(spell))
	assert(fields.rolltarget.value == "15" and not current.rolllist and not current.rollref)
	button.onHover(true)
	assert(child.execute.tooltip:find("Restore (15)", 1, true))
	spell.level = 17
	button.onButtonPress()
	assert(result.sAbilityNode == spell.path and result.nTarget == 17)
	spell.level = 15
	local last = result
	local saved = skill.name
	local onNamesChanged = rollEvents[a.path .. ".abilities.*onChildUpdate" .. tostring(fields.rollkind.onSheetChanged)]
	skill.name = "RESTORE"
	onNamesChanged()
	assert(fields.rolltarget.value == "-" and not current.rolllist)
	assert(power.getActionTooltip(current):find(actionStrings.gurps_action_duplicate, 1, true))
	button.onButtonPress()
	assert(result == last and notice == actionStrings.gurps_action_duplicate)
	ChatManager = oldChat
	skill.name = saved
	onNamesChanged()
	assert(fields.rolltarget.value == "15" and not current.rollref)
	current.expression = "Stealth"
	assert(power.getActionTooltip(current):find(actionStrings.gurps_action_duplicate, 1, true))
	locked = false
	fields.updateDisplay()
	fields.rollkind.setValue("skilllist")
	fields.rollchoice.setValue(DB.getName(skill))
	assert(current.rolllist == "skilllist" and current.rollref == DB.getName(skill))
	assert(aa.getLinkedRolls(current, a, "Test")[1].sAbilityNode == skill.path)
	locked = true
	current.rolllist, current.rollref = nil, nil
	current.expression = "Rest"
	assert(not aa.getLinkedRolls(current, a, "Test")[1])
	for name,kind in pairs({Light="POWER", Other="OTHER", Restore="SPELL"}) do
		current.expression = name
		assert(aa.getLinkedRolls(current, a, "Test")[1].sKind == kind)
	end
	current.level = 11
	local fixed = aa.getLinkedRolls(current, a, "Test")[1]
	assert(fixed.sKind == "SKILL" and fixed.nTarget == 11 and not fixed.sAbilityNode)
	current.level = nil
	fields.rollkind.onClose()
	assert(not next(rollEvents))
	print("PASS name-only PC rolls use exact live matches, refresh the editor and reject duplicates across lists")
end
do
	current.rolllist, current.rollref, current.expression = nil, nil, ""
	current.level, current.rollmod = 16, -2
	locked = false
	fields.updateDisplay()
	assert(fields.rolltarget.value == "14" and not fields.rollmod.readonly)
	button.onHover(true)
	assert(child.execute.tooltip:find("Check (16 -2 = 14)", 1, true))
	button.onButtonPress()
	assert(result.nTarget == 16 and result.nMod == -2 and not result.sAbilityNode)
	fields.rollcapenabled.setValue(1)
	button_action_rollcap.onValueChanged()
	fields.rollcap.setValue(10)
	number_action_rollcap.onValueChanged()
	button.onButtonPress()
	assert(result.nGurpsRollCap == 10 and fields.rolltarget.value == "10")
	fields.rollcapenabled.setValue(0)
	button_action_rollcap.onValueChanged()
	fields.rollmod.setValue(1)
	fields.rollkind.onModifierChanged()
	assert(current.rollmod == 1 and fields.rolltarget.value == "17")
	fields.rollkind.setValue("attribute")
	assert(current.level == 16 and not current.rolllist)
	fields.rollchoice.setValue("PER")
	assert(current.level == 0 and current.rolllist == "attribute" and fields.rolltarget.value == "14")
	current.level, current.rollref = 16, "MISSING"
	assert(not aa.getLinkedRolls(current, a, "Test")[1], "a stale level replaced a missing sheet selection")
	current.level, current.rollref = 0, "PER"
	fields.rollkind.onClose()
	locked = true
	print("PASS fixed roll hover, click and editor keep the level until a replacement is selected")
	do
		local action = record(a.path .. ".combat.actionlist.id-opening", {parent=a})
		action.gurpsactions = DB.createChild(action, "gurpsactions")
		local opener = aa.addAction(action, "roll")
		opener.expression = "PER"
		assert(not aa.getLinkedRolls(opener, a, "Test")[1].bResistance)
		local contest = aa.addAction(action, "contest")
		contest.expression = "WILL"
		assert(ContestManager.getStep(action) == contest and aa.getLinkedRolls(opener, a, "Test")[1].bResistance == nil)
		print("PASS a roll that opens a contest is never a resistance roll, in its preview or when rolled")
	end
end
local npc = record("npc.id-1", {npc = true})
local trick = ability(npc, "abilitieslist", "Trick", 11)
local npcGroup = DB.createChild(DB.createChild(npc, "combat.actionlist"))
current = aa.addAction(npcGroup, "roll")
aa.saveRollSelection(current, "abilitieslist", DB.getName(trick), "Trick")
fields.updateDisplay()
assert(fields.rollkind.getValue() == "abilitieslist" and fields.rollchoice.getValue() == DB.getName(trick))
assert(fields.rolltarget.value == "11" and not fields.rollkind.hasValue("spelllist"))
fields.rollkind.onClose()
assert(not next(rollEvents))
print("PASS NPC choices use the shared Abilities list")
button.onButtonPress()
assert(actor == npc and result.sKind == "ABILITY" and result.sAbilityNode == trick.path)
local last = result
current.rollref = "id-missing"
local notice
ChatManager = {SystemMessage = function(s) notice = s end}
button.onButtonPress()
assert(result == last and notice == actionStrings.gurps_action_roll_missing)
current.rolllist, current.rollref, current.expression = nil, nil, "Unknown"
button.onButtonPress()
assert(result == last and notice == actionStrings.gurps_action_roll_missing)
current.expression = " trick "
fields.updateDisplay()
assert(fields.rollkind.getValue() == "abilitieslist" and fields.rolltarget.value == "11")
button.onButtonPress()
assert(result.sAbilityNode == trick.path and not current.rollref)
fields.rollkind.onClose()
assert(not next(rollEvents))
print("PASS name-only NPC rolls use the combined ability list and missing explicit links stay invalid")
aa.saveRollSelection(current, "abilitieslist", DB.getName(trick), "Trick")
-- Repeat each type on one named NPC action and use the buttons independently.
npcGroup.name = "Restoration"
local focus = ability(npc, "abilitieslist", "Focus", 12)
for _,kind in ipairs({"roll", "cost", "gain", "damage", "effect"}) do
	local left, right = aa.addAction(npcGroup, kind), aa.addAction(npcGroup, kind)
	assert(left ~= right and power.getActionButtonIcons(left) == power.getActionButtonIcons(right))
	if kind == "roll" then
		aa.saveRollSelection(left, "abilitieslist", DB.getName(trick), "Trick")
		aa.saveRollSelection(right, "abilitieslist", DB.getName(focus), "Focus")
	elseif ActionPool.isPoolType(kind) then
		left.expression, right.expression = "1d HP", "2 FP"
	elseif kind == "damage" then
		left.expression, right.expression = "1d burn", "2d cr"
	else
		left.expression, right.expression = "Rested; PER: 1", "Rested; PER: 1"
		left.duration, right.duration = 2, 5
	end
	local tooltips = {}
	for i,part in ipairs({left, right}) do
		current, result = part, nil
		child.updateMode()
		button.onHover(true)
		tooltips[i] = child.execute.tooltip
		button.onButtonPress()
		assert(actor == npc and result.sType == (({roll="ability"})[kind] or kind))
		if kind == "effect" then assert(result.nMod == part.duration) end
	end
	assert(tooltips[1] ~= tooltips[2], kind)
end
ActionsManager.performMultiAction = multi
child.name = cardName
print("PASS compact click, drag, PC and NPC lookup, fixed targets and invalid rolls")

-- Exercise the real builder model, replacing only the child windows.
local rebuildParts, refreshPreview
do
	local w = action_builder
	local sourceNode, class, draftWindow, watched
	controls(w, "name button_apply")
	rebuildParts, refreshPreview = w.rebuildParts, w.refreshPreview
	w.self, w.initPresets, w.rebuildParts, w.refreshPreview = w, noop, noop, noop
	w.getClass = function() return class end
	w.getDatabaseNode = function() return sourceNode end
	w.close = w.onClose
	DB.isOwner = function() return true end
	DB.addHandler = function(path) assert(not watched) watched = path end
	DB.removeHandler = function(path) assert(watched == path) watched = nil end
	Interface.findWindow = function(kind, node)
		assert(kind == "gurps_action_add" and node == sourceNode)
		return draftWindow
	end
	locked, class, sourceNode, draftWindow = false, "gurps_action_effect_builder", group, draft
	draft.expression.setValue("Focus; PER: 1")
	w.onInit()
	assert(w.name.getValue() == "Focus" and not watched and w.button_apply.visible)
	w.onNameChanged("Alert")
	w.applyChanges()
	assert(draft.expression.getValue() == "Alert; PER: 1" and not group.expression and not group.label)
	sourceNode, draftWindow = list[4], nil
	w.onInit()
	assert(w.name.getValue() == "Rested" and watched == sourceNode.path .. ".expression")
	w.onNameChanged("Vigour")
	w.applyChanges()
	assert(not watched and sourceNode.expression == "Vigour; PER: 1" and not sourceNode.label)
	w.onInit()
	w.onNameChanged("Locked")
	locked = true
	w.applyChanges()
	assert(not watched and sourceNode.expression == "Vigour; PER: 1")
	locked, class, sourceNode = false, "effect_builder", record("effects.id-1", { label = "Global" })
	w.onInit()
	assert(watched == sourceNode.path .. ".label" and w.name.getValue() == "Global")
	w.onNameChanged("Edited")
	w.applyChanges()
	assert(not watched and sourceNode.label == "Edited" and not sourceNode.expression)
	print("PASS effect builder edits local drafts, saved steps and global labels independently")
end

case("the effect builder rebuilds its preview once for each change", function()
	local w = action_builder
	w.rebuildParts, w.refreshPreview = rebuildParts, refreshPreview
	local preview, warnings, rows = control(), control(), {}
	controls(w, "name preset sub_editor")
	w.preset.refreshDisplay = noop
	w.sub_editor.subwindow = { header = control(), setPart = noop }
	w.sub_preview = { subwindow = { preview = preview, warnings = warnings } }
	w.sub_parts = { subwindow = { add_part = control(), list = {
		closeAll = function() rows = {} end, applySort = noop, getWindows = function() return rows end,
		createWindow = function()
			local row = {}
			row.setPart = function(index) row.index = index end
			row.getIndex = function() return row.index end
			row.refresh = function(_, selected) row.selected = selected end
			table.insert(rows, row)
			return row
		end,
	} } }
	w.sub_parts.subwindow.add_part.refreshDisplay = noop
	DB.addHandler, DB.removeHandler = noop, noop
	local builds, buildLabel = 0, EffectBuilderManager.buildLabel
	EffectBuilderManager.buildLabel = function(...) builds = builds + 1 return buildLabel(...) end
	local source = record("effects.id-2", { label = "Test; ATK: +2; DR: 1" })
	w.getClass, w.getDatabaseNode = function() return "effect_builder" end, function() return source end
	local function check(label, act, text, selected, expected)
		builds = 0
		act()
		assert(builds == expected and preview.getValue() == text, label .. ": " .. builds .. " " .. preview.getValue())
		for index,row in ipairs(rows) do assert(row.selected == (index == selected), label) end
	end
	check("open", w.onInit, "Test; ATK: +2; DR: 1", 1, 1)
	check("select", function() w.selectPart(2) end, "Test; ATK: +2; DR: 1", 2, 0)
	check("edit", w.onPartChanged, "Test; ATK: +2; DR: 1", 2, 1)
	check("move", function() w.moveSelectedPart(-1) end, "Test; DR: 1; ATK: +2", 1, 1)
	check("delete", w.deleteSelectedPart, "Test; ATK: +2", 1, 1)
	check("add", function() w.addPart(EffectBuilderManager.PART_TEXT) end, preview.getValue(), 2, 1)
	check("preset", function() w.onPresetSelected("Prone; ATK: -4") end, "Prone; ATK: -4", 1, 1)
end)

do
	local arrow, linked = sheet_actions, combat_linked_actions
	local watches, windows = {}, {}
	Interface.findWindow = noop
	DB.addHandler = function(path, event, fn) watches[path .. ":" .. event] = fn end
	DB.removeHandler = function(path, event, fn)
		assert(watches[path .. ":" .. event] == fn)
		watches[path .. ":" .. event] = nil
	end
	DB.getChild = function(n, key)
		if key == "..." then return n.parent.parent end
		return nodes[DB.getPath(n, key)]
	end
	do
		local action = record(a.path .. ".combat.actionlist.id-reorder", {parent=a})
		action.gurpsactions = DB.createChild(action, "gurpsactions")
		local opener = aa.addAction(action, "roll")
		opener.expression = "IQ"
		current = opener
		local sorts = 0
		parts.window = windowFor(action)
		parts.getWindows = function() return {child} end
		parts.applySort = function() sorts = sorts + 1 end
		step_up.window, step_down.window = child, child
		child.windowlist, child.details.subwindow = parts, fields
		child.onInit()
		assert(not child.moveup.visible and not child.movedown.visible and not fields.condition.visible)
		local heal, last = aa.addAction(action, "gain"), aa.addAction(action, "gain")
		heal.expression, heal.condition, heal.seqtarget = "1 HP", "failure", "self"
		last.expression, last.condition = "2 HP", "manual"
		assert(opener.steporder == 1 and heal.steporder == 2 and last.steporder == 3)
		-- Simulate an older record without explicit order.
		opener.steporder, heal.steporder, last.steporder = nil, nil, nil
		parts.onListChanged()
		assert(not child.moveup.visible and child.movedown.visible)
		local ordered, orderReads = aa.getOrderedSteps, 0
		aa.getOrderedSteps = function(node)
			orderReads = orderReads + 1
			return ordered(node)
		end
		topClass = "combattracker_host"
		child.onLockModeChanged(false)
		parts.onListChanged()
		assert(child.name.readonly and not child.idelete.visible and not child.movesteps.visible)
		assert(not child.moveup.visible and not child.movedown.visible and fields.rollmod.readonly)
		step_down.onButtonPress()
		topClass = "charsheet"
		child.onLockModeChanged(true)
		parts.onListChanged()
		assert(orderReads == 0, "read-only cards sorted steps for hidden move arrows")
		child.onLockModeChanged(false)
		assert(orderReads == 1 and ordered(action)[1] == opener)
		aa.getOrderedSteps = ordered
		assert(not child.name.readonly and child.movedown.visible)
		print("PASS tracker and locked action cards skip step sorting until unlocked")
		step_up.onButtonPress()
		assert(not opener.steporder and not aa.moveStep(last, 1) and not aa.moveStep(heal, 2))
		local refresh = watches[opener.path .. ".steporder:onUpdate"]
		step_down.onButtonPress()
		refresh()
		assert(sorts == 1 and child.moveup.visible and child.movedown.visible)
		assert(aa.getOrderedSteps(action)[1] == heal and not aa.getOpeningStep(action) and fields.condition.visible)
		assert(parts.onSortCompare(windowFor(opener), windowFor(heal)))
		assert(heal.seqtarget == "self" and heal.condition == "failure" and heal.expression == "1 HP")
		step_down.onButtonPress()
		refresh()
		assert(child.moveup.visible and not child.movedown.visible and aa.getOrderedSteps(action)[3] == opener)
		assert(last.condition == "manual" and last.expression == "2 HP")
		locked = true
		child.onLockModeChanged(true)
		assert(not child.moveup.visible and not child.movedown.visible and not child.movesteps.visible)
		step_up.onButtonPress()
		assert(not aa.moveStep(opener, -1) and opener.steporder == 3)
		locked = false
		child.onLockModeChanged(false)
		step_up.onButtonPress()
		step_up.onButtonPress()
		refresh()
		assert(aa.getOpeningStep(action) == opener and not fields.condition.visible)
		assert(aa.moveStep(last, -1) and aa.getOrderedSteps(action)[2] == last)
		local added = aa.addAction(action, "effect")
		assert(aa.getOrderedSteps(action)[4] == added)
		child.onClose()
		fields.rollkind.onClose()
		assert(not next(watches))
		local cardName = child.name
		child.name = nil
		child.onInit()
		watches[opener.path .. ".steporder:onUpdate"]()
		assert(sorts == 4)
		child.onClose()
		child.name, child.details.subwindow = cardName, nil
		assert(not next(watches))
		print("PASS unlocked move arrows reorder existing steps, refresh the opener and icons, preserve settings and respect locks and bounds")
	end

	local traitList = DB.createChild(a, "traits.adslist")
	a["traits.adslist"] = traitList
	local trait = DB.createChild(traitList)
	trait.name = spell.name
	local sub = control()
	sub.setValue = function(class, action)
		assert(class == "gurps_sheet_action_editor" and action.parent == trait)
		sub.subwindow = {getClass=function() return class end, getDatabaseNode=function() return action end}
	end
	arrow.window = {getDatabaseNode = function() return trait end, actioneditor = sub}
	local value
	arrow.getValue = function() return value end
	arrow.setValue = function(v) value = v; arrow.onValueChanged() end
	arrow.onInit()
	assert(sub.visible == false and not sub.subwindow)
	locked = true
	arrow.setValue(1)
	assert(not sub.visible and not DB.getChild(trait, "combataction"))
	locked = false
	arrow.setValue(1)
	source = sub.subwindow.getDatabaseNode()
	assert(sub.visible and source == DB.getChild(trait, "combataction"))
	arrow.setValue(0)
	assert(not sub.visible)
	arrow.setValue(1)
	assert(sub.visible and source == sub.subwindow.getDatabaseNode())
	controls(editor, "showincombat label_showincombat run")
	editor.onInit()
	assert(not editor.showincombat.visible and not editor.run.visible)
	local steps = DB.createChild(source, "gurpsactions")
	source.gurpsactions = steps
	local part = aa.addAction(source, "gain")
	local update = watches[steps.path .. ":onChildUpdate"]
	update()
	assert(not editor.showincombat.visible)
	part.expression, part.condition = "1 HP", "manual"
	update()
	assert(editor.showincombat.visible and editor.label_showincombat.visible and not editor.run.visible)
	current = part
	ActionsManager.performMultiAction = function(_, r, _, rolls) actor, result = r, rolls[1] end
	button.onButtonPress()
	ActionsManager.performMultiAction = multi
	assert(actor == a and result.sWeapon == trait.name)
	part.condition = ""
	local nextStep = aa.addAction(source, "roll")
	aa.saveRollSelection(nextStep, "attribute", "HT", "HT")
	update()
	assert(editor.run.visible)
	editor.onLockModeChanged(true)
	assert(not editor.run.visible and not editor.toolbar.visible)
	assert(not editor.showincombat.visible and not editor.list_iadd.visible)
	editor.onLockModeChanged(false)
	assert(editor.run.visible)
	editor.onClose()
	assert(not next(watches))

	local changes = 0
	WindowManager.callOuterWindowFunction = function(w, name)
		assert(w == linked.window and name == "onActionsChanged")
		changes = changes + 1
	end
	linked.self = linked
	linked.window = {getDatabaseNode = function() return a end}
	linked.getWindows = function() return windows end
	linked.createWindow = function(action)
		local w = {getDatabaseNode = function() return action end}
		w.close = function()
			for i, entry in ipairs(windows) do
				if w == entry then table.remove(windows, i); return end
			end
		end
		table.insert(windows, w)
	end
	local other = DB.createChild(spell, "combataction")
	other.showincombat, other.gurpsactions = 1, {{type="effect", expression="Focus"}}
	linked.onInit()
	local original = windows[1]
	assert(#windows == 1 and original.getDatabaseNode() == other and changes == 0)
	local key = a.path .. ".traits.*.*.combataction."
	local toggle = watches[key .. "showincombat:onUpdate"]
	local field = {parent=source}
	source.showincombat = 1
	toggle(field)
	toggle(field)
	assert(changes == 2)
	assert(#windows == 2 and windows[2].getDatabaseNode() == source and windows[1] == original)
	row.source_name, row.idelete, row.name, row.idelete_spacer = control(), nil, nil, control()
	row.onInit()
	assert(row.source_name.getValue() == spell.name)
	trait.name = "Recovery"
	watches[trait.path .. ".name:onUpdate"]()
	assert(row.source_name.getValue() == "Recovery" and not source.name)
	row.onClose()
	source = other
	row.abilityroll = control()
	row.abilityroll.setAnchor = function(edge, sibling, anchor, relation, offset)
		if edge == "top" then return end
		assert(edge == "left" and anchor == "right" and relation == "absolute" and (offset == 4 or offset == 10))
		row.abilityroll.after = sibling
	end
	row.onInit()
	assert(row.abilityroll.visible and row.icons.after == "abilityroll" and row.run.visible)
	assert(row.abilityroll.after == "run")
	row.isteps.setValue(1)
	row.onLockModeChanged(true)
	assert(row.isteps.getValue() == 1 and row.run.after == "isteps" and not row.idelete_spacer.visible)
	local prefix = other.path .. ".gurpsactions:"
	local step = other.gurpsactions[1]
	for _,condition in ipairs({"manual","success","failure",""}) do
		step.condition = condition
		watches[prefix .. "onChildUpdate"]()
		assert(row.run.visible == (condition ~= "manual"))
		assert(row.abilityroll.after == (row.run.visible and "run" or "isteps") and row.icons.after == "abilityroll")
	end
	step.expression = " "
	watches[prefix .. "onChildUpdate"]()
	assert(not row.run.visible)
	other.gurpsactions = {{type="gain", expression="2 HP", condition="manual"}}
	watches[prefix .. "onChildDeleted"]()
	assert(not row.run.visible and row.abilityroll.visible)
	table.insert(other.gurpsactions, {type="roll", rolllist="attribute", rollref="HT", expression="HT"})
	watches[prefix .. "onChildAdded"]()
	assert(row.run.visible)
	row.onLockModeChanged(false)
	assert(row.isteps.getValue() == 1 and row.run.after == "isteps")
	assert(row.idelete_spacer.visible, "an unlocked linked action lines up with the heading and the other actions")
	row.onClose()
	assert(not watches[prefix .. "onChildUpdate"])
	print("PASS linked Combat Run counts the automatic opener and any configured non-manual step")
	editor.onInit()
	assert(editor.showincombat.visible and not editor.run.visible)
	editor.onLockModeChanged(true)
	assert(not editor.toolbar.visible and not editor.showincombat.visible)
	editor.onLockModeChanged(false)
	assert(editor.toolbar.visible and editor.showincombat.visible)
	draft.kind.setValue("roll")
	other.gurpsactions = {}
	draft.updateType()
	assert(draft.condition.visible)
	draft.rollkind.onClose()
	other.gurpsactions = {{type="effect", expression="Focus"}}
	editor.onClose()
	source = field.parent
	source.showincombat = 0
	toggle(field)
	assert(#windows == 1 and windows[1] == original and source.gurpsactions[1] == part)
	source.showincombat = 1
	toggle(field)
	source.gurpsactions = {}
	watches[key .. "gurpsactions:onChildDeleted"](steps)
	assert(#windows == 1 and windows[1] == original)
	source.gurpsactions = steps
	watches[key .. "gurpsactions:onChildUpdate"](steps)
	assert(#windows == 2)
	a["traits.adslist"] = {}
	changes = 0
	watches[a.path .. ".traits.*:onChildDeleted"](traitList)
	assert(changes == 1)
	assert(#windows == 1 and windows[1] == original and #a["combat.actionlist"] == 1)
	linked.onClose()
	assert(not next(watches))
	print("PASS trait dropdown, lock state, linked combat rows, duplicate names, renaming, hiding and deletion")

	local npcAbility = DB.createChild(trick, "combataction")
	local npcTraits = DB.createChild(DB.createChild(npc, "traits"), "combataction")
	for _,action in ipairs({npcAbility, npcTraits}) do
		action.showincombat = 1
		action.gurpsactions = {{type="gain", expression="1 HP"}, {type="effect", expression="Focus"}}
	end
	windows = {}
	linked.window = {getDatabaseNode = function() return npc end}
	linked.onInit()
	assert(#windows == 2 and windows[1].getDatabaseNode() ~= windows[2].getDatabaseNode())
	npcTraits.showincombat = 0
	watches[npc.path .. ".traits.combataction.showincombat:onUpdate"]({parent=npcTraits})
	assert(#windows == 1 and windows[1].getDatabaseNode() == npcAbility)
	linked.onClose()
	assert(not next(watches))
	print("PASS NPC abilities and shared Traits actions link independently into Combat")

	-- The GM's tracker lists actions on the combatant copy, including linked
	-- rows with the same name. It must not create or modify sheet records.
	do
		local ct = record("combattracker.list.id-44", {npc=true})
		local ability = DB.createChild(DB.createChild(ct, "abilities.abilitieslist"))
		ct["abilities.abilitieslist"] = ability.parent
		ability.name = "Trick"
		local link = DB.createChild(ability, "combataction")
		link.showincombat, link.gurpsactions = 1, {{type="effect",expression="Focus"}}
		local traits = DB.createChild(DB.createChild(ct, "traits"), "combataction")
		traits.showincombat, traits.gurpsactions = 1, {{type="gain",expression="2 HP"}}
		local actions = DB.createChild(ct, "combat.actionlist")
		ct["combat.actionlist"] = actions
		local direct, blank = DB.createChild(actions), DB.createChild(actions)
		direct.name, direct.gurpsactions = "Trick", {{type="damage",expression="1d cut"}, {type="gain",expression=""}}
		blank.name, blank.gurpsactions = "Draft", {}
		windows = {}
		linked.window, linked.includestandalone = windowFor(ct), true
		-- FG writes the step defaults before getWindows() includes the new row.
		local create, initialized = linked.createWindow, {}
		linked.createWindow = function(action)
			if action.parent == actions and not initialized[action] then
				initialized[action] = true
				local changed = watches[actions.path..".*.gurpsactions:onChildUpdate"]
				for _,step in ipairs(action.gurpsactions) do
					for _,key in ipairs({"duration", "idetails"}) do
						step[key] = 0
						changed({parent=action})
					end
				end
			end
			create(action)
		end
		linked.onInit()
		topClass = "combattracker_host"
		local seen = {}
		for _,w in ipairs(windows) do seen[w.getDatabaseNode()] = true end
		assert(#windows==3 and seen[direct] and seen[link] and seen[traits], "expected 3 unique rows, got "..#windows)
		assert(configured_steps.onFilter(windowFor(direct.gurpsactions[1])))
		assert(not configured_steps.onFilter(windowFor(direct.gurpsactions[2])))
		local oldSource, oldArrow, oldEditor = source, row.isteps, row.editor
		local filters, cards = 0, 0
		row.icons.applyFilter = function() filters=filters+1 end
		row.isteps, row.editor, source = control(), control(), direct
		ct_arrow.window, ct_arrow.getValue = row, row.isteps.getValue
		ct_arrow.onInit()
		row.onInit()
		assert(row.source_name.getValue()=="Trick" and not row.run.visible and not row.abilityroll.visible)
		assert(not row.editor.visible and row.icons.after=="isteps" and filters==1)
		row.isteps.setValue(1)
		ct_arrow.onValueChanged()
		assert(row.editor.visible)
		row.editor.subwindow = {list={applyFilter=function() cards=cards+1 end}}
		direct.name="Riposte"
		watches[direct.path..".name:onUpdate"]()
		assert(row.source_name.tooltip=="Riposte" and ability.name=="Trick")
		local oldCurrent=current
		current=direct.gurpsactions[1]
		current.parent={parent=direct}
		result=nil
		ActionsManager.performMultiAction=function(_,r,_,rolls) actor,result=r,rolls[1] end
		button.onButtonPress()
		ActionsManager.performMultiAction=multi
		current=oldCurrent
		assert(actor==ct and result.sWeapon=="Riposte" and result.sDamageType=="cut")
		direct.gurpsactions[2].expression="1 HP"
		watches[direct.path..".gurpsactions:onChildUpdate"]()
		assert(row.run.visible and row.run.after=="isteps" and row.icons.after=="run" and filters==2 and cards==1)
		assert(row.editor.visible)
		row.isteps.setValue(0)
		ct_arrow.onValueChanged()
		assert(not row.editor.visible and row.run.visible)
		row.onClose()
		source = link
		row.onInit()
		assert(row.run.visible and row.run.after=="isteps" and row.abilityroll.visible)
		assert(row.abilityroll.after=="run" and row.icons.after=="abilityroll")
		-- Fantasy Grounds still calls a closed row's handlers for the change that closed it.
		local removed = watches[link.path..".gurpsactions:onChildDeleted"]
		row.onClose()
		topClass = nil
		local closedFilters = filters
		removed()
		assert(filters==closedFilters and row.run.visible, "updated a closed row")
		fields.expression.left = nil
		fields.updateDisplay()
		assert(not fields.expression.left, "updated a step on a closed row")
		print("PASS removing the last step of a linked action leaves its closed row alone")
		row.isteps, row.editor, source = oldArrow, oldEditor, oldSource
		topClass = "charsheet"
		traits.showincombat=0
		watches[ct.path..".traits.combataction.showincombat:onUpdate"]({parent=traits})
		assert(#windows==2)
		local linkWindow = windows[1].getDatabaseNode()==link and windows[1] or windows[2]
		local hasConfiguredStep = aa.hasConfiguredStep
		aa.hasConfiguredStep = function(action)
			assert(action==direct or action==blank, "standalone edit scanned unrelated actions")
			return hasConfiguredStep(action)
		end
		direct.gurpsactions={}
		watches[actions.path..".*.gurpsactions:onChildDeleted"]({parent=direct})
		assert(#windows==1 and windows[1]==linkWindow)
		blank.gurpsactions={{type="roll", rolllist="attribute", rollref="HT", expression="HT"}}
		local changed = watches[actions.path..".*.gurpsactions:onChildUpdate"]
		changed({parent=blank})
		changed({parent=blank})
		assert(#windows==2 and windows[1]==linkWindow and windows[2].getDatabaseNode()==blank)
		assert(initialized[direct] and initialized[blank])
		linked.createWindow = create
		print("PASS NPC step defaults create one row per action on first display and later edits")
		aa.hasConfiguredStep = hasConfiguredStep
		print("PASS standalone tracker edits update only the affected action and preserve linked windows")
		table.remove(actions,2)
		watches[actions.path..":onChildDeleted"]()
		assert(#windows==1 and windows[1].getDatabaseNode()==link)
		link.showincombat=0
		watches[ct.path..".abilities.*.*.combataction.showincombat:onUpdate"]({parent=link})
		assert(#windows==0)
		linked.onClose()
		linked.includestandalone=nil
		assert(not next(watches))
		print("PASS compact NPC actions, Steps toggle, filtered cards, linked rolls and cleanup")
	end

	local function checkDropdown(owner, action, isTrait)
		local w = {getDatabaseNode = function() return owner end, iactions=arrow, actioneditor=control()}
		arrow.setVisible = function(b) arrow.visible = b end
		if owner == npc then w.traits_label = control() end
		local icons, panel = sheet_icons, w.actioneditor
		icons.self = icons
		controls(icons, "run icons opening opening_range")
		local left, filtered, bindings = nil, 0, 0
		icons.icons.setAnchor = function(_, _, _, _, n) left = n end
		icons.icons.applyFilter = function() filtered = filtered + 1 end
		panel.setValue = function(class, node)
			assert(node == action)
			if panel.subwindow == icons then icons.onClose() end
			bindings = bindings + 1
			panel.subwindow = class == "gurps_sheet_action_icons" and icons or {}
			panel.subwindow.getClass = function() return class end
			panel.subwindow.getDatabaseNode = function() return node end
			if panel.subwindow == icons then icons.onInit() end
		end
		arrow.window, value, locked = w, 0, true
		arrow.onInit()
		aa.updateSheetActions(w, true)
		assert(arrow.visible == (action ~= nil))
		assert(not panel.visible and bindings == 0 and value == 0)
		arrow.setValue(1)
		if not action then
			assert(not panel.visible and value == 0 and bindings == 0)
			assert(not DB.getChild(owner, "combataction"))
			locked = false
			return
		end
		assert(panel.visible and value == 1 and panel.subwindow == icons)
		assert(icons.run.visible == isTrait and icons.opening.visible == not isTrait and left == 25)
		assert(not icons.opening_range.visible)
		if not isTrait then
			icons.opening_range.setAnchoredWidth = function(n) icons.opening_range.width = n end
			for mode,offset in pairs({yard=80, table=150}) do
				action.rollrange = mode
				watches[action.path .. ".rollrange:onUpdate"]()
				assert(icons.opening_range.visible and icons.opening_range.value == RollRangeManager.getModeLabel(mode) and left == offset)
				assert(26 + icons.opening_range.width < offset, "the setting reaches under the step icons")
			end
			-- Range is something to show even without steps
			local steps = action.gurpsactions
			action.gurpsactions = {}
			assert(aa.updateSheetActions(w, true) and panel.visible and value == 1)
			action.rollrange = "unknown"
			watches[action.path .. ".rollrange:onUpdate"]()
			assert(not icons.opening_range.visible and left == 25)
			action.rollrange = nil
			assert(not aa.hasSheetSettings(action))
			action.gurpsactions = steps
			watches[action.path .. ".rollrange:onUpdate"]()
		end
		filtered = 0

		local original = action.gurpsactions
		local blank, manual = {type="gain", expression=" "}, {type="gain", expression="1 HP", condition="manual"}
		action.gurpsactions = {blank, manual}
		assert(not configured_steps.onFilter(windowFor(blank)))
		assert(configured_steps.onFilter(windowFor(manual)))
		watches[action.path .. ".gurpsactions:onChildUpdate"]()
		assert(left == (isTrait and 0 or 25) and not icons.run.visible and filtered == 1)
		arrow.setValue(0)
		action.gurpsactions = original
		watches[action.path .. ".gurpsactions:onChildUpdate"]()
		assert(not panel.visible and value == 0)
		arrow.setValue(1)
		assert(panel.visible and panel.subwindow == icons and bindings == 1)
		for _,state in ipairs({false, true, false}) do
			locked = state
			aa.updateSheetActions(w, locked)
			local expected = locked and "gurps_sheet_action_icons" or "gurps_sheet_action_editor"
			assert(value == 1 and panel.visible and panel.subwindow.getClass() == expected)
			assert(panel.subwindow.getDatabaseNode() == action)
		end
		assert(bindings == 4 and not next(watches))
		arrow.setValue(0)
		locked = true
		aa.updateSheetActions(w, true)
		assert(not panel.visible and value == 0 and bindings == 4)
		locked = false
	end
	checkDropdown(trait, source, true)
	for _,kind in ipairs({"skilllist", "powerlist", "otherlist"}) do
		local owner = ability(a, kind, "Check dropdown", 12)
		local action = DB.createChild(owner, "combataction")
		action.gurpsactions = {{type="gain", expression="1 HP", condition="manual"}}
		checkDropdown(owner, action, false)
	end
	checkDropdown(trick, npcAbility, false)
	checkDropdown(npc, npcTraits, true)
	checkDropdown(DB.createChild(traitList), nil, false)
	do
		local header, details, isTracker = combat_action_opening, opening_details, aa.isTrackerAction
		local owner = ability(a, "skilllist", "Fishing", 12)
		local action = DB.createChild(owner, "combataction")
		header.self, details.self = header, details
		controls(header, "title more")
		controls(details, "rollrange rollshared rollshared_label")
		header.getDatabaseNode = function() return action end
		details.getDatabaseNode = header.getDatabaseNode
		action.rollshared = 1
		details.onInit()
		local function check(event, visible)
			watches[action.path .. event]()
			assert(details.rollshared.visible == visible and details.rollshared_label.visible == visible and action.rollshared == 1, event)
		end
		assert(not details.rollshared.visible)
		for mode,visible in pairs({yard = true, table = true, [""] = false, unknown = false}) do
			action.rollrange = mode
			check(".rollrange:onUpdate", visible)
		end
		action.rollrange, action.gurpsactions = nil, {{type = "contest", contestkind = "attribute", expression = "HT"}}
		check(".gurpsactions:onChildAdded", true)
		assert(aa.getCheckTooltip(a, aa.getOpeningCheck(owner)):find("\rOne roll for all targets", 1, true))
		action.gurpsactions = {}
		check(".gurpsactions:onChildDeleted", false)
		assert(not aa.getCheckTooltip(a, aa.getOpeningCheck(owner)):find("One roll", 1, true))
		-- A linked row closes on the same event
		local top = topClass
		topClass = nil
		details.rollshared.visible = "closed"
		watches[action.path .. ".gurpsactions:onChildDeleted"]()
		assert(details.rollshared.visible == "closed")
		topClass = top
		details.onClose()
		-- A record in a module keeps its module after the field
		local getPath = DB.getPath
		DB.getPath = function(node, field)
			local path = getPath(node, field)
			return node == action and path .. "@Bestiary" or path
		end
		details.onInit()
		assert(watches[action.path .. ".rollrange@Bestiary:onUpdate"] and watches[action.path .. ".gurpsactions@Bestiary:onChildUpdate"])
		details.onClose()
		DB.getPath = getPath
		assert(not watches[action.path .. ".rollrange:onUpdate"] and not watches[action.path .. ".gurpsactions:onChildUpdate"])
		header.onInit()
		assert(header.title.value:find("Fishing", 1, true) and header.title.tooltip == header.title.value and header.more.value == 1)
		owner.name = "Angling"
		watches[owner.path .. ".name:onUpdate"]()
		assert(header.title.value:find("Angling", 1, true))
		header.onClose()
		assert(not watches[owner.path .. ".name:onUpdate"])
		for _,row in ipairs({{false, false, false}, {true, false, true}, {false, true, true}}) do
			aa.isTrackerAction = function() return row[2] end
			details.onLockModeChanged(row[1])
			assert(details.rollrange.readonly == row[3] and details.rollshared.readonly == row[3])
		end
		aa.isTrackerAction = isTracker
		for _,row in ipairs({{action, true}, {group, false}, {npcTraits, false}}) do
			opening_control.window = {getDatabaseNode = function() return row[1] end}
			opening_control.setVisible = function(b) opening_control.visible = b end
			opening_control.onInit()
			assert(opening_control.visible == row[2])
		end
		print("PASS the Opening roll row follows the ability's name, locks with the sheet and stays off standalone and Traits actions")
	end
	print("PASS PC and NPC dropdowns retain expansion and switch between locked icons and unlocked editors")

end

do
	local details, panel = spell_details_control, spell_details
	local open, bindings = false, 0
	details.isVisible = function() return open end
	details.window = {idetails = {getValue = function() return open and 1 or 0 end}}
	details.subwindow = panel
	panel.self, panel.parentcontrol = panel, details
	panel.getDatabaseNode = function() return spell end
	controls(panel, "page college resist costmaintain duration time actioneditor")
	panel.actioneditor.setValue = function(class, action)
		assert(action == DB.getChild(spell, "combataction"))
		assert(class == (locked and "gurps_sheet_action_icons" or "gurps_sheet_action_editor"))
		bindings = bindings + 1
		panel.actioneditor.subwindow = {getClass=function() return class end, getDatabaseNode=function() return action end}
	end
	panel.onInit()
	assert(bindings == 0)
	open = true
	details.onVisibilityChanged()
	assert(panel.actioneditor.visible and bindings == 1)
	open = false
	details.onVisibilityChanged()
	open = true
	details.onVisibilityChanged()
	assert(bindings == 1)
	panel.actioneditor.subwindow = nil
	panel.onInit()
	assert(bindings == 2)
	locked = true
	panel.onLockModeChanged(true)
	details.onVisibilityChanged()
	assert(panel.actioneditor.visible and open and bindings == 3)
	open = false
	details.onVisibilityChanged()
	panel.onLockModeChanged(true)
	assert(bindings == 3)
	open = true
	details.onVisibilityChanged()
	assert(panel.actioneditor.subwindow.getClass() == "gurps_sheet_action_icons" and bindings == 3)
	locked = false
	panel.onLockModeChanged(false)
	assert(panel.actioneditor.visible and bindings == 4)
	print("PASS the spell Details arrow shows compact steps when locked and the full editor when unlocked")
end

do
	local w, events = sheet_row, {}
	w.self = w
	controls(w, "name points idelete")
	DB.addHandler = function(path, event, fn) events[path .. ":" .. event] = fn end
	DB.removeHandler = function(path, event, fn)
		assert(events[path .. ":" .. event] == fn)
		events[path .. ":" .. event] = nil
	end
	for _,kind in ipairs({"trait", "skilllist", "powerlist", "otherlist", "spelllist", "abilitieslist"}) do
		local actor = kind == "abilitieslist" and record("npc.id-empty", {npc=true}) or a
		local owner = kind == "trait" and DB.createChild(DB.createChild(a, "traits.adslist")) or ability(actor, kind, "Empty", 12)
		if kind == "abilitieslist" then w.points, w.level = nil, control() end
		local arrow, panel = control(), control()
		w.getDatabaseNode = function() return owner end
		w.iactions, w.actioneditor, w.idetails, w.details = nil, nil, nil, nil
		if kind == "spelllist" then
			w.idetails, w.details = arrow, panel
			owner.class, owner.type, owner.time = "Regular", "IQ", "  "
		else
			w.iactions, w.actioneditor = arrow, panel
			owner.page = "A page outside Spell Details"
		end
		arrow.setValue = function(v) arrow.value = v; panel.setVisible(v == 1) end
		locked = true
		w.onInit()
		assert(not arrow.visible and not DB.getChild(owner, "combataction"))
		assert((w.points or w.level).readonly)
		locked = false
		w.onLockModeChanged(false)
		assert(arrow.visible and not DB.getChild(owner, "combataction"))
		assert(not (w.points or w.level).readonly)
		arrow.setValue(1)
		locked = true
		w.onLockModeChanged(true)
		assert(not arrow.visible and not panel.visible and arrow.value == 0)
		local changed = events[owner.path .. ":onChildUpdate"]
		if kind == "spelllist" then
			for _,field in ipairs({"page","college","resist","costmaintain","duration","time"}) do
				owner[field] = "x"
				changed()
				assert(arrow.visible and not DB.getChild(owner, "combataction"))
				owner[field] = nil
				events[owner.path .. ":onChildDeleted"]()
				assert(not arrow.visible)
			end
		end
		local action = DB.createChild(owner, "combataction")
		action.gurpsactions = {{type="gain", expression=" "}}
		changed()
		assert(not arrow.visible)
		action.gurpsactions[1] = {type="roll", rolllist="attribute", rollref="HT", expression="HT", condition="manual"}
		changed()
		assert(arrow.visible)
		arrow.setValue(1)
		action.gurpsactions = {}
		if kind == "spelllist" then owner.duration = "1 min" end
		events[action.path .. ".gurpsactions:onChildDeleted"]()
		if kind == "spelllist" then
			assert(arrow.visible and panel.visible)
			owner.duration = " "
			changed()
		end
		assert(not arrow.visible and not panel.visible and arrow.value == 0)
		w.onClose()
		assert(not next(events))
	end
	print("PASS PC and NPC ability arrows while editing, locked action steps, spell details, live removal and cleanup")

	local main = npc_main
	local owner = record("npc.id-traits", {npc=true})
	main.self, main.getDatabaseNode = main, function() return owner end
	controls(main, "pts type divider1 strength dexterity intelligence health hitpoints will perception fatiguepoints")
	controls(main, "basicspeed move sizemodifier reach swing thrust reactionmodifiers traits traits_label iactions actioneditor")
	WindowManager.getAnyControlVisible = function(win, keys)
		for _,key in ipairs(keys) do if win[key].isVisible() then return true end end
		return false
	end
	local arrow = main.iactions
	arrow.setValue = function(value) arrow.value = value; main.actioneditor.setVisible(value == 1) end
	main.onInit()
	assert(not arrow.visible and not main.traits_label.visible and not DB.getChild(owner, "traits"))
	local traits = DB.createChild(owner, "traits")
	local changed = events[traits.path .. ":onChildUpdate"]
	traits.description = "Night Vision"
	main.traits.setVisible(true)
	changed()
	assert(not arrow.visible and main.traits_label.visible and not DB.getChild(traits, "combataction"))
	main.onLockModeChanged(false)
	assert(arrow.visible and not main.traits.readonly)
	local action = DB.createChild(traits, "combataction")
	action.gurpsactions = {{type="gain", expression=" "}}
	arrow.setValue(1)
	main.onLockModeChanged(true)
	assert(not arrow.visible and not main.actioneditor.visible and main.traits_label.visible)
	assert(traits.description == "Night Vision" and main.traits.readonly)
	main.traits.setVisible(false)
	traits.description = ""
	action.gurpsactions[1].expression = "1 HP"
	changed()
	assert(arrow.visible and main.traits_label.visible)
	arrow.setValue(1)
	action.gurpsactions = {}
	events[action.path .. ".gurpsactions:onChildDeleted"]()
	assert(not arrow.visible and not main.actioneditor.visible and not main.traits_label.visible)
	main.onClose()
	assert(not next(events))
	print("PASS NPC Traits text, heading and action arrow visibility, lock changes and last-step removal")
end
