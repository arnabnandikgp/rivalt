import { expect, test } from "vitest";
import * as sdk from "./index.js";
import * as orders from "./generatedV03Orders/index.js";
import * as cross from "./generatedV03Cross/index.js";

test("root schema-6 codecs agree with the published order signing domain", () => {
  const address = sdk.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
  const margin = {
    version: 6,
    bump: 254,
    domain: address,
    owner: address,
    id: 7,
    mode: 1,
    kind: 0,
    homeShard: 0,
    closed: 0,
    cash: 187n,
    reserved: 22n,
    children: 0,
    sequence: 3n,
    delegate: address,
    delegateExpiry: 0n,
    delegateFlags: 0,
    slots: [
      {
        market: 1,
        q: -3n,
        basis: -300n,
        checkpoint: 0n,
        trading: 5n,
        funding: -1n,
        generation: 4n,
        reservations: 22n,
        openOrders: 2,
      },
    ],
    liquidationSession: 0n,
  };
  margin.slots.push({
    ...margin.slots[0],
    market: 2,
    q: 0n,
    trading: 50n,
    openOrders: 0,
  });
  const encoded = sdk.getMarginEncoder().encode(margin);
  const allocated = new Uint8Array(1698);
  allocated.set(encoded);
  expect(sdk.getV03MarginDecoder(6).decode(allocated).slots).toEqual(
    margin.slots,
  );
  expect(() => sdk.getV03MarginDecoder(5).decode(allocated)).toThrow();
  expect(encoded).toEqual(orders.getMarginEncoder().encode(margin));
  expect(sdk.getMarginDecoder().decode(encoded)).toMatchObject(margin);
  expect(sdk.getIsolatedSize()).toBe(orders.getIsolatedSize());
  expect(sdk.getMarketRiskEntrySize()).toBe(cross.getMarketRiskEntrySize());
  const route = {
    genesis: Uint8Array.from({ length: 32 }, (_, i) => 255 - i),
    schema: 6,
    signatureVersion: 6,
    market: 1,
    buy: false,
    quantity: 3n,
    allIn: 299n,
    maxFee: 2n,
    expectedMarginSequence: 4n,
    expectedSequence: 8n,
    expectedGeneration: 1n,
    nonce: 99n,
    expirySlot: 1000n,
    expiryTime: 2000n,
    candidates: [
      {
        id: 1,
        authorityEpoch: 1n,
        controlEpoch: 2n,
        shapeEpoch: 3n,
        depthEpoch: 4n,
        exactLots: 0n,
      },
    ],
  };
  const terms = {
    explicit: false,
    partial: true,
    reduceOnly: true,
    limitPrice: 100n,
    trigger: 1,
    triggerPrice: 99n,
  };
  const primary = sdk.getPlaceRestingOrderInstructionDataEncoder();
  const bytes = primary.encode({ route, terms, revision: 3n });
  expect(bytes).toEqual(
    orders
      .getPlaceRestingOrderInstructionDataEncoder()
      .encode({ ...route, terms, revision: 3n }),
  );
  expect(
    sdk.getPlaceRestingOrderInstructionDataDecoder().decode(bytes).route,
  ).toEqual(route);
  expect(() =>
    primary.encode({
      route: { ...route, genesis: new Uint8Array(31) },
      terms,
      revision: 3n,
    }),
  ).toThrow();
});
