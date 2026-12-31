# GURPS 4e Ruleset v3.20.0 (FG Unity only)

Changes since v3.19.2. See `EFFECTS_GUIDE.md` for effect tags, filters and examples.

## New features

### Character actions and party checks

- The Party Sheet **Main** tab shows portraits, race, HP and FP, attributes, defenses, Basic Speed (Spd) and Move. The GM also sees character points and roll targets. Players see detailed values only for records available to their client.
- On **Main**, attributes, Dodge, Parry, Block and Move show their base values. Green indicates an increase from effects and red indicates a decrease. Hover to see the adjusted value. The base Move reflects the character's current encumbrance.
- On **Main**, select an attribute or skill and enter a modifier. The Target column includes the shared modifier stack and applicable effects. Click an attribute heading to preview that check. Double-click a score or target to roll for one character, or click the die beside the selector to roll for the group. The eye toggles public and secret rolls when GM roll visibility permits it.
- Current HP and FP use the combat tracker's status colours. A dash marks an unavailable check, a question mark indicates duplicate skill names and × indicates a disabled check. Hover for details. After a roll the GM's Target column shows the check name and final target on the first line and the chat result on the second. Double-click either line to roll again. Change the selection or modifier to restore previews.
- On PC and NPC sheets, **Combat** now shows **Actions** below **Defenses**. A locked sheet hides the section until it has an action to show.
- On a PC, **Melee**, **Ranged** and **Defenses** show linked items only while equipped in **Inventory**. Re-equipping an item restores its entries with your edits intact. Entries without an inventory link stay visible.
- The Combat Tracker now offers a PC's linked parries only while the item is equipped. Changing equipment updates pending defense choices immediately.
- Unlock the PC sheet, right-click an existing combat entry and choose **Link Inventory Item**. Select an item and click **OK**. Use the same menu to change the link or choose **Unlink Inventory Item**. Removing an item keeps manually linked entries and removes entries the item created automatically. An unlinked defense entry keeps its DR but loses its DR Types.
- Changing the DR, DR Types, DB or Locations of an inventory item updates its linked defense entry on the **Combat** tab. Other edits you made to the entry stay.
- Click **+** on the Actions heading to create a named row. Rows sort alphabetically. Click the details arrow to open its steps, then the **+** inside to add a **Roll**, **Contest**, **Cost**, **Gain**, **Damage** or **Effect**. Give the step a name and use its cog to edit the details later.
- Unlock a PC or NPC sheet and use the up and down arrows to reorder action steps. The compact icons and the sequence follow the saved order. Linked abilities still start with their normal roll.
- On a PC, open the arrow beside any trait, skill, spell, power or entry under **Other** to add the same steps. Check **Show in Combat Actions** to use them from Combat. Edits appear in both places. Unchecking hides the row and keeps its steps.
- In **Combat Actions**, the dice icon rolls only the linked ability. Use the lightning icon to run the full sequence. The opening ability check and one configured automatic follow-up are enough to show the lightning icon. Blank and Manual steps do not count. Rolls on the original ability tab still trigger follow-ups. Drag the lightning icon onto a combatant to run the sequence against that target.
- Locked sheets hide empty action dropdowns in PC **Traits**, **Skills**, **Powers** and **Other**, and NPC **Traits** and **Abilities**. PC spells keep their **Details** arrow if any spell field in the dropdown has a value or a step is configured. Unlock the sheet to see all arrows and edit the steps.
- Choose **Self** or **Targets** separately for each Cost, Gain, Damage or Effect step. A single sequence can damage several targets and heal the acting character once.
- Roll steps use the acting character. Sequences leave FP and other resources unchanged unless a **Cost** or **Gain** step or an effect such as `COST: 1 fp` applies.
- **Cost** and **Gain** steps take from or add to HP, FP, Control Points (`cp`) or a named resource. List pools in priority order, as in `5 "Powerstone1" then "Powerstone2" then fp`. If a cost cannot be paid in full, nothing is taken and the later steps are skipped.
- **GURPS: Automate Contest Resolution** under **Combat** decides whose Resistance Rolls, Quick Contests and Regular Contests are resolved: **All**, **PCs Only** or **NPCs Only**, by initiator. **Off** (the default) leaves the contest to the table.
- **GURPS: Automate Contest Rolls** under **Per User - Settings** defaults to **Off** for everyone, including existing campaigns. **On** is temporarily unavailable. **Prompt** adds a GM Combat Tracker entry or opens the player's roll dialog. To have the GM and players asked for their checks, set **Automate Contest Resolution** to **All**, then choose **Prompt** for the GM and each player.
- Players can respond to contests while **Chat: Show GM rolls** is off. The GM's dice stay hidden, players see the effects a contest adds to their visible PCs, and the contest summary follows **Chat: Show results to players**. Explicitly secret rolls, dice tower rolls and contests involving hidden combatants stay with the GM.
- When a connected player leaves **Automate Contest Rolls** on **Off**, the contest waits in the GM's Combat Tracker instead of stopping. Chat tells both of them which check is needed. The GM can roll or discard it, or the player can roll the named attribute or skill from the sheet. If the contest is against a fixed number, the player throws 3d6 from the dice tray instead, and a modifier on that roll changes the number to roll under. The player can still answer it after reconnecting. Holding Ctrl while the GM answers keeps the roll and its result secret.
- A resolved contest controls **Success**, **Failure** and **Tie** steps. An unopposed sequence uses the opening result. **Always** runs on any resolved outcome. A contest the GM leaves unanswered or discards runs no follow-ups. **Manual** runs only from its own icon.
- Follow-up rolls, costs, gains, damage and effects belong to whoever started the sequence. When a player starts it, they stay visible while **Chat: Show GM rolls** is off. The opposing roll of a contest belongs to the opponent.
- When a player starts a sequence, the follow-up dice roll on their computer. The GM's computer takes over if they disconnect or the roll is secret. The GM can type `/followup` to throw the oldest follow-up roll still waiting for a player.
- Choose a **Roll type** and a sheet entry when adding or editing a Roll step. **Target** shows the current score plus the step's **Modifier**.
- **Range on ability rolls:** a skill, spell, power or **Other** entry, an NPC ability and any **Roll** step can take **-1/Yard** or the **Speed/Range Table** for the distance to the target on the map. -1/Yard starts beyond the character's Reach. The ability's own setting is on the new **Opening roll** row above its steps. It is **Off** until you choose one, and does not depend on **Apply Range Penalties**. With Range on and several targets selected, you make one roll for each, with its own distance, result and steps. See [Add a range modifier](EFFECTS_GUIDE.md#add-a-range-modifier).
- **One roll for all targets:** check this on the opening roll to throw the dice once and compare them with a separate score for each target. It shows when Range is on or the action has a Contest. Steps on **Targets** follow each target's own result, and steps on **Self**, such as an energy cost, run once. In a Contest the steps wait until every opponent has answered. See [Make one roll for all targets](EFFECTS_GUIDE.md#make-one-roll-for-all-targets).
- A locked sheet shows a die for the ability's own roll and its Range setting before the step icons.
- Actions saved in earlier test builds keep their fixed-level checks, including opening rolls with a blank expression. A failed opening roll skips success-only steps. Selecting a sheet entry replaces the fixed level.
- Older Roll steps saved by name work again for attributes and uniquely named PC or NPC abilities. If several entries share a name, choose the intended entry in the step's cog. Opening the editor leaves the saved step unchanged.
- Older Gain, Damage and Effect steps inherit the action's recipient until you choose one for that step. A step that inherits **Self** stays on the acting character even when other targets are selected.
- For gains, damage or effects try `1d+1 hp`, `2d burn` or `Focus; IQ: 1`. Effect steps share the global Effects window's builder, duration units, expiration and turn controls.
- See [Combat actions](EFFECTS_GUIDE.md#combat-actions) for examples and targeting.

### Effects
- **Bracket filters:** filters now go in brackets after the tag, as in `ATK(melee): +2`. A comma means "or" and a second bracket means "and", as in `DR(torso)(cut): 4`. Names go in quotes, as in `ATK(melee,!"Kick"): -2`. Filters after the amount, as in `ATK: +2 melee`, are a mistake.
- **Conditions on one part:** end a part with `IF` or `IFT`, as in `DEF: -4 IF !Physical Stun`.
- **Techniques** count as the attribute of the skill they are based on. `SKILL(dx): -2` now includes Feint (Karate). Shock, Tipsy and Drunk do not lower techniques based on ST or HT skills.
- **Attacks** count as the attribute of their weapon skill in bracket filters, or DX when the sheet does not say. `CHECK(dx): -2` includes attacks with Broadsword. Add `!attack` to leave attacks out. Shock, Tipsy and Drunk do not lower attacks based on ST or HT, and Grappled lowers only attacks based on DX (B370).
- **Capitals no longer matter** in effects. Notes such as `Move: 6` stay notes.
- **Costs, gains and damage:** `COST: 1 fp`, `GAIN: 1 hp` and `TAKEDMG: 1d burn` act on the bearer. End them with `on use`, `on start`, `on end` or `on expire`, or leave that out to act when the effect is added. `COST` and `GAIN` also work on Control Points (`cp`) and named resources, as in `COST: 5 "Power Stone" then fp`. `TAKEDMG` takes several hits and your own damage words, as in `TAKEDMG: 1d cut, 1d "silver" on start`. `GAIN` does nothing for the dead (B419). In the **Global Effects** window, `on start` and `on end` act on each combatant's own turn and `on use` on whoever used the effect.
- **Recovery rolls:** `RECOVER` lets the bearer roll to end any effect, as in `Nauseated; RECOVER: HT-2`. They roll at the end of each of their turns, or at the start with `on start`. A success removes the effect. In `Numbing Venom; RECOVER: HT on start; SKIPTURN` the tracker waits for the roll, then the bearer takes the turn or is passed over. If nobody else can act, failed rolls start one new round at most, then the tracker waits for the GM.
- **Your own damage words** in quotes, as in `2d cut "silver"`, now stay on weapon damage and Damage steps too, so `DR("silver"): 2` can match them.
- **Mistakes** such as `ATK(mele): +2` never apply. Chat says what is wrong when the effect is added.
- **Names with a tech level:** `SKILL("Guns")` covers every kind of Guns, including `Guns/TL8 (Pistol)`.
- **Condition buttons** and the **GURPS 4e Effects** module use the new form. The buttons and module effects now change rolls themselves, so do not add their modifiers by hand as well.
- **Check existing effects:** a note written as `COST: 2 fp` now charges FP, and a tag in lower case with a clear amount, such as `def: -4`, now applies. One written as `Recover: HT` now asks for a roll that ends the effect.
- **Extensions and older versions:** extensions that change or call ruleset functions may need an update. One that searches effect text for `ATK: +2 melee` will not recognise `ATK(melee): +2`. Effects with brackets do nothing in ruleset versions before v3.20.0.
- **Roll modifiers:** `ATK`, `DEF`, `DMG`, `INIT`, `REACT`, `CHECK`, attribute tags, `SKILL`, `SPELL`, `POWER` and `OTHER`, plus `@ATK` and `@DEF` for rolls against the bearer. Filter by name, weapon, melee or ranged, and damage type.
- **Damage taken:** `DR`, `VULN`, `DMGRED`, `IMMUNE` and `@DMG` (added to each hit before DR), applied in the CT damage window. Filter by hit location, damage type, weapon and mode, and melee or ranged. `VULN` multiplies penetrating damage before the wounding modifier (B161), so 1 point of cutting damage at `VULN: x4` causes 6 injury. `DMGRED` rounds up (B325). Add `[down]` to round down.
- **Injury:** `INJ` on the attacker and `@INJ` on the target add to injury after DR and wound modifiers.
- **GURPS dice:** `DMG: 1d` is 1d6 and `INJ: 4d+2` is 4d6+2. `1d4+2` still works. Dice in `@DMG`, `INJ` and `@INJ` roll once per hit.
- **Effect dice on the table:** the dice of `DMG`, `@DMG`, `INJ`, `@INJ`, `COST` and `GAIN` are thrown as effect dice. Eligible `@DMG` dice join the damage roll. Limited-use `@DMG` dice roll in the damage window, and applying the hit spends the effect. A hit waits for its dice before it can be applied.
- **Damage per die:** `DMG` amounts can count the weapon's dice, as in `DMG("Broadsword"): +1 per die` or `+1 per 2 dice`. `or` takes the better amount, as in `+2 or +1 per die`. All Out Attack (Strong) and Extra Effort (Mighty Blow) use this (B365, B357), and so does Committed Attack (Strong) (B575). They raise only crushing, cutting and impaling melee damage, so a force sword gets no bonus.
- **Multipliers and rounding:** `x` or `/` in place of a number multiplies or divides, as in `DEF(dodge): /2 [up]` or `DMG: x2.5`. Decimals such as `+2.4` work too. `[up]`, `[down]` or `[nearest]` sets the rounding, and down is the default except for `DMGRED`. Rolls multiply first and then add. Damage and injury add first and then multiply.
- **Set values:** `=` in place of a number sets the value a roll is made against, as a number or a sum of scores and skills: `DEF: =0`, `ST: =DX+2`, `DX: =Wrestling+2`.
- **Scores in brackets:** `[ST]`, `[DX]`, `[IQ]`, `[HT]`, `[WILL]`, `[PER]`, `[HP]`, `[FP]`, `[SPEED]` and `[MOVE]` are replaced with the score when an effect is applied, as in `DR: [HT]` or `DMG: [ST/5]`. Sums work too, as in `DR: {_([ST]+[HT])/2_}`.
- **Disabled rolls:** `disabled` in place of an amount stops the rolls a part matches, as in `DEF: disabled`, `ATK(ranged): disabled`, `CHECK: disabled`, `REACT: disabled` or `DMG(cut): disabled`. No roll is made, chat shows it as disabled, and it does not call for a consciousness roll. The roll's tooltip shows it as disabled. The All Out Attack effects in the **GURPS 4e Effects** module use `DEF: disabled` (B324).
- **Current Move:** `MOVE` changes the current Move on the sheet and combat tracker, as in `MOVE: /2 [up]` or `MOVE: =0`. The Move and defenses shown also follow the HP, FP, attributes and skills an effect depends on.
- **Reach:** `REACH` changes a character's Reach for -1/Yard, the circle around the token and the Reach tooltip, as in `Staff; REACH(spell): +2`. The Reach field keeps the value you typed. Hover over it to see the Reach after effects.
- **Parry filters:** `DEF` can pick out a weapon's parry by its skill, or with `fencing` or `unbalanced` when its Parry field has F or U, as in `DEF(fencing,"Karate"): +2`.
- **Conditionals:** `IF:` and `IFT:` recognise GURPS conditions and health statuses (`IF: Prone`, `IF: Serious`). `IF: Dead` is true for the Dead health status or a Dead effect.
- **Immunity:** `IMMUNE(physical stun)` stops an effect of that name being added. The result of an injury roll in chat leaves out the conditions that an immunity stopped.
- **Expirations:** count up at start or end of turn, hours, days and permanent.
- **Condition buttons** appear under **POSTURE**, **HEALTH & INJURY**, **HAZARDS** and **OTHER** in the Effects window and apply their GURPS modifiers and duration.
- **Postures** also change Move (B551). Crouched gives 2/3 Move, Kneeling 1/3, Prone and Supine 1 yard, and Seated none. The new Crawling posture gives -4 to melee attacks, -3 to defenses, -2 to be hit by ranged attacks and 1/3 Move.
- **Cover effects** give ranged attacks against the bearer a penalty, from -1 for Very Light to -4 for Heavy. Cover (Full) stops attack rolls against the bearer, as they cannot be targeted.
- **Condition buttons with modifiers:** Blinded, Drunk, Grappled, On Fire, Pinned and Shock now carry their modifiers. Nauseated, On Fire (Partial), Spell On and Tipsy are new. Grappled also stops ranged attacks, and Pinned stops all attacks (B371). On Fire gives -3 to DX as well as its damage, and On Fire (Partial) gives -2 (B434). Shock and Spell On can be added more than once, and add up. Shock, Tipsy and Drunk lower DX, IQ, Will and Per rolls, skills, techniques and attacks based on any of these, and NPC Abilities. They do not lower the opposing roll in a Resistance contest (B421) or recovery rolls. Add the penalty back for a Fright Check.
- **Bound**, **Crippled**, **Disarmed**, **Flying**, **Supine**, **Surrendered** and all five **Cover** levels moved from the condition buttons to the **GURPS 4e Effects** module. Supine and the Cover levels carry modifiers, the others are labels, and all keep their token icons.
- **Consciousness Roll** has no button in the Effects window. The ruleset adds it automatically at the start of each turn at 0 HP or less.
- **GURPS 4e Effects module:** load it to add ready-made GURPS effects to the Custom list of the Effects window: Aim, All Out Attack (Determined, Double and Strong), All Out Defense (Block, Dodge, Double and Parry), Committed Attack (Determined and Strong), Deceptive Attack, Extra Effort (Feverish Defense, Flurry of Blows and Mighty Blow), Reloading, Retreat and Unready, as well as those moved from the condition buttons. Test builds added these to the campaign itself. Delete those copies if each effect appears twice. Aim can be added once for each +1 to ranged attacks, and Deceptive Attack once for each -2 to the next melee attack and -1 to the next defense against it. An All Out Defense stops attack rolls, and each Extra Effort costs 1 FP when it is used (B357). Feverish Defense lasts for one defense roll, Mighty Blow for one melee damage roll and Flurry of Blows for two melee attacks at 1 FP each, or until the end of the turn. Retreat lasts for one defense roll, and gives +3 to parries with a fencing weapon, Boxing, Judo or Karate.
- **Stun and worse:** Unconscious, Mortally Wounded, Dead and Destroyed remove Physical Stun and Mental Stun, and stop new stun while they last.
- **Condition groups:** a new posture, level of cover, Mental Stun, or All Out Attack, All Out Defense or Committed Attack replaces any other from its group on the combatant. Groups are set in `conditiongroups` in `scripts/data_common.lua`.
- **Effect Builder:** the edit button on an effect in the combat tracker or the Effects window (GM only) opens a window to build the effect from lists: name, modifiers, conditions and flags, or a condition or any effect in the Custom list to start from. It shows each part in plain words, previews the effect text and warns about common mistakes. Hovering over a choice explains it. Parts it does not change are kept as written.

### Automatic effects
- New automatic conditions follow the combatant's visibility, including on visible enemies. Shock, Fatigued, Half Move & Dodge and Consciousness Roll are GM-only on non-friendly combatants, as they show how hurt the combatant is. Existing effects keep their saved GM-only setting when refreshed or reactivated.
- Effect notices in chat follow the bearer's visibility, as in CoreRPG. An effect from a hidden combatant is announced without naming who applied it.
- Chat messages for effects that are added, stopped by immunity, changed over by `AFTER` or expired now follow your own **Effect: Short summary display** option under **Per User - Settings**, as the combat tracker does. **On**, the default, shows only the effect's first part, as in `Prone*`. **Off** shows the full text. Messages that an effect already exists, replaced a shorter one or had one part used up follow the GM's option.
- **Shock** when injured (maximum -4). Stop it with `IMMUNE(shock)`. New Shock merges with active Shock and leaves Shock you switched off alone.
- **Dead and Destroyed:** Dead is kept on at -5xHP or worse and Destroyed at -10xHP or worse, with no roll, and each is removed when the injury comes back over its line. This follows the injury however it changes: applied as damage, healed or typed in. `IMMUNE(dead)` and `IMMUNE(destroyed)` stop them.
- Option "GURPS: Apply Automatic Conditions" turns Shock, Fatigued, Half Move & Dodge, Dead at -5xHP and Destroyed at -10xHP on or off together. It is On by default.
- **Fatigued:** below 1/3 FP, ST rolls use half ST, rounded up (B426).
- **Half Move & Dodge:** below 1/3 HP or FP, current Move and dodge rolls are halved, rounded up (B419, B426).
- Fatigued and Half Move & Dodge are removed on recovery.
- **Defenses after effects:** the GM's combat tracker and the locked character sheet show Dodge, Parry and Block after `DEF` effects, with the defense as written in the tooltip. For an attack waiting in the tracker, the GM sees the same scores as the player's prompt, including the attacker's effects, and they change as effects do. Neither shows a button for a defense that is missing or disabled.
- **Rolls after effects:** hovering over a roll shows it after the character's effects, when they change it: the value an attribute, skill, spell, power, attack, parry or defense roll will be made against, or the dice of a damage, reaction or initiative roll. Effects that depend on a target or attacker are not counted until the roll is made, and one-use effects are not spent by looking. The attack, damage, half damage and parry buttons of a weapon mode always show the current value, such as `Broadsword (Swung): 14`, and add `after effects` when effects change it.
- **HT rolls after injury (B419-B423):** knockdown and stunning on a major wound or a hit to the head or vitals (a major wound rolls at -10 for the skull or eye, and -5 for the face or vitals), consciousness when acting at 0 HP or less, death rolls at each multiple of -HP, and recovery from stun and other effects. Failures add Physical Stun, Prone, Unconscious, Mortally Wounded or Dead. Option "GURPS: Automate Injury Resolution" chooses who gets them: All, PCs Only, NPCs Only or Off (the default).
- Under **Per User – Settings**, death, knockdown, recovery and consciousness rolls each default to **Off**. **Prompt** asks first. **On** is temporarily unavailable. Each player's settings apply to their active characters and the GM's to everyone else.
- **Prompt** focuses the injury section in the GM's combat tracker. Players see eligible public rolls only in a dialog with **Roll 3d6** and **Let GM roll**. Closing the dialog leaves the check pending for the GM. A dialog still open when the player releases the PC returns when they take it back.
- When a connected player leaves one of these on **Off**, the check waits in the GM's Combat Tracker with **Roll** and **Discard**. A chat line tells the GM and that player. The player gets no prompt and rolls the attribute from the sheet. The action that called for a consciousness roll goes ahead first. The GM's own **Off** still skips checks for NPCs and for PCs without a connected player.
- Rolling an attribute from the sheet answers a waiting injury check for that attribute. Death goes first, then knockdown, then the oldest of the rest, then a waiting contest. A groin wound is rolled without the -5, so add it in the modifier box for a male character. An action's **Roll** step and the opening check of a sequence answer waiting injury checks and contests in the same order. Run the sequence again to start it.
- The GM can drag an attribute from the PC's sheet onto a waiting injury check to roll it, and the same with a waiting contest. Players do not see injury checks in their own Combat Tracker.
- A recovery roll left waiting by a player's **Off** is cleared by that PC's next turn at the latest, and the effect stays. Marking a combatant Dead or Destroyed clears their waiting injury checks.
- Knockdown, recovery, death and consciousness rolls now add a separate bold chat summary showing the check result and final outcome. The original dice message remains in chat. Attack, contest and injury summaries show results the way skill rolls do, such as `[ Success! ] by 3`. Applied injury and healing name who caused them, followed by a line such as `[ 12 HP Lost! ]`, or `[ No Injury! ]` when a hit does nothing.
- A player character's automatic HT rolls after injury are thrown by its player's client, with the player's dice. The GM throws them when the player is not connected, or leaves before the result is back. A roll with no result after 30 seconds moves to the combat tracker at the next turn change or injury, or when the GM rolls a matching attribute from the sheet. Other injury rolls can proceed while a held action still waits for its consciousness result.
- The result of a player character's ordinary HT roll after injury is public. When the GM throws it on the player's behalf, the dice follow **Chat: Show GM rolls**. NPC checks follow **Chat: Show GM rolls**. Dice-tower and secret checks stay private.
- **Physical and mental stun (B420):** the Stunned condition is now two. Injury causes Physical Stun, recovered from on HT. Mental Stun is added from the Effects window and recovered from on IQ, or on Will with the Mental Stun (Will) button. The rolls come from the `RECOVER` part of each button, so a hand-typed `Physical Stun` is only a label. A combatant can have both, and rolls for each at the end of every turn. `IF: Stunned` and `IMMUNE(stunned)` work for either kind.
- "Turn: Show effects on notice" set to Conditions now lists only the conditions among a combatant's effects (Prone, Shock, Physical Stun and so on, by name). It listed nothing before.
- **Chat: Show results to players** uses the same choices and default as 5E. On **Friendly (Only)**, players still see the full summary of an attack between a friendly combatant and an enemy, and the friendly side's roll and outcome in such a contest, without the enemy's ability or a margin. It decides who sees the bold attack, contest and injury roll summaries, and replaces the **GURPS: Show Final Attack Results** option from earlier test builds. Automatic attack resolution now always adds a summary. Injury and fatigue amounts and effect details for non-friendly combatants stay with the GM under every setting. Secret and dice-tower applications, including their queued injury checks, stay with the GM.
- **Consciousness Roll:** this effect is added at the start of each turn at 0 HP or less, with the ACTN expiry. Its bearer rolls to stay conscious on their next ability, melee, ranged or defense roll, which ends the effect until their next turn. Moving their token on a map during their own turn calls for the roll too, once a turn. The roll follows the move, and a failure in Before Action mode puts the token back where it stood when the turn began. Doing nothing needs no roll. Its expiry setting can be changed (1/RD, ALL and so on) to change how often the roll is made.
- The "GURPS: Roll for Consciousness" house rule offers Before Action (the default, B419) and After Action. In Before Action, the triggering action waits for the manual or automatic consciousness roll. A success resumes it, and a failure drops it.
- House Rule option "GURPS: Graded Knockdown": Off (the default) or On. When On, a knockdown roll failed by 1 stuns, by 2 stuns and brings to the knees, by 3 also disarms, by 4 stuns, knocks prone and disarms, and by 5 or more knocks out.
- Death rolls are made before the knockdown roll of the same injury, one for each multiple of HP it passed. A death stops the remaining rolls. Any failed death roll kills a Mortally Wounded combatant (B423).
- Rolls waiting in the combat tracker are listed death rolls first, then knockdown rolls, then the rest in the order they were called for. Automatic rolls are made in the same order.
- Physical Stun and Mental Stun carry `SKIPTURN`: the stunned combatant's turn is skipped, and the recovery roll is still made at its end.
- Unconscious, Mortally Wounded, Dead and Destroyed skip their bearer's turn, set Move to 0 and stop attacks and active defenses (B374, B423). The Effects window has a button for each. When the ruleset adds one of them it also adds Prone, unless the combatant is already Prone or Supine.
- The dead, the destroyed, the mortally wounded and the unconscious now count for the CT's delete button, death markers and "Turn: Skip dead non-ally": a combatant with a Dead, Destroyed, Mortally Wounded or Unconscious effect that is switched on, one at -5xHP or worse who can die of it (no `IMMUNE(dead)`), or one unconscious from lost FP. Being at -1xHP or worse no longer counts.
- `IF:` and `IFT:` can check HP against a multiple: `IF: -2HP` (or `-2xHP`) holds at -2xHP or worse, and `-0HP` at 0 HP or less.
- A `Dead` or `Destroyed` behind a conditional counts for as long as the conditional holds, as in `Fragile; IF: -1HP; Dead; SKIPTURN`.
- `HT` and `CHECK` effects can filter on `knockdown`, `consciousness`, `death` and `recovery`, as in `Hard to Kill 2; HT(death): +2`. A recovery roll also matches the name of the condition, as in `IQ(stunned): +6` or `HT(nauseated): +2`. `resistance` matches the opposing roll in a Resistance contest.

### Combat and damage
- In the GM’s Combat Tracker, expand an NPC’s **Combat** section to find **Actions** beneath its weapons. The list includes standalone actions and configured ability and trait actions marked **Show in Combat**. Use the lightning button to run a sequence or click an individual step. Expand an action with its arrow to see the **Steps** cards. Use a card’s cog to inspect its settings. Edit actions on the NPC sheet.
- The GM can review one pending hit at a time under each combatant. Use the arrows to switch hits. The preview shows effective DR, penetrating damage, the wounding modifier and the projected HP, FP or CP change.
- Expand **Modifiers** for armor divisor, Hardened and Injury Tolerance. Edit **Injury** to override the result or use the calculated value again. **Resolve hit** processes a hit that causes no injury.
- Damage in parts, such as "1d imp, 2d cut", rolls each part as its own hit instead of one combined roll. A damage type after a comma, as in "6d cr, ex", belongs to the damage before it.
- The CT damage window works out DR by hit location from equipped defenses. Layered armor adds (B286). A **Suit** covers everything except the face and eyes, and a **Full suit** leaves the whole head bare.
- With automatic attack resolution on, a chat message tells the GM and the defending PC's player when an attack allows an active defense. For NPCs only the GM sees it.
- **No Defense** in the Combat Tracker and the player's defense prompt makes no defense. Every potential hit lands. With the GM's defense prompt **Off** (the default), the tracker shows no attacks waiting for a defense. A defense rolled from the sheet answers the latest attack on that character, and attacks still undefended when a turn ends are closed. For an NPC, the GM rolls it and automatic attack resolution must cover the attacker.
- Split DR follows the damage type. Items have a **DR Types** field that lists the types for each DR value in order, with `*` for all other types: DR `4/2` with `*/cr` is DR 2 against crushing and DR 4 against everything else. `pi` covers every piercing size, and DR `10` with `burn` stops only burning. Hover over DR on the **Combat** tab to see its types. The damage window names any armor whose DR Types are missing or do not fit its DR, and uses its first DR value.
- **Blunt trauma** (B379): put `*` after a DR value, as in `4/2*`, to mark flexible armor. A hit it stops completely does 1 HP for each full 5 points of crushing damage, or 10 points of cutting, impaling or piercing. `dbt` and `nbt` damage are supported (B104, B111), and rigid armor over flexible armor takes its share of the damage first. **Flexible armor** under **Modifiers** in the damage window is ticked for you from the DR at the hit location, and you can change it for each hit.
- Damage dice use the dice skin for their damage type.
- Weapon modes have a Skill field with defaults ("Broadsword, DX-5"), and the level follows the character's skills.
- Put `SKILL:`, `SPELL:`, `POWER:` or `OTHER:` before a name in an ability's defaults or a weapon's Skill field to pick that kind of ability. Without a prefix, a weapon uses the first match among skills, spells, powers, other abilities and attributes, in that order.
- Melee modes store base damage ("sw+2 cut") and show dice from current thrust or swing.
- Weapon modes show as cards on the Combat tab. Mode details have their labels beside the fields, and a locked sheet hides the empty ones.
- Control Points (CP) field in the CT for Technical Grappling.
- House Rule option "GURPS: Fatigue Below 0 FP Costs HP": Off (the default) or On. When On, each FP lost at 0 FP or below also costs 1 HP, and FP stop at -1xFP (B426).
- Rolls at an effective skill below 3 are not attempts and count as failures (B345). Active defenses, injury rolls and opposing contest rolls can still be made.
- House Rule option "GURPS: Treat Metres as Yards for Range": Off (the default) or On. When On, 1 metre on the map counts as 1 yard (B9) and 1 kilometre as 1,000 for every range penalty. When Off, metres are converted exactly. At 10 metres the Speed/Range Table gives -5 when Off and -4 when On.
- House Rule option "GURPS: Target SM on Attacks": Off (the default), Standard or Relative (Melee). Standard adds the target's SM to melee and ranged attack rolls against a target (B19). Relative (Melee) uses the target's SM minus the attacker's for melee attacks, with the bonus capped at +4 (GURPS FAQ 3.4.2.23), and the target's SM for ranged attacks. The modifier shows in the roll as [SM +1].

### Characters and items
- **NPC text import:** open the **NPCs** list and click **Import Text**. Paste a GURPS stat block from a PDF, web page or document, with the name on the first line and stats such as `ST: 16`, or `ST 16; DX 12` as in the Basic Set, and click **Import**. A new NPC opens with its stats, attacks, traits, skills and class filled in. A choice such as `Axe (2d cutting) or mace (2d+1 crushing)` gives a mode for each weapon. Extra DR for a location or damage type, such as `DR 2 (Skull only)`, is listed under **Defenses** on the **Combat** tab. If its location is blank, as for `DR 10 vs. heat/fire only`, add it in the damage window when it applies. The description, special abilities, notes and remarks such as `Parry: 10 (unarmed)` are on the **Notes** tab. Anything the import could not place is at the end of that tab, and chat tells you. Paste one creature at a time. If the text holds more, only the first becomes an NPC, and the rest is kept at the end of its **Notes** tab.
- Thrust, swing, Basic Lift, encumbrance weights and Move follow ST and Basic Move on sheets and NPCs (B15-17).
- Sharing an item to chat shows its armor and weapon stats.

## Changes
- thr and sw damage is worked out at roll time from current ST.
- Basic damage between table rows and above ST 100 follows the Basic Set.
- Ranges accept STx10, x10, ST*1.5 and ST+5.
- CT space and reach follow SM and weapon reach.
- **Token size by body shape:** add a letter to the SM of a PC, NPC or vehicle to size its token from *Pyramid* #3/77. `+5S` (sleek, such as a horse or dragon) is 11 squares or hexes, `+5B` (boxy, such as a bear or most vehicles) is 8, and `+5U` (upright, such as a giant) is 6. SM without a letter gives the same size as before, 10 for `+5`. The letter does not change attack rolls. The NPC text import keeps a letter that is in the text.
- Range to a large token is measured to its centre instead of its nearest square or hex. This applies to map pointers, automatic range penalties and `RANGE` checks.
- Token height counts toward range. A pointer between two tokens shows the straight distance, and its range penalty follows Firing Upward and Downward (B407), as automatic range penalties do. Firing up at a target 40 yards away and 10 yards higher counts as 50 yards, and firing down as 35. Beam weapons ignore height, so adjust those rolls by hand.
- Condition buttons time their duration on the bearer's turn.
- A Ctrl roll is secret for the GM. A player's goes to the dice tower when it is on.
- New inventory items start carried, and items with combat entries start equipped.
- Weapons, shields and armor that a character already has on the **Combat** tab also start equipped after the update, so nothing disappears from **Melee**, **Ranged** or **Defenses**. Their weight now counts toward encumbrance, so check Move and Dodge, and unequip what is not in use. This includes imported characters and pregenerated characters from older modules.
- **Reset Combat** in the Combat Tracker menu also clears targets, and no longer removes effects with a duration. Use **Clear Expiring Effects** in the same menu for those.
- Health shows Good at exactly half HP and Fair only below it (B421).
- The Advantages total includes perks.
- Updated for the current CoreRPG health, size and effect hooks.
- The Combat Tracker does much less work in large fights when a combatant is added, Speed changes, an effect is added or removed, or damage is applied.
- Existing campaigns update on load (data version 15).

## Fixes

### Rolls and combat
- Conditions such as `Cover(Heavy)` and `!Cover(Heavy)` work again with or without spaces around the brackets.
- Token icons for health conditions such as `IF Wounded` refresh when injury or maximum HP changes.
- Cancelling manual dice or dismissing an opposing check preserves limited effects and avoids `on use` charges. Two rolls made at the same time, or a roll made while a contest is waiting, cannot share a one-use effect.
- Damage, costs and gains a player rolls from an NPC sheet reach the GM.
- Repeated messages no longer apply the same manual cost, gain or effect charge twice. Costs with several dice rolls wait for every part.
- Held contests recheck visibility on reconnect. An earlier offer's dice or cancellation cannot answer a new offer. Opposing rolls below effective skill 3 now show the result in chat.
- Hidden participants keep their rolls private, even if you hide them while the dice are rolling. That includes the opening roll of a contest against them. A combatant added back to the tracker cannot inherit an earlier attack, damage, cost or gain.
- The GM calculates injury outcomes from the player's reported roll and effective score.
- A failed chat message no longer stops attack or defense resolution, damage review, healing or injury follow-ups.
- Repeated linked damage and healing results for the same step and target are ignored.
- Rolls from CT weapon and attack lines, including module NPCs, post results and apply damage.
- Damage with a space before the adds or armor divisor, such as "sw +2 cut" or "thr (2) imp", no longer counts them twice.
- Ongoing damage rolled at 0 or less shows the minimum of 1 in chat, the same as the damage applied. Crushing damage can still be 0.
- Weapon parry uses 3 + half skill, and "No" can't parry.
- Ammo is spent once per roll, not per target.
- An action held for a consciousness roll keeps the modifiers it was made with, and the next roll does not pick them up.
- **Current Turn** effects still end on the same combatant's turn after the turn order changes.
- **Reset Combat** restores Basic Speed when random initiative is off.
- The Combat Tracker's expiration button no longer offers **ENDNEXT**, which had no effect on an applied effect. Choose it before applying the effect.
- Global Effects update the Move, defenses and Party Sheet **Main** values of every combatant at once.
- Rapid fire reports hits only on a success, and never more than the shots left.
- Ranged rolls no longer open the map to measure distance.
- Damage dropped on the CT applies correctly.
- Injury applied to a vehicle lowers its HP in the CT, as it does for characters. Below 1/3 HP a vehicle gets Half Move & Dodge, and `MOVE` effects change a vehicle's Move.
- Hour and day effects from the library no longer tick down as seconds.
- Advancing several rounds stops rolling for stun recovery once the combatant has recovered.
- Adding an effect that is already running keeps the longer duration, whatever the time units, expiration or turn.
- Effect names and notes with a comma, such as "Undead, Greater", keep the space after it.
- Automatic range penalties no longer treat astronomical units, light years and parsecs as yards.
- Characters with equal Basic Speed act in order of DX even before the GM has opened the Combat Tracker, and a change of DX on the sheet counts at once.
- Turning **GURPS: Randomize Turn/Initiative order** off keeps the Speed typed for a vehicle or an NPC without a Basic Speed.
- Dragging an NPC or vehicle from the Combat Tracker onto the tracker to add another one gives the new one its own full Move, without the damage or injury checks that wait for the original.
- Damage, attacks and effects dropped on a rollable field or roll button in the Combat Tracker reach the combatant.
- Rolls against a value written with more than a number, such as a vehicle's ST/HP "50/70" or HT "11c", use the first number instead of 0.

### Damage window
- Quoted damage names still match effect filters and leave injury multipliers, Diffuse limits, damage pools and split DR unchanged.
- Toxic and fatigue damage ignores the extra DR 2 of the skull and no longer blinds an eye (B398-399).
- Fatigue damage meets the torso's DR whatever hit location is selected (B398).
- Toxic radiation damage (`tox rad`) no longer costs HP, because it gives a dose in rads instead (B105). Toxic radiation and affliction damage now show 0 injury, use up no effects on injury and ask for no injury dice.
- Effects against burning now affect the extra point of an incendiary hit, and those against the hit's own type no longer do (B433).
- The extra point of an incendiary hit costs HP even when the rest of the hit costs FP or Control Points, and it strikes the selected location with that location's DR, including the skull's extra DR 2, and its wound effects. An armor divisor and Hardened belong to the hit itself and do not change it (B381, B433). It counts even when the hit rolls 0 or less.
- `ex` and `exp` count as the same damage type in effect filters and split DR.
- Cutting damage causes knockback only when it fails to penetrate DR.
- Targets without ST now take 1 yard of knockback per full multiple of HP (B378). A powered vehicle uses its ST - 2, and an unpowered one, marked with a dagger, its HP (B462).
- Double knockback (`dkb`) doubles the yards of knockback, after rounding down, instead of the damage (B104).
- Retrying a delayed hit die ignores the old result.
- Injury is worked out when the window first opens for a target with DR 0.
- A PC's HP and ST are read from the character sheet.
- A fractional armor divisor, such as (0.5), treats DR 0 as DR 1 (B378). Any positive divisor works, such as (4) or (1.5), and Hardened lowers it to the next standard step (B47).
- Damage types are recognised whatever their capitals.
- A `DR` effect that takes DR below 0 no longer adds damage.
- Damage written without a space, such as "sw+2cut" or "sw+2cut(2)", keeps its type and armor divisor, and adds after the type count, as in "sw cut + 2".
- Dice that a weapon adds to thrust or swing count, so a chainsaw (sw+1d cut) and a monowire whip (sw+1d-2(10) cut) roll their extra die (B272, B274).
- A multiplier after the dice, thrust or swing, such as "1d+1 x 2 cr" or "swx2 cut", multiplies the whole roll.
- Damage copied from a book keeps its type: weapon damage and Damage steps accept words such as "1d+2 crushing" and "2d large piercing", as well as "cr.", "cut*" and "cr/cut".
- Damage and healing totals that come out as fractions are rounded down.
- Limits on injury from crippling and Injury Tolerance (Diffuse) apply to HP only, not to FP or CP.

### Characters
- Changing an unrelated attribute, or adding, renaming or deleting another ability, preserves manually edited weapon levels. Defaults also update when a two-letter ability changes.
- Character imports preserve current and maximum HP and FP when version information is missing. Missing current values use the maximum less any recorded injury or fatigue. Explicit zero and negative values are kept.
- Legacy imports retain languages, weapon modes and nonnumeric item prices. Ability type cleanup preserves custom suffixes and existing level adjustments.
- Characters missing their encumbrance table can recover Move, Dodge and weight thresholds from their basic attributes. Existing table entries keep their values.
- Point totals include all disadvantages and refresh on change.
- Hyphenated skill names (Fast-Talk) are no longer cut short.
- Will, Per and Tech skills recalculate.
- Skills, powers and other abilities that default to an attribute or another ability recalculate when it changes, including when it gains or loses its first point. A skill whose points are adjusted down to 0 no longer gives a default (B173).
- Defaults use the kinds of ability that fit. Without a prefix, a skill or technique defaults only to attributes and skills, a power also to other powers, and an Other ability to anything. Shield (Buckler) used the Shield spell's level if the character had no Shield skill. **A technique based on a spell or power now needs a prefix**, as in `SPELL: Fireball-2`.
- A technique can default to another technique that is itself at default, as Finger Lock does from Arm Lock (B232).
- The points of a skill, spell, power or other ability can no longer go below 0 on the character sheet.
- Changing an attribute or adding a skill is faster on a character with many skills.
- Points spent on a skill count from its best default, whether that comes from an attribute or a skill, and never lower it (B173).
- Characters from older versions keep their power levels, and the levels of skills and spells without a usable type, when their points change.
- Library skills, powers and other abilities dropped on an NPC use their defaults, including the NPC's own abilities. Techniques no longer arrive at level 0.
- PC wound and Fatigued statuses read correctly, and start below 1/3, not at exactly 1/3 (B419, B426).
- Encumbrance compares the exact weight carried, so 20.9 lb is over a 20 lb limit (B17). Limits also hold for very high ST. An Overloaded character has Dodge 3, or their Extra-Heavy Dodge if that is lower.
- Ranges based on ST round down, and a range you edit by hand stays as written when ST changes.
- Weapon defaults follow the Rule of 20 and need points in the other skill, as the sheet's own skills do (B173). Bonus Acc such as "2+1" is kept from items.
- Skill defaults, damage, Parry, Bulk and Size Modifiers can be copied from a book as printed, such as `DX–5, Flail–4, or Axe/Mace–3.` Printed minus signs and dashes, the word "or", a final period and an asterisk no longer break them.
- Weapons without Damage, such as nets, get a mode with their skill, reach, range and shots, so they can be rolled.
- A technique dropped on another attribute counts the skill it is based on. With DX 12, Feint (Broadsword) at 17 rolls against IQ+5 (B171).
- Basic Lift and encumbrance limits accept numbers such as 1,250 and .5. A limit of 1,250 counted as 1 lb.
- Dropping a weapon or shield on any section of an NPC's **Combat** tab adds it. Before, only a drop beside the matching section worked.
- Notes written on NPCs before v3.12.0 show again on the **Notes** tab. NPCs from release 3.0.0 keep their HP, FP, abilities, reaction modifiers and current injury.
- Treasure parcels no longer pick up a Move, a Dodge and hidden combat entries when their items change.
- Pregenerated characters from modules made for older versions are updated when they are added. NPCs, vehicles and effects in these modules are updated when the module loads, and stay updated after **Revert Changes**.
- Resources default to 0, and a maximum of 0 means no maximum. Typing a new minimum, maximum or level no longer changes the level before you finish.

### Interface
- Unidentified NPCs and vehicles without a public name show **Unidentified** in the player tracker. Restored entries use the public name in turn announcements.
- The Vehicles list of the library shows players the public name of an unidentified vehicle instead of its real name.
- Item and vehicle library views, including the Vehicles - By Type list of an exported module, no longer show players unidentified records. The GM still sees every record. The vehicle list shows Move and Move (G) instead of an empty speed column.
- Players who open an unidentified vehicle no longer see its statistics and notes, and sharing it to chat shows only its public name.
- The desktop combat list shows Basic Speed in place of position numbers, which had gaps where hidden combatants were.
- Combatants with the same turn position sort again as soon as initiative changes.
- Token health markers refresh when maximum HP or FP changes.
- The action icons in chat and on dragged dice have a new look. Death, knockdown, consciousness, recovery and contest rolls have their own icons. Attack summaries show whether the attack hit or missed. Requests, other summaries, and applied injury and healing share one notification icon.
- The item, vehicle and NPC library lists have their tooltips.
- The Type column in the library's list of powers is filled in.
- Minimized advantage, disadvantage and feature windows show their type in the tooltip.
- The "Delete Effect" CT menu entry shows its icon.
- The condition icons on tokens have a new look, with a colour for each kind of condition. All five Cover levels share one icon, and Crawling has its own. Effects named `Crippled (Arm)`, `Crippled (Hand)`, `Crippled (Leg)` or `Crippled (Foot)` show an arm or leg icon, and `IF: Crippled` matches them all.
- Sharing a library skill, spell or power to chat no longer repeats the "Type" line.
- The Cultural Familiarities heading on the character sheet is now **Cultures**, so that the add button no longer covers it.
- On unlocked PC and NPC sheets, the name headings of lists such as Skills, Advantages, Languages and Melee Combat line up with their rows. They were too far left.

## Removed
- The empty **Systems** and **Combat** tabs on vehicle sheets. Vehicle details, notes and combat tracker controls remain available.
- The second notes box of vehicles, on the **Main** tab. Its text is now on the **Notes** tab, followed by any text that was already there. Sharing a vehicle to chat includes both.
- The **Non-ID Name** row on the **Main** tab of items and vehicles. The same name is edited at the top of the window.
- The Half Move/Dodge checkbox on the sheet and combat tracker, replaced by the automatic effect.
- The effect unit button (SEC+/SEC/MIN/HR/DAY), replaced by the expiration button.
- The plain Cover condition button. Choose the level of cover from the **GURPS 4e Effects** module. `IF:` checks name the level too, as in `IF: Cover (Light)`.
- The Sickened and Spell condition buttons, replaced by Nauseated and Spell On, and the AoA, AoD, Committed, Reloading and Unready ones, replaced by effects in the **GURPS 4e Effects** module. `IF:` and `IMMUNE:` still recognise the names, with All Out Attack and All Out Defense written in full: `IF: All Out Attack` is true for any of its kinds.
