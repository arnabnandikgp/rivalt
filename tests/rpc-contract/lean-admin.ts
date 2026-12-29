/** Match signed schema-7 creation and governance transactions against the Lean host model. */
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
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import {
  getMintEncoder,
  TOKEN_PROGRAM_ADDRESS as token,
} from "@solana-program/token";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import * as oracleSdk from "@rivalt/sdk/v03-test-oracle";
import * as c from "@rivalt/sdk/unified";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { fundLocalWallet } from "./local-sol.js";
import { svmInstructionError } from "./instruction-errors.js";

const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const elf = readFileSync(process.argv[2]);
const hash = createHash("sha256").update(elf).digest("hex");
assert(
  readFileSync("onchain-lean/pilots/rust.sha256", "utf8")
    .split("\n")
    .includes(hash + "  rivalt_v03_clearing.so"),
);
const releaseLayouts = process.argv[4] === "--release-layouts";
if (releaseLayouts) assert.equal(process.argv.length, 5);
const creationLayouts = process.argv[4] === "--creation-layouts";
if (creationLayouts) assert.equal(process.argv.length, 5);
const registryLayouts = process.argv[4] === "--registry-layouts";
if (registryLayouts) assert.equal(process.argv.length, 5);
const samplesOnly = process.argv[4] === "--samples";
const fundingCodesOnly = process.argv[4] === "--funding-codes";
const fundingLayouts = process.argv[4] === "--funding-layouts";
const fundOnly = samplesOnly || fundingCodesOnly || fundingLayouts;
if (fundOnly) assert.equal(process.argv.length, 5);
const closingOnly = process.argv[4] === "--closing";
const epochsOnly = process.argv[4] === "--epochs";
const observeAndFund = closingOnly || epochsOnly;
if (observeAndFund) assert.equal(process.argv.length, 6);
const setupLayouts = process.argv[4] === "--setup-layouts";
const refreshLayouts = process.argv[4] === "--refresh-layouts";
const refreshOnly = refreshLayouts || process.argv[4] === "--refresh";
const observationOnly = refreshOnly || setupLayouts;
if (observationOnly) assert.equal(process.argv.length, 5);
const refreshSelectors = ["60ffdabee3fd6908", "1699f1d81ee293cc"];
const activationLayouts = process.argv[4] === "--activation-layouts";
const activationOnly = activationLayouts || process.argv[4] === "--activation";
if (activationOnly) assert.equal(process.argv.length, 5);
const prefixesOnly = process.argv[4] === "--governance-prefixes";
const layoutsOnly = process.argv[4] === "--governance-layouts";
const governanceOnly = layoutsOnly || prefixesOnly || process.argv[4] === "--governance";
if (governanceOnly) assert.equal(process.argv.length, 5);
const revisionsOnly = process.argv[4] === "--revisions";
if (revisionsOnly) assert.equal(process.argv.length, 7);
const programs = [
  {
    name: "govern",
    path: process.argv[3],
    selectors: [
      "24dfa262a8d14b97",
      "65af536bc88d9bb6",
      "ebfcbdc876c905fc",
      "52fb1f7b0b95c69f",
    ],
  },
  {
    name: "create",
    path: creationLayouts ? process.argv[3] : process.argv[4],
    selectors: [
      "bce9fc6a8692ca5b",
      "3e53a233424b7ed5",
      "139b4868a4c00344",
      "c8835be709c96e94",
      "daea800f5221ecfd",
      "015355470d7b2254",
      "a15d0335be714320",
      "7cb765f73feadba5",
    ],
  },
  {
    name: "register",
    path: registryLayouts ? process.argv[3] : process.argv[5],
    selectors: [
      "f5b8784430c77741",
      "36b02d100e3584ff",
      "14614aa15afa7ac6",
      "c217620465e82803",
      "e701e4e0e5d4ac02",
      "4f03e6fc9db49dbd",
    ],
  },
  {
    name: "observe",
    path:
      observationOnly || observeAndFund
        ? process.argv[3]
        : revisionsOnly
          ? process.argv[5]
          : process.argv[6],
    selectors: ["3904a8751c647bec", "f211ec4865fe2de8", ...refreshSelectors],
  },
  {
    name: "activate",
    path: activationOnly
      ? process.argv[3]
      : revisionsOnly
        ? process.argv[6]
        : process.argv[7],
    selectors: ["aac28c7b7be48218"],
  },
  {
    name: "fund",
    path: fundOnly
      ? process.argv[3]
      : observeAndFund
        ? process.argv[5]
        : process.argv[8],
    selectors: ["c892b17019654b2d", "8151b8bf3ae0955a"],
  },
  {
    name: "release",
    path: releaseLayouts ? process.argv[3] : process.argv[9],
    selectors: ["f96b4c0e25a8a165"],
  },
] as const;
type BankName = (typeof programs)[number]["name"];
const routes = new Map<string, BankName>();
const binaries = new Map<BankName, Buffer>();
for (const { name, path, selectors } of programs) {
  for (const selector of selectors) {
    assert(!routes.has(selector), "duplicate Lean selector " + selector);
    routes.set(selector, name);
  }
  if (releaseLayouts && name !== "release") continue;
  if (creationLayouts && name !== "create") continue;
  if (registryLayouts && name !== "register") continue;
  if (fundOnly && name !== "fund") continue;
  if (observeAndFund && name !== "observe" && name !== "fund") continue;
  if (observationOnly && name !== "observe") continue;
  if (activationOnly && name !== "activate") continue;
  if (governanceOnly && name !== "govern") continue;
  if (revisionsOnly && !["govern", "observe", "activate"].includes(name))
    continue;
  if (!path) continue;
  const binary = readFileSync(path);
  assert.equal(
    readFileSync("onchain-lean/program/" + name + ".sha256", "utf8").trim(),
    createHash("sha256").update(binary).digest("hex") + "  " + name + ".so",
  );
  binaries.set(name, binary);
}
if (releaseLayouts) assert(binaries.has("release"));
if (creationLayouts) assert(binaries.has("create"));
if (registryLayouts) assert(binaries.has("register"));
if (fundOnly) assert(binaries.has("fund"));
if (observeAndFund) assert.equal(binaries.size, 2);
if (observationOnly) assert(binaries.has("observe"));
if (activationOnly) assert(binaries.has("activate"));
if (governanceOnly) assert(binaries.has("govern"));
if (revisionsOnly) assert.equal(binaries.size, 3);
const bytes = (k: Address) => Array.from(getAddressEncoder().encode(k));
const key = (n: number) =>
  getAddressDecoder().decode(new Uint8Array(32).fill(n));
const u16 = (n: number) => getU16Encoder().encode(n);
const u32 = (n: number) => getU32Encoder().encode(n);
type Seed = ReadonlyUint8Array | string;
const pdas: { seeds: number[][]; address: number[]; bump: number }[] = [];
async function pda(...seeds: Seed[]) {
  const [address, bump] = await getProgramDerivedAddress({
    programAddress: program,
    seeds,
  });
  pdas.push({
    seeds: seeds.map((s) =>
      Array.from(typeof s === "string" ? Buffer.from(s) : s),
    ),
    address: bytes(address),
    bump,
  });
  return [address, bump] as const;
}
const payer = await Keypair.fromSeed(new Uint8Array(32).fill(105));
const gov = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
);
const other = await Keypair.fromSeed(new Uint8Array(32).fill(106));
const governance = createNoopSigner(gov.address);
assert.equal(
  governance.address,
  "BKAB7hYwPHfRpY9VbMnygeiKTeM7EhLEZYiufujUgRsJ",
);
const mint = key(14),
  source = key(17),
  delegate = key(24),
  system = key(0);
const oracle = oracleSdk.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS;
const markSeeds = [Buffer.from("mark"), Uint8Array.from(bytes(source)), u32(3)];
const [feed, feedBump] = await getProgramDerivedAddress({
  programAddress: oracle,
  seeds: markSeeds,
});
const [funding, fb] = await pda("fund", u32(3));
const [accumulator, ab] = await pda("fund_acc", u32(3));
const [protocol, pb] = await pda("cfg");
const [domain, db] = await pda("domain", u16(0));
const [ledger, ledgerBump] = await pda("cash", u16(0), u16(0));
const [vaultAuthority, sb] = await pda("vault_auth", u16(0), u16(0));
const [vault, vb] = await pda(
  "vault",
  u16(0),
  u16(0),
  Uint8Array.from(bytes(mint)),
);
const [settlement, settleBump] = await pda("settle", u32(3), u16(0));
const [market, mb] = await pda("market", u32(3));
const [marketState, stb] = await pda("mstate", u32(3));
const [risk, rb] = await pda("risk_snap", u16(0), u32(3));
const [signing] = await pda("sign", Uint8Array.from(bytes(domain)));
const [margin, mab] = await pda(
  "margin",
  Uint8Array.from(bytes(gov.address)),
  u32(4),
);
const [position, ipb] = await pda(
  "iso",
  Uint8Array.from(bytes(margin)),
  u32(3),
  u16(2),
);
const [layout, lb] = await pda("risk_layout", u32(3));
const [role, ob] = await pda(
  "role",
  u16(0),
  u32(3),
  Uint8Array.of(1),
  Uint8Array.from(bytes(delegate)),
);
const now = 10000;
const high = (1n << 64n) - 1n;
const markData = {
  version: 1,
  bump: feedBump,
  authority: source,
  market: 3,
  sequence: 4n,
  price: 100000000n,
  confidence: 10000n,
  slot: BigInt(now),
  time: BigInt(now),
};
const params = {
  compressed: false,
  impactAtoms: 150n,
  hourlyCapBps: 100,
  maxDeviationBps: 2500,
  universeRevision: 1n,
  makers: [1, 4],
};
const fundingData = {
  ...params,
  version: 7,
  bump: fb,
  market,
  boundaryPrice: 71n,
  boundaryPublished: 9100n,
  boundaryAccepted: 9130n,
  boundarySource: feed,
  boundarySequence: 3n,
  latestAccepted: 9130n,
  latestAcceptedSlot: 9130n,
};
function paddedFunding(data: typeof fundingData) {
  const out = Buffer.alloc(283);
  out.set(c.getMarketFundingEncoder().encode(data));
  return out;
}
const authority = { governance, protocol, domain };
const terms = { ...authority, market, marketState };
const termData = {
  version: 7,
  bump: mb,
  domain,
  id: 3,
  crossEligible: 1,
  riskFeed: feed,
  initialBps: 1000,
  maintenanceBps: 500,
};
const stateData = { version: 7, bump: stb, market, revision: 5n, status: 2 };
const riskData = {
  version: 7,
  bump: rb,
  profile: 1,
  domain,
  market,
  marketId: 3,
  source: feed,
  sourceSequence: 3n,
  publishSlot: BigInt(now),
  publishTime: BigInt(now),
  price: 100000000n,
  confidence: 0n,
  confidenceBps: 1,
  configRevision: 5n,
  initialBps: 1000,
  maintenanceBps: 500,
  fundingIndex: -91n,
  fundingEpoch: 1n,
  nextFundingTime: BigInt(now + 3600),
  settlementStatus: 0,
  riskPolicyVersion: 1n,
  defaultEpoch: 0n,
  sequence: 4n,
  crossHolds: 0,
  isolatedDefault: false,
};
const domainData = {
  version: 7,
  bump: db,
  id: 0,
  mint,
  vault,
  vaultBump: vb,
  signerBump: sb,
  nextMarket: 3,
};
const marginData = {
  version: 7,
  bump: mab,
  domain,
  owner: gov.address,
  id: 4,
  mode: 0,
  kind: 0,
  homeShard: 0,
  closed: 0,
  reserved: 0n,
  children: 0,
  cash: 7n,
  sequence: 1n,
  delegate: key(0),
  delegateExpiry: 0n,
  delegateFlags: 0,
  slots: [],
  liquidationSession: 0n,
};
const arr = (a: Address) => Uint8Array.from(bytes(a));
const u64 = (x: bigint) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(BigInt.asUintN(64, x));
  return b;
};
function placementWitness(address: Address) {
  const hashInput = [...bytes(address), ...u32(3), 7];
  const digest = Array.from(
    createHash("sha256").update(Buffer.from(hashInput)).digest().subarray(0, 2),
  );
  return { hashInput, digest };
}
const { digest } = placementWitness(position);
const layoutData = {
  version: 7,
  bump: lb,
  domain,
  market: 3,
  tickWidth: 1n,
  shards: 8,
  cohortBaseCap: 500n,
};
const slotData = {
  market: 3,
  q: 0n,
  basis: 0n,
  trading: 1n,
  checkpoint: 0n,
  funding: 0n,
  generation: 1n,
  reservations: 0n,
  openOrders: 0,
};
const results: { name: string; bank: unknown; expected: unknown }[] = [];
type ReferenceRow = { name: string; bank: unknown; expected: unknown };
const governanceRows: ReferenceRow[] = [];
const governanceOutputs = new Map<string, [Address, ReadonlyUint8Array][]>();
const registryRows: ReferenceRow[] = [];
const observationRows: ReferenceRow[] = [];
const activationRows: ReferenceRow[] = [];
const fundingRows: ReferenceRow[] = [];
const releaseRows: ReferenceRow[] = [];
const creationRows: ReferenceRow[] = [];
const referenceRows: Partial<Record<BankName, ReferenceRow[]>> = {
  register: registryRows,
  observe: observationRows,
  activate: activationRows,
  fund: fundingRows,
  release: releaseRows,
  create: creationRows,
};
type Options = {
  clock?: { slot: number; unixTime: number | bigint };
  carry?: Map<Address, ReadonlyUint8Array>;
  budget?: bigint;
  rentFailure?: boolean;
  rolledBack?: number[][];
  create?: Address[];
  error?: number | "NotEnoughAccountKeys" | "InvalidInstructionData";
  status?: number;
  revision?: bigint;
  snapshot?: Partial<typeof riskData>;
  mark?: Partial<typeof markData>;
  children?: number;
  sequence?: bigint;
  mode?: number;
  kind?: number;
  marginClosed?: number;
  homeShard?: number;
  positionClosed?: number;
  isolated?: { address: Address; bump: number; subId: number };
  q?: bigint;
  slots?: (typeof slotData)[];
  records?: [Address, ReadonlyUint8Array][];
  shards?: number;
  decimals?: number;
  freezeAuthority?: Address;
  domainAsset?: { mint: Address; vault: Address };
  nextMarket?: number;
};
async function compare(name: string, ix: Instruction, o: Options = {}) {
  if (releaseLayouts && !name.startsWith("release-layout-")) return;
  if (creationLayouts && !name.startsWith("creation-layout-")) return;
  if (registryLayouts && !name.startsWith("registry-layout-")) return;
  if (prefixesOnly && !name.startsWith("prefix-")) return;
  if (layoutsOnly && !name.startsWith("layout-")) return;
  if (setupLayouts && !name.startsWith("setup-layout-")) return;
  if (refreshLayouts && !name.startsWith("refresh-layout-")) return;
  if (activationLayouts && !name.startsWith("activation-layout-")) return;
  if (fundingLayouts && !name.startsWith("funding-layout-")) return;
  if (fundingCodesOnly && !name.startsWith("funding-code-")) return;
  if (
    !refreshOnly &&
    (revisionsOnly || observeAndFund || samplesOnly) !== Boolean(o.carry)
  )
    return;
  if (refreshOnly || governanceOnly || activationOnly) {
    const tag = Buffer.from(ix.data ?? [])
      .subarray(0, 8)
      .toString("hex");
    if (refreshOnly) {
      if (!refreshSelectors.includes(tag)) return;
    } else if (routes.get(tag) !== (governanceOnly ? "govern" : "activate"))
      return;
  }
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgram(program, elf);
  for (const signer of [payer, gov, other])
    fundLocalWallet(
      svm,
      signer.address,
      lamports(signer === gov ? (o.budget ?? 1_000_000_000n) : 1_000_000_000n),
    );
  const clock = svm.getClock();
  const { slot, unixTime } = o.clock ?? { slot: now, unixTime: now };
  clock.slot = BigInt(slot);
  clock.unixTimestamp = BigInt(unixTime);
  svm.setClock(clock);
  const created = o.create ?? [];
  function put(
    address: Address,
    data: ReadonlyUint8Array,
    programAddress: Address = program,
  ) {
    if (created.includes(address)) return;
    const space = BigInt(data.length);
    svm.setAccount({
      address,
      data: Buffer.from(data),
      programAddress,
      space,
      executable: false,
      lamports: lamports(svm.minimumBalanceForRentExemption(space)),
    });
  }
  put(
    protocol,
    c
      .getProtocolEncoder()
      .encode({ version: 7, bump: pb, governance: gov.address }),
  );
  put(
    domain,
    c
      .getDomainEncoder()
      .encode({ ...domainData, nextMarket: o.nextMarket ?? 3 }),
  );
  put(
    o.domainAsset?.mint ?? mint,
    getMintEncoder().encode({
      mintAuthority: null,
      supply: 0n,
      decimals: o.decimals ?? 6,
      isInitialized: true,
      freezeAuthority: o.freezeAuthority ?? null,
    }),
    token,
  );
  put(market, c.getMarketEncoder().encode(termData));
  put(
    feed,
    oracleSdk.getLocalMarkEncoder().encode({ ...markData, ...o.mark }),
    oracle,
  );
  put(funding, paddedFunding(fundingData));
  put(
    marketState,
    c.getMarketStateEncoder().encode({
      ...stateData,
      status: o.status ?? 2,
      revision: o.revision ?? 5n,
    }),
  );
  put(
    risk,
    c.getMarketRiskEntryEncoder().encode({ ...riskData, ...o.snapshot }),
  );
  put(
    role,
    c.getRoleEncoder().encode({
      version: 7,
      bump: ob,
      domain,
      key: delegate,
      market: 3,
      tag: 1,
      expiry: 20000n,
      enabled: 1,
    }),
  );
  const m = Buffer.alloc(1698);
  m.set(
    c.getMarginEncoder().encode({
      ...marginData,
      kind: o.kind ?? 0,
      closed: o.marginClosed ?? 0,
      homeShard: o.homeShard ?? 0,
      slots: o.slots ?? [],
      mode: o.mode ?? 0,
      sequence: o.sequence ?? 1n,
      children: o.children ?? 0,
    }),
  );
  put(margin, m);
  put(
    layout,
    c.getRiskLayoutEncoder().encode({ ...layoutData, shards: o.shards ?? 8 }),
  );
  put(
    o.isolated?.address ?? position,
    c.getIsolatedEncoder().encode({
      version: 7,
      bump: o.isolated?.bump ?? ipb,
      margin,
      subId: o.isolated?.subId ?? 2,
      closed: o.positionClosed ?? 0,
      cash: 0n,
      core: { ...slotData, q: o.q ?? 0n },
      fundedRemainder: 0n,
    }),
  );
  for (const [address, data] of o.records ?? []) put(address, data);
  for (const [address, data] of o.carry ?? []) put(address, data);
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
    [gov, other].filter((k) =>
      ix.accounts?.some((x) => x.address === k.address),
    ),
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
  const { instructionData, instructionAccountIndices: indices } =
    msg.instructionPayloads[0];
  const {
    numSignerAccounts: signers,
    numReadonlySignerAccounts: readonly,
    numReadonlyNonSignerAccounts: rest,
  } = msg.header;
  function image(i: number) {
    const a = svm.getAccount(keys[i]),
      signer = i < signers;
    return {
      address: bytes(keys[i]),
      program: bytes(a.exists ? a.programAddress : system),
      signer,
      writable: signer ? i < signers - readonly : i < keys.length - rest,
      executable: a.exists && a.executable,
      data: a.exists && !a.executable ? Array.from(a.data) : [],
    };
  }
  const accounts = indices.map(image);
  const balances = () =>
    indices.map((i) => {
      const account = svm.getAccount(keys[i]);
      return String(account.exists ? account.lamports : 0n);
    });
  const minimum = (size: bigint) => svm.minimumBalanceForRentExemption(size);
  const bank = {
    funds: balances(),
    base: Number(minimum(0n)),
    rate: Number(minimum(1n) - minimum(0n)),
    ix: Array.from(instructionData),
    clearing: bytes(program),
    token: bytes(token),
    accounts,
    oracle: bytes(oracle),
    mark: {
      seeds: markSeeds.map((x) => Array.from(x)),
      address: bytes(feed),
      bump: feedBump,
    },
    ...placementWitness(o.isolated?.address ?? position),
    pdas: pdas.filter(
      (p) =>
        [market, settlement].some((k) =>
          Buffer.from(bytes(k)).equals(Buffer.from(p.address)),
        ) ||
        accounts.some((a) =>
          Buffer.from(a.address).equals(Buffer.from(p.address)),
        ),
    ),
    slot,
    // Node 24 can write an exact integer token without a Number round trip.
    unixTime:
      typeof unixTime === "bigint"
        ? (JSON as JSON & { rawJSON(value: string): unknown }).rawJSON(
            unixTime.toString(),
          )
        : unixTime,
  };
  const initial = indices.map((i) => svm.getAccount(keys[i]));
  const selector = Buffer.from(instructionData.slice(0, 8)).toString("hex");
  const route = routes.get(selector);
  const candidate = route && binaries.get(route);
  const compiled = candidate
    ? new LiteSVM().withSigverify(true).withBlockhashCheck(true)
    : undefined;
  if (compiled && candidate) {
    compiled.addProgram(program, candidate);
    compiled.setClock(clock);
    assert.equal(compiled.latestBlockhash(), svm.latestBlockhash());
    for (const address of keys) {
      if (address === program) continue;
      const a = svm.getAccount(address);
      if (a.exists) compiled.setAccount(a);
      assert.deepEqual(compiled.getAccount(address), a, name);
    }
  }
  const out = svm.sendTransaction(tx);
  const failed = out instanceof FailedTransactionMetadata;
  const meta = failed ? out.meta() : out;
  if (o.rentFailure) {
    assert(failed, name);
    const err = out.err();
    assert(typeof err === "object" && "accountIndex" in err);
    assert.equal(
      err.constructor.name,
      "TransactionErrorInsufficientFundsForRent",
    );
    assert.equal(keys[err.accountIndex], gov.address);
  } else
    assert.deepEqual(
      failed ? svmInstructionError(out) : null,
      typeof o.error === "number" ? { Custom: o.error } : (o.error ?? null),
      name + " " + meta.logs().join(" "),
    );
  const events = meta
    .logs()
    .filter((s) => s.startsWith("Program data: "))
    .map((s) => Array.from(Buffer.from(s.slice(14), "base64")));
  const callsFor = (receipt: typeof meta) =>
    receipt
      .innerInstructions()
      .flat()
      .map((x) => {
        const ix = x.instruction();
        return {
          program: keys[ix.programIdIndex()],
          accounts: Array.from(ix.accounts(), (i) => keys[i]),
          data: Buffer.from(ix.data()),
        };
      });
  const calls = callsFor(meta);
  let leanCu = 0;
  if (compiled) {
    const result = compiled.sendTransaction(
      getTransactionDecoder().decode(wire),
    );
    const reverted = result instanceof FailedTransactionMetadata;
    const leanMeta = reverted ? result.meta() : result;
    if (o.rentFailure) {
      assert(reverted, name);
      const err = result.err();
      assert(typeof err === "object" && "accountIndex" in err);
      assert.equal(
        err.constructor.name,
        "TransactionErrorInsufficientFundsForRent",
      );
      assert.equal(keys[err.accountIndex], gov.address);
    } else
      assert.deepEqual(
        reverted ? svmInstructionError(result) : null,
        failed ? svmInstructionError(out) : null,
        name + " " + leanMeta.logs().join(" "),
      );
    assert.deepEqual(callsFor(leanMeta), calls, name + " ordered inner calls");
    assert.deepEqual(
      leanMeta.logs().filter((x) => x.startsWith("Program data: ")),
      meta.logs().filter((x) => x.startsWith("Program data: ")),
      name,
    );
    for (const address of keys)
      if (address !== program)
        assert.deepEqual(
          compiled.getAccount(address),
          svm.getAccount(address),
          name + " " + address,
        );
    leanCu = Number(leanMeta.computeUnitsConsumed());
    assert(leanCu > 0 && leanCu <= 1_400_000);
  }
  const post = indices.map(image);
  if (o.carry) {
    assert(compiled && !o.rentFailure, name);
    for (const [i, index] of indices.entries()) {
      const address = keys[index];
      const current = o.carry.get(address);
      if (!current) continue;
      assert.deepEqual(accounts[i].data, Array.from(current), name);
      if (!failed) o.carry.set(address, Uint8Array.from(post[i].data));
    }
  }
  if (failed)
    assert.deepEqual(
      events.map((data) => data.slice(0, 8)),
      o.rolledBack ?? [],
      name,
    );
  const cu = Number(meta.computeUnitsConsumed());
  assert(cu > 0 && cu <= 1_400_000);
  if (failed) {
    assert.deepEqual(
      indices.map((i) => svm.getAccount(keys[i])),
      initial,
      name,
    );
  } else {
    const creates = calls.filter((c) => c.program === system);
    assert.deepEqual(
      creates.map((c) => c.accounts[1]),
      created,
      name,
    );
    let total = 0n;
    for (const [i, address] of created.entries()) {
      const a = svm.getAccount(address);
      assert(a.exists);
      const rent = svm.minimumBalanceForRentExemption(a.space);
      assert.equal(a.lamports, rent, name);
      assert.deepEqual(creates[i].accounts, [gov.address, address]);
      const data = creates[i].data;
      assert.equal(data.readUInt32LE(), 0);
      assert.equal(data.readBigUInt64LE(4), rent);
      assert.equal(data.readBigUInt64LE(12), a.space);
      assert.deepEqual(Array.from(data.subarray(20)), bytes(a.programAddress));
      total += rent;
    }
    const govAfter = svm.getAccount(gov.address);
    assert.equal(
      (govAfter.exists ? govAfter.lamports : 0n) + total,
      o.budget ?? 1_000_000_000n,
    );
    const vaultAddress = o.domainAsset?.vault ?? vault;
    assert.equal(
      calls.length,
      created.length + Number(created.includes(vaultAddress)),
      name,
    );
    if (created.includes(vaultAddress)) {
      const init = calls.find((c) => c.program === token);
      assert(init);
      assert.deepEqual(init.accounts, [
        vaultAddress,
        o.domainAsset?.mint ?? mint,
      ]);
      assert.deepEqual(Array.from(init.data), [18, ...bytes(vaultAuthority)]);
    }
  }
  const attempts = calls.map((c) => ({
    program: bytes(c.program),
    accounts: c.accounts.map(bytes),
    data: Array.from(c.data),
  }));
  if (route === "govern") {
    assert.deepEqual(balances(), bank.funds, name);
    assert.deepEqual(attempts, [], name);
    assert.deepEqual(
      post.map((x) => x.program),
      accounts.map((x) => x.program),
      name,
    );
    if (governanceOnly && !failed) {
      governanceOutputs.set(
        name,
        indices
          .map((index, i): [Address, Uint8Array] => [
            keys[index],
            Uint8Array.from(post[i].data),
          ])
          .filter(([address]) => address !== gov.address),
      );
    }
    governanceRows.push({
      name,
      bank,
      expected: {
        error: o.error ?? null,
        events,
        post: post.map((a) => a.data),
      },
    });
  }
  assert(route, name + " unregistered financial instruction");
  const model = referenceRows[route];
  assert(route === "govern" || model, name + " missing independent ledger");
  if (model) {
    model.push({
      name,
      bank,
      expected: {
        error: o.rentFailure ? "rent" : (o.error ?? null),
        post: post.map((a) => a.data),
        events,
        funds: balances(),
        owners: post.map((a) => a.program),
        attempts,
      },
    });
  }
  results.push({
    name,
    bank,
    expected: {
      accepted: !failed,
      funds: balances(),
      calls: failed ? [] : attempts,
      attempts,
      post: post.map((a) => a.data),
      owners: post.map((a) => a.program),
      events: failed ? [] : events,
    },
  });
  console.log(
    name,
    o.rentFailure ? "rent" : (o.error ?? "commit"),
    calls.length,
    cu,
    wire.length,
    keys.length,
    leanCu,
    selector,
  );
}

