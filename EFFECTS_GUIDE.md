# GURPS 4e Ruleset: Writing Effects

This guide explains how to write effects for the GURPS 4e ruleset in Fantasy Grounds Unity. It covers what the ruleset automates today, as built in the current code (`scripts/manager_effect_GURPS4e.lua` and the action managers that read it). Anything not listed here is not automated: apply it by hand with the modifier box.

All modifiers are GURPS modifiers. A number on a success roll changes effective skill (the target number), not the 3d6 roll. A number on a damage tag adds to the damage. A number on an injury tag adds to the injury, after DR and the wound modifier.

Words used in this guide:

- The **bearer** is the combatant that has the effect.
- The **attacker** and the **target** are the two sides of an attack, a defense or a hit.
- A **hit** is damage that has landed on a combatant in the Combat Tracker (CT) and waits in its damage list.
- The **damage window** is that list in the CT, where the injury of each hit is worked out and applied.

Sections:

1. Effect basics
2. Adding effects
3. Roll modifier tags
4. Damage and injury tags
5. Ongoing tags
6. Duration and expiration
7. Conditionals
8. Built-in conditions
9. Automatic effects
10. Worked examples
11. What is not automated
12. Quick reference

---

## 1. Effect basics

An effect is a line of text placed on a combatant in the CT. Effects only work on combatants that are in the CT.

An effect is made of **parts separated by semicolons**:

```
Prone; ATK: -4 melee; DEF: -3; @ATK: -2 ranged
```

- **Untagged parts** (like `Prone`) are names. The first one is shown as the effect's name. Names are also what conditions, `IF:` checks and `IMMUNE:` match against.
- **Tagged parts** have the form `TAG: number filters`. The tag is in capitals and ends with a colon.

### Tagged part syntax

```
TAG: <number or dice> <filter>, <filter>, ...
```

| Piece | Meaning | Example |
|---|---|---|
| Number | A modifier. Use `+` or `-`. | `DEF: +1` |
| Dice | In place of the number, for the tags that take dice (see Dice below). | `DMG: 1d+1` |
| `x` / `/` | In place of the number, for the damage and injury tags: multiplies or divides instead of adding (section 4, Multipliers and rounding). | `DMG: x2.5` |
| `[up]` / `[down]` / `[nearest]` | For the same tags: how a fraction is rounded. It rounds down when none is given. | `DMG: /2.5 [up]` |
| `half-up` / `half-down` / `half` | In place of the number, for the success, reaction and initiative tags: halves the roll instead of adding to it (section 3, Halving). | `DEF: half-up dodge` |
| Filters | Words after the number, **separated by commas**, that limit what the part applies to. Case does not matter. | `SKILL: +2 Stealth, Climbing` |
| `!word` | Excludes rolls with that word. | `CHECK: -2 !attack` |
| `self` / `!self` | Only (or never) when the roll's target is the bearer. | `DEF: +1 !self` |
| `@TAG` | A tag that starts with `@` is put on the **other** side. `@ATK`, `@DMG` and `@INJ` go on the target, and `@DEF` goes on the attacker. | `@ATK: -2 ranged` |

### Filters

A part with **no filters** applies to every roll that reads its tag.

Filters are matched against words that describe the roll: its kind (skill, attack, dodge and so on), the skill or weapon name, the attribute it is based on, damage types, hit location, and so on. Sections 3 and 4 list the words each tag can use.

Use commas between filters. `CHECK: -2 dx, iq` means "DX or IQ". `CHECK: -2 dx iq` is read as one phrase, "dx iq", and will not match anything.

A skill name with a specialization also matches its base name. `SKILL: +1 Guns` applies to `Guns (Pistol)` and `Guns (Rifle)`. `SKILL: +1 Guns (Pistol)` applies only to that one.

### Dice

Seven tags take dice: `DMG`, `@DMG`, `INJ`, `@INJ`, `DMGO`, `FATO` and `HEALO`. Every other tag uses only its number, and dice written in it are ignored.

Dice are written in GURPS notation:

- `1d` is 1d6, and `4d+2` is 4d6+2.
- Dice with other sides are written out, such as `1d4+2`.
- `1d6+1` works too, and so do mixes such as `2d+1d4+3`.

The dice of an effect are thrown on the table as effect dice, which the chat writes as `p6` in place of `d6`:

