import assert from "node:assert/strict";
import { createNoopSigner, type Instruction } from "@solana/kit";
import {
  getCreateAssociatedTokenIdempotentInstruction,
  getMintToInstruction,
  getTokenDecoder,
} from "@solana-program/token";
import { getTransferSolInstruction } from "@solana-program/system";
import * as c from "@rivalt/sdk/unified";
import { controllerCpiAccounts, controllerDelegation } from "@rivalt/sdk";
import { fixtureKey } from "../harness.js";
import {
  account,
  key,
  pda,
  traderAccounts,
  u32,
  walletAccount,
} from "../../../packages/local-demo/src/chain.js";
import { bytes, deploy, ix, payer, submit } from "./bank.js";
import { venue, market, order } from "./market.js";

await deploy(".local/ol/bin/trader-controller.so", "trader-controller");
const program = (await fixtureKey("open-liquidity-trader-controller")).address;
const sponsor = await fixtureKey(
  "PDA trader sponsor" + (process.env.OL_CASE ?? ""),
);
const manager = await fixtureKey("PDA trader manager");
const owner = await pda(program, "trader", key(sponsor.address));
const wallet = await walletAccount(owner, venue.mint);
const t = await traderAccounts(owner, market.id);
const common = {
  ...venue,
  ...market,
  ...t,
  wallet,
  owner: createNoopSigner(owner),
};
const wrap = (inner: Instruction, actor = sponsor) =>
  ix(
    program,
    [
      [actor.address, 2],
      ...controllerCpiAccounts(owner, inner).map(
        (a) => [a.address, a.role] as [typeof owner, number],
      ),
    ],
    Buffer.from(inner.data!),
  );
const amount = async () => getTokenDecoder().decode(await bytes(wallet)).amount;
const position = async () =>
  c.getIsolatedDecoder().decode(await bytes(t.position));
const delegate = (on: boolean) =>
  wrap(
    controllerDelegation(
      common,
      on
        ? {
            account: "trader",
            delegate: manager.address,
            expiry: BigInt(Math.floor(Date.now() / 1000)) + 3600n,
            trading: true,
          }
        : null,
    ),
  );
await submit("fund PDA treasury and rent", [
  getTransferSolInstruction({
    source: payer,
    destination: owner,
    amount: 100_000_000n,
  }),
  getCreateAssociatedTokenIdempotentInstruction({
    payer,
    owner,
    mint: venue.mint,
    ata: wallet,
  }),
  getMintToInstruction({
    mint: venue.mint,
    token: wallet,
    mintAuthority: payer,
    amount: 1000n,
  }),
]);
await submit(
  "PDA creates isolated trader and funds position",
  [
    wrap(c.getCreateMarginInstruction({ ...common, id: market.id, mode: 0 })),
    wrap(c.getCreateIsolatedPositionInstruction({ ...common, subId: 0 })),
    c.getPreparePositionRecordInstruction({ ...common, payer }),
    wrap(c.getDepositInstruction({ ...common, amount: 1000n })),
    wrap(
      c.getMoveIsolatedCashInstruction({
        ...common,
        amount: 1000n,
        toPosition: true,
      }),
    ),
    delegate(true),
  ],
  [sponsor],
);
assert.equal(c.getMarginDecoder().decode(await bytes(t.margin)).owner, owner);
assert.equal((await position()).cash, 1000n);
assert.equal(await amount(), 0n);
await submit(
  "trade delegate cannot withdraw",
  [c.getWithdrawInstruction({ ...common, owner: manager, amount: 1n })],
  [manager],
  "InvalidSeeds",
);
await submit(
  "unrelated sponsor cannot sign PDA",
  [wrap(c.getWithdrawInstruction({ ...common, amount: 1n }), manager)],
  [manager],
  "InvalidSeeds",
);
const nominee = market.nominees[0];
const first = await order(manager, t, nominee, true);
await submit("manager opens ordinary PDA trader position", [first], [manager]);
assert.equal((await position()).core.q, 1n);
const before = await bytes(t.position);
const close = await order(manager, t, nominee, false);
await submit("owner revokes manager", [delegate(false)], [sponsor]);
await submit("revocation invalidates signed close", [close], [manager], 6025);
await submit(
  "revoked manager refused at current sequence",
  [await order(manager, t, nominee, false)],
  [manager],
  6025,
);
assert.deepEqual(await bytes(t.position), before);
await submit("owner restores manager", [delegate(true)], [sponsor]);
await submit(
  "manager closes ordinary PDA trader position",
  [await order(manager, t, nominee, false)],
  [manager],
);
const flat = await position();
assert.equal(flat.core.q, 0n);
assert.equal(flat.core.trading, 0n);
assert.equal(flat.core.funding, 0n);
assert.equal(flat.cash, 998n);
await submit(
  "PDA releases cash and withdraws to treasury",
  [
    delegate(false),
    wrap(
      c.getMoveIsolatedCashInstruction({
        ...common,
        amount: 998n,
        toPosition: false,
      }),
    ),
    wrap(c.getWithdrawInstruction({ ...common, amount: 998n })),
  ],
  [sponsor],
);
assert.equal(await amount(), 998n);
const cross = await account("margin", key(owner), u32(2));
await submit(
  "PDA creates separate cross portfolio",
  [
    wrap(
      c.getCreateMarginInstruction({
        ...common,
        margin: cross,
        id: 2,
        mode: 1,
      }),
    ),
    ...venue.markets.map((m) =>
      wrap(
        c.getAttachCrossMarketInstruction({
          ...common,
          margin: cross,
          market: m.market,
        }),
      ),
    ),
  ],
  [sponsor],
);
assert.deepEqual(
  c
    .getMarginDecoder()
    .decode(await bytes(cross))
    .slots.map((s) => s.market),
  venue.markets.map((m) => m.id),
);
