# A prompt that seeds a new chat

Use this when the user asks for a prompt that seeds a new chat. Do not create the chat unless the user
asks. If they ask (Claude Code: `create_session` refuses a prompt that opens with "/"), open it with "Please run the
author skill (invoked as /author) on <URL>, then the automode skill on its kh7 code in the same
session." and give it a stop gate before the first shipd push.

In chat, before the block (six lines at most): the two biggest risks with their evidence (claim state;
too easy or too hard), then the fit: size range, predicted Orion solves of 4, and the Orion lengths this
repository's case files recorded. Then: "Copy this block whole and send it as the first message of the
new chat."

The block does not restate the bar, the check order or the platform rules: the skills, `AGENTS.md` and
`CLAUDE.md` carry them. Nothing in it points at this session's scratchpad, which the new chat cannot read.

## Template

````text
```text
/author <issue URL>
(spec gap: /author https://github.com/<owner>/<repo>, then on the next line: Seed: spec gap - <standard and section>; the code admits it at <path:line>)

Run /author on this issue. When it hands off the kh7 code, run /automode on it in this same chat. Goal: approval in the fewest paid rounds. Follow AGENTS.md first: the initial SKILL.md read, tools/update-codex-skills, then handoff.md and shipd-watch on notebook branch problem/<slug>.

Context for /author. Research from a prior session on <date>. Verify every line in the clone; the feasibility gates still apply. The prior session's scratchpad does not travel: everything needed is below.

VERDICT: <as written | rescoped (<modes>)>. In: <what is kept>. Out: <what is dropped; each would be a separate ask>.

AVAILABILITY: <FREE | STALE_CLAIM_RISK>, checked <date> at HEAD <sha>.
- Thread: <each claim, go-ahead and last word, with author, role and date>.
- No work since: <fork compare result>; <is:pr author: and commenter: searches>; issue-linkage.sh: <result>; pr-overlap.sh (<terms>; <paths>): <result>; assignee: <none>; sidebar: <empty>.
- Prior and adjacent work: <#PR, date, what it changed, why it is not the core>.
- Re-run issue-linkage.sh and pr-overlap.sh, and re-read <adjacent PRs>, right before the first push. Never comment on the issue or contact anyone. Record this evidence in handoff.md.

GAP AT HEAD (verify the line numbers):
- <path:line>: <what the code does today>.

CONTRACT DRAFT (about <n> words; rewrite it in a maintainer's bug-report voice, behaviour only, no internal API names):
<text>

ORACLE (for the reference solution and the tests, not for the description):
- <reference function or spec section>: <rule, error code, edge>.

FOOTPRINT (<net LOC range>; <n> files in <k> packages):
| File | Change | Net LOC |
<generated files the pin needs edited by hand, if any>

HIDDEN TESTS (<test file path>; <runner>):
- Harness: <how a test reaches the entry point>; templates: <path:line>.
- First confirm the harness runs in the built image. If it does not, stop and tell me before writing the suite.
- Trap cases to keep (expand to 25-40 subtests; every subtest fails at the pin; tests call only API that exists at the pin):
  1. <trap, with the exact observable>
- Do not test: <edges outside the contract>.

CASE FILES FOR THIS REPOSITORY (read before Description.md, the Dockerfile and test.sh):
- automode/references/approved-<repo>-<N>.md for each approved case of this repository (README.md indexes them).
- handoff.md on the notebook branch of each approved draft that has no case file yet.
- author/references/<repo>.md, the recipe for this repository, where one exists.
Copy their Dockerfile and test.sh pattern. Apply each case's "what to do differently" list.

LEVERS:
- Too easy: <the one fair edge clause to add>.
- Too hard, cut in this order: <a cue phrase for the missed trap>; then <drop a subtest>; then <drop a rule family>.

RULES FOR THIS PROBLEM ONLY (the skills, AGENTS.md and CLAUDE.md carry the standing rules):
- <scope fences the skills do not carry, such as "TCP keeps today's behaviour.">
```
````

