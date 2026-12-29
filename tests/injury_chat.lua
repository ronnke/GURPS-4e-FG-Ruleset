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
Interface = {getString=function(key) return (assert(injuryStrings[key],key)) end}
CombatManager.isCTHidden=function(a) return a ~= nil and a.hidden end
Comm = {
	deliverOOBMessage=function(m) table.insert(wire,m) end,
	deliverChatMessage=function(m,user) table.insert(chat,{msg=m,user=user}) end,
}
ActionsManager.createActionMessage=function(_,r) return {text=r.sDesc,dice=r.aDice,secret=r.bSecret} end
do
	local parsePart=EffectManager.parseEffectCompSimple
	EffectManager.parseEffectCompSimple=function(s) return EffectAmountManager.parseEffectCompSimple(s,parsePart) end
end
local injury, queue = ActionInjury, InjuryRollQueueManager
injury.onInit()
queue.onInit()
InjuryRollPendingManager.findPendingNode=function(path) return rows[path] end
InjuryRollPendingManager.getPendingNodes=function() return {} end
EffectManagerGURPS4e.getEffectNodesByName=function() return {} end
EffectQueryManagerGURPS4e.isImmuneToEffect=function(_,effect) return immune==true or (immune and immune[effect.sName]) or false end
EffectManagerGURPS4e.addAutoCondition=noop
EffectManagerGURPS4e.removeEffectsByName=noop
EffectRecoveryManager.hasEffect=function() return true end
EffectRecoveryManager.removeEffects=noop
injury.removeUnneededPending=noop
injury.isDown=function() return false end
ConsciousnessManager.isAtZeroOrBelow=function() return due end
ConsciousnessManager.getRollModifier=function() return 0 end
ConsciousnessManager.useEffect=noop
local function roll(kind,total)
	local recovery=({stun="Physical Stun; RECOVER: HT on end",mentalstun="Mental Stun; RECOVER: IQ on end"})[kind]
	local r=injury.getRoll(actor,recovery and "recovery" or kind,0,nil,nil,nil,recovery)
	r.nTotal=total
	return r
end
local icons={["DEATH ROLL"]="action_death",KNOCKDOWN="action_knockdown",CONSCIOUSNESS="action_consciousness",
	["PHYSICAL STUN RECOVERY"]="action_stun",["MENTAL STUN RECOVERY"]="action_stun"}
