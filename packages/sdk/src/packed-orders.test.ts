import { expect, test } from "vitest";
import { address } from "@solana/kit";
import * as u from "./generatedUnified/index.js";
import {
  decodeOrderPage,
  nextPackedOrder,
  orderPagePda,
  packedLocation,
  packedOrder,
  packedOrderId,
  ORDER_PAGE_BYTES,
  MAX_PACKED_ORDERS,
} from "./packed-orders.js";

const margin = u.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const financial = address("11111111111111111111111111111111");

async function fixture(number: number, active: number) {
  const [key, bump] = await orderPagePda(margin, financial, number);
  const data = new Uint8Array(ORDER_PAGE_BYTES);
  const header = u
    .getOrderPageEncoder()
    .encode({
      number,
      active,
      format: 1,
      bump,
      margin,
      financial,
      payer: margin,
    });
  expect(header.length).toBe(109);
  data.set(header);
  for (let i = 0; i < 16; i++) {
    if (!(active & (1 << i))) continue;
    const row = u.getRestingOrderEncoder().encode({
      version: 7,
      bump,
      margin,
      financial,
      signer: margin,
      id: packedOrderId(BigInt(i + number * 16 + 1), number * 16 + i),
      revision: 1n,
      generation: 1n,
      status: 1,
      remaining: 1n,
      placedLots: 1n,
      placedRisk: 10n,
      feeLeft: 1n,
      risk: 10n,
      genesis: new Uint8Array(32),
      signatureVersion: 7,
      market: 1,
      buy: true,
      terms: {
        partial: false,
        explicit: false,
        reduceOnly: false,
        trigger: 0,
        triggerPrice: 0n,
        limitPrice: 100_000_000n,
      },
      allIn: 101n,
      expirySlot: 1000n,
      expiryTime: 2000n,
      candidates: [1, 2, 3].map((id) => ({
        id,
        authorityEpoch: 1n,
        controlEpoch: 1n,
        shapeEpoch: 1n,
        depthEpoch: 1n,
        exactLots: 0n,
      })),
    });
    expect(row.length).toBe(390);
    data.set(row, header.length + i * row.length);
  }
  return { key, data, page: await decodeOrderPage(key, data) };
}

test("addressing reserves six location bits and rejects the unused space", () => {
  const max = (1n << 58n) - 1n;
  for (const sequence of [1n, 2n, max]) {
    const ids = new Set<bigint>();
    for (let i = 0; i < MAX_PACKED_ORDERS; i++) {
      const id = packedOrderId(sequence, i);
      expect(packedLocation(id)).toEqual({ number: i >> 4, slot: i % 16 });
      expect(id >> 6n).toBe(sequence);
      ids.add(id);
    }
    expect(ids.size).toBe(32);
  }
  for (const id of [0n, 63n, 96n, 127n, 1n << 64n, Number.MAX_SAFE_INTEGER + 1])
    expect(() => packedLocation(id)).toThrow();
  expect(() => packedOrderId(1n, 32)).toThrow();
  expect(() => packedOrderId(0n, 0)).toThrow();
  expect(() => packedOrderId(max + 1n, 0)).toThrow();
});

test("a full page, sparse holes and a closed first page never require ID collisions", async () => {
  const a = (await fixture(0, 65535)).page;
  const b = (await fixture(1, 65535)).page;
  const pick = (pages: (typeof a)[]) =>
    nextPackedOrder(margin, financial, 90n, pages);
  expect(await pick([])).toMatchObject({
    number: 0,
    slot: 0,
    initialize: true,
  });
  expect(await pick([a])).toMatchObject({
    number: 1,
    slot: 0,
    initialize: true,
    witnesses: [a.address],
  });
  await expect(pick([a, b])).rejects.toThrow(/capacity/);
  await expect(pick([b, b])).rejects.toThrow(/Duplicate/);
  for (let i = 0; i < 32; i++) {
    const hole = (await fixture(i >> 4, 65535 ^ (1 << (i % 16)))).page;
    const picked = await pick(i < 16 ? [b, hole] : [hole, a]);
    expect(picked.id).toBe(packedOrderId(90n, i));
    expect(picked.initialize).toBe(false);
    expect((await pick([hole])).address).toBe(hole.address);
  }
});

test("full row IDs, authenticated header and bitmap must agree", async () => {
  const { page, key, data } = await fixture(1, 0x8001);
  expect(packedOrder(page, packedOrderId(32n, 31)).status).toBe(1);
  expect(() => packedOrder(page, packedOrderId(33n, 31))).toThrow(/Stale/);
  await expect(decodeOrderPage(financial, data)).rejects.toThrow();
  await expect(decodeOrderPage(key, data.slice(0, -1))).rejects.toThrow();
  for (const offset of [
    0, 8, 9, 10, 42, 106, 107, 108, 109, 117, 118, 119, 151, 159,
  ]) {
    const edited = data.slice();
    edited[offset] ^= 1;
    await expect(decodeOrderPage(key, edited)).rejects.toThrow();
  }
});