- **`DMG`** dice join the damage roll. `2d+1` with `DMG: 2d` is thrown as `2d6+2p6+1`.
- **`@DMG`** dice join a damage roll made at the bearer, the same way (section 4 has the exceptions).
- **`DMGO` and `FATO`** are thrown as a damage roll at the start of the bearer's turn.
- **`HEALO`, `INJ` and `@INJ`** are thrown as a roll of their own, shown in chat as `[EFFECT]` with the tag, such as `[EFFECT] INJ: 1d imp`. So is `@DMG` when its dice did not join the damage roll.

`DMG` dice are thrown by whoever rolls the damage. The GM's client throws the others, and they follow the same rules as any GM roll for who sees them. They are always secret when the effect is for the GM only or its bearer is hidden on the combat tracker.

### Stacking

All matching parts add together. Two effects with `DEF: +1` give +2. The total shows on the roll in chat as `[EFFECTS +2]`.

The exceptions are `VULN` and `DMGRED`, where only the highest value counts, and multipliers such as `DMG: x2`, which multiply together (section 4).

---

## 2. Adding effects

- **Effects window** (sidebar): build an effect, set its duration and expiration, and drag it onto a CT entry or token. The condition buttons add ready-made GURPS conditions (section 8).
- **CT effect list**: right-click a combatant and add an effect, or type directly into an existing effect.
- **Targeted effects**: an effect that has targets (set by dragging it with targets selected, or with the target controls on the effect) only applies to rolls against those targets. Untargeted effects apply to every roll.
- **Source**: the effect's source is the combatant that applied it. Timing for "on the source's turn" uses it (section 6).

---

## 3. Roll modifier tags

These tags change success rolls, attacks, defenses, damage and injury. They are read when the roll is made. The last three in the table are the exception: `@DMG`, `INJ` and `@INJ` are read in the damage window, and section 4 covers them in full.

| Tag | Read by | Filter words it can use |
|---|---|---|
| `ST`, `DX`, `IQ`, `HT`, `WILL`, `PER` | Rolls against that attribute only | the attribute name |
| `CHECK` | Attribute, skill, spell, power, attack and defense rolls | everything the roll provides (see the rows below) |
| `SKILL` | Skill rolls, relative skill rolls, NPC ability rolls | `skill`, the skill name, its attribute (`dx`, `iq`, ...). NPC abilities also give `ability`. |
| `SPELL` | Spell rolls | `spell`, the spell name, its attribute |
| `POWER` | Power and "other" ability rolls | `power` or `other`, the name, its attribute |
| `ATK` | Melee and ranged attack rolls | `attack`, `melee` or `ranged`, the weapon name, the mode name |
| `@ATK` | Put on the **target**: attacks made against the bearer | same as `ATK` |
| `DEF` | Dodge, parry and block rolls | `defense`, `dodge`, `parry` or `block`, the weapon name, the mode name |
| `@DEF` | Put on the **attacker**: defenses made against the bearer (only when the defender has the attacker targeted) | same as `DEF` |
| `REACT` | Reaction rolls | `reaction` |
| `INIT` | Initiative rolls, from the sheet and from the CT menu | `initiative` |
| `DMG` | Damage rolls by the bearer | `damage`, `melee` or `ranged`, the weapon name, the mode name, each damage type (`cut`, `cr`, `imp`, `burn`, ...) |
| `@DMG` | Put on the **target**: the damage of each hit on the bearer, changed in the damage window before DR | the hit location, each damage type, `melee` or `ranged`, the weapon name, the mode name |
| `INJ` | Put on the **attacker**: the injury of each hit the bearer makes, changed in the damage window after DR and the wound modifier | same as `@DMG` |
| `@INJ` | Put on the **target**: the injury of each hit on the bearer, changed the same way | same as `@DMG` |

### How these tags behave

- **Numbers on success rolls change effective skill.** `SKILL: +2 Stealth` makes Stealth 12 into 14 for that roll.
- **Attribute tags do not reach skills.** `DX: -2` changes DX rolls only, not DX-based skills or attacks. That follows GURPS: skills are their own effective values. To reach everything DX-based, combine tags in one effect:
  `Hurt Hand; DX: -2; CHECK: -2 dx; ATK: -2`
  Here `CHECK: -2 dx` reaches DX-based skills, spells and powers (they carry their attribute as a filter word), and `ATK: -2` covers attacks.
