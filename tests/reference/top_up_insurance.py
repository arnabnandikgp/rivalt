"""External insurance funding. A deposit is not a draw into settlement."""
from copy import deepcopy
from struct import unpack_from

from ledger import Rejected, require
from market_reserves import TOKEN, little
from owner import tag

MAX = (1 << 64) - 1
CAP = 10**15


def top_up_insurance(bank):
    rows, calls = bank["accounts"], []
    keys = [bytes(r["address"]) for r in rows]
    owners = [bytes(r["program"]) for r in rows]
    data = [bytes(r["data"]) for r in rows]
    ix, pid = bytes(bank["ix"]), bytes(bank["program"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}

    def pda(i, *seeds):
        require(derived.get(seeds) == keys[i], "InvalidSeeds")

    try:
        require(len(ix) >= 16 and ix[:8] == tag("global", "top_up_insurance"),
                "InvalidInstructionData")
        amount, = unpack_from("<Q", ix, 8)
        require(len(rows) >= 9, "NotEnoughAccountKeys")
        require(rows[0]["signer"], "MissingRequiredSignature")
        for i in (3, 6, 7):
            require(keys.count(keys[i]) == 1, 2040)
            require(rows[i]["writable"], 2000)
        for i, name, width in ((1, "Domain", 82), (2, "Market", 83), (3, "MarketInsurance", 92)):
            require(int(rows[i]["lamports"]) > 0, "UninitializedAccount")
            require(owners[i] == pid, "IllegalOwner")
            require(len(data[i]) >= 8, "AccountDataTooSmall")
            require(len(data[i]) >= width and data[i][:8] == tag("account", name),
                    "InvalidAccountData")
        require(keys[8] == TOKEN and rows[8]["executable"], 2007)
        require(owners[4] == TOKEN, "IllegalOwner")
        require(len(data[4]) == 82, "InvalidAccountData")
        for i in (6, 7):
            require(owners[i] == TOKEN, "IllegalOwner")
            require(len(data[i]) >= 165, "AccountDataTooSmall")
            require(len(data[i]) == 165, "InvalidAccountData")
            require(data[i][108] != 0, "UninitializedAccount")

        domain, market, insurance = data[1:4]
        mid = market[42:46]
        pda(1, b"domain", domain[10:12], domain[9:10])
        pda(2, b"market", mid, market[9:10])
        pda(3, b"ins", mid, insurance[9:10])
        require(market[10:42] == keys[1] and insurance[10:42] == keys[2], 2001)
        require(all(r[8] == 7 for r in (domain, market, insurance)), 6004)
        require(domain[12:44] == keys[4], 6003)
        pda(5, b"ins_auth", mid, insurance[75:76])
        pda(6, b"ins_vault", mid, keys[4], insurance[74:75])
        require(insurance[42:74] == keys[6], 6013)
        for i, authority in ((6, 5), (7, 0)):
            require(data[i][:64] == keys[4] + keys[authority], "InvalidAccountData")
        require(len(rows) == 9, 6000)

        funded, sequence = unpack_from("<QQ", insurance, 76)
        before, = unpack_from("<Q", data[6], 64)
        source, = unpack_from("<Q", data[7], 64)
        require(amount > 0 and before >= funded, 6013)
        require(funded + amount <= CAP, 6009)
        require(before + amount <= MAX, 6010)
        calls.append(dict(program=list(TOKEN), accounts=[list(keys[i]) for i in (7, 4, 6, 0)],
                          data=[12, *little(amount), 6]))
        require(data[6][108] == data[7][108] == 1, 17)
        require(source >= amount, 1)
        require(data[4][44] == 6, 18)
        require(sequence < MAX, 6010)
    except Rejected as exc:
        code, = exc.args
        error = {"Custom": code} if isinstance(code, int) else code
        return dict(error=error, post=rows, calls=calls, events=[])

    post = deepcopy(rows)
    post[7]["data"][64:72] = little(source - amount)
    post[6]["data"][64:72] = little(before + amount)
    post[3]["data"][76:92] = little(funded + amount) + little(sequence + 1)
    event = (tag("event", "InsuranceFunded") + bytes([7]) + little(int(bank["slot"])) + mid
             + keys[0] + keys[6] + little(amount) + little(funded + amount) + little(sequence + 1))
    return dict(error=None, post=post, calls=calls, events=[list(event)])