await compare(
  "protocol",
  c.getInitializeProtocolInstruction({ governance, protocol }),
  { create: [protocol] },
);
await compare(
  "protocol-foreign",
  c.getInitializeProtocolInstruction({
    governance: createNoopSigner(other.address),
    protocol,
  }),
  { create: [protocol], error: 6001 },
);
for (const decimals of [6, 5]) {
  await compare(
    "domain-" + decimals,
    c.getInitializeDomainInstruction({
      ...authority,
      mint,
      vaultAuthority,
      vault,
      ledger,
      id: 0,
    }),
    {
      create: [domain, vault, ledger],
      decimals,
      error: decimals === 6 ? undefined : 6003,
    },
  );
}
// Derive all four addresses for each id. A nonzero id must reach the
// late domain check even when its PDA differs from the default fixture.
for (const id of [0, 1, 32767, 32768, 65535]) {
  const [cfg] = id === 0 ? [domain] : await pda("domain", u16(id));
  const [auth] =
    id === 0 ? [vaultAuthority] : await pda("vault_auth", u16(id), u16(0));
  const [cash] = id === 0 ? [ledger] : await pda("cash", u16(id), u16(0));
  const [physical] =
    id === 0
      ? [vault]
      : await pda("vault", u16(id), u16(0), Uint8Array.from(bytes(mint)));
  for (const decimals of [0, 6, 7, 255]) {
    for (const freezeAuthority of [undefined, delegate]) {
      if (id === 0 && decimals === 6 && !freezeAuthority) continue;
      await compare(
        `domain-${id}-${decimals}-${Boolean(freezeAuthority)}`,
        c.getInitializeDomainInstruction({
          ...authority,
          domain: cfg,
          mint,
          vaultAuthority: auth,
          vault: physical,
          ledger: cash,
          id,
        }),
        {
          create: [cfg, physical, cash],
          decimals,
          ...(freezeAuthority ? { freezeAuthority } : {}),
          error: decimals !== 6 || freezeAuthority ? 6003 : 6002,
        },
      );
    }
  }
}
// Vary each mint byte independently to cover the mint seed and both
// copies of the mint key in successful domain and vault records.
for (let offset = 0; offset < 32; offset++) {
  const single = new Uint8Array(32);
  single[offset] = 0x80;
  const asset = getAddressDecoder().decode(single);
  const [physical] = await pda("vault", u16(0), u16(0), single);
  await compare(
    "domain-mint-" + offset,
    c.getInitializeDomainInstruction({
      ...authority,
      mint: asset,
      vaultAuthority,
      vault: physical,
      ledger,
      id: 0,
    }),
    {
      create: [domain, physical, ledger],
      domainAsset: { mint: asset, vault: physical },
    },
  );
}
const rentBank = new LiteSVM();
const rent = (n: bigint) => rentBank.minimumBalanceForRentExemption(n);
// Separate the first unaffordable create from a successful instruction
// whose remaining payer balance fails the bank's rent check.
function creationBudgets(size: bigint) {
  const price = rent(size);
  return [
    price - 1n,
    price,
    price + 1n,
    price + rent(0n) - 1n,
    price + rent(0n),
  ].map((budget) => ({
    budget,
    rentFailure: budget > price && budget < price + rent(0n),
    error: budget < price ? 1 : undefined,
  }));
}
for (const options of creationBudgets(42n)) {
  await compare(
    "protocol-budget-" + options.budget,
    c.getInitializeProtocolInstruction({ governance, protocol }),
    { create: [protocol], ...options },
  );
}
// Stop at each domain creation, including after SPL has initialized the vault.
const domainRent = rent(82n);
const throughVault = domainRent + rent(165n);
const throughLedger = throughVault + rent(76n);
for (const budget of [
  domainRent - 1n,
  domainRent,
  domainRent + 1n,
  throughVault - 1n,
  throughVault,
  throughVault + 1n,
  throughLedger - 1n,
  throughLedger,
  throughLedger + 1n,
  throughLedger + rent(0n) - 1n,
  throughLedger + rent(0n),
]) {
  await compare(
    "domain-budget-" + budget,
    c.getInitializeDomainInstruction({
      ...authority,
      mint,
      vaultAuthority,
      vault,
      ledger,
      id: 0,
    }),
    {
      create: [domain, vault, ledger],
      budget,
      rentFailure: budget > throughLedger && budget < throughLedger + rent(0n),
      error: budget < throughLedger ? 1 : undefined,
    },
  );
}
for (const [crossEligible, nextMarket] of [
  [0, 3],
  [1, 3],
  [2, 3],
  [1, 2],
]) {
  await compare(
    `list-${crossEligible}-${nextMarket}`,
    c.getListMarketInstruction({ ...terms, id: 3, crossEligible }),
    {
      create: [market, marketState],
      nextMarket,
      error: crossEligible > 1 || nextMarket !== 3 ? 6007 : undefined,
    },
  );
}
// Listing debits the same payer first for Market, then for MarketState.
// A late counter or flag refusal must also undo both allocations.
const marketRent = rent(83n);
const listingRent = marketRent + rent(51n);
for (const budget of [
  marketRent - 1n,
  marketRent,
  marketRent + 1n,
  listingRent - 1n,
  listingRent,
  listingRent + 1n,
  listingRent + rent(0n) - 1n,
  listingRent + rent(0n),
]) {
  await compare(
    "list-budget-" + budget,
    c.getListMarketInstruction({ ...terms, id: 3, crossEligible: 1 }),
    {
      create: [market, marketState],
      budget,
      rentFailure: budget > listingRent && budget < listingRent + rent(0n),
      error: budget < listingRent ? 1 : undefined,
    },
  );
}
for (const id of [0, 0x7fffffff, 0x80000000, 0xfffffffe, 0xffffffff]) {
  const [listed] = await pda("market", u32(id));
  const [state] = await pda("mstate", u32(id));
  for (const crossEligible of [0, 1, 2, 255]) {
    for (const nextMarket of [id, id === 0 ? 1 : id - 1]) {
      await compare(
        `list-id-${id}-${crossEligible}-${nextMarket}`,
        c.getListMarketInstruction({
          ...authority,
          market: listed,
          marketState: state,
          id,
          crossEligible,
        }),
        {
          create: [listed, state],
          nextMarket,
          error:
            crossEligible > 1 || id !== nextMarket
              ? 6007
              : id === 0xffffffff
                ? 6010
                : undefined,
        },
      );
    }
  }
}
for (const v of [0, 19]) {
  await compare(
    "signing-" + v,
    c.getInitializeSigningDomainInstruction({
      ...authority,
      signing,
      genesis: new Uint8Array(32).fill(v),
    }),
    { create: [signing], error: v === 0 ? 6002 : undefined },
  );
}
// Exercise every genesis byte independently, including word boundaries.
for (let offset = 0; offset < 32; offset++) {
  const genesis = new Uint8Array(32);
  genesis[offset] = 0x80;
  await compare(
    "signing-byte-" + offset,
    c.getInitializeSigningDomainInstruction({ ...authority, signing, genesis }),
    { create: [signing] },
  );
}
for (const options of creationBudgets(76n)) {
  await compare(
    "signing-budget-" + options.budget,
    c.getInitializeSigningDomainInstruction({
      ...authority,
      signing,
      genesis: new Uint8Array(32).fill(19),
    }),
    { create: [signing], ...options },
  );
}
// Check every value of the mode byte on one fixed fresh account.
for (let mode = 0; mode < 256; mode++) {
  await compare(
    "margin-" + mode,
    c.getCreateMarginInstruction({
      owner: governance,
      domain,
      margin,
      id: 4,
      mode,
    }),
    { create: [margin], error: mode > 1 ? 6006 : undefined },
  );
}
// Keep the signed seed bytes and the requested ID in lockstep.
for (const id of [0, 0x7fff_ffff, 0x8000_0000, 0xffff_ffff]) {
  const [account] = await pda(
    "margin",
    Uint8Array.from(bytes(gov.address)),
    u32(id),
  );
  for (const mode of [0, 1]) {
    await compare(
      `margin-id-${id}-${mode}`,
      c.getCreateMarginInstruction({
        owner: governance,
        domain,
        margin: account,
        id,
        mode,
      }),
      { create: [account] },
    );
  }
}
for (const mode of [0, 1]) {
  for (const options of creationBudgets(1698n)) {
    await compare(
      `margin-budget-${mode}-${options.budget}`,
      c.getCreateMarginInstruction({
        owner: governance,
        domain,
        margin,
        id: 4,
        mode,
      }),
      { create: [margin], ...options },
    );
  }
}
for (const o of [
  {},
  { children: 65534 },
  { children: 65535, error: 6011 },
  { mode: 1, error: 6006 },
  { sequence: high, error: 6010 },
]) {
  await compare(
    "isolated-" + results.length,
    c.getCreateIsolatedPositionInstruction({
      owner: governance,
      margin,
      market,
      position,
      subId: 2,
    }),
    { create: [position], ...o },
  );
}
// Cross the mode and both counters to distinguish their error order.
// The sequence failure happens after a provisional child-count write.
const createPosition = (target: Address, subId: number) =>
  c.getCreateIsolatedPositionInstruction({
    owner: governance,
    margin,
    market,
    position: target,
    subId,
  });
for (const subId of [0, 32767, 32768, 65535]) {
  const [target] = await pda(
    "iso",
    Uint8Array.from(bytes(margin)),
    u32(3),
    u16(subId),
  );
  for (const mode of [0, 1, 255]) {
    for (const children of [0, 65534, 65535]) {
      for (const sequence of [1n, high - 1n, high]) {
        const error =
          mode !== 0
            ? 6006
            : children === 65535
              ? 6011
              : sequence === high
                ? 6010
                : undefined;
        await compare(
          `isolated-${subId}-${mode}-${children}-${sequence}`,
          createPosition(target, subId),
          { create: [target], mode, children, sequence, error },
        );
      }
    }
  }
}
for (const options of creationBudgets(157n)) {
  await compare(
    "isolated-budget-" + options.budget,
    createPosition(position, 2),
    { create: [position], ...options },
  );
}
for (const expiry of [0n, -1n, 10000n, 10001n, (1n << 63n) - 1n]) {
  await compare(
    "grant-" + expiry,
    c.getGrantRoleInstruction({
      ...authority,
      market,
      role,
      tag: 1,
      key: delegate,
      expiry,
    }),
    { create: [role], error: expiry <= now ? 6001 : undefined },
  );
  await compare(
    "renew-" + expiry,
    c.getUpdateRoleInstruction({ ...authority, role, expiry }),
    { error: expiry !== 0n && expiry <= now ? 6001 : undefined },
  );
}
// Derive each role address from the actual tag and holder. This lets
// invalid fields reach the post-create check instead of failing the lookup.
async function grantCase(
  label: string,
  tag: number,
  holder: Address,
  expiry: bigint,
  options: Options,
) {
  const [target] = await pda(
    "role",
    u16(0),
    u32(3),
    Uint8Array.of(tag),
    Uint8Array.from(bytes(holder)),
  );
  await compare(
    "grant-" + label,
    c.getGrantRoleInstruction({
      ...authority,
      market,
      role: target,
      tag,
      key: holder,
      expiry,
    }),
    { create: [target], ...options },
  );
}
for (let tag = 0; tag < 256; tag++) {
  await grantCase("tag-" + tag, tag, key(55), 10001n, {
    error: tag >= 1 && tag <= 3 ? undefined : 6001,
  });
}
for (let offset = 0; offset < 32; offset++) {
  const single = new Uint8Array(32);
  single[offset] = 0x80;
  await grantCase(
    "key-" + offset,
    2,
    getAddressDecoder().decode(single),
    10001n,
    {},
  );
}
await grantCase("zero-holder", 3, key(0), 10001n, { error: 6001 });
await grantCase("min-expiry", 3, key(56), -(1n << 63n), { error: 6001 });
for (const options of creationBudgets(88n)) {
  await grantCase("budget-" + options.budget, 3, key(57), 10001n, options);
}
const layoutInstruction = (
  tickWidth: bigint,
  shards: number,
  cohortBaseCap: bigint,
) =>
  c.getConfigureRiskLayoutInstruction({
    governance,
    protocol,
    market,
    layout,
    tickWidth,
    shards,
    cohortBaseCap,
  });
