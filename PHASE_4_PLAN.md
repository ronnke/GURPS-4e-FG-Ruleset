# Phase 4 — Architectural consolidation

**Status** — Test build, live validation pending. Built on `codex/phase-4-architecture` from `18bef5a`.

**Goal** — Make the Fantasy Grounds GURPS 4e ruleset easier to maintain and update. Use native CoreRPG hooks and handlers wherever they support GURPS behaviour. Use the installed 5E ruleset as a reference for organising managers and action lifecycles.

## Start here

The reviewed baseline is `codex/phase-3-ability-automation` at `18bef5a`. Phase 1 introduced shared roll handling, Phase 2 added character and party tools, and Phase 3 added opt-in sequences. Commit `18bef5a` includes the cross-phase review fixes. **Branch from this baseline, not from `Ronnke`.**

1. Check the working tree and confirm the base commit. Preserve any local work, including this plan.
2. Create `codex/phase-4-architecture` in the same checkout. If the branch already exists, inspect its progress and resume it.
3. Read [base.xml](base.xml), [release notes](RELEASE_NOTES.md), the [effects and sequence guide](EFFECTS_GUIDE.md) and the [test instructions](tests/README.md).
4. Inspect the installed `../CoreRPG.pak` and `../5E.pak` as read-only ZIP archives. Check the actual hook signatures and execution order before changing integrations.

```powershell
git status --short --branch
git log -1 --oneline codex/phase-3-ability-automation
git switch -c codex/phase-4-architecture 18bef5a
python tests/run.py
```

The test runner needs Python 3 and Lupa with Lua 5.1 support. The last reviewed build passed **27 automated test groups**. Reproduce that baseline before refactoring. Live Fantasy Grounds host and player validation is still outstanding.

## Working agreements

- Preserve existing functionality, campaign records, hotkeys, extension-facing manager names and public function signatures. Avoid unnecessary database migrations and UI changes.
- Keep Standard as the default Combat view. Existing actions stay manual unless explicitly linked. Individual checks, drags, hotkeys and party rolls must remain independent of Run.
- Keep GM-only data outside shared character and party records. Preserve secret roll, dice-tower and hidden combatant behaviour.
- Add regression coverage before changing each subsystem. Run the full suite and `git diff --check` after each stage. Make a separate commit per stage and record the outcome here. Include this file in the first commit if it is still untracked.
- Use the stage numbers below for both implementation and commit order.

## 4.1 — Baseline tests and CoreRPG integration audit

- [x] Inventory direct assignments to CoreRPG functions and registrations in [base.xml](base.xml) load order. For each, record the GURPS requirement, available native hook, compatibility risk, decision and regression coverage.
- [x] Replace an override only where the native mechanism preserves timing, cancellation, return values and existing extension callbacks. Document why each remaining override is needed.
- [x] Keep `ActionsManager.actionRoll` native. [GURPS roll handling](scripts/manager_actions_GURPS4e.lua) already uses `onActionPostTargeting`. Verify one targeting callback per action, including split, disabled and held rolls.

| Starting point | Functions to inspect |
|---|---|
| [Consciousness](scripts/manager_consciousness_GURPS4e.lua) | `ActionsManager.roll` for dice-tower rolls that bypass normal targeting |
| [Combat](scripts/manager_combat_GURPS4e.lua) | `CombatManager.isActorToSkipTurn` |
| [Actor health](scripts/manager_actor_GURPS4e.lua) | `ActorHealthManager.isDyingOrDead` |
| [Effects](scripts/manager_effect_GURPS4e.lua) | `EffectManager.parseEffectCompSimple`, `rebuildParsedEffectCompSimple`, `getEffectStringConditions`, `message` |
| [Effect duration and queries](scripts/manager_effect_GURPS4e.lua) | `EffectVarManager.onEffectAddSetupDuration`, `EffectQueryManager.getConditionalCheckFromDescriptor`, `EffectQueryManager.checkConditionParse`, `ActorEffectManager.evalEffectTagsBonus` |

**Outcome** — Reproduced 27 baseline groups. [Integration audit](ARCHITECTURE.md) records twelve required function assignments, including the ten-slot modifier stack. No equivalent native replacements were found. All 28 test groups and whitespace checks passed.

## 4.2 — Resource management

- [x] Extract resource lookup, availability, spending and restoration from [ability sequences](scripts/manager_ability_sequence_GURPS4e.lua) and [character resources](scripts/manager_char.lua). Proposed API — `ResourceManagerGURPS4e.getResource`, `getAvailable`, `canSpend`, `spend` and `restore`.
- [x] Keep HP and FP changes in the [injury manager](scripts/manager_injury_GURPS4e.lua). Preserve the separate rules for sequence costs, healing and `FPCOST` on effect addition. Never expose the private `gurpsgm` tree to player automation.
- [x] Test minimums, optional maximums, duplicate names, changed balances and settings, success and failure costs, and one charge per use across targets. Fully resisted uses incur no success cost.

**Outcome** — Centralised named PC pools and FP payments. Host writes re-read balances. Healing and effect FPCOST still use injury rules. All 29 test groups and whitespace checks passed.

## 4.3 — Effect manager refactoring

