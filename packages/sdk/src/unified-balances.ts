/** Effective schema-7 entitlements at a single bank. Use the full four-counter namespace per market. */
import type { FeeCounter, FeeLane } from "./generatedUnified/index.js";
export function effectiveMarketFees(
  posted: FeeLane,
  counters: readonly FeeCounter[],
) {
  if (
    posted.version !== 7 ||
    posted.shard !== 0 ||
    posted.insuranceCarry >= 4 ||
    counters.length !== 4 ||
    counters.some(
      (c, i) => c.version !== 7 || c.market !== posted.market || c.shard !== i,
    )
  )
    throw Error("Incomplete market fee namespace");
  const pending = counters.reduce((sum, c) => sum + c.pendingAtoms, 0n);
  const numerator = pending + BigInt(posted.insuranceCarry);
  const insurance = numerator / 4n;
  return {
    pending,
    protocolAtoms: posted.protocolAtoms + pending - insurance,
    insuranceAtoms: posted.insuranceAtoms + insurance,
    insuranceCarry: Number(numerator % 4n),
  };
}

import {
  getProgramDerivedAddress,
  getU16Encoder,
  getU32Encoder,
  type Address,
  type ReadonlyUint8Array,
} from "@solana/kit";
import { getTokenDecoder, TOKEN_PROGRAM_ADDRESS } from "@solana-program/token";
import * as u from "./generatedUnified/index.js";
import { readCoherentAccounts } from "./coherent-accounts.js";
import { marketFeeCounters } from "./unified-execution.js";
import { fromBase64, type UserRpc } from "./wallet-client.js";

/** Read-only custody report for the integrated deployment. Listing the next market concurrently invalidates the snapshot. */
export async function readUnifiedCustody(
  rpc: Pick<UserRpc, "call">,
  domainId = 0,
  minimumSlot = 0n,
) {
  const programAddress = u.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
  const pda = async (...seeds: (string | ReadonlyUint8Array)[]) =>
    (await getProgramDerivedAddress({ programAddress, seeds }))[0];
  const shard = getU16Encoder().encode(0),
    domainBytes = getU16Encoder().encode(domainId);
  const domain = await pda("domain", domainBytes),
    ledger = await pda("cash", domainBytes, shard);
  const data = (entry: any, owner: Address, disc?: ReadonlyUint8Array) => {
    if (
      !entry ||
      entry.owner !== owner ||
      entry.executable ||
      entry.data[1] !== "base64"
    )
      throw Error("Unexpected custody account");
    const b = fromBase64(entry.data[0]);
    if (disc && !disc.every((v, i) => v === b[i]))
      throw Error("Unexpected custody discriminator");
    return b;
  };
  const first = await readCoherentAccounts(
    rpc,
    [domain],
    "finalized",
    minimumSlot,
  );
  const config = u
    .getDomainDecoder()
    .decode(data(first.value[0], programAddress, u.DOMAIN_DISCRIMINATOR));
  if (config.version !== 7 || config.id !== domainId)
    throw Error("Unexpected custody domain");
  const markets = await Promise.all(
    Array.from({ length: config.nextMarket }, async (_, id) => {
      const index = getU32Encoder().encode(id),
        market = await pda("market", index);
      return {
        id,
        market,
        state: await pda("mstate", index),
        posted: await pda("fee", index, shard),
        counters: await marketFeeCounters(market),
      };
    }),
  );
  const keys = [
    domain,
    ledger,
    config.vault,
    ...markets.flatMap((m) => [m.market, m.state, m.posted, ...m.counters]),
  ];
  const bank = await readCoherentAccounts(
    rpc,
    keys,
    "finalized",
    BigInt(first.context.slot),
  );
  const entries = new Map(keys.map((k, i) => [k, bank.value[i]]));
  const read = (key: Address, disc: ReadonlyUint8Array) =>
    data(entries.get(key), programAddress, disc);
  const live = u
    .getDomainDecoder()
    .decode(read(domain, u.DOMAIN_DISCRIMINATOR));
  if (
    live.nextMarket !== markets.length ||
    live.vault !== config.vault ||
    live.mint !== config.mint
  )
    throw Error("Custody directory changed during discovery");
  const posted = u
    .getCashLedgerDecoder()
    .decode(read(ledger, u.CASH_LEDGER_DISCRIMINATOR));
  if (posted.version !== 7 || posted.domain !== domain || posted.shard !== 0)
    throw Error("Unexpected funds ledger");
  let pending = 0n,
    earned = 0n;
  const rows = markets.map((m) => {
    const market = u
      .getMarketDecoder()
      .decode(read(m.market, u.MARKET_DISCRIMINATOR));
    const state = u
      .getMarketStateDecoder()
      .decode(read(m.state, u.MARKET_STATE_DISCRIMINATOR));
    if (
      market.version !== 7 ||
      state.version !== 7 ||
      market.domain !== domain ||
      market.id !== m.id ||
      state.market !== m.market
    )
      throw Error("Unexpected market binding");
    const counter = m.counters.map((key, i) => {
      if (entries.get(key))
        return u
          .getFeeCounterDecoder()
          .decode(read(key, u.FEE_COUNTER_DISCRIMINATOR));
      // Pending markets can be only partially initialized. An active market requires every PDA.
      if (state.status >= 2) throw Error("Missing live fee counter");
      return {
        version: 7,
        shard: i,
        market: m.market,
        pendingAtoms: 0n,
        pendingFills: 0n,
        bump: 0,
        discriminator: u.FEE_COUNTER_DISCRIMINATOR,
      };
    });
    const fee = entries.get(m.posted)
      ? u.getFeeLaneDecoder().decode(read(m.posted, u.FEE_LANE_DISCRIMINATOR))
      : undefined;
    if (!fee) {
      if (state.status >= 2 || counter.some((c) => c.pendingAtoms !== 0n))
        throw Error("Missing market fee account");
      return {
        id: m.id,
        pending: 0n,
        insuranceAtoms: 0n,
        protocolAtoms: 0n,
        insuranceCarry: 0,
      };
    }
    if (fee.market !== m.market) throw Error("Unexpected fee market");
    const row = effectiveMarketFees(fee, counter);
    pending += row.pending;
    earned += fee.protocolAtoms + fee.insuranceAtoms;
    return { id: m.id, ...row };
  });
  const physical = getTokenDecoder().decode(
    data(entries.get(config.vault), TOKEN_PROGRAM_ADDRESS),
  );
  const allocation =
    posted.activeAtoms + posted.settlementAtoms + posted.feeAtoms;
  if (
    physical.mint !== config.mint ||
    physical.owner !== (await pda("vault_auth", domainBytes, shard)) ||
    physical.amount < allocation ||
    earned !== posted.feeAtoms ||
    pending > posted.activeAtoms
  )
    throw Error("Unbacked custody allocation");
  return {
    slot: BigInt(bank.context.slot),
    domain,
    physical: physical.amount,
    active: posted.activeAtoms - pending,
    settlement: posted.settlementAtoms,
    fees: earned + pending,
    pending,
    surplus: physical.amount - allocation,
    markets: rows,
  };
}
