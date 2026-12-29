--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

--
-- Record field values
--

aAbilityTypeData = {
	"Skill",
	"Spell",
	"Power",
	"Other",
};

aSkillTypeData = {
	"",
	"ST/Easy",
	"ST/Average",
	"ST/Hard",
	"ST/Very Hard",
	"DX/Easy",
	"DX/Average",
	"DX/Hard",
	"DX/Very Hard",
	"IQ/Easy",
	"IQ/Average",
	"IQ/Hard",
	"IQ/Very Hard",
	"HT/Easy",
	"HT/Average",
	"HT/Hard",
	"HT/Very Hard",
	"WILL/Easy",
	"WILL/Average",
	"WILL/Hard",
	"WILL/Very Hard",
	"PER/Easy",
	"PER/Average",
	"PER/Hard",
	"PER/Very Hard",
	"Tech/Average",
	"Tech/Hard",
};

aSkillTypeAbbrData = {
	"",
	"ST/E",
	"ST/A",
	"ST/H",
	"ST/VH",
	"DX/E",
	"DX/A",
	"DX/H",
	"DX/VH",
	"IQ/E",
	"IQ/A",
	"IQ/H",
	"IQ/VH",
	"HT/E",
	"HT/A",
	"HT/H",
	"HT/VH",
	"Will/E",
	"Will/A",
	"Will/H",
	"Will/VH",
	"Per/E",
	"Per/A",
	"Per/H",
	"Per/VH",
	"Tech/A",
	"Tech/H",
};

aSpellClassData = {
	"Regular",
	"Area",
	"Melee",
	"Missile",
	"Blocking",
	"Information",
	"Enchantment",
	"Special",
};

aSpellTypeData = {
	"IQ/Hard",
	"IQ/Very Hard",
};

aSpellTypeAbbrData = {
	"IQ/H",
	"IQ/VH",
};

aTraitTypeData = {
	"Advantage",
	"Perk",
	"Disadvantage",
	"Quirk",
	"Feature",
};

aItemTypeData = {
	"",
	"Equipment",
	"Defense",
	"Melee Weapon",
	"Ranged Weapon",
	"Melee Weapon, Ranged Weapon",
	"Defense, Melee Weapon",
	"Defense, Ranged Weapon",
	"Defense, Melee Weapon, Ranged Weapon",
};

aVehicleTypeData = {
	"",
	"Ground Vehicle",
	"Watercraft",
	"Aircraft",
	"Spacecraft",
};

--
-- Damage and injury
--

aDamageTypeData = {
	"aff",
	"burn",
	"cor",
	"cr",
	"cut",
	"dkb",
	"nkb",
	"dbt",
	"nbt",
	"ex",
	"exp",
	"fat",
	"frag",
	"imp",
	"inc",
	"pi-",
	"pi",
	"pi+",
	"pi++",
	"rad",
	"sur",
	"tox",
	"con",
};

-- The words of a stat block for each damage type
tDamageWords = {
	["small piercing"] = "pi-", ["large piercing"] = "pi+", ["huge piercing"] = "pi++", piercing = "pi",
	affliction = "aff", burning = "burn", corrosion = "cor", corrosive = "cor", crushing = "cr", cutting = "cut",
	explosion = "exp", explosive = "exp", fatigue = "fat", impaling = "imp", incendiary = "inc", radiation = "rad", toxic = "tox",
};

-- The equipment tables write explosive damage as "ex" (B269), Innate Attacks as "exp" (B104)
tDamageTypeAliases = {
	["ex"] = "exp",
	["exp"] = "ex",
};

aHitLocationData = {
	"Eye",
	"Skull",
	"Face",
	"Arm",
	"Leg",
	"Torso",
	"Groin",
	"Hand",
	"Foot",
	"Neck",
	"Vitals",
};

aInjuryToleranceData = {
	"None",
	"Unliving",
	"Homogeneous",
	"Diffuse",
};

