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
import {
  type ExpectedInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";

const elf = readFileSync(process.argv[2]);
const ownerElf = process.argv[3] ? readFileSync(process.argv[3]) : undefined;
if (ownerElf)
  assert.equal(
    readFileSync("onchain-lean/program/owner.sha256", "utf8").trim(),
    createHash("sha256").update(ownerElf).digest("hex") + "  owner.so",
  );
const retirementsOnly = process.argv[4] === "--retirements";
const countsOnly = process.argv[4] === "--owner-counts";
const layoutsOnly = process.argv[4] === "--owner-layouts";
const childLayouts = process.argv[4] === "--child-layouts";
const childSuffix = process.argv[4] === "--child-suffix";
const childExtra = process.argv[4] === "--child-extra";
const movementArgs = process.argv[4] === "--movement-arguments";
const attachmentOnly = process.argv[4] === "--attachment-layouts";
const transferOnly = process.argv[4] === "--transfer-layouts";
const childOnly =
  attachmentOnly ||
  transferOnly ||
  movementArgs ||
  process.argv[4] === "--children" ||
  childSuffix ||
  childExtra ||
  childLayouts;
const pairsOnly =
  process.argv[4] === "--pairs" || retirementsOnly || countsOnly || layoutsOnly;
if (pairsOnly || childOnly)
  assert(ownerElf, "The owner replay needs the owner ELF");
const cashElf =
  !pairsOnly && !childOnly && process.argv[4]
    ? readFileSync(process.argv[4])
    : undefined;
if (cashElf)
  assert.equal(
    readFileSync("onchain-lean/program/cash.sha256", "utf8").trim(),
    createHash("sha256").update(cashElf).digest("hex") + "  cash.so",
  );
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

const obligations = [
  "q",
  "basis",
  "checkpoint",
  "trading",
  "funding",
  "reservations",
  "openOrders",
] as const;

type Case = {
  name: string;
  amount: bigint;
  withdraw?: boolean;
  id?: number;
  occupied?: boolean;
  operation?:
    | "attach"
    | "transfer"
    | "allocate"
    | "release"
    | "closeMargin"
    | "closePosition"
    | "delegate";
  positionCash?: bigint;
  generation?: bigint;
  destCash?: bigint;
  destSeq?: bigint;
  destClosed?: boolean;
  foreignDomain?: boolean;
  occupiedDestination?: boolean;
  maker?: boolean;
  mode?: 0 | 1;
  targetMode?: 0 | 1;
  children?: number;
  target?: number;
  ineligible?: boolean;
  clearSlots?: boolean;
  lastOrder?: boolean;
  delegateKey?: number;
  replaceDelegate?: boolean;
  finalObligation?: (typeof obligations)[number];
  obligationIndex?: number;
  suffix?: number;
  extraAccounts?: number;
  layout?: keyof typeof childLayoutErrors;
  grantLength?: number;
  transferLength?: number;
  cashCount?: number;
  repeat?: number;
  repeatCount?: number;
  insertAt?: number;
  moveLength?: number;
  direction?: number;
  carryRetirement?: "save" | "read";
  flags?: number;
  expiry?: bigint;
  positionClaim?: bigint;
  childField?: (typeof obligations)[number];
  childStep?: "save" | "reuse" | "check";
  count?: number;
  held?: bigint;
  rolledBack?: number;
  fault?: "missing" | "stale" | "funding" | "seq" | "extra";
  fractional?: boolean;
  widePortfolio?: boolean;
  reverseExtras?: boolean;
  poolOverflow?: boolean;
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
  error?: ExpectedInstructionError;
};
const baseline: Case[] = [
  ...Array.from({ length: 16 }, (_, count) =>
    Array.from({ length: count + 1 }, (_, idx) => ({
      name: `attach-${count}-at-${idx}`,
      operation: "attach" as const,
      count,
      target: idx * 2,
      mixed: true,
      amount: 0n,
    })),
  ).flat(),
  {
    name: "attach-duplicate",
    operation: "attach",
    count: 15,
    target: 13,
    amount: 0n,
    error: 6007,
  },
  {
    name: "attach-cap",
    operation: "attach",
    count: 16,
    target: 32,
    amount: 0n,
    error: 6011,
  },
  {
    name: "attach-ineligible",
    operation: "attach",
    count: 1,
    target: 2,
    amount: 0n,
    ineligible: true,
    error: 6006,
  },
  {
    name: "attach-foreign",
    operation: "attach",
    count: 1,
    target: 2,
    amount: 0n,
    foreignDomain: true,
    error: 6006,
  },
  {
    name: "attach-session",
    operation: "attach",
    count: 15,
    target: 0,
    amount: 0n,
    session: true,
    error: 6042,
  },
  {
    name: "attach-late",
    operation: "attach",
    count: 15,
    target: 0,
    amount: 0n,
    marginSeq: high,
    error: 6010,
  },
  {
    name: "attach-inactive",
    operation: "attach",
    count: 1,
    target: 2,
    amount: 0n,
    closed: true,
    error: 6006,
  },
  { name: "transfer", operation: "transfer", amount: 37n },
  { name: "transfer-all", operation: "transfer", amount: 200n },
  {
    name: "transfer-overdraw",
    operation: "transfer",
    amount: 201n,
    error: 6009,
  },
  {
    name: "transfer-destination-full",
    operation: "transfer",
    destCash: cap,
    amount: 1n,
    error: 6009,
  },
  {
    name: "transfer-obligation",
    operation: "transfer",
    amount: 1n,
    held: 1n,
    error: 6012,
  },
  {
    name: "transfer-late",
    operation: "transfer",
    amount: 1n,
    destSeq: high,
    error: 6010,
  },
  { name: "allocate", operation: "allocate", amount: 75n },
  { name: "release", operation: "release", amount: 5n, positionCash: 5n },
  {
    name: "release-unfunded",
    operation: "release",
    amount: 6n,
    positionCash: 5n,
    error: 6009,
  },
  {
    name: "allocate-claim",
    operation: "allocate",
    amount: 5n,
    positionClaim: 1n,
    error: 6012,
  },
  {
    name: "close-position",
    operation: "closePosition",
    amount: 0n,
    positionCash: 0n,
  },
  {
    name: "close-generation",
    operation: "closePosition",
    amount: 0n,
    positionCash: 0n,
    generation: high,
    error: 6010,
  },
  {
    name: "close-position-funded",
    operation: "closePosition",
    amount: 0n,
    positionCash: 1n,
    error: 6012,
  },
  { name: "close-margin", operation: "closeMargin", amount: 0n, cash: 0n },
  {
    name: "close-funded",
    operation: "closeMargin",
    amount: 0n,
    cash: 1n,
    error: 6012,
  },
  {
    name: "close-pending",
    operation: "closeMargin",
    amount: 0n,
    cash: 0n,
    occupied: true,
    error: 6012,
  },
  { name: "set-delegate", operation: "delegate", amount: 0n, flags: 7 },
  { name: "revoke-delegate", operation: "delegate", amount: 0n, flags: 0 },
  {
    name: "expires-now",
    operation: "delegate",
    amount: 0n,
    flags: 1,
    expiry: BigInt(now),
    error: 6001,
  },
  {
    name: "maker-only-flag",
    operation: "delegate",
    amount: 0n,
    flags: 8,
    error: 6001,
  },
  {
    name: "empty-16",
    operation: "closeMargin",
    amount: 0n,
    cash: 0n,
    occupied: true,
    clearSlots: true,
  },
  {
    name: "last-order",
    operation: "closeMargin",
    amount: 0n,
    cash: 0n,
    occupied: true,
    clearSlots: true,
    lastOrder: true,
    error: 6012,
  },
  {
    name: "last-session",
    operation: "transfer",
    amount: 1n,
    occupied: true,
    clearSlots: true,
    session: true,
    error: 6012,
  },
  {
    name: "transfer-16",
    operation: "transfer",
    amount: 1n,
    occupied: true,
    clearSlots: true,
  },
  { name: "transfer-zero", operation: "transfer", amount: 0n, error: 6009 },
  {
    name: "transfer-source-late",
    operation: "transfer",
    amount: 1n,
    marginSeq: high,
    error: 6010,
  },
  {
    name: "transfer-inactive",
    operation: "transfer",
    amount: 1n,
    closed: true,
    error: 6005,
  },
  {
    name: "transfer-to-retired",
    operation: "transfer",
    amount: 1n,
    destClosed: true,
    error: 6008,
  },
  {
    name: "transfer-domain",
    operation: "transfer",
    amount: 1n,
    foreignDomain: true,
    error: 6008,
  },
  {
    name: "position-max",
    operation: "release",
    cash: cap - 1n,
    positionCash: 1n,
    amount: 1n,
  },
  {
    name: "position-above",
    operation: "release",
    cash: cap,
    positionCash: 1n,
    amount: 1n,
    error: 6009,
  },
  {
    name: "position-late",
    operation: "allocate",
    amount: 1n,
    marginSeq: high,
    error: 6010,
  },
  {
    name: "position-mode",
    operation: "allocate",
    amount: 1n,
    maker: true,
    error: 6006,
  },
  {
    name: "position-inactive",
    operation: "allocate",
    amount: 1n,
    closed: true,
    error: 6006,
  },
  {
    name: "retire-without-child",
    operation: "closePosition",
    amount: 0n,
    children: 0,
    error: 6010,
  },
  {
    name: "retire-with-claim",
    operation: "closePosition",
    amount: 0n,
    positionClaim: 1n,
    error: 6012,
  },
  {
    name: "retire-late",
    operation: "closePosition",
    amount: 0n,
    marginSeq: high,
    error: 6010,
  },
  {
    name: "retire-parent",
    operation: "closeMargin",
    amount: 0n,
    cash: 0n,
    children: 1,
    error: 6012,
  },
  {
    name: "retire-maker",
    operation: "closeMargin",
    amount: 0n,
    cash: 0n,
    maker: true,
    error: 6012,
  },
  {
    name: "retire-overflow",
    operation: "closeMargin",
    amount: 0n,
    cash: 0n,
    marginSeq: high,
    error: 6010,
  },
  {
    name: "delegation-pre-epoch",
    operation: "delegate",
    amount: 0n,
    flags: 1,
    expiry: -1n,
    error: 6001,
  },
  {
    name: "delegation-max-time",
    operation: "delegate",
    amount: 0n,
    flags: 1,
    expiry: (1n << 63n) - 1n,
  },
  {
    name: "delegation-late",
    operation: "delegate",
    amount: 0n,
    flags: 7,
    marginSeq: high,
    error: 6010,
  },
  {
    name: "delegation-null-key",
    operation: "delegate",
    amount: 0n,
    flags: 1,
    delegateKey: 0,
    error: 6001,
  },
  {
    name: "revoke-nonzero-key",
    operation: "delegate",
    amount: 0n,
    flags: 0,
    delegateKey: 42,
    error: 6001,
  },
  {
    name: "revoke-nonzero-time",
    operation: "delegate",
    amount: 0n,
    flags: 0,
    expiry: 1n,
    error: 6001,
  },
  ...([0, 1] as const).flatMap((mode) =>
    ([0, 1] as const).flatMap((targetMode) => [
      {
        name: `transfer-modes-${mode}-${targetMode}`,
        operation: "transfer" as const,
        mode,
        targetMode,
        amount: 7n,
      },
      {
        name: `transfer-order-${mode}-${targetMode}`,
        operation: "transfer" as const,
        mode,
        targetMode,
        amount: 201n,
        held: 1n,
        marginSeq: high,
        error: 6012,
      },
    ]),
  ),
  {
    name: "transfer-closed-first",
    operation: "transfer",
    amount: 201n,
    closed: true,
    destClosed: true,
    held: 1n,
    error: 6005,
  },
  {
    name: "transfer-dest-first",
    operation: "transfer",
    amount: 201n,
    destClosed: true,
    held: 1n,
    error: 6008,
  },
  {
    name: "transfer-amount-first",
    operation: "transfer",
    amount: 201n,
    marginSeq: high,
    error: 6009,
  },
  {
    name: "allocate-claim-first",
    operation: "allocate",
    amount: 201n,
    positionClaim: -1n,
    marginSeq: high,
    error: 6012,
  },
  {
    name: "close-claim-first",
    operation: "closePosition",
    amount: 0n,
    positionClaim: 1n,
    children: 0,
    marginSeq: high,
    error: 6012,
  },
  {
    name: "close-cash-first",
    operation: "closeMargin",
    mode: 0,
    amount: 0n,
    cash: 1n,
    marginSeq: high,
    error: 6012,
  },
  {
    name: "close-parent-isolated",
    operation: "closeMargin",
    mode: 0,
    amount: 0n,
    cash: 0n,
  },
  {
    name: "attach-session-first",
    operation: "attach",
    amount: 0n,
    count: 16,
    target: 1,
    session: true,
    marginSeq: high,
    error: 6042,
  },
  {
    name: "attach-capacity-first",
    operation: "attach",
    amount: 0n,
    count: 16,
    target: 1,
    marginSeq: high,
    error: 6011,
  },
  {
    name: "attach-duplicate-first",
    operation: "attach",
    amount: 0n,
    count: 2,
    target: 1,
    marginSeq: high,
    error: 6007,
  },
  {
    name: "delegate-expiry-first",
    operation: "delegate",
    amount: 0n,
    flags: 1,
    expiry: BigInt(now),
    marginSeq: high,
    error: 6001,
  },
  ...([0, 1] as const).flatMap((mode) =>
    [true, false].flatMap((maker) =>
      Array.from({ length: 256 }, (_, flags) => ({
        name: `permission-${mode}-${maker ? "maker" : "trader"}-${flags}`,
        mode,
        operation: "delegate" as const,
        amount: 0n,
        flags,
        maker,
        error: (flags & ~(maker ? 15 : 7)) === 0 ? undefined : 6001,
      })),
    ),
  ),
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
  // The local profile accepts no witnesses for a clear portfolio or a deposit.
  {
    name: "clear-extra",
    amount: 1n,
    withdraw: true,
    fault: "extra",
    error: 6000,
  },
  { name: "deposit-extra", amount: 1n, fault: "extra", error: 6000 },
  ...[false, true].map((extra) => ({
    name: extra ? "clear-full-extra" : "clear-full",
    amount: 1n,
    occupied: true,
    clearSlots: true,
    withdraw: true,
    ...(extra ? { fault: "extra" as const, error: 6000 } : {}),
  })),
  // Keep the sum of token balances within the mint's u64 supply.
  // With an empty wallet, one atom of vault headroom distinguishes
  // an attempted Token transfer from a refusal before the call.
  { name: "vault-full", amount: 1n, vault: high, funds: 0n, error: 6009 },
  { name: "vault-room", amount: 1n, vault: high - 1n, funds: 0n, error: 1 },
  { name: "vault-last", amount: 1n, vault: high - 1n, funds: 1n },
  {
    name: "wallet-last",
    amount: 1n,
    cash: 1n,
    active: 1n,
    fees: 0n,
    pool: 0n,
    vault: 1n,
    funds: high - 1n,
    withdraw: true,
  },
  // Exercise full-width allocations and both sequence counters.
  ...[false, true].flatMap((withdraw) =>
    [
      [high - 1n, high - 1n],
      [high - 1n, high],
      [high, high - 1n],
      [high, high],
    ].map(([ledgerSeq, marginSeq]) => ({
      name: `full-${withdraw}-${ledgerSeq}-${marginSeq}`,
      amount: cap,
      withdraw,
      cash: withdraw ? cap : 0n,
      active: withdraw ? cap : 0n,
      fees: 0n,
      pool: 0n,
      vault: withdraw ? cap : 0n,
      funds: withdraw ? 0n : cap,
      ledgerSeq,
      marginSeq,
      error: ledgerSeq === high || marginSeq === high ? 6010 : undefined,
    })),
  ),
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
  // One credit has a high word and a one-tick tail. At the new mark
  // the short loses one atom. The long's gain cannot finance that loss.
  ...[false, true].map((over) => ({
    name: over ? "cross-wide-above" : "cross-wide-limit",
    count: 2,
    amount: 9999997n + BigInt(over),
    withdraw: true,
    cash: 50000000n,
    active: 50000000n,
    vault: 50000005n,
    widePortfolio: true,
    reverseExtras: true,
    error: over ? 6012 : undefined,
  })),
  {
    name: "cross-shuffled",
    count: 16,
    withdraw: true,
    mixed: true,
    held: 3n,
    amount: 1n,
    reverseExtras: true,
  },
  {
    name: "cross-pool-overflow",
    count: 2,
    withdraw: true,
    amount: 1n,
    poolOverflow: true,
    error: 6010,
    rolledBack: 1,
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

// Keep these boundary cases separate from the fixed engine.tsv population.
const change = {
  operation: "delegate",
  amount: 0n,
  replaceDelegate: true,
  flags: 4,
  marginSeq: high - 1n,
} as const;
const filled = {
  operation: "closeMargin",
  amount: 0n,
  count: 16,
  clearSlots: true,
  cash: 0n,
  marginSeq: high - 1n,
} as const;
const pairs: Case[] = [
  { ...change, name: "replace-cross", mode: 1, expiry: 2n ** 63n - 1n },
  { ...change, name: "replace-isolated", mode: 0, flags: 2 },
  { ...change, name: "replace-maker", maker: true, flags: 8 },
  { ...change, name: "replace-revoke", flags: 0 },
  { ...change, name: "replace-overflow", marginSeq: high, error: 6010 },
  {
    ...change,
    name: "replace-min-expiry",
    expiry: -(2n ** 63n),
    marginSeq: high,
    error: 6001,
  },
  {
    ...change,
    name: "replace-closed",
    closed: true,
    flags: 255,
    marginSeq: high,
    error: 6005,
  },
  { ...filled, name: "retire-filled" },
  { ...filled, name: "retire-filled-overflow", marginSeq: high, error: 6010 },
  { ...filled, name: "retire-filled-session", session: true, error: 6012 },
  ...obligations.map((field) => ({
    ...filled,
    name: "retire-filled-" + field,
    marginSeq: high,
    finalObligation: field,
    error: 6012,
  })),
];
// Keep the exact closed account, including the unused tail and the old
// delegate. Each reuse starts a fresh signed bank with that returned image.
const retirements: Case[] = [];
if (retirementsOnly) {
  for (let count = 0; count <= 16; count++) {
    const input: Case = {
      ...filled,
      name: "retire-length-" + count,
      id: count,
      mode: count === 0 ? 0 : 1,
      count,
      marginSeq: count === 16 ? high - 1n : BigInt(count),
      replaceDelegate: true,
    };
    retirements.push(
      { ...input, carryRetirement: "save" },
      {
        ...input,
        name: "retire-repeat-" + count,
        carryRetirement: "read",
        error: 6005,
      },
      {
        ...input,
        name: "retire-regrant-" + count,
        operation: "delegate",
        flags: 1,
        carryRetirement: "read",
        error: 6005,
      },
    );
  }
  // The Rust handler consumes only the fixed argument prefix. Include
  // a 49-byte close so total length alone cannot select a delegate grant.
  for (const suffix of [1, 41, 42, 256]) {
    retirements.push(
      {
        ...filled,
        name: "retire-suffix-" + suffix,
        id: 16 + suffix,
        count: 0,
        marginSeq: 0n,
        suffix,
        carryRetirement: "save",
      },
      { ...change, name: "grant-suffix-" + suffix, suffix },
      {
        ...filled,
        name: "retire-owed-suffix-" + suffix,
        suffix,
        held: 1n,
        error: 6012,
      },
      {
        ...change,
        name: "grant-expired-suffix-" + suffix,
        suffix,
        expiry: 0n,
        error: 6001,
      },
    );
  }
  for (const field of obligations) {
    for (let i = 0; i < 16; i++) {
      retirements.push({
        ...filled,
        name: "retire-single-" + field + "-" + i,
        finalObligation: field,
        obligationIndex: i,
        error: 6012,
      });
    }
  }
}
const closedAccounts = new Map<Address, Uint8Array>();
const counts: Case[] = [];
if (countsOnly) {
  for (const extraAccounts of [1, 2, 17, 60])
    for (const closed of [false, true])
      for (const suffix of [0, 1])
        for (const input of [filled, change]) {
          counts.push({
            ...input,
            name: [
              input.operation,
              "extra",
              extraAccounts,
              closed,
              suffix,
            ].join("-"),
            extraAccounts,
            suffix,
            closed,
            cash: 1n,
            expiry: 0n,
            error: closed ? 6005 : 6000,
          });
        }
}
const layoutErrors = {
  none: "NotEnoughAccountKeys",
  one: "NotEnoughAccountKeys",
  unsigned: "MissingRequiredSignature",
  readonly: 2000,
  alias: 2040,
  account: "IllegalOwner",
  record: "InvalidAccountData",
  authority: "InvalidSeeds",
} as const;
const childLayoutErrors = {
  ...layoutErrors,
  two: "NotEnoughAccountKeys",
  childReadonly: 2000,
  childOwner: 2040,
  childMargin: 2040,
  childRecord: "InvalidAccountData",
  childAccount: "IllegalOwner",
} as const;
const layouts: Case[] = [];
if (layoutsOnly) {
  for (const layout of Object.keys(
    layoutErrors,
  ) as (keyof typeof layoutErrors)[])
    for (const input of [filled, change])
      for (const suffix of [0, 1]) {
        layouts.push({
          ...input,
          layout,
          suffix,
          name: [input.operation, layout, suffix].join("-"),
          error: layoutErrors[layout],
        });
      }
}
if (layoutsOnly) {
  for (let grantLength = 8; grantLength < 49; grantLength++) {
    layouts.push({
      ...change,
      grantLength,
      name: "delegate-length-" + grantLength,
      error: "InvalidInstructionData",
    });
  }
  for (const layout of [
    "none",
    "one",
    "unsigned",
    "readonly",
    "alias",
  ] as const)
    layouts.push({
      ...change,
      layout,
      grantLength: 48,
      name: "short-" + layout,
      error: layoutErrors[layout],
    });
  layouts.push({
    ...change,
    closed: true,
    grantLength: 8,
    name: "short-closed",
    error: 6005,
  });
  layouts.push({
    ...change,
    extraAccounts: 1,
    grantLength: 48,
    name: "short-extra",
    error: "InvalidInstructionData",
  });
}
const childCases: Case[] = [];
const returned = new Map<Address, [Uint8Array, Uint8Array]>();
const childClose = {
  operation: "closePosition",
  amount: 0n,
  positionCash: 0n,
  marginSeq: high - 1n,
  generation: high - 1n,
  replaceDelegate: true,
} as const;
if (attachmentOnly) {
  const variants: [string, Partial<Case>, ExpectedInstructionError?][] = [
    ["insert", {}],
    ["closed", { closed: true }, 6006],
    ["ineligible", { ineligible: true }, 6006],
    ["domain", { foreignDomain: true }, 6006],
    ["mode", { mode: 0 }, 6006],
    ["session", { session: true }, 6042],
    ["late", { marginSeq: high }, 6010],
    ["full", { count: 16 }, 6011],
    ["duplicate", { count: 15, target: 1 }, 6007],
  ];
  for (const extraAccounts of [1, 2, 17, 59])
    variants.push(
      ["extra-" + extraAccounts, { extraAccounts }, 6000],
      ["extra-mode-" + extraAccounts, { extraAccounts, mode: 0 }, 6006],
      [
        "extra-domain-" + extraAccounts,
        { extraAccounts, foreignDomain: true },
        6006,
      ],
      [
        "extra-session-" + extraAccounts,
        { extraAccounts, session: true },
        6000,
      ],
    );
  for (const layout of Object.keys(
    childLayoutErrors,
  ) as (keyof typeof childLayoutErrors)[]) {
    const error =
      layout === "childReadonly"
        ? undefined
        : layout === "childOwner"
          ? "IllegalOwner"
          : childLayoutErrors[layout];
    variants.push([layout, { layout }, error]);
  }
  for (const [name, change, error] of variants)
    for (const suffix of [0, 1])
      childCases.push({
        name: name + "-" + suffix,
        operation: "attach",
        count: 1,
        target: 0,
        mixed: true,
        amount: 0n,
        suffix,
        ...change,
        error,
      });
  for (const suffix of [2, 17, 255, 1024])
    childCases.push({
      name: "attach-tail-" + suffix,
      operation: "attach",
      amount: 0n,
      count: 15,
      target: 14,
      mixed: true,
      suffix,
    });
} else if (transferOnly) {
  // Account validation, then the amount, surplus keys, obligations and payment.
  const variants: [
    string,
    Partial<Case>,
    ExpectedInstructionError?,
    boolean?,
  ][] = [
    ["valid", {}],
    ["held", { held: 1n }, 6012],
    ["source-closed", { closed: true }, 6005, true],
    ["dest-closed", { destClosed: true }, 6008, true],
    ["domain", { foreignDomain: true }, 6008, true],
    ["cash", { cash: 0n }, 6009],
    ["late", { destSeq: high }, 6010],
    ["zero", { amount: 0n }, 6009],
  ];
  for (const extraAccounts of [1, 2, 17, 59]) {
    variants.push(
      ["extra-" + extraAccounts, { extraAccounts }, 6000],
      ["extra-held-" + extraAccounts, { extraAccounts, held: 1n }, 6000],
      [
        "extra-closed-" + extraAccounts,
        { extraAccounts, destClosed: true },
        6008,
        true,
      ],
    );
  }
  for (const layout of Object.keys(
    childLayoutErrors,
  ) as (keyof typeof childLayoutErrors)[])
    variants.push([layout, { layout }, childLayoutErrors[layout], true]);
  for (const [kind, change, error, accountFailure] of variants)
    for (const transferLength of [8, 15, 16, 17])
      childCases.push({
        operation: "transfer",
        amount: 1n,
        marginSeq: high - 1n,
        destSeq: high - 1n,
        replaceDelegate: true,
        ...change,
        name: [kind, transferLength].join("-"),
        transferLength,
        error:
          transferLength < 16 && !accountFailure
            ? "InvalidInstructionData"
            : error,
      });
  for (let transferLength = 9; transferLength < 15; transferLength++)
    childCases.push({
      operation: "transfer",
      amount: 1n,
      name: "short-" + transferLength,
      transferLength,
      error: "InvalidInstructionData",
    });
  // A recipient can have live risk. Its holds, session and all sixteen
  // slots must survive both credit and rollback of a late revision failure.
  for (const mode of [0, 1] as const)
    for (const late of [false, true])
      for (const suffix of [0, 1])
        childCases.push({
          name: ["occupied-destination", mode, late, suffix].join("-"),
          operation: "transfer",
          amount: 7n,
          mode,
          targetMode: 1,
          occupiedDestination: true,
          count: 16,
          clearSlots: true,
          destSeq: late ? high : high - 1n,
          suffix,
          error: late ? 6010 : undefined,
        });
  for (const suffix of [2, 17, 255, 1024])
    childCases.push({
      operation: "transfer",
      amount: 1n,
      name: "tail-" + suffix,
      suffix,
    });
} else if (movementArgs) {
  // Account validation precedes Borsh decoding. Only a decoded movement
  // can reach the extra-account, obligation, cash and revision checks.
  const variants: [string, Partial<Case>, ExpectedInstructionError?][] = [
    ["valid", {}],
    ["held", { childField: "q" }, 6012],
    ["reserve", { held: 2n }, 6012],
    ["mode", { mode: 1 }, 6006],
    ["extra", { extraAccounts: 1 }, 6000],
    ["cash", { cash: 0n }, 6009],
    ["limit", { marginSeq: high }, 6010],
    ["zero", { amount: 0n }, 6009],
  ];
  for (const [kind, change, error] of variants)
    for (let moveLength = 8; moveLength <= 18; moveLength++)
      for (const direction of moveLength < 17 ? [1] : [1, 2, 255]) {
        const malformed = moveLength < 17 || direction > 1;
        childCases.push({
          ...childClose,
          operation: "allocate",
          amount: 1n,
          ...change,
          name: [kind, moveLength, direction].join("-"),
          moveLength,
          direction,
          error:
            malformed && kind !== "mode" ? "InvalidInstructionData" : error,
        });
      }
} else if (childSuffix || childExtra) {
  const close = childClose;
  const variant = childSuffix ? { suffix: 1 } : { extraAccounts: 1 };
  childCases.push(
    { ...close, name: "child-layout-control", childStep: "check" },
    {
      ...close,
      ...variant,
      name: "child-layout-empty",
      ...(childSuffix ? { childStep: "save" as const } : { error: 6000 }),
    },
    {
      ...close,
      ...variant,
      name: "child-layout-funded",
      positionCash: 1n,
      error: childSuffix ? 6012 : 6000,
    },
  );
} else if (childLayouts) {
  for (const operation of ["closePosition", "allocate", "release"] as const) {
    const sample = {
      ...childClose,
      operation,
      amount: operation === "closePosition" ? 0n : 1n,
      positionCash: operation === "release" ? 1n : 0n,
    };
    for (const suffix of [0, 1]) {
      for (const layout of Object.keys(
        childLayoutErrors,
      ) as (keyof typeof childLayoutErrors)[])
        childCases.push({
          ...sample,
          name: [operation, layout, suffix].join("-"),
          layout,
          suffix,
          error: childLayoutErrors[layout],
        });
    }
    for (const extraAccounts of [1, 2, 17, 59]) {
      for (const suffix of [0, 1]) {
        const name = [operation, "extra", extraAccounts, suffix].join("-");
        childCases.push(
          { ...sample, name, extraAccounts, suffix, error: 6000 },
          {
            ...sample,
            name: name + "-mode",
            extraAccounts,
            suffix,
            mode: 1,
            error: 6006,
          },
          {
            ...sample,
            name: name + "-held",
            extraAccounts,
            suffix,
            childField: "q",
            error: 6000,
          },
        );
      }
    }
    for (const suffix of [0, 1, 9, 41, 256])
      childCases.push({
        ...sample,
        name: [operation, "trailing", suffix].join("-"),
        suffix,
        childStep: operation === "closePosition" ? "check" : undefined,
      });
  }
} else if (childOnly) {
  const close = childClose;
  for (const children of [1, 2, 65535]) {
    const state = { ...close, children, id: children };
    childCases.push(
      { ...state, name: "child-close-" + children, childStep: "save" },
      {
        ...state,
        name: "child-retry-" + children,
        childStep: "reuse",
        error: 6005,
      },
      {
        ...state,
        name: "child-fund-" + children,
        childStep: "reuse",
        operation: "allocate",
        amount: 1n,
        error: 6005,
      },
    );
  }
  for (const childField of obligations)
    childCases.push({
      ...close,
      name: "child-held-" + childField,
      childField,
      marginSeq: high,
      generation: high,
      error: 6012,
    });
  childCases.push(
    { ...close, name: "child-zero-count", children: 0, error: 6010 },
    { ...close, name: "child-parent-limit", marginSeq: high, error: 6010 },
    { ...close, name: "child-generation-limit", generation: high, error: 6010 },
    {
      ...close,
      name: "child-both-limits",
      marginSeq: high,
      generation: high,
      error: 6010,
    },
    {
      ...close,
      name: "child-inactive",
      closed: true,
      positionCash: 1n,
      error: 6006,
    },
    { ...close, name: "child-parent-mode", mode: 1, error: 6006 },
    { ...close, name: "child-parent-kind", maker: true, error: 6006 },
    {
      ...close,
      name: "child-cash",
      positionCash: 1n,
      children: 0,
      error: 6012,
    },
    { ...close, name: "child-credit", positionClaim: 1n, error: 6012 },
    { ...close, name: "child-debt", positionClaim: -1n, error: 6012 },
  );
}
const cashLayouts = process.argv[5] === "--cash-layouts";
const cashCases: Case[] = [];
if (cashLayouts) {
  assert(cashElf, "The cash replay needs the cash ELF");
  for (const withdraw of [false, true]) {
    const add = (
      suffix: string,
      terms: Partial<Case>,
      error?: ExpectedInstructionError,
    ) =>
      cashCases.push({
        name: [withdraw ? "withdraw" : "deposit", "layout", suffix].join("-"),
        withdraw,
        amount: 1n,
        error,
        ...terms,
      });
    for (const length of [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 48, 1040])
      add(
        "bytes-" + length,
        length < 16 ? { transferLength: length } : { suffix: length - 16 },
        length < 16 ? "InvalidInstructionData" : undefined,
      );
    for (let count = 0; count < 9; count++)
      for (const length of [8, 16, 17])
        add(
          ["missing", count, length].join("-"),
          { cashCount: count, transferLength: length },
          "NotEnoughAccountKeys",
        );
    for (const extraAccounts of [1, 2, 17, 50])
      for (const length of [15, 16, 17])
        add(
          ["extra", extraAccounts, length].join("-"),
          { extraAccounts, transferLength: length },
          length < 16 ? "InvalidInstructionData" : 6000,
        );
    for (const repeat of [1, 2, 3, 6, 7, 8])
      for (const length of [15, 16, 17])
        add(
          ["repeat", repeat, length].join("-"),
          { repeat, transferLength: length },
          length < 16
            ? "InvalidInstructionData"
            : [2, 3, 6, 7].includes(repeat)
              ? 2040
              : 6000,
        );
    // The signed v1 account list counts slots, even when keys repeat.
    for (const repeatCount of [64, 65, 246])
      for (const repeat of [1, 2])
        add(
          ["tail", repeatCount, repeat].join("-"),
          { repeatCount, repeat },
          repeat === 2 ? 2040 : 6000,
        );
    add("closed-short", { closed: true, transferLength: 8 }, 6005);
    add("closed-duplicate", { closed: true, repeat: 3 }, 6005);
    if (withdraw) {
      add("active-duplicate", { session: true, repeat: 7 }, 6042);
      for (const count of [1, 2]) {
        for (let repeat = 0; repeat < 12; repeat++) {
          const contextExtra = repeat < 9 && ![2, 3, 6, 7].includes(repeat);
          add(
            ["occupied", count, "repeat", repeat].join("-"),
            { count, repeat, rolledBack: contextExtra ? count : 0 },
            contextExtra ? 6028 : repeat < 9 ? 2040 : 6008,
          );
        }
        // Move each single surplus read-only prefix key across the tail.
        // The cases above already cover the gap after the last witness.
        for (const repeat of [0, 1, 4, 5, 8]) {
          for (let insertAt = 9; insertAt < 9 + 3 * count; insertAt++) {
            add(
              ["occupied", count, "insert", repeat, insertAt].join("-"),
              { count, repeat, insertAt, rolledBack: count },
              6028,
            );
          }
        }
        // Each active position contributes three distinct witnesses.
        for (const repeatCount of [2, 58, 59, 62, 65]) {
          add(
            ["occupied", count, "tail", repeatCount].join("-"),
            { count, repeat: 1, repeatCount },
            3 * count + repeatCount > 64 ? 6011 : 6008,
          );
        }
      }
      add("cross-duplicate", { count: 2, repeat: 7 }, 2040);
      add("occupied", { count: 2, suffix: 1 });
      add("session", { session: true, suffix: 32 }, 6042);
    } else add("session", { occupied: true, session: true, suffix: 32 });
  }
}
const cases = cashLayouts
  ? cashCases
  : childOnly
    ? childCases
    : layoutsOnly
      ? layouts
      : countsOnly
        ? counts
        : retirementsOnly
          ? retirements
          : pairsOnly
            ? pairs
            : baseline;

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
      const q = t.widePortfolio
        ? market === 0
          ? 1000000n
          : -1000000n
        : t.mixed
          ? BigInt((market % 3) - 1)
          : 0n;
      return {
        market: t.operation === "attach" ? market * 2 + 1 : market,
        q,
        basis: q * 100n * unit,
        checkpoint: 0n,
        trading: t.widePortfolio
          ? market === 0
            ? -20000000n * unit - 1n
            : 0n
          : t.clearSlots
            ? 0n
            : t.fractional
              ? (-(market === 0 ? 4n : 5n) * unit) / 10n
              : t.mixed && market % 4 === 0
                ? unit
                : -unit,
        funding: t.mixed ? unit / 8n : 0n,
        generation: retirementsOnly
          ? high - BigInt(market)
          : t.operation === "attach"
            ? BigInt(market + 2)
            : 1n,
        reservations: t.operation === "attach" && t.mixed ? BigInt(market) : 0n,
        openOrders:
          t.operation === "attach" && t.mixed
            ? market % 4
            : Number(!!t.lastOrder && market === 15),
      };
    },
  );
  if (t.finalObligation) {
    assert.equal(slots.length, 16);
    const field = t.finalObligation;
    const index = t.obligationIndex ?? 15;
    if (field === "openOrders") slots[index].openOrders = 1;
    else slots[index][field] = 1n;
  }
  const debts = slots.map((x) => {
    const realized = x.trading + x.funding - x.q * (t.mixed ? unit / 4n : 0n);
    return realized < 0n ? -realized : 0n;
  });
  const debit = t.withdraw
    ? (debts.reduce((a, b) => a + b, 0n) + unit - 1n) / unit
    : 0n;
  const [destination, destBump] = await pda(
    "margin",
    getAddressEncoder().encode(owner.address),
    getU32Encoder().encode(id + 1),
  );
  const [position, positionBump] = await pda(
    "iso",
    getAddressEncoder().encode(margin),
    getU32Encoder().encode(3),
    getU16Encoder().encode(1),
  );
  const isolated =
    t.operation === "allocate" ||
    t.operation === "release" ||
    t.operation === "closePosition";
  // The encoder ends at the session. An insertion must preserve all unused tail bytes.
  const existingDelegate = t.replaceDelegate || t.flags === 0;
  const marginBytes = Buffer.alloc(
    1698,
    t.operation === "attach" || retirementsOnly || childOnly ? 0xa5 : 0,
  );
  marginBytes.set(
    c.getMarginEncoder().encode({
      version: 7,
      bump: mb,
      domain,
      owner: owner.address,
      id,
      mode: t.mode ?? (isolated ? 0 : 1),
      kind: Number(!!t.maker),
      homeShard: 0,
      closed: Number(!!t.closed),
      reserved: t.held ?? 0n,
      children: t.children ?? (isolated ? 1 : 0),
      cash,
      sequence: marginSeq,
      delegate: key(existingDelegate ? 41 : 0),
      delegateExpiry: existingDelegate ? BigInt(now + 1) : 0n,
      delegateFlags: existingDelegate ? 1 : 0,
      slots,
      liquidationSession: t.session ? 1n : 0n,
    }),
  );
  if (t.carryRetirement === "read") {
    const closed = closedAccounts.get(margin);
    assert(closed);
    marginBytes.set(closed);
  }
  put(margin, marginBytes);
  if (t.operation === "transfer") {
    const dest = Buffer.alloc(1698);
    dest.set(
      c.getMarginEncoder().encode({
        ...c.getMarginDecoder().decode(marginBytes),
        bump: destBump,
        mode: t.targetMode ?? t.mode ?? 1,
        closed: Number(!!t.destClosed),
        domain: t.foreignDomain ? key(21) : domain,
        id: id + 1,
        cash: t.destCash ?? 4n,
        sequence: t.destSeq ?? 10n,
        reserved: t.occupiedDestination ? 3n : 0n,
        ...(t.occupiedDestination
          ? {
              liquidationSession: 9n,
              slots: slots.map((slot, i) => ({
                ...slot,
                q: i % 2 === 0 ? 1n : -1n,
                basis: i % 2 === 0 ? 100n * unit : -100n * unit,
                trading: BigInt(i) - 7n,
                funding: -BigInt(i),
                generation: BigInt(i) + 1n,
                reservations: i === 15 ? 3n : 0n,
                openOrders: i === 15 ? 1 : 0,
              })),
            }
          : {}),
      }),
    );
    put(destination, dest);
  }
  if (isolated)
    put(
      position,
      c.getIsolatedEncoder().encode({
        version: 7,
        bump: positionBump,
        margin,
        subId: 1,
        closed: 0,
        cash: t.positionCash ?? 0n,
        core: {
          market: 3,
          q: t.childField === "q" ? -1n : 0n,
          basis: t.childField === "basis" ? 1n : 0n,
          checkpoint: t.childField === "checkpoint" ? -1n : 0n,
          trading: t.childField === "trading" ? 1n : (t.positionClaim ?? 0n),
          funding: t.childField === "funding" ? -1n : 0n,
          generation: t.generation ?? 1n,
          reservations: t.childField === "reservations" ? 1n : 0n,
          openOrders: Number(t.childField === "openOrders"),
        },
        fundedRemainder: 0n,
      }),
    );
  if (t.childStep === "reuse") {
    const pair = returned.get(position);
    assert(pair);
    put(margin, pair[0]);
    put(position, pair[1]);
  }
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
      c.getMarketStateEncoder().encode({
        version: 7,
        bump: r.stateBump,
        market: r.market,
        revision: 1n,
        status: 2,
      }),
    );
    put(
      r.risk,
      c.getMarketRiskEntryEncoder().encode({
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
        price: t.widePortfolio ? 100000001n : 100000000n,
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
      c.getSettlementShardEncoder().encode({
        version: 7,
        bump: r.bump,
        domain,
        market: r.id,
        shard: 0,
        poolSubatoms:
          t.poolOverflow && r.id === rows.length - 1 ? (1n << 128n) - 1n : 0n,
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
  const cashIx = t.withdraw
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
    : t.fault === "extra"
      ? withWithdrawalAccounts(c.getDepositInstruction(input), [], [key(68)])
      : c.getDepositInstruction(input);
  const target = t.target ?? 0;
  const [market, marketBump] = await pda(
    "market",
    getU32Encoder().encode(target),
  );
  if (t.operation === "attach")
    put(
      market,
      c.getMarketEncoder().encode({
        version: 7,
        bump: marketBump,
        domain: t.foreignDomain ? key(23) : domain,
        id: target,
        crossEligible: Number(!t.ineligible),
        riskFeed: key(45),
        initialBps: 1000,
        maintenanceBps: 500,
      }),
    );
  const ownerIx = { owner: signedOwner, margin, position };
  const core = (() => {
    switch (t.operation) {
      case "attach":
        return c.getAttachCrossMarketInstruction({ ...ownerIx, market });
      case "transfer":
        return c.getTransferInternalCashInstruction({
          owner: signedOwner,
          source: margin,
          destination,
          amount: t.amount,
        });
      case "allocate":
      case "release":
        return c.getMoveIsolatedCashInstruction({
          ...ownerIx,
          amount: t.amount,
          toPosition: t.operation === "allocate",
        });
      case "closeMargin":
        return c.getCloseEmptyMarginInstruction(ownerIx);
      case "closePosition":
        return c.getCloseIsolatedPositionInstruction(ownerIx);
      case "delegate":
        return c.getSetDelegateInstruction({
          owner: signedOwner,
          margin,
          key: key(t.delegateKey ?? (t.flags === 0 ? 0 : 42)),
          flags: t.flags!,
          expiry: t.expiry ?? (t.flags === 0 ? 0n : BigInt(now + 1)),
        });
      default:
        if (t.reverseExtras) {
          const accounts = cashIx.accounts!;
          return {
            ...cashIx,
            accounts: [...accounts.slice(0, 9), ...accounts.slice(9).reverse()],
          };
        }
        return cashIx;
    }
  })();
  const payload =
    t.transferLength !== undefined
      ? {
          ...core,
          data: Uint8Array.from([...core.data!, 0]).slice(0, t.transferLength),
        }
      : t.moveLength !== undefined
        ? {
            ...core,
            data: Uint8Array.from([
              ...core.data!.slice(0, 16),
              t.direction!,
              0,
            ]).slice(0, t.moveLength),
          }
        : t.suffix
          ? {
              ...core,
              data: Uint8Array.from([
                ...core.data!,
                ...new Uint8Array(t.suffix).fill(t.suffix === 1 ? 0 : 0xa5),
              ]),
            }
          : t.grantLength
            ? { ...core, data: core.data!.slice(0, t.grantLength) }
            : core;
  const expanded = t.extraAccounts
    ? {
        ...payload,
        accounts: [
          ...payload.accounts!,
          ...Array.from({ length: t.extraAccounts }, (_, i) => ({
            address: key(120 + i),
            role: 0 as const,
          })),
        ],
      }
    : payload;
  const ix = (() => {
    if (t.cashCount !== undefined)
      return { ...expanded, accounts: expanded.accounts!.slice(0, t.cashCount) };
    if (t.repeat !== undefined) {
      const accounts = expanded.accounts!;
      const at = t.insertAt ?? accounts.length;
      return {
        ...expanded,
        accounts: [
          ...accounts.slice(0, at),
          ...Array.from({ length: (t.repeatCount ?? 1) - 1 }, () => accounts[1]),
          accounts[t.repeat],
          ...accounts.slice(at),
        ],
      };
    }
    if (!t.layout) return expanded;
    const [o, m, ip] = payload.accounts!;
    const tail = childOnly ? [ip] : [];
    const accounts = (() => {
      switch (t.layout) {
        case "none":
          return [];
        case "one":
          return [o];
        case "two":
          return [o, m];
        case "childOwner":
          return [o, m, { address: o.address, role: 1 as const }];
        case "childMargin":
          return [o, m, m];
        case "childAccount":
          return [o, m, { address: wallet, role: 1 as const }];
        case "childRecord":
          return [o, m, { address: domain, role: 1 as const }];
        case "childReadonly":
          return [o, m, { address: ip.address, role: 0 as const }];
        case "unsigned":
          return [{ address: owner.address, role: 0 as const }, m, ...tail];
        case "readonly":
          return [o, { address: margin, role: 0 as const }, ...tail];
        case "alias":
          return [o, { address: owner.address, role: 1 as const }, ...tail];
        case "account":
          return [o, { address: wallet, role: 1 as const }, ...tail];
        case "record":
          return [o, { address: domain, role: 1 as const }, ...tail];
        case "authority":
          return [{ address: payer.address, role: 2 as const }, m, ...tail];
      }
    })();
    return { ...payload, accounts };
  })();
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
    t.cashCount === 0 || t.layout === "none" || t.layout === "unsigned" || t.layout === "authority"
      ? []
      : [owner],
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
    target,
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
      [destBump, bytes(destination)],
      [positionBump, bytes(position)],
      [marketBump, bytes(market)],
    ],
  };
  const selected = t.operation ? ownerElf : cashElf;
  const compiled = selected
    ? new LiteSVM().withSigverify(true).withBlockhashCheck(true)
    : undefined;
  if (compiled) {
    compiled.addProgram(program, selected!);
    compiled.setClock(clock);
    assert.equal(compiled.latestBlockhash(), svm.latestBlockhash());
    for (const address of keys) {
      if (address === program) continue;
      const a = svm.getAccount(address);
      // The vault signer can be a PDA with no funded account. Preserve absence.
      if (a.exists && address !== token) compiled.setAccount(a);
      assert.deepEqual(compiled.getAccount(address), a, t.name);
    }
  }
  const beforeMargin = svm.getAccount(margin);
  const beforeOwner = svm.getAccount(owner.address);
  const sibling = transferOnly
    ? destination
    : attachmentOnly
      ? market
      : position;
  const beforeChild = childOnly ? svm.getAccount(sibling) : undefined;
  const out = svm.sendTransaction(tx);
  const meta = out instanceof FailedTransactionMetadata ? out.meta() : out;
  const error =
    out instanceof FailedTransactionMetadata ? svmInstructionError(out) : null;
  assert.deepEqual(
    error,
    typeof t.error === "number" ? { Custom: t.error } : (t.error ?? null),
    t.name,
  );
  const post = instructionAccountIndices.map((i) => {
    const a = svm.getAccount(keys[i]);
    return a.exists ? Array.from(a.data) : [];
  });
  const transfers = (receipt: typeof meta) =>
    receipt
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
  const calls = transfers(meta);
  const events = meta
    .logs()
    .filter((x) => x.startsWith("Program data: "))
    .map((x) => Array.from(Buffer.from(x.slice(14), "base64")));
  let leanCu = 0;
  if (compiled) {
    const result = compiled.sendTransaction(
      getTransactionDecoder().decode(wire),
    );
    const failed = result instanceof FailedTransactionMetadata;
    const receipt = failed ? result.meta() : result;
    assert.deepEqual(
      failed ? svmInstructionError(result) : null,
      error,
      t.name + " " + receipt.logs().join(" "),
    );
    assert.deepEqual(
      transfers(receipt),
      calls,
      t.name + " ordered inner calls",
    );
    if (t.operation) assert.equal(calls.length, 0);
    assert.deepEqual(
      receipt.logs().filter((x) => x.startsWith("Program data: ")),
      meta.logs().filter((x) => x.startsWith("Program data: ")),
      t.name,
    );
    for (const address of keys)
      if (address !== program)
        assert.deepEqual(
          compiled.getAccount(address),
          svm.getAccount(address),
          t.name + " " + address,
        );
    leanCu = Number(receipt.computeUnitsConsumed());
    assert(leanCu > 0 && leanCu <= 1_400_000);
  }
  const cu = Number(meta.computeUnitsConsumed());
  assert(cu > 0 && cu <= 1_400_000);
  if (attachmentOnly) {
    assert(beforeMargin.exists && beforeChild?.exists);
    assert.deepEqual(svm.getAccount(owner.address), beforeOwner, t.name);
    assert.deepEqual(svm.getAccount(market), beforeChild, t.name);
    if (error) assert.deepEqual(svm.getAccount(margin), beforeMargin, t.name);
  } else if (childOnly) {
    assert(beforeMargin.exists && beforeChild?.exists);
    assert.deepEqual(svm.getAccount(owner.address), beforeOwner, t.name);
    const parent = Buffer.from(beforeMargin.data),
      child = Buffer.from(beforeChild.data);
    if (!error && transferOnly) {
      for (const image of [parent, child])
        image.writeBigUInt64LE(image.readBigUInt64LE(101) + 1n, 101);
      parent.writeBigUInt64LE(parent.readBigUInt64LE(83) - t.amount, 83);
      child.writeBigUInt64LE(child.readBigUInt64LE(83) + t.amount, 83);
    } else if (
      !error &&
      (t.operation === "allocate" || t.operation === "release")
    ) {
      const delta = t.operation === "allocate" ? t.amount : -t.amount;
      parent.writeBigUInt64LE(parent.readBigUInt64LE(83) - delta, 83);
      parent.writeBigUInt64LE(parent.readBigUInt64LE(101) + 1n, 101);
      child.writeBigUInt64LE(child.readBigUInt64LE(45) + delta, 45);
    } else if (t.childStep === "save" || t.childStep === "check") {
      assert(!error && !returned.has(position));
      parent.writeUInt16LE(parent.readUInt16LE(99) - 1, 99);
      parent.writeBigUInt64LE(parent.readBigUInt64LE(101) + 1n, 101);
      child[44] = 1;
      child.writeBigUInt64LE(child.readBigUInt64LE(129) + 1n, 129);
      if (t.childStep === "save")
        returned.set(position, [
          Uint8Array.from(post[1]),
          Uint8Array.from(post[2]),
        ]);
    }
    assert.deepEqual(
      svm.getAccount(margin),
      { ...beforeMargin, data: Uint8Array.from(parent) },
      t.name,
    );
    assert.deepEqual(
      svm.getAccount(sibling),
      { ...beforeChild, data: Uint8Array.from(child) },
      t.name,
    );
  }
  if (retirementsOnly || countsOnly || layoutsOnly) {
    assert.deepEqual(svm.getAccount(owner.address), beforeOwner, t.name);
    assert(beforeMargin.exists);
    const image = Buffer.from(beforeMargin.data);
    if (
      t.carryRetirement === "save" ||
      (t.operation === "delegate" && !error)
    ) {
      if (t.operation === "closeMargin") image[82] = 1;
      else image.set(instructionData.slice(8, 49), 109);
      image.writeBigUInt64LE(marginSeq + 1n, 101);
    }
    if (t.carryRetirement === "save") {
      assert(!closedAccounts.has(margin));
      closedAccounts.set(margin, Uint8Array.from(post[1]));
    }
    assert.deepEqual(
      svm.getAccount(margin),
      { ...beforeMargin, data: Uint8Array.from(image) },
      t.name,
    );
  }
  if (t.error !== undefined) {
    assert.deepEqual(
      post,
      accounts.map((a) => a.data),
      t.name,
    );
    assert.equal(events.length, t.rolledBack ?? 0, t.name);
  } else if (t.operation) {
    const after = c.getMarginDecoder().decode(Buffer.from(post[1]));
    assert.equal(after.sequence, marginSeq + 1n);
    assert.equal(calls.length, 0);
    const moved = ["transfer", "allocate", "release"].includes(t.operation);
    assert.equal(events.length, Number(moved));
    if (moved)
      assert.equal(
        after.cash,
        cash + (t.operation === "release" ? t.amount : -t.amount),
      );
    if (t.operation === "attach") {
      assert.equal(after.liquidationSession, 0n);
      const expected = [
        ...slots,
        {
          market: target,
          q: 0n,
          basis: 0n,
          checkpoint: 0n,
          trading: 0n,
          funding: 0n,
          generation: 1n,
          reservations: 0n,
          openOrders: 0,
        },
      ].sort((a, b) => a.market - b.market);
      assert.deepEqual(after.slots, expected, t.name);
    }
    if (t.operation === "transfer") {
      const dest = c.getMarginDecoder().decode(Buffer.from(post[2]));
      assert.equal(dest.cash, (t.destCash ?? 4n) + t.amount);
      assert.equal(dest.sequence, (t.destSeq ?? 10n) + 1n);
      assert.equal(after.cash + dest.cash, cash + (t.destCash ?? 4n));
    }
    if (isolated) {
      const child = c.getIsolatedDecoder().decode(Buffer.from(post[2]));
      assert.equal(after.cash + child.cash, cash + (t.positionCash ?? 0n));
    }
    if (t.operation === "closeMargin") assert.equal(after.closed, 1);
    if (t.operation === "closePosition") {
      const ip = c.getIsolatedDecoder().decode(Buffer.from(post[2]));
      assert.deepEqual(
        [ip.closed, ip.core.generation, after.children],
        [1, (t.generation ?? 1n) + 1n, (t.children ?? 1) - 1],
      );
    }
    if (t.operation === "delegate") {
      assert.equal(after.delegateFlags, t.flags);
      assert.equal(after.delegate, key(t.flags === 0 ? 0 : 42));
      assert.equal(
        after.delegateExpiry,
        t.flags === 0 ? 0n : (t.expiry ?? BigInt(now + 1)),
      );
    }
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
    attempted: events,
    report: { accepted: !error, post, calls, events: error ? [] : events },
    cu,
    leanCu,
    size: wire.length,
    keys: keys.length,
    error: t.error,
  };
}

const results = [];
for (const t of cases) results.push(await compare(t));
assert.equal(new Set(results.map((r) => r.name)).size, cases.length);
assert.equal(
  results.filter((r) => r.leanCu > 0).length,
  cases.filter((t) => (t.operation ? !!ownerElf : !!cashElf)).length,
);
const ownerResults = results.filter(
  (r) => !cashLayouts && (countsOnly || childOnly || r.bank.accounts.length <= 3),
);
assert.equal(ownerResults.length, cases.filter((t) => t.operation).length);
const reference = execFileSync("python3", ["-B", "tests/reference/owner.py"], {
  input: ownerResults.map((r) => JSON.stringify(r.bank) + "\n").join(""),
  encoding: "utf8",
  maxBuffer: 24 * 1024 * 1024,
})
  .trim()
  .split("\n")
  .filter((line) => line.length > 0)
  .map((line) => JSON.parse(line));
assert.equal(reference.length, ownerResults.length);
for (const [i, r] of ownerResults.entries()) {
  assert.deepEqual(
    reference[i],
    { error: r.error ?? null, events: r.report.events, post: r.report.post },
    r.name + " independent owner ledger",
  );
  assert.equal(r.report.calls.length, 0);
}
const external = results.filter(
  (r) => cashLayouts || (!countsOnly && !childOnly && r.bank.accounts.length >= 9),
);
assert.equal(external.length + ownerResults.length, results.length);
if (cashLayouts) {
  assert.equal(results.length, 238);
  assert.equal(results.filter((r) => !r.error).length, 10);
  assert(results.every((r) => r.leanCu > 0));
} else if (attachmentOnly) {
  assert.equal(results.length, (9 + 4 * 4 + 14) * 2 + 4);
  assert.equal(results.filter((r) => !r.error).length, 8);
  assert(results.every((r) => r.leanCu > 0));
} else if (transferOnly) {
  assert.equal(results.length, (8 + 4 * 3 + 14) * 4 + 6 + 4 + 8);
  assert.equal(results.filter((r) => !r.error).length, 10);
  assert(results.every((r) => r.leanCu > 0));
} else if (movementArgs) {
  assert.equal(results.length, 8 * (9 + 2 * 3));
  assert.equal(results.filter((r) => !r.error).length, 2);
  assert(results.every((r) => r.leanCu > 0));
} else if (childSuffix || childExtra) {
  assert.equal(results.length, 3);
  assert.equal(returned.size, childSuffix ? 1 : 0);
  assert(results.every((r) => r.leanCu > 0));
} else if (childLayouts) {
  assert.equal(results.length, 3 * (14 * 2 + 4 * 2 * 3 + 5));
  assert.equal(results.filter((r) => !r.error).length, 15);
  assert(results.every((r) => r.leanCu > 0));
} else if (childOnly) {
  assert.equal(results.length, 26);
  assert.equal(returned.size, 3);
  assert(results.every((r) => r.bank.accounts.length === 3 && r.leanCu > 0));
} else if (layoutsOnly) {
  assert.equal(results.length, 80);
  assert(results.every((r) => r.error !== undefined && r.leanCu > 0));
} else if (countsOnly) {
  assert.equal(results.length, 32);
  assert(results.every((r) => r.bank.accounts.length > 2 && r.leanCu > 0));
} else if (pairsOnly) {
  if (retirementsOnly) {
    assert.equal(closedAccounts.size, 17 + 4);
    assert.equal(results.length, 17 * 3 + 16 * 7 + 4 * 4);
  } else assert.equal(results.length, 17);
  assert.equal(external.length, 0);
  assert(results.every((r) => r.bank.accounts.length === 2 && r.leanCu > 0));
}
const cashReference = execFileSync(
  "python3",
  ["-B", "tests/reference/cash_receipts.py"],
  {
    input: external.map((r) => JSON.stringify(r.bank) + "\n").join(""),
    encoding: "utf8",
    maxBuffer: 24 * 1024 * 1024,
  },
)
  .trim()
  .split("\n")
  .filter((line) => line.length > 0)
  .map((line) => JSON.parse(line));
assert.equal(cashReference.length, external.length);
for (const [i, r] of external.entries()) {
  assert.deepEqual(
    cashReference[i],
    {
      error: r.error ?? null,
      attempted: r.attempted,
      calls: r.report.calls,
      post: r.report.post,
    },
    r.name + " independent cash ledger",
  );
}
const lean = execFileSync(
  "lake",
  ["env", "lean", "-DwarningAsError=true", "--run", "audit/CashBank.lean"],
  {
    cwd: "onchain-lean",
    input: results.map((x) => JSON.stringify(x.bank) + "\n").join(""),
    encoding: "utf8",
    maxBuffer: 24 * 1024 * 1024,
  },
);
const reports = lean
  .trim()
  .split("\n")
  .map((x) => JSON.parse(x));
assert.equal(reports.length, results.length);
for (const [i, r] of results.entries()) {
  if (!cashLayouts && (countsOnly || childOnly || r.bank.accounts.length <= 3))
    assert.deepEqual(reports[i].error, r.error ?? null, r.name + " reason");
  for (const k of ["accepted", "events", "calls", "post"] as const)
    assert.deepEqual(reports[i][k], r.report[k], r.name + " " + k);
  console.log(
    r.name,
    r.error ?? "commit",
    r.report.calls.length,
    r.cu,
    r.size,
    r.keys,
    r.leanCu,
    Buffer.from(r.bank.ix.slice(0, 8)).toString("hex"),
  );
}
