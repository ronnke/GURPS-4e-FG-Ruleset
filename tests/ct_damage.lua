-- Exercise the real list, row, calculations and application with an in-memory CT.
local function noop() end
local function identity(x) return x end
local actor = {path="combattracker.list.id-1",hitpoints=14,injury=0,fatiguepoints=11,fatigue=1,controlpoints=2}
local hit = {path="hit.1", weapon="Broadsword", mode="Swing", sourcenode="Mira", damagetype="cut",
	damage=10,dr=4,hitlocation="Torso",hardened="None",injurytolerance="None", privatechat=1}
local hits, saved, errors, handlers = {}, nil, {}, {}
Session = { IsHost=true }
Interface = {getString=function(k) assert(damageStrings[k],k) return damageStrings[k] end}
ChatManager = {SystemMessage=function(s) table.insert(errors,s) end}
ActorManager = {resolveActor=identity,getCTNode=identity,getCreatureNode=identity,
	resolveDisplayName=function(v) return v==actor and "Iron Guard" or v end,
	isRecordType=function() return false end,
	isPC=function() return true end}
DB = {
	getValue=function(n,k,d)
		if not k then return n.value end
		return n[k] or d
	end,
	setValue=function(n,k,_,v) n[k]=v end,
	getPath=function(n,k) return k and n.path.."."..k or n.path end,
	getChildList=function(n,k)
		if k then return n[k] or {} end
		local fields={}
		for key,v in pairs(n) do
			if key~="path" then table.insert(fields,{key=key,value=v}) end
		end
		return fields
	end,
	getType=function(f) return type(f.value) end,
	getName=function(f) return f.key end,
	getChild=function(n,k) assert(k=="...") return actor end,
	addHandler=function(p,e,f) handlers[p..e..tostring(f)]=f end,
	removeHandler=function(p,e,f) handlers[p..e..tostring(f)]=nil end,
	deleteNode=function(n)
		assert(n==hit)
		for i,w in ipairs(hits) do
			if w.getDatabaseNode()==n then table.remove(hits,i) break end
		end
		queue.onListChanged()
	end,
	createChild=function(n,k)
		if k then n[k]=n[k] or {} return n[k] end
		local child={}
		table.insert(n,child)
		if n==actor.damage then
			saved=child
			child.path="hit.3"
			hit=child
			table.insert(hits,review)
			queue.onListChanged()
		end
		return child
	end,
}
GameManager.getRecordFieldValue, GameManager.setRecordFieldValue = DB.getValue, DB.setValue
local injury=InjuryManagerGURPS4e
injury.getDamageTarget=function() return actor end
injury.getLocationDR=function(_,s) return s=="Arm" and 3 or 4 end
local pending,spent,shock,manual,reported,undone,automated,queued
local effectDR,scope=0,"all"
injury.getTakenEffects=function()
	return {nDR=effectDR,nVuln=1,nReduce=1,tNotes={},tUsed=spent and {{node={path="effect"},kComp=1}} or {},
		tDamage=pending and {tAdd={{dice={"d6"}}},tMult={},nAdd=0} or nil}
end
EffectManagerGURPS4e.getHitEffectDiceTotal=function() return 0,{} end
EffectManagerGURPS4e.requestHitEffectDice=noop
EffectManagerGURPS4e.getEffectNodesByName=function() return {shock} end
EffectManager.removeEffectByNode=function(_,n) assert(n==shock) shock=nil end
EffectVarManager.getEffectVarFromNode=function() return "single" end
EffectManager.applyEffectExpiration=noop
DB.findNode=identity
ActionsManagerGURPS4e.isInjuryResultPrivate=function(_,_,b) return b end
ActionsManagerGURPS4e.outputInjuryResult=function(_,_,data) reported=data end
-- Run the actual injury callback and request routing. Only stub the roll and effect services.
GameManager.addEventFunction("onInjuryPostApply",ActionInjuryRoll.onInjuryPostApply)
OptionsManager={
	getOption=function(key) assert(key==ActionInjuryRoll.OPTION_SCOPE) return scope end,
	isOption=function(key,value)
		assert(key==ActionInjuryRoll.OPTION_AUTOMATE_KNOCKDOWN and value=="off")
		return not automated
	end,
}
DB.getOwner=noop
injury.applyShock=function() shock={} end
ActionInjuryRoll.applyDeathByInjury=noop
ActionInjuryRoll.isImmune=noop
ActionInjuryRoll.isDown=noop
ActionInjuryRoll.getRoll=function(_,kind)
	assert(kind==ActionInjuryRoll.KIND_KNOCKDOWN)
	return {sKind=kind,nTarget=12}
