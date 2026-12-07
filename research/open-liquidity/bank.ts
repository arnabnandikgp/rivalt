import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { appendFileSync, readFileSync } from "node:fs";
import {
  address,
  getAddressEncoder,
  getProgramDerivedAddress,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Connection, Keypair } from "@solana/web3.js";
import { getCreateAccountInstruction } from "@solana-program/system";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { fixtureKey, payerKey } from "../../tests/rpc-contract/harness.js";
import { WireRpc, eventually } from "../../tests/rpc-contract/wire.js";

const endpoint = "http://127.0.0.1:18121";
export const rpc = new WireRpc(endpoint),
  connection = new Connection(endpoint, "confirmed");
export const payer = await payerKey(),
  operator = await fixtureKey("open-liquidity-sponsor");
export const program = (await fixtureKey("open-liquidity-controller")).address;
export const directory = process.env.PL_RUN!;
assert(directory?.startsWith(".local/"));
export const pub = (s: Address) => Buffer.from(getAddressEncoder().encode(s));
export const hash = (b: Uint8Array) =>
  createHash("sha256").update(b).digest("hex");
export const u64 = (v: bigint) => {
  const a = Buffer.alloc(8);
  a.writeBigUInt64LE(v);
  return a;
};
export const u32 = (v: number) => {
  const a = Buffer.alloc(4);
  a.writeUInt32LE(v);
  return a;
};
export const account = async (key: Address) =>
  (
    await rpc.call("getAccountInfo", [
      key,
      { encoding: "base64", commitment: "confirmed" },
    ])
  ).value;
export const bytes = async (key: Address) => {
  const a = await account(key);
  assert(a, key);
  return Buffer.from(a.data[0], "base64");
};
export const ix = (
  programAddress: Address,
  keys: [Address, number][],
  data: Buffer,
): Instruction =>
  ({
    programAddress,
    accounts: keys.map(([address, role]) => ({ address, role })),
    data,
  }) as Instruction;
export const rent = async (size: number) =>
  BigInt(await rpc.call("getMinimumBalanceForRentExemption", [size]));
export async function submit(
  label: string,
  ins: Instruction[],
  signers: Keypair[] = [],
  error?: string | number,
  beforeLanding?: () => Promise<void>,
  feePayer: Keypair = payer,
) {
  const { transaction } = await signCanonicalInstructions(
    connection,
    feePayer,
    ins,
    {
      computeUnitLimit: 1400000,
      loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
      heapSize: 256 * 1024,
    },
    signers.filter((s) => s.address !== feePayer.address),
  );
  const wire = transaction.serialize();
  if (beforeLanding) await beforeLanding();
  const sig = await rpc.call("sendTransaction", [
    Buffer.from(wire).toString("base64"),
    { encoding: "base64", skipPreflight: true, maxRetries: 3 },
  ]);
  type Receipt = {
    slot: number;
    version: number;
    meta: {
      computeUnitsConsumed: number;
      loadedAccountsDataSize?: number;
      logMessages?: string[];
      err: { InstructionError?: [number, unknown] } | null;
    };
  };
  const result = await eventually<Receipt>(
    () =>
      rpc.call("getTransaction", [
        sig,
        {
          encoding: "json",
          commitment: "confirmed",
          maxSupportedTransactionVersion: 1,
        },
      ]),
    Boolean,
    label,
    60000,
  );
  const m = result.meta;
  const keys = transaction.message.staticAccountKeys;
  const logs = m.logMessages ?? [];
  const row = {
    label,
    scenario: process.env.PL_REGISTRY_ID ?? null,
    sig,
    slot: result.slot,
    version: result.version,
    bytes: wire.length,
    cu: m.computeUnitsConsumed,
    loaded: m.loadedAccountsDataSize ?? null,
    keys: keys.map(String),
    writable: keys
      .filter((_, i) => transaction.message.isAccountWritable(i))
      .map(String),
    depth: Math.max(
      0,
      ...logs.flatMap((l: string) =>
        [...l.matchAll(/invoke \[(\d+)\]/g)].map((x) => Number(x[1])),
      ),
    ),
    err: m.err,
  };
  appendFileSync(directory + "/observations.jsonl", JSON.stringify(row) + "\n");
  appendFileSync(
    directory + "/confirmed.jsonl",
    JSON.stringify({
      row,
      wire: Buffer.from(wire).toString("base64"),
      meta: m,
      slot: result.slot,
    }) + "\n",
  );
  assert.equal(result.version, 1);
  if (error === undefined)
    assert.equal(
      m.err,
      null,
      label + " " + JSON.stringify(m.err) + " " + logs.slice(-14).join("\n"),
    );
  else
    assert.deepEqual(
      m.err?.InstructionError?.[1],
      typeof error === "number" ? { Custom: error } : error,
      label + " " + JSON.stringify(m.err) + " " + logs.slice(-5).join("\n"),
    );
  return row;
}
export async function deploy(path: string, role = "controller") {
  const elf = readFileSync(path),
    kp = await fixtureKey("open-liquidity-" + role);
  const program = kp.address;
  const loader = address("BPFLoaderUpgradeab1e11111111111111111111111");
  const [pd] = await getProgramDerivedAddress({
    programAddress: loader,
    seeds: [pub(program)],
  });
  if (await account(program)) {
    assert.equal(hash((await bytes(pd)).subarray(45)), hash(elf));
    return;
  }
  const buffer = await fixtureKey("open-liquidity-buffer-" + role);
  const create = async (k: Keypair, size: number) =>
    getCreateAccountInstruction({
      payer,
      newAccount: k,
      lamports: await rent(size),
      space: BigInt(size),
      programAddress: loader,
    });
  await submit(
    role + " buffer",
    [
      await create(buffer, 37 + elf.length),
      ix(
        loader,
        [
          [buffer.address, 1],
          [payer.address, 0],
        ],
        u32(0),
      ),
    ],
    [buffer],
  );
  for (let j = 0; j < elf.length; j += 900 * 8) {
    const writes = [];
    for (let i = j; i < Math.min(j + 900 * 8, elf.length); i += 900) {
      const part = elf.subarray(i, i + 900);
      writes.push(
        submit(role + " code " + i, [
          ix(
            loader,
            [
              [buffer.address, 1],
              [payer.address, 2],
            ],
            Buffer.concat([u32(1), u32(i), u64(BigInt(part.length)), part]),
          ),
        ]),
      );
    }
    await Promise.all(writes);
  }
  assert.equal(hash((await bytes(buffer.address)).subarray(37)), hash(elf));
  await submit(
    "deploy independent " + role,
    [
      await create(kp, 36),
      ix(
        loader,
        [
          [payer.address, 3],
          [pd, 1],
          [program, 1],
          [buffer.address, 1],
          [address("SysvarRent111111111111111111111111111111111"), 0],
          [address("SysvarC1ock11111111111111111111111111111111"), 0],
          [address("11111111111111111111111111111111"), 0],
          [payer.address, 2],
        ],
        Buffer.concat([u32(2), u64(BigInt(elf.length))]),
      ),
    ],
    [kp],
  );
  assert.equal(hash((await bytes(pd)).subarray(45)), hash(elf));
}
