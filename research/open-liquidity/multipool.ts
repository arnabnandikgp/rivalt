import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import type * as sdk from "@rivalt/sdk";
import { fixtureKey } from "../../tests/rpc-contract/harness.js";
import { bytes, submit, directory, ix, u64 } from "./bank.js";
import {
  a,
  b,
  ids,
  market,
  v,
  order,
  nav,
  lots,
  publish,
  raw,
} from "./pool-market.js";
type Pool = typeof a;
await submit("independent pool A and B price updates", [
  publish(a),
  publish(b),
]);
const traces: object[] = [];
async function fill(
  label: string,
  p: Pool,
  mk: sdk.V03NomineeAccounts[],
  qty: bigint,
  buy: boolean,
  explicit: boolean,
  expect: number[],
) {
  const before = await Promise.all(mk.map(lots));
  const { ins, who } = await order(p, mk, qty, buy, explicit);
  const row = await submit(label, [ins], [], undefined, undefined, who);
  const after = await Promise.all(mk.map(lots));
  assert.deepEqual(
    after.map((n, i) => Number((n - before[i]) * (buy ? -1n : 1n))),
    expect,
  );
  assert([...raw(a), ...raw(b)].every((k) => !row.keys.includes(k)));
  traces.push({
    label,
    sig: row.sig,
    allocation: expect,
    A: await nav(a),
    B: await nav(b),
  });
  return row;
}
await fill(
  "Strict Best splits one lot per independently funded pool",
  a,
  [a.maker, b.maker],
  2n,
  true,
  false,
  [1, 1],
);
await fill(
  "professional maker wins against a wider pool",
  b,
  [market.nominees[0], b.maker],
  1n,
  true,
  false,
  [1, 0],
);
await fill(
  "build A inventory before competing reducing bids",
  a,
  [a.maker],
  3n,
  true,
  true,
  [3],
);
await fill(
  "distinct professional and pool split",
  a,
  [market.nominees[1], a.maker],
  2n,
  false,
  false,
  [1, 1],
);
await submit("refresh both independent books before concurrent fills", [
  publish(a),
  publish(b),
]);
const previous = await Promise.all([a.config, b.config].map(bytes));
const [one, two] = await Promise.all([
  fill("concurrent independent explicit A", a, [a.maker], 1n, false, true, [1]),
  fill("concurrent independent explicit B", b, [b.maker], 1n, false, true, [1]),
]);
assert.deepEqual(await Promise.all([a.config, b.config].map(bytes)), previous);
const commonWW = one.writable.filter((x) => two.writable.includes(x)),
  commonRW = [
    ...new Set([
      ...one.writable.filter((x) => two.keys.includes(x)),
      ...two.writable.filter((x) => one.keys.includes(x)),
    ]),
  ];
const alice = await fixtureKey("pl-lp-" + a.id + "-alice"),
  keeper = await fixtureKey("pl-lp-" + a.id + "-public-keeper");
const freeze = async (p: Pool, actor: typeof alice, shares: number) =>
  ix(
    p.program,
    [
      [actor.address, 2],
      [p.config, 1],
      [p.owner, 0],
    ],
    Buffer.concat([
      u64((await bytes(p.config)).readBigUInt64LE(4)),
      Buffer.of(3),
      u64(BigInt(shares)),
    ]),
  );
await submit(
  "A holder cannot queue B shares",
  [await freeze(b, alice, 1)],
  [alice],
  "InvalidArgument",
);
await submit(
  "A has independent LP redemption request",
  [await freeze(a, alice, 1)],
  [alice],
);
assert.deepEqual(await bytes(b.config), previous[1]);
writeFileSync(
  directory + "/multipool.json",
  JSON.stringify(
    {
      genesis: v.genesis,
      ids,
      traces,
      distinctFeePayers: true,
      commonWW,
      commonRW,
      slotA: one.slot,
      slotB: two.slot,
      LpAccountIntersections: [],
      finalA: await nav(a),
      finalB: await nav(b),
    },
    null,
    2,
  ),
);
