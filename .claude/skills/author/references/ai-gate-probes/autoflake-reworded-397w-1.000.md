opt-in flag `--remove-unreachable-code` (= `fix_code(..., remove_unreachable_code=True)`, default `False`; config key `remove-unreachable-code`) removes dead code.

**reachability** (finish = finish normally)
- statement that can't finish: rest of its block unreachable, any depth
- `return`, `raise`, `break`, `continue`: never finish; `def`: always
- `class`: only when its body can, in functions too
- `if`: can't finish only when body and `else` both can't; no `else`: finishes
- conditions never evaluated (exception below)

**loops**
- `break`/`continue`: innermost loop whose body holds them; `else` isn't the body
- loops finish if: reachable own `break`, no `else`, or `else` can finish
- `while` + single true-valued literal (`True`, `...`, nonzero number, non-empty string/bytes): finishes only via own reachable `break`, `else` unreachable
- anything else (`-1`, `not False`, `(1,)`): ordinary loop

**try, with, match**
- anything can raise: every `except`/`except*` reachable
- `try` finishes if body and any `else` both can, or some `except` can
- body never finishes: its `else` unreachable; `finally` can't finish: `try` can't
- `with`/`async with`: always finish
- `match` finishes unless an unguarded irrefutable case (`_`, capture name, either under `as`/or-pattern), then only if some case body can

**line removal**
- every line an unreachable statement spans goes, decorators and a dead clause's `else:` line too
- dead code after a live statement on its line: cut from there, continuation lines too, no stray `;`/`\`: `return x; y = 1` -> `return x`
- imports/variables only dead code used: normal unused-import/variable removal, same run
- `# noqa` on any of its lines (not in a string) keeps an unreachable statement, only it
- in a dead `else` clause the `else:` line stays with it; on that line itself: whole clause kept

**function scope guard** (`def` bodies only; names resolve and generators stay as before)
- keep the earliest unreachable statement binding a name the staying code reads but never binds, or holding the last `yield`
- same for a `global`/`nonlocal` naming something that code binds or reads; a kept `global x` never keeps another
- binding: parameter, assignment, `del`, import, `def`, `class`, loop/`with` target, `except ... as`, pattern capture
- reads in nested functions, their `nonlocal` names and headers count; `[v for v in rows]` reads `rows` only
- code a nested function keeps: staying, for the enclosing one
- kept: as written, cleanups (unused import/variable, `pass`) skip it; dead code inside: go or stay; repeat until stable
