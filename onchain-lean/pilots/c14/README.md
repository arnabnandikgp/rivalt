# C14 signed execution

[Fill](Pilot/Fill.lean) is a local Lean implementation of one complete isolated opening trade using the schema-7 instruction and account layout. The signed transaction carries three nominees. Both Strict Best and Explicit execute two real one-lot maker calls, consume the replies, write the financial and risk accounts and emit the eight records. A fresh bank for each comparison runs the same signed bytes against Rust. The [evidence](c14.txt) separates source checks, binary checks and execution.

## Decision

The pilot reaches a two-maker fill with the same visible effects as Rust on the tested states. Keep Rust, the existing compiler pin and the write gate. The next decision needs a comparison on a matched native runtime and proof of the missing account validation and financial effects. Neither the observed CU difference nor a kernel check on this specialized binary measures the cost or correctness of a full port.

## Binary result

Two builds produced the same 20,000 bytes and diagnostics. C12 accepted lowering, optimization, refinement and strict checks. The automatic kernel run with two workers built all 170 supporting modules and failed in the final file. The generated tactic could not close the selector and risk-page comparisons. Three applications exceeded Lean's recursion limit. Raising the depth to 65,536 after addressing both comparisons still left two failures.

The [proof supplement](complete.py) edits a **separate copy** of the last file. It uses subtraction by zero, splits the long and short cell calculations and prevents the elaborator from unfolding `liftStep` through the event code during local soundness proofs. No program definition, theorem type, axiom or executable byte changes. The resulting module compiled with the original 170 dependencies. The [replay script](check-c14.sh) checks the five expected errors before it takes this path.

A [fresh import](CheckedFill.lean.in) compared the file with the literal byte array, ran the compiler's `checkStatement` for both `CertifiedElf` and `CertifiedOutputs`, then applied them to one execution. Both checks passed. The digest and outcome theorems passed the dependency audit with only `propext`, `Classical.choice` and `Quot.sound`.

The file comparison rejected a one-bit change to the final byte for each statement. A separate attempt to use the kernel's type comparison alone for the altered file was stopped after 6½ minutes without a verdict. The negative result comes from direct byte comparison. Both positive statement checks also passed in an independent run without that comparison.

## What the pilot takes as given

* One initialized domain, market zero, fixed signer and canonical prepared account keys, owners, privileges, program identities, risk layout and fee settings. Account lengths, several cross-account links and the signer are checked. The harness supplies the deployment and canonical PDAs. The program contains fixed serialized offsets, including two 83,589-byte program data records. It cannot serve as an account validator for arbitrary transactions.
* A fresh 98-atom mark, zero funding, flat isolated positions without live orders, no previous debt and empty prepared primary cells. The four pages have distinct destinations. A two-lot long and two one-lot shorts open into cohort one. The fixture funds 1,000 atoms for the trader and 600 for each maker. Tick placement and the high words of the signed contributions specialize to these bounds.
* One-unit depth per eligible ask priced at 97–104 atoms. Maker A and C share the first producer, B uses the second. A+B and B+C exercise two distinct maker programs. A+C exercises reuse of a producer with different books. An unavailable candidate has a sentinel ask of 10,000. Each call has just the read-only book and price. The caller builds its 142-byte request and checks length, producer and all 166 response bytes before proceeding.
* The signed quantity is two. The limit in the sweep is 201 atoms including a one-atom fee. Explicit signs a particular pair. Strict Best omits the most expensive book and prefers earlier pairs on equal prices. This rule applies only to this unit-depth menu. There is no claim about other quantities, directions, packed accounts, BestOfMenu, nonzero inventory, live orders, heterogeneous funding, nonempty ticks, deficient states or a complete venue.

## What Lean checks

1. [FillWalk](FillWalk.lean) and [FillEntry](FillEntry.lean) derive the CPI accounts from the serialized records. They advance through all 38 checked lengths using the actual cursor rule. [FillLocal](FillLocal.lean) proves preservation before calls. [FillCall](FillCall.lean) connects the caller-built request to the existing [reply check](../fork/QuoteCall.lean) and reserves room for every conditional call. [FillPost](FillPost.lean) proves the write and event path is independent of the CPI handler and caller slots.
2. [FillRead](FillRead.lean) proves what the ask readers leave unchanged and bounds their results. [FillMath](FillMath.lean) and [FillAllocation](FillAllocation.lean) prove a two-book allocation, exact nonwrapping gross, price and fee limits, cash admission, the reservation condition and the selected lot writes. Strict Best minimizes gross across the three pairs of returned asks. Explicit respects the signed lot words. This does not prove the price of a real book from first principles.
3. [FillPolicy](FillPolicy.lean) connects the actual successful entry to the signer, owner, tag, order limits, nonce, clock, selection and admission. Its machine theorem requires both the exact-ELF certificate and the successful-output certificate under the compiler's Solana model. The last step of the [check](check-c14.sh) imports the generated certificate afresh and applies both statements to the supplied bytes, including account memory, CPI calls, return data, producer and ordered logs.

