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
| CharacterListManager2, GameSystem, library and options | Standard drops, init, vision, death marker types, record filters and option buttons | Duplicate markers tested. Verify desktop filters live. |
| Effects, presets, builder, language | Unit multiplier and expiration display, condition groups, conditional checks, onEffectCheckCompFilter, onActorGetBonus, effectdice result, onEffectPreAdd/PostAdd and onEffectTextEncode/Decode. LanguageManager.CHAR_LANGUAGE_LIST selects traits.languagelist. | Chain prior filter and lifecycle callbacks. Test cancellation, text, aliases, queries and visibility. Check preset and language UI live. |
| Actions, actor, combat | onActionPostTargeting follows type targeting and precedes group iteration. Leave actionRoll native. Use health colors, status, summary and field maps, CT effect deletion, sort/reset, start/end turn chaining, reach and post-add callbacks. | Test split, disabled and held actions once, death markers and skipped turns. Check vehicle reach live. |
| Defense queue, version, sharing, encumbrance, dice, tokens | Chat attack drop, host OOB and CT deletion, import events, record and window share callbacks, field updates, dice keys and default token health/effects | Check cleanup in queue tests. Verify imports, item changes, sharing and tokens live. |
| Character and combat records | Item add/remove, carried state and DB attribute, point and resource observers | Drop, pool and equipment tests. Check sheet recalculation live. |
| Action managers, ability actions and party | Native mod/result, ranged post-roll and defense targeting. Host application OOB for damage, healing and initiative. PowerActionManagerCore action types and host party tab. | Test handler bindings, old metadata, checks and party stack. Verify chat and drags live. |
| Injury, pending, consciousness | onInjuryPostApply, OOB choices, throws, results, focus, removal, action and release. Login and identity events, onEffectAdd, CT pre-delete effect, token move and keyed onActionPostResolve. | Chain the previous keyed handler. Check stale results and holds. Verify movement live. |
| Sequences and resistance | Chain onActionGetRoll, keyed post-resolve and onEffectDelayedUpdateComplete. OOB use, request and result, resistance mod/result, cancel command and user events. | Test queue order, cancellation, privacy and fallback. Verify recipients live. |

## Manager boundaries

The script order in base.xml preserves all existing relative positions. New helpers have no registration side effects. Keep GameSystem and DataCommon ahead of consumers, the action dispatch manager ahead of action types, and consciousness ahead of sequence post-resolution handlers.

- **EffectManagerGURPS4e** owns the public constants, condition registry, CoreRPG registrations, add/remove decisions and message privacy. Its delegates keep signatures and return values intact. Internal cross-module calls go through the public manager so existing extension wrappers still run.
- **EffectAmountGURPS4e** parses component amounts using the previous Core parser, evaluates scores and handles rounding. **EffectQueryGURPS4e** combines filtered components, checks conditions and immunity, and computes effective move and defense. **EffectDurationGURPS4e** handles units, counters and text encoding. **EffectOngoingGURPS4e** processes turn effects, FPCOST and pending effect dice.
- **ResourceManagerGURPS4e** reads current PC balances. A maximum only applies above the minimum. Missing and ambiguous names fail closed. Blank and FP mean fatigue for sequence costs. The host spends once after resistance. InjuryManagerGURPS4e remains responsible for injury, fatigue, healing and GM damage decisions.
- **RequestManagerGURPS4e** provides request IDs, owner lookups and safe removal before callbacks. Managers keep their own queue rules. The host registers additional CT delete handlers alongside defense cleanup.

## Roll flow

