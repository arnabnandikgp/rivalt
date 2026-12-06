# Reproduce or audit R03

The comparison starts at R02.6 `3e06874c0e9c5234aa5d40897c6817bc25a90d99`. The prototype and signed transaction builders are pinned at `986f67cf224c5ea964e0f7bbc3fcca30d221b31b`. The R03 overlay applies only inside `.local/r03/source`, on top of the checksummed R02.5 overlay. The identical program address and schema-6 fields on separate synthetic genesis banks let the same fixture exercise both binaries. Using that address/layout shortcut on existing funded state would mislabel the accounting. A fresh versioned realm or authorized migration is a release prerequisite.

| Input | Pin or scope |
|---|---|
| Matched control | R02.5 research clearing SHA-256 `5df97715e471cf768be15d19c53847276cee945559167aeee8d8311b11571ea1`. It supports mixed quotation and the release fee/custody writer behavior. The original v0.3 ELF `41232215aca8213eeef8079d5d04d65ac57540411084dafd790b34c25732db3d` is the independent LiteSVM comparator. |
| Candidate | R03 clearing SHA-256 `0bcb41a28476612310dd23100e26dc36939126f7301afee1d9789cdf0a35911d`. `local-durable-intents` with transitive exact funded fractions, fine funding, cohorts and cross sessions. |
| Execution | Instrumented Agave 4.2.2, source `c9c6f328`, feature hash `21b0d33a`, SHA-256 `58a20f8f6061681cc59c9e867d4b406f6023f481088cfced2e87929e4db78e7e`. Central greedy scheduler, genesis-preloaded local executables. Transactions are v1 with inline accounts. Darwin 27.2.0 arm64. |
| Dependencies | Repository lockfiles. R02.5 SBF, validator and source fixtures, including the canonical live producer `d522a14e0bd851bc1237267edf6357fcc16e3343c8e39e3e85c438700faa0e35`. The control and candidate archives include each bank’s genesis and dumped clearing, maker and oracle hashes. [R02 setup, versions and artifact locations](../r02/phase5/verification.md) |

## Offline review

From the worktree root, the native and fork observations can be checked with Python’s standard library. The custody model uses two markets and synthetic owner funding. The independent position oracle is the R02 mathematical implementation.

~~~sh
python3 -B research/r03/evidence.py
python3 -B research/r03/reference.py > /tmp/rivalt-r03-reference.json
diff -u research/r03/results/reference.json /tmp/rivalt-r03-reference.json
~~~

[Candidate receipts](results/candidate.json.gz) and [control receipts](results/control.json.gz) retain public signatures, finalized slots and transaction indexes, inline keys, finalized errors/CU/fees, signed-simulation loaded data sizes, burst worker traces and clearing-emitted leg allocations. They include public economic snapshots and the physical sweep. Pair counting uses each signature’s serialized header. Read/write intersections exclude read/read sharing. Event parsing uses a program invocation stack and validates aggregate lot and fee arithmetic. [Audit script](evidence.py) · [Summary](results/native.json)

## Rebuild and run

Use the pinned tool environment, test payer and ignored local fixtures from the [R02 native setup](../r02/phase4/verification.md). For a new checkout first prepare the test-only local environment and install the pinned workspace dependencies. Generate or restore the R02.5 control with its build script, canonical producer, both maker binaries, original clearing, oracle and scheduler validator. Set `RIVALT_AGAVE_VALIDATOR` to the instrumented validator of the hash above. An unrelated validator will lack the required scheduler trace. Invoke from a fresh shell without other R02/P12 workload flags. Use distinct, initially absent bank output directories. The paths below are local.

~~~sh
source ops/env.sh
python3 -B research/r03/prepare.py
CARGO_TARGET_DIR="$PWD/.local/r03/build-cache" cargo build-sbf --manifest-path .local/r03/source/programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 --features local-durable-intents --sbf-out-dir .local/r03/elf -- --locked --offline
shasum -a 256 .local/r03/elf/rivalt_v03_clearing.so
pnpm typecheck
pnpm generate:check
pnpm test
CARGO_TARGET_DIR="$PWD/.local/r03/finance-target" pnpm test:financial
PATH="$PWD/.tools/kani/bin:$PATH" CARGO_TARGET_DIR="$PWD/.local/r03/proofs" cargo kani --manifest-path research/r03/proofs/Cargo.toml --lib
gzip -dc research/r02/phase5/results/fork-input.json.gz > .local/r03/fork-input.json
R03_LOCAL=1 node --import tsx tests/rpc-contract/r02-stateful-fork.ts .local/r03/fork-input.json
python3 -B research/r03/native.py candidate .local/r03/candidate-final 31421
R03_CONTROL_ELF=.local/r025/build/rivalt_v03_clearing.so python3 -B research/r03/native.py control .local/r03/control-final 31521
python3 -B research/r03/evidence.py --capture candidate .local/r03/candidate-final
python3 -B research/r03/evidence.py --capture control .local/r03/control-final
python3 -B research/r03/evidence.py
~~~

Here `--arch v0` selects the **executable** architecture. The signer and receipt audit require transaction v1. The actual matched control reused the hash-verified R02 worktree artifact at `../r02/.local/r025/build/rivalt_v03_clearing.so`. Several hundred MiB of storage per local bank are needed during a run. Only the two final, complete banks enter the comparison. An earlier pilot established fixture behavior before changing the posted-account revision rule. Preserve a completed output before starting a new run. The reported loaded bytes include differences in whole executable sizes. The timestamp from submission to confirmation covers a local burst, and the trace records worker assignments rather than simultaneous CPU execution.

## Evidence boundaries

Client type checking and generated-code parity passed on the pinned environment. The client suite passed 44 tests in 12 files.

- `pnpm test:financial` passed 68 reference tests and 13,540 Rust comparisons over 2,880 actions (24 seeds, 347 refusals). These protect existing financial behavior. The separate R03 model checks the new accounting interpretation on 19,200 bundles and 1,024 distributed fee prefixes. [Reference model](reference.py) · [Counts](results/reference.json)
- Kani checked the actual release fee-classification and external-cash helpers under explicit funded-domain hypotheses. Two harnesses passed 78 and 108 properties and reached all six covers, including a maximum-domain case, carry crossing and refusal to use somebody else’s funding. The proof bounds exclude impossible/unbacked input states. Authentication, complete accounts and SVM rollback have separate signed tests. [Proofs](proofs/src/lib.rs) · [Verifier output](results/kani.txt)
- The frozen signed LiteSVM comparison ran 18 regular/restricted funding-index and position transitions, including 3 refused reversals. Ordinary writable financial/membership state is compared directly. The two changed accounting records are compared by their projected economic fields and release-compatible synthetic revisions. Actual posted revisions are checked separately on native. The fork seeds its canonical fee shard in-process. [Signed fixture](../../tests/rpc-contract/r02-stateful-fork.ts) · [Fork outcomes](results/fork-results.json.gz)
- Cross-market recovery, controlled insurance draws, state migration, final deployment and end-to-end PostgreSQL replay of the new accounting schema require their own integration evidence. R02’s finalized replay evidence covers its own earlier event model. [R02 replay qualification](../r02/phase5/verification.md)
