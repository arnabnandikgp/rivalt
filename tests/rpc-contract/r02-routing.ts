import assert from "node:assert/strict";
import { appendFileSync, readFileSync } from "node:fs";
import type { Instruction } from "@solana/kit";
import { random, shuffled } from "../../research/r02/phase2/reference.js";
import type { SurfaceBank } from "./r02-quote.js";

type Profile = {
  name: string;
  families: number[];
  legs: number;
  rows: number;
  budget: number;
};
const profiles: Profile[] = [
  { name: "3x2-spline", families: [1, 1, 1], legs: 2, rows: 8, budget: 8 },
  { name: "4x2-bind", families: [1, 0, 4, 1], legs: 2, rows: 8, budget: 8 },
  { name: "4x3-bind", families: [1, 0, 4, 1], legs: 3, rows: 8, budget: 8 },
  {
    name: "6x3-spline",
    families: [1, 1, 1, 1, 1, 1],
    legs: 3,
    rows: 8,
    budget: 12,
  },
  {
    name: "8x4-bind",
    families: [1, 0, 4, 1, 1, 1, 1, 1],
    legs: 4,
    rows: 8,
    budget: 12,
  },
  { name: "3x2-scalar", families: [2, 2, 1], legs: 2, rows: 8, budget: 8 },
  { name: "3x2-batch", families: [3, 3, 1], legs: 2, rows: 8, budget: 8 },
];
function menu(p: Profile) {
  const n = p.families.length,
    q = 12;
  const seen = new Map<string, number[]>();
  // Rotate balanced allocations first so that every signer's nominee can compete.
  for (let shift = 0; shift < n; shift++)
    for (let k = p.legs; k >= 1; k--) {
      const v = Array<number>(n).fill(0);
      for (let j = 0; j < k; j++)
        v[(j + shift) % n] = Math.floor(q / k) + Number(j < q % k);
      seen.set(v.join(","), v);
    }
  return [...seen.values()].slice(0, p.budget);
}
function oracle(p: Profile, vectors: number[][], buy: boolean, anchor: number) {
  const choices = vectors.flatMap((v) => {
    let gross = 0;
    for (const [i, z] of v.entries())
      if (z) {
        if (p.families[i] === 4 && ![1, 2, 4, 6, 8, 12].includes(z)) return [];
        const base = i === 0 && p.families[0] === 1 ? anchor : 1000;
        gross += z * base + ((buy ? 1 : -1) * z * (z + (buy ? 3 : 5))) / 2;
      }
    const paid = Math.ceil(gross / 5000);
    return [
      {
        v,
        net: gross + (buy ? paid : -paid),
        ids: v.flatMap((z, i) => (z ? [i] : [])),
      },
    ];
  });
  const order = (a: number[], b: number[]) => {
    for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return a[i]! - b[i]!;
    return 0;
  };
  choices.sort(
    (a, b) =>
      (buy ? a.net - b.net : b.net - a.net) ||
      a.ids.length - b.ids.length ||
      order(a.ids, b.ids) ||
      order(b.v, a.v),
  );
  return { best: choices[0]!, count: choices.length };
}

