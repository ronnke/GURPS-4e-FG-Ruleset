# GURPS 4e and CoreRPG

## Integration audit

Reviewed against the installed CoreRPG and 5E archives for Phase 4. No archive is modified. Order follows the original base.xml registrations. Each retained assignment below is a function wrapper except the slot replacement. Hook names refer to the scripts in the installed CoreRPG archive. Recheck these contracts on upgrade.

| Owner and assigned function | Native path and reason to retain the assignment | Regression check |
|---|---|---|
| Effects · EffectManager.parseEffectCompSimple | No component parse hook. Normalise GURPS dice, then augment the native component with set, scale, disable and rounding data. A query hook would miss edits and text rebuilds. | Effect expressions |
| Effects · EffectManager.rebuildParsedEffectCompSimple | Native rebuild drops custom amount notation. Return original text for these components only. | Round trips |
| Effects · ActorEffectManager.evalEffectTagsBonus | onActorGetBonus runs after Core parses H as half. Protect HT, HP and rounding words before lookup. | Bracket scores |
| Effects · EffectVarManager.onEffectAddSetupDuration | setUnitDurationMult handles minutes. Native setup clears units before onEffectPreAdd, losing hours and days. | Time units and counters |
| Effects · EffectQueryManager.getConditionalCheckFromDescriptor | setConditionalCheck descriptors match a finite list. Fall back to numeric HP multiples only for unknown descriptors. | HP and inversion |
| Effects · EffectQueryManager.checkConditionParse | Parentheses are parsed as function calls before descriptor lookup. Match known literal names first, then delegate. | All Out Defense (Dodge), aliases |
| Effects · EffectManager.getEffectStringConditions | Native public filtering must run first. Its capitalisation loses canonical spelling. No output formatter. | Private and public summaries |
| Effects · EffectManager.message | Default pre-add duplicate notices can precede cancellation. onEffectPostAdd is too late to protect private duplicates. Scope privacy to the previous pre-add callback. | Pre-add cancellation and privacy |
| Actor · ActorHealthManager.isDyingOrDead | Health status and summary hooks cannot represent down effects independently of wound status. Keep native status fallback. | Death marker, enemy skip |
| Combat · CombatManager.isActorToSkipTurn | Core checks SKIPTURN, faction, death and visibility directly. Sort and turn events cannot veto selection for a manual skip flag. | Skip flag, skipped stun recovery |
| Modifier stack · ModifierStack.addSlot | Core hard-codes six with no capacity handler. Keep ten and refresh the control on overflow. This replacement cannot chain a six-slot implementation. | Eleven additions |
| Consciousness · ActionsManager.roll | Direct tower throws bypass targeting. Pre-encode does not support cancellation or deferred resume. Hold only eligible host tower throws, delegate the rest. | Before/after, tower and duplicate release |
| Actions · ActionsManager.getTargetingGroups | Core offers no final priority for onActionPostTargeting. Chain native targeting and all extension listeners before deciding which groups need a hold or split. Return ordinary groups to native actionRoll. | Later listeners edit split, held and linked groups before dispatch |
| Actions · ActionsManager.actionDropHelper | DiceTowerManager.onDrop bypasses targeting and the helper has no pre-modifier filter. For disableable GURPS types, use native drag decoding and modifier handling with the Ctrl-click filter between them. Delegate all other drops. | Fully and partly disabled native tower drops |

## Native registrations in load order

Keep these APIs. Risk and coverage are grouped by lifecycle. Desktop, rendering, migration and campaign persistence checks require the live checklist in tests/README.md.

