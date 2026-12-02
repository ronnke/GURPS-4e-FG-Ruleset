# GURPS 4e Ruleset: Writing Effects

This guide explains how to write effects for the GURPS 4e ruleset in Fantasy Grounds Unity. It covers what the ruleset supports today, as built in the current code (`scripts/manager_effect_GURPS4e.lua` and the action managers that read it). Anything not listed here is not automated: apply it by hand with the modifier box.

All modifiers are GURPS modifiers. A number on a success roll changes effective skill (the target number), not the 3d6 roll. A number on a damage roll adds to the damage.

---

## 1. Effect basics

An effect is a line of text placed on a combatant in the Combat Tracker (CT). Effects only work on actors that are in the CT.

An effect label is made of **parts separated by semicolons**:

```
Prone; ATK: -4 melee; DEF: -3; @ATK: -2 ranged
```

- **Untagged parts** (like `Prone`) are names. The first one is shown as the effect's name. Names are also what conditions, `IF:` checks and `IMMUNE:` match against.
- **Tagged parts** have the form `TAG: number words`. The tag is in capitals and ends with a colon.

### Tagged part syntax

```
TAG: <number or dice> <filter>, <filter>, ...
```

| Piece | Meaning | Example |
|---|---|---|
| Number | A modifier. Use `+` or `-`. | `DEF: +1` |
| Dice | Only for damage tags (`DMG`, `DMGO`, `FATO`). Write dice as `1d6`, `2d6+1`. | `DMG: 1d6+1` |
| Filters | Words after the number, **separated by commas**, that limit which rolls the part applies to. Case does not matter. | `SKILL: +2 Stealth, Climbing` |
| `!word` | Excludes rolls with that word. | `CHECK: -2 !attack` |
| `self` / `!self` | Only (or never) when the roll's target is the bearer. | `DEF: +1 !self` |

A part with **no filters** applies to every roll that reads that tag.

Filters are matched against words that describe the roll: its kind (skill, attack, dodge...), the skill or weapon name, the attribute it is based on, damage types, hit location, and so on. Section 3 lists what each roll provides.

Use commas between filters. `CHECK: -2 dx, iq` means "DX or IQ". `CHECK: -2 dx iq` is read as one phrase, "dx iq", and will not match anything.

A skill name with a specialization also matches its base name. `SKILL: +1 Guns` applies to `Guns (Pistol)` and `Guns (Rifle)`. `SKILL: +1 Guns (Pistol)` applies only to that one.

### Stacking

All matching parts add together. Two effects with `DEF: +1` give +2. The total shows on the roll in chat as `[EFFECTS +2]`.

The exceptions are `VULN` and `DMGRED`, where only the highest value counts (section 4).

---

## 2. Adding effects

- **Effects window** (sidebar): build an effect, set its duration and expiration, and drag it onto a CT entry or token. The condition buttons add ready-made GURPS conditions (section 8).
- **CT effect list**: right-click a combatant and add an effect, or type directly into an existing effect's label.
- **Targeted effects**: an effect that has targets (set by dragging it with targets selected, or with the target controls on the effect) only applies to rolls against those targets. Untargeted effects apply to every roll.
- **Source**: the effect's source is the combatant that applied it. Timing for "on the source's turn" uses it (section 6).

---

## 3. Roll modifier tags

These tags change success rolls, attacks, defenses and damage. They are read when the roll is made.