end
ActionInjuryRoll.remind=noop
InjuryRollQueueManagerGURPS4e.recoverLostRolls=noop
InjuryRollQueueManagerGURPS4e.startQueue=noop
InjuryRollQueueManagerGURPS4e.enqueue=function(_,roll) queued=roll end
InjuryRollPendingManagerGURPS4e.addPending=function(_,roll) manual=roll return manual end
InjuryRollPendingManagerGURPS4e.getPendingNodes=function() return {manual} end
InjuryRollPendingManagerGURPS4e.removePending=function(n) assert(n==manual) manual=nil end
ActionInjuryRoll.deliverMessage=function(_,_,private) assert(private) undone=true end

local function control(k)
	local c={}
	c.setValue=function(v)
		if k=="injury" then hit.injury=v review.updateInjuryMessage() end
		c.value=v
	end
	c.getValue=function() return k and hit[k] or c.value end
	c.setVisible=function(b) c.visible=b end
	c.setEnabled=function(b) c.enabled=b end
	c.setText=function(s) c.text=s end
	c.setTooltipText=function(s) c.tooltip=s end
	c.setColor=function(s) c.color=s end
	c.setAnchoredWidth=function(n) c.width=n end
	c.setAnchor,c.setBackColor,c.setReadOnly=noop,noop,noop
	return c
end
for _,k in ipairs(review.controls) do review[k]=control(k) end
review.getDatabaseNode=function() return hit end
review.self,review.windowlist=review,queue
local undo=control()
for button,c in pairs({[apply_button]=review.apply, [discard_button]=review.discard, [damage_undo_button]=undo}) do
	button.self=button
	button.addTextWidget=function(opts)
		assert(opts.font=="button-white")
		c.caption=opts.text
		return {
			setPosition=function(anchor,x,y) assert(anchor=="center" and x==10 and y==0) end,
			setColor=function(color) assert(color=="FFFFFFFF") end,
			setText=function(text) c.caption=text end,
		}
	end
	button.onInit()
	c.setCaption=button.setCaption
end
assert(undo.caption=="UNDO" and review.discard.caption=="Discard" and review.apply.caption=="Apply")
queue.window={getDatabaseNode=function() return actor end, damage_undo=undo}
queue.self=queue
queue.getWindows=function(visible)
	local t={}
	for _,w in ipairs(hits) do
		if not visible or queue.onFilter(w) then table.insert(t,w) end
	end
	return t
