// Signed joint market: a managed ordinary trader acquires a passive vault's offer,
// then an independent keeper closes it against professional liquidity at maturity.
import {
  managedOrderBundle,
  publishPassiveAnchor,
} from "@rivalt/sdk/reference-vaults";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { createNoopSigner, type Address, type Instruction } from "@solana/kit";
import { type Keypair } from "@solana/web3.js";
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
import {
  controllerCpiAccounts,
  controllerTraderAddresses,
  isolatedFinancialValue,
  type V03NomineeAccounts,
} from "@rivalt/sdk";
import * as c from "@rivalt/sdk/unified";
import {
  account,
  key,
  pda,
  shard,
  walletAccount,
} from "../../../packages/local-demo/src/chain.js";
import { fixtureKey } from "../harness.js";
import {
  bytes,
  directory,
  ix,
  payer,
  pub,
  rent,
  rpc,
  submit,
  u32,
  u64,
} from "./bank.js";
import { take } from "./takeover.js";
import { market, order, venue } from "./market.js";

const pool = JSON.parse(
  readFileSync(
    directory + "/ready-" + (process.env.OL_POOL_ID ?? 702) + ".json",
    "utf8",
  ),
) as {
  genesis: string;
  owner: Address;
  config: Address;
  program: Address;
  wallet: Address;
  updater: Address;
  maker: V03NomineeAccounts;
};
assert.equal(pool.genesis, venue.genesis);
const funding = process.env.OL_FUNDING === "1";
const markAtoms = BigInt(market.anchor);
const forced = process.env.OL_TAKEOVER === "1";
const id = Number(process.env.OL_CASE ?? 740);
const named = (role: string) => fixtureKey("managed-vault-" + id + "-" + role);
const [manager, alice, bob, keeper, config] = await Promise.all(
  ["manager", "alice", "bob", "keeper", "config"].map(named),
);
const program = (
  await fixtureKey(
    "open-liquidity-" + (process.env.OL_TRADING_PROGRAM ?? "trading-vault"),
  )
).address;
const owner = await pda(program, "trading-vault", key(config.address));
const wallet = await walletAccount(owner, venue.mint);
const {
  margin,
  position,
  isolatedRecord: record,
} = await controllerTraderAddresses(owner, id, market.id);
const common = {
  ...venue,
  ...market,
  owner: createNoopSigner(owner),
  margin,
  position,
  record,
  wallet,
};
type Meta = [Address, number];
const u16 = (n: number) => {
  const b = Buffer.alloc(2);
  b.writeUInt16LE(n);
  return b;
};
const investorWallet = async (a: Keypair) =>
  walletAccount(a.address, venue.mint);
const amount = async (a: Address) =>
  getTokenDecoder().decode(await bytes(a)).amount;
const seq = async () => (await bytes(config.address)).readBigUInt64LE(4);
const slot = async () =>
  BigInt(await rpc.call("getSlot", [{ commitment: "confirmed" }]));
const waitFor = async (target: bigint) => {
  while ((await slot()) < target) await new Promise((r) => setTimeout(r, 200));
};
const raw = (
  a: Keypair,
  n: bigint,
  action: number,
  payload: Buffer,
  extra: Meta[],
) =>
  ix(
    program,
    [
      [a.address, 2],
      [config.address, action === 0 ? 3 : 1],
      [owner, 0],
      ...extra,
    ],
    Buffer.concat([u64(n), Buffer.of(action), payload]),
  );
const act = async (
  a: Keypair,
  action: number,
  payload: Buffer,
  extra: Meta[],
) => raw(a, await seq(), action, payload, extra);
const own = async (a: Keypair, inner: Instruction) =>
  act(
    a,
    3,
    Buffer.concat([u32(inner.data!.length), Buffer.from(inner.data!)]),
    controllerCpiAccounts(owner, inner).map((x) => [x.address, x.role]),
  );
const aw = await investorWallet(alice),
  bw = await investorWallet(bob);
const ata = (o: Address, w: Address) =>
  getCreateAssociatedTokenIdempotentInstruction({
    payer,
    owner: o,
    mint: venue.mint,
    ata: w,
  });
