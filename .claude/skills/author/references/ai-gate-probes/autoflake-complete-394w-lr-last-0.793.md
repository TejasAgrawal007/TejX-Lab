opt-in flag `--remove-unreachable-code` removes dead code; also `fix_code(..., remove_unreachable_code=True)` (default `False`) and config key `remove-unreachable-code`.

**function scope guard** (`def` bodies only)
- the earliest dead statement is kept when it: binds a name live code reads but never binds; holds the last `yield`; is a `global`/`nonlocal` live code binds or reads (a kept `global x` never keeps another)
- binding: parameter, assignment, `del`, import, `def`, `class`, loop/`with` target, `except ... as`, pattern capture
- reads in nested functions, their `nonlocal` names and headers (`def f[T: Base]()`) count; comprehension targets are not reads
- dead code a nested function keeps: live for the outer
- kept: as written; cleanups skip it; dead code inside: go or stay; repeat until stable

**reachability** (finish = finish normally)
- statement that can't finish -> every later statement in its block unreachable, any depth
- `return`, `raise`, `break`, `continue` -> never finish; `def` -> always; `class` -> only when its body can, in functions too
- `if` -> can't finish only when body + `else` both can't; no `else` -> finishes
- conditions never evaluated (exception below)

**loops**
- `break`/`continue` -> innermost loop whose body holds them; a loop's `else` isn't its body
- loops finish when any holds: reachable own `break`; no `else`; `else` can finish
- `while` + single true-valued literal (`True`, `...`, nonzero numbers, non-empty strings or bytes) -> finishes only via reachable own `break`; its `else` unreachable
- other conditions (`-1`, `not False`, `(1,)`) -> ordinary loop

**try, with, match**
- anything can raise, so every `except` clause is reachable; `except*` -> same
- `try` can finish if: body + `else` both can; or at least one `except` can; body never finishes -> its `else` unreachable; `finally` that can't finish -> `try` can't
- `with`/`async with`: always finish, even when the body can't
- `match`: can finish, unless an unguarded irrefutable case (`_`, capture name, either under `as`/in an or-pattern) -> then only if some case body can

**line removal**
- every line a dead statement spans goes, decorators too; blank/comment lines between stay
- dead statements sharing a logical line (`;`, backslash) go together; after a live one, cut from there: `return x; y = 1` becomes `return x`
- imports/variables only dead code used: normal unused-import/variable removal, same run
- `# noqa` on any line of a dead statement keeps it, only it
