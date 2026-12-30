# The shipd CLI — what the drivers run, and what was read off it (2026-11-21)

The platform's command line since 21 Nov 2026 is **`shipd`**, npm `@shipd-ai/cli` (v0.4.0, published
that morning). The old `olympus` CLI (`@shipd-ai/olympus-cli`) is gone from npm and its tokens are
refused; nothing in these skills calls it any more. This file is the record of the new CLI as it was
read that day, with the user's token, read-only: every command's `--help`, its `--json` output on a
draft and on an accepted problem, and the package source. Nothing here was learned by firing a
trigger, pushing or submitting.

The user's rule (2026-11-21): **the CLI, mainly and by default; the browser only as a fallback, when
they say so.** The workflow, the gates and the checks are the ones the browser path ran
(`references/web-map.md`); only the transport changed.

## 1. Install and sign-in

```bash
npm install -g @shipd-ai/cli     # the binary is `shipd`
shipd login                      # a browser sign-in, or `shipd login --token <jwt>` with the token the site hands out
shipd whoami                     # who, which edition (author), when the token expires
shipd update                     # a newer CLI; the quest refuses a CLI older than its minCliVersion
```

**7 Dec 2026 (again 8 Dec): the quest wants CLI 0.4.3 and its version on every call.** It refused calls without it
("Update the Shipd CLI to 0.4.3"). CLI 0.4.3 adds `cliVersion` to every call itself. The adapter's direct
calls (the balance, the re-eval offer, a check's log, and the re-eval trigger) go past the CLI, so `direct()` in
`scripts/shipd-cli.mjs` makes a call refused this way once more with the installed CLI's version from
`shipd version`, and sends it on every later call of that process. A refusal starts nothing; in a re-eval the
offer and balance reads go first, so the trigger itself goes out once, already carrying the version. When
`shipd version` cannot be read, the call is not made again and the error says so. The same refusal again means the installed CLI is older
than the quest wants: tell the user (`npm install -g @shipd-ai/cli` updates it). Offline tests: `s_direct` in
`scripts/tests/cli.sh` ([gVisor #13688](approved-gvisor-13688.md#9-platform-and-harness-notes)).

**Every session is signed in beforehand** (the user's order, 2026-11-21). The author token lives in
the cloud environment's variables as `SHIPD_TOKEN` - the user puts it there and replaces it every 7
days - and two things sign the CLI in from it:

```bash
# the environment's setup script (runs before the session)
npm install -g @shipd-ai/cli
SHIPD="$(npm prefix -g)/bin/shipd"     # by its full path: the environment may also carry a browser helper named shipd
if [ -n "${SHIPD_TOKEN:-}" ]; then "$SHIPD" login --token "$SHIPD_TOKEN" >/dev/null 2>&1 || echo "shipd: the token in SHIPD_TOKEN was not accepted (expired?)"; fi
"$SHIPD" whoami || true
```

```bash
"$OLY" setup    # the first command of every session: the same, from inside (install when missing, sign in from
                # SHIPD_TOKEN when not signed in or when the environment's token is newer), then the sign-in line
```

The CLI has no environment variable of its own for the token: `login --token` is how it gets there.
`setup` never prints the token; it warns inside two days of the expiry, and with no `SHIPD_TOKEN` and
no sign-in it exits 1 with exactly that.

- The author token lasts **7 days**. It lives in `~/.shipd/credentials.json` (`{token, expiresAt}`,
  mode 0600); `SHIPD_HOME` moves the directory. `~/.shipd/config-olympus.json` caches the quest's
  backend address and the minimum CLI version.
- **The token is the user's.** `setup` uses the one they put in `SHIPD_TOKEN`; nothing else supplies
  one. A CLI that `setup` could not install or sign in is an error to report, never a reason to
  switch to the browser. Never put a token on a command line yourself, and never print one.
- **The balance is the account's, not the session's.** Several sessions can work on the same account at once, and each spends from the same balance (and it drips): a difference between two reads is evidence, not proof, of what one trigger cost.
- Exit codes: `0` done, `1` the quest refused or the command failed, `2` usage or sign-in, `3`
  cancelled. `SHIPD_NO_UPDATE_CHECK=1` skips the version check (the drivers set it).
- **Two programs are called `shipd`.** The cloud environments also carry a browser helper at
  `/opt/shipd/shipd` (`shipd start | js | login | code | stop`, the website fallback). The drivers
  tell them apart: the CLI is the one whose real path lies in `@shipd-ai/cli` (or that answers
  `shipd version` with a bare version number). `SHIPD_CLI=/path/to/shipd` points at an unusual
  install; `SHIPD_BIN` is the browser helper's override. Typing `shipd ...` by hand in a cloud shell
  may reach either one: go through `olympus.sh`, or call the CLI by its full path
  (`"$OLY" source` prints it).

## 2. The commands

| Group | Commands |
| --- | --- |
| account | `shipd login [--token <jwt>]`, `logout`, `whoami [--json]`, `quests`, `update`, `version` |
| problems | `list [--status S] [--limit N]`, `view <id>`, `versions <id>`, `create [-d dir] [--title --language --category --difficulty --repo --commit --issue --estimated-loc --description-file --dockerfile-file --test-patch-file --solution-patch-file --hint-file ...]`, `pull <id> [-d dir]`, `push <id> [the same file flags] [--clear]`, `submit <id> [--as olympus\|mars] [-y]` |
| image | `build <id>`, `status <id>`, `cancel <id>` |
| checks | `view <id>`, `run-prechecks <id>`, `run-scope-gate <id>`, `run-check <id> --check <key>`, `run-all <id>`, `run-trial-qa <id>`, `wait <id> [--interval s] [--timeout min]` |
| runs | `presets <id>`, `start <id> (--preset quick\|full \| --mix "<Solver>[:<n>][/<Evaluator>],...") [--hinted] [--batch-name N]`, `list <id>`, `download <id> (--run <runId> \| --all) [--artifact k1,k2 \| --all-artifacts] -d <dir>`, `cancel <id> --run <runId>` |

Every reading command takes `--json`; every spending command takes `--use-general-tokens`. The check
keys `run-check` accepts are the seven of the board: `verifyTests`, `verifySolution`,
`verifyFlakiness`, `descriptionQuality`, `solutionQuality`, `rewardHacking`, `verifyFairness`. The
artifact keys of a run: `trajectory`, `workspaceDiff`, `solutionPatch`, `testLog`,
`junitBaselineXml`, `junitNewXml`, `evalResult`.

**Never used by these skills, whatever the state:** `checks run-all` and `runs start --preset`
(they fire several things at once, past the step locks and the plan; the `full` preset still buys 4
Nova runs, which are not judged), `runs cancel` and `image cancel` (runs are never cancelled),
`push --clear`, and `problems submit` without the user's own word.

## 3. What `olympus.sh` runs for each of its commands

`olympus.sh` and `prechecks.mjs` keep their commands, their output and their rules. Underneath,
`scripts/shipd-cli.mjs` answers the old CLI's words with the new CLI's commands and prints the JSON
the board readers already parse.

| `olympus.sh` | the CLI underneath |
| --- | --- |
| every read (`status`, `next`, `tick`, `gate`, `intake`, `readiness`, `prechecks`, `findings`, `wait`, `criteria`, `rollouts`, `report`, `sync`, `confirm` ...) | `shipd checks view <id> --json`, `shipd image status <id> --json`, `shipd runs list <id> --json`, `shipd problems view <id> --json`, `shipd problems pull <id> --json` |
| `prechecks-run` | `shipd checks run-prechecks <id>` (it returns with the results) |
| `scopegate-run` | `shipd checks run-scope-gate <id>` |
| `build-run` | `shipd image build <id>` |
| `run-one <id> <key>`, `run-phase <id> <n>` | `shipd checks run-check <id> --check <key>`, one call per key, only for rows the plan marks RUN |
| `rollouts-run` | `shipd runs start <id> --mix "Orion:1/Orion" --batch-name <name>` (always a mix by codename) |
| `trialqa-run` | `shipd checks run-trial-qa <id>` |
| `reeval`, `reeval-run` | no CLI command: asked of the quest directly with the CLI's own token (section 5) |
| `push` | `shipd problems push <id> --description-file F --test-patch-file F --solution-patch-file F [--dockerfile-file F]`, then `shipd problems pull <id> --json` and a sha256 comparison of all four fields |
| `platform problems create ...` | `shipd problems create --title ... --repo ... --commit ... --language ... --category ... --difficulty ... --estimated-loc ...` |
| `submit` (the user's word) | `shipd problems submit <id> --yes`, after every gate of `submit` |
| `newversion` | none: a new version is created on the page; tell the user why one is needed |
| a run's artifact (`seqsplit`, `closest`, `failmap`, `replay`) | `shipd runs download <id> --run <runId> --artifact <key> -d <tmp>` |
| a check's log (`findings`, `logs`) | no CLI command: the quest hands the log's address to the CLI's token (section 5) |
| `tokens` | the balance and the quest's prices, asked of the quest directly (section 5) |

**The locks and the gates are the drivers', as before, and they run before the CLI is called**: the
probe rule (a completed, PASS, not-stale row is never re-fired), failing-first, the three step locks
(`--force` never lifts one), the rollout gate, the pregate, the Trial QA gate. The quest has its own
gates too and refuses what they block; a refusal costs nothing and is reported as a refusal.

## 4. A trigger, a push: the evidence

**A trigger prints three lines**, the same evidence the browser path printed:

```
cli check descriptionQuality: pre-read  balance 1369  expected cost 4
cli check descriptionQuality: ran `shipd checks run-check <id> --check descriptionQuality --json` -> the quest accepted it
cli check descriptionQuality: STARTED - post-read  (balance 1369 -> 1365, spent 4)
```

| it says | what happened | do |
| --- | --- | --- |
| `STARTED - post-read (balance a -> b, spent x)` | fired and charged | copy the three lines into the turn's report |
| `... ; the expected price was N` | fired; the balance did not move by the price this skill expected (a free retry, a discount, a price change - or another session spending from the same account, or a drip, between the two reads) | say both numbers in the report |
| `NOT started - <the quest's words>` | the quest refused in its own words AND the balance, read before and after, did not move - or the CLI stopped before asking (exit 2: usage, sign-in). Said only on that evidence | read `tick`: it names what opens the step, or tell the user to run `shipd login` |
| `UNKNOWN - ... Treat it as fired` | everything else. The CLI exits 1 for a refusal by the quest and for a call cut off after the quest took the job alike, so a failed call is a refusal only on the evidence above: a transport error, an unreadable balance, general tokens (the balance read is the other pool) or a balance that moved are all "not known" | **do not fire it again.** `status` says whether it started; then `tokens`, then tell the user |
| `balance not readable` | the quest did not hand the balance over; the trigger still ran | the CLI's own answer is the evidence; say that the spend was not measured |
| `refused: the last push to <id> did NOT round-trip` | a push stopped before it verified | fix the push first (below) |
| `another trigger or push on <id>` | one trigger or push runs on a problem at a time | let the other finish |

**A push never trusts the success message.** `shipd problems push` is followed by a pull, and all
four fields - Task Prompt, Dockerfile, Test Patch, Solution Patch - are compared by sha256 with the
local files (a field that is not pushed is compared with what the platform held before). The table
is printed. Four `yes`: done. **Any `*** NO ***` or `STOP`: stop.** The result is recorded as "not
verified" before the first byte is sent, so a push that dies half way blocks every trigger on that
problem like one that mismatched, until a push verifies - and after a push that did not verify,
only a push that compares all four fields with local files clears the block (a field that is not
given is compared with itself, which proves nothing). Refused before anything is sent: a file
that is empty or not valid UTF-8, and a Dockerfile that differs from the platform's while it is not
being pushed (`--with-dockerfile`, on the user's word, pushes it).

## 5. What the CLI has no command for

| Missing | What the drivers do |
| --- | --- |
| a new version | nothing: it is created on the page. `newversion` says so and stops |
| a submission being verified | `shipd problems submit` can answer "verification started - not submitted yet" (the quest rebuilds and re-checks before it submits; the page says 10 to 40 minutes, and it submits by itself when that passes). `submit` says so, `gate` reads `SUBMIT (verifying)`, `tick` does not name submit, a second `submit` sends nothing, no trigger is fired and nothing is pushed meanwhile: an edit cancels the pending submission. The record's statuses are the CLI's own (`verifying`, `submitted`, `failed`, `voided`, `errored`): `failed` = the verification failed, with its summary - a HOLD until the draft is edited (the fix is a push); `errored` = it could not complete (infrastructure) - a HOLD, and submitting again retries it on the user's word; `voided` = the draft was edited meanwhile - a draft again, judged as it stands |
| an option nobody defined, or given twice | every command that fires or writes takes its own options and nothing else: an unknown option, a stray word after the id, or the same option twice stops it with nothing sent (`run-phase`, `dupscan`, `submit`, `prechecks-run`, `scopegate-run`, `build-run`, `runs-run`, `check-run`, `problems edit`) |
| a dry or read-only session | `OLYMPUS_READONLY` and `OLYMPUS_WEB_DRY` are ON when set to anything but `0`, `false`, `no` or `off` - one rule in all four scripts, on both paths |
| the re-eval offer and the re-eval itself | the offer is read from the quest with the CLI's token (`reEvalRuns.getReEvalOffer`: it answered on 2026-11-21). Firing one is asked the same way; it has not been fired through this path yet, so the first time is done with the user watching. If the quest refuses the token: the page's Re-eval button (the user's click), or the browser fallback on their word |
| the token balance | read from the quest (`contributorTokens.getBalance`: it answered). The spend **ledger** and the tier table come back empty for this token: `tokens` prints the balance and the prices, and the local `fp/token-log.tsv` is the ledger |
| a check's logs | the log's address is asked of the quest (`artifactProxy.fetchArtifact` with the check's job id: build log and test log both came back) |
| the quest's prices and switches | `questConfig.getConfig` (it answered) |
| precheck times | the CLI prints each stage's status and whether it is stale, with no time. A stage's age reads "?" unless this machine fired the run |

These direct reads use the CLI's own package and the CLI's own stored token, go only to the quest's
own backend, and are reads (or, for the re-eval, the same action the page's button sends). If the
quest stops answering one of them, that command says so; nothing falls back by itself.

## 6. The JSON, where it differs from the old CLI's

`shipd-cli.mjs` converts; these are the differences it absorbs, for whoever reads the raw output:

- `checks view --json` is `{version, prechecks, scopeGate, dynamicChecks, trialQa, readiness}`.
  `prechecks` is an object keyed by stage (`github_setup`, `problem_and_tests`,
  `plagiarism_review`, `dockerfile`, `solution_patch`), each `{id, name, status, stale, checks}`
  with statuses in capitals (`PASS`) and check rows keyed `id` / `description`. The drivers read a
  list of `{stageId, status (lower-case), checks: [{key, name, ...}]}`.
- `image status --json` is `{version, image, build, gate}` (the old `imageStatus` and `buildJob`).
- `runs list --json` is the array of runs; the requirement rows and the pools are under
  `problems view --json` as `rolloutCriteria`; Trial QA is `checks view`'s `trialQa`
  (`minWorkingRuns` 4 and `includedRuns` 8 since 9 Dec 2026, 8 and 12 before; `tokenCost`).
- `problems pull --json` is `{task: {...}, files: {description, dockerfile, testPatch,
  solutionPatch, ...}}`; `pull -d` writes `task.json`, `description.md`, `Dockerfile`, `test.patch`,
  `solution.patch`, byte-identical to what is stored.
- The readiness rows carry more detail than before, e.g. a precheck row that reads "repository
  verification expired - re-run checks": a stale precheck is re-run, as the row says.

## 7. The fallback

The browser path is unchanged and still tested (`scripts/tests/web.sh`). It is used only when the
user has said so:

```bash
OLYMPUS_USER_WORD='web: <the user's own sentence>' "$OLY" source web    # writes ~/.olympus-web/use-website with their words
"$OLY" source cli                                                        # back to the CLI (the default; needs no word)
"$OLY" source                                                            # which one is in use, and the sign-in line
```

Nothing else switches the source: not an environment variable, not a CLI that is missing or signed
out, not a failed command.

## 7a. What protects a write, a spend and a submit on this path

- **One trigger or push at a time on a problem** (a lock that two commands started in the same
  instant cannot both take), and none while the last push is unverified.
- **`platform problems edit` is a push and is guarded like one**: refused on a submitted, locked or
  being-verified problem, with a run in flight, with Trial QA passed or running, and - once an image
  is built - when it carries `--dockerfile` (that is `olympus.sh push --with-dockerfile`, the user's
  word). On a fresh draft with no image it pushes all four, as the author's first push does.
- **`platform problems create` refuses a second draft with a title one of the user's unfinished
  problems already has** (a draft cannot be deleted). `OLYMPUS_CREATE_AGAIN=1` is the user's word.
- **`prechecks-run` blocks for minutes.** A mark is written before the call; a run that was cut off
  or ended unknown refuses a second one for 20 minutes (`OLYMPUS_PRECHECKS_AGAIN=1`).
- **Submit** runs only from `olympus.sh submit`: its gates, the user's sentence, then a one-time word
  the adapter uses up. `platform problems submit` and a bare `shipd-cli.mjs problems submit` are refused.
- **A read that fails stops the command.** Nothing is planned, pushed or fired on a board, a problem
  or a runs list that could not be read.
- **Every option is known, or nothing happens**: a mistyped `--dry-run`, `--check-only`, a `--count`
  without its number, a stray file name.
- **A dry session**: `OLYMPUS_READONLY=1` (also `true` / `yes` / `on`) refuses every write and spend
  in `olympus.sh`, `prechecks.mjs` and `shipd-cli.mjs`. On the CLI there is no button to find without
  pressing, so the website's `OLYMPUS_WEB_DRY=1` is the same read-only session here.
- **The token** is read from the CLI's own credentials file and sent only to
  `https://<name>.convex.cloud` or `.site`, in every mode; the address never comes from an environment
  variable. `SHIPD_CLI`, when set, is that binary or an error - never another `shipd` found on `PATH`.

## 8. Not yet run live through the CLI path

Read-only work verified the reads on a draft and on an accepted problem (2026-11-21). **No trigger,
push, create or submit has been run through the new CLI by this skill.** The first of each in a
session is done with the user, one cheap action first (`prechecks-run`, 0.5 tokens), and its three
evidence lines are pasted into the report: a single check, a step, the Scope Gate, a rebuild, a
rollout batch, Trial QA, a re-eval, a push.
