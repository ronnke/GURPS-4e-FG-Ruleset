-- Exercise the real list, row, calculations and application with an in-memory CT.
local function noop() end
local function identity(x) return x end
local actor = {path="combattracker.list.id-1",hitpoints=14,injury=0,fatiguepoints=11,fatigue=1,controlpoints=2}
local hit = {path="hit.1", weapon="Broadsword", mode="Swing", sourcenode="Mira", damagetype="cut",
	damage=10,dr=4,hitlocation="Torso",hardened="None",injurytolerance="None", privatechat=1}
local hits, errors, handlers = {}, {}, {}
Session = { IsHost=true }
Interface = {getString=function(k) assert(damageStrings[k],k) return damageStrings[k] end}
ChatManager = {SystemMessage=function(s) table.insert(errors,s) end}
ActorManager = {resolveActor=identity,getCTNode=identity,getCreatureNode=identity,
	resolveDisplayName=function(v) return v==actor and "Iron Guard" or v end,
	isRecordType=function() return false end,
	isPC=function() return true end, getOwner=function() end}
DB = {
	getValue=function(n,k,d)
		if not k then return n.value end
		return n[k] or d
	end,
	setValue=function(n,k,_,v)
		assertPromptPath(k)
		n[k]=v
	end,
	getPath=function(n,k) return k and n.path.."."..k or n.path end,
	getChildList=function(n,k) return n[k] or {} end,
	getChild=function(n,k) assert(k=="...") return actor end,
	addHandler=function(p,e,f)
		local key=p..":"..e
		assert(not handlers[key],"duplicate damage handler for "..key)
		handlers[key]=f
	end,
	removeHandler=function(p,e,f)
		local key=p..":"..e
		assert(handlers[key]==f,"unexpected damage handler for "..key)
		handlers[key]=nil
	end,
	deleteNode=function(n)
		assert(n==hit)
		for i,w in ipairs(hits) do
			if w.getDatabaseNode()==n then table.remove(hits,i) break end
		end
		queue.onListChanged()
	end,
}
GameManager.getRecordFieldValue, GameManager.setRecordFieldValue = DB.getValue, DB.setValue
local injury=InjuryManager
injury.getDamageTarget=function() return actor end
injury.getLocationDR=function(_,s) return s=="Arm" and 3 or 4 end
local pending,spent,shock,manual,reported,queued
local effectDR,scope,calculations,knockdown=0,"all",0,"prompt"
injury.getTakenEffects=function(_,_,_,_,_,track)
	calculations=calculations+1
	local used=track~=false and (spent and {{node={path="effect"},kComp=1}} or {}) or nil
	return {nDR=effectDR,nVuln=1,nReduce=1,tNotes={},tUsed=used,
		tDamage=pending and {tAdd={{dice={"d6"}}},tMult={},nAdd=0} or nil}
end
EffectOngoingManager.getHitEffectDiceTotal=function() return 0,{} end
EffectOngoingManager.requestHitEffectDice=noop
EffectManagerGURPS4e.getEffectNodesByName=function() return {shock} end
EffectVarManager.getEffectVarFromNode=function() return "single" end
local expirations=0
EffectManager.applyEffectExpiration=function(node,index)
	assert(node=="effect" and index==1)
	expirations=expirations+1
end
DB.findNode=identity
ActionsManagerGURPS4e.isInjuryResultPrivate=function(_,_,b) return b end
ActionsManagerGURPS4e.outputInjuryResult=function(_,_,data) reported=data end
-- Run the actual injury callback and request routing. Only stub the roll and effect services.
GameManager.addEventFunction("onInjuryPostApply",ActionInjury.onInjuryPostApply)
OptionsManager={isOption=function() return false end,
	getOption=function(key)
		if key==ActionInjury.OPTION_SCOPE then return scope end
		assert(key==ActionInjury.OPTION_AUTOMATE_KNOCKDOWN)
		return knockdown
	end,
}
DB.getOwner=noop
injury.applyShock=function() shock={} end
ActionInjury.applyDeathByInjury=noop
ActionInjury.isImmune=noop
ActionInjury.isDown=noop
ActionInjury.getRoll=function(_,kind)
	assert(kind==ActionInjury.KIND_KNOCKDOWN)
	return {sKind=kind,nTarget=12}
