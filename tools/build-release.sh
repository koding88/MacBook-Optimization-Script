#!/bin/bash
# build-release.sh <version> <out dir> — the files of a release, from HEAD:
#   macopt.tar.gz (+ .sha256)  macopt/ with the version written into
#                              bin/macopt, the universal SMART helper, and
#                              macos/ (Info.plist, icon, universal launcher)
#                              that install.sh turns into macopt.app
#   install.sh, uninstall.sh   the release's copies; this install.sh names
#                              the version (the one inside the tarball and
#                              the app does not, so it installs the latest)
#   nvme_smart (+ .sha256)     the helper on its own
# Needs the Xcode command line tools (clang, iconutil). git archive leaves
# out what .gitattributes marks export-ignore (tests, tools, docs…).
set -euo pipefail
trap 'echo "build-release.sh: failed at line $LINENO" >&2' ERR

ver="${1:?usage: build-release.sh <version> <out dir>}"
out="${2:?usage: build-release.sh <version> <out dir>}"
[[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta\.[0-9]+)?$ ]] || { echo "bad version: $ver" >&2; exit 1; }
root=$(git rev-parse --show-toplevel)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export COPYFILE_DISABLE=1   # no ._ AppleDouble files in the tarball

git -C "$root" archive --prefix=macopt/ HEAD | tar -x -C "$work"
m="$work/macopt"

# The version, in place of MACOPT_VERSION="dev".
sed -i '' "s/^MACOPT_VERSION=\"dev\"\$/MACOPT_VERSION=\"$ver\"/" "$m/bin/macopt"
grep -qx "MACOPT_VERSION=\"$ver\"" "$m/bin/macopt"
[[ "$("$m/bin/macopt" --version)" == "macopt $ver" ]]

# The SMART helper for both architectures (macOS 10.15+).
mkdir -p "$m/helpers/bin"
clang -arch arm64 -arch x86_64 -mmacosx-version-min=10.15 -O2 -Wall -Werror \
    -framework IOKit -framework CoreFoundation \
    "$root/helpers/nvme_smart.c" -o "$m/helpers/bin/nvme_smart"
lipo -archs "$m/helpers/bin/nvme_smart" | grep -q 'x86_64 arm64'
(cd "$m/helpers/bin" && shasum -a 256 nvme_smart > nvme_smart.sha256)

# What install.sh needs for macopt.app.
mkdir -p "$m/macos"
python3 "$root/tools/logo.py" iconset "$work/macopt.iconset"
iconutil -c icns "$work/macopt.iconset" -o "$m/macos/macopt.icns"
cat > "$m/macos/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.github.koding88.macopt</string>
    <key>CFBundleName</key><string>macopt</string>
    <key>CFBundleDisplayName</key><string>macopt</string>
    <key>CFBundleExecutable</key><string>macopt</string>
    <key>CFBundleIconFile</key><string>macopt</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${ver%%-*}</string>
    <key>CFBundleVersion</key><string>$ver</string>
    <key>LSMinimumSystemVersion</key><string>10.15</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
EOF
plutil -lint -s "$m/macos/Info.plist"
# The app only opens Terminal on macopt.command, which runs the macopt
# inside the app; Terminal needs no permission for that. The launcher is a
# program for both architectures, not a script: macOS records an app whose
# program is a script as an Intel app, and may ask for Rosetta to open it.
clang -arch arm64 -arch x86_64 -mmacosx-version-min=10.15 -O2 -Wall -Werror \
    "$root/helpers/launcher.c" -o "$m/macos/launcher"
lipo -archs "$m/macos/launcher" | grep -q 'x86_64 arm64'
cat > "$m/macos/macopt.command" <<'EOF'
#!/bin/bash
exec "$(cd "$(dirname "$0")" && pwd)/macopt/bin/macopt"
EOF
chmod 755 "$m/macos/launcher" "$m/macos/macopt.command"

mkdir -p "$out"
tar -czf "$out/macopt.tar.gz" -C "$work" macopt
(cd "$out" && shasum -a 256 macopt.tar.gz > macopt.tar.gz.sha256)
cp "$m/install.sh" "$m/uninstall.sh" "$out/"
sed -i '' "s/^MACOPT_INSTALL_VERSION=\"\"/MACOPT_INSTALL_VERSION=\"$ver\"/" "$out/install.sh"
grep -q "^MACOPT_INSTALL_VERSION=\"$ver\"" "$out/install.sh"
cp "$m/helpers/bin/nvme_smart" "$m/helpers/bin/nvme_smart.sha256" "$out/"
tar -tzf "$out/macopt.tar.gz" | grep -qx 'macopt/bin/macopt'
tar -tzf "$out/macopt.tar.gz" | grep -qx 'macopt/macos/macopt.icns'
ls -l "$out"