local function check(text,private)
	assert(#chat==2 and chat[1].msg.dice,"expected the original dice followed by one summary")
	local summary=chat[2].msg
	assert(summary.text==text,summary.text)
	assert(summary.font=="chat_record_share" and summary.sender=="Knight" and not summary.dice and not summary.type)
	assert(summary.secret==private and (chat[2].user=="")==private)
	local icon=assert(icons[text:match("^%[(.-)%]")])
	assert(chat[1].msg.icon==icon and summary.icon=="action_notice","the dice show "..icon.." and the summary shows a notice")
	chat={}
end
for _,case in ipairs({
	{"death",7,"[DEATH ROLL]\n[ Success! ] by 4\nSurvives!"},
	{"knockdown",12,"[KNOCKDOWN]\n[ Failure! ] by 1\nPhysically Stunned and knocked down; drops anything held!"},
	{"stun",4,"[PHYSICAL STUN RECOVERY]\n[ Critical Success! ] by 7\nRecovers from Physical Stun!"},
	{"mentalstun",18,"[MENTAL STUN RECOVERY]\n[ Critical Failure! ] by 6\nDoes not recover from Mental Stun!"},
	{"consciousness",11,"[CONSCIOUSNESS]\n[ Success! ] by 0\nStays conscious!"},
}) do
	injury.onRoll(actor,nil,roll(case[1],case[2]))
	check(case[3],false)
end
immune=true
injury.onRoll(actor,nil,roll("death",15))
check("[DEATH ROLL]\n[ Failure! ] by 4\nSurvives!",false)
do
	local isOption=OptionsManager.isOption
	for _,case in ipairs({
		-- immunities, the outcome of a failure by 1 to 4, then by 1, 2, 3 and 4 with Graded Knockdown
		{"", "Physically Stunned and knocked down; drops anything held!", "Physically Stunned!", "Physically Stunned and kneeling!",
			"Physically Stunned, kneeling and disarmed!", "Physically Stunned, knocked down and disarmed!"},
		{"Physical Stun", "Knocked down; drops anything held!", "No Knockdown or Stun!", "Kneeling!", "Kneeling and disarmed!", "Knocked down and disarmed!"},
		{"Prone", "Physically Stunned; drops anything held!", "Physically Stunned!", "Physically Stunned and kneeling!",
			"Physically Stunned, kneeling and disarmed!", "Physically Stunned and disarmed!"},
		{"Kneeling", "Physically Stunned and knocked down; drops anything held!", "Physically Stunned!", "Physically Stunned!",
			"Physically Stunned and disarmed!", "Physically Stunned, knocked down and disarmed!"},
		{"Disarmed", "Physically Stunned and knocked down!", "Physically Stunned!", "Physically Stunned and kneeling!",
			"Physically Stunned and kneeling!", "Physically Stunned and knocked down!"},
		{"Physical Stun, Prone", "Drops anything held!", "No Knockdown or Stun!", "Kneeling!", "Kneeling and disarmed!", "Disarmed!"},
		{"Physical Stun, Prone, Kneeling, Disarmed", "No Knockdown or Stun!", "No Knockdown or Stun!", "No Knockdown or Stun!", "No Knockdown or Stun!", "No Knockdown or Stun!"},
	}) do
		immune={}
		for name in case[1]:gmatch("[^,]+") do immune[name:match("^%s*(.*)$")]=true end
		for margin=1,4 do
			OptionsManager.isOption=isOption
			injury.onRoll(actor,nil,roll("knockdown",11+margin))
			check(("[KNOCKDOWN]\n[ Failure! ] by %d\n%s"):format(margin,case[2]),false)
			OptionsManager.isOption=function(k,v) return k==injury.OPTION_GRADED_KNOCKDOWN and v=="on" or isOption(k,v) end
			injury.onRoll(actor,nil,roll("knockdown",11+margin))
			check(("[KNOCKDOWN]\n[ Failure! ] by %d\n%s"):format(margin,case[margin+2]),false)
		end
	end
	OptionsManager.isOption=isOption
	immune={["Mortally Wounded"]=true}
	injury.onRoll(actor,nil,roll("death",12))
	check("[DEATH ROLL]\n[ Failure! ] by 1\nSurvives!",false)
	print("PASS a failed knockdown or death roll names only the conditions that the combatant is not immune to")
end
immune=false
due=false
injury.onRoll(actor,nil,roll("consciousness",12))
assert(#chat==0)
print("PASS bold injury summaries use the final outcome, check margin and critical results for every kind of roll")

local success="[DEATH ROLL]\n[ Success! ] by 4\nSurvives!"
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

do
	for _,pending in ipairs({false,true}) do
		local msg={sUser="Pat",sActor=actor.path,sKind="death",sTotal="18",sOutcome="death_success",sPrivate="0"}
		if pending then
			msg.sPendingNode=manual.sPendingNode
			rows[msg.sPendingNode]={kind="death",path=msg.sPendingNode}
		else
			queue.throw(actor,roll("death",18))
			msg.sThrownId=table.remove(wire).sId
		end
		injury.handleResult(msg)
		assert(#chat==0)
		msg.sTarget="11"
		injury.handleResult(msg)
		assert(#chat==1 and chat[1].msg.text:find("Dies!",1,true))
		chat={}
	end
	print("PASS host derives pending and automatic death outcomes from valid numbers")
end

for _,hides in ipairs({true,false}) do
	actor.hidden=not hides
	local r=roll("death",7)
	assert((r.bSecret==true)==not hides)
	actor.hidden=hides
	for _,host in ipairs({true,false}) do
		if host or hides then
			Session.IsHost=host
			injury.onRoll(actor,nil,r)
			Session.IsHost=true
			assert(chat[1].msg.dice and chat[1].msg.secret and chat[1].user=="","dice in flight were shown for a hidden combatant")
			chat,wire={},{}
		end
	end
end
actor.hidden=nil
print("PASS dice in flight stay with the GM when their combatant was hidden at the throw or the landing")

do
	local mortal="[DEATH ROLL]\n[ Failure! ] by 1\nMortally Wounded: incapacitated and dying!"
	local dead="[DEATH ROLL]\n[ Failure! ] by 1\nDies!"
	local has,add,isDead=EffectManager.hasCondition,EffectManagerGURPS4e.addAutoCondition,injury.isDead
	local conditions,stale={},false
	EffectManager.hasCondition=function(_,name) return conditions[name]==true and (Session.IsHost or not stale) end
	EffectManagerGURPS4e.addAutoCondition=function(_,name) conditions[name]=true end
	injury.isDead=function() return conditions["Dead"]==true end

	for _,case in ipairs({
		-- mortally wounded already, immune to Dead, roll, summary, dies
		{false,false,12,mortal,false}, {true,false,12,dead,true}, {true,false,13,(dead:gsub("by 1","by 2")),true},
		{true,false,7,success,false}, {true,true,12,"[DEATH ROLL]\n[ Failure! ] by 1\nSurvives!",false},
	}) do
		conditions={["Mortally Wounded"]=case[1]}
		immune=case[2]
		injury.onRoll(actor,nil,roll("death",case[3]))
		assert(chat[1].msg.text:find(case[4]:match("[^\n]+$"),1,true),chat[1].msg.text)
		check(case[4],false)
		assert(injury.isDead()==case[5],case[4])
	end
	immune=false
	print("PASS any failed death roll kills a mortally wounded combatant unless they are immune")

	for _,late in ipairs({false,true}) do
		conditions,stale={},late
		queue.enqueue(actor,roll("death",12))
		queue.enqueue(actor,roll("death",12))
		queue.startQueue(actor)
		for i,summary in ipairs({mortal,dead}) do
			assert(#wire==1,"death rolls from one hit are thrown one at a time")
			local thrown=roll("death",12)
			thrown.sThrownId=table.remove(wire).sId
			reply(thrown)
			local own=chat[1].msg.text
			assert((own:find("Dies!",1,true)~=nil)==(i==2 and not late),own)
			check(summary,false)
			assert(conditions["Mortally Wounded"] and injury.isDead()==(i==2),"a repeated answer counted as a second failure")
		end
		assert(#wire==0)
	end
	EffectManager.hasCondition,EffectManagerGURPS4e.addAutoCondition,injury.isDead=has,add,isDead
	print("PASS two death rolls from one hit resolve in order and the host decides when a player's effects lag")
end

withDisplayFailure(ActionsManagerGURPS4e,"outputRollMessage",{"injury roll"},function()
	injury.onRoll(actor,nil,roll("death",7))
end)
assert(#chat==1 and chat[1].msg.font=="chat_record_share" and chat[1].msg.text==success)
chat={}
local recovered=false
EffectRecoveryManager.removeEffects=function(who,name) recovered=who==actor and name=="Physical Stun; RECOVER: HT on end" end
withDisplayFailure(ActionsManagerGURPS4e,"outputResultSummary",{"injury summary"},function()
	injury.onRoll(actor,nil,roll("stun",7))
end)
assert(recovered and #chat==1 and chat[1].msg.dice)
print("PASS a failed injury summary preserves the original roll and applies recovery")

chat={}
injury.hasEffect=function() return false end
injury.isImmune=function() return false end
InjuryManager.hasAutoConditions=function() return true end
ActorManagerGURPS4e.getHitPoints=function() return 10 end
EffectManagerGURPS4e.getConditionEffect=function(name) return {sName=name} end
EffectManager={addEffectByTable=noop,isGMEffect=function() return false end,hasCondition=function() return false end}
for lost,text in pairs({[60]="[DEATH]\n[ At -5xHP or worse! ] Dies",[110]="[DESTROYED]\n[ At -10xHP or worse! ] Destroyed"}) do
	for _,private in ipairs({false,true}) do
		injury.applyDeathByInjury(actor,lost,private)
		local entry=table.remove(chat)
		assert(#chat==0 and entry.msg.text==text and entry.msg.sender=="Knight",entry.msg.text)
		assert(entry.msg.icon=="action_notice")
		assert((entry.msg.secret==true)==private and (entry.user=="")==private)
	end
end
print("PASS automatic death and destruction name the combatant once and respect privacy")

local foe={path="combattracker.list.id-2",name="id-2",foe=true}
ActorManager.isFaction=function(a) return not a.foe end
ActorManager.resolveDisplayName=function(a) return a.foe and "Orc" or "Knight" end
ActorManager.getCreatureNodeName=function(a) return a and a.path end
ActionsManager.getShowResultToPlayer=function() return sharing=="on" end
local function applied(source,target,data)
	ActionsManagerGURPS4e.outputInjuryResult(source,target,data)
	local sent=chat
	chat={}
	return sent
end
for _,case in ipairs({
	{foe,actor,{sPool="HP",nDelta=12,sNotes="Major Wound; -5 Knockdown"},"Orc ► Knight","[INJURY]\n[ 12 HP Lost! ]\nMajor Wound; -5 Knockdown"},
	{foe,actor,{sPool="FP",nDelta=3},"Orc ► Knight","[INJURY]\n[ 3 FP Lost! ]"},
	{nil,actor,{sPool="HP",nDelta=2},"Knight","[INJURY]\n[ 2 HP Lost! ]"},
	{actor,actor,{sPool="HP",nDelta=2},"Knight","[INJURY]\n[ 2 HP Lost! ]"},
	{nil,actor,{sPool="HP",nDelta=-5,bHealing=true,rHealer=foe,sNotes="Heal"},"Orc ► Knight","[HEALING]\n[ 5 HP Restored! ]\nHeal"},
	{foe,actor,{sPool="CP",nDelta=4},"Orc ► Knight","[CONTROL POINTS]\n[ 4 CP Gained! ]"},
	{nil,actor,{sPool="CP",nDelta=-3,bHealing=true,rHealer=foe,sNotes="Grapple"},"Orc ► Knight","[CONTROL POINTS]\n[ 3 CP Lost! ]\nGrapple"},
}) do
	local sent=applied(case[1],case[2],case[3])
	assert(#sent==1 and not sent[1].user and sent[1].msg.sender==case[4],sent[1].msg.sender)
	assert(sent[1].msg.text==case[5],sent[1].msg.text)
	assert(sent[1].msg.icon=="action_notice")
end
for _,case in ipairs({
	{{sPool="HP",nDelta=0},"[INJURY]\n[ No Injury! ]","[INJURY]\n[ No Injury! ]"},
	{{sPool="CP",nDelta=0},"[CONTROL POINTS]\n[ No Control Points! ]","[CONTROL POINTS]\n[ No Control Points! ]",true},
	{{sPool="HP",nDelta=7},"[INJURY]\n[ 7 HP Lost! ]","[INJURY]\n[ Injured! ]"},
	{{sPool="CP",nDelta=4},"[CONTROL POINTS]\n[ 4 CP Gained! ]","[CONTROL POINTS]\n[ Controlled! ]",true},
	{{sPool="CP",nDelta=-4,bHealing=true},"[CONTROL POINTS]\n[ 4 CP Lost! ]","[CONTROL POINTS]\n[ Control Reduced! ]",true},
	{{sPool="HP",nDelta=-5,bHealing=true},"[HEALING]\n[ 5 HP Restored! ]","[HEALING]\n[ Healed! ]",true},
}) do
	sharing=case[4] and "off" or "on"
	local sent=applied(actor,foe,case[1])
	assert(#sent==2 and sent[1].user=="" and sent[1].msg.secret and sent[1].msg.text==case[2],sent[1].msg.text)
	assert(type(sent[2].user)=="table" and sent[2].msg.text==case[3] and sent[2].msg.sender=="Knight ► Orc",sent[2].msg.text)
	assert(sent[1].msg.icon=="action_notice" and sent[2].msg.icon=="action_notice")
end
sharing,foe.hidden="on",true
local sent=applied(nil,actor,{sPool="HP",nDelta=-5,bHealing=true,rHealer=foe})
assert(#sent==1 and not sent[1].user and sent[1].msg.sender=="Knight","a hidden healer was named in public")
sent=applied(foe,actor,{sPool="HP",nDelta=5})
assert(#sent==1 and sent[1].user=="" and sent[1].msg.sender=="Orc ► Knight")
foe.hidden=nil
print("PASS applied injury, healing and control points name both sides and keep amounts and hidden sources private")
