-- Effect text read by the real query code, with every roll type built by its own action manager.
Session = { IsHost = true, UserName = "" }
local function identity(x) return x end
local nodes, sheetNodes = {}, {}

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
record("pc.disarming", {name="Disarming", type="Tech/A"}, bearer)
CharAbilityManager.getAbilityAttribute = function(node) return node.type == "Tech/A" and "DX" or nil end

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
ActorCommonManager = {getBonus=function(_, key) return ({DX=13, WILL=13})[key] or 0 end, getEffectsBonus=function() return 0 end}
OptionsManager = {isOption=function() return false end, registerOptionData=function() end, registerCallback=function() end}
Interface = {getString=function(s) return s end}
CombatManager.isCTHidden = function() return false end
EffectIndexManager = {getEffectCompsData=function(n) return EffectManager.parseEffectComps({sLabel=n.label, node=n}) end}
CombatManagerGURPS4e.getAttackSizeModifier = function() return 0 end
ActorEffectManager.getCombatantEffectNodes = function(a) return nodes[a] or {} end
-- CoreRPG keeps the data of an effect, and its parsed text with it, until the effect changes.
local effectData = {}
ActorEffectManager.getEffectsData = function(a)
	local data = {}
	for _,n in ipairs(nodes[a] or {}) do
		if (n.isactive or 1) ~= 0 then
			effectData[n] = effectData[n] or {node=n, sLabel=n.label, nActive=n.isactive or 1}
			table.insert(data, effectData[n])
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
local function ability(kind, name, attribute, resistance, node)
	return function(a, b)
		local roll = ActionAbility.getRoll(kind, name, 12, node, attribute)
		roll.bResistance, roll.bPreview = resistance, true
		ActionAbility.applyEffects(a, b, roll)
		return checkResult(roll)
	end
end
local function injury(kind, attribute, location, recovery)
	return function(a)
		local roll = {sKind=kind, sTargetDesc=attribute, sLocation=location or "", sRecovery=recovery, nTarget=12, nMod=0, bPreview=true}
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
	{"HT", ability("ATTRIBUTE", "HT")}, {"Will", ability("ATTRIBUTE", "Will")}, {"Per", ability("ATTRIBUTE", "Per")},
	{"resist Will", ability("ATTRIBUTE", "Will", nil, true)}, {"resist IQ", ability("ATTRIBUTE", "IQ", nil, true)},
	{"Stealth", ability("SKILL", "Stealth", "DX")}, {"Karate", ability("SKILL", "Karate", "DX")}, {"Guns", ability("SKILL", "Guns (Pistol, Rifle)", "DX")},
	{"Traps", ability("SKILL", "Traps", "IQ")}, {"Observation", ability("SKILL", "Observation", "Per")}, {"Swimming", ability("SKILL", "Swimming", "HT")},
	{"Disarming", ability("SKILL", "Disarming", nil, nil, "pc.disarming")}, {"NPC ability", ability("ABILITY", "Climbing")},
	{"Light", ability("SPELL", "Light", "IQ")}, {"Innate Attack", ability("POWER", "Innate Attack", "Will")}, {"Other", ability("OTHER", "Luck")},
	{"knockdown", injury("knockdown", "HT", "Torso")}, {"consciousness", injury("consciousness", "HT")}, {"death", injury("death", "HT")},
	{"stun", injury("recovery", "HT", nil, "Physical Stun; RECOVER: HT on end")}, {"mental stun", injury("recovery", "IQ", nil, "Mental Stun; RECOVER: IQ on end")},
	{"mental stun Will", injury("recovery", "Will", nil, "Mental Stun; RECOVER: Will on end")}, {"choking", injury("recovery", "HT", nil, "Choking; RECOVER: HT on start")},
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
	{"Move", function(a) return (EffectQueryManagerGURPS4e.getEffectMove(a, "6")) end},
	{"sword damage", damage("melee", "Broadsword", "Swung", "cut")}, {"pistol damage", damage("ranged", "Auto Pistol, 9mm", "Aimed", "pi")},
	{"fire damage", damage(nil, "Flame", nil, "burn")},
	{"cut torso", hit("cut", "Torso", "melee", "Broadsword", "Swung")}, {"silver torso", hit("cut silver", "Torso", "melee")},
	{"pi skull", hit("pi", "Skull", "ranged", "Auto Pistol, 9mm", "Aimed")}, {"imp torso", hit("imp", "Torso", "ranged")},
	{"cut arm", hit("cut", "Arm", "melee")}, {"burn", hit("burn", "Torso")}, {"tox", hit("tox", "")}, {"fall", hit("cr", "Leg")},
}

