-- Parse, rebuild, describe and check effect text the way the Effect Builder does.
Interface = { getString = function(sKey) return builderStrings[sKey] or "" end }
Session = { IsHost = true }
DB = { addHandler = function() end }
EffectVarManager.type = type
EffectQueryManager.onInit()
EffectVarManager.onInit()
EffectManagerGURPS4e.onInit()
local builder = EffectBuilderManager

local function part(text)
	return builder.parsePart(text)
end
local function rebuild(tPart)
	tPart.bEdited = true
	return builder.buildPart(tPart)
end
local function warnings(tPart)
	return table.concat(builder.getWarnings({ sName = "Test", tParts = { tPart } }), "\n")
end
local function expectModifier(text, amount, value, only)
	local tPart = part(text)
	assert(tPart.sKind == "modifier" and tPart.sAmount == amount and tPart.sValue == value and table.concat(tPart.tOnly, "|") == (only or ""),
		string.format("%s: %s <%s> <%s>", text, tPart.sAmount, tPart.sValue, table.concat(tPart.tOnly, "|")))
	return tPart
end

for _,case in ipairs({
	{ "ATK: [MOS/2] ranged", "add", "[MOS/2]", "ranged", "ATK(ranged): [MOS/2]" },
	{ "DR: [MOS]", "add", "[MOS]", nil, "DR: [MOS]" },
	{ "ST: [-MOF2] knockdown", "add", "[-MOF2]", "knockdown", "ST(knockdown): [-MOF2]" },
	{ "ATK: x[MOV] melee", "multiply", "[MOV]", "melee", "ATK(melee): x[MOV]" },
	{ "DR: [ST/2] torso", "add", "[ST/2]", "torso", "DR(torso): [ST/2]" },
}) do
	local tPart = expectModifier(unpack(case, 1, 4))
	assert(not warnings(tPart):find("no amount", 1, true))
	assert(rebuild(tPart) == case[5], rebuild(tPart))
	expectModifier(case[5], unpack(case, 2, 4))
end
local ward = part("DR: [MOS]")
ward.tExcept = { "torso" }
assert(rebuild(ward) == "DR(!torso): [MOS]")
print("PASS roll margins in brackets are amounts, not filter words")

for _,case in ipairs({
	{ "DEF: =Karate/2+3 parry", "Karate/2+3", "parry", "DEF(parry): =Karate/2+3" },
	{ "DEF: =Karate parry", "Karate", "parry", "DEF(parry): =Karate" },
	{ "DEF: =Short Staff parry, block", "Short Staff", "parry|block", "DEF(parry,block): =Short Staff" },
	{ "DEF: =Short Staff/2 + 3 parry", "Short Staff/2 + 3", "parry", "DEF(parry): =Short Staff/2 + 3" },
	{ "DEF: =Fast-Draw parry", "Fast-Draw", "parry", "DEF(parry): =Fast-Draw" },
	{ "DEF: =2+Karate parry", "2+Karate", "parry", "DEF(parry): =2+Karate" },
	{ "DEF: =(Karate+2)/2 parry", "(Karate+2)/2", "parry", "DEF(parry): =(Karate+2)/2" },
	{ "DEF: =Karate x2 parry", "Karate x2", "parry", "DEF(parry): =Karate x2" },
	{ "ST: =Wrestling+2 knockdown", "Wrestling+2", "knockdown", "ST(knockdown): =Wrestling+2" },
	{ "ATK: =\"Guns (Pistol)\" ranged", "\"Guns (Pistol)\"", "ranged", "ATK(ranged): =\"Guns (Pistol)\"" },
	{ "ATK: =Guns (Pistol)+1 ranged", "Guns (Pistol)+1", "ranged", "ATK(ranged): =Guns (Pistol)+1" },
	{ "ATK: =Sword!/2 melee", "Sword!/2", "melee", "ATK(melee): =Sword!/2" },
	{ "ATK: =DX/2+3 ranged", "DX/2+3", "ranged", "ATK(ranged): =DX/2+3" },
	{ "ATK: =DX sword", "DX", "\"sword\"", "ATK(\"sword\"): =DX" },
	{ "MOVE: =Basic Move/2", "Basic Move/2", nil, "MOVE: =Basic Move/2" },
	{ "ATK: =10", "10", nil, "ATK: =10" },
	{ "HT: =Magic Resistance", "Magic Resistance", nil, "HT: =Magic Resistance" },
	{ "HT: =HT+3 recovery", "HT+3", "recovery", "HT(recovery): =HT+3" },
}) do
	local tPart = expectModifier(case[1], "set", case[2], case[3])
	assert(rebuild(tPart) == case[4], rebuild(tPart))
	expectModifier(case[4], "set", case[2], case[3])
