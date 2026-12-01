# macopt — MacBook Optimization Script

A terminal UI for macOS maintenance, rebuilt from the ground up.

> **Status: in development.** Real commands are being added group by group.
> Items that are not built yet, or that do not fit your Mac, stay in the menu
> greyed out with the reason next to them. What runs today: the whole
> *Monitoring* group (live, read-only, with SMC temperature sensors and fans);
> the *Used Mac check* (lifetime SSD counters, battery age, locks); in *Overview*, the quick check, Time
> Machine, Intel-only apps and the diagnostic report; *Security status* and
> the read-only *MDM check* and *Login and background items*; the whole
> *Power & battery* group (energy mode, keep awake, sleep mode, start up on
> lid open, charge limit and hard drive protection, all with undo, plus the
> read-only battery, sleep and SMC/NVRAM screens); in *Network*, network quality, DNS/ports and Wi-Fi details; *Crashes and panics* and the *font/safe mode guide*; *Laggy Electron apps* (macOS 26); *Display info*;
> *Flush DNS cache*; and *.DS_Store on network drives* (with undo).

```
  ╭──────────────────────────────────────────────────────────────────────────╮
  │  ◆ macopt  Tối ưu MacBook                                   v0.3.0 · VI  │
  │  Mac14,10 · Apple M2 Pro · 32 GB · macOS 13.2 · Đã chạy 14 ngày 1 giờ    │
  │                                                                          │
  │  Ổ đĩa █████░░░░░  48%   Bộ nhớ █████████░  85%   Pin ████████░░  80%    │
  ╰──────────────────────────────────────────────────────────────────────────╯

   1  ● Tổng quan        Kiểm tra nhanh, máy cũ, báo cáo
   2  ● Nguồn & pin      Chế độ năng lượng, ngủ, sức khỏe pin
   3  ● Mạng             DNS, Wi-Fi, chất lượng mạng
   4  ● Bảo mật          Tường lửa, MDM, Touch ID, app chạy nền
   5  ● Dọn dẹp          Dung lượng, cache, log, gỡ app
   6  ● Giao diện        Hiệu ứng, Dock, Finder, bàn phím
   7  ● Giám sát         CPU, GPU, bộ nhớ, pin, ổ đĩa, nhiệt
   8  ● Khắc phục sự cố  Crash, dịch vụ treo, công cụ nâng cao
   9  ● Màn hình         Độ phân giải, HiDPI cho màn rời

  ────────────────────────────────────────────────────────────────────────────
   A  Giới thiệu    H  Lịch sử    L  Ngôn ngữ    Q  Thoát
  Gõ số rồi nhấn Enter

  ❯
```

The disk, memory and battery bars are read-only (`df`, `vm_stat`, `pmset`) and
are read again each time a screen is drawn; inside a Monitoring screen they
refresh with it. Memory uses the same formula as
Activity Monitor's "Memory Used" (app memory + wired + compressed).

## Menu

Two levels: type a group number, then an item number. `0` goes back, `Q`
quits from anywhere.

| # | Group | Items |
|---|---|---|
| 1 | Overview | **Quick check · Used Mac check** · **Intel-only apps · Time Machine · Diagnostic report** |
| 2 | Power & battery | **Energy mode · Keep awake · Sleep mode · Start up on lid open · Battery and charging · Charge limit · Why the Mac stays awake · SMC/NVRAM guide · Hard drive protection** |
| 3 | Network | **Network quality · Flush DNS cache · DNS and interfaces** · DHCP · **Wi-Fi** · TCP (advanced) |
| 4 | Security | **Security status** · Firewall · **MDM check** · Touch ID for sudo · **Login and background items** · App privacy reset |
| 5 | Cleanup | Disk usage · App caches · Developer caches · Old logs · Trash/installers/builds · Uninstall · Snapshots · **.DS_Store on network drives** · Spotlight |
| 6 | Interface | Animations · Dock · Liquid Glass · Finder, screenshots, keys |
| 7 | Monitoring | **CPU · GPU · Memory · Battery · Disk · Network · Temperature · Mac slow or hot** |
| 8 | Troubleshooting | **Crashes** · Restart a stuck service · **Laggy Electron apps · Fonts** · Home permissions · Verify disk · Purge · Open file limit · TRIM · periodic |
| 9 | Displays | **Display info and modes** · Change resolution · HiDPI on external displays |

`A` About · `H` History · `L` Language · `Q` Quit.

Why each item exists, and what it does on Intel and Apple silicon Macs, is in
`docs/research/feature-review.md`.

## How actions run

- macopt runs as you. Starting it with `sudo` is refused.
- An action that needs admin rights asks once per session (password, or Touch
  ID if sudo is set up for it); macopt keeps the sudo timestamp fresh while it
  runs and never stores the password.
