local function noop() end
Session = {IsHost=true}
OptionsManager = {isOption=function() return false end}
Interface = {addKeyedEventHandler=noop, getString=function(k) return rollStrings[k] or k end}
OOBManager = {registerOOBMsgHandler=noop}
Comm = {registerSlashHandler=noop}
CombatManager.isCTHidden = function(a) return a and a.hidden end
ActorManager = {getCTNode=function(a) return a end, getCTNodeName=function() return "" end}
local actions = ActionsManagerGURPS4e
EffectQueryManager.onInit()
EffectManagerGURPS4e.onInit()
ActionEffect.onTabletopInit()
SequenceThrowManager.onInit()
for _,manager in ipairs({ActionGeneral, ActionAbility, ActionMelee, ActionRanged, ActionDefense,
	ActionDamage, ActionPool, ActionReaction, ActionInitiative, ActionInjury}) do
	manager.onInit()
end
local types = {
	dice=ActionGeneral, ability=ActionAbility, melee=ActionMelee, ranged=ActionRanged,
	dodge=ActionDefense, parry=ActionDefense, block=ActionDefense, damage=ActionDamage,
	reaction=ActionReaction, initiative=ActionInitiative,
	injuryroll=ActionInjury, injuryrollmanual=ActionInjury, cost=ActionPool, gain=ActionPool,
}
assert(not GameSystem.actions.resistance and not GameSystem.actions.gurpsresistrequest)
for kind in pairs(GameSystem.actions) do
	-- Core owns table and effect. Effect dice only register a result callback.
	if kind == "effectdice" then
		assert(ActionsManager.getResultHandler(kind) == EffectOngoingManager.onEffectDiceRoll)
	elseif kind == "followup" then
		assert(ActionsManager.getResultHandler(kind) == SequenceThrowManager.onThrown)
	elseif kind == "effect" then
		assert(ActionsManager.getResultHandler(kind) == ActionEffect.onEffect)
	elseif kind ~= "table" then
		local m = assert(types[kind], kind)
		assert(m.modRoll and ActionsManager.getModHandler(kind) == m.modRoll, kind)
		assert(m.onRoll and ActionsManager.getResultHandler(kind) == m.onRoll, kind)
		if m == ActionDefense then assert(ActionsManager.getTargetingHandler(kind) == m.getTargeting) end
	end
end
assert(ActionsManager.getPostRollHandler("ranged") == ActionRanged.onPostRoll)
print("PASS native action handlers, targeting and post-roll bindings")
assert(DamageManager.limitDamage(0, nil) == 1 and DamageManager.limitDamage(0, "cr") == 0)
do
	local levels = {}
	for total = 0, 21, 3 do table.insert(levels, ActionReaction.getReactionLevel(total)) end
	assert(table.concat(levels, "|") == "Disastrous|Very Bad|Bad|Poor|Neutral|Good|Very Good|Excellent")

	local create, total, present = actions.createActionMessage, actions.total, RollPresentationManager.presentRoll
	local result, text = RollPresentationManager.getAttackResult, nil
	local output = DefenseQueueManager.outputAttackResult
	actions.createActionMessage = function() return {text="[REACTION]"} end
	actions.total = function() return 11 end
	RollPresentationManager.presentRoll = function(_, msg) text = msg.text end
	ActionReaction.onRoll({}, nil, {nMod=2})
	assert(text == "[REACTION]\n[ Neutral! ]", text)

	DefenseQueueManager.outputAttackResult = function(msg) text = msg.text end
	for hits, expected in ipairs({"[RANGED] [Maximum 1 hit]", "[RANGED] [Maximum 2 hits]"}) do
		RollPresentationManager.getAttackResult = function() return {text="[RANGED]"}, 11 - hits, 10 end
		ActionRanged.onRoll({}, {}, {nRoF=3, nRcl=1})
		assert(text == expected, text)
	end
	assert(select(2, DamageManager.limitDamage(0, "cr")) == "[NO DAMAGE]")
	assert(DamageManager.limitDamage(0, "cr inc") == 0 and select(2, DamageManager.limitDamage(0, "cr inc")) == nil)
	assert(select(2, DamageManager.limitDamage(0, "cut")) == "[MINIMUM 1 DAMAGE]")
	actions.createActionMessage, actions.total, RollPresentationManager.presentRoll = create, total, present
	RollPresentationManager.getAttackResult, DefenseQueueManager.outputAttackResult = result, output

	local name, points = GameSystem.receiveCharSelectDetailClient({"Knight", "150", "5"})
	assert(name == "Knight" and points == "Points: 150\nUnspent Points: 5")
	print("PASS reaction, rapid fire, minimum damage and character selection text")