end
local karate = part("DEF: =Karate/2+3 !parry, self")
assert(karate.sValue == "Karate/2+3" and karate.tExcept[1] == "parry" and karate.sSelf == "self")
assert(rebuild(karate) == "DEF(!parry)(self): =Karate/2+3")
local parry = part("DEF: =Karate/2+3 parry")
table.insert(parry.tOnly, "block")
assert(rebuild(parry) == "DEF(parry,block): =Karate/2+3")
print("PASS formulas with ability names keep their filters separate")

local function check(value, invert)
	return { sKind = "conditional", sKeyword = "IF", tChecks = { { sCheck = "HP", sValue = value, bNot = invert } }, bEdited = true }
end
for _,value in ipairs({ "0", "-1", "5" }) do
	assert(warnings(check(value)):find("not an HP level", 1, true), value)
	assert(warnings(check(value, true)):find("not an HP level", 1, true), value)
end
for _,value in ipairs({ "-1HP", "-0HP", "-2 x HP" }) do
	assert(not warnings(check(value)):find("not an HP level", 1, true), value)
end
print("PASS an HP check without a multiple of HP shows a warning")

assert(table.concat(builder.getAmountKinds("DMGRED"), ",") == "add,divide")
assert(table.concat(builder.getAmountKinds("VULN"), ",") == "add,multiply")
assert(table.concat(builder.getAmountKinds("ATK"), ",") == "add,multiply,divide,set,disabled")
local function expectFactor(text, amount, value, description, inert)
	local tPart = expectModifier(text, amount, value)
	assert(builder.describePart(tPart) == description, builder.describePart(tPart))
	assert((warnings(tPart):find("above 1", 1, true) ~= nil) == inert, text)
end
expectFactor("DMGRED: /2", "divide", "2", "Injury divided by 2", false)
expectFactor("DMGRED: 2", "add", "2", "Injury divided by 2", false)
expectFactor("DMGRED: x0.5", "divide", "2", "Injury divided by 2", false)
expectFactor("DMGRED: x2", "divide", "0.5", "Injury divided by 0.5", true)
expectFactor("VULN: x2", "multiply", "2", "Penetrating damage multiplied by 2", false)
expectFactor("VULN: /2", "multiply", "0.5", "Penetrating damage multiplied by 0.5", true)
assert(builder.describePart(part("ATK: /2")) == builderStrings.effect_builder_tag_atk:gsub("^%l", string.upper) .. " divided by 2")
assert(builder.describePart(part("DMGRED: /2 [down]")) == "Injury divided by 2, rounded down" and rebuild(part("DMGRED: /2 [down]")) == "DMGRED: /2 [down]")
local function roundings(tag)
	local tValues = {}
	for _,tChoice in ipairs(builder.getRoundingChoices(tag)) do
		assert(tChoice.sText ~= "" and tChoice.sTooltip ~= "")
		table.insert(tValues, tChoice.sText .. "=" .. tChoice.sValue)
	end
	return table.concat(tValues, "|")
end
assert(roundings("VULN") == "Down=|Up=up|To nearest=nearest" and roundings("DMGRED") == "Up=|Down=down|To nearest=nearest")
print("PASS Damage Reduction divides and rounds up, and Vulnerability multiplies and rounds down")

