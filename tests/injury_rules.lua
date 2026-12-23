-- Exercise the damage notation and injury caps without the review window.
local injury = InjuryManager
Interface = {getString = function(s) return s end}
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
print("PASS negative DR effects never add damage")

for _,case in ipairs({
	{"burn", "Arm", "None", 6}, {"con", "Arm", "None", 9}, {"fat", "Hand", "None", 9}, {"fat", "Torso", "Diffuse", 9},
	{"burn", "Torso", "Diffuse", 2}, {"burn fat", "Arm", "None", 6, 9},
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
	assert(injury.getInjuryMessage(hit, "") == "ct_damage_blunttrauma; Knockback 2 yards; ")
	hit.tPools = injury.getInjuryPools("cut")
	local function withEffects(effects)
		effects.nDR, effects.nVuln, effects.nReduce, effects.tNotes = 0, effects.nVuln or 1, effects.nReduce or 1, {}
		return injury.calculateInjury(hit, effects, function(n) return n end).nInjury
	end
	assert(withEffects({nVuln=4}) == 2 and withEffects({nReduce=2}) == 1 and withEffects({bImmune=true}) == 0)
end
print("PASS blunt trauma through flexible armor, dbt, nbt, armor layers, divisors and effects")

assert(calculate({nDR=1, nDivisor=select(2, DamageManager.parseDamageString("1d(0.1) cut")).nDivisor, sDamageType="cr"}).nInjury == 0)
assert(select(2, DamageManager.parseDamageString("1d(1/10) cut")).nDivisor == 0.1)
for _,case in ipairs({{"sw+2cut","2d+1 cut"}, {"thr-1imp","1d-2 imp"}, {"sw+2pi+","2d+1 pi+"}, {"swcut","2d-1 cut"}, {"sw+2 cut","2d+1 cut"}, {"thr(2)imp","1d-1(2) imp"}, {"thr+2","1d+1"}}) do
	local text = DamageManager.resolveBasicDamage(case[1], "1d-1", "2d-1")
	assert(text == case[2], case[1] .. " " .. text)
end
print("PASS 0.1 armor divisors and compact thrust and swing damage")

print("PASS location knockdown penalties apply only to major wounds")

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
injury.applyToPools(nil, actor, "burn fat", 6, "", {nInjury=6, nUncappedInjury=9})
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
