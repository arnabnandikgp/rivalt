import { expect, it } from "vitest";
import { AccountRole, getAddressDecoder } from "@solana/kit";
import { RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing } from "./generatedV03/index.js";
import { recoveryRegisters, withRecoveryPayment } from "./recovery.js";

const key = (n: number) => getAddressDecoder().decode(new Uint8Array(32).fill(n));
const witnesses = { marketId: 8, shards: 8, shard: 3, evidence: key(2), source: key(3),
  vault: key(4), journal: key(5) };
const ix = { programAddress: clearing, accounts: [{ address: key(1), role: AccountRole.WRITABLE }] };

// Fixed with the Solana CLI using the program ID and seeds from shadow::initialize.
// solana find-program-derived-address <clearing> string:recovery_shadow u32le:8 u16le:<shard>
const market8 = [
  "Fp2A5wUhzSRKCKEAfAwo63SDf2fFnAPN3SxUtAUQ5JYA",
  "6q3AXSZoBgnpZnisnZXThWgUdnG8HHdLnB4a8ekrtzxr",
  "4WNW81H9PZ8ivLrFGZmDeSV3o2VekNY4eBZszM4f12ez",
  "Aqacf86xZACSUZtkQgoGcETatFxzttevZMDj9XoJwpAZ",
  "FMukRYvjuStRS2bXTZnadUs7BphNCaMuSuJg7Ugyze1F",
  "8dPRxFSYrE8jCZhV5VrA4o6FzsTEttpftFSsovDEHCnt",
  "RUvdiVmG1V3skRbTS8C98QVVtW2Fnd1wicrCjS6Xah7",
  "24KdhRYpcuKY19De7BChHWvFUpqTkNRm5rkQRczqNZEJ",
  "AnDwBrQZpZeAU8euZT3BbheEPjysC3WWF7ohgpQWstw2",
  "DwKsQUhsC8op8x5nqWdBNTCJuviqTtfxGXcswEa3FdKH",
  "AeDgX7PqazpB2GcSNRpnnuuvQxdFMYgwXaUHyFNK7kcW",
  "2fBu4PZoX7TkhZSts637QuvVi2yftmHLMvon8ghd34u8",
  "21udMw3et1PYxnGqggBsHWBFBx1DCVL1WuBewyuSBeo6",
  "Df2ct4cihHWqJdaB89Rassd4eKnRnv8S7NH5LYQKw9Du",
  "7FkbntBxskELhVTj85vw3Fc4dj2eoNR8aDbWMGYqNf4i",
  "CGnxVSLY1nA5pGxXLwTvAmi7T9wpVHPvkMrWtzTMYPAc",
  "F3TLMLNKeAJZuvKAoEbE2KhnYTdWvoWE1FneghNvwvqC",
  "Fsz6T6sZo1VwGTXetaioyFWWBgLR2xDnyXuMRAGrTUgq",
  "52v9Hh6RVPbxC6krRo6WR8m9B5MToTaAA8dP1kfB66sS",
  "79m427AoCxSaCMkSCRTZRG3bpdUj2zokesZfUFwgTPw1",
  "uhEbMHzUdru9PFhBXhhnkaVhSzaMcbV8ngzUgQFehcf",
  "GC7WHRic9ZGVgHiNYmgpBDtWMy28MT6Dwa69c3jEJkeS",
  "2Vt5U26YR5pFWVMfH4dfM7psxmgzCLxb2VvBGAxXq7PY",
  "2A4KmUgXtSAJcMzWNQznjQycWvcWCEGRVbmZNb1N6P8v",
  "D7uBKQdKSC6VBctVTr2YxZkHoMQQ67ekV4HQdqFsSGvC",
  "Ur5ZfyhwiDv6RSfb27ehZxfZSfCgEwQ4FwXMY1nyzLe",
  "D2RVUVdEMXkxTbVh3HxNk2Hsme7NdWfhk5m7xWvVwfDW",
  "BSzPNVsa15Rk2DmnZwkPwxG3rSUmQgMpHUJfJNqKpxn8",
  "4UNysSAsWjSn3mPTesw6kUj6YtsXXv2xPJwNNGJykHWe",
  "HLAohJ7KX9GDNMwiaW1tfYPYGaPpwQBepQhcK4vbY3Ai",
  "7GqqWPaJP39JLtt6tZRDoZMc52hK7upUoP8Q73cVDwRe",
  "EVXC5dH651EvdUEy6HCyfG4abFf3KU7gZv86g6k2XeLn"
] as const;

it("requests all canonical recovery accounts and writes only the claimant shard", async () => {
  for (const count of [1, 2, 4, 8, 16, 32]) {
    const expected = market8.slice(0, count);
    expect(await recoveryRegisters(8, count)).toEqual(expected);
    expect(await recoveryRegisters(9, count)).not.toEqual(expected);
    for (let shard = 0; shard < count; shard++) {
      const built = await withRecoveryPayment(ix, { ...witnesses, shards: count, shard });
      expect(built.accounts).toEqual([
        ...ix.accounts,
        ...[key(2), key(3), key(5), key(4)].map(address => ({ address, role: AccountRole.READONLY })),
        ...expected.map((address, i) => ({
          address, role: i === shard ? AccountRole.WRITABLE : AccountRole.READONLY,
        })),
      ]);
    }
  }
});

it("refuses a layout the private program cannot settle", async () => {
  for (const shards of [0, 3, 33, -1, 1.5])
    await expect(recoveryRegisters(8, shards)).rejects.toThrow();
  for (const changes of [{ marketId: 2 ** 32 }, { shard: 8 }, { source: key(2) }])
    await expect(withRecoveryPayment(ix, { ...witnesses, ...changes })).rejects.toThrow();
});
