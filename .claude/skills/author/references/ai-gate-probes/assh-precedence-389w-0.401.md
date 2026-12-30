`assh config build` writes `*.example.com` before `db.example.com`, and ssh keeps the first value it reads. Write each host block before the patterns that cover it; `GetHost` and the load-time wildcard merge follow the same order.

Written order (`assh config build`)
- One block per host key, alias and known host, each placed on its own.
- A block goes before every block whose pattern strictly covers its pattern.
- Next block written: among the unwritten blocks that strictly cover no unwritten block, the byte-wise smallest pattern. Equal patterns -> byte-wise smallest entry key first.
- Aliases are never inherited. The defaults' `Host *` block stays last.

`--expand`
- `assh config build` loads the known hosts before expanding; `assh config json` and `assh config list` don't.
- Each entry gets the values `GetHost` returns for its key, from the configured blocks, never from entries already expanded; an entry whose key pattern misses its own key, like `[a]bc`, still takes its own values first.
- Each entry keeps its own key, aliases and known hosts. Expanded values are final; one that expands to nothing stays empty.

Patterns
- Host keys and aliases are Go `path.Match` patterns. Host names never contain `/`.
- A covers B when every host name B matches is also matched by A; strictly when B doesn't cover A.
- A pattern that matches no host name neither covers nor is covered: `web[1-`, `[-a]`, `[b-a]`, ones that only match with a `/`.

`GetHost`
- Every block whose pattern matches the name, in written order; each field except the aliases gets the first non-empty value among them, an entry's own fields before inherited ones within its block.
- The defaults then fill whatever is still empty, and nothing else.
- An exact key isn't privileged: `GetHost("[a]bc")` skips the `[a]bc` entry.
- Aliases and `RawName` come from the entry owning the first matching block.
- An inherited name takes every host block matching it, merged the same way; none -> the matching templates.

Load-time merge
- Loading fills each entry's unset fields from every entry that strictly covers it: its key plus aliases, minus patterns that match no host name.
- Covering entries contribute in the written order of their key blocks, never of their alias or known-host blocks, and give only values configured on them, never ones they received.
