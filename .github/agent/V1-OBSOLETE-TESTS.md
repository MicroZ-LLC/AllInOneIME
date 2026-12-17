# Tests that v1 makes obsolete (aio-notes/gpt-079/pipeline-v1-delta.md)

For the test-author pass after the v1 implementation (AGENTS.md rule 11: the implementer edits none of these). Part A:
remove exactly these, as the delta's "Delete" list says. Part B: these stay, but they name code or files that v1
deletes, so they break; the test author adapts them (one clone, create-only, no `base_sha`, digest), and does not
delete them. The rule that removes or changes each is in brackets.

## A. Remove (46 tests)

`test_pipeline_merge_security.py`, the whole file (17 tests) [P2 finish, P3 approval, P4 releases, P14 labels]:
`Ownership.test_guard_the_pipelines_own_pr_merges`, `Ownership.test_a_pr_the_app_did_not_open`,
`Ownership.test_a_pr_from_another_repository_or_into_another_base`, `Ownership.test_a_draft_of_stuck_work`,
`Ownership.test_agent_merging_added_by_someone_else`, `Ownership.test_the_issue_edited_after_the_label`,
`Ownership.test_a_pairing_written_by_someone_else`, `Gate.test_only_a_clean_merge_state`,
`Gate.test_a_job_from_the_other_gate_workflow`, `CoreFirst.test_guard_it_resumes_on_the_same_release`,
`CoreFirst.test_it_resumes_after_a_new_release_branch_opened`, `CoreFirst.test_a_pair_on_a_released_release_is_not_adopted`,
`CoreFirst.test_a_released_release_stays_closed_with_many_tags`, `CoreFirst.test_a_failed_repin_leaves_the_pr_a_draft`,
`CoreFirst.test_done_deletes_no_branch_by_name`, `Maintainers.test_a_maintain_role_is_a_maintainer`,
`Queue.test_a_refused_build_leaves_the_queue`. Then drop its line from `make pipeline-check`.

`test_pipeline.py` (26 tests):
- `NextStep` (7) [P2]: `test_mac_alone`, `test_core_first_and_only_after_mac_test`, `test_after_the_core_merged`,
  `test_the_pair`, `test_gate_state_from_the_rollup`, `test_checks_of_the_same_name_from_elsewhere_dont_count`,
  `test_a_foreign_mac_test_does_not_merge_the_core`; and the helper class `Gate` with it.
- `Finish` (6) [P2]: `test_core_merged_then_pin_moved_then_merged`, `test_not_before_mac_test`,
  `test_a_refused_pair_is_said_and_not_merged`, `test_a_failed_check_of_the_core_is_said_once`,
  `test_stuck_is_said_on_its_issue_and_the_next_goes_on`, `test_change_of_this_repository_alone`.
- `Approval` (6) [P3]: `test_a_maintainers_label`, `test_the_label_behind_many_later_events`,
  `test_a_label_that_isnt_a_maintainers`, `test_the_owners_issue_edited_later_by_the_bot_is_refused`,
  `test_the_owners_issue_edited_later_by_the_owner_is_accepted`, `test_a_later_title_reopen_or_queue_by_someone_else`.
- `IssueText` (3) [P3]: `test_a_maintainers_comment_unedited_or_edited_by_maintainers_is_kept`,
  `test_the_bots_comment_is_left_out`, `test_a_maintainers_comment_edited_by_the_bot_is_left_out`.
- `Pin` (4) [P1]: `test_pin_commit_by_plumbing`, `test_origin_hash_is_the_manifests_sha256_at_every_pin_move`,
  `test_pinned_passes_check_core_pin_offline`, `test_refused_input`.

`test_pipeline_security.py` (1) [P3]: `Approval.test_an_edit_in_the_same_second_as_the_label`.

`test_pipeline_workflows.py` (2): `Workflows.test_publish_takes_ready_from_the_build_jobs_result` [P11: always a
draft], `Workflows.test_the_queue_pick_is_serialized_and_complete` [W1].

## B. Adapt, do not remove (they break when v1 lands)

- `test_pipeline_workflows.py`: `Reader.test_the_subset` and `Workflows.setUp` read `agent-queue.yml` [W1], and
  `Reader` asserts `gh issue edit` in the gate [W3]; `Guards.*` loop over `agent-queue.yml` [W1];
  `Workflows.test_the_app_key_only_in_an_environment` stays valid with one file. Superseded in part by
  `test_pipeline_v1_workflows.py`.
- `test_pipeline.py`: `Tokens.test_only_gh_gets_a_token` calls `swiftpm` [P1]; `Tokens.test_build_refuses_an_app_variable`
  keeps (T12); `Paths.test_what_the_pipeline_owns` uses `pipeline.CORE` and expects `Package.resolved` unowned in Core
  [P1, P8]; `Guard.*` use two clones [P1]; `Bundles.*` call `verify_bundle` with `base_sha` and `mac` [P9];
  `Pin.test_the_push_lease` and `Pin.test_scrub` stay (move them out of `Pin`).
- `test_pipeline_security.py`: `World` saves and fakes `permission`, `open_release` and the GraphQL timeline [P3, P4],
  and its result.json has `branch` and `base_sha` [P10]; `GuardPublish`, `Publish.*`, `Bundles.*`, `GuardBundles.*`
  follow; `Publish.test_a_pr_it_did_not_open_is_not_adopted` becomes "any PR from the branch → refused" [P11/P12];
  `Bundles.test_the_core_dependency_moved_with_its_old_line_kept_in_a_comment` and
  `Bundles.test_a_base_that_is_not_a_commit_id` lose their `base_sha` [P9]; `Guard.*` use two clones [P1].