end

do
	local function check(total, target, success, critical, margin, text, involuntary)
		local result = actions.getRollResult(total, target, involuntary)
		assert(result.nTotal == total and result.nTarget == target)
		assert(result.bSuccess == success and result.nMargin == margin)
		assert(result.nMOS == math.max(0, margin) and result.nMOF == math.max(0, -margin))
		assert(result.bCriticalSuccess == (critical and success))
		assert(result.bCriticalFailure == (critical and not success))
		assert(actions.getRollResultText(total, target, involuntary) == text)
	end
	check(10, 13, true, false, 3, "[ Success! ] by 3")
	check(13, 13, true, false, 0, "[ Success! ] by 0")
	check(14, 12, false, false, -2, "[ Failure! ] by 2")
	check(3, 11, true, true, 8, "[ Critical Success! ] by 8")
	check(5, 15, true, true, 10, "[ Margin Critical! ] by 10")
	check(6, 15, true, false, 9, "[ Success! ] by 9")
	check(6, 16, true, true, 10, "[ Margin Critical! ] by 10")
	check(16, 6, false, true, -10, "[ Critical Failure! ] by 10")
	check(17, 15, false, true, -2, "[ Critical Failure! ] by 2")
	check(17, 16, false, false, -1, "[ Failure! ] by 1")
	-- Automatic outcomes can run counter to the numerical difference.
	check(4, 2, true, true, 0, "[ Critical Success! ]", true)
	check(4, 3, true, true, 0, "[ Critical Success! ]")
	-- B345. Only defenses and other involuntary rolls go below effective skill 3.
	check(3, 2, false, false, -1, "[ No Attempt! ] Effective skill below 3")
	check(18, -8, false, false, -26, "[ No Attempt! ] Effective skill below 3")
	check(18, -8, false, true, -26, "[ Critical Failure! ] by 26", true)
	assert(actions.isInvoluntaryRoll({sType="dodge"}) and actions.isInvoluntaryRoll({sType="ability",sGurpsContest="1"}))
	assert(not actions.isInvoluntaryRoll({sType="melee"}) and not actions.isInvoluntaryRoll({sType="ability"}))
	check(17, 20, false, false, 0, "[ Failure! ]")
	check(18, 20, false, true, 0, "[ Critical Failure! ]")
	print("PASS success and failure margins, critical thresholds, automatic outcomes and unchanged chat text")
end

local order = {}
local function record(label) table.insert(order, label) end
actions.createActionMessage = function() return {text="test"} end
actions.total = function() return 10 end
actions.outputRollMessage = function(_,msg)
	assert(not msg.text:find("hidden") and msg.text:find("Success"))
	record("chat")
end
DefenseQueueManager.onDefenseResult = function() record("defense") end
DefenseQueueManager.outputAttackResult = function(msg, _, _, roll, total, target, hits)
	assert(total == 10 and target == 12 and not msg.text:find("hidden"))
	if roll.sType == "melee" then assert(hits == nil) else assert(hits == 0) end
	record(roll.sType)
end
actions.applyAttackEffects = function() record("effects") end
actions.applyAttackSizeModifier = function() record("size") end
ActionRanged.applyRangeModifier = function() record("range") end
local actor, hidden = {}, {hidden=true, sName="hidden"}
for _,kind in ipairs({"melee","ranged","dodge","parry","block","ability"}) do
	local roll = actions.build3d6Roll(kind, nil, "test", 12)
	if kind=="melee" or kind=="ranged" then ActionsManager.getModHandler(kind)(actor, hidden, roll) end
	ActionsManager.getResultHandler(kind)(actor, hidden, roll)
