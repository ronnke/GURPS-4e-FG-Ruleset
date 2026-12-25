-- Effect text read by the real query code, with every roll type built by its own action manager.
Session = { IsHost = true, UserName = "" }
local function identity(x) return x end
local nodes, sheetNodes, handlers = {}, {}, {}

local function record(path, fields, parent)
	local node = fields or {}
	node.path, node.parent = path, parent
	sheetNodes[path] = node
	return node
end
local bearer = record("pc", {["attributes.strength"]=14, ["attributes.dexterity"]=13, ["attributes.intelligence"]=10,
	["attributes.health"]=12, ["attributes.will"]=13, ["attributes.perception"]=11, ["attributes.basicmove"]="6"})
local other = record("npc", {["attributes.dexterity"]=11})
bearer["abilities.skilllist"] = {{name="Karate", level=15}, {name="Stealth", level=12}}
for _,weapon in ipairs({{"sword", "Broadsword", "Swung"}, {"pistol", "Auto Pistol, 9mm", "Aimed"}, {"kick", "Kick", "Brawling"}}) do
	record("pc." .. weapon[1] .. ".mode", {name=weapon[3], level=12}, record("pc." .. weapon[1], {name=weapon[2]}, bearer))
end

DB = {
	getValue = function(n, k, d) if n and n[k] ~= nil then return n[k] end return d end,
	setValue = function(n, k, _, v) n[k] = v end,
	getPath = function(n) return n and n.path or "" end, getName = function() return "" end,
	getParent = function(n) return n and n.parent end,
	getChild = function(n) return n and n.parent end,
	getChildList = function(n, k) return n and n[k] or {} end,
	getChildCount = function(n, k) return #(n and n[k] or {}) end,
	findNode = function(s) return sheetNodes[s] end,
	addHandler = function() end,
}
ActorManager = {resolveActor=identity, getCreatureNode=identity, getCTNode=identity, isPC=function(a) return a == bearer end,
	isEqual=function(a, b) return a == b end, getCTNodeName=function(a) return a and a.path or "" end,
	getCreatureNodeName=function(a) return a and a.path or "" end, resolveDisplayName=function(a) return a.path end,
	getDisplayName=function(a) return a.path end, isRecordType=function() return false end, isFaction=function() return false end}
ActorCommonManager = {getBonus=function() return 0 end, getEffectsBonus=function() return 0 end}
OptionsManager = {isOption=function() return false end, registerOptionData=function() end, registerCallback=function() end}
Interface = {getString=function(s) return s end}
CombatManager.isCTHidden = function() return false end
CombatManagerGURPS4e.getAttackSizeModifier = function() return 0 end
ActorEffectManager.getCombatantEffectNodes = function(a) return nodes[a] or {} end
ActorEffectManager.getEffectsData = function(a)
	local data = {}
	for _,n in ipairs(nodes[a] or {}) do
		if (n.isactive or 1) ~= 0 then
			table.insert(data, {node=n, sLabel=n.label, nActive=n.isactive or 1})
		end
	end
	return data
end
EffectManager.message = function() end
EffectVarManager.type = function(n) return type(n) == "table" and "databasenode" or type(n) end
EffectQueryManager.onInit()
EffectVarManager.onInit()
local g = EffectManagerGURPS4e
g.onInit()
ActionAbility.onInit()

local function effect(label, fields)
	local node = fields or {}
	node.path, node.label, node.isactive = node.path or "effect", label, node.isactive or 1
	return node
end

--
-- Every roll an effect can change
--

local function checkResult(roll)
	return roll.bDisabled and "disabled" or tostring(roll.nTarget) .. (roll.nMod ~= 0 and string.format("%+d", roll.nMod) or "")
end
local function ability(kind, name, attribute, resistance)
	return function(a, b)
		local roll = ActionAbility.getRoll(kind, name, 12, nil, attribute)
		roll.bResistance, roll.bPreview = resistance, true
		ActionAbility.applyEffects(a, b, roll)
		return checkResult(roll)
	end