1. RollableManager pairs each control with its builder and preview. Success rolls use the shared performAction and getRollPreviewText paths. Damage can produce multiple rolls. Dice previews use the registered modifier with bPreview and ignore expiration.
2. CoreRPG selects targets and runs all onActionPostTargeting listeners. The GURPS targeting wrapper then filters disabled actions before testing consciousness. Ordinary groups stay in Core. Resume held or split groups directly with their saved targets. Held party rolls use their captured modifier and leave the current GM stack alone.
3. Each type keeps native mod and result handlers. Ranged post-roll and defense targeting stay separate. Shared success messages feed chat or the defense queue. Damage is queued for the GM. Healing and initiative retain independent payloads. notifyApply and handleApply are aliases on those three managers. Existing entry points remain registered.
4. Preparation edits actions. Standard is unchanged. Only Run puts use metadata on a check. PowerActionManagerCore handles individual actions and linked roll builders. Unlike 5E's global power setup, the ruleset leaves PowerManagerCore's single handler table and default actions path alone. Replacing them would affect unrelated records and extensions.
5. The host checks the PC path and current settings, resolves the target snapshot, waits for any resistance, checks settings and funds again, then calls performActionQueue. The chained onActionGetRoll delegates other entries. A unique step key separates consecutive self actions. Each eligible target completes once. Delayed effects flush before the next step.
6. The host assigns a fresh `gurpscombatantid` to each combat tracker entry at tabletop initialisation and on `onChildAdded`. CoreRPG's field change handler restores the host ID if a record copy overwrites it. Run captures the caster and target IDs from the shared tracker. The native delete handler invalidates the ID even if a later combatant reuses the path. Recheck the selection before resistance and payment, at dispatch, when dice land and when applying results. The post-delete handler retires missing targets so CoreRPG can advance to the next paid use.
7. CoreRPG keys the queue by character sheet. Before advancing it after completion or cancellation, resolve the caster again from the sheet path so a later use gets the current tracker entry. Each paid step retains its original caster ID. For `[SELF TO TARGETS]`, CoreRPG passes only the filter targets to `onActionGetRoll`. The hook checks the caster separately so CoreRPG can skip a stale self effect and continue the queue.
8. Healing and damage validate the current step in their registered result handlers. The host chains CoreRPG's effect handler at tabletop initialisation to check the bearer and any filter targets before application. The merged manualroll_entry delegates normal submissions to CoreRPG and retires only the current use on cancellation.

## Records and messages

No migration is required. PCs keep abilities under charsheet.*.abilities in skilllist, spelllist, powerlist or otherlist. Preparation uses actionready, gurpsactions and seq fields. Absent fields leave actions manual. Character pools use traits.resourcelist. GM party notes and counters stay in gurpsgm, outside both PC and party records. CT injuryrolls retain their privatechat flag. The separate gurps_pendingdefenses tree is host-managed.

| Message or channel | Resolution |
|---|---|
| gurpssequencebegin / gurpssequence | Before rolling, the client sends the caster ID and the selected target paths and IDs in matching order. The host rejects a replaced caster and skips replaced targets. It matches the result, including a tower result, to the recorded use, actor, ability and owner. Unmatched results cannot spend resources. |
| gurpsresist / gurpsresistresult | Public requests may go to the active owner. The host matches ID, actor and expected owner. Private rolls and disconnected identities use the GM. /cancelresists discards outstanding groups. |
| injuryrollthrow / injuryrollresult / injuryrolluser | Per-user choices select manual or automatic handling. A player echoes request ID, CT path, roll kind and user. The host compares the outstanding request and active identity. Disconnects rethrow on the GM. A timeout can move a still-needed roll to a manual row. Its outstanding result remains valid only while that row exists. |
| injuryrollfocus / injuryrollremove and manual results | Focus routes to the owner. Host verifies CT ancestry, visibility flag, kind, actor and claimed owner for player changes. GM choices stay manual. |
| injuryrollaction / injuryrollrelease | The host checks CoreRPG actor ownership for remote actions. A release consumes its waiting action once. A failed check cancels the held defense. |
| gurps_drop_attack_result | Player results arrive via owned PC records. The host validates them and stores chat keys. Public drops reference an existing result. Deleting the combatant clears defense state. |
| applydmg / applyheal / applyinit | Linked healing and damage carry sGurpsRecipient so late messages cannot affect a replacement combatant. Manual actions and initiative keep their original payloads. Damage awaits GM review. |

CoreRPG manager_oob.lua calls the handler with msg only. User fields are claims. Request IDs correlate replies and do not establish identity or prove client dice totals. Use matching host and client versions. Extensions constructing injury replies or removals must include sUser, sActor and sKind. Older messages missing these fields are ignored. Private rolls rely on host-side routing and the existing visibility checks.
