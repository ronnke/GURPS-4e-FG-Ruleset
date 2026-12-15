-- Real CoreRPG dispatch, queue and completion handling, with controlled dice and OOB delivery.
local function noop() end
local function identity(x) return x end
local function no() return false end
local function yes() return true end
Session = {IsHost = false, UserName = "GM"}
Interface = {getString = identity}
Input = {isControlPressed = no, isShiftPressed = no}
OptionsManager = {isOption = no}
Utility = {encodeJSON = identity, decodeJSON = identity, getDiceTotal = function() return 0 end}
local handlers, outgoing, warnings, thrown, records = {}, {}, {}, {}, {}
OOBManager = {registerOOBMsgHandler = function(k, fn) handlers[k] = fn end}
Comm = {
	registerSlashHandler = noop,
	deliverOOBMessage = function(msg, recipient)
		table.insert(outgoing, {msg = msg, recipient = recipient})
	end,
}
ChatManager = {SystemMessage = function(s) table.insert(warnings, s) end}
local dbHandlers = {}
local function node(path, fields)
	fields.path = path
	records[path] = fields
	local added = dbHandlers[CombatManager.CT_LIST .. ":onChildAdded"]
	if added and path:match("^combattracker%.list%.[^.]+$") then
		added(nil, fields)
	end
	return fields
end
local pc = node("charsheet.id-1", {owner = "Pat"})
local a = node("combattracker.list.id-2", {["attributes.will"] = 12})
local b = node("combattracker.list.id-3", {["attributes.will"] = 14})
pc.ct = "combattracker.list.id-1"
node(pc.ct, {actor = pc})
local list = node(pc.path .. ".abilities.spelllist", {parent = pc})
local spell = node(list.path .. ".id-1", {name = "Restore", level = 13, parent = list})
local pool = {name = "Mana", resource_level = 7, min_level = 1}
pc["traits.resourcelist"] = {pool}
local heal = {path = "id-1", type = "heal", expression = "2 HP", seqwhen = "success"}
local effect = {path = "id-2", type = "effect", expression = "Light; PER: 1", duration = 3, seqwhen = "either"}
local fail = {path = "id-3", type = "effect", expression = "Dazed", seqwhen = "failure"}
local manual = {path = "id-4", type = "heal", expression = "1d"}
spell.gurpsactions = {effect, fail, manual, heal}
DB = {
	getPath = function(v, key)
		local path = type(v) == "string" and v or v.path
		return key and path .. "." .. key or path
	end,
	addHandler = function(path, event, fn) dbHandlers[path .. ":" .. event] = fn end,
	getChildren = function(path)
		assert(path == CombatManager.CT_LIST)
		return {records[pc.ct], a, b}
	end,
	findNode = function(path) return records[path] end,
	getName = function(v) return v.path:match("[^.]+$") end,
	getParent = function(v) return v.parent end,
	getValue = function(v, key, default) return v[key] or default end,
	setValue = function(v, key, _, value)
		v[key] = value
		local changed = dbHandlers[CombatManager.CT_COMBATANT_PATH .. "." .. key .. ":onUpdate"]
		if changed then changed({parent = v}) end
	end,
	getChildList = function(v, key)
		local result = {}
		for i,value in ipairs(v[key] or {}) do result[i] = value end
		return result
	end,
	getOwner = function(v) return v.owner end,
	isOwner = yes,
}
local nativeActor = ActorManager
ActorManager = {
	getOwner = ActorManager.getOwner, isOwner = ActorManager.isOwner,
	getCreatureNodeName = function(v) return v and v.path or "" end,
	getCreatureNode = identity,
	getCTNode = function(v) return DB.findNode(ActorManager.getCTNodeName(v)) end,
	getCTNodeName = function(v) return v and (v.ct or v.path) or "" end,
	resolveActor = function(v)
		if type(v) == "string" then
			local record = records[v]
			return record and (record.actor or record)
		end
		if v == pc or v == a or v == b then return v end
	end,
	isEqual = function(x,y) return x == y end,
	isPC = yes,
}
local targets = {a, b}
TargetingManager = {getFullTargets = function() return targets end}
CombatManager.isTrackerCT = no
CombatManager.isCTHidden = function(v) return v and v.hidden end
ActionInjuryRoll.isCombatant = no
ActionInjuryRoll.getActiveOwner = function(v) return v.owner end
DiceRollManager.resolveAction = noop
DiceRollManager.getActorDiceSkin = noop
EffectManagerGURPS4e.getEffectComps = function() return {} end
EffectVarManager.onInit()
Session.IsHost = true
local seq, resist = AbilitySequenceGURPS4e, ResistanceManagerGURPS4e
local core = ActionsPerformManager
local after = 0
GameManager.setMultiKeyFunction("onActionPostResolve", "ability", function() after = after + 1 end)
GameManager.setFunction("onActionGetRoll", function(_, _, entry) return entry.other end)
ActionAbility.onInit()
ActionHeal.onInit()
ActionDamage.onInit()
ActionsManagerGURPS4e.onInit()
local uses = 0
PowerManagerCore.registerPowerHandlers({fnUsePower=function() uses = uses + 1 end})
PowerActionManagerCore.registerActionType("heal", {fnExtension=function() return "retained" end})
AbilityActionsGURPS4e.onInit()
PowerManagerCore.usePower(spell)
assert(uses == 1 and PowerManagerCore.getPowerActionsPath() == "actions")
CombatManager.initTrackers()
core.onInit()
seq.onInit()
resist.onInit()
assert(GameManager.callFunction("onActionGetRoll", pc, {}, {other = 7}) == 7)
local nativeRoll = ActionsManager.roll
ActionsManager.roll = function(actor, selected, roll)
	table.insert(thrown, {actor = actor, targets = selected, roll = roll})
end
-- Enable real result handlers selectively when testing delivery.
local results = {}
ActionAbility.onRoll = noop
for _,kind in ipairs({"ability", "heal", "damage", "effect"}) do
	ActionsManager.registerResultHandler(kind, function(...)
		if results[kind] then return results[kind](...) end
	end)
end
seq.onTabletopInit()
local function deliver()
	local nextMsg = table.remove(outgoing, 1)
	assert(nextMsg, "expected a network message")
	handlers[nextMsg.msg.type](nextMsg.msg)
	return nextMsg.msg