do
	local panel = modifierPanel
	local window = { getBearerNode = function() end, onPartChanged = function() end }
	-- Like CoreRPG's combo box, a value that is not in the list becomes empty.
	local function control(sHandler)
		local sValue, tItems = "", nil
		local bVisible = true
		local c = { setVisible = function(b) bVisible = b end, isVisible = function() return bVisible end, refreshDisplay = function() end }
		c.setItems = function(t) tItems = t end
		c.getValues = function()
			local tValues = {}
			for i,tItem in ipairs(tItems or {}) do tValues[i] = tItem.sValue end
			return tValues
		end
		c.getValueCount = function() return #(tItems or {}) end
		c.getValue = function() return sValue end
		c.setValue = function(s)
			s = (not tItems or StringManager.contains(c.getValues(), s)) and s or ""
			if s ~= sValue then
				sValue = s
				if sHandler then panel[sHandler]() end
			end
		end
		return c
	end
	for sName,sHandler in pairs({ category = "onCategoryChanged", tag = "onTagChanged", amount = "onAmountChanged", applies = "onLayoutChanged", timing = "onLayoutChanged", onlyif = "onLayoutChanged",
			value = "onFieldChanged", round = "onFieldChanged", words = "onFieldChanged", also = "onFieldChanged", selftarget = "onFieldChanged",
			what = "onFieldChanged", onlyif_text = "onFieldChanged" }) do
		panel[sName] = control(sHandler)
	end
	for _,sName in ipairs({ "suggestions", "tag_label", "amount_label", "round_label", "words_label", "suggestions_label", "selftarget_label", "what_label", "what_suggestions", "timing_label",
			"applies_label", "also_label", "also_suggestions", "onlyif_label" }) do
		panel[sName] = control()
	end
	panel.self, panel.parentcontrol = panel, { window = window }
	panel.onInit()
	local tPart = part("DMGRED: /2 [down]")
	panel.setPart(tPart)
	assert(panel.round.getValue() == "down" and table.concat(panel.round.getValues(), "|") == "|down|nearest")
	panel.tag.setValue("VULN")
	assert(tPart.sTag == "VULN" and tPart.sRound == "" and table.concat(panel.round.getValues(), "|") == "|up|nearest")
	panel.round.setValue("nearest")
	panel.tag.setValue("DMGRED")
	assert(tPart.sTag == "DMGRED" and tPart.sRound == "nearest")
	panel.setPart(part("DEF(parry)(\"Karate\",!\"Judo\")(self): +2 IF Prone"))
	assert(panel.words.getValue() == "parry" and panel.also.getValue() == "\"Karate\", !\"Judo\"" and panel.selftarget.getValue() == "self")
	assert(panel.onlyif.getValue() == "IF" and panel.onlyif_text.getValue() == "Prone" and panel.onlyif_text.isVisible())
	tPart = part("COST: 2 fp")
	panel.setPart(tPart)
	assert(panel.what.isVisible() and panel.what.getValue() == "fp" and panel.timing.getValue() == "add" and not panel.applies.isVisible())
	panel.timing.setValue("use")
	assert(panel.applies.isVisible() and not panel.words.isVisible())
	panel.applies.setValue("only")
	panel.words.setValue("attack, \"Lance, Heavy\"")
	panel.also.setValue("!ranged")
	panel.what_suggestions.setItems({ { sValue = "hp" } })
	panel.what_suggestions.setValue("hp")
	panel.addWhat()
	assert(rebuild(tPart) == "COST(attack,\"Lance, Heavy\")(!ranged): 2 fp then hp on use", rebuild(tPart))
	panel.suggestions.setItems({ { sValue = "defense" } })
	panel.suggestions.setValue("defense")
	panel.addWord(panel.words, panel.suggestions)
	assert(panel.words.getValue() == "attack, \"Lance, Heavy\", defense" and panel.suggestions.getValue() == "")
	panel.timing.setValue("turn")
	assert(rebuild(tPart) == "COST: 2 fp then hp on turn", rebuild(tPart))
	panel.category.setValue("attack")
	assert(rebuild(tPart) == "ATK(attack,\"Lance, Heavy\",defense)(!ranged): +2" and not tPart.sTiming, rebuild(tPart))
	print("PASS the modifier editor edits costs, timings, a second filter and a part's own condition, and offers the rounding choices of the selected tag")
