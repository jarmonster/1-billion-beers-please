# Token tally for one Claude Code session of this project (main + its agents), deduplicated by message id.
# usage: python3 tasks/usage.py [session-id]   (default: the most recently modified session)
# Cost units = Opus-input-token equivalents: cache read 0.1x, cache write 1.25x, output 5x;
# Sonnet ~0.6x and Haiku ~0.2x of Opus (assumed ratios, for comparing rounds, not for billing).
import collections, glob, json, os, sys
D = os.path.expanduser('~/.claude/projects/-Users-deerman-Desktop-projects-game')
sid = sys.argv[1] if len(sys.argv) > 1 else os.path.basename(max(glob.glob(D + '/*.jsonl'), key=os.path.getmtime))[:-6]
SCALE = {'opus': 1.0, 'sonnet': 0.6, 'haiku': 0.2}
W = {'input_tokens': 1.0, 'cache_read_input_tokens': 0.1, 'cache_creation_input_tokens': 1.25, 'output_tokens': 5.0}

def tally(paths):
    msgs, imgs = {}, 0
    for p in paths:
        for line in open(p):
            try:
                m = json.loads(line).get('message', {})
            except ValueError:
                continue
            if not isinstance(m, dict):
                continue
            if m.get('usage') and m.get('id'):
                msgs[m['id']] = (m.get('model', '?'), m['usage'])
            for b in m.get('content') if isinstance(m.get('content'), list) else []:
                if isinstance(b, dict) and isinstance(b.get('content'), list):
                    imgs += sum(1 for x in b['content'] if isinstance(x, dict) and x.get('type') == 'image')
    t = collections.defaultdict(collections.Counter)
    for model, u in msgs.values():
        t[model]['requests'] += 1
        for k in W:
            t[model][k] += u.get(k) or 0
    return t, imgs

total = 0.0
for label, paths in (('main', [f'{D}/{sid}.jsonl']), ('agents', glob.glob(f'{D}/{sid}/subagents/*.jsonl'))):
    t, imgs = tally(paths)
    print(f'{label}: {len(paths)} transcript(s), {imgs} images')
    for model, c in sorted(t.items()):
        units = sum(c[k] * W[k] for k in W) * next((v for k, v in SCALE.items() if k in model), 1.0)
        total += units
        ctx = (c['cache_read_input_tokens'] + c['cache_creation_input_tokens']) / max(1, c['requests'])
        print(f"  {model:22} req {c['requests']:4}  avg ctx {ctx/1000:5.0f}k  out {c['output_tokens']/1000:6.0f}k  units {units/1e6:5.2f}M")
print(f'session {sid}: {total/1e6:.2f}M cost units')
