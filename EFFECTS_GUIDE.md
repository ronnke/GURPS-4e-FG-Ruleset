# GURPS 4e Ruleset: Effects Guide

How to write effects for the GURPS 4e ruleset (v3.20.0) in Fantasy Grounds Unity. Anything not listed here is not automated: apply it by hand with the modifier box.

All modifiers are GURPS modifiers. A number on a success roll changes effective skill (the target number), not the 3d6 roll. A number on a damage tag adds to the damage. A number on an injury tag adds to the injury, after DR and the wound modifier.

Terms used in this guide:

- **Bearer**: the combatant that has the effect.
- **Attacker** and **target**: the two sides of an attack, a defense or a hit.
- **Hit**: damage that has landed on a combatant in the Combat Tracker (CT) and waits in its damage list.
- **Damage window**: that list in the CT, where the injury of each hit is worked out and applied.

---

## 1. Writing an effect

An effect is a line of text on a combatant in the CT, made of **parts separated by semicolons**. Effects only work on combatants in the CT.

```
Prone; ATK: -4 melee; DEF: -3; @ATK: -2 ranged
```

- **Untagged parts** (`Prone`) are names. The first one is the effect's name. Conditions, `IF:` checks and `IMMUNE:` match against names.
- **Tagged parts** have the form `TAG: amount filter, filter`. The tag is in capitals and ends with a colon.

| Piece | Meaning | Example |
|---|---|---|
| Number | Adds or subtracts. Decimals such as `+2.4` work. | `DEF: +1` |
| Dice | In place of the number, for the tags that take dice. | `DMG: 1d+1` |
| `x` or `/` | Multiplies or divides instead of adding. `*` also multiplies. | `DEF: /2 [up] dodge` |
| `=` | Sets the value instead of adding to it. | `ST: =DX+2` |
| `[up]` `[down]` `[nearest]` | How a fraction is rounded. Down when none is given. | `DMG: x2.5 [up]` |
| Filters | Words after the amount, **separated by commas**, that limit what the part applies to. Case does not matter. | `SKILL: +2 Stealth, Climbing` |
| `!word` | Leaves out rolls with that word. | `CHECK: -2 !attack` |
| `self` or `!self` | Only, or never, when the roll's target is the bearer. | `DEF: +1 !self` |
| `@TAG` | Works on the **other** side. `@ATK`, `@DMG` and `@INJ` go on the target, and `@DEF` goes on the attacker. | `@ATK: -2 ranged` |

### Filters

A part with no filters applies to every roll that reads its tag. Filters are matched against the words that describe the roll: its kind, the skill or weapon name, the attribute it is based on, the damage types, the hit location. Sections 3 and 5 list the words each tag can use.

- **Use commas between filters.** `CHECK: -2 dx, iq` means DX or IQ. `CHECK: -2 dx iq` is read as one phrase and matches nothing.
- **A specialized skill also matches its base name.** `SKILL: +1 Guns` applies to `Guns (Pistol)` and `Guns (Rifle)`. `SKILL: +1 Guns (Pistol)` applies only to that one.

### Dice

Seven tags take dice: `DMG`, `@DMG`, `INJ`, `@INJ`, `DMGO`, `FATO` and `HEALO`. Every other tag ignores dice.

Dice are written in GURPS notation: `1d` is 1d6 and `4d+2` is 4d6+2. Other dice are written out, such as `1d4+2`, and mixes such as `2d+1d4+3` work.

Effect dice are thrown on the table, and the chat writes them as `p6` in place of `d6`:

- **`DMG`** dice join the bearer's damage roll. `2d+1` with `DMG: 2d` is thrown as `2d6+2p6+1`.
- **`@DMG`** dice join a damage roll made at the bearer (section 5 has the exceptions).
- **`DMGO` and `FATO`** are thrown as a damage roll at the start of the bearer's turn.
- **`HEALO`, `INJ` and `@INJ`** are thrown as a roll of their own, shown in chat as `[EFFECT]` with the tag, such as `[EFFECT] INJ: 1d imp`.

