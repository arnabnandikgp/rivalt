import {
  getAddressEncoder,
  getProgramDerivedAddress,
  getU64Encoder,
  type Address,
} from "@solana/kit";
import type { VersionedTransaction } from "@solana/web3.js";
import * as orders from "@rivalt/sdk/v03-orders";

import {
  decodeOrderPage,
  packedLocation,
  packedOrderAddress,
} from "@rivalt/sdk/packed-orders";
import * as unified from "@rivalt/sdk/unified";

export type OrderRevisionAuthority = {
  schema?: 6 | 7;
  /** Only packed orders have a position-local page. Legacy originals keep their old authority. */
  position?: Address;
  kind: "v03OrderRevision";
  account: Address;
  margin: Address;
  orderId: string;
  value: string;
};
export const orderPda = (margin: Address, id: bigint) =>
  getProgramDerivedAddress({
    programAddress: orders.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    seeds: [
      "resting",
      getAddressEncoder().encode(margin),
      getU64Encoder().encode(id),
    ],
  });

export async function orderRevisionValue(
  authority: OrderRevisionAuthority,
  bytes: Buffer,
) {
  if (authority.position !== undefined) {
    const page = await decodeOrderPage(authority.account, bytes);
    if (
      authority.schema !== 7 ||
      page.margin !== authority.margin ||
      page.financial !== authority.position
    )
      throw Error("Invalid packed revision witness");
    const id = BigInt(authority.orderId);
    const { number, slot } = packedLocation(id);
    if (page.number !== number) throw Error("Wrong packed order page");
    // Neither a cleared slot nor a successor at the same revision proves
    // non-execution. Keep the original pending for signature reconciliation.
    const row = page.rows[slot];
    return row?.id === id ? row.revision : null;
  }
  const [address, bump] = await orderPda(
    authority.margin,
    BigInt(authority.orderId),
  );
  const order = orders.getRestingOrderDecoder().decode(bytes);
  if (
    address !== authority.account ||
    !bytes
      .subarray(0, 8)
      .equals(Buffer.from(orders.RESTING_ORDER_DISCRIMINATOR)) ||
    order.bump !== bump ||
    order.version !== (authority.schema ?? 6) ||
    order.margin !== authority.margin ||
    order.id !== BigInt(authority.orderId) ||
    order.revision === 0n
  )
    throw Error("Invalid durable order revision witness");
  return order.revision;
}
export async function assertOrderOriginal(
  tx: VersionedTransaction,
  authority: OrderRevisionAuthority,
) {
  const packed = authority.position !== undefined;
  if (packed && authority.schema !== 7)
    throw Error("Wrong packed order deployment");
  const keys = tx.message.staticAccountKeys;
  const effective = tx.message.compiledInstructions.filter(
    (ix) =>
      keys[ix.programIdIndex].address !==
      "ComputeBudget111111111111111111111111111111",
  );
  const raw = effective[0];
  if (
    effective.length !== 1 ||
    keys[raw.programIdIndex].address !==
      orders.RIVALT_V03_CLEARING_PROGRAM_ADDRESS ||
    !Buffer.from(raw.data.subarray(0, 8)).equals(
      Buffer.from(
        packed
          ? unified.EXECUTE_PACKED_ORDER_DISCRIMINATOR
          : orders.EXECUTE_RESTING_ORDER_DISCRIMINATOR,
      ),
    )
  )
    throw Error("Invalid durable order original");
  const accounts = Array.from(raw.accountKeyIndexes, (i) => ({
    address: keys[i].address,
    role: 0 as const,
  }));
  const parser = packed
    ? unified.parseExecutePackedOrderInstruction
    : authority.schema === 7
      ? unified.parseExecuteRestingOrderInstruction
      : orders.parseExecuteRestingOrderInstruction;
  const parsed = parser({
    programAddress: orders.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    data: raw.data,
    accounts,
  });
  const pda =
    authority.position !== undefined
      ? await packedOrderAddress(
          authority.margin,
          authority.position,
          parsed.data.id,
        )
      : (await orderPda(parsed.accounts.margin.address, parsed.data.id))[0];
  if (authority.position !== undefined) {
    const [record] = await getProgramDerivedAddress({
      programAddress: orders.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds: ["exec", getAddressEncoder().encode(authority.position)],
    });
    if (
      parsed.accounts.record.address !== record ||
      !accounts.some(
        (a, i) =>
          a.address === authority.position &&
          tx.message.isAccountWritable(raw.accountKeyIndexes[i]),
      )
    )
      throw Error("Packed execution position differs from witness");
  }
  if (
    authority.margin !== parsed.accounts.margin.address ||
    pda !== authority.account ||
    parsed.data.id !== BigInt(authority.orderId) ||
    parsed.data.revision === 0n ||
    parsed.data.revision !== BigInt(authority.value) ||
    !accounts.some(
      (a, i) =>
        a.address === pda &&
        tx.message.isAccountWritable(raw.accountKeyIndexes[i]),
    )
  )
    throw Error("Order original differs from its expiry witness");
}
