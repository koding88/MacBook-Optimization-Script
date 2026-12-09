# kind: read
# tools/ai-review.py without GitHub or Ollama: the numbered diff, which lines
# a comment may point at, files left out, and how the model's answer becomes
# a review (valid line kept, the rest in the body, @mentions defused,
# replies that are not a JSON object), the prompt it sends and the web
# lookups (limit, http(s) only).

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
many = json.dumps({'summary': 's', 'comments': [
    {'path': 'a.sh', 'line': 12, 'severity': 'low', 'body': 'n%d' % i} for i in range(30)]})
body, comments = r.build(many, ok, 'm', 'abcdef0123')
eq('at most 25 line comments', len(comments), r.MAX_COMMENTS)
eq('the rest in the body', body.count('a.sh:12'), 30 - r.MAX_COMMENTS)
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

# Lookups: the model asks for web searches until it stops or reaches the
# limit; the last request asks for the review's JSON shape, without tools.
reqs = []
def chatty(url, token, data=None, method=None, timeout=60, accept=None):
    reqs.append(data)
    if 'tools' in data:
        return {'message': {'content': '', 'tool_calls': [
            {'function': {'name': 'web_search', 'arguments': {'query': 'q%d' % len(reqs)}}},
            {'function': {'name': 'web_fetch', 'arguments': '{"url": "file:///etc/passwd"}'}}]}}
    return {'message': {'content': '{"summary": "done", "comments": []}'}}
looked = []
r.call = chatty
r.web = lambda key, name, args: looked.append((name, args)) or 'result'
eq('lookups: the answer', r.ask('key', 'model', 'prompt'), '{"summary": "done", "comments": []}')
eq('lookups: at most the limit', len(looked), r.MAX_LOOKUPS)
eq('lookups: arguments given as text are read', looked[1], ('web_fetch', {'url': 'file:///etc/passwd'}))
eq('lookups: the last request', ('format' in reqs[-1], 'tools' in reqs[-1]), (True, False))
eq('lookups: results go back to the model', any(m.get('role') == 'tool' for m in reqs[-1]['messages']), True)
# A tool name comes from the model: it never starts a line of the log, where
# GitHub reads "::command::" lines as workflow commands.
import contextlib, io
def evil(url, token, data=None, method=None, timeout=60, accept=None):
    if 'tools' in data and not any(m.get('role') == 'tool' for m in data['messages']):
        return {'message': {'content': '', 'tool_calls': [{'function': {
            'name': 'web_search\n::error file=x.sh,line=1::injected\n::add-mask::y', 'arguments': {'query': 'q'}}}]}}
    return {'message': {'content': '{"summary": "done", "comments": []}'}}
r.call = evil
log = io.StringIO()
with contextlib.redirect_stdout(log):
    r.ask('key', 'model', 'prompt')
eq('lookups: no workflow command from a tool name', [l for l in log.getvalue().split('\n') if l.startswith('::')], [])

# An empty answer (a thinking model that only thought): once more without
# thinking; still nothing, then a review that says so.
tries = []
def quiet(url, token, data=None, method=None, timeout=60, accept=None):
    if 'tools' in data:
        return {'message': {'content': ''}}
    tries.append(data.get('think', 'default'))
    return {'message': {'content': '' if len(tries) == 1 else '{"summary": "late", "comments": []}'}}
r.call = quiet
eq('empty answer: tried again', (r.ask('k', 'm', 'p'), tries), ('{"summary": "late", "comments": []}', ['default', False]))
# Still nothing: two tries, the second without thinking; the review says
# it is no review, not a clean one.
tries.clear()
def silent(url, token, data=None, method=None, timeout=60, accept=None):
    if 'tools' not in data:
        tries.append(data.get('think', 'default'))
    return {'message': {'content': ''}, 'done_reason': 'length'}
r.call = silent
eq('still empty: nothing', r.ask('k', 'm', 'p'), '')
eq('still empty: two tries', tries, ['default', False])
body, comments = r.build('', ok, 'm', 'abcdef0123')
eq('nothing: not a clean review', (body.startswith('**AI review: no review**'), comments), (True, []))
eq('nothing: says why', '2 tries: nothing (stopped: length); nothing (stopped: length)' in body, True)
eq('a fenced answer counts', r.json_object('```json\n{"summary": "s", "comments": []}\n```')['summary'], 's')
# Prose first, then JSON: tried again. An empty review counts as no answer.
seq = ['I cannot do that.', '{"summary": "", "comments": []}', '{"summary": "ok", "comments": []}']
def steps(url, token, data=None, method=None, timeout=60, accept=None):
    if 'tools' in data:
        return {'message': {'content': ''}}
    return {'message': {'content': seq.pop(0)}, 'done_reason': 'stop'}
