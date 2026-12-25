# R04 decision criteria

Baseline [64f0fd00](https://github.com/arnabnandikgp/rivalt/tree/64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a), fresh private schema 7. The [owner decision](../../docs/DECISIONS.md#26-december-2026--r04-voluntary-exit-experiment-only) applies to the experiment alone. Freeze these criteria before collecting comparisons.

**Question.** If a solvent backstop holds inventory, should it get an owner-signed strictly reducing exit against a funded maker? Compare it to better assignment of whole transfers without a change in clearing. Keep today's mark, exact eligibility, funded insurance, current full isolated ADL and scoped fallback. No change to authority on main. No real assets or external actions.

## Controls and alternatives

1. Reproduce the existing funded whole-transfer instruction. Use a deterministic first-fit caller as a benchmark only. The protocol does not impose a keeper ranking.
2. Compare a capacity-aware caller on the same receivers. Include fragmentation, opposite inventory, sequential waves, competing victims and a second shock. No splitting a forced transfer or knowledge of future arrivals.
3. Add voluntary explicit reduction at a bounded all-in cost. Require an independent funded counterparty, no flip or increase and admission after actual fees and any realized loss. Carry inventory, claims and consumed depth across waves. Measure headroom and the next actual takeover separately. Include a policy which waits for demand and one that exits early.
4. Price direct execution, standby capital and a bounded auction as alternative ways of acquiring the same liquidity. Show who pays for waiting and concessions. Treat changed loss incidence and rewards as sensitivities only.

## Mandatory evidence

- Use identical exogenous paths and initial capital across paired arms. Fix signs, capacities and arrivals before each policy runs. Include a directed +9 of 10 followed by +5, a tight funding case, both directions, no bid, exhausted insurance, loss of a receiver, an expired exit notice, an interruption, two markets with independent allocations and a second shock. Separate host models from executable cases. Report losing examples alongside wins and the size of each finite domain. No demand forecast.
- Verify net exposure, disjoint custody and per-market `T - S + X = 0` after each committed financial step. Keep unpaid and funded amounts distinct. Check an independent ledger against Rust. Confirm refusals preserve financial state. Report bounded proofs, runtime and native evidence separately.
- Exercise actual signed instructions on a private Solana bank. Seek a matched control refusal, successful owner exit and second takeover on the same economic inputs. Show fees, cash, inventory, admissions and counters. Measure packet bytes, keys, writes and CU against the project envelope of 4,096 bytes, 64 keys and 1.4M CU. If a critical path is only modeled, keep that conclusion conditional.
- Test compensation against realized costs separately from hypothetical hedge, capital and network costs. Do not infer real willingness to quote, sustained throughput or guaranteed exits.

## Stop rule

Recommend an optional exit for subsequent implementation review only if it restores a real otherwise refused takeover beyond capacity-aware selection, with no extra funded resources, no compulsory trade, no transfer of concession to an unrelated party, and a bounded signed path. Require a feasible exit in both inventory directions in the model. Any unexplained invariant, authority, sizing or required execution failure blocks that recommendation. A universal or mandatory rule is ruled out by one admitted case with worse completion or a new avoidable loss. If better assignment suffices, prioritize that instead. If a remaining blocker is access to capital or consent, quantify it and stop. Leave the default-resolution decision to R05.