local sets = {
	{"attacks", {"sword attack", "kick attack", "pistol attack"}},
	{"defenses", {"dodge", "block", "parry", "sword parry", "rapier parry", "karate parry"}},
	{"DX skills", {"Stealth", "Karate", "Guns", "Disarming"}},
	{"abilities", {"DX skills", "Traps", "Observation", "Swimming", "NPC ability"}},
	{"attributes", {"ST", "DX", "IQ", "HT", "Will", "Per"}},
	{"injury rolls", {"knockdown", "consciousness", "death", "stun", "mental stun", "mental stun Will", "choking"}},
	{"DX and IQ", {"DX", "IQ", "Will", "Per", "DX skills", "Traps", "Observation", "NPC ability", "Light", "Innate Attack"}},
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
	["Aim"] = "12+1: pistol attack",
	["All Out Attack (Determined)"] = "12+4: sword attack, kick attack; 12+1: pistol attack; disabled: defenses",
	["All Out Attack (Double)"] = "disabled: defenses",
	["All Out Attack (Strong)"] = "disabled: defenses; 12: sword damage",
	["All Out Defense (Block)"] = "disabled: attacks; 9+2: block",
	["All Out Defense (Dodge)"] = "disabled: attacks; 9+2: dodge",
	["All Out Defense (Double)"] = "disabled: attacks",
	["All Out Defense (Parry)"] = "disabled: attacks; 9+2: parry, sword parry, rapier parry, karate parry",
	["Blinded"] = "12-10: attacks; 9-4: defenses",
	["Committed Attack (Determined)"] = "12+2: sword attack, kick attack; 9-2: defenses",
	["Committed Attack (Strong)"] = "9-2: defenses; 11: sword damage",
	["Cover (Full)"] = "vs disabled: attacks",
	["Cover (Heavy)"] = "vs 12-4: pistol attack",
	["Cover (Light)"] = "vs 12-2: pistol attack",
	["Cover (Medium)"] = "vs 12-3: pistol attack",
	["Cover (Very Light)"] = "vs 12-1: pistol attack",
	["Crawling"] = "12-4: sword attack, kick attack; 9-3: defenses; 2: Move; vs 12-2: pistol attack",
	["Crouched"] = "12-2: sword attack, kick attack; 4: Move; vs 12-2: pistol attack",
	["Dead"] = "disabled: defenses, attacks; 0: Move",
	["Deceptive Attack"] = "12-2: sword attack, kick attack; vs 9-1: defenses",
	["Destroyed"] = "disabled: defenses, attacks; 0: Move",
	["Drunk"] = "12-2: DX and IQ, attacks",
	["Extra Effort (Feverish Defense)"] = "9+2: defenses",
	["Extra Effort (Flurry of Blows)"] = "12-3: sword attack, kick attack",
	["Extra Effort (Mighty Blow)"] = "12: sword damage",
	["Grappled"] = "12-4: DX skills, DX, sword attack, kick attack; disabled: pistol attack; 0: Move",
	["Kneeling"] = "12-2: sword attack, kick attack; 9-2: defenses; 2: Move; vs 12-2: pistol attack",
	["Mental Stun"] = "9-4: defenses",
	["Mortally Wounded"] = "disabled: defenses, attacks; 0: Move",
	["Nauseated"] = "12-2: injury rolls, attributes, abilities, attacks, resist Will, resist IQ, Light, Innate Attack, Other; 9-1: defenses",
	["On Fire"] = "12-3: DX skills, attacks, DX",
	["On Fire (Partial)"] = "12-2: DX skills, attacks, DX",
	["Physical Stun"] = "9-4: defenses",
	["Pinned"] = "disabled: defenses, attacks; 0: Move",
	["Prone"] = "12-4: sword attack, kick attack; 9-3: defenses; 1: Move; vs 12-2: pistol attack",
	["Retreat"] = "9+3: dodge, rapier parry, karate parry; 9+1: block, parry, sword parry",
	["Seated"] = "12-2: sword attack, kick attack; 9-2: defenses; 0: Move; vs 12-2: pistol attack",
	["Shock"] = "12-1: DX and IQ, attacks",
	["Spell On"] = "12-1: Light",
	["Supine"] = "12-4: sword attack, kick attack; 9-3: defenses; 1: Move; vs 12-2: pistol attack",
	["Tipsy"] = "12-1: DX and IQ, attacks",
	["Unconscious"] = "disabled: defenses, attacks; 0: Move",
}
-- Text saved by data version 12, bracket form and what both change
local examples = {
	{"ATK: +2 melee", "ATK(melee): +2", "12+2: sword attack, kick attack"},
	{"ATK: -2 melee, !Kick", "ATK(melee,!\"Kick\"): -2", "12-2: sword attack"},
	{"ATK: +1 Auto Pistol, 9mm", "ATK(\"Auto Pistol, 9mm\"): +1", "12+1: pistol attack"},
	{"ATK: -2 !(Auto Pistol, 9mm)", "ATK(!\"auto pistol, 9mm\"): -2", "12-2: sword attack, kick attack"},
	{"ATK: 1 self", "ATK(self): 1", "self 12+1: attacks"},
	{"ATK: 2 !self", "ATK(!self): 2", "12+2: attacks"},
	{"ATK: 2 ranged, !pistol", "ATK(ranged,!melee): 2", "12+2: pistol attack"},
	{"ATK: disabled ranged", "ATK(ranged): disabled", "disabled: pistol attack"},
	{"ATK: +1 broadsword, swung", "ATK(\"Broadsword\")(\"Swung\"): +1", "12+1: sword attack"},
	{"CHECK: -2 !defense", "CHECK(!defense): -2", "12-2: injury rolls, attributes, abilities, attacks, resist Will, resist IQ, Light, Innate Attack, Other"},
	{"CHECK: -2 dx", "CHECK(dx,!attack): -2", "12-2: DX skills, DX"},
	{"CHECK: -1 dx, iq", "CHECK(dx,iq,!attack): -1", "12-1: DX skills, DX, IQ, resist IQ, Traps, Light, mental stun"},
	{"CHECK: +2 resistance", "CHECK(resistance): +2", "12+2: resist Will, resist IQ"},
	{"CHECK: +1 skill, spell", "CHECK(skill, spell): +1", "12+1: abilities, Light"},
	{"CHECK: disabled", "CHECK: disabled", "disabled: injury rolls, attributes, abilities, defenses, attacks, resist Will, resist IQ, Light, Innate Attack, Other"},
	{"CHECK: x0.5 attribute", "CHECK(attribute): x0.5", "6: injury rolls, attributes, resist Will, resist IQ"},
	{"DEF: +1 parry, block", "DEF(parry,block): +1", "9+1: block, parry, sword parry, rapier parry, karate parry"},
	{"DEF: /2 [up] dodge; DEF: +1 dodge", "DEF(dodge): /2 [up]; DEF(dodge): +1", "5+1: dodge"},
	{"DEF: +2 broadsword", "DEF(\"Broadsword\"): +2", "9+2: sword parry"},
	{"@DEF: -2", "@DEF(defense): -2", "vs 9-2: defenses"},
	{"@ATK: +1 melee", "@ATK(melee): +1", "vs 12+1: sword attack, kick attack"},
	{"DX: -2", "DX: -2", "12-2: DX"},
	{"HT: +2 death", "HT(death): +2", "12+2: death"},
	{"HT: +1 consciousness, knockdown", "HT(consciousness,knockdown): +1", "12+1: knockdown, consciousness"},
	{"HT: +3 recovery", "HT(recovery): +3", "12+3: stun, choking"},
	{"HT: +1 torso", "HT(torso): +1", "12+1: knockdown"},
	{"IQ: +6 stun", "IQ(stunned): +6", "12+6: mental stun"},
	{nil, "CHECK(stunned): +2", "12+2: stun, mental stun, mental stun Will"}, {nil, "HT(physical stun,mental stun): +2", "12+2: stun"},
	{nil, 'HT("Choking"): +2', "12+2: choking"}, {nil, "HT(recovery,!stunned): +2", "12+2: choking"},
	{"ST: =DX+2", "ST(!torso): =DX+2 IF Kneeling", "15: ST"},
	{"ST: /2 [up]", "ST(!recovery): /2 [up]", "6: ST"},
	{"WILL: +1 resistance", "WILL(resistance): +1", "12+1: resist Will"},
	{"SKILL: +1 Guns", "SKILL(\"Guns\"): +1", "12+1: Guns"},
	{"SKILL: =11 Guns (Pistol, Rifle)", "SKILL(\"Guns (Pistol, Rifle)\"): =11", "11: Guns"},
	{"SKILL: =DX-5 Stealth", "SKILL(\"Stealth\"): =DX-5", "8: Stealth"},
	{"SKILL: =DX-4 Stealth, Climbing", "SKILL(\"Stealth\",\"Climbing\"): =DX-4", "9: Stealth, NPC ability"},
	{"SKILL: =\"Karate\"/2+3 Traps", "SKILL(\"Traps\"): =\"Karate\"/2+3", "10: Traps"},
	{"SKILL: -2 dx", "SKILL(dx): -2", "12-2: DX skills"},
	{"SKILL: +2 ability", "SKILL(ability): +2", "12+2: NPC ability"},
	{"SKILL: +2; SKILL: +1 stealth", "SKILL: +2; SKILL(\"stealth\"): +1", "12+3: Stealth; 12+2: Karate, Guns, Traps, Observation, Swimming, Disarming, NPC ability"},
	{"SPELL: -1; POWER: +2 will; OTHER: +1", "SPELL(!st): -1; POWER(will): +2; OTHER(\"Luck\"): +1", "12-1: Light; 12+2: Innate Attack; 12+1: Other"},
	{"REACT: +2; INIT: +1", "REACT(!self): +2; INIT(initiative): +1", "2: reaction; 1: initiative"},
	{"MOVE: /1.5", "MOVE(move): /1.5", "4: Move"},
	{"MOVE: =1; MOVE: +2", "MOVE: =1; MOVE(move): +2", "3: Move"},
	{"DMG: +3; DMG: 1d burn", "DMG: +3; DMG(burn): 1d", "13: sword damage, pistol damage; 13+1d: fire damage"},
	{"DMG: x2.5 melee", "DMG(melee): x2.5", "10x2.5: sword damage"},
	{"DMG: disabled cut", "DMG(cut): disabled", "disabled: sword damage"},
	{"DMG: +2 broadsword", "DMG(\"Broadsword\"): +2", "12: sword damage"},
	{"@DMG: /2 burn", "@DMG(burn): /2", "vs 0/1/1/+0*0.5+0d/: burn"},
	{"@DMG: 1d+1 arm", "@DMG(arm): 1d+1", "vs 0/1/1/+1*1+1d/: cut arm"},
	{"DR: 2", "DR(!self): 2", "vs 2/1/1//: hits"},
	{"DR: 2 torso", "DR(torso): 2", "vs 2/1/1//: cut torso, silver torso, imp torso, burn"},
	{"DR: 4 torso, cut", "DR(torso,cut): 4", "vs 4/1/1//: cut torso, silver torso, imp torso, cut arm, burn"},
	{"DR: 3 !silver", "DR(!\"silver\"): 3", "vs 3/1/1//: cut torso, pi skull, imp torso, cut arm, burn, tox, fall"},
	{"DR: 1 melee", "DR(melee): 1", "vs 1/1/1//: cut torso, silver torso, cut arm"},
	{"DR: 5 Auto Pistol, 9mm", "DR(\"Auto Pistol, 9mm\")(ranged): 5", "vs 5/1/1//: pi skull"},
	{"VULN: x2 cut", "VULN(cut): x2", "vs 0/2/1//: cut torso, silver torso, cut arm"},
	{"VULN: 3", "VULN(!self): 3", "vs 0/3/1//: hits"},
	{"DMGRED: /2", "DMGRED(!\"Kick\"): /2", "vs 0/1/2//: hits"},
	{"DMGRED: /3 imp, pi", "DMGRED(imp,pi): /3", "vs 0/1/3//: pi skull, imp torso"},
	{"INJ: +2.4 [nearest]; INJ: 1d4+2 cut", "INJ: +2.4 [nearest]; INJ(cut): 1d4+2", "0/1/1//+4.4*1+1d: cut torso, silver torso, cut arm; 0/1/1//+2.4*1+0d: pi skull, imp torso, burn, tox, fall"},
	{"@INJ: x2 skull", "@INJ(skull): x2", "vs 0/1/1//+0*2+0d: pi skull"},
	{"IMMUNE: tox", "IMMUNE(tox)", "vs immune: tox"},
	{"IMMUNE: !silver", "IMMUNE(!\"silver\")", "vs immune: cut torso, pi skull, imp torso, cut arm, burn, tox, fall"},
	{"IMMUNE: pi-, pi, pi+, pi++", "IMMUNE(pi-,pi,pi+,pi++)", "vs immune: pi skull"},
	{"IF: Kneeling; ATK: +1", "ATK: +1 IF Kneeling", "12+1: attacks"},
	{"IF: !Prone; DEF: +1; ELSE; DEF: -1", "DEF: +1 IF !Prone; DEF: -1 IF Prone", "9+1: defenses"},
	{"IFT: CUSTOM(Undead); ATK: +1", "ATK: +1 IFT CUSTOM(Undead)", "12+1: attacks"},
	{"IF: CUSTOM(Undead) OR !Physical Stun; CHECK: +1 dx", "CHECK(dx,!attack): +1 IF CUSTOM(Undead) OR !Physical Stun", "12+1: DX skills, DX"},
	{"ATK: +1; AFTER; ATK: -1", "ATK(attack): +1; AFTER; ATK: -1", "12+1: attacks"},
}

