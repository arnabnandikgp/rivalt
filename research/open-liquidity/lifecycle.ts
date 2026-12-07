// Signed native PL01 lifecycle. All financial accounts are created by ordinary instructions.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import {
  address,
  createNoopSigner,
  getAddressDecoder,
  getBase58Encoder,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import {
  getCreateAssociatedTokenIdempotentInstruction,
  getMintToInstruction,
  getTokenDecoder,
} from "@solana-program/token";
import * as c from "@rivalt/sdk/unified";
import * as sdk from "@rivalt/sdk";
import * as m from "@rivalt/sdk/v03-maker";
import { flatBook } from "../../packages/maker-kit/src/index.js";
import {
  pda,
  account as clearingPda,
  key,
  u32,
  shard,
  walletAccount,
  traderAccounts,
  type Venue,
} from "../../packages/local-demo/src/chain.js";
import { fixtureKey } from "../../tests/rpc-contract/harness.js";
import {
  payer,
  operator,
  program,
  bytes,
  account,
  hash,
  ix,
  pub,
  rpc,
  submit,
  u64,
  rent,
  directory,
} from "./bank.js";

const passive = process.env.PL_PASSIVE === "1";
const commitment = process.env.PL_THIN === "1" ? 5n : 1000n;
const idle = 1100n - commitment;
const strategy = await import("./passive.js");
const id = Number(process.env.PL_REGISTRY_ID ?? 500),
  tag = String(id);
const venue: Venue = await (
  await fetch("http://127.0.0.1:18124/config")
).json();
assert.equal(venue.schema, 7);
assert.equal(venue.genesis, await rpc.call("getGenesisHash"));
const market = venue.markets[process.env.PL_FUNDING === "1" ? 1 : 0],
  mid = u32(market.id);
const { domain, mint, ledger, vault, vaultAuthority } = venue;
const governance = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
);
const protocol = await clearingPda("cfg");
const config = await fixtureKey("pl-config-" + tag),
  authority = await pda(program, "pl-owner", key(config.address)),
  owner = createNoopSigner(authority);
const trader = await fixtureKey("pl-trader-" + tag),
  outsider = await fixtureKey("pl-outsider-" + tag);
const margin = await clearingPda("margin", key(authority), u32(id)),
  registration = await clearingPda("maker", u32(id));
const position = await clearingPda("iso", key(margin), mid, shard),
  lane = await clearingPda("maker_cap", u32(id), mid, shard),
  record = await clearingPda("exec", key(position));
const producer = m.RIVALT_V03_MAKER_PROGRAM_ADDRESS;
const programData = getAddressDecoder().decode(
    (await bytes(producer)).subarray(4, 36),
  ),
  approvedHash = Buffer.from(hash(await bytes(programData)), "hex");
const book = await pda(producer, "book", key(authority), key(position)),
  price = await pda(producer, "price", key(book));
const wallet = await walletAccount(authority, mint),
  publication = await sdk.firmPublicationAddress(lane);
const priceProgram = (await fixtureKey("open-liquidity-oracle-publisher"))
  .address;
const strategyUpdater = await pda(priceProgram, "pl-price", key(book));
const configSize = 41 + 12 * 32;
const scope = [
  domain,
  market.market,
  mint,
  wallet,
  margin,
  registration,
  lane,
  position,
  book,
  price,
  publication,
  producer,
];
const additional = (ins: Instruction, keys: Address[]): Instruction => ({
  ...ins,
  accounts: [
    ...ins.accounts!,
    ...keys.map((address) => ({ address, role: 1 as const })),
  ],
});
async function wrapped(
  ins: Instruction,
  op = operator,
  auth = authority,
  sequence?: bigint,
) {
  const state = await bytes(config.address);
  return ix(
    program,
    [
      [op.address, 2],
      [config.address, 1],
      [auth, 0],
      [ins.programAddress, 0],
      ...ins.accounts!.map(
        (a) =>
          [a.address, a.address === authority ? a.role & 1 : a.role] as [
            Address,
            number,
          ],
      ),
    ],
    Buffer.concat([
      Buffer.of(1),
      u64(sequence ?? state.readBigUInt64LE(1)),
      Buffer.from(ins.data!),
    ]),
  );
}
const own = async (label: string, ins: Instruction, others: Keypair[] = []) =>
  submit(label, [await wrapped(ins)], [operator, ...others]);
