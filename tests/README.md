# Ruleset regression checks

Run from the repository root with Python 3 and [Lupa](https://pypi.org/project/lupa/) in a development environment. Fantasy Grounds itself does not need Python or Lupa.

```powershell
python -m pip install lupa
python tests/run.py
```

The runner looks for `../CoreRPG.pak` by default. To use another installed copy, pass its full path as the first argument. Use a trusted package because the runner executes Lua from it.

The runner parses the XML, checks included scripts and XML files, compiles Lua including inline scripts with Lua 5.1, and runs the scenarios in `regression.lua`. These use CoreRPG's own callback dispatch, effect queries, modifier stack and turn traversal. The tests substitute in-memory records, UI callbacks, dice throws and network responses.

## In-app checks before release

- With a GM and a player, compare a saved ability hotkey, a new drag and a sheet double-click. Check that the same modifiers apply and that previews leave limited-use effects intact.
- Attempt a disabled action with a pending consciousness check and a modifier on the stack. The check should remain pending and the modifier should remain available. Repeat with an enabled action in Before Action and After Action modes, including a dice-tower drop.
- Drop an item with several modes onto the PC combat tab, then onto an editable NPC. Check inventory links, item identification and the read-only NPC behaviour.
- Advance past a stunned combatant, including across a round boundary. Check for one recovery request. Delete an eligible mapped NPC with markers enabled and verify a single marker.
- Test literal Stunned, Physical Stun and Mental Stun against the same conditional and immunity. Check posture replacement independently.
