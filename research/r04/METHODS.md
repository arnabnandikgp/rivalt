# R04 methods and reproduction

[Decision](README.md) · [Frozen comparison](PLAN.md) · [Design and economics](DESIGN.md)

## Admission and cost

Use magnitudes for two same-direction waves at one mark. Let `q` be current receiver lots, `L` its exclusive unreserved limit, `d` the next whole position, `x` the size sold out of a long or bought back against a short. Admission requires `0 ≤ x ≤ q` and `q − x + d ≤ L`. If `d ≤ L`, the minimum physical reduction is `max(0, q + d − L)`. For general signed flows, evaluate the actual post-fill position. For example, +9 followed by −5 ends at +4 without buying an exit.

For a long selling at bid `p − s` or short buying at ask `p + s`, with mark `p` and adverse spread `s`, the marked cost is `s·x + ceil(2·price·x/10000)`. Trading loss changes the lane's claim. The fee consumes funded cash. For the single-leg, unreserved, fixed-index book the second test in atom units is

```text
eligible = funded cash including backed fraction − fee + min(0, pre-trade claim − s·x)
needed   = ceil(0.10 · p · (q − x + d)) + stress atoms
eligible ≥ needed
```

The actual exit must also pass on its own. Require positive normal maintenance surplus before and after the voluntary order. Validate the maker against its own balance, base limit, 10% initial margin and 2% maker stress. A subsequent takeover at the mark preserves the receiver's claim at that instant. In general, accrue funding, apply reservations and call the exact planner and [receiver admission](../../crates/financial-core/src/takeover.rs) on each state. An unpaid gain cannot fund the next assignment.

For `q=9, d=5, L=10, p=920`, four lots suffice physically. With 922 cash, a sale at 919 incurs four loss and one fee. That leaves 917 eligible against 922 required. Selling one more in a second order costs another two, leaving 915 against 830 required for nine. A single five-lot sale would save one fee in this example. The tests distinguish the one-order search from this two-order illustration.

## Matched books

[compare.py](compare.py) creates 14,400 deterministic books, each with the same starting ledger and quote opportunity across policies. Vary sign (2), first and second sizes (1–10 each), ordered limits (10 alone, 6+4, 4+6, 7+3), committed cash (96, 110 or 120 per unit of each limit plus two per lane), single-use exit depth (0, 3, 10) and adverse spread (1, 30). The two per-lane atoms fund fixed stress. Consequently total starting cash can differ across partitions. Comparisons are within each book. Repeated no-depth cases are deliberate. Counts weight this grid only.

A flat maker with 1,500 cash and limit ten intermediates two openings at 1,000. A and C have 105 per lot after opening fees and B holds the offset with 110 per lot. Both victims already exist when the oracle moves to 920 or 1,080. The caller processes A then C without using C to select A's receiver. Both are liquidation-eligible with positive equity. Insurance starts at one. Opening liquidity and later exit depth are different inputs.

- **First** tries receivers in supplied order. **Fit** minimizes remaining funded room in the incoming direction after a feasible transfer, then sorts by lane ID. A separate search tries every feasible A assignment followed by every C assignment to establish the two-wave ceiling without sales. It is an evaluation bound.
- **Early** uses fit, then trades the largest admissible quantity up to depth after A. **Demand** tries fit first for C and, only when blocked, seeks the smallest one-maker exit by A's receiver that permits C on that same snapshot. Each arm can consume one quote. The model assumes consent when an eligible sale is proposed. No bid means no trade.
- **Neutral** repeats demand with `x ≥ d` to cap the receiver's final lot count at its pre-sale size. It is an exploratory sensitivity added after the initial results. A cost can still reduce equity. The original four arms were checked for identical outputs after adding it.
- Completion requires both transfers. Lots include any successful transfer even when another fails. Cost includes receiver concession and one fee per executed exit. It excludes entry fees common to all arms, capital charges, inventory repricing and transaction fees. [Grouped totals and examples](evidence/compare.json)

## Repricing and interruption

