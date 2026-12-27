-- Shared state for the defense suites: a PC, two foes and automatic attack resolution.
function newDefenseWorld()
	local world = {selected={}, spent=0, scope="off", reveal="on", sharing="on"}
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
	OptionsManager = {isOption=no, registerCallback=function(k,f) assert(k == "PROMPTDEF"); world.helperChanged = f end}
	CombatDropManager = {setDragTypeDropCallback=noop}
	WindowManagerGURPS4e.showPendingAction = noop
	ActionInjury.isCombatant = no
	DiceRollManager.getActorDiceSkin = noop
	world.realNotice, DisabledRollManager.outputNotice = DisabledRollManager.outputNotice, noop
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

	local pc, ct = create("charsheet.id-1"), create("combattracker.list.id-1")
	local foe, other = create("combattracker.list.id-2"), create("combattracker.list.id-3")
	AbilitySequenceManager.getCombatantId = function(s) return s == "" and "-" or s end
	pc.owner = "Pat"
	User = {getActiveUsers=function() return {} end}
	DB.setValue(pc,"combat.dodge","number",11)
	ActorManager = {
		getOwner=DB.getOwner,
		resolveActor=function(v)
			if type(v) == "string" then v = records[v] end
			return v == ct and pc or v
		end,
		isPC=function(v) return v == pc or v == ct end, isOwner=function(v) return v == pc end,
		isRecordType=function(v,k) return k=="npc" and (v==foe or v==other) end,
		getCreatureNode=identity, getDisplayName=path, isEqual=rawequal,
		getCreatureNodeName=function(v) return v and v.path or "" end,
		getCTNode=function(v) return v == pc and ct or v end,
		getCTNodeName=function(v) return v and path(ActorManager.getCTNode(v)) or "" end,
	}
	CombatManager.isCTHidden = function(v)
		if type(v) == "string" then v = DB.findNode(v) end
		return v and v.hidden or false
	end
	CombatManager.getCombatantNodes = function() return {ct, foe, other} end
	TargetingManager = {getFullTargets=function() return world.selected end}
	local feint = create(path(foe,"effects","id-1"))
	feint.label = "Feint; @DEF: -2"
	DB.setValue(feint,"label","string",feint.label)
	DB.setValue(feint,"isactive","number",1)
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
	EffectManager.applyEffectExpiration = function() world.spent = world.spent + 1 end
	ChatManager.createBaseMessage = function() return {} end
	ActionsManagerGURPS4e.outputRollMessage = function(_,msg) world.message = msg.text end
	ActionsManager.roll = function(source, targets, roll)
		assert(source == pc and not world.thrown and #targets <= 1)
		world.thrown, world.opponent = roll, targets[1]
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
		world.thrown.aDice = {{result=dice[1]},{value=dice[2],result=dice[2]},{result=dice[3]}}
		ActionsManager.handleResolution(world.thrown,pc,{world.opponent})
		world.thrown = nil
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
	local function reply(sKey, data)
		Session.IsHost = true
		local node = create(path(pc,"gurps_defense_answers",sKey))
		node.value = type(data) == "string" and data or Utility.encodeJSON(data)
		handlers["charsheet.*.gurps_defense_answers.*onAdd"](node)
		assert(not DB.findNode(node.path))
	end

	local messages, resolved, changed = {}, {}
	AttackResultChat.onInit()
	Session.IsHost = true
	AttackResultChat.onInit()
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
	OptionsManager.getOption=function(k)
		if k=="AUTOATTACKRES" then return world.scope end
		if k=="PROMPTCONTEST" then return "prompt" end
		if k=="AUTOCONTESTRES" then return "all" end
		assert(k=="SHRR")
		return world.sharing
	end
	OptionsManager.isOption = function(k,v)
		assert(k ~= "AUTORAPIDDEF", "legacy rapid-fire preferences must be ignored")
		return (k=="REVL" and v==world.reveal) or (Session.IsHost and k=="PROMPTDEF" and v=="prompt")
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
		assert(not world.thrown and not roll.tAttack and not roll.tContext)
		return msg.type
	end
	local function take(outcome, remaining)
		local t = table.remove(resolved,1)
		assert(t and t.sOutcome == outcome and t.nRemainingHits == remaining, outcome)
		assert(not next(resolved) and not world.thrown)
		return t
	end
	local function setScope(scope)
		world.scope = scope
		changed()
	end

	world.pc, world.ct, world.foe, world.other = pc, ct, foe, other
	world.weapon, world.mode, world.feint, world.target = weapon, mode, feint, target
	world.path, world.create, world.handlers = path, create, handlers
	world.attack, world.sheet, world.finish, world.pending, world.reply = attack, sheet, finish, pending, reply
	world.open, world.take, world.resolved, world.messages = open, take, resolved, messages
	world.isDefenseRequest, world.setScope = isDefenseRequest, setScope
	return world
end
