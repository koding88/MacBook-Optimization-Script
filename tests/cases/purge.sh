# kind: write
# Troubleshooting › Purge: sudo purge empties the disk cache. Nothing to put
# back; it must finish with exit code 0.

check "purge" drive vi 50 <<'EOF'
timeout 300
key 8
key 7
key 1
key y
expect Hoàn tất
key
home
key q
EOF
check "history: purge rc 0" eq "$(last_rc K_it_purge)" 0
