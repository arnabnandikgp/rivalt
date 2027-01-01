"""Independent schema-7 market reserve initialization and System/Token call sequence."""
from copy import deepcopy

from ledger import Rejected, require
from owner import tag


TOKEN = bytes.fromhex("06ddf6e1d765a193d9cbe146ceeb79ac1cb485ed5f5b37913a8cf5857eff00a9")
WIDTH = (165, 92, 69, 88)


def little(n, size=8):
    return n.to_bytes(size, "little")


def initialize_market_reserves(bank):
    """The payer covers rent. No collateral is funded by the initialization."""
    rows, calls = bank["accounts"], []
    keys = [bytes(r["address"]) for r in rows]
    funds = [int(r["lamports"]) for r in rows]
    ix = bytes(bank["ix"])
    pid = bytes(bank["program"])
    derived = {tuple(map(bytes, a["seeds"])): bytes(a["address"]) for a in bank["pdas"]}

    def find(i, *seeds):
        bump = next((s[-1] for s in derived if s[:-1] == seeds), None)
        require(bump is not None and derived[seeds + (bump,)] == keys[i], "InvalidSeeds")
        return bump

    def cpi(program, payload, *indices):
        calls.append(dict(program=list(program), data=list(payload),
                          accounts=[list(keys[i]) for i in indices]))

    def create(i, *seeds):
        bump = find(i, *seeds)
        require(rows[i]["writable"], "PrivilegeEscalation")
        owner = TOKEN if i == 6 else pid
        size = little(WIDTH[i-6])
        due = max(0, bank["base"] + WIDTH[i-6] * bank["rate"] - funds[i])
        if funds[i]:
            if due:
                cpi(bytes(32), little(2, 4) + little(due), 0, i)
                require(funds[0] >= due, 1)
            cpi(bytes(32), little(8, 4) + size, i)
            require(bytes(rows[i]["program"]) == bytes(32) and not rows[i]["data"], 0)
            cpi(bytes(32), little(1, 4) + owner, i)
        else:
            cpi(bytes(32), bytes(4) + little(due) + size + owner, 0, i)
            require(funds[0] >= due, 1)
        funds[0] -= due
        funds[i] += due
        return bump

    def parent(i, *seeds, field=None, expected=None):
        data = bytes(rows[i]["data"])
        require(derived.get((*seeds, data[9:10])) == keys[i], "InvalidSeeds")
        if field is not None:
            require(data[field:field+32] == expected, 2001)
        require(data[8] == 7, 6004)

    try:
        require(ix[:8] == tag("global", "initialize_market_reserves"), "InvalidInstructionData")
        require(len(rows) >= 12, "NotEnoughAccountKeys")
        require(rows[0]["signer"] and rows[0]["writable"], "MissingRequiredSignature")
        require(keys[0] not in keys[1:12], 2040)
        for i, name, size in ((1, "Protocol", 42), (2, "Domain", 82), (3, "Market", 83)):
            require(funds[i], "UninitializedAccount")
            require(bytes(rows[i]["program"]) == pid, "IllegalOwner")
            data = bytes(rows[i]["data"])
            require(len(data) >= 8, "AccountDataTooSmall")
            require(len(data) >= size and data[:8] == tag("account", name), "InvalidAccountData")
        for j in range(6, 10):
            require(keys[:12].count(keys[j]) == 1, 2040)
        require(keys[10] == TOKEN and rows[10]["executable"], 2007)
        require(keys[11] != keys[10], "IncorrectProgramId")
        require(keys[11] == bytes(32) and rows[11]["executable"], 2007)
        require(bytes(rows[4]["program"]) == TOKEN, "IllegalOwner")
        require(len(rows[4]["data"]) == 82, "InvalidAccountData")

        dom, market = bytes(rows[2]["data"]), bytes(rows[3]["data"])
        mid = market[42:46]
        vault = create(6, b"ins_vault", mid, keys[4])
        cpi(TOKEN, bytes([18]) + keys[5], 6, 4)
        ins = create(7, b"ins", mid)
        fee = create(8, b"fee", mid, bytes(2))
        shard = create(9, b"settle", mid, bytes(2))
        parent(1, b"cfg", field=10, expected=keys[0])
        parent(2, b"domain", dom[10:12])
        parent(3, b"market", mid, field=10, expected=keys[2])
        require(dom[12:44] == keys[4], 6003)
        authority = find(5, b"ins_auth", mid)
        require(all(k not in [keys[0], *keys[6:10]] for k in keys[12:]), 2040)
        require(len(rows) == 12, 6000)
        require(funds[0] in (0, int(rows[0]["lamports"])) or funds[0] >= bank["base"],
                "InsufficientFundsForRent")
    except Rejected as exc:
        error, = exc.args
        return ({"Custom": error} if isinstance(error, int) else error), rows, calls

    contents = (
        keys[4] + keys[5] + bytes(44) + bytes([1]) + bytes(56),
        tag("account", "MarketInsurance") + bytes([7]) + ins + keys[3] + keys[6]
        + vault + authority + bytes(8) + little(1),
        tag("account", "FeeLane") + bytes([7]) + fee + keys[3] + bytes(19) + little(1),
        tag("account", "SettlementShard") + bytes([7]) + shard + keys[2] + mid + bytes(42),
    )
    post = deepcopy(rows)
    post[0]["lamports"] = str(funds[0])
    for i, data in enumerate(contents, 6):
        assert len(data) == WIDTH[i-6]
        post[i].update(data=list(data), lamports=str(funds[i]), program=list(TOKEN if i == 6 else pid))
    assert sum(map(lambda row: int(row["lamports"]), rows)) == sum(funds)
    return None, post, calls
