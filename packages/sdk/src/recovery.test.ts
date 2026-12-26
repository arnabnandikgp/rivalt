import { expect, it } from "vitest";
import { AccountRole, getAddressDecoder } from "@solana/kit";
import { RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing } from "./generatedV03/index.js";
import { recoveryRegisters, withRecoveryPayment } from "./recovery.js";

const key = (n: number) => getAddressDecoder().decode(new Uint8Array(32).fill(n));
const witnesses = { marketId: 8, shards: 8, shard: 3, evidence: key(2), source: key(3),
  vault: key(4), journal: key(5) };
const ix = { programAddress: clearing, accounts: [{ address: key(1), role: AccountRole.WRITABLE }] };

it("requests all canonical recovery accounts and writes only the claimant shard", async () => {
  for (const count of [1, 2, 4, 8, 16, 32]) {
    const keys = await recoveryRegisters(8, count);
    const built = await withRecoveryPayment(ix, { ...witnesses, shards: count, shard: count - 1 });
    const suffix = built.accounts!.slice(1);
    expect(suffix.map(x => x.address)).toEqual([key(2), key(3), key(5), key(4), ...keys]);
    expect(suffix.filter(x => x.role === AccountRole.WRITABLE).map(x => x.address)).toEqual([keys.at(-1)]);
    expect(new Set(keys).size).toBe(count);
    expect(await recoveryRegisters(9, count)).not.toEqual(keys);
  }
});

it("refuses a layout the private program cannot settle", async () => {
  for (const shards of [0, 3, 33, -1, 1.5])
    await expect(recoveryRegisters(8, shards)).rejects.toThrow();
  for (const changes of [{ marketId: 2 ** 32 }, { shard: 8 }, { source: key(2) }])
    await expect(withRecoveryPayment(ix, { ...witnesses, ...changes })).rejects.toThrow();
});
