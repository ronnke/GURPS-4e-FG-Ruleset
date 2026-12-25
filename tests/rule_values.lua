-- Compare the rule tables with values copied from the Basic Set. The page is given beside each table.
-- Take a changed value from the book, never from the code.
Session = {IsHost = true}
Interface = {getString = function(s) return s end}
local injury, enc = InjuryManager, CharEncumbranceManagerGURPS4e
local function same(actual, expected, label)
	assert(actual == expected, string.format("%s: the book gives %s, not %s", label, tostring(expected), tostring(actual)))
end

-- B16, Damage Table: ST, thrust, swing
for _,row in ipairs({
	{1, "1d-6", "1d-5"}, {2, "1d-6", "1d-5"}, {3, "1d-5", "1d-4"}, {4, "1d-5", "1d-4"}, {5, "1d-4", "1d-3"},
	{6, "1d-4", "1d-3"}, {7, "1d-3", "1d-2"}, {8, "1d-3", "1d-2"}, {9, "1d-2", "1d-1"}, {10, "1d-2", "1d"},
	{11, "1d-1", "1d+1"}, {12, "1d-1", "1d+2"}, {13, "1d", "2d-1"}, {14, "1d", "2d"}, {15, "1d+1", "2d+1"},
	{16, "1d+1", "2d+2"}, {17, "1d+2", "3d-1"}, {18, "1d+2", "3d"}, {19, "2d-1", "3d+1"}, {20, "2d-1", "3d+2"},
	{21, "2d", "4d-1"}, {22, "2d", "4d"}, {23, "2d+1", "4d+1"}, {24, "2d+1", "4d+2"}, {25, "2d+2", "5d-1"},
	{26, "2d+2", "5d"}, {27, "3d-1", "5d+1"}, {28, "3d-1", "5d+1"}, {29, "3d", "5d+2"}, {30, "3d", "5d+2"},
	{31, "3d+1", "6d-1"}, {32, "3d+1", "6d-1"}, {33, "3d+2", "6d"}, {34, "3d+2", "6d"}, {35, "4d-1", "6d+1"},
	{36, "4d-1", "6d+1"}, {37, "4d", "6d+2"}, {38, "4d", "6d+2"}, {39, "4d+1", "7d-1"}, {40, "4d+1", "7d-1"},
	{45, "5d", "7d+1"}, {50, "5d+2", "8d-1"}, {55, "6d", "8d+1"}, {60, "7d-1", "9d"}, {65, "7d+1", "9d+2"},
	{70, "8d", "10d"}, {75, "8d+2", "10d+2"}, {80, "9d", "11d"}, {85, "9d+2", "11d+2"}, {90, "10d", "12d"},
	{95, "10d+2", "12d+2"}, {100, "11d", "13d"},
	-- B15: add 1d to both per full 10 points of ST above 100.
	{109, "11d", "13d"}, {110, "12d", "14d"}, {125, "13d", "15d"},
}) do
	same(DamageManager.getThrust(row[1]), row[2], "thrust at ST " .. row[1])
	same(DamageManager.getSwing(row[1]), row[3], "swing at ST " .. row[1])
end
print("PASS thrust and swing damage match the book for every ST on the table and above 100")

-- B17, Basic Lift and Encumbrance Table: ST, then the limits of None, Light, Medium, Heavy and Extra-Heavy
local char
DB = {
	getChild = function(node, key) return node[key] end,
	getValue = function(node, key, default) if node[key] == nil then return default end return node[key] end,
	setValue = function(node, key, _, value) node[key] = value end,
}
enc.updateEncumbranceLevel = function() end
local function levels(st, move, speed)
	char = {["attributes.strength"]=st, ["attributes.basicmove"]=move, ["attributes.basicspeed"]=speed}
	enc.restoreMissingLevels(char)
	return char
end
for _,row in ipairs({
	{1, "0.2", "0.4", "0.6", "1.2", "2"}, {2, "0.8", "1.6", "2.4", "4.8", "8"}, {3, "1.8", "3.6", "5.4", "10.8", "18"},
	{4, "3.2", "6.4", "9.6", "19.2", "32"}, {5, "5", "10", "15", "30", "50"}, {6, "7.2", "14.4", "21.6", "43.2", "72"},
	{7, "9.8", "19.6", "29.4", "58.8", "98"}, {8, "13", "26", "39", "78", "130"}, {9, "16", "32", "48", "96", "160"},
	{10, "20", "40", "60", "120", "200"}, {11, "24", "48", "72", "144", "240"}, {12, "29", "58", "87", "174", "290"},
	{13, "34", "68", "102", "204", "340"}, {14, "39", "78", "117", "234", "390"}, {15, "45", "90", "135", "270", "450"},
	{16, "51", "102", "153", "306", "510"}, {17, "58", "116", "174", "348", "580"}, {18, "65", "130", "195", "390", "650"},
	{19, "72", "144", "216", "432", "720"}, {20, "80", "160", "240", "480", "800"},
}) do
	levels(row[1], "5", "5")
	for level = 0, 4 do
		same(char["encumbrance.enc" .. level .. "_weight"], row[level + 2], string.format("encumbrance level %d at ST %d", level, row[1]))
	end