for (const shards of [0, 1, 2, 3, 4, 8, 16, 31, 32, 33, 64, 65_535]) {
  for (const tickWidth of [0n, 1n, 10n ** 15n, 10n ** 15n + 1n, high]) {
    for (const cap of [0n, 1n, 500n, high]) {
      const valid =
        tickWidth > 0n &&
        tickWidth <= 10n ** 15n &&
        [1, 2, 4, 8, 16, 32].includes(shards) &&
        cap > 0n;
      await compare(
        `layout-${shards}-${tickWidth}-${cap}`,
        layoutInstruction(tickWidth, shards, cap),
        { create: [layout], error: valid ? undefined : 6021 },
      );
    }
  }
}
for (const options of creationBudgets(64n)) {
  await compare(
    "layout-budget-" + options.budget,
    layoutInstruction(1n, 32, 1n),
    { create: [layout], ...options },
  );
}
for (const status of [0, 1, 2, 3])
  for (const target of [0, 1, 2, 3, 4, 255]) {
    const ok = ["0-1", "1-0", "2-3"].includes(status + "-" + target);
    await compare(
      `status-${status}-${target}`,
      c.getSetMarketStatusInstruction({
        ...terms,
        revision: 5n,
        status: target,
      }),
      { status, error: ok ? undefined : 6007 },
    );
  }
for (const [initialBps, maintenanceBps, feedId, status] of [
  [0, 0, 1, 0],
  [10000, 9999, 1, 0],
  [10000, 10000, 1, 0],
  [10001, 500, 1, 0],
  [10, 11, 1, 0],
  [10, 1, 0, 0],
  [1000, 500, 1, 1],
  [1000, 500, 1, 2],
]) {
  const ok =
    status === 0 &&
    feedId !== 0 &&
    initialBps <= 10000 &&
    maintenanceBps <= Math.min(9999, initialBps);
  await compare(
    "configuration-" + results.length,
    c.getConfigureMarketInstruction({
      ...terms,
      revision: 5n,
      riskFeed: key(feedId),
      initialBps,
      maintenanceBps,
    }),
    { status, error: ok ? undefined : 6007 },
  );
}
for (const maintenanceBps of [0, 1, 500, 501, 999, 1000, 1001, 10000]) {
  await compare(
    "maintenance-" + maintenanceBps,
    c.getReviseMarketMaintenanceInstruction({
      ...terms,
      risk,
      expectedRevision: 5n,
      maintenanceBps,
    }),
    {
      error: maintenanceBps === 500 || maintenanceBps > 1000 ? 6007 : undefined,
    },
  );
}
for (const o of [
  { status: 3 },
  { revision: 6n },
  { snapshot: { configRevision: 4n } },
  { snapshot: { initialBps: 1 } },
  { snapshot: { maintenanceBps: 1 } },
  { snapshot: { settlementStatus: 1 } },
  { snapshot: { sequence: 0n } },
  { snapshot: { sequence: high }, error: 6010 },
  { snapshot: { configRevision: high }, revision: high, error: 6010 },
]) {
  await compare(
    "revision-" + results.length,
    c.getReviseMarketMaintenanceInstruction({
      ...terms,
      risk,
      expectedRevision: o.revision === high ? high : 5n,
      maintenanceBps: 600,
    }),
    { error: 6007, ...o },
  );
}
// Cross the revision and price bounds with both applicable and stale requests.
// These cases check that rejection happens before any partial update is committed.
for (const revision of [0n, high - 1n, high]) {
  for (const stale of [false, true]) {
    const signedRevision = stale ? 7n : revision;
    const error = stale ? 6007 : revision === high ? 6010 : undefined;
    await compare(
      `status-boundary-${revision}-${stale}`,
      c.getSetMarketStatusInstruction({
        ...terms,
        revision: signedRevision,
        status: 3,
      }),
      { status: 2, revision, error },
    );
    await compare(
      `config-boundary-${revision}-${stale}`,
      c.getConfigureMarketInstruction({
        ...terms,
        revision: signedRevision,
        riskFeed: feed,
        initialBps: 10000,
        maintenanceBps: 9999,
      }),
      { status: 0, revision, error },
    );
    await compare(
      `risk-boundary-${revision}-${stale}`,
      c.getReviseMarketMaintenanceInstruction({
        ...terms,
        risk,
        expectedRevision: signedRevision,
        maintenanceBps: 999,
      }),
      {
        revision,
        snapshot: { configRevision: revision, sequence: high - 1n },
        error,
      },
    );
  }
}
for (const offset of [0, 8, 16, 24, 31]) {
  const single = new Uint8Array(32);
  single[offset] = 128;
  await compare(
    "config-feed-" + offset,
    c.getConfigureMarketInstruction({
      ...terms,
      revision: 5n,
      riskFeed: getAddressDecoder().decode(single),
      initialBps: 1000,
      maintenanceBps: 500,
    }),
    { status: 0 },
  );
}
for (const expiry of [-(1n << 63n), 9999n, 20000n]) {
  await compare(
    "renew-boundary-" + expiry,
    c.getUpdateRoleInstruction({ ...authority, role, expiry }),
    { error: expiry <= now ? 6001 : undefined },
  );
}
for (const [name, address, data] of [
  [
    "protocol",
    protocol,
    c
      .getProtocolEncoder()
      .encode({ version: 6, bump: pb, governance: gov.address }),
  ],
  [
    "domain",
    domain,
    c.getDomainEncoder().encode({ ...domainData, version: 6 }),
  ],
  ["market", market, c.getMarketEncoder().encode({ ...termData, version: 6 })],
  [
    "risk",
    risk,
    c.getMarketRiskEntryEncoder().encode({ ...riskData, version: 6 }),
  ],
  [
    "state",
    marketState,
    c.getMarketStateEncoder().encode({ ...stateData, version: 6 }),
  ],
] as const) {
  await compare(
    "maintenance-version-" + name,
    c.getReviseMarketMaintenanceInstruction({
      ...terms,
      risk,
      expectedRevision: 5n,
      maintenanceBps: 600,
    }),
    { records: [[address, data]], error: name === "state" ? 6007 : 6004 },
  );
}
for (const config of [false, true]) {
  await compare(
    "terms-version-" + config,
    config
      ? c.getConfigureMarketInstruction({
          ...terms,
          revision: 5n,
          riskFeed: feed,
          initialBps: 1000,
          maintenanceBps: 500,
        })
      : c.getSetMarketStatusInstruction({ ...terms, revision: 5n, status: 3 }),
    {
      records: [
        [
          marketState,
          c.getMarketStateEncoder().encode({
            ...stateData,
            version: 6,
            status: config ? 0 : 2,
          }),
        ],
      ],
      error: 6004,
    },
  );
}
await compare(
  "renew-role-version",
  c.getUpdateRoleInstruction({ ...authority, role, expiry: 0n }),
  {
    records: [
      [
        role,
        c.getRoleEncoder().encode({
          version: 6,
          bump: ob,
          domain,
          key: delegate,
          market: 3,
          tag: 1,
          expiry: 20000n,
          enabled: 1,
        }),
      ],
    ],
    error: 6004,
  },
);
await compare(
  "maintenance-market-id",
  c.getReviseMarketMaintenanceInstruction({
    ...terms,
    risk,
    expectedRevision: 5n,
    maintenanceBps: 600,
  }),
  { snapshot: { marketId: 4 }, error: 6004 },
);
if (prefixesOnly || layoutsOnly) {
  // A 17-byte status plus 35 bytes has the size of a configuration.
  // Keep the original selector and full signed data on both banks.
  const requests: [string, Instruction, Options][] = [
    ["renew", c.getUpdateRoleInstruction({ ...authority, role, expiry: BigInt(now) + 1n }), {}],
    ["revoke", c.getUpdateRoleInstruction({ ...authority, role, expiry: 0n }), {}],
    ["expired", c.getUpdateRoleInstruction({ ...authority, role, expiry: BigInt(now) }), { error: 6001 }],
    ["status", c.getSetMarketStatusInstruction({ ...terms, revision: 5n, status: 1 }), { status: 0 }],
    ["stale", c.getSetMarketStatusInstruction({ ...terms, revision: 4n, status: 1 }), { status: 0, error: 6007 }],
  ];
  for (const status of [0, 1]) {
    requests.push([
      "configure-" + status,
      c.getConfigureMarketInstruction({
        ...terms,
        revision: 5n,
        riskFeed: key(1),
        initialBps: 1000,
        maintenanceBps: 500,
      }),
      { status, error: status === 0 ? undefined : 6007 },
    ]);
  }
  for (const maintenanceBps of [600, 500]) {
    requests.push([
      "maintenance-" + maintenanceBps,
      c.getReviseMarketMaintenanceInstruction({
        ...terms,
        risk,
        expectedRevision: 5n,
        maintenanceBps,
      }),
      { error: maintenanceBps === 500 ? 6007 : undefined },
    ]);
  }
  if (layoutsOnly) {
    // Reuse each bank's committed role as the next request's input.
    // Renew after revocation, then repeat the same authorized update.
    for (const tag of [1, 2, 3]) {
      const [target, bump] = await pda(
        "role",
        u16(0),
        u32(3),
        Uint8Array.of(tag),
        Uint8Array.from(bytes(delegate)),
      );
      let records: [Address, ReadonlyUint8Array][] = [[target,
        c.getRoleEncoder().encode({
          version: 7, bump, domain, key: delegate, market: 3, tag,
          expiry: 20000n, enabled: 1,
        }),
      ]];
      const future = BigInt(now + 1);
      for (const [i, expiry] of [0n, future, future, BigInt(now)].entries()) {
        const label = `layout-role-${tag}-${i}`;
        await compare(label, c.getUpdateRoleInstruction({ ...authority, role: target, expiry }),
          { records, error: i === 3 ? 6001 : undefined });
        if (i === 3) continue;
        const next = governanceOutputs.get(label);
        assert(next, label);
        if (i === 2) assert.deepEqual(next, records, label);
        records = next;
      }
    }
  }
  for (const [name, ix, setup] of requests) {
    assert(ix.data);
    if (layoutsOnly) {
      if (!["renew", "status", "configure-0", "maintenance-600"].includes(name))
        continue;
      const { accounts, data } = ix;
      assert(accounts && data);
      const short = data.slice(0, -1);
      const missing = accounts.slice(0, -1);
      const label = "layout-" + name;
      const wrong: Options = {
        ...setup,
        records: [[protocol, c.getProtocolEncoder().encode({
          version: 6, bump: pb, governance: gov.address,
        })]],
        error: 6004,
      };
      await compare(label + "-version-missing", { ...ix, accounts: missing },
        { ...wrong, error: "NotEnoughAccountKeys" });
      const conflicts: [string, Options][] = [["version", wrong]];
      if (name === "maintenance-600")
        conflicts.push(
          ["inactive", { status: 1, error: 6007 }],
          ["snapshot", { snapshot: { version: 6 }, error: 6004 }],
        );
      for (const [field, incompatible] of conflicts) {
        await compare(`${label}-${field}-short`, { ...ix, data: short }, incompatible);
        await compare(`${label}-${field}-extra`,
          { ...ix, accounts: [...accounts, accounts[0]] }, incompatible);
      }
      for (let n = 8; n < data.length; n++)
        await compare(label + "-bytes-" + n, { ...ix, data: data.slice(0, n) },
          { ...setup, error: "InvalidInstructionData" });
      for (let n = 0; n <= accounts.length; n++)
        await compare(label + "-accounts-" + n, { ...ix, accounts: accounts.slice(0, n) },
          { ...setup, error: n === accounts.length ? undefined : "NotEnoughAccountKeys" });
      for (const n of [1, 2, 3])
        await compare(label + "-extra-" + n,
          { ...ix, accounts: [...accounts, ...accounts.slice(0, n)] }, { ...setup, error: 6000 });
      await compare(label + "-missing-short",
        { ...ix, data: short, accounts: missing }, { ...setup, error: "NotEnoughAccountKeys" });
      await compare(label + "-extra-short",
        { ...ix, data: short, accounts: [...accounts, accounts[0]] },
        { ...setup, error: "InvalidInstructionData" });
      continue;
    }
    for (const size of [0, 1, 18, 35, 128, 1024]) {
      const data = new Uint8Array(ix.data.length + size);
      data.set(ix.data);
      if (size > 1) data.fill(0xa5, ix.data.length);
      await compare(`prefix-${name}-${size}`, { ...ix, data }, setup);
    }
  }
} else if (governanceOnly) {
  const revise = c.getReviseMarketMaintenanceInstruction({
    ...terms,
    risk,
    expectedRevision: 5n,
    maintenanceBps: 600,
  });
  const staleState = c.getMarketStateEncoder().encode({ ...stateData, version: 6 });
  const staleMarket = c.getMarketEncoder().encode({ ...termData, version: 6 });
  await compare("market-before-state", revise, {
    records: [
      [market, staleMarket],
      [marketState, staleState],
    ],
    error: 6004,
  });
  await compare("state-before-risk", revise, {
    records: [[marketState, staleState]],
    snapshot: { version: 6 },
    error: 6007,
  });
  await compare("risk-before-terms", revise, {
    revision: 4n,
    snapshot: { marketId: 4 },
    error: 6004,
  });
  await compare("terms-before-increment", revise, {
    snapshot: { sequence: high, configRevision: 4n },
    error: 6007,
  });
  await compare("inactive-before-version", revise, {
    status: 1,
    snapshot: { version: 6 },
    error: 6007,
  });
  await compare("inactive-before-id", revise, {
    status: 1,
    snapshot: { marketId: 4 },
    error: 6007,
  });
  // Compare two independently signed requests against the same returned
  // data. Rebuild both banks each time so signature caching is immaterial.
  const statusChange = (status: number) => (revision: bigint) =>
    c.getSetMarketStatusInstruction({ ...terms, revision, status });
  const configure = (revision: bigint) =>
    c.getConfigureMarketInstruction({
      ...terms,
      revision,
      riskFeed: feed,
      initialBps: 900,
      maintenanceBps: 400,
    });
  const maintenance = (expectedRevision: bigint) =>
    c.getReviseMarketMaintenanceInstruction({
      ...terms,
      risk,
      expectedRevision,
      maintenanceBps: 600,
    });
  const edits: [string, string, (revision: bigint) => Instruction, bigint, number?][] = [
    ["resume", "status-0-1", statusChange(0), 5n],
    ["configure", "status-1-0", configure, 5n],
    ["enable", "config-feed-31", statusChange(1), 5n],
    ["revise", "maintenance-999", maintenance, 5n],
    ["restrict", "maintenance-999", statusChange(3), 5n],
    ["terminal", "status-2-3", statusChange(0), 5n, 6007],
    ["last-config", `config-boundary-${high - 1n}-false`, configure, high - 1n, 6010],
    ["last-risk", `risk-boundary-${high - 1n}-false`, maintenance, high - 1n, 6010],
  ];
  for (const [label, origin, edit, old, nextError] of edits) {
    const records = governanceOutputs.get(origin);
    assert(records, origin);
    await compare(`competing-${label}-old`, edit(old), { records, error: 6007 });
    await compare(`competing-${label}-next`, edit(old + 1n), {
      records,
      error: nextError,
    });
  }
}
const [residual] = await pda(
  "trader_residual",
  arr(domain),
  arr(gov.address),
  u16(0),
);
for (const kind of [0, 1, 2, 3]) {
  await compare(
    "residual-" + kind,
    c.getPrepareTraderResidualInstruction({
      payer: governance,
      domain,
      margin,
      residual,
    }),
    { kind, create: [residual], error: kind === 3 ? 6006 : undefined },
  );
}
const [crossRecord] = await pda("exec", arr(margin));
for (const n of [0, 1, 16])
  for (const live of n ? [false, true] : [false]) {
    const slots = Array.from({ length: n }, (_, i) => ({
      ...slotData,
      market: i,
      q: i === n - 1 && live ? 1n : 0n,
    }));
    await compare(
      `cross-record-${n}-${live}`,
      c.getPrepareCrossRecordInstruction({
        payer: governance,
        margin,
        record: crossRecord,
      }),
      { mode: 1, slots, create: [crossRecord], error: live ? 6023 : undefined },
    );
  }
const prepareCross = c.getPrepareCrossRecordInstruction({
  payer: governance,
  margin,
  record: crossRecord,
});
// A scan must reach every active slot regardless of quantity sign.
for (let n = 2; n < 16; n++) {
  const slots = Array.from({ length: n }, (_, market) => ({
    ...slotData,
    market,
  }));
  await compare("flat-prefix-" + n, prepareCross, {
    mode: 1,
    slots,
    create: [crossRecord],
  });
}
for (let j = 0; j < 16; j++) {
  for (const q of [-(1n << 63n), -1n, 1n, (1n << 63n) - 1n]) {
    if (j === 15 && q === 1n) continue; // Already in the original last-slot case.
    const slots = Array.from({ length: 16 }, (_, market) => ({
      ...slotData,
      market,
      q: market === j ? q : 0n,
    }));
    await compare(`cross-live-${j}-${q}`, prepareCross, {
      mode: 1,
      slots,
      create: [crossRecord],
      error: 6023,
    });
  }
}
for (const [index, settings] of [
  { mode: 0 },
  { mode: 2 },
  { mode: 255 },
  { kind: 1 },
  { kind: 2 },
  { kind: 255 },
  { marginClosed: 1 },
  { marginClosed: 255 },
].entries()) {
  await compare("cross-inactive-" + index, prepareCross, {
    mode: 1,
    ...settings,
    create: [crossRecord],
    error: 6005,
  });
}
for (const options of creationBudgets(124n)) {
  await compare("cross-budget-" + options.budget, prepareCross, {
    mode: 1,
    create: [crossRecord],
    ...options,
  });
}
const prepareResidual = c.getPrepareTraderResidualInstruction({
  payer: governance,
  domain,
  margin,
  residual,
});
for (const [index, settings] of [
  { mode: 1 },
  { mode: 2 },
  { mode: 255 },
  { kind: 255 },
  { marginClosed: 1 },
  { marginClosed: 255 },
  { homeShard: 1 },
  { homeShard: 65535 },
].entries()) {
  await compare("residual-invalid-" + index, prepareResidual, {
    ...settings,
    create: [residual],
    error: 6006,
  });
}
for (const options of creationBudgets(100n)) {
  await compare("residual-budget-" + options.budget, prepareResidual, {
    create: [residual],
    ...options,
  });
}
const [ipRecord, recordBump] = await pda("exec", arr(position));
for (const shards of [1, 2, 4, 8, 16, 32])
  for (const q of [0n, 1n, -1n]) {
    await compare(
      `ip-record-${shards}-${q}`,
      c.getPreparePositionRecordInstruction({
        payer: governance,
        layout,
        margin,
        position,
        record: ipRecord,
      }),
      { q, shards, create: [ipRecord], error: q ? 6023 : undefined },
    );
  }
