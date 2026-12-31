# Software specification

This document defines what the GURPS 4e ruleset must do. [ARCHITECTURE.md](ARCHITECTURE.md) explains how it does it. [EFFECTS_GUIDE.md](EFFECTS_GUIDE.md) is the reference for effect tags, filters, timing and action setup.

Page references such as B375 are printed page numbers in *GURPS Basic Set, Fourth Edition (Revised)*. The book decides every rule except the [house rules](#house-rules) below. If this document disagrees with the book anywhere else, ask.

## Scope

The ruleset gives a GM and players GURPS 4e character, NPC, item, vehicle, ability and trait records, a combat tracker, and rolls that apply the rules below. Automation speeds up the table. The GM can always review, override or resolve things by hand.

It does not include book text or a library of GURPS content.

## House rules

These differ from the Basic Set on purpose. Do not change them to match the book.

| Topic | Basic Set | This ruleset |
|---|---|---|
| Rapid-fire defense | A successful Dodge avoids one hit plus its margin of success (B375). No equivalent is given for Block or Parry. | Every active defense, including a weapon parry, avoids one hit plus its margin of success. The GM decides which defenses are allowed. |
| Critical bursts | A critical hit allows no active defense (B381). Bursts have no separate rule. | The first hit of a critical burst always lands. The defender can use an active defense against the rest. |
| Regular Contests | If both sides succeed or both fail, they roll again (B349). | Each side rolls once. If both succeed or both fail, the result is a tie. Continuing takes a new use of the action. |
| Contest cap | The attacker's effective skill is limited to the higher of 16 and the defender's resistance. This applies only to supernatural attacks resisted by a living or sapient subject (B349). | The cap is off by default, set per action to any positive whole number (16 to start) and available for every contest type. |
| Minimum score | A success roll below an effective score of 3 cannot be attempted, except for active defenses (B345). | Injury rolls and contest responses can also be attempted, because the character has no choice about making them. |
| Tied turn order | When PCs are involved, ties that remain after DX are settled at random at the start of combat (B363). | Friendly combatants go first, then the order is by name. It stays the same in every round. |
| Cover | Cover protects hit locations. Aiming at a half-exposed location or shooting through light cover takes −2, and rolling randomly for location takes no penalty. A target completely concealed by cover is attacked blind, typically at −10 (B407–408, B548). | Cover has five levels on the target. Very Light, Light, Medium and Heavy give ranged attacks −1, −2, −3 and −4 whatever the location. Full stops every attack against the target. |
| Token size | The Size Modifier Table gives a longest dimension, and large creatures and vehicles can fill several hexes (B19, B392). No rule turns SM into a hex count. | SM alone gives a square token as wide as the longest dimension, rounded down. A letter after the number gives the longer side of the footprint for that body shape in *Pyramid* #3/77, p. 4, at the low end of its range. [Records and sheets](#records-and-sheets) lists the sizes. |
| Defenses after stun | A stunned character has −4 to active defenses until their next turn, even if they recover at the end of this one (B364). | The −4 ends with the stun, as soon as the recovery roll succeeds. |

The GM can also turn these on. All are off by default.

| Option | Effect |
|---|---|
| Graded Knockdown | A knockdown roll failed by 1 stuns, by 2 also brings the character to their knees, by 3 also disarms, and by 4 stuns, disarms and knocks prone. Failure by 5 or more still causes unconsciousness. |
| Fatigue Below 0 FP Costs HP | Each FP lost at 0 FP or below also costs 1 HP, and FP stop at −1×FP. This is the book rule (B426), so the default differs from the book. |
| Treat Metres as Yards for Range | On a map in metres or kilometres, 1 metre counts as 1 yard and 1 kilometre as 1,000 for the range penalties of ability rolls, ranged attacks and the map's distance pointer. The book's "Game Metric" also rounds a yard to a metre (B9). Off converts exactly, at 1.0936 yards to the metre. Distances shown and other units stay the same. |

## GURPS mechanics

### Success rolls (B345–348)

- Roll 3d6 against the effective score. Equal or lower succeeds.
- 3 or 4 is always a critical success, 5 is at an effective score of 15 or more, and 6 is at 16 or more.
- 17 and 18 always fail. 18 is a critical failure, as is 17 at an effective score of 15 or less, and any failure by 10 or more.
- Below an effective score of 3 a roll cannot be attempted and counts as a failure. The [house rules](#house-rules) list the exceptions.

### Characters (B14–17)

- Thrust and swing come from the ST table. Basic Lift is ST²/5, rounded to a whole number at 10 or more.
- Encumbrance limits are 1, 2, 3, 6 and 10 times Basic Lift. Each level takes a fifth off Move and 1 off Dodge, with a minimum of 1 for both. A character carrying more than 10 times Basic Lift has Move 0 and Dodge 3, or the Extra-Heavy Dodge when that is lower.
- Dodge is Basic Speed without fractions, plus 3, minus the encumbrance level.
- Point totals cover attributes, TL, traits, languages, cultural familiarities and abilities.

### Abilities (B168–175, B229–230)

- Points in a skill, spell, power or other ability cannot go below 0. They buy Easy, Average, Hard and Very Hard skills at the book's costs. Improving from a default costs the difference between the two levels.
- An attribute above 20 counts as 20 for defaults. A skill default from another skill, including one listed for a weapon, needs points in that skill, after its point adjustment. A technique known only at default still gives a default to another technique (B232).
- A name in an ability's defaults uses only some kinds of ability. Spells have no defaults (B235).

  | List | A default can use |
  | --- | --- |
  | Skills, including techniques | Attributes, then skills |
  | Powers | Attributes, then skills and powers |
  | Other | Attributes, then skills, spells, powers and other abilities |

- A name in a weapon's skill can be a skill, spell, power, other ability or attribute.
- The first kind in these orders that has the name counts, even if that ability has no points. The best entry of a list still wins, as in `Shield, DX-4`.
- The prefix `SKILL:`, `SPELL:`, `POWER:` or `OTHER:` picks one kind, and works for every ability and weapon, as in `SPELL: Fireball-2` for a technique. Capitals do not matter in the prefix. An NPC's abilities have no kind, so any prefix and any default can use them.
- Average techniques rise 1 level per point. Hard techniques need 2 points for the first level.
- Wildcard skills cost triple a Very Hard skill and have no default.

### Attacks and defenses (B369–381)

- Attacks roll against the weapon skill with the shared modifiers and effects. Range and target size modifiers apply only when their options are on. Range is measured between the centres of the two tokens. When their heights differ, the range penalty adds a yard for each yard the target is above the attacker, or takes off half a yard for each yard it is below, down to half the distance over the ground (B407). A map in metres or kilometres uses the exact conversion to yards, unless the GM turns on [Treat Metres as Yards for Range](#house-rules). A map without units is measured in yards. AU, light years and parsecs give no range penalty.
- A ranged attack scores one hit, plus one for each full multiple of Recoil in the margin of success. Hits cannot exceed the shots fired times the projectiles per shot.
- Ammunition is spent when the dice are rolled. A blank ammunition field is not tracked.
- A weapon parry is 3 plus half the skill, rounded down, plus the weapon's modifier. A fixed positive number in the Parry field replaces it.
- A single critical hit allows no defense.

### Damage and injury (B104, B111, B161, B325, B378–381, B398–400, B47)

- Damage text takes the short damage types and the full words, such as `crushing`. Words it cannot read are left out of the dice.
- Damage has a minimum of 1, or 0 for crushing, after any effects on it.
- The armor divisor divides DR and rounds down. A divisor below 1 multiplies DR and treats DR 0 as 1. Each level of Hardened reduces the divisor by one step (B47), and a divisor between two steps drops to the lower one.
- Damage that penetrates DR is multiplied by any Vulnerability, then by the wounding modifier for its type, the hit location and any Injury Tolerance, and rounded once at the end, down by default. Any penetrating damage causes at least 1 injury. Damage Reduction then divides the injury, rounding up (B325).
- Armor with `*` after its DR is flexible. When it stops a hit completely, the target takes blunt trauma: 1 HP for each full 5 points of crushing damage stopped, or 10 points of cutting, impaling or piercing. No wounding multiplier or vulnerability applies.
- Double Blunt Trauma (`dbt`, B104) makes that 5 points for cutting, impaling and piercing, and gives burning and corrosion 1 HP for each full 10 points. No Blunt Trauma (`nbt`, B111) causes none.
- Rigid armor at the same location is worn over flexible armor, so only the damage that gets past it counts. A hit that gets through the flexible armor causes no blunt trauma, even if natural DR, the skull or a `DR` effect stops the rest.
- The skull adds DR 2. Toxic damage has no special effect on the skull or eyes, so it treats those as the torso but still meets the armor there. Fatigue damage ignores hit location, so it always counts as a torso hit and meets the torso's DR, whatever location is selected. Injury over HP/10 to an eye blinds it. A limb is crippled by injury over HP/2, and a hand or foot by injury over HP/3. Injury beyond the amount needed to cripple is lost.
- Injury over HP/2 is a major wound, as is a crippling injury or a blinded eye.
- Crushing damage, and cutting damage that fails to penetrate, knocks the target back 1 yard for each full multiple of ST − 2, or of HP for a target without ST, such as an unpowered vehicle (B462). `dkb` doubles that distance (B104).
- FP and Control Points have their own damage pools and never reduce HP directly.
- Incendiary damage (`inc`, B433) adds a linked point of burning damage. It strikes the selected location, even when the rest of the hit ignores location, and meets the DR there against burning. A DR that the GM enters counts for the whole hit, and later armor changes leave it alone. Choosing another location fills in the armor's DR again. It meets the effects against burning instead of those against the hit's own type. Those effects change that part alone. An effect that matches both parts acts once on their total, which is rounded once. The burning point always costs HP, even when the rest of the hit costs FP or Control Points or causes no injury. The hit's armor divisor and Hardened leave its DR unchanged (B381). On the skull it meets the extra DR 2 whatever the hit's own type. Its part of the injury can blind, stun or cripple like any burning attack, and the worse knockdown modifier counts.
- Radiation (`rad`, B105) causes no injury of its own. On a toxic attack the dose replaces the damage, so `tox rad` causes no injury, uses up no effects on injury and asks for no injury dice. The same goes for affliction damage (`aff`). `DR` effects still show in the damage window.
- `ex` (B269) and `exp` (B104) both mean an explosion, and filters and split DR treat them as the same type.

### Injury effects and rolls (B419–423)

- Shock gives −1 to DX and IQ for each HP lost, up to −4, through the end of the next turn. At 20 HP or more it is −1 for each full HP/10. New Shock merges with active Shock and leaves Shock that is switched off alone.
- The DX and IQ penalties of Shock, Tipsy and Drunk also lower Will, Per, and every skill based on DX, IQ, Will or Per. A technique counts as the attribute of its best default, followed through the skill it is based on. An attack counts as the attribute of its weapon skill, or DX when the sheet does not say, as combat skills are DX-based (B167). They lower all NPC Abilities, which record no attribute. Active defenses and the opposing roll in a Resistance contest are exempt, as defensive reactions (B421). The ruleset exempts every recovery roll as well, as recovery from mental stun uses basic IQ or unmodified Will (B360, B393).
- Below one-third of HP or FP, Move and Dodge are halved, rounding up. Below one-third of FP, ST is also halved.
- A knockdown roll against HT follows a major wound, or a head or vitals hit that causes shock. After a major wound it takes −10 for the skull or an eye, −5 for the face or vitals, and optionally −5 for the groin. Failure stuns and knocks down. Failure by 5 or more, or a critical failure, causes unconsciousness. A condition that the target is immune to is not added, and chat leaves it out.
- At 0 HP or less, acting needs a HT roll at −1 for each full multiple of HP below zero. Attacks, defenses, abilities, posture changes and movement all count as acting. Doing nothing needs no roll.
- Each full multiple of HP below zero needs a HT roll to survive. Failure by 1 or 2 leaves the character mortally wounded, or alive if they are immune to that. Once mortally wounded, any failure kills, including on the next of several rolls from the same injury. −5×HP is death and −10×HP is destruction. The dead gain nothing from a Gain step or `GAIN`.
- Stun recovery is rolled at the end of the turn, against HT for physical stun and IQ or Will for mental stun. It is an ordinary `RECOVER` part of the stun effects and has no rule of its own. [Effects](#effects) gives the rules for every recovery roll.
- Adding Unconscious, Mortally Wounded, Dead or Destroyed ends physical and mental stun and keeps new stun away. Adding stun never ends one of those four.
- Vehicles take no shock, and their injury rolls are left to the table.

### Contests (B348–349)

| Mode | Result |
|---|---|
| Quick Contest | A success beats a failure. Otherwise the better margin wins, and equal margins tie. An opening roll below an effective score of 3 always loses (B345). |
| Resistance | The actor must succeed and then beat the target. A failed opening roll ends the contest, and a tie means the target resists. |
| Regular Contest | The side that succeeds when the other fails wins. Anything else is a tie. |

- Regular Contests adjust extreme scores before comparing. If both are 6 or lower, or both 14 or higher, shift both so the lower becomes 10. If both exceed 20, scale them so the lower becomes 10.
- The margin of victory exists only in Quick Contests and Resistance.
- The cap limits the actor's opening score to the higher of the cap and the opponent's modified score. It never raises the actor's score or limits the opponent's.

### Turn order and reactions (B363, B560)

- Combatants act in order of Basic Speed, then DX.
- An option adds a random bonus to Basic Speed.
- Reaction rolls use the Reaction Table. Higher is better.

### Left to the table

The ruleset does not automate the following. Use a modifier, an effect or a manual adjustment.

- To-hit modifiers for hit location, Accuracy, rapid fire, Bulk and insufficient ST.
- Beam weapons, whose range ignores height (B407).
- Half damage range, malfunctions, explosions and the critical hit and miss tables.
- Fragments, radiation doses, surges, the HT roll to resist an affliction, DR lost to corrosion and setting a target on fire (B105, B269, B379, B414, B434).
- Falls, where rigid armor also counts as flexible (B431).
- The limit on melee damage from the weapon's minimum ST (B270).
- The encumbrance penalty of fencing weapons, Judo and Karate (B203, B208, B404).
- Repeated parries, weapon breakage and the limits on which attacks can be parried or blocked.
- Will rolls to act at 0 FP or less, bleeding and natural healing.
- The removal of the Shock, Tipsy or Drunk penalty from Fright Checks and resistance rolls made without a Contest step (B421), and from NPC Abilities based on ST or HT.
- Dropping held items after a failed knockdown roll. Chat gives a reminder.
- The double Shock of a male hit in the groin (B399).
- A vehicle's DR by location or facing, as in `5/3`. The damage window uses the first number (B463).
- Eyes that the natural DR of an NPC does not cover (B46). Edit the DR in the damage window.

## Functional requirements

### Records and sheets

- Editing a PC updates every value that depends on the change, including points, damage, Basic Lift, encumbrance, Move, ability levels and weapon ranges. Manual adjustments survive.
- Items supply weapon modes and defenses. Linked entries appear in combat only while the item is equipped, and keep their edits when it is unequipped.
- Each NPC or vehicle in the combat tracker is an independent copy of its record.
- The SM of a PC, NPC or vehicle sets the size of its token in squares or hexes. S (sleek), B (boxy) or U (upright), in either case and directly after the number as in `+1S`, sets the body shape. Any other text after the number is a note and changes nothing. The letter affects only the token, so attacks use the same SM with or without it. Editing the field resizes a token already on the map. The largest size is 100.

  | SM | No letter | S | B | U |
  |---|---|---|---|---|
  | Below 0 | 1 | 1 | 1 | 1 |
  | 0 | 1 | 2 | 1 | 1 |
  | +1 | 2 | 3 | 2 | 1 |
  | +2 | 3 | 4 | 3 | 2 |
  | +3 | 5 | 6 | 4 | 3 |
  | +4 | 7 | 8 | 6 | 4 |
  | +5 | 10 | 11 | 8 | 6 |
  | +6 | 15 | 16 | 11 | 8 |
  | +7 | 20 | 21 | 16 | 11 |
  | +8 | 30 | 31 | 21 | 16 |
  | +9 | 50 | 51 | 31 | 21 |
  | +10 | 70 | 71 | 51 | 31 |

- The GM can paste the text of a GURPS stat block to create an NPC. The import reads the stats, attacks, traits, skills, spells and class, across the line breaks of a PDF copy. The description, special abilities and notes go to the **Notes** tab. The wording left over from an attack goes to the notes of its weapon mode. A choice of weapons or damage types becomes one mode for each, and a skill choice adds every skill listed. A remark on a stat or skill, such as `Parry: 10 (unarmed)`, keeps its number on the sheet and the full text on the **Notes** tab. Speed, Move and DR are text fields, so a remark such as `Move: 6 (Air Move 14)` stays in the field. An SM keeps a body shape letter written in the text, such as `SM: +1S`. The import never works one out from a remark such as `(2 hexes)`. Other text that has no place on the sheet is kept under its own heading on the **Notes** tab, and chat says so. If the text holds more than one creature, only the first is imported and the rest is kept there. It also reads the short form of the Basic Set's animals, such as `ST 11; DX 12; IQ 6; HT 12.`, with or without point costs such as `ST 11 [10]`, even when a line breaks between a label and its number. If HP, FP or DR is not listed, HP is ST, FP is HT, and DR comes from the traits (B456). Remarks that do not limit where DR counts, such as `DR 4 (Tough Skin)`, still make it general DR, and Tough Skin and Flexible mark it as flexible, whether they stand with the DR stat or with a trait of the same DR. A label the sheet does not know, such as `Size: 2`, goes to the **Notes** tab, and the stats after it are still read. DR for a hit location or damage type, such as `DR 2 (Skull only)` or `DR 8 vs. cutting only`, becomes a defense entry and counts in the damage window. It is never general DR, whether it stands with the DR stat or with the traits, and counts once if both give it. An exception below the general DR that is not for a damage type, such as `3 (1 on face)`, cannot be a defense entry, so it is kept with the text that has no place. DR that depends on anything else, such as heat or magic, is listed without a location, so it does not count, and chat says so. Text without stats creates nothing.
- Numbers, skill defaults and damage on sheets and items can use a printed minus sign or dash, such as `DX–5` or `1d−2`. A list of defaults can be written as the book prints it, with commas, the word *or* and a final period.
- A character resource never drops below its minimum. Its maximum applies only when it is above the minimum.
- A locked sheet blocks editing but keeps rolls and actions usable.
- The party sheet shows and rolls checks for the group without copying character values into shared data.
- Sharing a record leaves out hidden fields and the details of unidentified items.

### Rolls and chat

- A tooltip or preview shows the score the roll will use. The attack, damage, half damage and parry buttons of a weapon mode always show it. Other rolls show it when effects change it. The defenses offered against a waiting attack show it to the GM and the player alike, and leave out any that cannot be rolled. Previewing never spends effects, ammunition or modifiers.
- A roll appears in chat before anything it causes, on the GM's and players' screens.
- The dice of a roll show an icon for its type. Death, knockdown, consciousness, recovery and contests each have their own. The icon on the dice shows the type of roll, never the outcome. An attack summary shows a hit icon when at least one hit lands and a miss icon otherwise, including a successful defense. Requests, other summaries, applied injury and healing, and automatic death share one notification icon. The opening roll of a contest keeps the ordinary roll icon, so it does not reveal a contest that players may not see.
- A disabled roll throws no dice and spends nothing.
- A player can roll from an NPC sheet they have open. Its damage, pool changes and `on use` charges reach the GM as they do from their own PC. Another player's PC is refused.
- Dropping or replacing a target never redirects a roll already in progress, including a Cost or Gain used outside a sequence.

### Combat automation

- Rolling damage never changes HP. The GM reviews each hit, with its location, DR and injury, and then applies or discards it.
- An attack resolved automatically adds one summary to chat. An undefended attack is reported only there.
- A resolved attack reports how many hits remain. Each remaining hit gets its own damage roll for every damage component, against the original defender.
- A defense rolled from the sheet answers the oldest waiting public attack from the targeted attacker. A target is needed only when several visible attackers are waiting. With the GM's defense helper off, it answers the latest attack instead. Turning the helper on or off also applies to attacks already waiting. Only the GM can answer for an NPC. With the helper off, public attacks on an NPC wait only while Automate Attack Resolution covers the attacker. Secret attacks and those involving a hidden combatant are answered only from the helper, even if the combatant is hidden after the attack. With the helper off, the GM can still answer from the sheet for a defender hidden after the attack, and the result stays with the GM.
- The defender can choose a defense, choose No Defense or leave the attack waiting. With the GM's defense helper off, attacks still waiting when a turn ends close without a result.
- A character with a consciousness roll due either rolls before the action, which is held and cancelled on failure, or after it, depending on the option. It is always after for the PC of a player whose consciousness option is Off. A check rolled from the party sheet counts as an action.
- Turning an automation option off never blocks manual play.

### Actions and sequences

- An action is an ordered list of Roll, Contest, Cost, Gain, Damage and Effect steps. It can stand alone or be linked to a trait or ability. NPCs use their Abilities rows and one shared Traits action.
- Rolling a linked ability from its own entry, or using Run, starts the sequence. The dice button in Combat rolls only the ability. A player can start sequences only for their own PCs. On any other sheet, a linked ability makes only its own roll and Run says why nothing starts.
- Dragging Run onto a combatant's tracker entry or token starts the sequence with that combatant as its only target, including for the opening roll. Nothing starts until the drop.
- The opening roll or contest selects Success, Failure or Tie steps. Always steps run on every outcome. Manual steps run only when used directly.
- Each Cost, Gain, Damage and Effect step applies to Self or Targets. Self applies once to the actor. Targets are fixed when the sequence starts. An empty target list never means everyone. Without a target, a Targets step is skipped and the Self steps still run.
- A Cost or Gain step names an amount and one or more pools in priority order: HP, FP, Control Points or a resource on a PC sheet. It follows the same pool rules as the `COST` and `GAIN` effects, but takes no timing, condition or bracketed value.
- A cost is paid in full or not at all. If nobody the step applies to can pay, the remaining steps of that use are skipped. In a Contest or with Range on, that is one target's steps, unless one roll covers all targets. Other queued uses still run.
- A Contest directly follows the opening roll. Each opponent gets a separate opening roll, contest and set of follow-up steps, unless one roll covers all targets. A missing or ambiguous opposing check stops only that opponent's contest.
- A Roll step can have its own cap on its final score. It is off by default.
- A linked ability's own roll and every Roll step have a Range setting: Off (the default), -1/Yard or Speed/Range Table. The ability's setting sits on a fixed **Opening roll** row above its steps, and works even when there are no steps. It ignores the **Apply Range Penalties** option.
- -1/Yard takes -1 for each yard beyond the acting character's Reach, with part yards rounded up (B239). It uses the straight-line distance. The longest number in the Reach field counts, and C or a blank field is 0. At 10 yards the modifier is -10 with Reach C, -9 with `C, 1` and -6 with `1-4`.
- Speed/Range Table uses the same distance as a ranged attack and ignores Reach.
- Range is measured when the dice are thrown, to the selected combatant or the one the roll is dropped on. A follow-up Roll measures to the target of the opening roll. If a roll with Range off and no Contest covered several targets, a follow-up Roll has no range modifier.
- With several targets selected, a roll with Range on is normally made once for each, in the order selected. Each roll has its own range, result, margins and run of the steps, so a Cost on Self is paid once per target. The modifier stack applies to every roll. A consciousness check that is due is made once for all of them. The acting character can be one of the targets, without a range modifier, but never opposes their own Contest. With Range off and no Contest, one roll covers every target.
- Each of these rolls names its target in chat, unless the target is hidden. Only the roll at a hidden target, and the steps that follow it, stay with the GM.
- The modifier counts before the Roll cap and the Contest cap. There is none without a target, against oneself, across different maps or on a map whose units have no yard conversion.
- Range never changes an opponent's roll in a Contest, an injury check, a waiting check answered from the sheet, a party sheet roll or a relative skill roll.
- Effects can use the margins of success, failure and victory for amounts and durations. A step that needs a missing margin is skipped, and the rest continue.
- Late, repeated or cancelled results never apply, even if the same character has been removed and added again.

### One roll for all targets

- **One roll for all targets** is a checkbox on the opening roll, off by default. It shows only when Range is on or the action has a Contest, and counts only while it shows. Hiding it keeps its value.
- When it is checked and several targets are selected, one set of dice is compared with a separate score for each. With one target or none, or when the roll is dropped on a combatant, it changes nothing.
- Each target has its own range modifier, caps, outcome and margins. A Targets step runs for each target whose outcome matches, and an effect uses that target's margins.
- In a Contest, each opponent makes their own opposing roll. No step runs until every opponent has a result or has dropped out.
- An opponent drops out if they have no usable check, their check is disabled, the GM's option is Off, the contest is discarded or cancelled, or they leave the tracker. No step runs for them and they don't count for Self. The same goes for any target that leaves the tracker before its steps are queued. If nobody is left, no step runs.
- Self steps run once. The outcome is Success if any target succeeded, otherwise Tie if any tied, otherwise Failure.
- Self steps use the margins of one target, the best. That is the one with the best outcome, then the highest margin of victory in a won Contest or otherwise the best margin on the opening roll, then the one selected first. A Regular Contest that lowers or raises both scores uses the margin after that adjustment.
- A Self effect with a filter on targets counts only the targets whose outcome matches the step.
- A follow-up Roll counts as a Self step and never chooses a branch. With Range on, it shows a line for each target.
- Steps keep their order. A Cost, Gain or Damage step on Targets is one step for all the targets that match. When nobody can pay a Cost, the remaining steps are skipped for every target.
- The roll spends each limited effect once. It ignores effects that depend on one particular target.
- Chat shows the dice once, then a line for each target with its range, score and result.
- If any target is hidden, the whole roll and everything after it stay with the GM. If the GM makes one opposing roll in secret, all the steps stay with the GM.

### Effects

- EFFECTS_GUIDE.md defines the syntax and results. Effects saved by a released version must keep their meaning.
- Filters go in brackets after the tag. A comma means "or", a second bracket means "and" and `!` excludes. Unquoted words are keywords and quoted words are names.
- Capitals never matter, except that a tag without capitals or brackets needs a clear amount, or a whole roll after `Recover:`, so that notes such as `Move: 6` and `Recover: 1 per hour` stay notes.
- A part that cannot be read, or that ends with an unknown condition, never applies and keeps its text. Chat reports the mistakes in an effect when it is added, with the effect's own privacy.
- Chat messages for an effect that is added, refused by immunity, changed over at `AFTER` or expired follow each user's own **Effect: Short summary display** option. **On** shows the first part of the effect, with `*` if there are more. **Off** shows the full text. The GM's and players' settings do not affect each other.
- A `DMG` amount can count the dice of the weapon's own damage, before any dice that effects add.
- Rolls multiply, then add. Damage and injury add, then multiply. Effects do not change Cost and Gain rolls. Both round down unless the effect says otherwise. Damage Reduction rounds up.
- `REACH` changes the bearer's Reach, never below 0. Parts without filters and parts that match the roll change the -1/Yard modifier. Parts without filters and `REACH(melee)` change the circle around the token and the Reach in the tooltips. The Reach fields always show the value as typed.
- A roll uses its `REACH` effects only when together they change its range modifier.
- Each roll spends at most one use of a limited effect, when the roll or hit resolves.
- `COST` and `GAIN` change a pool directly: HP, FP, Control Points or a resource. `TAKEDMG` deals a hit that DR, damage types and injury rolls apply to. All three act on the bearer when the effect is added, used, at the start or end of each turn or when it expires.
- An effect with parts at the start or the end of a turn that the GM sets to skip one use misses those parts for one turn, and does nothing else in the meantime. Nothing else uses up that skip. Its duration still runs, and its parts for expiry still act. An effect limited per turn or round has the same state once it is used up, and its parts at the start or the end of a turn still act.
- A global effect has no bearer. Its parts act at the start or end of each combatant's own turn and on the combatant who used it, and never when it is added or expires. It cannot ask for a recovery roll.
- A damage word in quotes is a damage type of the table's own. It counts for filters, and changes neither the pool nor the wounding modifier.
- All of an effect's costs with the same timing are paid, or none are. Unpaid costs also stop its gains with that timing.
- A limited use is reserved when a roll is prepared, spent when the roll resolves and freed when it is cancelled. While it is reserved, no other roll on any computer can use or be charged for it.
- `on use` charges once per real roll, on the GM's computer. Parts after `AFTER` are not charged until the effect changes over. Previews, disabled rolls and knockdown, consciousness and death rolls never charge.
- `RECOVER` names an attribute and an optional modifier. The bearer rolls at the end of each of their turns, or at the start with `on start`. A success removes the whole effect without expiring it. A failure, or a check that is discarded or cleared, leaves it. A waiting check goes when no active effect has that recovery roll any more.
- Any effect can carry `RECOVER`. No condition gets a recovery roll from its name.
- Effects with the same name and the same recovery roll share one roll, and a success removes them all.
- A recovery roll follows the injury roll options, prompts, privacy and chat summaries. It counts the names of the effect's conditions as filters. It stays with the GM if every effect it can end is GM-only.
- An unconscious or mortally wounded combatant still makes recovery rolls. A dead or destroyed one does not.
- `SKIPTURN` waits for a recovery roll at the start of the turn on the same effect. The tracker stops on the bearer. A success gives them their turn and a failure passes it on without the GM. If nobody else can act, failures start one new round at most, then the tracker stays on the bearer until the GM moves on. The tracker never waits when no roll would be made, or when anything else skips the turn. It decides this before the parts at the start of the turn act. If the effect's duration runs out as the turn starts, the turn is lost without a roll. If the GM moves on first, the bearer has not recovered.
- Automatic conditions are added and removed as HP and FP cross their thresholds.
- Reset Combat keeps effects with a duration. The tracker's Clear Expiring Effects removes them.

### Multiplayer and privacy

- The GM's computer decides and applies every shared result. Anything a player's computer sends is a request that must be checked.
- Prompts go to the active owner of the PC who acts: the defender for defenses, the attacker for damage, the responder for contests and the injured PC for injury rolls. The GM handles everyone else.
- Secret rolls, dice tower rolls and rolls involving hidden combatants stay with the GM. Hiding a combatant also covers its rolls already in the air and injury rolls it has queued. A roll thrown while a combatant is hidden stays with the GM even if the combatant is revealed before the dice land.
- Follow-up rolls, costs, gains, damage and effects in a sequence belong to whoever started it. A contest's opposing roll belongs to whoever answers for the opponent.
- When a player starts a sequence, their computer throws the dice for its follow-up rolls, costs, gains and damage as soon as each step is due. Their roll automation options do not apply. The GM's computer prepares each roll, checks the dice and applies the result. It throws the same prepared roll itself if the player disconnects or releases the PC, or if the roll is secret.
- Closing the manual dice window for a follow-up roll stops the remaining steps.
- Hiding the GM's dice also hides the follow-up rolls, costs, gains and damage of a sequence the GM starts, but not the effects it adds. A visible PC's player sees an effect that a visible NPC's sequence or contest adds, unless it was secret. Hiding the dice never hides a player's rolls, and players still get their public prompts. The prompt never shows the GM's result. Attack and contest summaries are still sent.
- CoreRPG's **Chat: Show results to players** option decides who sees a public attack, contest or injury summary. On **Friendly (Only)**, an attack involving one friendly combatant still shows its full summary, and such a contest shows players only the friendly side's roll and outcome, without the enemy's ability or any margin. An enemy's failed Resistance opener then shows players nothing. It never reveals a private result. It also never starts, stops or hides a roll, prompt or follow-up step. A defense prompt leaves out the hit count when the attack's result is restricted.
- Private names, scores, margins and conditions never appear in public chat, prompts or summaries.

- When a connected player's option is **Off**, their injury checks and contest responses wait in the GM's combat tracker, whatever the GM's own option. The player gets no prompt, even after changing the option. The GM can roll or discard them. The player's tracker shows nothing. The player settles a check by rolling the matching attribute or skill from the sheet. A consciousness check held this way never delays the action, even if the player has changed the option since. A contest held this way keeps waiting if the player disconnects or releases the PC, and whoever plays the PC next can answer it from the sheet. Dice thrown before the PC was released no longer count.
- A chat request tells the GM and that player when a roll starts waiting this way. A contest waiting for the GM's own answer is announced to the GM only.
- When an option ends a waiting contest without a result, chat tells the GM and the responder's active player. Only the GM hears about a secret contest or one with a hidden combatant.
- Every chat request and result has a sender line. Attacks and contests name both sides, with whoever began it first. Injury checks name only the injured combatant.
- A request then gives its type and what to roll. A contest request names the ability used only in the GM's copy.
- A result then gives its type and its outcome, written like a skill roll: `[ Success! ] by 3`.
- Applied injury, healing and control points use the same layout: `[ 12 HP Lost! ]`. A hit that causes none says so to the GM and players alike. The sender line names the source when it is known. A hidden source is never named to players.
- While Automate Attack Resolution covers the attacker, a chat request announces each attack waiting for an active defense. Otherwise there is no defense request or result in chat. It goes to the GM and the defending PC's active player. The GM alone sees it for other defenders, secret attacks and hidden combatants. It never gives the hit count. Within that scope, a public attack is announced whatever the defense options say. Private attacks are announced only while the GM's option is **Prompt**.
- A recovery check held this way is cleared, with a chat line, when that PC's next turn starts, even if an option has changed since. If nobody acts between two of the PC's turns, it waits until the end of the second one. A check from the start of a turn is cleared when that turn ends, or at the next turn if this one was skipped or a failed recovery roll passed it. A new check for the same recovery replaces the old one. Dice already thrown when a check is cleared still count. Nothing else is cleared by a turn, because a dropped death, knockdown or consciousness check would count as a success.
- A matching attribute rolled from a combatant's sheet answers a waiting injury check, by the player or the GM and with **Off** or **Prompt**. Only the GM can answer one for a hidden combatant. Closing the manual dice window, or entering dice that cannot be a 3d6 roll, leaves the check waiting. An automatic check then moves to the GM's combat tracker. Death goes first, then knockdown, then the oldest of the rest, then the oldest waiting contest. A second roll skips checks whose dice are already thrown, unless nothing else matches. The check keeps its own modifier. An action's Roll step does the same. An opening check that answers a waiting check does not start its sequence, and chat says to run it again. Later rolls in a running sequence and party sheet rolls never answer a waiting check. A groin check is rolled without its -5 this way, so the roller adds it on the modifier stack if it applies.
- A player's plain 3d6 answers their oldest waiting contest against a fixed number, with **Off** or **Prompt**. The dice thrown are the ones used. A whole-number modifier on them adds to the number to roll under, as on any other check, and to an opponent-based contest cap. Any other formula is an ordinary roll. Contests are answered in the order they arrived. Other loose dice, dice tower rolls and the GM's loose dice never answer a contest.
- When the GM drops an attribute from the PC's sheet onto a waiting injury check, it makes that check, with its own modifier. The GM can also drop the matching attribute or skill onto a waiting contest. A roll the GM makes secretly keeps the check or contest secret. Any other check from that PC is refused with a reminder.
- Death checks come first in a combatant's list. Dying clears that combatant's other injury checks.

Closing or skipping a prompt has these results.

| Prompt | Closing it or choosing not to roll |
|---|---|
| Defense | The attack keeps waiting. The player can use the sheet or the GM can roll. |
| Damage | The request ends without a roll. |
| Contest | The roll passes to the GM, as it does if the player disconnects. If the GM's option is **Off**, the contest ends without a result. |
| Injury | The roll waits in the GM's combat tracker, along with any held action. |

An injury prompt still open when the player releases the PC opens again when they take it back. One they closed does not.

### Saved data and compatibility

- Campaigns from data version 3 onward open without losing data. New formats need a conversion, tested on copies of older campaigns.
- On characters saved before v3.20.0, every item with a combat entry becomes equipped, so that its entry stays in combat. Its weight then counts toward encumbrance.
- Database paths, option values, roll types and message fields are used by saved campaigns. Keep them unless there is a conversion.
- Hotkeys saved by v3.19.2 keep working. A weapon's attack hotkey rolls against its current level.
- Compatibility with extensions is not a requirement. The ruleset follows CoreRPG and may change or remove its own functions.

## Options

The GM sets these for the campaign.

| Option | Choices | Default |
|---|---|---|
| Automate Attack Resolution | Off, All, PCs Only, NPCs Only (by attacker) | Off |
| Automate Contest Resolution | Off, All, PCs Only, NPCs Only (by initiator) | Off |
| Automate Injury Resolution | Off, All, PCs Only, NPCs Only (by injured character) | Off |
| Apply Automatic Conditions | Off, On | On |
| Roll for Consciousness | Before Action, After Action | Before Action |
| Target SM on Attacks | Off, Standard, Relative | Off |
| Randomize Turn/Initiative order | Off or a choice of dice | Off |
| Graded Knockdown | Off, On | Off |
| Fatigue Below 0 FP Costs HP | Off, On | Off |
| Treat Metres as Yards for Range | Off, On | Off |

The GM and each player set these for themselves.

| Option | Choices | Default |
|---|---|---|
| Apply Range Penalties | Off, On | Off |
| Automate Active Defense Rolls | Off, Prompt | Off |
| Automate Damage Rolls | Off, Prompt | Off |
| Automate Contest Rolls | Off, Prompt | Off |
| Automate Death, Knockdown, Consciousness and Recovery Rolls (one each) | Off, Prompt | Off |

Prompt asks first. On, which rolls immediately, is temporarily unavailable for damage, contest, death, knockdown, consciousness and recovery rolls. Off leaves the roll to manual play. A player's injury checks and contest responses then [wait in the GM's combat tracker](#multiplayer-and-privacy). PCs Only and NPCs Only leave out vehicles. CoreRPG's own options for showing health, results and GM rolls also apply.

## Worked examples

Use these as acceptance checks.

| Situation | Expected result |
|---|---|
| Roll 5 against 14, then 15 | Success, then critical success |
| Roll 17 against 15, then 16 | Critical failure, then failure |
| 10 cutting damage to a torso with DR 4, on a target with 14 HP | 6 penetrates, 9 injury, a major wound, 5 HP left |
| RoF 5, Recoil 2, skill 16, roll 8 | 5 hits |
| The same burst against Parry 12, roll 10 | 3 hits avoided, 2 land |
| A critical burst against a critical defense | Exactly 1 hit lands |
| A 12 HP character drops to 6 HP, then 5 | Health shows Good, then Fair (B421) |
| A 12 HP character drops to 4 HP, then 3 | Half Move and Dodge starts at 3 |
| Reach C, a spell at 14 set to -1/Yard, target 10 yards away | Roll against 4 |
| The same with `Staff; REACH(spell): +2` | Roll against 6 |
| The same spell without the staff, with three targets selected, 3, 5 and 8 yards away | Three rolls, against 11, 9 and 6 |
| The same with One roll for all targets, and a roll of 8 | Success by 3, success by 1 and failure by 2. Success steps on Self run once, with the margin of 3. |
| Contest cap 16, skill 20, against Will 12, then 18 | Roll against 16, then 18 |
| Regular Contest where both sides succeed | Tie, with no second roll |
