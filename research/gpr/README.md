# Generational Profit Recovery experiments

## Current checkpoint

GPR-0 reproduced the three requested controls against release A at `a668ef5805b64a94f58233d11e1d2d04a8502ef1` on 5 December 2026. The next milestone is an independent exact GPR-1A ledger. GPR-1B must demonstrate a signed new-generation fill while an old claimant's reserve is still outstanding. Claim indexing and replacement exposure mechanisms remain conditional on measured bottlenecks and approved economic rules. All GPR financial paths are experimental.

The research input is GPR-R1 dated 4 December 2026. Its five source documents were copied byte-for-byte into the separate research worktree. The governing v0.3 documents are now under [design](../../docs/design/README.md). The [current financial contract](../../docs/design/01-architecture-and-math.md) and [decisions](../../docs/DECISIONS.md) govern release A.

## Baseline and differences to qualify

| Operation | Release A | Research gate |
|---|---|---|
| Negative-equity isolated takeover | A solvent backstop can take exposure only when the historical deficit is covered. A one-atom short draw or late instruction error rolls back. | W-G09 needs a separately specified transition to carry uncovered debt. Backstop capacity cannot be counted as cash for creditors. |
| Market containment | A successful observation gates ETH payouts. An independently healthy BTC account closed and withdrew in the same bank. | Preserve that outcome while processing and after a permanent impairment, including flat ETH claims on cross accounts. |
| Exposure and losses | Full-pair ADL can charge current opposing unrealized profit at the aggregate bankruptcy notional. | Report that sacrifice per owner alongside any subsequent impairment. Disable unsupported pairs and report an unresolved case when A cannot finish. |
| Registry and payouts | The signed default evidence names a case. Risk tick membership, finalized indexer projections and receipt records do not constitute a complete canonical list of all payout rights. A implements neither final proportional impairment nor automatic isolated-market reopening. | Prove active, flat and receipt obligations are counted once and historical funding is exclusive before sealing. Record A's absent seal/reopen as unsupported. |
| Evidence and clocks | The two signed workloads record financial effects, finalized logs, transaction bytes, CU and account sets. | Record gate, exposure resolution, seal, first fresh fill, and final claim independently. Use a native scheduling workload for contention and throughput. |

## Reproduction

Use the [pinned local toolchain](../../docs/operations/local-development.md). This run used arm64, Rust 1.97.1, Anchor 2.0.0-rc.2, Agave CLI 4.1.2, Surfpool 1.7.0, Node 24.22.0, pnpm 10.23.0, Python 3.15.2 and PostgreSQL 18.6. The clearing, maker, oracle sources and Cargo lockfile match the previously built `90198739` tree. We reused its cached schema-6 release. The harness deployed on fresh loopback ledgers and compared each dumped ELF byte-for-byte. No fresh SBF compilation is claimed for this run.

```sh
source ops/env.sh
pnpm install --frozen-lockfile
pnpm build:programs
python3 -B -m unittest discover -s tests/reference
RIVALT_RPC_PORT=19851 RIVALT_WS_PORT=19852 RIVALT_PG_PORT=19853 RIVALT_RUN_DIR=.local/gpr0-takeover RIVALT_V03_INSURED_TAKEOVER=1 bash ops/qualify-local.sh
RIVALT_RPC_PORT=19841 RIVALT_WS_PORT=19842 RIVALT_PG_PORT=19843 RIVALT_RUN_DIR=.local/gpr0-containment RIVALT_V03_SETTLEMENT=1 bash ops/qualify-local.sh
python3 -B research/gpr/baseline.py .local/gpr0-takeover .local/gpr0-containment
```

Both runs need fresh output directories. The settlement workload finalized 67 transactions including 15 expected refusals. Its ETH default was 30 quote atoms. An independent BTC withdrawal credited 9 atoms. The insured workload finalized 53 transactions including three expected refusals. Of a 200,000,000-atom deficit, insurance paid the full amount after one missing token atom was added. The backstop took the lots. The prior short draw and the late failure preserved the original exposure and custody. The previously run 68-test independent suite passed again. The [machine-readable measurements](baseline.json) distinguish finalized CU from simulated loaded bytes. This baseline measures individual transactions. It provides no new throughput, contention, latency percentile or GPR performance result.

## Economic decisions for the experiment

On 5 December the owner selected collection of due funding from available funded cash before applying the recovery haircut. With 20 atoms of Alice's cash, a 100-atom open gain and 20 due funding, collect 20. With Bob's flat claim of 100 and 90 previously available atoms the resulting reserve is 110 and the total eligible face amount is 200. Alice has a locked 55 and Bob has a payable 55. This decision concerns recovery cutoff ordering. Baseline ordinary liquidation and payout rules continue to apply to A.
