-- Exercise the tracker callbacks independently of combat resolution and dice.
local function noop() end
local watched = {}
ActorManager = {getCreatureNode = function(v) return v end}
Session = { IsHost = true }
DB = {
	getPath = function(n, ...) return table.concat({n.path, ...}, ".") end,
	addHandler = function(path, event, fn) watched[path .. ":" .. event] = fn end,
	removeHandler = function(path, event, fn) assert(watched[path .. ":" .. event] == fn) watched[path .. ":" .. event] = nil end,
	getName = function(n) return n.path end,
	getValue = function(n,k,d) return n[k] or d end,
	createNode = noop,
}
Interface = {getString = function(k) return assert(promptStrings[k], k) end}
OptionsManager = {registerCallback = noop, unregisterCallback = noop, isOption = function() return true end}
DefenseQueueManager.getQueuePath = noop
DefenseQueueManager.getDefender = function(n) return n end
DefenseQueueManager.getScoreHandlers = function(n, _, fn) return {{n.path .. ".scores", "onChildUpdate", fn}} end
DamagePromptManager.getHostList = noop
ActionContest.getHostList = noop

local function control()
	local c = {}
	c.setVisible = function(b) c.visible = b end
	c.setValue = function(v) c.value = v end
	c.setTooltipText = function(s) c.tooltip = s end
	c.setAnchor = function(_,_,_,_,x) c.right = x end
	return c
end

local function row(path, order, kind, private)
	local node = {path=path, order=order, kind=kind, privatechat=private}
	local w = {getDatabaseNode=function() return node end, previous=control(), nextprompt=control(),
		position=control(), type_display=control(), visits=0}
	w.updatePrompt = function()
		w.visits = w.visits + 1
	end
	return w
end

local function init(q, kind, rows)
	local actor = {path="ct.actor",windowlist={}}
	actor.windowlist.scrollToWindow = function(w,c) assert(w==actor and c==q) end
	q.window, q.self, q.promptkind = actor, q, {kind}
	q.setDatabaseNode, q.setVisible, actor.getDatabaseNode = noop, noop, function() return actor end
	q.isVisible = function() return true end
	q.getWindows = function() return rows end
	q.applyFilter = q.onListChanged -- FG can re-enter when the selected row changes
	q.onInit()
	return actor
end
local function check(q, active, text)
	local seen = 0
	for _,w in ipairs(q.getWindows()) do
		if q.onFilter(w) then
			assert(w==active)
			seen = seen + 1
		end
	end
	assert(seen==(active and 1 or 0))
	if active then
		local multiple = text~=nil
		assert(active.previous.visible==multiple and active.nextprompt.visible==multiple)
		assert(active.position.visible==multiple and (not multiple or active.position.value==text))
		assert(active.type_display.right==(multiple and (q==defense and -167 or -145) or -5))
	end
end
local function click(q,btn)
	btn.window = {windowlist=q}
	btn.onButtonPress()
end

local a,b,c = row("a",8),row("b",3),row("c",6)
local attacks = {a,b,c}
local actor = init(defense,"defense",attacks)
local first,second = row("damage-10",10),row("damage-2",2)
local rolls = {first,second}
init(damage,"damage",rolls)
local quick,resist = row("quick",1),row("resist",2)
init(contest,"contest",{quick,resist})
check(contest,quick,"Roll 1 of 2")
click(contest,nextButton)
check(contest,resist,"Roll 2 of 2")
do
	local contestDrop, injuryDrop, dropped = ActionContest.handleDrop, InjuryRollPendingManager.handleDrop
	ActionContest.handleDrop = function(path, drag) dropped = path return drag end
	assert(contest.onDrop(0,0,"drag")=="drag" and dropped=="resist", "a drop missed the visible contest")
	assert(contest.onDrop(0,0)==nil and defense.onDrop(0,0,"drag")==nil and damage.onDrop(0,0,"drag")==nil)
	local death,stun = row("death",1,"death"),row("stun",2,"recovery")
	init(injury,"injury",{stun,death})
	InjuryRollPendingManager.handleDrop = function(node, drag) dropped = node return drag end
	assert(injury.onDrop(0,0,"drag")=="drag" and dropped==death.getDatabaseNode())
	click(injury,nextButton)
	assert(injury.onDrop(0,0,"drag")=="drag" and dropped==stun.getDatabaseNode())
	injury.onClose()
	init(injury,"injury",{})
	assert(injury.onDrop(0,0,"drag")==nil)
	injury.onClose()
	ActionContest.handleDrop, InjuryRollPendingManager.handleDrop = contestDrop, injuryDrop
	print("PASS drops reach the visible injury or contest row and pass through other prompts")
end
check(defense,b,"Attack 1 of 3")
check(damage,second,"Roll 1 of 2")
click(defense,previousButton)
check(defense,a,"Attack 3 of 3")
click(damage,nextButton)
check(damage,first,"Roll 2 of 2")
click(defense,nextButton)
check(defense,b,"Attack 1 of 3")
do -- Only the attack on screen follows score and effect changes.
	local before = {a.visits, b.visits, c.visits}
	assert(watched["b.scores:onChildUpdate"] and not watched["a.scores:onChildUpdate"] and not watched["c.scores:onChildUpdate"])
	watched["b.scores:onChildUpdate"]()
	assert(a.visits==before[1] and b.visits==before[2]+1 and c.visits==before[3])
