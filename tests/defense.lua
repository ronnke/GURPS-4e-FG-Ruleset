-- Run sheet and helper rolls through CoreRPG targeting and effect queries.
local function noop() end
local function no() return false end
local function identity(v) return v end
Session = {IsHost=false, UserName="Pat"}
-- Keep distinct payloads for overlapping owner writes and delayed delivery.
local payloads = {}
Utility = {
	getDiceTotal=function(dice)
		local total = 0
		for _,die in ipairs(dice) do total=total+(die.value or die.result) end
		return total
	end,
	encodeJSON=function(data)
		table.insert(payloads,UtilityManager.copyDeep(data))
		return tostring(#payloads)
	end,
	decodeJSON=function(data) return UtilityManager.copyDeep(assert(payloads[tonumber(data)])) end,
}
Input = {isControlPressed=no,isShiftPressed=no}
Interface = {getString=identity}
-- Run CoreRPG's real local storage path with two independent player registries.
do
	local pat, lee = {}, {}
	DB = {getValue=function() return "on" end, setValue=function() error("unexpected campaign write") end}
	CampaignRegistry = pat
	OptionsGURPS4e.onInit()
	assert(OptionsManager.isOption("PROMPTCONTEST","off"))
	OptionsManager.setOption("PROMPTCONTEST","on")
	local injuryKeys={"INJROLLKD","INJROLLDEATH","INJROLLSTUN","INJROLLCONSC"}
	for _,key in ipairs(injuryKeys) do
		assert(OptionsManager.isOption(key,"off"))
		OptionsManager.setOption(key,"prompt")
	end
	assert(OptionsManager.isOption("PROMPTDEF","off") and OptionsManager.isOption("PROMPTDMG","off"))
	OptionsManager.setOption("PROMPTDEF","on")
	CampaignRegistry = lee
	assert(OptionsManager.isOption("PROMPTCONTEST","off"))
	OptionsManager.setOption("PROMPTCONTEST","prompt")
	for _,key in ipairs(injuryKeys) do assert(OptionsManager.isOption(key,"off")) end
	assert(OptionsManager.isOption("PROMPTDEF","off") and OptionsManager.isOption("PROMPTDMG","off"))
	OptionsManager.setOption("PROMPTDMG","on")
	OptionsGURPS4e.onTabletopInit()
	assert(OptionsManager.isOption("PROMPTDEF","off") and OptionsManager.isOption("PROMPTDMG","prompt"))
	OptionsManager.setOption("PROMPTDMG","on")
	OptionsGURPS4e.onTabletopInit()
	assert(OptionsManager.isOption("PROMPTDMG","on"))
	CampaignRegistry = pat
	OptionsGURPS4e.onTabletopInit()
	assert(OptionsManager.isOption("PROMPTCONTEST","on"))
	for _,key in ipairs(injuryKeys) do assert(OptionsManager.isOption(key,"prompt")) end
	assert(OptionsManager.isOption("PROMPTDEF","prompt") and OptionsManager.isOption("PROMPTDMG","off"))
	CampaignRegistry = {}
	Session.IsHost=true
	OptionsGURPS4e.onInit()
	assert(OptionsManager.isOption("PROMPTCONTEST","off") and lee.OptPROMPTCONTEST=="prompt")
	print("PASS CoreRPG preserves independent GM and player contest settings")
	for _,key in ipairs(injuryKeys) do assert(OptionsManager.isOption(key,"off")) end
	local scope="on"
	DB.getValue=function(k) assert(k=="options.AUTOATTACKRES"); return scope end
	DB.setValue=function(k,t,v) assert(k=="options.AUTOATTACKRES" and t=="string"); scope=v end
	OptionsGURPS4e.onTabletopInit()
	assert(scope=="all")
	assert(OptionsManager.isOption("PROMPTDEF","prompt") and OptionsManager.isOption("PROMPTDMG","off"))
	OptionsManager.setOption("PROMPTDEF","off")
	assert(pat.OptPROMPTDEF=="prompt")
	CampaignRegistry=nil
	Session.IsHost=false
	print("PASS CoreRPG migrates attack On to All and player damage On to Prompt once per user")
end
OptionsManager = {isOption=no}
CombatDropManager = {setDragTypeDropCallback=noop}
WindowManagerGURPS4e.showPendingAction = noop
ActionInjury.isCombatant = no
DiceRollManager.getActorDiceSkin = noop
DisabledRollManager.outputNotice = noop
local records, handlers = {}, {}
local function path(node, ...)
	local root = type(node) == "string" and node or node.path
	return select("#", ...) > 0 and root .. "." .. table.concat({...}, ".") or root
end
local function create(key)
	assertPromptPath(key)
	records[key] = records[key] or {path=key}
	return records[key]
end
DB = {
	getPath=path, getName=function(n) return n.path:match("[^.]+$") end,
	createNode=create, createChild=function(n,k) return create(path(n,k or "id-"..RequestManager.nextId())) end,
	findNode=function(k) return records[k] end,
	getParent=function(n) return records[n.path:match("^(.*)%.[^.]+$")] end,
	getChild=function(n,k)
		if k == "..." then return records[n.path:match("^(.*)%.[^.]+%.[^.]+$")] end
		return records[path(n,k)]
	end,
	getChildList=function(n,k)
		local prefix, list = (k and path(n,k) or path(n)) .. ".", {}
		for key,v in pairs(records) do
			if key:sub(1,#prefix) == prefix and not key:find(".",#prefix+1,true) then table.insert(list,v) end
		end
		return list
	end,
	getChildCount=function(n,k) return #DB.getChildList(n,k) end,
	getValue=function(n,k,d)
		if k=="shortcut" and type(n)=="table" and n.shortcut then return "item",n.shortcut end
		if d == nil then return (records[path(n)] or {}).value or k end
		return (records[path(n,k)] or {}).value or d
	end,
	setValue=function(n,k,t,v)
		if v == nil then create(path(n)).value = t else create(path(n,k)).value = v end
	end,
	deleteChild=function(n,k) records[path(n,k)] = nil end,
	deleteNode=function(n) records[path(n)] = nil end,
	getOwner=function(n) return n.owner end,
	addHandler=function(k,event,fn) handlers[k .. event] = fn end,
	removeHandler=function(k,event,fn) assert(handlers[k..event]==fn); handlers[k..event]=nil end,
}
do
	local function rejects(fn, ...)
		local ok, err = pcall(fn, ...)
		assert(not ok and tostring(err):find("Digit-leading prompt database name",1,true), tostring(err))
	end
	local id = "1700000000000001"
	rejects(DB.createNode, id .. ".pending")
	rejects(DB.createChild, "pending", id)
	rejects(DB.setValue, "pending", id .. "-reply.score", "number", 12)
	local row = DB.createChild("pending", "attack-" .. id)
	DB.setValue(row, "promptid", "string", id)
	assert(DB.getValue(row, "promptid", "") == id)
	DB.deleteChild(row, "promptid")
	DB.deleteNode(row)
	print("PASS prompt database writes reject digit-leading names and preserve numeric request values")
end
local pc, ct = create("charsheet.id-1"), create("combattracker.list.id-1")
local foe, other = create("combattracker.list.id-2"), create("combattracker.list.id-3")
pc.owner = "Pat"
User = {getActiveUsers=function() return {} end}
DB.setValue(pc,"combat.dodge","number",11)
ActorManager = {
	getOwner=DB.getOwner,
	resolveActor=function(v)
		if type(v) == "string" then v = records[v] end
		return v == ct and pc or v
	end,
	isPC=function(v) return v == pc end, isOwner=function(v) return v == pc end,
	isRecordType=function(v,k) return k=="npc" and (v==foe or v==other) end,
	getCreatureNode=identity, getDisplayName=path,
	getCreatureNodeName=function(v) return v and v.path or "" end,
	getCTNode=function(v) return v == pc and ct or v end,
	getCTNodeName=function(v) return v and path(ActorManager.getCTNode(v)) or "" end,
}
CombatManager.isCTHidden = function(v) return v and v.hidden end
CombatManager.getCombatantNodes = function() return {ct, foe, other} end
local selected = {}
TargetingManager = {getFullTargets=function() return selected end}
local feint = create(path(foe,"effects","id-1"))
feint.label = "Feint; @DEF: -2"
local target = create(path(feint,"targets","id-1"))
DB.setValue(target,"noderef","string",ct.path)
local weapon = create(path(pc,"combat.meleecombatlist.id-1"))
local mode = create(path(weapon,"meleemodelist.id-1"))
DB.setValue(mode,"parry","string","11F")
DB.setValue(weapon,"name","string","Rapier")
ActorEffectManager.getEffectsData = function(v)
	if v == foe then return {{node=feint, sLabel=feint.label, nActive=1}} end
	return {}
end
EffectQueryManager.onInit()
EffectVarManager.onInit()
Session.IsHost = true
EffectManagerGURPS4e.onInit()
ActionsManagerGURPS4e.onInit()
ActionDefense.onInit()
local queue = DefenseQueueManager
queue.onInit()
local spent, thrown, opponent, message = 0
EffectManager.applyEffectExpiration = function() spent = spent + 1 end
ChatManager.createBaseMessage = function() return {} end
ActionsManagerGURPS4e.outputRollMessage = function(_,msg) message = msg.text end
do
	local effects=EffectManagerGURPS4e
	local heal,store=InjuryManager.applyHealing,effects.storeHitEffectDice
	local hp,hit=0,0
	InjuryManager.applyHealing=function(target,pool,total)
		assert(target==pc and pool=="HP")
		hp=hp+total
	end
	effects.storeHitEffectDice=function(node,key,total)
		assert(node=="damage" and key=="test")
		hit=hit+total
	end
	withDisplayFailure(ActionsManagerGURPS4e,"createActionMessage",{"effect dice","effect dice"},function()
		effects.onEffectDiceRoll(nil,pc,{sEffectRoll=effects.EFFECTDICE_HEAL,nTotal=4})
		effects.onEffectDiceRoll(nil,pc,{sEffectRoll=effects.EFFECTDICE_HIT,nTotal=3,sDamageNode="damage",sEffectKey="test"})
	end)
	InjuryManager.applyHealing,effects.storeHitEffectDice=heal,store
	assert(hp==4 and hit==3)
	print("PASS failed effect messages still heal and store hit dice exactly once")
end
local coreRoll=ActionsManager.roll
ActionsManager.roll = function(source, targets, roll)
	assert(source == pc and not thrown and #targets <= 1)
	thrown, opponent = roll, targets[1]
end
local function attack(source, secret)
	Session.IsHost = true
	queue.outputAttackResult({secret=secret}, source, pc, {sType="melee"}, 10, 13)
	Session.IsHost = false
end
local function sheet(kind, preview)
	local control = {["rollable_" .. kind]=true, getValue=function() return 11 end}
	local node = kind == "weaponparry" and mode or pc
	local action = RollableManager.getKind(control)
	if preview then return action.preview(control,node,pc) end
	action.roll(nil,control,node,pc)
end
local function finish(dice)
	-- The default 10 succeeds against 11 but fails against 9.
	dice = dice or {3,3,4}
	thrown.aDice = {{result=dice[1]},{value=dice[2],result=dice[2]},{result=dice[3]}}
	ActionsManager.handleResolution(thrown,pc,{opponent})
	thrown = nil
	if not Session.IsHost then
		Session.IsHost = true
		for _,answer in ipairs(DB.getChildList(pc,"gurps_defense_answers")) do
			handlers["charsheet.*.gurps_defense_answers.*onUpdate"](answer)
		end
		Session.IsHost = false
	end
end
local function pending()
	return DB.getChildList(queue.getQueuePath(ct))
end

do
	local faces,total=DiceManagerGURPS4e.get3d6Faces({aDice={{value=6,result=1},{result=2},{value=3}}})
	assert(table.concat(faces)=="623" and total==11 and DiceManagerGURPS4e.get3d6Total(faces)==total)
	for _,dice in ipairs({{},{{result=1},{result=2}},{{result=1},{result=2},{result=3},{}},
			{{result=1},{result=2},{}},{{result=1},{value=7},{result=2}}}) do
		assert(not DiceManagerGURPS4e.get3d6Faces({aDice=dice}))
	end
	print("PASS shared 3d6 extraction uses adjusted faces and rejects missing, extra or invalid dice")
end

do
	local settings, resolved, changed = {}, {}
	local standard
	OptionsManager.registerStandardOption = function(k) standard = k end
	OptionsManager.registerOptionData = function(t) settings[t.sKey] = t end
	for _,host in ipairs({true,false}) do
		Session.IsHost = host
		settings = {}
		OptionsGURPS4e.onInit()
		local defense = settings.PROMPTDEF
		assert(defense.bLocal and defense.sGroupRes=="option_header_client")
		assert(defense.tCustom.default==(host and "prompt" or "off"))
		assert(defense.tCustom.baseval=="off" and defense.tCustom.values=="prompt")
		for _,key in ipairs({"PROMPTDMG","PROMPTCONTEST","INJROLLDEATH","INJROLLKD","INJROLLSTUN","INJROLLCONSC"}) do
			local data=assert(settings[key])
			assert(data.bLocal and data.sGroupRes=="option_header_client")
			local custom=data.tCustom
			assert(custom.default=="off" and custom.baseval=="off" and custom.baselabelres=="option_val_off")
			assert(custom.values=="on|prompt" and custom.labelsres=="option_val_on|option_val_gurps_prompt")
		end
	end
	assert(defenseStrings.option_val_gurps_prompt=="Prompt")
	assert(defenseStrings.option_label_PROMPTDEF=="GURPS: Automate Active Defense Rolls")
	assert(defenseStrings.option_label_PROMPTDMG=="GURPS: Automate Damage Rolls")
	assert(defenseStrings.option_label_PROMPTCONTEST=="GURPS: Automate Contest Rolls")
	print("PASS GM and player Per User settings offer On, Prompt and Off for contest, damage and injury rolls, defaulting to Off")
	AttackResultChat.onInit()
	Session.IsHost = true
	AttackResultChat.onInit()
	local messages = {}
	Comm = {deliverOOBMessage=function(msg) assert(msg.type=="actionrollcomplete") end}
	local function isDefenseRequest(text)
		return text:find("defense_message_request",1,true) or text:find("May defend against",1,true)
	end
	Comm.deliverChatMessage = function(msg,user)
		if isDefenseRequest(msg.text) then return end
		assert(Session.IsHost and msg.secret==(user=="") and not msg.dice)
		table.insert(messages, msg.text)
	end
	ActorManager.resolveDisplayName = function(v) return v==pc and "Knight" or "Orc" end
	ActorManager.isFaction = function(v,f) return v==pc and f=="friend" end
	ActorManager.isVisible = function(v) return not ActorManager.getCTNode(v).hidden end
	local option = assert(settings.AUTOATTACKRES)
	assert(defenseStrings.option_label_AUTOATTACKRES=="GURPS: Automate Attack Resolution")
	assert(defenseStrings.option_label_AUTOINJROLL=="GURPS: Automate Injury Resolution")
	assert(defenseStrings.option_label_AUTOCONTESTRES=="GURPS: Automate Contest Resolution")
	assert(settings.AUTOCONTESTRES.tCustom.default=="all")
	for _,data in ipairs({option,settings.AUTOCONTESTRES,assert(settings.AUTOINJROLL)}) do
		assert(not data.bLocal and data.sGroupRes=="option_header_combat")
		assert(data.tCustom.values=="all|pc|npc" and data.tCustom.baseval=="off")
		assert(data.tCustom.labelsres=="option_val_all|option_val_pcs_only|option_val_npcs_only")
	end
	assert(settings.AUTOINJROLL.tCustom.default=="all")
	assert(not option.bLocal and option.sGroupRes == "option_header_combat" and option.tCustom.default == "off")
	local value = option.tCustom.default
	assert(standard=="SHRR" and not settings.SHRR and not settings.SHOWATTACKRES)
	assert(not settings.AUTORAPIDDEF)
	local reveal="on"
	local sharing="on"
	OptionsManager.getOption=function(k)
		if k=="AUTOATTACKRES" then return value end
		if k=="PROMPTCONTEST" then return "prompt" end
		if k=="AUTOCONTESTRES" then return "all" end
		assert(k=="SHRR")
		return sharing
	end
	OptionsManager.isOption = function(k,v)
		assert(k ~= "AUTORAPIDDEF", "legacy rapid-fire preferences must be ignored")
		return (k=="REVL" and v==reveal) or (Session.IsHost and k=="PROMPTDEF" and v=="prompt")
	end
	OptionsManager.registerCallback = function(k,f) assert(k == "AUTOATTACKRES"); changed = f end
	AttackResolutionManager.onTabletopInit()
	GameManager.addEventFunction("onGurpsAttackResolved", function(t)
		assert(Session.IsHost)
		table.insert(resolved,t)
	end)
	local function open(source, total, hits, secret)
		Session.IsHost = true
		local msg = {secret=secret}
		local roll = {sType=hits and "ranged" or "melee",sWeapon="Test",sMode="Strike",sNode="weapon.mode"}
		queue.outputAttackResult(msg,source,pc,roll,total,13,hits)
		assert(not thrown and not roll.tAttack and not roll.tContext)
		return msg.type
	end
	local function take(outcome, remaining)
		local t = table.remove(resolved,1)
		assert(t and t.sOutcome == outcome and t.nRemainingHits == remaining, outcome)
		assert(not next(resolved) and not thrown)
		return t
	end
	open(foe,10)
	queue.performPending(pending()[1],"dodge")
	finish()
	open(foe,17)
	assert(not next(resolved) and #pending() == 0)
	value = "all"; changed()
	withDisplayFailure(ActionsManagerGURPS4e,"createAttackMessage",{"attack message"},function()
		ActionMelee.onRoll(foe,pc,{sType="melee",nTarget=13,nTotal=17,nMod=0,bSecret=true})
	end)
	local failedMessage=take("miss",0)
	assert(failedMessage.bSecret and failedMessage.tAttack.nTotal==17 and failedMessage.tAttack.nTarget==13)
	print("PASS an attack with no chat message still resolves from its dice and target")
	do
		local resolve,private=ActorManager.resolveActor,ActionsManagerGURPS4e.isInjuryResultPrivate
		local lookups,checks=0,0
		ActorManager.resolveActor=function(v)
			lookups=lookups+1
			return resolve(v)
		end
		ActionsManagerGURPS4e.isInjuryResultPrivate=function(...)
			checks=checks+1
			return private(...)
		end
		open(foe,10)
		ActorManager.resolveActor,ActionsManagerGURPS4e.isInjuryResultPrivate=resolve,private
		assert(lookups==1 and checks==1,"creating a defense repeated participant or privacy checks")
		queue.removePending(pending()[1])
		take("cancelled")
		print("PASS defense queue and attack resolution reuse the attacker and share a single defender lookup and privacy check")
	end
	assert(open(foe,17) == "gurps_attack_result:melee:-")
	assert(take("miss",0).tAttack.bCriticalFailure)
	assert(open(foe,4) == "gurps_attack_result:melee:-")
	assert(take("criticalhit",1).tAttack.bCriticalSuccess and #pending() == 0)
	open(foe,10)
	local key = DB.getName(pending()[1])
	queue.performPending(pending()[1],"dodge")
	local late = thrown
	assert(not next(resolved))
	finish()
	local t = take("hit",1)
	assert(t.sUse == key and t.sAttacker == foe.path and t.sDefender == ct.path and not t.bSecret)
	assert(t.sType == "melee" and t.sModePath == "weapon.mode" and t.sWeapon == "Test" and t.sMode == "Strike")
	assert(t.tAttack.nMOS == 3 and t.sDefense == "dodge" and t.tDefense.nTarget == 9 and t.tDefense.nMOF == 1)
	queue.onDefenseResult(pc,late)
	assert(not next(resolved) and #pending() == 0)
	print("PASS attack resolution defaults off, immediate misses and critical hits, modified defense and duplicate completion")

	open(other,10)
	local first = pending()[1]
	open(other,9)
	local second = pending()[1] == first and pending()[2] or pending()[1]
	queue.performPending(second,"dodge")
	finish()
	assert(take("defended",0).tAttack.nTotal == 9)
	sheet("weaponparry")
	finish()
	t = take("defended",0)
	assert(t.sDefense == "parry" and t.sUse == DB.getName(first) and t.tDefense.nTarget == 11)
	withDisplayFailure(ActionsManagerGURPS4e,"outputRollMessage",{"roll","defense"},function()
		open(foe,10)
		queue.performPending(assert(pending()[1]),"dodge")
		finish()
	end)
	assert(take("hit",1).sDefense=="dodge" and #pending()==0)
	open(other,9)
	Session.IsHost=false
	sheet("dodge")
	withDisplayFailure(ActionsManagerGURPS4e,"outputRollMessage",{"defense"},finish)
	assert(take("defended",0).sDefense=="dodge" and #pending()==0)
	print("PASS failed attack and defense chat leaves both GM and player defenses resolved once")
	open(other,9)
	Session.IsHost = false
	sheet("dodge")
	finish()
	t = take("defended",0)
	assert(t.sDefense == "dodge" and t.tDefense.nMOS == 1 and #pending() == 0)
	open(other,8)
	local tower = ActionsManagerGURPS4e.prepareTowerRolls(pc,{ActionDefense.getRoll("block",11)})[1]
	tower.nTotal, tower.bTower = 10, true
	queue.onDefenseResult(pc,tower)
	assert(take("defended",0).bSecret)
	print("PASS independent attack contexts, reverse order, sheet parry, player dodge and tower privacy")

	do
		local notices, deliver = {}, ActionInjury.deliverMessage
		ActionInjury.deliverMessage = function(actor, text, secret)
			assert(actor==pc)
			if not isDefenseRequest(text) then table.insert(notices, text) end
		end
		local function undefended(...)
			open(...)
			trackerUndefended.window = {getDatabaseNode=function() return pending()[1] end}
			trackerUndefended.onButtonPress()
			assert(#pending()==0 and not queue.getSheetAttack(pc))
		end
		undefended(foe,10)
		local result = take("hit",1)
		assert(result.bUndefended and not result.tDefense and not result.bSecret)
		undefended(foe,10,3)
		assert(take("hit",3).bUndefended and messages[#messages]:find("attack_result_undefended",1,true))
		assert(not messages[#messages]:find("attack_result_no_defense",1,true) and messages[#messages]:find("attack_result_all_hit",1,true))
		undefended(foe,4,3)
		assert(take("criticalhit",3).bUndefended)
		undefended(foe,10,nil,true)
		assert(take("hit",1).bSecret)
		open(foe,10)
		queue.performPending(pending()[1],"dodge")
		trackerUndefended.onButtonPress()
		assert(#pending()==1 and not next(resolved), "dice in progress must keep the attack")
		finish()
		take("hit",1)
		value="off"; changed()
		local reported = #messages
		undefended(foe,10)
		assert(not next(resolved) and #messages==reported)
		assert(#notices==0, "an undefended attack was reported outside its summary")
		value="all"; changed()
		ActionInjury.deliverMessage = deliver
	end
	print("PASS No Defense lands every hit, says so in its summary, respects privacy and stays silent with automatic resolution off")

	for _,kind in ipairs({"dodge","block","parry","weaponparry"}) do
		local defense = kind == "weaponparry" and "parry" or kind
		attack(foe)
		local before = spent
		sheet(kind)
		local sKey = thrown.sDefenseAttack
		assert(thrown.nMod == -2)
		finish()
		t = take("hit",1)
		assert(t.sUse == sKey and t.sDefense == defense and spent == before+1)
		assert(t.tDefense.nTotal == 10 and t.tDefense.nTarget == 9 and t.tDefense.nMOF == 1)
		attack(other)
		sheet(kind)
		finish({2,3,4})
		t = take("defended",0)
		assert(t.sDefense == defense and t.tDefense.nMOS == 2 and t.tDefense.nTotal == 9)
		assert(#pending() == 0 and not queue.getSheetAttack(pc))
	end
	attack(other)
	sheet("dodge")
	thrown.nMod = 2
	finish({4,4,4})
	assert(take("defended",0).tDefense.nTarget == 13)
	attack(other)
	sheet("block")
	finish({6,6,6})
	assert(take("hit",1).tDefense.bCriticalFailure)
	open(other,9,3)
	Session.IsHost = false
	sheet("dodge")
	finish({1,1,1})
	assert(take("defended",0).tDefense.bCriticalSuccess)
	print("PASS player Dodge, Block and both parries return effective scores, three dice, margins and criticals with effects spent once")

	local function reply(sKey, data)
		Session.IsHost = true
		local node = create(path(pc,"gurps_defense_answers",sKey))
		node.value = type(data) == "string" and data or Utility.encodeJSON(data)
		handlers["charsheet.*.gurps_defense_answers.*onAdd"](node)
		assert(not DB.findNode(node.path))
	end
	attack(foe)
	local original = pending()[1]
	local sKey = DB.getName(original)
	local valid = {sKey=sKey,sDefender=ct.path,sUser=pc.owner,sType="dodge",nTarget=9,tDice={3,3,4}}
	for _,change in ipairs({
		{sKey="attack-9999"}, {sUser="Lee"}, {sDefender=other.path}, {sType="ability"}, {sType={"dodge"}},
		{nTarget="11"}, {nTarget=9.5}, {tDice="334"}, {tDice={3,4}}, {tDice={3,3,4,5}},
		{tDice={0,3,4}}, {tDice={7,3,4}}, {tDice={1.5,3,4}}, {tDice={"3",3,4}},
	}) do
		local bad = UtilityManager.copyDeep(valid)
		for k,v in pairs(change) do bad[k]=v end
		reply(sKey,bad)
		assert(not next(resolved) and pending()[1]==original)
	end
	reply(sKey,"invalid JSON")
	pc.owner = "Lee"
	reply(sKey,valid)
	pc.owner = "Pat"
	assert(not next(resolved) and pending()[1]==original)
	valid.nTotal,valid.sOutcome,valid.bSuccess = 3,"defended",true
	reply(sKey,valid)
	assert(take("hit",1).tDefense.nTotal == 10)
	open(foe,9)
	reply(sKey,valid)
	assert(not next(resolved) and #pending()==1)
	queue.removePending(pending()[1])
	take("cancelled")
	print("PASS invalid, stale and duplicate defense replies cannot consume a pending attack or supply its outcome")

	attack(foe)
	sheet("dodge")
	local held = thrown
	thrown = nil
	attack(other)
	selected = {other}
	sheet("block")
	selected = {}
	finish()
	assert(take("defended",0).sAttacker == other.path and #pending()==1)
	thrown,opponent = held,foe
	finish()
	assert(take("hit",1).sAttacker == foe.path and #pending()==0)
	open(foe,10,nil,true)
	local private = pending()[1]
	valid.sKey = DB.getName(private)
	reply(valid.sKey,valid)
	assert(not next(resolved) and pending()[1]==private)
	queue.removePending(private)
	take("cancelled")
	attack(other)
	local active = pending()[1]
	valid.sKey = DB.getName(active)
	local attempt = {sDefenseAttack=valid.sKey,sType="block",nTarget=11,nTotal=10,aDice={{result=3},{result=3},{result=4}}}
	for _,flag in ipairs({"bPreview","bSecret","bTower"}) do
		attempt[flag] = true
		queue.onDefenseResult(pc,attempt)
		attempt[flag] = nil
		assert(#DB.getChildList(pc,"gurps_defense_answers")==0)
	end
	Session.IsHost = true
	queue.performPending(active,"dodge")
	reply(valid.sKey,valid)
	assert(not next(resolved) and pending()[1]==active)
	finish()
	assert(take("defended",0).tDefense.nTarget==11)
	print("PASS reverse-order player replies, private entries, previews, tower routing and GM defense in progress")

	do
		local oldOption=OptionsManager.isOption
		OptionsManager.isOption=function(k,v) return k=="MANUALROLL" and v=="on" or oldOption(k,v) end
		open(other,10)
		local row=assert(pending()[1])
		local function manualEntry()
			local roll=assert(thrown)
			thrown=nil
			local entry=setmetatable({super={setData=noop,onClose=noop,processOK=function()
				error("cleared attack submitted manual dice")
			end}},{__index=_G})
			entry.self=entry
			setfenv(assert(loadstring(gurpsManualEntry)),entry)()
			entry.closeEntry=function() entry.closed=true; entry.onClose() end
			entry.setData(roll,pc,{other})
			return entry
		end
		queue.performPending(row,"dodge")
		local entry=manualEntry()
		queue.performPending(row,"dodge")
		assert(not thrown and #pending()==1)
		entry.onClose()
		queue.performPending(row,"dodge")
		entry=manualEntry()
		queue.removePending(row)
		take("cancelled")
		entry.processOK()
		assert(entry.closed and not next(resolved))
		print("PASS manual GM defenses block double clicks, allow retries after cancellation and reject cleared entries")

		attack(other)
		sheet("dodge")
		local delayed=thrown
		entry=manualEntry()
		Session.IsHost=true
		queue.removePending(pending()[1])
		take("cancelled")
		Session.IsHost=false
		entry.processOK()
		assert(entry.closed and not next(resolved))
		queue.onDefenseResult(pc,delayed)
		assert(#DB.getChildList(pc,"gurps_defense_answers")==0, "stale defense wrote a player answer")
		OptionsManager.isOption=oldOption
		print("PASS clearing the attack stops manual player dice and late sheet acknowledgements")
	end

	attack(other)
	attempt.sDefenseAttack = DB.getName(pending()[1])
	queue.onDefenseResult(pc,attempt)
	local answer = DB.getChildList(pc,"gurps_defense_answers")[1]
	assert(answer and answer.value ~= ct.path)
	Session.IsHost = true
	value = "off"; changed()
	queue.onPlayerDefenseResult(answer)
	assert(#pending()==0 and not next(resolved))
	attack(other)
	attempt.sDefenseAttack = DB.getName(pending()[1])
	queue.onDefenseResult(pc,attempt)
	answer = DB.getChildList(pc,"gurps_defense_answers")[1]
	assert(answer.value == ct.path)
	Session.IsHost = true
	queue.onPlayerDefenseResult(answer)
	assert(#pending()==0 and not next(resolved))
	value = "all"; changed()
	print("PASS switching automation off in flight and path-only player acknowledgements with automation off")

	open(foe,4,4,true)
	assert(#pending() == 1 and not next(resolved))
	queue.performPending(pending()[1],"dodge")
	finish()
	t = take("criticalhit",4)
	assert(t.nPotentialHits == 4 and t.bSecret and t.tAttack.bCriticalSuccess)
	open(other,4,3)
	queue.performPending(pending()[1],"dodge")
	finish()
	assert(take("criticalhit",1).tDefense.bSuccess)
	open(other,9,3)
	queue.performPending(pending()[1],"dodge")
	finish()
	assert(take("hit",1).nPotentialHits == 3)
	open(other,10)
	queue.cancelPendingRoll(pending()[1].path)
	assert(not next(resolved))
	queue.removePending(pending()[1])
	take("cancelled")
	open(other,10)
	value = "off"; changed()
	value = "all"; changed()
	sheet("dodge")
	finish()
	assert(not next(resolved) and #pending() == 0)
	open(other,10)
	local row = pending()[1]
	queue.onCombatantDeleted(other)
	take("cancelled")
	assert(not DB.findNode(row.path) and not queue.getSheetAttack(pc) and not next(resolved))
	print("PASS rapid-fire attack context, manual clear, attempt cancellation, option changes and deleted attackers")

	assert(ActionRanged.getRapidFireHits({nRoF=10,nRcl=1},5,16)==10 and ActionRanged.getRapidFireHits({nRoF=10,nRcl=1,nShotsFired=3},5,16)==3)
	assert(ActionRanged.getRapidFireHits({nRoF=2,nRoFMultiplier=9,nRcl=1,nShotsFired=1},5,16)==9)
	print("PASS rapid fire never reports more hits than the shots fired")
	do
		local hits=ActionRanged.getRapidFireHits({nRoF=5,nRcl=2},7,13)
		assert(hits==4)
		for _,case in ipairs({
			{{3,4,5},"hit",4},      -- failed defense
			{{3,4,4},"hit",3},      -- exact success
			{{3,3,3},"hit",1},      -- success by two
			{{2,3,3},"defended",0}, -- exact coverage
			{{2,2,2},"defended",0}, -- excess margin
		}) do
			open(other,7,hits)
			queue.performPending(pending()[1],"dodge")
			finish(case[1])
			assert(take(case[2],case[3]).nPotentialHits==hits)
		end
		open(foe,7,hits)
		Session.IsHost=false
		sheet("dodge")
		finish({2,3,3})
		assert(take("hit",2).tDefense.nTarget==9)
		open(other,9,1)
		queue.performPending(pending()[1],"dodge")
		finish()
		take("defended",0)
		print("PASS rapid-fire Dodge uses actual recoil hits and modified defense margin, including exact and excess successes")

		for _,total in ipairs({7,4}) do
			open(foe,total,ActionRanged.getRapidFireHits({nRoF=10,nRcl=1},total,13))
			queue.performPending(pending()[1],"dodge")
			finish({1,1,2})
			local critical=total==4
			assert(take(critical and "criticalhit" or "defended",critical and 1 or 0).tDefense.bCriticalSuccess)
		end
		for _,case in ipairs({{{3,4,5},4},{{3,4,4},3},{{2,2,2},1}}) do
			open(other,4,4,true)
			queue.performPending(pending()[1],"dodge")
			finish(case[1])
			assert(take("criticalhit",case[2]).bSecret)
		end
		print("PASS critical defenses avoid all eligible hits and a critical burst always retains its first hit")

		for _,kind in ipairs({"dodge","parry","block","weaponparry"}) do
			open(other,7,hits)
			Session.IsHost=false
			sheet(kind)
			finish()
			assert(take("hit",2).tDefense.nMOS==1)
		end
		print("PASS rapid-fire Dodge, Block, Parry and weapon parry all use the defense margin")
	end

	local result = open(foe,10):match("melee:(.+)$")
	local getId=AbilitySequenceManager.getCombatantId
	local defenderId="first"
	AbilitySequenceManager.getCombatantId=function(s)
		if s==other.path then return defenderId end
		return getId(s)
	end
	queue.handleAttackDrop({sResult=result,sDefender=other.path})
	queue.handleAttackDrop({sResult=result,sDefender=other.path})
	local rows = DB.getChildList(queue.getQueuePath(other))
	assert(#rows == 1 and #pending() == 1)
	queue.onCombatantDeleted(other)
	local removed = take("cancelled")
	assert(removed.sDefender == other.path and removed.sResult == result)
	-- The mock DB does not recursively delete children.
	DB.deleteNode(rows[1])
	defenderId="replacement"
	queue.handleAttackDrop({sResult=result,sDefender=other.path})
	queue.handleAttackDrop({sResult=result,sDefender=other.path})
	rows=DB.getChildList(queue.getQueuePath(other))
	assert(#rows==1,"a new defender in the same tracker slot must be eligible exactly once")
	queue.removePending(rows[1])
	take("cancelled")
	AbilitySequenceManager.getCombatantId=getId
	foe.hidden = true
	queue.performPending(pending()[1],"dodge")
	finish()
	t = take("hit",1)
	assert(t.sResult == result and t.sUse ~= removed.sUse and t.bSecret)
	foe.hidden = false
	print("PASS one chat result across defenders, duplicate drop, defender removal and later privacy change")

	-- Exercise the existing owner-written attack transport with controlled JSON.
	create(path(pc,"combat.meleecombatlist"))
	create(path(weapon,"meleemodelist"))
	do
		local key=path(pc,"gurps_defense_results.attack-replay")
		local function submit(data)
			local node=create(key)
			node.value=data
			queue.onPlayerAttackResult(node)
			assert(not DB.findNode(key))
		end
		submit("invalid JSON")
		assert(not next(resolved))
		local data=Utility.encodeJSON({sType="melee",sModePath=mode.path,sAttacker=ct.path,
			sDefender=other.path,nTarget=13,tDice={1,1,1}})
		submit(data)
		take("criticalhit",1)
		submit(data)
		assert(not next(resolved),"replayed critical hit resolved twice")
		print("PASS malformed player attacks are ignored and duplicate immediate hits cannot trigger damage twice")

		key=path(pc,"gurps_defense_results.attack-retired")
		local ordinary=Utility.encodeJSON({sType="melee",sModePath=mode.path,sAttacker=ct.path,
			sDefender=other.path,nTarget=13,tDice={3,3,3}})
		submit(ordinary)
		assert(#DB.getChildList(queue.getQueuePath(other))==1)
		queue.onCombatantDeleted(ct)
		take("cancelled")
		-- Simulate the PC returning at the same path before a delayed owner update.
		queue.handleAttackDrop({sResult=key,sDefender=foe.path})
		assert(#DB.getChildList(queue.getQueuePath(foe))==0,"retired chat key remained draggable")
		submit(ordinary)
		assert(#DB.getChildList(queue.getQueuePath(other))==0,"replayed player attack reopened after tracker removal")
		key=path(pc,"gurps_defense_results.attack-new")
		submit(ordinary)
		local fresh=DB.getChildList(queue.getQueuePath(other))
		assert(#fresh==1,"a fresh attack from the returning PC was blocked")
		queue.removePending(fresh[1])
		assert(take("cancelled").sResult==key)
		print("PASS removing the attacker retires chat drops and repeated player writes even after tracker path reuse")
	end
	local function playerAttack(die,rangedMode,secret)
		Session.IsHost = false
		local roll = {sType=rangedMode and "ranged" or "melee",sNode=(rangedMode or mode).path,
			aDice={{result=die},{result=die},{result=die}}}
		local msg = {secret=secret}
		local output, shown = ActionsManagerGURPS4e.outputRollMessage, false
		ActionsManagerGURPS4e.outputRollMessage = function(...)
			assert(#DB.getChildList(pc,"gurps_defense_results")==0, "the dice must reach chat before the result is submitted")
			shown = true
			return output(...)
		end
		queue.outputAttackResult(msg,pc,other,roll,die*3,13,rangedMode and 99 or nil)
		ActionsManagerGURPS4e.outputRollMessage = output
		assert(shown and not next(resolved))
		Session.IsHost = true
		for _,entry in ipairs(DB.getChildList(pc,"gurps_defense_results")) do
			handlers["charsheet.*.gurps_defense_results.*onUpdate"](entry)
		end
		return msg.type
	end
	do
		value="pc"; changed()
		open(other,17)
		assert(not next(resolved))
		playerAttack(1)
		assert(take("criticalhit",1).sAttacker==ct.path)
		attack(other)
		attempt.sDefenseAttack=DB.getName(pending()[1])
		queue.onDefenseResult(pc,attempt)
		local ack=assert(DB.getChildList(pc,"gurps_defense_answers")[1])
		assert(ack.value==ct.path)
		Session.IsHost=true
		queue.onPlayerDefenseResult(ack)
		assert(#pending()==0 and not next(resolved))

		value="npc"; changed()
		playerAttack(1)
		assert(not next(resolved))
		open(other,17)
		assert(take("miss",0).sAttacker==other.path)
		attack(other)
		sheet("dodge")
		finish()
		take("defended",0)

		-- Narrowing the scope retires only the excluded automation contexts.
		value="all"; changed()
		open(other,10)
		playerAttack(3)
		value="pc"; changed()
		value="all"; changed()
		queue.performPending(assert(pending()[1]),"dodge")
		finish()
		assert(not next(resolved) and #pending()==0)
		local entry=assert(DB.getChildList(queue.getQueuePath(other))[1])
		queue.onDefenseResult(other,{sPendingDefense=entry.path,sType="block",nTotal=12,nTarget=10})
		assert(take("hit",1).sAttacker==ct.path)
		print("PASS PC and NPC scope follows the attacker and preserves eligible pending attacks and manual defenses")
	end
	assert(playerAttack(6) == "gurps_attack_result:melee:-")
	assert(take("miss",0).sAttacker == ct.path)
	assert(playerAttack(1) == "gurps_attack_result:melee:-")
	assert(take("criticalhit",1).sWeapon == "Rapier")
	playerAttack(3)
	row = DB.getChildList(queue.getQueuePath(other))[1]
	assert(row and not next(resolved))
	queue.onDefenseResult(other,{sPendingDefense=row.path,sType="block",nTotal=11,nTarget=12})
	t = take("defended",0)
	assert(t.sDefender == other.path and t.tAttack.nTotal == 9 and t.tDefense.nMOS == 1)
	do
		local weapons=create(path(pc,"combat.rangedcombatlist"))
		local rifle=create(path(weapons,"id-1"))
		local modes=create(path(rifle,"rangedmodelist"))
		local burst=create(path(modes,"id-1"))
		DB.setValue(rifle,"name","string","Rifle")
		DB.setValue(burst,"rof","string","3")
		DB.setValue(burst,"rcl","string","2")
		-- Host uses the player's weapon and dice, not the supplied 99 hits.
		local buildAttack=ActionsManagerGURPS4e.getAttackRoll
		ActionsManagerGURPS4e.getAttackRoll=function() error("player result rebuilt the attack roll") end
		playerAttack(2,burst)
		ActionsManagerGURPS4e.getAttackRoll=buildAttack
		local entry=assert(DB.getChildList(queue.getQueuePath(other))[1])
		queue.onDefenseResult(other,{sPendingDefense=entry.path,sType="dodge",nTotal=10,nTarget=11})
		local final=take("hit",1)
		assert(final.nPotentialHits==3 and final.sWeapon=="Rifle" and final.sDefender==other.path)
		for _,rof in ipairs({"2 X 3", "2×3", "2x3"}) do
			DB.setValue(burst,"rof","string",rof)
			local shots, multiplier = ActionRanged.getRateOfFire(burst)
			assert(shots == 2 and multiplier == 3)
		end
		DB.setValue(burst,"rcl","string","1")
		local ranged=ActionRanged.getRoll(pc,burst.path)
		assert(ranged.nRoF==2 and ranged.nRoFMultiplier==3 and ActionRanged.getRapidFireHits(ranged,6,13)==6)
		playerAttack(2,burst)
		entry=assert(DB.getChildList(queue.getQueuePath(other))[1])
		queue.onDefenseResult(other,{sPendingDefense=entry.path,sType="dodge",nTotal=12,nTarget=11})
		assert(take("hit",6).nPotentialHits==6)
		print("PASS GM defense against a player burst uses the host's rate of fire cap and recoil")
	end
	value = "off"; changed()
	local reported = #messages
	playerAttack(6)
	assert(not next(resolved) and #DB.getChildList(pc,"gurps_defense_results") == 0)
	print("PASS player attack resolution uses validated weapon and dice, leaving off-mode chat and transport unchanged")

	open(foe,17)
	assert(#messages == reported and not next(resolved))
	value = "all"; changed()
	Interface.getString = function(k) return defenseStrings[k] or k end
	local function check(t, attackMargin, defense, defenseMargin)
		assert(t.tAttack.nMargin == attackMargin and t.sDefense == defense)
		assert((t.tDefense and t.tDefense.nMargin) == defenseMargin)
	end
	open(other,9)
	sheet("weaponparry")
	local duplicate = thrown
	finish()
	check(take("defended",0),4,"parry",1)
	queue.onDefenseResult(pc,duplicate)
	assert(not next(resolved))
	open(foe,10,nil,true)
	queue.performPending(pending()[1],"dodge")
	finish()
	t = take("hit",1)
	assert(t.bSecret)
	check(t,3,"dodge",-1)
	open(foe,17)
	t = take("miss",0)
	check(t,-4)
	assert(t.tAttack.bCriticalFailure)
	open(foe,4)
	t = take("criticalhit",1)
	check(t,9)
	assert(t.tAttack.bCriticalSuccess)
	print("PASS each GM resolution reports both checks once and stays out of chat while summaries are off")

	open(other,10)
	Session.IsHost = false
	sheet("dodge")
	finish()
	check(take("defended",0),3,"dodge",1)
	open(foe,10)
	Session.IsHost = false
	sheet("weaponparry")
	finish()
	check(take("hit",1),3,"parry",-1)
	open(other,10)
	local legacy = create(path(pc,"gurps_defense_answers",DB.getName(pending()[1])))
	legacy.value = ct.path
	queue.onPlayerDefenseResult(legacy)
	check(take("unreported"),3)
	open(other,10)
	queue.removePending(pending()[1])
	check(take("cancelled"),3)
	for _,total in ipairs({9,4}) do
		open(other,total,3)
		queue.performPending(pending()[1],"dodge")
		finish()
		check(take(total==4 and "criticalhit" or "hit",1),13-total,"dodge",1)
	end
	print("PASS resolution results for player defenses, legacy acknowledgements, cleared entries and remaining burst hits")

	do
		local deliver = Comm.deliverChatMessage
		local results = {}
		local function capture(msg, private)
			assert(Session.IsHost and msg.secret==private and msg.font=="chat_record_share")
			assert(not msg.dice and not msg.type and msg.sender=="Orc ► Knight")
			table.insert(results,msg)
		end
		Comm.deliverChatMessage = function(msg,user)
			if isDefenseRequest(msg.text) then return end
			assert(user==nil or user=="")
			capture(msg,user=="")
		end
		local function check(private, text, hits)
			local msg = assert(table.remove(results,1))
			local header = "[ATTACK] Test (Strike)" .. (hits and (" ["..hits.." hits]") or "")
			assert(#results==0 and msg.secret==private and msg.text==header.."\n"..text,msg.text)
		end

		open(other,14)
		take("miss",0)
		check(false,"[ Failure! ] by 1")
		open(other,4)
		take("criticalhit",1)
		check(false,"[ Critical Hit! ] No defense allowed")
		open(other,9)
		assert(#results==0)
		Session.IsHost=false
		sheet("weaponparry")
		local roll=thrown
		finish()
		local outcome=take("defended",0)
		check(false,"[DEFENSE] Parry — Success by 1\n[ Defended! ]")
		AttackResultChat.onResolved(outcome)
		Session.IsHost=true
		queue.onDefenseResult(pc,roll)
		assert(#results==0)
		open(foe,10)
		queue.performPending(pending()[1],"dodge")
		finish()
		take("hit",1)
		check(false,"[DEFENSE] Dodge — Failure by 1\n[ Hit! ]")
		print("PASS automatic attack resolution always sends one final result for GM and player defenses")

		open(other,9)
		Session.IsHost=false
		sheet("parry")
		finish({1,1,2})
		take("defended",0)
		check(false,"[DEFENSE] Parry — Critical success by 7\n[ Defended! ]")
		open(other,9)
		Session.IsHost=false
		sheet("block")
		finish({4,4,5})
		take("hit",1)
		check(false,"[DEFENSE] Block — Failure by 2\n[ Hit! ]")
		open(other,9,1)
		queue.performPending(pending()[1],"dodge")
		finish({3,4,4})
		take("defended",0)
		check(false,"[DEFENSE] Dodge — Success by 0\n[ Defended! ]")
		open(other,9,1)
		queue.performPending(pending()[1],"dodge")
		finish({6,6,6})
		take("hit",1)
		check(false,"[DEFENSE] Dodge — Critical failure by 7\n[ Hit! ]")
		open(other,9)
		queue.onDefenseResult(pc,{sPendingDefense=pending()[1].path,sType="parry",nTotal=17,nTarget=18})
		take("hit",1)
		check(false,"[DEFENSE] Parry — Failure by 0\n[ Hit! ]")
		print("PASS melee and single-shot ranged outcomes preserve defense margins for critical, exact and automatic results")
		reveal="off"
		open(other,9)
		queue.performPending(pending()[1],"dodge")
		thrown=hiddenThrow(pc,other,thrown,10)
		finish()
		assert(not take("defended",0).bSecret)
		check(false,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
		reveal="on"

		for _,actor in ipairs({other,ct}) do
			actor.hidden=true
			open(other,9)
			actor.hidden=false
			queue.performPending(pending()[1],"dodge")
			assert(thrown.bSecret,"revealing a participant exposed the pending defense roll")
			finish()
			take("defended",0)
			check(true,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
			open(other,9)
			queue.performPending(pending()[1],"dodge")
			actor.hidden=true
			finish()
			actor.hidden=false
			take("defended",0)
			check(true,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
		end
		open(other,4,nil,true)
		take("criticalhit",1)
		check(true,"[ Critical Hit! ] No defense allowed")
		for _,flag in ipairs({"bTower","bSecret"}) do
			open(other,9)
			queue.performPending(pending()[1],"dodge")
			thrown[flag]=true
			finish()
			take("defended",0)
			check(true,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
		end
		for _,setting in ipairs({"off","pconly","pc","on"}) do
			sharing=setting
			open(other,17)
			take("miss",0)
			check(setting=="off","[ Critical Failure! ] by 4")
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
		print("PASS final chat keeps secret and tower rolls, hidden participants and CoreRPG restricted results local")

		other.hidden=true
		local msg={}
		queue.outputAttackResult(msg,other,nil,{sType="melee",sWeapon="Test",sMode="Strike"},9,13)
		assert(#results==0 and #pending()==0)
		other.hidden=false
		local drag={getMetaData=function() return msg.type:match("melee:(.+)$") end,getSecret=no}
		assert(queue.onChatAttackDrop({sTargetPath=ct.path,draginfo=drag}))
		queue.performPending(pending()[1],"dodge")
		finish()
		assert(take("defended",0).bSecret)
		check(true,"[DEFENSE] Dodge — Success by 1\n[ Defended! ]")
		print("PASS a delayed GM chat drop preserves hidden attacker privacy after reveal")

		for _,total in ipairs({9,4}) do
			open(other,total,3)
			Session.IsHost=false
			sheet("parry")
			finish()
			take(total==4 and "criticalhit" or "hit",1)
			check(false,"[DEFENSE] Parry — Success by 1\n"..
				(total==4 and "[ Critical Hit! ]" or "[ Hit! ]").." 1 of 3 hit, 2 avoided",3)
		end
		open(foe,10,3)
		queue.performPending(pending()[1],"dodge")
		finish()
		take("hit",3)
		check(false,"[DEFENSE] Dodge — Failure by 1\n[ Hit! ] All 3 hit",3)
		open(other,9,3)
		queue.performPending(pending()[1],"dodge")
		finish({3,4,4})
		take("hit",2)
		check(false,"[DEFENSE] Dodge — Success by 0\n[ Hit! ] 2 of 3 hit, 1 avoided",3)
		open(other,9,5)
		queue.performPending(pending()[1],"dodge")
		finish({3,3,3})
		take("hit",2)
		check(false,"[DEFENSE] Dodge — Success by 2\n[ Hit! ] 2 of 5 hit, 3 avoided",5)
		open(other,9,3)
		Session.IsHost=false
		sheet("dodge")
		finish()
		take("hit",1)
		check(false,"[DEFENSE] Dodge — Success by 1\n[ Hit! ] 1 of 3 hit, 2 avoided",3)
		open(other,9,3)
		queue.performPending(pending()[1],"dodge")
		finish({3,3,3})
		take("defended",0)
		check(false,"[DEFENSE] Dodge — Success by 2\n[ Defended! ] All 3 hits avoided",3)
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
		check(false,"[DEFENSE] Dodge — Success by 1\n[ Critical Hit! ] 2 of 4 hit, 2 avoided",4)
		print("PASS burst chat reports avoided and remaining hits for partial, complete and private critical results")
		open(other,10)
		reply(DB.getName(pending()[1]),ct.path)
		take("unreported")
		open(other,10)
		queue.removePending(pending()[1])
		take("cancelled")
		value="off"; changed()
		open(other,17)
		assert(#results==0 and not next(resolved))
		Comm.deliverChatMessage=deliver
		print("PASS final chat skips cancelled, unreported and disabled results")
	end
	Interface.getString = identity

	-- Use the actual CoreRPG dialog queue, shared window and button scripts.
	local optionPrompt = assert(settings.PROMPTDEF)
	local prompts = optionPrompt.tCustom.default
	local gmDefense="prompt"
	local isOption, send, originalInterface = OptionsManager.isOption, Comm.deliverOOBMessage, Interface
	local events, packets, callbacks, online = {}, {}, {}, true
	local window, onClosed, onOption
	OptionsManager.isOption = function(k,v)
		if k=="PROMPTDEF" then return (Session.IsHost and gmDefense or prompts)==v end
		return isOption(k,v)
	end
	OptionsManager.registerCallback = function(k,f) assert(not Session.IsHost and k=="PROMPTDEF"); onOption=f end
	User = {
		getActiveUsers=function() return online and {"Pat"} or {} end,
		getActiveIdentities=function(user) assert(user=="Pat" or (not Session.IsHost and not user)); return {"id-1"} end,
		addEventHandler=function(event,fn) events[event]=fn end,
	}
	local ids = {[ct.path]="ct1",[foe.path]="ct2",[other.path]="ct3"}
	AbilitySequenceManager.getCombatantId = function(s) return ids[s] end
	local registerOOB=OOBManager.registerOOBMsgHandler
	OOBManager.registerOOBMsgHandler = function(k,f)
		callbacks[k]=f
		registerOOB(k,f)
	end
	Comm.deliverOOBMessage = function(msg,user)
		if msg.type=="actionrollcomplete" then return end
		assert(Session.IsHost and user=="Pat")
		assert(not msg.nTotal and not msg.tAttack and not msg.nTarget and not msg.sScore)
		table.insert(packets,msg)
	end
	local function field()
		local f = {}
		f.setVisible=function(b) f.visible=b end
		f.setEnabled=function(b) f.enabled=b end
		f.setAnchor=noop
		f.getValue=function() return f.text end
		f.setValue=function(v) f.text=v end
		f.setText,f.setCaption=f.setValue,f.setValue
		f.setIcons,f.setAnchoredWidth=noop,noop
		f.setTooltipText=function(s) f.tooltip=s end
		return f
	end
	Interface = {
		getString=function(k) return defenseStrings[k] or k end,
		addKeyedEventHandler=function(event,class,fn)
			assert(event=="onWindowClosed" and class=="gurps_contest_prompt")
			onClosed=fn
		end,
		findWindow=function() return window end,
		openWindow=function(class)
			local w=setmetatable({bringToFront=noop},{__index=_G})
			for _,name in ipairs(promptControls) do w[name]=field() end
			window,w.self=w,w
			local list=w.weaponparries
			w.height=promptLayout.height
			w.setSize=function(width,height)
				assert(width==promptLayout.width)
				assert(height>=promptLayout.height and height<=promptLayout.maximum)
				w.height=height
				list.height=height+promptLayout.listBottom-promptLayout.listTop
			end
			list.window,list.rows,list.applySort=w,{},noop
			list.createWindow=function()
				local row=setmetatable({windowlist=list,weaponmode=field(),score=field(),roll=field()},{__index=_G})
				setfenv(assert(loadstring(parryRowScript)),row)()
				local setMode=row.setMode
				local key
				row.setMode=function(modePath,...)
					key=modePath
					list.rows[key]=row
					return setMode(modePath,...)
				end
				row.close=function() list.rows[key]=nil end
				return row
			end
			w.close=function()
				assert(w==window)
				w.onClose()
				window=nil
				onClosed(class)
			end
			setfenv(assert(loadstring(contestDialog)),w)()
			return w
		end,
	}
	ContestPromptManager.onInit()
	DefensePromptManager.onInit()
	Session.IsHost=true
	DefensePromptManager.onTabletopInit()
	Session.IsHost=false
	DefensePromptManager.onTabletopInit()
	local function deliver(kind)
		local msg=assert(table.remove(packets,1))
		assert(msg.type==kind)
		Session.IsHost=false
		callbacks[kind](msg)
		return msg
	end
	local function offer(source)
		open(source,10)
		return deliver("gurpsdefenseprompt")
	end
	local function page(button, position)
		local current = window
		assert(window.previous.visible and window.nextprompt.visible)
		button.window = window
		button.onButtonPress()
		assert(window == current and window.position.visible and window.position.text == position)
	end
	local function click(choice)
		assert(not Session.IsHost and window)
		if choice and window.weaponparries.rows[choice] then
			parryButton.window=window.weaponparries.rows[choice]
			parryButton.onButtonPress()
		elseif choice then
			assert(window[choice].visible and window[choice].enabled)
			defenseButton.window=window
			defenseButton.getName=function() return choice end
			defenseButton.onButtonPress()
		else
			prompt_pass.window=window
			prompt_pass.onButtonPress()
		end
	end
	local function clear(row)
		Session.IsHost=true
		queue.removePending(row or pending()[1])
	end
	local dismiss=ContestPromptManager.DISMISS
	DB.setValue(pc,"combat.block","number",10)
	DB.setValue(pc,"combat.parry","number",12)
	local requests, deliverChat = {}, Comm.deliverChatMessage
	Comm.deliverChatMessage = function(msg,user)
		if isDefenseRequest(msg.text) then
			table.insert(requests,{text=msg.text,user=user,secret=msg.secret})
		else
			deliverChat(msg,user)
		end
	end
	local function announced(...)
		local expected = {...}
		assert(#requests==#expected, #requests)
		for i,user in ipairs(expected) do
			assert(requests[i].user==user and (not not requests[i].secret)==(#expected==1))
			assert(requests[i].text=="[DEFENSE]\nMay defend against Orc: Test (Strike)", requests[i].text)
		end
		requests = {}
	end
	value="all"; changed()
	offer(foe)
	announced("Pat","")
	assert(not window and #pending()==1)
	clear()
	deliver(dismiss)
	gmDefense="off"
	offer(foe)
	announced("Pat","")
	clear()
	deliver(dismiss)
	gmDefense="prompt"
	for _,scope in ipairs({"off","pc"}) do
		value=scope; changed()
		offer(foe)
		announced()
		assert(#pending()==1, "a silent attack lost its tracker entry")
		clear()
		deliver(dismiss)
	end
	value="all"; changed()
	prompts="prompt"
	online=false
	open(foe,10)
	announced("")
	clear()
	online=true
	open(foe,10,nil,true)
	announced("")
	clear()
	foe.hidden=true
	open(foe,10)
	announced("")
	clear()
	foe.hidden=false
	open(foe,17)
	open(foe,4)
	announced()
	assert(#packets==0 and #pending()==0)
	value="off"; changed()
	while next(resolved) do table.remove(resolved) end
	Comm.deliverChatMessage = deliverChat
	print("PASS one chat line announces each active defense to the GM and the PC's player, and private attacks only to the GM")
	do
		local visible,callback
		local register=OptionsManager.registerCallback
		OptionsManager.registerCallback=function(k,f) assert(k=="PROMPTDEF"); callback=f end
		OptionsManager.unregisterCallback=function(k,f) assert(k=="PROMPTDEF" and f==callback); callback=nil end
		tracker_defenses.getWindows=function() return {} end
		tracker_defenses.self=tracker_defenses
		tracker_defenses.window={getDatabaseNode=function() return ct end}
		tracker_defenses.setDatabaseNode=function(node) assert(node.path==queue.getQueuePath(ct)) end
		tracker_defenses.setVisible=function(v) visible=v end
		tracker_defenses.onInit()
		assert(visible)
		gmDefense="off"; callback()
		assert(not visible)
		WindowManagerGURPS4e.showPendingAction=function() error("GM tracker disabled") end
		offer(other)
		assert(window and #pending()==1)
		click("dodge")
		finish()
		deliver(dismiss)
		assert(#pending()==0 and not window)
		open(other,10,nil,true)
		assert(#pending()==0)

		local reported = #messages
		local function hidden(source, ...)
			open(source,...)
			while next(packets) do table.remove(packets) end
			return string.format("attack-%09d", DB.getValue("gurps_pendingdefenses.nextattack", 0))
		end
		local function answers(key)
			sheet("dodge")
			assert(thrown.sDefenseAttack==key, "defense answered the wrong attack")
			finish()
			Session.IsHost=true
		end
		local function endTurn()
			Session.IsHost=true
			CombatManagerGURPS4e.onActorEndTurn(foe)
		end
		local first, second = hidden(foe,10), hidden(foe,10)
		assert(first < second)
		answers(second)
		answers(first)
		assert(#pending()==0)
		first, second = hidden(foe,10), hidden(other,10)
		assert(queue.getSheetAttack(pc)==other)
		answers(second)
		hidden(other,10)
		selected={foe}
		answers(first)
		selected={}
		assert(#pending()==1)
		endTurn()
		assert(#pending()==0 and not queue.getSheetAttack(pc))
		answers(nil)
		while next(packets) do table.remove(packets) end

		offer(foe)
		offer(other)
		assert(window and window.position.visible and #pending()==2)
		endTurn()
		deliver(dismiss)
		deliver(dismiss)
		assert(not window and #pending()==0 and #messages==reported)
		print("PASS hidden attacks answer newest first across attackers and close silently when a turn ends")

		gmDefense="prompt"; callback()
		WindowManagerGURPS4e.showPendingAction=noop
		first = hidden(foe,10)
		second = hidden(foe,10)
		endTurn()
		assert(#pending()==2 and select(2,queue.getSheetAttack(pc))==first)
		clear()
		clear()
		while next(packets) do table.remove(packets) end
		assert(visible)
		tracker_defenses.onClose()
		assert(not callback)
		OptionsManager.registerCallback=register
		print("PASS GM defense Off hides the helper without disabling player prompts or leaving hidden private rows")
	end
	local before=spent
	local request=offer(foe)
	assert(window and window.title.text=="Active Defense" and window.participants.text:find("Orc attacks Knight"))
	assert(window.roll.visible==false and window.pass.text=="Later" and not window.check.visible)
	assert(window.dodge.text=="Dodge 9" and window.block.text=="Block 8" and window.parry.text=="Parry 10")
	assert(not window.position.visible and not window.nextprompt.visible and not window.previous.visible)
	assert(window.weapon.text=="Test" and window.mode.text=="Strike" and window.context.text=="Melee")
	local rapier=assert(window.weaponparries.rows[mode.path])
	assert(rapier.weaponmode.text=="Rapier" and rapier.score.text=="9F")
	assert(spent==before and not thrown)
	callbacks[request.type](request)
	click(mode.path)
	assert(not window and thrown.sWeapon=="Rapier" and thrown.sDefenseAttack==request.sId)
	assert(opponent==foe and spent==before+1)
	finish()
	deliver(dismiss)
	assert(not next(resolved) and #pending()==0)
	do
		offer(foe)
		local first = pending()[1]
		assert(window.undefended.visible)
		prompt_undefended.window = window
		prompt_undefended.onButtonPress()
		assert(not window and not thrown and #pending()==1)
		Session.IsHost = true
		local answers = DB.getChildList(pc,"gurps_defense_answers")
		assert(#answers==1)
		handlers["charsheet.*.gurps_defense_answers.*onUpdate"](answers[1])
		assert(#pending()==0 and not DB.findNode(first.path))
		deliver(dismiss)
	end
	print("PASS a player can answer the prompt with No Defense")
	print("PASS optional owner prompts, secret/inactive exclusions, public weapon parry and independent automation settings")

	do
		local item=create(path(pc,"inventorylist.id-2"))
		local sword=create(path(pc,"combat.meleecombatlist.id-2"))
		local modes=create(path(sword,"meleemodelist"))
		sword.shortcut=item.path
		DB.setValue(sword,"name","string","Sword")
		DB.setValue(item,"carried","number",1)
		local function parryMode(i,score)
			local m=create(path(modes,"id-"..i))
			DB.setValue(m,"name","string","Mode "..i)
			DB.setValue(m,"parry","string",score)
			return m
		end
		local valid=parryMode(1,"12U")
		local invalid=parryMode(2,"No")
		local carried=path(pc,"inventorylist.*.carried").."onUpdate"
		local refreshed=path(pc,"combat.meleecombatlist.*.meleemodelist.*").."onChildUpdate"
		local req=offer(foe)
		local list=window.weaponparries
		assert(list.visible and list.rows[mode.path] and not list.rows[valid.path])
		DB.setValue(item,"carried","number",2)
		handlers[carried]()
		assert(list.rows[valid.path].weaponmode.text=="Sword (Mode 1)")
		assert(list.rows[valid.path].score.text=="10U" and not list.rows[invalid.path])
		parryMode(3,"11")
		handlers[refreshed]()
		assert(not window.parryscroll.visible and list.height>=66 and list.height<88)
		for i=4,8 do parryMode(i,"11") end
		handlers[refreshed]()
		assert(window.parryscroll.visible and list.height>=132 and window.height==promptLayout.maximum)
		assert(list.rows[path(modes,"id-8")] and not list.rows[invalid.path])
		DB.setValue(item,"carried","number",1)
		handlers[carried]()
		assert(not window.parryscroll.visible and not list.rows[valid.path] and list.height>=22 and list.height<44)
		DB.setValue(mode,"parry","string","-")
		handlers[refreshed]()
		assert(not list.visible and not next(list.rows) and window.height==promptLayout.defenseHeight and window.parry.enabled)
		DB.setValue(mode,"parry","string","11F")
		DB.setValue(item,"carried","number",2)
		handlers[carried]()
		click(valid.path)
		assert(thrown.sWeapon=="Sword" and thrown.sMode=="Mode 1" and thrown.sDefenseAttack==req.sId)
		assert(not handlers[carried] and not handlers[refreshed])
		finish()
		deliver(dismiss)
		DB.setValue(item,"carried","number",1)
		offer(foe)
		DB.setValue(pc,"combat.block","number",0)
		local updateParries=queue.updateParryList
		queue.updateParryList=function() error("base defense update rescanned weapon modes") end
		handlers[path(pc,"combat").."onChildUpdate"]()
		queue.updateParryList=updateParries
		assert(window.block.visible and not window.block.enabled and window.parry.enabled)
		DB.setValue(pc,"combat.block","number",10)
		local scores=queue.getDefenseRoll
		queue.getDefenseRoll=function() error("equipment update rebuilt unrelated defense buttons") end
		handlers[carried]()
		queue.getDefenseRoll=scores
		feint.label="Feint; @DEF: -1"
		handlers[path(foe,"effects").."onChildUpdate"]()
		assert(window.block.text=="Block 9" and window.weaponparries.rows[mode.path].score.text=="10F")
		feint.label="Feint; @DEF: -2"
		click("parry")
		assert(thrown.sType=="parry" and not thrown.sWeapon)
		finish()
		deliver(dismiss)
		print("PASS direct defense buttons and scrolling weapon parries track equipment, invalid modes, flags and score changes")
	end

	open(other,9,3)
	deliver("gurpsdefenseprompt")
	click("dodge")
	finish()
	deliver(dismiss)
	assert(not next(resolved) and #pending()==0)
	value="all"; changed()
	open(foe,7,4)
	local burst=deliver("gurpsdefenseprompt")
	assert(window.context.text=="Ranged" and window.result.text=="4")
	local uses=spent
	click(mode.path)
	finish({2,3,3})
	local resultBurst=take("hit",2)
	assert(resultBurst.sUse==burst.sId and resultBurst.sDefense=="parry" and resultBurst.tDefense.nTarget==9)
	deliver(dismiss)
	assert(spent==uses+1 and not window and #pending()==0)
	print("PASS prompted rapid-fire weapon parry resolves once with effects and requires attack resolution")
	do
		reveal="off"
		local function gmAttack(secret,target)
			Session.IsHost=true
			local roll=ActionsManagerGURPS4e.build3d6Roll("melee",nil,"Test",13)
			roll.sWeapon,roll.bSecret="Test",secret
			ActionMelee.modRoll(other,target,roll)
			local landed,msg=hiddenThrow(other,target,roll,10)
			queue.outputAttackResult(msg,other,target,landed,10,13)
			assert(msg.secret)
			return msg.type:match("melee:(.+)$")
		end
		gmAttack(false,pc)
		deliver("gurpsdefenseprompt")
		assert(window and window.participants.text:find("Orc attacks Knight"))
		click("dodge")
		finish()
		assert(not take("defended",0).bSecret)
		deliver(dismiss)
		local key=gmAttack(false,nil)
		assert(queue.onChatAttackDrop({sTargetPath=ct.path,draginfo={
			getMetaData=function() return key end,getSecret=function() return true end}}))
		deliver("gurpsdefenseprompt")
		click("dodge")
		finish()
		assert(not take("defended",0).bSecret)
		deliver(dismiss)
		gmAttack(true,pc)
		assert(#packets==0 and not queue.getSheetAttack(pc))
		clear()
		assert(take("cancelled").bSecret)
		reveal="on"
		print("PASS Show GM Rolls Off hides dice but permits player defenses on targeted and dropped attacks while explicit secrets stay private")
	end

	do
		local request=offer(other)
		click()
		callbacks[request.type](request)
		assert(not window and not thrown and #pending()==1, "duplicate offer reopened a deferred defense")
		clear()
		take("cancelled")
		deliver(dismiss)
		callbacks[request.type](request)
		assert(not ContestPromptManager.getPrompt(request.sId), "cancelled defense left a waiting prompt")

		open(other,10)
		local delayed=assert(table.remove(packets,1))
		clear()
		take("cancelled")
		deliver(dismiss)
		callbacks[delayed.type](delayed)
		assert(not window and not ContestPromptManager.getPrompt(delayed.sId), "late offer survived withdrawal")
		print("PASS duplicate and out-of-order offers cannot reopen or queue deferred and cancelled defenses")
	end

	do
		sharing="off"
		open(foe,4,3)
		local limited=deliver("gurpsdefenseprompt")
		assert(not limited.sHits and not limited.sDefendable and window.result.text=="—")
		sharing="on"
		open(foe,4,3)
		local public=deliver("gurpsdefenseprompt")
		page(prompt_next,"Roll 2 of 2")
		assert(window.result.text=="2 / 3" and window.label_result.text=="Defendable")
		click("dodge")
		assert(thrown.sDefenseAttack==public.sId and window and not window.position.visible)
		finish({2,3,3})
		take("criticalhit",1)
		deliver(dismiss)
		assert(window and window.result.text=="—")
		clear()
		take("cancelled")
		deliver(dismiss)
		assert(not window)
		print("PASS answering a later defense preserves the first request and respects hit-count privacy")
	end

	local firstRequest=offer(foe)
	local firstRow=pending()[1]
	local secondRequest=offer(foe)
	assert(window.position.text=="Roll 1 of 2")
	page(prompt_next,"Roll 2 of 2")
	page(prompt_next,"Roll 1 of 2")
	assert(#pending()==2 and not thrown)
	click()
	assert(window and #pending()==2 and not thrown)
	selected={other}
	click("dodge")
	selected={}
	assert(thrown.sDefenseAttack==secondRequest.sId and opponent==foe)
	finish()
	assert(take("hit",1).sUse==secondRequest.sId)
	deliver(dismiss)
	assert(#pending()==1 and pending()[1]==firstRow)
	sheet("block")
	finish()
	assert(take("hit",1).sUse==firstRequest.sId)
	deliver(dismiss)
	assert(not window)
	print("PASS Later retains original attack and a second prompt ignores sheet targets and resolves its own attack key")

	-- A defense queued behind a contest must not replace its controls or answer it.
	ContestPromptManager.handlePrompt({sId="contest1",sUser="Pat",sTarget=pc.path,sTargetCT=ct.path,sRollMode="prompt",sSourceKind="pc",
		sTargetID=ids[ct.path],sScore="12",sOpponent="Goblin",sCheck="Will",sMode="resist"})
	assert(window.title.text=="Resistance")
	local waiting=offer(other)
	local withdrawn=offer(other)
	assert(window.title.text=="Resistance" and window.position.text=="Roll 1 of 3")
	local uses = spent
	page(prompt_next,"Roll 2 of 3")
	assert(window.title.text=="Active Defense" and window.label_parries.visible and window.weaponparries.visible)
	assert(window.weaponparries.rows[mode.path] and window.dodge.visible and not window.roll.visible)
	page(prompt_previous,"Roll 1 of 3")
	assert(not window.weaponparries.visible and not next(window.weaponparries.rows) and not window.label_parries.visible)
	assert(not window.dodge.visible and window.roll.visible and window.check.visible and window.result.text=="12")
	assert(window.height==promptLayout.height and not handlers[path(pc,"combat").."onChildUpdate"])
	assert(spent==uses and not thrown and #pending()==2)
	print("PASS paging from a contest to defense and back releases weapon rows and handlers without spending effects")
	clear(DB.findNode(path(queue.getQueuePath(ct),withdrawn.sId)))
	take("cancelled")
	deliver(dismiss)
	assert(window.position.text=="Roll 1 of 2")
	page(prompt_previous,"Roll 2 of 2")
	local activeWindow=window
	ContestPromptManager.handleDismiss({sId="contest1"})
	assert(window==activeWindow and not window.position.visible and not window.previous.visible)
	assert(window and window.title.text:find("Active Defense"))
	click("block")
	assert(not window and thrown.sDefenseAttack==waiting.sId)
	finish()
	take("defended",0)
	deliver(dismiss)
	print("PASS contest and defense share one dialog queue and withdrawn requests are skipped")

	do
		local injury = InjuryRollPendingManager
		local getOption, onIdentity = OptionsManager.getOption, events.onIdentityActivation
		local perform, preview = ActionsManagerGURPS4e.performAction, ActionsManagerGURPS4e.getRollPreview
		local focused, rolled
		Session.IsHost = false
		injury.onInit()
		injury.onTabletopInit()
		OptionsManager.getOption = function(k)
			assert(k=="INJROLLDEATH" or k=="INJROLLSTUN" or k=="INJROLLKD" or k=="INJROLLCONSC")
			return "prompt"
		end
		WindowManagerGURPS4e.showPendingAction = function(sPath,sActor,sSection)
			assert(Session.IsHost and sActor==ct.path and sSection=="sub_injuryrolls")
			focused=sPath
		end
		DB.setValue(pc,"attributes.health","number",12)
		ActionsManagerGURPS4e.getRollPreview = function(actor,roll)
			assert(actor==pc and roll.nTarget==12)
			return 13
		end
		ActionsManagerGURPS4e.performAction = function(_,actor,roll)
			assert(not Session.IsHost and actor==pc and not rolled and roll.sType=="injuryrollmanual")
			rolled=roll
		end
		local function add(secret,kind)
			Session.IsHost=true
			local row=injury.addPending(pc,ActionInjury.getRoll(pc,kind or "death",0,"",false,secret))
			assert(focused==row.path)
			return row
		end
		local private=add(true)
		assert(#packets==0)
		local list=CombatManager.CT_COMBATANT_PATH..".injuryrolls.*"
		local changed=assert(handlers[list..".*onUpdate"])
		Session.IsHost=false
		DB.setValue(private,"promptid","string","injury-999")
		changed(DB.getChild(private,"promptid"))
		assert(not window,"a private row opened a player prompt")
		DB.deleteNode(private)
		local first=add()
		local link=path(first,"promptid")
		local id=DB.getValue(link,"")
		DB.deleteNode(link)
		local msg=deliver(injury.OOB_MSGTYPE_FOCUS)
		assert(not window)
		local kindPath=path(first,"kind")
		DB.deleteNode(kindPath)
		DB.setValue(link,"string",id)
		changed(DB.findNode(link))
		assert(not window)
		DB.setValue(kindPath,"string","death")
		changed(DB.findNode(kindPath))
		assert(window,"injury prompt lost when the kind arrived after the prompt ID")
		assert(window.title.text=="Injury Roll" and window.participants.text=="Knight")
		assert(window.check.text=="Death Roll" and window.result.text=="HT 13")
		assert(window.roll.text=="Roll 3d6" and window.pass.text=="Let GM roll" and not window.dodge.visible)
		local second=add()
		deliver(injury.OOB_MSGTYPE_FOCUS)
		assert(window.position.text=="Roll 1 of 2")
		handlers[list.."onDelete"](second)
		DB.deleteNode(second)
		assert(window and not window.position.visible)
		prompt_roll.window=window
		prompt_roll.onButtonPress()
		assert(not window and rolled.sPendingNode==first.path)
		injury.handlePendingFocus(msg)
		assert(not window)
		DB.deleteNode(first)
		rolled=nil
		-- The tracker can arrive before the notification or without it.
		local synced=add(false,"knockdown")
		Session.IsHost=false
		local promptField=DB.getChild(synced,"promptid")
		handlers[list..".*onAdd"](promptField)
		assert(window and window.check.text=="Knockdown and Stunning")
		local activeDialog=window
		changed(promptField)
		deliver(injury.OOB_MSGTYPE_FOCUS)
		assert(window==activeDialog and not window.position.visible)
		click()
		changed(promptField)
		assert(not window and not rolled)
		DB.deleteNode(synced)

		local delayed=add(false,"consciousness")
		local ctId=ids[ct.path]
		ids[ct.path]=nil
		deliver(injury.OOB_MSGTYPE_FOCUS)
		changed(DB.getChild(delayed,"promptid"))
		assert(not window)
		ids[ct.path]=ctId
		local ctField=create(path(ct,"gurpscombatantid"))
		handlers[CombatManager.CT_COMBATANT_PATH..".gurpscombatantidonUpdate"](ctField)
		assert(window and window.check.text==defenseStrings.injuryroll_title_consciousness)
		click()
		DB.deleteNode(delayed)

		local restored=add(false,"consciousness")
		table.remove(packets,1)
		Session.IsHost=false
		local identities=User.getActiveIdentities
		User.getActiveIdentities=function() return {} end
		changed(DB.getChild(restored,"promptid"))
		assert(not window)
		User.getActiveIdentities=identities
		events.onIdentityActivation("id-1","Pat",true)
		assert(window and window.check.text==defenseStrings.injuryroll_title_consciousness)
		handlers[list.."onDelete"](restored)
		DB.deleteNode(restored)
		assert(not window and not rolled)
		print("PASS injury dialogs recover incomplete rows, late combatant IDs and reconnects without duplicate offers")

		for _,kind in ipairs({"death","knockdown","consciousness"}) do
			local pending=add(false,kind)
			deliver(injury.OOB_MSGTYPE_FOCUS)
			assert(window.check.text==defenseStrings["injuryroll_title_"..kind] and window.result.text=="HT 13")
			assert(window.roll.text=="Roll 3d6" and window.pass.text=="Let GM roll")
			click()
			assert(not window and not rolled and DB.findNode(pending.path))
			DB.deleteNode(pending)
		end
		local stale=add()
		deliver(injury.OOB_MSGTYPE_FOCUS)
		pc.owner="Jo"
		prompt_roll.window=window
		prompt_roll.onButtonPress()
		assert(not rolled and not window)
		pc.owner="Pat"
		DB.deleteNode(stale)
		DB.setValue(pc,"attributes.intelligence","number",12)
		local physical=add(false,"stun")
		deliver(injury.OOB_MSGTYPE_FOCUS)
		assert(window.check.text=="Recover from Physical Stun" and window.result.text=="HT 13")
		assert(window.pass.text=="Let GM roll")
		local mental=add(false,"mentalstun")
		deliver(injury.OOB_MSGTYPE_FOCUS)
		page(prompt_next,"Roll 2 of 2")
		assert(window.check.text=="Recover from Mental Stun" and window.result.text=="IQ 13")
		click()
		assert(not rolled and DB.findNode(mental.path) and window.check.text=="Recover from Physical Stun")
		prompt_roll.window=window
		prompt_roll.onButtonPress()
		assert(not window and rolled.sPendingNode==physical.path)
		DB.deleteNode(physical)
		DB.deleteNode(mental)
		print("PASS stun recovery dialogs let the player roll or leave the pending check with the GM")
		do
			local option=OptionsManager.getOption
			OptionsManager.getOption=function() return "off" end
			rolled=nil
			for _,kind in ipairs({"death","knockdown","consciousness","stun","mentalstun"}) do
				local held=add(false,kind)
				deliver(injury.OOB_MSGTYPE_FOCUS)
				changed(DB.getChild(held,"promptid"))
				assert(not window and not rolled, "Off prompted the player")
				assert(injury.isHeldForGM(held))
				injury.performPendingRoll(held)
				assert(rolled.sKind==kind and rolled.sPendingNode==held.path)
				rolled=nil
				DB.deleteNode(held)
			end
			OptionsManager.getOption=option
			print("PASS Off never prompts, and each waiting injury check still makes its own roll")

			local system,roll,notice=ChatManager.SystemMessage,ActionsManagerGURPS4e.performAction
			ActorManager.getRecordType=function() return "charsheet" end
			ChatManager.SystemMessage=function(s) assert(not notice) notice=s end
			ActionsManagerGURPS4e.performAction=function(draginfo,actor,check)
				if draginfo then return ActionsManager.performAction(draginfo,actor,check) end
				assert(actor==pc and not rolled)
				rolled=check
			end
			local function drop(row,actor,kind,name)
				rolled,notice=nil,nil
				local drag=newDragData()
				ActionsManagerGURPS4e.performAction(drag,actor,ActionAbility.getRoll(kind,name,12))
				return injury.handleDrop(row,drag)
			end
			for kind,name in pairs({death="HT",knockdown="HT",consciousness="HT",stun="HT",mentalstun="IQ"}) do
				local held=add(false,kind)
				local later=add(false,"knockdown")
				assert(drop(held,pc,"ATTRIBUTE",name) and not notice)
				assert(rolled.sType=="injuryrollmanual" and rolled.sKind==kind and rolled.sPendingNode==held.path)
				assert(drop(held,pc,"ATTRIBUTE","WILL") and not rolled)
				assert(notice=="This roll needs "..name..", not WILL.")
				assert(not drop(held,foe,"ATTRIBUTE",name) and not rolled and not notice, "another combatant's attribute rolled the check")
				assert(not drop(held,pc,"SKILL",name) and not rolled and not notice)
				DB.deleteNode(held)
				DB.deleteNode(later)
			end
			local groin=add(false,"knockdown")
			DB.setValue(groin,"malesonly","number",1)
			DB.setValue(groin,"modifier","number",-5)
			assert(drop(groin,pc,"ATTRIBUTE","HT") and not notice and rolled.sPendingNode==groin.path and rolled.nMod==0)
			rolled=nil
			DB.deleteNode(groin)
			local quiet,control=add(false,"death"),Input.isControlPressed
			local drag=newDragData()
			Input.isControlPressed=function() return true end
			ActionsManagerGURPS4e.performAction(drag,pc,ActionAbility.getRoll("ATTRIBUTE","HT",12))
			Input.isControlPressed=control
			drag.setSecret(true)
			assert(injury.handleDrop(quiet,drag) and rolled.sHidden=="1", "a secret drag made a public injury roll")
			rolled=nil
			DB.deleteNode(quiet)
			local secret=add(true,"death")
			assert(drop(secret,pc,"ATTRIBUTE","HT") and rolled.sHidden=="1")
			DB.deleteNode(secret)
			local attack=newDragData()
			attack.setType("attack")
			assert(not injury.handleDrop(add(false,"death"),attack))
			for _,row in ipairs(injury.getPendingNodes(pc)) do DB.deleteNode(row) end
			rolled=nil
			ChatManager.SystemMessage,ActionsManagerGURPS4e.performAction,ActorManager.getRecordType=system,roll,nil
			print("PASS the GM can drop the right attribute on any waiting injury check, and other drops never roll it")
			do
				local control={rollable_attribute=true,stat={"HT"},getValue=function() return 12 end}
				local roll=ActionsManagerGURPS4e.performAction
				ActionsManagerGURPS4e.performAction=function(_,actor,check)
					if check.sType=="ability" then
						if #ActionsManager.getTargetingGroups(actor,nil,{check})>0 then rolled="ordinary" end
						return
					end
					assert(actor==pc and check.sType=="injuryrollmanual")
					rolled=check
				end
				local function click(stat)
					rolled,control.stat[1]=nil,stat
					local kind=RollableManager.getKind(control)
					kind.roll(nil,control,pc,pc)
					return rolled=="ordinary" and rolled or rolled.sPendingNode
				end
				injury.onTabletopInit()
				local forget=handlers[CombatManager.CT_COMBATANT_PATH..".injuryrolls.*onDelete"]
				local function answered(row) DB.deleteNode(row) forget(row) end
				for _,host in ipairs({false,true}) do
					local stun,mind=add(false,"stun"),add(false,"mentalstun")
					local groin,knock=add(false,"knockdown"),add(false,"knockdown")
					DB.setValue(groin,"malesonly","number",1)
					DB.setValue(groin,"modifier","number",-5)
					local secret,first,second=add(true,"death"),add(false,"death"),add(false,"death")
					Session.IsHost=host
					assert(click("DX")=="ordinary" and click("WILL")=="ordinary")
					assert(click("IQ")==mind.path)
					if host then
						assert(click("HT")==secret.path and rolled.sHidden=="1")
						answered(secret)
					end
					assert(click("HT")==first.path and rolled.sKind=="death")
					local entry=setmetatable({super={setData=noop,onClose=noop}},{__index=_G})
					entry.self=entry
					setfenv(assert(loadstring(gurpsManualEntry)),entry)()
					entry.setData(rolled,pc,{})
					entry.onClose()
					assert(click("HT")==first.path, "closing the manual dice window skipped to a later check")
					local hidden=CombatManager.isCTHidden
					CombatManager.isCTHidden=function() return true end
					assert(host and click("HT")==second.path or not host and click("HT")=="ordinary", "a hidden PC's check reached the player")
					CombatManager.isCTHidden=hidden
					injury.cancelRoll(second.path)
					assert(click("HT")==second.path, "a second quick roll answered the same death check")
					answered(first)
					answered(second)
					assert(click("HT")==groin.path and rolled.nMod==0, "a sheet roll applied or skipped the groin check")
					answered(groin)
					assert(click("HT")==knock.path)
					answered(knock)
					assert(click("HT")==stun.path)
					assert(click("HT")==stun.path, "a check whose dice were abandoned could not be rolled again")
					local contest,tookContest=ActionContest.answerFromSheet
					ActionContest.answerFromSheet=function() tookContest=true return true end
					ActionsManagerGURPS4e.performAction(nil,pc,ActionAbility.getRoll("ATTRIBUTE","HT",12))
					assert(tookContest, "a second quick roll repeated an injury check instead of answering the contest")
					ActionContest.answerFromSheet=contest
					local party=ActionAbility.getRoll("ATTRIBUTE","HT",12)
					party.tGurpsPartyStack={}
					ActionsManagerGURPS4e.performAction(nil,pc,party)
					assert(rolled=="ordinary", "a party roll answered an injury check")
					for _,row in ipairs({stun,mind,secret}) do answered(row) end
					assert(click("HT")=="ordinary")
				end
				Session.IsHost=true
				ActionsManagerGURPS4e.performAction=roll
				rolled=nil
				print("PASS a sheet roll answers the matching waiting check, death first, then knockdown, then the oldest")
			end

			local deliverChat,owner,mode=Comm.deliverChatMessage,ActionInjury.getActiveOwner,ActionInjury.getRollMode
			local chat={}
			Comm.deliverChatMessage=function(msg,user) table.insert(chat,{text=msg.text,user=user}) end
			ActionInjury.getActiveOwner=function() return "Pat" end
			local rows={}
			ActionInjury.getRollMode=function() return ActionInjury.MODE_MANUAL end
			for _,kind in ipairs({"death","knockdown","consciousness","stun","mentalstun"}) do rows[kind]=add(false,kind) end
			ActionInjury.onTurnStart(ct)
			assert(DB.findNode(rows.stun.path) and #chat==0, "a turn cleared a check that was not held")
			ActionInjury.getRollMode=function() return ActionInjury.MODE_HOLD end
			ActionInjury.onTurnStart(foe)
			assert(DB.findNode(rows.stun.path) and DB.findNode(rows.mentalstun.path) and #chat==0, "another combatant's turn cleared a stun check")
			ActionInjury.onTurnStart(ct)
			for kind,row in pairs(rows) do
				assert((DB.findNode(row.path)==nil)==(kind=="stun" or kind=="mentalstun"), "the turn handled a waiting check wrongly: "..kind)
				DB.deleteNode(row)
			end
			assert(#chat==4 and chat[1].user=="Pat" and chat[2].user=="" and chat[1].text==chat[2].text)
			assert(chat[1].text=="[PHYSICAL STUN RECOVERY]\nRemains Physically Stunned! No recovery roll made")
			assert(chat[3].text=="[MENTAL STUN RECOVERY]\nRemains Mentally Stunned! No recovery roll made", chat[3].text)
			chat={}
			ActionInjury.remind(pc,ActionInjury.getRoll(pc,"knockdown",-5))
			assert(#chat==2 and chat[1].user=="Pat" and chat[2].user=="" and chat[1].text==chat[2].text)
			assert(chat[1].text=="[KNOCKDOWN]\nMust roll HT-5 to avoid Knockdown and Stunning", chat[1].text)
			ActionInjury.remind(pc,ActionInjury.getRoll(pc,"death",0,"",false,true))
			assert(#chat==3 and chat[3].user=="", "a private check was announced to the player")
			ActionInjury.getRollMode=function() return ActionInjury.MODE_MANUAL end
			ActionInjury.remind(pc,ActionInjury.getRoll(pc,"death",0))
			assert(#chat==4 and not chat[4].user and chat[4].text=="[DEATH ROLL]\nMust roll HT or die")
			ActionInjury.remind(pc,ActionInjury.getRoll(pc,"knockdown",-5,"Groin",true))
			assert(chat[5].text=="[KNOCKDOWN]\nMust roll HT (-5 if male) to avoid Knockdown and Stunning", chat[5].text)
			Comm.deliverChatMessage,ActionInjury.getActiveOwner,ActionInjury.getRollMode=deliverChat,owner,mode
			do
				local scope,has,down,apply,share=ActionInjury.isCombatantInScope,ActionInjury.hasEffect,ActionInjury.isDown,EffectManagerGURPS4e.removeEffectsByName,ActionsManager.getShowResultToPlayer
				local say,recovered=Comm.deliverChatMessage,0
				local held,combatant=ActionInjury.MODE_HOLD,ActionInjury.isCombatant
				Comm.deliverChatMessage=noop
				ActionInjury.getActiveOwner=function() return "Pat" end
				ActionInjury.getRollMode=function() return held end
				ActionInjury.isCombatantInScope=function() return true end
				ActionInjury.isCombatant=function(actor) return actor==pc end
				ActionInjury.hasEffect=function(_,name) return name=="Physical Stun" end
				ActionInjury.isDown=function() return false end
				EffectManagerGURPS4e.removeEffectsByName=function(_,name) assert(name=="Physical Stun") recovered=recovered+1 end
				ActionsManager.getShowResultToPlayer=function() return true end
				local function waiting() return injury.getPendingNodes(pc,"stun") end
				local function endTurn()
					ActionInjury.onTurnEnd(ct)
					ActionInjury.onActorEndTurn(pc)
				end
				-- Nobody else acts: each check lasts through the PC's own turn.
				endTurn()
				local first=waiting()[1]
				ActionInjury.onTurnStart(ct)
				assert(waiting()[1]==first, "a check created by the turn that just ended was cleared at once")
				endTurn()
				ActionInjury.onTurnStart(ct)
				assert(#waiting()==1 and waiting()[1]~=first, "a check outlived the turn it belonged to")
				-- Changing the option does not keep the old check.
				ActionInjury.onTurnEnd(foe)
				held=ActionInjury.MODE_ROLL
				ActionInjury.onTurnStart(ct)
				assert(#waiting()==0, "changing the option kept a held check")
				held=ActionInjury.MODE_HOLD
				-- Dice already on the table when the check is cleared still count, once.
				local function lapse()
					endTurn()
					local row=waiting()[1]
					ActionInjury.onTurnEnd(foe)
					ActionInjury.onTurnStart(ct)
					assert(#waiting()==0)
					return {type=ActionInjury.OOB_MSGTYPE_RESULT,sUser="Pat",sActor=ct.path,sKind="stun",
						sOutcome="stun_recovered",sTotal="9",sTarget="12",sPrivate="0",sPendingNode=row.path}
				end
				local late=lapse()
				late.sUser="Jo"
				ActionInjury.handleResult(late)
				assert(recovered==0, "another player settled a cleared check")
				late.sUser="Pat"
				ActionInjury.handleResult(late)
				ActionInjury.handleResult(late)
				assert(recovered==1, "a late recovery roll was lost or counted twice: "..recovered)
				-- Advancing the round early ends the turn at once, and may add the next check.
				late=lapse()
				endTurn()
				assert(#waiting()==1)
				ActionInjury.handleResult(late)
				assert(recovered==2 and #waiting()==0, "a late recovery was lost or left another check waiting")
				late=lapse()
				local clock=os.time
				os.time=function() return clock()+60 end
				ActionInjury.handleResult(late)
				os.time=clock
				assert(recovered==2, "a cleared check could still be settled a minute later")
				ActionInjury.isCombatant=combatant
				ActionInjury.isCombatantInScope,ActionInjury.hasEffect,ActionInjury.isDown,EffectManagerGURPS4e.removeEffectsByName,ActionsManager.getShowResultToPlayer=scope,has,down,apply,share
				Comm.deliverChatMessage,ActionInjury.getActiveOwner,ActionInjury.getRollMode=say,owner,mode
				print("PASS a held stun check lasts until the PC's next turn, even with nobody between, and late dice count once")
			end
			while next(packets) do table.remove(packets) end
			print("PASS one chat line tells the GM and the player about a waiting check, and the PC's own turn clears only their stun recovery")
		end
		WindowManagerGURPS4e.showPendingAction=noop
		OptionsManager.getOption,events.onIdentityActivation=getOption,onIdentity
		ActionsManagerGURPS4e.performAction,ActionsManagerGURPS4e.getRollPreview=perform,preview
		print("PASS GM injury focus and player dialog, delayed sync, privacy, removal, Let GM roll, ownership and one manual roll")
	end

	Session.IsHost=true
	open(other,10)
	local msg=packets[1]
	local link=queue.getSheetAttackPath(ct.path,msg.sId)
	DB.deleteNode(link)
	deliver("gurpsdefenseprompt")
	assert(not window and not ContestPromptManager.getPage(msg.sId,0))
	DB.setValue(link,"string",other.path)
	handlers[queue.getSheetAttackPath(CombatManager.CT_COMBATANT_PATH,"*").."onUpdate"](DB.findNode(link))
	assert(window)
	Session.IsHost=true
	queue.performPending(pending()[1],"dodge")
	deliver(dismiss)
	assert(not window)
	Session.IsHost=true
	finish()
	take("defended",0)
	offer(other)
	Session.IsHost=true
	events.onIdentityActivation("id-1","Pat",false)
	deliver(dismiss)
	assert(not window and #pending()==1 and not thrown)
	clear()
	take("cancelled")
	do
		local active,queued=offer(other),offer(foe)
		local close=window.close
		window.close=function()
			assert(not ContestPromptManager.getPrompt(active.sId) and not ContestPromptManager.getPrompt(queued.sId),
				"closing the active prompt before withdrawing its queued siblings")
			close()
		end
		prompts="off"; onOption()
	end
	assert(not window and #pending()==2)
	for i=1,2 do
		clear()
		take("cancelled")
		deliver(dismiss)
	end
	print("PASS prompt waits for public CT link, GM takeover, identity release and disabling prompts retain manual handling")
	prompts="prompt"
	feint.label="Feint; @DEF: disabled dodge"
	offer(foe)
	assert(window.dodge.visible and not window.dodge.enabled and window.block.enabled)
	ids[foe.path]="replaced"
	click("block")
	assert(not thrown and #pending()==1)
	clear()
	take("cancelled")
	deliver(dismiss)
	feint.label="Feint; @DEF: -2"
	offer(other)
	local canParry, systemMessage = queue.canOfferWeaponParry, ChatManager.SystemMessage
	local notice
	queue.canOfferWeaponParry=no
	ChatManager.SystemMessage=function(s) notice=s end
	click(mode.path)
	queue.canOfferWeaponParry,ChatManager.SystemMessage=canParry,systemMessage
	assert(not thrown and not window and #pending()==1 and notice==defenseStrings.defense_prompt_changed)
	clear()
	take("cancelled")
	deliver(dismiss)
	offer(other)
	sheet("block")
	finish()
	take("defended",0)
	deliver(dismiss)
	assert(not window and #pending()==0)
	offer(other)
	Session.IsHost=true
	events.onLogin("Pat",false)
	Session.IsHost=false
	window.close()
	assert(not thrown and #pending()==1)
	clear()
	take("cancelled")
	assert(#packets==0)
	print("PASS withdrawn weapon parry stays pending, sheet defense dismisses prompt and disconnect preserves GM control")
	offer(other)
	Session.IsHost=true
	queue.onCombatantDeleted(other)
	deliver(dismiss)
	assert(not window and not thrown and take("cancelled"))
	assert(not next(resolved) and #packets==0 and #pending()==0)
	print("PASS disabled defenses excluded, changed participant IDs rejected and deleted attackers withdraw dialogs")
	do
		local setting=assert(settings.PROMPTDMG)
		local damage=setting.tCustom.default
		local gmDamage,gmSwitches="off",{}
		assert(defenseStrings.option_label_PROMPTDMG)
		local rolls, applies, queueEntries, switches = {}, {}, {}, {}
		local priorRoll, priorOption, priorOOB=ActionsManager.roll,OptionsManager.isOption,Comm.deliverOOBMessage
		local priorQueue=InjuryManager.queueDamageEntry
		local function receiveDamage(msg)
			assert(Session.IsHost and msg.type=="gurpsdamageresult")
			assert(OOBManager.processOOBMessage(msg))
		end
		OptionsManager.isOption=function(k,v)
			if k=="PROMPTDMG" then return (Session.IsHost and gmDamage or damage)==v end
			return priorOption(k,v)
		end
		OptionsManager.registerCallback=function(k,f)
			if Session.IsHost then gmSwitches[k]=f else switches[k]=f end
		end
		sharing="on"
		ActionsManager.roll=function(source,targets,roll)
			if roll.sType~="damage" then return priorRoll(source,targets,roll) end
			assert(#targets==1)
			table.insert(rolls,{source=source,target=targets[1],roll=roll})
		end
		Comm.deliverOOBMessage=function(msg,user)
			if msg.type=="gurpsdamageresult" then
				assert(not Session.IsHost and user=="")
				local wire={}
				for k,v in pairs(msg) do
					assert(type(v)=="string","non-string damage field "..k)
					wire[k]=v
				end
				table.insert(applies,wire)
			elseif msg.type=="applydmg" then
				assert(user=="")
				table.insert(applies,msg)
			else priorOOB(msg,user) end
		end
		InjuryManager.queueDamageEntry=function(source,target,roll)
			local row=assert(priorQueue(source,target,roll))
			assert(DB.getParent(DB.getParent(row))==ActorManager.getCTNode(target))
			assert(DB.getValue(row,"sourcenode","")==source.path)
			table.insert(queueEntries,{source=source,target=target,roll=roll,row=row})
			return row
		end
		prompts="off"
		Session.IsHost=true
		ActionDamage.onInit()
		DamagePromptManager.onInit()
		DamagePromptManager.onTabletopInit()
		Session.IsHost=false
		DamagePromptManager.onInit()
		DamagePromptManager.onTabletopInit()
		local function answerDamage(bRoll)
			assert(window and window.roll.text=="Roll damage" and window.pass.text=="Skip")
			local button=bRoll and prompt_roll or prompt_pass
			button.window=window
			button.onButtonPress()
		end
		local weapons=create(path(pc,"combat.rangedcombatlist"))
		local gun=create(path(weapons,"id-1"))
		local modes=create(path(gun,"rangedmodelist"))
		local burst=create(path(modes,"id-1"))
		DB.setValue(gun,"name","string","Rifle")
		DB.setValue(burst,"name","string","Burst")
		DB.setValue(burst,"rof","string","5")
		DB.setValue(burst,"rcl","string","1")
		DB.setValue(burst,"damage","string","2d+1 pi")
		DB.setValue(mode,"damage","string","1d+2 imp")
		local function defend(total,kind)
			local entry=assert(DB.getChildList(queue.getQueuePath(other))[1])
			queue.onDefenseResult(other,{sPendingDefense=entry.path,sType=kind or "dodge",nTotal=total,nTarget=11})
		end
		playerAttack(3)
		withDisplayFailure(Comm,"deliverChatMessage",{"attack summary"},function()
			defend(12)
		end)
		take("hit",1)
		assert(#packets==1)
		deliver("gurpsdamageprompt")
		print("PASS a failed attack summary still lets the damage listener send one prompt")
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		assert(not window and #packets==0 and #rolls==0)
		damage="on"; switches.PROMPTDMG()
		value="pc"; changed()
		playerAttack(3,burst)
		assert(#rolls==0 and #packets==0)
		defend(9)
		take("hit",2)
		selected={foe}
		local buildAttack=ActionsManagerGURPS4e.getAttackRoll
		ActionsManagerGURPS4e.getAttackRoll=function() error("damage validation rebuilt the attack roll") end
		local automatic=deliver("gurpsdamageprompt")
		ActionsManagerGURPS4e.getAttackRoll=buildAttack
		selected={}
		callbacks[automatic.type](automatic)
		assert(not window and #rolls==2 and rolls[1].roll~=rolls[2].roll)
		for _,entry in ipairs(rolls) do
			assert(entry.source==pc and entry.target==other and entry.roll.sWeapon=="Rifle")
		end
		rolls={}
		playerAttack(1)
		take("criticalhit",1)
		other.hidden=true
		deliver("gurpsdamageprompt")
		other.hidden=false
		assert(#rolls==0 and not window)
		value="npc"; changed()
		playerAttack(1)
		assert(not next(resolved) and #packets==0 and #rolls==0)
		value="all"; changed()
		print("PASS automatic player damage rolls once per remaining hit without a dialog and respects visibility and attack scope")
		damage="prompt"
		playerAttack(6)
		take("miss",0)
		playerAttack(3)
		assert(not window)
		defend(10)
		take("defended",0)
		playerAttack(3,burst)
		defend(7,"parry")
		take("defended",0)
		playerAttack(3)
		queue.removePending(DB.getChildList(queue.getQueuePath(other))[1])
		take("cancelled")
		assert(not window and #packets==0 and #rolls==0)
		print("PASS damage prompts default off and ignore misses, fully defended bursts and cleared attacks")
		reveal="off"
		for _,secret in ipairs({false,true}) do
			playerAttack(3)
			local entry=assert(DB.getChildList(queue.getQueuePath(other))[1])
			local roll=ActionDefense.getRoll("dodge",11)
			roll.sPendingDefense,roll.bSecret=entry.path,secret
			ActionDefense.modRoll(other,pc,roll)
			local landed=hiddenThrow(other,pc,roll,12)
			queue.onDefenseResult(other,landed)
			assert(take("hit",1).bSecret==secret)
			if not secret then
				deliver("gurpsdamageprompt")
				assert(window and window.title.text=="Roll Damage — 1 hit")
				answerDamage(false)
			end
			assert(#packets==0 and not window and #rolls==0)
		end
		reveal="on"
		print("PASS Show GM Rolls Off allows player damage after an ordinary failed GM defense and respects a secret defense")

		playerAttack(1)
		take("criticalhit",1)
		local single=deliver("gurpsdamageprompt")
		assert(not window.position.visible and window.weapon.text=="Rapier")
		playerAttack(3,burst)
		defend(9,"block")
		take("hit",2)
		local multi=deliver("gurpsdamageprompt")
		assert(window.position.text=="Roll 1 of 2" and window.weapon.text=="Rapier")
		page(prompt_previous,"Roll 2 of 2")
		assert(window and window.title.text=="Roll Damage — 2 hits" and window.result.tooltip:find("per hit") and window.label_result.text=="Per hit")
		assert(window.participants.text=="Knight ► Orc" and window.weapon.text=="Rifle" and window.mode.text=="Burst" and window.context.text=="2" and #rolls==0)
		selected={foe}
		answerDamage(true)
		selected={}
		assert(window and not window.position.visible and window.weapon.text=="Rapier")
		assert(ContestPromptManager.getPrompt(single.sId) and not ContestPromptManager.getPrompt(multi.sId))
		answerDamage(false)
		assert(not window and #rolls==2 and rolls[1].roll~=rolls[2].roll)
		print("PASS player damage pager counts requests, rolls the selected burst and preserves the other weapon")
		for _,entry in ipairs(rolls) do
			assert(entry.source==pc and entry.target==other and entry.roll.sAttackType=="ranged")
			assert(entry.roll.sWeapon=="Rifle" and not entry.roll.bSecret and #entry.roll.aDice==2)
		end
		rolls={}
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		assert(window.title.text=="Roll Damage — 1 hit")
		answerDamage(false)
		assert(not window and #rolls==0)
		print("PASS player prompt rolls separate weapon damage for surviving hits against the original target or skips without rolling")

		online=true
		playerAttack(1)
		take("criticalhit",1)
		assert(not window and #packets==1)
		local offerDamage=deliver("gurpsdamageprompt")
		assert(window and window.participants.text=="Knight ► Orc" and window.weapon.text=="Rapier")
		callbacks[offerDamage.type](offerDamage)
		selected={foe}
		answerDamage(true)
		selected={}
		assert(not window and #rolls==1 and #applies==0 and #queueEntries==0)
		local entry=table.remove(rolls,1)
		assert(entry.source==pc and entry.target==other and entry.roll.sAttackType=="melee")
		entry.roll.aDice={{result=3}}
		ActionsManager.handleResolution(entry.roll,pc,{other})
		assert(#applies==1 and #queueEntries==0)
		local apply=table.remove(applies,1)
		assert(apply.sDamageSource==ct.path and apply.sDamageTarget==other.path and apply.sCharacter==pc.path)
		assert(OOBManager.processOOBMessage(apply))
		assert(#queueEntries==0,"client processed its own damage")
		Session.IsHost=true
		local total=apply.sTotal
		apply.sTotal="invalid"
		receiveDamage(apply)
		apply.sTotal=total
		local divisor = apply.sDivisor
		apply.sDivisor="1e999"
		receiveDamage(apply)
		apply.sDivisor=divisor
		apply.sCharacter=foe.path
		receiveDamage(apply)
		apply.sCharacter=pc.path
		local targetId=apply.sDamageTargetID
		apply.sDamageTargetID=nil
		receiveDamage(apply)
		apply.sDamageTargetID=targetId
		assert(#queueEntries==0,"invalid player message reached the review queue")
		pc.owner="Lee"
		receiveDamage(apply)
		assert(#queueEntries==0)
		pc.owner="Pat"
		ids[other.path]="reused"
		receiveDamage(apply)
		assert(#queueEntries==0)
		ids[other.path]="ct3"
		receiveDamage(apply)
		assert(#queueEntries==1 and queueEntries[1].target==other and queueEntries[1].roll.nTotal==5)
		local row=queueEntries[1].row
		assert(DB.getValue(row,"damage",0)==5 and DB.getValue(row,"damagetype","")=="imp")
		assert(DB.getValue(row,"weapon","")=="Rapier" and DB.getValue(row,"attacktype","")=="melee")
		assert(#DB.getChildList(foe,"damage")==0 and #DB.getChildList(other,"damage")==1)
		receiveDamage(apply)
		assert(#queueEntries==1,"duplicate damage message queued a second injury entry")
		print("PASS player damage prompt uses owned mode, ignores selected targets and queues damage for GM review with identity checks")
		Session.IsHost=false
		callbacks[offerDamage.type](offerDamage)
		assert(not window)
		-- A normal player hit waits for a failed defense, then shares the dialog queue.
		playerAttack(3)
		assert(not window and #packets==0)
		defend(12)
		take("hit",1)
		Session.IsHost=false
		ContestPromptManager.handlePrompt({sId="contest2",sUser="Pat",sTarget=pc.path,sTargetCT=ct.path,sRollMode="prompt",sSourceKind="pc",
			sTargetID=ids[ct.path],sScore="12",sOpponent="Goblin",sCheck="Will",sMode="resist"})
		deliver("gurpsdamageprompt")
		assert(window.title.text=="Resistance")
		page(prompt_next,"Roll 2 of 2")
		assert(window.weapon.text=="Rapier" and window.result.text:find("imp") and not window.check.visible)
		assert(window.roll.text=="Roll damage" and window.pass.text=="Skip" and #rolls==0)
		page(prompt_next,"Roll 1 of 2")
		assert(window.title.text=="Resistance" and window.check.text=="Will" and window.result.text=="12")
		assert(window.pass.text=="Let GM roll" and window.roll.text=="Roll 3d6" and #rolls==0)
		ContestPromptManager.handleDismiss({sId="contest2"})
		assert(window.title.text=="Roll Damage — 1 hit")
		events.onIdentityActivation("id-1","Pat",false)
		assert(not window and #rolls==0)
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		damage="off"; switches.PROMPTDMG()
		assert(not window)
		damage="prompt"
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		assert(window)
		damage="on"; switches.PROMPTDMG()
		assert(not window and #rolls==0)
		damage="prompt"
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		assert(window)
		value="npc"; switches.AUTOATTACKRES()
		assert(not window and #rolls==0)
		value="all"; switches.AUTOATTACKRES()
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		handlers[CombatManager.CT_COMBATANT_PATH.."onDelete"](other)
		assert(not window and #rolls==0)
		print("PASS damage prompts queue behind contests, reject duplicate delivery and close on identity, option and tracker changes")

		local savedSystem=ChatManager.SystemMessage
		local notices=0
		ChatManager.SystemMessage=function(s) assert(s==defenseStrings.damage_prompt_changed); notices=notices+1 end
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		DB.setValue(mode,"damage","string","1d imp")
		answerDamage(true)
		DB.setValue(mode,"damage","string","1d+2 imp")
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		pc.owner="Lee"
		answerDamage(true)
		pc.owner="Pat"
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		other.hidden=true
		answerDamage(true)
		other.hidden=false
		assert(not window and notices==3 and #rolls==0)
		playerAttack(3,burst)
		defend(9)
		take("hit",2)
		deliver("gurpsdamageprompt")
		DB.setValue(burst,"rof","string","1")
		answerDamage(true)
		assert(not window and notices==4 and #rolls==0)
		DB.setValue(burst,"rof","string","5")
		ChatManager.SystemMessage=savedSystem
		print("PASS damage prompts revalidate the formula, owner, visibility and rate of fire before rolling")

		for _,case in ipairs({"secret","hidden","offline"}) do
			other.hidden=case=="hidden"
			online=case~="offline"
			playerAttack(1,nil,case=="secret")
			take("criticalhit",1)
			assert(Session.IsHost and not window and #packets==0)
			other.hidden,online=false,true
		end
		do
			local deliver,summary=Comm.deliverChatMessage
			Comm.deliverChatMessage=function(msg,user) summary={msg=msg,user=user} end
			sharing="off"
			playerAttack(3,burst)
			defend(9)
			take("hit",2)
			assert(summary.msg.secret and summary.user=="")
			Comm.deliverChatMessage=deliver
		end
		deliver("gurpsdamageprompt")
		assert(window.title.text=="Roll Damage — 2 hits")
		answerDamage(true)
		assert(#rolls==2 and rolls[1].target==other and not rolls[1].roll.bSecret)
		rolls,sharing,Session.IsHost={},"on",true
		print("PASS restricting chat results keeps the attack summary with the GM and still offers the player damage")
		create(path(other,"combat.rangedcombatlist"))
		local npcGun=create(path(other,"combat.rangedcombatlist.id-1"))
		create(path(npcGun,"rangedmodelist"))
		local npcMode=create(path(npcGun,"rangedmodelist.id-1"))
		DB.setValue(npcMode,"damage","string","2d pi")
		DB.setValue(npcGun,"name","string","Carbine")
		DB.setValue(npcMode,"name","string","Burst")
		DB.setValue(npcMode,"rof","string","5")
		queue.outputAttackResult({},other,pc,ActionRanged.getRoll(other,npcMode.path),4,13,1)
		take("criticalhit",1)
		assert(not window and #packets==0 and #rolls==0)
		do
			local focused={}
			WindowManagerGURPS4e.showPendingAction=function(sPath,sActor,sSection)
				if sSection=="sub_damagerolls" then
					assert(sActor==other.path and DB.findNode(sPath))
					table.insert(focused,sPath)
				end
			end
			local function hit(secret)
				Session.IsHost=true
				queue.outputAttackResult({secret=secret},other,pc,ActionRanged.getRoll(other,npcMode.path),4,13,1)
				take("criticalhit",1)
			end
			local function answer(button,sPath)
				local node=assert(DB.findNode(sPath))
				button.window={getDatabaseNode=function() return node end}
				button.onButtonPress()
				assert(not DB.findNode(sPath))
			end
			gmDamage="prompt"
			local list=DamagePromptManager.getHostList(other)
			local stale=DB.createChild(list,"previous-session")
			local getChildren=DB.getChildList
			DB.getChildList=function(node,...)
				assert(path(node)~=list.path,"inserting a damage prompt scanned the entire queue")
				return getChildren(node,...)
			end
			local activeOwner,ownerChecks=RequestManager.getActiveOwner,0
			RequestManager.getActiveOwner=function(actor)
				ownerChecks=ownerChecks+1
				return activeOwner(actor)
			end
			hit()
			hit(true)
			assert(ownerChecks==2,"creating a GM damage prompt checked ownership twice")
			DB.getChildList=getChildren
			assert(DamagePromptManager.getHostList(other)==list and not DB.findNode(stale.path))
			assert(#DB.getChildList(list)==2)
			assert(#focused==2 and #packets==0 and not window and #rolls==0)
			assert(DB.getValue(focused[1],"summary",""):find("1 hit") and DB.getValue(focused[1],"details",""):find("Carbine"))
			assert(DB.getValue(focused[1],"weapon","")=="Carbine" and DB.getValue(focused[1],"mode","")=="Burst")
			assert(DB.getValue(focused[1],"hits",0)==1 and DB.getValue(focused[1],"typelabel","")=="Piercing")
			assert(DB.getValue(focused[1],"formula",""):find("2d"))
			answer(tracker_roll,focused[2])
			assert(ownerChecks>=3,"delayed GM damage must recheck control")
			RequestManager.getActiveOwner=activeOwner
			DamagePromptManager.answerHost(focused[2],true)
			assert(#rolls==1 and rolls[1].source==other and rolls[1].target==pc and rolls[1].roll.bSecret)
			answer(tracker_clear,focused[1])
			assert(#rolls==1)
			rolls={}
			hit()
			gmDamage="on"; gmSwitches.PROMPTDMG()
			assert(not DB.findNode(focused[3]) and #rolls==0)
			hit()
			assert(#rolls==1 and rolls[1].target==pc and #focused==3 and not window)
			rolls={}
			sharing="off"
			hit()
			assert(#rolls==1 and not rolls[1].roll.bSecret and not rolls[1].roll.bPrivateResult)
			rolls,sharing={},"on"
			-- A GM-controlled burst uses the remaining hits and original target.
			queue.outputAttackResult({},other,foe,ActionRanged.getRoll(other,npcMode.path),9,13,4)
			local entry=assert(DB.getChildList(queue.getQueuePath(foe))[1])
			queue.onDefenseResult(foe,{sPendingDefense=entry.path,sType="dodge",nTotal=10,nTarget=11})
			take("hit",2)
			assert(#rolls==2 and rolls[1].target==foe and rolls[2].target==foe)
			assert(rolls[1].roll.aDice~=rolls[2].roll.aDice)
			rolls={}
			online=false
			queue.outputAttackResult({},pc,other,ActionMelee.getRoll(pc,mode.path),4,13)
			take("criticalhit",1)
			assert(#rolls==1 and rolls[1].source==pc and rolls[1].target==other and #packets==0)
			online=true
			rolls={}
			-- The player returns while the GM still has the damage row.
			gmDamage="prompt"
			local showPending,showSystem,sPending,sNotice=WindowManagerGURPS4e.showPendingAction,ChatManager.SystemMessage
			WindowManagerGURPS4e.showPendingAction=function(sPath) sPending=sPath end
			ChatManager.SystemMessage=function(s) sNotice=s end
			for _,private in ipairs({false,true}) do
				online=false
				sharing=private and "on" or "off"
				Session.IsHost=true
				queue.outputAttackResult({secret=private},pc,other,ActionMelee.getRoll(pc,mode.path),4,13)
				take("criticalhit",1)
				online=true
				DamagePromptManager.answerHost(sPending,true)
				assert(not DB.findNode(sPending) and #rolls==0 and #packets==(private and 0 or 1))
				assert(sNotice:find("manually",1,true)~=nil==private,sNotice)
				packets={}
			end
			WindowManagerGURPS4e.showPendingAction,ChatManager.SystemMessage=showPending,showSystem
			gmDamage="on"
			playerAttack(1)
			take("criticalhit",1)
			deliver("gurpsdamageprompt")
			assert(window and #rolls==0)
			answerDamage(false)
			gmDamage="prompt"
			hit()
			DamagePromptManager.onCombatantDeleted(ct)
			assert(not DB.findNode(focused[4]) and #rolls==0)
			-- Follow an NPC's GM damage through Core's dice launch, the damage
			-- review row and both injury checks for an actively owned PC.
			local getOption, hp, isCombatant = OptionsManager.getOption, ActorManagerGURPS4e.getHitPoints, ActionInjury.isCombatant
			local down, immune, death, remind = ActionInjury.isDown, ActionInjury.isImmune, ActionInjury.applyDeathByInjury, ActionInjury.remind
			OptionsManager.getOption=function(k)
				if k=="INJROLLKD" or k=="INJROLLDEATH" then return "prompt" end
				if k=="AUTOINJROLL" then return "all" end
				return getOption(k)
			end
			ActorManagerGURPS4e.getHitPoints=function() return 12 end
			ActionInjury.isCombatant=function(actor) return actor==pc end
			ActionInjury.isDown,ActionInjury.isImmune,ActionInjury.applyDeathByInjury,ActionInjury.remind=no,no,no,noop
			ActionInjury.handleUserChoices({user="Pat",INJROLLKD="prompt",INJROLLDEATH="prompt"})
			reveal="off"
			for _,case in ipairs({ "both", "knockdown", "secret", "hidden" }) do
				local secret=case=="secret"
				local knockdownOnly=case=="knockdown"
				gmDamage=knockdownOnly and "on" or "prompt"
				hit(secret)
				if gmDamage=="prompt" then answer(tracker_roll,focused[#focused]) end
				local roll=table.remove(rolls).roll
				local landed=hiddenThrow(other,pc,roll,10)
				other.hidden=case=="hidden"
				ActionDamage.onRoll(other,pc,landed)
				assert(landed.bSecret,"GM damage dice were revealed")
				local row=table.remove(queueEntries).row
				other.hidden=false
				local private=InjuryManager.isDamageEntryPrivate(row,pc)
				assert(private==(secret or case=="hidden"),"wrong damage privacy with Show GM Rolls Off: "..case)
				ActionInjury.onInjury(pc,0,knockdownOnly and 7 or 26,{sDamageType="pi",sHitLocation="Torso"},private)
				local checks=InjuryRollPendingManager.getPendingNodes(pc)
				assert(#checks==(knockdownOnly and 1 or 2) and #packets==(private and 0 or #checks))
				if not private then
					deliver(InjuryRollPendingManager.OOB_MSGTYPE_FOCUS)
					if not knockdownOnly then
						deliver(InjuryRollPendingManager.OOB_MSGTYPE_FOCUS)
						assert(window.check.text=="Death Roll")
						page(prompt_next,"Roll 2 of 2")
					end
					assert(window.check.text=="Knockdown and Stunning: Torso")
					click()
					if not knockdownOnly then click() end
					assert(not window)
				end
				Session.IsHost=true
				for _,node in ipairs(checks) do DB.deleteNode(node) end
				DB.deleteNode(row)
			end
			reveal="on"
			OptionsManager.getOption,ActorManagerGURPS4e.getHitPoints,ActionInjury.isCombatant=getOption,hp,isCombatant
			ActionInjury.isDown,ActionInjury.isImmune,ActionInjury.applyDeathByInjury,ActionInjury.remind=down,immune,death,remind
			print("PASS hidden GM damage dice allow player death and knockdown dialogs while secret damage stays GM-only")
			gmDamage="off"
			WindowManagerGURPS4e.showPendingAction=noop
			print("PASS GM damage tracker rolls and clears independently, protects secret results and respects player control")
		end
		DB.setValue(burst,"damage","string","")
		playerAttack(3,burst)
		defend(9)
		take("hit",2)
		deliver("gurpsdamageprompt")
		assert(not window and #packets==0)
		DB.setValue(burst,"damage","string","2d pi, 1d burn")
		playerAttack(1,burst,true)
		defend(9)
		take("criticalhit",2)
		assert(not window and #packets==0)
		playerAttack(1,burst)
		defend(9)
		take("criticalhit",2)
		deliver("gurpsdamageprompt")
		answerDamage(true)
		assert(#rolls==4 and rolls[1].roll.sDamageType=="pi" and rolls[2].roll.sDamageType=="burn")
		for _,r in ipairs(rolls) do
			assert(not r.roll.bSecret and r.target==other)
			for i in ipairs(r.roll.aDice) do r.roll.aDice[i]={result=3} end
			ActionsManager.handleResolution(r.roll,pc,{other})
		end
		assert(not window and #packets==0)
		rolls={}
		print("PASS private attacks stay off player clients and public player multi-part bursts work")
		Session.IsHost=true
		assert(#applies==4)
		queueEntries={}
		for i=4,1,-1 do
			local part=table.remove(applies,i)
			receiveDamage(part)
			receiveDamage(part)
			assert(#queueEntries==5-i and queueEntries[5-i].roll.nTotal==(i%2==0 and 3 or 6))
		end
		queueEntries={}
		print("PASS identical burst components arriving out of order each queue once despite repeated damage messages")
		do
			-- Use CoreRPG's actual throw and landing handlers. Only the native
			-- dice animation and network delivery are simulated.
			local oldRoll,oldThrow=ActionsManager.roll,Comm.throwDice
			local oldWeapon,oldMode,oldDamage=DB.getValue(weapon,"name",""),DB.getValue(mode,"name",""),DB.getValue(mode,"damage","")
			local throw
			ActionsManager.roll=coreRoll
			Comm.throwDice=function(t) assert(not throw); throw=t end
			DB.setValue(weapon,"name","string","Smallsword")
			DB.setValue(mode,"name","string","Swing")
			DB.setValue(mode,"damage","string","1d+3(2) imp")
			for _,choice in ipairs({"prompt","on","off","gm"}) do
				damage=choice=="gm" and "off" or choice
				if choice=="off" or choice=="gm" then
					Session.IsHost=choice=="gm"
					if Session.IsHost then assert(RequestManager.getActiveOwner(pc)=="Pat") end
					selected={other}
					ActionDamage.performRoll(nil,pc,"Smallsword","Swing","1d+3(2) imp",false,mode.path)
				else
					playerAttack(3)
					defend(12)
					take("hit",1)
					selected={foe}
					deliver("gurpsdamageprompt")
					if choice=="prompt" then answerDamage(true) end
				end
				selected={}
				assert(throw.shortcuts[1].recordname==pc.path and throw.shortcuts[2].recordname==other.path)
				local slot=throw.slots[1]
				local output=ActionsManagerGURPS4e.outputRollMessage
				ActionsManagerGURPS4e.outputRollMessage=function(...)
					assert(#applies==0 and #queueEntries==0,"damage was sent for review before its roll reached chat")
					return output(...)
				end
				assert(ActionsManager.onDiceLanded({
					getDescription=function() return throw.description end,
					setDescription=function(s) throw.description=s end,
					getShortcutList=function() return throw.shortcuts end,
					getMetaDataList=function() return slot.metadata end,
					getSlotType=function() return throw.type end,
					getStringData=function() return throw.description end,
					getNumberData=function() return slot.number end,
					getDiceData=function() return {{type="d6",result=2,value=2}} end,
					getSecret=function() return throw.secret end,
					setSlot=noop,getSlotCount=function() return 1 end,getType=function() return throw.type end,
				}))
				ActionsManagerGURPS4e.outputRollMessage=output
				assert(#DB.getChildList(pc,"gurps_damage_results")==0)
				if not Session.IsHost then
					assert(#applies==1 and #queueEntries==0)
					Session.IsHost=true
					local resolve=ActorManager.resolveActor
					ActorManager.resolveActor=function(v)
						assert(v~=pc.path and v~=pc,"GM resolved the sheet instead of the original CT slot")
						return resolve(v)
					end
					receiveDamage(table.remove(applies,1))
					ActorManager.resolveActor=resolve
				end
				assert(#queueEntries==1 and queueEntries[1].target==other)
				local hit=table.remove(queueEntries).row
				assert(DB.getValue(hit,"damage",0)==5 and DB.getValue(hit,"damagetype","")=="imp")
				assert(DB.getValue(hit,"weapon","")=="Smallsword" and DB.getValue(hit,"mode","")=="Swing")
				assert(DB.getValue(hit,"armordivisor",0)==2 and DB.getValue(other,"injury",0)==0)
				throw=nil
			end
			ActionsManager.roll,Comm.throwDice=oldRoll,oldThrow
			DB.setValue(weapon,"name","string",oldWeapon)
			DB.setValue(mode,"name","string",oldMode)
			DB.setValue(mode,"damage","string",oldDamage)
			damage="prompt"
			print("PASS PC Smallsword (Swing) 1d+3(2) imp reaches the original GM tracker row on Prompt, On and manual rolls")
			print("PASS GM rolls for a connected player's PC queue directly after chat without a network round trip")
		end
		do
			Session.IsHost=false
			for _,case in ipairs({"secret","hidden","restricted","linked"}) do
				other.hidden=case=="hidden"
				sharing=case=="restricted" and "off" or "on"
				ActionDamage.notifyApply(pc,other,{sType="damage",nTotal=5,sDamageType="imp",
					bSecret=case=="secret",sGurpsRecipient=case=="linked" and ids[other.path] or nil})
				assert(#DB.getChildList(pc,"gurps_damage_results")==0 and #applies==1)
				local msg=table.remove(applies)
				if case=="linked" then
					assert(msg.type=="applydmg" and msg.sTargetNode==other.path)
				else
					assert(msg.sDamageTarget==other.path)
					Session.IsHost=true
					receiveDamage(msg)
					local row=table.remove(queueEntries).row
					assert(DB.getValue(row,"privatechat",0)==(case=="restricted" and 0 or 1))
					Session.IsHost=false
				end
			end
			other.hidden,sharing=false,"on"
			print("PASS secret, hidden, restricted and linked damage stays off the shared PC record")
		end
		playerAttack(1)
		take("criticalhit",1)
		deliver("gurpsdamageprompt")
		local priorControl,priorChat,priorIdentity=Input.isControlPressed,Comm.addChatMessage,ChatIdentityManager
		local beforeTower,sendTower,towerMsg=OptionsManager.isOption,Comm.deliverOOBMessage
		OptionsManager.isOption=function(k,v) return k=="TBOX" and v=="on" or beforeTower(k,v) end
		Input.isControlPressed=function() return true end
		ChatIdentityManager={getActorAsset=noop,getDiceTowerAsset=function() return {icon="dicetower"} end}
		Comm.addChatMessage=noop
		Comm.deliverOOBMessage=function(msg,user)
			assert(user=="" and msg.type==DiceTowerManager.OOB_MSGTYPE_DICETOWER)
			towerMsg=msg
		end
		answerDamage(true)
		assert(towerMsg and #rolls==0)
		Input.isControlPressed,Comm.addChatMessage=priorControl,priorChat
		OptionsManager.isOption,Comm.deliverOOBMessage=beforeTower,sendTower
		Session.IsHost=true
		ActionsManager.roll=function(actor,targets,roll)
			assert(actor==pc and targets==nil and roll.bTower and roll.bSecret)
			roll.aDice={{result=4}}
			ActionDamage.onRoll(actor,nil,roll)
		end
		DiceTowerManager.handleDiceTower(towerMsg)
		assert(#applies==0)
		assert(#queueEntries==1 and queueEntries[1].target==other and queueEntries[1].roll.bPrivateResult)
		ChatIdentityManager=priorIdentity
		print("PASS prompted damage through the CoreRPG dice tower keeps the original defender and private review")
		damage="off"
		ActionsManager.roll,OptionsManager.isOption,Comm.deliverOOBMessage=priorRoll,priorOption,priorOOB
		InjuryManager.queueDamageEntry=priorQueue
	end
	online=false
	value="off"; changed()
	OptionsManager.isOption,Comm.deliverOOBMessage,Interface=isOption,send,originalInterface
end

for _,kind in ipairs({"dodge","parry","block","weaponparry"}) do
	attack(foe)
	local before = spent
	assert(sheet(kind,true))
	assert(spent == before and #pending() == 1)
	sheet(kind)
	assert(opponent == foe and thrown.nMod == -2 and spent == before+1 and thrown.sDefenseAttack)
	if kind == "weaponparry" then assert(thrown.sWeapon == "Rapier" and thrown.sParryFlags == "F") end
	finish()
	assert(message:find("(11-2)=(9",1,true) and message:find("Failure!"))
	assert(#pending() == 0 and not queue.getSheetAttack(pc))
end
attack(foe)
Session.IsHost = true
queue.performPending(pending()[1],"dodge")
assert(thrown.nMod == -2 and thrown.sPendingDefense and not thrown.sDefenseAttack)
finish()
assert(message:find("(11-2)=(9)",1,true) and message:find("Failure!"))
assert(#pending() == 0 and not queue.getSheetAttack(pc))
print("PASS targeted Feint on sheet Dodge, Parry, Block, weapon parry and GM helper, safe previews and matching cleanup")

attack(foe)
local first = pending()[1]
attack(foe)
local tower = ActionsManagerGURPS4e.prepareTowerRolls(pc,{ActionDefense.getRoll("dodge",11)})[1]
assert(tower.nMod == -2 and tower.sDefenseAttack == DB.getName(first))
Session.IsHost = true
queue.onDefenseResult(pc,tower)
queue.onDefenseResult(pc,tower)
assert(#pending() == 1 and pending()[1] ~= first)
DB.setValue(target,"noderef","string",other.path)
sheet("dodge")
assert(thrown.nMod == 0)
finish()
assert(#pending() == 0)
DB.setValue(target,"noderef","string",ct.path)
print("PASS tower defense, oldest matching attack, duplicate results and effect restricted to another defender")

attack(foe)
selected = {other}
assert(not sheet("block",true))
sheet("block")
assert(thrown.nMod == 0 and not thrown.sDefenseAttack)
finish()
attack(other)
selected = {}
sheet("parry")
assert(thrown.nMod == 0 and not thrown.sDefenseAttack)
finish()
assert(#pending() == 2)
selected = {foe}
assert(sheet("parry",true))
sheet("parry")
assert(thrown.nMod == -2)
finish()
assert(#pending() == 1 and queue.getSheetAttack(pc) == other)
selected = {}
Session.IsHost = true
queue.removePending(pending()[1])
attack(foe,true)
foe.hidden = true
attack(foe)
foe.hidden = false
assert(#pending() == 2 and not queue.getSheetAttack(pc))
attack(foe)
feint.label = "Feint; @DEF: disabled dodge"
sheet("dodge")
assert(not thrown and queue.getSheetAttack(pc) == foe)
Session.IsHost = true
queue.onCombatantDeleted(foe)
assert(not queue.getSheetAttack(pc) and #pending()==0)
print("PASS explicit defense target, ambiguous attackers, private and hidden attacks, disabled defenses and removal")
