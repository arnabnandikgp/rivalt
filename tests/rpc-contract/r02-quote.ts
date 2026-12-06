// Independent research faucet-free, v1-only fixture. Never loads keys from a real wallet.
import assert from "node:assert/strict";
import { liveStepBytes } from "../../research/r02/phase2/reference.js";
import { createHash } from "node:crypto";
import {
  mkdirSync,
  readFileSync,
  writeFileSync,
  appendFileSync,
} from "node:fs";
import { execFileSync } from "node:child_process";
import {
  address,
  blockhash,
  getAddressEncoder,
  getBase58Decoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getCreateAccountInstruction } from "@solana-program/system";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { WireRpc, WireSubscriptions, eventually } from "./wire.js";
import { fundLocalWallet } from "./local-sol.js";
import {
  makerAdapter,
  type Snapshot,
  type Strategy,
} from "../../research/r02/adapter.js";

const runtime = process.argv[2] ?? "litesvm";
const root = process.env.R02_RUN_DIR ?? ".local/r02";
const digest = (b: Uint8Array | string) =>
  createHash("sha256").update(b).digest();
const key = (role: string) =>
  Keypair.fromSeed(digest("rivalt/r02/public-local/" + role));
const pk = getAddressEncoder();
const loader = address("BPFLoaderUpgradeab1e11111111111111111111111");
const system = address("11111111111111111111111111111111");
const [payer, governance, owner, updater, trader, market, gateway] =
  await Promise.all(
    [
      "payer",
      "governance",
      "owner",
      "updater",
      "trader",
      "market",
      "gateway",
    ].map(key),
  );
const programs = await Promise.all(
  ["canonical", "contextual", "third"].map(key),
);
const profile = (i: number): Strategy => (i === 0 ? "canonical" : "contextual");
const elfs = ["gateway", "canonical", "contextual", "contextual"].map((p) =>
  readFileSync(root + "/" + p + "/r02_quote_probe.so"),
);
const identities = [gateway, ...programs];
const pdas = await Promise.all(
  identities.map(
    async (k) =>
      (
        await getProgramDerivedAddress({
          programAddress: loader,
          seeds: [pk.encode(k.address)],
        })
      )[0],
  ),
);
const rows = await Promise.all(
  programs.map(async (producer, i) => ({
    producer,
    data: pdas[i + 1],
    owner: i === 2 ? await key("independent-firm-owner") : owner,
    updater: i === 2 ? await key("independent-firm-updater") : updater,
    pub: await key("pub" + i),
    reg: await key("reg" + i),
    lane: await key("lane" + i),
    i,
  })),
);
type Row = (typeof rows)[number];
const kit = (r: Row) =>
  makerAdapter(profile(r.i), {
    market: market.address,
    registration: r.reg.address,
    lane: r.lane.address,
    program: r.producer.address,
    programData: r.data,
    publication: r.pub.address,
  });
const u = (n: number | bigint) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(BigInt.asUintN(64, BigInt(n)));
  return b;
};
const bytes = (k: Address) => Buffer.from(pk.encode(k));
const ix = (
  programAddress: Address,
  metas: [Address, number][],
  data: Buffer,
): Instruction => ({
  programAddress,
  accounts: metas.map(([address, role]) => ({ address, role })),
  data,
});
const tiers = Buffer.from(
  Array.from({ length: 16 }, (_, i) => (i * 11 + 3) % 17),
);
if (runtime === "genesis") {
  const dir = process.env.R02_BANK_DIR!;
  mkdirSync(dir, { recursive: true });
  const snap: Record<string, unknown> = {};
  function add(
    a: Address,
    owner: Address,
    data: Buffer,
    executable: boolean,
    balance: number,
  ) {
    snap[a] = {
      owner,
      data: data.toString("base64"),
      executable,
      lamports: balance,
      rentEpoch: 0,
    };
  }
  for (const [i, k] of identities.entries()) {
    const header = Buffer.alloc(45);
    header.writeUInt32LE(3);
    header[12] = 1;
    header.set(bytes(governance.address), 13);
    const prog = Buffer.alloc(36);
    prog.writeUInt32LE(2);
    prog.set(bytes(pdas[i]), 4);
    add(k.address, loader, prog, true, 2_000_000);
    const code = Buffer.concat([header, elfs[i]]);
    add(pdas[i], loader, code, false, (128 + code.length) * 6960);
    // Agave genesis takes a public address and local executable path.
  }
  add(payer.address, system, Buffer.alloc(0), false, 100_000_000_000);
  writeFileSync(dir + "/snapshot.json", JSON.stringify(snap));
  writeFileSync(
    dir + "/ids.json",
    JSON.stringify({
      payer: payer.address,
      governance: governance.address,
      programs: identities.map((k) => k.address),
    }),
  );
  process.exit(0);
}
const out = root + "/" + runtime;
mkdirSync(out, { recursive: true });
const resultFile = out + "/attempts.jsonl";
writeFileSync(resultFile, "");
const local = runtime === "litesvm";
const svm = local
  ? new LiteSVM()
      .withLogBytesLimit(131072n)
      .withSigverify(true)
      .withBlockhashCheck(true)
  : undefined;
