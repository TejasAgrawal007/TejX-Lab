# InvokeAI #7796 — keep downloads whose import fails

Shipd accepted **Keep downloads whose import fails** as final on 22 December 2026. Re-evaluation verified one pass and three failures on the four saved, unhinted Orion runs. Trial QA reviewed all four and reported zero blocking and zero non-blocking findings. [GitHub issue](https://github.com/invoke-ai/InvokeAI/issues/7796) · [Accepted Shipd submission](https://shipd.ai/quests/olympus/challenges/kh7fkk5k8ypxpx1escrtk2h5n98maswa)

## Find the boundary in the public workflow

The user wanted to recover a multi-gigabyte download after InvokeAI rejected the model. The useful boundary was between a completed remote download and the first transfer into managed model storage. With `failed_imports_dir` configured, the user could recover the downloaded files, find them from the job error or event, restart InvokeAI and request a fresh download. Successful installs, local sources, cancellations and incomplete downloads retained their existing behavior. The pinned downloader, installer, recovery ledger and event service each exposed part of that contract. [Pinned model installer](https://github.com/invoke-ai/InvokeAI/tree/8ce37014d0feecfc4f4b51feee30eb0717084254/invokeai/app/services/model_install)

For a similar issue, follow one download through rejection and restart before estimating scope. Find where the pin records completion, which files an interrupted attempt reuses and what the caller can observe. Those facts supplied a small reproducible test here. Long repeated names and two components with identical basenames were also tried. Every saved solution preserved the right bytes and layout in those cases, including one that abbreviated a collision folder name.

An earlier draft also appeared to have one Orion pass. Trial QA found that the pin could restore a completed checkpoint with an empty file list, a case that had been dropped as unrealistic. It also found that the reference could delete retained files after the archive setting changed or discover an archived model during startup scanning. Inspect the pin’s own historical fixtures before dropping a recovery state. Exercise the reference through shutdown and startup as well as the original install. The final prompt explicitly scoped the archive outside managed model storage.

## Settle the capacity promise before polishing the prompt

The final wording grew out of the author's Phrasly-assisted draft. One earlier rewrite dropped the capacity number. Review the quantity, its unit, and the failure boundary against the tests after a wording change. Here the supported workload was up to **2,000 copies of the same model** on the same filesystem outside managed storage. The 2,000th copy needed its own folder, and another model still needed room for its first copy. Copy 2,001 was outside the agreed workload. A real earlier false pass failed on copy 2,000. Testing that last supported operation and the first operation for an unrelated model made the promise precise.

## Reproduce the retry before writing its regression

Use the same two requested Hugging Face assets throughout. One was actually named `base-model.safetensors.downloading`. The public downloader streamed its complete contents. A short response for `config.json` caused a selective retry. After the retry succeeded, the pin's version 1 checkpoint listed only the retried config, although both completed files were present. That observation justified a historical-checkpoint fixture. The suffix alone could not establish whether the first file was incomplete.

The paired tests varied the recorded inventory while keeping the requested files and bytes fixed.

| Completed checkpoint | Observable result checked |
| --- | --- |
| Both files recorded and the archive usable | A fresh archive contains both original files with their exact bytes. The job error and event identify the location. |
| Only the last retried file recorded | A complete archive is valid. If the installer cannot establish the full inventory and uses the documented fallback, both files must remain intact in staging and the job error and event must identify that location. |

Restart after recovery, inspect the old bytes, then request the same source again. Count the requests to **each** asset and verify that the earlier copy survives. Requiring an archive in both rows would have rejected a conservative implementation that protected the complete download. Checking only the terminal error or the archive directory would have missed actual data loss.

## Replay the saved cohort before paying for re-evaluation

All four saved Orions initially passed the 55 feature cases. Adding the two checkpoint cases preserved the published prompt, commit, image and reference solution. The 57-case suite was red on the pin and green twice on the reference with identical case IDs. Replaying the two added cases separately reproduced the full-suite split.

| Saved Orion | Local feature tests | Official re-evaluation |
| --- | ---: | --- |
| #1 | 55/57 | `FAIL_VERIFIED` |
| #2 | 56/57 | `FAIL_VERIFIED` |
| #3 | 57/57 | `PASS_VERIFIED` |
| #4 | 56/57 | `FAIL_VERIFIED` |

The three failing copies omitted a completed file. Orion #3 archived both files with a complete record and kept both in place when the old record was incomplete. Its production changes also passed all **446 original upstream regression cases** using the pin's unmodified tests. The saved patch's base run contained 472 passing cases including its own additions. Keeping those counts separate gave an independent check on the survivor. Its official sequence length was 1,468,457.

Use a replay to predict the outcome for the exact saved runs. A high initial pass count is a reason to inspect coverage. A reproducible divergence from the published contract is the reason to add a test. Before telling the author to launch, check both the offered cohort and the live readiness gate. Here the four-run offer appeared while checks were still stale.

Accepted artifact SHA-256 prefixes were `0498ffe318d3839b` for the prompt, `33b7829ff91c7315` for the tests, `37e06fa0e7d4d242` for the reference solution and `e8bb57c2d4c096e8` for the Dockerfile.
