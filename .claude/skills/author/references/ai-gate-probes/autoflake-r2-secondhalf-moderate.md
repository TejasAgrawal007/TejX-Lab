**line removal**
- unreachable statement -> every line it spans goes, decorators too
- unreachable `else` clause -> its `else:` line goes too
- blank lines, comment lines between statements -> untouched
- unreachable statements on one logical line (`;`, backslash continuation) -> go together
- dead code on a reachable statement's logical line -> cut after that statement, continuation lines too; `return x; y = 1` -> `return x`, no stray `;` / `\`; non-ASCII doesn't move it
- imports / variables only the removed code used -> normal unused-import + unused-variable removal, same run

**noqa**
- `# noqa` on any line of an unreachable statement -> kept (not inside a string literal)
- only that statement; inside an unreachable `else` clause -> the `else:` line stays with it, the clause's other statements still go
- `# noqa` on the `else:` line -> whole clause kept

**function scope guard** (not module or class bodies)
- names must resolve as before; a generator stays a generator
- no own `yield` left in the code that stays -> keep the earliest unreachable statement with one (its `else` siblings: go or stay)
- a name the kept code reads but binds nowhere -> keep the earliest unreachable statement binding it
- binding = parameter, assignment, `del`, import, `def`, `class`, loop / `with` target, `except ... as`, pattern capture
- reads inside nested functions count; their `nonlocal` names too; their headers too (decorators, defaults, annotations, type-parameter bounds like `def f[T: Base]()`)
- a comprehension's loop variables are its own: `[v for v in rows]` reads `rows`, not `v`
- unreachable code a nested function keeps -> kept code for the enclosing function
- unreachable `global` / `nonlocal` -> kept when kept code binds or reads a name it declares; a declaration is neither, so one kept `global x` never keeps another
- anything kept -> stays as written; unused-import / unused-variable / redundant-`pass` cleanups skip it; dead code nested inside it: go or stay
- repeat until nothing more needs keeping
