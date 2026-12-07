// Reuse funded states from cases 509 and 510. No logical positions are seeded.
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { createNoopSigner, type Address } from "@solana/kit";
import * as sdk from "@rivalt/sdk";
import * as c from "@rivalt/sdk/unified";
import * as m from "@rivalt/sdk/v03-maker";
import { fixtureKey } from "../../tests/rpc-contract/harness.js";
import {
  pda,
  account as derive,
  key,
  type Venue,
} from "../../packages/local-demo/src/chain.js";
import {
  submit,
  program,
  operator,
  bytes,
  ix,
  u64,
  directory,
  rpc,
} from "./bank.js";
import { shape } from "./passive.js";

const venue: Venue = await (
  await fetch("http://127.0.0.1:18124/config")
).json();
const mk = venue.markets[0],
  genesis = c
    .getOrderSigningDomainDecoder()
    .decode(await bytes(venue.signing)).genesis;
const read = (id: number) =>
  JSON.parse(readFileSync(directory + "/lifecycle-" + id + ".json", "utf8"));
const lp = read(509),
  second = read(510),
  producer = m.RIVALT_V03_MAKER_PROGRAM_ADDRESS;
const reg = c
  .getMakerRegistrationDecoder()
  .decode(await bytes(lp.registration));
const cap = async () => c.getMakerLaneDecoder().decode(await bytes(lp.lane));
const lane = await cap(),
  position = lp.position,
  book = lane.book,
  price = lane.price;
const me = {
  id: 509,
  registration: lp.registration,
  lane: lp.lane,
  position,
  record: await derive("exec", key(position)),
  producer,
  programData: reg.programData,
  book,
  price,
};
const owner = createNoopSigner(lp.authority),
  priceProgram = (await fixtureKey("open-liquidity-oracle-publisher")).address;
const updater = await pda(priceProgram, "pl-price", key(book));
const crank = () =>
  ix(
    priceProgram,
    [
      [mk.risk, 0],
      [mk.marketState, 0],
      [book, 0],
      [price, 1],
      [updater, 0],
      [producer, 0],
    ],
    Buffer.alloc(0),
  );
const pages = ["short", "long"].flatMap((side) =>
  [-1n, 0n].map((index) => ({
    side: side as "short" | "long",
    shard: 0,
    market: mk.id,
    index,
  })),
);
async function order(
  s: typeof lp,
  buy: boolean,
  qty: bigint,
  noms: sdk.V03NomineeAccounts[],
  explicit: boolean,
) {
  const actor = await fixtureKey("pl-trader-" + s.id),
    margin = await derive("margin", key(actor.address), Buffer.alloc(4)),
    record = await derive("exec", key(s.traderPosition));
  const root = c.getMarginDecoder().decode(await bytes(margin)),
    ex = c.getExecutionRecordDecoder().decode(await bytes(record)),
    pos = c.getIsolatedDecoder().decode(await bytes(s.traderPosition));
  const candidates = await Promise.all(
    noms.map(async (n) => {
      const lane = c.getMakerLaneDecoder().decode(await bytes(n.lane)),
        b = m.getBookDecoder().decode(await bytes(n.book));
      return {
        id: n.id,
        depthEpoch: lane.depthEpoch,
        authorityEpoch: 1n,
        controlEpoch: b.structuralEpoch,
        shapeEpoch: b.structuralEpoch,
        exactLots: explicit ? qty : 0n,
      };
    }),
  );
  const instruction = await sdk.buildUnifiedMarketOrder(
    { kind: explicit ? "explicit" : "best" },
    {
      ...mk,
      domain: venue.domain,
      signing: venue.signing,
      margin,
      record,
      signer: actor,
      intent: {
        genesis,
        schema: 7,
        signatureVersion: 7,
        market: mk.id,
        buy,
        quantity: qty,
        allIn: (buy ? 125n : 65n) * qty,
        maxFee: 1n,
        expectedMarginSequence: root.sequence,
        expectedSequence: ex.sequence,
        expectedGeneration: pos.core.generation,
        nonce: ex.orderNonce,
        expirySlot: BigInt(await rpc.call("getSlot")) + 1000n,
        expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 100n,
        candidates,
      },
    },
    { nominees: noms, traderPosition: s.traderPosition, pages },
  );
  return { actor, instruction };
}
async function configure(end: bigint) {
  const b = m.getBookDecoder().decode(await bytes(book)),
    capNow = await cap(),
    current = await bytes(lp.config);
  const inner = c.getManageMakerLaneInstruction({
    ...mk,
    ...me,
    owner,
    controller: await derive("maker_ctrl", key(position)),
    expectedEpoch: b.structuralEpoch,
    expectedDepth: capNow.depthEpoch,
    ...shape(end),
    updater,
    expiry: 4000000000n,
  });
  return ix(
    program,
    [
      [operator.address, 2],
      [lp.config, 1],
      [lp.authority, 0],
      [inner.programAddress, 0],
      ...inner.accounts!.map(
        (a) =>
          [a.address, a.address === lp.authority ? a.role & 1 : a.role] as [
            Address,
            number,
          ],
      ),
    ],
    Buffer.concat([
      Buffer.of(1),
      u64(current.readBigUInt64LE(1)),
      Buffer.from(inner.data!),
    ]),
  );
}
const q = async () =>
  c.getIsolatedDecoder().decode(await bytes(position)).core.q;
await submit("refresh passive before drift experiment", [crank()]);
assert.deepEqual([await q(), (await cap()).consumedAsk], [4n, 2n]);
const [professional] = mk.nominees;
const initial = await order(lp, true, 1n, [professional, me], false),
  change = await order(second, false, 4n, [me], true);
const reported = await submit(
  "signed strict best changes winner after intervening inventory fill",
  [initial.instruction],
  [initial.actor],
  undefined,
  async () => {
    await submit(
      "independent trader changes passive inventory after signature",
      [change.instruction],
      [change.actor],
    );
    assert.equal(await q(), 8n);
  },
);
assert.equal(await q(), 7n);
const consumed = (await cap()).consumedAsk;
await submit(
  "owner restricts published depth to already consumed asks",
  [await configure(consumed)],
  [operator],
);
await submit("publish current mark after depth reduction", [crank()]);
const noDepth = await order(lp, true, 1n, [me], true);
await submit(
  "refuse exhausted passive depth",
  [noDepth.instruction],
  [noDepth.actor],
  6026,
);
const alt = await order(lp, true, 1n, [professional, me], false);
await submit(
  "professional executes with passive exhausted",
  [alt.instruction],
  [alt.actor],
);
assert.equal(await q(), 7n);
await submit(
  "authorize one additional ask lot",
  [await configure(consumed + 1n)],
  [operator],
);
await submit("publish mark after replenishment", [crank()]);
const single = await order(lp, true, 1n, [me], true);
await submit(
  "consume only newly authorized lot",
  [single.instruction],
  [single.actor],
);
assert.equal((await cap()).consumedAsk, consumed + 1n);
const done = await order(lp, true, 1n, [me], true);
await submit(
  "no duplicate consumption after replenishment",
  [done.instruction],
  [done.actor],
  6026,
);
writeFileSync(
  directory + "/drift.json",
  JSON.stringify(
    {
      signature: reported.sig,
      signedNominees: [professional.id, 509],
      preLandingExpectedAsks: [100, 102],
      landingExpectedAsks: [100, 98],
      actualWinner: 509,
      sourceAfter: String(await q()),
    },
    null,
    2,
  ),
);
