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
ActorManager = {resolveActor = identity, getCreatureNode = identity, getCTNode = identity,
	isEqual = function(a,b) return a == b end, getCTNodeName = function(a) return a.path end}
ActorCommonManager = {getBonus = function(_, k) return ({HP=13, HT=12, ST=15})[k] or 0 end,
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
local private, added, cancel
EffectManager.message = function(_, _, gm) private = gm end
GameManager.setFunction("onEffectPreAdd", function(a)
	EffectManager.message("notice", a)
	return not cancel
end)
GameManager.setFunction("onEffectPostAdd", function(_, _, r) added = r.sSource end)
EffectQueryManager.onInit()
EffectVarManager.type = function(n) return type(n) == "table" and "databasenode" or type(n) end
EffectVarManager.onInit()
Session.IsHost = true
local g = EffectManagerGURPS4e
g.onInit()
local parse = EffectManager.parseEffectCompSimple
for _,tag in ipairs(g.getTags()) do
	local text = tag .. (tag == "IMMUNE" and ": shock" or ": 2")
	local comp = parse(text)
	local copy = parse(EffectManager.rebuildParsedEffectCompSimple(comp))
	assert(copy.type == tag and copy.mod == comp.mod, tag)
end
for _,s in ipairs({"DEF: /2 [up] dodge", "DMG: x2.5", "ATK: disabled ranged", "ST: =DX+2",
	"SKILL: =DX-4 Stealth, Climbing", "@HEAL: /2 fp", "MOVE: =0", "INJ: +2.4 [nearest]"}) do
	assert(EffectManager.rebuildParsedEffectCompSimple(parse(s)) == s, s)
end
assert(#parse("DMG: 4d+2").dice == 4 and parse("DMG: 4d+2").mod == 2)
assert(parse("INJ: 1d4+2").dice[1] == "d4")
assert(g.evalSetValue("Wrestling+2", {wrestling=11}, {"wrestling"}) == 13)
assert(g.roundValue(2.5, "nearest") == 3 and g.roundValue(2.9) == 2)
for tag,value in pairs({["[HT]"]=12, ["[HP]"]=13, ["[ST/5]"]=3}) do
	assert(ActorEffectManager.evalEffectTagsBonus(actor, tag) == value, tag)
end
assert(ActorEffectManager.evalEffectTagsBonus(actor, "[up]") == nil)
local key, name, neg = EffectQueryManager.checkConditionParse("!-2.5xHP")
assert(key == "HP" and name == "-2.5xHP" and neg)
assert(EffectQueryManager.checkConditionParse("NAME(Orc)") == "NAME")
print("PASS effect tags, round trips, GURPS dice, scores, rounding and HP descriptors")

local spent = 0
EffectManager.applyEffectExpiration = function() spent = spent + 1 end
nodes = {{label="MOVE: /2 [up]"}, {label="MOVE: 1"}, {label="MOVE: 2"}, {label="DEF: 2 dodge"}}
assert(g.getEffectMove(actor, "7") == "7")
assert(g.getEffectDefense(actor, "dodge", 9) == 11)
assert(spent == 0)
nodes = {{label="ATK: 2 ranged, !bow"}, {label="ATK: 1 self"}}
assert(g.getEffectAmounts(actor, "ATK", {"ranged"}, target).nAdd == 2)
assert(g.getEffectAmounts(actor, "ATK", {"ranged", "bow"}, actor).nAdd == 1)
assert(spent == 2)
nodes = {{label="IMMUNE: stunned"}}
assert(g.isImmuneToEffect(actor, {sName="Physical Stun; SKIPTURN"}))
assert(not g.isImmuneToEffect(actor, {sName="Prone"}))
assert(spent == 2)
-- IMMUNE uses the source as the opposing actor for targeted effects.
local targeted, matches = EffectManager.isTargetedEffect, EffectManager.isEffectTarget
EffectManager.isTargetedEffect = function() return true end
EffectManager.isEffectTarget = function(_, a) return a == target end
EffectManager.getSourceActor = function(r) return r.sSource == "caster" and target or actor end
assert(g.isImmuneToEffect(actor, {sName="Mental Stun", sSource="caster"}))
assert(not g.isImmuneToEffect(actor, {sName="Mental Stun", sSource="other"}))
EffectManager.isTargetedEffect, EffectManager.isEffectTarget = targeted, matches
local removed
EffectManager.removeEffectByNode = function(_, n) removed = n.path end
nodes = {{label="Kneeling",path="old"}, {label="Fall; Prone",path="new"}, {label="Shock",path="keep"}}
g.replaceGroupedEffects(actor, nodes[2])
assert(removed == "old")
print("PASS stacking, safe previews, filters, expiration, immunity and posture replacement")

for _,unit in ipairs({"hour","day","minute"}) do
	local r = {nDuration=2,sUnits=unit}
	EffectVarManager.onEffectAddSetupDuration(actor, r)
	assert(r.sUnits == "" and r.nDuration == (unit == "minute" and 120 or 2))
	if unit ~= "minute" then assert(r.sExpiration == unit) end
end
for _,exp in ipairs({"incstart","incend","hour","day","perm"}) do
	local r = {}
	g.onEffectTextDecode(g.onEffectTextEncode({sExpiration=exp}), r)
	assert(r.sExpiration == exp)
end
local counter = {duration=2}
g.incrementCounter(counter)
assert(counter.duration == 3)
local hidden = {label="Prone", isgmonly=1, isactive=1}
nodes = {hidden}
assert(EffectManager.getEffectStringConditions(hidden, true) == "")
assert(EffectManager.getEffectStringConditions(hidden, false) == "(Prone)")
cancel = true
assert(not GameManager.callFunction("onEffectPreAdd", actor, {sName="Prone"}) and private)
EffectManager.message("public", actor)
assert(not private)
local cost
EffectQueryManager.getActiveEffectCompsData = function() return {{type="FPCOST", mod=2, node=hidden}} end
InjuryManager.applyInjury = function(_,a,k,n,_,_,secret)
	assert(a==actor and k=="FP" and secret)
	cost = (cost or 0) + n
end
EffectManager.getSourceActor = function() return {hidden=true} end
local r = {sSource="hidden"}
GameManager.callFunction("onEffectPostAdd", actor, hidden, r)
assert(added == "" and r.sSource == "hidden" and cost == 2)
local damage, healing
ActionDamage.performOngoingRoll = function(_, s, _, secret) assert(secret) damage = s end
InjuryManager.performOngoingHealing = function(_, k) healing = k end
g.applyOngoingDamage(actor, {original="DMGO: 1d burn",node=hidden})
assert(damage == "1d burn")
g.applyOngoingFatigue(actor, {original="FATO: 1",node=hidden})
assert(damage == "1 fat")
g.applyOngoingHealing(actor, {remainder={"fp"},node=hidden})
assert(healing == "FP")
print("PASS time units, counters, secret notices, hidden sources, fatigue costs and ongoing effects")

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
assert(will.text == "Mental Stun (Will)" and will.getEffect().sName:find("RECOVER: Will", 1, true))
local clicked, dragged
ActorManager.getActiveActor = function() return actor end
ActionsManager.resolveAction = function(_, a, roll) assert(a == actor) clicked = roll end
ActionsManager.performAction = function(drag, _, roll) assert(drag == "drag") dragged = roll end
assert(will.onButtonPress() and will.onDragStart(nil, nil, nil, "drag"))
assert(clicked.sType == "effect" and clicked.sDesc == dragged.sDesc and clicked.sDesc:find("RECOVER: Will", 1, true))
ActionCore.setConditions({"zulu", "prone", "PRONE", "alpha", "pinned", "consciousness roll", "supine", "stunned"})
groups = openPresets()
assert(#groups == 2 and groups[1].title == "POSTURE" and #groups[1].buttons == 1)
assert(groups[2].title == "OTHER" and #groups[2].buttons == 3)
assert(groups[2].buttons[1].text == "Alpha" and groups[2].buttons[2].text == "Pinned" and groups[2].buttons[3].text == "Zulu")
print("PASS alphabetical condition groups, native click and drag, hidden presets, lights and extension fallback")
