// The same ordinary two-market portfolio contract applies to a PDA root and an EOA signer.
import assert from "node:assert/strict";
import { createNoopSigner } from "@solana/kit";
import { getTransferSolInstruction } from "@solana-program/system";
import {
  getCreateAssociatedTokenIdempotentInstruction,
  getMintToInstruction,
  getTokenDecoder,
} from "@solana-program/token";
import {
  controllerCpiAccounts,
  controllerTraderAddresses,
  controllerDelegation,
} from "@rivalt/sdk";
import * as c from "@rivalt/sdk/unified";
import { fixtureKey } from "../harness.js";
import {
  pda,
  key,
  walletAccount,
} from "../../../packages/local-demo/src/chain.js";
import { ix, bytes, payer, submit } from "./bank.js";
import { venue, market, order } from "./market.js";
import type { Address, Instruction } from "@solana/kit";
const who = await fixtureKey("cross-owner-" + (process.env.OL_CASE ?? 0)),
  manager = await fixtureKey("cross-manager");
const program = (await fixtureKey("open-liquidity-trader-controller")).address;
const owner = await pda(program, "trader", key(who.address)),
  wallet = await walletAccount(owner, venue.mint);
const { margin, crossRecord: record } = await controllerTraderAddresses(
  owner,
  2,
  market.id,
);
const common = {
  ...venue,
  ...market,
  margin,
  record,
  wallet,
  owner: createNoopSigner(owner),
};
const wrap = (inner: Instruction) =>
  ix(
    program,
    [
      [who.address, 2],
      ...controllerCpiAccounts(owner, inner).map(
        (a) => [a.address, a.role] as [Address, number],
      ),
    ],
    Buffer.from(inner.data!),
  );
const root = async () => c.getMarginDecoder().decode(await bytes(margin));
await submit("fund cross trader PDA treasury", [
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
    amount: 100n,
  }),
]);
await submit(
  "PDA grants cross trading on two attached markets",
  [
    wrap(c.getCreateMarginInstruction({ ...common, id: 2, mode: 1 })),
    ...venue.markets.map((m) =>
      wrap(c.getAttachCrossMarketInstruction({ ...common, market: m.market })),
    ),
    c.getPrepareCrossRecordInstruction({ ...common, payer }),
    wrap(c.getDepositInstruction({ ...common, amount: 100n })),
    wrap(
      controllerDelegation(common, {
        account: "trader",
        delegate: manager.address,
        expiry: BigInt(Math.floor(Date.now() / 1000)) + 3600n,
        trading: true,
      }),
    ),
  ],
  [who],
);
const n = market.nominees[0],
  limit = BigInt(market.anchor);
await submit(
  "delegate opens in PDA cross portfolio",
  [await order(manager, { margin, record }, n, true, 0n, limit + 5n)],
  [manager],
);
assert.equal((await root()).slots.find((s) => s.market === market.id)?.q, 1n);
await submit(
  "delegate closes in PDA cross portfolio",
  [await order(manager, { margin, record }, n, false, 0n, limit - 5n)],
  [manager],
);
const end = await root();
assert.equal(end.cash, 98n);
assert(
  end.slots.every((s) => s.q === 0n && s.trading === 0n && s.funding === 0n),
);
await submit(
  "owner withdraws closed cross portfolio",
  [
    wrap(controllerDelegation(common, null)),
    wrap(c.getWithdrawInstruction({ ...common, amount: 98n })),
  ],
  [who],
);
assert.equal(getTokenDecoder().decode(await bytes(wallet)).amount, 98n);
