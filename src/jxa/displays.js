// displays.js — read-only list of displays and their modes, from JXA.
// Changes nothing. docs/research/verification/display_scaling.md §3.
//
//   osascript -l JavaScript displays.js
//   D|id|name|builtin(1/0)|width|height|pixelWidth|pixelHeight|hz|uuid
//   M|id|width|height|pixelWidth|pixelHeight|hz     one per size of desktop mode,
//                                                   at the rate in use when it
//                                                   has it, else its highest
// Modes include the HiDPI ones macOS hides by default: they only appear with
// kCGDisplayShowDuplicateLowResolutionModes, whose value is read at run time
// (it is the string "kCGDisplayResolution" on 13.2, not the constant's name).

ObjC.import('AppKit');
ObjC.import('CoreGraphics');
ObjC.bindFunction('CGDisplayCopyAllDisplayModes', ['id', ['unsigned int', 'id']]);
ObjC.bindFunction('CGDisplayCopyDisplayMode', ['id', ['unsigned int']]);
ObjC.bindFunction('CGDisplayModeGetWidth', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetHeight', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetPixelWidth', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetPixelHeight', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetRefreshRate', ['double', ['id']]);
ObjC.bindFunction('CGDisplayModeIsUsableForDesktopGUI', ['bool', ['id']]);
ObjC.bindFunction('CGDisplayIsBuiltin', ['bool', ['unsigned int']]);
ObjC.bindFunction('CFArrayCreate', ['id', ['void *', 'void *', 'long', 'void *']]);

// The option key. A NULL pointer from dlopen/dlsym is not null in JXA and
// using it crashes osascript (LOCAL), so each is first bound to return a
// number to test for 0, then bound again to return the pointer.
function hiddenModesKey() {
    var lib = '/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics';
    var sym = 'kCGDisplayShowDuplicateLowResolutionModes';
    var fallback = 'kCGDisplayResolution';
    ObjC.bindFunction('dlopen', ['unsigned long', ['char *', 'int']]);
    ObjC.bindFunction('dlsym', ['unsigned long', ['unsigned long', 'char *']]);
    var hn = $.dlopen(lib, 1);                       // numbers come back as strings
    if (Number(hn) === 0 || Number($.dlsym(hn, sym)) === 0) return fallback;
    ObjC.bindFunction('dlopen', ['void *', ['char *', 'int']]);
    ObjC.bindFunction('dlsym', ['void *', ['void *', 'char *']]);
    var a = $.CFArrayCreate($(), $.dlsym($.dlopen(lib, 1), sym), 1, $());
    return (a && a.count === 1) ? ObjC.unwrap(a.objectAtIndex(0)) : fallback;
}

// The display's UUID, empty when macOS gives none. It is meant to stay the
// same across restarts, unlike the id, which Apple says "typically remains
// constant until the machine is restarted". Asked only for ids NSScreen
// returned: before NSScreen is read the call blocks (LOCAL, 13.2). Bound
// here, so a macOS without it still lists the displays.
function uuid(id) {
    try {
        ObjC.bindFunction('CGDisplayCreateUUIDFromDisplayID', ['id', ['unsigned int']]);
        ObjC.bindFunction('CFUUIDCreateString', ['id', ['void *', 'id']]);
        var u = $.CGDisplayCreateUUIDFromDisplayID(id);
        return (u && !u.isNil()) ? ObjC.unwrap($.CFUUIDCreateString($(), u)) : '';
    } catch (e) {
        return '';
    }
}

function hz(m) {
    var r = $.CGDisplayModeGetRefreshRate(m);
    return r > 0 ? Math.round(r) : 0;
}

function run() {
    var opts = $.NSDictionary.dictionaryWithObjectForKey($.NSNumber.numberWithBool(true), $(hiddenModesKey()));
    var out = [], screens = $.NSScreen.screens, i, j, s, id, cur, now, modes, m, r, best, key, k, name;
    for (i = 0; i < screens.count; i++) {
        s = screens.objectAtIndex(i);
        id = ObjC.unwrap(s.deviceDescription.objectForKey('NSScreenNumber'));
        cur = $.CGDisplayCopyDisplayMode(id);
        name = ObjC.unwrap(s.localizedName) || '';
        out.push(['D', id, name.replace(/\|/g, '/'), $.CGDisplayIsBuiltin(id) ? 1 : 0,
                  $.CGDisplayModeGetWidth(cur), $.CGDisplayModeGetHeight(cur),
                  $.CGDisplayModeGetPixelWidth(cur), $.CGDisplayModeGetPixelHeight(cur), hz(cur), uuid(id)].join('|'));

        modes = $.CGDisplayCopyAllDisplayModes(id, opts);
        now = hz(cur);
        best = {};
        for (j = 0; j < modes.count; j++) {
            m = modes.objectAtIndex(j);
            if (!$.CGDisplayModeIsUsableForDesktopGUI(m)) continue;
            key = [$.CGDisplayModeGetWidth(m), $.CGDisplayModeGetHeight(m),
                   $.CGDisplayModeGetPixelWidth(m), $.CGDisplayModeGetPixelHeight(m)].join('|');
            r = hz(m);
            if (!(key in best) || r === now || (best[key] !== now && r > best[key])) best[key] = r;
        }
        for (k in best) out.push('M|' + id + '|' + k + '|' + best[k]);
    }
    return out.join('\n');
}
