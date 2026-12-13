import assert from "node:assert/strict";
import { getBase58Encoder, type Address } from "@solana/kit";
import * as u from "@rivalt/sdk/unified";
import { feeCounterAddress } from "@rivalt/sdk/unified-execution";
import { getAddressEncoder } from "@solana/kit";
import { programData } from "./v03-program-data.js";

type Compiled = { programIdIndex: number; accounts: number[]; data: string };
type Receipt = {
  version: number;
  transaction: {
    message: { accountKeys: Address[]; instructions: Compiled[] };
  };
  meta: { err: unknown; logMessages: string[] };
};
const program = u.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const begins = (v: Uint8Array, prefix: ArrayLike<number>) =>
  Buffer.from(v.subarray(0, 8)).equals(Buffer.from(prefix));
/** Pair each successful top-level clearing instruction with its own authenticated log frame. */
export async function unifiedJournal(tx: Receipt) {
  const rows: {
    instruction: number;
    log: number;
    kind: "fill" | "fold";
    body: object;
  }[] = [];
  if (tx.meta.err !== null) return rows;
  const { accountKeys: keys, instructions } = tx.transaction.message;
  const calls = instructions
    .map((ix, index) => ({ ix, index }))
    .filter(({ ix }) => keys[ix.programIdIndex] === program);
  if (!calls.length) return rows;
  assert.equal(tx.version, 1);
  const logs = tx.meta.logMessages;
  const starts = logs.flatMap((line, i) =>
    line === `Program ${program} invoke [1]` ? [i] : [],
  );
  assert.equal(
    starts.length,
    calls.length,
    "incomplete clearing invocation log",
  );
  for (const [i, { ix, index }] of calls.entries()) {
    const data = Buffer.from(getBase58Encoder().encode(ix.data));
    const mode = begins(data, u.EXECUTE_BEST_DISCRIMINATOR)
      ? 0
      : begins(data, u.EXECUTE_ROUTE_DISCRIMINATOR)
        ? 1
        : begins(data, u.EXECUTE_BEST_OF_MENU_DISCRIMINATOR)
          ? 2
          : begins(data, u.UNWIND_MAKER_DISCRIMINATOR)
            ? 3
            : begins(data, u.EXECUTE_RESTING_ORDER_DISCRIMINATOR)
              ? 4
              : -1;
    const fold = begins(data, u.SWEEP_FEES_DISCRIMINATOR);
    if (mode < 0 && !fold) continue;
    const start = starts[i],
      end = logs.findIndex(
        (line, j) => j > start && line === `Program ${program} success`,
      );
    assert(end > start);
    const events = programData(
      { err: null, logMessages: logs.slice(start, end + 1) },
      program,
    );
    const one = (disc: ArrayLike<number>) => {
      const matched = events.filter((r) => begins(r.bytes, disc));
      assert.equal(matched.length, 1);
      return matched[0];
    };
    if (fold) {
      const raw = one(u.FEE_COUNTERS_FOLDED_EVENT_DISCRIMINATOR),
        f = u.parseFeeCountersFoldedEvent(raw.bytes);
      const sweep = u.parseFeesSweptEvent(
        one(u.FEES_SWEPT_EVENT_DISCRIMINATOR).bytes,
      );
      assert(
        f.schema === 7 &&
          sweep.schema === 7 &&
          sweep.domain === f.domain &&
          sweep.market === f.market &&
          sweep.carry === f.carry,
      );
      assert(
        f.previousCarry < 4 &&
          f.carry < 4 &&
          f.postedInsurance + f.postedProtocol === f.atoms,
      );
      assert.equal(
        f.atoms + BigInt(f.previousCarry),
        4n * f.postedInsurance + BigInt(f.carry),
      );
      rows.push({
        instruction: index,
        log: start + raw.index,
        kind: "fold",
        body: { ...f, swept: sweep.amount },
      });
      continue;
    }
    const raw = one(u.EXECUTION_AUTHORIZATION_EVENT_DISCRIMINATOR),
      auth = u.parseExecutionAuthorizationEvent(raw.bytes);
    const r = u.parseRouteExecutedEvent(
      one(u.ROUTE_EXECUTED_EVENT_DISCRIMINATOR).bytes,
    );
    assert(
      auth.schema === 7 &&
        r.schema === 7 &&
        r.trader === auth.trader &&
        r.nonce === auth.nonce &&
        r.explicit === (auth.policy === 1 || auth.policy === 3),
    );
    assert(
      mode === 4
        ? auth.policy === 0 || auth.policy === 1
        : mode === auth.policy,
    );
    assert.equal(keys[ix.accounts[8]], auth.feeCounter);
    assert.equal(
      await feeCounterAddress(
        keys[ix.accounts[3]],
        getAddressEncoder().encode(r.trader)[0] % 4,
      ),
      auth.feeCounter,
    );
    assert.equal(auth.sources.length, r.legs.length);
    assert.equal(
      r.legs.reduce((s, l) => s + l.lots, 0n),
      r.lots,
    );
    assert.equal(
      r.legs.reduce((s, l) => s + l.gross, 0n),
      r.gross,
    );
    assert.equal((r.gross + 4999n) / 5000n, r.fee);
    assert.equal(r.net, r.buy ? r.gross + r.fee : r.gross - r.fee);
    const live = r.legs.filter((l) => l.lots > 0n);
    assert(live.length > 0 && live.length <= 2);
    for (const [j, l] of r.legs.entries()) {
      const source = auth.sources[j];
      assert(
        source.maker === l.maker &&
          source.lane === l.position &&
          source.generation === l.structuralEpoch &&
          source.sequence === l.priceSequence,
      );
      assert(
        source.family === 0 || (mode === 2 && [1, 2].includes(source.family)),
      );
    }
    if (mode === 2) {
      const m = u.getExecuteBestOfMenuInstructionDataDecoder().decode(data);
      assert.equal(m.intent.nonce, r.nonce);
      assert.equal(m.intent.market, r.market);
      assert.equal(m.intent.quantity, r.lots);
      assert.equal(m.intent.buy, r.buy);
      assert(
        r.fee <= m.intent.maxFee &&
          (r.buy
            ? r.net <= m.intent.allIn && r.gross <= m.grossLimit
            : r.net >= m.intent.allIn && r.gross >= m.grossLimit),
      );
      assert(
        m.vectors.some((v) => v.every((q, j) => q === (r.legs[j]?.lots ?? 0n))),
      );
      assert.deepEqual(
        m.intent.candidates.map((c) => c.id),
        r.legs.map((l) => l.maker),
      );
      assert.deepEqual(
        m.generations,
        auth.sources.map((s) => (s.family === 0 ? 0n : s.generation)),
      );
    }
    rows.push({
      instruction: index,
      log: start + raw.index,
      kind: "fill",
      body: {
        ...r,
        policy: auth.policy,
        feeCounter: auth.feeCounter,
        sources: auth.sources,
      },
    });
  }
  return rows;
}