Whoever rolls the damage throws the `DMG` dice. The GM's client throws the others, and they are secret when the effect is GM only or its bearer is hidden in the CT.

### Multiplying, setting and rounding

| Written | Meaning | Tags that take it |
|---|---|---|
| `x2.5` or `*2.5` | Multiplies by 2.5. | Every tag except `DR`, `IMMUNE`, `DMGO`, `FATO` and `HEALO` |
| `/5` | Divides by 5. | The same |
| `=10`, `=DX+2` | Sets the value to a number or a sum (section 3). | The roll tags except `DMG`, and `MOVE` |

| Marker | Rounds | Example | Result |
|---|---|---|---|
| `[down]` | down (the default) | `DMG: /2.5` | 7 becomes 2 |
| `[up]` | up | `ST: /2 [up]` | 11 becomes 6 |
| `[nearest]` | to the nearest whole number, and .5 goes up | `DMG: +2.5 [nearest]` | adds 3 |

- **A part does one thing**: it adds, multiplies or sets. To do two, write two parts: `Rage; DMG: +2; DMG: x2`.
- **The order differs.** A roll's value and Move are set, then multiplied, then added to. Damage and injury are added to, then multiplied.
- **Stacking.** Matching numbers add together. Multipliers multiply together, so two `DEF: /2` quarter the score. Of several set values the lowest counts. For `VULN` and `DMGRED` only the highest counts. If parts round differently, `[up]` wins, then `[nearest]`, then `[down]`.
- **`DR`, `IMMUNE`, `DMGO`, `FATO` and `HEALO` take none of this.** `DR: x2` does nothing, and a rounding marker in one of them is read as a filter, so the part stops matching.
- **The `half-up`, `half-down` and `half` keywords of earlier builds are gone.** Write `/2 [up]`, `/2 [down]` or `/2 [nearest]`.

---

## 2. Adding effects

- **Effects window** (sidebar): build an effect, set its duration and expiration, and drag it onto a CT entry or token. The condition buttons add ready-made GURPS conditions (section 9).
- **CT effect list**: right-click a combatant to add an effect, or type into an existing one.
- **Targeted effects**: an effect with targets applies only to rolls against those targets. Set them by dragging the effect with targets selected, or with the target controls on the effect.
- **Source**: the combatant that applied the effect. Duration timing uses it (section 7).

---

## 3. Roll tags

These tags are read when the roll is made.

| Tag | Read by | Filter words |
|---|---|---|
| `ST` `DX` `IQ` `HT` `WILL` `PER` | Rolls against that attribute only | the attribute name |
| `CHECK` | Attribute, skill, spell, power, attack and defense rolls | everything the roll provides (the rows below) |
| `SKILL` | Skill rolls, relative skill rolls and NPC ability rolls | `skill`, the skill name, its attribute (`dx`, `iq`, ...). NPC abilities also give `ability`. |
| `SPELL` | Spell rolls | `spell`, the spell name, its attribute |
| `POWER` | Power and "other" ability rolls | `power` or `other`, the name, its attribute |
| `ATK` | Melee and ranged attack rolls | `attack`, `melee` or `ranged`, the weapon name, the mode name |
| `@ATK` | On the **target**: attacks against the bearer | same as `ATK` |
| `DEF` | Dodge, parry and block rolls | `defense`, `dodge`, `parry` or `block`, the weapon name, the mode name |
| `@DEF` | On the **attacker**: defenses against the bearer, when the defender has the attacker targeted | same as `DEF` |
| `REACT` | Reaction rolls | `reaction` |
| `INIT` | Initiative rolls, from the sheet and the CT menu | `initiative` |
| `DMG` | Damage rolls by the bearer | `damage`, `melee` or `ranged`, the weapon name, the mode name, each damage type (`cut`, `cr`, `imp`, `burn`, ...) |

