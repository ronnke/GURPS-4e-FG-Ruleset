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
local heal = {path = "id-1", type = "heal", expression = "2 HP", condition = "success"}
local effect = {path = "id-2", type = "effect", expression = "Light; PER: 1", duration = 3}
local fail = {path = "id-3", type = "effect", expression = "Dazed", condition = "failure"}
local manual = {path = "id-4", type = "heal", expression = "1d", condition = "manual"}
local spellAction = node(spell.path .. ".combataction", {parent = spell, gurpsactions = {effect, fail, manual, heal}})
local function useSteps(steps, recipient)
	for _,v in ipairs(steps) do v.seqtarget = recipient end
	spellAction.gurpsactions = steps
end
local function rollStep(actor, list, ref, name, level, fields)
	node(actor.path .. ".abilities." .. list .. "." .. ref, {name = name, level = level})
	fields.type, fields.rolllist, fields.rollref, fields.expression = "roll", list, ref, name
	return fields
end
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
	getChild = function(v, key) return records[DB.getPath(v, key)] end,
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
ActionInjury.isCombatant = no
ActionInjury.getActiveOwner = function(v) return v.owner end
DiceRollManager.resolveAction = noop
DiceRollManager.getActorDiceSkin = noop
EffectManagerGURPS4e.getEffectComps = function() return {} end
EffectVarManager.onInit()
Session.IsHost = true
local seq = AbilitySequenceManager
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
AbilityActionManager.onInit()
PowerManagerCore.usePower(spell)
assert(uses == 1 and PowerManagerCore.getPowerActionsPath() == "actions")
CombatManager.initTrackers()
core.onInit()
ConsciousnessManager.onInit()
seq.onInit()
assert(not handlers.gurpsresist and not handlers.gurpsresistresult)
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
local function pressRun(action)
	run_button.window = {getDatabaseNode = function() return action end}
	run_button.onButtonPress()
