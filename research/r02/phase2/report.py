"""Package public, v1 quote measurements. Run at the repository root after all three fixtures."""
import gzip
import hashlib
import json
import math
import statistics
import sys
from collections import defaultdict
from pathlib import Path
from tempfile import TemporaryDirectory

OUTPUT = Path(__file__).resolve().parent
MODES = ("ladder", "spline", "scalar", "batch")
WIDTHS = (1, 4, 8, 16, 32)


def stats(xs):
    values = sorted(x for x in xs if x is not None)
    if not values:
        return None
    return dict(n=len(values), min=values[0], median=statistics.median(values),
                p95=values[math.ceil(.95*len(values))-1],
                p99=values[math.ceil(.99*len(values))-1], max=values[-1])


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True)+"\n")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def extract(runtime, source, book="ramp", *, publish=True):
    path = source/runtime
    rows = [json.loads(line) for line in (path/"attempts.jsonl").read_text().splitlines()]
    setup = json.loads((path/"setup.json").read_text())
    signatures = [r["signature"] for r in rows+setup]
    assert len(set(signatures)) == len(signatures)
    assert all(r["version"] == 1 for r in rows+setup)
    assert all(r["executedLegs"] == 0 and not r["err"] for r in rows)
    public = ["attempts.jsonl", "setup.json", "cases.json"]
    finalized = None
    if runtime != "litesvm":
        replay = json.loads((path/"finalized.json").read_text())
        assert set(replay["receipts"]) == set(signatures)
        assert replay["count"] == len(signatures)
        finalized = replay["count"]
        public.append("finalized.json")
    archives = {}
    for name in public:
        data = (path/name).read_bytes()
        dest = OUTPUT/"raw"/(book+"-"+runtime+"-"+name+".gz")
        assert all(s not in data for s in (b"wireBase64", b"privateKey", b"secretKey"))
        if publish:
            dest.write_bytes(gzip.compress(data, mtime=0))
        archives[dest.name] = digest(data)

    groups = defaultdict(dict)
    for r in rows:
        modes = groups[(r["rep"], r["width"])]
        assert r["mode"] not in modes
        modes[r["mode"]] = r
    widths = (8,) if book == "steps" and runtime != "litesvm" else WIDTHS
    assert len(groups) == 31 * len(widths)
    for key, modes in groups.items():
        assert set(modes) == set(MODES)
        for m, item in modes.items():
            for field in ("group","seed","ask","anchor","inventory","bidUsed","askUsed","sizes","points","signedLimit","signedFee","signedLots"):
                assert item[field] == modes["ladder"][field], (key,m,field)
            assert item["producerCalls"] == {"ladder":0,"spline":0,"scalar":key[1],"batch":1}[m]
    quotes = []
    for n in widths:
        pair = [modes for (rep,width),modes in groups.items() if width==n and rep>=0]
        assert len(pair)==30
        for mode in MODES:
            sample=[p[mode] for p in pair]
            complete=[r for r in sample if r["completeMeters"]]
            row={key:stats(r[key] for r in sample) for key in ("cu","fee","loaded","latencyMs","wireBytes","responseBytes")}
            row.update(width=n,mode=mode,producerCalls=sample[0]["producerCalls"],
                       producerCU=stats(sum(r["producerCU"]) for r in complete),
                       outsideProducerCU=stats(r["cu"]-sum(r["producerCU"]) for r in complete),
                       readonly=len(sample[0]["readonly"]),writable=len(sample[0]["writable"]),
                       cuSavedVsBatch=stats(p["batch"]["cu"]-p[mode]["cu"] for p in pair))
            quotes.append(row)
    reprices = []
    for name in (("ladder","spline","live") if book == "ramp" else ()):
        for op in ("anchor","shape"):
            prefix="reprice/"+name+"/"+op+"/"
            sample=[r for r in setup if r["label"].startswith(prefix) and int(r["label"][len(prefix):])>=0]
            assert len(sample)==30 and all(not r["err"] and len(r["writable"])==2 for r in sample)
            reprices.append(dict(family=name,update=op,readonly=len(sample[0]["readonly"]),writable=2,
                **{k:stats(r[k] for r in sample) for k in ("cu","fee","loaded","latencyMs","wireBytes")}))
    diagnostics = {r["label"]:r["cu"] for r in setup if r["label"].startswith("decode ")}
    assert len(diagnostics)==(12 if book=="ramp" else 0)
    same_bank = [r for r in setup if r["label"].startswith("quote/four-way same bank")]
    assert len(same_bank)==10 and all(not r["err"] for r in same_bank)
    structural = {r["label"]:dict(cu=r["cu"],wireBytes=r["wireBytes"],fee=r["fee"])
                  for r in setup if r["label"].startswith("step structural reprice ")}
    assert len(structural)==(3 if book=="steps" else 0)
    return dict(supplementaryStructuralWrite=structural,commit=sorted({r["commit"] for r in rows}), quotes=quotes, repricing=reprices,
        quoteRows=len(rows), diagnosticAndSetupRows=len(setup), finalized=finalized,
        expectedRefusals=sum(r["err"] is not None for r in setup), decodeCU=diagnostics,
        sameBankFourWayComparisons=len(same_bank), uncompressedSHA256=archives)