end
queue.applyFilter=queue.onListChanged
local other={getDatabaseNode=function() return {path="hit.2"} end,updateInjury=noop,updatePosition=noop}
hits={review}
queue.onInit()
review.onInit()
assert(review.title.value=="Mira  ·  Broadsword  ·  Swing")
assert(hit.injury==9 and review.penetrating.value=="6" and review.wounding.value=="×1.5")
assert(review.adjusted.value=="10" and review.effective_dr.value=="4")
assert(review.lost.width==90 and review.remaining.width==32)
assert(review.apply.caption=="Apply 9 injury" and review.projection.value=="HP  14 → 5")
assert(review.messagetext.value:find("Major Wound") and review.messagetext.value:find("Knockdown"))
assert(not review.nexthit.visible and not review.restore.visible)
review.toggleModifiers()
assert(review.hardened.visible and review.injurytolerance.visible)
-- A skull hit that crosses zero must show the full loss and the HT penalty.
actor.hitpoints=15
hit.hitlocation,hit.damagetype,hit.damage,hit.dr="Skull","imp",9,2
review.updateInjury()
assert(review.type_display.value=="Impaling" and review.effective_dr.value=="4")
assert(review.penetrating.value=="5" and review.wounding.value=="×4" and hit.injury==20)
assert(review.projection.value=="HP  15 → -5" and review.projection.color=="990F22")
assert(review.lost.visible and review.lost.width==90 and not review.remaining.visible)
assert(review.messagetext.value=="Major Wound   ·   Knockdown (HT-10)   ·   Skull DR +2")
local wound={sHitLocation="Skull",sDamageType="imp",nHP=15,nInjury=20,nKnockback=0}
assert(injury.getInjuryMessage(wound,"")=="Skull DR +2; Major Wound; -10 Knockdown; ")
actor.hitpoints,hit.damagetype,hit.damage=14,"cut",10
hit.hitlocation="Arm"
review.onHitLocationChanged()
review.updateInjury()
assert(hit.dr==3 and hit.injury==8 and review.messagetext.value:find("capped at 8"))
hit.hitlocation="Torso"
review.onHitLocationChanged()
hit.armordivisor=2
review.updateInjury()
assert(hit.injury==12 and review.effective_dr.value=="2" and review.type_display.value=="Cutting (2)")
assert(review.type_display.tooltip=="Cutting (2)  ·  cut (2)")
hit.hardened="1"
review.saveTargetDefaults()
review.updateInjury()
assert(actor.damage_hardened=="1" and hit.injury==9)
review.toggleModifiers()
assert(not review.hardened.visible and review.modifiers.text:find("*",1,true))
review.injury.setValue(3)
assert(review.restore.visible and review.projection.value=="HP  14 → 11" and not review.messagetext.visible)
table.insert(hits,other)
queue.onListChanged()
assert(review.hitcount.value=="Hit 1 of 2" and queue.getWindows(true)[1]==review)
queue.selectHit(-1)
assert(queue.getWindows(true)[1]==other)
queue.selectHit(1)
assert(queue.getWindows(true)[1]==review and hit.injury==3)
review.restoreInjury()
assert(hit.injury==9 and not review.restore.visible)
print("PASS inline damage breakdown, modifiers, caps, navigation and injury overrides")

local effectsChanged=assert(handlers[actor.path..".effectsonChildUpdate"..tostring(queue.refreshHit)])
review.injury.setValue(2)
effectDR=1
effectsChanged()
assert(hit.calculatedinjury==7 and hit.injury==2 and review.restore.visible)
assert(review.restore.text=="Use calculated injury (7)" and review.apply.caption=="Apply 2 injury")
assert(review.projection.value=="HP  14 → 12")
-- A temporary match between the override and calculated amount must not reset the override.
review.injury.setValue(3)
effectDR=4
effectsChanged()
assert(hit.calculatedinjury==3 and hit.injury==3 and review.restore.visible)
effectDR=1
effectsChanged()
assert(hit.calculatedinjury==7 and hit.injury==3)
review.restoreInjury()
assert(hit.injury==7 and not review.restore.visible)
review.injury.setValue(0)
effectDR=0
effectsChanged()
assert(hit.calculatedinjury==9 and hit.injury==0 and review.apply.caption=="Resolve hit")
review.restoreInjury()
assert(hit.injury==9 and not review.restore.visible)
effectDR=1
effectsChanged()
assert(hit.injury==7 and not review.restore.visible)
effectDR=0
effectsChanged()
assert(hit.injury==9)
print("PASS effect refresh preserves manual injury until the GM restores automatic calculation")

