-- Run sheet and helper rolls through CoreRPG targeting and effect queries.
local function noop() end
local function no() return false end
local function identity(v) return v end
Session = {IsHost=false, UserName="Pat"}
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
	assert(OptionsManager.isOption("PROMPTDEF","off") and OptionsManager.isOption("PROMPTDMG","off"))
	OptionsManager.setOption("PROMPTDEF","off")
	assert(pat.OptPROMPTDEF=="prompt")
	CampaignRegistry=nil
	Session.IsHost=false
	print("PASS CoreRPG migrates attack On to All and player damage On to Prompt once per user")
end
local coreRoll = ActionsManager.roll
local outputRollMessage = ActionsManagerGURPS4e.outputRollMessage
local world = newDefenseWorld()
world.realOutput = outputRollMessage
local pc, ct, foe, other = world.pc, world.ct, world.foe, world.other
local weapon, mode, feint, target = world.weapon, world.mode, world.feint, world.target
local path, create, handlers = world.path, world.create, world.handlers
local attack, sheet, finish, pending, reply = world.attack, world.sheet, world.finish, world.pending, world.reply
local open, take, resolved, messages = world.open, world.take, world.resolved, world.messages
local isDefenseRequest, setScope = world.isDefenseRequest, world.setScope
local queue = DefenseQueueManager

