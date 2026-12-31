/** Signed first-order fixtures for the isolated position's departure
 * from its indexed cohort. Inputs are synthetic account images.
 */
import { getProgramDerivedAddress } from "@solana/kit";
import * as c from "@rivalt/sdk/unified";

const unit = 10n ** 12n;
const offsets = Array.from({ length: 64 }, (_, i) => i);
const kinds = [
  "last",
  "neighbors",
  "missing page",
  "stale generation",
  "missing page before nonce",
  "stale generation before nonce",
  "extra witness",
  "nonce end",
  "sequence end",
  "short cash",
  "reorder",
  "debt",
  "remainder",
  "another cell",
];
export const indexedCases = ["long", "short"].flatMap((side) =>
  [...kinds, ...offsets.map((i) => "offset " + i)].map(
    (kind) => `indexed ${side} ${kind}`,
  ),
);

function division(n: bigint, d: bigint) {
  return n / d - (n % d < 0n ? 1n : 0n);
}
function wide(buffer: Buffer, offset: number, x: bigint) {
  buffer.writeBigUInt64LE(BigInt.asUintN(64, x), offset);
  buffer.writeBigInt64LE(x >> 64n, offset + 8);
}

export async function indexedPlacement(label: string, cash: bigint) {
  const short = label.startsWith("indexed short ");
  const kind = label.split(" ").slice(2).join(" ");
  const q = short ? -3n : 3n;
  const cell = kind.startsWith("offset ") ? BigInt(kind.slice(7)) : undefined;
  const basis = q * 100n * unit;
  const trading =
    kind === "debt"
      ? -90n * unit
      : cell !== undefined
        ? basis - cash * unit - q * (short ? 128n + cell : cell - 64n) * unit
        : 0n;
  const funding = kind === "remainder" ? 1n : 0n;
  const weight = basis - cash * unit - trading - funding;
  const tick = division(short ? -weight : weight, 3n * unit);
  const pageId = division(tick, 64n);
  const offset = Number(tick - 64n * pageId);
  const side = Number(short);
  const pageBytes = Buffer.alloc(8);
  pageBytes.writeBigInt64LE(pageId);
  const [address, bump] = await getProgramDerivedAddress({
    programAddress: c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    seeds: [
      "tick",
      Uint8Array.of(3, 0, 0, 0),
      Uint8Array.of(side),
      Uint8Array.of(0, 0),
      pageBytes,
    ],
  });
  const data = Buffer.alloc(4393);
  const other = (offset + 1) % 64;
  const occupied =
    (1n << BigInt(offset)) |
    (kind === "another cell" ? 1n << BigInt(other) : 0n);
  data.set(
    c.getRiskTickPageEncoder().encode({
      version: 7,
      bump,
      market: 3,
      side,
      shard: 0,
      pageId,
      incarnation: 1n,
      occupied,
    }),
  );
  function store(i: number, n: bigint, weighted: bigint) {
    const at = 41 + 60 * i;
    data.writeUInt32LE(Number(n), at);
    data.writeBigUInt64LE(2n, at + 4);
    wide(data, at + 12, q * n);
    wide(data, at + 28, weighted * n);
    wide(data, at + 44, cash * unit * n);
    data.writeBigUInt64LE(cash * n, 3881 + 8 * i);
  }
  store(offset, kind === "neighbors" ? 3n : 1n, weight);
  if (kind === "another cell")
    store(other, 1n, q * (pageId * 64n + BigInt(other)) * unit);
  return {
    kind,
    address,
    data,
    fields: { q, basis, trading, funding },
    record: {
      indexed: 1,
      side,
      pageId,
      offset,
      incarnation: 1n,
      cohortGeneration: kind.startsWith("stale generation") ? 3n : 2n,
    },
  };
}
