import assert from "node:assert/strict";
import { appendFileSync } from "node:fs";
import type { Instruction } from "@solana/kit";
import { random, shuffled } from "../../research/r02/phase2/reference.js";
import type { SurfaceBank } from "./r02-quote.js";

// Batches of four independent exact quantities at each of two registered lanes.
// Timing is per transaction. No live collateral or mutable financial accounts.
function enumerate(book: number[][], buy: boolean) {
  const alternatives = [];
  for (let first = 0; first <= 4; first++) {
    const second = 4 - first,
      d = buy ? -1 : 1;
    if (Math.abs(2 + d * first) > 4 || Math.abs(2 + d * second) > 5) continue;
    if ((first && !book[0]![first - 1]) || (second && !book[1]![second - 1]))
      continue;
    const gross =
      (first ? book[0]![first - 1]! : 0) + (second ? book[1]![second - 1]! : 0);
    const fee = Math.ceil(gross / 5000);
    alternatives.push({
      first,
      gross,
      fee,
      net: gross + (buy ? fee : -fee),
      legs: Number(first > 0) + Number(second > 0),
    });
  }
  alternatives.sort(
    (a, b) =>
      (buy ? a.net - b.net : b.net - a.net) ||
      a.legs - b.legs ||
      b.first - a.first,
  );
  return { expected: alternatives[0]!, count: alternatives.length };
}

export async function measureAdmission(
  c: SurfaceBank,
  queries: (family: number, buy: boolean, nonce: number) => Instruction[],
) {
  const reps = Number(process.env.R02_REPS ?? 30);
  assert(Number.isInteger(reps) && reps >= 0 && reps <= 1000);
  for (let rep = -1; rep < reps + 3; rep++) {
    const randomize = random(0x721a8 + rep + 1);
    const rows = rep < reps ? 8 : [1, 4, 16][rep - reps]!;
    const buy = rep % 2 !== 0;
    const seed = (rep + 1) % 256;
    const sizes = [1, 2, 3, 4];
    const prices = sizes.map((q) =>
      Array.from(
        { length: q },
        (_, i) => 1000 + (buy ? 1 : -1) * (1 + (buy ? 1 : 2) + i),
      ).reduce((a, b) => a + b),
    );
    const vector = [...prices, ...prices];
    const cap = buy ? 4100 : 3800;
    const { expected, count } = enumerate([prices, prices], buy);
    for (const family of shuffled([0, 1, 2, 3], randomize)) {
      const pair = queries(family, buy, 100 + rep);
      const request = Buffer.from(pair[0]!.data!);
      assert.deepEqual(request, Buffer.from(pair[1]!.data!));
      request.writeBigUInt64LE(4n, 36);
      request.writeBigUInt64LE(BigInt(cap), 60);
      request.writeBigUInt64LE(3n, 68);
      // The common finance-only control is recorded once per group.
      const stages = family === 0 ? [0, 1, 2, 3] : [0, 2, 3];
      for (const stage of shuffled(stages, randomize)) {
        const accounts =
          stage === 1
            ? [pair[0]!.accounts![0]!]
            : pair.flatMap((q) => [...q.accounts!]);
        const data = Buffer.concat([
          Buffer.of(15, stage, family, rows, seed),
          request,
          ...vector.map((v) => c.u(stage === 1 ? v : 0)),
        ]);
        const r = await c.send(
          "quote/finance-" + family + "-" + stage + "-" + rep,
          [{ programAddress: c.gateway.address, accounts, data }],
          [c.trader],
        );
        const words = Array.from({ length: r.result.length / 8 }, (_, i) =>
          Number(r.result.readBigUInt64LE(8 * i)),
        );
        assert.deepEqual(words.slice(0, 8), vector);
        if (stage !== 0) {
          assert.deepEqual(words.slice(8, 13), [
            expected.first,
            expected.gross,
            expected.fee,
            expected.net,
            count,
          ]);
          assert.equal(words[18], stage === 3 ? 5 : 1);
        }
        assert.equal(r.metric.writable.length, 1);
        const calls = r.logs.filter(
          (l) =>
            l.includes(c.rows[0]!.producer.address) && l.includes("invoke"),
        ).length;
        assert.equal(
          calls,
          stage === 1 || family < 2 ? 0 : family === 2 ? 8 : 2,
        );
        appendFileSync(
          c.resultFile,
          JSON.stringify({
            source: c.source,
            runtime: c.runtime,
            rep,
            rows,
            seed,
            buy,
            family,
            stage,
            words,
            calls,
            ...r.metric,
          }) + "\n",
        );
      }
    }
  }
}

