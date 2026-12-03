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
  four runners and walks every screen in English at 50 columns (about 10–15
  minutes). A pull request into `main`, or a run started by hand from
  Actions › ci, also walks every screen in all three languages at 78 and 50
  columns (20–45 minutes).
- A pull request that only changes documentation (`*.md`, `docs/`, `assets/`,
  `LICENSE`, issue forms) runs no macOS job: the same checks pass on Ubuntu
  in about a minute.
- Follow the rules in [docs/repository-structure.md](docs/repository-structure.md):
  stock `/bin/bash` 3.2, no new dependencies, every change read back and
  undoable, sudo only through `auth_sudo` and `task_run`.
