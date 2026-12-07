# Decision at the R02.1 checkpoint

**Keep batched, read-only quotation in the comparison for R02.2. Production selection remains open.** An independently registered program produced inventory-, age- and size-dependent quotes that the release curve cannot express. Batching eight quantities reduced the measured quote-path CU by 26.13% for the canonical implementation and 60.07% for the contextual implementation on native Agave. A second fresh native bank reproduced both eight-point medians exactly. Both strategies passed the proposed 20% screen. A producer error or exhausted transaction budget still prevented the caller from completing. This is a material trade-off for a router that might need an otherwise healthy second maker.

## R02.0 · Release control

| Signed Surfpool v1 action | CU | Wire bytes | Static / writable | Loaded data |
|---|---:|---:|---:|---:|
| Two-lot JIT, three nominees, live reprice | 317,956 | 1,801 | 41 / 19 | 2,174,098 B |
| Explicit two-leg close | 291,776 | 1,801 | 41 / 19 | 2,174,098 B |
| Standalone delegated price update | 2,455 | 385 | 5 / 2 | unavailable in RPC metadata |

Each paid 10,000 lamports on this fixture. JIT invoked two selected-maker confirmations at 6,033 CU each. The explicit close recorded two at 6,057 CU each. These meter readings nest inside the transaction total. The signed release run also exercised PostgreSQL finalized replay, which recorded 43 committed events across 13 routes and three reverted fill logs. The handoff's 318,556 CU reprice transaction and 2,905 CU publication were historical. Fresh transaction totals above use v1 and the same clearing ELF. The release JIT and explicit rows perform different financial transitions and cannot isolate the cost of selection alone. [Control receipts](results/control.json)

| L17 host control | Offered | Independently feasible | Selected | Feasible refusals | Total work-limit exits |
|---|---:|---:|---:|---:|---:|
| Two nominees | 384 | 288 | 228 | 60 | 156 |
| Three nominees | 384 | 384 | 212 | 172 | 172 |
| Total | 768 | 672 | 440 | 232 | 328 |

The workload covers 48 seeds, both sides and sizes 1/4/9/16 against flat, overfunded accounts with hard maker base caps. The independent oracle enumerates every integer allocation up to two legs at the fixture's exact marginal prices, applies maker caps, rounded aggregate fee and signed limits, then selects the best feasible all-in total. Every successful result matched the optimal economic total. The release completed 65.48% of independently feasible orders. All 328 work-limit exits attempted a fifth full admission. Of the 232 feasible refusals, 140 had already found an admitted allocation before exhausting the budget. The entire reproduced trace matched the supplied reference SHA-256. [Per-case records](raw/release-l17.jsonl.gz)

For example, width 2, seed 0, buy 4 lots. The first maker has anchor 970, slope 0 and cap 1. The second has anchor 987, slope 3 and cap 6. Both publish depth 16. The selector tries (4,0), (0,4), (3,1), (2,2), then (1,3). The second allocation was admissible. The fifth is optimal at 3,940 gross plus one fee atom but cannot enter the planner. No tick page is involved in this host refusal. The independent R01 host solver recovered 672/672 here and rejected all 96 infeasible orders. Its synthetic randomized results also reproduced the supplied JSON. Simplifying the live Rust planner on that evidence would be premature. [Independent host results](results/r01.json)

## R02.1 · What batching saves

Native Agave median CU per complete **quote transaction**, by number of distinct requested quantities. Each cell has 30 measured transactions after a warmup. Buy and sell and scalar/batch order alternate deterministically. Half-unit medians are the arithmetic mean of the middle observations. Each comparison sends the same size vector to one candidate, with zero executed legs.

| Points | Canonical scalar | Canonical batch | Saved | Contextual scalar | Contextual batch | Saved | v1 bytes, either mode |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 26,259 | 26,257 | 0.01% | 14,945 | 14,943 | 0.01% | 540 |
| 4 | 47,194 | 38,747 | 17.90% | 26,277.5 | 15,606 | 40.61% | 564 |
| 8 | 75,424 | 55,719 | 26.13% | 41,441 | 16,545.5 | 60.07% | 596 |
| 16 | 131,885 | 89,660 | 32.02% | 71,933.5 | 18,586 | 74.16% | 660 |
| 32 | 244,807 | 157,547 | 35.64% | 132,756 | 22,509.5 | 83.04% | 788 |

