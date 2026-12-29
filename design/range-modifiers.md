# Range modifiers on action rolls: implementation plan

Written against commit `4fe2abb` (v3.20.0). The design below was agreed with Brian. Mockup: `range-modifiers.png`, beside this file. Items marked **Assumed** fill a gap Brian has not ruled on. Implement them as written and list them in the final report.

## How to run this plan

Start Claude Code in the `GURPS-4e-FG-Ruleset` folder and paste one prompt per run. A workflow can't stop to ask a question, so the feature is split into runs with a review between them. Runs 1, 1b, 2 and 3 are done.

1. `ultracode: carry out Run 1 of design/range-modifiers.md. Create the local branch range-modifiers first and commit there when its gate passes. Don't push.`
2. `ultracode: carry out Run 1b of design/range-modifiers.md on the range-modifiers branch. Commit when its gate passes. Don't push.`
3. `ultracode: carry out Run 2 of design/range-modifiers.md on the range-modifiers branch. Commit when its gate passes. Don't push.`
4. `ultracode: carry out Run 3 of design/range-modifiers.md on the range-modifiers branch. Commit when its gate passes. Don't push.`

Rules for every run:

- Every agent reads `AGENTS.md`, this file, and [Easy to break](../ARCHITECTURE.md#easy-to-break) before it starts. It then reads the parts of the specification and architecture that cover its task.
- **One agent edits at a time.** The work meets in `manager_ability_sequence.lua`, `manager_ability_action.lua` and `record_char_actions.xml`, so parallel edits would conflict. Use parallel agents for reading, test design and review only.
- Reviewers get the diff and this file, not the implementer's reasoning. Fix a finding only after a second agent confirms it against the code.
- Check line numbers and function names before relying on them. If the code contradicts this plan, keep the agreed behaviour, choose the smallest change that delivers it, and report the difference.
- If agreed behaviours conflict with each other or with the Basic Set, stop the run and report it.
- After a failure, rerun only the affected suite while fixing it. Run the full suite once at the gate.

Tests run from the repository root with `python tests/run.py`. In a separate worktree, pass the full path of `CoreRPG.pak` as the first argument.

## Agreed behaviour

### Range setting

| Setting | Stored value | Modifier for each target |
|---|---|---|
| Off (default) | blank | None |
| -1/Yard | `yard` | -1 per yard beyond the acting character's Reach, part yards rounded up |
| Speed/Range Table | `table` | `ActionRanged.getRangePenalty` |

- A linked skill, spell, power or Other ability, and an NPC ability, has a fixed **Opening roll** row at the top of its step list. The row can't be deleted, moved or renamed. It holds the setting for the ability's own roll.
- Every Roll step has the same setting. This covers standalone actions, Traits and follow-up Rolls.
- The setting works without any other step. It applies to the sheet entry, Run, the dice button in Combat, and a Roll step used alone.
- It ignores the **Apply Range Penalties** option (`AUTORANGE`), which stays for ranged attacks.
- Range is measured when the dice are thrown, from the acting character to each target.
- **-1/Yard starts beyond Reach.** Subtract the longest Reach in the acting character's own Reach field (`traits.reach`) from the distance. C or a blank field counts as 0, and a target within Reach takes no penalty. An adjacent target is 1 yard away, so it takes -1 at Reach C and nothing at Reach 1.

  | Reach | Target 10 yards away |
  |---|---|
  | C | -10 |
  | C, 1 | -9 |
  | 1-4 | -6 |

- A `REACH` effect on the acting character changes the Reach used here. See [Reach effects](#reach-effects).
- The modifier counts before **Cap roll** and the Contest cap. Chat shows it as `[Range -5]`. A modifier of 0 shows nothing.
- There is no modifier without a target, against yourself, across different maps, or on a map whose units have no yard conversion.
- It never changes an opponent's Contest roll, an injury check, a waiting check answered from the sheet, a party sheet roll, or a relative skill roll.

**Assumed:**

- `yard` uses the straight-line distance, the first value of `getDistanceBetween`. `table` uses the effective range, the second value, as ranged attacks do (B407).
- Reach changes only -1/Yard. The Speed/Range Table uses the full distance, as ranged attacks do.
- Vehicles have no Reach field, so theirs counts as 0.
- Distance to the edge of an area spell and Long-Distance Modifiers (B239, B241) are left to the table.

### Metres as yards (house rule)

A new option under **House Rules**, **GURPS: Treat Metres as Yards for Range**, is Off by default. The GM sets it for the campaign. When it is On, 1 metre on the map counts as 1 yard for range penalties, which is the "Game Metric" rounding on B9. When it is Off, metres are converted exactly (1 m = 1.0936 yd), as now.

| Roll on a map in metres | Off | On |
|---|---|---|
| -1/Yard, Reach C, target 1 m away | -2 | -1 |
| -1/Yard, Reach 1, target 1 m away | -1 | None |
| -1/Yard, Reach C, target 10 m away | -11 | -10 |
| Speed/Range Table, target 10 m away | -5 | -4 |

It changes every range penalty the ruleset works out from the map, so that they always agree:

- **-1/Yard** and **Speed/Range Table** on ability rolls and Roll steps.
- Ranged attacks, when **Apply Range Penalties** is on.
- The penalty shown on the map's distance pointer, when the map shows range modifiers.

It changes nothing else. The pointer still shows the distance in metres, and token sizes, movement and maps in other units stay the same. Reach is still in yards, so with the option on, Reach 1 covers 1 metre.

**Assumed:** kilometres follow the same rule, so 1 km counts as 1,000 yards. Otherwise the same distance would give a different penalty on a map in kilometres.

### Reach effects

A new effect tag, `REACH`, changes the bearer's Reach wherever the ruleset uses Reach, subject to its filters. It covers cases the Reach field can't, such as a staff that extends spells but not other abilities. The Basic Set gives a two-yard staff exactly this benefit (B240).

| Effect | Result for a Reach C caster, target 10 yards away |
|---|---|
| `Staff; REACH(spell): +2` | Spells take -8. Everything else takes -10. |
| `REACH: +2` | Every ability takes -8 |
| `REACH("Hypnotism"): +2` | Only Hypnotism takes -8 |

| What uses Reach | Which `REACH` parts count |
|---|---|
| -1/Yard on an ability roll | Unfiltered parts, and parts whose filters match the roll |
| The Reach after effects in the sheet and tracker tooltips, and the reach circle around a token | Unfiltered parts, and `REACH(melee)` |

These are the only places the ruleset uses Reach. Melee attacks don't check distance, and a weapon's own Reach is only text, so `REACH` changes neither. Anything added later that depends on Reach must use the same lookup. The Speed/Range Table doesn't use Reach.

- The name goes first, as in every other effect. Text after the amount, as in `REACH(spell): +2 "Staff"`, stays a mistake that chat and the Effect Builder explain.
- A comma means "or" and a quoted name matches the ability being rolled, as on other tags. `REACH(spell, "Staff"): +2` therefore covers every spell, plus any ability named Staff. It doesn't check for a staff in hand, because an ability roll doesn't know which weapon is held.
- Filters are `melee`, `attribute`, `skill`, `spell`, `power`, `other`, `ability`, `tech`, the attributes, and quoted ability names. For an ability roll they match the same words and names as `CHECK` does.
- It accepts a number, `x`, `/` and `=`, in the usual order: set, multiply, add. The result is never below 0. It doesn't accept `disabled` or dice.
- Several matching effects add together.
- Limited uses, durations, `on use` parts, targeting and conditions follow the standard effect rules in the guide. A roll uses the effect only when it changes that roll's range modifier.
- With one roll per target, each roll counts separately. A **One Roll** effect therefore helps only the first target. With one roll for all targets, it helps them all and is spent once.
- Displays, previews and cancelled rolls never spend a use.
- The Reach field on the sheet and the tracker always shows the value as typed. Its tooltip gives the Reach after effects.

**Assumed:** the tooltip gives the longest Reach as one number, so `C, 1` with +2 gives 3.

### Several targets

**One roll for all targets** is a checkbox on the opening roll, unchecked by default. It shows only when Range is on or the action has a Contest.

| Opening roll | Result with several targets |
|---|---|
| Range Off, no Contest | One roll with one result, exactly as now |
| Range on or a Contest, unchecked | One roll per target, each with its own range and its own run of the steps, as Contests work now |
| Range on or a Contest, checked | One roll compared with a separate score for each target |

With one target or none, the checkbox makes no difference. A drop on a combatant uses that target alone.

### One roll for all targets

Hypnotism 14 at -1/Yard, from a character with Reach C, with a roll of 8:

| Target | Range | Score | Result |
|---|---|---|---|
| Goblin | 3 yd | 11 | Success by 3 |
| Orc | 5 yd | 9 | Success by 1 |
| Troll | 8 yd | 6 | Failure by 2 |

- Each target has its own outcome, caps, `[MOS]`, `[MOF]` and `[MOV]`.
- **Targets** steps run for each target whose outcome matches **Run on**, using that target's margins.
- **Self** steps run once. The outcome is **Success** if any target succeeded and **Failure** if none did. They use the best target's margins.
- In a Contest, each opponent makes their own opposing roll. No step runs until every opponent has a result or has dropped out.
- Steps keep their list order. If nobody can pay a Cost, the remaining steps are skipped for every target.
- Chat shows the dice once, with a score and result line for each target.

**Assumed:**

- If no target succeeded but at least one tied, Self steps use **Tie** instead of **Failure**.
- The best target has the best outcome, then the highest margin of victory in a Contest, or otherwise the best margin on the opening roll. Selection order breaks a tie. All margins come from that one target.
- Follow-up **Roll** steps count as Self steps, so they run once. With Range on, they show a line per target and still choose no branch.
- An opponent drops out if their check is missing or disabled, their row is discarded, the GM's option is Off, or they leave the tracker. They get no steps and don't count towards the Self outcome. If everyone drops out, no step runs.
- A Self effect that filters on targets lists only the targets whose outcome matches the step.
- The shared roll ignores effects that depend on one particular target, including targeted `REACH` effects, as an unopposed roll at several targets does now. One set of dice also spends each limited effect once.
- If any target is hidden, the whole roll stays with the GM.

## Saved data

Add two fields to `combataction` for a linked ability, and to the Roll step for everything else:

| Field | Type | Values |
|---|---|---|
| `rollrange` | string | blank, `yard`, `table` |
| `rollshared` | number | 0 or 1 |

Blank and 0 keep today's behaviour, so there is no migration and `release` stays at 15. Read an unknown `rollrange` as Off. `rollshared` counts only on an opening roll, and only when its checkbox would be visible.

A roll carries simple values only, so that they survive dice throws, drags and the tower. Suggested names:

| Roll field | Meaning |
|---|---|
| `sGurpsRange` | The setting, added when the roll is built |
| `sGurpsRangeTargets` | Tracker paths joined with `\|`, fixed before the throw |
| `sGurpsRangeMods` | The matching modifiers joined with `\|`, for a shared roll |
| `bGurpsShared` | One roll for all targets |

Keep `sGurpsRangeTargets` separate from `sGurpsTargets`. An action with only Self steps puts the caster in `sGurpsTargets`, but its range is still measured to the selected targets.

## Where the code needs to change

| Place | Now | Change |
|---|---|---|
| `AbilityActionManager.getCheck`, `resolveCheck`, and the sheet kinds in `RollableManager` | Build the roll | Add `sGurpsRange`. Leave `getSelectedCheck` and `getOpposingCheck` alone, because opponents use them. The party sheet also calls `getCheck`, so its rolls must drop the setting. |
| `CombatManagerGURPS4e.parseReach` | Local. Returns the longest number in the Reach text, or 0. | Share it through a small function that returns an actor's Reach in yards. Every use of Reach then applies `REACH` effects to that value. Don't use `getSpaceReachFromActor`, which returns one grid square when the actor has no record. |
| `EffectManagerGURPS4e`, `EffectSyntaxManager`, `EffectBuilderManager` | Tag constants and rules, keyword lists, builder categories | Add `REACH` with `RULES_VALUE`, its keywords, a builder category and its strings. Leave it out of the builder's `_tNoUseTags`, because a roll can spend it. CoreRPG has its own `REACH` tag in `addDefaultSizeHandling`, which this ruleset doesn't call. Confirm that before using the name. |
| `ActionAbility.applyEffects` | Builds the filter words for a roll | Share the filter words with the `REACH` lookup, so both match the same rolls. Collect its uses with the roll's other effects in `getRollAmounts`, so an effect holding both `SPELL` and `REACH` is spent once. A second `prepareRollUses` call would overwrite the first. |
| `CombatManagerGURPS4e.getSpaceReachFromActor`, `ActorManagerGURPS4e.refreshEffects`, `getDependentValues` | Token reach comes from the Reach field alone. Effects refresh Move and defenses. | Apply `REACH` with `bIgnoreExpire`, and refresh when an effect, condition or score that it depends on changes. Call `onSizeChanged` only when the result differs. |
| Reach on the tracker and sheets | Bound to `traits.reach` | Keep the binding and add a tooltip with the Reach after effects. Never write the changed value to `traits.reach`, or the effect would count twice and stay after it ends. |
| `ActionAbility.modRoll` | Applies effects | Add range after effects. It also runs for previews and opposing rolls. |
| `ActionRanged.applyRangeModifier` | Measures and applies in one step | Share the measuring and unit conversion. Ranged attacks must not change. |
| `AbilitySequenceManager.expandSheetContest`, `contestOpeners`, `start` | Split Contests into one opening per opponent | Also split when Range is on, including actions with no sequence |
| `ActionsManagerGURPS4e.onPostTargeting`, `prepareTowerRolls` | Call `expandSheetContest` | Use the wider split on both routes |
| `getSettings`, `getRollSettings`, `getStepSettings` | Detect edits while a roll is pending | Include both fields, for linked abilities too |
| `handleBegin`, `onCheck`, `getResultContext`, `handleResult` | One target list, one outcome | Accept a shared use with an outcome per target |
| `validateUse`, `startContest` | A Contest use has exactly one target | Validate and start one contest per target of a shared use |
| `buildEntries`, `dispatchBranch`, `getQueuedRoll` | One context for every entry | Give each entry its own context and, for Targets steps, its own target |
| `ActionContest` | `fnFinish` runs only on a result | Also report when a request ends without one |
| `outputAbilityMessage`, `setSuccessRollText` | One score and result | A line per target for a shared roll |

`ability` has no `sTargeting` in `GameSystem`, so an ability roll normally reaches `modRoll` without a target. Read the selection with `TargetingManager.getFullTargets`, and only when `ModifierStack.getTargeting()` is on.

Put the range rules and the shared outcome rules in one small new manager each, such as `RollRangeManager` and `SharedRollManager`, registered in `base.xml`. Keep functions that only calculate free of database and UI access, so tests can call them directly.

---

## Run 1: range on one roll, and the interface

**Result:** the row and setting work with one target. In a Contest, each opponent's opening roll uses its own distance. Without a Contest, a roll at several targets takes no range modifier until Run 2. The checkbox isn't added yet.

1. **Understand, in parallel (read only).** One agent traces every way an ability roll is built and thrown: click, drag, hotkey, Run, Combat dice, single step, tower, follow-up, manual dice. One traces the editor and locked views on PC, NPC and tracker. One lists the test helpers for maps, distance and targets. Merge the notes into a short brief for the implementer.
2. **Tests first.** Write failing cases for the range rules and for each route in the brief.
3. **Range rules and saved fields.** Add the manager, the fields and the roll changes. For `yard`, convert the distance to yards, subtract Reach, round to two decimals, then round up and stop at 0. That way 3.0000001 yards counts as 3.
4. **Reach effects.** Add the `REACH` tag, its lookup, its Effect Builder category and strings, the token circle and the Reach tooltips. Work out the final Reach first, then the penalty.
5. **Pending edits and hotkeys.** Changing Range while the dice are in the air stops the sequence with the existing "changed" message. A hotkey for a sheet entry reads the current setting, as attack hotkeys read the current level.
6. **Interface.**
   - Follow the mockup. Bind the Opening roll row to `combataction`, never to a fake step in `gurpsactions`, because that would shift Contest positions and step order.
   - Use `button_stringcycler`, as `button_action_contest_mode` does, and put all text in `strings_GURPS4e.xml`.
   - Add Range to the Roll step in both `gurps_action_step_details` and `gurps_action_add`. Check that it fits at the narrowest sheet width.
   - The heading "Steps after roll" becomes "Steps".
   - A locked sheet shows the opening roll icon and its setting before the step icons, and the arrow stays available when Range is the only thing set. Off shows no text.
   - Lock the control with the sheet. The tracker shows the setting but can't edit it.
   - Tooltips name the setting. With exactly one target selected, the preview includes the penalty and spends nothing.
7. **Review, in parallel.** One reviewer each for rules and book pages, roll routes and hotkeys, effects, privacy, interface and XML, and simplicity against `AGENTS.md`.

**Tests must cover**

- Off, `yard` and `table` at 0, 1, 2, 2.5, 3 and 10 yards.
- `yard` at 10 yards with Reach C, blank, `C, 1`, `1-4`, `2*` and `1, 2`, and targets inside, exactly at and just beyond Reach. `table` gives the same result at every Reach.
- The three effects in the Reach effects table, on matching and other rolls. Also cover two effects together, a negative amount that stops at 0, `x`, `/`, `=`, a condition, a targeted effect and an inactive effect.
- `REACH(spell, "Staff"): +2` covers every spell and the Staff skill, but no other skill.
- `REACH(spell): +2 "Staff"`, `REACH: disabled` and an unknown filter are reported as mistakes. The Effect Builder can open, edit and save a `REACH` part.
- A **One Roll** `REACH` effect is spent by a roll it changes. It is kept by a preview, a cancelled roll, a table or Off roll, a filter that doesn't match, and a target already within Reach. Cover `COST` with `on use`, and an effect holding both `SPELL` and `REACH`.
- The Reach tooltips and the token circle change when an effect is added, edited, switched off, expires or loses its condition, for PCs and NPCs. The Reach shown on the sheet and tracker stays as typed. `REACH(melee)` changes the circle but not a spell, and `REACH(spell)` does the reverse.
- Maps in feet, metres, no units and light years, plus height differences in both directions.
- No target, self, different maps, and targeting turned off.
- `AUTORANGE` on and off for abilities, with ranged attacks unchanged.
- Range before a Roll cap and before a Contest cap.
- Every roll in the "never changes" list.
- PC and NPC, linked and standalone, with and without other steps, and all four ways to roll.
- An existing action without the new fields gives the same rolls and chat as before.

**Gate:** full suite passes, no confirmed finding is open, and the specification, architecture, guide and release notes describe what Run 1 delivers.

**Brian checks in Fantasy Grounds:** the layout against the mockup on a skill, a spell, an NPC ability and a standalone Roll, locked and unlocked, then one roll at each setting against a token on a map. Then `Staff; REACH(spell): +2` on a caster, for one spell and one skill, and the same effect built in the Effect Builder. Then `REACH: +2`, checking the Reach tooltip on the sheet and tracker and the circle around the token before and after the effect ends.

---

## Run 1b: metres as yards

**Result:** the house rule works for every range penalty. This run is small and doesn't depend on Runs 2 and 3.

1. **Tests first.** Write failing cases for the table in [Metres as yards](#metres-as-yards-house-rule).
2. **Option.** Register it beside the other house rules in `data_options_GURPS4e.lua`, for example as `METREYARD`, with its text in `strings_GURPS4e.xml`. It isn't a local option, so players get the GM's choice.
3. **Conversion.** Change only `ActionRanged.getYardsPerUnit`. Ability rolls, ranged attacks and the map pointer all use it already, so no second conversion is needed. Read the option on each call, so a change applies to the next roll without a reload.
4. **Review.** One reviewer for rules and callers, and one for simplicity against `AGENTS.md`.

**Tests must cover**

- Metres and kilometres with the option Off and On, for `yard`, `table`, a ranged attack and the map pointer.
- Yards, feet, miles, nautical miles, no units and light years give the same result either way.
- Changing the option affects the next roll.
- Height differences and Reach with the option on.

**Documents:** add the option to the options table and the house rules table in `SOFTWARE_SPECIFICATION.md`, and correct its line that says metres always use the exact conversion. Add a line to the guide, the release notes and the in-app checks.

**Gate:** full suite passes, no confirmed finding is open, and the documents are current.

**Brian checks in Fantasy Grounds:** on a map in metres, switch the option on and off. Check a spell at -1/Yard, a ranged attack and the pointer at 10 metres.

---

## Run 2: one roll per target

**Result:** with Range on, several targets make several rolls.

1. **Tests first.** Three targets at 3, 5 and 8 yards, through each route.
2. **Widen the split.** Generalise the Contest split instead of adding a second one. Without a sequence, each roll is an ordinary check against its own target. With one, each roll is its own use.
3. **Keep targets and scope right.**
   - Remove duplicates and keep the selection order.
   - Without a Contest, the caster stays a valid target with no penalty. A Contest still leaves the caster out.
   - The modifier stack applies to every roll and is cleared once.
   - A due consciousness check is made once for the whole action.
   - Name each target in chat as Contests do now, and never name a hidden one to players.
4. **Review, in parallel:** queue and use isolation, multiplayer and privacy, regressions in existing Contests, simplicity.

**Tests must cover**

- Each roll has its own range, outcome, margins and steps.
- A Self cost is paid once per target.
- Cancelling one manual roll, deleting one target or hiding one target leaves the others working.
- A **One Roll** `REACH` effect helps only the first target and is spent once.
- A player client, the dice tower and `/cq`.
- Range Off without a Contest still makes one roll for all targets.

**Gate:** full suite and `python tests/run.py --stress` pass, no confirmed finding is open, and the documents are current.

**Brian checks in Fantasy Grounds:** a spell with an Effect on Targets and a Cost on Self against three tokens, as the GM and as a player.

---

## Run 3: one roll for all targets

**Result:** the checkbox works. This is the riskiest run, because one use now holds several outcomes.

1. **Compare designs, in parallel (read only).** Two agents each write a one-page design for shared uses and the Contest wait, and a third tries to break both. Choose the one that changes the least existing code. Start from this outline:
   - One use with one opening throw. Its targets are all the selected targets, whatever the action's target mode.
   - The roller sends the dice total, the score before range, and one modifier per target. The host checks that the counts match, that modifiers are whole numbers of 0 or less, and that its own saved settings allow a shared roll. It works out every outcome itself.
   - For a Contest, start one existing contest per target, each with its own copied context.
   - A group record in host memory collects each result or drop-out, then runs the steps once. A late or repeated answer can't run them again.
   - The host builds one ordered queue. A Self step gets one entry with the best target's context. A Targets step gets one entry per matching target with that target's context.
2. **Outcome rules first.** Write and test the calculations alone: score, cap and margins per target, then the best target and the Self outcome.
3. **Contest endings.** List every way a contest request can end: a result, a failed Resistance opener, a missing check, a disabled check, option Off, discard, cancel, decline, a failed takeover, an edited action and a deleted combatant. Each must report to the group exactly once. This is the main risk, because a missed ending leaves the group waiting forever.
4. **Host flow and queue.** Every branch that will run is checked against the snapshot taken when the use began. Existing uses keep their current path.
5. **Chat.** One set of dice, then a line per target with its range, score and result. The GM's copy shows Contest caps per target. A player's opening shows the score before the Contest cap, as it does now.
6. **Interface.** Add the checkbox to the Opening roll row and to an opening Roll step, in the editor and the Add Step window. Hide it when it would do nothing and keep its saved value.
7. **Adversarial review, in parallel.** One reviewer each for contest endings, forged or repeated messages, cancelled or removed combatants, privacy and hidden targets, effects and costs charged once, and regressions with the checkbox off. Repeat until a round finds nothing new, up to three rounds.

**Tests must cover**

- The worked example above, with Success and Failure steps on Targets and Self.
- All succeed, all fail, a mix, and ties in Quick and Regular Contests.
- `[MOS]`, `[MOF]` and `[MOV]` in amounts and durations, per target and for Self.
- A Cost before, between and after Targets steps, both paid and unpaid.
- Opponents answering in any order, with GM and player prompts, On, Prompt and Off.
- Every contest ending in step 3, alone and as the last answer the group needs.
- Two shared uses by the same caster at once.
- A roll cap and a Contest cap with different opponents.
- A Failure step that costs FP runs once when everyone fails and not at all when anyone succeeds.
- Forged counts, positive modifiers, a false shared flag, late replies and replays.
- Player, tower, secret and hidden-target rolls, and manual dice closed or submitted.
- A **One Roll** `REACH` effect helps every target of a shared roll and is spent once.
- One target with the checkbox on matches the checkbox off.

**Gate:** full suite and `--stress` pass, no confirmed finding is open, and the documents are current.

**Brian checks in Fantasy Grounds:** the worked example with manual dice, a Resistance contest against two NPCs and one player's PC, and closing one prompt without answering it.

---

## Documents to update in each run

| File | Content |
|---|---|
| `SOFTWARE_SPECIFICATION.md` | Range setting, several targets, shared rolls, the Self rule and the new worked example. State that -1/Yard starts beyond Reach, with the 10-yard examples, and describe `REACH`. |
| `ARCHITECTURE.md` | The two fields, new managers, roll fields, message changes, the contest group and anything new that is easy to break |
| `EFFECTS_GUIDE.md` | `REACH` in the tag tables, with the staff example. Under Combat actions: choosing a Range setting, several targets, and one roll for all targets |
| `RELEASE_NOTES.md` | What users will notice. Ask Brian which version it belongs to. |
| `tests/README.md` | The in-app checks above |

## Final report

State what changed in each run, the test results, the assumed rules that were implemented, any difference from this plan, and the checks that still need a person in Fantasy Grounds.
