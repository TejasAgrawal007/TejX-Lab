Catch writes to nil maps that live inside local variables or in entries of maps the function builds itself, instead of only plain local map variables that are still nil.

Scope
- Existing reports unchanged: same message, `assignment to nil map`, at the write.
- Covers `s.M`, `s.In.M`, embedded fields, `s.A[1]` and mixes like `s.A[1].In.M`, for any local variable `s`.
- Named results, `new(T)` and `&T{...}` count as local variables, and so does a write through a pointer to one.
- Globals, pointer parameters and receivers, variables of an enclosing function, anything behind a nil pointer, a pointer field, a slice or a function result -> never reported.

- Created maps (`make` or a literal): entries read directly or through a struct entry's field (`ms["a"].M["k"] = 1`); `v, ok := m[k]` reads the same entry, so `v["x"] = 1` on an absent entry is reported like `m[k]["x"] = 1`.
- Stored anywhere, passed to a function, used in a func literal -> let go; entries unknown under any name from then on. Anywhere includes a location of a local variable, an entry of another created map, a composite literal.

- Each declaration or map creation starts the location at zero. A value parameter or receiver starts as its argument, so only the function's own stores can make it nil (`s.M = nil; s.M["k"] = 1` -> reported).
- A store to the location or to anything containing it replaces the value; a sibling store doesn't (`s.In.Other = 1` and `s.In = S{Other: 1}` leave `s.In.M` nil).
- `nil`, a zero value like `S{}`, and a literal omitting the field store nil.

- The variable's address, or that of a location containing the map, passed to a function, stored (a field of another local counts), converted or used in a func literal -> later reads of the map aren't reported.

- Reported only if the map is nil on every path from the declaration or creation to the read of the map value.

- A store in one iteration prevents a report for a read in a later one, except on paths that already went through the write itself.
- A write in a loop guarded by `if m[k] == nil { m[k] = ... }` -> not reported.