- **Will and Per are separate tags.** `IQ: -2` does not change Will or Per rolls. Add `WILL:` and `PER:` if the effect should.
- **`CHECK` with an attribute filter skips attacks and defenses**, because those rolls don't carry an attribute word. `CHECK: -2 dx` therefore does not change attacks or dodges. Add `ATK:` or `DEF:` explicitly.
- **`ST` does not change damage or lifting.** It only changes ST rolls. Use `DMG:` for damage.
- **`DMG` joins the attacker's damage roll.** Its number and dice become part of the roll, so DR is taken off them, the wound modifier multiplies them, and half damage at range halves them. Fixed damage with no dice takes no `DMG` effects.
- **`DMG` can multiply the roll.** `DMG: x2` doubles the damage and `DMG: /2` halves it, after everything is added (section 4, Multipliers and rounding).
- **Weapon damage in parts gets `DMG` on each part.** A weapon with damage such as `1d imp, 2d cut` makes a damage roll for each part, and `DMG` is added to every part it matches. `DMG: +1 cut` changes only the cut roll.
- **For the target's side of damage, use `@DMG`. To change injury instead of damage, use `INJ` or `@INJ`.** Section 4 explains the difference.

### Halving: half-up, half-down and half

A halving word can be used in place of the number in the tags for success rolls, reaction and initiative, which is every tag in the table above except `DMG`, `@DMG`, `INJ` and `@INJ`. It halves before other modifiers.

The halving words do nothing in the damage and injury tags. Write `/2` there, with a rounding marker if needed: `DMG: /2 [up]` (section 4, Multipliers and rounding). They also do nothing in the ongoing tags of section 5.

| Word | Rounds | 11 becomes | 12 becomes |
|---|---|---|---|
| `half-up` | up | 6 | 6 |
| `half-down` | down | 5 | 6 |
| `half` | to the nearest whole number, and a half that ends in .5 goes up | 6 | 6 |

Halving a whole number leaves a whole number or one that ends in .5, so `half` and `half-up` give the same result. Use whichever reads better.

| Tag | What is halved |
|---|---|
| `ST`, `DX`, `IQ`, `HT`, `WILL`, `PER` | Rolls against the attribute itself use half. Skills, spells and powers based on it are not changed. |
| `CHECK`, `SKILL`, `SPELL`, `POWER` | The level rolled against. |
| `ATK`, `@ATK` | The attack's skill level. |
| `DEF`, `@DEF` | The dodge, parry or block score. |
| `REACT` | The reaction dice. Modifiers from other effects and the modifier box are added after. |
| `INIT` | The initiative die, before the d4x and d6x options scale it. Other `INIT` modifiers, the modifier box and Basic Speed are added after. |

- Filters work as for other modifiers: `SKILL: half-down Stealth`, `Exhausted; DEF: half-up`, `Weakened; ATK: half-down melee`.
- Each tag halves only its own rolls.
- A roll is halved once. If more than one halving word applies, `half-up` wins, then `half`, then `half-down`.
- `half` only halves when it stands in place of the number. `ATK: +1 Half Sword` is a +1 for the weapon named Half Sword.
- With `REACT: half-down` and `REACT: +2`, reaction dice of 11 become 5, then 7.
- Thrust, swing and Basic Lift are not changed. Halving works on rolls, not on scores.

---

## 4. Damage and injury tags

These tags are read in the damage window, each time it works out the injury of a hit. It works the injury out again whenever you change the hit's damage, DR, hit location or other fields, so reading these tags never uses an effect up.

| Tag | Put on | What it does |
|---|---|---|
| `@DMG: n` | the target | Adds n to the damage of each hit on the bearer, before DR. `@DMG: x2` or `@DMG: /2` multiplies or divides it. |
| `DR: n` | the target | Adds n to the bearer's DR. |
| `VULN: n` | the target | Multiplies the injury by n. Only the highest `VULN` counts. `VULN: x2` is the same as `VULN: 2`. |
| `DMGRED: n` | the target | Divides the injury by n, to a minimum of 1. Only the highest `DMGRED` counts. `DMGRED: /2` is the same as `DMGRED: 2`. |
| `IMMUNE` | the target | No injury from matching damage. With no filters, no injury at all. |
| `INJ: n` | the attacker | Adds n to the injury of each hit the bearer makes. `INJ: x2` or `INJ: /2` multiplies or divides it. |
| `@INJ: n` | the target | Adds n to the injury of each hit on the bearer. `@INJ: x2` or `@INJ: /2` multiplies or divides it. |

`@DMG`, `INJ` and `@INJ` take a number, dice or a multiplier. `VULN` and `DMGRED` take a number or a multiplier. `DR` takes a number.

