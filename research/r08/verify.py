"""Replay every host comparison and compare the saved signed-bank summaries."""
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
RESEARCH = ROOT/"research"
BASE = "64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a"


def replay(stage, program, filename):
    folder = RESEARCH/stage
    output = subprocess.check_output([sys.executable,"-B",str(folder/program)],cwd=ROOT)
    data = json.loads(output)
    assert data == json.loads((folder/"evidence"/filename).read_text()), (stage,program)
    print(stage,program,"matches",flush=True)
    return data


def numbers(x):
    if isinstance(x,dict):
        return {k:numbers(v) for k,v in x.items()}
    if isinstance(x,list):
        return [numbers(i) for i in x]
    return int(x) if isinstance(x,str) and x.lstrip("-").isdigit() else x


def compare_native(reference):
    path = RESEARCH/"r05/evidence"
    manifests = json.loads((path/"native.json").read_text())
    expected = {"control":[(0,6020),(0,6020)],
                "candidate":[(0,6020),(0,6027),(0,6034),(1,6034),(0,6034)],
                "rescue":[(0,6020),(0,6020),(0,6037),(0,6013)]}
    expected["repeat"] = expected["candidate"] + [(0,6033),(0,6035),(0,6034)]
    artifacts = {file:key for key,file in (s.split() for s in
                 (ROOT/"docs/verification/unified/artifacts.sha256").read_text().splitlines())}
    assert set(manifests) == set(reference) == set(expected)
    for arm,errors in expected.items():
        raw = (path/(arm+".json")).read_bytes()
        m = manifests[arm]
        assert sha256(raw).hexdigest() == m["summary_sha256"]
        for name in ("maker-a.so","maker-b.so","timed-oracle.so"):
            release = "rivalt_v03_test_oracle.so" if name=="timed-oracle.so" else name
            assert m["program_sha256"][name] == artifacts[release]
        data = numbers(json.loads(raw))
        assert data["arm"] == arm and data["rows"] == reference[arm]
        observed = []
        for row in data["rows"]:
            assert sum(row["lots"]) == 0 and sum(row["claims"]) == row["pool"]
            assert min(row["cash"])>=0
        for tx in data["tx"]:
            assert 0<tx["bytes"]<=4096 and 0<tx["cu"]<=1400000
            assert 0<tx["writable"]<=tx["keys"]<=64 and tx["lamports"]>0
            if tx["error"]:
                i,code = tx["error"]["InstructionError"]
                observed.append((i,code["Custom"]))
        assert observed == errors and len(errors) == m["refused"]
        assert len(data["tx"]) == m["measured"]
        print(arm,len(data["rows"]),"ledger checkpoints,",len(data["tx"]),"measured transactions")
    assert len({v["validator_sha256"] for v in manifests.values()})==1
    assert manifests["candidate"]["program_sha256"] == manifests["rescue"]["program_sha256"]
    assert manifests["candidate"]["program_sha256"] == manifests["repeat"]["program_sha256"]
    assert manifests["candidate"]["program_sha256"] != manifests["control"]["program_sha256"]


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run with Python assertions enabled")
    subprocess.run(["git","diff","--exit-code",BASE,"--","crates","programs","tests/reference",
                    "tests/rpc-contract","Cargo.lock","Cargo.toml"],cwd=ROOT,check=True)
    compare_native(replay("r05","ledger_check.py","ledger.json")["native"])
    replay("r06","study.py","results.json")
    replay("r07","study.py","results.json")
    replay("r08","execution.py","execution.json")
    replay("r08","keepers.py","keepers.json")
    print("Host replay and stored evidence match. Live reruns and Kani are separate.")