export async function measureRouting(
  c: SurfaceBank,
  query: (
    family: number,
    index: number,
    buy: boolean,
    nonce: number,
  ) => Instruction,
  reprice: (anchor: number, seq: number) => Promise<void>,
) {
  if (process.env.R02_WAVES === "1") {
    const { waves } = await import("./r02-routing-waves.js");
    await waves(c, query);
    return;
  }
  let nonce = 0,
    anchor = 1000;
  const sdkSuite = process.env.R02_SDK_MENUS === "1";
  const published: Record<string, { buy: number[][]; sell: number[][] }> =
    sdkSuite
      ? JSON.parse(
          readFileSync("research/r02/phase4/results/native-menus.json", "utf8"),
        )
      : {};
  const configs = sdkSuite
    ? [
        [3, 2],
        [4, 3],
        [6, 3],
        [8, 4],
      ].map(([n, k]) => ({
        name: n + "x" + k + "-sdk",
        families: Array<number>(n).fill(1),
        legs: k!,
        rows: 8,
        budget: 32,
      }))
    : profiles;
  const reps = Number(process.env.R02_REPS ?? 30);
  const save = (row: object) =>
    appendFileSync(c.resultFile, JSON.stringify(row) + "\n");
  async function run(
    p: Profile,
    stage: number,
    buy: boolean,
    rep: number,
    negative = "",
  ) {
    const n = p.families.length,
      vectors = sdkSuite ? published[p.name]![buy ? "buy" : "sell"] : menu(p);
    let calls = p.families.map((f, i) => query(f, i, buy, ++nonce));
    if (negative === "alias") calls = calls.map(() => calls[0]!);
    const request = Buffer.from(calls[0]!.data!).subarray(0, 76);
    request.writeBigUInt64LE(12n, 36);
    request.writeBigUInt64LE(
      BigInt(negative === "limit" ? 1 : buy ? 13000 : 11000),
      60,
    );
    request.writeBigUInt64LE(4n, 68);
    const wire = Buffer.concat([
      Buffer.from([
        16,
        stage,
        n,
        p.legs,
        p.rows,
        rep + 1,
        12,
        8,
        vectors.length,
        negative === "work" ? 1 : vectors.length,
      ]),
      request,
      Buffer.from(p.families),
      Buffer.from(vectors.flat()),
    ]);
    const tx = {
      programAddress: c.gateway.address,
      accounts: calls.flatMap((x) => [...x.accounts!]),
      data: wire,
    };
    const expected = negative
      ? {
          alias: /0x52|Custom.*82/i,
          work: /0x51|Custom.*81/i,
          limit: /0x55|Custom.*85/i,
        }[negative]
      : undefined;
    const result = await c.send(
      "quote/r024-" + [p.name, rep, stage, negative].join("-"),
      [tx],
      [c.trader],
      1400000,
      expected,
      undefined,
      !negative,
    );
    const words = result.metric.err
      ? []
      : Array.from({ length: result.result.length / 8 }, (_, i) =>
          Number(result.result.readBigUInt64LE(i * 8)),
        );
    if (!result.metric.err) {
      const predicted = oracle(p, vectors, buy, anchor);
      assert.equal(
        words[0],
        p.families.reduce(
          (s, _, i) =>
            s + new Set(vectors.map((v) => v[i]).filter(Boolean)).size,
          0,
        ),
      );
      assert.equal(words[1], vectors.length);
      if (stage > 0) assert.equal(words[6], predicted.count);
      if (stage === 2) {
        assert.equal(words[7], predicted.best.net);
        assert.deepEqual(words.slice(9), predicted.best.v);
      }
    }
    const inner = result.logs.filter(
      (x) => x.includes(c.rows[0]!.producer.address) && x.includes("invoke"),
    ).length;
    save({
      source: c.source,
      runtime: c.runtime,
      profile: p,
      rep,
      buy,
      stage,
      anchor,
      vectors,
      negative,
      inner,
      words,
      ...result.metric,
    });
  }
  const control = profiles[0]!;
  if (!sdkSuite)
    for (const negative of ["alias", "work", "limit"])
      await run(control, 2, true, -1, negative);
  for (let rep = -1; rep < reps; rep++) {
    if (rep === Math.floor(reps / 2)) {
      await reprice(1015, 1);
      anchor = 1015;
    }
    for (const p of shuffled(configs, random(551 + rep)))
      for (const stage of shuffled([0, 1, 2], random(871 + rep)))
        await run(p, stage, rep % 2 !== 0, rep);
  }
  if (!sdkSuite)
    for (const rows of [1, 4, 16])
      await run({ ...control, rows, name: "rows-" + rows }, 2, true, 32 + rows);
}
