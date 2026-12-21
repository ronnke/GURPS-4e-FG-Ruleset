# Contest roll resolution plan

Apply one automation policy to **Resistance Rolls**, **Quick Contests** and **Regular Contests**. Keep the existing Contest step, opening checks and contest arithmetic. The GM chooses which contests qualify. Each user chooses how to handle opposing rolls they control.

## Settings

| Location | Option | Choices | Default | Proposed key |
| --- | --- | --- | --- | --- |
| Combat | GURPS: Automate Contest Resolution | All, PCs Only, NPCs Only, Off | **All** | `AUTOCONTESTRES` |
| Per User - Settings | GURPS: Automate Contest Rolls | On, Prompt, Off | **Off** for GM and each player | `PROMPTCONTEST` |

Register both in `scripts/data_options_GURPS4e.lua`. Reuse `registerResolutionOption` and the local three-choice registration used by `PROMPTDMG`. Add labels in `strings/strings_GURPS4e.xml`. Leave attack, defense, damage and injury preferences independent.

## Proposed behavior

1. **Check the initiator.** Follow the attacker rule in `scripts/manager_attack_resolution.lua`. PCs Only includes contests started by PCs against any opponent. NPCs Only includes contests started by NPCs against any opponent. All includes both. Off or an excluded initiator leaves the user-started opening check visible under the usual privacy rules and stops automated contest processing.
2. **Determine whether a response is needed.** An eligible failed Resistance opener already decides the result. Run its existing failure and applicable Always steps once without asking anyone to roll.
3. **Choose one responder per opponent.** For a public response by an actively owned PC, use that player's preference. Use the GM's preference for NPCs, unowned or inactive PCs, and private responses, including hidden participants and dice tower rolls.

| Responder's setting | GM controls the response | Player controls the response |
| --- | --- | --- |
| **On** | Roll immediately on the host. | Roll immediately on the owner's client. |
| **Prompt** | Show a **Contest Rolls** subsection under the responding combatant in the GM's Combat Tracker. | Show the existing contest dialog only to that player. |
| **Off** | No automatic dice or tracker prompt. | No automatic dice, dialog or automatic GM takeover. |

**Default experience.** With All and Off, a check requiring opposition is left to the table. The proposed manual path ends the automated sequence without a pending request, contest summary or follow-up steps. An independent sheet roll stays independent. Never infer a win, loss or tie from a missing response. A GM choosing On does not override an active player's Off on a public check.

For example, with **PCs Only**, a PC casting against an NPC qualifies. The GM's **Prompt** puts the NPC's Will check in the tracker. An NPC casting against the same PC is excluded, even if the player chose **On**.

## Implementation order

### 1. Separate resolution eligibility from rolling

- In `scripts/manager_ability_sequence.lua`, check scope on the host after validating the opener and before calling `ActionContest.start`. Keep one opening check per distinct opponent and preserve opening caps. An excluded contest must never fall through to an unopposed success branch.
- In `scripts/manager_action_contest.lua`, keep the failed Resistance shortcut. For other checks, select the responder and mode **before** applying opposing modifiers. Off must leave single-use opposing effects untouched.
- Follow the preference exchange in `scripts/manager_action_injury.lua`. Send the local mode on join and change, cache it per connected user on the host, clear it on disconnect and treat missing or invalid values as Off. Recheck the local preference on receipt.

### 2. Reuse the two existing prompt interfaces

- **GM.** Add `sub_contestrolls` to `ct/ct_host_entry.xml` and include a new `ct/ct_entry_contest.xml` from `base.xml`. Follow the damage roll section's host-only storage and bind a contest list in `ct/scripts/ct_prompt_list.lua`. Show contest type, participants, opposing check and adjusted score with **Roll 3d6** and **Discard**. Focus the section on arrival, page multiple requests independently and hide it when empty. Store display fields only. Keep the pending action in host memory.
- **Player.** Reuse `scripts/manager_contest_prompt.lua` and `utility/utility_contest.xml`. Prompt joins the shared pager alongside defense, damage and injury requests. On uses the same validated roll function without opening or changing a page. Respect Fantasy Grounds manual dice entry for both routes.
- **Preference changes.** Include the expected mode in a player request. If the local setting has changed, retire the request without rolling. Distinguish this reply from **Let GM roll** so a late offer cannot turn Off into a GM roll.
- **Resolution.** Keep scores and continuations on the host. Validate the owner, request ID, combatant identities and three d6 faces. Send GM and player results through the same existing finish path in `ActionContest` and `ContestManager.resolve`. Preserve modifiers, margin tokens, summaries and one exchange per Regular Contest.

### 3. Handle transfers and cancellation

- Keep **Let GM roll**, closing a player prompt, cancelling player dice, releasing a PC and disconnecting as transfers. Retire the player request first, then apply the GM's mode. On rolls once, Prompt queues one row and Off returns to manual play. Keep `/contest` as an explicit GM command to roll the oldest waiting player request.
- Recheck scope, ownership, action validity and privacy before rolling or accepting a reply. Keep private information on the host. Reuse prepared modifiers on transfer and reject duplicate or late responses.
- Discard, GM dice cancellation, invalidated actions and participant removal end only the affected request. Withdraw newly excluded requests and obsolete prompts on settings changes. Switching to On applies to new requests only. Clear stale tracker rows on reload.

## Verification and rollout

| Check | Expected result |
| --- | --- |
| Fresh campaign and reconnect with a GM and two players | All and Off by default. Each user's selection persists independently. |
| Each contest type, all four scopes, PC and NPC initiators, all three responder modes | Exactly one permitted route per opponent. Excluded or Off responses produce no automatic dice or prompts. |
| Resistance failure and tie, Quick Contest with two failures, Regular Contest with matching results | Failed opener skips resistance, a resistance tie resists, Quick compares margins and Regular ties without a reroll. Caps and extreme-score adjustments remain intact. |
| Two opponents, mixed visibility and owners, reverse-order answers, concurrent attack prompts | Correct recipient, score, pager and follow-ups for each pair. No private information reaches a player. |
| Pass, takeover, duplicate reply, disconnect, option change, deletion, cancellation and reload | No stranded request, repeated consumption of a one-use effect, late result or unintended roll. |

Extend `tests/ability_sequence.lua`, `tests/contest.lua`, `tests/defense.lua`, `tests/ct_prompts.lua` and the XML checks in `tests/run.py`. Explicitly select GM On and player Prompt in tests that depend on the previous behavior. Run `python tests/run.py`, then verify the matrix in Fantasy Grounds with a GM and two clients.

Update `ARCHITECTURE.md`, `EFFECTS_GUIDE.md`, `tests/README.md` and `RELEASE_NOTES.md` with the implementation. Call out the new Off default for existing campaigns. To approximate the previous routing, choose All, GM On and player Prompt.
