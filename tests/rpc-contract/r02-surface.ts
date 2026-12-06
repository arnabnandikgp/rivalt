import assert from "node:assert/strict";
import { appendFileSync, writeFileSync } from "node:fs";
import type { Instruction } from "@solana/kit";
import type { SurfaceBank } from "./r02-quote.js";
import {
  random,
  reference,
  rampLadder,
  rampSpline,
  stepLadder,
  shuffled,
  type Shape,
  type Terms,
  type Lane,
} from "../../research/r02/phase2/reference.js";

type Key = Awaited<ReturnType<SurfaceBank["key"]>>;
type SparseShape = { kind: "sparse"; bids: Shape["bids"]; asks: Shape["asks"] };
type Book = {
  lane: Key;
  pub: Key;
  shape: Shape | SparseShape;
  terms: Terms;
  state: Lane;
  seq: number;
  structure: number;
};
const initial: Terms = { anchor: 1000, long: 100, short: 100, ttl: 100000 };
const position: Lane = { inventory: 2, bidUsed: 2, askUsed: 1 };
const modes = ["ladder", "spline", "scalar", "batch"] as const;
type Mode = (typeof modes)[number];
const numeric = (n: number) => {
  const b = Buffer.alloc(4);
  b.writeUInt32LE(n);
  return b;
};
function encoded(shape: Shape | SparseShape) {
  const words = [...shape.bids, ...shape.asks].flatMap(([end, off, slope]) =>
    shape.kind === "spline" ? [end, off, slope] : [end, off],
  );
  return Buffer.concat([
    Buffer.of(
      shape.kind === "sparse" ? 2 : Number(shape.kind === "spline"),
      shape.bids.length,
      shape.asks.length,
    ),
    ...words.map(numeric),
  ]);
}
function points(data: Buffer) {
  assert(data.length >= 8 && (data.length - 8) % 24 === 0);
  const items = [];
  for (let i = 8; i < data.length; i += 24) {
    assert(
      data[i + 16] <= 1 && data.subarray(i + 17, i + 24).every((x) => x === 0),
    );
    items.push({
      lots: Number(data.readBigUInt64LE(i)),
      gross: data.readBigUInt64LE(i + 8).toString(),
      unavailable: data[i + 16] === 1,
    });
  }
  return items;
}
export async function runSurfaceResearch(c: SurfaceBank) {
  const {
    ix,
    u,
    read,
    send,
    setup,
    owner,
    updater,
    trader,
    governance,
    gateway,
    rows,
  } = c;
  const addr = gateway.address,
    canonical = rows[0],
    context = rows[1];
  let nonce = 0;
  const events: Record<string, unknown>[] = [];
  async function action(
    label: string,
    ins: Instruction[],
    signers: Key[],
    fault?: RegExp,
    budget = 1_400_000,
  ) {
    const answer = await send(label, ins, signers, budget, fault);
    setup.push(answer.metric);
    return answer;
  }
  const shapeBody = (tag: number, seq: number, s: Shape | SparseShape, t: Terms) =>
    Buffer.concat([
      Buffer.of(tag),
      ...[seq, t.anchor, t.ttl, t.long, t.short].map(u),
      encoded(s),
    ]);
  const replace = (b: Book, s: Shape | SparseShape, t: Terms, signer: Key = owner) =>
    ix(
      addr,
      [
        [signer.address, 2],
        [b.pub.address, 1],
      ],
      shapeBody(9, b.seq, s, t),
    );
  const anchorIx = (b: Book, anchor: number, seq = b.seq, actor = updater) =>
    ix(
      addr,
      [
        [actor.address, 2],
        [b.pub.address, 1],
      ],
      Buffer.concat([Buffer.of(10), u(seq), u(anchor)]),
    );
  async function open(
    name: string,
    shape: Shape | SparseShape,
    terms: Terms,
    state: Lane,
  ): Promise<Book> {
    const lane = await c.key("r022-lane-" + name),
      pub = await c.key("r022-pub-" + name);
    await action(
      "open lane " + name,
      [
        c.create(lane, addr, 144),
        ix(
          addr,
          [
            [governance.address, 2],
            [owner.address, 2],
            [lane.address, 3],
          ],
          Buffer.concat([
            Buffer.of(0),
            c.bytes(c.market.address),
            ...[state.inventory, state.bidUsed, state.askUsed].map(u),
          ]),
        ),
      ],
      [governance, owner, lane],
    );
    const initialize = ix(
      addr,
      [
        [governance.address, 2],
        [owner.address, 2],
        [updater.address, 0],
        [lane.address, 1],
        [pub.address, 3],
      ],
      shapeBody(8, 0, shape, terms),
    );
    await action(
      "bind " + name,
      [c.create(pub, addr, 184 + encoded(shape).length - 3), initialize],
      [governance, owner, pub],
    );
    return {
      lane,
      pub,
      shape,
      terms: { ...terms },
      state,
      seq: 1,
      structure: 1,
    };
  }
  const query = (
    b: Book,
    ask: boolean,
    sizes: number[],
    group: number,
    op = 11,
    epoch = b.structure,
    total = 64,
  ) => {
    const data = Buffer.from(c.job(canonical, false, ask, sizes, group).data!);
    data[0] = op;
    data.writeBigUInt64LE(BigInt(epoch), 28);
    data.writeBigUInt64LE(BigInt(total), 36);
    return ix(
      addr,
      [
        [trader.address, 2],
        [b.lane.address, 0],
        [b.pub.address, 0],
      ],
      data,
    );
  };
  const expected = (b: Book, ask: boolean, sizes: number[]) =>
    sizes.map((q) => {
      if (b.shape.kind !== "sparse") return reference(b.shape, b.terms, b.state, ask, q);
      const levels=ask?b.shape.asks:b.shape.bids, point=levels.find(r=>r[0]===q);
      const cap=ask?b.terms.short+b.state.inventory:b.terms.long-b.state.inventory;
      const live=point && q<=cap && q+(ask?b.state.askUsed:b.state.bidUsed)<=levels.at(-1)![0];
      return {lots:q,gross:live?String(q*b.terms.anchor+(ask?point![1]:-point![1])):"0",unavailable:!live};
    });
  async function checked(
    label: string,
    b: Book,
    ask: boolean,
    sizes: number[],
    total = 64,
    budget = 1_400_000,
  ) {
    const ret = await action(
      "quote/" + label,
      [query(b, ask, sizes, ++nonce, 11, b.structure, total)],
      [trader],
      undefined,
      budget,
    );
    const got = points(ret.result);
    assert.deepEqual(got, expected(b, ask, sizes));
    events.push({ label, ask, points: got, sig: ret.metric.signature });
    return ret;
  }
  if (process.env.R02_PHASE === "4") {
    const { measureRouting } = await import("./r02-routing.js");
    const peer = {
      ...rows[2]!,
      producer: canonical.producer,
      data: canonical.data,
    };
    await c.onboard(canonical);
    await c.onboard(peer);
    const books: Book[] = [];
    for (let j = 0; j < 8; j++)
      books.push(await open("r024-" + j, rampSpline, initial, position));
    const ladder = await open("r024-ladder", rampLadder, initial, position);
    const sizes = [1, 2, 4, 6, 8, 12, 32];
    const sparse = await open(
      "r024-sparse",
      {
        kind: "sparse",
        asks: sizes.map((z) => [z, (z * (z + 3)) / 2, 0]),
        bids: sizes.map((z) => [z, (z * (z + 5)) / 2, 0]),
      },
      initial,
      position,
    );
    if (process.env.R02_FAILURES === "1") {
      const mixed = async (
        family: number,
        epoch: number,
        expected?: RegExp,
      ) => {
        const bindings = [
          query(books[0]!, true, [1], 60010 + epoch, 11, epoch),
          query(books[1]!, true, [1], 60020 + epoch, 11, epoch),
        ];
        const pair =
          family < 2
            ? bindings
            : [
                bindings[0]!,
                c.job(
                  canonical,
                  family === 3,
                  true,
                  [1],
                  60030 + epoch,
                  1,
                  epoch,
                ),
              ];
        const req = Buffer.from(pair[0]!.data!).subarray(0, 76);
        req.writeBigUInt64LE(12n, 36);
        req.writeBigUInt64LE(13000n, 60);
        req.writeBigUInt64LE(4n, 68);
        const data = Buffer.concat([
          Buffer.from([16, 2, 2, 2, 8, 1, 12, 8, 3, 3]),
          req,
          Buffer.from([1, family, 12, 0, 0, 12, 6, 6]),
        ]);
        const r = await c.send(
          "quote/r024-availability-" + family + "-" + epoch,
          [
            {
              programAddress: addr,
              accounts: pair.flatMap((x) => [...x.accounts!]),
              data,
            },
          ],
          [trader],
          1400000,
          expected,
        );
        if (!r.metric.err)
          assert.equal(Number(r.result.readBigUInt64LE(7 * 8)), 12054 + 3);
        appendFileSync(
          c.resultFile,
          JSON.stringify({
            source: c.source,
            runtime: c.runtime,
            family,
            epoch,
            ...r.metric,
          }) + "\n",
        );
      };
      for (const f of [1, 2, 3]) await mixed(f, 1);
      await action(
        "owner selects published live refusal state",
        [c.publication(canonical, c.owner, 5, 1, 1)],
        [owner],
      );
      for (const b of books.slice(0, 2))
        await action(
          "owner binds current generation",
          [replace(b, b.shape, b.terms)],
          [owner],
        );
      await mixed(1, 2);
      for (const f of [2, 3]) await mixed(f, 2, /0x2e|Custom.*46/i);
      return;
    }
    await measureRouting(
      c,
      (family, j, buy, nonce) => {
        if (family === 2 || family === 3)
          return c.job(
            j === 0 ? canonical : peer,
            family === 3,
            buy,
            [1],
            nonce,
          );
        return query(
          family === 4 ? sparse : family === 0 ? ladder : books[j]!,
          buy,
          [1],
          nonce,
        );
      },
      async (anchor, seq) => {
        await action(
          "R02.4 live anchor " + anchor,
          [anchorIx(books[0]!, anchor, seq)],
          [updater],
        );
      },
    );
    return;
  }
  if (process.env.R02_PHASE === "3") {
    const {measureAdmission, measureMixed} = await import("./r02-admission.js");
    // Independent owners and publications can register the same approved producer.
    const peer = {...rows[2]!, producer: canonical.producer, data: canonical.data};
    await c.onboard(canonical);
    await c.onboard(peer);
    const bindingBooks: Book[][] = [];
    for (const [i, shape] of [rampLadder, rampSpline].entries()) {
      bindingBooks.push([
        await open("r023-" + i + "-a", shape, initial, position),
        await open("r023-" + i + "-b", shape, initial, position),
      ]);
    }
    await measureAdmission(c, (family, buy, group) => family < 2
      ? bindingBooks[family]!.map(b => query(b,buy,[1,2,3,4],group))
      : [canonical, peer].map(r => c.job(r,family===3,buy,[1,2,3,4],group)));
    await c.onboard(context, 2);
    await measureMixed(c, canonical, context);
    return;
  }
  if (process.env.R02_BOOK === "cap-edge") {
    // A one-lot reduction from +102 still ends above the long cap (+100).
    // Both the canonical producer and binding publication use directional capacity.
    const held = { ...position, inventory: 102 };
    await c.onboard(canonical, held.inventory);
    const book = await open("cap-edge", rampSpline, initial, held);
    const adapter = c.kit(canonical).update(await c.snapshot(canonical));
    for (const ask of [true, false]) {
      const sizes = [1, 2, 4];
      await checked("cap edge binding", book, ask, sizes);
      for (const batch of [false, true]) {
        const r = await action(
          "quote/cap edge " + batch + " " + ask,
          [c.job(canonical, batch, ask, sizes, ++nonce)],
          [trader],
        );
        const at = r.result.readBigUInt64LE();
        const observed = points(r.result);
        const preview = adapter
          .quoteMany(ask, at, sizes)
          .map((point) => ({ ...point, gross: String(point.gross) }));
        assert.deepEqual(observed, preview);
        assert.deepEqual(observed, expected(book, ask, sizes));
        events.push({
          label: batch ? "batch" : "scalar",
          ask,
          points: observed,
          sig: r.metric.signature,
        });
      }
    }
    writeFileSync(c.out + "/cases.json", JSON.stringify(events, null, 2));
    return;
  }
  await c.onboard(canonical);
  await c.onboard(context);
  const steps = process.env.R02_BOOK === "steps";
  const first = steps ? stepLadder : rampLadder,
    second = steps ? { ...stepLadder, kind: "spline" as const } : rampSpline;
  const ladder = await open(
    steps ? "step-ladder" : "ramp-ladder",
    first,
    initial,
    position,
  );
  const spline = await open(
    steps ? "step-spline" : "ramp-spline",
    second,
    initial,
    position,
  );
  let liveSeq = 1;
  for (const n of [1, 4, 8, 16, 32])
    for (const ask of [false, true]) {
      const sizes = Array.from({ length: n }, (_, i) => i + 1);
      const live = c.job(canonical, true, ask, sizes, ++nonce);
      const data = Buffer.from(live.data!);
      data[0] = 14;
      const ins = {
        ...live,
        data,
        accounts: [
          ...live.accounts!,
          ...query(ladder, ask, sizes, nonce).accounts!.slice(1),
          ...query(spline, ask, sizes, nonce).accounts!.slice(1),
        ],
      };
      const r = await action(
        "quote/four-way same bank " + n + " " + ask,
        [ins],
        [trader],
      );
      assert.deepEqual(points(r.result), expected(spline, ask, sizes));
    }
  const reps = Number(process.env.R02_REPS ?? 30);
  assert(Number.isInteger(reps) && reps >= 1);
  for (let rep = -1; rep < reps; rep++) {
    const seed = (0x23c195 + (rep + 1) * 7919) >>> 0,
      next = random(seed);
    const anchor = 900 + (next() % 201);
    await action(
      "synchronize anchors " + rep,
      [
        anchorIx(ladder, anchor),
        anchorIx(spline, anchor),
        c.publication(canonical, updater, 5, liveSeq, 0, 100000, anchor),
      ],
      [updater],
    );
    liveSeq++;
    for (const b of [ladder, spline]) {
      b.seq++;
      b.terms.anchor = anchor;
    }
    for (const width of shuffled(
      steps && c.runtime !== "litesvm" ? [8] : [1, 4, 8, 16, 32],
      next,
    )) {
      const ask = (rep + width) % 2 === 0;
      const sizes =
        rep % 2 === 0
          ? Array.from({ length: width }, (_, i) => i + 1)
          : shuffled(
              Array.from({ length: 48 }, (_, i) => i + 1),
              next,
            )
              .slice(0, width)
              .sort((a, b) => a - b);
      const group = ++nonce;
      const wanted = expected(spline, ask, sizes);
      assert.deepEqual(wanted, expected(ladder, ask, sizes));
      for (const mode of shuffled<Mode>([...modes], next)) {
        const binding = mode === "ladder" || mode === "spline";
        const ins = binding
          ? query(mode === "ladder" ? ladder : spline, ask, sizes, group)
          : c.job(canonical, mode === "batch", ask, sizes, group);
        const r = await send(
          "quote/phase2/" + mode + "/" + group,
          [ins],
          [trader],
        );
        const got = points(r.result);
        assert.deepEqual(got, wanted);
        const consumed = r.logs.flatMap((line) => {
          const m = line.match(
            /^Program (\S+) consumed (\d+) of \d+ compute units$/,
          );
          return m?.[1] === canonical.producer.address ? [Number(m[2])] : [];
        });
        const count = binding ? 0 : mode === "scalar" ? width : 1;
        if (consumed.length !== count)
          assert(
            c.runtime === "surfpool" &&
              width === 32 &&
              mode === "scalar" &&
              r.logs.some((l) => /truncat/i.test(l)),
          );
        assert.equal(r.metric.writable.length, 1);
        assert.equal(r.metric.readonly.length, binding ? 4 : 7);
        const record = {
          commit: c.source,
          group,
          seed,
          rep,
          runtime: c.runtime,
          mode,
          ask,
          width,
          sizes,
          anchor,
          inventory: 2,
          bidUsed: 2,
          askUsed: 1,
          slot: Number(r.result.readBigUInt64LE()),
          points: got,
          producerCalls: count,
          producerCU: consumed,
          completeMeters: consumed.length === count,
          responseBytes: r.result.length,
          signedLots: 64,
          signedLimit: 100000,
          signedFee: 20,
          executedLegs: 0,
          ...r.metric,
        };
        appendFileSync(c.resultFile, JSON.stringify(record) + "\n");
      }
    }
  }
  if (steps) {
    // Rebind the same changed four-level curve on each representation. The live
    // producer really reads the changed offset from its own 16-byte publication.
    const oldBid = await checked(
      "steps before level reprice",
      ladder,
      false,
      [12, 24, 32],
    );
    for (const [name, b] of [
      ["ladder", ladder],
      ["spline", spline],
    ] as const) {
      const revised: Shape | SparseShape = {
        ...b.shape,
        bids: b.shape.bids.map(
          ([end, offset, slope]) => [end, offset + 2, slope] as const,
        ),
      };
      await action(
        "step structural reprice " + name,
        [replace(b, revised, b.terms)],
        [owner],
      );
      b.shape = revised;
      b.seq++;
      b.structure++;
      const changed = await checked(
        "steps after level reprice " + name,
        b,
        false,
        [12, 24, 32],
      );
      assert.notDeepEqual(points(changed.result), points(oldBid.result));
    }
    const live = c.publication(
      canonical,
      owner,
      5,
      liveSeq,
      0,
      100000,
      ladder.terms.anchor,
    );
    const data = Buffer.from(live.data!);
    for (const idx of [27, 29, 31, 33]) data[idx] += 2;
    await action("step structural reprice live", [{ ...live, data }], [owner]);
    for (const batch of [false, true]) {
      const ret = await action(
        "quote/steps after level reprice live " + batch,
        [c.job(canonical, batch, false, [12, 24, 32], ++nonce, 1, 2)],
        [trader],
      );
      assert.deepEqual(
        points(ret.result),
        expected(ladder, false, [12, 24, 32]),
      );
    }
    writeFileSync(c.out + "/cases.json", JSON.stringify(events, null, 2));
    return;
  }
  for (const [name, b] of [
    ["ladder", ladder],
    ["spline", spline],
  ] as const) {
    for (const op of [12, 13])
      for (const width of [1, 8, 32]) {
        const sizes = Array.from({ length: width }, (_, i) => i + 1);
        const r = await action(
          "decode " + name + " " + op + " " + width,
          [query(b, true, sizes, ++nonce, op)],
          [trader],
        );
        if (op === 13) assert.equal(r.result.readBigUInt64LE(), 64n);
      }
    const pre = await read(b.pub.address);
    await action(
      "unauthorized anchor " + name,
      [anchorIx(b, 1011, b.seq, trader)],
      [trader],
      /0x41|Custom.*65/i,
    );
    await action(
      "stale write " + name,
      [anchorIx(b, 1011, b.seq - 1)],
      [updater],
      /0x41|Custom.*65/i,
    );
    await action(
      "invalid bid boundary " + name,
      [anchorIx(b, 64)],
      [updater],
      /0x3f|Custom.*63/i,
    );
    await action(
      "updater cannot change structure " + name,
      [replace(b, b.shape, b.terms, updater)],
      [updater],
      /0x41|Custom.*65/i,
    );
    assert.deepEqual(await read(b.pub.address), pre);
    const original = query(b, true, [4], ++nonce),
      signedOriginal = await c.sign([original], [trader], 400000);
    const update = [anchorIx(b, 1011)];
    const signedUpdate = await c.sign(update, [updater], 1_400_000, false);
    const r = await send(
      "anchor only " + name,
      update,
      [updater],
      1_400_000,
      undefined,
      signedUpdate,
    );
    setup.push(r.metric);
    b.seq++;
    b.terms.anchor = 1011;
    const landed = await send(
      "quote/presigned before reprice " + name,
      [original],
      [trader],
      400000,
      undefined,
      signedOriginal,
    );
    assert.deepEqual(points(landed.result), expected(b, true, [4]));
    setup.push(landed.metric);
    const after = await read(b.pub.address);
    assert.deepEqual(pre.subarray(128), after.subarray(128));
    assert.equal(after.readBigUInt64LE(112), BigInt(b.seq));
    events.push({
      label: r.metric.label,
      changedDataBytes: after.filter((v, i) => v !== pre[i]).length,
      sequence: b.seq,
      structure: b.structure,
    });
    await checked("live anchor " + name, b, false, [1, 7, 16, 62, 63, 64]);
    // Invalid publication must also roll back a valid write to another book earlier in the transaction.
    const other = b === ladder ? spline : ladder,
      saved = await read(other.pub.address);
    const invalid: Shape | SparseShape = {
      ...b.shape,
      bids: [
        [1, 3, 0],
        [1, 4, 0],
      ],
    };
    await action(
      "rollback malformed shape " + name,
      [anchorIx(other, 1013), replace(b, invalid, b.terms)],
      [updater, owner],
      /0x3d|0x3c|Custom.*6[01]/i,
    );
    assert.deepEqual(await read(other.pub.address), saved);
    assert.deepEqual(await read(b.pub.address), after);
    const revised: Shape | SparseShape = {
      ...b.shape,
      asks: b.shape.asks.map(
        ([end, off, slope]) => [end, off + 1, slope] as const,
      ),
    };
    await action(
      "full structural reprice " + name,
      [replace(b, revised, { ...b.terms, anchor: 1012 })],
      [owner],
    );
    b.seq++;
    b.structure++;
    b.terms.anchor = 1012;
    b.shape = revised;
    await action(
      "stale shape quote " + name,
      [query(b, true, [4], ++nonce, 11, b.structure - 1)],
      [trader],
      /0x43|Custom.*67/i,
    );
    await checked("fresh structural quote " + name, b, true, [4, 9, 32]);
  }
  await action(
    "standalone live delegated reprice",
    [c.publication(canonical, updater, 5, liveSeq, 0, 100000, 1012)],
    [updater],
  );
  liveSeq++;
  // Quote the live nonlinear fixture on both sides at its real landing slot.
  for (const ask of [false, true])
    for (const sizes of [
      [1, 2, 3, 4, 5, 6, 7, 8],
      [14, 15, 21, 28, 32, 56, 62, 63],
    ]) {
      const r = await action(
        "quote/live sparse " + ask + " " + sizes[0],
        [c.job(context, true, ask, sizes, ++nonce)],
        [trader],
      );
      const sdk = c.kit(context).update(await c.snapshot(context)),
        slot = r.result.readBigUInt64LE();
      assert.deepEqual(
        points(r.result),
        sdk
          .quoteMany(ask, slot, sizes)
          .map((p) => ({ ...p, gross: String(p.gross) })),
      );
      events.push({
        label: r.metric.label,
        ask,
        slot: Number(slot),
        points: points(r.result),
        sig: r.metric.signature,
      });
    }
  // Put the exact canonical comparator into its ordinary, owner-authorized refusal state.
  // The published B authorization remains separately active for the same maker and market.
  const failureIx = c.publication(canonical, owner, 5, liveSeq, 1);
  await action("canonical structural change to refusal", [failureIx], [owner]);
  for (const batch of [false, true])
    await action(
      "canonical refuses " + (batch ? "batch" : "scalar"),
      [c.job(canonical, batch, true, [1, 4, 8, 16], ++nonce, 1, 2)],
      [trader],
      /0x2e|Custom.*46/i,
    );
  await checked(
    "ladder independent of canonical failure",
    ladder,
    true,
    [1, 4, 8, 16],
  );
  await checked(
    "spline independent of canonical failure",
    spline,
    true,
    [1, 4, 8, 16],
  );
  await action(
    "restore canonical executable",
    [c.publication(canonical, owner, 5, ++liveSeq)],
    [owner],
  );
  await action(
    "live producer failure mode",
    [c.publication(context, owner, 5, 1, 1)],
    [owner],
  );
  await action(
    "live producer refuses",
    [c.job(context, true, true, [1], ++nonce, 1, 2)],
    [trader],
    /0x2e|Custom.*46/i,
  );
  await checked(
    "binding survives unavailable executable",
    spline,
    true,
    [1, 4, 8, 16],
  );
  await action(
    "same 15k budget live scalar",
    [c.job(canonical, false, true, [1, 4, 8, 16], ++nonce, 1, 3)],
    [trader],
    /exceeded|computationalbudget/i,
    15000,
  );
  await checked(
    "same 15k budget binding",
    spline,
    true,
    [1, 4, 8, 16],
    64,
    15000,
  );
  const heavy = await action(
    "scalar runs out during repeated valid CPI",
    [c.job(canonical, false, true, [1, 4, 8, 16, 24, 32], ++nonce, 1, 3)],
    [trader],
    /exceeded|computationalbudget/i,
    40000,
  );
  assert(
    heavy.logs.some(
      (l) => l.includes(canonical.producer.address) && l.includes("invoke"),
    ),
  );
  const foreign = query(ladder, true, [1], ++nonce);
  await action(
    "refuse mismatched lane and surface",
    [
      {
        ...foreign,
        accounts: foreign.accounts!.map((a, i) =>
          i === 2 ? { ...a, address: spline.pub.address } : a,
        ),
      },
    ],
    [trader],
    /0x42|Custom.*66/i,
  );

  const large = await open(
    "wide-spline",
    { kind: "spline", bids: [[100000000, 0, 0]], asks: [[100000000, 0, 0]] },
    { anchor: 999999999, ttl: 100000, long: 100000000, short: 100000000 },
    { inventory: 0, bidUsed: 0, askUsed: 0 },
  );
  for (const ask of [false, true])
    await checked(
      "large exact " + ask,
      large,
      ask,
      [1, 100, 1000, 10000, 99999999, 100000000],
      200000000,
    );
  const independent = await open(
    "asymmetric",
    {
      kind: "spline",
      bids: [
        [4, 2, 1],
        [11, 8, 2],
      ],
      asks: [
        [3, 1, 0],
        [12, 7, 1],
      ],
    },
    { ...initial, long: 3, short: 2 },
    { inventory: 2, bidUsed: 2, askUsed: 1 },
  );
  for (const ask of [false, true])
    await checked(
      "asymmetric cap and reversal " + ask,
      independent,
      ask,
      [1, 2, 3, 4, 5, 10],
    );
  const stepped = await open(
    "stepped",
    {
      kind: "ladder",
      bids: [
        [4, 2, 0],
        [11, 10, 0],
      ],
      asks: [
        [3, 1, 0],
        [13, 7, 0],
      ],
    },
    initial,
    position,
  );
  for (const ask of [false, true])
    await checked(
      "asymmetric ladder " + ask,
      stepped,
      ask,
      [1, 2, 3, 4, 8, 10, 12, 13],
    );
  const shortTerms = { ...stepped.terms, ttl: 1 };
  await action(
    "short TTL structural write",
    [replace(stepped, stepped.shape, shortTerms)],
    [owner],
  );
  stepped.seq++;
  stepped.structure++;
  await c.waitAfter(
    (await read(stepped.pub.address)).readBigUInt64LE(120) + 1n,
  );
  await action(
    "expired binding publication",
    [query(stepped, true, [1], ++nonce)],
    [trader],
    /0x43|Custom.*67/i,
  );
  // Standalone update actions measure signing, account locks, and bytes independently
  // from the synchronized setup updates used for the quote comparison.
  let canonicalSequence = Number(
    (await read(canonical.pub.address)).readBigUInt64LE(80),
  );
  const preCapital = await Promise.all(
    [canonical.lane, ladder.lane, spline.lane].map((k) => read(k.address)),
  );
  for (let trial = -1; trial < reps; trial++) {
    const next = random(0x4619 + (trial + 1) * 139);
    const base = 1050 + trial;
    for (const family of shuffled(["ladder", "spline", "live"], next)) {
      const book = family === "ladder" ? ladder : spline;
      const baseShape = family === "ladder" ? rampLadder : rampSpline;
      for (const update of shuffled(["anchor", "shape"], next)) {
        const label = "reprice/" + family + "/" + update + "/" + trial;
        if (family === "live") {
          const actor = update === "anchor" ? updater : owner;
          const ins = c.publication(
            canonical,
            actor,
            5,
            canonicalSequence,
            0,
            100000,
            base,
          );
          const data = Buffer.from(ins.data!);
          // Preserve the current structural bytes on an ordinary update.
          const prior = await read(canonical.pub.address);
          data.set(prior.subarray(112, 128), 26);
          if (update === "shape") data[26] = prior[112] === 250 ? 251 : 250;
          await action(label, [{ ...ins, data }], [actor]);
          canonicalSequence++;
        } else if (update === "anchor") {
          await action(label, [anchorIx(book, base)], [updater]);
          book.seq++;
          book.terms.anchor = base;
        } else {
          const premium = (trial + 2) % 2;
          const shape: Shape = {
            ...baseShape,
            bids: baseShape.bids.map(
              ([end, off, slope]) => [end, off + premium, slope] as const,
            ),
          };
          await action(label, [replace(book, shape, book.terms)], [owner]);
          book.seq++;
          book.structure++;
          book.shape = shape;
        }
      }
    }
  }
  const postCapital = await Promise.all(
    [canonical.lane, ladder.lane, spline.lane].map((k) => read(k.address)),
  );
  assert.deepEqual(postCapital, preCapital);
  writeFileSync(c.out + "/cases.json", JSON.stringify(events, null, 2));
}