const preparePosition = c.getPreparePositionRecordInstruction({
  payer: governance,
  layout,
  margin,
  position,
  record: ipRecord,
});
for (const [i, settings] of [
  { mode: 1 },
  { mode: 255 },
  { marginClosed: 1 },
  { marginClosed: 255 },
].entries()) {
  await compare("ip-margin-" + i, preparePosition, {
    ...settings,
    create: [ipRecord],
    error: 6005,
  });
}
for (const positionClosed of [1, 255]) {
  await compare("ip-closed-" + positionClosed, preparePosition, {
    positionClosed,
    create: [ipRecord],
    error: 6023,
  });
}
for (const options of creationBudgets(124n)) {
  await compare("ip-budget-" + options.budget, preparePosition, {
    create: [ipRecord],
    ...options,
  });
}
// Vary the position address under the same layout. Recompute both
// the record address and the host witness from the signed position.
for (const subId of [0, 1, 3, 255, 256, 32767, 32768, 65535]) {
  const [address, bump] = await pda("iso", arr(margin), u32(3), u16(subId));
  const [record] = await pda("exec", arr(address));
  const instruction = c.getPreparePositionRecordInstruction({
    payer: governance,
    layout,
    margin,
    position: address,
    record,
  });
  for (const shards of [1, 2, 4, 8, 16, 32]) {
    await compare(`ip-sub-${subId}-${shards}`, instruction, {
      isolated: { address, bump, subId },
      shards,
      create: [record],
    });
  }
}
for (const shards of [0, 3, 5, 7, 9, 15, 17, 31, 33, 64, 65535]) {
  for (const q of [0n, -1n]) {
    await compare(`ip-count-${shards}-${q}`, preparePosition, {
      shards,
      q,
      create: [ipRecord],
      error: q ? 6023 : 6021,
    });
  }
}
const directory = (side: number, shard: number, level: number, path: bigint) =>
  pda(
    "rdir",
    u32(3),
    Uint8Array.of(side),
    u16(shard),
    Uint8Array.of(level),
    u64(path),
  );
for (const side of [0, 1, 2])
  for (const shard of [0, 7, 8]) {
    const [node] = await directory(side, shard, 10, 0n);
    await compare(
      `root-${side}-${shard}`,
      c.getPrepareDirectoryRootInstruction({
        payer: governance,
        layout,
        node,
        side,
        shard,
      }),
      { create: [node], error: side > 1 || shard >= 8 ? 6021 : undefined },
    );
  }
// Each supported layout accepts the highest in-range shard. The next
// index and a side other than bid/ask must fail after allocation.
for (const shards of [1, 2, 4, 8, 16, 32]) {
  for (const side of [0, 1, 255]) {
    for (const shard of [shards - 1, shards, 65535]) {
      if (shards === 8 && side < 2 && shard !== 65535) continue;
      const [node] = await directory(side, shard, 10, 0n);
      await compare(
        `root-bound-${shards}-${side}-${shard}`,
        c.getPrepareDirectoryRootInstruction({
          payer: governance,
          layout,
          node,
          side,
          shard,
        }),
        {
          shards,
          create: [node],
          error: side > 1 || shard >= shards ? 6021 : undefined,
        },
      );
    }
  }
}
const [budgetRoot] = await directory(0, 0, 10, 0n);
for (const options of creationBudgets(34n)) {
  await compare(
    "root-budget-" + options.budget,
    c.getPrepareDirectoryRootInstruction({
      payer: governance,
      layout,
      node: budgetRoot,
      side: 0,
      shard: 0,
    }),
    { create: [budgetRoot], ...options },
  );
}
const dirData = (bump: number, level: number, prefix: bigint, allocated = 2n) =>
  c.getRiskDirectoryEncoder().encode({
    version: 7,
    bump,
    market: 3,
    side: 0,
    shard: 1,
    level,
    prefix,
    allocated,
  });
for (const level of [9, 8, 4, 0]) {
  const parentPath = level === 9 ? 0n : 15n;
  const [parent, bump] = await directory(0, 1, level + 1, parentPath);
  for (const index of [0, 15, 16, 63, 64]) {
    const prefix = 64n * parentPath + BigInt(index);
    const [node] = await directory(0, 1, level, prefix);
    await compare(
      `child-${level}-${index}`,
      c.getPrepareDirectoryChildInstruction({
        payer: governance,
        parent,
        node,
        level,
        prefix,
      }),
      {
        records: [[parent, dirData(bump, level + 1, parentPath)]],
        create: [node],
        error: index >= (level === 9 ? 16 : 64) ? 6021 : undefined,
      },
    );
  }
}
// Exercise every directory bit, once with a mixed prior mask, and
// every remaining depth with a matching and a mismatching parent.
const mixed = 0xaa55aa55aa55aa55n;
async function childCase(
  name: string,
  level: number,
  parentLevel: number,
  parentPath: bigint,
  prefix: bigint,
  error?: number,
  options: Options = {},
) {
  const [parent, bump] = await directory(0, 1, parentLevel, parentPath);
  const [node] = await directory(0, 1, level, prefix);
  await compare(
    name,
    c.getPrepareDirectoryChildInstruction({
      payer: governance,
      parent,
      node,
      level,
      prefix,
    }),
    {
      records: [[parent, dirData(bump, parentLevel, parentPath, mixed)]],
      create: [node],
      error,
      ...options,
    },
  );
}
for (let j = 0; j < 64; j++)
  await childCase("child-bit-" + j, 0, 1, 2n, 128n + BigInt(j));
for (let level = 0; level <= 10; level++) {
  await childCase(
    "child-depth-" + level,
    level,
    level + 1,
    0n,
    1n,
    level === 10 ? 6021 : undefined,
  );
  await childCase(
    "child-other-parent-" + level,
    level,
    level + 2,
    0n,
    1n,
    6021,
  );
}
for (const options of creationBudgets(34n)) {
  await childCase(
    "child-budget-" + options.budget,
    0,
    1,
    2n,
    129n,
    undefined,
    options,
  );
}
for (const pageId of [
  -(1n << 63n),
  -65n,
  -64n,
  -1n,
  0n,
  1n,
  63n,
  64n,
  (1n << 63n) - 1n,
])
  for (const offset of [0n, 1n]) {
    const prefix = (pageId + (1n << 63n)) / 64n + offset;
    const [leaf, bump] = await directory(0, 1, 0, prefix);
    const [page] = await pda(
      "tick",
      u32(3),
      Uint8Array.of(0),
      u16(1),
      u64(pageId),
    );
    await compare(
      `page-${pageId}-${offset}`,
      c.getPrepareTickPageInstruction({
        payer: governance,
        leaf,
        page,
        pageId,
      }),
      {
        records: [[leaf, dirData(bump, 0, prefix)]],
        create: [page],
        error: offset ? 6021 : undefined,
      },
    );
  }
// Page emission follows both writes. A post-instruction rent error
// can keep the logged event while discarding every account change.
const [pageLeaf, leafBump] = await directory(0, 1, 0, 1n << 57n);
async function pageCase(pageId: bigint, options: Options = {}) {
  const [page] = await pda(
    "tick",
    u32(3),
    Uint8Array.of(0),
    u16(1),
    u64(pageId),
  );
  await compare(
    `page-bit-${pageId}-${options.budget ?? "funded"}`,
    c.getPrepareTickPageInstruction({
      payer: governance,
      leaf: pageLeaf,
      page,
      pageId,
    }),
    {
      records: [[pageLeaf, dirData(leafBump, 0, 1n << 57n, mixed)]],
      create: [page],
      rolledBack: options.rentFailure
        ? [[69, 204, 227, 145, 209, 167, 37, 156]]
        : [],
      ...options,
    },
  );
}
for (let bit = 0n; bit < 64n; bit++) await pageCase(bit);
for (const options of creationBudgets(4393n)) await pageCase(5n, options);
for (const status of [0, 1, 2])
  for (const confidenceBps of [0, 9999, 10000]) {
    await compare(
      `init-risk-${status}-${confidenceBps}`,
      c.getInitializeLocalRiskInstruction({ ...terms, risk, confidenceBps }),
      {
        status,
        create: [risk],
        error: status !== 0 || confidenceBps >= 10000 ? 6007 : undefined,
      },
    );
  }
for (const options of [
  ...creationBudgets(243n),
  { revision: 0n },
  { revision: high },
  {
    records: [
      [
        market,
        c.getMarketEncoder().encode({ ...termData, riskFeed: system }),
      ],
    ],
    error: 6007,
  },
] satisfies Options[]) {
  await compare(
    "risk-boundary-" + results.length,
    c.getInitializeLocalRiskInstruction({ ...terms, risk, confidenceBps: 1 }),
    { status: 0, create: [risk], ...options },
  );
}
const emptyRisk = {
  fundingIndex: 0n,
  fundingEpoch: 0n,
  sequence: 0n,
  sourceSequence: 0n,
};
for (const compressed of [false, true])
  for (const change of [
    {},
    { makers: [] },
    { makers: [1, 1] },
    { makers: [2, 1] },
    { makers: Array.from({ length: 32 }, (_, i) => i + 1) },
    { makers: Array.from({ length: 33 }, (_, i) => i + 1) },
    { impactAtoms: 0n },
    { hourlyCapBps: 10001 },
    { maxDeviationBps: 10001 },
    { universeRevision: 0n },
  ]) {
    const config = { ...params, ...change, compressed };
    const valid =
      Object.keys(change).length === 0 || config.makers.length === 32;
    await compare(
      "init-funding-" + results.length,
      c.getInitializeFundingInstruction({
        ...terms,
        risk,
        funding,
        accumulator,
        ...config,
      }),
      {
        create: [funding, accumulator],
        status: 0,
        snapshot: emptyRisk,
        error: valid ? undefined : 6029,
      },
    );
  }
// Exercise every transition between four-maker scan blocks and the last pair.
for (const index of [4, 8, 12, 16, 20, 24, 28, 31]) {
  const makers = Array.from({ length: 32 }, (_, i) => i + 1);
  makers[index] = makers[index - 1];
  await compare(
    "funding-duplicate-" + index,
    c.getInitializeFundingInstruction({
      ...terms,
      risk,
      funding,
      accumulator,
      ...params,
      makers,
    }),
    {
      create: [funding, accumulator],
      status: 0,
      snapshot: emptyRisk,
      error: 6029,
    },
  );
}
if (setupLayouts) {
  const cases: [string, Instruction, Options][] = [
    ["risk", c.getInitializeLocalRiskInstruction({ ...terms, risk, confidenceBps: 1 }),
      { status: 0, create: [risk] }],
    ["fund", c.getInitializeFundingInstruction({
      ...terms, risk, funding, accumulator, ...params,
    }), { status: 0, create: [funding, accumulator], snapshot: emptyRisk }],
  ];
  for (const [kind, ix, setup] of cases) {
    const { accounts, data: args } = ix;
    assert(accounts && args);
    const label = "setup-layout-" + kind + "-";
    const n = args.length;
    assert.equal(n, kind === "risk" ? 10 : 41);
    // Every truncation through the last declared maker, then three suffixes.
    const widths = [...Array.from({ length: n - 7 }, (_, i) => i + 8), n + 1, n + 32, n + 1024];
    for (const width of widths) {
      const data = new Uint8Array(width);
      data.set(args.slice(0, width));
      if (width > n) data.fill(0xa5, n);
      await compare(label + "bytes-" + width, { ...ix, data },
        { ...setup, error: width < n ? "InvalidInstructionData" : undefined });
    }
    for (const width of [8, n]) {
      const data = args.slice(0, width);
      for (let j = 0; j <= accounts.length; j++)
        await compare(label + width + "-count-" + j, { ...ix, data, accounts: accounts.slice(0, j) },
          { ...setup, error: j < accounts.length ? "NotEnoughAccountKeys" :
            width < n ? "InvalidInstructionData" : undefined });
      // Duplicate writable accounts are checked after the tuple is decoded.
      const extras = [
        ["extra", { address: key(57), role: 0 }, 6000],
        ["writable", { address: key(57), role: 1 }, 6000],
        ["payer", accounts[0], 2040],
        ["protocol", accounts[1], 6000],
        ["market", accounts[3], 6000],
        ["risk", accounts[5], 2040],
        ["system", accounts[accounts.length - 1], 6000],
      ] as const;
      for (const [name, extra, code] of extras)
        await compare(label + width + "-" + name, { ...ix, data, accounts: [...accounts, extra] },
          { ...setup, error: width < n ? "InvalidInstructionData" : code });
    }
    if (kind === "fund") {
      for (const count of [0, 1, 3]) {
        const data = Uint8Array.from(args);
        new DataView(data.buffer).setUint32(29, count, true);
        await compare(label + "makers-" + count, { ...ix, data },
          { ...setup, error: count === 0 ? 6029 : count === 1 ? undefined : "InvalidInstructionData" });
      }
      const data = Uint8Array.from(args);
      data[8] = 2;
      await compare(label + "invalid-bool", { ...ix, data }, { ...setup, error: "InvalidInstructionData" });
    }
  }
}

async function fundingSetup(
  name: string,
  change: Partial<typeof params>,
  options: Options = {},
) {
  await compare(
    name,
    c.getInitializeFundingInstruction({
      ...terms,
      risk,
      funding,
      accumulator,
      ...params,
      ...change,
    }),
    {
      create: [funding, accumulator],
      status: 0,
      snapshot: emptyRisk,
      ...options,
    },
  );
}
// Cover every legal length, including unsigned IDs on both sides of 2^31.
// Check a non-increasing pair at each possible final comparison.
for (let n = 1; n <= 32; n++) {
  const makers = Array.from({ length: n }, (_, i) =>
    n === 1 ? 0xffffffff : Math.floor((0xffffffff * i) / (n - 1)),
  );
  await fundingSetup("funding-length-" + n, {
    makers,
    compressed: n % 2 === 0,
    universeRevision: high,
    impactAtoms: 10n ** 15n,
    hourlyCapBps: 10000,
    maxDeviationBps: 10000,
  });
  if (n > 1) {
    makers[n - 1] = makers[n - 2];
    await fundingSetup("funding-last-" + n, { makers }, { error: 6029 });
  }
}
const fundingRent = rent(283n);
const setupRent = fundingRent + rent(150n);
for (const budget of [
  fundingRent - 1n,
  fundingRent,
  fundingRent + 1n,
  setupRent - 1n,
  setupRent,
  setupRent + 1n,
  setupRent + rent(0n) - 1n,
  setupRent + rent(0n),
]) {
  await fundingSetup("funding-budget-" + budget, {}, {
    budget,
    rentFailure: budget > setupRent && budget < setupRent + rent(0n),
    error: budget < setupRent ? 1 : undefined,
  });
}
for (const options of [
  { status: 1, error: 6007 },
  { snapshot: { ...emptyRisk, sequence: 1n }, error: 6004 },
  { snapshot: { ...emptyRisk, profile: 2 }, error: 6004 },
  { snapshot: { ...emptyRisk, fundingIndex: 1n }, error: 6031 },
  { snapshot: { ...emptyRisk, fundingIndex: 1n << 64n }, error: 6031 },
  { snapshot: { ...emptyRisk, fundingIndex: -1n }, error: 6031 },
  { snapshot: { ...emptyRisk, fundingEpoch: high }, error: 6031 },
]) {
  await fundingSetup("funding-state-" + results.length, {}, options);
}
await fundingSetup(
  "funding-impact-limit",
  { impactAtoms: 10n ** 15n + 1n },
  { error: 6029 },
);
const observations: Options[] = [
  // For the last cap the unscaled product exceeds u64. The stored cap
  // can encode that value even though initialization limits it to 9999.
  ...[0, 1, 9999, 65535].flatMap((confidenceBps) =>
    [9999n, 10001n, 999999999999999n, 10n ** 15n].flatMap((price) =>
      [0n, 1n].map((excess) => ({
        mark: {
          price,
          confidence: (price * BigInt(confidenceBps)) / 10000n + excess,
        },
        snapshot: { confidenceBps },
        error: excess ? 6017 : undefined,
      })),
    ),
  ),
  { mark: { price: 1n << 64n }, error: 6016 },
  { mark: { confidence: 1n << 64n }, error: 6017 },
  { mark: { time: -1n }, error: 6018 },
  { snapshot: { publishTime: -1n } },
  { snapshot: { sourceSequence: 0n, source: key(83) } },
  { snapshot: { nextFundingTime: -1n } },
  // Refresh reads a bounded vector. Initialization separately requires a
  // nonempty set. Include the zero-length wire image to check the first offset.
  ...Array.from({ length: 33 }, (_, n) => n).flatMap((n) =>
    [9999n, 10000n, 10001n].map((nextFundingTime) => ({
      records: [
        [
          funding,
          paddedFunding({
            ...fundingData,
            boundarySource: key(83),
            makers: Array.from({ length: n }, (_, i) => i + 1),
          }),
        ] as [Address, ReadonlyUint8Array],
      ],
      snapshot: { nextFundingTime },
    })),
  ),
  {},
  { mark: { confidence: 10001n }, error: 6017 },
  { mark: { confidence: (1n << 128n) - 1n }, error: 6017 },
  { mark: { price: 0n }, error: 6016 },
  { mark: { price: -1n }, error: 6016 },
  { mark: { price: 10n ** 15n + 1n }, error: 6016 },
  { mark: { slot: 10001n }, error: 6018 },
  { mark: { time: 10001n }, error: 6018 },
  { mark: { time: 9400n, slot: 6000n } },
  { mark: { time: 9399n }, error: 6018 },
  { mark: { slot: 5999n }, error: 6018 },
  { mark: { sequence: 0n }, error: 6016 },
  { mark: { sequence: 3n }, error: 6018 },
  { mark: { slot: 9000n }, snapshot: { publishSlot: 9001n }, error: 6018 },
  { snapshot: { source: key(83) }, error: 6018 },
  { snapshot: { source: key(83), configRevision: 4n } },
  { snapshot: { sequence: high }, error: 6010 },
  { snapshot: { nextFundingTime: 9999n } },
  { snapshot: { nextFundingTime: 10000n } },
  {
    snapshot: { settlementStatus: 1, defaultEpoch: 1n, isolatedDefault: true },
  },
];
for (const profile of [1, 2])
  for (const o of observations) {
    if (profile === 1 && o.records) continue; // Funding record only appears in profile 2.
    const accounts = { domain, market, marketState, risk, feed };
    const ix =
      profile === 1
        ? c.getRefreshRiskSnapshotInstruction(accounts)
        : c.getRefreshFundingMarkInstruction({ ...accounts, funding });
    await compare(`observe-${profile}-${results.length}`, ix, {
      ...o,
      snapshot: {
        profile,
        publishSlot: 5900n,
        publishTime: 9300n,
        ...o.snapshot,
      },
    });
  }
if (refreshOnly) {
  const input = { domain, market, marketState, risk, feed };
  const clock = { slot: 50000, unixTime: now };
  for (const profile of [1, 2]) {
    const ix =
      profile === 1
        ? c.getRefreshRiskSnapshotInstruction(input)
        : c.getRefreshFundingMarkInstruction({ ...input, funding });
    if (refreshLayouts) {
      const good: Instruction = ix;
      const { accounts: base, data: selector } = good;
      assert(base && selector?.length === 8 && base.length === profile + 4);
      const snapshot = { profile, publishSlot: 45900n, publishTime: 9300n, sequence: 4n };
      const initial = { clock, snapshot, mark: { slot: 50000n } };
      const label = "refresh-layout-" + profile + "-";
      const extra = { address: key(57), role: 0 } as const;
      for (const n of [8, 9, 16, 32, 1032]) {
        const data = new Uint8Array(n);
        data.set(selector);
        data.fill(0xa5, 8);
        for (let i = 0; i <= base.length; i++)
          await compare(label + n + "-count-" + i,
            { ...good, data, accounts: base.slice(0, i) },
            { ...initial, error: i < base.length ? "NotEnoughAccountKeys" : undefined });
        await compare(label + n + "-extra",
          { ...good, data, accounts: [...base, extra] }, { ...initial, error: 6000 });
        await compare(label + n + "-repeat",
          { ...good, data, accounts: [...base, base[0]] }, { ...initial, error: 6000 });
      }
      // Declared constraints run before the surplus account refusal.
      await compare(label + "wrong-profile", { ...good, accounts: [...base, extra] },
        { ...initial, snapshot: { ...snapshot, profile: 3 - profile }, error: 6004 });
      await compare(label + "wrong-feed",
        { ...good, accounts: [...base.slice(0, -1), { address: key(58), role: 0 }, extra] },
        { ...initial, error: 6016 });
      continue;
    }
    const edges: Options[] = [
      { mark: { slot: 46000n, time: 9400n } },
      { mark: { slot: 45999n }, error: 6018 },
      { mark: { time: 9399n }, error: 6018 },
      { mark: { slot: 50001n }, error: 6018 },
      // Multiple simultaneous failures, with a full risk sequence.
      { mark: { price: 0n, confidence: high, time: -1n }, error: 6016 },
      { mark: { confidence: high, time: -1n }, error: 6017 },
      { mark: { sequence: 3n }, error: 6018 },
      { error: 6010 },
    ];
    for (const [i, edge] of edges.entries()) {
      await compare(`refresh-clock-${profile}-${i}`, ix, {
        clock,
        snapshot: {
          profile,
          publishSlot: 45900n,
          publishTime: 9300n,
          sequence: i < 4 ? 4n : high,
        },
        mark: { slot: 50000n, ...edge.mark },
        error: edge.error,
      });
    }
  }
}

