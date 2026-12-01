# kind: read
# tools/ai-review.py without GitHub or Ollama: the numbered diff, which lines
# a comment may point at, files left out, and how the model's answer becomes
# a review (valid line kept, the rest in the body, @mentions defused,
# replies that are not a JSON object), and the prompt it sends.

check "python3" command -v python3
out=$(python3 - <<'PY' 2>&1
import importlib.util, json
s = importlib.util.spec_from_file_location('r', 'tools/ai-review.py')
r = importlib.util.module_from_spec(s); s.loader.exec_module(r)
fails = []
def eq(what, got, want):
    if got != want:
        fails.append('%s: got %r, want %r' % (what, got, want))

files = [
    {'filename': 'a.sh', 'status': 'modified', 'patch':
     '@@ -10,4 +10,5 @@ f() {\n ctx\n-old\n+new\n+added\n ctx2\n\\ No newline at end of file'},
    {'filename': 'assets/x.png', 'status': 'added'},
    {'filename': 'big.txt', 'status': 'added', 'patch': '@@ -0,0 +1,1 @@\n+' + 'x' * (r.MAX_DIFF + 10)},
]
diff, ok, cut = r.numbered(files)
eq('lines that take comments', sorted(ok['a.sh']), [10, 11, 12, 13])
eq('a deleted line has no number', '      -old' in diff, True)
eq('an added line is numbered', '   11 +new' in diff, True)
eq('binary not shown', 'assets/x.png' in ok, False)
eq('too long: left out', cut, ['big.txt'])

reply = json.dumps({'summary': 'Ask @someone.', 'comments': [
    {'path': 'a.sh', 'line': 12, 'severity': 'high', 'body': 'real'},
    {'path': 'a.sh', 'line': 99, 'severity': 'low', 'body': 'off the diff'},
    {'path': 'nope', 'line': 1, 'severity': 'odd', 'body': 'unknown file'}]})
body, comments = r.build(reply, ok, 'm', 'abcdef0123', cut)
eq('one line comment', [(c['path'], c['line']) for c in comments], [('a.sh', 12)])
eq('the others in the body', ('a.sh:99' in body, 'nope:1' in body), (True, True))
eq('unknown severity is low', '**low** · unknown file' in body, True)
eq('mentions defused', '@someone' in body, False)
eq('left-out files named', '`big.txt`' in body, True)
for bad in ('not json at all', '[1, 2]', '{"summary": "s", "comments": {"x": 1}}', 'x {"a": } y'):
    body, comments = r.build(bad, ok, 'm', 'abcdef0123')
    eq('reply %r: no line comments' % bad, comments, [])
eq('a JSON object inside text', r.parse('sure: {"summary": "s", "comments": []} done')['summary'], 's')

# The system prompt: today's date filled in, the bash examples left as they are.
import datetime
sent = {}
def fake(url, token, data=None, method=None, timeout=60, accept=None):
    sent['system'] = data['messages'][0]['content']
    return {'message': {'content': '{}'}}
r.call = fake
r.ask('key', 'model', 'prompt')
eq('prompt: today', datetime.date.today().isoformat() in sent['system'], True)
eq('prompt: bash kept', '${x,,}' in sent['system'], True)
eq('prompt: nothing left to fill', '{today}' in sent['system'], False)
print('\n'.join(fails) or 'all good')
PY
)
check "ai-review.py: diff and review" eq "$out" "all good"
