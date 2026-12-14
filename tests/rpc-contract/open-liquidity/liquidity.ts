// Private native Agave. Every LP transfer, reservation and maker fill is signed on chain.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import {
  address,
  createNoopSigner,
  getAddressDecoder,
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
  TOKEN_PROGRAM_ADDRESS as token,
} from "@solana-program/token";
import * as sdk from "@rivalt/sdk";
import * as c from "@rivalt/sdk/unified";
import * as m from "@rivalt/sdk/v03-maker";
import {
  account as derive,
  pda,
  key,
  shard,
  walletAccount,
  traderAccounts,
  type Venue,
} from "../../../packages/local-demo/src/chain.js";
import { distressPrice } from "./takeover.js";
import { fixtureKey } from "../harness.js";
import {
  account,
  bytes,
  directory,
  hash,
  ix,
  payer,
  pub,
  rent,
  rpc,
  submit,
  u32,
  u64,
} from "./bank.js";
import { passiveLiquidityShape as shape } from "../../../packages/maker-kit/src/index.js";

const v: Venue = await (await fetch("http://127.0.0.1:18124/config")).json();
assert.equal(v.schema, 7);
assert.equal(v.genesis, await rpc.call("getGenesisHash"));
const market =
    v.markets[
      Number(
        process.env.OL_MARKET_ID ?? (process.env.PL_IDLE_ONLY === "1" ? 1 : 0),
      )
    ],
  id = Number(process.env.PL_REGISTRY_ID ?? 520);
const poolId = (
  await fixtureKey(
    "open-liquidity-" + (process.env.PL_LP_PROGRAM ?? "liquidity-vault"),
  )
).address;
const named = (name: string) => fixtureKey("pl-lp-" + id + "-" + name);
const cfg = await named("configuration"),
  op = await named("operator"),
  a = await named("alice"),
  b = await named("bob"),
  k = await named("public-keeper"),
  t = await named("trader");
const owner = await pda(poolId, "pl-owner", key(cfg.address)),
  wallet = await walletAccount(owner, v.mint);
const no = createNoopSigner(owner),
  root = await derive("margin", key(owner), u32(id)),
  registration = await derive("maker", u32(id));
const pos = await derive("iso", key(root), u32(market.id), shard),
  lane = await derive("maker_cap", u32(id), u32(market.id), shard);
const record = await derive("exec", key(pos)),
  tail = await derive("trader_residual", key(v.domain), key(owner), shard);
const producer = m.RIVALT_V03_MAKER_PROGRAM_ADDRESS,
  pd = getAddressDecoder().decode((await bytes(producer)).subarray(4, 36));
const quote = await pda(producer, "book", key(owner), key(pos)),
  price = await pda(producer, "price", key(quote));
const updater = await pda(poolId, "pl-price", key(quote));
const governance = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
);
const protocol = await derive("cfg");
const common = {
  ...v,
  ...market,
  owner: no,
  governance,
  protocol,
  margin: root,
  registration,
  lane,
  position: pos,
  record,
  book: quote,
  price,
  producer,
  programData: pd,
  wallet,
};
const tacc = await traderAccounts(t.address, market.id),
  tw = await walletAccount(t.address, v.mint);
const trader = { ...v, ...market, ...tacc, owner: t, wallet: tw };
const [aw, bw] = await Promise.all(
  [a, b].map((x) => walletAccount(x.address, v.mint)),
);
const sheet = [root, pos, lane, tail, market.risk, market.marketState];
type Meta = [Address, number];
const ro = (keys: Address[]): Meta[] => keys.map((x) => [x, 0]);
const u16 = (n: number) => {
  const d = Buffer.alloc(2);
  d.writeUInt16LE(n);
  return d;
};
const u128 = (n: bigint) =>
  Buffer.concat([u64(n & ((1n << 64n) - 1n)), u64(n >> 64n)]);
const read128 = (d: Buffer, i: number) =>
  d.readBigUInt64LE(i) + (d.readBigUInt64LE(i + 8) << 64n);
const amt = async (address: Address) =>
  getTokenDecoder().decode(await bytes(address)).amount;
const create = async (kp: Keypair, size: number) =>
  getCreateAccountInstruction({
    payer,
    newAccount: kp,
    lamports: await rent(size),
    space: BigInt(size),
    programAddress: poolId,
  });
const ata = (who: Address, where: Address) =>
  getCreateAssociatedTokenIdempotentInstruction({
    payer,
    owner: who,
    mint: v.mint,
    ata: where,
  });
async function fresh() {
  const deadline = Date.now() + 60000;
  while (Date.now() < deadline) {
    const r = c.getMarketRiskEntryDecoder().decode(await bytes(market.risk));
    const slot = BigInt(
      await rpc.call("getSlot", [{ commitment: "confirmed" }]),
    );
    const blockTime = await rpc.call("getBlockTime", [Number(slot)]);
    if (
      blockTime !== null &&
      slot >= r.publishSlot &&
      slot - r.publishSlot < 22n &&
      BigInt(blockTime) >= r.publishTime &&
      BigInt(blockTime) - r.publishTime < 12n &&
      BigInt(blockTime) + 3n < r.nextFundingTime
    )
      return;
    await new Promise((r) => setTimeout(r, 250));
  }
  throw Error("No fresh authenticated clearing mark");
}
const seq = async () => (await bytes(cfg.address)).readBigUInt64LE(4);
const raw = (
  actor: Keypair,
  cfgAddress: Address,
  authority: Address,
  n: bigint,
  tag: number,
  payload: Buffer,
  rest: Meta[],
  signCfg = false,
) =>
  ix(
    poolId,
    [
      [actor.address, 2],
      [cfgAddress, signCfg ? 3 : tag === 16 ? 0 : 1],
      [authority, 0],
      ...rest,
    ],
    Buffer.concat([u64(n), Buffer.of(tag), payload]),
  );
