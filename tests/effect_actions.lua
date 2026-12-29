-- COST, GAIN and TAKEDMG with the real effect index, queries, expiry and pool code on a small tracker.
Session = { IsHost = true, UserName = "Pat" }
User = {getActiveUsers=function() return {"Pat", "Lee"} end, addEventHandler=function() end}
local function identity(x) return x end
local records, sent, thrown, chat, hits, posted = {}, {}, {}, {}, {}, {}

local function record(path, fields, parent)
	local node = fields or {}
	node.path, node.parent = path, parent
	records[path] = node
	return node
end
local hero = record("hero", {pc=true, effects={}, hitpoints=12, injury=0, fatiguepoints=10, fatigue=0})
local foe = record("foe", {effects={}, hitpoints=12, injury=0, fatiguepoints=10, fatigue=0})
local other = record("other", {effects={}, hitpoints=12, injury=0, fatiguepoints=10, fatigue=0})
local stone = record("hero.stone", {name="Power Stone", resource_level=5, min_level=0, max_level=10}, hero)
local focus = record("hero.focus", {name="Focus", resource_level=2, min_level=1, max_level=0}, hero)
local everyone = record("combattracker.effects", {effects={}})
hero["traits.resourcelist"] = {stone, focus, record("hero.a", {name="Ki"}, hero), record("hero.b", {name="ki"}, hero)}

DB = {
	getValue = function(n, k, d) if n and n[k] ~= nil then return n[k] end return d end,
	setValue = function(n, k, _, v)
		n[k] = v
		if k == "label" or k == "isactive" then EffectIndexManager.clearEffectData(n) end
	end,
	getPath = function(n) return type(n) == "table" and n.path or n or "" end, getName = function() return "" end,
	getParent = function(n) return n and n.parent end, getChild = function(n) return n and n.parent ~= everyone and n.parent or nil end,
	getChildList = function(n, k)
		if n == "combattracker.effects" then return {unpack(everyone.effects)} end
		return n and n[k] or {}
	end, getChildCount = function(n, k) return #(n and n[k] or {}) end,
	findNode = function(s) return records[s] end, addHandler = function() end,
	deleteNode = function(n)
		records[n.path] = nil
		for i,v in ipairs(n.parent.effects) do
			if v == n then table.remove(n.parent.effects, i) end
		end
	end,
}
AbilitySequenceManager.getCombatantId = identity
ActorManager = {resolveActor=function(a) return records[a] or a end, getOwner=function(a) return a.pc and "Pat" end, getCreatureNode=identity, getCTNode=identity, isPC=function(a) return a.pc == true end,
	isEqual=function(a, b) return a ~= nil and a == b end, getCTNodeName=function(a) return a and a.path or "" end,
	getCreatureNodeName=function(a) return a and a.path or "" end, resolveDisplayName=function(a) return a.path end,
	getDisplayName=function(a) return a.path end, isRecordType=function(_, kind) return kind == "npc" end, isFaction=function() return false end}
ActorCommonManager = {getBonus=function() return 0 end, getEffectsBonus=function() return 0 end}
EffectRecoveryManager.requestRolls = function() end
local fatigueOption = false
OptionsManager = {isOption=function(key) return fatigueOption and key == InjuryManager.OPTION_FATIGUE_INJURY end, registerOptionData=function() end, registerCallback=function() end}
Interface = {getString=function(s) return ({effect_action_message_nopool="nopool %s: %s", effect_action_message_resource="resource %s: %s %d %d",
	effect_action_message_unpaid="unpaid %s: %s"})[s] or s end}
CombatManager.isCTHidden = function(a) return a.hidden == true end
CombatManager.getCTFromNode = function(path) return ({hero=hero, foe=foe, other=other})[path] end
CombatManagerGURPS4e.getAttackSizeModifier = function() return 0 end
GameManager.getRecordFieldValue = function(v, k, d) return v[k] or d end
GameManager.setRecordFieldValue = function(v, k, _, n) v[k] = n end
ActorEffectManager.getCombatantEffectNodes = function(a) return {unpack(a.effects)} end
ActorEffectManager.getEffectsData = function(a)
	local data = {}
	for _,list in ipairs({everyone.effects, a.effects}) do
		for _,n in ipairs(list) do
			if n.isactive ~= 0 then
				table.insert(data, {node=n, sLabel=n.label, nActive=n.isactive})
			end
		end
	end
	return data
end
ActionsManagerGURPS4e.isInjuryResultPrivate = function(_, _, private) return private == true end
ActionsManagerGURPS4e.outputInjuryResult = function() end
ActionsManagerGURPS4e.outputRollMessage = function() end
ActionsManagerGURPS4e.createActionMessage = function() return {} end
GameManager.addEventFunction("onInjuryPostApply", function(_, _, data) table.insert(posted, data) end)
DiceRollManager.addRollEffectDice = function() end
ActionsManager.actionDirect = function(_, kind, rolls, target)
	assert(kind == "effectdice")
	table.insert(thrown, {rolls[1], target})
end
ActionsManager.applyModifiers = function() end
ActionsManager.roll = function(_, targets, roll) table.insert(hits, {roll, targets[1]}) end
local notices, lines = {}, {}
Comm = {
	deliverOOBMessage=function(msg, user)
		if msg.type == EffectNoticeManager.OOB_MSGTYPE_NOTICE then
			table.insert(notices, {msg=msg, user=user})
		else
			table.insert(sent, msg)
		end
	end,
	addChatMessage=function(msg) table.insert(lines, (msg.secret and "private " or "") .. msg.text) end,
}
local copyDeep = UtilityManager.copyDeep
UtilityManager.copyDeep = function(v) return type(v) == "table" and v.path and v or copyDeep(v) end
EffectVarManager.type = function(n) return type(n) == "table" and "databasenode" or type(n) end
EffectManager.type = EffectVarManager.type
EffectManager.isDelayedUpdate = function() return false end
EffectManager.message = function(text, _, private) table.insert(chat, (private and "private " or "") .. text) end
EffectQueryManager.onInit()
EffectVarManager.onInit()
local g = EffectManagerGURPS4e
g.onInit()
EffectNoticeManager.onInit()
EffectUseManager.onInit()
ActionAbility.onInit()

local count = 0
local function put(actor, label, fields)
	count = count + 1
	local node = record(actor.path .. ".effects.id-" .. count, fields, actor)
	node.label, node.isactive = label, node.isactive or 1
	table.insert(actor.effects, node)
	return node
end
local function saved(label)
	local effect = {sName=label}
	EffectManager.onEffectEval(hero, effect)
	return effect.sName
end
local function add(actor, label, fields)
	local node = put(actor, label, fields)
	GameManager.callFunction("onEffectPostAdd", actor, node, {sName=label})
	return node
end
local function land(...)
	local dice = thrown
	thrown = {}
	for i,total in ipairs({...}) do
		dice[i][1].nTotal = total
		EffectOngoingManager.onEffectDiceRoll(nil, dice[i][2], dice[i][1])
	end
end
local function pools(actor)
	return string.format("HP %d FP %d", actor.hitpoints - actor.injury, actor.fatiguepoints - actor.fatigue)
end
local function reset()
	for _,actor in ipairs({hero, foe, other, everyone}) do
		actor.effects, actor.injury, actor.fatigue, actor.hidden = {}, 0, 0, nil
	end
	stone.resource_level, focus.resource_level, fatigueOption, Session.IsHost = 5, 2, false, true
	sent, thrown, chat, hits, posted = {}, {}, {}, {}, {}
end
local function check(expected, stoneLevel, focusLevel)
	assert(pools(hero) == expected, pools(hero) .. ", expected " .. expected)
	assert(stone.resource_level == (stoneLevel or 5) and focus.resource_level == (focusLevel or 2), stone.resource_level .. " " .. focus.resource_level)
end

--
-- Added, expired and each turn
--

for _,case in ipairs({
	{"Shield; COST: 2 fp", "HP 12 FP 8"}, {"Shield; cost(self): 2 fp; COST: 1 hp on ADD", "HP 11 FP 10"}, {"COST: 2 fp on start", "HP 12 FP 10"},
	{'Shield; COST: 5 "power stone"', "HP 12 FP 10", 0}, {'COST: 7 "Power Stone" then fp', "HP 12 FP 8", 0}, {"COST: 15 fp then hp", "HP 7 FP 0"},
	{"COST: 15 fp", "HP 12 FP -5"}, {'COST: 6 "Power Stone"', "HP 12 FP 10"}, {'COST: 1 "Focus"', "HP 12 FP 10", 5, 1}, {'COST: 2 "Focus"', "HP 12 FP 10"},
	{'COST: 2 fp; COST: 6 "Power Stone"', "HP 12 FP 10"}, {'GAIN: 20 "Power Stone"', "HP 12 FP 10", 10}, {'GAIN: 20 "Focus"', "HP 12 FP 10", 5, 22},
	{'GAIN: 5 "Power Stone"; COST: 5 "Power Stone"', "HP 12 FP 10"}, {'COST: 1 "Ki"', "HP 12 FP 10"}, {'COST: 1 "Mana" then fp', "HP 12 FP 9"}, {'GAIN: 1 "Mana"', "HP 12 FP 10"},
	{"COST: 0 fp", "HP 12 FP 10"}, {"COST: 2 fp IF Prone", "HP 12 FP 10"}, {"COST: 2 fp IF !Prone", "HP 12 FP 8"}, {"IF: Prone; COST: 2 fp", "HP 12 FP 10"}, {"COST: [IQ/2] fp", "HP 12 FP 10"},
	{"COST: 2 fp IFT Prone", "HP 12 FP 10"}, {"COST: 2 fp IFT !Prone", "HP 12 FP 8"},
	{"COST: 2 fp on end", "HP 12 FP 10"}, {"DEF: +2; AFTER; COST: 2 fp", "HP 12 FP 10"}, {"COST: 1.5 fp", "HP 12 FP 9"}, {"COST: 0.5 fp", "HP 12 FP 10"},
}) do
	reset()
	add(hero, case[1])
	check(case[2], case[3], case[4])
end
reset()
hero.injury, hero.fatigue = 5, 8
add(hero, 'GAIN: 3 hp; GAIN: 9 fp then "Power Stone"')
check("HP 10 FP 10", 6)
add(hero, "GAIN: 5 hp")
check("HP 12 FP 10", 6)
hero.injury = 5
add(hero, "GAIN: 1.5 hp; GAIN: 0.5 hp")
check("HP 8 FP 10", 6)
reset()
hero.injury = 72
add(hero, "GAIN: 1 hp; GAIN: 1 fp")
check("HP -60 FP 10")
add(hero, "Unkillable 1; IMMUNE(death)")
add(hero, "GAIN: 1 hp")
check("HP -59 FP 10")
print("PASS an effect gives the dead nothing, unless they are immune to death (B419)")
print("PASS costs and gains on adding use pools in order, stop at their limits and pay all or nothing")