aWoundsData = {
	["burn"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 1 },
		Eye = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 1 },
		Vitals = { ["None"] = 2, ["Unliving"] = 2, ["Homogeneous"] = 1 },
		Other = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 1 },
	},

	["cor"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 1 },
		Face = { ["None"] = 1.5, ["Unliving"] = 1.5, ["Homogeneous"] = 1 },
		Neck = { ["None"] = 1.5, ["Unliving"] = 1.5, ["Homogeneous"] = 1 },
		Other = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 1 },
	},

	["cr"] = {
		Neck = { ["None"] = 1.5, ["Unliving"] = 1.5, ["Homogeneous"] = 1 },
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 1 },
		Other = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 1 },
	},

	["cut"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 1.5 },
		Neck = { ["None"] = 2, ["Unliving"] = 2, ["Homogeneous"] = 1.5 },
		Other = { ["None"] = 1.5, ["Unliving"] = 1.5, ["Homogeneous"] = 1.5 },
	},

	["imp"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 0.5 },
		Eye = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 0.5 },
		Vitals = { ["None"] = 3, ["Unliving"] = 3, ["Homogeneous"] = 0.5 },
		Arm = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
		Leg = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
		Hand = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
		Foot = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
		Other = { ["None"] = 2, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
	},

	["pi-"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 0.1 },
		Eye = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 0.1 },
		Vitals = { ["None"] = 3, ["Unliving"] = 3, ["Homogeneous"] = 0.1 },
		Other = { ["None"] = 0.5, ["Unliving"] = 0.2, ["Homogeneous"] = 0.1 },
	},

	["pi"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 0.2 },
		Eye = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 0.2 },
		Vitals = { ["None"] = 3, ["Unliving"] = 3, ["Homogeneous"] = 0.2 },
		Other = { ["None"] = 1, ["Unliving"] = (1 / 3), ["Homogeneous"] = 0.2 },
	},

	["pi+"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = (1 / 3) },
		Eye = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = (1 / 3) },
		Vitals = { ["None"] = 3, ["Unliving"] = 3, ["Homogeneous"] = (1 / 3) },
		Arm = { ["None"] = 1, ["Unliving"] = 0.5, ["Homogeneous"] = (1 / 3) },
		Leg = { ["None"] = 1, ["Unliving"] = 0.5, ["Homogeneous"] = (1 / 3) },
		Hand = { ["None"] = 1, ["Unliving"] = 0.5, ["Homogeneous"] = (1 / 3) },
		Foot = { ["None"] = 1, ["Unliving"] = 0.5, ["Homogeneous"] = (1 / 3) },
		Other = { ["None"] = 1.5, ["Unliving"] = 0.5, ["Homogeneous"] = (1 / 3) },
	},

	["pi++"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 0.5 },
		Eye = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 0.5 },
		Vitals = { ["None"] = 3, ["Unliving"] = 3, ["Homogeneous"] = 0.5 },
		Arm = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
		Leg = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
		Hand = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
		Foot = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
		Other = { ["None"] = 2, ["Unliving"] = 1, ["Homogeneous"] = 0.5 },
	},

	["tox"] = {
		All = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 1 },
	},
};

tArmorDivisors = {
	["(1/10)"] = 0.1,
	["(1/5)"] = 0.2,
	["(1/2)"] = 0.5,
	["(inf)"] = 0,
	["(inf.)"] = 0,
	["(∞)"] = 0,
};

aHardenedData = {
	"None",
	"1",
	"2",
	"3",
	"4",
	"5",
	"6",
};

--
-- Creature types
--

creaturedefaulttype = "";
creaturetype = {};
creaturesubtype = {};

--
-- Conditions
--

conditionnames = {
	"Blinded",
	"Crawling",
	"Crouched",
	"Dead",
	"Destroyed",
	"Drunk",
	"Grappled",
	"Kneeling",
	"Mental Stun",
	"Mental Stun (Will)",
	"Mortally Wounded",
	"Mounted",
	"Nauseated",
	"On Fire",
	"On Fire (Partial)",
	"Physical Stun",
	"Pinned",
	"Prone",
	"Seated",
	"Shock",
	"Spell On",
	"Surprised",
	"Tipsy",
	"Unconscious",
};

conditionbuttongroups = {
	{ sTitleRes = "effect_group_posture", aConditions = { "Crawling", "Crouched", "Kneeling", "Prone", "Seated", "Mounted" } },
	{ sTitleRes = "effect_group_injury", aConditions = {
		"Physical Stun", "Mental Stun", "Mental Stun (Will)", "Surprised",
		"Shock", "Unconscious", "Mortally Wounded", "Dead", "Destroyed",
	} },
	{ sTitleRes = "effect_group_hazards", aConditions = { "Blinded", "Nauseated", "Tipsy", "Drunk", "On Fire", "On Fire (Partial)" } },
};