const build = async (
  actor: Keypair,
  tag: number,
  payload: Buffer,
  rest: Meta[] = [],
  n?: bigint,
) => {
  if ([5, 6, 7, 12, 14, 15, 17].includes(tag)) await fresh();
  return raw(actor, cfg.address, owner, n ?? (await seq()), tag, payload, rest);
};
const action = async (
  label: string,
  actor: Keypair,
  tag: number,
  payload: Buffer,
  rest: Meta[] = [],
  err?: string | number,
) => submit(label, [await build(actor, tag, payload, rest)], [actor], err);
const empty = Buffer.alloc(0);
const capLots = process.env.PL_WIDE === "1" ? 12n : 20n;
const rolling = process.env.PL_ROTATE_LANE === "1";
const parked = process.env.PL_PARKED === "1" || rolling;
const markedExit = process.env.OL_MARKED_EXIT;
assert(
  markedExit === undefined ||
    markedExit === "fractional" ||
    markedExit === "whole",
);
const buffer = markedExit ? 60n : rolling ? 5n : 0n;
const ttl = 20;
const liveExit = process.env.OL_LIVE_REDEEM === "1";
const bookShape = shape(capLots);
if (liveExit || markedExit)
  bookShape.asks[0] = { ...bookShape.asks[0], offset: 0n };
bookShape.ttlSlots = ttl;
if (parked) bookShape.asks[0] = { ...bookShape.asks[0], offset: 3n };
if (process.env.PL_WIDE === "1") {
  bookShape.asks[0] = { ...bookShape.asks[0], offset: 2n };
  bookShape.bids[0] = { ...bookShape.bids[0], offset: 2n };
}
const createBook = m.getCreateBookInstruction({
  ...common,
  capital: pos,
  id,
  shape: bookShape,
  updater,
  expiry: 4_000_000_000n,
});
const whole = [a, b].map((x) => x.address);
const publication = await sdk.firmPublicationAddress(lane);
const myMaker = {
  id,
  producer,
  programData: pd,
  registration,
  lane,
  position: pos,
  record,
  book: quote,
  price,
};
const pages = ["long", "short"].flatMap((side) =>
  [-1n, 0n].map((index) => ({
    market: market.id,
    side: side as "long" | "short",
    index,
    shard: 0,
  })),
);
const genesis = c
  .getOrderSigningDomainDecoder()
  .decode(await bytes(v.signing)).genesis;
const er = async (p: Address) => c.getIsolatedDecoder().decode(await bytes(p));
async function order(
  source: typeof t,
  margin: Address,
  position: Address,
  recordKey: Address,
  nom: sdk.V03NomineeAccounts,
  buy: boolean,
  allIn: bigint,
  unwind = false,
) {
  const [row, r, ip, book, cap] = await Promise.all([
    bytes(margin),
    bytes(recordKey),
    er(position),
    bytes(nom.book),
    bytes(nom.lane),
  ]);
  const ex = c.getExecutionRecordDecoder().decode(r),
    epoch = m.getBookDecoder().decode(book).structuralEpoch;
  const intent = {
    schema: 7,
    signatureVersion: 7,
    genesis,
    market: market.id,
    buy,
    quantity: 1n,
    allIn,
    maxFee: 1n,
    expectedMarginSequence:
      c.getMarginDecoder().decode(row).sequence + (unwind ? 1n : 0n),
    expectedSequence: ex.sequence,
    expectedGeneration: ip.core.generation,
    nonce: ex.orderNonce,
    expirySlot: BigInt(await rpc.call("getSlot")) + 400n,
    expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 100n,
    candidates: [
      {
        id: nom.id,
        authorityEpoch: 1n,
        shapeEpoch: epoch,
        controlEpoch: epoch,
        depthEpoch: c.getMakerLaneDecoder().decode(cap).depthEpoch,
        exactLots: 1n,
      },
    ],
  };
  return sdk.buildUnifiedMarketOrder(
    unwind ? { kind: "makerUnwind", registration, lane } : { kind: "explicit" },
    { ...v, ...market, margin, record: recordKey, signer: source, intent },
    { traderPosition: position, nominees: [nom], pages },
  );
}
const ownerIx = async (actor: Keypair, inner: Instruction) =>
  build(
    actor,
    6,
    Buffer.concat([u32(inner.data!.length), Buffer.from(inner.data!)]),
    [
      ...ro(sheet),
      [inner.programAddress, 0],
      ...inner.accounts!.map(
        (x) => [x.address, x.address === owner ? x.role & 1 : x.role] as Meta,
      ),
    ],
  );
const own = async (
  label: string,
  inner: Instruction,
  actor = op,
  extra: Keypair[] = [],
) => submit(label, [await ownerIx(actor, inner)], [actor, ...extra]);
const state = () => bytes(cfg.address);
const subscribe = (lp: Keypair, w: Address, n: bigint) =>
  action(
    "deposit from " + (lp === a ? "Alice" : "Bob"),
    lp,
    1,
    Buffer.concat([u64(n), u64(1n)]),
    [
      [wallet, 1],
      [w, 1],
      [token, 0],
    ],
  );
