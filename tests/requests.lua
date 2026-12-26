-- Exercise the real CoreRPG OOB dispatcher. It supplies no separate sender.
Session = {IsHost=true, UserName="GM"}
local actor = {path="combattracker.list.id-1", owner="Pat", name="id-1", ["attributes.health"]=11}
local pending = {path=actor.path..".injuryrolls.id-1", kind="death"}
local function identity(v) return v end
local function noop() end
local messages, thrown, applied, deleted = {}, {}, {}, 0
ActorManager = {
	getOwner = ActorManager.getOwner, isOwner = ActorManager.isOwner,
	resolveActor=function(v) if v==actor or v==actor.path then return actor end end,
	getCreatureNode=identity, getCreatureNodeName=function() return "charsheet."..actor.name end, getCTNode=identity, getCTNodeName=function(a) return a.path end,
	isPC=function(v) return v==actor end,
}
DB = {
	getValue=function(n,k,d) return n[k] or d end, getPath=function(n) return n.path end,
	getOwner=function(n) return n.owner end, getName=function(n) return n.name end,
	getChild=function() return actor end, isOwner=function(n) return n.owner == Session.UserName end,
	deleteNode=function() deleted = deleted + 1 end,
}
local events = {}
User = {addEventHandler=function(event,fn) events[event]=fn end, getActiveUsers=function() return {"Pat","Jo"} end, getActiveIdentities=function() return {actor.name} end}
Comm = {deliverOOBMessage=function(m,who) m.recipient=who table.insert(messages,m) end, registerSlashHandler=noop}
Interface = {getString=identity}
CombatManager.isCTHidden = function(a) return a.hidden end
ActionsManager.performAction = function(_,a,r) assert(a==actor) table.insert(thrown,r) end
local queue, injury, manual = InjuryRollQueueManager, ActionInjury, InjuryRollPendingManager
local consciousness = ConsciousnessManager
injury.onInit()
queue.onInit()
queue.onTabletopInit()
manual.onInit()
injury.isRollNeeded = function() return true end
injury.resolveCombatant = ActorManager.resolveActor
do
	local clear, remove, has = 0, injury.removeUnneededPending, EffectManager.hasCondition
	manual.getPendingNodes = function() clear = clear + 1 return {} end
	CombatManager.onTurnEndEvent(actor)
	assert(clear == 0, "ending a turn cleared unanswered stun recovery")
	CombatManager.onTurnStartEvent(actor)
	assert(clear == 2, "starting a turn never checked for unanswered stun recovery")
	local condition, cleared
	EffectManager.hasCondition = function(_, name) return name == condition end
	injury.removeUnneededPending = function(target) assert(target == actor) cleared = true end
	GameManager.callEventFunctions("onEffectAdd", actor, {})
	assert(not cleared)
	condition = "Dead"
	GameManager.callEventFunctions("onEffectAdd", actor, {})
	assert(cleared)
	injury.removeUnneededPending, EffectManager.hasCondition = remove, has
	print("PASS turns look for unanswered stun recovery and marking a combatant dead clears its waiting checks")
end
injury.isOutcomeOfKind = function(s,k) return (s=="valid" or s=="death_success") and k=="death" end
injury.applyOutcome = function(a,s,path) table.insert(applied,{actor=a,outcome=s,path=path}) end
local function send(m) assert(OOBManager.processOOBMessage(m)) end
local function request(secret)
	queue.throw(actor,injury.getRoll(actor,"death",0,"",false,secret))
	return table.remove(messages,1)
end
local function reply(m, user)
	return {type=injury.OOB_MSGTYPE_RESULT, sThrownId=m.sId, sUser=user, sActor=m.sActor,
		sKind=m.sKind, sOutcome="death_dead", sTotal="9", sTarget="11"}