| Tag | Read by | Filter words the roll provides |
|---|---|---|
| `ST`, `DX`, `IQ`, `HT`, `WILL`, `PER` | Rolls against that attribute only | the attribute name |
| `CHECK` | Attribute, skill, spell, power, attack and defense rolls | everything the roll provides (see the rows below) |
| `SKILL` | Skill rolls, relative skill rolls, NPC ability rolls | `skill`, the skill name, its attribute (`dx`, `iq`, ...). NPC abilities also give `ability`. |
| `SPELL` | Spell rolls | `spell`, the spell name, its attribute |
| `POWER` | Power and "other" ability rolls | `power` or `other`, the name, its attribute |
| `ATK` | Melee and ranged attack rolls | `attack`, `melee` or `ranged`, the weapon name, the attack mode name |
| `@ATK` | Put on the **target**: attacks made against the bearer | same as `ATK` |
| `DEF` | Dodge, parry and block rolls | `defense`, `dodge`/`parry`/`block`, the weapon name, the mode name |
| `@DEF` | Put on the **attacker**: defenses made against the bearer (only when the defender has the attacker targeted) | same as `DEF` |
| `REACT` | Reaction rolls | `reaction` |
| `INIT` | Initiative rolls | `initiative` |
| `DMG` | Damage rolls by the bearer | `damage`, `melee` or `ranged`, weapon name, mode name, each damage type (`cut`, `cr`, `imp`, `burn`, ...) |

### Important GURPS behaviours

- **Attribute tags do not reach skills.** `DX: -2` changes DX rolls only, not DX-based skills or attacks. That follows GURPS: skills are their own effective values. To hit everything DX-based, combine tags in one effect:
  `Hurt Hand; DX: -2; CHECK: -2 dx; ATK: -2`
  Here `CHECK: -2 dx` reaches DX-based skills, spells and powers (they carry their attribute as a filter word), and `ATK: -2` covers attacks.
- **Will and Per are separate tags.** `IQ: -2` does not change Will or Per rolls. Add `WILL:` and `PER:` if the effect should.
- **`CHECK` with an attribute filter skips attacks and defenses**, because those rolls don't carry an attribute word. `CHECK: -2 dx` therefore does not change attacks or dodges. Add `ATK:` or `DEF:` explicitly.
- **`ST` does not change damage or lifting.** It only changes ST rolls. Use `DMG:` for damage.
- **`DMG` dice join the damage roll**, so they are multiplied and halved with it (for example by half damage at range). Fixed damage with no dice takes no `DMG` effects.
- Numbers on success rolls change effective skill. `SKILL: +2 Stealth` makes Stealth 12 into 14 for that roll.

---

## 4. Damage-taken tags (Combat Tracker damage window)

These tags are read on the **target** when damage is applied through the CT damage window. They never get used up by being read.

| Tag | Effect | Filters |
|---|---|---|
| `DR: n` | Adds n to DR | hit location and damage type |
| `VULN: n` | Multiplies injury by n. Only the highest `VULN` counts. | hit location and damage type |
| `DMGRED: n` | Divides injury by n, minimum 1. Only the highest counts. | hit location and damage type |
| `IMMUNE` | No injury from matching damage | damage type only (not hit location) |

**Hit locations** (as written in the damage window): `Eye`, `Skull`, `Face`, `Neck`, `Torso`, `Vitals`, `Groin`, `Arm`, `Leg`, `Hand`, `Foot`.

**Damage types** use the GURPS abbreviations from the damage roll, such as `cr`, `cut`, `imp`, `pi-`, `pi`, `pi+`, `pi++`, `burn`, `cor`, `tox`, `fat`, `aff`, `ex`, `frag`, `inc`, `rad`, `sur`, `con`, `dkb`, `nkb`, `dbt`, `nbt`, `exp`.

Examples:

```
Armor (spell); DR: 3
Helmet; DR: 4 skull, face
Fire Resistance; DR: 5 burn
Vulnerability (Fire x2); VULN: 2 burn
Damage Reduction /2; DMGRED: 2
Immunity to Poison; IMMUNE: tox
```

`IMMUNE:` with no words makes the bearer take no injury at all.

### IMMUNE also blocks effects by name

`IMMUNE: <name>` stops an effect from being added when one of that effect's untagged names matches. The chat says the target is immune.

```
IMMUNE: stunned      blocks "Stunned" and "Stunned; DEF: -4"
IMMUNE: shock        blocks Shock (including automatic Shock, section 7)
```

Only named immunities block effects. A bare `IMMUNE` does not.