end
-- B17: Move x1, 0.8, 0.6, 0.4 and 0.2, Dodge Basic Speed + 3 less the level, fractions dropped, neither below 1.
for _,case in ipairs({
	{"5", {5, 4, 3, 2, 1}, "5.25", {8, 7, 6, 5, 4}}, {"6", {6, 4, 3, 2, 1}, "5.75", {8, 7, 6, 5, 4}},
	{"7", {7, 5, 4, 2, 1}, "7", {10, 9, 8, 7, 6}}, {"3", {3, 2, 1, 1, 1}, "0.75", {3, 2, 1, 1, 1}},
}) do
	levels(10, case[1], case[3])
	for level = 0, 4 do
		same(char["encumbrance.enc" .. level .. "_move"], tostring(case[2][level + 1]), "Basic Move " .. case[1] .. " at level " .. level)
		same(char["encumbrance.enc" .. level .. "_dodge"], case[4][level + 1], "Dodge for Speed " .. case[3] .. " at level " .. level)
	end
end
print("PASS Basic Lift, encumbrance limits, Move and Dodge match the book for ST 1 to 20")

-- B550, Size and Speed/Range Table: the yards of modifier 0, -1, -2 and so on
local ranges = {
	2, 3, 5, 7, 10, 15, 20, 30, 50, 70, 100, 150, 200, 300, 500, 700, 1000, 1500, 2000, 3000, 5000, 7000, 10000,
	15000, 20000, 30000, 50000, 70000, 100000, 150000, 200000,
}
for i,yards in ipairs(ranges) do
	same(ActionRanged.getRangePenalty(yards), 1 - i, yards .. " yards")
	if ranges[i + 1] then same(ActionRanged.getRangePenalty(yards + 0.5), -i, "just over " .. yards .. " yards") end
end
-- B550: the examples
for yards,penalty in pairs({[0]=0, [1]=0, [8]=-4, [55]=-9, [1005]=-17}) do
	same(ActionRanged.getRangePenalty(yards), penalty, yards .. " yards")
end
print("PASS range penalties match the book up to 200,000 yards, using the higher range between two rows")

-- B379: wounding modifiers. B380: Unliving, Homogenous and Diffuse. B399: hit locations. B400: Injury Tolerance and hit location.
-- A dash marks an attack that cannot target the location.
local types = {"pi-", "pi", "pi+", "pi++", "imp", "cut", "cr", "burn", "cor", "tox"}
local living = {1/2, 1, 3/2, 2, 2, 3/2, 1, 1, 1, 1}
local limb = {1/2, 1, 1, 1, 1, 3/2, 1, 1, 1, 1}
local face = {1/2, 1, 3/2, 2, 2, 3/2, 1, 1, 3/2, 1}
local neck = {1/2, 1, 3/2, 2, 2, 2, 3/2, 1, 3/2, 1}
local skull = {4, 4, 4, 4, 4, 4, 4, 4, 4, 1}
local eye = {4, 4, 4, 4, 4, "-", "-", 4, "-", 1}
local vitals = {3, 3, 3, 3, 3, "-", "-", 2, "-", "-"}
local machine = {1/5, 1/3, 1/2, 1, 1, 3/2, 1, 1, 1, 1}
local machineFace = {1/5, 1/3, 1/2, 1, 1, 3/2, 1, 1, 3/2, 1}
local machineNeck = {1/5, 1/3, 1/2, 1, 1, 2, 3/2, 1, 3/2, 1}
local solid = {1/10, 1/5, 1/3, 1/2, 1/2, 3/2, 1, 1, 1, 1}
local function hit(damage, sType, location, tolerance, hp, vulnerable)
	return injury.calculateInjury({
		nDamage=damage, nDR=0, nDivisor=1, sDamageType=sType, sHitLocation=location, sInjuryTolerance=tolerance,
		sHardened="None", nHP=hp or 10, nST=10, tPools=injury.getInjuryPools(sType),
	}, {nDR=0, nVuln=vulnerable or 1, nReduce=1, tNotes={}}, function(n) return n end)
