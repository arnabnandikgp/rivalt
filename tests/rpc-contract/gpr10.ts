/** GPR10 disposable bank only. No release instruction has this account shape. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import {
  getV03MarketRiskEntryDecoder,
  getV03MarginDecoder,
  riskPageAddress,
  riskDirectoryPath,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import * as v from "@rivalt/sdk/v03";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import { quoteUnits } from "./v03-profile.js";
import type { Inputs } from "./gpr4.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { MarketFixture } from "./v03-takeover-fixture.js";

const U = quoteUnits.perAtom;
const read = (address: Address) => ({ address, role: AccountRole.READONLY });
const write = (address: Address) => ({ address, role: AccountRole.WRITABLE });
function payload(label: string, bytes: number) {
  const data = Buffer.alloc(bytes);
  createHash("sha256")
    .update("global:" + label)
    .digest()
    .copy(data, 0, 0, 8);
  return data;
}
const i128 = (b: Buffer, i: number) =>
  (b.readBigInt64LE(i + 8) << 64n) + b.readBigUInt64LE(i);

export async function offset(
  c: SettlementHarness,
  f: MarketFixture,
  p: Inputs,
  pages: Address[],
  wave: { g2: Address; cross: Address; record: Address },
) {
  const { n, lane, users, evidence, journal } = p;
  const { id, send, B, settlement } = f;
  const { market, marketState, risk, layout } = f.input(f.A);
  const {
    domain,
    ledger,
    mint,
    vault,
    vaultAuthority,
    owner,
    governance,
    protocol,
  } = c;
  const { g2, cross, record } = wave;
  const state = async () =>
    getV03MarketRiskEntryDecoder(7).decode(await c.read(risk));
  const root = async () => getV03MarginDecoder(7).decode(await c.read(cross));
  const ip = async (k: Address) =>
    getV03IsolatedDecoder(7).decode(await c.read(k));
  const role = await c.k(
    "role",
    c.zero,
    c.num(id),
    Uint8Array.of(2),
    c.e(owner.address),
  );
  await send(
    "offset guardian scope",
    [
      v.getGrantRoleInstruction({
        governance,
        protocol,
        domain,
        market,
        role,
        tag: 2,
        key: owner.address,
        expiry: 4000000000n,
      }),
    ],
    [governance],
  );
  const base = v.getFinalizeReceiptInstruction({
    ...p.funds,
    domain,
    market,
    ledger,
    mint,
    vault,
    vaultAuthority,
    settlement,
    journal,
    receipt: evidence,
    progress: g2,
  });
  const width = 10;
  const experiment = process.env.RIVALT_GPR11;
  const trial = process.env.RIVALT_GPR12 ?? "";
  const hybrid = trial !== "" && trial !== "restart";
  const added =
    trial === "many" ? 6n : ["cash", "mixed", "pair"].includes(trial) ? 1n : 0n;
  const direct = experiment === "direct" || experiment === "other";
  const sorted = direct
    ? []
    : [...users].sort((a, b) =>
        Buffer.compare(
          Buffer.from(c.e(a.signer.address)),
          Buffer.from(c.e(b.signer.address)),
        ),
      );
  const build = async (
    mode: number,
    index: number,
    more: ReturnType<typeof read>[],
  ) => {
    const s = await state();
    const data = payload("offset_wave", 93);
    data[8] = mode;
    data.writeUInt32LE(index, 9);
    data.writeBigUInt64LE(s.riskPolicyVersion, 13);
    data.writeBigUInt64LE(s.sequence, 21);
    data.set(c.e(B.signer.address), 29);
    data.set(c.e(cross), 61);
    return {
      programAddress: base.programAddress,
      data,
      accounts: [
        ...base.accounts!.slice(0, -2),
        read(marketState),
        write(risk),
        read(layout),
        write(g2),
        read(evidence),
        { address: owner.address, role: AccountRole.READONLY_SIGNER },
        read(role),
        ...pages.map(mode === 2 ? write : read),
        ...more,
      ],
    };
  };
  const group = async (i: number, points = sorted.slice(i, i + width)) =>
    build(
      i ? 1 : 0,
      i,
      points.flatMap((x) => [x.margin, x.position, x.record].map(read)),
    );
  let reviewMs = 0;
  if (!direct) {
    const blank = await c.read(g2);
    await send(
      "reject unordered owners",
      [await group(0, [sorted[1], sorted[0]])],
      [owner],
      6027,
    );
    assert.deepEqual(await c.read(g2), blank);
    const start = Date.now();
    const first = await group(0);
    await send("review first", [first], [owner]);
    await send("reject replay of review", [first], [owner], 6023);
    if (experiment === "control") {
      const second = await group(width);
      const { release } = await import("./gpr11.js");
      const moved = await release(c, f, pages);
      const partial = await c.read(g2);
      await send("review after cash release", [second], [owner], 6023);
      await send("retry stale page", [await group(width)], [owner], 6023);
      await send("restart with zero cursor", [await group(0)], [owner], 6023);
      assert.deepEqual(await c.read(g2), partial);
      if (process.env.RIVALT_GPR12 !== "restart")
        return { moved, stoppedAt: width };
      await send(
        "restart at committed cursor",
        [
          await build(
            0,
            width,
            sorted
              .slice(0, width)
              .flatMap((x) => [x.margin, x.position, x.record].map(read)),
          ),
        ],
        [owner],
      );
    }
    for (let i = width; i < users.length; i += width)
      await send("review batch", [await group(i)], [owner]);
    reviewMs = Date.now() - start;
  }
  const m = n / 3n,
    lots = 2n * n + 1n,
    total = lots + 1n,
    large = total - m,
    paid = 53n * n + 32n + added;
  const award = (paid * U) / total,
    big = (paid * U * large) / total,
    lock = (big + large - 1n) / large,
    dust = paid * U - award * m - big;
  let oldB = await ip(B.position);
  const wallet = await root();
  const destination: RiskPage = {
    market: id,
    shard: B.shard,
    side: "short",
    index: ((oldB.cash + 55n) * U + big) / (1312n * U),
  };
  const key = await riskPageAddress(destination);
  if (!(await c.h.read(key))) {
    for (const node of await riskDirectoryPath(destination))
      if (await c.h.read(node.address)) c.dirs.add(node.address);
    await c.prepare(destination);
  }
  const counters = await marketFeeCounters(market);
  const remaining = [
    write(B.position),
    write(B.record),
    read(B.margin),
    write(lane.receiverPosition),
    write(lane.receiverRecord),
    read(lane.receiver),
    read(lane.capacity),
    write(cross),
    write(record),
    read(c.marketState),
    read(c.risk),
    ...counters.map(read),
    write(key),
  ];
  const driver = hybrid ? await import("./gpr12.js") : undefined;
  const found = driver ? await driver.discover(c, id, pages) : undefined;
  const tail = found?.keys.map(read) ?? [];
  const seal = () =>
    build(2, direct ? (found?.count ?? 0) : users.length, [
      ...remaining,
      ...tail,
    ]);
  await f.refresh(55n);
  const stale = await seal();
  if (experiment === "other") {
    const before = await c.read(g2);
    await send("uncovered owner stays pending", [stale], [owner], 6027);
    assert.deepEqual(await c.read(g2), before);
    assert.equal((await state()).settlementStatus, 1);
    return { refused: true };
  }
  await f.refresh(60n);
  await send("reject stale close", [stale], [owner], 6023);
  await send("receiver recovered", [await seal()], [owner], 6033);
  await f.refresh(55n);
  if (trial === "pair") {
    // Same two roots, different live mark. A joint internal unit appears.
    const prior = await c.read(g2);
    await f.refresh(45n);
    await send("hold indivisible owner carry", [await seal()], [owner], 6012);
    assert.deepEqual(await c.read(g2), prior);
    assert.equal((await state()).settlementStatus, 1);
    await f.refresh(55n);
  }
  const ix = await seal();
  const omit = (k: Address) => ({
    ...ix,
    accounts: hybrid
      ? ix.accounts.map((a) => (a.address === k ? read(governance.address) : a))
      : ix.accounts.filter((a) => a.address !== k),
  });
  const snapshot = () =>
    Promise.all(
      [
        vault,
        ledger,
        journal,
        p.funds.insuranceVault,
        settlement,
        risk,
        evidence,
        g2,
        cross,
        record,
        B.position,
        B.record,
        lane.receiverPosition,
        lane.receiverRecord,
        ...pages,
        key,
      ].map((k) => c.read(k)),
    );
  const changes = [];
  const coverage = async () =>
    Promise.all(
      pages.map(async (k, i) => {
        const b = Buffer.from(await c.read(k)),
          tick = i < 2 ? 3 : 6;
        const off = 41 + 60 * tick;
        assert.equal(b.length, 41 + 72 * 64 + 8 + (hybrid ? 193 : 0));
        return [b.readUInt32LE(off), b.readUInt32LE(41 + 68 * 64 + 4 * tick)];
      }),
    );
  const covered = direct ? await coverage() : [];
  if (direct) {
    const { release } = await import("./gpr11.js");
    for (let i = 0; i < 3; i++) changes.push(await release(c, f, pages));
    oldB = await ip(B.position);
    assert.deepEqual(await coverage(), covered);
    assert.deepEqual(
      covered.map(([members, lower], j) => members - lower),
      pages.map((_, j) => Number(j === 2 + B.shard) + (found?.counts[j] ?? 0)),
    );
  }
  const before = await snapshot();
  const cold = await c.read(users[0].position);
  const initial = await f.cl();
  const rawRole = await c.read(role);
  if (found && driver) {
    assert.deepEqual(await driver.discover(c, id, pages), found);
    if (found.count) {
      if (trial === "many")
        await send(
          "over exact capacity",
          [await build(2, 7, [...remaining, ...tail])],
          [owner],
          6011,
        );
      await send(
        "omit exact tail",
        [await build(2, 0, remaining)],
        [owner],
        6027,
      );
      await send(
        "repeat exact witness",
        [await build(2, found.count, [...remaining, ...tail, tail[0]])],
        [owner],
        6008,
      );
      const ordinary = users[8];
      await send(
        "substitute certified long",
        [
          await build(2, 1, [
            ...remaining,
            ...[ordinary.margin, ordinary.position, ordinary.record].map(read),
          ]),
        ],
        [owner],
        6027,
      );
      assert.deepEqual(await snapshot(), before);
    }
  }
  await send("require all counters", [omit(counters[1])], [owner], 6013);
  await send("require complete wallet", [omit(c.risk)], [owner], 6027);
  await send("require survivor page", [omit(key)], [owner], 6022);
  await send("rollback repeated seal", [ix, ix], [owner], 6034);
  assert.deepEqual(await snapshot(), before);
  const compare = await driver?.fork(c, ix).catch((e) => {
    console.error("SVM fork failed", e);
    return undefined;
  });
  await send("atomic matched offset", [ix], [owner]);
  const lite = await compare?.();
  const after = await snapshot();
  await send("reject second offset", [ix], [owner], 6034);
  assert.deepEqual(await snapshot(), after);
  assert.deepEqual(await c.read(role), rawRole);
  assert.deepEqual(await c.read(users[0].position), cold);
  const changed = await f.cl();
  assert.equal(initial.activeAtoms - changed.activeAtoms, paid);
  assert.equal(changed.settlementAtoms - initial.settlementAtoms, paid);
  for (const j of [0, 2, 3, 6]) assert.deepEqual(after[j], before[j]);
  assert.equal((await state()).settlementStatus, 0);
  const now = await root();
  assert.deepEqual(now.slots[0], wallet.slots[0]);
  assert.deepEqual(
    [now.cash, now.slots[1].q, now.slots[1].basis],
    [233n, 1n, 55n * U],
  );
  const next = await ip(B.position),
    r = await ip(lane.receiverPosition);
  const raw = Buffer.from(await c.read(B.position));
  assert.deepEqual(
    [
      r.cash,
      r.core.q,
      r.core.trading,
      next.cash,
      next.core.q,
      next.core.basis,
      next.core.trading,
      i128(raw, raw.length - 16),
    ],
    [0n, 0n, 0n, oldB.cash, -1n, -55n * U, big, lock],
  );
  for (let j = 0; j < pages.length; j++) {
    const b = Buffer.from(await c.read(pages[j]));
    const i = 41 + (j < 2 ? 3 : 6) * 60;
    assert.equal(b.readUInt32LE(i), 0);
    assert.equal(b.readBigUInt64LE(i + 4), 3n);
    if (direct)
      assert.equal(b.readUInt32LE(41 + 68 * 64 + 4 * (j < 2 ? 3 : 6)), 0);
  }
  const cases = async (k: Address) => {
    const b = Buffer.from(await c.read(k));
    return Array.from({ length: 6 }, (_, i) => i128(b, b.length - 96 + 16 * i));
  };
  const terms = await cases(g2);
  assert.deepEqual(terms, [
    55n * U,
    0n,
    33n * total * U,
    paid * U - dust,
    33n * m * U,
    award * m,
  ]);
  assert.equal(
    v.getSettlementShardDecoder().decode(await c.read(settlement)).dustSubatoms,
    dust,
  );
  const result = {
    ...(found
      ? {
          trial,
          added,
          exceptions: found.count,
          hints: found.counts,
          tail: tail.length,
          lite: lite ?? null,
        }
      : {}),
    reviewMs,
    ...(direct ? { changes, covered } : { width }),
    large,
    lots,
    paid,
    award,
    big,
    lock,
    dust,
    terms,
    destination,
    prior: m * 24n,
    remainingWallet: now.cash,
  };
  const member = (
    u: typeof B,
    amount = 0n,
    signer = amount ? u.signer : c.payer,
  ): Instruction => {
    const normal = v.getCollectLossInstruction({ ...f.input(u), signer });
    const data = payload("resolve_member", 16);
    data.writeBigUInt64LE(amount, 8);
    const extra = [write(u.position), write(g2)];
    if (!amount)
      extra.push(read(pages[(users.indexOf(u) < Number(n) ? 0 : 2) + u.shard]));
    if (u !== B && users.indexOf(u) >= Number(n)) extra.push(write(evidence));
    if (u === B) extra.push(write(key));
    return { ...normal, accounts: [...normal.accounts, ...extra], data };
  };
  const small = users.at(-1)!;
  const project = member(small);
  await send(
    "rollback duplicate materialization",
    [project, project],
    [],
    6023,
  );
  await send("first older short", [project]);
  await send("reject repeat materialization", [project], [], 6023);
  const oldCash = (await ip(small.position)).cash;
  assert.equal(oldCash, 23n);
  const full = 24n + award / U;
  await send("owner required", [member(small, full, c.payer)], [], 6001);
  await send(
    "no rounding up",
    [member(small, full + 1n)],
    [small.signer],
    6012,
  );
  await send("pay protected and new", [member(small, full)], [small.signer]);
  await send("no repeat payout", [member(small, full)], [small.signer], 6012);
  const unlocked = (big - lock) / U;
  await send(
    "protect remaining lot",
    [member(B, unlocked + 1n)],
    [B.signer],
    6012,
  );
  await send("large partial award", [member(B, unlocked)], [B.signer]);
  assert.equal((await ip(B.position)).core.trading, big - unlocked * U);
  const later = users.slice(0, -1).reverse();
  for (let j = 0; j < later.length; j += 150) {
    await p.batch(
      "resolve",
      later
        .slice(j, j + 150)
        .map((u) => ({ payer: c.payer, signers: [], ixs: [member(u)] })),
    );
  }
  for (let j = Number(n); j < users.length - 1; j += 150) {
    await p.batch(
      "redeem",
      users
        .slice(j, Math.min(users.length - 1, j + 150))
        .map((u) => ({ payer: u.signer, signers: [], ixs: [member(u, full)] })),
    );
  }
  let residual = 0n;
  for (let j = 0; j < users.length; j += 40) {
    const rows = await c.main.rpc.call("getMultipleAccounts", [
      users.slice(j, j + 40).flatMap((u) => [u.position, u.record]),
      { encoding: "base64", commitment: "confirmed" },
    ]);
    for (let i = 0; i < rows.value.length; i += 2) {
      const short = j + i / 2 >= Number(n);
      const x = getV03IsolatedDecoder(7).decode(
        Buffer.from(rows.value[i].data[0], "base64"),
      );
      const r = v
        .getExecutionRecordDecoder()
        .decode(Buffer.from(rows.value[i + 1].data[0], "base64"));
      assert.deepEqual(
        [
          x.core.q,
          x.core.basis,
          x.core.funding,
          x.core.trading,
          x.cash,
          r.indexed,
        ],
        [0n, 0n, 0n, short ? award % U : 0n, short ? 23n + full : 0n, 0],
      );
      residual += x.core.trading;
    }
  }
  assert.deepEqual((await cases(g2)).slice(4), [0n, 0n]);
  assert.deepEqual((await cases(evidence)).slice(4), [0n, 0n]);
  const released = m * full + unlocked;
  const end = await f.cl();
  assert.equal(end.activeAtoms - changed.activeAtoms, released);
  assert.equal(changed.settlementAtoms - end.settlementAtoms, released);
  assert.equal(
    residual + big - unlocked * U + dust,
    (paid + 24n * m - released) * U,
  );
  assert.equal(
    await c.token(vault),
    Buffer.from(before[0]).readBigUInt64LE(64),
  );
  return { ...result, full, unlocked, released, residual };
}
