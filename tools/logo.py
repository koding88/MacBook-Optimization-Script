"""logo.py — draws the macopt wordmark and app icon into assets/logo.

usage: python3 tools/logo.py          write the SVG files
       python3 tools/logo.py grid     print the rows src/screens/about.sh uses

The wordmark follows the style of the OpenCode logo: lower-case letters on a
6 px grid, one empty cell between letters, each counter dark below its first
row, and two tones ("mac" muted, "opt" in macopt's green).
  '#' letter   '.' inset (dark)   ' ' empty
"""
import os
import sys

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


if __name__ == '__main__':
    if sys.argv[1:] == ['grid']:
        for r in grid():
            print('    "%s"' % r)
        sys.exit(0)
    os.makedirs(OUT, exist_ok=True)
    for theme in THEMES:
        open(os.path.join(OUT, 'macopt-%s.svg' % theme), 'w').write(wordmark(theme))
    open(os.path.join(OUT, 'icon.svg'), 'w').write(icon())