case("condition and module effects change the recorded rolls, hits and Move", function()
	local labels = {}
	for _,name in ipairs(DataCommon.conditionnames) do
		table.insert(labels, g.getConditionEffect(name).sName)
	end
	for _,preset in pairs(customEffects) do
		table.insert(labels, preset.sName)
	end
	for _,label in ipairs(labels) do
		local result = describe(label)
		assert(result == (builtIn[EffectManager.parseEffect(label)[1]] or ""), label .. " -> " .. result)
	end
	for _,tag in ipairs({"HEAL", "@HEAL", "HEALO", "FATO", "FPCOST", "DMGO"}) do
		assert(not g.getTagRules(tag), tag)
	end
end)

case("amounts per die count the weapon's own dice and take the better choice", function()
	local strong, committed = customEffects.aoa_strong.sName, customEffects.committed_strong.sName
	for _,case in ipairs({
		{strong, "1d-1 cut", "melee", 1}, {strong, "2d+1 cr", "melee", 3}, {strong, "3d-1 cut", "melee", 2}, {strong, "6d(2) imp", "melee", 6},
		{strong, "8d(5) burn", "melee", 0}, {strong, "4d cut", "ranged", 0}, {strong, "4d cut", "", 0},
		{customEffects.mighty_blow.sName, "4d cr", "melee", 4},
		{committed, "1d cut", "melee", 1}, {committed, "3d cut", "melee", 1}, {committed, "4d cut", "melee", 2}, {committed, "7d-1 cut", "melee", 2},
		{'DMG("Sword"): 1 PER DIE', "3d+2 cut", "melee", 5}, {"DMG: -1 per die", "3d cut", "", -3}, {"DMG: 1 per 2 dice [up]", "3d cut", "", 2},
		{"DMG: 1 or 2 or 1 per 3 dice", "9d cut", "", 3}, {"DMG: 2d; DMG: 1 per die; DMG: 1", "3d cut", "", 4}, {"DMG: 1 per die", "4 cut", "", 4},
		{"DMG: [ST/5] per die", "3d cut", "", 0},
	}) do
		local label, text, kind, expected = unpack(case)
		nodes = {[bearer]={effect(label)}, [other]={}}
		local roll = ActionDamage.buildDamageRoll(nil, "Sword", "Swung", text, false, kind)
		roll.bPreview = true
		ActionDamage.applyDamageEffects(bearer, other, roll)
		assert(roll.nMod == expected, label .. " on " .. text .. " -> " .. roll.nMod)
	end
	nodes = {[bearer]={effect("DMG: 2 or 1 per die")}, [other]={}}
	local formula = ActionDamage.buildDamageRoll(nil, "Sword", "Swung", "6dx2 cut", false, "melee")
	formula.bPreview = true
	ActionDamage.applyDamageEffects(bearer, other, formula)
	assert(formula.aDice.expr:match("%+6$"), formula.aDice.expr)
end)

