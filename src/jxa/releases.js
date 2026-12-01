// releases.js — the releases macopt can update to, from the GitHub API's
// JSON (GET /repos/<repo>/releases) saved in a file. Changes nothing.
//
//   osascript -l JavaScript releases.js <file>
//   <tag> TAB <prerelease 1/0>     one per release that is not a draft and
//                                  has macopt.tar.gz and its .sha256
// The caller checks every tag against its own pattern: this is untrusted
// data, so a tag with anything but the characters of a version is left out
// (cutting characters out could turn it into another version).

ObjC.import('Foundation');

function run(argv) {
    var s = $.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null);
    if (s.isNil()) throw new Error('cannot read ' + argv[0]);
    var list = JSON.parse(ObjC.unwrap(s)), out = [];
    if (!Array.isArray(list)) throw new Error('not a list of releases');
    for (var i = 0; i < list.length; i++) {
        var r = list[i];
        if (!r || r.draft || typeof r.tag_name !== 'string' || !Array.isArray(r.assets)) continue;
        var names = r.assets.map(function (x) { return x && x.name; });
        if (names.indexOf('macopt.tar.gz') < 0 || names.indexOf('macopt.tar.gz.sha256') < 0) continue;
        if (!/^[A-Za-z0-9.-]{1,40}$/.test(r.tag_name)) continue;
        out.push(r.tag_name + '\t' + (r.prerelease ? 1 : 0));
    }
    return out.join('\n');
}
