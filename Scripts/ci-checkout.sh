#!/bin/bash
# A small checkout for the self-hosted jobs (the Mac mini), instead of actions/checkout, whose submodule calls took
# about 90 s each (about 10 per job) in a repository that has no submodules. It fetches one ref, checks it out
# detached, and removes everything else but .build/ (the packages' checkouts and builds, kept between runs). It runs
# no git submodule command.
#
# Input, by environment:
#   CI_REPO        owner/name of the repository (required)
#   CI_REF         the ref or sha to check out, e.g. refs/pull/N/merge or a commit (required)
#   CI_TOKEN       a read-only token for the fetch. It is read into a shell variable and unset at once, so that no
#                  child process inherits it; it reaches git only through GIT_CONFIG_COUNT/KEY/VALUE in the
#                  environment of `git fetch`: never on a command line, in .git/config, in a hook or in any output
#   CI_FETCH_BASE  a branch to fetch too, as origin/<it> (optional)
#   CI_FETCH_ALL   1: fetch every branch of origin as origin/* (optional)
#   CI_REMOTE_URL  where to fetch from instead of GitHub (tests only)
#
# Every git call runs with core.hooksPath=/dev/null. The workspace outlives the runs, so what an earlier run left in
# .git (hooks, config: includes, filters, url rewrites, credential helpers, extra headers, fsmonitor) is removed
# before git reads it; only what this script sets stays.
#
# Run in the folder to check out into (the workspace). It prints only the checked-out sha, on stdout.

set -euo pipefail
token=${CI_TOKEN:-}
unset CI_TOKEN
exec 3>&1 1>&2

: "${CI_REPO:?CI_REPO is not set}"
: "${CI_REF:?CI_REF is not set}"
case $CI_REF in -*) echo "ci-checkout: not a ref: $CI_REF"; exit 2 ;; esac
case ${CI_FETCH_BASE:-} in -*) echo "ci-checkout: not a branch: $CI_FETCH_BASE"; exit 2 ;; esac

export GIT_TERMINAL_PROMPT=0
url=${CI_REMOTE_URL:-https://github.com/$CI_REPO}

g() { git -c core.hooksPath=/dev/null "$@"; }

if [ -e .git ]; then
  # Nothing git would read is trusted: not the config, the hooks, the attributes, the alternates, the grafts.
  rm -rf .git/hooks .git/config .git/config.worktree .git/info/attributes .git/info/grafts .git/objects/info/alternates
fi
g init -q
rm -rf .git/hooks
mkdir .git/hooks
g remote add origin "https://github.com/$CI_REPO"
g config gc.auto 0

fetch() {
  if [ -n "$token" ]; then
    auth=$(printf 'x-access-token:%s' "$token" | base64 | tr -d '\n')
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraheader \
      GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $auth" g fetch -q --no-tags "$url" "$@"
  else
    g fetch -q --no-tags "$url" "$@"
  fi
}

fetch "$CI_REF"
sha=$(g rev-parse --verify "FETCH_HEAD^{commit}")
if [ "${CI_FETCH_ALL:-}" = 1 ]; then
  fetch '+refs/heads/*:refs/remotes/origin/*'
elif [ -n "${CI_FETCH_BASE:-}" ]; then
  fetch "+refs/heads/$CI_FETCH_BASE:refs/remotes/origin/$CI_FETCH_BASE"
fi

g checkout -q --force --detach "$sha"
g clean -ffdxq -e .build/
echo "$sha" >&3
