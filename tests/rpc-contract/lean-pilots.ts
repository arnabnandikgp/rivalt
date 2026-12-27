/** Empty in-process banks, deterministic synthetic addresses. No RPC client or wallet files. */
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
  address,
  createNoopSigner,
  getAddressDecoder,
  getAddressEncoder,
  getCompiledTransactionMessageDecoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  getU16Encoder,
  getU32Encoder,
  getU64Encoder,
  lamports,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import {
  getMintEncoder,
  getTokenEncoder,
  TOKEN_PROGRAM_ADDRESS as token,
} from "@solana-program/token";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import * as c from "@rivalt/sdk/unified";
import * as m from "@rivalt/sdk/v03-maker";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { fundLocalWallet } from "./local-sol.js";
import { svmInstructionError } from "./instruction-errors.js";

const [rust, lean, mode, ...rest] = process.argv.slice(2);
assert(
  (rest.length === 0 || (rest.length === 1 && rest[0] === "--c13")) &&
    (mode === "--observe" ||
      mode === "--require-custody-parity" ||
      mode === "--require-event-parity"),
  "Choose --observe, --require-custody-parity or --require-event-parity, optionally followed by --c13",
);
const c13 = rest[0] === "--c13";
const gaps: string[] = [];
let committedEvents = 0;
let revertedEvents = 0;
assert(
  rust && lean,
  "Pass the schema-7 Rust artifact directory and Lean pilot directory",
);
const digest = (b: Uint8Array) => createHash("sha256").update(b).digest("hex");
function artifact(dir: string, name: string) {
  const buf = readFileSync(join(dir, name + ".so"));
  const manifest =
    dir === rust
      ? "rust.sha256"
      : c13 && (name === "Custody" || name === "EventCustody")
        ? "c13/elf.sha256"
        : name === "EventCustody"
          ? "fork/event.sha256"
          : "elf.sha256";
  const lines = readFileSync(
    join("onchain-lean/pilots", manifest),
    "utf8",
  ).split("\n");
  assert(
    lines.includes(digest(buf) + "  " + name + ".so"),
    "Review changed pilot artifact: " + name,
  );
  return buf;
}
const control = artifact(rust, "rivalt_v03_clearing");
const selectCode = artifact(lean, "Select");
const cashCode = artifact(
    lean,
    mode === "--require-event-parity" ? "EventCustody" : "Custody",
  ),
  quoteCode = artifact(lean, "Quotes");
const makers = [artifact(rust, "maker-a"), artifact(rust, "maker-b")];
const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const producers = [
  address("HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU"),
  address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe"),
];
const key = (n: number) =>
  getAddressDecoder().decode(new Uint8Array(32).fill(n));
const bytes = (a: Address) => getAddressEncoder().encode(a);
const word = (n: number) => getU32Encoder().encode(n);
const wide = (n: bigint) => getU64Encoder().encode(n);
const zero = getU16Encoder().encode(0);
const pda = (
  ...seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"]
) => getProgramDerivedAddress({ programAddress: program, seeds });
const payer = await Keypair.fromSeed(new Uint8Array(32).fill(101));
const owner = await Keypair.fromSeed(new Uint8Array(32).fill(100));
const [domain, db] = await pda("domain", zero);
const [ledger, lb] = await pda("cash", zero, zero);
const [margin, mb] = await pda("margin", bytes(owner.address), word(0));
const mint = key(15),
  wallet = key(16);
const [vaultAuthority, signerBump] = await pda("vault_auth", zero, zero);
const [vault, vaultBump] = await pda("vault", zero, zero, bytes(mint));
const unit = 10n ** 12n,
  now = 10000n;