---

## 5. Ongoing tags (start of the bearer's turn)

These fire at the **start of the bearer's turn** in combat. The GM's client applies them.

| Tag | Effect | Example |
|---|---|---|
| `DMGO` | Rolls damage onto the bearer. It lands in the CT damage list like a hit, so DR and the damage window still apply. | `On Fire; DMGO: 1d6-1 burn` |
| `FATO` | Fatigue loss the same way | `Exertion; FATO: 1` |
| `HEALO` | Heals HP, or FP with the word `FP` | `HEALO: 1` or `HEALO: 1 FP` |

`HEALO` does nothing if the bearer has no injury (or no fatigue, for FP). Write dice in the `1d6` form.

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
- Remove an effect by hand when the GM decides it ends; nothing expires a PERM or HR/DAY effect automatically.

---

## 7. Conditionals: IF, IFT, ELSE

A conditional part controls **every part after it** in the same effect. Put the conditional first.

```
IF: <check>; TAG: ...          checks the bearer
IFT: <check>; TAG: ...         checks the other party of the roll (the target)
```

`ELSEIF:`, `ELSEIFT:` and `ELSE` continue a chain. Combine checks with `AND` and `OR`, and negate one with `!`.

| Check | True when | Example |
|---|---|---|
| Condition name | The actor has that condition or effect name | `IF: Prone` |
| `CONDITION(name)` | Same, written out | `IFT: CONDITION(Stunned)` |
| `CUSTOM(text)` | The actor has an effect with that name | `IF: CUSTOM(Berserk)` |
| `STATUS(name)` | The actor's GURPS health status is that one: `Healthy`, `Good`, `Fair`, `Serious`, `Critical`, `Dead`, `Destroyed`, or `Wounded` (any injury) | `IF: Serious` |
| `FACTION(x)` | Faction is `friend`, `neutral` or `foe`; or `ally`, `enemy`, `self`, `notself` relative to the other party | `IFT: FACTION(foe)` |
| `NAME(text)` | The actor's CT name contains the text | `IFT: NAME(Orc)` |
| `RANGE(n)` | Distance to the other party is n or less (use `<`, `>`, `=`, `>=` for other comparisons) | `IFT: RANGE(2)` |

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

The Effects window has a button for each GURPS condition. Most add just the name (useful for token icons and `IF:` checks). These ones add modifiers and timing too:

| Button | Adds | Timing |
|---|---|---|
| All Out Attack | name | 1 second, -STA |
| All Out Defense | `DEF: +2` | 1 second, -STA |
| Committed | name | 1 second, -STA |
| Stunned | `DEF: -4` | +END (count up; remove when they recover) |
| Shock | name | ENDNEXT |
| On Fire, Spell, Surprised | name | +END |
| Crouched | `ATK: -2 melee; @ATK: -2 ranged` | PERM |
| Kneeling, Seated | `ATK: -2 melee; DEF: -2; @ATK: -2 ranged` | PERM |
| Prone, Supine | `ATK: -4 melee; DEF: -3; @ATK: -2 ranged` | PERM |

Other conditions available: Blinded, Bound, Cover (and Very Light to Full), Crippled, Disarmed, Drunk, Flying, Grappled, Mounted, Pinned, Reloading, Sickened, Surrendered, Unconscious, Unready. These add no modifiers: add tags yourself if you want them automated, for example `Grappled; DX: -4; CHECK: -4 dx; ATK: -4`. An effect named `Aim` also shows an aim icon on the token.

### Automatic Shock

When a combatant in the CT takes injury, the ruleset adds a Shock effect: -1 per HP of injury (per HP/10 for 20+ HP), to a maximum of -4, until the end of the victim's next turn. A new hit adds to the existing penalty, still capped at -4. It is written as:

```
Shock; CHECK: -N dx, iq; ATK: -N
```

Turn it off with the option **Combat: Add Shock when injured**, or for one character with `IMMUNE: shock` (for example High Pain Threshold). Automatic Shock stopped this way posts nothing in the chat.

