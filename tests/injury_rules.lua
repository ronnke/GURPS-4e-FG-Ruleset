-- Exercise the damage notation and injury caps without the review window.
local injury = InjuryManager
Interface = {getString = function(s) return (assert(injuryStrings[s], s)) end}
Session = {IsHost = true}
OptionsManager = {isOption = function() return false end}

for _,case in ipairs({
	{"1d+2 Cut", "1d+2 cut", "cut"}, {"sw+2 CUT", "sw+2 cut", "cut"}, {"2d+1Cr", "2d+1 cr", "cr"},
	{"THR+1 Pi++ Inc", "THR+1 pi++ inc", "pi++ inc"},
}) do
	local text, data = DamageManager.parseDamageString(case[1])
	assert(text == case[2] and data.sDamageType == case[3], text)
end
print("PASS damage types match whatever their capitals and are stored in lower case")

for _,case in ipairs({
	{'1d "Silver"', '1d "silver"', '"silver"', "silver"}, {'1d(2) "Holy Fire" burn ex', '1d(2) burn ex "holy fire"', 'burn ex "holy fire"', "burn|ex|holy fire"},
	{"1d cut silver", "1d cut", "cut", "cut", "silver"}, {'1d cut ""', "1d cut", "cut", "cut"},
}) do
	local text, data = DamageManager.parseDamageString(case[1])
	assert(text == case[2] and data.sDamageType == case[3] and data.sUnread == case[5], text)
	assert(DamageManager.parseDamageString(text) == text, text)
	assert(table.concat(StringManagerGURPS4e.splitDamageTypes(data.sDamageType), "|") == case[4], data.sDamageType)
end
for types,pools in pairs({["tox rad"]="", ["burn rad"]="HP", ["fat rad"]="FP", ["rad"]="HP", ["tox"]="HP"}) do
	local found = injury.getInjuryPools(types)
	assert((found.HP and "HP" or "") .. (found.FP and "FP" or "") == pools, types)
end
print("PASS toxic radiation causes no injury, and rad never adds HP loss to another type (B105)")
for types,pools in pairs({['"silver"']="HP", ['fat "silver"']="FP", ['cut "silver"']="HP", ['aff "silver"']=""}) do
	local found = injury.getInjuryPools(types)
	assert((found.HP and "HP" or "") .. (found.FP and "FP" or "") == pools, types)
end
print("PASS damage words in quotes are kept as types and never change which pool is hurt")

local function calculate(hit, dr)
	for k,v in pairs({nDamage=9, nDR=0, nDivisor=1, sHitLocation="Torso", sHardened="None", sInjuryTolerance="None", nHP=10, nST=10}) do
		hit[k] = hit[k] or v
	end
	hit.tPools = injury.getInjuryPools(hit.sDamageType)
	return injury.calculateInjury(hit, {nDR=dr or 0, nVuln=1, nReduce=1, tNotes={}}, function(n) return n end)
end
assert(calculate({nDR=2, sDamageType="burn"}, -5).nInjury == 9)
assert(calculate({nDR=2, sDamageType="burn"}, -1).nInjury == 8)
assert(calculate({nDR=0, nDivisor=0.5, sDamageType="burn"}, -3).nInjury == 8)
assert(calculate({sDamageType='pi "silver"', sInjuryTolerance="Diffuse"}).nInjury == 1)
assert(calculate({sDamageType='"cut"', nDamage=8}).nInjury == 8)
assert(injury.getInjuryPools('"fat"').HP and not injury.getInjuryPools('"fat"').FP)
assert(DamageManager.limitDamage(0, '"red cr stone"') == 1)
print("PASS custom damage names leave injury, minimum damage and pools unchanged")

do
	local hit = {sDamageType="cut", nDamage=10, nDR=0, nDivisor=1, nHP=10, nST=10, sHitLocation="Torso", sInjuryTolerance="None", tPools={HP=true}}
	local effects = {nDR=0, nVuln=1, nReduce=1, bImmune=true, tNotes={}}
	local result = injury.calculateInjury(hit, effects, function(n) return n end)
	assert(result.nPenetrating == 10 and result.nInjury == 0 and result.nKnockback == 0)
	assert(calculate({sDamageType="cut", nDamage=10, nDR=10}).nKnockback == 1)
	print("PASS cutting knockback requires a nonpenetrating hit even with immunity")
end
case("knockback uses full HP when ST is absent and ST minus two otherwise (B378)", function()
	local hit = {sDamageType="cr", nHP=10, nST=0, nDamage=9}
	assert(calculate(hit).nKnockback == 0, "9 damage should not move a 10 HP target without ST")
	hit.nDamage = 10
	assert(calculate(hit).nKnockback == 1)
	hit.nDamage = 16
	assert(calculate(hit).nKnockback == 1)
	hit.nST = 10
	assert(calculate(hit).nKnockback == 2)
	-- dkb doubles the whole yards (B104)
	hit.sDamageType = "cr dkb"
	for damage,yards in pairs({[4]=0, [7]=0, [8]=2, [15]=2, [28]=6}) do
		hit.nDamage = damage
		assert(calculate(hit).nKnockback == yards, damage .. " cr dkb")
	end
end)

print("PASS negative DR effects never add damage")

