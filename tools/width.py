# width.py <columns> <file> — fail when a line of a recorded terminal session
# (script(1) output, colours stripped) is wider than <columns>. CJK characters
# count as two columns.
import re
import sys
import unicodedata

w = int(sys.argv[1])
bad = 0
data = open(sys.argv[2], encoding='utf-8', errors='replace').read()
data = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', data)
data = re.sub(r'<<[^<>\n]*>>', '', data)   # markers tests/drive.py adds
# A byte that is not UTF-8 (a character cut in half) fails the run too.
for line in re.split(r'[\r\n]', data):
    if '�' in line:
        bad += 1
        print('OVER not UTF-8', repr(line[:90]))

for line in re.split(r'[\r\n]', data):
    # A tab moves to the next multiple of 8 columns, as a terminal shows it.
    # Combining marks (a decomposed Vietnamese "á") take no column of their own.
    n = 0
    for c in line:
        n = (n // 8 + 1) * 8 if c == '\t' else n + (
            0 if unicodedata.combining(c) else
            2 if unicodedata.east_asian_width(c) in 'WF' else 1)
    if n > w:
        bad += 1
        print('OVER', n, repr(line[:90]))
print('w', w, 'over', bad)
sys.exit(1 if bad else 0)
