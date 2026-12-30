autoflake keeps dead code -> new opt-in CLI flag `--remove-unreachable-code` removes it; same switch as `autoflake.fix_code(..., remove_unreachable_code=True)` (keyword default = `False`) and the boolean config key `remove-unreachable-code`; off -> dead code untouched.

**function scope guard** (`def` bodies only)
- names resolve as before; a generator stays a generator
- so the earliest dead statement is kept when it: binds a name live code reads but never binds; holds the last `yield`; is a `global` / `nonlocal` live code uses
- binding: parameter, assignment, `del`, import, `def`, `class`, loop / `with` target, `except ... as`, pattern capture
- reads in nested functions, their `nonlocal` names and headers (decorators, defaults, annotations, `def f[T: Base]()`) count
- `[v for v in rows]` reads `rows`, not `v`
- dead code a nested function keeps -> live for the outer one
- kept -> as written; cleanups skip it; dead code inside: go or stay; repeat until stable

**reachability**
- below, finish = finish normally
- statement that can't finish -> every later statement in its block unreachable; every block, any depth
- `return`, `raise`, `break`, `continue` -> never finish; `def` -> always; `class` -> only when its body can, in functions too
- `if` -> can't finish only when body + `else` both can't; no `else` -> finishes
- conditions never evaluated (one `while` exception below)

**loops**
- `break` / `continue` -> innermost loop whose body holds them; a loop's `else` isn't its body
- `for`, `async for`, `while` -> finish when any holds: reachable own `break`; no `else`; `else` can finish
- exception: `while` + single true-valued literal (`True`, `...`, nonzero numbers, non-empty strings or bytes) -> finishes only via reachable own `break`; its `else` unreachable
- other conditions (e.g. `-1`, `not False`, `(1,)`) -> ordinary loop

**try, with, match**
- anything can raise, so every `except` clause is reachable; `except*` -> same as `except`
- `try` can finish if: body + `else` both can; or at least one `except` can; body never finishes -> its `else` unreachable; `finally` that can't finish -> `try` can't
- `with` / `async with`: always finish, even when the body can't
- `match`: can finish, unless an unguarded irrefutable case (`_`, capture name, either one under `as` / in an or-pattern) -> then only if at least one case body can