[timing.py](timing.py) fixes waves 9 and 5 and a ten-lot receiver. Both makers have independent 1,500-atom balances and ten-lot limits. Each policy may trade once. A quote is good for four lots in one period. Each path fixes sign, early opportunity (absent or spread 1), immediate bid (absent, 1 or 10), later M bid (absent or 10), later N bid (absent, 0 or 5), final adverse move from entry (0, 80, 120, 165 or 210), insurance (0 or 75), and receiver cash (1,202 or 1,602). This gives 1,440 matched paths. Periods have no conversion to slots or seconds.

Hold tries ordinary assignment. Early may trade the preselected four after A. That size happens to fit this fixed arrival and favors early execution. Now waits for C. Both retry at the later mark if needed. Wait defers until that mark. A recovered C is left alone. Each retry checks the better of up to two independent executable quotes first, requires current eligibility and insurance, and accounts for any previous trade. A participant still below maintenance can have positive equity. Deficits are sums of negative equity magnitudes at the final mark, before any subsequent cascade. The exercise ends there.

After observing the second shock, the buffer sensitivity simulated an owner declining the immediate pair if another 85 adverse atoms would breach receiver maintenance. It does not inspect later quotes or the realized mark. Later retries are unchanged. The buffer is an in-sample illustration. [Outcomes by path family](evidence/timing.json)

[Directed ledger cases](scenarios.py) cover effective exit notice, collection before release, mixed signs, three arrivals, voluntary redistribution, insufficient margin after a sale, rebound between transactions, a second shock, funded insurance at and just below the required amount, and two independently allocated markets in shared custody. The latter uses a second short receiver with 1,202 or 1,402 atoms and repeats the success case with a separate million-atom deposit and withdrawal. [States](evidence/scenarios.json)

## Independent checks

- [reference.py](reference.py) uses the unchanged [rational ledger](../../tests/reference/ledger.py) for ordinary transitions and a separate copy-on-success voluntary action for this experiment. Audit committed states for net signed lots, disjoint custody and per-market `T − S + X = 0`. Directed refusals compare the original state. The host maps the residual to the ledger's funded balance. The signed fixture checks returned margin. Compare whole atoms after normalizing the two precisions. The host does not simulate Solana account binding.
- [differential.py](differential.py) compares independent calculations to [the Rust adapter](compare.rs) using the unmodified pure route planner and receiver acceptance. Vary both signs, 1–10 lots and every reducing size, three bases, three funding indices, whole or half-atom backing, four execution spreads and five cash, maker and next-size tuples. Of 39,600 rows, 8,624 refused the exit, 16,430 accepted it but blocked the next transfer and 14,546 admitted both. No mismatches. [Counts](evidence/differential.json)
- [bounds.rs](bounds.rs) checks the physical minimum over unsigned byte inputs under the stated constraints, and rearranged funding arithmetic at mark 100, bid 99, two stress atoms, 1–32 lots and byte cash. Standalone Kani 0.68.0 and CBMC 6.11.0 passed 8 and 20 checks respectively, including three reachable covers per harness. Scope is these arithmetic lemmas only.
- [bank.ts](bank.ts) uses private schema 7 and v1 inline transactions. Each run reads back the deployed programs byte for byte. The fixture checks position cash, active and settlement allocations, pending fee counters, unchanged vault balances, zero net base, execution-record membership and claim reconciliation at each checkpoint. Here funding index, dust and exceptional adjustments are zero. The existing RPC harness checks writable account data on expected refusals, confirmed and finalized status, signature notifications, fetched wire bytes and independent decoding. Network fees remain chargeable on refusal. The published JSON omits addresses, keys, transaction bodies and signatures.
## Reproduction

Start at the research branch root with the pinned local tools from [local development](../../docs/operations/local-development.md), the cargo dependencies cached, and Python 3.10 or later. Tested on Python 3.15.3, Rust 1.97.1, Node 24.22 and pnpm 10.23. The default verification compares the four recorded bank summaries with the independent ledger and recomputes all five host outputs. It does not start a validator.

