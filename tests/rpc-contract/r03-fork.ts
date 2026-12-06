/** Adapt only the fee-account namespace of the archived R02 funded snapshot. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  lamports,
  type Address,
} from "@solana/kit";
import type { LiteSVM } from "litesvm";
import * as v from "@rivalt/sdk/v03";

export async function forkAccounting(
  svm: LiteSVM,
  keys: { address: Address; role: number }[],
  financial: Address,
) {
  const enc = getAddressEncoder();
  const market = keys[3].address,
    fee = keys[8].address,
    ledger = keys[9].address;
  const shard = enc.encode(financial)[0] % 4;
  const [address, bump] = await getProgramDerivedAddress({
    programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    seeds: [Buffer.from("r03_fee"), enc.encode(market), Uint8Array.of(shard)],
  });
  const data = Buffer.alloc(59);
  createHash("sha256")
    .update("account:LocalAccrual")
    .digest()
    .copy(data, 0, 0, 8);
  data.set([6, bump, shard], 8);
  data.set(enc.encode(market), 11);
  svm.setAccount({
    address,
    programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    lamports: lamports(2000000n),
    data,
    space: 59n,
    executable: false,
  });
  const raw = (k: Address) => {
    const a = svm.getAccount(k);
    assert(a.exists);
    return Buffer.from(a.data);
  };
  const rawCash = raw(ledger),
    rawFees = raw(fee);
  return {
    keys: [...keys.slice(0, 8), { address, role: 1 }, ...keys.slice(10)],
    economicBytes(k: Address) {
      assert.deepEqual(raw(ledger), rawCash);
      assert.deepEqual(raw(fee), rawFees);
      const p = raw(address);
      const pending = p.readBigUInt64LE(43),
        fills = p.readBigUInt64LE(51);
      assert.deepEqual(p.subarray(0, 43), data.subarray(0, 43));
      // The archived order charges exactly one atom, including all admitted reductions/reversals.
      assert.equal(pending, fills);
      if (k === ledger) {
        const l = v.getCashLedgerDecoder().decode(rawCash);
        return Buffer.from(
          v
            .getCashLedgerEncoder()
            .encode({
              ...l,
              activeAtoms: l.activeAtoms - pending,
              feeAtoms: l.feeAtoms + pending,
              sequence: l.sequence + fills,
            }),
        );
      }
      if (k === fee) {
        const l = v.getFeeLaneDecoder().decode(rawFees);
        const n = BigInt(l.insuranceCarry) + pending,
          insurance = n / 4n;
        return Buffer.from(
          v
            .getFeeLaneEncoder()
            .encode({
              ...l,
              protocolAtoms: l.protocolAtoms + pending - insurance,
              insuranceAtoms: l.insuranceAtoms + insurance,
              insuranceCarry: Number(n % 4n),
              sequence: l.sequence + fills,
            }),
        );
      }
      return raw(k);
    },
  };
}
