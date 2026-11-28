// charge.js — the only macopt code that writes to the SMC, and only the
// charging keys below. Writing needs root: sudo, or the launchd service,
// which runs a root-owned copy in /Library/PrivilegedHelperTools.
//
//   osascript -l JavaScript charge.js tick <limit>
//       One step of the charge-limit service (launchd runs it every minute).
//       Apple silicon: stop charging at <limit>% (CHTE, or CH0B + CH0C on
//       firmware without it), allow it again at
//       <limit - 5>%, like macOS's own Charge Limit. Intel: put BCLM back to
//       <limit> (and BFCL, the MagSafe light, to <limit - 5>) when something
//       reset it; the hardware keeps it from there.
//   osascript -l JavaScript charge.js normal [bclm] [bfcl]
//       Charge normally again: the switches back to 0 on Apple silicon; BCLM
//       (default 100) and BFCL (default bclm - 5) on Intel.
//
// Keys and values: research_notes/Xác minh trực tuyến/aldente_tgpro.md §2.2
// (CHTE 01000000 / CH0B and CH0C 02 stop charging, as battery.sh and AlDente
// write them) and bclm (BCLM 50-100, BFCL = BCLM - 5). Prints one status
// word; throws (exit 1) when a key is missing or a write does not stick.
//
// SMCKeyData_t (80 bytes): key 0, keyInfo 28 (dataSize 28, dataType 32,
// dataAttributes 36), result 40, data8 (command) 42, bytes 48. Same as smc.js.

ObjC.import('Foundation');
ObjC.import('IOKit');
ObjC.bindFunction('IOServiceMatching', ['id', ['char *']]);
ObjC.bindFunction('IOServiceGetMatchingService', ['unsigned int', ['unsigned int', 'id']]);
ObjC.bindFunction('IOServiceOpen', ['int', ['unsigned int', 'unsigned int', 'unsigned int', 'unsigned int *']]);
ObjC.bindFunction('IOServiceClose', ['int', ['unsigned int']]);
ObjC.bindFunction('IOObjectRelease', ['int', ['unsigned int']]);
ObjC.bindFunction('IOConnectCallStructMethod', ['int', ['unsigned int', 'unsigned int', 'void *', 'unsigned long', 'void *', 'unsigned long *']]);
ObjC.bindFunction('IORegistryEntryCreateCFProperty', ['id', ['unsigned int', 'id', 'void *', 'unsigned int']]);
ObjC.bindFunction('task_self_trap', ['unsigned int', []]);

var CMD_READ = 5, CMD_WRITE = 6, CMD_INFO = 9;
var B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

// The only keys this file may write, with their size in bytes.
var WRITABLE = { CHTE: 4, CH0B: 1, CH0C: 1, BCLM: 1, BFCL: 1 };
var STOP = { CHTE: [1, 0, 0, 0], CH0B: [2], CH0C: [2] };
var RESUME_GAP = 5;