end
for tolerance,rows in pairs({
	None = {Torso=living, Groin=living, Face=face, Neck=neck, Skull=skull, Eye=eye, Vitals=vitals, Arm=limb, Leg=limb, Hand=limb, Foot=limb},
	Unliving = {Torso=machine, Groin=machine, Face=machineFace, Neck=machineNeck, Skull=skull, Eye=eye, Vitals=vitals,
		Arm=machine, Leg=machine, Hand=machine, Foot=machine},
	Homogeneous = {Torso=solid, Groin=solid, Face=solid, Neck=solid, Skull=solid, Eye=solid, Vitals=solid, Arm=solid, Leg=solid, Hand=solid, Foot=solid},
}) do
	for location,row in pairs(rows) do
		for i,sType in ipairs(types) do
			if row[i] ~= "-" then
				local actual = hit(30, sType, location, tolerance).nWounding
				assert(math.abs(actual - row[i]) < 1e-9, string.format("%s to the %s (%s): the book gives x%g, not x%g", sType, location, tolerance, row[i], actual))
			end
		end
	end
end
for _,case in ipairs({
	-- penetrating damage, type, tolerance, injury: the examples on B379 and B380, then the minimum of 1 and the Diffuse limits
	{5, "cut", "None", 7}, {8, "pi", "Unliving", 2}, {7, "pi", "Unliving", 2}, {10, "pi", "Unliving", 3},
	{1, "pi-", "None", 1}, {1, "pi-", "Homogeneous", 1}, {0, "cut", "None", 0},
	{40, "imp", "Diffuse", 1}, {40, "pi++", "Diffuse", 1}, {40, "cut", "Diffuse", 2}, {40, "cr", "Diffuse", 2}, {40, "cr ex", "Diffuse", 40},
}) do
	same(hit(case[1], case[2], "Torso", case[3]).nInjury, case[4], string.format("%d %s (%s)", case[1], case[2], case[3]))
end
-- B161: with a wounding modifier of x1 the order of the two multipliers makes no difference.
same(hit(5, "cr", "Torso", "None", 10, 2).nInjury, 10, "5 cr with Vulnerability x2")
same(hit(4, "burn", "Torso", "None", 10, 3).nInjury, 12, "4 burn with Vulnerability x3")
print("PASS wounding multipliers match the book for every damage type, hit location and Injury Tolerance")

-- B419, General Injury: maximum HP, HP before and after, consciousness modifier, death rolls due
for _,case in ipairs({
	{10, 10, 1, nil, 0}, {10, 10, 0, 0, 0}, {10, 10, -9, 0, 0}, {10, 10, -10, -1, 1}, {10, -10, -19, -1, 0}, {10, -10, -20, -2, 1},
	{11, 11, -11, -1, 1}, {11, -11, -22, -2, 1}, {11, -22, -33, -3, 1}, {11, 11, -33, -3, 3}, {11, -33, -54, -4, 1},
	-- Death is automatic at -5xHP.
	{11, -44, -55, -5, 0}, {11, 11, -55, -5, 0},
}) do
	local hp, before, after = unpack(case)
	local label = string.format("%d HP at %d", hp, after)
	same(injury.getConsciousnessModifier(hp, hp - after), case[4], label .. ", consciousness")
	same(injury.getDeathChecks(hp, hp - before, hp - after), case[5], label .. ", death rolls")
end
same(injury.DEATH_MULTIPLE, 5, "automatic death")
same(injury.DESTROYED_MULTIPLE, 10, "total destruction")
-- B419: less than 1/3 of HP left
for _,case in ipairs({{12, 4, false}, {12, 3, true}, {10, 4, false}, {10, 3, true}, {11, 4, false}, {11, 3, true}}) do
	same(ActorManagerGURPS4e.isBelowOneThird(case[1], case[1] - case[2]), case[3], case[2] .. " of " .. case[1] .. " HP")
end
print("PASS consciousness modifiers, death rolls, automatic death and the one-third threshold match the book")

-- B347 and B348: effective skill, highest critical success, lowest critical failure
for _,case in ipairs({{3, 4, 13}, {5, 4, 15}, {6, 4, 16}, {7, 4, 17}, {14, 4, 17}, {15, 5, 17}, {16, 6, 18}, {20, 6, 18}}) do
	for roll = 3, 18 do
		local result = ActionsManagerGURPS4e.getRollResult(roll, case[1])
		same(result.bCriticalSuccess, roll <= case[2], string.format("critical success on %d against %d", roll, case[1]))
		same(result.bCriticalFailure, roll >= case[3], string.format("critical failure on %d against %d", roll, case[1]))
	end
end
print("PASS every 3d6 total gives the critical result from the book at low, middle and high skill")
