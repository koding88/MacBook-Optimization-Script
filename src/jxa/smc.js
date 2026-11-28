// smc.js — read-only access to the AppleSMC through IOKit, from JXA.
// Never sends the write command (6). No root needed for reading.
//
//   osascript -l JavaScript smc.js read KEY...   one "KEY TYPE VALUE" line per key
//   osascript -l JavaScript smc.js temps         every T* key that reads as a
//                                                plausible temperature: "KEY VALUE"
// A key that does not exist prints nothing. Values: numbers in decimal,
// hex_/flag and unknown types as hex bytes.
//
// SMCKeyData_t (80 bytes): key 0, keyInfo.dataSize 28, dataType 32,
// dataAttributes 36, result 40, data8 (command) 42, data32 44, bytes 48.
// Same layout as smc-command, SMCKit and Stats.

ObjC.import('Foundation');
ObjC.import('IOKit');
ObjC.bindFunction('IOServiceMatching', ['id', ['char *']]);
ObjC.bindFunction('IOServiceGetMatchingService', ['unsigned int', ['unsigned int', 'id']]);
ObjC.bindFunction('IOServiceOpen', ['int', ['unsigned int', 'unsigned int', 'unsigned int', 'unsigned int *']]);
ObjC.bindFunction('IOServiceClose', ['int', ['unsigned int']]);
ObjC.bindFunction('IOConnectCallStructMethod', ['int', ['unsigned int', 'unsigned int', 'void *', 'unsigned long', 'void *', 'unsigned long *']]);
ObjC.bindFunction('task_self_trap', ['unsigned int', []]);

var CMD_READ = 5, CMD_INDEX = 8, CMD_INFO = 9;
var B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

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
function u32be(b, o) { return ((b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]) >>> 0; }
function u32le(b, o) { return (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0; }
function fourcc(v) {
    return String.fromCharCode((v >>> 24) & 255, (v >>> 16) & 255, (v >>> 8) & 255, v & 255);
}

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

// readKey — {type, bytes} or null. The first read after opening the
// connection has returned stale values for some keys, so read twice.
function readKey(conn, k) {
    var buf = zero(), info, data, j, size;
    setKey(buf, k);
    buf[42] = CMD_INFO;
    info = call(conn, buf);
    if (!info || info[40] !== 0) return null;
    size = u32le(info, 28);
    if (size < 1 || size > 32) return null;
    for (j = 28; j < 40; j++) buf[j] = info[j];
    buf[42] = CMD_READ;
    call(conn, buf);
    data = call(conn, buf);
    if (!data || data[40] !== 0) return null;
    return { type: fourcc(u32le(info, 32)), bytes: data.slice(48, 48 + size) };
}

function decode(t, b) {
    var dv, i, v;
    switch (t) {
        case 'flt ':
            if (b.length !== 4) break;
            dv = new DataView(new ArrayBuffer(4));
            for (i = 0; i < 4; i++) dv.setUint8(i, b[i]);
            return dv.getFloat32(0, true);
        case 'ui8 ': return b[0];
        case 'ui16': return (b[0] << 8) | b[1];
        case 'ui32': return u32be(b, 0);
        case 'si8 ': return b[0] > 127 ? b[0] - 256 : b[0];
        case 'si16': v = (b[0] << 8) | b[1]; return v > 32767 ? v - 65536 : v;
        case 'sp78': v = (b[0] << 8) | b[1]; return (v > 32767 ? v - 65536 : v) / 256;
        case 'fpe2': return ((b[0] << 8) | b[1]) / 4;
    }
    return b.map(function (x) { return ('0' + x.toString(16)).slice(-2); }).join('');
}

function run(argv) {
    var svc = $.IOServiceGetMatchingService(0, $.IOServiceMatching('AppleSMC'));
    var conn = Ref('unsigned int'), out = [], i, k, r, v, n, buf, idx, t;
    if (!svc || $.IOServiceOpen(svc, $.task_self_trap(), 0, conn) !== 0) return '';
    conn = conn[0];

    if (argv[0] === 'read') {
        for (i = 1; i < argv.length; i++) {
            k = argv[i];
            if (!/^[\x20-\x7e]{4}$/.test(k)) continue;
            r = readKey(conn, k);
            if (r) out.push(k + ' ' + r.type.replace(/ /g, '') + ' ' + decode(r.type, r.bytes));
        }
    } else if (argv[0] === 'temps') {
        r = readKey(conn, '#KEY');
        n = r ? decode(r.type, r.bytes) : 0;
        for (i = 0; i < n; i++) {
            buf = zero();
            buf[42] = CMD_INDEX;
            buf[44] = i & 255;           buf[45] = (i >>> 8) & 255;
            buf[46] = (i >>> 16) & 255;  buf[47] = (i >>> 24) & 255;
            idx = call(conn, buf);
            if (!idx) continue;
            k = fourcc(u32le(idx, 0));
            if (k[0] !== 'T') continue;
            r = readKey(conn, k);
            if (!r) continue;
            t = r.type;
            if (t !== 'flt ' && t !== 'sp78') continue;
            v = decode(t, r.bytes);
            if (v >= 10 && v <= 130) out.push(k + ' ' + v.toFixed(1));
        }
    }
    $.IOServiceClose(conn);
    return out.join('\n');
}
