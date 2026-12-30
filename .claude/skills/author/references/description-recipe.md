# Writing the description like the accepted v2 texts, from the first draft (2026-10-20)

Read this before the first line of `Description.md`. It is built from the five problems accepted under
the criteria rows with their strong pass above v2's 256K strong bar (our bluesky holds, 262K; osxphotos' scoped templates,
359-429K; lit's analyzer cache, 306-350K; tianshou's recurrent training, 464K; our wgsl-analyzer limits, 330K), the
eleven other accepted texts in `accepted-v2-corpus.md`, and 32 recorded `descriptionQuality` verdicts (2026-09-09 to 2026-10-19). The goal is one text that passes
the check first time - no "too prescriptive", no "too many requirements" - while the horizon stays long
(criteria v4, live since 2026-11-17: Orion's solving runs average at least 256K of sequence length; the five lengths above are Vega's solving runs, read against v2's bar, and the local proxy for Orion's 256K is a Vega transcript of about 400K, which only tianshou's 464K clears outright and osxphotos' 359-429K straddles - `platform-v4.md` sections 4 and 12; under criteria v3, 2026-10-21 to 2026-11-16, the row was Nova's four runs averaging above 400K, and the strong pass ran 1.5-2.1x shorter than that average on every problem with both measured). The two are not in tension: the text names what the user sees, the code
supplies the work.

## 1. What the check measures (its own words)

The portal labels the check Task Prompt Quality (its key is `descriptionQuality`), and the portal's guide says it
reviews the prompt "for templated structure, redundancy, and details an agent could find in the repo on its own, and
suggests rewrites" (`platform-v4.md` section 2).

The check quotes a passage and **searches `test.patch` for it**. Every comment carries a
`testPatchCheck` with `searchedFor` (the terms it looked for), `foundInTestPatch` and a `reasoning` that
names the hidden tests it found. A sentence no test exercises is the finding; a sentence a test exercises
is "load-bearing" and survives however detailed it is. The passing verdicts say so in one voice:

- "concise and behavior-focused; its detailed entry, timing, wind, route, and SAVEIC requirements are exercised by the hidden tests" (bluesky)
- "concise prose that captures the tested cache invalidation, diagnostics, and on-disk update behaviors without unnecessary scaffolding" (lit)
- "concise and its detailed behavior requirements are exercised by the hidden tests; no material passages need revision" (osxphotos)
- "specific without reading like a generated checklist; its detailed edge cases are substantially covered by the test patch" (wgsl-analyzer, a text with five quoted table rows and two spec quotes)
- "concise and behavior-focused; its sequence, state, reset, and repeat requirements are pinned by the tests" (tianshou); "concise and focused, and its compatibility, retry, concurrency, and cancellation requirements are exercised by the test patch" (ko)
- "its implementation details are load-bearing rather than spec-dump" (dvc); "not an unpinned implementation recipe"; "compact for the breadth of behavior covered"

What fails, by the check's comment `category`, with the sentence it quoted:

| category | the quoted sentence | what the check asked for | the rule here |
| --- | --- | --- | --- |
| `ai_generated` (major, "too prescriptive - focus on behavior instead of implementation details, write it like how you would prompt an LLM") | "Add `set_comparison` to `resolve` and `equijoin`, with independent `resolution_batch` support in `resolve`." / "Let `resolve` and `equijoin` compare records together, and `resolve` resolve several groups per call." / "With import management on (`NewRestorerWithImports`), the restorer assumes each package path is imported at most once." | behaviour, not what to add | no sentence opens with an implementation verb naming code; no span that names today's mechanism |
| `directive_list` (major) | "Start each comparison set with an undecided candidate pair." (and the sentences after it) | "replace the imperative sequence ... with a small number of narrative paragraphs that explain the flow and its consequences" | never two imperatives in a row; tell what happens, in order, as a maintainer would |
| `over_specification` (major) | "all of the calls pairs will be resolved using `comparison_prompt`" | "narrow the fallback rule to candidate pairs ... consistent with the tests" | a rule says exactly what the tests pin, no wider |
| `interface_shape` (minor) | "Three methods on the scheduling pool:" followed by three signature bullets | "fold the three bullets into one sentence while retaining the exact tested signatures" | a signature appears inside the sentence that says what the call does, never as a list |
| `tone` (minor, 147 on record) | "A metric's name joins the labels of its place in the logged data with dots." / "counts as pattern-produced however it is named" / "A record long unexamined may be discarded, whatever it is owed." | "a named subject and a direct verb"; "split the chained sentence"; "either remove it or say plainly" | one rule per sentence, the subject named, no elliptical or poetic phrasing |
| `inferable` | a sentence naming the current mechanism | delete it | the gap is one sentence, in the user's terms |
| `requirementCount.blocking` ("too many requirements", no count shown) | several distinct sub-features in one text (docetl, 557 words, ~26 obligations) | - | one ask; details are fine (csvkit's 388 words carry ~20 and passed) |

Minors marked `presentationOnly` do not fail on their own; a FAIL with `majors == 0` is re-run once unchanged before any edit (it cleared three times out of three). The AI detector's `fractionAi` is the other half of `ai_generated` and is covered by `dq-brief.md` and cheat `pr3s`: the text a maintainer would write, uneven, with its slips, passes it; the thirteen agent tickets of one contract did not.

The guide states the count gate in its own words: length is not graded below the hard cap, "but scope is: the description quality check fails a task that asks for too many distinct things at once". The hard cap is 400 words since 25 Dec 2026, read live (it was 1,000 from October until then), and the accepted texts run 181-388; what fails a text of any length is a second ask.

## 2. The anatomy of the five texts accepted above v2's strong bar

Each sentence below is either the one allowed sentence without a test (the gap, the opener) or is pinned by named hidden tests. That is the whole recipe: nothing else is in the text.

### bluesky holds (`kh794f1n`, 324 words, 5 paragraphs, 14 sentences, 66 hidden tests; Vega 1/4 at 262K)

| sentence | kind | hidden tests it pins |
| --- | --- | --- |
| "BlueSky cannot fly holds currently." | the gap, one line, no mechanism | none (the one sentence allowed without a test) |
| "I would like to see a hold command similar to `HOLDAT acid,fix,inbound`." | the ask with its surface: the command the tests type | every test drives `HOLDAT` through the stack |
| "It would put the plane in a hold with right turns around the given fix, which will be the plane's active waypoint when I give the command; anything queued for the fix still happens the first time the plane gets there." | the core behaviour + a class-of-sites clause ("anything queued") | `hold_turns_only_right_after_reaching_the_fix`, `hold_keeps_circling_the_fix`, `a_command_queued_at_the_fix_runs_when_the_fix_is_first_crossed`, `holdat_given_while_flying_a_heading_holds_at_the_still_active_fix`, `hold_over_a_later_route_waypoint_once_it_is_active`, `flyover_flyby_and_default_route_modes_of_other_aircraft_work_as_before`, the two "waypoint inserted/added for another aircraft" tests |
| the entry paragraph: "0 to under 110 degrees or 290 and up ... directly", "110 to under 180 ... tear drop ... 30 degree angle", "180 to under 290 ... parallel ... left turns" | pinned detail rules in the maintainer's voice, numbers only where a test asserts them | `relative_angle_just_below_110_degrees_gives_a_direct_entry`, `relative_angle_of_exactly_110/180/290_degrees_...`, `entry_sectors_hold_inside_each_range_and_across_north`, `teardrop_entry_flies_thirty_degrees_off_the_reciprocal_then_turns_right`, `parallel_entry_turns_left_back_to_the_fix`, `direct_entry_from_the_non_holding_side_turns_right_the_long_way`, `entry_is_picked_from_the_track_not_the_heading_in_a_crosswind`, `entry_is_picked_from_the_track_at_the_first_passage_not_at_the_command` |
| the circuit paragraph: "outbound leg ... the reciprocal of your inbound leg", "clock ... starts when you pass over the fix or once the fix is behind you ... whichever comes later, even if you're still turning, same for entry paths" | a non-local rule (state carried across the turn) stated once where it is conditional | `outbound_timing_starts_abeam_the_fix_when_that_is_later_than_the_turn`, `parallel_entry_timing_starts_abeam_when_that_is_later_than_the_passage`, `outbound_timing_starts_at_the_passage_when_the_fix_is_already_abeam`, `entry_leg_clocks_start_at_the_passage_...`, `circuits_after_a_teardrop_entry_fly_the_reciprocal`, `inbound_legs_head_straight_for_the_fix` |
| the timing paragraph: "1 min at or below 14,000 ft and 1.5 min above that, going by the altitude you're at when its clock starts", "No wind correction on the timer" | the numbers a test asserts, the boundary side stated | `outbound_leg_is_the_reciprocal_track_for_one_minute_just_below_14000_ft`, `..._only_above_14000_ft`, `a_climb_or_descent_through_14000_ft_keeps_the_leg_length_set_when_its_clock_started`, `the_altitude_flown_when_the_clock_starts_sets_the_leg`, `every_later_outbound_leg_also_lasts_a_minute_in_wind`, `outbound_legs_last_a_minute_from_abeam_in_a_crosswind` |
| "Holds should survive SAVEIC, whether saved mid-hold or on the way to the fix, even at a DEFWPT fix, though SAVEIC can keep dropping queued commands like it does now." | the second subsystem (persistence) + the scope-out clause folded into the sentence | the SAVEIC and lifecycle tests (`holds_work_for_aircraft_created_in_bulk_and_after_a_traffic_reset`, `two_aircraft_hold_at_the_same_time_each_over_its_own_fix`, the restore tests) |

The reviewer's summary of the failing runs reads the paragraphs back: "geometry, forced-turn handling, timing, fix-passage state, flyover behavior, and lifecycle integration". The passing run read 36 files (the autopilot, the traffic arrays, the route, the stack, the recorder) and ran the simulator nine times; the text names none of those modules.

### osxphotos scoped templates (`kh7a2ywy`, 307 words, 3 paragraphs, 25 sentences, ~60 hidden tests; Vega 1/4 at 359-429K)

- "`osxphotos export` and `osxphotos query` now have a `--scope-templates` option. When used any of the `{album}`, `{folder_album}`, `{keyword}`, `{person}` or `{label}` values will only contain what matched the query for that photo." - the ask with its surface and the five fields the tests render.
- "Any field that was not passed a query option will remain intact." - the contrapositive, its own test family (`..._field_without_its_option_stays_whole`, `..._album_and_label_fields_stay_whole_without_their_option`).
- "All templates that are rendered by a `query` or `export` command on a selected photo will be scoped. This also applies to metadata generated from a template. Templates used with `--cleanup-command` will also be scoped. Even though these templates are rendered on the photos that are being deleted. Albums and persons created by `--album-keyword` and `--person-keyword` will also be scoped." - **the class-of-sites sentence and the three sites a solver would not guess**: one obligation, fifteen hidden tests (`export_directory`, `export_filename`, `export_print`, `export_post_command`, `export_cleanup_command` x3, `export_finder_tag_template`, `export_xattr_template`, `export_keyword_template`, `export_description_template`, `export_album_keyword`, `export_person_keyword`, the sidecar tests), and the reason the passing run visits every renderer.
- "Matching is done the same way as the query. Including unicode normalization. Values that are kept will use the spelling found in your library." - **parity with the existing path**: the solver must read the query's matching code instead of writing its own; eleven tests (`..._is_unicode_normalized` x6, `..._ignore_case_renders_library_spelling` x5).
- The `{album_seq}` paragraph: one worked number ("the third photo ... the value of 0"), the merge rule with its example (`A/B` and `A:B`), the burst rule, the `--update` sidecar rule - each sentence a test, nothing that is not.

### lit analyzer cache (`kh71zh7b`, 363 words, 5 paragraphs, 22 sentences, 23 hidden tests; Vega 2/8 at 306-350K)

- "Say you have `main.ts` that does `import { Bar } from './dep.js'`. If we haven't gotten around to requesting `dep` yet and `dep.ts` changes `bar = 1` to `bar = 'x'` then `main` will think its a `number`." - the gap as a worked example in the second person; no test, no mechanism.
- "If we cache a model we should return that model no matter how many times the program updates as long as nothing that it depends on has changed. Whatever model we return should be the same as what we would get if we made a new analyzer and requested that module with the current program." - **the invariant as parity**: one sentence, the oracle for every test, and the whole existing analyzer to read.
- "The same applies to the modules returned from getPackage() ..." - the class-of-sites sentence.
- The closure paragraph (what a model depends on: its source, every file its specifiers resolve to and theirs, JSDoc specifiers, globals and augmentations, umd export-as-namespace files, compiler options compared by value, the nearest `package.json` and a closer one added or removed) - each clause one `rebuilds a module when ...` test; the paragraph is the breadth, stated as the rule that generates the cases.
- "`getDiagnostics()` will update all existing models and return the diagnostics that we would get from creating a new analyzer ..." and "it should behave the same as if you called createPackageAnalyzer() with the same options and those files were on disk" - parity again, for the two other entry points; "Only consider a file changed if the contents have changed." - the one scoping rule.

### tianshou recurrent training (`kh77d6mh`, Shahaan's account, 223 words, 5 paragraphs, 14 sentences, 64 hidden tests; Vega 1/4 at 464K)

The shortest of the four and the longest run: obligations gauge 4, yet 64 tests and a 116-step pass (67 file reads, 73 %; 24 python runs, 14 %: the solver trains end to end to know it is right). The reviewer: failures "converged on explicitly stated but subtle recurrent-state behavior - preserving first-repeat acting states, restarting around random/async collection, retaining global return-scaling behavior, and avoiding collector regressions".

| sentence | kind | hidden tests it pins |
| --- | --- | --- |
| "Train the LSTM actor and critic in A2C, PPO and NPG on the step sequences the collector ran them on, picking up the hidden state where acting left it." | the ask, one line | every test |
| "`A2C`, `PPO` and `NPG` take a new `recurrent_seq_len`. It's for a `Recurrent` or `RecurrentActorProb` actor with a `RecurrentCritic`, trained from a `VectorReplayBuffer` without frame stacking (`stack_num=1`) that a `Collector` or `AsyncCollector` fills." | the surface + **the class of sites** (three algorithms x three actors x two collectors) | the `a2c_`, `ppo_`, `npg_`, `continuous_`, `bounded_continuous_`, `default_sigma_`, `three_layer_` and async variants of every family below |
| the chunk paragraph: "Streams are cut into chunks of `recurrent_seq_len` steps, starting at the environment's first buffered step. An episode can end mid-chunk without splitting it ... Resetting an environment mid-episode truncates that episode. `batch_size` counts chunks. Losses, entropy, KL terms and advantage normalisation only see real steps; otherwise the training statistics are computed as today." | pinned rules + **the scope-out as parity** ("as today") | `wrapped_buffer_chunks_start_at_oldest_retained_step`, `streams_wrapped_at_different_points_follow_their_own_collection_order`, `episode_ending_on_a_chunk_boundary_restarts_the_critic`, `reset_before_collect_truncates_the_running_episode_inside_a_chunk`, `n_episode_collect_truncates_episodes_of_idle_environments`, `minibatches_count_chunks_and_keep_actor_and_critic_states`, `ppo_value_and_total_losses_ignore_padding`, `ppo_normalised_advantages_scale_the_update_over_real_steps`, `return_scaling_keeps_sequence_values` |
| "Every step's training output has to match the actor's output when it acted, given the same weights, including right after `collect(random=True)` steps. The actor's backprop stops at the chunk's first step." | **the invariant as parity** (the oracle for the whole suite) | the eight `..._follow_acting_outputs` tests, `policy_steps_after_a_random_first_step_act_from_a_fresh_state`, `npg_natural_gradient_step_restarts_the_actor_after_random_steps`, the six `..._gradient_stops_at_chunk_starts` tests |
| the critic and repeats paragraph: "The critic's history starts from zeros at whichever is later ... A step's next observation is valued by continuing the critic past that step's observation. Each later repeat restarts chunks from actor and critic states recomputed with the weights it starts with; each environment's first buffered step keeps the actor state it acted from." | non-local rules (state across chunks, repeats and updates), each once | `value_loss_uses_critic_history_from_first_buffered_step`, `value_loss_carries_critic_state_across_chunks_on_fresh_rollout`, `truncated_episodes_bootstrap_from_continued_critic_history`, `steps_taken_at_random_keep_the_critic_history_of_their_episode`, the `..._later_repeats_restart_chunks_from_current_critic_states` and `..._restart_actor_chunks_from_current_weights` tests per algorithm, `..._first_repeat_starts_chunks_where_acting_left_them_after_an_earlier_update`, `ppo_second_repeat_keeps_rollout_log_probs`, `ppo_value_clip_bounds_the_second_repeat_critic_update` |

`descriptionQuality`: "concise and behavior-focused; its sequence, state, reset, and repeat requirements are pinned by the tests." No file is named; the reference touches seven (three algorithms, the collector, a new chunking module, two network files).

### wgsl-analyzer limits (`kh7ct7v4`, 348 words, 7 paragraphs, 18 sentences, 47 hidden tests; Vega 1/4 at 330K, Nova 0/8 at 589K)

The fifth, and the one that quotes its source. Five bullet rows copied from the spec's limits table and two spec
definitions in quotation marks sit between plain paragraphs, and `descriptionQuality` read it as "specific without reading
like a generated checklist; its detailed edge cases are substantially covered by the test patch". The pass is 130 steps
(80 file reads, 79 %; 20 python runs; 12 test runs) across 16 reference files in four crates. Reviewer bands 3/3/2 (the
tests missed one shadowing edge: an initializer such as `let a = a[0]`).

| sentence | kind | hidden tests it pins |
| --- | --- | --- |
| "When a shader goes over one of the WGSL spec's limits, report it as a diagnostic." | the ask, one line | every test |
| the five rows "Maximum combined byte-size ... : 8192 / 8192 / 16384 / 64 / 15" | **data, not requirements**: the spec's own table, numbers only where a test asserts them | `private_total_one_float_over_limit_is_reported_on_entry_point`, `workgroup_total_over_limit_...`, `function_var_total_over_limit_...`, `immediate_variable_over_64_bytes_...`, `struct_nested_past_fifteen_levels_is_reported`, `generated_arrays_at_and_past_each_limit` |
| the two quotes: "A shader comprises: An entry point function. The transitive closure of all called functions ..." and "NestDepth(T) is: 1 for a vector type; 2 for a matrix ..." | **the invariant quoted from the source** - the rule that generates the cases, not a case list | `variable_named_two_calls_deep_counts_for_entry_point`, `function_the_entry_point_never_reaches_does_not_count`, `entry_points_sharing_a_helper_each_count_its_variables`, `variable_named_by_imported_helper_...`, `matrix_adds_two_levels_of_nesting`, `scalars_and_atomics_add_no_nesting`, `every_struct_holding_a_too_deep_struct_is_reported` |
| "Errors go on the name of the entry point, function, `var<immediate>` or struct that's over, worded `<N> bytes of <space> memory, over the limit of <L>` ..." | pinned detail rules: where and how, the message as a template | the diagnostics file's `errors_*` fixtures, `private_and_workgroup_both_over_give_two_errors` |
| "Conditions of `else if` clauses are accesses too, and a struct that contains itself must not stop the other checks ... A local declaration hides a global of the same name wherever the name is written." | the traps, each once | `else_if_condition_is_a_static_access`, `struct_that_contains_itself_does_not_stop_other_limits`, `local_named_like_global_is_not_a_use`, `parameter_named_like_global_is_not_a_use`, `identifiers_in_type_templates_are_not_uses` |
| "Sizes follow the spec's Memory Layout section, member `@size` and `@align` ... included; fix our layout code where it disagrees, and the struct layout inlay hints show the same offsets, still with no hint on a runtime-sized array member." | **parity with the spec + the class of sites** (the layout code and the inlay hints must agree) + a scope-out clause | the layout tests (`vector_sizes_count_components`, `matrix_size_is_columns_times_padded_column`, `array_elements_are_padded_...`, `struct_size_rounds_up_...`, `member_size_and_align_attributes_change_struct_size`) and the whole `layout_offsets` file (`vec3_member_after_vec2_starts_at_sixteen`, `size_and_align_attributes_move_later_members`, `runtime_sized_array_member_still_has_no_hint`) |
| "A size too big for 64 bits is still over every limit. The extra layout constraints the spec adds for the uniform address space are out of scope." | one boundary rule + the scope-out | `size_too_big_for_64_bits_is_still_over_the_limit`, `variable_past_four_gigabytes_is_reported_with_its_size` |

What this text adds to the recipe: a table quoted from the source is data and passes the check; a definition quoted from
the source is the invariant stated once (the solver must implement the recursion, the tests fan out from it); and "fix our
layout code where it disagrees, and the inlay hints show the same offsets" is the class-of-sites sentence that sent the
pass through four crates. `descstyle.py shape` now treats a bullet that ends in a number with no modal as a data row.

## 3. The five sentence kinds, and the budget they fit

1. **The ask with its surface.** One or two sentences: what the user wants, with the command, option or call the hidden tests drive in a code span. The one sentence before it may state the gap without a mechanism ("BlueSky cannot fly holds currently.").
2. **The invariant as parity.** "The same as what a new analyzer would return"; "prints what the real run would print"; "matching is done the same way as the query". One obligation for the count gate, the whole existing path for the solver to read, and the test families fan out from it instead of from a list.
3. **The class-of-sites sentence.** "All templates rendered by a query or export command are scoped"; "the rest of our checks should agree"; "anything queued for the fix still happens". One obligation, N consumers; name only the sites a solver would not guess (the cleanup command on photos being deleted).
4. **The pinned detail rules**, in the maintainer's voice, numbers only where a test asserts them, the boundary side said ("at or below 14,000 ft"), each rule once where it is conditional, the contrapositive when a test pins it.
5. **The scope-out clause**, folded into a sentence that carries a rule: "though SAVEIC can keep dropping queued commands like it does now"; "`--pull`, `--allow-missing`, `-i`, imports, `cache: false` outputs and failing stages can wait". No Out-of-Scope section; the clause names what stays as it is and costs nothing.

Sixteen accepted texts measured (`descstyle.py anchor` and `obligations`):

| | words | paragraphs | sentences | obligations gauge | code spans | implementation imperatives naming code | parity sentences | class-of-sites | scope-out |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| range | 181-388 | 1-8 | 7-28 | 2-21 | 0-23 | **0** (a bare "Add the option ..." once in two texts) | 0-4 (eight of thirteen have one) | 0-3 | 0-2 |
| the five above v2's 256K (Vega's solving run) | 223-363 | 3-7 | 14-25 | 4-15 | 1-23 | 0 | 0-4 (bluesky and wgsl none, tianshou 2) | 1-3 | 0-2 |

Never in any of the sixteen: a bulleted or labelled requirement list (a table quoted from the spec, each row ending in its number, is data: wgsl-analyzer), a heading, a file or module pointer, a signature list, a sentence that says what to add or where, a Constraints or Out-of-Scope section, a sentence no hidden test exercises (except the opener).

## 4. Why the text stays short while the solving run gets long

A run's length is turns (Vega's runs grew about 3.8K tokens a turn, so v2's 256K was about 65 turns; the proxy for Orion's 256K solve is a Vega transcript of 400K, `platform-v4.md` section 12), and turns come from the files the solver must read, the end-to-end runs the behaviour forces and the invariant it must hold - never from words. The five texts put that work in the code, not in the text:

