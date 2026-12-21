-- Stand-ins for the FG desktop and database. Keep CoreRPG's callback lists intact.
local function noop() end
Session = { IsHost = true }
DB = { addHandler = noop }
OptionsManager = { registerButton = noop }
ImageDeathMarkerData = { registerDefaultSets = noop }
ActorCommonManager = { setRecordTypeSpaceReachCallback = noop }
CombatRecordManager = { addStandardVehicleCombatRecordType = noop, setRecordTypePostAddCallback = noop }
ActorManager = { resolveActor = function(v) return v end }

-- Reproduce host registration in base.xml order and count actual pre-delete callbacks.
GameSystem.registerStandardDeathMarkersGURPS()
ActorManagerGURPS4e.onInit()
CombatManagerGURPS4e.initTurnOrderSync = noop
CombatManagerGURPS4e.initSizeSync = noop
CombatManagerGURPS4e.initVehicleSync = noop
CombatManagerGURPS4e.onInit()
ImageDeathMarkerManager.loadSettings = noop
ImageDeathMarkerManager.onTabletopInit()
local stamps = 0
ImageDeathMarkerManager.addMarker = function() stamps = stamps + 1 end
ActionInjury.isDown = function(actor) return actor.down end
GameManager.setFunction("onActorGetHealthStatus", function() return 0, "Healthy" end)
CombatManager.onPreDeleteCombatantEvent({ down = false })
assert(stamps == 0, "healthy actor received a death marker")
CombatManager.onPreDeleteCombatantEvent({ down = true })
assert(stamps == 1, "expected one death marker, got " .. stamps)
print("PASS death marker registration")

local actor = { ["attributes.health"] = 12 }
DB.getValue = function(node, field, default) return node[field] or default end
DB.findNode = function() return nil end
ActorManager.getCreatureNode = function(v) return v end
ActorManager.getCTNode = function(v) return v end
ActorManager.isPC = function() return true end
CombatManager.isCTHidden = function() return false end
OptionsManager.isOption = function() return false end

-- All builders must allocate independent dice and retain their specialised fields.
ActionAbility.onInit()
ActionDefense.onInit()
local skill = ActionAbility.getRoll("SKILL", "Tracking", "13*", "skill.id", "Per")
local defense = ActionDefense.getRoll("block", 11)
local death = ActionInjury.getRoll(actor, "death", -2, "torso", false, true)
local melee = ActionMelee.getRoll(actor, "mode.id")
local reaction = ActionReaction.getRoll()
assert(defense.sDesc == "[BLOCK]" and defense.nTarget == 11)
assert(death.nMod == -2 and death.sKind == "death" and death.nTarget == 12)
assert(death.sLocation == "torso" and death.sHidden == "1" and death.bSecret)
assert(melee.sNode == "mode.id" and melee.sDesc == "[MELEE]")
assert(reaction.sDesc == "[REACTION]" and reaction.nTarget == nil)
for _,roll in ipairs({ skill, defense, death, melee, reaction }) do
	assert(table.concat(roll.aDice, ",") == "d6,d6,d6")
	roll.aDice[1] = "changed"
end
ActionsManagerGURPS4e.prepareRollTarget(skill)
assert(skill.nTarget == 13 and skill.sTargetText == "13*")
local apply = ActionsManagerGURPS4e.applyEffectModifiers
local queries = 0
ActionsManagerGURPS4e.applyEffectModifiers = function(_, _, _, tags, descriptors)
	assert(tags[2] == "SKILL" and descriptors[2] == "Tracking" and descriptors[3] == "Per")
	queries = queries + 1
end
skill.sDesc = "[OTHER] text added by an extension"
ActionAbility.applyEffects(actor, nil, skill)
skill.sKind, skill.sDesc = nil, "[SKILL] old hotkey"
ActionAbility.applyEffects(actor, nil, skill)
skill.sKind = ""
ActionAbility.applyEffects(actor, nil, skill)
assert(queries == 3)
ActionsManagerGURPS4e.applyEffectModifiers = apply
print("PASS roll construction, ability metadata and legacy descriptions")

