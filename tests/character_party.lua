-- Exercise the native party roster and power action registry with in-memory records.
local function noop() end
local function identity(v) return v end
Session = { IsHost = false }
Input = { isControlPressed = function() return false end }
Interface = { getString = identity }
OptionsManager = { isOption = function() return false end }
CombatManager.isCTHidden = function() return false end
CombatManager.isTrackerCT = function() return false end
DiceRollManager.resolveAction = noop
DiceRollManager.getActorDiceSkin = noop
local handlers, messages, tabs = {}, {}, {}
OOBManager = { registerOOBMsgHandler = function(key, fn) handlers[key] = fn end }
WindowTabManager = { registerTab = function(key, data) tabs[key] = data end }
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
	getPath = function(node) return node.path end,
	findNode = function(path) return nodes[path] end,
	getChildList = function(node, field)
		if node == PartyManager.PS_LIST then return roster end
		return node[field] or {}
	end,
	getChild = function(node, key)
		assert(key == "...")
		return node.parent.parent
	end,
	createNode = function(path) return nodes[path] or record(path, {}) end,
	isPublic = function(node) return node.public end,
	setPublic = function(node, value) node.public = value end,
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
	resolveActor = function(v)
		local node = nodes[v] or v
		if type(node) == "table" and node.pc then return node end
	end,
	getCreatureNode = identity,
	getCreatureNodeName = DB.getPath,
	getCTNode = identity,
	resolveDisplayName = DB.getName,
}
local a = record("charsheet.id-1", { pc = true, ["attributes.perception"] = 13 })
local b = record("charsheet.id-2", { pc = true, ["attributes.perception"] = 9 })
roster = { {link = a.path}, {link = b.path}, {link = "charsheet.missing"} }
local ps, aa = PartyManagerGURPS4e, AbilityActionsGURPS4e
ps.onInit()
ps.rollParty("Per", true)
assert(not next(tabs) and not ps.getPrivateNode(roster[1]) and not nodes.gurpsgm)
EffectVarManager.onInit()
Session.IsHost = true
ps.onInit()
assert(tabs.partysheet_host.sClass == "ps_gurps" and not tabs.partysheet_client)
record("gurpsgm", {public = true})
local private = ps.getPrivateNode(roster[1])
assert(private.path == "gurpsgm.id-1" and nodes.gurpsgm.public == false)
private.notes = "Secret"
assert(ps.getPrivateNode({link = a.path}).notes == "Secret")
assert(not a.notes and not roster[1].notes and not ps.getPrivateNode(roster[2]).notes)
assert(not ps.getPrivateNode(roster[3]))
print("PASS GM-only tab, private records and relinking")