// These live prices can change with the slot. Rank the exact matrix returned by each transaction.
export async function measureMixed(
  c: SurfaceBank,
  canonical: SurfaceBank["rows"][number],
  other: SurfaceBank["rows"][number],
) {
  for (const buy of [false, true])
    for (const family of [2, 3])
      for (const stage of [2, 3]) {
        const pair = [canonical, other].map((r) =>
          c.job(
            r,
            family === 3,
            buy,
            [1, 2, 3, 4],
            8500 + stage + 10 * family + Number(buy) * 100,
          ),
        );
        const request = Buffer.from(pair[0]!.data!);
        request.writeBigUInt64LE(4n, 36);
        request.writeBigUInt64LE(buy ? 4100n : 3800n, 60);
        request.writeBigUInt64LE(3n, 68);
        const ix = {
          programAddress: c.gateway.address,
          accounts: pair.flatMap((q) => [...q.accounts!]),
          data: Buffer.concat([
            Buffer.of(15, stage, family, 8, 1),
            request,
            Buffer.alloc(64),
          ]),
        };
        const r = await c.send(
          "quote/mixed-r023-" + family + "-" + stage + "-" + buy,
          [ix],
          [c.trader],
        );
        const words = Array.from({ length: r.result.length / 8 }, (_, i) =>
          Number(r.result.readBigUInt64LE(i * 8)),
        );
        assert.equal(words[6], 0);
        assert(words[7]! > 0);
        const { expected: e, count } = enumerate(
          [words.slice(0, 4), words.slice(4, 8)],
          buy,
        );
        assert.deepEqual(words.slice(8, 13), [
          e.first,
          e.gross,
          e.fee,
          e.net,
          count,
        ]);
        appendFileSync(
          c.resultFile,
          JSON.stringify({
            runtime: c.runtime,
            source: c.source,
            mixed: true,
            buy,
            family,
            stage,
            words,
            ...r.metric,
          }) + "\n",
        );
      }
}

export async function measureClassification(c: SurfaceBank) {
  for (let rep = -1; rep < 30; rep++) {
    const buy = rep % 2 !== 0,
      rows = 8,
      seed = rep + 1;
    const prices = [1, 2, 3, 4].map((q) =>
      Array.from(
        { length: q },
        (_, i) => 1000 + (buy ? 1 : -1) * (1 + (buy ? 1 : 2) + i),
      ).reduce((a, b) => a + b),
    );
    const { count, expected: e } = enumerate([prices, prices], buy);
    for (const stage of shuffled([1, 4], random(seed + 2509))) {
      const live = c.job(c.rows[0]!, true, buy, [1, 2, 3, 4], 9000 + seed);
      const req = Buffer.from(live.data!);
      req.writeBigUInt64LE(4n, 36);
      req.writeBigUInt64LE(buy ? 4100n : 3800n, 60);
      req.writeBigUInt64LE(3n, 68);
      const data = Buffer.concat([
        Buffer.of(15, stage, 3, rows, seed),
        req,
        ...[...prices, ...prices].map(c.u),
      ]);
      const r = await c.send(
        "quote/classification-" + rep + "-" + stage,
        [{ ...live, accounts: [live.accounts![0]!], data }],
        [c.trader],
      );
      const words = Array.from({ length: r.result.length / 8 }, (_, i) =>
        Number(r.result.readBigUInt64LE(i * 8)),
      );
      assert.equal(words[12], count);
      assert.equal(words[18], stage === 1 ? 1 : 0);
      assert.deepEqual(
        words.slice(8, 12),
        stage === 1 ? [e.first, e.gross, e.fee, e.net] : [0, 0, 0, 0],
      );
      appendFileSync(
        c.resultFile,
        JSON.stringify({
          source: c.source,
          runtime: c.runtime,
          rep,
          rows,
          seed,
          buy,
          stage,
          words,
          ...r.metric,
        }) + "\n",
      );
    }
  }
}