| Managers | Registration and requirement | Risk and check |
|---|---|---|
| CharacterListManagerGURPS4e, GameSystem, library and options | Standard drops, init, vision, death marker types, record filters and option buttons | Duplicate markers tested. Verify desktop filters live. |
| Effects, presets, builder, language | Unit multiplier and expiration display, condition groups, conditional checks, onEffectCheckCompFilter, onActorGetBonus, effectdice result, onEffectPreAdd/PostAdd and onEffectTextEncode/Decode. LanguageManager.CHAR_LANGUAGE_LIST selects traits.languagelist. | Chain prior filter and lifecycle callbacks. Test cancellation, text, aliases, queries and visibility. Check preset and language UI live. |
| Actions, actor, combat | onActionPostTargeting follows type targeting and precedes group iteration. Leave actionRoll native. Use health colors, status, summary and field maps, CT effect deletion, sort/reset, start/end turn chaining, reach and post-add callbacks. | Test split, disabled and held actions once, death markers and skipped turns. Check vehicle reach live. |
| Defense queue, version, sharing, encumbrance, dice, tokens | Chat attack drop, host OOB and CT deletion, import events, record and window share callbacks, field updates, dice keys and default token health/effects | Check cleanup in queue tests. Verify imports, item changes, sharing and tokens live. |
| Character and combat records | Item add/remove, carried state and DB attribute, point and resource observers | Drop, pool and equipment tests. Check sheet recalculation live. |
| Action managers, ability actions and party | Native mod/result, ranged post-roll and defense targeting. Host application OOB for damage, healing and initiative. PowerActionManagerCore action types and host party tab. | Test handler bindings, old metadata, checks and party stack. Verify chat and drags live. |
| Injury, pending, consciousness | onInjuryPostApply, OOB choices, throws, results, focus, removal, action and release. Login and identity events, onEffectAdd, CT pre-delete effect, token move and keyed onActionPostResolve. | Chain the previous keyed handler. Check stale results and holds. Verify movement live. |
| Sequences | Chain onActionGetRoll, keyed post-resolve and onEffectDelayedUpdateComplete. OOB use and result. | Test queue order, cancellation and privacy. Verify recipients live. |

## Manager boundaries

The script order in base.xml preserves all existing relative positions. New helpers have no registration side effects. Keep GameSystem and DataCommon ahead of consumers, the action dispatch manager ahead of action types, and consciousness ahead of sequence post-resolution handlers.

- **EffectManagerGURPS4e** owns the public constants, condition registry, CoreRPG registrations, add/remove decisions and message privacy. Its delegates keep signatures and return values intact. Internal cross-module calls go through the public manager so existing extension wrappers still run.
- **EffectAmountManager** parses component amounts using the previous Core parser, evaluates scores and handles rounding. **EffectQueryManagerGURPS4e** combines filtered components, checks conditions and immunity, and computes effective move and defense. **EffectDurationManager** handles units, counters and text encoding. **EffectOngoingManager** processes turn effects, FPCOST and pending effect dice.
- **ResourceManager** keeps PC resource levels within their limits and sets their colour. A maximum only applies above the minimum. InjuryManager remains responsible for injury, fatigue, healing and GM damage decisions.
- **RequestManager** provides request IDs, owner lookups and safe removal before callbacks. Managers keep their own queue rules. The host registers additional CT delete handlers alongside defense cleanup.

## Roll flow

