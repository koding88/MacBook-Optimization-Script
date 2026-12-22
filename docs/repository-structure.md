# Repository structure

```
MacBook-Optimization-Script/
├── bin/
│   └── macopt                  entry point, argument parsing, main loop
├── src/
│   ├── core/
│   │   ├── theme.sh            palette, group hues, glyphs, width, disp_width, trunc_text
│   │   ├── log.sh              rule / section / box / bar / kbd / kv / note / wrap_text
│   │   ├── system.sh           read-only machine facts and live stats for the header
│   │   ├── metrics.sh          read-only collectors: CPU, GPU, memory, battery, disk, network, heat, top apps
│   │   ├── smc.sh              read-only SMC values through src/jxa/smc.js (no root)
│   │   ├── power.sh            power flow, charge limit, sleep blockers; pmset/nvram helpers and the charge service files
│   │   ├── usedmac.sh          read-only collectors for the Used Mac check (SMART tiers, battery age)
│   │   ├── checks.sh           read-only collectors: security settings, MDM, launchd items, Time Machine, app architectures (apps, plug-ins, programs), network details, diagnostic reports, Electron apps
│   │   ├── netsec.sh           firewall and Touch ID for sudo helpers; DHCP and TCP readers
│   │   ├── clean.sh            cleanup helpers: sizes, the number picker, running apps, guarded delete, Finder trash
│   │   ├── tweak.sh            defaults switches with saved originals and undo (Interface group, Quick optimize)
│   │   ├── platform.sh         chip, macOS version, battery; item_req (grey-out rules)
│   │   ├── state.sh            atomic file writes, language config, history, saved values
│   │   ├── update.sh           new version check (daily, cached), channel, install kind, app update
│   │   ├── i18n.sh             detection, picker, persistence, t()
│   │   ├── ui.sh               header, prompt, quit
│   │   └── action.sh           sudo once per session, task_run, result card
│   ├── i18n/
│   │   ├── en.sh
│   │   ├── vi.sh
│   │   └── zh.sh
│   ├── jxa/
│   │   ├── smc.js              read-only AppleSMC reader (osascript -l JavaScript)
│   │   ├── charge.js           the only SMC writer: charging keys only, run as root by the charge service
│   │   ├── displays.js         read-only list of displays and modes, hidden HiDPI included
│   │   ├── appids.js           read-only: which bundle IDs have an app installed (LaunchServices)
│   │   ├── setmode.js          tries a display mode for this process only, keeps it on request
│   │   ├── nvme_smart.js       SSD SMART log via an exported NVMeSMARTLib thunk (fallback)
│   │   └── releases.js         read-only: the GitHub releases JSON as tag + pre-release lines
│   ├── menu.sh                 groups + items as data, two-level renderer, dispatch
│   └── screens/
│       ├── about.sh
│       ├── history.sh
│       ├── restore.sh          Put everything back (key R, --restore-all): each screen's Undo in a row
│       ├── quickopt.sh         Quick optimize (key O): a plan of what this Mac needs, run through each screen's own functions
│       ├── update.sh           key U: newest version, updates macopt.app or names the command
│       ├── network.sh          Flush DNS cache, network quality, DNS and ports, DHCP, Wi-Fi details, TCP
│       ├── cleanup.sh          .DS_Store on network drives (with undo)
│       ├── clean_cache.sh      App caches, developer caches (and Xcode extras), old logs
│       ├── clean_files.sh      Trash, installers, build folders (to the Trash or out of Time Machine), large files, old downloads; uninstall an app, or the files of one already deleted
│       ├── clean_info.sh       Disk usage (and outside your folders), snapshots (deletes Time Machine local ones), device backups, Spotlight
│       ├── clean_ai.sh         AI models: sizes of models and agent data; ollama rm and hf cache rm
│       ├── monitor.sh          Monitoring group (live screens, "Mac slow or hot")
│       ├── security.sh         Security status, MDM check, launchd items (read-only); shared "What to do" advice and view_static
│       ├── security_set.sh     Firewall, Touch ID for sudo
│       ├── tcc.sh              Reset an app's privacy permissions
│       ├── overview.sh         Quick check, Time Machine, Intel-only apps and Rosetta install, diagnostic report
│       ├── power.sh            Battery and charging, why the Mac stays awake, SMC/NVRAM guide, sleep history (read-only)
│       ├── power_set.sh        Energy mode, keep awake, sleep mode, lid open, charge limit, HDD protection, wake settings
│       ├── fix.sh              Troubleshooting: crashes and panics, font/safe mode guide, Electron lag (26.x)
│       ├── fix_set.sh          Troubleshooting: restart a service, home permissions, verify disk, purge, open file limit, TRIM, periodic
│       ├── ui.sh               Interface: animations, Dock, Liquid Glass, Finder/screenshots/keyboard/typing, windows, Mission Control and menu bar spacing; settings profile export and import
│       ├── display.sh          Displays: info and every mode
│       ├── display_set.sh      Displays: change resolution (15 s auto-revert), HiDPI overrides
│       └── usedmac.sh          Used Mac check: SSD, battery, locks, timeline, flags
├── helpers/
│   ├── launcher.c              macopt.app's program: opens Terminal on macopt (built by the release)
│   └── nvme_smart.c            read-only SSD SMART reader (public IOKit API); built on demand
├── install.sh                  installs macopt.app (it holds macopt) and /usr/local/bin/macopt
├── uninstall.sh                removes them; lists changes not put back yet and offers Put everything back
├── .github/workflows/
│   ├── ci.yml                  checks and tests on GitHub's macOS runners (pull requests, runs by hand)
│   ├── ai-review.yml           a second opinion from Ollama Cloud on pull requests from this repository's own branches (advice only)
│   ├── demo.yml                records the README's GIF (tools/demo.tape) on a macOS runner: by hand, or a pull request that changes it
│   └── release.yml             Release button: version, build, attest, publish, Homebrew formula
├── tests/
│   ├── run.sh                  runs the cases (all, or the ones named); write cases only on GitHub's runners
│   ├── lib.sh                  helpers for the cases: check, eq, drive, last_rc (History's last result)
│   ├── fake.sh                 read cases: fake commands first on PATH; app runs macopt's functions on them
│   ├── drive.py                types into macopt in a pseudo-terminal like a person
│   └── cases/                  one file per case; its first line says "# kind: read" or "# kind: write"
├── tools/
│   ├── check-i18n.sh           key parity + missing-key check
│   ├── check-commits.sh        Conventional Commits check
│   ├── check-bash32.sh         /bin/bash -n, then a line-by-line search for bash 4 and 5 features the stock /bin/bash 3.2 rejects or gets wrong (blind to quotes: it can report text that looks like code, and misses a feature split over lines); its test lines: tests/cases/bash32.txt
│   ├── next-version.sh         the next release version from tags and commits
│   ├── release-notes.sh        release notes from commits
│   ├── build-release.sh        the release files (tarball with the version and helper, app parts)
│   ├── ai-review.py            the AI review: numbered diff to the model, line comments back
│   ├── logo.py                 logo SVGs, the About rows, the app icon
│   ├── width.py                the tests' check that no recorded line is wider than the terminal
│   └── demo.tape               the README's GIF, recorded with vhs by demo.yml
├── docs/
│   ├── repository-structure.md
│   └── research/               evidence and decisions (Vietnamese); not shipped in releases
│       ├── feature-review.md   the report: feature verdicts per chip and macOS, author decisions
│       ├── verification/       online verification notes with sources
│       └── chip-review/        per-area command reviews
├── assets/
└── README.md
```

