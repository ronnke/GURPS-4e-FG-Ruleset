-- Exercise the real injury result, pending row and automatic reply paths.
local function noop() end
local function identity(v) return v end
local actor = {path="combattracker.list.id-1",name="id-1",owner="Pat",
	["attributes.health"]=11,["attributes.intelligence"]=12}
local rows, wire, chat = {}, {}, {}
local sharing, reveal, immune, due = "on", "on", false, true
Session = {IsHost=true,UserName="GM"}
OptionsManager = {
	getOption=function(k) assert(k=="SHRR") return sharing end,
	isOption=function(k,v) return k=="REVL" and v==reveal end,
}
DB = {
	getValue=function(n,k,d) return n[k] or d end,
	getName=function(n) return n.name end, getOwner=function(n) return n.owner end,
	getChild=function() return actor end, getPath=function(n) return n.path end,
	deleteNode=function(n) rows[n.path]=nil end,
}
ActorManager = {
	resolveActor=function(v) if v==actor or v==actor.path then return actor end end,
	resolveDisplayName=function() return "Knight" end,
	getOwner=DB.getOwner, isOwner=function() return Session.UserName==actor.owner end,
	getCTNode=identity, getCreatureNode=identity, getCTNodeName=function(a) return a.path end,
	isPC=function(a) return a==actor and not actor.npc end,
	isFaction=function(_,f) return f=="friend" end, isVisible=function() return not actor.hidden end,
}
User = {getActiveUsers=function() return {"Pat"} end,getActiveIdentities=function() return {actor.name} end}
Interface = {getString=function(key) return assert(injuryStrings[key],key) end}
CombatManager.isCTHidden=function(a) return a.hidden end
Comm = {
	deliverOOBMessage=function(m) table.insert(wire,m) end,
	deliverChatMessage=function(m,user) table.insert(chat,{msg=m,user=user}) end,
	addChatMessage=function(m) table.insert(chat,{msg=m,localOnly=true}) end,
}
ActionsManager.createActionMessage=function(_,r) return {text=r.sDesc,dice=r.aDice,secret=r.bSecret} end
local injury, queue = ActionInjury, InjuryRollQueueManager
injury.onInit()
queue.onInit()
InjuryRollPendingManager.findPendingNode=function(path) return rows[path] end
EffectManagerGURPS4e.getEffectNodesByName=function() return {} end
EffectManagerGURPS4e.isImmuneToEffect=function() return immune end
EffectManagerGURPS4e.addAutoCondition=noop
EffectManagerGURPS4e.removeEffectsByName=noop
injury.removeUnneededPending=noop
injury.isDown=function() return false end
ConsciousnessManager.isAtZeroOrBelow=function() return due end
ConsciousnessManager.getRollModifier=function() return 0 end
ConsciousnessManager.useEffect=noop
local function roll(kind,total)
	local r=injury.getRoll(actor,kind,0)
	r.nTotal=total
	return r
end
local function check(text,private)
	assert(#chat==2 and chat[1].msg.dice,"expected the original dice followed by one summary")
	local summary=chat[2].msg
	assert(summary.text==text,summary.text)
	assert(summary.font=="chat_record_share" and summary.sender=="Knight" and not summary.dice and not summary.type)
	assert(summary.secret==private and (chat[2].localOnly or false)==private)
	chat={}
end
for _,case in ipairs({
	{"death",7,"[DEATH ROLL] Success by 4\n[Survives]"},
	{"knockdown",12,"[KNOCKDOWN] Failure by 1\n[Physically stunned and knocked down; drops anything held]"},
	{"stun",4,"[PHYSICAL STUN RECOVERY] Critical success by 7\n[Recovers from physical stun]"},
	{"mentalstun",18,"[MENTAL STUN RECOVERY] Critical failure by 6\n[Still mentally stunned]"},
	{"consciousness",11,"[CONSCIOUSNESS] Success by 0\n[Stays conscious]"},
}) do
	injury.onRoll(actor,nil,roll(case[1],case[2]))
	check(case[3],false)
end
immune=true
injury.onRoll(actor,nil,roll("death",15))
check("[DEATH ROLL] Failure by 4\n[Survives]",false)
immune=false
due=false
injury.onRoll(actor,nil,roll("consciousness",12))
assert(#chat==0)
print("PASS bold injury summaries use the final outcome, check margin and critical results for all five roll kinds")

local success="[DEATH ROLL] Success by 4\n[Survives]"
reveal="off"
local gmRoll=roll("death",7)
ActionsManagerGURPS4e.markHiddenGMDice(gmRoll)
gmRoll.bSecret=true -- CoreRPG hides GM dice at launch.
injury.onRoll(actor,nil,gmRoll)
check(success,false)
reveal="on"
for _,flag in ipairs({"bTower","sHidden","bSecret","restricted","hidden","npc"}) do
	local r=roll("death",7)
	if flag=="restricted" then sharing="off"
	elseif flag=="hidden" then actor.hidden=true
	elseif flag=="npc" then actor.npc,reveal=true,"off"
	else r[flag]=flag=="sHidden" and "1" or true end
	injury.onRoll(actor,nil,r)
	check(success,true)
	actor.hidden,actor.npc,sharing,reveal=nil,nil,"on","on"
end
print("PASS tower, private, hidden and restricted injury summaries stay local to the GM")

local function reply(r)
	Session.IsHost,Session.UserName=false,"Pat"
	injury.onRoll(actor,nil,r)
	assert(#chat==1 and chat[1].msg.dice and #wire==1)
	Session.IsHost,Session.UserName=true,"GM"
	local msg=table.remove(wire)
	assert(OOBManager.processOOBMessage(msg))
	assert(OOBManager.processOOBMessage(msg))
end
queue.throw(actor,roll("death",7))
local automatic=roll("death",7)
automatic.sThrownId=table.remove(wire).sId
reply(automatic)
check(success,false)
local manual=roll("death",7)
manual.sType=injury.ACTION_TYPE_MANUAL
manual.sPendingNode=actor.path..".injuryrolls.id-1"
rows[manual.sPendingNode]={kind="death",path=manual.sPendingNode}
reply(manual)
check(success,false)
assert(not rows[manual.sPendingNode])
print("PASS automatic and manual player replies produce one host summary despite duplicate delivery")

withDisplayFailure(ActionsManagerGURPS4e,"outputRollMessage",{"injury roll"},function()
	injury.onRoll(actor,nil,roll("death",7))
end)
assert(#chat==1 and chat[1].msg.font=="chat_record_share" and chat[1].msg.text==success)
chat={}
local recovered=false
EffectManagerGURPS4e.removeEffectsByName=function(_,name) recovered=name=="Physical Stun" end
withDisplayFailure(ActionsManagerGURPS4e,"outputResultSummary",{"injury summary"},function()
	injury.onRoll(actor,nil,roll("stun",7))
end)
assert(recovered and #chat==1 and chat[1].msg.dice)
print("PASS a failed injury summary preserves the original roll and applies recovery")