-- Check both the literal legacy labels and the new names through Core's group lookup.
EffectQueryManager.onInit()
EffectManagerGURPS4e.registerEffectQueries()
EffectManagerGURPS4e.registerConditionGroups()
local active
DB.getChildCount = function() return 0 end
ActorEffectManager = { getEffectsData = function()
	return { { sLabel = active, nActive = 1, node = {} } }
end }
local expire = EffectManager.applyEffectExpiration
EffectManager.applyEffectExpiration = function() error("condition query spent an effect") end
for alias, members in pairs(DataCommon.conditionaliases) do
	active = alias:lower()
	assert(EffectManagerGURPS4e.onConditionCheck(actor, alias:upper()))
	for _,name in ipairs(members) do
		active = name:lower()
		assert(EffectManagerGURPS4e.onConditionCheck(actor, alias:lower()), name)
	end
	active = "unrelated"
	assert(not EffectManagerGURPS4e.onConditionCheck(actor, alias))
end
assert(EffectManagerGURPS4e.getEffectConditionGroups("Fall; Prone").Posture)
assert(not EffectManager.getConditionGroup("Posture"))
local key, name, inverted = EffectQueryManager.checkConditionParse("!All Out Defense (Dodge)")
assert(key == "CONDITION" and name == "All Out Defense (Dodge)" and inverted)
EffectManager.applyEffectExpiration = expire
print("PASS conditional aliases, literal names and posture groups")

local presets = EffectBuilderManager.getPresetItems()
for id,label in pairs({
	bound = "Bound; MOVE: =0; DEF: =0",
	crippled = "Crippled",
	disarmed = "Disarmed",
	flying = "Flying",
	supine = "Supine; ATK: -4 melee; DEF: -3; @ATK: -2 ranged; MOVE: =1",
	surrendered = "Surrendered",
	cover_very_light = "Cover (Very Light); @ATK: -1 ranged",
	cover_light = "Cover (Light); @ATK: -2 ranged",
	cover_medium = "Cover (Medium); @ATK: -3 ranged",
	cover_heavy = "Cover (Heavy); @ATK: -4 ranged",
	cover_full = "Cover (Full); @ATK: disabled",
}) do
	assert(DataCommon.effectpresets[id].sName == label, id)
	local name = EffectManager.parseEffect(label)[1]
	assert(not EffectManagerGURPS4e.hasConditionButton(name), name)
	assert(EffectManagerGURPS4e.isCondition(name) and DataCommon.condcomps[name], name)
	if id:match("^cover_") then
		assert(EffectManagerGURPS4e.getEffectConditionGroups(label).Cover, name)
	elseif id == "supine" then
		assert(EffectManagerGURPS4e.getEffectConditionGroups(label).Posture, name)
	end
	local matches = 0
	for _,item in ipairs(presets) do
		if item.sText == name then
			assert(item.sValue == label, name)
			matches = matches + 1
		end
	end
	assert(matches == 1, name)
end
print("PASS built-in presets, condition checks, groups and token icons")

assert(EffectManagerGURPS4e.isCondition("Consciousness Roll"))
assert(not EffectManagerGURPS4e.hasConditionButton("Consciousness Roll"))
assert(EffectManagerGURPS4e.hasConditionButton("Prone"))
for _,item in ipairs(presets) do
	assert(item.sText ~= "Consciousness Roll")
end
print("PASS Consciousness Roll remains registered without a button or preset")

-- Use real record classifiers. The database node and shortcut path resolve to the same item.
local drops = CharDropManager
local record = {}
local drag = {
	isType = function(s) return s == "shortcut" end,
	getDatabaseNode = function() return record end,
	getShortcutData = function() return record.class, "record.id" end,
}
local function route(label)
	return function(node, source)
		assert(node == actor and source == record)
		return label
	end