for _,case in ipairs({
	{"burn", "Arm", "None", 6}, {"con", "Arm", "None", 9}, {"fat", "Hand", "None", 9}, {"fat", "Torso", "Diffuse", 9},
	{"burn", "Torso", "Diffuse", 2}, {"burn fat", "Arm", "None", 6, 9}, {"", "Arm", "None", 6},
}) do
	local result = calculate({sDamageType=case[1], sHitLocation=case[2], sInjuryTolerance=case[3]})
	assert(result.nInjury == case[4] and result.nUncappedInjury == (case[5] or 9), case[1] .. " " .. case[2])
	assert(result.bCapped == (case[4] < 9))
end
print("PASS crippling and Diffuse limits only cap HP")

for _,case in ipairs({
	{"Skull", "cr", 2, 0}, {"Skull", "cr", 6, -10, true}, {"Face", "cut", 5, 0}, {"Face", "cut", 6, -5, true},
	{"Vitals", "imp", 3, 0}, {"Vitals", "imp", 6, -5, true}, {"Eye", "imp", 1, 0}, {"Eye", "imp", 2, -10, true, "Eye blinded"},
	{"Torso", "cut", 5}, {"Torso", "cut", 6, 0, true}, {"Groin", "cr", 5}, {"Groin", "cr", 6, -5, true},
	{"Hand", "cut", 4, 0, true}, {"Skull", "cr", 0},
}) do
	local wound = injury.getWoundEffects({sHitLocation=case[1], sDamageType=case[2], sInjuryTolerance="None", nInjury=case[3], nHP=10})
	local label = string.format("%d %s to the %s", case[3], case[2], case[1])
	assert(wound.nKnockdown == case[4] and wound.bMajorWound == case[5] and wound.sBlinded == case[6], label)
end
for _,case in ipairs({
	{"Skull", "cr", 2}, {"Skull", "cr", 6, 0, true}, {"Face", "cut", 5}, {"Face", "cut", 6, 0, true},
	{"Eye", "imp", 1}, {"Eye", "imp", 2, 0, true, "Eye blinded"}, {"Vitals", "imp", 6, 0, true}, {"Groin", "cr", 6, 0, true},
}) do
	for _,tolerance in ipairs({"Homogeneous", "Diffuse"}) do
		local wound = injury.getWoundEffects({sHitLocation=case[1], sDamageType=case[2], sInjuryTolerance=tolerance, nInjury=case[3], nHP=10})
		assert(wound.nKnockdown == case[4] and wound.bMajorWound == case[5] and wound.sBlinded == case[6], tolerance .. " " .. case[1])
	end
end
for _,case in ipairs({{"cor","Face",9}, {"cor","Neck",9}, {"cor","Skull",9}, {"cr","Neck",9}, {"cr","Skull",9}, {"cut","Neck",13}, {"cut","Torso",13}, {"imp","Vitals",4}}) do
	assert(calculate({sDamageType=case[1], sHitLocation=case[2], sInjuryTolerance="Homogeneous"}).nInjury == case[3], case[1] .. " " .. case[2])
end
print("PASS Homogeneous and Diffuse ignore location wounding and knockdown modifiers")

for _,case in ipairs({{5, 5, 0}, {0, 11, 1}, {1, 9, 0}}) do
	local result = calculate({nDamage=10, nDR=case[1], sDamageType="pi inc"})
	assert(result.nInjury == case[2] and result.nIncendiary == case[3])
	local message = injury.getInjuryMessage({sHitLocation="Torso", sInjuryTolerance="None", sDamageType="pi inc", nHP=30, nInjury=result.nInjury, nIncendiary=result.nIncendiary, nKnockback=0}, "")
	assert((message:find("Incendiary") ~= nil) == (case[3] > 0))
end
print("PASS incendiary notes only appear when the extra point got through")
case("the armor divisor and Hardened leave the extra point of an incendiary hit alone (B381, B433)", function()
	for _,row in ipairs({
		-- armor divisor, Hardened, DR, extra point
		{2, "0", 1, 0}, {0, "0", 1, 0}, {100, "1", 3, 0}, {2, "0", 0, 1}, {0.5, "0", 0, 1},
	}) do
		local result = calculate({nDamage=10, sDamageType="pi inc", nDivisor=row[1], sHardened=row[2], nDR=row[3]})
		assert(result.nIncendiary == row[4], string.format("(%g) against DR %d let %d through", row[1], row[3], result.nIncendiary))
	end
end)

