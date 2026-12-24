# Which work actually has to be urgent?

The references here motivate comparisons. Rivalt's [local observations](EVIDENCE.md) and [host calculations](MODELS.md) supply the evidence for this branch.

| Approach | What to retain | What it leaves open |
|---|---|---|
| Replay the whole book | A simple independent baseline and an actual reset path using the committed cursor | Repeated invalidation and re-reading unchanged members |
| Conservative certification | A positive result can skip work. An unknown result asks for more evidence | False negatives require a complete discovery path |
| Exact authenticated contributions maintained at writes | Price-independent coefficients can be reused under live price and funding changes | Every financial writer and shared dependency must update or invalidate them atomically |
| Range and interval summaries | Some heterogeneous groups need only extrema and totals at a specific cut | A valid group can split when the mark moves. Extrema and member deletion have maintenance costs |
| Frozen generation receipts | Pay and normalize lazily after authority, exposure and backing commit | Exact owner contributions, separate locks, old liabilities and dust cannot be left to an untrusted later total |
| Keep the funded waterfall and existing emergency path | Preserve qualified behavior while research is incomplete | The full-pair mechanism cannot match every size distribution in the [GPR10 control](../gpr10/README.md) |

[PostgreSQL's visibility map](https://www.postgresql.org/docs/current/storage-vm.html) is a useful example of one-sided knowledge. An unset bit does not determine the underlying fact. An undercount in GPR is similarly a reason to check, never a license to exclude a claim. The analogy stops where a database can always fall back to a heap scan. This bank lacks that general on-chain fallback.

[DBSP and incremental view maintenance](https://docs.feldera.com/vldb23.pdf) motivate separating changed inputs from the result of a fresh query. The host tests keep inputs to a valuation and rebuild affected work. They show why retaining a past liquidation decision would be wrong. They do not supply an authenticated change stream or prove Solana account fit.

[Liquity's Stability Pool calculation](https://www.liquity.org/blog/scaling-liquitys-stability-pool) illustrates how common proportional changes and individual snapshots can defer work until a user interacts. A Rivalt profit denominator also depends on funding, older awards, mixed positive and negative financial scopes, ownership and the mark. A pool accumulator by itself cannot discover that denominator.

[Deribit's exchange rulebook, section 10](https://support.deribit.com/hc/en-us/articles/25944555524125-Deribit-Exchange-Rulebook-Deribit-FZE) describes a liquidation and insurance process with discretionary loss sharing under specified conditions. This is a useful distinction between consuming funded resources and assigning the residual. Its discretion, funding boundaries and eligible population do not define Rivalt's economics.

## Recommendation

Specify the exact individual path as the reference behavior. Keep aggregate certificates optional. Compare every certificate with that path on identical inputs, including the no-certificate case. Measure total cost across ordinary writes, revaluation, emergency execution, normalization, payment, storage and keeper retries. A smaller urgent transaction can still make the system more expensive over its lifetime.
