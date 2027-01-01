"""Schema-7 flat default. Exact integer units, independent of the sBPF limb implementation."""
from copy import deepcopy
from struct import unpack_from

from adl_permit import current, position, SCALE
from ledger import Rejected, require
from market_reserves import TOKEN, little
from owner import tag, word

CAP, MAX = 10**15, 2**64 - 1
RECORDS = ((0, "Domain", 82), (1, "Market", 83), (2, "MarketState", 51),
           (3, "MarketRiskEntry", 243), (4, "Margin", 162), (5, "Isolated", 157),
           (6, "RiskLayout", 64), (7, "ExecutionRecord", 124), (8, "MarketInsurance", 92),
           (12, "CashLedger", 76), (15, "SettlementShard", 88), (16, "InsuranceJournal", 204),
           (17, "DefaultCase", 198))


def flat_default(bank):
    rows, calls, events = bank["accounts"], [], []
    keys = [bytes(r["address"]) for r in rows]
    data = [bytes(r["data"]) for r in rows]
    owners = [bytes(r["program"]) for r in rows]
    ix, pid = bytes(bank["ix"]), bytes(bank["program"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}

    def wide(raw, start):
        return int.from_bytes(raw[start:start+16], "little")

    def pda(i, *seeds):
        require(derived.get(seeds) == keys[i], "InvalidSeeds")

    def has(i, off, j):
        require(data[i][off:off+32] == keys[j], 2001)

    def move(src, dst, n):
        calls.append(dict(program=list(TOKEN), accounts=[list(keys[i]) for i in (src, 9, dst, src-1)],
                          data=[12, *little(n), 6]))
        require(data[src][108] == data[dst][108] == 1, 17)
        require(data[9][44] == 6, 18)

    try:
        require(ix[:8] == tag("global", "insure_flat_default"), "InvalidInstructionData")
        require(len(rows) >= 19, "NotEnoughAccountKeys")
        require(len(ix) >= 16, "InvalidInstructionData")
        for i in (4, 5, 7, 8, 11, 12, 14, 15, 16):
            require(keys.count(keys[i]) == 1, 2040)
            require(rows[i]["writable"], 2000)
        for i, name, width in RECORDS:
            require(int(rows[i]["lamports"]), "UninitializedAccount")
            require(owners[i] == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(len(data[i]) >= width and data[i][:8] == tag("account", name), "InvalidAccountData")
        require(len(data[4]) >= 162 + 96 * int.from_bytes(data[4][150:154], "little")
                and data[3][242] <= 1, "InvalidAccountData")
        require(keys[18] == TOKEN and rows[18]["executable"], 2007)
        require(owners[9] == TOKEN, "IllegalOwner")
        require(len(data[9]) == 82, "InvalidAccountData")
        for i in (11, 14):
            require(owners[i] == TOKEN, "IllegalOwner")
            require(len(data[i]) >= 165, "AccountDataTooSmall")
            require(len(data[i]) == 165, "InvalidAccountData")
            require(data[i][108] != 0, "UninitializedAccount")

        domain, market, state, risk, ma, ip, layout, rec, ins = data[:9]
        ledger, pool, journal, case = data[12], *data[15:18]
        did, mid, zero = domain[10:12], market[42:46], bytes(2)
        pda(0, b"domain", did, domain[9:10])
        pda(1, b"market", mid, market[9:10])
        has(1, 10, 0)
        require(domain[8] == market[8] == 7, 6004)
        pda(2, b"mstate", mid, state[9:10])
        has(2, 10, 1)
        require(state[8] == 7 and state[50] >= 2, 6007)
        pda(3, b"risk_snap", did, mid, risk[9:10])
        has(3, 11, 0)
        has(3, 43, 1)
        require(risk[8] == 7 and risk[75:79] == mid, 6004)
        pda(4, b"margin", ma[42:74], ma[74:78], ma[9:10])
        has(4, 10, 0)
        require(ma[8] == 7 and not ma[78] and not any(ma[80:83]), 6006)
        pda(5, b"iso", keys[4], mid, ip[42:44], ip[9:10])
        has(5, 10, 4)
        require(ip[8] == 7 and not ip[44] and ip[53:57] == mid, 6005)
        pda(6, b"risk_layout", mid, layout[9:10])
        has(6, 10, 0)
        require(layout[8] == 7 and layout[42:46] == mid, 6021)
        pda(7, b"exec", keys[5], rec[9:10])
        has(7, 42, 0)
        require(rec[8] == 7 and rec[10:42] == keys[5], 6023)
        pda(8, b"ins", mid, ins[9:10])
        has(8, 10, 1)
        require(ins[8] == 7, 6004)
        require(domain[12:44] == keys[9], 6003)
        pda(10, b"ins_auth", mid, ins[75:76])
        pda(11, b"ins_vault", mid, keys[9], ins[74:75])
        require(ins[42:74] == keys[11], 6013)
        pda(12, b"cash", did, zero, ledger[9:10])
        has(12, 10, 0)
        require(ledger[8] == 7 and ledger[42:44] == zero, 6004)
        pda(13, b"vault_auth", did, zero, domain[77:78])
        pda(14, b"vault", did, zero, keys[9], domain[76:77])
        require(domain[44:76] == keys[14], 6003)
        for i in (11, 14):
            require(data[i][:64] == keys[9]+keys[i-1], "InvalidAccountData")
        pda(15, b"settle", mid, zero, pool[9:10])
        has(15, 10, 0)
        require(pool[8] == 7 and pool[42:48] == mid+zero, 6004)
        pda(16, b"ins_journal", keys[0], mid, zero, journal[9:10])
        require(journal[10:106] == keys[0]+keys[1]+keys[8], 2001)
        require(journal[8] == 7 and journal[106:108] == zero, 6004)
        pda(17, b"default_case", keys[0], mid, ix[8:16], case[9:10])
        has(17, 10, 0)
        require(case[8] == 7 and case[42:54] == mid+ix[8:16] and risk[213] in (1, 2)
                and word(risk, 214) == word(case, 54)+risk[213]-1, 6034)
        require(len(ix) >= 32, "InvalidInstructionData")
        require(len(rows) == 19, 6000)

        # The historical case authenticates the market epoch. Recompute the
        # current obligation separately, including any offsetting funding.
        require(risk[222:230] == ix[8:16], 6034)
        require(ip[129:137]+rec[108:116] == ix[16:32], 6023)
        require(not word(ip, 57), 6012)
        require(word(ip, 149) < SCALE and word(ip, 45)*SCALE+word(ip, 149) <= CAP*SCALE, 6013)
        require(not (word(ip, 45) or word(ip, 149) or word(ip, 137)), 6012)
        _, _, _, trading, funding, _ = position(ip)
        require(rec[74:79] == bytes(1)+mid and int.from_bytes(rec[79:81], "little")
                < int.from_bytes(layout[54:56], "little"), 6023)
        require(not rec[81] or (rec[81] == 2 and not any(rec[92:108])), 6023)
        current(state, risk, int(bank["slot"]), int(bank["now"]))
        face = -trading - funding
        require(face > 0, 6033)

        available, prior = wide(pool, 48), wide(journal, 132)
        active, fees, settled = unpack_from("<QQQ", ledger, 44)
        source, custody, funded = word(data[11], 64), word(data[14], 64), word(ins, 76)
        allocated = active + fees + settled
        require(max(available, prior) < 2**127 and allocated <= min(custody, CAP), 6013)
        limit, epoch, gross = unpack_from("<QQQ", journal, 108)
        current_epoch = word(risk, 197)
        require(gross <= limit <= CAP and epoch <= current_epoch, 6037)
        charged = gross if current_epoch == epoch else 0
        draw = -(-face // SCALE)
        require(draw <= funded <= min(source, CAP) and charged + draw <= limit, 6037)
        require(prior < SCALE and available+prior <= min(custody, CAP)*SCALE, 6037)
        held = draw * SCALE
        require(custody+draw <= MAX and available+prior+held <= min(custody+draw, CAP)*SCALE, 6037)
        refund, pending = divmod(prior+held-face, SCALE)
        net = draw - refund
        move(11, 14, draw)
        if refund:
            move(14, 11, refund)
        totals = [wide(journal, off)+delta for off, delta in ((148, draw), (164, refund), (180, face))]
        require(max(word(ins, 84), word(journal, 196)) < MAX and max(totals) < 2**128, 6010)
        require(allocated+net <= CAP, 6013)
        seq = ((4, 101), (7, 108), (8, 84), (12, 68), (15, 80), (16, 196))
        require(all(word(data[i], off) < MAX for i, off in seq), 6010)
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=events)

    assert 0 <= refund <= 1 <= draw and 0 <= pending < SCALE
    assert available + prior + net*SCALE == available + face + pending
    assert available + face + pending <= min(custody+net, CAP)*SCALE
    assert custody + net >= allocated + net and source - net >= funded - net >= 0
    assert funded - net + active + fees + settled + net == funded + allocated
    # Per-market claim, settlement and external source changes.
    assert face - net*SCALE + (held - refund*SCALE - face) == 0
    post = deepcopy(rows)
    for i, off in seq:
        post[i]["data"][off:off+8] = little(word(data[i], off) + 1)
    post[5]["data"][97:129] = bytes(32)
    post[8]["data"][76:84] = little(funded-net)
    post[11]["data"][64:72] = little(source-net)
    post[12]["data"][60:68] = little(settled+net)
    post[14]["data"][64:72] = little(custody+net)
    post[15]["data"][48:64] = little(available+face, 16)
    post[16]["data"][116:196] = (little(current_epoch) + little(charged+draw)
        + little(pending, 16) + b"".join(little(total, 16) for total in totals))
    event = (tag("event", "FlatDefaultInsured") + bytes([7]) + keys[0] + mid + ix[8:24] + keys[5]
             + little(word(rec, 108)+1) + little(current_epoch) + keys[11] + keys[14] + little(draw)
             + little(refund) + little(face, 16) + little(pending, 16) + little(available+face, 16)
             + little(source-net) + little(custody+net) + little(funded-net) + little(charged+draw)
             + little(word(journal, 196)+1))
    return dict(error=None, post=post, calls=calls, events=[list(event)])