## Rules

1. `bin/macopt` only wires things together. No UI strings, no command logic.
2. `src/core/*` is generic. It must never know about a specific action.
3. `src/menu.sh` is data: one row per item. Rendering and dispatch are generic.
4. All user-visible text lives in `src/i18n/*.sh` behind `K_` keys.
5. `t <key>` resolves a key. A missing key prints the key itself, and
   `tools/check-i18n.sh` fails.
6. `docs/research/` is the evidence behind each feature: the report with the
   author's decisions (`feature-review.md`, in Vietnamese) and per-topic notes
   with sources. Code comments cite it. It is left out of release archives.
7. macopt runs as the user. Only the commands that need root go through
   `sudo -n`, after `auth_sudo` has asked once for the session. Starting
   macopt itself with sudo is refused.
8. Every command that changes something runs through `task_run`, so its real
   exit status is shown and recorded. Nothing reports success it did not see.
9. macopt's own files (`state.sh`) are plain text, mode 600, written with
   `file_write` (temp file + `mv`), read line by line, never sourced. A saved
   value is checked against an allowlist before it is used.

## Item row format

```
<group>|<label key>|<requirement tokens>|<desc key>|<function>
```

- `group` is 1–9, an index into `MENU_GROUPS` plus one. Rows stay sorted by
  group; an item's number is its place inside the group.
