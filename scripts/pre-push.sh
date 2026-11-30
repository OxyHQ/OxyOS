#!/bin/sh
# The fast checks, on the developer's own machine, before a push leaves it. A push
# that fails one never reaches GitHub, so it never becomes a pull request, takes no
# CI slot and expels no merge-queue entry. It is the FIRST filter, not the gate: CI
# runs everything again. It runs only what costs seconds and needs no network.
#
#   git push                        git runs it (core.hooksPath = .githooks)
#   sh scripts/pre-push.sh --all    by hand, against origin's default branch
#   OXY_SKIP_PRE_PUSH=1 git push    skip it, once
#
# It FAILS CLOSED only when a check fails. A missing tool, no base to compare with
# or an unexpected error lets the push through with a warning.

[ "${OXY_SKIP_PRE_PUSH:-}" = "1" ] && exit 0
[ -n "${CI:-}" ] && exit 0

head=$(git rev-parse HEAD 2>/dev/null) || exit 0
zero=0000000000000000000000000000000000000000
files=""

if [ "$1" = "--all" ]; then
  input="HEAD $head refs/heads/current $zero"
else
  input=$(cat)
fi

# `git push origin HEAD` hands the hook `HEAD`, not `refs/heads/<name>`.
while read -r local_ref local_sha remote_ref remote_sha; do
  case "$local_ref" in HEAD | refs/heads/*) ;; *) continue ;; esac
  case "$local_sha" in *[!0]*) ;; *) continue ;; esac
  if [ "$local_sha" != "$head" ]; then
    echo "pre-push: not checking a branch that is not checked out." >&2
    continue
  fi
  base=""
  case "$remote_sha" in
    *[!0]*) git cat-file -e "$remote_sha" 2>/dev/null && base=$remote_sha ;;
  esac
  if [ -z "$base" ]; then
    for ref in origin/HEAD origin/main origin/master; do
      base=$(git merge-base "$local_sha" "$ref" 2>/dev/null) && [ -n "$base" ] && break
      base=""
    done
  fi
  if [ -z "$base" ]; then
    echo "pre-push: no base to compare with (fetch origin); skipping." >&2
    continue
  fi
  files="$files
$(git diff --name-only --diff-filter=ACMR "$base" "$local_sha")"
done <<INPUT
$input
INPUT

files=$(printf '%s\n' "$files" | sed '/^$/d' | sort -u)
[ -z "$files" ] && exit 0

changed() { printf '%s\n' "$files" | grep -E "$1"; }
failed=""

# check <name> <failOnOutput 0|1> <command...>
check() {
  name=$1; fail_on_output=$2; shift 2
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "pre-push: $name: $1 is not installed here; skipped." >&2
    return 0
  fi
  start=$(date +%s)
  out=$("$@" 2>&1); status=$?
  secs=$(( $(date +%s) - start ))
  if [ "$status" -ne 0 ] || { [ "$fail_on_output" = "1" ] && [ -n "$out" ]; }; then
    echo "  FAIL $name (${secs}s)" >&2
    printf '%s\n' "$out" | tail -25 >&2
    failed="$failed $name;"
  else
    echo "  ok   $name (${secs}s)"
  fi
}

go_files=$(changed '\.go$')
[ -n "$go_files" ] && check "gofmt (changed files)" 1 gofmt -l $go_files

[ -n "$(changed '\.rs$')" ] && check "cargo fmt" 0 cargo fmt --all --check

[ -n "$(changed '\.tf$')" ] && check "terraform fmt" 0 terraform fmt -check -recursive

py_files=$(changed '\.py$')
if [ -n "$py_files" ] && { [ -f ruff.toml ] || [ -f pyproject.toml ]; }; then
  check "ruff (changed files)" 0 ruff check $py_files
fi

for f in $(changed '\.php$'); do
  check "php -l $f" 0 php -l "$f"
done

web_files=$(changed '\.(m?[jt]sx?|jsonc?|css)$')
if [ -n "$web_files" ] && { [ -f biome.json ] || [ -f biome.jsonc ]; } && command -v bunx >/dev/null 2>&1; then
  # shellcheck disable=SC2086
  check "Biome (changed files)" 0 bunx --no-install biome check --no-errors-on-unmatched --files-ignore-unknown=true $web_files
fi

if [ -n "$failed" ]; then
  printf '\npre-push: failed, nothing was pushed:%s\n' "$failed" >&2
  echo "Fix them, or push anyway once with OXY_SKIP_PRE_PUSH=1 git push (CI runs them all again)." >&2
  exit 1
fi
exit 0
