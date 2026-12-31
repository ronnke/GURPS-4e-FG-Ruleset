# Architecture

This document explains how the ruleset is built and why. [SOFTWARE_SPECIFICATION.md](SOFTWARE_SPECIFICATION.md) defines what it must do, including the house rules.

## Overview

The ruleset is a layer on CoreRPG. CoreRPG supplies windows, records, the combat tracker, targeting, dice, the action queue, effects and network messages. The ruleset registers GURPS behaviour through CoreRPG's hooks and wraps a CoreRPG function only when no hook exists.

One rule shapes most of the design. The host (the GM's client) owns shared state and decides every result, while player clients send requests.

| Folder | Contents |
|---|---|
| `scripts/` | Managers: rules, rolls, requests and CoreRPG registration |
| `campaign/`, `ct/`, `ps/`, `desktop/`, `utility/` | Windows and their scripts: records, combat tracker, party sheet, desktop, effect builder and contest prompt |
| `strings/`, `graphics/` | Text and image resources |
| `tests/` | Test suite |
| `tools/` | Release build and the list of what goes into `GURPS.pak` |

`base.xml` loads everything, and its script order matters. `DataCommon` and `GameSystem` load before anything that uses them, `ActionsManagerGURPS4e` before the action types, and `ConsciousnessManager` before `AbilitySequenceManager`.

## Managers

Managers that extend a CoreRPG manager end in `GURPS4e`. Others have plain names.

| Area | Managers | Responsibility |
|---|---|---|
| Rules data | DataCommon, GameSystem, LibraryDataGURPS4e, OptionsGURPS4e | Tables, constants, record types and options |
| Effects | EffectManagerGURPS4e | CoreRPG registration, tags and conditions, add and remove decisions, privacy. Other code calls the managers below directly |
| | EffectSyntaxManager | Reading one part of an effect: tag, bracket filters, own condition, pools, timing and mistakes. Keyword lists and filter matching |
| | EffectAmountManager, EffectQueryManagerGURPS4e, EffectDurationManager, EffectUseManager, EffectOngoingManager | Amounts and rounding, lookups and conditions, time units, reserved uses, `COST`, `GAIN` and `TAKEDMG` |
| | EffectRecoveryManager | `RECOVER`: which rolls are due, which effects they end, and turns that wait for one |
| | EffectNoticeManager | Chat messages for effects that are added, refused, changed over or expired |
| | EffectBuilderManager | The Effect Builder |
| Rolls | ActionsManagerGURPS4e, RollableManager, RollPresentationManager, DisabledRollManager | Success rolls, targeting, controls and previews, safe chat output, disabled rolls |
| | ActionGeneral, ActionAbility, ActionMelee, ActionRanged, ActionDefense, ActionDamage, ActionPool, ActionReaction, ActionInitiative | One roll type each |
| | RollRangeManager | The Range setting of an ability roll: which combatant to measure to, and the penalty |
| | SharedRollManager | One roll for all targets: its setting and checkbox, its targets, and the outcome for each of them |
| Pools | PoolManager | Paying costs and giving gains in priority order, for effects and action steps |
| Actors | ActorManagerGURPS4e, CombatManagerGURPS4e, TokenManagerGURPS4e | Scores and health, turns and order, tokens |
| Characters | CharManager, CharAbilityManager, CharTraitManager, CharCombatManager, CharDropManager, CharEncumbranceManagerGURPS4e, ResourceManager | Derived values, points, weapon entries, record drops and resource limits |
| | ImportNPCManager | Reading a pasted stat block and creating the NPC |
| Attacks | DefenseQueueManager, AttackResolutionManager, AttackResultChat, DefensePromptManager, DamagePromptManager | Pending attacks, outcomes, summary, prompts |
| Injury | DamageManager, InjuryManager | Damage text and types, DR, wounding, damage review, HP and FP changes |
| | ActionInjury, InjuryRollQueueManager, InjuryRollPendingManager, ConsciousnessManager | Follow-up rolls, their routing, and actions held for consciousness |
| Actions | AbilityActionManager, AbilitySequenceManager, SequenceThrowManager | Steps and their editor, running sequences, and follow-up dice thrown by players |
| Contests | ContestManager, ActionContest, ContestPromptManager | Contest rules, contest rolls, and the player's answers |
| Requests | RequestManager, PromptManager | Request IDs, ownership, players who leave and the GM's waiting rows, and the shared player prompt dialog |
| Support | VersionManagerGURPS4e, RecordShareManagerGURPS4e, PartyManagerGURPS4e and small helpers | Migrations, sharing, party sheet |

## Data model

Database paths are saved in campaigns, so changing one needs a migration.

### Records

| Path | Contents |
|---|---|
| `charsheet.<id>` | PC, using the branches below |
| `attributes` | Scores and points, `hitpoints`, `injury`, `hps`, `fatiguepoints`, `fatigue`, `fps`, `basicspeed`, `basicmove`, `basiclift`, `thrust`, `swing`, `move` |
| `traits` | `adslist`, `perkslist`, `disadslist`, `quirkslist`, `featureslist`, `languagelist`, `culturalfamiliaritylist`, `resourcelist` |
| `abilities` | `skilllist`, `spelllist`, `powerlist` and `otherlist` for a PC, one `abilitieslist` for an NPC |
| `combat` | `meleecombatlist` and `rangedcombatlist` with their mode lists, `defenseslist`, `protectionlist`, `actionlist` |
| `encumbrance`, `pointtotals` | Derived weight levels and point totals |
| Combat tracker entry | A copy for an NPC or vehicle, a link for a PC. Adds `damage` and `injuryrolls` for review rows. |

`hitpoints` and `fatiguepoints` are the maximum, `injury` and `fatigue` the loss, and `hps` and `fps` the current value.

Library record types are `npc`, `item`, `vehicle`, `ability` and `trait`.

### Actions

A standalone action is a row in `combat.actionlist`. A linked action is a `combataction` child of its trait or ability, created when its editor is first opened. NPC Traits share `traits.combataction`. `showincombat` lists a linked action on the Combat tab, which binds to the same node, so there is only one copy.

Each action has ordered `gurpsactions` steps with `name`, `type`, `expression`, `steporder` and the fields below. `type` is `roll`, `contest`, `cost`, `gain`, `damage` or `effect`.

| Field | Meaning |
|---|---|
| `condition` | Blank for Always, or `success`, `failure`, `tie`, `manual` |
| `seqtarget` | `self` or `targets`. Blank inherits the action's value. |
| `rolllist`, `rollref`, `level`, `rollmod` | A Roll's category, attribute or ability row, fixed level and modifier |
| `rollcapenabled`, `rollcap` | A Roll's own cap |
| `rollrange` | A Roll's range modifier: blank for Off, `yard` or `table`. Anything else counts as Off. A linked action keeps the setting of the ability's own roll in its own `rollrange`. |
| `rollshared` | 1 for one roll for all targets, saved beside `rollrange`. It counts only on an opening roll with Range on or a Contest in the action. |
| `contestkind`, `contestmode`, `contestmod`, `contestcapenabled`, `contestcap` | A Contest's opposing check, mode, modifier and cap |
| `duration`, `durationexpr`, `unit`, `expiration`, `initsource` | An Effect's timing. `durationexpr` holds a margin expression. |

Older steps remain readable. A Roll without a selection uses its fixed level, or finds a unique ability by name.

### Shared and private state

| Location | Purpose |
|---|---|
| `gurpscombatantid` on a tracker entry | Identifies one appearance in the tracker. The host sets it, and a combatant added again gets a new ID. |
| `gurps_pendingdefenses`, `gurps_pendingdamagerolls`, `gurps_pendingcontestrolls` | Host-only rows for the GM's prompts |
| `gurps_defense_results`, `gurps_defense_answers` on a PC | A player's attack results and defense answers, sent through a record the player owns |
| `gurps_defense_attackers` on a tracker entry | Tells a player which public attacks are waiting on a PC. The host reads its own queue for other defenders. |

Request details and running sequences live in host memory. Reloading drops them, and pending defenses can then be resolved by hand.

### Migrations

`VersionManagerGURPS4e` holds one step per data version, currently 3 to 15 (there is no 13, which test builds used), and runs them when a campaign loads or a character, NPC or vehicle is imported. NPCs, vehicles and effects in a module from an older version are converted when the module loads and when a record is reverted. Once a campaign saves changes to a module, Fantasy Grounds reports the version of those changes instead of the version of the file. `CampaignRegistry.GURPSModuleVersions` therefore keeps the version of the file, which counts for unchanged records and pregenerated characters. It is read again each time the module loads without such changes. With them, an updated file keeps the old version until the module is reverted. A module without a version only has its vehicle notes joined, because v3.19.2 showed both notes boxes for any module. The current version is `release` on the root of `base.xml`. A format change needs a new step, a new release number and a new column in the `history` table of `tests/campaigns.lua`, which converts a campaign from every older version and opens it twice. Runtime code reads only the current format, so conversions stay in the migrations.

## Main flows

### Rolls

1. `RollableManager` connects a sheet control to its roll builder and preview. The XML sets the hand pointer. Rollable numbers use CoreRPG's `<rollable />`, and other controls use `<cursor hover="hand" />`.
2. CoreRPG picks targets and calls `onActionPostTargeting`. The ruleset then drops disabled targets and holds actions that need a consciousness roll first. Everything else continues through CoreRPG's `actionRoll`.
3. The roll type's modifier handler applies effects and modifiers. Previews call the same handler with `bPreview`, which spends nothing.
4. The result handler sends the chat message, applies or submits the result, and then sends notices and follow-up rolls.

A held roll keeps its targets and modifiers, and resumes without running the targeting listeners again. The exception is a roll without targets in `sGurpsRangeTargets`. With Range on or a Contest, it reads the selection again. An ability's own roll and its Combat dice also read Range and the checkbox again. A roll started with Run keeps what it had.

### Attack to injury

1. A hit creates a pending defense under the defender in the combat tracker. Player attacks arrive through `gurps_defense_results`.
2. The defense comes from the tracker, a player prompt or the sheet. A player sends the attack key, defense type, dice and final score. The host works out the result.
3. When `AUTOATTACKRES` covers the attacker, `AttackResolutionManager` raises `onGurpsAttackResolved` once with the outcome and `nRemainingHits`. `AttackResultChat` and `DamagePromptManager` listen for it.
4. Every damage route ends in `InjuryManager.queueDamageEntry`, which adds a review row. Applying the row changes HP or FP and raises `onInjuryPostApply`, which starts injury rolls.

`sOutcome` is `miss`, `defended`, `hit`, `criticalhit`, `unreported` (no usable result arrived) or `cancelled` (the attack was cleared or a combatant left). The event is local to the host. Its context can hold secrets, so never copy it to a roll or shared record.

### Sequences

1. The client sends the action, caster and target IDs to the host before the opening roll. The host saves a snapshot of every possible branch.
2. The result returns with its dice total and target. The host checks both against the snapshot and picks the branch.
3. CoreRPG's action queue runs the steps in order. Each use has its own queue, and `onActionGetRoll` supplies GURPS steps one at a time.
4. Combatant IDs are checked when a step starts, when its dice land and when its result applies. Damage carries a step key that the host accepts once. The host pays a cost or gives a gain inside the result handler, so the next step cannot start first. `recordPayment` notes on the queue entry whether anyone paid, and `advanceQueue` cancels the use if nobody could.
5. `SequenceThrowManager` sends a prepared roll to the player who started the sequence when they are active and nothing is secret. Only the dice and a label are sent. The host puts the returned dice into its own copy of the roll and resolves it. If the player leaves or the dice do not fit the request, the host throws that copy, so effects are never spent twice. The GM can take over the oldest waiting roll with `/followup`.
6. Cancelling, failing a held consciousness roll or disabling the opening roll ends that use. Its ID is remembered so late results are ignored.

A Contest, or a roll with Range on, makes one copy of the roll per target. This fixes the selected targets before a consciousness check can hold the roll. `AbilitySequenceManager.splitByTarget` does this for sheet, Combat and tower rolls, and `start` for Run. If the action has steps, each copy is a separate use.

With **One roll for all targets**, one roll and one use cover every target.

1. The roll lists its targets in `sGurpsRangeTargets`, and their range modifiers and caps in `sGurpsRangeMods` and `sGurpsTargetCaps`, in the same order. Only the host fills in the caps.
2. The result message carries one score without range and `sRangeMods`. The host works out a context for each target in `resolveShared`, using the caps it saved when the use began.
3. In a Contest, `startSharedContests` starts an ordinary contest for each target, with its own context. Each reports once when it ends, with or without a result. The last one calls `dispatchShared`.
4. `buildSharedEntries` makes one queue. An effect on Targets gets an entry per matching target, with that target's context. A Self step, Cost, Gain or Damage gets the entries it would have for a single target, because an unpaid Cost cancels the rest of the queue. Self entries use the context from `SharedRollManager.getBest`.

In a Contest, the host prepares the opposing roll with its effects, sends it to whoever must roll and compares the results in `ContestManager.resolve`. If a player passes, the GM rolls the same prepared roll, so effects are never spent twice. `AbilityActionManager.getOpposingCheck` sets `bResistance`, which adds the `resistance` filter word in a Resistance contest. The host also applies the Contest cap, because a player's client may not be able to read the opponent's score.

### Prompts

The GM answers in the combat tracker, and players answer in one shared dialog run by `PromptManager`. It serves defenses, damage, injury rolls and contests, one at a time in arrival order. Each kind registers with `PromptManager.registerKind`, which takes one function that describes the page and one that makes the roll. A prompt names its roller (`sRoller`, `sRollerCT`, `sRollerID`) and any opponent (`sOpponentCT`, `sOpponentID`) in the same fields for every kind.

Every request has an ID that is used once. Clients remember answered and withdrawn IDs, so a repeated or late offer cannot reopen a prompt. The client drops its own prompts when either combatant is deleted, the player releases the PC or an option changes. Releasing the PC also forgets their IDs, so they can be offered again. The host sends `gurpspromptwithdraw` when it closes a request that a player still has. `RequestManager.onPlayerLeft` tells a manager which of its requests belonged to a player who disconnected or released the PC, so the host can take them over. `RequestManager.addHostRow` adds the GM's damage and contest rows.

When a connected player's option is Off, the roll mode is `hold`, and the host adds the tracker row without a prompt.

- **Injury.** The row's data is shared, so the player's sheet roll and dialog can find it. Only the GM's tracker shows it, and only the host can remove it. A row marked `held` never opens a dialog.
- **Contest.** Rows are host-only, so the host also sends `gurpscontestprompt` with `sRollMode` set to `hold`, using the row's path as the ID. When a player releases the PC, the client forgets the offer and the host retires its `sOffer` token. On activation the host checks ownership, the original participants and visibility before sending a new token for the same row. The client checks `nGurpsOffer` on dice and manual cancellations. The host checks the echoed `sOffer` on replies.
- **Sheet rolls.** `ActionsManagerGURPS4e.answerWaitingCheck` offers a single ability roll to `InjuryRollPendingManager.answerFromSheet`, then `ActionContest.answerFromSheet`. It skips party rolls and rolls that already belong to a sequence or contest. `onPostTargeting` calls it for every roll, and `AbilitySequenceManager.start` calls it before a sequence begins. A match replaces the roll with the waiting check's own roll before modifiers apply, so effects are never spent twice.
- **Loose dice.** `ActionGeneral.onRoll` offers every `dice` roll to `ContestPromptManager.answerFromDice`, which sends a player's 3d6 and its modifier as the reply to a contest against a fixed number. The host adds the modifier to the score, recalculates the opening cap and the Regular Contest adjustment, then shows the check, so the loose roll is not shown as well.
- **Drops.** The prompt list handles `onDrop` and passes the drop to the visible row. A handler returns nothing for a drop it does not want, so the tracker still receives attacks, damage and effects.
- **Turns.** `EffectOngoingManager.applyTurnEffects` runs at the start and end of each combatant's turn and passes the due `RECOVER` parts to `EffectRecoveryManager.requestRolls`. That clears held recovery checks first, for the same combatant. A check from the end of a turn therefore waits for a full round, and one from the start waits for that turn. The new rolls are asked for in a `setCustomInitChange` handler, which runs after CoreRPG's own, when the effects that ran out at the same moment are gone. The turn-end event forgets which checks are new, so a check created by the same advance survives the turn start. It forgets nothing while a failed roll passes the turn, which leaves the bearer's other checks. The row stores `held`, so a later option change does not keep it. `InjuryRollPendingManager` remembers a cleared check for 30 seconds, so dice already in flight still settle it. A result names its recovery, because a new row can have the path of the one that was rolled.

## Messages and trust

CoreRPG passes a message to its handler without a verified sender, so every field is a claim. The host checks ownership, combatant IDs, visibility, option scope and values before acting. It cannot prove that player dice are genuine. The host and players need the same ruleset version.

| Message | Direction and purpose |
|---|---|
| `gurpssequencebegin`, `gurpssequence` | Player to host. Starts a sequence and reports the opening result. For one roll for all targets they add `sShared` and `sRangeMods`. |
| `gurpssequencethrow`, `gurpssequencedice`, `gurpssequencewithdraw` | Follow-up dice request, answer and withdrawal. The answer can also stop the sequence. |
| `gurpscontestuser`, `injuryrolluser` | Player to host. The player's roll preferences. |
| `gurpscontestprompt`, `gurpscontestreply` | Contest offer and answer. |
| `gurpspromptwithdraw` | Host to player. Closes a prompt of any kind in the player's dialog. |
| `gurpsdefenseprompt`, `gurpsdamageprompt` | Host to player. Offers a defense or damage roll. |
| `gurpsdamageresult` | Player to host. Damage for one component of one hit. |
| `gurps_drop_attack_result` | Player to host. An attack result dropped on a defender. |
| `injuryrollthrow`, `injuryrollresult` | Injury roll offer and answer. The host derives the outcome from the kind, reported 3d6 total and effective score. `sDeclined` has the host throw instead, and `sCancelled` moves the roll to the tracker. |
| `injuryrollfocus` | Offers a pending injury roll to the player's dialog |
| `injuryrollaction`, `injuryrollrelease` | Holds a player's action for consciousness, then releases or cancels it |
| `applydmg`, `applypool`, `applyinit` | Player to host. Ordinary damage, a Cost or Gain used outside a sequence, and initiative. |
| `gurpseffectnotice` | Host to everyone, or to the player who added an effect to a hidden combatant. The effect text for a chat message. GM-only notices are never sent. |
| `gurpseffectparts` | Player to host. Identifies the bearer and the active parts used on one roll. |
| `gurpstoweruses` | Host to player. Reports whether a tower roll resolved so its originating client can spend or release the matching uses. |
| `gurpseffecthold` | Reserves a limited effect for a roll in progress, or releases it when `sEffect` is missing. A player tells the host, and the host tells the other players. |

Ordinary attacks, damage, costs and gains carry the original combatant IDs through the dice throw. The host checks these again on player submissions. For damage from outside the tracker or an NPC sheet, manual pool changes and effect charges, `RequestManager.acceptApplication` checks the participants and accepts each request ID once per user. A PC source must belong to the declared user. Any player can roll from an NPC sheet, as they do for an ally or mount.

GM dice are secret when CoreRPG's `REVL` option is off. `bGurpsHiddenDice` marks those rolls before launch, so they can still lead to public prompts. `isPrivateCombatRoll` separates them from rolls the GM made secret. In a sequence, only a secret opening or a hidden combatant makes an effect step GM-only, because an effect has no dice to hide. Check privacy again on the host at each delayed step, and never clear an earlier secret decision. `ActionsManagerGURPS4e.createActionMessage` checks it again when the dice land. Every roll's mod handler calls `markHiddenParticipants`, directly or through `prepareCombatRoll`, because a hotkey skips the check in `performAction`.

The host resolves the follow-up steps of a sequence a player started, and throws them when the player cannot. `bGurpsPlayerDice` marks those rolls, and a player's answer to a contest, so `REVL` does not hide them. A roll that must be secret loses the marker.

## CoreRPG integration

Checked against CoreRPG dated 2026-12-01 and 5E dated 2026-10-06. Check this section again after a CoreRPG update.

**Always check CoreRPG for an existing hook or handler before wrapping or replacing one of its functions.** Follow the function in `CoreRPG.pak` from where it is called to where it ends, and look for these:

- A `GameManager.getFunction`, `callFunction` or `callEventFunctions` call. The comments in CoreRPG's `scripts/manager_game.lua` list the names. Set them with `GameManager.setFunction` and `addEventFunction`.
- A `register`, `add` or `setCustom` function on the manager that owns the behaviour.
- A field or option that changes the behaviour, such as `bSkipAnnounce`. Check everything that reads it, because one field can control more than one step.

Wrap the function only if none of these will do, and record the reason under [Wrapped functions](#wrapped-functions).

### Registered hooks

| Area | Hooks used |
|---|---|
| Rolls | Modifier, post-roll, targeting and result handlers, post-decode handler, `onActionPostResolve` |
| Queue | `onActionGetRoll`, PowerActionManagerCore action types, `onEffectDelayedUpdateComplete` |
| Effects | `onEffectPreAdd`, `onEffectPostAdd`, `onEffectAdd`, `onEffectExpire`, `onEffectTextEncode`, `onEffectTextDecode`, `onEffectCheckApply`, `onEffectCheckCompFilter`, `onActorEffectConditionImmune`, `onActorGetBonus`, conditional checks, condition groups, unit multiplier |
| Health | `onActorGetHealthStatus`, `onActorGetHealthSummary`, status colours, death markers |
| Combat | Sort, reset, initiative change, `onActorStartTurn`, `onActorEndTurn`, combatant add and delete, space and reach callbacks, drag type callback, display callback for the initiative result |
| Records | Record types, item add and remove, import, sharing, combat tracker post-add |
| Clients | OOB handlers, login and identity events |

`onEffectPreAdd`, `onEffectCheckApply` and `onEffectCheckCompFilter` build on CoreRPG's default functions. GURPS supplies the whole result for the other `GameManager` functions. `onActionPostResolve` holds one function per roll type, so `addPostResolveHandler` calls the one already there as well.

- CoreRPG sends duplicate notices with the effect's own GM flag. `onEffectPreAdd` sets that flag while the default function runs if the effect, a matching duplicate or the combatant is private, then restores it.
- `onEffectPostAdd` and `onEffectExpire` replace CoreRPG's chat messages. CoreRPG writes each line once on the host, so the host's `EFFSHORT` option would decide for everyone. `EffectNoticeManager` sends the effect text instead, and each client writes its own line. `onEffectExpire` then raises the expiry event and deletes the effect itself, because `bSkipAnnounce` would also stop CoreRPG's token notice. Duplicate notices and **Apply Each Once** notices have no hook, so they still follow the host's option.
- `onEffectCheckApply` skips effects without a matching part before running nested conditions. Full-text lookups such as `CUSTOM` bypass the component filter, so this hook also checks the matching part's own `IF` or `IFT`. CoreRPG switches a skipped effect back on at its first match, so the hook finds none in a skipped effect with parts at the start or the end of a turn, and `spendEffectParts` leaves such an effect alone. `applyTurnEffects` switches it back on when the last of those parts is due.
- `onEffectCheckCompFilter` tests tag filters, inline conditions and reservations. It retains a reference to CoreRPG's match list for the current query. Only after the query returns does GURPS collect the accepted parts. Native expiry is suppressed for these queries so a roll can combine several tags and spend one use.
- `getActiveEffectCompsData` skips both hooks. Timed actions and the token display callback registered through `TokenManager.addDefaultEffectFeatures` check inline conditions on the active parts. The callback starts with CoreRPG's visible icons.
- CoreRPG refreshes health displays separately from effects. On both host and client, changes to injury or maximum HP on a combatant or linked character call `ActorDisplayManager.updateCTEffects` for that combatant.
- The host works out the Move and defenses that the sheet and tracker show when an effect changes. HP, attributes and ability levels change far more often, so `getDependentValues` first checks that an effect on the combatant has a condition or an `=` value that can use the change.

### Wrapped functions

| Function | Why no hook is enough |
|---|---|
| EffectManager.parseEffectCompSimple | There is no parse hook. GURPS bracket filters, dice, set values, scaling, `disabled` and rounding need parsing on every edit. |
| EffectManager.rebuildParsedEffectCompSimple | The native rebuild loses that notation. |
| EffectManager.getEffectStringConditions | Its capitalisation changes condition names. Native public filtering still runs first. |
| EffectManager.onCheckEffectAddIgnoreIsNewEffectLonger | It compares durations without their units, and treats a different expiration or an earlier turn as longer. This is a replacement, not a wrapper. |
| ActorEffectManager.evalEffectTags | CoreRPG recognises scores in square brackets only in capitals, without spaces and with a plain minus, reads the H of HT and HP as half, and turns `[MOS]` and `[UP]` into 0. |
| EffectVarManager.onEffectAddSetupDuration | It clears hours and days before `onEffectPreAdd`. |
| EffectQueryManager.checkConditionParse | CoreRPG reads a condition with brackets in its name, such as `Cover (Heavy)`, as a check called `COVER`. Match registered names first, then let CoreRPG parse other checks. If the check key is unregistered, try the spaced condition name, so `Cover(Heavy)` still works. Drop the quotes around a name. Unrecognised HP multiples use the registered HP check. |
| EffectManager.handleEffectAfter | It changes an effect over at `AFTER` without calling `onEffectExpire` or `onEffectPostAdd`, so immunity, condition groups, timed parts and the chat message need it. |
| EffectManager.applyFollowOnExpiration | It counts the effect after `AFTER` from the bearer's place in the turn order but keeps the first effect's turn setting, so the next change of the turn order moves it to the source's turn. |
| ActorManager.getDistanceBetween | The client measures between the nearest cells of two tokens and ignores their height. GURPS measures in a straight line between their centres for `RANGE`, and works out the effective range (B407) for range penalties. Pointers between two tokens use the same function. This is a replacement, not a wrapper. |
| EffectQueryManager.onNameCheck | It reads the name as a Lua pattern, so `NAME(Half-Orc)` never matches. `RANGE` calls it directly for its name filters, so a registered check is not enough. |
| EffectQueryManager.onRangeCheckTargetMatch | A `RANGE` check with filters, such as `RANGE(5,enemy)`, lists nearby tokens without their height. Each one is measured again. |
| ActorHealthManager.isDyingOrDead | Health hooks cannot show a combatant as down apart from HP. |
| CombatManager.isActorToSkipTurn | No event can skip a turn for the tracker's skip flag. |
| ActionsManager.roll | Dice tower throws bypass targeting and cannot be held for consciousness. |
| ActionsManager.getTargetingGroups | The ruleset must act after every `onActionPostTargeting` listener. CoreRPG's own Self flag also covers only a single roll, and only while targeting is on. |
| ActionsManager.actionDropHelper | Dice tower drops bypass targeting and disabled checks. |
| ModifierStack.addSlot | CoreRPG fixes the limit at six. The ruleset allows ten. This is a replacement, not a wrapper. |

## Design decisions

| Decision | Reason |
|---|---|
| Use CoreRPG's action queue and targeting | Keeps `/cq` and future CoreRPG fixes working. |
| Identify combatants by ID as well as path | Fantasy Grounds can reuse a path, which would apply an old result to a new combatant. |
| Send player attacks and defenses through records the player owns | Fantasy Grounds enforces who can write to them, unlike a message field. |
| Keep results and margins in host memory, off rolls | Chat drags and hotkeys would carry secrets to players. |
| Review all damage before applying it | The GM can correct location, DR and special cases. |
| Send chat before applying a result | The host may respond at once, which would put consequences above the roll that caused them. |
| Send rolls and summaries with `Comm.deliverChatMessage` | Local messages can appear above a roll that has been sent. |
| Use `ActionsManager.getShowResultToPlayer`, and `isMixedFriendlyResult` for its Friendly (Only) exception, only for chat summaries and result details, and `isInjuryResultPrivate` for prompts and dice | `SHRR` is a chat preference, so restricting it must not stop damage prompts or make rolls secret. |
| Guard chat output with `RollPresentationManager.present` | A display error must not stop a result. Never put rules or database changes inside the guard. |
| Keep a mistaken part's text and give it no tag | It can never apply, and rebuilding the effect loses nothing. A mistake in a part that can still be read, such as an unknown condition, only sets `sError`, so the Effect Builder can still take the part apart. |
| Keep a flat list of filters in `remainder` beside the bracket groups | Code that does not know about brackets sees a filtered part, never a bonus without limits. |
| Send the GM one message per effect used on a player's roll | A player cannot change another combatant, and one roll must charge once. |
| Name a recovery by its effect text, such as `Nauseated; RECOVER: HT-2 on end` | Effects that share it share a roll, and the row, the dice and a late result still find them after their nodes have changed. |
| Decide a turn that waits for a recovery roll in `onEffectCheckApply` | CoreRPG asks for `SKIPTURN` before the turn starts. Ignoring that part until the roll fails makes its own turn order stop there, with no wrapped function. |
| Record who used an effect, not only which effect | Both sides of a roll share a global effect, and only the one who used it pays. |
| Replace CoreRPG's `initresult` handler in the tracker, and move the effects once after sorting | CoreRPG's handler searches every effect for each combatant that moves, which holds up a large fight. It still runs for any other change of the turn order. |
| Store the current ability by row, not by copied score | An action always uses the current level. |
| When sibling windows share a layout, put it in one window with a generic name and have each sibling copy that, never each other. `trait_typed_main`, `ability_typed_main` and the `common_` classes do this. Each record window keeps its own class name. A list or row that would change nothing uses the shared class itself | A change to one sibling cannot carry over to another by accident, and saved links open windows by class name. |
| Build the NPC text import on CoreRPG's button template and `ImportUtilityManager.showRecord`, with its own paste window and no import mode | CoreRPG has no NPC paste window, and its import modes choose between formats. There is one GURPS format. |
| If a copy must move part of a shared control's anchor, set that anchor in the control's template, not in the shared window | Fantasy Grounds merges a template's anchor piece by piece. CoreRPG has no example of a copied window doing the same. |

Two cases do not follow the chat order. Injury summaries come before their effects so that effect notices appear below them. Initiative from the combat tracker sets the value first, as CoreRPG does. Every new roll type needs a test of its chat order.

## Easy to break

**Database and handlers**

- Never start a database path component with a digit. Fantasy Grounds renames it on save.
- A database event can still call the handlers of a window that another handler for the same event has just closed. `WindowManager.getTopWindow` returns nothing for that window, so a handler that needs the outer window must check for it.
- Register one database handler per path and event in each manager. Put both updates in it if a change needs two.
- CoreRPG keeps the roll handler it was given in `onInit`. Wrapping it later needs a new registration.
- A field on another player's sheet or in `partyinformation` is shared data. Never put private values there.

**Rolls and sequences**

- Start a sequence only when a sheet roll is dispatched. A drag can be cancelled, previewed or saved as a hotkey. The Run button's drag carries only the action's path in `sGurpsRun`, and the drop calls `AbilitySequenceManager.start`.
- Only simple values survive a dice throw or a trip through the dice tower. The tower also drops targets, so `bGurpsSelf` marks the rolls of a Self step. It applies wherever the roll has no target of its own, as in chat or on the hotkey bar.
- A saved roll can carry data from an earlier sequence. A new manual roll must ignore it.
- No migration reaches a hotkey. `ActionsManagerGURPS4e.onPostDecodeRoll` reads the weapon of a saved attack again and rebuilds a damage roll from v3.19.2. Fill in any new field that a roll needs there too.
- `sGurpsRangeTargets` holds the combatants a sequence measures to, and `sGurpsTargets` the ones its steps apply to. They differ when every step is on Self.
- `bGurpsOpening` marks an ability's own roll, so that a hotkey reads its Range setting again. A Roll step names the same ability in `sAbilityNode`, but keeps its own setting.
- An ability roll at a selected target has no `rTarget`. Range and `REACH` use the target from `RollRangeManager.getTarget`, and other effects still see none. The same goes for rolls split by target, except in two cases: a roll dropped on a combatant keeps it, and `ActionAbility.modRoll` fills in the opponent of a Contest opening. Each split roll carries its target in `sGurpsRangeTargets`, and a roll that has this field is never split again.
- `bGurpsShared` is the setting. `SharedRollManager.isShared` also needs several targets, so use it to decide how a roll works. `RollRangeManager.getTarget` returns nothing for a shared roll.
- `StringManager.split` drops empty entries. A list that pairs with `sGurpsRangeTargets` needs a value for every target, also for one that has left.
- A contest leaves `_tPending` in ActionContest only through `proceed`, which reports its end once. A contest that ends any other way leaves a shared roll waiting forever.
- `onCombatantDeleted` forgets the combatant before it ends their contest, because that can start the steps of a shared roll.
- The tower receives split rolls one at a time. `sGurpsSplit` tells the host that they are one action, so that they wait for the same consciousness check.
- A suppressed roll never reports completion. Remove it from the step's targets first.
- CoreRPG advances the queue on any completion while its tracking list is empty, so one completion is tracked against the caster.
- CoreRPG keys its queue by character sheet. Look up the caster's tracker entry again before each queued use.
- A step whose filter targets have gone must be skipped. An empty filter applies to everyone.
- An effect without dice can finish while database changes are still waiting. Delay the next step until they land.
- CoreRPG closes the manual dice window on both cancel and submit. A submitted throw keeps its step.
- A player's follow-up throw uses its own `followup` roll type and has no source actor. Its completion must not match a queued step.
- Comparing snapshots must not build a roll or read the current targets.

**Damage, effects and prompts**

- `nil` from `ActionInjury.getRollMode` means the GM's Off, which drops the check. A player's Off is `hold`. The two must stay distinct.
- Condition group names are case-sensitive.
- `DataCommon.conditionclears` lists the conditions that a new one ends. The new one also needs `IMMUNE` in its own text to keep them away.
- `EffectRecoveryManager.onNotRecovered` calls `CombatManager.nextActor` only if an effect that shares the failed roll skips the turn, and no newer roll for it is open. Any other caller could pass a turn twice, or pass the turn of whoever is active when a late result lands. Only one round may start this way before someone moves the tracker on, or a bearer whom nobody else can follow would roll through round after round.
- Never write the Reach after effects to `traits.reach`. The effect would count twice and stay after it ends. The tracker's own `reach` field, which draws the circle, is the only place for it.
- Names in a roll's descriptors go in `tNames`. A name left among the plain descriptors can match a keyword.
- Keep the matched effects and `on use` parts locally under `sGurpsEffectUse` while the dice are pending. Discard them on cancellation. After the roll reaches chat, take the record once, skip deleted or replaced effects, and apply charges before expiry can delete the effect. A transferred contest keeps its original record.
- Every pending record also holds its limited uses in `EffectUseManager`, so no other roll on any computer can take them. The holds are in memory only. `registerRollHandlers` releases whatever a result handler leaves unspent. Code that drops a prepared roll before its dice land must call `discardRollUses`, or the effect stays reserved until the campaign reloads.
- While CoreRPG delays updates, as it does at the start of a turn, added and removed effects only land at the end. `InjuryManager` therefore waits for `onEffectDelayedUpdateComplete` before it compares automatic conditions with HP and FP.
- Costs with dice wait for each part once. Only the current attempt can fill a pending hit die after a retry.
- Never move or renumber damage rows. Waiting effect dice refer to their paths.
- Apply uses the values from that click, never an earlier preview.
- Entered injury that differs from the calculation is an override and must survive recalculation.
- Copy the keys of a request table before running callbacks, which can add or finish requests.
- Automatic injury request IDs are numeric so the timeout can take the oldest first. Dialog IDs use the `injury-`, `damage-` and `attack-` prefixes, and contest IDs have none.
