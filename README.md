<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo/macopt-dark.svg">
    <img src="assets/logo/macopt-light.svg" alt="macopt" width="270">
  </picture>
</p>

<p align="center">
  <b>Tidy up macOS, one key at a time.</b><br>
  A terminal app to check, tune and clean up a Mac: honest results, a preview
  before anything changes, and an undo for the settings it changes.
</p>

<p align="center">
  <a href="https://github.com/koding88/MacBook-Optimization-Script/releases"><img alt="Release" src="https://img.shields.io/github/v/release/koding88/MacBook-Optimization-Script"></a>
  <img alt="macOS 10.15 or later" src="https://img.shields.io/badge/macOS-10.15%2B-lightgrey?logo=apple">
  <img alt="Intel and Apple silicon" src="https://img.shields.io/badge/Intel%20%C2%B7%20Apple%20silicon-supported-lightgrey">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-lightgrey"></a>
</p>

<p align="center">
  <img src="assets/demo.gif" alt="macopt in a terminal: the main menu, Monitoring › CPU refreshing live, Quick optimize's plan for this Mac and the Put everything back list" width="760">
</p>

macopt 2 is a rewrite of the old single-file script. Most of the old
"optimizations" were dropped: on today's macOS they did nothing, or did harm.
What is left is a set of tools that say what they will do, show what they did,
and can put things back. The reasons for each item are in
[docs/research/feature-review.md](docs/research/feature-review.md).

## Install

```sh
curl -fsSL https://github.com/koding88/MacBook-Optimization-Script/releases/latest/download/install.sh | bash
```

This puts **macopt.app** in `/Applications` (or `~/Applications` when you
cannot write there; open it like any app, it runs macopt in Terminal) and the
**`macopt`** command in `/usr/local/bin` (your password is asked once if that
folder needs it; without the password, or on a standard account, the app is
installed all the same and only the command is not). The download is checked
against its `.sha256` before anything is written.

