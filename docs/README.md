# Documentation

| Question | Start here |
|---|---|
| What runs today and what remains gated? | [Project status](STATUS.md) |
| Which financial properties have Lean proofs, and what remains assumed? | [Local verification](../formal/README.md) and [invariant coverage](../formal/COVERAGE.md) |
| How is the post-R08 implementation sequenced? | [Implementation tracker](implementation.md) and [recovery contract](design/recovery.md) |
| Which six venue questions remain open after v0.3? | [Design questions and the evidence each needs](venue-design-questions.md) |
| How should we evaluate execution quality and fee allocation? | [Planned improvements and financial scenarios](operations/predecessor-handoff.md) |
| How are positions, claims, custody and defaults accounted for? | [Financial design](design/01-architecture-and-math.md), [account contracts](design/02-accounts-and-custody.md) |
| What does clearing verify for each signed action? | [Instruction contracts](design/03-instructions-and-transactions.md) and [design decisions](DECISIONS.md) |
| How can an external application operate a maker or trader? | [Capital controllers and vault integration](application/open-liquidity.md), [reference applications](../examples/open-liquidity/README.md) |
| How do the SDK, indexer and keepers interact? | [Application interface](application/interfaces.md), [durability](application/durability.md) and [actor contracts](design/05-actors-events-and-keepers.md) |
| Which transaction format and packet measurements apply today? | [V1 qualification](verification/transaction-v1.md) |
| Which signed actions and financial effects have been reconciled? | [VQ01–02](verification/venue-qualification.md) and [VQ03–08 decision](verification/venue-followup.md#vq08--decision) |
| How do I build, run and verify Rivalt? | [Local development](operations/local-development.md) and [validation](operations/validation.md) |
| What changes on the fresh unified clearing profile? | [Architecture, custody and execution policies](unified-execution.md), [signed qualification and outstanding gates](verification/unified/README.md) |
| How do isolated durable orders work? | [Page layout, placement, recovery and signed measurements](verification/packed-orders.md) |
| How does the implementation compare with the predecessor? | [Integration history](HISTORY.md), [baseline and reuse matrix](verification/baseline.md), [measured scaling results](verification/scaling.md) |

The [numbered design](design/README.md) gives the reading order and authority for v0.3. The [phase record](verification/progress.md) and [verification report](verification/verification.md) identify the revisions, feature profiles and runtime used for each result.