1. RollableManager pairs each control with its builder and preview. Success rolls use the shared performAction and getRollPreviewText paths. Damage can produce multiple rolls. Dice previews use the registered modifier with bPreview and ignore expiration.
2. CoreRPG selects targets and runs all onActionPostTargeting listeners. The GURPS targeting wrapper then filters disabled actions before testing consciousness. Ordinary groups stay in Core. Resume held or split groups directly with their saved targets. Held party rolls use their captured modifier and leave the current GM stack alone.
3. Each type keeps native mod and result handlers. Ranged post-roll and defense targeting stay separate. Shared success messages feed chat or the defense queue. Damage is queued for the GM. Healing and initiative retain independent payloads. All three use notifyApply and handleApply.
4. PC and NPC combat rows display the same steps in the expanded editor and the compact icon list. Named rolls resolve the sheet value on hover and use. Positive levels specify fixed skill checks. The lightning button starts a sequence. A roll in the first position selects the outcome. The host records each possible branch at the start and verifies the selected one when the check resolves. Later checks roll once with an empty target group. The queue tracks their completion against the source so a late completion message cannot skip a pending check. PowerActionManagerCore handles individual steps and linked roll builders. PowerManagerCore keeps its existing handler table and default actions path.
5. The host checks the actor path and current settings, accepts remote requests only for owned PCs, resolves the target snapshot and calls performActionQueue. The chained onActionGetRoll delegates other entries. A unique step key separates consecutive self actions. Each eligible target completes once. Delayed effects flush before the next step.
6. The host assigns a fresh `gurpscombatantid` to each combat tracker entry at tabletop initialisation and on `onChildAdded`. CoreRPG's field change handler restores the host ID if a record copy overwrites it. The sequence captures the caster and target IDs from the shared tracker. The native delete handler invalidates the ID even if a later combatant reuses the path. Recheck the selection at dispatch, when dice land and when applying results. The post-delete handler retires missing targets so CoreRPG can advance to the next use.
7. CoreRPG keys the queue by character sheet. Before advancing it after completion or cancellation, resolve the caster again from the sheet path so a later use gets the current tracker entry. Each queued step retains its original caster ID. For `[SELF TO TARGETS]`, CoreRPG passes only the filter targets to `onActionGetRoll`. The hook checks the caster separately so CoreRPG can skip a stale self effect and continue the queue.
8. Healing and damage validate the current step in their registered result handlers. The host chains CoreRPG's effect handler at tabletop initialisation to check the bearer and any filter targets before application. The merged manualroll_entry delegates normal submissions to CoreRPG and retires only the current use on cancellation.

## Records and messages

Both Combat tabs store standalone actions in `combat.actionlist`. Opening a trait or ability editor on an unlocked sheet creates a `combataction` child on demand. NPCs use `abilities.abilitieslist` for all abilities and `traits.combataction` for their shared Traits field. The Combat tab binds a second list directly to these nodes when `showincombat` is set and at least one step is configured. The source record supplies the name.

For skills, spells, powers and other abilities, the parent record supplies the opening check. The linked Combat dice button performs a single check. The Combat Run button starts the sequence explicitly. Only the original sheet roll button marks the roll with `bGurpsSheetRoll`. The modifier handler binds the target snapshot and sequence to the actual roll, skipping previews. The result selects the branch through the existing post-resolution callback. Stored steps are follow-ups. Traits and standalone actions retain their explicit opener and Run button.

Heal, damage and effect steps store `seqtarget` as `self` or `targets`. An absent or empty step value inherits the action's `seqtarget`, which defaults to Targets. The editor writes an explicit choice only to the edited step. The host validates the targeting mode at BEGIN and includes each effective recipient in the branch snapshot. In mixed sequences the queue holds only the selected targets. CoreRPG routes Self entries to the original caster once. Explicit effect tags retain their native bearer and filter semantics. Without a selection, a mixed branch must have an eligible Self step to run.

Roll steps always check the acting character. The Combat row counts the opening ability check and configured non-manual steps when showing Run. The trait and ability dropdowns bind their existing subwindow to the full editor when unlocked and a compact icon list when locked. Lock changes preserve the open state for configured sequences. The compact view shares the Combat click, drag and tooltip handlers. Combat expansion remains independent.

Each action owns an ordered list of `gurpsactions` children with a name, type and expression. Cards, icons and execution sort by `steporder` and then by record ID. Moving a step updates the numeric positions in place and preserves record identities. A blank `condition` means Always. Effects use `duration`, `unit`, `expiration` and `initsource`. The action builder edits the draft expression locally until Add step. For saved steps it edits `expression`. The global Effect Builder continues to use `label`.

Roll steps store the category in `rolllist` and an attribute tag or actor-relative ability ID in `rollref`. When both fields are empty, a positive saved `level` defines a fixed skill check even if the expression is blank. Selecting a replacement clears the fixed level. A missing linked entry stops the branch. The picker in `combat_action_roll.lua` displays the base score with the signed `rollmod` adjustment. Only the modifier is added to the roll's `nMod`. The opening and follow-up snapshots include the selection, effective fixed level and modifier.

