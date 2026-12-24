# Background work, scheduling and bounded history

## Who can advance an inactive account?

A keeper needs the market directory, authenticated page and correct generation. No position owner signature is required to apply a group or acknowledge its page. Each of the signed worker trials used independent disposable accounts to sign and pay for their own page-local requests. One client coordinated the fleet.

The sender saved a signed original and genesis before submitting the first group on page zero. A [fresh process](../../tests/rpc-contract/gpr15-resume.mjs) checked the original on the bound genesis, waited for finalization, compared the complete landed V1 wire and rediscovered pending pages from the root. It read the page epochs and masks and returned work in oldest-generation order. The first group had already applied. Repeating it and attempting a future generation both refused with 14016. The child had no owner keys or saved work list.

This tests interrupted coordination after a landed original. The parent client stayed alive. No expiry proof, unavailable history, fork, distributed leader election or autonomous daemon was exercised. An unknown outcome stays unresolved under the [existing durability contract](../../docs/application/durability.md).

## Native scheduler comparison

Each 10,000-position trial had 250 pages. One had applied a single group and one remained idle. The burst applied 248 other pages independently. The control marked the root writable in every transaction even though application left its bytes unchanged. The candidate requested it read-only. Both paths used separate writable fee payers when multiple keepers were configured.

| Root access | Fee payers | Scheduler assignments per worker | Median queue µs | p95 µs |
|---|---:|---|---:|---:|
| Writable | 4 | 248 | 123,323 | 291,709 |
| Read-only | 4 | 74 / 66 / 57 / 51 | 4,191 | 31,495 |
| Writable repeat | 4 | 248 | 89,678 | 230,027 |
| Read-only repeat | 4 | 62 / 55 / 69 / 62 | 12,540 | 75,986 |
| Read-only | 1 | 248 | 58,961 | 192,462 |
| Read-only | 2 | 134 / 114 | 42,482 | 180,363 |
| Read-only | 8 | 65 / 65 / 52 / 66 | 10,262 | 84,448 |

[Extraction](collect.py) measures the elapsed microseconds from first admission to first worker event by signature. Worker counts use the first assignment. The four-payer runs had the same whole-run CU and final economic hashes. They distributed work across four threads only with the read-only root. One fee payer remained a common writable dependency. Separate validators ran on the same machine, so timings reflect local activity. These observations support a change in scheduling and do not establish sustainable TPS. The root remains shared at acknowledgement, during review and at commitment.

## Thirty-two cuts, four history slots

In a 500-row book the 250 longs had 32 groups of starting cash. Prices followed 80 × 0.92 raised to the zero-based event number, rounded to thousandths. Each shock exhausted the next set of longs. The test reviewed with as many as four previous generations outstanding. At cuts 5, 17 and 32 it attempted commitment before retiring the oldest slot. All three returned 14016 and preserved the root. At each cut after the fourth, all pages acknowledged the oldest pending generation before reuse. The remaining generations were applied at the end.

The trial closed 250 opposite lots and used 244,405,948 CU over 529 signed transactions. The peak was 1,155,323 CU. Thirty-two decisions required 28 slot reuses. A fifth simultaneous pending generation remains unsupported. No compression of unpaid rights or old age order was assumed.

## Service sensitivity

[The model](study.py) introduces 250 page acknowledgements every ten turns for 32 arrivals. Oldest work goes first with a four-slot limit. Interrupted runs miss every eighth turn and all of turns 80 through 119. The following table measures turns with an arrival waiting and the ring full, plus the slowest completed arrival's elapsed turns.

| Pages serviced per turn | Uninterrupted blocked / slowest | Interrupted blocked / slowest |
|---:|---:|---:|
| 15 | 359 / 224 | 476 / 340 |
| 25 | 0 / 10 | 229 / 95 |
| 40 | 0 / 7 | 12 / 47 |

At 15, completion depended on the end of arrivals. At 25, even a service rate matching mean demand provided no headroom for the outage. When one page could never acknowledge, the strict oldest-first model retired zero generations and left 28 arrivals waiting. Processing later pages opportunistically cannot free the oldest slot.

The operational condition is enough service **for every oldest required page**, with headroom for outages, fresh inputs and successful shared acknowledgements. Economic incentives, service guarantees, production outage recovery and handling permanently unavailable state remain open.
