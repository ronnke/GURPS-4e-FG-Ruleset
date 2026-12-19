# GURPS 4e Ruleset: Effects Guide

How to write effects for the GURPS 4e ruleset (v3.20.0) in Fantasy Grounds Unity. Effects work on combatants in the Combat Tracker (CT).

The GM can also build an effect without typing it. The edit button on an effect in the CT or the Effects window opens the **Effect Builder**, which lists the parts of the effect in plain words, picks tags, amounts, filters and conditions from lists, and shows the effect text as it changes. Hover over a choice to see what it does. It warns about common mistakes, and keeps any part you do not change exactly as written. **Apply** saves the effect.

## 1. Structure

```
Name; TAG: amount filter, filter; TAG: amount
Prone; ATK: -4 melee; DEF: -3; @ATK: -2 ranged; MOVE: =1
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
| `disabled` | Stops the roll. Success roll tags, `REACT` and `DMG` (section 3). | `DEF: disabled` |

A set value can use numbers, `+ - * /`, brackets, the scores `ST` `DX` `IQ` `HT` `Will` `Per` `HP` `FP` `Basic Speed` `Basic Move`, and the names of the character's skills, spells and powers.

A part does one thing. To add and multiply, write two parts: `Rage; DMG: +2; DMG: x2`.

### Scores in brackets

A score in square brackets is replaced with its number when the effect is applied, so `Ward; DR: [HT]` becomes `Ward; DR: 10` for HT 10. It works wherever an amount takes a number, for any tag.

| Written | Gives |
|---|---|
| `[ST]` `[DX]` `[IQ]` `[HT]` `[WILL]` `[PER]` `[HP]` `[FP]` `[SPEED]` `[MOVE]` | The score on the sheet, in capitals. `[HP]` and `[FP]` are the full scores, and `[SPEED]` and `[MOVE]` are Basic Speed and Basic Move. Fractions are dropped. |
| `[-HT]` | The score as a penalty |
| `[ST/5]` `[HP*2]` | The score divided or multiplied, rounded down. `[ST^/5]` rounds up. |
| `[HT5]` | The score, up to 5 |
| `{_([ST]+[HT])/2_}` | A sum, with any fraction dropped. Write it without spaces. |

- The scores are those of the combatant who applies the effect. From the GM's Effects window, that is the combatant whose turn it is, or the bearer if it is nobody's turn.
- The number is fixed when the effect is applied and does not follow later changes. Use `=` for a set value that does.
- Brackets are only read when an effect is applied. Typed straight into an effect already in the CT, or dropped on the CT as a global effect, they do nothing.

## 3. Tags

### Rolls

A number changes effective skill, not the 3d6 roll. These tags take `+`, `x`, `/` and `=`.

| Tag | Changes | Filters |
|---|---|---|
| `ST` `DX` `IQ` `HT` `WILL` `PER` | Rolls against that attribute | the rolls after injury (section 7): `knockdown`, `consciousness`, `death`, `stun` |
| `CHECK` | Every success roll: attribute, skill, spell, power, attack, defense | any of the words below |
| `SKILL` `SPELL` `POWER` `OTHER` | Skill, spell, power or Other ability rolls | the name, or its attribute (`dx`, `iq`) |
| `ATK` | The bearer's attack rolls | `melee`, `ranged`, weapon name, mode name |
| `@ATK` | Attack rolls against the bearer | same as `ATK` |
| `DEF` | The bearer's defense rolls | `dodge`, `parry`, `block`, weapon name, mode name. For a weapon's parry, also its skill, and `fencing` or `unbalanced` when its Parry field has F or U. |
| `@DEF` | Defense rolls against the bearer's attacks. Select the bearer as the only target or drag the defense onto them. | same as `DEF` |
| `REACT` | Reaction rolls | |
| `INIT` | Initiative rolls | |
| `MOVE` | Current Move on the sheet and CT | |

#### Disabled rolls

`disabled` in place of an amount stops the rolls the part matches. No dice are thrown, the modifier stack is kept, and chat shows the roll as disabled. Hovering over the roll on the sheet or in the CT says it is disabled, and a damage tooltip marks each disabled part. A disabled roll does not call for a `Consciousness Roll` and spends no effects.

- It works on `ST` `DX` `IQ` `HT` `WILL` `PER`, `CHECK`, `SKILL` `SPELL` `POWER` `OTHER`, `ATK`, `@ATK`, `DEF`, `@DEF`, `REACT` and `DMG`, with the same filters and conditionals as any other amount. `ATK: disabled ranged` stops ranged attacks only, and `IFT: NAME(Orc); DEF: disabled` stops defenses against orcs.
- It stops attribute, skill, spell, power, Other ability, attack, defense, reaction and damage rolls. It does not stop the rolls after injury (section 7), which `IMMUNE` stops, or ongoing damage from `DMGO`.
- Each part of a damage roll is checked on its own: with `DMG: disabled cut`, a "1d imp, 2d cut" attack rolls only the impaling part.
- A disabled defense leaves the attack waiting in the combat tracker, so another defense can be chosen or the attack removed with no defense.

### Damage and injury

| Tag | Put on | Changes | Takes |
|---|---|---|---|
| `DMG` | attacker | The bearer's damage rolls | `+`, dice, `x`, `/` |
| `@DMG` | target | Damage of each hit on the bearer, before DR | `+`, dice, `x`, `/` |
| `DR` | target | The bearer's DR | `+` |
| `VULN` | target | Multiplies injury | number |
| `DMGRED` | target | Divides injury | number |
| `IMMUNE` | target | No injury from the damage types named, or from any if none is named | filters only |
| `INJ` | attacker | Injury of each hit the bearer makes, after DR | `+`, dice, `x`, `/` |
| `@INJ` | target | Injury of each hit on the bearer, after DR | `+`, dice, `x`, `/` |

Filters for `DMG`: `melee`, `ranged`, weapon name, mode name and damage type (`cut`, `cr`, `imp`, `pi`, `burn`, `tox`, ...). The other tags, except `IMMUNE`, can also filter on hit location (`Skull`, `Face`, `Torso`, `Vitals`, `Arm`, `Leg`, ...).

`IMMUNE:` also takes an effect name, which stops that effect being added (`IMMUNE: shock`), or one of the rolls after injury (section 7).

### Combat actions

Open **Combat** on a PC or NPC and click **+** beside **Actions** below **Defenses**. Name the action. The list sorts alphabetically. The details arrow opens the steps. Use the **+** inside the expanded row to add a step and its cog to edit the details later.

On an unlocked PC sheet, open the arrow beside a trait, skill, spell, power or entry under **Other**. For spells, open **Details** and look below the spell fields. Add a step with **+**. Once you save a step, check **Show in Combat Actions** to list it under **Combat → Actions** below your standalone actions. A single step is enough, even if you set it to **Manual**.

On NPC sheets, use the arrow on an **Abilities** row. NPC skills, spells, powers and other abilities share this list. The **Traits** field on **Main** is free text, so its arrow configures one sequence for the whole field.

The two views share the same steps. Edit them in either place. Rename the entry on its original tab or uncheck **Show in Combat Actions** there to hide it without losing the setup.

On the original **Skills**, **Spells**, **Powers**, **Other** or NPC **Abilities** tab, the normal roll button starts the sequence. In **Combat Actions**, the dice icon makes just the ability check at its current level. Use the lightning icon to run the whole sequence. Add only the steps you want to run afterwards. For example, on a First Aid skill add a **Heal** of `1d HP` set to **Success**. Rolling First Aid from Skills or clicking the Combat lightning icon triggers the heal on success. Any **Roll** step you add is an extra check. Choose **Manual** for steps you only want to use individually.

The **Combat** lightning button runs a sequence with two or more configured automatic steps. The opening ability roll counts as one, so a linked skill, spell, power or other ability needs only one follow-up set to **Always**, **Success** or **Failure**. Traits and standalone actions need two configured automatic steps. Blank and **Manual** steps do not count.

On a locked sheet, an action arrow appears only when there is a configured step. This applies to **Traits**, **Skills**, **Powers** and **Other** on PCs, and **Traits** and **Abilities** on NPCs. An NPC’s Traits text remains visible without an arrow. A PC spell shows its **Details** arrow if it has a configured step or any spell detail. Unlock the sheet to see every arrow and add content to empty entries.

The locked dropdown shows compact step icons. Hover for the step name, details, recipient and trigger where applicable. Click or drag an icon to use one step. Unlock the sheet to switch an open dropdown to the full editor. The **Combat** tab keeps its own expand and collapse controls.

Choose a type, give the step a name and enter its details. Click **Add step** to save it. You can repeat any type. New steps go at the end. On an unlocked sheet, use the up and down arrows on a step to move it one place. The editor, compact icons and sequence all use the saved order. A linked ability always rolls first. Hover to see the name and values, click to use a single step or drag it to a target.

For a standalone Combat action, create **First Aid** and add a **Roll**. Set **Roll type** to **Skill**, then select **First Aid** from the character's skills. The list shows the current level beside each name. Enter a bonus or penalty in **Modifier**. For a skill of 14 and a modifier of −2, **Target** shows 12. The target updates from the sheet. Effects and temporary modifiers apply when rolling.

PCs can choose **Attribute**, **Skill**, **Spell**, **Power** or **Other**. NPCs use **Attribute** or their combined **Ability** list. To replace a saved roll, open its cog and select a type and an entry. If you delete a linked ability, select a new entry for the step.

**Older fixed rolls.** A step marked **Fixed level** keeps its saved score even when the expression is blank. For example, level 11 with a −1 modifier checks against 10. An opening check still determines which steps run. Browsing roll types leaves the saved level intact. Selecting a sheet entry replaces the fixed score with the live score and keeps the modifier.

**Older rolls saved by name.** A step containing only `Per` uses the acting character's current Perception. A name such as `Restore` uses the one matching entry across Skills, Spells, Powers and Other on a PC, or Abilities on an NPC. Names must match in full. Capitalisation and leading or trailing spaces do not matter. Attribute names take priority.

If no entry matches or several entries share the name, open the step's cog and choose the roll type and specific entry. This saves a link that follows later renames. If you delete a linked entry, select a replacement even if another entry has the same name.

Add a **Heal** named **Treat wounds**, enter `1d HP` and set **Run on** to **Success**. Select a recipient in the combat tracker or choose **Self**. Click the lightning button to make the check and heal only on success. Clicking the healing icon directly skips the check.

The opening ability check or a first Roll step determines which **Success** and **Failure** steps run. Without an opening check the sequence uses the success branch. **Always** is the default. **Manual** steps run only when clicked or dragged.

**Targeting each step.** The acting character makes every Roll, including steps previously set to Targets. Rolls do not request resistance checks or filter out recipients. Heal, Damage and Effect steps offer **Targets** or **Self** when adding a step or opening its cog. New steps default to **Targets**.

Older actions may have one recipient setting for the whole sequence. A step without its own setting inherits that choice. For example, a heal that inherits **Self** still heals the caster when another character is selected. Changing that heal to **Targets** leaves the other steps unchanged.

Action sequences do not deduct FP or other resources. An effect that explicitly includes `FPCOST` still charges the bearer when added.

For example, add **Damage** of `1d burn` on **Targets** and **Heal** of `2 HP` on **Self**. Set both to **Success**. With two targets selected, a successful check deals damage to each target and heals the acting character once. The order follows the list. Clicking a step icon also uses its setting. Dragging an individual step directly to a character chooses that recipient for that use.

Select combat tracker targets before rolling or drag the ability roll to a target. Changing the selection after the roll starts has no effect. Turning targeting off ignores the current selection. Without a selection, a mixed sequence can still run its eligible **Self** steps and skips **Targets** steps. A check with only **Targets** follow-ups still rolls without applying them. The acting character needs a combat tracker entry for **Self** steps. Removing a combatant from the tracker excludes it from pending steps, even if you add it back before the GM receives the request.

**Manual dice entry.** Cancelling a linked roll stops the remaining steps for that use. Completed steps and other queued sequences are preserved. The GM can use `/cq` to clear queued actions.

### Healing rolls

On the PC or NPC Combat tab, expand an action, click **+**, choose **Heal** and enter a fixed amount or dice. Use `3` or `1d+1 HP` to restore HP and `2 FP` to restore FP. Click with a target selected or drag the action onto a recipient. An untargeted roll reports the result without applying it.

| Tag | Put on | Changes | Example |
|---|---|---|---|
| `HEAL` | Healer | Healing the bearer rolls | `Healer; HEAL: 1 hp` |
| `@HEAL` | Recipient | Healing rolled for the bearer | `Slow recovery; @HEAL: /2 fp` |

Both tags accept fixed modifiers, dice, multiplication and division. Filter by `hp`, `fp` or the ability name. The GM applies at most the missing points to each living recipient. Use `HEALO` for automatic start-of-turn healing.

### Ongoing

These apply at the start of the bearer's turn and take a number or dice.

| Tag | Does | Example |
|---|---|---|
| `DMGO` | Damage to the bearer | `On Fire; DMGO: 1d-1 burn` |
| `FATO` | Fatigue loss | `Exertion; FATO: 1` |
| `HEALO` | Heals HP, or FP with the word `FP` | `Regeneration; HEALO: 1` |

### FP cost

`FPCOST` takes FP from the bearer once, when the effect is added in the CT, as in `Mighty Blow; DMG: +2 melee; FPCOST: 1`. It takes a whole number, and needs no Apply click. Editing the effect, or switching it off and on, costs nothing more.

### Conditionals

A conditional controls every part after it. `IF:` checks the bearer and `IFT:` checks the other side of the roll. `ELSEIF:`, `ELSEIFT:` and `ELSE` continue a chain, and checks combine with `AND`, `OR` and `!`.

| Check | True when | Example |
|---|---|---|
| A condition or effect name | The combatant has it. `Stunned` is true for `Physical Stun` or `Mental Stun`. | `IF: Prone` |
| `CUSTOM(name)` | The combatant has an effect of that name | `IF: CUSTOM(Berserk)` |
| A health status | It is `Healthy`, `Good`, `Fair`, `Serious`, `Critical`, `Dead` or `Destroyed`, or `Wounded` for any injury. `Dead` and `Destroyed` are also true with an effect of that name. | `IF: Serious` |
| `-nHP` | HP are at -n x HP or worse, for any number n. `-0HP` is 0 HP or less. `-2xHP` reads the same as `-2HP`. | `IF: -2HP` |
| `FACTION(x)` | Faction is `friend`, `neutral` or `foe` | `IFT: FACTION(foe)` |
| `NAME(text)` | The CT name contains the text | `IFT: NAME(Orc)` |
| `RANGE(n)` | The other side is within n | `IFT: RANGE(2)` |

`Dead` and `Destroyed` can sit behind a conditional. With `Fragile; IF: -1HP; Dead; SKIPTURN` the bearer counts as dead at -1xHP or worse: no more injury rolls, and the CT treats them as dead. They stop counting when the injury comes back above the line. The CT also treats a combatant with `Mortally Wounded` or `Unconscious` as dead (delete button, death marker, "Turn: Skip dead non-ally"), though further injury still calls for death rolls.

### Other

| Tag | Does | Example |
|---|---|---|
| `SKIPTURN` | The CT skips the bearer's turn. Takes no amount. | `Unconscious; SKIPTURN` |
| `RECOVER: Will` | In a `Mental Stun` effect, the roll to recover is made on Will, not IQ | `Mental Stun; RECOVER: Will; SKIPTURN; DEF: -4` |

## 4. Duration

Durations are in seconds, one per turn. The expiration button on the effect sets how it ends:

- **-STA**, **-END**: counts down at the start or end of the turn, and expires at 0.
- **ENDNEXT**: lasts to the end of the bearer's next turn.
- **+STA**, **+END**: counts up at the start or end of the turn, and never expires.
- **HR**, **DAY**, **PERM**: never counts down in combat.

The apply button limits how often an effect is used: **All Rolls** (the default), **One Action** or **One Roll** (the effect ends after the next action or roll it changes), **Apply Each Once** (each part ends once it is used), **Once per turn**, **Once per round** or **Twice per round**.

Effects used in the combat tracker damage window are spent when you click **Apply**. Dice for a limited-use `@DMG` effect are rolled in that window for each hit that uses it.

## 5. Things to know

- **Use commas between filters.** `CHECK: -2 dx, iq` means DX or IQ. `CHECK: -2 dx iq` matches nothing.
- **Attribute tags change attribute rolls only.** `DX: -2` does not reach DX-based skills. Add `CHECK: -2 dx` for skills, spells and powers, and `ATK:` or `DEF:` for attacks and defenses.
- **A skill name matches its specializations.** `SKILL: +1 Guns` applies to `Guns (Pistol)`.
- **Words after an amount are always filters.** `DMG: 1d burn` adds 1d to burning damage only. It does not add 1d of burning damage.
- **Order.** Rolls and Move are set, then multiplied, then added to. Damage and injury are added to, then multiplied.
- **Stacking.** Matching numbers add together and multipliers multiply together. Only the highest `VULN` and `DMGRED` count.
- **Targeted effects** apply only to rolls against their targets.
- **A switched-off effect does nothing**, and does not count for `IF:`.
- **An effect named `Aim`** shows an aim icon on the token.
- **Mutually exclusive effects.** Adding a posture (Crawling, Crouched, Kneeling, Prone, Seated, Supine), a level of cover, or an All Out Attack, All Out Defense or Committed Attack removes any other from the same group. An effect counts by any of its names, so `Knocked Down; Prone` replaces Kneeling. A label typed straight into the CT does not.
- **Postures** change Move as well as attacks and defenses (B551): Crouched gives 2/3 Move, Kneeling and Crawling 1/3, Prone and Supine 1 yard, and Seated none.
- **Shock** and **Spell On** add up. Add Shock once for each -1, and Spell On once for each spell the bearer keeps up. Shock from an injury adds to any already there, and stops at -4 (B419). Shock added by hand has no limit.
- **Cover** gives ranged attacks against the bearer a penalty: -1 for Very Light, -2 for Light, -3 for Medium and -4 for Heavy, as in `Cover (Light); @ATK: -2 ranged`. With Cover (Full) the bearer cannot be targeted, so `@ATK: disabled` stops every attack roll against them, melee included.
- **Only the roll changes**, not the scores on the sheet. The CT and the locked character sheet show Dodge, Parry and Block after `DEF` effects, and the tooltip of a roll shows it after effects.

## 6. Automatic effects

Automatic conditions use the combatant's normal visibility in the Combat Tracker. Shock, Fatigued, Half Move & Dodge and Consciousness Roll show how hurt a combatant is, so they are GM-only on non-friendly combatants. The GM can make any automatic condition GM-only. Refreshing or reactivating an existing effect keeps its saved GM-only setting. Automatic conditions are added without a separate chat notice.

Effect notices in chat follow the visibility of the combatant who bears the effect, as in CoreRPG. An effect from a hidden combatant is announced without naming who applied it.

Set **Chat: Show results to players** to control how much detail players see when injury, fatigue, healing, or control points are applied. It defaults to **On**. For non-friendly combatants, players see at most a brief injury or fatigue notice. The amount and effect details stay with the GM under every setting. Dice-tower results, explicitly secret applications, and applications involving hidden combatants stay with the GM.

The option "GURPS: Apply Automatic Conditions" (On by default) covers Shock, Fatigued, Half Move & Dodge, Dead at -5xHP and Destroyed at -10xHP. Off, none of them is added, and Fatigued and Half Move & Dodge are removed. Dead and Destroyed follow the injury as those two follow their pools: Dead is kept on at -5xHP or worse and Destroyed at -10xHP or worse, and each is removed when the injury comes back over its line. This is so however the injury changes, applied as damage, healed or typed in, and whatever the option for the rolls says. A Dead from a failed death roll above -5xHP stays until you remove it.

| When | Effect |
|---|---|
| Injured | `Shock; CHECK: -N dx, iq; ATK: -N` (N up to 4, ends next turn) |
| Below 1/3 FP | `Fatigued; ST: /2 [up]` |
| Below 1/3 HP or FP | `Half Move & Dodge; MOVE: /2 [up]; DEF: /2 [up] dodge` |
| 0 HP or less, each turn | The ruleset adds `Consciousness Roll` automatically. The bearer's next qualifying action or token movement on their turn calls for the HT roll. There is no manual button. |
| Knockdown roll failed | `Physical Stun; SKIPTURN; DEF: -4` and `Prone` |
| Knockdown failed by 5+, or consciousness failed | `Unconscious; SKIPTURN` and `Prone` |
| Death roll failed, or -5xHP | `Dead; SKIPTURN`, or `Mortally Wounded; SKIPTURN` if failed by 1 or 2, and `Prone` |
| -10xHP | `Destroyed; SKIPTURN` and `Prone` |

## 7. Rolls after injury

The ruleset makes these rolls for characters and NPCs in the CT. The GM option "GURPS: Injury Follow-up Rolls" sets who gets them: All, PCs Only, NPCs Only or Off. The Per User options "GURPS: Automate Knockdown Rolls", "Automate Consciousness Rolls", "Automate Death Rolls" and "Automate Stun Recovery Rolls" choose, for each roll, between an automatic roll (On) and a manual roll left in the tracker (Off). Players set them for their own characters, and the GM for everyone else. Effects change them like any other attribute roll, and a filter picks one roll out.

A major groin wound leaves the knockdown roll in the tracker for the GM to choose **Roll** or **Roll -5**, even when knockdown rolls are automated.

| Roll | Tag | Filter | Not rolled with |
|---|---|---|---|
| Knockdown and stunning | `HT` | `knockdown`, hit location | `IMMUNE: knockdown` |
| Consciousness | `HT` | `consciousness` | `IMMUNE: consciousness` or `IMMUNE: unconscious` |
| Death | `HT` | `death` | `IMMUNE: death` or `IMMUNE: dead` |
| Recovery from `Physical Stun` | `HT` | `stun` | |
| Recovery from `Mental Stun` | `IQ`, or `WILL` with `RECOVER: Will` | `stun` | |

- **`CHECK`** changes these rolls too, with the same filters.
- **`disabled`** does not stop these rolls. `CHECK: disabled` and `HT: disabled` leave them to be made as usual.
- **No filter means every roll on that attribute.** `HT: +1` changes all HT rolls, these included. `HT: +1 death` changes death rolls only.
- **`IMMUNE: unconscious`** also stops the `Unconscious` effect, so a knockdown roll failed by 5 or more only stuns.
- **`IMMUNE: stunned`** stops both `Physical Stun` and `Mental Stun`.
- **House Rule option "GURPS: Graded Knockdown"** (Off by default). When On, a failed knockdown roll does more the further it fails by. By 1: `Physical Stun`. By 2: `Physical Stun` and `Kneeling`. By 3: `Physical Stun`, `Kneeling` and `Disarmed`. By 4: `Physical Stun`, `Prone` and `Disarmed`. By 5 or more, or on a critical failure: `Unconscious` and `Prone`.
- **`IMMUNE: dead`** also stops the `Dead` effect, at -5xHP too. Its bearer is not dead by HP and goes on rolling for knockdown and consciousness, down to -10xHP.
- **`IMMUNE: destroyed`** stops the `Destroyed` effect. Without `IMMUNE: dead` as well, its bearer still dies at -5xHP.

## 8. Examples

### Rolls

| Effect | What it does |
|---|---|
| `Blessed; CHECK: +1` | +1 to every success roll |
| `Elven Cloak; SKILL: +2 Stealth` | +2 to Stealth |
| `Magery 2; SPELL: +2 iq` | +2 to IQ-based spells |
| `Drugged; IQ: -2; CHECK: -2 iq` | -2 to IQ rolls and IQ-based skills, spells and powers |
| `Hurt Hand; DX: -2; CHECK: -2 dx; ATK: -2` | -2 to DX rolls, everything DX-based, and attacks |
| `Aim; ATK: +3 ranged` | +3 to ranged attacks |
| `Hurt Arm; ATK: -2 melee; DEF: -2 parry, block` | -2 to melee attacks, parries and blocks |
| `Smoke; @ATK: -2 ranged` | On the target: -2 to ranged attacks against it |
| `Feint; @DEF: -3` | On the attacker, targeted at the victim: -3 to the victim's defenses |
| `Reeling; DEF: /2 [up] dodge` | Dodge halved, rounded up |
| `All Out Attack (Double); DEF: disabled` | No active defense |
| `Hurt Arm; DEF: disabled parry, block` | Can dodge, but not parry or block |
| `Pinned; ATK: disabled` | Cannot attack |
| `Unseen Attacker; @DEF: disabled` | On the attacker, targeted at the victim: the victim cannot defend against the bearer |
| `Paralyzed; CHECK: disabled` | No attribute, skill, spell, power, attack or defense rolls |
| `Pacified; DMG: disabled` | No damage rolls |
| `Unnoticed; REACT: disabled` | No reaction rolls |
| `Surprised; DEF: =0` | Defends at 0: only a 3 or 4 succeeds |
| `Grapple; DX: =Wrestling+2` | DX rolls are made against Wrestling+2 |
| `Untrained; SKILL: =DX-4 Stealth, Climbing` | Stealth and Climbing are rolled at DX-4 |
| `Hobbled; MOVE: /2 [up]` | Half Move, rounded up |
| `Bound; MOVE: =0` | Cannot move |

### Damage and injury

| Effect | What it does |
|---|---|
| `Might; DMG: +2 melee` | +2 to melee damage |
| `Flaming Sword; DMG: 1d Broadsword` | +1d to Broadsword damage |
| `Critical Hit; DMG: x2` | Double damage |
| `Armor; DR: 3` | +3 DR |
| `Helmet; DR: 4 skull, face` | +4 DR on the skull and face |
| `Ward; DR: [WILL/5]` | +1 DR for every 5 points of Will of the combatant who applies it |
| `Oil-Soaked; @DMG: +2 burn` | Takes +2 damage from each burning hit |
| `Stone Skin; @DMG: /2 cut, imp` | Takes half damage from cutting and impaling hits |
| `Vulnerability; VULN: 2 burn` | Double injury from burning damage |
| `Damage Reduction; DMGRED: 2` | Half injury |
| `Immunity to Poison; IMMUNE: tox` | No injury from toxic damage |
| `Envenomed; INJ: +1` | +1 injury on each hit that gets through DR |
| `Venom; INJ: 1d imp` | +1d injury on impaling hits that get through DR |
| `Tough Hide; @INJ: -1` | Takes 1 less injury from each hit |

### Rolls after injury

| Effect | What it does |
|---|---|
| `High Pain Threshold; HT: +3 knockdown; IMMUNE: shock` | +3 to knockdown rolls, and never gets the Shock effect |
| `Low Pain Threshold; HT: -4 knockdown` | -4 to knockdown rolls |
| `Hard to Kill 1; HT: +1 death` | +1 to death rolls |
| `Hard to Subdue 1; HT: +1 consciousness` | +1 to rolls to stay conscious |
| `Combat Reflexes; DEF: +1; IQ: +6 stun; WILL: +6 stun` | +1 to defenses, and +6 to recover from mental stun |
| `Construct; IMMUNE: knockdown, unconscious` | No knockdown or consciousness rolls, and never knocked out |
| `Unfazed; IMMUNE: consciousness` | No rolls to stay conscious at 0 HP or less |

### Ongoing and conditional

| Effect | What it does |
|---|---|
| `On Fire; DMGO: 1d-1 burn` | 1d-1 burning damage each turn |
| `Poisoned; DMGO: 1 tox` | 1 toxic damage each turn, for the duration |
| `Orc Hunter; IFT: NAME(Orc); ATK: +1; DEF: +1` | +1 to attack and defend against orcs |
| `Last Stand; IF: Serious; CHECK: +1` | +1 to success rolls at 0 HP or less, down to -1xHP |
| `Point-Blank; IFT: RANGE(1); ATK: +1 ranged` | +1 to ranged attacks on a target within 1 |

## 9. Built-in effects

The left side of the Effects window groups condition buttons under **POSTURE**, **HEALTH & INJURY**, **HAZARDS** and **OTHER**. Look for stun and surprise under **HEALTH & INJURY** and both fire conditions under **HAZARDS**. **OTHER** includes Grappled, Pinned, Spell On and any unassigned buttons from extensions. The headings only help you find buttons. For example, Physical Stun and Mental Stun can both affect the same combatant.

The ruleset adds ready-made effects to the **Custom** list of the Effects window in every campaign. Use them like any other custom effect.

**Supine** replaces the current posture and has the same modifiers as Prone. **Bound** sets Move and active defenses to zero. **Crippled**, **Disarmed**, **Flying** and **Surrendered** are reminders. Choose one of the five **Cover** levels (Very Light, Light, Medium, Heavy or Full). Applying a new level replaces the previous one.

The other presets include Aim, All Out Attack (Determined, Double and Strong), All Out Defense (Block, Dodge, Double and Parry), Committed Attack (Determined), Committed Attack (Strong), Deceptive Attack, Feverish Defense, Mighty Blow, Reloading, Retreat and Unready. An All Out Defense stops the bearer's attack rolls. Feverish Defense costs 1 FP when it is added, and ends after the next defense roll (B357). Mighty Blow also costs 1 FP, and ends after the next melee damage roll or with the bearer's turn. Retreat gives +3 to dodge and +1 to parry and block until the start of the bearer's next turn (B377). Parries with a fencing weapon, Boxing, Judo or Karate get +3, when rolled from the weapon and not from the Parry box. Reloading and Unready are only reminders. Aim adds up: each one is another +1 to ranged attacks, for the weapon's Acc and for extra turns of aiming (B364). Deceptive Attack adds up too: each one is another -2 to melee attacks and -1 to the target's defense (B369), and they all end with the bearer's turn.

They are restored each time the campaign is opened:

- **Edit one** and your version is kept as your own effect. A fresh built-in effect appears beside it the next time the campaign is opened. Any change counts, including the duration, expiration and visibility.
- **Delete one** and it comes back the next time the campaign is opened.
- **Your own effects** and those from modules are never changed.

`IF:`, `IFT:` and `IMMUNE:` recognise their names, as in `IF: Aim`. `IF: All Out Attack` and `IF: All Out Defense` are true for any of their kinds.

The list is `effectpresets` in `scripts/data_common.lua`, and an extension can add to it.