local parse = EffectManager.parseEffectCompSimple
case("bracket filters change the recorded rolls, in capitals or not, and keep their text", function()
	for _,example in ipairs(examples) do
		local text = example[2]
		for _,typed in ipairs({text, (text:lower():gsub("after", "AFTER"))}) do
			local result = describe(typed)
			assert(result == example[3], typed .. " -> " .. result)
		end
		for _,part in ipairs(EffectManager.parseEffect(text)) do
			assert(not part:find("(", 1, true) or (EffectManager.rebuildParsedEffectCompSimple(parse(part)) == part), part)
		end
	end
end)

case("names, keywords, self, capitals, notes and conditions on a part", function()
	local same = {
		{"DR(torso)(cut,imp): +4", "DR(torso)(imp,cut): 4"},
		{"DR(skull): +1; DR(torso)(cut): +1", "DR(torso)(cut): 1; DR(skull): 1"},
		{"ATK (melee) : +2", "ATK(melee): +2"},
		{"ATK: 3 +2 IF !Prone", "ATK: 5"}, {"ATK(melee): 3 -1", "ATK(melee): 2"}, {"DMG(melee): 1d +2 1 IF !Prone", "DMG(melee): 1d+3"}, {"DR(torso): 2 +1 IF !Prone", "DR(torso): 3"}, {"ATK: 3 +2 IF Prone", ""},
		{'ATK("Melee"): +2', ""}, {'DR("torso"): 2', ""}, {'CHECK("skill"): 2', ""},
		{'CHECK("Karate"): 1', 'SKILL("Karate"): 1; DEF("Karate"): 1'},
		{'SKILL("Guns"): +1', 'SKILL("Guns (Pistol, Rifle)"): +1'},
		{'SKILL("Guns (Rifle)"): +1', ""}, {'SKILL("A \\"B\\", C!&"): +1', ""},
		{"CHECK(self): 1; CHECK(!self): 1", "CHECK: 1"}, {"DR(self)(!self): 1", ""},
		{"ATK(melee): +2 if Kneeling", "ATK(melee): +2"}, {"ATK(melee): +2 IF !Kneeling", ""},
		{"ATK(melee): +2 IF Kneeling and Prone", ""}, {"ATK(melee): +2 IF Kneeling or Prone", "ATK(melee): +2"},
		{"ATK(melee): +2 IFT Prone", ""}, {"ATK: 3 +2 if Kneeling", "ATK: 5"}, {"ATK(melee): =DX + 1 if Kneeling", "ATK(melee): =14"},
		{"IMMUNE(tox) IF Prone", ""}, {"IMMUNE(tox) IF Kneeling", "IMMUNE(tox)"}, {"IMMUNE(tox): IF Kneeling", "IMMUNE(tox)"},
		{"IF: Prone; ATK: +1 IF Kneeling", ""}, {"if: Kneeling; ATK: +1; else; ATK: +5", "ATK: +1"},
		{"ATK(melee): [ST]", ""}, {"ATK(melee): 1 nearest", ""}, {"MOVE: =1 IF Kneeling", "MOVE: =1"}, {"ATK(melee): =12 IF Kneeling", "ATK(melee): =12"},
		{"Move: 6", ""}, {"dr: 4", ""}, {"Skill: Karate", ""}, {"def: -4", "DEF: -4"}, {"dr: 1d", "DR: 1d"}, {"dr(torso): 4", "DR(torso): 4"}, {"atk: disabled", "ATK: disabled"},
	}
	for _,pair in ipairs(same) do
		local result, expected = describe(pair[1]), describe(pair[2])
		assert(result == expected, pair[1] .. " -> " .. result .. " / " .. expected)
	end
	local getModeAttribute = CharCombatManager.getModeAttribute
	CharCombatManager.getModeAttribute = function() return "HT" end
	assert(describe("Shock; " .. DataCommon.DX_IQ_PENALTY .. "-1") == "12-1: DX and IQ" and describe("CHECK(ht)(attack): 1") == "12+1: attacks")
	CharCombatManager.getModeAttribute = getModeAttribute
	assert(describe("CHECK(dx)(attack): 1") == "12+1: attacks")
	assert(parse('SKILL("What if"): +1').tCondition == nil and parse('SKILL("What IF"): +1').remainder[1] == "What IF")
	assert(parse("stack").original == "STACK" and parse("Else").original == "ELSE")
end)

case("mistakes apply nothing and keep their text", function()
	local mistakes = {
		{"ATK(meele): +2", "filter"}, {"MOVE(self): 1", "filter"}, {"REACH(ranged): 1", "filter"}, {'REACH(spell): +2 "Staff"', "text"}, {"REACH: disabled", "amount"}, {"REACH: 1d", "dice"}, {"ATK(cut): 1", "filter"}, {"ATK(melee: +2", "bracket"}, {'ATK("Kick): -2', "quote"},
		{"ATK(): +2", "empty"}, {"ATK(melee,): +2", "empty"}, {"IMMUNE()", "empty"}, {'ATK(""): 1', "empty"}, {"ATK(!): 1", "empty"},
		{"ATK: 1 per die", "text"}, {"DMG: 2 or 3", "text"}, {"DMG: 1 per 0 dice", "text"}, {"DMG: 1d or 1 per die", "text"}, {"@DMG: 1 per die", "text"},
		{"ATK(melee)", "noamount"}, {"ATK(melee):", "noamount"}, {"ATK(melee) IF Prone", "noamount"}, {"ATK(melee): +2 torso", "text"}, {"ATK: +2 melee", "text"}, {"DR: 4 torso, cut", "text"}, {"ATK: disabled ranged", "text"}, {"ATK: melee", "amount"}, {"IMMUNE(tox) skull", "text"}, {"IMMUNE: tox", "text"}, {"DR(cut): =5", "amount"}, {"DR: 4/2", "amount"}, {"DR(torso): 4 / 2 IF Prone", "amount"}, {"DMG: 1d/2", "amount"},
		{"DR(torso (cut)): 1", "nested"}, {"ATK: +1 IF Prone IFT Prone", "condition"},
		{"COST: 1", "nopool"}, {"COST: 5 Power Stone", "pool"}, {"COST: 5 fp Power", "then"}, {"COST: 5 fp then", "then"}, {"COST(fp): 1", "afteramount"}, {"TAKEDMG(burn): 1d", "afteramount"},
		{"COST(attack): 1 fp", "needsuse"}, {"COST(attack): 1 fp on start", "needsuse"}, {"COST(death): 1 hp on use", "hurtroll"}, {"COST: 1 fp on turn", "timing"}, {"RECOVER: HT on use", "recovertiming"}, {"RECOVER: HT on turn", "recovertiming"}, {"RECOVER: Stealth", "recover"}, {"RECOVER: HT*2", "recover"}, {"RECOVER: HT [+MOS]", "recover"},
		{"RECOVER: HT-2 fp", "recover"}, {"RECOVER(HT): 1", "recoverfilter"}, {"RECOVER:", "noamount"}, {"IMMUNE(stun)", "filter"}, {"IQ(stun): +6", "filter"}, {"COST: -1 fp", "amount"}, {"COST: x2 fp", "amount"},
		{"COST:", "noamount"}, {"TAKEDMG: 1d", "notype"}, {"TAKEDMG: 1d silver", "type"}, {"TAKEDMG: burn", "amount"},
		{"DEF: [ST+2]", "value"}, {"def: [ht/5^]", "value"}, {"MOVE: =[ST/2.5]", "value"}, {"COST: [IQ-10] fp", "value"}, {"TAKEDMG: 1d cut, [HT 5] burn", "value"},
		{"TAKEDMG: 1d burn silver", "type"}, {"TAKEDMG: 1d cut, 1d", "notype"}, {"TAKEDMG: 1d cut, 1d silver", "type"}, {"TAKEDMG: 1d cut, silver", "type"},
	}
	for _,mistake in ipairs(mistakes) do
		local comp = parse(mistake[1])
		assert(comp.sError == "effect_syntax_error_" .. mistake[2], mistake[1] .. " -> " .. tostring(comp.sError))
		assert((comp.type == "") and (comp.original == mistake[1]) and (EffectManager.rebuildParsedEffectCompSimple(comp) == mistake[1]), mistake[1])
		assert(describe(mistake[1]) == "", mistake[1])
	end
	assert(describe("ATK(meele): +2; ATK(melee): +1") == describe("ATK(melee): +1"), "a mistake must not stop the other parts")
end)