### Filters

Every tag in the table except `IMMUNE` can filter on these words:

- **The hit location**, as written in the damage window: `Eye`, `Skull`, `Face`, `Neck`, `Torso`, `Vitals`, `Groin`, `Arm`, `Leg`, `Hand`, `Foot`.
- **The damage type**, in the GURPS abbreviations of the damage roll: `cr`, `cut`, `imp`, `pi-`, `pi`, `pi+`, `pi++`, `burn`, `cor`, `tox`, `fat`, `aff`, `ex`, `frag`, `inc`, `rad`, `sur`, `con`, `dkb`, `nkb`, `dbt`, `nbt`, `exp`.
- **What made the hit**: `melee` or `ranged`, the weapon name and the mode name. These are the same words `DMG` uses on the damage roll.

`IMMUNE` filters on the damage type only.

Damage that was not rolled from a weapon, such as a number dropped on the CT, matches no weapon, mode, `melee` or `ranged` filter. Ongoing damage (section 5) matches the name of its effect as its weapon name.

### Multipliers and rounding

Six tags can multiply or divide: `DMG`, `@DMG`, `INJ`, `@INJ`, `VULN` and `DMGRED`. Their numbers can also have a decimal part.

| Written | Meaning |
|---|---|
| `DMG: x2.5` | Multiplies by 2.5. `*2.5` means the same. |
| `DMG: /5` | Divides by 5. |
| `DMG: +2.4` | Adds 2.4, which is then rounded. |

A rounding marker says what happens to a fraction. Put it anywhere after the tag. Without one the result is rounded **down**.

| Marker | Rounds | Example | Result |
|---|---|---|---|
| `[down]` | down (the default) | `DMG: +2.4 [down]` | adds 2 |
| `[up]` | up | `DMG: +2.4 [up]` | adds 3 |
| `[nearest]` | to the nearest whole number, and .5 goes up | `DMG: +2.5 [nearest]` | adds 3 |
| | | `DMG: x2.5 [up]` | 7 becomes 18 |
| | | `DMG: /2.5 [down]` | 7 becomes 2 |

How they combine:

- **Each tag adds first, then multiplies.** A tag has its own point in the sequence (below). At that point all its matching numbers and dice are added, and then its multipliers are applied to the result. `DMG: +2` with `DMG: x2` on a roll of 8 gives (8 + 2) x 2 = 20.
- **Multipliers of the same tag multiply together.** `DMG: x2` and `DMG: x3` give x6. `DMG: x2` and `DMG: /2` cancel out. `VULN` and `DMGRED` are the exception: only the highest counts.
- **Rounding happens twice at most for a tag**: once after its adds and once after its multipliers. If its parts ask for different rounding, `[up]` wins, then `[nearest]`, then `[down]`.
- **Dividing leaves at least 1.** A hit that did damage still does 1 damage after `DMG` or `@DMG` divides it (crushing damage can go to 0), and a hit that did injury still does 1 injury after `INJ`, `@INJ` or `DMGRED` divides it.
- **A part either adds or multiplies.** To do both, write two parts: `Rage; DMG: +2; DMG: x2`.
- **Filters work as usual**: `DMG: x2 cut`, `@DMG: /2 [up] burn`, `INJ: x1.5 Vitals`.
- **`DMG` multiplies the whole roll**: the dice, the weapon's own adds, `DMG` adds and the modifier box. A roll from the half damage button is halved first, rounding down, and then multiplied. The chat shows the sum, such as `(2d6+3)*2.5`, and the roll is noted `[EFFECTS x2.5]`.
- **Only these six tags.** `ATK: x2` does nothing, and a rounding marker in any other tag is read as a filter word, so that part stops matching.
- **The halving words are not used here.** `DMG: half-up` does nothing. Write `DMG: /2 [up]`.

### How the damage window works out injury

1. **`@DMG`.** Its adds are added to the damage of the hit, and its multipliers then multiply it.
2. **DR.** The target's DR at the hit location, plus `DR` effects, plus 2 for the skull.
3. **Armor divisor.** The DR is divided by the attack's armor divisor, after Hardened reduces the divisor. A divisor below 1 raises the DR, and treats DR 0 as DR 1 [B378].
4. **Penetration.** Damage minus DR.
5. **Wound modifier.** The damage that got through is multiplied for the damage type, hit location and Injury Tolerance, and rounded down. Any damage that got through does at least 1 injury.
6. **`IMMUNE`, `VULN`, `DMGRED`.** `IMMUNE` makes the injury 0. Otherwise `VULN` multiplies it and `DMGRED` divides it.
7. **`INJ` and `@INJ`.** Their adds are added to the injury, and their multipliers then multiply it. The two tags count as one here.
8. **Limb limit.** Injury to an arm or leg stops at just over HP/2, and to a hand or foot at just over HP/3.

