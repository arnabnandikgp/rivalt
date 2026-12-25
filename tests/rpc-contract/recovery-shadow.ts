/** Private clearing replay only. The release SDK does not create these registers. */
import assert from "node:assert/strict";
import { mkdirSync, writeFileSync } from "node:fs";
import { AccountRole, getProgramDerivedAddress, type Instruction } from "@solana/kit";
import { RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing } from "@rivalt/sdk/v03";

const market = Buffer.alloc(4);
market.writeUInt32LE(8);
export const shards = process.env.RIVALT_RECOVERY_CASH === "1" ? 8 : 1;
const keys = await Promise.all(Array.from({ length: shards }, async (_, i) => {
  const shard = Buffer.alloc(2);
  shard.writeUInt16LE(i);
  const [address] = await getProgramDerivedAddress({
    seeds: ["recovery_shadow", market, shard],
    programAddress: clearing,
  });
  return address;
}));
export const [register] = keys;

export function includeRegister(ix: Instruction, ...indices: number[]): Instruction {
  if (indices.length === 0) {
    assert.equal(shards, 1);
    indices = [0];
  }
  const extra = [...new Set(indices)].map((i) => {
    assert(keys[i]);
    return { address: keys[i], role: AccountRole.WRITABLE };
  });
  return { ...ix, accounts: [...(ix.accounts ?? []), ...extra] };
}

if (process.argv[2] === "shadow-genesis") {
  const dir = process.env.RIVALT_RUN_DIR + "/recovery-genesis";
  mkdirSync(dir);
  for (const [i, pubkey] of keys.entries()) {
    const data = Buffer.alloc(120);
    data.write("RIVLREG1");
    market.copy(data, 8);
    data.writeUInt16LE(shards, 12);
    data.writeUInt16LE(i, 14);
    data.writeBigUInt64LE(1n, 16);
    data.writeBigUInt64LE(1n, 24);
    writeFileSync(dir + "/" + pubkey + ".json", JSON.stringify({
      pubkey,
      account: {
        owner: clearing, lamports: 20_000_000, executable: false, rentEpoch: 0,
        data: [data.toString("base64"), "base64"], space: data.length,
      },
    }));
  }
}
