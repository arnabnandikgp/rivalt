# Implementation sequence after R08

Base [64f0fd00](https://github.com/arnabnandikgp/rivalt/tree/64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a) · [Evidence through R08](https://github.com/arnabnandikgp/rivalt/blob/93752c691bc814a1066c1c320cd72971f553ab69/docs/RESEARCH.md) · [Release status](STATUS.md) · [Economic authority](DECISIONS.md)

Each change builds on the preceding implementation branch. Research PRs remain separate. Work is local and unfunded. Keep the release waterfall and eligible isolated ADL. No migration or funded deployment is scheduled.

| Stage | Delivered here | Gate to clear |
|---|---|---|
| I01 · Recovery contract | [Transition and writer map](design/recovery.md), [read-only reference](../tests/reference/recovery.py), [tests](../tests/reference/test_recovery.py) | Keep payout and new exposure decisions explicit. A backed observation conveys neither permission. |
| I02 · Bounded recovery | [I02a · Rolling accounting and differential tests](design/recovery.md#i02a--bounded-accounting-primitive), [I02b · resumable scan](design/recovery.md#i02b--resumable-directory-comparison), [I02c · unified account reader](design/recovery.md#i02c--canonical-account-projection), [I02d · live membership](design/recovery.md#i02d--live-membership) and [I02e · signed shadow writes](design/recovery.md#i02e--atomic-shadow-writes) | Track live obligations and retirement. Bound keys, writes, bytes and compute. Compare with a paged scan. Verify 24, 25, 1,000 and 10,000 mixed records, interruptions and concurrent changes. |
| I03 · Cash access | [I03a · settlement-only accounting](design/recovery.md#i03a--settlement-only-accounting), [I03b · signed solvent withdrawals](design/recovery.md#i03b--cash-writers-across-shards), [I03c · orders and transfers](design/recovery.md#i03c--reservations-and-exposure-transfers) and [I03d · fresh initialization](design/recovery.md#i03d--fresh-market-initialization) | Authenticate all writers, reconcile across shards and holds, implement authorized settlement and requalification. Sign an actual wallet withdrawal, new trade and second incident. Integrate events, SDK, clients and projections. |
| I04 · Inputs | Open | Stagger authorized reporting and recover overdue epochs. Check disagreement, common outages and missing portfolio legs. Verify signed fallback and resumption. |
| I05 · Capacity | Open | Test simultaneous BTC/ETH losses, notices, sequential transfers and receiver health. Credit each committed resource once. Voluntary exits require a separate qualification. |
| I06 · Operations | Open | Qualify keeper discovery, priority and original-signature recovery. Compare Explicit, Strict Best and signed 8/16-vector menus on matched arrivals. Include cost, refusals and inventory. |
| I07 · Qualification | Open | Freeze account footprints, run signed application replay, native scheduling, outages, correlated moves and endurance. Track independent participation separately. |

The resumption path in I03 can only use explicit local fixtures until the input and capital requirements in I04 and I05 are qualified. A reference test or pure calculation cannot enable a financial instruction. For each PR record revision, profile, procedures, evidence type and omissions. Preserve the [validation matrix](operations/validation.md) and keep definitive results in the corresponding review.