end
CombatManager.resolveNode = function(node)
	assert(node == record or node == "record.id")
	return record
end
ItemManager = { handleAnyDrop = function(node, info)
	assert(node == actor and info == drag)
	return "inventory"
end }
CharManager.addTrait = route("trait")
CharManager.addAbility = route("ability")
CharCombatManager.addItem = function(node, source, pc)
	assert(node == actor and source == record and pc == false)
	return "npc item"
end
for _,kind in ipairs({ "skill", "spell", "power", "other" }) do
	record.type = kind:upper()
	assert(drops.handleDrop(actor, drag, kind) == "ability")
	assert(drops.handleDrop(actor, drag, "combat") == nil)
	assert(drops.handleNPCDrop(actor, drag, "abilities", false) == "ability")
end
record.type = "melee ranged"
for _,kind in ipairs({ "combat", "melee", "ranged" }) do
	assert(drops.handleDrop(actor, drag, kind) == "inventory")
end
assert(drops.handleDrop(actor, drag, "defense") == nil)
record.type = "defense"
assert(drops.handleDrop(actor, drag, "defense") == "inventory")
assert(drops.handleNPCDrop(actor, drag, "combat", false) == "npc item")
assert(drops.handleNPCDrop(actor, drag, "combat", true) == true)
assert(drops.handleNPCDrop(actor, drag, "abilities", false) == false)
record.class = "reference_trait"
assert(drops.handleDrop(actor, drag, "traits") == "trait")
assert(drops.handleNPCDrop(actor, drag, "main", false) == true)
drag.isType = function() return false end
assert(drops.handleDrop(actor, drag, "combat") == nil)
assert(drops.handleNPCDrop(actor, drag, "combat", false) == false)
print("PASS PC and NPC record drops")

-- Run the installed actionRoll, targeting, modifier stack and delayed-effect machinery.
-- Stop at the dice boundary and simulate the later response to a consciousness request.
OOBManager = { registerOOBMsgHandler = noop }
Interface = { getString = function(key) return key end }
local cm = ConsciousnessManager
local due, after, pending = false, false, nil
local rolls, disabled, cancelled, previous = {}, {}, {}, 0
ActionsManager.roll = function(_, targets, roll)
	table.insert(rolls, { targets = targets, roll = roll })
end
GameManager.setMultiKeyFunction("onActionPostResolve", "ability", function() previous = previous + 1 end)
local originalActionRoll = ActionsManager.actionRoll
ActionsManagerGURPS4e.onInit()
cm.onInit()
ActionInjury.isCombatant = function() return true end
ActionInjury.isInScope = function() return true end
ActionInjury.getActiveOwner = noop
local consciousnessMode = "prompt"
OptionsManager.getOption = function(k) assert(k=="INJROLLCONSC") return consciousnessMode end
cm.getActiveEffect = function() if due then return {} end end
cm.applyAction = function(_, _, id)
	assert(pending == nil, "duplicate request")
	pending = id
end
OptionsManager.isOption = function(key, value) return key == "CONSCROLL" and value == "after" and after end
DisabledRollManager.outputNotice = function(_, target, roll, secret)
	table.insert(disabled, { target = target, roll = roll, secret = secret })
end
DefenseQueueManager.cancelPendingRoll = function(id)
	if id then table.insert(cancelled, id) end
end
local function mod(_, target, roll)
	if roll.bPreview then
		roll.bDisabled = roll.blocked == true or (target and target.block and target.block == roll.index)
	else
		roll.applied = (roll.applied or 0) + 1
	end
end
ActionsManager.registerModHandler("ability", mod)
ActionsManager.registerModHandler("block", mod)
local function check()
	return ActionAbility.getRoll("ATTRIBUTE", "HT", 12)
