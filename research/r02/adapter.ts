// Independent BigInt preview of the two published research strategies.
export type Strategy = "canonical" | "contextual";
export type Snapshot = {
  anchor: bigint;
  published: bigint;
  ttl: bigint;
  sequence: bigint;
  tiers: Uint8Array;
  inventory: bigint;
  bidUsed: bigint;
  askUsed: bigint;
};
export type Point = { lots: number; gross: number; unavailable: boolean };

function preview(strategy: Strategy, snapshot: Snapshot) {
  function prepare(ask: boolean, slot: bigint) {
    const s = snapshot;
    if (slot < s.published || slot - s.published > s.ttl)
      throw Error("Stale preview");
    const used = ask ? s.askUsed : s.bidUsed;
    const skew = s.inventory < 0n ? 2n : -2n;
    const age = (slot - s.published) / 4n;
    const spread =
      1n +
      (s.tiers.reduce((sum, v, i) => sum + BigInt((i + 1) * v), 0n) % 7n) +
      (age < 8n ? age : 8n);
    return (lots: number): Point => {
      const z = BigInt(lots);
      let gross = 0n;
      if (z <= 0n) throw Error("Expected positive lots");
      if (used + z <= 64n) {
        if (strategy === "canonical") {
          const after = s.inventory + (ask ? -z : z);
          if (ask ? after >= -100n : after <= 100n) {
            // Independent marginal enumeration includes depth consumed before this query.
            for (let i = 0n; i < z; i++)
              gross += s.anchor + (ask ? 1n : -1n) * (1n + used + i);
          }
        } else if (
          z % 5n !== 3n &&
          s.inventory >= -100n &&
          s.inventory <= 100n
        ) {
          const step = z / 8n < 6n ? z / 8n : 6n;
          const impact = step - (z % 7n === 0n ? 4n : 0n);
          gross = z * (s.anchor + skew + (ask ? 1n : -1n) * (spread + impact));
        }
      }
      return { lots, gross: Number(gross), unavailable: gross === 0n };
    };
  }
  return {
    quoteExact: (ask: boolean, slot: bigint, lots: number) =>
      prepare(ask, slot)(lots),
    quoteMany: (ask: boolean, slot: bigint, sizes: number[]) =>
      sizes.map(prepare(ask, slot)),
  };
}

/** Discovery is explicit in this experiment. A registered account recipe binds all public inputs. */
export function makerAdapter<A extends string>(
  strategy: Strategy,
  ids: {
    market: A;
    registration: A;
    lane: A;
    program: A;
    programData: A;
    publication: A;
  },
) {
  return {
    descriptor: {
      ...ids,
      strategy,
      abiVersion: 1,
      maxPoints: 32,
      context: "market-order" as const,
    },
    accountsToUpdate: () => [ids.publication, ids.lane] as const,
    executionAccounts: () =>
      [
        ids.lane,
        ids.registration,
        ids.program,
        ids.programData,
        ids.publication,
      ] as const,
    update: (snapshot: Snapshot) =>
      preview(strategy, {
        ...snapshot,
        tiers: Uint8Array.from(snapshot.tiers),
      }),
  };
}