end
if stressTest then
	for i=1,20000 do
		local m = request(false)
		assert(m.recipient=="Pat" and queue.isThrown(m.sId))
		send(reply(m,"Jo"))
		assert(queue.isThrown(m.sId))
		send(reply(m,"Pat"))
		send(reply(m,"Pat"))
		assert(#applied==1 and not queue.isThrown(m.sId))
		applied = {}
	end
	print("PASS 20000 injury prompts with wrong-owner and duplicate replies")
end
local req = request(false)
assert(req.recipient=="Pat" and queue.isThrown(req.sId))
local invalid = reply(req,"Pat")
invalid.sTotal = "19"
send(invalid)
assert(queue.isThrown(req.sId))
local answer = reply(req,"Pat")
send(answer)
send(answer)
assert(#applied==1 and applied[1].actor==actor and not queue.isThrown(req.sId))
assert(not request(true) and #thrown==1 and thrown[1].bSecret)
queue.onThrownResult(thrown[1].sThrownId,"valid")
assert(#applied==2)
req = request(false)
events.onIdentityActivation("other","Pat",false)
assert(queue.isThrown(req.sId))
events.onIdentityActivation(actor.name,"Pat",false)
assert(not queue.isThrown(req.sId) and #thrown==2)
send(reply(req,"Pat"))
assert(#applied==2)
queue.onThrownResult(thrown[2].sThrownId,"valid")
assert(#applied==3)
print("PASS injury request matching, private host throws, identity fallback and late replies")

req = request(false)
for k,v in pairs({sUser="Jo", sActor="other", sKind="stun", sThrownId="missing"}) do
	local bad = reply(req,"Pat")
	bad[k]=v
	send(bad)
	assert(queue.isThrown(req.sId) and #applied==3)
end
actor.owner="Jo"
send(reply(req,"Pat"))
assert(not queue.isThrown(req.sId) and #thrown==3 and #applied==3)
actor.owner="Pat"
queue.forgetThrows(actor.path,"death")
assert(not queue.isThrown(thrown[3].sThrownId))
req = request(false)
Session.IsHost, Session.UserName=false,"Jo"
send(req)
local declined=table.remove(messages,1)
assert(declined.sDeclined=="1" and declined.sUser=="Jo")
Session.IsHost, Session.UserName=true,"GM"
send(declined)
assert(queue.isThrown(req.sId))
events.onLogin("Pat",false)
assert(not queue.isThrown(req.sId) and #thrown==4)
print("PASS wrong injury replies, changed ownership, cancellation and disconnect cleanup")

do
	local thrownBefore, appliedBefore = thrown, applied
	thrown, applied = {}, {}
	for _,hides in ipairs({false, true}) do
		for _ = 1,2 do
			queue.enqueue(actor, injury.getRoll(actor, "death", 0))
		end
		queue.startQueue(actor)
		local first = table.remove(messages)
		assert(first.recipient == "Pat" and #thrown == 0)
		actor.hidden = hides
		queue.onPlayerResult(first.sId, "valid")
		if hides then
			assert(#messages == 0 and thrown[1].bSecret, "a queued roll was sent out after its combatant was hidden")
			queue.onThrownResult(thrown[1].sThrownId, "valid")
		else
			queue.onPlayerResult(table.remove(messages).sId, "valid")
		end
		assert(#messages == 0)
	end
	assert(#applied == 4)
	actor.hidden, thrown, applied = nil, thrownBefore, appliedBefore
end
print("PASS a queued injury roll checks again whether its combatant is hidden before it is thrown")

manual.findPendingNode=function(path) if path==pending.path and deleted==0 then return pending end end
local m = {type=injury.OOB_MSGTYPE_RESULT,sPendingNode=pending.path,sUser="Jo",sOutcome="death_dead",sTotal="9",sTarget="11",
	sActor=actor.path,sKind="death"}
send(m)
assert(#applied==3)
m.sUser="Pat"
pending.privatechat=1
send(m)
assert(#applied==3)
pending.privatechat=0
pending.malesonly=1
send(m)
assert(#applied==4 and applied[4].path==pending.path)
assert(applied[1].outcome=="death_success" and applied[4].outcome=="death_success")
Session.IsHost=false
manual.removePending(pending)
assert(deleted==0 and #messages==0, "a player discarded a waiting check")
Session.IsHost=true
manual.removePending(pending)
manual.removePending(pending)
assert(deleted==1)
local appliedAction
local combatantID = "ct-original"
AbilitySequenceManager.getCombatantId = function(path) if path == actor.path then return combatantID end end
local applyAction = consciousness.applyAction
consciousness.applyAction=function() appliedAction=true end
consciousness.handleAction({user="Jo",sActor=actor.path,sId="1",sCombatantID=combatantID})
assert(not appliedAction and table.remove(messages).sGo=="0")
consciousness.handleAction({user="Pat",sActor=actor.path,sId="2",sCombatantID=combatantID})
assert(appliedAction)
print("PASS private pending rows, ownership checks, removal and consciousness routing")

local stale = request(false)
assert(queue.isThrown(stale.sId))
local observed = false
CombatManager.setCustomDeleteCombatantHandler(function() observed = true end)
CombatManager.onDeleteCombatantEvent(actor)
assert(observed and not queue.isThrown(stale.sId))
send(reply(stale,"Pat"))
assert(#applied==4)
print("PASS combatant deletion retires requests and preserves later delete callbacks")

-- Complete a real automatic round trip, including the client result builder.
actor.owner="Pat"
req=request(false)
Session.IsHost, Session.UserName=false,"Pat"
send(req)
local playerRoll=thrown[#thrown]
playerRoll.nTotal=8
assert(playerRoll.sThrownId==req.sId)
ActionsManagerGURPS4e.createActionMessage=function() return {text="test"} end
ActionsManagerGURPS4e.setSuccessRollText=function() return 8,11 end
ActionsManagerGURPS4e.outputRollMessage=noop
injury.getOutcome=function() return "valid" end
withDisplayFailure(ActionsManagerGURPS4e,"outputRollMessage",{"injury roll"},function()
	injury.onRoll(actor,nil,playerRoll)
end)
Session.IsHost, Session.UserName=true,"GM"
local result=table.remove(messages)
send(result)
send(result)
assert(#applied==5 and not queue.isThrown(req.sId))
print("PASS player injury round trip through native OOB dispatch despite a failed chat message")

-- Ownership of a controlled non-PC is resolved by Core, too. Injury requests
-- remain restricted to PCs.
local isPC = ActorManager.isPC
ActorManager.isPC = function() return false end
appliedAction = false
consciousness.handleAction({user="Pat",sActor=actor.path,sId="3",sCombatantID=combatantID})
assert(appliedAction and not RequestManager.ownsPC(actor))
ActorManager.isPC = isPC
print("PASS CoreRPG actor ownership for controlled combatants")

-- A player's automation choices apply only while that player controls the character.
local options, activeUsers = OptionsManager, User.getActiveUsers
OptionsManager = {getOption = function(key) return key=="AUTOINJROLL" and "all" or "on" end}
local login
User.addEventHandler = function(event,fn) assert(event=="onLogin") login=fn end
injury.onTabletopInit()
login("Pat",false)
assert(injury.getCombatantMode(actor, "death")==injury.MODE_HOLD, "unsynced player inherited GM automation")
injury.handleUserChoices({user="Pat"})
assert(injury.getCombatantMode(actor, "death")==injury.MODE_HOLD)
do
	local add, remind = manual.addPending, injury.remind
	local held, reminded, before = {}, 0, #thrown
	DB.getChildList = function() return {} end
	manual.addPending = function(target,roll) assert(target==actor) table.insert(held,roll.sKind) end
	injury.remind = function() reminded = reminded + 1 end
	for i,kind in ipairs({"death","knockdown","stun","mentalstun"}) do
		injury.request(actor,kind,0)
		assert(held[i]==kind and reminded==i)
	end
	assert(#thrown==before)
	actor.owner = ""
	OptionsManager.getOption = function(key) return key=="AUTOINJROLL" and "all" or "off" end
	injury.request(actor,"death",0)
	assert(#held==4, "the GM's own Off queued a check")
	actor.owner = "Pat"
	OptionsManager.getOption = function() return "off" end
	injury.request(actor,"death",0)
	assert(#held==4, "a check was held with injury resolution off")
	OptionsManager.getOption = function(key) return key=="AUTOINJROLL" and "all" or "off" end
	injury.request(actor,"death",0)
	assert(#held==5, "the GM's Off dropped a player's check")
	OptionsManager.getOption = function(key) return key=="AUTOINJROLL" and "all" or "on" end
	manual.addPending, injury.remind, DB.getChildList = add, remind, nil
end
print("PASS a player's Off leaves each injury check waiting in the GM's tracker without dice, whatever the GM's own option")
injury.handleUserChoices({user="Pat", INJROLLDEATH="on", INJROLLSTUN="prompt", INJROLLKD="off", INJROLLCONSC="prompt"})
assert(injury.getRollMode(actor, "death") == injury.MODE_ROLL)
assert(injury.getCombatantMode(actor, "stun")==injury.MODE_MANUAL)
assert(injury.getCombatantMode(actor, "mentalstun")==injury.MODE_MANUAL)
assert(injury.getCombatantMode(actor, "consciousness")==injury.MODE_MANUAL)
assert(injury.getCombatantMode(actor, "knockdown")==injury.MODE_HOLD)
User.getActiveUsers = function() return {"Jo"} end
login("Pat",false)
assert(injury.getRollMode(actor, "knockdown") == injury.MODE_ROLL, "a disconnected player's choices overrode the GM")
User.getActiveUsers = activeUsers
assert(injury.getCombatantMode(actor, "death")==injury.MODE_HOLD, "a reconnect reused the previous session's choices")
OptionsManager = options
print("PASS player automation choices apply only while the owner is connected")

-- Delay delivery until after the GM removes or replaces the combatant.
consciousness.onInit()
injury.isInScope = function() return true end
consciousness.getActiveEffect = function() return {} end
OptionsManager = {isOption=function() return false end, getOption=function() return "prompt" end}
local resolve = ActorManager.resolveActor
local resumed, cancelled = 0, 0
DefenseQueueManager.cancelPendingRoll = function(id)
	assert(id == "defense")
	cancelled = cancelled + 1
end
for i,change in ipairs({"deleted", "replaced"}) do
	Session.IsHost, Session.UserName = false, "Pat"
	assert(consciousness.holdIfRequired(actor, {{sType="dodge",sPendingDefense="defense"}},
		function() resumed = resumed + 1 end))
	local msg = table.remove(messages,1)
	assert(msg.sCombatantID == combatantID and msg.sActor == actor.path)
	Session.IsHost, Session.UserName = true, "GM"
	appliedAction = false
	if change == "deleted" then
		ActorManager.resolveActor = noop
	else
		combatantID = "ct-replacement"
	end
	send(msg)
	assert(not appliedAction, "a replacement inherited the consciousness request")
	local release = table.remove(messages,1)
	assert(release.recipient == "Pat" and release.sGo == "0", "a missing actor released the held action")
	ActorManager.resolveActor = resolve
	Session.IsHost, Session.UserName = false, "Pat"
	send(release)
	send(release)
	assert(resumed == 0 and cancelled == i)
end
print("PASS removing or replacing a combatant before the host receives a held action cancels it once")

Session.IsHost, Session.UserName = true, "GM"
OptionsManager.getOption = function(key) return key == "CONSCROLL" and "after" or "prompt" end
OptionsManager.isOption = function(key, value) return OptionsManager.getOption(key) == value end
injury.getRollMode = function() return injury.MODE_MANUAL end
appliedAction = false
consciousness.onStrenuousActionResolved(actor, nil, {sType="ability", sGurpsContest="7"})
assert(not appliedAction, "a passive contest response asked for a consciousness roll")
consciousness.onStrenuousActionResolved(actor, nil, {sType="ability"})
assert(appliedAction)
print("PASS only the combatant's own actions ask for a consciousness roll afterwards")
OptionsManager.getOption = function(key) return key == "CONSCROLL" and "before" or "prompt" end
for _,host in ipairs({true, false}) do
	Session.IsHost = host
	for _,mode in ipairs({injury.MODE_MANUAL, injury.MODE_HOLD}) do
		injury.getRollMode = function() return mode end
		appliedAction = false
		local count = #messages
		local held = consciousness.holdIfRequired(actor, {{sType="ability"}}, noop)
		assert(held == (mode == injury.MODE_MANUAL), "Off held the player's action")
		if not held then
			assert(not appliedAction and #messages == count)
			consciousness.onStrenuousActionResolved(actor, nil, {sType="ability"})
		end
		if host then
			assert(appliedAction)
		else
			assert(table.remove(messages).sActor == actor.path and #messages == count)
		end
	end
end
Session.IsHost, injury.getRollMode = true, function() return injury.MODE_MANUAL end
print("PASS a player's Off lets the action go ahead and asks for the consciousness check afterwards")

-- The player turns Prompt on while a check waits.
do
	local mode, modifier, pendingNodes = injury.getCombatantMode, consciousness.getRollModifier, manual.getPendingNodes
	local child, immune = DB.getChild, injury.isImmune
	injury.getCombatantMode, injury.isImmune = injury.getRollMode, function() return false end
	consciousness.getRollModifier = function() return 0 end
	for _,held in ipairs({1, 0}) do
		local row = {path=actor.path .. ".injuryrolls.id-" .. held, kind="consciousness", held=held}
		manual.getPendingNodes = function() return {row} end
		applyAction(actor, "", "")
		applyAction(actor, "Pat", "90" .. held)
		local release = table.remove(messages)
		if held == 1 then
			assert(release and release.sId == "901" and release.sGo == "1", "a check held for the GM delayed the action")
		else
			assert(not release, "a prompted check let the action go ahead")
			consciousness.resolveWaiter(actor, true)
			release = table.remove(messages)
			assert(release.sId == "900" and release.sGo == "1")
		end
		consciousness.resolveWaiter(actor, false)
		assert(#messages == 0)
	end
	injury.getCombatantMode, consciousness.getRollModifier, manual.getPendingNodes = mode, modifier, pendingNodes
	DB.getChild, injury.isImmune = child, immune
end
print("PASS a consciousness check held while the option was Off never delays a later action")

CombatManager.isActive = function() return true end
EffectManagerGURPS4e.getEffectConditionGroups = function() return {Posture=true} end
local posture = {isactive=1, label="Prone"}
appliedAction = false
consciousness.applyForcedPostureChange(function() consciousness.onEffectDelete(posture) end)
consciousness.onPreCombatantDeleted(actor)
consciousness.onEffectDelete(posture)
assert(not appliedAction, "clearing effects or deleting a combatant asked for a consciousness roll")
consciousness.onCombatantDeleted(actor)
consciousness.onEffectDelete(posture)
assert(appliedAction)
print("PASS bulk effect clearing and combatant deletion never count as standing up")

local stunned = true
injury.getStunEffect = function(kind) return kind == "stun" and "Physical Stun" or nil end
injury.hasEffect = function() return stunned end
RequestManager.getActiveOwner = noop
thrown = {}
for _ = 1,3 do
	queue.enqueue(actor, {sType="injuryroll", sKind="stun", nMod=0})
end
queue.startQueue(actor)
assert(#thrown == 1)
stunned = false
queue.onThrownResult(thrown[1].sThrownId, "valid")
assert(#thrown == 1)
queue.enqueue(actor, {sType="injuryroll", sKind="stun", nMod=0})
queue.startQueue(actor)
assert(#thrown == 1)
print("PASS queued stun recovery rolls stop once the stun effect is gone")
