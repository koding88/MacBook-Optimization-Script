// nvme_smart.js — the NVMe SMART/Health log from JXA, for Macs where the C
// helper (helpers/nvme_smart.c) cannot be built or used. Read-only.
// research_notes/Xác minh trực tuyến/used_mac_inspection.md §1.2(c).
//
//   osascript -l JavaScript nvme_smart.js [bsd name]     default disk0
// Prints the same "key=value" lines as the C helper, or one "ERR …" line.
//
// JXA cannot call through the plug-in's function table, so this calls the
// C++ thunk NVMeSMARTClient::sSMARTReadData that NVMeSMARTLib exports. It
// reads the object from offset 8 of the interface map, which is also what the
// IOCFPlugInInterface** points to. This is an Apple implementation detail
// (tested on 13.2, arm64 and x86_64); if it changes, the caller falls back.

ObjC.import('IOKit');
ObjC.import('Foundation');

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
// Little-endian unsigned integer of up to 6 bytes (enough for any real counter).
function le(d, off, len) {
    var v = 0, i;
    for (i = Math.min(len, 6) - 1; i >= 0; i--) v = v * 256 + d[off + i];
    return v;
}

function run(argv) {
    var name = argv[0] || 'disk0';
    if (!/^[a-z0-9]{1,31}$/.test(name)) return 'ERR argument';
    var svc = $.IOServiceGetMatchingService(0, $.IOBSDNameMatching(0, 0, name));
    if (!svc) return 'ERR no-device';
    for (;;) {
        var cap = $.IORegistryEntryCreateCFProperty(svc, $('NVMe SMART Capable'), null, 0);
        if (cap && !cap.isNil()) break;
        var parent = Ref();
        if ($.IORegistryEntryGetParentEntry(svc, 'IOService', parent) !== 0) return 'ERR not-nvme-smart';
        svc = parent[0];
    }
    var plug = Ref(), score = Ref();
    var kr = $.IOCreatePlugInInterfaceForService(svc,
        $.CFUUIDCreateFromString(null, $('AA0FA6F9-C2D6-457F-B10B-59A13253292F')),   // kIONVMeSMARTUserClientTypeID
        $.CFUUIDCreateFromString(null, $('C244E858-109C-11D4-91D4-0050E4C6426F')),   // kIOCFPlugInInterfaceID
        plug, score);
    if (kr !== 0) return 'ERR plugin ' + kr;

    // The plug-in is loaded RTLD_LOCAL; reload it global so the thunk binds.
    var bundle = $.NSBundle.bundleWithIdentifier('com.apple.NVMeSMARTLib');
    if (!bundle || bundle.isNil()) { $.IODestroyPlugInInterface(plug[0]); return 'ERR bundle'; }
    ObjC.bindFunction('dlopen', ['void *', ['char *', 'int']]);
    $.dlopen(bundle.executablePath.js, 10);                                       // RTLD_NOW|RTLD_GLOBAL
    var fn = '_ZN15NVMeSMARTClient14sSMARTReadDataEPvP13NVMeSMARTData';
    try {
        ObjC.bindFunction(fn, ['int', ['void *', 'void *']]);
    } catch (e) {
        $.IODestroyPlugInInterface(plug[0]);
        return 'ERR symbol';
    }
    var buf = $.NSMutableData.dataWithLength(512);
    kr = $[fn](plug[0], buf.mutableBytes);
    $.IODestroyPlugInInterface(plug[0]);
    if (kr !== 0) return 'ERR read ' + kr;

    var d = b64dec(ObjC.unwrap(buf.base64EncodedStringWithOptions(0)));
    if (d.length < 192) return 'ERR short';
    return [
        'critical_warning=' + d[0],
        'temperature_k=' + le(d, 1, 2),
        'spare=' + d[3],
        'spare_threshold=' + d[4],
        'percent_used=' + d[5],
        'data_units_read=' + le(d, 32, 16),
        'data_units_written=' + le(d, 48, 16),
        'power_cycles=' + le(d, 112, 16),
        'power_on_hours=' + le(d, 128, 16),
        'unsafe_shutdowns=' + le(d, 144, 16),
        'media_errors=' + le(d, 160, 16),
        'error_log_entries=' + le(d, 176, 16)
    ].join('\n');
}
