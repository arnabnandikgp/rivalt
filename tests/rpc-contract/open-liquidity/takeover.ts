// Real independently capitalized backstop on the private demo market.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync, renameSync } from "node:fs";
import type { Address } from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import {
  getMintToInstruction,
  getCreateAssociatedTokenIdempotentInstruction,
} from "@solana-program/token";
import { getTransferSolInstruction } from "@solana-program/system";
import * as c from "@rivalt/sdk/unified";
import { riskPageAddress } from "@rivalt/sdk";
import {
  account,
  key,
  shard,
  walletAccount,
} from "../../../packages/local-demo/src/chain.js";
import { fixtureKey } from "../harness.js";
import { bytes, payer, submit, u32, u64, directory } from "./bank.js";
import { venue, market } from "./market.js";

export async function distressPrice(atoms: number) {
  writeFileSync(directory + "/btc-mark.tmp", String(atoms));
  renameSync(directory + "/btc-mark.tmp", directory + "/btc-mark");
  const deadline = Date.now() + 40000;
  while (Date.now() < deadline) {
    if (
      c.getMarketRiskEntryDecoder().decode(await bytes(market.risk)).price ===
      BigInt(Math.round(atoms * 1_000_000))
    )
      return;
    await new Promise((r) => setTimeout(r, 200));
  }
  throw Error("Authenticated mark did not reach fixture price");
}
export async function take(
  target: {
    margin: Address;
    position: Address;
    record: Address;
    owner: Address;
    lane?: Address;
  },
  caseId: number,
  mark: number,
) {
  const operator = await fixtureKey("OL backstop " + caseId);
  const governance = await Keypair.fromSeed(
    createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
  );
  const protocol = await account("cfg");
  const wallet = await walletAccount(operator.address, venue.mint);
  const source = await account("margin", key(operator.address), u32(0)),
    receiver = await account("margin", key(operator.address), u32(1));
  const receiverPosition = await account(
    "iso",
    key(receiver),
    u32(market.id),
    shard,
  );
  const receiverRecord = await account("exec", key(receiverPosition));
  const capacity = await account("backstop_cap", key(receiver), u32(market.id));
  const residual = await account(
    "trader_residual",
    key(venue.domain),
    key(target.owner),
    shard,
  );
  const snapshot = async () =>
    c.getMarketRiskEntryDecoder().decode(await bytes(market.risk));
  const ip = (a: Address) =>
    bytes(a).then((b) => c.getIsolatedDecoder().decode(b));
  const rec = (a: Address) =>
    bytes(a).then((b) => c.getExecutionRecordDecoder().decode(b));
  const start = await ip(target.position),
    q = start.core.q;
  const lots = q > 0n ? q : -q;
  const funded = 50n * lots;
  const cap = c.getExposureBudgetDecoder().decode(await bytes(market.budget));
  const shared = {
    ...venue,
    ...market,
    governance,
    protocol,
    payer,
    owner: operator,
    receiver,
    receiverPosition,
    receiverRecord,
    capacity,
  };
  await submit(
    "fund independent backstop for " + caseId,
    [
      getTransferSolInstruction({
        source: payer,
        destination: operator.address,
        amount: 100_000_000n,
      }),
      getCreateAssociatedTokenIdempotentInstruction({
        payer,
        owner: operator.address,
        mint: venue.mint,
        ata: wallet,
      }),
      getMintToInstruction({
        mint: venue.mint,
        token: wallet,
        mintAuthority: payer,
        amount: funded,
      }),
      c.getCreateMarginInstruction({
        ...shared,
        margin: source,
        id: 0,
        mode: 0,
      }),
      c.getDepositInstruction({
        ...shared,
        margin: source,
        wallet,
        amount: funded,
      }),
    ],
    [operator],
  );
  await submit(
    "commit backstop capacity for " + caseId,
    [
      c.getConfigureExposureBudgetInstruction({
        ...shared,
        maximum: cap.maximum + lots,
        expectedRevision: cap.riskRevision,
        makerStressBps: cap.makerStressBps,
      }),
      c.getRegisterBackstopInstruction({
        ...shared,
        source,
        margin: receiver,
        position: receiverPosition,
        id: 1,
        amount: funded,
        maxAbsBase: lots,
        stressAtoms: 0n,
        cooldownSeconds: 600n,
      }),
      c.getPreparePositionRecordInstruction({
        ...shared,
        margin: receiver,
        position: receiverPosition,
        record: receiverRecord,
      }),
      c.getPrepareTraderResidualInstruction({
        ...shared,
        margin: target.margin,
        residual,
      }),
    ],
    [operator, governance],
  );
  try {
    await distressPrice(mark);
    const old = await rec(target.record),
      r = await snapshot();
    const fields = {
      ...shared,
      ...target,
      residual,
      closure: await account(
        "individual_close",
        key(target.position),
        u64(start.core.generation),
      ),
      guard: {
        generation: start.core.generation,
        traderSequence: old.sequence,
        receiverSequence: (await rec(receiverRecord)).sequence,
        policyRevision: r.riskPolicyVersion,
      },
    };
    const side = q > 0n ? ("long" as const) : ("short" as const);
    const pg = (index: bigint) =>
      riskPageAddress({ market: market.id, shard: old.shard, side, index });
    const witnesses = [
      ...new Set([market.settlement, await pg(old.pageId), await pg(0n)]),
    ];
    const take = target.lane
      ? c.getLiquidateCommittedLaneInstruction(fields)
      : c.getLiquidateIsolatedInstruction(fields);
    await submit(
      "forced takeover of " +
        (target.lane ? "liquidity" : "trading") +
        " vault",
      [
        {
          ...take,
          accounts: [
            ...take.accounts,
            ...(target.lane
              ? [{ address: target.lane, role: 0 as const }]
              : []),
            ...witnesses.map((address) => ({ address, role: 1 as const })),
          ],
        },
      ],
    );
    assert.equal((await ip(target.position)).core.q, 0n);
    assert.equal((await ip(receiverPosition)).core.q, q);
    assert.equal((await rec(target.record)).indexed, 0);
    assert.equal((await rec(receiverRecord)).indexed, 1);
  } finally {
    await distressPrice(100);
  }
}
