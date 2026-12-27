# Executable pilot decision

The baseline is schema 7, both maker identities and the proposed seven-PR sequence in [Rivalt Lean](../README.md). This is a private, synthetic feasibility test. Do not deploy the pilot programs. A successful call is not permission to replace clearing.

## Acceptance conditions fixed before execution

Use fresh LiteSVM 1.6.1 JS banks from the workspace lock with signature and blockhash verification. Compare the same signed v1 bytes on separate banks when testing matching handlers. Fix the clock, signer, balances, account sizes and resource requests. No additional writable keys, splits, reduced slot limits or cheaper maker substitutes. Limit a message to 4,096 bytes, 64 keys, 1,400,000 CU, 256 KiB heap and a 32 MiB loaded data request. Treat any runtime stack or heap error as failure. Report observed compute per case. Never infer resource usage from requested limits.

* Custody requires real classic SPL checked deposits and four-seed withdrawals. Include all 16 occupied cross slots, debt collection, exact availability, insufficient funds, reserves, an active session and rollback. Compare the wallet, vault, allocated balances, settlement shards, sequences, unaffected bytes and events.
* Execution requires two distinct real maker programs, each with only its book and price. Consume the first reply before the second call. Check producer, request, sequence, anchor, gross and remaining quantity. Exercise a failed second leg. For complete qualification require identical Explicit and Strict Best signed orders with three nominees, fee and reservation effects, risk pages, price and budget refusals, writes and events.
* Source proofs must identify their assumptions and which executable functions they cover. Require kernel certificates against the exact bytes for each call path. Keep compiler refusal, source proof, successful execution and complete instruction equivalence as separate results.

A missing certificate or behavior difference blocks a full port. A narrower experiment may demonstrate a mechanism. Record the missing cases as open. Require runtime feature reconciliation and matched native scheduling before making performance or release claims.

## Decision on the pinned compiler

