# GURPS 4e Effects Guide

An effect can change a roll, record a condition, or spend, restore or damage something on its own. Apply it to a combatant in the Combat Tracker (CT). That combatant is the **bearer**.

This guide covers the GURPS 4e ruleset v3.20.0 for Fantasy Grounds Unity.

[Write an effect](#write-an-effect) · [Rolls and Move](#rolls-and-move) · [Damage and injury](#damage-and-injury) · [Costs, gains and direct damage](#costs-gains-and-direct-damage) · [Recovery rolls](#recovery-rolls) · [Conditions](#conditions) · [Timing](#timing) · [Conditions and maneuvers](#conditions-and-maneuvers) · [Injury rolls](#injury-rolls) · [Combat actions](#combat-actions) · [Effects from test builds](#effects-from-test-builds) · [Troubleshooting](#if-an-effect-seems-to-do-nothing)

## Write an effect

Suppose a fighter chooses All-Out Defense to improve Dodge. The **All Out Defense (Dodge)** effect in the **GURPS 4e Effects** module uses this text.

```text
All Out Defense (Dodge); DEF(dodge): +2; ATK: disabled
```

1. **Start with a name.** `All Out Defense (Dodge)` is the name you see in the CT.
2. **Choose a tag and an amount.** `DEF: +2` adds 2 to active defenses.
3. **Narrow the bonus.** The filter `(dodge)` after the tag limits it to Dodge. Dodge 9 becomes 11. Parry and Block stay the same.
4. **Separate each change with a semicolon.** `ATK: disabled` prevents the fighter from rolling attacks.
5. **Set the duration separately.** To match the module, choose the recipient's turn, duration **1**, and expiration at the **start** of the turn. Apply it to the fighter on their turn. It ends at the start of their next turn.

With the module loaded, open **Effects → Custom** and drag the effect onto the fighter's CT entry. You can also create your own effect and paste in the text above.

**Effect Builder.** The GM can open the builder with the edit button on an effect in the Effects window or CT. Start from a condition or any effect in the Custom list, including those from loaded modules, or add parts. Starting from one copies its text, not its timing. Hover over choices for help, and check the preview and warnings. Click **Apply** to save. The builder keeps unedited parts as written.

**Chat messages.** When an effect is added or expires, chat shows only its first part, with `*` if there are more, as in `Prone*`. To see the full text, set **Effect: Short summary display** to **Off** under **Per User - Settings**. Each user's setting changes only their own chat. A few messages, such as when an effect already exists, follow the GM's setting.

### Choose the bearer

For these four pairs, use the plain tag to change what the bearer does. Use the `@` tag to change what someone else does to the bearer.

| Change | On the acting combatant | On the other participant |
|---|---|---|
| Attack | `ATK` on the attacker | `@ATK` on the defender |
| Active defense | `DEF` on the defender | `@DEF` on the attacker |
| Damage | `DMG` on the attacker | `@DMG` on the recipient, before DR |
| Injury | `INJ` on the attacker | `@INJ` on the recipient, after DR and wounding |

For example, `Cover (Light); @ATK(ranged): -2` goes on the combatant behind cover. Anyone making a ranged attack against that combatant takes −2.

**Targeting an effect** restricts it to interactions with selected combatants. Suppose a successful Feint gives one opponent −2 to defend against the fighter's next attack.

1. Put `Feint; @DEF: -2` on the fighter. Target the effect at that opponent.
2. Have the fighter attack the opponent. If the opponent is a PC with only that fighter's public attacks pending, the player can roll directly from the character sheet with no target selected. Dodge 11 becomes 9.
3. Remove the effect after the attack.

**Choosing the attacker.** A single selected target or a direct drop takes priority. The rest of this paragraph applies while the GM's defense prompt is on. See [Attack resolution](#attack-resolution) for **Off**. If several visible attackers are waiting, select the attacker as the defender's only target or drag the defense onto that attacker. A completed sheet defense clears the oldest matching public attack from the GM's helper. For a secret attack or a hidden attacker, the GM can use the helper directly.

### Write the parts

A plain text part can serve as a name or reminder. A modifier is a tag, its filters in brackets, a colon and an amount. It can end with its own [condition](#conditions). The name, filters and condition are optional.

```text
Name; TAG(filter)(filter): amount; TAG: amount IF condition
```

| Write | It changes |
|---|---|
| `DEF: +1` | Every active defense |
| `DEF(parry,block): +1` | Parry or Block |
| `DR(torso)(cut): 4` | Hits that are to the torso **and** cutting |
| `DR(torso)(cut,imp): 4` | Hits to the torso that are cutting or impaling |
| `ATK(melee,!"Kick"): -2` | Melee attacks except those named Kick |
| `CHECK(!defense): -2` | Every success roll except active defenses |

- **Commas mean “or.”** A second bracket means “and.” `!` always excludes. A part applies once per roll, however many of its filters match.
- **Plain words are keywords.** They must be on the list for that tag, such as `melee`, `torso` or `cut`.
- **Put names in quotes.** Use quotes for a weapon, attack mode, skill, spell, power or your own damage word, as in `ATK("Auto Pistol, 9mm"): +1` or `DR(!"silver"): 2`. A name can contain commas and brackets, but not a semicolon. Write a quotation mark inside it as `\"`.
- **A base name covers its specializations.** `SKILL("Guns"): +1` matches `Guns (Pistol)`, and `Guns/TL8 (Pistol)` with its tech level. `SKILL("Guns (Pistol)"): +1` matches only a skill written that way.
- **`self` requires the same combatant on both sides.** `CHECK(!self): -2` leaves out rolls the bearer makes against themselves. It works on every tag that involves two combatants, so not on `INIT` or `MOVE`.
- **“A or (B and C)” needs two parts** that do not overlap, such as `DR(skull): 1; DR(torso)(cut): 1`.

**Capitals do not matter** in tags, keywords, names, conditions or values in square brackets. There is one exception, so that notes stay notes. A tag that is not in capitals and has no brackets counts only when a sign, dice, `=`, `x`, `/`, `disabled` or a value in square brackets follows. `def: -4` is a modifier. `Move: 6`, `dr: 4` and `Skill: Karate` are notes. After `Recover:`, an attribute counts instead, alone or with a modifier, a timing or a condition. `recover: ht-1` is a roll, and `Recover: 1 per hour` is a note.

**Mistakes never apply.** A part that cannot be read stays as you typed it. Chat says why when the effect is added, and the Effect Builder shows the same explanation.

| Mistake | Problem |
|---|---|
| `ATK(mele): +2` | Unknown keyword. Quote it if it is a name. |
| `ATK(melee: +2`, `ATK(melee,): +2` | A bracket is missing, or a filter is empty. |
| `ATK(melee): +2 torso`, `DR: 4/2`, `DEF: /2 +1` | Nothing may follow the amount except rounding or a condition. |
| `ATK: 1d`, `MOVE: =DX-` | The tag takes no dice, or the formula is not complete. |
| `DEF: [ST+2]` | This [value in square brackets](#sheet-scores-and-formulas) cannot be worked out. |
| `REACH(spell): +2 "Staff"` | A name goes in the brackets, as in `REACH(spell,"Staff"): +2`. |
| `COST: 5 Power Stone` | The name of a resource needs quotes. |
| `DEF: -4 IF Phisical Stun` | Unknown condition. Use [`CUSTOM`](#checks-you-can-use) to look for your own labels. |

### Amounts and order

| Write | Meaning | Example |
|---|---|---|
| `+2`, `-1` | Add a bonus or penalty. A positive number can omit the plus sign. | `HT(death): +2` |
| `1d`, `2d+1` | Roll six-sided dice. `1d` means `1d6`. | `DMG(burn): 1d` |
| `+1 per die`, `+1 per 2 dice` | Count the weapon's own dice. Only `DMG` takes this. Part of a group of dice does not count. | `DMG("Broadsword"): +1 per die` |
| `+2 or +1 per die` | Use the better amount for this roll | `DMG(melee): +2 or +1 per die` |
| `x2`, `/2` | Multiply or divide by a positive number. Decimals work. | `MOVE: /1.5` |
| `=1`, `=DX-5` | Replace the starting value with a number or expression. | `MOVE: =1` |
| `[up]`, `[down]`, `[nearest]` | Choose how to round. The default is down, or up for `DMGRED`. | `DEF(dodge): /2 [up]` |
| `disabled` | Stop a matching roll before dice are thrown. | `DEF: disabled` |

A printed minus sign, dash or `×` in an amount works like `-` and `x`. Use a separate part for each operation. Matching bonuses and penalties add together, and so do numbers in a row, as in `ATK: [MOS] +2`. Multipliers and divisors combine.

- **Rolls and Move** use the lowest matching `=` value, then multiply or divide, then add modifiers. For Dodge 9, `DEF(dodge): /2 [up]; DEF(dodge): +1` gives 6.
- **Damage and injury** add numbers and dice before multiplying at each stage. `VULN` and `DMGRED` have their own rules below.

### Sheet scores and formulas

Use **`=` for a value that follows the sheet**. For a Stealth roll at its DX-based default, `SKILL("Stealth"): =DX-5` gives 8 at DX 13. This requires a Stealth entry on the sheet. Remove it when the character learns Stealth.

A formula can use numbers, parentheses, `+`, `-`, `*`, `/`, and the sheet values `ST`, `DX`, `IQ`, `HT`, `Will`, `Per`, `HP`, `FP`, `Basic Speed` and `Basic Move`. You can also use a skill, spell, power or other ability by name. Use double quotes around a name such as `"Guns (Pistol)"`. If several entries share a name, the highest level wins. A formula on `@ATK` or `@DEF` reads the combatant making the roll.

Use **square brackets for a value fixed when applied**. For a custom protective ability that grants 1 DR per 5 points of the caster's Will, `Ward; DR: [WILL/5]` becomes `Ward; DR: 2` at Will 13. Later changes to Will leave that DR unchanged.

| Write | Value used when applied |
|---|---|
| `[ST]`, `[DX]`, `[IQ]`, `[HT]`, `[WILL]`, `[PER]` | The source's score |
| `[HP]`, `[FP]`, `[SPEED]`, `[MOVE]` | Full HP, full FP, Basic Speed or Basic Move. Fractions are dropped. |
| `[-HT]`, `[HT5]` | Negative HT, or HT capped at 5 |
| `[ST/5]`, `[ST^/5]`, `[HP*2]` | Divide and round down, divide and round up, or multiply |
| `{_([ST]+[HT])/2_}` | Average ST and HT and drop the fraction. Omit spaces. |

The **source** is the combatant applying the effect. From the GM's Effects window, this is normally the active combatant. With no source, the ruleset uses the bearer. Apply the effect to a combatant to substitute scores. Editing an existing CT label or dropping a global effect on the CT skips this step.

## Rolls and Move

For a GURPS success roll, a bonus raises the effective target number. You still roll 3d6. An attribute effect leaves the underlying sheet score, derived statistics and weapon damage unchanged.

All tags in this table accept a number, `x`, `/` or `=`. All except `INIT`, `MOVE` and `REACH` also accept `disabled`.

| Tag | What it changes | Useful filters |
|---|---|---|
| `ST`, `DX`, `IQ`, `HT`, `WILL`, `PER` | Rolls against that attribute | [Injury roll](#injury-rolls) or relevant hit location |
| `CHECK` | Attribute and ability checks, attacks, active defenses and injury rolls | `attribute`, `skill`, `spell`, `power`, `other`, `attack`, `defense`, `resistance` for the opposing roll in a **Resistance** contest, or a filter supplied by the roll, such as `dx` or `parry`. See [DX and IQ](#which-tag-should-i-use-for-a-dx-penalty). |
| `SKILL` | Skills, relative skill rolls and NPC Abilities | Name, governing attribute, `ability` for the NPC list |
| `SPELL`, `POWER`, `OTHER` | The corresponding PC ability rolls | Name or governing attribute |
| `ATK`, `@ATK` | Attacks | `melee`, `ranged`, weapon name or attack mode |
| `DEF`, `@DEF` | Active defenses | `dodge`, `parry`, `block` or weapon parry details |
| `REACT` | Reaction roll total | `reaction` |
| `INIT` | Initiative bonus when using random initiative | `initiative` |
| `MOVE` | Current Move shown on the sheet and CT | `move` |
| `REACH` | The bearer's [Reach](#reach) | `melee`, `attribute`, `skill`, `spell`, `power`, `other`, `ability`, `tech`, an attribute such as `iq`, or the name of an ability |

### Which tag should I use for a DX penalty?

| To penalize | Write |
|---|---|
| Direct DX rolls only | `DX: -2` |
| DX-based skills only | `SKILL(dx): -2` |
| Direct DX rolls, and abilities and attacks based on DX, as in the Grappled button | `CHECK(dx): -4` |
| The same, plus every other attack | `CHECK(dx,attack): -2` |
| Everything that depends on DX or IQ, as in the Shock button | `CHECK(dx,iq,will,per,ability,!resistance,!recovery): -1` |

Combining `DX: -2` and `CHECK(dx): -2` would give −4 on a direct DX roll.

| Keyword | What it matches in `CHECK` |
|---|---|
| `dx` | DX rolls, and abilities and attacks based on DX |
| `iq` | IQ rolls, and abilities and attacks based on IQ |
| `will`, `per` | Will or Per rolls, and abilities and attacks based on them. `iq` does not include them. |
| `attack` | All attacks |
| `tech` | All techniques |
| `ability` | All NPC Abilities. Their sheet does not record an attribute, so `dx` and `iq` do not include them. |

A PC's technique counts as the attribute of the skill it is based on, so `dx` includes Feint (Karate). If it has several defaults, the best one decides. A technique with no usable default matches only `tech`.

An attack counts as the attribute of the skill named in its **Skill** field. If the field lists several, the one giving the best level decides. The attack counts as DX when the field is empty, its skill is not on the sheet or the skill has no attribute, as with NPC Abilities. For attacks alone, write `CHECK(dx)(attack): -2`.

Rolls to resist or recover count unless you add `!resistance,!recovery`.

### Weapon parries and disabled rolls

For **weapon parries**, roll from the weapon to supply its name, mode, skill and any `fencing` (F) or `unbalanced` (U) flag in its Parry field. The general Parry box supplies none of those details.

**`disabled` and `=0` behave differently.** `DEF: =0` still permits a roll. `DEF: disabled` prevents it. A disabled roll leaves the modifier stack and limited-use effects intact and triggers no consciousness check. If a defense is disabled, the pending attack stays in the CT so you can choose another defense or resolve it without one. `CHECK: disabled` leaves [injury rolls](#injury-rolls), reactions and damage alone.

### Reach

`REACH` changes how far the bearer reaches. A wizard with a two-yard quarterstaff can measure spells from its far end (B240):

```text
Staff; REACH(spell): +2
```

With Reach C and a spell set to [-1/Yard](#add-a-range-modifier), a target 10 yards away then gives -8 instead of -10. Skills and powers still take -10.

| Write | It changes |
|---|---|
| `REACH: +2` | Every ability roll set to -1/Yard, the reach circle around the token and the Reach tooltip |
| `REACH(spell): +2` | Spells only |
| `REACH("Hypnotism"): +2` | Hypnotism only |
| `REACH(spell,"Staff"): +2` | Every spell, and any ability named Staff. It does not check for a staff in hand. |
| `REACH(melee): +1` | Only the circle and the tooltip |

- Reach never drops below 0. An amount can also be `x2`, `/2` or `=3`.
- The Reach field keeps the value you typed. Hover over it to see the longest Reach after effects.
- A roll uses up a limited `REACH` effect, or charges its `on use` cost, only when `REACH` changes the range modifier. [One roll for all targets](#make-one-roll-for-all-targets) uses it up once and helps with every target.
- A roll at a selected target counts `REACH` effects aimed at that target. Other effects aimed at one target, such as a targeted `SPELL: +1`, count only in a Contest or when you drop the roll on that target. One roll for all targets counts neither.
- Melee attacks do not check distance, and the Speed/Range Table does not use Reach, so `REACH` changes neither.

### Attack resolution

Under **Options → Per User - Settings**, the GM and each player set **GURPS: Automate Active Defense Rolls** independently. The choices are **Prompt** and **Off**. Defense prompts work even when automatic attack resolution is off.

- **GM** — **Prompt** opens the defense helper under the defender in the Combat Tracker. **Off** (default) shows nothing there. A defense rolled from a PC's sheet answers the latest attack on that PC, or the latest from the selected target. One the GM rolls from an NPC's sheet does the same while automatic attack resolution covers the attacker. Attacks still undefended when a turn ends are closed without a result, along with any prompt a player still has open for them.
- **Player** — **Prompt** opens the defense chooser for public attacks against a PC you control. **Off** (default) leaves you free to roll from the sheet. Secret attacks and hidden combatants stay with the GM.

While **GURPS: Automate Attack Resolution** covers the attacker and an attack allows a defense, chat says who can respond and to what. The sender line reads **Orc ► Knight**, followed by "[DEFENSE]" and "May defend against Orc: Sword (Swung)". The GM and the PC's player see it. Only the GM sees it for NPCs, secret attacks and hidden combatants. With the GM's setting **Off**, private attacks get no message.

Click **Dodge**, **Block** or **Parry** to roll immediately. The GM's helper and the player's prompt show the same scores, after the effects on both combatants. A defense the character does not have, or that an effect disables, is not shown. Below the buttons, each available melee weapon mode with a valid parry shows its name, adjusted score and parry icon. Click the icon to roll that mode. Weapons linked to inventory appear only while equipped. Manually entered weapons without an inventory link work as they do in the GM's Combat Tracker. Scroll to see more than six modes.

Click **No Defense** in the player's prompt or the Combat Tracker to make no defense. Every potential hit lands. With automatic resolution on, the attack summary says "Not defended" and a damage prompt follows as for a failed defense. **Discard** in the Combat Tracker removes the entry without an outcome.

The roll applies to the attack shown in the prompt, even if you have another attacker targeted. Choose **Later** or close the window to leave the attack pending without rolling. You can still defend from the sheet, or the GM can use the Combat Tracker. Contests and defenses appear one at a time.

Under **Options → Combat**, the GM sets **GURPS: Automate Attack Resolution** to **All**, **PCs Only**, **NPCs Only** or **Off** (default). The choice applies to the attacker. For example, **PCs Only** resolves attacks made by PCs against any defender. The host matches each eligible attack to its defense result. Narrowing the setting leaves excluded defenses available for manual resolution in the Combat Tracker.

Each attack resolved automatically adds a summary to chat. It works with defenses from the prompt, character sheet or GM helper. **Chat: Show results to players** decides who sees the summary. The same option covers contest and injury roll summaries.

| Setting | Who sees the summary |
|---|---|
| **On** (default) | Everyone. |
| **Friendly** | Everyone if at least one combatant is friendly. Otherwise only the GM. |
| **Friendly (Only)** | Attacks: the same as **Friendly**. Contests: everyone if both sides are friendly. If only one side is, the GM sees the full summary and players see the outcome. Injury rolls: everyone if the injured combatant is friendly. Otherwise only the GM. |
| **Off** | Only the GM. |

For such a contest, players see the friendly side's roll and outcome. If an enemy Mage uses Mind Control on the Knight, the sender line reads **Mage ► Knight** and chat shows

```text
[RESISTANCE]
WILL vs Mage
[ Resisted! ]
```

The last line is **[ Success! ]**, **[ Failure! ]**, **[ Tie! ]** or **[ Resisted! ]**. It never names the enemy's ability or gives a margin. When the friendly side starts the contest, the second line names what they used, and **[ Resisted! ]** means the enemy resisted. If an enemy fails the opening roll of a Resistance contest, players see nothing, because there was nothing to resist.

Secret rolls, dice tower rolls and results involving hidden combatants stay with the GM under every setting. With **Chat: Show GM rolls** off, so do NPC injury roll summaries. **Chat: Show results to players** changes chat only. Players still get their defense and damage prompts, but a restricted defense prompt leaves out the hit count.

Turning **Chat: Show GM rolls** off hides the GM's dice. Ordinary attacks still trigger eligible defense and damage prompts. When the GM applies the injury, the player can still receive death and knockdown prompts. Shared attack and contest summaries can still show the margin. Restrict **Chat: Show results to players** if you want to keep those margins private.

For example, if the Knight parries the Orc's attack by 2, chat shows

```text
Orc ► Knight
[ATTACK] Broadsword
[DEFENSE] Parry — Success by 2
[ Defended! ]
```

The **[DEFENSE]** line shows the defense type and margin, including success by zero. The last line shows the attack outcome. A miss shows its margin, such as `[ Failure! ] by 3`. Misses and single critical hits resolve immediately without a defense line. Other attacks wait for a defense. **Later** leaves the attack open. Clearing it posts no outcome.

With automation on, a player can roll Dodge, Block, Parry or a weapon parry from their sheet. The GM receives the dice and modified defense score and the ruleset resolves the matching attack. If several opponents have attacked you, target the attacker you are defending against. The oldest pending attack from that opponent is used while the GM's **Automate Active Defense Rolls** is on **Prompt**, and the latest while it is **Off**.

A successful defense against a single hit produces **[ Defended! ]**. A failed defense produces **[ Hit! ]** for an ordinary attack. With automatic attack resolution off, sheet defenses simply close their matching entries.

### Rapid-fire defenses

With **GURPS: Automate Attack Resolution** enabled under **Options → Combat**, the ruleset calculates remaining hits for every active defense. It applies the Dodge calculation from the Basic Set, p. 375, to Block, Parry and weapon parries as a house rule. The GM decides which defenses are allowed.

A success avoids one hit plus the margin of success. A critical defense avoids every hit eligible for defense. On a critical burst, the first hit always lands. A failed defense leaves all hits in place.

For example, with five potential hits, a roll of 9 against Dodge 11 avoids three hits. Chat shows

```text
Orc ► Knight
[ATTACK] Assault Rifle (Burst) [5 hits]
[DEFENSE] Dodge — Success by 2
[ Hit! ] 2 of 5 hit, 3 avoided
```

A roll of 7 against Dodge 11 avoids all five ordinary hits and produces `[ Defended! ] All 5 hits avoided`.

### Damage rolls

The GM and each player set **GURPS: Automate Damage Rolls** independently under **Options → Per User - Settings**. The GM's **GURPS: Automate Attack Resolution** setting must include the attacker. Damage rolls work independently of defense prompts and final chat summaries.

| Setting | When one or more hits remain |
|---|---|
| **On** (temporarily unavailable) | Roll damage immediately for each remaining hit against the original defender. |
| **Prompt** | Show the attacker the hit count, combatants, weapon mode and damage per hit. Choose whether to roll damage. |
| **Off** (default) | Roll damage manually. |

- **GM** — NPCs and PCs without an active player use the GM's preference. **Prompt** adds a row under the attacker in the Combat Tracker. Choose **Roll damage** or use the top-right clear button to dismiss that hit without rolling. Private attacks keep their damage rolls private.
- **Player** — A public attack by a PC you control uses your preference. **Prompt** opens a dialog. Secret attacks and hidden combatants require manual damage for player-controlled attackers.

Existing player defense and damage prompts carry over as **Prompt**. Switching away from **Prompt** closes pending dialogs without rolling. **On** applies to new results.

Both **On** and **Roll damage** roll each damage component separately for each hit. Two hits from a weapon with two damage components produce four rolls. The original defender receives the results even if you change targets. The GM reviews damage in the Combat Tracker before applying injury.

In the player dialog, choose **Skip** or close the prompt to roll nothing. Use the weapon's damage field manually for special cases such as half damage or a critical hit that changes the damage roll.

Both combatants must be on the tracker and the attack must use an available weapon mode with rollable damage. Misses and fully defended attacks trigger no damage rolls or prompts. If the weapon or combatants change, roll manually if needed.

## Damage and injury

**Damage** is the amount rolled for a hit. **Injury** is what the target suffers after Damage Resistance (DR) and wounding modifiers. Choose a tag by where the change belongs in that calculation.

| Tag | Put it on | What it does | Amount |
|---|---|---|---|
| `DMG` | Attacker | Changes each matching part of a damage roll | Number, dice, `x`, `/` or `disabled` |
| `@DMG` | Recipient | Changes incoming damage before DR | Number, dice, `x` or `/` |
| `DR` | Recipient | Adds to or subtracts from DR | Number |
| `IMMUNE` | Recipient | Prevents injury from matching damage types | Filters only |
| `VULN` | Recipient | Multiplies the damage that penetrates DR, before wounding | `x2` or `2` for double |
| `DMGRED` | Recipient | Divides injury after vulnerability and wounding, rounding up, with a minimum of 1 for positive injury | `/2` or `2` for half |
| `INJ`, `@INJ` | Attacker, recipient respectively | Adjusts positive injury before location caps | Number, dice, `x` or `/` |

Only the highest matching `VULN` and the highest matching `DMGRED` apply. Both need a value above 1, so `VULN: /2` does nothing. `INJ` and `@INJ` cannot create injury when DR stops the hit. Blunt trauma through flexible armor counts as injury for `INJ`, `@INJ` and `DMGRED`, but `VULN` does not multiply it. Vulnerability and wounding are rounded once, together. `[up]` or `[nearest]` on `VULN` changes that rounding.

### A cutting hit to the torso

A sword inflicts 10 cutting damage to the torso. DR 4 stops 4 points. The remaining 6 become 9 injury after the ×1.5 cutting modifier. Consider each of these effects separately.

| Effect on the defender | Result |
|---|---|
| `Armor; DR(torso): 2` | DR rises to 6. The remaining 4 become 6 injury. |
| `Injury Tolerance (Damage Reduction); DMGRED: /2` | The original 9 injury halves to 5 after rounding up. |
| `Vulnerability (Cutting); VULN(cut): x2` | The remaining 6 double to 12 and become 18 injury. |

### Damage filters

- `DMG` can match `melee`, `ranged`, a weapon name, a mode or a damage type. A standalone Damage step has no weapon category. Use its roll name or damage type instead.
- `@DMG`, `DR`, `VULN`, `DMGRED`, `INJ` and `@INJ` also accept hit locations. Use `eye`, `skull`, `face`, `neck`, `torso`, `vitals`, `groin`, `arm`, `hand`, `leg` or `foot`. For a hit that must match both a location and a damage type, use two brackets, as in `DR(torso)(cut): 4`. `DR(torso,cut): 4` covers every torso hit and every cut. Fatigue damage ignores hit location (B398), so it always counts as `torso`.
- For damage immunity, specify the type, as in `IMMUNE(tox)`. This tag takes no amount, and its colon is optional after brackets. See [Damage types](#damage-types) for the full list. Piercing sizes are distinct. To cover all four, use `IMMUNE(pi-,pi,pi+,pi++)`.
- With only exclusions, `IMMUNE` covers damage alone. `IMMUNE(!"silver")` stops every damage type except silver, and leaves shock, injury checks and conditions as they are.
- Avoid an empty `IMMUNE:` unless you intend broad immunity. It matches every damage type and can also suppress shock and injury checks. See [injury rolls](#injury-rolls) for narrower choices.

**Adding dice versus dealing damage.** `DMG(burn): 1d` adds a die only to damage already marked `burn`. To deal a separate die of burning damage, enter `1d burn` in a **Damage** step. `DMG(cut): disabled` suppresses only the cutting parts of a roll. It leaves damage from `TAKEDMG` alone.

### Damage types

All of these work in weapon damage, **Damage** steps, `TAKEDMG` and the filters above. A hit needs one of the types in the first table. Damage, but not a filter, also takes the full words, as in `1d crushing` or `2d large piercing`.

| Keyword | Damage | What the ruleset does |
|---|---|---|
| `cr`, `cut`, `imp` | Crushing, cutting, impaling | HP injury with the wounding modifier for the location. `cr` can cause knockback, and so can `cut` when DR stops it. |
| `pi-`, `pi`, `pi+`, `pi++` | Small, normal, large and huge piercing | HP injury with the wounding modifier for the size and location. |
| `burn` | Burning | HP injury. Add **On Fire** yourself if the target catches fire (B434). |
| `cor` | Corrosion | HP injury. Lower the target's DR yourself by 1 for each 5 points of basic damage (B379), as in `DR(torso): -2`. |
| `tox` | Toxic | HP injury. |
| `fat` | Fatigue | FP loss. |
| `con` | Control | Adds Control Points in the CT. |
| `aff` | Affliction | No injury. Make the HT roll to resist yourself (B269). |

Add these after a type, as in `2d cr dkb`.

| Keyword | Modifier | What the ruleset does |
|---|---|---|
| `dkb`, `nkb` | Double or no knockback | Doubles or removes knockback. |
| `dbt`, `nbt` | Double or no blunt trauma | Changes or removes blunt trauma through flexible armor. |
| `inc` | Incendiary | Adds 1 point of burning damage, which ignores the hit's armor divisor (B381, B433). `DR(burn)`, `VULN(burn)`, `IMMUNE(burn)`, `DMGRED(burn)`, `INJ(burn)` and `@INJ(burn)` affect that point alone. It always costs HP, even on a `fat` or `con` hit. |
| `ex`, `exp` | Explosion | Lifts the injury limit of Injury Tolerance (Diffuse). Work out damage to anyone nearby yourself (B414). Filters treat the two spellings as the same. |
| `frag` | Fragmentation | A label only. Roll the dice in brackets, as in `3d [2d] cr ex`, as a separate `2d cut` (B414). |
| `rad` | Radiation | `tox rad` causes no injury and `burn rad` burns as usual. Either way, the basic damage rolled is the dose in rads, which you track yourself (B105, B435). |
| `sur` | Surge | A label only. Electronics that lose over 1/3 of their HP roll against HT (B105). |

**A filter acts on the whole hit.** `IMMUNE(rad)` also stops the burning damage of `burn rad`. The extra point from `inc` is the exception, so `IMMUNE(pi)` still lets 1 point of a `pi inc` hit through and `DMGRED(pi)` does not reduce that point. An effect that matches both parts, such as `@INJ: 2`, still applies once.

## Costs, gains and direct damage

These parts act on the bearer by themselves instead of changing a roll. Write the amount, then what it affects, then when.

| Tag | What it does | Example |
|---|---|---|
| `COST` | Takes points from a pool | `COST: 1 fp` |
| `GAIN` | Adds points to a pool | `GAIN: 1 hp on start` |
| `TAKEDMG` | Deals damage, which then goes through DR, damage types and injury | `TAKEDMG: 1d-1 burn on start` |

The amount is a positive number, dice or a value such as `[IQ/2]`. A total with a fraction is rounded down, and a total of 0 or less does nothing.

### When they happen

| Write | When |
|---|---|
| `COST: 2 fp` or `COST: 2 fp on add` | Once, when the effect is added in the CT |
| `COST: 2 fp on use` | Each time the rest of the effect changes a real roll |
| `COST: 2 fp on start` | At the start of each of the bearer's turns |
| `COST: 2 fp on end` | At the end of each of the bearer's turns |
| `COST: 2 fp on expire` | When the duration runs out or the effect is used up |

| What you want | Write |
|---|---|
| Pay 1 FP for one better defense, with **One Roll** | `Extra Effort (Feverish Defense); DEF: +2; COST: 1 fp on use` |
| Pay 1 FP for every defense | `Guarded; DEF: +2; COST: 1 fp on use` |
| Pay to start, then every second | `Costly Shield; DR: 3; COST: 3 fp; COST: 1 fp on start` |
| Pay when it finishes | `Great Haste; COST: 5 fp on expire` |
| Regain 1 HP each second | `Regeneration (Very Fast); GAIN: 1 hp on start` |
| Burn each second, with −3 to DX | `On Fire; TAKEDMG: 1d-1 burn on start; CHECK(dx): -3` |
| Explode at the end | `Time Bomb; TAKEDMG: 6d cr ex on expire` |

- Editing, reactivating or removing an effect does not repeat or undo a cost or gain.
- Deleting an effect by hand, clearing the tracker or replacing it with another posture, cover or maneuver is not expiring.
- A switched-off effect does nothing, including `on start`, `on end` and `on expire`.
- **Skip One Use** is the third state of an effect's on/off button in the CT. An effect with `on start` or `on end` parts then misses those parts for one turn, does nothing else in the meantime and switches itself back on. Its duration still runs, and `on expire` still acts. An effect limited per turn or round has the same state once it is used up, so its `on start` and `on end` parts still act.
- With **Apply Each Once**, these parts stay on the tracker after the bonuses are spent, so `on expire` may never happen. The Effect Builder warns about this. Only a part with [brackets](#choose-which-rolls-count) is spent itself, by the first roll it counts.
- The bearer pays. A cost inside an effect cast on someone else charges that person, so keep the caster's cost off it.
- In the CT's **Global Effects** window, an effect belongs to everyone. `on start` and `on end` act on each combatant's own turn, and `on use` charges whoever used the effect. `on add` and `on expire` do nothing there, because the effect has no single bearer.
- When [`AFTER`](#start-a-second-effect-with-after) changes the effect over, the parts before it expire and the parts after it are added.

### Pools

`hp`, `fp` and `cp` are keywords. `cp` is Control Points, the CP field in the combat tracker. Any other pool is the quoted name of a resource on the PC sheet, such as `"Power Stone"`. NPC sheets have no resources.

Use `then` to name pools in order. `COST: 5 "Power Stone" then fp` empties the stone first and takes the rest from FP. `GAIN: 5 fp then "Power Stone"` fills FP first and stores the rest. The amount is one total for all the pools.

- **Limits.** A resource stops at its minimum and maximum. HP and FP stop at full, and the dead gain nothing. The last pool in a cost can take HP or FP below zero. A pool with another after it stops at 0. CP never go below 0 and have no maximum.
- **All or nothing.** All of an effect's costs with the same timing are paid, or none are. If they cannot all be paid, chat says so and gains with that timing are skipped. The rest of the effect still applies.
- **HP costs.** `COST: 1 hp` ignores DR and causes no Shock or knockdown roll. Reaching 0 HP or less has its usual results.

### Direct damage

Write the damage as you would on a weapon, including an armor divisor, as in `TAKEDMG: 1d(2) imp`. The hit waits in the CT like any other. The modifier box never changes it.

- **Damage type.** One is required. Put your own damage word in quotes, as in `TAKEDMG: 1d "silver"` or `TAKEDMG: 1d burn "holy"`. `DR("silver")`, `VULN("silver")` and `IMMUNE("silver")` then match it. On its own, such a word does ordinary HP damage with no wounding modifier. Even `"cut"` is a name. Only unquoted `cut` gives cutting damage.
- **Several hits.** Separate them with commas, as in `TAKEDMG: 1d cut, 1d burn on start`. Each one is rolled and resisted on its own.

`TAKEDMG: 1 fat on start` is a fatigue attack that DR and immunity can stop. `COST: 1 fp on start` is a loss that they cannot.

### Choose which rolls count

With `on use`, brackets name the rolls that count. The bearer's own matching roll is then enough, even if no other part changes it. It also spends a use of a [limited effect](#timing).

| Write | Happens when |
|---|---|
| `COST(defense): 1 fp on use` | The bearer makes any active defense |
| `COST(attack)(melee): 1 fp on use` | The bearer makes a melee attack |
| `COST(attack,!"Kick"): 1 fp on use` | The bearer makes any attack except Kick |
| `GAIN(parry): 1 "Focus" on use` | The bearer parries |

- They take the same keywords and names as `CHECK`, except `knockdown`, `consciousness` and `death`. Those three rolls never count, because losing HP can cause them.
- One roll charges once, even if several parts apply to it. A contest against three opponents is three rolls, or one with [One roll for all targets](#make-one-roll-for-all-targets).
- Previews and disabled rolls are free.
- Changes to Move, `DR`, `VULN`, `DMGRED`, `IMMUNE`, `@DMG`, `INJ` and `@INJ` do not count as a use.
- To limit the other timings, use a condition, as in `COST: 1 fp on start IF !Physical Stun`.

### Cost and Gain steps

An action's **Cost** and **Gain** steps change the same [pools](#pools) without an effect. Leave out the tag and write the amount and the pools, as in `3 fp` or `1d+1 hp`. See [Pay for a spell](#pay-for-a-spell) for an example.

- **Priority.** `5 "Powerstone1" then "Powerstone2" then fp` empties the first stone, then the second, and takes the rest from FP. **Pools** in the Add step window lists HP, FP, CP and the character's resources, and adds the one you pick in the right form.
- **Recipient.** **Self** changes the acting character's pools. **Targets** changes each target's own, with separate dice. CP belong to the grappled combatant, so spend them with a Cost on **Targets**.
- **Unpaid costs.** A cost that cannot be paid in full takes nothing, chat says so, and the later steps of that use are skipped. With several targets, the sequence continues if at least one pays. In a Contest, or with [Range](#add-a-range-modifier) on, only that target's steps stop, unless you make [one roll for all targets](#make-one-roll-for-all-targets). A cost ending in `fp` or `hp` can always be paid.
- **Gains** beyond the last pool's maximum are lost. A dead recipient gains nothing.
- **Not here.** Timings such as `on start`, `IF` conditions and brackets such as `[MOS]` work only in effects. Effects do not change Cost and Gain rolls. The modifier box adds to a Gain used alone and never to a Cost.
- With no target, the roll shows the amount and changes nothing.

## Recovery rolls

`RECOVER` ends an effect when the bearer makes a success roll. A success removes the whole effect and a failure leaves it on. The bearer then tries again on their next turn.

```text
Numbing Venom; RECOVER: HT-2; SKIPTURN
```

Name the attribute, then any modifier. Use `ST`, `DX`, `IQ`, `HT`, `Will` or `Per`. The modifier can be a [value in square brackets](#sheet-scores-and-formulas), as in `RECOVER: HT-[WILL/5]`. A condition can follow, as in `RECOVER: HT IF !Prone`. No roll is made while it is false.

| Write | When the bearer rolls |
|---|---|
| `RECOVER: HT` or `RECOVER: HT on end` | At the end of each of their turns |
| `RECOVER: HT on start` | At the start of each of their turns |

Two options decide who rolls, as for the other [injury rolls](#follow-up-settings-and-outcomes). **GURPS: Automate Injury Resolution** must include the bearer. **GURPS: Automate Recovery Rolls** is then **Prompt** or **Off** for the bearer's player, or for the GM. A bearer who is never asked to roll keeps the effect until you remove it, and `SKIPTURN` skips their turns as usual.

### Recover and skip a turn

`SKIPTURN` makes the tracker pass over the bearer. Together with `RECOVER`, the timing decides whether a success gives the turn back.

| Effect | What happens |
|---|---|
| `Numbing Venom; RECOVER: HT; SKIPTURN` | The bearer loses the turn, then rolls. After a success they act on their next turn. |
| `Numbing Venom; RECOVER: HT on start; SKIPTURN` | The tracker stops on the bearer and waits for the roll. On a success they take this turn. On a failure the tracker moves on by itself. |

With `on start`:

- The tracker waits for a player who has a prompt open or a check waiting. If the GM goes to the next combatant first, or discards the check, the bearer has not recovered and loses the turn. If the player answers a prompt later, a success still ends the effect.
- If another effect also skips the turn, the bearer is passed over as usual and the roll is made on the way.
- A bearer who fails one of several such rolls loses the turn, but still makes the others.
- If the effect's duration runs out as the bearer's turn starts, that turn is lost without a roll.
- If nobody else can act, failed rolls start one new round at most. The tracker then stays on the bearer, who has lost the turn, until the GM goes to the next combatant.

The Basic Set has stunned characters do nothing and roll at the end of their turn (B364), so the stun buttons use `on end`.

### Rules for recovery rolls

- **Shared rolls.** Effects with the same name and the same recovery roll share one roll, and a success removes them all, even one that is switched off or whose `IF` is not met. Effects with different names or modifiers have their own. The first part of an effect counts as its name, so start with one. Without a name, chat shows that part instead, and effects that start with the same `RECOVER` part share a roll.
- **Bonuses.** `HT(recovery): +1` helps with every recovery roll against HT. To help with one condition, use its name, as in `HT(nauseated): +2` or `IQ(stunned): +6`. Put your own effect names in quotes, as in `HT("Choking"): +2`. Such a name counts only on the roll to recover from that effect. To change a roll while the bearer has a condition, use `IF`, as in `CHECK: -2 IF Prone`. For the roll to stay conscious, use `HT(consciousness): +3`.
- **Who still rolls.** An Unconscious or Mortally Wounded combatant keeps rolling. A Dead or Destroyed one does not.
- **Private effects.** A recovery roll stays with the GM if every effect it can end is GM-only. If the tracker waits for the roll, players still see the turn announced, unless the bearer is hidden.
- **A success removes the effect outright.** That is not expiring, so parts with `on expire` do nothing and an [`AFTER`](#start-a-second-effect-with-after) does not take over. A `RECOVER` after `AFTER` starts working once the effect changes over.
- **Global Effects and vehicles.** `RECOVER` does nothing in the **Global Effects** window, because the effect has no single bearer, or on a vehicle.

## Conditions

`IF` checks the bearer and `IFT` checks the other participant. There are two ways to use them.

| Form | What it controls | Example |
|---|---|---|
| At the end of a part, without a colon | That part only | `ATK: +1 IFT CUSTOM(Undead)` |
| As its own part, with a colon | Every part after it | `IF: -1HP; Dead; SKIPTURN` |

With the second form, write the parts that always apply first. Another `IF:` or `IFT:` adds a requirement. A part with its own condition below an `IF:` needs both. To start an independent rule, use a separate effect.

`CUSTOM` only matches a part while its conditions hold. An unnamed effect such as `ATK: +2 IF Prone` shows a token icon only while the bearer is prone. Health conditions such as `IF Wounded` update the icon, and the Move and defenses shown, when injury or maximum HP changes. A separate name or another active part can keep the icon visible.

Use the full condition name, as in `IF: Cover (Heavy)`. Older spellings such as `Cover(Heavy)` and `!Cover(Heavy)` also work, and so do quotes, as in `CUSTOM("Undead")`. Chat and the Effect Builder report a condition they do not know. A part that ends with one never applies. In a separate `IF:` or `IFT:` it counts as false, or as true with `!`.

On `COST`, `GAIN`, `TAKEDMG` and `RECOVER`, the condition is checked at the moment the part would act. Use `IFT` on `COST`, `GAIN` and `TAKEDMG` only with `on use`, because the other timings have no second combatant. Do not use it on `RECOVER`, which never has one. Without a second combatant, a check with `!` counts as true and any other check as false.

The **Mental Stun (Will)** button builds this effect.

```text
Mental Stun; RECOVER: Will on end; SKIPTURN; DEF: -4 IF !Physical Stun
```

- `Mental Stun` names the condition.
- `RECOVER: Will on end` calls for a [recovery roll](#recovery-rolls) against Will at the end of each turn. The **Mental Stun** button uses IQ.
- `SKIPTURN` tells the CT to skip the bearer's turn. The recovery roll is still made.
- `DEF: -4 IF !Physical Stun` applies the defense penalty only while Physical Stun is absent. A combatant with both kinds of stun takes the penalty once and rolls to recover from each.

### Checks you can use

| Check | What it tests |
|---|---|
| `IF: Prone`, `IFT: Stunned` | A recognized condition or module effect, such as `Retreat`. `Stunned` matches either kind of stun. `All Out Attack` and `All Out Defense` each match all their variants, and `Crippled` matches `Crippled (Arm)`, `(Hand)`, `(Leg)` and `(Foot)`. |
| `IFT: CUSTOM(Undead)` | An active effect with a matching text part on the other combatant. Use `CUSTOM(...)` for your own labels. A trait on the sheet alone will not match. |
| `IF: Wounded` | Any HP injury. For a particular health status use `Healthy`, `Good`, `Fair` (below half HP), `Serious`, `Critical`, `Dead` or `Destroyed`. The last two also match active conditions of those names. |
| `IF: -0HP`, `IF: -2HP` | Current HP at or below zero, or at or below −2 times full HP. `-2xHP` also works. For full HP 12, `-2HP` starts at −24. |
| `IFT: FACTION(foe)` | CT faction. Use `friend`, `neutral` or `foe`. In an `IFT` check, use `ally` or `enemy` for a comparison with the bearer. |
| `IFT: NAME(Guard)` | The CT name contains “Guard”, ignoring case. |
| `IFT: RANGE(2)` | The centres of the tokens are at most 2 map distance units apart in a straight line, including any difference in height. Both tokens must be on a map with a measurable distance. Use a whole number. `RANGE(>5)` means more than 5, and `>=`, `<` and `=` also work. |
| `IF: RANGE(1,enemy)` | At least one enemy of the bearer is within 1 map distance unit. Use `friend`, `neutral`, `foe`, `ally` or `enemy`. With `IFT`, the distance and sides are measured from the other participant. `>` and the other signs have no effect in this form. |

Join checks with `AND` and `OR`, with spaces around them, and put `!` before a check to reverse it. `AND` is evaluated first. For example, `IFT: Prone OR Supine` matches either posture. To choose between alternatives, use `ELSEIF:` for another bearer check, `ELSEIFT:` for another check of the other participant, or `ELSE` for the fallback. Only the first matching branch applies.

For a character with **Higher Purpose (Slay Undead)**, the GM can mark qualifying opponents with an effect named `Undead`. Put the following effect on the character to give +1 to attacks against those opponents.

```text
Higher Purpose (Slay Undead); ATK: +1 IFT CUSTOM(Undead)
```

A condition can also control a plain name. With `Fragile (Unnatural); IF: -1HP; Dead; SKIPTURN`, the CT treats the bearer as dead and skips their turn at −1×HP or worse.

## Timing

Set timing on the effect record. Copying a line of text from another effect only copies its parts.

**Duration** uses one second per GURPS turn. For countdowns, choose whose turn to count. **Self** follows the source, **Target** follows the recipient and **Current Turn** uses the turn on which the effect was applied, or on which you chose it in the tracker, even when the turn order changes. Condition buttons and module effects use the recipient.

| Expiration | Behavior |
|---|---|
| **-STA**, **-END** | Count down at the start or end of the chosen turn. Expire at zero. A countdown added with zero duration becomes permanent. |
| **ENDNEXT** | Expire at the end of the chosen combatant's next turn. Choose it before applying the effect. The Combat Tracker then shows **-END** with the turns left. |
| **+STA**, **+END** | Increase the counter at the start or end of the bearer's turn. The counter never expires on its own. |
| **HR**, **DAY**, **PERM** | Hours, days and permanent effects do not count down in combat. |

The **Apply** setting controls how often the effect can be used. An effect can run out of uses before its duration ends.

- **All Rolls** applies whenever the effect matches.
- **One Action** or **One Roll** spends the effect on the next matching action or roll. All matching parts apply to that roll.
- **Apply Each Once** spends each matching part separately.
- **Once per turn**, **Once per round** and **Twice per round** limit uses within that interval.

You can also choose this setting [with a tag](#set-apply-with-a-tag) in the effect text.

A roll spends at most one use of each effect when it resolves. The first roll reserves the use, so a second roll made before those dice land gets nothing from the effect. A contest waiting for an answer keeps its reservation too. Previews, cancelled manual rolls and dismissed contests spend no uses and trigger no `on use` parts, and cancelling frees the reserved use for the next roll. In the CT damage window, limited-use effects are spent when you click **Apply**. Limited-use `@DMG` dice roll there for each affected hit. Other eligible `@DMG` dice can join the original damage roll.

### Set Apply with a tag

Fantasy Grounds tags choose the **Apply** setting from the effect text. Write one tag in capitals as the last part. They are most useful in an action's **Effect** step, which has no **Apply** button.

| Tag | Effect is used |
|---|---|
| `[ACTION]` | For one action |
| `[ROLL]` | For one roll |
| `[SINGLE]` | Once for each modifier in it |
| `[1/TN]` | Once per turn |
| `[1/RD]` | Once per round |
| `[2/RD]` | Twice per round |

For example, this effect adds +2 to the bearer's next defense roll and is then used up.

```text
Lucky; DEF: +2; [ROLL]
```

- Put a semicolon before the tag. Without it, the Effect Builder cannot read the part in front.
- The tag is read when you apply the effect from the Effects window or an **Effect** step, and is then removed from the text. Typed straight onto an effect in the CT, it does nothing.
- In the Effects window, use either the tag or the **Apply** button. Leave the button on **All Rolls** if you use a tag.
- `[1/TN]` starts again whenever any combatant's turn begins. `[1/RD]` and `[2/RD]` start again on the bearer's own turn.
- No other counts work. `[2/TN]` and `[3/RD]` stay in the text and limit nothing.

### Start a second effect with AFTER

Write `AFTER` as a separate part, in capitals. The parts after it do nothing until the effect expires or runs out of uses. The effect then drops everything up to and including `AFTER` and carries on with the rest. For example, a custom potion could give +3 to ST rolls, then −2 for 10 seconds.

```text
Battle Draught; ST: +3; AFTER: 10 end; Exhausted; ST: -2
```

| Write | How long the second effect lasts |
|---|---|
| `AFTER` | Until you remove it |
| `AFTER: 10` | 10 seconds, counting down at the start of the bearer's turns |
| `AFTER: 10 end` | 10 seconds, counting down at the end of the bearer's turns |
| `AFTER: endnext` | Until the end of the bearer's next turn |

Write the time in seconds, so 1 minute is `AFTER: 60`. Dice and other units do not work, and chat reports them. A [value in square brackets](#sheet-scores-and-formulas) does work, as in `AFTER: [HT] end`.

The second effect always uses **All Rolls**, whatever **Apply** was set to before. Its time counts down on the bearer's turns, even if the first effect followed someone else's. Removing the effect by hand removes both parts.

## Conditions and maneuvers

Use the condition buttons under **Posture**, **Health & Injury**, **Hazards** and **Other** to apply the supplied modifiers and timing. Typing `Prone` alone creates a label. The **Prone** button supplies the whole effect.

```text
Prone; ATK(melee): -4; DEF: -3; @ATK(ranged): -2; MOVE: =1
```

The prone fighter takes −4 on melee attacks and −3 on active defenses. Ranged attackers take −2 to hit the fighter. Move becomes 1.

**Replacement.** Adding a posture, cover level, maneuver or Mental Stun replaces the previous effect in the same group. The ruleset checks every plain name in the new effect, so `Knocked Down; Prone` replaces Kneeling. A name after [`AFTER`](#start-a-second-effect-with-after) counts only once the effect changes over, and a name below an `IF:` only while its condition holds. Editing a CT label in place skips replacement.

**Unconscious, Mortally Wounded, Dead and Destroyed** also remove Physical Stun and Mental Stun as they are added, and keep new stun away while they last. Adding stun never removes one of them.

| Group | Members |
|---|---|
| Posture | Crawling, Crouched, Kneeling, Prone, Seated, Supine |
| Cover | Very Light, Light, Medium, Heavy, Full |
| Mental Stun | Mental Stun, Mental Stun (Will) |
| Maneuver | All Out Attack, All Out Defense and Committed Attack variants |

**Repeated uses.** Adding an identical effect from the same source again does not make a second copy. If the new one lasts longer, the effect already on the tracker takes its duration. Add `STACK` as a separate part to allow duplicate copies. The ruleset removes that instruction as it adds the effect. For example, apply `Spell On; SPELL: -1; STACK` once per spell being maintained. Two copies give −2 to spell rolls. Aim, Deceptive Attack and manual Shock also use `STACK`.

### Using the GURPS 4e Effects module

The ruleset does not add effects to the Custom list. Load the **GURPS 4e Effects** module in the campaign to see these under **Effects → Custom**.

| Effect | What the ruleset handles |
|---|---|
| Aim | Each copy adds +1 to ranged attacks. Add copies for the allowed Acc and extra aiming bonuses. Remove them when aim ends. |
| Deceptive Attack | Each copy gives −2 to the bearer's next melee attack and −1 to the next defense against the bearer, until the end of the turn. If nobody defends, remove the effect before the next attack. |
| All Out Attack | All variants disable defenses. Determined adds +4 melee or +1 ranged. Strong adds +2 melee damage, or +1 per die if better (B365). Make the second attack for Double yourself. |
| All Out Defense | All variants disable attacks. Dodge, Parry and Block give +2 to the chosen defense. Roll the second defense for Double yourself. |
| Committed Attack | Determined adds +2 to melee attacks. Strong adds +1 melee damage, or +1 per two full dice if better (B575). Both give −2 to defenses. |
| Extra Effort | Each costs 1 FP when used (B357). An unused one ends with the bearer's turn at no cost. Feverish Defense adds +2 to one defense. Mighty Blow adds +2 to one melee damage roll, or +1 per die if better. Flurry of Blows halves the Rapid Strike penalty, giving −3 to two melee attacks at 1 FP each. Do not enter the −6 as well. Edit the −3 if Weapon Master or Trained by a Master already halves the penalty. Flurry of Blows and Mighty Blow cannot be combined. |
| Retreat | +3 Dodge, +1 Block and +1 Parry for one defense. An unused one ends with the bearer's turn. Add it again for each further defense against the same attacker (B377). Weapon parries with fencing, Boxing, Judo or Karate get another +2. |
| Cover | The four partial cover effects penalize incoming ranged attacks by −1 through −4. Full disables all attacks against the bearer, including melee. These levels are a [house rule](SOFTWARE_SPECIFICATION.md#house-rules). |
| Supine | Uses the Prone modifiers |
| Bound, Crippled, Disarmed, Flying, Reloading, Surrendered, Unready | Reminders without roll modifiers. Rename Crippled to `Crippled (Arm)`, `Crippled (Hand)`, `Crippled (Leg)` or `Crippled (Foot)` to show an arm or leg icon on the token. |

The Strong attacks and Mighty Blow raise only crushing, cutting and impaling melee damage, so a force sword gets no bonus. Damage with no type, such as `3d`, gets none either, so write `3d cut`. A weapon that does one of these types without using ST still gets it, so remove the effect for that roll.

The names matter. Condition checks, replacement and token icons look for them, so keep the name when you write your own version of one.

## Injury rolls

Use a filter to change just one follow-up roll. `HT: +1` affects every HT roll, while `Hard to Kill 1; HT(death): +1` affects death checks alone. `CHECK` can also use the filters below. These rolls ignore `disabled`.

| Roll | Attribute | Filter | How to prevent it |
|---|---|---|---|
| Knockdown and stunning | `HT` | `knockdown` or the wound location | `IMMUNE(knockdown)` |
| Stay conscious | `HT` | `consciousness` | `IMMUNE(consciousness)` or `IMMUNE(unconscious)` |
| Death | `HT` | `death` | `IMMUNE(death)` or `IMMUNE(dead)` |
| Recover from Physical Stun | `HT` | `stunned`, `physical stun` or `recovery` | Prevent the condition with `IMMUNE(physical stun)` |
| Recover from Mental Stun | `IQ` or `WILL` | `stunned`, `mental stun` or `recovery` | Prevent the condition with `IMMUNE(mental stun)` |
| Recover from another effect | The one after [`RECOVER`](#recovery-rolls) | The name of the condition, your own name in quotes, or `recovery` | Prevent the effect with `IMMUNE` and its name |

`IMMUNE` can block a named effect as it is added, or as it takes over at `AFTER`. A condition can be written with or without quotes, and your own effect names need them, as in `IMMUNE(shock,"Poison Cloud")`. `IMMUNE(stunned)` blocks both kinds of stun. `IMMUNE(unconscious)` also blocks Unconscious after a failed knockdown roll. `IMMUNE(prone)` and `IMMUNE(kneeling)` leave the posture as it is, and with `IMMUNE(mortally wounded)` a death roll failed by 1 or 2 is survived. Death immunity prevents the automatic Dead condition at −5×HP. Destruction at −10×HP requires separate `IMMUNE(destroyed)` protection.

These examples cover the indicated parts of GURPS advantages. Check what the sheet already includes before adding them.

| Effect | What it covers |
|---|---|
| `High Pain Threshold; HT(knockdown): +3; IMMUNE(shock)` | +3 to knockdown and stunning rolls, and no Shock effect |
| `Hard to Subdue 1; HT(consciousness): +1` | +1 to stay conscious |
| `Combat Reflexes; DEF: +1; IQ(stunned): +6` | +1 to active defenses and +6 to IQ rolls to recover from mental stun |

### Automatic conditions

The GM option **GURPS: Apply Automatic Conditions**, under **Options → Combat**, is on by default. Check the CT before adding any of these by hand.

| When | What the ruleset adds |
|---|---|
| HP injury | Shock through the end of the next turn. For a −2 penalty the text is `Shock; CHECK(dx,iq,will,per,ability,!resistance,!recovery): -2`. Automatic shock combines with existing shock up to −4. Manual copies have no cap. |
| Below one-third FP | `Fatigued; ST: /2 [up]` |
| Below one-third HP or FP | `Half Move & Dodge; MOVE: /2 [up]; DEF(dodge): /2 [up]`. Crossing both thresholds gives one effect. |
| At or below −5×HP or −10×HP | `Dead` or `Destroyed` respectively, each with `SKIPTURN; MOVE: =0; ATK: disabled; DEF: disabled; IMMUNE(stunned)` |

**What Shock, Tipsy and Drunk affect.** They lower DX, IQ, Will and Per rolls, skills, techniques and attacks based on any of these, and NPC Abilities. An attack based on ST or HT takes no penalty. Active defenses and the opposing roll in a **Resistance** contest take no penalty (B421), and neither do recovery rolls. Two cases need the modifier box:

- Add the penalty back yourself for a Fright Check, or when a character resists something without a **Contest** step. The ruleset cannot tell those from other rolls against the same attribute.
- NPC Abilities do not record an attribute, so all of them take the penalty. Add it back for the few based on HT, such as Running.

**What Unconscious, Mortally Wounded, Dead and Destroyed do.** They skip the bearer's turn, set Move to 0 and stop attacks and active defenses (B374, B423). They also end stun and keep it away. Injury rolls still work, and so do [recovery rolls](#recovery-rolls) from other effects while the combatant lives. When the ruleset adds one of these, it also adds Prone unless the combatant is already Prone or Supine.

**What On Fire affects.** On Fire gives −3 to DX rolls and to abilities and attacks based on DX, and On Fire (Partial) gives −2 (B434). Active defenses take no penalty. Add the −3 back when the character rolls to put out the fire, and the −2 when a partial fire cannot harm them.

Recovery clears the effects tied to those HP and FP thresholds. A Dead effect from a failed death roll remains until removed. The CT also uses death markers and skip options for unconscious and mortally wounded combatants. Further injury can still require death rolls for them.

**Fatigue below 0 FP.** With **GURPS: Fatigue Below 0 FP Costs HP** on under **Options → House Rules**, each FP lost at 0 FP or below also costs 1 HP, and FP stop at −1×FP (B426). It is off by default. The damage window shows both losses before you apply the hit.

### Follow-up settings and outcomes

**GURPS: Automate Injury Resolution**, under **Options → Combat**, applies to the injured character. Choose **All**, **PCs Only**, **NPCs Only** or **Off** (default) independently of automatic conditions.

Under **Per User - Settings**, choose a mode separately for death, knockdown, recovery and consciousness. The active player's settings apply to their PCs. The GM's settings apply to everyone else.

| Mode | What happens |
|---|---|
| **On** (temporarily unavailable) | Rolls automatically. Major groin wounds still wait for someone to roll, because the -5 applies only to males. |
| **Prompt** | The GM's combat tracker focuses the injury section. The active player sees eligible public checks only in the roll dialog. Private rolls stay with the GM. Groin checks get no dialog, but the player can roll them from the sheet. |
| **Off** (default) | For a connected player's PC, the check waits in the GM's combat tracker with no dialog, even if the GM's own setting is Off. For everyone else, it skips the check entirely. |

**When a player's setting is Off.** A chat message tells the GM and the player which check is waiting. The GM can roll it or discard it. The player rolls the named attribute from the sheet, which settles the check and clears it from the GM's tracker. Nothing appears in the player's own combat tracker.

Death checks are listed first. If the PC dies, their other checks are cleared. A [recovery](#recovery-rolls) check does not wait forever. One from the end of a turn is cleared when that PC's own next turn starts. One from the start of a turn is cleared when that turn ends, or at the PC's next turn if this one was skipped or a failed recovery roll passed it. A new check for the same recovery replaces the old one. The effect stays, and the PC rolls again as usual. Other checks wait until someone rolls or discards them.

An action never waits for the consciousness check, which follows the action as it does with **After Action**.

**Rolling from the sheet.** While an injury check is waiting, clicking the matching attribute on the PC's or NPC's sheet makes that check, with its own modifier. So does an action's **Roll** step or a sequence that opens with that attribute. The sequence doesn't start, and chat asks you to run it again. This works for the GM and the player, with **Off** or **Prompt**. If several checks are waiting, a death check goes first, then knockdown, then the oldest of the rest. A waiting contest comes after them. With nothing waiting for that attribute, it's an ordinary roll.

To roll HT for something else while a check is waiting, such as resisting poison, resolve the check first or have the GM roll from the party sheet.

**Groin wounds.** Chat shows "Must roll HT (-5 if male) to avoid Knockdown and Stunning". Rolling HT from the sheet makes the check without the -5, so enter -5 in the modifier box first if it applies. The GM can also use **Roll** or **Roll -5** in the Combat Tracker.

**Dropping an attribute.** To choose a particular check, the GM can drag the attribute from the PC's sheet onto any waiting injury check in the tracker. This makes the same roll as **Roll**, with the check's own modifier. Dropping the wrong attribute only shows a reminder.

With **Prompt**, choose **Roll 3d6** to roll now. Choosing **Let GM roll** or closing the dialog leaves the check pending in the GM's tracker. An action waiting for a consciousness check stays on hold until the check is resolved or removed.

Each completed check adds a **bold summary** after the dice message. For example, a death roll of 7 against HT 11 shows **[DEATH ROLL]**, **[ Success! ] by 4** and **Survives!** on separate lines. Private summaries stay with the GM. **Chat: Show results to players** decides who sees the rest.

- **Consciousness.** At 0 HP or less, eligible combatants get `Consciousness Roll` at turn start. An ability, attack or defense roll, a voluntary posture change or token movement can trigger it. Doing nothing needs no roll. **GURPS: Roll for Consciousness**, under **Options → House Rules**, defaults to **Before Action**. Failure cancels the waiting action, or puts a moved token back where it stood at the start of the turn. **After Action** lets the action finish first.
- **Knockdown.** A failure normally causes Physical Stun and a fall. Chat also says that the combatant drops anything held, but no Disarmed effect is added. A critical failure or failure by 5 or more causes unconsciousness and a fall. A failed consciousness roll has the same result.
- **Graded Knockdown.** **GURPS: Graded Knockdown**, under **Options → House Rules**, is off by default. Failure by 1 stuns, by 2 also brings the combatant to their knees, by 3 also disarms them, and by 4 stuns, disarms and knocks them prone. The knockout rule still applies.
- **Death.** Death checks precede knockdown from the same injury. Failure by 1 or 2 gives Mortally Wounded. A larger failure gives Dead. While Mortally Wounded is on, any failure gives Dead, so remove it when the combatant recovers.

**Visibility.** Automatic conditions follow the bearer's visibility. Shock, Fatigued, Half Move & Dodge and Consciousness Roll are GM-only on non-friendly combatants. Refreshing an effect preserves its GM-only setting. Hidden sources remain unnamed. **Chat: Show results to players** controls detail, but non-friendly injury and fatigue amounts, secret applications and dice-tower results stay private.

## Combat actions

Save an **Effect** step on a PC or NPC to reuse the same text and timing. Use a linked ability when a skill, spell or power should trigger the effect.

### Apply an effect on a successful spell roll

For an **Armor** spell that grants 2 DR, first put the caster and recipient in the CT.

1. Unlock the caster's sheet. Under **Spells**, open **Details** for Armor. On an NPC, open the spell under **Abilities**.
2. Click **+** in the steps area, choose **Effect**, name the step and enter `Armor; DR: 2`. Choose the spell's duration, expiration and turn.
3. Set **Run on** to **Success**, choose **Targets**, and click **Add step**.
4. Select the recipient and roll Armor from its original entry. On success, look for the effect on the recipient in the CT. A linked spell already makes the opening roll. Adding a **Roll** step would make an extra check.

### Cap a Roll without a Contest

In a **Roll** step, check **Cap roll** and enter a positive whole number. New steps start unchecked with a value of 16. Uncheck the box to keep the value for later. The cap limits the effective score after the step modifier, effects and temporary modifiers.

For example, with a score of 28 capped at 10, a roll of 12 fails by 2. If this is the opening Roll, the **Failure** steps run and `[MOF]` is 2. A follow-up Roll can have its own cap and leaves the opening margins unchanged.

If both the opening Roll and the Contest have caps, the lower limit applies. A Contest cap first rises to the opponent's score if that is higher. A score at or below the cap stays unchanged. Chat shows the result without a separate cap notice.

### Add a range modifier

An ability roll and every **Roll** step can take a modifier for the distance to the target. Click **Range** to choose one.

| Range | Modifier |
|---|---|
| **Off** | None. This is the default. |
| **-1/Yard** | -1 for each yard beyond the character's Reach, as for regular spells (B239). At 10 yards that is -10 with Reach C, -9 with `C, 1` and -6 with `1-4`. |
| **Speed/Range Table** | The same modifier as a ranged attack (B550) |

For a spell such as Hypnotism, unlock the sheet and open its steps. The **Opening roll** row at the top holds the setting for the spell's own roll. No other step is needed. It counts from the spell entry, the dice icon and the lightning button.

Select your targets, or drop the roll on one, with the tokens on the same map. Chat shows the modifier as `[Range -5]`. It counts before **Cap roll** and the Contest cap. Range works whether or not **Apply Range Penalties** is on, as that option is only for ranged attacks.

- **Several targets.** You make one roll for each selected target, and chat names the target of each. Every roll has its own distance and result and runs the steps for its own target. A **Cost** on **Self** is therefore paid once per target. Effects limited to **One Roll** help only the first roll. To roll once instead, see [Make one roll for all targets](#make-one-roll-for-all-targets). With Range **Off** and no Contest, one roll still covers all your targets.
- **Maps in metres.** 1 metre counts as 1.0936 yards, so a target 10 metres away gives -11 at -1/Yard with Reach C. The GM can turn on **GURPS: Treat Metres as Yards for Range** under **Options → House Rules** to count it as 10 yards, for -10. The option also applies to ranged attacks and the penalty on the map's distance pointer.
- **Later Roll steps** measure to the target of the opening roll. If it covered several targets because Range was **Off** and there was no **Contest**, they take no range modifier.
- **Longer reach.** Use a [`REACH`](#reach) effect for a staff or similar help.
- **Hotkeys.** A hotkey made from the ability follows the current setting. A hotkey made from a Roll step keeps the setting it was made with, as it does the modifier and cap.

### Make one roll for all targets

Some abilities affect a group with a single roll. Check **One roll for all targets** on the **Opening roll** row, or on the first **Roll** step of a standalone action. It shows once **Range** is on or the action has a **Contest**, and it matters only with several targets selected.

You then throw the dice once and compare them with a separate score for each target. For example, with Hypnotism 14 at -1/Yard, Reach C and a roll of 8:

| Target | Range | Score | Result |
|---|---|---|---|
| Goblin | 3 yards | 11 | Success by 3 |
| Orc | 5 yards | 9 | Success by 1 |
| Troll | 8 yards | 6 | Failure by 2 |

- **Targets** steps run for each target whose result matches **Run on**. A **Success** effect of `Dazed; DX: [-MOS]` gives the Goblin -3 and the Orc -1. A **Failure** effect reaches only the Troll.
- **Self** steps run once. They use **Success** if at least one target succeeded, otherwise **Tie** if one tied, otherwise **Failure**. The margins are those of your best target, here the Goblin's 3. A spell therefore costs its energy once.
- In a **Contest**, every opponent makes their own opposing roll. The steps wait until all of them have answered or dropped out. An opponent whose contest is discarded or cancelled, or who has no matching check, gets no steps.
- If nobody can pay a **Cost**, the later steps are skipped for every target.
- Effects limited to **One Roll** are used up once and help with every target. Effects aimed at one of the targets do not count.
- If one of the targets is hidden, only the GM sees the roll and what follows.

### Let one or more targets oppose a roll

**Contests are left to the table by default.** To have the GM roll for NPCs and ask players to roll for their PCs, set **Automate Contest Resolution** under **Combat** to **All**. Under **Per User - Settings**, the GM and each player choose **Prompt** for **Automate Contest Rolls**.

1. Open a linked skill, spell, power or ability. For a standalone action or trait, add a **Roll** first.
2. Add **Contest** immediately after the opening check. Under **Against**, choose **Attributes** or **Skills**, then select the opponent's roll, such as **Will** or **Mind Shield**. Choose **Custom** to type an exact ability name or a fixed level such as `12`. The modifier adjusts the target's score. A spell with a recognised resistance attribute fills in the attribute and selects **Resistance**.

   The **Skills** dropdown lists names from the acting sheet and available skill records. The GM also sees names from selected targets. Each opponent rolls against their own current level. The name must match a single skill on a PC or a single ability on an NPC. If the match is missing or ambiguous, that opponent's contest stops.
3. Choose a **Mode** from the table below. To limit the actor's opening score, check **Cap roll** and enter the cap. The opponent's score replaces the cap when it is higher. Add follow-up steps for **Success**, **Failure**, **Tie** or **Always**.
4. Select one or more opponents in the tracker. Run the sequence with the lightning button or roll the linked ability from its original entry. The actor makes a separate opening roll against each opponent, or [one roll for all targets](#make-one-roll-for-all-targets).

When the contest resolves, chat shows each check in its usual roll format, then gives the contest result in bold. The sender line identifies the actor and opponent, such as **Mage ► Knight**. For example, if Fast Talk succeeds by 3 and WILL succeeds by 4 in a Resistance roll, the target resists by 1.

> **[RESISTANCE]**<br>
> **Fast Talk vs WILL**<br>
> **[ Resisted! ] by 1**

A tied Resistance roll shows **[ Resisted! ] Tied**. The opening roll shows the score after any cap and the corresponding margin. Regular Contest summaries list any extreme-score adjustments below the result.

| Mode | How the sequence decides the outcome |
|---|---|
| **Quick Contest** | A success beats a failure. If both succeed, the larger margin wins. If both fail, the smaller failure wins. Equal results run **Tie**. An actor whose opening roll is **[ No Attempt! ]** always loses. |
| **Resistance** | The actor must succeed and beat the target. A failed opening check skips the opposing roll. A tie means the target resists. Both run **Failure**. |
| **Regular Contest** | Each side rolls once. If exactly one side succeeds, that side wins. Two successes or two failures give a **Tie**, regardless of margins. |

**Cap roll** is available in all three modes. It starts unchecked with a value of 16. Enter a positive whole number. Unchecking the box preserves the value for later.

The cap limits the actor's opening score, after modifiers, to the entered value or the opponent's resistance, whichever is higher. The resistance is the opponent's score after the step's modifier and any effects. For example, with a cap of 16, an actor with skill 20 rolls against 16 when facing Will 12 and against 18 when facing Will 18. The opponent's own score is never capped. A lower skill stays unchanged. A failed capped Resistance opener skips the target's roll. In a Regular Contest, the usual extreme-score adjustment follows the cap.

When a player makes the opening roll, chat shows the score before the Contest cap and a note giving the cap. If the cap lowers the score, the contest summary shows the final score. When the GM rolls, chat shows the capped score straight away.

**Success** means the actor won. **Always** also runs on ties. The target's own action sequence does not run. A missing or ambiguous opposing check stops only that opponent's contest.

### Resolve several opponents

This section describes a separate opening roll for each opponent. For a single one, see [Make one roll for all targets](#make-one-roll-for-all-targets).

Each distinct opponent gets an independent contest. The ruleset ignores duplicate selections and the acting character. Dropping the linked ability directly onto a combatant chooses that opponent alone. Changing the selection after rolling does not redirect a contest.

**Each matching step runs once per qualifying opponent.** A **Targets** step affects only the opponent for that result. **Self** steps and follow-up Rolls repeat for the actor. If you win against two opponents and lose against a third, a Success Gain or Cost on Self runs twice. An Always Roll runs three times. Each effect uses its own contest's margins for both amount and duration.

Opponents can respond in any order. Each result runs its steps as soon as it resolves. Cancelling one contest or removing one opponent leaves the others in play. Without a Contest step, a sequence uses one opening check for all the selected targets, unless its [Range](#add-a-range-modifier) is on.

Use `[MOV]` for the actor's margin of victory in a **Quick Contest** or **Resistance**. If the actor succeeds by 5 and the opponent succeeds by 2, the actor wins by 3. If the opponent fails by 2 instead, the actor wins by 7. In an ordinary Quick Contest, failing by 1 against a failure by 4 also wins by 3. A loss, resisted attack or tie gives `[MOV]` a value of zero. In a Regular Contest or an unopposed sequence, an effect that needs `[MOV]` in its amount or duration is skipped with a warning. Later steps continue.

For example, add a **Success** effect of `Shaken; DX: [-MOV]` with **Duration** `[MOV^/2]` SEC on **Targets**. Winning by 3 gives the opponent −3 DX for 2 seconds. The same arithmetic works for all three margins. `[MOS]` and `[MOF]` still describe the actor's own roll, including any opening cap.

### Run a Regular Contest

Each use of **Regular Contest** resolves one exchange. If both checks succeed or both fail, chat shows **[ Tie! ]**. The sequence runs **Tie** and **Always** steps once for that opponent and stops. To continue a competition such as arm wrestling, run the action again when ready.

The ruleset applies the extreme-score adjustments from the *Basic Set*, p. 349, before comparing the checks. If both scores are 6 or lower, or both are 14 or higher, shift both by the same amount to bring the lower score to 10. If both exceed 20, scale them proportionally instead, rounding down.

Use `[MOS]` and `[MOF]` for the actor's adjusted roll, including on a tie. For example, an actor at 13 and a target at 12 roll 8 and 10. Both succeed, so the result is **Tie**. A **Tie** effect of `Edge; DR: [MOS]` with duration `[MOS*2]` SEC grants 5 DR for 10 seconds.

### Respond to a contest

Under **Options → Combat**, the GM sets **GURPS: Automate Contest Resolution** for Resistance Rolls, Quick Contests and Regular Contests. **Off** is the default. **PCs Only** and **NPCs Only** apply to the character starting the contest. For example, PCs Only includes a PC casting against an NPC. With **Off** or an excluded initiator, the opening check still rolls and the table handles the rest.

Under **Options → Per User - Settings**, the GM and each player choose **GURPS: Automate Contest Rolls** independently. The active owner handles ordinary responses for their PC. The GM handles NPCs, inactive or unowned PCs, explicitly secret rolls, dice tower rolls and contests with a hidden participant.

With **Chat: Show GM rolls** set to **Off**, a visible NPC can still prompt a player to roll for a visible PC. The player sees the participants, contest type, their own check and the score to roll against. The GM's opening roll and its linked follow-up rolls, costs, gains and damage stay private, but the player sees any effect added to their PC. The contest summary follows **Chat: Show results to players**, as attack summaries do. Hold **Ctrl** when rolling as GM to keep the entire contest on the host.

Every follow-up roll, cost, gain, damage roll and effect belongs to whoever started the sequence. When a player starts it, everyone sees those rolls even with **Chat: Show GM rolls** off. The opposing roll belongs to the opponent, so a player's answer is public and an NPC's answer is a GM roll.

When a connected player starts the sequence, their computer throws the follow-up dice as each step comes up. **Automate Damage Rolls** and **Automate Contest Rolls** don't affect these. The GM's computer throws them if the player disconnects or releases the character, or if the roll is secret or involves a hidden combatant. If a player leaves a manual dice window open, the GM can type `/followup` to throw the oldest waiting roll.

| Setting | What happens when you owe a roll |
| --- | --- |
| **On** (temporarily unavailable) | Your dice roll immediately without a contest prompt. Fantasy Grounds manual dice entry still works. |
| **Prompt** | The GM sees **Contest Rolls** under the responding combatant in the Combat Tracker. Players see the shared roll dialog. Check the participants, mode, check and adjusted score, then choose **Roll 3d6**. |
| **Off** (default) | For a player, the contest waits under **Contest Rolls** in the GM's Combat Tracker, even if the GM's own setting is Off. Chat tells the GM and the player which check to roll and who it's against. The player's copy never names the ability used against them. For the GM, there is no prompt or automated roll. |

**When a player's setting is Off.** Roll the attribute or skill named in chat from your sheet to answer the oldest contest waiting for it. A waiting injury check for the same attribute goes first. A sheet roll also answers a contest shown in a **Prompt** dialog, and the GM can roll from the responder's sheet. The roll uses the contest's score and ignores your modifier stack. A sequence that opens with the matching check answers the contest instead of starting, and chat asks you to run it again. A relative skill roll or a different check doesn't answer it. The GM can choose **Roll 3d6** or **Discard** at any time, or drag the matching attribute or skill from the PC's sheet onto the contest. A contest against a fixed level has no matching sheet roll. Chat says "Must roll 12 or less", and the player answers by throwing a plain 3d6 from the dice tray or typing `/die 3d6`. The oldest fixed level goes first. A whole-number modifier, from the box or typed as `/die 3d6+2`, changes the number to roll under, so +2 turns 12 or less into 14 or less. Any other formula, such as `/die 3d6*2`, is an ordinary roll. If the GM holds Ctrl while answering a contest, the roll and its result stay secret. The GM's loose dice never answer a contest. If you disconnect, the contest stays with the GM. Changing from **On** or **Prompt** to **Off** moves your waiting contests to the GM's tracker. Changing between **On** and **Prompt** ends them without a result or follow-up steps, and chat tells the GM and you.

If a response is required from someone the GM rolls for, the GM's **Off** ends automation for that opponent without a summary or follow-up steps, including **Always**. An eligible failed Resistance opener already decides the outcome, so Failure and Always steps still run without an opposing roll.

Players can choose **Let GM roll** or close the prompt. Cancelling player dice, releasing the character or disconnecting also passes the request to the GM. The GM's setting then applies. If it is **Off**, the contest ends without a result or follow-up steps, and chat tells the GM and the player. The GM can type `/contest` to roll the oldest waiting player request directly. Discarding a tracker row or cancelling GM dice stops only that contest.

The response leaves both modifier stacks untouched. Apply any planned adjustment in the Contest step before starting.

### Scale an effect with the opening roll

Use `[MOS]` for the margin of success or `[MOF]` for the margin of failure in an **Effect** step. Run the sequence with the lightning button or roll the linked ability from its original entry. Unopposed steps share the opening check's margins. Contests use the actor's result against the relevant opponent. Later Roll steps leave those margins unchanged.

| Effect expression | Run on | Example result |
|---|---|---|
| `Ward; DR: [MOS]` | Success | Success by 5 grants 5 DR. |
| `Dazed; DX: [-MOF]` | Failure | Failure by 3 penalises DX by 3. |
| `Focus; PER: [MOS3]` | Success | Success by 5 grants +3 PER because the bonus is capped at 3. |
| `Shield; DR: [MOS*2]` | Success | Success by 5 grants 10 DR. |
| `Aim; ATK(ranged): [MOS/2]` | Success | Success by 5 grants +2 to ranged attacks. |
| `Shaken; CHECK: [-MOF^/2]` | Failure | Failure by 5 rounds up to 3 before applying the penalty of −3. |

Use whole numbers. You can combine margins with scores in formulas such as `Ward; DR: {_([WILL]+[MOS])/5_}`. The CT stores the calculated effect.

On **Always** steps, the unused margin is zero. An unopposed success by zero still runs **Success** steps. Clicking or dragging the Effect step alone bypasses the opening roll. A missing roll or an invalid margin calculation such as `[MOS/0]` skips that effect with a warning. The remaining steps continue.

### Set duration from a roll or contest

In an **Effect** step, enter a whole number or a single margin expression in **Duration**. Choose the unit and expiration as usual. Press Enter or leave the field to save an edit. The action keeps the expression and the CT receives a number each time the sequence runs.

| Effect | Run on | Duration | Result |
|---|---|---|---|
| `Ward; DR: [MOS3]` | Success | `[MOS*2]` SEC | Success by 5 grants 3 DR for 10 seconds. |
| `Dazed; DX: -1` | Failure | `[MOF^/2]` MIN | Failure by 3 gives −1 DX for 2 minutes. |
| `Focus; PER: 1` | Success | `[MOS/2]` SEC | Success by 5 lasts 2 seconds. Success by 1 skips the effect. |

**Calculated durations of zero or less skip the effect.** Later steps still run. A fixed countdown of `0` keeps its usual permanent meaning. Permanent and end-of-next-turn expiration ignore the duration field.

### Heal on a successful spell roll

Open **Minor Healing** and add a **Gain** step of `2 hp` on **Success**. Choose **Targets** to treat a selected patient or **Self** to heal the caster. Roll the spell. A successful cast restores 2 HP to a patient missing at least 2 HP. A failed cast skips the Gain step.

Add a **Contest** step if a spell allows resistance.

### Pay for a spell

A successful spell costs its full energy and an ordinary failure costs 1 (B235). For a spell that costs 5, add these steps in order:

| Step | Recipient | Run on | Enter |
|---|---|---|---|
| Cost | Self | Success | `5 "Powerstone" then fp` |
| Effect | Targets | Success | `Armor; DR: 2` |
| Cost | Self | Failure | `1 "Powerstone" then fp` |

Steps run in list order, so put a Cost above whatever it pays for. Against several opponents in a Contest, or several targets with [Range](#add-a-range-modifier) on, a Self cost is paid once per target. With [one roll for all targets](#make-one-roll-for-all-targets) it is paid once.

A critical success is free and a critical failure costs the full amount. **Run on** has no critical choices, so correct those two by hand. Enter any discount for high skill (B236) as a lower cost.

### Create or run other actions

- **Standalone action.** Open **Combat → Actions**, click **+**, name the action and expand it. Add a **Roll** step first if a check should control the sequence. Choose the roll type and sheet entry. **Target** includes the step's modifier and any enabled cap. At roll time, effects and temporary modifiers apply before the cap.
- **Linked action.** Open a PC trait, skill, spell, power or Other entry, or an NPC's Abilities row or shared Traits field. After saving a step, check **Show in Combat Actions** to use it there too. Both views share the same steps. Unchecking hides the row and keeps the setup.
- **Edit or run.** Use the cog to edit a step and the arrows to reorder steps. On a locked sheet, hover over compact icons for details. Click or drag a step to use it alone, bypassing the opening check. Dragging to a combatant chooses that recipient for this use. Dropping it in chat or using it from the hotkey bar works like a click.
- **Run the sequence.** In Combat, the dice icon rolls only the linked ability. The lightning button runs the sequence. It appears for at least two configured automatic steps, counting a linked ability's opening roll as one. Blank and **Manual** steps do not count. Players can run sequences only for their own PCs. Drag the lightning button onto a combatant in the tracker or on the map to run the sequence against that target instead of your selected ones. **Self** steps still apply to the actor. Dropping it in chat or using it from the hotkey bar works like a click.

Without a Contest, the opening check selects **Success** or **Failure**. Without an opening check, the sequence follows the success branch. **Always** runs on every outcome. **Manual** runs only when you use the step directly. The acting character makes every Roll. A Contest requires the full sequence.

Choose **Self** or **Targets** separately for each Cost, Gain, Damage or Effect step. Select targets before rolling. The sequence remembers that selection and skips removed combatants. A sequence with a **Self** step needs its actor in the CT. With no targets, a mixed sequence can still apply **Self** steps once to the actor. Cancelling manual dice entry stops the remaining steps for that use. The GM can clear queued actions with `/cq`.

**Older actions.** A fixed-level Roll keeps its saved score until you select a sheet entry. A Roll saved by name looks for an attribute first, then a unique matching ability. If the name is ambiguous or a linked entry was deleted, use the cog to select the intended entry. Steps without their own recipient inherit the action's older setting.

## Effects from test builds

Test builds of v3.20.0 wrote filters after the amount and used some tags that have been removed. These no longer work, and opening a campaign does not change them. Rewrite them by hand.

Test builds also added the effects now in the **GURPS 4e Effects** module to every campaign. Those copies stay in the campaign, so each effect appears twice when the module is loaded. Delete the copies you have not edited.

| Earlier form | Write instead |
|---|---|
| `ATK: +2 melee, !Kick` | `ATK(melee,!"Kick"): +2` |
| `IMMUNE: tox` | `IMMUNE(tox)` |
| `CHECK: -4 dx` | `CHECK(dx,!attack): -4` |
| `FPCOST: 1` | `COST: 1 fp` |
| `FATO: 1` | `COST: 1 fp on start` |
| `HEALO: 1`, `HEALO: 1 FP` | `GAIN: 1 hp on start`, `GAIN: 1 fp on start` |
| `DMGO: 1d-1 burn` | `TAKEDMG: 1d-1 burn on start` |
| `GAIN: 1 hp on turn` | `GAIN: 1 hp on start` |
| `Physical Stun`, with no recovery roll | `Physical Stun; RECOVER: HT; SKIPTURN; DEF: -4` |
| `Mental Stun`, with no recovery roll | `Mental Stun; RECOVER: IQ; SKIPTURN; DEF: -4 IF !Physical Stun`. The recovery roll now comes only from `RECOVER`, so `Mental Stun` alone is a label. |
| `HT(stun): +2`, `IQ(stun): +6` | `HT(stunned): +2`, `IQ(stunned): +6` |
| `HEAL`, `@HEAL` | None. These stay as plain text and do nothing. |

## If an effect seems to do nothing

1. Check that the effect is active on the right CT entry and still has uses left.
2. Hover over the roll. Previews do not spend effects. Modifiers that need another combatant may appear only when you make the targeted roll.
3. A roll at an effective skill below 3 shows **[ No Attempt! ]** and counts as a failure. Active defenses, injury rolls and opposing contest rolls are exempt.
4. Check the tag against the roll you actually made. A Broadsword skill check uses `SKILL`, a sword attack uses `ATK`, and a parry uses `DEF`.
5. Try the modifier without filters or conditions, then restore them one at a time. Check spelling, brackets, quotes, the roll name and any required target. The Effect Builder explains parts it cannot read.
6. If the effect needs to do something when added, such as substituting a score or charging a cost, apply a fresh copy from the Effects window.
