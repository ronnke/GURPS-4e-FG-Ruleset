--
-- Please see the license.html file included with this distribution for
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
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 1.5 },
		Face = { ["None"] = 1.5, ["Unliving"] = 1.5, ["Homogeneous"] = 1.5 },
		Neck = { ["None"] = 1.5, ["Unliving"] = 1.5, ["Homogeneous"] = 1.5 },
		Other = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 1 },
	},

	["cr"] = {
		Neck = { ["None"] = 1.5, ["Unliving"] = 1.5, ["Homogeneous"] = 1.5 },
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 1 },
		Other = { ["None"] = 1, ["Unliving"] = 1, ["Homogeneous"] = 1 },
	},

	["cut"] = {
		Skull = { ["None"] = 4, ["Unliving"] = 4, ["Homogeneous"] = 1.5 },
		Neck = { ["None"] = 2, ["Unliving"] = 2, ["Homogeneous"] = 2 },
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
	["(1/5)"] = 0.2,
	["(0.2)"] = 0.2,
	["(1/2)"] = 0.5,
	["(0.5)"] = 0.5,
	["(1)"] = 1,
	["(2)"] = 2,
	["(3)"] = 3,
	["(5)"] = 5,
	["(10)"] = 10,
	["(100)"] = 100,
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
	"AoA (Double)",
	"AoA (Determined)",
	"AoA (Strong)",
	"AoD (Dodge)",
	"AoD (Parry)",
	"AoD (Block)",
	"Blinded",
	"Bound",
	"Committed",
	"Consciousness Roll",
	"Cover",
	"Cover (Very Light)",
	"Cover (Light)",
	"Cover (Medium)",
	"Cover (Heavy)",
	"Cover (Full)",
	"Crippled",
	"Crouched",
	"Dead",
	"Destroyed",
	"Disarmed",
	"Drunk",
	"Flying",
	"Grappled",
	"Kneeling",
	"Mental Stun",
	"Mental Stun (Will)",
	"Mortally Wounded",
	"Mounted",
	"On Fire",
	"Physical Stun",
	"Pinned",
	"Prone",
	"Reloading",
	"Seated",
	"Shock",
	"Sickened",
	"Spell",
	"Supine",
	"Surrendered",
	"Surprised",
	"Unconscious",
	"Unready",
};

conditionpresets = {
	["AoA (Double)"] = { sEffectName = "All Out Attack (Double)", nDuration = 1, sExpiration = "", sTags = "DEF: =0" },
	["AoA (Determined)"] = { sEffectName = "All Out Attack (Determined)", nDuration = 1, sExpiration = "", sTags = "DEF: =0;ATK: +4 melee;ATK: +1 ranged;" },
	["AoA (Strong)"] = { sEffectName = "All Out Attack (Strong)", nDuration = 1, sExpiration = "", sTags = "DEF: =0;DMG: +2 melee" },
	["AoD (Dodge)"] = { sEffectName = "All Out Defense (Dodge)", nDuration = 1, sExpiration = "", sTags = "DEF: +2 dodge" },
	["AoD (Parry)"] = { sEffectName = "All Out Defense (Parry)", nDuration = 1, sExpiration = "", sTags = "DEF: +2 parry" },
	["AoD (Block)"] = { sEffectName = "All Out Defense (Block)", nDuration = 1, sExpiration = "", sTags = "DEF: +2 block" },
	["Committed"] = { nDuration = 1, sExpiration = "" },
	["Shock"] = { nDuration = 0, sExpiration = "endnext" },
	["On Fire"] = { nDuration = 0, sExpiration = "incend" },
	["Spell"] = { nDuration = 0, sExpiration = "incend" },
	-- Both at once are still -4 to defend, so mental stun leaves the penalty to physical stun when its bearer has both
	["Physical Stun"] = { nDuration = 0, sExpiration = "incend", sTags = "SKIPTURN; DEF: -4" },
	["Mental Stun"] = { nDuration = 0, sExpiration = "incend", sTags = "SKIPTURN; IF: !Physical Stun; DEF: -4" },
	-- RECOVER names what the roll to shake it off is made on: IQ without it (see ActionInjuryRoll)
	["Mental Stun (Will)"] = { sEffectName = "Mental Stun", nDuration = 0, sExpiration = "incend", sTags = "RECOVER: Will; SKIPTURN; IF: !Physical Stun; DEF: -4" },
	["Surprised"] = { nDuration = 0, sExpiration = "incend" },
	-- Expires on its bearer's next action: the roll to stay conscious that action calls for (see ActionInjuryRoll)
	["Consciousness Roll"] = { sApply = "action" },
	["Unconscious"] = { sTags = "SKIPTURN" },
	["Mortally Wounded"] = { sTags = "SKIPTURN" },
	["Dead"] = { sTags = "SKIPTURN" },
	["Destroyed"] = { sTags = "SKIPTURN" },
	["Crouched"] = { sTags = "ATK: -2 melee; @ATK: -2 ranged" },
	["Kneeling"] = { sTags = "ATK: -2 melee; DEF: -2; @ATK: -2 ranged" },
	["Seated"] = { sTags = "ATK: -2 melee; DEF: -2; @ATK: -2 ranged" },
	["Prone"] = { sTags = "ATK: -4 melee; DEF: -3; @ATK: -2 ranged" },
	["Supine"] = { sTags = "ATK: -4 melee; DEF: -3; @ATK: -2 ranged" },
};

