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
	assert(tPart.sAmount == amount and tPart.sValue == value and table.concat(tPart.tOnly, "|") == (only or ""),
		string.format("%s: %s <%s> <%s>", text, tPart.sAmount, tPart.sValue, table.concat(tPart.tOnly, "|")))
	return tPart
end

for _,case in ipairs({
	{ "ATK: [MOS/2] ranged", "add", "[MOS/2]", "ranged" },
	{ "DR: [MOS]", "add", "[MOS]" },
	{ "ST: [-MOF2] knockdown", "add", "[-MOF2]", "knockdown" },
	{ "ATK: x[MOV] melee", "multiply", "[MOV]", "melee" },
	{ "DR: [ST/2] torso", "add", "[ST/2]", "torso" },
}) do
	local tPart = expectModifier(unpack(case))
	assert(not warnings(tPart):find("no amount", 1, true))
	assert(rebuild(tPart) == case[1], rebuild(tPart))
end
local ward = part("DR: [MOS]")
ward.tExcept = { "torso" }
assert(rebuild(ward) == "DR: [MOS] !torso")
print("PASS roll margins in brackets are amounts, not filter words")

for _,case in ipairs({
	{ "DEF: =Karate/2+3 parry", "Karate/2+3", "parry" },
	{ "DEF: =Karate parry", "Karate", "parry" },
	{ "DEF: =Short Staff parry, block", "Short Staff", "parry|block" },
	{ "DEF: =Short Staff/2 + 3 parry", "Short Staff/2 + 3", "parry" },
	{ "DEF: =Fast-Draw parry", "Fast-Draw", "parry" },
	{ "DEF: =2+Karate parry", "2+Karate", "parry" },
	{ "DEF: =(Karate+2)/2 parry", "(Karate+2)/2", "parry" },
	{ "DEF: =Karate x2 parry", "Karate x2", "parry" },
	{ "ST: =Wrestling+2 knockdown", "Wrestling+2", "knockdown" },
	{ "ATK: =\"Guns (Pistol)\" ranged", "\"Guns (Pistol)\"", "ranged" },
	{ "ATK: =Guns (Pistol)+1 ranged", "Guns (Pistol)+1", "ranged" },
	{ "ATK: =Sword!/2 melee", "Sword!/2", "melee" },
	{ "ATK: =DX/2+3 ranged", "DX/2+3", "ranged" },
	{ "ATK: =DX sword", "DX", "sword" },
	{ "MOVE: =Basic Move/2", "Basic Move/2" },
	{ "ATK: =10", "10" },
	{ "HT: =Magic Resistance", "Magic Resistance" },
	{ "HT: =HT+3 recovery", "HT+3", "recovery" },
}) do
	local tPart = expectModifier(case[1], "set", case[2], case[3])
	assert(rebuild(tPart) == case[1], rebuild(tPart))
end
local karate = part("DEF: =Karate/2+3 !parry, self")
assert(karate.sValue == "Karate/2+3" and karate.tExcept[1] == "parry" and karate.sSelf == "self")
local parry = part("DEF: =Karate/2+3 parry")
table.insert(parry.tOnly, "block")
assert(rebuild(parry) == "DEF: =Karate/2+3 parry, block")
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
	-- Like CoreRPG's combo box, a value that is not in the list becomes empty.
	local function control(sHandler)
		local sValue, tItems = "", nil
		local c = { setVisible = function() end, isVisible = function() return true end, refreshDisplay = function() end }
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
	for sName,sHandler in pairs({ category = "onCategoryChanged", tag = "onTagChanged", amount = "onAmountChanged", applies = "onAppliesChanged",
			value = "onFieldChanged", round = "onFieldChanged", words = "onFieldChanged", selftarget = "onFieldChanged" }) do
		panel[sName] = control(sHandler)
	end
	for _,sName in ipairs({ "suggestions", "tag_label", "amount_label", "round_label", "words_label", "suggestions_label", "selftarget_label" }) do
		panel[sName] = control()
	end
	panel.self, panel.parentcontrol = panel, { window = { getBearerNode = function() end, onPartChanged = function() end } }
	panel.onInit()
	local tPart = part("DMGRED: /2 [down]")
	panel.setPart(tPart)
	assert(panel.round.getValue() == "down" and table.concat(panel.round.getValues(), "|") == "|down|nearest")
	panel.tag.setValue("VULN")
	assert(tPart.sTag == "VULN" and tPart.sRound == "" and table.concat(panel.round.getValues(), "|") == "|up|nearest")
	panel.round.setValue("nearest")
	panel.tag.setValue("DMGRED")
	assert(tPart.sTag == "DMGRED" and tPart.sRound == "nearest")
	print("PASS the modifier editor offers the rounding choices of the selected tag")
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
assert(warns("def: +2 dodge", "Write DEF in capitals") and not warns("DEF: +2 dodge", "in capitals"))
assert(warns("HEALO: 1 self", "involves nobody else") and not warns("HEAL: +1 self", "involves nobody else"))
assert(not builder.hasOtherParticipant("MOVE") and builder.hasOtherParticipant("ATK"))
print("PASS unreadable amounts, lowercase tags and pointless self filters show warnings")

do
	local suggestions = builder.getCheckSuggestions("CONDITION")
	assert(StringManager.contains(suggestions, "Mental Stun") and not StringManager.contains(suggestions, "Mental Stun (Will)"))
	local weapon = { name = "Auto Pistol, 9mm", modes = { { name = "Shoot" } } }
	local bearer = { ["combat.rangedcombatlist"] = { weapon }, ["abilities.skilllist"] = { { name = "Guns (Pistol, Rifle)" } } }
	DB.getChildList = function(node, list) return node[list] or (list == "rangedmodelist" and node.modes) or {} end
	DB.getValue = function(node, field, default) return node[field] or default end
	local words = builder.getSuggestions("ATK", bearer)
	assert(StringManager.contains(words, "(Auto Pistol, 9mm)") and StringManager.contains(words, "Shoot"))
	assert(StringManager.contains(builder.getSuggestions("SKILL", bearer), "Guns (Pistol, Rifle)"))
	local excluded = part("SKILL: -2 !Guns (Pistol, Rifle)")
	excluded.sValue = "-3"
	assert(rebuild(excluded) == "SKILL: -3 !Guns (Pistol, Rifle)")
	print("PASS suggestions leave out unusable conditions and keep names with commas together")
end
