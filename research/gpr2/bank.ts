/** Deterministic local banks. The only RPC endpoint supported is loopback. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import {
  readFileSync as read,
  writeFileSync as write,
  mkdirSync,
} from "node:fs";
import { setTimeout as delay } from "node:timers/promises";
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  getBase58Decoder,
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
import { WireRpc, eventually } from "../../tests/rpc-contract/wire.js";

const hash = (x: string) =>
  createHash("sha256")
    .update("local gpr2 " + x)
    .digest();
const id = (x: string) => getBase58Decoder().decode(hash(x)) as Address;
const signer = (x: string) => Keypair.fromSeed(hash(x));
const bytes = (a: Address) => Buffer.from(getAddressEncoder().encode(a));

const system = "11111111111111111111111111111111" as Address;
const program = id("program");
const payer = await signer("payer");
const mode = process.argv[2];
assert(["genesis", "svm", "rpc"].includes(mode));
const dir = process.env.GPR_DIR || "target";
const elf = "target/deploy/rivalt_gpr2_lab.so";
const port = Number(process.env.GPR_PORT ?? 21281);
const rpc = new WireRpc("http://127.0.0.1:" + port);
const svm =
  mode === "svm"
    ? new LiteSVM().withSigverify(true).withBlockhashCheck(true)
    : null;
if (mode === "genesis") {
  mkdirSync(dir + "/genesis");
  write(dir + "/program", program);
}
if (svm) svm.addProgramFromFile(program, elf);
const state = new Map<Address, Buffer>();
function put(a: Address, data: Buffer, owner = program, balance = 20_000_000) {
  assert(!state.has(a));
  state.set(a, data);
  if (mode === "genesis")
    write(
      dir + "/genesis/" + a + ".json",
      JSON.stringify({
        pubkey: a,
        account: {
          lamports: balance,
          owner,
          executable: false,
          rentEpoch: 0,
          data: [data.toString("base64"), "base64"],
          space: data.length,
        },
      }),
    );
  if (svm)
    svm.setAccount({
      address: a,
      programAddress: owner,
      executable: false,
      lamports: lamports(BigInt(balance)),
      space: BigInt(data.length),
      data,
    });
}
put(payer.address, Buffer.alloc(0), system, 20_000_000_000);
const u64 = (n: bigint | number) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(BigInt(n));
  return b;
};
const num = (n: bigint | number) => {
  const x = BigInt(n);
  return Buffer.concat([
    u64(BigInt.asUintN(64, x)),
    u64(BigInt.asUintN(64, x >> 64n)),
  ]);
};
const get = (b: Buffer, i: number) =>
  b.readBigUInt64LE(i) + (b.readBigInt64LE(i + 8) << 64n);
const cat = Buffer.concat;
const U = 10n ** 12n;
const a0 = await signer("A"),
  a1 = await signer("B"),
  a2 = await signer("C"),
  a3 = await signer("D"),
  alice = await signer("Alice"),
  opposite = await signer("opposite"),
  receiver = await signer("receiver");
const actors = [a0, a1, a2, a3, alice, opposite, receiver];
for (const a of actors) put(a.address, Buffer.alloc(0), system);
const ref = JSON.parse(read("evidence/oracle.json", "utf8"));
const batches: any[] = [];
const receipts: any[] = [];
const touched = new Set<Address>();
async function update(keys: Address[], final = false) {
  for (let i = 0; i < keys.length; i += 90) {
    const list = keys.slice(i, i + 90);
    if (svm) {
      for (const k of list) {
        const a = svm.getAccount(k);
        assert(a.exists);
        state.set(k, Buffer.from(a.data));
      }
    } else {
      const values = (
        await rpc.call("getMultipleAccounts", [
          list,
          { encoding: "base64", commitment: final ? "finalized" : "confirmed" },
        ])
      ).value;
      values.forEach((v: any, j: number) => {
        assert(v);
        state.set(list[j], Buffer.from(v.data[0], "base64"));
      });
    }
  }
}
const ro = (address: Address) => ({ address, role: 0 as const });
const wr = (address: Address) => ({ address, role: 1 as const });
const sig = (a: Keypair) => ({ address: a.address, role: 2 as const });
function ix(
  data: number[],
  ...accounts: NonNullable<Instruction["accounts"]>
): Instruction {
  return { programAddress: program, data: Uint8Array.from(data), accounts };
}
const raw = (a: Address) => state.get(a)!;
async function scenario(
  n: number,
  sign: number,
  active: number,
  mark: number,
  strategy: number,
  funding: number,
  loss: number,
) {
  const P = BigInt(mark) * U,
    F = BigInt(funding) * U,
    D = BigInt(loss),
    dense = strategy === 0,
    lazy = strategy === 2 && mark === 100 && !funding;
  const name =
    [n, sign, active, mark, ["full", "debt", "band"][strategy]].join("-") +
    (funding ? "-funding" : "");
  const k = (x: string) => id(name + x);
  const book = k("book"),
    vault = k("vault"),
    mint = k("mint"),
    dst = k("dst"),
    wrong = k("wrong");
  const sub = (i: number) => k("part" + i),
    row = (i: number) => k("row" + i);
  const back = n + 4;
  const extra = n + 8;
  const held = Array.from({ length: active }, (_, i) => extra + i);
  const owner = (i: number) =>
    i >= extra
      ? k("holder" + i)
      : i === 0
        ? a2.address
        : i === 1
          ? receiver.address
          : i === 2
            ? opposite.address
            : i >= back
              ? actors[i - back].address
              : i === 4 || i === 5
                ? alice.address
                : k("owner" + i);
  const credit = (i: number) => k("wallet" + owner(i));
  const parts = [0, 1, 2, 3].map(sub);
  const rows = Array.from({ length: extra + active }, (_, i) => row(i));
  const credits = Array.from(new Set(rows.map((_, i) => credit(i))));
  const entries = [
    book,
    ...parts,
    ...rows,
    ...credits,
    vault,
    dst,
    wrong,
    mint,
  ];
  const counter = Array(4).fill(0),
    band = Array(4).fill(0);
  const s = BigInt(sign);
  let initial = BigInt(n - 2 + active);
  for (let i = 0; i < rows.length; i++) {
    const q =
      i >= extra ? (i % 2 === 0 ? 1n : -1n) : i === 0 ? s : i === 2 ? -s : 0n;
    const cash = BigInt([1, 100, 11, 12][i] ?? (i >= back ? 100 : 0));
    const t = BigInt(i === 3 ? -3 : i < 4 || i >= back ? 0 : i === 4 ? 2 : 1);
    initial += cash;

    const basis =
      q * P + (i >= extra ? -1n : i === 0 ? D : i === 2 ? -D : 0n) * U;
    const J = i === extra ? 0n : q * F;
    const h = i === 6 ? F : 0n;
    if (
      strategy === 2 &&
      q !== 0n &&
      J === 0n &&
      cash >= 12n &&
      basis <= (q * 100n - 1n) * U
    )
      band[i % 4]++;
    else if (dense || q !== 0n || t < 0n) counter[i % 4]++;
    const W = q === 0n ? 0n : basis - cash * U - J;
    put(
      row(i),
      cat([
        Buffer.of(3),
        bytes(book),
        bytes(owner(i)),
        bytes(credit(i)),
        Buffer.of(i % 4, 0),
        u64(0),
        ...[
          cash * U,
          q,
          basis,
          J,
          t * U,
          h,
          0,
          0,
          W,
          q === 0n ? 0n : W / q / U,
        ].map(num),
      ]),
    );
    if (!state.has(credit(i)))
      put(
        credit(i),
        cat([Buffer.of(4), bytes(book), bytes(owner(i)), Buffer.alloc(48)]),
      );
  }
  parts.forEach((a, i) =>
    put(
      a,
      cat([Buffer.of(2), u64(counter[i]), Buffer.alloc(72), u64(band[i])]),
    ),
  );
  put(
    book,
    cat([
      Buffer.of(1, 0, strategy),
      bytes(vault),
      bytes(row(1)),
      ...parts.map(bytes),
      ...[P, F, BigInt(n - 2 + active) * U, 0, 0, 0, 0, 0, 0].map(num),
      u64(0),
    ]),
  );
  const authority = (
    await getProgramDerivedAddress({
      programAddress: program,
      seeds: [Buffer.from("reserve"), bytes(book)],
    })
  )[0];
  const fixedMint = Buffer.alloc(82);
  fixedMint.writeBigUInt64LE(initial, 36);
  fixedMint[44] = 6;
  fixedMint[45] = 1;
  put(mint, fixedMint, token);
  for (const [a, auth, amount] of [
    [vault, authority, initial],
    [dst, alice.address, 0n],
    [wrong, opposite.address, 0n],
  ] as const) {
    const b = Buffer.alloc(165);
    bytes(mint).copy(b);
    bytes(auth).copy(b, 32);
    b.writeBigUInt64LE(amount, 64);
    b[108] = 1;
    put(a, b, token);
  }
  if (mode === "genesis") return;
  if (mode === "rpc") {
    const seeded = entries.map((a) => raw(a));
    await update(entries);
    entries.forEach((a, i) => assert.deepEqual(raw(a), seeded[i], a));
  }
  const expected = ref.find(
    (x: any) =>
      x.n === n && x.sign === sign && x.active === active && x.mark === mark,
  );
  const stats: any[] = [];
  const R = (i: number, field: number) => get(raw(row(i)), 107 + 16 * field);
  const M = (field: number) => get(raw(book), 195 + 16 * field);
  const W = (a: Address, field: number) => get(raw(a), 65 + 16 * field);
  const phase = () => raw(book)[1];
  let checked = 0;
  // Independent economic view, including the unmaterialized reserve and
  // post-seal raw debt. Verify the actual bytes changed in every instruction.
  function audit() {
    let q = 0n,
      T = 0n,
      cash = 0n,
      faces = 0n,
      net = 0n,
      withdrawn = 0n,
      fees = 0n,
      assigned = 0n;
    let open = 0;
    const todos = [0, 0, 0, 0];
    const ph = phase();
    let S = M(2);
    for (const p of parts) {
      if (ph < 2) S += get(raw(p), 9);
      fees += get(raw(p), 65);
    }
    for (let i = 0; i < rows.length; i++) {
      const j = raw(row(i))[98];
      const [c, b, base, cp, t, h, free, tied, w, tick] = Array.from(
        { length: 10 },
        (_, a) => R(i, a),
      );
      assert(c >= 0n);
      cash += c;
      q += b;
      const marked = b * (P - F) - base + cp + t + h;
      if (ph < 2) T += marked + free + tied;
      if (
        j === 0 &&
        (dense || b !== 0n || t < 0n || h < 0n) &&
        !(lazy && i >= extra)
      )
        todos[i % 4]++;
      if (ph >= 2) {
        if (j === 0) {
          assert((b === 0n || (lazy && i >= extra)) && t >= 0n && h >= 0n);
          faces += marked;
        } else if (j === 1) {
          faces += free + tied;
          if (b !== 0n) open++;
        } else {
          net += marked;
          faces += tied;
        }
      }
      if (b !== 0n && (j === 2 || ph === 0 || j === 0)) {
        const adjusted = j === 2 ? (tied * M(5)) / M(4) : 0n;
        assert.equal(w, base - c - t - h - cp - adjusted);
        const num = w * b; // all active lots have magnitude one
        assert.equal(tick, num >= 0n ? num / U : (num - U + 1n) / U);
      }
    }
    for (const a of credits) {
      const f = W(a, 0),
        earned = W(a, 1),
        out = W(a, 2);
      assert(out <= earned && out >= 0n);
      faces += f;
      assigned += earned;
      withdrawn += out;
      if (ph >= 2) assert.equal(earned, (f * M(5)) / M(4));
    }
    if (ph < 2) {
      assert.equal(
        parts.reduce(
          (z, p) =>
            z +
            raw(p).readBigInt64LE(1) +
            (mark !== 100 || funding ? raw(p).readBigInt64LE(81) : 0n),
          0n,
        ),
        BigInt(todos.reduce((a, b) => a + b)),
      );
    } else {
      assert.equal(M(4), BigInt(expected.gross));
      assert.equal(M(5), BigInt(expected.reserve));
      assert.equal(M(3), BigInt(expected.bad));
      assert.equal(faces, M(4));
      assert.equal(raw(book).readBigUInt64LE(339), BigInt(open));
      assert.equal(M(7), assigned);
      const consumed = credits.reduce((a, k) => a + W(k, 0), 0n);
      assert.equal(M(6), M(4) - consumed);
      assert.equal(M(8), M(6) === 0n ? BigInt(expected.dust) : 0n);
      assert.equal(M(6) === 0n ? assigned + M(8) : M(5), M(5));
      S += M(5) - withdrawn - M(8);
      // Sum fractional outstanding rights against the oracle ratio.
      // Until all face is accounted, include the funded rounding escrow.
      T =
        net +
        (faces * BigInt(expected.reserve)) / BigInt(expected.gross) -
        withdrawn -
        M(8);
    }
    const X =
      ph < 2
        ? 0n
        : -BigInt(expected.bad) +
          (BigInt(expected.gross) - BigInt(expected.reserve));
    assert.equal(q, 0n);
    assert.equal(T - S + X, 0n);
    assert.equal(cash + S + fees + M(8), raw(vault).readBigUInt64LE(64) * U);
    assert.equal(
      raw(vault).readBigUInt64LE(64) +
        raw(dst).readBigUInt64LE(64) +
        raw(wrong).readBigUInt64LE(64),
      initial,
    );
    checked++;
  }
  audit();
  async function send(
    label: string,
    instructions: Instruction[],
    signers: Keypair[] = [],
    err?: number,
  ) {
    if (svm) svm.expireBlockhash();
    const lifetime = svm
      ? { blockhash: svm.latestBlockhash(), lastValidBlockHeight: 1_000_000n }
      : (await rpc.call("getLatestBlockhash", [{ commitment: "confirmed" }]))
          .value;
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
    const keys = transaction.message.staticAccountKeys;
    const writes = keys
      .filter((_, i) => transaction.message.isAccountWritable(i))
      .map((a) => a.address)
      .filter((a) => a !== payer.address);
    const before = writes.map((a) => raw(a));
    const wire = transaction.serialize();
    let cu: number, actual: any, signature: string | undefined;
    if (svm) {
      const result = svm.sendTransaction(getTransactionDecoder().decode(wire));
      if (result instanceof FailedTransactionMetadata) {
        actual = svmInstructionError(result);
        cu = Number(result.meta().computeUnitsConsumed());
      } else cu = Number(result.computeUnitsConsumed());
      if (!err && actual)
        console.error(
          label,
          (result as FailedTransactionMetadata).meta().logs(),
        );
    } else {
      const encoded = Buffer.from(wire).toString("base64");
      signature = await rpc.call("sendTransaction", [
        encoded,
        { encoding: "base64", skipPreflight: true },
      ]);
      const st = await eventually(
        () => rpc.call("getSignatureStatuses", [[signature]]),
        (v) =>
          ["confirmed", "finalized"].includes(v.value[0]?.confirmationStatus),
        label,
        30000,
      );
      actual = st.value[0].err?.InstructionError?.[1];
      assert(!st.value[0].err || actual !== undefined, label);
      receipts.push({ signature, encoded, label });
      cu = 0;
    }
    assert.deepEqual(
      actual,
      err === undefined ? undefined : { Custom: err },
      label,
    );
    await update(writes);
    if (err)
      writes.forEach((a, i) => assert.deepEqual(raw(a), before[i], label));
    audit();
    const data = {
      label,
      cu,
      bytes: wireBytes,
      keys: keys.length,
      writable: writes.length + 1,
      error: err ?? null,
      signature,
    };
    stats.push(data);
    if (!svm) receipts[receipts.length - 1].stat = data;
  }

  const pair = (
    i: number,
    j: number,
    u: Keypair,
    v: Keypair,
    stage: number,
    delta = 1,
    close = false,
  ) =>
    ix(
      [close ? 8 : 7, Number(delta === 1), stage],
      close ? wr(book) : ro(book),
      wr(row(i)),
      wr(row(j)),
      wr(sub(i % 4)),
      sig(u),
      sig(v),
      ...(close ? [wr(credit(i))] : []),
    );
  const take = ix([1], wr(book), wr(row(0)), wr(row(1)), wr(sub(0)));
  const scan = (idx: number, ...which: number[]) =>
    ix([2], ro(book), wr(sub(idx)), ...which.map((i) => wr(row(i))));
  const seal = ix([3], wr(book), ...parts.map(ro));
  const refresh = (which: number[]) =>
    ix([4], wr(book), ...which.flatMap((i) => [wr(row(i)), wr(credit(i))]));
  const pay = (i: number, a: Keypair, account: Address) =>
    ix(
      [6],
      ro(book),
      wr(credit(i)),
      sig(a),
      wr(vault),
      wr(account),
      ro(authority),
      ro(token),
    );
  const move = ix([5], ro(book), wr(row(back + 2)), wr(row(0)), sig(a2));
  await send(
    "funded match before cutoff",
    [pair(back, back + 1, a0, a1, 0)],
    [a0, a1],
  );
  await send(
    "cure before cutoff prevents takeover",
    [...Array.from({ length: loss - 1 }, () => move), take],
    [a2],
    71,
  );
  await send(
    "wrong receiver",
    [ix([1], wr(book), wr(row(0)), wr(row(2)), wr(sub(0)))],
    [],
    9,
  );
  await send("rollback after takeover", [take, seal], [], 18);
  await send("take", [take]);
  await send("repeat take", [take], [], 9);
  await send("incomplete", [seal], [], 18);
  await send("wrong shard", [scan(1, 0)], [], 7);
  await send("duplicate in batch", [scan(0, 0, 0)], [], 13);
  if (!dense) await send("substitute passive", [scan(0, 4)], [], 13);
  const due = dense
    ? rows.map((_, i) => i)
    : [0, 1, 2, 3, back, back + 1, ...(lazy ? [] : held)];
  for (let i = 0; i < 4; i++) {
    const list = due.filter((j) => j % 4 === i);
    for (let j = 0; j < list.length; j += 24)
      await send("process", [scan(i, ...list.slice(j, j + 24))]);
  }
  await send("late debtor cure", [move], [a2], 30);
  await send(
    "repeat partition",
    [ix([3], wr(book), ro(parts[0]), ro(parts[0]), ro(parts[2]), ro(parts[3]))],
    [],
    7,
  );
  await send("late failure rollback", [seal, move], [a2], 30);
  await send("seal", [seal]);
  await send("repeat seal", [seal], [], 17);
  await send(
    "no fresh trade on stale risk",
    [pair(back + 2, back + 3, a2, a3, 2)],
    [a2, a3],
    32,
  );
  const live = [1, 2, back, back + 1, ...(lazy ? [] : held)];
  for (let i = 0; i < live.length; i += 18)
    await send("refresh open risk", [refresh(live.slice(i, i + 18))]);
  assert.equal(phase(), 3);
  if (funding) {
    assert.equal(R(extra, 0), 99n * U);
    assert.equal(R(extra, 7), U);
  }
  await send("locked gain", [pay(2, opposite, wrong)], [opposite], 42);
  await send("reject raw old face", [pair(4, 5, alice, alice, 3)], [alice], 33);
  await send("admit new accounts", [refresh([back + 2, back + 3])]);
  await send(
    "fresh match before historical payout",
    [pair(back + 2, back + 3, a2, a3, 3)],
    [a2, a3],
  );
  await send("first Alice source", [refresh([5])]);
  await send("repeat source", [refresh([5])], [], 26);
  await send("second Alice source", [refresh([4])]);
  assert.equal(W(credit(4), 1), BigInt(expected.alice));
  await send("wrong claimant", [pay(4, opposite, wrong)], [opposite], 38);
  await send("wrong destination", [pay(4, alice, wrong)], [alice], 40);
  await send("rollback after SPL CPI", [pay(4, alice, dst), seal], [alice], 17);
  await send("withdraw", [pay(4, alice, dst)], [alice]);
  assert.equal(raw(dst).readBigUInt64LE(64), BigInt(expected.alice) / U);
  await send("repeat withdraw", [pay(4, alice, dst)], [alice], 42);
  await send(
    "matched close",
    [pair(2, 1, opposite, receiver, 3, sign, true)],
    [opposite, receiver],
  );
  assert.equal(W(credit(2), 1), BigInt(expected.opposite));
  await send("withdraw after close", [pay(2, opposite, wrong)], [opposite]);
  const rest = [0, 3, ...Array.from({ length: n - 2 }, (_, i) => 6 + i)];
  for (let i = 0; i < rest.length; i += 18)
    await send("deferred", [refresh(rest.slice(i, i + 18))]);
  if (lazy) {
    for (let i = 0; i < held.length; i += 18)
      await send("deferred open", [refresh(held.slice(i, i + 18))]);
  }
  assert.equal(M(6), BigInt(active) * U);
  assert.equal(M(8), active ? 0n : BigInt(expected.dust));
  for (const a of entries) touched.add(a);
  batches.push({
    name,
    n,
    sign,
    dense,
    active,
    mark,
    strategy,
    rows: rows.length,
    checked,
    dust: String(M(8)),
    stats,
  });
  console.error(mode, name, checked, "audited states");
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
    assert(body.subarray(45).equals(read(elf)), "check upgradeable loader ELF");
  } else
    assert(
      data.equals(read(elf)),
      "loader " + code.value.owner + " size " + data.length,
    );
}
for (const { n, sign, active, mark, funding, loss } of ref) {
  const nativeN = Number(process.env.GPR_SIZE || 64);
  if (
    mode !== "svm" &&
    n !== nativeN &&
    !(active === nativeN && mark === 100 && funding === 0)
  )
    continue;
  for (const strategy of active ? [1, 2] : [0, 1])
    await scenario(n, sign, active, mark, strategy, funding, loss);
}
if (mode === "rpc") {
  await eventually(
    () => rpc.call("getSignatureStatuses", [[receipts.at(-1).signature]]),
    (res) => res.value[0]?.confirmationStatus === "finalized",
    "finality",
    45000,
  );
  for (const { signature, encoded, label, stat } of receipts) {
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
    assert.equal(
      tx.meta.err?.InstructionError?.[1]?.Custom ?? null,
      stat.error,
      label,
    );
    stat.cu = tx.meta.computeUnitsConsumed;
    assert(stat.cu > 0);
    stat.slot = tx.slot;
  }
  const all = [...touched],
    values = all.map((a) => raw(a));
  await update(all, true);
  all.forEach((a, i) => assert.deepEqual(raw(a), values[i], a));
}
if (mode !== "genesis") {
  for (const b of batches) {
    const total = (labels: string[]) =>
      b.stats
        .filter((r: any) => labels.includes(r.label) && !r.error)
        .map((r: any) => r.cu);
    const recovery = total(["take", "process", "seal", "refresh open risk"]);
    const committed = b.stats.filter((r: any) => !r.error);
    b.recovery = {
      tx: recovery.length,
      cu: recovery.reduce((x: number, y: number) => x + y, 0),
    };
    b.lifecycle = {
      tx: committed.length,
      cu: committed.reduce((x: number, y: any) => x + y.cu, 0),
    };
  }
  const report = {
    mode,
    program,
    sha256: createHash("sha256").update(read(elf)).digest("hex"),
    batches,
  };
  write(dir + "/" + mode + ".json", JSON.stringify(report, null, 2) + "\n");
}
