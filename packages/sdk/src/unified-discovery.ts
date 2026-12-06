/** Preview on one coherent bank. Only clearing may admit and commit the landing-time allocation. */
export type DiscoveredMaker = {
  id: number;
  minimum: bigint;
  maximum: bigint;
  quantityHints: readonly bigint[];
  /** Authenticated publication and independent funded-lane financial checks at this snapshot. */
  executableGross: (lots: bigint) => bigint | null;
};
type Point = { id: number; lots: bigint; gross: bigint };
type Preview = { legs: Point[]; gross: bigint; allIn: bigint };
export function discoverUnified(input: {
  quantity: bigint;
  buy: boolean;
  maxFee: bigint;
  allInLimit: bigint;
  grossLimit?: bigint;
  makers: readonly DiscoveredMaker[];
  /** Use the trader's complete portfolio and the once-rounded aggregate fee. */
  admitsTrader: (gross: bigint, fee: bigint) => boolean;
}) {
  const { quantity: q, buy, makers } = input;
  if (
    q <= 0n ||
    q > 200_000_000n ||
    new Set(makers.map((m) => m.id)).size !== makers.length
  )
    throw RangeError("Invalid discovery universe");
  const points = new Map<bigint, Point[]>(),
    halves = [q / 2n, (q + 1n) / 2n];
  const sizes = new Set([1n, q, q - 1n, ...halves, q / 4n, q - q / 4n]);
  for (const m of makers) {
    if (
      !Number.isSafeInteger(m.id) ||
      m.id < 0 ||
      m.id > 0xffff_ffff ||
      m.minimum < 0n ||
      m.maximum < 0n
    )
      throw RangeError("Invalid discovery lane");
    for (const h of [m.minimum, m.maximum, ...m.quantityHints])
      if (h > 0n && h <= q) {
        sizes.add(h);
        sizes.add(q - h);
      }
  }
  let evaluations = 0;
  for (const m of makers)
    for (const lots of sizes) {
      if (lots <= 0n || lots < m.minimum || lots > m.maximum) continue;
      evaluations++;
      const gross = m.executableGross(lots);
      if (gross === null) continue;
      if (gross <= 0n || gross > 1_000_000_000_000_000n)
        throw RangeError("Malformed maker preview notional");
      const bucket = points.get(lots) ?? [];
      bucket.push({ id: m.id, lots, gross });
      points.set(lots, bucket);
    }
  const accepted = new Map<bigint, boolean>(),
    routes: Preview[] = [];
  const consider = (legs: Point[]) => {
    const gross = legs.reduce((v, p) => v + p.gross, 0n),
      fee = (gross + 4999n) / 5000n;
    const allIn = buy ? gross + fee : gross - fee;
    if (
      input.grossLimit !== undefined &&
      (buy ? gross > input.grossLimit : gross < input.grossLimit)
    )
      return;
    if (
      gross > 1_000_000_000_000_000n ||
      fee > input.maxFee ||
      (buy ? allIn > input.allInLimit : allIn < input.allInLimit)
    )
      return;
    if (!accepted.has(gross))
      accepted.set(gross, input.admitsTrader(gross, fee));
    if (accepted.get(gross))
      routes.push({ legs: legs.sort((a, b) => a.id - b.id), gross, allIn });
  };
  for (const p of points.get(q) ?? []) consider([p]);
  for (const [size, a] of points) {
    if (size > q - size) continue;
    for (const x of a)
      for (const y of points.get(q - size) ?? []) {
        if (x.id !== y.id && (size !== q - size || x.id < y.id))
          consider([x, y]);
      }
  }
  routes.sort((a, b) => {
    if (a.allIn !== b.allIn)
      return (a.allIn < b.allIn ? -1 : 1) * (buy ? 1 : -1);
    if (a.legs.length !== b.legs.length) return a.legs.length - b.legs.length;
    for (const [i, p] of a.legs.entries())
      if (p.id !== b.legs[i].id) return p.id - b.legs[i].id;
    return a.legs[0].lots === b.legs[0].lots
      ? 0
      : a.legs[0].lots > b.legs[0].lots
        ? -1
        : 1;
  });
  const ids = new Set<number>();
  for (const r of routes) {
    const union = new Set([...ids, ...r.legs.map((p) => p.id)]);
    if (union.size <= 3) for (const id of union) ids.add(id);
    if (ids.size === 3) break;
  }
  const nominees = [...ids].sort((x, y) => x - y);
  const menu: bigint[][] = [];
  for (const r of routes) {
    if (r.legs.every((p) => ids.has(p.id))) {
      const v = [0n, 0n, 0n];
      for (const p of r.legs) v[nominees.indexOf(p.id)] = p.lots;
      menu.push(v);
      if (menu.length === 16) break;
    }
  }
  return {
    nominees,
    menu,
    best: routes[0] ?? null,
    quoteEvaluations: evaluations,
    traderEvaluations: accepted.size,
  };
}
