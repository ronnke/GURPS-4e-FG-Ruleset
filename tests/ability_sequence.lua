-- Real CoreRPG dispatch, queue and completion handling, with controlled dice and OOB delivery.
local function noop() end
local function identity(x) return x end
local function no() return false end
local function yes() return true end
Session = {IsHost = false, UserName = "GM"}
local userEvents, activeUsers, identities = {}, {}, {}
User = {
	getActiveUsers = function() return activeUsers end,
	getActiveIdentities = function(user) return identities[user or Session.UserName] or {} end,
	addEventHandler = function(event, fn)
		local previous = userEvents[event]
		userEvents[event] = function(...)
			if previous then previous(...) end
			fn(...)
		end
	end,
}
Interface = {getString = identity}
Input = {isControlPressed = no, isShiftPressed = no}
local contestOptions = {scope="all", gm="on", player="prompt", sharing="on", callbacks={}}
OptionsManager = {
	isOption = no,
	getOption = function(k)
		if k == "AUTOCONTESTRES" then return contestOptions.scope end
		if k == "PROMPTCONTEST" then return Session.IsHost and contestOptions.gm or contestOptions.player end
		if k == "SHRR" then return contestOptions.sharing end
	end,
	registerCallback = function(k,fn) contestOptions.callbacks[k] = fn end,
}
Utility = {encodeJSON = identity, decodeJSON = identity, getDiceTotal = function() return 0 end}
local handlers, outgoing, warnings, thrown, records, slash = {}, {}, {}, {}, {}, {}
OOBManager = {registerOOBMsgHandler = function(k, fn) handlers[k] = fn end}
Comm = {
	registerSlashHandler = function(k, fn) slash[k] = fn end,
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
local heal = {path = "id-1", type = "gain", expression = "2 HP", condition = "success"}
local effect = {path = "id-2", type = "effect", expression = "Light; PER: 1", duration = 3}
local fail = {path = "id-3", type = "effect", expression = "Dazed", condition = "failure"}
local manual = {path = "id-4", type = "gain", expression = "1d HP", condition = "manual"}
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
	getPath = function(v, ...)
		return table.concat({type(v) == "string" and v or v.path, ...}, ".")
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
		assertPromptPath(key)
		v[key] = value
		local changed = dbHandlers[CombatManager.CT_COMBATANT_PATH .. "." .. key .. ":onUpdate"]
		if changed then changed({parent = v}) end
	end,
	getChildList = function(v, key)
		local result = {}
		for i,value in ipairs(v[key] or {}) do result[i] = value end
		return result
	end,
	deleteNode = noop,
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
CombatManager.isCTHidden = function(v)
	v = ActorManager.resolveActor(v) or v
	return v and v.hidden
end
ActorManager.isFaction = function(v, f) return v == pc and f == "friend" end
ActorManager.isVisible = function(v) return not CombatManager.isCTHidden(v) end
ActionInjury.isCombatant = no
DiceRollManager.resolveAction = noop
DiceRollManager.getActorDiceSkin = noop
EffectQueryManagerGURPS4e.getEffectComps = function() return {} end
EffectVarManager.onInit()
Session.IsHost = true
local seq = AbilitySequenceManager
local core = ActionsPerformManager
local after = 0
GameManager.setMultiKeyFunction("onActionPostResolve", "ability", function() after = after + 1 end)
ActionAbility.onInit()
do
	local parse = EffectManager.parseEffectCompSimple
	EffectManager.parseEffectCompSimple = function(s) return EffectAmountManager.parseEffectCompSimple(s, parse) end
end
ActionPool.onInit()
ActionDamage.onInit()
ActionsManagerGURPS4e.onInit()
local uses = 0
PowerManagerCore.registerPowerHandlers({fnUsePower=function() uses = uses + 1 end})
AbilityActionManager.onInit()
PowerManagerCore.usePower(spell)
assert(uses == 1 and PowerManagerCore.getPowerActionsPath() == "actions")
CombatManager.initTrackers()
core.onInit()
ConsciousnessManager.onInit()
seq.onInit()
ActionContest.onInit()
ActionContest.onTabletopInit()
PromptManager.onInit()
ContestPromptManager.onInit()
SequenceThrowManager.onInit()
SequenceThrowManager.onTabletopInit()
assert(not handlers.gurpsresist and not handlers.gurpsresistresult)
local nativeRoll = ActionsManager.roll
ActionsManager.roll = function(actor, selected, roll)
	table.insert(thrown, {actor = actor, targets = selected, roll = roll})
end
-- Enable real result handlers selectively when testing delivery.
local results = {}
local abilityResult = ActionAbility.onRoll
ActionAbility.onRoll = noop
for _,kind in ipairs({"ability", "cost", "gain", "damage", "effect"}) do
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
local function currentContext()
	local entry = assert(seq.getCurrentStep(pc, thrown[1].roll.sGurpsStep))
	assert(not entry.rGurpsRoll.tGurpsContext and not thrown[1].roll.tGurpsContext)
	return assert(entry.tGurpsContext)
end

--
-- Range on ability rolls. The combatants stand on one line, so a distance is the difference in yards.
--

local yards = {}
local function name(actor) return actor and actor.name or "" end
local function placeOnMap(tPositions)
	yards = tPositions
	ActorManager.getToken, ActorManager.resolveDisplayName, ActorManager.getDisplayName = identity, name, name
	TokenManager = {getImageGridUnits = function() return 1, "yd" end}
	TokenManagerGURPS4e.getDistanceBetween = function(x, y)
		if yards[x] and yards[y] then return math.abs(yards[x] - yards[y]), math.abs(yards[x] - yards[y]) end
	end
end
local function newSpellAction(mode, steps)
	return node(spell.path .. ".combataction", {parent = spell, rollrange = mode, gurpsactions = steps or {}})
end
local function dragSpell(kind)
	local drag = newDragData()
	ActorManager.getRecordType = function() return "charsheet" end
	RollableManager.getKind({["rollable_button_" .. kind] = true}).roll(drag, nil, kind == "spell" and spell or DB.getChild(spell, "combataction"), pc)
	assert(#thrown == 0)
	return drag
end
local function selfStep() return {path = "id-1", type = "gain", expression = "1 HP", seqtarget = "self"} end
local function clickSpell() RollableManager.getKind({rollable_button_spell = true}).roll(nil, nil, spell, pc) end
local function finishSelf(count)
	for _ = 1, count do
		flush()
		assert(step("gain", pc).targets[1] == pc)
	end
	flush()
	idle()
end
local function goTower()
	Input.isControlPressed, Comm.addChatMessage = yes, noop
	OptionsManager.isOption = function(k, v) return k == "TBOX" and v == "on" end
	ChatIdentityManager = {getActorAsset = noop, getDiceTowerAsset = function() return {icon = "dicetower"} end}
	Session.IsHost, Session.UserName = false, "Pat"
end

case("the opening roll takes its range penalty from the sheet, Run, the Combat dice, a drop and a hotkey", function()
	placeOnMap({[pc] = 0, [a] = 5, [b] = 30})
	targets = {a}
	for mode,penalty in pairs({[""] = 0, yard = -5, table = -2, unknown = 0}) do
		for _,steps in ipairs({{}, {selfStep()}}) do
			local action = newSpellAction(mode, steps)
			local routes = {
				clickSpell,
				function() RollableManager.getKind({rollable_button_linkedability = true}).roll(nil, nil, action, pc) end,
			}
			if #steps > 0 then
				table.insert(routes, function() pressRun(action) end)
			end
			for i,route in ipairs(routes) do
				route()
				local roll = step("ability", pc, 8).roll
				local text = penalty ~= 0 and string.format("[SPELL] [gurps_action_range %+d]", penalty) or "[SPELL]"
				assert(roll.nMod == penalty and roll.sDesc == text, string.format("%s, route %d: %+d %s", mode, i, roll.nMod, roll.sDesc))
				finishSelf(i ~= 2 and #steps or 0)
			end
		end
	end

	-- A drop measures to the combatant it lands on, whatever is selected
	for kind,rolls in pairs({spell = 1, linkedability = 0}) do
		newSpellAction("yard", {selfStep()})
		ActionsManager.actionDrop(dragSpell(kind), b)
		assert(step("ability", pc, 3).roll.nMod == -30, kind)
		finishSelf(rolls)
	end

	-- A hotkey saved with another setting reads the current one
	local contest = {path = "id-2", type = "contest", expression = "WILL", contestkind = "attribute"}
	for _,kind in ipairs({"spell", "linkedability"}) do
		for _,saved in ipairs({"", "yard"}) do
			for _,steps in ipairs({{}, {selfStep()}, {contest}}) do
				newSpellAction(saved, steps)
				local hotkey = dragSpell(kind)
				DB.getChild(spell, "combataction").rollrange = "table"
				assert(ActionsManager.actionHotkey(hotkey))
				assert(step("ability", pc, 3).roll.nMod == -2, kind .. " saved as " .. saved)
				flush()
				if kind == "spell" and steps[1] == contest then
					ActionContest.cancel(table.remove(thrown, 1).roll.sGurpsContest)
				elseif kind == "spell" and steps[1] then
					assert(step("gain", pc))
				end
				flush()
				idle()
			end
		end
	end

	-- A Roll step keeps its own setting, even for the same spell
	local action = newSpellAction("table")
	local check = {path = "id-1", type = "roll", rolllist = "spelllist", rollref = "id-1", expression = "Restore", rollrange = "yard", parent = action}
	action.gurpsactions = {check}
	local drag = newDragData()
	ActionsManagerGURPS4e.performAction(drag, pc, AbilityActionManager.getLinkedRolls(check, pc, "Restore")[1])
	assert(ActionsManager.actionHotkey(drag))
	assert(step("ability", pc, 3).roll.nMod == -5)
end)

case("no single other combatant to measure to means no range penalty", function()
	placeOnMap({[pc] = 0, [a] = 5, [b] = 5})
	for _,steps in ipairs({{}, {selfStep()}}) do
		newSpellAction("yard", steps)
		for name,setup in pairs({
			none = function() targets = {} end,
			self = function() targets = {pc} end,
			["off the map"] = function() targets, yards[a] = {a}, nil end,
			["targeting off"] = function() targets, ModifierStack.getTargeting = {b}, no end,
		}) do
			local targeting = ModifierStack.getTargeting
			setup()
			clickSpell()
			local roll = step("ability", pc, 8).roll
			assert(roll.nMod == 0 and roll.sDesc == "[SPELL]", name .. ": " .. roll.nMod)
			finishSelf(#steps)
			ModifierStack.getTargeting, yards[a] = targeting, 5
		end
		targets = {a, a}
		clickSpell()
		assert(step("ability", pc, 3).roll.nMod == -5, "one combatant selected twice is one target")
		finishSelf(#steps)
	end
end)

case("a Roll step uses its own range setting, alone, first or later", function()
	placeOnMap({[pc] = 0, [a] = 5, [b] = 9})
	targets = {a}
	newSpellAction("table")
	local first = {path = "id-1", type = "roll", rolllist = "spelllist", rollref = "id-1", expression = "Restore"}
	local later = {path = "id-2", type = "roll", rolllist = "attribute", rollref = "WILL", expression = "Will", rollrange = "yard"}
	pc["attributes.will"] = 12
	local action = node(pc.path .. ".combat.actionlist.id-1", {parent = {parent = pc, path = pc.path .. ".combat.actionlist"}, name = "Cast", gurpsactions = {first, later}})
	first.parent, later.parent = action, action
	pressRun(action)
	targets = {b}
	assert(step("ability", pc, 8).roll.nMod == 0, "a Roll step took the setting of the spell it rolls")
	flush()
	local roll = step("ability", pc, 3).roll
	assert(roll.sTargetDesc == "WILL" and roll.nMod == -5, "a later roll measures to the target of the sequence, not to the new selection")
	flush()
	idle()

	first.rollrange = "yard"
	targets = {a}
	Session.IsHost, Session.UserName = false, "Pat"
	pressRun(action)
	Session.IsHost, Session.UserName = true, "GM"
	targets = {}
	flush()
	assert(step("ability", pc, 3).roll.nMod == -5)
	flush()
	assert(step("ability", pc, 3).roll.nMod == -5, "the GM's selection replaced the player's")
	flush()
	idle()

	-- A combatant that has left, or been replaced at the same path, is not measured to
	targets = {a}
	pressRun(action)
	CombatManager.onDeleteCombatantEvent({path = a.path})
	node(a.path, a)
	assert(step("ability", pc, 3).roll.nMod == -5)
	flush()
	assert(step("ability", pc, 3).roll.nMod == 0, "a later roll measured to a replaced combatant")
end)

case("the range penalty comes before both caps and leaves the opposing roll alone", function()
	placeOnMap({[pc] = 0, [a] = 2, [b] = 4})
	spell.level = 20
	local contest = {path = "id-1", type = "contest", expression = "WILL", contestkind = "attribute", contestcapenabled = 1, contestcap = 16}
	newSpellAction("yard", {contest})
	targets = {a, b}
	clickSpell()
	for _,row in ipairs({{a, -2, 16}, {b, -4, 16}}) do
		local roll = table.remove(thrown, 1).roll
		assert(roll.sGurpsTargets == row[1].path and roll.nMod == row[2])
		roll.nTotal = 10 + roll.nMod
		local _, nTarget, _, nUncapped = ActionsManagerGURPS4e.getCheckValues(roll)
		assert(nTarget == row[3] and nUncapped == (row[2] == -2 and 18 or nil), row[2] .. ": " .. nTarget)
		ActionsManager.resolveAction(pc, nil, roll)
	end
	flush()
	assert(#thrown == 2 and thrown[1].actor == a and thrown[2].actor == b)
	for _,opposing in ipairs(thrown) do
		assert(opposing.roll.nMod == 0 and opposing.roll.sDesc == "[ATTRIBUTE]" and not opposing.roll.sGurpsRange)
	end

	local action = node(pc.path .. ".combat.actionlist.id-2", {parent = {parent = pc, path = pc.path .. ".combat.actionlist"}, name = "Shot"})
	local shot = {path = "id-1", type = "roll", level = 20, rollcapenabled = 1, rollcap = 15, rollrange = "yard"}
	action.gurpsactions, targets = {shot}, {b}
	local roll = AbilityActionManager.getLinkedRolls(shot, pc, "Shot")[1]
	ActionAbility.modRoll(pc, nil, roll)
	assert(roll.nMod == -4 and select(2, ActionsManagerGURPS4e.getCheckValues(roll)) == 15)
	yards[b] = 7
	roll = AbilityActionManager.getLinkedRolls(shot, pc, "Shot")[1]
	ActionAbility.modRoll(pc, nil, roll)
	assert(select(2, ActionsManagerGURPS4e.getCheckValues(roll)) == 13)
end)

case("changing the range setting while the dice roll stops the sequence", function()
	placeOnMap({[pc] = 0, [a] = 5})
	targets = {a}
	for _,mode in ipairs({"", "yard"}) do
		local action = newSpellAction(mode, {selfStep()})
		clickSpell()
		action.rollrange = "table"
		step("ability", pc, 3)
		flush()
		idle()
		assert(warnings[#warnings] == "gurps_sequence_changed")
	end
	local later = {path = "id-2", type = "roll", rolllist = "attribute", rollref = "WILL", expression = "Will"}
	pc["attributes.will"] = 12
	newSpellAction("", {later})
	warnings = {}
	clickSpell()
	later.rollrange = "yard"
	step("ability", pc, 3)
	flush()
	idle()
	assert(#warnings == 1 and warnings[1] == "gurps_sequence_changed")
end)

case("a roll measured to a hidden combatant stays with the GM, and tooltips never measure to one", function()
	placeOnMap({[pc] = 0, [a] = 5})
	targets, a.hidden = {a}, true
	newSpellAction("yard")
	clickSpell()
	local roll = table.remove(thrown, 1).roll
	assert(roll.bSecret and roll.nMod == -5)

	-- Hidden while the dice roll
	local messages = {}
	ChatManager.createBaseMessage = function() return {} end
	Comm.deliverChatMessage = function(msg) table.insert(messages, msg) end
	results.ability = abilityResult
	for _,steps in ipairs({{}, {selfStep()}}) do
		for _,mode in ipairs({"yard", ""}) do
			a.hidden = nil
			newSpellAction(mode, steps)
			clickSpell()
			a.hidden = true
			local before = #messages
			assert(not step("ability", pc, 3).roll.bSecret)
			assert(#messages > before and (messages[before + 1].secret or false) == (mode == "yard"), "wrong audience for a roll measured to a combatant hidden in the air")
			thrown, outgoing = {}, {}
		end
	end

	newSpellAction("yard")
	local preview = RollableManager.getKind({rollable_button_spell = true}).preview
	assert(preview(nil, spell, pc) == "Restore: roll_tooltip_aftereffects\rgurps_action_range: gurps_action_range_yard")
	Session.IsHost, Session.UserName = false, "Pat"
	assert(preview(nil, spell, pc) == "gurps_action_range: gurps_action_range_yard")
	newSpellAction("")
	assert(preview(nil, spell, pc) == nil)
end)

case("a player's tower roll is measured once, on the player's side", function()
	placeOnMap({[pc] = 0, [a] = 5})
	targets = {a}
	newSpellAction("yard", {selfStep()})
	goTower()
	clickSpell()
	Session.IsHost, Session.UserName = true, "GM"
	Input.isControlPressed, targets = no, {}
	deliver()
	DiceTowerManager.handleDiceTower(table.remove(outgoing, 1).msg)
	local roll = step("ability", pc, 3).roll
	assert(roll.bTower and roll.nMod == -5 and select(2, roll.sDesc:gsub("gurps_action_range", "")) == 1, roll.sDesc)
	finishSelf(1)
end)

--
-- Several targets with Range on: one roll each. Goblin, Orc and Troll stand at 3, 5 and 8 yards.
--

local troll
local function placeThree()
	troll = node("combattracker.list.id-4", {name = "Troll", ["attributes.will"] = 13})
	local resolve = ActorManager.resolveActor
	ActorManager.resolveActor = function(v) return v == troll and v or resolve(v) end
	pc.name, a.name, b.name = "Mage", "Goblin", "Orc"
	placeOnMap({[pc] = 0, [a] = 3, [b] = 5, [troll] = 8})
	targets = {a, b, troll}
end
local function newStandaloneAction(steps)
	local action = node(pc.path .. ".combat.actionlist.id-1", {parent = {parent = pc, path = pc.path .. ".combat.actionlist"}, name = "Cast", gurpsactions = steps})
	for _,v in ipairs(steps) do v.parent = action end
	local child = DB.getChild
	DB.getChild = function(v, key) return key == "..." and v.parent == action and action or child(v, key) end
	return action
end
local function rangeStep(id, mode)
	return {path = id, type = "roll", rolllist = "spelllist", rollref = "id-1", expression = "Restore", rollrange = mode}
end
local function reachTower(count)
	Session.IsHost, Session.UserName, Input.isControlPressed, targets = true, "GM", no, {}
	while outgoing[1].msg.type ~= DiceTowerManager.OOB_MSGTYPE_DICETOWER do deliver() end
	assert(#outgoing == count, #outgoing .. " rolls reached the tower")
	for _ = 1, count do DiceTowerManager.handleDiceTower(table.remove(outgoing, 1).msg) end
end

case("each selected target gets its own roll and range, whichever way the roll is made", function()
	placeThree()
	for _,case in ipairs({{"yard", {}, -5, -8, -3}, {"yard", {selfStep()}, -5, -8, -3}, {"table", {selfStep()}, -2, -4, -1}}) do
		local mode, steps = case[1], case[2]
		local alone = rangeStep("id-1", mode)
		local action = newSpellAction(mode, steps)
		local standalone = newStandaloneAction({alone, unpack(steps)})
		local routes = {
			{"a click", clickSpell, #steps},
			{"a drop in chat", function() ActionsManager.actionDrop(dragSpell("spell")) end, #steps},
			{"a hotkey", function() ActionsManager.actionHotkey(dragSpell("spell")) end, #steps},
			{"the Combat dice", function() RollableManager.getKind({rollable_button_linkedability = true}).roll(nil, nil, action, pc) end, 0},
			{"a Roll step", function() PowerActionManagerCore.performAction(nil, alone) end, 0},
			{"Run", function() pressRun(standalone) end, #steps, true},
			{"Run on a linked ability", #steps > 0 and function() pressRun(action) end, #steps},
		}
		for _,route in ipairs(routes) do
			if route[2] then
				targets = {b, troll, a, b}
				ModifierStack.setFreeAdjustment(2)
				route[2]()
				targets = {}
				assert(#thrown == 3, route[1] .. " made " .. #thrown .. " rolls")
				local used = {}
				for _,row in ipairs({{b, case[3]}, {troll, case[4]}, {a, case[5]}}) do
					local roll = step("ability", pc, 3).roll
					assert(roll.nMod == row[2] + 2 and roll.sGurpsOpponent == row[1].name, string.format("%s: %s %+d", route[1], tostring(roll.sGurpsOpponent), roll.nMod))
					assert((roll.sGurpsUse ~= nil) == (route[4] or route[3] > 0) and not used[roll.sGurpsUse or ""], route[1] .. " shared a use")
					used[roll.sGurpsUse or "none"] = true
				end
				assert(ModifierStack.getSum() == 0, route[1] .. " kept the modifier stack")
				finishSelf(3 * route[3])
			end
		end
	end
end)

case("a drop, one target and Range Off still make one roll", function()
	placeThree()
	EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, _, other) return actor == pc and tag == "SPELL" and other == b and {{mod = 1}} or {} end
	for _,steps in ipairs({{}, {selfStep()}}) do
		local action = newSpellAction("yard", steps)
		for name,row in pairs({
			["a drop"] = {function() ActionsManager.actionDrop(dragSpell("spell"), b) end, targets, -4},
			["Run dropped"] = {function() seq.start(#steps > 0 and action or newStandaloneAction({rangeStep("id-1", "yard")}), b) end, targets, -4},
			["one target"] = {clickSpell, {b}, -5},
			["targeting off"] = {function()
				local targeting = ModifierStack.getTargeting
				ModifierStack.getTargeting = no
				clickSpell()
				ModifierStack.getTargeting = targeting
			end, targets, 0},
		}) do
			targets = row[2]
			row[1]()
			assert(#thrown == 1, name)
			local roll = step("ability", pc, 3).roll
			assert(roll.nMod == row[3] and not roll.sGurpsOpponent, name .. ": " .. roll.nMod)
			finishSelf(#steps)
			targets = {a, b, troll}
		end
	end
	local mark = {path = "id-1", type = "effect", expression = "Marked", seqtarget = "targets"}
	newSpellAction("", {mark, rangeStep("id-2", "yard")})
	clickSpell()
	assert(#thrown == 1 and not thrown[1].roll.sGurpsOpponent)
	step("ability", pc, 3)
	flush()
	local marked = step("effect", pc).targets
	assert(#marked == 3 and marked[1] == a and marked[3] == troll)
	flush()
	assert(step("ability", pc, 3).roll.nMod == 0, "a later Roll picked one of several targets")
	flush()
	idle()
end)

case("the caster is a target like any other, except in a Contest", function()
	placeThree()
	local contest = {path = "id-1", type = "contest", expression = "WILL", contestkind = "attribute"}
	seq.start(newSpellAction("yard", {contest}), b)
	assert(#thrown == 1 and #(thrown[1].targets or {}) == 0 and thrown[1].roll.nMod == -5, "a dropped Contest names its target twice")
	seq.cancelOpening(pc, table.remove(thrown, 1).roll)
	flush()
	for _,row in ipairs({{{}, {pc, b}}, {{{path = "id-1", type = "gain", expression = "1 HP", seqtarget = "targets"}}, {pc, b}}, {{contest}, {b}}}) do
		newSpellAction("yard", row[1])
		targets, warnings = {pc, b}, {}
		clickSpell()
		assert(#thrown == #row[2] and #warnings == 0)
		for _,target in ipairs(row[2]) do
			local roll = step("ability", pc, 3).roll
			assert(roll.nMod == (target == pc and 0 or -5) and roll.sGurpsOpponent == target.name)
		end
		flush()
		if row[1][1] == contest then
			assert(#thrown == 1 and thrown[1].actor == b)
		elseif row[1][1] then
			assert(step("gain", pc).targets[1] == pc)
			flush()
			assert(step("gain", pc).targets[1] == b)
		end
		flush()
	end
end)

case("an action that can't start says why once and still makes a check for each target", function()
	placeThree()
	local contest = {path = "id-2", type = "contest", expression = "WILL", contestkind = "attribute"}
	for _,row in ipairs({{"gurps_sequence_contest_invalid", 13, {selfStep(), contest}}, {"gurps_sequence_invalid", 0, {selfStep()}}}) do
		spell.level = row[2]
		local action = newSpellAction("yard", row[3])
		warnings = {}
		pressRun(action)
		assert(#warnings == 1 and warnings[1] == row[1] and #thrown == 0, row[1])
		clickSpell()
		assert(#warnings == 2 and warnings[2] == row[1], row[1])
		for _,penalty in ipairs({-3, -5, -8}) do
			local roll = step("ability", pc, 3).roll
			assert(roll.nMod == penalty and not roll.sGurpsUse)
		end
		flush()
		idle()

		-- With Range Off, a disabled roll stops before the action is checked
		action.rollrange, warnings = "", {}
		local isDisabled, notice = DisabledRollManager.isRollDisabled, DisabledRollManager.outputNotice
		DisabledRollManager.isRollDisabled, DisabledRollManager.outputNotice = yes, noop
		clickSpell()
		DisabledRollManager.isRollDisabled, DisabledRollManager.outputNotice = isDisabled, notice
		assert(#thrown == 0 and #warnings == 0)
	end
end)

case("each target's roll picks its own steps, margins and later Rolls, and a Self cost is paid for each", function()
	placeThree()
	EffectManager.message = noop
	ActionsManagerGURPS4e.createActionMessage = function() return {text = ""} end
	ActionsManagerGURPS4e.outputRollMessage = noop
	results.cost = ActionPool.onRoll
	newSpellAction("yard", {
		{path = "id-1", type = "cost", expression = '2 "Mana"', seqtarget = "self"},
		{path = "id-2", type = "effect", expression = "Held; DX: [-MOS]", seqtarget = "targets", condition = "success"},
		{path = "id-3", type = "effect", expression = "Shaken; DX: [-MOF]", seqtarget = "targets", condition = "failure"},
		rangeStep("id-4", "yard"),
	})
	for _,player in ipairs({false, true}) do
		pool.resource_level, targets = 5, {a, b, troll}
		if player then Session.IsHost, Session.UserName = false, "Pat" end
		clickSpell()
		for _ = 1, 3 do step("ability", pc, 8) end
		Session.IsHost, Session.UserName, targets = true, "GM", {}
		flush()
		for _,row in ipairs({{a, "Held; DX: -2", 3, -3}, {b, "Held; DX: 0", 1, -5}}) do
			step("cost", pc)
			assert(pool.resource_level == row[3])
			flush()
			local thrownEffect = step("effect", pc)
			assert(#thrownEffect.targets == 1 and thrownEffect.targets[1] == row[1])
			assert(EffectManager.decodeEffect(thrownEffect.roll).sName == row[2], EffectManager.decodeEffect(thrownEffect.roll).sName)
			flush()
			assert(step("ability", pc, 3).roll.nMod == row[4], "a later Roll measured to another target")
			flush()
		end
		-- The third cost can't be paid, so only that target's steps stop
		step("cost", pc)
		assert(pool.resource_level == 1 and #thrown == 0)
		flush()
		idle()
	end
	pool.resource_level, targets = 7, {a, b, troll}
	clickSpell()
	for _ = 1, 3 do step("ability", pc, 8) end
	flush()
	for _,row in ipairs({{a, "Held; DX: -2"}, {b, "Held; DX: 0"}, {troll, "Shaken; DX: -3"}}) do
		step("cost", pc)
		flush()
		local thrownEffect = step("effect", pc)
		assert(thrownEffect.targets[1] == row[1] and EffectManager.decodeEffect(thrownEffect.roll).sName == row[2])
		flush()
		step("ability", pc, 3)
		flush()
	end
	assert(pool.resource_level == 1)
	idle()
end)

case("cancelling one roll, deleting one target or /cq leaves the other rolls alone", function()
	placeThree()
	local entries, manual = {}, ActionsManager.roll
	for _,steps in ipairs({{}, {{path = "id-1", type = "gain", expression = "1 HP", seqtarget = "targets"}}}) do
		newSpellAction("yard", steps)
		clickSpell()
		local first = table.remove(thrown, 1).roll
		local entry = setmetatable({super = {setData = noop, onClose = noop}, desc = {setValue = function(s) entries[#entries + 1] = s end}}, {__index = _G})
		entry.self = entry
		setfenv(assert(loadstring(gurpsManualEntry)), entry)()
		entry.setData(first, pc, {})
		assert(entries[#entries]:find("[Goblin]", 1, true), "the dice window doesn't name the target")
		entry.onClose()
		for _,target in ipairs({b, troll}) do
			assert(step("ability", pc, 3).roll.sGurpsOpponent == target.name)
		end
		flush()
		for _,target in ipairs(#steps > 0 and {b, troll} or {}) do
			assert(step("gain", pc).targets[1] == target)
			flush()
		end
		idle()

		clickSpell()
		CombatManager.onDeleteCombatantEvent(b)
		records[b.path] = nil
		CombatManager.onPostDeleteCombatantEvent()
		for _ = 1, 3 do step("ability", pc, 3) end
		flush()
		for _,target in ipairs(#steps > 0 and {a, troll} or {}) do
			assert(step("gain", pc).targets[1] == target)
			flush()
		end
		idle()
		node(b.path, b)
	end

	-- /cq drops the steps that wait, and a roll still in the air keeps its own
	clickSpell()
	step("ability", pc, 3)
	step("ability", pc, 3)
	flush()
	assert(thrown[2].roll.sType == "gain")
	table.remove(thrown, 2)
	core.clearAllActionQueues()
	flush()
	assert(#thrown == 1)
	step("ability", pc, 3)
	flush()
	assert(step("gain", pc).targets[1] == troll)
	flush()
	idle()
end)

case("a hidden target is never named, and only its own roll stays with the GM", function()
	placeThree()
	local messages = {}
	ChatManager.createBaseMessage = function(actor) return {sender = name(actor)} end
	Comm.deliverChatMessage = function(msg, recipient) table.insert(messages, {msg = msg, recipient = recipient}) end
	results.ability = abilityResult
	for _,steps in ipairs({{}, {selfStep()}}) do
		newSpellAction("yard", steps)
		for _,player in ipairs({false, true}) do
			for _,when in ipairs({"before", "during"}) do
				messages, targets, b.hidden = {}, {a, b, troll}, when == "before" or nil
				if player then Session.IsHost, Session.UserName = false, "Pat" end
				clickSpell()
				b.hidden = true
				for i,target in ipairs({a, b, troll}) do
					local roll = step("ability", pc, 3).roll
					assert((roll.sGurpsOpponent ~= nil) == (target ~= b or when == "during"))
					assert(#messages == i)
					local sent = messages[i]
					assert((sent.msg.secret or false) == (target == b) and sent.recipient == (target == b and "" or nil), "wrong audience for " .. target.name)
					assert(sent.msg.sender == "Mage" .. (roll.sGurpsOpponent and " vs " .. target.name or ""), sent.msg.sender)
				end
				Session.IsHost, Session.UserName = true, "GM"
				for _,target in ipairs(#steps > 0 and {a, b, troll} or {}) do
					flush()
					assert((step("gain", pc).roll.bSecret or false) == (target == b), "wrong audience for the steps after " .. target.name)
				end
				flush()
				idle()
			end
		end
	end

	-- With Range Off, the target of a public roll doesn't hide steps on Self
	newSpellAction("", {selfStep()})
	targets = {b}
	clickSpell()
	b.hidden = true
	step("ability", pc, 3)
	flush()
	assert(not step("gain", pc).roll.bSecret)
	flush()
	idle()

	-- A disabled roll says so to the same audience
	targets = {a, b, troll}
	newSpellAction("yard")
	local notices = {}
	DisabledRollManager.isRollDisabled = yes
	DisabledRollManager.outputNotice = function(_, _, _, secret) table.insert(notices, secret or false) end
	clickSpell()
	assert(#notices == 3 and not notices[1] and notices[2] and not notices[3])
end)

case("an effect from a roll at a hidden target stays with the GM when all GM dice are hidden", function()
	placeThree()
	OptionsManager.isOption = function(k, v) return k == "REVL" and v == "off" end
	ChatManager.createBaseMessage = function() return {} end
	newSpellAction("yard", {{path = "id-1", type = "effect", expression = "Edge", seqtarget = "self"}})
	for _,when in ipairs({"before the roll", "while it waits for a consciousness check"}) do
		b.hidden = when == "before the roll"
		ConsciousnessManager.holdIfRequired = function(_, _, resume)
			b.hidden = true
			resume()
			return true
		end
		clickSpell()
		-- Revealed before the dice land
		b.hidden = nil
		for i = 1, 3 do thrown[i].roll = hiddenThrow(pc, nil, thrown[i].roll, 3) end
		for _ = 1, 3 do step("ability", pc, 3) end
		for _,target in ipairs({a, b, troll}) do
			flush()
			assert(EffectManager.decodeEffect(step("effect", pc).roll).nGMOnly == (target == b and 1 or 0), when .. ", " .. target.name)
		end
		flush()
		idle()
	end
end)

case("the dice tower gets one roll per target", function()
	placeThree()
	for _,dropped in ipairs({false, true}) do
		for _,steps in ipairs({{}, {selfStep()}}) do
			newSpellAction("yard", steps)
			targets = {a, b, troll}
			ModifierStack.setFreeAdjustment(2)
			goTower()
			if dropped then
				DiceTowerManager.registerControl({setIcon = noop, setVisible = noop, resetMenuItems = noop, registerMenuItem = noop, window = {}})
				DiceTowerManager.onDrop(dragSpell("spell"))
				DiceTowerManager.registerControl(nil)
			else
				clickSpell()
			end
			assert(ModifierStack.getSum() == 0)
			reachTower(3)
			for _,row in ipairs({{a, -1}, {b, -3}, {troll, -6}}) do
				local roll = step("ability", pc, 3).roll
				assert(roll.bTower and roll.bSecret and roll.nMod == row[2] and roll.sGurpsOpponent == row[1].name)
			end
			finishSelf(3 * #steps)
		end
	end
end)

case("a due consciousness check is made once for every target's roll", function()
	placeThree()
	local due, checks = true, 0
	local cm = ConsciousnessManager
	ActionInjury.isCombatant = function(actor) return actor == pc end
	ActionInjury.isInScope, ActionInjury.isImmune = yes, no
	ActionInjury.getRollMode = function() return ActionInjury.MODE_ROLL end
	ActionInjury.getCombatantMode = ActionInjury.getRollMode
	ActionInjury.getRoll = function() return {nTarget = 10} end
	cm.getActiveEffect = function() return due and {} or nil end
	cm.getRollModifier = function() return 0 end
	InjuryRollQueueManager.throw = function(actor)
		assert(actor == pc)
		checks = checks + 1
	end
	InjuryRollPendingManager.getPendingNodes = function() return {} end
	cm.onInit()
	-- A held roll keeps the target it was made at
	for _,steps in ipairs({{}, {{path = "id-1", type = "gain", expression = "1 HP", seqtarget = "targets"}}}) do
		newSpellAction("yard", steps)
		due, targets = true, {b}
		clickSpell()
		assert(#thrown == 0)
		due, targets = false, {a, troll}
		cm.resolveWaiter(pc, true)
		assert(#thrown == 1 and step("ability", pc, 3).roll.nMod == -5, "a held roll followed the selection")
		flush()
		if #steps > 0 then
			assert(step("gain", pc).targets[1] == b and #thrown == 0)
			flush()
		end
		idle()
	end

	for _,tower in ipairs({false, true}) do
		for _,steps in ipairs({{}, {selfStep()}, {{path = "id-1", type = "contest", expression = "WILL", contestkind = "attribute"}}}) do
			for _,awake in ipairs({true, false}) do
				newSpellAction("yard", steps)
				due, checks, targets = true, 0, {a, b, troll}
				if tower then goTower() end
				clickSpell()
				if tower then reachTower(3) end
				flush()
				assert(checks == 1 and #thrown == 0, checks .. " checks")
				due = false
				cm.resolveWaiter(pc, awake)
				assert(#thrown == (awake and 3 or 0), string.format("%d rolls after the check, tower %s", #thrown, tostring(tower)))
				if steps[1] and steps[1].type == "contest" then
					for _ = 1, #thrown do seq.cancelOpening(pc, table.remove(thrown, 1).roll) end
					flush()
					idle()
				else
					for _ = 1, #thrown do step("ability", pc, 3) end
					finishSelf(awake and 3 * #steps or 0)
				end
			end
		end
	end
end)

--
-- One roll for all targets
--

local function gain(id, who, when, amount) return {path = id, type = "gain", expression = (amount or "1") .. " HP", seqtarget = who, condition = when} end
local function cost(id, who, when, amount) return {path = id, type = "cost", expression = (amount or "1") .. ' "Mana"', seqtarget = who, condition = when} end
local function mark(id, who, when, text, duration) return {path = id, type = "effect", expression = text, seqtarget = who, condition = when, durationexpr = duration} end
local function contestStep(mode) return {path = "id-0", type = "contest", expression = "WILL", contestkind = "attribute", contestmode = mode or ""} end
local function newSharedAction(mode, steps)
	local action = newSpellAction(mode, steps)
	action.rollshared = 1
	return action
end
local messages
local function placeShared()
	placeThree()
	spell.level, messages = 14, {}
	EffectManager.message, ActionInjury.deliverRequest = noop, noop
	ChatManager.createBaseMessage = function(actor) return {sender = name(actor)} end
	Comm.deliverChatMessage = function(msg, recipient) table.insert(messages, {msg = msg, recipient = recipient}) end
	results.ability = abilityResult
end
local function asPlayer(fn, ...)
	Session.IsHost, Session.UserName = false, "Pat"
	fn(...)
	Session.IsHost, Session.UserName = true, "GM"
end
-- Resolves every waiting step and lists them, such as "gain>Goblin:1, effect>Mage:Edge (GM)"
local function runSteps(nDice)
	local ran = {}
	flush()
	while #thrown > 0 do
		local t = thrown[1]
		local text, names, roll = tostring(t.roll.nMod), {}, t.roll
		if roll.sType == "effect" then
			local effect = EffectManager.decodeEffect(roll)
			text = effect.sName .. (effect.nDuration > 0 and " for " .. effect.nDuration or "")
		elseif roll.sType == "ability" then
			text = roll.sGurpsRangeMods or text
		end
		for i,target in ipairs(t.targets or {}) do names[i] = name(target) end
		table.insert(ran, string.format("%s>%s:%s%s", roll.sType, table.concat(names, "+"), text, roll.bSecret and " (GM)" or ""))
		step(roll.sType, t.actor, roll.sType == "ability" and (nDice or 10) or 0)
		flush()
	end
	idle()
	return table.concat(ran, ", ")
end
local function expect(actual, expected, what)
	assert(actual == expected, string.format("%s\n     got: %s\nexpected: %s", what or "", tostring(actual), tostring(expected)))
end
local function answer(target, total)
	for i,t in ipairs(thrown) do
		if t.actor == target then
			table.insert(thrown, 1, table.remove(thrown, i))
			return step("ability", target, total)
		end
	end
	error("no contest roll for " .. name(target))
end
local function deleteCombatant(target)
	CombatManager.onDeleteCombatantEvent(target)
	records[target.path] = nil
	CombatManager.onPostDeleteCombatantEvent()
end
local ALL = a.path .. "|" .. b.path .. "|combattracker.list.id-4"

case("one roll gives each target its own score and steps, however the roll is made", function()
	placeShared()
	local steps = {
		mark("id-1", "targets", "success", "Asleep; DX: [-MOS]", "[MOS]"), mark("id-2", "targets", "failure", "Woozy; DX: [-MOF]", "[MOF]"),
		mark("id-3", "self", "success", "Proud; DX: [MOS]", "[MOS]"), mark("id-4", "self", "failure", "Tired; DX: [-MOF]"),
	}
	local mixed = "effect>Goblin:Asleep; DX: -3 for 3, effect>Orc:Asleep; DX: -1 for 1, effect>Troll:Woozy; DX: -2 for 2, effect>Mage:Proud; DX: 3 for 3"
	local failed = "effect>Goblin:Woozy; DX: -4 for 4, effect>Orc:Woozy; DX: -6 for 6, effect>Troll:Woozy; DX: -9 for 9, effect>Mage:Tired; DX: -4"
	local succeeded = "effect>Goblin:Asleep; DX: -8 for 8, effect>Orc:Asleep; DX: -6 for 6, effect>Troll:Asleep; DX: -3 for 3, effect>Mage:Proud; DX: 8 for 8"
	local action = newSharedAction("yard", steps)
	local alone = rangeStep("id-0", "yard")
	alone.rollshared = 1
	local standalone = newStandaloneAction({alone, unpack(steps)})
	local routes = {
		{"a click", clickSpell, true}, {"Run on a linked ability", function() pressRun(action) end, true}, {"Run", function() pressRun(standalone) end, true},
		{"a drop in chat", function() ActionsManager.actionDrop(dragSpell("spell")) end, true},
		{"a hotkey", function() ActionsManager.actionHotkey(dragSpell("spell")) end, true},
		{"the Combat dice", function() RollableManager.getKind({rollable_button_linkedability = true}).roll(nil, nil, action, pc) end},
		{"a Roll step", function() PowerActionManagerCore.performAction(nil, alone) end},
	}
	for _,route in ipairs(routes) do
		for total,expected in pairs({[8] = mixed, [15] = failed, [3] = succeeded}) do
			for _,player in ipairs({false, true}) do
				local function roll()
					targets, messages = {a, b, troll, a}, {}
					route[2]()
					assert(#thrown == 1, route[1] .. " made " .. #thrown .. " rolls")
					local roll = thrown[1].roll
					assert(roll.nMod == 0 and roll.sGurpsRangeMods == "-3|-5|-8" and roll.sGurpsRangeTargets == ALL, route[1])
					assert((roll.sGurpsUse ~= nil) == (route[3] or false) and (not route[3] or roll.sGurpsTargets == ALL), route[1])
					step("ability", pc, total)
					targets = {} -- a later selection doesn't matter
				end
				if player then asPlayer(roll) else roll() end
				assert(#messages == 1 and not messages[1].msg.secret, route[1])
				expect(runSteps(), route[3] and expected or "", string.format("%s, a roll of %d", route[1], total))
			end
		end
	end

	-- The table's modifiers follow the same path
	targets = {a, b, troll}
	newSharedAction("table", {gain("id-1", "targets", "success")})
	clickSpell()
	assert(thrown[1].roll.sGurpsRangeMods == "-1|-2|-4")
	step("ability", pc, 12)
	expect(runSteps(), "gain>Goblin:1, gain>Orc:1")
end)

case("one target, a drop and a checkbox that does nothing change neither the roll nor its steps", function()
	placeShared()
	local contest = contestStep()
	EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, _, other) return actor == pc and tag == "SPELL" and other == b and {{mod = 1}} or {} end
	for _,row in ipairs({
		{"one target", {b}, "yard", {gain("id-1", "targets", "success"), selfStep()}}, {"no target", {}, "yard", {selfStep()}},
		{"no target, no steps", {}, "yard", {}}, {"one target, no steps", {b}, "yard", {}},
		{"a drop", {a, b, troll}, "yard", {gain("id-1", "targets", "success"), selfStep()}, b}, {"a drop without steps", {a, b, troll}, "yard", {}, b},
		{"one opponent", {pc, b}, "", {contest, gain("id-1", "targets", "")}}, {"one opponent at range", {b, b}, "yard", {contest, gain("id-1", "targets", "")}},
		{"Range Off", {a, b, troll}, "", {gain("id-1", "targets", "success"), mark("id-2", "targets", "", "Lit; DX: [MOS]"), selfStep()}},
		{"Range Off with a later Roll", {a, b, troll}, "", {rangeStep("id-1", "yard"), selfStep()}},
		{"an unknown setting", {a, b, troll}, "unknown", {gain("id-1", "targets", "success"), selfStep()}},
	}) do
		for _,hidden in ipairs({false, true}) do
			for _,player in ipairs({false, true}) do
				local seen = {}
				for shared = 0, 1 do
					newSpellAction(row[3], row[4]).rollshared = shared
					targets, messages, b.hidden = row[2], {}, hidden or nil
					local function roll()
						if row[5] then ActionsManager.actionDrop(dragSpell("spell"), row[5]) else clickSpell() end
						assert(#thrown == 1, row[1])
						local made = thrown[1].roll
						assert(not made.sGurpsRangeMods and not made.sGurpsTargetCaps, row[1])
						seen[shared] = string.format("%d %s %s", made.nMod, tostring(made.bSecret or false), made.sDesc)
						step("ability", pc, 8)
					end
					if player then asPlayer(roll) else roll() end
					seen[shared] = seen[shared] .. " " .. runSteps()
					for _,sent in ipairs(messages) do seen[shared] = seen[shared] .. " " .. sent.msg.text .. tostring(sent.msg.secret or false) end
				end
				expect(seen[1], seen[0], row[1])
			end
		end
	end

	-- A step that used to be the opening roll keeps its setting, but later Rolls ignore it
	b.hidden, targets = nil, {a, b, troll}
	local later = rangeStep("id-1", "yard")
	later.rollshared = 1
	newSpellAction("yard", {later})
	local action = newStandaloneAction({rangeStep("id-0", "yard"), later})
	assert(not SharedRollManager.isEnabled(action))
	PowerActionManagerCore.performAction(nil, later)
	assert(#thrown == 3, #thrown)
	thrown = {}
end)

case("the steps of a shared roll keep their order, and a cost nobody can pay stops them for every target", function()
	placeShared()
	results.cost = ActionPool.onRoll
	local steps = {
		cost("id-1", "self", "", 1), gain("id-2", "targets", "success"), cost("id-3", "self", "", 2), mark("id-4", "targets", "", "Lit; DX: [MOS]"),
		rangeStep("id-5", "yard"), gain("id-6", "self", "failure", 5), cost("id-7", "self", "", 3), gain("id-8", "self", "success", 3), rangeStep("id-9", ""),
	}
	local full = "cost>Mage:1, gain>Goblin:1, gain>Orc:1, cost>Mage:2, effect>Goblin:Lit; DX: 3, effect>Orc:Lit; DX: 1, effect>Troll:Lit; DX: 0, "
			.. "ability>:-3|-5|-8, cost>Mage:3, gain>Mage:3, ability>:0"
	-- The pool can't go below 1
	for mana,row in pairs({[7] = {full, 1}, [6] = {"cost>Mage:3", 3}, [5] = {"cost>Mage:3", 2}, [3] = {"cost>Mage:2", 2}, [1] = {"cost>Mage:1", 1}}) do
		pool.resource_level, targets = mana, {a, b, troll}
		newSharedAction("yard", steps)
		clickSpell()
		step("ability", pc, 8)
		targets = {}
		messages = {}
		expect(runSteps(), full:sub(1, select(2, full:find(row[1], 1, true))), mana .. " mana")
		local lines = {}
		for _,sent in ipairs(messages) do
			if sent.msg.text:find("Restore (14)", 1, true) then table.insert(lines, sent.msg.text:find("Troll", 1, true) and "targets" or "one score") end
		end
		assert(mana < 7 or table.concat(lines, ", ") == "targets, one score", table.concat(lines, ", "))
		assert(pool.resource_level == row[2], pool.resource_level)
	end

	-- A Failure cost is paid once when everyone fails, and not at all when anyone succeeds
	newSharedAction("yard", {cost("id-1", "self", "failure", 2)})
	for total,left in pairs({[14] = 5, [11] = 7, [8] = 7}) do
		pool.resource_level, targets = 7, {a, b, troll}
		clickSpell()
		step("ability", pc, total)
		expect(runSteps(), left == 5 and "cost>Mage:2" or "")
		assert(pool.resource_level == left)
	end

	-- A cost on Targets stops the rest only when none of them can pay
	newSharedAction("yard", {cost("id-1", "targets", "success"), gain("id-2", "targets", ""), gain("id-3", "self", "")})
	for _,row in ipairs({{a, true}, {b, true}, {troll, false}, {nil, false}}) do
		results.cost = function(source, target, roll) seq.recordPayment(source, roll.sGurpsStep, target == row[1]) end
		clickSpell()
		step("ability", pc, 8)
		expect(runSteps(), "cost>Goblin:1, cost>Orc:1" .. (row[2] and ", gain>Goblin:1, gain>Orc:1, gain>Troll:1, gain>Mage:1" or ""))
	end
	idle()
end)

case("Self steps run once with the best target, and only a Self effect's matching targets are named", function()
	placeShared()
	local get = AbilityActionManager.getLinkedRolls
	AbilityActionManager.getLinkedRolls = function(...)
		local rolls, duration = get(...)
		for _,roll in ipairs(rolls) do
			if (roll.sDesc or ""):find("Edge", 1, true) then roll.bSelfTarget, roll.sTargets = true, "" end
			if (roll.sDesc or ""):find("Ready", 1, true) then roll.bSelfTarget = true end
		end
		return rolls, duration
	end
	-- An effect can also name Self in its own text, whatever its recipient
	newSharedAction("yard", {mark("id-1", "self", "success", "Edge; DX: [MOS]"), mark("id-2", "targets", "failure", "Edge"), mark("id-3", "targets", "", "Edge; DX: [MOS]"),
		mark("id-4", "targets", "success", "Ready; DX: [MOS]")})
	for _,order in ipairs({{a, b, troll}, {troll, b, a}}) do
		targets = order
		clickSpell()
		step("ability", pc, 8)
		flush()
		local filters = {}
		while thrown[1] do
			assert(thrown[1].targets[1] == pc and #thrown[1].targets == 1)
			local effect = EffectManager.decodeEffect(thrown[1].roll)
			table.insert(filters, effect.sName .. ":" .. (thrown[1].roll.sTargets or "-"))
			step("effect", pc)
			flush()
		end
		local first, all = order[1] == a and a.path .. "|" .. b.path or b.path .. "|" .. a.path, order[1].path .. "|" .. b.path .. "|" .. order[3].path
		expect(table.concat(filters, ", "), "Edge; DX: 3:" .. first .. ", Edge; DX: 3:" .. all .. ", Ready; DX: 3:-")
		idle()
	end

	-- The first of several equal targets counts, and the caster can be a target
	yards[b], yards[troll] = 3, 3
	newSharedAction("yard", {mark("id-1", "targets", "success", "Held; DX: [MOS]"), gain("id-2", "self", "success")})
	targets = {pc, troll}
	clickSpell()
	assert(thrown[1].roll.sGurpsRangeMods == "0|-3")
	step("ability", pc, 8)
	expect(runSteps(), "effect>Mage:Held; DX: 6, effect>Troll:Held; DX: 3, gain>Mage:1")
end)

case("a later Roll measures to every target once and never picks a branch", function()
	placeShared()
	newSharedAction("yard", {rangeStep("id-1", "yard"), gain("id-2", "self", "success"), gain("id-3", "self", "failure", 2)})
	for total,ran in pairs({[8] = "ability>:-5|-3|-8, gain>Mage:1", [15] = "ability>:-5|-3|-8, gain>Mage:2"}) do
		targets, messages = {b, a, troll}, {}
		clickSpell()
		step("ability", pc, total)
		targets = {}
		expect(runSteps(total == 8 and 18 or 3), ran)
		assert(#messages == 2 and messages[2].msg.text:find("Goblin: [gurps_action_range -3] (11)", 1, true), messages[2].msg.text)
	end
	-- One combatant left is an ordinary roll
	targets = {b, a}
	newSharedAction("yard", {rangeStep("id-1", "yard")})
	clickSpell()
	step("ability", pc, 8)
	flush()
	assert(step("ability", pc, 8).roll.sGurpsRangeMods == "-5|-3")
	flush()
	idle()
	clickSpell()
	deleteCombatant(a)
	step("ability", pc, 8)
	flush()
	assert(thrown[1].roll.nMod == -5 and not thrown[1].roll.sGurpsRangeMods)
end)

local contestSteps
local function openShared(mode, range, extra)
	contestSteps = {contestStep(mode), mark("id-1", "targets", "success", "Win; DX: [MOV]"), mark("id-2", "targets", "failure", "Lose; DX: [MOF]"), mark("id-3", "targets", "tie", "Tied"),
		mark("id-4", "self", "success", "Won; DX: [MOV]"), mark("id-5", "self", "failure", "Lost; DX: [MOF]"), mark("id-6", "self", "tie", "Even")}
	for k,v in pairs(extra or {}) do contestSteps[1][k] = v end
	newSharedAction(range or "", contestSteps)
	targets, warnings, messages = {pc, a, b, troll}, {}, {}
	clickSpell()
	assert(#thrown == 1 and thrown[1].roll.sGurpsTargets == ALL, "the caster can't be an opponent")
	return thrown[1].roll
end
-- Will is 12 for the Goblin, 14 for the Orc and 13 for the Troll

case("the steps of a shared Contest wait for every opponent, in any order", function()
	placeShared()
	local rolls = {[a] = 10, [b] = 8, [troll] = 5}
	for _,order in ipairs({{a, b, troll}, {a, troll, b}, {b, a, troll}, {b, troll, a}, {troll, a, b}, {troll, b, a}}) do
		openShared()
		step("ability", pc, 8)
		flush()
		assert(#thrown == 3)
		for i,target in ipairs(order) do
			answer(target, rolls[target])
			flush()
			assert(#thrown == (i < 3 and 3 - i or 1), "the steps didn't wait")
		end
		expect(runSteps(), "effect>Goblin:Win; DX: 4, effect>Troll:Lose; DX: 0, effect>Orc:Tied, effect>Mage:Won; DX: 4")
	end

	local function run(mode, range, total, goblin, orc, ogre)
		openShared(mode, range)
		step("ability", pc, total)
		flush()
		for target,roll in pairs({[a] = goblin, [b] = orc, [troll] = ogre}) do answer(target, roll) end
		return runSteps()
	end
	expect(run("", "", 8, 16, 18, 17), "effect>Goblin:Win; DX: 10, effect>Orc:Win; DX: 10, effect>Troll:Win; DX: 10, effect>Mage:Won; DX: 10", "all succeed")
	expect(run("", "yard", 16, 3, 3, 3), "effect>Goblin:Lose; DX: 5, effect>Orc:Lose; DX: 7, effect>Troll:Lose; DX: 10, effect>Mage:Lost; DX: 5", "all fail")
	expect(run("", "", 8, 6, 8, 3), "effect>Troll:Lose; DX: 0, effect>Goblin:Tied, effect>Orc:Tied, effect>Mage:Even", "no success and two ties")
	-- Resistance has no ties, and a target out of reach of the roll needs no opposing roll
	expect(run("resist", "yard", 8, 9, 13), "effect>Goblin:Lose; DX: 0, effect>Orc:Lose; DX: 0, effect>Troll:Lose; DX: 2, effect>Mage:Lost; DX: 0", "resisted")
	expect(run("resist", "yard", 8, 16, 14), "effect>Goblin:Win; DX: 7, effect>Orc:Win; DX: 1, effect>Troll:Lose; DX: 2, effect>Mage:Won; DX: 7", "one failed opener")
	expect(run("resist", "yard", 17), "effect>Goblin:Lose; DX: 6, effect>Orc:Lose; DX: 8, effect>Troll:Lose; DX: 11, effect>Mage:Lost; DX: 6", "every opener fails")

	-- A Regular Contest has no margin of victory
	for _,v in ipairs(contestSteps) do v.expression = v.expression:gsub("MOV", "MOS") end
	local steps = contestSteps
	openShared("regular", "yard")
	seq.cancelOpening(pc, table.remove(thrown, 1).roll)
	for i = 2, 7 do contestSteps[i].expression = steps[i].expression end
	clickSpell()
	step("ability", pc, 8)
	flush()
	for target,roll in pairs({[a] = 13, [b] = 12, [troll] = 14}) do answer(target, roll) end
	expect(runSteps(), "effect>Goblin:Win; DX: 3, effect>Orc:Tied, effect>Troll:Tied, effect>Mage:Won; DX: 3")
	idle()
end)

-- Fails if a contest of the group ends twice or never
local ended
local function countEndings()
	ended = {}
	local start = ActionContest.start
	ActionContest.start = function(source, target, step, context, private, validate, finish, action)
		local i = #ended + 1
		ended[i] = 0
		return start(source, target, step, context, private, validate, function(...)
			ended[i] = ended[i] + 1
			return finish(...)
		end, action)
	end
end
local function checkEndings(count, what)
	assert(#ended == count, string.format("%s: %d contests", what, #ended))
	for i,n in ipairs(ended) do assert(n == 1, string.format("%s: contest %d ended %d times", what, i, n)) end
	ended = {}
end
local function pendingRows()
	local rows = {}
	DB.createNode = function(path) return {path = path} end
	DB.createChild = function(parent, id)
		local row = {path = DB.getPath(parent, id)}
		rows[row.path] = row
		return row
	end
	DB.deleteNode = function(v) rows[DB.getPath(v)] = nil end
	WindowManagerGURPS4e.showPendingAction = noop
	return function(target)
		for path in pairs(rows) do
			if path:find(target.path, 1, true) then return path end
		end
	end
end
local WINNERS = "effect>Goblin:Win; DX: 10, effect>Troll:Win; DX: 9, effect>Mage:Won; DX: 10"
local EVERYONE = "effect>Goblin:Win; DX: 10, effect>Orc:Win; DX: 8, effect>Troll:Win; DX: 9, effect>Mage:Won; DX: 10"

case("an opponent without a result drops out once and never holds up the others", function()
	placeShared()
	countEndings()
	local row = pendingRows()
	local function discard() ActionContest.answerHost(row(b), false) end
	local isDisabled = DisabledRollManager.isRollDisabled
	local function replaceCheck(fn)
		local check = AbilityActionManager.getOpposingCheck
		AbilityActionManager.getOpposingCheck = function(target, step) return target == b and fn(check(target, step)) or target ~= b and check(target, step) or nil end
		return function() AbilityActionManager.getOpposingCheck = check end
	end
	local function take()
		for i,t in ipairs(thrown) do
			if t.actor == b then return table.remove(thrown, i).roll end
		end
	end
	local function useOtherCheck()
		return replaceCheck(function(check)
			check.sAbilityNode = "another"
			return check
		end)
	end
	-- Each ending: the GM's option, what happens before the opening roll lands, then what ends the Orc's contest
	local endings = {
		["a cancelled roll"] = {"on", nil, function() ActionContest.cancel(take().sGurpsContest) end},
		["a stopped contest"] = {"on", nil, function() ActionContest.stop(take().sGurpsContest) end},
		["a deleted combatant"] = {"on", nil, function()
			take()
			deleteCombatant(b)
			node(b.path, b)
		end},
		["a deleted combatant with a row"] = {"prompt", nil, function()
			deleteCombatant(b)
			node(b.path, b)
		end},
		["a discarded row"] = {"prompt", nil, discard},
		["a row answered after its check changed"] = {"prompt", useOtherCheck, function() ActionContest.answerHost(row(b), true) end},
		["a roll that landed after its check changed"] = {"on", useOtherCheck, function() answer(b, 16) end},
		["a missing check"] = {"on", function() return replaceCheck(noop) end},
		["a disabled check"] = {"on", function()
			DisabledRollManager.outputNotice = noop
			DisabledRollManager.isRollDisabled = function(actor, ...) return actor == b or isDisabled(actor, ...) end
			return function() DisabledRollManager.isRollDisabled = isDisabled end
		end},
		["an error in the check"] = {"on", function() return replaceCheck(function() error("broken check") end) end},
		["an error in the result"] = {"on", nil, function()
			local commit = ActionsManagerGURPS4e.commitRollUses
			ActionsManagerGURPS4e.commitRollUses = function() error("broken result") end
			assert(not pcall(answer, b, 16))
			ActionsManagerGURPS4e.commitRollUses = commit
		end},
	}
	for what,ending in pairs(endings) do
		for position = 1, 3 do
			contestOptions.gm = ending[1]
			openShared()
			local restore = ending[2] and ending[2]()
			local ok = pcall(step, "ability", pc, 8)
			assert(ok == (what ~= "an error in the check"), what)
			if restore then restore() end
			flush()
			local list = {a, troll}
			table.insert(list, position, b)
			for i,target in ipairs(list) do
				if target == b then
					if ending[3] then ending[3]() end
				else
					if ending[1] == "prompt" then ActionContest.answerHost(row(target), true) end
					answer(target, 16)
				end
				flush()
				local waiting = #thrown > 0 and thrown[1].roll.sType == "effect"
				assert(waiting == (i == 3 or (i == 2 and position == 3 and ending[3] == nil)), string.format("%s, %d of 3: %s", what, i, waiting and "too early" or "too late"))
			end
			expect(runSteps(), WINNERS, what .. " as answer " .. position)
			checkEndings(3, what)
			assert(not row(a) and not row(b) and not row(troll), what .. " left a row")
		end
	end

	-- Dice that the contest can't use end it, unless they come from the tower
	local function throwAndEnd(what, change)
		openShared()
		step("ability", pc, 8)
		flush()
		answer(a, 16)
		answer(troll, 16)
		change(thrown[1])
		if #thrown > 0 then step("ability", thrown[1].actor, 16) end
		expect(runSteps(), WINNERS, what)
		checkEndings(3, what)
	end
	throwAndEnd("a roller without a sheet", function(t) t.actor = nil end)
	throwAndEnd("another entry of the same roller", function(t) t.actor = troll end)
	throwAndEnd("another score", function(t) t.roll.nTarget = 9 end)
	openShared()
	step("ability", pc, 8)
	flush()
	thrown[2].roll.bTower = true
	local forged = answer(b, 3).roll
	assert(ActionContest.isRolling(forged.sGurpsContest), "a roll from the tower ended a contest")
	ActionContest.cancel(forged.sGurpsContest)
	answer(a, 16)
	answer(troll, 16)
	expect(runSteps(), WINNERS, "a roll from the tower")
	checkEndings(3, "a roll from the tower")

	-- The GM reads which contest ended, also when the caster has no tracker entry
	local tracker, ct, deliver, resolveName, getString = records[pc.ct], pc.ct, ActionInjury.deliverRequest, ActorManager.resolveDisplayName, Interface.getString
	local told
	ActionInjury.deliverRequest = function(_, sender, _, text) told = text == "gurps_action_contest_ended" and sender end
	Interface.getString = function(key) return key == "attack_result_sender" and "%s > %s" or key end
	ActorManager.resolveDisplayName = function(actor) return assert(actor, "no actor").name end
	records[ct], pc.ct = nil, ""
	newSpellAction("", {contestStep(), gain("id-1", "targets", "")})
	targets = {}
	ActionsManager.actionDrop(dragSpell("spell"), a)
	step("ability", pc, 8)
	flush()
	told = nil
	ActionContest.stop(table.remove(thrown, 1).roll.sGurpsContest)
	records[ct], pc.ct = tracker, ct
	ActionInjury.deliverRequest, ActorManager.resolveDisplayName, Interface.getString = deliver, resolveName, getString
	expect(tostring(told), "Mage > Goblin", "a contest of a caster outside the tracker")
	idle()
	ended = {}

	-- An error in the throw itself, and dice that land before the throw returns
	local throw = ActionsManager.roll
	ActionsManager.roll = function(actor, ...)
		if actor == b then error("broken throw") end
		return throw(actor, ...)
	end
	openShared()
	assert(not pcall(step, "ability", pc, 8))
	ActionsManager.roll = throw
	flush()
	answer(a, 16)
	answer(troll, 16)
	expect(runSteps(), WINNERS, "an error in the throw")
	checkEndings(3, "an error in the throw")
	openShared()
	ActionsManager.roll = function(actor, vTargets, roll, ...)
		throw(actor, vTargets, roll, ...)
		if roll.sGurpsContest then answer(actor, 16) end
	end
	step("ability", pc, 8)
	ActionsManager.roll = throw
	expect(runSteps(), EVERYONE, "dice that land at once")
	checkEndings(3, "dice that land at once")

	-- An error in the last contest to start, when the others have a result already
	contestOptions.gm = "on"
	yards[a] = 9
	openShared("resist", "yard")
	table.remove(thrown, 1)
	targets = {troll, a, b}
	clickSpell()
	local restore = replaceCheck(function() error("broken check") end)
	assert(not pcall(step, "ability", pc, 8))
	restore()
	expect(runSteps(), "effect>Troll:Lose; DX: 2, effect>Goblin:Lose; DX: 3, effect>Mage:Lost; DX: 2")
	checkEndings(3, "an error in the last check")
	yards[a] = 3

	-- Nobody has a result: no step runs and nothing keeps waiting
	contestOptions.gm = "off"
	openShared()
	step("ability", pc, 8)
	expect(runSteps(), "")
	checkEndings(3, "Off")
	contestOptions.gm = "on"
	openShared()
	step("ability", pc, 8)
	for _ = 1, 3 do ActionContest.cancel(table.remove(thrown, 1).roll.sGurpsContest) end
	expect(runSteps(), "")
	checkEndings(3, "all cancelled")

	-- Contests turned off while the opening roll is in the air
	openShared()
	contestOptions.scope = "npc"
	step("ability", pc, 8)
	flush()
	assert(#thrown == 0 and #ended == 0)
	contestOptions.scope = "all"

	-- An option turned off during the wait
	contestOptions.gm = "prompt"
	for option,ran in pairs({PROMPTCONTEST = "effect>Goblin:Win; DX: 10, effect>Mage:Won; DX: 10", AUTOCONTESTRES = ""}) do
		openShared()
		step("ability", pc, 8)
		ActionContest.answerHost(row(a), true)
		answer(a, 16)
		contestOptions.gm, contestOptions.scope = option == "PROMPTCONTEST" and "off" or "prompt", option == "AUTOCONTESTRES" and "npc" or "all"
		contestOptions.callbacks[option]()
		expect(runSteps(), ran, option)
		contestOptions.gm, contestOptions.scope = "prompt", "all"
		checkEndings(3, option)
	end
end)

case("a player opponent can answer, decline, pass, leave or be taken over without holding up a shared Contest", function()
	placeShared()
	countEndings()
	local row = pendingRows()
	local function join(mode)
		b.owner, activeUsers, identities = "Sam", {"Sam"}, {Sam = {"id-3"}}
		handlers.gurpscontestuser({sUser = "Sam", sRollMode = mode or "prompt"})
	end
	join()
	local function reply(prompt, fields)
		local msg = {sId = prompt.sId, sUser = "Sam", sRoller = prompt.sRoller, sRollerCT = prompt.sRollerCT, sRollerID = prompt.sRollerID, sOffer = prompt.sOffer}
		for k,v in pairs(fields) do msg[k] = v end
		handlers.gurpscontestreply(msg)
		handlers.gurpscontestreply(msg) -- a repeated answer does nothing
	end
	local function rollForPlayer()
		flush()
		answer(b, 16)
	end
	local endings = {
		{"an answer", EVERYONE, function(prompt) reply(prompt, {sDice = "655"}) end},
		{"a decline", WINNERS, function(prompt) reply(prompt, {sDecline = "1"}) end},
		{"a pass", EVERYONE, function(prompt) reply(prompt, {sPass = "1"}) rollForPlayer() end},
		{"a player who left", EVERYONE, function()
			activeUsers = {}
			userEvents.onLogin("Sam", false)
			rollForPlayer()
			join()
		end},
		{"another option", WINNERS, function() join("on") join() end},
		{"/contest", EVERYONE, function() slash.contest() rollForPlayer() end},
		{"a held row, discarded", WINNERS, function()
			join("off")
			ActionContest.answerHost(row(b), false)
			join()
		end},
		{"a combatant replaced at the same path", WINNERS, function(prompt)
			seq.onCombatantDeleted = noop
			dbHandlers["combattracker.list:onChildAdded"](nil, b)
			reply(prompt, {sDice = "655"})
		end},
		{"a reply that raises an error", WINNERS, function(prompt)
			local commit = ActionsManagerGURPS4e.commitRollUses
			ActionsManagerGURPS4e.commitRollUses = function() error("broken result") end
			assert(not pcall(reply, prompt, {sDice = "655"}))
			ActionsManagerGURPS4e.commitRollUses = commit
		end},
	}
	for _,ending in ipairs(endings) do
		for _,last in ipairs({false, true}) do
			openShared()
			step("ability", pc, 8)
			local prompt
			for _,sent in ipairs(outgoing) do prompt = sent.msg.type == "gurpscontestprompt" and sent.msg or prompt end
			flush()
			assert(prompt and #thrown == 2, ending[1])
			if last then answer(a, 16) answer(troll, 16) end
			ending[3](prompt)
			flush()
			if not last then answer(a, 16) answer(troll, 16) end
			expect(runSteps(), ending[2], ending[1] .. (last and " last" or " first"))
			checkEndings(3, ending[1])
		end
	end

	-- The GM's own option is Off: the others drop out, and so does a check that the player passes back
	contestOptions.gm = "off"
	for _,answered in ipairs({true, false}) do
		openShared()
		step("ability", pc, 8)
		local prompt
		for _,sent in ipairs(outgoing) do prompt = sent.msg.type == "gurpscontestprompt" and sent.msg or prompt end
		flush()
		reply(prompt, answered and {sDice = "655"} or {sPass = "1"})
		expect(runSteps(), answered and "effect>Orc:Win; DX: 8, effect>Mage:Won; DX: 8" or "")
		checkEndings(3, "the GM's option is Off")
	end
end)

case("an edited action, another owner or a deleted caster stops every step of a shared use", function()
	placeShared()
	countEndings()
	for what,change in pairs({
		["a changed step"] = function() contestSteps[2].expression = "Win; DX: 9" end,
		["a changed branch that another target uses"] = function() contestSteps[3].expression = "Lose; DX: 9" end,
		["a changed contest"] = function() contestSteps[1].contestmod = 1 end,
		["a cleared checkbox"] = function() spellAction = DB.getChild(spell, "combataction") spellAction.rollshared = 0 end,
		["another owner"] = function() pc.owner = "Sam" return function() pc.owner = "Pat" end end,
		["a deleted caster"] = function()
			local tracker = records[pc.ct]
			CombatManager.onDeleteCombatantEvent(tracker)
			records[pc.ct] = nil
			CombatManager.onPostDeleteCombatantEvent()
			return function() node(pc.ct, tracker) end
		end,
	}) do
		for changed = 0, 2 do
			local restore
			if what == "another owner" then
				asPlayer(function() openShared() step("ability", pc, 8) end)
			else
				openShared()
				step("ability", pc, 8)
			end
			flush()
			for i,target in ipairs({a, b, troll}) do
				if i > changed and not restore then restore = change() or noop end
				if what ~= "a deleted caster" or i <= changed then answer(target, target == b and 3 or 16) end
			end
			if what == "a deleted caster" then
				for _ = 1, 3 - changed do assert(not ActionContest.isRolling(table.remove(thrown, 1).roll.sGurpsContest)) end
			end
			expect(runSteps(), "", what .. " after " .. changed .. " answers")
			assert((#warnings == 0) == (what == "a deleted caster"), what .. ": " .. #warnings)
			checkEndings(3, what)
			restore()
		end
	end

	-- The last check comes when the steps start
	openShared()
	step("ability", pc, 8)
	flush()
	answer(a, 16)
	answer(b, 16)
	contestSteps[7].expression, warnings = "Even; DX: 1", {}
	answer(troll, 16)
	expect(runSteps(), EVERYONE, "a branch that nobody uses may change")
	assert(#warnings == 0)
	contestSteps[7].expression = "Even"
end)

case("a target that leaves gets no steps and doesn't count for Self", function()
	placeShared()
	-- During the throw, during the contests and between two steps
	for _,mode in ipairs({"yard", "table"}) do
		newSharedAction(mode, {gain("id-1", "targets", "success"), gain("id-2", "self", "success", 2), gain("id-3", "self", "failure", 3), gain("id-4", "targets", "", 4)})
		targets = {a, b, troll}
		clickSpell()
		deleteCombatant(a)
		step("ability", pc, mode == "yard" and 10 or 13)
		assert(messages[#messages].msg.text:find("%)\nOrc: [^\n]+\nTroll: [^\n]+$"), messages[#messages].msg.text)
		expect(runSteps(), "gain>Mage:3, gain>Orc:4, gain>Troll:4", "the only target that succeeded left")
		node(a.path, a)
		clickSpell()
		step("ability", pc, mode == "yard" and 8 or 11)
		flush()
		assert(step("gain", pc).targets[1] == a)
		deleteCombatant(troll)
		expect(runSteps():gsub("^gain>Orc:1, ", ""), "gain>Mage:2, gain>Goblin:4, gain>Orc:4")
		node(troll.path, troll)
		clickSpell()
		for _,target in ipairs({a, b, troll}) do deleteCombatant(target) end
		warnings = {}
		step("ability", pc, 8)
		expect(runSteps(), "", "every target left")
		assert(#warnings == 1 and warnings[1] == "gurps_sequence_target")
		assert(messages[#messages].msg.text:sub(-4) == "(14)", messages[#messages].msg.text)
		for _,target in ipairs({a, b, troll}) do node(target.path, target) end
	end
	openShared()
	step("ability", pc, 8)
	flush()
	answer(a, 18)
	answer(b, 16)
	deleteCombatant(a)
	answer(troll, 16)
	expect(runSteps(), "effect>Orc:Win; DX: 8, effect>Troll:Win; DX: 9, effect>Mage:Won; DX: 9", "a winner left before the last answer")
	node(a.path, a)
end)

case("the GM works out every outcome, and ignores a shared roll that doesn't fit the action", function()
	placeShared()
	local steps = {gain("id-1", "targets", "success")}
	local action
	local function send(range, contest, begin, result, change)
		action = newSharedAction(range, contest and {contestStep(), unpack(steps)} or steps)
		targets, outgoing = {a, b, troll}, {}
		asPlayer(function()
			clickSpell()
			for k,v in pairs(begin or {}) do outgoing[1].msg[k] = v or nil end
			step("ability", pc, 8)
			outgoing[2].msg.sTargets = outgoing[1].msg.sTargets
			for k,v in pairs(result or {}) do outgoing[2].msg[k] = v or nil end
		end)
		if change then change() end
		local sent = {outgoing[1].msg, outgoing[2].msg}
		flush()
		for _,target in ipairs(contest and #thrown > 0 and {a, b, troll} or {}) do answer(target, 16) end
		return runSteps(), sent
	end
	local ran, sent = send("yard")
	expect(ran, "gain>Goblin:1, gain>Orc:1")
	assert(sent[1].sShared == "1" and sent[1].sTargets == ALL and sent[2].sTarget == "14" and sent[2].sRangeMods == "-3|-5|-8" and sent[2].sTotal == "8")
	-- Replays of either message do nothing
	for _,msg in ipairs(sent) do handlers[msg.type](msg) end
	handlers[sent[2].type](sent[2])
	expect(runSteps(), "", "a replay")
	expect(send("", true), "gain>Goblin:1, gain>Orc:1, gain>Troll:1")

	local ids = {seq.getCombatantId(a.path), seq.getCombatantId(b.path)}
	for i,row in ipairs({
		{"yard", false, nil, {sRangeMods = "-3|-5"}}, {"yard", false, nil, {sRangeMods = "-3|-5|-8|-1"}}, {"yard", false, nil, {sRangeMods = "-3|-5|1"}},
		{"yard", false, nil, {sRangeMods = "-3|-5|-0.5"}}, {"yard", false, nil, {sRangeMods = false}}, {"yard", false, nil, {sTotal = "2"}}, {"yard", false, nil, {sTarget = "14.5"}},
		{"yard", false, nil, {sTargets = a.path}}, {"yard", false, nil, {sOutcome = "failure"}}, {"", true, nil, {sRangeMods = "0|0|0"}},
		{"yard", false, {sShared = false}}, {"", true, {sShared = false}}, {"yard", false, {sRangeTargets = a.path}},
		{"yard", false, {sTargets = a.path .. "|" .. a.path, sRangeTargets = a.path .. "|" .. a.path, sTargetIDs = ids[1] .. "|" .. ids[1]}, {sRangeMods = "-3|-3"}},
		{"yard", false, {sTargets = a.path, sRangeTargets = a.path, sTargetIDs = ids[1]}, {sRangeMods = "-3"}},
		{"", true, {sTargets = pc.ct .. "|" .. a.path, sRangeTargets = pc.ct .. "|" .. a.path, sTargetIDs = seq.getCombatantId(pc.ct) .. "|" .. ids[1]}},
		{"yard", false, nil, nil, function() action.rollshared = 0 end}, {"", false, {sShared = "1"}}, {"yard", false, nil, nil, function() action.rollrange = "" end},
	}) do
		local forged = send(unpack(row, 1, 5))
		expect(forged, "", "forgery " .. i)
	end

	-- A change of Range that arrives before the use begins
	for _,row in ipairs({{"yard", ""}, {"", "yard"}}) do
		warnings = {}
		action = newSharedAction(row[1], {contestStep(), unpack(steps)})
		targets, outgoing = {a, b, troll}, {}
		asPlayer(function() clickSpell() step("ability", pc, 8) end)
		action.rollrange = row[2]
		local result = outgoing[2].msg
		flush()
		handlers[result.type](result)
		assert(#thrown == 0 and #warnings == 1 and warnings[1] == "gurps_sequence_changed", "a changed Range was silent")
	end

	-- A list of repeated or unknown combatants doesn't grow what the later steps carry
	action = newSpellAction("yard", {rangeStep("id-1", "yard")})
	targets, outgoing = {a}, {}
	asPlayer(function()
		clickSpell()
		outgoing[1].msg.sRangeTargets = (a.path .. "|gone|"):rep(20)
		step("ability", pc, 8)
	end)
	flush()
	assert(thrown[1].roll.sGurpsRangeTargets == a.path, thrown[1].roll.sGurpsRangeTargets)
	step("ability", pc, 8)
	expect(runSteps(), "")

	-- A flag without the checkbox, and several targets for an action that needs one roll each.
	-- The setting may have changed on the way, so the GM hears about it.
	action = newSpellAction("yard", steps)
	targets = {a}
	local getTargetContext = SharedRollManager.getTargetContext
	SharedRollManager.getTargetContext = function(context, ...)
		assert(not context.tRangeMods, "each target copied the ranges of them all")
		return getTargetContext(context, ...)
	end
	send("yard")
	action = newSpellAction("yard", steps)
	targets = {a}
	for _,shared in ipairs({"1", false}) do
		warnings = {}
		asPlayer(function()
			clickSpell()
			local begin = outgoing[1].msg
			begin.sShared, begin.sTargets, begin.sRangeTargets, begin.sTargetIDs = shared or nil, a.path .. "|" .. b.path, a.path .. "|" .. b.path, ids[1] .. "|" .. ids[2]
			step("ability", pc, 3)
			outgoing[2].msg.sTargets, outgoing[2].msg.sRangeMods = begin.sTargets, shared and "0|0" or nil
		end)
		expect(runSteps(), "", "one roll for two targets without the checkbox")
		assert(#warnings == 1 and warnings[1] == "gurps_sequence_changed")
	end
end)

case("chat shows the dice once with a line for each target, and caps only where they apply", function()
	placeShared()
	Interface.getString = function(key) return contestStrings[key] or key end
	local function lines(i) return (messages[i or 1].msg.text:gsub("\n", " / ")) end
	local range = "[gurps_action_range %s]"
	newSharedAction("yard", {gain("id-1", "targets", "success")})
	clickSpell()
	ModifierStack.reset()
	step("ability", pc, 8)
	assert(#messages == 1 and messages[1].msg.sender == "Mage")
	expect(lines(), "[SPELL] / Restore (14) / Goblin: " .. range:format(-3) .. " (11) [ Success! ] by 3 / Orc: " .. range:format(-5) .. " (9) [ Success! ] by 1 / Troll: "
			.. range:format(-8) .. " (6) [ Failure! ] by 2")
	runSteps()

	-- Caps: 16 for everyone, or the opponent's score if that is higher, and a cap on the roll itself
	spell.level, b["attributes.will"] = 30, 20
	for _,player in ipairs({false, true}) do
		local function open() assert(openShared("", "yard", {contestcapenabled = 1, contestcap = 16}).sGurpsTargetCaps == (not player and "16|20|16" or nil)) step("ability", pc, 10) end
		if player then asPlayer(open) else open() end
		local note = " / " .. contestStrings.gurps_action_contest_cap_note:format(16)
		expect(lines(), "[SPELL] / Restore (30) / Goblin: " .. range:format(-3) .. (player and " (27) [ Success! ] by 17" or " (27) -> (16) [ Success! ] by 6") .. " / Orc: "
				.. range:format(-5) .. (player and " (25) [ Success! ] by 15" or " (25) -> (20) [ Success! ] by 10") .. " / Troll: "
				.. range:format(-8) .. (player and " (22) [ Success! ] by 12" .. note or " (22) -> (16) [ Success! ] by 6"))
		flush()
		messages = {}
		for _,target in ipairs({a, b, troll}) do answer(target, 16) end
		-- The GM sees the cap of each opponent once: in the opening, or in the result of a player's opening
		for i,cap in ipairs({"27 / 16", "25 / 20", "22 / 16"}) do
			local score, limit = cap:match("(%d+) / (%d+)")
			assert((lines(2 * i):find(contestStrings.gurps_action_contest_capped:format(score, limit), 1, true) ~= nil) == player, lines(2 * i))
		end
		expect(runSteps(), "effect>Goblin:Win; DX: 10, effect>Orc:Win; DX: 6, effect>Troll:Win; DX: 9, effect>Mage:Won; DX: 10")
	end
	-- The note about the cap appears only if it limits a target
	b["attributes.will"] = 14
	asPlayer(function() openShared("", "yard", {contestcapenabled = 1, contestcap = 27}) step("ability", pc, 10) end)
	assert(not lines():find(contestStrings.gurps_action_contest_cap_note:format(27), 1, true))
	thrown, outgoing = {}, {}

	local alone = rangeStep("id-0", "yard")
	alone.rollshared, alone.rollcapenabled, alone.rollcap = 1, 1, 24
	local action = newStandaloneAction({alone, contestStep(), mark("id-1", "targets", "success", "Win; DX: [MOS]")})
	action.gurpsactions[2].contestcapenabled, action.gurpsactions[2].contestcap = 1, 26
	for _,player in ipairs({false, true}) do
		targets, messages = {a, b, troll}, {}
		if player then asPlayer(pressRun, action) asPlayer(step, "ability", pc, 10) else pressRun(action) step("ability", pc, 10) end
		expect(lines(), "[SPELL] / Restore (30) / Goblin: " .. range:format(-3) .. " (27) -> (24) [ Success! ] by 14 / Orc: " .. range:format(-5) .. " (25) -> (24) [ Success! ] by 14 / Troll: "
				.. range:format(-8) .. " (22) [ Success! ] by 12")
		flush()
		messages = {}
		for _,target in ipairs({a, b, troll}) do answer(target, 16) end
		assert(not lines(2):find(contestStrings.gurps_action_contest_capped:format(27, 24), 1, true), "the opening already showed the cap on the roll")
		expect(runSteps(), "effect>Goblin:Win; DX: 14, effect>Orc:Win; DX: 14, effect>Troll:Win; DX: 12")
	end

	-- A player's modifier can raise the Contest cap for their own score, up to the cap on the roll
	action.gurpsactions[2].contestcap, action.gurpsactions[2].expression, action.gurpsactions[2].contestkind = 20, "12", nil
	b.owner, activeUsers, identities = "Sam", {"Sam"}, {Sam = {"id-3"}}
	handlers.gurpscontestuser({sUser = "Sam", sRollMode = "prompt"})
	pressRun(action)
	assert(thrown[1].roll.sGurpsTargetCaps == "20|20|20")
	outgoing = {}
	step("ability", pc, 10)
	local prompt
	for _,sent in ipairs(outgoing) do prompt = sent.msg.type == "gurpscontestprompt" and sent.msg or prompt end
	flush()
	answer(a, 16)
	answer(troll, 16)
	handlers.gurpscontestreply({sId = prompt.sId, sUser = "Sam", sRoller = prompt.sRoller, sRollerCT = prompt.sRollerCT, sRollerID = prompt.sRollerID, sOffer = prompt.sOffer,
		sDice = "655", sMod = "13"})
	expect(runSteps(), "effect>Goblin:Win; DX: 10, effect>Orc:Win; DX: 14, effect>Troll:Win; DX: 10")
end)

case("a hidden target keeps the whole shared roll with the GM", function()
	placeShared()
	local function allSecret(what)
		assert(#messages > 0, what)
		for _,sent in ipairs(messages) do assert(sent.msg.secret and sent.recipient == "", what .. ": " .. sent.msg.text) end
	end
	for _,when in ipairs({"before", "in the air"}) do
		for _,player in ipairs({false, true}) do
			for _,steps in ipairs({{}, {selfStep()}, {gain("id-1", "targets", ""), rangeStep("id-2", "yard"), gain("id-3", "self", "")}}) do
				local function roll()
					newSharedAction("yard", steps)
					messages, targets, b.hidden = {}, {a, b, troll}, when == "before" or nil
					clickSpell()
					assert(#thrown == 1 and (thrown[1].roll.bSecret or false) == (when == "before"))
					b.hidden = true
					step("ability", pc, 8)
				end
				if player then asPlayer(roll) else roll() end
				expect(runSteps(), ({"", "gain>Mage:1 (GM)", "gain>Goblin:1 (GM), gain>Orc:1 (GM), gain>Troll:1 (GM), ability>:-3|-5|-8 (GM), gain>Mage:1 (GM)"})[steps[2] and 3 or #steps + 1])
				allSecret(when)
			end
		end
	end

	-- Hidden while the opponents answer: whatever comes afterwards stays with the GM
	for _,hidden in ipairs({a, b, troll}) do
		b.hidden = nil
		openShared()
		step("ability", pc, 8)
		flush()
		answer(a, 16)
		hidden.hidden, messages = true, {}
		answer(b, 16)
		answer(troll, 16)
		allSecret("during the contests")
		expect(runSteps(), (EVERYONE:gsub(", ", " (GM), ")) .. " (GM)")
		hidden.hidden = nil
	end
	-- So do the steps when the hidden opponent drops out, or is hidden after that
	newSharedAction("", {contestStep(), selfStep(), gain("id-2", "self", "")})
	clickSpell()
	step("ability", pc, 8)
	flush()
	answer(a, 16)
	answer(troll, 16)
	ActionContest.cancel(table.remove(thrown, 1).roll.sGurpsContest)
	flush()
	assert(not thrown[1].roll.bSecret)
	b.hidden = true
	step("gain", pc)
	expect(runSteps(), "gain>Mage:1 (GM)")
	b.hidden = nil
	openShared()
	step("ability", pc, 8)
	flush()
	answer(a, 16)
	answer(troll, 16)
	b.hidden = true
	ActionContest.cancel(table.remove(thrown, 1).roll.sGurpsContest)
	expect(runSteps(), (WINNERS:gsub(", ", " (GM), ")) .. " (GM)")
	b.hidden = nil
	-- A player whose opponent list holds a hidden combatant isn't asked to roll
	b.owner, activeUsers, identities = "Sam", {"Sam"}, {Sam = {"id-3"}}
	handlers.gurpscontestuser({sUser = "Sam", sRollMode = "prompt"})
	a.hidden = true
	openShared()
	step("ability", pc, 8)
	for _,sent in ipairs(outgoing) do assert(sent.msg.type ~= "gurpscontestprompt") end
	flush()
	assert(#thrown == 3)
	for _,target in ipairs({a, b, troll}) do answer(target, 16) end
	runSteps()

	-- One private opposing roll makes the steps private, not the other opponents' rolls
	a.hidden, b.owner, activeUsers = nil, nil, {}
	openShared()
	step("ability", pc, 8)
	flush()
	messages, thrown[1].roll.bSecret = {}, true
	answer(a, 16)
	answer(b, 16)
	assert(messages[1].msg.secret and messages[2].msg.secret and not messages[3].msg.secret and not messages[4].msg.secret)
	answer(troll, 16)
	expect(runSteps(), (EVERYONE:gsub(", ", " (GM), ")) .. " (GM)")

	-- A disabled roll tells only the GM
	b.hidden, targets = true, {a, b, troll}
	local notices = {}
	DisabledRollManager.isRollDisabled = yes
	DisabledRollManager.outputNotice = function(_, _, _, secret) table.insert(notices, secret or false) end
	for _,steps in ipairs({{}, {selfStep()}}) do
		newSharedAction("yard", steps)
		clickSpell()
	end
	assert(#notices == 2 and notices[1] and notices[2] and #thrown == 0)
end)

case("a shared roll goes through the tower, a consciousness check, secret dice and the dice window as one roll", function()
	placeShared()
	local steps = {gain("id-1", "targets", "success"), selfStep()}
	local ran = "gain>Goblin:1, gain>Orc:1, gain>Mage:1"
	local secret = ran:gsub(", ", " (GM), ") .. " (GM)"
	newSharedAction("yard", steps)
	goTower()
	clickSpell()
	reachTower(1)
	assert(thrown[1].roll.bTower and thrown[1].roll.bSecret and thrown[1].roll.sGurpsRangeMods == "-3|-5|-8")
	step("ability", pc, 8)
	assert(#messages == 1 and messages[1].msg.secret)
	expect(runSteps(), secret, "the tower")

	OptionsManager.isOption, targets = no, {a, b, troll}
	Input.isControlPressed = yes
	clickSpell()
	Input.isControlPressed = no
	step("ability", pc, 8)
	expect(runSteps(), secret, "Ctrl")

	-- A held roll keeps its targets and measures again when it is made
	local hold = ConsciousnessManager.holdIfRequired
	local resume
	ConsciousnessManager.holdIfRequired = function(_, rolls, fn)
		assert(#rolls == 1)
		resume = fn
		return true
	end
	clickSpell()
	assert(#thrown == 0)
	targets, yards[b] = {troll}, 4
	resume()
	assert(#thrown == 1 and thrown[1].roll.sGurpsRangeMods == "-3|-4|-8" and thrown[1].roll.sGurpsTargets == ALL and not thrown[1].roll.bSecret)
	step("ability", pc, 8)
	expect(runSteps(), ran, "a held roll")
	targets = {a, b, troll}
	clickSpell()
	b.hidden = true
	resume()
	assert(thrown[1].roll.bSecret, "a target was hidden during the hold")
	step("ability", pc, 8)
	expect(runSteps(), secret, "a hidden target of a held roll")
	b.hidden = nil
	yards[b] = 5

	-- The targets and the settings of a held roll count when it is made
	local each = "gain>Goblin:1, gain>Mage:1, gain>Orc:1, gain>Mage:1, gain>Mage:1"
	for _,row in ipairs({
		-- Range and checkbox at the click, the same when the roll is made, rolls, then what runs after an 8
		{"yard", 1, "yard", 1, 1, ran}, {"yard", 0, "yard", 0, 3, each}, {"", 1, "yard", 1, 1, ran}, {"", 0, "yard", 0, 3, each}, {"", 0, "yard", 1, 1, ran},
		{"yard", 1, "", 1, 1, "gain>Goblin:1, gain>Orc:1, gain>Troll:1, gain>Mage:1"},
	}) do
		for _,own in ipairs({false, true}) do
			local action = newSpellAction(row[1], own and {selfStep()} or steps)
			action.rollshared, targets, warnings = row[2], row[1] == "" and {a, b, troll} or {}, {}
			clickSpell()
			action.rollrange, action.rollshared, targets = row[3], row[4], {a, b, troll}
			resume()
			assert(#thrown == row[5], #thrown)
			for _ = 1, row[5] do
				assert((thrown[1].roll.sGurpsRangeMods ~= nil) == (row[5] == 1 and row[3] ~= ""))
				table.insert(thrown, table.remove(thrown, 1))
			end
			for _ = 1, row[5] do step("ability", pc, 8) end
			local expected = own and row[6]:gsub("gain>%u%l+:1, ", function(v) return v:find("Mage") and v or "" end) or row[6]
			expect(runSteps(), expected, string.format("Range %s during a hold", row[3]))
			assert(#warnings == 0, warnings[1])
		end
	end
	-- An ability without steps, and the Combat dice, follow the settings too
	for _,row in ipairs({{"yard", 0, "", 0, 1}, {"yard", 0, "yard", 1, 1}, {"", 0, "yard", 0, 3}}) do
		for _,dice in ipairs({"spell", "Combat", "Combat with steps"}) do
			local action = newSpellAction(row[1], dice == "Combat with steps" and steps or nil)
			action.rollshared, targets = row[2], {}
			RollableManager.getKind({["rollable_button_" .. (dice == "spell" and dice or "linkedability")] = true}).roll(nil, nil, dice == "spell" and spell or action, pc)
			action.rollrange, action.rollshared, targets = row[3], row[4], {a, b, troll}
			resume()
			assert(#thrown == row[5], dice .. " made " .. #thrown .. " rolls")
			for i = 1, row[5] do
				local roll = step("ability", pc, 8).roll
				assert(roll.nMod == (row[5] == 3 and ({-3, -5, -8})[i] or 0) and roll.sGurpsRangeMods == (row[4] == 1 and "-3|-5|-8" or nil))
			end
			expect(runSteps(), "", dice)
		end
	end

	-- Each new roll is made once, also if the held roll had several targets of its own
	local action = newSpellAction("")
	assert(#ActionsManagerGURPS4e.onPostTargeting(pc, {{a}, {b}}, {AbilityActionManager.getOpeningCheck(spell)}) == 0)
	action.rollrange = "yard"
	resume()
	expect(#thrown .. ":" .. thrown[1].roll.nMod .. ":" .. thrown[2].roll.nMod, "2:-3:-5")
	for _ = 1, 2 do step("ability", pc, 8) end

	-- Opponents selected during the hold oppose the roll, except one that the roll is disabled against
	local isDisabled, notice = DisabledRollManager.isRollDisabled, DisabledRollManager.outputNotice
	local notices = 0
	DisabledRollManager.outputNotice = function() notices = notices + 1 end
	for _,row in ipairs({
		{0, {}, "effect>Goblin:Win; DX: 10, effect>Mage:Won; DX: 10, effect>Orc:Win; DX: 8, effect>Mage:Won; DX: 8, effect>Troll:Win; DX: 9, effect>Mage:Won; DX: 9"},
		{0, {pc}, "effect>Goblin:Win; DX: 10, effect>Mage:Won; DX: 10, effect>Troll:Win; DX: 9, effect>Mage:Won; DX: 9", true},
		{1, {pc}, EVERYONE}, {1, {}, nil}, {0, {}, nil},
	}) do
		local action = newSharedAction("", {contestStep(), mark("id-1", "targets", "success", "Win; DX: [MOV]"), mark("id-2", "self", "success", "Won; DX: [MOV]")})
		action.rollshared, targets, warnings, notices = row[1], row[2], {}, 0
		clickSpell()
		assert(#warnings == 0 and #thrown == 0)
		targets = row[3] and {a, b, troll} or {}
		DisabledRollManager.isRollDisabled = row[4] and function(_, roll) return roll.sGurpsOpponent == b.name end or isDisabled
		resume()
		assert(notices == (row[4] and 1 or 0) and #warnings == (row[3] and 0 or 1) and (row[3] or warnings[1] == "gurps_sequence_contest_target"), "during a hold")
		for _ = 1, #thrown do step("ability", pc, 8) end
		flush()
		for _ = 1, #thrown do answer(thrown[1].actor, 16) end
		expect(runSteps(), row[3] or "", "opponents selected during a hold")
	end
	DisabledRollManager.isRollDisabled, DisabledRollManager.outputNotice = isDisabled, notice

	-- A later Roll stays with the GM if a target was hidden while a check held it
	ConsciousnessManager.holdIfRequired, targets = hold, {a, b, troll}
	for _,row in ipairs({{false, "effect>Mage:Edge"}, {true, "effect>Mage:Edge (GM)"}, {true, "effect>Mage:Edge (GM)", true}, {false, "effect>Mage:Edge", true}}) do
		-- Hidden GM dice alone don't make the effects private
		OptionsManager.isOption = function(k, v) return k == "REVL" and v == "off" and row[3] or false end
		ConsciousnessManager.holdIfRequired = hold
		newSharedAction("yard", {rangeStep("id-1", ""), mark("id-2", "self", "success", "Edge")})
		clickSpell()
		ConsciousnessManager.holdIfRequired = function(_, _, fn) resume = fn return true end
		step("ability", pc, 8)
		flush()
		assert(#thrown == 0)
		troll.hidden = row[1]
		resume()
		troll.hidden = nil
		assert((thrown[1].roll.bSecret or false) == (row[1] or row[3] or false), "wrong privacy for a held Roll step")
		step("ability", pc, 8)
		expect(runSteps(), row[2], "after a held Roll step")
	end
	OptionsManager.isOption = no
	newSharedAction("yard", steps)
	ConsciousnessManager.holdIfRequired = hold

	-- Closing the dice window cancels the whole use, and a submitted throw counts
	for _,submitted in ipairs({false, true}) do
		clickSpell()
		local made = submitted and thrown[1].roll or table.remove(thrown, 1).roll
		local entry = setmetatable({super = {setData = noop, onClose = noop, processOK = noop}, desc = {setValue = noop}, closeEntry = noop}, {__index = _G})
		entry.self = entry
		setfenv(assert(loadstring(gurpsManualEntry)), entry)()
		entry.setData(made, pc, {})
		if submitted then entry.processOK() end
		entry.onClose()
		if not submitted then
			made.nTotal = 8
			ActionsManager.resolveAction(pc, nil, made)
		else
			step("ability", pc, 8)
		end
		expect(runSteps(), submitted and ran or "", submitted and "submitted" or "closed")
	end
end)

case("two shared uses by one caster stay apart", function()
	placeShared()
	openShared("", "", nil)
	clickSpell()
	assert(#thrown == 2 and thrown[1].roll.sGurpsUse ~= thrown[2].roll.sGurpsUse)
	step("ability", pc, 8)
	step("ability", pc, 14)
	flush()
	assert(#thrown == 6)
	-- The second use ends first, and the first one is still complete
	for _ = 1, 3 do table.insert(thrown, table.remove(thrown, 1)) end
	for i,target in ipairs({a, b, troll}) do
		assert(thrown[1].actor == target)
		step("ability", target, 16)
		flush()
		assert(#thrown == (i < 3 and 6 - i or 4))
	end
	local waiting = {}
	for i = 1, 3 do waiting[i] = table.remove(thrown, 1) end
	expect(EffectManager.decodeEffect(thrown[1].roll).sName, "Win; DX: 4")
	for i = 3, 1, -1 do table.insert(thrown, 1, waiting[i]) end
	for _,target in ipairs({troll, b, a}) do answer(target, target == a and 3 or 16) end
	expect(runSteps(), "effect>Goblin:Win; DX: 4, effect>Orc:Win; DX: 2, effect>Troll:Win; DX: 3, effect>Mage:Won; DX: 4, "
			.. "effect>Orc:Win; DX: 8, effect>Troll:Win; DX: 9, effect>Goblin:Lose; DX: 0, effect>Mage:Won; DX: 9")
end)

if loadedForCase then return end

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
do
	local context = currentContext()
	assert(context.sUse == cast.roll.sGurpsUse and context.sSource == pc.path and context.sAbility == spellAction.path)
	assert(context.sTargets == a.path .. "|" .. b.path and context.sOutcome == "success")
	local opening = context.tOpening
	assert(opening.nTotal == 14 and opening.nTarget == 15 and opening.nMOS == 1 and opening.nMOF == 0)
end
seq.onCheck(pc, cast.roll)
assert(pool.resource_level == 7 and #thrown == 2)
flush()
assert(step("gain", pc).targets[1] == a)
flush()
assert(#thrown == 1)
assert(step("gain", pc).targets[1] == b)
flush()
local linked = step("effect", pc)
assert(linked.roll.nMod == 3 and #linked.targets == 2)
flush()
idle()
print("PASS ability records alone do not start sequences; target snapshots, native queue, chained hooks and no action charges")

do
	local saved = targets
	local action = node(pc.path .. ".combat.actionlist.id-margins", {name="Focus", parent=pc, gurpsactions={
		{path="id-1", type="roll", level=14, rollmod=-2},
		{path="id-2", type="roll", level=11},
		{path="id-3", type="gain", expression="2 HP", condition="success"},
		{path="id-4", type="effect", expression="Dazed; DX: [-MOF]", durationexpr="[MOF^/2]", condition="failure"},
	}})
	targets = {a}
	seq.start(action)
	targets = {b}
	seq.start(action)
	local first = step("ability", pc, 12).roll
	local second = step("ability", pc, 17).roll
	flush()
	local firstStep = thrown[1].roll.sGurpsStep
	local success = currentContext()
	assert(success.sUse == first.sGurpsUse and success.sTargets == a.path)
	assert(success.tOpening.nTarget == 12 and success.tOpening.nTotal == 12)
	assert(success.tOpening.bSuccess and success.tOpening.nMargin == 0)
	step("ability", pc, 18) -- later failure cannot replace the successful opener
	flush()
	assert(currentContext() == success and success.tOpening.nMOS == 0)
	assert(step("gain", pc).targets[1] == a)
	flush()
	assert(not seq.getCurrentStep(pc, firstStep))
	local failure = currentContext()
	assert(failure ~= success and failure.sUse == second.sGurpsUse and failure.sTargets == b.path)
	assert(failure.sOutcome == "failure" and failure.tOpening.bCriticalFailure)
	assert(failure.tOpening.nMargin == -5 and failure.tOpening.nMOF == 5)
	step("ability", pc, 3)
	flush()
	assert(currentContext() == failure and failure.tOpening.nMOF == 5)
	local applied = step("effect", pc)
	assert(applied.targets[1] == b and EffectManager.decodeEffect(applied.roll).sName == "Dazed; DX: -5")
	assert(EffectManager.decodeEffect(applied.roll).nDuration == 3)
	flush()
	idle()
	targets = saved
	print("PASS overlapping uses preserve independent opening margins and branches across opposite follow-up rolls")
end

do
	local saved, recordType = targets, ActorManager.getRecordType
	ActorManager.getRecordType = function() return "charsheet" end
	local function dragRun(action)
		local drag = newDragData()
		run_button.window = {getDatabaseNode = function() return action end}
		return drag, run_button.onDragStart(run_button, 0, 0, drag)
	end
	local heal = {path="id-2", type="gain", expression="2 HP", condition="success"}
	local shot = node(pc.path .. ".combat.actionlist.id-shot", {name="Shot", parent=pc,
		gurpsactions={{path="id-1", type="roll", level=14}, heal}})
	local bless = node(pc.path .. ".combat.actionlist.id-bless", {name="Bless", parent=pc,
		gurpsactions={{path="id-1", type="gain", expression="2 HP"}}})
	local both = node(pc.path .. ".combat.actionlist.id-both", {name="Both", parent=pc, gurpsactions={
		{path="id-1", type="gain", expression="2 HP"}, {path="id-2", type="gain", expression="1 HP", seqtarget="self"}}})
	targets = {a}
	for _,host in ipairs({true, false}) do
		Session.IsHost, Session.UserName = host, host and "GM" or "Pat"
		local drag, dragged = dragRun(shot)
		assert(dragged and drag.getType()=="ability" and drag.getDescription()=="Shot")
		idle()
		assert(ActionsManagerGURPS4e.getDroppedCheck(drag) == nil, "a waiting check accepted a sequence")
		for _,dropped in ipairs({b, false}) do
			ActionsManager.actionDrop(drag, dropped or nil)
			assert(#thrown==1 and thrown[1].roll.sGurpsTargets==(dropped or a).path)
			assert(thrown[1].targets[1]==(dropped or nil), "the opening roll lost the target it was dropped on")
			step("ability", pc, 10)
			Session.IsHost, Session.UserName = true, "GM"
			flush()
			assert(step("gain", pc).targets[1]==(dropped or a))
			flush()
			idle()
			Session.IsHost, Session.UserName = host, host and "GM" or "Pat"
		end
		ActionsManager.actionDrop(dragRun(bless), b)
		Session.IsHost, Session.UserName = true, "GM"
		flush()
		assert(step("gain", pc).targets[1]==b)
		flush()
		idle()
	end
	ActionsManager.actionDrop(dragRun(both), b)
	flush()
	assert(step("gain", pc).targets[1]==b)
	flush()
	assert(step("gain", pc).targets[1]==pc)
	flush()
	idle()
	local drag = dragRun(shot)
	local _, rolls = ActionsManager.actionDropHelper(drag)
	assert(#rolls==0, "the dice tower took a sequence")
	records[shot.path] = nil
	ActionsManager.actionDrop(drag, b)
	idle()
	local owns = RequestManager.ownsPC
	Session.IsHost, RequestManager.ownsPC = false, no
	local said = #warnings
	local _, foreign = dragRun(bless)
	pressRun(bless)
	RequestManager.ownsPC = owns
	assert(not foreign and #thrown==0, "a player ran the sequence of an NPC or another player's PC")
	assert(#warnings==said + 2 and warnings[#warnings]=="gurps_sequence_owner", "Run did nothing and gave no reason")
	Session.IsHost, Session.UserName = true, "GM"
	targets, ActorManager.getRecordType = saved, recordType
	print("PASS the run button drags the whole sequence onto a target and starts nothing until the drop")
end

do
	local saved, original = targets, spellAction.gurpsactions
	local oldAdd, oldCT, oldFaction = EffectManager.addEffectByTable, ActorManager.hasCT, ActorManager.isFaction
	local applied = {}
	ActorManager.hasCT, ActorManager.isFaction = yes, yes
	EffectManager.addEffectByTable = function(bearer, data)
		table.insert(applied, {bearer=bearer, name=data.sName, duration=data.nDuration, private=data.nGMOnly,
			unit=data.sUnits, expiration=data.sExpiration, init=data.sInitSource})
	end
	results.effect = ActionEffect.onEffect
	local template = "Focus; DR: [MOS3]; CHECK: [-MOF^/2]; WILL: [MOS*2]"
	local mark = {path="id-1", type="effect", expression=template, duration=4}
	spellAction.gurpsactions = {mark}
	targets = {a,b}
	Session.IsHost, Session.UserName = false, "Pat"
	seq.start(spellAction)
	step("ability", pc, 8)
	Session.IsHost, Session.UserName = true, "GM"
	flush()
	local roll = step("effect", pc).roll
	assert(roll.nMod == 4 and not roll.tGurpsContext)
	flush()
	idle()
	assert(#applied == 2 and applied[1].bearer == a and applied[2].bearer == b)
	for _,item in ipairs(applied) do
		assert(item.name == "Focus; DR: 3; CHECK: 0; WILL: 10" and item.duration == 4)
	end
	mark.seqtarget = "self"
	Input.isControlPressed = yes
	seq.start(spellAction)
	step("ability", pc, 16)
	flush()
	assert(step("effect", pc).roll.bSecret)
	flush()
	idle()
	Input.isControlPressed = no
	assert(#applied == 3 and applied[3].bearer == pc and applied[3].private == 1)
	assert(applied[3].name == "Focus; DR: 0; CHECK: -2; WILL: 0" and applied[3].duration == 4)
	assert(mark.expression == template and mark.duration == 4)
	mark.duration, mark.durationexpr, mark.seqtarget = 0, "[MOS*2]", "targets"
	mark.unit, mark.expiration, mark.initsource = "minute", "end", "target"
	Session.IsHost, Session.UserName = false, "Pat"
	seq.start(spellAction)
	step("ability", pc, 8)
	Session.IsHost, Session.UserName = true, "GM"
	flush()
	roll = step("effect", pc).roll
	flush()
	idle()
	assert(#applied == 5 and roll.nMod == 10 and not roll.sGurpsDuration)
	for i=4,5 do
		assert(applied[i].duration == 10 and applied[i].unit == "minute")
		assert(applied[i].expiration == "end" and applied[i].init == "target")
		assert(applied[i].name == "Focus; DR: 3; CHECK: 0; WILL: 10")
	end
	mark.seqtarget, mark.durationexpr = "self", "[MOF^/2]"
	Input.isControlPressed = yes
	seq.start(spellAction)
	step("ability", pc, 16)
	flush()
	step("effect", pc)
	flush()
	idle()
	Input.isControlPressed = no
	assert(#applied == 6 and applied[6].bearer == pc and applied[6].private == 1)
	assert(applied[6].duration == 2 and mark.durationexpr == "[MOF^/2]" and mark.duration == 0)
	print("PASS player and secret Self durations use independent margin arithmetic and preserve timing and units")
	EffectManager.addEffectByTable, ActorManager.hasCT, ActorManager.isFaction = oldAdd, oldCT, oldFaction
	results.effect, targets, spellAction.gurpsactions = nil, saved, original
	print("PASS player and secret Self effects resolve fresh margins for each use and preserve fixed duration")
end

do
	local original, oldAdd, oldCT = spellAction.gurpsactions, EffectManager.addEffectByTable, ActorManager.hasCT
	local added
	EffectManager.addEffectByTable = function(bearer, data)
		-- The real function first works out the scores and the formulas
		EffectManager.onEffectEval(bearer, data)
		added = data.sName
	end
	ActorCommonManager = {getBonus = EffectAmountManager.getScoreBonus, getEffectsBonus = function() return 0 end}
	ActorManager.hasCT, results.effect, pc["attributes.will"] = yes, ActionEffect.onEffect, 16
	spellAction.gurpsactions = {{path="id-1", type="effect", expression="Ward; DR: {_([WILL]+[MOS])/5_}"}}
	for total,effect in pairs({[13]="Ward; DR: 3", [9]="Ward; DR: 4", [4]="Ward; DR: 5"}) do
		seq.start(spellAction)
		step("ability", pc, total)
		flush()
		step("effect", pc)
		flush()
		idle()
		assert(added == effect, string.format("%d on the opening roll gave %s", total, added))
	end
	EffectManager.addEffectByTable, ActorManager.hasCT, results.effect, pc["attributes.will"] = oldAdd, oldCT, nil, nil
	ActorCommonManager, spellAction.gurpsactions = nil, original
	print("PASS a sequence works out a formula from the caster's score and the opening margin")
end

do
	local saved = targets
	targets = {a}
	local mark = {path="id-1", type="effect", expression="Focus; DR: [MOS]"}
	local restore = {path="id-2", type="gain", expression="1 HP"}
	local action = node(pc.path .. ".combat.actionlist.id-skip-margin", {parent=pc, gurpsactions={mark,restore}})
	local before = #warnings
	seq.start(action)
	assert(#warnings == before + 1 and warnings[#warnings] == "gurps_action_margin_missing")
	assert(step("gain", pc).targets[1] == a)
	flush()
	idle()
	table.insert(action.gurpsactions, {path="id-0", type="roll", level=13})
	mark.expression = "Focus; DR: [MOS]; DX: [MOF/0]"
	seq.start(action)
	step("ability", pc, 8)
	flush()
	assert(#warnings == before + 2 and warnings[#warnings] == "gurps_action_margin_invalid")
	assert(step("gain", pc).targets[1] == a)
	flush()
	idle()
	print("PASS unavailable and invalid margins skip only their effect and the next action executes")
	for _,duration in ipairs({"", "[MOV]"}) do
		mark.expression = duration == "" and "Focus; DR: [MOV]" or "Focus; DR: 1"
		mark.durationexpr = duration
		seq.start(action)
		step("ability", pc, 8)
		flush()
		assert(warnings[#warnings] == "gurps_action_victory_missing")
		assert(step("gain", pc).targets[1] == a)
		flush()
		idle()
	end
	targets = saved
	print("PASS unopposed rolls skip MOV effects and durations while preserving later actions")
end

do
	local saved = targets
	targets = {a}
	local mark = {path="id-1", type="effect", expression="Ward; DR: 1", durationexpr="[MOS]"}
	local restore = {path="id-2", type="gain", expression="1 HP"}
	local action = node(pc.path .. ".combat.actionlist.id-duration", {parent=pc, gurpsactions={mark,restore}})
	local function expectHeal()
		assert(step("gain", pc).targets[1] == a)
		flush()
		idle()
	end
	local before = #warnings
	seq.start(action)
	expectHeal()
	assert(#warnings == before + 1 and warnings[#warnings] == "gurps_action_margin_missing")
	table.insert(action.gurpsactions, {path="id-0", type="roll", level=13})
	for _,case in ipairs({{"[MOS]",13}, {"[MOS]",14}, {"[MOF]",10}, {"[-MOS]",9}, {"[MOS/2]",12},
			{"[MOS*0]",8}, {"[MOS/0]",10}}) do
		mark.durationexpr = case[1]
		seq.start(action)
		step("ability", pc, case[2])
		flush()
		expectHeal()
	end
	assert(#warnings == before + 2 and warnings[#warnings] == "gurps_action_duration_invalid")
	mark.durationexpr = "[MOS]"
	seq.start(action)
	mark.durationexpr = "[MOS*2]"
	step("ability", pc, 8)
	flush()
	assert(warnings[#warnings] == "gurps_sequence_changed")
	idle()
	for _,case in ipairs({{"", "[MOS3]",3}, {"", "[MOS/2]",2}, {"endnext","[MOF]",0}, {"",nil,0}}) do
		mark.expiration, mark.durationexpr = case[1], case[2]
		seq.start(action)
		step("ability", pc, 8)
		flush()
		local data = EffectManager.decodeEffect(step("effect", pc).roll)
		assert(data.nDuration == case[3] and (data.sExpiration or "") == case[1])
		flush()
		expectHeal()
	end
	targets = saved
	print("PASS zero, negative, invalid and missing durations skip only one effect, fixed zero survives and edits cancel")
end

local function removeCT(target)
	local path = ActorManager.getCTNodeName(target)
	CombatManager.onDeleteCombatantEvent({path = path})
	records[path] = nil
	CombatManager.onPostDeleteCombatantEvent()
end

do
	local original, saved = spellAction.gurpsactions, targets
	local oldMessage, oldSend, oldDisplay, oldString = ChatManager.createBaseMessage, Comm.deliverChatMessage,
		ActorManager.resolveDisplayName, Interface.getString
	local messages, recipients = {}, {}
	ChatManager.createBaseMessage = function() return {} end
	Comm.deliverChatMessage = function(msg, recipient)
		assert(not msg.text:find("[Cap roll]", 1, true), msg.text)
		table.insert(messages, msg)
		recipients[msg] = recipient
	end
	ActorManager.resolveDisplayName = function(actor) return actor == pc and "Mage" or actor == b and "Scout" or "Guard" end
	Interface.getString = function(key) return contestStrings[key] or key end
	local contest = {path="id-1", type="contest", expression="Will"}
	local win = {path="id-2", type="effect", expression="Won; DX: [-MOV]; DR: [MOS]", durationexpr="[MOV^/2]", condition="success"}
	local loss = {path="id-3", type="effect", expression="Lost; DX: [-MOF]", condition="failure", seqtarget="self"}
	local tie = {path="id-4", type="effect", expression="Draw", condition="tie"}
	local always = {path="id-5", type="gain", expression="1 HP", seqtarget="self"}
	spellAction.gurpsactions = {win, loss, tie, always, contest}
	do
		local read, value = DB.getChildList, DB.getValue
		local lists, shared = 0, 0
		DB.getChildList = function(v, key)
			if v == spellAction and key == "gurpsactions" then lists = lists + 1 end
			return read(v, key)
		end
		DB.getValue = function(v, key, ...)
			if v == always and key == "name" then shared = shared + 1 end
			return value(v, key, ...)
		end
		targets = {a,b}
		seq.start(spellAction)
		DB.getChildList, DB.getValue = read, value
		-- One local read and one independent host validation for each opponent.
		assert(lists == 3 and shared == 2, ("contest read %d step lists and serialized Always %d times"):format(lists, shared))
		for _,opponent in ipairs({a,b}) do
			local roll = step("ability", pc, 10).roll
			assert(roll.sGurpsTargets == opponent.path)
		end
		for i = 1,2 do ActionContest.cancel(table.remove(thrown, 1).roll.sGurpsContest) end
		flush()
		idle()
		print("PASS contest setup reuses the ordered steps and snapshots each shared follow-up once per opponent")
	end
	local function open(total, player)
		targets = {a}
		if player then Session.IsHost, Session.UserName = false, "Pat" end
		seq.start(spellAction)
		local check = step("ability", pc, total)
		Session.IsHost, Session.UserName = true, "GM"
		flush()
		return check.roll
	end
	local function oppose(total)
		assert(#thrown == 1 and thrown[1].roll.sGurpsContest and not core.peekActorActionQueueData(pc))
		assert(not thrown[1].roll.sGurpsUse and not thrown[1].roll.tGurpsContext)
		local check = step("ability", a, total)
		flush()
		return check.roll
	end
	local function finish(outcome, name, duration, secret, recipient, more)
		local context = currentContext()
		assert(context.sOutcome == outcome)
		local effectRoll = step("effect", pc)
		local data = EffectManager.decodeEffect(effectRoll.roll)
		assert(data.sName == name and data.nDuration == duration, data.sName)
		assert(effectRoll.targets[1] == (outcome == "failure" and pc or recipient or a))
		-- "dice" means only the GM's dice are hidden, so the effect stays public.
		assert((effectRoll.roll.bSecret or false) == (secret == true), "wrong effect privacy")
		flush()
		assert(currentContext() == context)
		local gain = step("gain", pc)
		assert(gain.targets[1] == pc and (gain.roll.bSecret or false) == (secret ~= nil and secret ~= false), "wrong gain privacy")
		flush()
		if not more then idle() end
		return context
	end
	results.ability = abilityResult
	local opening = open(8, true) -- 13 vs 12, margins +5 and +2
	targets = {b}
	local opposed = oppose(10)
	assert(opposed.sKind == "ATTRIBUTE" and opposed.nTarget == 12 and #messages == 3)
	assert(messages[1].text == "[SPELL]\nRestore (13)\n[ Success! ] by 5" and messages[1].dice == opening.aDice, messages[1].text)
	assert(messages[2].text == "[ATTRIBUTE]\nWILL (12)\n[ Success! ] by 2" and messages[2].dice == opposed.aDice, messages[2].text)
	assert(messages[3].text == "[QUICK CONTEST]\nRestore vs WILL\n[ Success! ] by 3", messages[3].text)
	assert(messages[3].sender == "Mage ► Guard" and messages[3].font == "chat_record_share" and not messages[3].dice)
	assert(not messages[3].secret and recipients[messages[3]] == nil)
	assert(messages[1].icon == "action_roll" and messages[2].icon == "action_contest" and messages[3].icon == "action_notice")
	assert(finish("success", "Won; DX: -3; DR: 5", 2).nMOV == 3)
	seq.onStepResolved(a, nil, opposed)
	idle()
	assert(#messages == 3)
	print("PASS contest chat shows two ordinary checks and a separate bold summary without repeating the dice")
	for _,sharing in ipairs({"off","pconly","pc","on"}) do
		contestOptions.sharing = sharing
		open(8)
		oppose(10)
		local restricted = sharing == "off" or sharing == "pconly"
		local summary, opposing = messages[#messages], messages[#messages-1]
		assert(summary.secret == restricted and (recipients[summary] == "") == restricted, sharing)
		assert(not opposing.secret and recipients[opposing] == nil)
		assert(finish("success", "Won; DX: -3; DR: 5", 2).nMOV == 3)
	end
	print("PASS contest summaries follow CoreRPG result sharing while the rolls and follow-up steps stay the same")
	do
		activeUsers = {"Jo"}
		local function report(source, target, outcome, context, private)
			local sent, deliver = {}, Comm.deliverChatMessage
			Comm.deliverChatMessage = function(msg, to) table.insert(sent, {msg=msg, to=to}) end
			context = context or {tOpposing={}}
			context.sOutcome = outcome
			ActionContest.report(source, target, {sMode=context.sMode or "resist", sAction="Restore", sCheck=context.sCheck or "WILL",
				nTarget=11, tContext=context}, private)
			Comm.deliverChatMessage = deliver
			return sent
		end
		contestOptions.sharing = "pconly"
		for _,case in ipairs({
			{"success", "Restore vs Guard\n[ Success! ]", "WILL vs Guard\n[ Failure! ]"},
			{"tie", "Restore vs Guard\n[ Tie! ]", "WILL vs Guard\n[ Tie! ]"},
			{"failure", "Restore vs Guard\n[ Resisted! ]", "WILL vs Guard\n[ Resisted! ]"},
			{"failure", "Restore vs Guard\n[ Failure! ]", false, {}},
			{"failure", "Restore vs Guard\n[ Failure! ]", "WILL vs Guard\n[ Success! ]", {tOpposing={}, sMode="regular", nDifference=2}},
			{"success", "Restore vs Guard\n[ Success! ]", "11 or less vs Guard\n[ Failure! ]", {tOpposing={}, sMode="regular", sCheck="12"}},
		}) do
			for i,actors in ipairs({{pc,a},{a,pc}}) do
				local sent = report(actors[1], actors[2], case[1], case[4])
				local mode = case[4] and case[4].sMode and "[REGULAR CONTEST]" or "[RESISTANCE]"
				assert(sent[1].to == "" and sent[1].msg.secret and sent[1].msg.text:find("Restore vs ", 1, true))
				if case[i+1] then
					assert(#sent == 2 and sent[2].to == activeUsers and not sent[2].msg.secret)
					assert(sent[2].msg.sender == (i == 1 and "Mage ► Guard" or "Guard ► Mage") and sent[1].msg.sender == sent[2].msg.sender)
					assert(sent[2].msg.text == mode .. "\n" .. case[i+1], sent[2].msg.text)
					assert(sent[1].msg.icon == "action_notice" and sent[2].msg.icon == "action_notice")
				else
					assert(#sent == 1, "players heard about an enemy's failed attempt")
				end
			end
		end
		assert(#report(pc, a, "success", nil, true) == 1 and #report(a, b, "success") == 1, "a private or enemy contest reached players")
		local sent = report(pc, pc, "success")
		assert(#sent == 1 and not sent[1].to and not sent[1].msg.secret)
		for sharing,to in pairs({on=false, pc=false, off=""}) do
			contestOptions.sharing = sharing
			sent = report(pc, a, "success")
			assert(#sent == 1 and (sent[1].to or false) == to, sharing)
		end
		activeUsers = {}
		contestOptions.sharing = "on"
		print("PASS Friendly (Only) gives players a mixed contest from the friendly side, without the enemy's ability or a margin, and Off gives nothing")
	end
	open(8,true)
	withDisplayFailure(Comm,"deliverChatMessage",{"opposing roll","contest result"},function()
		oppose(10)
	end)
	assert(finish("success","Won; DX: -3; DR: 5",2).nMOV==3)
	print("PASS failed opposing roll and contest report still run the selected branch and finish the queue")
	open(14)
	oppose(16)
	assert(finish("success", "Won; DX: -3; DR: 0", 2).tOpening.nMOF == 1)
	open(11)
	oppose(10)
	assert(messages[#messages].text == "[QUICK CONTEST]\nRestore vs WILL\n[ Tie! ]")
	assert(finish("tie", "Draw", 0).nMOV == 0)
	open(11)
	oppose(9)
	finish("failure", "Lost; DX: 0", 0)
	assert(messages[#messages].text == "[QUICK CONTEST]\nRestore vs WILL\n[ Failure! ] by 1")
	results.ability = nil
	print("PASS host opposing rolls, player casts, independent MOV duration, captured recipients, Tie, Always and replay safety")

	do
		local function checkOpeners()
			assert(#thrown == 2 and thrown[1].actor == pc and thrown[2].actor == pc)
			local one, two = thrown[1].roll, thrown[2].roll
			assert(one.sGurpsUse and two.sGurpsUse and one.sGurpsUse ~= two.sGurpsUse)
			assert(one.sGurpsTargets == a.path and two.sGurpsTargets == b.path)
			assert(one.sGurpsOpponent == "Guard" and two.sGurpsOpponent == "Scout")
			assert(not one.sDesc:find("Guard", 1, true) and not two.sDesc:find("Scout", 1, true))
			assert(one.aDice ~= two.aDice)
		end
		targets = {a,pc,b,a}
		results.ability = abilityResult
		local beforePair = #messages
		Session.IsHost, Session.UserName = false, "Pat"
		pressRun(spellAction)
		checkOpeners()
		targets = {}
		local first = step("ability",pc,8).roll
		local second = step("ability",pc,15).roll
		Session.IsHost, Session.UserName = true, "GM"
		flush()
		thrown[1], thrown[2] = thrown[2], thrown[1]
		step("ability",b,10)
		step("ability",a,10)
		flush()
		assert(#messages == beforePair+6)
		assert(messages[beforePair+1].sender == "Mage vs Guard" and messages[beforePair+2].sender == "Mage vs Scout")
		assert(messages[beforePair+4].sender == "Mage ► Scout" and messages[beforePair+4].text:find("[ Failure! ] by",1,true))
		assert(messages[beforePair+6].sender == "Mage ► Guard" and messages[beforePair+6].text:find("[ Success! ] by 3",1,true))
		results.ability = nil
		local failed = finish("failure", "Lost; DX: -2", 0, nil, nil, true)
		local won = finish("success", "Won; DX: -3; DR: 5", 2)
		assert(failed.sUse == second.sGurpsUse and failed.sTargets == b.path)
		assert(won.sUse == first.sGurpsUse and won.sTargets == a.path and failed ~= won)
		print("PASS multi-target Run gives each distinct opponent its own player opener and branch despite retargeting and reversed replies")

		local steps, oldEffects = spellAction.gurpsactions, EffectQueryManagerGURPS4e.getEffectComps
		local reward = {path="id-3", type="effect", expression="Edge; DR: [MOV]", durationexpr="[MOS]", condition="success", seqtarget="self"}
		local follow = {path="id-4", type="roll", level=11, condition="success"}
		local damage = {path="id-6", type="damage", expression="1d burn", condition="success"}
		spellAction.gurpsactions = {contest,win,reward,follow,always,damage}
		EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, _, other)
			if actor == pc and tag == "SPELL" and other == a then return {{mod=1}} end
			return {}
		end
		local function sheetRoll()
			local roll = AbilityActionManager.getCheck(spell)
			roll.bGurpsSheetRoll = true
			return roll
		end
		targets = {a,b}
		ModifierStack.setFreeAdjustment(2)
		ActionsManagerGURPS4e.performAction(nil, pc, sheetRoll())
		checkOpeners()
		assert(step("ability",pc,9).roll.nMod == 3)
		assert(step("ability",pc,11).roll.nMod == 2)
		assert(ModifierStack.getSum() == 0)
		flush()
		step("ability",a,10)
		step("ability",b,11)
		flush()
		local function checkSuccess(opponent, mos, mov)
			local context = currentContext()
			assert(context.sTargets == opponent.path and context.nMOV == mov)
			local targetEffect = step("effect",pc)
			local data = EffectManager.decodeEffect(targetEffect.roll)
			assert(#targetEffect.targets == 1 and targetEffect.targets[1] == opponent)
			assert(data.sName == "Won; DX: -" .. mov .. "; DR: " .. mos and data.nDuration == math.ceil(mov/2))
			flush()
			local selfEffect = step("effect",pc)
			data = EffectManager.decodeEffect(selfEffect.roll)
			assert(selfEffect.targets[1] == pc and data.sName == "Edge; DR: " .. mov and data.nDuration == mos)
			flush()
			assert(step("ability",pc,17).roll.nTarget == 11)
			flush()
			assert(step("gain",pc).targets[1] == pc)
			flush()
			assert(currentContext() == context and step("damage",pc,4).targets[1] == opponent)
			flush()
		end
		checkSuccess(a,7,5)
		checkSuccess(b,4,1)
		idle()
		print("PASS multi-target sheet casts apply opponent-specific modifiers, amounts and durations and repeat Self effects, heals, Rolls and damage")
		do
			local level, message = pool.resource_level, EffectManager.message
			EffectManager.message = noop
			results.cost = ActionPool.onRoll
			spellAction.gurpsactions = {contest,
				{path="id-3", type="cost", expression='4 "Mana"', condition="success", seqtarget="self"},
				{path="id-4", type="effect", expression="Won", condition="success"},
				{path="id-5", type="cost", expression='1 "Mana"', condition="failure", seqtarget="self"}}
			local function castAtBoth(one, two)
				targets, pool.resource_level = {a,b}, 7
				ActionsManagerGURPS4e.performAction(nil, pc, sheetRoll())
				step("ability",pc,9)
				step("ability",pc,9)
				flush()
				step("ability",a,one)
				step("ability",b,two)
				flush()
			end
			castAtBoth(12, 12)
			step("cost",pc)
			assert(pool.resource_level == 3 and step("effect",pc).targets[1] == a)
			flush()
			step("cost",pc)
			assert(pool.resource_level == 3 and #thrown == 0, "an unpaid cost did not stop its own contest")
			flush()
			idle()
			castAtBoth(3, 12)
			step("cost",pc)
			assert(pool.resource_level == 6)
			step("cost",pc)
			assert(pool.resource_level == 2 and step("effect",pc).targets[1] == b)
			flush()
			idle()
			pool.resource_level, EffectManager.message, results.cost = level, message, nil
			print("PASS each opponent of a contest charges the caster once and an unpaid cost stops only that contest")
		end
		spellAction.gurpsactions, EffectQueryManagerGURPS4e.getEffectComps = steps, oldEffects

		contest.contestmode, contest.contestcapenabled, contest.contestcap = "resist", 1, 16
		spell.level, contest.contestmod, b.hidden = 22, 4, true
		seq.start(spellAction)
		assert(not step("ability",pc,10).roll.bSecret)
		assert(step("ability",pc,11).roll.bSecret)
		flush()
		assert(not step("ability",a,11).roll.bSecret)
		assert(step("ability",b,14).roll.bSecret)
		flush()
		assert(finish("success", "Won; DX: -1; DR: 6", 1, false, a, true).tOpening.nTarget == 16)
		local hidden = finish("success", "Won; DX: -3; DR: 7", 2, true, b)
		assert(hidden.tOpening.nTarget == 18 and hidden.tOpposing.nTarget == 18)
		contest.contestmode, contest.contestcapenabled, spell.level, contest.contestmod, b.hidden = "", 0, 13, 0, nil
		print("PASS multiple opponents retain their own modified scores and privacy, and each raises the contest cap separately")
		targets, a.hidden = {a}, true
		ActionsManagerGURPS4e.performAction(nil, pc, sheetRoll())
		assert(thrown[1].roll.bSecret and thrown[1].roll.sGurpsTargets == a.path)
		step("ability",pc,20)
		flush()
		thrown = {}
		targets, a.hidden = {a,b}, nil
		print("PASS a sheet contest against one hidden opponent keeps the opening roll with the GM")
		do
			local previous = results.ability
			results.ability = abilityResult
			for _,opponents in ipairs({{a}, {a,b}}) do
				for _,hide in ipairs({false, true}) do
					targets, a.hidden = opponents, nil
					ActionsManagerGURPS4e.performAction(nil, pc, sheetRoll())
					a.hidden = hide
					local before = #messages
					for i in ipairs(opponents) do
						step("ability",pc,10)
						local private = hide and i == 1
						local opener = messages[before+i]
						assert((opener.secret or false) == private and recipients[opener] == (private and "" or nil), "wrong audience for a contest opening")
						assert(#opponents == 1 or opener.sender == (i == 1 and "Mage vs Guard" or "Mage vs Scout"))
					end
					flush()
					for _ in ipairs(opponents) do ActionContest.cancel(table.remove(thrown, 1).roll.sGurpsContest) end
					flush()
					idle()
				end
			end
			results.ability, targets, a.hidden = previous, {a,b}, nil
			print("PASS hiding a contest opponent while the opening dice roll keeps that opening with the GM")
		end

		ActionsManager.actionDirect(pc, "ability", {sheetRoll()}, {{a},{b}})
		checkOpeners()
		step("ability",pc,8)
		step("ability",pc,10)
		flush()
		local abandoned = table.remove(thrown,1).roll
		ActionContest.cancel(abandoned.sGurpsContest)
		step("ability",b,11)
		flush()
		assert(finish("tie","Draw",0,nil,b).sTargets == b.path)
		abandoned.nTotal = 10
		seq.onStepResolved(a,nil,abandoned)
		idle()
		seq.start(spellAction)
		removeCT(a)
		node(a.path,a)
		step("ability",pc,8)
		step("ability",pc,10)
		flush()
		assert(#thrown == 1)
		step("ability",b,12)
		flush()
		finish("success","Won; DX: -1; DR: 3",1,nil,b)
		print("PASS explicit groups produce no duplicate openings and cancellation or replacement affects only one opponent")

		contest.contestmode = "regular"
		local edge = {path="id-2",type="effect",condition="success",expression="Edge; DR: [MOS]",durationexpr="[MOS*2]"}
		spellAction.gurpsactions = {contest,edge,loss,tie,always}
		seq.start(spellAction)
		step("ability",pc,8)
		step("ability",pc,15)
		flush()
		step("ability",a,10)
		step("ability",b,12)
		flush()
		local tied = finish("tie","Draw",0,nil,a,true)
		local single = finish("failure","Lost; DX: -2",0)
		assert(tied.sTargets == a.path and single.sTargets == b.path)
		print("PASS simultaneous Regular Contests run independent Tie and Failure branches and one Always step per opponent")
		spellAction.gurpsactions, contest.contestmode = steps, "resist"
		seq.start(spellAction)
		step("ability",pc,8)
		step("ability",pc,16)
		flush()
		assert(#thrown == 2 and thrown[1].actor == a and thrown[2].roll.sType == "effect")
		step("ability",a,10)
		flush()
		finish("failure","Lost; DX: -3",0,nil,nil,true)
		finish("success","Won; DX: -3; DR: 5",2)
		print("PASS a failed resistance opener skips only its own opposing throw and runs its own Self steps")

		EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, _, other)
			if actor == pc and tag == "SPELL" and other == a then return {{bDisabled=true}} end
			return {}
		end
		seq.start(spellAction)
		assert(#thrown == 1 and step("ability",pc,10).roll.sGurpsTargets == b.path)
		flush()
		step("ability",b,12)
		flush()
		finish("success","Won; DX: -1; DR: 3",1,nil,b)
		EffectQueryManagerGURPS4e.getEffectComps = oldEffects
		local previous = a["attributes.will"]
		a["attributes.will"] = nil
		seq.start(spellAction)
		step("ability",pc,9)
		step("ability",pc,10)
		flush()
		assert(#thrown == 1 and warnings[#warnings] == string.format(contestStrings.gurps_action_contest_missing, "Guard"))
		step("ability",b,12)
		flush()
		finish("success","Won; DX: -1; DR: 3",1,nil,b)
		a["attributes.will"] = previous
		print("PASS disabled opening checks and missing opposing scores leave other opponents playable")

		do
			local notices, notice = 0, DisabledRollManager.outputNotice
			DisabledRollManager.outputNotice = function() notices = notices + 1 end
			EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, _, other)
				return actor == pc and tag == "SPELL" and other == a and {{bDisabled=true}} or {}
			end
			ModifierStack.setFreeAdjustment(2)
			targets = {a}
			for _,way in ipairs({
				{"Run", function() seq.start(spellAction) end},
				{"a click", function() ActionsManagerGURPS4e.performAction(nil, pc, sheetRoll()) end},
				{"a drop", function() ActionsManager.actionDirect(pc, "ability", {sheetRoll()}, {{a}}) end},
			}) do
				notices = 0
				way[2]()
				assert(#thrown == 0 and notices == 1 and ModifierStack.getSum() == 2, "a disabled opening check was rolled by " .. way[1])
				flush()
				idle()
			end
			DisabledRollManager.outputNotice, EffectQueryManagerGURPS4e.getEffectComps = notice, oldEffects
			targets = {b}
			ActionsManagerGURPS4e.performAction(nil, pc, sheetRoll())
			assert(ModifierStack.getSum() == 0 and #thrown == 1 and thrown[1].roll.nMod == 2 and not thrown[1].roll.sGurpsOpponent)
			step("ability",pc,10)
			flush()
			step("ability",b,12)
			flush()
			finish("success","Won; DX: -3; DR: 5",2,nil,b)
			-- Without an opponent, the entry still makes the ordinary check
			for _,selected in ipairs({{}, {pc}}) do
				targets = selected
				local count = #warnings
				ActionsManagerGURPS4e.performAction(nil, pc, sheetRoll())
				assert(#warnings == count + 1 and warnings[#warnings] == "gurps_sequence_contest_target")
				assert(not step("ability",pc,10).roll.sGurpsUse)
				flush()
				idle()
			end
			targets = {a,b}
			print("PASS a disabled opening check against the only opponent throws no dice, however the contest is started")
		end

		local oldControl, oldOption, oldAdd = Input.isControlPressed, OptionsManager.isOption, Comm.addChatMessage
		local oldIdentity, oldName = ChatIdentityManager, ActorManager.getDisplayName
		Input.isControlPressed, Comm.addChatMessage = yes, noop
		OptionsManager.isOption = function(k, v) return k == "TBOX" and v == "on" end
		ChatIdentityManager = {getActorAsset = noop, getDiceTowerAsset = function() return {icon="dicetower"} end}
		ActorManager.getDisplayName = ActorManager.resolveDisplayName
		for _,fromSheet in ipairs({false,true}) do
			local beforeTower = #messages
			results.ability = abilityResult
			Session.IsHost, Session.UserName = false, "Pat"
			if fromSheet then
				ActionsManagerGURPS4e.performAction(nil, pc, sheetRoll())
			else
				seq.start(spellAction)
			end
			Session.IsHost, Session.UserName = true, "GM"
			assert(#outgoing == 4 and #thrown == 0)
			deliver()
			deliver()
			for i=1,2 do DiceTowerManager.handleDiceTower(table.remove(outgoing,1).msg) end
			checkOpeners()
			assert(step("ability",pc,8).roll.bTower and step("ability",pc,10).roll.bTower)
			flush()
			assert(step("ability",a,10).roll.bSecret and step("ability",b,12).roll.bSecret)
			flush()
			assert(#messages == beforeTower+6)
			for i=beforeTower+1,#messages do assert(messages[i].secret) end
			results.ability = nil
			finish("success","Won; DX: -3; DR: 5",2,true,a,true)
			finish("success","Won; DX: -1; DR: 3",1,true,b)
		end
		Input.isControlPressed, OptionsManager.isOption, Comm.addChatMessage = oldControl, oldOption, oldAdd
		ChatIdentityManager, ActorManager.getDisplayName = oldIdentity, oldName
		print("PASS multi-opponent Run and sheet dice tower sends separate private openings, opposing checks and follow-ups")

		local oldAdd, oldCT, oldFaction = EffectManager.addEffectByTable, ActorManager.hasCT, ActorManager.isFaction
		local applied = {}
		ActorManager.hasCT, ActorManager.isFaction = yes, yes
		EffectManager.addEffectByTable = function(bearer, data)
			table.insert(applied, {bearer=bearer, name=data.sName, duration=data.nDuration, filter=data.sTargets})
		end
		results.effect = ActionEffect.onEffect
		local standalone = node(pc.path .. ".combat.actionlist.id-multiple", {name="Mark", parent=pc, gurpsactions={
			{path="id-1",type="roll",level=13},
			{path="id-2",type="contest",expression="Will"},
			{path="id-3",type="effect",expression="Mark; ATK: [MOV] [SELF TO TARGETS]",durationexpr="[MOV*2]"},
		}})
		pressRun(standalone)
		checkOpeners()
		step("ability",pc,8)
		step("ability",pc,10)
		flush()
		step("ability",a,10)
		step("ability",b,12)
		flush()
		for i=1,2 do
			step("effect",pc)
			flush()
		end
		idle()
		assert(#applied == 2 and applied[1].bearer == pc and applied[2].bearer == pc)
		assert(applied[1].name:find("ATK: 3",1,true) and applied[1].filter == a.path and applied[1].duration == 6)
		assert(applied[2].name:find("ATK: 1",1,true) and applied[2].filter == b.path and applied[2].duration == 2)
		EffectManager.addEffectByTable, ActorManager.hasCT, ActorManager.isFaction = oldAdd, oldCT, oldFaction
		results.effect = nil
		print("PASS standalone contests apply distinct native Self to Targets filters and durations per opponent")
	end

	contest.contestmode, contest.contestcapenabled, contest.contestcap, contest.contestmod, spell.level = "", 1, 16, 3, 20
	open(8)
	oppose(7)
	assert(finish("tie", "Draw", 0).tMargins.nMOS == 8)
	contest.contestcap = 14
	open(8)
	oppose(11)
	assert(finish("success", "Won; DX: -3; DR: 7", 2).nMOV == 3)
	open(10)
	contest.contestcap = 15
	oppose(9)
	assert(warnings[#warnings] == "gurps_sequence_changed")
	idle()
	open(10)
	contest.contestcapenabled = 0
	oppose(9)
	assert(warnings[#warnings] == "gurps_sequence_changed")
	idle()
	open(10)
	oppose(9)
	assert(not finish("success", "Won; DX: -4; DR: 10", 2).nUncapped)
	contest.contestmod, spell.level = 0, 13
	print("PASS Quick Contest cap keeps Tie, adjusts MOS and MOV effects and duration, and rejects mid-roll edits")

	contest.contestmode = "resist"
	results.ability = abilityResult
	local beforeResistance = #messages
	open(14)
	assert(not finish("failure", "Lost; DX: -1", 0).tOpposing)
	assert(#messages == beforeResistance+2 and messages[#messages].text == "[RESISTANCE]\nRestore vs WILL\n[ Failure! ] No resistance roll needed")
	assert(not messages[#messages].dice)
	open(11)
	oppose(10)
	finish("failure", "Lost; DX: 0", 0)
	assert(messages[#messages].text == "[RESISTANCE]\nRestore vs WILL\n[ Resisted! ] Tied")
	contest.contestcapenabled, contest.contestcap, contest.contestmod, spell.level = 1, 12, -2, 21
	open(14, true)
	local failedCap = finish("failure", "Lost; DX: -2", 0)
	assert(failedCap.tOpening.nTarget == 12 and not failedCap.tOpposing)
	assert(messages[#messages-1].text:find("Restore (21)\n[ Success! ] by 7\n" .. string.format(contestStrings.gurps_action_contest_cap_note, 12), 1, true))
	assert(messages[#messages].text == "[RESISTANCE]\nRestore vs WILL\n[ Failure! ] No resistance roll needed\n"
		.. string.format(contestStrings.gurps_action_contest_capped, 21, 12))
	open(14)
	finish("failure", "Lost; DX: -2", 0)
	assert(messages[#messages-1].text:find("Restore (21) -> (12)\n[ Failure! ] by 2",1,true))
	assert(messages[#messages].text == "[RESISTANCE]\nRestore vs WILL\n[ Failure! ] No resistance roll needed")
	print("PASS a capped Resistance failure skips the opposing roll, and the summary gives the final score when a player rolled")
	do
		local oldEffects, spent = EffectQueryManagerGURPS4e.getEffectComps, 0
		EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, descriptors, other, options)
			if actor ~= a or other ~= pc or tag ~= "WILL" or not StringManager.contains(descriptors, "resistance") then return {} end
			if not (options and options.bIgnoreExpire) then spent = spent + 1 end
			return {{mod=2}}
		end
		contest.contestmod = 1
		open(16)
		local failed = finish("failure", "Lost; DX: -1", 0)
		assert(failed.tOpening.nTarget == 15 and not failed.tOpposing and spent == 0)
		open(14)
		assert(messages[#messages].text:find("Restore (21) -> (15)\n[ Success! ] by 1", 1, true))
		oppose(15)
		assert(finish("success", "Won; DX: -1; DR: 1", 1).tOpening.nTarget == 15 and spent == 1)
		EffectQueryManagerGURPS4e.getEffectComps = oldEffects
		print("PASS an opponent's modifier and effects raise the contest cap without spending the effect early")
	end
	spell.level, contest.contestmod = 11, 0
	ModifierStack.setFreeAdjustment(4)
	open(11)
	oppose(12)
	assert(messages[#messages-2].text:find("Restore (11+4)=(15) -> (12)", 1, true))
	assert(finish("success", "Won; DX: -1; DR: 1", 1).nUncapped == 15)
	assert(ModifierStack.getSum() == 0)
	spell.level, contest.contestmod = 21, 5
	print("PASS the opening cap applies after the actor's modifier stack and does not change the opposing check")
	contest.contestcap = 10
	a.hidden = true
	open(10, true)
	assert(thrown[1].roll.bSecret)
	assert(oppose(12).nMod == 5)
	local capped = finish("success", "Won; DX: -2; DR: 7", 1, true)
	assert(capped.tOpening.nTarget == 17 and capped.nUncapped == 21)
	assert(messages[#messages].secret and messages[#messages].text == "[RESISTANCE]\nRestore vs WILL\n[ Success! ] by 2\n"
		.. string.format(contestStrings.gurps_action_contest_capped, 21, 17))
	assert(messages[#messages-1].secret and messages[#messages-2].secret)
	assert(recipients[messages[#messages]] == "")
	print("PASS private contest summaries go only to the GM and public ones go to everyone")
	assert(messages[#messages-1].text:find("WILL (12+5)=(17)",1,true))
	results.ability = nil
	a.hidden, contest.contestcapenabled, contest.contestmod, spell.level = nil, 0, 0, 13
	print("PASS resistance ties resist and the private response retains the target's modifier")

	do
		local steps = spellAction.gurpsactions
		local reward = {path="id-3", type="effect", expression="Edge; DR: [MOS*2]", durationexpr="[MOS^/2]", condition="success"}
		local setback = {path="id-4", type="effect", expression="Fatigue; DX: [-MOF]", durationexpr="[MOF*2]", condition="failure", seqtarget="self"}
		local movAmount = {path="id-2a", type="effect", expression="Invalid; DR: [MOV]", condition="success"}
		local movDuration = {path="id-2b", type="effect", expression="Invalid", durationexpr="[MOV]", condition="success"}
		local draw = {path="id-4a", type="effect", expression="Draw; DR: [MOS]; DX: [-MOF]", durationexpr="[MOS]", condition="tie"}
		contest.contestmode = "regular"
		spellAction.gurpsactions = {contest, movAmount, movDuration, reward, setback, always, draw}
		local before, warned = #messages, #warnings
		results.ability = abilityResult
		open(4, true)
		targets = {b}
		local first = oppose(12)
		assert(messages[#messages].text == "[REGULAR CONTEST]\nRestore vs WILL\n[ Tie! ]")
		seq.onStepResolved(a, nil, first)
		assert(finish("tie", "Draw; DR: 9; DX: 0", 9).tMargins.nMOV == nil)
		assert(#messages == before+3)
		draw.durationexpr = "[MOF*2]"
		open(14)
		oppose(18)
		assert(messages[#messages].text == "[REGULAR CONTEST]\nRestore vs WILL\n[ Tie! ]")
		assert(finish("tie", "Draw; DR: 0; DX: -1", 2).tMargins.nMOF == 1)
		assert(#warnings == warned and #messages == before+6)
		assert(messages[before+4].text == "[SPELL]\nRestore (13)\n[ Failure! ] by 1")
		assert(messages[before+5].text == "[ATTRIBUTE]\nWILL (12)\n[ Critical Failure! ] by 6")
		print("PASS two successes or two failures run Tie and Always once with actor margins, no replay and no automatic reroll")
		open(10)
		oppose(14)
		assert(#warnings == warned+2 and warnings[warned+1] == "gurps_action_victory_missing"
			and warnings[warned+2] == "gurps_action_victory_missing")
		local resolved = finish("success", "Edge; DR: 6", 2)
		assert(resolved.tOpening.nTotal == 10 and resolved.tActing.nTotal == 10)
		assert(resolved.tMargins.nMOS == 3 and resolved.tMargins.nMOV == nil and resolved.nMOV == nil)
		assert(#messages == before+9 and messages[#messages].text == "[REGULAR CONTEST]\nRestore vs WILL\n[ Success! ]")
		results.ability = nil
		print("PASS Regular Contest skips MOV amounts and durations and runs the success branch once")
		open(15)
		oppose(9)
		assert(messages[#messages].text == "[REGULAR CONTEST]\nRestore vs WILL\n[ Failure! ]")
		assert(finish("failure", "Fatigue; DX: -2", 4).tMargins.nMOF == 2)
		print("PASS Regular Contest rolls after a failed opener and uses only decisive MOF for the failure effect and duration")

		local prevEffects, spent = EffectQueryManagerGURPS4e.getEffectComps, 0
		EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, _, other, options)
			if (actor == pc and other == a and tag == "SPELL") or (actor == a and other == pc and tag == "WILL") then
				if not (options and options.bIgnoreExpire) then spent = spent+1 end
				return {{mod=2}}
			end
			return {}
		end
		spell.level, contest.contestmod = 17, 2
		open(11)
		ModifierStack.setFreeAdjustment(4)
		a.hidden = true
		assert(oppose(11).nTarget == 10)
		assert(messages[#messages].secret and messages[#messages].text:find("19 vs 16 to 13 vs 10",1,true))
		assert(messages[#messages-1].secret)
		a.hidden = nil
		finish("success", "Edge; DR: 4", 1, true)
		assert(spent == 2 and ModifierStack.getSum() == 4)
		EffectQueryManagerGURPS4e.getEffectComps, spell.level, contest.contestmod = prevEffects, 13, 0
		ModifierStack.reset()
		print("PASS Regular Contest normalizes modified scores once, keeps hidden results private and preserves the modifier stack")

		spell.level, contest.contestmod, contest.contestcapenabled, contest.contestcap = 20, 3, 1, 15
		open(11)
		assert(oppose(9).nTarget == 10)
		local report = messages[#messages].text
		assert(report:find("15 vs 15 to 10 vs 10",1,true))
		local adjusted = finish("failure", "Fatigue; DX: -1", 2)
		assert(adjusted.tMargins.nMOV == nil and adjusted.nUncapped == 20)
		spell.level, contest.contestmod, contest.contestcapenabled = 13, 0, 0
		print("PASS Regular Contest caps once and uses the adjusted score for effects and duration")

		open(8)
		contest.contestmode = ""
		oppose(8)
		assert(warnings[#warnings] == "gurps_sequence_changed")
		idle()
		contest.contestmode = "regular"
		open(8)
		local late = table.remove(thrown,1).roll
		removeCT(a)
		node(a.path, a)
		late.nTotal = 10
		seq.onStepResolved(a, nil, late)
		idle()
		spellAction.gurpsactions = steps
		print("PASS changed mode and replacement opponent invalidate an outstanding Regular Contest response")
	end
	contest.contestmode = ""
	for _,selection in ipairs({{}, {pc}, {pc,pc}}) do
		targets = selection
		seq.start(spellAction)
		assert(warnings[#warnings] == "gurps_sequence_contest_target")
		idle()
	end
	targets = {a}
	contest.expression = "Unknown skill"
	open(10)
	assert(warnings[#warnings] == string.format(contestStrings.gurps_action_contest_missing, "Guard"))
	idle()
	contest.expression = "12"
	open(10)
	win.durationexpr = "[MOV]"
	oppose(12)
	assert(warnings[#warnings] == "gurps_sequence_changed")
	idle()
	open(10)
	contest.contestmod = 1
	oppose(12)
	assert(warnings[#warnings] == "gurps_sequence_changed")
	idle()
	contest.contestmod = 0
	open(10)
	local stale = table.remove(thrown, 1)
	removeCT(a)
	node(a.path, a)
	stale.roll.nTotal = 11
	seq.onStepResolved(a, nil, stale.roll)
	idle()
	do
		local oldEffects, oldSpend, spent = EffectQueryManagerGURPS4e.getEffectComps, EffectQueryManagerGURPS4e.spendUses, 0
		local ward = node(a.path .. ".effects.id-contest", {label="Ward", isactive=1})
		EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, descriptors, other, options)
			if actor == a and options and options.tUses and not options.bIgnoreExpire then
				options.tUses[ward] = {tParts={[1]=true}, tActors={[a.path]=true}}
			end
			return oldEffects(actor, tag, descriptors, other, options)
		end
		EffectQueryManagerGURPS4e.spendUses = function(uses) if uses[ward] then spent = spent+1 end end
		open(10)
		local cancelled = table.remove(thrown, 1).roll
		assert(cancelled.sGurpsEffectUse and spent==0)
		ActionContest.cancel(cancelled.sGurpsContest)
		cancelled.nTotal = 12
		seq.onStepResolved(a, nil, cancelled)
		ActionsManagerGURPS4e.commitRollUses(cancelled)
		assert(spent==0, "cancelled contest spent a limited effect")
		idle()
		open(10)
		oppose(12)
		assert(spent==1, "accepted opposing dice did not spend the effect once")
		finish("success", "Won; DX: -3; DR: 3", 3)
		EffectQueryManagerGURPS4e.getEffectComps, EffectQueryManagerGURPS4e.spendUses = oldEffects, oldSpend
	end
	print("PASS contests reject wrong target counts, missing checks, branch and contest edits, deleted combatants and cancelled dice")
	contest.expression, win.durationexpr = "mind shield", "[MOV^/2]"
	local skill = node(a.path .. ".abilities.skilllist.id-resist", {name="Mind Shield", level=14})
	a["abilities.skilllist"] = {skill}
	open(10)
	assert(oppose(13).sAbilityNode == skill.path)
	finish("success", "Won; DX: -2; DR: 3", 1)
	do
		local oldSpells, oldSkills = a["abilities.spelllist"], b["abilities.skilllist"]
		a["abilities.spelllist"] = {{name="Mind Shield", path="id-spell"}}
		assert(not AbilityActionManager.getOpposingCheck(a, contest))
		contest.contestkind = "skill"
		local second = node(b.path .. ".abilities.skilllist.id-other", {name="MIND SHIELD", level=10})
		b["abilities.skilllist"] = {second}
		local check = AbilityActionManager.getOpposingCheck(b, contest)
		assert(check.sAbilityNode == second.path and ActionsManagerGURPS4e.getRollTargetNumber(check) == 10)
		local oldMode = contest.contestmode
		for _,mode in ipairs({"resist", "regular", ""}) do
			contest.contestmode = mode
			assert(AbilityActionManager.getOpposingCheck(b, contest).bResistance == (mode == "resist"), mode)
		end
		contest.contestmode = oldMode
		open(10)
		assert(oppose(13).sAbilityNode == skill.path)
		finish("success", "Won; DX: -2; DR: 3", 1)
		a["abilities.spelllist"], b["abilities.skilllist"], records[second.path] = oldSpells, oldSkills, nil
		open(10)
		contest.contestkind = "custom"
		oppose(13)
		assert(warnings[#warnings] == "gurps_sequence_changed")
		idle()
		contest.contestkind, contest.expression, skill.name = "skill", "Will", "Will"
		assert(AbilityActionManager.getOpposingCheck(a, contest).sAbilityNode == skill.path)
		contest.contestkind = "attribute"
		assert(AbilityActionManager.getOpposingCheck(a, contest).sKind == "ATTRIBUTE")
		contest.contestkind, contest.expression, skill.name = "skill", "mind shield", "Mind Shield"
		print("PASS Contest skill selection distinguishes spells and attributes, resolves each target and rejects mid-roll type edits")
	end
	open(10)
	table.insert(a["abilities.skilllist"], {name="Mind Shield", path="id-duplicate"})
	oppose(13)
	assert(warnings[#warnings] == "gurps_sequence_changed")
	idle()
	open(10)
	assert(warnings[#warnings] == string.format(contestStrings.gurps_action_contest_missing, "Guard"))
	idle()
	local oldPC = ActorManager.isPC
	ActorManager.isPC = function(actor) return actor == pc end
	local ability = node(a.path .. ".abilities.abilitieslist.id-resist", {name="Mind Shield", level=12})
	a["abilities.abilitieslist"] = {ability}
	assert(AbilityActionManager.getOpposingCheck(a, contest).sAbilityNode == ability.path)
	contest.contestkind = nil
	open(10)
	assert(oppose(13).sAbilityNode == ability.path)
	finish("success", "Won; DX: -4; DR: 3", 2)
	ActorManager.isPC = oldPC
	a["abilities.skilllist"], a["abilities.abilitieslist"] = nil, nil
	records[skill.path], records[ability.path] = nil, nil
	print("PASS opposing checks resolve PC and NPC abilities and stop on ambiguous or changed references")

	contest.expression = "Will"
	open(8)
	local delayed = table.remove(thrown, 1)
	targets = {b}
	seq.start(spellAction)
	step("ability", pc, 10)
	flush()
	step("ability", b, 12)
	flush()
	finish("success", "Won; DX: -1; DR: 3", 1, nil, b)
	table.insert(thrown, delayed)
	oppose(10)
	finish("success", "Won; DX: -3; DR: 5", 2)
	print("PASS overlapping contests resolved in reverse order retain separate opponents, victory margins and durations")
	local oldEffects = EffectQueryManagerGURPS4e.getEffectComps
	EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, _, other)
		if actor == pc and other == a and tag == "SPELL" then return {{mod=1}} end
		if actor == a and other == pc and tag == "WILL" then return {{mod=2}} end
		return {}
	end
	local before = #messages
	results.ability = abilityResult
	targets = {a}
	seq.start(spellAction)
	ModifierStack.setFreeAdjustment(4)
	local _, attack = ActionsManagerGURPS4e.getCheckValues(step("ability", pc, 10).roll)
	assert(attack == 14)
	flush()
	assert(messages[before + 1].text:find("Restore (13+1)=(14)", 1, true))
	local _, defense = ActionsManagerGURPS4e.getCheckValues(oppose(13))
	assert(defense == 14)
	assert(messages[before + 2].text:find("WILL (12+2)=(14)", 1, true))
	assert(#messages == before + 3 and messages[#messages].text == "[QUICK CONTEST]\nRestore vs WILL\n[ Success! ] by 3")
	assert(ModifierStack.getSum() == 4)
	ModifierStack.reset()
	finish("success", "Won; DX: -3; DR: 4", 2)
	results.ability, EffectQueryManagerGURPS4e.getEffectComps = nil, oldEffects
	print("PASS effects on each participant use their opponent, the response preserves the GM stack and chat shows one decision")

	local action = node(pc.path .. ".combat.actionlist.id-contest", {name="Contest only", parent=pc,
		gurpsactions={{path="id-1", type="roll", level=13}, {path="id-2", type="contest", expression="Will"}}})
	assert(seq.hasSequence(action))
	pressRun(action)
	step("ability", pc, 10)
	flush()
	oppose(8)
	assert(messages[#messages].text == "[QUICK CONTEST]\nContest only vs WILL\n[ Failure! ] by 1",messages[#messages].text)
	idle()
	action.gurpsactions[1].expression = "Fast Talk"
	results.ability = abilityResult
	pressRun(action)
	step("ability", pc, 8)
	flush()
	oppose(10)
	assert(messages[#messages-2].text == "[SKILL]\nFast Talk (13)\n[ Success! ] by 5")
	assert(messages[#messages].text == "[QUICK CONTEST]\nFast Talk vs WILL\n[ Success! ] by 3")
	idle()
	action.gurpsactions[2].contestmode = "resist"
	pressRun(action)
	step("ability", pc, 10)
	flush()
	oppose(8)
	assert(messages[#messages].text == "[RESISTANCE]\nFast Talk vs WILL\n[ Resisted! ] by 1")
	assert(messages[#messages].font == "chat_record_share" and not messages[#messages].dice)
	print("PASS the three-line resistance summary shows the defender's winning margin")
	results.ability = nil
	idle()
	print("PASS bold summary identifies the opening skill independently of the standalone action name")
	print("PASS standalone Roll and Contest finish without follow-up steps")
	do
		local opener = {path="id-1", type="roll", expression="Fast Talk", level=28, rollcapenabled=1, rollcap=10}
		local follow = {path="id-2", type="roll", expression="Second check", level=15, rollcapenabled=1, rollcap=11}
		local failed = {path="id-3", type="effect", expression="Dazed; DX: [-MOF]", durationexpr="[MOF*2]", condition="failure"}
		local won = {path="id-4", type="effect", expression="Ward; DR: [MOS]", durationexpr="[MOS]", condition="success"}
		local solo = node(pc.path .. ".combat.actionlist.id-cap", {name="Solo", parent=pc, gurpsactions={opener, follow, failed, won}})
		results.ability = abilityResult
		local beforeSolo = #messages
		Session.IsHost, Session.UserName = false, "Pat"
		pressRun(solo)
		local roll = step("ability", pc, 12).roll
		assert(not roll.bGurpsContestOpening)
		Session.IsHost, Session.UserName = true, "GM"
		flush()
		assert(#messages == beforeSolo+1)
		assert(messages[#messages].text == "[SKILL]\nFast Talk (10)\n[ Failure! ] by 2", messages[#messages].text)
		local ctx = currentContext()
		assert(ctx.sOutcome == "failure" and ctx.tOpening.nTarget == 10 and ctx.nUncapped == 28)
		step("ability", pc, 8)
		assert(messages[#messages].text == "[SKILL]\nSecond check (11)\n[ Success! ] by 3")
		flush()
		assert(currentContext() == ctx and ctx.tOpening.nMOF == 2)
		local applied = EffectManager.decodeEffect(step("effect", pc).roll)
		assert(applied.sName == "Dazed; DX: -2" and applied.nDuration == 4)
		flush()
		idle()
		print("PASS unopposed player Roll cap controls chat, Failure, MOF and duration while a follow-up has its own cap")

		opener.level, opener.rollmod, follow.rollcapenabled = 9, 1, 0
		ModifierStack.setFreeAdjustment(3)
		pressRun(solo)
		step("ability", pc, 7)
		flush()
		assert(messages[#messages].text:find("(10)\n[ Success! ] by 3",1,true))
		assert(currentContext().tOpening.nMOS == 3)
		assert(not step("ability", pc, 16).roll.nGurpsRollCap)
		assert(not messages[#messages].text:find("[Cap roll]",1,true))
		flush()
		applied = EffectManager.decodeEffect(step("effect", pc).roll)
		assert(applied.sName == "Ward; DR: 3" and applied.nDuration == 3)
		flush()
		idle()
		print("PASS a standalone cap applies after step and stack modifiers and controls Success effects without leaking")

		for _,part in ipairs({opener,follow}) do
			part.rollcapenabled = 1
			local warned = #warnings
			pressRun(solo)
			part.rollcap = part.rollcap + 1
			step("ability", pc, 8)
			flush()
			assert(#warnings == warned+1 and warnings[#warnings] == "gurps_sequence_changed")
			assert(not messages[#messages].text:find("[Cap roll]",1,true))
			idle()
		end
		print("PASS pending Roll cap edits cancel stale sequences, and a cap at or above the score adds no chat line")

		local check = {path="id-2", type="contest", expression="Will", contestcapenabled=1}
		solo.gurpsactions = {opener,check}
		opener.level, opener.rollmod = 28, 0
		for _,caps in ipairs({{10,16}, {16,10}, {10,0}}) do
			opener.rollcap, check.contestcap = unpack(caps)
			check.contestcapenabled = check.contestcap > 0 and 1 or 0
			pressRun(solo)
			step("ability",pc,12)
			flush()
			assert(not messages[#messages].text:find("[Cap roll]",1,true))
			assert(oppose(5).nTarget == 12)
			local margin = opener.rollcap == 16 and 7 or 9
			assert(messages[#messages].text == "[QUICK CONTEST]\nFast Talk vs WILL\n[ Failure! ] by " .. margin,messages[#messages].text)
			idle()
		end
		results.ability = nil
		print("PASS capped Rolls and Contests omit the cap notice, use the lower limit and leave the opponent uncapped")
	end
	local sheet = AbilityActionManager.getCheck(spell)
	sheet.bGurpsSheetRoll = true
	targets = {b}
	ActionsManager.actionDirect(pc, "ability", {sheet}, {{a}})
	assert(step("ability", pc, 8).roll.sGurpsTargets == a.path)
	flush()
	oppose(10)
	finish("success", "Won; DX: -3; DR: 5", 2)
	do
		local drag, recordType = newDragData(), ActorManager.getRecordType
		ActorManager.getRecordType = function() return "charsheet" end
		targets = {a, b}
		run_button.window = {getDatabaseNode = function() return spellAction end}
		assert(run_button.onDragStart(run_button, 0, 0, drag))
		idle()
		ActionsManager.actionDrop(drag, a)
		assert(#thrown == 1, "a dropped contest rolled against the selected targets")
		assert(step("ability", pc, 8).roll.sGurpsTargets == a.path)
		flush()
		oppose(10)
		finish("success", "Won; DX: -3; DR: 5", 2)
		targets, ActorManager.getRecordType = {b}, recordType
	end
	do
		local steps, tracker = spellAction.gurpsactions, pc.ct
		pc.ct = ""
		spellAction.gurpsactions = {contest,
			{path="id-2", type="cost", expression="5 fp", condition="success", seqtarget="self"},
			{path="id-3", type="effect", expression="Hexed", condition="success"}}
		for _,host in ipairs({true, false}) do
			Session.IsHost, Session.UserName = host, host and "GM" or "Pat"
			local count = #warnings
			seq.start(spellAction, a)
			Session.IsHost, Session.UserName = true, "GM"
			flush()
			assert(#thrown == 0, "a contest started although its Self Cost cannot reach the actor")
			assert(#warnings == count + 1 and warnings[#warnings] == "gurps_sequence_caster")
			idle()
		end
		local dropped = AbilityActionManager.getCheck(spell)
		dropped.bGurpsSheetRoll = true
		ActionsManager.actionDirect(pc, "ability", {dropped}, {{a}})
		assert(warnings[#warnings] == "gurps_sequence_caster" and not step("ability", pc, 8).roll.sGurpsUse)
		flush()
		idle()
		contestOptions.scope = "off"
		seq.start(spellAction, a)
		step("ability", pc, 8)
		flush()
		idle()
		contestOptions.scope = "all"
		spellAction.gurpsactions[2].condition = "manual"
		seq.start(spellAction, a)
		step("ability", pc, 8)
		flush()
		oppose(10)
		assert(step("effect", pc).targets[1] == a)
		flush()
		idle()
		spellAction.gurpsactions, pc.ct = steps, tracker
		print("PASS a contest with Self steps needs its actor in the tracker only while it is resolved automatically")
	end
	EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag)
		if actor == a and tag == "WILL" then return {{bDisabled=true}} end
		return {}
	end
	local oldAdd = Comm.addChatMessage
	Comm.addChatMessage = function(msg) table.insert(messages, msg) end
	for _,hidden in ipairs({false, true}) do
		OptionsManager.isOption = function(k, v) return hidden and k == "REVL" and v == "off" end
		open(8)
		assert(messages[#messages].text:find("roll_message_disabled", 1, true))
		assert((messages[#messages].secret or false) == hidden, "disabled GM response ignored GM dice visibility")
		idle()
	end
	OptionsManager.isOption, Comm.addChatMessage = no, oldAdd
	EffectQueryManagerGURPS4e.getEffectComps = oldEffects
	print("PASS original sheet drops capture the opponent and disabled opposing checks stop the sequence")
	do
		local oldPC, oldType, oldFocus = ActorManager.isPC, ActorManager.isRecordType, WindowManagerGURPS4e.showPendingAction
		local oldCreate, oldChild, oldDelete, oldList = DB.createNode, DB.createChild, DB.deleteNode, DB.getChildList
		local queue, shown = {}, nil
		DB.createNode = function(path)
			assertPromptPath(path)
			assert(path == "gurps_pendingcontestrolls." .. a.path)
			return {path=path}
		end
		DB.createChild = function(list,id)
			local path = DB.getPath(list,id)
			assertPromptPath(path)
			queue[path] = {path=path}
			return queue[path]
		end
		local function click(button,row)
			assert(row,"contest row missing")
			button.window = {getDatabaseNode=function() return row end}
			button.onButtonPress()
		end
		DB.deleteNode = function(n)
			local path = DB.getPath(n)
			assert(queue[path])
			queue[path] = nil
		end
		DB.getChildList = function(v,key)
			if key or v.path ~= "gurps_pendingcontestrolls." .. a.path then return oldList(v,key) end
			local list = {}
			for _,row in pairs(queue) do table.insert(list,row) end
			return list
		end
		WindowManagerGURPS4e.showPendingAction = function(path,actor,section)
			assert(actor==a.path and section=="sub_contestrolls")
			shown = assert(queue[path])
		end
		local options = contestOptions
		local sourcePC = true
		ActorManager.isPC = function(actor) return actor==pc and sourcePC end
		ActorManager.isRecordType = function(actor,kind) return kind=="npc" and not ActorManager.isPC(actor) end
		for _,mode in ipairs({"","regular","resist"}) do
			contest.contestmode = mode
			for _,isPC in ipairs({true,false}) do
				sourcePC = isPC
				for _,scope in ipairs({"all","pc","npc","off"}) do
					options.scope = scope
					local included = scope=="all" or scope==(isPC and "pc" or "npc")
					for _,choice in ipairs({"off","on","prompt"}) do
						options.gm, shown = choice, nil
						open(8)
						if included and choice=="on" then
							assert(#thrown==1 and thrown[1].actor==a)
							ActionContest.cancel(table.remove(thrown).roll.sGurpsContest)
						elseif included and choice=="prompt" then
							assert(shown and shown.typelabel==ContestManager.getModeLabel(mode))
							assert(shown.actors=="Guard opposes Mage" and shown.checklabel=="WILL" and shown.score==12)
							assert(not shown.tContext and not shown.rRoll)
							click(contest_tracker_clear,shown)
							assert(not queue[shown.path], "Discard left a pending contest")
						end
						assert(not next(queue))
						idle()
					end
				end
			end
		end
		print("PASS all three contest types, both initiator types, four scopes and three GM modes")
		sourcePC, options.scope, options.gm = true, "off", "off"
		open(14)
		idle()
		options.scope = "pc"
		open(14)
		assert(not finish("failure","Lost; DX: -1",0).tOpposing)
		options.gm = "prompt"
		open(8)
		local first = shown
		open(8)
		local second = shown
		assert(first.order < second.order)
		-- A legacy numeric request already rewritten by FG in a saved campaign.
		local orphan = DB.createChild(ActionContest.getHostList(a),"_797870593000006")
		assert(#DB.getChildList(ActionContest.getHostList(a))==2)
		assert(not queue[orphan.path] and queue[first.path] and queue[second.path])
		open(8)
		click(contest_tracker_clear,shown)
		assert(not queue[shown.path] and queue[first.path] and queue[second.path])
		idle()
		click(contest_tracker_roll,second)
		click(contest_tracker_roll,second)
		assert(queue[first.path] and not queue[second.path])
		oppose(10)
		finish("success","Won; DX: -3; DR: 5",2)
		options.scope = "npc"
		options.callbacks.AUTOCONTESTRES()
		assert(not next(queue))
		click(contest_tracker_roll,first)
		idle()
		options.scope = "all"
		open(8)
		options.gm = "on"
		options.callbacks.PROMPTCONTEST()
		assert(not next(queue))
		idle()
		print("PASS GM contest XML buttons discard or roll only the selected row, stale rows and settings changes never roll")
		ActorManager.isPC, ActorManager.isRecordType = oldPC, oldType
		local defender = node("charsheet.id-2", {owner="Jo", ct=a.path, ["attributes.will"]=12})
		activeUsers, identities.Jo, a.actor = {"Jo"}, {"id-2"}, defender
		handlers.gurpscontestuser({sUser="Jo",sRollMode="prompt"})
		options.gm, shown = "prompt", nil
		seq.start(spellAction)
		step("ability",pc,8)
		local offer = table.remove(outgoing,1).msg
		assert(offer.type==ContestPromptManager.PROMPT and not shown)
		flush()
		offer.sPass = "1"
		handlers[ContestPromptManager.REPLY](offer)
		assert(table.remove(outgoing,1).msg.type==PromptManager.WITHDRAW)
		assert(shown and shown.score==12 and #thrown==0)
		click(contest_tracker_roll,shown)
		step("ability",defender,10)
		flush()
		finish("success","Won; DX: -3; DR: 5",2,nil,defender)
		a.hidden = true
		open(8)
		a.hidden = nil
		assert(shown and queue[shown.path])
		click(contest_tracker_roll,shown)
		assert(thrown[1].roll.bSecret)
		step("ability",defender,10)
		flush()
		finish("success","Won; DX: -3; DR: 5",2,true,defender)
		-- Hidden dice alone must not let an old GM row override a returning owner.
		local oldOption = OptionsManager.isOption
		OptionsManager.isOption = function(k,v) return k == "REVL" and v == "off" end
		identities.Jo, shown = {}, nil
		open(8)
		assert(shown and queue[shown.path])
		identities.Jo = {"id-2"}
		click(contest_tracker_roll,shown)
		assert(not next(queue) and #thrown == 0)
		offer = table.remove(outgoing,1).msg
		assert(offer.type == ContestPromptManager.PROMPT and offer.sUser == "Jo" and offer.sRollerCT == a.path)
		offer.sDecline = "1"
		handlers[ContestPromptManager.REPLY](offer)
		flush()
		idle()
		OptionsManager.isOption = oldOption
		print("PASS a returning player receives the waiting contest roll even with GM rolls hidden")
		identities.Jo, shown = {}, nil
		open(8)
		records[pc.ct].hidden, identities.Jo = true, {"id-2"}
		click(contest_tracker_roll,shown)
		assert(#outgoing == 0 and #thrown == 1 and thrown[1].roll.bSecret, "a returning player was asked to roll against a hidden combatant")
		step("ability",defender,10)
		flush()
		finish("success","Won; DX: -3; DR: 5",2,true,defender)
		records[pc.ct].hidden = nil
		print("PASS a combatant hidden while the contest waits keeps the roll with the GM")
		userEvents.onLogin("Jo",false)
		activeUsers, identities.Jo, a.actor, records[defender.path] = {}, nil, nil, nil
		options.gm = "on"
		print("PASS player pass queues one GM prompt, hidden responses stay private after revealing the opponent")
		DB.createNode, DB.createChild, DB.deleteNode, DB.getChildList = oldCreate, oldChild, oldDelete, oldList
		WindowManagerGURPS4e.showPendingAction = oldFocus
		contest.contestmode = ""
	end
	do
		-- Use the installed CoreRPG dialog queue and the ruleset's window script.
		local oldInterface, window, onClosed = Interface
		local function field()
			local f = {}
			f.setValue = function(v) f.text = v end
			f.setCaption = f.setValue
			f.setVisible = function(v) f.visible = v end
			f.setTooltipText = function(v) f.tooltip = v end
			f.setIcons, f.setAnchor, f.setAnchoredWidth = noop, noop, noop
			return f
		end
		Interface = {
			getString = oldInterface.getString,
			addKeyedEventHandler = function(event, class, fn)
				assert(event == "onWindowClosed" and class == "gurps_prompt")
				onClosed = fn
			end,
			findWindow = function() return window end,
			openWindow = function(class)
				local w = setmetatable({bringToFront=noop}, {__index=_G})
				for _,name in ipairs(promptControls) do w[name] = field() end
				w.self, window = w, w
				w.close = function()
					assert(window == w)
					w.onClose()
					window = nil
					onClosed(class)
				end
				setfenv(assert(loadstring(contestDialog)), w)()
				return w
			end,
		}
		local defender = node("charsheet.id-2", {owner="Jo", ct=a.path, ["attributes.will"]=12})
		activeUsers, identities.Jo, a.actor = {"Pat","Jo"}, {"id-2"}, defender
		contest.contestmode, targets = "resist", {a}
		local function player(user) Session.IsHost, Session.UserName = false, user or "Jo" end
		local function gm() Session.IsHost, Session.UserName = true, "GM" end
		local function pop(kind, recipient)
			for i,packet in ipairs(outgoing) do
				if packet.msg.type == kind then
					assert(packet.recipient == recipient)
					return table.remove(outgoing, i).msg
				end
			end
			error("missing " .. kind)
		end
		local function receivePrompt()
			local msg = pop(ContestPromptManager.PROMPT, "Jo")
			assert(msg.sRoller == defender.path and msg.sRollerCT == a.path and msg.sRollerID == a.gurpscombatantid)
			assert(not msg.sTotal and not msg.sOutcome and not msg.tOpening and not msg.tContext)
			flush()
			idle()
			player()
			handlers[msg.type](msg)
			handlers[msg.type](msg)
			assert(window and window.participants.text == "Guard opposes Mage")
			gm()
			return msg
		end
		local function request(total)
			seq.start(spellAction)
			step("ability", pc, total or 8)
			return receivePrompt()
		end
		local function roll(msg, x, y, z)
			local roller = assert(records[msg.sRoller])
			player(roller.owner)
			prompt_roll.window = window
			prompt_roll.onButtonPress()
			assert(#thrown == 1)
			local r = thrown[1].roll
			assert(r.sGurpsContest == msg.sId and r.nMod == 0 and not r.sGurpsUse and not r.sAbilityNode)
			r.aDice = {{value=x}, {result=y}, {value=z}}
			step("ability", roller, x+y+z)
			local reply = pop(ContestPromptManager.REPLY, "")
			assert(reply.sId == msg.sId and reply.sDice == x..y..z and reply.sUser == roller.owner and not reply.sScore)
			seq.onStepResolved(roller, nil, r)
			gm()
			flush()
			idle()
			return reply
		end
		local function dismiss(user)
			local msg = pop(PromptManager.WITHDRAW, user or "Jo")
			player(user)
			handlers[msg.type](msg)
			gm()
			return msg.sId
		end
		local function trackerRows()
			local create, child, delete, list, show = DB.createNode, DB.createChild, DB.deleteNode, DB.getChildList, WindowManagerGURPS4e.showPendingAction
			local rows = {}
			local root = "gurps_pendingcontestrolls." .. a.path
			DB.createNode = function(path)
				assert(path == root)
				return {path=path}
			end
			DB.createChild = function(parent, id)
				local path = DB.getPath(parent, id)
				assertPromptPath(path)
				rows[path] = {path=path}
				return rows[path]
			end
			DB.deleteNode = function(v)
				local path = DB.getPath(v)
				assert(rows[path])
				rows[path] = nil
			end
			WindowManagerGURPS4e.showPendingAction = function(path, combatant, section)
				assert(Session.IsHost and combatant == a.path and section == "sub_contestrolls")
				rows.shown = assert(rows[path])
			end
			return rows, function()
				DB.createNode, DB.createChild, DB.deleteNode, DB.getChildList = create, child, delete, list
				WindowManagerGURPS4e.showPendingAction = show
			end
		end
		local function hostRoll(secret, hiddenDice)
			local roll = thrown[1].roll
			assert(#thrown == 1 and (not not roll.bSecret) == (not not (secret and not hiddenDice)))
			assert((not not roll.bGurpsHiddenDice) == (not not hiddenDice) and not roll.bGurpsPlayerDice)
			if hiddenDice then
				thrown[1].roll = hiddenThrow(defender, nil, roll, 10)
			end
			step("ability", defender, 10)
			flush()
			finish("success", "Won; DX: -3; DR: 5", 2, hiddenDice and "dice" or secret, defender)
		end
		do
			local options = contestOptions
			local function sync(mode)
				player()
				options.player = mode
				ActionContest.sendUserMode()
				gm()
				assert(deliver().type=="gurpscontestuser")
			end
			local function offer()
				seq.start(spellAction)
				step("ability",pc,8)
				local msg = pop(ContestPromptManager.PROMPT,"Jo")
				flush()
				player()
				handlers[msg.type](msg)
				handlers[msg.type](msg)
				return msg
			end
			-- Off and unsynced owners never fall back to the GM's On. Their rolls wait in the tracker.
			local rows, restoreRows = trackerRows()
			local function notices(fn)
				local chat, deliver = {}, Comm.deliverChatMessage
				Comm.deliverChatMessage = function(msg, user)
					if msg.text:find("^%[[%u ]+%]\nMust roll ") then
						assert(msg.sender == "Mage ► Guard" and msg.icon == "action_notice", msg.sender)
						table.insert(chat, {text=msg.text, user=user, secret=msg.secret})
					else
						deliver(msg, user)
					end
				end
				fn()
				Comm.deliverChatMessage = deliver
				return chat
			end
			local function held(skipOpen)
				local msg
				local chat = notices(function()
					if not skipOpen then
						seq.start(spellAction)
						step("ability",pc,8)
					end
					msg = pop(ContestPromptManager.PROMPT,"Jo")
					flush()
				end)
				if not skipOpen then
					assert(#chat==2 and chat[1].user=="Jo" and chat[2].user=="" and not chat[1].secret)
					assert(chat[2].text=="[RESISTANCE]\nMust roll WILL to resist Mage: Restore", chat[2].text)
					assert(chat[1].text=="[RESISTANCE]\nMust roll WILL to resist Mage", chat[1].text)
				end
				local row = assert(rows.shown, "an unanswered contest never reached the tracker")
				assert(msg.sRollMode==ActionContest.MODE_HOLD and rows[msg.sId]==row and row.score==12)
				assert(not msg.sOutcome and not msg.sTotal and not row.tContext and not row.rRoll)
				local before = #warnings
				player()
				handlers[msg.type](msg)
				handlers[msg.type](msg)
				gm()
				assert(#warnings==before, "the player heard about one contest twice")
				assert(not window, "Off opened a dialog")
				idle()
				rows.shown = nil
				return row
			end
			local function rollSheet(...)
				player()
				ActionsManagerGURPS4e.performAction(nil,defender,ActionAbility.getRoll(...))
				gm()
				return thrown[1] and thrown[1].roll
			end
			local function throwSheet(...)
				local roll = rollSheet("ATTRIBUTE","Will",12)
				assert(#thrown==1 and roll.sGurpsContest)
				roll.aDice = {{value=select(1,...)},{value=select(2,...)},{value=select(3,...)}}
				player()
				step("ability",defender,10)
				gm()
			end
			local function clickRow(button,row)
				button.window = {getDatabaseNode=function() return row end}
				button.onButtonPress()
			end
			local oldOption = OptionsManager.isOption
			for _,hidden in ipairs({false,true}) do
				OptionsManager.isOption = function(k,v) return hidden and k == "REVL" and v == "off" end
				if hidden then sync("off") end
				for _,gmMode in ipairs({"on","off","prompt"}) do
					options.gm = gmMode
					local row = held()
					clickRow(contest_tracker_clear,row)
					assert(not rows[row.path] and dismiss()==row.path)
					idle()

					row = held()
					clickRow(contest_tracker_roll,row)
					assert(not rows[row.path] and dismiss()==row.path)
					hostRoll(hidden,hidden)

					row = held()
					ModifierStack.setFreeAdjustment(3)
					throwSheet(3,3,4)
					assert(rows[row.path] and ModifierStack.getSum()==3)
					ModifierStack.reset()
					local answer = pop(ContestPromptManager.REPLY,"")
					assert(answer.sDice=="334" and answer.sId==row.path)
					handlers[answer.type](answer)
					handlers[answer.type](answer)
					assert(not rows[row.path], "the player's roll left the row behind")
					flush()
					finish("success","Won; DX: -3; DR: 5",2,hidden and "dice",defender)
					assert(not messages[#messages-1].secret, "hidden GM dice hid the player's response")
				end
				sync("on")
				options.gm = "off"
				local msg = offer()
				assert(msg.sRollMode=="on" and not window and not PromptManager.getPage(msg.sId,0))
				assert(#thrown==1 and thrown[1].roll.sGurpsContest==msg.sId)
				thrown[1].roll.aDice = {{value=3},{value=3},{value=4}}
				step("ability",defender,10)
				gm()
				local answer = pop(ContestPromptManager.REPLY,"")
				assert(answer.sDice=="334")
				handlers[answer.type](answer)
				handlers[answer.type](answer)
				flush()
				finish("success","Won; DX: -3; DR: 5",2,hidden and "dice",defender)
				local response, summary = messages[#messages-1], messages[#messages]
				assert(not response.secret and not summary.secret and not recipients[summary], "hidden GM dice hid the player's response")
			end
			OptionsManager.isOption = oldOption
			do
				contest.contestmod = -10
				local msg = offer()
				assert(msg.sScore=="2")
				thrown[1].roll.aDice={{value=1},{value=1},{value=1}}
				step("ability",defender,3)
				gm()
				deliver()
				flush()
				assert(messages[#messages-1].text:find("Critical Success",1,true), messages[#messages-1].text)
				assert(finish("success","Won; DX: -5; DR: 5",3,nil,defender).tOpposing.bSuccess)
				contest.contestmod = 0
				print("PASS a player contest response below 3 is involuntary in chat")
			end
			print("PASS player On and Off control opposing rolls independently of GM dice visibility")
			sync("off")
			options.gm = "prompt"
			do
				local row = held()
				local function ordinary(...)
					local roll = rollSheet(...)
					assert(#thrown==1 and not roll.sGurpsContest, "an ordinary roll answered the contest")
					table.remove(thrown)
				end
				ordinary("ATTRIBUTE","HT",12)
				ordinary("SKILL","Will",12)
				ordinary("SKILL","Will",12,defender.path .. ".abilities.skilllist.id-1")
				options.gm = "on"
				options.callbacks.PROMPTCONTEST()
				assert(rows[row.path], "the GM's own option dropped a player's contest")
				idle()
				options.gm = "prompt"

				-- Closing the manual dice or losing the player leaves the row alone.
				local roll = rollSheet("ATTRIBUTE","Will",12)
				player()
				assert(ActionContest.isRolling(roll.sGurpsContest))
				ActionContest.cancel(roll.sGurpsContest)
				assert(not ActionContest.isRolling(roll.sGurpsContest))
				gm()
				table.remove(thrown)
				idle()
				slash.contest()
				assert(rows[row.path] and warnings[#warnings]==contestStrings.gurps_action_contest_empty)

				-- A GM who rolls first wins, and the player's dice are ignored.
				throwSheet(1,1,1)
				local late = pop(ContestPromptManager.REPLY,"")
				clickRow(contest_tracker_roll,row)
				assert(dismiss()==row.path)
				handlers[late.type](late)
				hostRoll()
				ordinary("ATTRIBUTE","Will",12)
				idle()
				print("PASS only the matching sheet roll answers a held contest and closing its dice keeps the row")

				local first, second = held(), held()
				throwSheet(3,3,4)
				assert(deliver().sId==first.path and rows[second.path])
				flush()
				finish("success","Won; DX: -3; DR: 5",2,nil,defender)
				userEvents.onLogin("Jo",false)
				assert(rows[second.path], "a player who left took the contest along")
				idle()
				clickRow(contest_tracker_roll,second)
				assert(dismiss()==second.path)
				hostRoll()
				print("PASS held contests answer oldest first and stay with the GM when the player leaves")

				do
					local release
					local addHandler, register = User.addEventHandler, OptionsManager.registerCallback
					User.addEventHandler = function(event, fn)
						assert(event=="onIdentityActivation")
						release = fn
					end
					OptionsManager.registerCallback = noop
					player()
					PromptManager.onTabletopInit()
					ActionContest.onTabletopInit()
					gm()
					User.addEventHandler, OptionsManager.registerCallback = addHandler, register
					assert(deliver().type=="gurpscontestuser")
					local function identity(id, active, disconnect)
						if id == "id-2" then identities.Jo = active and {id} or {} end
						player()
						release(id,"Jo",active)
						gm()
						if disconnect then userEvents.onLogin("Jo",active) end
						userEvents.onIdentityActivation(id,"Jo",active)
					end
					for _,disconnect in ipairs({false,true}) do
						local first, second = held(), held()
						identity("id-9",false)
						throwSheet(3,3,4)
						assert(deliver().sId==first.path, "releasing another PC withdrew the offer")
						flush()
						finish("success","Won; DX: -3; DR: 5",2,nil,defender)

						first = held()
						identity("id-2",false,disconnect)
						ordinary("ATTRIBUTE","Will",12)
						assert(rows[first.path] and rows[second.path], "releasing the PC lost a waiting contest")
						idle()
						identity("id-9",true)
						idle()
						local offers = {}
						local read = DB.getOwner
						identity("id-2",true,disconnect)
						if disconnect then DB.getOwner = function() return "" end end -- the PC reaches the client after the offer
						player()
						while outgoing[1] do
							gm()
							local msg = pop(ContestPromptManager.PROMPT,"Jo")
							player()
							assert(msg.sRollMode==ActionContest.MODE_HOLD and msg.sOpponent=="Mage" and msg.sScore=="12")
							handlers[msg.type](msg)
							handlers[msg.type](msg)
							table.insert(offers,msg.sId)
						end
						gm()
						DB.getOwner = read
						assert(#offers==2 and offers[1]==second.path and offers[2]==first.path and not window)
						for _,row in ipairs({second,first}) do
							throwSheet(3,3,4)
							assert(deliver().sId==row.path and not rows[row.path])
							flush()
							finish("success","Won; DX: -3; DR: 5",2,nil,defender)
						end
						ordinary("ATTRIBUTE","Will",12)
						idle()
					end
					print("PASS releasing the PC or disconnecting leaves held contests waiting, and the player can answer them after coming back")

					do
						local pending = held()
						identity("id-2",false)
						records[pc.ct].hidden = true
						identity("id-2",true)
						assert(not next(outgoing) and rows[pending.path], "hidden opponent was offered to the player")
						records[pc.ct].hidden = nil
						clickRow(contest_tracker_clear,pending)
						dismiss()
						print("PASS a newly hidden opponent keeps a held contest with the GM")
					end

					local row = held()
					throwSheet(3,3,4)
					local delayed = pop(ContestPromptManager.REPLY,"")
					identity("id-2",false)
					identity("id-2",true)
					local retry = pop(ContestPromptManager.PROMPT,"Jo")
					assert(retry.sOffer and retry.sOffer ~= delayed.sOffer)
					local sent = #outgoing
					identity("id-2",true)
					assert(#outgoing==sent, "duplicate activation replaced the live offer")
					handlers[delayed.type](delayed)
					assert(rows[row.path], "a delayed answer settled the reissued contest")
					clickRow(contest_tracker_clear,row)
					dismiss()
					row = held()
					local function launch()
						assert(rollSheet("ATTRIBUTE","Will",12).sGurpsContest==row.path)
						return table.remove(thrown).roll
					end
					local function land(roll, a, b, c)
						roll.aDice = {{value=a},{value=b},{value=c}}
						player()
						ContestPromptManager.onResult(defender,roll)
						gm()
					end
					local old = launch()
					identity("id-2",false)
					identity("id-2",true)
					local offer = pop(ContestPromptManager.PROMPT,"Jo")
					player()
					handlers[offer.type](offer)
					gm()
					local new = launch()
					player()
					ActionContest.cancel(old.sGurpsContest,old.nGurpsOffer)
					assert(ActionContest.isRolling(new.sGurpsContest,new.nGurpsOffer))
					gm()
					land(old,1,1,1)
					assert(#outgoing==0 and rows[row.path], "dice thrown before releasing the PC answered the new offer")
					land(new,3,3,4)
					local answer = deliver()
					assert(answer.sId==row.path and answer.sDice=="334" and not rows[row.path])
					flush()
					finish("success","Won; DX: -3; DR: 5",2,nil,defender)
					idle()
					print("PASS dice thrown before the player released the PC cannot answer the contest offered again")
				end

				local older, newer = held(), held()
				local function drop(target, actor, ...)
					local drag = newDragData()
					ActorManager.getRecordType = function() return "charsheet" end
					ActionsManager.performAction(drag, actor, ActionAbility.getRoll(...))
					ActorManager.getRecordType = nil
					return ActionContest.handleDrop(target.path, drag)
				end
				assert(drop(newer,defender,"ATTRIBUTE","HT",12) and warnings[#warnings]=="This roll needs WILL, not HT.")
				assert(not drop(newer,pc,"ATTRIBUTE","Will",12) and rows[newer.path] and #thrown==0)
				assert(drop(newer,defender,"ATTRIBUTE","Will",12) and rows[older.path] and not rows[newer.path])
				assert(dismiss()==newer.path)
				hostRoll()
				clickRow(contest_tracker_clear,older)
				assert(dismiss()==older.path)
				idle()
				print("PASS the GM can drop the matching check on any waiting contest")

				-- A secret answer keeps the contest and what follows it secret.
				for _,way in ipairs({"sheet","drop","row"}) do
					local quiet = held()
					Input.isControlPressed = yes
					if way == "sheet" then
						ActionsManagerGURPS4e.performAction(nil,defender,ActionAbility.getRoll("ATTRIBUTE","Will",12))
					elseif way == "drop" then
						local drag = newDragData()
						ActorManager.getRecordType = function() return "charsheet" end
						ActionsManagerGURPS4e.performAction(drag,defender,ActionAbility.getRoll("ATTRIBUTE","Will",12))
						ActorManager.getRecordType = nil
						Input.isControlPressed = no
						assert(ActionContest.handleDrop(quiet.path,drag))
					else
						clickRow(contest_tracker_roll,quiet)
					end
					Input.isControlPressed = no
					assert(dismiss()==quiet.path and thrown[1].roll.bSecret, "a secret roll was made public by "..way)
					step("ability",defender,10)
					flush()
					finish("success","Won; DX: -3; DR: 5",2,true,defender)
					assert(messages[#messages].secret, "the result of a secret roll was public")
				end
				print("PASS a GM's secret roll stays secret when it answers a contest")

				local before, after = held(), held()
				local party = ActionAbility.getRoll("ATTRIBUTE","Will",12)
				party.tGurpsPartyStack = {}
				ActionsManagerGURPS4e.performAction(nil,defender,party)
				assert(#thrown==1 and not table.remove(thrown).roll.sGurpsContest, "a party roll answered the contest")
				ActionsManagerGURPS4e.performAction(nil,defender,ActionAbility.getRoll("ATTRIBUTE","HT",12))
				assert(#thrown==1 and not table.remove(thrown).roll.sGurpsContest)
				ActionsManagerGURPS4e.performAction(nil,defender,ActionAbility.getRoll("ATTRIBUTE","Will",12))
				assert(not rows[before.path] and rows[after.path] and dismiss()==before.path)
				hostRoll()
				clickRow(contest_tracker_clear,after)
				assert(dismiss()==after.path)
				idle()
				print("PASS the GM's roll on the PC's sheet answers the oldest waiting contest")

				do
					local resolve = ActorManager.resolveActor
					ActorManager.resolveActor = function(v) return v == defender and v or resolve(v) end
					local opener = {path="id-1", type="roll", expression="Will", rollmod=2, rollrange="yard"}
					local action = node(defender.path .. ".combat.actionlist.id-guard", {name="Focus", parent=defender,
						gurpsactions={opener, {path="id-2", type="gain", expression="1 HP", condition="success", seqtarget="self"}}})
					for _,host in ipairs({false, true}) do
						for _,run in ipairs({"button", "step"}) do
							local first, second = held(), held()
							local count = #warnings
							if not host then player() end
							if run == "button" then
								pressRun(action)
							else
								ActionsManagerGURPS4e.performAction(nil, defender, AbilityActionManager.getLinkedRolls(opener, defender, "Focus")[1])
							end
							assert(#thrown==1 and thrown[1].roll.sGurpsContest and not thrown[1].roll.sGurpsUse and not thrown[1].roll.sGurpsRange)
							assert(warnings[count+1] == (run == "button" and "gurps_sequence_answered" or nil))
							if host then
								gm()
								assert(not rows[first.path] and dismiss()==first.path)
								hostRoll()
							else
								assert(thrown[1].roll.sGurpsContest==first.path and #outgoing==0, "the action started as well")
								thrown[1].roll.aDice = {{value=3},{value=3},{value=4}}
								step("ability",defender,10)
								gm()
								assert(deliver().sId==first.path)
								flush()
								finish("success","Won; DX: -3; DR: 5",2,nil,defender)
							end
							assert(rows[second.path])
							clickRow(contest_tracker_clear,second)
							assert(dismiss()==second.path)
							idle()
						end
					end
					local waiting, option, tower = held(), OptionsManager.isOption, ActionsManagerGURPS4e.sendRollsToTower
					local towered
					OptionsManager.isOption = function(k,v) return k=="TBOX" and v=="on" or option(k,v) end
					ActionsManagerGURPS4e.sendRollsToTower = function(_, rolls) towered = rolls[1] end
					player()
					Input.isControlPressed = yes
					pressRun(action)
					Input.isControlPressed = no
					OptionsManager.isOption, ActionsManagerGURPS4e.sendRollsToTower = option, tower
					gm()
					assert(#thrown==0 and towered and rows[waiting.path], "a tower roll answered a contest in public")
					flush()
					clickRow(contest_tracker_clear,waiting)
					assert(dismiss()==waiting.path)
					idle()
					pressRun(action)
					assert(thrown[1].roll.sGurpsUse and not thrown[1].roll.sGurpsContest)
					step("ability",defender,10)
					flush()
					step("gain",defender)
					flush()
					idle()
					ActorManager.resolveActor = resolve
					print("PASS an action's opening check answers the oldest waiting contest, then runs normally when nothing waits")
				end

				local mind = node(defender.path .. ".abilities.skilllist.id-mind", {name="Mind Shield", level=12})
				defender["abilities.skilllist"], contest.expression = {mind}, "Mind Shield"
				seq.start(spellAction)
				step("ability",pc,8)
				local msg = pop(ContestPromptManager.PROMPT,"Jo")
				flush()
				assert(msg.sAbility==mind.path)
				player()
				handlers[msg.type](msg)
				gm()
				ordinary("RELATIVE SKILL","Mind Shield",12,mind.path)
				local starts, count = seq.startsSequence, #warnings
				seq.startsSequence = yes
				assert(rollSheet("SKILL","Mind Shield",12,mind.path).sGurpsContest==msg.sId)
				seq.startsSequence = starts
				assert(#warnings==count+1 and warnings[#warnings]=="gurps_sequence_answered")
				table.remove(thrown)
				clickRow(contest_tracker_clear,rows[msg.sId])
				assert(dismiss()==msg.sId)
				contest.expression = "12"
				local looseMod, looseExpr = 0
				local function throwDice(source, kind, ...)
					local dice = {}
					for i,value in ipairs({...}) do dice[i] = {type=kind, value=value, result=value} end
					dice.expr = looseExpr
					local create, present, shown = ActionsManagerGURPS4e.createActionMessage, RollPresentationManager.presentRoll
					ActionsManagerGURPS4e.createActionMessage = function() return {} end
					RollPresentationManager.presentRoll = function() shown = true end
					ActionGeneral.onRoll(source,nil,{sType="dice",sDesc="",nMod=looseMod,aDice=dice})
					ActionsManagerGURPS4e.createActionMessage, RollPresentationManager.presentRoll = create, present
					return not shown
				end
				local function openContest(answer)
					rows.shown = nil
					local offered
					local chat = notices(function()
						seq.start(spellAction)
						step("ability",pc,8)
						offered = answer and pop(ContestPromptManager.PROMPT,"Jo")
						flush()
					end)
					if answer then return chat, rows.shown, offered end
					assert(#outgoing==0)
					if rows.shown then clickRow(contest_tracker_clear,rows.shown) end
					return chat, rows.shown
				end
				contest.contestmod = -1
				local chat, shown, fixed = openContest(true)
				assert(shown and #chat==2 and chat[1].user=="Jo")
				assert(chat[2].text=="[RESISTANCE]\nMust roll 11 or less to resist Mage: Restore", chat[2].text)
				assert(chat[1].text=="[RESISTANCE]\nMust roll 11 or less to resist Mage", chat[1].text)
				assert(not throwDice(nil,"d6",3,3,4), "the GM's loose dice answered a player's contest")
				player()
				handlers[fixed.type](fixed)
				assert(not window)
				assert(not throwDice(nil,"d6",3,3) and not throwDice(nil,"d6",3,3,4,1) and not throwDice(nil,"d10",3,3,4))
				assert(not throwDice(pc,"d6",3,3,4), "another character's dice answered the contest")
				assert(#outgoing==0 and rollSheet("ATTRIBUTE","ST",12) and not table.remove(thrown).roll.sGurpsContest)
				player()
				assert(throwDice(nil,"d6",3,3,4), "plain 3d6 did not answer a fixed number")
				assert(not throwDice(nil,"d6",3,3,4), "one contest took two rolls")
				gm()
				local reply = pop(ContestPromptManager.REPLY,"")
				assert(reply.sDice=="334" and reply.sId==shown.path)
				handlers[reply.type](reply)
				assert(not rows[shown.path])
				flush()
				finish("success","Won; DX: -4; DR: 5",2,nil,defender)
				idle()

				-- A modifier on the loose dice changes the number to roll under.
				local bonus
				chat, shown, bonus = openContest(true)
				player()
				handlers[bonus.type](bonus)
				looseMod = 0.5
				assert(not throwDice(nil,"d6",3,3,4), "a fractional modifier used up the player's answer")
				looseMod = 0
				for _,formula in ipairs({"3d6*2","(3d6)+1d6","3d6+2.5"}) do
					looseExpr = formula
					assert(not throwDice(nil,"d6",3,3,4), "a dice formula answered a contest: "..formula)
				end
				looseExpr, looseMod = "3d6 + 1", 1
				assert(throwDice(nil,"d6",3,3,4))
				looseExpr = nil
				gm()
				reply = pop(ContestPromptManager.REPLY,"")
				assert(reply.sDice=="334" and reply.sMod=="2", tostring(reply.sMod))
				reply.sMod = "1.5"
				handlers[reply.type](reply)
				assert(rows[shown.path], "a broken modifier answered a contest")
				reply.sMod = "2"
				handlers[reply.type](reply)
				assert(not rows[shown.path])
				flush()
				finish("success","Won; DX: -2; DR: 5",1,nil,defender)
				contest.contestmod = 0
				idle()

				-- In a regular contest the modified number decides whether both scores are lowered.
				local resolve, resolved = ContestManager.resolve
				ContestManager.resolve = function(context, mode, check)
					resolved = {context=context, check=check}
					return resolve(context, mode, check)
				end
				contest.contestcapenabled, contest.contestcap, spell.level = 1, 12, 16
				for _,case in ipairs({{3,15,15,true},{-3,12,9,true},{9,16,21,false}}) do
					looseMod = case[1]
					chat, shown, bonus = openContest(true)
					player()
					handlers[bonus.type](bonus)
					assert(throwDice(nil,"d6",3,3,4))
					gm()
					reply = pop(ContestPromptManager.REPLY,"")
					handlers[reply.type](reply)
					local context = resolved.context
					assert(context.tOpening.nTarget==case[2] and context.tOpening.nMargin==case[2]-8, "wrong contest cap: "..context.tOpening.nTarget)
					assert(resolved.check.nTarget==case[3] and (context.nUncapped~=nil)==case[4])
					flush()
					while thrown[1] do
						step(thrown[1].roll.sType,pc)
						flush()
					end
					idle()
				end
				contest.contestcapenabled = 0
				contest.contestmode, spell.level = "regular", 15
				for _,case in ipairs({{12,3,10,10,15},{14,-3,15,11},{14,1,10,10,15}}) do
					contest.expression, looseMod = tostring(case[1]), case[2]
					chat, shown, bonus = openContest(true)
					player()
					handlers[bonus.type](bonus)
					assert(throwDice(nil,"d6",3,3,4))
					gm()
					reply = pop(ContestPromptManager.REPLY,"")
					handlers[reply.type](reply)
					local context = resolved.context
					assert(context.tActing.nTarget==case[3] and resolved.check.nTarget==case[4], case[1].." "..case[2])
					assert(context.nOriginalDefense==case[5])
					flush()
					while thrown[1] do
						step(thrown[1].roll.sType,pc)
						flush()
					end
					idle()
				end
				ContestManager.resolve = resolve
				contest.contestmode, spell.level, contest.expression, looseMod = "resist", 13, "12", 0

				-- The first contest to arrive is answered first, whichever way it was sent.
				local answeredFirst
				local dispatch = Comm.deliverOOBMessage
				player()
				Comm.deliverOOBMessage = function(msg) answeredFirst = msg.sId end
				for _,id in ipairs({"900","gurps.z","100"}) do
					local waiting = {}
					for key,value in pairs(bonus) do waiting[key] = value end
					waiting.sId = id
					ContestPromptManager.handlePrompt(waiting)
				end
				for _,id in ipairs({"900","gurps.z","100"}) do
					assert(throwDice(nil,"d6",3,3,4) and answeredFirst==id, tostring(answeredFirst))
				end
				Comm.deliverOOBMessage = dispatch
				gm()

				-- A contest for an attribute never takes loose dice.
				contest.expression = "Will"
				local named = held()
				player()
				assert(not throwDice(nil,"d6",3,3,4))
				gm()
				clickRow(contest_tracker_clear,named)
				assert(dismiss()==named.path)
				contest.expression, options.gm = "Will", "prompt"
				defender.owner = nil
				chat, shown = openContest()
				assert(shown and #chat==1 and chat[1].user=="" and chat[1].secret, "a GM contest was announced to players")
				defender.owner = "Jo"
				defender.hidden = true
				chat, shown = openContest()
				assert(shown and #chat==1 and chat[1].user=="" and chat[1].secret, "a hidden contest was announced to players")
				defender.hidden, defender.owner, options.gm = nil, nil, "on"
				chat, shown = openContest()
				assert(not shown and #chat==0, "an automatic contest roll was announced")
				hostRoll()
				defender.owner = "Jo"
				defender["abilities.skilllist"], contest.expression, records[mind.path], rows.shown = nil, "Will", nil, nil
				options.gm = "off"
				idle()
				print("PASS held skill contests match the skill itself, even when it starts an action, never a relative roll")
			end
			sync("prompt")
			local open = request()
			assert(rollSheet("ATTRIBUTE","Will",12).sGurpsContest==open.sId and not window, "a sheet roll left the contest dialog open")
			player()
			ActionContest.cancel(open.sId)
			table.remove(thrown)
			gm()
			assert(deliver().sPass=="1" and dismiss()==open.sId)
			idle()
			local passed = request()
			player()
			window.close()
			gm()
			assert(deliver().sPass=="1")
			assert(dismiss()==passed.sId)
			idle()
			options.gm = "on"
			local pending = request()
			sync("off")
			assert(not window and dismiss()==pending.sId)
			local moved = held(true)
			sync("prompt")
			assert(rows[moved.path], "turning prompts back on dropped a held contest")
			clickRow(contest_tracker_clear,moved)
			assert(dismiss()==moved.path)
			assert(not next(rows))
			restoreRows()
			idle()
			sync("on")
			options.player = "off" -- changed after dispatch, before delivery
			local obsolete = offer()
			assert(not window and #thrown==0)
			gm()
			local declined = deliver()
			assert(declined.sDecline=="1" and not declined.sPass and dismiss()==obsolete.sId)
			idle()
			sync("prompt")
			print("PASS independent owner modes, automatic player dice without UI, GM Off on pass and stale preference withdrawal")

			do
				local function pass()
					player()
					window.close()
					gm()
					deliver()
				end
				local function switch() sync("on") end
				local function answerAfterSwitch()
					player()
					options.player = "on"
					prompt_roll.window = window
					prompt_roll.onButtonPress()
					gm()
					deliver()
				end
				local function leave() activeUsers = {"Pat"} userEvents.onLogin("Jo", false) end
				local function disable() options.scope = "off" options.callbacks.AUTOCONTESTRES() end
				local function check(name, asked, fn, toldPlayer)
					local chat, deliverChat = {}, Comm.deliverChatMessage
					Comm.deliverChatMessage = function(msg, user)
						assert(msg.sender == "Mage ► Guard" and msg.text == "[RESISTANCE]\nContest ended without a result", msg.text)
						table.insert(chat, {user=user, secret=msg.secret})
					end
					fn()
					Comm.deliverChatMessage = deliverChat
					assert(not asked or dismiss() == asked.sId)
					assert(#chat == (toldPlayer and 2 or 1), name .. ": " .. #chat .. " notices")
					assert(chat[#chat].user == "" and not chat[#chat].secret == toldPlayer and (not toldPlayer or chat[1].user == "Jo"), name)
					assert(not window)
					activeUsers, options.gm, options.scope, pc.hidden = {"Pat","Jo"}, "off", "all", nil
					sync("prompt")
					idle()
				end
				options.gm = "off"
				check("passed to a GM on Off", request(), pass, true)
				check("Prompt to On", request(), switch, true)
				check("answered after the switch", request(), answerAfterSwitch, true)
				check("left with the GM on Off", request(), leave, false)
				check("resolution turned off", request(), disable, true)
				for _,fn in ipairs({pass, switch}) do
					local asked = request()
					pc.hidden = true
					check("hidden opponent", asked, fn, false)
				end
				local own, restoreOwn = trackerRows()
				options.gm, defender.owner = "prompt", nil
				seq.start(spellAction)
				step("ability", pc, 8)
				flush()
				local row = assert(own.shown)
				check("the GM's own Prompt to On", nil, function() options.gm = "on" options.callbacks.PROMPTCONTEST() end, false)
				assert(not own[row.path])
				restoreOwn()
				options.gm, defender.owner = "on", "Jo"
				print("PASS a contest that a GM's Off or an option change ends is announced once to the GM and the player")
			end
		end
		local beforePrompt = #messages
		results.ability = abilityResult
		local prompt = request()
		assert(window.title.text == "Resistance" and window.check.text == "WILL" and window.result.text == "12" and window.check.tooltip == "Roll WILL against 12")
		ModifierStack.setFreeAdjustment(3)
		local response = roll(prompt, 3, 3, 4)
		assert(not window and ModifierStack.getSum() == 3)
		player()
		handlers[prompt.type](prompt)
		assert(not window, "duplicate offer reopened an answered contest")
		gm()
		ModifierStack.reset()
		for field,bad in pairs({sUser="Pat", sRollerCT=b.path, sRollerID="old", sRoller=pc.path, sId="stale"}) do
			local copy = UtilityManager.copyDeep(response)
			copy[field] = bad
			handlers[copy.type](copy)
			idle()
		end
		for _,bad in ipairs({"", "7", "012", "177", "4311", "1.5"}) do
			local copy = UtilityManager.copyDeep(response)
			copy.sDice = bad
			handlers[copy.type](copy)
			idle()
		end
		assert(#messages == beforePrompt+1)
		response.sOutcome, response.sScore, response.sTotal = "failure", "30", "18"
		handlers[response.type](response)
		handlers[response.type](response)
		flush()
		assert(#messages == beforePrompt+3)
		results.ability = nil
		assert(messages[#messages-1].dice[3].result == 4 and messages[#messages-1].text:find("[ATTRIBUTE]\nWILL (12)",1,true))
		assert(not messages[#messages].dice and messages[#messages].text == "[RESISTANCE]\nRestore vs WILL\n[ Success! ] by 3")
		finish("success", "Won; DX: -3; DR: 5", 2, nil, defender)
		print("PASS owner prompt and player dice use host scores, reject malformed or mismatched replies and resolve once")
		do
			local scout = node("charsheet.id-3", {owner="Lee", ct=b.path, ["attributes.will"]=14})
			handlers.gurpscontestuser({sUser="Lee",sRollMode="prompt"})
			activeUsers, identities.Lee, b.actor = {"Pat","Jo","Lee"}, {"id-3"}, scout
			targets = {a,b}
			seq.start(spellAction)
			step("ability",pc,8)
			step("ability",pc,11)
			local jo, lee = pop(ContestPromptManager.PROMPT,"Jo"), pop(ContestPromptManager.PROMPT,"Lee")
			assert(jo.sId ~= lee.sId and jo.sRoller == defender.path and lee.sRoller == scout.path)
			assert(jo.sScore == "12" and lee.sScore == "14")
			flush()
			player("Lee")
			handlers[lee.type](lee)
			local answer = roll(lee,3,3,4)
			local crossed = UtilityManager.copyDeep(answer)
			crossed.sId = jo.sId
			handlers[crossed.type](crossed)
			idle()
			handlers[answer.type](answer)
			flush()
			assert(finish("failure","Lost; DX: 0",0).sTargets == b.path)
			player("Jo")
			handlers[jo.type](jo)
			answer = roll(jo,3,3,4)
			handlers[answer.type](answer)
			flush()
			finish("success","Won; DX: -3; DR: 5",2,nil,defender)
			print("PASS independently addressed player resistance prompts reject crossed IDs and allow reversed completion")
			b.hidden = true
			seq.start(spellAction)
			step("ability",pc,8)
			step("ability",pc,10)
			local visible = pop(ContestPromptManager.PROMPT,"Jo")
			flush()
			assert(#thrown == 1 and step("ability",scout,12).roll.bSecret)
			flush()
			finish("success","Won; DX: -1; DR: 3",1,true,scout)
			player("Jo")
			handlers[visible.type](visible)
			answer = roll(visible,3,3,4)
			handlers[answer.type](answer)
			flush()
			finish("success","Won; DX: -3; DR: 5",2,false,defender)
			b.hidden, b.actor, records[scout.path], identities.Lee = nil, nil, nil, nil
			activeUsers, targets = {"Pat","Jo"}, {a}
			print("PASS one hidden PC stays on the host while a public PC in the same contest receives a prompt")
		end

		do
			contest.contestcapenabled, contest.contestcap, contest.contestmod, spell.level = 1, 10, 6, 20
			results.ability = abilityResult
			local prompt = request(8)
			results.ability = nil
			assert(messages[#messages].text:find("Restore (20) -> (18)\n[ Success! ] by 10", 1, true))
			assert(prompt.sScore == "18" and window.check.text == "WILL" and window.result.text == "18" and window.check.tooltip == "Roll WILL against 18")
			local reply = roll(prompt, 4, 4, 4)
			handlers[reply.type](reply)
			flush()
			local resolved = finish("success", "Won; DX: -4; DR: 10", 2, nil, defender)
			assert(resolved.tOpening.nTarget == 18 and resolved.tOpposing.nTarget == 18)
			contest.contestmod = 0
			print("PASS player resistance prompts and results retain the target's full modified score, which raises the cap")
		end
		contest.contestmode, contest.contestcapenabled, contest.contestcap, spell.level = "resist", 1, nil, 20
		local capped = request(10)
		local answer = roll(capped, 2, 2, 2)
		handlers[answer.type](answer)
		flush()
		assert(finish("failure", "Lost; DX: 0", 0).tOpening.nTarget == 16)
		spell.level = 13
		open(14)
		assert(not window)
		finish("failure", "Lost; DX: -1", 0)
		contest.contestmode, contest.contestcapenabled = "", 0
		local one, two = request(), request(11)
		player()
		assert(window.position.visible and window.position.text=="Roll 1 of 2")
		prompt_previous.window = window
		prompt_previous.onButtonPress()
		assert(window.position.text=="Roll 2 of 2" and #thrown==0)
		local second = roll(two, 4, 4, 2)
		assert(window and not window.position.visible and not window.nextprompt.visible)
		local first = roll(one, 3, 3, 4)
		handlers[second.type](second)
		flush()
		finish("tie", "Draw", 0, nil, defender)
		handlers[first.type](first)
		flush()
		finish("success", "Won; DX: -3; DR: 5", 2, nil, defender)
		print("PASS default cap of 16, failed resistance opener and queued Quick Contests with replies in reverse order")

		do
			identities.Pat, contest.contestmode, spell.level, contest.contestmod = {"id-1"}, "regular", 19, 4
			local opening = request(11)
			assert(opening.sScore == "10" and window.title.text == "Regular Contest")
			local answer = roll(opening, 3, 3, 4)
			handlers[answer.type](answer)
			handlers[answer.type](answer)
			assert(#outgoing == 0 and not window)
			flush()
			assert(finish("tie", "Draw", 0, nil, defender).tMargins.nMOS == 2)
			print("PASS a player response resolves a Regular Contest tie without another prompt for either owner")
			local pendingOpponent = request(14)
			slash.contest()
			assert(dismiss() == pendingOpponent.sId and not window)
			assert(step("ability", defender, 9).roll.nTarget == 10)
			flush()
			finish("failure", "Lost; DX: -1", 0)
			identities.Pat, spell.level, contest.contestmod = nil, 13, 0
			print("PASS GM takeover uses the adjusted opposing score in a single Regular Contest")
		end

		contest.contestmode = "resist"
		local pass = request()
		player()
		prompt_pass.window = window
		prompt_pass.onButtonPress()
		gm()
		local declined = pop(ContestPromptManager.REPLY, "")
		assert(declined.sPass == "1")
		handlers[declined.type](declined)
		assert(dismiss() == pass.sId and thrown[1].roll.sGurpsContest ~= pass.sId)
		hostRoll()
		local late = roll(request(), 1, 1, 1)
		userEvents.onLogin("Jo", false)
		assert(dismiss() == late.sId)
		handlers[late.type](late)
		hostRoll()
		do
			local rows, restoreRows = trackerRows()
			seq.start(spellAction)
			step("ability", pc, 8)
			local unsynced = pop(ContestPromptManager.PROMPT, "Jo")
			flush()
			assert(unsynced.sRollMode == ActionContest.MODE_HOLD and rows[unsynced.sId], "a reconnect reused the previous session's choices")
			ActionContest.answerHost(unsynced.sId, false)
			assert(dismiss() == unsynced.sId)
			restoreRows()
			idle()
		end
		handlers.gurpscontestuser({sUser="Jo",sRollMode="prompt"})
		local pending = request()
		userEvents.onIdentityActivation("id-1", "Jo", false)
		idle()
		userEvents.onIdentityActivation("id-2", "Jo", false)
		assert(dismiss() == pending.sId and not window)
		hostRoll()
		local oldest, queued = request(), request()
		slash.contest()
		assert(dismiss() == oldest.sId and window)
		hostRoll()
		slash.contest()
		assert(dismiss() == queued.sId and not window)
		hostRoll()
		print("PASS passing, disconnect, identity loss and GM takeover retire the correct prompt and ignore late dice")

		local spent = 0
		EffectQueryManagerGURPS4e.getEffectComps = function(actor, tag, _, opponent, options)
			if actor == defender and opponent == pc and tag == "WILL" then
				if not (options and options.bIgnoreExpire) then spent = spent + 1 end
				return {{mod=2}}
			end
			return {}
		end
		contest.contestmod = -1
		local modified = request()
		assert(modified.sScore == "13" and spent == 1)
		local stale = roll(modified, 1, 1, 1)
		defender.owner = "Pat"
		handlers[stale.type](stale)
		assert(dismiss() == modified.sId)
		step("ability", defender, 10)
		flush()
		finish("success", "Won; DX: -2; DR: 5", 1, nil, defender)
		assert(spent == 1)
		defender.owner, contest.contestmod, EffectQueryManagerGURPS4e.getEffectComps = "Jo", 0, oldEffects
		print("PASS owner changes discard player dice and GM fallback reuses the modified score without spending effects twice")

		do
			local oldOption = OptionsManager.isOption
			local hideDice = true
			OptionsManager.isOption = function(k,v) return hideDice and k == "REVL" and v == "off" end
			results.ability = abilityResult
			-- Exercise the same launch and metadata round trip as an attack.
			-- The landed roll is secret in both the ordinary and Ctrl cases.
			local function launch(secret, sheet)
				Input.isControlPressed = secret and yes or no
				if sheet then
					local r = AbilityActionManager.getCheck(spell)
					r.bGurpsSheetRoll = true
					ActionsManagerGURPS4e.performAction(nil, pc, r)
				else
					seq.start(spellAction)
				end
				Input.isControlPressed = no
				thrown[1].roll = hiddenThrow(pc,defender,thrown[1].roll,8)
				local landed = step("ability",pc,8).roll
				assert(landed.bSecret and messages[#messages].secret)
			end
			local oldPC, oldType = ActorManager.isPC, ActorManager.isRecordType
			ActorManager.isPC = function(actor) return actor == defender end
			ActorManager.isRecordType = function(actor,kind) return actor == pc and kind == "npc" end
			for _,mode in ipairs({"resist", "", "regular"}) do
				contest.contestmode = mode
				local before = #messages
				contestOptions.sharing = mode == "regular" and "off" or "on"
				launch(false, mode == "regular")
				local prompt = receivePrompt()
				assert(prompt.sSourceKind == "npc" and prompt.sScore == "12" and prompt.sCheck == "WILL")
				assert(not prompt.sMargin and not prompt.sAction and not prompt.sDice and not prompt.sSettings)
				-- Revealing later rolls cannot expose this opener's margin.
				hideDice = mode ~= ""
				local answer = roll(prompt,3,3,4)
				handlers[answer.type](answer)
				handlers[answer.type](answer)
				flush()
				assert(#messages == before+3 and messages[before+1].secret, "hidden opener leaked")
				assert(not messages[before+2].secret, "GM dice hid the player's response")
				local summary = messages[before+3]
				local restricted = mode == "regular"
				assert(summary.secret == restricted and (recipients[summary] == "") == restricted, "contest summary ignored result sharing")
				if mode == "regular" then
					finish("tie","Draw",0,"dice",defender)
				else
					finish("success","Won; DX: -3; DR: 5",2,"dice",defender)
				end
				hideDice = true
			end
			contestOptions.sharing = "on"
			contest.contestmode = "resist"
			launch(true)
			flush()
			hostRoll(true)
			assert(messages[#messages].secret and recipients[messages[#messages]] == "", "secret contest summary leaked")
			records[pc.ct].hidden = true
			open(8)
			hostRoll(true)
			assert(messages[#messages].secret and recipients[messages[#messages]] == "", "hidden combatant's summary leaked")
			records[pc.ct].hidden = nil
			ActorManager.isPC, ActorManager.isRecordType = oldPC, oldType
			print("PASS hidden GM dice allow all three player contest prompts, keep the opener and follow-ups private and leave the summary to result sharing")

			-- A public PC opener is resolved by the host under its own REVL setting.
			player("Pat")
			seq.start(spellAction)
			step("ability",pc,8)
			gm()
			assert(deliver().type == "gurpssequencebegin")
			assert(deliver().sSecret == "0")
			local offer = receivePrompt()
			local reply = roll(offer,3,3,4)
			handlers[reply.type](reply)
			flush()
			finish("success","Won; DX: -3; DR: 5",2,nil,defender)
			print("PASS a player's contest keeps its public follow-ups while GM dice are hidden")

			local passed = request()
			player()
			window.close()
			gm()
			assert(deliver().sPass == "1" and dismiss() == passed.sId)
			hostRoll(true, true)
			assert(messages[#messages-1].secret and not messages[#messages].secret)
			print("PASS passing a hidden GM contest hides the GM's response dice but not the contest summary")
			results.ability = nil
			OptionsManager.isOption = oldOption
		end
		a.hidden = true
		open(8)
		hostRoll(true)
		a.hidden, identities.Jo = nil, {}
		open(8)
		hostRoll()
		identities.Jo = {"id-2"}
		local removed = request()
		removeCT(a)
		assert(dismiss() == removed.sId and not window)
		node(a.path, a)
		idle()
		local changed = roll(request(), 3, 3, 4)
		contest.contestmod = 1
		handlers[changed.type](changed)
		assert(warnings[#warnings] == "gurps_sequence_changed")
		idle()
		print("PASS hidden and inactive defenders stay local, deletion withdraws prompts and edited contests cannot resume")
		activeUsers, identities.Jo, a.actor, records[defender.path], Interface = {}, nil, nil, nil, oldInterface
	end
	spellAction.gurpsactions, targets = original, saved
	ChatManager.createBaseMessage, Comm.deliverChatMessage, ActorManager.resolveDisplayName, Interface.getString =
		oldMessage, oldSend, oldDisplay, oldString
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
			assert(currentContext().tOpening.nMOS == 4)
			local linked = step("gain", pc)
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
	local oldGive, oldDamage, oldDead = PoolManager.give, injury.queueDamageEntry, ActionInjury.isDead
	local oldName, oldFaction = ActorManager.resolveDisplayName, ActorManager.isFaction
	local applied, reported = {}, 0
	actions.createActionMessage = function() return {text="test"} end
	actions.outputRollMessage = function() reported = reported + 1 end
	ActorManager.resolveDisplayName = function() return "target" end
	ActorManager.isFaction, ActionInjury.isDead = yes, no
	Utility.getDiceTotal = function() return 4 end
	PoolManager.give = function(payment) assert(payment.tParts[1].nTotal == 4); table.insert(applied, payment.rActor) end
	injury.queueDamageEntry = function(_, target) table.insert(applied, target) end
	results.gain, results.damage = ActionPool.onRoll, ActionDamage.onRoll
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
		assert(reported == chat + 1)
		if action == heal then
			assert(#applied == before + 1 and table.remove(applied) == a, "a gain waits for a message")
		else
			assert(#outgoing > 0)
		end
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
	for _,action in ipairs({heal,{path="id-0",type="damage",expression="1d burn",condition="success"}}) do
		spellAction.gurpsactions={action}
		local before=#applied
		local replay=cast(a)
		withDisplayFailure(actions,"outputRollMessage",{action==heal and "pool" or "damage"},replay)
		if action ~= heal then
			local apply=assert(outgoing[1])
			assert(apply.msg.sGurpsStep and apply.msg.sGurpsRecipient)
			table.insert(outgoing,2,UtilityManager.copyDeep(apply))
		end
		flush()
		idle()
		replay()
		flush()
		idle()
		assert(#applied==before+1 and applied[#applied]==a)
	end
	print("PASS linked heal and damage survive chat failure and reject both duplicate deliveries and replayed rolls")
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
	results.gain, results.damage = nil, nil
	actions.createActionMessage, actions.outputRollMessage, Utility.getDiceTotal = oldMessage, oldOutput, oldRoll
	PoolManager.give, injury.queueDamageEntry, ActionInjury.isDead = oldGive, oldDamage, oldDead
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
	do
		local savedSteps, savedTargets = spellAction.gurpsactions, targets
		local oldMessage, oldSend, oldDisplay = ChatManager.createBaseMessage, Comm.deliverChatMessage, ActorManager.resolveDisplayName
		local reports = 0
		ChatManager.createBaseMessage = function() return {} end
		Comm.deliverChatMessage = function(msg)
			if not msg.dice then reports = reports + 1 end
		end
		ActorManager.resolveDisplayName = ActorManager.getDisplayName
		targets = {a}
		spellAction.gurpsactions = {{path="id-1", type="contest", expression="Will"},
			{path="id-2", type="effect", condition="success", expression="Ward; DR: [MOV]", durationexpr="[MOV*2]"}}
		submitCheck()
		flush()
		local response = nextEntry()
		response.processCancel()
		assert(#entries == 0 and reports == 0)
		idle()
		submitCheck()
		flush()
		local withdrawn = nextEntry()
		contestOptions.scope = "off"
		contestOptions.callbacks.AUTOCONTESTRES()
		launched = nil
		withdrawn.processRoll()
		assert(not launched and reports==1, "the contest ended without a word")
		reports = 0
		contestOptions.scope = "all"
		idle()
		print("PASS disabling contest resolution blocks stale GM manual dice before launch")
		submitCheck()
		flush()
		ActionsManager.roll = throw
		nextEntry().processOK()
		flush()
		local ward = EffectManager.decodeEffect(step("effect", pc).roll)
		assert(ward.sName == "Ward; DR: 1" and ward.nDuration == 2 and reports == 1)
		flush()
		idle()
		ActionsManager.roll = nativeRoll
		spellAction.gurpsactions[1].contestmode = "regular"
		submitCheck()
		flush()
		nextEntry().processCancel()
		assert(#entries == 0 and reports == 1)
		idle()
		submitCheck()
		flush()
		nextEntry().processOK()
		flush()
		assert(#entries == 0 and reports == 2)
		idle()
		print("PASS a manual Regular Contest stops on cancellation or a tie with no pending dice")
		targets, spellAction.gurpsactions[1].contestmode = {a,b}, ""
		seq.start(spellAction)
		local openingA, openingB = nextEntry(), nextEntry()
		openingB.processCancel()
		openingB.processOK() -- a stale callback cannot revive a cancelled opening
		openingA.processOK()
		flush()
		assert(#entries == 1)
		ActionsManager.roll = throw
		nextEntry().processOK()
		flush()
		local survivor = step("effect",pc)
		assert(survivor.targets[1] == a and EffectManager.decodeEffect(survivor.roll).nDuration == 2)
		flush()
		assert(#entries == 0 and reports == 3)
		idle()
		ActionsManager.roll = nativeRoll
		print("PASS cancelling one manual contest opener leaves the other opponent and sequence intact")
		local oldDialog, oldFind = DialogManager.openDialog, Interface.findWindow
		DialogManager.openDialog = function(_, data) PromptManager.answer(data.sId, true) end
		Interface.findWindow = noop
		Session.IsHost, Session.UserName = false, "Pat"
		targets = {a}
		seq.start(spellAction)
		local cancelled = nextEntry()
		cancelled.processCancel()
		cancelled.processOK()
		Session.IsHost, Session.UserName = true, "GM"
		assert(deliver().type == "gurpssequencebegin")
		assert(deliver().sOutcome == "cancel")
		assert(deliver().sOutcome == "success")
		flush()
		assert(#entries == 0)
		idle()
		print("PASS a cancelled player opening retires its host snapshot before late dice arrive")
		Session.IsHost, Session.UserName = false, "Pat"
		local controlled = identities.Pat
		identities.Pat = {DB.getName(pc)}
		local function manualPrompt(id)
			ContestPromptManager.handlePrompt({sId=id, sRoller=pc.path, sRollerCT=pc.ct, sUser="Pat", sRollMode="prompt", sSourceKind="pc",
				sRollerID=AbilitySequenceManager.getCombatantId(pc.ct), sScore="12", sCheck="Will", sOpponent="Mage"})
			return nextEntry()
		end
		manualPrompt("player-cancel").processCancel()
		assert(#outgoing == 1 and table.remove(outgoing, 1).msg.sPass == "1")
		local obsolete = manualPrompt("taken-over")
		PromptManager.handleWithdraw({sId="taken-over"})
		obsolete.processOK()
		idle()
		manualPrompt("player-ok").processOK()
		local reply = table.remove(outgoing, 1).msg
		assert(reply.type == ContestPromptManager.REPLY and reply.sId == "player-ok" and reply.sDice == "333")
		Session.IsHost, Session.UserName = true, "GM"
		DialogManager.openDialog, Interface.findWindow = oldDialog, oldFind
		identities.Pat = controlled
		flush()
		idle()
		print("PASS manual player dice send three faces, cancellation passes and withdrawn prompts cannot submit")
		ChatManager.createBaseMessage, Comm.deliverChatMessage, ActorManager.resolveDisplayName = oldMessage, oldSend, oldDisplay
		spellAction.gurpsactions, targets = savedSteps, savedTargets
		print("PASS manual contest response cancellation and resubmission on a new use with native dice entries")
	end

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
	for cycle=1,(stressTest and 100 or 1) do
		for _,change in ipairs({"unchanged", "same path", "new path"}) do
			for _,mode in ipairs({"OK", "cancel", "roll", "delete", "delayed delete"}) do
				for _,tag in ipairs({"[SELF]", "[SELF TO TARGETS]"}) do
					checkHandoff(mode, tag, change)
				end
			end
		end
	end
	if stressTest then print("PASS 3000 action handoffs") end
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
			assert(step("gain", pc).targets[1] == b)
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
		assert(pool.resource_level == 7 and step("gain", pc).targets[1] == b)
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
		for _,kind in ipairs({"gain", "effect"}) do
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
	assert(step("gain", pc).targets[1] == b)
	flush()
	assert(seen == 2)
	idle()
	GameManager.removeEventFunction("onActionPostTargeting", filter)
	targets = {b}
end
print("PASS linked completion tracks the targets that CoreRPG's targeting callbacks keep")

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
assert(step("gain", pc).targets[1] == b)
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
assert(result.sTotal == "8" and result.sTarget == "13")
for _,change in ipairs({
	{sTotal="2"}, {sTotal="19"}, {sTotal="8.5"}, {sTarget=""}, {sTarget="13.5"}, {sOutcome="failure"},
	{sOutcome="cancel", sUser="Other"}, {sOutcome="cancel", sTargets="wrong"}, {sOutcome="cancel", sSettings="wrong"},
}) do
	local invalid = UtilityManager.copyDeep(result)
	for key,value in pairs(change) do invalid[key] = value end
	seq.handleResult(invalid)
	assert(not core.peekActorActionQueueData(pc) and #thrown == 0)
end
local wrong = UtilityManager.copyDeep(result)
wrong.sUser = "Other"
seq.handleResult(wrong)
assert(#outgoing == 2)
deliver()
deliver()
seq.handleResult(result)
assert(pool.resource_level == 7 and #thrown == 1)
assert(currentContext().tOpening.nMOS == 5 and currentContext().sUse == result.sUse)
step("gain", pc)
flush()
assert(currentContext().tOpening.nMOS == 5)
step("effect", pc)
flush()
idle()
print("PASS player margins survive host validation, malformed results, unrelated and late replies")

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
assert(step("gain", pc).roll.bSecret)
flush()
assert(step("effect", pc).roll.bSecret)
flush()
assert(fatigue == 0 and pool.resource_level == 7)
idle()
print("PASS secret sequences keep every linked roll secret")

do
	local isOption = OptionsManager.isOption
	local action = node(pc.path .. ".combat.actionlist.id-potion", {name="Potion", parent=pc, gurpsactions={
		{path="id-1", type="gain", expression="1 HP", seqtarget="self"},
		{path="id-2", type="gain", expression="2 HP", seqtarget="self"}}})
	for _,case in ipairs({{"the GM", false, true}, {"a player with the dice tower on", true, true}, {"a player with the dice tower off", false, false}}) do
		OptionsManager.isOption = function(k, v) return case[2] and k == "TBOX" and v == "on" end
		if case[1] ~= "the GM" then Session.IsHost, Session.UserName = false, "Pat" end
		seq.start(action)
		Session.IsHost, Session.UserName = true, "GM"
		flush()
		for _ = 1,2 do
			assert((step("gain", pc).roll.bSecret or false) == case[3], "wrong privacy when Ctrl is held by " .. case[1])
			flush()
		end
		idle()
	end
	OptionsManager.isOption = isOption
	print("PASS a player's Ctrl hides a sequence without an opening roll only while the dice tower is on")
end

Input.isControlPressed = no
a.owner = nil
local damage = {path = "id-0", type = "damage", expression = "1d burn", condition = "success"}
spellAction.gurpsactions = {damage, effect}
local disabled = 0
DisabledRollManager.outputNotice = function() disabled = disabled + 1 end
EffectQueryManagerGURPS4e.getEffectComps = function(_, tag)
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
EffectQueryManagerGURPS4e.getEffectComps = function() return {} end
seq.start(spellAction)
step("ability", pc, 7)
flush()
assert(step("damage", pc).roll.sDamageType == "burn")
flush()
step("effect", pc)
flush()
idle()
print("PASS disabled linked rolls do not block later actions")

useSteps({heal, {path = "id-5", type = "gain", expression = "3 FP", condition = "success"}, {path = "id-6", type = "effect", expression = "Done", condition = "success"}}, "self")
seq.start(spellAction)
step("ability", pc, 9)
flush()
assert(step("gain", pc).targets[1] == pc)
flush()
assert(#thrown == 1, "self-targeted step was advanced twice")
step("gain", pc)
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
assert(step("gain", pc).roll.nMod == 2)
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

do
	ModifierStack.addSlot("Next attack", 4)
	ActionDamage.performOngoingRoll(a, "1d-1 burn", "On Fire")
	ActionDamage.performOngoingRoll(a, "2 burn", "Acid")
	assert(#thrown == 2 and ModifierStack.getSum() == 4, "damage from an effect emptied the modifier box")
	for _,mod in ipairs({-1, 2}) do
		local hit = table.remove(thrown, 1)
		assert(hit.actor == nil and #hit.targets == 1 and hit.targets[1] == a)
		assert(hit.roll.nMod == mod and hit.roll.sDesc == "[DAMAGE]", "damage from an effect took the modifier box: " .. hit.roll.nMod)
	end
	targets = {a}
	ActionDamage.performRoll(nil, pc, "Sword", "", "1d-1 burn")
	assert(ModifierStack.getSum() == 0 and table.remove(thrown, 1).roll.nMod == 3, "damage rolled by hand uses the box")
	idle()
	print("PASS damage from an effect leaves the modifier box for the next roll")
end

heal.expression = "2 HP"
local blocked = "SPELL"
EffectQueryManagerGURPS4e.getEffectComps = function(_, tag, _, _, extra)
	if tag == blocked then
		assert(extra.bIgnoreExpire)
		return {{bDisabled = true}}
	end
	return {}
end
local before = disabled
local notice, skipped = DisabledRollManager.outputNotice
DisabledRollManager.outputNotice = function(actor, target, roll, ...)
	skipped = roll
	notice(actor, target, roll, ...)
end
seq.start(spellAction)
DisabledRollManager.outputNotice = notice
assert(disabled == before + 1 and pool.resource_level == 7)
assert(skipped.sGurpsUse)
skipped.nTotal = 8
seq.onCheck(pc, skipped)
idle()
print("PASS disabled checks retire the opening and ignore late dice")

do
	local checkDisabled, cancel = DisabledRollManager.isRollDisabled, seq.cancelOpening
	local roll = {sType="ability", sGurpsUse="split"}
	local cancellations = 0
	DisabledRollManager.isRollDisabled = function(_, _, target) return target == a end
	seq.cancelOpening = function(actor, opening)
		assert(actor == pc and opening == roll)
		cancellations = cancellations + 1
	end
	local groups = DisabledRollManager.groupTargetsByEnabledRolls(pc, {{a},{b}}, {roll})
	assert(#groups == 1 and groups[1].tGroups[1][1] == b and cancellations == 0)
	assert(#DisabledRollManager.removeDisabledRolls(pc, {roll}, {a}) == 0 and cancellations == 1)
	DisabledRollManager.isRollDisabled, seq.cancelOpening = checkDisabled, cancel
	print("PASS filtering keeps an opening usable for surviving targets and cancels a disabled tower roll")
end


-- A no-dice effect resolves before CoreRPG flushes delayed changes.
blocked = nil
spellAction.gurpsactions = {effect, {path = "id-5", type = "gain", expression = "1d FP", condition = "success"}}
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
step("gain", pc)
flush()
idle()
print("PASS synchronous effects wait for native delayed updates")

ActionsManager.roll = throw
useSteps({heal})
seq.start(spellAction)
step("ability", pc, 9)
flush()
assert(step("gain",pc).targets[1] == a and pool.resource_level == 7)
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
assert(step("gain",pc).targets[1] == pc)
flush()
idle()
print("PASS self-target validation rejects altered targets")

useSteps({heal})
a.owner = "Player"
OptionsManager.isOption = function(k, v) return k == "REVL" and v == "off" end
seq.start(spellAction)
step("ability", pc, 10)
flush()
assert(step("gain", pc).roll.bSecret)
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
	flush()
	assert(not step("gain", pc).roll.bSecret)
	flush()
	assert(not step("effect", pc).roll.bSecret)
	flush()
	idle()
	OptionsManager.isOption = no

	a.owner = nil
	local casterCT = records[pc.ct]
	for _,hideAt in ipairs({"ability", "gain"}) do
		seq.start(spellAction)
		casterCT.hidden = hideAt == "ability"
		step("ability", pc, 9)
		flush()
		assert((thrown[1].roll.bSecret or false) == casterCT.hidden)
		casterCT.hidden = hideAt == "gain"
		step("gain", pc)
		flush()
		assert(step("effect", pc).roll.bSecret)
		casterCT.hidden = nil
		flush()
		idle()
	end
	spellAction.gurpsactions = {heal}
end
print("PASS caster visibility across player casts, waits and queued effects")

-- Follow-up dice belong to whoever started the sequence, though the host throws them all.
do
	local original, savedTargets = spellAction.gurpsactions, targets
	local oldGive, oldDamage, oldDead = PoolManager.give, InjuryManager.queueDamageEntry, ActionInjury.isDead
	local oldBase, oldSend, oldName = ChatManager.createBaseMessage, Comm.deliverChatMessage, ActorManager.resolveDisplayName
	local oldAdd, oldCT = EffectManager.addEffectByTable, ActorManager.hasCT
	local oldTotal = Utility.getDiceTotal
	local messages, private = {}, {}
	ChatManager.createBaseMessage = function() return {text=""} end
	Comm.deliverChatMessage = function(msg) table.insert(messages, msg) end
	ActorManager.resolveDisplayName, ActorManager.hasCT, ActionInjury.isDead = function() return "actor" end, yes, no
	Utility.getDiceTotal = function(dice) return dice.total or 0 end
	PoolManager.give = function(payment) private.gain = payment.bPrivate or false end
	InjuryManager.queueDamageEntry = function(_, _, roll) private.damage = roll.bPrivateResult end
	EffectManager.addEffectByTable = function(_, data) private.effect = data.nGMOnly == 1 end
	results.ability, results.gain, results.damage, results.effect =
		abilityResult, ActionPool.onRoll, ActionDamage.onRoll, ActionEffect.onEffect
	spellAction.gurpsactions = {
		{path="id-1", type="roll", level=11},
		{path="id-2", type="gain", expression="1d HP", seqtarget="self"},
		{path="id-3", type="damage", expression="1d burn", seqtarget="targets"},
		{path="id-4", type="effect", expression="Light", duration=3, seqtarget="self"},
	}
	targets = {a}
	OptionsManager.isOption = function(k, v) return k == "REVL" and v == "off" end
	local function run(player, hideTargetFrom)
		private = {}
		if player then Session.IsHost, Session.UserName = false, "Pat" end
		seq.start(spellAction)
		step("ability", pc, 8)
		Session.IsHost, Session.UserName = true, "GM"
		a.hidden = hideTargetFrom == "opening"
		flush()
		for _,kind in ipairs({"ability", "gain", "damage", "effect"}) do
			local before = #messages
			local target = thrown[1].targets and thrown[1].targets[1]
			-- An effect has no dice, so CoreRPG applies it without a throw.
			if kind ~= "effect" then
				thrown[1].roll = hiddenThrow(pc, target, thrown[1].roll, 4)
			end
			a.hidden = hideTargetFrom ~= nil
			step(kind, pc, 4)
			if kind ~= "effect" then
				assert(#messages == before + 1, kind)
				local revealed = player and (not hideTargetFrom or hideTargetFrom == "second" and kind == "ability")
				assert((messages[#messages].secret or false) == not revealed, kind)
			end
			flush()
		end
		a.hidden = nil
		idle()
		return private
	end
	local shown = run(true)
	assert(shown.gain == false and shown.damage == false and shown.effect == false, "GM dice hid a player's follow-up")
	local dice = run(false)
	assert(dice.gain == true and dice.damage == true, "hidden GM dice leaked")
	assert(dice.effect == false, "hiding the GM's dice hid an effect")
	for _,hidden in ipairs({run(false, "opening"), run(false, "second"), run(true, "opening"), run(true, "second")}) do
		assert(hidden.gain == true and hidden.damage == true and hidden.effect == true, "private follow-up leaked")
	end
	OptionsManager.isOption = no
	results.ability, results.gain, results.damage, results.effect = nil, nil, nil, nil
	EffectManager.addEffectByTable, ActorManager.hasCT, Utility.getDiceTotal = oldAdd, oldCT, oldTotal
	ChatManager.createBaseMessage, Comm.deliverChatMessage, ActorManager.resolveDisplayName = oldBase, oldSend, oldName
	PoolManager.give, InjuryManager.queueDamageEntry, ActionInjury.isDead = oldGive, oldDamage, oldDead
	spellAction.gurpsactions, targets = original, savedTargets
	print("PASS checks, healing, damage and effects follow the player who started the sequence while GM dice are hidden")
end


-- A connected player throws the follow-up dice. The host prepares each roll and applies the result.
do
	local original, savedTargets, savedUsers, savedIdentities = spellAction.gurpsactions, targets, activeUsers, identities.Pat
	local oldGive, oldDamage, oldDead = PoolManager.give, InjuryManager.queueDamageEntry, ActionInjury.isDead
	local oldBase, oldSend, oldName = ChatManager.createBaseMessage, Comm.deliverChatMessage, ActorManager.resolveDisplayName
	local oldTotal = Utility.getDiceTotal
	local log, mods = {}, 0
	ChatManager.createBaseMessage = function() return {text=""} end
	Comm.deliverChatMessage = function(msg) table.insert(log, {"chat", msg}) end
	ActorManager.resolveDisplayName, ActionInjury.isDead = function() return "actor" end, no
	Utility.getDiceTotal = function(dice)
		local total = 0
		for _,die in ipairs(dice) do total = total + (type(die) == "table" and die.value or 0) end
		return total
	end
	PoolManager.give = function(payment) table.insert(log, {"gain", payment.rActor, payment.tParts[1].nTotal, payment.bPrivate or false}) end
	InjuryManager.queueDamageEntry = function(_, actor, roll) table.insert(log, {"damage", actor, roll.nTotal, roll.bPrivateResult}) end
	ActionsManager.registerModHandler("gain", function() mods = mods + 1 end)
	results.ability, results.gain, results.damage = abilityResult, ActionPool.onRoll, ActionDamage.onRoll
	local check = {type="roll", level=11}
	local restore = {type="gain", expression="1d+1 HP", seqtarget="self"}
	local burn = {type="damage", expression="2d burn", seqtarget="targets"}
	local flat = {type="gain", expression="3 HP", seqtarget="self"}

	local function player(fn, ...)
		Session.IsHost, Session.UserName = false, "Pat"
		local result = fn(...)
		Session.IsHost, Session.UserName = true, "GM"
		return result
	end
	local function begin(steps, selected, bSecret)
		log, mods, targets, spellAction.gurpsactions = {}, 0, selected or {a}, {}
		for i,v in ipairs(steps) do
			spellAction.gurpsactions[i] = UtilityManager.copyDeep(v)
			spellAction.gurpsactions[i].path = "id-" .. i
		end
		player(function()
			seq.start(spellAction)
			thrown[1].roll.bSecret = bSecret
			step("ability", pc, 8)
		end)
		log = {}
		flush = function()
			local held = {}
			while #outgoing > 0 do
				if outgoing[1].msg.type:match("^gurpssequence[tdw]") then
					table.insert(held, table.remove(outgoing, 1))
				else
					deliver()
				end
			end
			for _,sent in ipairs(held) do table.insert(outgoing, sent) end
		end
		flush()
	end
	local function take(kind, recipient)
		local sent = table.remove(outgoing, 1)
		assert(sent and sent.msg.type == "gurpssequence" .. kind and sent.recipient == recipient,
			"expected " .. kind .. ", got " .. (sent and sent.msg.type or "nothing"))
		return sent.msg
	end
	local function request()
		local msg = take("throw", "Pat")
		assert(#thrown == 0, "the host also threw the dice")
		return msg
	end
	local function throw(msg)
		return player(function()
			handlers[msg.type](msg)
			local t = table.remove(thrown, 1)
			assert(t and not t.actor and t.roll.sType == "followup" and t.roll.nMod == 0)
			return t.roll
		end)
	end
	local function land(roll, ...)
		for i,value in ipairs({...}) do
			local die = roll.aDice[i]
			roll.aDice[i] = {type = type(die) == "table" and die.type or die or "d6", result = value, value = value}
		end
		player(function() ActionsManager.handleResolution(roll, nil, {}) end)
		local reply = take("dice", "")
		assert(table.remove(outgoing, 1).msg.type == core.OOB_MSGTYPE_ACTION_ROLL_COMPLETE)
		return reply
	end
	local function answer(reply)
		handlers[reply.type](reply)
		flush()
	end
	local function play(...)
		answer(land(throw(request()), ...))
	end
	local function hostStep(kind, total)
		local t = table.remove(thrown, 1)
		assert(t and t.actor == pc and t.roll.sType == kind, "the GM did not take over")
		local roll = t.roll
		roll.aDice = {{type="d6", result=total, value=total}}
		ActionsManager.handleResolution(roll, t.actor, t.targets)
		flush()
		return roll
	end
	local function kinds()
		local s = {}
		for _,v in ipairs(log) do table.insert(s, v[1]) end
		return table.concat(s, " ")
	end
	local function settled()
		assert(#outgoing == 0, outgoing[1] and outgoing[1].msg.type)
		idle()
	end
	local fullFlush = flush

	activeUsers, identities.Pat = {"Pat"}, {"id-1"}
	for _,reveal in ipairs({"on", "off"}) do
		OptionsManager.isOption = function(k, v) return k == "REVL" and v == reveal end
		begin({check, restore, burn, flat})
		local msg = request()
		assert(msg.sKind == "ability" and msg.sDice == "d6,d6,d6" and not msg.sDamageType)
		for field in pairs(msg) do
			assert(("type sId sUser sKind sLabel sDice sFormula sDamageType"):find(field, 1, true), "request leaks " .. field)
		end
		answer(land(throw(msg), 3, 3, 3))
		assert(log[1][2].dice[1].value == 3 and not log[1][2].secret)
		msg = request()
		assert(msg.sKind == "gain" and msg.sDice == "d6")
		answer(land(throw(msg), 5))
		msg = request()
		assert(msg.sKind == "damage" and msg.sDice == "d6,d6" and msg.sDamageType == "burn")
		answer(land(throw(msg), 4, 6))
		assert(#outgoing == 0, "a fixed amount was sent to the player")
		step("gain", pc)
		flush()
		settled()
		assert(kinds() == "chat chat gain chat damage chat gain", kinds())
		assert(log[3][2] == pc and log[3][3] == 6 and log[5][2] == a and log[5][3] == 10 and log[7][3] == 3)
		assert(not log[3][4] and not log[5][4])
	end
	OptionsManager.isOption = no
	print("PASS the player throws each check, heal and damage roll and the GM applies them in chat order")

	do
		local pay = PoolManager.pay
		results.cost = ActionPool.onRoll
		for _,canPay in ipairs({true, false}) do
			PoolManager.pay = function(payment)
				table.insert(log, {"cost", payment.rActor, payment.tParts[1].nTotal, payment.bPrivate or false})
				return canPay
			end
			begin({{path="id-1", type="cost", expression='1d+1 "Mana" then fp', seqtarget="self"}, restore})
			local msg = request()
			assert(msg.sKind == "cost" and msg.sDice == "d6")
			local thrownDice = land(throw(msg), 4)
			answer(thrownDice)
			assert(kinds() == "chat cost" and log[2][2] == pc and log[2][3] == 5 and not log[2][4], kinds())
			if canPay then
				answer(land(throw(request()), 2))
				assert(kinds() == "chat cost chat gain")
			end
			settled()
			handlers[thrownDice.type](thrownDice)
			assert(#log == (canPay and 4 or 2), "replayed dice paid twice")
			settled()
		end
		PoolManager.pay, results.cost = pay, nil
		print("PASS dice thrown by a player pay a cost once and an unpaid cost stops the later steps")
	end

	begin({burn, restore}, {a, b})
	local first, second = request(), request()
	assert(first.sId ~= second.sId)
	local early, late = land(throw(first), 1, 2), land(throw(second), 5, 5)
	answer(late)
	assert(#outgoing == 0 and #thrown == 0, "one target finished the step")
	answer(late)
	for field,bad in pairs({sUser="Jo", sId="stale"}) do
		local wrong = UtilityManager.copyDeep(early)
		wrong[field] = bad
		answer(wrong)
	end
	assert(kinds() == "chat damage" and log[2][2] == b and log[2][3] == 10)
	answer(early)
	assert(log[4][2] == a and log[4][3] == 3)
	play(2)
	settled()
	print("PASS several targets answer in any order and wrong or repeated replies are ignored")

	for _,bad in ipairs({"", "3", "3,7", "0,3", "3,-2", "2.5,3", "3,x", "1,2,3"}) do
		begin({burn})
		local reply = land(throw(request()), 1, 1)
		reply.sDice = bad
		answer(reply)
		take("withdraw", "Pat")
		hostStep("damage", 7)
		assert(kinds() == "chat damage" and log[2][3] == 7)
		settled()
	end
	begin({{type="damage", expression="2dx2 burn", seqtarget="targets"}})
	local formula = request()
	assert(formula.sFormula and not formula.sDice)
	answer(land(throw(formula), 2, 3))
	assert(kinds() == "chat damage")
	settled()
	begin({burn})
	local typed = throw(request())
	typed.sDesc = typed.sDesc .. " [message_manualroll]"
	answer(land(typed, 6, 6))
	assert(log[1][2].text:find("[message_manualroll]", 1, true), "typed dice were not flagged")
	settled()
	print("PASS invalid dice go to the GM, formulas are accepted and typed dice stay flagged")

	local leave = {
		login = function() activeUsers = {} userEvents.onLogin("Pat", false) end,
		identity = function() identities.Pat = {} userEvents.onIdentityActivation("id-1", "Pat", false) end,
		command = function() slash.followup() end,
	}
	for name,fn in pairs(leave) do
		begin({restore, restore})
		assert(mods == 1)
		local roll = throw(request())
		userEvents.onLogin("Jo", false)
		userEvents.onIdentityActivation("id-2", "Pat", false)
		assert(#outgoing == 0 and #thrown == 0)
		fn()
		local withdrawn = take("withdraw", "Pat")
		player(handlers[withdrawn.type], withdrawn)
		assert(not SequenceThrowManager.isRolling(withdrawn.sId) and mods == 1, "takeover applied modifiers again")
		player(function() ActionsManager.handleResolution(roll, nil, {}) end)
		assert(table.remove(outgoing, 1).msg.type == core.OOB_MSGTYPE_ACTION_ROLL_COMPLETE and #outgoing == 0)
		activeUsers, identities.Pat = {"Pat"}, {"id-1"}
		hostStep("gain", 4)
		play(2)
		assert(kinds() == "chat gain chat gain" and log[2][3] == 5 and log[4][3] == 3, name)
		settled()
	end
	warnings = {}
	slash.followup()
	assert(warnings[1] == "gurps_followup_empty")
	print("PASS disconnect, identity loss and /followup reuse the prepared roll, then the player resumes")

	local function manualEntry(roll)
		local entry = setmetatable({submitted=0, super={setData=noop, onClose=noop}}, {__index=_G})
		entry.super.processOK = function() entry.submitted = entry.submitted + 1 entry.closeEntry() end
		entry.self = entry
		setfenv(assert(loadstring(gurpsManualEntry)), entry)()
		entry.closeEntry = function() entry.closed = true entry.onClose() end
		entry.setData(roll, nil, {})
		return entry
	end
	local actions, freed = ActionsManagerGURPS4e, 0
	local discard = actions.discardRollUses
	do
		local discarded = {}
		actions.discardRollUses = function(id) discarded[id] = true end
		manualEntry({sType="ability", sGurpsEffectUse="cancelled"}).closeEntry()
		manualEntry({sType="ability", sGurpsEffectUse="submitted"}).processOK()
		assert(discarded.cancelled and not discarded.submitted)
		actions.discardRollUses = function() freed = freed + 1 end
	end
	begin({restore, burn})
	player(manualEntry(throw(request())).closeEntry)
	answer(take("dice", ""))
	assert(#log == 0 and freed == 1, "a stopped throw kept its effects reserved")
	settled()
	begin({restore})
	local submitted = manualEntry(throw(request()))
	player(submitted.processOK)
	assert(submitted.submitted == 1 and #outgoing == 0, "submitting the dice stopped the sequence")
	leave.command()
	take("withdraw", "Pat")
	hostStep("gain", 2)
	begin({restore})
	submitted = manualEntry(throw(request()))
	leave.command()
	local taken = take("withdraw", "Pat")
	player(handlers[taken.type], taken)
	player(submitted.processOK)
	assert(submitted.closed and submitted.submitted == 0 and #outgoing == 0, "a withdrawn roll was submitted")
	hostStep("gain", 2)
	settled()
	begin({restore, burn})
	local cleared = land(throw(request()), 3)
	core.clearAllActionQueues()
	freed = 0
	answer(cleared)
	assert(#log == 0 and freed == 1, "a cleared throw kept its effects reserved")
	actions.discardRollUses = discard
	settled()
	begin({burn, restore}, {a, b})
	local kept, gone = request(), request()
	removeCT(b)
	answer(land(throw(gone), 1, 1))
	assert(#log == 0)
	node(b.path, b)
	answer(land(throw(kept), 2, 2))
	assert(kinds() == "chat damage" and log[2][2] == a)
	play(1)
	settled()
	print("PASS closing the dice window, /cq and a removed target leave no stray results")

	begin({burn, restore})
	local flying = land(throw(request()), 3, 3)
	a.hidden = true
	answer(flying)
	assert(log[1][2].secret and log[2][4] == true, "a hidden target's result was public")
	assert(hostStep("gain", 2).bSecret and log[4][4] == true)
	a.hidden = nil
	settled()
	begin({burn})
	local pending = request()
	a.hidden = true
	leave.command()
	assert(take("withdraw", "Pat").sId == pending.sId and hostStep("damage", 5).bSecret)
	a.hidden = nil
	settled()
	local oldHold, resume = ConsciousnessManager.holdIfRequired, nil
	ConsciousnessManager.holdIfRequired = function(_, tRolls, fn)
		if tRolls[1].sGurpsStep then resume = fn return true end
	end
	begin({check, burn})
	assert(resume and #outgoing == 0 and #thrown == 0)
	ConsciousnessManager.holdIfRequired = oldHold
	a.hidden = true
	resume()
	assert(#outgoing == 0 and hostStep("ability", 9).bSecret, "a target hidden during a held check reached the player")
	assert(hostStep("damage", 5).bSecret)
	a.hidden = nil
	settled()
	begin({restore}, nil, true)
	assert(hostStep("gain", 2).bSecret)
	settled()
	restore.path, spellAction.gurpsactions = "id-1", {restore}
	seq.start(spellAction)
	step("ability", pc, 8)
	flush()
	hostStep("gain", 2)
	settled()
	print("PASS secret rolls, hidden combatants and sequences the GM starts stay with the GM")

	flush = fullFlush
	ActionsManager.unregisterModHandler("gain")
	results.ability, results.gain, results.damage = nil, nil, nil
	Utility.getDiceTotal, ChatManager.createBaseMessage, Comm.deliverChatMessage = oldTotal, oldBase, oldSend
	ActorManager.resolveDisplayName, ActionInjury.isDead = oldName, oldDead
	PoolManager.give, InjuryManager.queueDamageEntry = oldGive, oldDamage
	spellAction.gurpsactions, targets, activeUsers, identities.Pat = original, savedTargets, savedUsers, savedIdentities
end

-- A previous queue token on a copied roll must not bypass normal modifiers.
OptionsManager.isOption = no
local copied = ActionPool.getRoll("gain", "Restore", "", "2 HP")
local manualResults = 0
results.gain = function(_, target, roll)
	assert(target == a and not roll.sGurpsStep and not roll.sGurpsRecipient and not roll.bGurpsPlayerDice)
	manualResults = manualResults + 1
end
copied.sGurpsStep = "gurpslinked1"
copied.sGurpsRecipient = "old"
copied.bGurpsPlayerDice = true
ModifierStack.setFreeAdjustment(3)
ActionsManager.actionDirect(pc, "gain", {copied}, {{a}})
assert(step("gain", pc).roll.nMod == 5)
assert(manualResults == 1)
results.gain = nil
flush()
assert(ModifierStack.getSum() == 0)
idle()
print("PASS stale queue metadata leaves manual roll handling intact")

pool.min_level, pool.max_level, pool.resource_level = 2, 6, 9
ResourceManager.onResourceChanged({parent = pool})
assert(pool.resource_level == 6 and ResourceManager.getResourceColor(pool) == "008000")
pool.resource_level = -1
ResourceManager.onResourceChanged({parent = pool})
assert(pool.resource_level == 2 and ResourceManager.getResourceColor(pool) == "C11B17")
print("PASS resource limits and colours")

heal.seqtarget = "self"
for _,kind in ipairs({"skill", "spell", "power", "other"}) do
	local parent = node(pc.path .. ".abilities." .. kind .. "list", {parent=pc})
	local ability = node(parent.path .. ".id-5", {parent=parent, name=kind, level=14})
	seq.start(node(ability.path .. ".combataction", {parent=ability, gurpsactions={manual,heal}}))
	local check = step("ability", pc, 7)
	assert(check.roll.sKind == kind:upper())
	flush()
	assert(#thrown == 1 and step("gain",pc).targets[1] == pc)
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
	local restore = {path="id-3", type="gain", expression="2 HP", condition="success"}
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
	assert(step("gain", pc).targets[1] == pc)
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
	local restore = {path="id-2", type="gain", expression="2 HP", condition="success"}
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
	assert(step("gain", pc).targets[1] == pc)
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
	assert(step("gain", pc).targets[1] == pc)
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
	local restore = {path="id-1", type="gain", expression="2 HP"}
	local mark = {path="id-2", type="effect", expression="Focus", seqtarget=""}
	local action = node(pc.path .. ".combat.actionlist.id-inherit", {name="Aid", parent=pc,
		seqtarget="self", gurpsactions={restore, mark}})
	for _,selected in ipairs({{a,b}, {}}) do
		targets = selected
		pressRun(action)
		assert(step("gain", pc).targets[1] == pc)
		flush()
		assert(step("effect", pc).targets[1] == pc)
		flush()
		idle()
	end
	targets, mark.seqtarget = {a,b}, "targets"
	pressRun(action)
	assert(step("gain", pc).targets[1] == pc)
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
	local restore = {path="id-3", type="gain", expression="1 HP", name="Recovery", condition="success"}
	local selfRestore = {path="id-3", type="gain", expression="1 HP", name="Recovery", condition="success", seqtarget="self"}
	local miss = {path="id-4", type="effect", expression="Dazed", condition="failure"}
	local skip = {path="id-5", type="gain", expression="1 FP", condition="manual"}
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
		local early = {path="id-2", type="gain", name="Early", expression="1 HP", steporder=2, seqtarget="self"}
		local late = {path="id-1", type="gain", name="Late", expression="2 HP", steporder=3, seqtarget="self"}
		local ordered = node(pc.path .. ".combat.actionlist.id-order", {parent=pc, gurpsactions={late, check, early}})
		pressRun(ordered)
		assert(step("ability", pc, 8).roll.nTarget == 14)
		flush()
		assert(step("gain", pc).roll.sWeapon == "Early")
		flush()
		assert(step("gain", pc).roll.sWeapon == "Late")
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
		assert(step("gain", pc).roll.sWeapon == "Late")
		flush()
		assert(step("gain", pc).roll.sWeapon == "Early")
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
				assert(step("gain", a).targets[1] == a)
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
		assert(step("gain", a).targets[1] == a)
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
	assert(step("gain",pc).roll.sWeapon == "Recovery")
	step("gain",pc)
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
	assert(step("gain",a).targets[1] == a)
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
	assert(currentContext().sOutcome == "success" and not currentContext().tOpening)
	assert(step("gain",pc).targets[1] == b)
	flush()
	idle()
	-- A manual roll moved into first place must never become an opening check.
	action.gurpsactions = {rollStep(pc, "skilllist", "id-manual", "Manual", 10, {path="id-1", condition="manual"}), restore, miss}
	assert(seq.hasSequence(action))
	seq.start(action)
	assert(not currentContext().tOpening)
	assert(step("gain",pc).targets[1] == b)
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
	step("gain",pc)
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
		gurpsactions={{path="id-1", type="gain", expression="1 HP"}}})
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
	assert(step("gain",pc).targets[1] == a)
	flush()
	idle()
	action.gurpsactions[1].seqtarget = "self"
	RollableManager.getKind({rollable_button_spell=true}).roll(nil, nil, spell, pc)
	step("ability",pc,8)
	flush()
	assert(step("gain",pc).targets[1] == pc)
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
	assert(step("gain",pc).targets[1] == pc)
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
	local restore = {path="id-2", type="gain", expression="2 HP", seqtarget="self"}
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
	assert(#thrown == 1 and step("gain",pc).targets[1] == pc)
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
	for _,kind in ipairs({"damage","gain","effect","effect"}) do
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
	assert(step("gain",pc).targets[1] == pc)
	flush()
	assert(step("effect",pc).targets[1] == pc and pool.resource_level == 7)
	flush()
	idle()
	targets = {b}
	pressRun(action)
	targets = {}
	CombatManager.onDeleteCombatantEvent(b)
	records[b.path] = nil
	CombatManager.onPostDeleteCombatantEvent()
	step("ability", pc, 8)
	flush()
	assert(#thrown > 0, "removing the only target during the opening roll also dropped the Self steps")
	assert(step("gain",pc).targets[1] == pc)
	flush()
	assert(step("effect",pc).targets[1] == pc)
	flush()
	idle()
	node(b.path, b)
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
	assert(step("gain",pc).targets[1] == b)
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
	local saved, targeting, child, recordType = targets, ModifierStack.getTargeting, DB.getChild, ActorManager.getRecordType
	local cost = {path="id-1", type="cost", expression="2 fp", seqtarget="self"}
	local burn = {path="id-2", type="damage", expression="1d burn, 1d cut", seqtarget="self"}
	local bless = {path="id-3", type="effect", expression="Blessed; DEF: +2", seqtarget="self"}
	local heal = {path="id-4", type="gain", expression="1 hp", seqtarget="targets"}
	local steps = {cost, burn, bless, heal}
	local action = node(pc.path .. ".combat.actionlist.id-self", {name="Spend", parent=pc, gurpsactions=steps})
	DB.getChild = function(v, key) return key == "..." and action or child(v, key) end
	ActorManager.getRecordType = function() return "charsheet" end
	targets = {a, b}
	for _,selecting in ipairs({yes, no}) do
		ModifierStack.getTargeting = selecting
		for _,v in ipairs(steps) do
			local drag = newDragData()
			PowerActionManagerCore.performAction(drag, v)
			assert(#thrown == 0, "a drag rolled before it was dropped")
			for _,use in ipairs({
				{"the hotkey bar", ActionsManager.actionHotkey, v == heal and (selecting() and {a, b} or {}) or {pc}},
				{"chat", ActionsManager.actionDrop, v == heal and (selecting() and {a, b} or {}) or {pc}},
				{"a combatant", function() ActionsManager.actionDrop(drag, b) end, {b}},
			}) do
				use[2](drag)
				local rolls = v == burn and 2 or math.max(#use[3], 1)
				assert(#thrown == rolls, v.type .. " from " .. use[1] .. " made " .. #thrown .. " rolls")
				for i = 1, rolls do
					local got = table.remove(thrown, 1).targets
					assert(#got <= 1 and got[1] == (v == heal and use[3][i] or use[3][1]),
						v.type .. " from " .. use[1] .. " went to " .. (got[1] and got[1].path or "nobody"))
				end
			end
		end
	end
	idle()
	targets, ModifierStack.getTargeting, DB.getChild, ActorManager.getRecordType = saved, targeting, child, recordType
	print("PASS Self steps used from chat or the hotkey bar stay on the actor and only a drop on a combatant redirects them")
end
do
	local saved = targets
	local ability = node(list.path .. ".id-85", {parent=list, name="Bind", level=13})
	local action = node(ability.path .. ".combataction", {parent=ability, showincombat=1})
	local check = rollStep(pc, "skilllist", "id-bind", "Bind check", 11, {path="id-1", seqtarget="targets", condition="success"})
	local mark = {path="id-2", type="effect", expression="Marked", condition="success"}
	local restore = {path="id-3", type="gain", expression="1 HP", condition="failure"}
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
	assert(step("gain",pc).targets[1] == a)
	assert(step("gain",pc).targets[1] == b)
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
	local oldMessage, oldOutput, oldGive, oldDamage = actions.createActionMessage, actions.outputRollMessage, PoolManager.give, injury.queueDamageEntry
	local oldDisplay, oldDead, oldTotal = ActorManager.getDisplayName, ActionInjury.isDead, Utility.getDiceTotal
	local recipients, oldIdentity = {}, ChatIdentityManager
	ChatIdentityManager = {getActorAsset = noop, getDiceTowerAsset = noop}
	Input.isControlPressed, Comm.addChatMessage = yes, noop
	OptionsManager.isOption = function(k, v) return k == "TBOX" and v == "on" end
	actions.createActionMessage = function() return {text="test"} end
	actions.outputRollMessage = noop
	ActorManager.getDisplayName, ActionInjury.isDead = identity, no
	Utility.getDiceTotal = function(dice) return #dice > 0 and 2 or 0 end
	PoolManager.give = function(payment) table.insert(recipients, payment.rActor) end
	injury.queueDamageEntry = function(_, target) table.insert(recipients, target) end
	results.gain, results.damage = ActionPool.onRoll, ActionDamage.onRoll
	local oldApply, oldCT, oldFaction = EffectManager.addEffectByTable, ActorManager.hasCT, ActorManager.isFaction
	ActorManager.hasCT, ActorManager.isFaction = yes, yes
	local appliedEffect
	EffectManager.addEffectByTable = function(target, data)
		table.insert(recipients, target)
		appliedEffect = data
	end
	results.effect = ActionEffect.onEffect
	local tRolls = {
		gain = {ActionPool.getRoll("gain", "Restore", "", "2 HP")},
		damage = ActionDamage.getRolls(pc, "Restore", "", "1d burn"),
		effect = {ActionEffect.getRoll(pc, {sName = "DX: 2", nDuration = 3}, {})},
	}
	for _,kind in ipairs({"gain", "damage", "effect"}) do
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
	local child, recordType = DB.getChild, ActorManager.getRecordType
	local steps = {
		{path="id-1", type="gain", expression="2 HP", seqtarget="self"},
		{path="id-2", type="damage", expression="1d burn, 1d cut", seqtarget="self"},
		{path="id-3", type="effect", expression="DX: 2", seqtarget="self"},
	}
	local dropped = node(pc.path .. ".combat.actionlist.id-tower", {name="Restore", parent=pc, gurpsactions=steps})
	DB.getChild = function(v, key) return key == "..." and dropped or child(v, key) end
	ActorManager.getRecordType = function() return "charsheet" end
	DiceTowerManager.registerControl({setIcon = noop, setVisible = noop, window = {}})
	for _,v in ipairs(steps) do
		Session.IsHost, recipients = false, {}
		local drag = newDragData()
		PowerActionManagerCore.performAction(drag, v)
		DiceTowerManager.onDrop(drag)
		Session.IsHost = true
		local parts = #outgoing
		assert(parts == (v.type == "damage" and 2 or 1))
		for _ = 1, parts do DiceTowerManager.handleDiceTower(table.remove(outgoing, 1).msg) end
		for _ = 1, parts do step(v.type, pc) end
		flush()
		assert(#recipients == parts and recipients[1] == pc and recipients[parts] == pc, v.type .. " dropped on the tower lost its Self recipient")
		idle()
	end
	assert(appliedEffect.sName == "DX: 2", "the tower changed the dropped effect to " .. appliedEffect.sName)
	DiceTowerManager.registerControl(nil)
	DB.getChild, ActorManager.getRecordType = child, recordType
	EffectManager.addEffectByTable, ActorManager.hasCT, ActorManager.isFaction = oldApply, oldCT, oldFaction
	Input.isControlPressed, OptionsManager.isOption, Comm.addChatMessage = oldControl, oldOption, oldAdd
	actions.createActionMessage, actions.outputRollMessage, PoolManager.give, injury.queueDamageEntry = oldMessage, oldOutput, oldGive, oldDamage
	ActorManager.getDisplayName, ActionInjury.isDead, Utility.getDiceTotal = oldDisplay, oldDead, oldTotal
	ChatIdentityManager = oldIdentity
	results.gain, results.damage, results.effect = nil, nil, nil
	print("PASS secret Self steps sent through or dropped on the dice tower keep the acting character as recipient")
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
			{path="id-2", type="gain", expression="1 HP", condition="success", seqtarget="self"}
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
		local result = step("gain", pc)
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
			assert(step("gain", pc).targets[1] == pc)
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
			assert(step("gain", pc).targets[1] == b)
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
	ActionInjury.getRollMode = function() return ActionInjury.MODE_MANUAL end
	cm.getActiveEffect = function() if due then return {} end end
	cm.getRollModifier = function() return 0 end
	InjuryRollPendingManager.getPendingNodes = function(actor, kind)
		assert(actor == pc and kind == "consciousness")
		requests = requests + 1
		return {pending}
	end
	InjuryRollPendingManager.findPendingNode = function(path) return path == pending.path and pending end
	OptionsManager.isOption = function(k,v) return afterAction and k == "CONSCROLL" and v == "after" end
	do
		local perform, held = ActionsManagerGURPS4e.performAction
		ActionsManagerGURPS4e.performAction = function(drag, actor, roll)
			held = roll
			return perform(drag, actor, roll)
		end
		local opening = node(pc.path .. ".combat.actionlist.id-opening", {parent=pc, gurpsactions={
			{path="id-1", type="roll", level=12}, {path="id-2", type="gain", expression="2 HP", seqtarget="self"}}})
		due = true
		seq.start(opening)
		ActionsManagerGURPS4e.performAction = perform
		assert(requests == 1 and held.sGurpsUse and #thrown == 0)
		due = false
		cm.resolveWaiter(pc, false)
		held.nTotal = 9
		seq.onCheck(pc, held)
		idle()
		print("PASS a failed consciousness hold retires the pending opening before a late result")
	end
	local check = rollStep(pc, "skilllist", "id-held", "Focus", 12, {path="id-2"})
	local action = node(pc.path .. ".combat.actionlist.id-held", {parent=pc, name="Recover", gurpsactions={
		{path="id-1", type="gain", expression="1d HP"}, check, {path="id-3", type="effect", expression="Done"}}})
	local nextAction = node(pc.path .. ".combat.actionlist.id-next", {parent=pc, name="Next",
		gurpsactions={{path="id-1", type="gain", expression="3 FP"}}})
	local function start()
		targets, due, requests = {a}, true, 0
		seq.start(action)
		assert(step("gain", pc).targets[1] == a)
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
				gurpsactions={{path="id-1", type="gain", expression="1 HP", seqtarget="self"}}})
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
		assert(#thrown == 1 and step("gain", pc).roll.sPools == "FP", "expected only the next surviving use")
		flush()
		idle()
	end
	print("PASS failed, removed and deleted consciousness holds retire only the affected sequence")

	start()
	core.dequeueActorActionQueueData(pc)
	due = false
	seq.start(nextAction)
	cm.resolveWaiter(pc, true)
	assert(#thrown == 1 and step("gain", pc).roll.sPools == "FP")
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

do
	local injury, resourceList = InjuryManager, pc["traits.resourcelist"]
	local saved = {injury.getPoolLevels, injury.applyPayment, injury.applyHealing, injury.applyInjury, EffectManager.message,
		ActionInjury.isDead, ActionInjury.deliverMessage, ActionsManagerGURPS4e.outputRollMessage, ActionsManagerGURPS4e.createActionMessage}
	local levels, notices, chat = {}, {}, {}
	local stone1, stone2 = {name="Powerstone1", max_level=5}, {name="Powerstone2", max_level=5}
	pc["traits.resourcelist"] = {stone1, stone2}
	injury.getPoolLevels = function(actor, name)
		if levels[actor][name] then return levels[actor][name], name == "CP" and math.huge or 10, name ~= "CP" end
	end
	injury.applyPayment = function(actor, name, n) levels[actor][name] = levels[actor][name] - n end
	injury.applyHealing = function(actor, name, n) levels[actor][name] = levels[actor][name] + n end
	injury.applyInjury = function(_, actor, name, n) assert(name == "CP"); levels[actor][name] = levels[actor][name] + n end
	EffectManager.message = function(text, actor, private) table.insert(notices, {text=text, actor=actor, private=private or false}) end
	ActionInjury.isDead = function(actor) return actor.dead end
	ActionInjury.deliverMessage = function(actor, text) table.insert(notices, {text=text, actor=actor}) end
	ActionsManagerGURPS4e.createActionMessage = function(_, roll) return {text=roll.sDesc, secret=roll.bSecret} end
	ActionsManagerGURPS4e.outputRollMessage = function(_, message) table.insert(chat, message.text) end
	Utility.getDiceTotal = function() return 0 end
	results.cost, results.gain = ActionPool.onRoll, ActionPool.onRoll
	local displayName = ActorManager.resolveDisplayName
	ActorManager.resolveDisplayName = function(actor) return actor.path end
	targets = {a, b}
	local function reset()
		stone1.resource_level, stone2.resource_level = 3, 1
		levels = {[pc]={HP=10, FP=10, CP=0}, [a]={HP=2, FP=1, CP=6}, [b]={HP=9, FP=10, CP=1}}
		notices, chat = {}, {}
	end
	local function run(...)
		reset()
		local list = {}
		for i,v in ipairs({...}) do
			list[i] = {path="id-" .. i, type=v[1], expression=v[2], seqtarget=v[3] or "self", condition=v[4]}
		end
		seq.start(node(pc.path .. ".combat.actionlist.id-pools", {name="Cast", parent=pc, gurpsactions=list}))
	end

	run({"cost", '5 "Powerstone1" then "Powerstone2" then fp'})
	step("cost", pc)
	flush()
	idle()
	assert(stone1.resource_level == 0 and stone2.resource_level == 0 and levels[pc].FP == 9)
	assert(chat[1] == '[COST]\nCast: 5 "Powerstone1" then "Powerstone2" then fp', chat[1])
	run({"gain", '9 "Powerstone1" then "Powerstone2" then fp'})
	step("gain", pc)
	assert(stone1.resource_level == 5 and stone2.resource_level == 5 and levels[pc].FP == 10)
	flush()
	idle()
	run({"cost", '1d-3 "Powerstone1"'}, {"effect", "Done"})
	step("cost", pc, 1)
	assert(stone1.resource_level == 3 and chat[1]:find("pool_message_none_cost", 1, true) and step("effect", pc))
	flush()
	idle()
	print("PASS a Cost step empties pools in order, a Gain step fills them in order and a cost of nothing counts as paid")

	run({"cost", '5 "Powerstone1" then "Powerstone2"'}, {"effect", "Done"})
	seq.start(node(pc.path .. ".combat.actionlist.id-next", {name="Next", parent=pc, gurpsactions={{path="id-1", type="gain", expression="1 fp", seqtarget="self"}}}))
	step("cost", pc)
	assert(stone1.resource_level == 3 and stone2.resource_level == 1 and #notices == 1)
	assert(#thrown == 1 and step("gain", pc).roll.sWeapon == "Next", "an unpaid cost reached the next action")
	flush()
	idle()
	run({"cost", "4 cp", "targets"}, {"effect", "Thrown", "targets"})
	step("cost", pc)
	assert(#thrown == 1, "the targets were not charged one at a time")
	step("cost", pc)
	assert(levels[a].CP == 2 and levels[b].CP == 1 and step("effect", pc))
	flush()
	idle()
	run({"cost", "7 cp", "targets"}, {"effect", "Thrown", "targets"})
	step("cost", pc)
	step("cost", pc)
	assert(levels[a].CP == 6 and levels[b].CP == 1 and #notices == 2)
	flush()
	idle()
	print("PASS an unpaid cost takes nothing and skips the later steps unless another target paid")

	local opening = {path="id-1", type="roll", level=12}
	for _,total in ipairs({9, 15}) do
		reset()
		seq.start(node(pc.path .. ".combat.actionlist.id-when", {name="When", parent=pc, gurpsactions={opening,
			{path="id-2", type="cost", expression="5 fp", seqtarget="self", condition="success"},
			{path="id-3", type="cost", expression="1 fp", seqtarget="self", condition="failure"},
			{path="id-4", type="cost", expression="2 fp", seqtarget="self"},
			{path="id-5", type="cost", expression="3 fp", seqtarget="self", condition="tie"},
			{path="id-6", type="cost", expression="3 fp", seqtarget="self", condition="manual"}}}))
		step("ability", pc, total)
		flush()
		step("cost", pc)
		step("cost", pc)
		flush()
	idle()
		assert(levels[pc].FP == (total == 9 and 3 or 7))
	end
	print("PASS Cost steps run on Always, Success and Failure only when they should and never on Tie or Manual here")

	reset()
	a.dead = true
	assert(not ActionPool.apply(pc, a, "gain", 2, "hp", "Cast", false) and levels[a].HP == 2 and #notices == 1)
	a.dead = nil
	a.hidden = true
	assert(not ActionPool.apply(pc, a, "cost", 9, "cp", "Cast", false) and notices[2].private)
	a.hidden = nil
	assert(not ActionPool.apply(pc, b, "cost", 9, "cp", "Cast", false) and not notices[3].private)
	assert(not ActionPool.apply(pc, b, "cost", 9, "cp", "Cast", true) and notices[4].private)
	local function poolMessage()
		local id = seq.getCombatantId(ActorManager.getCTNodeName(pc))
		return {type="applypool", sUser="Pat", sRequestID=RequestManager.nextId(), sSourceID=id, sTargetID=id,
			sSourceNode=pc.path, sTargetNode=pc.path, sKind="cost", nTotal="2", sPools="fp", sLabel="Cast", sPrivateResult="0"}
	end
	for _,change in ipairs({{"sSourceNode", "gone"}, {"sUser", "Lee"}, {"sRequestID", ""}, {"sTargetID", "retired"}, {"nTotal", "1.2"}, {"nTotal", "-3"}, {"nTotal", "nan"}, {"nTotal", "1e999"}, {"nTotal", "x"}, {"sPools", "mana"}, {"sPools", ""}, {"sPools", "fp on start"}, {"sKind", "damage"}, {"sTargetNode", "gone"}}) do
		local message = poolMessage()
		message[change[1]] = change[2]
		reset()
		handlers.applypool(message)
		assert(levels[pc].FP == 10, change[1] .. " " .. change[2])
	end
	Session.IsHost = false
	local message = poolMessage()
	handlers.applypool(message)
	assert(levels[pc].FP == 10)
	Session.IsHost = true
	handlers.applypool(message)
	handlers.applypool(message)
	assert(levels[pc].FP == 8, "manual cost must apply exactly once")
	print("PASS pool changes stay private with hidden combatants and invalid or misdirected messages change nothing")

	assert(not ActionPool.getRoll("gain", "New", "", "2"), "a gain names its pool")

	injury.getPoolLevels, injury.applyPayment, injury.applyHealing, injury.applyInjury, EffectManager.message,
		ActionInjury.isDead, ActionInjury.deliverMessage, ActionsManagerGURPS4e.outputRollMessage, ActionsManagerGURPS4e.createActionMessage = unpack(saved)
	pc["traits.resourcelist"], results.cost, results.gain = resourceList, nil, nil
	ActorManager.resolveDisplayName = displayName
end