end
local function injury(kind, attribute, location)
	return function(a)
		local roll = {sKind=kind, sTargetDesc=attribute, sLocation=location or "", nTarget=12, nMod=0, bPreview=true}
		ActionInjury.modRoll(a, nil, roll)
		return checkResult(roll)
	end
end
local function attack(node, kind)
	return function(a, b)
		local roll = {sNode="pc." .. node .. ".mode", nTarget=12, nMod=0, bPreview=true}
		ActionsManagerGURPS4e.applyAttackEffects(a, b, roll, kind)
		return checkResult(roll)
	end
end
local function defense(kind, weapon, mode, skill, flags)
	return function(a, b)
		local roll = {sType=kind, sWeapon=weapon, sMode=mode, sSkill=skill, sParryFlags=flags, nTarget=9, nMod=0, bPreview=true}
		ActionDefense.modRoll(a, b, roll)
		return checkResult(roll)
	end
end
local function damage(kind, weapon, mode, types)
	return function(a, b)
		local roll = {aDice={}, nMod=10, sAttackType=kind, sWeapon=weapon, sMode=mode, sDamageType=types, bPreview=true}
		ActionDamage.applyDamageEffects(a, b, roll)
		return roll.bDisabled and "disabled" or string.format("%s%s%s", roll.nMod, #roll.aDice > 0 and "+" .. #roll.aDice .. "d" or "", roll.sMultiplier or "")
	end
end
local function amountText(amounts)
	local dice = 0
	for _,comp in ipairs(amounts and amounts.tAdd or {}) do
		dice = dice + #comp.dice
	end
	return amounts and (amounts.nCount > 0) and string.format("%+g*%g+%dd", amounts.nAdd, amounts.nMult, dice) or ""
end
local function hit(types, location, kind, weapon, mode)
	return function(a, b)
		local t = InjuryManager.getTakenEffects(b, a, types, location, {sAttackType=kind, sWeapon=weapon, sMode=mode})
		return t.bImmune and "immune" or string.format("%g/%g/%g/%s/%s", t.nDR, t.nVuln, t.nReduce, amountText(t.tDamage), amountText(t.tInjury))
	end
end
DiceRollManager.addRollDamageDice = function(_, roll, dice)
	for _,die in ipairs(dice) do
		table.insert(roll.aDice, die)
	end
end

local rolls = {
	{"ST", ability("ATTRIBUTE", "ST")}, {"DX", ability("ATTRIBUTE", "DX")}, {"IQ", ability("ATTRIBUTE", "IQ")},
	{"HT", ability("ATTRIBUTE", "HT")}, {"Will", ability("ATTRIBUTE", "Will", nil, false)}, {"Per", ability("ATTRIBUTE", "Per")},
	{"resist Will", ability("ATTRIBUTE", "Will", nil, true)}, {"resist IQ", ability("ATTRIBUTE", "IQ", nil, true)},
	{"Stealth", ability("SKILL", "Stealth", "DX")}, {"Karate", ability("SKILL", "Karate", "DX")}, {"Guns", ability("SKILL", "Guns (Pistol, Rifle)", "DX")},
	{"Traps", ability("SKILL", "Traps", "IQ")}, {"Observation", ability("SKILL", "Observation", "Per")}, {"Swimming", ability("SKILL", "Swimming", "HT")},
	{"Disarming", ability("SKILL", "Disarming", "Tech")}, {"NPC ability", ability("ABILITY", "Climbing")},
	{"Light", ability("SPELL", "Light", "IQ")}, {"Innate Attack", ability("POWER", "Innate Attack", "Will")}, {"Other", ability("OTHER", "Luck")},
	{"knockdown", injury("knockdown", "HT", "Torso")}, {"consciousness", injury("consciousness", "HT")}, {"death", injury("death", "HT")},
	{"stun", injury("stun", "HT")}, {"mental stun", injury("mentalstun", "IQ")}, {"mental stun Will", injury("mentalstun", "Will")},
	{"sword attack", attack("sword", "melee")}, {"kick attack", attack("kick", "melee")}, {"pistol attack", attack("pistol", "ranged")},
	{"dodge", defense("dodge")}, {"block", defense("block")}, {"parry", defense("parry")},
	{"sword parry", defense("parry", "Broadsword", "Swung", "Broadsword")}, {"rapier parry", defense("parry", "Rapier", "Thrust", "Rapier", "F")},
	{"karate parry", defense("parry", "Punch", "", "Karate")},
	{"reaction", function(a, b)
		local roll = {nMod=0, bPreview=true}
		ActionReaction.modRoll(a, b, roll)
		return roll.nMod .. (roll.sDiceWork or "") .. (roll.bDisabled and "disabled" or "")
	end},
	{"initiative", function(a)
		local roll = {nMod=0, bPreview=true}
		ActionInitiative.modRoll(a, nil, roll)
		return roll.nMod .. (roll.sDiceWork or "")
	end},
	{"Move", function(a) return (g.getEffectMove(a, "6")) end},
	{"sword damage", damage("melee", "Broadsword", "Swung", "cut")}, {"pistol damage", damage("ranged", "Auto Pistol, 9mm", "Aimed", "pi")},
	{"fire damage", damage(nil, "Flame", nil, "burn")},
	{"cut torso", hit("cut", "Torso", "melee", "Broadsword", "Swung")}, {"silver torso", hit("cut silver", "Torso", "melee")},
	{"pi skull", hit("pi", "Skull", "ranged", "Auto Pistol, 9mm", "Aimed")}, {"imp torso", hit("imp", "Torso", "ranged")},
	{"cut arm", hit("cut", "Arm", "melee")}, {"burn", hit("burn", "Torso")}, {"tox", hit("tox", "")}, {"fall", hit("cr", "Leg")},
}

local sets = {
	{"attacks", {"sword attack", "kick attack", "pistol attack"}},
	{"defenses", {"dodge", "block", "parry", "sword parry", "rapier parry", "karate parry"}},
	{"DX skills", {"Stealth", "Karate", "Guns"}},
	{"abilities", {"DX skills", "Traps", "Observation", "Swimming", "Disarming", "NPC ability"}},
	{"attributes", {"ST", "DX", "IQ", "HT", "Will", "Per"}},
	{"injury rolls", {"knockdown", "consciousness", "death", "stun", "mental stun", "mental stun Will"}},
	{"dx* iq*", {"DX", "IQ", "Will", "Per", "DX skills", "Traps", "Observation", "Disarming", "NPC ability", "Light", "Innate Attack"}},
	{"hits", {"cut torso", "silver torso", "pi skull", "imp torso", "cut arm", "burn", "tox", "fall"}},
}

-- The bearer acts first, then the other combatant acts against the bearer, then the bearer acts on itself.
local passes = {{"", bearer, other}, {"vs ", other, bearer}, {"self ", bearer, bearer}}
local function getRolls(label)
	nodes = {[bearer]={effect("Kneeling", {path="posture"}), label and effect(label)}, [other]={effect("Undead", {path="undead"})}}
	local results = {}
	for _,pass in ipairs(passes) do
		for _,roll in ipairs(rolls) do
			results[pass[1] .. roll[1]] = roll[2](pass[2], pass[3])
		end
	end
	return results
end
local plain = getRolls()
local function addGroup(text, prefix, changed)
	for _,set in ipairs(sets) do
		local names, all = {}, true
		for _,name in ipairs(set[2]) do
			all = all and StringManager.contains(changed, name)
			names[name] = true
		end
		if all then
			local kept = {set[1]}
			for _,name in ipairs(changed) do
				if not names[name] then
					table.insert(kept, name)
				end
			end
			changed = kept
		end
	end
	table.insert(text, prefix .. table.concat(changed, ", "))
end
local function describe(label)
	local results, text = getRolls(label), {}
	for _,pass in ipairs(passes) do
		local order, groups = {}, {}
		for _,roll in ipairs(rolls) do
			local result = results[pass[1] .. roll[1]]
			-- A roll against itself is listed only when it differs from both sides taken alone.
			if (result ~= plain[pass[1] .. roll[1]]) and ((pass[1] ~= "self ") or ((result ~= results[roll[1]]) and (result ~= results["vs " .. roll[1]]))) then
				if not groups[result] then
					groups[result] = {}
					table.insert(order, result)
				end
				table.insert(groups[result], roll[1])
			end
		end
		for _,result in ipairs(order) do
			addGroup(text, pass[1] .. result .. ": ", groups[result])
		end
	end
	return table.concat(text, "; ")
end

--
-- Results recorded before the bracket form
--

local builtIn = {
	["Aim; ATK: +1 ranged; STACK"] = "12+1: pistol attack",
	["All Out Attack (Determined); DEF: disabled; ATK: +4 melee; ATK: +1 ranged"] = "12+4: sword attack, kick attack; 12+1: pistol attack; disabled: defenses",
	["All Out Attack (Double); DEF: disabled"] = "disabled: defenses",
	["All Out Attack (Strong); DEF: disabled; DMG: +2 melee"] = "disabled: defenses; 12: sword damage",
	["All Out Defense (Block); DEF: +2 block; ATK: disabled"] = "disabled: attacks; 9+2: block",
	["All Out Defense (Dodge); DEF: +2 dodge; ATK: disabled"] = "disabled: attacks; 9+2: dodge",
	["All Out Defense (Double); ATK: disabled"] = "disabled: attacks",
	["All Out Defense (Parry); DEF: +2 parry; ATK: disabled"] = "disabled: attacks; 9+2: parry, sword parry, rapier parry, karate parry",
	["Blinded; ATK: -10; DEF: -4"] = "12-10: attacks; 9-4: defenses",
	["Bound; MOVE: =0; DEF: =0"] = "0: defenses, Move",
	["Committed Attack (Determined); ATK: +2 melee; DEF: -2"] = "12+2: sword attack, kick attack; 9-2: defenses",
	["Committed Attack (Strong); DMG: +1 melee; DEF: -2"] = "9-2: defenses; 11: sword damage",
	["Cover (Full); @ATK: disabled"] = "vs disabled: attacks",
	["Cover (Heavy); @ATK: -4 ranged"] = "vs 12-4: pistol attack",
	["Cover (Light); @ATK: -2 ranged"] = "vs 12-2: pistol attack",
	["Cover (Medium); @ATK: -3 ranged"] = "vs 12-3: pistol attack",
	["Cover (Very Light); @ATK: -1 ranged"] = "vs 12-1: pistol attack",
	["Crawling; ATK: -4 melee; DEF: -3; @ATK: -2 ranged; MOVE: /3"] = "12-4: sword attack, kick attack; 9-3: defenses; 2: Move; vs 12-2: pistol attack",
	["Crouched; ATK: -2 melee; @ATK: -2 ranged; MOVE: /1.5"] = "12-2: sword attack, kick attack; 4: Move; vs 12-2: pistol attack",
	["Deceptive Attack; ATK: -2 melee; @DEF: -1; STACK"] = "12-2: sword attack, kick attack; vs 9-1: defenses",
	["Drunk; CHECK: -2 dx, iq, will, per, tech, ability, !resistance, !recovery; ATK: -2"] = "12-2: dx* iq*, attacks",
	["Feverish Defense; DEF: +2; FPCOST: 1"] = "9+2: defenses",
	["Grappled; CHECK: -4 dx; ATK: -4; MOVE: =0"] = "12-4: DX skills, attacks, DX; 0: Move",
	["Kneeling; ATK: -2 melee; DEF: -2; @ATK: -2 ranged; MOVE: /3"] = "12-2: sword attack, kick attack; 9-2: defenses; 2: Move; vs 12-2: pistol attack",
	["Mental Stun; RECOVER: Will; SKIPTURN; IF: !Physical Stun; DEF: -4"] = "9-4: defenses",
	["Mental Stun; SKIPTURN; IF: !Physical Stun; DEF: -4"] = "9-4: defenses",
	["Mighty Blow; DMG: +2 melee; FPCOST: 1"] = "12: sword damage",
	["Nauseated; CHECK: -2 !defense; DEF: -1"] = "12-2: injury rolls, attributes, abilities, attacks, resist Will, resist IQ, Light, Innate Attack, Other; 9-1: defenses",
	["Physical Stun; SKIPTURN; DEF: -4"] = "9-4: defenses",
	["Pinned; MOVE: =0; DEF: disabled"] = "disabled: defenses; 0: Move",
	["Prone; ATK: -4 melee; DEF: -3; @ATK: -2 ranged; MOVE: =1"] = "12-4: sword attack, kick attack; 9-3: defenses; 1: Move; vs 12-2: pistol attack",
	["Retreat; DEF: +3 dodge; DEF: +1 parry, block; DEF: +2 fencing, Boxing, Judo, Karate"] = "9+3: dodge, rapier parry, karate parry; 9+1: block, parry, sword parry",
	["Seated; ATK: -2 melee; DEF: -2; @ATK: -2 ranged; MOVE: =0"] = "12-2: sword attack, kick attack; 9-2: defenses; 0: Move; vs 12-2: pistol attack",
	["Shock; CHECK: -1 dx, iq, will, per, tech, ability, !resistance, !recovery; ATK: -1; STACK"] = "12-1: dx* iq*, attacks",
	["Spell On; SPELL: -1; STACK"] = "12-1: Light",
	["Supine; ATK: -4 melee; DEF: -3; @ATK: -2 ranged; MOVE: =1"] = "12-4: sword attack, kick attack; 9-3: defenses; 1: Move; vs 12-2: pistol attack",
	["Tipsy; CHECK: -1 dx, iq, will, per, tech, ability, !resistance, !recovery; ATK: -1"] = "12-1: dx* iq*, attacks",
}
local examples = {
	{"ATK: +2 melee", "12+2: sword attack, kick attack"},
	{"ATK: -2 melee, !Kick", "12-2: sword attack"},
	{"ATK: +1 Auto Pistol, 9mm", "12+1: pistol attack"},
	{"ATK: -2 !(Auto Pistol, 9mm)", "12-2: sword attack, kick attack"},
	{"ATK: 1 self", "self 12+1: attacks"},
	{"ATK: 2 !self", "12+2: attacks"},
	{"ATK: 2 ranged, !pistol", "12+2: pistol attack"},
	{"ATK: disabled ranged", "disabled: pistol attack"},
	{"ATK: +1 broadsword, swung", "12+1: sword attack"},
	{"CHECK: -2 !defense", "12-2: injury rolls, attributes, abilities, attacks, resist Will, resist IQ, Light, Innate Attack, Other"},
	{"CHECK: -2 dx", "12-2: DX skills, DX"},
	{"CHECK: -1 dx, iq", "12-1: DX skills, DX, IQ, resist IQ, Traps, Light, mental stun"},
	{"CHECK: +2 resistance", "12+2: resist Will, resist IQ"},
	{"CHECK: +1 skill, spell", "12+1: abilities, Light"},
	{"CHECK: disabled", "disabled: injury rolls, attributes, abilities, defenses, attacks, resist Will, resist IQ, Light, Innate Attack, Other"},
	{"CHECK: x0.5 attribute", "6: injury rolls, attributes, resist Will, resist IQ"},
	{"DEF: +1 parry, block", "9+1: block, parry, sword parry, rapier parry, karate parry"},
	{"DEF: /2 [up] dodge; DEF: +1 dodge", "5+1: dodge"},
	{"DEF: +2 broadsword", "9+2: sword parry"},
	{"@DEF: -2", "vs 9-2: defenses"},
	{"@ATK: +1 melee", "vs 12+1: sword attack, kick attack"},
	{"DX: -2", "12-2: DX"},
	{"HT: +2 death", "12+2: death"},
	{"HT: +1 consciousness, knockdown", "12+1: knockdown, consciousness"},
	{"HT: +3 recovery", "12+3: stun"},
	{"HT: +1 torso", "12+1: knockdown"},
	{"IQ: +6 stun", "12+6: mental stun"},
	{"ST: =DX+2", "15: ST"},
	{"ST: /2 [up]", "6: ST"},
	{"WILL: +1 resistance", "12+1: resist Will"},
	{"SKILL: +1 Guns", "12+1: Guns"},
	{"SKILL: =11 Guns (Pistol, Rifle)", "11: Guns"},
	{"SKILL: =DX-5 Stealth", "8: Stealth"},
	{"SKILL: =DX-4 Stealth, Climbing", "9: Stealth, NPC ability"},
	{"SKILL: =\"Karate\"/2+3 Traps", "10: Traps"},
	{"SKILL: -2 dx", "12-2: DX skills"},
	{"SKILL: +2 ability", "12+2: NPC ability"},
	{"SKILL: +2; SKILL: +1 stealth", "12+3: Stealth; 12+2: Karate, Guns, Traps, Observation, Swimming, Disarming, NPC ability"},
	{"SPELL: -1; POWER: +2 will; OTHER: +1", "12-1: Light; 12+2: Innate Attack; 12+1: Other"},
	{"REACT: +2; INIT: +1", "2: reaction; 1: initiative"},
	{"MOVE: /1.5", "4: Move"},
	{"MOVE: =1; MOVE: +2", "3: Move"},
	{"DMG: +3; DMG: 1d burn", "13: sword damage, pistol damage; 13+1d: fire damage"},
	{"DMG: x2.5 melee", "10x2.5: sword damage"},
	{"DMG: disabled cut", "disabled: sword damage"},
	{"DMG: +2 broadsword", "12: sword damage"},
	{"@DMG: /2 burn", "vs 0/1/1/+0*0.5+0d/: burn"},
	{"@DMG: 1d+1 arm", "vs 0/1/1/+1*1+1d/: cut arm"},
	{"DR: 2", "vs 2/1/1//: hits"},
	{"DR: 2 torso", "vs 2/1/1//: cut torso, silver torso, imp torso, burn"},
	{"DR: 4 torso, cut", "vs 4/1/1//: cut torso, silver torso, imp torso, cut arm, burn"},
	{"DR: 3 !silver", "vs 3/1/1//: cut torso, pi skull, imp torso, cut arm, burn, tox, fall"},
	{"DR: 1 melee", "vs 1/1/1//: cut torso, silver torso, cut arm"},
	{"DR: 5 Auto Pistol, 9mm", "vs 5/1/1//: pi skull"},
	{"VULN: x2 cut", "vs 0/2/1//: cut torso, silver torso, cut arm"},
	{"VULN: 3", "vs 0/3/1//: hits"},
	{"DMGRED: /2", "vs 0/1/2//: hits"},
	{"DMGRED: /3 imp, pi", "vs 0/1/3//: pi skull, imp torso"},
	{"INJ: +2.4 [nearest]; INJ: 1d4+2 cut", "0/1/1//+4.4*1+1d: cut torso, silver torso, cut arm; 0/1/1//+2.4*1+0d: pi skull, imp torso, burn, tox, fall"},
	{"@INJ: x2 skull", "vs 0/1/1//+0*2+0d: pi skull"},
	{"IMMUNE: tox", "vs immune: tox"},
	{"IMMUNE: !silver", "vs immune: cut torso, pi skull, imp torso, cut arm, burn, tox, fall"},
	{"IMMUNE: pi-, pi, pi+, pi++", "vs immune: pi skull"},
	{"IF: Kneeling; ATK: +1", "12+1: attacks"},
	{"IF: !Prone; DEF: +1; ELSE; DEF: -1", "9+1: defenses"},
	{"IFT: CUSTOM(Undead); ATK: +1", "12+1: attacks"},
	{"IF: CUSTOM(Undead) OR !Physical Stun; CHECK: +1 dx", "12+1: DX skills, DX"},
	{"ATK: +1; AFTER; ATK: -1", "12+1: attacks"},
}

local labels = {}
for name in pairs(DataCommon.conditionpresets) do
	table.insert(labels, g.getConditionEffect(name).sName)
end
for _,preset in pairs(DataCommon.effectpresets) do
	table.insert(labels, preset.sName)
end
for _,label in ipairs(labels) do
	assert(describe(label) == (builtIn[label] or ""), label .. " -> " .. describe(label))
end
for _,example in ipairs(examples) do
	assert(describe(example[1]) == example[2], example[1] .. " -> " .. describe(example[1]))
end
print("PASS " .. #labels .. " built-in effects and " .. #examples .. " examples change the recorded rolls, hits and Move")
