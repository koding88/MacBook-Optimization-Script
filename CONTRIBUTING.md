# Contributing to macopt

Thanks for helping. Please read this page before opening a pull request.
Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).
Report a security problem privately, as [SECURITY.md](SECURITY.md) explains,
not in an issue.

## Branches

| Branch | What it is |
|---|---|
| `develop` | the next release; every pull request goes here; beta tags (`v2.0.0-beta.1`) |
| `main` | released versions only; it takes pull requests from `develop`; release tags (`v2.0.0`) |
| `feature/*`, `fix/*` | your work, in your fork |

Fork the repository, branch from `develop`, and open the pull request
against `develop`. CI must pass before it can be merged; a maintainer
approves CI runs for first-time and outside contributors.

## Commit messages

Every commit follows [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/):

```
type(scope): summary in the imperative, lower case, no full stop

Why the change is needed and anything a reviewer should know.
```

- **type:** `feat` (a new feature), `fix` (a bug fix), `docs`, `test`, `ci`,
  `build`, `refactor`, `perf`, `style`, `chore`, `revert`. Add `!` after the
  type or scope for a breaking change.
- **scope** (optional): the area, e.g. `core`, `menu`, `i18n`, `overview`,
  `usedmac`, `power`, `network`, `security`, `cleanup`, `ui`, `monitor`,
  `troubleshoot`, `display`, `tests`, `release`, `docs`, `assets`.
- The first line is at most 72 characters.

Examples:

```
fix(usedmac): do not crash on Macs without a battery
feat(cleanup): skip caches of apps that are running
docs: explain how to run the tests
```

Check your branch before pushing: `tools/check-commits.sh origin/develop`.
CI runs the same check on every commit of a pull request.

## Before you open a pull request

- `bash tools/check-i18n.sh`: every user-visible string has a key in
  `src/i18n/en.sh`, `vi.sh` and `zh.sh`.
- `tests/run.sh`: the read-only cases run on your Mac (items that act as
  soon as they open are left out). Cases that change the Mac
  (`# kind: write`) only run on CI.
- CI has two tiers. A pull request into `develop` runs every write case on
  four runners and walks every screen in English at 50 columns (14–28
  minutes in the runs before auto-cancel and side-by-side walks that did not
  wait for a runner). A pull request into `main`, or a run started by hand
  from Actions › ci, also walks every screen in all three languages at 78 and
  50 columns (30–40 minutes in the two full runs before them). Only five
  macOS jobs run at once, so a run may first wait for a runner.
  Changing a pull request's base to `main` starts no run: push a commit, or
  close and reopen it, so that the full run starts.
- A new push to a pull request cancels its run still in progress. To run the
  checks again, re-run the newest run: re-running an older one while the
  newest still runs is expected to cancel the newest (GitHub does not
  document it). If the newest run shows cancelled, re-run it.
- A pull request that only changes documentation (`*.md`, `docs/`, `assets/`,
  `LICENSE`, issue forms) runs no macOS job: the same checks pass on Ubuntu
  in about a minute.
- A run started by hand can walk side by side: `walk_jobs` (1 to 4) says how
  many walks run at once. Pull requests walk one at a time.
- Follow the rules in [docs/repository-structure.md](docs/repository-structure.md):
  stock `/bin/bash` 3.2, no new dependencies, every change read back and
  undoable, sudo only through `auth_sudo` and `task_run`.