const scope = {
  id,
  config: cfg.address,
  owner,
  wallet,
  registration,
  lane,
  position: pos,
  margin: root,
  shareholders: whole,
  genesis: v.genesis,
  program: poolId,
};
await submit("fund pool parties and collateral token accounts", [
  ...[owner, op.address, a.address, b.address, t.address, k.address].map(
    (destination) =>
      getTransferSolInstruction({
        source: payer,
        destination,
        amount: 100_000_000n,
      }),
  ),
  ...[
    [owner, wallet],
    [a.address, aw],
    [b.address, bw],
    [t.address, tw],
  ].map(([o, w]) => ata(o, w)),
  ...[
    [aw, 50n],
    [bw, 50n],
    [tw, 1000n],
  ].map(([w, n]) =>
    getMintToInstruction({
      mint: v.mint,
      token: w as Address,
      mintAuthority: payer,
      amount: n as bigint,
    }),
  ),
]);
const initial = Buffer.concat([
  u32(market.id),
  u32(id),
  u16(8000),
  u64(parked || liveExit || markedExit ? 28n : 200n),
  u16(300),
  u64(1n),
  u64(capLots),
  Buffer.from(
    hash(
      Buffer.concat([
        Buffer.from(createBook.data!).subarray(108, -40),
        Buffer.from(createBook.data!).subarray(-8),
      ]),
    ),
    "hex",
  ),
  pub(producer),
  u64(buffer),
  u16(ttl),
]);
await submit(
  "create immutable LP terms and canonical financial scope",
  [
    await create(cfg, 1280),
    raw(
      op,
      cfg.address,
      owner,
      0n,
      0,
      initial,
      [
        [v.domain, 0],
        [wallet, 0],
      ],
      true,
    ),
  ],
  [op, cfg],
);
if (process.env.PL_IDLE_ONLY === "1") {
  await submit(
    "direct transfer into pool custody is outside recorded LP deposits",
    [
      getMintToInstruction({
        mint: v.mint,
        token: wallet,
        mintAuthority: payer,
        amount: 11n,
      }),
    ],
  );
  const snapshot = await state();
  await action(
    "insufficient SPL funds roll back the proposed subscription",
    b,
    1,
    Buffer.concat([u64(51n), u64(1n)]),
    [
      [wallet, 1],
      [bw, 1],
      [token, 0],
    ],
    1,
  );
  assert.deepEqual(await state(), snapshot);
  assert.equal(await amt(wallet), 11n);
  await subscribe(a, aw, 1n);
  await subscribe(b, bw, 3n);
  await action("cancel a pending deposit back to its owner", b, 2, empty, [
    [wallet, 1],
    [bw, 1],
    [token, 0],
  ]);
  assert.equal(await amt(bw), 50n);
  await action(
    "mint one active share after the unrelated unsolicited transfer",
    k,
    5,
    Buffer.of(0),
    [...ro(sheet), [wallet, 0]],
  );
  await action(
    "first depositor cannot claim the directly transferred units",
    a,
    3,
    u64(2n),
    [],
    "InvalidArgument",
  );
  await action("queue first single-share redemption", a, 3, u64(1n));
  await action("cancel share redemption before the checkpoint", a, 4, empty);
  await action("requeue single-share redemption", a, 3, u64(1n));
  const tail = await named("idle-escrow"),
    authority = await pda(poolId, "pl-tail", key(tail.address)),
    custody = await walletAccount(authority, v.mint);
  await submit(
    "redeem at settled idle NAV and close active pool",
    [
      await create(tail, 512),
      ata(authority, custody),
      await build(k, 5, Buffer.of(1), [
        ...ro(sheet),
        [wallet, 1],
        [tail.address, 3],
        [authority, 0],
        [custody, 1],
        [token, 0],
      ]),
    ],
    [tail, k],
  );
  assert.equal(await amt(custody), 1n);
  assert.equal(await amt(wallet), 11n);
  await submit("deposit an unallocated surplus into the funded escrow", [
    getMintToInstruction({
      mint: v.mint,
      token: custody,
      mintAuthority: payer,
      amount: 1n,
    }),
  ]);
  const draw = (n: bigint) =>
    raw(a, tail.address, authority, n, 9, u64(1n), [
      [custody, 1],
      [aw, 1],
      [token, 0],
    ]);
  await submit("withdraw the original paid-in atom", [draw(0n)], [a]);
  assert.equal(await amt(aw), 50n);
  const discharged = await bytes(tail.address);
  assert.equal(read128(discharged, 284), 0n);
  const n = discharged.readBigUInt64LE(4);
  assert.equal(n, 1n);
  assert.equal(await amt(custody), 1n);
  await submit(
    "exhausted rights cannot draw the surplus at the current sequence",
    [draw(n)],
    [a],
    "InvalidArgument",
  );
  assert.deepEqual(await bytes(tail.address), discharged);
  const close = (destination: Address) =>
    raw(k, tail.address, authority, n, 11, empty, [
      [k.address, 1],
      [custody, 1],
      [token, 0],
      [cfg.address, 0],
      [destination, 1],
    ]);
  await submit(
    "reject non-treasury surplus destination",
    [close(aw)],
    [k],
    "InvalidArgument",
  );
  await submit(
    "close isolated fully discharged residual escrow",
    [close(wallet)],
    [k],
  );
  assert.equal(await amt(wallet), 12n);
  assert.equal(await account(custody), null);
  assert.equal(await account(tail.address), null);
  writeFileSync(
    directory + "/idle-" + id + ".json",
    JSON.stringify({
      ...scope,
      shareSupplyAtIssue: 1,
      withdrawn: 1,
      quarantined: 12,
      Alice: 50,
      Bob: 50,
      otherMarketStatus: c
        .getMarketRiskEntryDecoder()
        .decode(await bytes(v.markets[0].risk)).settlementStatus,
    }),
  );
  process.exit(0);
}
await subscribe(a, aw, 50n);
await subscribe(b, bw, 50n);
const badSnapshot = [...sheet];
badSnapshot[1] = tacc.position;
await action(
  "reject omitted maker replaced with trader financial account",
  k,
  5,
  Buffer.of(0),
  [...ro(badSnapshot), [wallet, 0]],
  "InvalidArgument",
);
const old = await state();
await submit(
  "rollback share checkpoint when its second invocation replays",
  [
    await build(k, 5, Buffer.of(0), [...ro(sheet), [wallet, 0]]),
    await build(k, 5, Buffer.of(0), [...ro(sheet), [wallet, 0]]),
  ],
  [k],
  "InvalidArgument",
);
assert.deepEqual(await state(), old);
await action(
  "initial shares from two settled SPL deposits",
  k,
  5,
  Buffer.of(0),
  [...ro(sheet), [wallet, 0]],
);
assert.equal(await amt(wallet), 100n);
await own(
  "register pool PDA with ordinary venue approval",
  c.getRegisterMakerInstruction({
    ...common,
    id,
    approvedHash: Buffer.from(hash(await bytes(pd)), "hex"),
  }),
  op,
  [governance],
);
await own(
  "deposit admitted LP principal into clearing",
  c.getDepositInstruction({ ...common, amount: 100n - buffer }),
);
await own("create immutable price strategy", createBook);
const publish = (who = payer) =>
  raw(who, cfg.address, owner, 0n, 16, empty, [
    [market.risk, 0],
    [market.marketState, 0],
    [quote, 0],
    [price, 1],
    [updater, 0],
    [producer, 0],
  ]);
