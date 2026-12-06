/** Fresh executable deployment, one upgrade and authority revocation on a private loopback bank. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import {
  address,
  getAddressEncoder,
  getProgramDerivedAddress,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Connection, Keypair } from "@solana/web3.js";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { payerKey, fixtureKey } from "./harness.js";
import {
  getInitializeProtocolInstruction,
  getProtocolDecoder,
} from "@rivalt/sdk/unified";
import { WireRpc, eventually } from "./wire.js";

const [url, directory, imagePath, programPath] = process.argv.slice(2);
assert.equal(new URL(url).hostname, "127.0.0.1");
const rpc = new WireRpc(url),
  connection = new Connection(url, "confirmed");
const payer = await payerKey(),
  program = await Keypair.fromSecretKey(
    Uint8Array.from(JSON.parse(readFileSync(programPath, "utf8"))),
  );
const image = readFileSync(imagePath),
  loader = address("BPFLoaderUpgradeab1e11111111111111111111111");
const rent = address("SysvarRent111111111111111111111111111111111"),
  clock = address("SysvarC1ock11111111111111111111111111111111"),
  system = address("11111111111111111111111111111111");
const [data] = await getProgramDerivedAddress({
  programAddress: loader,
  seeds: [getAddressEncoder().encode(program.address)],
});
const word = (v: number) => {
  const b = Buffer.alloc(4);
  b.writeUInt32LE(v);
  return b;
};
const wide = (v: number) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(BigInt(v));
  return b;
};
const ix = (keys: [Address, 0 | 1 | 2 | 3][], data: Buffer): Instruction => ({
  programAddress: loader,
  accounts: keys.map(([address, role]) => ({ address, role })),
  data,
});
const hash = (bytes: Buffer) =>
  createHash("sha256").update(bytes).digest("hex");
const account = async (key: Address) =>
  (
    await rpc.call("getAccountInfo", [
      key,
      { encoding: "base64", commitment: "confirmed" },
    ])
  ).value;
const observations: {
  stage: string;
  signature: string;
  version: number;
  cu: number;
}[] = [];
const send = async (i: Instruction[], signers: Keypair[] = []) => {
  const signed = await signCanonicalInstructions(
    connection,
    payer,
    i,
    {
      computeUnitLimit: 1400000,
      loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
    },
    signers,
  );
  return (await rpc.call("sendTransaction", [
    Buffer.from(signed.transaction.serialize()).toString("base64"),
    {
      encoding: "base64",
      skipPreflight: false,
      preflightCommitment: "confirmed",
    },
  ])) as string;
};
const landed = async (signatures: string[]) => {
  const results = await eventually(
    () =>
      rpc.call("getSignatureStatuses", [
        signatures,
        { searchTransactionHistory: true },
      ]),
    (r) =>
      r.value.every(
        (v: any) =>
          v && ["confirmed", "finalized"].includes(v.confirmationStatus),
      ),
    "loader writes",
    60000,
  );
  for (const r of results.value) assert.equal(r.err, null);
};
const record = async (
  stage: string,
  ins: Instruction[],
  signers: Keypair[] = [],
) => {
  const sig = await send(ins, signers);
  await landed([sig]);
  const r = await eventually<{
    version: number;
    meta: { err: unknown; computeUnitsConsumed: number };
  }>(
    () =>
      rpc.call("getTransaction", [
        sig,
        {
          encoding: "json",
          commitment: "confirmed",
          maxSupportedTransactionVersion: 1,
        },
      ]),
    (
      v,
    ): v is {
      version: number;
      meta: { err: unknown; computeUnitsConsumed: number };
    } => Boolean(v),
    stage,
  );
  assert.equal(r.version, 1);
  assert.equal(r.meta.err, null);
  observations.push({
    stage,
    signature: sig,
    version: r.version,
    cu: r.meta.computeUnitsConsumed,
  });
};
const create = async (k: Keypair, space: number) =>
  getCreateAccountInstruction({
    payer,
    newAccount: k,
    space: BigInt(space),
    lamports: BigInt(
      await rpc.call("getMinimumBalanceForRentExemption", [space]),
    ),
    programAddress: loader,
  });
assert.equal(await account(program.address), null);
const [protocol] = await getProgramDerivedAddress({
  programAddress: program.address,
  seeds: [Buffer.from("cfg")],
});
const governance = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
);
let initializedHash = "";
const stateHash = async () => {
  const info = await account(protocol);
  assert.equal(info.owner, program.address);
  const bytes = Buffer.from(info.data[0], "base64");
  const state = getProtocolDecoder().decode(bytes);
  assert.equal(state.version, 7);
  assert.equal(state.governance, governance.address);
  return hash(bytes);
};
for (const stage of ["deploy", "upgrade"]) {
  const buffer = await fixtureKey("schema7-loader-" + stage + program.address);
  await record(
    stage + " buffer",
    [
      await create(buffer, 37 + image.length),
      ix(
        [
          [buffer.address, 1],
          [payer.address, 0],
        ],
        word(0),
      ),
    ],
    [buffer],
  );
  // The upgradeable loader bounds its individual Write payload independently of v1 packet capacity.
  const chunk = 900;
  for (let offset = 0; offset < image.length; offset += 16 * chunk) {
    const writes: Promise<string>[] = [];
    for (
      let j = offset;
      j < Math.min(image.length, offset + 16 * chunk);
      j += chunk
    ) {
      const b = image.subarray(j, j + chunk);
      writes.push(
        send([
          ix(
            [
              [buffer.address, 1],
              [payer.address, 2],
            ],
            Buffer.concat([word(1), word(j), wide(b.length), b]),
          ),
        ]),
      );
    }
    await landed(await Promise.all(writes));
  }
  assert.equal(
    hash(
      Buffer.from((await account(buffer.address)).data[0], "base64").subarray(
        37,
      ),
    ),
    hash(image),
  );
  if (stage === "deploy") {
    await record(
      stage,
      [
        await create(program, 36),
        ix(
          [
            [payer.address, 3],
            [data, 1],
            [program.address, 1],
            [buffer.address, 1],
            [rent, 0],
            [clock, 0],
            [system, 0],
            [payer.address, 2],
          ],
          Buffer.concat([word(2), wide(image.length)]),
        ),
      ],
      [program],
    );
    const deployedAt = Buffer.from(
      (await account(data)).data[0],
      "base64",
    ).readBigUInt64LE(4);
    await eventually(
      () => rpc.call("getSlot", [{ commitment: "confirmed" }]),
      (slot) => BigInt(slot) > deployedAt,
      "deploy visibility",
    );
    await record(
      "initialize schema-7 protocol",
      [
        getTransferSolInstruction({
          source: payer,
          destination: governance.address,
          amount: 100_000_000n,
        }),
        getInitializeProtocolInstruction({ governance, protocol }),
      ],
      [governance],
    );
    initializedHash = await stateHash();
  } else {
    await record(stage, [
      ix(
        [
          [data, 1],
          [program.address, 1],
          [buffer.address, 1],
          [payer.address, 1],
          [rent, 0],
          [clock, 0],
          [payer.address, 2],
        ],
        word(3),
      ),
    ]);
  }
  assert.equal(await stateHash(), initializedHash);
  assert.equal((await account(program.address)).executable, true);
  assert.equal(
    hash(Buffer.from((await account(data)).data[0], "base64").subarray(45)),
    hash(image),
  );
}
await record("revoke", [
  ix(
    [
      [data, 1],
      [payer.address, 2],
    ],
    word(4),
  ),
]);
assert.equal(Buffer.from((await account(data)).data[0], "base64")[12], 0);
assert.equal(await stateHash(), initializedHash);
writeFileSync(
  directory + "/loader-result.json",
  JSON.stringify(
    {
      genesis: await rpc.call("getGenesisHash"),
      program: program.address,
      sha256: hash(image),
      initializedAccountSha256: initializedHash,
      observations,
    },
    null,
    2,
  ) + "\n",
);
