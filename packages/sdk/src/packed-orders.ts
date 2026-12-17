/** Schema 7 isolated orders. Individual schema-6 and cross orders keep their own codecs. */
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  getU64Encoder,
  type Address,
} from "@solana/kit";
import * as u from "./generatedUnified/index.js";
import { checkedOrderId, checkedOrderPlacement } from "./v03-order-inputs.js";
import { withRouteCoverage, type V03RouteCoverage } from "./v03-execution.js";
import { feeCounterAddress } from "./unified-execution.js";

export const ORDER_PAGE_ROWS = 16;
export const ORDER_PAGE_COUNT = 2;
export const MAX_PACKED_ORDERS = ORDER_PAGE_COUNT * ORDER_PAGE_ROWS;
const HEADER = 109,
  ROW = 390;
export const ORDER_PAGE_BYTES = HEADER + ORDER_PAGE_ROWS * ROW;
const addr = getAddressEncoder();
const programAddress = u.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;

function pageNumber(n: number) {
  if (!Number.isInteger(n) || n < 0 || n >= ORDER_PAGE_COUNT)
    throw new RangeError("Invalid isolated order page");
  return n;
}

export function packedLocation(value: bigint | number) {
  const id = checkedOrderId(value);
  if (id < 64n) throw new RangeError("Missing packed order sequence");
  const slot = Number(id & 63n);
  return {
    number: pageNumber(Math.floor(slot / ORDER_PAGE_ROWS)),
    slot: slot % ORDER_PAGE_ROWS,
  };
}

/** Use the same margin snapshot for this ID and route.expectedMarginSequence. */
export function packedOrderId(sequence: bigint, index: number) {
  if (
    sequence < 1n ||
    !Number.isInteger(index) ||
    index < 0 ||
    index >= MAX_PACKED_ORDERS
  )
    throw new RangeError("Invalid packed order location or sequence");
  return checkedOrderId((sequence << 6n) | BigInt(index));
}

export function orderPagePda(
  margin: Address,
  position: Address,
  number: number,
) {
  return getProgramDerivedAddress({
    programAddress,
    seeds: [
      "orders_v1",
      addr.encode(margin),
      addr.encode(position),
      Uint8Array.of(pageNumber(number)),
    ],
  });
}

export async function packedOrderAddress(
  margin: Address,
  position: Address,
  id: number | bigint,
) {
  return (await orderPagePda(margin, position, packedLocation(id).number))[0];
}

function prefix(bytes: Uint8Array, expected: ArrayLike<number>) {
  return Array.from(expected).every((v, i) => bytes[i] === v);
}

/** Pass data from a non-executable account owned by the clearing program. */
export async function decodeOrderPage(address: Address, data: Uint8Array) {
  if (
    data.length !== ORDER_PAGE_BYTES ||
    !prefix(data, u.ORDER_PAGE_DISCRIMINATOR)
  )
    throw Error("Invalid order page layout");
  const header = u.getOrderPageDecoder().decode(data);
  const [pda, bump] = await orderPagePda(
    header.margin,
    header.financial,
    header.number,
  );
  if (address !== pda || bump !== header.bump || header.format !== 1)
    throw Error("Invalid order page identity");
  const rows = Array.from({ length: ORDER_PAGE_ROWS }, (_, slot) => {
    const bytes = data.subarray(HEADER + ROW * slot, HEADER + ROW * (slot + 1));
    const live = Boolean(header.active & (1 << slot));
    if (!live && bytes.every((b) => b === 0)) return null;
    if (!prefix(bytes, u.RESTING_ORDER_DISCRIMINATOR))
      throw Error("Invalid packed row");
    const order = u.getRestingOrderDecoder().decode(bytes);
    const loc = packedLocation(order.id);
    if (
      order.version !== 7 ||
      order.bump !== bump ||
      order.margin !== header.margin ||
      order.financial !== header.financial ||
      loc.number !== header.number ||
      loc.slot !== slot ||
      order.status < 1 ||
      order.status > 4 ||
      (order.status === 1) !== live ||
      order.revision === 0n
    )
      throw Error("Inconsistent packed row");
    return order;
  });
  return { address, ...header, rows };
}