await submit("bootstrap oracle price before lane approval", [publish()]);
const cap = c.getExposureBudgetDecoder().decode(await bytes(market.budget));
await submit(
  "assign market capacity for LP lane",
  [
    c.getConfigureExposureBudgetInstruction({
      ...common,
      maximum: cap.maximum + 20n,
      expectedRevision: cap.riskRevision,
      makerStressBps: cap.makerStressBps,
    }),
  ],
  [governance],
);
await own(
  "fund LP lane",
  c.getOpenMakerLaneInstruction({
    ...common,
    baseLimit: capLots,
    amount: 100n - buffer,
  }),
  op,
  [governance],
);
await submit("prepare pool risk and publish authenticated anchor", [
  c.getPreparePositionRecordInstruction({ ...common, payer }),
  publish(),
]);
await submit(
  "fund unrelated trader portfolio",
  [
    c.getCreateMarginInstruction({ ...trader, id: market.id, mode: 0 }),
    c.getCreateIsolatedPositionInstruction({ ...trader, subId: 0 }),
    c.getPreparePositionRecordInstruction({ ...trader, payer: t }),
    c.getDepositInstruction({ ...trader, amount: 1000n }),
    c.getMoveIsolatedCashInstruction({
      ...trader,
      amount: 1000n,
      toPosition: true,
    }),
  ],
  [t],
);
if (process.env.PL_KEEP_ACTIVE === "1") {
  writeFileSync(
    directory + "/ready-" + id + ".json",
    JSON.stringify(
      {
        ...scope,
        maker: myMaker,
        trader: t.address,
        traderPosition: tacc.position,
        updater,
        capLots: String(capLots),
      },
      null,
      2,
    ),
  );
  process.exit(0);
}
const opened = await submit(
  "unrelated trader buys from collectively funded pool",
  [
    await order(
      t,
      tacc.margin,
      tacc.position,
      tacc.record,
      myMaker,
      true,
      110n,
    ),
  ],
  [t],
);
for (const x of [owner, wallet, cfg.address, aw, bw])
  assert(!opened.keys.includes(x));
const initialPosition = await er(pos);
assert.equal(initialPosition.core.q, -1n);
// Move whole funded collateral out of and back into this live lane without changing inventory.
const erBefore = c.getExecutionRecordDecoder().decode(await bytes(record));
const oldPage = await sdk.riskPageAddress({
  market: market.id,
  shard: erBefore.shard,
  side: erBefore.side === 0 ? "long" : "short",
  index: erBefore.pageId,
});
const adjust = async (toLane: boolean, amount: bigint) =>
  c.getAdjustMakerCapitalInstructionAsync({
    ...common,
    amount,
    toLane,
    expectedMarginSequence: c.getMarginDecoder().decode(await bytes(root))
      .sequence,
    expectedRecordSequence: c
      .getExecutionRecordDecoder()
      .decode(await bytes(record)).sequence,
    readonlyWitnesses: toLane ? [] : [market.marketState, market.risk],
    writableWitnesses: [oldPage],
  });