end
ActionInjury.remind=noop
InjuryRollQueueManager.recoverLostRolls=noop
InjuryRollQueueManager.startQueue=noop
InjuryRollQueueManager.enqueue=function(_,roll) queued=roll end
InjuryRollPendingManager.addPending=function(_,roll) manual=roll return manual end
InjuryRollPendingManager.getPendingNodes=function() return {manual} end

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
local widgets = {}
review.projection.addTextWidget = function(opts)
	assert(opts.font=="sheetlabel")
	local w = {text=opts.text}
	table.insert(widgets,w)
	w.setText = function(s) w.text=s end
	w.setColor = function(c) w.color=c end
	w.getSize = function() return #(w.text:gsub("►","*"))*6,16 end
	w.setPosition = function(anchor,x,y) assert(anchor=="left"); w.x,w.y=x,y end
	w.destroy = function() assert(table.remove(widgets)==w) end
	return w
end
review.meter.setAnchor = function(edge,parent,side,relation,offset)
	assert(edge=="left" and parent=="projection" and side=="left" and relation=="absolute")
	review.meter.left = offset
end
local function projectionText()
	local text = review.projection.tooltip
	assert(#widgets==(text=="" and 0 or 1))
	if widgets[1] then
		local w = widgets[1]
		assert(w.text==text and w.y==0 and w.x==math.floor(w.getSize()/2))
		if review.meter.visible then
			assert(review.meter.left==w.getSize()+12 and review.meter.left+90<=198)
		end
	end
	return text
end
review.getDatabaseNode=function() return hit end
review.self,review.windowlist=review,queue
local function initModifier(combo,key,items)
	combo.window=review
	combo.getName=function() return key end
	combo.addItems=function(choices) assert(choices and choices==items) end
	combo.getValue=review[key].getValue
	combo.setValue=function(v) hit[key]=v combo.onValueChanged() end
	combo.onInit()
end
hit.hardened,hit.injurytolerance="",""
initModifier(hardened_combo,"hardened",DataCommon.aHardenedData)
initModifier(injurytolerance_combo,"injurytolerance",DataCommon.aInjuryToleranceData)
assert(hit.hardened=="None" and hit.injurytolerance=="None")
assert(not actor.damage_hardened and not actor.damage_injurytolerance)
for button,c in pairs({[apply_button]=review.apply, [discard_button]=review.discard, [restore_button]=review.restore,
		[modifiers_button]=review.modifiers}) do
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
assert(review.discard.caption=="Discard" and review.apply.caption=="Apply")
assert(review.modifiers.caption=="Modifiers")
review.modifiers.setIcons=function(normal,pressed)
	assert(pressed==normal.."_down")
	review.modifiers.icon=normal
end
queue.window={getDatabaseNode=function() return actor end}
local reveals = 0
queue.window.windowlist={scrollToWindow=function(w, target)
	assert(w == queue.window)
	assert(target == queue, "reveal the damage controls even on oversized rows")
	reveals = reveals + 1
end}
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
assert(review.apply.caption=="Apply 9 injury" and projectionText()=="HP 14 ► 5")
assert(review.messagetext.value:find("Major Wound") and review.messagetext.value:find("Knockdown"))
assert(not review.prevhit.visible and not review.nexthit.visible and not review.restore.visible)
assert(reveals==0, "loading the tracker should preserve its position")
do
	actor.hitpoints,hit.damage,hit.damagetype=11,12,"pi"
	review.updateInjury()
	assert(projectionText()=="HP 11 ► 3" and review.meter.visible and review.remaining.width==24)
	assert(review.messagetext.value=="Major Wound · Knockdown (HT)")
	local size=widgets[1].getSize
	widgets[1].getSize=function() return 104,16 end
	review.updateInjury()
	assert(not review.meter.visible and not review.remaining.visible and not review.lost.visible)
	widgets[1].getSize=size
	actor.hitpoints,hit.damage,hit.damagetype=14,10,"cut"
	review.updateInjury()
	assert(review.meter.visible and projectionText()=="HP 14 ► 5")
	print("PASS damage preview aligns the solid arrowhead and places the meter after the measured text")
end
review.toggleModifiers()
assert(reveals==1)
assert(review.hardened.visible and review.injurytolerance.visible)
-- A skull hit that crosses zero must show the full loss and the HT penalty.
actor.hitpoints=15
hit.hitlocation,hit.damagetype,hit.damage,hit.dr="Skull","imp",9,2
review.updateInjury()
assert(review.type_display.value=="Impaling" and review.effective_dr.value=="4")
assert(review.penetrating.value=="5" and review.wounding.value=="×4" and hit.injury==20)
assert(projectionText()=="HP 15 ► -5" and widgets[1].color=="FF990F22")
assert(review.lost.visible and review.lost.width==90 and not review.remaining.visible)
assert(review.messagetext.value=="Major Wound · Knockdown (HT-10) · Skull DR +2")
local wound={sHitLocation="Skull",sDamageType="imp",nHP=15,nInjury=20,nKnockback=0}
assert(injury.getInjuryMessage(wound,"")=="Skull DR +2; Major Wound; -10 Knockdown")
actor.hitpoints,hit.damagetype,hit.damage=14,"cut",10
hit.hitlocation="Arm"
review.onHitLocationChanged()
review.updateInjury()
assert(hit.dr==3 and hit.injury==8 and review.messagetext.value:find("capped at 8"))
hit.hitlocation="Torso"
review.onHitLocationChanged()
do
	local original,requested=injury.getLocationDR,nil
	injury.getLocationDR=function(_,location,damageType)
		requested=location.." "..damageType
		return 4,{{name="Mail Shirt",dr="4/2"}}
	end
	review.onHitLocationChanged()
	review.updateInjury()
	assert(requested=="Torso cut" and review.messagetext.value:find("^Check DR types: Mail Shirt %(4/2%)"),requested.."|"..review.messagetext.value)
	injury.getLocationDR=original
	review.updateInjury()
	assert(not review.messagetext.value:find("DR types",1,true))
	print("PASS damage window names armor whose DR types do not fit its DR")
end
hit.armordivisor=2
review.updateInjury()
assert(hit.injury==12 and review.effective_dr.value=="2" and review.type_display.value=="Cutting (2)")
assert(review.type_display.tooltip=="Cutting (2)  ·  cut (2)")
-- Other pending hits may already have changed the remembered defaults.
actor.damage_hardened="2"
injurytolerance_combo.setValue("Diffuse")
assert(actor.damage_hardened=="2" and actor.damage_injurytolerance=="Diffuse" and hit.injury==2)
injurytolerance_combo.setValue("None")
actor.damage_injurytolerance="Unliving"
hardened_combo.setValue("1")
assert(actor.damage_hardened=="1" and hit.injury==9)
assert(actor.damage_injurytolerance=="Unliving")
local beforeToggle=calculations
review.toggleModifiers()
assert(not review.hardened.visible and review.modifiers.caption=="Modifiers *")
assert(review.modifiers.icon=="button_action_modifiers")
review.toggleModifiers()
assert(review.hardened.visible and review.modifiers.caption=="Modifiers")
assert(review.modifiers.icon=="button_action_modifiers_open")
assert(calculations==beforeToggle)
print("PASS damage modifier controls preserve independent defaults and expand without recalculation")
do
	local original,damage,dr,divisor=injury.getLocationDR,hit.damage,hit.dr,hit.armordivisor
	local outerDR=0
	injury.getLocationDR=function(_,location)
		if location=="Torso" then
			return 15,{},{nOuterDR=outerDR,nInnerDR=0}
		end
		return 15,{}
	end
	flexible_checkbox.window=review
	hit.damage,hit.damagetype,hit.armordivisor=12,"cr",1
	assert(review.flexible.visible and review.label_flexible.visible)
	review.onHitLocationChanged()
	review.updateInjury()
	assert(hit.dr==15 and hit.flexible==1 and hit.injury==2 and review.wounding.value=="×1")
	assert(review.messagetext.value:find("^Blunt trauma") and review.apply.caption=="Apply 2 injury")
	outerDR=7
	review.updateInjury()
	assert(hit.injury==1)
	hit.flexible=0
	flexible_checkbox.onValueChanged()
	assert(hit.injury==0 and review.messagetext.value:find("No penetration"))
	hit.hitlocation="Arm"
	review.onHitLocationChanged()
	assert(hit.flexible==0)
	hit.flexible=1
	flexible_checkbox.onValueChanged()
	assert(hit.injury==2, "ticking the box treats all DR as flexible when no armor is marked")
	hit.hardened="None"
	review.toggleModifiers()
	assert(not review.flexible.visible and review.modifiers.caption=="Modifiers *")
	hit.flexible=0
	flexible_checkbox.onValueChanged()
	assert(review.modifiers.caption=="Modifiers")
	review.toggleModifiers()
	hit.hardened="1"
	injury.getLocationDR=original
	hit.damage,hit.damagetype,hit.dr,hit.armordivisor,hit.hitlocation=damage,"cut",dr,divisor,"Torso"
	review.onHitLocationChanged()
	review.updateInjury()
	assert(hit.injury==9)
	print("PASS the Flexible armor box follows the hit location, can be changed and applies blunt trauma")
end
review.injury.setValue(3)
assert(review.restore.visible and projectionText()=="HP 14 ► 11" and not review.messagetext.visible)
assert(review.restore.caption=="Use calculated injury (9)" and review.restore.tooltip==review.restore.caption)
table.insert(hits,other)
queue.onListChanged()
assert(review.hitcount.value=="Hit 1 of 2" and queue.getWindows(true)[1]==review)
assert(review.prevhit.visible and review.nexthit.visible)
prevhit_button.window,nexthit_button.window=review,review
prevhit_button.onButtonPress()
assert(queue.getWindows(true)[1]==other)
nexthit_button.onButtonPress()
assert(queue.getWindows(true)[1]==review and hit.injury==3)
review.restoreInjury()
assert(hit.injury==9 and not review.restore.visible)
print("PASS inline damage breakdown, modifiers, caps, navigation and injury overrides")

do
	local original, getPath, getWindows, sort = hits, DB.getPath, queue.getWindows, table.sort
	local reads, scans, sorts, position, count = 0, 0, 0
	hits={}
	for i=50,1,-1 do
		local node={path=string.format("queue.%02d",i)}
		table.insert(hits,{getDatabaseNode=function() return node end,updateInjury=noop,
			updatePosition=function(n,total) position,count=n,total end})
	end
	DB.getPath=function(...) reads=reads+1 return getPath(...) end
	queue.getWindows=function(...) scans=scans+1 return getWindows(...) end
	queue.onListChanged()
	assert(position==1 and count==50 and reads<=50, "hit ordering should read each path once")
	reads,scans=0,0
	table.sort=function(...) sorts=sorts+1 return sort(...) end
	queue.selectHit(-1)
	assert(position==50 and getWindows(true)[1]==hits[1])
	queue.selectHit(1)
	assert(position==1 and getWindows(true)[1]==hits[50])
	queue.selectHit(1)
	assert(position==2 and scans==0 and reads==0 and sorts==0, "navigation rebuilt the pending hit list")
	DB.getPath,queue.getWindows,table.sort=getPath,getWindows,sort
	local selected=hits[49]
	table.remove(hits,50)
	queue.onListChanged()
	assert(position==1 and count==49 and queue.getWindows(true)[1]==selected)
	hits=original
	queue.onListChanged()
	assert(queue.getWindows(true)[1]==review)
	print("PASS pending hit navigation reuses the ordered list and preserves selection after deletion")
end

local effectsChanged=assert(handlers[actor.path..".effects:onChildUpdate"])
review.injury.setValue(2)
effectDR=1
effectsChanged()
assert(hit.calculatedinjury==7 and hit.injury==2 and review.restore.visible)
assert(review.restore.caption=="Use calculated injury (7)" and review.apply.caption=="Apply 2 injury")
assert(review.restore.tooltip==review.restore.caption)
assert(projectionText()=="HP 14 ► 12")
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
-- Clearing an override at the same value does not fire a value-change event.
review.injury.setValue(9)
effectDR=0
effectsChanged()
assert(hit.injury==9 and review.restore.visible)
review.restoreInjury()
assert(not review.restore.visible)
effectDR=1
effectsChanged()
assert(hit.injury==7)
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
assert(not review.apply.enabled and projectionText()=="" and not review.lost.visible)
assert(review.adjusted.value=="…" and review.wounding.value=="…")
review.applyDamage()
assert(#errors==1 and #hits==2 and actor.injury==0)
pending=false
review.toggleModifiers()
assert(review.apply.enabled and projectionText()=="HP 14 ► 5")
actor.injury=1
review.applyDamage()
assert(#errors==2 and #hits==2 and projectionText()=="HP 13 ► 4")
actor.injury=0
handlers[actor.path..".hps:onUpdate"]()
hit.effectdice={{roll=4,key="test"}}
reveals=0
do
	local preview, pools=injury.getDamagePreview,injury.getInjuryPools
	local before, projections, classifications=calculations,0,0
	injury.getDamagePreview=function(...) projections=projections+1 return preview(...) end
	injury.getInjuryPools=function(...) classifications=classifications+1 return pools(...) end
	review.applyDamage()
	injury.getDamagePreview,injury.getInjuryPools=preview,pools
	assert(calculations==before+1 and projections==1 and classifications==1,
		"Apply must use one fresh effect evaluation, projection and pool classification")
end
assert(actor.injury==9 and reported.bPrivateResult and shock and manual)
assert(#hits==1 and queue.getWindows(true)[1]==other)
assert(reveals==1)
print("PASS tracker reveals the affected combatant on expansion and apply")
local function requeue()
	actor.injury,shock,manual=0,nil,nil
	hits={review}
	queue.onListChanged()
end
requeue()
withDisplayFailure(ActionsManagerGURPS4e,"outputInjuryResult",{"injury result","injury result"},function()
	injury.applyToPools(nil,actor,"test",{nInjury=3,nUncappedInjury=3,tPools=injury.getInjuryPools("cut fat")})
end)
assert(actor.injury==3 and actor.fatigue==4)
actor.fatigue=1
print("PASS failed HP output does not interrupt FP application")
requeue()
withDisplayFailure(ActionsManagerGURPS4e,"outputInjuryResult",{"injury result"},review.applyDamage)
assert(actor.injury==9 and shock and manual and #hits==0 and reveals==1)
print("PASS failed injury chat still completes the review and follow-up")
for cycle=1,(stressTest and 5000 or 1) do
	for _,settings in ipairs({{"off","prompt"},{"all","off"}}) do
		scope,knockdown=unpack(settings)
		requeue()
		review.applyDamage()
		assert(actor.injury==9 and shock and not manual and not queued and #hits==0)
	end
end
if stressTest then print("PASS 10000 damage cycles") end
scope,knockdown="all","prompt"
print("PASS major wound when injury rolls are disabled")
requeue()
review.injury.setValue(2)
review.removeEntry()
assert(#hits==0 and actor.injury==0 and not shock and not manual, "discarding a hit applied it")
requeue()
review.applyDamage()
assert(actor.injury==2 and #hits==0)
actor.injury=5
print("PASS pending dice and stale preview guards, private apply, overrides and discard")

hit={path="hit.4",damagetype="fat",damage=10,dr=4,hitlocation="Torso",armordivisor=2,
	hardened="1",injurytolerance="None",privatechat=1}
hits={review}
queue.onListChanged()
assert(projectionText()=="FP 10 ► 4" and review.apply.caption=="Apply 6 FP")
hit.damagetype="con"
review.updateInjury()
assert(projectionText()=="CP 2 ► 8" and review.apply.caption=="Apply 6 CP" and not review.meter.visible)
hit.damage=13
for kind,injured in pairs({["fat"]=9,["con"]=9,["fat con"]=9,["aff"]=0,["tox rad"]=0}) do
	hit.damagetype=kind
	review.updateInjury()
	assert(hit.injury==injured and not review.messagetext.visible,kind.." displayed HP wound consequences")
end
hit.damage=10
hit.damagetype="aff"
review.updateInjury()
assert(projectionText()=="" and review.apply.caption=="Resolve hit")
hit.damagetype="cut fat con"
review.updateInjury()
assert(projectionText()=="HP 9 ► 0   FP 10 ► 1   CP 2 ► 11")
assert(review.type_display.value=="cut fat con (2)" and not review.meter.visible)
assert(review.messagetext.value=="Major Wound · Knockdown (HT)")
print("PASS only hits affecting HP show major wound and knockdown consequences")
do
	local before={actor.injury,actor.fatigue}
	local function strike(types,location)
		hit={path="hit.5",damagetype=types,damage=9,dr=0,hitlocation=location or "Torso",armordivisor=1,hardened="None",injurytolerance="None"}
		hits={review}
		queue.onListChanged()
		actor.injury,actor.fatigue,actor.controlpoints=0,0,0
		review.updateInjury()
		return projectionText().."|"..review.apply.caption.."|"..hit.injury
	end
	local full=strike("cut")
	local hp,fp=tonumber(full:match("HP (%d+)")),actor.fatiguepoints
	assert(strike("fat inc")==string.format("HP %d ► %d   FP %d ► %d|Apply 9 injury|9",hp,hp-1,fp,fp-9))
	assert(review.messagetext.value:find("Incendiary") and not review.messagetext.value:find("Major Wound"))
	review.applyDamage()
	assert(actor.injury==1 and actor.fatigue==9 and #hits==0, "the burning point costs HP and the rest FP")
	strike("fat inc")
	review.injury.setValue(4)
	assert(projectionText()==string.format("HP %d ► %d   FP %d ► %d",hp,hp-1,fp,fp-4))
	review.applyDamage()
	assert(actor.injury==1 and actor.fatigue==4, "an entered injury replaces the hit's own")
	strike("fat inc")
	review.injury.setValue(0)
	assert(projectionText()==string.format("FP %d ► %d",fp,fp) and review.apply.caption=="Resolve hit")
	review.applyDamage()
	assert(actor.injury==0 and actor.fatigue==0, "an entered 0 stops the whole hit")
	assert(strike("con inc")==string.format("HP %d ► %d   CP 0 ► 9|Apply 9 injury|9",hp,hp-1))
	review.applyDamage()
	assert(actor.injury==1 and actor.controlpoints==9)
	for _,types in ipairs({"tox rad inc","aff inc"}) do
		assert(strike(types)==string.format("HP %d ► %d|Apply 1 injury|1",hp,hp-1),types)
		review.applyDamage()
		assert(actor.injury==1 and actor.fatigue==0,types)
	end
	assert(strike("fat inc","Skull")==string.format("FP %d ► %d|Apply 9 FP|9",fp,fp-9), "the skull stops the burning point")
	local getRoll,rolled=ActionInjury.getRoll
	ActionInjury.getRoll=function(rActor,kind,mod,location) rolled=mod.." "..location return getRoll(rActor,kind) end
	for _,types in ipairs({"tox rad inc","fat inc","tox inc"}) do
		strike(types,"Eye")
		local message=review.messagetext.value
		assert(message:find(damageStrings.injury_note_eye,1,true) and message:find("Knockdown (HT-10)",1,true),types..": "..message)
		rolled=nil
		review.applyDamage()
		assert(rolled=="-10 Eye",types.." asked for the wrong knockdown roll")
	end
	ActionInjury.getRoll,shock,manual,queued=getRoll,nil,nil,nil
	assert(strike("tox rad")=="|Resolve hit|0")
	review.applyDamage()
	assert(actor.injury==0 and actor.fatigue==0 and #hits==0)
	actor.injury,actor.fatigue,actor.controlpoints=before[1],before[2],2
	hit={path="hit.4",damagetype="cut",damage=10,dr=4,hitlocation="Torso",armordivisor=2,hardened="1",injurytolerance="None",privatechat=1}
	hits={review}
	queue.onListChanged()
end
print("PASS the burning point of an incendiary hit costs HP, whatever the rest of the hit costs (B433)")
hit.damagetype="cut"
hit.dr=50
actor.hitpoints=20
review.updateInjury()
assert(projectionText()=="HP 15 ► 15" and widgets[1].color=="FF075864")
actor.hitpoints=14
review.updateInjury()
assert(review.apply.caption=="Resolve hit" and review.messagetext.value:find("No penetration"))
shock=nil
spent=true
review.updateInjury()
assert(expirations==0)
-- The effect changed after the last preview. Refresh first, spend only on confirmation.
effectDR=1
review.applyDamage()
assert(errors[#errors]==damageStrings.ct_damage_changed and review.effective_dr.value=="51")
assert(expirations==0 and #hits==1 and actor.injury==5)
review.applyDamage()
assert(expirations==1 and actor.injury==5)
print("PASS Apply uses one fresh calculation and consumes single-use effects once")
spent,effectDR=false,0
knockdown="on"
actor.injury=0
hit.path="hit.5"
hit.dr=4
hits={review}
queue.onListChanged()
review.applyDamage()
assert(actor.injury==9 and queued and not manual)
hit.path="hit.6"
hit.damagetype="con"
hits={review}
queue.onListChanged()
review.applyDamage()
assert(actor.controlpoints==8)
print("PASS automatic knockdown rolls and control point damage")
pending=true
hits={review}
queue.onListChanged()
review.removeEntry()
assert(#hits==0)
review.onClose()
queue.onClose()
assert(not next(handlers))
print("PASS a hit waiting for dice can be discarded and closing the tracker releases its handlers")
