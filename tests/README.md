# Ruleset regression checks

Run from the repository root with Python 3 and [Lupa](https://pypi.org/project/lupa/) in a development environment. Fantasy Grounds itself does not need Python or Lupa.

```powershell
python -m pip install lupa
python tests/run.py
```

The runner looks for `../CoreRPG.pak` by default. To use another installed copy, pass its full path as the first argument. Use a trusted package because the runner executes Lua from it.

The runner follows XML includes from base.xml, checks case-sensitive file references, control templates, window classes and literal strings, and compiles runtime Lua including inline scripts with Lua 5.1. It runs regression, character and party, equipment, ability sequence, effect, action and multiplayer request suites in separate runtimes. These use CoreRPG's callback dispatch, selection dialog, party roster, power actions, action queue, effect queries, modifier stack and turn traversal. The tests substitute in-memory records, UI callbacks, dice throws and network responses.

## Phase 4 test build

Run `python tests/build.py` after committing the reviewed changes. The script archives the runtime files and licences from HEAD into `build/phase-4-test-<commit>/GURPS.pak`. It checks the archive against the commit and runs the suite using the packaged runtime. To retest a package, use `python tests/run.py --package <path>`. The installed ruleset is left in place.

The automated queue tests cover 30 combinations of caster identity, roll completion and self targeting. They check the recipient, effect filter, resource balance and queue state after each use.

## In-app checks before release

**Live validation pending.** Run these checks with a GM and a connected player using the same build and a copy of an existing campaign.

### Multiplayer and visibility

- Test a manual injury roll and its removal. Disconnect the owner and switch identities during automatic injury rolls. Delete a combatant during a held action. Verify that private chat and dice-tower results reach only the intended recipients.
- With an extension observing `onActionPostTargeting`, check for a single targeting callback on a split roll. During a party check, leave one actor waiting on consciousness, enter another GM modifier and release the held actor. It should use the original group bonus and leave the new modifier untouched.
- Set the GM reveal option to off. Test a healing roll and a sequence with a player-owned target. Check that the receiving player sees neither the private result nor an automatic resistance roll. Confirm FP and resource balances stay unchanged.

### Combat actions and ability sequences

- Check all five PC trait lists, Skills, Spells, Powers and Other at minimum width. Lock the sheet with one configured dropdown open and another closed. Verify both arrows remain available, only the open dropdown shows compact icons, and long sequences wrap. Hover, click and drag steps. Unlock with a dropdown open and check that the full editor returns in place. Reopen a locked sheet and check that the arrows open and close the icons. Verify spell Details still shows spell fields and Combat expansion remains independent.
- On an NPC, repeat on the shared Traits field and individual Abilities rows. Verify the original text is preserved. Link both to Combat, check each rolls once, then remove one link and check the other remains usable.
- Confirm Roll steps have no recipient control. Run an old Roll step saved as Targets and check the acting character rolls once, both original targets receive subsequent steps and no resistance requests are sent.
- Try each **Roll type** in Add step and the saved cog. Verify the second dropdown shows matching sheet entries, the target is read-only and a skill of 14 with a modifier of −2 shows 12. Rename the selected skill, change its score and check the target, tooltip and chat. Verify the modifier applies once on a click, drag and sequence. Try duplicate names, an empty list, a deleted entry and an NPC's combined Ability list. Cancel a draft and check the action stays unchanged.
- Import steps from a spell with old costs and resistance. Confirm neither setting appears or applies. Test both outcomes with zero FP. Add an explicit `FPCOST: 1` effect separately and check it still charges the bearer.
- Leave a target selected and turn targeting off. Roll an ability with only Targets steps from each tab and check that only the opening roll runs. Try a direct drop and Self. Clear one saved expression and confirm the other configured steps still run.
- Set Damage to Targets and Heal to Self on the same ability. Select two characters and run the sequence from the original ability tab and the Combat lightning button. Confirm two damage rolls and one heal. Clear the selection and check that only the heal runs. Swap the recipients in the cogs, verify both views, reopen the sheet and check locked controls. Confirm existing Self actions keep their setting when opened and switching one step leaves the others intact.
- Delete an acting NPC while its second ability roll is in flight. Check that a new NPC reusing the same tracker entry can complete a fresh sequence.

- Open a PC with previously prepared abilities. Confirm those older settings do not automatically add Combat rows. Check the actions arrow on advantages, perks, disadvantages, quirks, features, skills, powers and other abilities. Verify that spells have one **Details** arrow opening both the spell fields and action editor. Check that modifiers and normal rolls still work independently.
- Add a single manual heal to a trait and a two-step sequence to a spell with the same name. Check **Show in Combat Actions** on both. Reopen the sheet, rename one, edit steps in Combat and verify both views. Uncheck one and confirm it keeps its steps. Delete the last step on the other and verify it disappears from Combat. Check execution on a locked sheet and repeat with a connected owner.
- Check the bottom edge of expanded trait rows and the spacing of collapsed abilities. Skills, spells, powers and other abilities should show the roll button followed by the arrow and modifier. Add a single **Success** heal. Check that the original sheet roll and the Combat lightning button each make one check and heal only on success. Click and drag the Combat dice icon on a PC and an NPC. Verify a single ability check with no heal or missing-target warning, even on success. Change the follow-up to Manual and confirm the lightning button disappears. Change the level and repeat with a drag, a tower roll and no target.
- On traits and standalone Combat rows, check that the details arrow stays available while unlocked with zero or one step. Add a second step and verify that the lightning button appears immediately before the step icons. Change the second step to **Manual** and confirm the icons move next to the arrow with no gap.
- On both sheets compare the **Effect** step with the global Effects row. Use the pencil, cancel the draft and check that the action is unchanged. Save a fresh step with **SEC**, **2**, **-STA**, **TRGT** and reopen its cog. Verify the same countdown on the recipient for a click, drag and sequence. Cycle to permanent and check that the duration, unit and turn source disappear.
- Run the healing example in the [combat action guide](../EFFECTS_GUIDE.md#combat-actions) on self and multiple targets. Check both branches, a disabled roll, a pending consciousness check and a timed effect followed by a check of its modifier. Confirm the GM's modifier stack survives a player's sequence.
- Create two rolls followed by a heal. Hold the second roll in manual dice entry and complete an unrelated roll for the actor. Check that healing waits for the second roll and that cancelling it skips the heal. Repeat with a third roll and no heal, with no targets selected.
- Edit the success step during the opening roll and confirm that a success stops the sequence with a warning. Repeat with an edit to the failure step and confirm that a success proceeds. Check a roll-only sequence on a module NPC outside the tracker.
- With a second client, test public, secret and dice-tower checks, changing targets mid-roll, disconnecting a targeted player and cancelling a pending request. Verify the chat recipients and unchanged resource balances. Check that a late reply has no effect.
- Load a campaign with existing tracker entries, then add a new NPC and a duplicate. From the player client, run a sequence on each. Remove and re-add the caster or target as the player clicks the lightning button. Verify a stale use cannot affect a replaced caster or sole target. Once the tracker syncs, select the new entry and confirm a fresh cast succeeds.

### Queued actions and combatant removal

- Queue two successful uses on the same NPC while the first linked healing dice are in flight. Delete the NPC, let the dice land, then run a third use on another target. Confirm the third use finishes without `/cq` and FP stays unchanged. Repeat with a surviving second target on the queued use and check it receives its actions once.
- Enable manual dice entry. Cancel a linked roll with another use queued. Verify the next use runs once and completed actions remain intact. Check OK, Roll and GM faux rolls.
- Remove a target during a player check and a tower check. Re-add it before the remaining dice land. Only surviving original targets should receive actions. Remove a PC while linked healing dice are in flight and confirm the character sheet stays unchanged.
- Run a heal followed by a `[SELF TO TARGETS]` effect, a `[SELF]` effect and an ordinary effect. Remove and re-add the caster while the healing dice are in flight. Confirm the caster receives neither self effect, and the original target receives the heal and ordinary effect.
- Leave a heal pending in manual dice entry. Remove and re-add the caster at a new tracker path and queue another use with a self effect. Finish the old roll with OK, then repeat with Cancel and with deletion of the original target. Only the new self effect should apply, exactly once.

### Character and party sheets

- Reroll a single member while another result is visible and a third is pending. Verify both unrelated results remain visible once their dice land.
- Open an imported PC with hidden flags on unlinked combat entries. Verify visibility while locked and unlocked, including parries and location DR.

- Open Party Sheet **Main** at 980 × 650 as GM and 840 × 650 as a player with zero, one, six and twelve characters. Check portrait links, alphabetical order, scrolling, long names, modifier fields, dropdowns, edit/remove controls and alignment with the default and an alternate theme. Resize the window and switch to Inventory, Order and GM.
- Roll IQ and a specialised skill. Check that the name and final target appear above the outcome and margin in the Target column without changing row height. Double-click either line to reroll. Change the modifier and verify the single-line preview returns.
- Open both group selectors. Verify all six attributes fit above the footer, scroll a longer skill list, and check tooltips on long names. Check that the HP / FP heading sits over the values, only current scores change colour with the tracker, and each GM result shows the same target and margin as chat.
- Check that the framed eye sits immediately before **Group rolls**. Toggle it and verify the public and secret tooltips match chat visibility. Hide GM rolls in options and confirm the eye stays in place, shows the secret state and cannot be toggled. Restore the option and check that the previous selection returns.
- Edit a character without reopening Main. Check race, points, attribute values, current and maximum HP/FP (including negative current and zero maximum), fractional Basic Speed and Move. Change encumbrance, add and remove a defense effect and apply injury from the tracker. Confirm the rows follow the sheets.
- With two PCs in the tracker, add `PER: 2`, `DEF: -1` and `MOVE: 1` to one PC. With base Per 13 and no other modifiers, check that Per stays at 13 in green and both the tooltip and Target show 15. Verify that Move stays at its encumbered value in green and available defenses keep their base scores in red. Hover to check the increased Move and reduced defenses. Spd and the other PC should stay unchanged. Toggle, expire and delete effects, then remove and re-add the PC to the tracker. Verify that encumbrance alone leaves Move uncoloured. Confirm a limited-use bonus survives hovering and applies once on a roll.
- Click the Per heading, enter −2 and put +3 on the modifier stack. Compare a double-clicked target and a group roll with a sheet check, restoring the stack between checks. Try a specialised skill, duplicate and missing skills, a disabled roll and a skill named Will. Rename or remove the selected skill. Change the selection while dice are in flight and verify the earlier result does not replace the new target.
- Connect a second client. Toggle player access to Main, GM roll visibility and the eye button. Verify that only the GM sees points, the skill selector, previews and inline results. Check public and secret chat recipients. Inspect the shared party tree for private values, then remove and re-add a PC and reload the campaign.
- On PC and NPC sheets at minimum width, add three actions out of alphabetical order and rename one. Confirm the list re-sorts alphabetically. Expand a row and use its **+** to try all four types. Cancel one draft and lock the sheet with another still open. Neither should create a step.
- Reorder steps on an unlocked PC and NPC from the original dropdown and from Combat. Check the first step only moves down, the last only moves up and a lone step has no arrows. Move a Roll into and out of first place, check the trigger field and run the sequence. Check linked abilities still roll first. Verify both views and the compact icons after locking, unlocking, deleting, appending and reloading. Locked editors must hide the arrows.
- Add a roll, two differently named damage steps and a timed effect. Use the cogs to edit details. Check names, trigger settings, tooltips, icon order and wrapping after deleting a middle step, resizing and reopening. Check that the lightning button runs the sequence and individual icons remain independent, even when locked.
- With the GM watching the PC's Combat tab, have the player cycle an item through equipped, carried and not carried. Check that linked Melee, Ranged and Defenses entries appear only while equipped on both locked and unlocked sheets. Re-equip it and verify edits survive. Check a second copy with the same name, a manual entry, custom actions and an NPC remain unaffected.
- Right-click an existing entry in each list on an unlocked PC. Choose **Link Inventory Item**, inspect two matching items using their shortcuts, cancel, then link one. Check that the entry keeps its name, modes and notes and tracks only that copy. Re-equip a hidden item to change or remove the link. Check the menus disappear on lock. Delete the inventory item and verify manually linked entries survive while its automatically created entries are removed.
- Click and drag each action. Compare a skill with its original sheet roll. Apply a timed effect, check its expiry, then expand the row and delete the effect. Check HP and FP healing with zero, one and multiple targets, including a full pool and a dead actor. Try `HEAL: 1 hp` and `@HEAL: /2 fp` in the Effect Builder.
- As GM, roll Per and a named skill for several characters with different modifiers. Include a missing skill, duplicate names and a disabled check. Compare with individual rolls. Confirm that a connected player cannot see the secret results, the GM tab or the `gurpsgm` tree. Check that notes and counters survive a campaign reload and removing and re-adding a party member.

### Rolls, combat and effects

- With a GM and a player, compare a saved ability hotkey, a new drag and a sheet double-click. Check that the same modifiers apply and that previews leave limited-use effects intact.
- Attempt a disabled action with a pending consciousness check and a modifier on the stack. The check should remain pending and the modifier should remain available. Repeat with an enabled action in Before Action and After Action modes, including a dice-tower drop.
- Drop an item with several modes onto the PC combat tab, then onto an editable NPC. Check inventory links, item identification and the read-only NPC behaviour.
- With a PC defense pending in the Combat Tracker, have the player unequip a linked item with two parry modes. Both should disappear on the GM's tracker. Check that base Parry, an unlinked parry and an NPC's parries remain available. Re-equip the item and roll one restored mode without reopening the prompt.
- Advance past a stunned combatant, including across a round boundary. Check for one recovery request. Delete an eligible mapped NPC with markers enabled and verify a single marker.
- Test literal Stunned, Physical Stun and Mental Stun against the same conditional and immunity. Check posture replacement independently.