Each runtime recorded 600 measured rows for the two primary producers, 20 warmup rows and four rows for the third-address smoke test. A separate same-transaction comparison at every width checks identical bank state and the entire validated point vector. All sampled outputs matched the independent SDK, including sparse Unavailable points. Surfpool and native Agave each finalized 667/667 signatures across the primary fixture including setup, expected failures and diagnostics. LiteSVM used the real SBF binaries in process. Its slot was frozen for measurements. The live RPC banks advanced during the timing series. None of the 312 separately timed pairs per RPC runtime landed in the same slot. The signed same-transaction diagnostic ran at each width, and the SDK checked the actual slot of every timed result. Fixtures use deterministic public synthetic inputs, one fee payer, sequential submissions and one bank per runtime. These observations characterize these strategies and sizes. They do not qualify production tail latency or throughput. [Distributions and raw case records](results/quotes.json)

**Cost decomposition.** At eight points in LiteSVM, the canonical producer itself consumed median 41,187 CU summed over scalar calls and 33,719 CU as a batch. Everything outside the metered producer fell from 34,237 to 22,000 CU. The contextual producer fell from 15,440 to 2,795.5 CU, with the remainder falling from 25,985 to 13,748. Calling and parsing once helps both strategies. Reusing input preparation helps the contextual one more. A code-identity-only diagnostic cost 17,959 CU for the 34,928-byte canonical ELF and 9,859 CU for the 18,728-byte contextual ELF. Those figures include diagnostic dispatch, account validation and return, so they are an estimate of the cost of authentication in a larger instruction. Internal preparation and price evaluation have no separate meter in these binaries. [LiteSVM cases](raw/litesvm.jsonl.gz)

Each quote transaction had eight static accounts, one writable fee payer and the same wire size for C and D. LiteSVM reported 73,515 loaded bytes for canonical and 57,315 for contextual. The two RPCs did not expose loaded bytes in this receipt format. Surfpool truncated per-CPI logs for the 32-call scalar case. The complete transaction CU, output parity and successful same-bank comparison remain available, and native Agave captured all 32 CPI meters. At width eight the native median batch submission-to-receipt time was about 505 ms for either strategy. The interval includes WebSocket confirmation and RPC receipt retrieval. Benchmarks held the candidate width at one and did no scheduling or fill work. [Native measurements](raw/native-agave.jsonl.gz)

## Faults and authority

| Minimal case | Observed behavior |
|---|---|
| Contextual buy requests 2, 3 and 4 lots | The 3-lot query returns structured Unavailable. Other entries in the same response can remain available. A later router could omit that point under an explicitly defined selection policy. |
| Enrolled producer returns an ordinary error | Signed transaction fails with producer error 46. An earlier write to an independent publication rolls back. No second maker is selected by this probe. |
| Producer returns a digest inconsistent with the exact request | Gateway rejects with error 14. An earlier publication write rolls back. |
| Valid scalar work with a 15,000 CU transaction limit | The transaction exhausts the meter at exactly 15,000 CU. Passing a read-only account protects the data. It does not reserve a caller-owned compute budget. |
| Wrong recipe, missing trader signature, outdated approval/structural epoch or unauthorized updater | The transaction rejects, with exact error and costs in the setup receipts. An authorized delegated reprice to 1,007 preserves the structural epoch and the SDK matches the new quote. |
| A third program address registers after the first two have served requests | The same gateway accepts the additional identity with signed governance approval and lane-owner consent. The third uses the contextual ELF and its own publication. |

A follow-up onboarding fixture used a **different lane owner and updater** for the third maker. The first firm's owner could not consent to the new lane, even with governance signing. Its updater could not reprice that publication. The independent updater moved its anchor to 1,011 and the next signed quote matched its own SDK snapshot. On native Agave a signed loader instruction also put the third executable's upgrade authority under that firm's control before enrollment. The venue's intervention was approval of the registered code and creation of the synthetic lane. [Independent-firm receipts](results/independent-firm.json)

The RPC failure receipts show fees still charged. The success and failure of a **complete funded multi-maker fill** after invoking custom code remain unqualified. The finite, cooperative unavailability signal is usable. Neither a Rust result type nor this gateway isolates an abort, panic or exhausted transaction meter from arbitrary native CPI code. [Default Agave setup and failure receipts](raw/native-agave-setup.json)

## What the loader tests established

A separate native run signed a quote **before** the producer identity changed and broadcast those original bytes afterward. The default Agave bank refused to deploy the same SBF v0 image it had served from genesis. A signed native loader authority rotation on that bank changed the ProgramData digest. The old signed quote failed with code 31. Governance and the lane owner reapproved the identity together. Requests signed for the superseded epoch still failed with code 32, and a fresh request succeeded. All 95 signatures in this lifecycle run finalized.

