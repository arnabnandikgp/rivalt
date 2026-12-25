/** Private R05 replay only. No release SDK or active market initializes this account. */
import { mkdirSync, writeFileSync } from "node:fs";
import { AccountRole, getProgramDerivedAddress, type Instruction } from "@solana/kit";
import { RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing } from "@rivalt/sdk/v03";

const market = Buffer.alloc(4);
market.writeUInt32LE(8);
export const [register] = await getProgramDerivedAddress({
  seeds: ["recovery_shadow", market, Buffer.alloc(2)],
  programAddress: clearing,
});

export function includeRegister(ix: Instruction): Instruction {
  return {
    ...ix,
    accounts: [...(ix.accounts ?? []), { address: register, role: AccountRole.WRITABLE }],
  };
}

if (process.argv[2] === "shadow-genesis") {
  const data = Buffer.alloc(120);
  data.write("RIVLREG1");
  market.copy(data, 8);
  data.writeUInt16LE(1, 12);
  data.writeBigUInt64LE(1n, 16);
  data.writeBigUInt64LE(1n, 24);
  const dir = process.env.RIVALT_RUN_DIR + "/recovery-genesis";
  mkdirSync(dir);
  writeFileSync(dir + "/" + register + ".json", JSON.stringify({
    pubkey: register,
    account: {
      owner: clearing, lamports: 20_000_000, executable: false, rentEpoch: 0,
      data: [data.toString("base64"), "base64"], space: data.length,
    },
  }));
}