end

for _,word in ipairs({ "ability", "tech", "resistance", "recovery" }) do
	assert(StringManager.contains(builder.getSuggestions("CHECK"), word), word)
end
assert(StringManager.contains(builder.getSuggestions("WILL"), "resistance") and StringManager.contains(builder.getSuggestions("HT"), "recovery"))
print("PASS checks suggest the words for NPC abilities, techniques, resistance and stun recovery")

local function warns(text, words)
	return warnings(part(text)):find(words, 1, true) ~= nil
end
local function editedWarns(tag, amount, value)
	local tPart = builder.newPart("modifier")
	tPart.sTag, tPart.sAmount, tPart.sValue = tag, amount, value
	return warnings(tPart):find("cannot be read", 1, true) ~= nil
end
assert(editedWarns("MOVE", "multiply", "0") and editedWarns("DMG", "add", "1d + 2") and editedWarns("ATK", "add", "two"))
assert(not editedWarns("MOVE", "multiply", "2") and not editedWarns("DMG", "add", "1d+2") and not editedWarns("DR", "add", "[WILL/5]"))
assert(not editedWarns("DEF", "set", "Karate/2+3") and not editedWarns("ATK", "disabled", ""))
assert(warns("MOVE: +1 self", "involves nobody else") and not warns("ATK: +1 self", "involves nobody else"))
assert(not builder.hasOtherParticipant("MOVE") and builder.hasOtherParticipant("ATK"))
print("PASS unreadable amounts and pointless self filters show warnings")

do
	local suggestions = builder.getCheckSuggestions("CONDITION")
	assert(StringManager.contains(suggestions, "Mental Stun") and not StringManager.contains(suggestions, "Mental Stun (Will)"))
	local weapon = { name = "Auto Pistol, 9mm", modes = { { name = "Shoot" } } }
	local bearer = { ["combat.rangedcombatlist"] = { weapon }, ["abilities.skilllist"] = { { name = "Guns (Pistol, Rifle)" } } }
	DB.getChildList = function(node, list) return node[list] or (list == "rangedmodelist" and node.modes) or {} end
	DB.getValue = function(node, field, default) return node[field] or default end
	local words = builder.getSuggestions("ATK", bearer)
	assert(StringManager.contains(words, "\"Auto Pistol, 9mm\"") and StringManager.contains(words, "\"Shoot\""))
	assert(StringManager.contains(builder.getSuggestions("SKILL", bearer), "\"Guns (Pistol, Rifle)\""))
	local excluded = part("SKILL: -2 !Guns (Pistol, Rifle)")
	excluded.sValue = "-3"
	assert(rebuild(excluded) == "SKILL(!\"Guns (Pistol, Rifle)\"): -3", rebuild(excluded))
	print("PASS suggestions leave out unusable conditions and keep names with commas together")
end

-- Text in the new form survives a rebuild
for _,text in ipairs({
	"ATK(melee,ranged)(\"Broadsword\",\"Axe/Mace\"): +2",
	"CHECK(dx,iq,will,per,ability,!resistance,!recovery): -1",
	"DEF(parry)(!unbalanced)(self): +1 IFT Prone",
	"ATK(!self): -2 IF !Physical Stun AND Shock",
	"DMG(cut)(\"Longsword\"): +1d [up]",
	"IMMUNE(shock,\"Poison Cloud\")", "IMMUNE(\"Shock\",\"Parry\")", "IMMUNE(stun) IF Prone",
	"COST: 1 fp", "COST: 1d+1 \"Power Stone\" then fp then hp on turn", "GAIN(\"Healing\")(self): 2 hp on use IF Prone",
	"TAKEDMG: 1d-1 burn on turn", "TAKEDMG(attack): 2d(2) pi++ on use", "TAKEDMG: 1d tox on expire", "TAKEDMG: 1d cut, 1d \"holy\" burn on turn",
	"DR(torso)(cut): 3", "MOVE: /2 [up]", "ATK: disabled IF Prone",
}) do
	local tPart = part(text)
	assert(tPart.sKind == "modifier", text)
	assert(builder.buildPart(tPart) == text and rebuild(tPart) == text, text .. " -> " .. rebuild(tPart))
