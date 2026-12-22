# Security policy

## Supported versions

| Version | Supported |
|---|---|
| The newest stable release | yes |
| Betas (`2.x.y-beta.n`) | only until the stable release that follows them |
| 1.x (the old single-file script) | no |

A fix ships as a new release. Update with `U` in macopt,
`brew upgrade macopt`, or the install line in the README.

## Reporting a vulnerability

Please do **not** open a public issue, pull request or discussion.

Report it privately on GitHub: go to the
[Security tab](https://github.com/koding88/MacBook-Optimization-Script/security),
choose **Report a vulnerability**, and fill in the form. Only the maintainer
sees the report.

Please include:

- the macopt version (`macopt --version`), the Mac (Intel or Apple silicon)
  and the macOS version;
- the screen or command involved and the steps to reproduce it;
- what an attacker could do with it.

You will get a reply in the report. Once a fix is released, the advisory is
published and you are credited, unless you ask not to be.

## What counts

macopt runs commands with `sudo`, installs root jobs for the charge limit and
the open file limit, and downloads and installs its own updates, so these
matter most:

- a way to run commands as root, or as the user, that macopt did not intend;
- a download (install script, update, `nvme_smart` helper) used without its
  checksum check, or a way around that check;
- files macopt writes that other users can read or change;
- a change described as read-only or undoable that is not.

A change that macopt previews and you then confirm is not a vulnerability on
its own; if the preview was wrong or missing, it is.