end
local function answer(success)
	assert(pending and pending ~= "")
	local id = pending
	pending = nil
	cm.resumeAction(id, success)
	cm.resumeAction(id, success) -- Ignore late duplicate replies.
end

local targeted = 0
GameManager.addEventFunction("onActionPostTargeting", function() targeted = targeted + 1 end)
due = true
ModifierStack.setFreeAdjustment(3)
local blocked = check()
blocked.blocked = true
ActionsManager.performAction(nil, actor, blocked)
assert(targeted == 1)
assert(#disabled == 1 and not pending and #rolls == 0)
assert(ModifierStack.getSum() == 3 and not ModifierManager.isLocked())
assert(not EffectManager.isDelayedUpdate() and not blocked.bPreview)
ActionsManager.performAction(nil, actor, check())
assert(pending and #rolls == 0 and ModifierStack.getSum() == 3)
answer(true)
assert(targeted == 2, "resuming a held roll repeated targeting")
assert(#rolls == 1 and rolls[1].roll.nMod == 3 and rolls[1].roll.applied == 1)
assert(ModifierStack.getSum() == 0 and not ModifierManager.isLocked())
local block = ActionDefense.getRoll("block", 11)
block.sPendingDefense = "pending.id"
ActionsManager.actionDirect(actor, "block", {block}, {{actor}})
answer(false)
assert(#rolls == 1 and #cancelled == 1 and cancelled[1] == "pending.id")

local tower = check()
tower.bTower, tower.bSecret = true, true
ActionsManager.roll(actor, nil, tower)
assert(pending and #rolls == 1)
answer(true)
assert(#rolls == 2 and rolls[2].roll.bTower and rolls[2].roll.bSecret)
after = true
ActionsManager.actionDirect(actor, "ability", {check()})
assert(not pending and #rolls == 3)
GameManager.callMultiKeyFunctionPostLayered("onActionPostResolve", "ability", actor, nil, rolls[3].roll)
assert(previous == 1 and pending == "")
pending, due, after = nil, false, false

local first, second = check(), check()
assert(targeted == 4, "direct tower roll unexpectedly retargeted")
targeted = 0
first.index, second.index = 1, 2
local a, b = {block = 2}, {block = 1}
local observed
local function observe(_, groups)
	assert(#rolls == 3 and #groups == 3, "split dispatched before the extension saw the targets")
	observed = groups
	table.remove(groups, 2)
end
GameManager.addEventFunction("onActionPostTargeting", observe)
ActionsManager.actionDirect(actor, "ability", {first, second}, {{a}, {actor}, {b}})
GameManager.removeEventFunction("onActionPostTargeting", observe)
assert(#observed == 2 and observed[1][1] == a and observed[2][1] == b)
assert(#disabled == 3 and #rolls == 5)
assert(rolls[4].targets[1] == a and rolls[4].roll.index == 1)
assert(rolls[5].targets[1] == b and rolls[5].roll.index == 2)
assert(targeted == 1, "a single action invoked targeting " .. targeted .. " times")
assert(ActionsManager.actionRoll == originalActionRoll)
assert(not ModifierManager.isLocked() and not EffectManager.isDelayedUpdate())
print("PASS disabled rolls, held actions, defense cancellation, dice tower and multi-target groups")

local function redirect(_, groups)
	assert(not pending and groups[1][1] == a)
	groups[1] = {b}
end
due = true
GameManager.addEventFunction("onActionPostTargeting", redirect)
ActionsManager.actionDirect(actor, "ability", {check()}, {{a}})
GameManager.removeEventFunction("onActionPostTargeting", redirect)
answer(true)
assert(rolls[6].targets[1] == b and targeted == 2)
due = false
print("PASS later targeting callbacks can adjust split and held rolls before dispatch")

-- Use Core's control, drop, send and host receive paths. Stand in only for
-- the drag payload and FG's network and JSON services.
do
	local originalDecode = ActionsManager.decodeActionFromDrag
	local originalOption = OptionsManager.isOption
	local originalComm, originalUtility = Comm, Utility
	local originalName = ActorManager.getCreatureNodeName
	local function identity(x) return x end
	Utility = {encodeJSON = identity, decodeJSON = identity}
	ActorManager.getCreatureNodeName = identity
	local messages = {}
	Comm = {deliverOOBMessage = function(msg) table.insert(messages, msg) end}
	OptionsManager.registerCallback = noop
	OptionsManager.isOption = function(k,v) return k == "TBOX" and v == "on" end
	DiceTowerManager.registerControl({setVisible = noop, setIcon = noop, window = {}})
	local data = {getType = function() return "ability" end}
	local payload = {blocked}
	ActionsManager.decodeActionFromDrag = function() return actor, payload, {} end
	due = true
	ModifierStack.setFreeAdjustment(4)
	assert(DiceTowerManager.onDrop(data))
	assert(#messages == 0 and not pending and #disabled == 4 and disabled[4].secret)
	assert(ModifierStack.getSum() == 4 and not blocked.applied)
	payload = {blocked, check()}
	assert(DiceTowerManager.onDrop(data))
	assert(#messages == 1 and #disabled == 5 and not blocked.applied)
	assert(ModifierStack.getSum() == 0 and not ModifierManager.isLocked())
	DiceTowerManager.handleDiceTower(messages[1])
	assert(pending and #rolls == 6)
	answer(true)
	local enabled = rolls[7].roll
	assert(enabled.bTower and enabled.bSecret and enabled.nMod == 4 and enabled.applied == 1)
	due = false
	ActionsManager.decodeActionFromDrag, OptionsManager.isOption = originalDecode, originalOption
	ActorManager.getCreatureNodeName = originalName
	Comm, Utility = originalComm, originalUtility
end
print("PASS native tower drops filter disabled parts before spending modifiers or checking consciousness")

do
	local applyRolls = ActionsManager.applyModifiersToRolls
	ModifierStack.setFreeAdjustment(2)
	ActionsManager.applyModifiersToRolls = function()
		assert(ModifierManager.isLocked() and EffectManager.isDelayedUpdate())
		error("modifier callback failed")
	end
	local ok, err = pcall(ActionsManagerGURPS4e.prepareTowerRolls, actor, {check()}, {})
	ActionsManager.applyModifiersToRolls = applyRolls
	assert(not ok and err:find("modifier callback failed"))
	assert(not ModifierManager.isLocked() and not EffectManager.isDelayedUpdate())
	assert(ModifierStack.getSum() == 2)
	assert(ActionsManagerGURPS4e.prepareTowerRolls(actor, {check()}, {})[1].nMod == 2)
	assert(ModifierStack.getSum() == 0)
	print("PASS modifier errors release CoreRPG locks and preserve the stack for the next roll")
end

-- Cross a skipped initiative entry using CoreRPG's real effect traversal. The stunned
-- actor still needs one recovery request, even though it never becomes active.
local current, stunned, nextActor = {}, {}, {}
CombatManager.getSortedCombatantList = function() return {current, stunned, nextActor} end
active = "Physical Stun; SKIPTURN"
assert(CombatManager.isActorToSkipTurn(stunned))
assert(CombatManager.isActorToSkipTurn({ skip = 1 }))
ActorEffectManager.getEffectsData = function() return {} end
EffectManager.resetPerTurnUses = noop
EffectManager.resetActorPerRoundUses = noop
EffectManager.processActorEffectsExpire = noop
TableManager = { applyOngoingTable = noop }
EffectManager.applyTurnChangeEffect = noop
EffectManagerGURPS4e.incrementCounters = noop
local startConsciousnessTurn = cm.onActorStartTurn
cm.onActorStartTurn = noop
InjuryRollQueueManager.recoverLostRolls = noop
InjuryRollQueueManager.startQueue = noop
InjuryRollPendingManager.removePendingKind = noop
ActionInjury.hasEffect = function(who, name)
	return who == stunned and name == "Physical Stun"
end
local requests = 0
ActionInjury.request = function(who, kind)
	assert(who == stunned and kind == "stun")
	requests = requests + 1
end
EffectManager.processEffects(current, nextActor)
cm.onActorStartTurn = startConsciousnessTurn
assert(requests == 1, "expected one recovery request for the skipped actor")
print("PASS stun recovery on a skipped turn")

ModifierStackManagerGURPS4e.onInit()
for i = 1, 11 do ModifierStack.addSlot("slot", 1) end
assert(#ModifierStack.slots == 10 and ModifierStack.getSum() == 10)
assert(CombatManager.isActorToSkipTurn({skip = 1}))
ActorManager.getFaction = function() return "foe" end
assert(not CombatManager.isActorToSkipTurn({}))
OptionsManager.isOption = function(k) return k == "CTSD" end
assert(CombatManager.isActorToSkipTurn({down = true}))
print("PASS ten modifier slots and native skip fallback")

-- Run the turn-start rule with one HP remaining, exactly zero, and negative HP.
ActorManager.getCTNodeName = function() return "combattracker.list.id-1" end
CombatManager.getTokenFromCT = noop
ActionInjury.isImmune = function() return false end
GameManager.getRecordFieldValue = DB.getValue
ActorManager.isFaction = function(a, faction) return a.faction == faction end
ActorEffectManager.getCombatantEffectNodes = function() return {} end
local added
EffectManager.addEffectByTable = function(_, effect) added = effect end
for _,hp in ipairs({1, 0, -1}) do
	added = nil
	local target = { hitpoints = 10, injury = 10 - hp, faction = hp == 0 and "friend" or "foe" }
	cm.onActorStartTurn(target)
	if hp > 0 then
		assert(not added)
	else
		assert(added and added.sName == "Consciousness Roll" and added.sApply == "action")
		assert(added.nGMOnly == (target.faction == "friend" and 0 or 1))
	end
end
print("PASS automatic Consciousness Roll at 0 HP and below, action expiry and visibility")
consciousnessMode, added, due, after = "off", nil, true, false
cm.onActorStartTurn({hitpoints=10, injury=10})
assert(not added and not cm.holdIfRequired(actor, {{sType="ability"}}, noop))
assert(not pending)
print("PASS Off skips the turn-start consciousness effect and never holds an action even with an existing effect")

do
	local list = {path="charsheet.id-1.abilities.skilllist"}
	local source = {path=list.path..".id-1", name="Wrestling", level=14, points=4}
	local technique = {path=list.path..".id-2", name="Arm Lock", type="Tech/A", defaults="Wrestling-2", points=1}
	local other = {path=list.path..".id-3", name="Other", defaults="Karate", level=12}
	local sheet = {["abilities.skilllist"]=list}
	list[1], list[2], list[3] = source, technique, other
	local deleted
	DB = {
		addHandler=function(path, event, fn)
			if path == "charsheet.*.abilities.skilllist" and event == "onChildDeleted" then deleted = fn end
		end,
		getPath=function(n,k) return k and n.path.."."..k or n.path end,
		getChildList=function(n,k)
			if n == "charsheet" then return {sheet} end
			return k and n[k] or n
		end,
		getChild=function(n,k) return k=="...." and sheet or n[k] end,
		getValue=function(n,k,d) return n[k] or d end,
		setValue=function(n,k,_,v) n[k]=v end,
	}
	ActorManager.getCreatureNode = function(n) return n end
	ActorManager.isPC = function() return true end
	CharAbilityManager.onTabletopInit()
	CharAbilityManager.reconcileSkill(technique)
	assert(technique.level == 13)
	table.remove(list,1)
	assert(deleted)(list,"id-1")
	assert(technique.level == 0 and other.level == 12)
	print("PASS deleting a base skill refreshes its dependent technique and leaves unrelated skills alone")
end
