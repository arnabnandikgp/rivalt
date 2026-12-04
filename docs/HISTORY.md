# Integration history

| Revision | What to compare |
|---|---|
| [Predecessor at 36d3524b](https://github.com/arnabnandikgp/rivalt/tree/36d3524b028df19ca73c49cbf0e5b5c808522571) | Earlier financial semantics, executable programs, client, tests and historical evidence. Use this checkout to reproduce the original control. |
| [Merged v0.3 at a61afc53](https://github.com/arnabnandikgp/rivalt/tree/a61afc53eecfb206fdf406362d255d07e13c7b23) | P00–P13 and the pre-merge financial amendments. This is the direct control for the project reorganization. |
| Project cutover | v0.3 occupies the root workspaces. The default SDK uses the complete schema-6 IDL. The legacy implementation can be retrieved from Git. |

For a side-by-side checkout run `git worktree add --detach ../rivalt-predecessor 36d3524b` or `git worktree add --detach ../rivalt-before-cutover a61afc53`. Keep databases, signing domains, keypairs and test ledgers specific to their deployment. Historical balances require an explicit migration specification.

For component-level differences see the [P00 reuse matrix](verification/baseline.md). The [predecessor handoff](operations/predecessor-handoff.md) retains the repeat-wallet workload, independent clock comparison, participant costs and fee-batching proposal. [Original handoff at `0bb100e2`](https://github.com/arnabnandikgp/rivalt/blob/0bb100e28f5c8f55b94a65bfb2d0b8983b5e4217/docs/operations/predecessor-handoff.md)
