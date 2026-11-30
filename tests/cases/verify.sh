# kind: write
# Troubleshooting › Verify the disk: diskutil verifyVolume on the Data
# volume, read-only. It must finish with exit code 0 and say no errors
# were found.

check "verify" drive zh 78 <<'EOF'
timeout 1200
key 8
key 6
key 1
key y
expect 完成
expect 没有发现错误
key
home
key q
EOF
check "history: verify rc 0" eq "$(last_rc K_it_verify)" 0
