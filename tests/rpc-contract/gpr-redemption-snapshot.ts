import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, writeFileSync } from "node:fs";
import type { Address, Instruction } from "@solana/kit";
import { TOKEN_PROGRAM_ADDRESS } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import { WireRpc } from "./wire.js";

export async function captureRedemptionBook(
  dir: string,
  mint: Address,
  vault: Address,
  ledger: Address,
  generation: Address,
  registry: Address,
  instructions: Instruction[],
) {
  const rpc = new WireRpc(process.env.RIVALT_RPC_URL!);
  const opts = { encoding: "base64", commitment: "finalized" };
  const claims = instructions.map((ix) => {
    assert(
      ix.accounts &&
        ix.data &&
        ix.programAddress === v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    );
    return {
      accounts: ix.accounts.map((a) => ({ address: a.address, role: a.role })),
      data: Buffer.from(ix.data).toString("base64"),
    };
  });
  const owners = claims.map((c) => c.accounts[0].address);
  const all = await rpc.call("getProgramAccounts", [
    v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    opts,
  ]);
  const tokens = await rpc.call("getProgramAccounts", [
    TOKEN_PROGRAM_ADDRESS,
    {
      ...opts,
      filters: [{ dataSize: 165 }, { memcmp: { offset: 0, bytes: mint } }],
    },
  ]);
  const extra = [mint, ...owners];
  const { value } = await rpc.call("getMultipleAccounts", [extra, opts]);
  const accounts = [
    ...all,
    ...tokens,
    ...extra.map((pubkey, i) => ({ pubkey, account: value[i] })),
  ];
  const keys = new Set(accounts.map((row) => row.pubkey));
  assert.equal(keys.size, accounts.length);
  for (const key of [
    vault,
    ledger,
    generation,
    registry,
    ...claims.flatMap((c) => c.accounts.map((a) => a.address)),
  ])
    assert(keys.has(key));
  const folder = dir + "/native-genesis";
  mkdirSync(folder);
  const digest = createHash("sha256");
  for (const { pubkey, account } of accounts.sort((a, b) =>
    a.pubkey.localeCompare(b.pubkey),
  )) {
    assert(
      account && !account.executable && Number.isSafeInteger(account.lamports),
    );
    const data = Buffer.from(account.data[0], "base64");
    assert.equal(data.length, account.space);
    digest.update(pubkey).update(account.owner).update(data);
    // Rent epochs belong to the originating bank. The fork initializes them at genesis.
    writeFileSync(
      folder + "/" + pubkey + ".json",
      JSON.stringify({ pubkey, account: { ...account, rentEpoch: 0 } }),
    );
  }
  writeFileSync(
    dir + "/native-redemption.json",
    JSON.stringify(
      {
        mint,
        vault,
        ledger,
        generation,
        registry,
        claims,
        accounts: accounts.length,
        clearingAccounts: all.length,
        tokenAccounts: tokens.length,
        dataDigest: digest.digest("hex"),
        sourceGenesis: await rpc.call("getGenesisHash"),
      },
      null,
      2,
    ),
  );
}