const common = {
  ...market,
  domain,
  owner,
  margin,
  registration,
  position,
  lane,
  record,
  book,
  price,
  producer,
  programData,
  ledger,
  vault,
  vaultAuthority,
  mint,
  wallet,
  protocol,
  governance,
};
const state = async () => c.getIsolatedDecoder().decode(await bytes(position));
const rootCash = async () =>
  c.getMarginDecoder().decode(await bytes(margin)).cash;
const amount = async (wallet: Address) =>
  getTokenDecoder().decode(await bytes(wallet)).amount;
const transferSol = (to: Address, n: bigint) =>
  getTransferSolInstruction({ source: payer, destination: to, amount: n });
const fundToken = async (who: Address, n: bigint) => {
  const ata = await walletAccount(who, mint);
  return [
    getCreateAssociatedTokenIdempotentInstruction({
      payer,
      owner: who,
      mint,
      ata,
    }),
    getMintToInstruction({ mint, token: ata, mintAuthority: payer, amount: n }),
  ];
};
const otherConfig = await fixtureKey("pl-other-config-" + tag);
const foreign = await pda(program, "pl-owner", key(otherConfig.address));
const tw = await walletAccount(trader.address, mint),
  t = await traderAccounts(trader.address, market.id);
const tm = {
  ...market,
  ...t,
  owner: trader,
  domain,
  mint,
  ledger,
  vault,
  vaultAuthority,
  wallet: tw,
};
if (await account(config.address)) throw Error("Use a fresh PL_REGISTRY_ID");
const result: Record<string, unknown> = {
  marketId: market.id,
  registration,
  lane,
  position,
  margin,
  trader: trader.address,
  traderPosition: t.position,
  schema: 7,
  id,
  config: config.address,
  authority,
  program,
};
await submit("fund sponsor PDA, independent trader, test collateral", [
  transferSol(authority, 200_000_000n),
  transferSol(operator.address, 10_000_000n),
  transferSol(trader.address, 80_000_000n),
  ...(await fundToken(authority, 1100n)),
  ...(await fundToken(trader.address, 1000n)),
]);
await submit(
  "initialize sponsor configuration",
  [
    getCreateAccountInstruction({
      payer,
      newAccount: config,
      lamports: await rent(configSize),
      space: BigInt(configSize),
      programAddress: program,
    }),
    ix(
      program,
      [
        [operator.address, 2],
        [config.address, 3],
        [authority, 0],
      ],
      Buffer.concat([Buffer.of(0), ...scope.map(pub)]),
    ),
  ],
  [config, operator],
);
const reg = c.getRegisterMakerInstruction({ ...common, id, approvedHash });
await submit(
  "wrong controller operator",
  [await wrapped(reg, outsider)],
  [outsider, governance],
  "InvalidAccountData",
);
await submit(
  "different pool authority",
  [await wrapped(reg, operator, foreign)],
  [operator, governance],
  "InvalidSeeds",
);
await own("PDA enroll ordinary maker and margin", reg, [governance]);
const deposit = c.getDepositInstruction({ ...common, amount: 1100n });
const before = await bytes(config.address);
const staleDeposit = await wrapped(deposit);
await own("PDA deposit test USDC", deposit);
await submit(
  "repeat spent controller sequence",
  [staleDeposit],
  [operator],
  "InvalidAccountData",
);
assert.equal(await rootCash(), 1100n);
assert.equal(await amount(wallet), 0n);
assert.equal(
  (await bytes(config.address)).readBigUInt64LE(1),
  before.readBigUInt64LE(1) + 1n,
);
await own(
  "PDA create authenticated producer book",
  m.getCreateBookInstruction({
    ...common,
    capital: position,
    id,
    shape: passive ? strategy.shape(20n) : flatBook(20n),
    updater: passive ? strategyUpdater : operator.address,
    expiry: 4_000_000_000n,
  }),
);
const publish = (
  actor: typeof owner,
  seq: bigint,
  anchor: bigint,
  epoch = 1n,
) =>
  m.getPublishInstruction({
    actor,
    book,
    price,
    expectedEpoch: epoch,
    expectedSequence: seq,
    anchor,
  });
