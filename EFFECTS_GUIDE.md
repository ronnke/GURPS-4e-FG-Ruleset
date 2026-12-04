# GURPS 4e Ruleset: Effects Guide

How to write effects for the GURPS 4e ruleset (v3.20.0) in Fantasy Grounds Unity. Effects work on combatants in the Combat Tracker (CT).

## 1. Structure

```
Name; TAG: amount filter, filter; TAG: amount
Prone; ATK: -4 melee; DEF: -3; @ATK: -2 ranged
```

- **Parts** are separated by semicolons.
- **Name**: a part with no tag. The first one names the effect.
- **TAG:** what the part changes (section 3). Capitals, ending in a colon.
- **Amount**: how much it changes (section 2).
- **Filters**: words that limit what the part applies to, **separated by commas**. No filters means everything the tag reads. `!word` leaves out anything with that word.
- **`@`** in front of a tag puts it on the other side of the roll: `@ATK: -2` is -2 to attacks made against the bearer.

## 2. Amounts

| Written | Does | Example |
|---|---|---|
| `+2` `-2` | Adds or subtracts | `DEF: +1` |
| `1d` `2d+1` | Adds dice. `1d` is 1d6. Damage tags only. | `DMG: 1d+1` |
| `x2` `/2` | Multiplies or divides | `DMG: x2` |
| `=10` `=DX+2` | Sets the value. Roll tags and `MOVE` only. | `ST: =DX+2` |
| `[up]` `[down]` `[nearest]` | Rounds a fraction. Down if not given. | `DEF: /2 [up] dodge` |

A set value can use numbers, `+ - * /`, brackets, the scores `ST` `DX` `IQ` `HT` `Will` `Per` `HP` `FP` `Basic Speed` `Basic Move`, and the names of the character's skills, spells and powers.

A part does one thing. To add and multiply, write two parts: `Rage; DMG: +2; DMG: x2`.

## 3. Tags

### Rolls

A number changes effective skill, not the 3d6 roll. These tags take `+`, `x`, `/` and `=`.

| Tag | Changes | Filters |
|---|---|---|
| `ST` `DX` `IQ` `HT` `WILL` `PER` | Rolls against that attribute | |
| `CHECK` | Every success roll: attribute, skill, spell, power, attack, defense | any of the words below |
| `SKILL` `SPELL` `POWER` `OTHER` | Skill, spell, power or Other ability rolls | the name, or its attribute (`dx`, `iq`) |
| `ATK` | The bearer's attack rolls | `melee`, `ranged`, weapon name, mode name |
| `@ATK` | Attack rolls against the bearer | same as `ATK` |
| `DEF` | The bearer's defense rolls | `dodge`, `parry`, `block`, weapon name |
| `@DEF` | Defense rolls against the bearer's attacks. The defender must target the bearer. | same as `DEF` |
| `REACT` | Reaction rolls | |
| `INIT` | Initiative rolls | |
| `MOVE` | Current Move on the sheet and CT | |

### Damage and injury

| Tag | Put on | Changes | Takes |
|---|---|---|---|
| `DMG` | attacker | The bearer's damage rolls | `+`, dice, `x`, `/` |
| `@DMG` | target | Damage of each hit on the bearer, before DR | `+`, dice, `x`, `/` |
| `DR` | target | The bearer's DR | `+` |
| `VULN` | target | Multiplies injury | number |
| `DMGRED` | target | Divides injury | number |
| `IMMUNE` | target | No injury from the damage types named, or from any if none is named. With an effect name, stops that effect being added. | filters only |
| `INJ` | attacker | Injury of each hit the bearer makes, after DR | `+`, dice, `x`, `/` |
| `@INJ` | target | Injury of each hit on the bearer, after DR | `+`, dice, `x`, `/` |

Filters for `DMG`: `melee`, `ranged`, weapon name, mode name and damage type (`cut`, `cr`, `imp`, `pi`, `burn`, `tox`, ...). The other tags, except `IMMUNE`, can also filter on hit location (`Skull`, `Face`, `Torso`, `Vitals`, `Arm`, `Leg`, ...).

### Ongoing

These apply at the start of the bearer's turn and take a number or dice.

| Tag | Does | Example |
|---|---|---|
| `DMGO` | Damage to the bearer | `On Fire; DMGO: 1d-1 burn` |
| `FATO` | Fatigue loss | `Exertion; FATO: 1` |
| `HEALO` | Heals HP, or FP with the word `FP` | `Regeneration; HEALO: 1` |

### Conditionals

A conditional controls every part after it. `IF:` checks the bearer and `IFT:` checks the other side of the roll. `ELSEIF:`, `ELSEIFT:` and `ELSE` continue a chain, and checks combine with `AND`, `OR` and `!`.

| Check | True when | Example |
|---|---|---|
| A condition or effect name | The combatant has it | `IF: Prone` |
| `CUSTOM(name)` | The combatant has an effect of that name | `IF: CUSTOM(Berserk)` |
| A health status | It is `Healthy`, `Good`, `Fair`, `Serious`, `Critical`, `Dead` or `Destroyed`, or `Wounded` for any injury | `IF: Serious` |
| `FACTION(x)` | Faction is `friend`, `neutral` or `foe` | `IFT: FACTION(foe)` |
| `NAME(text)` | The CT name contains the text | `IFT: NAME(Orc)` |
| `RANGE(n)` | The other side is within n | `IFT: RANGE(2)` |

## 4. Duration

