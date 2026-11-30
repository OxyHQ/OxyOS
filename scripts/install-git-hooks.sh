#!/bin/sh
# Points this clone's hooks at the committed .githooks/ directory. Run once per clone:
#   sh scripts/install-git-hooks.sh
# It does nothing where hooks make no sense (CI, no .git) or where another
# core.hooksPath is already set.
[ -n "${CI:-}" ] && exit 0
git rev-parse --git-dir >/dev/null 2>&1 || exit 0
current=$(git config --get core.hooksPath 2>/dev/null)
[ "$current" = ".githooks" ] && { echo "hooks: already enabled."; exit 0; }
if [ -n "$current" ]; then
  echo "hooks: core.hooksPath is already \"$current\"; leaving it alone." >&2
  exit 0
fi
git config core.hooksPath .githooks
echo "hooks: pre-push checks enabled (OXY_SKIP_PRE_PUSH=1 skips one push)."
