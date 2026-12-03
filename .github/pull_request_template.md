## What and why

<!-- What this changes and why it is needed. Link the issue: "Fixes #123". -->

## How it was tested

<!-- Mac (Intel or Apple silicon), macOS version, and what you ran or opened. -->

## Checklist

- [ ] The pull request is against `develop`.
- [ ] Commits follow [Conventional Commits](https://github.com/koding88/MacBook-Optimization-Script/blob/develop/CONTRIBUTING.md#commit-messages) (`tools/check-commits.sh origin/develop` passes).
- [ ] `bash tools/check-i18n.sh` passes: every user-visible string is in `en.sh`, `vi.sh` and `zh.sh`.
- [ ] `tests/run.sh` passes on my Mac.
- [ ] Stock `/bin/bash` 3.2, no new dependencies; every change is read back and can be undone; sudo only through `auth_sudo` and `task_run` ([repository structure](https://github.com/koding88/MacBook-Optimization-Script/blob/develop/docs/repository-structure.md)).
