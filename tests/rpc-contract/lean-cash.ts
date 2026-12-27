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

type Case = {
  name: string;
  amount: bigint;
  withdraw?: boolean;
  id?: number;
  occupied?: boolean;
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
    c
      .getDomainEncoder()
      .encode({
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
  const marginBytes = Buffer.alloc(1698);
  marginBytes.set(
    c
      .getMarginEncoder()
      .encode({
        version: 7,
        bump: mb,
        domain,
        owner: owner.address,
        id,
        mode: 1,
        kind: 0,
        homeShard: 0,
        closed: Number(!!t.closed),
        reserved: 0n,
        children: 0,
        cash,
        sequence: marginSeq,
        delegate: key(0),
        delegateExpiry: 0n,
        delegateFlags: 0,
        slots: t.occupied
          ? Array.from({ length: 16 }, (_, market) => ({
              market,
              q: 0n,
              basis: 0n,
              checkpoint: 0n,
              trading: -1000000000000n,
              funding: 0n,
              generation: 1n,
              reservations: 0n,
              openOrders: 0,
            }))
          : [],
        liquidationSession: t.session ? 1n : 0n,
      }),
  );
  put(margin, marginBytes);
  put(
    ledger,
    c
      .getCashLedgerEncoder()
      .encode({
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
    ? c.getWithdrawInstruction(input)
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
    assert.equal(events.length, 0);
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
        cash + delta,
        active + delta,
        fees,
        pool,
        ledgerSeq + 1n,
        marginSeq + 1n,
        physical + delta,
        funds - delta,
      ],
      t.name,
    );
    assert.equal(events.length, 1);
  }
  return {
    name: t.name,
    bank,
    report: { post, calls, events },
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