Older Roll steps can store just a name in `expression`. When both selection fields are empty and there is no positive fixed level, `AbilityActionManager.getRollSelection` checks attribute aliases first, then looks for one exact name on the acting character after trimming and lowercasing. PCs search Skills, Spells, Powers and Other together. NPCs search Abilities. The editor watches the ability lists for changes and leaves the record untouched until the user chooses an entry. The sequence snapshots include the resolved list and row ID, so changing the match while a check is pending cancels that use.

No migration is required. PCs keep abilities under charsheet.*.abilities in skilllist, spelllist, powerlist or otherlist. Existing ability records are left untouched. Character pools use traits.resourcelist. GM party notes and counters stay in gurpsgm, outside both PC and party records. CT injuryrolls retain their privatechat flag. The separate gurps_pendingdefenses tree is host-managed.

| Message or channel | Resolution |
|---|---|
| gurpssequencebegin / gurpssequence | Before rolling, the client sends the caster ID and the selected target paths and IDs in matching order. The host rejects a replaced caster and skips replaced targets. It matches the result, including a tower result, to the recorded use, actor, ability and owner. Unmatched results cannot start a sequence. |
| injuryrollthrow / injuryrollresult / injuryrolluser | Per-user choices select manual or automatic handling. A player echoes request ID, CT path, roll kind and user. The host compares the outstanding request and active identity. Disconnects rethrow on the GM. A timeout can move a still-needed roll to a manual row. Its outstanding result remains valid only while that row exists. |
| injuryrollfocus / injuryrollremove and manual results | Focus routes to the owner. Host verifies CT ancestry, visibility flag, kind, actor and claimed owner for player changes. GM choices stay manual. |
| injuryrollaction / injuryrollrelease | The host checks ownership, tracker path and `gurpscombatantid` for remote actions. A release consumes its waiting action once. A failed check cancels the held defense or the current linked sequence. On deletion the host waits for the post-delete callback before releasing the hold so queued steps see the updated tracker. |
| gurps_drop_attack_result | Player results arrive via owned PC records. The host validates them and stores chat keys. Public drops reference an existing result. Deleting the combatant clears defense state. |
| applydmg / applyheal / applyinit | Linked healing and damage carry sGurpsRecipient so late messages cannot affect a replacement combatant. Manual actions and initiative keep their original payloads. Damage awaits GM review. |

CoreRPG manager_oob.lua calls the handler with msg only. User fields are claims. Request IDs correlate replies and do not establish identity or prove client dice totals. Use matching host and client versions. Extensions constructing injury replies or removals must include sUser, sActor and sKind. Older messages missing these fields are ignored. Private rolls rely on host-side routing and the existing visibility checks.

## Implementation notes

These rules are easy to break and are not obvious from the code.

**Actions**

- Held and partly blocked rolls already have their final target groups. Resume them directly. Re-entering `actionRoll` would run the targeting callbacks a second time.
- Roll handlers are registered at onInit, so extensions that wrap them earlier still take part.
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
- A client cannot evaluate the GM's reveal option. Recheck on the host at each asynchronous step and never clear earlier secrecy.
- CoreRPG closes the manual roll entry both on cancel and after a submission. A launched throw keeps the step until its dice land.

**Damage review**

- Keep the hit selection local to the combatant. Filter the list but never move database entries, because pending effect dice refer to their paths.
- Apply uses only the calculation made by that click, never an earlier preview. A preview can use the editor's choices. Apply reads the saved choices and records the components it used for expiration.
- A manual injury override is the difference between the entered and calculated values. When a recalculation matches the entered value, `injuryoverride` keeps the override.

**Party sheet**

- CoreRPG shares `partysheet` with players. GM notes and counters stay outside that tree, keyed by character so membership changes keep them.
- The party sheet is a singleton. GM controls and pending results live only in the open window, because `partyinformation` is public.
- Only CoreRPG's name and link are shared. Never create fields on another player's sheet or copy their stats into `partyinformation`.

**Effects and requests**

- CoreRPG condition group keys are case-sensitive, and Core searches only group members. Literal legacy effect names are matched as well.
- Request IDs only correlate events. Injury IDs stay numeric so the timeout queue can sort oldest first. Snapshot the keys before callbacks, which can replace or finish a request synchronously.