const rpc = new WireRpc(process.env.RIVALT_RPC_URL ?? "http://127.0.0.1:23921");
const ws = local
  ? undefined
  : new WireSubscriptions(process.env.RIVALT_WS_URL!);
if (ws) await ws.ready();
if (svm) {
  identities.forEach((p, i) =>
    svm.addProgramWithLoader(p.address, elfs[i], loader),
  );
  fundLocalWallet(svm, payer.address, lamports(100_000_000_000n));
  const c = svm.getClock();
  c.slot = 100n;
  svm.setClock(c);
}
const source = execFileSync("git", ["rev-parse", "HEAD"], {
  encoding: "utf8",
}).trim();
async function read(a: Address) {
  if (svm) {
    const v = svm.getAccount(a);
    assert(v.exists, a);
    return Buffer.from(v.data);
  }
  const v = await rpc.call("getAccountInfo", [
    a,
    { encoding: "base64", commitment: "confirmed" },
  ]);
  assert(v.value, a);
  return Buffer.from(v.value.data[0], "base64");
}
async function snapshot(r: Row): Promise<Snapshot> {
  const keys = kit(r).accountsToUpdate();
  const data = svm
    ? await Promise.all(keys.map(read))
    : (
        await rpc.call("getMultipleAccounts", [
          keys,
          { encoding: "base64", commitment: "confirmed" },
        ])
      ).value.map((v: { data: [string, string] }) =>
        Buffer.from(v.data[0], "base64"),
      );
  const [p, l] = data as Buffer[];
  return {
    anchor: p.readBigUInt64LE(72),
    sequence: p.readBigUInt64LE(80),
    published: p.readBigUInt64LE(88),
    ttl: p.readBigUInt64LE(96),
    tiers: p.subarray(112, 128),
    inventory: l.readBigInt64LE(72),
    bidUsed: l.readBigUInt64LE(80),
    askUsed: l.readBigUInt64LE(88),
  };
}
async function fingerprint(r: Row) {
  return digest(
    Buffer.concat(
      await Promise.all([r.pub, r.reg, r.lane].map((k) => read(k.address))),
    ),
  ).toString("hex");
}
const submitted = new Map<string, string>();
const receipt = (rec: any) =>
  digest(
    JSON.stringify([
      rec.slot,
      rec.version,
      rec.meta.err,
      rec.meta.fee,
      rec.meta.computeUnitsConsumed,
      rec.meta.returnData ?? null,
    ]),
  ).toString("hex");