const budget = {
  computeUnitLimit: 1_400_000,
  heapSize: 256 * 1024,
  loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
};
function bank(code: Buffer) {
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgram(program, code);
  fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
  fundLocalWallet(svm, owner.address, lamports(1_000_000_000n));
  const clock = svm.getClock();
  clock.unixTimestamp = now;
  clock.slot = now;
  svm.setClock(clock);
  return svm;
}
function put(
  svm: LiteSVM,
  address: Address,
  data: ReadonlyUint8Array,
  programAddress: Address = program,
) {
  const space = BigInt(data.length);
  svm.setAccount({
    address,
    data: Buffer.from(data),
    programAddress,
    executable: false,
    space,
    lamports: lamports(svm.minimumBalanceForRentExemption(space)),
  });
}
async function sign(svm: LiteSVM, ix: Instruction, withOwner: boolean) {
  const signed = await signCanonicalInstructions(
    {
      async getLatestBlockhash() {
        return {
          blockhash: svm.latestBlockhash(),
          lastValidBlockHeight: 999999n,
        };
      },
    },
    payer,
    [ix],
    budget,
    withOwner ? [owner] : [],
  );
  const wire = signed.transaction.serialize();
  const tx = getTransactionDecoder().decode(wire);
  const keys = getCompiledTransactionMessageDecoder().decode(
    tx.messageBytes,
  ).staticAccounts;
  assert(
    signed.transaction.version === 1 &&
      wire.length <= 4096 &&
      keys.length <= 64,
  );
  return { wire, keys };
}
type Signed = Awaited<ReturnType<typeof sign>>;
function pilotError(out: FailedTransactionMetadata) {
  const e = out.err();
  if (typeof e === "object" && "err" in e && e.err() === 1)
    return "InvalidArgument";
  return svmInstructionError(out);
}
function run(svm: LiteSVM, signed: Signed) {
  const out = svm.sendTransaction(getTransactionDecoder().decode(signed.wire));
  const meta = out instanceof FailedTransactionMetadata ? out.meta() : out;
  if (process.env.PILOT_LOGS) console.error(meta.logs());
  const error =
    out instanceof FailedTransactionMetadata ? pilotError(out) : null;
  const calls = meta
    .innerInstructions()
    .flat()
    .map((inner) => {
      const ix = inner.instruction();
      return {
        id: signed.keys[ix.programIdIndex()],
        keys: [...ix.accounts()].map((i) => signed.keys[i]),
        data: Buffer.from(ix.data()),
      };
    });
  const cu = Number(meta.computeUnitsConsumed());
  assert(cu > 0 && cu <= budget.computeUnitLimit);
  const logs = meta.logs();
  const events = logs.filter((log) => log.startsWith("Program data: "));
  const observations = logs.filter(
    (line) =>
      line.startsWith("Program data: ") ||
      line.startsWith(`Program ${token} invoke [`),
  );
  return { error, cu, events, calls, observations, result: meta.returnData() };
}
const accounts = Array.from({ length: 16 }, async (_, id) => {
  const [market] = await pda("market", word(id));
  const [state, sb] = await pda("mstate", word(id));
  const [risk, rb] = await pda("risk_snap", zero, word(id));
  const [settlement, bump] = await pda("settle", word(id), zero);
  return { market, state, sb, risk, rb, settlement, bump, id };
});
const markets = await Promise.all(accounts);
const packed = (words: (number | bigint)[]) =>
  Buffer.concat(words.map((n) => Buffer.from(wide(BigInt(n)))));
