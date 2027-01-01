"""Generate independent, unsigned schema-7 placement and order guard controls."""
from base64 import b64encode
from collections import Counter
from hashlib import sha256
from itertools import product
from pathlib import Path
import struct

MAX = 2**64 - 1
SIGNED = 2**63 - 1
GENESIS = bytes(range(32))
OWNER = b"X" * 32
DELEGATE = b"Y" * 32
SIGNATURE = 7


def controls(packed, *, n=2, explicit=True, qty=2, slot=4000, now=600, seen=0, published=0,
             expires=4001, expiry=601, due=601, signer=OWNER, kind=0, flags=0, until=601,
             genesis=GENESIS, version=7, expected=7, generation=1, signed_gen=1,
             seq=8, signed_seq=8, nonce=0, signed_nonce=0, parent=12, signed_parent=12,
             schema=7, market=123, trigger=0, price=0, revision=47, ident=93):
    signing = bytes(42) + GENESIS + struct.pack("<H", expected)
    listed = bytes(42) + struct.pack("<I", 123)
    margin = bytearray(150)
    margin[42:74] = OWNER
    margin[79] = kind
    struct.pack_into("<Q32sqB", margin, 101, parent, DELEGATE, until, flags)
    record = bytes(108) + struct.pack("<QQ", seq, nonce)
    risk = bytearray(244)
    struct.pack_into("<Qq", risk, 119, seen, published)
    struct.pack_into("<q", risk, 205, due)
    bank = signing + listed + signer + margin + record + risk
    assert len(bank) == 672
    name = "place_packed_order" if packed else "place_resting_order"
    tag = sha256(f"global:{name}".encode()).digest()[:8]
    terms = struct.pack("<???QBQ", explicit, True, False, 100000000, trigger, price)
    route = struct.pack("<32sBHI?8QqI", genesis, schema, version, market, True, qty, 201, 1,
                        signed_parent, signed_seq, signed_gen, signed_nonce, expires, expiry, n)
    makers = b"".join(struct.pack("<IQQQQQ", i+10, 1, 2, 3, 4, int(explicit and i < 2))
                      for i in range(n))
    message = tag + terms + route + makers + struct.pack("<Q", revision)
    if packed:
        message += struct.pack("<Q", ident)
    core = (expected == version == SIGNATURE and genesis == GENESIS and seq == signed_seq
            and generation == signed_gen > 0 and signed_nonce == nonce and slot < expires
            and now < min(expiry, due) and seen <= slot <= seen + 4000
            and 0 <= published <= now <= published + 600)
    permission = signer == OWNER or (signer == DELEGATE and flags & (8 if kind == 1 else 1)
                                     and now < until)
    valid = core and permission and schema == 7 and market == 123 and signed_parent == parent
    ordered = (1 <= n <= 3 and (not explicit or min(n, 2) == qty)
               and ((trigger == 0 and not price) or (trigger in (1, 2) and 0 < price <= 10**15)))
    result = f"ok {revision} {ident if packed else 0}" if valid else "route 6025"
    return [packed, slot, now & MAX, generation], bank, message, result if ordered else "terms 6025", core


def variations():
    yield {}
    for n, explicit in product(range(5), (True, False)):
        yield dict(n=n, qty=min(n, 2), explicit=explicit)
    for trigger, price in product((0, 1, 2, 3, 255), (0, 1, 10**15, 10**15+1, MAX)):
        yield dict(trigger=trigger, price=price)
    for role, kind, flags, until in product((OWNER, DELEGATE, b"Z"*32), (0, 1),
                                           (0, 1, 2, 8, 9, 255), (-1, 600, 601)):
        yield dict(signer=role, kind=kind, flags=flags, until=until)
    for name in ("expires", "seen", "slot", "generation", "signed_gen", "nonce", "signed_nonce",
                 "seq", "signed_seq", "parent", "signed_parent", "revision", "ident"):
        for value in (0, 1, 3999, 4000, 4001, MAX):
            yield {name: value}
    for name in ("now", "published", "expiry", "due"):
        for value in (-2**63, -1, 0, 1, 599, 600, 601, SIGNED):
            yield {name: value}
    for name in ("version", "expected", "schema", "market"):
        for value in (0, 6, 8, 255):
            yield {name: value}
    for i in range(32):
        yield dict(genesis=GENESIS[:i] + bytes([GENESIS[i] ^ 1]) + GENESIS[i+1:])
    for slot_age, time_age in product((-1, 0, 4000, 4001), (-1, 0, 600, 601)):
        yield dict(slot=MAX-1, seen=MAX-1-slot_age, expires=MAX, now=SIGNED-1,
                   published=SIGNED-1-time_age, expiry=SIGNED, due=SIGNED)
    for i in (0, 1, MAX):
        yield dict(seq=i, signed_seq=i, generation=i, signed_gen=i, nonce=i, signed_nonce=i)