end
assert(table.concat(order,",") == "effects,size,melee,effects,size,range,ranged,chat,defense,chat,defense,chat,defense,chat")
do
	order = {}
	local output, bonus, apply = actions.outputRollMessage, ActionInitiative.getInitBonus, ActionInitiative.notifyApply
	actions.outputRollMessage = function() record("chat") end
	ActionInitiative.getInitBonus = function() return 5 end
	ActionInitiative.notifyApply = function(_, _, total) record("initiative "..total) end
	ActionInitiative.onRoll(actor, nil, {nMod=0})
	assert(table.concat(order,",") == "chat,initiative 5")
	actions.outputRollMessage, ActionInitiative.getInitBonus, ActionInitiative.notifyApply = output, bonus, apply
end
print("PASS check, attack and initiative chat, hidden targets and defense timing")

for _,m in ipairs({ActionDamage, ActionPool, ActionInitiative}) do
	assert(m.notifyApply and m.handleApply)
	Session.IsHost = false
	m.handleApply({sSourceNode="pc",sTargetNode="ct"})
end
Session.IsHost = true
Interface.getString = function() return "%s (%s)" end
OptionsManager.getOption = function() return "d4x" end
actions.applyPreviewEffects = function(_,roll) roll.nMod = 2 return true end
assert(ActionInitiative.getPreviewText(actor):find("1d4"))
assert(ActionReaction.getPreviewText(actor):find("3d"))
assert(ActionInitiative.getInitBonus(4, 2, {}) == 3)
print("PASS apply entry points, client guards, reaction and scaled initiative previews")