The [separate compiler comparison](COMPILER.md#c12-custody-and-the-port-decision) records C01–C12. [C13](c13/README.md) certifies two revised custody binaries, including the event-bearing entry and its admission conditions. [C14](c14/README.md) uses the signed clearing instructions and compares complete two-lot fills on a fixed schema-7 bank. The results below remain the control for the original compiler and pilot files.

**Keep Rust in place. The gate for the full port failed.** Both call patterns execute on the test bank. Only the custody pilot speaks the corresponding clearing instruction format. Its seven successful cases miss committed events. The combined quote caller fails strict lowering replay. The [compiler boundary](../audit/FINDINGS.md) also excludes certification of these cross-program calls. No production obligation is closed.

### What was proved

[Eight results](../Pilot/Proofs.lean) concern UInt64 arithmetic. The actual pilots import [the same functions](../Pilot/Terms.lean). Three guarded subtractions test an unbounded three-term sum exactly. The withdrawal and two-leg buy checks have precise acceptance conditions. An accepted total cannot wrap. At gross amounts up to 5,002 the pilot fee is the least integer covering two basis points. The deposit and collection equations preserve the indicated backing and cash relationships under their stated assumptions. Concrete boundaries include refusing a wrapped sum. These results assume the input quantities. They do not establish how a handler derives those quantities or applies the updates.

### What the compiler established

[The first exact-byte run](https://github.com/arnabnandikgp/rivalt/actions/runs/52018175870/job/160836053559) failed on an additional selector check. Preserve the failures as regression evidence. All three test files passed compatibility compilation with the static spill check. **Zero of three have a kernel certificate.**

| Test program | Bytes | Strict validation | Exact-byte kernel result |
|---|---:|---|---|
| Custody | 11,392 | Passed | Unsupported syscall class including CPI |
| Quotes | 7,664 | Rejected | Lowering replay stopped before byte proof |
| Select | 4,040 | Passed | Buffer separation from the compiler stack cell unproved |

The driver also reported no automatic read-bounds proof for Custody or Select. The [findings](../audit/FINDINGS.md#f007--selector-buffers) distinguish the actual diagnostic from additional compiler restrictions. No result implies a particular transaction accesses an invalid address.

### What was executed

The control uses the clearing and maker sources at `d6f21d3d`, freshly built with `local-unified`, v1.54 platform tools and sBPF v3. Compare the [Rust hashes](rust.sha256) and [pilot hashes](elf.sha256). Both banks use the same locked JS LiteSVM, verified signatures and blockhash checks. The fixed synthetic slot and Unix timestamp are both 10,000. Measurements below include the transaction and its calls. They describe the fixtures only.

**Custody.** [Fourteen signed cases](../../tests/rpc-contract/lean-pilots.ts) matched on account contents, exact success or custom error and checked transfer instructions. Each pair uses identical owner and payer signatures and identical v1 bytes on separate banks. A third bank holds independently constructed expected accounts. Exclude the loaded clearing program and network fee payer. Compare all fixture records including the omitted shard on refusal. The [Lean adapter](../Pilot/Custody.lean) uses a real SPL transfer and signs withdrawals with the original four vault seeds.

| Successful case | Keys | Bytes | Rust CU | Lean CU | Rust / Lean events |
|---|---:|---:|---:|---:|---:|
| Deposit 20 | 11 | 571 | 12,576 | 2,213 | 1 / 0 |
| Deposit with 16 slots | 11 | 571 | 13,647 | 2,213 | 1 / 0 |
| Withdraw with no slots | 11 | 571 | 12,648 | 2,373 | 1 / 0 |
| One flat slot | 14 | 670 | 27,719 | 2,770 | 2 / 0 |
| Four longs | 23 | 967 | 87,754 | 3,973 | 5 / 0 |
| Eight mixed | 35 | 1,363 | 135,742 | 5,573 | 9 / 0 |
| Sixteen mixed | 59 | 2,155 | 264,130 | 8,773 | 17 / 0 |

Eight of the 16 slots hold a single long at a mark and basis of 100. Each slot owes one atom. Zero funding and 10% initial margin leave 104 withdrawable from 200. The final trader has 80. Active cash falls from 250 to 130, settlement rises from zero to 16 and fees stay at three. Vault and wallet move from 260 and 20 to 156 and 124. Seven vault atoms remain unallocated.

One extra withdrawal atom and a one-atom reserve each cause 6012. A session gives 6042, a stale last market 6018, a missing last shard 6027 and insufficient token balance 1. A maximum margin sequence gives 6010 **after** the transfer. Both banks restore the token accounts and financial records. Intermediate logs from failed calls do not indicate commits.

The fixture supplies canonical PDAs, risk inputs, empty settlement shards and consecutive market IDs. The adapter assumes a particular serialized account layout, clock and restricted slot values. The reserve refusal injects a balance constraint without constructing an order history. Reachability, general account validation, varying funding, marks, positions, stale-data rules, conflicting holds and all other states remain open. Work differs substantially, so the CU gap cannot support a speedup claim.

**Routing.** The [selector](../Pilot/Select.lean) processes a two-lot, three-nominee projection with at most two legs. The [reference exporter](routes.py) reuses FV07E's Python ledger. Across 4,032 signed transactions it matched all nine result words or the expected refusal class. There were 1,300 accepted plans, 50 search-budget refusals, 200 missing winning pages and 2,482 other refusals. Codes 7001–7003 are pilot classifications. The Rust host comparison remains a separate FV07E test.

| Selector only, all outcomes | Cases | CU p50 | p95 | p99 | max |
|---|---:|---:|---:|---:|---:|
| Strict Best projection | 2,016 | 678 | 914 | 964 | 1,048 |
| Explicit projection | 2,016 | 124 | 393 | 398 | 400 |

[Fourteen integrated cases](../Pilot/Quotes.lean) combine selection and confirmation. The 844-byte message uses eight keys. The A/B buy costs 2,500 + 2,501 + 2. Both programs receive the exact 142-byte requests with read-only book and price. The caller checks each 166-byte reply and producer before continuing. Best used 15,249 CU and Explicit 14,837. A reserve of two passes at 505 cash, three fails. Check missing page, budget, price and fee refusals before any CPI, a first-reply sequence mismatch before the second CPI, plus gross, remaining depth, anchor, staleness and exhausted depth on the second leg.

These are payer-signed projection messages. Snapshots and expected terms are supplied inputs. The pilot checks two real replies for an A/B buy only. It does not execute a signed trader order, authenticate the full candidate set, load real tick pages, write a fill, consume reservations, post fees, journal exposure or emit fill events. No Rust execution comparison on identical trade bytes, stack or heap high-water measurements, native contention results or release-runtime equivalence are claimed.

## Reproduce

From the root after the [standard setup](../../docs/operations/local-development.md), install the pinned Lean toolchain for `onchain-lean`. Use a builder with space for the native compiler. CI runs the source and compiler observations. The signed comparison additionally needs the local program build.

```sh
source ops/env.sh
bash onchain-lean/audit/compiler.sh
bash onchain-lean/pilots/check.sh --observe
bash ops/build-unified.sh
node --import tsx tests/rpc-contract/lean-pilots.ts target/unified-deploy onchain-lean/.lake/build/rivalt-pilots --observe
```

The [build driver](Build.lean) emits compatibility bytes with static spill checks, then applies strict validation to the same result. [The script](check.sh) separately requests kernel proofs against the supplied files. A strict check alone does not prove a theorem about an ELF. Review any digest change before comparing new results. Compiler observation mode requires all three recorded refusals and exactly two strict passes. Any change requires review. Runtime observation mode reports missing events. To require success, replace the first `--observe` with `--require-certified` and the second with `--require-custody-parity`. Run independently. Both gates are currently blocked. Even two successful checks would still leave full trade equivalence open.

## Before committing to the port

1. Reduce the strict replay and stack proof failures. Establish compiler support for CPI with signer seeds, return data and ordered event logs. Require kernel checks against the bytes actually executed.
2. Compare full signed handlers with the Rust control under a common runtime, including all financial writes, refusals, events, unaffected accounts and rollback. Connect the source theorems to these handlers.
3. Reconcile validator features and measure the complete operations under the agreed ceilings, including native scheduling. Reassess the port only after those results. Continue independently useful accounting proofs meanwhile.