- **Betas:** add `-s -- --beta` after `bash` to get the newest release,
  [pre-releases](https://github.com/koding88/MacBook-Optimization-Script/releases)
  included.
- **One version:** add `-s -- --version 2.0.0` after `bash`.
- **Homebrew** (command only): `brew install koding88/tap/macopt`.
- **From source:** `git clone` the repository and run `./bin/macopt`.

**Update:** press `U` in macopt. It shows the newest release (a beta sees
betas and stable releases, a stable release only stable ones) and, for the
app, updates it after you type `y`, with no password; then open macopt
again. macopt also checks once a day when it starts, in the background, and
the menu says when a new version is out; set `MACOPT_NO_UPDATE_CHECK=1` to
turn that off. You can also run the line above again for the newest stable
release, or add `-s -- --beta` for the newest one, betas included. The
install line in a release's notes installs that release again. With Homebrew:
`brew upgrade macopt`; from a git clone: `git pull --ff-only`.

**Remove:** run the uninstaller inside the app (the installer prints the exact
command, with any folders you chose):

```sh
bash /Applications/macopt.app/Contents/Resources/macopt/uninstall.sh
```

Use `~/Applications/…` if the app went there. It first lists the changes
macopt keeps track of and has not put back, offers to put them back with
macopt (anything left stays after macopt is gone), names the ones it cannot
track, then asks. `--purge` also deletes macopt's
history and saved values; it is asked on its own, because Undo needs them.
With Homebrew: first press `R` in macopt (or run `macopt --restore-all`) to
put its changes back, then `brew uninstall macopt`; what is not put back
stays, a charge limit too.

## What it does

Type a group number, then an item number. `0` goes back, `Q` quits.

| Group | Items |
|---|---|
| **1 Overview** | Quick check · Used Mac check (SSD lifetime, battery age, locks) · Intel-only apps (Rosetta readiness: apps, plug-ins, /usr/local/bin; install Rosetta) · Time Machine · Export a diagnostic report |
| **2 Power & battery** | Energy mode · Keep awake · Sleep mode · Start up on lid open · Battery and charging · Charge limit · Why the Mac stays awake (with energy per app) · SMC/NVRAM reset guide · Hard drive protection · Sleep history (sleeps, wakes and battery drain) · Wake settings (network wake, Power Nap and the like, for battery and adapter apart) |
| **3 Network** | Network quality test · Flush DNS cache · DNS and interfaces · Renew DHCP lease · Wi-Fi diagnostics · TCP settings (advanced) |
| **4 Security** | Security status · Firewall · MDM check · Touch ID for sudo · Login and background items · Reset an app's privacy |
| **5 Cleanup** | Disk usage (and what sits outside your folders) · App caches · Developer caches · Old logs · Trash, large and old files · Uninstall an app fully · Snapshots, iPhone backups (deletes Time Machine local snapshots when asked) · .DS_Store on network drives · Spotlight · AI models |
| **6 Interface** | Animations · Dock · Liquid Glass · Finder, screenshots, keys (with smart quotes, dashes and autocorrect) · Windows, Mission Control (tiling on macOS 15+, Spaces order, menu bar icon spacing on macOS 14) · Settings profile (export these switches to a text file, import it on another Mac with a preview and undo) |
| **7 Monitoring** | CPU · GPU · Memory (and the apps using the most) · Battery · Disk · Network (and traffic per process) · Temperature (with the heat pressure level macOS reports) · Mac slow or hot (live) |
| **8 Troubleshooting** | Crashes and kernel panics · Restart a stuck service · Laggy Electron apps · Font problems (Safe Mode) · Repair home permissions · Verify the disk · Purge disk cache · Open file limit · TRIM for SATA SSDs · Run periodic scripts |
| **9 Displays** | Display info and modes · Change resolution (reverts after 15 s unless kept) · HiDPI on external displays |

`A` About · `H` History · `L` Language (English, Tiếng Việt, 中文) ·
`R` Put everything back · `O` Quick optimize · `U` Update.

**Quick optimize** looks at the Mac and lists only the steps it needs, with
what each would change or free: Spotlight indexing and TCP `delayed_ack` back
to the default (left alone when you set them through macopt) and hard drive
protection back on (each kept for `R`), caches of installed apps that are not
running, logs older than 7 days, the firewall on if it is off, npm, Homebrew,
DerivedData (with the results of past test runs) and unavailable simulators,
downloaded installers and macOS installer apps that came more than 30 days ago
to the Trash (each one named), and the Interface recommended set. Every step
is picked; type a number to leave one out. One sentence names what the picked
steps delete for good, then `y` runs them all through each item's own screen,
with one admin prompt when a step needs it.

### How it treats your Mac

- **Runs as you.** Starting it with `sudo` is refused. A step that needs admin
  rights asks once per session (password, or Touch ID if sudo uses it); the
  password is never stored, and the rights end when macopt quits. Where sudo
  asks for the password for every single command (`timestamp_timeout=0`),
  these steps cannot run, and macopt says so.
- **Shows before it changes.** An action explains what it will change before
  it runs. Cleanup shows what it found and how big it is before deleting; old
  installers, builds, large files, old downloads, uninstalled apps and the
  Xcode extras you pick (old DeviceSupport folders, Archives) go to the
  Trash, so Put Back works. Files from iCloud Drive leave the Trash for good
  after 30 days. Simulator runtimes are only listed, with where Xcode removes
  them. For an app already deleted you pick its bundle ID from those no
  installed app, running app or background job has; macopt cannot prove
  nothing else uses the files, so it says so, and never touches containers.
  IDs with fewer than three parts (`com.example`) are not listed. Sizes are
  the space a file takes on the disk, and an old download's age is the day it
  was created: macOS keeps no reliable "last opened" date. Files added or
  changed in the last 7 days are not listed as old downloads. Build folders
  can instead be left out of Time Machine: only the ones you pick, kept for
  Undo and `R`, and a mark macopt did not add is never removed. A tool that
  deletes and remakes the folder (`npm ci`) brings it back into the backup.
  App caches leaves a folder alone, and says why, where it knows of more than
  a cache in it: the folders of JetBrains IDEs and Android Studio (Local
  History), unsaved work, files not uploaded yet, browser logins. The caches
  of Deno, Go and Playwright are emptied except for what these tools would not
  make again: data and typed history kept by Deno, inputs found by
  `go test -fuzz`, browser profiles of Playwright's own tools.
  The stores of developer tools (npm, pnpm, Go, Homebrew, uv, bun, Hugging
  Face) are cleaned only by each tool's own command; for Docker that is its
  build cache unused for 7 days and untagged images, never containers,
  volumes or tagged images.
  AI models shows what Ollama, Hugging Face, PyTorch Hub, Whisper, LM Studio,
  Claude Code and Codex keep and how big it is; only Ollama and Hugging Face
  models can be deleted there, with `ollama rm` and `hf cache rm`, from a list
  where nothing is picked, after a warning that a model must be downloaded
  again.
- **Real results.** Every step shows its own exit status (`✓`, or `✗` with
  the error). Nothing reports a success it did not see.
- **Undo.** Most settings keep their original value before they change, and
  the same screen puts it back. Where that is not possible the screen says so
  first: a privacy reset, caches and AI models deleted for good, an emptied
  Trash, deleted Time Machine local snapshots, installing Rosetta. *Start up
  on lid open* and *TRIM* save no original value, and TCP changes last until
  a restart. `H` lists the newest changes; the older ones stay in the history
  file.
- **Read-only where it should be.** The MDM check only reads; macopt never
  renews or removes a management profile and never edits `/etc/hosts`.

## Supported Macs

macOS 10.15 Catalina to macOS 27, on Intel Macs (with or without the T2 chip)
and Apple silicon. Nothing to install first: macopt runs on the `bash` 3.2
that comes with macOS.

Items that do not fit your Mac stay in the menu, greyed out, with the reason:
for example *Charge limit* hands over to System Settings on Apple silicon
with macOS 26.4 and later, *Laggy Electron apps* only applies to macOS 26, and *TRIM* is for Intel
Macs with a third-party SATA SSD.

Changes are tested on GitHub's macOS 15 and 26 machines (Apple silicon and
Intel) before they are merged, where such a machine can make them. Some are
checked against stand-in commands only, among them Wake settings, menu bar
icon spacing on macOS 14, installing Rosetta and deleting AI models. Not
covered by those tests: macOS 10.15–14, T2 Macs, real batteries and
displays. Reports from those Macs are welcome.

