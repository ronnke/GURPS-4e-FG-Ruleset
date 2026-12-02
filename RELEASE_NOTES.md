# GURPS 4e Ruleset v3.20.0 (FG Unity only)

Changes since v3.19.2.

## New features
- Effect modifiers on rolls: ATK, DEF, DMG, INIT, REACT, CHECK and attribute/skill/spell/power tags, with filters by name, weapon, melee/ranged and damage type.
- Damage-taken effects: DR, VULN, DMGRED and IMMUNE, applied in the CT damage window.
- Ongoing effects: DMGO (damage), FATO (fatigue) and HEALO (healing).
- Automatic Shock when injured (Basic Set rules, max -4). It can be turned off in Options, and IMMUNE: shock stops it.
- New effect expirations: count up at start or end of turn, hours, days and permanent.
- Condition buttons add their GURPS modifiers and duration (e.g. Prone, Kneeling, All-Out Defense, Stunned).
- Control Points (CP) field in the combat tracker for Technical Grappling.
- Weapon modes have a Skill field (defaults like "Broadsword, DX-5" work), and the mode level follows the character's skills.
- Melee modes have a details section with base damage (e.g. "sw+2 cut"). The damage column shows dice from the current thrust or swing.
- Damage dice roll with the dice skin set for their damage type.
- Thrust, swing and Basic Lift are worked out from ST when ST changes, on character sheets and on NPCs (B15-16). Encumbrance weights follow Basic Lift, and Move at each encumbrance level follows Basic Move (B17).
- Sharing an item to chat shows its armour and weapon stats.

## Changes
- thr/sw damage is worked out at roll time from current ST.
- CT space and reach stay in step with SM and weapon reach.
- Injury never skips a turn. Use the CT skip button instead, and Critical still counts as dying for death markers.
- New inventory items start carried, and items that add combat entries start equipped.
- Advantages total now includes perks.
- Ranges accept STx10, x10, ST*1.5 and ST+5.
- Basic damage for ST between table rows, and above ST 100, follows the Basic Set.
- The Ctrl roll is secret for the GM. For a player it goes to the dice tower when the tower is on.
- Updated for the current CoreRPG health, size and effect hooks.
- Condition buttons (Prone, All-Out Defense, Stunned and so on) time their duration on the bearer's turn, whoever's turn it was when they were added.
- Magery is no longer added to spells automatically. Add it as an effect instead, such as `Magery 2; SPELL: +2 iq` (see the effects guide). Spell levels on the sheet show the level without Magery.
- Existing campaigns update on load (data version 12).

## Fixes
- Rolls from CT weapon and attack lines (including NPCs from modules) now post results and apply damage.
- Point totals include all disadvantages and refresh when values change.
- Hyphenated skill names (e.g. Fast-Talk) are no longer cut short.
- Weapon parry uses 3 + half skill, and "No" can't parry.
- Ammo is spent once per roll, not once per target.
- Rapid fire reports hits only on a success.
- PC wound status and Fatigued status read correctly.
- Will, Per and Tech skills recalculate.
- Hour and day effects from the library no longer tick down as seconds.
- Resources default to 0, and a maximum of 0 means no maximum.
- Dropping damage onto the CT applies correctly, and vehicle hits tell the GM they weren't applied.
- Ranged rolls no longer open the map window to measure distance.
- Missing tooltips on the item and vehicle library lists.

## Removed
- The effect unit button (SEC+/SEC/MIN/HR/DAY), replaced by the expiration button.
- CoreRPG's "skip dead enemies" option has no effect in GURPS.
- Follow-up damage after a comma (e.g. "2d cut, 1d cr") is no longer rolled with the main damage.