for _,case in ipairs({
	-- damage, types, DR, divisor, outer DR, inner DR, injury
	{12, "cr", 15, 1, 0, 0, 2}, {4, "cr", 15, 1, 0, 0, 0}, {19, "cut", 20, 1, 0, 0, 1}, {20, "imp", 20, 1, 0, 0, 2}, {10, "pi-", 20, 1, 0, 0, 1},
	{10, "burn", 20, 1, 0, 0, 0}, {10, "cr", 10, 1, 0, 0, 2}, {11, "cr", 10, 1, 0, 0, 1}, {10, "cr", 20, 0, 0, 0, 10},
	{10, "cr", 20, 2, 0, 0, 2}, {11, "cr", 20, 2, 0, 0, 1},
	{12, "cut dbt", 15, 1, 0, 0, 2}, {12, "pi++ dbt", 15, 1, 0, 0, 2}, {12, "burn dbt", 15, 1, 0, 0, 1}, {12, "cor dbt", 15, 1, 0, 0, 1},
	{12, "cr dbt", 15, 1, 0, 0, 2}, {12, "tox dbt", 15, 1, 0, 0, 0}, {12, "cr nbt", 15, 1, 0, 0, 0}, {12, "cut dbt nbt", 15, 1, 0, 0, 0},
	{12, "cr", 15, 1, 7, 0, 1}, {7, "cr", 15, 1, 7, 0, 0}, {12, "cr", 30, 2, 10, 0, 1},
	{5, "cr", 25, 1, 0, 20, 1}, {6, "cr", 25, 1, 0, 20, 0},
}) do
	local result = calculate({nDamage=case[1], sDamageType=case[2], nDR=case[3], nDivisor=case[4], tFlexibleLayers={nOuterDR=case[5], nInnerDR=case[6]}})
	assert(result.nInjury == case[7], string.format("%d %s against DR %d: got %d", case[1], case[2], case[3], result.nInjury))
end
do
	local layers = {nOuterDR=0, nInnerDR=0}
	assert(calculate({nDamage=12, nDR=15, sDamageType="cr"}).nInjury == 0, "rigid armor stops blunt trauma")
	assert(calculate({nDamage=12, nDR=12, sHitLocation="Skull", sDamageType="cr", tFlexibleLayers=layers}).nInjury == 2, "no wounding multiplier")
	assert(calculate({nDamage=12, nDR=11, sHitLocation="Skull", sDamageType="cr", tFlexibleLayers=layers}).nInjury == 0, "the skull stops what the helmet did not")
	assert(calculate({nDamage=12, nDR=10, sDamageType="cr", tFlexibleLayers=layers}, 5).nInjury == 0, "a DR effect stops what the armor did not")
	assert(calculate({nDamage=30, nDR=30, sHitLocation="Hand", sDamageType="cr", tFlexibleLayers=layers}).nInjury == 4, "crippling still caps injury")
	local hit = {nDamage=20, nDR=20, sDamageType="cut", sHitLocation="Torso", sInjuryTolerance="None", nHP=10, tFlexibleLayers=layers}
	local result = calculate(hit)
	assert(result.nBluntTrauma == 2 and result.nKnockback == 2 and result.nWounding == 1)
	hit.nInjury, hit.nKnockback, hit.nBluntTrauma = result.nInjury, result.nKnockback, result.nBluntTrauma
	assert(injury.getInjuryMessage(hit, "") == "Blunt trauma; Knockback 2 yards")
	hit.tPools = injury.getInjuryPools("cut")
	local function withEffects(effects)
		effects.nDR, effects.nVuln, effects.nReduce, effects.tNotes = 0, effects.nVuln or 1, effects.nReduce or 1, {}
		return injury.calculateInjury(hit, effects, function(n) return n end).nInjury
	end
	assert(withEffects({nVuln=4}) == 2 and withEffects({nReduce=2}) == 1 and withEffects({bImmune=true}) == 0)
end
print("PASS blunt trauma through flexible armor, dbt, nbt, armor layers, divisors and effects")