if (refreshOnly && !refreshLayouts) {
  const input = { domain, market, marketState, risk, feed };
  const clock = { slot: 50000, unixTime: now };
  // Carry both images across a boundary. Each step uses fresh signed banks.
  const ix = c.getRefreshFundingMarkInstruction({ ...input, funding });
  for (const count of [1, 16, 32]) {
    const carry = new Map<Address, ReadonlyUint8Array>([
      [
        risk,
        c.getMarketRiskEntryEncoder().encode({
          ...riskData,
          profile: 2,
          publishTime: 9900n,
          nextFundingTime: BigInt(now),
          sequence: high - 3n,
          settlementStatus: 1,
          defaultEpoch: 1n,
          isolatedDefault: true,
        }),
      ],
      [
        funding,
        paddedFunding({
          ...fundingData,
          makers: Array.from({ length: count }, (_, i) => i + 1),
        }),
      ],
    ]);
    const step = async (
      label: string,
      offset: number,
      sequence: bigint,
      error?: number,
    ) => {
      const slot = clock.slot + offset * 3;
      const unixTime = clock.unixTime + offset;
      await compare(`refresh-boundary-${count}-${label}`, ix, {
        clock: { slot, unixTime },
        carry,
        mark: {
          slot: BigInt(slot - 1),
          time: BigInt(unixTime - 1),
          sequence,
          price: markData.price + sequence,
          confidence: error === 6017 ? high : markData.confidence,
        },
        error,
      });
    };
    await step("before", -1, 4n);
    await step("duplicate", -1, 4n, 6018);
    await step("at", 0, 5n);
    await step("confidence", 1, 6n, 6017);
    await step("after", 1, 6n);
    await step("exhausted", 2, 7n, 6010);
    const f = c.getMarketFundingDecoder().decode(carry.get(funding)!);
    assert.equal(f.boundarySequence, 5n);
    assert.equal(f.boundaryPrice, markData.price + 5n);
    assert.equal(f.boundaryPublished, BigInt(now - 1));
    assert.equal(f.boundaryAccepted, BigInt(now));
    assert.equal(f.latestAccepted, BigInt(now + 1));
    assert.equal(f.latestAcceptedSlot, BigInt(clock.slot + 3));
    const r = c.getMarketRiskEntryDecoder().decode(carry.get(risk)!);
    assert.equal(r.sequence, high);
    assert.equal(r.sourceSequence, 6n);
    assert.equal(r.isolatedDefault, true);
  }
}
const [insurance, ib] = await pda("ins", u32(3));
const [fees, feesBump] = await pda("fee", u32(3), u16(0));
const [budget, bb] = await pda("exposure_cap", u32(3), u16(0));
const counterKeys = await Promise.all(
  [0, 1, 2, 3].map((i) => pda("fee_counter", arr(market), Uint8Array.of(i))),
);
const counters = counterKeys.map(([k]) => k);
for (const [status, revision, funded, assigned, missing, error] of [
  [0, 5, 1, 1, 0, 0],
  [3, 5, 1, 1, 0, 0],
  [1, 5, 1, 1, 0, 6007],
  [2, 5, 1, 1, 0, 6007],
  [0, 4, 1, 1, 0, 6007],
  [0, 5, 0, 1, 0, 6013],
  [0, 5, 1, 0, 0, 6011],
  [0, 5, 1, 2, 0, 6011],
  [0, 5, 1, 1, 1, 6013],
  [0, 5, 1, 1, 2, 6028],
  [0, 5, 1, 1, 3, 6008],
  [0, 5, 1, 1, 4, 6013],
  [0, 5, 1, 1, 5, 6020],
  [0, 5, 1, 1, 6, 6019],
  [0, 5, 1, 1, 7, 6018],
  [0, 5, 1, 1, 8, 6010],
  [3, 5, 1, 1, 9, 0],
]) {
  const witnesses = [...counters].reverse();
  if (missing === 1) witnesses.pop();
  if (missing === 2) witnesses.push(delegate);
  if (missing === 3) witnesses.push(counters[0]);
  const records: [Address, ReadonlyUint8Array][] = [
    [
      insurance,
      c.getMarketInsuranceEncoder().encode({
        version: 7,
        bump: ib,
        market,
        vault,
        vaultBump: vb,
        signerBump: sb,
        funded,
        sequence: 1n,
      }),
    ],
    [
      fees,
      c.getFeeLaneEncoder().encode({
        version: 7,
        bump: feesBump,
        market,
        shard: 0,
        protocolAtoms: 1n,
        insuranceAtoms: 0n,
        insuranceCarry: 1,
        sequence: 1n,
      }),
    ],
    [
      budget,
      c.getExposureBudgetEncoder().encode({
        version: 7,
        bump: bb,
        market,
        maximum: 1n,
        makerStressBps: 10000,
        riskRevision: 5n,
        assigned,
        sequence: 1n,
      }),
    ],
  ];
  for (const [shard, [address, bump]] of counterKeys.entries())
    records.push([
      address,
      c.getFeeCounterEncoder().encode({
        version: 7,
        bump,
        market,
        shard,
        pendingAtoms: 2n,
        pendingFills: missing === 4 && shard === 3 ? 3n : 1n,
      }),
    ]);
  await compare(
    "activate-" + results.length,
    c.getActivateLocalMarketInstruction({
      ...terms,
      risk,
      insurance,
      fees,
      budget,
      layout,
      revision,
      readonlyWitnesses: witnesses,
    }),
    {
      status,
      records,
      error: error || undefined,
      snapshot: {
        settlementStatus: missing === 5 ? 1 : 0,
        nextFundingTime: missing === 6 ? BigInt(now) : BigInt(now + 1),
        configRevision: missing === 7 ? 4n : 5n,
        sequence: missing === 8 ? high : 2n,
        profile: missing === 9 ? 2 : 1,
      },
    },
  );
  if (status !== 0 || revision !== 5 || error || missing) continue;
  const activate = (readonlyWitnesses: Address[], revision: bigint = 5n) =>
    c.getActivateLocalMarketInstruction({
      ...terms,
      risk,
      insurance,
      fees,
      budget,
      layout,
      revision,
      readonlyWitnesses,
    });
  // Every step uses fresh signed v1 banks. Only previously compared account
  // data crosses this boundary. Accounts outside the map are fixed fixtures.
  if (revisionsOnly) {
    for (const profile of [1, 2]) {
      const reader = { domain, market, marketState, risk, feed };
      const refresh =
        profile === 1
          ? c.getRefreshRiskSnapshotInstruction(reader)
          : c.getRefreshFundingMarkInstruction({ ...reader, funding });
      for (const mode of ["configure", "restrict", "exhausted", "default"]) {
        const restrict = mode === "restrict";
        const blocked = mode === "default";
        const full = mode === "exhausted";
        const initial = {
          ...riskData,
          profile,
          sequence: full ? high - 1n : 4n,
          settlementStatus: blocked ? 1 : 0,
          defaultEpoch: blocked ? 1n : 0n,
          isolatedDefault: blocked,
        };
        const carry = new Map<Address, ReadonlyUint8Array>([
          [market, c.getMarketEncoder().encode(termData)],
          [
            marketState,
            c.getMarketStateEncoder().encode({
              ...stateData,
              status: restrict ? 2 : 0,
            }),
          ],
          [risk, c.getMarketRiskEntryEncoder().encode(initial)],
          [funding, paddedFunding(fundingData)],
        ]);
        const readState = () =>
          c.getMarketStateDecoder().decode(carry.get(marketState)!);
        const readRisk = () =>
          c.getMarketRiskEntryDecoder().decode(carry.get(risk)!);
        const step = async (
          label: string,
          ix: Instruction,
          options: Options = {},
        ) => {
          await compare(`revision-${profile}-${mode}-${label}`, ix, {
            ...options,
            carry,
            records,
          });
          const image = readRisk();
          for (const field of [
            "fundingIndex",
            "fundingEpoch",
            "nextFundingTime",
            "settlementStatus",
            "riskPolicyVersion",
            "defaultEpoch",
            "crossHolds",
            "isolatedDefault",
          ] as const)
            assert.equal(image[field], initial[field], label + " " + field);
        };
        const edit = restrict
          ? c.getSetMarketStatusInstruction({
              ...terms,
              revision: 5n,
              status: 3,
            })
          : c.getConfigureMarketInstruction({
              ...terms,
              revision: 5n,
              riskFeed: feed,
              initialBps: 900,
              maintenanceBps: 400,
            });
        await step("edit", edit);
        assert.equal(readState().revision, 6n);
        assert.equal(readRisk().configRevision, 5n);
        await step("old", activate(counters, 5n), { error: 6007 });
        await step("before-refresh", activate(counters, 6n), {
          error: blocked ? 6020 : 6018,
        });
        await step("duplicate-publication", refresh, {
          mark: { sequence: initial.sourceSequence },
          error: 6018,
        });
        await step("refresh", refresh);
        assert.equal(readRisk().configRevision, 6n);
        assert.equal(readRisk().sequence, initial.sequence + 1n);
        assert.equal(readRisk().initialBps, restrict ? 1000 : 900);
        assert.equal(readRisk().maintenanceBps, restrict ? 500 : 400);
        await step("still-old", activate(counters, 5n), { error: 6007 });
        await step("current", activate(counters, 6n), {
          error: blocked ? 6020 : full ? 6010 : undefined,
        });
        if (full || blocked) {
          assert.equal(readState().revision, 6n);
          assert.equal(readState().status, 0);
          assert.equal(readRisk().configRevision, 6n);
          assert.equal(readRisk().sequence, initial.sequence + 1n);
          continue;
        }
        assert.equal(readState().status, 2);
        assert.equal(readState().revision, 7n);
        assert.equal(readRisk().configRevision, 7n);
        assert.equal(readRisk().sequence, initial.sequence + 2n);
        await step(
          "maintenance",
          c.getReviseMarketMaintenanceInstruction({
            ...terms,
            risk,
            expectedRevision: 7n,
            maintenanceBps: 350,
          }),
        );
        assert.equal(readState().revision, 8n);
        assert.equal(readRisk().configRevision, 8n);
        assert.equal(readRisk().maintenanceBps, 350);
        assert.equal(readRisk().sequence, initial.sequence + 3n);
      }
    }
    continue;
  }
  // The original success above uses the reverse order.
  const orders = (xs: Address[]): Address[][] =>
    xs.length === 0
      ? [[]]
      : xs.flatMap((x, i) =>
          orders(xs.filter((_, j) => i !== j)).map((tail) => [x, ...tail]),
        );
  const permutations = orders(counters);
  assert.equal(permutations.length, 24);
  for (const [i, order] of permutations.entries()) {
    if (order.every((v, k) => witnesses[k] === v)) continue;
    await compare("activate-order-" + i, activate(order), { status, records });
  }
  const scaleLimit = ((1n << 127n) - 1n) / 1000000n;
  if (activationLayouts) {
    const good: Instruction = activate(counters);
    const args = good.data;
    const base = good.accounts;
    assert(args && base && base.length === 14 && args.length === 16);
    const message = (n: number) => {
      const data = new Uint8Array(n);
      data.set(args.slice(0, n));
      if (n > 16) data.fill(0xa5, 16);
      return data;
    };
    const label = "activation-layout-";
    for (const n of [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 51, 144, 1040])
      await compare(label + "bytes-" + n, { ...good, data: message(n) },
        { records, status, error: n < 16 ? "InvalidInstructionData" : undefined });
    for (let n = 0; n <= base.length; n++)
      for (const size of [8, 16])
        await compare(`${label}count-${n}-${size}`,
          { ...good, accounts: base.slice(0, n), data: message(size) },
          { records, status, error: n < 10 ? "NotEnoughAccountKeys" :
            size < 16 ? "InvalidInstructionData" : n < 14 ? 6013 : undefined });
    // Duplicates within the remaining accounts differ from including
    // one of the declared market accounts in place of a required counter.
    const orders: [string, Address[], number][] = [
      ["repeat", [...counters, counters[0]], 6008],
      ["extra", [...counters, key(57)], 6028],
      ["repeat-missing", [counters[0], counters[0]], 6008],
      ["missing", [...counters.slice(1), key(56)], 6013],
      ["alias", [...counters.slice(1), market], 6013],
    ];
    for (const size of [8, 16, 21])
      for (const [variant, order, code] of orders)
        await compare(`${label}${variant}-${size}`, { ...activate(order), data: message(size) },
          { records, status, error: size < 16 ? "InvalidInstructionData" : code });
  } else if (activationOnly) {
    // Keep the four slots but repeat an earlier counter in every possible pair.
    for (let i = 1; i < counters.length; i++) {
      for (let j = 0; j < i; j++) {
        const order = [...counters];
        order[i] = order[j];
        await compare(`activate-repeat-${j}-${i}`, activate(order), {
          status,
          records,
          error: 6008,
        });
      }
    }
    for (const [shard, [addr, bump]] of counterKeys.entries()) {
      for (const valid of [true, false]) {
        const witness = c.getFeeCounterEncoder().encode({
          version: 7,
          bump,
          market,
          shard,
          pendingAtoms: high - 1n,
          pendingFills: valid ? 1n : high,
        });
        await compare(`activate-fees-${shard}-${valid}`, activate(counters), {
          status,
          records: [...records.filter(([k]) => k !== addr), [addr, witness]],
          error: valid ? undefined : 6013,
        });
      }
    }
    // Hold the account schema fixed while two economic guards disagree.
    const priority: [string, number, Options][] = [
      ["status-hold", 6007, { status: 2, snapshot: { settlementStatus: 1 } }],
      ["hold-stale", 6020, { snapshot: { settlementStatus: 1, sequence: 0n } }],
      [
        "revision-due",
        6018,
        { snapshot: { configRevision: 4n, nextFundingTime: 0n } },
      ],
      [
        "publication-due",
        6018,
        { snapshot: { publishTime: -1n, nextFundingTime: 0n } },
      ],
      [
        "deadline-policy",
        6019,
        { snapshot: { nextFundingTime: 0n, riskPolicyVersion: 0n } },
      ],
      [
        "policy-scale",
        6020,
        { snapshot: { riskPolicyVersion: 0n, price: scaleLimit + 1n } },
      ],
      [
        "scale-margin",
        6010,
        { snapshot: { price: scaleLimit + 1n, initialBps: 10001 } },
      ],
      ["price-counter", 6007, { snapshot: { price: 0n, sequence: high } }],
      [
        "margin-counter",
        6007,
        { snapshot: { maintenanceBps: 10001, sequence: high } },
      ],
      [
        "both-counters",
        6010,
        { revision: high, snapshot: { configRevision: high, sequence: high } },
      ],
    ];
    for (const [label, error, values] of priority)
      await compare(
        "activate-priority-" + label,
        activate(counters, values.revision),
        { status, records, ...values, error },
      );
  }
  for (const sign of [1n, -1n]) {
    for (const extra of [0n, 1n]) {
      await compare(`activate-index-${sign}-${extra}`, activate(counters), {
        status,
        records,
        snapshot: { fundingIndex: sign * (10n ** 21n + extra) },
        error: extra ? 6007 : undefined,
      });
      await compare(`activate-scale-${sign}-${extra}`, activate(counters), {
        status,
        records,
        snapshot: { price: sign * (scaleLimit + extra) },
        error: extra ? 6010 : 6007,
      });
    }
  }
  for (const price of [0n, 1n, 10n ** 15n, 10n ** 15n + 1n]) {
    await compare("activate-price-" + price, activate(counters), {
      status,
      records,
      snapshot: { price },
      error: price && price <= 10n ** 15n ? undefined : 6007,
    });
  }
  // The snapshot is live through the inclusive publication bounds. The
  // next funding deadline must still be strictly in the future.
  const activationEdges: Options[] = [
    { snapshot: { publishSlot: 6000n, publishTime: 9400n } },
    { snapshot: { publishSlot: 5999n }, error: 6018 },
    { snapshot: { publishSlot: 10001n }, error: 6018 },
    { snapshot: { publishTime: 9399n }, error: 6018 },
    { snapshot: { publishTime: 10001n }, error: 6018 },
    { snapshot: { publishTime: -1n }, error: 6018 },
    { snapshot: { nextFundingTime: -1n }, error: 6019 },
    { snapshot: { nextFundingTime: (1n << 63n) - 1n } },
    { snapshot: { profile: 0 }, error: 6018 },
    { snapshot: { profile: 3 }, error: 6018 },
    { snapshot: { sequence: 0n }, error: 6018 },
    { snapshot: { riskPolicyVersion: 0n }, error: 6020 },
    { snapshot: { maintenanceBps: 9999, initialBps: 10000 } },
    { snapshot: { maintenanceBps: 10000, initialBps: 10000 }, error: 6007 },
    { snapshot: { maintenanceBps: 1001, initialBps: 1000 }, error: 6007 },
    { snapshot: { initialBps: 10001 }, error: 6007 },
  ];
  for (const [i, edge] of activationEdges.entries()) {
    await compare("activate-edge-" + i, activate(counters), {
      status,
      records,
      ...edge,
    });
  }
  await compare("activate-last-increments", activate(counters, high - 1n), {
    status,
    records,
    revision: high - 1n,
    snapshot: { configRevision: high - 1n, sequence: high - 1n },
  });
  await compare("activate-revision-exhausted", activate(counters, high), {
    status,
    records,
    revision: high,
    snapshot: { configRevision: high },
    error: 6010,
  });
  for (const [pendingAtoms, pendingFills] of [
    [0n, 0n],
    [0n, 1n],
    [1n, 0n],
    [high, high],
  ]) {
    const [addr, bump] = counterKeys[3];
    const witness = c.getFeeCounterEncoder().encode({
      version: 7,
      bump,
      market,
      shard: 3,
      pendingAtoms,
      pendingFills,
    });
    await compare(
      `activate-counter-${pendingAtoms}-${pendingFills}`,
      activate(counters),
      {
        status,
        records: [...records.filter(([k]) => k !== addr), [addr, witness]],
        error: pendingAtoms === pendingFills ? undefined : 6013,
      },
    );
  }
}
const [reporterRole, rrb] = await pda(
  "role",
  u16(0),
  u32(3),
  Uint8Array.of(1),
  arr(gov.address),
);
const previous = {
  version: 7,
  bump: ab,
  market,
  epoch: 1n,
  sequence: 0n,
  acceptedAt: 0n,
  lastRate: 0n,
  integral: 0n,
  coverage: 0,
  observedSlot: 0n,
  observedTime: 0n,
  lastDigest: new Uint8Array(32),
};
const prices = {
  epoch: 1n,
  sequence: 0n,
  observedSlot: 10000n,
  observedTime: 10000n,
  oracleSequence: 3n,
  oracleSource: feed,
  universeRevision: 1n,
  impactAtoms: 150n,
  lots: 2n,
  bidDepth: 2n,
  askDepth: 2n,
  bidGross: 201n,
  askGross: 210n,
  routeDigest: new Uint8Array(32).fill(61),
};
const reporterData = {
  version: 7,
  bump: rrb,
  domain,
  key: gov.address,
  market: 3,
  tag: 1,
  expiry: 10001n,
  enabled: 1,
};
if (samplesOnly) {
  // Every attempt has its own signed bank. Only the accepted accumulator
  // data crosses attempts. The role variants are alternate input fixtures.
  for (const compressed of [true, false]) {
    const hold = compressed ? 10 : 60;
    const period = compressed ? 60 : 3600;
    for (const count of [1, 32]) {
      for (const gap of [hold - 1, hold, hold + 1]) {
        const prefix = `history-${period}-${count}-${gap}`;
        const carry = new Map<Address, ReadonlyUint8Array>([
          [accumulator, c.getFundingAccumulatorEncoder().encode(previous)],
        ]);
        const cfg = paddedFunding({
          ...fundingData,
          compressed,
          makers: Array.from({ length: count }, (_, i) => i + 1),
        });
        const read = () =>
          c.getFundingAccumulatorDecoder().decode(carry.get(accumulator)!);
        const attempt = async (
          name: string,
          sequence: bigint,
          offset: number,
          slotDelta: number,
          timeDelta: number,
          error?: number,
          role: Partial<typeof reporterData> = {},
        ) => {
          const ix = c.getSamplePremiumInstruction({
            reporter: governance,
            domain,
            market,
            marketState,
            role: reporterRole,
            risk,
            funding,
            accumulator,
            ...prices,
            sequence,
            observedSlot: BigInt(49998 + slotDelta),
            observedTime: BigInt(now - 2 + timeDelta),
          });
          await compare(prefix + "-" + name, ix, {
            error,
            carry,
            clock: { slot: 50000 + 2 * offset, unixTime: now + offset },
            snapshot: {
              profile: 2,
              publishSlot: 49996n,
              publishTime: BigInt(now - 4),
              nextFundingTime: BigInt(now + period - 5),
            },
            records: [
              [funding, cfg],
              [
                reporterRole,
                c.getRoleEncoder().encode({
                  ...reporterData,
                  expiry: BigInt(now + gap + 2),
                  ...role,
                }),
              ],
            ],
          });
        };
        await attempt("initial", 0n, 0, 0, 0);
        const first = read();
        assert.equal(first.sequence, 1n);
        assert.equal(first.acceptedAt, BigInt(now));
        assert.equal(first.coverage, 0);
        assert.notEqual(first.lastRate, 0n);
        await attempt("same-acceptance", 1n, 0, 1, 1, 6031);
        await attempt("old-sequence", 0n, gap, 1, 1, 6031);
        await attempt("same-slot", 1n, gap, 0, 1, 6031);
        await attempt("same-time", 1n, gap, 1, 0, 6031);
        await attempt("old-slot", 1n, gap, -1, 1, 6031);
        await attempt("old-time", 1n, gap, 1, -1, 6031);
        await attempt("expired", 1n, gap, 1, 1, 6001, {
          expiry: BigInt(now + gap),
        });
        await attempt("disabled", 1n, gap, 1, 1, 6001, { enabled: 0 });
        assert.deepEqual(read(), first);
        // Identical depth and digest are allowed once both clocks advance.
        await attempt("next", 1n, gap, 1, 1);
        const second = read();
        assert.equal(second.sequence, 2n);
        assert.equal(second.coverage, Math.min(gap, hold));
        assert.equal(second.integral, BigInt(second.coverage) * first.lastRate);
        assert.equal(second.observedSlot, 49999n);
        assert.equal(second.observedTime, BigInt(now - 1));
        await attempt("old-again", 1n, gap + 1, 2, 2, 6031);
        await attempt("third", 2n, gap + 1, 2, 2);
        const third = read();
        assert.equal(third.sequence, 3n);
        assert.equal(third.coverage, second.coverage + 1);
        assert.equal(third.integral, second.integral + second.lastRate);
      }
    }
  }
}
// Reporter time and slot are independent. Check each comparison against
// the clock, oracle, newest accepted mark and previous nonempty report.
const publicationCases: {
  report?: Partial<typeof prices>;
  mark?: Partial<typeof fundingData>;
  risk?: Partial<typeof riskData>;
  prior?: Partial<typeof previous>;
  error?: number;
}[] = [
  { report: { observedSlot: 9200n }, risk: { publishSlot: 9200n } },
  { report: { observedSlot: 9199n }, risk: { publishSlot: 9199n }, error: 6030 },
  { report: { observedTime: 9880n }, risk: { publishTime: 9880n } },
  { report: { observedTime: 9879n }, risk: { publishTime: 9879n }, error: 6030 },
  { report: { observedTime: 10001n }, error: 6030 },
  { risk: { publishSlot: 9200n, publishTime: 9880n } },
  { risk: { publishSlot: 9199n }, error: 6030 },
  { risk: { publishTime: 9879n }, error: 6030 },
  { risk: { publishSlot: 10001n }, error: 6030 },
  { risk: { publishTime: 10001n }, error: 6030 },
  { risk: { nextFundingTime: 10000n }, error: 6019 },
  { risk: { nextFundingTime: 10001n } },
  { risk: { sourceSequence: 0n }, error: 6018 },
  { risk: { configRevision: 4n }, error: 6018 },
  { risk: { source: delegate }, error: 6018 },
  { risk: { fundingEpoch: 2n }, error: 6031 },
  { risk: { fundingIndex: 10n ** 21n + 1n }, error: 6010 },
  { risk: { fundingIndex: -(10n ** 21n) - 1n }, error: 6010 },
  { prior: { observedSlot: 9999n, observedTime: 9999n } },
  { prior: { observedSlot: 10000n, observedTime: 9999n }, error: 6031 },
  { prior: { observedSlot: 9999n, observedTime: 10000n }, error: 6031 },
  {
    prior: { observedSlot: 10000n, observedTime: 10000n, lastDigest: new Uint8Array(32) },
  },
];
for (let n = 0; n <= 32; n++) {
  const makers = Array.from({ length: n }, (_, i) => i + 1);
  publicationCases.push(
    { mark: { makers, latestAccepted: 10000n, latestAcceptedSlot: 10000n } },
    { mark: { makers, latestAccepted: 10001n }, error: 6030 },
    { mark: { makers, latestAcceptedSlot: 10001n }, error: 6030 },
  );
}
// Each byte of the new digest must reach both the accumulator and event.
// Any one nonzero byte of the old digest requires strictly newer times.
for (let offset = 0; offset < 32; offset++) {
  const routeDigest = new Uint8Array(32);
  routeDigest[offset] = 1 << (offset % 8);
  const lastDigest = new Uint8Array(32);
  lastDigest[31 - offset] = 128 >> (offset % 8);
  publicationCases.push(
    {
      report: { routeDigest },
      prior: { lastDigest, observedSlot: 9999n, observedTime: 9999n },
    },
    {
      report: { routeDigest },
      prior: { lastDigest, observedSlot: 9999n, observedTime: 10000n },
      error: 6031,
    },
  );
}
for (const [index, test] of publicationCases.entries()) {
  const prior = {
    ...previous,
    sequence: 1n,
    acceptedAt: 9999n,
    lastDigest: new Uint8Array(32).fill(1),
    ...test.prior,
  };
  await compare(
    `sample-publication-${index}`,
    c.getSamplePremiumInstruction({
      reporter: governance,
      domain,
      market,
      marketState,
      role: reporterRole,
      risk,
      funding,
      accumulator,
      ...prices,
      sequence: prior.sequence,
      ...test.report,
    }),
    {
      error: test.error,
      snapshot: { profile: 2, nextFundingTime: 10800n, ...test.risk },
      records: [
        [funding, paddedFunding({ ...fundingData, ...test.mark })],
        [accumulator, c.getFundingAccumulatorEncoder().encode(prior)],
        [reporterRole, c.getRoleEncoder().encode(reporterData)],
      ],
    },
  );
}
const depthReports: [Partial<typeof prices>, number?][] = [
  [{}],
  [{ bidGross: 199n, askGross: 201n }],
  [{ bidGross: 180n, askGross: 190n }],
  [{ bidGross: 210n, askGross: 209n }, 6029],
  [{ bidGross: 149n }, 6029],
  [{ bidGross: 150n, askGross: 150n }],
  [{ bidGross: 250n, askGross: 250n }],
  [{ bidGross: 150n, askGross: 250n }],
  [{ bidDepth: 200000000n, askDepth: 200000000n }],
  [{ bidDepth: 200000001n }, 6029],
  [{ askDepth: 200000001n }, 6029],
  [{ bidGross: high, askGross: high }, 6029],
  [{ askGross: 251n }, 6029],
  [{ lots: 1n }, 6029],
  [{ bidDepth: 1n }, 6029],
  [{ askDepth: 1n }, 6029],
  [{ impactAtoms: 151n }, 6029],
  [{ universeRevision: 2n }, 6029],
  [{ oracleSequence: 4n }, 6029],
  [{ oracleSource: delegate }, 6029],
  [{ routeDigest: new Uint8Array(32) }, 6029],
  [{ observedSlot: 10001n }, 6030],
  [{ observedTime: 9879n }, 6030],
  [{ sequence: 1n }, 6031],
  [{ epoch: 0n }, 6031],
];
for (const [report, error] of depthReports) {
  await compare(
    "sample-" + results.length,
    c.getSamplePremiumInstruction({
      reporter: governance,
      domain,
      market,
      marketState,
      role: reporterRole,
      risk,
      funding,
      accumulator,
      ...prices,
      ...report,
    }),
    {
      error,
      snapshot: { profile: 2, nextFundingTime: 10800n },
      records: [
        [accumulator, c.getFundingAccumulatorEncoder().encode(previous)],
        [reporterRole, c.getRoleEncoder().encode(reporterData)],
      ],
    },
  );
}
for (const [elapsed, expiry, expected] of [
  [1, 10001, 0],
  [61, 10001, 0],
  [500, 10001, 0],
  [0, 10001, 6031],
  [1, 10000, 6001],
]) {
  await compare(
    "segment-" + results.length,
    c.getSamplePremiumInstruction({
      reporter: governance,
      domain,
      market,
      marketState,
      role: reporterRole,
      risk,
      funding,
      accumulator,
      ...prices,
      sequence: 1n,
    }),
    {
      error: expected || undefined,
      snapshot: { profile: 2, nextFundingTime: 10800n },
      records: [
        [
          accumulator,
          c.getFundingAccumulatorEncoder().encode({
            ...previous,
            acceptedAt: BigInt(now - elapsed),
            sequence: 1n,
            lastRate: -123456789012345n,
            lastDigest: new Uint8Array(32).fill(1),
          }),
        ],
        [reporterRole, c.getRoleEncoder().encode({ ...reporterData, expiry })],
      ],
    },
  );
}
// With the minimum price one subatom per lot, 100 atoms need all
// 100 million lots. Vary the gross by a single atom at either edge.
// The top endpoint exercises a quotient of exactly one rate unit.
for (const [impactAtoms, maxDeviationBps, gross, error] of [
  [100n, 0, 100n, undefined],
  [100n, 0, 101n, 6029],
  [100n, 10000, 99n, 6029],
  [100n, 10000, 100n, undefined],
  [100n, 10000, 199n, undefined],
  [100n, 10000, 200n, undefined],
  [100n, 10000, 201n, 6029],
  [100n, 10001, 100n, 6029],
  [101n, 10000, 101n, 6029],
] as const) {
  const lots = impactAtoms * 1000000n;
  await compare(
    `sample-limits-${impactAtoms}-${maxDeviationBps}-${gross}`,
    c.getSamplePremiumInstruction({
      reporter: governance,
      domain,
      market,
      marketState,
      role: reporterRole,
      risk,
      funding,
      accumulator,
      ...prices,
      impactAtoms,
      lots,
      bidDepth: lots,
      askDepth: lots,
      bidGross: gross,
      askGross: gross,
    }),
    {
      error,
      snapshot: { profile: 2, nextFundingTime: 10800n, price: 1n },
      records: [
        [funding, paddedFunding({ ...fundingData, impactAtoms, maxDeviationBps })],
        [accumulator, c.getFundingAccumulatorEncoder().encode(previous)],
        [reporterRole, c.getRoleEncoder().encode(reporterData)],
      ],
    },
  );
}
// Both signs exercise a non-integral premium whose scaled numerator
// exceeds 128 bits. An additional lot must be refused even with depth.
const rateScale = 10n ** 21n;
for (const price of [800000000000001n, 999999999999999n, 1000000000000000n]) {
  const impactAtoms = 10n ** 15n;
  const required = (impactAtoms * 1000000n + price - 1n) / price;
  for (const extra of [0n, 1n]) {
    const lots = required + extra;
    for (const direction of [1n, -1n]) {
      const mid = price * lots;
      const gross =
        (mid * (10000n + direction * 1234n)) / (10000n * 1000000n) + 1n;
      const distance = direction * (gross * 1000000n - mid);
      assert(distance * rateScale >= 1n << 128n);
      assert((distance * rateScale) % mid !== 0n || price === 10n ** 15n);
      await compare(
        `sample-wide-${price}-${direction}-${extra}`,
        c.getSamplePremiumInstruction({
          reporter: governance,
          domain,
          market,
          marketState,
          role: reporterRole,
          risk,
          funding,
          accumulator,
          ...prices,
          impactAtoms,
          lots,
          bidDepth: lots,
          askDepth: lots,
          bidGross: gross,
          askGross: gross,
        }),
        {
          // Even a report inside the deviation cap cannot exceed the
          // absolute price limit per lot.
          error:
            extra || gross * 1000000n > lots * 10n ** 15n ? 6029 : undefined,
          snapshot: { profile: 2, nextFundingTime: 10800n, price },
          records: [
            [funding, paddedFunding({ ...fundingData, impactAtoms })],
            [accumulator, c.getFundingAccumulatorEncoder().encode(previous)],
            [reporterRole, c.getRoleEncoder().encode(reporterData)],
          ],
        },
      );
    }
  }
}
// The hold caps elapsed time. Check the exact signed accumulator and
// coverage limits under both schedules, including zero sequence.
for (const compressed of [false, true]) {
  const seconds = compressed ? 60 : 3600;
  const hold = compressed ? 10 : 60;
  const covered = seconds - hold;
  const acceptedAt = BigInt(now - hold);
  const full = BigInt(covered) * rateScale;
  const segments: [Partial<typeof previous>, number?][] = [
    [{ sequence: 0n, integral: 1n }, 6031],
    [{ sequence: 0n, coverage: 1 }, 6031],
    [{ sequence: 0n, lastRate: rateScale + 1n }],
    [{ sequence: high }, 6031],
    [{ acceptedAt: BigInt(now - seconds + 1) }],
    [{ acceptedAt: BigInt(now - seconds) }, 6031],
    [{ coverage: seconds + 1 }, 6031],
    [{ coverage: covered + 1 }, 6031],
  ];
  for (const sign of [-1n, 1n]) {
    const lastRate = sign * rateScale;
    const integral = sign * full;
    segments.push(
      [{ lastRate, integral, coverage: covered }],
      [{ lastRate, integral: -integral, coverage: covered }],
      [{ lastRate, integral, coverage: covered, acceptedAt: acceptedAt + 1n }],
      [{ lastRate, integral, coverage: covered, acceptedAt: acceptedAt - 1n }],
      [{ lastRate: lastRate + sign }, 6031],
      [{ lastRate, integral: integral + sign, coverage: covered }, 6031],
    );
  }
  for (const [index, [overrides, error]] of segments.entries()) {
    const prior = { ...previous, sequence: 1n, acceptedAt, ...overrides };
    await compare(
      `sample-interval-${seconds}-${index}`,
      c.getSamplePremiumInstruction({
        reporter: governance,
        domain,
        market,
        marketState,
        role: reporterRole,
        risk,
        funding,
        accumulator,
        ...prices,
        sequence: prior.sequence,
      }),
      {
        error,
        snapshot: { profile: 2, nextFundingTime: BigInt(now + 1) },
        records: [
          [funding, paddedFunding({ ...fundingData, compressed })],
          [accumulator, c.getFundingAccumulatorEncoder().encode(prior)],
          [reporterRole, c.getRoleEncoder().encode(reporterData)],
        ],
      },
    );
  }
}
const finalize = c.getFinalizeFundingInstruction({
  domain,
  market,
  risk,
  funding,
  accumulator,
  epoch: 1n,
});
if (creationLayouts || registryLayouts) {
  const [root] = await directory(0, 1, 10, 0n);
  const [parent, bump] = await directory(0, 1, 9, 2n);
  const [child] = await directory(0, 1, 8, 129n);
  const [page] = await pda("tick", u32(3), Uint8Array.of(0), u16(1), u64(0n));
  const cases: [string, Instruction, Options][] = creationLayouts ? [
    ["protocol", c.getInitializeProtocolInstruction({ governance, protocol }), { create: [protocol] }],
    ["signing", c.getInitializeSigningDomainInstruction({
      ...authority, signing, genesis: new Uint8Array(32).fill(19),
    }), { create: [signing] }],
    ["margin", c.getCreateMarginInstruction({
      owner: governance, domain, margin, id: 4, mode: 1,
    }), { create: [margin] }],
    ["isolated", createPosition(position, 2), { create: [position] }],
    ["grant", c.getGrantRoleInstruction({
      ...authority, market, role, tag: 1, key: delegate, expiry: 10001n,
    }), { create: [role] }],
    ["layout", layoutInstruction(1n, 32, 1n), { create: [layout] }],
    ["listing", c.getListMarketInstruction({
      ...terms, id: 3, crossEligible: 1,
    }), { create: [market, marketState] }],
    ["domain", c.getInitializeDomainInstruction({
      ...authority, mint, vaultAuthority, vault, ledger, id: 0,
    }), { create: [domain, vault, ledger] }],
  ] : [
    ["root", c.getPrepareDirectoryRootInstruction({
      payer: governance, layout, node: root, side: 0, shard: 1,
    }), { create: [root] }],
    ["child", c.getPrepareDirectoryChildInstruction({
      payer: governance, parent, node: child, level: 8, prefix: 129n,
    }), { records: [[parent, dirData(bump, 9, 2n)]], create: [child] }],
    ["page", c.getPrepareTickPageInstruction({
      payer: governance, leaf: pageLeaf, page, pageId: 0n,
    }), { records: [[pageLeaf, dirData(leafBump, 0, 1n << 57n, mixed)]], create: [page] }],
    ["cross", prepareCross, { mode: 1, create: [crossRecord] }],
    ["residual", prepareResidual, { create: [residual] }],
    ["position", preparePosition, { create: [ipRecord] }],
  ];
  for (const [kind, ix, opts] of cases) {
    const { accounts, data: args } = ix;
    assert(accounts && args);
    const label = (creationLayouts ? "creation-layout-" : "registry-layout-") + kind + "-";
    if (kind === "grant") {
      // Expiry is a signed Unix timestamp. Keep it fixed at 10,001.
      for (const [slot, unixTime, error] of [
        [50000, 10000, undefined],
        [50000, -1, undefined],
        [9000, 10001, 6001],
        [9000, 10002, 6001],
      ] as const) {
        await compare(label + "time-" + unixTime, ix, {
          ...opts, clock: { slot, unixTime }, error,
        });
      }
    }
    const n = args.length;
    for (const width of [...Array.from({ length: n - 7 }, (_, i) => i + 8), n + 1, n + 32, n + 1024]) {
      const data = new Uint8Array(width);
      data.set(args.slice(0, width));
      if (width > n) data.fill(0xa5, n);
      await compare(label + "bytes-" + width, { ...ix, data },
        { ...opts, error: width < n ? "InvalidInstructionData" : undefined });
    }
    // Exercise the boundary where the accounts can be created even though
    // the remaining arguments cannot yet be decoded.
    const seedWidth = kind === "grant" ? 41 : kind === "listing" ? 12 : 8;
    for (const width of new Set([8, seedWidth, n])) {
      const data = args.slice(0, width);
      for (let j = 0; j <= accounts.length; j++)
        await compare(label + width + "-count-" + j, { ...ix, data, accounts: accounts.slice(0, j) },
          { ...opts, error: j < accounts.length ? "NotEnoughAccountKeys" :
            width < n ? "InvalidInstructionData" : undefined });
      const extras = [
        ["extra", { address: key(57), role: 0 }, 6000],
        ["writable", { address: key(57), role: 1 }, 6000],
        ...accounts.map((account, i) => ["repeat-" + i, account, (account.role & 1) ? 2040 : 6000] as const),
      ] as const;
      for (const [name, extra, code] of extras)
        await compare(label + width + "-" + name, { ...ix, data, accounts: [...accounts, extra] },
          { ...opts, error: width < n ? "InvalidInstructionData" : code });
      for (const [name, rest] of [
        ["late-payer", [{ address: key(57), role: 0 }, accounts[0]]],
        ["late-dest", [accounts[accounts.length - 1], accounts.find(a => a.address === opts.create![0])!]],
        ["writable-pair", [{ address: key(57), role: 1 }, { address: key(57), role: 1 }]],
      ] as const) {
        await compare(label + width + "-" + name, { ...ix, data, accounts: [...accounts, ...rest] },
          { ...opts, error: width < n ? "InvalidInstructionData" : name === "writable-pair" ? 6000 : 2040 });
      }
      await compare(label + width + "-plus-three",
        { ...ix, data, accounts: [...accounts, ...[57, 58, 59].map(i => ({ address: key(i), role: 0 as const }))] },
        { ...opts, error: width < n ? "InvalidInstructionData" : 6000 });
    }
  }
}
if (fundingLayouts) {
  const sample = c.getSamplePremiumInstruction({
    reporter: governance, domain, market, marketState, role: reporterRole, risk, funding, accumulator,
    ...prices,
  });
  const cases: [string, Instruction, Options][] = [
    ["sample", sample, {
      snapshot: { profile: 2, nextFundingTime: 10001n },
      records: [
        [reporterRole, c.getRoleEncoder().encode(reporterData)],
        [accumulator, c.getFundingAccumulatorEncoder().encode(previous)],
      ],
    }],
    ["final", finalize, {
      snapshot: { profile: 2, nextFundingTime: 9800n },
      records: [[accumulator, c.getFundingAccumulatorEncoder().encode(previous)]],
    }],
  ];
  for (const [kind, ix, opts] of cases) {
    const { accounts, data: args } = ix;
    assert(accounts && args);
    const label = "funding-layout-" + kind + "-";
    const n = args.length;
    assert.equal(n, kind === "sample" ? 168 : 16);
    for (const width of [...Array.from({ length: n - 7 }, (_, i) => i + 8), n + 1, n + 32, n + 1024]) {
      const data = new Uint8Array(width);
      data.set(args.slice(0, width));
      if (width > n) data.fill(0xa5, n);
      await compare(label + "bytes-" + width, { ...ix, data },
        { ...opts, error: width < n ? "InvalidInstructionData" : undefined });
    }
    for (const width of [8, n]) {
      const data = args.slice(0, width);
      for (let j = 0; j <= accounts.length; j++)
        await compare(label + width + "-count-" + j, { ...ix, data, accounts: accounts.slice(0, j) },
          { ...opts, error: j < accounts.length ? "NotEnoughAccountKeys" :
            width < n ? "InvalidInstructionData" : undefined });
      const extras = [
        ["extra", { address: key(57), role: 0 }, 6000],
        ["writable", { address: key(57), role: 1 }, 6000],
        ...accounts.map((account, i) => ["repeat-" + i, account, (account.role & 1) ? 2040 : 6000] as const),
      ] as const;
      for (const [name, extra, code] of extras)
        await compare(label + width + "-" + name, { ...ix, data, accounts: [...accounts, extra] },
          { ...opts, error: width < n ? "InvalidInstructionData" : code });
      await compare(label + width + "-plus-three",
        { ...ix, data, accounts: [...accounts, ...[57, 58, 59].map(i => ({ address: key(i), role: 0 as const }))] },
        { ...opts, error: width < n ? "InvalidInstructionData" : 6000 });
    }
  }
}
if (fundingCodesOnly) {
  // Each pair of faults distinguishes neighboring checks. Keep the clock
  // exact even in the last second representable by an i64.
  const max = (1n << 63n) - 1n;
  for (const compressed of [true, false]) {
    const period = compressed ? 60n : 3600n;
    const grace = compressed ? 10n : 120n;
    const label = "funding-code-" + period + "-";
    const cfg = paddedFunding({ ...fundingData, compressed });
    const report = async (
      name: string,
      error: number | undefined,
      snapshot: Partial<typeof riskData>,
      args: Partial<typeof prices>,
      prior: Partial<typeof previous> = {},
      role = reporterData,
    ) => {
      await compare(
        label + name,
        c.getSamplePremiumInstruction({
          reporter: governance,
          domain,
          market,
          marketState,
          role: reporterRole,
          risk,
          funding,
          accumulator,
          ...prices,
          ...args,
        }),
        {
          snapshot: { profile: 2, nextFundingTime: 10001n, ...snapshot },
          error,
          records: [
            [funding, cfg],
            [
              accumulator,
              c
                .getFundingAccumulatorEncoder()
                .encode({ ...previous, ...prior }),
            ],
            [reporterRole, c.getRoleEncoder().encode(role)],
          ],
        },
      );
    };
    const revision = { configRevision: 4n };
    const wrong = { oracleSequence: 0n };
    const invalid = { fundingIndex: 10n ** 21n + 1n };
    const stale = { observedTime: 9879n };
    const depth = { askDepth: 0n };
    await report(
      "expired",
      6001,
      revision,
      {},
      {},
      { ...reporterData, expiry: 10000n },
    );
    await report("revision", 6018, revision, wrong);
    await report("metadata", 6029, { nextFundingTime: 10000n }, wrong);
    await report(
      "deadline",
      6019,
      { nextFundingTime: 10000n, fundingEpoch: 2n },
      {},
    );
    await report("context", 6031, { fundingEpoch: 2n, ...invalid }, {});
    await report("index", 6010, invalid, stale);
    await report("freshness", 6030, {}, { ...stale, sequence: 1n });
    await report("order", 6031, {}, { ...depth, sequence: 1n });
    await report("depth", 6029, {}, depth, { integral: 1n });
    await report("empty", 6031, {}, {}, { integral: 1n });
    await report("valid", undefined, {}, {});
    const close = async (
      name: string,
      error: number | undefined,
      stop: bigint,
      unixTime: bigint,
      snapshot: Partial<typeof riskData> = {},
      prior: Partial<typeof previous> = {},
    ) => {
      await compare(label + name, finalize, {
        clock: { slot: 10000, unixTime },
        snapshot: { profile: 2, nextFundingTime: stop, ...snapshot },
        error,
        records: [
          [funding, cfg],
          [
            accumulator,
            c.getFundingAccumulatorEncoder().encode({ ...previous, ...prior }),
          ],
        ],
      });
    };
    await close("grace-overflow", 6010, max - grace + 1n, max);
    await close("grace-equality", 6010, max - grace, max);
    await close("grace-wait", 6032, max - grace, max - 1n);
    await close("roll-overflow", 6010, max - period + 1n, max);
    await close("roll-equality", undefined, max - period, max);
    await close("before", 6032, max, max - 1n);
    await close("bad-interval", 6032, max, max, {}, { integral: 1n });
    await close("old", 6031, max, max, { fundingEpoch: 2n }, { epoch: 2n });
    await close(
      "short-history",
      6010,
      period - 1n,
      max,
      { fundingEpoch: 2n },
      { epoch: 2n },
    );
    await close("mismatch", 6031, period - 1n, max, { fundingEpoch: 2n });
  }
}
if (epochsOnly) {
  // Reconstruct the window from signed refreshes and samples. The test
  // oracle and reported depth remain inputs supplied by the fixture.
  const refresh = c.getRefreshFundingMarkInstruction({
    domain,
    market,
    marketState,
    risk,
    funding,
    feed,
  });
  const clock = (offset: number) => ({
    slot: 50000 + offset * 3,
    unixTime: now + offset,
  });
  for (const compressed of [true, false]) {
    const duration = compressed ? 60 : 3600;
    const hold = compressed ? 10 : 60;
    const grace = compressed ? 10 : 120;
    for (const shortage of [0, 1]) {
      const target = (4 * duration) / 5 - shortage;
      for (const mode of ["mixed", "at-cap", "clipped"]) {
        const label = `epoch-${duration}-${shortage}-${mode}`;
        const carry = new Map<Address, ReadonlyUint8Array>([
          [
            risk,
            c.getMarketRiskEntryEncoder().encode({
              ...riskData,
              profile: 2,
              nextFundingTime: BigInt(now + duration),
            }),
          ],
          [funding, paddedFunding({ ...fundingData, compressed })],
          [accumulator, c.getFundingAccumulatorEncoder().encode(previous)],
        ]);
        const read = () =>
          c.getFundingAccumulatorDecoder().decode(carry.get(accumulator)!);
        let weighted = 0n;
        let covered = 0;
        let sequence = 0n;
        while (covered < target) {
          const offset = duration - target + covered;
          const when = clock(offset);
          const observedSlot = BigInt(when.slot);
          const observedTime = BigInt(when.unixTime);
          const oracleSequence = 4n + sequence;
          const name = label + "-" + sequence;
          await compare(name + "-refresh", refresh, {
            clock: when,
            carry,
            mark: {
              slot: observedSlot,
              time: observedTime,
              sequence: oracleSequence,
            },
          });
          // Two lots at the oracle are worth 200 gross atoms. Alternate
          // 1.5% and -0.5%, hold -8% exactly, or exceed it at -10%.
          const delta =
            mode === "mixed"
              ? sequence % 2n
                ? -1n
                : 3n
              : mode === "at-cap"
                ? -16n
                : -20n;
          const gross = 200n + delta;
          const sample = c.getSamplePremiumInstruction({
            reporter: governance,
            domain,
            market,
            marketState,
            role: reporterRole,
            risk,
            funding,
            accumulator,
            ...prices,
            sequence,
            observedSlot,
            observedTime,
            oracleSequence,
            bidGross: gross,
            askGross: gross,
          });
          const options = {
            carry,
            clock: when,
            records: [
              [
                reporterRole,
                c.getRoleEncoder().encode({ ...reporterData, expiry: 20000n }),
              ],
            ] as [Address, ReadonlyUint8Array][],
          };
          await compare(name + "-sample", sample, options);
          if (sequence === 0n)
            await compare(name + "-repeat", sample, {
              ...options,
              error: 6031,
            });
          const state = read();
          sequence += 1n;
          assert.equal(state.sequence, sequence, name);
          assert.equal(state.integral, weighted, name);
          assert.equal(state.coverage, covered, name);
          const rate = (delta * rateScale) / 200n;
          assert.equal(state.lastRate, rate, name);
          const dt = Math.min(hold, target - covered);
          weighted += rate * BigInt(dt);
          covered += dt;
        }
        const end = duration + (shortage ? grace : 0);
        if (shortage)
          await compare(label + "-wait", finalize, {
            carry,
            clock: clock(end - 1),
            error: 6032,
          });
        await compare(label + "-close", finalize, { carry, clock: clock(end) });
        const riskAfter = c
          .getMarketRiskEntryDecoder()
          .decode(carry.get(risk)!);
        const multiplier = markData.price * 1000000n * BigInt(duration);
        const basis = 8n * BigInt(target) * rateScale;
        const ticks = shortage
          ? 0n
          : mode === "clipped"
            ? (-100n * multiplier) / (10000n * 3600n)
            : (weighted * multiplier) / (basis * 3600n);
        assert.equal(
          riskAfter.fundingIndex,
          riskData.fundingIndex + ticks,
          label,
        );
        assert.equal(riskAfter.fundingEpoch, 2n, label);
        assert.equal(
          riskAfter.nextFundingTime,
          BigInt(now + 2 * duration),
          label,
        );
        const reset = read();
        assert.equal(reset.epoch, 2n, label);
        assert.equal(reset.sequence, 0n, label);
        assert.equal(reset.integral, 0n, label);
        assert.equal(reset.coverage, 0, label);
        assert.equal(
          reset.observedTime,
          BigInt(now + duration - (target % hold || hold)),
          label,
        );
        await compare(label + "-old", finalize, {
          carry,
          clock: clock(end + 1),
          error: 6031,
        });
      }
    }
  }
}
if (closingOnly) {
  const refresh = c.getRefreshFundingMarkInstruction({
    domain,
    market,
    marketState,
    risk,
    funding,
    feed,
  });
  const clock = (offset: number) => ({
    slot: 50000 + 3 * offset,
    unixTime: now + offset,
  });
  // A refresh can be timely on arrival and too old at the deadline. The
  // later refresh must leave the current epoch's boundary mark untouched.
  for (const compressed of [true, false]) {
    const period = compressed ? 60 : 3600;
    const grace = compressed ? 10 : 120;
    for (const count of [1, 32])
      for (const shortage of [0, 1])
        for (const [arrival, age] of [
          [0, 600],
          [-1, 600],
          [-1, 601],
        ]) {
          const label = `closing-${period}-${count}-${shortage}-${arrival}-${age}`;
          const coverage = (period * 4) / 5 - shortage;
          const carry = new Map<Address, ReadonlyUint8Array>([
            [
              risk,
              c.getMarketRiskEntryEncoder().encode({
                ...riskData,
                profile: 2,
                publishTime: 9300n,
                nextFundingTime: BigInt(now),
              }),
            ],
            [
              funding,
              paddedFunding({
                ...fundingData,
                compressed,
                makers: Array.from({ length: count }, (_, i) => i + 1),
              }),
            ],
            [
              accumulator,
              c.getFundingAccumulatorEncoder().encode({
                ...previous,
                sequence: 1n,
                // The final held second is integrated at close.
                acceptedAt: BigInt(now - 1),
                lastRate: rateScale / 4n,
                integral: BigInt(coverage - 1) * (rateScale / 4n),
                coverage: coverage - 1,
              }),
            ],
          ]);
          await compare(label + "-boundary", refresh, {
            carry,
            clock: clock(arrival),
            mark: { slot: 49000n, time: BigInt(now - age) },
          });
          await compare(label + "-late", refresh, {
            carry,
            clock: clock(1),
            mark: {
              slot: 50001n,
              time: BigInt(now + 1),
              sequence: 5n,
              price: markData.price * 2n,
            },
          });
          const readMark = () =>
            c.getMarketFundingDecoder().decode(carry.get(funding)!);
          assert.equal(readMark().boundarySequence, 4n, label);
          const zero = shortage !== 0 || age > 600;
          if (zero)
            await compare(label + "-wait", finalize, {
              carry,
              clock: clock(grace - 1),
              error: 6032,
            });
          const end = zero ? grace : 1;
          await compare(label + "-finish", finalize, {
            carry,
            clock: clock(end),
          });
          const result = c.getMarketRiskEntryDecoder().decode(carry.get(risk)!);
          assert.equal(result.fundingEpoch, 2n, label);
          assert.equal(result.nextFundingTime, BigInt(now + period), label);
          assert.equal(result.fundingIndex === riskData.fundingIndex, zero, label);
          assert.equal(readMark().boundarySequence, 5n, label);
          await compare(label + "-old-epoch", finalize, {
            carry,
            clock: clock(end + 1),
            error: 6031,
          });
        }
  }
}
for (const compressed of [true, false]) {
  const seconds = compressed ? 60 : 3600,
    grace = compressed ? 10 : 120;
  for (const late of [-1, 0, grace - 1, grace])
    for (const shortage of [0, 1])
      for (const available of [false, true]) {
        const coverage = (seconds * 4) / 5 - shortage;
        const end = BigInt(now - late);
        const previousRate = rateScale / 4n;
        const records: [Address, ReadonlyUint8Array][] = [
          [
            funding,
            paddedFunding({
              ...fundingData,
              compressed,
              boundaryPrice: available ? 100000001n : 0n,
              boundaryPublished: end - 10n,
              boundaryAccepted: end - 1n,
            }),
          ],
          [
            accumulator,
            c.getFundingAccumulatorEncoder().encode({
              ...previous,
              sequence: 1n,
              acceptedAt: end - 1n,
              lastRate: previousRate,
              integral: BigInt(coverage - 1) * previousRate,
              coverage: coverage - 1,
            }),
          ],
        ];
        const reject =
          late < 0 || ((!available || shortage !== 0) && late < grace);
        await compare(
          `final-${seconds}-${late}-${shortage}-${available}`,
          finalize,
          {
            records,
            snapshot: { profile: 2, nextFundingTime: end },
            error: reject ? 6032 : undefined,
          },
        );
      }
}
// Check the closing mark exactly at both time bounds. At the grace
// deadline an unusable mark produces a distinct zero-increment event.
for (const compressed of [true, false]) {
  const seconds = compressed ? 60 : 3600;
  const grace = compressed ? 10 : 120;
  const coverage = (seconds * 4) / 5;
  const maximum = 10n ** 15n;
  for (const late of [grace - 1, grace]) {
    const end = BigInt(now - late);
    for (const [name, price, published, accepted, usable] of [
      ["first", 1n, end - 600n, end, true],
      ["last", maximum, end, end, true],
      ["age", 1n, end - 601n, end, false],
      ["inverted", 1n, end, end - 1n, false],
      ["after", 1n, end, end + 1n, false],
      ["negative-time", 1n, -1n, end, false],
      ["negative-acceptance", 1n, end, -1n, false],
      ["negative-price", -1n, end, end, false],
      ["high-word", 1n << 64n, end, end, true],
      ["price-limit", maximum + 1n, end, end, true],
      ["old-large", maximum + 1n, end - 601n, end, false],
    ] as const) {
      const reject = usable ? price > maximum : late < grace;
      await compare(`boundary-${seconds}-${late}-${name}`, finalize, {
        error: reject ? 6032 : undefined,
        snapshot: { profile: 2, nextFundingTime: end },
        records: [
          [
            funding,
            paddedFunding({
              ...fundingData,
              compressed,
              boundaryPrice: price,
              boundaryPublished: published,
              boundaryAccepted: accepted,
            }),
          ],
          [
            accumulator,
            c.getFundingAccumulatorEncoder().encode({
              ...previous,
              sequence: 1n,
              acceptedAt: end,
              integral: BigInt(coverage) * (rateScale / 4n),
              coverage,
            }),
          ],
        ],
      });
    }
  }
}
// Keep the fraction unreduced at equality. A single rate atom
// changes the selected denominator even when the rounded ticks agree.
for (const compressed of [true, false]) {
  const coverage = compressed ? 48 : 2880;
  for (const hourlyCapBps of [0, 100, 1250]) {
    const threshold =
      (BigInt(hourlyCapBps * 8 * coverage) * rateScale) / 10000n;
    const values = new Set<bigint>();
    for (const sign of [-1n, 1n])
      for (const step of [-1n, 0n, 1n]) {
        const magnitude = threshold + step;
        if (magnitude >= 0n && magnitude <= rateScale * BigInt(coverage))
          values.add(sign * magnitude);
      }
    for (const integral of values) {
      await compare(`clip-${compressed}-${hourlyCapBps}-${integral}`, finalize, {
        snapshot: { profile: 2, nextFundingTime: 10000n },
        records: [
          [
            funding,
            paddedFunding({
              ...fundingData,
              compressed,
              hourlyCapBps,
              boundaryPrice: 999999999999999n,
              boundaryPublished: 9400n,
              boundaryAccepted: 10000n,
            }),
          ],
          [
            accumulator,
            c.getFundingAccumulatorEncoder().encode({
              ...previous,
              sequence: 1n,
              acceptedAt: 10000n,
              integral,
              coverage,
            }),
          ],
        ],
      });
    }
  }
}
for (const lastRate of [
  -rateScale,
  -123456789123456789n,
  0n,
  123456789123456789n,
  rateScale,
]) {
  for (const hourlyCapBps of [0, 100, 10000]) {
    await compare(`round-${lastRate}-${hourlyCapBps}`, finalize, {
      snapshot: { profile: 2, nextFundingTime: 10000n },
      records: [
        [
          funding,
          paddedFunding({
            ...fundingData,
            hourlyCapBps,
            boundaryPrice: 999999999999999n,
            boundaryPublished: 9400n,
            boundaryAccepted: 9900n,
          }),
        ],
        [
          accumulator,
          c.getFundingAccumulatorEncoder().encode({
            ...previous,
            sequence: 1n,
            acceptedAt: 9939n,
            lastRate,
            integral: lastRate * 3000n,
            coverage: 3000,
          }),
        ],
      ],
    });
  }
}
// During catch-up the event reports the old mark before the next
// boundary is selected. Exercise both ends of every variable maker
// suffix. Count zero is a readable wire image outside normal setup.
for (const compressed of [true, false]) {
  const next = BigInt(now - 1);
  const stop = next - (compressed ? 60n : 3600n);
  for (let n = 0; n <= 32; n++) {
    const makers = Array.from({ length: n }, (_, j) => j + 1);
    for (const [offset, sourceSequence] of [
      [-1n, 4n],
      [0n, 4n],
      [1n, 4n],
      [0n, 0n],
    ] as const) {
      const accepted = next + offset;
      await compare(`carry-${compressed}-${n}-${offset}-${sourceSequence}`, finalize, {
        snapshot: {
          profile: 2,
          sourceSequence,
          publishTime: accepted - 2n,
          publishSlot: accepted - 2n,
          nextFundingTime: stop,
        },
        records: [
          [
            funding,
            paddedFunding({
              ...fundingData,
              compressed,
              makers,
              boundaryPublished: stop - 1n,
              boundaryAccepted: stop,
              latestAccepted: accepted,
              latestAcceptedSlot: accepted,
            }),
          ],
          [
            accumulator,
            c.getFundingAccumulatorEncoder().encode({
              ...previous,
              observedSlot: stop - 2n,
              observedTime: stop - 2n,
              lastDigest: new Uint8Array(32).fill(n + 1),
            }),
          ],
        ],
      });
    }
  }
}
// Both endpoints of the signed index are inclusive. The rate is
// exactly one, so the unclipped hourly rate is one eighth.
for (const compressed of [true, false]) {
  const coverage = compressed ? 48 : 2880;
  const seconds = compressed ? 60n : 3600n;
  const price = 2880000n;
  const ticks = (price * 1000000n * seconds) / (8n * 3600n);
  for (const sign of [-1n, 1n])
    for (const extra of [-1n, 0n, 1n]) {
      const lastRate = sign * rateScale;
      await compare(`index-${compressed}-${sign}-${extra}`, finalize, {
        snapshot: {
          profile: 2,
          nextFundingTime: 10000n,
          fundingIndex: sign * (rateScale - ticks + extra),
        },
        error: extra > 0n ? 6032 : undefined,
        records: [
          [
            funding,
            paddedFunding({
              ...fundingData,
              compressed,
              hourlyCapBps: 10000,
              boundaryPrice: price,
              boundaryPublished: 9400n,
              boundaryAccepted: 10000n,
            }),
          ],
          [
            accumulator,
            c.getFundingAccumulatorEncoder().encode({
              ...previous,
              sequence: 1n,
              acceptedAt: 10000n,
              lastRate,
              integral: lastRate * BigInt(coverage),
              coverage,
            }),
          ],
        ],
      });
    }
}
for (const epoch of [high - 1n, high])
  for (const sequence of [high - 1n, high]) {
    const ix = c.getFinalizeFundingInstruction({
      domain,
      market,
      risk,
      funding,
      accumulator,
      epoch,
    });
    await compare(`roll-${epoch}-${sequence}`, ix, {
      snapshot: {
        profile: 2,
        nextFundingTime: 9880n,
        fundingEpoch: epoch,
        sequence,
      },
      error: epoch === high || sequence === high ? 6010 : undefined,
      records: [
        [
          accumulator,
          c.getFundingAccumulatorEncoder().encode({ ...previous, epoch }),
        ],
      ],
    });
  }
