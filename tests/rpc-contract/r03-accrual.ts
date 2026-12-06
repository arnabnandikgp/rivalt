import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import { getAddressEncoder, type Address, type Instruction } from "@solana/kit";
import { SYSTEM_PROGRAM_ADDRESS } from "@solana-program/system";
import * as v from "@rivalt/sdk/v03";
import * as makerSdk from "@rivalt/sdk/v03-maker";
import {
  getV03MarginDecoder,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { buildV03ProfitPayment } from "@rivalt/sdk/v03-execution";
import type { SettlementHarness } from "./v03-fills-rpc.js";

type Reader = Pick<SettlementHarness, "read" | "k" | "e" | "num" | "ledger">;
const programAddress = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const shardIds = [0, 1, 2, 3];
const discriminator = (name: string) =>
  createHash("sha256").update(name).digest().subarray(0, 8);

export async function shardKeys(x: Reader, id = 0) {
  const market = await x.k("market", x.num(id));
  return Promise.all(
    shardIds.map((s) => x.k("r03_fee", x.e(market), Uint8Array.of(s))),
  );
}

export async function route(
  x: Reader,
  ix: Instruction,
  financial: Address,
  id: number,
) {
  const metas = ix.accounts!;
  assert.equal(metas[9].address, x.ledger);
  const shard = getAddressEncoder().encode(financial)[0] % shardIds.length;
  return {
    ...ix,
    accounts: [
      ...metas.slice(0, 8),
      { address: (await shardKeys(x, id))[shard], role: 1 as const },
      ...metas.slice(10),
    ],
  };
}

export async function openShards(x: SettlementHarness) {
  const market = await x.k("market", x.mid);
  const keys = await shardKeys(x);
  await x.h.send(
    "R03 initialize complete fee namespace",
    keys.map((address, shard) => ({
      programAddress,
      accounts: [
        { address: x.payer.address, role: 3 },
        { address: market, role: 0 },
        { address, role: 1 },
        { address: SYSTEM_PROGRAM_ADDRESS, role: 0 },
      ],
      data: Buffer.concat([
        discriminator("global:research_open_accrual"),
        Uint8Array.of(shard),
      ]),
    })),
  );
}

async function pending(x: Reader) {
  const market = await x.k("market", x.num(0));
  return Promise.all(
    (await shardKeys(x)).map(async (key, shard) => {
      const buf = Buffer.from(await x.read(key));
      assert.equal(buf.length, 59);
      assert(buf.subarray(0, 8).equals(discriminator("account:LocalAccrual")));
      assert.equal(buf[8], 6);
      assert.equal(buf[10], shard);
      assert(buf.subarray(11, 43).equals(Buffer.from(x.e(market))));
      return {
        key,
        atoms: buf.readBigUInt64LE(43),
        fills: buf.readBigUInt64LE(51),
      };
    }),
  );
}

// Test-only projected values for this one-market fixture. Both the actual base account and
// the actual shard bytes are checked independently inside sweepChecks.
export async function effective(x: Reader) {
  const base = v.getCashLedgerDecoder().decode(await x.read(x.ledger));
  const rows = await pending(x);
  const atoms = rows.reduce((s, r) => s + r.atoms, 0n);
  assert(base.activeAtoms >= atoms);
  return {
    ...base,
    activeAtoms: base.activeAtoms - atoms,
    feeAtoms: base.feeAtoms + atoms,
  };
}

export async function settlementChecks(
  x: SettlementHarness,
  makerPage: RiskPage,
) {
  const m = x.makers[0],
    market = await x.k("market", x.mid),
    risk = await x.k("risk_snap", x.zero, x.mid);
  const settlement = await x.k("settle", x.mid, x.zero);
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await x.read(settlement)).poolSubatoms;
  const initialPool = await pool();
  const local = Boolean(process.env.R03_LOCAL);
  const cash = () =>
    local
      ? effective(x)
      : x.read(x.ledger).then((b) => v.getCashLedgerDecoder().decode(b));
  for (const [id, gain] of [
    [474, false],
    [475, true],
  ] as const) {
    const margin = await x.root(x.owner.address, id),
      record = await x.rec(margin);
    await x.h.send(
      "R03 fund settlement account " + id,
      [
        v.getCreateMarginInstruction({
          owner: x.owner,
          domain: x.domain,
          margin,
          id,
          mode: 1,
        }),
        x.moveDeposit(x.owner, x.wallet, margin, 50n),
        v.getPrepareCrossRecordInstruction({ payer: x.payer, margin, record }),
      ],
      [x.owner],
    );
    for (const buy of [true, false]) {
      const price = buy === gain ? 98n : 102n;
      const old = makerSdk.getPriceDecoder().decode(await x.read(m.price));
      await x.h.send(
        "R03 price " + id + " " + buy,
        [x.publish(m, old.sequence, price)],
        [m.signer],
      );
      const fill = await x.order(
        buy,
        1n,
        buy ? price + 1n : price - 1n,
        [1n],
        true,
        [makerPage],
        { crossMargin: margin, nominees: [m] },
      );
      await x.h.send("route R03 " + id + " " + buy, [fill], [x.owner]);
    }
    const state = async () =>
      getV03MarginDecoder(6).decode(await x.read(margin));
    assert.deepEqual(
      [(await state()).cash, (await state()).slots[0].trading],
      [48n, (gain ? 4n : -4n) * 10n ** 12n],
    );
    const common = {
      domain: x.domain,
      market,
      marketState: x.marketState,
      risk,
      layout: x.layout,
      ledger: x.ledger,
      margin,
      record,
    };
    const fees = local ? await pending(x) : [];
    const before = await cash();
    const ix = gain
      ? await buildV03ProfitPayment(
          { ...common, signer: x.owner, requested: 4n, minimum: 4n },
          { settlement },
        )
      : v.getCollectLossInstruction({ ...common, signer: x.payer });
    const instruction = gain
      ? ix
      : {
          ...ix,
          accounts: [
            ...ix.accounts!,
            { address: settlement, role: 1 as const },
          ],
        };
    await x.h.send(
      "R03 " + (gain ? "pay claim" : "collect debt"),
      [instruction],
      gain ? [x.owner] : [],
    );
    assert.equal((await state()).cash, gain ? 52n : 44n);
    assert.equal(await pool(), initialPool + (gain ? 0n : 4n * 10n ** 12n));
    const after = await cash();
    assert.equal(after.activeAtoms - before.activeAtoms, gain ? 4n : -4n);
    assert.equal(
      after.settlementAtoms - before.settlementAtoms,
      gain ? -4n : 4n,
    );
    if (local) assert.deepEqual(await pending(x), fees);
  }
}

