# Olympus skills

This repository updates itself. Start every new session here, in Claude Code or Codex, on the `main` branch, and the
session has the newest skills.

| Say this | What happens |
| --- | --- |
| Run tools/start, then use Issue Finder to find me an issue | It offers issues that nobody has taken |
| Run tools/start, then use Author on `<issue link>` | It builds the challenge and puts it on Shipd as a draft |
| Run tools/start, then use AutoMode on `<kh7 code>` | It takes the draft through the checks |

The skills come with a library of approved submissions, with their notes, tests and solutions: `.claude/skills/library`.

Three files are yours and are never replaced: `MY-NOTES.md` for your own instructions, `my-issues.txt` for issues you have
taken, and `lessons/` for what you learned from each approval. Everything in `.claude/skills` is replaced by each update.
