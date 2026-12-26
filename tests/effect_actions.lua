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
	if kind == "effectdice" then
		table.insert(thrown, {rolls[1], target})
	else
		table.insert(hits, {rolls[1], target})
	end
end
Comm = {deliverOOBMessage=function(msg) table.insert(sent, msg) end}
local copyDeep = UtilityManager.copyDeep
UtilityManager.copyDeep = function(v) return type(v) == "table" and v.path and v or copyDeep(v) end
EffectVarManager.type = function(n) return type(n) == "table" and "databasenode" or type(n) end
EffectManager.type = EffectVarManager.type
EffectManager.isDelayedUpdate = function() return false end
EffectManager.message = function(text, _, private) table.insert(chat, (private and "private " or "") .. text) end
EffectQueryManager.onInit()
EffectVarManager.onInit()
GameManager.setFunction("onEffectPreAdd", EffectManager.onEffectPreAddDefault)
local g = EffectManagerGURPS4e
g.onInit()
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
	{"Shield; COST: 2 fp", "HP 12 FP 8"}, {"Shield; cost(self): 2 fp; COST: 1 hp on ADD", "HP 11 FP 10"}, {"COST: 2 fp on turn", "HP 12 FP 10"},
	{'Shield; COST: 5 "power stone"', "HP 12 FP 10", 0}, {'COST: 7 "Power Stone" then fp', "HP 12 FP 8", 0}, {"COST: 15 fp then hp", "HP 7 FP 0"},
	{"COST: 15 fp", "HP 12 FP -5"}, {'COST: 6 "Power Stone"', "HP 12 FP 10"}, {'COST: 1 "Focus"', "HP 12 FP 10", 5, 1}, {'COST: 2 "Focus"', "HP 12 FP 10"},
	{'COST: 2 fp; COST: 6 "Power Stone"', "HP 12 FP 10"}, {'GAIN: 20 "Power Stone"', "HP 12 FP 10", 10}, {'GAIN: 20 "Focus"', "HP 12 FP 10", 5, 22},
	{'GAIN: 5 "Power Stone"; COST: 5 "Power Stone"', "HP 12 FP 10"}, {'COST: 1 "Ki"', "HP 12 FP 10"}, {'COST: 1 "Mana" then fp', "HP 12 FP 9"}, {'GAIN: 1 "Mana"', "HP 12 FP 10"},
	{"COST: 0 fp", "HP 12 FP 10"}, {"COST: 2 fp IF Prone", "HP 12 FP 10"}, {"COST: 2 fp IF !Prone", "HP 12 FP 8"}, {"IF: Prone; COST: 2 fp", "HP 12 FP 10"}, {"COST: [IQ/2] fp", "HP 12 FP 10"},
	{"COST: 2 fp on end", "HP 12 FP 10"}, {"DEF: +2; AFTER; COST: 2 fp", "HP 12 FP 10"},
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

