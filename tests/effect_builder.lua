-- Parse, rebuild, describe and check effect text the way the Effect Builder does.
Interface = { getString = function(sKey) return builderStrings[sKey] or "" end }
Session = { IsHost = true }
DB = { addHandler = function() end }
ActorCommonManager = { getBonus = function() return 0 end, getEffectsBonus = function() return 0 end }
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
	{ "ATK(ranged): [MOS/2]", "add", "[MOS/2]", "ranged" },
	{ "DR: [MOS]", "add", "[MOS]", nil },
	{ "ST(knockdown): [-MOF2]", "add", "[-MOF2]", "knockdown" },
	{ "ATK(melee): x[MOV]", "multiply", "[MOV]", "melee" },
	{ "DR(torso): [ST/2]", "add", "[ST/2]", "torso" },
}) do
	local tPart = expectModifier(unpack(case, 1, 4))
	assert(not warnings(tPart):find("no amount", 1, true))
	assert(rebuild(tPart) == case[1], rebuild(tPart))
end
local ward = part("DR: [MOS]")
ward.tExcept = { "torso" }
assert(rebuild(ward) == "DR(!torso): [MOS]")
print("PASS roll margins in brackets are amounts, not filter words")

case("an edited part keeps bracket values beside other numbers and in formulas", function()
	for _,case in ipairs({
		{ "ATK: [MOS] +2", "add", "[MOS] +2" }, { "ATK: +2 [MOS]", "add", "+2 [MOS]" }, { "DMG: [ST/5] +1d", "add", "[ST/5] +1d" }, { "DR: 2 [ST/5]", "add", "2 [ST/5]" },
		{ "ATK: -[MOS]", "add", "-[MOS]" }, { "DR: {_([ST]+[HT])/2_} +1", "add", "{_([ST]+[HT])/2_} +1" },
		{ "MOVE: =[MOVE/2]", "set", "[MOVE/2]" }, { "ATK: =[DX]-2", "set", "[DX]-2" }, { "MOVE: =[MOVE]/2 [up]", "set", "[MOVE]/2" },
		{ "DMG: /[ST/5] [nearest]", "divide", "[ST/5]" }, { "ATK(melee): [MOS] +2 IF Prone", "add", "[MOS] +2", "melee" },
	}) do
		local tPart = expectModifier(unpack(case, 1, 4))
		assert(rebuild(tPart) == case[1], case[1] .. " became " .. rebuild(tPart))
	end
	assert(builder.describePart(part("DR: 2 [ST/5]")):find("2 [ST/5]", 1, true), builder.describePart(part("DR: 2 [ST/5]")))
end)

for _,case in ipairs({
	{ "DEF(parry): =Karate/2+3", "Karate/2+3", "parry" },
	{ "DEF(parry): =Karate", "Karate", "parry" },
	{ "DEF(parry,block): =Short Staff", "Short Staff", "parry|block" },
	{ "DEF(parry): =Short Staff/2 + 3", "Short Staff/2 + 3", "parry" },
	{ "DEF(parry): =Fast-Draw", "Fast-Draw", "parry" },
	{ "DEF(parry): =2+Karate", "2+Karate", "parry" },
	{ "DEF(parry): =(Karate+2)/2", "(Karate+2)/2", "parry" },
	{ "DEF(parry): =Karate x2", "Karate x2", "parry" },
	{ "ST(knockdown): =Wrestling+2", "Wrestling+2", "knockdown" },
	{ "ATK(ranged): =\"Guns (Pistol)\"", "\"Guns (Pistol)\"", "ranged" },
	{ "ATK(ranged): =Guns (Pistol)+1", "Guns (Pistol)+1", "ranged" },
	{ "ATK(melee): =Sword!/2", "Sword!/2", "melee" },
	{ "ATK(ranged): =DX/2+3", "DX/2+3", "ranged" },
	{ "ATK(\"sword\"): =DX", "DX", "\"sword\"" },
	{ "MOVE: =Basic Move/2", "Basic Move/2", nil },
	{ "ATK: =10", "10", nil },
	{ "HT: =Magic Resistance", "Magic Resistance", nil },
	{ "HT(recovery): =HT+3", "HT+3", "recovery" },
}) do
	local tPart = expectModifier(case[1], "set", case[2], case[3])
	assert(rebuild(tPart) == case[1], rebuild(tPart))
