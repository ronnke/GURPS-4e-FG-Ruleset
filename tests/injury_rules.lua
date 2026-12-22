-- Exercise the damage notation and injury caps without the review window.
local injury = InjuryManager
Interface = {getString = function(s) return s end}
Session = {IsHost = true}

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
