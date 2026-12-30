Add TAP 3 multi-role delegations to the metadata API and `Updater.get_targetinfo()`: one entry names several roles; a target it covers is trusted only when enough agree.

Metadata
- multi-role delegation: entry with a `roleinfo` list of `{rolename, keyids, threshold}` and an integer `min_roles_in_agreement` in place of `keyids`/`threshold`; `name`, `terminating`, `paths`/`path_hash_prefixes` as usual; member keys in `delegations.keys`
- no `roleinfo`: single-role as before, unknown fields round-trip
- `from_dict()`/`from_bytes()` accept it; `to_dict()` returns the parsed dict unchanged, unrecognized fields included
- `DeserializationError`: `keyids`/`threshold` on the entry; empty `roleinfo`; a role twice; `min_roles_in_agreement` not an int in 1..len (bool isn't); member name empty or top-level; reused entry name; member named like an entry
- a role name recurring in the delegator keeps one keyids+threshold

API
- `Targets.get_delegated_role()` on a member name: that member's `keyids`/`threshold`, which verify its metadata
- `verify_delegate()`, `add_key()`, `revoke_key()` take member names; the last two touch every occurrence; a revoked key leaves `delegations.keys` only when unlisted
- the entry's `name` isn't a role name: `ValueError` from those four, absent from role-name listings

Lookup
- paths match -> every member loaded and verified before any result, even if earlier ones already agree; missing from snapshot or unverifiable -> `RepositoryError`
- a member's answer = what a preorder search from it finds; nothing found, no answer
- delegations inside that search work as anywhere; a terminating one stops only that member's backtracking, other members are still searched

Budget
- every search (the lookup's, each member's) skips only roles it visited
- `UpdaterConfig.max_delegations` limits the whole lookup: each delegated-role visit counts once (member visits, repeats across searches), not the top-level targets role; over the limit -> `None`
- nesting otherwise unlimited: 1,500 nested multi-role delegations resolve (default recursion limit) when `max_delegations` allows

Answers agree when `length` and `hashes` are equal; `custom` doesn't matter.

- Members are one signer group when their `keyids` overlap, directly or through other members.
- An answer qualifies once the agreeing members (its own included) span at least `min_roles_in_agreement` signer groups; the earliest qualifying answer in `roleinfo` order wins.
- No qualifying answer: a non-terminating delegation is passed over; a terminating one ends the lookup: `None` when no member answered, `RoleDisagreementError` (a new `RepositoryError` in `tuf.api.exceptions`) when at least one did.
- A multi-role delegation reached again inside its own members' searches, directly or through further member searches, counts as all members answering nothing.