const cash = (w: Address): Meta[] => [
  [wallet, 1],
  [w, 1],
  [token, 0],
];
const part = (
  label: string,
  a: Keypair,
  instruction: Promise<Instruction>,
  error?: string | number,
) => instruction.then((i) => submit(label, [i], [a], error));
const no = Buffer.alloc(0);
await submit("prepare managed vault treasury and two investors", [
  getTransferSolInstruction({
    source: payer,
    destination: owner,
    amount: 100_000_000n,
  }),
  ata(owner, wallet),
  ata(alice.address, aw),
  ata(bob.address, bw),
  ...[aw, bw].map((w) =>
    getMintToInstruction({
      mint: venue.mint,
      token: w,
      mintAuthority: payer,
      amount: 50n,
    }),
  ),
  getMintToInstruction({
    mint: venue.mint,
    token: wallet,
    mintAuthority: payer,
    amount: 7n,
  }),
]);
const now = await slot(),
  entry = now + 25n,
  maturity = entry + (funding ? 110n : 75n);
await submit(
  "initialize fixed-term managed trader mandate",
  [
    getCreateAccountInstruction({
      payer,
      newAccount: config,
      lamports: await rent(768),
      space: 768n,
      programAddress: program,
    }),
    raw(
      manager,
      0n,
      0,
      Buffer.concat([
        u32(market.id),
        u32(id),
        u64(entry),
        u64(maturity),
        u64(3n),
        u16(500),
        u64(1n),
      ]),
      [
        [venue.domain, 0],
        [wallet, 0],
      ],
    ),
  ],
  [config, manager],
);
await part("Alice subscribes 50", alice, act(alice, 1, u64(50n), cash(aw)));
await part("Bob subscribes 50", bob, act(bob, 1, u64(50n), cash(bw)));
await part(
  "managed PDA creates ordinary root",
  manager,
  own(manager, c.getCreateMarginInstruction({ ...common, id, mode: 0 })),
);
await part(
  "managed PDA creates ordinary position",
  manager,
  own(manager, c.getCreateIsolatedPositionInstruction({ ...common, subId: 0 })),
);
await submit("prepare ordinary managed position record", [
  c.getPreparePositionRecordInstruction({ ...common, payer }),
]);
await waitFor(entry);
await part(
  "late investor cannot dilute vintage",
  alice,
  act(alice, 1, u64(1n), cash(aw)),
  "InvalidArgument",
);
await part(
  "place managed capital in clearing",
  manager,
  own(manager, c.getDepositInstruction({ ...common, amount: 100n })),
);
await part(
  "allocate managed capital to isolated position",
  manager,
  own(
    manager,
    c.getMoveIsolatedCashInstruction({
      ...common,
      amount: forced ? 15n : 100n,
      toPosition: true,
    }),
  ),
);
assert.equal(await amount(wallet), 7n);
const publish = () =>
  publishPassiveAnchor(pool, payer.address, market, {
    ...pool.maker,
    updater: pool.updater,
  });
async function trade(
  a: Keypair,
  m: V03NomineeAccounts,
  buy: boolean,
  limit: bigint,
) {
  const n = await seq();
  const policy =
    process.env.OL_ROUTE_POLICIES === "1"
      ? buy
        ? "best"
        : "bestOfMenu"
      : "explicit";
  const fill = await order(
    a,
    { margin, position, record },
    m,
    buy,
    1n,
    limit,
    policy,
  );
  return managedOrderBundle(
    { program, config: config.address, owner },
    a.address,
    n,
    { margin, position, risk: market.risk, marketState: market.marketState },
    fill,
  );
}
const checkNoGrant = async () =>
  assert.equal(
    c.getMarginDecoder().decode(await bytes(margin)).delegateFlags,
    0,
  );
await submit(
  "premature keeper trade refused",
  await trade(keeper, pool.maker, true, markAtoms + 3n),
  [keeper],
  "InvalidArgument",
);
await submit(
  "unbounded manager price refused",
  await trade(manager, pool.maker, true, markAtoms + 20n),
  [manager],
  "InvalidArgument",
);
await submit(
  "missing revocation refused",
  (await trade(manager, pool.maker, true, markAtoms + 3n)).slice(0, 2),
  [manager],
  "InvalidInstructionData",
);
const rollbackAccounts = [
  config.address,
  margin,
  position,
  pool.maker.position,
  pool.maker.price,
];
const before = await Promise.all(rollbackAccounts.map(bytes));
await submit(
  "writable price witness rolls back publication and delegation",
  [publish(), ...(await trade(manager, pool.maker, true, 10n))],
  [manager],
  6028,
);
assert.deepEqual(await Promise.all(rollbackAccounts.map(bytes)), before);
await checkNoGrant();
const makerBefore = c
  .getIsolatedDecoder()
  .decode(await bytes(pool.maker.position)).core.q;
