"""Compact confirmed observations. Keep only public local signatures and statistics."""
from collections import Counter, defaultdict
from hashlib import sha256
import json
import math
from pathlib import Path
import sys

def dist(items):
    v = sorted(items)
    return {k: v[math.ceil(p * len(v)) - 1]
            for k,p in [('median',.5),('p95',.95),('p99',.99),('max',1)]}

def summarize(root):
    folder = root / 'fills'
    report = json.loads((folder / 'gpr3.json').read_text())
    if (folder / 'secondary.json').exists():
        sibling = json.loads((folder / 'secondary.json').read_text())
        sibling.pop('checks')
        report['secondary'] = sibling
    by_sig = defaultdict(list)
    for line in (root / 'scheduler.trace').read_text().splitlines():
        _, event, _, sig, worker = line.split()
        by_sig[sig].append((event,worker))
    stages = defaultdict(list)
    waves = []
    for line in (folder / 'batches.jsonl').read_text().splitlines():
        wave = json.loads(line)
        rows = wave.pop('rows')
        waves.append(dict(**wave,n=len(rows)))
        stages[wave['stage']].extend(rows)
    summary = {}
    signed = set()
    for name, rows in stages.items():
        assigned, common, events = Counter(),set(rows[0]['writable']),Counter()
        for r in rows:
            sig = r['signature']
            assert sig not in signed
            signed.add(sig)
            common.intersection_update(r['writable'])
            trace = by_sig[sig]
            assert {'admitted','assigned','worker'}.issubset(x[0] for x in trace)
            assigned.update(worker for step,worker in trace if step=='assigned')
            events.update(step for step,_ in trace)
        summary[name] = dict(n=len(rows),workers=assigned,stages=events,common=sorted(common),
            slots=len(set(r["slot"] for r in rows)),writable=dist([len(r["writable"]) for r in rows]),
            **{k:dist([r[k] for r in rows]) for k in ['cu','bytes','keys','ms']},
            total_cu=sum(r["cu"] for r in rows),
            signature_digest=sha256(''.join(sorted(r["signature"] for r in rows)).encode()).hexdigest(),
            samples=[{k:x for k,x in r.items() if k!='writable'} for r in (rows[0],rows[-1])])
    asserts = report.pop("checks")
    main = []
    indexed = {saved['signature']: path for path,saved in receipts(folder)}
    for check in asserts:
        n = check['label']
        if 'portfolio individual' not in n:
            continue
        assert check['version']==1 and check['ws'] and check['wsErrorMatchesFinalized']
        idx = indexed[check['signature']]
        raw = json.loads(idx.with_name(idx.name.replace("wire-","transaction-")).read_text())
        sim = json.loads(idx.with_name(idx.name.replace("wire-","simulation-")).read_text())['value']
        h = raw["transaction"]["message"]["header"]
        keys = raw["transaction"]["message"]["accountKeys"]
        assert raw["meta"]["err"]==check["error"]
        main.append(dict(label=n.removeprefix('portfolio individual '),signature=check["signature"],
            cu=check["computeUnits"],bytes=check["bytes"],keys=len(keys),
            writes=len(keys)-h['numReadonlyUnsignedAccounts']-h['numReadonlySignedAccounts'],
            simulated_loaded_bytes=sim['loadedAccountsDataSize'],err=check["error"],
            slot=raw['slot'],confirmed_ms=check["signedToConfirmedMs"]))
    files = ['clearing','maker-a','maker-b','timed-oracle']
    return dict(report=report, rounds=waves, waves=summary, lifecycle=main,
                validator_sha256=(root/'artifacts.sha256').read_text().split()[0],
                validator=(root/'validator-version.txt').read_text().strip(),
                programs={name:sha256((root/(name+'.so')).read_bytes()).hexdigest() for name in files})

def receipts(folder):
    for path in folder.glob("wire-*.json"):
        yield path,json.loads(path.read_text())

if __name__=='__main__':
    print(json.dumps(summarize(Path(sys.argv[1])),sort_keys=True,indent=2))
