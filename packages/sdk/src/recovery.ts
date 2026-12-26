/** Private local-recovery profile. The chain authenticates the whole shard
 * set and the beneficiary. Supplying these accounts never clears a hold. */
import { AccountRole, getProgramDerivedAddress, type Address, type Instruction } from "@solana/kit";
import { RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing } from "./generatedV03/index.js";

export async function recoveryRegisters(market: number, count: number) {
  if (!Number.isSafeInteger(market) || market < 0 || market > 0xffffffff ||
    !Number.isSafeInteger(count) || ![1, 2, 4, 8, 16, 32].includes(count))
    throw new RangeError("Invalid recovery layout");
  const mid = new Uint8Array(4);
  new DataView(mid.buffer).setUint32(0, market, true);
  return Promise.all(Array.from({ length: count }, async (_, i) => {
    const [address] = await getProgramDerivedAddress({
      seeds: ["recovery_shadow", mid, Uint8Array.of(i, 0)], programAddress: clearing,
    });
    return address;
  }));
}

export type RecoveryWitnesses = {
  marketId: number;
  shards: number;
  shard: number;
  evidence: Address;
  source: Address;
  journal: Address;
  vault: Address;
};

export async function withRecoveryPayment(ix: Instruction, w: RecoveryWitnesses): Promise<Instruction> {
  const keys = await recoveryRegisters(w.marketId, w.shards);
  if (ix.programAddress !== clearing || !Number.isSafeInteger(w.shard) || !keys[w.shard])
    throw new RangeError("Invalid recovery payment");
  const extra = [w.evidence, w.source, w.journal, w.vault, ...keys].map(address => ({
    address, role: address === keys[w.shard] ? AccountRole.WRITABLE : AccountRole.READONLY,
  }));
  const accounts = [...(ix.accounts ?? []), ...extra];
  if (new Set(accounts.map(a => a.address)).size !== accounts.length)
    throw new RangeError("Duplicate recovery account");
  return { ...ix, accounts };
}