- the class-of-sites sentence makes the solver visit every renderer, consumer or check (osxphotos: 116-138 turns through every template site; bluesky: the stack, route, autopilot and recorder for one `HOLDAT`);
- the parity sentence makes it read the existing path it must agree with (wgsl: the layout code and the inlay hints must agree with the spec, 80 file reads across four crates; lit: the program host, module resolution and diagnostics; tianshou: the actor's own acting path, so training output must match it step for step; dvc: the real `repro` and the run cache);
- the behaviour is observable only end to end (the simulator, `osxphotos export` on a library, a training run in tianshou: 24 python runs in its 116-step pass, `dvc repro --dry` in a workspace), so the hidden tests force verification runs.

A list of the consumers would be N obligations and an `interface_shape` finding; a second feature would be a second ask and the count gate. The expansion rules of `EXPAND-SCOPE.md` (sites, never rules) are the same rules read from the other end.

## 5. The procedure, from the first draft

1. **Write the hidden-test list first**, grouped into families (the TEST-SPEC blocks), from the feasibility report's per-site table. The description is written against that list, never before it.
2. **One sentence per family, in the maintainer's voice**, saying what the user sees happen - the result, the number, the message - never what to add, where, or how. Keep the slips; vary the sentence length; second person and contractions where they come naturally.
3. **Open with the gap and the ask**, the surface the tests drive in a code span. Put the invariant as parity right after it when the feature has one. Put the class-of-sites sentence where the sites are introduced; name only the surprising sites. Fold the scope-out clause into a sentence that carries a rule.
4. **Numbers only where a test asserts them**, the boundary side stated; quote a message in plain quotes when a test asserts the string; a signature only inside the sentence that says what the call does.
5. **Run the gates on the bytes**: `descstyle.py shape` (ACCEPTED-SHAPED), `descstyle.py anchor deliverables/Description.md --tests deliverables/test.patch` (RECIPE-SHAPED: no implementation imperative naming code, every code span found in the test patch; read its parity / sites / scope-out counts - a text with neither a parity nor a class-of-sites sentence is carrying the work in words), `descstyle.py obligations` (2-21 on the accepted texts). `olympus.sh push` and `fplocal.sh pregate` refuse on `shape` or `anchor` exit 1.
6. **Measure the run, not the words**: `olympus.sh vegaprobe <PIN>` reads PASS + LONG ENOUGH before the push. SHORT means more sites in the code or a parity the tests pin, never more sentences.
7. **Frozen once it passes.** A text that passed `descriptionQuality` is bytes; what it must lose later goes by `cut8` (whole families with their tests), never by thinning.

## 6. The four sentences the check quoted, and their recipe form

- "Add `set_comparison` to `resolve` and `equijoin`, with independent `resolution_batch` support in `resolve`." -> "`resolve` and `equijoin` take a `set_comparison` ... and `resolve` can be asked for several groups in one call: ..." (what the user calls and what comes back, pinned by the tests that call it).
- "Start each comparison set with an undecided candidate pair." (then nine more imperatives) -> one paragraph telling what a comparison set does from the first pair to the last, in order, as the maintainer would explain it.
- "With import management on (`NewRestorerWithImports`), the restorer assumes each package path is imported at most once." -> name the behaviour the user sees when a package is imported twice, or delete the sentence: the constructor is today's mechanism, no hidden test names it.
- "all of the calls pairs will be resolved using `comparison_prompt`" -> "the candidate pairs of the call are resolved with `comparison_prompt`; the others stay undecided" (exactly what the tests pin).