const live = await adjust(false, 7n);
await own("vault releases seven funded atoms with inventory open", live);
assert.equal((await er(pos)).cash, initialPosition.cash - 7n);
assert.equal((await er(pos)).core.q, -1n);
const changed = await Promise.all(
  [root, pos, record, lane, oldPage].map(bytes),
);
await submit(
  "stale live release rolls back vault CPI",
  [await ownerIx(op, live)],
  [op],
  6023,
);
assert.deepEqual(
  await Promise.all([root, pos, record, lane, oldPage].map(bytes)),
  changed,
);
await own(
  "vault restores seven funded atoms to live inventory",
  await adjust(true, 7n),
);
assert.equal((await er(pos)).cash, initialPosition.cash);
const queuedAt = await action(
  "queue Alice shares below early threshold",
  a,
  3,
  u64(50n),
);
// Every checkpoint below supplies all escrow accounts and 60 idle atoms against a 50-share exit.
async function markedCheckpoint(label: string, error?: string) {
  const escrow = await named("marked-exit"),
    authority = await pda(poolId, "pl-tail", key(escrow.address));
  const dest = await walletAccount(authority, v.mint);
  await submit(
    label,
    [
      await create(escrow, 512),
      ata(authority, dest),
      await build(k, 5, Buffer.of(0), [
        ...ro(sheet),
        [wallet, 1],
        [escrow.address, 3],
        [authority, 0],
        [dest, 1],
        [token, 0],
      ]),
    ],
    [k, escrow],
    error,
  );
  return dest;
}
if (markedExit) {
  assert.equal(initialPosition.core.basis, -100n * 10n ** 12n);
  assert.equal(await amt(wallet), 60n);
  if (markedExit === "whole") {
    await distressPrice(99);
    const prior = await state();
    await markedCheckpoint(
      "open gain refuses otherwise funded checkpoint",
      "InvalidArgument",
    );
    assert.deepEqual(await state(), prior);
    await distressPrice(100);
    const escrow = await markedCheckpoint(
      "same funded checkpoint pays at zero open profit",
    );
    assert.equal(await amt(escrow), 50n);
    assert.equal((await er(pos)).core.q, -1n);
    process.exit(0);
  }
  await distressPrice(100.5);
  await markedCheckpoint(
    "fractional open loss defers whole-atom checkpoint",
    "InvalidArgument",
  );
}
const begin = (n: bigint) =>
  build(
    k,
    7,
    empty,
    [
      ...sheet.map((x, i) => [x, i === 0 ? 1 : 0] as Meta),
      [market.budget, 0],
      [address("Sysvar1nstructions1111111111111111111111111"), 0],
      [v.program, 0],
    ],
    n,
  );
const end = (n: bigint) =>
  build(
    k,
    8,
    empty,
    [
      [root, 1],
      [v.program, 0],
    ],
    n,
  );
async function bundle(limit: bigint) {
  const n = await seq();
  return [
    await begin(n),
    await order(k, root, pos, record, market.nominees[1], true, limit, true),
    await end(n + 1n),
  ];
}
await submit(
  "early permissionless unwind below threshold refuses",
  [...(await bundle(103n))],
  [k],
  "InvalidArgument",
);
if (liveExit) {
  while (
    Number(await rpc.call("getSlot", [{ commitment: "confirmed" }])) <=
    queuedAt.slot + 28
  )
    await new Promise((r) => setTimeout(r, 250));
  const pause = await action(
    "pause before choosing investor exit path",
    k,
    17,
    Buffer.of(1),
    ro(sheet),
  );
  while (
    Number(await rpc.call("getSlot", [{ commitment: "confirmed" }])) <=
    pause.slot + ttl
  )
    await new Promise((r) => setTimeout(r, 250));
  await submit(
    "healthy inventory stays open when the full queue can be funded",
    await bundle(103n),
    [k],
    "InvalidArgument",
  );
  await own(
    "permissionless live release funds entire queue",
    await adjust(false, 50n),
    k,
  );
  await own(
    "return just released cash to LP treasury",
    c.getWithdrawInstruction({ ...common, amount: 50n }),
    k,
  );
  const tail = await named("live-exit-escrow"),
    authority = await pda(poolId, "pl-tail", key(tail.address)),
    escrow = await walletAccount(authority, v.mint);
  await submit(
    "settle fifty shares with inventory still open",
    [
      await create(tail, 512),
      ata(authority, escrow),
      await build(k, 5, Buffer.of(0), [
        ...ro(sheet),
        [wallet, 1],
        [tail.address, 3],
        [authority, 0],
        [escrow, 1],
        [token, 0],
      ]),
    ],
    [k, tail],
  );
  await submit(
    "investor receives fifty funded atoms",
    [
      raw(a, tail.address, authority, 0n, 9, u64(50n), [
        [escrow, 1],
        [aw, 1],
        [token, 0],
      ]),
    ],
    [a],
  );
  assert.equal(await amt(aw), 50n);
  assert.equal((await er(pos)).cash, 50n);
  assert.equal((await er(pos)).core.q, -1n);
  process.exit(0);
}
if (parked || markedExit === "fractional") {
  while (
    Number(await rpc.call("getSlot", [{ commitment: "confirmed" }])) <
    queuedAt.slot + 28
  )
    await new Promise((r) => setTimeout(r, 400));
} else
  await action("queue Bob shares and cross early threshold", b, 3, u64(50n));
const paused = await action(
  "permissionless pause on eligible request",
  k,
  17,
  Buffer.of(1),
  ro(sheet),
);
await submit(
  "paused pool cannot refresh expiring liquidity",
  [publish()],
  [],
  "InvalidArgument",
);
while (
  Number(await rpc.call("getSlot", [{ commitment: "confirmed" }])) <=
  paused.slot + ttl
)
  await new Promise((r) => setTimeout(r, 350));