DX_IQ_PENALTY = "CHECK(dx,iq,will,per,ability,!resistance,!recovery): ";
INCAPACITATED = "SKIPTURN; MOVE: =0; ATK: disabled; DEF: disabled; IMMUNE(stunned)";

conditionpresets = {
	["Physical Stun"] = { sExpiration = "incend", sTags = "RECOVER: HT on end; SKIPTURN; DEF: -4" },
	["Mental Stun"] = { sExpiration = "incend", sTags = "RECOVER: IQ on end; SKIPTURN; DEF: -4 IF !Physical Stun" },
	["Mental Stun (Will)"] = { sEffectName = "Mental Stun", sExpiration = "incend", sTags = "RECOVER: Will on end; SKIPTURN; DEF: -4 IF !Physical Stun" },
	["Consciousness Roll"] = { sApply = "action", bNoButton = true },
	["Unconscious"] = { sTags = INCAPACITATED },
	["Mortally Wounded"] = { sTags = INCAPACITATED },
	["Dead"] = { sTags = INCAPACITATED },
	["Destroyed"] = { sTags = INCAPACITATED },
	["Crouched"] = { sTags = "ATK(melee): -2; @ATK(ranged): -2; MOVE: /1.5" },
	["Kneeling"] = { sTags = "ATK(melee): -2; DEF: -2; @ATK(ranged): -2; MOVE: /3" },
	["Seated"] = { sTags = "ATK(melee): -2; DEF: -2; @ATK(ranged): -2; MOVE: =0" },
	["Crawling"] = { sTags = "ATK(melee): -4; DEF: -3; @ATK(ranged): -2; MOVE: /3" },
	["Prone"] = { sTags = "ATK(melee): -4; DEF: -3; @ATK(ranged): -2; MOVE: =1" },
	["Grappled"] = { sTags = "CHECK(dx): -4; ATK(ranged): disabled; MOVE: =0" },
	["Pinned"] = { sTags = "MOVE: =0; ATK: disabled; DEF: disabled" },
	["Blinded"] = { sTags = "ATK: -10; DEF: -4" },
	["Tipsy"] = { sTags = DX_IQ_PENALTY .. "-1" },
	["Drunk"] = { sTags = DX_IQ_PENALTY .. "-2" },
	["Nauseated"] = { sTags = "CHECK(!defense): -2; DEF: -1" },
	["On Fire"] = { sExpiration = "incend", sTags = "TAKEDMG: 1d-1 burn on start; CHECK(dx): -3" },
	["On Fire (Partial)"] = { sExpiration = "incend", sTags = "TAKEDMG: 1d-4 burn on start; CHECK(dx): -2" },
	["Shock"] = { sExpiration = "endnext", sTags = DX_IQ_PENALTY .. "-1; STACK" },
	["Spell On"] = { sExpiration = "incend", sTags = "SPELL: -1; STACK" },
	["Surprised"] = { sExpiration = "incend" },
	-- Names of effects in the GURPS 4e Effects module
	["Deceptive Attack"] = { bNoButton = true },
	["Extra Effort (Feverish Defense)"] = { bNoButton = true },
	["Extra Effort (Flurry of Blows)"] = { bNoButton = true },
	["Extra Effort (Mighty Blow)"] = { bNoButton = true },
	["Retreat"] = { bNoButton = true },
};

conditionaliases = {
	["All Out Attack"] = { "All Out Attack (Determined)", "All Out Attack (Double)", "All Out Attack (Strong)" },
	["All Out Defense"] = { "All Out Defense (Block)", "All Out Defense (Dodge)", "All Out Defense (Double)", "All Out Defense (Parry)" },
	["Crippled"] = { "Crippled (Arm)", "Crippled (Hand)", "Crippled (Leg)", "Crippled (Foot)" },
	["Stunned"] = { "Physical Stun", "Mental Stun" },
};

conditiongroups = {
	["Posture"] = { "Crawling", "Crouched", "Kneeling", "Prone", "Seated", "Supine" },
	["Cover"] = { "Cover (Very Light)", "Cover (Light)", "Cover (Medium)", "Cover (Heavy)", "Cover (Full)" },
	["Mental Stun"] = { "Mental Stun", "Mental Stun (Will)" },
	["Maneuver"] = { "All Out Attack (Double)", "All Out Attack (Determined)", "All Out Attack (Strong)", "All Out Defense (Dodge)", "All Out Defense (Parry)", "All Out Defense (Block)", "All Out Defense (Double)", "Committed Attack (Determined)", "Committed Attack (Strong)" },
};