end
local function idle()
	assert(not core.peekActorActionQueueData(pc) and #thrown == 0 and #outgoing == 0)
	assert(not ModifierManager.isLocked() and not EffectManager.isDelayedUpdate())
end

seq.start(spell)
idle()
ActionsManager.performAction(nil, pc, AbilityActionManager.getCheck(spell))
step("ability", pc, 10)
flush()
assert(after == 1)
idle()
ModifierStack.setFreeAdjustment(2)
seq.start(spellAction)
targets = {b} -- selection changes in flight must not redirect the actions
local cast = step("ability", pc, 14)
assert(after == 2 and pool.resource_level == 7 and #thrown == 2)
seq.onCheck(pc, cast.roll)
assert(pool.resource_level == 7 and #thrown == 2)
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
print("PASS ability records alone do not start sequences; target snapshots, native queue, chained hooks and no action charges")

local function removeCT(target)
	local path = ActorManager.getCTNodeName(target)
	CombatManager.onDeleteCombatantEvent({path = path})
	records[path] = nil
	CombatManager.onPostDeleteCombatantEvent()
end

local function decodeActors(shortcuts)
	return ActionsManager.decodeActors({
		getShortcutList = function() return shortcuts end,
		getMetaDataList = function() return {} end,
	})
end

do
	targets, pool.resource_level = {a}, 7
	seq.start(spellAction)
	removeCT(a)
	node(a.path, {})
	step("ability", pc, 8)
	flush()
	assert(pool.resource_level == 7 and #thrown == 0, "a replacement inherited the initial check")
	idle()
	node(a.path, a)

	print("PASS target identity survives the initial check")
end

do
	local oldActions = spellAction.gurpsactions
	spellAction.gurpsactions = {heal}
	local function startPlayerCheck(selected)
		targets, pool.resource_level = selected, 7
		Session.IsHost, Session.UserName = false, "Pat"
		seq.start(spellAction)
		Session.IsHost, Session.UserName = true, "GM"
		assert(outgoing[1].msg.type == "gurpssequencebegin")
	end
	local function finishPlayerCheck(tower)
		if tower then
			thrown[1].roll.bTower = true
		else
			Session.IsHost, Session.UserName = false, "Pat"
		end
		step("ability", pc, 9)
		Session.IsHost, Session.UserName = true, "GM"
		flush()
	end
	-- Hold the player's BEGIN message until after the GM edits the tracker.
	local function delayed(selected, change, expected, tower)
		startPlayerCheck(selected)
		change(outgoing[1].msg)
		deliver()
		finishPlayerCheck(tower)
		if expected then
			local linked = step("heal", pc)
			assert(#linked.targets == 1 and linked.targets[1] == expected and pool.resource_level == 7)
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
	seq.start(spellAction)
	assert(warnings[#warnings] == "gurps_sequence_sync" and pool.resource_level == 7)
	idle()
	a.gurpscombatantid = saved
	Session.IsHost, Session.UserName = true, "GM"
	delayed({pc}, noop, pc)
	print("PASS unsynced, missing and mismatched identities cannot start linked actions or spend resources")
	spellAction.gurpsactions = oldActions

	-- Record client intent before a local result or a GM tower result arrives.
	for _,tower in ipairs({false, true}) do
		startPlayerCheck({a})
		local begin = deliver()
		removeCT(a)
		node(a.path, {})
		seq.handleBegin(begin) -- retransmission cannot refresh the target
		finishPlayerCheck(tower)
		assert(pool.resource_level == 7)
		idle()
		node(a.path, a)
	end
	pool.resource_level = 4
	print("PASS client and tower results use the host's original target identities")
end

do
	local oldActions = spellAction.gurpsactions
	local actions, injury = ActionsManagerGURPS4e, InjuryManager
	local oldMessage, oldOutput, oldRoll = actions.createActionMessage, actions.outputRollMessage, Utility.getDiceTotal
	local oldHeal, oldDamage, oldDead = injury.applyHealing, injury.queueDamageEntry, ActionInjury.isDead
	local oldName, oldFaction = ActorManager.resolveDisplayName, ActorManager.isFaction
	local applied, reported = {}, 0
	actions.createActionMessage = function() return {text="test"} end
	actions.outputRollMessage = function() reported = reported + 1 end
	ActorManager.resolveDisplayName = function() return "target" end
	ActorManager.isFaction, ActionInjury.isDead = yes, no
	Utility.getDiceTotal = function() return 4 end
	injury.applyHealing = function(target, _, n) assert(n == 4); table.insert(applied, target) end
	injury.queueDamageEntry = function(_, target) table.insert(applied, target) end
	results.heal, results.damage = ActionHeal.onRoll, ActionDamage.onRoll
	local function cast(target)
		targets = {target}
		seq.start(spellAction)
		step("ability", pc, 8)
		flush()
		local old = table.remove(thrown, 1)
		local encoded = ActionsManager.buildThrow(pc, old.targets, old.roll, true)
		return function()
			local source, recipients = decodeActors(encoded.shortcuts)
			ActionsManager.handleResolution(old.roll, source, recipients)
		end
	end
	heal.expression = "1d HP"
	local victim = node("charsheet.id-8", {ct="combattracker.list.id-8"})
	node(victim.ct, {actor = victim})
	spellAction.gurpsactions = {heal}
	local land = cast(victim)
	removeCT(victim)
	victim.ct = ""
	land()
	flush()
	assert(#applied == 0 and reported == 0, "removed PC received a late heal")
	idle()
	print("PASS a removed PC's surviving sheet is excluded at dice resolution")

	for _,action in ipairs({heal, {path="id-0", type="damage", expression="1d burn", condition="success"}}) do
		spellAction.gurpsactions = {action}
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
	spellAction.gurpsactions = {effect}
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
	seq.start(spellAction)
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
	spellAction.gurpsactions = {heal, effect,
		{path="id-3", type="effect", expression="Ward; IQ: 1 [SELF]", condition="success"},
		{path="id-4", type="effect", expression="Light; PER: 1", condition="success"}}
	for _,mode in ipairs({"unchanged", "new path", "same path", "removed"}) do
		pool.resource_level, effects = 7, {}
		local before = #applied
		land = cast(b)
		assert(pool.resource_level == 7)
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
		assert(pool.resource_level == 7 and #applied == before + 1 and applied[#applied] == b)
		if mode == "unchanged" then
			assert(#effects == 3 and effects[1].target == pc and effects[1].filter == b.path)
			assert(effects[2].target == pc and not effects[2].filter)
		else
			assert(#effects == 1, "removed caster inherited effects: " .. mode)
		end
		assert(effects[#effects].target == b and not effects[#effects].filter)
		if pc.ct ~= originalCT then
			if pc.ct ~= "" then removeCT(pc) end
			pc.ct = originalCT
			node(pc.ct, {actor = pc})
		end
	end
	print("PASS queued self effects require the original caster and later actions still reach surviving targets")
	pool.resource_level = balance
	effect.expression = "Light; PER: 1"
	EffectManager.addEffectByTable, ActorManager.hasCT, results.effect = oldAdd, oldCT, nil
	results.heal, results.damage = nil, nil
	actions.createActionMessage, actions.outputRollMessage, Utility.getDiceTotal = oldMessage, oldOutput, oldRoll
	injury.applyHealing, injury.queueDamageEntry, ActionInjury.isDead = oldHeal, oldDamage, oldDead
	ActorManager.resolveDisplayName, ActorManager.isFaction = oldName, oldFaction
	spellAction.gurpsactions, heal.expression = oldActions, "2 HP"
end

-- Exercise the installed entry's close, cancel, OK and dice launch paths.
do
	local throw, oldWindow, oldPre = ActionsManager.roll, WindowManager, DiceManager.onPreEncodeRoll
	local oldManual, oldDice = DiceManager.handleManualRoll, Utility.getDiceTotal
	local oldOpen, oldName = Interface.openWindow, ActorManager.getDisplayName
	local oldOption, oldThrow = OptionsManager.isOption, Comm.throwDice
	local entries = {}
	local function nextEntry()
		assert(#entries > 0, "expected a manual roll entry")
		return table.remove(entries, 1)
	end
	local function submitCheck()
		seq.start(spellAction)
		nextEntry().processOK()
	end
	local function landThrow(encoded)
		local source, recipients = decodeActors(encoded.shortcuts)
		local slot = encoded.slots[1]
		local roll = slot.metadata
		roll.aDice = slot.dice
		ActionsManager.handleResolution(roll, source, recipients)
	end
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
	submitCheck()
	flush()
	local cancel, sibling = nextEntry(), nextEntry()
	targets = {b}
	submitCheck()
	flush()
	assert(#entries == 0 and pool.resource_level == 10)
	cancel.processCancel()
	assert(#entries == 1, "manual cancellation left the next use blocked")
	sibling.processOK()
	assert(#outgoing == 0 and #entries == 1)
	ActionsManager.roll = throw
	nextEntry().processOK()
	flush()
	assert(step("effect", pc).targets[1] == b)
	flush()
	idle()
	print("PASS manual cancel retires one use, ignores sibling submissions and preserves later uses")

	ActionsManager.roll = nativeRoll
	submitCheck()
	flush()
	local launched
	Comm.throwDice = function(t) launched = t end
	nextEntry().processRoll()
	assert(launched and core.peekActorActionQueueData(pc).bRolling)
	ActionsManager.roll = throw
	landThrow(launched)
	flush()
	step("effect", pc)
	flush()
	idle()
	print("PASS launching manual dice retains the active step until resolution")
	ActionsManager.roll = nativeRoll

	-- A manual entry retains the old actor table. Use Core's real actor
	-- resolution here so looking up the sheet produces a fresh CT path.
	local mockActor, resolve = ActorManager, ActorManagerGURPS4e.resolveActor
	local oldActions, oldAdd, originalCT = spellAction.gurpsactions, EffectManager.addEffectByTable, pc.ct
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
		targets, spellAction.gurpsactions = {ActorManager.resolveActor(target.path)}, actions
		submitCheck()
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
			landThrow(launched)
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
		local pending = nextEntry()
		local oldActor = ActorManager.resolveActor(pc.path)
		assert(pool.resource_level == 10)
		if change ~= "unchanged" then
			removeCT(oldActor)
			if change == "new path" then pc.ct = "combattracker.list.id-9" end
			node(pc.ct, {actor = pc})
		end
		effect.expression = "Focus; PER: 1 " .. tag
		cast(b, {effect})
		assert(#entries == 0 and #applied == 0 and pool.resource_level == 10)
		finishPending(pending, mode)
		assert(#applied == 1 and applied[1].path == pc.ct and applied[1].name:find("Focus"),
			change .. " / " .. mode .. " lost or redirected the next queued " .. tag)
		assert(applied[1].filter == (tag == "[SELF TO TARGETS]" and b.path or nil))
		assert(pool.resource_level == 10 and #entries == 0 and not core.peekActorActionQueueData(oldActor))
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
	targets, spellAction.gurpsactions, effect.expression = {b}, oldActions, "Light; PER: 1"
	EffectManager.addEffectByTable, results.effect = oldAdd, nil
	idle()
	print("PASS overlapping uses resolve the new caster after manual submission, cancellation and target deletion")
	ActionsManager.roll, WindowManager, DiceManager.onPreEncodeRoll = throw, oldWindow, oldPre
	DiceManager.handleManualRoll, Utility.getDiceTotal = oldManual, oldDice
	Interface.openWindow, ActorManager.getDisplayName = oldOpen, oldName
	OptionsManager.isOption, Comm.throwDice = oldOption, oldThrow
	heal.expression, pool.resource_level = "2 HP", 4
end

-- A CT deletion can precede dice landing, including while the node is still readable.
do
	heal.expression = "1d HP"
	for _,selected in ipairs({{a}, {a,b}}) do
		targets, pool.resource_level = selected, 7
		seq.start(spellAction)
		step("ability", pc, 9)
		flush()
		local late = table.remove(thrown, 1)
		assert(late.targets[1] == a)
		removeCT(a)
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
		seq.start(spellAction)
		step("ability", pc, 9)
		flush()
		assert(pool.resource_level == 7 and step("heal", pc).targets[1] == b)
		flush()
		step("effect", pc)
		flush()
		idle()
		node(a.path, a)
	end
	heal.expression, pool.resource_level = "2 HP", 4
end
print("PASS deleted in-flight targets retire once and subsequent sequences run")

do
	local function cast(selected)
		targets = selected
		seq.start(spellAction)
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
		assert(#thrown == 0 and pool.resource_level == 13)
		CombatManager.onDeleteCombatantEvent(a)
		assert(#thrown == 0 and core.peekActorActionQueueData(pc) == active,
			"advanced to a use before the CT node disappeared")
		records[a.path] = nil
		CombatManager.onPostDeleteCombatantEvent()
		local source, decoded = decodeActors({{recordname=pc.path}, {recordname=a.path}})
		assert(source == pc and #decoded == 0)
		ActionsManager.handleResolution(late.roll, source, decoded)
		flush()
		if #second == 2 then finish(b) end
		idle()
		cast({b})
		finish(b)
		assert(pool.resource_level == 13)
		idle()
		node(a.path, a)
	end
	print("PASS overlapping sequences wait for CT deletion and retain surviving targets")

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
	assert(#thrown == 1 and pool.resource_level == 7)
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
	removeCT(a)
	local replacement = node(a.path, {})
	table.insert(thrown, first)
	finish(b)
	idle()
	cast({replacement})
	finish(replacement)
	assert(pool.resource_level == 13)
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
	targets = {a,b}
	seq.start(spellAction)
	step("ability", pc, 9)
	flush()
	assert(step("heal", pc).targets[1] == b)
	flush()
	assert(seen == 2)
	idle()
	GameManager.removeEventFunction("onActionPostTargeting", filter)
	targets = {b}
end
print("PASS linked completion tracks targets retained by later CoreRPG callbacks")

pool.resource_level = 4
seq.start(spellAction)
step("ability", pc, 17)
flush()
assert(pool.resource_level == 4)
assert(step("effect", pc).roll.sDesc:find("Light"))
flush()
assert(step("effect", pc).roll.sDesc:find("Dazed"))
flush()
idle()
pool.resource_level = 0
seq.start(spellAction)
step("ability", pc, 8)
flush()
assert(step("heal", pc).targets[1] == b)
flush()
step("effect", pc)
flush()
assert(pool.resource_level == 0)
idle()
targets = {}
seq.start(spellAction)
assert(warnings[#warnings] == "gurps_sequence_target")
idle()
print("PASS failure branch, manual exclusion and absent target")
do
	local original = spellAction.gurpsactions
	spellAction.gurpsactions = {effect}
	for _,case in ipairs({
		{"[SELF TO TARGETS]", pc, a.path}, {"[SELF]", pc},
		{"[TARGETS TO SELF]", a, pc.ct}, {"", a},
	}) do
		effect.expression = "Focus; PER: 1 " .. case[1]
		targets = {a}
		seq.start(spellAction)
		targets = {b}
		step("ability", pc, 8)
		flush()
		local applied = step("effect", pc)
		assert(#applied.targets == 1 and applied.targets[1] == case[2])
		assert(applied.roll.sTargets == case[3])
		flush()
		idle()
	end
	effect.expression = "Light; PER: 1"
	targets, spellAction.gurpsactions = {a}, original
end
print("PASS native effect bearers and filters use only captured, original targets")


-- A normal player cast is resolved on its owner, then checked on the GM.
pool.resource_level = 7
Session.IsHost, Session.UserName, a.owner = false, "Pat", "Player"
seq.start(spellAction)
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
seq.handleResult(result)
assert(pool.resource_level == 7 and #thrown == 1)
step("heal", pc)
flush()
step("effect", pc)
flush()
idle()
print("PASS owner requests, host validation, unrelated and late replies")

local fatigue = 0
ActorManagerGURPS4e.getFatiguePoints = function() return 10 end
ActorManagerGURPS4e.getFatigue = function() return fatigue end
InjuryManager.applyInjury = function(_, actor, kind, amount, label, _, secret)
	assert(actor == pc and kind == "FP" and label == "Restore" and secret)
	fatigue = fatigue + amount
end
Input.isControlPressed = yes
seq.start(spellAction)
assert(step("ability", pc, 9).roll.bSecret)
flush()
assert(step("heal", pc).roll.bSecret)
flush()
assert(step("effect", pc).roll.bSecret)
flush()
assert(fatigue == 0 and pool.resource_level == 7)
idle()
print("PASS secret sequences keep every linked roll secret")

Input.isControlPressed = no
a.owner = nil
local damage = {path = "id-0", type = "damage", expression = "1d burn", condition = "success"}
spellAction.gurpsactions = {damage, effect}
local disabled = 0
DisabledRollManager.outputNotice = function() disabled = disabled + 1 end
EffectManagerGURPS4e.getEffectComps = function(_, tag)
	if tag == "DMG" then return {{bDisabled = true}} end
	return {}
end
seq.start(spellAction)
step("ability", pc, 8)
flush()
assert(disabled == 1)
step("effect", pc)
flush()
idle()
EffectManagerGURPS4e.getEffectComps = function() return {} end
seq.start(spellAction)
step("ability", pc, 7)
flush()
assert(step("damage", pc).roll.sDamageType == "burn")
flush()
step("effect", pc)
flush()
idle()
print("PASS disabled linked rolls do not block later actions")

useSteps({heal, {path = "id-5", type = "heal", expression = "3 FP", condition = "success"}, {path = "id-6", type = "effect", expression = "Done", condition = "success"}}, "self")
seq.start(spellAction)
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
useSteps({heal, effect})
pool.resource_level = 6
seq.start(spellAction)
step("ability", pc, 8)
flush()
ModifierStack.setFreeAdjustment(4)
assert(step("heal", pc).roll.nMod == 2)
flush()
assert(step("effect", pc).roll.nMod == 3)
flush()
assert(ModifierStack.getSum() == 4 and pool.resource_level == 6)
ModifierStack.reset()
idle()

pool.resource_level = 7
heal.expression = "bad input"
seq.start(spellAction)
step("ability", pc, 10)
flush()
assert(warnings[#warnings] == "gurps_sequence_invalid" and pool.resource_level == 7)
idle()
print("PASS GM stack preservation and invalid expressions")

heal.expression = "2 HP"
local blocked = "SPELL"
EffectManagerGURPS4e.getEffectComps = function(_, tag, _, _, extra)
	if tag == blocked then
		assert(extra.bIgnoreExpire)
		return {{bDisabled = true}}
	end
	return {}
end
local before = disabled
seq.start(spellAction)
assert(disabled == before + 1 and pool.resource_level == 7)
idle()
print("PASS disabled checks skip the sequence")


-- A no-dice effect resolves before CoreRPG flushes delayed changes.
blocked = nil
spellAction.gurpsactions = {effect, {path = "id-5", type = "heal", expression = "1d FP", condition = "success"}}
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
seq.start(spellAction)
step("ability", pc, 9)
flush()
assert(#thrown == 1)
step("heal", pc)
flush()
idle()
print("PASS synchronous effects wait for native delayed updates")

ActionsManager.roll = throw
useSteps({heal})
seq.start(spellAction)
step("ability", pc, 9)
flush()
assert(step("heal",pc).targets[1] == a and pool.resource_level == 7)
flush()
idle()
useSteps({heal}, "self")
seq.start(spellAction)
thrown[1].roll.sGurpsTargets = a.path
step("ability", pc, 9)
flush()
assert(warnings[#warnings] == "gurps_sequence_target" and pool.resource_level == 7)
idle()
seq.start(spellAction)
step("ability",pc,8)
flush()
assert(step("heal",pc).targets[1] == pc)
flush()
idle()
print("PASS self-target validation rejects altered targets")

useSteps({heal})
a.owner = "Player"
OptionsManager.isOption = function(k, v) return k == "REVL" and v == "off" end
seq.start(spellAction)
step("ability", pc, 10)
flush()
assert(step("heal", pc).roll.bSecret)
flush()
idle()
print("PASS GM reveal option protects linked effects")

do
	spellAction.gurpsactions = {heal, effect}
	Session.IsHost, Session.UserName = false, "Pat"
	seq.start(spellAction)
	assert(not step("ability", pc, 9).roll.bSecret)
	Session.IsHost, Session.UserName = true, "GM"
	assert(deliver().type == "gurpssequencebegin")
	deliver()
	deliver()
	assert(#outgoing == 0)
	OptionsManager.isOption = no
	flush()
	assert(step("heal", pc).roll.bSecret)
	flush()
	assert(step("effect", pc).roll.bSecret)
	flush()
	idle()

	a.owner = nil
	local casterCT = records[pc.ct]
	for _,hideAt in ipairs({"ability", "heal"}) do
		seq.start(spellAction)
		casterCT.hidden = hideAt == "ability"
		step("ability", pc, 9)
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
	spellAction.gurpsactions = {heal}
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

pool.min_level, pool.max_level, pool.resource_level = 2, 6, 9
CharManager.onResourceChanged({parent = pool})
assert(pool.resource_level == 6 and CharManager.getResourceColor(pool) == CharManager.COLOR_RESOURCE_MAX)
pool.resource_level = -1
CharManager.onResourceChanged({parent = pool})
assert(pool.resource_level == 2 and CharManager.getResourceColor(pool) == CharManager.COLOR_RESOURCE_MIN)
print("PASS resource limits and colours")

heal.seqtarget = "self"
for _,kind in ipairs({"skill", "spell", "power", "other"}) do
	local parent = node(pc.path .. ".abilities." .. kind .. "list", {parent=pc})
	local ability = node(parent.path .. ".id-5", {parent=parent, name=kind, level=14})
	seq.start(node(ability.path .. ".combataction", {parent=ability, gurpsactions={manual,heal}}))
	local check = step("ability", pc, 7)
	assert(check.roll.sKind == kind:upper())
	flush()
	assert(#thrown == 1 and step("heal",pc).targets[1] == pc)
	flush()
	idle()
end
heal.seqtarget = nil
assert(uses == 1)
print("PASS all ability lists use one native queue without invoking global power handlers")
do
	local saved, oldPer, oldSpells = targets, pc["attributes.perception"], pc["abilities.spelllist"]
	targets, pc["attributes.perception"], pc["abilities.spelllist"] = {a}, 12, {spell}
	local opening = {path="id-1", type="roll", expression=" Per ", rollmod=-1}
	local follow = {path="id-2", type="roll", expression=" reSTORE ", rollmod=2, condition="success"}
	local restore = {path="id-3", type="heal", expression="2 HP", condition="success"}
	local action = node(pc.path .. ".combat.actionlist.id-name", {name="Aid", parent=pc,
		seqtarget="self", gurpsactions={opening, follow, restore}})
	pressRun(action)
	local check = step("ability", pc, 12).roll
	assert(check.sKind == "ATTRIBUTE" and check.nTarget == 12 and check.nMod == -1)
	flush()
	idle()
	Session.IsHost, Session.UserName = false, "Pat"
	pressRun(action)
	step("ability", pc, 11)
	Session.IsHost, Session.UserName = true, "GM"
	flush()
	local extra = step("ability", pc, 8).roll
	assert(extra.sKind == "SPELL" and extra.sAbilityNode == spell.path and extra.nTarget == 13 and extra.nMod == 2)
	flush()
	assert(step("heal", pc).targets[1] == pc)
	flush()
	idle()
	assert(not opening.rolllist and not follow.rollref and follow.expression == " reSTORE ")
	print("PASS name-only player sequences resolve attributes and spells with modifiers and inherited Self")

	local other = node(list.path .. ".id-other", {parent=list, name="Restore", level=16})
	pressRun(action)
	pc["abilities.spelllist"] = {other}
	step("ability", pc, 8)
	flush()
	assert(warnings[#warnings] == "gurps_sequence_changed")
	idle()
	action.gurpsactions = {follow, restore}
	pressRun(action)
	pc["abilities.spelllist"] = {spell}
	assert(step("ability", pc, 9).roll.nTarget == 16)
	flush()
	idle()
	assert(warnings[#warnings] == "gurps_sequence_changed")
	for _,entries in ipairs({{}, {spell, other}}) do
		pc["abilities.spelllist"] = entries
		local count = #warnings
		pressRun(action)
		assert(#warnings == count + 1)
		idle()
	end
	targets, pc["attributes.perception"], pc["abilities.spelllist"] = saved, oldPer, oldSpells
	records[other.path] = nil
	print("PASS missing, ambiguous and replaced name-only checks cannot trigger a success branch")
end
do
	local saved = targets
	targets = {a}
	local opening = {path="id-1", type="roll", level=11, rollmod=-1}
	local restore = {path="id-2", type="heal", expression="2 HP", condition="success"}
	local follow = {path="id-3", type="roll", expression="Focus", level=13, condition="success"}
	local action = node(pc.path .. ".combat.actionlist.id-fixed", {name="Aid", parent=pc,
		seqtarget="self", gurpsactions={opening, restore, follow}})
	assert(seq.hasSequence(action))
	pressRun(action)
	local check = step("ability", pc, 11).roll
	assert(check.nTarget == 11 and check.nMod == -1 and check.sTargetDesc == "Aid")
	flush()
	idle()
	pressRun(action)
	step("ability", pc, 10)
	flush()
	assert(step("heal", pc).targets[1] == pc)
	flush()
	local extra = step("ability", pc, 9).roll
	assert(extra.nTarget == 13 and extra.sTargetDesc == "Focus")
	flush()
	idle()
	Session.IsHost, Session.UserName = false, "Pat"
	pressRun(action)
	assert(step("ability", pc, 10).roll.nTarget == 11)
	Session.IsHost, Session.UserName = true, "GM"
	flush()
	assert(step("heal", pc).targets[1] == pc)
	flush()
	step("ability", pc, 9)
	flush()
	idle()
	print("PASS a player fixed-level opening check preserves inherited Self on the host")
	for _,part in ipairs({opening, follow, action}) do
		pressRun(action)
		local count = #warnings
		local field = part == action and "seqtarget" or "level"
		local old = part[field]
		part[field] = part == action and "targets" or 16
		step("ability", pc, 8)
		flush()
		assert(#warnings == count + 1 and warnings[#warnings] == "gurps_sequence_changed")
		idle()
		part[field] = old
	end
	targets = saved
	print("PASS fixed levels gate success, apply modifiers once and reject pending level or recipient edits")
end
do
	local saved = targets
	local restore = {path="id-1", type="heal", expression="2 HP"}
	local mark = {path="id-2", type="effect", expression="Focus", seqtarget=""}
	local action = node(pc.path .. ".combat.actionlist.id-inherit", {name="Aid", parent=pc,
		seqtarget="self", gurpsactions={restore, mark}})
	for _,selected in ipairs({{a,b}, {}}) do
		targets = selected
		pressRun(action)
		assert(step("heal", pc).targets[1] == pc)
		flush()
		assert(step("effect", pc).targets[1] == pc)
		flush()
		idle()
	end
	targets, mark.seqtarget = {a,b}, "targets"
	pressRun(action)
	assert(step("heal", pc).targets[1] == pc)
	flush()
	local recipients = step("effect", pc).targets
	assert(#recipients == 2 and recipients[1] == a and recipients[2] == b)
	flush()
	idle()
	assert(not restore.seqtarget and action.seqtarget == "self")
	local oldChild = DB.getChild
	local hurt = {path="id-3", type="damage", expression="1d burn"}
	DB.getChild = function(step, key)
		if step == hurt and key == "..." then return action end
		return oldChild(step, key)
	end
	PowerActionManagerCore.performAction(nil, hurt)
	assert(step("damage", pc).targets[1] == pc)
	flush()
	idle()
	DB.getChild = oldChild
	targets = saved
	print("PASS inherited Self works with or without targets and explicit Targets overrides it for one step")
end
do
	local oldPC, savedTargets = ActorManager.isPC, targets
	ActorManager.isPC = function(r) return r == pc end
	local function checks(actor, list)
		return rollStep(actor, list, "id-open", "First aid", 12, {path="id-1"}),
			rollStep(actor, list, "id-extra", "Focus", 10, {path="id-2"})
	end
	local open, extra = checks(pc, "skilllist")
	local npcOpen, npcExtra = checks(a, "abilitieslist")
	local restore = {path="id-3", type="heal", expression="1 HP", name="Recovery", condition="success"}
	local selfRestore = {path="id-3", type="heal", expression="1 HP", name="Recovery", condition="success", seqtarget="self"}
	local miss = {path="id-4", type="effect", expression="Dazed", condition="failure"}
	local skip = {path="id-5", type="heal", expression="1 FP", condition="manual"}
	local function group(actor, first, second)
		local list = node(actor.path .. ".combat.actionlist", {parent=actor})
		return node(list.path .. ".id-1", {name="Aid", parent=list, gurpsactions={miss, skip, second, restore, first}})
	end
	local action, npcAction = group(pc, open, extra), group(a, npcOpen, npcExtra)
	do
		local opener = {path="id-1", type="roll", rolllist="spelllist", rollref="id-1", expression=spell.name, rollmod=-2}
		local follow = {path="id-2", type="roll", rolllist="attribute", rollref="PER", expression="PER", rollmod=2, condition="failure"}
		local savedPer = pc["attributes.perception"]
		pc["attributes.perception"] = 11
		local typed = node(pc.path .. ".combat.actionlist.id-typed", {name="Recovery", parent=pc, gurpsactions={opener, follow}})
		pressRun(typed)
		local firstRoll = step("ability", pc, 12).roll
		assert(firstRoll.sKind == "SPELL" and firstRoll.sAbilityNode == spell.path and firstRoll.nMod == -2)
		flush()
		local nextRoll = step("ability", pc, 11).roll
		assert(nextRoll.sKind == "ATTRIBUTE" and nextRoll.nTarget == 11 and nextRoll.nMod == 2)
		flush()
		idle()
		for _,part in ipairs({opener, follow}) do
			pressRun(typed)
			local count = #warnings
			part.rollmod = part.rollmod - 1
			step("ability", pc, 12)
			flush()
			assert(#warnings == count + 1 and warnings[#warnings] == "gurps_sequence_changed")
			part.rollmod = part.rollmod + 1
			idle()
		end
		pc["attributes.perception"] = savedPer
		print("PASS linked sheet rolls use step modifiers once for branching and reject edits during pending rolls")
	end
	do
		-- Use saved positions that disagree with both record IDs and enumeration order.
		local check = rollStep(pc, "skilllist", "id-ordered", "Ordered", 14, {path="id-3", steporder=1})
		local early = {path="id-2", type="heal", name="Early", expression="1 HP", steporder=2, seqtarget="self"}
		local late = {path="id-1", type="heal", name="Late", expression="2 HP", steporder=3, seqtarget="self"}
		local ordered = node(pc.path .. ".combat.actionlist.id-order", {parent=pc, gurpsactions={late, check, early}})
		pressRun(ordered)
		assert(step("ability", pc, 8).roll.nTarget == 14)
		flush()
		assert(step("heal", pc).roll.sWeapon == "Early")
		flush()
		assert(step("heal", pc).roll.sWeapon == "Late")
		flush()
		idle()
		pressRun(ordered)
		early.steporder, late.steporder = 3, 2
		step("ability", pc, 8)
		flush()
		assert(warnings[#warnings] == "gurps_sequence_changed")
		idle()
		local link = node(spell.path .. ".combataction", {parent=spell, gurpsactions={early,late}})
		pressRun(link)
		assert(step("ability", pc, 8).roll.sAbilityNode == spell.path)
		flush()
		assert(step("heal", pc).roll.sWeapon == "Late")
		flush()
		assert(step("heal", pc).roll.sWeapon == "Early")
		flush()
		idle()
		print("PASS saved step order controls opening checks and linked follow-ups and invalidates pending branch edits")
	end
	do
		local listNode = node(a.path .. ".abilities.abilitieslist", {parent=a})
		local ability = node(listNode.path .. ".id-1", {name="Recovery", level=13, parent=listNode})
		local entry = node(ability.path .. ".combataction", {parent=ability, gurpsactions={selfRestore}})
		assert(AbilityActionManager.getSheetActionSource(entry.path) == a.path)
		assert(AbilityActionManager.getSheetActionSource("npc.id-1.traits.combataction") == "npc.id-1")
		assert(not AbilityActionManager.getSheetActionSource(pc.path .. ".abilities.abilitieslist.id-1.combataction"))
		assert(not AbilityActionManager.getSheetActionSource("other.id-1.traits.combataction"))
		assert(seq.hasSequence(entry))
		for _,button in ipairs({"ability", "linkedability", "run"}) do
			if button == "run" then
				pressRun(entry)
			else
				local roll = RollableManager.getKind({["rollable_button_" .. button]=true})
				roll.roll(nil, nil, button == "ability" and ability or entry, a)
			end
			local check = step("ability", a, 7).roll
			assert(check.sAbilityNode == ability.path and check.sKind == "ABILITY" and check.nTarget == 13)
			flush()
			if button == "linkedability" then
				assert(not check.sGurpsUse and not check.sGurpsAction)
			else
				assert(step("heal", a).targets[1] == a)
				flush()
			end
			idle()
		end
		local traits = node(a.path .. ".traits", {parent=a})
		local trait = node(traits.path .. ".combataction", {parent=traits, gurpsactions={npcOpen,selfRestore}})
		assert(seq.hasSequence(trait) and not AbilityActionManager.getOpeningAbility(trait))
		seq.start(trait)
		step("ability", a, 7)
		flush()
		assert(step("heal", a).targets[1] == a)
		flush()
		idle()
		print("PASS NPC Combat dice roll once while Run and the original ability trigger follow-ups")
	end
	targets = {a, b}
	seq.start(action)
	assert(step("ability",pc,8).roll.sTargetDesc == "First aid")
	flush()
	assert(#thrown == 1 and thrown[1].roll.sType == "ability", "opener completion skipped a pending check")
	-- An unrelated completion from the same actor must not advance the queue either.
	core.notifyActionRollCompleted(pc, nil, {sType="ability"})
	flush()
	assert(#thrown == 1 and core.peekActorActionQueueData(pc).tSet[1].sType == thrown[1].roll.sGurpsStep)
	local second = step("ability",pc,16)
	assert(second.roll.sTargetDesc == "Focus" and #(second.targets or {}) == 0)
	flush()
	assert(step("heal",pc).roll.sWeapon == "Recovery")
	step("heal",pc)
	flush()
	idle()
	-- The first check alone determines the branch, even when the next check succeeds.
	targets = {b}
	Session.IsHost, Session.UserName = false, "Pat"
	seq.start(npcAction)
	idle()
	seq.start(action)
	step("ability",pc,16)
	Session.IsHost, Session.UserName = true, "GM"
	flush()
	step("ability",pc,7)
	flush()
	assert(step("effect",pc).targets[1] == b)
	flush()
	idle()
	npcAction.gurpsactions = {npcExtra, selfRestore, npcOpen}
	seq.start(npcAction)
	step("ability",a,8)
	flush()
	step("ability",a,9)
	flush()
	assert(step("heal",a).targets[1] == a)
	flush()
	assert(not core.peekActorActionQueueData(a))
	idle()
	-- An NPC's shortcut can stop resolving before its follow-up dice land.
	npcAction.gurpsactions = {npcOpen, npcExtra}
	seq.start(npcAction)
	step("ability",a,8)
	flush()
	local pending = table.remove(thrown, 1)
	assert(pending.roll.sGurpsStep)
	-- A queued targeted use from the same NPC is stale as well.
	npcAction.gurpsactions = {npcOpen, restore}
	seq.start(npcAction)
	step("ability",a,8)
	flush()
	removeCT(a)
	local missing = decodeActors({{recordname=a.path}})
	assert(not missing and not core.peekActorActionQueueData(a))
	ActionsManager.resolveAction(missing, nil, pending.roll)
	flush()
	node(a.path, a)
	npcAction.gurpsactions = {npcOpen, npcExtra}
	seq.start(npcAction)
	step("ability",a,8)
	flush()
	assert(step("ability",a,9).roll.sTargetDesc == "Focus")
	flush()
	assert(not core.peekActorActionQueueData(a))
	idle()
	print("PASS deleted NPC checks release the queue before a tracker path is reused")
	action.gurpsactions = {restore, skip}
	seq.start(action)
	assert(step("heal",pc).targets[1] == b)
	flush()
	idle()
	-- A manual roll moved into first place must never become an opening check.
	action.gurpsactions = {rollStep(pc, "skilllist", "id-manual", "Manual", 10, {path="id-1", condition="manual"}), restore, miss}
	assert(seq.hasSequence(action))
	seq.start(action)
	assert(step("heal",pc).targets[1] == b)
	flush()
	idle()
	targets, action.gurpsactions = {}, {open, extra}
	seq.start(action)
	step("ability",pc,9)
	flush()
	assert(core.peekActorActionQueueData(pc), "the last check must remain queued until it resolves")
	step("ability",pc,10)
	flush()
	idle()
	-- No opener means success. A failure-only effect cannot require a target.
	action.gurpsactions = {miss, rollStep(pc, "skilllist", "id-late", "Late check", 12, {path="id-6"})}
	seq.start(action)
	step("ability",pc,10)
	flush()
	idle()
	action.gurpsactions = {open, extra}
	seq.start(action)
	table.insert(action.gurpsactions, miss)
	step("ability",pc,8)
	flush()
	step("ability",pc,10)
	flush()
	idle()
	-- A later check cannot run against a replacement of the original actor.
	local third = rollStep(pc, "skilllist", "id-third", "Will", 11, {path="id-3"})
	action.gurpsactions = {open, extra, third}
	seq.start(action)
	step("ability",pc,9)
	flush()
	removeCT(pc)
	node(pc.ct, {actor=pc})
	step("ability",pc,10)
	flush()
	idle()
	-- Manual steps and the unselected branch are independent of a pending roll.
	targets, action.gurpsactions = {b}, {open, restore, miss, skip}
	seq.start(action)
	miss.expression, skip.expression = "Slow", "2 FP"
	step("ability",pc,8)
	flush()
	step("heal",pc)
	flush()
	idle()
	seq.start(action)
	restore.expression = "9 HP"
	step("ability",pc,8)
	flush()
	assert(warnings[#warnings] == "gurps_sequence_changed" and #thrown == 0)
	idle()
	print("PASS targetless checks wait for dice, reject replaced casters and respect pending branch edits")
	local book = node("npc.id-7@Bestiary Vol. 2", {ct=""})
	local bookOpen, bookExtra = checks(book, "abilitieslist")
	local bookAction = node("npc.id-7.combat.actionlist.id-1@Bestiary Vol. 2", {
		parent=book, name="Focus", gurpsactions={bookOpen, bookExtra}})
	local resolve = ActorManager.resolveActor
	ActorManager.resolveActor = function(v)
		if v == book then return book end
		return resolve(v)
	end
	seq.start(bookAction)
	step("ability",book,8)
	flush()
	removeCT(a)
	node(a.path, a)
	assert(core.peekActorActionQueueData(book).bRolling)
	step("ability",book,10)
	flush()
	assert(not core.peekActorActionQueueData(book))
	ActorManager.resolveActor = resolve
	idle()
	print("PASS module NPC sequences preserve qualified actor paths outside the tracker")
	ActorManager.isPC, targets = oldPC, savedTargets
end
print("PASS named PC and NPC sequences, player ownership, repeated checks, conditions and no opening roll")
do
	local old, saved = ModifierStack.getTargeting, targets
	ModifierStack.getTargeting, targets = no, {b}
	local action = node(spell.path .. ".combataction", {parent=spell,
		gurpsactions={{path="id-1", type="heal", expression="1 HP"}}})
	for _,kind in ipairs({"spell", "linkedability"}) do
		local button = RollableManager.getKind({["rollable_button_" .. kind]=true})
		button.roll(nil, nil, kind == "spell" and spell or action, pc)
		assert(not step("ability",pc,8).roll.sGurpsUse)
		flush()
		idle()
	end
	local roll = AbilityActionManager.getCheck(spell)
	roll.bGurpsSheetRoll = true
	ActionsManager.actionDirect(pc, "ability", {roll}, {{a}})
	assert(step("ability",pc,8).roll.sGurpsTargets == a.path)
	flush()
	assert(step("heal",pc).targets[1] == a)
	flush()
	idle()
	action.gurpsactions[1].seqtarget = "self"
	RollableManager.getKind({rollable_button_spell=true}).roll(nil, nil, spell, pc)
	step("ability",pc,8)
	flush()
	assert(step("heal",pc).targets[1] == pc)
	flush()
	idle()
	ModifierStack.getTargeting, targets = old, saved
	print("PASS disabled targeting ignores selections for sheet and Combat rolls but allows drops and Self")
	local blank = {path="id-2", type="damage", expression="   "}
	action.gurpsactions[2] = blank
	local button = RollableManager.getKind({rollable_button_spell=true})
	button.roll(nil, nil, spell, pc)
	step("ability",pc,8)
	flush()
	assert(step("heal",pc).targets[1] == pc)
	flush()
	idle()
	targets = {}
	action.gurpsactions[1] = rollStep(pc, "skilllist", "id-eleven", "Eleven", 11, {path="id-1"})
	button.roll(nil, nil, spell, pc)
	step("ability",pc,8)
	flush()
	assert(step("ability",pc,10).roll.nTarget == 11)
	flush()
	idle()
	targets = saved
	print("PASS empty saved steps neither invalidate a configured branch nor require targets")
end
do
	local saved = targets
	local hurt = {path="id-1", type="damage", expression="1d burn", seqtarget="targets"}
	local restore = {path="id-2", type="heal", expression="2 HP", seqtarget="self"}
	local mark = {path="id-3", type="effect", expression="Marked", seqtarget="targets"}
	local focus = {path="id-4", type="effect", expression="Focus", seqtarget="self"}
	local ability = node(list.path .. ".id-77", {parent=list, name="Mixed", level=13})
	local action = node(ability.path .. ".combataction", {parent=ability,
		gurpsactions={hurt, restore, mark, focus}})
	targets, pool.resource_level = {a,b}, 7
	Session.IsHost, Session.UserName = false, "Pat"
	pressRun(action)
	targets = {pc}
	step("ability", pc, 8)
	Session.IsHost, Session.UserName = true, "GM"
	flush()
	assert(#thrown == 2 and step("damage",pc).targets[1] == a)
	assert(step("damage",pc).targets[1] == b)
	flush()
	assert(#thrown == 1 and step("heal",pc).targets[1] == pc)
	flush()
	local marked = step("effect",pc).targets
	assert(#marked == 2 and marked[1] == a and marked[2] == b)
	flush()
	local focused = step("effect",pc).targets
	assert(#focused == 1 and focused[1] == pc and pool.resource_level == 7)
	flush()
	idle()
	print("PASS mixed player sequence keeps selected recipients separate and applies Self once in order")

	targets = {b}
	pressRun(action)
	restore.seqtarget = "targets"
	step("ability", pc, 8)
	flush()
	assert(warnings[#warnings] == "gurps_sequence_changed" and pool.resource_level == 7)
	idle()
	restore.seqtarget = "self"
	-- All Self steps work with targeting off, even with another actor selected.
	local oldTarget = ModifierStack.getTargeting
	ModifierStack.getTargeting = no
	hurt.seqtarget, mark.seqtarget = "self", "self"
	pressRun(action)
	step("ability", pc, 8)
	flush()
	for _,kind in ipairs({"damage","heal","effect","effect"}) do
		assert(step(kind, pc).targets[1] == pc)
		flush()
	end
	idle()
	-- The host must not read a pending Self snapshot as a selection for damage.
	Session.IsHost, Session.UserName = false, "Pat"
	pressRun(action)
	hurt.seqtarget, mark.seqtarget = "targets", "targets"
	step("ability", pc, 8)
	Session.IsHost, Session.UserName = true, "GM"
	flush()
	assert(pool.resource_level == 7)
	idle()
	ModifierStack.getTargeting = oldTarget
	print("PASS Self-only sequences ignore selection and delayed starts reject a change to mixed targeting")
	targets = {}
	pressRun(action)
	step("ability", pc, 8)
	flush()
	assert(step("heal",pc).targets[1] == pc)
	flush()
	assert(step("effect",pc).targets[1] == pc and pool.resource_level == 7)
	flush()
	idle()
	restore.condition, focus.condition = "failure", "failure"
	pressRun(action)
	step("ability", pc, 8)
	flush()
	assert(warnings[#warnings] == "gurps_sequence_target" and pool.resource_level == 7)
	idle()
	print("PASS missing selections skip Targets, recipient edits cancel pending branches before dispatch")

	local group = node(pc.path .. ".combat.actionlist.id-77", {parent=pc, name="Test",
		gurpsactions={hurt, restore}})
	hurt.seqtarget, restore.seqtarget, restore.condition = "self", "targets", ""
	targets = {b}
	seq.start(group)
	assert(step("damage",pc).targets[1] == pc)
	flush()
	assert(step("heal",pc).targets[1] == b)
	flush()
	idle()
	local oldChild = DB.getChild
	DB.getChild = function(_,key) assert(key == "..."); return group end
	ModifierStack.getTargeting = no
	PowerActionManagerCore.performAction(nil, hurt)
	assert(step("damage",pc).targets[1] == pc)
	flush()
	idle()
	DB.getChild, ModifierStack.getTargeting, targets = oldChild, oldTarget, saved
	print("PASS standalone sequences can start with Self and direct Self clicks ignore selected targets")
end
do
	local saved = targets
	local ability = node(list.path .. ".id-85", {parent=list, name="Bind", level=13})
	local action = node(ability.path .. ".combataction", {parent=ability, showincombat=1})
	local check = rollStep(pc, "skilllist", "id-bind", "Bind check", 11, {path="id-1", seqtarget="targets", condition="success"})
	local mark = {path="id-2", type="effect", expression="Marked", condition="success"}
	local restore = {path="id-3", type="heal", expression="1 HP", condition="failure"}
	action.gurpsactions = {check, mark, restore}
	targets = {a,b}
	seq.start(action)
	assert(step("ability", pc, 8).roll.sAbilityNode == ability.path)
	flush()
	assert(#thrown == 1 and step("ability",pc,7).roll.nTarget == 11)
	flush()
	local applied = step("effect",pc).targets
	assert(#applied == 2 and applied[1] == a and applied[2] == b)
	flush()
	idle()
	seq.start(action)
	step("ability",pc,17)
	flush()
	assert(step("heal",pc).targets[1] == a)
	assert(step("heal",pc).targets[1] == b)
	flush()
	idle()
	records[pc.path .. ".abilities.skilllist.id-bind"] = nil
	seq.start(action)
	step("ability",pc,8)
	flush()
	assert(warnings[#warnings] == "gurps_sequence_invalid" and #thrown == 0, "a missing Roll entry was skipped")
	idle()
	targets = saved
	print("PASS Roll steps check the caster once without filtering targets and a missing entry stops the branch")
end
do
	local actions, injury = ActionsManagerGURPS4e, InjuryManager
	local oldControl, oldOption, oldAdd = Input.isControlPressed, OptionsManager.isOption, Comm.addChatMessage
	local oldMessage, oldOutput, oldHeal, oldDamage = actions.createActionMessage, actions.outputRollMessage, injury.applyHealing, injury.queueDamageEntry
	local oldDisplay, oldDead, oldTotal = ActorManager.getDisplayName, ActionInjury.isDead, Utility.getDiceTotal
	local recipients, oldIdentity = {}, ChatIdentityManager
	ChatIdentityManager = {getActorAsset = noop, getDiceTowerAsset = noop}
	Input.isControlPressed, Comm.addChatMessage = yes, noop
	OptionsManager.isOption = function(k, v) return k == "TBOX" and v == "on" end
	actions.createActionMessage = function() return {text="test"} end
	actions.outputRollMessage = noop
	ActorManager.getDisplayName, ActionInjury.isDead = identity, no
	Utility.getDiceTotal = function(dice) return #dice > 0 and 2 or 0 end
	injury.applyHealing = function(target) table.insert(recipients, target) end
	injury.queueDamageEntry = function(_, target) table.insert(recipients, target) end
	results.heal, results.damage = ActionHeal.onRoll, ActionDamage.onRoll
	local oldApply, oldCT, oldFaction = EffectManager.addEffectByTable, ActorManager.hasCT, ActorManager.isFaction
	ActorManager.hasCT, ActorManager.isFaction = yes, yes
	local appliedEffect
	EffectManager.addEffectByTable = function(target, data)
		table.insert(recipients, target)
		appliedEffect = data
	end
	results.effect = ActionEffect.onEffect
	local tRolls = {
		heal = {ActionHeal.getRoll("Restore", "", "2 HP")},
		damage = ActionDamage.getRolls(pc, "Restore", "", "1d burn"),
		effect = {ActionEffect.getRoll(pc, {sName = "DX: 2", nDuration = 3}, {})},
	}
	for _,kind in ipairs({"heal", "damage", "effect"}) do
		Session.IsHost = false
		actions.performMultiAction(nil, pc, kind, tRolls[kind], pc)
		Session.IsHost = true
		DiceTowerManager.handleDiceTower(table.remove(outgoing, 1).msg)
		assert(step(kind, pc).roll.bTower)
		flush()
		assert(recipients[#recipients] == pc, kind .. " from the tower lost its Self recipient")
		idle()
	end
	assert(#recipients == 3)
	assert(appliedEffect.sName == "DX: 2", "the tower changed the effect to " .. appliedEffect.sName)
	assert(appliedEffect.nGMOnly == 1 and appliedEffect.nDuration == 3)
	local comp = EffectManager.parseEffectCompSimple(appliedEffect.sName)
	assert(comp.type == "DX" and comp.mod == 2)
	Session.IsHost = false
	actions.performMultiAction(nil, pc, "effect", {ActionEffect.getRoll(pc, {sName="Prone"}, {})}, pc)
	Session.IsHost = true
	DiceTowerManager.handleDiceTower(table.remove(outgoing, 1).msg)
	step("effect", pc)
	flush()
	assert(appliedEffect.sName == "Prone" and appliedEffect.nGMOnly == 1 and recipients[4] == pc)
	idle()
	EffectManager.addEffectByTable, ActorManager.hasCT, ActorManager.isFaction = oldApply, oldCT, oldFaction
	Input.isControlPressed, OptionsManager.isOption, Comm.addChatMessage = oldControl, oldOption, oldAdd
	actions.createActionMessage, actions.outputRollMessage, injury.applyHealing, injury.queueDamageEntry = oldMessage, oldOutput, oldHeal, oldDamage
	ActorManager.getDisplayName, ActionInjury.isDead, Utility.getDiceTotal = oldDisplay, oldDead, oldTotal
	ChatIdentityManager = oldIdentity
	results.heal, results.damage, results.effect = nil, nil, nil
	print("PASS secret Self steps sent through the dice tower keep the acting character as recipient")
	print("PASS native tower effects preserve the first modifier, posture name, duration and privacy")
end
do
	local actions = AbilityActionManager
	for _, path in ipairs({"traits.adslist", "traits.perkslist", "traits.disadslist", "traits.quirkslist",
			"traits.featureslist", "abilities.skilllist", "abilities.spelllist", "abilities.powerlist", "abilities.otherlist"}) do
		local listNode = node(pc.path .. "." .. path, {parent=pc})
		local parent = node(listNode.path .. ".id-99", {parent=listNode, name=path, level=13})
		local action = node(parent.path .. ".combataction", {parent=parent, gurpsactions={
			rollStep(pc, "skilllist", "id-opener", path, 12, {path="id-1"}),
			{path="id-2", type="heal", expression="1 HP", condition="success", seqtarget="self"}
		}})
		assert(actions.getSheetActionSource(action.path) == pc.path)
		local kind = path:match("^abilities%.(%a+)list$")
		Session.IsHost, Session.UserName = false, "Pat"
		if kind then
			table.remove(action.gurpsactions, 1)
			assert(seq.hasSequence(action) and actions.getOpeningAbility(action) == parent)
			local button = RollableManager.getKind({["rollable_button_" .. kind]=true})
			button.preview(nil, parent, pc)
			idle()
			button.roll(nil, nil, parent, pc)
		else
			seq.start(action)
		end
		assert(#thrown == 1)
		local check = step("ability", pc, 8).roll
		assert(check.sTargetDesc == path and check.sGurpsAction == action.path)
		if kind then
			assert(check.sAbilityNode == parent.path and check.sKind == kind:upper() and check.nTarget == 13)
		end
		Session.IsHost, Session.UserName = true, "GM"
		flush()
		local result = step("heal", pc)
		assert(result.roll.sWeapon == path and result.targets[1] == pc)
		flush()
		idle()
		if kind then
			-- Combat dice use the live level without starting a sequence on either outcome.
			local button = RollableManager.getKind({rollable_button_linkedability = true})
			parent.level, action.showincombat = 15, 1
			local savedTargets = targets
			targets = {b}
			for _,result in ipairs({8, 17}) do
				action.gurpsactions[1].condition = result == 8 and "success" or "failure"
				button.roll(nil, nil, action, pc)
				local fromCombat = step("ability", pc, result).roll
				assert(fromCombat.sAbilityNode == parent.path and fromCombat.nTarget == 15)
				assert(not fromCombat.sGurpsUse and not fromCombat.sGurpsAction)
				flush()
				idle()
			end
			pressRun(action)
			assert(step("ability", pc, 17).roll.sGurpsAction == action.path)
			flush()
			assert(step("heal", pc).targets[1] == pc)
			flush()
			idle()
			action.gurpsactions[1].seqtarget, targets = nil, {}
			local before = #warnings
			button.roll(nil, nil, action, pc)
			assert(not step("ability", pc, 17).roll.sGurpsUse and #warnings == before)
			flush()
			idle()
			pressRun(action)
			assert(#warnings == before + 1 and warnings[#warnings] == "gurps_sequence_target")
			idle()
			targets = {b}
			pressRun(action)
			targets = {a}
			step("ability", pc, 17)
			flush()
			assert(step("heal", pc).targets[1] == b)
			flush()
			idle()
			targets = savedTargets
			action.gurpsactions[1].condition = "manual"
			assert(not seq.hasSequence(action))
			button.roll(nil, nil, action, pc)
			assert(not step("ability", pc, 9).roll.sGurpsUse)
			flush()
			idle()
			-- A user-added Roll in first position is a conditional follow-up.
			action.gurpsactions = {rollStep(pc, "skilllist", "id-ten", "Ten", 10, {path="id-1", condition="success"})}
			assert(not actions.getOpeningStep(action))
			pressRun(action)
			step("ability", pc, 17)
			flush()
			idle()
			pressRun(action)
			step("ability", pc, 8)
			flush()
			assert(step("ability", pc, 10).roll.nTarget == 10)
			flush()
			idle()
		end
	end
	assert(not actions.getSheetActionSource(pc.path .. ".traits.resourcelist.id-1.combataction"))
	assert(not actions.getSheetActionSource(pc.path .. ".abilities.adslist.id-1.combataction"))
	print("PASS Combat dice for skills, spells, powers and other abilities skip follow-ups and target checks while Run executes them")
	print("PASS player sequences on all nine trait and ability lists use the source name and independent settings")
end
do
	local cm = ConsciousnessManager
	local pending = {path = pc.ct .. ".injuryrolls.id-held"}
	local due, afterAction, requests = false, false, 0
	ActionInjury.isCombatant = function(actor) return actor == pc and records[pc.ct] ~= nil end
	ActionInjury.isInScope = yes
	ActionInjury.getCombatantMode = function() return ActionInjury.MODE_MANUAL end
	cm.getActiveEffect = function() if due then return {} end end
	cm.getRollModifier = function() return 0 end
	InjuryRollPendingManager.getPendingNodes = function(actor, kind)
		assert(actor == pc and kind == "consciousness")
		requests = requests + 1
		return {pending}
	end
	InjuryRollPendingManager.findPendingNode = function(path) return path == pending.path and pending end
	OptionsManager.isOption = function(k,v) return afterAction and k == "CONSCROLL" and v == "after" end
	local check = rollStep(pc, "skilllist", "id-held", "Focus", 12, {path="id-2"})
	local action = node(pc.path .. ".combat.actionlist.id-held", {parent=pc, name="Recover", gurpsactions={
		{path="id-1", type="heal", expression="1d HP"}, check, {path="id-3", type="effect", expression="Done"}}})
	local nextAction = node(pc.path .. ".combat.actionlist.id-next", {parent=pc, name="Next",
		gurpsactions={{path="id-1", type="heal", expression="3 FP"}}})
	local function start()
		targets, due, requests = {a}, true, 0
		seq.start(action)
		assert(step("heal", pc).targets[1] == a)
		flush()
	end
	start()
	assert(requests == 1 and #thrown == 0, "linked ability skipped the pending consciousness roll")
	targets = {b}
	ModifierStack.setFreeAdjustment(4)
	due = false
	cm.resolveWaiter(pc, true)
	cm.resolveWaiter(pc, true)
	assert(#thrown == 1 and step("ability", pc, 9).roll.nMod == 0)
	flush()
	assert(step("effect", pc).targets[1] == a)
	flush()
	assert(ModifierStack.getSum() == 4)
	ModifierStack.reset()
	idle()
	print("PASS linked checks wait for consciousness and resume once with the original targets and modifiers")

	for _,outcome in ipairs({"failure", "remove", "delete"}) do
		start()
		assert(requests == 1 and #thrown == 0)
		if outcome == "delete" then
			local selfAction = node(pc.path .. ".combat.actionlist.id-self", {parent=pc, name="Self",
				gurpsactions={{path="id-1", type="heal", expression="1 HP", seqtarget="self"}}})
			seq.start(selfAction)
		end
		seq.start(nextAction)
		assert(#thrown == 0)
		due = false
		if outcome == "failure" then
			cm.resolveWaiter(pc, false)
		elseif outcome == "remove" then
			cm.onPendingRemoved(pc.ct, pending.path)
		else
			removeCT(pc)
			node(pc.ct, {actor=pc})
		end
		cm.resolveWaiter(pc, true)
		assert(#thrown == 1 and step("heal", pc).roll.sPool == "FP", "expected only the next surviving use")
		flush()
		idle()
	end
	print("PASS failed, removed and deleted consciousness holds retire only the affected sequence")

	start()
	core.dequeueActorActionQueueData(pc)
	due = false
	seq.start(nextAction)
	cm.resolveWaiter(pc, true)
	assert(#thrown == 1 and step("heal", pc).roll.sPool == "FP")
	flush()
	idle()
	print("PASS a late consciousness success cannot restart a cleared sequence")

	afterAction = true
	start()
	assert(requests == 0 and #thrown == 1)
	step("ability", pc, 9)
	flush()
	assert(requests == 1)
	due = false
	cm.resolveWaiter(pc, true)
	step("effect", pc)
	flush()
	idle()
	print("PASS After Action still requests consciousness after the linked roll")
end
assert(PowerActionManagerCore.callActionTypeFunction("fnExtension", heal, {sType="heal"}) == "retained")
local built = 0
PowerActionManagerCore.overrideActionType("heal", {fnGetGurpsRolls=function(n, data)
	built = built + 1
	assert(n == heal and data.rActor == pc and data.sName == "Restore")
	return {ActionHeal.getRoll(data.sName, "", "1 HP")}
end})
assert(#AbilityActionManager.getLinkedRolls(heal,pc,"Restore") == 1 and built == 1)
print("PASS per-type extension metadata and single linked dispatch")