export type DecodedOrderPage = Awaited<ReturnType<typeof decodeOrderPage>>;
export function packedOrder(page: DecodedOrderPage, id: bigint) {
  const loc = packedLocation(id);
  const row = page.rows[loc.slot];
  if (page.number !== loc.number || row?.id !== id)
    throw Error("Stale packed order ID");
  return row;
}

/** Supply both existing pages, including empty ones. Prefer funded free slots over new rent. */
export async function nextPackedOrder(
  margin: Address,
  position: Address,
  sequence: bigint,
  pages: readonly DecodedOrderPage[],
) {
  const byNumber = new Map(pages.map((p) => [pageNumber(p.number), p]));
  if (
    pages.length !== byNumber.size ||
    pages.some((p) => p.margin !== margin || p.financial !== position)
  )
    throw Error("Duplicate or unrelated order page");
  for (const existing of [true, false]) {
    for (let number = 0; number < ORDER_PAGE_COUNT; number++) {
      const page = byNumber.get(number);
      if (Boolean(page) !== existing) continue;
      const free = ~(page?.active ?? 0) & 0xffff;
      if (!free) continue;
      const slot = 31 - Math.clz32(free & -free);
      const id = packedOrderId(sequence, number * ORDER_PAGE_ROWS + slot);
      const address = await packedOrderAddress(margin, position, id);
      return {
        id,
        number,
        slot,
        address,
        initialize: !page,
        witnesses: pages.filter((p) => p.active).map((p) => p.address),
      };
    }
  }
  throw new RangeError("Isolated order capacity reached");
}

type IsolatedCoverage = Omit<
  V03RouteCoverage,
  "nominees" | "traderPosition"
> & { traderPosition: Address };
type PackedInput<T> = Omit<
  T,
  "order" | "margin" | "readonlyWitnesses" | "writableWitnesses"
> & { margin: Address };
export async function buildPackedPlacement(
  input: PackedInput<u.PlacePackedOrderInput>,
  coverage: IsolatedCoverage,
) {
  const { margin, route, id } = input;
  const order = await packedOrderAddress(margin, coverage.traderPosition, id);
  checkedOrderPlacement(input, route.genesis);
  const witnesses: Address[] = [];
  if (BigInt(input.revision) === 0n) {
    if (BigInt(id) >> 6n !== BigInt(route.expectedMarginSequence))
      throw Error("Stale packed order sequence");
    const [legacy] = await getProgramDerivedAddress({
      programAddress,
      seeds: ["resting", addr.encode(margin), getU64Encoder().encode(id)],
    });
    witnesses.push(legacy);
  }
  return withRouteCoverage(
    u.getPlacePackedOrderInstruction({ ...input, order }),
    { ...coverage, nominees: [] },
    undefined,
    witnesses,
  );
}

export async function buildPackedCancellation(
  input: PackedInput<u.CancelPackedOrderInput>,
  coverage: IsolatedCoverage,
) {
  const order = await packedOrderAddress(
    input.margin,
    coverage.traderPosition,
    input.id,
  );
  return withRouteCoverage(
    u.getCancelPackedOrderInstruction({ ...input, order }),
    { ...coverage, nominees: [] },
  );
}

export async function buildPackedExecution(
  input: Omit<
    u.ExecutePackedOrderInput,
    | "feeCounter"
    | "market"
    | "margin"
    | "readonlyWitnesses"
    | "writableWitnesses"
  > & { margin: Address; market: Address },
  coverage: V03RouteCoverage & { traderPosition: Address },
) {
  if (coverage.nominees.some((m) => m.firmPublication !== undefined))
    throw RangeError("Durable execution uses the placed canonical terms");
  const feeCounter = await feeCounterAddress(
    input.market,
    addr.encode(coverage.traderPosition)[0] % 4,
  );
  const page = await packedOrderAddress(
    input.margin,
    coverage.traderPosition,
    input.id,
  );
  return withRouteCoverage(
    u.getExecutePackedOrderInstruction({ ...input, feeCounter }),
    coverage,
    page,
  );
}