async function selection() {
  const vectors: [number[], number | null, number[] | null][] = JSON.parse(
    execFileSync("python3", ["-B", "onchain-lean/pilots/routes.py"], {
      encoding: "utf8",
    }),
  );
  assert.equal(vectors.length, 4032);
  const svm = bank(selectCode);
  const costs: number[][] = [[], []],
    results = [0, 0, 0, 0];
  for (const [row, error, values] of vectors) {
    const signed = await sign(
      svm,
      { programAddress: program, accounts: [], data: packed([...row, 0]) },
      false,
    );
    const r = run(svm, signed);
    assert.deepEqual(
      r.error,
      error === null ? null : { Custom: error },
      JSON.stringify(row),
    );
    assert.equal(r.calls.length, 0);
    if (values) {
      const data = Buffer.from(r.result.data());
      assert.equal(data.length, 72);
      assert.deepEqual(
        values.map((_, i) => Number(data.readBigInt64LE(i * 8))),
        values,
        JSON.stringify(row),
      );
      assert.deepEqual(
        Buffer.from(r.result.programId()),
        Buffer.from(bytes(program)),
      );
    }
    costs[row[0]].push(r.cu);
    results[error ? error - 7000 : 0]++;
  }
  assert.deepEqual(results, [1300, 50, 200, 2482]);
  console.log("fills, budget, page, other", results);
  for (const [i, samples] of costs.entries()) {
    samples.sort((a, b) => a - b);
    console.log(
      i === 0 ? "Best" : "Explicit",
      samples.length,
      "CU p50/p95/p99/max",
      [0.5, 0.95, 0.99, 1].map(
        (q) => samples[Math.ceil(samples.length * q) - 1],
      ),
    );
  }
}
const labels = {
  deposit: null,
  "deposit-occupied": null,
  withdraw: null,
  "flat-1": null,
  "long-4": null,
  "mixed-8": null,
  "mixed-16": null,
  over: 6012,
  reserved: 6012,
  session: 6042,
  stale: 6018,
  "missing-shard": 6027,
  "token-refusal": 1,
  "late-rollback": 6010,
} as const;
async function custody(label: keyof typeof labels) {
  const deposit = label.startsWith("deposit") || label === "token-refusal";
  const count =
    label === "deposit-occupied"
      ? 16
      : deposit || label === "withdraw"
        ? 0
        : label === "flat-1"
          ? 1
          : label === "long-4"
            ? 4
            : label === "mixed-8"
              ? 8
              : 16;
  const rows = markets.slice(0, count);
  const slots = rows.map(({ id }) => {
    const q = label === "long-4" ? 1n : BigInt(id % 2);
    return {
      market: id,
      q,
      basis: q * 100n * unit,
      checkpoint: 0n,
      trading: -unit,
      funding: 0n,
      generation: 1n,
      reservations: 0n,
      openOrders: 0,
    };
  });
  const held = label === "reserved" ? 1n : 0n;
  const initial = slots.reduce((sum, s) => sum + s.q * 10n, 0n);
  const available = 200n - BigInt(count) - initial;
  const amount = deposit
    ? label === "token-refusal"
      ? 21n
      : 20n
    : available + (label === "over" ? 1n : 0n);
  const sequence = label === "late-rollback" ? 2n ** 64n - 1n : 9n;
  const marginData = (done: boolean) => {
    const buf = Buffer.alloc(1698);
    const data = c.getMarginEncoder().encode({
      version: 7,
      bump: mb,
      domain,
      owner: owner.address,
      id: 0,
      mode: 1,
      kind: 0,
      homeShard: 0,
      closed: 0,
      reserved: held,
      children: 0,
      cash: done ? (deposit ? 220n : initial) : 200n,
      sequence: sequence + BigInt(done),
      delegate: key(0),
      delegateExpiry: 0n,
      delegateFlags: 0,
      slots: slots.map((s) => ({
        ...s,
        trading: done && !deposit ? 0n : s.trading,
      })),
      liquidationSession: label === "session" ? 1n : 0n,
    });
    buf.set(data);
    return buf;
  };
  function populate(svm: LiteSVM, done = false) {
    const delta = done ? (deposit ? amount : -amount) : 0n;
    const paid = done && !deposit ? BigInt(count) : 0n;
    put(
      svm,
      domain,
      c.getDomainEncoder().encode({
        version: 7,
        bump: db,
        id: 0,
        mint,
        vault,
        vaultBump,
        signerBump,
        nextMarket: 16,
      }),
    );
    put(svm, margin, marginData(done));
    put(
      svm,
      ledger,
      c.getCashLedgerEncoder().encode({
        version: 7,
        bump: lb,
        domain,
        shard: 0,
        activeAtoms: 250n + delta - paid,
        feeAtoms: 3n,
        settlementAtoms: paid,
        sequence: 12n + BigInt(done),
      }),
    );
    put(
      svm,
      mint,
      getMintEncoder().encode({
        mintAuthority: null,
        supply: 280n,
        decimals: 6,
        isInitialized: true,
        freezeAuthority: null,
      }),
      token,
    );
    for (const [a, authority, value] of [
      [vault, vaultAuthority, 260n + delta],
      [wallet, owner.address, 20n - delta],
    ] as const) {
      put(
        svm,
        a,
        getTokenEncoder().encode({
          mint,
          owner: authority,
          amount: value,
          delegate: null,
          state: 1,
          isNative: null,
          delegatedAmount: 0n,
          closeAuthority: null,
        }),
        token,
      );
    }
    for (const r of rows) {
      put(
        svm,
        r.state,
        c.getMarketStateEncoder().encode({
          version: 7,
          bump: r.sb,
          market: r.market,
          revision: 1n,
          status: 2,
        }),
      );
      put(
        svm,
        r.risk,
        c.getMarketRiskEntryEncoder().encode({
          version: 7,
          bump: r.rb,
          profile: 1,
          domain,
          market: r.market,
          marketId: r.id,
          source: key(17),
          sourceSequence: 1n,
          publishSlot: label === "stale" && r.id === 15 ? 1n : now,
          publishTime: now,
          price: 100000000n,
          confidence: 0n,
          confidenceBps: 1,
          configRevision: 1n,
          initialBps: 1000,
          maintenanceBps: 500,
          fundingIndex: 0n,
          fundingEpoch: 1n,
          nextFundingTime: now + 3600n,
          settlementStatus: 0,
          riskPolicyVersion: 1n,
          defaultEpoch: 0n,
          sequence: 1n,
          crossHolds: 0,
          isolatedDefault: false,
        }),
      );
      put(
        svm,
        r.settlement,
        c.getSettlementShardEncoder().encode({
          version: 7,
          bump: r.bump,
          domain,
          market: r.id,
          shard: 0,
          poolSubatoms: done && !deposit ? unit : 0n,
          dustSubatoms: 0n,
          sequence: 5n + BigInt(done && !deposit),
        }),
      );
    }
  }
  const input = {
    owner: createNoopSigner(owner.address),
    domain,
    margin,
    ledger,
    mint,
    vaultAuthority,
    vault,
    wallet,
    amount,
  };
  const ix = deposit
    ? c.getDepositInstruction(input)
    : withWithdrawalAccounts(
        c.getWithdrawInstruction(input),
        rows.map((r) =>
          label === "missing-shard" && r.id === 15
            ? { ...r, settlement: undefined }
            : r,
        ),
      );
  const a = bank(control),
    b = bank(cashCode),
    expected = bank(control);
  populate(a);
  populate(b);
  const signed = await sign(a, ix, true);
  const ra = run(a, signed),
    rb = run(b, signed);
  console.log(
    label,
    signed.keys.length,
    signed.wire.length,
    ra.cu,
    rb.cu,
    ra.error,
    rb.error,
    ra.events.length,
    rb.events.length,
  );
  const success = labels[label] === null;
  const wanted = success ? null : { Custom: labels[label] };
  assert.deepEqual(ra.error, wanted, label + " Rust");
  assert.deepEqual(rb.error, wanted, label + " Lean");
  populate(expected, success);
  for (const addr of new Set([
    ...signed.keys,
    ...rows.flatMap((r) => [r.state, r.risk, r.settlement]),
  ])) {
    if (addr === program || addr === payer.address) continue;
    assert.deepEqual(
      a.getAccount(addr),
      expected.getAccount(addr),
      label + " Rust " + addr,
    );
    assert.deepEqual(
      b.getAccount(addr),
      expected.getAccount(addr),
      label + " Lean " + addr,
    );
  }
  if (mode === "--require-event-parity") {
    assert.equal(
      ra.observations.length,
      ra.events.length + ra.calls.length,
      label,
    );
    assert.deepEqual(
      rb.observations,
      ra.observations,
      label + " event/CPI order",
    );
    if (success) committedEvents += ra.events.length;
    else revertedEvents += ra.events.length;
  }
  if (success) {
    assert.equal(
      ra.events.length,
      deposit ? 1 : count + 1,
      label + " Rust event count",
    );
    if (
      ra.events.length !== rb.events.length ||
      ra.events.some((event, i) => event !== rb.events[i])
    ) {
      gaps.push(label + " event data");
    }
  }
  assert.deepEqual(ra.calls, rb.calls);
  const attempted =
    success || label === "token-refusal" || label === "late-rollback";
  assert.deepEqual(
    ra.calls,
    attempted
      ? [
          {
            id: token,
            keys: deposit
              ? [wallet, mint, vault, owner.address]
              : [vault, mint, wallet, vaultAuthority],
            data: Buffer.concat([
              Buffer.of(12),
              Buffer.from(wide(amount)),
              Buffer.of(6),
            ]),
          },
        ]
      : [],
  );
}

