-- Use dotted field names and ordered child lists for old character exports.
local scans = {}
DB = {
	getChild = function(node, key) return node[key] end,
	getType = function(field) return type(field) == "table" and "formattedtext" or type(field) end,
	getValue = function(node, key, default) return node[key] or default end,
	getChildList = function(node, key)
		if not key then return {} end
		scans[key] = (scans[key] or 0) + 1
		return node[key] or {}
	end,
	createChild = function(node, key)
		key = key or #node + 1
		node[key] = node[key] or {}
		return node[key]
	end,
	deleteChild = function(node, key) node[key] = nil end,
	setValue = function(node, key, kind, value)
		assert(value ~= nil, key)
		node[key] = value
	end,
}
local version = VersionManagerGURPS4e
local old = {
	languagelist = {{language_name="Latin", language_spoken="Broken", language_points=1}},
	handweaponlist = {
		{handweapon_name="Sword", handweapon_mode="Swing"},
		{handweapon_name="Spear", handweapon_mode="Throw"},
		{handweapon_name="Sword", handweapon_mode="Thrust"},
		{handweapon_mode="Kick"},
	},
	["combat.meleecombatlist"] = {{name="Spear", text="keep"}},
	inventorylist = {
		{inventory_name="Rations", inventory_quantity=3, inventory_weight=6, inventory_cost="12"},
		{inventory_name="Gem", inventory_quantity=1, inventory_weight=0, inventory_cost="varies"},
		{name="Map", weight=1, count=2, cost="20"},
		{inventory_name="Bag", inventory_weight="unknown", inventory_quantity="several", inventory_cost="40"},
	},
}
version.migrateChar3(old)
local language = old["traits.languagelist"][1]
assert(not old.languagelist and language.name == "Latin" and language.spoken == "Broken" and language.points == 1)
local weapons = old["combat.meleecombatlist"]
assert(not old.handweaponlist and #weapons == 3 and scans["combat.meleecombatlist"] == 1)
assert(weapons[1].text == "keep" and weapons[1].meleemodelist[1].name == "Throw")
assert(weapons[2].meleemodelist[1].name == "Swing" and weapons[2].meleemodelist[2].name == "Thrust")
assert(weapons[3].name == "Kick")
local food, gem, map = unpack(old.inventorylist)
assert(food.count == 3 and food.weight == 2 and tonumber(food.cost) == 4 and not food.inventory_name)
assert(gem.cost == "varies" and map.name == "Map" and map.cost == "20" and map.count == 2)
version.migrateChar3(old)
local bag = old.inventorylist[4]
assert(bag.name == "Bag" and bag.inventory_weight == "unknown" and bag.inventory_quantity == "several" and bag.cost == "40")
print("PASS legacy imports keep languages, weapon modes, nonnumeric prices and current inventory")

local ancient = {
	handweaponlist = {{handweapon_damage="2d cut"}, {handweapon_damage="1d cr"}, {handweapon_skilllevel=0}},
	maincategorylist = {{name="id-1"}},
	["maincategorylist.id-1.attributelist"] = {{skill_name="Stealth", skill_level=12, skill_type="DX/A", skill_points=2}},
	points_cost_totals = {}, ["points_cost_totals.unspent_points"] = 7,
}
DB.getName = function(node) return node.name end
Interface = {getString = function(key) return assert(key == "gurps_equipment_unnamed" and "Unnamed item") end}
version.migrateChar3(ancient)
weapons = ancient["combat.meleecombatlist"]
assert(#weapons == 2 and weapons[1].name == "Unnamed item" and weapons[2].name == "Unnamed item")
assert(weapons[1].meleemodelist[1].damage == "2d cut" and weapons[2].meleemodelist[1].damage == "1d cr")
local stealth = ancient["abilities.skilllist"][1]
assert(stealth.name == "Stealth" and stealth.level == 12 and stealth.points == 2)
assert(ancient["pointtotals.unspentpoints"] == 7)
local stray = {["pointtotals.unspent"]=5}
version.migrateChar12(stray)
assert(stray["pointtotals.unspentpoints"] == 5 and not stray["pointtotals.unspent"])
print("PASS the oldest characters keep unnamed weapons, recategorised skills and unspent points")

local modern = {
	attributes={}, ["attributes.hitpoints"]=14, ["attributes.hps"]=8, ["attributes.injury"]=6,
	["attributes.fatiguepoints"]=11, ["attributes.fps"]=9, ["attributes.fatigue"]=2,
	inventorylist={{name="Wand", isidentified=0}},
	["abilities.skilllist"]={{level=13, level_adj=2, text={bold="keep"}}},
	["abilities.powerlist"]={{level=14, level_adj=1}},
	["abilities.otherlist"]={{level=12, otherlevel=9}},
}
version.updateChar(modern, nil)
assert(modern["attributes.hitpoints"] == 14 and modern["attributes.hps"] == 8 and modern["attributes.injury"] == 6)
assert(modern["attributes.fatiguepoints"] == 11 and modern["attributes.fps"] == 9 and modern["attributes.fatigue"] == 2)
assert(modern.inventorylist[1].name == "Wand" and modern.inventorylist[1].isidentified == 0)
local skill = modern["abilities.skilllist"][1]
assert(skill.text.bold == "keep" and skill.level_adj == 2)
assert(modern["abilities.powerlist"][1].level_adj == 1 and modern["abilities.otherlist"][1].otherlevel == 9)
local legacy = {attributes={}, ["attributes.hps"]=14, ["attributes.current_hps"]=8}
version.updateChar(legacy, nil)
assert(legacy["attributes.hitpoints"] == 14 and legacy["attributes.hps"] == 8 and legacy["attributes.injury"] == 6)
print("PASS unversioned imports distinguish current and legacy HP and preserve existing adjustments")

local sparse = {attributes={}, encumbrance={}, ["attributes.move"]="5", ["encumbrance.enc_0"]=1}
version.updateChar(sparse, nil)
assert(sparse["attributes.move"] == "5" and sparse["encumbrance.enc_0"] == 1)
local negative = {attributes={}, ["attributes.hitpoints"]=12, ["attributes.hps"]=-2}
version.updateChar(negative, nil)
assert(negative["attributes.hps"] == -2 and negative["attributes.injury"] == 14)
print("PASS sparse unversioned characters keep Move, encumbrance and negative HP")

local partial = {
	attributes={}, ["attributes.hitpoints"]=14, ["attributes.fatiguepoints"]=11, ["attributes.fatigue"]=3,
	["abilities.skilllist"]={{type="DX/Average"}, {type="DX/A+1"}, {type="IQ/Hard (custom)"}},
}
version.updateChar(partial, nil)
assert(partial["attributes.hps"] == 14 and partial["attributes.injury"] == 0)
assert(partial["attributes.fps"] == 8 and partial["attributes.fatigue"] == 3)
local depleted = {attributes={}, ["attributes.hps"]=14, ["attributes.current_hps"]=0, ["attributes.fps"]=11}
version.updateChar(depleted, 3)
assert(depleted["attributes.hps"] == 0 and depleted["attributes.injury"] == 14)
assert(depleted["attributes.fps"] == 11 and depleted["attributes.fatigue"] == 0)
print("PASS missing current pools use maxima less recorded damage and explicit zero stays depleted")
local types = partial["abilities.skilllist"]
assert(types[1].type == "DX/A" and types[2].type == "DX/A+1" and types[3].type == "IQ/Hard (custom)")
print("PASS migration normalizes standard ability types without truncating custom suffixes")

local scout = {
	["attributes.basicmove"]="6", ["attributes.basicspeed"]="6", ["attributes.strength"]=12,
	["encumbrance.enc1_move"]="4/8", ["encumbrance.enc1_dodge"]=0,
}
local enc = CharEncumbranceManagerGURPS4e
local recalculations = 0
enc.updateEncumbranceLevel = function() recalculations = recalculations + 1 end
Session = { IsHost=true, RulesetName="GURPS" }
DB.getImportRulesetVersion = function() return nil, nil, {GURPS=12} end
version.onCharImport(scout)
assert(scout["encumbrance.enc0_move"] == "6" and scout["encumbrance.enc0_dodge"] == 9)
assert(scout["encumbrance.enc0_weight"] == "29" and scout["encumbrance.enc4_weight"] == "290")
assert(scout["encumbrance.enc1_move"] == "4/8" and scout["encumbrance.enc1_dodge"] == 0)
enc.restoreMissingLevels(scout)
enc.restoreMissingLevels(sparse)
assert(recalculations == 1)
local pregen = {
	attributes={},
	["attributes.basicmove"]="6", ["attributes.basicspeed"]="6", ["attributes.strength"]=12, ["attributes.hps"]=14,
}
CampaignDataManager = {addPregenCharCore = function(node) assert(node == "source") return pregen end}
DB.getModule = function() return "Old Heroes" end
DB.getRulesetVersion = function(module) assert(module == "Old Heroes") return nil, nil, {GURPS=3} end
assert(CampaignDataManager2.addPregenChar("source") == pregen)
assert(pregen["attributes.hitpoints"] == 14 and pregen["encumbrance.enc0_dodge"] == 9)
print("PASS pregenerated characters are migrated from the data version of their module")
print("PASS incomplete encumbrance tables recover once and preserve custom Move and explicit zero Dodge")

local entries = {
	{link="vehicle"}, {link="npc", nonid_name="Stranger"}, {link="charsheet"}, {link="npc", isidentified=1},
}
CombatManager.getCombatantNodes = function() return entries end
CombatManagerGURPS4e.syncTurnOrder = function() end
OptionsManager = {registerCallback = function() end}
Interface = {getString = function(k) assert(k == "library_recordtype_empty_nonid_vehicle") return "Unidentified" end}
CombatManagerGURPS4e.onTabletopInit()
assert(entries[1].nonid_name == "Unidentified" and entries[2].nonid_name == "Stranger")
assert(not entries[3].nonid_name and not entries[4].nonid_name)
print("PASS unidentified tracker entries get a public fallback without overwriting names or revealing identities")