- Each step shows its real exit status (`✓`, or `✗ (exit code N)` with the
  command's last lines). Nothing reports success it did not see.
- Settings macopt changes are saved first, so they can be put back exactly.
- Every run is recorded in `~/Library/Application Support/macopt/history.tsv`
  (press `H`). macopt's files are plain text, mode 600, written atomically and
  never executed.

## Languages

Chosen on first run, saved to `~/.config/macopt/config`, switchable later with `L`.

| Code | Language |
|------|----------|
| `en` | English |
| `vi` | Tiếng Việt |
| `zh` | 中文 (简体) |

Override per run: `./bin/macopt --lang zh`.

## Requirements

- macOS 10.15 Catalina or later (`bash` 3.2 is enough, no Homebrew needed)
- A terminal with UTF-8; 256 colours look best, 16 work, `NO_COLOR=1` turns
  colour off

## Run

```bash
git clone https://github.com/koding88/MacBook-Optimization-Script.git
cd MacBook-Optimization-Script
./bin/macopt
```

Flags:

```bash
./bin/macopt --lang vi      # start in Vietnamese
./bin/macopt --no-clear     # keep scrollback (good for logs, demos)
./bin/macopt --version
```

### The SSD helper (Used Mac check)

Lifetime SSD counters (data written, power cycles, wear) come from a small
read-only C program, `helpers/nvme_smart.c`, that uses Apple's public IOKit
NVMe SMART API. macopt tries, in order:

1. build it from that source into `~/Library/Application Support/macopt/helpers`
   when the Command Line Tools are installed (`xcode-select --install`);
2. the prebuilt universal copy shipped in the release tarball
   (`helpers/bin/nvme_smart`), built by GitHub Actions from the tagged commit.
   macopt compares it with its `.sha256`, which only catches a damaged copy,
   not a swapped one; it does not run the attestation check for you. Check
   where it came from yourself:

   ```bash
   gh attestation verify helpers/bin/nvme_smart \
     --repo koding88/MacBook-Optimization-Script \
     --source-ref refs/tags/vX.Y.Z \
     --signer-workflow koding88/MacBook-Optimization-Script/.github/workflows/release.yml
   ```

   A copy downloaded through a browser carries the quarantine flag and is
   skipped (it is not notarised). After verifying it, clear the flag with
   `xattr -d com.apple.quarantine helpers/bin/nvme_smart`.
3. JXA (`osascript`), which relies on an undocumented Apple symbol;
4. only the Verified/Failing status from `diskutil`.

The screen says which one it used.

### The charge limit service

Apple silicon Macs before macOS 26.4 have no built-in charge limit, and an
SMC reset can clear an Intel Mac's `BCLM`. *Charge limit* therefore installs
one small launchd job that runs as root once a minute:

- `/Library/LaunchDaemons/com.github.koding88.macopt.charge.plist`
- `/Library/PrivilegedHelperTools/com.github.koding88.macopt.charge.js` (a copy
  of `src/jxa/charge.js`)

Both belong to root, in folders only root can write (macopt checks that
before installing), so nothing running as you can change what the service
runs. (Like every admin step macopt takes, installing and removing it run
macopt's own files with sudo.)
`charge.js` writes only the charging keys: `CHTE`, `CH0B`, `CH0C` on Apple
silicon (charging stops at the limit, starts again 5% below it), `BCLM` and
`BFCL` on Intel. It never cuts the adapter (`CHIE`). Removing the limit stops
the job, turns normal charging back on, puts Intel's previous `BCLM` back and
deletes both files. On macOS 26.4 or later, macopt opens System Settings ›
Battery instead, for macOS's own Charge Limit. Firmware that ships with
macOS 15.8, 26.7 and 27 locks these keys; there the item says so.

## Structure

```
bin/macopt              entry point
src/menu.sh             groups + items as data, two-level renderer, dispatch
src/core/               theme, layout, system facts, platform rules, state, i18n, ui, actions
src/screens/            one file per group of action screens
src/i18n/               en · vi · zh
tools/check-i18n.sh     translation guard
docs/research/          research and decisions behind the feature list
```

See `docs/repository-structure.md` for the rules and how to add an item.

## Roadmap

1. **Foundations** — real exit codes, history, undo store, sudo once per
   session, grey-out rules, two-level menu. *(this branch)*
2. Read-only groups: Overview, Monitoring, Security, MDM.
3. Power & battery.
4. Cleanup (always a dry run first, a whitelist, files go to the Trash).
5. Interface and Displays.
6. Self-update.

## Legacy

The previous single-file script (Intel v1.6) is no longer in the tree. It is
kept in git history and in the [Intel v1.6 release](https://github.com/koding88/MacBook-Optimization-Script/releases/tag/v1.6).

## License

MIT
