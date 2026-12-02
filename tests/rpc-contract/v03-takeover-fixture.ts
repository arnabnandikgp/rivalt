import { AccountRole, type Address } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import { getTransferSolInstruction } from "@solana-program/system";
import * as v from "@rivalt/sdk/v03";
import {
  isolatedPositionShard,
  riskDirectoryPath,
  riskPageAddress,
} from "@rivalt/sdk/v03-preparation";
import { clearingSchema } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { createCounterpartyFixture } from "./v03-counterparty-rpc.js";

export type MarketFixture = Awaited<
  ReturnType<typeof createCounterpartyFixture>
>;
export async function fundReceiver(
  c: SettlementHarness,
  fixture: MarketFixture,
  sourceId: number,
  owner: SettlementHarness["owner"],
  wallet: Address,
  lots: bigint,
  committed: bigint,
  stressAtoms = 2n,
) {
  const {
    domain,
    governance,
    protocol,
    payer,
    mint,
    root,
    k,
    num,
    e,
    rec,
    zero,
    read,
  } = c;
  const { id, send } = fixture;
  const { market, layout } = fixture.input(fixture.A);
  const budget = await k("exposure_cap", num(id), zero);
  const source = await root(owner.address, sourceId);
  const receiver = await root(owner.address, sourceId + 1);
  const receiverPosition = await k("iso", e(receiver), num(id), zero);
  const receiverRecord = await rec(receiverPosition);
  const capacity = await k("backstop_cap", e(receiver), num(id));
  const takeBudget = v.getExposureBudgetDecoder().decode(await read(budget));
  await send(
    "fund independent receiver source",
    [
      getTransferSolInstruction({
        source: payer,
        destination: owner.address,
        amount: 100_000_000n,
      }),
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: source,
        id: sourceId,
        mode: 0,
      }),
      getMintToInstruction({
        mint,
        token: wallet,
        mintAuthority: payer,
        amount: committed,
      }),
      c.moveDeposit(owner, wallet, source, committed),
    ],
    [owner],
  );
  await send(
    "authorize exclusive receiver capacity",
    [
      v.getConfigureExposureBudgetInstruction({
        governance,
        protocol,
        market,
        budget,
        expectedRevision: takeBudget.riskRevision,
        maximum: takeBudget.assigned + lots,
        makerStressBps: takeBudget.makerStressBps,
      }),
      v.getRegisterBackstopInstruction({
        governance,
        owner,
        protocol,
        domain,
        market,
        budget,
        source,
        margin: receiver,
        position: receiverPosition,
        capacity,
        id: sourceId + 1,
        amount: committed,
        maxAbsBase: lots,
        stressAtoms,
        cooldownSeconds: 600n,
      }),
    ],
    [governance, owner],
  );
  const dest = {
    market: id,
    side: "long" as const,
    shard: await isolatedPositionShard(
      receiverPosition,
      id,
      v.getRiskLayoutDecoder().decode(await read(layout)).shards,
      clearingSchema,
    ),
    index: 0n,
  };
  const destKey = await riskPageAddress(dest);
  if (!(await c.h.read(destKey))) {
    for (const node of await riskDirectoryPath(dest))
      if (await c.h.read(node.address)) c.dirs.add(node.address);
    await c.prepare(dest);
  }
  return {
    budget,
    receiver,
    receiverPosition,
    receiverRecord,
    capacity,
    destKey,
  };
}

export async function traderEntitlement(
  c: SettlementHarness,
  trader: MarketFixture["A"],
) {
  return c.k(
    "trader_residual",
    c.e(c.domain),
    c.e(trader.signer.address),
    c.zero,
  );
}
export async function individualClosure(
  c: SettlementHarness,
  position: Address,
  generation: bigint,
) {
  const gen = Buffer.alloc(8);
  gen.writeBigUInt64LE(generation);
  return c.k("individual_close", c.e(position), gen);
}

export function takeoverPages(settlement: Address, pages: Address[]) {
  return [settlement, ...new Set(pages)].map((address) => ({
    address,
    role: AccountRole.WRITABLE,
  }));
}