do
	local combat = CombatManagerGURPS4e
	local rows = {
		{path="a", speed=1, base=6, name="Z", friendfoe="foe", ["attributes.dexterity"]=12},
		{path="b", speed=2, base=6, name="A", friendfoe="foe"},
		{path="c", speed=3, base=6, name="A", friendfoe="foe"},
		{path="d", speed=4, base=6, name="Z", friendfoe="friend"},
		{path="e", speed=5, base=7, name="Z", friendfoe="foe"},
	}
	local scans, reads, writes = 0, {}, 0
	DB = {
		getPath=function(n) return n.path end,
		getValue=function(n, k, d)
			reads[k] = (reads[k] or 0) + 1
			return n[k] or d
		end,
		setValue=function(n, k, _, v)
			n[k] = v
			if k == "speed" then combat.onSortKeyChanged() else writes = writes + 1 end
		end,
	}
	OptionsManager.getOption = function() return "" end
	local effects, global = {}, {}
	CombatManager.callForEachCombatantEffect = function(fn) for _,e in ipairs(effects) do fn(e) end end
	CombatManager.callForEachGlobalEffect = function(fn) for _,e in ipairs(global) do fn(e) end end
	EffectVarManager.getEffectVarFromNode = function(e, k, d) return e[k] or d end
	EffectVarManager.setEffectVarToNode = function(e, k, v) e[k] = v end
	CombatManager.getCombatantNodes = function()
		scans, reads = scans + 1, {}
		return rows
	end
	CombatManager.callForEachCombatant = function(fn) for _,row in ipairs(rows) do fn(row) end end
	ActorManagerGURPS4e.getCombatantBasicSpeed = function(n) return n.base end
	combat.onRandomInitOptionChanged()
	for i,index in ipairs({5,1,4,2,3}) do assert(rows[index].initresult == i) end
	assert(scans == 1 and writes == #rows)
	for _,k in ipairs({"speed","attributes.dexterity","friendfoe","name"}) do assert(reads[k] <= #rows, k) end
	combat.syncTurnOrder(false)
	assert(writes == #rows)
	DB.setValue(rows[3], "speed", "number", 9)
	assert(rows[3].initresult == 1 and rows[5].initresult == 2)

	effects = {{sInitSource="turn", nInit=3}, {sInitSource="target", nInit=3, nDuration=1}, {sInitSource="turn", nInit=0}}
	global = {{sInitSource="turn", nInit=5}}
	assert(rows[1].initresult == 3 and rows[2].initresult == 5)
	table.insert(rows, {path="f", speed=20, base=20, name="Late", friendfoe="foe"})
	combat.syncTurnOrder(false)
	assert(rows[1].initresult == 4 and effects[1].nInit == 4 and effects[2].nInit == 3 and effects[3].nInit == 0)
	assert(rows[2].initresult == 6 and global[1].nInit == 6)
	table.remove(rows)
	DB.setValue(rows[3], "speed", "number", 5.5)
	assert(rows[1].initresult == 2 and effects[1].nInit == 2 and rows[2].initresult == 4 and global[1].nInit == 4)
	print("PASS effects timed on Current Turn follow their combatant when the turn order changes")

	TargetingManager = {clearCTTargets = noop}
	rows[1].base, rows[2].base, rows[2].speed = 8, 0, 3
	local closed = 0
	DefenseQueueManager.closeHiddenAttacks = function() closed = closed+1 end
	combat.resetCombat()
	assert(closed == 1, "hidden attacks must not carry over to the next combat")
	assert(rows[1].speed == 8 and rows[1].initresult == 1 and rows[2].speed == 3)
	OptionsManager.getOption = function() return "d4x" end
	combat.resetCombat()
	assert(rows[1].speed == 0 and rows[2].speed == 0)
	OptionsManager.getOption = function() return "" end
	rows[1].base, rows[2].base = 6, 6
	combat.resetCombat()
	DB.setValue(rows[3], "speed", "number", 9)
	do
		local actors, moved, defended, cleared = ActorManagerGURPS4e, 0, 0, nil
		local move, defend, parent = actors.updateEffectMove, actors.updateEffectDefenses, DB.getParent
		actors.updateEffectMove = function() moved = moved + 1 end
		actors.updateEffectDefenses = function() defended = defended + 1 end
		ActorCommonManager = {getSpaceReach = function() return 1, 0 end}
		DB.getParent = function(n) return n.parent end
		DB.getName = function(n) return n.name end
		EffectIndexManager = {clearEffectData = function(n) cleared = n end}
		global[1].isactive = 0
		actors.onGlobalEffectFieldChanged({name = "label", parent = global[1]})
		assert(cleared == global[1] and moved == 0 and defended == 0, "the text of an inactive effect counts for nothing")
		actors.onGlobalEffectFieldChanged({name = "isactive", parent = global[1]})
		assert(moved == #rows and defended == #rows)
		actors.updateEffectMove, actors.updateEffectDefenses, DB.getParent = move, defend, parent
	end
	print("PASS a Global Effect refreshes Move and defenses for every combatant")
	print("PASS Reset Combat restores Basic Speed unless initiative is random")
	Session.IsHost = false
	OptionsManager.getOption = function() return "friend" end
	reads = {}
	assert(combat.sortfuncGURPS(rows[4], rows[3]) and combat.sortfuncGURPS(rows[2], rows[3]))
	assert(not reads.speed and not reads["attributes.dexterity"])
	print("PASS initiative changes sort once, respect ties and visibility and read fresh values on later edits")

	Session.IsHost = true
	OptionsManager.getOption = function(k) return k == "INIT" and "group" or "" end
	ActorManager.resolveActor = function(n) return n end
	ActorManager.isPC = function(n) return n.pc end
	ActorManager.isRecordType = function(n, kind) return kind == "npc" and not n.pc end
	DB.getName = DB.getPath
	local throws = 0
	Comm.addChatMessage = function() throws = throws + 1 end
	rows = {
		{path="a", base=6, name="Guard 1", friendfoe="foe"},
		{path="b", base=5, name="Guard 2", friendfoe="foe"},
		{path="c", base=4, name="Guard 3", friendfoe="friend"},
		{path="d", base=7, name="", friendfoe="foe"},
		{path="e", base=8, name="", friendfoe="foe"},
		{path="f", base=9, name="Hero", friendfoe="friend", pc=true, speed=1},
	}
	scans = 0
	combat.rollInit("npc")
	assert(rows[1].speed == 6 and rows[2].speed == 6 and rows[3].speed == 4)
	assert(rows[4].speed == 7 and rows[5].speed == 8 and rows[6].speed == 1)
	assert(throws == 4 and scans == 2)
	rows[1].base = 10
	combat.rollInit()
	assert(rows[2].speed == 10 and rows[6].speed == 9 and throws == 9)
	rows[2].speed = 3
	combat.rollEntryInit(rows[1])
	assert(rows[1].speed == 3 and throws == 9)
	print("PASS group initiative indexes each batch once and respects factions, blank names and individual rerolls")
end