-- Names conditions used to go by, with those that stand for them now: "IF: Stunned" and "IMMUNE: stunned" still work
conditionaliases = {
	["Stunned"] = { "Physical Stun", "Mental Stun" },
};

--
-- Effect icons on tokens
--

bonuscomps = {};

condcomps = {
	["All Out Attack"] = "cond_GURPS4e_aoa",
	["All Out Defense"] = "cond_GURPS4e_aod",
	["Blinded"] = "cond_GURPS4e_blinded",
	["Bound"] = "cond_GURPS4e_bound",
	["Committed"] = "cond_GURPS4e_committed",
	["Cover"] = "cond_GURPS4e_cover",
	["Cover (Very Light)"] = "cond_GURPS4e_cover_vlight",
	["Cover (Light)"] = "cond_GURPS4e_cover_light",
	["Cover (Medium)"] = "cond_GURPS4e_cover_medium",
	["Cover (Heavy)"] = "cond_GURPS4e_cover_heavy",
	["Cover (Full)"] = "cond_GURPS4e_cover_full",
	["Crippled"] = "cond_GURPS4e_crippled",
	["Crouched"] = "cond_GURPS4e_posture_crouched",
	["Disarmed"] = "cond_GURPS4e_disarmed",
	["Drunk"] = "cond_GURPS4e_drunk",
	["Flying"] = "cond_GURPS4e_flying",
	["Grappled"] = "cond_GURPS4e_grappled",
	["Kneeling"] = "cond_GURPS4e_posture_kneeling",
	["Mounted"] = "cond_GURPS4e_mounted",
	["On Fire"] = "cond_GURPS4e_onfire",
	["Pinned"] = "cond_GURPS4e_pinned",
	["Prone"] = "cond_GURPS4e_posture_prone",
	["Reloading"] = "cond_GURPS4e_reloading",
	["Seated"] = "cond_GURPS4e_posture_seated",
	["Shock"] = "cond_GURPS4e_shock",
	["Sickened"] = "cond_GURPS4e_sickened",
	["Spell"] = "cond_GURPS4e_spell",
	["Mental Stun"] = "cond_GURPS4e_stunned",
	["Physical Stun"] = "cond_GURPS4e_stunned",
	["Stunned"] = "cond_GURPS4e_stunned",
	["Supine"] = "cond_GURPS4e_posture_supine",
	["Surrendered"] = "cond_GURPS4e_surrendered",
	["Surprised"] = "cond_GURPS4e_surprised",
	["Unconscious"] = "cond_GURPS4e_unconscious",
	["Unready"] = "cond_GURPS4e_unready",

	["Aim"] = "effect_GURPS4e_aim",
};

othercomps = {};