The attacker's `DMG` comes before all of this, on the damage roll.

The window's notes list each effect that applied, such as `Damage +2 (effect)`, `Damage x2 (effect)`, `DR +3 (effect)` or `Injury +1 (effect)`.

Example: a 1d+3 cut attack rolls 7 against DR 3.

| Effects | Sum | Injury |
|---|---|---|
| none | (7 - 3) x 1.5 | 6 |
| `@DMG: +2` on the target | (7 + 2 - 3) x 1.5 | 9 |
| `INJ: +1` on the attacker | (7 - 3) x 1.5 + 1 | 7 |
| both | (7 + 2 - 3) x 1.5 + 1 | 10 |

Example with multipliers: a 2d+1 cut attack rolls 8 against DR 3. The attacker has `DMG: +2`, `DMG: x2` and `INJ: +1`. The target has `@DMG: +3`, `@DMG: /2` and `VULN: x2`.

| Step | Sum | Result |
|---|---|---|
| `DMG` on the roll | (8 + 2) x 2 | 20 damage |
| `@DMG` | (20 + 3) / 2, rounded down | 11 damage |
| DR 3 | 11 - 3 | 8 gets through |
| Cutting | 8 x 1.5 | 12 injury |
| `VULN: x2` | 12 x 2 | 24 injury |
| `INJ: +1` | 24 + 1 | 25 injury |

### @DMG, INJ and @INJ

`DMG`, `@DMG` and `INJ` each work at a different point:

- **`DMG`** on the attacker changes the damage roll (section 3). It only applies when that attacker rolls the damage.
- **`@DMG`** on the target changes the damage of every hit on it, in the damage window, so it works however the damage arrives. The added damage is part of the hit: DR is taken off it, the wound modifier multiplies it and it counts for knockback.
- **`INJ`** on the attacker and **`@INJ`** on the target change the injury, after DR, the armor divisor, the wound modifier, `VULN` and `DMGRED`. Nothing else multiplies what they add.

Rules for all three:

- **Negative numbers reduce**, down to 0 damage for `@DMG` and 0 injury for `INJ` and `@INJ`.
- **All matching adds are added together, and all matching multipliers are multiplied together.**
- **`INJ` and `@INJ` only change a hit that does injury.** If nothing gets through DR, or the target is immune, they do nothing.
- **The limb limit still applies** after they are added.
- **`@DMG` dice are thrown with the damage roll** when it is made at the target: dropped on it, or rolled with it targeted. The roll is noted `[EFFECTS 2d6]` and the hit arrives with them counted. The damage window throws them instead when the damage arrives another way (typed in, or dragged from chat), when the roll is halved or multiplied, when the part filters on a hit location, and when the part takes damage off (`@DMG: -1d`). A part with no dice (`@DMG: +2`) is always added in the damage window.
- **Other dice are thrown once for each hit**, the first time the damage window counts them. The roll shows in chat, such as `[EFFECT] INJ: 1d imp`, with `Hit on Orc` under it. The hit keeps that roll if you change its hit location, DR or damage afterwards.
- **The hit waits for its dice.** Until they land the hit's note reads `Rolling effect dice` and its Apply button is hidden. The injury fills in when they land. `INJ` and `@INJ` dice are thrown after any `@DMG` dice have landed, because they only count for a hit that does injury.
- **A targeted effect counts only against its targets.** A targeted `INJ` applies only to hits on those targets. A targeted `@DMG` or `@INJ` applies only to hits from them.
- **`INJ` needs an attacker**, so it does not apply to ongoing damage (`DMGO`, `FATO`). `@DMG` and `@INJ` do.

### Examples

