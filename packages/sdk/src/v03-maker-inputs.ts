import type { ReadonlyUint8Array } from "@solana/kit";

export function makerRegistrationInput<T extends { id: number; approvedHash: ReadonlyUint8Array }>(value: T) {
  if (!Number.isInteger(value.id) || value.id < 0 || value.id > 0xffff_ffff)
    throw new RangeError("Maker ID must fit u32");
  if (value.approvedHash.length !== 32) throw new RangeError("Maker program digest must be 32 bytes");
  return {...value, approvedHash: Uint8Array.from(value.approvedHash)};
}

export function makerLaneInput<T extends { mode: number }>(value: T): T {
  if (![0, 1, 3].includes(value.mode)) throw new RangeError("Unsupported maker lane mode");
  return value;
}

export function makerBudgetInput<T extends { makerStressBps: number }>(value: T): T {
  if (!Number.isInteger(value.makerStressBps) || value.makerStressBps < 0 || value.makerStressBps > 10_000)
    throw new RangeError("Maker stress rate must be an integer from 0 to 10000 bps");
  return value;
}