- **Attribute tags do not reach skills.** `DX: -2` changes DX rolls only, as GURPS skills are their own values. To reach everything DX-based, combine tags: `Hurt Hand; DX: -2; CHECK: -2 dx; ATK: -2`. Here `CHECK: -2 dx` reaches DX-based skills, spells and powers, and `ATK: -2` covers attacks.
- **Will and Per are separate.** `IQ: -2` does not change Will or Per rolls. Add `WILL:` and `PER:` if it should.
- **`CHECK` with an attribute filter skips attacks and defenses**, which carry no attribute word. Add `ATK:` or `DEF:`.
- **`ST` changes ST rolls only**, not damage, Basic Lift or the sheet. Use `DMG:` for damage.
- **`DMG` joins the damage roll.** Its numbers and dice become part of the roll, so DR is taken off them and the wound modifier multiplies them. Fixed damage with no dice takes no `DMG` effects.
- **Damage in parts gets `DMG` on each part.** A weapon doing `1d imp, 2d cut` rolls each part, and `DMG` is added to every part it matches. `DMG: +1 cut` changes only the cut roll.
- **`DMG` can multiply.** `DMG: x2` doubles the whole roll after everything is added (section 5).

### Setting and multiplying a roll

Every tag above except `DMG` works on the value the roll is made against, in this order:

1. **Set.** `ST: =DX+2` makes the roll against DX+2 in place of ST.
2. **Multiply.** The matching multipliers are applied and the result is rounded.
3. **Add.** The matching numbers and the modifier box are added.

Only the roll changes. The sheet, thrust, swing and Basic Lift keep their numbers. The roll's note names each tag that set or multiplied the value, and the next line shows the working:

```
[DODGE] [EFFECTS DEF/2 up, +3]
Dodge (9/2+3)=(8)

[ATTRIBUTE] [EFFECTS ST=DX+2]
ST (DX+2)=(15)
```

A roll with only numbers added is noted as `[EFFECTS -2]`, with the working `ST (12-2)=(10)`.

**Defenses in the combat tracker.** While effects change a combatant's Dodge, Parry or Block, that box in the GM's combat tracker shows the result, in red when it is lower and green when it is higher. Hover over it for the defense as written. Rolling from the box gives the same roll as before, with the working shown. Every `DEF` or `CHECK` effect that the roll gets is counted, except those that depend on the attacker (`@DEF`, `IFT:` and targeted effects), which only show on the roll. An effect that names a weapon or mode applies to that weapon's own parry, not to these boxes. A defense of 0 stays blank. To edit an NPC's or vehicle's defense while the box shows the changed number, open its sheet from the tracker.

**Defenses on the character sheet.** A character in the combat tracker shows the same numbers in the Defenses boxes of the Combat tab, for the GM and the player, while the sheet is locked. Unlock the sheet to see and edit the scores as written. A character who is not in the tracker has no effects, so the sheet shows the scores as written.

- **`REACT`** sets or multiplies the reaction dice. Other modifiers are added after: with `REACT: /2` and `REACT: +2`, dice of 11 show `Reaction (11/2+2)=(7)`.
- **`INIT`** sets or multiplies the initiative die, before the d4x and d6x options scale it. Other `INIT` modifiers, the modifier box and Basic Speed are added after.

### Set values

The sum after `=` can use:

- **Numbers**, `+`, `-`, `*`, `/` and brackets. An `x` before a number also multiplies.
- **Scores**: `ST`, `DX`, `IQ`, `HT`, `Will`, `Per`, `HP`, `FP`, `Basic Speed` and `Basic Move`, as the sheet shows them before any effect.
- **The names of the character's skills, spells, powers and other abilities**, or an NPC's abilities. Write the whole name. Case does not matter.

```
ST: =DX+2                       ST rolls are made against DX+2
DX: =Wrestling+2                DX rolls are made against Wrestling+2
SKILL: =DX-4 Stealth, Climbing  Stealth and Climbing are rolled at DX-4
DEF: =0                         no active defense
DEF: =Broadsword/2+3 parry      parry worked out from the Broadsword level
ST: =(ST+HT)/2 [up]             the average, rounded up
```