do
	-- Real injury rolls for the PC, thrown by the GM or by an online player. Opens each manual entry in turn.
	local function injuryRolls(options, online)
		local entries, throws, wire, notices = {}, {}, {}, {}
		OptionsManager.getOption = function(k) return k == "AUTOINJROLL" and "all" or options[k] or options.INJROLL end
		OptionsManager.isOption = function(k, v) return options[k] == v end
		OptionsManager.registerCallback = noop
		User = {getActiveUsers=function() return {online and "Pat"} end, getActiveIdentities=function() return {"id-1"} end}
		ActorManager.getRecordType = function() return "charsheet" end
		CombatManager.isTrackerCT = function() return true end
		WindowManagerGURPS4e.showPendingAction = noop
		Interface.getString = function(k) return defenseStrings[k] or k end
		Interface.findWindow, DialogManager.openDialog = noop, noop
		ActionInjury.isCombatant = function(actor) return actor == pc end
		ActionsManager.roll = coreRoll
		ActionInjury.onInit()
		InjuryRollPendingManager.onInit()
		InjuryRollQueueManager.onInit()
		ChatManager.SystemMessage = function(s) table.insert(notices, s) end
		Comm = {
			throwDice=function(throw) table.insert(throws, throw) end, deliverChatMessage=noop,
			deliverOOBMessage=function(msg) if msg.type ~= "actionrollcomplete" then table.insert(wire, msg) end end,
		}
		ManualRollManager = {addRoll=function(roll, source, targets)
			local entry
			entry = setmetatable({}, {__index=_G})
			entry.self, entry.close = entry, function() entry.onClose() end
			entry.closeEntry = entry.close
			entry.super = {setData=noop, onClose=noop, processOK=function()
				for i,face in ipairs(entry.faces) do roll.aDice[i] = {type="d6", result=face, value=face} end
				ActionsManager.handleResolution(roll, source, targets)
				entry.closeEntry()
			end}
			setfenv(assert(loadstring(gurpsManualEntry)), entry)()
			entry.setData(roll, source, targets)
			table.insert(entries, entry)
		end}
		DB.setValue(pc, "attributes.health", "number", 12)
		ActionInjury.handleUserChoices({user="Pat", INJROLLDEATH=options.INJROLL, INJROLLKD=options.INJROLL, INJROLLCONSC=options.INJROLL})
		return entries, throws, wire, notices
	end
	local function waiting() return InjuryRollPendingManager.getPendingNodes(pc) end
	-- Hands each message to the other computer, then returns to the one that throws the next roll.
	local function deliver(wire, online)
		while wire[1] do
			local msg = table.remove(wire, 1)
			Session.IsHost = msg.type == ActionInjury.OOB_MSGTYPE_RESULT
			assert(OOBManager.processOOBMessage(msg))
		end
		Session.IsHost = not online
	end

	case("the GM keeps the dice of a secret injury check secret", function()
		local _, throws = injuryRolls({INJROLL="prompt"})
		local drag = newDragData()
		Input.isControlPressed = function() return true end
		ActionsManagerGURPS4e.performAction(drag, pc, ActionAbility.getRoll("ATTRIBUTE", "HT", 12))
		drag.setSecret(true)
		Input.isControlPressed = no
		local quick = ActionAbility.getRoll("ATTRIBUTE", "HT", 12)
		quick.bSecret, quick.sGurpsRange = true, "yard"
		for _,answer in ipairs({
			function(row) assert(InjuryRollPendingManager.handleDrop(row, drag)) end,
			function() assert(InjuryRollPendingManager.answerFromSheet(pc, quick, true)) end,
		}) do
			local row = InjuryRollPendingManager.addPending(pc, ActionInjury.getRoll(pc, "death", 0))
			answer(row)
			local throw = table.remove(throws)
			assert(not throw.slots[1].metadata.sGurpsRange, "an injury check took a range setting")
			assert(#throws == 0 and throw.type == ActionInjury.ACTION_TYPE_MANUAL)
			assert(throw.secret, "the players see the dice of a secret injury check")
			DB.deleteNode(row)
		end
	end)

	case("closing the manual dice window of an automatic injury check leaves it waiting in the tracker", function()
		for _,online in ipairs({false, true}) do
			local entries, _, wire = injuryRolls({INJROLL="on", MANUALROLL="on"}, online)
			local function throw(fn, ...)
				Session.IsHost = true
				fn(...)
				deliver(wire, online)
				return table.remove(entries)
			end
			local function close(entry)
				entry.close()
				deliver(wire, online)
			end
			ActionInjury.request(pc, "death", 0)
			ActionInjury.request(pc, "death", 0)
			close(throw(InjuryRollQueueManager.startQueue, pc))
			assert(#waiting() == 1 and DB.getValue(waiting()[1], "kind", "") == "death", "the death check was lost")
			local second = assert(table.remove(entries), "the next queued check was held back")
			second.faces = {3, 3, 3}
			second.processOK()
			deliver(wire, online)
			assert(#waiting() == 1 and #entries == 0)
			DB.deleteNode(waiting()[1])

			ConsciousnessManager.getActiveEffect = function() return {} end
			ConsciousnessManager.isAtZeroOrBelow = function() return true end
			ConsciousnessManager.getRollModifier = function() return 0 end
			ConsciousnessManager.useEffect = noop
			local resumed, cancelled = 0, 0
			local action = {{sType="ability"}}
			close(throw(ConsciousnessManager.holdIfRequired, pc, action,
				function() resumed = resumed + 1 end, function() cancelled = cancelled + 1 end))
			assert(#waiting() == 1 and resumed == 0 and cancelled == 0, "the held action did not wait for its check")
			Session.IsHost = true
			InjuryRollPendingManager.performPendingRoll(waiting()[1])
			local check = table.remove(entries)
			check.faces = {3, 3, 3}
			check.processOK()
			assert(#waiting() == 0 and resumed == 1 and cancelled == 0, "the check did not release the action")
		end
	end)

	case("mistyped manual dice give no injury result and leave the check waiting", function()
		local luck, spent = create(path(ct, "effects.id-1")), world.spent
		DB.setValue(luck, "isactive", "number", 1)
		DB.setValue(luck, "apply", "string", "roll")
		DB.setValue(luck, "label", "string", "Luck; HT: 1")
		ActorEffectManager.getEffectsData = function(actor)
			return actor == pc and {{node=luck, sLabel="Luck; HT: 1", nActive=1}} or {}
		end
		local chat = {}
		ActionsManagerGURPS4e.outputRollMessage = function(_, msg) table.insert(chat, msg.text) end
		for _,online in ipairs({false, true}) do
			for _,mode in ipairs({"on", "prompt"}) do
				local entries, _, wire, notices = injuryRolls({INJROLL=mode, MANUALROLL="on"}, online)
				local function submit(faces)
					local entry = table.remove(entries)
					entry.faces = faces
					entry.processOK()
					deliver(wire, online)
				end
				Session.IsHost = true
				ActionInjury.request(pc, "death", 0)
				InjuryRollQueueManager.startQueue(pc)
				deliver(wire, online)
				if mode == "prompt" then
					InjuryRollPendingManager.performPendingRoll(waiting()[1])
				end
				submit({0, 0, 0}) -- OK pressed with the dice left empty
				assert(#chat == 0, "the check was announced: " .. tostring(chat[1]))
				assert(#notices == 1 and #waiting() == 1, "the check was lost")
				assert(world.spent == spent and not EffectUseManager.isHeld(luck), "the refused dice used up an effect")
				assert(InjuryRollPendingManager.answerFromSheet(pc, ActionAbility.getRoll("ATTRIBUTE", "HT", 12)))
				submit({4, 4, 5})
				assert(#waiting() == 0 and #notices == 1 and #entries == 0)
				assert(table.remove(chat):find("Survives!", 1, true) and #chat == 0)
				assert(world.spent == spent + 1)
				spent = world.spent
			end
		end
	end)

	case("an open injury prompt follows the score of its check", function()
		local _, _, wire = injuryRolls({INJROLL="prompt"}, true)
		local window, bonus = nil, 0
		ActorManager.getCreatureNode = function(v) return v == ct and pc or v end
		ActionsManagerGURPS4e.getRollPreview = function(_, roll) return roll.nTarget + roll.nMod + bonus end
		DialogManager.openDialog = function(_, data)
			window = setmetatable({bringToFront=noop, setSize=noop}, {__index=_G})
			for _,name in ipairs(promptControls) do
				local control = setmetatable({}, {__index=function() return noop end})
				control.setValue = function(v) control.text = v end
				window[name] = control
			end
			window.self = window
			window.close = function()
				local closed = window
				window = nil
				closed.onClose()
			end
			setfenv(assert(loadstring(contestDialog)), window)()
			window.setData(data)
		end
		Interface.findWindow = function() return window end
		Session.IsHost = true
		ActionInjury.request(pc, "death", 0)
		ActionInjury.request(pc, "knockdown", -5)
		deliver(wire, true)
		local effects, scores = path(ct, "effects") .. "onChildUpdate", path(pc, "attributes") .. "onChildUpdate"
		local function change(key)
			if handlers[key] then handlers[key]() end
		end
		for _,score in ipairs({12, 7}) do
			assert(window.result.text == "HT " .. score)
			bonus = -2
			change(effects)
			assert(window.result.text == "HT " .. score - 2, "the prompt ignored an effect: " .. window.result.text)
			bonus = 0
			change(scores)
			assert(window.result.text == "HT " .. score, "the prompt ignored the attribute: " .. window.result.text)
			window.selectPrompt(1)
		end
		window.close()
		window.close()
		assert(not window and not handlers[effects] and not handlers[scores], "a closed prompt still watches the character")
	end)
end

case("weapon mode buttons show the current level until an effect changes it", function()
	for _,manager in ipairs({ActionMelee, ActionRanged, ActionDamage}) do
		manager.onInit()
	end
	Interface.getString = function(k) return k == "roll_tooltip_aftereffects" and "%s after effects" or k end
	local label
	ActorEffectManager.getEffectsData = function() return label and {{node={path="effect"}, sLabel=label, nActive=1}} or {} end

	for _,actor in ipairs({world.pc, world.foe}) do
		local function addMode(category, weapon, fields)
			local entry = DB.createNode(DB.getPath(actor, "combat." .. category .. "combatlist." .. weapon))
			DB.setValue(entry, "name", "string", weapon)
			local mode = DB.createNode(DB.getPath(entry, category .. "modelist"))
			mode = DB.createNode(DB.getPath(mode, "id-1"))
			for field,value in pairs(fields) do DB.setValue(mode, field, type(value), value) end
			return mode
		end
		local rapier = addMode("melee", "Rapier", {name="Thrust", level=14, parry="0F", damage="2d+1 cut, 1d burn"})
		local bow = addMode("ranged", "Bow", {level=12, damage="1d+2 imp"})
		local function check(effect, kind, mode, expected)
			label = effect
			local button, isButton = RollableManager.getKind({["rollable_button_" .. kind]=true})
			local text = button.preview(nil, mode, actor)
			assert(isButton and text == expected, kind .. ": " .. tostring(text))
		end
		check(nil, "melee", rapier, "Rapier (Thrust): 14")
		check(nil, "ranged", bow, "Bow: 12")
		check(nil, "weaponparry", rapier, "Rapier (Thrust): 10F")
		check(nil, "damage", rapier, "Rapier (Thrust): 2d+1, 1d")
		check(nil, "halfdamage", bow, "Bow: 1d+2")
		check("ATK(ranged): 2", "melee", rapier, "Rapier (Thrust): 14")
		check("ATK: -2", "melee", rapier, "Rapier (Thrust): 12 after effects")
		check("ATK: 1", "ranged", bow, "Bow: 13 after effects")
		check("DEF: -1", "weaponparry", rapier, "Rapier (Thrust): 9F after effects")
		check("DMG: 2", "damage", bow, "Bow: 1d+4 after effects")
		check("DMG: 2", "halfdamage", bow, "Bow: 1d+4 after effects")
		check("ATK: disabled", "melee", rapier, "Rapier (Thrust): roll_tooltip_disabled")
		DB.setValue(rapier, "level", "number", 16)
		check(nil, "melee", rapier, "Rapier (Thrust): 16")
		check(nil, "weaponparry", rapier, "Rapier (Thrust): 11F")
		DB.setValue(rapier, "damage", "string", "")
		check(nil, "damage", rapier, nil)
	end
	label = nil
	assert(world.sheet("dodge", true) == nil)
end)

do
	local outputRollMessage = world.realOutput
	local function landing()
		local chat, throw = {}, nil
		for _,manager in ipairs({ActionAbility, ActionPool, ActionReaction}) do
			manager.onInit()
		end
		ActionsManagerGURPS4e.outputRollMessage = outputRollMessage
		Comm.deliverChatMessage = function(msg, user)
			if msg.dice then table.insert(chat, user == "" and "GM" or "all") end
		end
		ActionsManager.roll = function(source, targets, roll) throw = {source, roll, targets[1]} end
		PoolManager.pay = function() return true end
		ActorEffectManager.getEffectsData = function() return {} end
		Session.IsHost = true
		DB.setValue(other, "combat.dodge", "number", 11)
		DB.setValue(foe, "combat.dodge", "number", 11)
		local function land()
			local source, roll, target = unpack(throw)
			throw = nil
			for i in ipairs(roll.aDice) do roll.aDice[i] = {type="d6", result=3, value=3} end
			ActionsManager.handleResolution(roll, source, {target})
		end
		return chat, land, function() return assert(throw) end
	end
	local function attackOn(defender)
		Session.IsHost = true
		queue.outputAttackResult({}, defender == pc and foe or pc, defender, {sType="melee", sWeapon="Test"}, 10, 13)
		return DB.getChildList(queue.getQueuePath(ActorManager.getCTNode(defender)))
	end
	local function setHelper(value)
		local isOption = OptionsManager.isOption
		OptionsManager.isOption = function(k, v)
			if k == "PROMPTDEF" then return v == value end
			return isOption(k, v)
		end
	end

	case("a combatant hidden while its dice are rolling keeps the result with the GM", function()
		local chat, land = landing()
		setScope("all")
		local rolls = {
			defense = function() queue.performPending(attackOn(other)[1], "dodge") end,
			ability = function() ActionsManagerGURPS4e.performAction(nil, other, ActionAbility.getRoll("ATTRIBUTE", "Will", 12)) end,
			cost = function() ActionsManagerGURPS4e.performAction(nil, other, ActionPool.getRoll("cost", "Spell", "", "1d fp")) end,
			reaction = function() ActionsManager.actionDirect(foe, "reaction", {ActionReaction.getRoll()}, {{other}}) end,
		}
		for name,roll in pairs(rolls) do
			for _,hide in ipairs({false, true}) do
				other.hidden = false
				roll()
				other.hidden = hide
				land()
				assert(#chat == 1 and table.remove(chat) == (hide and "GM" or "all"), name)
			end
		end
	end)

	case("a saved roll thrown while a combatant is hidden stays with the GM after a reveal", function()
		local chat, land = landing()
		setScope("all")
		setHelper("off")
		local public
		ActionsManagerGURPS4e.outputResultSummary = function(_, _, bPublic) public = bPublic end
		-- A hotkey starts here, past the check the sheet makes for a hidden roller.
		local rolls = {
			dodge = function(roll) ActionsManager.actionDirect(other, "dodge", {roll}) end,
			ability = function(roll) ActionsManager.actionDirect(other, "ability", {roll}) end,
			reaction = function(roll) ActionsManager.actionDirect(foe, "reaction", {roll}, {{other}}) end,
		}
		local saved = {dodge = ActionDefense.getRoll("dodge", 11), ability = ActionAbility.getRoll("ATTRIBUTE", "Will", 12), reaction = ActionReaction.getRoll()}
		for _,reveal in ipairs({"on", "off"}) do
			world.reveal = reveal
			for name,roll in pairs(rolls) do
				for _,hide in ipairs({false, true}) do
					other.hidden, public = false, nil
					if name == "dodge" then assert(#attackOn(other) == 1) end
					other.hidden = hide
					roll(UtilityManager.copyDeep(saved[name]))
					other.hidden = false
					land()
					local label = name .. " " .. reveal .. " " .. tostring(hide)
					assert(#chat == 1 and table.remove(chat) == ((hide or reveal == "off") and "GM" or "all"), label)
					if name == "dodge" then
						assert(#DB.getChildList(queue.getQueuePath(other)) == 0 and public == not hide, "attack summary: " .. label)
					end
				end
			end
		end
		world.reveal = nil
	end)

	local function hotkey(roll)
		ActorManager.getRecordType = function() return "charsheet" end
		local drag = newDragData()
		ActionsManagerGURPS4e.performAction(drag, pc, roll)
		return function() assert(ActionsManager.actionHotkey(drag)) end
	end

	case("a weapon's hotkey attacks with the current level and spends ammo, also when v3.19.2 saved it", function()
		local _, land = landing()
		ActionMelee.onInit()
		ActionRanged.onInit()
		local result
		queue.outputAttackResult = function(_, _, _, roll, total, target, hits)
			result = string.format("%s: %d against %d", ActionsManagerGURPS4e.getRollLabel(roll), total, target)
				.. (hits and (", " .. hits .. " hits") or "")
		end
		for kind,hits in pairs({melee="", ranged=", 3 hits"}) do
			local entry = world.create(world.path(pc, "combat." .. kind .. "combatlist.id-9"))
			local mode = world.create(world.path(entry, kind .. "modelist.id-1"))
			world.create(world.path(entry, kind .. "modelist"))
			DB.setValue(entry, "name", "string", "Rifle")
			DB.setValue(entry, "ammo", "number", 10)
			for field,value in pairs({name="Burst", level=14, rof="3", rcl="2"}) do DB.setValue(mode, field, type(value), value) end
			local desc = "[" .. kind:upper() .. "]"
			local old = hotkey({sType=kind, sDesc=desc, aDice={"d6", "d6", "d6"}, nMod=0, sNode=mode.path})
			local new = hotkey((kind == "melee" and ActionMelee or ActionRanged).getRoll(pc, mode.path))
			DB.setValue(mode, "level", "number", 16)
			for uses,press in ipairs({old, new}) do
				press()
				land()
				assert(result == "Rifle (Burst): 9 against 16" .. hits, result)
				assert(DB.getValue(entry, "ammo", 0) == (kind == "ranged" and 10 - 3 * uses or 10), "ammo left: " .. DB.getValue(entry, "ammo", 0))
			end
			DB.deleteNode(mode)
			new()
			land()
			assert(result == "Rifle (Burst): 9 against 14" .. hits, "without its weapon: " .. result)
		end
	end)

	case("a damage hotkey saved by v3.19.2 rolls the same as the damage button", function()
		local _, _, thrown = landing()
		ActionDamage.onInit()
		local function describe()
			local roll = thrown()[2]
			return string.format("%d dice, formula %s, %+d%s, %s", #roll.aDice, roll.aDice.expr or "none", roll.nMod,
				roll.bHalfDamage and " halved" or "", tostring(roll.sDamageType))
		end
		for damage,formula in pairs({["2d+4 cut"]="2d6+4", ["1d-1(2) imp"]="1d6-1", ["(2d+1)x3 cr"]="(2d6+1)*3", ["3 burn"]="3"}) do
			for _,half in ipairs({false, true}) do
				ActionDamage.performRoll(nil, pc, "Broadsword", "Swing", damage, half)
				local expected = describe()
				local expr = half and "(" .. formula .. ")/2" or formula
				for _,dice in ipairs({{expr=expr}, {"d6", "d6", expr=expr}}) do
					hotkey({sType="damage", sDesc=half and "[HALF DAMAGE]" or "[DAMAGE]", aDice=dice, nMod=0, sWeapon="Broadsword", sMode="Swing", sDamage=damage})()
					local got = describe()
					assert(got == expected, expr .. ": " .. got .. ", not " .. expected)
				end
			end
		end
	end)

	case("a disabled roll never announces a hidden combatant to players", function()
		landing()
		setScope("off")
		DisabledRollManager.outputNotice = world.realNotice
		local public, private = 0, 0
		Comm.deliverChatMessage = function(msg, user) assert(not user and msg.text:find("roll_message_disabled", 1, true)) public = public + 1 end
		Comm.addChatMessage = function(msg) assert(msg.secret) private = private + 1 end
		ActorEffectManager.getEffectsData = function(actor)
			return actor == other and {{node={path="effect"}, sLabel="CHECK: disabled", nActive=1}} or {}
		end
		for _,kind in ipairs({"dodge", "ability"}) do
			for _,hidden in ipairs({"nobody", "roller", "target"}) do
				local saved = kind == "dodge" and ActionDefense.getRoll("dodge", 11) or ActionAbility.getRoll("ATTRIBUTE", "Will", 12)
				other.hidden, foe.hidden, public, private = hidden == "roller", hidden == "target", 0, 0
				ActionsManager.actionDirect(other, kind, {saved}, {{foe}})
				assert(public == (hidden == "nobody" and 1 or 0) and private == 1 - public, kind .. " with " .. hidden .. " hidden")
			end
		end
		other.hidden, foe.hidden = false, false
	end)

	case("changing the GM's helper changes which waiting attack a PC's sheet answers", function()
		landing()
		setScope("all")
		local function set(value)
			setHelper(value)
			world.helperChanged()
		end
		for _,first in ipairs({"prompt", "off"}) do
			set(first)
			for _,attacker in ipairs({foe, other}) do
				queue.outputAttackResult({}, attacker, pc, {sType="melee", sWeapon="Test"}, 10, 13)
			end
			for _,setting in ipairs({first, first == "off" and "prompt" or "off", first}) do
				set(setting)
				assert(queue.getSheetAttack(pc) == (setting == "off" and other or nil), first .. " to " .. setting)
			end
			for _,nodePending in ipairs(DB.getChildList(queue.getQueuePath(ActorManager.getCTNode(pc)))) do
				queue.removePending(nodePending)
			end
		end
	end)

	case("a defender hidden after the attack is defended only from the GM's helper", function()
		local chat, land = landing()
		setScope("all")
		for _,defender in ipairs({other, pc}) do
			local node = ActorManager.getCTNode(defender)
			local function waiting() return DB.getChildList(queue.getQueuePath(node)) end
			local function dodge() ActionsManagerGURPS4e.performAction(nil, defender, ActionDefense.getRoll("dodge", 11)) end
			attackOn(defender)
			node.hidden = true
			assert(not queue.getSheetAttack(defender) and not queue.getSheetAttack(defender, defender == pc and foe or pc))
			dodge()
			land()
			assert(#waiting() == 1 and table.remove(chat) == "GM", "the sheet answered for a hidden defender")
			queue.performPending(waiting()[1], "dodge")
			land()
			assert(#waiting() == 0 and table.remove(chat) == "GM", "the helper did not answer for a hidden defender")

			-- A defense already in the air still answers its attack.
			node.hidden = false
			attackOn(defender)
			dodge()
			node.hidden = true
			land()
			assert(#waiting() == 0 and table.remove(chat) == "GM" and #chat == 0)
			node.hidden = false
		end
	end)

	case("the GM's sheet answers for a hidden defender while the helper is off", function()
		local chat, land = landing()
		setScope("all")
		setHelper("off")
		local finish, results = AttackResolutionManager.finish, {}
		AttackResolutionManager.finish = function(sPending, roll, answered)
			table.insert(results, roll and answered and roll.sType or "cancelled")
			return finish(sPending, roll, answered)
		end
		for _,defender in ipairs({other, pc}) do
			local node = ActorManager.getCTNode(defender)
			attackOn(defender)
			node.hidden = true
			Session.IsHost = false
			assert(not queue.getSheetAttack(defender), "a player answered for a hidden defender")
			Session.IsHost = true
			ActionsManagerGURPS4e.performAction(nil, defender, ActionDefense.getRoll("dodge", 11))
			land()
			assert(#DB.getChildList(queue.getQueuePath(node)) == 0 and table.remove(results) == "dodge" and #results == 0)
			assert(table.remove(chat) == "GM" and #chat == 0, "a hidden defender's roll was public")
			node.hidden = false
		end
		AttackResolutionManager.finish = finish
	end)

	case("a hidden attacker leaves the sheet free to answer a visible one", function()
		local _, land, getThrow = landing()
		setScope("all")
		local function waiting() return DB.getChildList(queue.getQueuePath(ActorManager.getCTNode(pc))) end
		for _,setting in ipairs({"prompt", "off"}) do
			setHelper(setting)
			for _,hidden in ipairs({foe, other}) do
				local visible = hidden == foe and other or foe
				foe.hidden, other.hidden = false, false
				for _,attacker in ipairs({foe, other}) do
					queue.outputAttackResult({}, attacker, pc, {sType="melee", sWeapon="Test"}, 10, 13)
				end
				assert(#waiting() == 2)
				hidden.hidden = true
				assert(queue.getSheetAttack(pc) == visible and not queue.getSheetAttack(pc, hidden), "the hidden attacker got in the way")
				ActionsManagerGURPS4e.performAction(nil, pc, ActionDefense.getRoll("dodge", 11))
				assert(unpack(getThrow(), 3) == visible, "the defense did not use the visible attacker")
				land()
				assert(#waiting() == 1 and DB.getValue(waiting()[1], "attacker", "") == hidden.path)
				assert(not queue.getSheetAttack(pc))
				queue.removePending(waiting()[1])
			end
		end
	end)

	case("a Cost or Gain in the air never reaches a combatant that replaced its target or its roller", function()
		local _, land = landing()
		local ids, changed = {}, {}
		AbilitySequenceManager.getCombatantId = function(s) return ids[s] or s end
		ActionInjury.isDead = function() return false end
		PoolManager.pay = function(t) table.insert(changed, t.rActor) return true end
		PoolManager.give = PoolManager.pay
		for _,kind in ipairs({"cost", "gain"}) do
			for _,replaced in ipairs({"", other.path, foe.path}) do
				ids, changed = {}, {}
				ActionsManager.actionDirect(foe, kind, {ActionPool.getRoll(kind, "Heal", "", "1d hp")}, {{other}})
				ids[replaced] = "replacement"
				land()
				assert(#changed == (replaced == "" and 1 or 0) and (changed[1] or other) == other, kind .. " " .. replaced)
			end
		end
	end)

	case("the GM's manual dice resolve a defense from an NPC's sheet", function()
		local chat, land, getThrow = landing()
		setScope("all")
		local function manualEntry()
			local source, roll, target = unpack(getThrow())
			local entry
			entry = setmetatable({super={setData=noop, onClose=noop, processOK=function() land() entry.closeEntry() end}}, {__index=_G})
			entry.self = entry
			setfenv(assert(loadstring(gurpsManualEntry)), entry)()
			entry.closeEntry = function() entry.onClose() end
			entry.setData(roll, source, {target})
			return entry
		end
		for _,defender in ipairs({other, pc}) do
			for _,cleared in ipairs({false, true}) do
				local waiting = attackOn(defender)
				assert(#waiting == 1)
				ActionsManagerGURPS4e.performAction(nil, defender, ActionDefense.getRoll("dodge", 11))
				local entry = manualEntry()
				if cleared then queue.removePending(waiting[1]) end
				entry.processOK()
				assert(#DB.getChildList(queue.getQueuePath(ActorManager.getCTNode(defender))) == 0, "the attack still waits")
				assert(#chat == (cleared and 0 or 1), "manual dice were lost or answered a cleared attack")
				chat[1] = nil
			end
		end
	end)
end

-- The checks from here on follow one long game, where each builds on what came before. They run once, not again for each case.
if loadedForCase then return end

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
do
	local store,hit=EffectOngoingManager.storeHitEffectDice,0
	EffectOngoingManager.storeHitEffectDice=function(node,key,total)
		assert(node=="damage" and key=="test")
		hit=hit+total
	end
	withDisplayFailure(ActionsManagerGURPS4e,"createActionMessage",{"effect dice"},function()
		EffectOngoingManager.onEffectDiceRoll(nil,pc,{nTotal=3,sDamageNode="damage",sEffectKey="test"})
	end)
	EffectOngoingManager.storeHitEffectDice=store
	assert(hit==3)
	print("PASS failed effect messages still store hit dice exactly once")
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
	local settings = {}
	local standard
	OptionsManager.registerStandardOption = function(k) standard = k end
	OptionsManager.registerOptionData = function(t) settings[t.sKey] = t end
	for _,host in ipairs({true,false}) do
		Session.IsHost = host
		settings = {}
		OptionsGURPS4e.onInit()
		local defense = settings.PROMPTDEF
		assert(defense.bLocal and defense.sGroupRes=="option_header_client")
		assert(defense.tCustom.default=="off")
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
	local option = assert(settings.AUTOATTACKRES)
	assert(defenseStrings.option_label_AUTOATTACKRES=="GURPS: Automate Attack Resolution")
	assert(defenseStrings.option_label_AUTOINJROLL=="GURPS: Automate Injury Resolution")
	assert(defenseStrings.option_label_AUTOCONTESTRES=="GURPS: Automate Contest Resolution")
	for _,data in ipairs({option,settings.AUTOCONTESTRES,assert(settings.AUTOINJROLL)}) do
		assert(not data.bLocal and data.sGroupRes=="option_header_combat")
		assert(data.tCustom.values=="all|pc|npc" and data.tCustom.baseval=="off" and data.tCustom.default=="off")
		assert(data.tCustom.labelsres=="option_val_all|option_val_pcs_only|option_val_npcs_only")
	end
	-- The GM sets this for everyone, so players must not get a setting of their own.
	assert(settings.METREYARD.sGroupRes=="option_header_houserule" and not settings.METREYARD.bLocal)
	assert(standard=="SHRR" and not settings.SHRR and not settings.SHOWATTACKRES)
	assert(not settings.AUTORAPIDDEF)
	open(foe,10)
	queue.performPending(pending()[1],"dodge")
	finish()
	open(foe,17)
	assert(not next(resolved) and #pending() == 0)
	setScope("all")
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
		assert(lookups==1 and checks==2,"check privacy before chat and when creating the defense")
		queue.removePending(pending()[1])
		take("cancelled")
		print("PASS defense queue and attack resolution share a defender lookup and recheck privacy after chat")
	end
	assert(open(foe,17) == "gurps_attack_result:melee:-")
	assert(take("miss",0).tAttack.bCriticalFailure)
	assert(open(foe,4) == "gurps_attack_result:melee:-")
	assert(take("criticalhit",1).tAttack.bCriticalSuccess and #pending() == 0)
	open(foe,10)
	local key = DB.getName(pending()[1])
	queue.performPending(pending()[1],"dodge")
	local late = world.thrown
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
		setScope("off")
		local reported = #messages
		undefended(foe,10)
		assert(not next(resolved) and #messages==reported)
		assert(#notices==0, "an undefended attack was reported outside its summary")
		setScope("all")
		ActionInjury.deliverMessage = deliver
	end
	print("PASS No Defense lands every hit, says so in its summary, respects privacy and stays silent with automatic resolution off")

	for _,kind in ipairs({"dodge","block","parry","weaponparry"}) do
		local defense = kind == "weaponparry" and "parry" or kind
		attack(foe)
		local before = world.spent
		sheet(kind)
		local sKey = world.thrown.sDefenseAttack
		assert(world.thrown.nMod == -2)
		finish()
		t = take("hit",1)
		assert(t.sUse == sKey and t.sDefense == defense and world.spent == before+1)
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
	world.thrown.nMod = 2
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
	local held = world.thrown
	world.thrown = nil
	attack(other)
	world.selected = {other}
	sheet("block")
	world.selected = {}
	finish()
	assert(take("defended",0).sAttacker == other.path and #pending()==1)
	world.thrown,world.opponent = held,foe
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
	for _,flag in ipairs({"bSecret","bTower"}) do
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
	print("PASS reverse-order player replies, private entries, tower routing and GM defense in progress")

	do
		local oldOption=OptionsManager.isOption
		OptionsManager.isOption=function(k,v) return k=="MANUALROLL" and v=="on" or oldOption(k,v) end
		open(other,10)
		local row=assert(pending()[1])
		local function manualEntry()
			local roll=assert(world.thrown)
			world.thrown=nil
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
		assert(not world.thrown and #pending()==1)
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
		local delayed=world.thrown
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
	setScope("off")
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
	setScope("all")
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
	setScope("off")
	setScope("all")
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
		submit(Utility.encodeJSON({sType="melee",sModePath=mode.path,sAttacker=ct.path,
			sDefender=other.path,sOriginalSourceID=ct.path,sOriginalTargetID="retired",nTarget=13,tDice={1,1,1}}))
		assert(not next(resolved), "delayed attack hit a replacement defender")
		local data=Utility.encodeJSON({sType="melee",sModePath=mode.path,sAttacker=ct.path,
			sDefender=other.path,sOriginalSourceID=ct.path,sOriginalTargetID=other.path,nTarget=13,tDice={1,1,1}})
		submit(data)
		take("criticalhit",1)
		submit(data)
		assert(not next(resolved),"replayed critical hit resolved twice")
		print("PASS malformed player attacks are ignored and duplicate immediate hits cannot trigger damage twice")

		key=path(pc,"gurps_defense_results.attack-retired")
		local ordinary=Utility.encodeJSON({sType="melee",sModePath=mode.path,sAttacker=ct.path,
			sDefender=other.path,sOriginalSourceID=ct.path,sOriginalTargetID=other.path,nTarget=13,tDice={3,3,3}})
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
		setScope("pc")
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

		setScope("npc")
		playerAttack(1)
		assert(not next(resolved))
		open(other,17)
		assert(take("miss",0).sAttacker==other.path)
		attack(other)
		sheet("dodge")
		finish()
		take("defended",0)

		-- Narrowing the scope retires only the excluded automation contexts.
		setScope("all")
		open(other,10)
		playerAttack(3)
		setScope("pc")
		setScope("all")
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
	do
		local msg = {}
		Session.IsHost = false
		queue.outputAttackResult(msg,pc,nil,{sType="melee",sNode=mode.path,aDice={{result=1},{result=1},{result=1}}},3,13)
		Session.IsHost = true
		handlers["charsheet.*.gurps_defense_results.*onUpdate"](assert(DB.getChildList(pc,"gurps_defense_results")[1]))
		assert(not next(resolved))
		queue.handleAttackDrop({sResult=msg.type:match("melee:(.+)$"),sDefender=other.path})
		assert(take("criticalhit",1).sDefender == other.path)
		print("PASS a player's critical hit rolled without a target resolves when it is dropped on the defender")
	end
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
	setScope("off")
	local reported = #messages
	playerAttack(6)
	assert(not next(resolved) and #DB.getChildList(pc,"gurps_defense_results") == 0)
	print("PASS player attack resolution uses validated weapon and dice, leaving off-mode chat and transport unchanged")

	open(foe,17)
	assert(#messages == reported and not next(resolved))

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
		addEventHandler=function(event,fn)
			local prior=events[event]
			events[event]=prior and function(...) prior(...) fn(...) end or fn
		end,
	}
	local ids = {[ct.path]="ct1",[foe.path]="ct2",[other.path]="ct3"}
	AbilitySequenceManager.getCombatantId = function(s) return ids[s] end
	do
		local output = ActionsManagerGURPS4e.outputRollMessage
		local shown
		ActionsManagerGURPS4e.outputRollMessage = function(_,msg) shown=msg end
		Session.IsHost=true
		local roll={sType="melee",sDesc="[MELEE]",sWeapon="Sword",nTarget=13,nMod=0,nTotal=17,aDice={}}
		ct.hidden=true
		ActionMelee.modRoll(other,pc,roll)
		ct.hidden=false
		ActionMelee.onRoll(other,pc,roll)
		assert(shown and shown.secret, "attack against a hidden target was public")
		shown=nil
		roll.bSecret=nil
		ActionMelee.modRoll(other,pc,roll)
		ct.hidden=true
		ActionMelee.onRoll(other,pc,roll)
		assert(shown and shown.secret, "attack was public after hiding the defender")
		ct.hidden=false
		shown=nil
		roll.nTotal=9
		ids[ct.path]="replacement"
		ActionMelee.onRoll(other,pc,roll)
		assert(not shown and #pending()==0, "replacement received a defense")
		ids[ct.path]="ct1"
		local damage={sType="damage",sDesc="[DAMAGE]",sWeapon="Sword",sMode="Swing",sDamage="1d cut",nTotal=5,nMod=0,aDice={}}
		ActionDamage.modRoll(other,pc,damage)
		ids[other.path]="replacement"
		ActionDamage.onRoll(other,pc,damage)
		assert(not shown, "replacement attacker applied manual damage")
		ids[other.path]="ct3"
		local notify = ActionDamage.notifyApply
		local private
		ActionDamage.notifyApply = function(_, _, r) private = r.bPrivateResult end
		ct.hidden=true
		ActionDamage.onRoll(other,pc,damage)
		assert(shown and shown.secret and private, "damage against a newly hidden target was public")
		ct.hidden=false
		ActionDamage.notifyApply = notify
		ActionsManagerGURPS4e.outputRollMessage=output
		print("PASS hidden attack dice stay private and replacement participants invalidate ordinary attacks and damage")
	end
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
		f.setAnchor=noop
		f.getValue=function() return f.text end
		f.setValue=function(v) f.text=v end
		f.setText,f.setCaption=f.setValue,f.setValue
		f.setIcons,f.setAnchoredWidth=noop,noop
		f.setTooltipText=function(s) f.tooltip=s end
		return f
	end
	local function parryList(w)
		local list=w.weaponparries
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
	end
	Interface = {
		getString=function(k) return defenseStrings[k] or k end,
		addKeyedEventHandler=function(event,class,fn)
			assert(event=="onWindowClosed" and class=="gurps_prompt")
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
			parryList(w)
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
	PromptManager.onInit()
	ContestPromptManager.onInit()
	DefensePromptManager.onInit()
	Session.IsHost=true
	DefensePromptManager.onTabletopInit()
	Session.IsHost=false
	PromptManager.onTabletopInit()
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
			assert(window[choice].visible)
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
	local dismiss=PromptManager.WITHDRAW
	DB.setValue(pc,"combat.block","number",10)
	DB.setValue(pc,"combat.parry","number",12)
	local requests, deliverChat = {}, Comm.deliverChatMessage
	Comm.deliverChatMessage = function(msg,user)
		if isDefenseRequest(msg.text) then
			assert(msg.icon=="action_notice")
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
	setScope("all")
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
		setScope(scope)
		offer(foe)
		announced()
		assert(#pending()==1, "a silent attack lost its tracker entry")
		clear()
		deliver(dismiss)
	end
	setScope("all")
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
	setScope("off")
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
			assert(world.thrown.sDefenseAttack==key, "defense answered the wrong attack")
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
		world.selected={foe}
		answers(first)
		world.selected={}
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
	local before=world.spent
	local request=offer(foe)
	assert(window and window.title.text=="Active Defense" and window.participants.text:find("Orc attacks Knight"))
	assert(window.roll.visible==false and window.pass.text=="Later" and not window.check.visible)
	assert(window.dodge.text=="Dodge 9" and window.block.text=="Block 8" and window.parry.text=="Parry 10")
	assert(not window.position.visible and not window.nextprompt.visible and not window.previous.visible)
	assert(window.weapon.text=="Test" and window.mode.text=="Strike" and window.context.text=="Melee")
	local rapier=assert(window.weaponparries.rows[mode.path])
	assert(rapier.weaponmode.text=="Rapier" and rapier.score.text=="9F")
	assert(world.spent==before and not world.thrown)
	callbacks[request.type](request)
	click(mode.path)
	assert(not window and world.thrown.sWeapon=="Rapier" and world.thrown.sDefenseAttack==request.sId)
	assert(world.opponent==foe and world.spent==before)
	finish()
	assert(world.spent==before+1)
	deliver(dismiss)
	assert(not next(resolved) and #pending()==0)
	do
		offer(foe)
		local first = pending()[1]
		assert(window.undefended.visible)
		prompt_undefended.window = window
		prompt_undefended.onButtonPress()
		assert(not window and not world.thrown and #pending()==1)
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
		assert(not list.visible and not next(list.rows) and window.height==promptLayout.defenseHeight and window.parry.visible)
		DB.setValue(mode,"parry","string","11F")
		DB.setValue(item,"carried","number",2)
		handlers[carried]()
		click(valid.path)
		assert(world.thrown.sWeapon=="Sword" and world.thrown.sMode=="Mode 1" and world.thrown.sDefenseAttack==req.sId)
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
		assert(not window.block.visible and window.parry.visible)
		DB.setValue(pc,"combat.block","number",10)
		local scores=queue.getDefenseRoll
		queue.getDefenseRoll=function() error("equipment update rebuilt unrelated defense buttons") end
		handlers[carried]()
		queue.getDefenseRoll=scores
		feint.label="Feint; @DEF: -1"
		handlers[path(foe,"effects").."onChildUpdate"]()
		assert(window.block.text=="Block 9" and window.weaponparries.rows[mode.path].score.text=="10F")
		-- The GM's tracker row shows the same scores as the player's prompt.
		local row=trackerDefense
		for _,name in ipairs({"type_display","attackername","weapon","mode","hits","label_hits","label_parries","defense_row","dodge","parry","block","weaponparries"}) do
			row[name]=field()
		end
		parryList(row)
		row.self,row.getDatabaseNode=row,function() return pending()[1] end
		local function matchesPlayer()
			Session.IsHost=true
			row.updatePrompt()
			Session.IsHost=false
			for _,name in ipairs({"dodge","parry","block"}) do
				local gm,player=row[name],window[name]
				assert(gm.visible==player.visible and (not gm.visible or gm.text==player.text),
					"the GM and the player saw a different "..name)
			end
			local parries=window.weaponparries.rows
			for key in pairs(row.weaponparries.rows) do assert(parries[key], "the GM was offered another parry") end
			for key,w in pairs(parries) do assert(row.weaponparries.rows[key].score.text==w.score.text) end
		end
		matchesPlayer()
		assert(row.block.text=="Block 9" and row.weaponparries.rows[mode.path].score.text=="10F")
		feint.label="Feint; @DEF(dodge): disabled"
		handlers[path(foe,"effects").."onChildUpdate"]()
		matchesPlayer()
		assert(not row.dodge.visible and row.parry.visible and row.block.visible and row.defense_row.visible)
		feint.label="Feint; @DEF(dodge,parry): disabled"
		handlers[path(foe,"effects").."onChildUpdate"]()
		matchesPlayer()
		assert(row.block.visible and not row.parry.visible and not next(row.weaponparries.rows))
		feint.label="Feint; @DEF: disabled"
		handlers[path(foe,"effects").."onChildUpdate"]()
		matchesPlayer()
		assert(not row.block.visible and not row.defense_row.visible and window.undefended.visible)
		feint.label="Feint; @DEF: -2"
		handlers[path(foe,"effects").."onChildUpdate"]()
		click("parry")
		assert(world.thrown.sType=="parry" and not world.thrown.sWeapon)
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
	setScope("all")
	open(foe,7,4)
	local burst=deliver("gurpsdefenseprompt")
	assert(window.context.text=="Ranged" and window.result.text=="4")
	local uses=world.spent
	click(mode.path)
	finish({2,3,3})
	local resultBurst=take("hit",2)
	assert(resultBurst.sUse==burst.sId and resultBurst.sDefense=="parry" and resultBurst.tDefense.nTarget==9)
	deliver(dismiss)
	assert(world.spent==uses+1 and not window and #pending()==0)
	print("PASS prompted rapid-fire weapon parry resolves once with effects and requires attack resolution")
	do
		world.reveal="off"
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
		world.reveal="on"
		print("PASS Show GM Rolls Off hides dice but permits player defenses on targeted and dropped attacks while explicit secrets stay private")
	end

	do
		local request=offer(other)
		click()
		callbacks[request.type](request)
		assert(not window and not world.thrown and #pending()==1, "duplicate offer reopened a deferred defense")
		clear()
		take("cancelled")
		deliver(dismiss)
		callbacks[request.type](request)
		assert(not PromptManager.getPrompt(request.sId), "cancelled defense left a waiting prompt")

		open(other,10)
		local delayed=assert(table.remove(packets,1))
		clear()
		take("cancelled")
		deliver(dismiss)
		callbacks[delayed.type](delayed)
		assert(not window and not PromptManager.getPrompt(delayed.sId), "late offer survived withdrawal")
		print("PASS duplicate and out-of-order offers cannot reopen or queue deferred and cancelled defenses")
	end

	do
		world.sharing="off"
		open(foe,4,3)
		local limited=deliver("gurpsdefenseprompt")
		assert(not limited.sHits and not limited.sDefendable and window.result.text=="—")
		world.sharing="on"
		open(foe,4,3)
		local public=deliver("gurpsdefenseprompt")
		page(prompt_next,"Roll 2 of 2")
		assert(window.result.text=="2 / 3" and window.label_result.text=="Defendable")
		click("dodge")
		assert(world.thrown.sDefenseAttack==public.sId and window and not window.position.visible)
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
	assert(#pending()==2 and not world.thrown)
	click()
	assert(window and #pending()==2 and not world.thrown)
	world.selected={other}
	click("dodge")
	world.selected={}
	assert(world.thrown.sDefenseAttack==secondRequest.sId and world.opponent==foe)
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
	ContestPromptManager.handlePrompt({sId="contest1",sUser="Pat",sRoller=pc.path,sRollerCT=ct.path,sRollMode="prompt",sSourceKind="pc",
		sRollerID=ids[ct.path],sScore="12",sOpponent="Goblin",sCheck="Will",sMode="resist"})
	assert(window.title.text=="Resistance")
	local waiting=offer(other)
	local withdrawn=offer(other)
	assert(window.title.text=="Resistance" and window.position.text=="Roll 1 of 3")
	local uses = world.spent
	page(prompt_next,"Roll 2 of 3")
	assert(window.title.text=="Active Defense" and window.label_parries.visible and window.weaponparries.visible)
	assert(window.weaponparries.rows[mode.path] and window.dodge.visible and not window.roll.visible)
	page(prompt_previous,"Roll 1 of 3")
	assert(not window.weaponparries.visible and not next(window.weaponparries.rows) and not window.label_parries.visible)
	assert(not window.dodge.visible and window.roll.visible and window.check.visible and window.result.text=="12")
	assert(window.height==promptLayout.height and not handlers[path(pc,"combat").."onChildUpdate"])
	assert(world.spent==uses and not world.thrown and #pending()==2)
	print("PASS paging from a contest to defense and back releases weapon rows and handlers without spending effects")
	clear(DB.findNode(path(queue.getQueuePath(ct),withdrawn.sId)))
	take("cancelled")
	deliver(dismiss)
	assert(window.position.text=="Roll 1 of 2")
	page(prompt_previous,"Roll 2 of 2")
	local activeWindow=window
	PromptManager.handleWithdraw({sId="contest1"})
	assert(window==activeWindow and not window.position.visible and not window.previous.visible)
	assert(window and window.title.text:find("Active Defense"))
	click("block")
	assert(not window and world.thrown.sDefenseAttack==waiting.sId)
	finish()
	take("defended",0)
	deliver(dismiss)
	print("PASS contest and defense share one dialog queue and withdrawn requests are skipped")

	do
		local injury = InjuryRollPendingManager
		local getOption, onIdentity = OptionsManager.getOption, events.onIdentityActivation
		local perform, preview = ActionsManagerGURPS4e.performAction, ActionsManagerGURPS4e.getRollPreview
		local focused, rolled
		local parsePart=EffectManager.parseEffectCompSimple
		EffectManager.parseEffectCompSimple=function(s) return EffectAmountManager.parseEffectCompSimple(s,parsePart) end
		Session.IsHost = false
		injury.onInit()
		injury.onTabletopInit()
		OptionsManager.getOption = function(k)
			assert(k=="INJROLLDEATH" or k=="INJROLLSTUN" or k=="INJROLLKD" or k=="INJROLLCONSC")
			return "prompt"
		end
		Session.IsHost = true
		ActionInjury.handleUserChoices({user="Pat",INJROLLDEATH="prompt",INJROLLSTUN="prompt",INJROLLKD="prompt",INJROLLCONSC="prompt"})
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
		local recoveries={stun="Physical Stun; RECOVER: HT on end",mentalstun="Mental Stun; RECOVER: IQ on end"}
		local function getRollKind(kind) return recoveries[kind] and "recovery" or kind end
		local function add(secret,kind)
			Session.IsHost=true
			local row=injury.addPending(pc,ActionInjury.getRoll(pc,getRollKind(kind or "death"),0,"",false,secret,recoveries[kind]))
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

		do
			local function activate(active)
				Session.IsHost=false
				events.onIdentityActivation("id-1","Pat",active)
			end
			local open=add(false,"consciousness")
			deliver(injury.OOB_MSGTYPE_FOCUS)
			local closed=add(false,"death")
			deliver(injury.OOB_MSGTYPE_FOCUS)
			page(prompt_next,"Roll 2 of 2")
			click()
			assert(window and not window.position.visible)
			activate(false)
			assert(not window)
			activate(true)
			assert(window and window.check.text==defenseStrings.injuryroll_title_consciousness, "taking the PC back lost its open injury prompt")
			assert(not window.position.visible, "a dismissed injury prompt opened again")
			click()
			DB.deleteNode(open)
			DB.deleteNode(closed)
			print("PASS an open injury prompt returns when the player takes the PC back, and a dismissed one does not")

			local prompt,mode=OptionsManager.getOption,"off"
			OptionsManager.getOption=function(k) prompt(k) return mode end
			local choices=ActionInjury.getUserChoices
			ActionInjury.getUserChoices=function() return {} end
			local held=add(false,"consciousness")
			assert(DB.getValue(held,"held",0)==1)
			deliver(injury.OOB_MSGTYPE_FOCUS)
			mode="prompt"
			changed(DB.getChild(held,"promptid"))
			activate(false)
			activate(true)
			assert(not window, "a check held for the GM opened a prompt after the option changed")
			DB.deleteNode(held)
			OptionsManager.getOption,ActionInjury.getUserChoices=prompt,choices
			print("PASS an injury check held while the option was Off never opens a prompt later")
		end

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
				assert(rolled.sKind==getRollKind(kind) and rolled.sRecovery==recoveries[kind] and rolled.sPendingNode==held.path)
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
				assert(rolled.sType=="injuryrollmanual" and rolled.sKind==getRollKind(kind) and rolled.sPendingNode==held.path)
				assert(drop(held,pc,"ATTRIBUTE","WILL") and not rolled)
				assert(notice=="This roll needs "..name..", not WILL.")
				assert(drop(held,pc,"SKILL","Stealth") and not rolled and notice=="This roll needs "..name..", not Stealth.", "a skill was not refused")
				for _,other in ipairs({"ATTRIBUTE","SKILL"}) do
					assert(not drop(held,foe,other,name) and not rolled and not notice, "another combatant's check was taken for the PC's")
				end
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

			local deliverChat,owner,mode=Comm.deliverChatMessage,RequestManager.getActiveOwner,ActionInjury.getRollMode
			local chat={}
			Comm.deliverChatMessage=function(msg,user) assert(msg.icon=="action_notice") table.insert(chat,{text=msg.text,user=user}) end
			RequestManager.getActiveOwner=function() return "Pat" end
			local rows={}
			ActionInjury.getRollMode=function() return ActionInjury.MODE_MANUAL end
			for _,kind in ipairs({"death","knockdown","consciousness","stun","mentalstun"}) do rows[kind]=add(false,kind) end
			local scope,has,remove,dead=ActionInjury.isCombatantInScope,EffectRecoveryManager.hasEffect,EffectRecoveryManager.removeEffects,ActionInjury.isDead
			ActionInjury.isDead=function() return false end
			ActionInjury.isCombatantInScope=function() return true end
			EffectRecoveryManager.hasEffect=function() return true end
			EffectRecoveryManager.requestRolls(pc,{})
			assert(DB.findNode(rows.stun.path) and #chat==0, "a turn cleared a check that was not held")
			ActionInjury.getRollMode=function() return ActionInjury.MODE_HOLD end
			EffectRecoveryManager.requestRolls(foe,{})
			assert(DB.findNode(rows.stun.path) and DB.findNode(rows.mentalstun.path) and #chat==0, "another combatant's turn cleared a stun check")
			EffectRecoveryManager.requestRolls(pc,{})
			for kind,row in pairs(rows) do
				assert((DB.findNode(row.path)==nil)==(recoveries[kind]~=nil), "the turn handled a waiting check wrongly: "..kind)
				DB.deleteNode(row)
			end
			assert(#chat==4 and chat[1].user=="Pat" and chat[2].user=="" and chat[1].text==chat[2].text)
			table.sort(chat,function(a,b) return a.text>b.text end)
			assert(chat[1].text=="[PHYSICAL STUN RECOVERY]\nDoes not recover from Physical Stun! No recovery roll made")
			assert(chat[3].text=="[MENTAL STUN RECOVERY]\nDoes not recover from Mental Stun! No recovery roll made", chat[3].text)
			ActionInjury.isCombatantInScope,EffectRecoveryManager.hasEffect=scope,has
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
			Comm.deliverChatMessage,RequestManager.getActiveOwner,ActionInjury.getRollMode=deliverChat,owner,mode
			do
				local down,share=ActionInjury.isDown,ActionsManager.getShowResultToPlayer
				local say,recovered=Comm.deliverChatMessage,0
				local held,combatant=ActionInjury.MODE_HOLD,ActionInjury.isCombatant
				Comm.deliverChatMessage=noop
				RequestManager.getActiveOwner=function() return "Pat" end
				ActionInjury.getRollMode=function() return held end
				ActionInjury.isCombatantInScope=function() return true end
				ActionInjury.isCombatant=function(actor) return actor==pc end
				EffectRecoveryManager.hasEffect=function(_,name) return name==recoveries.stun end
				ActionInjury.isDown=function() return false end
				ActionsManager.getShowResultToPlayer=function() return true end
				local function waiting() return injury.getPendingNodes(pc,"recovery") end
				EffectRecoveryManager.removeEffects=function(_,name)
					assert(name==recoveries.stun)
					recovered=recovered+1
					for _,row in ipairs(waiting()) do DB.deleteNode(row) end
				end
				local effect=create(path(ct,"effects.id-00001"))
				DB.setValue(effect,"label","string",recoveries.stun)
				local stun={{type="RECOVER",sWhat="HT",sTiming="end",mod=0,node=effect}}
				local function startTurn() EffectRecoveryManager.requestRolls(pc,{}) end
				local function endTurn()
					EffectRecoveryManager.onTurnEnd()
					EffectRecoveryManager.requestRolls(pc,stun)
					EffectRecoveryManager.onInitChange()
				end
				-- Nobody else acts: each check lasts through the PC's own turn.
				endTurn()
				local first=waiting()[1]
				startTurn()
				assert(waiting()[1]==first, "a check created by the turn that just ended was cleared at once")
				endTurn()
				startTurn()
				assert(#waiting()==1 and waiting()[1]~=first, "a check outlived the turn it belonged to")
				-- Changing the option does not keep the old check.
				EffectRecoveryManager.onTurnEnd()
				held=ActionInjury.MODE_ROLL
				startTurn()
				assert(#waiting()==0, "changing the option kept a held check")
				held=ActionInjury.MODE_HOLD
				-- Dice already on the table when the check is cleared still count, once.
				local function lapse()
					endTurn()
					local row=waiting()[1]
					EffectRecoveryManager.onTurnEnd()
					startTurn()
					assert(#waiting()==0)
					return {type=ActionInjury.OOB_MSGTYPE_RESULT,sUser="Pat",sActor=ct.path,sKind="recovery",
						sTotal="9",sTarget="12",sPrivate="0",sPendingNode=row.path,sRecovery=recoveries.stun}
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
				DB.deleteNode(effect)
				ActionInjury.isCombatantInScope,EffectRecoveryManager.hasEffect,ActionInjury.isDown,EffectRecoveryManager.removeEffects,ActionsManager.getShowResultToPlayer=scope,has,down,remove,share
				Comm.deliverChatMessage,RequestManager.getActiveOwner,ActionInjury.getRollMode=say,owner,mode
				print("PASS a held stun check lasts until the PC's next turn, even with nobody between, and late dice count once")
			end
			ActionInjury.isDead=dead
			while next(packets) do table.remove(packets) end
			print("PASS one chat line tells the GM and the player about a waiting check, and the PC's own turn clears only their stun recovery")
		end
		WindowManagerGURPS4e.showPendingAction=noop
		EffectManager.parseEffectCompSimple=parsePart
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
	assert(not window and not PromptManager.getPage(msg.sId,0))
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
	deliver(dismiss)
	offer(other)
	Session.IsHost=false
	events.onIdentityActivation("id-1","Pat",false)
	assert(not window and #pending()==1 and not world.thrown)
	online=false
	clear()
	online=true
	take("cancelled")
	assert(#packets==0)
	do
		local active,queued=offer(other),offer(foe)
		local close=window.close
		window.close=function()
			assert(not PromptManager.getPrompt(active.sId) and not PromptManager.getPrompt(queued.sId),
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
	feint.label="Feint; @DEF(dodge): disabled"
	offer(foe)
	assert(not window.dodge.visible and window.block.visible)
	ids[foe.path]="replaced"
	click("block")
	assert(not world.thrown and #pending()==1)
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
	assert(not world.thrown and not window and #pending()==1 and notice==defenseStrings.defense_prompt_changed)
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
	online=false
	window.close()
	assert(not world.thrown and #pending()==1)
	clear()
	online=true
	take("cancelled")
	assert(#packets==0)
	print("PASS withdrawn weapon parry stays pending, sheet defense dismisses prompt and disconnect preserves GM control")
	offer(other)
	Session.IsHost=true
	queue.onCombatantDeleted(other)
	deliver(dismiss)
	assert(not window and not world.thrown and take("cancelled"))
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
		world.sharing="on"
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
		setScope("pc")
		playerAttack(3,burst)
		assert(#rolls==0 and #packets==0)
		defend(9)
		take("hit",2)
		world.selected={foe}
		local buildAttack=ActionsManagerGURPS4e.getAttackRoll
		ActionsManagerGURPS4e.getAttackRoll=function() error("damage validation rebuilt the attack roll") end
		local automatic=deliver("gurpsdamageprompt")
		ActionsManagerGURPS4e.getAttackRoll=buildAttack
		world.selected={}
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
		setScope("npc")
		playerAttack(1)
		assert(not next(resolved) and #packets==0 and #rolls==0)
		setScope("all")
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
		world.reveal="off"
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
		world.reveal="on"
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
		world.selected={foe}
		answerDamage(true)
		world.selected={}
		assert(window and not window.position.visible and window.weapon.text=="Rapier")
		assert(PromptManager.getPrompt(single.sId) and not PromptManager.getPrompt(multi.sId))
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
		world.selected={foe}
		answerDamage(true)
		world.selected={}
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
		-- The GM can defend an NPC from its own sheet, whether or not the tracker shows the attack.
		do
			local isOption, option = OptionsManager.isOption
			OptionsManager.isOption=function(k,v)
				if k=="PROMPTDEF" and Session.IsHost then return v==option end
				return isOption(k,v)
			end
			local function waiting() return DB.getChildList(queue.getQueuePath(other)) end
			local function sheetDefense(target,total,kind)
				Session.IsHost=true
				local roll=ActionDefense.getRoll(kind or "dodge",11)
				local groups=ActionDefense.getTargeting(other,{target and {target} or {}},{roll})
				ActionDefense.modRoll(other,groups[1] and groups[1][1],roll)
				roll.nTotal=total
				queue.onDefenseResult(other,roll)
				return roll
			end
			local function expectPrompt()
				deliver("gurpsdamageprompt")
				assert(window)
				answerDamage(false)
			end
			for _,setting in ipairs({"off","prompt"}) do
				option=setting
				playerAttack(3)
				assert(#waiting()==1 and #DB.getChildList(other,"gurps_defense_attackers")==0, "players were told about an NPC's attack")
				sheetDefense(nil,12)
				take("hit",1)
				assert(#waiting()==0)
				expectPrompt()
				playerAttack(3,burst)
				sheetDefense(pc,9,"parry")
				take("hit",2)
				expectPrompt()
				playerAttack(3)
				sheetDefense(pc,10)
				take("defended",0)
				-- Defending against someone else leaves the attack alone.
				playerAttack(3)
				assert(not sheetDefense(foe,12).sDefenseAttack and #waiting()==1 and not next(resolved))
				queue.removePending(waiting()[1])
				take("cancelled")
				-- A player who rolls from an NPC sheet answers nothing.
				playerAttack(3)
				Session.IsHost=false
				assert(not queue.getSheetAttack(other) and not queue.getSheetAttack(other,pc))
				Session.IsHost=true
				queue.removePending(waiting()[1])
				take("cancelled")
			end
			option="off"
			playerAttack(3,nil,true)
			assert(#waiting()==0, "a secret attack waited where nobody can answer it")
			playerAttack(3)
			playerAttack(3,burst)
			local first, last = waiting()[1].path, waiting()[2].path
			if first>last then first, last = last, first end
			assert(sheetDefense(nil,10).sDefenseAttack==DB.getName({path=last}), "the latest attack goes first")
			take("hit",3)
			expectPrompt()
			assert(waiting()[1].path==first)
			Session.IsHost=true
			queue.closeHiddenAttacks()
			take("cancelled")
			assert(#waiting()==0)
			world.scope="pc"
			playerAttack(3)
			assert(#waiting()==1)
			sheetDefense(nil,12)
			take("hit",1)
			expectPrompt()
			for _,scope in ipairs({"npc","off"}) do
				setScope(scope)
				playerAttack(3)
				assert(#waiting()==0 and not next(resolved), "an attack outside the automation waits for nobody")
			end
			setScope("all")
			while next(packets) do table.remove(packets) end
			OptionsManager.isOption=isOption
			Session.IsHost=false
			print("PASS the GM resolves an attack on an NPC by rolling its defense from the sheet, with the tracker prompt on or off")
		end
		-- A normal player hit waits for a failed defense, then shares the dialog queue.
		playerAttack(3)
		assert(not window and #packets==0)
		defend(12)
		take("hit",1)
		Session.IsHost=false
		ContestPromptManager.handlePrompt({sId="contest2",sUser="Pat",sRoller=pc.path,sRollerCT=ct.path,sRollMode="prompt",sSourceKind="pc",
			sRollerID=ids[ct.path],sScore="12",sOpponent="Goblin",sCheck="Will",sMode="resist"})
		deliver("gurpsdamageprompt")
		assert(window.title.text=="Resistance")
		page(prompt_next,"Roll 2 of 2")
		assert(window.weapon.text=="Rapier" and window.result.text:find("imp") and not window.check.visible)
		assert(window.roll.text=="Roll damage" and window.pass.text=="Skip" and #rolls==0)
		page(prompt_next,"Roll 1 of 2")
		assert(window.title.text=="Resistance" and window.check.text=="Will" and window.result.text=="12")
		assert(window.pass.text=="Let GM roll" and window.roll.text=="Roll 3d6" and #rolls==0)
		PromptManager.handleWithdraw({sId="contest2"})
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
		world.scope="npc"; switches.AUTOATTACKRES()
		assert(not window and #rolls==0)
		world.scope="all"; switches.AUTOATTACKRES()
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
			world.sharing="off"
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
		rolls,world.sharing,Session.IsHost={},"on",true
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
			world.sharing="off"
			hit()
			assert(#rolls==1 and not rolls[1].roll.bSecret and not rolls[1].roll.bPrivateResult)
			rolls,world.sharing={},"on"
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
				world.sharing=private and "on" or "off"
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
			world.reveal="off"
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
			world.reveal="on"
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
					world.selected={other}
					ActionDamage.performRoll(nil,pc,"Smallsword","Swing","1d+3(2) imp",false,mode.path)
				else
					playerAttack(3)
					defend(12)
					take("hit",1)
					world.selected={foe}
					deliver("gurpsdamageprompt")
					if choice=="prompt" then answerDamage(true) end
				end
				world.selected={}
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
				world.sharing=case=="restricted" and "off" or "on"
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
			other.hidden,world.sharing=false,"on"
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
	setScope("off")
	OptionsManager.isOption,Comm.deliverOOBMessage,Interface=isOption,send,originalInterface
end

Interface.getString = function(k) return defenseStrings[k] or k end
for _,kind in ipairs({"dodge","parry","block","weaponparry"}) do
	attack(foe)
	local before = world.spent
	assert(sheet(kind,true))
	assert(world.spent == before and #pending() == 1)
	sheet(kind)
	assert(world.opponent == foe and world.thrown.nMod == -2 and world.spent == before and world.thrown.sDefenseAttack)
	if kind == "weaponparry" then assert(world.thrown.sWeapon == "Rapier" and world.thrown.sParryFlags == "F") end
	finish()
	assert(world.spent == before+1)
	assert(world.message:find("(11-2)=(9",1,true) and world.message:find("Failure!"))
	assert(#pending() == 0 and not queue.getSheetAttack(pc))
end
attack(foe)
Session.IsHost = true
queue.performPending(pending()[1],"dodge")
assert(world.thrown.nMod == -2 and world.thrown.sPendingDefense and not world.thrown.sDefenseAttack)
finish()
assert(world.message:find("(11-2)=(9)",1,true) and world.message:find("Failure!"))
assert(#pending() == 0 and not queue.getSheetAttack(pc))
print("PASS targeted Feint on sheet Dodge, Parry, Block, weapon parry and GM helper, safe previews and matching cleanup")

attack(foe)
local first = pending()[1]
attack(foe)
local tower = ActionsManagerGURPS4e.prepareTowerRolls(pc,{ActionDefense.getRoll("dodge",11)})[1]
assert(tower.nMod == -2 and tower.sDefenseAttack == DB.getName(first))
do
	local send, ack, spent = Comm.deliverOOBMessage, nil, world.spent
	Comm.deliverOOBMessage = function(msg,user)
		assert(user=="Pat" and msg.type=="gurpstoweruses")
		ack=msg
	end
	tower.bTower = true
	Session.IsHost = true
	ActionsManagerGURPS4e.commitRollUses(tower)
	assert(ack and world.spent==spent)
	Session.IsHost = false
	OOBManager.processOOBMessage(ack)
	OOBManager.processOOBMessage(ack)
	assert(world.spent==spent+1, "tower effects must settle on the roller exactly once")
	Comm.deliverOOBMessage = send
end
Session.IsHost = true
queue.onDefenseResult(pc,tower)
queue.onDefenseResult(pc,tower)
assert(#pending() == 1 and pending()[1] ~= first)
DB.setValue(target,"noderef","string",other.path)
sheet("dodge")
assert(world.thrown.nMod == 0)
finish()
assert(#pending() == 0)
DB.setValue(target,"noderef","string",ct.path)
print("PASS tower defense, oldest matching attack, duplicate results and effect restricted to another defender")

attack(foe)
world.selected = {other}
assert(not sheet("block",true))
sheet("block")
assert(world.thrown.nMod == 0 and not world.thrown.sDefenseAttack)
finish()
attack(other)
world.selected = {}
sheet("parry")
assert(world.thrown.nMod == 0 and not world.thrown.sDefenseAttack)
finish()
assert(#pending() == 2)
world.selected = {foe}
assert(sheet("parry",true))
sheet("parry")
assert(world.thrown.nMod == -2)
finish()
assert(#pending() == 1 and queue.getSheetAttack(pc) == other)
world.selected = {}
Session.IsHost = true
queue.removePending(pending()[1])
attack(foe,true)
foe.hidden = true
attack(foe)
foe.hidden = false
assert(#pending() == 2 and not queue.getSheetAttack(pc))
attack(foe)
feint.label = "Feint; @DEF(dodge): disabled"
sheet("dodge")
assert(not world.thrown and queue.getSheetAttack(pc) == foe)
Session.IsHost = true
queue.onCombatantDeleted(foe)
assert(not queue.getSheetAttack(pc) and #pending()==0)
print("PASS explicit defense target, ambiguous attackers, private and hidden attacks, disabled defenses and removal")
