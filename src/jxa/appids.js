// appids.js — read-only: which of the bundle IDs given have an app installed,
// one per line, from LaunchServices (no Spotlight index needed). Opens
// nothing and changes nothing.
//
//   osascript -l JavaScript appids.js <bundle id>...

ObjC.import('AppKit');

function run(argv) {
    var ws = $.NSWorkspace.sharedWorkspace, out = [], i, u;
    for (i = 0; i < argv.length; i++) {
        u = ws.URLForApplicationWithBundleIdentifier(argv[i]);
        if (u && !u.isNil()) out.push(argv[i]);
    }
    return out.join('\n');
}