reset()
add(hero, "Fire; TAKEDMG: 1d-1 burn on turn; TAKEDMG: 6d cr ex on expire; COST: 1 fp on turn; COST: 3 fp on expire", {targets={{noderef="foe"}}})
assert(#hits == 0)
EffectOngoingManager.applyOngoingEffects(hero)
assert(#hits == 1 and hits[1][2] == hero and hits[1][1].sDamageType == "burn" and hits[1][1].sWeapon == "Fire")
check("HP 12 FP 9")
hero.effects[1].isactive = 2
EffectOngoingManager.applyOngoingEffects(hero)
assert(#hits == 1 and hero.effects[1].isactive == 1)
DB.setValue(hero.effects[1], "isactive", "number", 0)
EffectOngoingManager.applyOngoingEffects(hero)
EffectManager.expireEffectByNode(hero, hero.effects[1])
check("HP 12 FP 9")
assert(#hits == 1 and #hero.effects == 0, "a switched-off effect does nothing")
add(hero, "Fire; TAKEDMG: 1d-1 burn on turn; TAKEDMG: 6d cr ex on expire; COST: 3 fp on expire")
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
add(hero, "Odd; ATK(mele): +2; DEF: +1; COST: 1 fp on end; a note")
add(foe, "Hidden; DR(torso: 3", {isgmonly=1})
add(hero, "Fine; ATK(melee): +2; FPCOST: 1")
assert(#chat == 2 and select(2, chat[1]:gsub("\n", "")) == 1 and chat[2]:match("^private "), table.concat(chat, "|"))
print("PASS adding an effect reports its mistakes once, with the effect's own privacy")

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
local fog = put(everyone, "Burning Fog; TAKEDMG: 1 burn on turn IF !Prone; COST: 1 fp on turn; COST: 5 fp; COST: 5 fp on expire")
put(foe, "Prone")
other.hidden = true
for _,actor in ipairs({hero, foe}) do
	EffectOngoingManager.applyOngoingEffects(actor)
end
assert(#hits == 1 and hits[1][2] == hero and pools(hero) == "HP 12 FP 9" and pools(foe) == "HP 12 FP 9" and pools(other) == "HP 12 FP 10")
EffectOngoingManager.applyOngoingEffects(other)
assert(#hits == 2 and hits[2][2] == other and hits[2][1].bPrivateResult and not hits[1][1].bPrivateResult, "a hidden combatant's damage stays hidden")
fog.isactive = 0
EffectOngoingManager.applyOngoingEffects(hero)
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
		local roll = {sType="injuryroll", sKind=kind, sTargetDesc="HT", sLocation="", nTarget=12, nMod=0}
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
	{"HT: +1; COST: 1 fp on use", {injury("knockdown"), injury("death"), injury("consciousness")}, 10}, {"COST(ht,!stun): 1 fp on use", {injury("knockdown"), injury("stun"), test("ATTRIBUTE", "HT")}, 9},
	{"HT: +1; COST: 1 fp on use", {injury("stun")}, 9}, {"COST(!self): 1 fp on use", {attack}, 9}, {"COST(self): 1 fp on use", {attack}, 10},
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
local listed = put(hero, "ATK: +2; COST: 1 fp on use; COST(attack): 1 fp on use", {targets={{noderef="other"}}})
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

reset()
local twice = put(hero, "Twice; DEF: +2", {apply="twiceperround", remaininguses=2})
held = prepare()
late = prepare()
assert(held.nMod == 2 and late.nMod == 2 and prepare().nMod == 0)
drop(held)
ActionsManagerGURPS4e.commitRollUses(late)
for _,msg in ipairs(sent) do
	if msg.type == EffectManager.OOB_MSGTYPE_EFFECT_ADD_USE then EffectManager.handleAddUseEffect(msg) end
end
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

case("a rejected part spends no use and never charges its bearer", function()
	reset()
	local previous = GameManager.getFunction("onEffectCheckCompFilter")
	GameManager.setFunction("onEffectCheckCompFilter", function(comp, data)
		return previous(comp, data) and comp.mod ~= 2
	end)
	local ward = put(hero, "Ward; DEF: +2; COST: 1 fp on use", {apply="roll"})
	local roll = prepare()
	assert(roll.nMod == 0 and not roll.sGurpsEffectUse)
	ActionsManagerGURPS4e.commitRollUses(roll)
	check("HP 12 FP 10")
	assert(EffectQueryManagerGURPS4e.getEffectModifier(hero, "DEF", {}, foe) == 0 and hero.effects[1] == ward)
	local each = put(hero, "Focus; DEF: +2; DEF: +1", {apply="single"})
	assert(EffectQueryManagerGURPS4e.getEffectAmounts(hero, "DEF", {}, foe).nAdd == 1)
	assert(each.label == "Focus; DEF: +2" and hero.effects[1] == ward)
end)

case("private duplicate notices preserve the visibility chosen by another pre-add handler", function()
	reset()
	ActorCommonManager.getEffectsConditionImmunities = function(...)
		return GameManager.callFunction("onActorEffectConditionImmune", ...)
	end
	put(hero, "Ward", {isgmonly=1, targets={{noderef="foe"}}})
	GameManager.setFunction("onEffectAddLegacy", function(r) r.nGMOnly = 1 end)
	local incoming = {sName="Ward", nGMOnly=0}
	assert(GameManager.callFunction("onEffectPreAdd", hero, incoming) and incoming.nGMOnly == 1)
	GameManager.setFunction("onEffectAddLegacy", nil)
	local duplicate = {sName="Ward", sTargets="foe", nGMOnly=0}
	assert(not GameManager.callFunction("onEffectPreAdd", hero, duplicate))
	assert(duplicate.nGMOnly == 0 and chat[1]:match("^private "))
	chat = {}
	GameManager.setFunction("onEffectAddLegacy", function()
		for _,actor in ipairs({hero, {path=hero.path}, foe}) do EffectManager.message("notice", actor) end
		EffectManager.message("notice")
	end)
	assert(not GameManager.callFunction("onEffectPreAdd", hero, duplicate) and #chat == 5)
	for _,text in ipairs(chat) do assert(text:match("^private "), text) end
	chat = {}
	GameManager.setFunction("onEffectAddLegacy", function() error("failed add") end)
	assert(not pcall(GameManager.callFunction, "onEffectPreAdd", hero, duplicate))
	EffectManager.message("public", hero)
	assert(duplicate.nGMOnly == 0 and #chat == 1 and chat[1] == "public")
end)

case("a pre-add handler can make a notice private without changing the next add", function()
	reset()
	ActorCommonManager.getEffectsConditionImmunities = function() return {} end
	GameManager.setFunction("onEffectAddLegacy", function(r)
		if r.sName == "Outer" then
			r.nGMOnly = 1
			EffectManager.message("first")
			assert(GameManager.callFunction("onEffectPreAdd", foe, {sName="Inner"}))
			EffectManager.message("second", hero, false)
		else
			EffectManager.message("inner", foe)
		end
	end)
	local incoming = {sName="Outer", nGMOnly=0}
	assert(GameManager.callFunction("onEffectPreAdd", hero, incoming) and incoming.nGMOnly == 1)
	EffectManager.message("after")
	assert(table.concat(chat, "|") == "private first|inner|private second|after", table.concat(chat, "|"))
end)

case("duplicate notices stay private before and after a pre-add handler renames the effect", function()
	reset()
	put(hero, "Ward", {isgmonly=1})
	GameManager.setFunction("onEffectAddLegacy", function(r) r.sName = "Ward" end)
	local incoming = {sName="Alias", nGMOnly=0}
	assert(not GameManager.callFunction("onEffectPreAdd", hero, incoming))
	assert(incoming.nGMOnly == 0 and chat[1]:match("^private "), chat[1])
	GameManager.setFunction("onEffectAddLegacy", function(r)
		r.sName = "Public"
		EffectManager.message("renamed")
	end)
	ActorCommonManager.getEffectsConditionImmunities = function() return {} end
	assert(GameManager.callFunction("onEffectPreAdd", hero, incoming))
	assert(chat[2] == "private renamed" and incoming.nGMOnly == 0)
end)

case("an extension condition can share a name with a CoreRPG check", function()
	reset()
	ActionCore.addCondition("Name (Guard)")
	g.onTabletopInit()
	put(hero, "Name (Guard)")
	put(hero, "IF: name (guard); ATK: +1")
	put(hero, "ATK: +2 IF NAME(Guard)")
	local function bonus()
		return EffectQueryManagerGURPS4e.getEffectAmounts(hero, "ATK", {}, foe, {bIgnoreExpire=true}).nAdd
	end
	assert(bonus() == 1)
	hero.name = "City Guard"
	assert(bonus() == 3)
	local key, name, inverted = EffectQueryManager.checkConditionParse("!Name (Guard)")
	assert(key == "CONDITION" and name:lower() == "name (guard)" and inverted)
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
	change("attributes.hitpoints", {name="attributes", parent=hero}, "hitpoints", 10, 3)
	assert(displayed[2].node == fair)
	Session.IsHost = false
	local attributes = {name="attributes", parent=sheet}
	change("charsheet.*.attributes.hitpoints", attributes, "hitpoints", 12, 1)
	change("charsheet.*.attributes.injury", attributes, "injury", 0, 0)
	assert(#hero.effects == 3)
end)
