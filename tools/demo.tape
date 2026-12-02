# demo.tape — the GIF at the top of the README, recorded by
# .github/workflows/demo.yml with charmbracelet/vhs on a GitHub macOS runner
# (Quick optimize really runs there; never record it on your own Mac).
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

Type "macopt" Sleep 400ms Enter
Wait+Screen@30s /Type a number/
Sleep 2.5s

# Quick optimize: the plan, then run it.
Type "o" Sleep 300ms Enter
Wait+Screen@180s /to run the picked ones/
Sleep 4s
Type "y" Sleep 300ms Enter
Wait+Screen@300s /(Every picked step is done|some picked items|did not work)/
Sleep 4s
Enter
Wait+Screen@30s /Type a number/
Sleep 1s

# Put everything back: what it would undo.
Type "r" Sleep 300ms Enter
Wait+Screen@60s /(Put everything back)/
Sleep 4s
Type "0" Enter
Wait+Screen@30s /Type a number/
Sleep 1s
Type "q" Enter
Sleep 1s
