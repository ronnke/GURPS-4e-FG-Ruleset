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
	getCreatureNode=identity, getCTNode=identity, getCTNodeName=function(a) return a.path end,
	isPC=function(v) return v==actor end,
}
DB = {
	getValue=function(n,k,d) return n[k] or d end, getPath=function(n) return n.path end,
	getOwner=function(n) return n.owner end, getName=function(n) return n.name end,
	getChild=function() return actor end, isOwner=function(n) return n.owner == Session.UserName end,
	deleteNode=function() deleted = deleted + 1 end,
}
User = {getActiveUsers=function() return {"Pat","Jo"} end, getActiveIdentities=function() return {actor.name} end}
Comm = {deliverOOBMessage=function(m,who) m.recipient=who table.insert(messages,m) end, registerSlashHandler=noop}
Interface = {getString=identity}
CombatManager.isCTHidden = function(a) return a.hidden end
ActionsManager.performAction = function(_,a,r) assert(a==actor) table.insert(thrown,r) end
local queue, injury, manual = InjuryRollQueueManagerGURPS4e, ActionInjuryRoll, InjuryRollPendingManagerGURPS4e
local resistance, consciousness = ResistanceManagerGURPS4e, ConsciousnessManagerGURPS4e
injury.onInit()
queue.onInit()
manual.onInit()
resistance.onInit()
injury.isRollNeeded = function() return true end
injury.resolveCombatant = ActorManager.resolveActor
injury.isOutcomeOfKind = function(s,k) return s=="valid" and k=="death" end
injury.applyOutcome = function(a,s,path) table.insert(applied,{actor=a,outcome=s,path=path}) end
local function send(m) assert(OOBManager.processOOBMessage(m)) end
local function request(secret)
	queue.throw(actor,injury.getRoll(actor,"death",0,"",false,secret))
	return table.remove(messages,1)
end
local function reply(m, user)
	return {type=injury.OOB_MSGTYPE_RESULT, sThrownId=m.sId, sUser=user, sActor=m.sActor,
		sKind=m.sKind, sOutcome="valid"}
end
local req = request(false)
assert(req.recipient=="Pat" and queue.isThrown(req.sId))
local invalid = reply(req,"Pat")
invalid.sOutcome = "invalid"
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
queue.onIdentityActivation("other","Pat",false)
assert(queue.isThrown(req.sId))
queue.onIdentityActivation(actor.name,"Pat",false)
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
queue.onUserLogin("Pat",false)
assert(not queue.isThrown(req.sId) and #thrown==4)
print("PASS wrong injury replies, changed ownership, cancellation and disconnect cleanup")

manual.findPendingNode=function(path) if path==pending.path and deleted==0 then return pending end end
local m = {type=injury.OOB_MSGTYPE_RESULT,sPendingNode=pending.path,sUser="Jo",sOutcome="valid",
	sActor=actor.path,sKind="death"}
send(m)
assert(#applied==3)
m.sUser="Pat"
pending.privatechat=1
send(m)
assert(#applied==3)
pending.privatechat=0
send(m)
assert(#applied==4 and applied[4].path==pending.path)
m.type, m.sUser = manual.OOB_MSGTYPE_REMOVE, "Jo"
send(m)
assert(deleted==0)
m.sUser="Pat"
send(m)
send(m)
assert(deleted==1)
local appliedAction
consciousness.applyAction=function() appliedAction=true end
consciousness.handleAction({user="Jo",sActor=actor.path,sId="1"})
assert(not appliedAction and table.remove(messages).sGo=="0")
consciousness.handleAction({user="Pat",sActor=actor.path,sId="2"})
assert(appliedAction)
print("PASS private pending rows, ownership checks, removal and consciousness routing")

local finished=0
resistance.request({actor},"HT",false,function(t) finished=finished+1 assert(#t==0) end)
local challenge=table.remove(messages)
assert(challenge.recipient=="Pat")
actor.owner="Jo"
send({type="gurpsresistresult",sTarget=actor.path,sUser="Pat",sId=challenge.sId,sResult="failed"})
assert(finished==0 and #thrown==5 and thrown[5].sType=="resistance")
resistance.handleResult({sTarget=actor.path,sId=challenge.sId,sResult="passed"},true)
assert(finished==1)
print("PASS resistance ownership changes use a single GM fallback")

actor.owner="Pat"
local stale = request(false)
assert(queue.isThrown(stale.sId))
resistance.request({actor},"HT",false,function(t) assert(#t==0) finished=finished+1 end)
local old = table.remove(messages)
local observed = false
CombatManager.setCustomDeleteCombatantHandler(function() observed = true end)
CombatManager.onDeleteCombatantEvent(actor)
assert(observed and not queue.isThrown(stale.sId) and finished==2)
send(reply(stale,"Pat"))
send({type="gurpsresistresult",sTarget=actor.path,sUser="Pat",sId=old.sId,sResult="failed"})
assert(finished==2 and #applied==4)
print("PASS combatant deletion retires requests and preserves later delete callbacks")

-- Complete a real automatic round trip, including the client result builder.
actor.owner="Pat"
req=request(false)
Session.IsHost, Session.UserName=false,"Pat"
send(req)
local playerRoll=thrown[#thrown]
assert(playerRoll.sThrownId==req.sId)
ActionsManagerGURPS4e.createActionMessage=function() return {text="test"} end
ActionsManagerGURPS4e.setSuccessRollText=function() return 8,11 end
ActionsManagerGURPS4e.outputRollMessage=noop
injury.getOutcome=function() return "valid" end
injury.onRoll(actor,nil,playerRoll)
Session.IsHost, Session.UserName=true,"GM"
local result=table.remove(messages)
send(result)
send(result)
assert(#applied==5 and not queue.isThrown(req.sId))
print("PASS player injury round trip through native OOB dispatch")

-- Ownership of a controlled non-PC is resolved by Core, too. Injury requests
-- and sequence payments remain restricted to PCs.
local isPC = ActorManager.isPC
ActorManager.isPC = function() return false end
appliedAction = false
consciousness.handleAction({user="Pat",sActor=actor.path,sId="3"})
assert(appliedAction and not RequestManagerGURPS4e.ownsPC(actor))
ActorManager.isPC = isPC
print("PASS CoreRPG actor ownership for controlled combatants")
