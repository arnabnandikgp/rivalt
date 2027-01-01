"""Schema 7. Only the local-unified refusal is a Phase 2 transition."""

from hashlib import sha256
from struct import pack, unpack_from

SELECTOR = sha256(b"global:resume_isolated").digest()[:8]


def unified(bank):
    """The selector is absent from the public IDL. No account data authorizes it.

    Predict the first error on this suite's typed static accounts. Truncations
    and missing privileges can stop dispatch before the profile refusal.
    """
    rows, ix = bank["accounts"], bytes(bank["ix"])
    if len(ix) < 40 or ix[:8] != SELECTOR:
        error = "InvalidInstructionData"
    elif len(rows) < 16:
        error = "NotEnoughAccountKeys"
    elif not rows[0]["signer"]:
        error = "MissingRequiredSignature"
    elif any(row["address"] == rows[5]["address"] for row in rows[:5]):
        error = {"Custom": 2040}
    elif not rows[5]["writable"]:
        error = {"Custom": 2000}
    else:
        error = {"Custom": 6000}
    return dict(error=error, post=rows, calls=[], events=[])


def private_control(bank):
    """Expected deltas for the optional historical Rust control only.

    The frozen controls use fresh risk, a settled epoch, a flat receiver
    with one lot of capacity and two insurance atoms. This finite check
    does not implement the private recovery admission policy in general.
    """
    rows, ix = bank["accounts"], bytes(bank["ix"])
    raw = [bytes(r["data"]) for r in rows]
    risk, cap = raw[5], raw[12]
    epoch, revision, lots, floor = unpack_from("<QQQQ", ix, 8)
    policy, current, sequence = unpack_from("<QQQ", risk, 214)
    market, = unpack_from("<I", raw[3], 42)
    shards, = unpack_from("<H", raw[6], 54)
    limit, = unpack_from("<Q", cap, 78)
    funded, = unpack_from("<Q", raw[9], 76)
    insured, = unpack_from("<Q", raw[10], 64)
    active, fees, settlement = unpack_from("<QQQ", raw[7], 44)
    vault, = unpack_from("<Q", raw[18], 64)
    cash, = unpack_from("<Q", raw[14], 45)
    if (not rows[0]["signer"] or not rows[5]["writable"] or risk[8] != 7
            or (risk[213], risk[242]) != (1, 1) or any(risk[238:242])
            or not (limit == 1 and funded == insured == 2)
            or not (active == vault == cash == 120 and fees == settlement == 0)
            or any(raw[8][48:80]) or any(raw[11][132:148])
            or shards not in (1, 2, 4, 8, 16, 32) or len(rows) != 19 + shards):
        raise ValueError("Private control outside its fixed financial state")
    for i, register in enumerate(raw[19:]):
        header = b"RIVLREG1" + pack("<IHHQQ", market, shards, i, 1, 1)
        if register != header + bytes(88):
            raise ValueError("Expected ordered empty private registers")

    def refusal(code):
        return dict(error={"Custom": code}, post=rows, events=[], calls=[])

    if (epoch, revision) != (current, policy):
        return refusal(6034)
    if floor > funded:
        return refusal(6013)
    if lots > limit:
        return refusal(6011)
    if not (lots == 1 and floor == 2):
        raise ValueError("Unexpected private control terms")
    next_risk = bytearray(risk)
    next_risk[213] = next_risk[242] = 0
    next_risk[214:222] = pack("<Q", policy + 1)
    next_risk[230:238] = pack("<Q", sequence + 1)
    post = list(rows)
    post[5] = dict(rows[5], data=list(next_risk))
    event = (sha256(b"event:IsolatedResumed").digest()[:8] + bytes([7])
             + bytes(rows[2]["address"])
             + pack("<IQQQ", market, epoch, policy + 1, sequence + 1)
             + bytes(rows[12]["address"]) + pack("<QQ", lots, floor))
    return dict(error=None, post=post, events=[list(event)], calls=[])