end
click(defense,nextButton)
table.remove(attacks,2)
defense.onListChanged()
check(defense,c,"Attack 1 of 2")
table.remove(attacks,2)
defense.onListChanged()
check(defense,a)
table.remove(attacks)
defense.onListChanged()
check(defense)
for key in pairs(watched) do assert(not key:find(".scores:",1,true), "a closed attack is still watched") end
check(damage,first,"Roll 2 of 2")

local pending = row("new",0)
attacks[1] = pending
defense.onListChanged()
check(defense)
pending.getDatabaseNode().order=12
defense.onListChanged()
check(defense,pending)
-- A new request should reveal the section without jumping away from a selection.
actor.sub_defenses = defense
WindowManager = {getDatabasePath = function(w) return w.path end}
Interface.openWindow = function() return {list={getWindows=function() return {actor} end}} end
local revealed = 0
actor.windowlist.scrollToWindow = function(w,q) assert(q==defense); revealed=revealed+1 end
attacks[2] = row("newer",13)
defense.onListChanged()
WindowManagerGURPS4e.showPendingAction("newer",actor.path,"sub_defenses")
assert(revealed==1)
check(defense,pending,"Attack 1 of 2")
defense.onClose()
for key in pairs(watched) do assert(not key:find(".scores:",1,true), "a closed tracker still watches its attack") end
print("PASS independent prompt pages, wraparound, removal, deferred creation and focus")

local hidden = row("secret",1,"death",1)
local late,early = row("late",2,"recovery"),row("early",3,"knockdown")
local injuries = {late,hidden,early,row("incomplete",4),row("mental",5,"recovery"),row("public",6,"death"),
	row("conscious",7,"consciousness")}
init(injury,"injury",injuries)
check(injury,hidden,"Roll 1 of 6")
local visits = hidden.visits
watched["ct.actor.effects:onChildUpdate"]()
watched["ct.actor.effects:onChildDeleted"]()
watched["ct.actor.attributes:onChildUpdate"]()
assert(hidden.visits == visits + 3)
for _,path in ipairs({"late","mental","early","public","conscious"}) do assert(injury.hasPrompt(path)) end
assert(not injury.hasPrompt("incomplete"))
-- Fantasy Grounds closes a resolved row before it reports the list change.
hidden.updatePrompt = function() error("refreshed a closed row") end
for i,w in ipairs(injuries) do
	if w == hidden then table.remove(injuries,i) break end
end
watched["ct.actor.attributes:onChildUpdate"]()
injury.onListChanged()
local nextRow
for _,w in ipairs(injuries) do
	if injury.onFilter(w) then nextRow = w end
end
visits = nextRow.visits
watched["ct.actor.effects:onChildUpdate"]()
assert(nextRow.visits == visits + 1)
injury.onClose()
assert(not next(watched))
print("PASS effect and attribute changes refresh the visible injury row and skip a row that has closed")
print("PASS every injury check is in the GM tracker by priority, without incomplete rows")

local function bind(w,node)
	for _,name in ipairs(w.names) do w[name] = control() end
	w.getDatabaseNode = function() return node end
end
local burst = {hits=3, weapon="Carbine", mode="Burst", actors="A to B", formula="2d pi", typelabel="Piercing"}
bind(contestRow,{typelabel="Resistance",actors="A opposes B",score=12,checklabel="WILL"})
contestRow.updatePrompt()
assert(contestRow.actors.value=="A opposes B" and contestRow.type_display.value=="Resistance")
assert(contestRow.checklabel.value=="WILL" and contestRow.score.value=="12")
print("PASS contest tracker pages and adjusted opposing check")
bind(damageRow,burst)
damageRow.updatePrompt()
assert(damageRow.hits.value=="3" and damageRow.label_formula.value=="Per hit" and damageRow.formula.value=="2d pi")
assert(damageRow.weapon.value=="Carbine" and damageRow.mode.value=="Burst" and damageRow.actors.value=="A to B")
assert(damageRow.type_display.value=="Piercing")

local node = {kind="knockdown"}
bind(injuryRow,node)
local manager = InjuryRollPendingManager
manager.getPendingRoll = function(n)
	assert(n==node)
	return {}, {sKind=n.kind,nMod=-5,nTarget=12,sTargetDesc="HT",sLocation="Face"}, n.choice
end
ActionsManagerGURPS4e.getRollPreview = function() return 9 end
injuryRow.updatePrompt()
assert(injuryRow.target.value=="9" and injuryRow.modifier.value=="-5" and injuryRow.effects.value=="+2")
assert(injuryRow.inline_note.value:find("Face") and not injuryRow.note.visible)
node.choice=true
injuryRow.updatePrompt()
assert(injuryRow.roll_groin_penalty.visible and injuryRow.note.visible)
print("PASS multi-hit formula, injury effect breakdown and penalty choice")
