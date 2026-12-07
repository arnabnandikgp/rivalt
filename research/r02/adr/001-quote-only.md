# ADR R02-001 · A maker authorizes an exact quote from an approved executable

**Status.** Implemented in the isolated research gateway for immediate-order queries. Release selection, account schemas, risk, funding, custody and durable orders retain their existing contracts.

## Authority and accounts

The gateway requires a signature from local governance **and** the actual owner of the synthetic lane to bind a producer. The producer owns a publication initialized by the owner, who appoints an updater. The registration binds the publication and its immutable originating lane, program address, linked loader-owned ProgramData, digest and approval epoch. Initial registration also requires the newly allocated registration to sign. A second registration cannot replace an existing lane binding. Reapproval uses the old epoch as a compare-and-swap and increments it. The loader digest covers the complete account including header, code and padding. The gateway authenticates the program again during a query. One identity hash is shared across all quantities in a given outer query.

| Object | Owner | Bytes | Stored fields in byte order |
|---|---|---:|---|
| Registration | Research gateway | 208 | tag 8, owner 32, producer 32, ProgramData 32, publication 32, digest 32, lane 32, approval epoch 8 |
| Synthetic lane | Research gateway | 144 | tag 8, owner 32, market 32, signed inventory 8, consumed bid 8, consumed ask 8, depth epoch 8, control epoch 8, registration 32 |
| Publication | Producer | 161 | tag 8, owner 32, updater 32, anchor 8, sequence 8, publication slot 8, TTL 8, structural epoch 8, sixteen 1-byte pricing parameters, test mode 1, lane 32 |

The outer quote declares eight static keys including fee payer and gateway. The trader signs read-only. Lane, registration, producer executable, ProgramData and publication must be read-only and nonsigning. Only the fee payer is writable. The producer CPI receives **one read-only publication and zero signers**. The producer has no clearing position, vault, fee lane or tick-page account. Enrollment and repricing are separate signed transactions. Repricing updates one publication, advances sequence and reads the clock. Changes to structural terms require the owner and advance the structural epoch. An ordinary updater price change preserves that epoch. A writer on the same publication conflicts with simultaneous readers at the transaction level.

The public adapter provides a descriptor with program, lane, market, ABI and max points, identifies refresh accounts, prepares an immutable snapshot and emits the ordered account recipe for execution. The harness fetches publication and lane together at confirmed commitment on RPC. The gateway supplies the actual slot. The SDK evaluates that slot when checking the returned vector. Discovery here begins from a known registration. A private firm could keep external signals off-chain and publish derived parameters. Data and code used in the CPI are visible. Version 1 supports one publication in the account recipe and one immediate-order context. Extra feeds, private writable memory, post-selection hooks and independently authenticated third-party accounts require further design.

## Wire contract

Multi-byte integers are little endian. Quantities are integer lots and gross is a whole quote-atom amount for the entire requested quantity. The same ABI serves both mechanisms. Scalar sends N one-point requests. Batch sends one N-point request. The outer transaction signs one size vector in both modes.

| Request bytes | Meaning |
|---|---|
| 0–3 | version 1, count, side (0 buy / 1 sell), immediate context 0 |
| 4–227 | Seven 32-byte fields in order: gateway, market, registration, lane, approved code digest, signed trader and SHA-256 of signed economic query fields and the full size vector |
| 228–323 | Twelve 8-byte words: structural epoch, approval epoch, depth epoch, control epoch, publication sequence, current slot, signed expiry, signed pretrade inventory, consumed bid, consumed ask, signed total lots and binding nonce |
| 324 onward | Strictly increasing unique positive requested sizes, 1–32 entries, each at most the signed total and 100,000,000 lots |

| Response bytes | Meaning |
|---|---|
| 0–3 | version, reserved zero, count, reserved zero |
| 4–59 | SHA-256 of this exact CPI request, control epoch, publication sequence and valid-through slot |
| 60 onward | 24 bytes per point: requested lots u64, gross atoms u64, status byte (0 available / 1 unavailable) and seven zero padding bytes |

| Points in one call | 1 | 4 | 8 | 16 | 32 |
|---|---:|---:|---:|---:|---:|
| Request bytes | 332 | 356 | 388 | 452 | 580 |
| Response bytes | 84 | 156 | 252 | 444 | 828 |

Clearing's research stand-in checks the return-program identity immediately, hashes the exact request, checks the response version/count/epochs/expiry and verifies every size in order. For an available quantity `q` it requires `ceil(q / 1,000,000) ≤ gross ≤ q × 1,000,000,000`. Unavailable requires zero gross. No interpolation or partial fill is implied. The outer gateway returns the current slot and validated point records. Transport signing binds the economic fields and nonce. The fixture has no durable order nonce journal and authorizes **a read-only observation**. Binding a real maker lane to a funded fill would also require authoritative state transitions, replay and signed-order validation on release.

## Two pricing functions

**Canonical arithmetic control.** The producer calls Rivalt's real `ExecutionCurve::new` and `quote` on a one-region configured book. Anchor is 1,000 atoms per lot, region ends at 64 lots, offset and slope are both 1, inventory caps are ±100, and the prepared bid/ask consumption is 2/1 lots. The SDK independently enumerates the marginals. For example, buying four lots costs `1002 + 1003 + 1004 + 1005 = 4014` atoms. One component of the cost of a batch is still evaluating the canonical curve at each distinct quantity. Other canonical shapes are covered by the release parity suite, outside the signed per-width comparison.

**Contextual producer.** For lot count `q`, inventory `I`, publication age `a` in slots and sixteen bytes `t[i]`, set `s = 1 + (Σ(i+1)t[i] mod 7) + min(floor(a/4),8)`. Inventory shifts the anchor by +2 when `I < 0`, otherwise −2. Size changes the per-lot price by `h = min(floor(q/8),6) − 4·1[q mod 7 = 0]`. Gross is `q × (anchor + inventory_shift ± (s+h))` with plus for buys and minus for sells. The producer returns Unavailable for `q mod 5 = 3`, insufficient remaining depth or invalid current inventory. It can quote 2 lots, refuse 3 and quote 4. This directly defeats the assumption that every smaller quantity is executable. The weighted table and age are prepared once per invocation. This synthetic family illustrates size discounts, holes, inventory and public quote decay. It does not model proprietary external order flow or a market maker's realized PnL.

A third program address serves the contextual ELF with independent publication and lane state. It joins by signed registration after the first two have been queried, with the same gateway executable. A separate signed onboarding fixture assigns that third producer a distinct lane owner and updater and, on the native bank, a distinct executable upgrade authority. Both enrollment and updater isolation were checked. This demonstrates dispatch to an additional identity. There are two distinct strategy implementations. A third distinct pricing algorithm and a production onboarding service were outside this checkpoint.

Implementations and tests are in [gateway.rs](../probe/src/gateway.rs), [wire.rs](../probe/src/wire.rs), [producer.rs](../probe/src/producer.rs), the [independent BigInt SDK](../adapter.ts) and the [signed harness](../../../tests/rpc-contract/r02-quote.ts).
