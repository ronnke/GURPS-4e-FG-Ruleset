# GURPS 4e ruleset

A Fantasy Grounds Unity ruleset in Lua 5.1 and XML, layered on CoreRPG.

| Document | Use it for |
|---|---|
| [SOFTWARE_SPECIFICATION.md](SOFTWARE_SPECIFICATION.md) | What the ruleset must do: requirements, GURPS mechanics and house rules |
| [ARCHITECTURE.md](ARCHITECTURE.md) | How it is built: data model, CoreRPG integration and design decisions |
| [EFFECTS_GUIDE.md](EFFECTS_GUIDE.md) | Effect tags, filters, timing and action setup, written for users |
| [tests/README.md](tests/README.md) | The test suite, release build and in-app checks |

Read the sections that cover the task before changing code.

## Ruleset development

- Use the latest `CoreRPG.pak` and `5E.pak` as references for feature implementation and integration only. Never adopt 5E mechanics. Preserve GURPS mechanics. Both are zip files in the parent `rulesets` folder. Never modify them.
- Use CoreRPG hooks, handlers and helpers in accordance with the Fantasy Grounds API and Ruleset developer documentation, respecting ruleset layering. Wrap a CoreRPG function only when no hook will do, and record the reason in ARCHITECTURE.md.
- Treat `GURPS_Basic_Set_4e_(Revised).pdf` as the authoritative source for GURPS rules and mechanics. The only exceptions are the [house rules](SOFTWARE_SPECIFICATION.md#house-rules). The PDF is not in this repository. In project threads, it is in the project's shared files. If you can't open it, say which rule you could not check.
- Ask for clarification when contradictions arise between the book, the specification and the code.

## Code quality

- Write clean, concise, idiomatic, production-quality code.
- Hold the code to the highest practical standard. It should read as the work of an experienced senior engineer who values simplicity, clarity and sound judgement.
- Prioritise correctness, simplicity, readability and maintainability.
- Apply SOLID, DRY, KISS, YAGNI and separation of concerns pragmatically.
- Prefer straightforward, elegant solutions over clever or unnecessarily complex ones.
- Avoid over-engineering, premature abstractions, unnecessary indirection and design patterns without tangible benefits.
- Follow established language, framework and project conventions.
- Use meaningful names and clear, consistent structure to make code self-documenting.
- Improve the structure, naming and consistency of the code you are changing.
- Make the smallest coherent change that fully addresses the requirement. Avoid unrelated refactoring.

## Code style

- **Function names:** Start with a verb such as `onX`, `performX`, `updateX`, `getX`, `isX`, `hasX`, `addX`.
- **Expressions:** Use `and`/`or` for a simple either/or value, `if`/`elseif` chains for rules tables, and `string.format` for chat text.
- **Comments:** Use few. Write a short label above a step (`-- Send the chat message`) or a banner above a group of functions (`-- RESET FUNCTIONS`). Do not leave commented-out code.

## Project conventions

- Match the surrounding Lua: tabs, semicolons, the licence header, and type prefixes (`s` string, `n` number, `b` boolean, `t` table, `r` actor or roll record, `node` database node, `w` window, `fn` function, `_` file-level local). Roll handlers take `rSource, rTarget, rRoll`, in that order.
- Make a function `local` unless another file or a registered handler uses it, or it is called above its definition. Call public functions through their manager name, as CoreRPG does.
- Compatibility with extensions is not a requirement. Leave out hooks, checks and callback chains that only an extension would need.
- Reference every new Lua or XML file from `base.xml` or the XML that uses it. Do setup work in `onInit`, not while the script loads.
- Put user-facing text in `strings/strings_GURPS4e.xml`.
- Do not credit coding agents or link to their sessions in commits.

## Workflow

1. Find the affected requirements in the specification. If the request changes intended behaviour, update the specification with the code.
2. Read the related code and the CoreRPG functions it relies on. Check [Easy to break](ARCHITECTURE.md#easy-to-break) before touching rolls, sequences, prompts or saved data.
3. Make the change. Add a regression test that fails without it where practical.
4. Run the tests from the repository root. They need Python 3 and Lupa (`python -m pip install lupa`) and read `../CoreRPG.pak`, or a path given as the first argument.

   ```powershell
   python tests/run.py             # after any runtime change
   python tests/run.py --suite defense   # one suite while you work on it
   python tests/run.py --stress    # also for sequences, injury requests, damage or undo
   ```

5. Review the diff for correctness, simplicity and unrelated edits.
6. Update ARCHITECTURE.md if the design changed, EFFECTS_GUIDE.md if effects or actions changed, and RELEASE_NOTES.md if users will notice.
7. Report what changed, the test results and any in-app checks from `tests/README.md` that still need a person. The suite simulates the interface, dice, database and network.

Leave unrelated uncommitted work alone. Commit or push only when asked.
