// Load local SBF fixtures at genesis so deployment tooling cannot emit another wire format.
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { address, getAddressEncoder, getProgramDerivedAddress } from "@solana/kit";

const dir = process.env.RIVALT_RUN_DIR!;
const loader = address("BPFLoaderUpgradeab1e11111111111111111111111");
const keys = getAddressEncoder();
const payer = address(process.env.RIVALT_FIXTURE_UPGRADE_AUTHORITY!);
const authority = keys.encode(payer);
const enabled = (flag: string) => process.env["RIVALT_V03_" + flag] === "1";
const programs = [
  { id: "CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p", elf: "RIVALT_V03_ELF" },
];
if (["MAKERS", "LANES", "FILLS", "BACKSTOP_CAPITAL"].some(enabled)) {
  programs.push(
    { id: "HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU", elf: "RIVALT_MAKER_A_ELF" },
    { id: "HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe", elf: "RIVALT_MAKER_B_ELF" },
  );
}
if (["ORACLE", "FILLS", "BACKSTOP_CAPITAL"].some(enabled)) {
  programs.push({ id: "AWqbTy4VD8rjA7YbinnbfxhcnvfrnmuscG1pNixtpUwJ", elf: "RIVALT_V03_ORACLE_ELF" });
}

function account(data: Buffer, executable: boolean, owner: string = loader, balance = (128 + data.length) * 6960) {
  return {
    lamports: balance,
    owner,
    executable,
    rentEpoch: 0,
    data: data.toString("base64"),
  };
}
// Match the earlier Surfpool fixture endowment, credited directly in genesis.
const accounts: Record<string, ReturnType<typeof account>> = {
  [payer]: account(Buffer.alloc(0), false, "11111111111111111111111111111111", 10_000_000_000_000),
};
for (const { id, elf } of programs) {
  const path = process.env[elf];
  if (!path) throw Error("Missing local SBF fixture " + elf);
  const [programData] = await getProgramDerivedAddress({
    programAddress: loader,
    seeds: [keys.encode(address(id))],
  });
  const program = Buffer.alloc(36);
  program.writeUInt32LE(2); // UpgradeableLoaderState::Program.
  program.set(keys.encode(programData), 4);
  const header = Buffer.alloc(45);
  header.writeUInt32LE(3); // ProgramData with deployment slot zero.
  header[12] = 1;
  header.set(authority, 13);
  accounts[id] = account(program, true);
  accounts[programData] = account(Buffer.concat([header, readFileSync(path)]), false);
}
writeFileSync(join(dir, "program-snapshot.json"), JSON.stringify(accounts));