await submit(
  "expired pool cannot reopen inventory during the unwind",
  [
    await order(
      t,
      tacc.margin,
      tacc.position,
      tacc.record,
      myMaker,
      true,
      110n,
    ),
  ],
  [t],
  6026,
);
const signed = await bundle(103n);
await submit(
  "no lasting keeper privilege without cleanup",
  signed.slice(0, 2),
  [k],
  "InvalidInstructionData",
);
const before = await Promise.all([cfg.address, root, pos, lane].map(bytes));
await submit(
  "reject keeper-chosen wide price",
  await bundle(130n),
  [k],
  "InvalidArgument",
);
await submit(
  "atomic unwind rollback on too-tight signed price",
  await bundle(2n),
  [k],
  6026,
);
assert.deepEqual(
  await Promise.all([cfg.address, root, pos, lane].map(bytes)),
  before,
);
await submit(
  "permissionless bounded unwind with no pool operator signature",
  await bundle(103n),
  [k],
);
const after = await er(pos);
assert.equal(after.core.q, 0n);
assert.equal(c.getMarginDecoder().decode(await bytes(root)).delegateFlags, 0);
if (after.core.trading < 0n) {
  const loss = c.getCollectLossInstruction({ ...common, signer: k });
  await submit(
    "collect pool realized debt",
    [
      {
        ...loss,
        accounts: [
          ...loss.accounts!,
          { address: pos, role: 1 },
          { address: market.settlement, role: 1 },
        ],
      },
    ],
    [k],
  );
}
if (parked) {
  assert.equal((await er(pos)).core.trading, 2n * 10n ** 12n);
  await own(
    "release flat funded capital while the original lane keeps the claim",
    c.getReleaseFlatMakerCapitalInstruction(common),
    k,
  );
} else {
  assert.equal((await er(pos)).core.trading, 0n);
  await own(
    "offline operator permissionless retirement",
    c.getRetireMakerLaneInstruction(common),
    k,
  );
}
const released = c.getMarginDecoder().decode(await bytes(root)).cash;
const finalCash = released + buffer;
await own(
  "return released capital to exclusive LP treasury",
  c.getWithdrawInstruction({ ...common, amount: released }),
  k,
);
assert.equal(await amt(wallet), finalCash);
if (markedExit === "fractional") {
  assert.equal(finalCash, 98n);
  const escrow = await markedCheckpoint(
    "post-unwind realized NAV pays formerly stalled queue",
  );
  assert.equal(await amt(escrow), 49n);
  const rights = await bytes((await named("marked-exit")).address);
  assert.equal(read128(rights, 284), 49n * read128(rights, 140));
  await distressPrice(100);
  process.exit(0);
}
if (parked) {
  await action(
    "record original owners of the unpaid claim",
    k,
    12,
    empty,
    ro(sheet),
  );
  if (!rolling)
    await action(
      "queue the other holder after the common cost is known",
      b,
      3,
      u64(50n),
    );
}
const escrow = await named("escrow"),
  ear = await pda(poolId, "pl-tail", key(escrow.address)),
  ew = await walletAccount(ear, v.mint);