- **Names are matched whole, the longest first**, so `Guns (Pistol)` and `Fast-Draw (Knife)` are read as names and not as sums. A name can also go in double quotes: `="Fast-Talk"+1`.
- **Filters follow the sum**, which ends at the first word that does not continue it.
- **A sum that can't be worked out does nothing.** That happens when the character lacks a skill it names, a bracket is missing, or it divides by 0.
- **The scores are those of the character making the roll.** For `@ATK` and `@DEF` that is the character facing the bearer.

---

## 4. MOVE: current Move

`MOVE` changes the current Move on the character sheet and the CT. Basic Move and the Move of each encumbrance level stay as they are.

```
Slowed; MOVE: -1
Hobbled; MOVE: /2 [up]
Bound; MOVE: =0
Dazed; MOVE: =((HT+DX)/4)/2
```

- **It starts from the Move of the encumbrance level**, which is set, multiplied and added to, in that order. Move never goes below 0.
- **Current Move follows the effects** as they are added, changed, switched off, removed or expire.
- **A sum is not worked out again when a score in it changes.** It updates the next time an effect on the combatant changes or the sheet works out Move.
- **A vehicle's Move** is acceleration and top speed, such as `2/15*`. Each number changes, so `MOVE: /2 [up]` shows `1/8*`. A number with decimals, such as `0.1`, is not rounded. The Move as written returns when the effects are gone.
- **Dodge is not changed by `MOVE`.** Use `DEF: /2 [up] dodge` to halve the dodge roll.

---

## 5. Damage and injury tags

These tags are read in the damage window, each time it works out the injury of a hit. Changing the hit's damage, DR or hit location works it out again, and never uses an effect up.

| Tag | Put on | What it does | Takes |
|---|---|---|---|
| `@DMG` | the target | Changes the damage of each hit on the bearer, before DR. | number, dice, multiplier |
| `DR` | the target | Adds to the bearer's DR. | number |
| `VULN` | the target | Multiplies the injury. `VULN: 2` and `VULN: x2` are the same. | number, multiplier |
| `DMGRED` | the target | Divides the injury. `DMGRED: 2` and `DMGRED: /2` are the same. | number, multiplier |
| `IMMUNE` | the target | No injury from matching damage. With no filters, no injury at all. | filters only |
| `INJ` | the attacker | Changes the injury of each hit the bearer makes. | number, dice, multiplier |
| `@INJ` | the target | Changes the injury of each hit on the bearer. | number, dice, multiplier |

**Filters.** `IMMUNE` filters on the damage type only. The other tags can filter on:

- **The hit location** as the damage window writes it: `Eye`, `Skull`, `Face`, `Neck`, `Torso`, `Vitals`, `Groin`, `Arm`, `Leg`, `Hand`, `Foot`.
- **The damage type**: `cr`, `cut`, `imp`, `pi-`, `pi`, `pi+`, `pi++`, `burn`, `cor`, `tox`, `fat` and the other abbreviations of the damage roll.
- **What made the hit**: `melee` or `ranged`, the weapon name and the mode name.

Damage not rolled from a weapon, such as a number dropped on the CT, matches no weapon, mode, `melee` or `ranged` filter. Ongoing damage (section 6) uses the name of its effect as its weapon name.

### How injury is worked out

The attacker's `DMG` comes first, on the damage roll. `DMG: x2` multiplies the whole roll: the dice, the weapon's adds, `DMG` adds and the modifier box. A roll from the half damage button is halved first, rounding down. The chat shows the sum, such as `(2d6+3)*2.5`.

The damage window then takes these steps:

