"""Compact the optional unified-core transaction probe, then audit it independently."""

from base64 import b64decode
import json
from pathlib import Path
import sys
from eager import U, HERE
from observe import balances, word, group, hx, verify

BRIDGE = "b9d659abe3db08fe67c21ec74e2e69613df2c8ec180e4ff7a64ad9b975932bf0"


def collect(base, baseline):
    events = verify(base, BRIDGE)
    a = json.loads((base / "500-500-bridge.json").read_text())
    r = b64decode(a["stages"][0])
    end = b64decode(a["snapshots"][0])
    assert hx(r) == a["lite"][0]["hash"]
    rows = a["records"]
    # Compare final bytes with G1 of the unmodified journal. Only fees change settled cash.
    ref = json.loads((baseline / "500-500-native.json").read_text())
    pages = [bytearray(b64decode(b)) for b in ref["projected"][0]]
    offset = 256 + 224 * 32 + 80
    pages[0][offset : offset + 16] = (word(pages[0], offset, 16) - 4 * U).to_bytes(
        16, "little"
    )
    assert pages[0][256:] == b64decode(a["page0"])[256:]
    assert hx(b"".join(p[256:] for p in pages)) == a["final"]
    return dict(
        bank=BRIDGE,
        observations=a["observations"],
        initial=a["initial"],
        final=a["final"],
        committed=balances(r),
        end=balances(end),
        dust=word(end, 640 + 272, 16),
        lite=a["lite"][0],
        signatures=[
            t["sig"] for t in rows if t["label"] in ("touch buy", "buy", "sell")
        ],
        **group(rows, events),
    )


def check(d):
    assert d["bank"] == BRIDGE and len(set(d["signatures"])) == 4
    assert d["groups"]["seal 1"][1] == d["lite"]["cu"]
    assert d["refused"]["raw route"] == [14016, 1] and d["refused"][
        "touch rollback"
    ] == [14007, 1]
    v = d["committed"].copy()
    v[1] -= 4 * U
    v[5] += 4 * U
    v[2] -= d["dust"]
    v[6] += d["dust"]
    assert v == d["end"]
    assert len(d["observations"]) == 4
    for i, pair in enumerate(d["observations"]):
        for k, leg in enumerate(pair):
            q = (1 - 2 * k) if i % 2 == 0 else 0
            cash = (120976 if k else 27552 - 1000 * (i + 1)) * U // 1000
            tick = (69 * U - cash * q) // U if q else -(1 << 63)
            assert leg == dict(q=str(q), cash=str(cash), tick=str(tick))
    g = d["groups"]
    return dict(
        touch_and_buy=g["touch buy"][1],
        buy=g["buy"][1],
        incremental_cu=g["touch buy"][1] - g["buy"][1],
        sell=g["sell"][1] // 2,
    )


if __name__ == "__main__":
    if len(sys.argv) > 1:
        d = collect(*map(Path, sys.argv[1:]))
        check(d)
        print(json.dumps(d, indent=2))
    else:
        print(
            json.dumps(
                check(json.loads((HERE / "evidence/route.json").read_text())), indent=2
            )
        )