For a scheduling or preemption issue, give Author the two contending paths at the pin, a way to pause with work still queued, and what a reader sees when a changed or unchanged revision arrives under the normal polling defaults. [Apicurio #9944 example](../automode/references/approved-apicurio-9944.md)

For a GitOps history issue, include the [Apicurio #9925 case](../automode/references/approved-apicurio-9925.md) in CASE FILES. Identify which file supplies the client-visible field and one commit that should leave it unchanged.

For any Nushell issue, CASE FILES starts with `author/references/nushell.md` (the harness, the rows to write, what Verify Solution refuses), then `automode/references/approved-nushell-17282.md`. For new syntax, list in HIDDEN TESTS every place where the grammar has its own parser, and name which later stages still read a value that the feature replaces. For another Rust command-line program, name the same recipe for its test runner and process rules. If the feature changes what commands do with values, tables or cell paths, put `automode/references/approved-nushell-13632.md` second and point to section 8 of the recipe. Name the existing command or pinned behaviour that defines the right answer, the commands that have a loop of their own, and the kinds of value that can stay as they are.

For any Apicurio Registry issue, CASE FILES starts with `author/references/apicurio.md` (the harness, GitOps facts, order of work), then `automode/references/approved-apicurio-9932.md`, `approved-apicurio-9944.md` and `approved-apicurio-9925.md` for GitOps, or the case nearest to the feature. For anything that lists or counts groups or artifacts, use `approved-apicurio-4111.md`, and say in HIDDEN TESTS what happens to the implicit default group and to IDs that differ only in case. If a library could do the core of the ask, include the comparison table. [#9932 example](../author/references/apicurio.md#6-features-that-select-files)

For an InvokeAI download or install issue, include the [#7796 recovery case](../automode/references/approved-invokeai-7796.md) in CASE FILES and name the public operation that reproduces the proposed edge.

For gVisor counter issues, name the scope that owns each value and the public operation that changes that scope. [Approved ICMP example](../automode/references/approved-gvisor-628.md)

For a gVisor issue that a system call can show, name the implementations that refuse or ignore the option at the pin, and point Author to the [syscall harness](../author/references/gvisor.md#5a-the-syscall-harness-c-tests-in-a-real-sandbox). [Approved flags example](../automode/references/approved-gvisor-2601.md)

For a gVisor issue about processes or shared state, list each stage of the process's life with native Linux's answer, and mark which ones the prompt excludes. Word every exclusion as a plain fact about the workload. [Approved example](../automode/references/approved-gvisor-1967.md)

For xonsh, CASE FILES reads `author/references/xonsh.md` (the harness, the judge, the rows to write, the race in captured commands), then `automode/references/approved-xonsh-4020.md`. For another Python command-line program, name the same recipe for its test runner.

For any issue where the pin already gives the answer in another place, such as the same line outside the brackets, add to HIDDEN TESTS the legal forms that look like mistakes, each with the pin's real output: a separator at the end, two in a row, an empty part, and every way that two outputs can meet. [Approved example](../automode/references/approved-xonsh-4020.md#what-decided-the-grades)

For any issue that changes how something is declared or called, add a table to HIDDEN TESTS: the kinds of thing that share the changed code, the ways to call each, and for every pair whether it works, is refused as today, or is ruled out by a plain fact. Mark each exception the prompt makes and the call just outside it. [Approved example](../automode/references/approved-nushell-16358.md#what-decided-the-grades)

For pixi, CASE FILES reads `author/references/pixi.md` (seven harnesses, for edits of the file, for whole commands, for what is solved and locked, for how tasks run, for what a package is built with, for files that git has merged, and for something outside the manifest that counts as if it stood there, and the rows to write), then `automode/references/approved-pixi-5406.md`, `approved-pixi-6756.md`, `approved-pixi-4569.md`, `approved-pixi-3835.md`, `approved-pixi-6940.md`, `approved-pixi-6957.md` and `approved-pixi-3556.md`. For another Rust workspace, or any program whose commands edit a file that the user wrote, name the same recipe for its probe and its four lists.

For any issue that touches existing commands, run each of them on the pin with awkward input and add two lists to HIDDEN TESTS: what is already broken without the new feature, each with the plain fact that rules it out, and what the program cleans up, drops or resets today beside something the feature must keep. The second list is where Orion fails. [Approved example](../automode/references/approved-pixi-5406.md#what-decided-the-grades)

For any issue that renames something, gives it a second name or merges two of it, add to HIDDEN TESTS what is stored under the old name, with the state before and the wanted state after: both names stored, only the old one stored, and newer versions published in between. Tell Author that the number of commands is no difficulty. [Approved example](../automode/references/approved-pixi-6756.md#what-decided-the-grades)

For any issue where the program has to ignore, hide or replace something for one computation and show the original afterwards, add to HIDDEN TESTS the place where a stored version and a fresh one share a key, with the three steps that bring them together: store, change the source under the same name, make the program compute again. Name the simple restore by that key as the first wrong design, and name the general promise in the prompt that covers it. [Approved example](../automode/references/approved-pixi-4569.md#what-decided-the-grades)

For any issue whose feature reads a file or a format with many keys, add the list of all of them to HIDDEN TESTS, taken from the schema, and mark for each whether it can change the answer, is refused as today, or is ruled out by a plain fact. Conditions, limits that come from a third package and things built on each other belong on it. Tell Author that the generator has to write every one. For any issue where a default answer has to be found first and thrown away afterwards, list what that first answer produces, and name "clear only what is in the table at hand" as the first wrong design. [Approved example](../automode/references/approved-pixi-6940.md#do-this-next-time)

For any issue that makes something live which a command does once today (import, convert, init, export), name that command as the judge, with the line that runs it on the pin. Add two lists to HIDDEN TESTS. The first has every way to write one line of the input (capital letters, brackets, a URL, a prefix, quotes), each kept with a row or ruled out in the first prompt with a plain fact. The second crosses the commands that edit the file with their options and with "nothing to do", after the outside file has changed. Tell Author to run every solution on projects without the feature as well. [Approved example](../automode/references/approved-pixi-3556.md#do-this-next-time)

For any issue in which two sides meet (branches, callers, files, two runs) or another program has changed the input, add a table to HIDDEN TESTS: the verbs add, change, remove and rename across, every noun of the file down, and for each field what must come out or the plain fact that rules it out. Say which real tool makes the input, how often it damages a line without marking it, and that the judge is a clean result compared field by field. Name "trust every entry that can be parsed" as the first wrong design. [Approved example](../automode/references/approved-pixi-6957.md#do-this-next-time)

For any issue whose new value or setting ends up in something that is kept (a cache, a hash, a fingerprint, a "nothing to do" check), add three files to HIDDEN TESTS: one without the new feature, one that has it and does not use it, and one that uses it. For each, say what must still be skipped and what must run again, and let the untouched program answer the first two. Name "put everything nearby into the key" as the first wrong design. For any new option, add the ways its command can end without doing the main work, each with a wrong value. [Approved example](../automode/references/approved-pixi-3835.md#what-decided-the-grades)

For Redocly CLI, CASE FILES reads `author/references/redocly.md` (the harness, three comparisons with the pin, the rows to write), then `automode/references/approved-redocly-970.md`. For another TypeScript monorepo with a command line, name the same recipe for its trees and its runner.

For Prefect, CASE FILES reads `author/references/prefect.md` (the harness, the grid that the count judges, the rows to write), then `automode/references/approved-prefect-18715.md`. For another server that hands something out and takes it back, name the same recipe for its grid.

For any issue about something that is held and given back (a slot, a lease, a lock, a session, a quota), add three lists to HIDDEN TESTS: the states that hold it, the ways to lose it, and the endings, single and in bulk, with a restart in between. Tell Author to generate every combination before the first upload, and name the rare states that the prompt should leave out. [Approved example](../automode/references/approved-prefect-18715.md#do-this-next-time)

For Miller, CASE FILES reads `author/references/miller.md` (the harness, the judge, the cost check, the rows to write), then `automode/references/approved-miller-1188.md`. For another Go command-line program, name the same recipe for its runner, its judge and the line scan.

For any issue where one setting for the run becomes one for each input or item, add two lists to HIDDEN TESTS: every place in the pin that keeps items and lets them go later, with the function that gives a new item its state, and every option that changes the same setting by a side door. Say for each option whether it is tested or left out by a plain fact. [Approved example](../automode/references/approved-miller-1188.md#what-decided-the-grades)

For any issue whose rule is "the same as doing X once for each", or that lets one value become a list, add two lists to HIDDEN TESTS: every command, option and input of X that is to stay out, each run once on the pin, and every value that today modifies the setting without replacing it (a severity, a flag, one key, `null`), to be laid over the new shape from every place where a setting can come from. The first list saves Trial QA rounds. The second is where Orion fails. [Approved example](../automode/references/approved-redocly-970.md#what-decided-the-grades)

For any issue that hands settings or state from one object to another (accept, fork, clone, copy, restore, template), add three lists to HIDDEN TESTS: the moments at which the source can still change before the copy is made, the values that only the source may hold, and the neighbours that are handed on already. Tell Author to let the real system fill in the whole table before the first upload. If the user leaves a part out, write it into the first prompt as a plain fact, and say how you checked the reason. [Approved example](../automode/references/approved-gvisor-1095.md#do-this-next-time)

For any issue that says "as on Linux" or names another system, add a table to HIDDEN TESTS: each hard rule, the function in the real system that decides it, and how a solver can learn it (run it, read it, or be led to it by a fact in the prompt). Write the leading facts into the first draft of the prompt. [Approved example](../automode/references/approved-gvisor-13176.md#what-decided-the-grades)

For gVisor, CASE FILES reads `automode/references/approved-gvisor-13176.md`, `approved-gvisor-1967.md`, `approved-gvisor-2601.md`, `approved-gvisor-628.md`, `approved-gvisor-3828.md`, `approved-gvisor-13450.md`, `approved-gvisor-2746.md`,
`approved-gvisor-5270.md`, `approved-gvisor-13688.md` and `approved-gvisor-3525.md`, plus `author/references/gvisor.md` (the recipe:
Dockerfile, `gvisor-go` wrapper, `test.sh` skeleton, gate table).

## Worked example: gVisor #13450 (11 Dec 2026)

The prompt given on 11 Dec 2026 for gVisor #13450 is the worked instance. Its block ran 2,073 words, and
189 of them were a PLATFORM RULES section that restated rules the skills carry. A further section restated
general lessons from the approved gVisor cases, which the case files carry. The version below keeps that
prompt's problem-specific lines in the template's fields and drops both sections. #13450 was built and
accepted as final on 16 Dec 2026 at Orion 0/4, Vega 1/3 ([case](../automode/references/approved-gvisor-13450.md)).

Before the block, in chat:

```text
Two risks to know before you paste this.
1. The claim is stale, but a maintainer approved it: on 23 Jul 2026 relkochta (the issue's author and a gVisor Member) told clingfei "feel free to work on it!". Since then: no PR, no branch, and clingfei's fork matches upstream.
2. This is harder than the last gVisor approvals: 8-10 files in 6-7 packages, and some Linux behaviour can't be worked out from the description alone. Too easy: low risk. Too hard: moderate.
Fit: 330-480 net LOC (inside the user's 300-500 band); Orion 1 of 4 predicted (range 0-2); Orion runs on the four approved gVisor cases ran 1.45M (#13688's first cohort) to 4.63M (#2746), so the solve rate is the risk, not the 256K floor.
Copy this block whole and send it as the first message of the new chat.
```

The block:

```text
/author https://github.com/gvisor/gvisor/issues/13450

Run /author on this issue. When it hands off the kh7 code, run /automode on it in this same chat. Goal: approval in the fewest paid rounds. Follow AGENTS.md first: the initial SKILL.md read, tools/update-codex-skills, then handoff.md and shipd-watch on notebook branch problem/gvisor-13450.

Context for /author. Research from a prior session on 11 Dec 2026. Verify every line in the clone; the feasibility gates still apply. The prior session's scratchpad does not travel: everything needed is below.

VERDICT: rescoped (narrow + expand). In: tmpfs, devpts and the filesystem's own read-only state. Out: proc hidepid/gid/subset, overlay, cgroup, mqueue; each would be a separate ask.

AVAILABILITY: STALE_CLAIM_RISK, checked 11 Dec 2026 at HEAD a1f3046b4.
- Thread: on 2026-07-23 relkochta (the issue's author, a Member) told clingfei "feel free to work on it!"; clingfei replied "Thanks. I will have a try." on 2026-07-24. No comment since, about 4.5 months.
- No work since: compare gvisor:master...clingfei:gvisor:master says "There isn't anything to compare"; is:pr author:clingfei and commenter:clingfei show 0 PRs and only #13450 itself; issue-linkage.sh found no closing PR or branch among 15787 PR heads and 105 branches; pr-overlap.sh (4 terms, 2 paths) found no unmerged PR or branch implementing filesystem reconfiguration; assignee: none; sidebar: "No branches or pull requests".
- Prior and adjacent work: #13451 made FSCONFIG_CMD_RECONFIGURE a silent no-op; #9481 (2023) handles flags only; #14363 fixed a mountinfo race; tamird #15157 (merged 2026-10-02) changes tests only (test/syscalls/linux/mount_fd.cc, TODO 13450). None passes data to a filesystem. Open PRs #18272 (mount_setattr, changes requested) and #18046 (MS_UNBINDABLE, approved) touch vfs/mount.go and sys_mount.go; #18397, #17789, #18220 and #18444 also touch vfs/mount.go. An internal TODO b/513024543 (parse fs options at fsconfig time) may overlap with work inside Google.
- Re-run issue-linkage.sh and pr-overlap.sh, and re-read #18272 and #18046, right before the first push. Never comment on the issue or contact anyone. Record this evidence in handoff.md.

GAP AT HEAD (verify the line numbers):
- sys_mount.go:84-106 copies data into opts.GetFilesystemOptions.Data, but RemountAt ignores it. MS_REMOUNT|MS_BIND and plain MS_REMOUNT take the same path. NoATime is cleared when no atime flag is given.
- vfs/mount.go:912-934 RemountAt only calls setMountOptions (:226-232). There is no read-only state on the filesystem (superblock): CheckBeginWrite (:1817) and the setReadOnlyLocked EBUSY (:1844) work per mount; superBlockOpts (:2158) prints the mount's ro; MountFlags (:235) feeds statfs.
- fsconfigfd.go:192-201: reconfParamsContext holds no filesystem reference. SetParam (:274-281) discards params. DoCmdReconfigure (:346-370) is a no-op; TODOs sit at :281 and :367.
- tmpfs fields that can't change today: mopts, huge, maxSizeInPages, maxInodes. Option parsing is inline in GetFilesystem (tmpfs.go:285-397), and there are two different "unlimited" values. devpts parsing is inline (devpts.go:84-147), and MountOptions returns "".

CONTRACT DRAFT (about 190 words; rewrite it in a maintainer's bug-report voice, behaviour only, no internal API names):
gVisor's MS_REMOUNT only changes per-mount flags. The data string never reaches the filesystem, and FSCONFIG_CMD_RECONFIGURE succeeds without doing anything.
Make remounting reconfigure the filesystem itself, as Linux does. A plain MS_REMOUNT and FSCONFIG_CMD_RECONFIGURE should apply new options to tmpfs and devpts. The options each accepts, what an omitted option means, and the errors returned should all follow Linux's tmpfs and devpts reconfiguration. Other filesystems keep ignoring remount data.
Both calls also control the filesystem's own read-only state, which Linux keeps separate from a mount's MS_RDONLY: it applies to every mount of the filesystem, bind mounts included; statfs reports it, and /proc/[pid]/mounts and mountinfo show it separately from the mount's own flags; it cannot be set while any mount has a file open for writing.
A reconfiguration that fails leaves both the options and the read-only state as they were. MS_REMOUNT|MS_BIND changes only the mount. A remount that names no atime flag keeps the current one. An fsconfig context stays usable after a successful reconfiguration, and changes the read-only state only when "ro" or "rw" is given. mountinfo shows the current options.

ORACLE (for the reference solution and the tests, not for the description):
- path_mount: MS_REMOUNT|MS_BIND goes to do_reconfigure_mnt (mount flags only, data ignored); a plain remount goes to do_remount, which sets both SB_RDONLY and MNT_READONLY; with no atime flag the atime is kept.
- reconfigure_super: rw to ro calls sb_prepare_remount_readonly, EBUSY if any mount of the superblock has a writer (bind mounts count), before the filesystem hook; the old state is restored if the hook fails.
- mountinfo field 6 shows the mount's state, field 11 the superblock's; statfs ST_RDONLY and /proc/mounts show either; a write through a bind mount of a read-only superblock gets EROFS.
- fsconfig: CMD_RECONFIGURE needs the RECONF_PARAMS phase, else EBUSY; an error moves the context to FAILED and later calls get EBUSY; success resets the context; the sb_flags_mask starts empty, so ro and rw are tri-state.
- tmpfs: size and nr_inodes may grow or shrink, EINVAL when limiting an unlimited filesystem or going below current use; mode, uid and gid are parsed and ignored; disabling noswap, quota changes and unknown keys give EINVAL.
- devpts: omitted options go back to their defaults (mode 0600, ptmxmode 0000); ptmx gets its new mode at once; existing pts nodes keep theirs; max=0 or an out-of-range max gives EINVAL.

FOOTPRINT (330-480 net LOC; a git count shows 450-600 because about 150 parser lines move; 8-10 files in 6-7 packages):
| File | Change | Net LOC |
| sys_mount.go | split bind from plain remount; keep atime | 15-20 |
| vfs/options.go | reconfigure options | 15-20 |
| vfs/filesystem.go | RO bit plus writer count; optional reconfigure interface | 25-35 |
| vfs/mount.go | begin/commit/cancel RO with EBUSY; rollback; RemountAt split; statfs and /proc/mounts read the filesystem's RO | 100-130 |
| vfs/permissions.go | access W_OK returns EROFS | 2-4 |
| fsconfigfd.go | filesystem ref, params, tri-state ro, FAILED and reset | 60-80 |
| tmpfs (tmpfs.go, filesystem.go, regular_file.go) | lift the parser out; atomic limits; one unlimited value; Reconfigure; MountOptions from live state | 110-150 |
| devpts.go | lift the parser out; reset-to-defaults Reconfigure; live ptmx; MountOptions | 50-70 |
| kernfs inode_impl_util.go | SetPerms for ptmx | 8-10 |
On the synthesized go branch, the *_state_autogen.go files need hand edits if a savable field is removed or renamed.

HIDDEN TESTS (pkg/sentry/syscalls/linux/sys_mount_test.go, package linux; plain go test on the go branch):
- Harness: testutil.Boot (ptrace platform); register devpts with AllowUserMount; testutil.CreateTask; user strings through MMap'd memory with CopyOutBytes (kernel_restore_test.go:193-204); call linux.Mount, FSOpen, FSConfig and FSMount through arch.SyscallArguments; observe with StatFSAt, GenerateProcMountInfo, GenerateProcMounts, OpenAt (EROFS) and StatAt on ptmx and pts. Templates: sys_socket_test.go, proc/tasks_test.go, devpts_test.go:144.
- First confirm that Boot with ptrace runs in the built image under the platform runner. If it does not, stop and tell me before writing the suite.
- Mount tmpfs with explicit size= and nr_inodes=: usage.MaximumTotalMemoryBytes can be 0 in tests, which means unlimited.
- Trap cases to keep (expand to 25-40 subtests; every subtest fails at the pin; tests call only API that exists at the pin):
  1. Bind mount B of A; a plain remount of A to ro. B gets EROFS and ST_RDONLY, B's field 6 still says rw, and its super options say ro. A remount back to rw makes B writable again.
  2. A write fd open on B makes "remount A ro" return EBUSY, and a size change in the same call is not applied.
  3. fsconfig nr_inodes=12345 plus ro, then RECONFIGURE: both are set. A second RECONFIGURE without ro or rw keeps it read-only. "rw" clears it. A failed RECONFIGURE makes the next call return EBUSY.
  4. devpts with mode=620,ptmxmode=666, then a remount with "ptmxmode=600": ptmx is 0600 at once, the old replica keeps 0620, and a new replica gets the defaults.
  5. MS_REMOUNT|MS_BIND|MS_RDONLY with data "size=bogus" succeeds and changes only that mount.
  6. tmpfs shrink below current use gives EINVAL and f_blocks is unchanged; size=0 to size=1M gives EINVAL; mode=0700 succeeds and the root mode is unchanged.
  7. Noatime is kept across a remount with no atime flag.
  Cases 5 and 6's mode=0700 pass at the pin as written: fold each into a subtest that also asserts new behaviour.
- Do not test: s_remove_count, inode32/64, quota, overlay, the exact mountinfo format beyond the values the contract fixes, or concurrency.

CASE FILES FOR THIS REPOSITORY (read before Description.md, the Dockerfile and test.sh):
- automode/references/approved-gvisor-13176.md, approved-gvisor-1967.md, approved-gvisor-2601.md, approved-gvisor-628.md, approved-gvisor-3828.md, approved-gvisor-13450.md, approved-gvisor-2746.md, approved-gvisor-5270.md, approved-gvisor-13688.md and approved-gvisor-3525.md (README.md indexes them).
- author/references/gvisor.md (the recipe: Dockerfile, gvisor-go wrapper, test.sh skeleton, gate table).
Copy their Dockerfile and test.sh pattern. Apply each case's "what to do differently" list.

LEVERS:
- Too easy: one fair edge clause, checked first by a blind fairness panel (at least 5 of 6 FAIR) and the Task Prompt Quality lenses (the #13688 rescue that took Orion from 4/4 to 0/4).
- Too hard, cut in this order: a cue phrase for the trap the local solver missed; then drop the case-2 atomicity subtest; then drop devpts from both the contract and the tests.

RULES FOR THIS PROBLEM ONLY (the skills, AGENTS.md and CLAUDE.md carry the standing rules):
- Pin the base at current HEAD (the research used a1f3046b4).
- Other filesystems keep ignoring remount data.
- solution.patch also updates the TODO(13450) expectation in mount_fd.cc. Do not assert gVisor quirks that a TODO expects to change.
- A solver will likely add its own sys_mount_test.go: test.sh overlays the hidden test files and neutralises any _test.go a solver writes in those packages.
```