1. **`@DMG`** adds to the damage of the hit, then multiplies it.
2. **DR.** The target's DR at the hit location, plus `DR` effects, plus 2 for the skull.
3. **Armor divisor.** The DR is divided by the attack's armor divisor, after Hardened reduces the divisor. A divisor below 1 raises the DR, and treats DR 0 as DR 1 [B378].
4. **Penetration.** Damage minus DR.
5. **Wound modifier.** What got through is multiplied for the damage type, hit location and Injury Tolerance, and rounded down. Any damage that got through does at least 1 injury.
6. **`IMMUNE`, `VULN`, `DMGRED`.** `IMMUNE` makes the injury 0. Otherwise the highest `VULN` multiplies it and the highest `DMGRED` divides it.
7. **`INJ` and `@INJ`** add to the injury, then multiply it. The two count as one tag here.
8. **Limb limit.** Injury to an arm or leg stops at just over HP/2, and to a hand or foot at just over HP/3.

The window's notes list each effect that applied, such as `Damage +2 (effect)`, `Damage x2 (effect)`, `DR +3 (effect)` or `Injury +1 (effect)`.

Example: a 2d+1 cut attack rolls 8 against DR 3. The attacker has `DMG: +2`, `DMG: x2` and `INJ: +1`. The target has `@DMG: +3`, `@DMG: /2` and `VULN: x2`.

| Step | Sum | Result |
|---|---|---|
| `DMG` on the roll | (8 + 2) x 2 | 20 damage |
| `@DMG` | (20 + 3) / 2, rounded down | 11 damage |
| DR 3 | 11 - 3 | 8 gets through |
| Cutting | 8 x 1.5 | 12 injury |
| `VULN: x2` | 12 x 2 | 24 injury |
| `INJ: +1` | 24 + 1 | 25 injury |

### Rules for DMG, @DMG, INJ and @INJ

- **`DMG` needs the attacker to roll the damage. `@DMG` works however the damage arrives.** What `@DMG` adds is part of the hit: DR is taken off it, the wound modifier multiplies it and it counts for knockback.
- **`INJ` and `@INJ` only change a hit that does injury.** They do nothing if nothing gets through DR or the target is immune. Nothing else multiplies what they add.
- **Each tag adds first, then multiplies.** All its matching numbers and dice are added and rounded, then its multipliers are multiplied together and applied. `DMG: x2` and `DMG: /2` cancel out.
- **Negative numbers reduce**, down to 0 damage or 0 injury.
- **Dividing leaves at least 1.** A hit that did damage still does 1 after `DMG` or `@DMG` divides it (crushing can go to 0). A hit that did injury still does 1 after `INJ`, `@INJ` or `DMGRED` divides it.
- **They can't be set with `=`.**
- **A targeted effect counts only against its targets.** A targeted `INJ` applies to hits on those targets, and a targeted `@DMG` or `@INJ` to hits from them.
- **`INJ` needs an attacker**, so it does not apply to ongoing damage. `@DMG` and `@INJ` do.

### Effect dice on a hit

- **`@DMG` dice are thrown with the damage roll** when it is made at the target, dropped on it or rolled with it targeted. The roll is noted `[EFFECTS 2d6]`.
- **The damage window throws them instead** when the damage arrives another way (typed in, or dragged from chat), when the roll is halved or multiplied, when the part filters on a hit location, and when it takes damage off (`@DMG: -1d`).
- **`INJ` and `@INJ` dice are thrown once for each hit**, the first time the damage window counts them. The chat shows the roll with `Hit on Orc` under it. The hit keeps that roll if its hit location, DR or damage changes.
- **The hit waits for its dice.** Until they land its note reads `Rolling effect dice` and its Apply button is hidden.

### Examples

```
Armor (spell); DR: 3
Helmet; DR: 4 skull, face
Missile Shield; DR: 5 ranged
Vulnerability (Fire x2); VULN: 2 burn
Damage Reduction /2; DMGRED: 2
Immunity to Poison; IMMUNE: tox
Oil-Soaked; @DMG: +2 burn
Stone Skin; @DMG: /2 cut, imp
Glass Jaw; @DMG: x1.5 [nearest] Face, Skull
Venom; INJ: 1d imp
Poisoned Dagger; INJ: +2 Dagger
Tough Hide; @INJ: -1
Giant Strength; DMG: x2 melee
```

### IMMUNE also blocks effects by name

