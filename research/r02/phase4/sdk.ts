import { createInterface } from "node:readline";
import { selectMakerIds } from "../../../packages/sdk/src/maker-shortlist.js";

for await (const line of createInterface({ input: process.stdin })) {
  const { books, buy, q } = JSON.parse(line) as {
    books: number[][];
    buy: boolean;
    q: number;
  };
  const output: Record<string, number[]> = {};
  for (const n of [4, 8, 16, 32, 64].filter((n) => n <= books.length)) {
    const depth = books
      .slice(0, n)
      .map((r, id) => ({
        id: id + 1,
        quantity: BigInt(r[0]!),
        gross: BigInt(r[1]!),
      }));
    for (const width of [2, 3, 4, 6, 8].filter((w) => w <= n))
      for (const legs of [1, 2, 3, 4].filter((k) => k <= width)) {
        const ids = selectMakerIds(
          depth,
          buy ? 0 : 1,
          BigInt(q),
          legs,
          width,
          [],
        );
        output[[n, width, legs].join("/")] = [...ids].sort((a, b) => a - b);
      }
  }
  process.stdout.write(JSON.stringify(output) + "\n");
}
