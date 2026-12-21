#!/bin/bash
# A small checkout for the self-hosted jobs (the Mac mini), instead of actions/checkout, whose submodule calls took
# about 90 s each (about 10 per job) in a repository that has no submodules. It fetches one ref, checks it out
# detached, and removes everything else but .build/ (the packages' checkouts and builds, kept between runs). It runs
# no git submodule command.
#
# Input, by environment:
#   CI_REPO        owner/name of the repository (required)
#   CI_REF         the ref or sha to check out, e.g. refs/pull/N/merge or a commit (required)
#   CI_TOKEN       a read-only token for the fetch; it reaches git only through GIT_CONFIG_COUNT/KEY/VALUE in the
#                  environment of the fetch: never on a command line, in .git/config or in any output
#   CI_FETCH_BASE  a branch to fetch too, as origin/<it> (optional)
#   CI_FETCH_ALL   1: fetch every branch of origin as origin/* (optional)
#   CI_REMOTE_URL  where to fetch from instead of GitHub (tests only)
#
# Run in the folder to check out into (the workspace). It prints only the checked-out sha, on stdout.

set -euo pipefail
exec 3>&1 1>&2

: "${CI_REPO:?CI_REPO is not set}"
: "${CI_REF:?CI_REF is not set}"
case $CI_REF in -*) echo "ci-checkout: not a ref: $CI_REF"; exit 2 ;; esac
case ${CI_FETCH_BASE:-} in -*) echo "ci-checkout: not a branch: $CI_FETCH_BASE"; exit 2 ;; esac

export GIT_TERMINAL_PROMPT=0
url=${CI_REMOTE_URL:-https://github.com/$CI_REPO}

[ -d .git ] || git init -q
if git remote get-url origin > /dev/null 2>&1; then
  git remote set-url origin "https://github.com/$CI_REPO"
else
  git remote add origin "https://github.com/$CI_REPO"
fi
git config gc.auto 0

fetch() {
  if [ -n "${CI_TOKEN:-}" ]; then
    auth=$(printf 'x-access-token:%s' "$CI_TOKEN" | base64 | tr -d '\n')
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraheader \
      GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $auth" git fetch -q --no-tags "$url" "$@"
  else
    git fetch -q --no-tags "$url" "$@"
  fi
}

fetch "$CI_REF"
sha=$(git rev-parse --verify "FETCH_HEAD^{commit}")
if [ "${CI_FETCH_ALL:-}" = 1 ]; then
  fetch '+refs/heads/*:refs/remotes/origin/*'
elif [ -n "${CI_FETCH_BASE:-}" ]; then
  fetch "+refs/heads/$CI_FETCH_BASE:refs/remotes/origin/$CI_FETCH_BASE"
fi

git checkout -q --force --detach "$sha"
git clean -ffdxq -e .build/
echo "$sha" >&3
