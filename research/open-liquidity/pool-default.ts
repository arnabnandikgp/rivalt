// Private validator only. Stress prices go through the venue's signed oracle publisher.
import assert from "node:assert/strict";
import { writeFileSync, renameSync } from "node:fs";
import { createNoopSigner, type Address } from "@solana/kit";
import * as c from "@rivalt/sdk/unified";
import { riskPageAddress } from "@rivalt/sdk";
import {
  account as derive,
  key,
  shard,
} from "../../packages/local-demo/src/chain.js";
import { fixtureKey } from "../../tests/rpc-contract/harness.js";
import {
  a,
  b,
  market,
  v,
  nav,
  mark,
  publish,
  order,
  position,
} from "./pool-market.js";
import { bytes, ix, payer, u32, u64, rpc, submit, directory } from "./bank.js";
type Pool = typeof a;
const actor = await fixtureKey("pl-lp-" + a.id + "-operator");
const claimant = await fixtureKey("pl-lp-" + b.id + "-public-keeper");
const finance = async (p: Pool) => [
  p.margin,
  p.position,
  p.lane,
  await derive("trader_residual", key(v.domain), key(p.owner), shard),
  market.risk,
  market.marketState,
];
const poolAction = async (
  p: Pool,
  who: typeof actor,
  tag: number,
  body: Buffer,
  extra: [Address, number][],
) =>
  ix(
    p.program,
    [
      [who.address, 2],
      [p.config, 1],
      [p.owner, 0],
      ...(await finance(p)).map((x) => [x, 0] as [Address, number]),
      ...extra,
    ],
    Buffer.concat([
      u64((await bytes(p.config)).readBigUInt64LE(4)),
      Buffer.of(tag),
      body,
    ]),
  );
const before = await nav(a);
assert.equal(before.q, "-2");
const pause = await submit(
  "operator pauses only A's price updates",
  [await poolAction(a, actor, 17, Buffer.of(1), [])],
  [actor],
);
await submit(
  "A cannot refresh during its pause",
  [publish(a)],
  [],
  "InvalidArgument",
);
const aAfter = await Promise.all([a.config, a.position, a.wallet].map(bytes));
while (
  Number(await rpc.call("getSlot", [{ commitment: "confirmed" }])) <=
  pause.slot + 20
)
  await new Promise((r) => setTimeout(r, 250));
const expired = await order(a, [a.maker], 1n, true, true);
await submit(
  "expired pool A cannot win an ordinary fill",
  [expired.ins],
  [],
  6026,
  undefined,
  expired.who,
);
for (const buy of [true, false]) {
  await submit("unpaused B independently publishes", [publish(b)]);
  const o = await order(b, [b.maker], 1n, buy, true);
  await submit(
    "B trades while A stays paused " + (buy ? "buy" : "sell"),
    [o.ins],
    [],
    undefined,
    undefined,
    o.who,
  );
}
assert.deepEqual(
  await Promise.all([a.config, a.position, a.wallet].map(bytes)),
  aAfter,
);
const bBefore = await nav(b);
assert.equal(bBefore.q, "0");
assert((await position(b.position)).core.trading >= 10n ** 12n);
const delegate = c.getSetDelegateInstruction({
  owner: createNoopSigner(b.owner),
  margin: b.margin,
  key: claimant.address,
  flags: 4,
  expiry: 4000000000n,
});
await submit(
  "B authorizes a claim-payment delegate",
  [
    await poolAction(
      b,
      claimant,
      6,
      Buffer.concat([u32(delegate.data!.length), Buffer.from(delegate.data!)]),
      [
        [delegate.programAddress, 0],
        ...delegate.accounts!.map(
          (x) =>
            [x.address, x.address === b.owner ? x.role & 1 : x.role] as [
              Address,
              number,
            ],
        ),
      ],
    ),
  ],
  [claimant],
);
const controls = [
  a.config,
  a.wallet,
  b.config,
  b.wallet,
  b.margin,
  b.position,
  b.lane,
];
const balances = await Promise.all(controls.map(bytes));
const changeMark = (n: number) => {
  writeFileSync(directory + "/btc-mark.tmp", String(n));
  renameSync(directory + "/btc-mark.tmp", directory + "/btc-mark");
};
let result;
try {
  changeMark(200);
  const until = Date.now() + 30000;
  while ((await mark()).price !== 200000000n) {
    if (Date.now() > until) throw Error("signed risk mark did not change");
    await new Promise((r) => setTimeout(r, 250));
  }
  const after = await nav(a);
  assert(BigInt(after.equity) < 0n);
  const rec = c.getExecutionRecordDecoder().decode(await bytes(a.maker.record));
  assert.equal(rec.indexed, 1);
  const page = await riskPageAddress({
    market: market.id,
    side: rec.side === 0 ? "long" : "short",
    shard: rec.shard,
    index: rec.pageId,
  });
  const current = await mark(),
    epoch = current.defaultEpoch + 1n;
  const evidence = await derive(
    "default_case",
    key(v.domain),
    u32(market.id),
    u64(epoch),
  );
  const report = c.getRecordDefaultPendingInstruction({
    ...v,
    ...market,
    margin: a.margin,
    position: a.position,
    record: a.maker.record,
    payer,
    evidence,
    epoch,
  });
  await submit(
    "clearing verifies isolated maker A deficit at an authenticated mark",
    [
      {
        ...report,
        accounts: [...report.accounts!, { address: page, role: 0 }],
      },
    ],
  );
  const proof = c.getDefaultCaseDecoder().decode(await bytes(evidence));
  assert.equal(proof.position, a.position);
  assert.equal(proof.deficit, -BigInt(after.equity));
  assert.equal((await mark()).settlementStatus, 1);
  const pay = c.getSettleProfitInstruction({
    ...v,
    ...market,
    margin: b.margin,
    record: b.maker.record,
    signer: claimant,
    minimum: 1n,
    requested: 1n,
  });
  await submit(
    "market default gates B's authorized ordinary profit payment",
    [
      {
        ...pay,
        accounts: [
          ...pay.accounts!,
          { address: b.position, role: 1 },
          { address: market.settlement, role: 1 },
        ],
      },
    ],
    [claimant],
    6020,
  );
  assert.deepEqual(await Promise.all(controls.map(bytes)), balances);
  const other = c
    .getMarketRiskEntryDecoder()
    .decode(await bytes(v.markets[1].risk));
  assert.equal(other.settlementStatus, 0);
  result = {
    poolA: a.id,
    poolB: b.id,
    genesis: v.genesis,
    at100: before,
    at200: after,
    healthyPool: bBefore,
    evidence,
    deficit: String(proof.deficit),
    otherMarketStatus: other.settlementStatus,
    unchanged: controls,
  };
} finally {
  changeMark(100);
}
writeFileSync(
  directory + "/pool-default.json",
  JSON.stringify(result, null, 2),
);