await submit("refresh external pool before managed trade", [publish()]);
await submit(
  "managed trader buys from independent liquidity vault",
  await trade(manager, pool.maker, true, markAtoms + 3n),
  [manager],
);
await checkNoGrant();
const fundingSnapshot = async () =>
  c.getMarketRiskEntryDecoder().decode(await bytes(market.risk));
const ip = () => bytes(position).then((b) => c.getIsolatedDecoder().decode(b));
assert.equal((await ip()).core.q, 1n);
assert.equal(
  c.getIsolatedDecoder().decode(await bytes(pool.maker.position)).core.q,
  makerBefore - 1n,
);
if (funding) {
  const opening = await ip(),
    openingMaker = c
      .getIsolatedDecoder()
      .decode(await bytes(pool.maker.position));
  assert.equal(openingMaker.core.q, -1n);
  const end = Date.now() + 240000;
  let index = (await fundingSnapshot()).fundingIndex;
  while (index === opening.core.checkpoint) {
    if (Date.now() > end) throw Error("nonzero funding epoch did not finalize");
    await new Promise((r) => setTimeout(r, 500));
    index = (await fundingSnapshot()).fundingIndex;
  }
  await waitFor(maturity);
  await submit("refresh passive quotation after funding finalized", [
    publish(),
  ]);
  await submit(
    "mature keeper closes both vaults after funding",
    await trade(keeper, pool.maker, false, markAtoms - 2n),
    [keeper],
  );
  const traderAfter = await ip(),
    makerAfter = c
      .getIsolatedDecoder()
      .decode(await bytes(pool.maker.position));
  assert.equal(traderAfter.core.q, 0n);
  assert.equal(makerAfter.core.q, 0n);
  const entryIndex = opening.core.checkpoint;
  const finalIndex = (await fundingSnapshot()).fundingIndex;
  assert(finalIndex > entryIndex);
  assert.equal(traderAfter.core.funding, entryIndex - finalIndex);
  assert.equal(makerAfter.core.funding, finalIndex - entryIndex);
  assert.equal(traderAfter.core.trading + makerAfter.core.trading, 0n);
  const unit = 10n ** 12n;
  const assets =
    (traderAfter.cash * unit +
      traderAfter.core.trading +
      traderAfter.core.funding) /
    unit;
  assert(assets > 0n && assets < 100n);
  const release = c.getReleasePositionCashInstruction({
    ...common,
    amount: assets,
  });
  await part(
    "collect realized trading and funding debt before vault redemption",
    keeper,
    own(keeper, {
      ...release,
      accounts: [
        ...release.accounts,
        { address: market.marketState, role: 0 },
        { address: market.risk, role: 0 },
        { address: market.settlement, role: 1 },
      ],
    }),
  );
  await part(
    "withdraw post-funding managed assets",
    keeper,
    own(keeper, c.getWithdrawInstruction({ ...common, amount: assets })),
  );
  await part(
    "distribute post-funding investor assets",
    keeper,
    act(keeper, 7, no, [
      [margin, 0],
      [position, 0],
      [wallet, 0],
    ]),
  );
  assert.equal(await amount(wallet), assets + 7n);
  for (const [investor, destination] of [
    [alice, aw],
    [bob, bw],
  ] as const) {
    await part(
      "collect investor share after funding",
      investor,
      act(investor, 8, u64(assets / 2n), cash(destination)),
    );
    assert.equal(await amount(destination), assets / 2n);
  }
  writeFileSync(
    directory + "/funding-" + id + ".json",
    JSON.stringify(
      {
        genesis: venue.genesis,
        entryIndex: String(entryIndex),
        finalIndex: String(finalIndex),
        traderFunding: String(traderAfter.core.funding),
        makerFunding: String(makerAfter.core.funding),
        traderTrading: String(traderAfter.core.trading),
        makerTrading: String(makerAfter.core.trading),
        trader: position,
        maker: pool.maker.position,
        fundedDistribution: String(assets),
        eachPaid: String(assets / 2n),
        treasuryWithDonation: String(await amount(wallet)),
      },
      null,
      2,
    ),
  );
  process.exit(0);
}
if (forced) {
  const pre = await ip();
  const entryPrice = Number(pre.core.basis / 10n ** 12n);
  // 14 cash after fee. A ten-atom open loss leaves 4 atoms below maintenance.
  await take({ owner, margin, position, record }, id, entryPrice - 10);
  const rescued = c.getMarginDecoder().decode(await bytes(margin)).cash;
  assert.equal(rescued, 89n);
  await waitFor(maturity);
  await part(
    "withdraw protected principal after actual liquidation",
    keeper,
    own(keeper, c.getWithdrawInstruction({ ...common, amount: rescued })),
  );
  await part(
    "allocate liquidation loss to original investors",
    keeper,
    act(keeper, 7, no, [
      [margin, 0],
      [position, 0],
      [wallet, 0],
    ]),
  );
  for (const [who, w] of [
    [alice, aw],
    [bob, bw],
  ] as const) {
    await part(
      "collect investor share after liquidation",
      who,
      act(who, 8, u64(44n), cash(w)),
    );
  }
  assert.deepEqual(await Promise.all([aw, bw, wallet].map(amount)), [
    44n,
    44n,
    8n,
  ]);
  process.exit(0);
}
await part(
  "investor cannot distribute during mandate",
  alice,
  act(alice, 7, no, [
    [margin, 0],
    [position, 0],
    [wallet, 0],
  ]),
  "InvalidArgument",
);
await waitFor(maturity);
await submit(
  "mature manager cannot add risk",
  await trade(manager, market.nominees[0], true, markAtoms + 3n),
  [manager],
  "InvalidArgument",
);
await part(
  "unrealized position cannot fund payouts",
  alice,
  act(alice, 7, no, [
    [margin, 0],
    [position, 0],
    [wallet, 0],
  ]),
  "InvalidArgument",
);
await submit(
  "permissionless bounded close against professional maker",
  await trade(keeper, market.nominees[0], false, 96n),
  [keeper],
);
await checkNoGrant();
const closed = await ip();
assert.equal(closed.core.q, 0n);
const valuation = isolatedFinancialValue(
  closed,
  c.getMarketRiskEntryDecoder().decode(await bytes(market.risk)),
);
assert.equal(valuation.markedEquity, 97n * 10n ** 12n);
const release = await c.getReleasePositionCashInstruction({
  ...common,
  amount: 97n,
});
await part(
  "settle actual trading debt and release managed principal",
  keeper,
  own(keeper, {
    ...release,
    accounts: [
      ...release.accounts!,
      { address: market.marketState, role: 0 },
      { address: market.risk, role: 0 },
      { address: market.settlement, role: 1 },
    ],
  }),
);
await part(
  "return clearing funds to exclusive treasury",
  keeper,
  own(keeper, c.getWithdrawInstruction({ ...common, amount: 97n })),
);
await part(
  "credit both investors at realized checkpoint",
  keeper,
  act(keeper, 7, no, [
    [margin, 0],
    [position, 0],
    [wallet, 0],
  ]),
);
await part("Alice draws 48", alice, act(alice, 8, u64(48n), cash(aw)));
await part("Bob draws 48", bob, act(bob, 8, u64(48n), cash(bw)));
await part(
  "fraction alone cannot spend final atom",
  alice,
  act(alice, 8, u64(1n), cash(aw)),
  "InvalidArgument",
);
await part(
  "Alice assigns funded half atom to Bob",
  alice,
  act(alice, 9, Buffer.concat([pub(bob.address), u64(50n), u64(0n)]), []),
);
await part("Bob combines two half atoms", bob, act(bob, 8, u64(1n), cash(bw)));
assert.deepEqual(await Promise.all([aw, bw, wallet].map(amount)), [
  48n,
  49n,
  7n,
]);

const ownerResidual = await account(
  "trader_residual",
  key(venue.domain),
  key(owner),
  shard,
);
const retire = () =>
  act(keeper, 10, no, [
    [margin, 0],
    [position, 0],
    [ownerResidual, 0],
  ]);
await part("retire fully discharged managed cohort", keeper, retire());
await part(
  "retired cohort cannot reopen",
  manager,
  own(manager, c.getDepositInstruction({ ...common, amount: 1n })),
  "InvalidArgument",
);