- [x] Keep `EffectManagerGURPS4e` as the public interface and registration point. Map dependencies before extracting parsing, queries, arithmetic and rounding, conditions, duration, ongoing effects and messaging. Group related functions where that keeps the code simpler.
- [x] Cover the tags and expressions in [EFFECTS_GUIDE.md](EFFECTS_GUIDE.md). Include parse and rebuild round trips, aliases and literal names, posture, immunity, source and target filters, expiration, stacking, previews and GM visibility. Previews must never spend limited-use effects.

**Outcome** — Separated duration, amount parsing and arithmetic, queries and ongoing effects. Kept condition registration and scoped message privacy together. Compared every public effect signature and constant with the baseline. All 32 test groups and whitespace checks passed.

## 4.4 — Action lifecycle

- [x] Standardise applicable `getRoll`, `performRoll`, `modRoll`, `onRoll`, `getPreviewText`, `notifyApply` and `handleApply` functions. Share roll metadata, validation, modifiers and chat handling where the semantics match.
- [x] Preserve the specialised timing of active defence, GM damage decisions, injury and consciousness. Test every registered action type, old hotkeys, multiple targets, disabled actions and held party checks. A resumed check must keep its original modifier and leave the GM's next modifier intact.

**Outcome** — Shared native handler registration, success messages, attack modifiers, dice previews and host application helpers. Kept the original callback names and specialised timing. All 35 test groups and whitespace checks passed.

## 4.5 — Power and ability integration

- [x] Compare 5E's `scripts/manager_power.lua` and `scripts/manager_power_5E.lua` with [ability actions](scripts/manager_ability_actions_GURPS4e.lua), [sequences](scripts/manager_ability_sequence_GURPS4e.lua) and the [character controls](campaign/record_char_actions.xml).
- [x] Evaluate `PowerManagerCore.registerPowerHandlers` for shared ability behaviour. Retain the existing `PowerActionManagerCore.registerActionType`, `onActionGetRoll` and `ActionsPerformManager.performActionQueue` integrations. Avoid duplicate registration or dispatch.
- [x] Exercise skills, spells, powers and other abilities. Check manual and automatic branches, consecutive self-targeted actions of the same type, target snapshots, resistance, disabled steps, delayed effects and stale queue metadata.

**Outcome** — 5E uses a global power handler table and a queue converter. Core replaces the entire table, so GURPS keeps per-type action handlers, preserves unrelated type metadata and chains the queue converter. All four ability lists were exercised. All 37 test groups and whitespace checks passed.

## 4.6 — Multiplayer requests

- [x] Compare [resistance](scripts/manager_resistance_GURPS4e.lua), [injury rolls](scripts/manager_injuryroll_queue_GURPS4e.lua), [pending injury](scripts/manager_injuryroll_pending_GURPS4e.lua), [defence](scripts/manager_defensequeue_GURPS4e.lua) and consciousness. Share request IDs, ownership checks, cancellation and cleanup where compatible. Preserve separate queues for different resolution rules.
- [x] Verify what sender identity CoreRPG supplies. A user name in a message alone does not authenticate the sender. Keep spending and application decisions on the host. Test incorrect, duplicate and late replies, disconnects, identity changes, GM fallback, cancellation and private results.

**Outcome** — Shared request IDs, owner checks, retirement and native CT deletion callbacks. Kept distinct resolution queues. Core passes only the OOB message, so identity remains unauthenticated. Updated injury clients must supply user, actor and kind. All 43 test groups and whitespace checks passed.

## 4.7 — Naming and structure

- [x] Organise manager registrations by responsibility while preserving dependency and initialisation order. Keep existing global names and compatibility entry points. Avoid renaming files solely for appearance.
- [x] Document manager responsibilities, action flow, database ownership, multiplayer messages and remaining CoreRPG customisations. Check XML references, saved campaigns and extension callbacks.

**Outcome** — Verified all 48 original manager paths and relative positions, 691 public Lua declarations and the record structure of nine existing GURPS databases read into memory. No campaign writes or migrations. The static validator checks XML, templates, scripts and literal strings. All 44 test groups and whitespace checks passed.

## 4.8 — Review, validation and packaging

- [x] Review the full change set against `18bef5a`. Run the expanded suite and `git diff --check 18bef5a HEAD`. Resolve regressions and document outstanding risks.
- [x] Build a separate `GURPS.pak` from the reviewed commit. Include runtime assets and licences, put `base.xml` at the archive root, and exclude Git metadata, tests and planning files. Check archive integrity, included scripts, XML references, controls and strings. Preserve existing builds and the installed ruleset.
- [ ] Run the [in-app checklist](tests/README.md) with a GM and a connected player using a copy of an existing campaign. Record results separately from automated checks. If live testing is unavailable, identify the unverified cases and label the package a test build.
- [x] Report the branch, stage commits, retained overrides and reasons, test results, live validation status, package location and any compatibility limitations.

**Initial review** — Reviewed against `18bef5a` and corrected the ownership check for controlled non-PC actors using CoreRPG. All 45 original test groups and whitespace checks passed.

**Follow-up validation** — The suite now covers manual cancellation, delayed player requests, combatant replacement and overlapping paid sequences. The [build script](tests/build.py) verifies the runtime files and licences against the commit, then runs the suite directly from `build/phase-4-test-<commit>/GURPS.pak`. The [live checklist](tests/README.md#in-app-checks-before-release) remains outstanding.