case("nothing but rounding or a condition may follow a multiplier, a divisor or disabled", function()
	local getString = Interface.getString
	Interface.getString = function(key) return key .. " %s" end
	for _,mistake in ipairs({
		{"DEF: /2 +1", "+1"}, {"ATK(melee): x2 +1", "+1"}, {"DMG: x2 +3", "+3"}, {"DMG: x2 1d", "1d"}, {"MOVE: /2 [up] -1", "-1"}, {"DEF: disabled +2", "+2"},
		{"ATK: x2, melee", "melee"}, {"ATK: disabled ranged", "ranged"},
	}) do
		assert(parse(mistake[1]).sError == "effect_syntax_error_text " .. mistake[2], mistake[1] .. " -> " .. tostring(parse(mistake[1]).sError))
	end
	Interface.getString = getString
	assert(describe("DEF: /2 +1; DEF: +1") == "9+1: defenses", "the mistake still applies")
	for _,text in ipairs({"DEF: /2 [up]", "ATK(melee): x2 IF Prone", "DEF: disabled IFT Prone", "ATK: +2 +1"}) do
		assert(not parse(text).sError, text .. " -> " .. tostring(parse(text).sError))
	end
end)

case("dice a tag does not take and formulas no sheet can complete are mistakes", function()
	for _,mistake in ipairs({
		{"ATK: 1d", "dice"}, {"ATK: 1d+2", "dice"}, {"MOVE: +1d", "dice"}, {"DR: 1d", "dice"}, {"VULN(cut): 1d", "dice"},
		{"DEF: =", "amount"}, {"MOVE: =DX-", "amount"}, {"ATK: =(DX+2", "amount"}, {"ATK: =DX)/2", "amount"}, {'ATK: ="Guns (Pistol)-2', "quote"}, {'ATK: =DX+"Guns', "quote"},
		{"ATK: =5 torso", "text"}, {"SKILL: =DX-5 Stealth", "text"}, {'SKILL: ="Karate"/2+3 Traps', "text"}, {"SKILL: =11 Guns (Pistol, Rifle)", "text"},
		{"SKILL: ==10", "amount"}, {"SKILL: =1/0", "amount"}, {"SKILL: =(DX+2) / 0.0", "amount"}, {"SKILL: =2DX", "amount"}, {"SKILL: =DX+*2", "amount"}, {"SKILL: =DX+()", "amount"},
		{"SKILL: =½ST", "amount"}, {"SKILL: =ST÷2", "amount"}, {"SKILL: =DX on use", "text"},
	}) do
		assert(parse(mistake[1]).sError == "effect_syntax_error_" .. mistake[2], mistake[1] .. " -> " .. tostring(parse(mistake[1]).sError))
	end
	for _,text in ipairs({
		"DMG: 1d+2", "@DMG: 1d", "INJ: 1d", "VULN: x2", "DMGRED: /2", "MOVE: =(DX+HT)/4", "MOVE: =1 [up]", "ATK: = DX x 2", "ATK: =-5", "MOVE: =[MOVE/2]", "ATK: =[MOS]-2", 'ATK: ="Karate" [-MOF]',
		'ATK: ="No Such Skill"-2', "ATK: =Fast-Draw", "DEF: =2+Short Staff/2", "ATK: =Guns (9 mm)+1", "ATK: =AK-47 Rifle", "ATK: =ST Based Skill", "SKILL: =Intelligence Analysis/2", 'ATK: =Guns "Betsy"+1',
		"SKILL: =DX/0.5", "SKILL: =3D Spatial Sense-2", "SKILL: =Focus on Fire", 'SKILL: ="1/0 = 2DX"',
	}) do
		assert(not parse(text).sError, text .. " -> " .. tostring(parse(text).sError))
	end
end)