console.log(
  "SHA-256",
  [control, ...makers, cashCode, quoteCode, selectCode].map(digest),
);
for (const label of Object.keys(labels) as (keyof typeof labels)[])
  await custody(label);

const replies = {
  best: null,
  explicit: null,
  "exact-reserve": null,
  "over-reserve": { Custom: 7003 },
  "missing-winning-page": { Custom: 7002 },
  "search-budget": { Custom: 7001 },
  "price-limit": { Custom: 7003 },
  "fee-limit": { Custom: 7003 },
  "first-sequence": "InvalidAccountData",
  "second-gross": "InvalidAccountData",
  "second-remaining": "InvalidAccountData",
  "second-anchor": "InvalidAccountData",
  "second-stale": { Custom: 6003 },
  "second-depth": { Custom: 6004 },
} as const;
async function quotes(label: keyof typeof replies) {
  const svm = bank(quoteCode);
  const maxFee = label === "fee-limit" ? 1 : 2,
    limit = label === "price-limit" ? 5002 : 5003;
  const held = label === "exact-reserve" ? 2 : label === "over-reserve" ? 3 : 0;
  const row =
    label === "search-budget"
      ? [0, 0, 501, 275, 0, 2499, 2500, 2501, 275, 4995, 2, 0, 0]
      : [
          Number(label === "explicit"),
          1,
          505,
          275,
          0,
          2500,
          2501,
          2501,
          275,
          limit,
          maxFee,
          Number(label === "missing-winning-page"),
          held,
        ];
  const data: ReadonlyUint8Array[] = [packed(row)];
  const calls = [];
  const keys: Address[] = [];
  for (const [i, producer] of producers.entries()) {
    svm.addProgram(producer, makers[i]);
    const maker = key(21 + i),
      capital = key(31 + i),
      market = key(41);
    const [book, bump] = await getProgramDerivedAddress({
      programAddress: producer,
      seeds: ["book", bytes(maker), bytes(capital)],
    });
    const [price, pb] = await getProgramDerivedAddress({
      programAddress: producer,
      seeds: ["price", bytes(book)],
    });
    const regions = Array.from({ length: 8 }, (_, j) => ({
      endLots: j === 0 ? 10n : 0n,
      offset: 0n,
      slope: 0n,
    }));
    const anchor = 2500n + BigInt(i),
      sequence = 30n + BigInt(i);
    const request = {
      version: 1,
      domain,
      market,
      capital,
      id: i + 1,
      structuralEpoch: 2n,
      side: 0,
      lots: 1n,
      inventory: 0n,
      consumed: 0n,
    };
    const shape = {
      mode: 1,
      ttlSlots: 100,
      target: 0n,
      skewStep: 1n,
      skewTick: 0n,
      longCap: 10n,
      shortCap: label === "second-depth" && i === 1 ? 0n : 10n,
      bidCount: 1,
      askCount: 1,
      bids: regions,
      asks: regions,
    };
    put(
      svm,
      book,
      m.getBookEncoder().encode({
        version: 1,
        bump,
        owner: maker,
        domain,
        market,
        capital,
        id: i + 1,
        updater: maker,
        expirySlot: now + 500n,
        structuralEpoch: 2n,
        shape,
      }),
      producer,
    );
    put(
      svm,
      price,
      m.getPriceEncoder().encode({
        version: 1,
        bump: pb,
        book,
        structuralEpoch: 2n,
        sequence,
        anchor,
        slot: label === "second-stale" && i === 1 ? now - 101n : now,
        time: now,
      }),
      producer,
    );
    const call = m.getQuoteInstructionDataEncoder().encode({ request });
    assert.equal(call.length, 142);
    data.push(
      call,
      wide(label === "first-sequence" && i === 0 ? sequence + 1n : sequence),
      wide(label === "second-gross" && i === 1 ? anchor - 1n : anchor),
      wide(label === "second-remaining" && i === 1 ? 8n : 9n),
      wide(label === "second-anchor" && i === 1 ? anchor + 1n : anchor),
    );
    keys.push(book, price, producer);
    calls.push({ id: producer, keys: [book, price], data: Buffer.from(call) });
  }
  const before = keys.map((a) => svm.getAccount(a));
  const signed = await sign(
    svm,
    {
      programAddress: program,
      accounts: keys.map((address) => ({ address, role: 0 })),
      data: Buffer.concat(data.map((b) => Buffer.from(b))),
    },
    false,
  );
  const result = run(svm, signed);
  console.log(
    label,
    signed.keys.length,
    signed.wire.length,
    result.cu,
    result.error,
    result.calls.length,
  );
  assert.deepEqual(result.error, replies[label], label);
  const beforeCalls = [
    "price-limit",
    "fee-limit",
    "missing-winning-page",
    "search-budget",
    "over-reserve",
  ].includes(label);
  assert.deepEqual(
    result.calls,
    beforeCalls ? [] : label === "first-sequence" ? calls.slice(0, 1) : calls,
  );
  assert.deepEqual(
    keys.map((a) => svm.getAccount(a)),
    before,
  );
  if (replies[label] === null) {
    assert.deepEqual(
      Buffer.from(result.result.programId()),
      Buffer.from(bytes(program)),
    );
    assert.deepEqual(
      Buffer.from(result.result.data()),
      Buffer.from(wide(5003n)),
    );
  }
}
for (const label of Object.keys(replies) as (keyof typeof replies)[])
  await quotes(label);

await selection();

if (gaps.length) console.log("Custody parity BLOCKED", gaps);
if (c13 && mode === "--observe") {
  assert.deepEqual(
    gaps,
    Object.entries(labels)
      .filter(([, error]) => error === null)
      .map(([name]) => name + " event data"),
    "The event-free C13 control must reproduce each missing success log",
  );
}
console.log(
  "Execution parity BLOCKED: projected selector and quote calls only",
);
if (mode !== "--observe") {
  assert.deepEqual(gaps, [], "Committed custody event differences");
}
if (mode === "--require-event-parity") {
  assert.deepEqual([committedEvents, revertedEvents], [36, 31]);
  console.log("Ordered custody events matched", {
    cases: Object.keys(labels).length,
    committedEvents,
    revertedEvents,
  });
}
