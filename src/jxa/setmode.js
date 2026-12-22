// setmode.js — try one display mode, then keep it or let macOS put the old
// one back. docs/research/verification/display_scaling.md §3.4, §5.
//
//   osascript -l JavaScript setmode.js check <id> <w> <h> <pw> <ph> <hz>
//       found | missing                                  changes nothing
//   osascript -l JavaScript setmode.js list
//       X|id|builtin(1/0)|vendor|model|nativePW|nativePH changes nothing
//   osascript -l JavaScript setmode.js set <id> <w> <h> <pw> <ph> <hz> <status file> <control file>
//
// "set" only takes a mode from the display's own list (hidden HiDPI modes
// included, as displays.js lists them). It applies it with kCGConfigureForAppOnly
// (0 in CGDisplayConfiguration.h): Apple documents that such a change ends with
// the process. It writes "applied" (or "error ...") to the status file, then
// reads the control file every 0.2 s for 20 s: "keep" applies the mode again
// with kCGConfigurePermanently (2) and writes "kept"; anything else, a timeout,
// or the process being killed leaves macOS to restore the previous mode.

ObjC.import('AppKit');
ObjC.import('CoreGraphics');
ObjC.bindFunction('CGDisplayCopyAllDisplayModes', ['id', ['unsigned int', 'id']]);
ObjC.bindFunction('CGDisplayCopyDisplayMode', ['id', ['unsigned int']]);
ObjC.bindFunction('CGDisplayModeGetWidth', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetHeight', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetPixelWidth', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetPixelHeight', ['unsigned long', ['id']]);
ObjC.bindFunction('CGDisplayModeGetRefreshRate', ['double', ['id']]);
ObjC.bindFunction('CGDisplayModeGetIOFlags', ['unsigned int', ['id']]);
ObjC.bindFunction('CGDisplayModeIsUsableForDesktopGUI', ['bool', ['id']]);
ObjC.bindFunction('CGDisplayIsBuiltin', ['bool', ['unsigned int']]);
ObjC.bindFunction('CGDisplayVendorNumber', ['unsigned int', ['unsigned int']]);
ObjC.bindFunction('CGDisplayModelNumber', ['unsigned int', ['unsigned int']]);
ObjC.bindFunction('CFArrayCreate', ['id', ['void *', 'void *', 'long', 'void *']]);
// CGDisplayConfigRef is an opaque pointer, returned through a Ref (void **).
ObjC.bindFunction('CGBeginDisplayConfiguration', ['int', ['void **']]);
ObjC.bindFunction('CGConfigureDisplayWithDisplayMode', ['int', ['void *', 'unsigned int', 'id', 'id']]);
ObjC.bindFunction('CGCompleteDisplayConfiguration', ['int', ['void *', 'unsigned int']]);
ObjC.bindFunction('CGCancelDisplayConfiguration', ['int', ['void *']]);
// signal(SIGTSTP, SIG_IGN): Ctrl-Z must not freeze a trial (sys/signal.h: 18, 1).
ObjC.bindFunction('signal', ['unsigned long', ['int', 'unsigned long']]);

var FOR_APP_ONLY = 0, PERMANENTLY = 2;
var NATIVE_FLAG = 0x02000000;   // kDisplayModeNativeFlag, IOGraphicsTypes.h

// Same as displays.js: the option key's value is read at run time.
function hiddenModesKey() {
    var lib = '/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics';
    var sym = 'kCGDisplayShowDuplicateLowResolutionModes';
    var fallback = 'kCGDisplayResolution';
    ObjC.bindFunction('dlopen', ['unsigned long', ['char *', 'int']]);
    ObjC.bindFunction('dlsym', ['unsigned long', ['unsigned long', 'char *']]);
    var hn = $.dlopen(lib, 1);
    if (Number(hn) === 0 || Number($.dlsym(hn, sym)) === 0) return fallback;
    ObjC.bindFunction('dlopen', ['void *', ['char *', 'int']]);
    ObjC.bindFunction('dlsym', ['void *', ['void *', 'char *']]);
    var a = $.CFArrayCreate($(), $.dlsym($.dlopen(lib, 1), sym), 1, $());
    return (a && a.count === 1) ? ObjC.unwrap(a.objectAtIndex(0)) : fallback;
}

function hz(m) {
    var r = $.CGDisplayModeGetRefreshRate(m);
    return r > 0 ? Math.round(r) : 0;
}

function modes(id) {
    var opts = $.NSDictionary.dictionaryWithObjectForKey($.NSNumber.numberWithBool(true), $(hiddenModesKey()));
    return $.CGDisplayCopyAllDisplayModes(id, opts);
}

// "unsigned long" results come back as strings.
function size(m) {
    return [Number($.CGDisplayModeGetWidth(m)), Number($.CGDisplayModeGetHeight(m)),
            Number($.CGDisplayModeGetPixelWidth(m)), Number($.CGDisplayModeGetPixelHeight(m))];
}

function same(m, want) {
    var s = size(m);
    return s[0] === want[0] && s[1] === want[1] && s[2] === want[2] && s[3] === want[3];
}

// The desktop mode of that size and rate in the display's own list. The rate is
// rounded, so 60 may be 60 or 59.94: the one nearest to the rate in use.
function findMode(id, want) {
    var all = modes(id), now = $.CGDisplayModeGetRefreshRate($.CGDisplayCopyDisplayMode(id)), best = null, off, j, m, d;
    if (!all || all.isNil()) return null;
    for (j = 0; j < all.count; j++) {
        m = all.objectAtIndex(j);
        if (!$.CGDisplayModeIsUsableForDesktopGUI(m) || !same(m, want) || hz(m) !== want[4]) continue;
        d = Math.abs($.CGDisplayModeGetRefreshRate(m) - now);
        if (!best || d < off) { best = m; off = d; }
    }
    return best;
}

function displayIds() {
    var screens = $.NSScreen.screens, ids = [], i;
    for (i = 0; i < screens.count; i++) {
        ids.push(ObjC.unwrap(screens.objectAtIndex(i).deviceDescription.objectForKey('NSScreenNumber')));
    }
    return ids;
}

function writeText(path, text) {
    $(text).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, $());
}