for _,case in ipairs({
	{"COST: 3 cp", 1, "HP 12 FP 10"}, {"COST: 4 CP", 0, "HP 12 FP 10"}, {"COST: 5 cp", 4, "HP 12 FP 10"}, {"COST: 5 cp then fp", 0, "HP 12 FP 9"},
	{"COST: 12 fp then cp", 2, "HP 12 FP 0"}, {"GAIN: 3 cp", 7, "HP 12 FP 10"}, {"GAIN: 3 cp then hp", 7, "HP 12 FP 10"},
}) do
	reset()
	hero.controlpoints = 4
	add(hero, case[1])
	assert(hero.controlpoints == case[2] and pools(hero) == case[3], case[1])
	assert(#chat == (case[1] == "COST: 5 cp" and 1 or 0), chat[1])
end
reset()
local getCTNode = ActorManager.getCTNode
ActorManager.getCTNode = function() end
PoolManager.pay({rActor=hero, sName="Sheet", tParts={{sText="COST: 1 cp then fp", nTotal=1, tPools={{sPool="CP"}, {sPool="FP"}}}}})
assert(chat[1] == "nopool Sheet: CP" and pools(hero) == "HP 12 FP 9")
ActorManager.getCTNode = getCTNode
hero.controlpoints = nil
print("PASS control points go up with a gain and down with a cost, never below zero, and only in the tracker")

reset()
add(hero, 'COST: 6 "Power Stone"; GAIN: 5 hp; ATK: +2')
add(hero, 'Private; COST: 1 "Ki"', {isgmonly=1})
assert(chat[1] == 'unpaid COST: 6 "Power Stone": COST: 6 "Power Stone"', chat[1])
assert(chat[2] == "private nopool Private: Ki" and chat[3] == 'private unpaid Private: COST: 1 "Ki"')
reset()
add(foe, "COST: 1 fp; COST: 1 hp; COST: 1 fp")
assert(pools(foe) == "HP 11 FP 8" and #posted == 2)
for _,data in ipairs(posted) do
	assert(data.sPool ~= "HP" or (data.bPayment and not data.tHit), "an HP cost must not cause Shock or knockdown")
end
reset()
fatigueOption = true
add(hero, "COST: 12 fp")
check("HP 10 FP -2")
print("PASS unpaid costs, missing pools and the fatigue option, with the effect's own privacy")

reset()
local dice = add(hero, 'COST: 1d fp; COST: 2d "Power Stone"; GAIN: 1d hp')
hero.injury = 6
assert(#thrown == 2 and hero.fatigue == 0)
DB.deleteNode(dice)
land(3, 5)
assert(#thrown == 1 and hero.fatigue == 3 and stone.resource_level == 0 and hero.injury == 6)
land(4)
check("HP 10 FP 7", 0)
reset()
add(hero, 'COST: 1d fp; COST: 2d "Power Stone"; GAIN: 1 hp')
land(3, 6)
assert(#thrown == 0)
check("HP 12 FP 10")
add(hero, "COST: 1d+0.5 fp")
land(3.5)
check("HP 12 FP 7")
print("PASS nothing is taken until every cost die has landed, even after the effect is gone")

reset()
add(hero, 'COST: 1d fp; COST: 2d "Power Stone"')
table.insert(thrown, 2, thrown[1])
land(2, 2, 9)
check("HP 12 FP 10")
print("PASS a duplicate cost die cannot finish an unaffordable payment")

do
	reset()
	local hit = record("hero.damage.id-1", {damagetype="cr"})
	local clock, create = os.time, DB.createChild
	DB.createChild = function(node, key)
		if key then
			node[key] = node[key] or {}
			return node[key]
		end
		local child = {}
		table.insert(node, child)
		return child
	end
	local parts = {{original="@DMG: 1d", dice={"d6"}, kComp=1, node=hero}}
	EffectOngoingManager.requestHitEffectDice(hit, hero, parts)
	os.time = function() return clock()+61 end
	EffectOngoingManager.requestHitEffectDice(hit, hero, parts)
	os.time = clock
	assert(#thrown == 2)
	land(1, 6)
	assert(EffectOngoingManager.getHitEffectDiceTotal(hit, parts) == 6)
	DB.createChild = create
	print("PASS a retired damage effect die cannot replace the retry")
end

do
	local hide = ActionsManagerGURPS4e.hideInjuryDetails
	ActionsManagerGURPS4e.hideInjuryDetails = function() return true end
	for i,case in ipairs({{"con", false}, {"con inc", true}, {"tox rad inc", true}, {"fat", true}, {"cut", true}}) do
		reset()
		local hit = record("hero.damage.id-" .. (10 + i), {damagetype=case[1]})
		EffectOngoingManager.requestHitEffectDice(hit, hero, {{original="@INJ: 1d", dice={"d6"}, kComp=1, node=hero}})
		assert(#thrown == 1 and (thrown[1][1].bPrivateResult and true or false) == case[2], case[1])
	end
	ActionsManagerGURPS4e.hideInjuryDetails = hide
	print("PASS injury effect dice stay private when any part of the hit can cost a foe HP or FP")
end

reset()
add(hero, "Fire; TAKEDMG: 1d-1 burn on start; TAKEDMG: 6d cr ex on expire; COST: 1 fp on start; COST: 3 fp on expire", {targets={{noderef="foe"}}})
assert(#hits == 0)
EffectOngoingManager.applyTurnEffects(hero, "start")
assert(#hits == 1 and hits[1][2] == hero and hits[1][1].sDamageType == "burn" and hits[1][1].sWeapon == "Fire")
check("HP 12 FP 9")
hero.effects[1].isactive = 2
EffectOngoingManager.applyTurnEffects(hero, "start")
assert(#hits == 1 and hero.effects[1].isactive == 1)
DB.setValue(hero.effects[1], "isactive", "number", 0)
EffectOngoingManager.applyTurnEffects(hero, "start")
EffectManager.expireEffectByNode(hero, hero.effects[1])
check("HP 12 FP 9")
assert(#hits == 1 and #hero.effects == 0, "a switched-off effect does nothing")
add(hero, "Fire; TAKEDMG: 1d-1 burn on start; TAKEDMG: 6d cr ex on expire; COST: 3 fp on expire")
EffectManager.expireEffectByNode(hero, hero.effects[1])
check("HP 12 FP 6")
assert(#hits == 2 and hits[2][1].sDamageType == "cr ex")
reset()
add(hero, "Fire; COST: 3 fp on expire")
EffectManager.removeEffectByNode(hero, hero.effects[1])
check("HP 12 FP 10")
print("PASS turn starts and expiry act once, and skipped, switched-off and deleted effects do not")

reset()
local haste = add(hero, "Haste; COST: 1 fp; COST: 2 fp on expire; AFTER; Tired; COST: 4 fp; COST: 1 hp on expire")
check("HP 12 FP 9")
EffectManager.expireEffectByNode(hero, haste)
check("HP 12 FP 3")
assert(haste.label == "Tired; COST: 4 fp; COST: 1 hp on expire")
EffectManager.expireEffectByNode(hero, haste)
check("HP 11 FP 3")
print("PASS AFTER ends the parts before it and adds the parts after it")

reset()
add(hero, "Odd; ATK(mele): +2; DEF: +1; COST: 1 fp on turn; a note")
add(foe, "Hidden; DR(torso: 3", {isgmonly=1})
add(hero, "Fine; ATK(melee): +2; FPCOST: 1")
assert(#chat == 2 and select(2, chat[1]:gsub("\n", "")) == 1 and chat[2]:match("^private "), table.concat(chat, "|"))
print("PASS adding an effect reports its mistakes once, with the effect's own privacy")

case("a condition that nothing can check is reported, and a part that ends with it never applies", function()
	local function bonus(label)
		reset()
		add(hero, "Weird; " .. label)
		return EffectQueryManagerGURPS4e.getEffectModifier(hero, "DEF", {"dodge"}, foe)
	end
	for _,condition in ipairs({
		"IF Phisical Stun", "IF !Phisical Stun", "IF Prone OR !Slepy", "IF !Prone AND Cover (Paper)", "IFT Undead", "IFT !Custm(Undead)", "IFT !Name", "IF !HP", "IF -HP",
	}) do
		assert(bonus("DEF: -4 " .. condition) == 0, condition .. " applied")
		assert(#chat == 1, condition .. " is not reported")
	end
	for label,expected in pairs({["IF: Phisical Stun; DEF: 2"]=0, ["IF: !Phisical Stun; DEF: 2"]=2, ["IF: ; DEF: 2"]=0, ["IF: Prone; ELSEIF: Slepy; DEF: 2"]=0}) do
		assert(bonus(label) == expected and #chat == 1, label)
	end
	for _,condition in ipairs({"IF !Prone", "IF !cover(heavy) AND !-1xHP", "IF Healthy", "IFT !FACTION(foe)", "IF !CUSTOM(No Such Effect)"}) do
		assert(bonus("DEF: 2 " .. condition) == 2 and #chat == 0, condition)
	end
end)

case("a formula that no sheet can complete is reported, and a printed minus or multiplication sign is read", function()
	for label,mistakes in pairs({
		["SKILL: ==10"]=1, ["SKILL: =1/0"]=1, ["SKILL: =2DX"]=1, ["SKILL: =½ST"]=1, ["SKILL: =DX on use"]=1, ["DEF: ½"]=1,
		["SKILL: =DX–5"]=0, ["SKILL: =ST×2"]=0, ["ATK: −2"]=0,
	}) do
		reset()
		add(hero, "Odd; " .. label)
		assert(#chat == mistakes, label)
	end
	assert(saved("Ward; DR: {_10–2×3_}; ATK: −2") == "Ward; DR: 4; ATK: −2", saved("Ward; DR: {_10–2×3_}; ATK: −2"))
end)

case("a score in brackets that cannot be worked out is reported", function()
	for label,mistakes in pairs({
		["DEF: [ST+2]"]=1, ["SKILL: =[ST/2.5]"]=1, ["COST: [IQ-10] fp"]=1, ["DEF: [ST/2]"]=0, ["DEF: [ st / 2 ]"]=0, ["DEF: [–ST]"]=0, ["COST: [ST ^/ 2] fp"]=0,
	}) do
		reset()
		add(hero, saved("Ward; " .. label))
		assert(#chat == mistakes, label)
	end
end)

case("a VULN or DMGRED that cannot change injury is reported", function()
	for label,mistakes in pairs({
		["VULN(cut): /2"]=1, ["VULN: x1"]=1, ["VULN: 0"]=1, ["DMGRED: x2"]=1, ["DMGRED: 1"]=1, ["DMGRED: -2"]=1,
		["VULN(cut): x2"]=0, ["VULN: x1.5 [up]"]=0, ["VULN: 2"]=0, ["VULN: [MOS]"]=0, ["DMGRED: /2"]=0, ["DMGRED: x0.5"]=0, ["DMGRED: 2"]=0, ["DEF: /2"]=0,
	}) do
		reset()
		add(hero, "Odd; " .. label)
		assert(#chat == mistakes, label)
	end
end)

case("a name in a condition can be in quotes", function()
	reset()
	put(foe, "Blessed; Prone")
	local isFaction = ActorManager.isFaction
	ActorManager.isFaction = function(actor, faction) return actor == foe and faction == "foe" end
	for _,condition in ipairs({'CUSTOM("Blessed")', '!CUSTOM("Cursed")', '"Prone"', 'FACTION("foe")', 'NAME("Orc")'}) do
		hero.effects, foe.name, chat = {}, "Orc", {}
		add(hero, "Bane; DEF: 2 IFT " .. condition)
		assert(EffectQueryManagerGURPS4e.getEffectModifier(hero, "DEF", {"dodge"}, foe) == 2 and #chat == 0, condition)
	end
	ActorManager.isFaction, foe.name = isFaction, nil
end)

reset()
for text,expected in pairs({
	['Curse; TAKEDMG: 3 "silver"'] = '3 "silver"', ['Curse; TAKEDMG: 1d-1 "Holy Fire" burn'] = '1d-1 burn "holy fire"', ["Curse; TAKEDMG: 1d(2) cut, 2 burn"] = "1d(2) cut|2 burn",
	["Curse; TAKEDMG: 3 +2 burn"] = "3 +2 burn", ["Curse; TAKEDMG: 5 x2 cr"] = "5x2 cr",
	['Curse; TAKEDMG: 2 cut, "silver", 3 tox'] = '2 cut "silver"|3 tox', ["Curse; TAKEDMG: 1d burn, silver"] = "", ["Curse; TAKEDMG: 6d cr ex"] = "6d cr ex",
}) do
	reset()
	add(hero, saved(text))
	local dealt = {}
	for _,hit in ipairs(hits) do
		local roll = hit[1]
		table.insert(dealt, roll.sDamage)
		local flat = ({['3 "silver"']=3, ["2 burn"]=2, ['2 cut "silver"']=2, ["3 tox"]=3, ["3 +2 burn"]=5, ["5x2 cr"]=10})[roll.sDamage]
		assert(not flat or roll.nMod == flat, text .. ": " .. tostring(roll.nMod))
	end
	assert(table.concat(dealt, "|") == expected, text .. ": " .. table.concat(dealt, "|"))
	assert((#chat == 1) == (expected == ""), text)
end
reset()
put(hero, 'Ward; DR("silver"): 3; VULN("holy fire"): x2; DR(burn): 1')
local taken = InjuryManager.getTakenEffects(hero, nil, 'burn "silver" "holy fire"', "Torso", {})
assert(taken.nDR == 4 and taken.nVuln == 2, taken.nDR .. " " .. taken.nVuln)
print("PASS TAKEDMG deals every hit in a list, keeps damage words in quotes and reports a leftover word")

for text,immune in pairs({
	['IMMUNE("Shock")'] = "Shock", ["IMMUNE(shock)"] = "Shock", ['IMMUNE("Physical Stun")'] = "Physical Stun", ['IMMUNE("Stunned")'] = "Physical Stun|Mental Stun",
	['IMMUNE("Poison Cloud","Parry")'] = "Poison Cloud|Parry", ['IMMUNE("Prone",!"Shock")'] = "Prone",
}) do
	reset()
	put(hero, "Ward; " .. text)
	local found = {}
	for _,name in ipairs({"Shock", "Physical Stun", "Mental Stun", "Poison Cloud", "Prone", "Parry", "Blinded"}) do
		if EffectQueryManagerGURPS4e.isImmuneToEffect(hero, {sName=name .. "; DEF: -1"}) then table.insert(found, name) end
	end
	assert(table.concat(found, "|") == immune, text .. ": " .. table.concat(found, "|"))
	assert(EffectQueryManagerGURPS4e.hasImmunity(hero, {"shock"}) == (immune == "Shock"), text)
end
print("PASS IMMUNE stops a condition or effect by name, with or without quotes")

reset()
local fog = put(everyone, "Burning Fog; TAKEDMG: 1 burn on start IF !Prone; COST: 1 fp on start; COST: 5 fp; COST: 5 fp on expire")
put(foe, "Prone")
other.hidden = true
for _,actor in ipairs({hero, foe}) do
	EffectOngoingManager.applyTurnEffects(actor, "start")
end
assert(#hits == 1 and hits[1][2] == hero and pools(hero) == "HP 12 FP 9" and pools(foe) == "HP 12 FP 9" and pools(other) == "HP 12 FP 10")
EffectOngoingManager.applyTurnEffects(other, "start")
assert(#hits == 2 and hits[2][2] == other and hits[2][1].bPrivateResult and not hits[1][1].bPrivateResult, "a hidden combatant's damage stays hidden")
fog.isactive = 0
EffectOngoingManager.applyTurnEffects(hero, "start")
fog.isactive = 1
EffectManager.expireEffectByNode(nil, fog)
check("HP 12 FP 9")
assert(#everyone.effects == 0 and #hits == 2)
print("PASS an effect on everyone acts at the start of each combatant's own turn, and has nobody to charge when it expires")

--
-- Each use
--

reset()
put(hero, 'DR(cut): 4; DR("cut"): 2; DR("silver"): 1')
assert(InjuryManager.getTakenEffects(hero, foe, "cut", "Torso").nDR == 4)
assert(InjuryManager.getTakenEffects(hero, foe, '"cut"', "Torso").nDR == 2)
assert(InjuryManager.getTakenEffects(hero, foe, 'pi "silver"', "Torso").nDR == 1)
print("PASS quoted damage filters match custom names independently of built-in keywords")

record("hero.kick.mode", {name="Brawling"}, record("hero.kick", {name="Kick"}, hero))
record("hero.sword.mode", {name="Swung"}, record("hero.sword", {name="Broadsword"}, hero))
local function defend(a, b, preview)
	local roll = {sType="dodge", nTarget=9, nMod=0, bPreview=preview}
	ActionDefense.modRoll(a, b, roll)
	ActionsManagerGURPS4e.commitRollUses(roll)
	return roll
end
local function attack(a, b, weapon, preview)
	local roll = {sType="melee", sNode="hero." .. (weapon or "sword") .. ".mode", nTarget=12, nMod=0, bPreview=preview}
	ActionsManagerGURPS4e.applyAttackEffects(a, b, roll, "melee")
	ActionsManagerGURPS4e.commitRollUses(roll)
	return roll
end
local function test(kind, name, attribute)
	return function(a, b)
		local roll = ActionAbility.getRoll(kind, name, 12, nil, attribute)
		ActionAbility.applyEffects(a, b, roll)
		ActionsManagerGURPS4e.commitRollUses(roll)
	end
end
local function injury(kind)
	return function(a)
		local roll = {sType="injuryroll", sKind=kind, sRecovery=(kind == "recovery") and "Physical Stun; RECOVER: HT on end" or nil, sTargetDesc="HT", sLocation="", nTarget=12, nMod=0}
		ActionInjury.modRoll(a, nil, roll)
		ActionsManagerGURPS4e.commitRollUses(roll)
	end
end
local function damage(a, b)
	local roll = {sType="damage", aDice={}, nMod=1, sAttackType="melee", sWeapon="Broadsword", sMode="Swung", sDamageType="cut"}
	ActionDamage.applyDamageEffects(a, b, roll)
	ActionsManagerGURPS4e.commitRollUses(roll)
end
local function kick(a, b) attack(a, b, "kick") end

for _,case in ipairs({
	-- effect on the hero, rolls, FP left
	{"DEF: +2; COST: 1 fp on use", {defend}, 9}, {"DEF: +2; DEF(dodge): +1; COST: 1 fp on use", {defend, defend}, 8}, {"DEF: +2; COST: 1 fp on use", {attack}, 10},
	{"DEF(parry): +2; COST: 1 fp on use", {defend}, 10}, {"DEF: disabled; COST: 1 fp on use", {defend}, 10}, {"DEF: +2 IF Prone; COST: 1 fp on use", {defend}, 10},
	{"DEF: +2; COST: 1 fp on use IF Prone", {defend}, 10}, {"DEF: +2; COST: 1 fp on use IFT !Prone", {defend}, 9}, {"DR: +2; COST: 1 fp on use", {defend, attack}, 10},
	{"COST(defense): 1 fp on use", {defend, attack}, 9}, {"COST(attack)(melee): 1 fp on use", {defend, attack, kick}, 8}, {'COST(attack,!"Kick"): 1 fp on use', {attack, kick}, 9},
	{'COST(attack)("Broadsword"): 1 fp on use', {attack, kick, damage}, 9}, {"COST(dx): 1 fp on use", {attack, defend, test("SKILL", "Stealth", "DX"), test("SKILL", "Traps", "IQ")}, 8},
	{"DMG: +1; COST: 1 fp on use", {damage, attack}, 9}, {"CHECK: +1; COST(attribute): 1 fp on use; COST: 1 fp on use", {test("ATTRIBUTE", "ST")}, 8},
	{"HT: +1; COST: 1 fp on use", {injury("knockdown"), injury("death"), injury("consciousness")}, 10}, {"COST(ht,!stunned): 1 fp on use", {injury("knockdown"), injury("recovery"), test("ATTRIBUTE", "HT")}, 9},
	{"HT: +1; COST: 1 fp on use", {injury("recovery")}, 9}, {"COST(!self): 1 fp on use", {attack}, 9}, {"COST(self): 1 fp on use", {attack}, 10},
}) do
	reset()
	put(hero, case[1])
	for _,roll in ipairs(case[2]) do
		roll(hero, foe)
	end
	assert(hero.fatigue == 10 - case[3], string.format("%s: %d FP", case[1], 10 - hero.fatigue))
	attack(foe, hero)
	assert(hero.fatigue == 10 - case[3], case[1] .. ": another combatant's roll must not count")
end
reset()
put(hero, "@ATK: -2; COST: 1 fp on use; COST(attack): 5 fp on use")
attack(foe, hero)
check("HP 12 FP 9")
attack(hero, hero)
check("HP 12 FP 3")
put(foe, "Curse; @DEF: -1; TAKEDMG: 1 burn on use")
defend(hero, foe)
assert(#hits == 1 and hits[1][2] == foe)
reset()
put(hero, "ATK: +2; COST: 1 fp on use; COST(attack): 1 fp on use", {targets={{noderef="other"}}})
attack(hero, foe)
check("HP 12 FP 10")
attack(hero, other)
check("HP 12 FP 8")
print("PASS on use charges each counted roll once, for the bearer, and never for injury or disabled rolls")

reset()
put(hero, "DEF: +2; COST(defense): 1 fp on use; COST: 1 fp on use")
defend(hero, foe, true)
hero.effects[1].isactive = 2
defend(hero, foe)
check("HP 12 FP 10")
do
	local ward = put(hero, "Old; DEF: +2; COST: 1 fp on use", {apply="roll"})
	local roll = {sType="dodge", nTarget=9, nMod=0}
	ActionDefense.modRoll(hero, foe, roll)
	DB.setValue(ward, "label", "string", "Replacement; DEF: +1")
	ActionsManagerGURPS4e.commitRollUses(roll)
	assert(records[ward.path] and hero.fatigue==0, "a delayed roll spent a replacement effect")
	DB.deleteNode(ward)
end
local once = put(hero, "Feverish; DEF: +2; COST: 1d fp on use", {apply="roll"})
local cancelled = {sType="dodge", nTarget=9, nMod=0}
ActionDefense.modRoll(hero, foe, cancelled)
assert(cancelled.nMod==2 and records[once.path] and #thrown==0, "preparing dice spent the use")
ActionsManagerGURPS4e.discardRollUses(cancelled.sGurpsEffectUse)
ActionsManagerGURPS4e.commitRollUses(cancelled)
assert(records[once.path] and #thrown==0, "cancelled defense charged a cost")
local completed = defend(hero, foe)
ActionsManagerGURPS4e.commitRollUses(completed)
assert(records[once.path] == nil and #thrown == 1 and hero.fatigue == 0, "the use is spent before the dice land")
land(4)
check("HP 12 FP 6")
print("PASS previews and used-up effects are free, and a one-roll effect is charged before it is removed")

local function prepare(a, b)
	local roll = {sType="dodge", nTarget=9, nMod=0}
	ActionDefense.modRoll(a or hero, b or foe, roll)
	return roll
end
local function drop(roll)
	ActionsManagerGURPS4e.discardRollUses(roll.sGurpsEffectUse)
end
reset()
put(hero, "Bless; DEF: +2; COST: 1 fp on use; COST(defense): 1 fp on use", {apply="roll"})
local held, late = prepare(), prepare()
assert(held.nMod == 2 and late.nMod == 0, "a second roll in the air shared a one-use effect")
ActionsManagerGURPS4e.commitRollUses(late)
check("HP 12 FP 10")
drop(held)
assert(#hero.effects == 1 and prepare().nMod == 2, "a cancelled roll kept its reservation")
reset()
put(hero, "Bless; DEF: +2", {apply="roll"})
held, late = prepare(), prepare()
ActionsManagerGURPS4e.commitRollUses(held)
ActionsManagerGURPS4e.commitRollUses(late)
assert(#hero.effects == 0 and held.nMod == 2 and late.nMod == 0)
put(hero, "Shield; DEF: +2")
assert(prepare().nMod == 2 and prepare().nMod == 2, "an unlimited effect was reserved")
print("PASS the first roll reserves a one-use effect, and cancelling it frees the use")

local function countUses()
	for _,msg in ipairs(sent) do
		if msg.type == EffectManager.OOB_MSGTYPE_EFFECT_ADD_USE then EffectManager.handleAddUseEffect(msg) end
	end
	sent = {}
end
reset()
local twice = put(hero, "Twice; DEF: +2", {apply="twiceperround", remaininguses=2})
held = prepare()
late = prepare()
assert(held.nMod == 2 and late.nMod == 2 and prepare().nMod == 0)
drop(held)
ActionsManagerGURPS4e.commitRollUses(late)
countUses()
assert(twice.remaininguses == 1 and prepare().nMod == 2 and prepare().nMod == 0)
reset()
local each = put(hero, "DEF(dodge): +2; ATK: +3; DEF(!dodge): +5", {apply="single"})
held = prepare()
late = {sType="melee", sNode="hero.sword.mode", nTarget=12, nMod=0}
ActionsManagerGURPS4e.applyAttackEffects(hero, foe, late, "melee")
assert(held.nMod == 2 and late.nMod == 3 and prepare().nMod == 0)
ActionsManagerGURPS4e.commitRollUses(held)
ActionsManagerGURPS4e.commitRollUses(late)
assert(each.label == "DEF(!dodge): +5", each.label)
reset()
local delayed = EffectManager.isDelayedUpdate
put(hero, "Rush; DEF: +2", {apply="action"})
EffectManager.isDelayedUpdate = function() return true end
held, late = prepare(), prepare()
EffectManager.isDelayedUpdate = delayed
assert(held.nMod == 2 and late.nMod == 2, "rolls of one action did not share its effect")
GameManager.callEventFunctions("onEffectDelayedUpdateComplete")
assert(prepare().nMod == 0, "the next action used a reserved effect")
print("PASS twice per round, Apply Each Once and one-action effects reserve only what each roll uses")

reset()
local flurry = customEffects.flurry_of_blows
put(hero, flurry.sName, {apply=flurry.sApply, remaininguses=2})
check("HP 12 FP 10")
for nAttack,case in ipairs({{-3, "HP 12 FP 9"}, {-3, "HP 12 FP 8"}, {0, "HP 12 FP 8"}}) do
	assert(attack(hero, foe).nMod == case[1], "attack " .. nAttack)
	countUses()
	check(case[2])
end
print("PASS Flurry of Blows covers both Rapid Strike attacks and costs 1 FP for each")

reset()
local deceptive = customEffects.deceptive_attack
for _ = 1,2 do put(hero, saved(deceptive.sName), {apply=deceptive.sApply}) end
assert(attack(hero, foe).nMod == -4)
assert(attack(hero, foe).nMod == 0, "Deceptive Attack lowered a second attack")
assert(defend(foe, hero).nMod == -2, "the attack spent the penalty to defend against it")
assert(defend(foe, hero).nMod == 0, "Deceptive Attack lowered a second defense")
print("PASS each Deceptive Attack lowers one attack, then one defense against it")

reset()
put(hero, "Bless; DEF: +2", {apply="roll"})
Session.IsHost = false
held = prepare()
local reserve = table.remove(sent)
assert(reserve.type == "gurpseffecthold" and reserve.sUser == "Pat" and reserve.sEffect == hero.effects[1].path)
drop(held)
local freed = table.remove(sent)
assert(freed.sId == reserve.sId and not freed.sEffect and #sent == 0)
Session.IsHost, Session.UserName = true, "GM"
OOBManager.processOOBMessage(reserve)
assert(#sent == 1 and sent[1].sUser == "Pat", "the host did not tell the other players")
assert(prepare().nMod == 0, "the host used an effect reserved by a player")
OOBManager.processOOBMessage(freed)
held = prepare()
assert(held.nMod == 2)
drop(held)
OOBManager.processOOBMessage(reserve)
EffectUseManager.onUserLogin("Pat", true)
assert(prepare().nMod == 0)
EffectUseManager.onUserLogin("Pat", false)
held = prepare()
assert(held.nMod == 2, "a player who left kept an effect reserved")
for _,change in ipairs({{"sUser", "GM"}, {"sUser", 5}, {"sId", false}}) do
	local claim = {type="gurpseffecthold", sUser="Lee", sId="1", sEffect=hero.effects[1].path, sParts="DEF: +2"}
	claim[change[1]] = change[2]
	drop(held)
	OOBManager.processOOBMessage(claim)
	held = prepare()
	assert(held.nMod == 2, change[1])
end
drop(held)
ActionsManagerGURPS4e.registerRollHandlers("dodge", ActionDefense.modRoll, ActionDefense.onRoll)
held = prepare()
ActionsPerformManager.notifyActionRollCompleted = function() end
ActionsManager.resolveAction(nil, foe, held)
assert(#hero.effects == 1 and prepare().nMod == 2, "a roll dropped after landing kept its reservation")
Session.UserName = "Pat"
print("PASS reservations reach every computer and end with the roll or when its player leaves")

reset()
Session.IsHost = false
put(hero, "Shield; DEF: +2; COST: 1 fp on use IFT !Prone; GAIN: 1 hp on use IF Prone")
defend(hero, foe)
check("HP 12 FP 10")
assert(#sent == 1 and sent[1].sParts == "COST: 1 fp on use IFT !Prone")
Session.IsHost = true
local function submitChange(key, value)
	local msg = {}
	for k,v in pairs(sent[1]) do msg[k] = v end
	msg.sRequestID = RequestManager.nextId()
	msg[key] = value
	OOBManager.processOOBMessage(msg)
end
submitChange("sUser", "Lee")
submitChange("sSourceNode", "foe")
submitChange("sTargetID", "retired")
submitChange("sActor", "foe")
submitChange("sParts", "COST: 9 fp on use")
check("HP 12 FP 10")
OOBManager.processOOBMessage(sent[1])
OOBManager.processOOBMessage(sent[1])
check("HP 12 FP 9")
do
	local first, queue, queued = sent[1], InjuryManager.queueDamageEntry
	put(foe, "Shield; DEF: +2; COST: 1 fp on use")
	Session.IsHost, Session.UserName = false, "Lee"
	Utility = {encodeJSON=identity, decodeJSON=identity}
	defend(foe, hero)
	ActionDamage.notifyApply(foe, hero, {sType="damage", sDesc="", nTotal=5, sDamage="5 cut"})
	Session.IsHost, Session.UserName = true, "Pat"
	assert(#sent == 3)
	InjuryManager.queueDamageEntry = function(a, b, roll) queued = {a, b, tonumber(roll.nTotal)} end
	OOBManager.processOOBMessage(sent[2])
	assert(foe.fatigue == 1, "a player's roll from an NPC sheet was not charged")
	ActionDamage.handleApply(sent[3])
	assert(queued and queued[1] == foe and queued[2] == hero and queued[3] == 5, "damage a player rolled from an NPC sheet was lost")
	queued = nil
	sent[3].sRequestID, sent[3].sSourceNode, sent[3].sSourceID = RequestManager.nextId(), "hero", "hero"
	ActionDamage.handleApply(sent[3])
	assert(not queued, "a player rolled damage from another player's character")
	InjuryManager.queueDamageEntry, sent = queue, {first}
	foe.effects, foe.fatigue = {}, 0
end
OOBManager.processOOBMessage({type=sent[1].type, sEffect="gone", sParts=sent[1].sParts})
OOBManager.processOOBMessage({type=sent[1].type, sEffect=sent[1].sEffect, sParts="COST: 9 fp on use; COST: 1 fp"})
check("HP 12 FP 9")
for _,case in ipairs({
	{"Ward; DEF: +2; COST: 1 fp on use; AFTER; Weaker; DEF: +1; COST: 1 fp on use", "HP 12 FP 9"},
	{"Ward; DEF: +2; COST: 1 fp on use; COST: 1 fp on use", "HP 12 FP 8"},
}) do
	for _,host in ipairs({true, false}) do
		reset()
		Session.IsHost = host
		put(hero, case[1])
		defend(hero, foe)
		Session.IsHost = true
		if not host then
			OOBManager.processOOBMessage(sent[1])
		end
		check(case[2])
	end
end
print("PASS a cost after AFTER is not charged early, from the GM's or a player's side")
reset()
put(everyone, "Prayer; DEF: +1; COST: 1 fp on use; COST(attack): 2 fp on use")
defend(hero, foe)
attack(foe, hero)
assert(pools(hero) == "HP 12 FP 9" and pools(foe) == "HP 12 FP 8", pools(hero) .. pools(foe))
Session.IsHost, sent = false, {}
other.pc = true
defend(other, foe)
Session.IsHost = true
assert(#sent == 1 and sent[1].sActor == "other")
OOBManager.processOOBMessage(sent[1])
OOBManager.processOOBMessage({type=sent[1].type, sActor="stranger", sEffect=sent[1].sEffect, sParts=sent[1].sParts})
assert(pools(other) == "HP 12 FP 9" and pools(hero) == "HP 12 FP 9" and pools(foe) == "HP 12 FP 8")
local own = put(hero, "Shield; DEF: +2; COST: 1 fp on use")
submitChange("sEffect", own.path)
assert(pools(other) == "HP 12 FP 9" and pools(hero) == "HP 12 FP 9", "a request cannot transfer an effect to another bearer")
print("PASS an effect on everyone charges the combatant whose roll used it, from the GM's or a player's side")
print("PASS a player's roll sends the GM one message, which charges once and only for parts of that effect")

case("CUSTOM matches only active text parts and never spends the referenced effect", function()
	reset()
	local label = "DEF: +1 IF Prone"
	put(hero, label, {apply="roll"})
	put(hero, "IF: CUSTOM(" .. label .. "); ATK: +1")
	local function bonus()
		return EffectQueryManagerGURPS4e.getEffectAmounts(hero, "ATK", {}, foe, {bIgnoreExpire=true}).nAdd
	end
	assert(bonus() == 0)
	put(hero, "Prone")
	assert(bonus() == 1 and #hero.effects == 3)
	assert(not EffectManager.hasText(hero, label, {bIgnoreExpire=true, bSkipConditionals=true}))
end)

case("duplicate notices are private when the new effect, a matching one or the combatant is", function()
	reset()
	ActorCommonManager.getEffectsConditionImmunities = function(...) return GameManager.callFunction("onActorEffectConditionImmune", ...) end
	local function add(actor, effect)
		chat = {}
		local flag = effect.nGMOnly
		assert(not GameManager.callFunction("onEffectPreAdd", actor, effect) and effect.nGMOnly == flag and #chat == 1)
		return chat[1]:match("^private ") ~= nil
	end
	put(hero, "Ward")
	put(foe, "Ward")
	assert(not add(hero, {sName="Ward", nGMOnly=0}) and not add(hero, {sName="Ward"}))
	assert(add(hero, {sName="Ward", nGMOnly=1}))
	foe.hidden = true
	assert(add(foe, {sName="Ward", nGMOnly=0}))
	foe.hidden = nil
	put(hero, "Ward", {isgmonly=1, targets={{noderef="foe"}}})
	assert(add(hero, {sName="Ward", sTargets="foe", nGMOnly=0}))
	chat = {}
	assert(GameManager.callFunction("onEffectPreAdd", hero, {sName="Bless", nGMOnly=0}) and #chat == 0)
end)

case("a limited effect that only charges for a kind of roll is spent by that roll", function()
	local handlers = {
		[EffectManager.OOB_MSGTYPE_EFFECT_ADD_USE] = EffectManager.handleAddUseEffect, [EffectManager.OOB_MSGTYPE_EFFECT_SET_ACTIVE] = EffectManager.handleSetActiveEffect,
		[EffectManager.OOB_MSGTYPE_EXPIREEFFECT] = EffectManager.handleExpireEffect,
	}
	local function deliver()
		local messages = sent
		sent = {}
		for _,msg in ipairs(messages) do (handlers[msg.type] or OOBManager.processOOBMessage)(msg) end
	end
	local label = "Focused; COST(defense): 1 fp on use"
	for _,row in ipairs({{"", 7}, {"action", 9}, {"roll", 9}, {"single", 9}, {"onceperturn", 9}, {"onceperround", 9}, {"twiceperround", 8}}) do
		for _,host in ipairs({true, false}) do
			reset()
			put(hero, label, {apply=row[1], remaininguses=row[1] == "twiceperround" and 2 or 1})
			for _ = 1,3 do
				Session.IsHost = host
				defend(hero, foe)
				Session.IsHost = true
				deliver()
			end
			check("HP 12 FP " .. row[2])
			local left = hero.effects[1] and hero.effects[1].label
			assert(left == (row[1] == "single" and "Focused" or (row[1] ~= "action" and row[1] ~= "roll") and label or nil), row[1] .. ": " .. tostring(left))
		end
	end

	reset()
	put(hero, label, {apply="roll"})
	local first, second = prepare(), prepare()
	ActionsManagerGURPS4e.commitRollUses(second)
	ActionsManagerGURPS4e.commitRollUses(first)
	check("HP 12 FP 9")

	reset()
	put(hero, "ATK: +2; COST(defense): 1 fp on use; COST(attack): 1 fp on use", {apply="single"})
	defend(hero, foe)
	assert(attack(hero, foe).nMod == 2)
	check("HP 12 FP 8")
	assert(#hero.effects == 0, "spent parts stayed on the tracker")

	reset()
	put(hero, label .. "; COST: 5 fp on use", {isactive=2})
	for i,expected in ipairs({"HP 12 FP 10", "HP 12 FP 9"}) do
		defend(hero, foe)
		deliver()
		check(expected)
		assert(hero.effects[1].isactive == 1, "a skipped effect stayed skipped after defense " .. i)
	end
end)

case("the second effect acts at once when the first had used up its turn or round", function()
	for _,row in ipairs({{"onceperturn", 1}, {"onceperround", 1}, {"twiceperround", 0}}) do
		reset()
		local rush = put(hero, "Rush; ATK: +4; AFTER: 10; Tired; DEF: -2; COST: 1 fp on start", {apply=row[1], remaininguses=row[2]})
		assert(attack(hero, foe).nMod == 4)
		countUses()
		assert(rush.isactive == 2, row[1] .. ": the bonus was not used up")
		EffectManager.expireEffectByNode(hero, rush)
		assert(rush.label == "Tired; DEF: -2; COST: 1 fp on start" and rush.apply == "", rush.label)
		assert(defend(hero, foe).nMod == -2, row[1] .. ": the second effect was skipped although it uses All Rolls")
		EffectOngoingManager.applyTurnEffects(hero, "start")
		check("HP 12 FP 9")
	end
end)

case("the duration after AFTER ignores capitals", function()
	CombatManager.isActive = function() return false end
	for _,row in ipairs({{"10 end", 10, "end"}, {"10 END", 10, "end"}, {"10 End", 10, "end"}, {"endnext", 1, "end"}, {"ENDNEXT", 1, "end"}, {"10", 10, ""}}) do
		reset()
		local haste = put(hero, "Haste; MOVE: +2; AFTER: " .. row[1] .. "; Tired; DX: -1")
		EffectManager.expireEffectByNode(hero, haste)
		assert(haste.duration == row[2] and haste.expiration == row[3], string.format("AFTER: %s -> %s '%s'", row[1], haste.duration, haste.expiration))
	end
end)

case("a time after AFTER that is not a whole number of seconds is reported", function()
	local label = "Rage; ST: +3; %s; Tired; DX: -1"
	for part,mistakes in pairs({
		["AFTER: 1 minute"]=1, ["AFTER: 1 hour end"]=1, ["AFTER: 1d"]=1, ["AFTER: 1,000"]=1, ["AFTER: –5"]=1, ["AFTER: -5"]=1, ["AFTER: 1.5"]=1, ["AFTER: [HT+2] end"]=1, ["AFTER: 10 IF Prone"]=1,
		["AFTER"]=0, ["AFTER: 10"]=0, ["AFTER: 10 End"]=0, ["AFTER: 10 seconds"]=0, ["AFTER: endnext"]=0, ["AFTER: inherit"]=0, ["AFTER: [HT] end"]=0,
	}) do
		reset()
		add(hero, saved(label:format(part)))
		assert(#chat == mistakes, part)
	end
	reset()
	local getBonus = ActorCommonManager.getBonus
	ActorCommonManager.getBonus = function() return 12 end
	local rage = put(hero, saved(label:format("AFTER: [ht/2] end")))
	ActorCommonManager.getBonus = getBonus
	EffectManager.expireEffectByNode(hero, rage)
	assert(rage.label == "Tired; DX: -1" and rage.duration == 6 and rage.expiration == "end", rage.duration)
end)

case("a posture after AFTER or under an unmet IF neither replaces another nor is replaced or refused", function()
	local function names()
		local list = {}
		for _,node in ipairs(hero.effects) do table.insert(list, (node.label:match("^[^;]+"))) end
		return table.concat(list, "|")
	end
	local fall = "Off Balance; CHECK(dx): -2; AFTER: 10; Prone; DEF: -3"
	reset()
	put(hero, "Kneeling; DEF: -2")
	local node = add(hero, fall)
	assert(names() == "Kneeling|Off Balance", "added: " .. names())
	EffectManager.expireEffectByNode(hero, node)
	assert(names() == "Prone", "changed over: " .. names())

	reset()
	add(hero, fall)
	add(hero, "Weak Knees; IF: -0HP; Prone; DEF: -3; ELSE; Hidden Pain")
	add(hero, "Kneeling; DEF: -2")
	assert(names() == "Off Balance|Weak Knees|Kneeling", "kneeling down: " .. names())
	hero.injury = 12
	add(hero, "Crouched; MOVE: /1.5")
	assert(names() == "Off Balance|Crouched", "a met condition puts the posture in force: " .. names())

	reset()
	put(hero, "Ward; IMMUNE(prone)")
	ActorCommonManager.getEffectsConditionImmunities = function() return {} end
	assert(GameManager.callFunction("onEffectPreAdd", hero, {sName=fall}), "immunity to Prone refused the first part")
	assert(not GameManager.callFunction("onEffectPreAdd", hero, {sName="Off Balance; Prone; AFTER; Dazed"}))
	put(hero, "Kneeling; DEF: -2")
	node = put(hero, fall .. "; COST: 1 fp")
	notices = {}
	EffectManager.expireEffectByNode(hero, node)
	assert(names() == "Ward|Kneeling" and hero.fatigue == 0, "an immune bearer got the second effect: " .. names())
	assert(#notices == 2 and notices[1].msg.sEffect == "Prone; DEF: -3; COST: 1 fp" and notices[1].msg.sDetails:find("targetimmune"), "the refusal was not announced")
	EffectManager.expireEffectByNode(hero, put(hero, fall), {bSkipAnnounce=true})
	assert(names() == "Ward|Kneeling" and #notices == 2)
	reset()
	EffectManager.expireEffectByNode(hero, put(hero, "Steady; IMMUNE(prone); AFTER; Prone"))
	assert(names() == "Prone", "immunity that ends at the change-over stopped the second effect")
end)

case("a name or note with a comma keeps its text, so CUSTOM finds it", function()
	for _,label in ipairs({"Undead, Greater; DR: 2", "Note: fire, cold; DR: 2", "Odd,  spacing"}) do
		assert(saved(label) == label, label .. " became " .. saved(label))
	end
	reset()
	put(foe, saved("Undead, Greater"))
	put(hero, saved("Slayer; DR: 3 IFT CUSTOM(Undead, Greater)"))
	assert(EffectQueryManagerGURPS4e.getEffectModifier(hero, "DR", {"torso"}, foe) == 3)
end)

case("applying the same effect again never shortens it", function()
	for _,again in ipairs({
		{sExpiration="end", nDuration=10, nInit=2}, {sExpiration="end", nDuration=1, nInit=2}, {sExpiration="", nDuration=3, nInit=1},
	}) do
		reset()
		again.sName = "Slowed; MOVE: -1"
		local running = put(hero, again.sName, {expiration="", duration=120, init=2})
		assert(not GameManager.callFunction("onEffectPreAdd", hero, again))
		assert(running.duration == 120 and running.expiration == "", string.format("120 seconds became %d '%s'", running.duration, running.expiration))
	end
	reset()
	local running = put(hero, "Slowed; MOVE: -1", {expiration="end", duration=10, init=2})
	assert(not GameManager.callFunction("onEffectPreAdd", hero, {sName="Slowed; MOVE: -1", sExpiration="", nDuration=120, nInit=2}))
	assert(running.duration == 120 and running.expiration == "")
end)

case("token icons follow inline conditions, active branches and GM visibility", function()
	reset()
	ActorDisplayManager = {addDefaultHealthFeatures=function() end, addDefaultEffectFeatures=function() end}
	UtilityManager.getSortedNodeList = identity
	TokenManagerGURPS4e.onInit()
	local icons = TokenManager.getDefaultEffectInfoFunction()
	local gated = put(hero, "ATK: +2 IF Prone", {apply="roll"})
	put(hero, "DEF: +1 IF Prone; AFTER; ATK: +1")
	local mixed = put(hero, "ATK: +1 IF Prone; DEF: +2 IF !Prone")
	put(hero, "ATK: +3 IF !Prone", {isgmonly=1})
	local visible = icons(hero, true)
	assert(#visible == 1 and visible[1].node == mixed and #icons(hero) == 2)
	local prone = put(hero, "Prone")
	visible = icons(hero, true)
	assert(#visible == 4 and visible[1].node == gated)
	DB.setValue(prone, "isactive", "number", 0)
	assert(#icons(hero, true) == 1 and #hero.effects == 5)
end)

case("health changes refresh conditional icons on the tracker and linked sheet", function()
	reset()
	local handlers, displayed = {}, {}
	local function register(field, event, fn)
		if event == "onUpdate" then handlers[field] = fn end
	end
	CombatManager.addAllCombatantFieldChangeHandler = register
	DB.addHandler = register
	DB.getName = function(node) return node.name end
	UtilityManager.getSortedNodeList = identity
	ActorDisplayManager.addDefaultHealthFeatures = function() end
	ActorDisplayManager.addDefaultEffectFeatures = function() end
	ActorDisplayManager.updateActorDisplayControls = function(kind, actor)
		assert(kind == "effects" and actor == hero)
	end
	TokenManager.updateEffects = function(node)
		assert(node == hero)
		displayed = TokenManager.getDefaultEffectInfoFunction()(node)
	end
	TokenManagerGURPS4e.onInit()
	local sheet = {path="charsheet.pc"}
	ActorManager.getCTNode = function(node) return node == sheet and hero or node end
	local wounded = put(hero, "ATK: +1 IF Wounded", {apply="roll"})
	local fair = put(hero, "DEF: +1 IF Fair")
	put(hero, "ATK: +2 IF Wounded", {isgmonly=1})
	local function change(field, parent, key, value, count)
		hero[key] = value
		displayed = nil
		local update = assert(handlers[field], field)
		update({parent=parent})
		assert(displayed and #displayed == count, field)
	end
	change("injury", hero, "injury", 5, 2)
	assert(displayed[1].node == wounded)
	change("attributes.hitpoints", {name="attributes", parent=hero}, "hitpoints", 9, 3)
	assert(displayed[2].node == fair)
	Session.IsHost = false
	local attributes = {name="attributes", parent=sheet}
	change("charsheet.*.attributes.hitpoints", attributes, "hitpoints", 12, 1)
	change("charsheet.*.attributes.injury", attributes, "injury", 0, 0)
	assert(#hero.effects == 3)
end)

--
-- Chat notices
--

do
	local short, overlays = false, 0
	OptionsManager.isOption = function(key, value) return key == "EFFSHORT" and value == (short and "on" or "off") end
	GameManager.addEventFunction("onEffectExpire", function(_, _, data) if not (data and data.bSkipAnnounce) then overlays = overlays + 1 end end)
	local function clear()
		reset()
		notices, lines, overlays = {}, {}, 0
	end
	local function announce(actor, data)
		GameManager.callFunction("onEffectPostAdd", actor, put(actor, data.sName, {isgmonly=data.nGMOnly}), data)
	end
	-- The same message, read by a client with the option off and one with it on
	local function check(full, brief)
		assert(#notices == 1 and not notices[1].user and #lines == 0, "a public notice goes to everyone once")
		assert(#chat == 0, "CoreRPG announced it as well")
		for _,expected in ipairs({full, brief}) do
			short = expected ~= full
			lines = {}
			EffectNoticeManager.handleNotice(notices[1].msg)
			assert(#lines == 1 and lines[1] == expected, lines[1])
		end
		short = false
		clear()
	end

	clear()
	announce(hero, {sName="Prone; ATK(melee): -4; DEF: -3", sSource="foe"})
	check("effect_label ['Prone; ATK(melee): -4; DEF: -3']\r-> [to hero]\r[by foe]", "effect_label ['Prone*']\r-> [to hero]\r[by foe]")
	announce(hero, {sName="Bound"})
	assert(notices[1].msg.sEffect == "Bound")
	short = true
	EffectNoticeManager.handleNotice(notices[1].msg)
	assert(lines[1] == "effect_label ['Bound']\r-> [to hero]", "a one-part effect has nothing to shorten")
	short = false
	clear()

	EffectManager.expireEffectByNode(hero, put(hero, "Bless; DEF: +2"))
	assert(overlays == 1 and #hero.effects == 0, "expiry skipped CoreRPG's own steps")
	check("effect_label ['Bless; DEF: +2'] -> [effect_status_expired] [on hero]", "effect_label ['Bless*'] -> [effect_status_expired] [on hero]")

	EffectManager.expireEffectByNode(hero, put(hero, "Haste; MOVE: +2; AFTER; Tired; DX: -1"))
	assert(#hero.effects == 1 and overlays == 0)
	check("effect_label ['Haste; MOVE: +2; AFTER; Tired; DX: -1'] -> ['Tired; DX: -1'] [on hero]", "effect_label ['Haste*'] -> ['Tired*'] [on hero]")

	put(hero, "Ward; IMMUNE(prone)")
	assert(not GameManager.callFunction("onEffectPreAdd", hero, {sName="Prone; DEF: -3"}))
	check("effect_label ['Prone; DEF: -3'] -> [effect_status_targetimmune] [on hero]", "effect_label ['Prone*'] -> [effect_status_targetimmune] [on hero]")
	print("PASS each client shortens added, expired, changed and refused effects by its own option")

	local function isPrivate(name)
		assert(#notices == 0 and #lines == 1 and lines[1]:find("^private .*" .. name), name)
		assert(#chat == 0, "CoreRPG announced it as well")
		clear()
	end
	announce(hero, {sName="Secret; DX: 1", nGMOnly=1})
	isPrivate("Secret")
	EffectManager.expireEffectByNode(hero, put(hero, "Secret; DX: 1", {isgmonly=1}))
	isPrivate("Secret")
	EffectManager.expireEffectByNode(hero, put(hero, "Secret; DX: 1; AFTER; Later", {isgmonly=1}))
	isPrivate("Later")
	other.hidden = true
	announce(other, {sName="Shaken; DX: -1"})
	isPrivate("Shaken")
	other.hidden = true
	EffectManager.expireEffectByNode(other, put(other, "Shaken; DX: -1"))
	isPrivate("Shaken")
	other.hidden = true
	announce(other, {sName="Marked; DEF: -1", sUser="Pat"})
	assert(#lines == 1 and #notices == 1 and notices[1].user == "Pat", "a player's effect on a hidden combatant is for that player and the GM")
	clear()
	announce(hero, {sName="Quiet; DX: 1", bSkipAnnounce=true})
	EffectManager.expireEffectByNode(hero, hero.effects[1], {bSkipAnnounce=true})
	EffectManager.expireEffectByNode(hero, put(hero, "Quiet; AFTER; Later"), {bSkipAnnounce=true})
	assert(#notices == 0 and #lines == 0 and overlays == 0 and hero.effects[1].label == "Later")
	print("PASS effect notices keep GM-only effects and hidden combatants private and can be silenced")
end

-- Three tokens in a row on a square grid of 50 pixels, one yard to a square. The client measures from the nearest square.
local GRID = 50
local function placeTokens(...)
	local tokens = {}
	for _,data in ipairs({...}) do
		local token = {getPosition=function() return data.x * GRID, 25 end, getContainerNode=function() return "map" end}
		token.actor, token.x = data.actor, data.x
		token.getHeight = function() return (data.height or 0) * GRID end
		data.actor.space = data.space
		tokens[#tokens + 1] = token
	end
	local function find(actor)
		for _,token in ipairs(tokens) do
			if token.actor == actor then return token end
		end
	end
	local function near(token, x)
		local reach = (token.actor.space - 1) / 2
		return token.x + math.max(-reach, math.min(reach, x - token.x))
	end
	Token = {getTokensWithinDistance=function(token, range)
		local found = {}
		for _,v in ipairs(tokens) do
			if v ~= token and math.abs(near(token, v.x) - near(v, token.x)) <= range then table.insert(found, v) end
		end
		return found
	end}
	local function measure(a, b) return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y)) / GRID + 0.000001 end
	Image = {getDistanceBetween=function(node, a, b) assert(node == "map") return measure(a, b) end,
		getGridSize=function() return GRID end, getDistanceBaseUnits=function() return 1 end, getDistanceSuffix=function() return "yd" end}
	GameSystem.getDistanceUnitsPerGrid = function() return 1 end
	ActorDisplayManager = {addDefaultHealthFeatures=function() end, addDefaultEffectFeatures=function() end}
	ActorManager.getToken = find
	ActorManager.isInRange = function(a, b, range)
		local distance = ActorManager.getDistanceBetween(a, b)
		return distance ~= nil and distance <= range
	end
	local resolve = ActorManager.resolveActor
	ActorManager.resolveActor = function(v) return type(v) == "table" and v.actor or resolve(v) end
	ActorManager.getFaction = function(actor) return actor == hero and "friend" or "foe" end
	ActorManager.isFaction = function(actor, faction) return ActorManager.getFaction(actor) == faction end
	ActorCommonManager.getCreatureTypes = function() return {} end
	ActorCommonManager.getCreatureSubtypes = function() return {} end
	CombatManager.getCTFromToken = function(token) return token.actor end
	mapImage.getTokens = function() return tokens end
	mapImage.getGridSize = function() return GRID end
	mapImage.getDistanceSuffix = function() return "yd" end
	mapImage.getDatabaseNode = function() return {parent={rangemodifer=1}} end
	mapImage.getDistanceBetween = measure
	TokenManagerGURPS4e.onInit()
	return function(kind, from, to) return mapImage.onMeasurePointer(0, kind, from * GRID, 25, to * GRID, 25) end
end

case("range to a large token is measured from its centre for pointers, attacks and RANGE", function()
	reset()
	local pointer = placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=6, space=5}, {actor=other, x=9, space=1})
	assert(ActorManager.getDistanceBetween(hero, foe) == 6 and ActorManager.getDistanceBetween(foe, hero) == 6)
	-- The client points at the nearest square of the target.
	assert(pointer("arrow", 0, 4) == "6yd (-3)", pointer("arrow", 0, 4))
	assert(pointer("arrow", 0, 9) == "9yd (-4)" and pointer("arrow", 4, 0) == "6yd (-3)")
	for _,shape in ipairs({"circle", "cone", "rectangle"}) do
		assert(pointer(shape, 0, 4) == "4yd (-2)", shape)
	end
	assert(pointer("arrow", 0, 2) == "2yd (0)" and pointer("arrow", 5, 7) == "2yd (0)")

	OptionsManager.getOption = function() return "on" end
	local roll = {nMod=0, sDesc="Bow"}
	ActionRanged.applyRangeModifier(hero, foe, roll)
	assert(roll.nMod == -3 and roll.sDesc == "Bow(-3)", roll.sDesc)

	local function check(text, target) return EffectQueryManager.getConditionalCheck("RANGE")(hero, text, {rCondTarget=target}) end
	assert(not check("5", foe) and check("6", foe) and check("=6", foe) and check(">5", foe))
	assert(not check("5,foe") and check("6,foe") and not check("6,friend"))
	assert(check("6,Foe") and check("6,Enemy") and check("6,!Friend") and not check("6,Friend"), "RANGE reads a faction with a capital as a name")
end)

case("a RANGE condition takes every comparison, and every side as IF and IFT", function()
	local function isMet(condition, target)
		reset()
		put(hero, "Ward; DR: 3 " .. condition)
		return EffectQueryManagerGURPS4e.getEffectModifier(hero, "DR", {"torso"}, target) == 3
	end
	-- Whether each check is met at 1, 2 and 3 yards
	for check,expected in pairs({
		["2"]="yes yes no", ["<2"]="yes no no", ["=2"]="no yes no", [">2"]="no no yes", [">=2"]="no yes yes", ["2.5"]="no no no",
	}) do
		local met = {}
		for yards = 1,3 do
			placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=yards, space=1})
			met[yards] = isMet("IFT RANGE(" .. check .. ")", foe) and "yes" or "no"
		end
		met = table.concat(met, " ")
		assert(met == expected, string.format("RANGE(%s) at 1, 2 and 3 yards: %s", check, met))
	end
	assert(not isMet("IFT RANGE(9)", other) and not isMet("IFT RANGE(>0)", other), "a combatant without a token has a range")

	placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=2, space=1}, {actor=other, x=4, space=1})
	for _,row in ipairs({
		-- the third combatant's side, the check, then whether it is met as IF, from the bearer, and as IFT, from the foe
		{"foe", "2,enemy", true, true}, {"foe", "1,enemy", false, false}, {"foe", "2,foe", true, true}, {"foe", "2,friend", false, true},
		{"foe", "9,ally", false, true}, {"friend", "9,ally", true, false}, {"neutral", "4,neutral", true, true}, {"neutral", "3,neutral", false, true},
		{"foe", ">1,enemy", false, false}, {"foe", ">2,enemy", true, true},
	}) do
		local side, check, fromBearer, fromFoe = unpack(row)
		ActorManager.getFaction = function(actor) return actor == hero and "friend" or actor == foe and "foe" or side end
		assert(isMet("IF RANGE(" .. check .. ")", foe) == fromBearer, string.format("IF RANGE(%s) with a %s", check, side))
		assert(isMet("IFT RANGE(" .. check .. ")", foe) == fromFoe, string.format("IFT RANGE(%s) with a %s", check, side))
	end
end)

local function getDR(check, target)
	reset()
	put(hero, "Ward; DR: 3 IFT " .. check)
	return EffectQueryManagerGURPS4e.getEffectModifier(hero, "DR", {"torso"}, target)
end

case("FACTION ignores capitals", function()
	reset()
	placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=6, space=1})
	for _,check in ipairs({"FACTION(foe)", "FACTION(Foe)", "FACTION(ENEMY)", "Foe", "!FACTION(Friend)", "!FACTION(Ally)"}) do
		assert(getDR(check, foe) == 3 and getDR(check, hero) == 0, check .. " does not tell a foe from a friend")
	end
	assert(EffectQueryManager.checkConditionParse("Neutral") == "FACTION", "the factions are no longer known without the word FACTION")
end)

case("NAME reads its text as plain text", function()
	reset()
	placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=6, space=1})
	foe.name, other.name = "Half-Orc 2", "Orc"
	for _,name in ipairs({"half", "Orc 2", "Half-Orc", "half-orc 2"}) do
		assert(getDR("NAME(" .. name .. ")", foe) == 3 and getDR("!NAME(" .. name .. ")", foe) == 0, name .. " misses Half-Orc 2")
		assert(getDR("NAME(" .. name .. ")", other) == 0, name .. " matches Orc")
	end
	assert(getDR("NAME(()", foe) == 0 and getDR("NAME(.)", foe) == 0, "punctuation is not a wildcard")
	local check = EffectQueryManager.getConditionalCheck("RANGE")
	assert(check(hero, "6,Half-Orc") and not check(hero, "6,Half-Elf"))
end)

case("map pointers and automatic range penalties read the map's units the same way", function()
	reset()
	local pointer = placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=6, space=1})
	OptionsManager.getOption = function() return "on" end
	-- Map units and the penalty at 6 of them (B550). Space units have none, and a map without units is in yards.
	for _,row in ipairs({{"yd", -3}, {"", -3}, {"ft", 0}, {"mi", -23}, {"AU"}, {"ly"}, {"pc"}}) do
		local units, penalty = unpack(row)
		Image.getDistanceSuffix = function() return units end
		mapImage.getDistanceSuffix = Image.getDistanceSuffix
		local text = pointer("arrow", 0, 6)
		assert(text == "6" .. units .. (penalty and string.format(" (%d)", penalty) or ""), text)
		local roll = {nMod=0, sDesc="Bow"}
		ActionRanged.applyRangeModifier(hero, foe, roll)
		assert(roll.nMod == (penalty or 0), string.format("6 %s gave the roll %+d", units, roll.nMod))
	end
end)

case("range between heights uses the straight distance, and range penalties follow B407", function()
	reset()
	-- B407: a target 40 yards away and 10 yards above counts as 50 yards, and 35 yards when it is 10 yards below.
	assert(ActionRanged.getEffectiveRange(40, 10) == 50 and ActionRanged.getEffectiveRange(40, -10) == 35)
	assert(ActionRanged.getEffectiveRange(6, -44) == 3 and ActionRanged.getEffectiveRange(6, 0) == 6)

	local pointer = placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=6, space=3, height=44})
	assert(ActorManager.getDistanceBetween(hero, foe) == 44.41, ActorManager.getDistanceBetween(hero, foe))
	assert(ActorManager.getDistanceBetween(hero, other) == nil)
	assert(pointer("arrow", 0, 5) == "44.41yd (-8)", pointer("arrow", 0, 5))
	assert(pointer("arrow", 5, 0) == "44.41yd (-1)", pointer("arrow", 5, 0))
	OptionsManager.getOption = function() return "on" end
	for _,shot in ipairs({{hero, foe, -8}, {foe, hero, -1}, {hero, other, 0}}) do
		local roll = {nMod=0, sDesc=""}
		ActionRanged.applyRangeModifier(shot[1], shot[2], roll)
		assert(roll.nMod == shot[3], roll.nMod)
	end
	local check = EffectQueryManager.getConditionalCheck("RANGE")
	assert(not check(hero, "44", {rCondTarget=foe}) and check(foe, "45", {rCondTarget=hero}))
	assert(not check(hero, "10,foe") and check(hero, "45,foe"))

	foe.hidden, Session.IsHost = true, false
	assert(pointer("arrow", 0, 5) == "5yd (-2)")
end)

--
-- Range on ability rolls
--

local function rangeRoll(mode, kind, name)
	local roll = ActionAbility.getRoll(kind or "SPELL", name or "Hypnotism", 14)
	roll.sGurpsRange = mode
	return roll
end
local function modify(roll, target)
	ActionAbility.modRoll(hero, target, roll)
	return roll.nMod
end
local function placeFoe(yards, height)
	reset()
	hero["traits.reach"] = nil
	ModifierStack = {getTargeting = function() return false end}
	return placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=yards, space=1, height=height})
end

case("Range reads the distance as -1 for each yard beyond Reach or from the Speed/Range Table", function()
	-- yards, then the penalty for each setting (B239, B550)
	for _,row in ipairs({{0, 0, 0}, {1, -1, 0}, {2, -2, 0}, {2.5, -3, -1}, {3, -3, -1}, {10, -10, -4}, {30, -30, -7}}) do
		for i,mode in ipairs({"yard", "table"}) do
			placeFoe(row[1])
			for _,option in ipairs({"on", "off"}) do
				OptionsManager.getOption = function() return option end
				assert(modify(rangeRoll(mode), foe) == row[i + 1], string.format("%s at %s yards", mode, row[1]))
			end
			assert(modify(rangeRoll(""), foe) == 0 and modify(rangeRoll("hex"), foe) == 0 and modify(rangeRoll(mode), hero) == 0)
			assert(modify(rangeRoll(mode), other) == 0, "a combatant without a token has a range")
			assert(modify(rangeRoll(mode)) == 0)
		end
	end
	placeFoe(10)
	for reach,penalty in pairs({[""] = -10, C = -10, ["C, 1"] = -9, ["1, 2"] = -8, ["2*"] = -8, ["1-4"] = -6, ["10"] = 0, ["12"] = 0, ["9"] = -1}) do
		hero["traits.reach"] = reach
		assert(modify(rangeRoll("yard"), foe) == penalty, "Reach " .. reach)
		assert(modify(rangeRoll("table"), foe) == -4, "the table ignores Reach " .. reach)
	end
	hero["traits.reach"] = nil
	assert(ActionRanged.getYardsBetween(hero, foe) == 10)
	local getYardsBetween = ActionRanged.getYardsBetween
	ActionRanged.getYardsBetween = function() return 3.0000001, 3 end
	assert(modify(rangeRoll("yard"), foe) == -3)
	ActionRanged.getYardsBetween = getYardsBetween

	-- Straight distance for -1/Yard, effective range for the table (B407)
	placeFoe(6, 44)
	assert(modify(rangeRoll("yard"), foe) == -45 and modify(rangeRoll("table"), foe) == -8)
	placeFoe(6, -44)
	assert(modify(rangeRoll("yard"), foe) == -45 and modify(rangeRoll("table"), foe) == -1)

	placeFoe(9)
	for units,expected in pairs({yd = {-9, -4}, [""] = {-9, -4}, ft = {-3, -1}, m = {-10, -4}, ly = {0, 0}}) do
		Image.getDistanceSuffix = function() return units end
		assert(modify(rangeRoll("yard"), foe) == expected[1] and modify(rangeRoll("table"), foe) == expected[2], units)
	end
	Image.getDistanceSuffix, hero["traits.reach"] = function() return "ft" end, "1"
	assert(modify(rangeRoll("yard"), foe) == -2, "Reach is in yards, not in the units of the map")
	hero["traits.reach"] = nil
	Image.getDistanceSuffix = function() return "yd" end
	local getToken = ActorManager.getToken
	ActorManager.getToken = function(actor)
		local token = getToken(actor)
		if actor == foe then token.getContainerNode = function() return "another map" end end
		return token
	end
	assert(modify(rangeRoll("yard"), foe) == 0 and modify(rangeRoll("table"), foe) == 0)
end)

case("Treat Metres as Yards for Range changes every range penalty on a metric map and nothing else", function()
	local pointer, metric
	OptionsManager.getOption = function() return "on" end
	OptionsManager.isOption = function(key, value) return key == "METREYARD" and value == (metric and "on" or "off") end
	-- The penalty of -1/Yard and the table on an ability roll. A ranged attack and the map pointer agree with the table.
	local function penalties(units, distance, height)
		pointer = placeFoe(distance, height)
		Image.getDistanceSuffix = function() return units end
		mapImage.getDistanceSuffix = Image.getDistanceSuffix
		local yard, tabled = modify(rangeRoll("yard"), foe), modify(rangeRoll("table"), foe)
		local attack = {nMod=0, sDesc="Bow"}
		ActionRanged.applyRangeModifier(hero, foe, attack)
		assert(attack.nMod == tabled, units .. ": the attack takes " .. attack.nMod)
		local text = pointer("arrow", 0, distance)
		assert(text:match(units .. " %((%-?%d+)%)$") == (ActionRanged.getYardsPerUnit(units) and tostring(tabled) or nil), text)
		return yard, tabled, text
	end
	-- units, distance, height, then both penalties with the option off and on
	for _,row in ipairs({
		{"m", 1, nil, -2, 0, -1, 0}, {"m", 10, nil, -11, -5, -10, -4}, {"M", 10, nil, -11, -5, -10, -4}, {"m", 6, 44, -49, -9, -45, -8},
		{"km", 10, nil, -10937, -23, -10000, -22},
		{"yd", 10, nil, -10, -4, -10, -4}, {"", 10, nil, -10, -4, -10, -4}, {"ft", 10, nil, -4, -2, -4, -2}, {"mi", 1, nil, -1760, -18, -1760, -18},
		{"nmi", 1, nil, -2026, -19, -2026, -19}, {"ly", 10, nil, 0, 0, 0, 0},
	}) do
		local units, distance, height = row[1], row[2], row[3]
		local shown
		for i,on in ipairs({false, true, false}) do
			metric = on
			local yard, tabled, text = penalties(units, distance, height)
			local first = on and 6 or 4
			assert(yard == row[first] and tabled == row[first + 1], string.format("%d %s, %s: %d and %d", distance, units, tostring(on), yard, tabled))
			text = text:gsub(" %(.*", "")
			assert(i == 1 or text == shown, "the option changed the distance shown")
			shown = text
		end
	end

	placeFoe(1)
	Image.getDistanceSuffix, hero["traits.reach"] = function() return "m" end, "1"
	metric = false
	assert(modify(rangeRoll("yard"), foe) == -1)
	metric = true
	assert(modify(rangeRoll("yard"), foe) == 0, "Reach 1 covers a metre")
	hero["traits.reach"] = nil
end)

case("Range leaves relative skill rolls, opposing rolls and disabled rolls alone", function()
	placeFoe(5)
	local relative = ActionAbility.getRoll("RELATIVE SKILL", "Traps [IQ+1]", 12)
	assert(modify(relative, foe) == 0)
	local opposing = rangeRoll("yard")
	opposing.sGurpsContest = "contest"
	assert(modify(opposing, foe) == 0)
	put(hero, "SPELL: disabled; REACH: +1; COST: 1 fp on use")
	local roll = rangeRoll("yard")
	assert(modify(roll, foe) == 0 and roll.bDisabled and not roll.sGurpsEffectUse)
end)

case("REACH changes the reach that -1/Yard starts from", function()
	for _,row in ipairs({
		-- effect, Reach on the sheet, then the penalty of a spell, of Hypnotism as a skill and of a skill named Staff
		{"Staff; REACH(spell): +2", "C", -8, -10, -10}, {"REACH: +2", "C", -8, -8, -8}, {'REACH("Hypnotism"): +2', "C", -8, -8, -10},
		{'REACH(spell,"Staff"): +2', "C", -8, -10, -8}, {"REACH: +2; REACH(spell): +1", "C, 1", -6, -7, -7}, {"REACH: x2", "1-4", -2, -2, -2},
		{"REACH: /2", "1-4", -8, -8, -8}, {"REACH: =3", "1-4", -7, -7, -7}, {"REACH: -9", "1-4", -10, -10, -10}, {"REACH(melee): +2", "C", -10, -10, -10},
		{"REACH: +2 IF Prone", "C", -10, -10, -10}, {"REACH: +2 IF !Prone", "C", -8, -8, -8}, {"REACH: +12", "C", 0, 0, 0},
	}) do
		placeFoe(10)
		put(hero, row[1])
		hero["traits.reach"] = row[2]
		local got = {modify(rangeRoll("yard"), foe), modify(rangeRoll("yard", "SKILL"), foe), modify(rangeRoll("yard", "SKILL", "Staff"), foe)}
		for i = 1, 3 do assert(got[i] == row[i + 2], string.format("%s, roll %d: %d", row[1], i, got[i])) end
		assert(modify(rangeRoll("table"), foe) == -4)
	end
	placeFoe(10)
	put(hero, "REACH: +2", {targets={{noderef="other"}}})
	assert(modify(rangeRoll("yard"), foe) == -10)
	hero.effects = {}
	put(hero, "REACH: +2", {targets={{noderef="foe"}}})
	assert(modify(rangeRoll("yard"), foe) == -8)
	hero.effects[1].isactive = 0
	assert(modify(rangeRoll("yard"), foe) == -10)
	hero["traits.reach"] = nil
end)

case("a roll spends REACH only when it changes the range penalty", function()
	local function cast(mode, kind, preview)
		local roll = rangeRoll(mode, kind)
		roll.bPreview = preview
		modify(roll, foe)
		return roll
	end
	placeFoe(10)
	put(hero, "Staff; REACH(spell): +2; COST: 1 fp on use", {apply="roll"})
	assert(cast("yard", "SPELL", true).nMod == -8)
	for _,row in ipairs({{"table", "SPELL"}, {"", "SPELL"}, {"yard", "SKILL"}}) do
		ActionsManagerGURPS4e.commitRollUses(cast(unpack(row)))
	end
	hero["traits.reach"] = "10"
	ActionsManagerGURPS4e.commitRollUses(cast("yard"))
	hero["traits.reach"] = nil
	local held = cast("yard")
	assert(held.nMod == -8 and cast("yard").nMod == -10, "a second roll in the air shared the effect")
	ActionsManagerGURPS4e.discardRollUses(held.sGurpsEffectUse)
	check("HP 12 FP 10")
	assert(#hero.effects == 1)
	held = cast("yard")
	ActionsManagerGURPS4e.commitRollUses(held)
	assert(held.nMod == -8 and #hero.effects == 0)
	check("HP 12 FP 9")

	-- A selected combatant counts for the effect's costs as one the roll is dropped on does
	for _,row in ipairs({{"A; IFT: FACTION(foe); REACH: +2; COST: 1 fp on use"}, {"A; REACH: +2; COST(spell): 1 fp on use", {targets={{noderef="foe"}}}}}) do
		placeFoe(10)
		foe.friendfoe = "foe"
		ModifierStack = {getTargeting = function() return true end}
		TargetingManager = {getFullTargets = function() return {foe} end}
		put(hero, row[1], row[2])
		held = rangeRoll("")
		ActionAbility.modRoll(hero, nil, held)
		assert(not held.sGurpsEffectUse, "an effect for one target was used without Range")
		held = rangeRoll("yard")
		ActionAbility.modRoll(hero, nil, held)
		assert(held.nMod == -8, row[1])
		ActionsManagerGURPS4e.commitRollUses(held)
		check("HP 12 FP 9")
	end

	-- One effect that changes the score and the reach is one use
	placeFoe(10)
	put(hero, "Focus; SPELL: +1; REACH: +2; COST: 1 fp on use")
	held = cast("yard")
	assert(held.nMod == -7)
	ActionsManagerGURPS4e.commitRollUses(held)
	check("HP 12 FP 9")
end)

case("with one roll per target, each spends its own REACH use and a One Roll effect helps only the first", function()
	reset()
	ModifierStack = {getTargeting = function() return true end}
	TargetingManager = {getFullTargets = function() return {foe, other} end}
	placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=10, space=1}, {actor=other, x=6, space=1})
	local function cast()
		local rolls = {rangeRoll("yard")}
		AbilitySequenceManager.splitByTarget(hero, rolls, {})
		assert(#rolls == 2 and rolls[1].sGurpsOpponent == "foe" and rolls[2].sGurpsOpponent == "other")
		for _,roll in ipairs(rolls) do ActionAbility.modRoll(hero, nil, roll) end
		return unpack(rolls)
	end
	local effect = "Staff; REACH(spell): +2; COST: 1 fp on use"
	put(hero, effect, {apply="roll"})
	local first, second = cast()
	assert(first.nMod == -8 and second.nMod == -6)
	ActionsManagerGURPS4e.discardRollUses(first.sGurpsEffectUse)
	ActionsManagerGURPS4e.commitRollUses(second)
	assert(#hero.effects == 1, "a cancelled roll spent the effect")
	first, second = cast()
	assert(first.nMod == -8 and second.nMod == -6)
	ActionsManagerGURPS4e.commitRollUses(first)
	ActionsManagerGURPS4e.commitRollUses(second)
	assert(#hero.effects == 0)
	check("HP 12 FP 9")

	put(hero, effect)
	first, second = cast()
	assert(first.nMod == -8 and second.nMod == -4)
	ActionsManagerGURPS4e.commitRollUses(first)
	ActionsManagerGURPS4e.commitRollUses(second)
	check("HP 12 FP 7")
	assert(#hero.effects == 1)

	-- An effect aimed at the second target helps that roll alone
	reset()
	put(hero, "REACH: +2", {targets={{noderef="other"}}})
	first, second = cast()
	assert(first.nMod == -10 and second.nMod == -4)
end)

case("one roll for all targets applies REACH to each of them and spends it once", function()
	local function place(near)
		reset()
		hero["traits.reach"] = nil
		placeTokens({actor=hero, x=0, space=1}, {actor=foe, x=near or 10, space=1}, {actor=other, x=6, space=1})
	end
	local function cast(preview, paths)
		local roll = rangeRoll("yard")
		roll.bGurpsShared, roll.sGurpsRangeTargets, roll.bPreview = true, paths or "foe|other", preview
		ActionAbility.modRoll(hero, nil, roll)
		assert(roll.nMod == 0 and not roll.sDesc:find("Range", 1, true))
		return roll
	end
	-- Each range penalty with the effect, then what the roll costs
	for _,row in ipairs({
		{10, "Staff; REACH(spell): +2; COST: 1 fp on use", "-8|-4", 1}, {2, "Staff; REACH(spell): +2; COST: 1 fp on use", "0|-4", 1},
		{10, "Staff; REACH(melee): +2; COST: 1 fp on use", "-10|-6", 0}, {10, "IFT: FACTION(foe); REACH: +2; COST: 1 fp on use", "-10|-6", 0},
		{10, "REACH: +2; COST: 1 fp on use", "-10|-6", 0, {targets={{noderef="foe"}}}}, {10, "REACH: +2; COST: 1 fp on use", "-10|-6", 0, {targets={{noderef="foe"}, {noderef="other"}}}},
	}) do
		place(row[1])
		foe.friendfoe, other.friendfoe = "foe", "foe"
		put(hero, row[2], row[5])
		assert(cast(true).sGurpsRangeMods == row[3])
		local roll = cast()
		assert(roll.sGurpsRangeMods == row[3], row[2] .. ": " .. roll.sGurpsRangeMods)
		ActionsManagerGURPS4e.commitRollUses(roll)
		check("HP 12 FP " .. 10 - row[4])
	end

	-- One target left is still a shared roll
	place()
	put(hero, "Staff; REACH(spell): +2")
	put(hero, "Vow; COST(spell): 1 fp on use", {targets={{noderef="foe"}}})
	local resolve = ActorManager.resolveActor
	ActorManager.resolveActor = function(v) return v ~= "gone" and resolve(v) or nil end
	local left = cast(false, "foe|gone")
	ActorManager.resolveActor = resolve
	assert(left.sGurpsRangeMods == "-8|0")
	ActionsManagerGURPS4e.commitRollUses(left)
	check("HP 12 FP 10")

	-- The caster needs no range, and one target that the effect helps is enough to use it
	place(2)
	put(hero, "Staff; REACH(spell): +2; COST: 1 fp on use")
	local mixed = cast(false, "other|foe|hero")
	assert(mixed.sGurpsRangeMods == "-4|0|0", mixed.sGurpsRangeMods)
	ActionsManagerGURPS4e.commitRollUses(mixed)
	check("HP 12 FP 9")

	-- A One Roll effect helps every target, once, and only a roll that lands spends it
	place()
	put(hero, "Staff; REACH(spell): +2; COST: 1 fp on use", {apply="roll"})
	local held = cast()
	assert(held.sGurpsRangeMods == "-8|-4" and cast().sGurpsRangeMods == "-10|-6", "a second roll in the air shared the effect")
	ActionsManagerGURPS4e.discardRollUses(held.sGurpsEffectUse)
	assert(#hero.effects == 1)
	held = cast()
	ActionsManagerGURPS4e.commitRollUses(held)
	assert(held.sGurpsRangeMods == "-8|-4" and #hero.effects == 0)
	check("HP 12 FP 9")
end)

case("the Reach tooltip gives the Reach after effects and leaves the field alone", function()
	reset()
	local tooltip
	field_reach.window = {getDatabaseNode = function() return hero end}
	field_reach.setTooltipText = function(text) tooltip = text end
	ActorManagerGURPS4e.resolveActor = function(v) return v end
	Interface.getString = function(key) return key == "gurps_tooltip_reach" and "%s" or key end
	for _,row in ipairs({{"C, 1", nil, "1"}, {"C, 1", "REACH: +2", "3"}, {"C", "REACH(spell): +2", "C"}, {"C", "REACH(melee): +1", "1"}, {"1", "REACH: -1", "C"}}) do
		hero.effects = {}
		if row[2] then put(hero, row[2], {apply="roll"}) end
		hero["traits.reach"] = row[1]
		field_reach.onHover(true)
		assert(tooltip == row[3] and hero["traits.reach"] == row[1] and #hero.effects == (row[2] and 1 or 0), tooltip)
	end
	hero["traits.reach"] = nil
end)