async function sign(
  instructions: Instruction[],
  signers: Keypair[],
  budget: number,
  rotateFixtureHash = true,
  feePayer = payer,
) {
  if (svm && rotateFixtureHash) svm.expireBlockhash();
  return signCanonicalInstructions(
    {
      getLatestBlockhash: async () => {
        if (svm)
          return {
            blockhash: svm.latestBlockhash(),
            lastValidBlockHeight: 100_000n,
          };
        const { value } = await rpc.call("getLatestBlockhash", [
          { commitment: "confirmed" },
        ]);
        return {
          blockhash: blockhash(value.blockhash),
          lastValidBlockHeight: BigInt(value.lastValidBlockHeight),
        };
      },
    },
    feePayer,
    instructions,
    {
      computeUnitLimit: budget,
      loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
      heapSize: 128 * 1024,
    },
    signers,
  );
}
async function send(
  label: string,
  instructions: Instruction[],
  signers: Keypair[],
  budget = 1_400_000,
  fault?: RegExp,
  existing?: Awaited<ReturnType<typeof sign>>,
  allowComputeExhaustion = false,
) {
  const signed = existing ?? (await sign(instructions, signers, budget));
  const tx = signed.transaction,
    wire = tx.serialize();
  assert.equal(wire[0], 0x81);
  const sig = getBase58Decoder().decode(tx.signatures[0]);
  const started = performance.now();
  let logs: string[],
    cu: number,
    result: Buffer,
    err: string | null,
    loaded: number | null,
    fee: number | null = null;
  if (svm) {
    const resp = svm.sendTransaction(getTransactionDecoder().decode(wire));
    const fail = resp instanceof FailedTransactionMetadata;
    const m = fail ? resp.meta() : resp;
    logs = m.logs();
    cu = Number(m.computeUnitsConsumed());
    result = Buffer.from(m.returnData().data());
    err = fail
      ? resp.toString().split("TransactionMetadata")[0] +
        JSON.stringify(resp.err())
      : null;
    const match = m.toString().match(/loaded_accounts_data_size: (\d+)/);
    loaded = match ? Number(match[1]) : null;
    if (!fail && label.startsWith("quote/"))
      assert.deepEqual(
        Buffer.from(m.returnData().programId()),
        bytes(gateway.address),
      );
  } else {
    const encoded = Buffer.from(wire).toString("base64");
    const sub = await ws!.call("signatureSubscribe", [
      sig,
      { commitment: "confirmed" },
    ]);
    assert.equal(
      await rpc.call("sendTransaction", [
        encoded,
        { encoding: "base64", skipPreflight: true },
      ]),
      sig,
    );
    const notice = await ws!.notification(sub);
    const rec = await eventually(
      () =>
        rpc.call("getTransaction", [
          sig,
          {
            commitment: "confirmed",
            encoding: "json",
            maxSupportedTransactionVersion: 1,
          },
        ]),
      (v) => Boolean(v),
      label,
      30000,
    );
    assert.equal(rec.version, 1);
    assert.deepEqual(notice.params.result.value.err, rec.meta.err);
    logs = rec.meta.logMessages;
    cu = rec.meta.computeUnitsConsumed;
    fee = rec.meta.fee;
    loaded = rec.meta.loadedAccountsDataSize ?? null;
    err = rec.meta.err ? JSON.stringify(rec.meta.err) : null;
    result = Buffer.from(rec.meta.returnData?.data[0] ?? "", "base64");
    if (!err && label.startsWith("quote/"))
      assert.equal(rec.meta.returnData?.programId, gateway.address);
    submitted.set(sig, receipt(rec));
  }
  if (fault) {
    assert(err, label);
    assert.match([err, ...logs].join(" "), fault, label);
  } else if (allowComputeExhaustion && err) {
    assert.match([err, ...logs].join(" "), /ComputationalBudgetExceeded|exceeded CUs|exceeded.*compute|exceeded maximum number of instructions/i, label);
  } else assert.equal(err, null, label + " " + logs.join("\n"));
  const keys = tx.message.staticAccountKeys.map((k) => k.address);
  return {
    result,
    logs,
    metric: {
      label,
      signature: sig,
      version: 1,
      err,
      diagnostic: fault || err
        ? logs.filter((l) => /failed|error|exceed/i.test(l)).slice(-4)
        : [],
      cu,
      loaded,
      fee,
      wireBytes: wire.length,
      writable: keys.filter((_, i) => tx.message.isAccountWritable(i)),
      readonly: keys.filter((_, i) => !tx.message.isAccountWritable(i)),
      latencyMs: performance.now() - started,
      requestedCu: budget,
    },
  };
}
const setup: unknown[] = [];
const saveSetup = async (...args: Parameters<typeof send>) =>
  setup.push((await send(...args)).metric);
const create = (account: Keypair, program: Address, space: number) =>
  getCreateAccountInstruction({
    payer,
    newAccount: account,
    programAddress: program,
    space: BigInt(space),
    lamports: BigInt((space + 128) * 6960),
  });