end
local function step(kind, expectedActor, nDice)
	local t = table.remove(thrown, 1)
	assert(t and t.roll.sType == kind, "expected " .. kind .. ", got " .. (t and t.roll.sType or "nothing"))
	assert(t.actor == expectedActor)
	local roll = t.roll
	roll.nTotal = (nDice or 0) + roll.nMod
	if #(t.targets or {}) == 0 then
		ActionsManager.resolveAction(t.actor, nil, roll)
	else
		for _,target in ipairs(t.targets) do
			ActionsManager.resolveAction(t.actor, target, roll)
		end
	end
	return t
end
local function flush()
	while #outgoing > 0 do deliver() end
end
local function idle()
	assert(not core.peekActorActionQueueData(pc) and #thrown == 0 and #outgoing == 0)
	assert(not ModifierManager.isLocked() and not EffectManager.isDelayedUpdate())
end

seq.start(spell)
idle()
ActionsManager.performAction(nil, pc, AbilityActionsGURPS4e.getCheck(spell))
step("ability", pc, 10)
flush()
assert(after == 1)
idle()
spell.seqenabled, spell.seqpool, spell.seqcost, spell.seqfailcost = 1, " mana ", 3, 1
ModifierStack.setFreeAdjustment(2)
seq.start(spell)
targets = {b} -- selection changes in flight must not redirect the actions
local cast = step("ability", pc, 14)
assert(after == 2 and pool.resource_level == 4 and #thrown == 2)
seq.onCheck(pc, cast.roll)
assert(pool.resource_level == 4 and #thrown == 2)
flush()
assert(step("heal", pc).targets[1] == a)
flush()
assert(#thrown == 1)
assert(step("heal", pc).targets[1] == b)
flush()
local linked = step("effect", pc)
assert(linked.roll.nMod == 3 and #linked.targets == 2)
flush()
idle()
print("PASS opt-in sequences, target snapshots, native queue, chained hooks and one cost per cast")

local function removeCT(target)
	local path = ActorManager.getCTNodeName(target)
	CombatManager.onDeleteCombatantEvent({path = path})
	records[path] = nil
	CombatManager.onPostDeleteCombatantEvent()
end

do
	targets, pool.resource_level = {a}, 7
	seq.start(spell)
	removeCT(a)
	node(a.path, {})
	step("ability", pc, 8)
	flush()
	assert(pool.resource_level == 7 and #thrown == 0, "a replacement inherited the initial check")
	idle()
	node(a.path, a)

	-- A has already failed and left the pending list when it is removed.
	targets, spell.seqresist = {a,b}, "WILL"
	for _,otherRoll in ipairs({6,16}) do
		seq.start(spell)
		step("ability", pc, 8)
		flush()
		step("resistance", a, 16)
		flush()
		removeCT(a)
		node(a.path, {})
		step("resistance", b, otherRoll)
		flush()
		if otherRoll == 16 then
			assert(pool.resource_level == 4 and step("heal", pc).targets[1] == b)
			flush()
			local result = step("effect", pc)
			assert(#result.targets == 1 and result.targets[1] == b)
			flush()
		else
			assert(pool.resource_level == 7)
		end
		idle()
		node(a.path, a)
	end
	spell.seqresist = ""
	print("PASS target identity survives the initial check and staggered resistance before payment")
end

do
	-- Hold the player's BEGIN message until after the GM edits the tracker.
	local oldActions = spell.gurpsactions
	spell.gurpsactions = {heal}
	local function delayed(selected, change, expected, tower)
		targets, pool.resource_level = selected, 7
		Session.IsHost, Session.UserName = false, "Pat"
		seq.start(spell)
		Session.IsHost, Session.UserName = true, "GM"
		change(outgoing[1].msg)
		assert(deliver().type == "gurpssequencebegin")
		if tower then
			thrown[1].roll.bTower = true
		else
			Session.IsHost, Session.UserName = false, "Pat"
		end
		step("ability", pc, 9)
		Session.IsHost, Session.UserName = true, "GM"
		flush()
		if expected then
			local linked = step("heal", pc)
			assert(#linked.targets == 1 and linked.targets[1] == expected and pool.resource_level == 4)
			flush()
		else
			assert(pool.resource_level == 7, "stale selection spent Mana before BEGIN delivery")
		end
		idle()
	end
	for _,tower in ipairs({false, true}) do
		local replacement
		local function replace()
			removeCT(a)
			replacement = node(a.path, {gurpscombatantid = a.gurpscombatantid})
			local fresh = replacement.gurpscombatantid
			assert(fresh and fresh ~= a.gurpscombatantid)
			-- A record copy after node creation must not restore the old ID.
			DB.setValue(replacement, "gurpscombatantid", "string", a.gurpscombatantid)
			assert(replacement.gurpscombatantid == fresh)
		end
		delayed({a}, replace, nil, tower)
		delayed({replacement}, noop, replacement, tower)
		removeCT(replacement)
		node(a.path, a)
		delayed({a,b}, replace, b, tower)
		removeCT(replacement)
		node(a.path, a)
		delayed({b}, function()
			removeCT(pc)
			node(pc.ct, {actor = pc})
		end, nil, tower)
	end
	print("PASS delayed player and tower starts reject replaced casters and retain only original targets")
	delayed({a}, function(msg) msg.sSourceID = nil end)
	delayed({a}, function(msg) msg.sTargetIDs = nil end)
	delayed({a,b}, function(msg) msg.sTargetIDs = b.gurpscombatantid end)
	delayed({pc}, function(msg) msg.sTargetIDs = a.gurpscombatantid end)
	local saved = a.gurpscombatantid
	Session.IsHost, Session.UserName = false, "Pat"
	targets, a.gurpscombatantid = {a,b}, nil
	seq.start(spell)
	assert(warnings[#warnings] == "gurps_sequence_sync" and pool.resource_level == 7)
	idle()
	a.gurpscombatantid = saved
	Session.IsHost, Session.UserName = true, "GM"
	delayed({pc}, noop, pc)
	print("PASS unsynced, missing and mismatched identities cannot start linked actions or spend resources")
	spell.gurpsactions = oldActions
end

do
	-- Record client intent before a local result or a GM tower result arrives.
	for _,tower in ipairs({false, true}) do
		targets, pool.resource_level = {a}, 7
		Session.IsHost, Session.UserName = false, "Pat"
		seq.start(spell)
		Session.IsHost, Session.UserName = true, "GM"
		local begin = deliver()
		assert(begin.type == "gurpssequencebegin")
		removeCT(a)
		node(a.path, {})
		seq.handleBegin(begin) -- retransmission cannot refresh the target
		if tower then
			thrown[1].roll.bTower = true
		else
			Session.IsHost, Session.UserName = false, "Pat"
		end
		step("ability", pc, 9)
		Session.IsHost, Session.UserName = true, "GM"
		flush()
		assert(pool.resource_level == 7)
		idle()
		node(a.path, a)
	end
	pool.resource_level = 4
	print("PASS client and tower results use the host's original target identities")
end

do
	local oldActions = spell.gurpsactions
	local actions, injury = ActionsManagerGURPS4e, InjuryManagerGURPS4e
	local oldMessage, oldOutput, oldRoll = actions.createActionMessage, actions.outputRollMessage, Utility.getDiceTotal
	local oldHeal, oldDamage, oldDead = injury.applyHealing, injury.queueDamageEntry, ActionInjuryRoll.isDead
	local oldName, oldFaction = ActorManager.resolveDisplayName, ActorManager.isFaction
	local applied, reported = {}, 0
	actions.createActionMessage = function() return {text="test"} end
	actions.outputRollMessage = function() reported = reported + 1 end
	ActorManager.resolveDisplayName = function() return "target" end
	ActorManager.isFaction, ActionInjuryRoll.isDead = yes, no
	Utility.getDiceTotal = function() return 4 end
	injury.applyHealing = function(target, _, n) assert(n == 4); table.insert(applied, target) end
	injury.queueDamageEntry = function(_, target) table.insert(applied, target) end
	results.heal, results.damage = ActionHeal.onRoll, ActionDamage.onRoll
	local function cast(target)
		targets = {target}
		seq.start(spell)
		step("ability", pc, 8)
		flush()
		local old = table.remove(thrown, 1)
		local encoded = ActionsManager.buildThrow(pc, old.targets, old.roll, true)
		return function()
			local source, recipients = ActionsManager.decodeActors({
				getShortcutList=function() return encoded.shortcuts end, getMetaDataList=function() return {} end,
			})
			ActionsManager.handleResolution(old.roll, source, recipients)
		end
	end
	spell.seqcost, heal.expression = 0, "1d HP"
	local victim = node("charsheet.id-8", {ct="combattracker.list.id-8"})
	node(victim.ct, {actor = victim})
	spell.gurpsactions = {heal}
	local land = cast(victim)
	removeCT(victim)
	victim.ct = ""
	land()
	flush()
	assert(#applied == 0 and reported == 0, "removed PC received a late heal")
	idle()
	print("PASS a removed PC's surviving sheet is excluded at dice resolution")

	for _,action in ipairs({heal, {path="id-0", type="damage", expression="1d burn", seqwhen="success"}}) do
		spell.gurpsactions = {action}
		local before, chat = #applied, reported
		land = cast(a)
		removeCT(a)
		node(a.path, {})
		land()
		flush()
		assert(#applied == before and reported == chat, "late result reached a replacement")
		idle()
		node(a.path, a)
		land = cast(a)
		land()
		assert(reported == chat + 1 and #outgoing > 0)
		removeCT(a)
		node(a.path, {})
		flush()
		assert(#applied == before, "delayed apply message reached a replacement")
		idle()
		node(a.path, a)
		land = cast(b)
		land()
		land()
		flush()
		assert(#applied == before + 1 and applied[#applied] == b)
		idle()
	end
	print("PASS linked healing and damage reject late rolls, duplicates and stale apply messages")
	local oldAdd, oldCT = EffectManager.addEffectByTable, ActorManager.hasCT
	local effects = {}
	ActorManager.hasCT = yes
	EffectManager.addEffectByTable = function(target, data)
		table.insert(effects, {target=target, filter=data.sTargets})
	end
	results.effect = ActionEffect.onEffect
	spell.gurpsactions = {effect}
	land = cast(a)
	removeCT(a)
	node(a.path, {})
	land()
	flush()
	assert(#effects == 0)
	node(a.path, a)
	land = cast(b)
	land()
	flush()
	assert(#effects == 1 and effects[1].target == b)
	effect.expression = "Focus; PER: 1 [SELF TO TARGETS]"
	targets = {a,b}
	seq.start(spell)
	step("ability", pc, 9)
	flush()
	removeCT(a)
	node(a.path, {})
	step("effect", pc)
	flush()
	assert(#effects == 2 and effects[2].target == pc and effects[2].filter == b.path)
	idle()
	land = cast(b)
	removeCT(b)
	land()
	flush()
	assert(#effects == 2, "an empty filter must not become an unrestricted effect")
	idle()
	node(b.path, b)
	node(a.path, a)
	print("PASS native effect handler retains only current bearers and filter targets")

	-- The heal's dice resolve the caster from its sheet again. Core passes
	-- only the filters to the next [SELF TO TARGETS] roll builder.
	local originalCT, balance, throw = pc.ct, pool.resource_level, ActionsManager.roll
	spell.seqcost = 3
	spell.gurpsactions = {heal, effect,
		{path="id-3", type="effect", expression="Ward; IQ: 1 [SELF]", seqwhen="success"},
		{path="id-4", type="effect", expression="Light; PER: 1", seqwhen="success"}}
	for _,mode in ipairs({"unchanged", "new path", "same path", "removed"}) do
		pool.resource_level, effects = 7, {}
		local before = #applied
		land = cast(b)
		assert(pool.resource_level == 4)
		if mode ~= "unchanged" then
			removeCT(pc)
			if mode == "removed" then
				pc.ct = ""
			else
				if mode == "new path" then pc.ct = "combattracker.list.id-9" end
				node(pc.ct, {actor = pc})
			end
		end
		ActionsManager.roll = nativeRoll
		land()
		flush()
		ActionsManager.roll = throw
		idle()
		assert(pool.resource_level == 4 and #applied == before + 1 and applied[#applied] == b)
		if mode == "unchanged" then
			assert(#effects == 3 and effects[1].target == pc and effects[1].filter == b.path)
			assert(effects[2].target == pc and not effects[2].filter)
		else
			assert(#effects == 1, "removed caster inherited paid effects: " .. mode)
		end
		assert(effects[#effects].target == b and not effects[#effects].filter)
		if pc.ct ~= originalCT then
			if pc.ct ~= "" then removeCT(pc) end
			pc.ct = originalCT
			node(pc.ct, {actor = pc})
		end
	end
	print("PASS paid self effects require the original caster and later actions still reach surviving targets")
	pool.resource_level = balance
	effect.expression = "Light; PER: 1"
	EffectManager.addEffectByTable, ActorManager.hasCT, results.effect = oldAdd, oldCT, nil
	results.heal, results.damage = nil, nil
	actions.createActionMessage, actions.outputRollMessage, Utility.getDiceTotal = oldMessage, oldOutput, oldRoll
	injury.applyHealing, injury.queueDamageEntry, ActionInjuryRoll.isDead = oldHeal, oldDamage, oldDead
	ActorManager.resolveDisplayName, ActorManager.isFaction = oldName, oldFaction
	spell.seqcost, spell.gurpsactions, heal.expression = 3, oldActions, "2 HP"
end

-- Exercise the installed entry's close, cancel, OK and dice launch paths.
do
	local throw, oldWindow, oldPre = ActionsManager.roll, WindowManager, DiceManager.onPreEncodeRoll
	local oldManual, oldDice = DiceManager.handleManualRoll, Utility.getDiceTotal
	local entries = {}
	local function control() return {setValue=noop, setVisible=noop, setFocus=noop} end
	local function newEntry()
		local entry, dice = {}, {}
		local base = setmetatable({}, {__index=_G})
		setmetatable(entry, {__index=base})
		entry.super, entry.self, base.self = base, entry, entry
		for _,k in ipairs({"rolltype","rollexpr","source","desc","targets","targets_label"}) do
			base[k] = control()
		end
		base.list = {applySort=noop, getWindows=function() return dice end, createWindow=function()
			local w = {sort=control(), label=control(), value=control()}
			local i = #dice + 1
			w.sort.getValue = function() return i end
			w.value.getValue = function() return 3 end
			dice[i] = w
			return w
		end}
		base.close = function() entry.onClose() end
		setfenv(assert(loadstring(coreManualEntry)), base)()
		setfenv(assert(loadstring(gurpsManualEntry)), entry)()
		table.insert(entries, entry)
		return entry
	end
	Interface.openWindow = function() return {list={createWindow=newEntry}} end
	WindowManager = {getTopWindow=noop, callOuterWindowFunction=noop}
	ActorManager.getDisplayName = function(v) return v.path end
	DiceManager.onPreEncodeRoll, DiceManager.handleManualRoll = noop, noop
	Utility.getDiceTotal = function(dice) return #dice * 3 end
	OptionsManager.isOption = function(k,v) return k == "MANUALROLL" and v == "on" end
	ActionsManager.roll = nativeRoll
	targets, pool.resource_level, heal.expression = {a,b}, 10, "1d HP"
	seq.start(spell)
	table.remove(entries, 1).processOK()
	flush()
	local cancel, sibling = table.remove(entries, 1), table.remove(entries, 1)
	targets = {b}
	seq.start(spell)
	table.remove(entries, 1).processOK()
	flush()
	assert(#entries == 0 and pool.resource_level == 4)
	cancel.processCancel()
	assert(#entries == 1, "manual cancellation left the next use blocked")
	sibling.processOK()
	assert(#outgoing == 0 and #entries == 1)
	ActionsManager.roll = throw
	table.remove(entries, 1).processOK()
	flush()
	assert(step("effect", pc).targets[1] == b)
	flush()
	idle()
	print("PASS manual cancel retires one paid use, ignores sibling submissions and preserves later uses")

	ActionsManager.roll = nativeRoll
	seq.start(spell)
	table.remove(entries, 1).processOK()
	flush()
	local launched
	Comm.throwDice = function(t) launched = t end
	table.remove(entries, 1).processRoll()
	assert(launched and core.peekActorActionQueueData(pc).bRolling)
	ActionsManager.roll = throw
	local landed = launched.slots[1].metadata
	landed.aDice = launched.slots[1].dice
	ActionsManager.handleResolution(landed, pc, {b})
	flush()
	step("effect", pc)
	flush()
	idle()
	print("PASS launching manual dice retains the active step until resolution")
	ActionsManager.roll = nativeRoll
	pool.resource_level, spell.seqresist, b.owner = 7, "WILL", "Player"
	seq.start(spell)
	table.remove(entries, 1).processOK()
	Session.IsHost, Session.UserName = false, "Player"
	deliver()
	table.remove(entries, 1).processCancel()
	Session.IsHost, Session.UserName = true, "GM"
	flush()
	assert(#entries == 1)
	table.remove(entries, 1).processCancel()
	assert(pool.resource_level == 7 and #entries == 0)
	idle()
	spell.seqresist, b.owner = "", nil
	print("PASS manual resistance cancellation falls back to GM and excludes a cancelled target")

	-- A manual entry retains the old actor table. Use Core's real actor
	-- resolution here so looking up the sheet produces a fresh CT path.
	local mockActor, resolve = ActorManager, ActorManagerGURPS4e.resolveActor
	local oldActions, oldAdd, originalCT = spell.gurpsactions, EffectManager.addEffectByTable, pc.ct
	ActorManager = nativeActor
	ActorManager.getActorRecordTypeFromPath = function(path) return path == pc.path and "charsheet" or "npc" end
	ActorManager.registerCTNodeLookup(function(record) return records[record.ct or record.path] end)
	ActorManager.resolveDisplayName, ActorManager.isFaction = function() return "actor" end, yes
	ActorManagerGURPS4e.resolveActor = function() return ActorManager.resolveActor(pc.path) end
	results.effect = ActionEffect.onEffect
	local applied
	EffectManager.addEffectByTable = function(actor, data)
		table.insert(applied, {path = ActorManager.getCTNodeName(actor), filter = data.sTargets, name = data.sName})
	end
	local function cast(target, actions)
		targets, spell.gurpsactions = {ActorManager.resolveActor(target.path)}, actions
		seq.start(spell)
		table.remove(entries, 1).processOK()
		flush()
	end
	local function finishPending(pending, mode)
		if mode == "OK" then
			pending.processOK()
		elseif mode == "cancel" then
			pending.processCancel()
		elseif mode == "roll" then
			launched = nil
			pending.processRoll()
			local source, recipients = ActionsManager.decodeActors({
				getShortcutList=function() return launched.shortcuts end, getMetaDataList=function() return {} end,
			})
			local roll = launched.slots[1].metadata
			roll.aDice = launched.slots[1].dice
			ActionsManager.handleResolution(roll, source, recipients)
		else
			if mode == "delayed delete" then EffectManager.startDelayedUpdates() end
			removeCT(ActorManager.resolveActor(a.path))
			if mode == "delayed delete" then
				assert(#applied == 0)
				EffectManager.endDelayedUpdates()
			end
			pending.processCancel() -- closing a retired entry must be harmless
			node(a.path, a)
		end
		flush()
	end
	local function checkHandoff(mode, tag, change)
		pool.resource_level, applied = 10, {}
		-- A self effect from before a replacement must never carry over.
		effect.expression = "Old; IQ: 1 " .. tag
		cast(a, change == "unchanged" and {heal} or {heal, effect})
		local pending = table.remove(entries, 1)
		local oldActor = ActorManager.resolveActor(pc.path)
		assert(pending and pool.resource_level == 7)
		if change ~= "unchanged" then
			removeCT(oldActor)
			if change == "new path" then pc.ct = "combattracker.list.id-9" end
			node(pc.ct, {actor = pc})
		end
		effect.expression = "Focus; PER: 1 " .. tag
		cast(b, {effect})
		assert(#entries == 0 and #applied == 0 and pool.resource_level == 4)
		finishPending(pending, mode)
		assert(#applied == 1 and applied[1].path == pc.ct and applied[1].name:find("Focus"),
			change .. " / " .. mode .. " lost or redirected the next paid " .. tag)
		assert(applied[1].filter == (tag == "[SELF TO TARGETS]" and b.path or nil))
		assert(pool.resource_level == 4 and #entries == 0 and not core.peekActorActionQueueData(oldActor))
		if pc.ct ~= originalCT then
			removeCT(ActorManager.resolveActor(pc.path))
			pc.ct = originalCT
			node(pc.ct, {actor = pc})
		end
	end
	for _,change in ipairs({"unchanged", "same path", "new path"}) do
		for _,mode in ipairs({"OK", "cancel", "roll", "delete", "delayed delete"}) do
			for _,tag in ipairs({"[SELF]", "[SELF TO TARGETS]"}) do
				checkHandoff(mode, tag, change)
			end
		end
	end
	ActorManager, ActorManagerGURPS4e.resolveActor = mockActor, resolve
	targets, spell.gurpsactions, effect.expression = {b}, oldActions, "Light; PER: 1"
	EffectManager.addEffectByTable, results.effect = oldAdd, nil
	idle()
	print("PASS overlapping paid uses resolve the new caster after manual submission, cancellation and target deletion")
	ActionsManager.roll, WindowManager, DiceManager.onPreEncodeRoll = throw, oldWindow, oldPre
	DiceManager.handleManualRoll, Utility.getDiceTotal = oldManual, oldDice
	OptionsManager.isOption, Comm.throwDice = no, nil
	heal.expression, pool.resource_level = "2 HP", 4
end

-- A CT deletion can precede dice landing, including while the node is still readable.
do
	heal.expression = "1d HP"
	for _,selected in ipairs({{a}, {a,b}}) do
		targets, pool.resource_level = selected, 7
		seq.start(spell)
		step("ability", pc, 9)
		flush()
		local late = table.remove(thrown, 1)
		assert(late.targets[1] == a)
		CombatManager.onDeleteCombatantEvent(a)
		records[a.path] = nil
		CombatManager.onPostDeleteCombatantEvent()
		ActionsManager.handleResolution(late.roll, pc, {})
		flush()
		if #selected == 2 then
			assert(step("heal", pc).targets[1] == b)
			flush()
			local nextStep = step("effect", pc)
			assert(#nextStep.targets == 1 and nextStep.targets[1] == b)
			flush()
		end
		idle()
		targets = {b}
		seq.start(spell)
		step("ability", pc, 9)
		flush()
		assert(pool.resource_level == 1 and step("heal", pc).targets[1] == b)
		flush()
		step("effect", pc)
		flush()
		idle()
		node(a.path, a)
	end
	heal.expression, pool.resource_level = "2 HP", 4
end
print("PASS deleted in-flight targets retire once and subsequent paid sequences run")

do
	local function cast(selected)
		targets = selected
		seq.start(spell)
		step("ability", pc, 9)
		flush()
	end
	local function finish(expected)
		for _,kind in ipairs({"heal", "effect"}) do
			local result = step(kind, pc)
			assert(#result.targets == 1 and result.targets[1] == expected)
			flush()
		end
	end
	heal.expression = "1d HP"
	for _,second in ipairs({{a}, {a,b}}) do
		pool.resource_level = 13
		cast({a})
		local late = table.remove(thrown, 1)
		local active = core.peekActorActionQueueData(pc)
		cast(second)
		assert(#thrown == 0 and pool.resource_level == 7)
		CombatManager.onDeleteCombatantEvent(a)
		assert(#thrown == 0 and core.peekActorActionQueueData(pc) == active,
			"advanced to a paid use before the CT node disappeared")
		records[a.path] = nil
		CombatManager.onPostDeleteCombatantEvent()
		local source, decoded = ActionsManager.decodeActors({
			getShortcutList = function() return {{recordname=pc.path}, {recordname=a.path}} end,
			getMetaDataList = function() return {} end,
		})
		assert(source == pc and #decoded == 0)
		ActionsManager.handleResolution(late.roll, source, decoded)
		flush()
		if #second == 2 then finish(b) end
		idle()
		cast({b})
		finish(b)
		assert(pool.resource_level == 4)
		idle()
		node(a.path, a)
	end
	print("PASS overlapping paid sequences wait for CT deletion and retain surviving targets")

	-- An already missing CT node and a delayed effect update can coincide.
	pool.resource_level = 7
	cast({a})
	local old = table.remove(thrown, 1)
	cast({b})
	EffectManager.startDelayedUpdates()
	records[a.path] = nil
	CombatManager.onDeleteCombatantEvent(a)
	CombatManager.onPostDeleteCombatantEvent()
	assert(#thrown == 0)
	EffectManager.endDelayedUpdates()
	ActionsManager.handleResolution(old.roll, pc, {})
	flush()
	assert(#thrown == 1 and pool.resource_level == 1)
	finish(b)
	idle()
	node(a.path, a)
	print("PASS post-delete completion waits for delayed effects before starting the next use")

	-- The deleted target exists only in a waiting queue. A new occupant of
	-- the same CT path must not inherit the old cast, but can be targeted anew.
	pool.resource_level = 13
	cast({b})
	local first = table.remove(thrown, 1)
	cast({a})
	CombatManager.onDeleteCombatantEvent(a)
	records[a.path] = nil
	CombatManager.onPostDeleteCombatantEvent()
	local replacement = node(a.path, {})
	table.insert(thrown, first)
	finish(b)
	idle()
	cast({replacement})
	finish(replacement)
	assert(pool.resource_level == 4)
	idle()
	node(a.path, a)
	targets, heal.expression = {b}, "2 HP"
	print("PASS waiting sequences skip deleted targets even after CT path reuse")
end

do
	local seen = 0
	local function filter(_, groups, rolls)
		if rolls[1].sGurpsStep then
			assert(#thrown == 0 and groups[1][1] == a)
			seen = seen + 1
			table.remove(groups, 1) -- keep one heal, then cancel the grouped effect
		end
	end
	GameManager.addEventFunction("onActionPostTargeting", filter)
	targets, spell.seqcost = {a,b}, 0
	seq.start(spell)
	step("ability", pc, 9)
	flush()
	assert(step("heal", pc).targets[1] == b)
	flush()
	assert(seen == 2)
	idle()
	GameManager.removeEventFunction("onActionPostTargeting", filter)
	targets, spell.seqcost = {b}, 3
end
print("PASS linked completion tracks targets retained by later CoreRPG callbacks")

spell.seqresist = "WILL"
seq.start(spell)
step("ability", pc, 17)
flush()
assert(pool.resource_level == 3)
assert(step("effect", pc).roll.sDesc:find("Light"))
flush()
assert(step("effect", pc).roll.sDesc:find("Dazed"))
flush()
idle()
seq.start(spell)
assert(warnings[#warnings] == "gurps_sequence_insufficient")
pool.resource_level = 7
pc["traits.resourcelist"][2] = {name = "mana"}
seq.start(spell)
assert(warnings[#warnings] == "gurps_sequence_pool")
pc["traits.resourcelist"][2] = nil
targets = {}
seq.start(spell)
assert(warnings[#warnings] == "gurps_sequence_target")
idle()
print("PASS failure branch, manual exclusion, resource floor, ambiguous resource and absent target")

targets = {a,b}
seq.start(spell)
step("ability", pc, 10)
flush()
step("resistance", a, 9)
flush()
assert(pool.resource_level == 7 and #thrown == 1)
step("resistance", b, 16)
flush()
assert(pool.resource_level == 4 and #thrown == 1)
assert(step("heal", pc).targets[1] == b)
flush()
assert(step("effect", pc).targets[1] == b)
flush()
idle()
targets = {a}
seq.start(spell)
step("ability", pc, 10)
flush()
step("resistance", a, 4)
flush()
assert(pool.resource_level == 4)
idle()
print("PASS mixed resistance results and fully resisted casts")

do
	local original = spell.gurpsactions
	for _,edit in ipairs({
		function() spell.gurpsactions = {} end,
		function() heal.seqwhen = "" end,
		function() heal.expression = "5 FP" end,
		function() heal.type = "damage" end,
		function() effect.duration = 7 end,
		function() manual.seqwhen = "success" end,
	}) do
		seq.start(spell)
		step("ability", pc, 9)
		flush()
		edit()
		local before = #warnings
		step("resistance", a, 16)
		flush()
		assert(#warnings == before + 1 and warnings[#warnings] == "gurps_sequence_changed")
		assert(pool.resource_level == 4)
		idle()
		spell.gurpsactions, heal.seqwhen, heal.expression = original, "success", "2 HP"
		heal.type, effect.duration, manual.seqwhen = "heal", 3, nil
	end
	-- Editing an unrelated manual action should leave the paid branch intact.
	pool.resource_level = 7
	seq.start(spell)
	step("ability", pc, 9)
	flush()
	manual.expression = "4 HP"
	step("resistance", a, 16)
	flush()
	step("heal", pc)
	flush()
	step("effect", pc)
	flush()
	assert(pool.resource_level == 4)
	idle()
	manual.expression = "1d"
end
print("PASS changes to the selected branch during resistance cancel before payment")

do
	local original = spell.gurpsactions
	spell.gurpsactions, spell.seqcost = {effect}, 0
	for _,case in ipairs({
		{"[SELF TO TARGETS]", pc, a.path}, {"[SELF]", pc},
		{"[TARGETS TO SELF]", a, pc.ct}, {"", a},
	}) do
		effect.expression = "Focus; PER: 1 " .. case[1]
		targets = {a,b}
		seq.start(spell)
		targets = {b}
		step("ability", pc, 8)
		flush()
		step("resistance", a, 16)
		step("resistance", b, 6)
		flush()
		local applied = step("effect", pc)
		assert(#applied.targets == 1 and applied.targets[1] == case[2])
		assert(applied.roll.sTargets == case[3])
		flush()
		idle()
	end
	effect.expression = "Light; PER: 1"
	targets, spell.gurpsactions, spell.seqcost = {a}, original, 3
end
print("PASS native effect bearers and filters use only captured, unresisted targets")


-- A normal player cast is resolved on its owner, then checked on the GM.
pool.resource_level = 7
Session.IsHost, Session.UserName, a.owner = false, "Pat", "Player"
seq.start(spell)
step("ability", pc, 8)
assert(pool.resource_level == 7 and #thrown == 0)
Session.IsHost, Session.UserName = true, "GM"
assert(deliver().type == "gurpssequencebegin")
local result = outgoing[1].msg
local wrong = UtilityManager.copyDeep(result)
wrong.sUser = "Other"
seq.handleResult(wrong)
assert(#outgoing == 2)
deliver()
deliver()
assert(outgoing[1].recipient == "Player")
local request = outgoing[1].msg
resist.handleResult({sId = request.sId, sTarget = b.path, sUser = "Player", sResult = "failed"})
assert(#thrown == 0)
Session.IsHost, Session.UserName = false, "Player"
deliver()
step("resistance", a, 16)
Session.IsHost, Session.UserName = true, "GM"
local answer = deliver()
deliver()
resist.handleResult(answer)
assert(pool.resource_level == 4 and #thrown == 1)
step("heal", pc)
flush()
step("effect", pc)
flush()
idle()
print("PASS owner requests, host validation, unrelated and late replies")

-- GM fallback and cancelling pending requests must not charge the caster twice.
seq.start(spell)
step("ability", pc, 9)
local pending = table.remove(outgoing, 1).msg
flush()
resist.onLogin("Player", false)
resist.handleResult({sId = pending.sId, sTarget = a.path, sUser = "Player", sResult = "failed"})
step("resistance", a, 9)
flush()
assert(pool.resource_level == 4)
idle()
seq.start(spell)
step("ability", pc, 9)
pending = table.remove(outgoing, 1).msg
flush()
resist.cancel()
resist.handleResult({sId = pending.sId, sTarget = a.path, sUser = "Player", sResult = "failed"})
assert(pool.resource_level == 4)
idle()
print("PASS resistance fallback and cancellation")

local fatigue = 0
ActorManagerGURPS4e.getFatiguePoints = function() return 10 end
ActorManagerGURPS4e.getFatigue = function() return fatigue end
InjuryManagerGURPS4e.applyInjury = function(_, actor, kind, amount, label, _, secret)
	assert(actor == pc and kind == "FP" and label == "Restore" and secret)
	fatigue = fatigue + amount
end
spell.seqpool = ""
Input.isControlPressed = yes
seq.start(spell)
assert(step("ability", pc, 9).roll.bSecret)
flush()
assert(step("resistance", a, 15).roll.bSecret)
flush()
assert(step("heal", pc).roll.bSecret)
flush()
assert(step("effect", pc).roll.bSecret)
flush()
assert(fatigue == 3)
idle()
print("PASS secret resistance and fatigue costs through injury manager")

Input.isControlPressed = no
a.owner = nil
spell.seqpool, spell.seqresist, spell.seqcost = "Mana", "", 0
local damage = {path = "id-0", type = "damage", expression = "1d burn", seqwhen = "success"}
spell.gurpsactions = {damage, effect}
local disabled = 0
DisabledRollManagerGURPS4e.outputNotice = function() disabled = disabled + 1 end
EffectManagerGURPS4e.getEffectComps = function(_, tag)
	if tag == "DMG" then return {{bDisabled = true}} end
	return {}
end
seq.start(spell)
step("ability", pc, 8)
flush()
assert(disabled == 1)
step("effect", pc)
flush()
idle()
EffectManagerGURPS4e.getEffectComps = function() return {} end
seq.start(spell)
step("ability", pc, 7)
flush()
assert(step("damage", pc).roll.sDamageType == "burn")
flush()
step("effect", pc)
flush()
idle()
print("PASS disabled linked rolls do not block later actions")

spell.seqtarget = "self"
spell.gurpsactions = {heal, {path = "id-5", type = "heal", expression = "3 FP", seqwhen = "success"}, {path = "id-6", type = "effect", expression = "Done", seqwhen = "success"}}
seq.start(spell)
step("ability", pc, 9)
flush()
assert(step("heal", pc).targets[1] == pc)
flush()
assert(#thrown == 1, "self-targeted step was advanced twice")
step("heal", pc)
flush()
step("effect", pc)
flush()
idle()
print("PASS sequential same-type self actions")


-- The GM may have prepared a modifier during the time between check and response.
spell.seqtarget, spell.seqresist, spell.seqcost = "", "WILL", 2
spell.gurpsactions = {heal, effect}
pool.resource_level = 6
seq.start(spell)
step("ability", pc, 8)
flush()
ModifierStack.setFreeAdjustment(4)
step("resistance", a, 15)
flush()
assert(step("heal", pc).roll.nMod == 2)
flush()
assert(step("effect", pc).roll.nMod == 3)
flush()
assert(ModifierStack.getSum() == 4 and pool.resource_level == 4)
ModifierStack.reset()
idle()

seq.start(spell)
step("ability", pc, 11)
flush()
spell.seqcost = 3
step("resistance", a, 16)
flush()
assert(warnings[#warnings] == "gurps_sequence_changed" and pool.resource_level == 4)
idle()
seq.start(spell)
step("ability", pc, 9)
flush()
pool.resource_level = 2
step("resistance", a, 15)
flush()
assert(warnings[#warnings] == "gurps_sequence_insufficient" and pool.resource_level == 2)
idle()
pool.resource_level = 7
heal.expression = "bad input"
seq.start(spell)
step("ability", pc, 10)
flush()
assert(warnings[#warnings] == "gurps_sequence_invalid" and pool.resource_level == 7)
idle()
print("PASS GM stack preservation, changed costs, depleted resources and invalid expressions")

heal.expression = "2 HP"
local blocked = "WILL"
EffectManagerGURPS4e.getEffectComps = function(_, tag, _, _, extra)
	if tag == blocked then
		assert(extra.bIgnoreExpire)
		return {{bDisabled = true}}
	end
	return {}
end
local before = disabled
seq.start(spell)
step("ability", pc, 10)
flush()
assert(disabled == before + 1 and pool.resource_level == 7)
idle()
blocked = "SPELL"
seq.start(spell)
assert(disabled == before + 2 and pool.resource_level == 7)
idle()
print("PASS disabled checks and resistance without rolling or spending")


-- A no-dice effect resolves before CoreRPG flushes delayed changes.
blocked = nil
spell.seqresist, spell.seqcost = "", 0
spell.gurpsactions = {effect, {path = "id-5", type = "heal", expression = "1d FP", seqwhen = "success"}}
local throw = ActionsManager.roll
ActionsManager.roll = function(actor, selected, roll, multi)
	if roll.sType == "effect" then
		assert(EffectManager.isDelayedUpdate())
		ActionsManager.handleResolution(roll, actor, selected)
		assert(#thrown == 0, "next roll started before delayed effects were flushed")
	else
		throw(actor, selected, roll, multi)
	end
end
seq.start(spell)
step("ability", pc, 9)
flush()
assert(#thrown == 1)
step("heal", pc)
flush()
idle()
print("PASS synchronous effects wait for native delayed updates")

ActionsManager.roll = throw
spell.seqtarget, spell.seqcost, spell.seqresist = "", 1, "WILL"
spell.gurpsactions = {heal}
seq.start(spell)
spell.seqcost = 2
step("ability", pc, 9)
flush()
assert(warnings[#warnings] == "gurps_sequence_changed" and pool.resource_level == 7)
idle()
spell.seqtarget = "self"
seq.start(spell)
thrown[1].roll.sGurpsTargets = a.path
step("ability", pc, 9)
flush()
assert(warnings[#warnings] == "gurps_sequence_target" and pool.resource_level == 7)
idle()
spell.seqcost = 1.5
seq.start(spell)
assert(warnings[#warnings] == "gurps_sequence_invalid")
idle()
print("PASS in-flight cost changes, invalid costs and self-target validation")

spell.seqtarget, spell.seqcost, a.owner = "", 1, "Player"
OptionsManager.isOption = function(k, v) return k == "REVL" and v == "off" end
seq.start(spell)
step("ability", pc, 10)
flush()
assert(step("resistance", a, 15).roll.bSecret)
flush()
assert(step("heal", pc).roll.bSecret)
flush()
idle()
print("PASS GM reveal option protects resistance and linked effects")

do
	spell.gurpsactions = {heal, effect}
	Session.IsHost, Session.UserName = false, "Pat"
	seq.start(spell)
	assert(not step("ability", pc, 9).roll.bSecret)
	Session.IsHost, Session.UserName = true, "GM"
	assert(deliver().type == "gurpssequencebegin")
	deliver()
	deliver()
	assert(#outgoing == 0 and step("resistance", a, 15).roll.bSecret)
	OptionsManager.isOption = no
	flush()
	assert(step("heal", pc).roll.bSecret)
	flush()
	assert(step("effect", pc).roll.bSecret)
	flush()
	idle()

	a.owner = nil
	local casterCT = records[pc.ct]
	for _,hideAt in ipairs({"resistance", "heal"}) do
		seq.start(spell)
		step("ability", pc, 9)
		flush()
		casterCT.hidden = hideAt == "resistance"
		step("resistance", a, 15)
		flush()
		assert((thrown[1].roll.bSecret or false) == casterCT.hidden)
		casterCT.hidden = hideAt == "heal"
		step("heal", pc)
		flush()
		assert(step("effect", pc).roll.bSecret)
		casterCT.hidden = nil
		flush()
		idle()
	end
	spell.gurpsactions = {heal}
end
print("PASS host reveal policy and caster visibility across player casts, waits and queued effects")


-- A previous queue token on a copied roll must not bypass normal modifiers.
OptionsManager.isOption = no
local copied = ActionHeal.getRoll("Restore", "", "2 HP")
local manualResults = 0
results.heal = function(_, target, roll)
	assert(target == a and not roll.sGurpsStep and not roll.sGurpsRecipient)
	manualResults = manualResults + 1
end
copied.sGurpsStep = "gurpslinked1"
copied.sGurpsRecipient = "old"
ModifierStack.setFreeAdjustment(3)
ActionsManager.actionDirect(pc, "heal", {copied}, {{a}})
assert(step("heal", pc).roll.nMod == 5)
assert(manualResults == 1)
results.heal = nil
flush()
assert(ModifierStack.getSum() == 0)
idle()
print("PASS stale queue metadata leaves manual roll handling intact")

local resources = ResourceManagerGURPS4e
pool.min_level, pool.max_level, pool.resource_level = 2, 6, 9
CharManager.onResourceChanged({parent = pool})
assert(pool.resource_level == 6 and CharManager.getResourceColor(pool) == CharManager.COLOR_RESOURCE_MAX)
assert(resources.getAvailable(pc, " mana ") == 4)
assert(resources.spend(pc, "Mana", 4) and pool.resource_level == 2)
assert(not resources.spend(pc, "Mana", 1) and pool.resource_level == 2)
assert(resources.restore(pc, "Mana", 20) and pool.resource_level == 6)
pool.max_level = 0
assert(resources.restore(pc, "Mana", 2) and pool.resource_level == 8)
pool.resource_level = -1
CharManager.onResourceChanged({parent = pool})
assert(pool.resource_level == 2 and CharManager.getResourceColor(pool) == CharManager.COLOR_RESOURCE_MIN)
pc["traits.resourcelist"][2] = {name = " MANA "}
assert(not resources.restore(pc, "Mana", 2))
pc["traits.resourcelist"][2] = nil
assert(not resources.getResource({path = "gurpsgm.id", ["traits.resourcelist"] = {pool}}, "Mana"))
assert(not resources.spend(pc, "Mana", -1) and not resources.restore(pc, "Mana", 0.5))
Session.IsHost = false
assert(not resources.restore(pc, "Mana", 1) and pool.resource_level == 2)
Session.IsHost = true
local healed
InjuryManagerGURPS4e.applyHealing = function(actor, kind, amount, label, secret)
    healed = actor == pc and kind == "FP" and amount == 2 and label == "Test" and secret
end
assert(resources.restore(pc, "", 2, "Test", true) and healed)
print("PASS resource limits, restoration, private records and host-only writes")

for _,kind in ipairs({"skill", "spell", "power", "other"}) do
	local parent = node(pc.path .. ".abilities." .. kind .. "list", {parent=pc})
	local ability = node(parent.path .. ".id-5", {parent=parent, name=kind, level=14, seqenabled=1,
		seqtarget="self", gurpsactions={manual,heal}})
	seq.start(ability)
	local check = step("ability", pc, 7)
	assert(check.roll.sKind == kind:upper())
	flush()
	assert(#thrown == 1 and step("heal",pc).targets[1] == pc)
	flush()
	idle()
end
assert(uses == 1)
print("PASS all ability lists use one native queue without invoking global power handlers")
assert(PowerActionManagerCore.callActionTypeFunction("fnExtension", heal, {sType="heal"}) == "retained")
local built = 0
PowerActionManagerCore.overrideActionType("heal", {fnGetGurpsRolls=function(n, data)
	built = built + 1
	assert(n == heal and data.rActor == pc and data.sName == "Restore")
	return {ActionHeal.getRoll(data.sName, "", "1 HP")}
end})
assert(#AbilityActionsGURPS4e.getLinkedRolls(heal,pc,"Restore") == 1 and built == 1)
print("PASS per-type extension metadata and single linked dispatch")
