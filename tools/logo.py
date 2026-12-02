"""logo.py — draws the macopt wordmark and app icon into assets/logo.

usage: python3 tools/logo.py               write the SVG files
       python3 tools/logo.py grid          print the rows src/screens/about.sh uses
       python3 tools/logo.py iconset DIR   write the app icon as PNGs for
                                           iconutil -c icns DIR (release build)
       python3 tools/logo.py social FILE   write GitHub's social preview, 1280x640
                                           (needs Pillow; text in Pillow's own
                                           free font, Aileron)

The wordmark follows the style of the OpenCode logo: lower-case letters on a
6 px grid, one empty cell between letters, each counter dark below its first
row, and two tones ("mac" muted, "opt" in macopt's green).
  '#' letter   '.' inset (dark)   ' ' empty
"""
import math
import os
import struct
import sys
import zlib

U = 6
GLYPHS = {
    'm': ["     ", "#### ", "# # #", "#.#.#", "#.#.#", "#.#.#", "     "],
    'a': ["    ", "####", "   #", "####", "#..#", "####", "    "],
    'c': ["    ", "####", "#   ", "#...", "#...", "####", "    "],
    'o': ["    ", "####", "#  #", "#..#", "#..#", "####", "    "],
    'p': ["    ", "####", "#  #", "#..#", "#..#", "####", "#   "],
    't': [" #  ", "####", " #  ", " #..", " #..", " ###", "    "],
}
THEMES = {
    'dark':  {'muted': '#B7B1B1', 'bright': '#5BE08A', 'inset': '#4B4646'},
    'light': {'muted': '#656363', 'bright': '#15803D', 'inset': '#CFCECD'},
}
ICON_BG = '#1B1A1A'
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'logo')


def cells(word, split):
    """(x, y, kind) for every filled cell; kind is muted, bright or inset."""
    out, x = [], 0
    for i, ch in enumerate(word):
        g = GLYPHS[ch]
        tone = 'muted' if i < split else 'bright'
        for y, row in enumerate(g):
            for k, c in enumerate(row):
                if c != ' ':
                    out.append((x + k, y, tone if c == '#' else 'inset'))
        x += len(g[0]) + 1
    return out, x - 1


def paths(cl, colours, ox=0, oy=0):
    lines = []
    for kind in ('inset', 'muted', 'bright'):
        d = ''.join('M%d %dh%dv%dh-%dz' % (ox + x * U, oy + y * U, U, U, U)
                    for x, y, k in cl if k == kind)
        if d:
            lines.append('<path d="%s" fill="%s"/>' % (d, colours[kind]))
    return lines


def wordmark(theme):
    cl, w = cells('macopt', 3)
    W, H = w * U, 7 * U
    return '\n'.join(['<svg width="%d" height="%d" viewBox="0 0 %d %d" fill="none" '
                      'shape-rendering="crispEdges" xmlns="http://www.w3.org/2000/svg">'
                      % (W, H, W, H)] + paths(cl, THEMES[theme]) + ['</svg>']) + '\n'


def icon():
    """'mo' centred on a rounded square, 1024 px (the macOS icon canvas)."""
    cl, w = cells('mo', 1)
    S, scale = 1024, 9             # 9 * 6 = 54 px per cell: "mo" is 540 px wide
    gw, gh = w * U * scale, 7 * U * scale
    ox, oy = (S - gw) / 2 / scale, (S - gh) / 2 / scale
    body = paths(cl, THEMES['dark'], 0, 0)
    return '\n'.join([
        '<svg width="%d" height="%d" viewBox="0 0 %d %d" xmlns="http://www.w3.org/2000/svg">' % (S, S, S, S),
        '<rect x="100" y="100" width="824" height="824" rx="185" fill="%s"/>' % ICON_BG,
        '<g shape-rendering="crispEdges" transform="scale(%d) translate(%g %g)">' % (scale, ox, oy),
    ] + body + ['</g>', '</svg>']) + '\n'