const publication = (
  r: Row,
  actor: Keypair,
  tag: number,
  seq: number,
  mode = 0,
  ttl = 100000,
  anchor = 1000,
) =>
  ix(
    r.producer.address,
    [
      [actor.address, 2],
      [r.updater.address, 0],
      [r.pub.address, tag === 4 ? 3 : 1],
    ],
    Buffer.concat([
      Buffer.of(tag),
      u(anchor),
      u(ttl),
      u(seq),
      Buffer.of(mode),
      process.env.R02_BOOK === "steps" && r.i === 0 ? liveStepBytes : tiers,
      bytes(r.lane.address),
    ]),
  );
const registration = async (r: Row, gov: Keypair, o: Keypair, epoch = 0) =>
  ix(
    gateway.address,
    [
      [gov.address, 2],
      [o.address, 2],
      [r.lane.address, 1],
      [r.reg.address, epoch ? 1 : 3],
      [r.producer.address, 0],
      [r.data, 0],
      [r.pub.address, 0],
    ],
    Buffer.concat([Buffer.of(1), digest(await read(r.data)), u(epoch)]),
  );
async function onboard(r: Row, inventory = r.i === 1 ? -2 : 2) {
  await saveSetup(
    "initialize publication " + r.i,
    [create(r.pub, r.producer.address, 161), publication(r, r.owner, 4, 0)],
    [r.owner, r.pub],
  );
  await saveSetup(
    "initialize synthetic position " + r.i,
    [
      create(r.lane, gateway.address, 144),
      ix(
        gateway.address,
        [
          [governance.address, 2],
          [r.owner.address, 2],
          [r.lane.address, 3],
        ],
        Buffer.concat([
          Buffer.of(0),
          bytes(market.address),
          u(inventory),
          u(2),
          u(1),
        ]),
      ),
    ],
    [governance, r.owner, r.lane],
  );
  const open = create(r.reg, gateway.address, 208);
  if (!r.i) {
    await saveSetup(
      "reject unilateral owner approval",
      [open, await registration(r, trader, r.owner)],
      [trader, r.owner, r.reg],
      400000,
      /custom program error: 0x18|Custom.*24/i,
    );
    await saveSetup(
      "reject governance without owner",
      [open, await registration(r, governance, trader)],
      [trader, governance, r.reg],
      400000,
      /custom program error: 0x19|Custom.*25/i,
    );
  }
  if (r.i === 2) {
    await saveSetup(
      "first firm cannot consent for third lane",
      [open, await registration(r, governance, owner)],
      [governance, owner, r.reg],
      400000,
      /0x19|Custom.*25/i,
    );
  }
  await saveSetup(
    "approve code and consent " + r.i,
    [open, await registration(r, governance, r.owner)],
    [governance, r.owner, r.reg],
  );
  assert.deepEqual(
    (await read(r.reg.address)).subarray(136, 168),
    digest(await read(r.data)),
  );
}
const job = (
  r: Row,
  batch: boolean,
  ask: boolean,
  sizes: number[],
  nonce: number,
  epoch = 1,
  structure = 1,
) =>
  ix(
    gateway.address,
    [
      [trader.address, 2],
      ...kit(r)
        .executionAccounts()
        .map((a) => [a, 0] as [Address, number]),
    ],
    Buffer.concat([
      Buffer.of(batch ? 3 : 2, sizes.length, ask ? 0 : 1, 0),
      ...[
        epoch,
        1,
        1,
        structure,
        64,
        nonce,
        1_000_000,
        100000,
        20,
        ...sizes,
      ].map(u),
    ]),
  );
