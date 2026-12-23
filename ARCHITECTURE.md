# GURPS 4e and CoreRPG

## Integration audit

Last checked against CoreRPG and 5E dated 2026-10-06, the date in the announcement in each `base.xml`. No archive is modified. Rows are grouped by owner. Each retained assignment below is a function wrapper except the slot replacement. Hook names refer to the scripts in the installed CoreRPG archive. Recheck these contracts on upgrade.

| Owner and assigned function | Native path and reason to retain the assignment | Regression check |
|---|---|---|
| Effects · EffectManager.parseEffectCompSimple | No component parse hook. Normalise GURPS dice, then augment the native component with set, scale, disable and rounding data. A query hook would miss edits and text rebuilds. | Effect expressions |
| Effects · EffectManager.rebuildParsedEffectCompSimple | Native rebuild drops custom amount notation. Return original text for these components only. | Round trips |
| Effects · ActorEffectManager.evalEffectTagsBonus | onActorGetBonus runs after Core parses H as half. Protect HT, HP and rounding words before lookup. Margin tags (`[MOS]`, `[MOF]`, `[MOV]`) still unresolved at this point give no value and record an error on the effect. | Bracket scores |
| Effects · EffectVarManager.onEffectAddSetupDuration | setUnitDurationMult handles minutes. Native setup clears units before onEffectPreAdd, losing hours and days. | Time units and counters |
| Effects · EffectQueryManager.getConditionalCheckFromDescriptor | setConditionalCheck descriptors match a finite list. Fall back to numeric HP multiples only for unknown descriptors. | HP and inversion |
| Effects · EffectQueryManager.checkConditionParse | Parentheses are parsed as function calls before descriptor lookup. Match known literal names first, then delegate. | All Out Defense (Dodge), aliases |
| Effects · EffectManager.getEffectStringConditions | Native public filtering must run first. Its capitalisation loses canonical spelling. No output formatter. | Private and public summaries |
| Effects · EffectManager.onCheckEffectAddIgnoreIsNewEffectLonger | Core compares bare durations. Convert both to seconds first so 60 seconds cannot replace 8 hours. | Mixed duration units |
| Effects · EffectQueryManager.checkEffectsExpiration | Core expires an effect on each tag query. Collect the matched parts for GURPS queries and spend them once when the roll has read every tag. Delegate other queries. | One Roll, Apply Each Once and Twice per round |
| Effects · EffectManager.message | Default pre-add duplicate notices can precede cancellation. onEffectPostAdd is too late to protect private duplicates. Scope privacy to the previous pre-add callback. | Pre-add cancellation and privacy |
| Actor · ActorHealthManager.isDyingOrDead | Health status and summary hooks cannot represent down effects independently of wound status. Keep native status fallback. | Death marker, enemy skip |
| Combat · CombatManager.isActorToSkipTurn | Core checks SKIPTURN, faction, death and visibility directly. Sort and turn events cannot veto selection for a manual skip flag. | Skip flag, skipped stun recovery |
| Modifier stack · ModifierStack.addSlot | Core hard-codes six with no capacity handler. Keep ten and refresh the control on overflow. This replacement cannot chain a six-slot implementation. | Eleven additions |
| Consciousness · ActionsManager.roll | Direct tower throws bypass targeting. Pre-encode does not support cancellation or deferred resume. Hold only eligible host tower throws, delegate the rest. | Before/after, tower and duplicate release |
| Actions · ActionsManager.getTargetingGroups | Core offers no final priority for onActionPostTargeting. Chain native targeting and all extension listeners before deciding which groups need a hold or split. Return ordinary groups to native actionRoll. | Later listeners edit split, held and linked groups before dispatch |
| Actions · ActionsManager.actionDropHelper | DiceTowerManager.onDrop bypasses targeting and the helper has no pre-modifier filter. For disableable GURPS types, use native drag decoding and modifier handling with the Ctrl-click filter between them. Delegate all other drops. | Fully and partly disabled native tower drops |

## Native registrations

Keep these APIs. Rows broadly follow the script order in base.xml. Risk and coverage are grouped by lifecycle. Desktop, rendering, migration and campaign persistence are covered by the in-app checks in tests/README.md.