The model assumes the platform and host contracts. The compiler did not infer automatic read bounds. The machine theorem does not independently specify every final account write, prove rollback on a validator, prove all error codes or prove equivalence to Rust. The [signed harness](../../../tests/rpc-contract/lean-execution.ts) checks these effects on concrete banks. Live order reservations and arbitrary reachable prices and states require further work.

## Signed observations

The [Rust manifests](../rust.sha256) fix local-unified clearing and both maker programs. [Bank preparation](prepare-bank.sh) uses offline loopback Surfpool and the existing custody, risk, reserve and fill setup. Only the explicit `--capture-c14` mode ends the fill setup before the first execution. The snapshot contains public synthetic accounts and unsigned instructions. No key material is checked in. LiteSVM 1.6.1 verifies signatures and blockhashes on two fresh copies with the same clock. The v1 requests allow 1,400,000 CU, 256 KiB of heap and 32 MiB of loaded data.

* **24 focused comparisons** include 10 successes, 12 refusals before making calls and two whole-transaction rollbacks. A normal 1,768-byte message uses 40 keys. The missing-page case uses 1,735 bytes and 39 keys. A doubled instruction uses 2,066 bytes and 40 keys. A+B at 98 and 99 costs 198 with the fee. The trader retains 999 cash and each maker retains 600. The fee counter gains one atom and one fill. Net lots and net basis are both zero.
* **2,048 price comparisons** cover every triple from 97 through 104 inclusive with Strict Best and each of the three Explicit pairs. The harness enumerates costs independently. Every accepted pair generated two CPIs and eight records. The table includes successful and refused CU observations.
* **Four additional fault runs** separately exhaust the second maker's compute for each route and implementation. Their budgets differ because the first leg reaches the second at different times. Each requires producer A success, both expected requests, producer B failure, an exact runtime failure and full rollback. A separate identical-message test per route executes the same instruction twice. Instruction two fails with 6025. The first eight events remain in the attempted trace and every financial write rolls back. Only the payer loses transaction fees.

| Policy | Accepted | Refused | Rust CU range | Lean CU range |
|---|---:|---:|---:|---:|
| Strict Best | 358 | 154 | 193,155–320,222 | 2,250–21,297 |
| Explicit A+B | 224 | 288 | 153,898–243,005 | 2,250–21,295 |
| Explicit A+C | 224 | 288 | 153,896–243,003 | 2,250–21,295 |
| Explicit B+C | 224 | 288 | 153,897–242,656 | 2,250–21,294 |

The checks compare all 44 captured accounts including the unused nominee, unused page, payer, mint, token accounts and collateral ledger. They compare exact instruction error and index, inner call payloads and keys, producer, return bytes and the order of CPI starts and binary logs. They also recompute cash plus fees, signed basis, net exposure and the occupied risk cell including its separate funded-cash word. The same bank supplies several deliberately synthetic boundary states. A base reservation of one still admits an A+B fill. At two, A has no capacity and B+C exceeds the limit. An unsupported cash hold without a live order is refused with 6012 if it fits margin, or 6026 if the trade cannot be admitted.

## Reproduce

Use the [pinned local tools](../../../docs/operations/local-development.md), the exact schema-7 local-unified programs and a separate clean [compiler checkout](https://github.com/arnabnandikgp/lean-svm/tree/0f55135e7beb120ce36c2745a7c93186315c5569) with Lean 4.36.0. Run from the Rivalt root. Use the snapshot path printed by the first command. Both steps use the local test payer in `.local/keys/payer.json`. If you change the payer, prepare a new bank before replaying it.

```sh
source ops/env.sh
bash onchain-lean/pilots/c14/prepare-bank.sh "$RUST_ELF_DIR"
bash onchain-lean/pilots/c14/check-c14.sh "$COMPILER_DIR" "$RUST_ELF_DIR" "$ORDERS_BANK_JSON"
```

The commands collect the stages run locally in parts. The check uses a new build directory and validates the [binary digest](elf.sha256). Keep the compiler build stable for the duration of replay. It defaults to one worker. Set `C14_JOBS=2` to use two at higher memory cost. The [upstream comparison](UPSTREAM.md) identifies the reusable pieces.
