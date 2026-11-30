# Pre-push checks

`git push` runs the fast checks on your own machine first. A push that fails one never
reaches GitHub, so it never becomes a pull request, takes no CI slot and expels nobody
from the merge queue. It is the FIRST filter, not the gate: CI runs everything again,
because a hook can be skipped and differs per machine.

## How it turns on

Run `sh scripts/install-git-hooks.sh` once per clone: it sets `core.hooksPath` to the committed
`.githooks/`. This repo has no `package.json`, so nothing installs it for you. It does nothing
in CI or in a clone whose owner already chose another `core.hooksPath`.

## What it runs

`scripts/pre-push.sh`, on the files this push changes (against the remote branch, or against
the default branch for a new one), and only when the tool is installed: `gofmt -l`,
`cargo fmt --check`, `terraform fmt -check`, `ruff check`, `php -l`, and Biome when the repo has
a `biome.json`. Seconds, no network, no database. `sh scripts/pre-push.sh --all` runs the same
checks by hand.

- It fails closed only when a check fails. A missing tool, no base to compare with or an
  unexpected error lets the push through with a warning.
- The checks read the working tree, so they speak only for the commit that is checked out.
- `git push origin HEAD` is understood; deleting a branch and pushing a tag are never checked.

## Skipping

`OXY_SKIP_PRE_PUSH=1 git push` skips one push (`--no-verify` too). CI runs every check
regardless, so a skipped push only moves the failure to CI, where it costs a slot.

The Bun/Node version of this hook, for repos with a `package.json`, is in `OxyHQ/oxy`
(`scripts/pre-push.mjs`).
