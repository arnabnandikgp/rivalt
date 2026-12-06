import assert from "node:assert/strict";
import { appendFileSync } from "node:fs";
import { address, type Instruction } from "@solana/kit";
import type { SurfaceBank } from "./r02-quote.js";

export async function waves(
  c: SurfaceBank,
  query: (
    family: number,
    index: number,
    buy: boolean,
    nonce: number,
  ) => Instruction,
) {
  assert.equal(c.runtime, "native-agave");
  const system = address("11111111111111111111111111111111");
  const wallets = await Promise.all(
    Array.from({ length: 8 }, (_, i) => c.key("r024-wave-wallet-" + i)),
  );
  // Keys model distinct lane, position and risk records, a settlement/fee key and two page keys.
  const markers = await Promise.all(
    Array.from({ length: 27 }, (_, i) => c.key("r024-lock-fixture-" + i)),
  );
  const transfer = (
    from: typeof c.payer,
    to: typeof c.payer,
    amount: number,
    extra: typeof markers = [],
  ) => {
    const data = Buffer.alloc(12);
    data.writeUInt32LE(2);
    data.writeBigUInt64LE(BigInt(amount), 4);
    return c.ix(
      system,
      [
        [from.address, 3],
        [to.address, 1],
        ...extra.map((x) => [x.address, 1] as [typeof x.address, number]),
      ],
      data,
    );
  };
  const all = [...wallets, ...markers];
  for (let i = 0; i < all.length; i += 7) {
    const r = await c.send(
      "fund scoped scheduler fixtures " + i,
      all.slice(i, i + 7).map((w) => transfer(c.payer, w, 2000000)),
      [],
    );
    c.setup.push(r.metric);
  }
  for (let rep = 0; rep < 3; rep++)
    for (const n of [3, 8])
      for (const extraLocks of [false, true]) {
        const legs = n === 3 ? 2 : 4;
        const vectors = Array.from({ length: n }, (_, shift) =>
          Array.from({ length: n }, (_, i) =>
            (i + n - shift) % n < legs ? 12 / legs : 0,
          ),
        );
        const prepared = await Promise.all(
          wallets.map(async (w, i) => {
            const band = Array.from({ length: n }, (_, j) =>
              query(
                1,
                j,
                true,
                70000 + 1000 * rep + 100 * n + i + Number(extraLocks) * 50,
              ),
            );
            const req = Buffer.from(band[0]!.data!).subarray(0, 76);
            req.writeBigUInt64LE(12n, 36);
            req.writeBigUInt64LE(13000n, 60);
            req.writeBigUInt64LE(4n, 68);
            const ix: Instruction = {
              programAddress: c.gateway.address,
              accounts: band.flatMap((x) => [...x.accounts!]),
              data: Buffer.concat([
                Buffer.from([16, 2, n, legs, 8, rep, 12, 8, n, n]),
                req,
                Buffer.alloc(n, 1),
                Buffer.from(vectors.flat()),
              ]),
            };
            const ins = [ix];
            if (extraLocks)
              ins.push(
                transfer(w, markers[0]!, 1, markers.slice(1, 3 + 3 * n)),
              );
            const signed = await c.sign(ins, [c.trader], 1400000, false, w);
            return { w, ins, signed };
          }),
        );
        const t = performance.now();
        const receipts = await Promise.all(
          prepared.map(({ ins, signed }, i) =>
            c.send(
              "quote-wave-" + rep + "-" + n + "-" + extraLocks + "-" + i,
              ins,
              [c.trader],
              1400000,
              undefined,
              signed,
            ),
          ),
        );
        const elapsedMs = performance.now() - t;
        for (const r of receipts)
          appendFileSync(
            c.resultFile,
            JSON.stringify({
              source: c.source,
              runtime: c.runtime,
              n,
              legs,
              rep,
              extraLocks,
              elapsedMs,
              ...r.metric,
            }) + "\n",
          );
      }
}