```
Armor (spell); DR: 3
Helmet; DR: 4 skull, face
Fire Resistance; DR: 5 burn
Missile Shield; DR: 5 ranged
Vulnerability (Fire x2); VULN: 2 burn
Damage Reduction /2; DMGRED: 2
Immunity to Poison; IMMUNE: tox
Oil-Soaked; @DMG: +2 burn
Cursed Wound; @DMG: 1d
Bane of Swords; @DMG: +2 Broadsword, Shortsword
Poisoned Blade; INJ: +2 cut, imp
Venom; INJ: 1d imp
Poisoned Dagger; INJ: +2 Dagger
Tough Hide; @INJ: -1
Brittle Bones; @INJ: +1 cr
Giant Strength; DMG: x2 melee
Weakened; DMG: /2 [up]
Glass Jaw; @DMG: x1.5 [nearest] Face, Skull
Stone Skin; @DMG: /2 cut, imp
Deep Wounds; INJ: x1.5 [up]
Unliving; @INJ: /2 imp
```

### IMMUNE also blocks effects by name

`IMMUNE: <name>` stops an effect from being added when one of that effect's untagged names matches. The chat says the target is immune.

```
IMMUNE: stunned      blocks "Stunned" and "Stunned; DEF: -4"
IMMUNE: shock        blocks Shock (including automatic Shock, section 9)
```

Only named immunities block effects. An `IMMUNE` with no words does not.

---

## 5. Ongoing tags

These fire at the **start of the bearer's turn** in combat. The GM's client applies them.

| Tag | Effect | Example |
|---|---|---|
| `DMGO` | Rolls damage onto the bearer. It lands in the damage window as a hit, so DR and the tags of section 4 still apply. | `On Fire; DMGO: 1d-1 burn` |
| `FATO` | Fatigue loss, the same way. | `Exertion; FATO: 1` |
| `HEALO` | Heals HP, or FP with the word `FP`. | `HEALO: 1` or `HEALO: 1d FP` |

All three take a number or dice (section 1, Dice). Dice are thrown on the table, and the damage or healing follows when they land. `HEALO` does nothing if the bearer has no injury, or no fatigue for FP, and throws no dice then.

---

## 6. Duration and expiration

GURPS combat time is one second per turn, so effect durations are counted in **seconds**. The duration unit field shows `SEC`. Minutes are converted to seconds when the effect is added (1 minute = 60). Hours and days never tick in combat.

The expiration button on the effect sets how the duration behaves:

| Button | Behaviour |
|---|---|
| -STA (default) | Counts down at the **start** of the turn. Expires at 0. |
| -END | Counts down at the **end** of the turn. Expires at 0. |
| ENDNEXT | Lasts until the end of the bearer's **next** turn (Effects window only; used by Shock). |
| +STA | Counts **up** at the start of each turn and never expires. Use it to track how long something has lasted (for example, seconds of Concentrate). |
| +END | Counts up at the end of each turn and never expires. |
| HR | Duration in hours. Shown, never counted down in combat. (CT only) |
| DAY | Duration in days. Shown, never counted down in combat. (CT only) |
| PERM | Never expires and has no duration. |

Notes:

- A count-down effect added with a duration of 0 becomes PERM.
- Count-down and count-up use the **source's** turn when the source is in the CT, and otherwise the bearer's turn. A global effect with no source counts once per round.
- Effects added from the condition buttons use the **bearer's** turn (their effect shows `[INITTARGET]`), whoever was active when they were added. All Out Defense therefore lasts until the bearer's next turn. They still record who was active as their source.
- A condition applied some other way (an attack, a spell, a typed effect) keeps the normal timing above. Add `[INITTARGET]` to it to time it on the bearer's turn instead.
- Only one count-up effect with the same name can be on a combatant at a time. Adding a second one is refused with a message.
- Remove an effect by hand when the GM decides it ends. Nothing expires a PERM, HR or DAY effect automatically.

---

## 7. Conditionals

A conditional part controls **every part after it** in the same effect. Put the conditional first.

```
IF: <check>; TAG: ...          checks the bearer
IFT: <check>; TAG: ...         checks the other side of the roll
```

`ELSEIF:`, `ELSEIFT:` and `ELSE` continue a chain. Combine checks with `AND` and `OR`, and negate one with `!`.

| Check | True when | Example |
|---|---|---|
| Condition name | The combatant has that condition or effect name | `IF: Prone` |
| `CONDITION(name)` | Same, written out | `IFT: CONDITION(Stunned)` |
| `CUSTOM(text)` | The combatant has an effect with that name | `IF: CUSTOM(Berserk)` |
| `STATUS(name)` | The combatant's GURPS health status is that one: `Healthy`, `Good`, `Fair`, `Serious`, `Critical`, `Dead`, `Destroyed`, or `Wounded` (any injury) | `IF: Serious` |
| `FACTION(x)` | Faction is `friend`, `neutral` or `foe`; or `ally`, `enemy`, `self`, `notself` relative to the other side | `IFT: FACTION(foe)` |
| `NAME(text)` | The combatant's CT name contains the text | `IFT: NAME(Orc)` |
| `RANGE(n)` | Distance to the other side is n or less (use `<`, `>`, `=`, `>=` for other comparisons) | `IFT: RANGE(2)` |