await submit(
  "post-unwind common NAV funds redemption escrow",
  [
    await create(escrow, 512),
    ata(ear, ew),
    await build(k, 5, Buffer.of(rolling ? 0 : 1), [
      ...ro(sheet),
      [wallet, 1],
      [escrow.address, 3],
      [ear, 0],
      [ew, 1],
      [token, 0],
    ]),
  ],
  [k, escrow],
);
const balance = await bytes(escrow.address);
const den = read128(balance, 140);
const rights = [read128(balance, 284), read128(balance, 300)];
assert.equal(rights[0] * 2n, den * finalCash);
assert.equal(rights[1], rolling ? den / 2n : rights[0]);
let successorInfo: Record<string, unknown> | undefined;
if (rolling) {
  // Bob keeps 50 active share units. The old escrow owns 50 actual atoms,
  // including his 0.5 of change. The two-atom claim stays in the old lane.
  assert.equal(await amt(ew), 50n);
  assert.equal(await amt(wallet), 49n);
  const next = await named("successor"),
    nextOwner = await pda(poolId, "pl-owner", key(next.address)),
    nw = await walletAccount(nextOwner, v.mint),
    nid = id + 10000,
    newReg = await derive("maker", u32(nid)),
    newRoot = await derive("margin", key(nextOwner), u32(nid)),
    newPos = await derive("iso", key(newRoot), u32(market.id), shard),
    newLane = await derive("maker_cap", u32(nid), u32(market.id), shard),
    newRecord = await derive("exec", key(newPos)),
    newResidual = await derive(
      "trader_residual",
      key(v.domain),
      key(nextOwner),
      shard,
    ),
    nb = await pda(producer, "book", key(nextOwner), key(newPos)),
    np = await pda(producer, "price", key(nb)),
    nu = await pda(poolId, "pl-price", key(nb));
  const ns = [
    newRoot,
    newPos,
    newLane,
    newResidual,
    market.risk,
    market.marketState,
  ];
  const nc = {
    ...common,
    owner: createNoopSigner(nextOwner),
    wallet: nw,
    position: newPos,
    lane: newLane,
    book: nb,
    price: np,
    margin: newRoot,
    registration: newReg,
    record: newRecord,
  };
  const nIx = async (inner: Instruction, n?: bigint) =>
    raw(
      op,
      next.address,
      nextOwner,
      n ?? (await bytes(next.address)).readBigUInt64LE(4),
      6,
      Buffer.concat([u32(inner.data!.length), Buffer.from(inner.data!)]),
      [
        ...ro(ns),
        [inner.programAddress, 0],
        ...inner.accounts!.map(
          (x) =>
            [x.address, x.address === nextOwner ? x.role & 1 : x.role] as Meta,
        ),
      ],
    );
  await submit("prepare prospective successor rent and treasury", [
    getTransferSolInstruction({
      source: payer,
      destination: nextOwner,
      amount: 150000000n,
    }),
    ata(nextOwner, nw),
  ]);
  const reg = (hashBytes: Buffer) =>
    c.getRegisterMakerInstruction({ ...nc, id: nid, approvedHash: hashBytes });
  const roll = await build(op, 15, u32(nid), [
    ...ro(sheet),
    [next.address, 3],
    [nextOwner, 0],
    [wallet, 1],
    [nw, 1],
    [token, 0],
    [address("Sysvar1nstructions1111111111111111111111111"), 0],
  ]);
  const alloc = await create(next, 1280);
  await submit(
    "reject rotation without fresh approval",
    [alloc, roll],
    [op, next],
    "InvalidInstructionData",
  );
  await submit(
    "invalid venue enrollment rolls back successor capital and shares",
    [alloc, roll, await nIx(reg(Buffer.alloc(32)), 1n)],
    [op, next, governance],
    6015,
  );
  assert.equal(await amt(wallet), 49n);
  assert.equal(await amt(nw), 0n);
  assert.equal(await account(next.address), null);
  await submit(
    "fresh venue enrollment atomically carries active LP rights",
    [
      alloc,
      roll,
      await nIx(reg(Buffer.from(hash(await bytes(pd)), "hex")), 1n),
    ],
    [op, next, governance],
  );
  assert.equal(await amt(nw), 49n);
  assert.equal(await amt(ew), 50n);
  await submit(
    "recommitment protects disclosed five-atom liquidity buffer",
    [await nIx(c.getDepositInstruction({ ...nc, amount: 45n }))],
    [op],
    "InvalidArgument",
  );
  await submit(
    "recommit only active capital in excess of the buffer",
    [await nIx(c.getDepositInstruction({ ...nc, amount: 44n }))],
    [op],
  );
  const newBook = (terms: typeof bookShape) =>
    m.getCreateBookInstruction({
      ...nc,
      id: nid,
      capital: newPos,
      shape: terms,
      updater: nu,
      expiry: 4000000000n,
    });
  await submit(
    "reject undisclosed change to successor strategy",
    [await nIx(newBook({ ...bookShape, skewTick: 3n }))],
    [op],
    "InvalidArgument",
  );
  await submit(
    "establish original strategy under new maker identity",
    [await nIx(newBook(bookShape))],
    [op],
  );
  await submit("successor publishes with its own price authority", [
    raw(payer, next.address, nextOwner, 0n, 16, empty, [
      [market.risk, 0],
      [market.marketState, 0],
      [nb, 0],
      [np, 1],
      [nu, 0],
      [producer, 0],
    ]),
  ]);
  const budget = c
    .getExposureBudgetDecoder()
    .decode(await bytes(market.budget));
  await submit(
    "venue confirms fresh successor budget",
    [
      c.getConfigureExposureBudgetInstruction({
        ...nc,
        maximum: budget.maximum + capLots,
        expectedRevision: budget.riskRevision,
        makerStressBps: budget.makerStressBps,
      }),
    ],
    [governance],
  );
  await submit(
    "fresh governance approval of new funded commitment",
    [
      await nIx(
        c.getOpenMakerLaneInstruction({
          ...nc,
          baseLimit: capLots,
          amount: 44n,
        }),
      ),
    ],
    [op, governance],
  );
  await submit("prepare successor risk record", [
    c.getPreparePositionRecordInstruction({ ...nc, payer }),
  ]);
  assert.equal((await er(newPos)).cash, 44n);
  assert.equal(await amt(nw), 5n);
  const nm = {
    ...myMaker,
    id: nid,
    registration: newReg,
    position: newPos,
    lane: newLane,
    record: newRecord,
    book: nb,
    price: np,
  };
  await submit(
    "remaining shareholder resumes original strategy",
    [await order(t, tacc.margin, tacc.position, tacc.record, nm, true, 110n)],
    [t],
  );
  assert.equal((await er(newPos)).core.q, -1n);
  assert.equal((await er(pos)).core.trading, 2n * 10n ** 12n);
  successorInfo = {
    registry: nid,
    config: next.address,
    position: newPos,
    committed: "44",
    idleBuffer: "5",
    oldClaim: "2",
    oldEscrow: "50",
  };
}
const tailIx = async (
  actor: Keypair,
  tag: number,
  body: Buffer,
  rest: Meta[],
) =>
  raw(
    actor,
    escrow.address,
    ear,
    (await bytes(escrow.address)).readBigUInt64LE(4),
    tag,
    body,
    rest,
  );
const draw = async (
  actor: Keypair,
  dest: Address,
  n: bigint,
  label: string,
  err?: string,
) =>
  submit(
    label,
    [
      await tailIx(actor, 9, u64(n), [
        [ew, 1],
        [dest, 1],
        [token, 0],
      ]),
    ],
    [actor],
    err,
  );
