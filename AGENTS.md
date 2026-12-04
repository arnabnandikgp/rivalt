# Working on Rivalt

Rivalt v0.3 lives at the repository root. The SDK shortlists up to three makers. The trader signs the candidate set and economic limits. Clearing reads current quotes, checks both sides and commits a fill atomically using at most two maker legs. The explicit-leg route remains a fallback and benchmark. Files named `v03-*` are part of the current implementation.

## Start a task

1. Recover the requested outcome, acceptance criteria and latest user decisions from the conversation. [STATUS](docs/STATUS.md) lists qualified behavior, open gates and the next *project* experiment. Start that experiment only if it is the assigned task.
2. Identify the checkout before editing. Run `git rev-parse --show-toplevel`, `git status --short --branch` and `git log -1 --oneline`. Preserve unrelated edits, untracked research, keys and local run data.
3. Use the [repository map](README.md) to locate the component and the [documentation map](docs/README.md) to find its contract. In the [numbered design](docs/design/README.md), 01 governs financial invariants, 02–05 specify implementation and 06 defines acceptance. Read [approved decisions](docs/DECISIONS.md) for amendments. Use [history](docs/HISTORY.md) when comparing predecessors. The [open venue questions](docs/venue-design-questions.md) are proposals.

## Resume after compaction

Leave a short checkpoint in the conversation before a handoff or when a long task changes direction. Use it to seed the next context. Keep detailed results in the PR and secrets and raw transactions in ignored local paths.

```text
Task        Requested outcome, done condition and scope of authorization
Checkout    Worktree path, branch, HEAD, base and PR if open
Changes     Committed work, pending files or hunks, unrelated edits to preserve
Decisions   Approved choices and why, source of approval, any unresolved question
Evidence    Exact checks, tested revision or dirty changes, profile/runtime, results and gaps
Next        One executable next step, any blocker, active job or run ID and local log path
```

On return, read any newer user messages, run the checkout commands above, then `git diff --stat` and `git diff --cached --stat`. If the checkpoint is missing or stale, reconstruct progress from the branch commits, changes and PR checks. Carry forward approved decisions. Check the recorded job and log before restarting a proof or validator. For an interrupted keeper send, reconcile the persisted original signature on the recorded genesis before retrying. [Keeper recovery](docs/application/durability.md)

## Find the code and its check

| If the task touches | Follow this path |
|---|---|
| Balances, margin, payouts or liquidation | Read [math](docs/design/01-architecture-and-math.md), [custody](docs/design/02-accounts-and-custody.md) and [instruction contracts](docs/design/03-instructions-and-transactions.md), including for client changes affecting funds or authority. Trace [financial-core](crates/financial-core/src) into [clearing execution](programs/clearing/src/execution). Derive expected values independently in the [reference ledger](tests/reference/ledger.py). Run `pnpm test:financial`. |
| Quotes, routing or tick preparation | Follow `buildV03MarketOrder` in the [SDK](packages/sdk/src/v03-execution.ts) to `execute_best` or `execute_route` in [clearing](programs/clearing/src/lib.rs). Check [selection](programs/clearing/src/selection.rs), [ticks](programs/clearing/src/ticks.rs) and the [signed fill fixture](tests/rpc-contract/v03-fills-rpc.ts). Use `pnpm test:makers` for [maker quote parity](crates/maker-interface/src). |
| Wallets, events, keepers or replay | Use [application interfaces](docs/application/interfaces.md) and [durability](docs/application/durability.md). Start at the [SDK](packages/sdk/src), [trader UI](apps/trader/src), [finalized indexer](packages/indexer/src) or [workers](packages/services/src). For wire changes, regenerate the IDL and SDK with `pnpm generate:idl` then `pnpm generate`. |
| Builds, proofs or performance | From the root, `source ops/env.sh` for the pinned tools. Use [local setup](docs/operations/local-development.md) and the [validation matrix](docs/operations/validation.md) to select the profile and command. The default build refuses financial writes. |

## Boundaries to preserve

- BTC/ETH share one collateral mint. Maker capital is isolated. Keep funded cash, reservations and unpaid claims distinct. After every committed financial transition, verify zero net signed exposure per market, custody against disjoint funded allocations, and per-market claims reconciliation (`T - S + X = 0`). Derive each journal adjustment from its operation.
- Use the independent oracle mark for risk, exact normal maintenance for liquidation and funded admission for new risk and withdrawals. Funding uses trusted keeper impact reports under the local freshness profile. Scope default holds to affected markets and protect unrelated funded collateral. An empty settlement pool alone cannot establish insolvency.
- Preserve program IDs, account layouts, PDA seeds, signed domains, authority, replay and generation checks. Bound maker CPI accounts and update risk ticks atomically with execution. Keep unqualified financial paths disabled. Existing deployed balances require an explicitly authorized migration.
- If a change or conflicting contracts would alter who gets paid, who can be liquidated or whose collateral can be consumed or restricted, show the smallest numerical example. Request an explicit economic decision, continue independent work and record the approved rule and rationale in [DECISIONS](docs/DECISIONS.md).

## Finish and hand off

Run the affected gates. Report reference-model comparisons, bounded Kani proofs and in-process LiteSVM results separately. For application integration, `pnpm build:programs` then `pnpm qualify:local` exercises signed Surfpool RPC/WS and PostgreSQL. Writable-account contention claims require a measured scheduling runtime such as native Agave. Record the tested revision, profile, commands, results and omissions in the PR.

Update the affected contract when behavior changes and [STATUS](docs/STATUS.md) when project progress or the next action changes. Use one ready PR per deliverable. For dependent work use `gh stack submit --auto --open`. Leave PRs open until the user authorizes merging. Production or funded deployment, paid services, outreach and external hedging each require separate authorization.
