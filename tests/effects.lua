-- Native component, descriptor and expiration paths with a small CT fixture.
Session = { IsHost = false }
local function identity(x) return x end
local function no() return false end
local function empty() return {} end
local actor, target, nodes = {}, {}, {}
DB = {
	getValue = function(n, k, d) return n and n[k] or d end,
	setValue = function(n, k, _, v) n[k] = v end,
	getChild = function(n) return actor end, getChildCount = function() return 0 end,
	getPath = function(n) return n.path end, getChildList = empty,
}
ActorManager = {resolveActor = identity, getCreatureNode = identity, getCTNode = identity, getDisplayName = function() return "Name" end,
	isEqual = function(a,b) return a == b end, getCTNodeName = function(a) return a.path or "" end}
ActorCommonManager = {getBonus = function(_, k) return ({HP=13, HT=12, ST=15, DX=5})[k] or 0 end,
	getEffectsBonus = function() return 0 end}
OptionsManager = {isOption = no}
Interface = {getString = identity}
CombatManager.isCTHidden = function(a) return a and a.hidden end
ActorEffectManager.getCombatantEffectNodes = function() return nodes end
ActorEffectManager.getEffectsData = function()
	local data = {}
	for _,n in ipairs(nodes) do
		table.insert(data, {node=n, sLabel=n.label, nActive=n.isactive or 1})
	end
	return data
end
local private, notice, cancel
EffectManager.message = function(_, _, gm) private = gm end
-- CoreRPG sends its notices with the effect's own GM flag.
EffectManager.onEffectPreAddDefault = function(a, r)
	EffectManager.message("notice", a, r.nGMOnly == 1)
	return not cancel
end
Comm = {deliverOOBMessage=function(msg) notice = msg end}
EffectQueryManager.onInit()
EffectVarManager.type = function(n) return type(n) == "table" and "databasenode" or type(n) end
EffectVarManager.onInit()
Session.IsHost = true
local g = EffectManagerGURPS4e
local native = {}
for manager,names in pairs({ActorEffectManager={"evalEffectTagsBonus"},
		EffectManager={"message"},
		EffectQueryManager={"checkConditional", "getConditionalCheckFromDescriptor", "checkEffectsExpiration"}}) do
	for _,name in ipairs(names) do native[manager .. "." .. name] = {_G[manager], name, _G[manager][name]} end
end
g.onInit()
for name,entry in pairs(native) do assert(entry[1][entry[2]] == entry[3], name .. " is wrapped although hooks cover it") end
local parse = EffectManager.parseEffectCompSimple
for _,category in ipairs(EffectBuilderManager.getTagCategories()) do for _,tag in ipairs(category.tTags) do
	local action = {COST=": 2 fp", GAIN=": 2 fp", TAKEDMG=": 2 burn", RECOVER=": HT+2"}
	local text = tag .. (tag == "IMMUNE" and "(shock)" or action[tag] or ": 2")
	local comp = parse(text)
	local copy = parse(EffectManager.rebuildParsedEffectCompSimple(comp))
	assert(copy.type == tag and copy.mod == comp.mod, tag)
end end
for _,s in ipairs({"DEF(dodge): /2 [up]", "DMG: x2.5", "ATK(ranged): disabled", "ST: =DX+2",
	'SKILL("Stealth","Climbing"): =DX-4', "MOVE: =0", "INJ: +2.4 [nearest]"}) do
	assert(EffectManager.rebuildParsedEffectCompSimple(parse(s)) == s, s)
