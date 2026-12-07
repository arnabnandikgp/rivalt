"""Export public receipt metrics only. Run from the repository root after the signed runs."""
import argparse
import gzip
import hashlib
import json
import math
import statistics
from pathlib import Path

def load(path):
    return json.loads(path.read_text())

def emit(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")

def sha(data):
    return hashlib.sha256(data).hexdigest()

def stats(seq):
    values = sorted(x for x in seq if x is not None)
    if not values:
        return None
    def q(f):
        return values[math.ceil(f*len(values))-1]
    return dict(n=len(values), min=values[0], median=statistics.median(values),
                p95=q(.95), p99=q(.99), max=values[-1])

def compress(dest, data):
    dest.write_bytes(gzip.compress(data, mtime=0))

def runtime_report(rt, src, dest):
    data = (src/'attempts.jsonl').read_bytes()
    rows = [json.loads(l) for l in data.splitlines()]
    setup = load(src/'setup.json')
    compress(dest/(rt+'.jsonl.gz'), data)
    emit(dest/(rt+'-setup.json'), setup)
    finalized = None
    if rt != 'litesvm':
        replay = load(src/'finalized.json')
        assert set(replay['receipts']) == {r['signature'] for r in rows} | {r['signature'] for r in setup}
        finalized = replay['count']
        compress(dest/(rt+'-finalized.json.gz'), json.dumps(replay,sort_keys=True).encode())
    # Quality control on every pair, including warmups and the third identity.
    pairs = {}
    for row in rows:
        case, variant = row['case_id'].rsplit('/', 1)
        assert variant not in pairs.setdefault(case, {})
        pairs[case][variant] = row
    same_slot = 0
    for pair in pairs.values():
        scalar, batch = pair['scalar'], pair['batch']
        assert scalar['side'] == batch['side'] and scalar['signed_limits'] == batch['signed_limits']
        assert scalar['signed_candidate_ids'] == batch['signed_candidate_ids']
        assert scalar['work']['quote_calls'] == batch['work']['quote_points']
        assert batch['work']['quote_calls'] == 1
        assert [p['lots'] for p in scalar['quoted_points']] == [p['lots'] for p in batch['quoted_points']]
        if scalar['snapshot_id'] == batch['snapshot_id']:
            assert scalar['quoted_points'] == batch['quoted_points']
            same_slot += 1
    all_groups = []
    for strategy in ('canonical','contextual'):
        primary_id = 0 if strategy == 'canonical' else 1
        for n in (1,4,8,16,32):
            modes = {}
            for k in ('C','D'):
                obs = [r['work'] for r in rows if r['rep']>=0 and r['strategy']==strategy and
                       r['signed_candidate_ids'] == [primary_id] and r['variant']==k and r['work']['quote_points']==n]
                assert len(obs)==30, (rt,strategy,n,k,len(obs))
                assert all(len(x['writable_keys'])==1 for x in obs)
                complete=[x for x in obs if x['call_log_complete']]
                modes[k]={f:stats(x[f] for x in obs) for f in ('cu_total','wire_bytes','latency_ms','loaded_bytes','fee_lamports')}
                modes[k]['producer_inclusive_cu']=stats(sum(x['cu_per_call']) for x in complete)
                modes[k]['outside_metered_producer_cu']=stats(x['cu_total']-sum(x['cu_per_call']) for x in complete)
                modes[k]['complete_cpi_logs']=len(complete)
            reduction=1-modes['D']['cu_total']['median']/modes['C']['cu_total']['median']
            all_groups.append(dict(strategy=strategy,points=n,measured=modes,batch_saving_pct=round(100*reduction,2)))
    return dict(attempts=len(rows), independently_timed_pairs=len(pairs), same_slot_pairs=same_slot, setup_and_diagnostics=len(setup),expected_failed_transactions=sum(r['err'] is not None for r in setup),
                finalized_receipt_matches=finalized, commit=sorted({r['commit'] for r in rows}),
                groups=all_groups, attempt_file_sha256=sha(data))

def control(root, out):
    d=root/'control/fills'
    replay=load(d/'replay.json')
    summary=load(d/'summary.json')['stats']
    selected=[]
    for row in replay['resources']:
        if row['label'] not in ('route JIT with live reprice','route explicit close with exact signed legs'):
            continue
        stat=next(x for x in summary if x['label']==row['label'])
        idx=next(p.stem.split('-')[1] for p in d.glob('wire-*.json') if load(p)['signature']==stat['signature'])
        meta=load(d/('transaction-'+idx+'.json'))['meta']
        selected.append({**row, 'version':stat['version'],'signature':stat['signature'],'fee_lamports':int(stat['feeLamports']),
                         'program_meter_lines':[s for s in meta['logMessages'] if ' consumed ' in s]})
    pub=load(d/'reprice/transaction-0.json')
    wire=load(d/'reprice/wire-0.json')
    assert pub['version']==wire['version']==1
    keys=pub['transaction']['message']['accountKeys']
    header=pub['transaction']['message']['header']
    emitted=dict(revision='1c42cc8b1b5fc36efa8884b391a8dab21bd8779b', runtime='Surfpool 1.7.0', fills=selected,
                 ordinary_publication=dict(cu=pub['meta']['computeUnitsConsumed'], bytes=wire['wireBytes'], version=1, static_accounts=len(keys),
                  writable=len(keys)-header['numReadonlySignedAccounts']-header['numReadonlyUnsignedAccounts'],
                  fee_lamports=pub['meta']['fee'],signature=wire['signature'],program_meter_lines=[s for s in pub['meta']['logMessages'] if ' consumed ' in s]),
                 replay={k:replay[k] for k in ('routes','committed','revertedRoutes','revertedFills')},
                 programs={p:sha((root/'control'/p).read_bytes()) for p in ('clearing.so','maker-a.so','maker-b.so')},
                 oracle_sha256=sha(Path('.local/v03/oracle/rivalt_v03_test_oracle.so').read_bytes()))
    assert len(selected)==2
    emit(out/'control.json',emitted)

def finalized_diagnostics(bank, terms):
    setup = load(bank / 'setup.json')
    replay = load(bank / 'finalized.json')
    first = json.loads((bank / 'attempts.jsonl').read_text().splitlines()[0])
    events = [
        dict(row, finalized_hash=replay['receipts'][row['signature']])
        for row in setup if any(term in row['label'] for term in terms)
    ]
    assert events
    return dict(commit=first['commit'], finalized_count=replay['count'], events=events)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root',type=Path,default=Path('.local/r02'))
    parser.add_argument('--rpc-root',type=Path,default=Path('.local/r02/replicated'))
    args=parser.parse_args()
    target=Path('research/r02')
    raw=target/'raw'; raw.mkdir(exist_ok=True)
    results=target/'results'; results.mkdir(exist_ok=True)
    reports={rt:runtime_report(rt,(args.root if rt=='litesvm' else args.rpc_root)/rt,raw)
             for rt in ('litesvm','surfpool','native-agave')}
    emit(results/'quotes.json', reports)
    control(args.root,results)
    lifecycle={}
    for mode in ('default','compatible'):
        bank=args.root/('upgrade-'+mode)/'native-agave'
        record = finalized_diagnostics(bank, (
            'upgrade local', 'rotates upgrade', 'presigned quote', 'co-signed new',
            'superseded epoch', 'quote/reapproved',
        ))
        record['deactivated_features'] = (
            ['B8JJXCy5amZyWG9r7EnUYLwzXSXTxG7GZ1qZ1qggo83g'] if mode == 'compatible' else []
        )
        lifecycle[mode] = record
    emit(results/'upgrade.json',lifecycle)
    firms = {
        rt: finalized_diagnostics(args.root / 'firm' / rt, (
            'third executable authority', 'approve code and consent 2', 'consent for third lane',
            'updater cannot publish for third lane', 'independent delegated reprice', 'quote/independent reprice',
        ))
        for rt in ('surfpool', 'native-agave')
    }
    emit(results / 'independent-firm.json', firms)
    repeat_dir = raw / 'native-repeat'
    repeat_dir.mkdir(exist_ok=True)
    repeated = runtime_report('native-agave', args.root / 'native-repeat/native-agave', repeat_dir)
    emit(results / 'native-repeat.json', repeated)
    sweep=(args.root/'sweep.jsonl').read_bytes()
    assert sha(sweep)=='fab461d21a96bd909274dd8daf6274881d7f9a320dddceba3a04c990c262e7ee'
    compress(raw/'release-l17.jsonl.gz',sweep)
    emit(results/'probe-elf.json',{p:dict(sha256=sha((args.root/p/'r02_quote_probe.so').read_bytes()),
        bytes=(args.root/p/'r02_quote_probe.so').stat().st_size) for p in ('gateway','canonical','contextual')})