end
local karate = part("DEF(!parry)(self): =Karate/2+3")
assert(karate.sValue == "Karate/2+3" and karate.tExcept[1] == "parry" and karate.sSelf == "self")
assert(rebuild(karate) == "DEF(!parry)(self): =Karate/2+3")
local parry = part("DEF(parry): =Karate/2+3")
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

local cover = part("IF: !Cover(Heavy)")
assert(cover.tChecks[1].sCheck == "CONDITION" and cover.tChecks[1].bNot)
assert(rebuild(cover) == "IF: !Cover (Heavy)")
print("PASS the Effect Builder recognises compact condition names and preserves negation")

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
	for sName,sHandler in pairs({ category = "onCategoryChanged", tag = "onTagChanged", amount = "onLayoutChanged", applies = "onLayoutChanged", timing = "onLayoutChanged", onlyif = "onLayoutChanged",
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
	panel.timing.setValue("start")
	assert(rebuild(tPart) == "COST: 2 fp then hp on start", rebuild(tPart))
	panel.category.setValue("attack")
	assert(rebuild(tPart) == "ATK(attack,\"Lance, Heavy\",defense)(!ranged): +2" and not tPart.sTiming, rebuild(tPart))
	tPart = part("COST: 2 fp")
	panel.setPart(tPart)
	panel.tag.setValue("RECOVER")
	assert(table.concat(panel.timing.getValues(), "|") == "start|end" and panel.timing.getValue() == "end" and not panel.amount.isVisible() and not panel.applies.isVisible())
	panel.what.setValue("HT-2")
	panel.timing.setValue("start")
	assert(rebuild(tPart) == "RECOVER: HT-2 on start", rebuild(tPart))
	-- Picking an attribute keeps the modifier
	panel.what_suggestions.setItems({ { sValue = "Will" } })
	for typed,expected in pairs({["HT-2"] = "Will-2", ["HT −2"] = "Will −2", ["Per + 1"] = "Will + 1", ["-2"] = "Will-2", ["HT-[ST/5]"] = "Will-[ST/5]", ["HT [-MOF]"] = "Will [-MOF]", ["HT"] = "Will", [""] = "Will", ["HT on start"] = "Will", ["hp then fp"] = "Will", ["pi++"] = "Will", ["-1 burn"] = "Will"}) do
		panel.what.setValue(typed)
		panel.what_suggestions.setValue("Will")
		panel.addWhat()
		assert(panel.what.getValue() == expected and part(rebuild(tPart)).sKind == "modifier", typed .. ": " .. panel.what.getValue())
	end
	for value,count in pairs({["HT-2"] = 0, ["HT-[MOS]"] = 0, ["HT-[ST/5]"] = 1}) do
		panel.what.setValue(value)
		assert(#builder.getWarnings({ sName = "Test", tParts = { tPart } }, true) == count, value)
	end
	panel.tag.setValue("COST")
	assert(panel.timing.getValue() == "start" and panel.amount.isVisible())
	print("PASS the modifier editor edits costs, timings, a second filter and a part's own condition, and offers the rounding choices of the selected tag")
end

for _,word in ipairs({ "ability", "tech", "resistance", "recovery" }) do
	assert(StringManager.contains(builder.getSuggestions("CHECK"), word), word)
end
assert(builder.getTagCategory("REACH") == "reach" and StringManager.contains(builder.getSuggestions("REACH"), "melee")
	and not StringManager.contains(builder.getSuggestions("REACH"), "ranged"))
assert(StringManager.contains(builder.getSuggestions("WILL"), "resistance") and StringManager.contains(builder.getSuggestions("HT"), "recovery"))
print("PASS checks suggest the words for NPC abilities, techniques, resistance and stun recovery")

local function warns(text, words)
	return warnings(part(text)):find(words, 1, true) ~= nil
end
local function editedWarns(tag, amount, value)
	local tPart = builder.newPart("modifier")
	tPart.sTag, tPart.sAmount, tPart.sValue = tag, amount, value
	return warnings(tPart):find("does nothing", 1, true) ~= nil
end
assert(editedWarns("MOVE", "multiply", "0") and editedWarns("DMG", "add", "1d + 2") and editedWarns("ATK", "add", "two"))
assert(not editedWarns("MOVE", "multiply", "2") and not editedWarns("DMG", "add", "1d+2") and not editedWarns("DR", "add", "[WILL/5]"))
assert(not editedWarns("DEF", "set", "Karate/2+3") and not editedWarns("ATK", "disabled", ""))
local ownMove = builder.newPart("modifier")
ownMove.sTag, ownMove.sValue, ownMove.sSelf = "MOVE", "1", "self"
assert(warnings(ownMove):find("involves nobody else", 1, true) and not warns("ATK(self): +1", "involves nobody else"))
assert(not EffectSyntaxManager.hasOtherCombatant("MOVE") and EffectSyntaxManager.hasOtherCombatant("ATK"))
assert(editedWarns("ATK", "add", "1d") and warns("DR: 1d", "does nothing"))
print("PASS unreadable amounts and pointless self filters show warnings")

do
	local suggestions = builder.getCheckSuggestions("CONDITION")
	assert(StringManager.contains(suggestions, "Mental Stun") and not StringManager.contains(suggestions, "Mental Stun (Will)"))
	assert(StringManager.contains(suggestions, "Cover (Light)") and not StringManager.contains(suggestions, "Cover"))
	local weapon = { name = "Auto Pistol, 9mm", modes = { { name = "Shoot" } } }
	local bearer = { ["combat.rangedcombatlist"] = { weapon }, ["abilities.skilllist"] = { { name = "Guns (Pistol, Rifle)" } } }
	DB.getChildList = function(node, list) return node[list] or (list == "rangedmodelist" and node.modes) or {} end
	DB.getValue = function(node, field, default) return node[field] or default end
	local words = builder.getSuggestions("ATK", bearer)
	assert(StringManager.contains(words, "\"Auto Pistol, 9mm\"") and StringManager.contains(words, "\"Shoot\""))
	assert(StringManager.contains(builder.getSuggestions("SKILL", bearer), "\"Guns (Pistol, Rifle)\""))
	local excluded = part("SKILL(!\"Guns (Pistol, Rifle)\"): -2")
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
	"IMMUNE(shock,\"Poison Cloud\")", "IMMUNE(\"Shock\",\"Parry\")", "IMMUNE(stunned) IF Prone", "RECOVER: HT on end", "RECOVER: Will-2 on start IF !Unconscious",
	"COST: 1 fp", "COST: 1d+1 \"Power Stone\" then fp then hp on start", "GAIN(\"Healing\")(self): 2 hp on use IF Prone",
	"TAKEDMG: 1d-1 burn on start", "TAKEDMG(attack): 2d(2) pi++ on use", "TAKEDMG: 1d tox on expire", "TAKEDMG: 1d cut, 1d \"holy\" burn on start",
	"DMG(melee): +1 or +1 per 2 dice", "DMG: +1 per 2 dice [up]", "DMG: [ST/5] per die IF Prone",
	"REACH(spell,\"Staff\"): +2", "REACH: =2 IF Prone", "DR(torso)(cut): 3", "MOVE: /2 [up]", "ATK: disabled IF Prone",
}) do
	local tPart = part(text)
	assert(tPart.sKind == "modifier", text)
	assert(builder.buildPart(tPart) == text and rebuild(tPart) == text, text .. " -> " .. rebuild(tPart))
end
print("PASS filters, own conditions, costs and timings rebuild unchanged")

-- Conditions and module effects open and save unchanged, with and without editing, and show no warnings
local custom = { { label = " " }, { label = "zeal; ATK: +1" }, { label = "Aim; ATK(ranged): +3" }, {} }
for _,effect in pairs(customEffects) do table.insert(custom, { label = effect.sName }) end
DB.getValue = function(node, field, default) return node[field] or default end
DB.getChildrenGlobal = function(path) assert(path == "effects") return custom end
EffectVarManager.type = function(v) return (type(v) == "table") and "databasenode" or type(v) end
local starters = builder.getPresetItems()
local conditions = #DataCommon.conditionnames
assert(#starters == conditions + #custom - 2, "the blank effects were listed")
for i,name in ipairs(DataCommon.conditionnames) do assert(starters[i].sText == name, name) end
for i = conditions + 2,#starters do assert(starters[i - 1].sText:lower() <= starters[i].sText:lower(), starters[i].sText) end
assert(starters[conditions + 1].sText == "Aim" and starters[conditions + 1].sTooltip == "Aim; ATK(ranged): +1; STACK")
assert(starters[conditions + 2].sText == "Aim" and starters[conditions + 2].sTooltip == "Aim; ATK(ranged): +3")
assert(starters[#starters].sText == "zeal" and starters[#starters].sValue == "zeal; ATK: +1")
custom = {}
assert(#builder.getPresetItems() == conditions)
EffectVarManager.type = type
print("PASS the builder offers the conditions, then the campaign and module effects by name")

for _,item in ipairs(starters) do
	local model = builder.parseLabel(item.sValue)
	assert(builder.buildLabel(model) == item.sValue, item.sValue)
	for _,tPart in ipairs(model.tParts) do tPart.bEdited = true end
	assert(builder.buildLabel(model) == item.sValue, builder.buildLabel(model))
	local text = table.concat(builder.getWarnings(model, true, ""), "\n")
	assert(text == "", item.sValue .. ": " .. text)
end
print("PASS every condition and module effect opens and saves unchanged without warnings")

for text,words in pairs({
	["ATK(mele): +2"] = "does nothing", ["ATK: +2 melee"] = "does nothing", ["IMMUNE: tox"] = "does nothing", ["ATK[melee]: +2"] = "only a note", ["ATT(melee): +2"] = "only a note", ["HEALO: 1 fp"] = "only a note",
	["DR(torso,cut): 3"] = "DR(torso)(cut)", ["COST: 1 fp on use"] = "never happens", ["COST: 1 fp IFT Prone"] = "only \"on use\"", ["RECOVER: HT IFT Prone"] = "no other party",
	["ATK: +2 IF Sleepy"] = "not a known condition", ["ATK: +2 IF Sleepy (deep)"] = "has brackets", ["ATK: disabled IF Sleepy"] = "not a known condition",
	["IF: Sleepy"] = "\"Sleepy\" is not a known condition", ["DEF: [ST+2]"] = "[ST+2] cannot be worked out",
}) do
	assert(warns(text, words), text .. ": " .. warnings(part(text)))
end
assert(#builder.getWarnings(builder.parseLabel("Test; ATK: +2 IF Sleepy; ATK: +2")) == 1 and part("ATK: +2 IF Sleepy").sIfText == "Sleepy")
local onUse = { sName = "Test", tParts = { part("ATK: +2"), part("COST: 1 fp on use") } }
assert(#builder.getWarnings(onUse) == 0 and table.concat(builder.getWarnings(onUse, false, "single")):find("may never expire", 1, true))
assert(#builder.getWarnings({ sName = "Test", tParts = { part("ATK: +2"), part("COST(attack): 1 fp on use") } }, false, "single") == 0)
print("PASS mistakes, notes, unused costs and unknown conditions show warnings")

case("AFTER and conditions in a row are rules, not notes or empty conditions", function()
	local function labelWarnings(label)
		return table.concat(builder.getWarnings(builder.parseLabel(label), true, ""), "\n")
	end
	for _,label in ipairs({
		"Battle Draught; ST: +3; CHECK: +1; AFTER: 10 end; Exhausted; ST: -2", "Haste; MOVE: +2; AFTER: 10; Tired; MOVE: -1",
		"Brawler; IF: Prone; IFT: Stunned; ATK: +2", "Brawler; IF: Prone; ATK: +2; ELSE; IF: Shock; ATK: +1",
	}) do
		assert(labelWarnings(label) == "", label .. ": " .. labelWarnings(label))
	end
	assert(labelWarnings("Haste; MOVE: +2; AFTER: [HT] end; Tired; MOVE: -1") == "")
	assert(labelWarnings("Haste; MOVE: +2; AFTER: 1 minute; Tired; MOVE: -1") == builderStrings.effect_syntax_error_after)
	for _,label in ipairs({
		"Brawler; ATK: +2; IF: Prone; IFT: Stunned", "Brawler; IF: Prone; ELSE; ATK: +2", "Brawler; IF: Prone; IFT: Stunned; ELSEIF: Shock; ATK: +2",
	}) do
		assert(labelWarnings(label) == builderStrings.effect_builder_warn_emptycondition, label .. ": " .. labelWarnings(label))
	end
end)
