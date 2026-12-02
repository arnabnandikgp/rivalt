# Rivalt v0.3 implementation progress

| Milestone | Status | Evidence and dependencies |
|---|---|---|
| P00 | Surveyed on `v0.3/p00-baseline` | Starting revision `36d3524b`. Source comparison, pins, tested commands, historical performance, decisions and phase gates in the [baseline](baseline.md). |
| P01 | Next | Independent reference ledger, checked arithmetic, golden vectors, seeded differential traces and bounded proofs before any financial adapter. |
| P02–P13 | Pending P01 and phase-specific gates | No successor program deployed. Collective liquidation, ADL, cross-default allocation and final claim impairment remain unavailable. |

Open economic boundary: fractional maintenance rounding at liquidation equality. Retain approved loss-collection and deterministic cross-market allocation policies for the P01 investigations. No successor CU, packet size or scheduler result yet.

Next action: implement reference-ledger transitions and verify signed exposure, disjoint funded custody and independently journaled claims after each commit.