await draw(
  k,
  aw,
  1n,
  "foreign keeper cannot spend residual",
  "InvalidArgument",
);
await draw(a, bw, 1n, "recipient substitution refused", "InvalidArgument");
for (const [lp, w] of [
  [a, aw],
  [b, bw],
] as const)
  if (!rolling || lp === a)
    await draw(lp, w, finalCash / 2n, "collect individual whole entitlement");
if (finalCash % 2n) {
  assert.equal(await amt(ew), 1n);
  await draw(
    a,
    aw,
    1n,
    "half atom cannot be spent as whole",
    "InvalidArgument",
  );
  await submit(
    "Bob signs release of his half to Alice",
    [await tailIx(b, 10, Buffer.concat([pub(a.address), u128(den / 2n)]), [])],
    [b],
  );
  await draw(a, aw, 1n, "withdraw voluntarily combined funded halves");
}
assert.equal(await amt(ew), 0n);
await submit(
  "close fully discharged token escrow and rights record",
  [
    await tailIx(k, 11, empty, [
      [k.address, 1],
      [ew, 1],
      [token, 0],
    ]),
  ],
  [k],
);
assert.equal(await account(ew), null);
assert.equal(await account(escrow.address), null);
if (parked) {
  assert.equal((await er(pos)).core.trading, 2n * 10n ** 12n);
  await action(
    "reject overlapping subscription into claim generation",
    a,
    1,
    Buffer.concat([u64(1n), u64(1n)]),
    [
      [wallet, 1],
      [aw, 1],
      [token, 0],
    ],
    "InvalidArgument",
  );
  await action(
    "keep unpaid historical ownership after principal redemption",
    k,
    14,
    empty,
    ro(sheet),
    "InvalidArgument",
  );
  await submit(
    "unrelated trader closes before paying its realized loss",
    [
      await order(
        t,
        tacc.margin,
        tacc.position,
        tacc.record,
        market.nominees[0],
        false,
        90n,
      ),
    ],
    [t],
  );
  if (rolling)
    await submit(
      "close second trader lot from successor before collection",
      [
        await order(
          t,
          tacc.margin,
          tacc.position,
          tacc.record,
          market.nominees[0],
          false,
          90n,
        ),
      ],
      [t],
    );
  const collect = c.getCollectLossInstruction({ ...trader, signer: k });
  await submit(
    "collect real trader loss to fund original pool profit",
    [
      {
        ...collect,
        accounts: [
          ...collect.accounts!,
          { address: tacc.position, role: 1 },
          { address: market.settlement, role: 1 },
        ],
      },
    ],
    [k],
  );
  await own(
    "authorize only collection of the pool claim",
    c.getSetDelegateInstruction({
      ...common,
      key: k.address,
      flags: 4,
      expiry: 4_000_000_000n,
    }),
    k,
  );
  const pay = c.getSettleProfitInstruction({
    ...common,
    signer: k,
    minimum: 2n,
    requested: 2n,
  });
  await submit(
    "fund the two historical profit atoms on the original financial account",
    [
      {
        ...pay,
        accounts: [
          ...pay.accounts!,
          { address: pos, role: 1 },
          { address: market.settlement, role: 1 },
        ],
      },
    ],
    [k],
  );
  await own(
    "retire settled historical lane",
    c.getRetireMakerLaneInstruction(common),
    k,
  );
  await own(
    "move recovered cash to historical cohort",
    c.getWithdrawInstruction({ ...common, amount: 2n }),
    k,
  );
  const rec = await named("recovery"),
    auth = await pda(poolId, "pl-tail", key(rec.address)),
    dest = await walletAccount(auth, v.mint);
  await submit(
    "fund original shareholder recovery on actual receipt",
    [
      await create(rec, 512),
      ata(auth, dest),
      await build(k, 13, empty, [
        [wallet, 1],
        [rec.address, 3],
        [auth, 0],
        [dest, 1],
        [token, 0],
      ]),
    ],
    [k, rec],
  );
  for (const [owner, tokenAccount] of [
    [a, aw],
    [b, bw],
  ] as const) {
    const revision = (await bytes(rec.address)).readBigUInt64LE(4);
    await submit(
      "original holder collects one atom after burning all shares",
      [
        raw(owner, rec.address, auth, revision, 9, u64(1n), [
          [dest, 1],
          [tokenAccount, 1],
          [token, 0],
        ]),
      ],
      [owner],
    );
  }
  await own(
    "retire original empty financial registration",
    c.getRetireMakerInstruction(common),
    k,
  );
  await action("finish discharged historical cohort", k, 14, empty, ro(sheet));
  await submit(
    "close second discharged cash escrow",
    [
      raw(k, rec.address, auth, 2n, 11, empty, [
        [k.address, 1],
        [dest, 1],
        [token, 0],
      ]),
    ],
    [k],
  );
  assert.equal((await amt(aw)) + (await amt(bw)), rolling ? 52n : 101n);
}
writeFileSync(
  directory + "/pool-" + id + ".json",
  JSON.stringify(
    {
      ...scope,
      initial: "100",
      successor: successorInfo,
      entryBasis: String(initialPosition.core.basis),
      finalCash: String(finalCash),
      alice: String(await amt(aw)),
      bob: String(await amt(bw)),
      denominator: String(den),
      rights: rights.map(String),
      escrow: escrow.address,
      closedEscrow: true,
      realizedClaimPaidAfterShareExit: parked ? "2" : "0",
    },
    null,
    2,
  ),
);