-- Adding the condition removes these, but not the other way round
local STUNS = { "Physical Stun", "Mental Stun" };
conditionclears = { ["Unconscious"] = STUNS, ["Mortally Wounded"] = STUNS, ["Dead"] = STUNS, ["Destroyed"] = STUNS };

--
-- Effect icons on tokens
--

bonuscomps = {};

condcomps = {
	["All Out Attack"] = "cond_GURPS4e_aoa",
	["All Out Attack (Determined)"] = "cond_GURPS4e_aoa",
	["All Out Attack (Double)"] = "cond_GURPS4e_aoa",
	["All Out Attack (Strong)"] = "cond_GURPS4e_aoa",
	["All Out Defense"] = "cond_GURPS4e_aod",
	["All Out Defense (Block)"] = "cond_GURPS4e_aod",
	["All Out Defense (Dodge)"] = "cond_GURPS4e_aod",
	["All Out Defense (Double)"] = "cond_GURPS4e_aod",
	["All Out Defense (Parry)"] = "cond_GURPS4e_aod",
	["Blinded"] = "cond_GURPS4e_blinded",
	["Bound"] = "cond_GURPS4e_bound",
	["Committed"] = "cond_GURPS4e_committed",
	["Committed Attack (Determined)"] = "cond_GURPS4e_committed",
	["Committed Attack (Strong)"] = "cond_GURPS4e_committed",
	["Cover (Very Light)"] = "cond_GURPS4e_cover",
	["Cover (Light)"] = "cond_GURPS4e_cover",
	["Cover (Medium)"] = "cond_GURPS4e_cover",
	["Cover (Heavy)"] = "cond_GURPS4e_cover",
	["Cover (Full)"] = "cond_GURPS4e_cover",
	["Crawling"] = "cond_GURPS4e_posture_crawling",
	["Crippled"] = "cond_GURPS4e_crippled",
	["Crippled (Arm)"] = "cond_GURPS4e_crippled_arm",
	["Crippled (Hand)"] = "cond_GURPS4e_crippled_arm",
	["Crippled (Leg)"] = "cond_GURPS4e_crippled_leg",
	["Crippled (Foot)"] = "cond_GURPS4e_crippled_leg",
	["Crouched"] = "cond_GURPS4e_posture_crouched",
	["Disarmed"] = "cond_GURPS4e_disarmed",
	["Drunk"] = "cond_GURPS4e_drunk",
	["Flying"] = "cond_GURPS4e_flying",
	["Grappled"] = "cond_GURPS4e_grappled",
	["Kneeling"] = "cond_GURPS4e_posture_kneeling",
	["Mounted"] = "cond_GURPS4e_mounted",
	["Nauseated"] = "cond_GURPS4e_sickened",
	["On Fire"] = "cond_GURPS4e_onfire",
	["On Fire (Partial)"] = "cond_GURPS4e_onfire",
	["Pinned"] = "cond_GURPS4e_pinned",
	["Prone"] = "cond_GURPS4e_posture_prone",
	["Reloading"] = "cond_GURPS4e_reloading",
	["Seated"] = "cond_GURPS4e_posture_seated",
	["Shock"] = "cond_GURPS4e_shock",
	["Sickened"] = "cond_GURPS4e_sickened",
	["Spell"] = "cond_GURPS4e_spell",
	["Spell On"] = "cond_GURPS4e_spell",
	["Mental Stun"] = "cond_GURPS4e_stunned",
	["Physical Stun"] = "cond_GURPS4e_stunned",
	["Stunned"] = "cond_GURPS4e_stunned",
	["Supine"] = "cond_GURPS4e_posture_supine",
	["Surrendered"] = "cond_GURPS4e_surrendered",
	["Surprised"] = "cond_GURPS4e_surprised",
	["Tipsy"] = "cond_GURPS4e_drunk",
	["Unconscious"] = "cond_GURPS4e_unconscious",
	["Unready"] = "cond_GURPS4e_unready",

	["Aim"] = "effect_GURPS4e_aim",
};

othercomps = {};
