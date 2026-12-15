# Ruleset regression checks

Run from the repository root with Python 3 and [Lupa](https://pypi.org/project/lupa/) in a development environment. Fantasy Grounds itself does not need Python or Lupa.

```powershell
python -m pip install lupa
python tests/run.py
```

The runner looks for `../CoreRPG.pak` by default. To use another installed copy, pass its full path as the first argument. Use a trusted package because the runner executes Lua from it.

The runner follows XML includes from base.xml, checks case-sensitive file references, control templates, window classes and literal strings, and compiles runtime Lua including inline scripts with Lua 5.1. It runs regression, character and party, ability sequence, effect, action and multiplayer request suites in separate runtimes. These use CoreRPG's callback dispatch, party roster, power actions, action queue, effect queries, modifier stack and turn traversal. The tests substitute in-memory records, UI callbacks, dice throws and network responses.

## Phase 4 test build

Run `python tests/build.py` after committing the reviewed changes. The script archives the runtime files and licences from HEAD into `build/phase-4-test-<commit>/GURPS.pak`. It checks the archive against the commit and runs the suite using the packaged runtime. To retest a package, use `python tests/run.py --package <path>`. The installed ruleset is left in place.

The automated queue tests cover 30 combinations of caster identity, roll completion and self targeting. They check the recipient, effect filter, resource balance and queue state after each use.

## In-app checks before release

**Live validation pending.** Run these checks with a GM and a connected player using the same build and a copy of an existing campaign.

### Multiplayer and visibility

- Test a manual injury roll and its removal. Disconnect the owner and switch identities during automatic injury and resistance rolls. Delete a combatant during a held action. Verify that private chat and dice-tower results reach only the intended recipients.
- With an extension observing `onActionPostTargeting`, check for a single targeting callback on a split roll. During a party check, leave one actor waiting on consciousness, enter another GM modifier and release the held actor. It should use the original group bonus and leave the new modifier untouched.
- Set the GM reveal option to off. Test a healing roll and a sequence with a player-owned target. Check that the receiving player sees neither the private result nor an automatic resistance roll. Change the cost while the initial dice are in flight and check that no points are charged.

### Ability sequences

- Open an existing PC in Standard and confirm all prior actions remain manual. Configure a sequence at minimum sheet width, reopen the sheet, then check the linked actions, costs and Run button in Combat. Confirm that the individual check, drag, hotkey and party roll still run independently.
- Run the healing example in the [sequence guide](../EFFECTS_GUIDE.md#ability-sequences) on self and multiple targets. Check both branches, a disabled roll, a pending consciousness check, an insufficient pool, and a timed effect followed by a check of its modifier. Confirm the GM's modifier stack survives a player's sequence.
- With a second client, test public, secret and dice-tower checks, mixed resistance results, changing targets mid-roll, disconnecting a targeted player and cancelling a pending request. Verify the chat recipients and exactly one resource deduction. Check that a late reply has no effect.
- Load a campaign with existing tracker entries, then add a new NPC and a duplicate. From the player client, run a sequence on each. Remove and re-add the caster or target as the player clicks Run. Verify a stale use cannot charge for a replaced caster or sole target. Once the tracker syncs, select the new entry and confirm a fresh cast succeeds.

### Paid queues and combatant removal

- Queue two successful paid uses on the same NPC while the first linked healing dice are in flight. Delete the NPC, let the dice land, then run a third use on another target. Confirm the third use finishes without `/cq` and each use costs exactly once. Repeat with a surviving second target on the queued use and check it receives its actions once.
- Enable manual dice entry. Cancel a linked roll with another paid use queued. Verify the next use runs once and completed actions and charges remain intact. Check OK, Roll and GM faux rolls, player resistance cancellation and GM fallback.
- Remove a target during a player check, a tower check and after one of two resistance rolls has failed. Re-add it before the remaining dice land. Only surviving original targets should receive actions. If none survive before payment, verify zero cost. Remove a PC while linked healing dice are in flight and confirm the character sheet stays unchanged.
- Run a paid heal followed by a `[SELF TO TARGETS]` effect, a `[SELF]` effect and an ordinary effect. Remove and re-add the caster while the healing dice are in flight. Confirm the caster receives neither self effect, the original target receives the heal and ordinary effect, and the cost is charged once.
- Leave a paid heal pending in manual dice entry. Remove and re-add the caster at a new tracker path and queue another paid use with a self effect. Finish the old roll with OK, then repeat with Cancel and with deletion of the original target. Only the new self effect should apply, exactly once, with one charge per use.

### Character and party sheets

- Cycle a populated PC sheet through Standard, Preparation and Combat. Prepare an ability from each list, add actions, then change equipped items. Reopen the sheet and check that Standard shows every entry and that the selections persist. Check the locked sheet and an NPC sheet.
- Click and drag each action. Compare a skill with its original sheet roll. Apply a timed effect, check its expiry, then delete the action in Preparation. Check HP and FP healing with zero, one and multiple targets, including a full pool and a dead actor. Try `HEAL: 1 hp` and `@HEAL: /2 fp` in the Effect Builder.
- As GM, roll Per and a named skill for several characters with different modifiers. Include a missing skill, duplicate names and a disabled check. Compare with individual rolls. Confirm that a connected player cannot see the secret results, the GM tab or the `gurpsgm` tree. Check that notes and counters survive a campaign reload and removing and re-adding a party member.

### Rolls, combat and effects

- With a GM and a player, compare a saved ability hotkey, a new drag and a sheet double-click. Check that the same modifiers apply and that previews leave limited-use effects intact.
- Attempt a disabled action with a pending consciousness check and a modifier on the stack. The check should remain pending and the modifier should remain available. Repeat with an enabled action in Before Action and After Action modes, including a dice-tower drop.
- Drop an item with several modes onto the PC combat tab, then onto an editable NPC. Check inventory links, item identification and the read-only NPC behaviour.
- Advance past a stunned combatant, including across a round boundary. Check for one recovery request. Delete an eligible mapped NPC with markers enabled and verify a single marker.
- Test literal Stunned, Physical Stun and Mental Stun against the same conditional and immunity. Check posture replacement independently.