`IMMUNE: <name>` stops an effect from being added when one of its untagged names matches. The chat says the target is immune. An `IMMUNE` with no words blocks no effects.

```
IMMUNE: stunned      blocks "Stunned" and "Stunned; DEF: -4"
IMMUNE: shock        blocks Shock, including automatic Shock (section 10)
```

---

## 6. Ongoing tags

These fire at the **start of the bearer's turn** in combat. The GM's client applies them.

| Tag | Effect | Example |
|---|---|---|
| `DMGO` | Rolls damage onto the bearer. It lands in the damage window as a hit, so DR and the tags of section 5 apply. | `On Fire; DMGO: 1d-1 burn` |
| `FATO` | Fatigue loss, the same way. | `Exertion; FATO: 1` |
| `HEALO` | Heals HP, or FP with the word `FP`. | `HEALO: 1` or `HEALO: 1d FP` |

All three take a number or dice. `HEALO` does nothing, and throws no dice, if the bearer has no injury (or no fatigue, for FP).

---

## 7. Duration and expiration

GURPS combat time is one second per turn, so durations are counted in **seconds**. Minutes are converted when the effect is added (1 minute = 60). Hours and days never tick in combat.

The expiration button on the effect sets how the duration behaves:

| Button | Behaviour |
|---|---|
| -STA (default) | Counts down at the **start** of the turn. Expires at 0. |
| -END | Counts down at the **end** of the turn. Expires at 0. |
| ENDNEXT | Lasts until the end of the bearer's **next** turn. Effects window only. Shock uses it. |
| +STA | Counts **up** at the start of each turn and never expires. Use it to track how long something has lasted, such as seconds of Concentrate. |
| +END | Counts up at the end of each turn and never expires. |
| HR, DAY | Duration in hours or days. Shown, never counted down in combat. CT only. |
| PERM | Never expires and has no duration. |

- A count-down effect added with a duration of 0 becomes PERM.
- Counting uses the **source's** turn when the source is in the CT, and otherwise the bearer's turn. A global effect with no source counts once per round.
- Effects from the condition buttons count on the **bearer's** turn, whoever was active when they were added (the effect shows `[INITTARGET]`). All Out Defense therefore lasts until the bearer's next turn. Add `[INITTARGET]` to any other effect to time it the same way.
- A combatant can have only one count-up effect of a given name.
- Nothing expires a PERM, HR or DAY effect. Remove it by hand.

---

## 8. Conditionals

A conditional part controls **every part after it** in the same effect.

```
IF: <check>; TAG: ...          checks the bearer
IFT: <check>; TAG: ...         checks the other side of the roll
```

`ELSEIF:`, `ELSEIFT:` and `ELSE` continue a chain. Combine checks with `AND` and `OR`, and negate one with `!`. A roll with no target never passes an `IFT:` check.

| Check | True when | Example |
|---|---|---|
| Condition name | The combatant has that condition or effect name | `IF: Prone` |
| `CONDITION(name)` | The same, written out | `IFT: CONDITION(Stunned)` |
| `CUSTOM(text)` | The combatant has an effect with that name | `IF: CUSTOM(Berserk)` |
| `STATUS(name)` | The combatant's health status is `Healthy`, `Good`, `Fair`, `Serious`, `Critical`, `Dead` or `Destroyed`, or `Wounded` for any injury. The name alone also works. | `IF: Serious` |
| `FACTION(x)` | Faction is `friend`, `neutral` or `foe`, or `ally`, `enemy`, `self` or `notself` relative to the other side | `IFT: FACTION(foe)` |
| `NAME(text)` | The combatant's CT name contains the text | `IFT: NAME(Orc)` |
| `RANGE(n)` | The other side is n or less away. `<`, `>`, `=` and `>=` give other comparisons. | `IFT: RANGE(2)` |

```
Hates Orcs; IFT: NAME(Orc); ATK: +1
Last Stand; IF: Serious; CHECK: +1
Point-Blank; IFT: RANGE(1); ATK: +1 ranged
```

---

## 9. Built-in conditions

