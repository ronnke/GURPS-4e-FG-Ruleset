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