function decode(b: Buffer) {
  assert(b.length >= 8 && (b.length - 8) % 24 === 0);
  return Array.from({ length: (b.length - 8) / 24 }, (_, i) => {
    const o = 8 + i * 24;
    assert(b.subarray(o + 17, o + 24).every((x) => x === 0));
    return {
      lots: Number(b.readBigUInt64LE(o)),
      gross: Number(b.readBigUInt64LE(o + 8)),
      unavailable: b[o + 16] === 1,
    };
  });
}
let nonce = 0;
async function exercise(r: Row, reps: number) {
  const snap = await snapshot(r),
    sdk = kit(r).update(snap),
    stateHash = await fingerprint(r);
  const counts = r.i === 2 ? [4] : [1, 4, 8, 16, 32];
  for (const n of counts) {
    const sizes = Array.from({ length: n }, (_, i) => 1 + i);
    const compare = job(r, true, true, sizes, ++nonce);
    const payload = Buffer.from(compare.data!);
    payload[0] = 6;
    const { result, metric } = await send(
      "quote/same-bank/" + r.i + "/" + n,
      [{ ...compare, data: payload }],
      [trader],
    );
    assert.deepEqual(
      decode(result),
      sdk.quoteMany(true, result.readBigUInt64LE(), sizes),
    );
    setup.push(metric);
  }
  const measurement = await send(
    "code identity " + r.i,
    [
      ix(
        gateway.address,
        [
          [r.producer.address, 0],
          [r.data, 0],
        ],
        Buffer.of(7),
      ),
    ],
    [],
  );
  assert.deepEqual(measurement.result, digest(await read(r.data)));
  setup.push(measurement.metric);
  for (let rep = -1; rep < reps; rep++)
    for (const n of counts) {
      const ask = (rep + n) % 2 === 0;
      const sizes = Array.from({ length: n }, (_, i) => 1 + i);
      const group = ++nonce;
      const order = (rep + n + r.i) % 2 === 0 ? [true, false] : [false, true];
      for (const batch of order) {
        const label =
          "quote/" + r.i + "/" + group + "/" + (batch ? "batch" : "scalar");
        const { result, metric, logs } = await send(
          label,
          [job(r, batch, ask, sizes, group)],
          [trader],
        );
        const slot = result.readBigUInt64LE();
        const points = decode(result);
        assert.deepEqual(points, sdk.quoteMany(ask, slot, sizes));
        assert.deepEqual(
          points,
          sizes.map((z) => sdk.quoteExact(ask, slot, z)),
        );
        const perCall = logs.flatMap((line) => {
          const m = line.match(
            /^Program (\S+) consumed (\d+) of \d+ compute units$/,
          );
          return m?.[1] === r.producer.address ? [Number(m[2])] : [];
        });
        const calls = batch ? 1 : n;
        if (perCall.length !== calls)
          assert(
            !local &&
              n === 32 &&
              !batch &&
              logs.some((l) => /truncat/i.test(l)),
            label + " incomplete CPI logs",
          );
        const record = {
          case_id: label,
          commit: source,
          runtime,
          variant: batch ? "D" : "C",
          strategy: profile(r.i),
          snapshot_id: stateHash + "@" + slot,
          elf_sha256: digest(elfs[r.i + 1]).toString("hex"),
          feature_profile: "Q-only",
          side: ask ? "buy" : "sell",
          requested_lots: 64,
          signed_candidate_ids: [r.i],
          signed_limits: {
            grossOrNetLimit: 100000,
            feeCeiling: 20,
            expirySlot: 1000000,
          },
          policyScope: "quote-only",
          selected: null,
          executedLegs: 0,
          status: "committed",
          oracle: { coverage: "constructed" },
          quoted_points: points,
          work: {
            quote_calls: calls,
            call_log_complete: perCall.length === calls,
            quote_points: n,
            unique_points: n,
            cu_total: metric.cu,
            cu_per_call: perCall,
            requested_cu: metric.requestedCu,
            wire_bytes: metric.wireBytes,
            loaded_bytes: metric.loaded,
            fee_lamports: metric.fee,
            writable_keys: metric.writable,
            readonly_keys: metric.readonly,
            latency_ms: metric.latencyMs,
          },
          responseBytesPerCall: 60 + 24 * (batch ? n : 1),
          requestBytesPerCall: 324 + 8 * (batch ? n : 1),
          rep,
          signature: metric.signature,
        };
        appendFileSync(resultFile, JSON.stringify(record) + "\n");
      }
    }
  assert.equal(await fingerprint(r), stateHash);
}
// Optional authority/lifecycle integration on a fresh local native bank. The superseded
// signed transaction is broadcast with its original bytes after the loader upgrade.
async function checkCodeUpgrade(r: Row) {
  const image = elfs[2],
    buffer = await key("upgrade-buffer");
  const word = (v: number) => {
    const b = Buffer.alloc(4);
    b.writeUInt32LE(v);
    return b;
  };
  await saveSetup(
    "create local upgrade buffer",
    [
      create(buffer, loader, 37 + image.length),
      ix(
        loader,
        [
          [buffer.address, 1],
          [governance.address, 0],
        ],
        word(0),
      ),
    ],
    [buffer],
  );
  for (let offset = 0; offset < image.length; offset += 900) {
    const data = image.subarray(offset, offset + 900);
    await saveSetup(
      "write local upgrade buffer " + offset,
      [
        ix(
          loader,
          [
            [buffer.address, 1],
            [governance.address, 2],
          ],
          Buffer.concat([word(1), word(offset), u(data.length), data]),
        ),
      ],
      [governance],
    );
  }
  const old = job(r, true, true, [3], ++nonce);
  const original = await sign([old], [trader], 400000);
  const oldDigest = digest(await read(r.data));
  const compatible = process.env.R02_LOADER_CHECK === "compatible";
  await saveSetup(
    "upgrade local canonical producer to contextual ELF",
    [
      ix(
        loader,
        [
          [r.data, 1],
          [r.producer.address, 1],
          [buffer.address, 1],
          [payer.address, 1],
          [address("SysvarRent111111111111111111111111111111111"), 0],
          [address("SysvarC1ock11111111111111111111111111111111"), 0],
          [governance.address, 2],
        ],
        word(3),
      ),
    ],
    [governance],
    1_400_000,
    compatible ? undefined : /sbpf_version required.*not enabled/i,
  );
  if (!compatible) {
    assert.deepEqual(digest(await read(r.data)), oldDigest);
    // The bank still supports an authorized metadata transition on the registered image.
    await saveSetup(
      "native loader rotates upgrade authority",
      [
        ix(
          loader,
          [
            [r.data, 1],
            [governance.address, 2],
            [owner.address, 0],
          ],
          word(4),
        ),
      ],
      [governance],
    );
  }
  const installed = await read(r.data);
  if (compatible)
    assert.deepEqual(installed.subarray(45, 45 + image.length), image);
  else assert.deepEqual(installed.subarray(13, 45), bytes(owner.address));
  assert.notDeepEqual(digest(installed), oldDigest);
  await saveSetup(
    "presigned quote crosses loader identity change",
    [old],
    [trader],
    400000,
    /0x1f|Custom.*31/i,
    original,
  );
  await saveSetup(
    "co-signed new code approval",
    [await registration(r, governance, owner, 1)],
    [governance, owner],
  );
  await saveSetup(
    "superseded epoch after actual upgrade",
    [job(r, true, true, [3], ++nonce)],
    [trader],
    400000,
    /0x20|Custom.*32/i,
  );
  const fresh = await send(
    "quote/reapproved producer",
    [job(r, true, true, [3], ++nonce, 2)],
    [trader],
  );
  const points = decode(fresh.result);
  if (compatible)
    assert.deepEqual(points, [{ lots: 3, gross: 0, unavailable: true }]);
  else
    assert.deepEqual(
      points,
      kit(r)
        .update(await snapshot(r))
        .quoteMany(true, fresh.result.readBigUInt64LE(), [3]),
    );
  setup.push(fresh.metric);
}
async function runQuoteResearch() {
  await onboard(rows[0]);
  await onboard(rows[1]);
  const rounds = Number(process.env.R02_REPS ?? (local ? 30 : 1));
  for (const r of rows.slice(0, 2)) await exercise(r, rounds);
  if (process.env.R02_THIRD_OWNS_PROGRAM === "1") {
    assert.equal(runtime, "native-agave");
    const third = rows[2];
    await saveSetup(
      "transfer third executable authority to independent firm",
      [
        ix(
          loader,
          [
            [third.data, 1],
            [governance.address, 2],
            [third.owner.address, 0],
          ],
          Buffer.from([4, 0, 0, 0]),
        ),
      ],
      [governance],
    );
    assert.deepEqual(
      (await read(third.data)).subarray(13, 45),
      bytes(third.owner.address),
    );
  }
  await onboard(rows[2]);
  await exercise(rows[2], 1);
  const r = rows[1],
    good = job(r, true, true, [1, 3, 7, 8], ++nonce);
  await saveSetup(
    "stale approval epoch",
    [job(r, true, true, [1], ++nonce, 2)],
    [trader],
    400000,
    /0x20|Custom.*32/i,
  );
  await saveSetup(
    "wrong recipe",
    [
      {
        ...good,
        accounts: good.accounts!.map((m, i) =>
          i === 5 ? { ...m, address: rows[0].pub.address } : m,
        ),
      },
    ],
    [trader],
    400000,
    /0x1e|Custom.*30/i,
  );
  await saveSetup(
    "refuse unauthorized updater",
    [publication(r, trader, 5, 1)],
    [trader],
    400000,
    /0x2b|Custom.*43/i,
  );
  for (const mode of [1, 2]) {
    const before = await fingerprint(r);
    await saveSetup(
      "set negative fixture " + mode,
      [publication(r, owner, 5, mode === 1 ? 1 : 3, mode)],
      [owner],
    );
    const negative = await fingerprint(r);
    await saveSetup(
      mode === 1 ? "producer error" : "malformed digest",
      [job(r, true, true, [1], ++nonce, 1, mode * 2)],
      [trader],
      400000,
      mode === 1 ? /0x2e|Custom.*46/i : /0xe\b|Custom.*14/i,
    );
    const other = rows[2],
      beforeOther = await fingerprint(other);
    await saveSetup(
      "atomic earlier publication rollback " + mode,
      [
        publication(other, other.updater, 5, 1),
        job(r, true, true, [1], ++nonce, 1, mode * 2),
      ],
      [trader, other.updater],
      400000,
      mode === 1 ? /0x2e|Custom.*46/i : /0xe\b|Custom.*14/i,
    );
    assert.equal(await fingerprint(other), beforeOther);
    assert.equal(await fingerprint(r), negative);
    await saveSetup(
      "restore negative fixture " + mode,
      [publication(r, owner, 5, mode === 1 ? 2 : 4)],
      [owner],
    );
    assert.notEqual(await fingerprint(r), before);
  }
  await saveSetup(
    "stale structural epoch after owner update",
    [good],
    [trader],
    400000,
    /0x20|Custom.*32/i,
  );
  await saveSetup(
    "updater cannot revise structural terms",
    [publication(r, updater, 5, 5, 1)],
    [updater],
    400000,
    /0x31|Custom.*49/i,
  );
  const pre = await fingerprint(r);
  // First instruction writes publication. A later ordinary CPI error must roll it back.
  // Separate outer write makes the publication writable in the message; the gateway rejects that role.
  await saveSetup(
    "atomic role rejection restores publication",
    [publication(r, owner, 5, 5, 1), good],
    [owner, trader],
    400000,
    /0x1e|Custom.*30/i,
  );
  assert.equal(await fingerprint(r), pre);
  await saveSetup(
    "meter exhaustion",
    [
      job(
        r,
        false,
        true,
        Array.from({ length: 16 }, (_, i) => i + 1),
        ++nonce,
        1,
        5,
      ),
    ],
    [trader],
    15000,
    /computationalbudgetexceeded|computational budget exceeded|exceeded.*(CUs|compute)|Comput(e|ational).*exceeded/i,
  );
  assert.equal(await fingerprint(r), pre);
  await saveSetup(
    "missing signed trader",
    [
      {
        ...good,
        accounts: good.accounts!.map((m, i) =>
          i === 0 ? { ...m, role: 0 } : m,
        ),
      },
    ],
    [],
    400000,
    /0x1e|Custom.*30/i,
  );
  const updated = await snapshot(r);
  await saveSetup(
    "ordinary delegated reprice",
    [publication(r, updater, 5, 5, 0, 100000, 1007)],
    [updater],
  );
  const fresh = await snapshot(r);
  assert.equal(fresh.sequence, updated.sequence + 1n);
  assert.equal(fresh.anchor, 1007n);
  const repriced = await send(
    "quote/after delegated reprice",
    [job(r, true, true, [1, 3, 7], ++nonce, 1, 5)],
    [trader],
  );
  assert.deepEqual(
    decode(repriced.result),
    kit(r)
      .update(fresh)
      .quoteMany(true, repriced.result.readBigUInt64LE(), [1, 3, 7]),
  );
  setup.push(repriced.metric);
  const third = rows[2];
  await saveSetup(
    "first firm updater cannot publish for third lane",
    [publication(third, updater, 5, 1)],
    [updater],
    400000,
    /0x2b|Custom.*43/i,
  );
  await saveSetup(
    "independent delegated reprice",
    [publication(third, third.updater, 5, 1, 0, 100000, 1011)],
    [third.updater],
  );
  const thirdQuote = await send(
    "quote/independent reprice",
    [job(third, true, true, [4], ++nonce)],
    [trader],
  );
  const thirdSnapshot = await snapshot(third);
  assert.equal(thirdSnapshot.anchor, 1011n);
  assert.deepEqual(
    decode(thirdQuote.result),
    kit(third)
      .update(thirdSnapshot)
      .quoteMany(true, thirdQuote.result.readBigUInt64LE(), [4]),
  );
  setup.push(thirdQuote.metric);
  if (svm) {
    // A loader-authority change invalidates the approval even with identical executable bytes.
    const state = svm.getAccount(r.data);
    assert(state.exists);
    const upgraded = Buffer.from(state.data);
    upgraded[12] = 1;
    upgraded.set(bytes(owner.address), 13);
    svm.setAccount({ ...state, data: upgraded });
    await saveSetup(
      "changed ProgramData refuses old approval",
      [job(r, true, true, [1], ++nonce, 1, 5)],
      [trader],
      400000,
      /0x1f|Custom.*31/i,
    );
    await saveSetup(
      "reapprove identity and advance epoch",
      [await registration(r, governance, owner, 1)],
      [governance, owner],
    );
    await saveSetup(
      "old order invalid after reapproval",
      [job(r, true, true, [1], ++nonce, 1, 5)],
      [trader],
      400000,
      /0x20|Custom.*32/i,
    );
    await saveSetup(
      "fresh epoch after reapproval",
      [job(r, true, true, [1], ++nonce, 2, 5)],
      [trader],
    );
    const clock = svm.getClock();
    clock.slot += 100_001n;
    svm.setClock(clock);
    await saveSetup(
      "expired publication",
      [job(r, true, true, [1], ++nonce, 2, 5)],
      [trader],
      400000,
      /0x20|Custom.*32/i,
    );
  }
  if (process.env.R02_LOADER_CHECK) {
    assert.equal(runtime, "native-agave");
    await checkCodeUpgrade(rows[0]);
  }
}