end
assert(#parse("DMG: 4d+2").dice == 4 and parse("DMG: 4d+2").mod == 2)
assert(parse("INJ: 1d4+2").dice[1] == "d4")
assert(EffectAmountManager.evalSetValue("Wrestling+2", {wrestling=11}, {"wrestling"}) == 13)
assert(EffectAmountManager.roundValue(2.5, "nearest") == 3 and EffectAmountManager.roundValue(2.9) == 2)
for text,expected in pairs({["DR: [HT]"]="DR: 12", ["DR: [HP]; DX: [-HT5]"]="DR: 13; DX: -5", ["DR: [ST/5]"]="DR: 3", ["Ward [HP]"]="Ward 13",
		["DEF: /[HT] [up]"]="DEF: /12 [up]", ["DEF: /2 [UP]"]="DEF: /2 [UP]", ["Ward [other]"]="Ward [other]",
		["DR: [HT / 4]"]="DR: 3", ["DX: [–HT]"]="DX: -12", ["COST: [ ht /4 ] fp"]="COST: 3 fp", ["DR: [HT 5]"]="DR: [HT 5]"}) do
	local effect = {sName=text}
	ActorEffectManager.evalEffectTags(actor, effect)
	assert(effect.sName == expected and not effect.sGurpsMarginError, text .. " -> " .. effect.sName)
end
local unowned = {sName="DR: [HT]"}
ActorEffectManager.evalEffectTags(nil, unowned)
assert(unowned.sName == "DR: [HT]")
local key, name, neg = EffectQueryManager.checkConditionParse("!-2.5xHP")
assert(key == "HP" and name == "-2.5xHP" and neg)
assert(EffectQueryManager.checkConditionParse("NAME(Orc)") == "NAME")
print("PASS effect tags, round trips, GURPS dice, scores, rounding and HP descriptors")

do
	local sheet = {["attributes.dexterity"]=12, ["attributes.basicspeed"]="6.25", basemove="5/10"}
	local skills = {{name="DX", level=20}, {name="Brawl", level=11}, {name="Brawl II", level=13},
		{name="brawl II", level=14}, {name="Basic Move", level=8}}
	local getValue, getChildList = DB.getValue, DB.getChildList
	local reads, scans = {}, 0
	DB.getValue = function(n, k, d)
		reads[k] = (reads[k] or 0) + 1
		return getValue(n, k, d)
	end
	DB.getChildList = function(n, k)
		scans = scans + 1
		return k == "abilities.skilllist" and skills or {}
	end
	assert(EffectAmountManager.getScoreBonus(sheet, "DX") == 12 and EffectAmountManager.getScoreBonus(sheet, "SPEED") == 6.25)
	assert(EffectAmountManager.getScoreBonus(sheet, "MOVE") == 5 and EffectAmountManager.getScoreBonus(sheet, "unknown") == 0)
	assert(EffectAmountManager.getScoreBonus(nil, "HT") == 0)
	assert(scans == 0 and reads["attributes.dexterity"] == 1 and not reads["attributes.health"])
	sheet["attributes.dexterity"], sheet["attributes.basicmove"] = 15, 0
	assert(EffectAmountManager.getScoreBonus(sheet, "DX") == 15 and EffectAmountManager.getScoreBonus(sheet, "MOVE") == 0 and scans == 0)
	reads = {}
	assert(EffectAmountManager.getCompSetValue({sSet="Brawl II+Dexterity-DX"}, sheet) == 14)
	assert(reads["attributes.dexterity"] == 1)
	sheet["attributes.basicmove"], sheet.basemove = nil, nil
	assert(EffectAmountManager.getScoreBonus(sheet, "MOVE") == 8)
	DB.getValue, DB.getChildList = getValue, getChildList
	print("PASS bracket scores avoid ability scans, read live values and preserve set expression precedence")
end

do
	local resolve = EffectAmountManager.resolveRollMargins
	local success = ActionsManagerGURPS4e.getRollResult(8, 13)
	local failure = ActionsManagerGURPS4e.getRollResult(15, 10)
	for _,case in ipairs({{"MOS", success}, {"MOF", failure}}) do
		local key, opening = unpack(case)
		for _,format in ipairs({"[%s]", "[+%s]", "[-%s]", "[%s3]", "[%s/2]", "[%s^/2]",
				"[-%s/2]", "[-%s^/2]", "[%s*2]", "[%s3*2]", "[%s0]", "[%s*0]"}) do
			-- Compare with CoreRPG's score arithmetic on an equal starting value.
			local expected = ActorEffectManager.evalEffectTagsBonus(actor, format:format("DX"))
			assert(resolve(format:format(key), opening) == tostring(expected), format)
			local fixed, expr = EffectDurationManager.parseActionDuration(format:format(key))
			assert(fixed == 0 and expr == format:format(key))
			local duration = EffectDurationManager.resolveActionDuration(expr, opening)
			assert(duration == (expected > 0 and expected or nil), format)
		end
	end
	assert(resolve("[MOS] [-MOF] [MOS]", success) == "5 0 5")
	assert(resolve("[MOS] [-MOF] [MOS]", failure) == "0 -5 0")
	assert(resolve("DX: [-MOS]", ActionsManagerGURPS4e.getRollResult(12, 12)) == "DX: 0")
	local unchanged = "Ward; DR: [ST/5]; DEF(dodge): /2 [up] [SELF TO TARGETS]; [MOST]"
	assert(resolve(unchanged) == unchanged)
	local text, reason = resolve("DX: [MOS]")
	assert(not text and reason == "gurps_action_margin_missing")
	for _,bad in ipairs({"[MOF/0]", "[MOS//2]", "[MOS/]", "[MOS*1.5]", "[MOS+1]"}) do
		text, reason = resolve("DR: [MOS]; DX: " .. bad, success)
		assert(not text and reason == "gurps_action_margin_invalid", bad)
	end
	local mixed = {sName=resolve("Ward; DR: {_([ST]+[MOS])/2_}; DX: [-MOS/2]", success)}
	assert(mixed.sName == "Ward; DR: {_([ST]+5)/2_}; DX: -2")
	EffectManager.onEffectEval(actor, mixed)
	assert(mixed.sName == "Ward; DR: 10; DX: -2", mixed.sName)
	local manual = {sName="Ward; DR: [MOS]", nGMOnly=1}
	EffectManager.onEffectEval(actor, manual)
	assert(not GameManager.callFunction("onEffectPreAdd", actor, manual) and private)
	local opposed = {sName="Ward; DR: [MOV]", nGMOnly=1}
	EffectManager.onEffectEval(actor, opposed)
	assert(opposed.sGurpsMarginError == "gurps_action_victory_missing")
	assert(not GameManager.callFunction("onEffectPreAdd", actor, opposed) and private)
	print("PASS margin arithmetic, native scores and formulas, malformed amounts and missing opening rolls")
end

do
	local durations = EffectDurationManager
	AbilityActionManager.onInit()
	for _,invalid in ipairs({"-3", "1.5", "1d6", "MOS", "[MOS/0]", "[MOF]+1", "[MOS][MOF]", "[WILL]"}) do
		assert(not durations.parseActionDuration(invalid), invalid)
	end
	local fixed, expr = durations.parseActionDuration(" 0 ")
	assert(fixed == 0 and expr == "")
	local result = ActionsManagerGURPS4e.getRollResult(8, 13)
	for _,expiry in ipairs({"", "end", "incstart", "incend", "endnext", "perm"}) do
		local step = {type="effect", expression="Shield; DR: 1", durationexpr="[MOS^/2]", expiration=expiry}
		local rolls, expression = AbilityActionManager.getLinkedRolls(step, actor, "")
		local timed = expiry ~= "perm" and expiry ~= "endnext"
		assert(expression == (timed and step.durationexpr or nil))
		if timed then rolls[1].nMod = durations.resolveActionDuration(expression, result) end
		local decoded = EffectManager.decodeEffectFromText(rolls[1].sDesc)
		assert((decoded.sExpiration or "") == expiry and rolls[1].nMod == (timed and 3 or 0))
	end
	for _,unit in ipairs({"minute", "hour", "day"}) do
		local data = {nDuration=durations.resolveActionDuration("[MOS/2]", result), sUnits=unit}
		EffectVarManager.onEffectAddSetupDuration(actor, data)
		assert(data.nDuration == (unit == "minute" and 120 or 2) and data.sUnits == "")
		assert(unit == "minute" or data.sExpiration == unit)
	end
	print("PASS duration syntax, whole-unit arithmetic, counters, expiration overrides and unit conversion")
end

do
	local original = EffectManager.applyEffectExpiration
	local tExpired = {}
	EffectManager.applyEffectExpiration = function(node, part) table.insert(tExpired, node.label .. "#" .. part) end
	local function roll(source, preview)
		tExpired = {}
		local amounts = ActionsManagerGURPS4e.getRollAmounts(source, nil, {bPreview=preview}, {"CHECK", "ATK"}, {"attack", "melee"})
		return amounts.nAdd, table.concat(tExpired, "|")
	end
	local label = "Luck; CHECK: +1; ATK: +2; DMG: +3"
	for apply,expected in pairs({roll=label .. "#3", twiceperround=label .. "#3", single=label .. "#3|" .. label .. "#2"}) do
		nodes = {{label=label, apply=apply, isactive=1}}
		local mod, expired = roll(actor)
		assert(mod == 3 and expired == expected, expired)
	end
	nodes = {{label=label, apply="single", isactive=2}}
	local mod, expired = roll(actor)
	assert(mod == 0 and expired == label .. "#3", expired)
	nodes[1].isactive = 1
	mod, expired = roll(actor, true)
	assert(mod == 3 and expired == "")
	nodes = {{label='Focus; SKILL: +2; SKILL("stealth"): +1', apply="single", isactive=1}}
	tExpired = {}
	assert(EffectQueryManagerGURPS4e.getEffectAmounts(actor, "SKILL", {"stealth"}).nAdd == 3)
	assert(table.concat(tExpired, "|"):gsub("Focus[^#]*", "") == "#3|#2")
	EffectManager.applyEffectExpiration = original
	print("PASS one roll reads every tag, then spends each limited effect once")
end
do
	local function matches(filters, name)
		nodes = {{label="ATK(" .. filters .. "): +1"}}
		return EffectQueryManagerGURPS4e.getEffectAmounts(actor, "ATK", {"attack", name}, nil, {bIgnoreExpire=true}).nAdd == 1
	end
	for _,filters in ipairs({'"Auto Pistol, 9mm"', '"Rifle","Auto Pistol, 9mm"'}) do
		assert(matches(filters, "Auto Pistol, 9mm") and not matches(filters, "Auto Pistol, .45"), filters)
	end
	assert(not matches('!"Auto Pistol, 9mm"', "Auto Pistol, 9mm") and matches('!"Auto Pistol, 9mm"', "Broadsword") and not matches('"Auto Pistol"', "Auto Pistol, 9mm"))
	nodes = {{label='SKILL("Guns (Pistol, Rifle)"): =12'}}
	assert(EffectQueryManagerGURPS4e.getEffectAmounts(actor, "SKILL", {"Guns (Pistol, Rifle)"}).nSet == 12)
	assert(EffectQueryManagerGURPS4e.getEffectAmounts(actor, "SKILL", {"Rifle)"}).nCount == 0)
	print("PASS filters match names that contain commas")
end
assert(#GameManager.callFunction("onActorEffectConditionImmune", actor, nil, {}) == 0)

local spent = 0
EffectManager.applyEffectExpiration = function() spent = spent + 1 end
nodes = {{label="MOVE: /2 [up]"}, {label="MOVE: 1"}, {label="MOVE: 2"}, {label="DEF(dodge): 2"}}
assert(EffectQueryManagerGURPS4e.getEffectMove(actor, "7") == "7")
assert(EffectQueryManagerGURPS4e.getEffectDefense(actor, "dodge", 9) == 11)
assert(spent == 0)
nodes = {{label='ATK(ranged,!"bow"): 2'}, {label="ATK(self): 1"}}
assert(EffectQueryManagerGURPS4e.getEffectAmounts(actor, "ATK", {"ranged"}, target).nAdd == 2)
assert(EffectQueryManagerGURPS4e.getEffectAmounts(actor, "ATK", {"ranged", "bow"}, actor).nAdd == 1)
assert(spent == 2)
nodes = {{label="IMMUNE(stunned)"}}
assert(EffectQueryManagerGURPS4e.isImmuneToEffect(actor, {sName="Physical Stun; SKIPTURN"}))
assert(not EffectQueryManagerGURPS4e.isImmuneToEffect(actor, {sName="Prone"}))
nodes = {{label='IMMUNE(!"silver")'}}
assert(not EffectQueryManagerGURPS4e.hasImmunity(actor, {"death", "dead"}) and #EffectQueryManagerGURPS4e.getEffectComps(actor, "IMMUNE", {"cut"}, nil, {bIgnoreExpire=true}) == 1)
nodes = {{label='IMMUNE(death,!"silver")'}}
assert(EffectQueryManagerGURPS4e.hasImmunity(actor, {"death", "dead"}))
nodes = {{label="IMMUNE(stunned)"}}
assert(spent == 2)
-- IMMUNE uses the source as the opposing actor for targeted effects.
local targeted, matches = EffectManager.isTargetedEffect, EffectManager.isEffectTarget
EffectManager.isTargetedEffect = function() return true end
EffectManager.isEffectTarget = function(_, a) return a == target end
EffectManager.getSourceActor = function(r) return r.sSource == "caster" and target or actor end
assert(EffectQueryManagerGURPS4e.isImmuneToEffect(actor, {sName="Mental Stun", sSource="caster"}))
assert(not EffectQueryManagerGURPS4e.isImmuneToEffect(actor, {sName="Mental Stun", sSource="other"}))
EffectManager.isTargetedEffect, EffectManager.isEffectTarget = targeted, matches
local removed
EffectManager.removeEffectByNode = function(_, n) removed = n.path end
nodes = {{label="Kneeling",path="old"}, {label="Fall; Prone",path="new"}, {label="Shock",path="keep"}}
g.replaceGroupedEffects(actor, nodes[2])
assert(removed == "old")
removed = nil
nodes = {{label=g.getConditionEffect("Physical Stun").sName,path="physical"}, {label=g.getConditionEffect("Mental Stun").sName,path="IQ"}, {label=g.getConditionEffect("Mental Stun (Will)").sName,path="Will"}}
g.replaceGroupedEffects(actor, nodes[3])
assert(removed == "IQ")
g.replaceGroupedEffects(actor, nodes[2])
assert(removed == "Will")
removed = nil
g.replaceGroupedEffects(actor, nodes[1])
assert(not removed, "Physical Stun stays apart from Mental Stun")
print("PASS stacking, safe previews, filters, expiration, immunity and posture replacement")

do
	ActionAbility.onInit()
	local oldAuto, oldHP, oldAdd, oldFaction = InjuryManager.hasAutoConditions, ActorManagerGURPS4e.getHitPoints, EffectManager.addEffectByTable, ActorManager.isFaction
	local text
	DB.findNode = function() end
	InjuryManager.hasAutoConditions = function() return true end
	ActorManagerGURPS4e.getHitPoints = function() return 10 end
	ActorManager.isFaction = function() return true end
	EffectManager.addEffectByTable = function(_, r) text = assert(r.sName:match("^(.*); STACK$")) end
	nodes = {}
	InjuryManager.applyShock(actor, 3)
	assert(text == "Shock; CHECK(dx,iq,will,per,ability,!resistance,!recovery): -3")
	for _,case in ipairs({{"Shock; CHECK(dx,iq,!attack): -1; ATK: -1", 3}, {"Shock; CHECK(dx,iq,!attack): -3; ATK: -3", 4}, {text, 4}}) do
		local old, total = unpack(case)
		nodes, removed = {{label=old, path=old, isactive=1}}, nil
		InjuryManager.applyShock(actor, 2)
		assert(removed == old and text:match(": (%-%d)$") == tostring(-total), old)
	end
	print("PASS automatic shock merges with both its old and new text and stops at -4")

	local function check(kind, name, attribute, resistance)
		local roll = ActionAbility.getRoll(kind, name, 12, nil, attribute)
		roll.bResistance = resistance
		ActionAbility.applyEffects(actor, target, roll)
		return roll.nMod
	end
	local function oppose(mode, name)
		local roll = AbilityActionManager.getOpposingCheck(actor, {contestkind="attribute", contestmode=mode, expression=name})
		ActionAbility.applyEffects(actor, target, roll)
		return roll.nMod
	end
	local function injury(kind, attribute)
		local roll = {sKind=kind, sTargetDesc=attribute, nTarget=12, nMod=0}
		if kind == "recovery" then roll.sRecovery = "Nauseated; RECOVER: " .. attribute .. " on end" end
		ActionInjury.modRoll(actor, nil, roll)
		return roll.nMod
	end
	for _,s in ipairs({"dexterity", "intelligence", "will", "perception"}) do actor["attributes." .. s] = 12 end
	for effect,n in pairs({[text]=-4, [g.getConditionEffect("Shock").sName]=-1, [g.getConditionEffect("Tipsy").sName]=-1, [g.getConditionEffect("Drunk").sName]=-2}) do
		nodes = {{label=effect}}
		for _,s in ipairs({"DX", "IQ", "Will", "Per"}) do
			assert(check("ATTRIBUTE", s) == n and check("SKILL", "Any", s) == n and check("SPELL", "Stun", s) == n, effect .. " " .. s)
			assert(oppose("resist", s) == 0 and oppose("", s) == n and oppose("regular", s) == n, effect .. " " .. s)
		end
		assert(check("ATTRIBUTE", "Will", nil, true) == 0 and check("ABILITY", "Stealth") == n and check("SKILL", "Disarming", "Tech") == 0)
		for _,s in ipairs({"ST", "HT"}) do
			assert(check("ATTRIBUTE", s) == 0 and check("SKILL", "Any", s) == 0, effect .. " " .. s)
		end
		assert(check("SKILL", "12") == 0 and check("OTHER", "Any") == 0)
		assert(injury("recovery", "IQ") == 0 and injury("recovery", "Will") == 0 and injury("recovery", "HT") == 0 and injury("death", "HT") == 0)
		local attack, defense = {nTarget=12, nMod=0}, ActionDefense.getRoll("dodge", 9)
		ActionsManagerGURPS4e.applyAttackEffects(actor, target, attack, "melee")
		ActionDefense.modRoll(actor, target, defense)
		assert(attack.nMod == n and defense.nMod == 0, effect)
	end
	nodes = {{label="Custom; HT(recovery): +3; CHECK(resistance): +2"}}
	assert(injury("recovery", "HT") == 3 and injury("death", "HT") == 0 and injury("knockdown", "HT") == 0 and injury("consciousness", "HT") == 0)
	local skill = ActionAbility.getRoll("SKILL", "Mind Shield", 12, nil, "Will")
	skill.bResistance = true
	ActionAbility.applyEffects(actor, target, skill)
	assert(skill.nMod == 2 and check("SKILL", "Mind Shield", "Will") == 0 and check("ATTRIBUTE", "Will", nil, true) == 2 and check("ATTRIBUTE", "Will") == 0 and check("ATTRIBUTE", "IQ") == 0)
	nodes = {{label="Custom; CHECK(dx,iq,!attack): -2"}}
	assert(check("ATTRIBUTE", "IQ") == -2 and check("ATTRIBUTE", "Will", nil, true) == 0 and check("ABILITY", "Stealth") == 0 and oppose("resist", "IQ") == -2 and injury("recovery", "IQ") == -2)
	print("PASS Shock, Tipsy and Drunk lower DX, IQ, Will, Per and all their skills, but not resistance, stun recovery, defenses, ST or HT")
	DB.findNode = nil
	InjuryManager.hasAutoConditions, ActorManagerGURPS4e.getHitPoints, EffectManager.addEffectByTable, ActorManager.isFaction = oldAuto, oldHP, oldAdd, oldFaction
end

for _,unit in ipairs({"hour","day","minute"}) do
	local r = {nDuration=2,sUnits=unit}
	EffectVarManager.onEffectAddSetupDuration(actor, r)
	assert(r.sUnits == "" and r.nDuration == (unit == "minute" and 120 or 2))
	if unit ~= "minute" then assert(r.sExpiration == unit) end
end
for _,exp in ipairs({"incstart","incend","hour","day","perm"}) do
	local r = {}
	EffectDurationManager.onEffectTextDecode(EffectDurationManager.getExpirationTag({sExpiration=exp}), r)
	assert((r.sUnits or r.sExpiration) == exp)
end
do
	local function isLonger(expiry, duration, current, currentDuration)
		return EffectManager.onCheckEffectAddIgnoreIsNewEffectLonger({sExpiration=expiry, nDuration=duration},
			{expiration=current, duration=currentDuration})
	end
	assert(not isLonger("", 60, "hour", 8) and isLonger("hour", 2, "", 10))
	assert(not isLonger("hour", 5, "day", 3) and isLonger("day", 1, "hour", 23))
	assert(not isLonger("", 10, "incend", 4) and isLonger("incstart", 0, "", 10))
	assert(isLonger("perm", 0, "hour", 2) and not isLonger("hour", 2, "perm", 0))
	assert(isLonger("", 20, "", 10) and not isLonger("", 5, "", 10))
	print("PASS reapplied effects compare hours, days, counters and seconds")
end
local counter = {duration=2}
EffectDurationManager.incrementCounter(counter)
assert(counter.duration == 3)
do
	local row, expiry, shown = trackerEffect, "", {duration=true, initsource=true}
	for name in pairs(shown) do
		row[name] = {setVisible=function(visible) shown[name] = visible end}
	end
	row.self, row.expiration, row.getDatabaseNode = row, {getValue=function() return expiry end}, function() end
	for _,step in ipairs({{"perm", false}, {"", true}, {"perm", false}, {"incstart", true}}) do
		expiry = step[1]
		row.onExpirationChanged()
		for name,visible in pairs(shown) do assert(visible == step[2], string.format("%s of an effect with expiration %q", name, expiry)) end
	end
	print("PASS a tracker effect shows its duration and initiative source again when it is no longer permanent")
end
local hidden = {label="Prone", isgmonly=1, isactive=1}
nodes = {hidden}
assert(EffectManager.getEffectStringConditions(hidden, true) == "")
assert(EffectManager.getEffectStringConditions(hidden, false) == "(Prone)")
assert(EffectManager.getEffectStringConditions({label="Fatigued; ST: /2 [up]", isactive=1}) == "", "a turn notice of conditions only names Fatigued")
cancel = true
for _,flag in ipairs({0, false}) do
	local effect = {sName="Prone", nGMOnly=flag or nil}
	assert(not GameManager.callFunction("onEffectPreAdd", actor, effect) and private and effect.nGMOnly == (flag or nil))
end
GameManager.callFunction("onEffectPreAdd", actor, {sName="Kneeling"})
assert(not private)
GameManager.callFunction("onEffectPreAdd", {hidden=true}, {sName="Kneeling"})
assert(private)
EffectManager.getSourceActor = function() return {hidden=true} end
GameManager.callFunction("onEffectPostAdd", actor, hidden, {sName="Prone", sSource="hidden"})
assert(notice.sEffect == "Prone" and notice.sDetails == "\r-> [to Name]", "the notice names a hidden source")
print("PASS time units, counters, secret notices, and hidden sources")

-- Run both preset window scripts and CoreRPG's button handlers with in-memory controls.
local function list(create)
	local rows = {}
	rows.getWindows = function() return rows end
	rows.setVisible = function(v) rows.visible = v end
	rows.createWindow = function()
		local w = create()
		table.insert(rows, w)
		return w
	end
	return rows
end
local function presetItem()
	local w = setmetatable({}, {__index = _G})
	w.button = {setText = function(s) w.text = s end}
	w.close = function() w.closed = true end
	setfenv(assert(loadstring(presetItemScript)), w)()
	return w
end
local function openPresets()
	corePresets.lights_list = list(presetItem)
	corePresets.conditions_list = list(presetItem)
	presetPanel.super = corePresets
	presetPanel.conditions_list = corePresets.conditions_list
	presetPanel.conditions_label = {setVisible = function(v) assert(not v) end}
	presetPanel.condition_groups = list(function()
		local w = {buttons = list(presetItem)}
		w.header = {setValue = function(s) w.title = s end}
		return w
	end)
	presetPanel.onInit()
	assert(corePresets.lights_list[1].text == "Torch" and not corePresets.lights_list[1].closed)
	assert(corePresets.conditions_list.visible == false)
	for _,w in ipairs(corePresets.conditions_list) do assert(w.closed) end
	return presetPanel.condition_groups
end
VisionManager = {getLightPresetEffects = function() return {{sName="Torch"}} end}
Interface.getString = function(key) return groupTitles[key] or key end
local groups = openPresets()
local titles = {"POSTURE", "HEALTH & INJURY", "HAZARDS", "OTHER"}
local expected = {
	{"Crawling", "Crouched", "Kneeling", "Mounted", "Prone", "Seated"},
	{"Dead", "Destroyed", "Mental Stun", "Mental Stun (Will)", "Mortally Wounded", "Physical Stun", "Shock", "Surprised", "Unconscious"},
	{"Blinded", "Drunk", "Nauseated", "On Fire", "On Fire (Partial)", "Tipsy"},
	{"Grappled", "Pinned", "Spell On"},
}
local seen = {}
assert(#groups == #titles)
for i,group in ipairs(groups) do
	assert(group.title == titles[i])
	local names = expected[i]
	assert(#group.buttons == #names and #names > 0)
	for j,w in ipairs(group.buttons) do
		assert(w.text == names[j] and not seen[w.text], w.text)
		assert(j == 1 or group.buttons[j-1].text:lower() < w.text:lower(), w.text)
		seen[w.text] = true
		for field,value in pairs(g.getConditionEffect(w.text)) do
			assert(w.getEffect()[field] == value, w.text .. " " .. field)
		end
	end
end
for _,s in ipairs(DataCommon.conditionnames) do assert(seen[s], s) end
local will = groups[2].buttons[4]
assert(will.text == "Mental Stun (Will)" and will.getEffect().sName:find("RECOVER: Will on end", 1, true))
local clicked, dragged
ActorManager.getActiveActor = function() return actor end
ActionsManager.resolveAction = function(_, a, roll) assert(a == actor) clicked = roll end
ActionsManager.performAction = function(drag, _, roll) assert(drag == "drag") dragged = roll end
assert(will.onButtonPress() and will.onDragStart(nil, nil, nil, "drag"))
assert(clicked.sType == "effect" and clicked.sDesc == dragged.sDesc and clicked.sDesc:find("RECOVER: Will on end", 1, true))
ActionCore.setConditions({"zulu", "prone", "PRONE", "alpha", "pinned", "consciousness roll", "supine", "stunned"})
groups = openPresets()
assert(#groups == 2 and groups[1].title == "POSTURE" and #groups[1].buttons == 1)
assert(groups[2].title == "OTHER" and #groups[2].buttons == 3)
assert(groups[2].buttons[1].text == "Alpha" and groups[2].buttons[2].text == "Pinned" and groups[2].buttons[3].text == "Zulu")
print("PASS alphabetical condition groups, native click and drag, hidden presets, lights and ungrouped conditions")
