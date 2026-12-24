# Updates graphify-out/ after code changes (graphify itself cannot read GDScript and would drop those files).
# usage: $(cat graphify-out/.graphify_python) tasks/graphify_update.py merge | label labels.json
#   merge: all code fresh (graphify_gd.py + Python/shell), documents and pictures from graph.json, except the files in
#          graphify-out/.graphify_chunk_*.json (re-read by an agent, see the graphify skill), then clusters and prints them.
#   label: labels.json {"0": "Name", ...} -> report, graph.html, manifest, cost; removes the temporary files.
import collections, datetime, glob, json, os, subprocess, sys
from pathlib import Path
from graphify.analyze import god_nodes, suggest_questions, surprising_connections
from graphify.build import build_from_json
from graphify.cluster import cluster, score_all
from graphify.detect import detect, save_manifest
from graphify.export import to_json
from graphify.extract import extract
from graphify.report import generate
ROOT = Path(__file__).resolve().parent.parent
os.chdir(ROOT)
O = Path('graphify-out')
load = lambda f: json.loads((O / f).read_text(encoding='utf-8'))
def save(f, d): (O / f).write_text(json.dumps(d, ensure_ascii=False), encoding='utf-8')

def merge():
    subprocess.run([sys.executable, 'tasks/graphify_gd.py', str(O / '.gd_ast.json')], check=True)
    gd = load('.gd_ast.json')
    tools = extract([p.resolve() for p in sorted(Path('tasks').rglob('*')) if p.suffix in ('.py', '.sh', '.m')], cache_root=Path('.'))
    full = 'users_' + str(ROOT).strip('/').lower().replace('/', '_').split('users_', 1)[-1] + '_'
    tools = json.loads(json.dumps(tools).replace(full, ''))   # no absolute paths in ids
    old, chunks = load('graph.json'), [json.loads(Path(c).read_text(encoding='utf-8')) for c in sorted(glob.glob(str(O / '.graphify_chunk_*.json')))]
    fresh = {n['source_file'] for c in chunks for n in c['nodes']}
    code = {n['id'] for n in gd['nodes'] + tools['nodes']}
    stale = lambda f: f in fresh or not f or f.endswith(('.gd', '.tscn', '.gdshader', '.py', '.sh', '.m')) or not Path(f).exists()
    nodes = {}
    for n in gd['nodes'] + tools['nodes']:
        nodes[n['id']] = dict(n, _origin='ast')
    drop = ('community', 'norm_label')
    for n in [n for c in chunks for n in c['nodes']] + [n for n in old['nodes'] if not stale(n['source_file'])]:
        nodes.setdefault(n['id'], {k: v for k, v in n.items() if k not in drop})
    edges, seen = [], set()
    # an old edge stays if its file was not read again and it is not a code edge (those are all fresh)
    kept = [e for e in old['links'] if not stale(e.get('source_file', ''))]
    for e in gd['edges'] + tools['edges'] + [e for c in chunks for e in c['edges']] + kept:
        k = (e['source'], e['target'], e['relation'])
        if e['source'] in nodes and e['target'] in nodes and k not in seen:
            seen.add(k); edges.append(e)
    hyper = {h['id']: h for h in old.get('hyperedges', []) + [h for c in chunks for h in c.get('hyperedges', [])]}
    hyper = [h for h in hyper.values() if all(n in nodes for n in h['nodes'])]
    ex = {'nodes': list(nodes.values()), 'edges': edges, 'hyperedges': hyper,
          'input_tokens': sum(c.get('input_tokens', 0) for c in chunks), 'output_tokens': sum(c.get('output_tokens', 0) for c in chunks)}
    save('.graphify_extract.json', ex)
    G = build_from_json(ex)
    if G.number_of_nodes() == 0: sys.exit('empty graph, nothing written')
    C = cluster(G)
    save('.graphify_analysis.json', {'communities': C, 'cohesion': score_all(G, C)})
    names, was = load('.graphify_labels.json'), {n['id']: n.get('community') for n in old['nodes']}
    print('%d nodes, %d edges, %d communities; code %d; dropped old edges %d' % (G.number_of_nodes(), G.number_of_edges(), len(C), len(code), len(old['links']) - len(kept)))
    for k, v in C.items():
        if len(v) < 3: continue
        prev = collections.Counter(was[n] for n in v if was.get(n) is not None).most_common(1)
        fs = collections.Counter(Path(G.nodes[n].get('source_file') or '?').name for n in v).most_common(4)
        print(k, len(v), names.get(str(prev[0][0]), '?') if prev else 'new', '|', ' '.join('%s:%d' % f for f in fs), '|', ', '.join(G.nodes[n].get('label', n)[:22] for n in sorted(v, key=G.degree, reverse=True)[:4]))

def label(path):
    ex, an = load('.graphify_extract.json'), load('.graphify_analysis.json')
    G = build_from_json(ex)
    C = {int(k): v for k, v in an['communities'].items()}; S = {int(k): v for k, v in an['cohesion'].items()}
    given = json.loads(Path(path).read_text(encoding='utf-8'))
    L = {k: given.get(str(k), 'Community %d' % k) for k in C}
    det = detect(ROOT)
    tok = {'input': ex['input_tokens'], 'output': ex['output_tokens']}
    (O / 'graph.json').unlink()   # to_json refuses to shrink a graph
    to_json(G, C, str(O / 'graph.json'))
    save('.graphify_labels.json', {str(k): v for k, v in L.items()})
    (O / 'GRAPH_REPORT.md').write_text(generate(G, C, S, L, god_nodes(G), surprising_connections(G, C), det, tok, '.', suggested_questions=suggest_questions(G, C, L)), encoding='utf-8')
    subprocess.run([str(Path(sys.executable).parent / 'graphify'), 'export', 'html'], check=True)
    save_manifest(det['files'])
    cost = load('cost.json')
    cost['runs'].append({'date': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'input_tokens': tok['input'], 'output_tokens': tok['output'], 'files': det['total_files']})
    cost['total_input_tokens'] += tok['input']; cost['total_output_tokens'] += tok['output']
    (O / 'cost.json').write_text(json.dumps(cost, indent=2))
    for f in list(O.glob('.graphify_chunk_*.json')) + [O / f for f in ('.gd_ast.json', '.graphify_extract.json', '.graphify_analysis.json', '.graphify_detect.json', '.graphify_incremental.json', '.graphify_old.json')]:
        f.unlink(missing_ok=True)

merge() if sys.argv[1:2] == ['merge'] else label(sys.argv[2])