for (const [snapshot, error] of [
  [{ fundingEpoch: 0n }, 6031],
  [{ sequence: high }, 6010],
  [{}, 0],
] as const) {
  await compare("silent-" + results.length, finalize, {
    snapshot: { profile: 2, nextFundingTime: 9880n, ...snapshot },
    error: error || undefined,
    records: [[accumulator, c.getFundingAccumulatorEncoder().encode(previous)]],
  });
}
// Independent account builder for whole-cash releases. The risk contribution
// uses exact tick units. Construct complete source and destination page images.
const unit = 10n ** 12n;
type ReleaseCase = {
  q?: bigint;
  cash?: bigint;
  n?: bigint;
  claim?: bigint;
  fraction?: bigint;
  held?: bigint;
  orders?: number;
  tick?: bigint;
  missing?: boolean;
  recordSeq?: bigint;
  stale?: boolean;
  cap?: bigint;
  ledgerSeq?: bigint;
  active?: bigint;
  error?: number;
  noSettlement?: boolean;
  wrongGeneration?: boolean;
  neighbor?: boolean;
};
async function release(title: string, t: ReleaseCase) {
  const q = t.q ?? 0n,
    amount = t.n ?? 5n,
    cash = t.cash ?? 50n,
    claim = t.claim ?? 0n,
    fraction = t.fraction ?? 0n,
    orders = t.orders ?? 0,
    held = t.held ?? 0n,
    tickWidth = t.tick ?? 1000000n;
  const debit = claim < 0n ? (-claim + unit - 1n) / unit : 0n;
  const shard = digest[0] & 7;
  const core = {
    ...slotData,
    q,
    basis: q * 100n * unit,
    trading: claim,
    reservations: held,
    openOrders: orders,
  };
  const records: [Address, ReadonlyUint8Array][] = [
    [
      layout,
      c
        .getRiskLayoutEncoder()
        .encode({ ...layoutData, tickWidth, cohortBaseCap: t.cap ?? 500n }),
    ],
    [
      ledger,
      c.getCashLedgerEncoder().encode({
        version: 7,
        bump: ledgerBump,
        domain,
        shard: 0,
        activeAtoms: t.active ?? 500n,
        feeAtoms: 7n,
        settlementAtoms: 200n,
        sequence: t.ledgerSeq ?? 1n,
      }),
    ],
    [
      position,
      c.getIsolatedEncoder().encode({
        version: 7,
        bump: ipb,
        margin,
        subId: 2,
        closed: 0,
        cash,
        core,
        fundedRemainder: fraction,
      }),
    ],
    [
      settlement,
      c.getSettlementShardEncoder().encode({
        version: 7,
        bump: settleBump,
        domain,
        market: 3,
        shard: 0,
        poolSubatoms: 0n,
        dustSubatoms: 0n,
        sequence: 5n,
      }),
    ],
  ];
  const pages = new Map<Address, Buffer>();
  let location = {
    indexed: orders ? 2 : 0,
    side: 0,
    pageId: 0n,
    offset: 0,
    incarnation: 0n,
    cohortGeneration: 0n,
  };
  if (q !== 0n && !orders) {
    const side = Number(q < 0n);
    const weight = core.basis - cash * unit - fraction - claim;
    const coord = (w: bigint) => {
      const floorDiv = (a: bigint, b: bigint) => a / b - (a % b < 0n ? 1n : 0n);
      const i = floorDiv(
        w * (q > 0n ? 1n : -1n),
        tickWidth * 1000000n * (q > 0n ? q : -q),
      );
      const pageId = floorDiv(i, 64n);
      return { pageId, offset: Number(i - pageId * 64n) };
    };
    const old = coord(weight);
    const next = coord(
      core.basis -
        (cash - debit - amount) * unit -
        fraction -
        (claim > 0n ? claim : 0n),
    );
    location = {
      indexed: 1,
      side,
      ...old,
      incarnation: 1n,
      cohortGeneration: t.wrongGeneration ? 3n : 2n,
    };
    for (const loc of [old, next]) {
      const [address, bump] = await pda(
        "tick",
        u32(3),
        Uint8Array.of(side),
        u16(shard),
        u64(loc.pageId),
      );
      if (pages.has(address)) continue;
      if (t.missing && loc !== old) continue;
      const present = loc.pageId === old.pageId;
      const page = Buffer.alloc(4393);
      page.set(
        c.getRiskTickPageEncoder().encode({
          version: 7,
          bump,
          market: 3,
          side,
          shard,
          pageId: loc.pageId,
          incarnation: 1n,
          occupied: present ? 1n << BigInt(old.offset) : 0n,
        }),
      );
      if (present) {
        const at = 41 + 60 * old.offset;
        const count = t.neighbor ? 2n : 1n;
        page.writeUInt32LE(Number(count), at);
        page.writeBigUInt64LE(2n, at + 4);
        for (const [start, x] of [
          [12, q],
          [28, weight],
          [44, cash * unit + fraction],
        ] as const) {
          const val = BigInt.asUintN(128, x * count);
          page.writeBigUInt64LE(val & high, at + start);
          page.writeBigUInt64LE(val >> 64n, at + start + 8);
        }
        page.writeBigUInt64LE(cash * count, 3881 + 8 * old.offset);
      }
      pages.set(address, page);
    }
  }
  records.push(...pages.entries());
  records.push([
    ipRecord,
    c.getExecutionRecordEncoder().encode({
      version: 7,
      bump: recordBump,
      financial: position,
      domain,
      cross: 0,
      market: 3,
      shard,
      ...location,
      sequence: t.recordSeq ?? 1n,
      orderNonce: 4n,
    }),
  ]);
  const writableWitnesses = [...pages.keys()];
  if (debit && !t.noSettlement) writableWitnesses.push(settlement);
  const ix = c.getReleasePositionCashInstruction({
    owner: governance,
    domain,
    margin,
    position,
    layout,
    record: ipRecord,
    ledger,
    amount,
    readonlyWitnesses: [marketState, risk],
    writableWitnesses,
  });
  if (releaseLayouts) {
    if (!title.startsWith("layout-")) return;
    const original = ix.accounts!;
    const inspect = async (
      label: string,
      accounts: NonNullable<Instruction["accounts"]>,
      error?: Options["error"],
      length = 16,
    ) => {
      const data = new Uint8Array(length).fill(0x45);
      data.set(ix.data!.slice(0, length));
      await compare(
        ["release", title, label].join("-"),
        { ...ix, accounts, data },
        {
          records,
          error,
          rolledBack:
            t.claim && error === 6028
              ? [[176, 77, 24, 187, 13, 42, 218, 229]]
              : [],
          children: 1,
          snapshot: { fundingIndex: 0n, configRevision: 5n },
        },
      );
    };
    for (const length of [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 32, 1040])
      await inspect(
        "bytes-" + length,
        original,
        length < 16 ? "InvalidInstructionData" : undefined,
        length,
      );
    for (let count = 0; count < 7; count++)
      for (const length of [8, 16, 17])
        await inspect(
          ["missing", count, length].join("-"),
          original.slice(0, count),
          "NotEnoughAccountKeys",
          length,
        );
    const writers = [2, 3, 5, 6];
    for (let repeat = 0; repeat < original.length; repeat++)
      for (const at of [7, original.length])
        await inspect(
          ["insert", repeat, at].join("-"),
          [...original.slice(0, at), original[repeat], ...original.slice(at)],
          writers.includes(repeat) ? 2040 : repeat < 7 ? 6028 : 6008,
        );
    for (const width of [2, 64, 65, 248])
      for (const repeat of [1, 2, 4, 5])
        await inspect(
          ["tail", repeat, width].join("-"),
          [
            ...original.slice(0, 7),
            ...Array.from({ length: width }, () => original[repeat]),
          ],
          writers.includes(repeat) ? 2040 : width > 64 ? 6011 : 6008,
        );
    for (let count = 7; count <= original.length; count++)
      await inspect(
        "take-" + count,
        original.slice(0, count),
        count === original.length ? undefined : count < 9 || t.claim ? 6027 : 6022,
      );
    return;
  }
  await compare("release-" + title, ix, {
    records,
    error: t.error,
    rolledBack:
      t.ledgerSeq === high
        ? [
            [176, 77, 24, 187, 13, 42, 218, 229],
            [34, 32, 7, 3, 69, 125, 186, 105],
          ]
        : [],
    children: 1,
    snapshot: { fundingIndex: 0n, configRevision: t.stale ? 4n : 5n },
  });
}
if (releaseLayouts) {
  await release("layout-flat", {});
  await release("layout-debit", { claim: -unit });
  await release("layout-page", { q: 1n, cash: 201n, n: 70n });
  assert.equal(releaseRows.length, 219);
}
const releaseCases: Record<string, ReleaseCase> = {
  flat: {},
  negativePage: { q: 1n, cash: 201n, n: 70n },
  crossesZero: { q: 1n, cash: 101n, n: 2n },
  singleTickFraction: { q: 1n, cash: 100n, n: 2n, fraction: 1n },
  all: { n: 50n },
  over: { n: 51n, error: 6012 },
  empty: { n: 0n, error: 6012 },
  positive: { claim: 2n * unit },
  loss: { claim: -2n * unit },
  dust: { claim: -1n },
  last: { claim: -unit / 2n, n: 49n },
  debtExceeded: { claim: -1n, n: 50n, error: 6012 },
  missingCollection: { claim: -1n, noSettlement: true, error: 6027 },
  stale: { stale: true, error: 6018 },
  backing: { active: 0n, claim: -1n, error: 6013 },
  ledgerOverflow: { ledgerSeq: high, claim: -1n, error: 6010 },
  sequence: { recordSeq: high, error: 6010 },
  orders: { q: 1n, orders: 1, held: 3n, n: 37n },
  tooMuch: { q: 1n, orders: 1, held: 3n, n: 38n, error: 6012 },
  unrepresented: { held: 1n, error: 6012 },
  staleGeneration: { q: 1n, wrongGeneration: true, error: 6023 },
  missingPage: { q: 1n, n: 20n, missing: true, error: 6022 },
};
for (const [title, t] of Object.entries(releaseCases)) await release(title, t);
for (const q of [-1n, 1n])
  for (const n of [1n, 20n, 40n, 41n])
    for (const neighbor of [false, true]) {
      await release(`page-${q}-${n}-${neighbor}`, {
        q,
        n,
        neighbor,
        error: n > 40n ? 6012 : undefined,
      });
    }
