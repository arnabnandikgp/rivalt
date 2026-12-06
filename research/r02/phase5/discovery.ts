/** Synthetic provider adapter. Discovery reads a bounded number of observations per maker. */
import { selectMakerIds } from "../../../packages/sdk/src/maker-shortlist.js";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { createInterface } from "node:readline";
type Maker = {
  id: number;
  depth: number;
  domain: number[];
  points: Record<number, number>;
  spec: number[];
  advertised: number[];
};
type Request = {
  makers: Maker[];
  q: number;
  buy: boolean;
  fee: number;
  limit: number;
  traderSpec: number[];
};
type Point = { id: number; q: number; g: number };
type Route = { points: Point[]; gross: number; net: number };
type Mode = "depth" | "multisize" | "financial" | "alternatives";
const modes: Mode[] = ["depth", "multisize", "financial", "alternatives"];
function compare(a: Route, b: Route, buy: boolean) {
  if (a.net !== b.net) return (buy ? 1 : -1) * (a.net - b.net);
  if (a.points.length !== b.points.length)
    return a.points.length - b.points.length;
  for (let i = 0; i < a.points.length; i++)
    if (a.points[i].id !== b.points[i].id)
      return a.points[i].id - b.points[i].id;
  return b.points[0].q - a.points[0].q;
}
type Finance = (
  maker: boolean,
  spec: number[],
  points: [number, number][],
) => Promise<Set<number>>;
export async function discover(r: Request, mode: Mode, finance: Finance) {
  const { q, buy } = r;
  const depths = r.makers.map((m) => ({
    id: m.id,
    quantity: BigInt(m.depth),
    gross: BigInt(m.points[m.depth] ?? 0),
  }));
  const padded = (ids: number[]) =>
    [...selectMakerIds(depths, buy ? 0 : 1, BigInt(q), 2, 3, ids)].sort(
      (a, b) => a - b,
    );
  const shortlist = padded([]);
  const bounded =
    mode === "depth"
      ? r.makers.filter((m) => shortlist.includes(m.id))
      : r.makers;
  const financial = mode === "financial" || mode === "alternatives";
  const buckets = new Map<number, Point[]>();
  const ranks: Route[] = [];
  let quotes = r.makers.length,
    checks = 0,
    pairs = 0;
  for (const m of bounded) {
    const sampled: [number, number][] = [];
    const sizes = new Set([
      1,
      q,
      Math.floor(q / 2),
      Math.ceil(q / 2),
      Math.floor(q / 4),
      q - Math.floor(q / 4),
      Math.min(q, m.depth),
    ]);
    if (financial) {
      for (const z of [m.domain[0], m.domain.at(-1), ...m.advertised])
        if (z) sizes.add(z);
    }
    for (const z of sizes) {
      if (
        z < 1 ||
        z > q ||
        z > m.depth ||
        (financial &&
          (z < m.domain[0] || z > m.domain.at(-1)! || !m.domain.length))
      )
        continue;
      if (z !== m.depth) quotes++;
      const gross = m.points[z];
      if (!gross) continue;
      sampled.push([z, gross]);
    }
    const feasible = financial ? await finance(true, m.spec, sampled) : null;
    if (financial) checks += sampled.length;
    for (const [z, gross] of sampled) {
      if (feasible && !feasible.has(z)) continue;
      const list = buckets.get(z) ?? [];
      list.push({ id: m.id, q: z, g: gross });
      buckets.set(z, list);
    }
  }
  function take(points: Point[]) {
    const g = points.reduce((s, p) => s + p.g, 0),
      fee = Math.ceil(g / 5000);
    const net = g + (buy ? fee : -fee);
    pairs++;
    if (fee > r.fee || (buy ? net > r.limit : net < r.limit)) return;
    ranks.push({ points: points.sort((a, b) => a.id - b.id), gross: g, net });
  }
  for (const list of buckets.values())
    list.sort((a, b) => (buy ? 1 : -1) * (a.g - b.g) || a.id - b.id);
  const top = 4;
  for (const p of (buckets.get(q) ?? []).slice(0, top)) take([p]);
  for (let z = 1; z <= q / 2; z++)
    for (const a of (buckets.get(z) ?? []).slice(0, top))
      for (const b of (buckets.get(q - z) ?? []).slice(0, top))
        if (a.id !== b.id && (2 * z !== q || a.id < b.id)) take([a, b]);
  if (financial) {
    const grosses = [...new Set(ranks.map((route) => route.gross))];
    const admitted = await finance(
      false,
      r.traderSpec,
      grosses.map((g) => [q, g]),
    );
    for (let i = ranks.length - 1; i >= 0; i--)
      if (!admitted.has(ranks[i].gross)) ranks.splice(i, 1);
  }
  ranks.sort((a, b) => compare(a, b, buy));
  const chosen =
    mode === "depth"
      ? shortlist
      : [...(ranks[0]?.points ?? [])].map((p) => p.id);
  if (mode === "alternatives")
    for (const r of ranks) {
      const union = [...new Set([...chosen, ...r.points.map((p) => p.id)])];
      if (union.length <= 3) chosen.splice(0, chosen.length, ...union);
      if (chosen.length === 3) break;
    }
  const ids = padded(chosen),
    menu: number[][] = [];
  function add(v: number[]) {
    if (menu.length < 16 && !menu.some((w) => w.every((z, i) => v[i] === z)))
      menu.push(v);
  }
  for (const route of ranks)
    if (route.points.every((p) => ids.includes(p.id)))
      add(ids.map((id) => route.points.find((p) => p.id === id)?.q ?? 0));
  for (let i = 0; i < ids.length; i++)
    add(ids.map((_, j) => (j === i ? q : 0)));
  for (let i = 0; i < ids.length; i++)
    for (let j = i + 1; j < ids.length; j++)
      for (const z of new Set([Math.floor(q / 2), 1, q - 1]))
        add(ids.map((_, k) => (k === i ? z : k === j ? q - z : 0)));
  return { ids, menu, quotes, checks, pairs };
}
if (process.argv[1]?.endsWith("discovery.ts")) {
  const finance = spawn(
    fileURLToPath(new URL("../phase4/target/release/finance", import.meta.url)),
    [],
    { stdio: ["pipe", "pipe", "inherit"] },
  );
  const replies = createInterface({ input: finance.stdout })[
    Symbol.asyncIterator
  ]();
  try {
    for await (const line of createInterface({ input: process.stdin })) {
      const r: Request = JSON.parse(line),
        results = [];
      for (const mode of modes) {
        let financeCalls = 0,
          financePoints = 0,
          financeMs = 0;
        const call: Finance = async (maker, spec, points) => {
          if (!points.length) return new Set();
          const t = performance.now();
          financeCalls++;
          financePoints += points.length;
          finance.stdin.write(
            [
              maker ? "P" : "T",
              Number(r.buy),
              r.q,
              spec.join(","),
              ...points.map((p) => p.join(":")),
            ].join(" ") + "\n",
          );
          const reply = await replies.next(),
            mask = reply.value;
          if (
            reply.done ||
            typeof mask !== "string" ||
            mask.length !== points.length
          )
            throw Error("Invalid Rust financial response");
          financeMs += performance.now() - t;
          return new Set(
            points.flatMap(([q, g], i) =>
              mask[i] === "1" ? [maker ? q : g] : [],
            ),
          );
        };
        const start = performance.now(),
          selection = await discover(r, mode, call);
        results.push({
          mode,
          ...selection,
          financeCalls,
          financePoints,
          financeMs,
          ms: performance.now() - start,
        });
      }
      console.log(JSON.stringify(results));
    }
  } finally {
    finance.stdin.end();
  }
}
