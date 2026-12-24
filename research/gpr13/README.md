# GPR13 · Can recovery finish with zero certificates?

**Yes for a fixed, enumerable book after activity settles. Progress under sustained changes remains open.** Preserve GPR as the candidate financial rule and use aggregate certification only to save work. Keep Rivalt's current funded waterfall and emergency path.

This cohort tests a standalone Solana program with synthetic positions. Every page is authoritative for its own rows. Every row is valued individually, including in the uniform controls. [GPR12](../gpr12/README.md) used an experimental clearing overlay and certified 9,998 of 10,000 positions. Here the new program reads all 10,000. These are different books and different execution surfaces. A very small final commit in this experiment carries no claim about the cost of a production clearing instruction.

| Question | What the research established |
|---|---|
| Can a new process discover pending work? | Yes. It received an RPC URL and a market root. The keeper used the recovered page addresses. Growing membership, retirements and re-entry have only a host model. |
| Can we settle varied positions twice? | Across 28 signed books and one activity replay, all 58 commits agreed with signed LiteSVM root checks. An independent average-entry ledger matched the economic rows before and after both events. |
| Can old profit and new losses be kept separate? | Yes in this journal. The 10,000-row mixed book started with 12,497.5 atoms of reserved credit. Joint owner floors preserved another 359 and 253 internal units across the two events. Actual payment into distinct margin accounts remains open. |
| Can a market always finish? | No. On native Agave four late writes discarded four completed plans costing 164,540,588 CU. Once the edits stopped, both generations matched the quiet run. |
| Is the fallback general? | No. The larger host screen includes 144 valuations. With the trader-only eligibility assumptions, just 13 passed the residual-recovery screen. Many others contain maker defaults or require a different path. |

## Read the results

1. [Decision and remaining gates](DECISION.md) · [Native evidence and reproduction](EVIDENCE.md)
2. [Architecture](ARCHITECTURE.md) · [Directory and writers](REGISTRY.md) · [Progress under writes](LIVENESS.md)
3. [Financial specification](FINANCIAL-SPEC.md) · [Exposure resolution](EXPOSURE.md) · [Economic choices](ECONOMICS.md)
4. [Independent models and bounded proofs](MODELS.md) · [Alternatives](ALTERNATIVES.md)

The [program](bank/src/lib.rs) has its own disposable accounts. It cannot operate Rivalt balances. No production code, approved payout rule, liquidation priority, migration or deployment changes here.
