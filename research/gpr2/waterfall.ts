/** Signed, isolated insurance + historical release cases. Run from research/gpr2. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { WireRpc, eventually } from "../../tests/rpc-contract/wire.js";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import {
  getAddressEncoder,
  getBase58Decoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { TOKEN_PROGRAM_ADDRESS as token } from "@solana-program/token";
import { signCanonicalInstructions } from "../../packages/sdk/src/canonical-transport.js";
import { svmInstructionError } from "../../tests/rpc-contract/instruction-errors.js";
const elf = "extension/target/deploy/rivalt_gpr2_extension.so";
const hash = (x: string) =>
  createHash("sha256")
    .update("local gpr extension " + x)
    .digest();
const id = (x: string) => getBase58Decoder().decode(hash(x)) as Address;
const bytes = (x: Address) => Buffer.from(getAddressEncoder().encode(x));
const program = id("program");
const mode = process.argv[2] ?? "svm";
assert(["svm", "genesis", "rpc"].includes(mode));
const dir = process.env.GPR_DIR || "target";
if (mode === "genesis") {
  mkdirSync(dir + "/genesis");
  writeFileSync(dir + "/program", program);
}
const rpc = new WireRpc(
  "http://127.0.0.1:" + Number(process.env.GPR_PORT ?? 21281),
);
const wires: {
  signature: string;
  encoded: string;
  cu: number;
  error: number | null;
}[] = [];
const touched = new Set<Address>();
const U = 10n ** 12n;
const key = async (x: string) => Keypair.fromSeed(hash(x));
const payer = await key("payer"),
  owner = await key("owner"),
  receiver = await key("receiver"),
  stranger = await key("stranger");
const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
svm.addProgramFromFile(program, elf);
function put(address: Address, data: Buffer, programAddress = program) {
  if (mode === "genesis") {
    writeFileSync(
      dir + "/genesis/" + address + ".json",
      JSON.stringify({
        pubkey: address,
        account: {
          lamports: 2000000000,
          owner: programAddress,
          executable: false,
          rentEpoch: 0,
          data: [data.toString("base64"), "base64"],
          space: data.length,
        },
      }),
    );
  }
  svm.setAccount({
    address,
    programAddress,
    executable: false,
    data,
    lamports: lamports(2_000_000_000n),
    space: BigInt(data.length),
  });
}
for (const a of [payer, owner, receiver, stranger])
  put(
    a.address,
    Buffer.alloc(0),
    "11111111111111111111111111111111" as Address,
  );
function word(n: bigint) {
  const b = Buffer.alloc(16);
  b.writeBigUInt64LE(BigInt.asUintN(64, n));
  b.writeBigInt64LE(n >> 64n, 8);
  return b;
}
const raw = (a: Address) => {
  const v = svm.getAccount(a);
  assert(v.exists);
  return Buffer.from(v.data);
};
async function compare(accounts: Address[], commitment = "confirmed") {
  const onchain = await rpc.call("getMultipleAccounts", [
    accounts,
    { encoding: "base64", commitment },
  ]);
  accounts.forEach((a, i) => {
    touched.add(a);
    assert.deepEqual(
      Buffer.from(onchain.value[i].data[0], "base64"),
      raw(a),
      a,
    );
  });
}
const results: object[] = [];
type Case = {
  name: string;
  sign?: bigint;
  funded?: bigint;
  physical?: bigint;
  epoch?: bigint;
  loss?: bigint;
  priorRefund?: bigint;
  cap?: bigint;
  priorDraw?: bigint;
  pair?: boolean;
  lots?: bigint;
  fees?: boolean;
  expectError?: number;
};
async function trial({
  name,
  sign = 1n,
  funded = 30n,
  physical = funded,
  epoch = 3n,
  loss = 20n * U,
  priorRefund = 0n,
  cap = 10n,
  priorDraw = 6n,
  pair = false,
  lots = 3n,
  fees = false,
  expectError,
}: Case) {
  const book = id(name),
    vault = id(name + " custody"),
    fund = id(name + " insurance"),
    mint = id(name + " mint");
  const auth = async (s: string) =>
    (
      await getProgramDerivedAddress({
        programAddress: program,
        seeds: [Buffer.from(s), bytes(book)],
      })
    )[0];
  const fa = await auth("fund"),
    va = await auth("custody");
  const original = (pair ? 2n : lots) * sign;
  const surplus = priorRefund > 0n ? U - priorRefund : 0n;
  const custody = 3006n + (fees ? 5n : 0n) + (priorRefund > 0n ? 1n : 0n);
  const m = Buffer.alloc(82);
  m.writeBigUInt64LE(physical + custody, 36);
  m[44] = 6;
  m[45] = 1;
  put(mint, m, token);
  for (const [a, authority, amount] of [
    [vault, va, custody],
    [fund, fa, physical],
  ] as const) {
    const b = Buffer.alloc(165);
    bytes(mint).copy(b);
    bytes(authority).copy(b, 32);
    b.writeBigUInt64LE(amount, 64);
    b[108] = 1;
    put(a, b, token);
  }
  put(
    book,
    Buffer.concat([
      bytes(fund),
      bytes(vault),
      bytes(owner.address),
      bytes(receiver.address),
      ...[
        0n,
        0n,
        loss,
        6n,
        cap,
        3n,
        priorDraw,
        epoch,
        funded,
        priorRefund,
        original,
        -2n * sign,
        0n,
        2n * sign - original,
        ...Array(12).fill(0n),
      ].map(word),
      word(fees ? 1n + (1n << 64n) : 0n),
      word(fees ? 1n + (2n << 64n) : 0n),
      Buffer.of(fees ? 3 : 0),
      Buffer.alloc(8),
    ]),
  );
  if (mode === "genesis") return;
  if (mode === "rpc") await compare([book, fund, vault, mint]);
  const w = (i: number) => {
    const d = raw(book),
      o = 128 + i * 16;
    return d.readBigUInt64LE(o) + (d.readBigInt64LE(o + 8) << 64n);
  };
  const amount = (a: Address) => raw(a).readBigUInt64LE(64);
  const readable = (address: Address) => ({ address, role: 0 as const });
  const write = (address: Address) => ({ address, role: 1 as const });
  const sig = (x: Keypair) => ({ address: x.address, role: 2 as const });
  const ix = (
    data: number[],
    ...accounts: NonNullable<Instruction["accounts"]>
  ): Instruction => ({
    programAddress: program,
    data: Uint8Array.from(data),
    accounts: [write(book), ...accounts],
  });
  const transfer = ix(
      [1],
      write(fund),
      write(vault),
      readable(fa),
      readable(va),
      readable(token),
    ),
    seal = ix([2]);
  const trade = (seq: number, d: number, who = owner) =>
    ix([3, seq, d], sig(who), sig(receiver));
  const need = loss - 6n * U;
  const room = cap - (epoch > 3n ? 0n : priorDraw);
  const withSweep = funded + (fees ? 2n : 0n);
  const max = withSweep < room ? withSweep : room;
  const enough = max * U >= need;
  const draw = enough ? (need + U - 1n) / U : max;
  const remainder = priorRefund + (enough ? draw * U - need : 0n);
  const refund = remainder / U;
  const available = 6n * U + (enough ? need : draw * U);
  function audit() {
    const ph = w(0);
    assert.equal(w(10) + w(11) + w(12) + w(13), 0n);
    assert.equal(amount(vault) + amount(fund), custody + physical);
    assert.equal(amount(fund) - w(8), physical - funded);
    const S = w(14) + w(18) + w(9);
    const b = raw(book);
    const pending = [0, 1, 2, 3].reduce(
      (s, i) => s + b.readBigUInt64LE(128 + 26 * 16 + i * 8),
      0n,
    );
    const protocol = b.readBigUInt64LE(128 + 28 * 16 + 1);
    if (fees && pending === 0n) {
      assert.equal(protocol, 3n);
      assert.equal(b[128 + 28 * 16], 0);
    }
    const X = priorRefund + w(16) - w(19) + w(20);
    const T = ph === 0n ? 0n : loss - w(20) - w(15);
    assert.equal(T - S + X, 0n);
    const fee = w(21);
    const cash = (w(3) + 1000n + 1000n + 1000n - fee) * U;
    assert.equal(
      amount(vault) * U,
      cash + (fee + protocol + pending) * U + S + surplus,
    );
    if (ph === 0n) return;
    assert.equal(w(8), withSweep - draw + refund);
    assert.equal(w(6), (epoch > 3n ? 0n : priorDraw) + draw);
    assert.equal(w(9), remainder % U);
    assert.equal(w(16), (draw - refund) * U);
    assert.equal(w(10), 0n);
    assert.equal(w(14) + w(18), available);
    assert.equal(w(15) + w(19), need);
    assert.equal(w(20), ph === 2n ? loss - available : 0n);
    assert.equal(w(17), ph === 2n ? loss : 0n);
    assert.equal(w(18), ph === 2n ? available : 0n);
    assert(w(25) <= w(18));
  }
  audit();
  async function send(
    label: string,
    instructions: Instruction[],
    signers: Keypair[] = [],
    err?: number,
  ) {
    svm.expireBlockhash();
    const before = [book, vault, fund].map(raw);
    const lifetime =
      mode === "rpc"
        ? (await rpc.call("getLatestBlockhash", [{ commitment: "confirmed" }]))
            .value
        : {
            blockhash: svm.latestBlockhash(),
            lastValidBlockHeight: 1_000_000n,
          };
    const { transaction, wireBytes } = await signCanonicalInstructions(
      {
        async getLatestBlockhash() {
          return lifetime;
        },
      },
      payer,
      instructions,
      {
        computeUnitLimit: 1200000,
        loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
      },
      signers,
    );
    assert.equal(transaction.version, 1);
    if (mode === "rpc") svm.withBlockhashCheck(false);
    const tx = svm.sendTransaction(
      getTransactionDecoder().decode(transaction.serialize()),
    );
    const fault = tx instanceof FailedTransactionMetadata;
    if (fault && !err) console.error(name, label, tx.meta().logs());
    const code = fault ? svmInstructionError(tx) : null;
    assert.deepEqual(code, err ? { Custom: err } : null, name + " " + label);
    if (err) assert.deepEqual([book, vault, fund].map(raw), before);
    audit();
    const cu = Number((fault ? tx.meta() : tx).computeUnitsConsumed());
    let signature: string | undefined;
    if (mode === "rpc") {
      const encoded = Buffer.from(transaction.serialize()).toString("base64");
      const sig: string = await rpc.call("sendTransaction", [
        encoded,
        { encoding: "base64", skipPreflight: true },
      ]);
      const st = await eventually(
        () => rpc.call("getSignatureStatuses", [[sig]]),
        (v) =>
          ["confirmed", "finalized"].includes(v.value[0]?.confirmationStatus),
        label,
        30000,
      );
      assert.deepEqual(st.value[0].err?.InstructionError?.[1] ?? null, code);
      assert.equal(st.value[0].err === null, !fault);
      await compare([book, vault, fund]);
      wires.push({ signature: sig, encoded, cu, error: err ?? null });
      signature = sig;
    }
    results.push({
      name,
      label,
      cu,
      signature,
      bytes: wireBytes,
      keys: transaction.message.staticAccountKeys.length,
      error: err ?? null,
      phase: w(0),
      q: w(11),
      receiver: w(12),
      grossDrawn: w(6),
      insurance: w(8),
      netDraw: w(16),
      refund: w(9),
      writtenOff: w(19),
      impaired: w(20),
      reserved: w(18),
      credit: w(25),
    });
  }
  if (expectError) {
    await send("refuse", [transfer], [], expectError);
    return;
  }
  if (fees) {
    const sweep = { ...transfer, data: Uint8Array.of(4) };
    await send("cannot-skip-earned-insurance", [transfer], [], 23);
    await send("rollback-sweep", [sweep, sweep], [], 22);
    await send("fee-sweep", [sweep]);
    assert.equal(w(8), withSweep);
    await send("no-duplicate-sweep", [sweep], [], 22);
  }
  await send(
    "swapped-fund",
    [
      ix(
        [1],
        write(vault),
        write(fund),
        readable(fa),
        readable(va),
        readable(token),
      ),
    ],
    [],
    16,
  );
  await send("before-transfer", [seal], [], 7);
  await send("rollback-including-token-CPI", [transfer, transfer], [], 3);
  await send("transfer", [transfer]);
  assert.equal(w(12), original);
  assert.equal(w(0), enough ? 3n : 1n);
  await send("cannot-reuse", [transfer], [], 3);
  if (enough) {
    await send("already-covered", [seal], [], 7);
    return;
  }
  await send("rollback-seal", [seal, seal], [], 7);
  await send("seal", [seal]);
  await send("no-second-writeoff", [seal], [], 7);
  const s = Number(sign);
  await send(
    "substitute",
    [trade(0, -2 * s, stranger)],
    [stranger, receiver],
    20,
  );
  await send("capacity", [trade(0, -60 * s)], [owner, receiver], 13);
  await send(
    "rollback-add",
    [trade(0, -2 * s), trade(0, -2 * s)],
    [owner, receiver],
    21,
  );
  // Add two new, close 1/4, add again, close 1/4, then reverse or flatten.
  const steps = [
    [-2, 0, 1],
    [1, 1, 4],
    [-1, 1, 4],
    [1, 7, 16],
    [sign === 1n ? 4 : 3, 1, 1],
  ];
  let q = -2n * sign;
  for (const [i, [d, n, m]] of steps.entries()) {
    await send("fill-" + i, [trade(i, d * s)], [owner, receiver]);
    q += BigInt(d) * sign;
    assert.equal(w(11), q);
    assert.equal(w(21), BigInt(i + 1));
    assert.equal(w(25), (available * BigInt(n)) / BigInt(m));
  }
  await send("replayed-fill", [trade(4, 4 * s)], [owner, receiver], 21);
  await send("retired-right", [trade(5, -s)], [owner, receiver], 12);
}
if (mode === "rpc") {
  const code = await rpc.call("getAccountInfo", [
    program,
    { encoding: "base64", commitment: "confirmed" },
  ]);
  const data = Buffer.from(code.value.data[0], "base64");
  if (data.length === 36 && data.readUInt32LE() === 2) {
    const linked = await rpc.call("getAccountInfo", [
      getBase58Decoder().decode(data.subarray(4)),
      { encoding: "base64", commitment: "confirmed" },
    ]);
    assert.equal(linked.value.owner, code.value.owner);
    const body = Buffer.from(linked.value.data[0], "base64");
    assert.equal(body.readUInt32LE(), 3);
    assert(
      body.subarray(45).equals(readFileSync(elf)),
      "check upgradeable loader ELF",
    );
  } else
    assert(
      data.equals(readFileSync(elf)),
      "loader " + code.value.owner + " size " + data.length,
    );
}
await trial({ name: "fee-cure", funded: 12n, cap: 20n, fees: true });
await trial({ name: "fee-partial", funded: 2n, cap: 20n, fees: true });
await trial({ name: "epoch-limited" });
await trial({
  name: "fund-limited",
  sign: -1n,
  funded: 4n,
  physical: 100n,
  cap: 20n,
});
await trial({ name: "exhausted", priorDraw: 10n });
await trial({ name: "next-epoch", epoch: 4n, cap: 16n, priorDraw: 16n });
await trial({
  name: "fractional-refund",
  loss: (204n * U) / 10n,
  cap: 21n,
  priorRefund: (6n * U) / 10n,
});
await trial({
  name: "partial-fraction",
  loss: (204n * U) / 10n,
  priorRefund: (6n * U) / 10n,
});
await trial({ name: "insufficient-receiver", lots: 51n, expectError: 80 });
await trial({ name: "possible-adl", pair: true, expectError: 4 });
await trial({ name: "bad-epoch", epoch: 2n, expectError: 80 });
await trial({ name: "unbacked", physical: 10n, expectError: 80 });
if (mode === "genesis") process.exit(0);
if (mode === "rpc") {
  await eventually(
    () => rpc.call("getSignatureStatuses", [[wires.at(-1)!.signature]]),
    (r) => r.value[0]?.confirmationStatus === "finalized",
    "finality",
    45000,
  );
  assert.equal(new Set(wires.map((x) => x.signature)).size, wires.length);
  for (const { signature, encoded, cu, error } of wires) {
    const tx = await rpc.call("getTransaction", [
      signature,
      {
        commitment: "finalized",
        encoding: "base64",
        maxSupportedTransactionVersion: 1,
      },
    ]);
    assert.equal(tx.version, 1);
    assert.equal(tx.transaction[0], encoded);
    assert.equal(tx.meta.err?.InstructionError?.[1]?.Custom ?? null, error);
    assert.equal(tx.meta.computeUnitsConsumed, cu, signature);
  }
  await compare([...touched], "finalized");
}
const report = {
  program,
  sha256: createHash("sha256").update(readFileSync(elf)).digest("hex"),
  results,
};
writeFileSync(
  mode === "rpc" ? dir + "/rpc.json" : "target/waterfall.json",
  JSON.stringify(
    report,
    (_, v) => (typeof v === "bigint" ? v.toString() : v),
    2,
  ) + "\n",
);
console.log(program, report.sha256, results.length, "audited v1 transactions");