- `requirement tokens` decide whether the item can run on this Mac. They are
  checked in order and documented at `item_req` in `src/core/platform.sh`:
  `as`, `intel`, `batt`, `min:1500`, `upto:14`, `cmd:<name>`, `autoboot`,
  `lpm`, `sms`, `todo`. An item that fails stays in the list, greyed out, with the
  reason instead of its description; typing its number only shows the reason.
- `desc key` is the short description shown next to an available item.
- `function` is called when the item is chosen. `CUR_G` and `CUR_ITEM` are
  set first, so `act_open` can draw the breadcrumb.

The group screen uses letter keys from `APP_KEYS` (About, History, Language,
Put back, Quick optimize, Update, Quit). Inside a group, `0` goes back and `Q` quits.

## Rendering

- `menu_prepare` builds every line once per language and width; a redraw only
  prints cached strings.
- Widths use `disp_width` (CJK and emoji = 2 cells) and `vis_width` (the same,
  ignoring colour codes). `trunc_text` cuts text to a width with `…`;
  `wrap_text` wraps by words and cuts words that are too long by character.
- The width comes from `stty size` on `/dev/tty` (`COLUMNS` overrides), clamped
  to 50–78.

## Writing an action screen

```bash
screen_example() {
    local rc
    act_open "$(t K_example_body)"                 # breadcrumb + explanation
    auth_sudo || { act_cancel "$(t K_auth_fail)"; return 0; }   # only if root is needed
    task_run "$(t K_example_step)" sudo -n some-command --flag
    rc=$?
    act_result "$rc" K_act_run "$(t K_example_ok)" # card + history + pause
}
```

A read-only screen that refreshes by itself uses `mon_live <collect fn> <draw
fn> <seconds>` (`src/screens/monitor.sh`): the collector sets globals, the
draw function prints from them, and the frame is redrawn in place until Enter.
Without colour or with `--no-clear` it draws once. A screen that is read once
uses `view_static <collect fn> <draw fn>` (`src/screens/security.sh`); a draw
function that judges something calls `adv <colour> <text>` per problem and
ends with `adv_draw`, which prints the "What to do" list.

To make a change undoable, save the old value with `saved_set` before
writing, and on undo read it with `saved_get`, check it against the values the
setting allows, write it back, read it again to confirm, then `saved_del`.
`src/screens/cleanup.sh` is the reference. An undo that also forgets a value
it finds missing or unusable takes it from `SAVED_VAL` after `saved_get`, not
from a `$( )`: a Ctrl-C ends the `$( )`, and nothing read is not nothing kept.

## Adding an item

1. Add `K_it_<name>` (and `K_it_<name>_d` once it is built) to all three
   language files.
2. Add one row to `ITEMS` in `src/menu.sh`, in its group, with `todo` until
   the screen exists.
3. Run `bash tools/check-i18n.sh`.