Durations are in seconds, one per turn. The expiration button on the effect sets how it ends:

- **-STA**, **-END**: counts down at the start or end of the turn, and expires at 0.
- **ENDNEXT**: lasts to the end of the bearer's next turn.
- **+STA**, **+END**: counts up at the start or end of the turn, and never expires.
- **HR**, **DAY**, **PERM**: never counts down in combat.

## 5. Things to know

- **Use commas between filters.** `CHECK: -2 dx, iq` means DX or IQ. `CHECK: -2 dx iq` matches nothing.
- **Attribute tags change attribute rolls only.** `DX: -2` does not reach DX-based skills. Add `CHECK: -2 dx` for skills, spells and powers, and `ATK:` or `DEF:` for attacks and defenses.
- **A skill name matches its specializations.** `SKILL: +1 Guns` applies to `Guns (Pistol)`.
- **Words after an amount are always filters.** `DMG: 1d burn` adds 1d to burning damage only. It does not add 1d of burning damage.
- **Order.** Rolls and Move are set, then multiplied, then added to. Damage and injury are added to, then multiplied.
- **Stacking.** Matching numbers add together and multipliers multiply together. Only the highest `VULN` and `DMGRED` count.
- **Targeted effects** apply only to rolls against their targets.
- **Special names.** An effect named `SKIPTURN` makes the CT skip the combatant's turn. One named `Aim` shows an aim icon on the token.
- **Only the roll changes**, not the scores on the sheet. The CT and the locked character sheet show Dodge, Parry and Block after `DEF` effects, and the tooltip of a success roll shows its value after effects.

## 6. Automatic effects

The ruleset adds these by itself and removes them on recovery.

| When | Effect |
|---|---|
| Injured | `Shock; CHECK: -N dx, iq; ATK: -N` (N up to 4, until the end of the next turn) |
| Below 1/3 FP | `Low FP; ST: /2 [up]` |
| Below 1/3 HP or FP | `Half Move and Dodge; MOVE: /2 [up]; DEF: /2 [up] dodge` |

## 7. Examples

### Rolls

| Effect | What it does |
|---|---|
| `Blessed; CHECK: +1` | +1 to every success roll |
| `Elven Cloak; SKILL: +2 Stealth` | +2 to Stealth |
| `Magery 2; SPELL: +2 iq` | +2 to IQ-based spells |
| `Drugged; IQ: -2; CHECK: -2 iq` | -2 to IQ rolls and IQ-based skills, spells and powers |
| `Hurt Hand; DX: -2; CHECK: -2 dx; ATK: -2` | -2 to DX rolls, everything DX-based, and attacks |
| `Combat Reflexes; DEF: +1; SKILL: +1 Fast-Draw` | +1 to defenses and Fast-Draw |
| `Aim; ATK: +3 ranged` | +3 to ranged attacks |
| `Hurt Arm; ATK: -2 melee; DEF: -2 parry, block` | -2 to melee attacks, parries and blocks |
| `Smoke; @ATK: -2 ranged` | On the target: -2 to ranged attacks against it |
| `Feint; @DEF: -3` | On the attacker, targeted at the victim: -3 to the victim's defenses |
| `Reeling; DEF: /2 [up] dodge` | Dodge halved, rounded up |
| `Surprised; DEF: =0` | No active defense |
| `Grapple; DX: =Wrestling+2` | DX rolls are made against Wrestling+2 |
| `Untrained; SKILL: =DX-4 Stealth, Climbing` | Stealth and Climbing are rolled at DX-4 |
| `Hobbled; MOVE: /2 [up]` | Half Move, rounded up |
| `Bound; MOVE: =0` | Cannot move |

### Damage and injury

| Effect | What it does |
|---|---|
| `Might; DMG: +2 melee` | +2 to melee damage |
| `Flaming Sword; DMG: 1d Broadsword` | +1d to Broadsword damage |
| `Mighty Blow; DMG: x2` | Double damage |
| `Armor; DR: 3` | +3 DR |
| `Helmet; DR: 4 skull, face` | +4 DR on the skull and face |
| `Oil-Soaked; @DMG: +2 burn` | Takes +2 damage from each burning hit |
| `Stone Skin; @DMG: /2 cut, imp` | Takes half damage from cutting and impaling hits |
| `Vulnerability; VULN: 2 burn` | Double injury from burning damage |
| `Damage Reduction; DMGRED: 2` | Half injury |
| `Immunity to Poison; IMMUNE: tox` | No injury from toxic damage |
| `High Pain Threshold; IMMUNE: shock` | Never gets the Shock effect |
| `Envenomed; INJ: +1` | +1 injury on each hit that gets through DR |
| `Venom; INJ: 1d imp` | +1d injury on impaling hits that get through DR |
| `Tough Hide; @INJ: -1` | Takes 1 less injury from each hit |

### Ongoing and conditional

| Effect | What it does |
|---|---|
| `On Fire; DMGO: 1d-1 burn` | 1d-1 burning damage each turn |
| `Poisoned; DMGO: 1 tox` | 1 toxic damage each turn, for the duration |
| `Orc Hunter; IFT: NAME(Orc); ATK: +1; DEF: +1` | +1 to attack and defend against orcs |
| `Last Stand; IF: Serious; CHECK: +1` | +1 to success rolls at 0 HP or less, down to -1xHP |
| `Point-Blank; IFT: RANGE(1); ATK: +1 ranged` | +1 to ranged attacks on a target within 1 |
