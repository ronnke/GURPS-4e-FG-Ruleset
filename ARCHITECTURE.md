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