case("a printed minus or multiplication sign in an amount counts like - and x and stays as typed", function()
	for typed,plain in pairs({
		["ATK: −2"]="ATK: -2", ["ATK(melee): +3 –1 IF !Prone"]="ATK(melee): +3 -1 IF !Prone", ["def: –4"]="DEF: -4", ["MOVE: ×2"]="MOVE: x2", ["DMG: 2d−1"]="DMG: 2d-1",
		["SKILL: =DX–5"]="SKILL: =DX-5", ["SKILL: =ST×2"]="SKILL: =ST*2", ["COST: 2d–1 fp"]="COST: 2d-1 fp", ['SKILL("Karate"): ="Fast–Draw"−1']='SKILL("Karate"): ="Fast–Draw"-1',
	}) do
		local comp, expected = parse(typed), parse(plain)
		assert(not comp.sError and not expected.sError, typed .. " -> " .. tostring(comp.sError))
		assert(comp.type == expected.type and comp.mod == expected.mod and #comp.dice == #expected.dice and comp.nMult == expected.nMult and comp.sSet == expected.sSet, typed)
		local result = describe(typed)
		assert(result == describe(plain), typed .. " -> " .. result)
		assert(EffectManager.rebuildParsedEffectCompSimple(comp) == typed, EffectManager.rebuildParsedEffectCompSimple(comp))
	end
	assert(parse('ATK("Fast–Draw"): −1').remainder[1] == "Fast–Draw")
end)

case("costs, gains and damage read their amount, pools, timing, filters and condition", function()
	local function read(text)
		local comp = parse(text)
		assert(not comp.sError, text .. " -> " .. tostring(comp.sError))
		assert(EffectManager.rebuildParsedEffectCompSimple(comp) == text, text)
		return comp
	end
	local cost = read('COST(attack)(melee,!"Kick"): 1d+1 "Power Stone" then FP on Use IF !Prone')
	assert(cost.type == "COST" and cost.sTiming == "use" and #cost.tGroups == 2 and #cost.dice == 1 and cost.mod == 1)
	assert(cost.tPools[1].sName == "Power Stone" and cost.tPools[2].sPool == "FP" and cost.tCondition.type == "IF")
	assert(read("COST: 2 fp").sTiming == "add" and read("GAIN: 1 hp on start").sTiming == "start" and read("GAIN: 1 hp on end").sTiming == "end" and read("COST: [IQ/2] fp").bUnresolved)
	local function readHits(text)
		return table.concat(read(text).tHits, "|")
	end
	assert(readHits("TAKEDMG: 1d(2) imp on start") == "1d(2) imp" and read("TAKEDMG: 6d cr ex on expire").sTiming == "expire")
	assert(readHits("TAKEDMG: 1d crushing") == "1d crushing" and readHits("TAKEDMG: 1d cut +2") == "1d cut +2")
	assert(readHits('TAKEDMG: 1d "silver"') == '1d "silver"' and readHits('TAKEDMG: 1d cut, 1d "holy" burn, "9mm" on start') == '1d cut|1d "holy" burn "9mm"')
	assert(read("TAKEDMG: 1d cut, [IQ] burn").bUnresolved and read("takedmg: 1d-1 burn on start").type == "TAKEDMG")
	assert(parse("Cost: 5 fp").type ~= "COST")
	for text,expected in pairs({["RECOVER: HT"]="HT|HT|0|end", ["RECOVER: health - 2 on START"]="HT|HT-2|-2|start", ["recover: willpower+1 on end IF !Prone"]="Will|Will+1|1|end",
			["Recover: Per"]="Per|Per|0|end", ["recover: ht-1 on start"]="HT|HT-1|-1|start", ["RECOVER: HT-0"]="HT|HT|0|end", ["RECOVER: HT-02"]="HT|HT-2|-2|end", ["RECOVER: HT+-3"]="HT|HT-3|-3|end"}) do
		local comp = read(text)
		assert(table.concat({comp.sAttribute, comp.sWhat, comp.mod, comp.sTiming}, "|") == expected and comp.type == "RECOVER", text)
	end
	for _,text in ipairs({"RECOVER: HT-[MOS]", "RECOVER: HT [-MOF]", "RECOVER: HT-[ mos ]", "RECOVER: HT-[ST/5] on start IF Prone"}) do
		assert(read(text).bUnresolved, text)
	end
	for _,note in ipairs({"Recover: rest a week", "Recover: 1 per hour", "Recover: will take a week", "Recover: HT in 3 days"}) do
		local comp = parse(note)
		assert(comp.type ~= "RECOVER" and not comp.sError, note .. " -> " .. tostring(comp.sError))
	end
end)

case("bracket values are worked out in any case and save the tag in capitals", function()
	local scored = {sName='dr: [will/5]; Atk("Kick [Low]"): [dx]; Note: [will/5]; COST: [Dx] fp on start'}
	ActorEffectManager.evalEffectTags(bearer, scored)
	assert(scored.sName == 'DR: 2; ATK("Kick [Low]"): 13; Note: [will/5]; COST: 13 fp on start', scored.sName)
end)

case("conditions are checked once each, and only in effects with a part the roll asks for", function()
	-- Fantasy Grounds nodes are not tables, so a deep copy keeps them.
	local copyDeep, onConditionCheck, checks = UtilityManager.copyDeep, EffectQueryManager.onConditionCheck, 0
	UtilityManager.copyDeep = function(v)
		return (type(v) == "table") and not v.path and copyDeep(v) or v
	end
	EffectQueryManager.onConditionCheck = function(...)
		checks = checks + 1
		return onConditionCheck(...)
	end
	local melee = attack("sword", "melee")
	local function expect(count, result, ...)
		nodes[bearer], checks = {}, 0
		for i,label in ipairs({...}) do nodes[bearer][i] = effect(label, {path="condition" .. i}) end
		local text = melee(bearer, other)
		assert(text == result and checks == count, text .. " after " .. checks .. " condition checks")
	end
	expect(4, "12+4", "A; ATK: +1 IF !Drunk", "B; ATK: +1 IF !Drunk", "C; ATK: +1 IF !Drunk", "D; ATK: +1 IF !Drunk")
	expect(4, "12+4", "A; IF: !Drunk; ATK: +1", "B; IF: !Drunk; ATK: +1", "C; IF: !Drunk; ATK: +1", "D; IF: !Drunk; ATK: +1")
	expect(1, "12+1", "A; ATK: +1 IF Drunk", "Drunk; DEF: -1 IF !Tipsy", "B; DR: 1 IF Drunk")
	expect(0, "12", "A; DEF: +1 IF !Drunk", "Drunk; DEF: -1 IF !Tipsy", "B; DR: 1 IF Drunk")
end)

case("conditions with brackets in their name work in IF", function()
	local melee = attack("sword", "melee")
	local function expect(active, check, result)
		nodes[bearer] = {effect(active, {path="active"}), effect("Rage; ATK: +1 IF " .. check, {path="part"}), effect("Rage; IF: " .. check .. "; ATK: +2", {path="line"})}
		local text = melee(bearer, other)
		assert(text == result, active .. " with " .. check .. " gave " .. text)
	end
	expect("Cover (Heavy)", "Cover (Heavy)", "12+3")
	expect("Cover (Heavy)", "cover (heavy)", "12+3")
	expect("Cover (Heavy)", "Cover(Heavy)", "12+3")
	expect("Cover (Heavy)", "cover  ( Heavy )", "12+3")
	expect("Cover (Heavy)", "!Cover(Heavy)", "12")
	expect("Cover (Light)", "!Cover(Heavy)", "12+3")
	expect("Cover (Very Light)", "Cover(Very Light)", "12+3")
	expect("On Fire (Partial)", "On Fire(Partial)", "12+3")
	expect("All Out Attack (Strong)", "All Out Attack(Strong)", "12+3")
	expect("Cover (Light)", "Cover (Heavy)", "12")
	expect("Cover (Light)", "!Cover (Heavy)", "12+3")
	expect("Cover (Heavy)", "Prone OR Cover (Heavy)", "12+3")
	expect("Cover (Paper)", "Cover (Paper)", "12")
	expect("Cover (Heavy)", "Cover", "12")
	expect("On Fire (Partial)", "On Fire (Partial)", "12+3")
	expect("On Fire (Partial)", "On Fire", "12")
	expect("On Fire", "On Fire", "12+3")
	expect("All Out Defense (Dodge)", "All Out Defense", "12+3")
	expect("Stance (Low)", "Stance (Low)", "12")
end)

case("the base name of a skill also covers its tech level", function()
	for _,row in ipairs({
		{"Guns/TL8 (Pistol)", "Guns", "12+1"}, {"Guns/TL8 (Pistol)", "Guns/TL8", "12+1"}, {"Guns/TL8 (Pistol)", "Guns/TL8 (Pistol)", "12+1"},
		{"First Aid/TL", "First Aid", "12+1"}, {"Guns/TL8 (Pistol)", "Guns/TL7", "12"}, {"Axe/Mace", "Axe", "12"},
	}) do
		nodes = {[bearer]={effect('SKILL("' .. row[2] .. '"): 1')}, [other]={}}
		local text = ability("SKILL", row[1], "DX")(bearer, other)
		assert(text == row[3], row[2] .. " on " .. row[1] .. " gave " .. text)
	end
end)

case("ex and exp are the same damage type in every filter (B104, B269)", function()
	for _,words in ipairs({{"ex", "exp"}, {"exp", "ex"}, {"ex", "ex"}, {"exp", "exp"}}) do
		local struck = hit("cr " .. words[2], "Torso", "melee")
		local function expect(label, result)
			nodes = {[bearer]={}, [other]={effect(label:format(words[1]))}}
			assert(struck(bearer, other) == result, label:format(words[1]) .. " on cr " .. words[2] .. " gave " .. struck(bearer, other))
		end
		expect("IMMUNE(%s)", "immune")
		expect("DR(%s): 3", "3/1/1//")
		expect("DR(!%s): 3", "0/1/1//")
		expect("DR(\"%s\"): 3", "0/1/1//")
		nodes = {[bearer]={effect("DMG(" .. words[1] .. "): 2")}, [other]={}}
		assert(damage("melee", "Bomb", nil, "cr " .. words[2])(bearer, other) == "12")
	end
end)

case("the extra point of an incendiary hit meets the effects against burning (B433)", function()
	local function strike(types, label, dr)
		nodes = {[bearer]={}, [other]={label and effect(label)}}
		local effects = InjuryManager.getTakenEffects(other, bearer, types, "Torso", {})
		local result = InjuryManager.calculateInjury({sDamageType=types, nDamage=9, nDR=dr or 0, nDivisor=1, nHP=30, nST=10, sHitLocation="Torso",
			sHardened="None", sInjuryTolerance="None", tPools={HP=true}}, effects, function(n, amounts) return n + (amounts and amounts.nAdd or 0) end)
		return result.nInjury, result.nIncendiary, #effects.tUsed
	end
	for _,row in ipairs({
		-- types, effect, DR, injury, extra point, effect parts used
		{"pi inc", nil, 0, 10, 1, 0}, {"pi inc", nil, 1, 8, 0, 0}, {"pi", "IMMUNE(burn)", 0, 9, 0, 0},
		{"pi inc", "IMMUNE(burn)", 0, 9, 0, 1}, {"pi inc", "IMMUNE(pi)", 0, 1, 1, 1}, {"pi inc", "IMMUNE(inc)", 0, 0, 0, 2},
		{"pi inc", "IMMUNE(!cut)", 0, 0, 0, 2}, {"pi inc", "IMMUNE(burn)", 1, 8, 0, 0},
		{"pi inc", "DR(burn): 1", 0, 9, 0, 1}, {"pi inc", "DR(pi): 1", 0, 9, 1, 1}, {"pi inc", "DR: 1", 0, 8, 0, 2},
		{"pi inc", "VULN(burn): x2", 0, 11, 1, 1}, {"pi inc", "VULN(pi): x2", 0, 19, 1, 1}, {"pi inc", "VULN: x2", 0, 20, 1, 2},
		{"pi inc", "DMGRED: /2", 0, 5, 1, 1}, {"pi inc", "@INJ: 2", 0, 12, 1, 0},
		{'pi inc "holy"', 'VULN("holy"): x2', 0, 20, 1, 2}, {"burn inc", "IMMUNE(burn)", 0, 0, 0, 1},
	}) do
		local injured, extra, used = strike(row[1], row[2], row[3])
		assert(injured == row[4] and extra == row[5] and used == row[6],
			string.format("%s with %s: %d injury, %d extra, %d used", row[1], row[2] or "nothing", injured, extra, used))
	end
end)

local function strikeWith(labels, hit)
	local list = {}
	for i,label in ipairs(labels) do
		list[i] = effect(label, {path="effect" .. i})
	end
	nodes = {[bearer]={}, [other]=list}
	local effects = InjuryManager.getTakenEffects(other, bearer, hit.sDamageType, hit.sHitLocation or "Torso", {})
	local dice, used = 0, {}
	for k,v in pairs({nDamage=9, nDR=0, nDivisor=1, nHP=30, nST=10, sHitLocation="Torso", sHardened="None", sInjuryTolerance="None",
			tPools=InjuryManager.getInjuryPools(hit.sDamageType)}) do
		hit[k] = hit[k] or v
	end
	local result = InjuryManager.calculateInjury(hit, effects, function(n, amounts, minimum)
		for _,comp in ipairs(amounts and amounts.tAdd or {}) do
			dice = dice + #(comp.dice or {})
		end
		n = math.max(0, n + (amounts and amounts.nAdd or 0))
		return amounts and #amounts.tMult > 0 and math.max(minimum or 0, EffectAmountManager.roundValue(n * amounts.nMult, amounts.sMultRound)) or n
	end)
	for _,comp in ipairs(effects.tUsed) do
		used[comp.node.path] = true
	end
	return result, dice, used, effects
end

case("damage reduction and injury amounts keep to their own part of an incendiary hit (B433)", function()
	for _,row in ipairs({
		-- types, injury, effects
		{"pi inc", 4, "DR(pi): 10", "VULN(burn): x4", "DMGRED(pi): /2"}, {"pi inc", 2, "DR(pi): 10", "VULN(burn): x4", "DMGRED(burn): /2"},
		{"pi inc", 6, "DMGRED(pi): /2"}, {"pi inc", 10, "DMGRED(burn): /2"}, {"pi inc", 13, "VULN(burn): x4", "DMGRED(pi,burn): /1"},
		{"pi inc", 11, "VULN(burn): x4", "DMGRED(burn): /2"}, {"pi inc", 7, "DMGRED(burn,pi): /2", "VULN(burn): x4"},
		{"pi inc", 12, "@INJ(burn): 2"}, {"pi inc", 12, "@INJ(pi): 2"}, {"pi inc", 12, "@INJ: 2"}, {"pi inc", 16, "@INJ: 2", "@INJ(burn): 4"},
		{"pi inc", 12, "@INJ(burn): x3"}, {"pi inc", 28, "@INJ(pi): x3"}, {"pi inc", 30, "@INJ: x3"},
		{"pi inc", 1, "DR(pi): 10", "@INJ(pi): 2"}, {"pi inc", 3, "DR(pi): 10", "@INJ: 2"}, {"pi inc", 9, "DR(burn): 1", "@INJ(burn): 2"},
		{"pi inc", 3, "IMMUNE(pi)", "@INJ: 2"}, {"pi inc", 2, "IMMUNE(pi)", "VULN(burn): x4", "DMGRED: /2"},
		{"burn inc", 5, "DMGRED(burn): /2"}, {"burn inc", 12, "@INJ(burn): 2"},
		-- what applies to both parts acts on their total, and each total is rounded once
		{"pi inc", 5, "DMGRED: /2"}, {"pi inc", 7, "DMGRED: /2", "@INJ(burn): 2"}, {"pi inc", 5, "DMGRED: /2", "@INJ(burn): x1"},
		{"pi inc", 5, "DMGRED: /2", "@INJ(pi): x1"}, {"pi inc", 7, "DMGRED: /2", "@INJ(pi): 2"}, {"pi inc", 5, "DMGRED: /2", "DMGRED(pi): /2"},
		{"pi inc", 6, "DMGRED(pi): /2", "DMGRED(burn): /2"}, {"pi inc", 7, "DMGRED: /2", "@INJ(burn): x3"}, {"pi inc", 9, "DMGRED: /2", "@INJ(pi): x2"},
		{"pi inc", 15, "@INJ: x1.5"}, {"pi inc", 15, "@INJ: x1.5", "@INJ(burn): x1"}, {"pi inc", 14, "@INJ(pi): x1.5"},
		{"pi inc", 0, "DR(pi): 8", "@INJ: -3"}, {"pi inc", 0, "DR(pi): 8", "@INJ: -3", "@INJ(burn): x1"}, {"pi inc", 1, "DR(pi): 8", "DMGRED: /2", "@INJ(burn): x1"},
		{"fat pi inc", 5, "DMGRED: /2"},
		{"pi inc", 15, "VULN: x1.5"}, {"pi inc", 15, "VULN: x1.5 [up]"}, {"pi inc", 15, "VULN: x1.5 [nearest]"}, {"burn inc", 15, "VULN: x1.5"},
		{"cut inc", 21, "VULN: x1.5"}, {"pi- inc", 8, "VULN: x1.5"}, {"pi inc", 14, "VULN(pi): x1.5"}, {"pi inc", 10, "VULN(burn): x1.5"},
		{"pi inc", 14, "VULN(pi): x1.5", "VULN(burn): x1.5"}, {"pi inc", 15, "VULN(pi,burn): x1.5"}, {"pi inc", 15, "VULN: x1.5", "VULN(pi): x1.5"}, {"pi inc", 15, "VULN: x1.5", "VULN(burn): x1"}, {"pi inc", 8, "VULN: x1.5", "DMGRED: /2"},
		{"pi inc", 15, "VULN: x1.5", "@INJ(burn): x1"}, {"pi inc", 1, "VULN: x1.5", "DR(pi): 10"}, {"pi inc", 13, "VULN: x1.5", "DR(burn): 1"},
		{"pi inc", 13, "VULN: x1.5", "IMMUNE(burn)"}, {"fat pi inc", 15, "VULN: x1.5"}, {"fat inc", 13, "VULN: x1.5"},
	}) do
		local label = table.concat(row, "; ", 3)
		local injured = strikeWith({unpack(row, 3)}, {sDamageType=row[1]}).nInjury
		assert(injured == row[2], string.format("%s with %s: %d injury instead of %d", row[1], label, injured, row[2]))
	end
	local _,_,used = strikeWith({"DR(pi): 10", "DMGRED(pi): /2", "DMGRED(burn): /4"}, {sDamageType="pi inc"})
	assert(used.effect1 and not used.effect2 and used.effect3, "only the reduction that met the burning point is spent")
	assert(strikeWith({}, {sDamageType="tox inc", sHitLocation="Skull"}).nIncendiary == 0, "the skull stops the burning point of toxic damage")
	assert(strikeWith({}, {sDamageType="tox inc", sHitLocation="Skull"}).nInjury == 9)
end)

case("damage that causes no injury spends no effects and asks for no injury dice (B105)", function()
	local labels = {"@INJ: 1d6", "VULN(tox): x2", "DMGRED: /2", "IMMUNE(cut)", "VULN(aff): x2", "INJ: 2"}
	for _,types in ipairs({"tox rad", "aff", 'tox rad "gamma"'}) do
		local result, dice, used, effects = strikeWith(labels, {sDamageType=types})
		assert(result.nInjury == 0 and result.nPenetrating == 9 and not result.bDicePending, types)
		assert(dice == 0 and not next(used) and #effects.tNotes == 0, types .. " used an effect on injury")
	end
	for types,spent in pairs({["aff"]=true, ["tox rad"]=false, ["tox"]=true}) do
		local stopped, _, used, effects = strikeWith({"DR: 10", "VULN: x2"}, {sDamageType=types})
		assert(stopped.nEffectiveDR == 10 and stopped.nPenetrating == 0 and #effects.tNotes == (types == "tox" and 2 or 1), types .. " ignored a DR effect")
		assert((used.effect1 or false) == spent and (used.effect2 == nil), types)
	end
	local result, _, used = strikeWith({"IMMUNE(tox)"}, {sDamageType="tox rad"})
	assert(result.nInjury == 0 and not used.effect1)
	result, _, used = strikeWith({"VULN(tox): x2", "VULN(burn): x4"}, {sDamageType="tox rad inc"})
	assert(result.nInjury == 4 and result.tPools.HP and used.effect2 and not used.effect1, "the burning point still burns")
	result, dice = strikeWith({"@INJ: 1d6"}, {sDamageType="burn rad"})
	assert(result.nInjury == 9 and dice == 1, "burning radiation burns as usual")
end)

case("the burning point of an incendiary hit has its own HP loss (B433)", function()
	for _,row in ipairs({
		-- types, pools, injury shown, FP and CP loss, separate HP loss, effects
		{"fat inc", "FP", 9, 9, 1}, {"con inc", "CP", 9, 9, 1}, {"fat inc", "FP", 9, 9, 4, "VULN(burn): x4"}, {"fat inc", "FP", 0, 0, 1, "IMMUNE(fat)"},
		{"fat inc", "FP", 9, 9, 0, "IMMUNE(burn)"}, {"fat inc", "FP", 8, 8, 0, "DR: 1"}, {"fat inc", "FP", 5, 5, 1, "DMGRED: /2"},
		{"fat inc", "FP", 11, 11, 1, "@INJ: 2"}, {"fat pi inc", "HPFP", 10, 9, 0}, {"tox rad inc", "HP", 1, 0, 0}, {"fat rad", "FP", 9, 9, 0},
	}) do
		local result = strikeWith({row[6]}, {sDamageType=row[1]})
		local pools = (result.tPools.HP and "HP" or "") .. (result.tPools.FP and "FP" or "") .. (result.tPools.CP and "CP" or "")
		assert(pools == row[2] and result.nInjury == row[3] and result.nUncappedInjury == row[4] and result.nSeparateHPInjury == row[5],
			string.format("%s with %s: %s %d, %d, %d", row[1], row[6] or "nothing", pools, result.nInjury, result.nUncappedInjury, result.nSeparateHPInjury))
	end
	for _,row in ipairs({
		-- location, DR of the burning point, separate HP loss
		{"Torso", nil, 1}, {"Skull", nil, 0}, {"Eye", nil, 4}, {"Face", nil, 1}, {"Arm", 1, 0}, {"Neck", nil, 1},
	}) do
		local hurt = strikeWith({}, {sDamageType="fat inc", sBurnLocation=row[1], nBurnDR=row[2]})
		assert(hurt.nInjury == 9 and hurt.nSeparateHPInjury == row[3], row[1] .. ": " .. hurt.nSeparateHPInjury)
	end
	local result = strikeWith({"VULN(burn): x4"}, {sDamageType="fat inc", sInjuryTolerance="Diffuse"})
	assert(result.nInjury == 9 and result.nSeparateHPInjury == 2, "the Diffuse limit caps the HP loss alone")
end)
