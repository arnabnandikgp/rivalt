/** Private native replay. Market creation and the complete ordered set of
 * empty registers must succeed in a single governance transaction. */
import { writeFileSync } from "node:fs";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import assert from "node:assert/strict";
import { AccountRole, getProgramDerivedAddress, type Instruction } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";

async function addresses(marketId: number, count: number) {
  const market = Buffer.alloc(4);
  market.writeUInt32LE(marketId);
  return Promise.all(Array.from({ length: count }, async (_, i) => {
    const shard = Buffer.alloc(2);
    shard.writeUInt16LE(i);
    const [address] = await getProgramDerivedAddress({
      seeds: ["recovery_shadow", market, shard],
      programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    });
    return address;
  }));
}

export const shards = process.env.RIVALT_RECOVERY_CASH === "1" ? 8 : 1;
const keys = await addresses(8, shards);
export const [register] = keys;

export async function configure(
  market: number,
  input: Parameters<typeof v.getConfigureRiskLayoutInstruction>[0],
  refuse?: (ix: Instruction, code: number) => Promise<unknown>,
) {
  const ix = v.getConfigureRiskLayoutInstruction(input);
  const rows = await addresses(market, input.shards);
  const accounts = [...ix.accounts, ...rows.map(address => ({ address, role: AccountRole.WRITABLE }))];
  if (refuse) {
    await refuse({ ...ix, accounts: accounts.slice(0, -1) }, 6027);
    if (rows.length > 1) {
      // Fail late, after creating every account except the final two.
      const swapped = [...accounts.slice(0, -2), ...accounts.slice(-2).reverse()];
      await refuse({ ...ix, accounts: swapped }, 6021);
    }
  }
  return { ...ix, accounts };
}

export async function verifyInitialization(c: SettlementHarness) {
  for (const [market, count] of [[0, 32], [8, shards]]) {
    const rows = await addresses(market, count);
    for (const [i, address] of rows.entries()) {
      const data = Buffer.alloc(120);
      data.write("RIVLREG1");
      data.writeUInt32LE(market, 8);
      data.writeUInt16LE(count, 12);
      data.writeUInt16LE(i, 14);
      data.writeBigUInt64LE(1n, 16);
      data.writeBigUInt64LE(1n, 24);
      assert.deepEqual(Buffer.from(await c.read(address)), data);
    }
  }
  await c.main.flush();
  const checks = c.main.checks.filter(t => /primary layout|exposure and risk layout|incomplete layout/.test(String(t.label)));
  const tx = checks.map(t => ({ label: String(t.label), cu: t.computeUnits, keys: t.loadedAccounts,
    bytes: t.bytes, error: t.error }));
  assert.deepEqual(tx.map(t => t.error), [
    null, { InstructionError: [0, { Custom: 6027 }] },
    ...(shards > 1 ? [{ InstructionError: [0, { Custom: 6021 }] }] : []), null,
  ]);
  writeFileSync(c.dir + "/recovery-init.json", c.serialized({ primary: 32, shards, tx }) + "\n");
}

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