function b64dec(s) {
    var out = [], bits = 0, n = 0, i, v;
    for (i = 0; i < s.length; i++) {
        v = B64.indexOf(s[i]);
        if (v < 0) continue;
        bits = (bits << 6) | v; n += 6;
        if (n >= 8) { n -= 8; out.push((bits >> n) & 255); }
    }
    return out;
}
function b64enc(a) {
    var s = '', i, x;
    for (i = 0; i < a.length; i += 3) {
        x = (a[i] << 16) | ((a[i + 1] || 0) << 8) | (a[i + 2] || 0);
        s += B64[(x >> 18) & 63] + B64[(x >> 12) & 63] +
             (i + 1 < a.length ? B64[(x >> 6) & 63] : '=') +
             (i + 2 < a.length ? B64[x & 63] : '=');
    }
    return s;
}
function zero() { var b = [], i; for (i = 0; i < 80; i++) b.push(0); return b; }
function u32le(b, o) { return (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0; }

function call(conn, buf) {
    var input = $.NSData.alloc.initWithBase64EncodedStringOptions($(b64enc(buf)), 0);
    var output = $.NSMutableData.dataWithLength(80);
    var size = Ref('unsigned long');
    size[0] = 80;
    var kr = $.IOConnectCallStructMethod(conn, 2, input.bytes, 80, output.mutableBytes, size);
    if (kr !== 0) return null;
    return b64dec(ObjC.unwrap(output.base64EncodedStringWithOptions(0)));
}

function setKey(buf, k) {
    buf[0] = k.charCodeAt(3); buf[1] = k.charCodeAt(2);
    buf[2] = k.charCodeAt(1); buf[3] = k.charCodeAt(0);
}

// info — the keyInfo bytes (28..39) of a key, or null when it does not exist
function info(conn, k) {
    var buf = zero(), r;
    setKey(buf, k);
    buf[42] = CMD_INFO;
    r = call(conn, buf);
    if (!r || r[40] !== 0) return null;
    return r.slice(28, 40);
}

function readKey(conn, k) {
    var buf = zero(), ki = info(conn, k), r, j, size;
    if (!ki) return null;
    size = u32le(ki, 0);
    if (size < 1 || size > 32) return null;
    setKey(buf, k);
    for (j = 0; j < 12; j++) buf[28 + j] = ki[j];
    buf[42] = CMD_READ;
    r = call(conn, buf);
    if (!r || r[40] !== 0) return null;
    return r.slice(48, 48 + size);
}

// writeKey — writes, then reads back; throws unless the key now holds bytes.
function writeKey(conn, k, bytes) {
    var buf = zero(), ki, r, j, back;
    if (WRITABLE[k] !== bytes.length) throw new Error('refused ' + k);
    ki = info(conn, k);
    if (!ki || u32le(ki, 0) !== bytes.length) throw new Error('no key ' + k);
    setKey(buf, k);
    for (j = 0; j < 12; j++) buf[28 + j] = ki[j];
    buf[42] = CMD_WRITE;
    for (j = 0; j < bytes.length; j++) buf[48 + j] = bytes[j];
    r = call(conn, buf);
    if (!r || r[40] !== 0) throw new Error('write failed ' + k + (r ? ' result ' + r[40] : ''));
    back = readKey(conn, k);
    if (!back || back.join() !== bytes.join()) throw new Error('did not stick ' + k);
}

function same(a, b) { return a !== null && a.join() === b.join(); }
function nonzero(a) { return a !== null && a.some(function (x) { return x !== 0; }); }
function percent(s, lo, hi) {
    var n = Number(s);
    if (!/^[0-9]+$/.test(s || '') || n < lo || n > hi) throw new Error('bad value ' + s);
    return n;
}

// battery — {pct} from the battery's own registry entry
function battery() {
    var svc = $.IOServiceGetMatchingService(0, $.IOServiceMatching('AppleSmartBattery')), v;
    if (!svc) throw new Error('no battery');
    v = ObjC.unwrap($.IORegistryEntryCreateCFProperty(svc, $('CurrentCapacity'), null, 0));
    $.IOObjectRelease(svc);
    if (typeof v !== 'number' || v < 0 || v > 100) throw new Error('no battery level');
    return v;
}

function switches(conn) {
    var have = {};
    ['CHTE', 'CH0B', 'CH0C'].forEach(function (k) { var v = readKey(conn, k); if (v) have[k] = v; });
    return have;
}

// primary — the switch set that stops charging: CHTE when the firmware has
// it, else CH0B + CH0C (the same choice as battery.sh).
function primary(have) {
    if (have.CHTE) return ['CHTE'];
    return ['CH0B', 'CH0C'].filter(function (k) { return have[k]; });
}

// release — every switch that is not 0 back to 0; tries them all, so one
// stubborn key cannot block the others. Throws when a key in <must> failed
// (all of them when <must> is not given).
function release(conn, have, must) {
    var failed = [];
    Object.keys(have).forEach(function (k) {
        if (!nonzero(have[k])) return;
        try { writeKey(conn, k, STOP[k].map(function () { return 0; })); }
        catch (e) { if (!must || must.indexOf(k) >= 0) failed.push(String(e.message || e)); }
    });
    if (failed.length) throw new Error(failed.join('; '));
}

function tick(conn, limit) {
    var bclm = readKey(conn, 'BCLM'), bfcl, have, keys, pct, stopped, any;
    if (bclm) {                                   // Intel
        if (bclm[0] !== limit) writeKey(conn, 'BCLM', [limit]);
        bfcl = readKey(conn, 'BFCL');
        if (bfcl && bfcl[0] !== limit - RESUME_GAP) writeKey(conn, 'BFCL', [limit - RESUME_GAP]);
        return 'intel ' + limit;
    }
    have = switches(conn);
    keys = primary(have);
    if (!keys.length) throw new Error('no charge keys');
    pct = battery();
    stopped = keys.every(function (k) { return same(have[k], STOP[k]); });
    any = Object.keys(have).some(function (k) { return nonzero(have[k]); });
    if (pct >= limit && !stopped) {
        keys.forEach(function (k) { writeKey(conn, k, STOP[k]); });
        return 'stop ' + pct;
    }
    if (pct <= limit - RESUME_GAP && any) {
        // Only the switch set in use decides; a leftover key is best effort.
        release(conn, have, keys);
        return 'charge ' + pct;
    }
    return 'hold ' + pct;
}

function normal(conn, bclmArg, bfclArg) {
    var have, bclm, bfcl;
    if (readKey(conn, 'BCLM')) {
        bclm = bclmArg ? percent(bclmArg, 50, 100) : 100;
        writeKey(conn, 'BCLM', [bclm]);
        if (readKey(conn, 'BFCL')) {
            bfcl = bfclArg ? percent(bfclArg, 0, 100) : bclm - RESUME_GAP;
            writeKey(conn, 'BFCL', [bfcl]);
        }
        return 'intel ' + bclm;
    }
    release(conn, switches(conn));
    return 'normal';
}

function run(argv) {
    var svc = $.IOServiceGetMatchingService(0, $.IOServiceMatching('AppleSMC'));
    var conn = Ref('unsigned int'), kr, out;
    if (!svc) throw new Error('no SMC');
    kr = $.IOServiceOpen(svc, $.task_self_trap(), 0, conn);
    $.IOObjectRelease(svc);
    if (kr !== 0) throw new Error('cannot open SMC');
    conn = conn[0];
    try {
        if (argv[0] === 'tick') out = tick(conn, percent(argv[1], 50, 100));
        else if (argv[0] === 'normal') out = normal(conn, argv[1], argv[2]);
        else throw new Error('usage: tick <limit> | normal [bclm] [bfcl]');
    } finally {
        $.IOServiceClose(conn);
    }
    return out;
}