for _,case in ipairs({
	-- damage, types, DR, vulnerability, rounding, damage reduction, injury, effect used
	{1, "cut", 0, 4, nil, 1, 6, true}, -- B161: a werewolf nicked with a silver knife
	{3, "cut", 0, 2, nil, 1, 9, true}, {5, "cut", 2, 2, nil, 1, 9, true}, {6, "cut", 0, 2, nil, 1, 18, true},
	{1, "pi-", 0, 4, nil, 1, 2, true}, {3, "pi-", 0, 4, nil, 1, 6, true}, {1, "pi-", 0, 1.5, "down", 1, 1, true},
	{1, "cut", 0, 1.5, nil, 1, 2, true}, {3, "cut", 0, 1.5, "down", 1, 6, true}, {3, "cut", 0, 1.5, "nearest", 1, 7, true},
	{1, "cut", 0, 1.5, "nearest", 1, 2, true}, {1, "cut", 0, 1.5, "up", 1, 3, true}, {10, "cr", 0, 1.1, "up", 1, 11, true},
	{5, "pi inc", 0, 2, nil, 1, 12, true}, {0, "cr inc", 0, 2, nil, 1, 2, true}, {2, "cut", 2, 4, nil, 1, 0, false},
	{1, "cut", 0, 4, nil, 2, 3, true}, {1, "cr", 0, 2, nil, 4, 1, true},
}) do
	local used, vulnerability = {}, {}
	local result = injury.calculateInjury({
		nDamage=case[1], sDamageType=case[2], nDR=case[3], nDivisor=1, sHitLocation="Torso", sHardened="None", sInjuryTolerance="None",
		nHP=30, nST=10, tPools=injury.getInjuryPools(case[2]),
	}, {nDR=0, nVuln=case[4], sVulnRound=case[5], tVuln={vulnerability}, nReduce=case[6], tNotes={}, tUsed=used}, function(n) return n end)
	local label = string.format("%d %s at x%g %s", case[1], case[2], case[4], case[5] or "")
	assert(result.nInjury == case[7], label .. ": got " .. result.nInjury)
	assert(result.nWounding == injury.getWoundModifier(case[2]:match("%S+"), "Torso", "None"), label)
	assert(result.nPenetrating == case[1] - case[3] and result.nIncendiary == (case[2]:find("inc") and 1 or 0), label)
	assert(#used == (case[8] and 1 or 0) and used[1] == (case[8] and vulnerability or nil), label)
end
print("PASS Vulnerability multiplies penetrating damage before the wounding modifier, with one rounding")

assert(calculate({nDR=1, nDivisor=select(2, DamageManager.parseDamageString("1d(0.1) cut")).nDivisor, sDamageType="cr"}).nInjury == 0)
assert(select(2, DamageManager.parseDamageString("1d(1/10) cut")).nDivisor == 0.1)
for _,case in ipairs({{"sw+2cut","2d+1 cut"}, {"thr-1imp","1d-2 imp"}, {"sw+2pi+","2d+1 pi+"}, {"swcut","2d-1 cut"}, {"sw+2 cut","2d+1 cut"}, {"thr(2)imp","1d-1(2) imp"}, {"thr+2","1d+1"}}) do
	local text = DamageManager.resolveBasicDamage(case[1], "1d-1", "2d-1")
	assert(text == case[2], case[1] .. " " .. text)
end
print("PASS 0.1 armor divisors and compact thrust and swing damage")

case("everything a weapon adds to thrust or swing counts once (B272, B274, B406)", function()
	for _,row in ipairs({
		-- damage as written, the mode's damage, the dice rolled, the armor divisor
		{"sw+1d cut", "4d+1 cut", "4d+1"}, {"sw+1d-2(10) cut", "4d-1(10) cut", "4d-1", 10}, {"thr+1d(10) cut", "3d-1(10) cut", "3d-1", 10},
		{"sw + 1d6 - 2 (10) cut", "4d-1(10) cut", "4d-1", 10}, {"thr+2d+1 imp", "4d imp", "4d"}, {"sw+1d-1", "4d", "4d"},
		{"sw cut (2)", "3d+1(2) cut", "3d+1", 2}, {"thr imp (0.5)", "2d-1(0.5) imp", "2d-1", 0.5}, {"sw+1 cut (2)", "3d+2(2) cut", "3d+2", 2},
		{"sw+2cut(2)", "3d+3(2) cut", "3d+3", 2}, {"thr+2imp(0.5)", "2d+1(0.5) imp", "2d+1", 0.5}, {"swcutex", "3d+1 cut ex", "3d+1"},
		{"sw x2 cut", "(3d+1)x2 cut", "(3d+1)x2"}, {"sw×2 cut", "(3d+1)x2 cut", "(3d+1)x2"}, {"sw+1x2 cut", "(3d+2)x2 cut", "(3d+2)x2"},
		{"sw−1 cut", "3d cut", "3d"}, {"thr+2 (inf) imp", "2d+1(∞) imp", "2d+1", 0}, {"thr+2(1/2) imp", "2d+1(0.5) imp", "2d+1", 0.5},
		{"sw cut + 2", "3d+3 cut", "3d+3"}, {"sw cut +2 (2)", "3d+3(2) cut", "3d+3", 2}, {"sw+2 crushing", "3d+3 cr", "3d+3"}, {"sw+2 cut silver", "3d+3 cut silver", "3d+3"},
		{"sw cut +2", "3d+3 cut", "3d+3"}, {"sw+1.5 cut", "3d+2.5 cut", "3d+2.5"}, {'sw+2 "x-ray"', '3d+3 "x-ray"', "3d+3"},
	}) do
		local text = DamageManager.resolveBasicDamage(row[1], "2d-1", "3d+1")
		local _, data = DamageManager.parseDamageString(text)
		assert(text == row[2], row[1] .. " gave " .. text)
		assert(data.sDamage == row[3] and data.nDivisor == row[4], row[1] .. " rolls " .. data.sDamage .. " with divisor " .. tostring(data.nDivisor))
	end
	assert(DamageManager.resolveBasicDamage("sw+1d cut", "1d6-1", "1D6+2") == "2d+2 cut")
end)

case("damage copied from a book keeps its type, and words that are not damage stay out of the dice", function()
	for _,row in ipairs({
		-- damage as written, dice, adds, damage type, armor divisor
		{"1d+2 crushing", 1, 2, "cr"}, {"2d6 cutting", 2, 0, "cut"}, {"2d(5) Large  Piercing explosive", 2, 0, "pi+ exp", 5}, {"1d+2impaling", 1, 2, "imp"},
		{"1d+2 cr.", 1, 2, "cr"}, {"2d cut*", 2, 0, "cut"}, {"1d+2 cr/cut", 1, 2, "cr cut"}, {"1d(0.5) tox/hour", 1, 0, "tox", 0.5}, {"1d(Inf) cut", 1, 0, "cut", 0},
		{"2d cut +2", 2, 2, "cut"}, {"2d + poison", 2, 0, ""}, {"2d+1 silver cut", 2, 1, "cut"}, {"1d(x2) cut", 1, 0, "cut"}, {"5 points burning", 0, 5, "burn"},
	}) do
		local roll = ActionDamage.buildDamageRoll(nil, "Club", "", row[1], false, "melee")
		assert(roll and not roll.bDiceFormula and #roll.aDice == row[2] and roll.nMod == row[3], row[1] .. " rolls " .. (roll and roll.sDamage or "nothing"))
		assert(roll.sDamageType == row[4] and select(2, DamageManager.parseDamageString(roll.sDamage)).nDivisor == row[5], row[1] .. " is read as " .. roll.sDamage)
	end
	assert(ActionDamage.buildDamageRoll(nil, "Bomb", "", "6D×10 cr", false, "").aDice.expr == "6d6*10")
	for _,text in ipairs({"10 yards", "+1 if mounted", "HT -4", "HT-4 aff", "Spec."}) do
		assert(not ActionDamage.buildDamageRoll(nil, "Club", "", text, false, "melee"), text .. " is rolled as damage")
	end
end)

case("a multiplier applies to the whole roll, with or without spaces", function()
	for _,row in ipairs({
		{"1d+1x2 cr", "(1d+1)x2"}, {"1d+1 x2 cr", "(1d+1)x2"}, {"1d+1 x 2 cr", "(1d+1)x2"}, {"1d+1 * 2 cr", "(1d+1)x2"}, {"1d+1 × 2 cr", "(1d+1)x2"},
		{"(1d+1) x 2 cr", "(1d+1)x2"}, {"1d+1 x 1.5 cr", "(1d+1)x1.5"}, {"6d x 10(10) cr ex", "6dx10"}, {"6d(10) x 10 cr ex", "6dx10"},
		{"6d x 3 [6d x 2] cr ex", "6dx3"}, {"5 x 2 cr", "5x2"}, {"1d+1 x2 cr +2", "(1d+1)x2 +2"},
	}) do
		local text, data = DamageManager.parseDamageString(row[1])
		assert(data.sDamage == row[2] and DamageManager.parseDamageString(text) == text, row[1] .. " rolls " .. data.sDamage)
	end
end)

case("any positive armor divisor divides DR, and Hardened moves it to the next step (B47, B378)", function()
	for _,row in ipairs({
		{"1d+2(4) pi", "1d+2", 4}, {"1d+2(1.5) pi", "1d+2", 1.5}, {"3d(0.25) burn", "3d", 0.25}, {"1d+2(4) cr", "1d+2", 4}, {"1d(inf) cut", "1d", 0},
	}) do
		local _, data = DamageManager.parseDamageString(row[1])
		assert(data.sDamage == row[2] and data.nDivisor == row[3], row[1] .. " rolls " .. data.sDamage)
	end
	for _,text in ipairs({"1d(0) cut", "1d(x2) cut", "1d(1.2.3) cut"}) do
		assert(not select(2, DamageManager.parseDamageString(text)).nDivisor, text)
	end
	-- Divisor, levels of Hardened, resulting divisor
	for _,row in ipairs({
		{0, 1, 100}, {100, 1, 10}, {10, 1, 5}, {5, 1, 3}, {3, 1, 2}, {2, 1, 1}, {0, 6, 1}, {1, 2, 1}, {0.5, 1, 0.5},
		{4, 1, 3}, {1.5, 1, 1}, {50, 1, 10}, {200, 2, 10}, {0.25, 1, 0.25},
	}) do
		local result = calculate({nDivisor=row[1], sHardened=tostring(row[2]), sDamageType="cut"})
		assert(result.nDivisor == row[3], string.format("(%g) at Hardened %d gave (%g)", row[1], row[2], result.nDivisor))
	end
end)

print("PASS location knockdown penalties apply only to major wounds")

case("toxic and fatigue damage treat the skull and eyes like the torso (B398-399)", function()
	for _,types in ipairs({"tox", "fat", "tox fat"}) do
		assert(calculate({nDamage=5, nDR=1, sDamageType=types, sHitLocation="Skull", nHP=30}).nInjury == 4, types .. " meets skull DR")
		for _,location in ipairs({"Skull", "Eye"}) do
			local wound = injury.getWoundEffects({sHitLocation=location, sDamageType=types, sInjuryTolerance="None", nInjury=6, nHP=10, tPools={HP=true}})
			assert(wound.sLocation == "Torso" and wound.nKnockdown == 0 and wound.bMajorWound and not wound.sBlinded, types .. " " .. location)
		end
	end
	assert(calculate({nDamage=5, nDR=1, sDamageType="cr tox", sHitLocation="Skull", nHP=30}).nInjury == 8)
end)

case("fatigue damage meets the torso's DR and effects whatever location is selected (B398)", function()
	local nodes = {
		{locations="Torso", dr="6"}, {locations="Skull", dr="4"}, {locations="Arms", dr="2*"},
	}
	local target, hit = {["combat.dr"]="6"}, {damage=10, armordivisor=1, dr=6}
	DB = {
		getChildList=function(_, k) return k == "combat.defenseslist" and nodes or {} end,
		getValue=function(n, k, d) return n and n[k] or d end,
	}
	ActorManager = {getCreatureNode=function() return target end, getCTNode=function() return target end, resolveActor=function() end}
	ActorManagerGURPS4e.getHitPoints = function() return 30 end
	CharCombatManager.isEntryVisible = function() return true end
	local location
	injury.getTakenEffects = function(_, _, _, s) location = s return {nDR=0, nVuln=1, nReduce=1, tNotes={}} end
	for selected,dr in pairs({Torso=6, Skull=4, Eye=0, Arm=2, Hand=0, Groin=0}) do
		local fatigue, _, layers = injury.getLocationDR(target, selected, "fat")
		assert(fatigue == 6 and not layers, "fatigue at " .. selected)
		assert(injury.getLocationDR(target, selected, "tox") == dr, "toxic at " .. selected)
		assert(injury.getLocationDR(target, selected, "cr fat") == dr, "mixed at " .. selected)
		hit.hitlocation, hit.damagetype = selected, "fat"
		assert(injury.prepareDamageEntry(hit, target).tResult.nInjury == 4 and location == "Torso", selected)
		hit.damagetype = "tox"
		injury.prepareDamageEntry(hit, target)
		assert(location == selected)
	end
end)

case("the burning point of an incendiary hit keeps the selected location and its DR (B433)", function()
	local fields = {DB, ActorManager, ActorManagerGURPS4e.getHitPoints, CharCombatManager.isEntryVisible, injury.getTakenEffects}
	local target = {["combat.dr"]="0", ["combat.defenseslist"]={{locations="arms", dr="3"}, {locations="face", dr="4/0", drtypes="pi/*"}}}
	local hit = {damage=9, armordivisor=1, dr=0, injurytolerance="None", hardened="None"}
	DB = {getChildList=function(n, k) return n[k] or {} end, getChild=function() end,
		getValue=function(n, k, d) return n and n[k] or d end, setValue=function(n, k, _, v) n[k] = v end}
	ActorManager = {getCreatureNode=function() return target end, getCTNode=function() return target end, resolveActor=function() end}
	ActorManagerGURPS4e.getHitPoints = function() return 30 end
	CharCombatManager.isEntryVisible = function() return true end
	local selected
	injury.getTakenEffects = function(_, _, _, _, attack) selected = attack.sBurnLocation return {nDR=0, nVuln=1, nReduce=1, tNotes={}} end
	for _,row in ipairs({
		-- types, location, DR, FP or HP shown, separate HP loss
		{"fat inc", "Torso", 0, 9, 1}, {"fat inc", "Skull", 0, 9, 0}, {"fat inc", "Eye", 0, 9, 4}, {"fat inc", "Arm", 0, 9, 0},
		{"fat inc", "Arm", 2, 7, 0}, {"pi inc", "Face", 4, 6, 0}, {"pi inc", "Face", 1, 8, 0}, {"pi inc", "Face", 0, 10, 0}, {"pi inc", "Arm", 3, 6, 0},
	}) do
		hit.damagetype, hit.hitlocation = row[1], row[2]
		injury.setLocationDR(hit, target, row[2])
		hit.dr = row[3]
		local result = injury.prepareDamageEntry(hit, target).tResult
		assert(result.nInjury == row[4] and result.nSeparateHPInjury == row[5] and selected == row[2],
			string.format("%s to the %s at DR %d: %d, %d", row[1], row[2], row[3], result.nInjury, result.nSeparateHPInjury))
	end

	local armor = target["combat.defenseslist"][2]
	local function check(dr, injured, label)
		assert(hit.dr == dr and injury.prepareDamageEntry(hit, target).tResult.nInjury == injured, label)
	end
	hit.damagetype, hit.hitlocation = "pi inc", "Face"
	assert(injury.setLocationDR(hit, target, "Face"))
	check(4, 6, "split DR lets the burning point through")
	hit.dr = 2
	check(2, 7, "an entered DR stops the burning point")
	armor.dr = "2/0"
	check(2, 7, "an armor change keeps the entered DR for the whole hit")
	armor.dr = "4/3"
	hit.dr = 4
	check(4, 6, "going back to the armor's DR restores the burning point's own")
	assert(not injury.setLocationDR(hit, target, "Face") and injury.setLocationDR(hit, target, "Torso"))
	assert(hit.dr == 0 and hit.calculateddr == 0 and hit.burndr == 0, "a new location fills in its own DR")
	armor.dr = "4/0"
	local old = {damage=9, armordivisor=1, dr=2, injurytolerance="None", hardened="None", damagetype="pi inc", hitlocation="Face"}
	assert(injury.prepareDamageEntry(old, target).tResult.nInjury == 7, "a hit from an older version uses its DR for both parts")
	DB, ActorManager, ActorManagerGURPS4e.getHitPoints, CharCombatManager.isEntryVisible, injury.getTakenEffects = unpack(fields)
end)

case("the burning point of an incendiary hit wounds like a linked burning attack (B433)", function()
	local function wound(types, location, tolerance, damage, override, hp)
		local hit = {sDamageType=types, nDamage=damage or 9, nDR=0, nDivisor=1, sHitLocation=types:find("^fat") and "Torso" or location, sBurnLocation=location,
			sHardened="None", sInjuryTolerance=tolerance or "None", nHP=hp or 30, nST=10, tPools=injury.getInjuryPools(types)}
		local result = injury.calculateInjury(hit, {nDR=0, nVuln=1, nReduce=1, tNotes={}}, function(n) return n end)
		injury.setHitResult(hit, result, override)
		local effects = injury.getWoundEffects(hit)
		return string.format("%s %s %s %s", effects.sLocation, effects.nKnockdown or "none", effects.bMajorWound and "major" or "-", effects.sBlinded and "blind" or "-"), hit
	end
	local burned = wound("burn", "Eye", "None", 1)
	assert(burned == "Eye -10 major blind")
	for _,types in ipairs({"tox rad inc", "aff inc", "fat inc", "con inc", "tox inc"}) do
		assert(wound(types, "Eye") == burned, types .. ": " .. wound(types, "Eye"))
	end
	for _,row in ipairs({
		-- types, location, tolerance, damage, entered injury, consequences
		{"tox inc", "Torso", "None", 9, nil, "Torso none - -"}, {"tox inc", "Skull", "None", 9, nil, "Torso none - -"},
		{"tox rad inc", "Eye", "Homogeneous", 9, nil, "Eye Only none - -"}, {"tox rad inc", "Eye", "None", 9, 2, "Eye none - -"},
		{"tox rad inc", "Eye", "None", 9, 8, "Eye -10 major blind"}, {"tox rad inc", "Eye", "None", 9, 0, "Torso none - -"},
		{"tox inc", "Eye", "None", 9, 2, "Eye none - -"}, {"tox inc", "Eye", "None", 20, nil, "Eye -10 major blind"},
		{"fat inc", "Eye", "None", 9, 5, "Eye -10 major blind"}, {"fat inc", "Eye", "None", 9, 0, "Torso none - -"},
		{"pi inc", "Eye", "None", 1, nil, "Eye -10 major blind"}, {"tox", "Eye", "None", 9, nil, "Torso none - -"},
	}) do
		local found = wound(row[1], row[2], row[3], row[4], row[5])
		assert(found == row[6], string.format("%s to the %s, %s, %s: %s", row[1], row[2], row[3], row[5] or "no override", found))
	end
	print("PASS entered injuries carry the burning point's wound consequences")
end)

do
	local effects = EffectManagerGURPS4e
	local comps, modifier, amounts = EffectQueryManagerGURPS4e.getEffectComps, EffectQueryManagerGURPS4e.getEffectModifier, EffectQueryManagerGURPS4e.getEffectAmounts
	local tags = {}
	EffectQueryManagerGURPS4e.getEffectComps = function(_, tag) return tags[tag] or {} end
	EffectQueryManagerGURPS4e.getEffectModifier = function() return 3 end
	EffectQueryManagerGURPS4e.getEffectAmounts = function() return {} end
	local function notes()
		return table.concat(injury.getTakenEffects({}, nil, "cut", "Torso", nil, false).tNotes, "; ")
	end
	tags = {[effects.TAG_VULN] = {{mod = 2}}, [effects.TAG_DMGRED] = {{sMultOp = "/", nMultValue = 2.5}}}
	assert(notes() == "DR +3 (effect); Vulnerable x2 (effect); Damage Reduction /2.5 (effect)", notes())
	tags[effects.TAG_VULN][1].sRound, tags[effects.TAG_DMGRED][1].sRound = "up", "down"
	assert(notes() == "DR +3 (effect); Vulnerable x2 up (effect); Damage Reduction /2.5 down (effect)", notes())
	EffectQueryManagerGURPS4e.getEffectModifier = function() return 0 end
	for _,case in ipairs({
		-- B325: damage, divisor, rounding of each effect, injury
		{9, 2, {}, 5}, {8, 2, {}, 4}, {1, 5, {}, 1}, {9, 2, {"down"}, 4}, {1, 5, {"down"}, 1}, {10, 3, {"nearest"}, 3}, {9, 2, {"down", false}, 5},
	}) do
		local reductions = {}
		for i = 1, math.max(1, #case[3]) do
			reductions[i] = {sMultOp = "/", nMultValue = case[2], sRound = case[3][i] or nil}
		end
		tags = {[effects.TAG_DMGRED] = reductions}
		local result = injury.calculateInjury({
			nDamage=case[1], nDR=0, nDivisor=1, sHitLocation="Torso", sDamageType="cr", sHardened="None", sInjuryTolerance="None",
			nHP=30, nST=10, tPools=injury.getInjuryPools("cr"),
		}, injury.getTakenEffects({}, nil, "cr", "Torso", nil, false), function(n) return n end)
		assert(result.nInjury == case[4], string.format("%d / %d %s: got %s", case[1], case[2], tostring(case[3][1]), result.nInjury))
	end
	print("PASS Damage Reduction rounds up unless the effect says otherwise")
	tags = {[effects.TAG_IMMUNE] = {{}}}
	assert(notes() == "Immune (effect)")
	EffectQueryManagerGURPS4e.getEffectComps, EffectQueryManagerGURPS4e.getEffectModifier, EffectQueryManagerGURPS4e.getEffectAmounts = comps, modifier, amounts

	local amount = {nDR = 0, nVuln = 1, nReduce = 1, tNotes = {}}
	local result = injury.calculateInjury({
		nDamage=9, nDR=0, nDivisor=1, sHitLocation="Torso", sDamageType="cut", sHardened="None", sInjuryTolerance="None",
		nHP=10, nST=10, tPools=injury.getInjuryPools("cut"),
	}, amount, function(n) return n, 2, "x1.5" end)
	assert(result.sNotes == "Damage +2 (effect); Damage x1.5 (effect); Injury +2 (effect); Injury x1.5 (effect)", result.sNotes)

	for _,case in ipairs({
		{"Groin", "cr", 6, "Major Wound; -5 Knockdown (Males only)"}, {"Hand", "cut", 4, "Major Wound; Crippled (Hand); Knockdown"},
		{"Face", "cor", 6, "Major Wound; -5 Knockdown; One eye blinded"}, {"Face", "cor", 11, "Major Wound; -5 Knockdown; Both eyes blinded"},
		{"Torso", "burn", 1, "+1 Incendiary damage", 1},
	}) do
		local message = injury.getInjuryMessage({sHitLocation=case[1], sDamageType=case[2], sInjuryTolerance="None", nInjury=case[3],
			nHP=10, nKnockback=0, nIncendiary=case[5]}, "")
		assert(message == case[4], message)
	end
end
print("PASS wound, effect and rounding notes in the damage message")

local actor, chat
ActorManager = {isPC = function() return true end, getCTNode = function(v) return v end, isRecordType = function() return false end, isEqual = rawequal}
GameManager.getRecordFieldValue = function(v, k, d) return v[k] or d end
GameManager.setRecordFieldValue = function(v, k, _, n) v[k] = n end
GameManager.callEventFunctions = function() end
DB = {getValue = function(v, k, d) return v[k] or d end, setValue = function(v, k, _, n) v[k] = n end}
ActionsManagerGURPS4e.isInjuryResultPrivate = function(_, _, b) return b end
ActionsManagerGURPS4e.outputInjuryResult = function(_, _, data) table.insert(chat, data.sPool .. data.nDelta) end

actor, chat = {hitpoints=20, injury=0, fatiguepoints=10, fatigue=8, controlpoints=0}, {}
local preview = injury.getDamagePreview(actor, "burn fat", 6, nil, 9)
assert(#preview == 2 and preview[1].nAfter == 20 - 6 and preview[2].nAfter == 2 - 9)
injury.applyToPools(nil, actor, "", {nInjury=6, nUncappedInjury=9, tPools=injury.getInjuryPools("burn fat")})
assert(actor.injury == 6 and actor.fatigue == 17 and table.concat(chat, " ") == "HP6 FP9")
print("PASS mixed hits keep separate HP and FP amounts")

OptionsManager = {isOption = function(key, value) return key == "FPINJURY" and value == "on" end}
for _,case in ipairs({
	-- fatigue before, FP lost, fatigue after, HP lost
	{0, 9, 9, 0}, {8, 5, 13, 3}, {10, 2, 12, 2}, {18, 5, 20, 5}, {20, 3, 20, 3}, {25, 1, 25, 1}, {5, -3, 2, 0},
}) do
	actor, chat = {hitpoints=20, injury=0, fatiguepoints=10, fatigue=case[1], controlpoints=0}, {}
	preview = injury.getDamagePreview(actor, "fat", case[2])
	injury.applyInjury(nil, actor, "FP", case[2], "")
	assert(actor.fatigue == case[3] and actor.injury == case[4], case[1] .. " " .. case[2])
	assert(#preview == (case[4] > 0 and 2 or 1) and preview[#preview].nAfter == 10 - case[3])
	assert(case[4] == 0 or preview[1].nAfter == 20 - case[4])
end
for _,case in ipairs({{8, 5, 13, 3}, {20, 3, 20, 3}, {5, -3, 2, 0}}) do
	actor, chat = {hitpoints=20, injury=0, fatiguepoints=10, fatigue=case[1]}, {}
	injury.addFatigue(actor, case[2])
	assert(actor.fatigue == case[3] and actor.injury == case[4], "dropped fatigue follows the house rule")
	assert(table.concat(chat, " ") == (case[4] > 0 and "HP" .. case[4] or ""))
end
actor, chat = {hitpoints=20, injury=0, fatiguepoints=0, fatigue=0}, {}
injury.applyInjury(nil, actor, "FP", 4, "")
assert(actor.fatigue == 4 and actor.injury == 0)
print("PASS the fatigue house rule costs HP at 0 FP or below and stops FP at -1xFP")

do
	local mode, weapon = {rof="10"}, {ammo=3}
	DB.findNode = function() return mode end
	DB.getChild = function() return weapon end
	local roll = {sNode="mode", nRoF=10}
	ActionRanged.onPostRoll(nil, roll)
	assert(roll.nShotsFired == 3 and weapon.ammo == 0)
	roll = {sNode="mode", nRoF=10}
	ActionRanged.onPostRoll(nil, roll)
	assert(not roll.nShotsFired and weapon.ammo == 0)
	print("PASS tracked ammo limits the shots fired and empty ammo stays untracked")
	assert(ActionDamage.buildDamageRoll(nil, "Sling", "", "5 cr").nDamageMod == 5)
	print("PASS fixed damage is not listed as a modifier")
end