Examples:

```
Hates Orcs; IFT: NAME(Orc); ATK: +1
Last Stand; IF: Serious; CHECK: +1
Point-Blank; IFT: RANGE(1); ATK: +1 ranged
IF: Prone; DEF: +1 dodge
```

`IFT:` needs a target. A roll made with no target never passes an `IFT:` check.

---

## 8. Built-in conditions

The Effects window has a button for each GURPS condition. Most add just the name, which is useful for token icons and `IF:` checks. These ones add modifiers or timing too:

| Button | Adds | Timing |
|---|---|---|
| All Out Attack | name | 1 second, -STA |
| All Out Defense (Dodge), (Parry), (Block) | name `All Out Defense` with `DEF: +2 dodge`, `parry` or `block` | 1 second, -STA |
| Committed | name | 1 second, -STA |
| Stunned | `DEF: -4` | +END (count up; remove when they recover) |
| Shock | name | ENDNEXT |
| On Fire, Spell, Surprised | name | +END |
| Crouched | `ATK: -2 melee; @ATK: -2 ranged` | PERM |
| Kneeling, Seated | `ATK: -2 melee; DEF: -2; @ATK: -2 ranged` | PERM |
| Prone, Supine | `ATK: -4 melee; DEF: -3; @ATK: -2 ranged` | PERM |

Other conditions available: Blinded, Bound, Cover (and Very Light to Full), Crippled, Disarmed, Drunk, Flying, Grappled, Mounted, Pinned, Reloading, Sickened, Surrendered, Unconscious, Unready. These add no modifiers. Add tags yourself if you want them automated, for example `Grappled; DX: -4; CHECK: -4 dx; ATK: -4`.

Two names do something on their own:

- An effect named `SKIPTURN` makes the CT skip that combatant's turn while it is active.
- An effect named `Aim` shows an aim icon on the token.

---

## 9. Automatic effects

The ruleset adds two effects by itself, to combatants in the CT.

### Shock

When a combatant takes injury, the ruleset adds a Shock effect: -1 per HP of injury (per HP/10 for 20+ HP), to a maximum of -4, until the end of the victim's next turn. A new hit adds to the existing penalty, still capped at -4. It is written as:

```
Shock; CHECK: -N dx, iq; ATK: -N
```

Turn it off with the option **Combat: Add Shock when injured**, or for one character with `IMMUNE: shock` (for example High Pain Threshold). Automatic Shock stopped this way posts nothing in the chat.

### Low FP

Below 1/3 of their FP, a character's ST is halved, rounding up [B426]. This changes ST rolls only, not ST-based skills or damage. The ruleset adds a permanent effect:

```
Low FP; ST: half-up
```

The effect is removed when FP recovers to 1/3 or more. Half Move and Dodge is ticked at the same point.

### Who sees them

Shock and Low FP on a friendly combatant are shown to everyone. On a combatant that is not friendly (foe, neutral or no faction) they are added for the GM only: players do not see the effect in the CT, on the token or in the chat. The effect still applies to that combatant's rolls.

Set the option **Combat: Show non-friendly auto effects** to All to show them to everyone. The option is read when the effect is added, and the GM can change one effect afterwards with its visibility button in the CT.

---

## 10. Worked examples