pending=true
review.updateInjury()
assert(not review.apply.enabled and review.projection.value=="" and not review.lost.visible)
assert(review.adjusted.value=="…" and review.wounding.value=="…")
review.applyDamage()
assert(#errors==1 and #hits==2 and actor.injury==0)
pending=false
review.updateInjury()
actor.injury=1
review.applyDamage()
assert(#errors==2 and #hits==2 and review.projection.value=="HP  13 → 4")
actor.injury=0
queue.refreshHit()
hit.effectdice={{roll=4,key="test"}}
review.applyDamage()
assert(actor.injury==9 and reported.bPrivateResult and shock and manual and undo.visible)
assert(undo.tooltip=="Undo hit (HP  14 → 5)" and not undo.text)
assert(#hits==1 and queue.getWindows(true)[1]==other)
queue.undoHit()
assert(undone and actor.injury==0 and not shock and not manual and not undo.visible)
assert(saved.effectdice[1].roll==4 and saved.effectdice[1].key=="test" and saved.privatechat==1)
assert(queue.getWindows(true)[1]==review)
scope="off"
review.applyDamage()
assert(actor.injury==9 and shock and not manual and not queued and undo.visible)
queue.undoHit()
assert(actor.injury==0 and not shock and not undo.visible and queue.getWindows(true)[1]==review)
scope="all"
print("PASS major wound undo when injury rolls are disabled")
review.injury.setValue(2)
review.removeEntry()
assert(#hits==1 and actor.injury==0 and undo.visible)
assert(undo.tooltip=="Undo discard" and not undo.text)
queue.undoHit()
assert(saved.injury==2 and saved.calculatedinjury==9)
review.applyDamage()
assert(actor.injury==2 and undo.visible)
actor.injury=5
queue.undoHit()
assert(actor.injury==5 and not undo.visible and #hits==1)
print("PASS pending dice and stale preview guards, private apply, safe undo and discard")

hit={path="hit.4",damagetype="fat",damage=10,dr=4,hitlocation="Torso",armordivisor=2,
	hardened="1",injurytolerance="None",privatechat=1}
hits={review}
queue.onListChanged()
assert(review.projection.value=="FP  10 → 4" and review.apply.caption=="Apply 6 FP")
hit.damagetype="con"
review.updateInjury()
assert(review.projection.value=="CP  2 → 8" and review.apply.caption=="Apply 6 CP" and not review.meter.visible)
hit.damage=13
for _,kind in ipairs({"fat","con","fat con","aff"}) do
	hit.damagetype=kind
	review.updateInjury()
	assert(hit.injury==9 and not review.messagetext.visible,kind.." displayed HP wound consequences")
end
hit.damage=10
hit.damagetype="aff"
review.updateInjury()
assert(review.projection.value=="" and review.apply.caption=="Resolve hit")
hit.damagetype="cut fat con"
review.updateInjury()
assert(review.projection.value=="HP  9 → 0   FP  10 → 1   CP  2 → 11")
assert(review.type_display.value=="cut fat con (2)" and not review.meter.visible)
assert(review.messagetext.value=="Major Wound   ·   Knockdown (HT)")
print("PASS only hits affecting HP show major wound and knockdown consequences")
hit.damagetype="cut"
hit.dr=50
review.updateInjury()
assert(review.apply.caption=="Resolve hit" and review.messagetext.value:find("No penetration"))
shock=nil
spent=true
review.applyDamage()
assert(not undo.visible and actor.injury==5)
spent=false
automated=true
actor.injury=0
hit.path="hit.5"
hit.dr=4
hits={review}
queue.onListChanged()
review.applyDamage()
assert(actor.injury==9 and queued and not manual and not undo.visible)
hit.path="hit.6"
hit.damagetype="con"
hits={review}
queue.onListChanged()
review.applyDamage()
assert(actor.controlpoints==8 and undo.visible)
queue.undoHit()
assert(actor.controlpoints==2 and not undo.visible)
review.removeEntry()
assert(undo.visible)
handlers[CombatManager.CT_ROUND.."onUpdate"..tostring(queue.clearUndo)]()
queue.undoHit()
assert(not undo.visible and #hits==0)
print("PASS automatic roll and turn-change guards, control point undo")
review.onClose()
queue.onClose()
assert(not next(handlers))
print("PASS HP, FP, CP, affliction, stopped hits and consumed-effect undo guard")