```sh
source ops/env.sh
pnpm install --frozen-lockfile
export CARGO_NET_OFFLINE=true CARGO_INCREMENTAL=0
export CARGO_PROFILE_TEST_DEBUG=0 CARGO_PROFILE_DEV_DEBUG=0
python3 -B research/r04/verify.py
pnpm test:financial
pnpm test:makers
python3 tests/reference/differential.py --fine
cargo test --locked --offline -p rivalt-v03-core -p rivalt-v03-clearing --features rivalt-v03-clearing/local-unified
mkdir -p .local/proof
cp research/r04/bounds.rs .local/proof/
(cd .local/proof && kani bounds.rs --output-format terse)
```

For new banks set `RIVALT_PLATFORM_TOOLS` to the Anza v1.54 platform-tools directory, `RIVALT_AGAVE_VALIDATOR` to the instrumented Agave 4.2.2 validator and `RIVALT_UNIFIED_OUT` to the directory with the [qualified maker and oracle binaries](../../docs/verification/unified/artifacts.sha256). Use fresh tags and available loopback ports. The original wrapper reported a corrupted cached toolchain. Both clearing builds used the [direct SBPFv3 procedure](../../docs/verification/maker-capital.md#reproduction) with a separately installed v1.54. No claim of identity with the historical unified clearing binary is made.

```sh
python3 research/r04/prepare.py ctrl
python3 research/r04/prepare.py final --candidate
python3 research/r04/prepare.py verify --candidate
(cd .local/r04-verify && git apply --no-index ../../research/r04/short.patch)
bash research/r04/build.sh ctrl
bash research/r04/build.sh final
(export CARGO_TARGET_DIR="$PWD/target" && cd .local/r04-final && \
  cargo test --locked --offline -p rivalt-v03-core -p rivalt-v03-clearing --features rivalt-v03-clearing/local-unified)
RIVALT_RPC_PORT=21181 bash research/r04/native.sh ctrl bank1
RIVALT_RPC_PORT=21381 bash research/r04/native.sh final candidate1
R04_ATOMIC=1 RIVALT_RPC_PORT=21581 bash research/r04/native.sh final atomic1
R04_ATOMIC=1 RIVALT_RPC_PORT=21781 RIVALT_V03_ELF="$PWD/.local/r04-final.so" \
  bash research/r04/native.sh verify short1
python3 -B research/r04/verify.py --native-only --banks \
  .local/r04-ctrl/.local/bank1 .local/r04-final/.local/candidate1 \
  .local/r04-final/.local/atomic1 .local/r04-verify/.local/short1
```

[Preparation](prepare.py) archives `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a` in a new ignored directory, instruments only the RPC fixture in the control and applies [the candidate](candidate.patch) only in requested scratch copies. [The short mirror](short.patch) adjusts the test setup, sides, inputs and assertions. [The runner](native.sh) reuses the existing packed-order validator bootstrap and exits the fixture before its regular workload. An arm's `actions` count includes setup checks in the fills fixture. It excludes the separate earlier bootstrap suites. Only explicitly labeled R04 outcomes appear in `tx`.

The measured control was compiled directly from the clean base sources with the same flags. The earlier control fixture predates the atomic switch and lacks the optional `atomic: false` field. Its takeover sequence increment is zero, as in the current control. The [manifest](evidence/native.json) records actual deployed binaries and fixture hashes. Rebuilding from another directory may change a binary hash. Review new hashes, receipts and resource counts even when financial outcomes agree.

Both the unchanged and patched unified Rust suites passed 87 tests each. The root financial gate passed 68 unit tests, 13,540 comparisons over 2,880 actions including 347 refusals, and 1,024 distributed fee prefixes plus 19,200 bundles. The fine run passed 13,525 comparisons including 345 refusals. Maker parity passed 3,172 vectors per implementation (1,547 quotes and 1,625 refusals). These regression suites have different scopes from the new ledger and signed experiments. No additional LiteSVM, Surfpool, PostgreSQL, endurance, production deployment or sustained scheduler test was performed.
