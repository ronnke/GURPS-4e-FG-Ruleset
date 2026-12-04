# GURPS 4e Ruleset v3.20.0 (FG Unity only)

Changes since v3.19.2. See `EFFECTS_GUIDE.md` for effect tags, filters and examples.

## New features

### Effects
- **Roll modifiers:** `ATK`, `DEF`, `DMG`, `INIT`, `REACT`, `CHECK`, attribute tags, `SKILL`, `SPELL`, `POWER` and `OTHER`, plus `@ATK` and `@DEF` for rolls against the bearer. Filter by name, weapon, melee or ranged, and damage type.
- **Damage taken:** `DR`, `VULN`, `DMGRED`, `IMMUNE` and `@DMG` (added to each hit before DR), applied in the CT damage window. Filter by hit location, damage type, weapon and mode, and melee or ranged.
- **Injury:** `INJ` on the attacker and `@INJ` on the target add to injury after DR and wound modifiers.
- **GURPS dice:** `DMG: 1d` is 1d6 and `INJ: 4d+2` is 4d6+2. `1d4+2` still works. Dice in `@DMG`, `INJ` and `@INJ` roll once per hit.
- **Effect dice on the table:** the dice of `DMG`, `@DMG`, `INJ`, `@INJ`, `DMGO`, `FATO` and `HEALO` are thrown as effect dice. `@DMG` dice join a damage roll made at the target. A hit waits for its dice before it can be applied.
- **Multipliers and rounding:** `x` or `/` in place of a number multiplies or divides, as in `DEF: /2 [up] dodge` or `DMG: x2.5`. Decimals such as `+2.4` work too. `[up]`, `[down]` or `[nearest]` sets the rounding, and down is the default. Rolls multiply first and then add. Damage and injury add first and then multiply.
- **Set values:** `=` in place of a number sets the value a roll is made against, as a number or a sum of scores and skills: `DEF: =0`, `ST: =DX+2`, `DX: =Wrestling+2`.
- **Current Move:** `MOVE` changes the current Move on the sheet and combat tracker, as in `MOVE: /2 [up]` or `MOVE: =0`.
- **Ongoing:** `DMGO`, `FATO` and `HEALO` apply at the start of the bearer's turn.
- **Conditionals:** `IF:` and `IFT:` recognise GURPS conditions and health statuses (`IF: Prone`, `IF: Serious`).
- **Immunity:** `IMMUNE: stunned` stops an effect of that name being added.
- **Expirations:** count up at start or end of turn, hours, days and permanent.
- **Condition buttons** add their GURPS modifiers and duration.

### Automatic effects
- **Shock** when injured (maximum -4). Turn it off in Options, or stop it with `IMMUNE: shock`.
- **Low FP:** below 1/3 FP, ST rolls use half ST, rounded up (B426).
- **Half Move and Dodge:** below 1/3 HP or FP, current Move and dodge rolls are halved, rounded up (B419, B426).
- **Defenses after effects:** the GM's combat tracker and the locked character sheet show Dodge, Parry and Block after `DEF` effects, with the defense as written in the tooltip.
- **Rolls after effects:** hovering over a roll shows it after the character's effects, when they change it: the value an attribute, skill, spell, power, attack, parry or defense roll will be made against, or the dice of a damage, reaction or initiative roll. Effects that depend on a target or attacker are not counted until the roll is made, and one-use effects are not spent by looking.
- Low FP and Half Move and Dodge are removed on recovery.
- Option "Combat: Show non-friendly auto effects" (GM or All, default GM) sets who sees these on non-friendly combatants.

### Combat and damage
- Damage in parts, such as "1d imp, 2d cut", rolls each part as its own hit instead of one combined roll.
- The CT damage window works out DR by hit location from equipped defenses. Layered armor adds (B286).
- Damage dice use the dice skin for their damage type.
- Weapon modes have a Skill field with defaults ("Broadsword, DX-5"), and the level follows the character's skills.
- Melee modes store base damage ("sw+2 cut") and show dice from current thrust or swing.
- Weapon modes show as cards on the Combat tab. Mode details have their labels beside the fields, and a locked sheet hides the empty ones.
- Control Points (CP) field in the CT for Technical Grappling.

### Characters and items
- Thrust, swing, Basic Lift, encumbrance weights and Move follow ST and Basic Move on sheets and NPCs (B15-17).
- Sharing an item to chat shows its armor and weapon stats.

## Changes
- thr and sw damage is worked out at roll time from current ST.
- Basic damage between table rows and above ST 100 follows the Basic Set.
- Ranges accept STx10, x10, ST*1.5 and ST+5.
- CT space and reach follow SM and weapon reach.
- Injury never skips a turn, and "skip dead enemies" has no effect. Use the CT skip button.
- Condition buttons time their duration on the bearer's turn.
- A Ctrl roll is secret for the GM. A player's goes to the dice tower when it is on.
- Magery is no longer added to spells automatically. Add it as an effect, such as `Magery 2; SPELL: +2 iq`.
- New inventory items start carried, and items with combat entries start equipped.
- The Advantages total includes perks.
- Updated for the current CoreRPG health, size and effect hooks.
- Existing campaigns update on load (data version 12).

## Fixes

### Rolls and combat
- Rolls from CT weapon and attack lines, including module NPCs, post results and apply damage.
- Weapon parry uses 3 + half skill, and "No" can't parry.
- Ammo is spent once per roll, not per target.
- Rapid fire reports hits only on a success.
- Ranged rolls no longer open the map to measure distance.
- Damage dropped on the CT applies correctly.
- Injury applied to a vehicle lowers its HP in the CT, as it does for characters. Below 1/3 HP a vehicle gets Half Move and Dodge, and `MOVE` effects change a vehicle's Move.
- Hour and day effects from the library no longer tick down as seconds.
- Rolls against a value written with more than a number, such as a vehicle's ST/HP "50/70" or HT "11c", use the first number instead of 0.

### Damage window
- Injury is worked out when the window first opens for a target with DR 0.
- A PC's HP and ST are read from the character sheet.
- A fractional armor divisor, such as (0.5), treats DR 0 as DR 1 (B378).

### Characters
- Point totals include all disadvantages and refresh on change.
- Hyphenated skill names (Fast-Talk) are no longer cut short.
- Will, Per and Tech skills recalculate.
- PC wound and Fatigued statuses read correctly, and start below 1/3, not at exactly 1/3 (B419, B426).
- Resources default to 0, and a maximum of 0 means no maximum.

### Interface
- The item, vehicle and NPC library lists have their tooltips.
- Minimized advantage, disadvantage and feature windows show their type in the tooltip.
- The "Delete Effect" CT menu entry shows its icon.
- Sharing a library skill, spell or power to chat no longer repeats the "Type" line.

## Removed
- The Half Move/Dodge checkbox on the sheet and combat tracker, replaced by the automatic effect.
- The effect unit button (SEC+/SEC/MIN/HR/DAY), replaced by the expiration button.