def compare_routes(exe, output):
    cases, raw = {}, {}
    for packed in (0, 1):
        for args in variations():
            head, bank, msg, result, core = controls(packed, **args)
            row = " ".join(map(str, [*head, *bank, *msg]))
            cases[row] = result
            raw[row] = str(int(core))
        head, bank, msg, ok, _ = controls(packed)

        def changed(message, answer):
            key = " ".join(map(str, [*head, *bank, *message]))
            if key in cases and cases[key] != answer:
                raise AssertionError("inconsistent fixture")
            cases[key] = answer

        for cut in range(len(msg)):
            changed(msg[:cut], "format")
        for offset in (0, 7, 8, 9, 10, 67):
            for byte in (2, 255):
                changed(msg[:offset] + bytes([byte]) + msg[offset+1:], "format")
        changed(msg[:140] + bytes([255])*4 + msg[144:], "format")
        changed(msg + b"trailing", ok)
        changed(msg[:180] + bytes([255])*8 + msg[188:], "terms 6010")
    lean = output(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                   Path(__file__).with_name("RouteChecks.lean")], "\n".join(cases) + "\n")
    rust = output([exe, "route"], "\n".join(raw) + "\n")
    for label, inputs, answers in (("Lean", cases, lean), ("core", raw, rust)):
        for (row, expected), got in zip(inputs.items(), answers, strict=True):
            if got != expected:
                raise ValueError(f"{label} {row[:28]} ... {row[-70:]}, expected {expected}, got {got}")
        print(label, len(inputs), "unsigned placement controls",
              dict(Counter(x.split()[0] for x in answers)))


def compare_records(output):
    # Only the projection consumed by the writer is assumed. Sibling bytes
    # are deliberately distinct, without presupposing a valid bank.
    cases, expected = [], []
    margin, financial, signer = (bytes([x])*32 for x in (33, 67, 123))
    tag = sha256(b"account:RestingOrder").digest()[:8]
    event_tag = sha256(b"event:RestingOrderChanged").digest()[:8]
    for packed, n, old_live in product((0, 1), range(1, 4), (False, True)):
        for index in range(16 if packed else 1):
            size = 6349 if packed else 390
            old = bytearray((37*i+index+8) % 256 for i in range(size))
            pos = 109+index*390 if packed else 0
            flag = 1 << index
            mask = 65535 if old_live else 65535-flag
            if packed:
                struct.pack_into("<H", old, 107, mask)
            qty, fee, risk, gen, ident = min(n, 2), 1, 13, 5, 64+index
            bump, rev, total = 224, (MAX if old_live else 1), 26
            _, _, msg, result, _ = controls(packed, n=n, qty=qty, generation=gen, signed_gen=gen,
                                            revision=rev-1, ident=ident, trigger=2, price=123)
            assert result.startswith("ok")
            body = margin + financial + signer + b"L"*16
            end = b"R"*16 + msg
            cases.append(" ".join(map(str, [packed, index, ident, gen, rev, risk, total, bump,
                                             *(body + old + end)])))
            terms = struct.pack("<????QBQ3Q", True, True, True, False, 100000000, 2, 123,
                                201, 4001, 601)
            candidates = b"".join(struct.pack("<I5Q", k+10, 1, 2, 3, 4, int(k < 2)) for k in range(n))
            row = (tag + struct.pack("<BB32sQ32s32s32sHI", 7, bump, margin, ident, financial, signer,
                                     GENESIS, SIGNATURE, 123) + terms + struct.pack("<I", n)
                   + candidates + struct.pack("<7QB", gen, rev, qty, risk, qty, risk, fee, 1))
            assert len(row) == 258 + 44*n
            if packed:
                struct.pack_into("<H", old, 107, mask | flag)
                row = row.ljust(390, bytes(1))
            old[pos:pos+len(row)] = row
            event = (event_tag + struct.pack("<B32s32sQI32s", 7, margin, financial, ident, 123, signer)
                     + terms + struct.pack("<QQB4Q", gen, rev, 1, qty, risk, fee, total))
            assert len(event) == 211
            expected.extend([b64encode(body + old + end).decode(), "Program data: " + b64encode(event).decode()])
    lean = output(["lean", "-DautoImplicit=false", "-DwarningAsError=true", "--run",
                   Path(__file__).with_name("PlacedRecords.lean")], "\n".join(cases) + "\n")
    for i, (want, got) in enumerate(zip(expected, lean, strict=True)):
        if want != got:
            raise ValueError(f"placement record {i//2} {'event' if i%2 else 'bytes'} mismatch")
    print(len(cases), "unsigned placement row and event images")
