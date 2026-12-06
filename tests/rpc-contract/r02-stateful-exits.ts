/** Ordinary user exits on the bank where this approved quote producer just errored. */
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import * as base from "@rivalt/sdk/v03";
import * as orders from "@rivalt/sdk/v03-orders";
import {
  buildV03RestingPlacement,
  buildV03RestingCancellation,
} from "@rivalt/sdk/v03-execution";
import { getV03MarginDecoder } from "@rivalt/sdk/v03-preparation";
import type { Address } from "@solana/kit";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function independentExits(
  x: SettlementHarness,
  producer: Address,
) {
  const { owner, domain, ledger, wallet, mint, vault, vaultAuthority, h } = x;
  const id = 333,
    margin = await x.root(owner.address, id),
    record = await x.rec(margin);
  const market = await x.k("market", x.mid),
    signing = await x.k("sign", x.e(domain));
  const orderId = Buffer.alloc(8);
  orderId.writeBigUInt64LE(1n);
  const order = await x.k("resting", x.e(margin), orderId);
  const state = async () => getV03MarginDecoder(6).decode(await x.read(margin));
  const value = async () =>
    base.getCashLedgerDecoder().decode(await x.read(ledger));
  await h.send(
    "R025 fund exit account",
    [
      base.getCreateMarginInstruction({ owner, domain, margin, id, mode: 1 }),
      x.moveDeposit(owner, wallet, margin, 40n),
      base.getPrepareCrossRecordInstruction({ payer: x.payer, margin, record }),
      orders.getInitializeRestingOrderInstruction({
        signer: owner,
        margin,
        order,
        id: 1n,
      }),
    ],
    [owner],
  );
  const m = await state(),
    r = base.getExecutionRecordDecoder().decode(await x.read(record));
  const maker = x.makers[1];
  const slot = BigInt(
    await x.main.rpc.call("getSlot", [{ commitment: "confirmed" }]),
  );
  const placement = await buildV03RestingPlacement(
    {
      signer: owner,
      domain,
      signing,
      market,
      marketState: x.marketState,
      risk: x.risk,
      layout: x.layout,
      margin,
      record,
      order,
      marketArg: 0,
      genesis: base.getOrderSigningDomainDecoder().decode(await x.read(signing))
        .genesis,
      schema: 6,
      signatureVersion: 6,
      buy: true,
      quantity: 1n,
      allIn: 101n,
      maxFee: 1n,
      expectedMarginSequence: m.sequence,
      expectedSequence: r.sequence,
      expectedGeneration: 1n,
      nonce: r.orderNonce,
      expirySlot: slot + 3000n,
      expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 300n,
      candidates: [
        {
          id: maker.id,
          authorityEpoch: 1n,
          controlEpoch: 1n,
          shapeEpoch: 1n,
          depthEpoch: 1n,
          exactLots: 0n,
        },
      ],
      terms: {
        limitPrice: 100000000n,
        explicit: false,
        partial: false,
        reduceOnly: false,
        trigger: 0,
        triggerPrice: 0n,
      },
      revision: 0n,
    },
    { pages: [] },
  );
  const cancel = await buildV03RestingCancellation(
    {
      signer: owner,
      domain,
      market,
      layout: x.layout,
      margin,
      record,
      order,
      revision: 1n,
    },
    { pages: [] },
  );
  const withdraw = base.getWithdrawInstruction({
    owner,
    domain,
    margin,
    ledger,
    mint,
    vaultAuthority,
    vault,
    wallet,
    amount: 40n,
  });
  const startLedger = await value(),
    startVault = await x.token(vault),
    startWallet = await x.token(wallet);
  await h.send("R025 independent place", [placement], [owner]);
  const reserved = (await state()).reserved;
  assert(reserved > 0n);
  if (process.env.R03_BENCH) {
    const { withWithdrawalAccounts } = await import("@rivalt/sdk/v03-execution");
    const checked = withWithdrawalAccounts(withdraw,[{id:0,state:x.marketState,risk:x.risk}],[]);
    await h.send("R03 refuse withdrawal of reserved cash",[checked],[owner],6012);
    assert.equal((await state()).reserved,reserved);
    assert.equal(await x.token(wallet),startWallet);
  }
  await h.send("R025 independent cancel", [cancel], [owner]);
  assert.equal((await state()).reserved, 0n);
  assert.equal((await state()).cash, 40n);
  await h.send("R025 independent withdraw", [withdraw], [owner]);
  assert.equal((await state()).cash, 0n);
  assert.equal(await x.token(wallet), startWallet + 40n);
  assert.equal(await x.token(vault), startVault - 40n);
  assert.equal((await value()).activeAtoms, startLedger.activeAtoms - 40n);
  await x.main.flush();
  const rows = [];
  for (const [i, c] of x.main.checks.entries()) {
    const label = String(c.label);
    if (
      !label.startsWith("R025 independent ") &&
      label !== "route R025 producer mode 1"
    )
      continue;
    const hist = JSON.parse(
      readFileSync(x.dir + "/transaction-" + i + ".json", "utf8"),
    );
    assert.equal(hist.transaction.signatures[0], c.signature);
    const keys: string[] = hist.transaction.message.accountKeys;
    const logs: string[] = hist.meta.logMessages;
    const invoked = logs.some((l) =>
      l.startsWith("Program " + producer + " invoke"),
    );
    if (label.startsWith("R025 independent ")) {
      assert.equal(hist.meta.err, null);
      assert(!invoked && !keys.includes(producer));
    } else {
      assert(invoked);
      assert.deepEqual(hist.meta.err, {
        InstructionError: [0, { Custom: 46 }],
      });
    }
    rows.push({
      label,
      signature: c.signature,
      slot: hist.slot,
      keys,
      invoked,
      cu: hist.meta.computeUnitsConsumed,
      err: hist.meta.err,
    });
  }
  assert.equal(rows.length, 4);
  writeFileSync(
    x.dir + "/independent-exits.json",
    x.serialized({ producer, reserved, withdrawn: 40, rows }),
  );
}
