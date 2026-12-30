Add a linter rule named `ban-dml-while-holding-lock`, enabled by default, that reports a data statement run inside a transaction while that transaction still holds a lock that blocks other sessions from reading or writing a table.

The blocking lock modes are `ACCESS EXCLUSIVE`, `EXCLUSIVE`, `SHARE ROW EXCLUSIVE` and `SHARE`. Every other mode is ignored by this rule, so `ALTER TABLE ... SET (fillfactor = 70)` never makes a later statement reportable.

A data statement is `UPDATE`, `DELETE` or `MERGE`. A data statement is also an `INSERT` whose source query reads a table, a `SELECT` or `SELECT INTO` with a `FROM` clause, a `TABLE` statement, and `CREATE TABLE ... AS` whose query reads a table. A query reads a table when it has a `FROM` clause or is a `TABLE` statement. A `UNION`, `INTERSECT` or `EXCEPT` reads a table when either side does. `INSERT ... VALUES` and a `SELECT` without `FROM` are not data statements. `WITH` clauses are not inspected.

A transaction starts at `BEGIN` or `START TRANSACTION`. With the assume-in-transaction setting, a transaction is already open at the start of the file. A `BEGIN` inside an open transaction changes nothing. `COMMIT`, `END`, `ROLLBACK`, `ABORT` and `PREPARE TRANSACTION` end the transaction and release every lock it holds. With `AND CHAIN`, a `COMMIT` or `ROLLBACK` then starts a new, empty transaction at once, even when no transaction was open; with `AND NO CHAIN` it does not. Statements outside a transaction are never reported.

Locks are tracked per table by unqualified name:

- `ALTER TABLE` locks its table in the strongest mode any of its actions needs, using the same modes the existing timeout rules report. A foreign key added with `ADD CONSTRAINT` or with `ADD COLUMN ... REFERENCES` also takes `SHARE ROW EXCLUSIVE` on the referenced table. `ATTACH PARTITION` and `DETACH PARTITION` also take `ACCESS EXCLUSIVE` on the partition.
- `CREATE INDEX` without `CONCURRENTLY` takes `SHARE` on its table.
- `LOCK` locks every listed table in the given mode, or `ACCESS EXCLUSIVE` when no mode is given.
- `TRUNCATE` and `DROP TABLE` take `ACCESS EXCLUSIVE` on every listed table. `CLUSTER` takes it on the named table in both the `CLUSTER table` form and the older `CLUSTER index ON table` form, and so does `REINDEX TABLE` without `CONCURRENTLY`.
- `REFRESH MATERIALIZED VIEW` takes `ACCESS EXCLUSIVE` on the view, or `EXCLUSIVE` with `CONCURRENTLY`.
- `CREATE TABLE` with a foreign key or a `REFERENCES` column takes `SHARE ROW EXCLUSIVE` on each referenced table. `CREATE TRIGGER` takes `SHARE ROW EXCLUSIVE` on its table.

A table created in the current transaction by `CREATE TABLE`, `CREATE TABLE ... AS` or `SELECT INTO` never counts, even when a later statement in that transaction locks it. A lock on any other table still counts, including a table referenced by a foreign key on the new table.

`ALTER TABLE ... RENAME TO` moves every lock held on that table, and its created status, to the new name. A table dropped by `DROP TABLE` keeps its locks, its created status and the name it had when dropped. After a rename or a drop, the old name refers to no table until a later statement creates a table under it or renames another table to it; that is a different table, with its own locks and created status.

`SAVEPOINT name` marks the current point of the transaction. `ROLLBACK TO SAVEPOINT name` releases every lock taken after that mark and forgets every table created after it. A lock taken before the mark stays held, even when the same table was locked again in a stronger mode after it. The savepoint itself survives `ROLLBACK TO`, but savepoints set after it are gone. `RELEASE SAVEPOINT name` removes that savepoint and every later one, and keeps all their locks. When several savepoints share a name, both commands use the most recent one. `ROLLBACK TO SAVEPOINT` also undoes every rename made after the mark, while renames made before it stay. A savepoint name that is not set has no effect.

The statement that takes a lock is never reported itself, and neither is a data statement that runs before the lock is taken. Each data statement produces at most one violation, reported on that statement. The violation names the strongest held blocking lock, ordered `ACCESS EXCLUSIVE`, `EXCLUSIVE`, `SHARE ROW EXCLUSIVE`, `SHARE`. When two held locks tie on strength, the earliest acquired one is named. The message contains the lock mode and the table's current unqualified name, each surrounded by backtick characters.