| Managers | Registration and requirement | Risk and check |
|---|---|---|
| GameSystem, library and options | Init, vision, death marker types, record filters and option buttons | Duplicate markers tested. Verify desktop filters live. |
| Effects, presets, builder, language | Unit multiplier and expiration display, condition groups, conditional checks, onEffectCheckCompFilter, onActorGetBonus, effectdice result, onEffectPreAdd/PostAdd, onEffectTextEncode/Decode and the onActorEffectConditionImmune function. LanguageManager.CHAR_LANGUAGE_LIST selects traits.languagelist. | Chain prior filter and lifecycle callbacks. Functions that return a GURPS value are replaced, as described under [Implementation notes](#implementation-notes). Test cancellation, text, aliases, queries and visibility. Check preset and language UI live. |
| Actions, actor, combat | onActionPostTargeting follows type targeting and precedes group iteration. Leave actionRoll native. Use health colors, status, summary and field maps, CT effect deletion, sort/reset, start/end turn chaining, reach and post-add callbacks, and observers for tracker fields and effects. | Test split, disabled and held actions once, death markers and skipped turns. Check vehicle reach live. |
| Defense queue, version, sharing, encumbrance, dice, tokens | Chat attack drop, host OOB and CT deletion, import events, CampaignDataManager2.addPregenChar, record and window share callbacks, the encloadnoround option, field updates, dice keys and default token health/effects | Check cleanup in queue tests. Verify imports, pregenerated characters, item changes, sharing and tokens live. |
| Character and combat records | Item add/remove, carried state and DB attribute, point and resource observers | Drop, pool and equipment tests. Check sheet recalculation live. |
| Action managers, ability actions and party | Native mod/result, ranged post-roll and defense targeting. Host application OOB for damage, healing and initiative. PowerActionManagerCore action types. The host party tab is registered only when `ENABLE_GM_TAB` is set, and it is currently off. | Test handler bindings, old metadata, checks and party stack. Verify chat and drags live. |
| Attack results, prompts and contests | The `onGurpsAttackResolved` event, prompt, reply and dismissal OOB, option callbacks, login and identity events, CT deletion, public attack and combatant observers and the `/contest` command. | Test request routing, withdrawal and takeover. Verify prompts with a connected player live. |
| Injury, pending, consciousness | onInjuryPostApply, OOB choices, throws, results, focus, removal, action and release. Login and identity events, onEffectAdd, CT deletion, CT effect pre-delete, token move and keyed onActionPostResolve. | Chain the previous keyed handler. Check stale results and holds. Verify movement live. |
| Sequences | Chain onActionGetRoll, keyed post-resolve, the effect result handler and onEffectDelayedUpdateComplete. OOB use and result, combatant ID observers and CT deletion. | Test queue order, cancellation and privacy. Verify recipients live. |

## Manager boundaries

The script order in base.xml matters. Keep GameSystem and DataCommon ahead of consumers, the action dispatch manager ahead of action types, and consciousness ahead of sequence post-resolution handlers.

- **EffectManagerGURPS4e** owns the public constants, condition registry, CoreRPG registrations, add/remove decisions and message privacy. Its delegates keep signatures and return values intact. Other modules call these delegates so existing extension wrappers still run. Helpers without a delegate, such as action duration and margin tag parsing, are called directly.
- **EffectAmountManager** parses component amounts using the previous Core parser, evaluates scores and handles rounding. **EffectQueryManagerGURPS4e** combines filtered components, checks conditions and immunity, and computes effective move and defense. **EffectDurationManager** handles units, counters and text encoding. **EffectOngoingManager** processes turn effects, FPCOST and pending effect dice.
- **ResourceManager** keeps PC resource levels within their limits and supplies their colour. A maximum only applies above the minimum. InjuryManager remains responsible for injury, fatigue, healing and GM damage decisions.
- **RequestManager** provides request IDs, owner lookups and safe removal before callbacks. Each manager keeps its own queue rules and registers its own CT delete handler when it needs one.

## Roll flow

1. RollableManager pairs each control with its builder and preview. Success rolls use the shared performAction and getRollPreviewText paths. Damage can produce multiple rolls. Dice previews use the registered modifier with bPreview and ignore expiration.
2. CoreRPG selects targets and runs all onActionPostTargeting listeners. The GURPS targeting wrapper then filters disabled actions before testing consciousness. Ordinary groups stay in Core. Resume held or split groups directly with their saved targets. Every held roll keeps the modifiers it was made with and leaves the current modifier stack alone.
3. Each type keeps native mod and result handlers. Ranged post-roll and defense targeting stay separate. Shared success messages feed chat or the defense queue. Damage is queued for the GM through the routes described under [Damage rolls](#damage-rolls). Healing and initiative retain independent payloads and use notifyApply and handleApply.
4. PC and NPC combat rows display the same steps in the expanded editor and the compact icon list. Named rolls resolve the sheet value on hover and use. Positive levels specify fixed skill checks. The lightning (Run) button starts a sequence. A roll in the first position selects the outcome. The host records each possible branch at the start and verifies the selected one when the check resolves. Later checks roll once with an empty target group. The queue tracks their completion against the source so a late completion message cannot skip a pending check. PowerActionManagerCore handles individual steps and linked roll builders. PowerManagerCore keeps its existing handler table and default actions path.
5. The host checks the actor path and current settings, accepts remote requests only for owned PCs, resolves the target snapshot and calls performActionQueue. The chained onActionGetRoll delegates other entries. A unique step key separates consecutive self actions. Each eligible target completes once. Delayed effects flush before the next step.
6. The host assigns a fresh `gurpscombatantid` to each combat tracker entry at tabletop initialisation and on `onChildAdded`. CoreRPG's field change handler restores the host ID if a record copy overwrites it. The sequence captures the caster and target IDs from the shared tracker. The native delete handler invalidates the ID even if a later combatant reuses the path. Recheck the selection at dispatch, when dice land and when applying results. The post-delete handler retires missing targets so CoreRPG can advance to the next use.
7. CoreRPG keys the queue by character sheet. Before advancing it after completion or cancellation, resolve the caster again from the sheet path so a later use gets the current tracker entry. Each queued step retains its original caster ID. For `[SELF TO TARGETS]`, CoreRPG passes only the filter targets to `onActionGetRoll`. The hook checks the caster separately so CoreRPG can skip a stale self effect and continue the queue.
8. Healing and damage validate the current step in their registered result handlers. The host chains CoreRPG's effect handler at tabletop initialisation to check the bearer and any filter targets before application. The merged manualroll_entry delegates normal submissions to CoreRPG and retires only the current use on cancellation.

The host reads the ordered steps once per sequence start and builds all possible branches in one pass. It reads the sheet again when dice return. Cancelling a manual opening roll, failing a consciousness hold or disabling the opening for every target sends a `cancel` outcome through the sequence result handler. The host releases that use's saved branches and remembers its ID to ignore late results. Other opponents retain their own uses.

### Roll presentation

A roll must reach chat before anything it causes. A result handler can discard a stale roll without a message, such as a replaced sequence step, damage for a replaced combatant or a consciousness check that is no longer due. For every accepted roll it sends the roll message first. It then submits or applies the result, including OOB messages, database changes, tracker rows and turn order. Notices, summaries and follow-up rolls come after the roll.

A summary normally follows the change it reports. Injury summaries are the exception: `ActionInjury.applyOutcome` posts the outcome before applying its effects, so any effect notices appear below it.

Initiative rolled from the combat tracker has no dice throw. It follows CoreRPG's `helperRollEntryInit`, which sets the value and then posts a local GM message.

The roll-first rule applies on the host and on player clients. A client sends its roll message before it submits the result, because the host may respond immediately. Send result summaries with `Comm.deliverChatMessage`, passing `""` as the recipient for GM-only text. `Comm.addChatMessage` and `ChatManager.SystemMessage` write only to the local chat window and may appear above a delivered roll. New roll types need a test that checks this order.

GURPS result handlers call `RollPresentationManager.present` around message construction or delivery when a display error could interrupt resolution. The guard logs only a fixed category, omits the exception and never retries a delivery. Attack handlers use the normal message builder's totals and fall back to `ActionsManagerGURPS4e.getCheckValues` if it fails. The summary listener guards its own output so the next listener can run.

Keep rules, database changes, OOB submissions and CoreRPG dispatch outside this guard. Extensions can still wrap the public GURPS message functions. CoreRPG retains its result and post-resolution callbacks.

### Active defense resolution

The campaign option `AUTOATTACKRES` defaults to `off`. The host upgrades the former `on` to `all`. The `pc` and `npc` choices filter by attacker, while `AUTOINJROLL` uses the injured character. Vehicles are neither, so only `all` covers their attacks, and automatic injury checks never apply to them. For eligible attackers, `DefenseQueueManager` also submits targeted player misses and single critical hits through the owned PC's `gurps_defense_results` record. Their chat messages carry the placeholder drop key `-`, so dropping them on another target does nothing. The host resolves them immediately. A defendable attack starts a separate `AttackResolutionManager` context for each pending CT row, including later drops of the same attack. Untargeted rolls wait for a valid drop.

The host calls `GameManager.callEventFunctions("onGurpsAttackResolved", tContext)` after consuming the context. The event is local. Listeners can report the outcome or send the eligible owner a damage request. `sUse` identifies the individual defense or immediate result, while `sResult` identifies the original attack. The context includes participant paths, attack type, weapon and mode, privacy, `tAttack`, optional `sDefense` and `tDefense`, `nPotentialHits` and `sOutcome`. `sModePath` is the database path of the weapon mode. `nRemainingHits` is the number of hits that got through and is absent for cancelled and unreported results. `bUndefended` is set when the defender chose Not Defended. Both checks use `getRollResult`. Honor `bSecret` and never attach this context to a roll or shared record.

The host's `AttackResultChat` listener reads `SHOWATTACKRES` at resolution time. Off is the default. GM only delivers the summary to the host. All broadcasts one summary only when the context is public, the attacker is visible and CoreRPG's `ActionsManager.getShowResultToPlayer` allows the result for the visible defender. Otherwise the message goes only to the GM. The queue preserves the original attacker's hidden state across later chat drops. The summary uses display names and carries no dice, drop key or context. Cancelled and unreported entries produce no summary.

CoreRPG sets the secret flag on GM dice at launch when `REVL` is off. Attack, defense, damage, injury and contest opening modifiers mark ordinary GM rolls with `bGurpsHiddenDice` before launch. This preserves eligibility for player prompts and [public PC injury results](#injury-rolls-and-prompt-visibility). Only the GM can drop a hidden GM chat roll onto another target.

The host numbers pending attacks with a persistent counter. The number sets the queue order and forms the attack key that matches defenses to attacks.

| `sOutcome` | Meaning |
|---|---|
| `miss`, `defended` | No hits remain. |
| `hit`, `criticalhit` | A failed defense leaves all potential hits. A partially avoided burst retains the remaining hits. A critical burst always retains at least its first hit. |
| `unreported` | A legacy acknowledgement or incomplete local roll supplied no usable result. No outcome is inferred. |
| `cancelled` | The GM cleared the entry, a participant left the tracker, or `closeHiddenAttacks` closed the entry while the GM helper was off. |

For every successful active defense against multiple hits, the host subtracts one plus the modified defense margin from `nPotentialHits`, with a minimum of zero for ordinary bursts and one for critical bursts. A critical defense sets the count to that minimum. Zero produces `defended`. The chat listener derives the avoided count from the two hit counts. No additional dice, player payloads or damage events are needed. Both burst rules [differ from the Basic Set](#intentional-differences-from-the-basic-set) by design.

Cancelling an attempt leaves its defense pending. The GM's manual dice entry reserves its defense until submission or cancellation. Clearing a row retires the context once. Removing an attacker also clears its outstanding rows on other defenders, including private rows without a sheet link. Narrowing `AUTOATTACKRES` drops excluded contexts without removing CT rows. Switching it off or reloading drops all contexts. Turning the option on only affects new requests. Existing rows can still be resolved manually.

The host remembers validated player attack results for the session, including after the attacker leaves the tracker. This prevents a delayed owner update from reopening an attack or issuing a second damage request. Only attacks requiring defense retain a draggable chat record. The host indexes those records by attacker so removal skips unrelated attack history. Each record tracks the defender's combatant ID at each tracker path, allowing a replacement combatant to receive a drop once.

For an in-scope attacker, the defending client writes one JSON string under the pending attack key in `gurps_defense_answers`. It contains the key, defender CT path, user name, defense type, three d6 faces and effective score after modifiers. A weapon parry uses `parry`. The host checks the current sheet owner, CT path, public attack mapping, key, defense type, integer score and dice. It consumes the transient reply, leaving the pending defense available if validation fails or a GM roll is in progress. Tower dice resolve on the host. Not Defended sends the key, defender and user with `bUndefended` in place of the dice, whether automation is on or off. The queue reports it in chat. If `AUTOATTACKRES` covers the attacker, `AttackResolutionManager` also publishes every potential hit without a defense check.

The host sums the three faces and supplies the effective score with a zero modifier to the same resolution code used for GM rolls. This avoids applying modifiers or spending effects twice. The dice and score are client-reported inputs. The host computes the outcome and margins itself. When `AUTOATTACKRES` does not cover the attacker, the client sends the original path-only acknowledgement.

`PROMPTDEF` and `PROMPTDMG` are local CoreRPG options under `option_header_client` for both the GM and players. Defense defaults to `prompt` for the GM and `off` for players. Existing `on` defense preferences become `prompt`. Disabling the GM helper hides the tracker section and stops new GM-only entries. Public attacks on PCs still support sheet defenses and player prompts. Their rows stay hidden, and `DefenseQueueManager.closeHiddenAttacks` closes them when a turn ends or combat resets. Damage defaults to `off` for everyone.

Each tracker entry keeps an independent selection for defenses, contest rolls, damage rolls, pending hits and injury checks. The controls in `ct/template_ct_prompt.xml` share the Apply Damage layout. The shared `ct_prompt_list.lua` counts eligible rows before paging and keeps the current selection when other rows change. Apply Damage keeps its own hit list for injury recalculation and undo. One damage prompt can cover several hits.

For a new public defense, `DefensePromptManager` offers the attack to the active PC owner. The client waits for the matching public CT field before opening the shared `gurps_contest_prompt` dialog through `ContestPromptManager`. It checks ownership, combatant IDs and visibility when displaying choices and again when rolling. Choices use the GM helper's defense builder and non-consuming previews. The selected roll carries the exact attack key through targeting and uses the normal sheet result path.

The player dialog shows one ready request at a time. Its arrows cycle through all ready defenses, damage rolls, injury checks and contests in arrival order. Pending public links and contests already rolling are excluded. Changing pages releases the previous defense handlers and refreshes the selected request without answering it. A new arrival preserves the selected request. After an answer or withdrawal of the current request, CoreRPG opens the oldest remaining one.

The tracker and standalone dialog share `button_ct_prompt_defense`, `ct_listitem_weaponparry` and the equipment handlers in `DefenseQueueManager`. Player defense prompts include hit counts only when the host shares results. The player prompt supplies an effect-adjusted preview for each available mode and rolls the selected mode path directly. Changes to base defenses refresh the buttons, equipment changes refresh the weapon list and effects on either participant refresh both. The GM helper displays base scores and builds full weapon rolls only for tooltips and rolls.

**Later** or closing the dialog leaves the defense pending. Starting a GM defense, removing the row or a participant, releasing the identity or disabling prompts withdraws the associated requests. Disconnecting drops the owner's outstanding notifications. The GM can still handle pending rows manually.

`ContestPromptManager` remembers accepted and withdrawn request IDs for the client session across contests, defenses, damage and injury checks. A repeated offer cannot reopen a closed dialog or trigger another automatic roll. A withdrawal can arrive before its offer. Manual sheet defenses check that the matching public CT field still exists before submitting dice. Late results for cleared attacks leave the character record untouched.

### Damage rolls

`DamagePromptManager` listens for `onGurpsAttackResolved` on the host. Only `hit` and `criticalhit` with positive `nRemainingHits` qualify. The active PC owner gets public requests exclusively. When that PC's attack is secret, involves a hidden combatant or has a restricted result, nobody gets a request and the damage is rolled manually. For other attackers the GM controls damage. If an owner becomes active while a GM row for their PC is waiting, **Roll damage** sends a public request to that player instead of rolling. A private request closes with a notice to roll manually. `PROMPTDMG` selects immediate execution (`on`), confirmation (`prompt`) or manual play (`off`). Players retain the shared dialog and their former `on` migrates to `prompt` once. The GM uses `sub_damagerolls` under the attacker. Only display fields are stored in the host-only `gurps_pendingdamagerolls` tree. Buttons consume the matching in-memory request once. The original privacy decision and current visibility both apply to GM rolls.

Both automatic and prompted rolls validate combatant IDs, ownership, visibility, hit count and weapon mode. The dialog displays base damage from `ActionDamage.getRolls`. Accepting rebuilds the rolls and checks for formula changes. Both paths send one copy of each damage component per hit through `performMultiAction` with the original defender. Skipping or closing a dialog consumes the prompt without rolling.

Each damage component carries the target path, both combatant IDs and a unique roll ID derived from the request and component index. Tower rolls recover their target at resolution. The GM checks the combatants before accepting a roll ID once for that defender. Identical damage totals from separate hits still create separate entries. Removing the defender from the tracker releases the stored IDs.

When a player rolls damage between tracker combatants, the client sends a `gurpsdamageresult` message directly to the GM. The GM resolves both tracker paths and checks the linked character, owner, combatant IDs and roll ID before creating a review row under the defender. Manual weapon rolls use their own IDs. Damage results stay off the character sheet. The GM still applies injury from the review row.

The GM queues ordinary damage and tower results directly using the resolved actors, even when another user owns the PC. Direct rolls, validated player results, linked damage and dropped results converge on `InjuryManager.queueDamageEntry`. Extensions observing all damage reviews can hook that function.

The host consumes each linked result once per step and recipient. Before sending linked damage or healing, it records the expected message type against the step and combatant ID. The apply handler validates and consumes that entry even if the sequence has advanced. Removing a combatant clears its outstanding deliveries.

### Injury rolls and prompt visibility

`AUTOINJROLL` determines which injured combatants qualify. For an actively owned PC, `ActionInjury` uses the player's settings received through `injuryrolluser`. Until those settings arrive, checks default to Off. The GM's settings apply to all other eligible combatants.

| Per-user setting | Option key | When the check is due |
|---|---|---|
| Automate Death Rolls | `INJROLLDEATH` | HP injury crosses a death-check threshold. |
| Automate Knockdown Rolls | `INJROLLKD` | A wound calls for a knockdown and stunning check. |
| Automate Consciousness Rolls | `INJROLLCONSC` | An eligible action, posture change or movement triggers a consciousness check. |
| Automate Stun Recovery Rolls | `INJROLLSTUN` | Physical or mental stun is active at turn end. |

**Off** (default) skips the check. **On** rolls automatically when possible. **Prompt** creates a pending `injuryrolls` row and focuses `sub_injuryrolls` in the GM's combat tracker. The active owner sees eligible public checks only in the shared dialog. **Roll 3d6** resolves the same pending row. **Let GM roll** or closing the dialog leaves it for the GM. A held action continues to wait for its consciousness check.

**Hidden GM dice.** With **Show GM Rolls** (`REVL`) off, `ActionDamage.modRoll` calls `markHiddenGMDice` before CoreRPG sets `bSecret`. `modRoll` saves the original privacy decision in `bPrivateResult` for every damage roll. Prompted and automatic damage carries `sDamageTargetID`, and `ActionDamage.onRoll` rechecks its privacy with `isPrivateCombatRoll` and `isInjuryResultPrivate` when it lands. Other damage is rechecked when `queueDamageEntry` stores it. Using `bSecret` alone here would suppress both death and knockdown prompts for ordinary GM damage.

`InjuryManager.queueDamageEntry` stores injury privacy in `privatechat`. Applying the hit rechecks visibility and passes `bPrivateResult` through `onInjuryPostApply`. A public hit can produce both prompts while the GM's damage dice stay hidden. Explicitly secret damage, tower rolls and hidden combatants keep the checks with the GM. The GM also decides whether an optional groin penalty applies.

**Injury chat summaries.** The roller posts the usual dice message. Once the host accepts an automatic or manual result, `ActionInjury.applyOutcome` reports the final outcome after immunity adjustments. Player replies carry `sTotal` and `sTarget` for formatting the check and `sPrivate` for visibility. The host retains any privacy restriction from the original request and rechecks actor visibility and CoreRPG result sharing before broadcasting. Restricted summaries go only to the GM.

Attack and injury summaries share `AttackResultChat.getCheckSummary`. Attack, injury and contest summaries are sent by `ActionsManagerGURPS4e.outputResultSummary`, which sends one bold message without dice, always through `Comm.deliverChatMessage` so it follows the roll in chat. Private summaries go only to the GM. `SHOWATTACKRES` controls only attack summaries. `RollPresentationManager` isolates chat failures so the host can still apply effects and resume waiting actions.

## Records and messages

Both Combat tabs store standalone actions in `combat.actionlist`. Opening a trait or ability editor on an unlocked sheet creates a `combataction` child on demand. NPCs use `abilities.abilitieslist` for all abilities and `traits.combataction` for their shared Traits field. The Combat tab binds a second list directly to these nodes when `showincombat` is set and at least one step is configured. The source record supplies the name.

For skills, spells, powers and other abilities, the parent record supplies the opening check. The linked Combat dice button performs a single check. The Combat Run button starts the sequence explicitly. Only the original sheet roll button marks the roll with `bGurpsSheetRoll`. Sheet rolls bind the target snapshot and sequence at dispatch, skipping previews. The result selects the branch through the existing post-resolution callback. Stored steps are follow-ups. Traits and standalone actions retain their explicit opener and Run button.

Heal, damage and effect steps store `seqtarget` as `self` or `targets`. An absent or empty step value inherits the action's `seqtarget`, which defaults to Targets. The editor writes an explicit choice only to the edited step. The host validates the targeting mode at BEGIN and includes each effective recipient in the branch snapshot. In mixed sequences the queue holds only the selected targets. CoreRPG routes Self entries to the original caster once. Explicit effect tags retain their native bearer and filter semantics. Without a selection, a mixed branch must have an eligible Self step to run.

Roll steps always check the acting character. The Combat row shows Run when the opening ability check and the configured Always, Success and Failure steps total at least two. Tie and Manual steps do not count. The trait and ability dropdowns bind their existing subwindow to the full editor when unlocked and a compact icon list when locked. Lock changes preserve the open state for configured sequences. The compact view shares the Combat click, drag and tooltip handlers. Combat expansion remains independent.

The host shares one `tGurpsContext` across the queued entries for a single use. It records the use, actor, action, initial target paths and selected outcome. The existing combatant IDs on each entry still guard recipient identity. Read the context through `AbilitySequenceManager.getCurrentStep`. Keeping it off the roll prevents private results from travelling with chat drags or hotkeys. Later checks leave the opening result intact. A sequence without an opening check follows Success with no `tOpening`.

`ActionsManagerGURPS4e.getCheckValues` returns the dice total, effective target, base score and, when reduced, the original modified score. Each Roll stores its own `rollcapenabled` and `rollcap` (default 16). The preview and chat use `nGurpsRollCap` after modifiers. A follow-up Roll's limit applies only to that check. The host uses `getRollResult` to reconstruct `tOpening` with the total, effective target, success and critical flags, `nMOS`, `nMOF` and signed `nMargin`. Automatic outcomes that contradict the arithmetic difference have zero margin. Use `bSuccess` to distinguish these outcomes from success by zero.

An optional `contest` step immediately follows the opener. Its `expression` stores the opponent's check. The `contestkind` field selects an `attribute` tag, a `skill` name resolved on each target's PC skill list or NPC ability list, or `custom` for the original attribute, ability name or fixed level lookup. Missing kinds retain the original lookup. The picker saves no sheet row ID or score.

The `contestmod` field adjusts the opposing score and `contestmode` selects ordinary Quick Contest (empty), `resist` or `regular`. The numeric flag `contestcapenabled` activates the positive integer `contestcap` (default 16). Legacy `contestrule16` and `rule16` entries supply the initial settings until the first edit. BEGIN captures one other CT combatant, the normalized contest settings and the Success, Failure and Tie branches.

The Contest cap limits the opening score to the higher of `contestcap` and the opponent's resistance, meaning its opposing score after `contestmod` and effects. At BEGIN the host reads that score with `ContestManager.getCapAgainst`, which previews the check without spending effects. If the opening Roll also has a cap, the lower limit applies. A client cannot rely on reading the opponent's sheet, so it applies only the Roll cap. If the score is above `contestcap`, its chat message notes the Contest cap. The contest summary then gives the final score if the Contest cap lowered it.

The host validates the original modified check and saved settings before calling `ActionsManagerGURPS4e.applyOpeningCap`. This recalculates the opening outcome and margins before branch selection and keeps the original score in `nUncapped` on the host.

`AUTOCONTESTRES` defaults to `all` and checks the initiator after the opening roll. The `pc` and `npc` choices leave out vehicles, so only `all` covers contests they start. Excluded contests stop without dispatching an unopposed branch. An eligible failed Resistance opener resolves immediately. Otherwise `ActionContest` checks the active PC owner's `PROMPTCONTEST` for public checks and the GM's setting for private, NPC and unowned responses. Off ends the use before opposing effects are consumed. For On or Prompt the host prepares the response with the target's effects and the initiator as opponent, bypassing both modifier stacks and the target's own sequence.

For contests, `bHostOnly` controls who may respond and `bSecret` protects chat and follow-ups. The host uses `isPrivateCombatRoll` on its own opener and the submitted secrecy flag on a client opener. An explicit secret roll, dice tower roll or hidden participant requires a host response. Hiding ordinary GM dice leaves the active owner's preference in force. The prompt carries only the opposing check and routing and display fields. It never includes the opening result. Once the contest resolves, everyone receives the summary with the outcome and any margin. Summaries of secret contests go only to the GM. With `REVL` off, the host treats every contest as secret for the summary and follow-ups, including contests started by a player. Players can still be asked to roll.

For multiple opponents, `contestOpeners` makes one copy of the opening roll per distinct non-caster CT path. Run, sheet dispatch and dice tower entry share this logic. Each copy receives its own BEGIN, use ID and single captured opponent. CoreRPG applies modifiers in one batch, with each copy resolving its own opponent for effects. Each completed contest queues its matching steps independently, including Self and Roll steps. The host still rejects a contest BEGIN containing multiple paths. Unopposed actions retain their shared opening roll and target list.

GM Prompt binds `sub_contestrolls` to host-only display rows under `gurps_pendingcontestrolls`, grouped by responder CT path. Roll or Discard consumes the matching request once. For a public check, if the PC's owner has since become active with On or Prompt selected, Roll sends the request to that player. A request already transferred from a player stays with the GM. Binding the list removes stale rows. Player Prompt uses `ContestPromptManager` and the shared dialog. On starts dice directly on the selected machine. Player dice bypass the pager and return three faces for host validation against the prepared score.

Passing, cancelling player dice, leaving the identity or disconnecting transfers the prepared roll to the GM's current setting. The GM can explicitly roll the oldest waiting player request with `/contest`. Takeover retires the player ID and rechecks the participants, action and privacy before issuing a fresh host ID. The prepared roll preserves single-use effects across transfers. Narrowing scope withdraws excluded requests. Changing a preference retires obsolete prompts without starting new rolls.

`ActionContest` keeps the continuation on the host, keyed by a fresh `sGurpsContest` for each throw. Cancellation and CT removal drop pending requests. The post-resolution callback checks the responder and effective score, then revalidates the use before continuing. For Quick Contests, `ContestManager.resolve` compares the checks and treats resistance ties as Failure. `tMargins` contains the actor's adjusted margins and `nMOV`, which is zero unless the actor wins.

Each Regular Contest resolves one pair of checks per opponent. `prepareRegular` applies B349's extreme-score adjustment to the already capped `tOpening`. `ContestManager.resolve` compares the success flags of `tActing` and `tOpposing`. Matching flags select Tie regardless of margins, with no reroll, as described under [Intentional differences from the Basic Set](#intentional-differences-from-the-basic-set). Otherwise the actor's success flag selects Success or Failure. The host dispatches the matching branch, including Always steps, once. All three outcomes supply the actor's adjusted `nMOS` and `nMOF` in `tMargins`. Omitting `nMOV` makes dependent effects skip cleanly.

At dispatch, `getQueuedRoll` resolves `[MOS]`, `[MOF]` and `[MOV]` in the queued effect description and duration using that entry's `tMargins` or `tOpening`. CoreRPG still handles source scores, formulas and duration units. A missing margin or invalid expression skips only the affected step. Direct action clicks and drags check for missing margins before dispatch. The global effect path flags unresolved margins during tag evaluation so the pre-add hook can reject the effect before it reaches the tracker.

Effect actions retain the numeric `duration` field. The editor stores a single optional margin expression in `durationexpr` and clears it when a fixed number is entered. Both fields participate in branch validation. The host keeps the expression on the queue entry and puts a positive calculated duration into the effect roll's `nMod` before native dispatch. A nonpositive calculated duration skips that step. A fixed zero retains its existing behavior. Permanent and end-next expiration ignore duration.

Each action owns an ordered list of `gurpsactions` children with a name, type and expression. Cards, icons and execution sort by `steporder` and then by record ID. Moving a step updates the numeric positions in place and preserves record identities. The `condition` field accepts `success`, `failure`, `tie` and `manual`, and a blank value means Always. Sequences skip Manual steps, which run only when clicked or dragged. A first Roll step set to Manual does not open the sequence. Effects use `duration`, `unit`, `expiration` and `initsource`. The action builder edits the draft expression locally until Add step. For saved steps it edits `expression`. The global Effect Builder continues to use `label`.

Roll steps store the category in `rolllist` and an attribute tag or actor-relative ability ID in `rollref`. When both fields are empty, a positive saved `level` defines a fixed skill check even if the expression is blank. Selecting a replacement clears the fixed level. A missing linked entry stops the branch. The picker in `combat_action_roll.lua` displays the base score with the signed `rollmod` adjustment, limited by the Roll cap when enabled. Only the modifier is added to the roll's `nMod`. The opening and follow-up snapshots include the selection, effective fixed level, modifier and Roll cap.

Older Roll steps can store just a name in `expression`. When both selection fields are empty and there is no positive fixed level, `AbilityActionManager.getRollSelection` checks attribute aliases first, then looks for one exact name on the acting character after trimming and lowercasing. PCs search Skills, Spells, Powers and Other together. NPCs search Abilities. The editor watches the ability lists for changes and leaves the record untouched until the user chooses an entry. The sequence snapshots include the resolved list and row ID, so changing the match while a check is pending cancels that use.

`VersionManagerGURPS4e` migrates characters, combat records and saved effects from earlier data versions when a campaign loads, and characters when they are imported. PCs keep abilities under charsheet.*.abilities in skilllist, spelllist, powerlist or otherlist. Migrations move older ability lists there and preserve saved levels. Character pools use traits.resourcelist. Existing GM party notes and counters stay in gurpsgm, outside both PC and party records, while the GM tab is off. CT injuryrolls retain their privatechat flag. The separate gurps_pendingdefenses tree is host-managed.

| Message or channel | Resolution |
|---|---|
| gurpssequencebegin / gurpssequence | Before rolling, the client sends the caster ID and the selected target paths and IDs in matching order. The host rejects a replaced caster and skips replaced targets. It matches the result, including a tower result, to the recorded use, actor, ability and owner. Opening checks require a 3d6 total in `sTotal` and the effective score in `sTarget`. The host checks that the reported outcome agrees with these values. Uses without a check omit both fields. |
| gurpscontestuser | Clients send their local roll mode on join and change. The host treats unknown or absent values as Off and clears the stored mode on disconnect. |
| gurpscontestprompt / gurpscontestreply / gurpscontestdismiss | The host addresses the active owner with the expected roll mode and initiator type. Both sides match the PC path, CT path and combatant ID. The host checks the pending ID and current owner. Three d6 faces resolve the check, a pass transfers it and a preference mismatch cancels it. Withdrawal invalidates queued prompts and delayed rolls. |
| gurpsdefenseprompt | The host sends the public attack key, owner, PC path, both CT paths and combatant IDs, weapon and mode names and attack type. When results are shared it adds the hit count and, for a critical burst, the number of hits that can be defended. The shared `gurpscontestdismiss` message withdraws the attack key. Player rolls use the sheet defense channel. |
| gurpsdamageprompt | Addressed to the active attacker owner. Carries a request ID, user and character, both CT paths and IDs, weapon and mode identifiers, attack type and confirmed hit count. The player builds rolls locally. |
| gurpsdamageresult | Player to GM only. Carries the linked character, user, CT paths and IDs, roll ID, resolved total, armor divisor, damage descriptors, rolled effects and privacy flag as strings. |
| injuryrollthrow / injuryrollresult / injuryrolluser | Per-user choices select automatic rolls (`on`), manual prompts (`prompt`) or no check (`off`, the default). A player echoes request ID, CT path, roll kind and user. The host compares the outstanding request and active identity. Disconnects rethrow on the GM. A timeout can move a still-needed roll to a manual row. Its outstanding result remains valid only while that row exists. |
| injuryrollfocus / injuryrollremove and manual results | The GM tracker focuses the pending section. The player tracker excludes prompted checks before counting pages. Either the notification or a public CT row update can open the active owner's dialog. The client also checks existing rows at startup and identity activation. It accepts each `promptid` once per session after the row and combatant are ready, then rechecks ownership, combatant ID and row before rolling. The host verifies CT ancestry, visibility flag, kind, actor and claimed owner for player changes. Optional penalties stay with the GM. |
| injuryrollaction / injuryrollrelease | The host checks ownership, tracker path and `gurpscombatantid` for remote actions. A release consumes its waiting action once. A failed check cancels the held defense or the current linked sequence. On deletion the host waits for the post-delete callback before releasing the hold so queued steps see the updated tracker. |
| gurps_drop_attack_result | Player results arrive under `gurps_defense_results` on the owned PC. The host validates them and stores chat keys. Public drops reference an existing result. Deleting the combatant clears defense state. |
| Sheet defenses | For public attacks between visible combatants, the host copies the attack key and attacker path to the defending PC's CT entry under `gurps_defense_attackers`. A single explicit target wins. Otherwise, all pending public attacks must identify the same attacker. The client binds the oldest matching key before rolling. With the GM helper off the host sets `gurps_defense_newestfirst` on that entry, and the client binds the newest matching key from any attacker instead. It reports the result through the owned PC's `gurps_defense_answers` as described under Active defense resolution. |
| applydmg / applyheal / applyinit | Linked healing and damage carry both `sGurpsRecipient` and `sGurpsStep`. Linked damage and player rolls outside the owned PC tracker flow use applydmg. Damage awaits GM review. Ordinary messages omit both keys. |

CoreRPG manager_oob.lua calls the handler with msg only. User fields are claims. Request IDs correlate replies and do not establish identity or prove client dice totals. Use matching host and client versions. Extensions constructing injury replies or removals must include sUser, sActor and sKind. Older messages missing these fields are ignored. Private rolls rely on host-side routing and the existing visibility checks.

## Intentional differences from the Basic Set

These are deliberate design choices. Do not change them to match the book.

| Topic | Basic Set | This ruleset |
|---|---|---|
| Rapid-fire defense | A successful Dodge avoids one hit plus its margin of success (B375). No equivalent is given for Block or Parry. | Every active defense, including weapon parries, avoids one hit plus its margin of success. The GM decides which defenses are allowed. |
| Critical bursts | A critical hit allows no active defense (B381). Bursts have no separate rule. | The first hit of a critical burst always lands. The defender can use an active defense against the remaining hits. |
| Regular Contests | If both sides succeed or both fail, they roll again until one succeeds and the other fails (B349). | Each side rolls once and the outcome is posted. If both succeed or both fail, the outcome is a tie. Continuing the contest takes a new use of the action. |
| Contest cap | The attacker's effective skill is limited to the higher of 16 and the defender's resistance. This applies only to supernatural attacks resisted by a living or sapient subject (B349). | The cap is off by default, can be set to any positive whole number and is available for every contest type. It is set separately on each action. |

## Implementation notes

These rules are easy to break and are not obvious from the code.

**Actions**

- Held and partly blocked rolls already have their final target groups. Resume them directly. Re-entering `actionRoll` would run the targeting callbacks a second time.
- Register one database handler per path and event in each manager, including handlers added through `CombatManager`. If a change needs two updates, make both in that handler so their order is explicit.
- Each manager registers its roll handlers in onInit, and CoreRPG keeps the functions it was given. An extension that wraps a handler before then takes part automatically. One that wraps it later must register the handler again.
- Bind a sequence only when a sheet roll is dispatched. A drag can be cancelled, saved as a hotkey or previewed first.
- Hotkeys saved before `sKind` existed carry only the description.
- A saved roll can still carry metadata from an earlier sequence. A fresh manual dispatch must not inherit a previous result's guard.
- CoreRPG's dice tower carries no targets. A player's secret Self step sets `bGurpsTowerSelf`, and the heal, damage and effect result handlers then use the roller as the recipient. The effect handler removes the localized tower prefix from a copy for CoreRPG's decoder. The original chat roll retains the prefix.

**Sequences**

- CoreRPG owns queue lifetimes, including `/cq`. GURPS tracks only the casting actors and keeps one Core queue per use.
- The host owns sequence IDs. The CT field lets a player capture the same identity before a delayed BEGIN arrives.
- The native queue counts targets before `onActionPostTargeting`. Reconcile its completion list with any extension edits made during that event.
- CoreRPG accepts any completion while its tracking list is empty. Track one completion against the source so a late message cannot advance the queue.
- A suppressed roll has no completion event. Remove it from the step's target list before dispatch.
- A no-dice effect can resolve while CoreRPG still has database changes buffered. Defer the next roll so those changes land first.
- Only scalar metadata survives a dice throw or tower transfer.
- Comparing snapshots must never call a roll builder or read a new target selection.
- An empty filter would apply an effect to everyone. Skip the step when its filter targets have gone.
- Sheet-linked Roll steps store an actor-relative row ID. The current sheet supplies the name and level at roll time. Fixed checks keep their saved level. Both use current effects.
- The `REVL` option covers only GM rolls, so CoreRPG applies it on the host. Recheck on the host at each asynchronous step and never clear earlier secrecy.
- CoreRPG closes the manual roll entry both on cancel and after a submission. A launched throw keeps the step until its dice land.

**Damage review**

- Keep the hit selection local to the combatant. Filter the list but never move database entries, because pending effect dice refer to their paths.
- Apply uses only the calculation made by that click, never an earlier preview. A preview can use the editor's choices. Apply reads the saved choices and records the components it used for expiration.
- An entered injury that differs from the calculated value is a manual override. When a recalculation matches the entered value, `injuryoverride` keeps the override.

**Party sheet**

- The GM tab is off while `ENABLE_GM_TAB` in `manager_party_GURPS4e.lua` is false. The Main tab's party checks do not depend on it.
- CoreRPG shares `partysheet` with players. GM notes and counters stay outside that tree, keyed by character so membership changes keep them.
- The party sheet is a singleton. GM controls and pending results live only in the open window, because `partyinformation` is public.
- Only CoreRPG's name and link are shared. Never create fields on another player's sheet or copy their stats into `partyinformation`.

**Effects and requests**

- `onActorGetBonus`, `onActorGetHealthStatus`, `onActorGetHealthSummary` and `onActorEffectConditionImmune` replace any earlier function, because GURPS supplies the whole result. The immunity function returns an empty list on purpose. `onEffectPreAdd` has already refused every blocked effect, and CoreRPG's version would remove parts of the effects that were allowed.
- CoreRPG condition group keys are case-sensitive, and Core searches only group members. Literal legacy effect names are matched as well.
- Request IDs only correlate events. Automatic injury throw IDs stay numeric so the timeout queue can sort oldest first. Player dialog IDs use the `injury-` prefix for injury checks, `damage-` for damage and `attack-` for defenses. Contest IDs have no prefix. Snapshot the keys before callbacks, which can replace or finish a request synchronously.
