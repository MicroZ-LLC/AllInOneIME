#!/bin/sh
# Protects mainline and every release-* branch with a repository ruleset named "Quality gate": a change goes in only
# through a pull request whose required checks passed on its head as merged with its base's latest (strict), as
# .github/agent/required-checks.json lists them for the repository (the agent pipeline waits for that same list):
# "Quality gate" (.github/workflows/quality.yml: `make lint` and `make test`, the core's tests on GitHub's machines and
# the Mac's on the Mac mini) and "review" (.github/workflows/review.yml's status), and nobody force-pushes to those
# branches or deletes them, admins included. No approval is required: the agent pipeline merges its own PRs once the
# checks pass, and the review is the independent one. It also sets what the pipeline relies on: auto-merge, head
# branches deleted once merged (the pipeline deletes none by name), and Actions neither creating nor approving PRs (the
# pipeline's GitHub App opens them). For the owner's integrator to run (not CI, not the pipeline), with a `gh` signed in
# as an admin of the repository; running it again updates the ruleset in place. --dry-run prints the requests instead.
# The agent pipeline's environment (agent-app) and its runner are set apart: aio-notes' pipeline-admin-steps.md.
#
#   Scripts/protect-branches.sh [--dry-run] [OWNER/REPO]     (default: MicroZ-LLC/AllInOneIME)
set -eu
dry=no
if [ "${1:-}" = --dry-run ]; then dry=yes; shift; fi
repo=${1:-MicroZ-LLC/AllInOneIME}

# The checks this repository requires, by its name: GitHub Actions' app (integration_id) for "Quality gate", so that
# only a check run from a workflow counts; "review" is a commit status, any source (a status the job's token sets
# isn't tied to the app the same way).
checks=$(python3 - "$(dirname "$0")/../.github/agent/required-checks.json" "${repo#*/}" <<'EOF'
import json
import sys
print(json.dumps(json.load(open(sys.argv[1]))[sys.argv[2]]))
EOF
) || { echo "protect-branches: no required checks for ${repo#*/} in .github/agent/required-checks.json" >&2; exit 1; }
ruleset=$(cat <<EOF
{
  "name": "Quality gate",
  "target": "branch",
  "enforcement": "active",
  "conditions": {"ref_name": {"include": ["refs/heads/mainline", "refs/heads/release-*"], "exclude": []}},
  "bypass_actors": [],
  "rules": [
    {"type": "deletion"},
    {"type": "non_fast_forward"},
    {"type": "pull_request", "parameters": {
      "required_approving_review_count": 0,
      "dismiss_stale_reviews_on_push": false,
      "require_code_owner_review": false,
      "require_last_push_approval": false,
      "required_review_thread_resolution": false}},
    {"type": "required_status_checks", "parameters": {
      "strict_required_status_checks_policy": true,
      "do_not_enforce_on_create": true,
      "required_status_checks": $checks}}
  ]
}
EOF
)

request() {  # METHOD PATH [JSON]
    if [ $dry = yes ]; then
        echo "gh api -X $1 $2 ${3:+--input - with:}"
        [ -z "${3:-}" ] || echo "$3"
    elif [ -n "${3:-}" ]; then
        printf '%s' "$3" | gh api -X "$1" "$2" --input - >/dev/null
    else
        gh api -X "$1" "$2" >/dev/null
    fi
}

existing=
[ $dry = yes ] || existing=$(gh api "repos/$repo/rulesets" --jq '.[] | select(.name == "Quality gate") | .id')
if [ -n "$existing" ]; then
    request PUT "repos/$repo/rulesets/$existing" "$ruleset"
else
    request POST "repos/$repo/rulesets" "$ruleset"
fi
# Head branches go once merged (the pipeline's included: it deletes no branch by name). The pipeline's PRs are opened
# by its GitHub App, so Actions' own token needn't create or approve any.
request PATCH "repos/$repo" '{"allow_auto_merge": true, "delete_branch_on_merge": true}'
request PUT "repos/$repo/actions/permissions/workflow" '{"can_approve_pull_request_reviews": false}'
[ $dry = yes ] || echo "protect-branches: $repo's mainline and release-* need a PR with $checks passed (strict)"
