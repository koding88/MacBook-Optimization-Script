# demo.tape — the GIF at the top of the README, recorded by
# .github/workflows/demo.yml with charmbracelet/vhs on a GitHub macOS runner:
# the main menu, a live Monitoring screen, Quick optimize's plan and Put
# everything back's list. Nothing is changed.
#   vhs tools/demo.tape   → assets/demo.gif

Output assets/demo.gif

Set Shell "bash"
Set FontSize 15
Set Width 1060
Set Height 760
Set Padding 18
Set Framerate 15
Set TypingSpeed 90ms
Set Theme "Builtin Dark"

# What a user types once macopt is installed: "macopt" runs this checkout,
# in English, with the daily update check off (a runner has no reason to
# ask GitHub for a newer macopt in the middle of the recording). The
# runner's Homebrew is huge and `brew cleanup` took over 5 minutes (run
# 46785053898): with only macOS's own folders in PATH (all macopt needs),
# Homebrew and the other developer tools are left out of the plan.
Hide
Type `export MACOPT_NO_UPDATE_CHECK=1 PATH=/usr/bin:/bin:/usr/sbin:/sbin PS1='$ '; alias macopt="$PWD/bin/macopt --lang en"; clear` Enter
Sleep 500ms
Show

# Group descriptions are only on the main menu: waiting for one of them
# means the main menu is drawn, not a group menu with the same prompt.
Type "macopt" Sleep 400ms Enter
Wait+Screen@30s /HiDPI on external displays/
Sleep 2.5s

# Monitoring › CPU refreshes live; Enter goes back.
Type "7" Sleep 300ms Enter
Wait+Screen@30s /Mac slow or hot/
Sleep 1.5s
Type "1" Sleep 300ms Enter
Sleep 7s
Enter
Wait+Screen@30s /Mac slow or hot/
Sleep 1s
Type "0" Enter
Wait+Screen@30s /HiDPI on external displays/
Sleep 1s

# Quick optimize: the plan for this Mac, not run. Run inside vhs, it stopped
# at the Interface step for over 5 minutes (run 46789097457, cause not
# found); the same plan passes in tests/cases/quickopt.sh.
# Looking at the Mac takes about 30 s there: left out of the GIF.
Type "o" Sleep 300ms Enter
Sleep 1.5s
Hide
Wait+Screen@180s /to run the picked ones/
Show
Sleep 6s
Type "0" Enter
Wait+Screen@30s /HiDPI on external displays/
Sleep 1s

# Put everything back: what it would undo.
Type "r" Sleep 300ms Enter
Wait+Screen@60s /(Put everything back)/
Sleep 4s
Type "0" Enter
Wait+Screen@30s /HiDPI on external displays/
Sleep 1s
Type "q" Enter
Sleep 1s