export async function sweepChecks(x: SettlementHarness) {
  const keys = await shardKeys(x),
    market = await x.k("market", x.mid),
    fees = await x.k("fee", x.mid, x.zero);
  const insurance = await x.k("ins", x.mid),
    insuranceVault = await x.k("ins_vault", x.mid, x.e(x.mint));
  const ix = v.getSweepFeesInstruction({
    domain: x.domain,
    market,
    ledger: x.ledger,
    mint: x.mint,
    vault: x.vault,
    vaultAuthority: x.vaultAuthority,
    fees,
    insurance,
    insuranceVault,
    insuranceAuthority: await x.k("ins_auth", x.mid),
  });
  const sweep = (keys_: Address[]): Instruction => ({
    ...ix,
    accounts: [
      ...ix.accounts!,
      ...keys_.map((address) => ({ address, role: 1 as const })),
    ],
  });
  const local = Boolean(process.env.R03_LOCAL);
  const snap = async () => ({
    shards: local ? await pending(x) : [],
    base: v.getCashLedgerDecoder().decode(await x.read(x.ledger)),
    fee: v.getFeeLaneDecoder().decode(await x.read(fees)),
    insurance: v.getMarketInsuranceDecoder().decode(await x.read(insurance)),
    vault: await x.token(x.vault),
    destination: await x.token(insuranceVault),
  });
  const before = await snap();
  if (!local) {
    await x.h.send("R03 control sweep all earned insurance", [ix]);
    const after = await snap(),
      transferred = before.fee.insuranceAtoms;
    assert(
      transferred > 0n &&
        before.vault - after.vault === transferred &&
        after.destination - before.destination === transferred,
    );
    writeFileSync(
      x.dir + "/r03-sweep.json",
      x.serialized({
        market,
        keys: [],
        fees,
        ledger: x.ledger,
        before,
        after,
        transferred,
      }),
    );
    return;
  }
  const old = await effective(x);
  for (const [label, instructions, code] of [
    ["incomplete set", [sweep(keys.slice(1))], 6013],
    ["duplicate shard", [sweep([...keys.slice(1), keys[1]])], 6008],
    ["rollback second sweep", [sweep(keys), sweep(keys)], 6009],
  ] as const) {
    await x.h.send("R03 refuse " + label, [...instructions], [], code);
    assert.deepEqual(await snap(), before);
  }
  const atoms = before.shards.reduce((s, r) => s + r.atoms, 0n);
  assert(atoms >= 4n && before.shards.filter((r) => r.atoms > 0n).length >= 2);
  const share = (atoms + BigInt(before.fee.insuranceCarry)) / 4n,
    transferred = before.fee.insuranceAtoms + share;
  await x.h.send("R03 fold and sweep all earned insurance", [
    sweep([...keys].reverse()),
  ]);
  const after = await snap();
  assert(after.shards.every((r) => r.atoms === 0n && r.fills === 0n));
  assert.equal(after.base.activeAtoms, old.activeAtoms);
  assert.equal(after.base.feeAtoms, old.feeAtoms - transferred);
  assert.equal(after.base.sequence, before.base.sequence + 1n);
  assert.equal(after.fee.sequence, before.fee.sequence + 1n);
  assert.equal(
    after.fee.protocolAtoms,
    before.fee.protocolAtoms + atoms - share,
  );
  assert.equal(
    after.fee.insuranceCarry,
    Number((atoms + BigInt(before.fee.insuranceCarry)) % 4n),
  );
  assert.equal(after.fee.insuranceAtoms, 0n);
  assert.equal(after.insurance.funded, before.insurance.funded + transferred);
  assert.equal(after.destination - before.destination, transferred);
  assert.equal(before.vault - after.vault, transferred);
  await x.h.send("R03 refuse empty sweep", [sweep(keys)], [], 6009);
  assert.deepEqual(await snap(), after);
  writeFileSync(
    x.dir + "/r03-sweep.json",
    x.serialized({
      market,
      keys,
      fees,
      ledger: x.ledger,
      before,
      after,
      transferred,
    }),
  );
}