def grid():
    """Rows for the terminal: m muted, g green, i inset, space empty."""
    cl, w = cells('macopt', 3)
    rows = [[' '] * w for _ in range(7)]
    for x, y, k in cl:
        rows[y][x] = {'muted': 'm', 'bright': 'g', 'inset': 'i'}[k]
    return [''.join(r) for r in rows]


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def icon_pixels():
    """The icon at 1024 px as premultiplied RGBA floats, the same drawing as
    icon(): the rounded square's edge is anti-aliased (4 sub-rows per row);
    the cells fall on whole pixels."""
    S, x0, x1, r = 1024, 100, 924, 185
    bg = rgb(ICON_BG)
    px = [[(0.0, 0.0, 0.0, 0.0)] * S for _ in range(S)]
    for y in range(S):
        cov = [0.0] * S
        for sub in range(4):
            yy = y + (sub + 0.5) / 4
            if yy < x0 or yy >= x1:
                continue
            dy = max(x0 + r - yy, yy - (x1 - r), 0)
            dx = r - math.sqrt(max(r * r - dy * dy, 0)) if dy else 0
            a, b = x0 + dx, x1 - dx
            ia, ib = int(a), int(b)
            if ia == ib:
                cov[ia] += (b - a) / 4
                continue
            cov[ia] += (ia + 1 - a) / 4
            for i in range(ia + 1, ib):
                cov[i] += 0.25
            if ib < S:
                cov[ib] += (b - ib) / 4
        px[y] = [(bg[0] * c, bg[1] * c, bg[2] * c, 255 * c) for c in cov]
    cl, w = cells('mo', 1)
    cell = U * 9
    ox, oy = (S - w * cell) // 2, (S - 7 * cell) // 2
    for x, y, k in cl:
        c = rgb(THEMES['dark'][k]) + (255,)
        for yy in range(oy + y * cell, oy + (y + 1) * cell):
            row = px[yy]
            row[ox + x * cell:ox + (x + 1) * cell] = [c] * cell
    return px


def half(px):
    n = len(px) // 2
    return [[tuple((px[2 * y][2 * x][i] + px[2 * y][2 * x + 1][i] + px[2 * y + 1][2 * x][i]
                    + px[2 * y + 1][2 * x + 1][i]) / 4 for i in range(4))
             for x in range(n)] for y in range(n)]


def png(px, path):
    raw = bytearray()
    for row in px:
        raw.append(0)
        for r, g, b, a in row:
            k = 255 / a if a else 0
            raw += bytes((min(255, round(r * k)), min(255, round(g * k)),
                          min(255, round(b * k)), round(a)))

    def chunk(tag, data):
        return (struct.pack('>I', len(data)) + tag + data
                + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff))
    n = len(px)
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', n, n, 8, 6, 0, 0, 0))
                + chunk(b'IDAT', zlib.compress(bytes(raw), 9)) + chunk(b'IEND', b''))


def iconset(out):
    """The PNG sizes iconutil wants (icon_16x16.png … icon_512x512@2x.png)."""
    os.makedirs(out, exist_ok=True)
    by_size, px = {}, icon_pixels()
    while len(px) >= 16:
        by_size[len(px)] = px
        px = half(px)
    for pt in (16, 32, 128, 256, 512):
        png(by_size[pt], os.path.join(out, 'icon_%dx%d.png' % (pt, pt)))
        png(by_size[pt * 2], os.path.join(out, 'icon_%dx%d@2x.png' % (pt, pt)))


def social(path):
    """The repository's social preview: the wordmark on the icon's dark
    background, the tagline and what macopt runs on."""
    from PIL import Image, ImageDraw, ImageFont
    try:
        scalable = isinstance(ImageFont.load_default(size=20), ImageFont.FreeTypeFont)
    except (TypeError, ImportError):   # before 10.1 there is no size
        scalable = False
    if not scalable:
        sys.exit('logo.py social: needs Pillow 10.1 or later built with FreeType '
                 '(its default font only scales then)')
    S, W, H = 20, 1280, 640
    img = Image.new('RGB', (W, H), rgb(ICON_BG))
    d = ImageDraw.Draw(img)
    cl, w = cells('macopt', 3)
    ox, oy = (W - w * S) // 2, 110
    for kind in ('inset', 'muted', 'bright'):
        for x, y, k in cl:
            if k == kind:
                d.rectangle([ox + x * S, oy + y * S, ox + (x + 1) * S - 1, oy + (y + 1) * S - 1],
                            fill=rgb(THEMES['dark'][k]))
    lines = [
        (360, 46, '#EDEBEA', 'Tidy up macOS, one key at a time.'),
        (430, 30, THEMES['dark']['muted'], 'Check, tune and clean up a Mac from the terminal'),
        (472, 30, THEMES['dark']['muted'], 'Previews first, undo for the settings it changes'),
        (560, 26, THEMES['dark']['bright'], 'Intel and Apple silicon  \u00b7  macOS 10.15 and later  \u00b7  MIT'),
    ]
    for y, size, colour, text in lines:
        f = ImageFont.load_default(size=size)
        tw = d.textlength(text, font=f)
        d.text(((W - tw) / 2, y), text, font=f, fill=colour)
    img.save(path, optimize=True)


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == 'social':
        social(sys.argv[2])
        sys.exit(0)
    if len(sys.argv) == 3 and sys.argv[1] == 'iconset':
        iconset(sys.argv[2])
        sys.exit(0)
    if sys.argv[1:] == ['grid']:
        for r in grid():
            print('    "%s"' % r)
        sys.exit(0)
    os.makedirs(OUT, exist_ok=True)
    for theme in THEMES:
        open(os.path.join(OUT, 'macopt-%s.svg' % theme), 'w').write(wordmark(theme))
    open(os.path.join(OUT, 'icon.svg'), 'w').write(icon())
