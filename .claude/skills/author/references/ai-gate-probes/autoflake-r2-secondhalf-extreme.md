**line removal**
- dead statement -> all its lines go, `@decorator` lines too
- dead `else` clause -> `else:` line goes too
- blank lines, `#` lines -> stay
- `a; b` both dead, `\` continuation -> go together
- `return x; y = 1` -> `return x`; cut after the live statement, `\` lines too, no stray `;` / `\`; non-ASCII -> same
- `import os` / `v = 1` used only by dead code -> unused-import + unused-variable removal, same run

**noqa**
- `# noqa` on any line of a dead statement -> statement kept; `# noqa` inside a string -> no
- dead `else` + `# noqa` inside -> `else:` + that statement kept, rest of the clause goes
- `# noqa` on `else:` -> whole clause kept

**function scope guard** (`def` bodies only; module + class bodies: no guard)
- names resolve as before; generator stays generator
- all own `yield` dead -> keep earliest dead statement with one; its `else` siblings: go or stay
- name read live, bound nowhere live -> keep earliest dead statement binding it
- binds = parameter, `=`, `del`, `import`, `def`, `class`, `for` / `with` target, `except E as e`, `case x`
- reads in nested `def` count; their `nonlocal x` too; their headers too (`@dec`, `=default`, `: annotation`, `def f[T: Base]()`)
- `[v for v in rows]` -> reads `rows`, not `v`
- dead code kept by a nested `def` -> live for the outer `def`
- dead `global x` / `nonlocal x` -> kept when live code binds or reads `x`; `global x` alone keeps no other `global y`
- kept -> as written; unused-import / unused-variable / redundant-`pass` cleanups skip it; dead code inside it: go or stay
- repeat until nothing more to keep