end
print("PASS filters, own conditions, costs and timings rebuild unchanged")

-- Built-in effects open and save unchanged, with and without editing, and show no warnings
for _,item in ipairs(builder.getPresetItems()) do
	local model = builder.parseLabel(item.sValue)
	assert(builder.buildLabel(model) == item.sValue, item.sValue)
	for _,tPart in ipairs(model.tParts) do tPart.bEdited = true end
	assert(builder.buildLabel(model) == item.sValue, builder.buildLabel(model))
	local text = table.concat(builder.getWarnings(model, true, ""), "\n")
	assert(text == "", item.sValue .. ": " .. text)
end
print("PASS every built-in effect opens and saves unchanged without warnings")

local function convert(text)
	local model = builder.parseLabel(text)
	builder.convertModel(model)
	return builder.buildLabel(model), table.concat(builder.getWarnings(model, false, ""), "\n")
end
for old,new in pairs({
	["Rage; ATK: +2 melee; DEF: -2"] = "Rage; ATK(melee): +2; DEF: -2",
	["Ward; IMMUNE: shock, stun"] = "Ward; IMMUNE(shock,stun)",
	["Drill; SKILL: +1 Broadsword"] = "Drill; SKILL(\"Broadsword\"): +1",
	["Style; DEF: +1 parry, self; IF: Prone; ATK: -4 melee"] = "Style; DEF(parry)(self): +1; IF: Prone; ATK(melee): -4",
	["Grab; CHECK: -4 dx; ATK: -4"] = "Grab; CHECK(dx,!attack): -4; ATK: -4", ["Grab; CHECK: -4 dx, attack"] = "Grab; CHECK(dx,attack): -4",
	["New; ATK(melee): +2; note"] = "New; ATK(melee): +2; note",
}) do
	local text, warned = convert(old)
	assert(text == new and warned == "", text .. " / " .. warned)
end
local unclear, warned = convert("Drill; SKILL: +1 Broadsword, Shortsword; DEF: +1 parry")
assert(unclear == "Drill; SKILL: +1 Broadsword, Shortsword; DEF(parry): +1" and warned:find("Check the names", 1, true), unclear .. warned)
unclear, warned = convert("Odd; DR: 2 dodge")
assert(unclear == "Odd; DR: 2 dodge" and warned:find("was left alone", 1, true), unclear .. warned)
for _,text in ipairs({"Odd; CHECK: -1 dx, melee", "Odd; CHECK: -1 !dx", "Odd; CHECK: -1 attack, !dx", "Odd; CHECK: -1 dx, Broadsword"}) do
	unclear, warned = convert(text)
	assert(unclear == text and warned ~= "", unclear .. warned)
end
print("PASS Convert rewrites the earlier form and leaves unclear parts alone")

for text,words in pairs({
	["ATK(mele): +2"] = "does nothing", ["ATK[melee]: +2"] = "only a note", ["ATT(melee): +2"] = "only a note", ["HEALO: 1 fp"] = "only a note",
	["DR(torso,cut): 3"] = "DR(torso)(cut)", ["COST: 1 fp on use"] = "never happens", ["COST: 1 fp IFT Prone"] = "only \"on use\"",
	["ATK: +2 IF Sleepy"] = "not a known condition",
}) do
	assert(warns(text, words), text .. ": " .. warnings(part(text)))
end
local onUse = { sName = "Test", tParts = { part("ATK: +2"), part("COST: 1 fp on use") } }
assert(#builder.getWarnings(onUse) == 0 and table.concat(builder.getWarnings(onUse, false, "single")):find("may never expire", 1, true))
print("PASS mistakes, notes, unused costs and unknown conditions show warnings")
