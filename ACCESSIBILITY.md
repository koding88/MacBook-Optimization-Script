# Accessibility

macopt is a terminal program, so it works with what Terminal (or another
terminal app) and macOS already give you: font size, contrast, zoom and
VoiceOver. This page says what macopt does on top of that, what has not been
tested, and how to tell us when something gets in your way.

## What macopt does

- **Keyboard only.** Every screen is used by typing a number or a letter and
  pressing Enter. There is no mouse input and no key that must be held.
- **Colour is never the only signal.** Results say *Done* or *Failed* in
  words next to ✓ or ✗; usage bars print their percentage next to them; items
  that do not fit your Mac stay in the menu with the reason written out.
- **No colour on request.** Set [`NO_COLOR`](https://no-color.org) (for
  example `NO_COLOR=1 macopt`) and macopt prints plain text. Without colour,
  the spinner is not drawn and live screens (Monitoring) draw once instead of
  refreshing; press Enter to go back, then open the item again for new
  numbers.
- **Plain symbols on request.** Set `MACOPT_ASCII=1` (for example
  `MACOPT_ASCII=1 macopt`) and box lines, bullets, bars and the spinner are
  drawn with ASCII characters such as `+`, `-`, `|`, `*` and `#`; About
  leaves out its block-letter logo. Use it when your terminal draws East
  Asian Ambiguous characters wide (Terminal › Settings › Profiles ›
  Advanced, or the same setting in iTerm2): there each box line takes two
  cells and every frame wraps. macopt does the same by itself when
  `TERM=dumb`.
- **No screen clearing.** `macopt --no-clear` adds output below the previous
  screen instead of clearing it, so everything stays in the scrollback and a
  screen reader does not lose its place. Live screens draw once here too.
- **Large text.** Screens fit terminals from 50 to 78 columns wide, so you
  can make the font large. CI opens every screen at 50 and at 78 columns.
- **Three languages.** English, Tiếng Việt and 中文: press `L`, or start
  with `macopt --lang en` (or `vi`, `zh`).
- **Time to decide.** Nothing changes until you type a choice and press
  Enter. Deleting files and risky changes also ask for `y` first; switches,
  Undo and small actions such as *Flush DNS cache* or the diagnostic report
  start as soon as you choose them. The one timed step
  is *Change resolution*: if you do not keep the new resolution within
  15 seconds it goes back, because the screen might be unreadable.

## Known limitations

- **Not tested with VoiceOver** or other screen readers yet. Reports are very
  welcome.
- Screens use Unicode symbols (box lines, `█░` bars, `›`, `·`, and a braille
  spinner when colour is on). A screen reader may read some of them aloud;
  `NO_COLOR` and `--no-clear` cut down the noise; `MACOPT_ASCII=1` replaces
  the box lines, bullets and bars, but not the symbols inside the text.
- With East Asian Ambiguous characters drawn wide, `MACOPT_ASCII=1` keeps the
  boxes whole and ends a shortened line with `~`, but the `…` that starts a
  shortened path in *Clean files*, the `—`, `·`, `×`, `→`, `°`, `–`, `≈`,
  `≥` and quotation marks inside the text, and some Vietnamese letters
  (`à`, `é`, `ê`, `đ` and others) still take two cells each, so a line that
  fills the width can still wrap.
- Below 50 columns macopt still draws at 50, so lines wrap.
- The 15-second limit for a new display resolution cannot be made longer.
- The demo GIF in the README has a text description, but no captions or
  transcript of the steps it shows.

## Report a barrier

Open an [issue](https://github.com/koding88/MacBook-Optimization-Script/issues/new/choose)
or a [discussion](https://github.com/koding88/MacBook-Optimization-Script/discussions),
in English or Vietnamese, or email **duongngocanh2k03@gmail.com** if you
prefer not to post in public. Tell us the screen, what got in the way, and
the terminal and any assistive tool you use. You do not need to share
anything about yourself, and screenshots are optional.

Reports get the `accessibility` label. A barrier that stops you from using a
feature is handled like a bug.