The Effects window has a button for each GURPS condition. Most add just the name, for token icons and `IF:` checks. These add modifiers or timing too:

| Button | Adds | Timing |
|---|---|---|
| All Out Attack, Committed | name | 1 second, -STA |
| All Out Defense (Dodge), (Parry), (Block) | `All Out Defense` with `DEF: +2 dodge`, `parry` or `block` | 1 second, -STA |
| Stunned | `DEF: -4` | +END (remove on recovery) |
| Shock | name | ENDNEXT |
| On Fire, Spell, Surprised | name | +END |
| Crouched | `ATK: -2 melee; @ATK: -2 ranged` | PERM |
| Kneeling, Seated | `ATK: -2 melee; DEF: -2; @ATK: -2 ranged` | PERM |
| Prone, Supine | `ATK: -4 melee; DEF: -3; @ATK: -2 ranged` | PERM |

The other conditions add no modifiers: Blinded, Bound, Cover (and Very Light to Full), Crippled, Disarmed, Drunk, Flying, Grappled, Mounted, Pinned, Reloading, Sickened, Surrendered, Unconscious, Unready. Add tags yourself to automate one, such as `Grappled; DX: -4; CHECK: -4 dx; ATK: -4`.

Two names do something on their own. An effect named `SKIPTURN` makes the CT skip that combatant's turn, and one named `Aim` shows an aim icon on the token.

---

## 10. Automatic effects

The ruleset adds three effects by itself, to combatants in the CT.

| Effect | When | Written as | Lasts |
|---|---|---|---|
| Shock | The combatant takes injury | `Shock; CHECK: -N dx, iq; ATK: -N` | Until the end of its next turn |
| Low FP | Below 1/3 FP [B426] | `Low FP; ST: /2 [up]` | Until FP is back to 1/3 or more |
| Half Move and Dodge | Below 1/3 HP [B419] or FP [B426] | `Half Move and Dodge; MOVE: /2 [up]; DEF: /2 [up] dodge` | Until HP and FP are both back to 1/3 or more |

**Shock.** N is 1 per HP of injury (per HP/10 at 20 HP or more), to a maximum of 4. A new hit adds to the penalty, still to a maximum of 4. Turn it off with the option **Combat: Add Shock when injured**, or for one character with `IMMUNE: shock` (High Pain Threshold).

**Low FP.** ST rolls are made against half ST, rounded up. ST-based skills and damage do not change.

**Half Move and Dodge.**

- Current Move on the sheet and the CT shows the halved Move.
- Dodge rolls are made against half Dodge. The Dodge score does not change, and the roll shows the halving, as in `(9/2)=(5)`. A retreat or other bonus is added after. The GM's combat tracker and the locked character sheet show the halved Dodge.
- One effect covers both causes, so low HP and low FP together still halve only once.
- It replaces the Half Move/Dodge checkbox of earlier versions. A campaign saved with the box ticked gets the effect on load, if the combatant is still below 1/3.

**Vehicles** get Half Move and Dodge below 1/3 HP only. A vehicle has no FP, so it never gets Low FP, and it gets no Shock.

**Edits don't last.** If Low FP or Half Move and Dodge is edited or removed while the combatant is still below 1/3, it is put back the next time HP or FP changes. To halve Move or Dodge for another reason, use an effect with another name, such as `Hobbled; MOVE: /2 [up]`. Two halvings both count, so Move would be quartered.

**Who sees them.** On a friendly combatant these effects are shown to everyone. On any other combatant they are GM only: players don't see them in the CT, on the token or in chat, and they still apply to its rolls. Set the option **Combat: Show non-friendly auto effects** to All to show them to everyone. The option is read when the effect is added, and the GM can change one effect with its visibility button.

---

## 11. Worked examples