await own("owner publish canonical quote", publish(owner, 0n, 100n));
await submit(
  "unauthorized delegated reprice",
  [publish(outsider, 1n, 98n)],
  [outsider],
  6002,
);
const budget = c.getExposureBudgetDecoder().decode(await bytes(market.budget));
await submit(
  "governance assigns exclusive base capacity",
  [
    c.getConfigureExposureBudgetInstruction({
      ...common,
      maximum: budget.maximum + 20n,
      expectedRevision: budget.riskRevision,
      makerStressBps: budget.makerStressBps,
    }),
  ],
  [governance],
);
await own(
  "PDA open funded lane",
  c.getOpenMakerLaneInstruction({
    ...common,
    baseLimit: 20n,
    amount: commitment,
  }),
  [governance],
);
await submit("prepare lane risk membership", [
  c.getPreparePositionRecordInstruction({ ...common, payer }),
]);
assert.deepEqual([await rootCash(), (await state()).cash], [idle, commitment]);
const withdraw = (destination: Address, n: bigint) =>
  c.getWithdrawInstruction({ ...common, wallet: destination, amount: n });
await submit(
  "refuse foreign withdrawal destination",
  [await wrapped(withdraw(tw, 1n))],
  [operator],
  "InvalidArgument",
);
await own("withdraw idle root collateral", withdraw(wallet, idle));
assert.equal(await amount(wallet), idle);
await submit(
  "reserve lane capital against root withdrawal",
  [await wrapped(withdraw(wallet, 1n))],
  [operator],
  6009,
);
await own(
  "authorize claims-only delegate",
  c.getSetDelegateInstruction({
    ...common,
    key: operator.address,
    expiry: 4_000_000_000n,
    flags: 4,
  }),
);
await submit(
  "fund unrelated trader isolated position",
  [
    c.getCreateMarginInstruction({ ...tm, id: market.id, mode: 0 }),
    c.getCreateIsolatedPositionInstruction({ ...tm, subId: 0 }),
    c.getPreparePositionRecordInstruction({ ...tm, payer: trader }),
    c.getDepositInstruction({ ...tm, amount: 1000n }),
    c.getMoveIsolatedCashInstruction({
      ...tm,
      amount: 1000n,
      toPosition: true,
    }),
  ],
  [trader],
);
const protocolBinding = c
  .getOrderSigningDomainDecoder()
  .decode(await bytes(venue.signing));
