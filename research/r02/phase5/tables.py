"""Render the checkpoint tables from verified, public observations."""

import json
from pathlib import Path
from evidence import unpack, stats

HERE = Path(__file__).resolve().parent
s = json.loads((HERE / "results/summary.json").read_text())
out = []


def write(line=""):
    out.append(line)


def table(headers, rows):
    write()
    write("| " + " | ".join(headers) + " |")
    write("|" + "|".join("---" for _ in headers) + "|")
    for row in rows:
        write("| " + " | ".join(map(str, row)) + " |")
    write()


def num(x):
    if isinstance(x, int) or float(x).is_integer():
        return f"{x:,.0f}"
    return f"{x:,.1f}"


write("# R02.5 measurements")
write()
write(
    "Each native row describes finalized v1 financial transactions. Loads are bank simulation bytes. Fees in this section are network lamports and are separate from the taker’s quote-atom fee. Median uses the middle pair for even samples. Tail values use the nearest rank. The tail of a six-transaction sample is its observed maximum."
)
write()
write(
    "![SDK discovery completion under drift and complete-fill compute distributions](results/qualification.png)"
)
write()
write("## Matched native fills")
rows = []
for bank, group, title in [
    ("control-final", "jit-three-candidates", "Release strict, 3 nominees / 1 winner"),
    ("research-final", "jit-three-candidates", "Binding menu, 3 nominees / 1 winner"),
    ("control-final", "matched two legs", "Release explicit, 3 nominees / 2 winners"),
    ("research-final", "matched two legs", "Binding menu, 3 nominees / 2 winners"),
    ("control-final", "matched strict", "Release strict, 1 nominee"),
    ("research-final", "matched strict", "Research cached strict, 1 nominee"),
    ("research-final", "route R025 batched", "Sparse + batch, 2 quoted sizes"),
    ("research-final", "route R025 scalar", "Sparse + scalar, 2 quoted sizes"),
]:
    r = s[bank]["groups"][group]
    cu = r["cu"]
    rows.append(
        [
            title,
            cu["n"],
            *[num(cu[i]) for i in ("median", "p95", "p99", "max")],
            num(r["bytes"]["median"]),
            num(r["total"]["median"]),
            num(r["writable"]["median"]),
            num(r["loaded"]["median"]),
            num(r["fee"]["median"]),
        ]
    )
table(
    [
        "Instruction and workload",
        "n",
        "Median CU",
        "p95",
        "p99",
        "Max",
        "Bytes",
        "Keys",
        "Writable",
        "Loaded bytes",
        "Lamports",
    ],
    rows,
)
write(
    "Six two-leg round trips used the same quantities and prices on independently bootstrapped banks. Two further round trips used strict Best. All 16 poststates and prestates matched across banks, including position coefficients, isolation cash, depth and custody allocations. The mixed-interface cases are separate consecutive round trips within the research bank. Both sampled sizes from the live maker. Their starts differ in accumulated depth. The original 400k reference applies to median full fills. It provides no worst-case CU guarantee."
)
write()
write(
    "The initial unmetered 3/2 menu took "
    + num(s["stateful"]["groups"]["jit-three-candidates"]["cu"]["median"])
    + " median CU across eight isolated one-winner fills. The initial release control took "
    + num(s["release"]["groups"]["jit-three-candidates"]["cu"]["median"])
    + " on eight. These separate banks precede the stage meters, source-provenance events and sloping-book fixture."
)
write()
write("## Where compute went")
write()
write(
    "Adjacent remaining-CU markers measure complete on-chain intervals with logging overhead. The ranking interval includes cached financial evaluations. The planning interval materializes the winner with the authoritative planner. Risk planning includes prospective page resolution and validation. Entry deserialization, guard code outside the markers, final event serialization and runtime instruction overhead are included only in the complete-fill totals."
)
stage = [
    ("start to loaded", "Authentication, portfolio, nominee and old membership reads"),
    ("loaded to prepared", "Prepare cached participant snapshots"),
    ("prepared to quoted", "Prune and quote requested points"),
    ("quoted to ranked", "Admission and ranking"),
    ("ranked to planned", "Authoritative winner plan"),
    ("planned to risk-planned", "Plan and validate destination pages"),
    ("risk-planned to membership-written", "Update memberships"),
    ("membership-written to committed", "Positions, consumed depth and fee accrual"),
]
table(
    ["Median interval CU", "Two-leg binding", "Sparse + batch", "Sparse + scalar"],
    [
        [
            label,
            *[
                num(s["research-final"]["groups"][group]["stages"][a]["median"])
                for group in (
                    "matched two legs",
                    "route R025 batched",
                    "route R025 scalar",
                )
            ],
        ]
        for a, label in stage
    ],
)
write("## Writable accounts and landing")
obj = unpack("research-final")
rows = []
for b in obj["bursts"]:
    obs = next(
        r
        for r in obj["audit"]
        if "native/" in r["source"] and r["label"].startswith(b["kind"])
    )
    labels = [obs["writableRoles"][k] for k in b["shared"]]
    rows.append(
        [
            b["kind"],
            b["successful"],
            f"{b['intersectingWritablePairs']}/{b['possiblePairs']}",
            len(labels),
            ",".join(b["workers"]),
            b["reassignments"],
            f"{b['elapsedMs']:.1f}",
            f"{b['confirmedPerSecond']:.1f}",
        ]
    )
