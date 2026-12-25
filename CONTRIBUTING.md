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
- `tools/check-bash32.sh`: every tracked `*.sh` and `bin/macopt` (add a new
  file with `git add` first) as the `/bin/bash` 3.2 macOS ships reads it:
  `/bin/bash -n` on each, then a search, one line at a time, for bash 4 and 5
  features (`declare -A`, `mapfile`, `${x,,}`, …) that 3.2 rejects only when
  the line runs or gets wrong without an error. CI runs the same command.
  The search knows nothing about quotes or here-documents: it can report
  text that only looks like code (reword it) and code gated on a newer bash
  version (write the 3.2 form alone), and it misses a feature split over
  two lines, behind an escaped `$`, right after a `'`, built at run time or
  on a line that starts with `#`, and a negative subscript outside `${ }`
  (`a[-1]=x`). Of `${x:offset:length}` it misses a length that is negative
  only once computed (`${x:1:0-1}`), may miss anything when the subscript
  holds `]` or the offset holds a `?`, a backtick, a `${ }` inside a `${ }`
  or parentheses more than two deep, and reports a length that starts with
  `-` and is not negative (`${x:0:-1+${#x}}`: write `${#x}-1`). The lines
  it must report ("bad") and must not ("ok") are in
  `tests/cases/bash32.txt`.
  Where `/bin/bash` is a newer bash, as on Linux, its `-n` says nothing
  about 3.2. No check sees that under `set -u` an empty `"${a[@]}"` stops
  3.2: write `${a[@]+"${a[@]}"}`.
- `tests/run.sh`: the read-only cases run on your Mac (items that act as
  soon as they open are left out). Cases that change the Mac
  (`# kind: write`) only run on CI. `TEST_JOBS=4 tests/run.sh` runs four
  read cases at a time. A case that a busy Mac can fail (it measures time,
  or the Mac itself) says so with a line `# alone: <why>`, and then runs with
  nothing beside it, as write cases always do.
- CI has two tiers. A pull request into `develop` runs every write case on
  four runners and walks every screen in English at 50 columns. A pull
  request into `main`, or a run started by hand from Actions › ci, also walks
  every screen in all three languages at 78 and 50 columns. The first full
  run with cases side by side took 43 minutes: 40 and 43 on the two Intel
  runners, 20 and 22 on the others, 4 to 8 of them for those walks. Only five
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
- CI runs as many read cases at once as the runner has cores, and two walks
  at once. A run started by hand can change both: `test_jobs` and
  `walk_jobs`.
- Follow the rules in [docs/repository-structure.md](docs/repository-structure.md):
  stock `/bin/bash` 3.2, no new dependencies, every change read back and
  undoable, sudo only through `auth_sudo` and `task_run`.
