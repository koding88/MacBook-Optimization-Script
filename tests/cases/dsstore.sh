# kind: write
# Cleanup › .DS_Store on network drives: apply, read back, undo.

ds_val() { defaults read com.apple.desktopservices DSDontWriteNetworkStores 2>/dev/null || printf absent; }

before=$(ds_val)
check "starts unset" eq "$before" absent

check "apply" drive en 78 <<'EOF'
key 5
key 8
key 1
expect Done
key
home
key q
EOF
check "written" eq "$(ds_val)" 1
check "history: apply rc 0" eq "$(last_rc K_it_ds)" 0

check "undo" drive vi 50 <<'EOF'
key 5
key 8
key 2
expect Hoàn tất
key
home
key q
EOF
check "back as it was" eq "$(ds_val)" "$before"
check "history: undo rc 0" eq "$(last_rc K_it_ds)" 0
