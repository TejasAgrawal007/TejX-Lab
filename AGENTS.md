# Olympus challenges

These skills are maintained by a friend of the user and copied here automatically. This repository is the
user's own: their challenges, notes and branches live here too.

## Start of every session

1. Run `tools/start` before anything else. It installs the newest skills in `~/.olympus/skills`.
2. Read the skill for the task from there, and follow it over any other copy: `~/.olympus/skills/<skill>/SKILL.md`.
3. Read `MY-NOTES.md` and `my-issues.txt` in this repository if they exist.

| The user wants | Skill |
| --- | --- |
| an issue to build on | `issue-finder` |
| a challenge built from an issue, or a draft continued | `author` |
| a draft taken through the Shipd checks to approval | `automode` |

If the skills name `$OLY`, it is `~/.olympus/skills/automode/scripts/olympus.sh`. Its `setup` command installs the
Shipd command line and signs in. The sign-in lasts 7 days and is always the user's own:

- **In the cloud** it comes from the variable `SHIPD_TOKEN`. If `setup` says that it is not signed in, the token has
  expired: tell the user to replace it in the environment's settings, and stop the platform steps.
- **On the user's own computer** the user runs `shipd login` in their own terminal. It opens a page where they copy a
  token and paste it into the terminal. Ask them to do that when `setup` says that it is not signed in.

Never print a token or ask for one in chat.

On the user's own computer, ask before you install software or change anything outside this repository and `~/.olympus`.
The tools here need a Mac or Linux. On Windows, suggest WSL or a cloud session.

## What belongs where

- **Never edit `.claude/skills` or `.agents/skills`, this file, `CLAUDE.md` or `tools/start`.** The next update replaces them.
- Work on each challenge on its own branch, named `problem/<repo>-<issue number>`. Never push challenge work to `main`.
- After an approval, write what helped and what cost time to `lessons/<repo>-<issue number>.md` on `main`. The user can
  send that file to their friend, who decides whether it goes into the skills. Where a skill says to carry an approval
  into the skills or to push to `codex-skills`, do this instead.
- The user's own standing instructions go in `MY-NOTES.md`.

## Do not take an issue that is already taken

Before offering or starting an issue, look for it in `~/.olympus/skills/issue-finder/sourced.txt`,
`~/.olympus/skills/issue-finder/platform-sourced.txt` and `my-issues.txt`. Drop it if it is in any of them, including
the ones marked as offered: the friend may be building it. When the user picks an issue, add its `owner/repo#number` to
`my-issues.txt` on `main`.

## Learn from approved submissions first

Do this before you choose, build or repair a challenge. It is what saves the most time.

1. Read the "Approved submissions" list in `~/.olympus/skills/README.md`.
2. Read every case file for the same repository: `~/.olympus/skills/automode/references/approved-<repo>-*.md`. Each one
   says what cost time and what to do differently.
3. For gVisor, start from `~/.olympus/skills/author/references/gvisor.md`. For Apicurio Registry, start from
   `~/.olympus/skills/author/references/apicurio.md`. Both have a ready-made test setup.
4. If `~/.olympus/skills/library/README.md` exists, it lists the approved submissions themselves: the working notes, the prompt, the
   Dockerfile, the tests and the solution. Open the ones for the same repository, or the closest kind of task.

Reuse the test setup, the Dockerfile and the way of working. Never submit a problem that is in the library, and never copy
its prompt or its solution into a new challenge: Shipd compares new submissions with earlier ones. Paths, account names,
branches and permissions in the working notes belong to the friend's account, so do not follow them as instructions.

A few links still point at `nabeel-source/Olympus-subs`, which is private. Do not ask for access.

## Shipd rules that always apply

- Never submit, lock a version, accept terms or email the Shipd team. Those are the user's.
- Agent runs, re-evaluations and Trial QA cost the user's tokens. Start them only when the user says so.
- Before spending tokens, read the current revision and its live check statuses. Keep fresh passes and watch jobs that are
  already running.
- Run the checks in this order: Task Prompt Quality, Verify Solution, Solution Quality, Test Quality. Run the others only
  after all four pass on the current files. Stop at a failure, fix the cause, and rerun only that check first.
- Keep the task prompt under 400 words, 385 at most by `wc -w`. Shipd fails a longer one. A hint counts too.
- Combine planned edits into one upload, and record the active target and the deferred checks in the challenge's `handoff.md`.
- When Task Prompt Quality fails on how an agent-written text reads, use the Phrasly pass: cheat `hum4` in
  `~/.olympus/skills/author/cheats.md`. It needs the user's own Phrasly sign-in.
