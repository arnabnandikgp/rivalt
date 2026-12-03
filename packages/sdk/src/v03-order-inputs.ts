import type { ReadonlyUint8Array } from "@solana/kit";

export function checkedOrderPlacement<T extends {genesis: ReadonlyUint8Array; terms: {trigger: number}}>(value: T): T {
  if (value.genesis.length !== 32) throw new RangeError("Order genesis must be 32 bytes");
  if (![0, 1, 2].includes(value.terms.trigger)) throw new RangeError("Unsupported order trigger");
  return value;
}

export function checkedOrderId(id: number | bigint): bigint {
  if (typeof id === "number" && !Number.isSafeInteger(id)) throw new RangeError("Use a bigint for large order IDs");
  const value = BigInt(id);
  if (value < 0n || value >= 2n ** 64n) throw new RangeError("Order ID must fit u64");
  return value;
}