| Situation | Effect |
|---|---|
| Combat Reflexes | `Combat Reflexes; DEF: +1; SKILL: +1 Fast-Draw` |
| Magery 2 | `Magery 2; SPELL: +2 iq` (applies when the spell is rolled; the sheet shows the level without it) |
| Stealth bonus in a cloak | `Elven Cloak; SKILL: +2 Stealth` |
| +1 to all success rolls | `Blessed; CHECK: +1` |
| Mental penalty except Will | `Drugged; IQ: -2; CHECK: -2 iq` |
| Shield, DB 2 | `Medium Shield; DEF: +2` |
| Aimed with an Acc 3 rifle | `Aim; ATK: +3 ranged` (remove after the shot) |
| Darkness, -3 vision | `Dim Light; ATK: -3; DEF: -3; PER: -3` |
| Wounded arm | `Hurt Arm; ATK: -2 melee; DEF: -2 parry, block` |
| Smoke around the target | on the target: `Smoke; @ATK: -2 ranged` |
| Feint result | on the attacker, targeted at the victim: `Feint; @DEF: -3` (the victim must target the attacker when defending) |
| Bonus only against orcs | `Orc Hunter; IFT: NAME(Orc); ATK: +1; DEF: +1` |
| Flaming weapon | `Flaming Sword; DMG: 1d Broadsword` (adds 1d to Broadsword damage, of the roll's damage type) |
| Bonus with some weapons | `Weapon Master; DMG: +1 Broadsword, Shortsword` |
| Grappling with a skill | `Grapple; DX: =Wrestling+2` |
| Cannot defend | `Surprised; DEF: =0` |
| Cannot move | `Bound; MOVE: =0` |
| Poisoned | `Poisoned; DMGO: 1 tox` with a duration in seconds |
| Fast healing | `Regeneration; HEALO: 1` |
| Holding breath | `Holding Breath; FATO: 1` |
| Concentration counter | `Concentrating` with +STA and a duration of 0 |

---

## 12. What is not automated

Apply these by hand:

- **Changing a score itself**: Dodge on the sheet, Basic Speed, Basic Move, Basic Lift, HP or FP maximums, or SM. Multipliers and set values work on rolls, damage, injury and current Move only. The combat tracker and the locked character sheet show Dodge, Parry and Block after effects, but the scores themselves are not changed.
- **Dice on success rolls.** `CHECK`, `SKILL`, `ATK` and similar use only the number.
- **Attribute tags flowing to skills**, by design (section 3).
- **Effects on characters not in the CT.**
- **Fright Checks, knockback, knockdown and stunning rolls** have no tag of their own. Effects reach them only through an attribute or skill roll, such as `WILL:` on a Will roll.

---

## 13. Quick reference

```
Name; TAG: +n filter, filter; TAG: -n !filter

Rolls:     ST DX IQ HT WILL PER  CHECK  SKILL SPELL POWER  ATK @ATK  DEF @DEF  REACT INIT  DMG
Move:      MOVE                            current Move on the sheet and CT
Damage:    @DMG  DR  VULN  DMGRED  IMMUNE  on the target, read in the damage window
Injury:    INJ (attacker)  @INJ (target)   after DR and the wound modifier
Ongoing:   DMGO  FATO  HEALO               start of the bearer's turn
Dice:      1d = 1d6   4d+2 = 4d6+2   1d4+2   DMG @DMG INJ @INJ DMGO FATO HEALO only
Multiply:  x2.5  /5                        not DR IMMUNE DMGO FATO HEALO
Set:       =10  =DX+2  =Wrestling+2        roll tags except DMG, and MOVE
Rounding:  [up]  [down]  [nearest]         down if not given
Order:     rolls and Move: set, multiply, add     damage and injury: add, multiply
Logic:     IF:  IFT:  ELSEIF:  ELSEIFT:  ELSE     AND  OR  !
Checks:    <condition>  CONDITION()  CUSTOM()  STATUS()  FACTION()  NAME()  RANGE()
Timing:    -STA  -END  ENDNEXT  +STA  +END  HR  DAY  PERM     durations in seconds
Special:   IMMUNE: <effect name>   SKIPTURN   Aim
Automatic: Shock   Low FP   Half Move and Dodge
Options:   Combat: Add Shock when injured   Combat: Show non-friendly auto effects
```