def check_cap_edge(record):
    setup, cases = record["setup"], record["cases"]
    sigs = {r["signature"] for r in setup}
    assert len(sigs) == len(setup) == 13
    assert sum(r["err"] is not None for r in setup) == 2
    assert all(r["version"] == 1 for r in setup)
    assert {c["sig"] for c in cases} == {r["signature"] for r in setup if r["label"].startswith("quote/")}
    assert len(cases) == 6
    for ask in (True, False):
        sides = [r for r in cases if r["ask"] == ask]
        assert {r["label"] for r in sides} == {"cap edge binding", "scalar", "batch"}
        for r in sides:
            assert [p["lots"] for p in r["points"]] == [1, 2, 4]
            assert [p["gross"] for p in r["points"]] == (["1002", "2005", "4014"] if ask else ["0"] * 3)
            assert all(p["unavailable"] == (not ask) for p in r["points"])
    if record["runtime"] == "surfpool":
        assert record["finalized"]["count"] == len(sigs)
        assert set(record["finalized"]["receipts"]) == sigs


def cap_edge(source):
    runs = []
    for rt in ("litesvm", "surfpool"):
        path = source / rt
        record = {"runtime": rt, "setup": json.loads((path / "setup.json").read_text()),
                  "cases": json.loads((path / "cases.json").read_text())}
        if rt == "surfpool":
            record["finalized"] = json.loads((path / "finalized.json").read_text())
        check_cap_edge(record)
        runs.append(record)
    write_json(OUTPUT / "results" / "cap-edge.json", runs)


def verify_archives():
    """Recompute each summary from the public archives without a validator or local keys."""
    saved = json.loads((OUTPUT / "results" / "runtime.json").read_text())
    with TemporaryDirectory() as temporary:
        for book, runtimes in saved.items():
            source = Path(temporary) / book
            for runtime, expected in runtimes.items():
                directory = source / runtime
                directory.mkdir(parents=True)
                files = ["attempts.jsonl", "cases.json", "setup.json"]
                if runtime != "litesvm":
                    files.append("finalized.json")
                for name in files:
                    archive = OUTPUT / "raw" / f"{book}-{runtime}-{name}.gz"
                    data = gzip.decompress(archive.read_bytes())
                    assert digest(data) == expected["uncompressedSHA256"][archive.name]
                    (directory / name).write_bytes(data)
                assert extract(runtime, source, book, publish=False) == expected, (book, runtime)
                print(f"{book} {runtime}: verified")
    for record in json.loads((OUTPUT / "results" / "cap-edge.json").read_text()):
        check_cap_edge(record)
        print(f"cap edge {record['runtime']}: verified")


if __name__ == "__main__":
    if sys.argv[1:] == ["--verify-archives"]:
        verify_archives()
        sys.exit(0)
    source=Path(sys.argv[1] if len(sys.argv)>1 else ".local/r022")
    for sub in ("results","raw"):
        (OUTPUT/sub).mkdir(exist_ok=True)
    step_source=Path(sys.argv[2] if len(sys.argv)>2 else str(source)+"-step")
    result={book:{rt:extract(rt,path,book) for rt in ("litesvm","surfpool","native-agave")}
            for book,path in (("ramp",source),("steps",step_source))}
    write_json(OUTPUT/"results"/"runtime.json",result)
    cap_edge(Path(sys.argv[3] if len(sys.argv)>3 else str(source)+"-cap"))
    elfs={}
    for name in ("gateway","canonical","contextual"):
        data=(source/name/"r02_quote_probe.so").read_bytes()
        elfs[name]={"bytes":len(data),"sha256":digest(data)}
    step=(step_source/"canonical"/"r02_quote_probe.so").read_bytes()
    elfs["stepbook"]={"bytes":len(step),"sha256":digest(step)}
    write_json(OUTPUT/"results"/"elf.json",elfs)
