import { getV03MarginDecoder, getV03IsolatedDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
/** Signed E03 with one funded maker and a real opposing portfolio position on a fresh listed market. */
import { clearingSchema } from "./v03-profile.js";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import {
  address,
  getAddressEncoder,
  getAddressDecoder,
  getProgramDerivedAddress,
  getU16Encoder,
  getU32Encoder,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
  AccountRole,
} from "@solana/kit";
import {
  AddressLookupTableAccount,
  AddressLookupTableProgram,
  Keypair,
  PublicKey,
  type TransactionInstruction,
} from "@solana/web3.js";
import {
  getTransferSolInstruction,
  getCreateAccountInstruction,
} from "@solana-program/system";
import {
  getInitializeAccount3Instruction,
  getMintToInstruction,
  TOKEN_PROGRAM_ADDRESS,
  getTokenDecoder,
} from "@solana-program/token";
import * as c from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as o from "@rivalt/sdk/v03-test-oracle";
import { readV03FundingReport } from "@rivalt/sdk/v03-funding";
import {
  buildV03MarketOrder,
  buildV03ProfitPayment,
  withWithdrawalAccounts,
} from "@rivalt/sdk/v03-execution";
import {
  riskPageAddress,
  riskDirectoryPath,
} from "@rivalt/sdk/v03-preparation";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { fixtureKey, payerKey } from "./harness.js";
import type { ExpectedInstructionError } from "./instruction-errors.js";

const parent = process.env.RIVALT_RUN_DIR!,
  dir = parent + "/funding";
mkdirSync(dir);
const claims = process.env.RIVALT_V03_FUNDING_CLAIMS === "1";
const lots = claims ? 2000n : 1n;
const fee = (lots * 110n * 2n + 9999n) / 10000n;
const openLabel = "hold opposing positions through the funding boundary";
const tables: AddressLookupTableAccount[] = [];
const { h, rpc, checks, flush, ws } = await openCanonicalRpcHarness(
  process.env.RIVALT_RPC_URL!,
  process.env.RIVALT_WS_URL!,
  dir,
  {
    deferFinality: true,
    instructionConformance: () => false,
    lookupTables: (l) => (l === openLabel ? tables : []),
    heapSize: () => 256 * 1024,
    computeUnitLimit: () => 1_400_000,
  },
);
try {
const read = async (k: Address) => {
  const b = await h.read(k);
  assert(b, k);
  return b;
};
const payer = await payerKey();
const local = async (s: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + s)
      .digest(),
  );
const governance = await local("governance"),
  owner = await local("custody-owner"),
  provider = await fixtureKey("funding-firm"),
  reporter = await fixtureKey("impact-attestor"),
  oracle = await fixtureKey("funding-oracle"),
  source = await fixtureKey("funding-firm-wallet");
const identities = JSON.parse(
  readFileSync(parent + "/custody.json", "utf8"),
).identities;
const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  producer = m.RIVALT_V03_MAKER_PROGRAM_ADDRESS,
  domain = address(identities.domain),
  wallet = address(identities.wallet),
  vault = address(identities.vault);
const enc = getAddressEncoder(),
  byte = (n: number) => getU32Encoder().encode(n),
  zero = getU16Encoder().encode(0);
const pda = async (
  programAddress: Address,
  ...seeds: (string | ReadonlyUint8Array)[]
) => (await getProgramDerivedAddress({ programAddress, seeds }))[0];
const k = (...seeds: (string | ReadonlyUint8Array)[]) => pda(program, ...seeds);
const dom = c.getDomainDecoder().decode(await read(domain)),
  id = dom.nextMarket,
  mid = byte(id),
  mint = dom.mint,
  makerId = 9100;
const protocol = await k("cfg"),
  market = await k("market", mid),
  marketState = await k("mstate", mid),
  risk = await k("risk_snap", zero, mid),
  funding = await k("fund", mid),
  accumulator = await k("fund_acc", mid),
  role = await k(
    "role",
    zero,
    mid,
    Uint8Array.of(1),
    enc.encode(reporter.address),
  ),
  feed = await pda(
    o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
    "mark",
    enc.encode(oracle.address),
    mid,
  );
const signing = await k("sign", enc.encode(domain)),
  ledger = await k("cash", zero, zero),
  vaultAuthority = await k("vault_auth", zero, zero),
  budget = await k("exposure_cap", mid, zero),
  layout = await k("risk_layout", mid),
  fees = await k("fee", mid, zero),
  settlement = await k("settle", mid, zero),
  insurance = await k("ins", mid),
  insuranceVault = await k("ins_vault", mid, enc.encode(mint)),
  insuranceAuthority = await k("ins_auth", mid);
const margin = await k("margin", enc.encode(provider.address), byte(makerId)),
  trader = await k("margin", enc.encode(owner.address), byte(9000)),
  position = await k("iso", enc.encode(margin), mid, zero),
  registration = await k("maker", byte(makerId)),
  lane = await k("maker_cap", byte(makerId), mid, zero),
  record = await k("exec", enc.encode(position)),
  traderRecord = await k("exec", enc.encode(trader));
const book = await pda(
    producer,
    "book",
    enc.encode(provider.address),
    enc.encode(position),
  ),
  price = await pda(producer, "price", enc.encode(book)),
  programData = getAddressDecoder().decode(await read(producer), 4);
const page = { market: id, shard: 0, side: "short" as const, index: 0n },
  pageKey = await riskPageAddress(page);
const govern = { governance, protocol, domain, market, marketState },
  accounts = { domain, market, marketState, risk, funding, accumulator };
const gateway = { domain, vault, vaultAuthority, ledger, mint };
const cash = (k: Address) =>
  read(k).then((b) => getTokenDecoder().decode(b).amount);
const rp = () =>
  read(risk).then((b) => getV03MarketRiskEntryDecoder(clearingSchema).decode(b));
const fa = () =>
  read(accumulator).then((b) => c.getFundingAccumulatorDecoder().decode(b));
const clock = async () => {
  const b = await read(address("SysvarC1ock11111111111111111111111111111111"));
  return b.readBigInt64LE(32);
};
const waitUntil = async (target: bigint) => {
  const timeout = Date.now() + 120_000;
  while ((await clock()) < target) {
    if (Date.now() >= timeout) throw Error("Validator Clock failed to reach " + target);
    await new Promise((r) => setTimeout(r, 220));
  }
};
const refresh = c.getRefreshFundingMarkInstruction({ ...accounts, feed });
const final = (epoch: bigint) =>
  c.getFinalizeFundingInstruction({ ...accounts, epoch });
const publishPrice = async (anchor: bigint) =>
  m.getPublishInstruction({
    actor: provider,
    book,
    price,
    expectedEpoch: 1n,
    expectedSequence: m.getPriceDecoder().decode(await read(price)).sequence,
    anchor,
  });
const mark = async (value: bigint, micro = 0n) =>
  o.getPublishInstruction({
    authority: oracle,
    feed,
    expected: o.getLocalMarkDecoder().decode(await read(feed)).sequence,
    price: value * 1_000_000n + micro,
    confidence: 0n,
  });
const financial = [
  trader,
  traderRecord,
  position,
  record,
  lane,
  pageKey,
  ledger,
  vault,
  settlement,
];
const bytes = (keys: Address[]) => Promise.all(keys.map(read));
async function reject(
  label: string,
  ix: Instruction[],
  signers: Keypair[],
  err: ExpectedInstructionError,
) {
  const keys = [risk, funding, accumulator, ...financial],
    before = await bytes(keys);
  await h.send(label, ix, signers, err);
  assert.deepEqual(await bytes(keys), before, label);
}
const journal: { manifest: string; sequence: string; epoch: string }[] = [];
const observation = async () => {
  const x = await readV03FundingReport(rpc, dom.id, id);
  assert(x.kind === "ready", x.kind);
  return x;
};
const sendSample = async (label: string, observed?: Awaited<ReturnType<typeof observation>>) => {
  const x = observed ?? await observation();
  await h.send(
    label,
    [
      c.getSamplePremiumInstruction({
        ...accounts,
        reporter,
        role,
        ...x.report,
      }),
    ],
    [reporter],
  );
  journal.push({
    epoch: String(x.report.epoch),
    sequence: String(x.report.sequence + 1n),
    manifest: x.manifest,
  });
  return x;
};
const kit = (i: TransactionInstruction): Instruction => ({
  programAddress: i.programId.address,
  accounts: i.keys.map((x) => ({
    address: x.pubkey.address,
    role: x.isSigner
      ? x.isWritable
        ? AccountRole.WRITABLE_SIGNER
        : AccountRole.READONLY_SIGNER
      : x.isWritable
        ? AccountRole.WRITABLE
        : AccountRole.READONLY,
  })),
  data: i.data,
});
const json = (v: unknown) =>
  JSON.stringify(v, (_, x) => (typeof x === "bigint" ? String(x) : x), 2);
  await h.send(
    "fund local market actors",
    [provider, reporter, oracle, governance].map((x) =>
      getTransferSolInstruction({
        source: payer,
        destination: x.address,
        amount: 250_000_000n,
      }),
    ),
  );
  await h.send(
    "provision maker collateral wallet",
    [
      getCreateAccountInstruction({
        payer,
        newAccount: source,
        lamports: await h.rent(165),
        space: 165n,
        programAddress: TOKEN_PROGRAM_ADDRESS,
      }),
      getInitializeAccount3Instruction({
        account: source.address,
        mint,
        owner: provider.address,
      }),
      getMintToInstruction({
        mint,
        token: source.address,
        mintAuthority: payer,
        amount: 500n * lots + 1n,
      }),
      getMintToInstruction({
        mint,
        token: wallet,
        mintAuthority: payer,
        amount: 50n * lots,
      }),
    ],
    [source],
  );
  await h.send(
    "list funding market",
    [
      c.getListMarketInstruction({ ...govern, id, crossEligible: 1 }),
      o.getInitializeInstruction({ authority: oracle, feed, market: id }),
      c.getConfigureMarketInstruction({
        ...govern,
        revision: 1n,
        riskFeed: feed,
        initialBps: 1000,
        maintenanceBps: 500,
      }),
      c.getInitializeLocalRiskInstruction({
        ...govern,
        risk,
        confidenceBps: 100,
      }),
    ],
    [governance, oracle],
  );
  await h.send(
    "seed market insurance and committed budget",
    [
      c.getInitializeMarketReservesInstruction({
        ...govern,
        mint,
        insuranceVault,
        insuranceAuthority,
        insurance,
        fees,
        settlement,
      }),
      c.getTopUpInsuranceInstruction({
        funder: provider,
        ...accounts,
        mint,
        insuranceVault,
        insuranceAuthority,
        insurance,
        source: source.address,
        amount: 1n,
      }),
      c.getInitializeExposureBudgetInstruction({
        ...govern,
        budget,
        maximum: 8n * lots,
        makerStressBps: 200,
      }),
      c.getConfigureRiskLayoutInstruction({
        ...govern,
        layout,
        tickWidth: 1_000_000_000_000n,
        shards: 1,
        cohortBaseCap: 8n * lots,
      }),
    ],
    [provider, governance],
  );
  await h.send(
    "register maker and deposit its collateral",
    [
      c.getRegisterMakerInstruction({
        ...govern,
        owner: provider,
        margin,
        registration,
        producer,
        programData,
        id: makerId,
        approvedHash: createHash("sha256")
          .update(await read(programData))
          .digest(),
      }),
      c.getDepositInstruction({
        ...gateway,
        owner: provider,
        margin,
        wallet: source.address,
        amount: 500n * lots,
      }),
    ],
    [provider, governance],
  );
  const levels = (rows: [bigint, bigint][]) =>
    Array.from({ length: 8 }, (_, i) => ({
      endLots: rows[i]?.[0] ?? 0n,
      offset: rows[i]?.[1] ?? 0n,
      slope: 0n,
    }));
  await h.send(
    "publish two-level bid and firm ask",
    [
      m.getCreateBookInstruction({
        owner: provider,
        book,
        price,
        capital: position,
        domain,
        market,
        id: makerId,
        updater: provider.address,
        expiry: 1_000_000n,
        shape: {
          mode: 1,
          ttlSlots: 800,
          target: 0n,
          skewStep: 1n,
          skewTick: 0n,
          longCap: 8n * lots,
          shortCap: 8n * lots,
          bidCount: 2,
          askCount: 1,
          bids: levels([
            [1n, 2n],
            [8n * lots, 18n],
          ]),
          asks: levels([[8n * lots, 0n]]),
        },
      }),
      m.getPublishInstruction({
        actor: provider,
        book,
        price,
        expectedEpoch: 1n,
        expectedSequence: 0n,
        anchor: 110n,
      }),
    ],
    [provider],
  );
  await h.send(
    "assign isolated maker lane",
    [
      c.getOpenMakerLaneInstruction({
        ...govern,
        owner: provider,
        registration,
        margin,
        budget,
        position,
        lane,
        producer,
        programData,
        book,
        price,
        amount: 500n * lots,
        baseLimit: 8n * lots,
      }),
      c.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin,
        position,
        record,
      }),
    ],
    [governance, provider],
  );
  await h.send(
    "fund independent cross trader",
    [
      c.getCreateMarginInstruction({
        owner,
        domain,
        margin: trader,
        id: 9000,
        mode: 1,
      }),
      c.getDepositInstruction({
        ...gateway,
        owner,
        margin: trader,
        wallet,
        amount: 50n * lots,
      }),
      c.getPrepareCrossRecordInstruction({
        payer,
        margin: trader,
        record: traderRecord,
      }),
    ],
    [owner],
  );
  const chain = await riskDirectoryPath(page);
  await h.send("prepare maker risk directory", [
    c.getPrepareDirectoryRootInstruction({
      payer,
      layout,
      node: chain[0].address,
      side: 1,
      shard: 0,
    }),
  ]);
  for (let i = 1; i < chain.length; i += 5)
    await h.send(
      "prepare maker risk directory " + i,
      chain.slice(i, i + 5).map((n, j) =>
        c.getPrepareDirectoryChildInstruction({
          payer,
          parent: chain[i + j - 1].address,
          node: n.address,
          level: n.level,
          prefix: n.prefix,
        }),
      ),
    );
  await h.send("prepare short position page", [
    c.getPrepareTickPageInstruction({
      payer,
      leaf: chain.at(-1)!.address,
      page: pageKey,
      pageId: 0n,
    }),
  ]);
  const expires = (await clock()) + 1800n;
  await h.send(
    "grant market-scoped reporter",
    [
      c.getGrantRoleInstruction({
        ...govern,
        tag: 1,
        key: reporter.address,
        role,
        expiry: expires,
      }),
    ],
    [governance],
  );
  const { genesis } = c
      .getOrderSigningDomainDecoder()
      .decode(await read(signing)),
    traderState = getV03MarginDecoder(clearingSchema).decode(await read(trader)),
    exec = c.getExecutionRecordDecoder().decode(await read(traderRecord));
  const open = await buildV03MarketOrder(
    "explicit",
    {
      signer: owner,
      domain,
      signing,
      market,
      marketState,
      risk,
      layout,
      budget,
      fees,
      ledger,
      margin: trader,
      record: traderRecord,
      intent: {
        genesis,
        schema: clearingSchema,
        signatureVersion: clearingSchema,
        market: id,
        buy: true,
        quantity: lots,
        allIn: lots * 110n + fee,
        maxFee: fee,
        expectedMarginSequence: traderState.sequence,
        expectedSequence: exec.sequence,
        expectedGeneration: 1n,
        nonce: exec.orderNonce,
        expiryTime: expires,
        expirySlot:
          BigInt(await rpc.call("getSlot", [{ commitment: "confirmed" }])) +
          20000n,
        candidates: [
          {
            id: makerId,
            authorityEpoch: 1n,
            shapeEpoch: 1n,
            controlEpoch: 1n,
            depthEpoch: 1n,
            exactLots: lots,
          },
        ],
      },
    },
    {
      nominees: [
        {
          id: makerId,
          registration,
          lane,
          position,
          record,
          producer,
          programData,
          book,
          price,
        },
      ],
      pages: [page],
    },
  );
  const [create, table] = await AddressLookupTableProgram.createLookupTable({
    authority: payer.publicKey,
    payer: payer.publicKey,
    recentSlot: await rpc.call("getSlot", [{ commitment: "finalized" }]),
  });
  await h.send("create signed route lookup table", [kit(create)]);
  const keys = [
    ...new Set(
      open
        .accounts!.filter((a) => a.address !== owner.address)
        .map((a) => a.address),
    ),
  ];
  for (let i = 0; i < keys.length; i += 18)
    await h.send("extend signed route lookup table " + i, [
      kit(
        AddressLookupTableProgram.extendLookupTable({
          authority: payer.publicKey,
          payer: payer.publicKey,
          lookupTable: table,
          addresses: keys.slice(i, i + 18).map((x) => new PublicKey(x)),
        }),
      ),
    ]);
  tables.push(
    new AddressLookupTableAccount({
      key: table,
      state: AddressLookupTableAccount.deserialize(await read(table.address)),
    }),
  );
  async function captureBank(stage: "pending" | "bank") {
    const bankKeys = [
      ...new Set([
        wallet,
        protocol,
        governance.address,
        mint,
        margin,
        source.address,
        owner.address,
        signing,
        table.address,
        budget,
        layout,
        fees,
        insurance,
        marketState,
        domain,
        market,
        risk,
        funding,
        accumulator,
        role,
        feed,
        registration,
        lane,
        position,
        book,
        price,
        producer,
        programData,
        payer.address,
        reporter.address,
        oracle.address,
        provider.address,
        ...financial,
      ]),
    ];
    const bank = await rpc.call("getMultipleAccounts", [
      bankKeys,
      { encoding: "base64", commitment: "finalized" },
    ]);
    const missing = bankKeys.filter((_, i) => bank.value[i] === null);
    assert.deepEqual(
      missing,
      stage === "pending" ? [funding, accumulator] : [],
    );
    const keys = bankKeys.filter((_, i) => bank.value[i] !== null);
    writeFileSync(
      dir + "/" + stage + ".json",
      json({
        slot: bank.context.slot,
        keys,
        accounts: bank.value.filter((a: unknown) => a !== null),
        protocol,
        signing,
        table: table.address,
        gateway: { mint, wallet, vault, vaultAuthority, ledger },
        maker: {
          makerId,
          registration,
          margin,
          lane,
          position,
          record,
          book,
          price,
          producer,
          programData,
        },
        marketAccounts: { fees, budget, layout, insurance, pageKey },
        domain,
        domainId: dom.id,
        market,
        marketState,
        id,
        risk,
        funding,
        accumulator,
        role,
        feed,
        book,
        price,
        financial,
        provider: provider.address,
      }),
    );
  }
  await flush();
  await captureBank("pending");
  const t = await clock();
  if (t % 60n > 2n) await waitUntil(t + 60n - (t % 60n));
  await h.send(
    "initialize compressed funding and publish first mark",
    [
      c.getInitializeFundingInstruction({
        ...govern,
        ...accounts,
        compressed: true,
        impactAtoms: 150n,
        hourlyCapBps: 100,
        maxDeviationBps: 2500,
        universeRevision: 1n,
        makers: [makerId],
      }),
      await mark(100n),
    ],
    [oracle, governance],
  );
  await h.send("authenticate first funding mark", [refresh]);
  const deadline = (await rp()).nextFundingTime;
  await h.send(
    "activate funded funding market",
    [
      c.getActivateLocalMarketInstruction({
        ...govern,
        risk,
        layout,
        budget,
        insurance,
        fees,
        revision: 2n,
      }),
      await publishPrice(110n),
    ],
    [governance, provider],
  );
  await h.send(openLabel, [open], [owner]);
  const locked = await bytes(financial);
  const initial = await sendSample("sample two lots covering 150 quote atoms");
  assert.deepEqual(
    [
      initial.report.lots,
      initial.report.bidGross,
      initial.report.askGross,
      (await fa()).lastRate,
    ],
    [2n, 200n, 220n, 0n],
  );
  const x = await observation();
  const sample = (values: Partial<typeof x.report> = {}) =>
    c.getSamplePremiumInstruction({
      ...accounts,
      reporter,
      role,
      ...x.report,
      ...values,
    });
  await reject(
    "refuse foreign reporter",
    [
      c.getSamplePremiumInstruction({
        ...accounts,
        reporter: provider,
        role,
        ...x.report,
      }),
    ],
    [provider],
    "InvalidSeeds",
  );
  await reject(
    "refuse replayed sample",
    [sample({ sequence: 0n })],
    [reporter],
    6031,
  );
  await reject(
    "refuse stale observation",
    [sample({ observedSlot: 0n })],
    [reporter],
    6030,
  );
  await reject(
    "refuse wrong universe revision",
    [sample({ universeRevision: 2n })],
    [reporter],
    6029,
  );
  await reject("refuse premature finalization", [final(0n)], [], 6032);
  await h.send(
    "revoke report authority",
    [
      c.getUpdateRoleInstruction({
        governance,
        protocol,
        domain,
        role,
        expiry: 0n,
      }),
    ],
    [governance],
  );
  await reject("refuse revoked role", [sample()], [reporter], 6001);
  await h.send(
    "restore report authority",
    [
      c.getUpdateRoleInstruction({
        governance,
        protocol,
        domain,
        role,
        expiry: expires,
      }),
    ],
    [governance],
  );
  await waitUntil((await fa()).acceptedAt + 2n);
  const fresh = await observation();
  for (const [label, change] of [
    ["short bid depth", { bidDepth: 1n }],
    ["short ask depth", { askDepth: 1n }],
    ["crossed spread", { bidGross: 221n }],
    ["excessive ask", { askGross: 260n }],
    ["undersized sample", { lots: 1n }],
  ] as const) {
    await reject(
      "refuse " + label,
      [
        c.getSamplePremiumInstruction({
          ...accounts,
          reporter,
          role,
          ...fresh.report,
          ...change,
        }),
      ],
      [reporter],
      6029,
    );
  }
  for (let sampleAt = await clock(); sampleAt < deadline - 1n; sampleAt += 5n) {
    await waitUntil(sampleAt);
    if ((await clock()) >= deadline - 1n) break;
    await h.send(
      "refresh published depth and mark " + sampleAt,
      [await publishPrice(114n), await mark(100n)],
      [provider, oracle],
    );
    await h.send("authenticate published mark " + sampleAt, [refresh]);
    const observed = await readV03FundingReport(rpc, dom.id, id);
    if (observed.kind === "due") break;
    assert(observed.kind === "ready", observed.kind);
    const accepted = await sendSample("sample positive premium " + sampleAt, observed);
    assert.deepEqual(
      [accepted.report.bidGross, accepted.report.askGross],
      [208n, 228n],
    );
  }
  assert.deepEqual(await bytes(financial), locked);
  await waitUntil(deadline + 1n);
  await h.send(
    "accept post-boundary oracle price",
    [await mark(120n)],
    [oracle],
  );
  await h.send("retain pre-boundary mark during oracle refresh", [refresh]);
  const boundary = c.getMarketFundingDecoder().decode(await read(funding));
  assert.equal(boundary.boundaryPrice, 100_000_000n);
  assert.equal((await rp()).price, 120_000_000n);
  const due = await readV03FundingReport(rpc, dom.id, id);
  assert.equal(due.kind, "due");
  await reject(
    "revert finalization on duplicate within transaction",
    [final(0n), final(0n)],
    [],
    6031,
  );
  await h.send("permissionless covered finalization", [final(0n)]);
  const end = await rp();
  assert.equal(end.fundingEpoch, 1n);
  assert(end.fundingIndex > 0n && end.fundingIndex < 10n ** 12n);
  assert.equal(end.nextFundingTime, deadline + 60n);
  await reject("refuse finalized epoch replay", [final(0n)], [], 6031);
  assert.deepEqual(await bytes(financial), locked);
  const state = getV03MarginDecoder(clearingSchema).decode(await read(trader)),
    beforePool = c.getSettlementShardDecoder().decode(await read(settlement)),
    walletBefore = await cash(wallet);
  const take = withWithdrawalAccounts(
    c.getWithdrawInstruction({
      ...gateway,
      owner,
      margin: trader,
      wallet,
      amount: 1n,
    }),
    [{ id, state: marketState, risk, settlement }],
  );
  await h.send("withdraw with open fractional due funding", [take], [owner]);
  const paid = getV03MarginDecoder(clearingSchema).decode(await read(trader)),
    pool = c.getSettlementShardDecoder().decode(await read(settlement));
  const unit = 10n ** 12n,
    credit = lots * end.fundingIndex,
    charged = (credit + unit - 1n) / unit;
  assert.equal(paid.cash, state.cash - charged - 1n);
  assert.equal(await cash(wallet), walletBefore + 1n);
  assert.deepEqual(
    [
      paid.slots[0].basis,
      paid.slots[0].funding,
      paid.slots[0].trading,
      paid.slots[0].checkpoint,
    ],
    [lots * 110n * unit, 0n, 0n, credit],
  );
  assert.equal(pool.poolSubatoms - beforePool.poolSubatoms, credit);
  assert.equal(
    pool.dustSubatoms - beforePool.dustSubatoms,
    charged * unit - credit,
  );
  const opposed = getV03IsolatedDecoder(clearingSchema).decode(await read(position)).core;
  assert.equal(opposed.q, -lots);
  assert.equal(opposed.checkpoint - opposed.q * end.fundingIndex, credit);
  if (claims) {
    // One materialized epoch, a funded opposing collection and a live maker position.
    const pay = (amount: bigint, minimum = amount) =>
      buildV03ProfitPayment(
        {
          signer: provider,
          domain,
          market,
          marketState,
          risk,
          layout,
          ledger,
          margin,
          record,
          requested: amount,
          minimum,
        },
        { settlement, position, pages: [pageKey] },
      );
    const readMaker = async () =>
      getV03IsolatedDecoder(clearingSchema).decode(await read(position));
    const initial = await readMaker();
    const custody = await cash(vault);
    const funded = c.getCashLedgerDecoder().decode(await read(ledger));
    assert(
      credit > 5n * unit,
      "epoch must produce payable funding after trading loss",
    );
    await reject(
      "trading debt exceeds positive funding credit",
      [pay(1n)],
      [provider],
      6012,
    );
    await h.send(
      "publish favorable mark on open short",
      [await mark(109n)],
      [oracle],
    );
    await h.send("authenticate favorable mark on open short", [refresh]);
    await h.send(
      "checkpoint funding without realizing open trading gain",
      [pay(0n)],
      [provider],
    );
    const checked = await readMaker();
    assert.deepEqual(
      [
        checked.core.q,
        checked.core.basis,
        checked.core.trading,
        checked.core.checkpoint,
        checked.core.funding,
        checked.cash,
      ],
      [-lots, -110n * lots * unit, 0n, -credit, credit, initial.cash],
    );
    assert.deepEqual(
      c.getSettlementShardDecoder().decode(await read(settlement)),
      pool,
    );
    await h.send(
      "publish fractional trading loss on open short",
      [await mark(110n, 2000n)],
      [oracle],
    );
    await h.send("authenticate fractional trading loss on open short", [
      refresh,
    ]);
    const loss = lots * 2000n * (unit / 1_000_000n);
    const eligible = (credit - loss) / unit;
    assert(eligible > 0n && eligible < credit / unit);
    await reject(
      "one atom above net funding is ineligible",
      [pay(eligible + 1n)],
      [provider],
      6012,
    );
    await h.send(
      "pay funding net of same-market trading loss",
      [pay(eligible)],
      [provider],
    );
    const last = await readMaker();
    const residual = credit - loss - eligible * unit;
    const lastPool = c
      .getSettlementShardDecoder()
      .decode(await read(settlement));
    const lastLedger = c.getCashLedgerDecoder().decode(await read(ledger));
    assert.deepEqual(
      [
        last.core.q,
        last.core.basis,
        last.core.trading,
        last.core.funding,
        last.core.checkpoint,
        last.cash,
      ],
      [
        -lots,
        checked.core.basis - loss,
        0n,
        residual,
        -credit,
        checked.cash + eligible,
      ],
    );
    assert.deepEqual(
      [
        pool.poolSubatoms - lastPool.poolSubatoms,
        lastPool.dustSubatoms,
        lastLedger.activeAtoms - funded.activeAtoms,
        funded.settlementAtoms - lastLedger.settlementAtoms,
        lastLedger.feeAtoms,
      ],
      [eligible * unit, pool.dustSubatoms, eligible, eligible, funded.feeAtoms],
    );
    assert.equal(await cash(vault), custody);
    // The long still has exactly the opposing open trading gain and the common epoch checkpoint.
    const long = getV03MarginDecoder(clearingSchema).decode(await read(trader));
    assert.deepEqual(long, paid);
    assert.equal(last.core.q + long.slots[0].q, 0n);
    assert.equal(
      loss + residual,
      lastPool.poolSubatoms - beforePool.poolSubatoms,
    );
    await reject(
      "fractional funding residue cannot fund a second atom",
      [pay(1n)],
      [provider],
      6012,
    );
  }
  await flush();
  await captureBank("bank");
  writeFileSync(
    dir + "/summary.json",
    json({
      stats: checks,
      id,
      journal,
      index: end.fundingIndex,
      lots,
      unchanged: financial,
      deadline,
      funding,
      accumulator,
      risk,
      reporter: reporter.address,
      market,
      trader,
      position,
      settlement,
    }),
  );
} finally {
  ws.close();
}