| Situation | Effect |
|---|---|
| Combat Reflexes | `Combat Reflexes; DEF: +1; SKILL: +1 Fast-Draw` |
| Magery 2 (IQ-based spells) | `Magery 2; SPELL: +2 iq` (the bonus applies when the spell is rolled; the sheet shows the level without it) |
| Stealth bonus in a cloak | `Elven Cloak; SKILL: +2 Stealth` |
| Bless +1 to all success rolls | `Blessed; CHECK: +1` |
| Mental penalty except Will | `Drugged; IQ: -2; CHECK: -2 iq` (Will and Per untouched) |
| Shield, DB 2 | `Medium Shield; DEF: +2` |
| Aimed with an Acc 3 rifle | `Aim; ATK: +3 ranged` (remove it after the shot) |
| Bad footing | `Bad Footing; ATK: -2; DEF: -1` |
| Darkness, -3 vision | `Dim Light; ATK: -3; DEF: -3; PER: -3` |
| Wounded arm | `Hurt Arm; ATK: -2 melee; DEF: -2 parry, block` |
| Ranged attackers penalised by smoke | on the target: `Smoke; @ATK: -2 ranged` |
| Feint result | on the attacker, targeted at the victim: `Feint; @DEF: -3` (the victim must target the attacker when defending; remove after the attack) |
| Bonus only against orcs | `Orc Hunter; IFT: NAME(Orc); ATK: +1; DEF: +1` |
| Strength spell on damage | `Might; DMG: +1 melee` |
| Flaming weapon | `Flaming Sword; DMG: 1d burn` (adds 1d burn to every damage roll; add a filter such as `Broadsword` to limit it to one weapon) |
| Bonus with one weapon type | `Weapon Master (Sword); DMG: +1 Broadsword, Shortsword` |
| Takes extra damage from fire | on the target: `Oil-Soaked; @DMG: +2 burn` (adds 2 to the damage of every burning hit, before DR) |
| Extra injury past armor | on the attacker: `Envenomed; INJ: +1` (adds 1 to the injury of every hit that gets through DR) |
| Shrugs off part of each wound | on the target: `Hard to Kill; @INJ: -1` (takes 1 off the injury of every hit, down to 0) |
| Double damage for one blow | on the attacker: `Mighty Blow; DMG: x2` (the whole roll is doubled, before DR) |
| Takes half damage from fire | on the target: `Fire Ward; @DMG: /2 burn` (halved before DR, rounding down, to a minimum of 1) |
| Poisoned | `Poisoned; DMGO: 1 tox` with a duration in seconds |
| Fast healing | `Regeneration (Extreme); HEALO: 1` |
| Holding breath | `Holding Breath; FATO: 1` (adjust to the rate the GM uses) |
| Concentration counter | `Concentrating` with +STA, duration 0 |

---

## 11. What is not automated

Effects do not do these. Apply them by hand:

- **Changing a score itself**: halving Move or Dodge, setting Move to 0, changing Basic Speed, Basic Lift, HP or FP maximums, or SM. There is no `MOVE:` tag, and the halving words and multipliers work on rolls, damage and injury, not on scores. (The Half Move/Dodge checkbox on the sheet still handles reeling and very tired.)
- **Dice on success rolls**: `CHECK`, `SKILL`, `ATK` and similar only use the number. For extra dice of damage use `DMG` or `@DMG`, and for extra dice of injury use `INJ` or `@INJ`.
- **Attribute tags flowing to skills**: by design, see section 3.
- **Effects on characters not in the CT**.
- **Fright Checks, knockback, knockdown and stunning rolls** have no tag of their own. They are read only if they go through an attribute or skill roll (for example `WILL:` on a Will roll).

---

## 12. Quick reference

```
Name; TAG: +n filter, filter; TAG: -n !filter

Rolls:       ST DX IQ HT WILL PER  CHECK  SKILL SPELL POWER  ATK @ATK  DEF @DEF  REACT INIT  DMG
Damage:      @DMG  DR  VULN  DMGRED  IMMUNE   (on the target, read in the damage window)
Injury:      INJ (on the attacker)  @INJ (on the target)   (added after DR and the wound modifier)
Ongoing:     DMGO  FATO  HEALO   (start of the bearer's turn)
Dice:        1d = 1d6   4d+2 = 4d6+2   1d4+2   (DMG @DMG INJ @INJ DMGO FATO HEALO only)
Multiply:    x2.5  /5   (in place of the number: DMG @DMG INJ @INJ VULN DMGRED; adds first, then multiplies)
Rounding:    [up]  [down]  [nearest]   (same tags; down if not given)
Halving:     half-up  half-down  half   (in place of the number in a success, reaction or initiative tag)
Logic:       IF:  IFT:  ELSEIF:  ELSEIFT:  ELSE   (AND, OR, !)
Checks:      <condition>  CONDITION()  CUSTOM()  STATUS()  FACTION()  NAME()  RANGE()
Timing:      -STA  -END  ENDNEXT  +STA  +END  HR  DAY  PERM   (durations in seconds)
Special:     IMMUNE: <effect name>   SKIPTURN   Aim   automatic Shock   automatic Low FP
Options:     Combat: Add Shock when injured   Combat: Show non-friendly auto effects
```