table(
    [
        "Eight independently funded traders",
        "Landed",
        "Intersecting pairs",
        "Common writers",
        "Workers",
        "Reassignments",
        "Burst ms",
        "Confirmed actions/s",
    ],
    rows,
)
write(
    "The distributed explicit wave shared the market fee lane and domain cash ledger. The single-maker explicit wave additionally shared that maker’s position, lane, execution record and short page. The three-nominee wave locked all three sets of maker accounts and three short pages, giving 14 common writers. Each one-winner fill also locked six unused maker position/lane/record accounts. Different trader pages therefore could not eliminate the shared accounting locks. A maker’s active position and consumed depth genuinely change on a fill. Declaring unused nominees and their destination pages writable is a cost of the current static account preparation. The fee lane and custody ledger enforce actual release bookkeeping on every fill."
)
race = next(r for r in obj["audit"] if r["label"] == "concurrent price and fill")
pub = next(r for r in obj["audit"] if r["label"] == "maker reprice 91")
write()
write(
    f"The concurrent price update and fill landed at slots {pub['slot']} and {race['slot']}. The writer cost {num(pub['cu'])} CU and {pub['bytes']} bytes. Their account sets had {len(set(pub['writable']) & set(race['readonly']))} writer-to-reader intersection(s) and {len(set(pub['writable']) & set(race['writable']))} writer-to-writer intersection(s). The shared payer in this directed fixture is distinct from a market accounting dependency. Each wallet was its own payer in the eight-trader waves. These short bursts qualify scheduler behavior and give no sustained throughput estimate."
)
if (HERE / "results/overlap.json.gz").exists():
    overlap = unpack("overlap")
    q = stats(r["cu"] for r in overlap["rows"])
    workers = sorted({r[4] for r in overlap["trace"] if r[1] == "assigned"})
    write()
    write(
        f"The extra partially overlapping menu wave used four wallets signing makers 100/200 and four signing 200/300. All eight completed. The two groups selected different winning lanes. All {overlap['pairsChecked']} pairs shared writes, and all {overlap['different']} cross-group pairs locked maker 200’s lane, position and record even though that maker was unused by the first group. Median CU was {num(q['median'])}, p95/p99/max {num(q['max'])}. All eight landed in {overlap['rows'][0]['bytes']:,}-byte v1 transactions with {overlap['rows'][0]['keys']} inline accounts, {len(overlap['rows'][0]['writable'])} writable. The scheduler recorded worker IDs {', '.join(workers)}. The signed sets, worker trace and per-wallet bytes are in the [partial-overlap archive](results/overlap.json.gz)."
    )
write()
write("## Discovery within three nominees and two legs")
write()
write(
    "Each condition uses 240 offers with 165 independently feasible at landing. ‘Signed feasible’ allows every two-leg split among the nominated makers. ‘Landed’ restricts them to the actual signed vectors. Shortlist and allocation omissions below count feasible orders lost at each boundary. Price regret is the absolute difference in all-in cost divided by the reference all-in cost, in basis points. Rejections are excluded from the price distribution and included in the completion denominators."
)
rows = []
for drift in [False, True]:
    for r in s["discovery"]:
        if r["n"] == "all" and r["drift"] == drift:
            rows.append(
                [
                    "Drift" if drift else "Stable",
                    r["mode"],
                    r["signed"],
                    r["landed"],
                    r["candidate_refusals"],
                    r["allocation_refusals"],
                    f"{100 * r['landed'] / r['full']:.1f}%",
                    f"{100 * r['landed'] / r['signed']:.1f}%",
                    num(r["full_regret_bps"]["p95"]),
                    num(r["signed_regret_bps"]["p95"]),
                ]
            )
table(
    [
        "Landing inputs",
        "SDK",
        "Signed feasible",
        "Landed",
        "Shortlist omissions",
        "Menu omissions",
        "Full completion",
        "Signed completion",
        "Full p95 bps",
        "Signed p95 bps",
    ],
    rows,
)
table(
    [
        "Registered makers",
        "Full feasible / 48",
        "Landed",
        "Median quote observations",
        "Median financial points",
        "Median SDK ms",
        "p95 SDK ms",
    ],
    [
        [
            r["n"],
            r["full"],
            r["landed"],
            num(r["quotes"]["median"]),
            num(r["checks"]["median"]),
            f"{r['ms']['median']:.3f}",
            f"{r['ms']['p95']:.3f}",
        ]
        for r in s["discovery"]
        if r["mode"] == "alternatives" and r["drift"] and isinstance(r["n"], int)
    ],
)
write(
    "The depth control starts with one maximum-depth observation per maker. Bounded sample counts include that observation. The financially aware policy reads the isolated financial snapshot of each registered maker and one trader snapshot of 1, 4, 8 or 16 portfolio rows. The worker receives inventory, cost and claim coefficients represented by the fixture, cash, fractional units, reservations, base cap, restricted status and the market inputs. Quote acquisition is local. Production socket latency, RPC consistency, cache invalidation and real maker availability require separate measurements. Alternative-route generation helped on these books. Its measured economic gain is specific to these strategies and drift assumptions."
)
write()
write(
    "The [summary](results/summary.json) retains every group, including refusal labels, quantiles, fees, stage intervals and worker assignments. The [per-offer archive](results/discovery.jsonl.gz) records seed, market family, quantities, policy, sampled work, nominations, vectors, optimum and landed all-in amounts."
)
(HERE / "measurements.md").write_text("\n".join(out) + "\n")
