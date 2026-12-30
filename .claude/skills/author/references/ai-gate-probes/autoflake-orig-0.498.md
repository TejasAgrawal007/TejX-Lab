autoflake keeps dead code -> new opt-in CLI flag `--remove-unreachable-code` removes it; same switch as `autoflake.fix_code(..., remove_unreachable_code=True)` (keyword default = `False`) and the boolean config key `remove-unreachable-code`; off -> dead code untouched.

**reachability**
- below, finish = finish normally
- statement that can't finish -> every later statement in its block unreachable
- every block, any depth: module, class, function + compound-statement bodies
- `return`, `raise`, `break`, `continue` -> never finish
- `class` statement -> finishes only when its body can, in functions too; `def` -> always finishes
- `if` -> can't finish only when body + `else` branch both can't (one finishing branch is enough); no `else` -> finishes
- conditions never evaluated (one `while` exception below)

**loops**
- `break` / `continue` -> belong to the innermost loop whose body holds them; a loop's `else` clause isn't its body
- `for`, `async for`, `while` -> finish when any holds: reachable own `break`; no `else` clause; `else` clause can finish
- unreachable `break` -> doesn't count
- exception: `while` + single true-valued literal as condition -> finishes only via reachable own `break`; its `else` clause unreachable
- true-valued literals: `True`, `...`, nonzero numbers, non-empty strings or bytes (`while True:`, `while 1:`, `while "x":`)
- other conditions (false-valued literals; operator, name, call or display expressions, e.g. `-1`, `not False`, `(1,)`) -> ordinary loop

**try, with, match**
- assume anything can raise, so every `except` clause is reachable
- `try` can finish if: body + `else` (when present) both can; or at least one `except` clause can
- body never finishes -> that `try`'s `else` clause unreachable
- `finally` that can't finish overrides every other exit -> `try` can't finish
- `except*` -> same rules as `except`
- `with` / `async with`: always finish, even when the body can't
- `match`: can finish, unless it has an unguarded irrefutable case -> then only if at least one case body can
- irrefutable = `_`, capture name, or either one under `as` / in an or-pattern

**line removal**
- delete whole lines, i.e. every line an unreachable statement spans (decorators too)
- unreachable `else` clause: its `else:` line goes too
- blank lines, comment lines between statements: untouched
- unreachable statements sharing a logical line (`;`, backslash continuation) go together
- exception: dead code on a reachable statement's logical line -> cut everything after that statement, continuation lines too; `return x; y = 1` -> `return x`, no stray `;` / `\`; non-ASCII doesn't move it
- imports / variables only the removed code used: picked up by normal unused-import + unused-variable removal, same run

**noqa**
- `# noqa` on any line of an unreachable statement keeps it (not inside a string literal)
- only that statement though; inside an unreachable `else` clause the `else:` line stays with it, the clause's other statements still go
- `# noqa` on the `else:` line: whole clause kept

**function scope guard** (not module or class bodies)
- must not change how names resolve, or whether the function is a generator
- no `yield` of the function's own left in the code that stays: keep the earliest unreachable statement containing one (its `else` siblings may go or stay)
- a name the code that stays reads, but the function binds nowhere in that code: keep the earliest unreachable statement binding it
- binding = parameter, assignment, `del`, import, `def`, `class`, loop / `with` target, `except ... as`, pattern capture
- reads inside nested functions count, + names in their `nonlocal` statements + reads in their headers (decorators, defaults, annotations, type-parameter bounds like `def f[T: Base]()`)
- a comprehension's loop variables are its own: `[v for v in rows]` reads `rows`, not `v`
- unreachable code a nested function keeps -> counts as code that stays for the enclosing function
- unreachable `global` / `nonlocal` -> kept when code that stays binds or reads a name it declares; a declaration is neither, so one kept `global x` never keeps another
- anything kept -> stays as written; the unused-import / unused-variable / redundant-`pass` cleanups skip it; dead code nested inside it may go or stay
- repeat until nothing more needs keeping