r.call = steps
eq('prose, then an empty review: no answer', r.ask('k', 'm', 'p'), '')
eq('prose, then an empty review: why', r.ASK_NOTE, '2 tries: no JSON object (stopped: stop); an empty review (stopped: stop)')
asked = []
def fine(url, token, data=None, method=None, timeout=60, accept=None):
    if 'tools' in data:
        return {'message': {'content': ''}}
    asked.append(data.get('think', 'default'))
    return {'message': {'content': '{"summary": "fine", "comments": []}'}}
r.call = fine
eq('a good answer clears the old note', (r.ask('k', 'm', 'p'), r.ASK_NOTE), ('{"summary": "fine", "comments": []}', ''))
eq('a good answer: asked once', asked, ['default'])
# urllib raises on a 4xx (how Ollama refuses think: false): named, not a traceback.
import io, urllib.error
def http400(url, token, data=None, method=None, timeout=60, accept=None):
    if 'tools' in data or 'think' not in data:
        return {'message': {'content': ''}, 'done_reason': 'length'}
    raise urllib.error.HTTPError(url, 400, 'Bad Request', {}, io.BytesIO(b'{"error": "m does not support thinking"}'))
r.call = http400
eq('http 400 on the retry: no crash', r.ask('k', 'm', 'p'), '')
eq('http 400 on the retry: said', 'the second try failed (ollama: HTTP 400 m does not support thinking)' in r.ASK_NOTE, True)
def down(url, token, data=None, method=None, timeout=60, accept=None):
    raise urllib.error.URLError('connection refused')
r.call = down
try:
    r.chat('k', {}, 5); got = 'no error'
except SystemExit as e:
    got = str(e)
eq('network error: named', got, 'ollama: <urlopen error connection refused>')
# A model that will not turn thinking off: the second try ends the asking.
def nothink(url, token, data=None, method=None, timeout=60, accept=None):
    if 'tools' in data or 'think' not in data:
        return {'message': {'content': ''}, 'done_reason': 'length'}
    return {'error': 'model does not support thinking'}
r.call = nothink
eq('think refused: no crash', r.ask('k', 'm', 'p'), '')
eq('think refused: said', 'the second try failed (ollama: model does not support thinking)' in r.ASK_NOTE, True)
# An error on the first try is not swallowed into the note: the run stops with it.
def firstbad(url, token, data=None, method=None, timeout=60, accept=None):
    if 'tools' in data:
        return {'message': {'content': ''}}
    return {'error': 'unauthorized'}
r.call = firstbad
try:
    r.ask('k', 'm', 'p'); first = 'no error'
except SystemExit as e:
    first = str(e)
eq('first try error: raised', first, 'ollama: unauthorized')
# A note with a mention and newlines is made safe in the review body.
r.ASK_NOTE = 'x\n@someone'
eq('note made safe', '@\u200bsomeone' in r.build('', True, 'm', 'abc1234')[0], True)
r.call = lambda url, token, data=None, **k: {'error': "model 'x' not found"}
try:
    r.ask('k', 'm', 'p'); fails.append('an Ollama error was not raised')
except SystemExit as e:
    eq('an Ollama error is named', str(e), "ollama: model 'x' not found")

# web_fetch only reads http(s) pages.
import importlib
r2 = importlib.util.module_from_spec(s); s.loader.exec_module(r2)
r2.call = lambda *a, **k: fails.append('web_fetch called for a file URL')
eq('web_fetch: not a file URL', r2.web('key', 'web_fetch', {'url': 'file:///etc/passwd'}), 'only http(s) addresses')
eq('unknown tool', r2.web('key', 'rm', {}), 'no such tool')

# Which service answers: Tavily when its key is set, else Ollama.
import os
hit = []
r2.call = lambda url, token, data=None, **k: hit.append((url, token)) or {'results': [{'title': 't', 'url': 'u', 'content': 'c', 'raw_content': 'page'}]}
os.environ['TAVILY_API_KEY'] = 'tv'
r2.web('ok', 'web_search', {'query': 'x'}); eq('tavily page', r2.web('ok', 'web_fetch', {'url': 'https://a'}), 'page')
del os.environ['TAVILY_API_KEY']
r2.web('ok', 'web_search', {'query': 'x'})
eq('services', [u.split('/')[2] + ' ' + t for u, t in hit],
   ['api.tavily.com tv', 'api.tavily.com tv', 'ollama.com ok'])
print('\n'.join(fails) or 'all good')
PY
)
check "ai-review.py: diff and review" eq "$(tail -n 1 <<< "$out")" "all good"