### SKIPTURN

An effect named `SKIPTURN` makes the CT skip that combatant's turn while it is active.

---

## 9. Worked examples

| Situation | Effect |
|---|---|
| Combat Reflexes | `Combat Reflexes; DEF: +1; SKILL: +1 Fast-Draw` |
| Magery 2 (IQ-based spells) | `Magery 2; SPELL: +2 iq` (the bonus applies when the spell is rolled; the sheet shows the level without it) |
| Shield, DB 2 | `Medium Shield; DEF: +2` |
| Aimed with an Acc 3 rifle | `Aim; ATK: +3 ranged` (remove it after the shot) |
| Bad footing | `Bad Footing; ATK: -2; DEF: -1` |
| Darkness, -3 vision | `Dim Light; ATK: -3; DEF: -3; PER: -3` |
| Bless +1 to all success rolls | `Blessed; CHECK: +1` |
| Strength spell on damage | `Might; DMG: +1 melee` |
| Flaming weapon | `Flaming Sword; DMG: 1d6 burn` (adds 1d burn to every damage roll; use a filter like `Broadsword` to limit it to one weapon) |
| Bonus vs one weapon type | `Weapon Master (Sword); DMG: +1 Broadsword, Shortsword` |
| Ranged attackers penalised by smoke | on the target: `Smoke; @ATK: -2 ranged` |
| Feint result | on the attacker, targeted at the victim: `Feint; @DEF: -3` (the victim must target the attacker when defending; remove after the attack) |
| Poisoned | `Poisoned; DMGO: 1 tox` with a duration in seconds |
| Fast healing | `Regeneration (Extreme); HEALO: 1` |
| Holding breath | `Holding Breath; FATO: 1` (adjust to the rate the GM uses) |
| Wounded arm | `Hurt Arm; ATK: -2 melee; DEF: -2 parry, block` |
| Skill bonus only vs orcs | `Orc Hunter; IFT: NAME(Orc); ATK: +1; DEF: +1` |
| Stealth bonus in a cloak | `Elven Cloak; SKILL: +2 Stealth` |
| Mental penalty except Will | `Drugged; IQ: -2; CHECK: -2 iq` (Will and Per untouched) |
| Concentration counter | `Concentrating` with +STA, duration 0 |

---

## 10. What is not supported yet

These are **not** automated by effects. Apply them by hand:

- **Changing a score itself**: halving Move or Dodge, setting Move to 0, changing Basic Speed, Basic Lift, HP or FP maximums, or SM. There is no `MOVE:` tag and no multiply/halve operator. (The Half Move/Dodge checkbox on the sheet still handles reeling and very tired.) A design for operators like `half-up` exists as a spec but is on hold and not built.
- **Dice on success rolls**: `CHECK`, `SKILL`, `ATK` and similar only use the number. Dice in those tags are ignored.
- **Attribute tags flowing to skills**: by design, see section 3.
- **Effects on characters not in the CT**.
- **Fright Checks, knockback, knockdown and stunning rolls** have no tag of their own. They are read only if they go through an attribute or skill roll (for example `WILL:` on a Will roll).

---

## 11. Quick reference

```
Name; TAG: +n filter, filter; TAG: -n !filter

Rolls:       ST DX IQ HT WILL PER  CHECK  SKILL SPELL POWER  ATK @ATK  DEF @DEF  REACT INIT  DMG
Taken:       DR  VULN  DMGRED  IMMUNE
Ongoing:     DMGO  FATO  HEALO
Logic:       IF:  IFT:  ELSEIF:  ELSEIFT:  ELSE   (AND, OR, !)
Checks:      <condition>  CONDITION()  CUSTOM()  STATUS()  FACTION()  NAME()  RANGE()
Timing:      -STA  -END  ENDNEXT  +STA  +END  HR  DAY  PERM   (durations in seconds)
Special:     IMMUNE: <effect name>   SKIPTURN   automatic Shock
```
