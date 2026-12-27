-- Automatic attack resolution: the reported outcome and its one chat summary.
local world = newDefenseWorld()
local pc, ct, foe, other = world.pc, world.ct, world.foe, world.other
local sheet, finish, pending, reply = world.sheet, world.finish, world.pending, world.reply
local open, take, resolved, setScope = world.open, world.take, world.resolved, world.setScope
local queue = DefenseQueueManager
local results = {}
Interface.getString = function(k) return defenseStrings[k] or k end
Comm.deliverChatMessage = function(msg,user)
	if world.isDefenseRequest(msg.text) then return end
	assert(user==nil or user=="")
	assert(Session.IsHost and msg.secret==(user=="") and msg.font=="chat_record_share")
	assert(not msg.dice and not msg.type and msg.sender=="Orc ► Knight")
	table.insert(results,msg)
end
setScope("all")

local function checkOutcome(t, attackMargin, defense, defenseMargin)
	assert(t.tAttack.nMargin == attackMargin and t.sDefense == defense)
	assert((t.tDefense and t.tDefense.nMargin) == defenseMargin)
end
local function checkChat(private, text, hits)
	local msg = assert(table.remove(results,1))
	local header = "[ATTACK] Test (Strike)" .. (hits and (" ["..hits.." hits]") or "")
	assert(#results==0 and msg.secret==private and msg.text==header.."\n"..text,msg.text)
	assert(msg.icon==(text:find("Hit! ]",1,true) and "action_hit" or "action_miss"),msg.icon)
end

case("each GM resolution reports both checks once", function()
	open(other,9)
	sheet("weaponparry")
	local duplicate = world.thrown
	finish()
	checkOutcome(take("defended",0),4,"parry",1)
	queue.onDefenseResult(pc,duplicate)
	assert(not next(resolved))
	open(foe,10,nil,true)
	queue.performPending(pending()[1],"dodge")
	finish()
	local t = take("hit",1)
	assert(t.bSecret)
	checkOutcome(t,3,"dodge",-1)
	open(foe,17)
	t = take("miss",0)
	checkOutcome(t,-4)
	assert(t.tAttack.bCriticalFailure)
	open(foe,4)
	t = take("criticalhit",1)
	checkOutcome(t,9)
	assert(t.tAttack.bCriticalSuccess)
end)

case("resolution results for player defenses, legacy acknowledgements, cleared entries and remaining burst hits", function()
	open(other,10)
	Session.IsHost = false
	sheet("dodge")
	finish()
	checkOutcome(take("defended",0),3,"dodge",1)
	open(foe,10)
	Session.IsHost = false
	sheet("weaponparry")
	finish()
	checkOutcome(take("hit",1),3,"parry",-1)
	open(other,10)
	local legacy = world.create(world.path(pc,"gurps_defense_answers",DB.getName(pending()[1])))
	legacy.value = ct.path
	queue.onPlayerDefenseResult(legacy)
	checkOutcome(take("unreported"),3)
	open(other,10)
	queue.removePending(pending()[1])
	checkOutcome(take("cancelled"),3)
	for _,total in ipairs({9,4}) do
		open(other,total,3)
		queue.performPending(pending()[1],"dodge")
		finish()
		checkOutcome(take(total==4 and "criticalhit" or "hit",1),13-total,"dodge",1)
	end
end)

case("automatic attack resolution always sends one final result for GM and player defenses", function()
	open(other,14)
	take("miss",0)
	checkChat(false,"[ Failure! ] by 1")
	open(other,4)
	take("criticalhit",1)
	checkChat(false,"[ Critical Hit! ] No defense allowed")
	open(other,9)
	assert(#results==0)
	Session.IsHost=false
	sheet("weaponparry")
	local roll=world.thrown
	finish()
	local outcome=take("defended",0)
	checkChat(false,"[DEFENSE] Parry — Success by 1\n[ Defended! ]")
	AttackResultChat.onResolved(outcome)
	Session.IsHost=true
	queue.onDefenseResult(pc,roll)
	assert(#results==0)
	open(foe,10)
	queue.performPending(pending()[1],"dodge")
	finish()
	take("hit",1)
	checkChat(false,"[DEFENSE] Dodge — Failure by 1\n[ Hit! ]")
end)

case("melee and single-shot ranged outcomes preserve defense margins for critical, exact and automatic results", function()
	open(other,9)
	Session.IsHost=false
	sheet("parry")
	finish({1,1,2})
	take("defended",0)
	checkChat(false,"[DEFENSE] Parry — Critical success by 7\n[ Defended! ]")
	open(other,9)
	Session.IsHost=false
	sheet("block")
	finish({4,4,5})
	take("hit",1)
	checkChat(false,"[DEFENSE] Block — Failure by 2\n[ Hit! ]")
	open(other,9,1)
	queue.performPending(pending()[1],"dodge")
	finish({3,4,4})
	take("defended",0)
	checkChat(false,"[DEFENSE] Dodge — Success by 0\n[ Defended! ]")
	open(other,9,1)
	queue.performPending(pending()[1],"dodge")
	finish({6,6,6})
	take("hit",1)
	checkChat(false,"[DEFENSE] Dodge — Critical failure by 7\n[ Hit! ]")
	open(other,9)
	queue.onDefenseResult(pc,{sPendingDefense=pending()[1].path,sType="parry",nTotal=17,nTarget=18})
	take("hit",1)
	checkChat(false,"[DEFENSE] Parry — Failure by 0\n[ Hit! ]")
end)

case("final chat keeps secret and tower rolls, hidden participants and CoreRPG restricted results local", function()
	world.reveal="off"
	open(other,9)
	queue.performPending(pending()[1],"dodge")
	world.thrown=hiddenThrow(pc,other,world.thrown,10)
	finish()
	assert(not take("defended",0).bSecret)
	checkChat(false,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
	world.reveal="on"

	for _,actor in ipairs({other,ct}) do
		actor.hidden=true
		open(other,9)
		actor.hidden=false
		queue.performPending(pending()[1],"dodge")
		assert(world.thrown.bSecret,"revealing a participant exposed the pending defense roll")
		finish()
		take("defended",0)
		checkChat(true,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
		open(other,9)
		queue.performPending(pending()[1],"dodge")
		actor.hidden=true
		finish()
		actor.hidden=false
		take("defended",0)
		checkChat(true,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
	end
	open(other,4,nil,true)
	take("criticalhit",1)
	checkChat(true,"[ Critical Hit! ] No defense allowed")
	for _,flag in ipairs({"bTower","bSecret"}) do
		open(other,9)
		queue.performPending(pending()[1],"dodge")
		world.thrown[flag]=true
		finish()
		take("defended",0)
		checkChat(true,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
	end
	for _,setting in ipairs({"off","pconly","pc","on"}) do
		world.sharing=setting
		open(other,17)
		take("miss",0)
		checkChat(setting=="off","[ Critical Failure! ] by 4")
		local friendly = setting~="off"
		assert(AttackResolutionManager.isPublic(pc,foe)==friendly and AttackResolutionManager.isPublic(foe,pc)==friendly)
		assert(AttackResolutionManager.isPublic(foe,other)==(setting=="on"), "players saw an enemy fight on "..setting)
		assert(not AttackResolutionManager.isPublic(foe,pc,true))
		for _,actor in ipairs({foe,ct}) do
			actor.hidden=true
			assert(not AttackResolutionManager.isPublic(foe,pc))
			actor.hidden=false
		end
	end
end)

case("a delayed GM chat drop preserves hidden attacker privacy after reveal", function()
	other.hidden=true
	local msg={}
	queue.outputAttackResult(msg,other,nil,{sType="melee",sWeapon="Test",sMode="Strike"},9,13)
	assert(#results==0 and #pending()==0)
	other.hidden=false
	local drag={getMetaData=function() return msg.type:match("melee:(.+)$") end,getSecret=function() return false end}
	assert(queue.onChatAttackDrop({sTargetPath=ct.path,draginfo=drag}))
	queue.performPending(pending()[1],"dodge")
	finish()
	assert(take("defended",0).bSecret)
	checkChat(true,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
end)

case("a hit rolled without a target resolves once on each defender it is dropped on, critical or not", function()
	local function dropOn(key, target)
		assert(queue.onChatAttackDrop({sTargetPath=target.path,draginfo={getMetaData=function() return key end,getSecret=function() return false end}}))
	end
	for _,total in ipairs({10,4}) do
		local msg = {}
		queue.outputAttackResult(msg,other,nil,{sType="melee",sWeapon="Test",sMode="Strike"},total,13)
		assert(not next(resolved) and #pending()==0)
		local key = msg.type:match("melee:(.+)$")
		for _ = 1,2 do
			dropOn(key,ct)
			if total==10 and pending()[1] then queue.markUndefended(pending()[1]) end
		end
		assert(take(total==4 and "criticalhit" or "hit",1).sDefender==ct.path)
		checkChat(false,total==4 and "[ Critical Hit! ] No defense allowed" or "[DEFENSE] Not defended\n[ Hit! ]")
	end
	local msg = {}
	queue.outputAttackResult(msg,other,nil,{sType="melee",sWeapon="Test",sMode="Strike"},4,13)
	setScope("off")
	dropOn(msg.type:match("melee:(.+)$"),ct)
	setScope("all")
	assert(not next(resolved) and #pending()==0)
	dropOn(msg.type:match("melee:(.+)$"),ct)
	take("criticalhit",1)
	checkChat(false,"[ Critical Hit! ] No defense allowed")
	queue.outputAttackResult(msg,other,nil,{sType="melee",sWeapon="Test",sMode="Strike"},17,13)
	assert(msg.type=="gurps_attack_result:melee:-")
	dropOn("-",ct)
	assert(not next(resolved) and #pending()==0 and #results==0)
end)

case("burst chat reports avoided and remaining hits for partial, complete and private critical results", function()
	for _,total in ipairs({9,4}) do
		open(other,total,3)
		Session.IsHost=false
		sheet("parry")
		finish()
		take(total==4 and "criticalhit" or "hit",1)
		checkChat(false,"[DEFENSE] Parry — Success by 1\n"..
			(total==4 and "[ Critical Hit! ]" or "[ Hit! ]").." 1 of 3 hit, 2 avoided",3)
	end
	open(foe,10,3)
	queue.performPending(pending()[1],"dodge")
	finish()
	take("hit",3)
	checkChat(false,"[DEFENSE] Dodge — Failure by 1\n[ Hit! ] All 3 hit",3)
	open(other,9,3)
	queue.performPending(pending()[1],"dodge")
	finish({3,4,4})
	take("hit",2)
	checkChat(false,"[DEFENSE] Dodge — Success by 0\n[ Hit! ] 2 of 3 hit, 1 avoided",3)
	open(other,9,5)
	queue.performPending(pending()[1],"dodge")
	finish({3,3,3})
	take("hit",2)
	checkChat(false,"[DEFENSE] Dodge — Success by 2\n[ Hit! ] 2 of 5 hit, 3 avoided",5)
	open(other,9,3)
	Session.IsHost=false
	sheet("dodge")
	finish()
	take("hit",1)
	checkChat(false,"[DEFENSE] Dodge — Success by 1\n[ Hit! ] 1 of 3 hit, 2 avoided",3)
	open(other,9,3)
	queue.performPending(pending()[1],"dodge")
	finish({3,3,3})
	take("defended",0)
	checkChat(false,"[DEFENSE] Dodge — Success by 2\n[ Defended! ] All 3 hits avoided",3)
	queue.outputAttackResult({secret=true},other,pc,{sType="ranged",sWeapon="Ranged",sMode="Swing"},4,13,3)
	queue.performPending(pending()[1],"dodge")
	finish({1,2,2})
	take("criticalhit",1)
	local criticalMsg=assert(table.remove(results,1))
	assert(#results==0 and criticalMsg.secret and criticalMsg.text==[=[
[ATTACK] Ranged (Swing) [3 hits]
[DEFENSE] Dodge — Success by 6
[ Critical Hit! ] 1 of 3 hit, 2 avoided]=],criticalMsg.text)
	open(other,4,4)
	queue.performPending(pending()[1],"dodge")
	finish()
	take("criticalhit",2)
	checkChat(false,"[DEFENSE] Dodge — Success by 1\n[ Critical Hit! ] 2 of 4 hit, 2 avoided",4)
end)

case("final chat skips cancelled, unreported and disabled results", function()
	open(other,10)
	reply(DB.getName(pending()[1]),ct.path)
	take("unreported")
	open(other,10)
	queue.removePending(pending()[1])
	take("cancelled")
	setScope("off")
	open(other,17)
	assert(#results==0 and not next(resolved))
end)
