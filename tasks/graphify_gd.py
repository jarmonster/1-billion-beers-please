# GDScript reader for graphify (which has no .gd support): nodes and edges for scripts, scenes and shaders.
# Whole update: python3 tasks/graphify_update.py (never plain `graphify update`: it would drop every .gd file).
# usage: python3 tasks/graphify_gd.py out.json     Deterministic, no LLM. Schema = graphify's AST output.
#   EXTRACTED: extends, preload/load/res:// paths, calls inside a file or through a preloaded alias / autoload.
#   INFERRED (0.75): x.method() on an untyped object, when exactly one script of the project defines `method`.
import collections, json, os, re, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
norm = lambda s: re.sub(r'[^a-z0-9]+', '_', s.lower()).strip('_')
def fid(rel):
    d, b = os.path.split(rel)
    st = norm(os.path.splitext(b)[0]) + {'.tscn': '_scene', '.gdshader': '_shader'}.get(os.path.splitext(b)[1], '')
    return (norm(os.path.basename(d)) + '_' if d else '') + st
files = []
for top in ('scripts', 'scenes', 'shaders'):
    for d, _, fs in os.walk(os.path.join(ROOT, top)):
        files += [os.path.relpath(os.path.join(d, f), ROOT) for f in fs if f.endswith(('.gd', '.tscn', '.gdshader'))]
files.sort()
nodes, edges, seen = {}, [], set()
def node(i, label, src, line):
    nodes.setdefault(i, {'id': i, 'label': label, 'file_type': 'code', 'source_file': src, 'source_location': 'L%d' % line,
                         '_origin': 'ast'})   # ast: stops graphify merging same-named files and methods
def edge(a, b, rel, src, line, conf='EXTRACTED', score=1.0):
    if a != b and (a, b, rel) not in seen:
        seen.add((a, b, rel))
        edges.append({'source': a, 'target': b, 'relation': rel, 'confidence': conf, 'confidence_score': score,
                      'source_file': src, 'source_location': 'L%d' % line, 'weight': 1.0})
def strip(line):   # code without comment; strings kept
    out, q = '', None
    for i, c in enumerate(line):
        if q:
            if c == q and line[i - 1] != '\\': q = None
        elif c in '"\'': q = c
        elif c == '#': break
        out += c
    return out
paths = {'res://' + f: fid(f) for f in files}
auto = {}
for m in re.finditer(r'^(\w+)="\*?(res://[^"]+\.gd)"', open(ROOT + '/project.godot').read(), re.M):
    auto[m[1]] = m[2][6:]
src = {f: open(os.path.join(ROOT, f), encoding='utf-8').read().split('\n') for f in files}
defs = collections.defaultdict(dict)       # file -> function/signal name -> node id (file level)
owners = collections.defaultdict(set)      # method name -> node ids
scope = {}                                 # file -> [(line, node id)] of the enclosing function
for f in files:
    i = fid(f); node(i, os.path.basename(f), f, 1)
    if not f.endswith('.gd'): continue
    cls, sc = None, []
    for n, raw in enumerate(src[f], 1):
        m = re.match(r'(\t*)class (\w+)', raw)
        if m:
            cls = i + '_' + norm(m[2]); node(cls, m[2], f, n); edge(i, cls, 'contains', f, n)
            defs[f][m[2]] = cls; continue
        if raw and not raw[0].isspace() and not raw.startswith('#'): cls = None
        m = re.match(r'(\t*)(?:static )?func (\w+)', raw)
        if m:
            own = cls if m[1] and cls else i
            k = own + '_' + norm(m[2]); node(k, m[2] + '()', f, n); edge(own, k, 'method' if own != i else 'contains', f, n)
            sc.append((n, k))
            if own == i: defs[f][m[2]] = k
            owners[m[2]].add(k); continue
        m = re.match(r'signal (\w+)', raw)
        if m:
            k = i + '_' + norm(m[1]); node(k, 'signal ' + m[1], f, n); edge(i, k, 'contains', f, n)
            defs[f][m[1]] = k; owners[m[1]].add(k)
        if raw and not raw[0].isspace() and not raw.startswith(('#', ')', '}', ']')): sc.append((n, i))
    scope[f] = sc
def where(f, n):
    cur = fid(f)
    for ln, k in scope[f]:
        if ln > n: break
        cur = k
    return cur
parent = {}
for f in files:
    if f.endswith('.gd'):
        m = re.search(r'^extends "res://([^"]+)"', '\n'.join(src[f]), re.M)
        if m and m[1] in src: parent[f] = m[1]
def lookup(f, name):   # own file, then base scripts
    while f:
        if name in defs[f]: return defs[f][name]
        f = parent.get(f)
BUILTIN = set('get set setup start stop make build tick wants begin end play free add_child call emit connect size clear has erase append duplicate title'.split())
for f in files:
    alias = dict(auto)
    for n, raw in enumerate(src[f], 1):
        line = strip(raw)
        me = where(f, n) if f.endswith('.gd') else fid(f)
        m = re.match(r'\s*(?:const|var|static var) (\w+)\s*(?::=|:\s*\w+\s*=|=)\s*(?:pre)?load\("res://([^"]+)"\)', line)
        if m: alias[m[1]] = m[2]
        for p in re.findall(r'res://[\w/.\-]+\.(?:gd|tscn|gdshader)', line):
            if p in paths:
                edge(fid(f), paths[p], 'inherits' if re.match(r'extends ', line) else 'imports', f, n)
        for p in re.findall(r'res://(data/[\w.\-]+\.json)', line):   # one node per data file
            if os.path.exists(os.path.join(ROOT, p)):
                node(fid(p), os.path.basename(p), p, 1); edge(fid(f), fid(p), 'references', f, n)
        if not f.endswith('.gd') or re.match(r'\s*(?:static )?func |\s*signal |\s*class ', line): 
            continue
        if f == 'scripts/jobs/jobs.gd' and line.startswith('const MODULES'):
            for name in re.findall(r'"(\w+)"', line):
                p = 'scripts/jobs/%s.gd' % name
                if p in src: edge(fid(f), fid(p), 'imports', f, n)
        for g in re.findall(r'\.play\("(\w+)"', line):
            p = 'scripts/minigames/%s.gd' % g
            if p in src: edge(me, fid(p), 'calls', f, n)
        code = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
        for m in re.finditer(r'(?:([\w\]\)]+)\.)?\b(\w+)\b(\s*\(|\.(?:emit|connect|bind)\b|(?=\s*[,)]))', code):
            obj, name, tail = m[1], m[2], m[3]
            if not obj or obj in ('self', 'super'):
                t = lookup(f, name)
                if obj == 'super' and f in parent: t = lookup(parent[f], name)
                if t and t != me: edge(me, t, 'references' if not tail.strip().startswith('(') else 'calls', f, n)
            elif obj in alias and alias[obj] in src:
                t = lookup(alias[obj], name)
                if t: edge(me, t, 'calls', f, n)
            elif tail and (tail.strip().startswith('(') or 'connect' in tail or 'emit' in tail) and name not in BUILTIN and len(name) > 3:
                own = owners.get(name, ())
                if len(own) == 1: edge(me, next(iter(own)), 'calls', f, n, 'INFERRED', 0.75)
json.dump({'nodes': list(nodes.values()), 'edges': edges, 'input_tokens': 0, 'output_tokens': 0}, open(sys.argv[1], 'w'), indent=1)
print('GDScript: %d files, %d nodes, %d edges (%d inferred)' % (len(files), len(nodes), len(edges), sum(e['confidence'] != 'EXTRACTED' for e in edges)))