A second bank explicitly disabled the feature that rejects new SBF v0–v2 deployments, only for this compatibility experiment. It accepted a signed replacement of the canonical program with the contextual ELF under the same program address. The pre-signed request and old approval epoch again failed. After reapproval, the new code returned Unavailable for 3 lots, where the canonical code had quoted a price. All 94 signatures finalized. The ordinary 30-repetition measurements used the default bank.

This leaves a real integration gate. The ELF built with pinned platform-tools v1.52 and SBF v0 runs from genesis; a freshly deployed third-party ELF must additionally pass the intended bank's current deployment verifier. A separate build of the contextual producer for SBF v3 with the pinned tools and rebuilt Rust standard library produced SHA-256 `b8b27fa4f9e65d52f4dfd788b737ff864074119b411295edeaa46af123596b1b`. That bank rejected it with `invalid file header`. The compatible-bank result qualifies the gateway response to actual code replacement under that profile. Default-bank binary deployment with an appropriate compiler and ELF remains open. All upgrade transactions used transaction format v1. [Signed loader and reapproval receipts](results/upgrade.json) · [Deployment verifier diagnostics](proofs/loader-verifier.txt)

## Expressiveness and evidence by candidate

| Candidate | What a maker can express | Constraint and evidence here |
|---|---|---|
| A0, current release | A registered public piecewise canonical book, inventory parameters and separate price publications. | Clearing repeats the canonical calculation and confirms selected legs. The arbitrary quantity holes in this contextual fixture cannot override the release contract. A1 preserves the same expressiveness while changing the proposed financial evaluator. Its evidence here is host-only. |
| B, binding surface | A public table can commit to its listed quantities. A fixed spline can represent its supported marginal shapes and density changes. | A public scalar anchor can reprice the published shape. A private time-varying signal or trader-dependent price requires observable inputs or new publications. Exact representation of sparse discounts depends on the eventual schema. No B implementation or CU measured here. |
| C, scalar live CPI | Arbitrary deterministic logic within the approved recipe and context, including holes, inventory and decay. | Each size causes an invocation. A request supplies only known pre-trade state. The producer cannot know the final winning allocation or atomically mutate private consumption state through this read-only contract. |
| D, batched live CPI | The same family as C, with one preparation step and answers for several exact quantities. | Signed parity was exact for both producers at every tested width. A batch says nothing about omitted quantities, or which answers a fully margined trade can use. |
| E, published commitment plus refinement | The handoff proposes a committed public surface or menu and optional live refinement. | Which price can bind when a publication and refinement differ, and which stale states are acceptable, remain design questions. No implementation or runtime result here. |

## Decisions for subsequent research

| Question | Finding or remaining decision |
|---|---|
| Can a maker use a genuinely different strategy? | Yes in the research ABI, within one read-only public publication and authenticated immediate-order context. Release A still only confirms its canonical curve. C and D express the same exact points. A binding table or spline has yet to be compared on equal inputs. Hidden external signals can inform publications but are unavailable as private on-chain inputs. |
| Can financial checks be cheaper without changing outcomes? | R01 provides host evidence for specific branches. R02.3 still needs Rust differential, pruning proofs, failure classification and the authoritative final plan, including restricted, cross, reversal, reservation and rounding cases. |
| Is bounded JIT good enough? | Release A0 refused 232/672 feasible cases in the specific L17 workload. The handoff’s 99% feasible-selection, 5 bps p95 regret and 400k median CU end-to-end targets remain untested for independent producers. No signed/global regret or menu width has been measured here. Open work for R02.4 includes finite-menu semantics, candidate omission, quote drift and sparse sizes. |
| Does this remove writable contention? | The quote CPI adds no writable maker account and independent publications can reprice separately. A reprice still conflicts with reads of that publication. Funded lanes, fee/custody state, nominee writes and destination tick pages remain in the actual fill. Historical native release data showed six shared writable accounts in eight two-trader waves. No new scheduler sweep ran in R02.1. |
| What blocks production? | Governance and owner approval can identify code, but cannot promise completion within a caller-controlled per-producer CU limit. The cost and behavior of a third party's program, real registration lifecycle, deployment tooling, neutral funding context, resting-order authorization and full atomic settlement need independent qualification. Evaluate a binding publication as a failure-independent comparator. |
| What should happen next? | Compare a binding ladder and spline with scalar/batch on equivalent inputs in R02.2, including large or sparse books and independent update costs. Retain the present release for execution. Defer solver changes, menu semantics and financial integration to their documented gates. |

No economic-policy decision was required to measure these read-only queries. A production promise to skip a failed maker or change the signed routing objective would require its own explicit decision.
