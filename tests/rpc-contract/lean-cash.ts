/** Signed schema-7 Rust execution versus the Lean cash entry on the same bank images. */
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import {
  createNoopSigner,
  getAddressDecoder,
  getAddressEncoder,
  getCompiledTransactionMessageDecoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  getU16Encoder,
  getU32Encoder,
  lamports,
  type Address,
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
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { fundLocalWallet } from "./local-sol.js";
import { svmInstructionError } from "./instruction-errors.js";

const elf = readFileSync(process.argv[2]);
const digest = createHash("sha256").update(elf).digest("hex");
assert(
  readFileSync("onchain-lean/pilots/rust.sha256", "utf8")
    .split("\n")
    .includes(digest + "  rivalt_v03_clearing.so"),
);
const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const bytes = (a: Address) => Array.from(getAddressEncoder().encode(a));
const key = (n: number) =>
  getAddressDecoder().decode(new Uint8Array(32).fill(n));
const payer = await Keypair.fromSeed(new Uint8Array(32).fill(101));
const owner = await Keypair.fromSeed(new Uint8Array(32).fill(100));
const mint = key(15),
  wallet = key(16);
const pda = (
  ...seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"]
) => getProgramDerivedAddress({ programAddress: program, seeds });
const zero = getU16Encoder().encode(0);
const [domain, db] = await pda("domain", zero);
const [ledger, lb] = await pda("cash", zero, zero);
const [vaultAuthority, sb] = await pda("vault_auth", zero, zero);
const [vault, vb] = await pda(
  "vault",
  zero,
  zero,
  getAddressEncoder().encode(mint),
);
const cap = 10n ** 15n,
  high = 2n ** 64n - 1n;
const now = 10000;
const unit = 10n ** 12n;
const directory = await Promise.all(
  Array.from({ length: 16 }, async (_, id) => {
    const word = getU32Encoder().encode(id);
    const [market] = await pda("market", word);
    const [state, stateBump] = await pda("mstate", word);
    const [risk, riskBump] = await pda("risk_snap", zero, word);
    const [settlement, bump] = await pda("settle", word, zero);
    return { market, state, stateBump, risk, riskBump, settlement, bump, id };
  }),
);

type Case = {
  name: string;
  amount: bigint;
  withdraw?: boolean;
  id?: number;
  occupied?: boolean;
  count?: number;
  held?: bigint;
  rolledBack?: number;
  fault?: "missing" | "stale" | "funding" | "seq" | "extra";
  fractional?: boolean;
  mixed?: boolean;
  cash?: bigint;
  active?: bigint;
  vault?: bigint;
  funds?: bigint;
  fees?: bigint;
  pool?: bigint;
  ledgerSeq?: bigint;
  marginSeq?: bigint;
  closed?: boolean;
  session?: boolean;
  error?: number;
};
const cases: Case[] = [
  { name: "deposit", amount: 20n },
  { name: "occupied", amount: 1n, occupied: true, id: 719 },
  { name: "deposit-during-session", amount: 4n, occupied: true, session: true },
  {
    name: "empty",
    amount: 1n,
    cash: 0n,
    active: 0n,
    fees: 0n,
    pool: 0n,
    vault: 0n,
  },
  { name: "exact-cap", amount: 1n, active: cap - 6n, vault: cap + 10n },
  {
    name: "above-cap",
    amount: 2n,
    active: cap - 6n,
    vault: cap + 10n,
    error: 6013,
  },
  { name: "unbacked", amount: 1n, vault: 254n, error: 6013 },
  { name: "zero", amount: 0n, error: 6009 },
  { name: "token-refusal", amount: 21n, error: 1 },
  { name: "closed", amount: 1n, closed: true, error: 6005 },
  { name: "ledger-overflow", amount: 20n, ledgerSeq: high, error: 6010 },
  { name: "margin-overflow", amount: 20n, marginSeq: high, error: 6010 },
  {
    name: "last-sequences",
    amount: 1n,
    marginSeq: high - 1n,
    ledgerSeq: high - 1n,
  },
  { name: "withdraw-all", amount: 200n, withdraw: true },
  { name: "withdraw-one", amount: 1n, withdraw: true, id: 65537 },
  { name: "overdraw", amount: 201n, withdraw: true, error: 6009 },
  {
    name: "session-hold",
    amount: 1n,
    session: true,
    withdraw: true,
    error: 6042,
  },
  {
    name: "withdraw-late",
    amount: 1n,
    withdraw: true,
    marginSeq: high,
    error: 6010,
  },
  ...Array.from({ length: 16 }, (_, i) => ({
    name: "cross-" + (i + 1),
    count: i + 1,
    amount: 200n - BigInt(i + 1),
    withdraw: true,
  })),
  {
    name: "cross-fractional",
    count: 2,
    amount: 199n,
    withdraw: true,
    fractional: true,
  },
  {
    name: "cross-mixed",
    count: 16,
    amount: 1n,
    withdraw: true,
    mixed: true,
    held: 3n,
  },
  { name: "cross-above", count: 16, amount: 185n, withdraw: true, error: 6012 },
  {
    name: "cross-reserved",
    count: 16,
    amount: 184n,
    held: 1n,
    withdraw: true,
    error: 6012,
  },
  {
    name: "cross-missing",
    count: 16,
    amount: 1n,
    withdraw: true,
    error: 6027,
    fault: "missing",
    rolledBack: 15,
  },
  {
    name: "cross-stale",
    count: 16,
    amount: 1n,
    withdraw: true,
    error: 6018,
    fault: "stale",
  },
  {
    name: "cross-funding-due",
    count: 16,
    amount: 1n,
    withdraw: true,
    error: 6019,
    fault: "funding",
  },
  {
    name: "cross-shard-overflow",
    count: 16,
    amount: 1n,
    withdraw: true,
    error: 6010,
    fault: "seq",
    rolledBack: 15,
  },
  {
    name: "cross-extra",
    count: 2,
    amount: 1n,
    withdraw: true,
    error: 6028,
    fault: "extra",
    rolledBack: 2,
  },
  {
    name: "cross-late",
    count: 16,
    amount: 1n,
    withdraw: true,
    marginSeq: high,
    error: 6010,
    rolledBack: 16,
  },
];

async function compare(t: Case) {
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgram(program, elf);
  for (const k of [payer, owner])
    fundLocalWallet(svm, k.address, lamports(1_000_000_000n));
  const clock = svm.getClock();
  clock.slot = clock.unixTimestamp = BigInt(now);
  svm.setClock(clock);
  function put(
    address: Address,
    data: ReadonlyUint8Array,
    programAddress = program as Address,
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
  const id = t.id ?? 0;
  const [margin, mb] = await pda(
    "margin",
    getAddressEncoder().encode(owner.address),
    getU32Encoder().encode(id),
  );
  const cash = t.cash ?? 200n,
    active = t.active ?? 250n,
    physical = t.vault ?? 260n,
    funds = t.funds ?? 20n;
  const fees = t.fees ?? 3n,
    pool = t.pool ?? 2n;
  const ledgerSeq = t.ledgerSeq ?? 12n,
    marginSeq = t.marginSeq ?? 9n;
  const signedOwner = createNoopSigner(owner.address);
  put(
    domain,
    c.getDomainEncoder().encode({
      version: 7,
      bump: db,
      id: 0,
      mint,
      vault,
      vaultBump: vb,
      signerBump: sb,
      nextMarket: 16,
    }),
  );
  const rows = directory.slice(0, t.count ?? 0);
  const slots = Array.from(
    { length: t.occupied ? 16 : rows.length },
    (_, market) => {
      const q = t.mixed ? BigInt((market % 3) - 1) : 0n;
      return {
        market,
        q,
        basis: q * 100n * unit,
        checkpoint: 0n,
        trading: t.fractional
          ? (-(market === 0 ? 4n : 5n) * unit) / 10n
          : t.mixed && market % 4 === 0
            ? unit
            : -unit,
        funding: t.mixed ? unit / 8n : 0n,
        generation: 1n,
        reservations: 0n,
        openOrders: 0,
      };
    },
  );
  const debts = slots.map((x) => {
    const realized = x.trading + x.funding - x.q * (t.mixed ? unit / 4n : 0n);
    return realized < 0n ? -realized : 0n;
  });
  const debit = t.withdraw
    ? (debts.reduce((a, b) => a + b, 0n) + unit - 1n) / unit
    : 0n;
  const marginBytes = Buffer.alloc(1698);
  marginBytes.set(
    c.getMarginEncoder().encode({
      version: 7,
      bump: mb,
      domain,
      owner: owner.address,
      id,
      mode: 1,
      kind: 0,
      homeShard: 0,
      closed: Number(!!t.closed),
      reserved: t.held ?? 0n,
      children: 0,
      cash,
      sequence: marginSeq,
      delegate: key(0),
      delegateExpiry: 0n,
      delegateFlags: 0,
      slots,
      liquidationSession: t.session ? 1n : 0n,
    }),
  );
  put(margin, marginBytes);
  put(
    ledger,
    c.getCashLedgerEncoder().encode({
      version: 7,
      bump: lb,
      domain,
      shard: 0,
      activeAtoms: active,
      feeAtoms: fees,
      settlementAtoms: pool,
      sequence: ledgerSeq,
    }),
  );
  put(
    mint,
    getMintEncoder().encode({
      mintAuthority: null,
      supply: physical + funds,
      decimals: 6,
      isInitialized: true,
      freezeAuthority: null,
    }),
    token,
  );
  for (const [a, authority, value] of [
    [vault, vaultAuthority, physical],
    [wallet, owner.address, funds],
  ] as const) {
    put(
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
    const fault = r.id === rows.length - 1 ? t.fault : undefined;
    put(
      r.state,
      c
        .getMarketStateEncoder()
        .encode({
          version: 7,
          bump: r.stateBump,
          market: r.market,
          revision: 1n,
          status: 2,
        }),
    );
    put(
      r.risk,
      c
        .getMarketRiskEntryEncoder()
        .encode({
          version: 7,
          bump: r.riskBump,
          profile: 1,
          domain,
          market: r.market,
          marketId: r.id,
          source: key(17),
          sourceSequence: 1n,
          publishSlot: fault === "stale" ? 1n : BigInt(now),
          publishTime: BigInt(now),
          price: 100000000n,
          confidence: 0n,
          confidenceBps: 1,
          configRevision: 1n,
          initialBps: 1000,
          maintenanceBps: 500,
          fundingIndex: t.mixed ? unit / 4n : 0n,
          fundingEpoch: 1n,
          nextFundingTime: BigInt(now + (fault === "funding" ? 0 : 3600)),
          settlementStatus: 0,
          riskPolicyVersion: 1n,
          defaultEpoch: 0n,
          sequence: 1n,
          crossHolds: 0,
          isolatedDefault: false,
        }),
    );
    put(
      r.settlement,
      c
        .getSettlementShardEncoder()
        .encode({
          version: 7,
          bump: r.bump,
          domain,
          market: r.id,
          shard: 0,
          poolSubatoms: 0n,
          dustSubatoms: 0n,
          sequence: fault === "seq" ? high : 5n,
        }),
    );
  }
  const input = {
    owner: signedOwner,
    domain,
    margin,
    ledger,
    mint,
    vaultAuthority,
    vault,
    wallet,
    amount: t.amount,
  };
  const ix = t.withdraw
    ? withWithdrawalAccounts(
        c.getWithdrawInstruction(input),
        rows.map((r) =>
          debts[r.id] === 0n ||
          (t.fault === "missing" && r.id === rows.length - 1)
            ? { ...r, settlement: undefined }
            : r,
        ),
        t.fault === "extra" ? [key(68)] : [],
      )
    : c.getDepositInstruction(input);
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
    {
      computeUnitLimit: 1_400_000,
      heapSize: 256 * 1024,
      loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
    },
    [owner],
  );
  const wire = signed.transaction.serialize();
  const tx = getTransactionDecoder().decode(wire);
  const msg = getCompiledTransactionMessageDecoder().decode(tx.messageBytes);
  assert(
    msg.version === 1 &&
      msg.numInstructions === 1 &&
      wire.length <= 4096 &&
      msg.numStaticAccounts <= 64,
  );
  const keys = msg.staticAccounts;
  assert.equal(keys[msg.instructionHeaders[0].programAccountIndex], program);
  const { instructionData, instructionAccountIndices } =
    msg.instructionPayloads[0];
  const {
    numSignerAccounts,
    numReadonlySignerAccounts,
    numReadonlyNonSignerAccounts,
  } = msg.header;
  const accounts = instructionAccountIndices.map((i) => {
    const a = svm.getAccount(keys[i]);
    const signer = i < numSignerAccounts;
    return {
      address: bytes(keys[i]),
      program: bytes(a.exists ? a.programAddress : key(0)),
      signer,
      writable: signer
        ? i < numSignerAccounts - numReadonlySignerAccounts
        : i < keys.length - numReadonlyNonSignerAccounts,
      executable: a.exists ? a.executable : false,
      data: a.exists ? Array.from(a.data) : [],
    };
  });
  const bank = {
    ix: Array.from(instructionData),
    accounts,
    clearing: bytes(program),
    spl: bytes(token),
    slot: String(now),
    domainId: 0,
    marginId: id,
    markets: rows.map((r) => [
      r.id,
      [r.market, r.state, r.risk, r.settlement].map(bytes),
    ]),
    owner: bytes(owner.address),
    mint: bytes(mint),
    pdas: [
      [db, bytes(domain)],
      [mb, bytes(margin)],
      [lb, bytes(ledger)],
      [sb, bytes(vaultAuthority)],
      [vb, bytes(vault)],
    ],
  };
  const out = svm.sendTransaction(tx);
  const meta = out instanceof FailedTransactionMetadata ? out.meta() : out;
  const error =
    out instanceof FailedTransactionMetadata ? svmInstructionError(out) : null;
  assert.deepEqual(
    error,
    t.error === undefined ? null : { Custom: t.error },
    t.name,
  );
  const post = instructionAccountIndices.map((i) => {
    const a = svm.getAccount(keys[i]);
    return a.exists ? Array.from(a.data) : [];
  });
  const calls = meta
    .innerInstructions()
    .flat()
    .map((inner) => {
      const a = inner.instruction();
      return {
        program: bytes(keys[a.programIdIndex()]),
        accounts: Array.from(a.accounts(), (i) => bytes(keys[i])),
        data: Array.from(a.data()),
      };
    });
  const events = meta
    .logs()
    .filter((x) => x.startsWith("Program data: "))
    .map((x) => Array.from(Buffer.from(x.slice(14), "base64")));
  const cu = Number(meta.computeUnitsConsumed());
  assert(cu > 0 && cu <= 1_400_000);
  if (t.error !== undefined) {
    assert.deepEqual(
      post,
      accounts.map((a) => a.data),
      t.name,
    );
    assert.equal(events.length, t.rolledBack ?? 0, t.name);
  } else {
    const delta = t.withdraw ? -t.amount : t.amount;
    const l = c.getCashLedgerDecoder().decode(Buffer.from(post[3]));
    const m = c.getMarginDecoder().decode(Buffer.from(post[2]));
    assert.deepEqual(
      [
        m.cash,
        l.activeAtoms,
        l.feeAtoms,
        l.settlementAtoms,
        l.sequence,
        m.sequence,
        Buffer.from(post[6]).readBigUInt64LE(64),
        Buffer.from(post[7]).readBigUInt64LE(64),
      ],
      [
        cash + delta - debit,
        active + delta - debit,
        fees,
        pool + debit,
        ledgerSeq + 1n,
        marginSeq + 1n,
        physical + delta,
        funds - delta,
      ],
      t.name,
    );
    assert.equal(
      events.length,
      1 + (t.withdraw ? debts.filter((x) => x > 0n).length : 0),
    );
  }
  return {
    name: t.name,
    bank,
    report: { post, calls, events: error ? [] : events },
    cu,
    size: wire.length,
    keys: keys.length,
    error: t.error,
  };
}

const results = [];
for (const t of cases) results.push(await compare(t));
const lean = execFileSync(
  "lake",
  ["env", "lean", "-DwarningAsError=true", "--run", "audit/CashBank.lean"],
  {
    cwd: "onchain-lean",
    input: results.map((x) => JSON.stringify(x.bank) + "\n").join(""),
    encoding: "utf8",
    maxBuffer: 8 * 1024 * 1024,
  },
);
const reports = lean
  .trim()
  .split("\n")
  .map((x) => JSON.parse(x));
assert.equal(reports.length, results.length);
for (const [i, r] of results.entries()) {
  for (const k of ["events", "calls", "post"] as const)
    assert.deepEqual(reports[i][k], r.report[k], r.name + " " + k);
  console.log(
    r.name,
    r.error ?? "commit",
    r.report.calls.length,
    r.cu,
    r.size,
    r.keys,
  );
}