## FAQ

**Will it make my Mac faster?**
Not by magic. It finds what actually slows a Mac down (a full disk, an app
holding the CPU, heat, a stuck service, apps that lag on macOS 26) and helps
fix that. Tricks with no measurable effect, such as purging memory, are not
sold as speed-ups.

**Why does the app open Terminal?**
macopt is a terminal program; the app is a shortcut that opens it in a
Terminal window. Typing `macopt` does the same.

**Is it signed by Apple?**
No. The install script checks the download's checksum, and each release is
built by GitHub Actions with a signed record of where it came from:

```sh
gh attestation verify macopt.tar.gz --repo koding88/MacBook-Optimization-Script
```

**Can I put everything back?**
Most of it. Press `R` (or run `macopt --restore-all`): macopt lists every
change it keeps track of, asks once, and runs each screen's own Undo, one
after the other; whatever does not go back is listed at the end. Without
admin rights, the steps that need none still go back. A display resolution
is put back on its own screen, because you have to see the trial. The few
things that cannot be undone say so before they run.

**Why is System Data so big, and can macopt shrink it?**
Storage settings puts there whatever it cannot place elsewhere, and its
number cannot be rebuilt from outside. *Disk usage › Outside your folders*
only reads: it shows macOS's own volumes, then the big system folders it can
measure without a password (sleep image, system log, system downloads,
temporary files, iOS updates, Xcode device support; the Spotlight index is
named but cannot be read), each with what it is and which screen deals with
it. It deletes nothing there.

**Where does it keep its files?**
History and saved values in `~/Library/Application Support/macopt`, the
language in `~/.config/macopt/config`. Plain text, readable only by you.
Four items also write to a system folder, with your password, and put it back
when you undo them: *Charge limit* and *Open file limit* in
`/Library/LaunchDaemons` (the first also in `/Library/PrivilegedHelperTools`),
*Touch ID for sudo* in `/etc/pam.d`, *HiDPI on external displays* in
`/Library/Displays`.

**Does it collect data?**
No. macopt sends nothing about you anywhere. The network quality test talks
to Apple's test servers, as macOS's own `networkQuality` does. The diagnostic
report is a text file you can read before sharing, with personal data left
out.

## Parts worth knowing

**SSD lifetime counters.** The *Used Mac check* reads data written, power
cycles and wear through a small read-only program,
[`helpers/nvme_smart.c`](helpers/nvme_smart.c), using Apple's public IOKit
API. macopt builds it when the Command Line Tools are installed, otherwise it
uses the copy built by the release (`helpers/bin/nvme_smart`, also attached
to each release), checked against its `.sha256`. Where that copy came from
can be checked:

```sh
gh attestation verify nvme_smart --repo koding88/MacBook-Optimization-Script \
  --signer-workflow koding88/MacBook-Optimization-Script/.github/workflows/release.yml
```

**Charge limit service.** Apple silicon Macs before macOS 26.4 have no
built-in charge limit, and an SMC reset can clear an Intel Mac's, so on those
Macs *Charge limit* installs one small root job,
`/Library/LaunchDaemons/com.github.koding88.macopt.charge.plist`, that runs
once a minute and only writes the charging keys. Removing the limit removes
the job and turns normal charging back on. On Apple silicon with macOS 26.4
and later macopt opens System Settings › Battery instead; Intel Macs keep
using the service. Where the firmware locks the charging keys, the screen
says so.

**Open file limit service.** *Open file limit* installs a second root job,
`/Library/LaunchDaemons/com.github.koding88.macopt.maxfiles.plist`. It runs
once at each start, only sets the limit with `launchctl limit maxfiles`, and
goes away with Undo.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and
[docs/repository-structure.md](docs/repository-structure.md).

The old single-file script (Intel v1.6) is kept in git history and in the
[v1.6 release](https://github.com/koding88/MacBook-Optimization-Script/releases/tag/v1.6).

## License

[MIT](LICENSE) © 2023-2026 koding88