const pages = ["long", "short"].flatMap((side) =>
  [-1n, 0n].map((index) => ({
    market: market.id,
    side: side as "long" | "short",
    index,
    shard: 0,
  })),
);
const info = {
  id,
  producer,
  programData,
  registration,
  lane,
  position,
  record,
  book,
  price,
};
async function trade(
  buy: boolean,
  policy: "explicit" | "best" | "bestOfMenu" = "explicit",
) {
  const [root, ex, pos, bookState, laneState] = await Promise.all([
    bytes(t.margin).then((b) => c.getMarginDecoder().decode(b)),
    bytes(t.record).then((b) => c.getExecutionRecordDecoder().decode(b)),
    bytes(t.position).then((b) => c.getIsolatedDecoder().decode(b)),
    bytes(book).then((b) => m.getBookDecoder().decode(b)),
    bytes(lane).then((b) => c.getMakerLaneDecoder().decode(b)),
  ]);
  const selection =
    policy === "bestOfMenu"
      ? {
          kind: policy,
          generations: [1n],
          grossLimit: buy ? 120n : 80n,
          vectors: [[1n, 0n, 0n]],
        }
      : { kind: policy };
  return sdk.buildUnifiedMarketOrder(
    selection,
    {
      ...tm,
      signer: trader,
      signing: venue.signing,
      intent: {
        schema: 7,
        signatureVersion: 7,
        genesis: protocolBinding.genesis,
        market: market.id,
        buy,
        quantity: 1n,
        allIn: buy ? 120n : 80n,
        maxFee: 1n,
        expectedMarginSequence: root.sequence,
        expectedSequence: ex.sequence,
        expectedGeneration: pos.core.generation,
        nonce: ex.orderNonce,
        expirySlot: BigInt(await rpc.call("getSlot")) + 1000n,
        expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 100n,
        candidates: [
          {
            id,
            authorityEpoch: 1n,
            shapeEpoch: bookState.structuralEpoch,
            controlEpoch: bookState.structuralEpoch,
            depthEpoch: laneState.depthEpoch,
            exactLots: policy === "explicit" ? 1n : 0n,
          },
        ],
      },
    },
    {
      traderPosition: t.position,
      nominees: [
        policy === "bestOfMenu"
          ? { ...info, firmPublication: publication }
          : info,
      ],
      pages,
    },
  );
}
if (passive) {
  const results = await strategy.compete({
    market,
    sponsor: info,
    priceProgram,
    updater: strategyUpdater,
    trader,
    config: config.address,
    root: t.margin,
    record: t.record,
    position: t.position,
    domain,
    signing: venue.signing,
    genesis: protocolBinding.genesis,
    pages,
    thin: commitment === 5n,
    wrongRisk: venue.markets[1].risk,
  });
  Object.assign(result, { routes: results });
} else {
  const signOpen = await trade(true);
  const opened = await submit(
    "unrelated trader buys from PDA lane",
    [signOpen],
    [trader],
  );
  assert.deepEqual(
    [(await state()).core.q, (await state()).cash],
    [-1n, 1000n],
  );
  for (const a of [authority, config.address, wallet])
    assert(!opened.keys.includes(a));
  await submit("stale signed trader order", [signOpen], [trader], 6025);
  await submit(
    "refuse retirement with open exposure",
    [await wrapped(c.getRetireMakerLaneInstruction(common))],
    [operator],
    6012,
  );
  const releaseBase = c.getRetireMakerLaneInstruction(common);
  const release = {
    ...releaseBase,
    data: createHash("sha256")
      .update("global:release_flat_maker_capital")
      .digest()
      .subarray(0, 8),
  };
  if (process.env.PL_CLAIM_EXIT === "1") {
    await submit(
      "refuse release while exposed",
      [await wrapped(release)],
      [operator],
      6012,
    );
  }
  const badLane = c.getRetireMakerLaneInstruction({
    ...common,
    lane: market.nominees[0].lane,
  });
  await submit(
    "substituted funded lane",
    [await wrapped(badLane)],
    [operator],
    "InvalidArgument",
  );
  const makerCtrl = await clearingPda("maker_ctrl", key(position));
  const managed = c.getManageMakerLaneInstruction({
    ...common,
    controller: makerCtrl,
    expectedEpoch: 1n,
    expectedDepth: 1n,
    ...flatBook(20n),
    mode: 3,
    updater: operator.address,
    expiry: 4_000_000_000n,
  });
  const staleDepth = c.getManageMakerLaneInstruction({
    ...common,
    controller: makerCtrl,
    expectedEpoch: 1n,
    expectedDepth: 0n,
    ...flatBook(20n),
    updater: operator.address,
    expiry: 4_000_000_000n,
  });
  await submit(
    "refuse stale depth revision",
    [await wrapped(staleDepth)],
    [operator],
    6014,
  );
  await own("publish canonical inventory-reducing terms", managed);
  assert.equal(
    c.getMakerLaneDecoder().decode(await bytes(lane)).consumedAsk,
    1n,
  );
  const band = [{ end: 20, offset: 0, slope: 0 }];
  const firmTerms = {
    updater: operator.address,
    anchor: 98n,
    expirySlot: BigInt(await rpc.call("getSlot")) + 1500n,
    expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 600n,
    terms: {
      family: 1,
      ttlSlots: 800,
      longCap: 20n,
      shortCap: 20n,
      bids: band,
      asks: band,
    },
  };
  await own(
    "enroll independent binding publication",
    c.getEnrollBindingInstruction({ ...common, publication, terms: firmTerms }),
    [governance],
  );
  const rotate = async (from: Keypair, to: Keypair) => {
    const loader = address("BPFLoaderUpgradeab1e11111111111111111111111");
    const old = await bytes(programData);
    assert.equal(
      getAddressDecoder().decode(old.subarray(13, 45)),
      from.address,
    );
    await submit(
      "rotate private fixture producer authority",
      [
        ix(
          loader,
          [
            [programData, 1],
            [from.address, 2],
            [to.address, 0],
          ],
          Buffer.from(u32(4)),
        ),
      ],
      from.address === payer.address ? [] : [from],
    );
    const fresh = await bytes(programData);
    assert.equal(hash(old.subarray(45)), hash(fresh.subarray(45)));
    assert.equal(
      getAddressDecoder().decode(fresh.subarray(13, 45)),
      to.address,
    );
  };
  const rotateCase = process.env.PL_ROTATION === "1",
    replacement = await fixtureKey("pl-test-loader-successor");
  const recovery = process.env.PL_UNWIND === "1";
  async function unwind(
    actor: typeof owner,
    buy = true,
    quantity = 1n,
    allIn = 120n,
    counter = market.nominees[1],
  ) {
    const ex = c.getExecutionRecordDecoder().decode(await bytes(record));
    const root = c.getMarginDecoder().decode(await bytes(margin));
    const laneState = c.getMakerLaneDecoder().decode(await bytes(counter.lane));
    const b = m.getBookDecoder().decode(await bytes(counter.book));
    const intent = {
      schema: 7,
      signatureVersion: 7,
      genesis: protocolBinding.genesis,
      market: market.id,
      buy,
      quantity,
      allIn,
      maxFee: 1n,
      expectedMarginSequence: root.sequence,
      expectedSequence: ex.sequence,
      expectedGeneration: (await state()).core.generation,
      nonce: ex.orderNonce,
      expirySlot: BigInt(await rpc.call("getSlot")) + 500n,
      expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 100n,
      candidates: [
        {
          id: counter.id,
          authorityEpoch: 1n,
          shapeEpoch: b.structuralEpoch,
          controlEpoch: b.structuralEpoch,
          depthEpoch: laneState.depthEpoch,
          exactLots: quantity,
        },
      ],
    };
    const base = await sdk.buildUnifiedMarketOrder(
      { kind: "explicit" },
      { ...common, signer: actor, signing: venue.signing, intent },
      { traderPosition: position, nominees: [counter], pages },
    );
    const data = Buffer.from(base.data!);
    createHash("sha256")
      .update("global:unwind_maker")
      .digest()
      .copy(data, 0, 0, 8);
    return {
      ...base,
      data,
      accounts: [
        ...base.accounts!,
        { address: registration, role: 0 as const },
        { address: lane, role: 0 as const },
      ],
    };
  }
  if (rotateCase) {
    await rotate(payer, replacement);
    try {
      for (const policy of ["explicit", "best", "bestOfMenu"] as const)
        await submit(
          "owner recovery during producer rotation " + policy,
          [await trade(false, policy)],
          [trader],
          6015,
        );
      await submit(
        "open lane cannot retire during producer outage",
        [await wrapped(c.getRetireMakerLaneInstruction(common))],
        [operator],
        6012,
      );
      assert.deepEqual(
        [(await state()).core.q, (await state()).cash],
        [-1n, 1000n],
      );
      if (recovery) {
        const other = market.nominees[1];
        await submit(
          "claim delegation confers no unwind right",
          [await unwind(operator)],
          [operator],
          6025,
        );
        await own(
          "owner grants explicit recovery-only delegation",
          c.getSetDelegateInstruction({
            ...common,
            key: operator.address,
            expiry: 4_000_000_000n,
            flags: 8,
          }),
        );
        await submit(
          "foreign signer cannot unwind",
          [await unwind(outsider)],
          [outsider],
          6025,
        );
        await submit(
          "reject risk-increasing unwind",
          [await unwind(operator, false, 1n, 1n)],
          [operator],
          6020,
        );
        await submit(
          "reject reversal on unwind",
          [await unwind(operator, true, 2n, 250n)],
          [operator],
          6020,
        );
        await submit(
          "refuse close outside signed cost cap",
          [await unwind(operator, true, 1n, 2n)],
          [operator],
          6026,
        );
        const instruction = await unwind(operator);
        for (const a of [
          producer,
          programData,
          book,
          price,
          publication,
          config.address,
          wallet,
        ])
          assert(!instruction.accounts.some((k) => k.address === a), a);
        const tracked = [
          registration,
          lane,
          position,
          margin,
          record,
          other.position,
          other.lane,
          other.record,
          instruction.accounts[8].address,
        ];
        const prior = await Promise.all(tracked.map(bytes));
        await submit(
          "rollback unwind followed by invalid replay",
          [instruction, instruction],
          [operator],
          6020,
        );
        assert.deepEqual(await Promise.all(tracked.map(bytes)), prior);
        const opponentBefore = c
          .getIsolatedDecoder()
          .decode(await bytes(other.position));
        const fill = await submit(
          "independent reduce-only unwind with source producer offline",
          [instruction],
          [operator],
        );
        assert(!fill.keys.includes(producer));
        assert.equal((await state()).core.q, 0n);
        assert.equal((await state()).cash, 999n);
        const loss = (await state()).core.trading;
        const units = sdk.v03QuoteUnits(7).perAtom;
        assert.equal(loss, -units);
        assert.equal(
          c.getIsolatedDecoder().decode(await bytes(other.position)).core.q,
          opponentBefore.core.q - 1n,
        );
        assert.deepEqual(await bytes(lane), prior[1]);
        assert.equal(
          c.getIsolatedDecoder().decode(await bytes(t.position)).core.q,
          1n,
        );
        await submit(
          "refuse retirement with realized unwind debt",
          [await wrapped(c.getRetireMakerLaneInstruction(common))],
          [operator],
          6012,
        );
        await submit("collect the initiator's realized unwind loss", [
          additional(
            c.getCollectLossInstruction({ ...common, signer: payer }),
            [position, market.settlement],
          ),
        ]);
        assert.deepEqual(
          [(await state()).core.trading, (await state()).cash],
          [0n, 998n],
        );
        await own(
          "retire recovered lane before producer restoration",
          c.getRetireMakerLaneInstruction(common),
        );
        await own(
          "withdraw recovered maker collateral",
          withdraw(wallet, 998n),
        );
        await own(
          "retire recovered registration",
          c.getRetireMakerInstruction(common),
        );
        assert.equal(await amount(wallet), 1098n);
        Object.assign(result, {
          sourceQuantityBefore: "-1",
          sourceQuantityAfter: "0",
          counterpartyDelta: "-1",
          independentTraderQuantity: "1",
          principal: "1100",
          openingPrice: "100",
          recoveryPrice: "101",
          unwindFee: "1",
          finalWallet: "1098",
          recoverySignature: fill.sig,
          originalProducerInRecovery: false,
          sourceDepthUnchanged: true,
        });
      }
    } finally {
      await rotate(replacement, payer);
    }
    assert.deepEqual(
      await bytes(programData).then((b) => Buffer.from(hash(b), "hex")),
      approvedHash,
    );
  }
  if (!recovery) {
    await submit(
      "keeper reprice for willing offsetting flow",
      [publish(operator, 1n, 98n, 2n)],
      [operator],
    );
    const fundingCase = process.env.PL_FUNDING === "1";
    const entry = (await state()).core;
    assert.equal(entry.q, -1n);
    const atOpen = entry.checkpoint / entry.q;
    if (fundingCase) {
      const deadline = Date.now() + 190_000;
      while (
        c.getMarketRiskEntryDecoder().decode(await bytes(market.risk))
          .fundingIndex === atOpen
      ) {
        assert(
          Date.now() < deadline,
          "compressed epoch produced no changed funding index",
        );
        await new Promise((resolve) => setTimeout(resolve, 800));
      }
    }
    const closeIndex = c
      .getMarketRiskEntryDecoder()
      .decode(await bytes(market.risk)).fundingIndex;
    await submit(
      "unrelated trader closes against same lane",
      [await trade(false, "bestOfMenu")],
      [trader],
    );
    const flat = await state(),
      units = sdk.v03QuoteUnits(7).perAtom;
    assert.deepEqual(
      [flat.core.q, flat.core.trading, flat.cash],
      [0n, 2n * units, 1000n],
    );
    const collect = additional(
      c.getCollectLossInstruction({ ...tm, signer: payer }),
      [t.position, market.settlement],
    );
    await submit("collect counterparty realized debt", [collect]);
    const pay = additional(
      c.getSettleProfitInstruction({
        ...common,
        signer: operator,
        requested: 2n,
        minimum: 2n,
      }),
      [position, market.settlement],
    );
    await submit("delegated top-level claim settlement", [pay], [operator]);
    assert.deepEqual(
      [(await state()).cash, (await state()).core.trading],
      [1002n, 0n],
    );
    if (fundingCase) {
      assert.equal(flat.core.funding, closeIndex - atOpen);
      assert(flat.core.funding > 0n && flat.core.funding < units);
      assert.equal((await state()).core.funding, flat.core.funding);
      await submit(
        "flat fractional funding claim cannot retire",
        [await wrapped(c.getRetireMakerLaneInstruction(common))],
        [operator],
        6012,
      );
      if (process.env.PL_CLAIM_EXIT === "1") {
        const before = await state(),
          budgetBefore = c
            .getExposureBudgetDecoder()
            .decode(await bytes(market.budget));
        const nonce = (await bytes(config.address)).readBigUInt64LE(1);
        await submit(
          "rollback principal release on second invalid instruction",
          [
            await wrapped(release),
            await wrapped(release, operator, authority, nonce + 1n),
          ],
          [operator],
          6012,
        );
        assert.deepEqual(await state(), before);
        await own(
          "release only funded cash from flat claim-bearing lane",
          release,
        );
        const parked = await state(),
          cap = c.getMakerLaneDecoder().decode(await bytes(lane));
        assert.deepEqual(
          [parked.closed, parked.cash, parked.core, cap.active, cap.baseLimit],
          [0, 0n, before.core, 2, 0n],
        );
        assert.equal(
          c.getExposureBudgetDecoder().decode(await bytes(market.budget))
            .assigned,
          budgetBefore.assigned - 20n,
        );
        await submit(
          "refuse repeat release with zero funded capital",
          [await wrapped(release)],
          [operator],
          6012,
        );
        await own(
          "withdraw principal leaving funding claim in place",
          withdraw(wallet, 1002n),
        );
        assert.equal(await amount(wallet), 1102n);
        await submit(
          "claim-only child prevents registration closure",
          [await wrapped(c.getRetireMakerInstruction(common))],
          [operator],
          6012,
        );
        await submit(
          "claim-only lane cannot make new fills",
          [await trade(true)],
          [trader],
          6026,
        );
        assert.deepEqual((await state()).core, before.core);
        Object.assign(result, {
          claimOnly: true,
          finalWallet: "1102",
          fundedLaneCash: "0",
          remainingClaim: String(before.core.funding),
        });
      }
      Object.assign(result, {
        atOpen: String(atOpen),
        fundingAtClose: String(flat.core.funding),
        unitsPerAtom: String(units),
        fundedCashAfterPayout: "1002",
        flatRetirement: "Obligation",
      });
    } else {
      const retirement = c.getRetireMakerLaneInstruction(common);
      const originalState = await Promise.all(
        [config.address, position, margin, lane, market.budget].map(bytes),
      );
      await submit(
        "failed bundle reverts full retirement",
        [await wrapped(retirement), await wrapped(withdraw(wallet, 1n))],
        [operator],
        "InvalidAccountData",
      );
      assert.deepEqual(
        await Promise.all(
          [config.address, position, margin, lane, market.budget].map(bytes),
        ),
        originalState,
      );
      if (rotateCase) await rotate(payer, replacement);
      try {
        await own("PDA retire settled lane", retirement);
        assert.equal(await rootCash(), 1002n);
        await own("PDA withdraw released lane cash", withdraw(wallet, 1002n));
        await own(
          "PDA retire empty registration",
          c.getRetireMakerInstruction(common),
        );
        assert.equal(
          c.getMakerRegistrationDecoder().decode(await bytes(registration))
            .active,
          0,
        );
        assert.equal(await amount(wallet), 1102n);
      } finally {
        if (rotateCase) await rotate(replacement, payer);
      }
      Object.assign(result, {
        finalWallet: "1102",
        sponsorPrincipal: "1100",
        makerTradingGain: "2",
        traderFinalCash: String(
          c.getIsolatedDecoder().decode(await bytes(t.position)).cash,
        ),
        ordinaryFillIncludesController: false,
      });
    }
  }
}
writeFileSync(
  directory + "/lifecycle-" + tag + ".json",
  JSON.stringify(result, null, 2),
);
