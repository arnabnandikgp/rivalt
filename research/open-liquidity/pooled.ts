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
} from "../../packages/local-demo/src/chain.js";
import { fixtureKey } from "../../tests/rpc-contract/harness.js";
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
import { shape } from "./passive.js";

const v: Venue = await (await fetch("http://127.0.0.1:18124/config")).json();
assert.equal(v.schema, 7);
assert.equal(v.genesis, await rpc.call("getGenesisHash"));
const market = v.markets[0],
  id = Number(process.env.PL_REGISTRY_ID ?? 520);
const poolId = (
  await fixtureKey(
    "open-liquidity-" + (process.env.PL_LP_PROGRAM ?? "lp-program"),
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
const crank = (await fixtureKey("open-liquidity-oracle-publisher")).address,
  updater = await pda(crank, "pl-price", key(quote));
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
      [cfgAddress, signCfg ? 3 : 1],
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
) => raw(actor, cfg.address, owner, n ?? (await seq()), tag, payload, rest);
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
const parked = process.env.PL_PARKED === "1";
const bookShape = shape(capLots);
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
  const ins = await sdk.buildUnifiedMarketOrder(
    { kind: "explicit" },
    { ...v, ...market, margin, record: recordKey, signer: source, intent },
    { traderPosition: position, nominees: [nom], pages },
  );
  if (!unwind) return ins;
  const data = Buffer.from(ins.data!);
  createHash("sha256")
    .update("global:unwind_maker")
    .digest()
    .copy(data, 0, 0, 8);
  return {
    ...ins,
    data,
    accounts: [
      ...ins.accounts!,
      { address: registration, role: 0 as const },
      { address: lane, role: 0 as const },
    ],
  };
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
  u64(parked ? 28n : 200n),
  u16(300),
  u64(1n),
  u64(capLots),
  Buffer.from(hash(Buffer.from(createBook.data!)), "hex"),
  pub(producer),
]);
await submit(
  "create immutable LP terms and canonical financial scope",
  [
    await create(cfg, 1024),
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
  c.getDepositInstruction({ ...common, amount: 100n }),
);
await own("create immutable price strategy", createBook);
await submit("bootstrap oracle price before lane approval", [
  ix(
    crank,
    [
      [market.risk, 0],
      [market.marketState, 0],
      [quote, 0],
      [price, 1],
      [updater, 0],
      [producer, 0],
    ],
    empty,
  ),
]);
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
    amount: 100n,
  }),
  op,
  [governance],
);
await submit("prepare pool risk and publish authenticated anchor", [
  c.getPreparePositionRecordInstruction({ ...common, payer }),
  ix(
    crank,
    [
      [market.risk, 0],
      [market.marketState, 0],
      [quote, 0],
      [price, 1],
      [updater, 0],
      [producer, 0],
    ],
    empty,
  ),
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
const queuedAt = await action(
  "queue Alice shares below early threshold",
  a,
  3,
  u64(50n),
);
if (parked)
  await action(
    "refuse conversion of unrealized profit into a share payment",
    k,
    5,
    Buffer.of(0),
    [...ro(sheet), [wallet, 0]],
    "InvalidArgument",
  );
const begin = (n: bigint) =>
  build(
    k,
    7,
    empty,
    [
      ...sheet.map((x, i) => [x, i === 0 ? 1 : 0] as Meta),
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
if (parked) {
  while (
    Number(await rpc.call("getSlot", [{ commitment: "confirmed" }])) <
    queuedAt.slot + 28
  )
    await new Promise((r) => setTimeout(r, 400));
} else
  await action("queue Bob shares and cross early threshold", b, 3, u64(50n));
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
  const retire = c.getRetireMakerLaneInstruction(common);
  await own(
    "release flat funded capital while the original lane keeps the claim",
    {
      ...retire,
      data: createHash("sha256")
        .update("global:release_flat_maker_capital")
        .digest()
        .subarray(0, 8),
    },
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
const finalCash = c.getMarginDecoder().decode(await bytes(root)).cash;
await own(
  "return released capital to exclusive LP treasury",
  c.getWithdrawInstruction({ ...common, amount: finalCash }),
  k,
);
assert.equal(await amt(wallet), finalCash);
if (parked) {
  await action(
    "record original owners of the unpaid claim",
    k,
    12,
    empty,
    ro(sheet),
  );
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
    await build(k, 5, Buffer.of(1), [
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
assert.equal(rights[0], rights[1]);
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
  assert.equal((await amt(aw)) + (await amt(bw)), 101n);
}
writeFileSync(
  directory + "/pool-" + id + ".json",
  JSON.stringify(
    {
      ...scope,
      initial: "100",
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