function readText(path) {
    var s = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, $());
    return (s && !s.isNil()) ? ObjC.unwrap(s).replace(/\s+$/, '') : '';
}

function configure(id, m, option) {
    var ref = Ref(), cfg, rc;
    rc = Number($.CGBeginDisplayConfiguration(ref));
    if (rc !== 0) return 'begin ' + rc;
    cfg = ref[0];
    rc = Number($.CGConfigureDisplayWithDisplayMode(cfg, id, m, $()));
    if (rc !== 0) { $.CGCancelDisplayConfiguration(cfg); return 'configure ' + rc; }
    rc = Number($.CGCompleteDisplayConfiguration(cfg, option));
    return rc === 0 ? '' : 'complete ' + rc;
}

function nativeSize(id) {
    var all = modes(id), j, m, s, best = [0, 0];
    if (!all || all.isNil()) return best;
    for (j = 0; j < all.count; j++) {
        m = all.objectAtIndex(j);
        s = size(m);
        if (Number($.CGDisplayModeGetIOFlags(m)) & NATIVE_FLAG) return [s[2], s[3]];
        // No native flag: the largest 1x desktop mode.
        if ($.CGDisplayModeIsUsableForDesktopGUI(m) && s[2] === s[0] && s[0] * s[1] > best[0] * best[1]) {
            best = [s[0], s[1]];
        }
    }
    return best;
}

function numbers(argv, from) {
    var out = [], i;
    // The display ID is a 32-bit CGDirectDisplayID; the sizes stay short.
    if (!/^[0-9]{1,10}$/.test(argv[from] || '') || Number(argv[from]) > 4294967295) return null;
    out.push(Number(argv[from]));
    for (i = from + 1; i < from + 6; i++) {
        if (!/^[0-9]{1,6}$/.test(argv[i] || '')) return null;
        out.push(parseInt(argv[i], 10));
    }
    return out;
}

function run(argv) {
    var cmd = argv[0] || '', a, id, want, m, err, cur, i, ctl, status, out = [], ids;

    if (cmd === 'list') {
        ids = displayIds();
        for (i = 0; i < ids.length; i++) {
            a = nativeSize(ids[i]);
            out.push(['X', ids[i], $.CGDisplayIsBuiltin(ids[i]) ? 1 : 0, $.CGDisplayVendorNumber(ids[i]),
                      $.CGDisplayModelNumber(ids[i]), a[0], a[1]].join('|'));
        }
        return out.join('\n');
    }

    a = numbers(argv, 1);
    if ((cmd !== 'check' && cmd !== 'set') || !a) throw new Error('usage: check|set <id> <w> <h> <pw> <ph> <hz> [status control]');
    id = a[0];
    want = a.slice(1);
    m = displayIds().indexOf(id) < 0 ? null : findMode(id, want);

    if (cmd === 'check') return m ? 'found' : 'missing';

    status = argv[7] || '';
    ctl = argv[8] || '';
    if (status.charAt(0) !== '/' || ctl.charAt(0) !== '/') throw new Error('status and control files need full paths');
    if (!m) { writeText(status, 'error missing'); return 'error missing'; }
    $.signal(18, 1);

    err = configure(id, m, FOR_APP_ONLY);
    if (err) { writeText(status, 'error ' + err); return 'error ' + err; }
    // Read the mode back before saying it is on.
    for (i = 0; i < 10; i++) {
        cur = $.CGDisplayCopyDisplayMode(id);
        if (cur && !cur.isNil() && same(cur, want)) break;
        $.NSThread.sleepForTimeInterval(0.2);
    }
    if (i === 10) { writeText(status, 'error verify'); return 'error verify'; }
    writeText(status, 'applied');

    for (i = 0; i < 100; i++) {
        $.NSThread.sleepForTimeInterval(0.2);
        a = readText(ctl);
        if (a === '') continue;
        if (a !== 'keep') { writeText(status, 'reverted'); return 'reverted'; }
        err = configure(id, m, PERMANENTLY);
        writeText(status, err ? 'error keep ' + err : 'kept');
        return err ? 'error keep ' + err : 'kept';
    }
    writeText(status, 'timeout');
    return 'timeout';
}