aa.onInit()
ActionAbility.onInit()
ActionHeal.onInit()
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
assert(not aa.addAction(spell, "heal"))
spell.locked = false
local heal = aa.addAction(spell, "heal")
local effect = aa.addAction(spell, "effect")
local damage = aa.addAction(spell, "damage")
assert(spell.actionready == 1 and heal ~= effect and heal ~= damage)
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
local readyButton = RollableManager.getKind({rollable_button_prepared = true})
readyButton.roll("drag", nil, skill, a)
assert(dispatched.ability.sKind == "SKILL" and dispatched.ability.sAbilityNode == skill.path)
ActionsManager.performMultiAction = multi
assert(dispatched.heal.sWeapon == "Restore" and dispatched.heal.sPool == "FP")
assert(dispatched.effect.nMod == 3 and dispatched.effect.sDesc:find("Focus", 1, true))
assert(#dispatched.damage.aDice == 2 and dispatched.damage.sDamageType == "burn")
print("PASS reusable checks, healing, damage and timed effects through CoreRPG")

local flat = ActionHeal.getRoll("Restore", "", "3")
assert(flat.sPool == "HP" and ActionHeal.getHealText(flat) == "3 HP")
assert(not ActionHeal.getRoll("Restore", "", "nonsense"))
assert(ActionHeal.getHealText(dispatched.heal) == "1d+1 FP")
local effects = EffectManagerGURPS4e
effects.getEffectComps = function(actor, tag, filters, other, extra)
	if tag == "HEAL" then
		assert(actor == a and filters[1] == "fp" and filters[2] == "Restore")
		assert(other == b or extra.bIgnoreExpire)
		return { {mod = 2} }
	elseif tag == "@HEAL" then
		assert(actor == b and other == a)
		local _, amount = effects.splitEffectAmount("@HEAL: /2 fp")
		return {amount}
	end
	return {}
end
assert(power.getActionTooltip(heal))
local roll = dispatched.heal
assert(roll.nMod == 1 and not roll.bPreview)
ActionsManager.applyModifiers(a, b, roll)
assert(roll.nMod == 3 and roll.nMultiplier == 0.5)
roll.nTotal, roll.bSecret = 9, true
assert(ActionHeal.getHealTotal(roll) == 4)
Utility = { getDiceTotal = function() return 6 end }
ActionsManager.createActionMessage = function(_, r) return {text = r.sDesc, secret = r.bSecret} end
Comm.deliverChatMessage = function(message)
	assert(message.secret and message.diemodifier == -2)
end
local resolveHeal = ActionsManager.getResultHandler("heal")
resolveHeal(a, nil, roll)
assert(#messages == 0)
resolveHeal(a, b, roll)
local msg = messages[1]
assert(msg.nHeal == "4" and msg.sTargetNode == b.path and msg.sPrivateResult == "1")
local apply = handlers[msg.type]
local applied, dead = 0, false
ActionInjuryRoll.isDead = function() return dead end
ActionInjuryRoll.deliverMessage = function(_, _, secret) assert(secret) end
InjuryManagerGURPS4e.getCurrentInjury = function() return 2 end
InjuryManagerGURPS4e.applyInjury = function(_, actor, pool, delta, label, _, secret)
	assert(actor == b and pool == "FP" and delta == -2 and label == "Restore" and secret)
	applied = applied + 1
end
Session.IsHost = false
apply(msg)
Session.IsHost = true
assert(applied == 0)
apply(msg)
dead = true
apply(msg)
dead = false
msg.sPool = "other"
apply(msg)
msg.sPool, msg.nHeal = "FP", "-1"
apply(msg)
assert(applied == 1)
OptionsManager.isOption = function(key, value) return key == "REVL" and value == "off" end
ActionHeal.notifyApplyHeal(b, flat, 3)
assert(messages[2].sPrivateResult == "1", "GM-only roll disclosed the applied amount")
OptionsManager.isOption = function() return false end
print("PASS healing previews, recipient modifiers, caps, privacy and host validation")

local checks = {}
ActionsManagerGURPS4e.onInit()
ActionInjuryRoll.isCombatant = function() return false end
ActionsManager.roll = function(actor, _, r)
	assert(not r.bPreview)
	table.insert(checks, r)
end
effects.getEffectComps = function(actor, tag)
	if actor == a and tag == "PER" then return { {mod = 2} } end
	return {}
end
assert(ps.getPreview(a, " Perception ") == "15")
assert(ps.getPreview(b, "Per") == "9")
assert(ps.getRoll(a, " stealth ").sAbilityNode == skill.path)
assert(not ps.getRoll(b, "stealth") and not ps.getRoll(a, "stea"))
ModifierStack.setFreeAdjustment(3)
ps.rollParty("per", true)
assert(#checks == 2 and checks[1].bSecret and checks[2].bSecret)
assert(checks[1].nMod == 5 and checks[2].nMod == 3)
assert(not ModifierManager.isLocked() and ModifierStack.getSum() == 0)
ps.rollParty("STEALTH", false)
assert(#checks == 3 and not checks[3].bSecret and checks[3].sAbilityNode == skill.path)
ability(a, "skilllist", "Stealth", 12)
assert(ps.getPreview(a, "Stealth") == "gurps_party_ambiguous")
ModifierStack.setFreeAdjustment(2)
ps.rollParty("Stealth", false)
assert(#checks == 3 and ModifierStack.getSum() == 2 and not ModifierManager.isLocked())
effects.getEffectComps = function() return { {bDisabled = true} } end
local skipped = 0
DisabledRollManagerGURPS4e.outputNotice = function(_, _, _, secret)
	assert(secret)
	skipped = skipped + 1
end
assert(ps.getPreview(a, "Per") == "roll_tooltip_disabled")
ps.rollParty("Per", true)
assert(skipped == 2 and #checks == 3 and ModifierStack.getSum() == 2)
print("PASS party checks, actor effects, shared modifiers, missing and ambiguous skills")

-- One party member waits for consciousness while the second rolls immediately.
effects.getEffectComps = function() return {} end
local cm = ConsciousnessManagerGURPS4e
local waitID
ActionInjuryRoll.isCombatant = function(actor) return actor == a end
ActionInjuryRoll.isInScope = function() return true end
cm.getActiveEffect = function() return {} end
cm.applyAction = function(_, _, id) waitID = id end
ps.rollParty("Per", false)
assert(waitID and #checks == 4 and checks[4].nMod == 2)
ModifierStack.setFreeAdjustment(5)
cm.resumeAction(waitID, true)
assert(#checks == 5 and checks[5].nMod == 2, "held party check lost its original modifier")
assert(ModifierStack.getSum() == 5, "held party check spent a later modifier")
print("PASS deferred party member keeps the shared modifier")

local view, filter = combat_contents, combat_equipment_filter
local mode, locked, shown, callbacks = "", false, false, 0
WindowManager = { getWindowReadOnlyState = function() return locked end }
view.self, view.getDatabaseNode = view, function() return a end
view.meleecombat, view.rangedcombat, view.defenses = {setVisible = noop}, {setVisible = noop}, {setVisible = noop}
DB.addHandler = function() callbacks = callbacks + 1 end
DB.removeHandler = function() callbacks = callbacks - 1 end
view.onInit() -- NPCs use the same script without the PC controls.
view.onClose()
assert(callbacks == 0)
view.actionmode = {getValue = function() return mode end}
view.modehint = {setValue = noop}
view.quickactions = {
	setVisible = function(v) shown = v end,
	setValue = function(class, node)
		assert(class == "gurps_quick_actions" and node == a)
		view.quickactions.subwindow = {updateMode = noop}
	end,
}
filter.window = {parentcontrol = {window = view}}
local hidden = {getDatabaseNode = function() return {isHidden = 1} end}
quick_actions.parentcontrol = {window = view}
ready_ability.windowlist = {window = quick_actions}
view.onInit()
assert(not shown and not view.quickactions.subwindow and filter.onFilter(hidden))
mode = "prepare"
view.updateMode()
assert(shown and filter.onFilter(hidden) and ready_ability.canEdit())
locked = true
assert(not ready_ability.canEdit())
locked, mode = false, "combat"
view.updateMode()
assert(shown and not filter.onFilter(hidden) and not ready_ability.canEdit())
assert(filter.onFilter({getDatabaseNode = function() return {} end}))
mode = ""
view.updateMode()
assert(not shown and filter.onFilter(hidden) and callbacks == 1)
view.onClose()
assert(callbacks == 0)
print("PASS NPC compatibility, view changes, editing and equipment filters")

local function control()
	local c = { setReadOnly = noop, setAnchor = noop, setTooltipText = noop, setIcons = noop, setValue = noop }
	c.setVisible = function(visible) c.visible = visible end
	return c
end
local row, child = ready_ability, ability_action
row.self, child.self = row, child
row.getDatabaseNode = function() return spell end
child.getDatabaseNode = function() return heal end
child.windowlist = {window = row}
row.actions = {getWindows = function() return {child} end}
for _,key in ipairs({"actionready", "seqenabled", "settings", "run", "name", "add_heal", "add_effect", "add_damage"}) do
	row[key] = control()
end
for _,key in ipairs({"kind", "execute", "expression", "duration", "seqwhen", "idelete"}) do
	child[key] = control()
end
row.seqenabled.getValue = function() return spell.seqenabled or 0 end
row.actionready.getValue = function() return spell.actionready or 0 end
row.settings.setValue = function(class, node)
	assert(class == "gurps_sequence_settings" and node == spell)
	row.settings.subwindow = {}
end
mode = "prepare"
row.updateMode()
assert(not row.settings.subwindow and row.seqenabled.visible and not child.seqwhen.visible)
spell.seqenabled = 1
row.updateMode()
assert(row.settings.visible and child.seqwhen.visible and not row.run.visible)
mode = "combat"
row.updateMode()
assert(row.run.visible and not row.settings.visible and not child.seqwhen.visible and not child.idelete.visible)
spell.seqenabled = 0
row.updateMode()
assert(not row.run.visible)
print("PASS sequence opt-in, lazy settings and Combat controls")

spell.seqenabled = 1
for _,readOnly in ipairs({true, false}) do
	locked = readOnly
	for _,current in ipairs({"prepare", "combat", ""}) do
		mode = current
		for _,ready in ipairs({0, 1}) do
			spell.actionready = ready
			row.updateMode()
			assert(row.run.visible == (current == "combat" and ready == 1))
			assert(row.settings.visible == (current == "prepare" and not locked))
		end
	end
end
print("PASS Run is restricted to prepared Combat rows regardless of sheet lock")