function surfaceBank() {
  return {
    runtime,
    root,
    out,
    resultFile,
    source,
    payer,
    rows,
    key,
    ix,
    u,
    bytes,
    digest,
    create,
    read,
    send,
    sign,
    setup,
    snapshot,
    kit,
    governance,
    owner,
    updater,
    trader,
    gateway,
    market,
    job,
    onboard,
    publication,
    waitAfter: async (slot: bigint) => {
      if (svm) {
        const clock = svm.getClock();
        clock.slot = slot + 1n;
        svm.setClock(clock);
      } else
        await eventually(
          () => rpc.call("getSlot", [{ commitment: "confirmed" }]),
          (v) => BigInt(v) > slot,
          "surface expiry",
          30000,
        );
    },
  };
}
export type SurfaceBank = ReturnType<typeof surfaceBank>;
try {
  if (process.env.R02_PHASE === "3-classify") {
    const {measureClassification} = await import("./r02-admission.js");
    await measureClassification(surfaceBank());
  } else if (["2", "3", "4"].includes(process.env.R02_PHASE ?? "")) {
    const { runSurfaceResearch } = await import("./r02-surface.js");
    await runSurfaceResearch(surfaceBank());
  } else await runQuoteResearch();
  if (!local) {
    // Verify successful and rejected originals against finalized block history.
    const status = await eventually(
      () =>
        rpc.call("getSignatureStatuses", [
          [Array.from(submitted.keys()).at(-1)],
          { searchTransactionHistory: true },
        ]),
      (x) => x.value[0]?.confirmationStatus === "finalized",
      "finalized bank",
      90000,
    );
    for (const [signature, expected] of submitted) {
      const rec = await rpc.call("getTransaction", [
        signature,
        {
          encoding: "json",
          commitment: "finalized",
          maxSupportedTransactionVersion: 1,
        },
      ]);
      assert(
        rec && rec.version === 1 && rec.transaction.signatures[0] === signature,
      );
      assert.equal(receipt(rec), expected);
    }
    writeFileSync(
      out + "/finalized.json",
      JSON.stringify(
        {
          count: submitted.size,
          throughSlot: status.context.slot,
          receipts: Object.fromEntries(submitted),
        },
        null,
        2,
      ),
    );
    console.log("finalized", submitted.size, "through", status.context.slot);
  }
  writeFileSync(out + "/setup.json", JSON.stringify(setup, null, 2));
  console.log("completed", runtime, nonce);
} finally {
  ws?.close();
}