for (const q of [-1n, 1n]) {
  await release("same-" + q, { q, n: 1n, tick: 20000000n });
  await release("fraction-" + q, {
    q,
    n: 17n,
    fraction: unit - 1n,
    neighbor: true,
  });
  await release("claim-" + q, { q, n: 17n, claim: -unit / 3n });
}
// Non-unit lots, a negative page with a remainder and 128-bit member cash.
// The large positions have exactly 10,000,000 atoms of initial margin.
for (const side of [-1n, 1n]) {
  await release("sevenths-" + side, {
    q: side * 7n,
    cash: 813n,
    active: 2000n,
    n: 121n,
    fraction: 1n,
    neighbor: true,
  });
  for (const extra of [0n, 1n])
    await release(`wide-${side}-${extra}`, {
      q: side * 1000000n,
      cap: 2000000n,
      cash: 100000001n,
      active: 200000000n,
      n: 90000001n + extra,
      fraction: unit - 1n,
      error: extra ? 6012 : undefined,
    });
  await release("wide-width-" + side, {
    q: side * 7n,
    cash: 813n,
    active: 2000n,
    n: 3n,
    tick: 10n ** 15n,
    claim: -unit / 3n,
  });
}
assert.equal(new Set(results.map((r) => r.name)).size, results.length);
if (creationLayouts) {
  assert.equal(creationRows.length, 450);
  assert.equal(results.length, 450);
}
if (registryLayouts) {
  assert.equal(registryRows.length, 185);
  assert.equal(results.length, 185);
}
if (fundingLayouts) {
  assert.equal(fundingRows.length, 244);
  assert.equal(results.length, 244);
}
if (fundingCodesOnly) {
  assert.equal(fundingRows.length, 42);
  assert.equal(results.length, 42);
}
if (samplesOnly) {
  assert.equal(fundingRows.length, 144);
  assert.equal(results.length, 144);
}
if (epochsOnly) {
  assert.equal(observationRows.length, 318);
  assert.equal(fundingRows.length, 360);
  assert.equal(results.length, 678);
}
if (closingOnly) {
  assert.equal(observationRows.length, 48);
  assert.equal(fundingRows.length, 64);
  assert.equal(results.length, 112);
}
if (setupLayouts) assert.equal(observationRows.length, 111);
else if (refreshLayouts) assert.equal(observationRows.length, 89);
else if (refreshOnly) assert.equal(observationRows.length, 58 + 157 + 2 * 8 + 3 * 6);
if (activationLayouts) assert.equal(activationRows.length, 58);
else if (activationOnly) assert.equal(activationRows.length, 74 + 6 + 8 + 10);
if (layoutsOnly) {
  assert.equal(governanceRows.length, 115 + 3 * 4 + 16);
  assert.equal(governanceOutputs.size, 4 + 3 * 3);
} else if (prefixesOnly) {
  assert.equal(governanceRows.length, 9 * 6);
  assert.equal(governanceOutputs.size, 5 * 6);
} else if (governanceOnly) assert.equal(governanceRows.length, 89 + 6 + 16);
if (revisionsOnly) {
  assert.equal(governanceRows.length, 12);
  assert.equal(observationRows.length, 16);
  assert.equal(activationRows.length, 32);
  assert.equal(results.length, 60);
}
for (const [model, rows] of [
  ["governance", governanceRows],
  ["registry", registryRows],
  ["observation", observationRows],
  ["activation", activationRows],
  ["funding_receipts", fundingRows],
  ["release_receipts", releaseRows],
  ["create_receipts", creationRows],
] as const) {
  if (
    (releaseLayouts && model !== "release_receipts") ||
    (creationLayouts && model !== "create_receipts") ||
    (registryLayouts && model !== "registry") ||
    (fundOnly && model !== "funding_receipts") ||
    (observeAndFund &&
      model !== "observation" &&
      model !== "funding_receipts") ||
    (observationOnly && model !== "observation") ||
    (activationOnly && model !== "activation") ||
    (governanceOnly && model !== "governance") ||
    (revisionsOnly &&
      !["governance", "observation", "activation"].includes(model))
  ) {
    assert.equal(rows.length, 0);
    continue;
  }
  const reference = execFileSync(
    "python3",
    ["-B", `tests/reference/${model}.py`],
    {
      input: rows.map((x) => JSON.stringify(x.bank) + "\n").join(""),
      encoding: "utf8",
      maxBuffer: 8 * 1024 * 1024,
    },
  )
    .trim()
    .split("\n")
    .map((x) => JSON.parse(x));
  assert.equal(reference.length, rows.length);
  for (const [i, row] of rows.entries())
    assert.deepEqual(
      reference[i],
      row.expected,
      row.name + " independent " + model + " receipt",
    );
}
const output = execFileSync(
  "lake",
  ["env", "lean", "-DwarningAsError=true", "--run", "audit/AdminBank.lean"],
  {
    cwd: "onchain-lean",
    encoding: "utf8",
    input: results.map((r) => JSON.stringify(r.bank) + "\n").join(""),
    maxBuffer: 32 * 1024 * 1024,
  },
);
const reports = output
  .trim()
  .split("\n")
  .map((s) => JSON.parse(s));
assert.equal(reports.length, results.length);
if (releaseLayouts) assert.equal(reports.filter((r) => r.accepted).length, 15);
for (const [i, { name, expected }] of results.entries())
  assert.deepEqual(reports[i], expected, name);
