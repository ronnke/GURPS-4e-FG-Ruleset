# Ruleset regression checks

Run from the repository root with Python 3 and [Lupa](https://pypi.org/project/lupa/) in a development environment. Fantasy Grounds itself does not need Python or Lupa.

```powershell
python -m pip install lupa
python tests/run.py
```

The runner looks for `../CoreRPG.pak` by default. To use another installed copy, pass its full path as the first argument. Use a trusted package because the runner executes Lua from it.

The runner parses the XML, checks included scripts and XML files, compiles Lua including inline scripts with Lua 5.1, and runs `regression.lua` and `character_party.lua` in separate runtimes. These use CoreRPG's callback dispatch, party roster, power actions, effect queries, modifier stack and turn traversal. The tests substitute in-memory records, UI callbacks, dice throws and network responses.

## In-app checks before release

- Cycle a populated PC sheet through Standard, Preparation and Combat. Prepare an ability from each list, add actions, then change equipped items. Reopen the sheet and check that Standard shows every entry and that the selections persist. Check the locked sheet and an NPC sheet.
- Click and drag each action. Compare a skill with its original sheet roll. Apply a timed effect, check its expiry, then delete the action in Preparation. Check HP and FP healing with zero, one and multiple targets, including a full pool and a dead actor. Try `HEAL: 1 hp` and `@HEAL: /2 fp` in the Effect Builder.
- As GM, roll Per and a named skill for several characters with different modifiers. Include a missing skill, duplicate names and a disabled check. Compare with individual rolls. Confirm that a connected player cannot see the secret results, the GM tab or the `gurpsgm` tree. Check that notes and counters survive a campaign reload and removing and re-adding a party member.

- With a GM and a player, compare a saved ability hotkey, a new drag and a sheet double-click. Check that the same modifiers apply and that previews leave limited-use effects intact.
- Attempt a disabled action with a pending consciousness check and a modifier on the stack. The check should remain pending and the modifier should remain available. Repeat with an enabled action in Before Action and After Action modes, including a dice-tower drop.
- Drop an item with several modes onto the PC combat tab, then onto an editable NPC. Check inventory links, item identification and the read-only NPC behaviour.
- Advance past a stunned combatant, including across a round boundary. Check for one recovery request. Delete an eligible mapped NPC with markers enabled and verify a single marker.
- Test literal Stunned, Physical Stun and Mental Stun against the same conditional and immunity. Check posture replacement independently.
