// Reproducible offered demand. Later requests stay on the schedule even if an
// earlier transaction fails. Actual reductions and reversals come from receipts.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';

export const mixedWalletCount = 6;
export type WalletOffer = {id: number; stream: number; side: 0|1; market: 0|1; target: bigint; lots: bigint; dueMs: number};

export function mixedWalletTrace(seed: number): WalletOffer[] {
  assert(Number.isSafeInteger(seed) && seed > 0 && seed <= 0xffffffff, 'Use a nonzero uint32 workload seed');
  let state = seed;
  const draw = (limit: number) => {
    state ^= state << 13;
    state ^= state >>> 17;
    state ^= state << 5;
    return Math.floor((state >>> 0) * limit / 0x100000000);
  };
  const offers: WalletOffer[] = [];
  for (let wallet = 0; wallet < mixedWalletCount; wallet++) {
    const home = draw(2) as 0|1, away = (1 - home) as 0|1;
    const open = draw(2) as 0|1, close = (1 - open) as 0|1;
    const unit = 60n * BigInt(1 + draw(8)) * 1_000_000n;
    // Four returning traders open, reduce, trade the other market, then reverse
    // the home position. The two occasional wallets make one and two requests.
    const requests: [0|1, 0|1, bigint][] = [
      [home, open, 4n], [home, close, 1n], [away, open, 2n], [home, close, 5n],
    ];
    let dueMs = draw(700);
    const count = [8, 7, 6, 5, 1, 2][wallet];
    for (let sequence = 0; sequence < count; sequence++) {
      const [market, side, size] = requests[sequence] ?? [draw(2) as 0|1, draw(2) as 0|1, BigInt(1 + draw(8))];
      const target = unit * size;
      offers.push({stream: wallet, id: 0, dueMs, market, side, target, lots: target / (market === 0 ? 60_000n : 30_000n)});
      dueMs += 350 + draw(1250);
    }
  }
  return offers.sort((a,b) => a.dueMs - b.dueMs || a.stream - b.stream).map((offer,id) => ({...offer,id}));
}

export function traceDigest(trace: readonly WalletOffer[]) {
  return createHash('sha256').update(JSON.stringify(trace, (_, value) =>
    typeof value === 'bigint' ? value.toString() : value)).digest('hex');
}
