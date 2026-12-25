"""Compare local finalized receipts to public summaries. Print only nonidentifying metrics."""
from base64 import b64decode
from hashlib import sha256
import json
from pathlib import Path
import sys



def digest(p):
    return sha256(p.read_bytes()).hexdigest()


def summarize(run, arm):
    files = run/"fills"
    summary = json.loads((files/"r05.json").read_text())
    assert summary["arm"] == arm
    selected = {x["label"] for x in summary["tx"]}
    actual = []
    times = {}
    for i in sorted(int(p.stem.split("-")[1]) for p in files.glob("wire-*.json")):
        wire = json.loads((files/f"wire-{i}.json").read_text())
        name = wire["label"].split("individual ")[-1]
        if name not in selected:
            continue
        receipt = json.loads((files/f"transaction-{i}.json").read_text())
        ws = json.loads((files/f"ws-{i}.json").read_text())
        meta, tx = receipt["meta"], receipt["transaction"]
        assert meta["err"] == ws["signature"]["params"]["result"]["value"]["err"]
        assert tx["signatures"][0] == wire["signature"]
        assert receipt["version"] == wire["version"] == 1
        assert len(b64decode(wire["wireBase64"],validate=True)) == wire["wireBytes"]
        assert not any(meta["loadedAddresses"].values())
        msg = tx["message"]
        keys = len(msg["accountKeys"])
        h = msg["header"]
        writable = keys-h["numReadonlySignedAccounts"]-h["numReadonlyUnsignedAccounts"]
        actual.append(dict(label=name,bytes=wire["wireBytes"],cu=meta["computeUnitsConsumed"],
                           error=meta["err"],keys=keys,writable=writable,lamports=str(meta["fee"])))
        times[name] = receipt["blockTime"]
    assert actual == summary["tx"]
    start = times.get("R05 detect",times.get("R05 detect maker"))
    deployed = {p.name:digest(p) for p in run.glob("*.so")}
    validator,clearing = [row.split()[0] for row in (run/"artifacts.sha256").read_text().splitlines()]
    assert clearing == deployed["clearing.so"]
    return dict(validator_sha256=validator,version=(run/"validator-version.txt").read_text().strip(),
                program_sha256=deployed,summary_sha256=digest(files/"r05.json"),
                measured=len(actual),refused=sum(bool(x["error"]) for x in actual),
                block_seconds_from_detection={k:v-start for k,v in times.items() if v>=start})


if __name__ == "__main__":
    arms = ("control","candidate","rescue","repeat")
    report = {arm:summarize(Path(run),arm) for arm,run in zip(arms,sys.argv[1:],strict=True)}
    print(json.dumps(report,indent=2,sort_keys=True))
